///|
/// Native headless demonstration entry point running the pure MoonBit Counter app
/// with zero V8 dependency.
fn main {
  let app = @kaguya.HeadlessApp::new(width=400, height=300)
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @demo_apps.counter_app()
  })
  app.click_by_id("btn-inc") catch {
    _ => ()
  }
  app.advance()
  let png = app.render_png_bytes()
  println(app.dump_tree())
  println("PNG bytes: \{png.length()}")
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
