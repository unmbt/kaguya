///|
test "ui_dynamic parses whitelisted schema, dispatches allow-listed actions, and rejects unsafe nodes/actions" {
  let registry = @ui_dynamic.DynamicActionRegistry::new()
  let clicked_id : Ref[String] = Ref("")
  registry.register("open_ticket", fn(payload) {
    match payload.get("ticket_id") {
      Some(Json::String(s)) => clicked_id.val = s
      _ => ()
    }
  })

  // 1. Disallowed node type (`script`) MUST be rejected
  let unsafe_res = @ui_dynamic.parse_dynamic_ui(
    "{\"type\":\"script\",\"text\":\"alert(1)\"}",
    registry~,
  )
  assert_true(unsafe_res is Err(_))
  match unsafe_res {
    Err(issues) => assert_eq(issues[0].code, "DISALLOWED_NODE_TYPE")
    Ok(_) => fail("expected disallowed type error")
  }

  // 2. Unregistered action_id MUST be rejected in strict mode
  let bad_act = @ui_dynamic.parse_dynamic_ui(
    "{\"type\":\"button\",\"label\":\"Hack\",\"action\":\"exec_shell\"}",
    registry~,
  )
  match bad_act {
    Err(issues) => assert_eq(issues[0].code, "UNKNOWN_ACTION_ID")
    Ok(_) => fail("expected unknown action error")
  }

  // 3. Valid GenUI schema mounts cleanly on NodeArena with 0 layout audit issues and fires allow-listed action
  let valid_json =
    #|{
    #|  "type": "card",
    #|  "title": "AI Triage Summary",
    #|  "subtitle": "Generated natively without WebView",
    #|  "test_id": "genui-card",
    #|  "children": [
    #|    { "type": "badge", "label": "High Priority", "tone": "accent", "test_id": "genui-badge" },
    #|    { "type": "progress", "value": 0.75, "test_id": "genui-progress" },
    #|    { "type": "button", "label": "Open Ticket #42", "action": "open_ticket", "payload": { "ticket_id": "T-42" }, "test_id": "genui-btn" }
    #|  ]
    #|}
  let spec = match @ui_dynamic.parse_dynamic_ui(valid_json, registry~) {
    Ok(s) => s
    Err(e) => fail("unexpected parse failure: \{e[0].message}")
  }

  let app = @engine_core.HeadlessApp::new(width=640, height=400)
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clear_batch_sink()
  @ui_protocol.set_direct_sink(fn(cmd) { app.apply_command(cmd) })
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h_fill(),
        @ui_dsl.pad(16.0),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
      ]),
      children=[@ui_dynamic.render_dynamic_ui(spec, registry)],
    )
  })
  app.advance()

  let dispatcher = @engine_core.AutomationDispatcher::new(app)
  let sess = @engine_core.AutomationSession::new()
  let snap = sess.snapshot(dispatcher.tree(), interactive_only=false)
  assert_true(snap.contains("key=genui-card"))
  assert_true(snap.contains("key=genui-btn"))

  let res = dispatcher.act(
    @engine_core.AutomationTarget::TestId("genui-btn"),
    @engine_core.AutomationAct::Press,
    session=Some(sess),
  )
  assert_eq(res.ok, true)
  assert_eq(clicked_id.val, "T-42")
  assert_eq(app.audit_layout().length(), 0)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
