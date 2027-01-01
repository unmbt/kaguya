///|
/// Native transport identifier.
fn transport_name() -> String {
  "native"
}

///|
/// Stage a binary chunk on the native target when no custom sink is attached.
fn transport_submit_chunk(_batch : Bytes) -> Int32 {
  0
}

///|
/// Submit a binary batch on the native target when no custom sink is attached.
fn transport_submit_batch(_batch : Bytes) -> Int32 {
  0
}

///|
fn transport_shared_bridge_state(init_state : BridgeState) -> BridgeState {
  init_state
}

///|
/// No-op on native targets where events dispatch directly in-process.
fn transport_install_event_bridge(
  _dispatcher : (UInt32, Bytes) -> Int32,
) -> Unit {
  ()
}

///|
fn transport_local_datetime() -> (Int32, Int32, Int32, Int32, Int32, Int32) {
  (2026, 1, 1, 9, 0, 0)
}
