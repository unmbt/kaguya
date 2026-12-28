///|
/// JavaScript Dev Guest transport identifier.
fn transport_name() -> String {
  "js"
}

///|
/// Copy bytes into `globalThis.__UI_CMD_BUF__` and invoke `globalThis.__host_flush(len)` when present.
extern "js" fn js_flush_shared_buffer(bytes : Bytes, len : Int32) -> Int32 =
  #|(bytes, len) => {
  #|  const buf = globalThis.__UI_CMD_BUF__;
  #|  const flush = globalThis.__host_flush;
  #|  if (!buf || typeof flush !== "function") return 0;
  #|  if (len > buf.byteLength) return -1;
  #|  buf.set(bytes.subarray(0, len), 0);
  #|  return flush(len) | 0;
  #|}

///|
/// Install `globalThis.__kaguya_dispatch(handler_id, evt_len)` reading from `globalThis.__UI_EVT_BUF__`.
extern "js" fn js_install_dispatch(
  dispatcher : (UInt32, Bytes) -> Int32,
) -> Unit =
  #|(dispatcher) => {
  #|  globalThis.__kaguya_dispatch = (handlerId, evtLen) => {
  #|    const evtBuf = globalThis.__UI_EVT_BUF__;
  #|    if (!evtBuf || evtLen < 0 || evtLen > evtBuf.byteLength) return -2;
  #|    const slice = evtBuf.slice(0, evtLen);
  #|    return dispatcher(handlerId >>> 0, slice) | 0;
  #|  };
  #|}

///|
/// Submit a binary command batch through the V8 shared command buffer.
fn transport_submit_batch(batch : Bytes) -> Int32 {
  js_flush_shared_buffer(batch, batch.length())
}

///|
extern "js" fn js_shared_bridge_state(init_state : BridgeState) -> BridgeState =
  #|(initState) => {
  #|  if (!globalThis.__kaguya_bridge_state) {
  #|    globalThis.__kaguya_bridge_state = initState;
  #|  }
  #|  return globalThis.__kaguya_bridge_state;
  #|}

///|
fn transport_shared_bridge_state(init_state : BridgeState) -> BridgeState {
  js_shared_bridge_state(init_state)
}

///|
/// Register the reverse event dispatcher on the JS global object.
fn transport_install_event_bridge(
  dispatcher : (UInt32, Bytes) -> Int32,
) -> Unit {
  js_install_dispatch(dispatcher)
}
