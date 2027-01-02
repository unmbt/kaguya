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
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x38BDF8U)),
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
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x4F46E5U)),
      radius: Some(8.0),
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
test "grid intrinsic height re-measures flex-wrap children against resolved column width" {
  let app = @engine_core.HeadlessApp::new(width=420, height=500)
  let root = @ui_protocol.NodeId::new(1U)
  let grid_id = @ui_protocol.NodeId::new(2U)
  let cell_a = @ui_protocol.NodeId::new(3U)
  let cell_b = @ui_protocol.NodeId::new(4U)
  let after_id = @ui_protocol.NodeId::new(5U)
  for id in [root, grid_id, cell_a, cell_b, after_id] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      gap: Some(12.0),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  // 2 equal Fr(1.0) columns -> each column is (420 - 20) / 2 = 200px wide.
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=grid_id, style={
      ..@ui_protocol.LayoutStyle::empty(),
      display: Some(@ui_protocol.DisplayMode::Grid),
      width: Some(@ui_protocol.Size::Fill),
      gap: Some(20.0),
      cross_gap: Some(16.0),
      grid_columns: Some([
        @ui_protocol.GridTrack::Fr(1.0),
        @ui_protocol.GridTrack::Fr(1.0),
      ]),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=grid_id, test_id="wrap-grid"),
  )
  // cell_a is a flex-wrap Row holding 3 items of 90x30:
  // at full 420px width they fit on 1 line (h=30),
  // at resolved 200px column width they wrap to 2 lines (h=30 + 8 + 30 = 68).
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=cell_a, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Row),
      flex_wrap: Some(@ui_protocol.FlexWrap::Wrap),
      gap: Some(8.0),
      cross_gap: Some(8.0),
      width: Some(@ui_protocol.Size::Fill),
    }),
  )
  for k in 0..<3 {
    let chip = @ui_protocol.NodeId::new(10U + k.reinterpret_as_uint())
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id=chip,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
    app.apply_command(
      @ui_protocol.Command::SetLayoutStyle(id=chip, style={
        ..@ui_protocol.LayoutStyle::empty(),
        width: Some(@ui_protocol.Size::Px(90.0)),
        height: Some(@ui_protocol.Size::Px(30.0)),
      }),
    )
    app.apply_command(
      @ui_protocol.Command::InsertChild(parent=cell_a, child=chip, index=-1),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=cell_b, style={
      ..@ui_protocol.LayoutStyle::empty(),
      height: Some(@ui_protocol.Size::Px(30.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=after_id, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Px(24.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=after_id, test_id="after-grid"),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=grid_id, child=cell_a, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=grid_id, child=cell_b, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=grid_id, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=after_id, index=-1),
  )
  app.advance()

  let grid_rect = app.query_rect("wrap-grid").unwrap()
  let after_rect = app.query_rect("after-grid").unwrap()
  assert_eq(grid_rect.height, (68.0 : Float))
  assert_true(
    after_rect.y >=
    grid_rect.y + grid_rect.height + (12.0 : Float) - (0.1 : Float),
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
        monospace: false,
      },
      opacity=1.0,
      scale_x=1.0,
      scale_y=1.0,
      max_width=None,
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

///|
test "transparent NodeKind::Group flattens children in Flex/Grid layout, hit-test, and paint" {
  let app = @engine_core.HeadlessApp::new(width=400, height=200)
  let root = @ui_protocol.NodeId::new(1U)
  let grp = @ui_protocol.NodeId::new(2U)
  let item_a = @ui_protocol.NodeId::new(3U)
  let item_b = @ui_protocol.NodeId::new(4U)
  let clicked : Ref[Bool] = Ref(false)
  let hid = @ui_protocol.register_handler(fn(_) { clicked.val = true })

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
      gap: Some(12.0),
      width: Some(@ui_protocol.Size::Px(400.0)),
      height: Some(@ui_protocol.Size::Px(200.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=grp,
      kind=@ui_protocol.NodeKind::Group,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=item_a,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=item_a, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(80.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=item_a, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x3B82F6U)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=item_b,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=item_b, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(90.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=item_b, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x10B981U)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=item_b,
      kind=@ui_protocol.EventKind::Click,
      handler_id=hid,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=grp, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=grp, child=item_a, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=grp, child=item_b, index=-1),
  )

  app.advance()
  assert_eq(
    app.arena().layout_rect_of(item_a),
    Some({ x: 0.0, y: 0.0, width: 80.0, height: 40.0, }),
  )
  // Item B sits directly beside Item A (x = 80 + 12 gap = 92), proving Group creates no box.
  assert_eq(
    app.arena().layout_rect_of(item_b),
    Some({ x: 92.0, y: 0.0, width: 90.0, height: 40.0, }),
  )
  // Paint produces exactly 2 FillRoundedRect ops (Group emits nothing).
  assert_eq(app.build_display_list().length(), 2)
  // Hit-testing passes cleanly through Group into Item B.
  assert_true(app.click(120.0, 20.0))
  assert_true(clicked.val)
}

///|
test "3000-row tight relayout boundary keeps single-label update strictly O(delta)" {
  let app = @engine_core.HeadlessApp::new(width=400, height=600)
  let root = @ui_protocol.NodeId::new(1U)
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
      width: Some(@ui_protocol.Size::Px(400.0)),
      height: Some(@ui_protocol.Size::Px(600.0)),
    }),
  )
  let row_style : @ui_protocol.LayoutStyle = {
    ..@ui_protocol.LayoutStyle::empty(),
    direction: Some(@ui_protocol.Direction::Row),
    width: Some(@ui_protocol.Size::Px(400.0)),
    height: Some(@ui_protocol.Size::Px(32.0)),
  }
  let mut target_row = @ui_protocol.NodeId::invalid()
  let mut target_label = @ui_protocol.NodeId::invalid()
  for i in 0..<3000 {
    let row_id = @ui_protocol.NodeId::new((i * 2 + 2).reinterpret_as_uint())
    let lbl_id = @ui_protocol.NodeId::new((i * 2 + 3).reinterpret_as_uint())
    if i == 1500 {
      target_row = row_id
      target_label = lbl_id
    }
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id=row_id,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
    app.apply_command(
      @ui_protocol.Command::SetLayoutStyle(id=row_id, style=row_style),
    )
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id=lbl_id,
        kind=@ui_protocol.NodeKind::Text,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
    app.apply_command(
      @ui_protocol.Command::SetText(id=lbl_id, content="Row static"),
    )
    app.apply_command(
      @ui_protocol.Command::InsertChild(parent=row_id, child=lbl_id, index=-1),
    )
    app.apply_command(
      @ui_protocol.Command::InsertChild(parent=root, child=row_id, index=-1),
    )
  }

  // Initial full layout establishes NODE_FLAG_TIGHT on all fixed-size rows.
  app.advance()
  assert_true(app.arena().is_tight_boundary(target_row))
  assert_eq(app.stats().nodes_laid_out, 6001)

  // Mutate a single label in row #1500: tight boundary intercepts DIRTY_LAYOUT -> <= 4 nodes laid out!
  app.apply_command(
    @ui_protocol.Command::SetText(id=target_label, content="Row 1500 updated!"),
  )
  app.advance()
  assert_true(app.stats().nodes_laid_out <= 4)
  assert_eq(app.stats().nodes_laid_out, 2)
  assert_eq(app.stats().texts_shaped, 1)
  assert_eq(app.stats().visited_nodes, 3)

  // Changing the row's own height conservatively clears NODE_FLAG_TIGHT and relayouts ancestors.
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=target_row, style={
      ..@ui_protocol.LayoutStyle::empty(),
      height: Some(@ui_protocol.Size::Px(40.0)),
    }),
  )
  assert_eq(app.arena().is_tight_boundary(target_row), false)
  app.advance()
  assert_true(app.arena().is_tight_boundary(target_row))
  assert_eq(app.stats().nodes_laid_out, 6001)
}

///|
test "deferred retirement reclaims slots at end of frame and native inter_state updates without V8 round-trips" {
  let app = @engine_core.HeadlessApp::new(width=300, height=200)
  let root = @ui_protocol.NodeId::new(1U)
  let btn = @ui_protocol.NodeId::new(2U)
  let lbl = @ui_protocol.NodeId::new(3U)
  let dispatched : Ref[Int32] = Ref(0)
  app.set_event_dispatcher(fn(_, _) { dispatched.val = dispatched.val + 1 })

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
      width: Some(@ui_protocol.Size::Px(300.0)),
      height: Some(@ui_protocol.Size::Px(200.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=btn,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=btn, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(120.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=lbl,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(@ui_protocol.Command::SetText(id=lbl, content="Hover me"))
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=btn, child=lbl, index=-1),
  )
  app.advance()

  // Hover & press on node without PointerMove/Down handlers -> 0 event dispatcher calls, paint-only dirty.
  assert_eq(app.pointer_move(100.0, 20.0), false)
  assert_eq(dispatched.val, 0)
  assert_eq(app.arena().inter_state_of(btn), @engine_core.INTER_HOVER)
  assert_eq(app.arena().node_dirty_self(btn), @engine_core.DIRTY_PAINT)
  app.advance()
  assert_eq(app.stats().nodes_laid_out, 0)

  assert_eq(app.pointer_down(100.0, 20.0), false)
  assert_eq(
    app.arena().inter_state_of(btn).to_int(),
    @engine_core.INTER_HOVER.to_int() | @engine_core.INTER_PRESSED.to_int(),
  )
  assert_eq(app.pointer_up(100.0, 20.0), false)
  assert_eq(app.arena().inter_state_of(btn), @engine_core.INTER_HOVER)
  assert_eq(dispatched.val, 0)

  // Deferred retirement detaches immediately, holds slots until end-of-frame flush_retired().
  let cap_before = app.arena().slot_capacity()
  app.arena().retire_node(btn)
  assert_eq(app.live_node_count(), 1)
  assert_eq(app.arena().deferred_retirement_count(), 2)
  app.advance()
  assert_eq(app.arena().deferred_retirement_count(), 0)
  // Re-allocating reuses retired slots with zero arena growth.
  let replacement = @ui_protocol.NodeId::new(10U)
  let _ = app.arena().create_node(replacement, @ui_protocol.NodeKind::Box)
  assert_eq(app.arena().slot_capacity(), cap_before)
}

///|
test "catch_up prevents idle dt spike, settle converges spring_duration, minimize 0x0 is safe, and TransientSnapshot preserves caret" {
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let input = @ui_protocol.NodeId::new(2U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Scroll,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=root, test_id="scroller"),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=input,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=input, test_id="name-input"),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=input, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(120.0)),
      height: Some(@ui_protocol.Size::Px(32.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=input, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::SetTransition(
      id=input,
      prop_bits=@engine_core.ANIM_BIT_TX,
      transition=@ui_protocol.Transition::spring_duration(
        duration_s=0.3,
        bounce=0.0,
      ),
    ),
  )
  app.advance_to(16.666)

  // Idle for 5 full seconds -> idle_skipped is true.
  app.advance_to(5000.0)
  assert_eq(app.stats().idle_skipped, true)

  // Start a spring after 5s idle: catch_up ensures first frame steps only 8.333ms (no jump to 200.0!).
  app.catch_up_clock(5000.0)
  app.apply_command(
    @ui_protocol.Command::SetTransform(id=input, transform={
      ..@ui_protocol.Transform2D::identity(),
      tx: 200.0,
    }),
  )
  app.advance_to(5008.333)
  let first_tx = match app.arena().transform_of(input) {
    Some(tr) => tr.tx
    None => (0.0 : Float)
  }
  assert_true(first_tx > (0.0 : Float) && first_tx < (40.0 : Float))

  // settle() advances until spring fully converges.
  let settled_frames = app.settle(max_frames=240, step_ms=8.333)
  assert_true(settled_frames > 5 && settled_frames < 240)
  assert_eq(app.active_animation_count(), 0)
  assert_eq(
    app.arena().transform_of(input),
    Some({ ..@ui_protocol.Transform2D::identity(), tx: 200.0, }),
  )

  // Window minimize 0x0 guard never crashes and recovers cleanly on restore.
  app.resize(0, 0)
  assert_eq(app.is_minimized(), true)
  app.advance()
  assert_eq(app.stats().idle_skipped, true)
  app.resize(400, 300)
  assert_eq(app.is_minimized(), false)
  app.advance()

  // Full TransientSnapshot preserves focus, scroll offset, text caret/selection across arena rebuild.
  app.arena().set_scroll_offset(root, 12.0, 84.0)
  app.arena().set_focus(input)
  app.arena().set_text_selection(input, 5, 2, 5)
  let snap = app.arena().capture_transient_snapshot()
  app.arena().clear()
  let _ = app.arena().create_node(root, @ui_protocol.NodeKind::Scroll)
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=root, test_id="scroller"),
  )
  let _ = app.arena().create_node(input, @ui_protocol.NodeKind::Box)
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=input, test_id="name-input"),
  )
  app.arena().insert_child(root, input, -1)
  app.arena().restore_transient_snapshot(snap)
  assert_eq(app.arena().focused_node_id(), Some(input))
  assert_eq(app.arena().inter_state_of(input), @engine_core.INTER_FOCUSED)
  assert_eq(app.arena().scroll_offset(root), ((12.0 : Float), (84.0 : Float)))
  assert_eq(app.arena().text_selection_of(input), Some((5, 2, 5)))
}

///|
test "HiDPI two-edge pixel snapping eliminates seams and overlaps at fractional DPI" {
  let left : @engine_core.Rect = {
    x: 10.333,
    y: 5.5,
    width: 33.333,
    height: 19.333,
  }
  let right : @engine_core.Rect = {
    x: left.x + left.width,
    y: 5.5,
    width: 33.334,
    height: 19.333,
  }
  for scale in [(1.25 : Float), (1.5 : Float), (1.75 : Float)] {
    let sl = @engine_core.snap_rect_to_physical(left, scale)
    let sr = @engine_core.snap_rect_to_physical(right, scale)
    // Shared edge snaps identically -> 0px seam and 0px overlap.
    assert_eq(sl.x + sl.width, sr.x)
    assert_eq(sl.y, sr.y)
    assert_eq(sl.height, sr.height)
  }
}

///|
test "analytic erf box shadow and ImageRGBA render on CPU and pack cleanly into GPU Uber-Quad batch" {
  // erf_approx basic invariants: odd symmetry, zero at origin, saturates near +-1.
  assert_eq(@engine_core.erf_approx(0.0), (0.0 : Float))
  let e1 = @engine_core.erf_approx(1.0)
  let em1 = @engine_core.erf_approx(-1.0)
  assert_true(e1 > (0.84 : Float) && e1 < (0.85 : Float))
  assert_eq(e1, -em1)
  assert_true(@engine_core.erf_approx(4.0) > (0.999 : Float))

  // Build a scene with a shadowed card + a 4x4 translucent RGBA8 image.
  let app = @engine_core.HeadlessApp::new(width=200, height=160)
  let root = @ui_protocol.NodeId::new(1U)
  let card = @ui_protocol.NodeId::new(2U)
  let img = @ui_protocol.NodeId::new(3U)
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
      padding: Some(@ui_protocol.Edge::all(24.0)),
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
      width: Some(@ui_protocol.Size::Px(80.0)),
      height: Some(@ui_protocol.Size::Px(60.0)),
      padding: Some(@ui_protocol.Edge::all(8.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=card, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0xFFFFFFU)),
      radius: Some(10.0),
      shadow: Some(
        @ui_protocol.BoxShadow::new(
          offset_x=0.0,
          offset_y=8.0,
          blur=16.0,
          spread=0.0,
          color=@ui_protocol.Color::rgba(0, 0, 0, 0.5),
        ),
      ),
    }),
  )
  // 2x2 red/green/blue/semi-white RGBA image.
  let pixels = b"\xFF\x00\x00\xFF\x00\xFF\x00\xFF\x00\x00\xFF\xFF\xFF\xFF\xFF\x80"
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=img,
      kind=@ui_protocol.NodeKind::Image,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=img, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(32.0)),
      height: Some(@ui_protocol.Size::Px(32.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetImage(
      id=img,
      image_id=77U,
      width=2,
      height=2,
      rgba=pixels,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=card, child=img, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=card, index=-1),
  )
  app.advance()

  // CPU rasterizer renders shadow outside card bottom edge (y = 24 + 60 + 4 = 88) darker than white bg!
  let white = @ui_protocol.Color::hex(0xFFFFFFU)
  let fb = app.render_framebuffer(bg=white)
  let shadow_px = fb.pixel_at(64, 88)
  assert_true(shadow_px.r.to_int() < 245)
  // Inside top-left quadrant of image (x = 24+8+4 = 36, y = 24+8+4 = 36) should be strongly red.
  let img_px = fb.pixel_at(36, 36)
  assert_true(img_px.r.to_int() > 200 && img_px.g.to_int() < 80)

  // GPU compiler packs BoxShadow + FillRoundedRect + ImageRGBA into 3 quads and lazily initializes RGBA atlas once.
  let compiler = @engine_core.GpuSceneCompiler::new()
  let ops = app.build_display_list()
  let b1 = compiler.compile(200, 160, ops, bg=white, scale_factor=1.5)
  assert_eq(b1.quad_count, 3)
  assert_eq(b1.rgba_atlas_reset, true)
  assert_eq(b1.rgba_atlas_uploads.length(), 1)
  assert_eq(b1.rgba_atlas_image_count, 1)

  // Steady-state frame 2 performs 0 RGBA atlas uploads and 0 resets.
  let b2 = compiler.compile(200, 160, ops, bg=white, scale_factor=1.5)
  assert_eq(b2.quad_count, 3)
  assert_eq(b2.rgba_atlas_reset, false)
  assert_eq(b2.rgba_atlas_uploads.length(), 0)
  assert_eq(b2.rgba_atlas_image_count, 1)
}

///|
test "SetTextSelection renders selection highlight and caret only on editable focused text and anchors IME at caret" {
  let app = @engine_core.HeadlessApp::new(width=400, height=200)
  let root = @ui_protocol.NodeId::new(1U)
  let static_txt = @ui_protocol.NodeId::new(2U)
  let edit_txt = @ui_protocol.NodeId::new(3U)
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
      padding: Some(@ui_protocol.Edge::all(10.0)),
      gap: Some(8.0),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=static_txt,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetText(id=static_txt, content="Static Label"),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=edit_txt,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetText(id=edit_txt, content="Hello World"),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=static_txt, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=edit_txt, index=-1),
  )
  app.advance()

  // Before SetTextSelection: focusing static_txt produces 0 FillRoundedRect caret/selection ops.
  app.arena().set_focus(static_txt)
  let ops_static = app.build_display_list()
  let mut fill_count_static = 0
  for op in ops_static {
    if op is @engine_core.DisplayOp::FillRoundedRect(..) {
      fill_count_static = fill_count_static + 1
    }
  }
  assert_eq(fill_count_static, 0)

  // Apply SetTextSelection on edit_txt and focus it -> selection highlight + caret are emitted.
  app.apply_command(
    @ui_protocol.Command::SetTextSelection(
      id=edit_txt,
      caret=5,
      sel_start=0,
      sel_end=5,
    ),
  )
  app.arena().set_focus(edit_txt)
  app.advance()
  let ops_edit = app.build_display_list()
  let mut fill_count_edit = 0
  for op in ops_edit {
    if op is @engine_core.DisplayOp::FillRoundedRect(..) {
      fill_count_edit = fill_count_edit + 1
    }
  }
  // 1 selection rect + 1 caret rect = 2 FillRoundedRect ops.
  assert_eq(fill_count_edit, 2)

  // IME preedit anchors at mid-string caret (offset 5) rather than end of string (offset 11).
  let comp_mid = app.ime_preedit("ni")
  assert_true(comp_mid is Some(_))
  let x_mid = match comp_mid {
    Some(c) => c.candidate_rect.x
    None => (0.0 : Float)
  }
  app.apply_command(
    @ui_protocol.Command::SetTextSelection(
      id=edit_txt,
      caret=11,
      sel_start=11,
      sel_end=11,
    ),
  )
  let comp_end = app.ime_preedit("ni")
  let x_end = match comp_end {
    Some(c) => c.candidate_rect.x
    None => (0.0 : Float)
  }
  assert_true(x_mid < x_end)
}

///|
test "Kaguya Dev Inspector picks nodes, computes box model, tracks dirty heatmap decay, and renders overlay" {
  let app = @engine_core.HeadlessApp::new(width=480, height=320)
  let root = @ui_protocol.NodeId::new(1U)
  let card = @ui_protocol.NodeId::new(2U)
  let label = @ui_protocol.NodeId::new(3U)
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
      padding: Some(@ui_protocol.Edge::all(12.0)),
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
    @ui_protocol.Command::SetTestId(id=card, test_id="inspect-card"),
  )
  app.apply_command(
    @ui_protocol.Command::MarkComponentBoundary(
      id=card,
      component_id="Card",
      instance_path="root/Card#0",
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=card, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(100.0)),
      margin: Some(@ui_protocol.Edge::all(8.0)),
      padding: Some(@ui_protocol.Edge::symmetric(vertical=6.0, horizontal=10.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=card, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0xFFFFFFU)),
      border_width: Some(2.0),
      border_color: Some(@ui_protocol.Color::hex(0xCBD5E1U)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=label,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetText(id=label, content="Inspector Target"),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=card, child=label, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=card, index=-1),
  )
  app.advance()

  let fb_plain = app.render_framebuffer()
  assert_eq(app.toggle_inspector(), true)
  app.set_inspector_reactive_summary("Reactive: 2S / 1M / 1E | 3 edges")

  // Pick the card (avoiding label corner by clicking near bottom-right of card: x=180, y=90).
  match app.inspect_pick(180.0, 90.0) {
    Some(info) => {
      assert_eq(info.node_id, card)
      assert_eq(info.test_id, "inspect-card")
      assert_eq(info.component_id, "Card")
      assert_eq(info.is_tight_boundary, true)
      assert_eq(info.box_model.border_width, (2.0 : Float))
      assert_eq(info.box_model.border_box.width, (200.0 : Float))
      assert_eq(info.box_model.border_box.height, (100.0 : Float))
      // Content box subtracts 2px border on each side and 10px/6px padding.
      assert_eq(info.box_model.content.width, (176.0 : Float))
      assert_eq(info.box_model.content.height, (84.0 : Float))
      // Margin box expands by 8px on all 4 sides.
      assert_eq(info.box_model.margin_box.width, (216.0 : Float))
      assert_eq(info.box_model.margin_box.height, (116.0 : Float))
    }
    None => assert_true(false)
  }

  // Dirty heatmap tracks freshly dirtied nodes and decays cleanly to 0 across idle frames.
  assert_true(app.dirty_heatmap_entries().length() > 0)
  let fb_inspected = app.render_framebuffer()
  let diff = @engine_core.diff_framebuffer(fb_plain, fb_inspected, tolerance=0)
  assert_true(diff.different_pixels > 500)

  for _ in 0..<16 {
    app.advance()
  }
  assert_eq(app.dirty_heatmap_entries().length(), 0)
  assert_eq(@engine_core.format_dirty_mask(@engine_core.DIRTY_NONE), "CLEAN")
  assert_true(
    @engine_core.format_dirty_mask(
      @engine_core.DIRTY_LAYOUT | @engine_core.DIRTY_PAINT,
    ).contains("LAYOUT|PAINT"),
  )
}

///|
test "A11y semantic tree flattens Groups, prunes hidden subtrees, diffs incrementally, and handles focus/actions" {
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let grp = @ui_protocol.NodeId::new(2U)
  let btn_ok = @ui_protocol.NodeId::new(3U)
  let btn_dis = @ui_protocol.NodeId::new(4U)
  let hidden_box = @ui_protocol.NodeId::new(5U)
  let hidden_child = @ui_protocol.NodeId::new(6U)
  let status_live = @ui_protocol.NodeId::new(7U)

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
      id=grp,
      kind=@ui_protocol.NodeKind::Group,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=btn_ok,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn_ok, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Submit"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=btn_ok,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(100U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=btn_dis,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn_dis, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Locked"),
      state_bits: Some(
        @ui_protocol.A11Y_STATE_FOCUSABLE | @ui_protocol.A11Y_STATE_DISABLED,
      ),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=hidden_box,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=hidden_box, props={
      ..@ui_protocol.A11yProps::empty(),
      state_bits: Some(@ui_protocol.A11Y_STATE_HIDDEN),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=hidden_child,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetText(id=hidden_child, content="Secret"),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=status_live,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetText(id=status_live, content="Ready"),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=status_live, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Alert),
      state_bits: Some(@ui_protocol.A11Y_STATE_LIVE_ASSERTIVE),
    }),
  )

  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=grp, child=btn_ok, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=hidden_box,
      child=hidden_child,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=grp, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn_dis, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=hidden_box, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=status_live, index=-1),
  )
  app.advance()

  let tree = app.a11y_tree()
  // Group is flattened, hidden_box + hidden_child are pruned -> root, btn_ok, btn_dis, status_live = 4 nodes.
  assert_eq(tree.nodes.length(), 4)
  assert_true(tree.find_node(grp) is None)
  assert_true(tree.find_node(hidden_box) is None)
  assert_true(tree.find_node(hidden_child) is None)
  match tree.find_node(root) {
    Some(r) => {
      assert_eq(r.role, @ui_protocol.A11yRole::Window)
      assert_eq(r.children, [btn_ok, btn_dis, status_live])
    }
    None => assert_true(false)
  }
  let json = tree.to_accesskit_json()
  assert_true(json.contains("\"role\":\"Window\""))
  assert_true(json.contains("\"name\":\"Submit\""))
  assert_true(json.contains("\"live\":\"assertive\""))

  // First flush delivers all 4 nodes + initial live announcement; second flush is empty!
  let u1 = app.a11y_flush_update()
  assert_eq(u1.updated_nodes.length(), 4)
  assert_eq(u1.live_announcements, [("Ready", true)])
  let u2 = app.a11y_flush_update()
  assert_eq(u2.is_empty(), true)

  // Updating live region emits only 1 updated node + assertive announcement!
  app.apply_command(
    @ui_protocol.Command::SetText(id=status_live, content="Saved!"),
  )
  let u3 = app.a11y_flush_update()
  assert_eq(u3.updated_nodes.length(), 1)
  assert_eq(u3.updated_nodes[0].id, status_live)
  assert_eq(u3.live_announcements, [("Saved!", true)])

  // Focus traversal skips disabled button; A11yAction::Click dispatches on enabled and rejects disabled.
  let clicks : Ref[Int32] = Ref(0)
  app.set_event_dispatcher(fn(hid, _evt) {
    if hid.value == 100U {
      clicks.val = clicks.val + 1
    }
  })
  assert_eq(app.focus_next(), Some(btn_ok))
  assert_eq(app.focus_next(), Some(btn_ok))
  assert_eq(
    app.dispatch_a11y_action(btn_dis, @ui_protocol.A11yAction::Click),
    false,
  )
  assert_eq(
    app.dispatch_a11y_action(btn_ok, @ui_protocol.A11yAction::Click),
    true,
  )
  assert_eq(clicks.val, 1)
  assert_eq(
    app.dispatch_a11y_action(btn_ok, @ui_protocol.A11yAction::Blur),
    true,
  )
  assert_eq(app.arena().focused_node_id(), None)
}

///|
test "two-generation CPU glyph_cache and per-shelf LRU GPU atlas avoid full-clear spikes across 5000 unique glyphs" {
  let raster_calls : Ref[Int32] = Ref(0)
  let dummy_alpha = Bytes::make(12 * 12, b'\xFF')
  @engine_core.set_native_glyph_rasterizer(
    Some(fn(_cluster, _sz, _w) {
      raster_calls.val = raster_calls.val + 1
      Some({
        width: 12,
        height: 12,
        bearing_x: 0,
        bearing_y: 0,
        advance: 12.0,
        alpha: dummy_alpha,
      })
    }),
  )
  let rot_before = @engine_core.glyph_cache_rotations()
  // Insert 5000 unique CJK-range characters: two-gen cache rotates smoothly and keeps recent 2048+ warm.
  for i in 0..<5000 {
    let ch = (0x4E00 + i).unsafe_to_char().to_string()
    let _ = @engine_core.lookup_or_rasterize_glyph(
      ch,
      14.0,
      @ui_protocol.FontWeight::Regular,
    )
  }
  assert_true(@engine_core.glyph_cache_rotations() > rot_before)
  assert_true(@engine_core.glyph_cache_size() >= 2048)
  // Looking up recently used glyph #4990 hits cache with 0 re-rasterizations!
  let calls_before = raster_calls.val
  let recent = (0x4E00 + 4990).unsafe_to_char().to_string()
  let _ = @engine_core.lookup_or_rasterize_glyph(
    recent,
    14.0,
    @ui_protocol.FontWeight::Regular,
  )
  assert_eq(raster_calls.val, calls_before)

  // GPU per-shelf LRU test on a compact 256x256 atlas across multiple frames:
  // filling > 256x256 unique glyphs over 40 frames evicts cold shelves (0 emergency full resets!).
  let compiler = @engine_core.GpuSceneCompiler::new(
    atlas_width=256,
    atlas_height=256,
  )
  let text_style = @ui_protocol.TextStyle::default()
  for frame in 0..<40 {
    let sb = StringBuilder()
    for j in 0..<20 {
      sb.write_char((0x4E00 + frame * 20 + j).unsafe_to_char())
    }
    let ops : Array[@engine_core.DisplayOp] = [
      @engine_core.DisplayOp::DrawText(
        x=0.0,
        y=0.0,
        content=sb.to_string(),
        style=text_style,
        opacity=1.0,
        scale_x=1.0,
        scale_y=1.0,
        max_width=None,
      ),
    ]
    let batch = compiler.compile(300, 100, ops)
    if frame > 0 {
      assert_eq(batch.atlas_reset, false)
    }
  }
  assert_true(compiler.glyph_shelf_evictions() > 0)
  assert_eq(compiler.full_atlas_resets(), 0)

  @engine_core.set_native_glyph_rasterizer(None)
}

///|
test "analytic spring matches multi-step trajectory on 250ms jump and GPU damage Ages coalesces to <= 8 scissor rects" {
  // 1. Analytic spring O(1) exactness: single 200ms step matches 24 x 8.333333ms steps!
  let make_spring_app = fn() {
    let app = @engine_core.HeadlessApp::new(width=300, height=200)
    let root = @ui_protocol.NodeId::new(1U)
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id=root,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
    app.apply_command(
      @ui_protocol.Command::SetTransition(
        id=root,
        prop_bits=@engine_core.ANIM_BIT_TX,
        transition=@ui_protocol.Transition::Spring(
          stiffness=180.0,
          damping=18.0,
          mass=1.0,
        ),
      ),
    )
    app.advance(ms=0.0)
    app.apply_command(
      @ui_protocol.Command::SetTransform(id=root, transform={
        ..@ui_protocol.Transform2D::identity(),
        tx: 200.0,
      }),
    )
    (app, root)
  }
  let (app_one_jump, r1) = make_spring_app()
  app_one_jump.advance(ms=200.0)
  let (app_small_steps, r2) = make_spring_app()
  for _ in 0..<24 {
    app_small_steps.advance(ms=200.0 / 24.0)
  }
  let tx_jump = app_one_jump.arena().transform_of(r1).unwrap().tx
  let tx_steps = app_small_steps.arena().transform_of(r2).unwrap().tx
  let diff = (tx_jump - tx_steps).to_double().abs()
  assert_true(diff < 0.05)

  // 2. GPU Swapchain Damage Ages: local cursor blink emits tiny partial scissor rect; 20 rects coalesce <= 8.
  let compiler = @engine_core.GpuSceneCompiler::new()
  let bg = @ui_protocol.Color::hex(0xFFFFFFU)
  let make_ops = fn(cursor_on : Bool) -> Array[@engine_core.DisplayOp] {
    let ops : Array[@engine_core.DisplayOp] = [
      @engine_core.DisplayOp::FillRoundedRect(
        rect={ x: 20.0, y: 20.0, width: 760.0, height: 560.0, },
        radius=8.0,
        color=@ui_protocol.Color::hex(0xF1F5F9U),
        opacity=1.0,
      ),
    ]
    if cursor_on {
      ops.push(
        @engine_core.DisplayOp::FillRoundedRect(
          rect={ x: 100.0, y: 80.0, width: 2.0, height: 18.0, },
          radius=0.0,
          color=@ui_protocol.Color::hex(0x0F172AU),
          opacity=1.0,
        ),
      )
    }
    ops
  }
  // Frame 1..4 settle initial full-screen history across 3-frame buffer_age.
  let b1 = compiler.compile(800, 600, make_ops(false), bg~, buffer_age=3)
  assert_eq(b1.is_full_damage, true)
  let _ = compiler.compile(800, 600, make_ops(false), bg~, buffer_age=3)
  let _ = compiler.compile(800, 600, make_ops(false), bg~, buffer_age=3)
  let b4 = compiler.compile(800, 600, make_ops(false), bg~, buffer_age=3)
  assert_eq(b4.is_full_damage, false)
  assert_eq(b4.damage_rects.length(), 0)

  // Blink cursor ON: partial damage with 1 tiny rect!
  let b5 = compiler.compile(800, 600, make_ops(true), bg~, buffer_age=3)
  assert_eq(b5.is_full_damage, false)
  assert_eq(b5.damage_rects.length(), 1)
  assert_true(b5.damage_rects[0].width <= 12 && b5.damage_rects[0].height <= 26)

  // 20 scattered small dirty rects coalesce strictly to <= 8 disjoint scissor rects!
  let ops20 : Array[@engine_core.DisplayOp] = []
  for i in 0..<20 {
    ops20.push(
      @engine_core.DisplayOp::FillRoundedRect(
        rect={
          x: Float::from_int(i % 5 * 150 + 10),
          y: Float::from_int(i / 5 * 130 + 10),
          width: 12.0,
          height: 12.0,
        },
        radius=0.0,
        color=@ui_protocol.Color::hex(0x2563EBU),
        opacity=1.0,
      ),
    )
  }
  let b20 = compiler.compile(800, 600, ops20, bg~, buffer_age=1)
  assert_true(b20.damage_rects.length() <= @engine_core.MAX_DAMAGE_RECTS)

  // 3. Scroll container defers layout of far-offscreen fixed-size children and materializes on scroll.
  let sapp = @engine_core.HeadlessApp::new(width=300, height=200)
  let scroller = @ui_protocol.NodeId::new(1U)
  sapp.apply_command(
    @ui_protocol.Command::CreateNode(
      id=scroller,
      kind=@ui_protocol.NodeKind::Scroll,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  sapp.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=scroller, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      width: Some(@ui_protocol.Size::Px(300.0)),
      height: Some(@ui_protocol.Size::Px(200.0)),
    }),
  )
  for i in 0..<100 {
    let row_id = @ui_protocol.NodeId::new((i * 2 + 2).reinterpret_as_uint())
    let txt_id = @ui_protocol.NodeId::new((i * 2 + 3).reinterpret_as_uint())
    sapp.apply_command(
      @ui_protocol.Command::CreateNode(
        id=row_id,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
    sapp.apply_command(
      @ui_protocol.Command::SetLayoutStyle(id=row_id, style={
        ..@ui_protocol.LayoutStyle::empty(),
        width: Some(@ui_protocol.Size::Px(300.0)),
        height: Some(@ui_protocol.Size::Px(40.0)),
      }),
    )
    sapp.apply_command(
      @ui_protocol.Command::CreateNode(
        id=txt_id,
        kind=@ui_protocol.NodeKind::Text,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
    sapp.apply_command(
      @ui_protocol.Command::SetText(id=txt_id, content="Row \{i}"),
    )
    sapp.apply_command(
      @ui_protocol.Command::InsertChild(parent=row_id, child=txt_id, index=-1),
    )
    sapp.apply_command(
      @ui_protocol.Command::InsertChild(parent=scroller, child=row_id, index=-1),
    )
  }
  sapp.advance()
  // Only rows within [0, 400px] (approx 11 rows + their text children) are laid out; > 80 rows deferred!
  assert_true(sapp.stats().nodes_laid_out < 50)
  // Full-precision Double scroll offset supports 1M+ rows (> 40,000,000 px) with exact fractional precision!
  sapp.arena().set_scroll_offset_f64(scroller, 0.0, 40_000_012.75)
  assert_eq(sapp.arena().scroll_offset_f64(scroller), (0.0, 40_000_012.75))
}

///|
test "grid_auto_fit_min responsively adapts columns 3 -> 2 -> 1 across resizes" {
  let app = @engine_core.HeadlessApp::new(width=600, height=600)
  let grid = @ui_protocol.NodeId::new(1U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=grid,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=grid, style={
      ..@ui_protocol.LayoutStyle::empty(),
      display: Some(@ui_protocol.DisplayMode::Grid),
      grid_auto_fit_min: Some(180.0),
      gap: Some(10.0),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Auto),
    }),
  )
  let items : Array[@ui_protocol.NodeId] = []
  for i in 0..<6 {
    let nid = @ui_protocol.NodeId::new((i + 2).reinterpret_as_uint())
    items.push(nid)
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id=nid,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
    app.apply_command(
      @ui_protocol.Command::SetLayoutStyle(id=nid, style={
        ..@ui_protocol.LayoutStyle::empty(),
        height: Some(@ui_protocol.Size::Px(40.0)),
      }),
    )
    app.apply_command(
      @ui_protocol.Command::InsertChild(parent=grid, child=nid, index=-1),
    )
  }

  // 600px width: floor((600 + 10) / (180 + 10)) = 3 columns -> 2 rows (height = 40*2 + 10 = 90)
  app.advance()
  let g3 = app.arena().layout_rect_of(grid).unwrap()
  assert_eq(g3.height, (90.0 : Float))
  assert_eq(app.arena().layout_rect_of(items[0]).unwrap().y, (0.0 : Float))
  assert_eq(app.arena().layout_rect_of(items[2]).unwrap().y, (0.0 : Float))
  assert_eq(app.arena().layout_rect_of(items[3]).unwrap().y, (50.0 : Float))
  assert_true(
    app.arena().layout_rect_of(items[1]).unwrap().x >
    app.arena().layout_rect_of(items[0]).unwrap().x,
  )

  // Resize to 400px: floor((400 + 10) / 190) = 2 columns -> 3 rows (height = 40*3 + 20 = 140)
  app.resize(400, 600)
  app.advance()
  let g2 = app.arena().layout_rect_of(grid).unwrap()
  assert_eq(g2.height, (140.0 : Float))
  assert_eq(app.arena().layout_rect_of(items[0]).unwrap().y, (0.0 : Float))
  assert_eq(app.arena().layout_rect_of(items[1]).unwrap().y, (0.0 : Float))
  assert_eq(app.arena().layout_rect_of(items[2]).unwrap().y, (50.0 : Float))
  assert_eq(app.arena().layout_rect_of(items[4]).unwrap().y, (100.0 : Float))

  // Resize to 220px: floor((220 + 10) / 190) = 1 column -> 6 rows (height = 40*6 + 50 = 290)
  app.resize(220, 600)
  app.advance()
  let g1 = app.arena().layout_rect_of(grid).unwrap()
  assert_eq(g1.height, (290.0 : Float))
  assert_eq(app.arena().layout_rect_of(items[1]).unwrap().y, (50.0 : Float))
  assert_eq(app.arena().layout_rect_of(items[5]).unwrap().y, (250.0 : Float))
}

///|
test "TextOverflow::Ellipsis truncates display text cleanly and suppresses TextClipped audit warning" {
  let tstyle = @ui_protocol.TextStyle::default()
  assert_eq(
    @engine_core.truncate_text_ellipsis("Short", tstyle, 200.0),
    "Short",
  )
  let trunc = @engine_core.truncate_text_ellipsis(
    "A very long label that exceeds sixty pixels", tstyle, 60.0,
  )
  assert_true(trunc.has_suffix("…"))
  assert_true(
    @engine_core.shape_text(trunc, tstyle.font_size, weight=tstyle.weight).natural_width <=
    (60.5 : Float),
  )
  let cjk_trunc = @engine_core.truncate_text_ellipsis(
    "你好世界测试文本溢出截断", tstyle, 45.0,
  )
  assert_true(cjk_trunc.has_suffix("…"))
  assert_true(
    @engine_core.shape_text(cjk_trunc, tstyle.font_size, weight=tstyle.weight).natural_width <=
    (45.5 : Float),
  )

  let app = @engine_core.HeadlessApp::new(width=300, height=120)
  let root = @ui_protocol.NodeId::new(1U)
  let ellip_box = @ui_protocol.NodeId::new(2U)
  let ellip_txt = @ui_protocol.NodeId::new(3U)
  for
    pair in [
      (root, @ui_protocol.NodeKind::Box),
      (ellip_box, @ui_protocol.NodeKind::Box),
      (ellip_txt, @ui_protocol.NodeKind::Text),
    ] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id=pair.0,
        kind=pair.1,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=ellip_box, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(60.0)),
      height: Some(@ui_protocol.Size::Px(24.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetText(
      id=ellip_txt,
      content="A very long label that exceeds sixty pixels",
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetTextStyle(id=ellip_txt, style=tstyle),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=ellip_txt, style={
      ..@ui_protocol.VisualStyle::empty(),
      text_overflow: Some(@ui_protocol.TextOverflow::Ellipsis),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=ellip_box,
      child=ellip_txt,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=ellip_box, index=-1),
  )
  app.advance()

  // Single-line height and clamped width
  let tr = app.arena().layout_rect_of(ellip_txt).unwrap()
  assert_true(tr.width <= (60.01 : Float))
  assert_true(tr.height <= (20.0 : Float))

  // Display list wraps truncated single-line DrawText inside PushClip / PopClip
  let ops = app.build_display_list()
  let mut saw_ellipsis_draw = false
  let mut saw_clip = false
  for op in ops {
    match op {
      @engine_core.DisplayOp::PushClip(..) => saw_clip = true
      @engine_core.DisplayOp::DrawText(content~, max_width~, ..) =>
        if content.has_suffix("…") && max_width is None {
          saw_ellipsis_draw = true
        }
      _ => ()
    }
  }
  assert_eq(saw_clip, true)
  assert_eq(saw_ellipsis_draw, true)

  // Audit suppresses TextClipped for intentional Ellipsis truncation
  let issues = app.audit_layout()
  for iss in issues {
    assert_true(iss.kind != @engine_core.LayoutAuditIssueKind::TextClipped)
  }
}

///|
test "ContainerOverflow tracks spillover, emits Dev Inspector hazard stripes, and clears on FlexWrap::Wrap" {
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let row = @ui_protocol.NodeId::new(2U)
  let c1 = @ui_protocol.NodeId::new(3U)
  let c2 = @ui_protocol.NodeId::new(4U)
  let c3 = @ui_protocol.NodeId::new(5U)
  let badge = @ui_protocol.NodeId::new(6U)
  for nid in [root, row, c1, c2, c3, badge] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id=nid,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=row, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Row),
      flex_wrap: Some(@ui_protocol.FlexWrap::NoWrap),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(60.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=row, test_id="spill-row"),
  )
  for c in [c1, c2, c3] {
    app.apply_command(
      @ui_protocol.Command::SetLayoutStyle(id=c, style={
        ..@ui_protocol.LayoutStyle::empty(),
        width: Some(@ui_protocol.Size::Px(100.0)),
        height: Some(@ui_protocol.Size::Px(40.0)),
        flex_shrink: Some(0.0),
      }),
    )
    app.apply_command(
      @ui_protocol.Command::InsertChild(parent=row, child=c, index=-1),
    )
  }
  // Out-of-flow Absolute child positioned far outside must NOT affect container overflow
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=badge, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Absolute),
      left: Some(320.0),
      top: Some(0.0),
      width: Some(@ui_protocol.Size::Px(40.0)),
      height: Some(@ui_protocol.Size::Px(20.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=row, child=badge, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=row, index=-1),
  )
  app.advance()

  // 3 * 100px = 300px inside 200px row -> exactly +100px right overflow
  assert_eq(app.arena().overflow_of(row), ((100.0 : Float), (0.0 : Float)))
  let issues = app.audit_layout()
  let mut saw_overflow_issue = false
  for iss in issues {
    if iss.kind == @engine_core.LayoutAuditIssueKind::ContainerOverflow &&
      iss.node_id == row {
      assert_eq(iss.kind.name(), "container_overflow")
      saw_overflow_issue = true
    }
  }
  assert_eq(saw_overflow_issue, true)

  // Dev Inspector enabled -> emits amber-yellow hazard stripes + OVERFLOW badge
  app.set_inspector_enabled(true)
  let insp_ops = app.build_display_list()
  let mut yellow_stripes = 0
  let mut saw_overflow_badge = false
  for op in insp_ops {
    match op {
      @engine_core.DisplayOp::FillRoundedRect(color~, ..) if color ==
        @ui_protocol.Color::hex(0xFACC15U) =>
        yellow_stripes = yellow_stripes + 1
      @engine_core.DisplayOp::DrawText(content~, ..) if content ==
        "OVERFLOW +100px" => saw_overflow_badge = true
      _ => ()
    }
  }
  assert_true(yellow_stripes >= 2)
  assert_eq(saw_overflow_badge, true)

  // Toggling overflow indicators off suppresses hazard overlay ops
  app.set_overflow_indicators(false)
  let no_ov_ops = app.build_display_list()
  let mut saw_badge_after_off = false
  for op in no_ov_ops {
    if op is @engine_core.DisplayOp::DrawText(content~, ..) &&
      content.contains("OVERFLOW") {
      saw_badge_after_off = true
    }
  }
  assert_eq(saw_badge_after_off, false)

  // Fixing with FlexWrap::Wrap + sufficient height eliminates overflow completely
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=row, style={
      ..@ui_protocol.LayoutStyle::empty(),
      flex_wrap: Some(@ui_protocol.FlexWrap::Wrap),
      height: Some(@ui_protocol.Size::Auto),
    }),
  )
  app.advance()
  assert_eq(app.arena().overflow_of(row), ((0.0 : Float), (0.0 : Float)))
  for iss in app.audit_layout() {
    assert_true(
      iss.kind != @engine_core.LayoutAuditIssueKind::ContainerOverflow,
    )
  }
}

///|
test "smart cursor resolution handles roles, disabled state, pointer capture, and explicit override" {
  let app = @engine_core.HeadlessApp::new(width=600, height=200)
  let root = @ui_protocol.NodeId::new(1U)
  let btn = @ui_protocol.NodeId::new(2U)
  let btn_lbl = @ui_protocol.NodeId::new(3U)
  let input = @ui_protocol.NodeId::new(4U)
  let slider = @ui_protocol.NodeId::new(5U)
  let disabled_btn = @ui_protocol.NodeId::new(6U)
  let custom_box = @ui_protocol.NodeId::new(7U)

  for
    pair in [
      (root, @ui_protocol.NodeKind::Box),
      (btn, @ui_protocol.NodeKind::Box),
      (btn_lbl, @ui_protocol.NodeKind::Text),
      (input, @ui_protocol.NodeKind::Box),
      (slider, @ui_protocol.NodeKind::Box),
      (disabled_btn, @ui_protocol.NodeKind::Box),
      (custom_box, @ui_protocol.NodeKind::Box),
    ] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id=pair.0,
        kind=pair.1,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Row),
      gap: Some(10.0),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  for nid in [btn, input, slider, disabled_btn, custom_box] {
    app.apply_command(
      @ui_protocol.Command::SetLayoutStyle(id=nid, style={
        ..@ui_protocol.LayoutStyle::empty(),
        width: Some(@ui_protocol.Size::Px(80.0)),
        height: Some(@ui_protocol.Size::Px(40.0)),
      }),
    )
    app.apply_command(
      @ui_protocol.Command::InsertChild(parent=root, child=nid, index=-1),
    )
  }
  // Button with child Text inherits Pointer up the chain
  app.apply_command(@ui_protocol.Command::SetText(id=btn_lbl, content="Save"))
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=btn, child=btn_lbl, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
    }),
  )
  // TextInput -> Text
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=input, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::TextInput),
    }),
  )
  // Slider -> Grab, and Grabbing while captured on PointerDown
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=slider, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Slider),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=slider,
      kind=@ui_protocol.EventKind::PointerDown,
      handler_id=@ui_protocol.HandlerId::new(101U),
    ),
  )
  // Disabled Button -> NotAllowed
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=disabled_btn, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      state_bits: Some(@ui_protocol.A11Y_STATE_DISABLED),
    }),
  )
  // Explicit Crosshair override
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=custom_box, style={
      ..@ui_protocol.VisualStyle::empty(),
      cursor: Some(@ui_protocol.CursorIcon::Crosshair),
    }),
  )
  app.advance()

  // x ranges: btn [0..80], input [90..170], slider [180..260], disabled [270..350], custom [360..440]
  assert_eq(app.cursor_at(10.0, 10.0), @ui_protocol.CursorIcon::Pointer)
  assert_eq(app.cursor_at(120.0, 20.0), @ui_protocol.CursorIcon::Text)
  assert_eq(app.cursor_at(210.0, 20.0), @ui_protocol.CursorIcon::Grab)
  assert_eq(app.cursor_at(300.0, 20.0), @ui_protocol.CursorIcon::NotAllowed)
  assert_eq(app.cursor_at(400.0, 20.0), @ui_protocol.CursorIcon::Crosshair)
  assert_eq(app.cursor_at(550.0, 150.0), @ui_protocol.CursorIcon::Default)

  // Pointer interaction updates HeadlessApp::resolved_cursor(), including Grab -> Grabbing capture
  let _ = app.pointer_move(210.0, 20.0)
  assert_eq(app.resolved_cursor(), @ui_protocol.CursorIcon::Grab)
  let _ = app.pointer_down(210.0, 20.0)
  assert_eq(app.resolved_cursor(), @ui_protocol.CursorIcon::Grabbing)
  // Even moving outside slider keeps Grabbing while captured
  let _ = app.pointer_move(550.0, 150.0)
  assert_eq(app.resolved_cursor(), @ui_protocol.CursorIcon::Grabbing)
  // Releasing over slider restores Grab; moving to empty background restores Default
  let _ = app.pointer_up(210.0, 20.0)
  assert_eq(app.resolved_cursor(), @ui_protocol.CursorIcon::Grab)
  let _ = app.pointer_move(550.0, 150.0)
  assert_eq(app.resolved_cursor(), @ui_protocol.CursorIcon::Default)
}

///|
fn is_scrollbar_fill_op(op : @engine_core.DisplayOp) -> Bool {
  match op {
    @engine_core.DisplayOp::FillRoundedRect(color~, ..) =>
      color.r == 148 && color.g == 163 && color.b == 184
    _ => false
  }
}

///|
fn make_scrollbar_test_app(
  mode : @ui_protocol.ScrollbarMode,
) -> (@engine_core.HeadlessApp, @ui_protocol.NodeId, @ui_protocol.NodeId) {
  let app = @engine_core.HeadlessApp::new(width=200, height=200)
  let scroller = @ui_protocol.NodeId::new(1U)
  let child = @ui_protocol.NodeId::new(2U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=scroller,
      kind=@ui_protocol.NodeKind::Scroll,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=scroller, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(200.0)),
      scrollbar_mode: Some(mode),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=scroller, test_id="sb-scroller"),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=child,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=child, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Px(1000.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=child, test_id="sb-child"),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=scroller, child~, index=-1),
  )
  app.advance()
  (app, scroller, child)
}

///|
test "ScrollbarMode::Fixed reserves 12px gutter from Fill child width and stays visible without scrolling" {
  let (fixed_app, _, _) = make_scrollbar_test_app(
    @ui_protocol.ScrollbarMode::Fixed,
  )
  let child_rect = fixed_app.query_rect("sb-child").unwrap()
  assert_eq(child_rect.width, (188.0 : Float))
  assert_eq(child_rect.height, (1000.0 : Float))

  // Without any scrolling or hover, Fixed mode emits both 12px gutter track and thumb.
  let fixed_ops = fixed_app.build_display_list()
  let mut saw_fixed_gutter = false
  let mut saw_fixed_thumb = false
  for op in fixed_ops {
    match op {
      @engine_core.DisplayOp::FillRoundedRect(rect~, color~, opacity~, ..) if color.r ==
        148 &&
        color.g == 163 &&
        color.b == 184 => {
        if rect.x == (188.0 : Float) &&
          rect.width == (12.0 : Float) &&
          rect.height == (200.0 : Float) &&
          opacity == (1.0 : Float) {
          saw_fixed_gutter = true
        }
        if rect.width == (7.0 : Float) &&
          rect.height > (28.0 : Float) &&
          opacity == (1.0 : Float) {
          saw_fixed_thumb = true
        }
      }
      _ => ()
    }
  }
  assert_eq(saw_fixed_gutter, true)
  assert_eq(saw_fixed_thumb, true)

  // Contrast with Overlay mode: child gets full 200px width and no scrollbar is drawn initially.
  let (overlay_app, _, _) = make_scrollbar_test_app(
    @ui_protocol.ScrollbarMode::Overlay,
  )
  assert_eq(overlay_app.query_rect("sb-child").unwrap().width, (200.0 : Float))
  let mut overlay_sb_ops = 0
  for op in overlay_app.build_display_list() {
    if is_scrollbar_fill_op(op) {
      overlay_sb_ops = overlay_sb_ops + 1
    }
  }
  assert_eq(overlay_sb_ops, 0)
}

///|
test "ScrollbarMode::Overlay reveals on hover, stays visible with zero animations while hovered, and fades after leave" {
  let (app, _, _) = make_scrollbar_test_app(@ui_protocol.ScrollbarMode::Overlay)

  // Initially hidden (no scroll, no hover).
  let mut init_sb_ops = 0
  for op in app.build_display_list() {
    if is_scrollbar_fill_op(op) {
      init_sb_ops = init_sb_ops + 1
    }
  }
  assert_eq(init_sb_ops, 0)
  assert_eq(app.active_animation_count(), 0)

  // Hovering the right 14px overlay strip reveals track + thumb with 0 active animations.
  let _ = app.pointer_move(194.0, 60.0)
  assert_eq(app.resolved_cursor(), @ui_protocol.CursorIcon::Pointer)
  assert_eq(app.active_animation_count(), 0)
  let mut hovered_sb_ops = 0
  for op in app.build_display_list() {
    if is_scrollbar_fill_op(op) {
      hovered_sb_ops = hovered_sb_ops + 1
    }
  }
  assert_eq(hovered_sb_ops, 2)

  // Advancing 1000ms (single large advance + multi-frame steps) while hovered causes zero fade-out.
  app.advance(ms=1000.0)
  assert_eq(app.active_animation_count(), 0)
  for _ in 0..<20 {
    app.advance(ms=50.0)
  }
  assert_eq(app.active_animation_count(), 0)
  let mut still_visible_ops = 0
  for op in app.build_display_list() {
    match op {
      @engine_core.DisplayOp::FillRoundedRect(color~, opacity~, ..) if color.r ==
        148 &&
        color.g == 163 &&
        color.b == 184 &&
        opacity == (1.0 : Float) => still_visible_ops = still_visible_ops + 1
      _ => ()
    }
  }
  assert_eq(still_visible_ops, 2)

  // Moving pointer out of the right strip starts fade-out and eventually hides the scrollbar.
  let _ = app.pointer_move(40.0, 60.0)
  assert_eq(app.active_animation_count(), 1)
  for _ in 0..<20 {
    app.advance(ms=50.0)
  }
  assert_eq(app.active_animation_count(), 0)
  let mut after_leave_ops = 0
  for op in app.build_display_list() {
    if is_scrollbar_fill_op(op) {
      after_leave_ops = after_leave_ops + 1
    }
  }
  assert_eq(after_leave_ops, 0)
}

///|
test "scrollbar thumb drag updates scroll_y proportionally, dispatches Scroll event, and prevents click fall-through" {
  let (app, scroller, child) = make_scrollbar_test_app(
    @ui_protocol.ScrollbarMode::Overlay,
  )
  let scroll_events : Array[Float] = []
  let child_hits : Ref[Int32] = Ref(0)
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=scroller,
      kind=@ui_protocol.EventKind::Scroll,
      handler_id=@ui_protocol.HandlerId::new(101U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=child,
      kind=@ui_protocol.EventKind::PointerDown,
      handler_id=@ui_protocol.HandlerId::new(201U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=child,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(202U),
    ),
  )
  app.set_event_dispatcher(fn(hid, evt) {
    if hid.value == 101U {
      if evt is @ui_protocol.EventFrame::Scroll(scroll_y~, ..) {
        scroll_events.push(scroll_y)
      }
    } else if hid.value == 201U || hid.value == 202U {
      child_hits.val = child_hits.val + 1
    }
  })
  app.advance()

  // Viewport=200, content=1000 -> max_y=800, track_h=192, thumb_h=38.4, usable=153.6.
  // Press directly on the thumb (y=20 is inside [4.0, 42.4]).
  let down_ok = app.pointer_down(194.0, 20.0)
  assert_eq(down_ok, true)
  assert_eq(child_hits.val, 0)
  assert_eq(app.resolved_cursor(), @ui_protocol.CursorIcon::Grabbing)

  // Drag halfway down the usable track (+76.8px) -> scroll_y should be 400.0.
  let move_ok = app.pointer_move(194.0, 96.8)
  assert_eq(move_ok, true)
  assert_eq(app.resolved_cursor(), @ui_protocol.CursorIcon::Grabbing)
  let (_, sy_mid) = app.arena().scroll_offset(scroller)
  assert_true(sy_mid > 399.0 && sy_mid < 401.0)
  assert_eq(scroll_events.length(), 1)
  assert_true(
    scroll_events[0] > (399.0 : Float) && scroll_events[0] < (401.0 : Float),
  )
  assert_eq(child_hits.val, 0)

  // Drag to bottom of track (+153.6px) -> scroll_y clamps cleanly to max_y=800.0.
  let _ = app.pointer_move(194.0, 173.6)
  let (_, sy_end) = app.arena().scroll_offset(scroller)
  assert_true(sy_end > 799.0 && sy_end <= 800.0)
  assert_eq(scroll_events.length(), 2)
  assert_true(scroll_events[1] > (799.0 : Float))

  // Release pointer -> further pointer moves no longer drag scroll_y.
  let up_ok = app.pointer_up(194.0, 173.6)
  assert_eq(up_ok, true)
  let _ = app.pointer_move(194.0, 30.0)
  let (_, sy_after_up) = app.arena().scroll_offset(scroller)
  assert_eq(sy_after_up, sy_end)
  assert_eq(child_hits.val, 0)
}

///|
test "clicking scrollbar track jumps scroll position immediately without falling through to content" {
  let (app, scroller, child) = make_scrollbar_test_app(
    @ui_protocol.ScrollbarMode::Fixed,
  )
  let scroll_events : Array[Float] = []
  let child_hits : Ref[Int32] = Ref(0)
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=scroller,
      kind=@ui_protocol.EventKind::Scroll,
      handler_id=@ui_protocol.HandlerId::new(101U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=child,
      kind=@ui_protocol.EventKind::PointerDown,
      handler_id=@ui_protocol.HandlerId::new(201U),
    ),
  )
  app.set_event_dispatcher(fn(hid, evt) {
    if hid.value == 101U {
      if evt is @ui_protocol.EventFrame::Scroll(scroll_y~, ..) {
        scroll_events.push(scroll_y)
      }
    } else if hid.value == 201U {
      child_hits.val = child_hits.val + 1
    }
  })
  app.advance()

  // At scroll_y=0, thumb spans [4.0, 42.4]. Clicking track at y=150 jumps immediately.
  let down_ok = app.pointer_down(194.0, 150.0)
  assert_eq(down_ok, true)
  assert_eq(child_hits.val, 0)

  // Expected target_y = (150 - 4 - 19.2) / 153.6 * 800 ~= 660.4167.
  let (_, sy) = app.arena().scroll_offset(scroller)
  assert_true(sy > 655.0 && sy < 666.0)
  assert_eq(scroll_events.length(), 1)
  assert_true(
    scroll_events[0] > (655.0 : Float) && scroll_events[0] < (666.0 : Float),
  )
  let _ = app.pointer_up(194.0, 150.0)
}

///|
test "Tab and Shift+Tab cycle across KeyDown-bound controls, toggle focus-visible ring, and respect MultilineTextInput" {
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let input_id = @ui_protocol.NodeId::new(2U)
  let btn_id = @ui_protocol.NodeId::new(3U)
  let check_id = @ui_protocol.NodeId::new(4U)
  let editor_id = @ui_protocol.NodeId::new(5U)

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
      gap: Some(8.0),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  let setup_ctrl = fn(
    id : @ui_protocol.NodeId,
    role : @ui_protocol.A11yRole,
    hid : UInt32,
  ) {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
    app.apply_command(
      @ui_protocol.Command::SetLayoutStyle(id~, style={
        ..@ui_protocol.LayoutStyle::empty(),
        width: Some(@ui_protocol.Size::Px(140.0)),
        height: Some(@ui_protocol.Size::Px(32.0)),
      }),
    )
    app.apply_command(
      @ui_protocol.Command::SetVisualStyle(id~, style={
        ..@ui_protocol.VisualStyle::empty(),
        radius: Some(6.0),
      }),
    )
    app.apply_command(
      @ui_protocol.Command::SetSemantics(id~, props={
        ..@ui_protocol.A11yProps::empty(),
        role: Some(role),
        state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
      }),
    )
    app.apply_command(
      @ui_protocol.Command::BindEvent(
        id~,
        kind=@ui_protocol.EventKind::KeyDown,
        handler_id=@ui_protocol.HandlerId::new(hid),
      ),
    )
    app.apply_command(
      @ui_protocol.Command::BindEvent(
        id~,
        kind=@ui_protocol.EventKind::Click,
        handler_id=@ui_protocol.HandlerId::new(hid + 100U),
      ),
    )
    app.apply_command(
      @ui_protocol.Command::InsertChild(parent=root, child=id, index=-1),
    )
  }
  setup_ctrl(input_id, @ui_protocol.A11yRole::TextInput, 10U)
  setup_ctrl(btn_id, @ui_protocol.A11yRole::Button, 20U)
  setup_ctrl(check_id, @ui_protocol.A11yRole::CheckBox, 30U)
  setup_ctrl(editor_id, @ui_protocol.A11yRole::MultilineTextInput, 40U)

  let editor_tab_count : Ref[Int32] = Ref(0)
  let other_tab_count : Ref[Int32] = Ref(0)
  app.set_event_dispatcher(fn(hid, evt) {
    match evt {
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) if key_code == @ui_protocol.KEY_TAB =>
        if hid.value == 40U {
          editor_tab_count.val = editor_tab_count.val + 1
        } else {
          other_tab_count.val = other_tab_count.val + 1
        }
      _ => ()
    }
  })
  app.advance()

  let has_focus_ring = fn() -> Bool {
    let target_col = @ui_protocol.Color::rgba(99, 102, 241, 0.85)
    for op in app.build_display_list() {
      match op {
        @engine_core.DisplayOp::StrokeRoundedRect(width~, color~, ..) if width ==
          (2.0 : Float) &&
          color == target_col => return true
        _ => ()
      }
    }
    false
  }

  assert_eq(app.arena().is_keyboard_focus_visible(), false)
  assert_eq(has_focus_ring(), false)

  // Tab 1 -> TextInput (keyboard_focus_visible=true, but TextInput suppresses generic focus ring).
  assert_eq(app.press_key(@ui_protocol.KEY_TAB), true)
  assert_eq(app.arena().focused_node_id(), Some(input_id))
  assert_eq(app.arena().is_keyboard_focus_visible(), true)
  assert_eq(has_focus_ring(), false)

  // Tab 2 -> Button (moves focus even though TextInput bound KeyDown; emits focus ring!).
  assert_eq(app.press_key(@ui_protocol.KEY_TAB), true)
  assert_eq(app.arena().focused_node_id(), Some(btn_id))
  assert_eq(app.arena().is_keyboard_focus_visible(), true)
  assert_eq(has_focus_ring(), true)

  // Tab 3 -> CheckBox (moves focus even though Button bound KeyDown; emits focus ring!).
  assert_eq(app.press_key(@ui_protocol.KEY_TAB), true)
  assert_eq(app.arena().focused_node_id(), Some(check_id))
  assert_eq(has_focus_ring(), true)
  assert_eq(other_tab_count.val, 0)

  // Shift+Tab -> back to Button.
  assert_eq(
    app.press_key(@ui_protocol.KEY_TAB, modifiers=@ui_protocol.KEY_MOD_SHIFT),
    true,
  )
  assert_eq(app.arena().focused_node_id(), Some(btn_id))
  assert_eq(app.arena().is_keyboard_focus_visible(), true)

  // PointerDown clears keyboard_focus_visible so mouse interaction never shows a focus ring.
  let _ = app.pointer_down(20.0, 48.0)
  assert_eq(app.arena().is_keyboard_focus_visible(), false)
  assert_eq(has_focus_ring(), false)

  // Tab into MultilineTextInput: bare Tab dispatches to editor handler instead of cycling away.
  assert_eq(app.press_key(@ui_protocol.KEY_TAB), true) // check_id
  assert_eq(app.press_key(@ui_protocol.KEY_TAB), true) // editor_id
  assert_eq(app.arena().focused_node_id(), Some(editor_id))
  assert_eq(has_focus_ring(), false)
  assert_eq(app.press_key(@ui_protocol.KEY_TAB), true)
  assert_eq(app.arena().focused_node_id(), Some(editor_id))
  assert_eq(editor_tab_count.val, 1)

  // Ctrl+Tab escapes MultilineTextInput and cycles back to input_id.
  assert_eq(
    app.press_key(@ui_protocol.KEY_TAB, modifiers=@ui_protocol.KEY_MOD_CTRL),
    true,
  )
  assert_eq(app.arena().focused_node_id(), Some(input_id))
}

///|
test "Escape dismisses topmost active z-index Modal whether focus is outside or on an inner Button without double-firing" {
  let app = @engine_core.HeadlessApp::new(width=600, height=400)
  let root = @ui_protocol.NodeId::new(1U)
  let bg_trigger = @ui_protocol.NodeId::new(2U)
  let backdrop = @ui_protocol.NodeId::new(3U)
  let dialog_card = @ui_protocol.NodeId::new(4U)
  let inner_btn = @ui_protocol.NodeId::new(5U)
  let top_popup = @ui_protocol.NodeId::new(6U)

  for id in [root, bg_trigger, backdrop, dialog_card, inner_btn, top_popup] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=bg_trigger, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=backdrop, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Fixed),
      z_index: Some(500),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=dialog_card, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Dialog),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=inner_btn, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=top_popup, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Fixed),
      z_index: Some(700),
      width: Some(@ui_protocol.Size::Px(120.0)),
      height: Some(@ui_protocol.Size::Px(80.0)),
    }),
  )
  // Start with top_popup hidden so only modal is active first.
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=top_popup, props={
      ..@ui_protocol.A11yProps::empty(),
      state_bits: Some(@ui_protocol.A11Y_STATE_HIDDEN),
    }),
  )

  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=bg_trigger, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=backdrop, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=backdrop,
      child=dialog_card,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=dialog_card,
      child=inner_btn,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=top_popup, index=-1),
  )

  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=bg_trigger,
      kind=@ui_protocol.EventKind::KeyDown,
      handler_id=@ui_protocol.HandlerId::new(1U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=backdrop,
      kind=@ui_protocol.EventKind::KeyDown,
      handler_id=@ui_protocol.HandlerId::new(2U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=dialog_card,
      kind=@ui_protocol.EventKind::KeyDown,
      handler_id=@ui_protocol.HandlerId::new(3U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=inner_btn,
      kind=@ui_protocol.EventKind::KeyDown,
      handler_id=@ui_protocol.HandlerId::new(4U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=top_popup,
      kind=@ui_protocol.EventKind::KeyDown,
      handler_id=@ui_protocol.HandlerId::new(5U),
    ),
  )

  let modal_closes : Ref[Int32] = Ref(0)
  let popup_closes : Ref[Int32] = Ref(0)
  app.set_event_dispatcher(fn(hid, evt) {
    match evt {
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) if key_code == @ui_protocol.KEY_ESCAPE =>
        if hid.value == 2U || hid.value == 3U {
          modal_closes.val = modal_closes.val + 1
          app.apply_command(
            @ui_protocol.Command::SetSemantics(id=backdrop, props={
              ..@ui_protocol.A11yProps::empty(),
              state_bits: Some(@ui_protocol.A11Y_STATE_HIDDEN),
            }),
          )
        } else if hid.value == 5U {
          popup_closes.val = popup_closes.val + 1
          app.apply_command(
            @ui_protocol.Command::SetSemantics(id=top_popup, props={
              ..@ui_protocol.A11yProps::empty(),
              state_bits: Some(@ui_protocol.A11Y_STATE_HIDDEN),
            }),
          )
        }
      _ => ()
    }
  })
  app.advance()

  // Case 1: Focus is on background trigger button behind open modal -> Esc dismisses modal once!
  app.arena().set_focus(bg_trigger)
  assert_eq(app.press_key(@ui_protocol.KEY_ESCAPE), true)
  assert_eq(modal_closes.val, 1)

  // Re-open modal and focus inner_btn (which binds KeyDown and ignores Esc) -> Esc bubbles to dialog_card and closes modal ONCE (no double fire on backdrop!).
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=backdrop, props={
      ..@ui_protocol.A11yProps::empty(),
      state_bits: Some(@ui_protocol.A11Y_STATE_NONE),
    }),
  )
  app.arena().set_focus(inner_btn)
  assert_eq(app.press_key(@ui_protocol.KEY_ESCAPE), true)
  assert_eq(modal_closes.val, 2)

  // Case 3: Both modal (z=500) and top_popup (z=700) are open -> first Esc closes top_popup only, second Esc closes modal.
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=backdrop, props={
      ..@ui_protocol.A11yProps::empty(),
      state_bits: Some(@ui_protocol.A11Y_STATE_NONE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=top_popup, props={
      ..@ui_protocol.A11yProps::empty(),
      state_bits: Some(@ui_protocol.A11Y_STATE_NONE),
    }),
  )
  app.arena().set_focus(inner_btn)
  assert_eq(app.press_key(@ui_protocol.KEY_ESCAPE), true)
  assert_eq(popup_closes.val, 1)
  assert_eq(modal_closes.val, 2)
  assert_eq(app.press_key(@ui_protocol.KEY_ESCAPE), true)
  assert_eq(modal_closes.val, 3)
}

///|
test "Dialog Focus Trap keeps Tab and Shift+Tab strictly inside an open Dialog and releases when hidden" {
  let app = @engine_core.HeadlessApp::new(width=600, height=400)
  let root = @ui_protocol.NodeId::new(1U)
  let bg_btn = @ui_protocol.NodeId::new(2U)
  let backdrop = @ui_protocol.NodeId::new(3U)
  let dialog_card = @ui_protocol.NodeId::new(4U)
  let dlg_input = @ui_protocol.NodeId::new(5U)
  let dlg_ok = @ui_protocol.NodeId::new(6U)

  for id in [root, bg_btn, backdrop, dialog_card, dlg_input, dlg_ok] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=bg_btn, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=backdrop, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Fixed),
      z_index: Some(500),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  // Backdrop binds Click for click-outside dismissal but has no explicit role -> must NOT be Tab-focusable.
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=backdrop,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(99U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=dialog_card, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Dialog),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=dlg_input, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::TextInput),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=dlg_ok, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=bg_btn, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=backdrop, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=backdrop,
      child=dialog_card,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=dialog_card,
      child=dlg_input,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=dialog_card,
      child=dlg_ok,
      index=-1,
    ),
  )
  app.advance()

  // While dialog is open, focusable_node_ids contains ONLY dialog's interactive children (not bg_btn, backdrop, or dialog_card).
  assert_eq(app.arena().focusable_node_ids(), [dlg_input, dlg_ok])
  assert_eq(app.press_key(@ui_protocol.KEY_TAB), true)
  assert_eq(app.arena().focused_node_id(), Some(dlg_input))
  assert_eq(app.press_key(@ui_protocol.KEY_TAB), true)
  assert_eq(app.arena().focused_node_id(), Some(dlg_ok))
  assert_eq(app.press_key(@ui_protocol.KEY_TAB), true)
  assert_eq(app.arena().focused_node_id(), Some(dlg_input))
  assert_eq(
    app.press_key(@ui_protocol.KEY_TAB, modifiers=@ui_protocol.KEY_MOD_SHIFT),
    true,
  )
  assert_eq(app.arena().focused_node_id(), Some(dlg_ok))

  // Once backdrop is hidden (modal closed), focus trap releases and Tab returns to bg_btn.
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=backdrop, props={
      ..@ui_protocol.A11yProps::empty(),
      state_bits: Some(@ui_protocol.A11Y_STATE_HIDDEN),
    }),
  )
  assert_eq(app.arena().focusable_node_ids(), [bg_btn])
  assert_eq(app.press_key(@ui_protocol.KEY_TAB), true)
  assert_eq(app.arena().focused_node_id(), Some(bg_btn))
}

///|
test "GpuSceneCompiler::reset_atlas clears streaming_revisions and re-uploads live surfaces" {
  let compiler = @engine_core.GpuSceneCompiler::new()
  let sid = @engine_core.alloc_streaming_surface_id()
  let rgba = Bytes::make(4 * 4 * 4, b'\xFF')
  let ops : Array[@engine_core.DisplayOp] = [
    @engine_core.DisplayOp::DrawStreamingSurface(
      rect={ x: 0.0, y: 0.0, width: 64.0, height: 64.0, },
      radius=0.0,
      surface_id=sid,
      revision=1U,
      img_width=4,
      img_height=4,
      filter=@ui_protocol.FilterMode::Nearest,
      rgba~,
      opacity=1.0,
    ),
  ]
  let b1 = compiler.compile(128, 128, ops)
  assert_eq(b1.streaming_uploads.length(), 1)
  // Steady-state frame with same revision uploads nothing.
  let b2 = compiler.compile(128, 128, ops)
  assert_eq(b2.streaming_uploads.length(), 0)
  // After reset_atlas (e.g. GPU->CPU fallback / device reset), same revision must re-upload!
  compiler.reset_atlas()
  let b3 = compiler.compile(128, 128, ops)
  assert_eq(b3.streaming_uploads.length(), 1)
  assert_eq(b3.streaming_uploads[0].surface_id, sid)
}

///|
test "HeadlessApp::scroll reaches Custom streaming_surface, release_key dispatches KeyUp, and pointer carries modifiers/button" {
  @ui_protocol.reset_bridge()
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let canvas = @ui_protocol.NodeId::new(2U)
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
      id=canvas,
      kind=@ui_protocol.NodeKind::Custom,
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
    @ui_protocol.Command::SetLayoutStyle(id=canvas, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(300.0)),
      height: Some(@ui_protocol.Size::Px(200.0)),
    }),
  )
  let got_scroll : Ref[(Float, Float)] = Ref((0.0, 0.0))
  let got_down : Ref[(Byte, Byte)] = Ref((b'\x00', b'\x00'))
  let got_move_mod : Ref[Byte] = Ref(b'\x00')
  let got_up : Ref[(Byte, Byte)] = Ref((b'\x00', b'\x00'))
  let got_key_up : Ref[(UInt32, Byte)] = Ref((0U, b'\x00'))

  let h_scroll = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Scroll(dx~, dy~, ..) => got_scroll.val = (dx, dy)
      _ => ()
    }
  })
  let h_down = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Pointer(button~, modifiers~, ..) =>
        got_down.val = (button, modifiers)
      _ => ()
    }
  })
  let h_move = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Pointer(modifiers~, ..) =>
        got_move_mod.val = modifiers
      _ => ()
    }
  })
  let h_up = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Pointer(button~, modifiers~, ..) =>
        got_up.val = (button, modifiers)
      _ => ()
    }
  })
  let h_keyup = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyUp,
        key_code~,
        modifiers~,
        ..
      ) => got_key_up.val = (key_code, modifiers)
      _ => ()
    }
  })
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=canvas,
      kind=@ui_protocol.EventKind::Scroll,
      handler_id=h_scroll,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=canvas,
      kind=@ui_protocol.EventKind::PointerDown,
      handler_id=h_down,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=canvas,
      kind=@ui_protocol.EventKind::PointerMove,
      handler_id=h_move,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=canvas,
      kind=@ui_protocol.EventKind::PointerUp,
      handler_id=h_up,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=canvas,
      kind=@ui_protocol.EventKind::KeyUp,
      handler_id=h_keyup,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=canvas, index=-1),
  )
  app.advance()

  assert_true(app.scroll(50.0, 50.0, 4.0, -36.0))
  assert_eq(got_scroll.val, (4.0, -36.0))
  assert_true(
    app.pointer_down(
      50.0,
      50.0,
      button=b'\x02',
      modifiers=@ui_protocol.KEY_MOD_ALT,
    ),
  )
  assert_eq(got_down.val, (b'\x02', @ui_protocol.KEY_MOD_ALT))
  assert_true(
    app.pointer_move(60.0, 55.0, modifiers=@ui_protocol.KEY_MOD_SHIFT),
  )
  assert_eq(got_move_mod.val, @ui_protocol.KEY_MOD_SHIFT)
  assert_true(
    app.pointer_up(
      60.0,
      55.0,
      button=b'\x02',
      modifiers=@ui_protocol.KEY_MOD_CTRL,
    ),
  )
  assert_eq(got_up.val, (b'\x02', @ui_protocol.KEY_MOD_CTRL))
  // PointerDown focused `canvas`, so release_key dispatches KeyUp to it.
  assert_true(app.release_key(65U, modifiers=@ui_protocol.KEY_MOD_SHIFT))
  assert_eq(got_key_up.val, (65U, @ui_protocol.KEY_MOD_SHIFT))
}

///|
test "TextLayoutCache uses distinct shaping keys for sans vs monospace" {
  @engine_core.install_deterministic_headless_font()
  let cache = @engine_core.TextLayoutCache::new()
  let sans_style : @ui_protocol.TextStyle = {
    ..@ui_protocol.TextStyle::default(),
    font_size: 16.0,
    monospace: false,
  }
  let mono_style : @ui_protocol.TextStyle = {
    ..@ui_protocol.TextStyle::default(),
    font_size: 16.0,
    monospace: true,
  }
  let s_sans = cache.get_or_shape("iiii", sans_style)
  let s_mono = cache.get_or_shape("iiii", mono_style)
  // Both must miss independently (distinct shaping cache keys) and have distinct widths!
  assert_eq(cache.stats().shaping_misses, 2)
  assert_eq(cache.stats().shaping_entries, 2)
  assert_true(s_mono.natural_width > s_sans.natural_width)
  // Monospace 'iiii' and 'WWWW' have identical advance width.
  let s_mono_w = cache.get_or_shape("WWWW", mono_style)
  assert_eq(s_mono.natural_width, s_mono_w.natural_width)
  @engine_core.uninstall_deterministic_headless_font()
}

///|
test "apply_window_frame_rgba rounds outer corners and draws 1px border" {
  let w = 64
  let h = 48
  let bg = @ui_protocol.Color::hex(0x102030U)
  let border = @ui_protocol.Color::hex(0xE04080U)
  let fb = @engine_core.Framebuffer::new(w, h, bg~)
  let raw = Bytes::from_array(fb.raw_pixels())

  // Disabled frame (radius=0, border_width=0) keeps corners opaque and pixels identical.
  let unframed = @engine_core.apply_window_frame_rgba(
    raw,
    w,
    h,
    radius=0.0,
    border_color=border,
    border_width=0.0,
  )
  assert_eq(unframed[0], bg.r)
  assert_eq(unframed[1], bg.g)
  assert_eq(unframed[2], bg.b)
  assert_eq(unframed[3], b'\xFF')

  // Win11-style 8px rounded corners + 1px border.
  let framed = @engine_core.apply_window_frame_rgba(
    raw,
    w,
    h,
    radius=8.0,
    border_color=border,
    border_width=1.0,
  )
  // All 4 outer corners must be fully transparent (alpha == 0).
  let corners = [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]
  for c in corners {
    let (cx, cy) = c
    let off = (cy * w + cx) * 4
    assert_eq(framed[off + 3], b'\x00')
  }
  // Top-center and left-center edge pixels must take the border color.
  let top_mid = (0 * w + w / 2) * 4
  assert_eq(framed[top_mid], border.r)
  assert_eq(framed[top_mid + 1], border.g)
  assert_eq(framed[top_mid + 2], border.b)
  assert_eq(framed[top_mid + 3], b'\xFF')
  let left_mid = (h / 2 * w + 0) * 4
  assert_eq(framed[left_mid], border.r)
  assert_eq(framed[left_mid + 1], border.g)
  assert_eq(framed[left_mid + 2], border.b)
  assert_eq(framed[left_mid + 3], b'\xFF')
  // Interior center pixel must remain untouched background color.
  let center = (h / 2 * w + w / 2) * 4
  assert_eq(framed[center], bg.r)
  assert_eq(framed[center + 1], bg.g)
  assert_eq(framed[center + 2], bg.b)
  assert_eq(framed[center + 3], b'\xFF')

  // HeadlessApp::render_png_bytes supports optional frame params without changing default output.
  let app = @engine_core.HeadlessApp::new(width=w, height=h)
  app.advance()
  let png_default = app.render_png_bytes(bg~)
  let png_framed = app.render_png_bytes(
    bg~,
    frame_radius=8.0,
    frame_border_color=border,
    frame_border_width=1.0,
  )
  assert_true(png_default.length() > 32)
  assert_true(png_framed.length() > 32)
  // Valid PNG signature (\x89PNG)
  assert_eq(png_framed[0], b'\x89')
  assert_eq(png_framed[1], b'P')
  assert_eq(png_framed[2], b'N')
  assert_eq(png_framed[3], b'G')
  assert_true(png_framed != png_default)
}

///|
test "HeadlessApp::drop_files_at bubbles from child to nearest FileDrop ancestor and respects z-index overlays" {
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let dropzone = @ui_protocol.NodeId::new(2U)
  let inner_label = @ui_protocol.NodeId::new(3U)
  let modal = @ui_protocol.NodeId::new(4U)

  for id in [root, dropzone, modal] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=inner_label,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
      padding: Some(@ui_protocol.Edge::all(20.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=dropzone, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(120.0)),
      padding: Some(@ui_protocol.Edge::all(12.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetText(id=inner_label, content="Drop files here"),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=dropzone,
      child=inner_label,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=dropzone, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=dropzone,
      kind=@ui_protocol.EventKind::FileDrop,
      handler_id=@ui_protocol.HandlerId::new(91U),
    ),
  )

  let dropped : Array[(Array[String], Float, Float)] = []
  app.set_event_dispatcher(fn(hid, evt) {
    if hid.value == 91U {
      match evt {
        @ui_protocol.EventFrame::FileDrop(paths~, x~, y~) =>
          dropped.push((paths, x, y))
        _ => ()
      }
    }
  })
  app.advance()

  // Dropping on the inner Text child bubbles up to the dropzone FileDrop handler.
  assert_eq(app.drop_files_at(45.0, 40.0, ["/tmp/a.png", "/tmp/b.pdf"]), true)
  assert_eq(dropped.length(), 1)
  assert_eq(dropped[0].0, ["/tmp/a.png", "/tmp/b.pdf"])
  assert_eq(dropped[0].1, (45.0 : Float))
  assert_eq(dropped[0].2, (40.0 : Float))

  // Dropping outside the dropzone or with empty paths returns false.
  assert_eq(app.drop_files_at(350.0, 260.0, ["/tmp/c.txt"]), false)
  assert_eq(app.drop_files_at(45.0, 40.0, []), false)

  // A visible z-index overlay covering the dropzone blocks drops onto elements behind it.
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=modal, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Fixed),
      top: Some(0.0),
      left: Some(0.0),
      width: Some(@ui_protocol.Size::Px(400.0)),
      height: Some(@ui_protocol.Size::Px(300.0)),
      z_index: Some(100),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=modal, index=-1),
  )
  app.advance()
  assert_eq(app.drop_files_at(45.0, 40.0, ["/tmp/blocked.txt"]), false)
  assert_eq(dropped.length(), 1)
}

///|
test "TextInput end-of-text click hit_test_index and caret visibility past TextOverflow::Clip boundary" {
  let app = @engine_core.HeadlessApp::new(width=320, height=120)
  let root = @ui_protocol.NodeId::new(1U)
  let input_box = @ui_protocol.NodeId::new(2U)
  let viewport = @ui_protocol.NodeId::new(3U)
  let text_id = @ui_protocol.NodeId::new(4U)

  for id in [root, input_box, viewport] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=text_id,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
      padding: Some(@ui_protocol.Edge::all(12.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=input_box, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Row),
      width: Some(@ui_protocol.Size::Px(240.0)),
      height: Some(@ui_protocol.Size::Px(36.0)),
      padding: Some(@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0)),
      align: Some(@ui_protocol.Align::Center),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=input_box, style={
      ..@ui_protocol.VisualStyle::empty(),
      clip_overflow: Some(true),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=viewport, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Row),
      flex_grow: Some(1.0),
      min_width: Some(@ui_protocol.Size::Px(0.0)),
      height: Some(@ui_protocol.Size::Px(20.0)),
      align: Some(@ui_protocol.Align::Center),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=viewport, style={
      ..@ui_protocol.VisualStyle::empty(),
      clip_overflow: Some(true),
    }),
  )
  let sample = "Hello"
  app.apply_command(@ui_protocol.Command::SetText(id=text_id, content=sample))
  app.apply_command(
    @ui_protocol.Command::SetTextStyle(id=text_id, style={
      ..@ui_protocol.TextStyle::default(),
      font_size: 14.0,
      color: @ui_protocol.Color::hex(0x111827U),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=text_id, style={
      ..@ui_protocol.VisualStyle::empty(),
      text_overflow: Some(@ui_protocol.TextOverflow::Clip),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=viewport, child=text_id, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=input_box,
      child=viewport,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=input_box, index=-1),
  )
  app.arena().set_focus(input_box)
  app
  .arena()
  .set_text_selection(
    text_id,
    sample.length(),
    sample.length(),
    sample.length(),
  )
  app.advance()

  // Clicking far past text end must resolve to sample.length().
  assert_eq(
    @ui_protocol.hit_test_text(text_id, 500.0, 8.0),
    Some(sample.length()),
  )

  let text_rect = app.arena().layout_rect_of(text_id).unwrap()
  let ops = app.build_display_list()
  let mut text_clip_depth = 0
  let mut inside_text_clip = false
  let mut saw_caret_outside_text_clip = false
  for op in ops {
    match op {
      @engine_core.DisplayOp::PushClip(rect~) =>
        if rect == text_rect {
          inside_text_clip = true
          text_clip_depth = 1
        } else if inside_text_clip {
          text_clip_depth = text_clip_depth + 1
        }
      @engine_core.DisplayOp::PopClip =>
        if inside_text_clip {
          text_clip_depth = text_clip_depth - 1
          if text_clip_depth == 0 {
            inside_text_clip = false
          }
        }
      @engine_core.DisplayOp::FillRoundedRect(rect~, color~, ..) if rect.width ==
        (1.0 : Float) &&
        color == @ui_protocol.Color::hex(0x111827U) =>
        if !inside_text_clip &&
          rect.x >= text_rect.x + text_rect.width - (0.5 : Float) {
          saw_caret_outside_text_clip = true
        }
      _ => ()
    }
  }
  assert_true(saw_caret_outside_text_clip)
}

///|
test "Rounded clipped container draws border after PopClip so opaque child rows never erase rounded borders" {
  let app = @engine_core.HeadlessApp::new(width=240, height=160)
  let root = @ui_protocol.NodeId::new(1U)
  let table_card = @ui_protocol.NodeId::new(2U)
  let header_row = @ui_protocol.NodeId::new(3U)
  let body_row = @ui_protocol.NodeId::new(4U)

  for id in [root, table_card, header_row, body_row] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
      padding: Some(@ui_protocol.Edge::all(20.0)),
    }),
  )
  let border_col = @ui_protocol.Color::hex(0xEF4444U)
  let header_bg = @ui_protocol.Color::hex(0x1E293BU)
  let body_bg = @ui_protocol.Color::hex(0x334155U)
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=table_card, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      width: Some(@ui_protocol.Size::Px(180.0)),
      height: Some(@ui_protocol.Size::Px(80.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=table_card, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x0F172AU)),
      radius: Some(8.0),
      border_width: Some(1.0),
      border_color: Some(border_col),
      clip_overflow: Some(true),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=header_row, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Px(40.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=header_row, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(header_bg),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=body_row, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Px(40.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=body_row, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(body_bg),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=table_card,
      child=header_row,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=table_card,
      child=body_row,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=table_card, index=-1),
  )
  app.advance()

  let ops = app.build_display_list()
  let mut clip_idx = -1
  let mut pop_idx = -1
  let mut border_idx = -1
  let mut header_idx = -1
  for i in 0..<ops.length() {
    match ops[i] {
      @engine_core.DisplayOp::PushRoundedClip(radius~, ..) if radius ==
        (7.5 : Float) => clip_idx = i
      @engine_core.DisplayOp::PopClip => pop_idx = i
      @engine_core.DisplayOp::StrokeRoundedRect(color~, ..) if color ==
        border_col => border_idx = i
      @engine_core.DisplayOp::FillRoundedRect(color~, ..) if color == header_bg =>
        header_idx = i
      _ => ()
    }
  }
  assert_true(clip_idx >= 0)
  assert_true(header_idx > clip_idx)
  assert_true(pop_idx > header_idx)
  assert_true(border_idx > pop_idx)

  // Rasterized top-center and bottom-center border pixels must preserve the red border color.
  let fb = app.render_framebuffer(bg=@ui_protocol.Color::hex(0xFFFFFFU))
  let top_px = fb.pixel_at(110, 20)
  let bot_px = fb.pixel_at(110, 99)
  assert_true(top_px.r.to_int() > 200 && top_px.b.to_int() < 100)
  assert_true(bot_px.r.to_int() > 200 && bot_px.b.to_int() < 100)
}

///|
test "Layout height and max_height transitions smoothly resize child and parent column over intermediate frames" {
  let app = @engine_core.HeadlessApp::new(width=400, height=400)
  let root = @ui_protocol.NodeId::new(1U)
  let parent_col = @ui_protocol.NodeId::new(2U)
  let panel = @ui_protocol.NodeId::new(3U)
  let max_panel = @ui_protocol.NodeId::new(4U)
  let inner_content = @ui_protocol.NodeId::new(5U)

  for id in [root, parent_col, panel, max_panel, inner_content] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=parent_col, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      width: Some(@ui_protocol.Size::Px(300.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=panel, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Px(0.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetTransition(
      id=panel,
      prop_bits=@engine_core.ANIM_BIT_ALL,
      transition=@ui_protocol.Transition::Tween(
        duration_ms=200.0,
        easing=@ui_protocol.Easing::EaseInOut,
      ),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=max_panel, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      max_height: Some(@ui_protocol.Size::Px(0.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=inner_content, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Px(80.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetTransition(
      id=max_panel,
      prop_bits=@engine_core.ANIM_BIT_ALL,
      transition=@ui_protocol.Transition::Tween(
        duration_ms=200.0,
        easing=@ui_protocol.Easing::Linear,
      ),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=max_panel,
      child=inner_content,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=parent_col, child=panel, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=parent_col,
      child=max_panel,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=parent_col, index=-1),
  )
  app.advance()
  assert_eq(app.arena().layout_rect_of(panel).unwrap().height, (0.0 : Float))
  assert_eq(
    app.arena().layout_rect_of(max_panel).unwrap().height,
    (0.0 : Float),
  )
  assert_eq(
    app.arena().layout_rect_of(parent_col).unwrap().height,
    (0.0 : Float),
  )

  // Trigger smooth expand of both height (0 -> 100) and max_height (0 -> 80).
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=panel, style={
      ..@ui_protocol.LayoutStyle::empty(),
      height: Some(@ui_protocol.Size::Px(100.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=max_panel, style={
      ..@ui_protocol.LayoutStyle::empty(),
      max_height: Some(@ui_protocol.Size::Px(80.0)),
    }),
  )
  assert_true(app.active_animation_count() >= 2)

  // Mid-transition at 100ms: both panels and parent column are strictly between 0 and target!
  app.advance(ms=50.0)
  let h_50 = app.arena().layout_rect_of(panel).unwrap().height
  let p_50 = app.arena().layout_rect_of(parent_col).unwrap().height
  assert_true(h_50 > (5.0 : Float) && h_50 < (95.0 : Float))
  assert_true(p_50 > h_50)

  app.advance(ms=50.0)
  let h_100 = app.arena().layout_rect_of(panel).unwrap().height
  let mh_100 = app.arena().layout_rect_of(max_panel).unwrap().height
  let p_100 = app.arena().layout_rect_of(parent_col).unwrap().height
  assert_true(h_100 > h_50 && h_100 < (95.0 : Float))
  assert_true(mh_100 > (35.0 : Float) && mh_100 < (45.0 : Float))
  assert_true(p_100 > p_50)

  // Settle to completion.
  let _ = app.settle()
  assert_true(app.is_idle())
  assert_eq(app.arena().layout_rect_of(panel).unwrap().height, (100.0 : Float))
  assert_eq(
    app.arena().layout_rect_of(max_panel).unwrap().height,
    (80.0 : Float),
  )
  assert_eq(
    app.arena().layout_rect_of(parent_col).unwrap().height,
    (180.0 : Float),
  )
}

///|
test "VisualStyle.shimmer runs continuous ambient animation without blocking HeadlessApp::settle()" {
  let app = @engine_core.HeadlessApp::new(width=300, height=100)
  let root = @ui_protocol.NodeId::new(1U)
  let skel = @ui_protocol.NodeId::new(2U)

  for id in [root, skel] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
      padding: Some(@ui_protocol.Edge::all(10.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=skel, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(24.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=skel, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x334155U)),
      radius: Some(6.0),
      shimmer: Some(true),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=skel, index=-1),
  )
  app.advance()

  // Shimmer does NOT block settle() or keep is_idle() false!
  assert_eq(app.active_animation_count(), 0)
  assert_eq(app.is_idle(), true)
  assert_eq(app.settle(), 0)
  assert_eq(app.has_active_ambient_animations(), true)

  let first_shimmer_x = fn() -> Float? {
    for op in app.build_display_list() {
      match op {
        @engine_core.DisplayOp::FillGradientRect(rect~, ..) =>
          return Some(rect.x)
        _ => ()
      }
    }
    None
  }
  let x0 = first_shimmer_x().unwrap()
  assert_eq(app.step_ambient_animations(400.0), 1)
  let x1 = first_shimmer_x().unwrap()
  assert_true(x1 > x0)
  // Still zero blocking animations after stepping ambient shimmer.
  assert_eq(app.active_animation_count(), 0)

  // Hiding the shimmer node stops ambient polling (0% idle CPU).
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=skel, style={
      ..@ui_protocol.LayoutStyle::empty(),
      display: Some(@ui_protocol.DisplayMode::None),
    }),
  )
  app.advance()
  assert_eq(app.has_active_ambient_animations(), false)
}

///|
test "Nested square PushClip inside rounded PushRoundedClip preserves outer rounded corners on CPU and GPU" {
  let app = @engine_core.HeadlessApp::new(width=240, height=180)
  let root = @ui_protocol.NodeId::new(1U)
  let card = @ui_protocol.NodeId::new(2U)
  let header = @ui_protocol.NodeId::new(3U)
  let loading_bar = @ui_protocol.NodeId::new(4U)

  for id in [root, card, header, loading_bar] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  let page_bg = @ui_protocol.Color::hex(0x0F172AU)
  let card_bg = @ui_protocol.Color::hex(0x1E293BU)
  let header_bg = @ui_protocol.Color::hex(0xEF4444U)
  let bar_bg = @ui_protocol.Color::hex(0x22C55EU)
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=card, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(140.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=card, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(card_bg),
      radius: Some(10.0),
      clip_overflow: Some(true),
    }),
  )
  // Clipped square top header (height=32, radius=0, clip_overflow=true) inside radius=10 card!
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=header, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Px(32.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=header, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(header_bg),
      clip_overflow: Some(true),
    }),
  )
  // Inner bright green 4px loading bar at top=0 inside the clipped square header!
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=loading_bar, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Px(4.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=loading_bar, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(bar_bg),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=header,
      child=loading_bar,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=card, child=header, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=card, index=-1),
  )
  app.advance()

  // 1. CPU rasterizer: top-left corner pixel (1, 1) lies outside the radius=10 arc
  //    and MUST remain page_bg (not overwritten by header_bg or bar_bg!).
  let fb = app.render_framebuffer(bg=page_bg)
  let corner_px = fb.pixel_at(1, 1)
  assert_eq(corner_px.r, page_bg.r)
  assert_eq(corner_px.g, page_bg.g)
  assert_eq(corner_px.b, page_bg.b)
  // Top-center of the 4px loading bar (100, 2) IS green bar_bg.
  let bar_mid = fb.pixel_at(100, 2)
  assert_eq(bar_mid.r, bar_bg.r)
  assert_eq(bar_mid.g, bar_bg.g)
  assert_eq(bar_mid.b, bar_bg.b)
  // Bottom-left of the 32px header (1, 30) MUST be sharp 90-degree header_bg (NOT falsely rounded!).
  let header_bot_left = fb.pixel_at(1, 30)
  assert_eq(header_bot_left.r, header_bg.r)
  assert_eq(header_bot_left.g, header_bg.g)
  assert_eq(header_bot_left.b, header_bg.b)

  // 2. GPU batch compiler: verify the loading_bar quad emitted inside nested PushClip
  //    retains GPU_QUAD_FLAG_ROUNDED_CLIP, outer card clip height=140.0, and clip_r=10.0!
  let ops = app.build_display_list()
  let compiler = @engine_core.GpuSceneCompiler::new()
  let batch = compiler.compile(240, 180, ops, bg=page_bg)
  let read_f32 = fn(off : Int32) -> Float {
    let b = batch.quad_bytes
    let u = b[off].to_uint() |
      (b[off + 1].to_uint() << 8) |
      (b[off + 2].to_uint() << 16) |
      (b[off + 3].to_uint() << 24)
    Float::reinterpret_from_uint(u)
  }
  let mut found_rounded_bar_quad = false
  for qi in 0..<batch.quad_count {
    let base = qi * 96
    let qh = read_f32(base + 12)
    let clip_h = read_f32(base + 28)
    let clip_r = read_f32(base + 52)
    let flags = read_f32(base + 76)
    if qh == (4.0 : Float) {
      assert_eq(clip_h, (140.0 : Float))
      assert_eq(clip_r, (10.0 : Float))
      assert_true((flags.to_int() & 2) != 0)
      found_rounded_bar_quad = true
    }
  }
  assert_true(found_rounded_bar_quad)
}

///|
test "Phase 21A: eval_cubic_bezier matches linear, boundary, and Naive UI standard curve" {
  assert_eq(@engine_core.eval_cubic_bezier(0.4, 0.0, 0.2, 1.0, 0.0), 0.0)
  assert_eq(@engine_core.eval_cubic_bezier(0.4, 0.0, 0.2, 1.0, 1.0), 1.0)
  let lin = @engine_core.eval_cubic_bezier(0.0, 0.0, 1.0, 1.0, 0.37)
  assert_true((lin - 0.37).abs() < 1.0e-5)
  // Standard material/Naive UI ease-in-out (0.4, 0, 0.2, 1) at t=0.5 is ~0.7745
  let mid = @engine_core.eval_cubic_bezier(0.4, 0.0, 0.2, 1.0, 0.5)
  assert_true(mid > 0.76 && mid < 0.79)
  // Verify track arena steps a CubicBezier transition cleanly
  let arena = @engine_core.NodeArena::new()
  let root = @ui_protocol.NodeId::new(1U)
  let w = @ui_protocol.CommandWriter::new()
  w.write_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  w.write_command(
    @ui_protocol.Command::SetVisualStyle(id=root, style={
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some((0.0 : Float)),
    }),
  )
  w.write_command(
    @ui_protocol.Command::SetTransition(
      id=root,
      prop_bits=@engine_core.ANIM_BIT_OPACITY,
      transition=@ui_protocol.Transition::Tween(
        duration_ms=200.0,
        easing=@ui_protocol.Easing::CubicBezier(0.4, 0.0, 0.2, 1.0),
      ),
    ),
  )
  w.write_command(
    @ui_protocol.Command::SetVisualStyle(id=root, style={
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some((1.0 : Float)),
    }),
  )
  let (_, cmds) = @ui_protocol.decode_batch(w.finish())
  for c in cmds {
    arena.apply_command(c)
  }
  let _ = arena.step_animations(100.0)
  let op_mid = arena.visual_style_of(root).unwrap().opacity.unwrap().to_double()
  assert_true(op_mid > 0.76 && op_mid < 0.79)
  let _ = arena.step_animations(100.0)
  assert_eq(arena.visual_style_of(root).unwrap().opacity, Some((1.0 : Float)))
}

///|
test "SetTextStyle smoothly animates text_color even when FontWeight changes simultaneously" {
  let arena = @engine_core.NodeArena::new()
  let txt = @ui_protocol.NodeId::new(1U)
  let c0 = @ui_protocol.Color::rgb(20, 20, 20)
  let c1 = @ui_protocol.Color::rgb(20, 180, 100)
  arena.apply_command(
    @ui_protocol.Command::CreateNode(
      id=txt,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  arena.apply_command(@ui_protocol.Command::SetText(id=txt, content="Kaguya"))
  arena.apply_command(
    @ui_protocol.Command::SetTextStyle(id=txt, style={
      font_size: 13.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: c0,
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }),
  )
  arena.apply_command(
    @ui_protocol.Command::SetTransition(
      id=txt,
      prop_bits=@engine_core.ANIM_BIT_TEXT_COLOR,
      transition=@ui_protocol.Transition::Tween(
        duration_ms=200.0,
        easing=@ui_protocol.Easing::Linear,
      ),
    ),
  )
  // Simultaneously switch weight Regular -> SemiBold AND color c0 -> c1
  arena.apply_command(
    @ui_protocol.Command::SetTextStyle(id=txt, style={
      font_size: 13.0,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: c1,
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }),
  )
  assert_true(arena.active_animation_count() > 0)
  let _ = arena.step_animations(100.0)
  let slot = arena.slot_of(txt).unwrap()
  let mid_style = arena.text_style[slot]
  assert_eq(mid_style.weight, @ui_protocol.FontWeight::SemiBold)
  // Green channel should be midway (~100) rather than snapped to 180
  let mid_g = mid_style.color.g.to_int()
  assert_true(mid_g > 60 && mid_g < 140)
  let _ = arena.step_animations(120.0)
  let end_style = arena.text_style[slot]
  assert_eq(end_style.color, c1)
}

///|
test "Global Ctrl+K shortcuts reach root, floating Buttons do not hijack Escape, and type_text bubbles to overlay" {
  let app = @engine_core.HeadlessApp::new(width=800, height=600)
  let root = @ui_protocol.NodeId::new(1U)
  let btn = @ui_protocol.NodeId::new(2U)
  let input = @ui_protocol.NodeId::new(3U)
  let modal_backdrop = @ui_protocol.NodeId::new(4U)
  let dialog_card = @ui_protocol.NodeId::new(5U)
  let floating_fab = @ui_protocol.NodeId::new(6U)

  for id in [root, btn, input, modal_backdrop, dialog_card, floating_fab] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(800.0)),
      height: Some(@ui_protocol.Size::Px(600.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=modal_backdrop, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Fixed),
      top: Some(0.0),
      right: Some(0.0),
      bottom: Some(0.0),
      left: Some(0.0),
      z_index: Some(500),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=floating_fab, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Fixed),
      right: Some(20.0),
      bottom: Some(20.0),
      width: Some(@ui_protocol.Size::Px(48.0)),
      height: Some(@ui_protocol.Size::Px(48.0)),
      z_index: Some(500),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=input, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::TextInput),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=dialog_card, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Dialog),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=floating_fab, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=input, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=modal_backdrop,
      child=dialog_card,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=root,
      child=modal_backdrop,
      index=-1,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=floating_fab, index=-1),
  )

  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=root,
      kind=@ui_protocol.EventKind::KeyDown,
      handler_id=@ui_protocol.HandlerId::new(1U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=btn,
      kind=@ui_protocol.EventKind::KeyDown,
      handler_id=@ui_protocol.HandlerId::new(2U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=input,
      kind=@ui_protocol.EventKind::KeyDown,
      handler_id=@ui_protocol.HandlerId::new(3U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=dialog_card,
      kind=@ui_protocol.EventKind::KeyDown,
      handler_id=@ui_protocol.HandlerId::new(4U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=dialog_card,
      kind=@ui_protocol.EventKind::TextInput,
      handler_id=@ui_protocol.HandlerId::new(4U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=floating_fab,
      kind=@ui_protocol.EventKind::KeyDown,
      handler_id=@ui_protocol.HandlerId::new(6U),
    ),
  )

  let root_ctrl_k : Ref[Int32] = Ref(0)
  let root_ctrl_a : Ref[Int32] = Ref(0)
  let dialog_esc : Ref[Int32] = Ref(0)
  let dialog_text : Array[String] = []
  app.set_event_dispatcher(fn(hid, evt) {
    match evt {
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        modifiers~,
        ..
      ) =>
        if hid.value == 1U {
          let has_ctrl = (modifiers & @ui_protocol.KEY_MOD_CTRL) != b'\x00'
          if has_ctrl && key_code == 75U {
            root_ctrl_k.val = root_ctrl_k.val + 1
          } else if has_ctrl && key_code == @ui_protocol.KEY_A {
            root_ctrl_a.val = root_ctrl_a.val + 1
          }
        } else if hid.value == 4U && key_code == @ui_protocol.KEY_ESCAPE {
          dialog_esc.val = dialog_esc.val + 1
        }
      @ui_protocol.EventFrame::Text(content~, ..) =>
        if hid.value == 4U {
          dialog_text.push(content)
        }
      _ => ()
    }
  })
  app.advance()

  // 1. Ctrl+K reaches root when nothing is focused, when a button is focused, and when TextInput is focused
  app.arena().clear_focus()
  assert_eq(app.press_key(75U, modifiers=@ui_protocol.KEY_MOD_CTRL), true)
  assert_eq(root_ctrl_k.val, 1)

  app.arena().set_focus(btn)
  assert_eq(app.press_key(75U, modifiers=@ui_protocol.KEY_MOD_CTRL), true)
  assert_eq(root_ctrl_k.val, 2)

  app.arena().set_focus(input)
  assert_eq(app.press_key(75U, modifiers=@ui_protocol.KEY_MOD_CTRL), true)
  assert_eq(root_ctrl_k.val, 3)

  // Standard editing chord Ctrl+A on TextInput does NOT leak to root
  assert_eq(
    app.press_key(@ui_protocol.KEY_A, modifiers=@ui_protocol.KEY_MOD_CTRL),
    true,
  )
  assert_eq(root_ctrl_a.val, 0)

  // 2. Floating Button at z=500 after modal_backdrop (z=500) must NOT steal Escape from Dialog!
  app.arena().set_focus(btn)
  assert_eq(app.press_key(@ui_protocol.KEY_ESCAPE), true)
  assert_eq(dialog_esc.val, 1)

  // 3. Typing text while unfocused routes to active Dialog's TextInput handler
  app.arena().clear_focus()
  assert_eq(app.type_text("k"), true)
  assert_eq(app.ime_commit("按钮"), true)
  assert_eq(dialog_text, ["k", "按钮"])
}

///|
test "IME preedit renders inline without hardcoded blue overlay, hides placeholder, and splices cleanly at caret" {
  let app = @engine_core.HeadlessApp::new(width=420, height=160)
  let root = @ui_protocol.NodeId::new(1U)
  let input_box = @ui_protocol.NodeId::new(2U)
  let prefix_icon = @ui_protocol.NodeId::new(3U)
  let text_vp = @ui_protocol.NodeId::new(4U)
  let edit_txt = @ui_protocol.NodeId::new(5U)
  for
    cmd in [
      @ui_protocol.Command::CreateNode(
        id=root,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
      @ui_protocol.Command::CreateNode(
        id=input_box,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
      @ui_protocol.Command::CreateNode(
        id=prefix_icon,
        kind=@ui_protocol.NodeKind::Text,
        flags=b'\x00',
        component_slot_id=0U,
      ),
      @ui_protocol.Command::CreateNode(
        id=text_vp,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
      @ui_protocol.Command::CreateNode(
        id=edit_txt,
        kind=@ui_protocol.NodeKind::Text,
        flags=b'\x00',
        component_slot_id=0U,
      ),
      @ui_protocol.Command::InsertChild(parent=root, child=input_box, index=-1),
      @ui_protocol.Command::InsertChild(
        parent=input_box,
        child=prefix_icon,
        index=-1,
      ),
      @ui_protocol.Command::InsertChild(
        parent=input_box,
        child=text_vp,
        index=-1,
      ),
      @ui_protocol.Command::InsertChild(
        parent=text_vp,
        child=edit_txt,
        index=-1,
      ),
      @ui_protocol.Command::SetLayoutStyle(id=input_box, style={
        ..@ui_protocol.LayoutStyle::empty(),
        direction: Some(@ui_protocol.Direction::Row),
        width: Some(@ui_protocol.Size::Px(320.0)),
        height: Some(@ui_protocol.Size::Px(36.0)),
        padding: Some(
          @ui_protocol.Edge::symmetric(vertical=6.0, horizontal=10.0),
        ),
        gap: Some(6.0),
      }),
      @ui_protocol.Command::SetText(id=prefix_icon, content="Q"),
      @ui_protocol.Command::SetText(id=edit_txt, content="请输入搜索词"),
      @ui_protocol.Command::SetTextStyle(id=edit_txt, style={
        font_size: 14.0,
        weight: @ui_protocol.FontWeight::Regular,
        color: @ui_protocol.Color::hex(0x94A3B8U),
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }),
      @ui_protocol.Command::SetVisualStyle(id=edit_txt, style={
        ..@ui_protocol.VisualStyle::empty(),
        text_overflow: Some(@ui_protocol.TextOverflow::Clip),
      }),
      @ui_protocol.Command::SetTextSelection(
        id=edit_txt,
        caret=0,
        sel_start=0,
        sel_end=0,
      ),
      @ui_protocol.Command::SetSemantics(id=input_box, props={
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::TextInput),
        value: Some(""),
      }),
    ] {
    app.apply_command(cmd)
  }
  app.arena().set_focus(input_box)
  app.advance()

  // Before preedit, focused_ime_anchor_rect already anchors on edit_txt (not prefix_icon!)
  assert_true(app.focused_ime_anchor_rect() is Some(_))

  // 1. Preedit on empty input hides placeholder and renders inline without hardcoded indigo blue (#4F46E5)
  let comp = app.ime_preedit("nihao")
  assert_true(comp is Some(_))
  let ops = app.build_display_list()
  let blue = @ui_protocol.Color::hex(0x4F46E5U)
  let mut saw_nihao = false
  let mut saw_placeholder = false
  let mut saw_hardcoded_blue = false
  for op in ops {
    match op {
      @engine_core.DisplayOp::DrawText(content~, style~, ..) => {
        if content == "nihao" {
          saw_nihao = true
        }
        if content == "请输入搜索词" {
          saw_placeholder = true
        }
        if style.color == blue {
          saw_hardcoded_blue = true
        }
      }
      @engine_core.DisplayOp::FillRoundedRect(color~, ..) =>
        if color == blue {
          saw_hardcoded_blue = true
        }
      _ => ()
    }
  }
  assert_true(saw_nihao)
  assert_eq(saw_placeholder, false)
  assert_eq(saw_hardcoded_blue, false)

  // 2. Empty preedit clears composition cleanly and restores placeholder
  assert_eq(app.ime_preedit(""), None)
  assert_eq(app.ime_composition(), None)

  // 3. Non-empty input with caret in the middle splices preedit cleanly (no overlap!)
  app.apply_command(
    @ui_protocol.Command::SetText(id=edit_txt, content="你好"),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=input_box, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::TextInput),
      value: Some("你好"),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetTextSelection(
      id=edit_txt,
      caret=1,
      sel_start=1,
      sel_end=1,
    ),
  )
  let _ = app.ime_preedit("hen")
  let ops_mid = app.build_display_list()
  let mut saw_spliced = false
  for op in ops_mid {
    if op is @engine_core.DisplayOp::DrawText(content~, ..) &&
      content == "你hen好" {
      saw_spliced = true
    }
  }
  assert_true(saw_spliced)
}
