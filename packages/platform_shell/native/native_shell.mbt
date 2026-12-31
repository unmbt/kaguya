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
#borrow(path_utf8)
extern "c" fn c_shell_read_file_bytes(path_utf8 : Bytes) -> Bytes = "kaguya_shell_read_file_bytes"

///|
#borrow(path_utf8, data)
extern "c" fn c_shell_write_file_bytes(
  path_utf8 : Bytes,
  data : Bytes,
) -> Int32 = "kaguya_shell_write_file_bytes"

///|
#borrow(path_utf8)
extern "c" fn c_shell_file_size(path_utf8 : Bytes) -> Int64 = "kaguya_shell_file_size"

///|
extern "c" fn c_shell_temp_dir() -> Bytes = "kaguya_shell_temp_dir"

///|
#borrow(path_utf8)
extern "c" fn c_shell_remove_file(path_utf8 : Bytes) -> Int32 = "kaguya_shell_remove_file"

///|
fn strip_trailing_cr(s : String) -> String {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  while chars.length() > 0 && chars[chars.length() - 1] == '\r' {
    let _ = chars.pop()
  }
  let sb = StringBuilder(capacity=chars.length())
  for ch in chars {
    sb.write_char(ch)
  }
  sb.to_string()
}

///|
/// Parse newline-delimited UTF-8 file paths returned by native OS file dialogs
/// (stripping trailing `\r` and filtering out empty lines).
pub fn parse_file_dialog_output(
  raw : Bytes,
) -> @platform_shell.FileDialogResult {
  if raw.length() == 0 {
    return @platform_shell.FileDialogResult::Cancelled
  }
  let text = @utf8.decode_lossy(raw[:])
  let paths : Array[String] = []
  let mut cur = StringBuilder()
  let mut has_chars = false
  for ch in text {
    if ch == '\n' {
      if has_chars {
        let line = strip_trailing_cr(cur.to_string())
        if line.length() > 0 {
          paths.push(line)
        }
        cur = StringBuilder()
        has_chars = false
      }
    } else {
      cur.write_char(ch)
      has_chars = true
    }
  }
  if has_chars {
    let line = strip_trailing_cr(cur.to_string())
    if line.length() > 0 {
      paths.push(line)
    }
  }
  if paths.length() == 0 {
    @platform_shell.FileDialogResult::Cancelled
  } else {
    @platform_shell.FileDialogResult::Selected(paths)
  }
}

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
      parse_file_dialog_output(raw)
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
/// Construct the OS-native `@platform_shell.FileIoBackend` implementation.
pub fn native_file_io_backend() -> @platform_shell.FileIoBackend {
  {
    read_bytes: fn(path) {
      let raw = c_shell_read_file_bytes(@utf8.encode(path))
      if raw.length() == 0 || raw[0] != b'\x01' {
        None
      } else {
        let payload_len = raw.length() - 1
        let out = FixedArray::make(payload_len, b'\x00')
        for i in 0..<payload_len {
          out[i] = raw[i + 1]
        }
        Some(Bytes::from_array(out))
      }
    },
    write_bytes: fn(path, data) {
      c_shell_write_file_bytes(@utf8.encode(path), data) != 0
    },
    file_size: fn(path) {
      let sz = c_shell_file_size(@utf8.encode(path))
      if sz < 0L {
        None
      } else {
        Some(sz)
      }
    },
  }
}

///|
/// Return the host OS temporary directory path.
pub fn native_temp_dir() -> String {
  @utf8.decode_lossy(c_shell_temp_dir()[:])
}

///|
/// Remove a file at `path` on the host OS filesystem.
pub fn native_remove_file(path : String) -> Bool {
  if path.length() == 0 {
    return false
  }
  c_shell_remove_file(@utf8.encode(path)) != 0
}

///|
/// Install the OS-native desktop shell backend and filesystem I/O backend into `@platform_shell`.
pub fn install_native_shell() -> Unit {
  @platform_shell.set_shell_backend(native_shell_backend())
  @platform_shell.set_file_io_backend(native_file_io_backend())
}

///|
/// Clear the installed desktop shell backend and filesystem I/O backend.
pub fn clear_native_shell() -> Unit {
  @platform_shell.clear_shell_backend()
  @platform_shell.clear_file_io_backend()
}
