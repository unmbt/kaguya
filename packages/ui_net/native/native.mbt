///|
extern "c" fn kaguya_net_set_wake_handle(wake_os_handle : Int64) -> Unit = "kaguya_net_set_wake_handle"

///|
#borrow(method_utf8, url_utf8, headers_utf8, body_bytes)
extern "c" fn kaguya_net_http_start(
  req_id : Int32,
  method_utf8 : Bytes,
  url_utf8 : Bytes,
  headers_utf8 : Bytes,
  body_bytes : Bytes,
  timeout_ms : Int32,
) -> Int32 = "kaguya_net_http_start"

///|
extern "c" fn kaguya_net_http_cancel(req_id : Int32) -> Unit = "kaguya_net_http_cancel"

///|
extern "c" fn kaguya_net_poll_completion() -> Bytes = "kaguya_net_poll_completion"

///|
extern "c" fn kaguya_net_is_available() -> Int32 = "kaguya_net_is_available"

///|
priv struct NativeNetState {
  mut next_req_id : Int32
  pending : Map[Int32, (Result[@ui_net.HttpResponse, @ui_net.NetError]) -> Unit]
}

///|
let native_net_state : NativeNetState = { next_req_id: 1, pending: Map([]), }

///|
/// Return whether the zero-SDK OS-native HTTP/HTTPS transport is available on this host
/// (WinHTTP on Windows, runtime-loaded `libcurl` on Linux/macOS).
pub fn is_native_net_available() -> Bool {
  kaguya_net_is_available() != 0
}

///|
/// Register the platform window event-loop wake handle (`HANDLE` on Windows,
/// `eventfd` on Linux, pipe write-end fd on macOS) so background HTTP completions
/// immediately wake the UI thread with 0ms polling delay.
pub fn set_native_net_wake_handle(handle : Int64) -> Unit {
  kaguya_net_set_wake_handle(handle)
}

///|
fn encode_headers(headers : Map[String, String]) -> Bytes {
  let sb = StringBuilder()
  headers.each(fn(k, v) {
    sb.write_string(k)
    sb.write_string(": ")
    sb.write_string(v)
    sb.write_string("\r\n")
  })
  @utf8.encode(sb.to_string())
}

///|
fn read_i32_le(pkt : Bytes, off : Int32) -> Int32 {
  let b0 = pkt[off].to_int()
  let b1 = pkt[off + 1].to_int()
  let b2 = pkt[off + 2].to_int()
  let b3 = pkt[off + 3].to_int()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn decode_completion_packet(
  pkt : Bytes,
) -> (Int32, Result[@ui_net.HttpResponse, @ui_net.NetError])? {
  if pkt.length() < 8 {
    return None
  }
  let req_id = read_i32_le(pkt, 0)
  let status = read_i32_le(pkt, 4)
  let body_len = pkt.length() - 8
  let body = Bytes::makei(body_len, fn(i) { pkt[i + 8] })
  let result : Result[@ui_net.HttpResponse, @ui_net.NetError] = if status == -3 {
    Err(@ui_net.NetError::Timeout)
  } else if status == -2 {
    let msg = @utf8.decode(body[:]) catch { _ => "Native HTTP unsupported" }
    Err(@ui_net.NetError::Unsupported(msg))
  } else if status < 0 {
    let msg = @utf8.decode(body[:]) catch { _ => "Native HTTP error" }
    Err(@ui_net.NetError::Network(msg))
  } else {
    Ok({ status, headers: {}, body, })
  }
  Some((req_id, result))
}

///|
/// Non-blocking main-thread drain of completed background native HTTP requests.
/// Invokes pending completion callbacks inside a single `@ui_reactive.batch` pass
/// and returns the number of drained completions.
pub fn poll_native_net() -> Int32 {
  let ready : Array[
    (
      (Result[@ui_net.HttpResponse, @ui_net.NetError]) -> Unit,
      Result[@ui_net.HttpResponse, @ui_net.NetError],
    ),
  ] = []
  for ;; {
    let pkt = kaguya_net_poll_completion()
    if pkt.length() == 0 {
      break
    }
    match decode_completion_packet(pkt) {
      Some((req_id, res)) =>
        match native_net_state.pending.get(req_id) {
          Some(cb) => {
            native_net_state.pending.remove(req_id)
            ready.push((cb, res))
          }
          None => ()
        }
      None => ()
    }
  }
  if ready.length() > 0 {
    @ui_reactive.batch(fn() {
      for item in ready {
        (item.0)(item.1)
      }
    })
  }
  ready.length()
}

///|
fn enqueue_native_request(
  req : @ui_net.HttpRequest,
  cancel : @ui_net.CancelToken,
  done : (Result[@ui_net.HttpResponse, @ui_net.NetError]) -> Unit,
) -> Unit {
  if cancel.is_cancelled() {
    done(Err(@ui_net.NetError::Cancelled))
    return
  }
  let req_id = native_net_state.next_req_id
  native_net_state.next_req_id = if req_id >= 0x7FFFFFFE {
    1
  } else {
    req_id + 1
  }
  native_net_state.pending[req_id] = done
  cancel.on_cancel(fn() {
    native_net_state.pending.remove(req_id)
    kaguya_net_http_cancel(req_id)
  })
  let started = kaguya_net_http_start(
    req_id,
    @utf8.encode(req.http_method.to_string()),
    @utf8.encode(req.url),
    encode_headers(req.headers),
    req.body,
    req.timeout_ms,
  )
  if started == 0 {
    native_net_state.pending.remove(req_id)
    done(
      Err(@ui_net.NetError::Network("Failed to enqueue native HTTP request")),
    )
  }
}

///|
/// Install the non-blocking OS-native HTTP/HTTPS transport (4-worker C thread pool
/// backed by WinHTTP on Windows and runtime-loaded `libcurl` on Linux/macOS) into
/// `ui_net` and register `poll_native_net` with `@ui_reactive.register_ui_poller`.
pub fn install_native_net_transport() -> Unit {
  @ui_reactive.register_ui_poller("ui_net_native", poll_native_net)
  @ui_net.set_net_transport({
    name: "native",
    send: fn(req, cancel, done) { enqueue_native_request(req, cancel, done) },
    open_stream: fn(req, cancel, ch, done) {
      enqueue_native_request(req, cancel, fn(res) {
        match res {
          Ok(resp) => {
            let _ = ch.send(resp.body)
            let _ = @ui_reactive.drain_ui_tasks()
            done(None)
          }
          Err(e) => done(Some(e))
        }
      })
    },
    open_ws: fn(_url, _headers, ch) {
      let _ = ch.send(
        @ui_net.WsMessage::Error(
          "Native WebSocket transport pending OS backend",
        ),
      )
      {
        messages: ch,
        send_text_fn: fn(_) { false },
        send_binary_fn: fn(_) { false },
        close_fn: fn() {  },
      }
    },
  })
}
