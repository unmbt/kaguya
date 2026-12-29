///|
/// Target-isolated state store backend name for JS dev execution.
fn state_store_backend() -> String {
  "js-host-externalized"
}

///|
extern "js" fn js_has_host_state_op() -> Bool =
  #|() => typeof globalThis.__host_state_op === "function" && !!globalThis.__UI_EVT_BUF__

///|
extern "js" fn js_host_state_call(
  op : Int32,
  req : Bytes,
  req_len : Int32,
) -> Int32 =
  #|(op, req, reqLen) => {
  #|  const buf = globalThis.__UI_EVT_BUF__;
  #|  const fnOp = globalThis.__host_state_op;
  #|  if (!buf || typeof fnOp !== "function") return -1;
  #|  if (reqLen > buf.byteLength) return -3;
  #|  buf.set(req.subarray(0, reqLen), 0);
  #|  return fnOp(op | 0, reqLen | 0) | 0;
  #|}

///|
extern "js" fn js_read_evt_buf(len : Int32) -> Bytes =
  #|(len) => {
  #|  const buf = globalThis.__UI_EVT_BUF__;
  #|  if (!buf || len <= 0) return new Uint8Array(0);
  #|  return buf.slice(0, len);
  #|}

///|
fn target_store_is_external() -> Bool {
  js_has_host_state_op()
}

///|
fn target_state_get(
  instance_path : String,
  slot_key : String,
  type_tag : String,
) -> StateLookup {
  if !js_has_host_state_op() {
    return StateLookup::Miss
  }
  let req = encode_state_get_request(instance_path, slot_key, type_tag)
  let rc = js_host_state_call(STATE_OP_GET, req, req.length())
  if rc >= 0 {
    StateLookup::Hit(js_read_evt_buf(rc))
  } else if rc == -2 {
    StateLookup::TypeMismatch
  } else {
    StateLookup::Miss
  }
}

///|
fn target_state_set(
  instance_path : String,
  slot_key : String,
  type_tag : String,
  payload : Bytes,
) -> Unit {
  if !js_has_host_state_op() {
    return
  }
  let req = encode_state_set_request(instance_path, slot_key, type_tag, payload)
  let _ = js_host_state_call(STATE_OP_SET, req, req.length())
}

///|
fn target_state_remove(instance_path : String, slot_key : String) -> Unit {
  if !js_has_host_state_op() {
    return
  }
  let req = encode_state_remove_request(instance_path, slot_key)
  let _ = js_host_state_call(STATE_OP_REMOVE, req, req.length())
}

///|
extern "js" fn js_default_diagnostics_enabled() -> Bool =
  #|() => globalThis.__kaguya_dev_diagnostics === true

///|
extern "js" fn js_report_diagnostic(msg : String) -> Unit =
  #|(msg) => {
  #|  if (typeof globalThis.__host_reactive_diagnostic === "function") {
  #|    globalThis.__host_reactive_diagnostic(msg);
  #|  }
  #|}

///|
fn target_default_diagnostics_enabled() -> Bool {
  js_default_diagnostics_enabled()
}

///|
fn target_report_diagnostic(msg : String) -> Unit {
  js_report_diagnostic(msg)
}

///|
extern "js" fn js_default_trace_enabled() -> Bool =
  #|() => globalThis.__kaguya_trace_enabled === true

///|
extern "js" fn js_report_signal_trace(
  label : String,
  instance_path : String,
  source_loc : String,
  effects_ran : Int32,
) -> Unit =
  #|(label, path, loc, effectsRan) => {
  #|  if (typeof globalThis.__host_signal_trace === "function") {
  #|    globalThis.__host_signal_trace(label, path, loc, effectsRan | 0);
  #|  }
  #|}

///|
fn target_default_trace_enabled() -> Bool {
  js_default_trace_enabled()
}

///|
fn target_report_signal_trace(
  label : String,
  instance_path : String,
  source_loc : String,
  effects_ran : Int32,
) -> Unit {
  js_report_signal_trace(label, instance_path, source_loc, effects_ran)
}
