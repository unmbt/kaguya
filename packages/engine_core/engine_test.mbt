///|
test "dirty bitmask prunes clean sibling subtrees on leaf update" {
  let app = @engine_core.HeadlessApp::new(width=800, height=600)
  let root = @ui_protocol.NodeId::new(1U)
  let branch_a = @ui_protocol.NodeId::new(2U)
  let leaf_a = @ui_protocol.NodeId::new(3U)
  let branch_b = @ui_protocol.NodeId::new(4U)
  let leaf_b = @ui_protocol.NodeId::new(5U)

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
      id=branch_a,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=leaf_a,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=branch_b,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=leaf_b,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=branch_a, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=branch_a, child=leaf_a, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=branch_b, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=branch_b, child=leaf_b, index=-1),
  )
  app.apply_command(@ui_protocol.Command::SetText(id=leaf_a, content="A"))
  app.apply_command(@ui_protocol.Command::SetText(id=leaf_b, content="B"))

  // Initial mount visits all 5 nodes.
  app.advance(ms=16.666)
  assert_eq(app.stats().visited_nodes, 5)
  assert_eq(app.stats().skipped_subtrees, 0)

  // Steady-state frame with no mutations skips the entire root subtree in O(1).
  app.advance(ms=16.666)
  assert_eq(app.stats().visited_nodes, 0)
  assert_eq(app.stats().skipped_subtrees, 1)

  // Updating leaf_b visits ONLY root -> branch_b -> leaf_b (3 nodes) and skips branch_a completely.
  app.apply_command(@ui_protocol.Command::SetText(id=leaf_b, content="B2"))
  app.advance(ms=16.666)
  assert_eq(app.stats().visited_nodes, 3)
  assert_eq(app.stats().skipped_subtrees, 1)
  assert_eq(app.arena().node_text(leaf_b), Some("B2"))
}

///|
test "visual style mutation sets paint dirty without triggering layout" {
  let app = @engine_core.HeadlessApp::new()
  let n1 = @ui_protocol.NodeId::new(1U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=n1,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.advance()
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=n1, style={
      bg_color: Some(@ui_protocol.Color::hex(0x38BDF8U)),
      radius: None,
      opacity: None,
      border_width: None,
      border_color: None,
    }),
  )
  assert_eq(app.arena().node_dirty_self(n1), @engine_core.DIRTY_PAINT)
  app.advance()
  assert_eq(app.stats().layout_nodes, 0)
  assert_eq(app.stats().paint_nodes, 1)
}

///|
test "node removal recycles arena slots with incremented generation" {
  let arena = @engine_core.NodeArena::new()
  let n1 = @ui_protocol.NodeId::new(1U)
  let n2 = @ui_protocol.NodeId::new(2U)
  let n3 = @ui_protocol.NodeId::new(3U)
  let _ = arena.create_node(n1, @ui_protocol.NodeKind::Box)
  let slot2 = arena.create_node(n2, @ui_protocol.NodeKind::Text)
  arena.insert_child(n1, n2, -1)
  assert_eq(arena.live_node_count(), 2)
  assert_eq(arena.slot_generation(slot2), 1U)

  arena.remove_node(n2)
  assert_eq(arena.live_node_count(), 1)

  // Next allocation reuses the freed slot with zero array growth and bumped generation.
  let slot3 = arena.create_node(n3, @ui_protocol.NodeKind::Text)
  assert_eq(slot3, slot2)
  assert_eq(arena.slot_capacity(), 2)
  assert_eq(arena.slot_generation(slot3), 2U)
}

///|
test "headless app applies encoded binary batch and dumps deterministic tree" {
  let writer = @ui_protocol.CommandWriter::new()
  let root = @ui_protocol.NodeId::new(1U)
  let title = @ui_protocol.NodeId::new(2U)
  writer.write_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=1U,
    ),
  )
  writer.write_command(
    @ui_protocol.Command::MarkComponentBoundary(
      id=root,
      component_id="app/home::banner",
      instance_path="root/banner#0",
    ),
  )
  writer.write_command(
    @ui_protocol.Command::CreateNode(
      id=title,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=1U,
    ),
  )
  writer.write_command(
    @ui_protocol.Command::SetText(id=title, content="Kaguya"),
  )
  writer.write_command(
    @ui_protocol.Command::InsertChild(parent=root, child=title, index=-1),
  )

  let app = @engine_core.HeadlessApp::new()
  let count = app.apply_binary_batch(writer.finish())
  assert_eq(count, 5)
  app.advance(ms=16.0)
  assert_eq(app.virtual_time_ms(), 16.0)
  assert_eq(app.frame_count(), 1)
  assert_eq(app.dump_tree(), "Box#1 [app/home::banner]\n  Text#2 \"Kaguya\"\n")
}

///|
test "flexbox layout computes exact geometry and hit-testing dispatches clicks" {
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let btn_a = @ui_protocol.NodeId::new(2U)
  let btn_b = @ui_protocol.NodeId::new(3U)

  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      direction: Some(@ui_protocol.Direction::Row),
      gap: Some(10.0),
      padding: Some(@ui_protocol.Edge::all(16.0)),
      align: Some(@ui_protocol.Align::Start),
      justify: Some(@ui_protocol.Justify::Start),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
      flex_grow: None,
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=btn_a,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=btn_a, style={
      direction: None,
      gap: None,
      padding: None,
      align: None,
      justify: None,
      width: Some(@ui_protocol.Size::Px(100.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
      flex_grow: None,
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=btn_a, style={
      bg_color: Some(@ui_protocol.Color::hex(0x4F46E5U)),
      radius: Some(8.0),
      opacity: None,
      border_width: None,
      border_color: None,
    }),
  )
  app.apply_command(@ui_protocol.Command::SetTestId(id=btn_a, test_id="btn-a"))
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=btn_a,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(11U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=btn_b,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=btn_b, style={
      direction: None,
      gap: None,
      padding: None,
      align: None,
      justify: None,
      width: Some(@ui_protocol.Size::Px(120.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
      flex_grow: None,
    }),
  )
  app.apply_command(@ui_protocol.Command::SetTestId(id=btn_b, test_id="btn-b"))
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=btn_b,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(22U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn_a, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn_b, index=-1),
  )

  let hits : Array[UInt32] = []
  app.set_event_dispatcher(fn(hid, _) { hits.push(hid.value) })
  app.advance()

  assert_eq(
    app.query_rect("btn-a"),
    Some({ x: 16.0, y: 16.0, width: 100.0, height: 40.0, }),
  )
  assert_eq(
    app.query_rect("btn-b"),
    Some({ x: 126.0, y: 16.0, width: 120.0, height: 40.0, }),
  )

  app.click_by_id("btn-a")
  app.click_by_id("btn-b")
  assert_eq(hits, [11U, 22U])

  // Software rasterizer + PNG encoding produces a valid PNG header and non-background pixels.
  let fb = app.render_framebuffer()
  let center_pixel = fb.pixel_at(50, 36)
  assert_eq(center_pixel, @ui_protocol.Color::hex(0x4F46E5U))
  let png = app.render_png_bytes()
  assert_true(png.length() > 64)
  assert_eq(png[0], b'\x89')
  assert_eq(png[1], b'\x50')
  assert_eq(png[2], b'\x4E')
  assert_eq(png[3], b'\x47')
  // Identical render produces 0 pixel diffs; adding an error overlay changes pixels visibly.
  let fb2 = app.render_framebuffer()
  let same_diff = @engine_core.diff_framebuffer(fb, fb2)
  assert_eq(same_diff.different_pixels, 0)
  app.set_error_overlay(
    Some({
      title: "HMR Runtime Error",
      message: "ReferenceError: oops",
      location: "counter.mbt:12",
      details: "Rolled back cleanly",
    }),
  )
  let fb_err = app.render_framebuffer()
  let err_diff = @engine_core.diff_framebuffer(fb, fb_err)
  assert_true(err_diff.different_pixels > 1000)
}

///|
test "arena snapshot rollback restores tree and replace_subtree preserves scroll and focus" {
  let arena = @engine_core.NodeArena::new()
  let root = @ui_protocol.NodeId::new(1U)
  let scroller = @ui_protocol.NodeId::new(2U)
  let old_child = @ui_protocol.NodeId::new(3U)
  let new_child = @ui_protocol.NodeId::new(4U)

  let _ = arena.create_node(root, @ui_protocol.NodeKind::Box)
  let _ = arena.create_node(scroller, @ui_protocol.NodeKind::Scroll)
  let _ = arena.create_node(old_child, @ui_protocol.NodeKind::Box)
  arena.insert_child(root, scroller, -1)
  arena.insert_child(root, old_child, -1)
  arena.set_scroll_offset(old_child, 0.0, 128.5)
  arena.set_focus(old_child)

  let snap = arena.clone_snapshot()
  let _ = arena.create_node(new_child, @ui_protocol.NodeKind::Box)
  arena.replace_subtree(root, old_child, new_child)
  assert_eq(arena.scroll_offset(new_child), (0.0, 128.5))
  assert_eq(arena.focused_node_id(), Some(new_child))

  // Restore snapshot rolls back atomically to pre-swap tree.
  arena.restore_from(snap)
  assert_eq(arena.focused_node_id(), Some(old_child))
  assert_eq(arena.slot_of(new_child), None)
  assert_true(arena.slot_of(old_child) is Some(_))
}
