///|
#borrow(method_utf8, url_utf8, headers_utf8, body)
extern "c" fn kaguya_net_http_request(
  method_utf8 : Bytes,
  url_utf8 : Bytes,
  headers_utf8 : Bytes,
  body : Bytes,
  timeout_ms : Int32,
) -> Bytes = "kaguya_net_http_request"

///|
extern "c" fn kaguya_net_is_available() -> Int32 = "kaguya_net_is_available"

///|
/// Return whether the zero-SDK OS-native HTTP/HTTPS transport is available on this host.
pub fn is_native_net_available() -> Bool {
  kaguya_net_is_available() != 0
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
fn decode_response_packet(
  pkt : Bytes,
) -> Result[@ui_net.HttpResponse, @ui_net.NetError] {
  if pkt.length() < 4 {
    return Err(@ui_net.NetError::Network("Malformed native response packet"))
  }
  let b0 = pkt[0].to_int()
  let b1 = pkt[1].to_int()
  let b2 = pkt[2].to_int()
  let b3 = pkt[3].to_int()
  let status : Int32 = b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
  let body_len = pkt.length() - 4
  let body = Bytes::makei(body_len, fn(i) { pkt[i + 4] })
  if status < 0 {
    let msg = @utf8.decode(body[:]) catch { _ => "Native HTTP error" }
    Err(@ui_net.NetError::Network(msg))
  } else {
    Ok({ status, headers: {}, body, })
  }
}

///|
/// Install the OS-native zero-SDK HTTP/HTTPS transport (WinHTTP on Windows) into `ui_net`.
pub fn install_native_net_transport() -> Unit {
  @ui_net.set_net_transport({
    name: "native",
    send: fn(req, cancel, done) {
      if cancel.is_cancelled() {
        done(Err(@ui_net.NetError::Cancelled))
        return
      }
      let pkt = kaguya_net_http_request(
        @utf8.encode(req.http_method.to_string()),
        @utf8.encode(req.url),
        encode_headers(req.headers),
        req.body,
        req.timeout_ms,
      )
      done(decode_response_packet(pkt))
    },
    open_stream: fn(req, cancel, ch, done) {
      if cancel.is_cancelled() {
        done(Some(@ui_net.NetError::Cancelled))
        return
      }
      let pkt = kaguya_net_http_request(
        @utf8.encode(req.http_method.to_string()),
        @utf8.encode(req.url),
        encode_headers(req.headers),
        req.body,
        req.timeout_ms,
      )
      match decode_response_packet(pkt) {
        Ok(resp) => {
          let _ = ch.send(resp.body)
          done(None)
        }
        Err(e) => done(Some(e))
      }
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
