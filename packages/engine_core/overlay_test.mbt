///|
test "PositionMode::Absolute and Fixed lay out without affecting parent flow size" {
  let arena = @engine_core.NodeArena::new()
  let root = @ui_protocol.NodeId::new(1U)
  let flow_child = @ui_protocol.NodeId::new(2U)
  let abs_child = @ui_protocol.NodeId::new(3U)
  let fixed_child = @ui_protocol.NodeId::new(4U)

  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      padding: Some(@ui_protocol.Edge::all(10.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=flow_child,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=flow_child, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(120.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=abs_child,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=abs_child, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Absolute),
      left: Some(8.0),
      right: Some(12.0),
      top: Some(50.0),
      height: Some(@ui_protocol.Size::Px(90.0)),
      z_index: Some(200),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=fixed_child,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=fixed_child, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Fixed),
      top: Some(0.0),
      right: Some(0.0),
      bottom: Some(0.0),
      left: Some(0.0),
      z_index: Some(500),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=flow_child, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=abs_child, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=fixed_child, index=-1),
  )
  arena.apply_command(@ui_protocol.Command::SetTestId(id=root, test_id="root"))
  arena.apply_command(
    @ui_protocol.Command::SetTestId(id=abs_child, test_id="abs"),
  )
  arena.apply_command(
    @ui_protocol.Command::SetTestId(id=fixed_child, test_id="fixed"),
  )

  arena.compute_layout(640.0, 480.0)
  // Root intrinsic size must reflect only flow_child (120 + 20, 40 + 20), ignoring overlays.
  let root_r = arena.layout_rect[arena.slot_by_test_id("root").unwrap()]
  assert_eq(root_r.width, (140.0 : Float))
  assert_eq(root_r.height, (60.0 : Float))

  // Absolute child stretches between left=8 and right=12 of root (140 - 20 = 120) at y=50.
  let abs_r = arena.layout_rect[arena.slot_by_test_id("abs").unwrap()]
  assert_eq(abs_r.x, (8.0 : Float))
  assert_eq(abs_r.y, (50.0 : Float))
  assert_eq(abs_r.width, (120.0 : Float))
  assert_eq(abs_r.height, (90.0 : Float))

  // Fixed child spans the full 640x480 viewport regardless of parent's small 140x60 rect.
  let fixed_r = arena.layout_rect[arena.slot_by_test_id("fixed").unwrap()]
  assert_eq(fixed_r.x, (0.0 : Float))
  assert_eq(fixed_r.y, (0.0 : Float))
  assert_eq(fixed_r.width, (640.0 : Float))
  assert_eq(fixed_r.height, (480.0 : Float))
}

///|
test "z_index controls paint order and intercepts hit-testing above overflowing siblings" {
  let arena = @engine_core.NodeArena::new()
  let root = @ui_protocol.NodeId::new(1U)
  let top_box = @ui_protocol.NodeId::new(2U)
  let dropdown = @ui_protocol.NodeId::new(3U)
  let bottom_btn = @ui_protocol.NodeId::new(4U)

  for id in [root, top_box, dropdown, bottom_btn] {
    arena.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      width: Some(@ui_protocol.Size::Px(300.0)),
      height: Some(@ui_protocol.Size::Px(200.0)),
    }),
  )
  // top_box occupies y=0..40; its absolute dropdown overflows to y=40..120 with z=200.
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=top_box, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=dropdown, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Absolute),
      top: Some(40.0),
      left: Some(0.0),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(80.0)),
      z_index: Some(200),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=dropdown, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x00FF00U)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::BindEvent(
      id=dropdown,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(200U),
    ),
  )
  // bottom_btn is a later sibling in tree order occupying y=40..120 at z=0.
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=bottom_btn, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(80.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=bottom_btn, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0xFF0000U)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::BindEvent(
      id=bottom_btn,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(10U),
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=top_box, child=dropdown, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=top_box, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=bottom_btn, index=-1),
  )

  arena.compute_layout(300.0, 200.0)

  // Hit-testing at (50, 70) must hit dropdown (z=200), NOT later sibling bottom_btn (z=0).
  let hit = arena.hit_test(50.0, 70.0, @ui_protocol.EventKind::Click)
  assert_true(hit is Some(_))
  assert_eq(hit.unwrap().handler_id, @ui_protocol.HandlerId::new(200U))

  // Paint order must place dropdown (green) AFTER bottom_btn (red) so pixel (50, 70) is green.
  let ops = arena.build_display_list(300.0, 200.0)
  let fb = @engine_core.rasterize_display_list(300, 200, ops)
  let px = fb.pixel_at(50, 70)
  assert_eq(px.r, b'\x00')
  assert_eq(px.g, b'\xFF')
  assert_eq(px.b, b'\x00')
}

///|
test "scaled container text preserves layout font size without glyph atlas churn or reflow jitter" {
  let arena = @engine_core.NodeArena::new()
  let root = @ui_protocol.NodeId::new(1U)
  let card = @ui_protocol.NodeId::new(2U)
  let label = @ui_protocol.NodeId::new(3U)
  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=card,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=label,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(320.0)),
      height: Some(@ui_protocol.Size::Px(180.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=card, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(240.0)),
      height: Some(@ui_protocol.Size::Px(80.0)),
      padding: Some(@ui_protocol.Edge::all(12.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetTextStyle(id=label, style={
      font_size: 16.0,
      weight: @ui_protocol.FontWeight::Bold,
      color: @ui_protocol.Color::hex(0x0F172AU),
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetText(id=label, content="Smooth Zoom"),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=card, child=label, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=card, index=-1),
  )
  arena.compute_layout(320.0, 180.0)

  let compiler = @engine_core.GpuSceneCompiler::new()
  let ops_full = arena.build_display_list(320.0, 180.0)
  let b_full = compiler.compile(320, 180, ops_full)
  let initial_glyphs = b_full.atlas_glyph_count
  assert_true(initial_glyphs > 0)

  // Step through multiple scale factors (0.25x -> 0.50x -> 0.78x): font_size stays unscaled,
  // glyph atlas count never grows, and 0 new glyphs are uploaded!
  for s in [(0.25 : Float), (0.50 : Float), (0.78 : Float)] {
    arena.apply_command(
      @ui_protocol.Command::SetTransform(
        id=card,
        transform=@ui_protocol.Transform2D::scale(s, s),
      ),
    )
    let ops = arena.build_display_list(320.0, 180.0)
    let mut saw_text = false
    for op in ops {
      if op is @engine_core.DisplayOp::DrawText(style~, scale_x~, scale_y~, ..) {
        saw_text = true
        assert_eq(style.font_size, (16.0 : Float))
        assert_eq(scale_x, s)
        assert_eq(scale_y, s)
      }
    }
    assert_true(saw_text)
    let batch = compiler.compile(320, 180, ops)
    assert_eq(batch.atlas_glyph_count, initial_glyphs)
    assert_eq(batch.atlas_uploads.length(), 0)
  }
}

///|
test "ErrorOverlay action bar hit-tests CopyAiContext, RewindHealthyFrame, and Dismiss" {
  let app = @engine_core.HeadlessApp::new(width=800, height=600)
  let overlay : @engine_core.ErrorOverlay = {
    title: "HMR Compile Error",
    message: "Unbound identifier `foo`",
    location: "app.mbt:12:5",
    details: "Check imports",
  }
  assert_true(overlay.format_ai_context().contains("HMR Compile Error"))
  assert_true(overlay.format_ai_context().contains("app.mbt:12:5"))

  let fired : Array[@engine_core.ErrorOverlayAction] = []
  app.set_error_overlay(Some(overlay))
  app.set_error_overlay_action_handler(Some(fn(act, _) { fired.push(act) }))

  let rects = @engine_core.error_overlay_action_rects(800.0, 600.0)
  assert_eq(rects.length(), 3)
  let (_, copy_r) = rects[0]
  let (_, rewind_r) = rects[1]
  let (_, dismiss_r) = rects[2]

  assert_eq(
    app.hit_test_error_overlay(copy_r.x + 8.0, copy_r.y + 8.0),
    Some(@engine_core.ErrorOverlayAction::CopyAiContext),
  )
  assert_eq(
    app.hit_test_error_overlay(rewind_r.x + 8.0, rewind_r.y + 8.0),
    Some(@engine_core.ErrorOverlayAction::RewindHealthyFrame),
  )
  assert_true(app.error_overlay() is Some(_))
  assert_eq(
    app.hit_test_error_overlay(dismiss_r.x + 8.0, dismiss_r.y + 8.0),
    Some(@engine_core.ErrorOverlayAction::Dismiss),
  )
  // Dismiss automatically clears the overlay.
  assert_true(app.error_overlay() is None)
  assert_eq(fired.length(), 3)

  // Keyboard shortcuts work identically when re-shown.
  app.set_error_overlay(Some(overlay))
  assert_eq(
    app.handle_error_overlay_key(@ui_protocol.KEY_ESCAPE),
    Some(@engine_core.ErrorOverlayAction::Dismiss),
  )
  assert_true(app.error_overlay() is None)
}

///|
test "Dev Inspector HUD renders causal signal panel and 60-frame Rewind scrubber with hit-testing" {
  let app = @engine_core.HeadlessApp::new(width=800, height=600)
  assert_true(app.toggle_inspector())
  app.set_inspector_reactive_summary("Reactive: 2S / 1M / 3E")
  app.set_inspector_signals([
    {
      path: "root/counter#0",
      key: "count",
      value_preview: "42",
      source_loc: "app.mbt:18",
      effects_ran: 2,
    },
  ])
  app.set_inspector_rewind({
    total_frames: 60,
    active_index: 59,
    frame_label: "click @inc",
  })
  let ops = app.build_display_list()
  let mut saw_causal = false
  let mut saw_rewind = false
  for op in ops {
    if op is @engine_core.DisplayOp::DrawText(content~, ..) {
      if content.contains("count=42") {
        saw_causal = true
      }
      if content.contains("Rewind 60/60") {
        saw_rewind = true
      }
    }
  }
  assert_true(saw_causal)
  assert_true(saw_rewind)

  // Clicking near the left end of the rewind scrubber jumps back near frame 0.
  let scrub_hit = app.inspector_hit_test_rewind(450.0, 578.0)
  assert_true(scrub_hit is Some(_))
  assert_true(scrub_hit.unwrap() <= 5)
  assert_eq(app.inspector_config().rewind.active_index, scrub_hit.unwrap())
}

///|
test "DOM two-phase hit-test: overlay mask blocks PointerDown/Click/Scroll click-through and supports pointer_events_none opt-in" {
  let arena = @engine_core.NodeArena::new()
  let root = @ui_protocol.NodeId::new(1U)
  let scroll = @ui_protocol.NodeId::new(2U)
  let under_btn = @ui_protocol.NodeId::new(3U)
  let backdrop = @ui_protocol.NodeId::new(4U)
  let passthrough_wrap = @ui_protocol.NodeId::new(5U)
  let floating_card = @ui_protocol.NodeId::new(6U)

  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=scroll,
      kind=@ui_protocol.NodeKind::Scroll,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=under_btn,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=backdrop,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=passthrough_wrap,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=floating_card,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )

  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(400.0)),
      height: Some(@ui_protocol.Size::Px(300.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=scroll, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(400.0)),
      height: Some(@ui_protocol.Size::Px(300.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=under_btn, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(80.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::BindEvent(
      id=under_btn,
      kind=@ui_protocol.EventKind::PointerDown,
      handler_id=@ui_protocol.HandlerId::new(11U),
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::BindEvent(
      id=under_btn,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(12U),
    ),
  )

  // Backdrop covers full viewport at z=500 and ONLY binds Click (NOT PointerDown).
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=backdrop, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Fixed),
      top: Some(0.0),
      right: Some(0.0),
      bottom: Some(0.0),
      left: Some(0.0),
      z_index: Some(500),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::BindEvent(
      id=backdrop,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(50U),
    ),
  )

  // Pass-through floating wrapper at z=900 with interactive child card at (220..360, 10..60).
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=passthrough_wrap, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Fixed),
      top: Some(0.0),
      right: Some(0.0),
      left: Some(0.0),
      height: Some(@ui_protocol.Size::Px(80.0)),
      z_index: Some(900),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=passthrough_wrap, style={
      ..@ui_protocol.VisualStyle::empty(),
      pointer_events_none: Some(true),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=floating_card, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Absolute),
      left: Some(220.0),
      top: Some(10.0),
      width: Some(@ui_protocol.Size::Px(140.0)),
      height: Some(@ui_protocol.Size::Px(50.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=floating_card, style={
      ..@ui_protocol.VisualStyle::empty(),
      pointer_events_none: Some(false),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::BindEvent(
      id=floating_card,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(90U),
    ),
  )

  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=scroll, child=under_btn, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=scroll, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=backdrop, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=passthrough_wrap,
      child=floating_card,
      index=-1,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=root,
      child=passthrough_wrap,
      index=-1,
    ),
  )
  arena.compute_layout(400.0, 300.0)

  // 1) Over under_btn (50, 40): backdrop blocks PointerDown from piercing to under_btn!
  assert_true(
    arena.hit_test(50.0, 40.0, @ui_protocol.EventKind::PointerDown) is None,
  )
  // Click hits backdrop (handler 50), NOT under_btn (handler 12)
  assert_eq(
    arena
    .hit_test(50.0, 40.0, @ui_protocol.EventKind::Click)
    .map(fn(h) { h.handler_id }),
    Some(@ui_protocol.HandlerId::new(50U)),
  )
  // Scroll is also blocked by backdrop (does not pierce through to background Scroll)
  assert_true(arena.hit_test_scroll_slot(50.0, 40.0) is None)

  // 2) Over floating_card (260, 30) inside pointer_events_none wrapper: opt-in child IS hit!
  assert_eq(
    arena
    .hit_test(260.0, 30.0, @ui_protocol.EventKind::Click)
    .map(fn(h) { h.handler_id }),
    Some(@ui_protocol.HandlerId::new(90U)),
  )
}

///|
test "HeadlessApp::advance immediately relayouts when frame_step removes an exiting node" {
  @ui_protocol.reset_bridge()
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let alert_node = @ui_protocol.NodeId::new(2U)
  let sibling = @ui_protocol.NodeId::new(3U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=alert_node,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=sibling,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      width: Some(@ui_protocol.Size::Px(400.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=alert_node, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(400.0)),
      height: Some(@ui_protocol.Size::Px(60.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=sibling, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(400.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=alert_node, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=sibling, index=-1),
  )
  app.advance(ms=16.0)
  assert_eq(app.arena().layout_rect_of(sibling).unwrap().y, (60.0 : Float))

  // Simulate exit transition finishing on frame_step: remove alert_node & stop frame timer.
  let removed : Ref[Bool] = Ref(false)
  @ui_protocol.begin_frame_timer()
  @ui_protocol.set_frame_step_hook(
    Some(fn(_dt) {
      if !removed.val {
        removed.val = true
        @ui_protocol.end_frame_timer()
        app.apply_command(@ui_protocol.Command::RemoveNode(id=alert_node))
      }
    }),
  )
  app.advance(ms=16.0)
  @ui_protocol.set_frame_step_hook(None)
  // Sibling must IMMEDIATELY collapse to y=0.0 on the exact same advance() frame!
  assert_eq(app.arena().layout_rect_of(sibling).unwrap().y, (0.0 : Float))
  assert_eq(app.stats().idle_skipped, false)
}

///|
test "auto-sized overlays and flex columns shrink-wrap Size::Fill children and stretch them on layout" {
  let arena = @engine_core.NodeArena::new()
  let root = @ui_protocol.NodeId::new(1U)
  let row_box = @ui_protocol.NodeId::new(2U)
  let auto_col = @ui_protocol.NodeId::new(3U)
  let col_div = @ui_protocol.NodeId::new(4U)
  let col_leaf = @ui_protocol.NodeId::new(5U)
  let pop = @ui_protocol.NodeId::new(6U)
  let pop_hdr = @ui_protocol.NodeId::new(7U)
  let pop_hdr_leaf = @ui_protocol.NodeId::new(8U)
  let pop_div = @ui_protocol.NodeId::new(9U)
  let pop_body = @ui_protocol.NodeId::new(10U)
  let pop_body_leaf = @ui_protocol.NodeId::new(11U)

  for
    id in [
      root, row_box, auto_col, col_div, col_leaf, pop, pop_hdr, pop_hdr_leaf, pop_div,
      pop_body, pop_body_leaf,
    ] {
    arena.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=row_box, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Row),
      width: Some(@ui_protocol.Size::Fill),
    }),
  )
  // Auto-width column inside a Fill row containing a Fill divider and a 90px leaf
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=auto_col, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=col_div, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Px(1.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=col_leaf, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(90.0)),
      height: Some(@ui_protocol.Size::Px(20.0)),
    }),
  )
  // Auto-width Fixed overlay (like Popover with header + divider + body)
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=pop, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Fixed),
      direction: Some(@ui_protocol.Direction::Column),
      left: Some(20.0),
      top: Some(20.0),
      z_index: Some(750),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=pop_hdr, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      width: Some(@ui_protocol.Size::Fill),
      padding: Some(@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=14.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=pop_hdr_leaf, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(110.0)),
      height: Some(@ui_protocol.Size::Px(18.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=pop_div, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Px(1.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=pop_body, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      width: Some(@ui_protocol.Size::Fill),
      padding: Some(@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=14.0)),
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=pop_body_leaf, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(40.0)),
      height: Some(@ui_protocol.Size::Px(18.0)),
    }),
  )

  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=auto_col, child=col_leaf, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=auto_col, child=col_div, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=row_box, child=auto_col, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=pop_hdr,
      child=pop_hdr_leaf,
      index=-1,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=pop_body,
      child=pop_body_leaf,
      index=-1,
    ),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=pop, child=pop_hdr, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=pop, child=pop_div, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=pop, child=pop_body, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=row_box, index=-1),
  )
  arena.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=pop, index=-1),
  )

  arena.compute_layout(1280.0, 720.0)

  // Auto-width column must shrink-wrap to 90px (NOT 1280px), and its Fill divider stretches to 90px.
  assert_eq(arena.layout_rect_of(auto_col).unwrap().width, (90.0 : Float))
  assert_eq(arena.layout_rect_of(col_div).unwrap().width, (90.0 : Float))

  // Auto-width Fixed popover must shrink-wrap to max(110+28, 40+28) = 138px (NOT 1280px),
  // and its Fill header, divider, and body must all stretch to 138px.
  assert_eq(arena.layout_rect_of(pop).unwrap().width, (138.0 : Float))
  assert_eq(arena.layout_rect_of(pop_hdr).unwrap().width, (138.0 : Float))
  assert_eq(arena.layout_rect_of(pop_div).unwrap().width, (138.0 : Float))
  assert_eq(arena.layout_rect_of(pop_body).unwrap().width, (138.0 : Float))
}
