///|
test "MockShellBackend exercises menus, trays, file dialogs, notifications, and global hotkeys deterministically" {
  let mock = @platform_shell.MockShellBackend::new()
  mock.install()
  let caps = @platform_shell.shell_capabilities()
  assert_eq(caps.backend_name, "mock-headless-shell")
  assert_true(
    caps.menus &&
    caps.tray &&
    caps.file_dialogs &&
    caps.notifications &&
    caps.global_hotkeys &&
    caps.open_url,
  )

  // Menus & context menu
  let file_menu = @platform_shell.MenuItem::submenu("file", "File", [
    @platform_shell.MenuItem::action(
      "file.open",
      "Open...",
      accelerator="Ctrl+O",
    ),
    @platform_shell.MenuItem::separator(),
    @platform_shell.MenuItem::check("file.autosave", "Auto Save", checked=true),
  ])
  assert_true(@platform_shell.set_app_menu([file_menu]))
  assert_eq(mock.app_menu.length(), 1)
  assert_true(file_menu.to_json().stringify().contains("\"file.open\""))

  mock.set_next_context_choice(Some("copy"))
  assert_eq(
    @platform_shell.show_context_menu([
      @platform_shell.MenuItem::action("copy", "Copy"),
    ]),
    Some("copy"),
  )

  // Tray lifecycle
  let tray = @platform_shell.TrayConfig::new(
    "main-tray",
    title="Kaguya",
    tooltip="Running",
  )
  assert_true(@platform_shell.upsert_tray(tray))
  assert_true(mock.trays.contains("main-tray"))
  assert_true(@platform_shell.remove_tray("main-tray"))
  assert_true(!mock.trays.contains("main-tray"))

  // File dialogs
  mock.queue_dialog_result(
    @platform_shell.FileDialogResult::Selected(["/tmp/demo.mbt"]),
  )
  assert_eq(
    @platform_shell.open_file_dialog(
      options=@platform_shell.FileDialogOptions::default(
        title="Pick MoonBit File",
        filters=[@platform_shell.FileFilter::new("MoonBit", ["mbt"])],
      ),
    ),
    @platform_shell.FileDialogResult::Selected(["/tmp/demo.mbt"]),
  )
  assert_eq(
    @platform_shell.save_file_dialog(),
    @platform_shell.FileDialogResult::Cancelled,
  )

  // Notifications & global hotkeys
  assert_eq(
    @platform_shell.send_notification(
      @platform_shell.Notification::new(
        "Build Ready", "v0.2.0 compiled cleanly",
      ),
    ),
    @platform_shell.NotificationResult::Delivered,
  )
  assert_eq(mock.notifications.length(), 1)

  let hk = @platform_shell.HotkeySpec::new(
    "toggle-palette",
    modifiers=@platform_shell.HOTKEY_MOD_CTRL | @platform_shell.HOTKEY_MOD_SHIFT,
    key_code=80U,
  )
  assert_true(@platform_shell.register_global_hotkey(hk))
  mock.push_event(
    @platform_shell.ShellEvent::HotkeyPressed(id="toggle-palette"),
  )
  assert_eq(
    @platform_shell.poll_shell_event(),
    Some(@platform_shell.ShellEvent::HotkeyPressed(id="toggle-palette")),
  )
  assert_true(@platform_shell.unregister_global_hotkey("toggle-palette"))
  @platform_shell.clear_shell_backend()
}

///|
test "pure MoonBit SHA-256 matches FIPS 180-4 vectors and SignedUpdater enforces signature, HTTPS, SemVer, and integrity" {
  // FIPS 180-4 known-answer vectors
  assert_eq(
    @platform_shell.sha256_hex(Bytes::make(0, b'\x00')),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    @platform_shell.sha256_hex(b"abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )

  assert_eq(@platform_shell.compare_semver("1.2.0", "1.10.0"), Some(-1))
  assert_eq(@platform_shell.compare_semver("v2.0.0", "2.0.0"), Some(0))

  let artifact = b"KAGUYA-SIGNED-BINARY-V0.2.0"
  let digest = @platform_shell.sha256_hex(artifact)
  let secret_key = "kaguya-release-key-2026"
  let sign_fn = fn(payload : Bytes) -> String {
    let tagged = Bytes::from_array(
      payload.to_array() + b":".to_array() + @utf8.encode(secret_key).to_array(),
    )
    @platform_shell.sha256_hex(tagged)
  }
  let manifest : @platform_shell.UpdateManifest = {
    version: "0.2.0",
    channel: "stable",
    url: "https://releases.kaguya.dev/kaguya-0.2.0.bin",
    sha256_hex: digest,
    signature_hex: "",
    key_id: "prod-2026",
    notes: "Phase 8 release",
    mandatory: false,
  }
  let signed_manifest : @platform_shell.UpdateManifest = {
    ..manifest,
    signature_hex: sign_fn(manifest.signing_payload()),
  }
  let updater = @platform_shell.SignedUpdater::new(
    current_version="0.1.0",
    channel="stable",
    verify_signature=fn(payload, sig, key_id) {
      key_id == "prod-2026" && sig == sign_fn(payload)
    },
  )

  // 1. Valid signed manifest + matching artifact -> Verified
  let ok_res = updater.verify_manifest_and_artifact(
    ToJson::to_json(signed_manifest).stringify(),
    artifact,
  )
  assert_eq(
    ok_res,
    @platform_shell.UpdateVerifyResult::Verified(manifest=signed_manifest),
  )

  // 2. Tampered artifact bytes -> Rejected (SHA-256 mismatch)
  let bad_hash = updater.verify_manifest_and_artifact(
    ToJson::to_json(signed_manifest).stringify(),
    b"TAMPERED-BINARY",
  )
  assert_true(bad_hash is @platform_shell.UpdateVerifyResult::Rejected(..))

  // 3. Invalid signature -> Rejected
  let bad_sig_manifest : @platform_shell.UpdateManifest = {
    ..signed_manifest,
    signature_hex: "0000deadbeef",
  }
  let bad_sig = updater.verify_manifest_and_artifact(
    ToJson::to_json(bad_sig_manifest).stringify(),
    artifact,
  )
  assert_true(bad_sig is @platform_shell.UpdateVerifyResult::Rejected(..))

  // 4. Downgrade / same version -> UpToDate
  let up_to_date = @platform_shell.SignedUpdater::new(current_version="0.2.0", verify_signature=fn(
    _,
    _,
    _,
  ) {
    true
  }).verify_manifest_and_artifact(
    ToJson::to_json(signed_manifest).stringify(),
    artifact,
  )
  assert_eq(
    up_to_date,
    @platform_shell.UpdateVerifyResult::UpToDate(current="0.2.0"),
  )
}

///|
test "phase12: platform_shell surfaces active file dialog and tray into AutomationSession snapshot" {
  let mock = @platform_shell.MockShellBackend::new()
  mock.install()
  let _ = @platform_shell.upsert_tray(
    @platform_shell.TrayConfig::new("main-tray", title="Kaguya App", menu=[
      @platform_shell.MenuItem::action("show", "Show Window"),
    ]),
  )
  @platform_shell.set_active_file_dialog(
    Some({
      mode: @platform_shell.FileDialogMode::OpenFile,
      title: "Select Document",
      filters: [@platform_shell.FileFilter::new("Markdown", ["md", "txt"])],
      status: "WAITING_FOR_USER_FILE_PICK",
    }),
  )

  let app = @engine_core.HeadlessApp::new(width=320, height=200)
  app.advance()
  let dispatcher = @engine_core.AutomationDispatcher::new(app)
  let sess = @engine_core.AutomationSession::new()
  let snap = sess.snapshot(dispatcher.tree())
  assert_true(snap.contains("@modal [file_dialog]"))
  assert_true(snap.contains("mode=open"))
  assert_true(snap.contains("filters=[md,txt]"))
  assert_true(snap.contains("status=WAITING_FOR_USER_FILE_PICK"))
  assert_true(snap.contains("@tray [tray]"))
  assert_true(snap.contains("id=main-tray"))

  // Authorized controlled file dialog hook overrides modal picker deterministically
  @platform_shell.set_controlled_file_dialog_hook(
    Some(fn(_mode, _opts) {
      Some(@platform_shell.FileDialogResult::Selected(["/tmp/injected.md"]))
    }),
  )
  assert_eq(
    @platform_shell.open_file_dialog(),
    @platform_shell.FileDialogResult::Selected(["/tmp/injected.md"]),
  )
  @platform_shell.clear_shell_backend()
}

///|
test "open_external_url enforces allowed schemes, rejects unsafe inputs, and records opened_urls in MockShellBackend" {
  // Without an installed backend, even valid URLs return false.
  @platform_shell.clear_shell_backend()
  assert_eq(@platform_shell.shell_capabilities().open_url, false)
  assert_eq(@platform_shell.open_external_url("https://kaguya.dev"), false)

  let mock = @platform_shell.MockShellBackend::new()
  mock.install()
  assert_true(@platform_shell.shell_capabilities().open_url)

  // Allowed schemes: https://, http://, mailto:
  assert_true(@platform_shell.open_external_url("https://kaguya.dev/docs"))
  assert_true(@platform_shell.open_external_url("http://localhost:8080/health"))
  assert_true(@platform_shell.open_external_url("mailto:hello@kaguya.dev"))
  assert_eq(mock.opened_urls, [
    "https://kaguya.dev/docs", "http://localhost:8080/health", "mailto:hello@kaguya.dev",
  ])

  // Rejected schemes and malformed/control-char inputs must never reach the backend
  assert_eq(@platform_shell.open_external_url(""), false)
  assert_eq(@platform_shell.open_external_url("https://"), false)
  assert_eq(@platform_shell.open_external_url("http://"), false)
  assert_eq(@platform_shell.open_external_url("mailto:"), false)
  assert_eq(@platform_shell.open_external_url("file:///etc/passwd"), false)
  assert_eq(@platform_shell.open_external_url("javascript:alert(1)"), false)
  assert_eq(@platform_shell.open_external_url("cmd"), false)
  assert_eq(@platform_shell.open_external_url("cmd /c calc.exe"), false)
  assert_eq(
    @platform_shell.open_external_url("https://kaguya.dev/\nSet-Cookie: a=b"),
    false,
  )
  assert_eq(
    @platform_shell.open_external_url("https://kaguya.dev/\rInjected"),
    false,
  )
  let nul_url = @utf8.decode_lossy(b"https://kaguya.dev/\x00evil"[:])
  assert_eq(@platform_shell.open_external_url(nul_url), false)

  assert_eq(mock.opened_urls.length(), 3)
  @platform_shell.clear_shell_backend()
}

///|
test "FileIoBackend and MockShellBackend handle in-memory read, write, file_size, empty files, and multi-select dialogs" {
  // Without any FileIoBackend installed, operations safely return None / false.
  @platform_shell.clear_shell_backend()
  @platform_shell.clear_file_io_backend()
  assert_eq(@platform_shell.read_file_bytes("/missing.txt"), None)
  assert_eq(@platform_shell.read_file_text("/missing.txt"), None)
  assert_eq(@platform_shell.file_size("/missing.txt"), None)
  assert_eq(@platform_shell.write_file_bytes("/out.txt", b"abc"), false)
  assert_eq(@platform_shell.write_file_text("/out.txt", "abc"), false)

  let mock = @platform_shell.MockShellBackend::new()
  mock.add_file("/assets/logo.bin", b"\x89PNG\x00\x01")
  mock.add_file("/assets/empty.txt", Bytes::make(0, b'\x00'))
  mock.install()

  // Multi-file selection mock
  mock.queue_dialog_result(
    @platform_shell.FileDialogResult::Selected([
      "/assets/logo.bin", "/assets/empty.txt",
    ]),
  )
  assert_eq(
    @platform_shell.open_files_dialog(
      options=@platform_shell.FileDialogOptions::default(title="Upload Files"),
    ),
    @platform_shell.FileDialogResult::Selected([
      "/assets/logo.bin", "/assets/empty.txt",
    ]),
  )

  // Read & size for pre-populated files (including 0-byte file vs missing file)
  assert_eq(
    @platform_shell.read_file_bytes("/assets/logo.bin"),
    Some(b"\x89PNG\x00\x01"),
  )
  assert_eq(@platform_shell.file_size("/assets/logo.bin"), Some(6L))
  assert_eq(
    @platform_shell.read_file_bytes("/assets/empty.txt"),
    Some(Bytes::make(0, b'\x00')),
  )
  assert_eq(@platform_shell.file_size("/assets/empty.txt"), Some(0L))
  assert_eq(@platform_shell.read_file_bytes("/assets/does-not-exist"), None)
  assert_eq(@platform_shell.file_size("/assets/does-not-exist"), None)
  assert_eq(@platform_shell.read_file_bytes(""), None)
  assert_eq(@platform_shell.write_file_bytes("", b"x"), false)
  assert_eq(@platform_shell.file_size(""), None)

  // Write bytes & text, read back, and inspect saved_files()
  assert_true(
    @platform_shell.write_file_bytes("/exports/data.bin", b"\x00\xFE\xFF"),
  )
  assert_true(
    @platform_shell.write_file_text("/exports/notes.md", "# Kaguya Studio"),
  )
  assert_eq(
    @platform_shell.read_file_bytes("/exports/data.bin"),
    Some(b"\x00\xFE\xFF"),
  )
  assert_eq(@platform_shell.file_size("/exports/data.bin"), Some(3L))
  assert_eq(
    @platform_shell.read_file_text("/exports/notes.md"),
    Some("# Kaguya Studio"),
  )
  let saved = mock.saved_files()
  assert_eq(saved.get("/exports/data.bin"), Some(b"\x00\xFE\xFF"))
  assert_eq(saved.get("/exports/notes.md"), Some(b"# Kaguya Studio"))
  assert_eq(saved.contains("/assets/logo.bin"), false)

  // Standalone custom FileIoBackend override + clear_file_io_backend
  @platform_shell.set_file_io_backend({
    read_bytes: fn(p) { if p == "/custom" { Some(b"ok") } else { None } },
    write_bytes: fn(_p, _d) { false },
    file_size: fn(p) { if p == "/custom" { Some(2L) } else { None } },
  })
  assert_eq(@platform_shell.read_file_bytes("/custom"), Some(b"ok"))
  assert_eq(@platform_shell.file_size("/custom"), Some(2L))
  assert_eq(@platform_shell.write_file_bytes("/custom", b"no"), false)

  @platform_shell.clear_file_io_backend()
  assert_eq(@platform_shell.read_file_bytes("/custom"), None)
  @platform_shell.clear_shell_backend()
}
