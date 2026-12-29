///|
test "ui_webview lazy-loads only on mount, supports navigate/eval/postMessage, and unmounts on ReactiveScope dispose" {
  let app = @engine_core.HeadlessApp::new(width=640, height=480)
  @ui_protocol.reset_bridge()
  @ui_protocol.set_direct_sink(fn(cmd) { app.apply_command(cmd) })

  let mock = @ui_webview.MockWebViewBackend::new()
  // Strictly NOT loaded before any webview node is mounted!
  assert_eq(@ui_webview.WebViewBackend::is_runtime_loaded(mock), false)
  assert_eq(mock.mounted_count(), 0)

  let handle = @ui_webview.WebViewHandle::new()
  let received : Array[String] = []
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_webview.webview(
      url="https://kaguya.local/docs",
      test_id="docs-webview",
      handle~,
      backend=mock,
      on_message=fn(msg) { received.push(msg) },
    )
  })
  app.advance()

  // Lazily loaded upon first mount
  assert_eq(@ui_webview.WebViewBackend::is_runtime_loaded(mock), true)
  assert_eq(mock.mounted_count(), 1)
  assert_eq(handle.is_mounted(), true)
  assert_eq(handle.engine_kind(), @ui_webview.WebViewEngineKind::Mock)
  assert_eq(handle.current_url(), "https://kaguya.local/docs")

  // Navigate, inject HTML, evaluate JS, and exchange messages
  assert_true(handle.navigate("https://kaguya.local/api"))
  assert_eq(handle.current_url(), "https://kaguya.local/api")
  assert_true(handle.set_html("<h1>Hello Kaguya</h1>"))
  assert_eq(handle.eval_js("1 + 1"), "mock-eval:1 + 1")
  assert_true(handle.post_message("{\"type\":\"ping\"}"))
  handle.dispatch_inbound_message("{\"type\":\"pong\"}")
  assert_eq(received, ["{\"type\":\"pong\"}"])
  assert_eq(mock.navigated_urls, [
    "https://kaguya.local/docs", "https://kaguya.local/api",
  ])
  assert_eq(mock.posted_messages, ["{\"type\":\"ping\"}"])

  // Verify semantic tree projects the webview container
  assert_true(app.a11y_tree().find_by_test_id("docs-webview") is Some(_))

  // Disposing ReactiveScope cleanly unmounts the webview handle!
  scope.dispose()
  assert_eq(handle.is_mounted(), false)
  assert_eq(mock.mounted_count(), 0)
  assert_eq(mock.unmounted_ids.length(), 1)

  @ui_protocol.clear_direct_sink()
}
