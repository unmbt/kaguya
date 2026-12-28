///|
fn main {
  @ui_protocol.install_event_bridge()
  @ui_dsl.install_hmr_apply_hook()
  if !@ui_dsl.is_hmr_patch_mode() {
    let _ = @ui_reactive.with_scope(fn() { hmr_demo_app() })
    let _ = @ui_protocol.flush_frame()
  }
}
