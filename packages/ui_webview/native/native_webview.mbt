///|
extern "c" fn c_wv_is_loaded() -> Int32 = "kaguya_webview_is_loaded"

///|
extern "c" fn c_wv_engine_kind() -> Int32 = "kaguya_webview_engine_kind"

///|
extern "c" fn c_wv_ensure_loaded() -> Int32 = "kaguya_webview_ensure_loaded"

///|
#borrow(url, html)
extern "c" fn c_wv_mount(node_id : UInt32, url : Bytes, html : Bytes) -> Int32 = "kaguya_webview_mount"

///|
#borrow(url)
extern "c" fn c_wv_navigate(handle_id : Int32, url : Bytes) -> Int32 = "kaguya_webview_navigate"

///|
#borrow(html)
extern "c" fn c_wv_set_html(handle_id : Int32, html : Bytes) -> Int32 = "kaguya_webview_set_html"

///|
#borrow(script)
extern "c" fn c_wv_eval_js(handle_id : Int32, script : Bytes) -> Bytes = "kaguya_webview_eval_js"

///|
#borrow(msg)
extern "c" fn c_wv_post_message(handle_id : Int32, msg : Bytes) -> Int32 = "kaguya_webview_post_message"

///|
extern "c" fn c_wv_unmount(handle_id : Int32) -> Unit = "kaguya_webview_unmount"

///|
/// Lazy-loaded native WebView backend dynamically probing WebView2 (Windows),
/// WKWebView (macOS), or WebKitGTK (Linux) only when the first `webview(...)` mounts.
pub(all) struct NativeWebViewBackend {
  label : String
}

///|
/// Construct a `NativeWebViewBackend` without eagerly loading any OS WebView library.
pub fn NativeWebViewBackend::new() -> NativeWebViewBackend {
  { label: "native-webview", }
}

///|
pub impl @ui_webview.WebViewBackend for NativeWebViewBackend with fn engine_kind(
  _self,
) {
  match c_wv_engine_kind() {
    1 => @ui_webview.WebViewEngineKind::WebView2
    2 => @ui_webview.WebViewEngineKind::WebKitGtk
    3 => @ui_webview.WebViewEngineKind::WKWebView
    _ => @ui_webview.WebViewEngineKind::Unavailable
  }
}

///|
pub impl @ui_webview.WebViewBackend for NativeWebViewBackend with fn is_runtime_loaded(
  _self,
) {
  c_wv_is_loaded() != 0
}

///|
pub impl @ui_webview.WebViewBackend for NativeWebViewBackend with fn ensure_loaded(
  _self,
) {
  c_wv_ensure_loaded() != 0
}

///|
pub impl @ui_webview.WebViewBackend for NativeWebViewBackend with fn mount(
  _self,
  node_id,
  config,
) {
  c_wv_mount(node_id.value, @utf8.encode(config.url), @utf8.encode(config.html))
}

///|
pub impl @ui_webview.WebViewBackend for NativeWebViewBackend with fn navigate(
  _self,
  handle_id,
  url,
) {
  c_wv_navigate(handle_id, @utf8.encode(url)) != 0
}

///|
pub impl @ui_webview.WebViewBackend for NativeWebViewBackend with fn set_html(
  _self,
  handle_id,
  html,
) {
  c_wv_set_html(handle_id, @utf8.encode(html)) != 0
}

///|
pub impl @ui_webview.WebViewBackend for NativeWebViewBackend with fn eval_js(
  _self,
  handle_id,
  script,
) {
  let raw = c_wv_eval_js(handle_id, @utf8.encode(script))
  if raw.length() == 0 {
    ""
  } else {
    @utf8.decode(raw[:]) catch {
      _ => ""
    }
  }
}

///|
pub impl @ui_webview.WebViewBackend for NativeWebViewBackend with fn post_message(
  _self,
  handle_id,
  message,
) {
  c_wv_post_message(handle_id, @utf8.encode(message)) != 0
}

///|
pub impl @ui_webview.WebViewBackend for NativeWebViewBackend with fn unmount(
  _self,
  handle_id,
) {
  c_wv_unmount(handle_id)
}
