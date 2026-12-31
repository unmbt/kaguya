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

///|
test "parse_file_dialog_output splits single, multi-file, CRLF, and empty native dialog responses" {
  assert_eq(
    @native.parse_file_dialog_output(Bytes::make(0, b'\x00')),
    @platform_shell.FileDialogResult::Cancelled,
  )
  assert_eq(
    @native.parse_file_dialog_output(b"\r\n\n"),
    @platform_shell.FileDialogResult::Cancelled,
  )
  assert_eq(
    @native.parse_file_dialog_output(b"C:\\Users\\demo\\a.png"),
    @platform_shell.FileDialogResult::Selected(["C:\\Users\\demo\\a.png"]),
  )
  assert_eq(
    @native.parse_file_dialog_output(
      b"C:\\Users\\demo\\a.png\r\nC:\\Users\\demo\\b.jpg\n\n/tmp/c.svg\n",
    ),
    @platform_shell.FileDialogResult::Selected([
      "C:\\Users\\demo\\a.png", "C:\\Users\\demo\\b.jpg", "/tmp/c.svg",
    ]),
  )
}

///|
test "native FileIoBackend reads, writes, stats, and cleans up binary, empty, and Unicode temp files" {
  @native.install_native_shell()
  let temp_dir = @native.native_temp_dir()
  assert_true(temp_dir.length() > 0)
  let join_path = fn(name : String) -> String {
    if temp_dir.has_suffix("/") || temp_dir.has_suffix("\\") {
      temp_dir + name
    } else {
      temp_dir + "/" + name
    }
  }

  let bin_path = join_path("kaguya_native_shell_io_test.bin")
  let empty_path = join_path("kaguya_native_shell_io_empty.bin")
  let unicode_path = join_path("kaguya_native_shell_测试.txt")

  // Binary round-trip including NUL and high bytes
  let payload = b"\x00Kaguya\x01\x7F\x80\xFF"
  assert_true(@platform_shell.write_file_bytes(bin_path, payload))
  assert_eq(
    @platform_shell.file_size(bin_path),
    Some(payload.length().to_int64()),
  )
  assert_eq(@platform_shell.read_file_bytes(bin_path), Some(payload))

  // Empty 0-byte file must be distinguished from missing/unreadable file
  let empty_bytes = Bytes::make(0, b'\x00')
  assert_true(@platform_shell.write_file_bytes(empty_path, empty_bytes))
  assert_eq(@platform_shell.file_size(empty_path), Some(0L))
  assert_eq(@platform_shell.read_file_bytes(empty_path), Some(empty_bytes))

  // Unicode path & UTF-8 text round-trip
  let unicode_text = "Kaguya Studio 原生文件读写测试"
  assert_true(@platform_shell.write_file_text(unicode_path, unicode_text))
  assert_eq(@platform_shell.read_file_text(unicode_path), Some(unicode_text))

  // Directory should not be treated as a regular file
  assert_eq(@platform_shell.file_size(temp_dir), None)
  assert_eq(@platform_shell.read_file_bytes(temp_dir), None)

  // Clean up all temp files and verify missing behavior
  assert_true(@native.native_remove_file(bin_path))
  assert_true(@native.native_remove_file(empty_path))
  assert_true(@native.native_remove_file(unicode_path))
  assert_eq(@platform_shell.file_size(bin_path), None)
  assert_eq(@platform_shell.read_file_bytes(bin_path), None)

  // Clearing native shell clears FileIoBackend as well
  @native.clear_native_shell()
  assert_eq(@platform_shell.write_file_bytes(bin_path, payload), false)
  assert_eq(@platform_shell.file_size(bin_path), None)
}
