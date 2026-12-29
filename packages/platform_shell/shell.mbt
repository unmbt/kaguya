///|
/// Pluggable desktop shell backend (implemented by `packages/platform_shell/native`
/// for OS-native dialogs/menus/tray/notifications/hotkeys, or `MockShellBackend` for Headless CI).
pub(all) struct ShellBackend {
  capabilities : () -> ShellCapabilities
  set_app_menu : (Array[MenuItem]) -> Bool
  show_context_menu : (Array[MenuItem], Float, Float) -> String?
  upsert_tray : (TrayConfig) -> Bool
  remove_tray : (String) -> Bool
  run_file_dialog : (FileDialogMode, FileDialogOptions) -> FileDialogResult
  send_notification : (Notification) -> NotificationResult
  register_hotkey : (HotkeySpec) -> Bool
  unregister_hotkey : (String) -> Bool
  poll_event : () -> ShellEvent?
}

///|
let active_backend : Ref[ShellBackend?] = Ref(None)

///|
/// Install a desktop shell backend (native OS or deterministic headless mock).
pub fn set_shell_backend(backend : ShellBackend) -> Unit {
  active_backend.val = Some(backend)
}

///|
/// Clear the active desktop shell backend.
pub fn clear_shell_backend() -> Unit {
  active_backend.val = None
}

///|
/// Query capabilities of the currently installed desktop shell backend.
pub fn shell_capabilities() -> ShellCapabilities {
  match active_backend.val {
    Some(b) => (b.capabilities)()
    None => ShellCapabilities::none()
  }
}

///|
/// Install or replace the top-level native application menu bar.
pub fn set_app_menu(items : Array[MenuItem]) -> Bool {
  match active_backend.val {
    Some(b) => (b.set_app_menu)(items)
    None => false
  }
}

///|
/// Pop up a native context menu at `(x, y)` and return the selected item `id` (if synchronous).
pub fn show_context_menu(
  items : Array[MenuItem],
  x~ : Float = 0.0,
  y~ : Float = 0.0,
) -> String? {
  match active_backend.val {
    Some(b) => (b.show_context_menu)(items, x, y)
    None => None
  }
}

///|
/// Create or update a native system tray icon and menu.
pub fn upsert_tray(config : TrayConfig) -> Bool {
  match active_backend.val {
    Some(b) => (b.upsert_tray)(config)
    None => false
  }
}

///|
/// Remove an active system tray icon by `id`.
pub fn remove_tray(id : String) -> Bool {
  match active_backend.val {
    Some(b) => (b.remove_tray)(id)
    None => false
  }
}

///|
/// Open a native single-file picker dialog.
pub fn open_file_dialog(
  options~ : FileDialogOptions = FileDialogOptions::default(),
) -> FileDialogResult {
  match active_backend.val {
    Some(b) => (b.run_file_dialog)(FileDialogMode::OpenFile, options)
    None => FileDialogResult::Cancelled
  }
}

///|
/// Open a native multi-file picker dialog.
pub fn open_files_dialog(
  options~ : FileDialogOptions = FileDialogOptions::default(),
) -> FileDialogResult {
  match active_backend.val {
    Some(b) => (b.run_file_dialog)(FileDialogMode::OpenMultiple, options)
    None => FileDialogResult::Cancelled
  }
}

///|
/// Open a native save-file dialog.
pub fn save_file_dialog(
  options~ : FileDialogOptions = FileDialogOptions::default(),
) -> FileDialogResult {
  match active_backend.val {
    Some(b) => (b.run_file_dialog)(FileDialogMode::SaveFile, options)
    None => FileDialogResult::Cancelled
  }
}

///|
/// Open a native directory / folder picker dialog.
pub fn pick_folder_dialog(
  options~ : FileDialogOptions = FileDialogOptions::default(),
) -> FileDialogResult {
  match active_backend.val {
    Some(b) => (b.run_file_dialog)(FileDialogMode::PickFolder, options)
    None => FileDialogResult::Cancelled
  }
}

///|
/// Dispatch a native OS desktop notification.
pub fn send_notification(notification : Notification) -> NotificationResult {
  match active_backend.val {
    Some(b) => (b.send_notification)(notification)
    None => NotificationResult::Unsupported("no shell backend installed")
  }
}

///|
/// Register a system-wide global keyboard shortcut.
pub fn register_global_hotkey(spec : HotkeySpec) -> Bool {
  match active_backend.val {
    Some(b) => (b.register_hotkey)(spec)
    None => false
  }
}

///|
/// Unregister a previously registered global hotkey by `id`.
pub fn unregister_global_hotkey(id : String) -> Bool {
  match active_backend.val {
    Some(b) => (b.unregister_hotkey)(id)
    None => false
  }
}

///|
/// Drain one pending `ShellEvent` synchronously on the UI main thread.
pub fn poll_shell_event() -> ShellEvent? {
  match active_backend.val {
    Some(b) => (b.poll_event)()
    None => None
  }
}

///|
/// Deterministic in-memory mock desktop shell backend for headless CI & AI Agent testing.
/// Captures menus, trays, notifications, and hotkeys while replaying queued file dialog results
/// and synthetic shell events.
pub struct MockShellBackend {
  mut app_menu : Array[MenuItem]
  trays : Map[String, TrayConfig]
  notifications : Array[Notification]
  hotkeys : Map[String, HotkeySpec]
  queued_dialog_results : Array[FileDialogResult]
  mut next_context_choice : String?
  events : Array[ShellEvent]
}

///|
/// Construct a fresh `MockShellBackend`.
pub fn MockShellBackend::new() -> MockShellBackend {
  {
    app_menu: [],
    trays: Map([]),
    notifications: [],
    hotkeys: Map([]),
    queued_dialog_results: [],
    next_context_choice: None,
    events: [],
  }
}

///|
/// Queue a deterministic `FileDialogResult` to be returned by the next file dialog call.
pub fn MockShellBackend::queue_dialog_result(
  self : MockShellBackend,
  res : FileDialogResult,
) -> Unit {
  self.queued_dialog_results.push(res)
}

///|
/// Preset the choice returned by the next `show_context_menu` call.
pub fn MockShellBackend::set_next_context_choice(
  self : MockShellBackend,
  choice : String?,
) -> Unit {
  self.next_context_choice = choice
}

///|
/// Inject a synthetic `ShellEvent` (`MenuTriggered` / `TrayClicked` / `HotkeyPressed`).
pub fn MockShellBackend::push_event(
  self : MockShellBackend,
  event : ShellEvent,
) -> Unit {
  self.events.push(event)
}

///|
/// Convert this `MockShellBackend` into a `ShellBackend` and install it as the active backend.
pub fn MockShellBackend::install(self : MockShellBackend) -> Unit {
  set_shell_backend({
    capabilities: fn() {
      {
        backend_name: "mock-headless-shell",
        menus: true,
        tray: true,
        file_dialogs: true,
        notifications: true,
        global_hotkeys: true,
      }
    },
    set_app_menu: fn(items) {
      self.app_menu = items.copy()
      true
    },
    show_context_menu: fn(_items, _x, _y) {
      let choice = self.next_context_choice
      self.next_context_choice = None
      choice
    },
    upsert_tray: fn(cfg) {
      self.trays[cfg.id] = cfg
      true
    },
    remove_tray: fn(id) {
      let existed = self.trays.contains(id)
      self.trays.remove(id)
      existed
    },
    run_file_dialog: fn(_mode, _opts) {
      if self.queued_dialog_results.length() > 0 {
        self.queued_dialog_results.remove(0)
      } else {
        FileDialogResult::Cancelled
      }
    },
    send_notification: fn(n) {
      self.notifications.push(n)
      NotificationResult::Delivered
    },
    register_hotkey: fn(spec) {
      self.hotkeys[spec.id] = spec
      true
    },
    unregister_hotkey: fn(id) {
      let existed = self.hotkeys.contains(id)
      self.hotkeys.remove(id)
      existed
    },
    poll_event: fn() {
      if self.events.length() > 0 {
        Some(self.events.remove(0))
      } else {
        None
      }
    },
  })
}
