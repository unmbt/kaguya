///|
test "LottieAnimation parses Bodymovin JSON and renders animated Trim Path frames deterministically" {
  let anim = @ui_lottie.LottieAnimation::parse(
    @ui_lottie.lottie_success_check_json(),
  )
  assert_eq(anim.size(), (120.0, 120.0))
  assert_eq(anim.fps(), 60.0)
  assert_eq(anim.duration_ms(), 1000.0)
  let f0 = anim.render_rgba(64, 64, time_ms=0.0, loop_anim=false)
  let f_mid = anim.render_rgba(64, 64, time_ms=500.0, loop_anim=false)
  let f_end = anim.render_rgba(64, 64, time_ms=950.0, loop_anim=false)
  let f_end2 = anim.render_rgba(64, 64, time_ms=950.0, loop_anim=false)
  assert_eq(f_end, f_end2)
  assert_true(f0 != f_mid)
  assert_true(f_mid != f_end)
}

///|
test "lottie_view steps at 120Hz on render thread with 0 reactive callbacks and settles when non-looping" {
  @engine_core.clear_custom_animators()
  let engine = @engine_core.HeadlessApp::new(width=140, height=140)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.column(children=[
      @ui_lottie.lottie_view(
        @ui_lottie.lottie_success_check_json(),
        width=96.0,
        height=96.0,
        loop_anim=false,
        test_id=Some("lottie-check"),
      ),
    ])
  })
  engine.advance(ms=0.0)
  let fb0 = engine.render_framebuffer()
  let effects_before = @ui_reactive.effect_run_count()
  for _ in 0..<40 {
    engine.advance(ms=8.333)
  }
  assert_eq(@ui_reactive.effect_run_count(), effects_before)
  let fb_mid = engine.render_framebuffer()
  assert_true(
    @engine_core.diff_framebuffer(fb0, fb_mid, tolerance=2).different_pixels >
    60,
  )
  let settled_frames = engine.settle(max_frames=160, step_ms=8.333)
  assert_true(settled_frames > 0 && settled_frames < 160)
  assert_eq(@ui_reactive.effect_run_count(), effects_before)
  assert_eq(engine.arena().active_animation_count(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @engine_core.clear_custom_animators()
}

///|
test "lottie_view looping orbital loader reuses single GPU atlas slot in-place and supports scrubbing" {
  @engine_core.clear_custom_animators()
  let progress = @ui_reactive.use_signal(0.1)
  let engine = @engine_core.HeadlessApp::new(width=240, height=120)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.row(gap=12.0, children=[
      @ui_lottie.lottie_view(
        @ui_lottie.lottie_orbit_loader_json(),
        width=80.0,
        height=80.0,
        loop_anim=true,
        test_id=Some("orbit-loop"),
      ),
      @ui_lottie.lottie_view(
        @ui_lottie.lottie_success_check_json(),
        width=80.0,
        height=80.0,
        progress=Some(progress),
        test_id=Some("scrub-check"),
      ),
    ])
  })
  let compiler = @engine_core.GpuSceneCompiler::new()
  engine.advance(ms=16.0)
  let b0 = compiler.compile(240, 120, engine.build_display_list())
  assert_eq(b0.rgba_atlas_image_count, 2)
  for _ in 0..<20 {
    engine.advance(ms=16.666)
    let b = compiler.compile(240, 120, engine.build_display_list())
    assert_eq(b.rgba_atlas_image_count, 2)
  }
  let fb_a = engine.render_framebuffer()
  progress.set(0.85)
  engine.advance(ms=0.0)
  let fb_b = engine.render_framebuffer()
  assert_true(
    @engine_core.diff_framebuffer(fb_a, fb_b, tolerance=2).different_pixels > 40,
  )
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @engine_core.clear_custom_animators()
}
