///|
test "NativeWebViewBackend stays unloaded until mount and handles lifecycle safely without crashing" {
  let backend : &@ui_webview.WebViewBackend = @native.NativeWebViewBackend::new()
  // Zero eager DLL/dylib load on construction!
  assert_eq(backend.is_runtime_loaded(), false)

  let hid = backend.mount(
    @ui_protocol.NodeId::new(10U),
    @ui_webview.WebViewConfig::new(url="https://example.com"),
  )
  assert_true(hid > 0)
  assert_eq(backend.is_runtime_loaded(), true)
  assert_true(backend.navigate(hid, "https://example.com/2"))
  assert_true(backend.set_html(hid, "<p>ok</p>"))
  assert_eq(backend.eval_js(hid, "document.title"), "ok")
  assert_true(backend.post_message(hid, "hello"))
  backend.unmount(hid)
  assert_eq(backend.navigate(hid, "https://after-unmount"), false)
}
