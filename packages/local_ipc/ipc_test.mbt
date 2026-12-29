///|
test "namespace path computation and multi-instance deterministic routing" {
  assert_eq(
    @local_ipc.compute_namespace_root(
      @local_ipc.PlatformKind::Windows,
      local_appdata="C:\\Users\\alice\\AppData\\Local",
    ),
    "C:/Users/alice/AppData/Local/.unmbt/kaguya",
  )
  assert_eq(
    @local_ipc.compute_namespace_root(
      @local_ipc.PlatformKind::Linux,
      xdg_runtime_dir="/run/user/1000",
    ),
    "/run/user/1000/.unmbt/kaguya",
  )
  assert_eq(
    @local_ipc.compute_namespace_root(
      @local_ipc.PlatformKind::Linux,
      home="/home/alice",
    ),
    "/home/alice/.local/state/.unmbt/kaguya",
  )
  assert_eq(
    @local_ipc.compute_namespace_root(
      @local_ipc.PlatformKind::MacOS,
      home="/Users/alice",
    ),
    "/Users/alice/Library/Application Support/.unmbt/kaguya",
  )
  let ep_win = @local_ipc.build_endpoint_for(
    @local_ipc.PlatformKind::Windows,
    "kaguya-chat",
    1234,
    username="alice",
  )
  assert_true(ep_win.has_prefix("\\\\.\\pipe\\unmbt-kaguya-"))
  assert_true(ep_win.has_suffix("-kaguya-chat-1234"))

  let rec_a : @local_ipc.InstanceRecord = {
    app_id: "chat",
    instance_id: "acct:work",
    display_name: "Chat (Work)",
    pid: 1001,
    cwd: "D:/work/app_a",
    mode: "release",
    endpoint: "\\\\.\\pipe\\chat-1001",
    started_at_ms: 100L,
    readonly_token: "",
    control_token: "",
  }
  let rec_b : @local_ipc.InstanceRecord = {
    app_id: "chat",
    instance_id: "acct:personal",
    display_name: "Chat (Personal)",
    pid: 2002,
    cwd: "D:/work/app_b",
    mode: "release",
    endpoint: "\\\\.\\pipe\\chat-2002",
    started_at_ms: 200L,
    readonly_token: "",
    control_token: "",
  }
  // Never guess when >= 2 instances exist and no selector matches.
  match
    @local_ipc.resolve_instance(
      [rec_a, rec_b],
      @local_ipc.InstanceSelector::empty(),
    ) {
    @local_ipc.InstanceResolution::Ambiguous(candidates~, ..) =>
      assert_eq(candidates.length(), 2)
    _ => assert_true(false)
  }
  // Explicit --instance resolves deterministically.
  match
    @local_ipc.resolve_instance([rec_a, rec_b], {
      ..@local_ipc.InstanceSelector::empty(),
      instance_id: Some("acct:personal"),
    }) {
    @local_ipc.InstanceResolution::Resolved(r) => assert_eq(r.pid, 2002)
    _ => assert_true(false)
  }
  // Explicit --pid resolves deterministically.
  match
    @local_ipc.resolve_instance([rec_a, rec_b], {
      ..@local_ipc.InstanceSelector::empty(),
      pid: Some(1001),
    }) {
    @local_ipc.InstanceResolution::Resolved(r) =>
      assert_eq(r.instance_id, "acct:work")
    _ => assert_true(false)
  }
  // Dev mode cwd auto-match disambiguates multiple dev projects.
  let dev_a : @local_ipc.InstanceRecord = { ..rec_a, mode: "dev", }
  let dev_b : @local_ipc.InstanceRecord = { ..rec_b, mode: "dev", }
  match
    @local_ipc.resolve_instance(
      [dev_a, dev_b],
      {
        ..@local_ipc.InstanceSelector::empty(),
        cwd: Some("d:\\work\\app_b\\"),
      },
      case_insensitive_paths=true,
    ) {
    @local_ipc.InstanceResolution::Resolved(r) => assert_eq(r.pid, 2002)
    _ => assert_true(false)
  }
}

///|
test "local_ipc server/client Named Pipe or UDS JSONL round-trip and registry lifecycle" {
  let pid = @local_ipc.current_pid()
  assert_true(pid > 0)
  assert_eq(@local_ipc.is_pid_alive(pid), true)
  let ep = @local_ipc.build_endpoint("local_ipc_unit_test", pid)
  let srv = @local_ipc.IpcServer::start(ep)
  assert_eq(srv.is_running(), true)

  // Register live instance and verify discovery + cleanup.
  let rec : @local_ipc.InstanceRecord = {
    app_id: "local_ipc_unit_test",
    instance_id: "unit-1",
    display_name: "Unit Test Instance",
    pid,
    cwd: @local_ipc.current_cwd(),
    mode: "dev",
    endpoint: ep,
    started_at_ms: @local_ipc.now_epoch_ms(),
    readonly_token: "",
    control_token: "",
  }
  assert_eq(@local_ipc.register_instance(rec), true)
  let found = @local_ipc.list_live_instances(app_id=Some("local_ipc_unit_test"))
  assert_true(found.any(fn(r) { r.pid == pid && r.instance_id == "unit-1" }))

  // Connect two concurrent clients and send requests; main thread polls & replies cleanly!
  let c1 = match @local_ipc.IpcClient::connect(ep) {
    Some(c) => c
    None => {
      srv.stop()
      @local_ipc.unregister_instance("local_ipc_unit_test", pid)
      fail("c1 failed to connect to \{ep}")
    }
  }
  let c2 = match @local_ipc.IpcClient::connect(ep) {
    Some(c) => c
    None => {
      c1.close()
      srv.stop()
      @local_ipc.unregister_instance("local_ipc_unit_test", pid)
      fail("c2 failed to connect to \{ep}")
    }
  }

  assert_eq(c1.send_line("{\"id\":1,\"method\":\"ping\"}"), true)
  assert_eq(c2.send_line("{\"id\":2,\"method\":\"ping\"}"), true)

  let mut handled = 0
  let mut spins = 0
  while handled < 2 && spins < 500000 {
    match srv.poll_request() {
      Some(req) => {
        let ok = srv.respond(req.req_id, "{\"ok\":true,\"echo\":\{req.line}}")
        assert_eq(ok, true)
        handled = handled + 1
      }
      None => spins = spins + 1
    }
  }
  assert_eq(handled, 2)

  let r1 = c1.recv_line(timeout_ms=2000).unwrap_or("")
  let r2 = c2.recv_line(timeout_ms=2000).unwrap_or("")
  assert_true(r1.contains("\"id\":1"))
  assert_true(r2.contains("\"id\":2"))

  c1.close()
  c2.close()
  srv.stop()
  @local_ipc.unregister_instance("local_ipc_unit_test", pid)
}

///|
test "CSPRNG tiered session tokens generation, registry round-trip, and scope validation" {
  let t1 = @local_ipc.generate_session_tokens()
  let t2 = @local_ipc.generate_session_tokens()
  assert_eq(t1.readonly_token.length(), 64)
  assert_eq(t1.control_token.length(), 64)
  assert_true(t1.readonly_token != t1.control_token)
  assert_true(t1.control_token != t2.control_token)

  // ReadOnly scope accepts both readonly and control tokens, rejects forged/empty
  assert_eq(
    @local_ipc.validate_session_token(
      t1.readonly_token,
      t1,
      required=@local_ipc.IpcTokenScope::ReadOnly,
    ),
    true,
  )
  assert_eq(
    @local_ipc.validate_session_token(
      t1.control_token,
      t1,
      required=@local_ipc.IpcTokenScope::ReadOnly,
    ),
    true,
  )
  assert_eq(
    @local_ipc.validate_session_token(
      "",
      t1,
      required=@local_ipc.IpcTokenScope::ReadOnly,
    ),
    false,
  )
  assert_eq(
    @local_ipc.validate_session_token(
      "forged-token",
      t1,
      required=@local_ipc.IpcTokenScope::ReadOnly,
    ),
    false,
  )

  // Control scope accepts ONLY control_token (rejects readonly_token and forged!)
  assert_eq(
    @local_ipc.validate_session_token(
      t1.control_token,
      t1,
      required=@local_ipc.IpcTokenScope::Control,
    ),
    true,
  )
  assert_eq(
    @local_ipc.validate_session_token(
      t1.readonly_token,
      t1,
      required=@local_ipc.IpcTokenScope::Control,
    ),
    false,
  )

  // Registry JSON round-trip preserves tiered session tokens
  let rec : @local_ipc.InstanceRecord = {
    app_id: "tok_test",
    instance_id: "tok-1",
    display_name: "Token Test",
    pid: 4242,
    cwd: "/tmp",
    mode: "release",
    endpoint: "\\\\.\\pipe\\tok-4242",
    started_at_ms: 123456L,
    readonly_token: t1.readonly_token,
    control_token: t1.control_token,
  }
  let parsed = @local_ipc.InstanceRecord::from_json_string(rec.to_json_string()).unwrap()
  assert_eq(parsed.readonly_token, t1.readonly_token)
  assert_eq(parsed.control_token, t1.control_token)
  assert_eq(parsed.tokens(), t1)

  // Phase 10: fail-closed CSPRNG checked token validation
  assert_eq(t1.is_valid(), true)
  assert_eq(@local_ipc.IpcSessionTokens::empty().is_valid(), false)
  let same_tok : @local_ipc.IpcSessionTokens = {
    readonly_token: t1.readonly_token,
    control_token: t1.readonly_token,
  }
  assert_eq(same_tok.is_valid(), false)
  let checked = @local_ipc.generate_session_tokens_checked()
  assert_true(checked is Some(_))
  assert_eq(checked.unwrap().is_valid(), true)
}
