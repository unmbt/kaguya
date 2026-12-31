///|
test "ui_net/native installs non-blocking transport, registers poller, and handles invalid URL + cancel cleanly" {
  @native.install_native_net_transport()
  assert_eq(@ui_net.active_transport_name(), "native")
  assert_eq(@native.poll_native_net(), 0)
  @native.set_native_net_wake_handle(0L)

  // Cancellation before completion must cleanly settle with Cancelled without blocking.
  let cancel = @ui_net.CancelToken::new()
  let cancelled_res : Ref[Result[@ui_net.HttpResponse, @ui_net.NetError]?] = Ref(
    None,
  )
  let _ = @ui_net.fetch(
    @ui_net.HttpRequest::get("not-a-valid-url://bad", timeout_ms=500),
    cancel~,
    on_complete=fn(res) { cancelled_res.val = Some(res) },
  )
  cancel.cancel()
  assert_eq(cancelled_res.val, Some(Err(@ui_net.NetError::Cancelled)))

  // Non-blocking error completion for invalid URL drains cleanly via poll_native_net / drain_ui_tasks.
  let err_res : Ref[Result[@ui_net.HttpResponse, @ui_net.NetError]?] = Ref(None)
  let _ = @ui_net.fetch(
    @ui_net.HttpRequest::get("invalid-scheme-url", timeout_ms=500),
    on_complete=fn(res) { err_res.val = Some(res) },
  )
  // Wait briefly by polling until worker returns invalid-url error (fast, local, zero network).
  let mut attempts = 0
  while err_res.val is None && attempts < 200000 {
    let _ = @ui_reactive.drain_ui_tasks()
    attempts = attempts + 1
  }
  assert_true(err_res.val is Some(Err(_)))

  @ui_net.clear_net_transport()
  @ui_reactive.unregister_ui_poller("ui_net_native")
}
