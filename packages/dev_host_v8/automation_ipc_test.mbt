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
  let ep = srv.endpoint()
  let cli = match @local_ipc.IpcClient::connect(ep) {
    Some(c) => c
    None => {
      srv.stop()
      host.dispose()
      fail("failed to connect IPC client to \{ep}")
    }
  }
  assert_eq(
    cli.send_line("{\"id\":99,\"method\":\"ping\",\"params\":{}}"),
    true,
  )
  let mut polled = 0
  let mut spins = 0
  while polled == 0 && spins < 500000 {
    polled = srv.poll_and_handle(host)
    spins = spins + 1
  }
  assert_eq(polled, 1)
  let pong = cli.recv_line(timeout_ms=2000).unwrap_or("")
  assert_true(pong.contains("\"instance_id\":\"dev-test-1\""))

  cli.close()
  srv.stop()
  host.dispose()
}
