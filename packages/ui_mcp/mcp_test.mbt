///|
test "ui_mcp Server enforces Tier 2 default Off, executes Signal-bound Tier 1 tools, and pushes Effect notifications" {
  let mcp = @ui_mcp.Server::new(name="kaguya-todo", version="0.1.0")
  // Default policy MUST keep Tier 2 UI tools completely hidden.
  assert_eq(mcp.ui_tool_mode(), @ui_mcp.UiToolMode::Off)

  let notifications : Array[String] = []
  mcp.set_notification_hook(fn(line) { notifications.push(line) })

  let items : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
    "Initial task",
  ])
  let _eff = mcp.watch_resource("todo://list", fn() { ignore(items.get()) })

  mcp.tool(
    "add_todo",
    description="Add a todo item",
    schema=@ui_mcp.obj([("title", @ui_mcp.str(required=true))]),
    args => {
      let title = args.require_string("title")
      items.update(fn(list) {
        let next = list.copy()
        next.push(title)
        next
      })
      @ui_mcp.text("Added: \{title}")
    },
  )
  mcp.resource("todo://list", description="Current todo items", fn() {
    Json::array(items.peek().map(fn(s) { Json::string(s) })).stringify()
  })

  // tools/list exposes ONLY add_todo; zero ui_* tools when Off!
  let list_off = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}",
    )
    .unwrap_or("")
  assert_true(list_off.contains("\"name\":\"add_todo\""))
  assert_eq(list_off.contains("\"ui_snapshot\""), false)
  assert_eq(list_off.contains("\"ui_act\""), false)

  // Calling disabled ui_snapshot is rejected cleanly.
  let denied = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"ui_snapshot\",\"arguments\":{}}}",
    )
    .unwrap_or("")
  assert_true(denied.contains("\"error\""))

  // Calling Tier 1 add_todo mutates Signal and triggers Effect resource update notification!
  assert_eq(notifications.length(), 0)
  let add_resp = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"add_todo\",\"arguments\":{\"title\":\"Ship ui_mcp\"}}}",
    )
    .unwrap_or("")
  assert_true(add_resp.contains("Added: Ship ui_mcp"))
  assert_eq(notifications.length(), 1)
  assert_true(notifications[0].contains("notifications/resources/updated"))
  assert_true(notifications[0].contains("todo://list"))

  // resources/read returns updated Signal contents.
  let read_resp = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"resources/read\",\"params\":{\"uri\":\"todo://list\"}}",
    )
    .unwrap_or("")
  assert_true(read_resp.contains("Ship ui_mcp"))

  // ReadOnly mode exposes ui_snapshot/ui_screenshot but NOT ui_act.
  mcp.enable_ui_tools(mode=@ui_mcp.UiToolMode::ReadOnly)
  let list_ro = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"tools/list\"}",
    )
    .unwrap_or("")
  assert_true(list_ro.contains("\"ui_snapshot\""))
  assert_true(list_ro.contains("\"ui_screenshot\""))
  assert_eq(list_ro.contains("\"ui_act\""), false)

  // Full mode exposes ui_act / ui_input / ui_idle and drives HeadlessApp via AutomationDispatcher.
  mcp.enable_ui_tools(mode=@ui_mcp.UiToolMode::Full)
  let app = @engine_core.HeadlessApp::new(width=320, height=200)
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
    @ui_protocol.Command::CreateNode(
      id=btn,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(@ui_protocol.Command::SetTestId(id=btn, test_id="mcp-btn"))
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Confirm"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=btn,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(9U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn, index=-1),
  )
  app.advance()
  let snap_resp = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":6,\"method\":\"tools/call\",\"params\":{\"name\":\"ui_snapshot\",\"arguments\":{\"interactive\":true}}}",
      app=Some(app),
    )
    .unwrap_or("")
  assert_true(snap_resp.contains("@e1 [button]"))
  assert_true(snap_resp.contains("key=mcp-btn"))
}

///|
test "Scoped use_mcp_tool / use_mcp_resource auto-unregister on ReactiveScope cleanup and emit list_changed" {
  let mcp = @ui_mcp.Server::new(name="kaguya-scoped", version="0.1.0")
  let events : Array[String] = []
  mcp.set_notification_hook(fn(line) { events.push(line) })

  // Mount a simulated modal/route inside a child ReactiveScope
  let ((name1, name2), modal_scope) = @ui_reactive.with_scope(fn() {
    @ui_mcp.provide_mcp_server(mcp, fn() {
      let n1 = @ui_mcp.use_mcp_tool(
        "confirm_checkout",
        description="Complete checkout inside modal",
        fn(_args) { @ui_mcp.text("checked out") },
      )
      // Second mount with colliding name is auto-disambiguated!
      let n2 = @ui_mcp.use_mcp_tool(
        "confirm_checkout",
        description="Duplicate window checkout",
        fn(_args) { @ui_mcp.text("checked out 2") },
      )
      let _ = @ui_mcp.use_mcp_resource("modal://cart", fn() { "{\"items\":2}" })
      (n1, n2)
    })
  })
  assert_eq(name1, "confirm_checkout")
  assert_eq(name2, "confirm_checkout_2")

  // Tools and resource are visible while modal is mounted, and list_changed fired!
  assert_true(mcp.has_tool("confirm_checkout"))
  assert_true(mcp.has_tool("confirm_checkout_2"))
  assert_true(
    events.any(fn(e) { e.contains("notifications/tools/list_changed") }),
  )
  assert_true(
    events.any(fn(e) { e.contains("notifications/resources/list_changed") }),
  )

  let list_open = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}",
    )
    .unwrap_or("")
  assert_true(list_open.contains("\"confirm_checkout\""))
  assert_true(list_open.contains("\"confirm_checkout_2\""))

  // Closing the modal disposes its ReactiveScope -> 100% auto-unregistered!
  events.clear()
  modal_scope.dispose()
  assert_eq(mcp.has_tool("confirm_checkout"), false)
  assert_eq(mcp.has_tool("confirm_checkout_2"), false)
  assert_true(
    events.any(fn(e) { e.contains("notifications/tools/list_changed") }),
  )
  assert_true(
    events.any(fn(e) { e.contains("notifications/resources/list_changed") }),
  )

  let list_closed = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/list\"}",
    )
    .unwrap_or("")
  assert_eq(list_closed.contains("\"confirm_checkout\""), false)
}

///|
test "Tier 1 destructive business tool enforces two-phase confirmation and one-time confirm_token" {
  let mcp = @ui_mcp.Server::new(name="kaguya-guard", version="0.1.0")
  let deleted : Ref[Int32] = Ref(0)
  mcp.tool(
    "delete_workspace",
    description="Permanently delete workspace",
    destructive=true,
    impact="Deletes all workspace files permanently",
    fn(_args) {
      deleted.val = deleted.val + 1
      @ui_mcp.text("deleted")
    },
  )

  // Calling without confirm_token MUST be blocked and return CONFIRM_REQUIRED + token!
  let resp1 = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"delete_workspace\",\"arguments\":{}}}",
    )
    .unwrap_or("")
  assert_eq(deleted.val, 0)
  assert_true(resp1.contains("CONFIRM_REQUIRED"))
  assert_true(resp1.contains("kgy-mcp-confirm-delete_workspace-1"))

  // Re-invoking with valid one-time confirm_token executes cleanly!
  assert_true(mcp.approve_confirmation("kgy-mcp-confirm-delete_workspace-1"))
  let resp2 = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"delete_workspace\",\"arguments\":{\"confirm_token\":\"kgy-mcp-confirm-delete_workspace-1\"}}}",
    )
    .unwrap_or("")
  assert_eq(deleted.val, 1)
  assert_true(resp2.contains("deleted"))

  // Replaying consumed token MUST be blocked again!
  let resp3 = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"delete_workspace\",\"arguments\":{\"confirm_token\":\"kgy-mcp-confirm-delete_workspace-1\"}}}",
    )
    .unwrap_or("")
  assert_eq(deleted.val, 1)
  assert_true(resp3.contains("CONFIRM_REQUIRED"))
}

///|
test "phase12: MCP prompts/list & prompts/get, use_mcp_prompt lifecycle, and Source-Filtered Undo batch journal" {
  let mcp = @ui_mcp.Server::new(name="kaguya-tasks", version="1.0.0")
  let notifications : Array[String] = []
  mcp.set_notification_hook(fn(line) { notifications.push(line) })

  // 1. Scoped prompt mount -> prompts/list & prompts/get -> auto-unregister on dispose
  let (_, prompt_scope) = @ui_reactive.with_scope(fn() {
    @ui_mcp.provide_mcp_server(mcp, fn() {
      let _ = @ui_mcp.use_mcp_prompt(
        "triage_inbox",
        description="Organize inbox items for the week",
        arguments=[
          @ui_mcp.PromptArg::new(
            "focus",
            description="Priority focus area",
            required=true,
          ),
        ],
        fn(args) {
          let focus = args.get("focus").unwrap_or("general")
          [
            @ui_mcp.PromptMessage::user(
              "Review inbox tasks focusing on \{focus} and group by priority.",
            ),
          ]
        },
      )
    })
  })
  assert_true(
    notifications.any(fn(n) { n.contains("notifications/prompts/list_changed") }),
  )
  let init_resp = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\"}",
    )
    .unwrap_or("")
  assert_true(init_resp.contains("\"prompts\""))
  let plist = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"prompts/list\"}",
    )
    .unwrap_or("")
  assert_true(plist.contains("triage_inbox"))
  let pget = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"prompts/get\",\"params\":{\"name\":\"triage_inbox\",\"arguments\":{\"focus\":\"release\"}}}",
    )
    .unwrap_or("")
  assert_true(pget.contains("focusing on release"))
  let pmissing = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"prompts/get\",\"params\":{\"name\":\"triage_inbox\",\"arguments\":{}}}",
    )
    .unwrap_or("")
  assert_true(pmissing.contains("missing required argument"))
  prompt_scope.dispose()
  let plist_after = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"prompts/list\"}",
    )
    .unwrap_or("")
  assert_eq(plist_after.contains("triage_inbox"), false)

  // 2. Three-tier trust model: use_mcp_undoable_tool + session-isolated batch + Source-Filtered Undo
  let items : Array[String] = []
  let (_, tool_scope) = @ui_reactive.with_scope(fn() {
    @ui_mcp.provide_mcp_server(mcp, fn() {
      let _ = @ui_mcp.use_mcp_undoable_tool(
        "add_task",
        description="Add a task item",
        schema=@ui_mcp.obj([("title", @ui_mcp.str(required=true))]),
        fn(args) { "Add '" + args.opt_string("title").unwrap_or("") + "'" },
        fn(args) raise @ui_mcp.ToolError {
          let t = args.require_string("title")
          items.push(t)
          let idx = items.length() - 1
          (
            @ui_mcp.text("added:\{t}"),
            fn() {
              if idx >= 0 && idx < items.length() {
                let _ = items.remove(idx)
              }
            },
          )
        },
      )
    })
  })

  // Agent A opens a batch and adds 2 tasks
  let _ = mcp.handle_jsonrpc_line(
    "{\"jsonrpc\":\"2.0\",\"id\":10,\"method\":\"tools/call\",\"params\":{\"name\":\"mcp_begin_batch\",\"arguments\":{\"actor_session_id\":\"agent-a\",\"label\":\"cleanup\"}}}",
  )
  let _ = mcp.handle_jsonrpc_line(
    "{\"jsonrpc\":\"2.0\",\"id\":11,\"method\":\"tools/call\",\"params\":{\"actor_session_id\":\"agent-a\",\"name\":\"add_task\",\"arguments\":{\"title\":\"A1\"}}}",
  )
  let _ = mcp.handle_jsonrpc_line(
    "{\"jsonrpc\":\"2.0\",\"id\":12,\"method\":\"tools/call\",\"params\":{\"actor_session_id\":\"agent-a\",\"name\":\"add_task\",\"arguments\":{\"title\":\"A2\"}}}",
  )
  let preview = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":13,\"method\":\"tools/call\",\"params\":{\"name\":\"mcp_preview_batch\",\"arguments\":{\"actor_session_id\":\"agent-a\"}}}",
    )
    .unwrap_or("")
  assert_true(preview.contains("A1"))
  assert_true(preview.contains("A2"))
  let _ = mcp.handle_jsonrpc_line(
    "{\"jsonrpc\":\"2.0\",\"id\":14,\"method\":\"tools/call\",\"params\":{\"name\":\"mcp_commit_batch\",\"arguments\":{\"actor_session_id\":\"agent-a\"}}}",
  )

  // Agent B adds an independent task B1
  let _ = mcp.handle_jsonrpc_line(
    "{\"jsonrpc\":\"2.0\",\"id\":15,\"method\":\"tools/call\",\"params\":{\"actor_session_id\":\"agent-b\",\"name\":\"add_task\",\"arguments\":{\"title\":\"B1\"}}}",
  )
  assert_eq(items, ["A1", "A2", "B1"])

  // Source-Filtered Undo for agent-a rolls back ONLY A2 & A1 while preserving B1!
  let undo_a = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":16,\"method\":\"tools/call\",\"params\":{\"name\":\"mcp_undo_last\",\"arguments\":{\"actor_session_id\":\"agent-a\"}}}",
    )
    .unwrap_or("")
  assert_true(undo_a.contains("undone_count"))
  assert_eq(items, ["B1"])

  // ReadOnly governance mode blocks mutating tools while allowing preview/read
  mcp.set_access_level(@ui_mcp.McpAccessLevel::ReadOnly)
  let blocked_ro = mcp
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":17,\"method\":\"tools/call\",\"params\":{\"name\":\"add_task\",\"arguments\":{\"title\":\"Nope\"}}}",
    )
    .unwrap_or("")
  assert_true(blocked_ro.contains("READ_ONLY"))
  assert_eq(items, ["B1"])

  tool_scope.dispose()
}
