///|
/// Active native or mock WebView runtime backend detected lazily on first mount.
#derive(Eq, Debug)
pub(all) enum WebViewEngineKind {
  Mock
  WebView2
  WebKitGtk
  WKWebView
  Unavailable
}

///|
/// Configuration passed when lazily mounting a `webview(...)` surface.
#derive(Eq, Debug)
pub(all) struct WebViewConfig {
  url : String
  html : String
  allow_devtools : Bool
  transparent : Bool
  user_agent : String
}

///|
/// Construct a default `WebViewConfig`.
pub fn WebViewConfig::new(
  url~ : String = "",
  html~ : String = "",
  allow_devtools~ : Bool = false,
  transparent~ : Bool = false,
  user_agent~ : String = "",
) -> WebViewConfig {
  { url, html, allow_devtools, transparent, user_agent, }
}

///|
/// Pluggable WebView backend trait (strictly lazy-loaded on first `webview(...)` mount
/// so apps that do not mount or import `ui_webview` pay 0B binary delta and 0ms startup cost).
pub(open) trait WebViewBackend {
  fn engine_kind(Self) -> WebViewEngineKind
  fn is_runtime_loaded(Self) -> Bool
  fn ensure_loaded(Self) -> Bool
  fn mount(Self, @ui_protocol.NodeId, WebViewConfig) -> Int32
  fn navigate(Self, Int32, String) -> Bool
  fn set_html(Self, Int32, String) -> Bool
  fn eval_js(Self, Int32, String) -> String
  fn post_message(Self, Int32, String) -> Bool
  fn unmount(Self, Int32) -> Unit
}

///|
/// Imperative handle bound to a mounted `webview(...)` node for URL navigation,
/// HTML updates, JS evaluation, and bidirectional `postMessage` IPC.
pub struct WebViewHandle {
  mut backend : &WebViewBackend?
  mut handle_id : Int32
  mut mounted : Bool
  mut current_url : String
  mut current_html : String
  mut message_listener : (String) -> Unit
}

///|
/// Create an unbound `WebViewHandle` to pass into `webview(handle=...)`.
pub fn WebViewHandle::new() -> WebViewHandle {
  {
    backend: None,
    handle_id: 0,
    mounted: false,
    current_url: "",
    current_html: "",
    message_listener: fn(_) { () },
  }
}

///|
/// Return true while the underlying WebView host surface is mounted.
pub fn WebViewHandle::is_mounted(self : WebViewHandle) -> Bool {
  self.mounted
}

///|
/// Return the underlying engine kind (`Mock`, `WebView2`, `WebKitGtk`, `WKWebView`, or `Unavailable`).
pub fn WebViewHandle::engine_kind(self : WebViewHandle) -> WebViewEngineKind {
  match self.backend {
    Some(b) => b.engine_kind()
    None => WebViewEngineKind::Unavailable
  }
}

///|
/// Return the most recently navigated URL.
pub fn WebViewHandle::current_url(self : WebViewHandle) -> String {
  self.current_url
}

///|
/// Navigate the mounted WebView to `url`.
pub fn WebViewHandle::navigate(self : WebViewHandle, url : String) -> Bool {
  self.current_url = url
  match self.backend {
    Some(b) if self.mounted => b.navigate(self.handle_id, url)
    _ => false
  }
}

///|
/// Load inline HTML into the mounted WebView.
pub fn WebViewHandle::set_html(self : WebViewHandle, html : String) -> Bool {
  self.current_html = html
  match self.backend {
    Some(b) if self.mounted => b.set_html(self.handle_id, html)
    _ => false
  }
}

///|
/// Evaluate a JavaScript snippet inside the mounted WebView.
pub fn WebViewHandle::eval_js(self : WebViewHandle, script : String) -> String {
  match self.backend {
    Some(b) if self.mounted => b.eval_js(self.handle_id, script)
    _ => ""
  }
}

///|
/// Post a structured string/JSON message from MoonBit into the mounted WebView page.
pub fn WebViewHandle::post_message(
  self : WebViewHandle,
  message : String,
) -> Bool {
  match self.backend {
    Some(b) if self.mounted => b.post_message(self.handle_id, message)
    _ => false
  }
}

///|
/// Deliver an inbound message from JS (`window.ipc.postMessage`) into the registered MoonBit callback.
pub fn WebViewHandle::dispatch_inbound_message(
  self : WebViewHandle,
  message : String,
) -> Unit {
  (self.message_listener)(message)
}

///|
/// Deterministic headless `MockWebViewBackend` for windowless CI tests across all targets.
pub struct MockWebViewBackend {
  mut loaded : Bool
  mut next_id : Int32
  mounted_configs : Map[Int32, WebViewConfig]
  navigated_urls : Array[String]
  html_updates : Array[String]
  eval_scripts : Array[String]
  posted_messages : Array[String]
  unmounted_ids : Array[Int32]
}

///|
/// Construct a fresh unloaded `MockWebViewBackend` (`is_runtime_loaded() == false` until first mount).
pub fn MockWebViewBackend::new() -> MockWebViewBackend {
  {
    loaded: false,
    next_id: 1,
    mounted_configs: Map([]),
    navigated_urls: [],
    html_updates: [],
    eval_scripts: [],
    posted_messages: [],
    unmounted_ids: [],
  }
}

///|
/// Return the number of currently mounted mock WebView handles.
pub fn MockWebViewBackend::mounted_count(self : MockWebViewBackend) -> Int32 {
  self.mounted_configs.length()
}

///|
pub impl WebViewBackend for MockWebViewBackend with fn engine_kind(_self) {
  WebViewEngineKind::Mock
}

///|
pub impl WebViewBackend for MockWebViewBackend with fn is_runtime_loaded(self) {
  self.loaded
}

///|
pub impl WebViewBackend for MockWebViewBackend with fn ensure_loaded(self) {
  self.loaded = true
  true
}

///|
pub impl WebViewBackend for MockWebViewBackend with fn mount(
  self,
  _node_id,
  config,
) {
  let id = self.next_id
  self.next_id = self.next_id + 1
  self.mounted_configs[id] = config
  if config.url.length() > 0 {
    self.navigated_urls.push(config.url)
  }
  if config.html.length() > 0 {
    self.html_updates.push(config.html)
  }
  id
}

///|
pub impl WebViewBackend for MockWebViewBackend with fn navigate(
  self,
  handle_id,
  url,
) {
  if !self.mounted_configs.contains(handle_id) {
    return false
  }
  self.navigated_urls.push(url)
  true
}

///|
pub impl WebViewBackend for MockWebViewBackend with fn set_html(
  self,
  handle_id,
  html,
) {
  if !self.mounted_configs.contains(handle_id) {
    return false
  }
  self.html_updates.push(html)
  true
}

///|
pub impl WebViewBackend for MockWebViewBackend with fn eval_js(
  self,
  handle_id,
  script,
) {
  if !self.mounted_configs.contains(handle_id) {
    return ""
  }
  self.eval_scripts.push(script)
  "mock-eval:\{script}"
}

///|
pub impl WebViewBackend for MockWebViewBackend with fn post_message(
  self,
  handle_id,
  message,
) {
  if !self.mounted_configs.contains(handle_id) {
    return false
  }
  self.posted_messages.push(message)
  true
}

///|
pub impl WebViewBackend for MockWebViewBackend with fn unmount(self, handle_id) {
  self.mounted_configs.remove(handle_id)
  self.unmounted_ids.push(handle_id)
}

///|
priv struct DefaultWebViewRegistry {
  mut backend : &WebViewBackend?
}

///|
let default_registry : DefaultWebViewRegistry = { backend: None, }

///|
/// Register a process-wide default `WebViewBackend` (e.g. `NativeWebViewBackend::new()`).
/// Does NOT load the native WebView DLL/dylib until the first `webview(...)` node is mounted!
pub fn set_default_webview_backend(backend : &WebViewBackend) -> Unit {
  default_registry.backend = Some(backend)
}

///|
/// Clear the process-wide default `WebViewBackend`.
pub fn clear_default_webview_backend() -> Unit {
  default_registry.backend = None
}

///|
/// Declarative hybrid WebView host widget (`packages/ui_webview`, strictly optional & lazy-loaded).
/// Emits a layout placeholder node, lazily calls `backend.ensure_loaded()` ONLY on first mount,
/// and guarantees unmount cleanup via `@ui_reactive.on_cleanup`.
pub fn webview(
  url~ : String = "",
  html~ : String = "",
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Px(320.0),
  allow_devtools~ : Bool = false,
  transparent~ : Bool = false,
  user_agent~ : String = "",
  test_id? : String,
  handle? : WebViewHandle,
  backend? : &WebViewBackend,
  on_message~ : (String) -> Unit = fn(_) { () },
) -> @ui_dsl.Node {
  let node = @ui_dsl.column(width~, height~, test_id?, children=[])
  @ui_protocol.emit_set_semantics(node.id(), {
    role: Some(@ui_protocol.A11yRole::GenericContainer),
    label: Some(if url.length() > 0 { "WebView: \{url}" } else { "WebView" }),
    value: Some(url),
    description: Some("hybrid-webview"),
    state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
  })
  let resolved_backend : &WebViewBackend? = match backend {
    Some(b) => Some(b)
    None => default_registry.backend
  }
  let active_handle = match handle {
    Some(h) => h
    None => WebViewHandle::new()
  }
  active_handle.current_url = url
  active_handle.current_html = html
  active_handle.message_listener = on_message
  if resolved_backend is Some(b) {
    // Strictly lazy-load WebView runtime ONLY when a webview node actually mounts!
    let _ = b.ensure_loaded()
    let cfg = WebViewConfig::new(
      url~,
      html~,
      allow_devtools~,
      transparent~,
      user_agent~,
    )
    let hid = b.mount(node.id(), cfg)
    active_handle.backend = Some(b)
    active_handle.handle_id = hid
    active_handle.mounted = hid > 0
    @ui_reactive.on_cleanup(fn() {
      if active_handle.mounted {
        b.unmount(active_handle.handle_id)
        active_handle.mounted = false
        active_handle.handle_id = 0
      }
    })
  }
  node
}
