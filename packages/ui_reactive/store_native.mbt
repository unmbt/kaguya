///|
/// Target-isolated state store backend name for native release execution.
fn state_store_backend() -> String {
  "native-memory"
}

///|
fn target_store_is_external() -> Bool {
  false
}

///|
fn target_state_get(
  _instance_path : String,
  _slot_key : String,
  _type_tag : String,
) -> StateLookup {
  StateLookup::Miss
}

///|
fn target_state_set(
  _instance_path : String,
  _slot_key : String,
  _type_tag : String,
  _payload : Bytes,
) -> Unit {
  ()
}

///|
fn target_state_remove(_instance_path : String, _slot_key : String) -> Unit {
  ()
}

///|
fn target_default_diagnostics_enabled() -> Bool {
  false
}

///|
fn target_report_diagnostic(_msg : String) -> Unit {
  ()
}

///|
fn target_default_trace_enabled() -> Bool {
  false
}

///|
fn target_report_signal_trace(
  _label : String,
  _instance_path : String,
  _source_loc : String,
  _effects_ran : Int32,
) -> Unit {
  ()
}
