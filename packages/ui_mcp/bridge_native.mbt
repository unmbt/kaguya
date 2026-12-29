///|
/// Native target no-op for JS Guest bridge registration (Native runs `Server` directly in-process).
fn register_guest_mcp_bridge(_srv : Server) -> Unit {
  ()
}
