///|
test "mcp_todo_window Tier 1 tools drive reactive UI tree and push Resource updates" {
  let mcp = @ui_mcp.Server::new(
    name="kaguya-todo",
    version="0.1.0",
    instance_id="acct:work",
    display_name="Kaguya Todo (work)",
  )
  mcp.enable_ui_tools(mode=@ui_mcp.UiToolMode::ReadOnly)
  let pushed : Array[String] = []
  mcp.set_notification_hook(fn(line) { pushed.push(line) })

  let state = create_app_state("work")
  let _watch = bind_mcp_tools(mcp, state)
  let app = @kaguya.HeadlessApp::new(width=560, height=520)
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    mcp_todo_view(mcp, state)
  })

  // Calling Tier 1 `add_todo` updates Signal, re-renders retained tree, and emits resource update!
  let r1 = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"add_todo\",\"arguments\":{\"title\":\"Write release notes\"}}}",
      app=Some(app),
    )
    .unwrap_or("")
  assert_true(r1.contains("Added todo #3"))
  assert_true(app.dump_tree().contains("Write release notes"))
  assert_true(pushed.length() >= 1)
  assert_true(pushed[0].contains("todo://list"))

  // Tier 2 ReadOnly `ui_snapshot` sees live buttons & inputs cleanly.
  let r2 = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"ui_snapshot\",\"arguments\":{\"interactive\":true}}}",
      app=Some(app),
    )
    .unwrap_or("")
  assert_true(r2.contains("key=todo-add"))
  assert_true(r2.contains("key=profile-work"))

  // `switch_profile` updates instance metadata live.
  let r3 = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"switch_profile\",\"arguments\":{\"profile\":\"personal\"}}}",
      app=Some(app),
    )
    .unwrap_or("")
  assert_true(r3.contains("acct:personal"))
  assert_eq(mcp.instance_id(), "acct:personal")
  assert_true(app.dump_tree().contains("Kaguya MCP Todo [personal]"))

  scope.dispose()
}
