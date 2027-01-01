///|
test "compute_bench_result calculates avg, median, 1% low, 0.1% low accurately" {
  let samples : Array[FrameSample] = []
  // 98 fast frames @ 5.0 ms (200 FPS), 1 medium spike @ 20.0 ms, 1 heavy spike @ 50.0 ms
  for _ in 0..<98 {
    samples.push({
      frame_ms: 5.0,
      reactive_ms: 0.1,
      advance_ms: 1.0,
      render_ms: 4.0,
      nodes_laid_out: 10,
      skipped_subtrees: 5,
    })
  }
  samples.push({
    frame_ms: 20.0,
    reactive_ms: 0.5,
    advance_ms: 4.0,
    render_ms: 16.0,
    nodes_laid_out: 20,
    skipped_subtrees: 4,
  })
  samples.push({
    frame_ms: 50.0,
    reactive_ms: 1.0,
    advance_ms: 10.0,
    render_ms: 40.0,
    nodes_laid_out: 40,
    skipped_subtrees: 2,
  })

  let res = compute_bench_result(
    scene="simple",
    requested_renderer="gpu",
    active_backend="win32-d3d11",
    gpu_adapter="Test GPU",
    is_gpu=true,
    vsync=false,
    logical_width=1280,
    logical_height=720,
    scale_factor=1.0,
    duration_s=0.56,
    live_nodes=40,
    active_animations=12,
    last_quad_count=120,
    atlas_glyph_count=32,
    rss_bytes=52428800UL,
    samples~,
  )
  assert_eq(res.frame_count, 100)
  // Mean frame_ms = (98*5 + 20 + 50) / 100 = 5.6 ms -> Avg FPS = 178.57
  assert_true(res.avg_frame_ms > 5.59 && res.avg_frame_ms < 5.61)
  assert_true(res.avg_fps > 178.5 && res.avg_fps < 178.6)
  // Median = 5.0 ms -> 200 FPS
  assert_true(res.p50_ms > 4.99 && res.p50_ms < 5.01)
  assert_true(res.median_fps > 199.9 && res.median_fps < 200.1)
  // Slowest 1% of 100 frames = top 1 frame = 50.0 ms -> 20 FPS
  assert_true(res.slow_1pct_ms > 49.99 && res.slow_1pct_ms < 50.01)
  assert_true(res.fps_1pct_low > 19.99 && res.fps_1pct_low < 20.01)
  // Slowest 0.1% of 100 frames = top 1 frame = 50.0 ms -> 20 FPS
  assert_true(res.fps_01pct_low > 19.99 && res.fps_01pct_low < 20.01)
  // Budget compliance: 98/100 <= 8.333ms and 98/100 <= 16.667ms
  assert_true(res.pct_within_60fps > 97.9 && res.pct_within_60fps < 98.1)
  assert_true(res.pct_within_120fps > 97.9 && res.pct_within_120fps < 98.1)
}

///|
test "simple and complex benchmark scenes mount cleanly with active animations" {
  @engine_core.clear_custom_animators()
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clear_batch_sink()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  // 1. Simple scene
  let app_simple = @engine_core.HeadlessApp::new(width=1280, height=720)
  @ui_protocol.set_direct_sink(fn(cmd) { app_simple.apply_command(cmd) })
  let phase_s = @ui_reactive.use_signal(true)
  let theme_s = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())
  let (_, scope_s) = @ui_reactive.with_scope(fn() {
    build_simple_scene(phase_s, theme_s)
  })
  app_simple.advance(ms=0.0)
  phase_s.set(false)
  app_simple.advance(ms=16.666)
  assert_true(app_simple.live_node_count() >= 20)
  assert_true(app_simple.active_animation_count() > 0)
  let fb_s = app_simple.render_framebuffer()
  assert_eq(fb_s.width(), 1280)
  assert_eq(fb_s.height(), 720)
  scope_s.dispose()

  // 2. Complex scene
  @engine_core.clear_custom_animators()
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let app_complex = @engine_core.HeadlessApp::new(width=1280, height=720)
  @ui_protocol.set_direct_sink(fn(cmd) { app_complex.apply_command(cmd) })
  let phase_c = @ui_reactive.use_signal(true)
  let theme_c = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())
  let (_, scope_c) = @ui_reactive.with_scope(fn() {
    build_complex_scene(phase_c, theme_c, card_count=36)
  })
  app_complex.advance(ms=0.0)
  phase_c.set(false)
  app_complex.advance(ms=16.666)
  assert_true(app_complex.live_node_count() >= 350)
  assert_true(app_complex.active_animation_count() > 20)
  let fb_c = app_complex.render_framebuffer()
  assert_eq(fb_c.width(), 1280)
  assert_eq(fb_c.height(), 720)
  scope_c.dispose()

  @ui_protocol.clear_direct_sink()
  @engine_core.clear_custom_animators()
  // Zero reactive diagnostics (no bare untracked .get() reads!)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
}
