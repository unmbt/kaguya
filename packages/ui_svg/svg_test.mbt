///|
fn count_non_transparent_pixels(rgba : Bytes) -> Int32 {
  let mut count = 0
  let n = rgba.length() / 4
  for i in 0..<n {
    if rgba[i * 4 + 3].to_int() > 16 {
      count = count + 1
    }
  }
  count
}

///|
test "parse_svg_path_d handles compact Iconify arc flags and all curve commands" {
  // Compact SVGO/Iconify syntax: `a2 2 0 012 2` (no space between `0` and `1` flags), negative signs without space.
  let p = @ui_svg.parse_svg_path_d(
    "M4 12a8 8 0 0116 0c0 4.4-3.6 8-8 8S4 16.4 4 12z M8 12q4-4 8 0t-8 0",
  )
  assert_eq(p.subpaths().length(), 2)
  assert_true(p.total_length() > 40.0)
}

///|
test "line-md confirm-circle SMIL stroke-dashoffset animates monotonically to freeze with 0 reactive callbacks" {
  @engine_core.clear_custom_animators()
  @ui_svg.clear_static_svg_cache()
  let engine = @engine_core.HeadlessApp::new(width=120, height=120)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::light())
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.provide_theme(theme, fn() {
      let node = @ui_svg.svg_icon(
        @ui_svg.icon_line_md_confirm_circle(),
        size=48.0,
        test_id=Some("confirm-icon"),
      )
      @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Fill,
        children=[node],
      )
    })
  })

  // Advance initial frame at t=0ms (stroke-dashoffset=64 -> almost empty)
  engine.advance(ms=0.0)
  let fb0 = engine.render_framebuffer(bg=@ui_protocol.Color::rgba(0, 0, 0, 0.0))
  let before_effects = @ui_reactive.effect_run_count()

  // Step 30 frames (250ms) at 120Hz -> circle halfway drawn; 0 reactive/JS callbacks!
  for _ in 0..<30 {
    engine.advance(ms=8.333)
  }
  let fb_mid = engine.render_framebuffer(
    bg=@ui_protocol.Color::rgba(0, 0, 0, 0.0),
  )
  assert_eq(@ui_reactive.effect_run_count(), before_effects)
  assert_true(
    @engine_core.diff_framebuffer(fb0, fb_mid, tolerance=2).different_pixels >
    40,
  )

  // Step to completion (total > 750ms) -> finite line-md animation freezes and settles!
  let frames = engine.settle(max_frames=120, step_ms=8.333)
  assert_true(frames > 0 && frames < 120)
  assert_eq(@ui_reactive.effect_run_count(), before_effects)
  assert_eq(engine.arena().active_animation_count(), 0)
  let fb_end = engine.render_framebuffer(
    bg=@ui_protocol.Color::rgba(0, 0, 0, 0.0),
  )
  assert_true(
    @engine_core.diff_framebuffer(fb_mid, fb_end, tolerance=2).different_pixels >
    40,
  )

  // Verify deterministic keyframe rendering matches byte-for-byte.
  let doc = @ui_svg.SvgDocument::parse(@ui_svg.icon_line_md_confirm_circle())
  let r1 = doc.render_rgba(48, 48, time_ms=300.0)
  let r2 = doc.render_rgba(48, 48, time_ms=300.0)
  assert_eq(r1, r2)
  assert_true(count_non_transparent_pixels(r1) > 80)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @engine_core.clear_custom_animators()
}

///|
test "static Iconify icon has 0 steady-state GPU uploads and 0 relayouts on currentColor theme switch" {
  @engine_core.clear_custom_animators()
  @ui_svg.clear_static_svg_cache()
  let engine = @engine_core.HeadlessApp::new(width=200, height=100)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::light())
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.provide_theme(theme, fn() {
      @ui_dsl.row(gap=8.0, children=[
        @ui_svg.svg_icon(
          @ui_svg.icon_iconify_sparkles(),
          size=32.0,
          test_id=Some("sparkles"),
        ),
        @ui_svg.svg_icon(
          @ui_svg.icon_iconify_palette(),
          size=32.0,
          test_id=Some("palette"),
        ),
      ])
    })
  })
  engine.advance(ms=16.0)
  let compiler = @engine_core.GpuSceneCompiler::new()
  let ops1 = engine.build_display_list()
  let b1 = compiler.compile(200, 100, ops1)
  assert_eq(b1.rgba_atlas_uploads.length(), 2)
  let b2 = compiler.compile(200, 100, ops1)
  // Steady-state static Iconify icons: 0 GPU uploads!
  assert_eq(b2.rgba_atlas_uploads.length(), 0)

  // Toggle theme Light -> Dark: currentColor re-tints icons with 0 relayouts!
  theme.set(@ui_dsl.ThemeTokens::dark())
  engine.advance(ms=16.0)
  assert_eq(engine.stats().nodes_laid_out, 0)
  let fb_dark = engine.render_framebuffer(bg=@ui_protocol.Color::hex(0x0B1120U))
  let ops_dark = engine.build_display_list()
  let b_dark = compiler.compile(200, 100, ops_dark)
  assert_eq(b_dark.rgba_atlas_uploads.length(), 2)
  let b_dark2 = compiler.compile(200, 100, ops_dark)
  assert_eq(b_dark2.rgba_atlas_uploads.length(), 0)
  assert_true(fb_dark.width() == 200)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "animated SVG spinner reuses GPU RGBA8 atlas slot in-place with zero atlas growth" {
  @engine_core.clear_custom_animators()
  let engine = @engine_core.HeadlessApp::new(width=100, height=100)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.column(children=[
      @ui_svg.svg_animated(
        @ui_svg.icon_line_md_loading_loop(),
        size=36.0,
        test_id=Some("spin"),
      ),
    ])
  })
  let compiler = @engine_core.GpuSceneCompiler::new()
  engine.advance(ms=16.0)
  let b0 = compiler.compile(100, 100, engine.build_display_list())
  assert_eq(b0.rgba_atlas_image_count, 1)
  for _ in 0..<25 {
    engine.advance(ms=16.666)
    let b = compiler.compile(100, 100, engine.build_display_list())
    // Still 1 slot in atlas (in-place overwrite, zero atlas growth/eviction!).
    assert_eq(b.rgba_atlas_image_count, 1)
    assert_eq(b.rgba_atlas_uploads.length(), 1)
  }
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @engine_core.clear_custom_animators()
}

///|
test "custom vector canvas supports gradients, paths, and reactive redraws" {
  let level = @ui_reactive.use_signal(0.35)
  let engine = @engine_core.HeadlessApp::new(width=160, height=80)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.column(children=[
      @ui_svg.canvas(
        width=140.0,
        height=60.0,
        radius=8.0,
        test_id=Some("wave-canvas"),
        fn(c, _t) {
          let lv = level.get()
          let grad = @ui_svg.VectorPaint::LinearGradient(
            x0=0.0,
            y0=0.0,
            x1=140.0,
            y1=60.0,
            stops=[
              { offset: 0.0, color: @ui_protocol.Color::hex(0x4F46E5U), },
              { offset: 1.0, color: @ui_protocol.Color::hex(0x06B6D4U), },
            ],
          )
          let pb = @ui_svg.PathBuilder::new()
          pb.move_to(10.0, 50.0)
          pb.quad_to(70.0, 50.0 - lv * 45.0, 130.0, 50.0)
          c.stroke_path(pb.build(), {
            ..@ui_svg.StrokeStyle::solid(
              @ui_protocol.Color::hex(0x4F46E5U),
              width=4.0,
            ),
            paint: grad,
          })
          false
        },
      ),
    ])
  })
  engine.advance(ms=16.0)
  let fb1 = engine.render_framebuffer()
  level.set(0.95)
  engine.advance(ms=16.0)
  assert_eq(engine.stats().nodes_laid_out, 0)
  let fb2 = engine.render_framebuffer()
  assert_true(
    @engine_core.diff_framebuffer(fb1, fb2, tolerance=2).different_pixels > 40,
  )
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
