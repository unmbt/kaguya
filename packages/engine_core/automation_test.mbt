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
