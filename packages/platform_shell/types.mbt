///|
/// Global hotkey modifier bitmasks (aligned with `ui_protocol` modifiers).
pub const HOTKEY_MOD_SHIFT : UInt32 = 1U

///|
pub const HOTKEY_MOD_CTRL : UInt32 = 2U

///|
pub const HOTKEY_MOD_ALT : UInt32 = 4U

///|
pub const HOTKEY_MOD_META : UInt32 = 8U

///|
/// Kind of native application/context/tray menu item.
#derive(Eq, Debug)
pub(all) enum MenuItemKind {
  Action
  Check(checked~ : Bool)
  Submenu(Array[MenuItem])
  Separator
}

///|
/// Declarative descriptor for a native desktop menu entry.
#derive(Eq, Debug)
pub(all) struct MenuItem {
  id : String
  label : String
  accelerator : String
  enabled : Bool
  kind : MenuItemKind
}

///|
/// Construct a clickable native menu action item.
pub fn MenuItem::action(
  id : String,
  label : String,
  accelerator~ : String = "",
  enabled~ : Bool = true,
) -> MenuItem {
  { id, label, accelerator, enabled, kind: Action, }
}

///|
/// Construct a checkable native menu item.
pub fn MenuItem::check(
  id : String,
  label : String,
  checked~ : Bool = false,
  accelerator~ : String = "",
  enabled~ : Bool = true,
) -> MenuItem {
  { id, label, accelerator, enabled, kind: Check(checked~), }
}

///|
/// Construct a nested native submenu.
pub fn MenuItem::submenu(
  id : String,
  label : String,
  items : Array[MenuItem],
  enabled~ : Bool = true,
) -> MenuItem {
  { id, label, accelerator: "", enabled, kind: Submenu(items), }
}

///|
/// Construct a horizontal menu separator.
pub fn MenuItem::separator() -> MenuItem {
  { id: "", label: "", accelerator: "", enabled: false, kind: Separator, }
}

///|
/// Serialize a `MenuItem` tree to JSON for cross-FFI native menu bridge consumption.
pub fn MenuItem::to_json(self : MenuItem) -> Json {
  let o : Map[String, Json] = Map([])
  o["id"] = Json::string(self.id)
  o["label"] = Json::string(self.label)
  o["accelerator"] = Json::string(self.accelerator)
  o["enabled"] = Json::boolean(self.enabled)
  match self.kind {
    Action => o["kind"] = Json::string("action")
    Check(checked~) => {
      o["kind"] = Json::string("check")
      o["checked"] = Json::boolean(checked)
    }
    Separator => o["kind"] = Json::string("separator")
    Submenu(children) => {
      o["kind"] = Json::string("submenu")
      o["items"] = Json::array(children.map(fn(c) { c.to_json() }))
    }
  }
  Json::object(o)
}

///|
/// Native system tray icon configuration.
#derive(Eq, Debug)
pub(all) struct TrayConfig {
  id : String
  title : String
  tooltip : String
  menu : Array[MenuItem]
  icon_rgba : Bytes
  icon_width : Int32
  icon_height : Int32
}

///|
/// Construct a `TrayConfig` with optional RGBA icon pixels and popup menu.
pub fn TrayConfig::new(
  id : String,
  title~ : String = "",
  tooltip~ : String = "",
  menu~ : Array[MenuItem] = [],
  icon_rgba~ : Bytes = Bytes::make(0, b'\x00'),
  icon_width~ : Int32 = 0,
  icon_height~ : Int32 = 0,
) -> TrayConfig {
  { id, title, tooltip, menu, icon_rgba, icon_width, icon_height, }
}

///|
/// Extension filter for native file open/save dialogs.
#derive(Eq, Debug)
pub(all) struct FileFilter {
  name : String
  extensions : Array[String]
}

///|
/// Construct a `FileFilter` (e.g. `FileFilter::new("Images", ["png", "jpg"])`).
pub fn FileFilter::new(name : String, extensions : Array[String]) -> FileFilter {
  { name, extensions, }
}

///|
/// Mode of a native OS file dialog.
#derive(Eq, Debug)
pub(all) enum FileDialogMode {
  OpenFile
  OpenMultiple
  SaveFile
  PickFolder
}

///|
/// Options passed to native file/folder dialogs.
#derive(Eq, Debug)
pub(all) struct FileDialogOptions {
  title : String
  default_dir : String
  default_name : String
  filters : Array[FileFilter]
}

///|
/// Construct default `FileDialogOptions`.
pub fn FileDialogOptions::default(
  title~ : String = "",
  default_dir~ : String = "",
  default_name~ : String = "",
  filters~ : Array[FileFilter] = [],
) -> FileDialogOptions {
  { title, default_dir, default_name, filters, }
}

///|
/// Outcome of a native file/folder picker dialog.
#derive(Eq, Debug)
pub(all) enum FileDialogResult {
  Cancelled
  Selected(Array[String])
}

///|
/// Native desktop toast / notification payload.
#derive(Eq, Debug)
pub(all) struct Notification {
  title : String
  body : String
  subtitle : String
  tag : String
  silent : Bool
}

///|
/// Construct a desktop notification payload.
pub fn Notification::new(
  title : String,
  body : String,
  subtitle~ : String = "",
  tag~ : String = "",
  silent~ : Bool = false,
) -> Notification {
  { title, body, subtitle, tag, silent, }
}

///|
/// Result of dispatching a desktop notification.
#derive(Eq, Debug)
pub(all) enum NotificationResult {
  Delivered
  Denied
  Unsupported(String)
}

///|
/// Global OS-wide keyboard shortcut registration descriptor.
#derive(Eq, Debug)
pub(all) struct HotkeySpec {
  id : String
  modifiers : UInt32
  key_code : UInt32
}

///|
/// Construct a `HotkeySpec`.
pub fn HotkeySpec::new(
  id : String,
  modifiers~ : UInt32,
  key_code~ : UInt32,
) -> HotkeySpec {
  { id, modifiers, key_code, }
}

///|
/// Asynchronous desktop shell event drained synchronously on the UI main thread.
#derive(Eq, Debug)
pub(all) enum ShellEvent {
  MenuTriggered(id~ : String)
  TrayClicked(id~ : String)
  HotkeyPressed(id~ : String)
}

///|
/// Runtime capability flags reported by the active desktop shell backend.
#derive(Eq, Debug)
pub(all) struct ShellCapabilities {
  backend_name : String
  menus : Bool
  tray : Bool
  file_dialogs : Bool
  notifications : Bool
  global_hotkeys : Bool
  open_url : Bool
}

///|
/// Default disabled capabilities when no native or mock shell backend is installed.
pub fn ShellCapabilities::none() -> ShellCapabilities {
  {
    backend_name: "none",
    menus: false,
    tray: false,
    file_dialogs: false,
    notifications: false,
    global_hotkeys: false,
    open_url: false,
  }
}
