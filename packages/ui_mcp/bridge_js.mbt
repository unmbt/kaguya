///|
extern "js" fn js_install_mcp_dispatch(handler : (String) -> String) -> Unit =
  #| (fn) => {
  #|   globalThis.__kaguya_mcp_dispatch = (line) => fn(line);
  #| }

///|
/// On the JS target (running inside V8 `kaguya_dev`), expose the Guest's Tier 1 MCP `Server`
/// on `globalThis.__kaguya_mcp_dispatch` so the Dev Host merges Guest business tools with `dev_*` tools.
fn register_guest_mcp_bridge(srv : Server) -> Unit {
  js_install_mcp_dispatch(fn(line) {
    match srv.handle_jsonrpc_line(line) {
      Some(resp) => resp
      None => ""
    }
  })
}
