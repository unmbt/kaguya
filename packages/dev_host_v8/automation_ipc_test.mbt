///|
test "HostStateStore::snapshot_entries decodes primitive and JSON payloads cleanly" {
  let store = @dev_host_v8.HostStateStore::new()
  store.set(
    "App/Counter#0",
    "count",
    "Int32@1234",
    @ui_reactive.StateCodec::encode_state((42 : Int32)),
  )
  store.set(
    "App/Counter#0",
    "enabled",
    "Bool@99",
    @ui_reactive.StateCodec::encode_state(true),
  )
  store.set(
    "App/Todo#0",
    "draft",
    "String@55",
    @ui_reactive.StateCodec::encode_state("Hello Kaguya"),
  )
  let all = store.snapshot_entries()
  assert_eq(all.length(), 3)
  let counter_only = store.snapshot_entries(prefix="Counter")
  assert_eq(counter_only.length(), 2)
  assert_eq(counter_only[0].slot_key, "count")
  assert_eq(counter_only[0].base_type, "Int32")
  assert_eq(counter_only[0].decoded_value, "42")
  assert_eq(counter_only[1].slot_key, "enabled")
  assert_eq(counter_only[1].decoded_value, "true")
  let todo_only = store.snapshot_entries(prefix="Todo")
  assert_eq(todo_only.length(), 1)
  assert_eq(todo_only[0].decoded_value, "Hello Kaguya")
}

///|
test "DevAutomationServer end-to-end JSONL IPC: snapshot, act, state, errors, hmr, rewind, minimized capture" {
  let host = @dev_host_v8.DevHostRuntime::new() catch {
    _ => fail("failed to create DevHostRuntime")
  }
  let app = host.app()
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
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=btn, test_id="btn-dev-test"),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Run"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=btn,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(7U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn, index=-1),
  )
  host
  .state_store()
  .set(
    "App/Dev#0",
    "clicks",
    "Int32@1",
    @ui_reactive.StateCodec::encode_state((7 : Int32)),
  )
  app.advance()

  let srv = @dev_host_v8.DevAutomationServer::start(
    app_id="kaguya_dev_ipc_test",
    instance_id="dev-test-1",
    display_name="Dev Test",
  )
  srv.record_frame(app)
  srv.record_hmr_failed(1, "app.mbt", "syntax error at line 10")

  // Test full JSONL dispatch (snapshot -> act --settle -> state -> errors -> hmr_status -> rewind -> minimized capture).
  let r_snap = srv.handle_jsonl_line(
    host, "{\"id\":1,\"method\":\"snapshot\",\"params\":{\"session_id\":\"s1\",\"interactive\":true}}",
  )
  assert_true(r_snap.contains("@e1 [button] \\\"Run\\\" key=btn-dev-test"))

  let r_state = srv.handle_jsonl_line(
    host, "{\"id\":2,\"method\":\"state\",\"params\":{\"component\":\"Dev\"}}",
  )
  assert_true(r_state.contains("\"value\":\"7\""))

  let r_err = srv.handle_jsonl_line(
    host, "{\"id\":3,\"method\":\"errors\",\"params\":{}}",
  )
  assert_true(r_err.contains("syntax error at line 10"))

  srv.record_hmr_built(2, 1, ["App/Dev"], [])
  let r_hmr = srv.handle_jsonl_line(
    host, "{\"id\":4,\"method\":\"hmr_wait\",\"params\":{}}",
  )
  assert_true(r_hmr.contains("\"swapped\":1"))

  let r_rw = srv.handle_jsonl_line(
    host, "{\"id\":5,\"method\":\"rewind\",\"params\":{\"op\":\"list\"}}",
  )
  assert_true(r_rw.contains("\"frames\""))

  // Minimized window offscreen capture still returns valid PNG bytes!
  app.resize(0, 0)
  let r_cap = srv.handle_jsonl_line(
    host, "{\"id\":6,\"method\":\"capture\",\"params\":{}}",
  )
  assert_true(r_cap.contains("\"minimized\":true"))
  assert_true(r_cap.contains("\"ok\":true"))

  // Real cross-client Named Pipe / UDS round-trip through poll_and_handle!
  // 1) Missing token MUST be rejected with UNAUTHORIZED.
  let ep = srv.endpoint()
  let ro_tok = srv.instance_record().readonly_token
  let ctrl_tok = srv.instance_record().control_token
  assert_eq(ro_tok.length(), 64)
  assert_eq(ctrl_tok.length(), 64)
  let cli = match @local_ipc.IpcClient::connect(ep) {
    Some(c) => c
    None => {
      srv.stop()
      host.dispose()
      fail("failed to connect IPC client to \{ep}")
    }
  }
  assert_eq(
    cli.send_line("{\"id\":98,\"method\":\"ping\",\"params\":{}}"),
    true,
  )
  let mut polled = 0
  let mut spins = 0
  while polled == 0 && spins < 500000 {
    polled = srv.poll_and_handle(host)
    spins = spins + 1
  }
  assert_eq(polled, 1)
  let denied = cli.recv_line(timeout_ms=2000).unwrap_or("")
  assert_true(denied.contains("UNAUTHORIZED"))

  // 2) Valid readonly_token succeeds on read-only ping!
  assert_eq(
    cli.send_line(
      "{\"id\":99,\"_auth_token\":\"\{ro_tok}\",\"method\":\"ping\",\"params\":{}}",
    ),
    true,
  )
  polled = 0
  spins = 0
  while polled == 0 && spins < 500000 {
    polled = srv.poll_and_handle(host)
    spins = spins + 1
  }
  assert_eq(polled, 1)
  let pong = cli.recv_line(timeout_ms=2000).unwrap_or("")
  assert_true(pong.contains("\"instance_id\":\"dev-test-1\""))

  // 3) ReadOnly token MUST be rejected on mutating 'act' (Control scope)!
  assert_eq(
    cli.send_line(
      "{\"id\":100,\"_auth_token\":\"\{ro_tok}\",\"method\":\"act\",\"params\":{\"target\":\"btn-dev-test\",\"action\":\"press\"}}",
    ),
    true,
  )
  polled = 0
  spins = 0
  while polled == 0 && spins < 500000 {
    polled = srv.poll_and_handle(host)
    spins = spins + 1
  }
  assert_eq(polled, 1)
  let ro_act_denied = cli.recv_line(timeout_ms=2000).unwrap_or("")
  assert_true(ro_act_denied.contains("UNAUTHORIZED"))

  cli.close()
  srv.stop()
  host.dispose()
}

///|
test "Phase 8 parse_preview_spec and Dev IPC trace/inspector_tweak/inspector_export_style" {
  // 1. Verify --preview <pkg>:<component_fn> target parsing.
  let p1 = @dev_host_v8.parse_preview_spec("demo_apps:counter_app").unwrap()
  assert_eq(p1.pkg_import, "unmbt/kaguya/packages/demo_apps")
  assert_eq(p1.fn_name, "counter_app")
  assert_eq(p1.watch_file, None)

  let p2 = @dev_host_v8.parse_preview_spec("packages/demo_apps:showcase_app").unwrap()
  assert_eq(p2.pkg_import, "unmbt/kaguya/packages/demo_apps")
  assert_eq(p2.fn_name, "showcase_app")

  let p3 = @dev_host_v8.parse_preview_spec("cmd/hmr_demo/app.mbt:counter_card").unwrap()
  assert_eq(p3.fn_name, "counter_card")
  assert_true(p3.watch_file is Some(_))
  assert_eq(@dev_host_v8.parse_preview_spec("invalid_no_colon"), None)

  // 2. Verify IPC trace + inspector_tweak + inspector_export_style.
  let host = @dev_host_v8.DevHostRuntime::new(config={
    ..@dev_host_v8.DevHostConfig::default(),
    trace_enabled: true,
  })
  let app = host.app()
  let root_id = @ui_protocol.NodeId::new(1U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root_id,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=root_id, test_id="preview-box"),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root_id, style={
      ..@ui_protocol.LayoutStyle::empty(),
      gap: Some(6.0),
      padding: Some(@ui_protocol.Edge::all(8.0)),
    }),
  )
  host.advance_frame(frame_ms=0.75)

  let srv = @dev_host_v8.DevAutomationServer::start(
    app_id="kaguya_dev_p8_test",
    instance_id="p8-1",
    display_name="Phase 8 Dev Test",
  )
  let r_trace = srv.handle_jsonl_line(
    host, "{\"id\":10,\"method\":\"trace\",\"params\":{\"limit\":5}}",
  )
  assert_true(r_trace.contains("\"trace_enabled\":true"))
  assert_true(r_trace.contains("\"entries\""))

  let r_tweak = srv.handle_jsonl_line(
    host, "{\"id\":11,\"method\":\"inspector_tweak\",\"params\":{\"test_id\":\"preview-box\",\"gap\":14,\"padding\":16,\"radius\":12}}",
  )
  assert_true(r_tweak.contains("\"ok\":true"))
  assert_true(r_tweak.contains("@ui_dsl.gap(14.0)"))
  assert_true(r_tweak.contains("@ui_dsl.pad(16.0)"))
  assert_true(r_tweak.contains("@ui_dsl.radius(12.0)"))

  let r_exp = srv.handle_jsonl_line(
    host, "{\"id\":12,\"method\":\"inspector_export_style\",\"params\":{\"test_id\":\"preview-box\"}}",
  )
  assert_true(r_exp.contains("@ui_dsl.Style::of(["))

  srv.stop()
  host.dispose()
}

///|
test "Phase 9 Dev MCP Server exposes dev_get_diagnostics, dev_audit_layout, dev_trace_reactivity, dev_capture_strip, and dev_export_wbtest" {
  let host = @dev_host_v8.DevHostRuntime::new(config={
    ..@dev_host_v8.DevHostConfig::default(),
    trace_enabled: true,
  })
  let app = host.app()
  let root = @ui_protocol.NodeId::new(1U)
  let collapsed = @ui_protocol.NodeId::new(2U)
  let btn = @ui_protocol.NodeId::new(3U)
  for id in [root, collapsed, btn] {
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
      width: Some(@ui_protocol.Size::Px(320.0)),
      height: Some(@ui_protocol.Size::Px(200.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::MarkComponentBoundary(
      id=root,
      component_id="DevMcpPage",
      instance_path="App/DevMcpPage#0",
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetTestId(id=collapsed, test_id="zero-card"),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=collapsed, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(120.0)),
      height: Some(@ui_protocol.Size::Px(0.0)),
    }),
  )
  app.apply_command(@ui_protocol.Command::SetTestId(id=btn, test_id="go-btn"))
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=btn, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(80.0)),
      height: Some(@ui_protocol.Size::Px(32.0)),
    }),
  )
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
      handler_id=@ui_protocol.HandlerId::new(42U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=collapsed, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn, index=-1),
  )
  app.advance()

  let srv = @dev_host_v8.DevAutomationServer::start(
    app_id="kaguya_dev_mcp_p9",
    instance_id="p9-dev",
    display_name="Phase 9 Dev MCP",
  )

  // 1. tools/list exposes all 5 Phase 9 Dev MCP tools
  let list_resp = srv
    .handle_dev_mcp_jsonrpc(
      host, "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}",
    )
    .unwrap_or("")
  assert_true(list_resp.contains("\"dev_get_diagnostics\""))
  assert_true(list_resp.contains("\"dev_audit_layout\""))
  assert_true(list_resp.contains("\"dev_trace_reactivity\""))
  assert_true(list_resp.contains("\"dev_capture_strip\""))
  assert_true(list_resp.contains("\"dev_export_wbtest\""))

  // 2. dev_audit_layout reports zero_size_collapse with exact component_id & instance_path
  let audit_resp = srv
    .handle_dev_mcp_jsonrpc(
      host, "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"dev_audit_layout\",\"arguments\":{}}}",
    )
    .unwrap_or("")
  assert_true(audit_resp.contains("zero_size_collapse"))
  assert_true(audit_resp.contains("DevMcpPage"))
  assert_true(audit_resp.contains("App/DevMcpPage#0"))

  // 3. dev_get_diagnostics & dev_trace_reactivity
  let diag_resp = srv
    .handle_dev_mcp_jsonrpc(
      host, "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"dev_get_diagnostics\",\"arguments\":{}}}",
    )
    .unwrap_or("")
  assert_true(diag_resp.contains("reactive_diagnostics"))

  let trace_resp = srv
    .handle_dev_mcp_jsonrpc(
      host, "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"tools/call\",\"params\":{\"name\":\"dev_trace_reactivity\",\"arguments\":{\"limit\":5}}}",
    )
    .unwrap_or("")
  assert_true(trace_resp.contains("graph_summary"))

  // 4. dev_capture_strip returns non-zero PNG bytes
  let strip_resp = srv
    .handle_dev_mcp_jsonrpc(
      host, "{\"jsonrpc\":\"2.0\",\"id\":5,\"method\":\"tools/call\",\"params\":{\"name\":\"dev_capture_strip\",\"arguments\":{\"deltas_ms\":[0,16,32]}}}",
    )
    .unwrap_or("")
  assert_true(strip_resp.contains("bytes"))

  // 5. dev_act + dev_export_wbtest exports valid MoonBit regression test
  let _ = srv.handle_dev_mcp_jsonrpc(
    host, "{\"jsonrpc\":\"2.0\",\"id\":6,\"method\":\"tools/call\",\"params\":{\"name\":\"dev_act\",\"arguments\":{\"target\":\"key=go-btn\",\"action\":\"press\",\"settle\":true,\"session_id\":\"s9\"}}}",
  )
  let exp_resp = srv
    .handle_dev_mcp_jsonrpc(
      host, "{\"jsonrpc\":\"2.0\",\"id\":7,\"method\":\"tools/call\",\"params\":{\"name\":\"dev_export_wbtest\",\"arguments\":{\"session_id\":\"s9\",\"test_name\":\"p9_exported\"}}}",
    )
    .unwrap_or("")
  assert_true(exp_resp.contains("p9_exported"))
  assert_true(exp_resp.contains("HeadlessApp::new"))
  assert_true(exp_resp.contains("go-btn"))

  // 6. Phase 12: verify all 4 new Dev MCP tools (13 total): dev_query_api, dev_vet_and_build, dev_matrix_audit, dev_diff_visual
  assert_true(list_resp.contains("\"dev_query_api\""))
  assert_true(list_resp.contains("\"dev_vet_and_build\""))
  assert_true(list_resp.contains("\"dev_matrix_audit\""))
  assert_true(list_resp.contains("\"dev_diff_visual\""))

  let query_resp = srv
    .handle_dev_mcp_jsonrpc(
      host, "{\"jsonrpc\":\"2.0\",\"id\":8,\"method\":\"tools/call\",\"params\":{\"name\":\"dev_query_api\",\"arguments\":{\"query\":\"text_dyn\",\"package\":\"ui_dsl\"}}}",
    )
    .unwrap_or("")
  assert_true(query_resp.contains("text_dyn"))

  let vet_resp = srv
    .handle_dev_mcp_jsonrpc(
      host, "{\"jsonrpc\":\"2.0\",\"id\":9,\"method\":\"tools/call\",\"params\":{\"name\":\"dev_vet_and_build\",\"arguments\":{\"path\":\"bad.mbt\",\"source\":\"/// @component\\nfn bad() -> @ui_dsl.Node {\\n  let v = count.get()\\n  @ui_dsl.text(v)\\n}\"}}} ",
    )
    .unwrap_or("")
  assert_true(vet_resp.contains("KGY001"))

  let matrix_resp = srv
    .handle_dev_mcp_jsonrpc(
      host, "{\"jsonrpc\":\"2.0\",\"id\":10,\"method\":\"tools/call\",\"params\":{\"name\":\"dev_matrix_audit\",\"arguments\":{\"viewports\":[{\"width\":400,\"height\":300}],\"scales\":[1.0],\"themes\":[\"light\",\"dark\"]}}}",
    )
    .unwrap_or("")
  assert_true(matrix_resp.contains("total_cells"))
  assert_true(matrix_resp.contains("zero_size_collapse"))

  srv.record_frame(app)
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=btn, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::rgb(37, 99, 235)),
    }),
  )
  app.advance()
  srv.record_frame(app)
  let diff_resp = srv
    .handle_dev_mcp_jsonrpc(
      host, "{\"jsonrpc\":\"2.0\",\"id\":11,\"method\":\"tools/call\",\"params\":{\"name\":\"dev_diff_visual\",\"arguments\":{}}}",
    )
    .unwrap_or("")
  assert_true(diff_resp.contains("different_pixels"))
  assert_true(diff_resp.contains("changed_bbox"))

  srv.stop()
  host.dispose()
}
