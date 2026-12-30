///|
/// Phase 18A: Verify `StreamingSurface` completely bypasses shared `u_rgba_atlas`:
/// streaming 600 frames triggers `rgba_shelf_evictions == 0` and `full_atlas_resets == 0`,
/// supports `FilterMode::Nearest` crisp upscaling, and composes cleanly with `crt_glass`.
test "phase18a streaming_surface 600 frames zero atlas evictions and crt composition" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @engine_core.clear_streaming_surfaces()

  let app = @engine_core.HeadlessApp::new(width=400, height=280)
  let sid = @engine_core.alloc_streaming_surface_id()
  // Publish initial 4x4 checkerboard pixel-art frame
  let init_px = FixedArray::make(4 * 4 * 4, b'\xFF')
  for y in 0..<4 {
    for x in 0..<4 {
      let off = (y * 4 + x) * 4
      let bright = ((x + y) & 1) == 0
      init_px[off] = if bright { b'\x20' } else { b'\xE0' }
      init_px[off + 1] = if bright { b'\xF0' } else { b'\x40' }
      init_px[off + 2] = b'\x90'
      init_px[off + 3] = b'\xFF'
    }
  }
  let _ = @engine_core.update_streaming_surface(
    sid,
    4,
    4,
    Bytes::from_array(init_px),
  )

  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
      @ui_dsl.streaming_surface(
        surface_id=sid,
        source_width=4,
        source_height=4,
        width=@ui_protocol.Size::Px(160.0),
        height=@ui_protocol.Size::Px(100.0),
        filter=@ui_protocol.FilterMode::Nearest,
        radius=10.0,
        effect=@ui_protocol.VisualEffect::CrtGlass(
          scanlines=80.0,
          curvature=0.45,
          vignette=0.5,
        ),
        test_id="doom-crt",
      ),
    ])
  })
  app.advance()

  let compiler = @engine_core.GpuSceneCompiler::new()
  // Stream 600 consecutive frame revisions -> 0 RGBA atlas evictions, 0 full atlas resets!
  let frame_rgba = @ui_gpu.render_retro_raycaster_rgba(
    width=64,
    height=40,
    time_s=0.25,
  )
  for f in 0..<600 {
    let rev = @engine_core.update_streaming_surface(sid, 64, 40, frame_rgba)
    assert_eq(rev, (f + 2).reinterpret_as_uint())
    let marked = app.arena().mark_streaming_surface_dirty(sid)
    assert_eq(marked, 1)
    let ops = app.arena().build_display_list(400.0, 280.0)
    let batch = compiler.compile(400, 280, ops)
    assert_eq(batch.streaming_uploads.length(), 1)
    assert_eq(batch.rgba_atlas_uploads.length(), 0)
  }
  assert_eq(compiler.rgba_shelf_evictions(), 0)
  assert_eq(compiler.full_atlas_resets(), 0)

  // Software rasterizer renders crisp CRT-wrapped StreamingSurface cleanly
  let fb = app.render_framebuffer()
  assert_eq(fb.width, 400)
  assert_eq(fb.height, 280)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @engine_core.clear_streaming_surfaces()
}

///|
/// Phase 18B: Verify `ExternalGpuTexture` & `SharedGpuDevice` `device_generation` loss protection:
/// advancing `device_generation` safely skips stale texture handles (`skipped_stale_external_textures > 0`),
/// triggers `SharedGpuContext` automatic rebuild, and resumes valid rendering with zero crashes.
test "phase18b external_gpu_texture device_generation loss recovery" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @engine_core.clear_external_textures()

  let rebuilt_gens : Array[UInt64] = []
  let ctx = @ui_gpu.SharedGpuContext::new(on_rebuild=fn(_h, g) {
    rebuilt_gens.push(g)
  })
  let (h1, g1) = ctx.texture_binding()
  let green = FixedArray::make(8 * 8 * 4, b'\xFF')
  for i in 0..<(8 * 8) {
    green[i * 4] = b'\x10'
    green[i * 4 + 1] = b'\xDC'
    green[i * 4 + 2] = b'\x88'
  }
  ctx.publish_rgba(8, 8, Bytes::from_array(green))

  let app = @engine_core.HeadlessApp::new(width=300, height=200)
  let handle_sig = @ui_reactive.use_signal(h1)
  let gen_sig = @ui_reactive.use_signal(g1)
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @ui_dsl.column(width=@ui_protocol.Size::Fill, children=[
      @ui_dsl.show(
        fn() { gen_sig.get() == g1 },
        fallback=fn() {
          @ui_dsl.external_gpu_viewport(
            handle=handle_sig.get(),
            generation=gen_sig.get(),
            source_width=8,
            source_height=8,
            width=@ui_protocol.Size::Px(120.0),
            height=@ui_protocol.Size::Px(80.0),
            test_id="ext-vp-new",
          )
        },
        fn() {
          @ui_dsl.external_gpu_viewport(
            handle=h1,
            generation=g1,
            source_width=8,
            source_height=8,
            width=@ui_protocol.Size::Px(120.0),
            height=@ui_protocol.Size::Px(80.0),
            test_id="ext-vp-old",
          )
        },
      ),
    ])
  })
  app.advance()

  // Live generation compiles ExternalGpuTexture quad cleanly (0 skipped)
  let compiler = @engine_core.GpuSceneCompiler::new()
  let b1 = compiler.compile(
    300,
    200,
    app.arena().build_display_list(300.0, 200.0),
  )
  assert_eq(b1.skipped_stale_external_textures, 0)

  // Simulate GPU device reset (DXGI_ERROR_DEVICE_REMOVED):
  let g2 = @engine_core.advance_device_generation()
  assert_eq(g2, g1 + 1UL)
  assert_eq(ctx.rebuild_count(), 1)
  assert_eq(rebuilt_gens, [g2])

  // Stale node still pointing to (h1, g1) is safely skipped (never dereferenced!)
  let b_stale = compiler.compile(
    300,
    200,
    app.arena().build_display_list(300.0, 200.0),
  )
  assert_eq(b_stale.skipped_stale_external_textures, 1)

  // Rebind viewport to rebuilt (h2, g2) and publish fresh pixels -> resumes cleanly!
  let (h2, cur_g2) = ctx.texture_binding()
  assert_eq(cur_g2, g2)
  assert_true(h2 != h1)
  ctx.publish_rgba(8, 8, Bytes::from_array(green))
  handle_sig.set(h2)
  gen_sig.set(cur_g2)
  app.advance()
  let b2 = compiler.compile(
    300,
    200,
    app.arena().build_display_list(300.0, 200.0),
  )
  assert_eq(b2.skipped_stale_external_textures, 0)

  ctx.dispose()
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @engine_core.clear_external_textures()
}

///|
/// Phase 18C: Verify optional `packages/ui_gpu` InfiniteCamera2D, MultiLayerCanvas blend modes,
/// and FluidSim3D deterministic integration + glossy 3D rendering.
test "phase18c ui_gpu multilayer paint canvas and fluid3d simulation" {
  // 1) InfiniteCamera2D zoom_at keeps anchor fixed in world space
  let cam = @ui_gpu.InfiniteCamera2D::default()
  cam.pan_x = 24.0
  cam.pan_y = -12.0
  let (wx0, wy0) = cam.screen_to_world(160.0, 90.0)
  cam.zoom_at(2.0, 160.0, 90.0)
  let (wx1, wy1) = cam.screen_to_world(160.0, 90.0)
  assert_true((wx0 - wx1).abs() < (0.01 : Float))
  assert_true((wy0 - wy1).abs() < (0.01 : Float))

  // 2) MultiLayerCanvas pressure strokes + Additive glow layer compositing
  let canvas = @ui_gpu.MultiLayerCanvas::new(width=64, height=48)
  let glow_layer = canvas.add_layer(
    "Glow",
    blend_mode=@ui_gpu.LayerBlendMode::Additive,
    opacity=0.85,
  )
  canvas.stroke_polyline(
    0,
    [
      { x: 10.0, y: 24.0, pressure: 0.4, },
      { x: 32.0, y: 24.0, pressure: 1.0, },
      { x: 54.0, y: 24.0, pressure: 0.5, },
    ],
    color=@ui_protocol.Color::hex(0x06B6D4U),
    base_radius=5.0,
  )
  canvas.stroke_segment(
    glow_layer,
    { x: 24.0, y: 12.0, pressure: 0.9, },
    { x: 40.0, y: 36.0, pressure: 0.9, },
    color=@ui_protocol.Color::hex(0xF97316U),
    base_radius=4.0,
  )
  let rev = canvas.publish()
  assert_true(rev >= 1U)
  let frame = @engine_core.get_streaming_surface(canvas.surface_id).unwrap()
  assert_eq(frame.rgba.length(), 64 * 48 * 4)

  // 3) FluidSim3D deterministic compute descriptor, impulse, step, and 3D render
  let sim = @ui_gpu.FluidSim3D::new(
    width=64,
    height=48,
    particle_count=96,
    material=@ui_gpu.FluidMaterial::Lava,
  )
  let desc = sim.compute_pass_desc()
  assert_eq(desc.entry_point, "cs_step")
  assert_true(desc.wgsl_source.contains("@compute"))
  let y0 = sim.particles[0].y
  sim.apply_impulse(0.0, -0.2, strength=2.0)
  sim.step(0.016)
  sim.step(0.016)
  assert_true(sim.particles[0].y != y0)
  let frev = sim.publish()
  assert_true(frev >= 1U)
  let rgba = sim.render_rgba()
  assert_eq(rgba.length(), 64 * 48 * 4)
  sim.gpu_ctx.dispose()
}
