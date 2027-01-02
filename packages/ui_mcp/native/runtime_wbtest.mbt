///|
test "McpProxyRouter demuxes interleaved notifications/resources/updated and returns exact matching response id" {
  let mcp = @ui_mcp.Server::new(name="kaguya_proxy_demux_test", version="0.1.0")
  mcp.tool(
    "add_item",
    description="Add item and emit two resource notifications before returning",
    schema=@ui_mcp.obj([("title", @ui_mcp.str())]),
    fn(args) {
      let title = args.opt_string("title").unwrap_or("untitled")
      mcp.notify_resource_updated("items://list")
      mcp.notify_resource_updated("app://status")
      @ui_mcp.text("added:\{title}")
    },
  )
  mcp.tool("echo", fn(args) {
    let msg = args.opt_string("msg").unwrap_or("")
    @ui_mcp.text("echo:\{msg}")
  })

  let app = @engine_core.HeadlessApp::new(width=320, height=200)
  let host = McpWindowHost::start(mcp)
  let ctrl_tok = host.instance_record().control_token

  let client = match @local_ipc.IpcClient::connect(host.endpoint()) {
    Some(c) => c
    None => {
      host.stop()
      fail("connect failed")
    }
  }

  let router = McpProxyRouter::new(app_id="kaguya_proxy_demux_test")
  let pushed : Array[String] = []
  router.set_notification_hook(fn(n) { pushed.push(n) })

  // Request #7 triggers 2 broadcast notifications before the actual response line.
  assert_eq(
    client.send_line(
      "{\"jsonrpc\":\"2.0\",\"id\":7,\"_auth_token\":\"\{ctrl_tok}\",\"method\":\"tools/call\",\"params\":{\"name\":\"add_item\",\"arguments\":{\"title\":\"alpha\"}}}",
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

  let resp7 = router
    .recv_matching_response(client, Json::number(7.0), timeout_ms=2000)
    .unwrap_or("")
  assert_eq(pushed.length(), 2)
  assert_true(pushed[0].contains("notifications/resources/updated"))
  assert_true(pushed[0].contains("items://list"))
  assert_true(pushed[1].contains("notifications/resources/updated"))
  assert_true(pushed[1].contains("app://status"))
  assert_true(resp7.contains("\"id\":7"))
  assert_true(resp7.contains("added:alpha"))

  // Follow-up request #8 receives its exact response with zero pipe desync.
  assert_eq(
    client.send_line(
      "{\"jsonrpc\":\"2.0\",\"id\":8,\"_auth_token\":\"\{ctrl_tok}\",\"method\":\"tools/call\",\"params\":{\"name\":\"echo\",\"arguments\":{\"msg\":\"in-sync\"}}}",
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

  let resp8 = router
    .recv_matching_response(client, Json::number(8.0), timeout_ms=2000)
    .unwrap_or("")
  assert_eq(pushed.length(), 2)
  assert_true(resp8.contains("\"id\":8"))
  assert_true(resp8.contains("echo:in-sync"))

  // Verify helper classification directly.
  assert_eq(
    is_jsonrpc_notification_line(
      "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/resources/updated\",\"params\":{\"uri\":\"a\"}}",
    ),
    true,
  )
  assert_eq(
    is_jsonrpc_notification_line("{\"jsonrpc\":\"2.0\",\"id\":7,\"result\":{}}"),
    false,
  )
  assert_eq(
    response_matches_request_id(
      "{\"jsonrpc\":\"2.0\",\"id\":7,\"result\":{}}",
      Json::number(7.0),
    ),
    true,
  )
  assert_eq(
    response_matches_request_id(
      "{\"jsonrpc\":\"2.0\",\"id\":99,\"result\":{}}",
      Json::number(7.0),
    ),
    false,
  )

  client.close()
  router.close()
  host.stop()
}
