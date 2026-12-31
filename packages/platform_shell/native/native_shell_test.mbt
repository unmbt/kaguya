///|
test "native platform_shell installs cleanly, probes capabilities, and manages menu/tray/hotkey lifecycle" {
  @native.install_native_shell()
  let caps = @platform_shell.shell_capabilities()
  assert_true(caps.backend_name.length() > 0 && caps.backend_name != "none")
  assert_true(caps.menus)
  assert_true(caps.open_url)
  assert_eq(@platform_shell.open_external_url("file:///etc/passwd"), false)
  assert_eq(@platform_shell.open_external_url("javascript:alert(1)"), false)
  assert_eq(@platform_shell.open_external_url(""), false)

  assert_true(
    @platform_shell.set_app_menu([
      @platform_shell.MenuItem::submenu("app", "Kaguya", [
        @platform_shell.MenuItem::action("app.about", "About Kaguya"),
      ]),
    ]),
  )
  assert_true(
    @platform_shell.upsert_tray(
      @platform_shell.TrayConfig::new(
        "kgy-tray",
        title="Kaguya",
        tooltip="Ready",
      ),
    ),
  )
  assert_true(@platform_shell.remove_tray("kgy-tray"))
  assert_eq(@platform_shell.remove_tray("kgy-tray"), false)

  // Register an unused Ctrl+Alt+Shift+F11 hotkey and immediately release it cleanly.
  let hk = @platform_shell.HotkeySpec::new(
    "kgy-test-hk",
    modifiers=@platform_shell.HOTKEY_MOD_CTRL |
      @platform_shell.HOTKEY_MOD_ALT |
      @platform_shell.HOTKEY_MOD_SHIFT,
    key_code=0x7AU,
  )
  if @platform_shell.register_global_hotkey(hk) {
    assert_true(@platform_shell.unregister_global_hotkey("kgy-test-hk"))
  }
  assert_eq(@platform_shell.poll_shell_event(), None)
  @native.clear_native_shell()
}
