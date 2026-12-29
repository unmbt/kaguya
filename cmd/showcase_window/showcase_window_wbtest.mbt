///|
test "showcase follows OS theme by default, allows manual override, and live-syncs in System mode" {
  let pref = @ui_reactive.use_signal("system")
  let sys_dark = @ui_reactive.use_signal(true)
  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())

  let app = @engine_core.HeadlessApp::new(width=820, height=640)
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    build_showcase_view(pref, sys_dark, theme)
  })
  let dispatcher = @engine_core.AutomationDispatcher::new(app)

  // Starts in System mode following OS Dark -> Dark tokens active.
  assert_eq(theme.peek().mode, @ui_dsl.ThemeMode::Dark)

  // OS changes from Dark -> Light while still in System mode -> automatically follows Light!
  sys_dark.set(false)
  app.advance()
  assert_eq(theme.peek().mode, @ui_dsl.ThemeMode::Light)

  // User clicks Dark Mode switch -> manually overrides to Dark ("dark").
  assert_true(
    dispatcher.act(
      @engine_core.AutomationTarget::TestId("dark-switch"),
      @engine_core.AutomationAct::Press,
    ).ok,
  )
  let _ = app.settle()
  assert_eq(pref.peek(), "dark")
  assert_eq(theme.peek().mode, @ui_dsl.ThemeMode::Dark)

  // OS changes again while manually overridden -> manual choice is preserved!
  sys_dark.set(false)
  app.advance()
  assert_eq(theme.peek().mode, @ui_dsl.ThemeMode::Dark)

  // Clicking "Follow System" radio returns to OS Light cleanly.
  assert_true(
    dispatcher.act(
      @engine_core.AutomationTarget::TestId("theme-pref-radio-system"),
      @engine_core.AutomationAct::Press,
    ).ok,
  )
  let _ = app.settle()
  assert_eq(pref.peek(), "system")
  assert_eq(theme.peek().mode, @ui_dsl.ThemeMode::Light)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
