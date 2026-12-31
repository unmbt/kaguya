///|
test "A11yNode projects test_id, component metadata, generation, and hover/press/expand states" {
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let btn = @ui_protocol.NodeId::new(2U)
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
      width: Some(@ui_protocol.Size::Px(400.0)),
      height: Some(@ui_protocol.Size::Px(300.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=btn,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=1U,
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
    @ui_protocol.Command::SetTestId(id=btn, test_id="btn-submit"),
  )
  app.apply_command(
    @ui_protocol.Command::MarkComponentBoundary(
      id=btn,
      component_id="SubmitButton",
      instance_path="App/Form/SubmitButton#0",
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Submit"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=btn,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(10U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn, index=-1),
  )
  app.advance()

  let dispatcher = @engine_core.AutomationDispatcher::new(app)
  // Hover and press via raw input layer update projected inter_state booleans.
  let _ = dispatcher.input(
    @engine_core.AutomationInput::PointerMove(x=20.0, y=20.0),
  )
  let _ = dispatcher.input(
    @engine_core.AutomationInput::PointerDown(x=20.0, y=20.0, button=b'\x00'),
  )
  let tree = dispatcher.tree()
  match tree.find_by_test_id("btn-submit") {
    Some(n) => {
      assert_eq(n.test_id, "btn-submit")
      assert_eq(n.component_id, "SubmitButton")
      assert_eq(n.instance_path, "App/Form/SubmitButton#0")
      assert_eq(n.hovered, true)
      assert_eq(n.pressed, true)
      assert_eq(n.expanded, false)
    }
    None => assert_true(false)
  }
  let json = tree.to_accesskit_json()
  assert_true(json.contains("\"testId\":\"btn-submit\""))
  assert_true(json.contains("\"componentId\":\"SubmitButton\""))
  assert_true(json.contains("\"instancePath\":\"App/Form/SubmitButton#0\""))
  assert_true(json.contains("\"hovered\":true"))
  assert_true(json.contains("\"pressed\":true"))

  // Expand / Collapse semantic actions toggle expanded state bit.
  let res_exp = dispatcher.act(
    @engine_core.AutomationTarget::TestId("btn-submit"),
    @engine_core.AutomationAct::Expand,
  )
  assert_eq(res_exp.ok, true)
  assert_eq(
    dispatcher.tree().find_by_test_id("btn-submit").map(fn(n) { n.expanded }),
    Some(true),
  )
  let res_col = dispatcher.act(
    @engine_core.AutomationTarget::TestId("btn-submit"),
    @engine_core.AutomationAct::Collapse,
  )
  assert_eq(res_col.ok, true)
  assert_eq(
    dispatcher.tree().find_by_test_id("btn-submit").map(fn(n) { n.expanded }),
    Some(false),
  )
}

///|
test "AutomationSession compact snapshot, @eN stale rejection, semantic diff, and JSON round-trip" {
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let input_id = @ui_protocol.NodeId::new(2U)
  let btn_id = @ui_protocol.NodeId::new(3U)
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
      id=input_id,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=input_id, test_id="todo-input"),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=input_id, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::TextInput),
      label: Some("Add todo"),
      value: Some(""),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=input_id,
      kind=@ui_protocol.EventKind::TextInput,
      handler_id=@ui_protocol.HandlerId::new(1U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=btn_id,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=btn_id, test_id="todo-add"),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn_id, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Add"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=btn_id,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(2U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=input_id, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn_id, index=-1),
  )
  app.advance()

  let dispatcher = @engine_core.AutomationDispatcher::new(app)
  let sess = @engine_core.AutomationSession::new(instance_key="demo:1001")
  let snap1 = sess.snapshot(dispatcher.tree(), interactive_only=true)
  assert_true(
    snap1.contains("@e1 [textField] \"Add todo\" value=\"\" key=todo-input"),
  )
  assert_true(snap1.contains("@e2 [button] \"Add\" key=todo-add"))

  // Round-trip session persistence.
  let restored = match
    @engine_core.AutomationSession::from_json_string(sess.to_json_string()) {
    Some(s) => s
    None => {
      assert_true(false)
      @engine_core.AutomationSession::new()
    }
  }
  assert_eq(restored.instance_key(), "demo:1001")
  assert_eq(restored.ref_count(), 2)

  // InsertText via @e1 works while node is alive.
  let typed : Ref[String] = Ref("")
  app.set_event_dispatcher(fn(hid, evt) {
    if hid.value == 1U {
      match evt {
        @ui_protocol.EventFrame::Text(content~, ..) => {
          typed.val = typed.val + content
          app.apply_command(
            @ui_protocol.Command::SetSemantics(id=input_id, props={
              ..@ui_protocol.A11yProps::empty(),
              value: Some(typed.val),
            }),
          )
        }
        _ => ()
      }
    }
  })
  let ins = dispatcher.act(
    @engine_core.AutomationTarget::Ref("@e1"),
    @engine_core.AutomationAct::InsertText(text="Buy milk"),
    session=Some(restored),
  )
  assert_eq(ins.ok, true)
  app.advance()

  // Diff shows '/' for modified input and '=' for unchanged button.
  let diff1 = restored.diff_with_current(
    dispatcher.tree(),
    interactive_only=true,
  )
  assert_true(
    diff1.contains(
      "/ @e1 [textField] \"Add todo\" value=\"Buy milk\" key=todo-input",
    ),
  )
  assert_true(diff1.contains("= @e2 [button] \"Add\" key=todo-add"))

  // Removing @e2 immediately triggers STALE_REF rejection.
  app.apply_command(@ui_protocol.Command::RemoveNode(id=btn_id))
  app.advance()
  let stale = dispatcher.act(
    @engine_core.AutomationTarget::Ref("@e2"),
    @engine_core.AutomationAct::Press,
    session=Some(restored),
  )
  assert_eq(stale.ok, false)
  assert_eq(stale.code, "STALE_REF")

  // Diff shows '-' for removed button.
  let diff2 = restored.diff_with_current(
    dispatcher.tree(),
    interactive_only=true,
  )
  assert_true(diff2.contains("- @e2 [button] \"Add\" key=todo-add"))

  // Rebinding to a restarted instance invalidates all old refs.
  assert_eq(restored.bind_instance("demo:2002"), true)
  assert_eq(restored.ref_count(), 0)
  // Break RC closure cycle (app -> event_dispatcher -> app) for zero-leak LSan verification.
  app.set_event_dispatcher(fn(_, _) { () })
}

///|
test "Minimized offscreen capture fallback and deterministic script + strip PNG output" {
  let script =
    #|{
    #|  "steps": [
    #|    {"op": "snapshot", "interactive": true},
    #|    {"op": "act", "target": "@e1", "action": "press", "settle": true},
    #|    {"op": "assert", "test_id": "btn-go", "exists": true, "focused": true},
    #|    {"op": "tree"},
    #|    {"op": "snap", "name": "after.png"},
    #|    {"op": "strip", "name": "anim.png", "deltas_ms": [0, 16, 32], "gap": 4}
    #|  ]
    #|}
  let run_once = fn() raise {
    let app = @engine_core.HeadlessApp::new(width=200, height=120)
    let root = @ui_protocol.NodeId::new(1U)
    let btn = @ui_protocol.NodeId::new(2U)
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
        width: Some(@ui_protocol.Size::Px(200.0)),
        height: Some(@ui_protocol.Size::Px(120.0)),
        padding: Some(@ui_protocol.Edge::all(12.0)),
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
        width: Some(@ui_protocol.Size::Px(80.0)),
        height: Some(@ui_protocol.Size::Px(32.0)),
      }),
    )
    app.apply_command(
      @ui_protocol.Command::SetVisualStyle(id=btn, style={
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: Some(@ui_protocol.Color::hex(0x2563EBU)),
        radius: Some(6.0),
      }),
    )
    app.apply_command(@ui_protocol.Command::SetTestId(id=btn, test_id="btn-go"))
    app.apply_command(
      @ui_protocol.Command::SetSemantics(id=btn, props={
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::Button),
        label: Some("Go"),
        state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
      }),
    )
    app.apply_command(
      @ui_protocol.Command::BindEvent(
        id=btn,
        kind=@ui_protocol.EventKind::Click,
        handler_id=@ui_protocol.HandlerId::new(5U),
      ),
    )
    app.apply_command(
      @ui_protocol.Command::InsertChild(parent=root, child=btn, index=-1),
    )
    app.set_event_dispatcher(fn(_hid, _evt) { () })
    app.advance()
    let dispatcher = @engine_core.AutomationDispatcher::new(app)
    let report = dispatcher.run_script_json(script)
    // Also verify minimized offscreen fallback returns non-empty valid PNG.
    app.resize(0, 0)
    assert_eq(app.is_minimized(), true)
    let min_png = dispatcher.capture_png_bytes()
    assert_true(min_png.length() > 64)
    (report, min_png)
  }
  let (r1, p1) = run_once()
  let (r2, p2) = run_once()
  assert_eq(r1.ok, true)
  assert_eq(r2.ok, true)
  assert_eq(r1.assertions_passed, 1)
  assert_eq(r1.trees, r2.trees)
  assert_eq(r1.snapshots, r2.snapshots)
  assert_eq(r1.png_outputs.get("after.png"), r2.png_outputs.get("after.png"))
  assert_eq(r1.png_outputs.get("anim.png"), r2.png_outputs.get("anim.png"))
  assert_eq(p1, p2)
  // Verify strip width is 3*200 + 2*4 = 608 pixels.
  let strip_fb = @engine_core.stitch_horizontal_strip(
    [
      @engine_core.Framebuffer::new(200, 120),
      @engine_core.Framebuffer::new(200, 120),
      @engine_core.Framebuffer::new(200, 120),
    ],
    gap=4,
  )
  assert_eq(strip_fb.width(), 608)
  assert_eq(strip_fb.height(), 120)
}

///|
test "AutomationSession keeps monotonic @eN on widget shift, tombstones removed refs, indents hierarchy, and redacts secret fields" {
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let row1 = @ui_protocol.NodeId::new(2U)
  let btn_save = @ui_protocol.NodeId::new(3U)
  let btn_delete = @ui_protocol.NodeId::new(4U)
  let secret_field = @ui_protocol.NodeId::new(5U)

  for id in [root, row1, btn_save, btn_delete, secret_field] {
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
    @ui_protocol.Command::SetSemantics(id=row1, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::ListItem),
      label: Some("Row 1"),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn_save, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Save"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn_delete, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Delete"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=secret_field, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::TextInput),
      label: Some("API Key"),
      value: Some("sk-live-super-secret-999"),
      state_bits: Some(
        @ui_protocol.A11Y_STATE_FOCUSABLE | @ui_protocol.A11Y_STATE_SECRET,
      ),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=row1, child=btn_save, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=row1, child=btn_delete, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=row1, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=secret_field, index=-1),
  )
  app.advance()

  let dispatcher = @engine_core.AutomationDispatcher::new(app)
  let sess = @engine_core.AutomationSession::new(instance_key="sec:1")

  // 1. Secret field must NEVER leak plaintext in compact snapshot, AccessKit JSON, or tree dump.
  let tree1 = dispatcher.tree()
  let full_snap = sess.snapshot(tree1, interactive_only=false)
  assert_true(!full_snap.contains("sk-live-super-secret-999"))
  assert_true(full_snap.contains("value=\"[redacted]\""))
  assert_true(full_snap.contains("[secret]"))
  // 2-space tree indentation: btn_save and btn_delete are nested under row1 ("Row 1").
  assert_true(
    full_snap.contains(
      "@e1 [listItem] \"Row 1\"\n  @e2 [button] \"Save\"\n  @e3 [button] \"Delete\"",
    ),
  )
  let ak_json = tree1.to_accesskit_json()
  assert_true(!ak_json.contains("sk-live-super-secret-999"))
  assert_true(ak_json.contains("\"value\":\"[redacted]\""))
  assert_true(ak_json.contains("\"secret\":true"))
  assert_true(!tree1.dump().contains("sk-live-super-secret-999"))

  // 2. Insert a brand-new banner button ABOVE row1: existing @e2 ("Save") and @e3 ("Delete")
  // MUST keep their exact monotonic refs while the new banner receives @e5!
  let btn_banner = @ui_protocol.NodeId::new(6U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=btn_banner,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn_banner, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Dismiss Banner"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn_banner, index=0),
  )
  app.advance()

  let diff_after_insert = sess.diff_with_current(
    dispatcher.tree(),
    interactive_only=false,
  )
  assert_true(diff_after_insert.contains("+ @e5 [button] \"Dismiss Banner\""))
  assert_true(diff_after_insert.contains("=   @e2 [button] \"Save\""))
  assert_true(diff_after_insert.contains("=   @e3 [button] \"Delete\""))

  // 3. Remove @e3 ("Delete") and insert a replacement button: @e3 enters tombstones (NEVER recycled!),
  // new button receives @e6, and acting on @e3 is 100% rejected with STALE_REF.
  app.apply_command(@ui_protocol.Command::RemoveNode(id=btn_delete))
  let btn_other = @ui_protocol.NodeId::new(7U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=btn_other,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn_other, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Archive"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=row1, child=btn_other, index=-1),
  )
  app.advance()

  let diff_after_replace = sess.diff_with_current(
    dispatcher.tree(),
    interactive_only=false,
  )
  assert_true(diff_after_replace.contains("-   @e3 [button] \"Delete\""))
  assert_true(diff_after_replace.contains("+   @e6 [button] \"Archive\""))

  // Clicking tombstoned @e3 MUST fail with STALE_REF even after session JSON round-trip!
  let persisted = @engine_core.AutomationSession::from_json_string(
    sess.to_json_string(),
  ).unwrap()
  let stale_act = dispatcher.act(
    @engine_core.AutomationTarget::Ref("@e3"),
    @engine_core.AutomationAct::Press,
    session=Some(persisted),
  )
  assert_eq(stale_act.ok, false)
  assert_eq(stale_act.code, "STALE_REF")
}

///|
test "Layout auditor detects text clipping, zero-size collapse, overlay occlusion, and low WCAG contrast" {
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let narrow_box = @ui_protocol.NodeId::new(2U)
  let clipped_text = @ui_protocol.NodeId::new(3U)
  let collapsed_box = @ui_protocol.NodeId::new(4U)
  let low_contrast_text = @ui_protocol.NodeId::new(5U)
  let covered_btn = @ui_protocol.NodeId::new(6U)
  let blocker_overlay = @ui_protocol.NodeId::new(7U)

  for id in [root, narrow_box, collapsed_box, covered_btn, blocker_overlay] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  for id in [clipped_text, low_contrast_text] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Text,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(400.0)),
      height: Some(@ui_protocol.Size::Px(300.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=root, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0xFFFFFFU)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::MarkComponentBoundary(
      id=root,
      component_id="AuditPage",
      instance_path="App/AuditPage#0",
    ),
  )

  // 1. Narrow fixed-width box causing TextClipped
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=narrow_box, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(30.0)),
      height: Some(@ui_protocol.Size::Px(24.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetText(
      id=clipped_text,
      content="This text is far too wide for a 30px container",
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetTextStyle(id=clipped_text, style={
      font_size: 14.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: @ui_protocol.Color::hex(0x0F172AU),
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=narrow_box,
      child=clipped_text,
      index=-1,
    ),
  )

  // 2. ZeroSizeCollapse container with test_id
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=collapsed_box, test_id="collapsed-panel"),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=collapsed_box, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(100.0)),
      height: Some(@ui_protocol.Size::Px(0.0)),
    }),
  )

  // 3. LowContrast light gray text on white background
  app.apply_command(
    @ui_protocol.Command::SetText(
      id=low_contrast_text,
      content="Barely readable text",
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetTextStyle(id=low_contrast_text, style={
      font_size: 14.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: @ui_protocol.Color::hex(0xE2E8F0U),
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }),
  )

  // 4. Interactive button occluded by higher-z absolute overlay
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=covered_btn, test_id="occluded-btn"),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=covered_btn, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Absolute),
      left: Some(20.0),
      top: Some(120.0),
      width: Some(@ui_protocol.Size::Px(120.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=covered_btn, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Hidden Action"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=blocker_overlay, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Absolute),
      left: Some(10.0),
      top: Some(110.0),
      width: Some(@ui_protocol.Size::Px(160.0)),
      height: Some(@ui_protocol.Size::Px(60.0)),
      z_index: Some(100),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=blocker_overlay, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x1E293BU)),
    }),
  )

  for
    c in [
      narrow_box, collapsed_box, low_contrast_text, covered_btn, blocker_overlay,
    ] {
    app.apply_command(
      @ui_protocol.Command::InsertChild(parent=root, child=c, index=-1),
    )
  }
  app.advance()

  let issues = app.audit_layout()
  let mut saw_clipped = false
  let mut saw_zero = false
  let mut saw_occluded = false
  let mut saw_contrast = false
  for iss in issues {
    assert_eq(iss.component_id, "AuditPage")
    assert_eq(iss.instance_path, "App/AuditPage#0")
    match iss.kind {
      @engine_core.LayoutAuditIssueKind::TextClipped => saw_clipped = true
      @engine_core.LayoutAuditIssueKind::ZeroSizeCollapse => saw_zero = true
      @engine_core.LayoutAuditIssueKind::OverlayOcclusion => saw_occluded = true
      @engine_core.LayoutAuditIssueKind::LowContrast => saw_contrast = true
      @engine_core.LayoutAuditIssueKind::ContainerOverflow => ()
    }
  }
  assert_eq(saw_clipped, true)
  assert_eq(saw_zero, true)
  assert_eq(saw_occluded, true)
  assert_eq(saw_contrast, true)
}

///|
test "Destructive two-phase confirmation, Post-Settle Live Region receipt, export_wbtest, and HeadlessDesktopMocks" {
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let del_btn = @ui_protocol.NodeId::new(2U)
  let live_status = @ui_protocol.NodeId::new(3U)
  for id in [root, del_btn, live_status] {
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
      width: Some(@ui_protocol.Size::Px(400.0)),
      height: Some(@ui_protocol.Size::Px(300.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=del_btn, test_id="btn-wipe"),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=del_btn, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Wipe Database"),
      state_bits: Some(
        @ui_protocol.A11Y_STATE_FOCUSABLE | @ui_protocol.A11Y_STATE_DESTRUCTIVE,
      ),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=del_btn,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(99U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=live_status, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Alert),
      label: Some("Ready"),
      state_bits: Some(@ui_protocol.A11Y_STATE_LIVE_ASSERTIVE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=del_btn, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=live_status, index=-1),
  )
  let wiped : Ref[Int32] = Ref(0)
  app.set_event_dispatcher(fn(hid, _) {
    if hid.value == 99U {
      wiped.val = wiped.val + 1
      app.apply_command(
        @ui_protocol.Command::SetSemantics(id=live_status, props={
          ..@ui_protocol.A11yProps::empty(),
          label: Some("Database wiped"),
        }),
      )
    }
  })
  app.advance()

  let dispatcher = @engine_core.AutomationDispatcher::new(app)
  let sess = @engine_core.AutomationSession::new()
  let snap = sess.snapshot(dispatcher.tree())
  assert_true(snap.contains("[destructive]"))

  // Phase 1: pressing destructive button without token MUST be blocked and highlight target!
  let r1 = dispatcher.act(
    @engine_core.AutomationTarget::Ref("@e1"),
    @engine_core.AutomationAct::Press,
    session=Some(sess),
  )
  assert_eq(r1.ok, false)
  assert_eq(r1.code, "CONFIRM_REQUIRED")
  assert_eq(wiped.val, 0)
  assert_eq(app.confirmation_highlight_node(), Some(del_btn))
  let tok = r1.confirm_token.unwrap()
  assert_true(sess.approve_confirmation(tok))

  // Phase 2: re-invoking with valid one-time token executes and returns Post-Settle receipt with Live Region + pending_tasks!
  app.begin_async_task()
  let (r2, receipt_opt) = dispatcher.act_and_settle(
    @engine_core.AutomationTarget::Ref("@e1"),
    @engine_core.AutomationAct::Press,
    session=sess,
    confirm_token=Some(tok),
  )
  assert_eq(r2.ok, true)
  assert_eq(wiped.val, 1)
  assert_eq(app.confirmation_highlight_node(), None)
  let receipt = receipt_opt.unwrap()
  assert_eq(receipt.pending_tasks, 1)
  assert_eq(receipt.live_announcements.length(), 1)
  assert_eq(receipt.live_announcements[0], ("Database wiped", true))
  app.end_async_task()
  assert_eq(app.pending_tasks(), 0)

  // Phase 3: replaying consumed one-time token MUST be blocked again!
  let r3 = dispatcher.act(
    @engine_core.AutomationTarget::Ref("@e1"),
    @engine_core.AutomationAct::Press,
    session=Some(sess),
    confirm_token=Some(tok),
  )
  assert_eq(r3.ok, false)
  assert_eq(r3.code, "CONFIRM_REQUIRED")
  assert_eq(wiped.val, 1)

  // Export recorded session as compilable wbtest source
  let wbtest = sess.export_wbtest(dispatcher.tree(), test_name="wipe_flow")
  assert_true(wbtest.contains("test \"wipe_flow\""))
  assert_true(wbtest.contains("dispatcher.act"))
  assert_true(wbtest.contains("find_by_test_id(\"btn-wipe\")"))

  // HeadlessDesktopMocks verification
  let mocks = app.desktop_mocks()
  mocks.install_clipboard_bridge()
  mocks.set_clipboard("copied-secret")
  assert_eq(@ui_protocol.clipboard_get_text(), "copied-secret")
  mocks.queue_open_file_result(["/tmp/a.mbt", "/tmp/b.mbt"])
  assert_eq(mocks.open_file_dialog(), ["/tmp/a.mbt", "/tmp/b.mbt"])
  mocks.queue_save_file_result(Some("/tmp/out.png"))
  assert_eq(mocks.save_file_dialog(), Some("/tmp/out.png"))
  mocks.send_notification("Build Done", "0 warnings", tag="build")
  assert_eq(mocks.notifications().length(), 1)
  mocks.open_external_url("https://docs.moonbitlang.com")
  assert_eq(mocks.opened_urls(), ["https://docs.moonbitlang.com"])
  mocks.register_window("prefs", "Preferences", focused=true)
  assert_eq(mocks.focused_window_id(), "prefs")
  assert_true(mocks.focus_window("main"))
  assert_eq(mocks.focused_window_id(), "main")
  @ui_protocol.clear_clipboard_backend()
  app.set_event_dispatcher(fn(_, _) { () })
}

///|
test "phase12: scoped snapshot, max_depth, fix_hint, and visual diff bbox" {
  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let root = @ui_protocol.NodeId::new(1U)
  let sidebar = @ui_protocol.NodeId::new(2U)
  let main_panel = @ui_protocol.NodeId::new(3U)
  let side_btn = @ui_protocol.NodeId::new(4U)
  let main_btn = @ui_protocol.NodeId::new(5U)
  for id in [root, sidebar, main_panel, side_btn, main_btn] {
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
      width: Some(@ui_protocol.Size::Px(400.0)),
      height: Some(@ui_protocol.Size::Px(300.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=sidebar, test_id="sidebar-panel"),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=main_panel, test_id="main-panel"),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=side_btn, test_id="side-btn"),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=side_btn, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Settings"),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=main_btn, test_id="main-btn"),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=main_btn, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Save"),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=sidebar, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=main_panel, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=sidebar, child=side_btn, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(
      parent=main_panel,
      child=main_btn,
      index=-1,
    ),
  )
  app.advance()

  let dispatcher = @engine_core.AutomationDispatcher::new(app)
  let sess = @engine_core.AutomationSession::new()
  let full_snap = sess.snapshot(dispatcher.tree(), interactive_only=false)
  assert_true(full_snap.contains("key=side-btn"))
  assert_true(full_snap.contains("key=main-btn"))

  // Scoped snapshot by key=sidebar-panel must include side-btn and exclude main-btn!
  let scoped = sess.snapshot(
    dispatcher.tree(),
    interactive_only=false,
    scope=Some("key=sidebar-panel"),
  )
  assert_true(scoped.contains("key=side-btn"))
  assert_eq(scoped.contains("key=main-btn"), false)

  // max_depth=0 caps output to top level of scoped root
  let shallow = sess.snapshot(
    dispatcher.tree(),
    interactive_only=false,
    scope=Some("key=sidebar-panel"),
    max_depth=Some(0),
  )
  assert_true(shallow.contains("key=sidebar-panel"))
  assert_eq(shallow.contains("key=side-btn"), false)

  // Action error fix_hint
  let missing = dispatcher.act(
    @engine_core.AutomationTarget::TestId("does-not-exist"),
    @engine_core.AutomationAct::Press,
    session=Some(sess),
  )
  assert_eq(missing.ok, false)
  assert_true(missing.fix_hint().contains("snapshot"))

  // Visual diff bbox & ratio
  let fb_a = @engine_core.rasterize_display_list(
    40,
    30,
    [],
    bg=@ui_protocol.Color::rgb(255, 255, 255),
  )
  let fb_b = @engine_core.rasterize_display_list(
    40,
    30,
    [
      @engine_core.DisplayOp::FillRoundedRect(
        rect={ x: 10.0, y: 8.0, width: 12.0, height: 6.0, },
        radius=0.0,
        color=@ui_protocol.Color::rgb(37, 99, 235),
        opacity=1.0,
      ),
    ],
    bg=@ui_protocol.Color::rgb(255, 255, 255),
  )
  let vdiff = @engine_core.diff_framebuffer_visual(fb_a, fb_b, tolerance=2)
  assert_eq(vdiff.different_pixels, 72)
  assert_true(vdiff.change_ratio > 0.05 && vdiff.change_ratio < 0.07)
  let bbox = vdiff.changed_bbox.unwrap()
  assert_eq(bbox.x, (10.0 : Float))
  assert_eq(bbox.y, (8.0 : Float))
  assert_eq(bbox.width, (12.0 : Float))
  assert_eq(bbox.height, (6.0 : Float))
}
