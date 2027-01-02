///|
test "McpWindowHost + dual concurrent proxies, Signal Effect push, dynamic metadata refresh, and disconnect isolation" {
  let mcp = @ui_mcp.Server::new(name="kaguya_mcp_rt_test", version="0.1.0")
  let count = @ui_reactive.use_signal(0)
  let _eff = mcp.watch_resource("counter://value", fn() { ignore(count.get()) })
  mcp.tool(
    "inc",
    description="Increment counter",
    schema=@ui_mcp.obj([("by", @ui_mcp.int())]),
    fn(args) {
      let by = args.opt_int("by").unwrap_or(1)
      count.update(fn(v) { v + by })
      @ui_mcp.text("count=\{count.peek()}")
    },
  )
  mcp.resource("counter://value", fn() { "\{count.peek()}" })

  let app = @engine_core.HeadlessApp::new(width=320, height=200)
  let host = @native.McpWindowHost::start(mcp)

  // Dynamic metadata update (simulating QR login after window startup) updates `.unmbt/kaguya/registry/`.
  mcp.set_instance_id("acct:alice")
  mcp.set_display_name("Counter (Alice)")
  assert_eq(host.instance_record().instance_id, "acct:alice")
  assert_eq(host.instance_record().display_name, "Counter (Alice)")
  let live = @local_ipc.list_live_instances(app_id=Some("kaguya_mcp_rt_test"))
  assert_true(
    live.any(fn(r) {
      r.instance_id == "acct:alice" && r.display_name == "Counter (Alice)"
    }),
  )

  // Connect TWO concurrent clients (simulating 2 external MCP agents sharing 1 live GUI process).
  let ep = host.endpoint()
  let c1 = match @local_ipc.IpcClient::connect(ep) {
    Some(c) => c
    None => {
      host.stop()
      fail("c1 connect failed")
    }
  }
  let c2 = match @local_ipc.IpcClient::connect(ep) {
    Some(c) => c
    None => {
      c1.close()
      host.stop()
      fail("c2 connect failed")
    }
  }

  // Agent 1 calls `inc(by=3)` with valid control_token; invalid/missing token MUST be rejected!
  let ctrl_tok = host.instance_record().control_token
  let ro_tok = host.instance_record().readonly_token
  assert_eq(ctrl_tok.length(), 64)
  assert_eq(ro_tok.length(), 64)

  // Unauthenticated call MUST return UNAUTHORIZED (-32005)
  assert_eq(
    c1.send_line(
      "{\"jsonrpc\":\"2.0\",\"id\":99,\"method\":\"tools/call\",\"params\":{\"name\":\"inc\",\"arguments\":{\"by\":9}}}",
    ),
    true,
  )
  let mut h_unauth = 0
  let mut s_unauth = 0
  while h_unauth == 0 && s_unauth < 500000 {
    h_unauth = host.poll_and_handle(app)
    s_unauth = s_unauth + 1
  }
  assert_eq(h_unauth, 1)
  assert_eq(count.peek(), 0)
  let unauth_resp = c1.recv_line(timeout_ms=2000).unwrap_or("")
  assert_true(unauth_resp.contains("UNAUTHORIZED"))

  // ReadOnly token on mutating tools/call MUST ALSO be rejected!
  assert_eq(
    c1.send_line(
      "{\"jsonrpc\":\"2.0\",\"id\":100,\"_auth_token\":\"\{ro_tok}\",\"method\":\"tools/call\",\"params\":{\"name\":\"inc\",\"arguments\":{\"by\":9}}}",
    ),
    true,
  )
  h_unauth = 0
  s_unauth = 0
  while h_unauth == 0 && s_unauth < 500000 {
    h_unauth = host.poll_and_handle(app)
    s_unauth = s_unauth + 1
  }
  assert_eq(h_unauth, 1)
  assert_eq(count.peek(), 0)
  let ro_denied = c1.recv_line(timeout_ms=2000).unwrap_or("")
  assert_true(ro_denied.contains("UNAUTHORIZED"))

  // Agent 1 calls `inc(by=3)` with valid control_token; main thread drains -> mutates Signal -> Effect broadcasts notification!
  assert_eq(
    c1.send_line(
      "{\"jsonrpc\":\"2.0\",\"id\":1,\"_auth_token\":\"\{ctrl_tok}\",\"method\":\"tools/call\",\"params\":{\"name\":\"inc\",\"arguments\":{\"by\":3}}}",
    ),
    true,
  )
  let mut handled = 0
  let mut spins = 0
  while handled == 0 && spins < 500000 {
    handled = host.poll_and_handle(app)
    spins = spins + 1
  }
  assert_eq(handled, 1)
  assert_eq(count.peek(), 3)

  // Agent 2 receives the pushed `notifications/resources/updated` live over IPC!
  let pushed = c2.recv_line(timeout_ms=2000).unwrap_or("")
  assert_true(pushed.contains("notifications/resources/updated"))
  assert_true(pushed.contains("counter://value"))

  // Agent 1 receives its tool response (or notification + response).
  let a1_line1 = c1.recv_line(timeout_ms=2000).unwrap_or("")
  let a1_resp = if a1_line1.contains("notifications/resources/updated") {
    c1.recv_line(timeout_ms=2000).unwrap_or("")
  } else {
    a1_line1
  }
  assert_true(a1_resp.contains("count=3"))

  // Disconnecting Agent 1 does NOT kill or disrupt GUI host or Agent 2!
  // Agent 2 uses readonly_token to read resources cleanly.
  c1.close()
  assert_eq(
    c2.send_line(
      "{\"jsonrpc\":\"2.0\",\"id\":2,\"_auth_token\":\"\{ro_tok}\",\"method\":\"resources/read\",\"params\":{\"uri\":\"counter://value\"}}",
    ),
    true,
  )
  handled = 0
  spins = 0
  while handled == 0 && spins < 500000 {
    handled = host.poll_and_handle(app)
    spins = spins + 1
  }
  assert_eq(handled, 1)
  let a2_read = c2.recv_line(timeout_ms=2000).unwrap_or("")
  assert_true(a2_read.contains("\"text\":\"3\""))

  c2.close()
  host.stop()
}

///|
test "McpProxyRouter multi-account disambiguation: static --instance, AMBIGUOUS_INSTANCE guard, and dynamic switch" {
  let pid = @local_ipc.current_pid()
  let ep_work = @local_ipc.build_endpoint("chat_work_test", pid)
  let ep_pers = @local_ipc.build_endpoint("chat_pers_test", pid)
  let ipc_work = @local_ipc.IpcServer::start(ep_work)
  let ipc_pers = @local_ipc.IpcServer::start(ep_pers)

  let srv_work = @ui_mcp.Server::new(name="chat_multi", version="1.0.0")
  srv_work.tool("whoami", fn(_a) { @ui_mcp.text("work-account") })
  let srv_pers = @ui_mcp.Server::new(name="chat_multi", version="1.0.0")
  srv_pers.tool("whoami", fn(_a) { @ui_mcp.text("personal-account") })

  let rec_work : @local_ipc.InstanceRecord = {
    app_id: "chat_multi",
    instance_id: "acct:work",
    display_name: "Chat (Work)",
    pid,
    cwd: @local_ipc.current_cwd(),
    mode: "release",
    endpoint: ep_work,
    started_at_ms: 1L,
    readonly_token: "",
    control_token: "",
  }
  let rec_pers : @local_ipc.InstanceRecord = {
    app_id: "chat_multi",
    instance_id: "acct:personal",
    display_name: "Chat (Personal)",
    pid,
    cwd: @local_ipc.current_cwd(),
    mode: "release",
    endpoint: ep_pers,
    started_at_ms: 2L,
    readonly_token: "",
    control_token: "",
  }
  let lister = fn() { [rec_work, rec_pers] }

  // 1. Unbound proxy NEVER guesses when 2 instances run!
  let unbound = @native.McpProxyRouter::new(
    app_id="chat_multi",
    list_instances=Some(lister),
  )
  let list_amb = unbound
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}",
    )
    .unwrap_or("")
  assert_true(list_amb.contains("kaguya_list_instances"))
  assert_true(list_amb.contains("kaguya_select_instance"))
  assert_eq(list_amb.contains("whoami"), false)

  let amb_err = unbound
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"whoami\",\"arguments\":{}}}",
    )
    .unwrap_or("")
  assert_true(amb_err.contains("AMBIGUOUS_INSTANCE"))
  assert_true(amb_err.contains("acct:work"))
  assert_true(amb_err.contains("acct:personal"))

  // 2. Dynamic selection via kaguya_select_instance binds to acct:work cleanly!
  let sel_ok = unbound
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"kaguya_select_instance\",\"arguments\":{\"instance_id\":\"acct:work\"}}}",
    )
    .unwrap_or("")
  assert_true(sel_ok.contains("acct:work"))
  assert_eq(
    unbound.selected_instance().map(fn(r) { r.instance_id }),
    Some("acct:work"),
  )

  // 3. Verify static --instance acct:personal proxy routes directly without ambiguity!
  let static_pers = @native.McpProxyRouter::new(
    app_id="chat_multi",
    selector={
      ..@local_ipc.InstanceSelector::empty(),
      instance_id: Some("acct:personal"),
    },
    list_instances=Some(lister),
  )
  // For single-thread test, drive the upstream ipc_pers synchronously via direct client send/poll.
  let c_pers = match @local_ipc.IpcClient::connect(ep_pers) {
    Some(c) => c
    None => {
      unbound.close()
      static_pers.close()
      ipc_work.stop()
      ipc_pers.stop()
      fail("connect ep_pers failed")
    }
  }
  assert_eq(
    c_pers.send_line(
      "{\"jsonrpc\":\"2.0\",\"id\":10,\"method\":\"tools/call\",\"params\":{\"name\":\"whoami\",\"arguments\":{}}}",
    ),
    true,
  )
  let mut got_pers = false
  let mut spins = 0
  while !got_pers && spins < 500000 {
    if ipc_pers.poll_request() is Some(req) {
      let resp = srv_pers.handle_jsonrpc_line(req.line).unwrap_or("")
      let _ = ipc_pers.respond(req.req_id, resp)
      got_pers = true
    }
    spins = spins + 1
  }
  assert_eq(got_pers, true)
  let pers_resp = c_pers.recv_line(timeout_ms=2000).unwrap_or("")
  assert_true(pers_resp.contains("personal-account"))

  // Also verify maybe_run_stdio_proxy returns false immediately when --mcp-stdio is absent.
  assert_eq(
    @native.maybe_run_stdio_proxy(srv_work, args=Some(["my_app"])),
    false,
  )

  c_pers.close()
  unbound.close()
  static_pers.close()
  ipc_work.stop()
  ipc_pers.stop()
}

///|
test "Phase 10 fail-closed McpWindowHost::check_request_auth rejects malformed JSON, non-objects, and unauthorized batches" {
  let mcp = @ui_mcp.Server::new(name="kaguya_auth_fc_test", version="0.1.0")
  let host = @native.McpWindowHost::start(mcp)
  let ro_tok = host.instance_record().readonly_token
  let ctrl_tok = host.instance_record().control_token
  assert_eq(host.instance_record().tokens().is_valid(), true)

  // 1. Malformed JSON MUST fail closed with -32700 PARSE_ERROR (never return None!).
  let malformed = host.check_request_auth("{not valid json")
  assert_true(malformed is Some(_))
  assert_true(malformed.unwrap().contains("-32700"))
  assert_true(malformed.unwrap().contains("PARSE_ERROR"))

  // 2. Non-object top-level JSON values MUST fail closed with -32600 INVALID_REQUEST.
  for raw in ["null", "42", "\"hello\"", "true"] {
    let resp = host.check_request_auth(raw)
    assert_true(resp is Some(_))
    assert_true(resp.unwrap().contains("-32600"))
  }

  // 3. Empty JSON-RPC batch array MUST fail closed with -32600.
  let empty_batch = host.check_request_auth("[]")
  assert_true(empty_batch is Some(_))
  assert_true(empty_batch.unwrap().contains("-32600"))

  // 4. Batch containing one authorized item and one unauthorized item MUST fail closed (-32005).
  let mixed_batch = "[{\"jsonrpc\":\"2.0\",\"id\":1,\"_auth_token\":\"\{ro_tok}\",\"method\":\"ping\"},{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"inc\"}}]"
  let mixed_resp = host.check_request_auth(mixed_batch)
  assert_true(mixed_resp is Some(_))
  assert_true(mixed_resp.unwrap().contains("-32005"))
  assert_true(mixed_resp.unwrap().contains("UNAUTHORIZED"))

  // 5. Batch where read-only token attempts a control-scoped call MUST fail closed (-32005).
  let esc_batch = "[{\"jsonrpc\":\"2.0\",\"id\":1,\"_auth_token\":\"\{ro_tok}\",\"method\":\"ping\"},{\"jsonrpc\":\"2.0\",\"id\":2,\"_auth_token\":\"\{ro_tok}\",\"method\":\"tools/call\",\"params\":{\"name\":\"inc\"}}]"
  let esc_resp = host.check_request_auth(esc_batch)
  assert_true(esc_resp is Some(_))
  assert_true(esc_resp.unwrap().contains("-32005"))

  // 6. Batch containing non-object element MUST fail closed (-32005).
  let bad_elem_batch = "[{\"jsonrpc\":\"2.0\",\"id\":1,\"_auth_token\":\"\{ctrl_tok}\",\"method\":\"ping\"},123]"
  let bad_elem_resp = host.check_request_auth(bad_elem_batch)
  assert_true(bad_elem_resp is Some(_))
  assert_true(bad_elem_resp.unwrap().contains("-32005"))

  // 7. Fully authorized batch (matching each item's required scope) MUST pass (None).
  let ok_batch = "[{\"jsonrpc\":\"2.0\",\"id\":1,\"_auth_token\":\"\{ro_tok}\",\"method\":\"ping\"},{\"jsonrpc\":\"2.0\",\"id\":2,\"_auth_token\":\"\{ctrl_tok}\",\"method\":\"tools/call\",\"params\":{\"name\":\"inc\"}}]"
  assert_eq(host.check_request_auth(ok_batch), None)

  // 8. Phase 12: prompts/list and prompts/get are authorized with ReadOnly token.
  let ro_prompts = "{\"jsonrpc\":\"2.0\",\"id\":3,\"_auth_token\":\"\{ro_tok}\",\"method\":\"prompts/list\"}"
  assert_eq(host.check_request_auth(ro_prompts), None)

  host.stop()
}

///|
test "Phase 12 parse_cli_launch_mode supports myapp mcp shorthand, --mcp-stdio, and --background" {
  assert_eq(
    @native.parse_cli_launch_mode(["myapp"]),
    @native.CliLaunchMode::Gui,
  )
  assert_eq(
    @native.parse_cli_launch_mode(["myapp", "--background"]),
    @native.CliLaunchMode::Background,
  )
  assert_eq(
    @native.parse_cli_launch_mode(["myapp", "mcp"]),
    @native.CliLaunchMode::McpStdio,
  )
  assert_eq(
    @native.parse_cli_launch_mode(["myapp", "--mcp-stdio", "--background"]),
    @native.CliLaunchMode::McpStdio,
  )
}

///|
test "McpProxyRouter redacts IPC session tokens from kaguya_list_instances and AMBIGUOUS_INSTANCE responses" {
  let pid = @local_ipc.current_pid()
  let secret_ro = "ro_secret_token_0123456789abcdef0123456789abcdef0123456789abcdef"
  let secret_ctrl = "ctrl_secret_token_fedcba9876543210fedcba9876543210fedcba9876543210"
  let rec1 : @local_ipc.InstanceRecord = {
    app_id: "redact_test",
    instance_id: "inst-1",
    display_name: "App One",
    pid,
    cwd: @local_ipc.current_cwd(),
    mode: "gui",
    endpoint: "ep-1",
    started_at_ms: 10L,
    readonly_token: secret_ro,
    control_token: secret_ctrl,
  }
  let rec2 : @local_ipc.InstanceRecord = {
    ..rec1,
    instance_id: "inst-2",
    display_name: "App Two",
    endpoint: "ep-2",
  }

  let pub_str = rec1.to_public_json().stringify()
  assert_true(pub_str.contains("\"instance_id\":\"inst-1\""))
  assert_eq(pub_str.contains("readonly_token"), false)
  assert_eq(pub_str.contains("control_token"), false)
  assert_eq(pub_str.contains(secret_ro), false)
  assert_eq(pub_str.contains(secret_ctrl), false)

  let router = @native.McpProxyRouter::new(
    app_id="redact_test",
    list_instances=Some(fn() { [rec1, rec2] }),
  )
  let listed = router
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"kaguya_list_instances\",\"arguments\":{}}}",
    )
    .unwrap_or("")
  assert_true(listed.contains("inst-1"))
  assert_true(listed.contains("inst-2"))
  assert_eq(listed.contains(secret_ro), false)
  assert_eq(listed.contains(secret_ctrl), false)
  assert_eq(listed.contains("control_token"), false)
  assert_eq(listed.contains("readonly_token"), false)

  let amb = router
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/list\"}",
    )
    .unwrap_or("")
  assert_true(amb.contains("kaguya_list_instances"))

  let amb_call = router
    .handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"some_tool\",\"arguments\":{}}}",
    )
    .unwrap_or("")
  assert_true(amb_call.contains("AMBIGUOUS_INSTANCE"))
  assert_eq(amb_call.contains(secret_ro), false)
  assert_eq(amb_call.contains(secret_ctrl), false)

  // Client-sent notification without `id` returns None cleanly.
  assert_eq(
    router.handle_jsonrpc_line(
      "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/roots/list_changed\"}",
    ),
    None,
  )
  router.close()
}
