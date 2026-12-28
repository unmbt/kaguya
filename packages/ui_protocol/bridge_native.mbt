///|
/// Native transport identifier.
fn transport_name() -> String {
  "native"
}

///|
/// Submit a binary batch on the native target when no custom sink is attached.
fn transport_submit_batch(_batch : Bytes) -> Int32 {
  0
}

///|
/// No-op on native targets where events dispatch directly in-process.
fn transport_install_event_bridge(
  _dispatcher : (UInt32, Bytes) -> Int32,
) -> Unit {
  ()
}
