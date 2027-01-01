///|
/// JavaScript Dev Guest transport identifier.
fn transport_name() -> String {
  "js"
}

///|
/// Stream bytes through `globalThis.__UI_CMD_BUF__`, automatically chunking frames larger than
/// `buf.byteLength` and distinguishing mid-transaction staging (`commit=false`) from final commit (`commit=true`).
extern "js" fn js_flush_shared_buffer(
  bytes : Bytes,
  len : Int32,
  commit : Bool,
) -> Int32 =
  #|(bytes, len, commit) => {
  #|  const buf = globalThis.__UI_CMD_BUF__;
  #|  const flushChunk = globalThis.__host_flush_chunk;
  #|  const flush = globalThis.__host_flush;
  #|  if (!buf || (typeof flushChunk !== "function" && typeof flush !== "function")) return 0;
  #|  const cap = buf.byteLength;
  #|  if (typeof flushChunk !== "function") {
  #|    if (len > cap) return -1;
  #|    buf.set(bytes.subarray(0, len), 0);
  #|    return flush(len) | 0;
  #|  }
  #|  let offset = 0;
  #|  while (offset < len) {
  #|    const chunkLen = Math.min(cap, len - offset);
  #|    buf.set(bytes.subarray(offset, offset + chunkLen), 0);
  #|    const isLast = (offset + chunkLen) >= len;
  #|    const mode = isLast ? (commit ? 2 : 1) : 0;
  #|    const rc = flushChunk(chunkLen, mode) | 0;
  #|    if (rc < 0) return rc;
  #|    offset += chunkLen;
  #|  }
  #|  return 0;
  #|}

///|
/// Install `globalThis.__kaguya_dispatch(handler_id, evt_len, payload_id?, total_len?)` reading from
/// `globalThis.__UI_EVT_BUF__`, with automatic chunked pull for large events (> 16 KiB / > evtBuf capacity).
extern "js" fn js_install_dispatch(
  dispatcher : (UInt32, Bytes) -> Int32,
) -> Unit =
  #|(dispatcher) => {
  #|  globalThis.__kaguya_dispatch = (handlerId, evtLen, payloadId, totalLen) => {
  #|    const evtBuf = globalThis.__UI_EVT_BUF__;
  #|    if (!evtBuf) return -2;
  #|    if (evtLen < 0 && typeof globalThis.__host_pull_event_chunk === "function" && totalLen > 0) {
  #|      const out = new Uint8Array(totalLen);
  #|      let offset = 0;
  #|      while (offset < totalLen) {
  #|        const n = globalThis.__host_pull_event_chunk(payloadId | 0, offset | 0, evtBuf.byteLength | 0) | 0;
  #|        if (n <= 0) return -2;
  #|        out.set(evtBuf.subarray(0, n), offset);
  #|        offset += n;
  #|      }
  #|      return dispatcher(handlerId >>> 0, out) | 0;
  #|    }
  #|    if (evtLen < 0 || evtLen > evtBuf.byteLength) return -2;
  #|    const slice = evtBuf.slice(0, evtLen);
  #|    return dispatcher(handlerId >>> 0, slice) | 0;
  #|  };
  #|}

///|
/// Stage a binary command chunk through the V8 shared command buffer without committing an open transaction.
fn transport_submit_chunk(batch : Bytes) -> Int32 {
  js_flush_shared_buffer(batch, batch.length(), false)
}

///|
/// Submit a binary command batch through the V8 shared command buffer and commit.
fn transport_submit_batch(batch : Bytes) -> Int32 {
  js_flush_shared_buffer(batch, batch.length(), true)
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

///|
extern "js" fn js_local_datetime_packed() -> FixedArray[Int32] =
  #|() => { const d = new Date(); return [d.getFullYear() | 0, (d.getMonth() + 1) | 0, d.getDate() | 0, d.getHours() | 0, d.getMinutes() | 0, d.getSeconds() | 0]; }

///|
fn transport_local_datetime() -> (Int32, Int32, Int32, Int32, Int32, Int32) {
  let a = js_local_datetime_packed()
  (a[0], a[1], a[2], a[3], a[4], a[5])
}
