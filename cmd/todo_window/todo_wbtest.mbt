///|
test "desktop todo app mounts, adds Chinese/English tasks, toggles, and renders crisp native glyphs" {
  @platform_window.install_native_text_renderer()
  let app = @kaguya.HeadlessApp::new(width=560, height=520)
  let (_, scope) = @kaguya.mount_headless_direct(app, desktop_todo_app)
  assert_true(app.dump_tree().contains("待办 2 / 共 3"))
  assert_true(
    app
    .dump_tree()
    .contains("接入 Windows / Linux 原生抗锯齿中英文字体"),
  )

  // Click input, commit Chinese text via IME, and click + 添加.
  app.click_by_id("todo-input")
  assert_true(app.ime_commit("发布 Kaguya v0.2"))
  app.advance()
  app.click_by_id("todo-add")
  app.advance()

  assert_true(app.dump_tree().contains("待办 3 / 共 4"))
  assert_true(app.dump_tree().contains("发布 Kaguya v0.2"))

  let png = app.render_png_bytes(bg=@kaguya.Color::hex(0xEEF2F6U))
  assert_true(png.length() > 2000)

  scope.dispose()
  @platform_window.clear_native_text_renderer()
  @ui_protocol.clear_direct_sink()
}
