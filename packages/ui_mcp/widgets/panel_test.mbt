///|
test "agent_settings_panel mounts cleanly, switches access levels, exports client configs, and triggers undo" {
  let srv = @ui_mcp.Server::new(name="notes_app", version="1.0.0")
  let title = @ui_reactive.use_signal("Initial Title")
  srv.undoable_tool(
    "rename_note",
    description="Rename active note",
    schema=@ui_mcp.obj([("title", @ui_mcp.str(required=true))]),
    fn(args) { "Rename to " + args.opt_string("title").unwrap_or("") },
    fn(args) raise @ui_mcp.ToolError {
      let prev = title.peek()
      let next = args.require_string("title")
      title.set(next)
      (@ui_mcp.text("renamed"), fn() { title.set(prev) })
    },
  )

  let app = @engine_core.HeadlessApp::new(width=960, height=760)
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clear_batch_sink()
  @ui_protocol.set_direct_sink(fn(cmd) { app.apply_command(cmd) })
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @widgets.agent_settings_panel(srv, binary_path="/usr/local/bin/notes_app")
  })
  app.advance()

  // Trigger an undoable AI mutation via JSON-RPC
  let resp = srv.handle_jsonrpc_line(
    "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"actor_session_id\":\"agent-alpha\",\"name\":\"rename_note\",\"arguments\":{\"title\":\"AI Draft\"}}}",
    app=Some(app),
  )
  assert_true(resp.unwrap_or("").contains("renamed"))
  assert_eq(title.peek(), "AI Draft")
  assert_eq(srv.journal().active_count(), 1)
  app.advance()

  let dispatcher = @engine_core.AutomationDispatcher::new(app)
  let sess = @engine_core.AutomationSession::new()
  let snap = sess.snapshot(dispatcher.tree(), interactive_only=false)
  assert_true(snap.contains("key=agent-mode-paused"))
  assert_true(snap.contains("key=agent-undo-1"))
  assert_true(snap.contains("key=agent-config-snippet"))

  // Click Undo button in panel -> rolls back signal!
  let r_undo = dispatcher.act(
    @engine_core.AutomationTarget::TestId("agent-undo-1"),
    @engine_core.AutomationAct::Press,
    session=Some(sess),
  )
  assert_eq(r_undo.ok, true)
  app.advance()
  assert_eq(title.peek(), "Initial Title")
  assert_eq(srv.journal().active_count(), 0)

  // Click Pause button in panel -> blocks subsequent tool calls
  let r_pause = dispatcher.act(
    @engine_core.AutomationTarget::TestId("agent-mode-paused"),
    @engine_core.AutomationAct::Press,
    session=Some(sess),
  )
  assert_eq(r_pause.ok, true)
  app.advance()
  assert_eq(srv.access_level(), @ui_mcp.McpAccessLevel::Paused)
  let blocked = srv
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/list\"}",
    )
    .unwrap_or("")
  assert_true(blocked.contains("PAUSED"))

  // Export VS Code config
  let vsc = srv.export_client_config(
    @ui_mcp.McpClientKind::VsCode,
    "/usr/local/bin/notes_app",
  )
  assert_true(vsc.contains("\"servers\""))
  assert_true(vsc.contains("\"mcp\""))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
