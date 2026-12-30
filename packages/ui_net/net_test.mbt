///|
#derive(Eq, Debug, @json.FromJson)
priv struct MockUserDto {
  id : Int32
  name : String
}

///|
test "Phase 14B: ui_net MockNetTransport, typed NetClient, deferred async task tracking, and SSE stream" {
  let pending = Ref(0)
  @ui_protocol.set_async_task_hooks(
    Some(fn() { pending.val = pending.val + 1 }),
    Some(fn() { pending.val = pending.val - 1 }),
  )
  let mock = @ui_net.MockNetTransport::new(defer_responses=true)
  mock.stub_ok(
    "https://api.kaguya.dev/users/1", "{\"id\":1,\"name\":\"Alice\"}",
  )
  mock.stub_stream("https://api.kaguya.dev/chat/sse", [b"Hello, ", b"Kaguya!"])
  mock.install()
  assert_eq(@ui_net.active_transport_name(), "mock")

  let client = @ui_net.NetClient::new(base_url="https://api.kaguya.dev")
  let got : Ref[Result[MockUserDto, @ui_net.NetError]?] = Ref(None)
  let _ = client.get_json("/users/1", on_complete=fn(res) {
    got.val = Some(res)
  })
  // While deferred: async task counter must be 1
  assert_eq(pending.val, 1)
  assert_eq(got.val, None)
  let flushed = mock.flush_pending()
  assert_eq(flushed, 1)
  assert_eq(pending.val, 0)
  assert_eq(got.val, Some(Ok(MockUserDto::{ id: 1, name: "Alice", })))

  // SSE streaming via UiChannel[Bytes]
  let chunks : Array[Bytes] = []
  let done_called = Ref(false)
  let _ = @ui_net.fetch_stream(
    @ui_net.HttpRequest::get("https://api.kaguya.dev/chat/sse"),
    on_chunk=fn(b) { chunks.push(b) },
    on_done=fn(_) { done_called.val = true },
  )
  assert_eq(pending.val, 1)
  let _ = mock.flush_pending()
  assert_eq(pending.val, 0)
  assert_eq(done_called.val, true)
  assert_eq(chunks, [b"Hello, ", b"Kaguya!"])

  // CancelToken auto-aborts on ReactiveScope disposal
  let cancelled_res : Ref[Result[@ui_net.HttpResponse, @ui_net.NetError]?] = Ref(
    None,
  )
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_net.fetch(
      @ui_net.HttpRequest::get("https://api.kaguya.dev/users/1"),
      on_complete=fn(r) { cancelled_res.val = Some(r) },
    )
  })
  assert_eq(pending.val, 1)
  scope.dispose()
  assert_eq(pending.val, 0)
  assert_eq(cancelled_res.val, Some(Err(@ui_net.NetError::Cancelled)))
  let _ = mock.flush_pending()

  @ui_net.clear_net_transport()
  @ui_protocol.set_async_task_hooks(None, None)
}
