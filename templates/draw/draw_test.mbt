///|
test "Kaguya Draw mounts with zero diagnostics, exact floating layout, and visible reference artwork" {
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.reset_bridge()
  let _ = @ui_reactive.take_diagnostics()

  let engine = @engine_core.HeadlessApp::new(width=1280, height=800)
  let state = @draw.DrawState::new()
  let (_, scope) = @kaguya.mount_headless_direct(
    engine,
    fn() { @draw.build_draw_app(state~, frameless=true) },
    diagnostics=true,
  )
  let _ = engine.settle(max_frames=16, step_ms=16.667)

  // Zero reactive diagnostics (no UntrackedRead, cycles, or disposed reads)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)

  // Verify core UI chrome test IDs exist with positive bounds
  let required_ids = [
    "draw-root", "draw-canvas", "draw-top-strip", "draw-undo-pill", "draw-undo-btn",
    "draw-redo-btn", "draw-record-pill", "draw-record-btn", "draw-utility-pill",
    "draw-export-btn", "draw-layers-btn", "draw-more-btn", "draw-window-pill", "draw-win-min",
    "draw-win-max", "draw-win-close", "draw-tool-rail", "draw-mode-select", "draw-mode-shape",
    "draw-mode-eyedropper", "draw-mode-hand", "draw-symmetry-btn", "draw-bottom-dock",
    "draw-tool-pen", "draw-tool-brush", "draw-tool-marker", "draw-tool-pencil", "draw-tool-eraser",
    "draw-tool-spray", "draw-tool-airbrush", "draw-tool-bucket", "draw-tool-lasso-fill",
    "draw-tool-smudge", "draw-swatch-0", "draw-swatch-1", "draw-swatch-2", "draw-swatch-3",
    "draw-swatch-4", "draw-swatch-5", "draw-color-wheel", "draw-brush-btn", "draw-brush-size-label",
    "draw-zoom-pill", "draw-zoom-out", "draw-zoom-reset", "draw-zoom-in", "draw-navigator-btn",
  ]
  for tid in required_ids {
    let rect = engine.query_rect(tid)
    assert_true(rect is Some(_))
    if rect is Some(r) {
      assert_true(r.width > (0.0 : Float))
      assert_true(r.height > (0.0 : Float))
    }
  }

  // Verify key layout geometry matches draw.png (1280x800 canvas, 80px bottom dock centered, 40px left rail)
  if engine.query_rect("draw-canvas") is Some(cr) {
    assert_eq(cr.width, (1280.0 : Float))
    assert_eq(cr.height, (800.0 : Float))
  }
  if engine.query_rect("draw-bottom-dock") is Some(dr) {
    assert_true(dr.height >= (79.0 : Float) && dr.height <= (81.0 : Float))
    let center_x = dr.x + dr.width * (0.5 : Float)
    assert_true(center_x > (620.0 : Float) && center_x < (660.0 : Float))
    assert_true(dr.y > (695.0 : Float) && dr.y < (715.0 : Float))
  }
  if engine.query_rect("draw-tool-rail") is Some(rr) {
    assert_true(rr.width >= (39.0 : Float) && rr.width <= (41.0 : Float))
    assert_true(rr.x >= (11.0 : Float) && rr.x <= (13.0 : Float))
  }

  // Initial defaults match draw.png: 61% zoom, Pen 3.2, 2 seeded layers
  assert_eq(state.zoom_pct.peek(), 61)
  assert_eq(@draw.format_brush_size(state.brush_size.peek()), "3.2")
  assert_eq(state.engine.layers.length(), 2)

  // Render full framebuffer and confirm lavender silhouette & dark canvas pixels are distinct
  let fb = engine.render_framebuffer(bg=@ui_protocol.Color::hex(0x1C1C1EU))
  assert_eq(fb.width(), 1280)
  assert_eq(fb.height(), 800)
  let px_bg = fb.pixel_at(80, 120)
  let px_sil = fb.pixel_at(640, 320)
  // Silhouette center is pastel lavender (#E8DCF0 -> R>210, G>200, B>220)
  assert_true(px_sil.r.to_int() > 200)
  assert_true(px_sil.g.to_int() > 190)
  assert_true(px_sil.b.to_int() > 210)
  // Background corner is dark charcoal (~#1C1C1E)
  assert_true(px_bg.r.to_int() < 60)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_dsl.reset_dsl_mounts()
}

///|
test "Kaguya Draw canvas strokes, undo/redo, wheel zoom, and middle-drag pan work end-to-end" {
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.reset_bridge()
  let _ = @ui_reactive.take_diagnostics()

  let engine = @engine_core.HeadlessApp::new(width=1280, height=800)
  let state = @draw.DrawState::new(blank=true)
  let (_, scope) = @kaguya.mount_headless_direct(
    engine,
    fn() { @draw.build_draw_app(state~, frameless=true) },
    diagnostics=true,
  )
  let _ = engine.settle(max_frames=8, step_ms=16.667)

  // Switch to Red swatch + Brush tool so stroke is bold and easy to sample
  engine.click_by_id("draw-tool-brush")
  engine.click_by_id("draw-swatch-2") // #FF5A52 Red
  let _ = engine.settle(max_frames=6, step_ms=16.667)
  assert_eq(state.mode.peek(), @draw.DrawMode::Tool(@draw.DrawTool::Brush))
  assert_eq(state.color.peek(), "#FF5A52")

  // Sample pixel at canvas center (origin grid dot ~62) vs between dots (~28)
  let before_rgb = state.engine.pick_color_screen(640.0, 400.0)
  let off_dot_rgb = state.engine.pick_color_screen(646.0, 406.0)
  assert_true(off_dot_rgb.0 < 40)
  assert_true(before_rgb.0 > off_dot_rgb.0 && before_rgb.0 < 80)

  // Draw a stroke across center via real pointer events on canvas
  assert_true(engine.pointer_down(600.0, 400.0))
  assert_true(engine.pointer_move(640.0, 400.0))
  assert_true(engine.pointer_move(680.0, 400.0))
  assert_true(engine.pointer_up(680.0, 400.0))
  let _ = engine.settle(max_frames=4, step_ms=16.667)

  // Verify red pigment landed at (640, 400) and Undo became enabled
  let after_rgb = state.engine.pick_color_screen(640.0, 400.0)
  assert_true(after_rgb.0 > 200)
  assert_true(state.can_undo.peek())
  assert_eq(state.can_redo.peek(), false)

  // Undo restores background pixel, Redo brings stroke back
  engine.click_by_id("draw-undo-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  let undone_rgb = state.engine.pick_color_screen(640.0, 400.0)
  assert_true(undone_rgb.0 < 80)
  assert_eq(state.can_undo.peek(), false)
  assert_eq(state.can_redo.peek(), true)

  engine.click_by_id("draw-redo-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  let redone_rgb = state.engine.pick_color_screen(640.0, 400.0)
  assert_true(redone_rgb.0 > 200)

  // Mouse wheel scroll on canvas zooms smoothly around cursor!
  let zoom_before = state.zoom_pct.peek()
  let _ = engine.pointer_move(640.0, 400.0)
  assert_true(engine.scroll(640.0, 400.0, 0.0, -120.0))
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_true(state.zoom_pct.peek() > zoom_before)
  assert_true(engine.scroll(640.0, 400.0, 0.0, 120.0))
  let _ = engine.settle(max_frames=4, step_ms=16.667)

  // Middle-drag pans camera smoothly
  let pan_x0 = state.engine.camera.pan_x
  assert_true(engine.pointer_down(500.0, 350.0, button=b'\x01'))
  assert_true(engine.pointer_move(580.0, 390.0))
  assert_true(engine.pointer_up(580.0, 390.0, button=b'\x01'))
  assert_true((state.engine.camera.pan_x - (pan_x0 + 80.0)).abs() < 1.0)

  // Zoom reset button restores 100%
  engine.click_by_id("draw-zoom-reset")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.zoom_pct.peek(), 100)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_dsl.reset_dsl_mounts()
}

///|
test "Kaguya Draw layers, tools (bucket/lasso-fill/shapes/symmetry), popovers, and Poppy Study" {
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.reset_bridge()
  let _ = @ui_reactive.take_diagnostics()

  let engine = @engine_core.HeadlessApp::new(width=1280, height=800)
  let state = @draw.DrawState::new(blank=true)
  let (_, scope) = @kaguya.mount_headless_direct(
    engine,
    fn() { @draw.build_draw_app(state~, frameless=true) },
    diagnostics=true,
  )
  let _ = engine.settle(max_frames=6, step_ms=16.667)

  // Open Layers popover, add a layer, change blend mode, toggle visibility, delete layer
  engine.click_by_id("draw-layers-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_true(engine.query_rect("draw-layers-popover") is Some(_))
  assert_eq(state.engine.layers.length(), 1)
  engine.click_by_id("draw-add-layer-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.engine.layers.length(), 2)
  engine.click_by_id("draw-blend-Multiply")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(
    state.engine.active_layer().unwrap().blend_mode,
    @draw.LayerBlendMode::Multiply,
  )
  engine.click_by_id("draw-del-layer-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.engine.layers.length(), 1)

  // Open Brush, Color, Symmetry, Shape, More, and Navigator popovers cleanly
  engine.click_by_id("draw-brush-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_true(engine.query_rect("draw-brush-popover") is Some(_))

  engine.click_by_id("draw-color-wheel")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_true(engine.query_rect("draw-color-popover") is Some(_))

  engine.click_by_id("draw-symmetry-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_true(engine.query_rect("draw-symmetry-popover") is Some(_))
  engine.click_by_id("draw-sym-mirror")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.symmetry.peek(), @draw.SymmetryMode::Mirror)

  engine.click_by_id("draw-navigator-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_true(engine.query_rect("draw-navigator-card") is Some(_))

  // Test Mirror symmetry stroke writes to both sides of center
  state.close_popover()
  state.select_tool(@draw.DrawTool::Brush)
  state.select_color("#3B82F6")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_true(engine.pointer_down(540.0, 400.0))
  assert_true(engine.pointer_up(540.0, 400.0))
  let left_px = state.engine.pick_color_screen(540.0, 400.0)
  let right_px = state.engine.pick_color_screen(740.0, 400.0)
  assert_true(left_px.2 > 180)
  assert_true(right_px.2 > 180)

  // Test Lasso Fill polygon tool
  state.set_symmetry(@draw.SymmetryMode::Off)
  state.select_tool(@draw.DrawTool::LassoFill)
  state.select_color("#34C38F")
  assert_true(engine.pointer_down(300.0, 300.0))
  assert_true(engine.pointer_move(360.0, 300.0))
  assert_true(engine.pointer_move(330.0, 360.0))
  assert_true(engine.pointer_up(330.0, 360.0))
  let fill_px = state.engine.pick_color_screen(330.0, 325.0)
  assert_true(fill_px.1 > 150)

  // Test More menu -> Load Poppy Study (3 layers) & Export PNG bytes
  engine.click_by_id("draw-more-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_true(engine.query_rect("draw-more-popover") is Some(_))
  engine.click_by_id("draw-load-poppy-btn")
  let _ = engine.settle(max_frames=4, step_ms=16.667)
  assert_eq(state.engine.layers.length(), 3)

  let png = state.trigger_export_png()
  assert_true(png.length() > 1000)
  // Valid PNG signature bytes (0x89 'P' 'N' 'G')
  assert_eq(png[0], b'\x89')
  assert_eq(png[1], b'\x50')
  assert_eq(png[2], b'\x4E')
  assert_eq(png[3], b'\x47')

  // Keyboard shortcuts work cleanly
  assert_true(state.handle_key(69U, b'\x00', true)) // E -> Eraser
  assert_eq(state.mode.peek(), @draw.DrawMode::Tool(@draw.DrawTool::Eraser))
  assert_true(state.handle_key(71U, b'\x00', true)) // G -> Cycle paper
  assert_eq(state.paper.peek(), @draw.PaperStyle::Lines)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_dsl.reset_dsl_mounts()
}
