///|
/// Captured desktop notification recorded by `HeadlessDesktopMocks`.
#derive(Eq, Debug)
pub(all) struct MockDesktopNotification {
  title : String
  body : String
  tag : String
}

///|
/// Simulated window entry tracked by `HeadlessDesktopMocks` for multi-window focus testing.
#derive(Eq, Debug)
pub(all) struct MockDesktopWindow {
  id : String
  title : String
  mut focused : Bool
}

///|
/// Programmable headless stubs for desktop side effects (clipboard, file dialogs, notifications,
/// external URL launches, and multi-window focus), enabling end-to-end verification in windowless CI.
pub struct HeadlessDesktopMocks {
  mut clipboard_text : String
  open_file_queue : Array[Array[String]]
  save_file_queue : Array[String?]
  notifications : Array[MockDesktopNotification]
  opened_urls : Array[String]
  windows : Array[MockDesktopWindow]
  mut focused_window_id : String
}

///|
/// Construct a fresh `HeadlessDesktopMocks` container with a default `"main"` focused window.
pub fn HeadlessDesktopMocks::new() -> HeadlessDesktopMocks {
  {
    clipboard_text: "",
    open_file_queue: [],
    save_file_queue: [],
    notifications: [],
    opened_urls: [],
    windows: [{ id: "main", title: "Main", focused: true, }],
    focused_window_id: "main",
  }
}

///|
/// Bind `@ui_protocol` clipboard hooks to this mock clipboard so widgets use the mock seamlessly.
pub fn HeadlessDesktopMocks::install_clipboard_bridge(
  self : HeadlessDesktopMocks,
) -> Unit {
  @ui_protocol.set_clipboard_backend(fn() { self.clipboard_text }, fn(text) {
    self.clipboard_text = text
  })
}

///|
/// Set the mock clipboard text and mirror it to `@ui_protocol.clipboard_set_text`.
pub fn HeadlessDesktopMocks::set_clipboard(
  self : HeadlessDesktopMocks,
  text : String,
) -> Unit {
  self.clipboard_text = text
  @ui_protocol.clipboard_set_text(text)
}

///|
/// Read the current mock clipboard text.
pub fn HeadlessDesktopMocks::get_clipboard(
  self : HeadlessDesktopMocks,
) -> String {
  self.clipboard_text
}

///|
/// Queue a deterministic path list returned by the next `open_file_dialog()` call.
pub fn HeadlessDesktopMocks::queue_open_file_result(
  self : HeadlessDesktopMocks,
  paths : Array[String],
) -> Unit {
  self.open_file_queue.push(paths.copy())
}

///|
/// Pop the next queued open-file dialog response (or empty array if cancelled / none queued).
pub fn HeadlessDesktopMocks::open_file_dialog(
  self : HeadlessDesktopMocks,
) -> Array[String] {
  if self.open_file_queue.length() == 0 {
    []
  } else {
    self.open_file_queue.remove(0)
  }
}

///|
/// Queue a deterministic save-file dialog path (`None` simulates user cancel).
pub fn HeadlessDesktopMocks::queue_save_file_result(
  self : HeadlessDesktopMocks,
  path : String?,
) -> Unit {
  self.save_file_queue.push(path)
}

///|
/// Pop the next queued save-file dialog response.
pub fn HeadlessDesktopMocks::save_file_dialog(
  self : HeadlessDesktopMocks,
) -> String? {
  if self.save_file_queue.length() == 0 {
    None
  } else {
    self.save_file_queue.remove(0)
  }
}

///|
/// Record a desktop notification emitted by the app under test.
pub fn HeadlessDesktopMocks::send_notification(
  self : HeadlessDesktopMocks,
  title : String,
  body : String,
  tag~ : String = "",
) -> Unit {
  self.notifications.push({ title, body, tag, })
}

///|
/// Return all notifications captured since creation or last `reset()`.
pub fn HeadlessDesktopMocks::notifications(
  self : HeadlessDesktopMocks,
) -> Array[MockDesktopNotification] {
  self.notifications.copy()
}

///|
/// Record an external URL/link open request emitted by the app under test.
pub fn HeadlessDesktopMocks::open_external_url(
  self : HeadlessDesktopMocks,
  url : String,
) -> Unit {
  self.opened_urls.push(url)
}

///|
/// Return all captured external URL open requests.
pub fn HeadlessDesktopMocks::opened_urls(
  self : HeadlessDesktopMocks,
) -> Array[String] {
  self.opened_urls.copy()
}

///|
/// Register a simulated window (optionally focusing it immediately).
pub fn HeadlessDesktopMocks::register_window(
  self : HeadlessDesktopMocks,
  id : String,
  title : String,
  focused~ : Bool = false,
) -> Unit {
  for w in self.windows {
    if w.id == id {
      if focused {
        let _ = self.focus_window(id)
      }
      return
    }
  }
  self.windows.push({ id, title, focused: false, })
  if focused {
    let _ = self.focus_window(id)
  }
}

///|
/// Switch active focus to simulated window `id`, returning `true` if found.
pub fn HeadlessDesktopMocks::focus_window(
  self : HeadlessDesktopMocks,
  id : String,
) -> Bool {
  let mut found = false
  for w in self.windows {
    if w.id == id {
      found = true
    }
  }
  if !found {
    return false
  }
  for w in self.windows {
    w.focused = w.id == id
  }
  self.focused_window_id = id
  true
}

///|
/// Return the ID of the currently focused simulated window.
pub fn HeadlessDesktopMocks::focused_window_id(
  self : HeadlessDesktopMocks,
) -> String {
  self.focused_window_id
}

///|
/// Return all registered simulated windows.
pub fn HeadlessDesktopMocks::windows(
  self : HeadlessDesktopMocks,
) -> Array[MockDesktopWindow] {
  self.windows.copy()
}

///|
/// Reset all recorded mock side effects and queues.
pub fn HeadlessDesktopMocks::reset(self : HeadlessDesktopMocks) -> Unit {
  self.clipboard_text = ""
  self.open_file_queue.clear()
  self.save_file_queue.clear()
  self.notifications.clear()
  self.opened_urls.clear()
  self.windows.clear()
  self.windows.push({ id: "main", title: "Main", focused: true, })
  self.focused_window_id = "main"
}
