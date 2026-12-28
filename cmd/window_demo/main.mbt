///|
/// Native desktop interactive window demo running Kaguya's pure MoonBit Counter app
/// via `packages/platform_window` with zero V8 dependency.
fn main {
  @platform_window.install_native_text_renderer()
  let app = @kaguya.HeadlessApp::new(width=480, height=320)
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @demo_apps.counter_app()
  })
  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Kaguya Counter — Native (\{@platform_window.platform_backend_name()})",
      width=480,
      height=320,
      headless=false,
    ),
  )
  let info = win.renderer_info()
  println(
    "[kaguya] platform=\{@platform_window.platform_backend_name()} renderer=\{info.backend_name} gpu=\{info.is_gpu_accelerated} adapter=\"\{info.gpu_adapter}\"",
  )
  win.run_loop(app)
  scope.dispose()
  @platform_window.clear_native_text_renderer()
  @ui_protocol.clear_direct_sink()
}
