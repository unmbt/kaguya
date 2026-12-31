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
  open_external_url : (String) -> Bool
}

///|
/// Pluggable filesystem I/O backend (implemented by `packages/platform_shell/native`
/// for real OS filesystem access, or `MockShellBackend` for deterministic in-memory Headless CI).
pub(all) struct FileIoBackend {
  read_bytes : (String) -> Bytes?
  write_bytes : (String, Bytes) -> Bool
  file_size : (String) -> Int64?
}

///|
/// Snapshot of an active OS-native modal file dialog surfaced to `AutomationSession::snapshot`
/// so AI agents see `@modal [file_dialog] mode=... status=WAITING_FOR_USER_FILE_PICK` instead of hanging.
#derive(Eq, Debug)
pub(all) struct ActiveFileDialogState {
  mode : FileDialogMode
  title : String
  filters : Array[FileFilter]
  status : String
}

///|
let active_backend : Ref[ShellBackend?] = Ref(None)

///|
let active_file_io_backend : Ref[FileIoBackend?] = Ref(None)

///|
let active_dialog_state : Ref[ActiveFileDialogState?] = Ref(None)

///|
let tracked_trays : Map[String, TrayConfig] = Map([])

///|
let tracked_app_menu : Ref[Array[MenuItem]] = Ref([])

///|
let controlled_dialog_hook : Ref[
  ((FileDialogMode, FileDialogOptions) -> FileDialogResult?)?,
] = Ref(None)

///|
fn file_dialog_mode_name(mode : FileDialogMode) -> String {
  match mode {
    OpenFile => "open"
    OpenMultiple => "open_multiple"
    SaveFile => "save"
    PickFolder => "pick_folder"
  }
}

///|
fn format_filters_compact(filters : Array[FileFilter]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  let mut first = true
  for f in filters {
    for ext in f.extensions {
      if !first {
        sb.write_char(',')
      }
      sb.write_string(ext)
      first = false
    }
  }
  sb.write_char(']')
  sb.to_string()
}

///|
/// Format active OS-native modal dialogs, system trays, and app menus as compact automation
/// snapshot lines (`@modal [file_dialog] ...`, `@tray [tray] ...`, `@menu [app_menu] ...`).
pub fn shell_automation_snapshot_lines() -> Array[String] {
  let lines : Array[String] = []
  if active_dialog_state.val is Some(dlg) {
    let title_part = if dlg.title.length() > 0 {
      " \"\{dlg.title}\""
    } else {
      ""
    }
    lines.push(
      "@modal [file_dialog]\{title_part} mode=\{file_dialog_mode_name(dlg.mode)} filters=\{format_filters_compact(dlg.filters)} status=\{dlg.status}",
    )
  }
  tracked_trays.each(fn(_id, cfg) {
    let label = if cfg.title.length() > 0 { cfg.title } else { cfg.tooltip }
    let lbl_part = if label.length() > 0 { " \"\{label}\"" } else { "" }
    lines.push(
      "@tray [tray]\{lbl_part} id=\{cfg.id} menu_items=\{cfg.menu.length()}",
    )
  })
  if tracked_app_menu.val.length() > 0 {
    let ids = StringBuilder()
    for i in 0..<tracked_app_menu.val.length() {
      if i > 0 {
        ids.write_char(',')
      }
      ids.write_string(tracked_app_menu.val[i].id)
    }
    lines.push("@menu [app_menu] items=[\{ids.to_string()}]")
  }
  lines
}

///|
/// Connect `platform_shell` to `engine_core`'s `AutomationSession::snapshot` provider hook so active
/// native modal dialogs, trays, and app menus are automatically surfaced in agent snapshots.
pub fn connect_automation_bridge() -> Unit {
  @engine_core.register_external_snapshot_provider(
    "platform_shell", shell_automation_snapshot_lines,
  )
}

///|
/// Disconnect the `platform_shell` snapshot bridge and clear tracked shell state.
pub fn disconnect_automation_bridge() -> Unit {
  @engine_core.unregister_external_snapshot_provider("platform_shell")
  active_dialog_state.val = None
  tracked_trays.clear()
  tracked_app_menu.val = []
  controlled_dialog_hook.val = None
}

///|
/// Mark a native modal file dialog as currently active (useful for async native dialog threads
/// or deterministic tests verifying `@modal [file_dialog] ... WAITING_FOR_USER_FILE_PICK`).
pub fn set_active_file_dialog(state : ActiveFileDialogState?) -> Unit {
  active_dialog_state.val = state
}

///|
/// Return the currently active native modal file dialog state, if any.
pub fn active_file_dialog() -> ActiveFileDialogState? {
  active_dialog_state.val
}

///|
/// Install an authorized controlled file dialog hook (e.g. guarded by `control_token` + user consent)
/// so automated agents or tests can supply file paths without blocking on OS modal pickers.
pub fn set_controlled_file_dialog_hook(
  hook : ((FileDialogMode, FileDialogOptions) -> FileDialogResult?)?,
) -> Unit {
  controlled_dialog_hook.val = hook
}

///|
/// Install a desktop shell backend (native OS or deterministic headless mock).
/// Automatically connects the `AutomationSession` snapshot bridge.
pub fn set_shell_backend(backend : ShellBackend) -> Unit {
  active_backend.val = Some(backend)
  connect_automation_bridge()
}

///|
/// Clear the active desktop shell backend, its file I/O backend, and disconnect its snapshot bridge.
pub fn clear_shell_backend() -> Unit {
  active_backend.val = None
  active_file_io_backend.val = None
  disconnect_automation_bridge()
}

///|
/// Install a filesystem I/O backend (native OS or in-memory headless mock).
pub fn set_file_io_backend(backend : FileIoBackend) -> Unit {
  active_file_io_backend.val = Some(backend)
}

///|
/// Clear the active filesystem I/O backend.
pub fn clear_file_io_backend() -> Unit {
  active_file_io_backend.val = None
}

///|
/// Read raw bytes from `path` via the active `FileIoBackend`.
/// Returns `None` if no backend is installed, `path` is empty, or the file cannot be read.
pub fn read_file_bytes(path : String) -> Bytes? {
  if path.length() == 0 {
    return None
  }
  match active_file_io_backend.val {
    Some(b) => (b.read_bytes)(path)
    None => None
  }
}

///|
/// Write raw `data` bytes to `path` via the active `FileIoBackend`.
/// Returns `false` if no backend is installed, `path` is empty, or the write fails.
pub fn write_file_bytes(path : String, data : Bytes) -> Bool {
  if path.length() == 0 {
    return false
  }
  match active_file_io_backend.val {
    Some(b) => (b.write_bytes)(path, data)
    None => false
  }
}

///|
/// Query the size in bytes of `path` via the active `FileIoBackend`.
/// Returns `None` if no backend is installed, `path` is empty, or the file cannot be stat'd.
pub fn file_size(path : String) -> Int64? {
  if path.length() == 0 {
    return None
  }
  match active_file_io_backend.val {
    Some(b) => (b.file_size)(path)
    None => None
  }
}

///|
/// Read UTF-8 text from `path` via the active `FileIoBackend` (lossy UTF-8 decode).
pub fn read_file_text(path : String) -> String? {
  match read_file_bytes(path) {
    Some(data) => Some(@utf8.decode_lossy(data[:]))
    None => None
  }
}

///|
/// Write UTF-8 `text` to `path` via the active `FileIoBackend`.
pub fn write_file_text(path : String, text : String) -> Bool {
  write_file_bytes(path, @utf8.encode(text))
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
    Some(b) => {
      let ok = (b.set_app_menu)(items)
      if ok {
        tracked_app_menu.val = items.copy()
      }
      ok
    }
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
    Some(b) => {
      let ok = (b.upsert_tray)(config)
      if ok {
        tracked_trays[config.id] = config
      }
      ok
    }
    None => false
  }
}

///|
/// Remove an active system tray icon by `id`.
pub fn remove_tray(id : String) -> Bool {
  match active_backend.val {
    Some(b) => {
      let ok = (b.remove_tray)(id)
      tracked_trays.remove(id)
      ok
    }
    None => false
  }
}

///|
fn run_dialog_tracked(
  mode : FileDialogMode,
  options : FileDialogOptions,
) -> FileDialogResult {
  if controlled_dialog_hook.val is Some(hook) {
    if hook(mode, options) is Some(res) {
      return res
    }
  }
  match active_backend.val {
    Some(b) => {
      active_dialog_state.val = Some({
        mode,
        title: options.title,
        filters: options.filters.copy(),
        status: "WAITING_FOR_USER_FILE_PICK",
      })
      let res = (b.run_file_dialog)(mode, options)
      active_dialog_state.val = None
      res
    }
    None => FileDialogResult::Cancelled
  }
}

///|
/// Open a native single-file picker dialog.
pub fn open_file_dialog(
  options~ : FileDialogOptions = FileDialogOptions::default(),
) -> FileDialogResult {
  run_dialog_tracked(FileDialogMode::OpenFile, options)
}

///|
/// Open a native multi-file picker dialog.
pub fn open_files_dialog(
  options~ : FileDialogOptions = FileDialogOptions::default(),
) -> FileDialogResult {
  run_dialog_tracked(FileDialogMode::OpenMultiple, options)
}

///|
/// Open a native save-file dialog.
pub fn save_file_dialog(
  options~ : FileDialogOptions = FileDialogOptions::default(),
) -> FileDialogResult {
  run_dialog_tracked(FileDialogMode::SaveFile, options)
}

///|
/// Open a native directory / folder picker dialog.
pub fn pick_folder_dialog(
  options~ : FileDialogOptions = FileDialogOptions::default(),
) -> FileDialogResult {
  run_dialog_tracked(FileDialogMode::PickFolder, options)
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
fn is_valid_external_url(url : String) -> Bool {
  let scheme_ok = (url.has_prefix("https://") && url.length() > 8) ||
    (url.has_prefix("http://") && url.length() > 7) ||
    (url.has_prefix("mailto:") && url.length() > 7)
  if !scheme_ok {
    return false
  }
  for ch in url {
    let code = ch.to_int()
    if code < 0x20 || code == 0x7F {
      return false
    }
  }
  true
}

///|
/// Open an external URL in the user's default OS handler (browser or mail client).
/// Strictly allows `https://`, `http://`, and `mailto:` URLs without ASCII control characters.
pub fn open_external_url(url : String) -> Bool {
  if !is_valid_external_url(url) {
    return false
  }
  match active_backend.val {
    Some(b) => (b.open_external_url)(url)
    None => false
  }
}

///|
/// Deterministic in-memory mock desktop shell backend for headless CI & AI Agent testing.
/// Captures menus, trays, notifications, hotkeys, and opened URLs while replaying queued
/// file dialog results and synthetic shell events.
pub struct MockShellBackend {
  mut app_menu : Array[MenuItem]
  trays : Map[String, TrayConfig]
  notifications : Array[Notification]
  hotkeys : Map[String, HotkeySpec]
  queued_dialog_results : Array[FileDialogResult]
  mut next_context_choice : String?
  events : Array[ShellEvent]
  opened_urls : Array[String]
  files : Map[String, Bytes]
  written_files : Map[String, Bytes]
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
    opened_urls: [],
    files: Map([]),
    written_files: Map([]),
  }
}

///|
/// Pre-populate an in-memory mock file at `path` for `read_file_bytes` / `file_size`.
pub fn MockShellBackend::add_file(
  self : MockShellBackend,
  path : String,
  data : Bytes,
) -> Unit {
  self.files[path] = data
}

///|
/// Return a snapshot map of all files written through `write_file_bytes` / `write_file_text`.
pub fn MockShellBackend::saved_files(
  self : MockShellBackend,
) -> Map[String, Bytes] {
  let out : Map[String, Bytes] = Map([])
  self.written_files.each(fn(k, v) { out[k] = v })
  out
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
        open_url: true,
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
    open_external_url: fn(url) {
      self.opened_urls.push(url)
      true
    },
  })
  set_file_io_backend({
    read_bytes: fn(path) { self.files.get(path) },
    write_bytes: fn(path, data) {
      self.files[path] = data
      self.written_files[path] = data
      true
    },
    file_size: fn(path) {
      match self.files.get(path) {
        Some(data) => Some(data.length().to_int64())
        None => None
      }
    },
  })
}
