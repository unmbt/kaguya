///|
/// HTTP request method.
#derive(Eq, Debug)
pub(all) enum HttpMethod {
  Get
  Post
  Put
  Patch
  Delete
  Head
  Options
}

///|
/// Format an `HttpMethod` as its uppercase wire token.
pub fn HttpMethod::to_string(self : HttpMethod) -> String {
  match self {
    Get => "GET"
    Post => "POST"
    Put => "PUT"
    Patch => "PATCH"
    Delete => "DELETE"
    Head => "HEAD"
    Options => "OPTIONS"
  }
}

///|
/// Structured HTTP/HTTPS request descriptor shared across Native Release, Dev V8 bridge, and Headless mocks.
#derive(Eq, Debug)
pub(all) struct HttpRequest {
  http_method : HttpMethod
  url : String
  headers : Map[String, String]
  body : Bytes
  timeout_ms : Int32
}

///|
/// Construct a GET `HttpRequest`.
pub fn HttpRequest::get(
  url : String,
  headers~ : Map[String, String] = {},
  timeout_ms~ : Int32 = 30000,
) -> HttpRequest {
  { http_method: Get, url, headers, body: b"", timeout_ms, }
}

///|
/// Construct a POST `HttpRequest` with a UTF-8 JSON body and `Content-Type: application/json`.
pub fn HttpRequest::post_json(
  url : String,
  json_body : String,
  headers~ : Map[String, String] = {},
  timeout_ms~ : Int32 = 30000,
) -> HttpRequest {
  let merged = headers.copy()
  merged["Content-Type"] = "application/json"
  {
    http_method: Post,
    url,
    headers: merged,
    body: @utf8.encode(json_body),
    timeout_ms,
  }
}

///|
/// Return a copy of this request with an added/overridden header.
pub fn HttpRequest::with_header(
  self : HttpRequest,
  name : String,
  value : String,
) -> HttpRequest {
  let next = self.headers.copy()
  next[name] = value
  { ..self, headers: next, }
}

///|
/// Structured HTTP/HTTPS response payload.
#derive(Eq, Debug)
pub(all) struct HttpResponse {
  status : Int32
  headers : Map[String, String]
  body : Bytes
}

///|
/// Construct an `HttpResponse` from a status code and UTF-8 text body.
pub fn HttpResponse::text_response(
  status : Int32,
  body : String,
  headers~ : Map[String, String] = {},
) -> HttpResponse {
  { status, headers, body: @utf8.encode(body), }
}

///|
/// Return whether the HTTP status code is in the 2xx success range.
pub fn HttpResponse::is_ok(self : HttpResponse) -> Bool {
  self.status >= 200 && self.status < 300
}

///|
/// Decode the response body as UTF-8 text (returning empty string on invalid UTF-8).
pub fn HttpResponse::text(self : HttpResponse) -> String {
  @utf8.decode(self.body[:]) catch {
    _ => ""
  }
}

///|
/// Typed network error taxonomy.
#derive(Eq, Debug)
pub(all) enum NetError {
  Network(String)
  Timeout
  Cancelled
  HttpStatus(Int32, String)
  Decode(String)
  Unsupported(String)
}

///|
/// Cooperative cancellation token automatically aborting in-flight requests when cancelled
/// or when bound to a `ReactiveScope` via `bind_to_scope()`.
pub struct CancelToken {
  mut cancelled : Bool
  listeners : Array[() -> Unit]
}

///|
/// Create a fresh active `CancelToken`.
pub fn CancelToken::new() -> CancelToken {
  { cancelled: false, listeners: [], }
}

///|
/// Return whether cancellation has been requested.
pub fn CancelToken::is_cancelled(self : CancelToken) -> Bool {
  self.cancelled
}

///|
/// Register a callback invoked immediately if already cancelled, or once when `cancel()` is called.
pub fn CancelToken::on_cancel(self : CancelToken, cb : () -> Unit) -> Unit {
  if self.cancelled {
    cb()
  } else {
    self.listeners.push(cb)
  }
}

///|
/// Trigger cancellation and invoke all registered abort listeners once.
pub fn CancelToken::cancel(self : CancelToken) -> Unit {
  if self.cancelled {
    return
  }
  self.cancelled = true
  let cbs = self.listeners.copy()
  self.listeners.clear()
  for cb in cbs {
    cb()
  }
}

///|
/// Bind this cancellation token to the active `ReactiveScope` so unmounting automatically aborts it.
pub fn CancelToken::bind_to_scope(self : CancelToken) -> CancelToken {
  @ui_reactive.on_cleanup(fn() { self.cancel() })
  self
}

///|
/// WebSocket message event delivered on the UI main thread via `UiChannel[WsMessage]`.
#derive(Eq, Debug)
pub(all) enum WsMessage {
  Text(String)
  Binary(Bytes)
  Closed(Int32, String)
  Error(String)
}

///|
/// Handle to an active SSE / chunked byte stream delivering chunks via `UiChannel[Bytes]`.
pub struct StreamHandle {
  channel : @ui_reactive.UiChannel[Bytes]
  cancel_token : CancelToken
}

///|
/// Cancel and close the active stream.
pub fn StreamHandle::close(self : StreamHandle) -> Unit {
  self.cancel_token.cancel()
  self.channel.close()
}

///|
/// Handle to an active WebSocket connection.
pub(all) struct WsHandle {
  messages : @ui_reactive.UiChannel[WsMessage]
  send_text_fn : (String) -> Bool
  send_binary_fn : (Bytes) -> Bool
  close_fn : () -> Unit
}

///|
/// Send a UTF-8 text frame over the WebSocket.
pub fn WsHandle::send_text(self : WsHandle, text : String) -> Bool {
  (self.send_text_fn)(text)
}

///|
/// Send a binary frame over the WebSocket.
pub fn WsHandle::send_binary(self : WsHandle, data : Bytes) -> Bool {
  (self.send_binary_fn)(data)
}

///|
/// Close the WebSocket connection and its message channel.
pub fn WsHandle::close(self : WsHandle) -> Unit {
  (self.close_fn)()
  self.messages.close()
}

///|
/// Pluggable network transport backend (Native OS stack, Dev V8 host bridge, or Headless mock).
pub(all) struct NetTransport {
  name : String
  send : (HttpRequest, CancelToken, (Result[HttpResponse, NetError]) -> Unit) -> Unit
  open_stream : (
    HttpRequest,
    CancelToken,
    @ui_reactive.UiChannel[Bytes],
    (NetError?) -> Unit,
  ) -> Unit
  open_ws : (String, Map[String, String], @ui_reactive.UiChannel[WsMessage]) -> WsHandle
}

///|
priv struct NetRuntime {
  mut transport : NetTransport?
  interceptors : Array[(HttpRequest) -> HttpRequest]
}

///|
let net_runtime : NetRuntime = { transport: None, interceptors: [], }

///|
/// Install the active `NetTransport` backend (Native OS, Dev V8 bridge, or `MockNetTransport`).
pub fn set_net_transport(transport : NetTransport) -> Unit {
  net_runtime.transport = Some(transport)
}

///|
/// Clear the active `NetTransport` backend.
pub fn clear_net_transport() -> Unit {
  net_runtime.transport = None
}

///|
/// Return the name of the currently installed transport, or `"none"`.
pub fn active_transport_name() -> String {
  match net_runtime.transport {
    Some(t) => t.name
    None => "none"
  }
}

///|
/// Register a global request interceptor (e.g. injecting Authorization headers).
pub fn add_request_interceptor(
  interceptor : (HttpRequest) -> HttpRequest,
) -> Unit {
  net_runtime.interceptors.push(interceptor)
}

///|
/// Clear all registered global request interceptors.
pub fn clear_request_interceptors() -> Unit {
  net_runtime.interceptors.clear()
}

///|
fn apply_interceptors(
  req : HttpRequest,
  extra : Array[(HttpRequest) -> HttpRequest],
) -> HttpRequest {
  let mut cur = req
  for f in net_runtime.interceptors {
    cur = f(cur)
  }
  for f in extra {
    cur = f(cur)
  }
  cur
}

///|
/// Execute an asynchronous HTTP/HTTPS request via the active `NetTransport`.
/// Automatically reports in-flight status via `@ui_protocol.begin_async_task / end_async_task`
/// so `HeadlessApp` and `kaguya ctl --settle` deterministically await completion.
pub fn fetch(
  req : HttpRequest,
  cancel? : CancelToken,
  on_complete~ : (Result[HttpResponse, NetError]) -> Unit,
) -> CancelToken {
  let token = match cancel {
    Some(c) => c
    None => CancelToken::new().bind_to_scope()
  }
  let final_req = apply_interceptors(req, [])
  match net_runtime.transport {
    None => {
      on_complete(Err(NetError::Unsupported("No NetTransport installed")))
      token
    }
    Some(t) => {
      if token.is_cancelled() {
        on_complete(Err(NetError::Cancelled))
        return token
      }
      @ui_protocol.begin_async_task()
      let settled = Ref(false)
      let finish = fn(res : Result[HttpResponse, NetError]) {
        if settled.val {
          return
        }
        settled.val = true
        @ui_protocol.end_async_task()
        if token.is_cancelled() {
          on_complete(Err(NetError::Cancelled))
        } else {
          on_complete(res)
        }
      }
      token.on_cancel(fn() {
        if !settled.val {
          settled.val = true
          @ui_protocol.end_async_task()
          on_complete(Err(NetError::Cancelled))
        }
      })
      (t.send)(final_req, token, finish)
      token
    }
  }
}

///|
/// Open an SSE / chunked byte stream delivering chunks on the UI main thread via `UiChannel[Bytes]`.
/// Ideal for piping directly into `@ui_markdown.StreamingMarkdownState::append_chunk`.
pub fn fetch_stream(
  req : HttpRequest,
  cancel? : CancelToken,
  on_chunk~ : (Bytes) -> Unit,
  on_done~ : (NetError?) -> Unit = fn(_) {  },
) -> StreamHandle {
  let token = match cancel {
    Some(c) => c
    None => CancelToken::new().bind_to_scope()
  }
  let channel : @ui_reactive.UiChannel[Bytes] = @ui_reactive.use_channel(
    on_message=on_chunk,
  )
  let final_req = apply_interceptors(req, [])
  match net_runtime.transport {
    None => on_done(Some(NetError::Unsupported("No NetTransport installed")))
    Some(t) => {
      @ui_protocol.begin_async_task()
      let settled = Ref(false)
      let finish = fn(err : NetError?) {
        if settled.val {
          return
        }
        settled.val = true
        @ui_protocol.end_async_task()
        on_done(err)
      }
      token.on_cancel(fn() {
        if !settled.val {
          settled.val = true
          @ui_protocol.end_async_task()
          on_done(Some(NetError::Cancelled))
        }
      })
      (t.open_stream)(final_req, token, channel, finish)
    }
  }
  { channel, cancel_token: token, }
}

///|
/// Open a WebSocket connection delivering frames via `UiChannel[WsMessage]`.
pub fn connect_ws(
  url : String,
  headers~ : Map[String, String] = {},
  on_message~ : (WsMessage) -> Unit,
) -> WsHandle {
  let ch : @ui_reactive.UiChannel[WsMessage] = @ui_reactive.use_channel(
    on_message~,
  )
  match net_runtime.transport {
    Some(t) => (t.open_ws)(url, headers, ch)
    None => {
      let _ = ch.send(WsMessage::Error("No NetTransport installed"))
      {
        messages: ch,
        send_text_fn: fn(_) { false },
        send_binary_fn: fn(_) { false },
        close_fn: fn() {  },
      }
    }
  }
}

///|
/// Configurable API client with base URL, default headers, and typed JSON helpers
/// (pluggable transport adapter for `unmbt/ciallo` typed clients).
pub struct NetClient {
  base_url : String
  default_headers : Map[String, String]
  interceptors : Array[(HttpRequest) -> HttpRequest]
}

///|
/// Construct a `NetClient` targeting `base_url`.
pub fn NetClient::new(
  base_url~ : String = "",
  default_headers~ : Map[String, String] = {},
) -> NetClient {
  { base_url, default_headers, interceptors: [], }
}

///|
/// Attach a client-local request interceptor.
pub fn NetClient::add_interceptor(
  self : NetClient,
  interceptor : (HttpRequest) -> HttpRequest,
) -> Unit {
  self.interceptors.push(interceptor)
}

///|
fn NetClient::prepare(self : NetClient, req : HttpRequest) -> HttpRequest {
  let url = if self.base_url.length() > 0 &&
    !req.url.has_prefix("http://") &&
    !req.url.has_prefix("https://") {
    self.base_url + req.url
  } else {
    req.url
  }
  let merged = self.default_headers.copy()
  req.headers.each(fn(k, v) { merged[k] = v })
  apply_interceptors({ ..req, url, headers: merged, }, self.interceptors)
}

///|
/// Execute a typed GET request decoding the JSON response into `T : @json.FromJson`.
pub fn[T : @json.FromJson] NetClient::get_json(
  self : NetClient,
  path : String,
  cancel? : CancelToken,
  on_complete~ : (Result[T, NetError]) -> Unit,
) -> CancelToken {
  let req = self.prepare(HttpRequest::get(path))
  fetch(req, cancel?, on_complete=fn(res) {
    match res {
      Err(e) => on_complete(Err(e))
      Ok(resp) =>
        if !resp.is_ok() {
          on_complete(Err(NetError::HttpStatus(resp.status, resp.text())))
        } else {
          try {
            let parsed = @json.parse(resp.text())
            let decoded : T = @json.from_json(parsed)
            on_complete(Ok(decoded))
          } catch {
            e => on_complete(Err(NetError::Decode(e.to_string())))
          }
        }
    }
  })
}

///|
/// Execute a typed POST JSON request encoding `payload : ToJson` and decoding `R : @json.FromJson`.
pub fn[Req : ToJson, Res : @json.FromJson] NetClient::post_json(
  self : NetClient,
  path : String,
  payload : Req,
  cancel? : CancelToken,
  on_complete~ : (Result[Res, NetError]) -> Unit,
) -> CancelToken {
  let body_str = ToJson::to_json(payload).stringify()
  let req = self.prepare(HttpRequest::post_json(path, body_str))
  fetch(req, cancel?, on_complete=fn(res) {
    match res {
      Err(e) => on_complete(Err(e))
      Ok(resp) =>
        if !resp.is_ok() {
          on_complete(Err(NetError::HttpStatus(resp.status, resp.text())))
        } else {
          try {
            let parsed = @json.parse(resp.text())
            let decoded : Res = @json.from_json(parsed)
            on_complete(Ok(decoded))
          } catch {
            e => on_complete(Err(NetError::Decode(e.to_string())))
          }
        }
    }
  })
}

///|
/// Deterministic in-memory mock transport for Headless / CI tests (zero network I/O).
pub struct MockNetTransport {
  routes : Map[String, Result[HttpResponse, NetError]]
  stream_routes : Map[String, Array[Bytes]]
  requests : Array[HttpRequest]
  ws_sent_text : Array[String]
  defer_responses : Bool
  pending_completions : Array[() -> Unit]
}

///|
/// Create a fresh `MockNetTransport`.
pub fn MockNetTransport::new(
  defer_responses~ : Bool = false,
) -> MockNetTransport {
  {
    routes: {},
    stream_routes: {},
    requests: [],
    ws_sent_text: [],
    defer_responses,
    pending_completions: [],
  }
}

///|
/// Register a mock HTTP response for `url`.
pub fn MockNetTransport::stub_ok(
  self : MockNetTransport,
  url : String,
  body : String,
  status~ : Int32 = 200,
) -> Unit {
  self.routes[url] = Ok(HttpResponse::text_response(status, body))
}

///|
/// Register a mock HTTP error for `url`.
pub fn MockNetTransport::stub_error(
  self : MockNetTransport,
  url : String,
  err : NetError,
) -> Unit {
  self.routes[url] = Err(err)
}

///|
/// Register canned SSE / chunked byte chunks for `url`.
pub fn MockNetTransport::stub_stream(
  self : MockNetTransport,
  url : String,
  chunks : Array[Bytes],
) -> Unit {
  self.stream_routes[url] = chunks
}

///|
/// Flush all deferred mock completions (when `defer_responses=true`).
pub fn MockNetTransport::flush_pending(self : MockNetTransport) -> Int32 {
  let batch = self.pending_completions.copy()
  self.pending_completions.clear()
  for f in batch {
    f()
  }
  batch.length()
}

///|
/// Install this mock transport as the active global `NetTransport`.
pub fn MockNetTransport::install(self : MockNetTransport) -> Unit {
  set_net_transport({
    name: "mock",
    send: fn(req, _cancel, done) {
      self.requests.push(req)
      let resp = match self.routes.get(req.url) {
        Some(r) => r
        None => Err(NetError::HttpStatus(404, "Not Found: \{req.url}"))
      }
      if self.defer_responses {
        self.pending_completions.push(fn() { done(resp) })
      } else {
        done(resp)
      }
    },
    open_stream: fn(req, _cancel, ch, done) {
      self.requests.push(req)
      let chunks = match self.stream_routes.get(req.url) {
        Some(c) => c
        None => []
      }
      let deliver = fn() {
        for chunk in chunks {
          let _ = ch.send(chunk)
        }
        let _ = @ui_reactive.drain_ui_tasks()
        done(None)
      }
      if self.defer_responses {
        self.pending_completions.push(deliver)
      } else {
        deliver()
      }
    },
    open_ws: fn(_url, _headers, ch) {
      {
        messages: ch,
        send_text_fn: fn(txt) {
          self.ws_sent_text.push(txt)
          true
        },
        send_binary_fn: fn(_) { true },
        close_fn: fn() { let _ = ch.send(WsMessage::Closed(1000, "closed")) },
      }
    },
  })
}
