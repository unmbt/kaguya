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

  // Phase 9: Scoped `use_mcp_tool` mounts `clear_all_todos` ONLY while Danger Zone is open,
  // enforces two-phase confirmation (`CONFIRM_REQUIRED`), and auto-unregisters on close!
  assert_eq(mcp.has_tool("clear_all_todos"), false)
  state.danger_zone_open.set(true)
  app.advance()
  assert_eq(mcp.has_tool("clear_all_todos"), true)
  assert_true(
    pushed.any(fn(n) { n.contains("notifications/tools/list_changed") }),
  )

  // Calling destructive `clear_all_todos` without confirm_token is blocked!
  let blocked = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"tools/call\",\"params\":{\"name\":\"clear_all_todos\",\"arguments\":{}}}",
      app=Some(app),
    )
    .unwrap_or("")
  assert_true(blocked.contains("CONFIRM_REQUIRED"))
  assert_true(state.items.peek().length() > 0)

  // Confirming with one-time confirm_token clears todos cleanly!
  let confirmed = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"tools/call\",\"params\":{\"name\":\"clear_all_todos\",\"arguments\":{\"confirm_token\":\"kgy-mcp-confirm-clear_all_todos-1\"}}}",
      app=Some(app),
    )
    .unwrap_or("")
  assert_true(confirmed.contains("Cleared"))
  assert_eq(state.items.peek().length(), 0)

  // Closing Danger Zone auto-unregisters `clear_all_todos` via ReactiveScope `on_cleanup`!
  state.danger_zone_open.set(false)
  app.advance()
  assert_eq(mcp.has_tool("clear_all_todos"), false)

  scope.dispose()
}
