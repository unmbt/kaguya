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
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Row),
      gap: Some(10.0),
      padding: Some(@ui_protocol.Edge::all(16.0)),
      align: Some(@ui_protocol.Align::Start),
      justify: Some(@ui_protocol.Justify::Start),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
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
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(100.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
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
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(120.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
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

///|
test "120hz spring track animates with zero js callbacks, preserves velocity on interruption, and auto-sleeps" {
  let app = @engine_core.HeadlessApp::new(width=400, height=200)
  let dispatched_callbacks : Ref[Int32] = Ref(0)
  app.set_event_dispatcher(fn(_, _) {
    dispatched_callbacks.val = dispatched_callbacks.val + 1
  })

  let root = @ui_protocol.NodeId::new(1U)
  let box_id = @ui_protocol.NodeId::new(2U)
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
      id=box_id,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=box_id, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=box_id, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(40.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=box_id, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::rgb(37, 99, 235)),
      opacity: Some(1.0),
    }),
  )
  // Configure spring transition on transform + visual properties.
  app.apply_command(
    @ui_protocol.Command::SetTransition(
      id=box_id,
      prop_bits=@engine_core.ANIM_BIT_ALL,
      transition=@ui_protocol.Transition::spring(
        stiffness=280.0,
        damping=24.0,
        mass=1.0,
      ),
    ),
  )
  app.advance(ms=8.333)
  assert_eq(app.active_animation_count(), 0)
  let fb_start = app.render_framebuffer()

  // Trigger target x = 240.0 -> spawns exactly 1 track (tx).
  app.apply_command(
    @ui_protocol.Command::SetTransform(id=box_id, transform={
      ..@ui_protocol.Transform2D::identity(),
      tx: 240.0,
    }),
  )
  assert_eq(app.active_animation_count(), 1)
  let cap_after_first = app.arena().animation_track_capacity()
  assert_eq(cap_after_first, 1)

  // Step 12 frames at 120Hz (~100ms): must be mid-flight with positive velocity and 0 callbacks.
  for _ in 0..<12 {
    app.advance(ms=8.333)
  }
  let mid_tx = match app.arena().transform_of(box_id) {
    Some(tr) => tr.tx
    None => (0.0 : Float)
  }
  let mid_vel = match
    app.arena().animation_velocity_of(box_id, @engine_core.ANIM_PROP_TX) {
    Some(v) => v
    None => (0.0 : Float)
  }
  assert_true(mid_tx > (40.0 : Float) && mid_tx < (230.0 : Float))
  assert_true(mid_vel > (50.0 : Float))
  assert_eq(dispatched_callbacks.val, 0)
  let fb_mid = app.render_framebuffer()
  assert_true(
    @engine_core.diff_framebuffer(fb_start, fb_mid).different_pixels > 0,
  )

  // Interrupt mid-flight: reverse target back to 0.0 -> must preserve positive velocity and reuse slot!
  app.apply_command(
    @ui_protocol.Command::SetTransform(id=box_id, transform={
      ..@ui_protocol.Transform2D::identity(),
      tx: 0.0,
    }),
  )
  assert_eq(app.arena().animation_track_capacity(), cap_after_first)
  let vel_at_interrupt = match
    app.arena().animation_velocity_of(box_id, @engine_core.ANIM_PROP_TX) {
    Some(v) => v
    None => (0.0 : Float)
  }
  assert_eq(vel_at_interrupt, mid_vel)

  // Step 120 frames (1 second at 120Hz): settles at 0.0 and auto-sleeps with 0 callbacks.
  for _ in 0..<120 {
    app.advance(ms=8.333)
  }
  assert_eq(app.active_animation_count(), 0)
  assert_eq(dispatched_callbacks.val, 0)
  let settled_tx = match app.arena().transform_of(box_id) {
    Some(tr) => tr.tx
    None => (-1.0 : Float)
  }
  assert_eq(settled_tx, (0.0 : Float))
  // Capacity never grew across repeated interrupts and full settle cycle.
  assert_eq(app.arena().animation_track_capacity(), cap_after_first)
}

///|
test "visual tween never dirties layout and node removal reaps active tracks into free_list" {
  let app = @engine_core.HeadlessApp::new(width=200, height=100)
  let root = @ui_protocol.NodeId::new(1U)
  let badge = @ui_protocol.NodeId::new(2U)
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
      id=badge,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=badge, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=badge, style={
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some(1.0),
      radius: Some(4.0),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetTransition(
      id=badge,
      prop_bits=@engine_core.ANIM_BIT_OPACITY | @engine_core.ANIM_BIT_RADIUS,
      transition=@ui_protocol.Transition::Tween(
        duration_ms=100.0,
        easing=@ui_protocol.Easing::Linear,
      ),
    ),
  )
  app.advance(ms=16.0)

  // Animate opacity 1.0 -> 0.2 and radius 4.0 -> 14.0 over 100ms linear tween.
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=badge, style={
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some(0.2),
      radius: Some(14.0),
    }),
  )
  assert_eq(app.active_animation_count(), 2)
  // Paint-only animation must NOT set DIRTY_LAYOUT.
  assert_eq(
    app.arena().node_dirty_self(badge) & @engine_core.DIRTY_LAYOUT,
    @engine_core.DIRTY_NONE,
  )

  // Advance halfway (50ms): opacity ~= 0.6, radius ~= 9.0, still no DIRTY_LAYOUT.
  app.advance(ms=50.0)
  let vs = app.arena().visual_style_of(badge)
  assert_true(vs is Some(_))
  if vs is Some(style) {
    assert_true(style.opacity is Some(_))
    assert_true(style.radius is Some(_))
    if style.opacity is Some(op) {
      assert_true(op > (0.55 : Float) && op < (0.65 : Float))
    }
    if style.radius is Some(r) {
      assert_true(r > (8.5 : Float) && r < (9.5 : Float))
    }
  }
  assert_eq(app.stats().layout_nodes, 0)

  // Removing badge while animating must immediately reap both tracks back to free_list.
  let cap_before_remove = app.arena().animation_track_capacity()
  app.apply_command(@ui_protocol.Command::RemoveNode(id=badge))
  assert_eq(app.active_animation_count(), 0)

  // Creating a new node and starting 2 new tracks must reuse the freed slots (0 capacity growth).
  let badge2 = @ui_protocol.NodeId::new(3U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=badge2,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=badge2, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::SetTransition(
      id=badge2,
      prop_bits=@engine_core.ANIM_BIT_ALL,
      transition=@ui_protocol.Transition::spring(),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetTransform(id=badge2, transform={
      ..@ui_protocol.Transform2D::identity(),
      tx: 100.0,
      ty: 50.0,
    }),
  )
  assert_eq(app.active_animation_count(), 2)
  assert_eq(app.arena().animation_track_capacity(), cap_before_remove)
}

///|
test "flexbox wrap, flex_shrink, margin, align_self, and min/max constraints" {
  let app = @engine_core.HeadlessApp::new(width=250, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let a = @ui_protocol.NodeId::new(2U)
  let b = @ui_protocol.NodeId::new(3U)
  let c = @ui_protocol.NodeId::new(4U)

  // Wrap row of width 250 with padding 10 -> inner width 230, gap 10, cross_gap 12.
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
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Row),
      flex_wrap: Some(@ui_protocol.FlexWrap::Wrap),
      gap: Some(10.0),
      cross_gap: Some(12.0),
      padding: Some(@ui_protocol.Edge::all(10.0)),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  // Item a: 100x40, item b: 110x50 (100+10+110=220 <= 230 -> line 1, cross=50).
  // Item c: 90x30 (220+10+90=320 > 230 -> wraps to line 2 at y = 10 + 50 + 12 = 72).
  for
    pair in [
      (a, "a", (100.0 : Float), (40.0 : Float), Some(@ui_protocol.Align::End)),
      (b, "b", (110.0 : Float), (50.0 : Float), None),
      (c, "c", (90.0 : Float), (30.0 : Float), None),
    ] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id=pair.0,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
    app.apply_command(
      @ui_protocol.Command::SetLayoutStyle(id=pair.0, style={
        ..@ui_protocol.LayoutStyle::empty(),
        width: Some(@ui_protocol.Size::Px(pair.2)),
        height: Some(@ui_protocol.Size::Px(pair.3)),
        align_self: pair.4,
      }),
    )
    app.apply_command(
      @ui_protocol.Command::SetTestId(id=pair.0, test_id=pair.1),
    )
    app.apply_command(
      @ui_protocol.Command::InsertChild(parent=root, child=pair.0, index=-1),
    )
  }
  app.advance()
  // `a` has align_self=End inside line height 50 -> y = 10 + (50 - 40) = 20.
  assert_eq(
    app.query_rect("a"),
    Some({ x: 10.0, y: 20.0, width: 100.0, height: 40.0, }),
  )
  assert_eq(
    app.query_rect("b"),
    Some({ x: 120.0, y: 10.0, width: 110.0, height: 50.0, }),
  )
  assert_eq(
    app.query_rect("c"),
    Some({ x: 10.0, y: 72.0, width: 90.0, height: 30.0, }),
  )

  // Now verify flex_shrink + min_width on a NoWrap overflowing row (width 200).
  let app2 = @engine_core.HeadlessApp::new(width=200, height=100)
  let r2 = @ui_protocol.NodeId::new(10U)
  let s1 = @ui_protocol.NodeId::new(11U)
  let s2 = @ui_protocol.NodeId::new(12U)
  app2.apply_command(
    @ui_protocol.Command::CreateNode(
      id=r2,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app2.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=r2, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Row),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app2.apply_command(
    @ui_protocol.Command::CreateNode(
      id=s1,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app2.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=s1, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(150.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
      flex_shrink: Some(1.0),
      min_width: Some(@ui_protocol.Size::Px(120.0)),
    }),
  )
  app2.apply_command(@ui_protocol.Command::SetTestId(id=s1, test_id="s1"))
  app2.apply_command(
    @ui_protocol.Command::CreateNode(
      id=s2,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app2.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=s2, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(150.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
      flex_shrink: Some(1.0),
    }),
  )
  app2.apply_command(@ui_protocol.Command::SetTestId(id=s2, test_id="s2"))
  app2.apply_command(
    @ui_protocol.Command::InsertChild(parent=r2, child=s1, index=-1),
  )
  app2.apply_command(
    @ui_protocol.Command::InsertChild(parent=r2, child=s2, index=-1),
  )
  app2.advance()
  // Overflow = 100 -> equal shrink 50 each => raw 100 each, s1 clamped to min_width 120.
  assert_eq(
    app2.query_rect("s1"),
    Some({ x: 0.0, y: 0.0, width: 120.0, height: 40.0, }),
  )
  assert_eq(
    app2.query_rect("s2"),
    Some({ x: 120.0, y: 0.0, width: 100.0, height: 40.0, }),
  )
}

///|
test "2D CSS grid resolves Px/Fr/Auto tracks and multi-cell column/row spans" {
  // Viewport 420x260, padding 10 -> inner 400x240, col gap 10, row gap 10.
  // Columns: [Px(100), Fr(1), Fr(2)] -> gaps = 20 -> remaining = 280 -> [100, 93.333, 186.666]
  // Use 340 width -> inner 320, col gap 10 (2 gaps = 20), Px(90), Fr(1), Fr(2) -> free 210 -> [90, 70, 140]!
  let app = @engine_core.HeadlessApp::new(width=340, height=220)
  let root = @ui_protocol.NodeId::new(1U)
  let header = @ui_protocol.NodeId::new(2U)
  let sidebar = @ui_protocol.NodeId::new(3U)
  let main_a = @ui_protocol.NodeId::new(4U)
  let main_b = @ui_protocol.NodeId::new(5U)
  let footer_r = @ui_protocol.NodeId::new(6U)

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
      ..@ui_protocol.LayoutStyle::empty(),
      display: Some(@ui_protocol.DisplayMode::Grid),
      padding: Some(@ui_protocol.Edge::all(10.0)),
      gap: Some(10.0),
      cross_gap: Some(10.0),
      align: Some(@ui_protocol.Align::Stretch),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
      grid_columns: Some([
        @ui_protocol.GridTrack::Px(90.0),
        @ui_protocol.GridTrack::Fr(1.0),
        @ui_protocol.GridTrack::Fr(2.0),
      ]),
      grid_rows: Some([
        @ui_protocol.GridTrack::Px(40.0),
        @ui_protocol.GridTrack::Fr(1.0),
        @ui_protocol.GridTrack::Px(50.0),
      ]),
    }),
  )
  // Row heights: inner 200, gaps 20 -> free 90 -> [40, 90, 50].
  let specs : Array[(@ui_protocol.NodeId, String, UInt16?, UInt16?)] = [
    (header, "header", Some(3), Some(1)), // (col 0..2, row 0) -> x=10, y=10, w=320, h=40
    (sidebar, "sidebar", Some(1), Some(2)), // (col 0, row 1..2) -> x=10, y=60, w=90, h=150
    (main_a, "main_a", Some(1), Some(1)), // (col 1, row 1) -> x=110, y=60, w=70, h=90
    (main_b, "main_b", Some(1), Some(1)), // (col 2, row 1) -> x=190, y=60, w=140, h=90
    (footer_r, "footer_r", Some(2), Some(1)), // (col 1..2, row 2) -> x=110, y=160, w=220, h=50
  ]
  for sp in specs {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id=sp.0,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
    app.apply_command(
      @ui_protocol.Command::SetLayoutStyle(id=sp.0, style={
        ..@ui_protocol.LayoutStyle::empty(),
        grid_column_span: sp.2,
        grid_row_span: sp.3,
      }),
    )
    app.apply_command(@ui_protocol.Command::SetTestId(id=sp.0, test_id=sp.1))
    app.apply_command(
      @ui_protocol.Command::InsertChild(parent=root, child=sp.0, index=-1),
    )
  }
  app.advance()

  assert_eq(
    app.query_rect("header"),
    Some({ x: 10.0, y: 10.0, width: 320.0, height: 40.0, }),
  )
  assert_eq(
    app.query_rect("sidebar"),
    Some({ x: 10.0, y: 60.0, width: 90.0, height: 150.0, }),
  )
  assert_eq(
    app.query_rect("main_a"),
    Some({ x: 110.0, y: 60.0, width: 70.0, height: 90.0, }),
  )
  assert_eq(
    app.query_rect("main_b"),
    Some({ x: 190.0, y: 60.0, width: 140.0, height: 90.0, }),
  )
  assert_eq(
    app.query_rect("footer_r"),
    Some({ x: 110.0, y: 160.0, width: 220.0, height: 50.0, }),
  )
}

///|
test "two-tier text cache reuses shaping across resizes and handles CJK, Emoji, BiDi, and IME" {
  let app = @engine_core.HeadlessApp::new(width=400, height=200)
  let root = @ui_protocol.NodeId::new(1U)
  let para = @ui_protocol.NodeId::new(2U)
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
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=para,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetText(
      id=para,
      content="Hello 辉夜姬 🚀 Kaguya declarative native GUI engine",
    ),
  )
  app.apply_command(@ui_protocol.Command::SetTestId(id=para, test_id="para"))
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=para,
      kind=@ui_protocol.EventKind::ImeCommit,
      handler_id=@ui_protocol.HandlerId::new(77U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=para, index=-1),
  )
  app.advance()

  let stats_wide = app.text_cache_stats()
  let rect_wide = app.query_rect("para")
  assert_true(stats_wide.shaping_misses == 1)
  assert_true(stats_wide.linebreak_misses == 1)

  // Resize viewport narrower so text wraps onto multiple lines:
  // Tier-1 ShapingCache MUST hit (0 new shaping misses), while Tier-2 LineBreakCache recomputes!
  app.resize(140, 200)
  app.advance()
  let stats_narrow = app.text_cache_stats()
  let rect_narrow = app.query_rect("para")
  assert_eq(stats_narrow.shaping_misses, stats_wide.shaping_misses)
  assert_true(stats_narrow.shaping_hits > stats_wide.shaping_hits)
  assert_true(stats_narrow.linebreak_misses > stats_wide.linebreak_misses)
  match (rect_wide, rect_narrow) {
    (Some(rw), Some(rn)) => assert_true(rn.height > rw.height)
    _ => assert_true(false)
  }

  // Verify BiDi visual run reordering on mixed LTR + Hebrew RTL text.
  let bidi_shaped = @engine_core.shape_text("AB אבג CD", 14.0)
  assert_true(bidi_shaped.has_bidi)
  assert_eq(bidi_shaped.base_rtl, false)
  let bidi_laid = @engine_core.break_shaped_lines(
    bidi_shaped,
    None,
    @ui_protocol.TextAlign::Left,
  )
  assert_eq(bidi_laid.lines.length(), 1)
  let vis = bidi_laid.lines[0].clusters
  // Inside LTR line, Hebrew run "אבג" reverses visually to "גבא".
  assert_eq(vis[0].text, "A")
  assert_eq(vis[1].text, "B")
  assert_eq(vis[3].text, "ג")
  assert_eq(vis[4].text, "ב")
  assert_eq(vis[5].text, "א")

  // Verify IME composition lifecycle: focus -> preedit with candidate_rect -> commit event.
  let committed : Array[String] = []
  app.set_event_dispatcher(fn(_hid, evt) {
    match evt {
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::ImeCommit,
        content~,
      ) => committed.push(content)
      _ => ()
    }
  })
  app.arena().set_focus(para)
  let comp = app.ime_preedit("huiye", cursor_start=0, cursor_end=5)
  assert_true(comp is Some(_))
  if comp is Some(c) {
    assert_eq(c.preedit, "huiye")
    assert_true(c.candidate_rect.x > (0.0 : Float))
    assert_true(c.candidate_rect.height > (0.0 : Float))
  }
  let fb_with_ime = app.render_framebuffer()
  assert_true(app.ime_commit("辉夜"))
  assert_eq(committed, ["辉夜"])
  assert_eq(app.ime_composition(), None)
  let fb_after_commit = app.render_framebuffer()
  assert_true(
    @engine_core.diff_framebuffer(fb_with_ime, fb_after_commit).different_pixels >
    0,
  )
}

///|
test "steady-state 1000-frame animation and visual updates perform zero arena/track growth" {
  let app = @engine_core.HeadlessApp::new(width=320, height=200)
  let root = @ui_protocol.NodeId::new(1U)
  let card = @ui_protocol.NodeId::new(2U)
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
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=card,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=card, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(48.0)),
      height: Some(@ui_protocol.Size::Px(48.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=card, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x4F46E5U)),
      radius: Some(8.0),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=card, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::SetTransition(
      id=card,
      prop_bits=@engine_core.ANIM_BIT_TX,
      transition=@ui_protocol.Transition::spring(stiffness=220.0, damping=20.0),
    ),
  )
  app.advance()

  // Warm up track slot.
  app.apply_command(
    @ui_protocol.Command::SetTransform(id=card, transform={
      ..@ui_protocol.Transform2D::identity(),
      tx: 180.0,
    }),
  )
  let node_cap_0 = app.arena().slot_capacity()
  let track_cap_0 = app.arena().animation_track_capacity()
  let js_callbacks : Ref[Int32] = Ref(0)
  app.set_event_dispatcher(fn(_, _) { js_callbacks.val = js_callbacks.val + 1 })

  // Capture frame 15 / 30 / 60 framebuffers and verify smooth motion with 0 JS callbacks.
  let mut fb15 : @engine_core.Framebuffer? = None
  let mut fb30 : @engine_core.Framebuffer? = None
  let mut fb60 : @engine_core.Framebuffer? = None
  for f in 1..<=1000 {
    if f == 200 || f == 500 || f == 800 {
      let target_x : Float = if f == 500 { 20.0 } else { 200.0 }
      app.apply_command(
        @ui_protocol.Command::SetTransform(id=card, transform={
          ..@ui_protocol.Transform2D::identity(),
          tx: target_x,
        }),
      )
    }
    app.advance(ms=16.666)
    if f == 15 {
      fb15 = Some(app.render_framebuffer())
    } else if f == 30 {
      fb30 = Some(app.render_framebuffer())
    } else if f == 60 {
      fb60 = Some(app.render_framebuffer())
    }
  }
  assert_eq(js_callbacks.val, 0)
  assert_eq(app.arena().slot_capacity(), node_cap_0)
  assert_eq(app.arena().animation_track_capacity(), track_cap_0)
  match (fb15, fb30, fb60) {
    (Some(f15), Some(f30), Some(f60)) => {
      assert_true(@engine_core.diff_framebuffer(f15, f30).different_pixels > 0)
      assert_true(@engine_core.diff_framebuffer(f15, f60).different_pixels > 0)
    }
    _ => assert_true(false)
  }
}

///|
test "gpu scene compiler packs instanced quads, caches glyph atlas with 0 steady-state uploads, and culls clipped quads" {
  let compiler = @engine_core.GpuSceneCompiler::new(
    atlas_width=512,
    atlas_height=512,
  )
  let ops : Array[@engine_core.DisplayOp] = [
    @engine_core.DisplayOp::FillRoundedRect(
      rect={ x: 10.0, y: 10.0, width: 200.0, height: 80.0, },
      radius=12.0,
      color=@ui_protocol.Color::hex(0xFFFFFFU),
      opacity=1.0,
    ),
    @engine_core.DisplayOp::StrokeRoundedRect(
      rect={ x: 10.0, y: 10.0, width: 200.0, height: 80.0, },
      radius=12.0,
      width=1.5,
      color=@ui_protocol.Color::hex(0xCBD5E1U),
      opacity=1.0,
    ),
    @engine_core.DisplayOp::DrawText(
      x=24.0,
      y=24.0,
      content="Kaguya GPU",
      style={
        font_size: 16.0,
        weight: @ui_protocol.FontWeight::Bold,
        color: @ui_protocol.Color::hex(0x0F172AU),
        align: @ui_protocol.TextAlign::Left,
      },
      opacity=1.0,
    ),
    @engine_core.DisplayOp::PushClip(rect={
      x: 0.0,
      y: 0.0,
      width: 100.0,
      height: 100.0,
    }),
    // Completely outside active clip -> must be culled before reaching GPU.
    @engine_core.DisplayOp::FillRoundedRect(
      rect={ x: 300.0, y: 300.0, width: 50.0, height: 50.0, },
      radius=4.0,
      color=@ui_protocol.Color::hex(0xEF4444U),
      opacity=1.0,
    ),
    @engine_core.DisplayOp::PopClip,
  ]

  // Frame 1 at 1.5x HiDPI: resets atlas, uploads unique glyphs once, packs fill + stroke + 9 non-space glyph quads.
  let batch1 = compiler.compile(320, 200, ops, scale_factor=1.5)
  assert_eq(batch1.phys_width, 480)
  assert_eq(batch1.phys_height, 300)
  assert_eq(batch1.atlas_reset, true)
  // "Kaguya GPU" has 9 non-space characters -> 8 unique glyphs ('a' repeats once).
  assert_eq(batch1.atlas_uploads.length(), 8)
  assert_eq(batch1.atlas_glyph_count, 8)
  // 1 fill + 1 stroke + 9 glyphs = 11 quads (clipped rect at 300,300 was culled).
  assert_eq(batch1.quad_count, 11)
  let cap_after_first = compiler.quad_buffer_capacity()

  // Frame 2 with identical scene: 0 atlas uploads, no atlas reset, 0 quad buffer reallocations.
  let batch2 = compiler.compile(320, 200, ops, scale_factor=1.5)
  assert_eq(batch2.atlas_reset, false)
  assert_eq(batch2.atlas_uploads.length(), 0)
  assert_eq(batch2.quad_count, 11)
  assert_eq(compiler.quad_buffer_capacity(), cap_after_first)
}
