///|
/// Orientation for roving keyboard navigation (menus, tabs, trees, selects).
#derive(Eq, Debug)
pub(all) enum NavOrientation {
  Horizontal
  Vertical
  Both
}

///|
/// Result of handling a roving navigation key press on a list/tab/menu collection.
#derive(Eq, Debug)
pub(all) enum RovingKeyAction {
  Ignored
  MoveTo(Int32)
  Activate(Int32)
  Dismiss
}

///|
/// Compute the next index in `[0, count)` with optional wrap-around.
pub fn roving_next_index(
  current : Int32,
  count : Int32,
  wrap~ : Bool = true,
) -> Int32 {
  if count <= 0 {
    return -1
  }
  if current < 0 {
    return 0
  }
  if current + 1 < count {
    current + 1
  } else if wrap {
    0
  } else {
    count - 1
  }
}

///|
/// Compute the previous index in `[0, count)` with optional wrap-around.
pub fn roving_prev_index(
  current : Int32,
  count : Int32,
  wrap~ : Bool = true,
) -> Int32 {
  if count <= 0 {
    return -1
  }
  if current <= 0 {
    if wrap {
      count - 1
    } else {
      0
    }
  } else if current >= count {
    count - 1
  } else {
    current - 1
  }
}

///|
/// Interpret standard WAI-ARIA roving keyboard navigation keys:
/// - `ArrowRight`/`ArrowLeft` (Horizontal/Both) and `ArrowDown`/`ArrowUp` (Vertical/Both)
/// - `Home` / `End` jump to first / last item
/// - `Enter` / `Space` activate current item
/// - `Escape` dismisses overlays/menus/dialogs
pub fn handle_roving_key(
  key_code : UInt32,
  current : Int32,
  count : Int32,
  orientation~ : NavOrientation = NavOrientation::Vertical,
  wrap~ : Bool = true,
) -> RovingKeyAction {
  if key_code == @ui_protocol.KEY_ESCAPE {
    return RovingKeyAction::Dismiss
  }
  if count <= 0 {
    return RovingKeyAction::Ignored
  }
  if key_code == @ui_protocol.KEY_ENTER || key_code == @ui_protocol.KEY_SPACE {
    let clamped = if current < 0 {
      0
    } else if current >= count {
      count - 1
    } else {
      current
    }
    return RovingKeyAction::Activate(clamped)
  }
  if key_code == @ui_protocol.KEY_HOME {
    return RovingKeyAction::MoveTo(0)
  }
  if key_code == @ui_protocol.KEY_END {
    return RovingKeyAction::MoveTo(count - 1)
  }
  let allow_h = orientation == Horizontal || orientation == Both
  let allow_v = orientation == Vertical || orientation == Both
  if (allow_h && key_code == @ui_protocol.KEY_RIGHT) ||
    (allow_v && key_code == @ui_protocol.KEY_DOWN) {
    return RovingKeyAction::MoveTo(roving_next_index(current, count, wrap~))
  }
  if (allow_h && key_code == @ui_protocol.KEY_LEFT) ||
    (allow_v && key_code == @ui_protocol.KEY_UP) {
    return RovingKeyAction::MoveTo(roving_prev_index(current, count, wrap~))
  }
  RovingKeyAction::Ignored
}

///|
/// Modal focus-trap state cycling `Tab` / `Shift+Tab` exclusively within an ordered ring of
/// focusable slot keys and/or real engine `NodeId`s, and restoring focus cleanly on dismissal.
pub struct FocusTrapState {
  mut active : Bool
  mut focusable_ids : Array[String]
  mut focusable_nodes : Array[@ui_protocol.NodeId]
  mut current_index : Int32
  mut current_node_index : Int32
  mut restore_target : String?
  mut restore_node : @ui_protocol.NodeId?
}

///|
/// Construct a new `FocusTrapState`.
pub fn FocusTrapState::new(
  focusable_ids~ : Array[String] = [],
) -> FocusTrapState {
  {
    active: false,
    focusable_ids: focusable_ids.copy(),
    focusable_nodes: [],
    current_index: if focusable_ids.length() > 0 {
      0
    } else {
      -1
    },
    current_node_index: -1,
    restore_target: None,
    restore_node: None,
  }
}

///|
/// Register ordered real engine `NodeId`s that `Tab` / `Shift+Tab` should cycle focus between.
pub fn FocusTrapState::set_focusable_nodes(
  self : FocusTrapState,
  nodes : Array[@ui_protocol.NodeId],
) -> Unit {
  self.focusable_nodes = nodes.copy()
  if self.focusable_nodes.length() == 0 {
    self.current_node_index = -1
  } else if self.current_node_index < 0 ||
    self.current_node_index >= self.focusable_nodes.length() {
    self.current_node_index = 0
  }
}

///|
/// Activate the focus trap, optionally recording `restore_target` / `restore_node` to return focus to on close.
pub fn FocusTrapState::activate(
  self : FocusTrapState,
  restore_target? : String,
  restore_node? : @ui_protocol.NodeId,
) -> Unit {
  self.active = true
  self.restore_target = restore_target
  if restore_node is Some(rn) {
    self.restore_node = Some(rn)
  }
  if self.focusable_ids.length() > 0 {
    self.current_index = 0
  } else {
    self.current_index = -1
  }
  if self.focusable_nodes.length() > 0 {
    self.current_node_index = 0
    @ui_protocol.request_focus(self.focusable_nodes[0])
  } else {
    self.current_node_index = -1
  }
}

///|
/// Deactivate the focus trap, restore engine focus to `restore_node` if set,
/// and return the previously recorded string restore target, if any.
pub fn FocusTrapState::deactivate(self : FocusTrapState) -> String? {
  self.active = false
  let prev = self.restore_target
  self.restore_target = None
  if self.restore_node is Some(rn) {
    self.restore_node = None
    @ui_protocol.request_focus(rn)
  }
  prev
}

///|
/// Update the list of focusable member IDs inside the trapped modal region.
pub fn FocusTrapState::set_focusables(
  self : FocusTrapState,
  ids : Array[String],
) -> Unit {
  self.focusable_ids = ids.copy()
  if self.focusable_ids.length() == 0 {
    self.current_index = -1
  } else if self.current_index < 0 ||
    self.current_index >= self.focusable_ids.length() {
    self.current_index = 0
  }
}

///|
/// Return whether this focus trap is currently active.
pub fn FocusTrapState::is_active(self : FocusTrapState) -> Bool {
  self.active
}

///|
/// Return the currently focused member ID inside the trap, if any.
pub fn FocusTrapState::current_focus(self : FocusTrapState) -> String? {
  if !self.active ||
    self.current_index < 0 ||
    self.current_index >= self.focusable_ids.length() {
    None
  } else {
    Some(self.focusable_ids[self.current_index])
  }
}

///|
/// Handle a `Tab` or `Shift+Tab` key event within the trap, cycling both real engine
/// `focusable_nodes` (invoking `@ui_protocol.request_focus`) and string `focusable_ids`.
pub fn FocusTrapState::handle_tab(
  self : FocusTrapState,
  key_code : UInt32,
  modifiers : Byte,
) -> String? {
  if !self.active || key_code != @ui_protocol.KEY_TAB {
    return None
  }
  let shift = (modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()) != 0
  let nn = self.focusable_nodes.length()
  if nn > 0 {
    self.current_node_index = if shift {
      roving_prev_index(self.current_node_index, nn, wrap=true)
    } else {
      roving_next_index(self.current_node_index, nn, wrap=true)
    }
    @ui_protocol.request_focus(self.focusable_nodes[self.current_node_index])
  }
  let n = self.focusable_ids.length()
  if n == 0 {
    return None
  }
  self.current_index = if shift {
    roving_prev_index(self.current_index, n, wrap=true)
  } else {
    roving_next_index(self.current_index, n, wrap=true)
  }
  Some(self.focusable_ids[self.current_index])
}
