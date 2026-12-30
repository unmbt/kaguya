///|
/// Phase 16 (Wave 1) End-to-End Tests:
/// - Phase 16A: Frameless window protocol, inherited `Drag`/`NoDrag` hit regions, `WindowControl`
/// - Phase 16B: 96B Uber-Quad 2-stop linear/radial gradients, gradient borders, analytic inset shadow,
///   true 2D rotation + rotated hit-testing, rounded container clipping, additive blend
/// - Phase 16C/16D: On-demand multi-pass `BackdropBlur` / `FrostGlass` / `JellyGlass` / `OuterGlow` /
///   `CrtGlass`, 3-tier `EffectQuality` degradation, swapchain damage safety guard, and zero-cost fast path

///|
test "phase16a: protocol binary roundtrip for Wave 1 VisualStyle materials, effects, and window chrome" {
  let cmds : Array[@ui_protocol.Command] = [
    @ui_protocol.Command::SetVisualStyle(id=@ui_protocol.NodeId::new(1U), style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_gradient: Some(
        @ui_protocol.Gradient::linear(
          @ui_protocol.Color::hex(0x6366F1U),
          @ui_protocol.Color::hex(0xEC4899U),
          angle_deg=45.0,
        ),
      ),
      border_width: Some(1.5),
      border_gradient: Some(
        @ui_protocol.Gradient::radial(
          @ui_protocol.Color::rgba(255, 255, 255, 0.8),
          @ui_protocol.Color::rgba(255, 255, 255, 0.1),
        ),
      ),
      inset_shadow: Some(
        @ui_protocol.BoxShadow::new(
          offset_x=0.0,
          offset_y=2.0,
          blur=8.0,
          spread=1.0,
          color=@ui_protocol.Color::rgba(0, 0, 0, 0.45),
        ),
      ),
      blend_mode: Some(@ui_protocol.BlendMode::Additive),
      clip_overflow: Some(true),
      effect: Some(
        @ui_protocol.VisualEffect::FrostGlass(
          strength=0.7,
          blur=18.0,
          rim_intensity=0.4,
          tint=@ui_protocol.Color::rgba(20, 24, 38, 0.5),
        ),
      ),
      window_region: Some(@ui_protocol.WindowRegion::Drag),
      window_control: Some(@ui_protocol.WindowControl::Maximize),
    }),
    @ui_protocol.Command::SetVisualStyle(id=@ui_protocol.NodeId::new(2U), style={
      ..@ui_protocol.VisualStyle::empty(),
      effect: Some(
        @ui_protocol.VisualEffect::JellyGlass(
          blur=16.0,
          bevel=20.0,
          depth=12.0,
          tint=@ui_protocol.Color::rgba(22, 21, 28, 0.65),
        ),
      ),
    }),
    @ui_protocol.Command::SetVisualStyle(id=@ui_protocol.NodeId::new(3U), style={
      ..@ui_protocol.VisualStyle::empty(),
      effect: Some(
        @ui_protocol.VisualEffect::OuterGlow(
          color=@ui_protocol.Color::hex(0xF97316U),
          radius=14.0,
          strength=0.85,
        ),
      ),
    }),
    @ui_protocol.Command::SetVisualStyle(id=@ui_protocol.NodeId::new(4U), style={
      ..@ui_protocol.VisualStyle::empty(),
      effect: Some(
        @ui_protocol.VisualEffect::CrtGlass(
          scanlines=200.0,
          curvature=0.6,
          vignette=0.65,
        ),
      ),
    }),
    @ui_protocol.Command::SetVisualStyle(id=@ui_protocol.NodeId::new(5U), style={
      ..@ui_protocol.VisualStyle::empty(),
      effect: Some(
        @ui_protocol.VisualEffect::BackdropBlur(
          radius=14.0,
          saturation=1.25,
          tint=@ui_protocol.Color::rgba(255, 255, 255, 0.12),
        ),
      ),
    }),
  ]
  let writer = @ui_protocol.CommandWriter::new()
  for c in cmds {
    writer.write_command(c)
  }
  let (_, decoded) = @ui_protocol.decode_batch(writer.finish())
  assert_eq(decoded, cmds)
}

///|
test "phase16a: frameless window_drag_region auto-excludes interactive buttons and identifies caption controls" {
  @ui_protocol.reset_bridge()
  let app = @engine_core.HeadlessApp::new(width=640, height=400)
  @ui_protocol.set_direct_sink(fn(cmd) { app.arena().apply_command(cmd) })
  let metrics = @ui_reactive.use_signal(
    @ui_protocol.WindowMetrics::default(
      titlebar_inset_left=72.0,
      titlebar_height=40.0,
    ),
  )
  let clicked : Ref[Int32] = Ref(0)
  let (_, scope) = @ui_reactive.with_detached_scope(fn() {
    @ui_dsl.provide_window_metrics(metrics, fn() {
      let bar = @ui_dsl.window_drag_region(test_id="titlebar", children=[
        @ui_widgets.button("Action", test_id="bar-btn", on_click=fn() {
          clicked.val = clicked.val + 1
        }),
        @ui_dsl.row(gap=6.0, children=[
          @ui_dsl.window_control_button(
            @ui_protocol.WindowControl::Minimize,
            "_",
            test_id="win-min",
          ),
          @ui_dsl.window_control_button(
            @ui_protocol.WindowControl::Maximize,
            "[]",
            test_id="win-max",
          ),
          @ui_dsl.window_control_button(
            @ui_protocol.WindowControl::Close,
            "X",
            test_id="win-close",
          ),
        ]),
      ])
      @ui_dsl.column(width=@ui_protocol.Size::Fill, children=[bar])
    })
  })
  app.advance(ms=16.0)

  // Blank middle area of titlebar must be Drag with no caption control.
  let (mid_reg, mid_ctrl) = app.window_hit_at(300.0, 20.0)
  assert_eq(mid_reg, @ui_protocol.WindowRegion::Drag)
  assert_eq(mid_ctrl, @ui_protocol.WindowControl::None)

  // Interactive button inside drag region automatically opts out to NoDrag.
  let btn_id = app.arena().node_id_by_test_id("bar-btn").unwrap()
  let btn_rect = app.arena().layout_rect_of(btn_id).unwrap()
  assert_true(btn_rect.x >= (72.0 : Float)) // macOS safe-area left inset respected
  let (btn_reg, btn_ctrl) = app.window_hit_at(
    btn_rect.x + btn_rect.width * (0.5 : Float),
    btn_rect.y + btn_rect.height * (0.5 : Float),
  )
  assert_eq(btn_reg, @ui_protocol.WindowRegion::NoDrag)
  assert_eq(btn_ctrl, @ui_protocol.WindowControl::None)

  // Maximize caption button reports WindowControl::Maximize (for Win11 Snap Layout HTMAXBUTTON).
  let max_id = app.arena().node_id_by_test_id("win-max").unwrap()
  let max_rect = app.arena().layout_rect_of(max_id).unwrap()
  let (max_reg, max_ctrl) = app.window_hit_at(
    max_rect.x + max_rect.width * (0.5 : Float),
    max_rect.y + max_rect.height * (0.5 : Float),
  )
  assert_eq(max_reg, @ui_protocol.WindowRegion::NoDrag)
  assert_eq(max_ctrl, @ui_protocol.WindowControl::Maximize)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "phase16b: 96B Uber-Quad gradients, inset shadow, rounded clip, rotation, and rotated hit-test" {
  @ui_protocol.reset_bridge()
  let app = @engine_core.HeadlessApp::new(width=320, height=240)
  @ui_protocol.set_direct_sink(fn(cmd) { app.arena().apply_command(cmd) })
  let rot_clicks : Ref[Int32] = Ref(0)
  let (_, scope) = @ui_reactive.with_detached_scope(fn() {
    let grad_box = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(120.0),
        @ui_dsl.h(60.0),
        @ui_dsl.radius(12.0),
        @ui_dsl.bg_gradient(
          @ui_protocol.Gradient::linear(
            @ui_protocol.Color::rgb(255, 0, 0),
            @ui_protocol.Color::rgb(0, 0, 255),
            angle_deg=0.0,
          ),
        ),
        @ui_dsl.inset_shadow(
          @ui_protocol.BoxShadow::new(
            offset_x=0.0,
            offset_y=0.0,
            blur=8.0,
            spread=0.0,
            color=@ui_protocol.Color::rgba(0, 0, 0, 0.5),
          ),
        ),
      ]),
      test_id="grad-card",
    )
    // Rounded clipped container with an opaque bright green child filling it
    let clip_box = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(80.0),
        @ui_dsl.h(80.0),
        @ui_dsl.radius(30.0),
        @ui_dsl.clip_overflow(enabled=true),
      ]),
      test_id="clip-card",
      children=[
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(80.0),
            @ui_dsl.h(80.0),
            @ui_dsl.bg(@ui_protocol.Color::rgb(0, 255, 0)),
          ]),
        ),
      ],
    )
    // 45-degree rotated interactive box
    let rot_box = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(60.0),
        @ui_dsl.h(60.0),
        @ui_dsl.bg(@ui_protocol.Color::rgb(245, 158, 11)),
      ]),
      test_id="rot-box",
    )
    @ui_protocol.emit_set_transform(rot_box.id, {
      tx: 0.0,
      ty: 0.0,
      sx: 1.0,
      sy: 1.0,
      rotation: (0.785398 : Float), // 45 deg
    })
    let hid = @ui_protocol.register_handler(fn(_) {
      rot_clicks.val = rot_clicks.val + 1
    })
    @ui_protocol.emit_bind_event(rot_box.id, @ui_protocol.EventKind::Click, hid)
    @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h_fill(),
        @ui_dsl.pad(10.0),
        @ui_dsl.gap(10.0),
      ]),
      children=[grad_box, @ui_dsl.row(gap=20.0, children=[clip_box, rot_box])],
    )
  })
  app.advance(ms=16.0)

  // Verify 96B GpuSceneCompiler compiles cleanly with zero offscreen passes.
  assert_eq(@engine_core.GPU_QUAD_STRIDE_BYTES, 96)
  let compiler = @engine_core.GpuSceneCompiler::new()
  let batch = compiler.compile(320, 240, app.build_display_list())
  assert_eq(batch.has_offscreen_passes, false)
  assert_true(batch.quad_count >= 3)

  // Software framebuffer verification
  let fb = app.render_framebuffer(bg=@ui_protocol.Color::rgb(15, 23, 42))

  // Linear gradient: left side red-dominant, right side blue-dominant
  let left_px = fb.pixel_at(24, 40)
  let right_px = fb.pixel_at(114, 40)
  assert_true(left_px.r.to_int() > left_px.b.to_int() + 40)
  assert_true(right_px.b.to_int() > right_px.r.to_int() + 40)

  // Rounded clip: top-left corner of clip_box (10, 80) is outside radius=30 arc -> stays background,
  // while center (50, 120) is bright green!
  let corner_px = fb.pixel_at(11, 81)
  let center_px = fb.pixel_at(50, 120)
  assert_true(corner_px.g.to_int() < 60)
  assert_true(center_px.g.to_int() > 220)

  // Rotated box hit-testing: center hits, original unrotated top-left corner misses after 45° rotation!
  let rot_id = app.arena().node_id_by_test_id("rot-box").unwrap()
  let rr = app.arena().layout_rect_of(rot_id).unwrap()
  let rcx = rr.x + rr.width * (0.5 : Float)
  let rcy = rr.y + rr.height * (0.5 : Float)
  assert_true(app.click(rcx, rcy))
  assert_eq(rot_clicks.val, 1)
  // Original corner (rr.x + 2, rr.y + 2) is at distance ~39.6px from center (> 30px half-size along rotated axes)
  assert_eq(app.click(rr.x + (2.0 : Float), rr.y + (2.0 : Float)), false)
  assert_eq(rot_clicks.val, 1)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "phase16c_16d: backdrop frost/jelly glass, outer glow bleed, CRT content pass, and 3-tier EffectQuality" {
  @ui_protocol.reset_bridge()
  let app = @engine_core.HeadlessApp::new(width=320, height=220)
  @ui_protocol.set_direct_sink(fn(cmd) { app.arena().apply_command(cmd) })
  let (_, scope) = @ui_reactive.with_detached_scope(fn() {
    // High-contrast vertical stripes behind the glass card
    let stripes = @ui_dsl.row(
      style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.h_fill()]),
      children=[
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(160.0),
            @ui_dsl.h_fill(),
            @ui_dsl.bg(@ui_protocol.Color::rgb(255, 64, 128)),
          ]),
        ),
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(160.0),
            @ui_dsl.h_fill(),
            @ui_dsl.bg(@ui_protocol.Color::rgb(32, 196, 255)),
          ]),
        ),
      ],
    )
    let glass_card = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
        @ui_dsl.top(24.0),
        @ui_dsl.left(90.0),
        @ui_dsl.w(140.0),
        @ui_dsl.h(80.0),
        @ui_dsl.radius(14.0),
        @ui_dsl.frost_glass(
          strength=0.6,
          blur=12.0,
          rim_intensity=0.4,
          tint=@ui_protocol.Color::rgba(20, 22, 34, 0.35),
        ),
      ]),
      test_id="frost-card",
    )
    let glow_pill = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
        @ui_dsl.top(130.0),
        @ui_dsl.left(40.0),
        @ui_dsl.w(70.0),
        @ui_dsl.h(30.0),
        @ui_dsl.radius(12.0),
        @ui_dsl.blend_mode(@ui_protocol.BlendMode::Additive),
        @ui_dsl.outer_glow(
          @ui_protocol.Color::rgb(255, 160, 40),
          radius=14.0,
          strength=0.9,
        ),
        @ui_dsl.bg(@ui_protocol.Color::rgb(255, 180, 60)),
      ]),
      test_id="glow-pill",
    )
    let crt_box = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
        @ui_dsl.top(125.0),
        @ui_dsl.left(160.0),
        @ui_dsl.w(120.0),
        @ui_dsl.h(76.0),
        @ui_dsl.radius(8.0),
        @ui_dsl.crt_glass(scanlines=24.0, curvature=0.6, vignette=0.7),
        @ui_dsl.bg(@ui_protocol.Color::rgb(40, 220, 120)),
      ]),
      test_id="crt-box",
    )
    @ui_dsl.column(
      style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.h_fill()]),
      children=[stripes, glass_card, glow_pill, crt_box],
    )
  })
  app.advance(ms=16.0)

  // Compiler flags offscreen passes and forces full-frame damage guard (preventing scissor blur seams).
  let compiler = @engine_core.GpuSceneCompiler::new()
  let ops = app.build_display_list()
  let batch1 = compiler.compile(320, 220, ops)
  let batch2 = compiler.compile(320, 220, ops)
  assert_eq(batch1.has_offscreen_passes, true)
  assert_eq(batch2.has_offscreen_passes, true)
  assert_eq(batch2.is_full_damage, true)

  // Full quality renders blurred seam under frost glass (x=159 and x=161 blend across pink/cyan boundary)
  app.set_effect_quality(@ui_protocol.EffectQuality::Full)
  let fb_full = app.render_framebuffer()
  let seam_l = fb_full.pixel_at(159, 64)
  let seam_r = fb_full.pixel_at(161, 64)
  let seam_delta_r = if seam_l.r.to_int() >= seam_r.r.to_int() {
    seam_l.r.to_int() - seam_r.r.to_int()
  } else {
    seam_r.r.to_int() - seam_l.r.to_int()
  }
  assert_true(seam_delta_r < 45) // blurred transition instead of raw 223-unit hard edge

  // Minimal quality degrades cleanly (skips blur & CRT curvature) producing measurably different pixels
  app.set_effect_quality(@ui_protocol.EffectQuality::Minimal)
  let fb_min = app.render_framebuffer()
  let diff = @engine_core.diff_framebuffer(fb_full, fb_min, tolerance=4)
  assert_true(diff.different_pixels > 200)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "phase16c: zero-cost fast path keeps partial swapchain damage when no effects are used" {
  let compiler = @engine_core.GpuSceneCompiler::new()
  let ops1 : Array[@engine_core.DisplayOp] = [
    @engine_core.DisplayOp::FillRoundedRect(
      rect={ x: 20.0, y: 20.0, width: 60.0, height: 40.0, },
      radius=6.0,
      color=@ui_protocol.Color::hex(0x3B82F6U),
      opacity=1.0,
    ),
  ]
  let ops2 : Array[@engine_core.DisplayOp] = [
    @engine_core.DisplayOp::FillRoundedRect(
      rect={ x: 20.0, y: 20.0, width: 60.0, height: 40.0, },
      radius=6.0,
      color=@ui_protocol.Color::hex(0x10B981U),
      opacity=1.0,
    ),
  ]
  // Warm up 3-frame swapchain buffer_age ring (ages=3) before checking steady-state partial damage.
  let b1 = compiler.compile(400, 300, ops1)
  let _ = compiler.compile(400, 300, ops1)
  let _ = compiler.compile(400, 300, ops1)
  assert_eq(b1.has_offscreen_passes, false)
  let b2 = compiler.compile(400, 300, ops2)
  assert_eq(b2.has_offscreen_passes, false)
  assert_eq(b2.is_full_damage, false)
  assert_eq(b2.damage_rects.length(), 1)
}
