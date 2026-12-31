///|
extern "c" fn c_shell_backend_name() -> Bytes = "kaguya_shell_backend_name"

///|
extern "c" fn c_shell_capabilities_mask() -> Int32 = "kaguya_shell_capabilities_mask"

///|
#borrow(json_utf8)
extern "c" fn c_shell_set_menu_json(json_utf8 : Bytes) -> Int32 = "kaguya_shell_set_menu_json"

///|
#borrow(id_utf8, title_utf8, tooltip_utf8)
extern "c" fn c_shell_upsert_tray(
  id_utf8 : Bytes,
  title_utf8 : Bytes,
  tooltip_utf8 : Bytes,
) -> Int32 = "kaguya_shell_upsert_tray"

///|
#borrow(id_utf8)
extern "c" fn c_shell_remove_tray(id_utf8 : Bytes) -> Int32 = "kaguya_shell_remove_tray"

///|
#borrow(title_utf8, body_utf8)
extern "c" fn c_shell_notify(
  title_utf8 : Bytes,
  body_utf8 : Bytes,
  silent : Int32,
) -> Int32 = "kaguya_shell_notify"

///|
#borrow(id_utf8)
extern "c" fn c_shell_register_hotkey(
  id_utf8 : Bytes,
  modifiers : UInt32,
  key_code : UInt32,
) -> Int32 = "kaguya_shell_register_hotkey"

///|
#borrow(id_utf8)
extern "c" fn c_shell_unregister_hotkey(id_utf8 : Bytes) -> Int32 = "kaguya_shell_unregister_hotkey"

///|
#borrow(title_utf8, default_dir_utf8, default_name_utf8)
extern "c" fn c_shell_file_dialog(
  mode : Int32,
  title_utf8 : Bytes,
  default_dir_utf8 : Bytes,
  default_name_utf8 : Bytes,
) -> Bytes = "kaguya_shell_file_dialog"

///|
extern "c" fn c_shell_poll_event() -> Bytes = "kaguya_shell_poll_event"

///|
#borrow(url_utf8)
extern "c" fn c_shell_open_url(url_utf8 : Bytes) -> Int32 = "kaguya_shell_open_url"

///|
/// Query the host OS native desktop shell capabilities without linking heavy external SDKs.
pub fn native_shell_capabilities() -> @platform_shell.ShellCapabilities {
  let mask = c_shell_capabilities_mask()
  {
    backend_name: @utf8.decode_lossy(c_shell_backend_name()[:]),
    menus: (mask & 1) != 0,
    tray: (mask & 2) != 0,
    file_dialogs: (mask & 4) != 0,
    notifications: (mask & 8) != 0,
    global_hotkeys: (mask & 16) != 0,
    open_url: (mask & 32) != 0,
  }
}

///|
/// Construct the OS-native `@platform_shell.ShellBackend` implementation.
pub fn native_shell_backend() -> @platform_shell.ShellBackend {
  {
    capabilities: native_shell_capabilities,
    set_app_menu: fn(items) {
      let json = Json::array(items.map(fn(it) { it.to_json() })).stringify()
      c_shell_set_menu_json(@utf8.encode(json)) != 0
    },
    show_context_menu: fn(items, _x, _y) {
      let json = Json::array(items.map(fn(it) { it.to_json() })).stringify()
      let _ = c_shell_set_menu_json(@utf8.encode(json))
      None
    },
    upsert_tray: fn(cfg) {
      c_shell_upsert_tray(
        @utf8.encode(cfg.id),
        @utf8.encode(cfg.title),
        @utf8.encode(cfg.tooltip),
      ) !=
      0
    },
    remove_tray: fn(id) { c_shell_remove_tray(@utf8.encode(id)) != 0 },
    run_file_dialog: fn(mode, opts) {
      let mode_i = match mode {
        @platform_shell.FileDialogMode::OpenFile => 0
        @platform_shell.FileDialogMode::OpenMultiple => 1
        @platform_shell.FileDialogMode::SaveFile => 2
        @platform_shell.FileDialogMode::PickFolder => 3
      }
      let raw = c_shell_file_dialog(
        mode_i,
        @utf8.encode(opts.title),
        @utf8.encode(opts.default_dir),
        @utf8.encode(opts.default_name),
      )
      if raw.length() == 0 {
        @platform_shell.FileDialogResult::Cancelled
      } else {
        @platform_shell.FileDialogResult::Selected([@utf8.decode_lossy(raw[:])])
      }
    },
    send_notification: fn(n) {
      let ok = c_shell_notify(
        @utf8.encode(n.title),
        @utf8.encode(n.body),
        if n.silent {
          1
        } else {
          0
        },
      )
      if ok != 0 {
        @platform_shell.NotificationResult::Delivered
      } else {
        @platform_shell.NotificationResult::Unsupported(
          "OS notification API unavailable",
        )
      }
    },
    register_hotkey: fn(spec) {
      c_shell_register_hotkey(
        @utf8.encode(spec.id),
        spec.modifiers,
        spec.key_code,
      ) !=
      0
    },
    unregister_hotkey: fn(id) {
      c_shell_unregister_hotkey(@utf8.encode(id)) != 0
    },
    poll_event: fn() {
      let raw = c_shell_poll_event()
      if raw.length() < 2 {
        return None
      }
      let kind = raw[0].to_int()
      let id = @utf8.decode_lossy(raw[1:])
      match kind {
        1 => Some(@platform_shell.ShellEvent::MenuTriggered(id~))
        2 => Some(@platform_shell.ShellEvent::TrayClicked(id~))
        3 => Some(@platform_shell.ShellEvent::HotkeyPressed(id~))
        _ => None
      }
    },
    open_external_url: fn(url) { c_shell_open_url(@utf8.encode(url)) != 0 },
  }
}

///|
/// Install the OS-native desktop shell backend into `@platform_shell`.
pub fn install_native_shell() -> Unit {
  @platform_shell.set_shell_backend(native_shell_backend())
}

///|
/// Clear the installed desktop shell backend.
pub fn clear_native_shell() -> Unit {
  @platform_shell.clear_shell_backend()
}
