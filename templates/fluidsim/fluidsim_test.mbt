///|
test "fluidsim template mounts with zero diagnostics, correct HUD geometry, and renders varied RGBA" {
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.reset_bridge()
  let _ = @ui_reactive.take_diagnostics()

  let engine = @engine_core.HeadlessApp::new(width=1280, height=800)
  let state = @fluidsim.FluidSimState::new(
    render_w=160,
    render_h=100,
    bake_w=120,
    bake_h=90,
  )
  let (_, scope) = @kaguya.mount_headless_direct(
    engine,
    fn() { @fluidsim.build_fluidsim_app(state~, frameless=true) },
    diagnostics=true,
  )
  let _ = engine.settle(max_frames=8, step_ms=16.667)

  // Strictly zero reactive diagnostics (no UntrackedRead, cycles, or disposed reads)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)

  // Verify core HUD elements exist with positive laid-out geometry
  let required_ids = [
    "fluidsim-root", "fluidsim-viewport", "fluidsim-top-strip", "fluidsim-scene-pill",
    "fluidsim-scene-water", "fluidsim-scene-slime", "fluidsim-scene-lava", "fluidsim-transport-pill",
    "fluidsim-play-btn", "fluidsim-step-btn", "fluidsim-reset-btn", "fluidsim-telemetry-btn",
    "fluidsim-inspector-pill", "fluidsim-debugger-btn", "fluidsim-hdr-btn", "fluidsim-settings-btn",
    "fluidsim-shortcuts-btn", "fluidsim-window-pill", "fluidsim-win-min", "fluidsim-win-max",
    "fluidsim-win-close", "fluidsim-tool-rail", "fluidsim-tool-orbit", "fluidsim-tool-stir",
    "fluidsim-tool-pull", "fluidsim-tool-pour", "fluidsim-tool-drain", "fluidsim-tool-obstacle",
    "fluidsim-clear-obstacles",
  ]
  for tid in required_ids {
    let rect = engine.query_rect(tid)
    assert_true(rect is Some(_))
    if rect is Some(r) {
      assert_true(r.width > (0.0 : Float))
      assert_true(r.height > (0.0 : Float))
    }
  }

  // Settings panel and popovers are collapsed by default to match `fluidsim.png`
  assert_true(engine.query_rect("fluidsim-settings-panel") is None)
  assert_true(engine.query_rect("fluidsim-debugger-popover") is None)
  assert_true(engine.query_rect("fluidsim-shortcuts-popover") is None)
  assert_true(engine.query_rect("fluidsim-timings-popover") is None)

  // Verify fullscreen 1280x800 viewport geometry
  if engine.query_rect("fluidsim-viewport") is Some(vr) {
    assert_true(vr.width >= (1279.0 : Float))
    assert_true(vr.height >= (799.0 : Float))
  }

  // Render full 1280x800 framebuffer and verify rich varied scene pixels
  let fb = engine.render_framebuffer(bg=@ui_protocol.Color::hex(0x0B0D10U))
  assert_eq(fb.width(), 1280)
  assert_eq(fb.height(), 800)
  let p_cliff = fb.pixel_at(160, 140)
  let p_water = fb.pixel_at(280, 620)
  let p_sand = fb.pixel_at(1040, 560)
  assert_true(p_cliff != p_sand || p_water != p_sand)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_dsl.reset_dsl_mounts()
}

///|
test "fluidsim scene switching, transport, popovers, settings panel, and debug views work cleanly" {
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.reset_bridge()
  let _ = @ui_reactive.take_diagnostics()

  let engine = @engine_core.HeadlessApp::new(width=1280, height=800)
  let state = @fluidsim.FluidSimState::new(
    render_w=128,
    render_h=80,
    bake_w=96,
    bake_h=72,
  )
  let (_, scope) = @kaguya.mount_headless_direct(
    engine,
    fn() { @fluidsim.build_fluidsim_app(state~, frameless=true) },
    diagnostics=true,
  )
  let _ = engine.settle(max_frames=6, step_ms=16.667)

  // Scene switching: Water -> Slime -> Lava -> Water
  assert_eq(state.scene.peek(), @fluidsim.SceneId::Water)
  engine.click_by_id("fluidsim-scene-slime")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.scene.peek(), @fluidsim.SceneId::Slime)
  engine.click_by_id("fluidsim-scene-lava")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.scene.peek(), @fluidsim.SceneId::Lava)
  engine.click_by_id("fluidsim-scene-water")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.scene.peek(), @fluidsim.SceneId::Water)

  // Pause, Step, Reset
  assert_eq(state.paused.peek(), false)
  engine.click_by_id("fluidsim-play-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.paused.peek(), true)
  let t_before = state.sim_time
  engine.click_by_id("fluidsim-step-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_true(state.sim_time > t_before)
  assert_eq(state.paused.peek(), true)
  engine.click_by_id("fluidsim-reset-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)

  // HDR toggle
  assert_eq(state.hdr.peek(), false)
  engine.click_by_id("fluidsim-hdr-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.hdr.peek(), true)

  // Debugger popover + switching debug views (verify compact bounded on-screen geometry!)
  engine.click_by_id("fluidsim-debugger-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  if engine.query_rect("fluidsim-debugger-popover") is Some(pr) {
    assert_true(pr.x >= (500.0 : Float))
    assert_true(pr.width >= (490.0 : Float) && pr.width <= (510.0 : Float))
    assert_true(pr.x + pr.width <= (1280.0 : Float))
    if engine.query_rect("fluidsim-debug-final") is Some(ir) {
      assert_true(ir.x >= pr.x && ir.x + ir.width <= pr.x + pr.width)
    } else {
      assert_true(false)
    }
  } else {
    assert_true(false)
  }
  engine.click_by_id("fluidsim-debug-normals")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.debug_view.peek(), @fluidsim.DebugView::SurfaceNormals)
  engine.click_by_id("fluidsim-debug-depth")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.debug_view.peek(), @fluidsim.DebugView::FluidDepth)
  engine.click_by_id("fluidsim-debug-final")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.debug_view.peek(), @fluidsim.DebugView::Final)

  // Shortcuts popover
  engine.click_by_id("fluidsim-shortcuts-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_true(engine.query_rect("fluidsim-shortcuts-popover") is Some(_))

  // Timings popover
  engine.click_by_id("fluidsim-telemetry-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_true(engine.query_rect("fluidsim-timings-popover") is Some(_))

  // Settings panel + tab switches + switches
  engine.click_by_id("fluidsim-settings-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_true(engine.query_rect("fluidsim-settings-panel") is Some(_))
  engine.click_by_id("fluidsim-settings-tab-Surface")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.settings_tab.peek(), @fluidsim.SettingsTab::Surface)
  engine.click_by_id("fluidsim-settings-tab-Post")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.settings_tab.peek(), @fluidsim.SettingsTab::Post)
  engine.click_by_id("fluidsim-settings-tab-Fluid")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.settings_tab.peek(), @fluidsim.SettingsTab::Fluid)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_dsl.reset_dsl_mounts()
}

///|
test "fluidsim interactive tools (stir, pour, drop obstacle, trash), camera orbit/zoom, and keyboard shortcuts" {
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.reset_bridge()
  let _ = @ui_reactive.take_diagnostics()

  let state = @fluidsim.FluidSimState::new(
    render_w=120,
    render_h=75,
    bake_w=96,
    bake_h=72,
  )

  // Drop obstacle adds boulder & trash clears it
  assert_eq(state.obstacle_count.peek(), 0)
  state.set_tool(@fluidsim.ToolKind::Obstacle)
  state.apply_tool_at_world((-0.35 : Float), (0.20 : Float), (0.02 : Float))
  assert_eq(state.obstacle_count.peek(), 1)
  state.apply_tool_at_world((-0.65 : Float), (0.35 : Float), (0.02 : Float))
  assert_eq(state.obstacle_count.peek(), 2)
  state.clear_obstacles()
  assert_eq(state.obstacle_count.peek(), 0)

  // Pour increases fluid depth and foam at world coordinate
  let before_depth = @fluidsim.sample_sim_field(
    state.fluid_depth,
    state.sim_w,
    state.sim_h,
    (-0.55 : Float),
    (0.30 : Float),
  )
  state.set_tool(@fluidsim.ToolKind::Pour)
  state.apply_tool_at_world((-0.55 : Float), (0.30 : Float), (0.04 : Float))
  let after_depth = @fluidsim.sample_sim_field(
    state.fluid_depth,
    state.sim_w,
    state.sim_h,
    (-0.55 : Float),
    (0.30 : Float),
  )
  assert_true(after_depth > before_depth)

  // Stir injects velocity & foam
  state.set_tool(@fluidsim.ToolKind::Stir)
  state.apply_tool_at_world((-0.50 : Float), (0.25 : Float), (0.04 : Float))
  let foam_val = @fluidsim.sample_sim_field(
    state.fluid_foam,
    state.sim_w,
    state.sim_h,
    (-0.50 : Float),
    (0.25 : Float),
  )
  assert_true(foam_val > (0.05 : Float))

  // Camera orbit and wheel zoom
  let yaw0 = state.camera.yaw
  let dist0 = state.camera.dist
  state.orbit_camera((40.0 : Float), (-20.0 : Float))
  assert_true(state.camera.yaw != yaw0)
  state.zoom_camera((-120.0 : Float))
  assert_true(state.camera.dist < dist0)

  // Keyboard shortcuts
  assert_true(state.handle_key(50U, b'\x00', true))
  assert_eq(state.tool.peek(), @fluidsim.ToolKind::Stir)
  assert_true(state.handle_key(50U, @ui_protocol.KEY_MOD_CTRL, true))
  assert_eq(state.scene.peek(), @fluidsim.SceneId::Slime)
  assert_true(state.handle_key(51U, @ui_protocol.KEY_MOD_CTRL, true))
  assert_eq(state.scene.peek(), @fluidsim.SceneId::Lava)
  assert_true(state.handle_key(49U, @ui_protocol.KEY_MOD_CTRL, true))
  assert_eq(state.scene.peek(), @fluidsim.SceneId::Water)
  assert_true(state.handle_key(70U, b'\x00', true))
  assert_eq(state.debug_view.peek(), @fluidsim.DebugView::FluidDepth)
  assert_true(state.handle_key(70U, @ui_protocol.KEY_MOD_SHIFT, true))
  assert_eq(state.debug_view.peek(), @fluidsim.DebugView::Final)
  assert_true(state.handle_key(72U, b'\x00', true))
  assert_eq(state.hdr.peek(), true)
  assert_true(state.handle_key(@ui_protocol.KEY_TAB, b'\x00', true))
  assert_eq(state.panel_open.peek(), true)
  assert_true(state.handle_key(63U, b'\x00', true))
  assert_eq(state.popover.peek(), @fluidsim.PopoverKind::Shortcuts)
  assert_true(state.handle_key(@ui_protocol.KEY_ESCAPE, b'\x00', true))
  assert_eq(state.popover.peek(), @fluidsim.PopoverKind::None)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
}
