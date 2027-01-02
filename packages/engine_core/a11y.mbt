///|
/// Immutable accessibility node synthesized from the retained `NodeArena`.
/// Aligns with AccessKit, Windows UI Automation (UIA), and Linux AT-SPI semantics,
/// and projects Kaguya's `test_id`, component metadata, generation, and interaction states
/// for deterministic Agent automation.
#derive(Eq, Debug)
pub(all) struct A11yNode {
  id : @ui_protocol.NodeId
  generation : UInt32
  test_id : String
  component_id : String
  instance_path : String
  role : @ui_protocol.A11yRole
  label : String
  value : String
  description : String
  bounds : Rect
  children : Array[@ui_protocol.NodeId]
  state_bits : UInt32
  focused : Bool
  hovered : Bool
  pressed : Bool
  expanded : Bool
  disabled : Bool
  read_only : Bool
  caret : Int32
  selection_start : Int32
  selection_end : Int32
  actions : Array[String]
}

///|
/// Full semantic accessibility tree snapshot rooted at the active window container.
#derive(Eq, Debug)
pub(all) struct A11yTreeSnapshot {
  root_id : @ui_protocol.NodeId
  focus_id : @ui_protocol.NodeId?
  nodes : Array[A11yNode]
}

///|
/// Incremental delta between two `A11yTreeSnapshot`s, ready for OS bridges (UIA / AT-SPI / AccessKit).
#derive(Eq, Debug)
pub(all) struct A11yTreeUpdate {
  root_id : @ui_protocol.NodeId
  focus_id : @ui_protocol.NodeId?
  updated_nodes : Array[A11yNode]
  removed_ids : Array[@ui_protocol.NodeId]
  focus_changed : Bool
  /// Live-region screen reader announcements `(message, is_assertive)`.
  live_announcements : Array[(String, Bool)]
}

///|
/// Return true when an incremental `A11yTreeUpdate` contains no changes.
pub fn A11yTreeUpdate::is_empty(self : A11yTreeUpdate) -> Bool {
  self.updated_nodes.length() == 0 &&
  self.removed_ids.length() == 0 &&
  !self.focus_changed &&
  self.live_announcements.length() == 0
}

///|
/// Convert an `A11yRole` into its canonical AccessKit / ARIA role identifier.
pub fn a11y_role_name(role : @ui_protocol.A11yRole) -> String {
  match role {
    Window => "Window"
    GenericContainer => "GenericContainer"
    Group => "Group"
    Button => "Button"
    Text => "Label"
    TextInput => "TextInput"
    MultilineTextInput => "MultilineTextInput"
    ScrollView => "ScrollView"
    List => "List"
    ListItem => "ListItem"
    Image => "Image"
    Heading => "Heading"
    CheckBox => "CheckBox"
    Switch => "Switch"
    Link => "Link"
    Dialog => "Dialog"
    Alert => "Alert"
    RadioButton => "RadioButton"
    RadioGroup => "RadioGroup"
    Slider => "Slider"
    ProgressBar => "ProgressBar"
    Tab => "Tab"
    TabList => "TabList"
    ComboBox => "ComboBox"
    Menu => "Menu"
    MenuItem => "MenuItem"
  }
}

///|
fn a11y_json_escape(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 4)
  for ch in s {
    match ch {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn write_a11y_node_json(sb : StringBuilder, n : A11yNode) -> Unit {
  sb.write_string(
    "{\"id\":\{n.id.value},\"generation\":\{n.generation},\"role\":\"\{a11y_role_name(n.role)}\"",
  )
  if n.test_id.length() > 0 {
    sb.write_string(",\"testId\":\"\{a11y_json_escape(n.test_id)}\"")
  }
  if n.component_id.length() > 0 {
    sb.write_string(",\"componentId\":\"\{a11y_json_escape(n.component_id)}\"")
  }
  if n.instance_path.length() > 0 {
    sb.write_string(
      ",\"instancePath\":\"\{a11y_json_escape(n.instance_path)}\"",
    )
  }
  let is_secret = (n.state_bits & @ui_protocol.A11Y_STATE_SECRET) != 0U
  if n.label.length() > 0 {
    sb.write_string(",\"name\":\"\{a11y_json_escape(n.label)}\"")
  }
  if is_secret {
    sb.write_string(",\"value\":\"[redacted]\",\"secret\":true")
  } else if n.value.length() > 0 {
    sb.write_string(",\"value\":\"\{a11y_json_escape(n.value)}\"")
  }
  if n.description.length() > 0 {
    sb.write_string(",\"description\":\"\{a11y_json_escape(n.description)}\"")
  }
  let x0 = n.bounds.x.to_double()
  let y0 = n.bounds.y.to_double()
  let x1 = (n.bounds.x + n.bounds.width).to_double()
  let y1 = (n.bounds.y + n.bounds.height).to_double()
  sb.write_string(
    ",\"bounds\":{\"x0\":\{x0},\"y0\":\{y0},\"x1\":\{x1},\"y1\":\{y1}}",
  )
  if n.focused {
    sb.write_string(",\"focused\":true")
  }
  if n.hovered {
    sb.write_string(",\"hovered\":true")
  }
  if n.pressed {
    sb.write_string(",\"pressed\":true")
  }
  if n.expanded {
    sb.write_string(",\"expanded\":true")
  }
  if n.disabled {
    sb.write_string(",\"disabled\":true")
  }
  if n.read_only {
    sb.write_string(",\"readOnly\":true")
  }
  if (n.state_bits & @ui_protocol.A11Y_STATE_INVALID) != 0U {
    sb.write_string(",\"invalid\":true")
  }
  if (n.state_bits & @ui_protocol.A11Y_STATE_DESTRUCTIVE) != 0U {
    sb.write_string(",\"destructive\":true")
  }
  if (n.state_bits & @ui_protocol.A11Y_STATE_CAN_SCROLL_Y) != 0U {
    sb.write_string(",\"canScrollY\":true")
  }
  if (n.state_bits & @ui_protocol.A11Y_STATE_CHECKED) != 0U {
    sb.write_string(",\"toggled\":\"true\"")
  }
  if (n.state_bits & @ui_protocol.A11Y_STATE_LIVE_ASSERTIVE) != 0U {
    sb.write_string(",\"live\":\"assertive\"")
  } else if (n.state_bits & @ui_protocol.A11Y_STATE_LIVE_POLITE) != 0U {
    sb.write_string(",\"live\":\"polite\"")
  }
  if n.role == @ui_protocol.A11yRole::TextInput ||
    n.role == @ui_protocol.A11yRole::MultilineTextInput {
    sb.write_string(
      ",\"textSelection\":{\"caret\":\{n.caret},\"start\":\{n.selection_start},\"end\":\{n.selection_end}}",
    )
  }
  if n.children.length() > 0 {
    sb.write_string(",\"children\":[")
    for i in 0..<n.children.length() {
      if i > 0 {
        sb.write_char(',')
      }
      sb.write_string("\{n.children[i].value}")
    }
    sb.write_char(']')
  }
  if n.actions.length() > 0 {
    sb.write_string(",\"actions\":[")
    for i in 0..<n.actions.length() {
      if i > 0 {
        sb.write_char(',')
      }
      sb.write_string("\"\{n.actions[i]}\"")
    }
    sb.write_char(']')
  }
  sb.write_char('}')
}

///|
/// Serialize the full `A11yTreeSnapshot` into AccessKit-compatible `TreeUpdate` JSON.
pub fn A11yTreeSnapshot::to_accesskit_json(self : A11yTreeSnapshot) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("{\"nodes\":[")
  for i in 0..<self.nodes.length() {
    if i > 0 {
      sb.write_char(',')
    }
    write_a11y_node_json(sb, self.nodes[i])
  }
  sb.write_string("],\"tree\":{\"root\":\{self.root_id.value}},\"focus\":")
  match self.focus_id {
    Some(fid) => sb.write_string("\{fid.value}")
    None => sb.write_string("null")
  }
  sb.write_char('}')
  sb.to_string()
}

///|
/// Serialize an incremental `A11yTreeUpdate` into AccessKit-compatible `TreeUpdate` JSON.
pub fn A11yTreeUpdate::to_accesskit_json(self : A11yTreeUpdate) -> String {
  let sb = StringBuilder(capacity=256)
  sb.write_string("{\"nodes\":[")
  for i in 0..<self.updated_nodes.length() {
    if i > 0 {
      sb.write_char(',')
    }
    write_a11y_node_json(sb, self.updated_nodes[i])
  }
  sb.write_string("],\"removed\":[")
  for i in 0..<self.removed_ids.length() {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string("\{self.removed_ids[i].value}")
  }
  sb.write_string("],\"tree\":{\"root\":\{self.root_id.value}},\"focus\":")
  match self.focus_id {
    Some(fid) => sb.write_string("\{fid.value}")
    None => sb.write_string("null")
  }
  sb.write_char('}')
  sb.to_string()
}

///|
/// Look up an `A11yNode` by protocol `NodeId`.
pub fn A11yTreeSnapshot::find_node(
  self : A11yTreeSnapshot,
  id : @ui_protocol.NodeId,
) -> A11yNode? {
  for n in self.nodes {
    if n.id == id {
      return Some(n)
    }
  }
  None
}

///|
/// Look up the first `A11yNode` matching `label`.
pub fn A11yTreeSnapshot::find_by_label(
  self : A11yTreeSnapshot,
  label : String,
) -> A11yNode? {
  for n in self.nodes {
    if n.label == label {
      return Some(n)
    }
  }
  None
}

///|
/// Look up the first `A11yNode` matching `test_id`.
pub fn A11yTreeSnapshot::find_by_test_id(
  self : A11yTreeSnapshot,
  test_id : String,
) -> A11yNode? {
  if test_id.length() == 0 {
    return None
  }
  for n in self.nodes {
    if n.test_id == test_id {
      return Some(n)
    }
  }
  None
}

///|
/// Format the semantic accessibility tree as a deterministic indented snapshot string.
pub fn A11yTreeSnapshot::dump(self : A11yTreeSnapshot) -> String {
  if self.nodes.length() == 0 {
    return "<empty-a11y>"
  }
  let by_id : Map[UInt32, A11yNode] = Map([])
  for n in self.nodes {
    by_id[n.id.value] = n
  }
  let sb = StringBuilder(capacity=256)
  fn visit(id : @ui_protocol.NodeId, depth : Int32) -> Unit {
    match by_id.get(id.value) {
      None => ()
      Some(n) => {
        for _ in 0..<depth {
          sb.write_string("  ")
        }
        sb.write_string(a11y_role_name(n.role))
        sb.write_string("#\{n.id.value}")
        if n.test_id.length() > 0 {
          sb.write_string(" @\{n.test_id}")
        }
        if n.label.length() > 0 {
          sb.write_string(" name=\"\{n.label}\"")
        }
        let is_secret = (n.state_bits & @ui_protocol.A11Y_STATE_SECRET) != 0U
        if is_secret {
          sb.write_string(" value=\"[redacted]\" [secret]")
        } else if n.value.length() > 0 {
          sb.write_string(" value=\"\{n.value}\"")
        }
        if n.focused {
          sb.write_string(" [focused]")
        }
        if n.hovered {
          sb.write_string(" [hovered]")
        }
        if n.pressed {
          sb.write_string(" [pressed]")
        }
        if n.expanded {
          sb.write_string(" [expanded]")
        }
        if n.disabled {
          sb.write_string(" [disabled]")
        }
        if n.read_only {
          sb.write_string(" [readonly]")
        }
        sb.write_char('\n')
        for cid in n.children {
          visit(cid, depth + 1)
        }
      }
    }
  }
  visit(self.root_id, 0)
  sb.to_string()
}

///|
fn NodeArena::slot_a11y_state_bits(self : NodeArena, slot : Int32) -> UInt32 {
  match self.a11y_props.get(slot) {
    Some(p) =>
      match p.state_bits {
        Some(b) => b
        None => @ui_protocol.A11Y_STATE_NONE
      }
    None => @ui_protocol.A11Y_STATE_NONE
  }
}

///|
fn NodeArena::slot_a11y_hidden(self : NodeArena, slot : Int32) -> Bool {
  self.layout_style[slot].display == Some(@ui_protocol.DisplayMode::None) ||
  (self.slot_a11y_state_bits(slot) & @ui_protocol.A11Y_STATE_HIDDEN) != 0U
}

///|
fn NodeArena::resolve_slot_a11y_role(
  self : NodeArena,
  slot : Int32,
  is_root : Bool,
) -> @ui_protocol.A11yRole {
  if self.a11y_props.get(slot) is Some(p) && p.role is Some(r) {
    return r
  }
  if is_root {
    return @ui_protocol.A11yRole::Window
  }
  match self.node_kind[slot] {
    @ui_protocol.NodeKind::Text => @ui_protocol.A11yRole::Text
    @ui_protocol.NodeKind::Image => @ui_protocol.A11yRole::Image
    @ui_protocol.NodeKind::Scroll => @ui_protocol.A11yRole::ScrollView
    @ui_protocol.NodeKind::Group => @ui_protocol.A11yRole::Group
    _ =>
      if self.event_handlers[slot].contains(
          @ui_protocol.EventKind::Click.to_byte(),
        ) {
        @ui_protocol.A11yRole::Button
      } else {
        @ui_protocol.A11yRole::GenericContainer
      }
  }
}

///|
fn NodeArena::find_editable_text_descendant(
  self : NodeArena,
  slot : Int32,
) -> Int32 {
  if self.node_kind[slot] == @ui_protocol.NodeKind::Text {
    return slot
  }
  let mut c = self.first_child[slot]
  while c != -1 {
    if self.alive[c] {
      if self.node_kind[c] == @ui_protocol.NodeKind::Text {
        return c
      }
      let nested = self.find_editable_text_descendant(c)
      if nested != -1 {
        return nested
      }
    }
    c = self.next_sibling[c]
  }
  -1
}

///|
fn NodeArena::collect_a11y_children(
  self : NodeArena,
  slot : Int32,
  has_scroll_ancestor : Bool,
  out_child_ids : Array[@ui_protocol.NodeId],
  out_nodes : Array[A11yNode],
) -> Unit {
  let child_has_scroll = has_scroll_ancestor ||
    self.node_kind[slot] == @ui_protocol.NodeKind::Scroll
  let mut child = self.first_child[slot]
  while child != -1 {
    if self.alive[child] && !self.slot_a11y_hidden(child) {
      if self.node_kind[child] == @ui_protocol.NodeKind::Group {
        // Transparent Group flattens children directly into the semantic parent.
        self.collect_a11y_children(
          child, child_has_scroll, out_child_ids, out_nodes,
        )
      } else {
        out_child_ids.push(@ui_protocol.NodeId::new(self.slot_to_id[child]))
        self.emit_a11y_slot(child, false, child_has_scroll, out_nodes)
      }
    }
    child = self.next_sibling[child]
  }
}

///|
fn NodeArena::emit_a11y_slot(
  self : NodeArena,
  slot : Int32,
  is_root : Bool,
  has_scroll_ancestor : Bool,
  out_nodes : Array[A11yNode],
) -> Unit {
  if slot < 0 || !self.alive[slot] || self.slot_a11y_hidden(slot) {
    return
  }
  let props = self.a11y_props.get(slot)
  let role = self.resolve_slot_a11y_role(slot, is_root)
  let state_bits = self.slot_a11y_state_bits(slot)
  let disabled = (state_bits & @ui_protocol.A11Y_STATE_DISABLED) != 0U ||
    (self.inter_state[slot].to_int() & INTER_DISABLED.to_int()) != 0
  let read_only = (state_bits & @ui_protocol.A11Y_STATE_READ_ONLY) != 0U
  let focused = self.focused_slot == slot
  let hovered = (self.inter_state[slot].to_int() & INTER_HOVER.to_int()) != 0
  let pressed = (self.inter_state[slot].to_int() & INTER_PRESSED.to_int()) != 0
  let expanded = (state_bits & @ui_protocol.A11Y_STATE_EXPANDED) != 0U
  let label = match props {
    Some(p) =>
      match p.label {
        Some(l) => l
        None =>
          if self.node_kind[slot] == @ui_protocol.NodeKind::Text {
            self.text_content[slot]
          } else {
            ""
          }
      }
    None =>
      if self.node_kind[slot] == @ui_protocol.NodeKind::Text {
        self.text_content[slot]
      } else {
        ""
      }
  }
  let value = match props {
    Some(p) =>
      match p.value {
        Some(v) => v
        None => ""
      }
    None => ""
  }
  let description = match props {
    Some(p) =>
      match p.description {
        Some(d) => d
        None => ""
      }
    None => ""
  }
  let (caret, sel_s, sel_e) = if role == @ui_protocol.A11yRole::TextInput ||
    role == @ui_protocol.A11yRole::MultilineTextInput {
    let tslot = self.find_editable_text_descendant(slot)
    if tslot >= 0 {
      (
        self.caret_pos[tslot],
        self.selection_start[tslot],
        self.selection_end[tslot],
      )
    } else {
      (
        self.caret_pos[slot],
        self.selection_start[slot],
        self.selection_end[slot],
      )
    }
  } else {
    (self.caret_pos[slot], self.selection_start[slot], self.selection_end[slot])
  }
  let actions : Array[String] = []
  let has_click = self.event_handlers[slot].contains(
    @ui_protocol.EventKind::Click.to_byte(),
  )
  let focusable = (state_bits & @ui_protocol.A11Y_STATE_FOCUSABLE) != 0U ||
    has_click ||
    role == @ui_protocol.A11yRole::TextInput ||
    role == @ui_protocol.A11yRole::MultilineTextInput
  if !disabled && focusable {
    actions.push("focus")
  }
  if !disabled && has_click {
    actions.push("click")
  }
  if !disabled &&
    !read_only &&
    (
      role == @ui_protocol.A11yRole::TextInput ||
      role == @ui_protocol.A11yRole::MultilineTextInput
    ) {
    actions.push("set_value")
    actions.push("insert_text")
    actions.push("set_text_selection")
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Scroll {
    actions.push("scroll_up")
    actions.push("scroll_down")
    actions.push("scroll_page")
    if role == @ui_protocol.A11yRole::List {
      actions.push("scroll_to_index")
    }
  }
  if !disabled && expanded {
    actions.push("collapse")
  }
  if has_scroll_ancestor {
    actions.push("scroll_into_view")
  }
  let child_ids : Array[@ui_protocol.NodeId] = []
  // Reserve slot in pre-order before recursing so parent always precedes children.
  out_nodes.push({
    id: @ui_protocol.NodeId::new(self.slot_to_id[slot]),
    generation: self.generations[slot],
    test_id: self.test_id[slot],
    component_id: self.component_id[slot],
    instance_path: self.instance_path[slot],
    role,
    label,
    value,
    description,
    bounds: self.slot_screen_rect(slot),
    children: child_ids,
    state_bits,
    focused,
    hovered,
    pressed,
    expanded,
    disabled,
    read_only,
    caret,
    selection_start: sel_s,
    selection_end: sel_e,
    actions,
  })
  self.collect_a11y_children(slot, has_scroll_ancestor, child_ids, out_nodes)
}

///|
/// Build a complete deterministic accessibility semantic tree snapshot from the retained arena.
pub fn NodeArena::build_a11y_tree(self : NodeArena) -> A11yTreeSnapshot {
  if self.root_slot == -1 || !self.alive[self.root_slot] {
    return {
      root_id: @ui_protocol.NodeId::invalid(),
      focus_id: None,
      nodes: [],
    }
  }
  let nodes : Array[A11yNode] = Array(
    capacity=if self.live_count > 16 { self.live_count } else { 16 },
  )
  self.emit_a11y_slot(self.root_slot, true, false, nodes)
  let root_id = @ui_protocol.NodeId::new(self.slot_to_id[self.root_slot])
  let focus_id = self.focused_node_id()
  { root_id, focus_id, nodes, }
}

///|
fn NodeArena::slot_local_active_opacity(
  self : NodeArena,
  slot : Int32,
) -> Float {
  let gen = self.generations[slot]
  if self.animations.active_target_for(slot, gen, ANIM_PROP_OPACITY) is Some(t) {
    return clamp_f32(t, 0.0, 1.0)
  }
  match self.visual_style[slot].opacity {
    Some(o) => clamp_f32(o, 0.0, 1.0)
    None => (1.0 : Float)
  }
}

///|
fn NodeArena::slot_active_opacity(self : NodeArena, slot : Int32) -> Float {
  let mut eff : Float = 1.0
  let mut cur = slot
  let mut depth = 0
  while cur >= 0 && cur < self.alive.length() && self.alive[cur] && depth < 256 {
    if self.slot_a11y_hidden(cur) {
      return 0.0
    }
    eff = eff * self.slot_local_active_opacity(cur)
    if eff <= (0.05 : Float) {
      return eff
    }
    cur = self.parent[cur]
    depth = depth + 1
  }
  if cur >= 0 && (cur >= self.alive.length() || !self.alive[cur]) {
    return 0.0
  }
  eff
}

///|
fn NodeArena::slot_rendered_opacity(self : NodeArena, slot : Int32) -> Float {
  let mut eff : Float = 1.0
  let mut cur = slot
  let mut depth = 0
  while cur >= 0 && cur < self.alive.length() && self.alive[cur] && depth < 256 {
    if self.slot_a11y_hidden(cur) {
      return 0.0
    }
    match self.visual_style[cur].opacity {
      Some(o) => eff = eff * clamp_f32(o, 0.0, 1.0)
      None => ()
    }
    if eff <= (0.05 : Float) {
      return eff
    }
    cur = self.parent[cur]
    depth = depth + 1
  }
  if cur >= 0 && (cur >= self.alive.length() || !self.alive[cur]) {
    return 0.0
  }
  eff
}

///|
fn NodeArena::slot_is_descendant_of(
  self : NodeArena,
  slot : Int32,
  ancestor : Int32,
) -> Bool {
  if slot < 0 || ancestor < 0 {
    return false
  }
  let mut cur = slot
  let mut depth = 0
  while cur >= 0 && cur < self.alive.length() && self.alive[cur] && depth < 256 {
    if cur == ancestor {
      return true
    }
    cur = self.parent[cur]
    depth = depth + 1
  }
  false
}

///|
fn NodeArena::find_direct_key_handler_child(
  self : NodeArena,
  slot : Int32,
  parent_opacity : Float,
) -> Int32 {
  let key_down_byte = @ui_protocol.EventKind::KeyDown.to_byte()
  let mut fallback = -1
  let mut child = self.first_child[slot]
  while child != -1 {
    if self.alive[child] &&
      !self.slot_a11y_hidden(child) &&
      self.visual_style[child].pointer_events_none != Some(true) {
      let child_op = parent_opacity * self.slot_local_active_opacity(child)
      if child_op > (0.05 : Float) {
        if self.node_kind[child] == @ui_protocol.NodeKind::Group {
          let nested = self.find_direct_key_handler_child(child, child_op)
          if nested != -1 {
            if self.resolve_slot_a11y_role(nested, false) ==
              @ui_protocol.A11yRole::Dialog {
              return nested
            }
            if fallback == -1 {
              fallback = nested
            }
          }
        } else if self.event_handlers[child].contains(key_down_byte) {
          if self.resolve_slot_a11y_role(child, false) ==
            @ui_protocol.A11yRole::Dialog {
            return child
          }
          if fallback == -1 {
            fallback = child
          }
        }
      }
    }
    child = self.next_sibling[child]
  }
  fallback
}

///|
/// Find the topmost visible active overlay (`z_index > 0`) with a `KeyDown` handler
/// on itself or a direct child, ordered by highest `(z_index, tree_order)`.
/// Returns `Some((overlay_root_slot, handler_slot))`.
fn NodeArena::find_topmost_active_key_overlay(
  self : NodeArena,
) -> (Int32, Int32)? {
  if self.root_slot == -1 || !self.alive[self.root_slot] {
    return None
  }
  let key_down_byte = @ui_protocol.EventKind::KeyDown.to_byte()
  let mut best_root : Int32 = -1
  let mut best_handler : Int32 = -1
  let mut best_z : Int32 = -1
  let mut best_order : Int32 = -1
  let mut order : Int32 = 0
  fn walk(slot : Int32, acc_opacity : Float) -> Unit {
    if slot < 0 ||
      !self.alive[slot] ||
      self.slot_a11y_hidden(slot) ||
      self.visual_style[slot].pointer_events_none == Some(true) {
      return
    }
    let next_op = acc_opacity * self.slot_local_active_opacity(slot)
    if next_op <= (0.05 : Float) {
      return
    }
    let my_order = order
    order = order + 1
    if self.layout_style[slot].z_index is Some(z) && z > 0 {
      let child_handler = self.find_direct_key_handler_child(slot, next_op)
      let handler_slot = if child_handler != -1 {
        child_handler
      } else if self.event_handlers[slot].contains(key_down_byte) {
        let self_role = self.resolve_slot_a11y_role(
          slot,
          slot == self.root_slot,
        )
        let is_plain_control = match self_role {
          @ui_protocol.A11yRole::Button
          | @ui_protocol.A11yRole::Link
          | @ui_protocol.A11yRole::Tab
          | @ui_protocol.A11yRole::CheckBox
          | @ui_protocol.A11yRole::Switch
          | @ui_protocol.A11yRole::RadioButton
          | @ui_protocol.A11yRole::Slider => true
          _ => false
        }
        if is_plain_control {
          -1
        } else {
          slot
        }
      } else {
        -1
      }
      if handler_slot != -1 &&
        (
          best_root == -1 ||
          z > best_z ||
          (z == best_z && my_order >= best_order)
        ) {
        best_root = slot
        best_handler = handler_slot
        best_z = z
        best_order = my_order
      }
    }
    let mut c = self.first_child[slot]
    while c != -1 {
      walk(c, next_op)
      c = self.next_sibling[c]
    }
  }
  walk(self.root_slot, 1.0)
  if best_root != -1 {
    Some((best_root, best_handler))
  } else {
    None
  }
}

///|
/// Find the topmost visible active `A11yRole::Dialog` slot for Focus Trap scoping,
/// ordered by highest effective `(z_index, tree_order)`.
fn NodeArena::find_topmost_active_dialog_slot(self : NodeArena) -> Int32 {
  if self.root_slot == -1 || !self.alive[self.root_slot] {
    return -1
  }
  let mut best_slot : Int32 = -1
  let mut best_z : Int32 = -1
  let mut best_order : Int32 = -1
  let mut order : Int32 = 0
  fn walk(slot : Int32, cur_z : Int32, acc_opacity : Float) -> Unit {
    if slot < 0 ||
      !self.alive[slot] ||
      self.slot_a11y_hidden(slot) ||
      self.visual_style[slot].pointer_events_none == Some(true) {
      return
    }
    let next_op = acc_opacity * self.slot_local_active_opacity(slot)
    if next_op <= (0.05 : Float) {
      return
    }
    let my_order = order
    order = order + 1
    let eff_z = match self.layout_style[slot].z_index {
      Some(z) if z > cur_z => z
      _ => cur_z
    }
    let role = self.resolve_slot_a11y_role(slot, slot == self.root_slot)
    if role == @ui_protocol.A11yRole::Dialog {
      if best_slot == -1 ||
        eff_z > best_z ||
        (eff_z == best_z && my_order >= best_order) {
        best_slot = slot
        best_z = eff_z
        best_order = my_order
      }
    }
    let mut c = self.first_child[slot]
    while c != -1 {
      walk(c, eff_z, next_op)
      c = self.next_sibling[c]
    }
  }
  walk(self.root_slot, 0, 1.0)
  best_slot
}

///|
fn is_interactive_focus_role(role : @ui_protocol.A11yRole) -> Bool {
  match role {
    @ui_protocol.A11yRole::Button
    | @ui_protocol.A11yRole::Link
    | @ui_protocol.A11yRole::TextInput
    | @ui_protocol.A11yRole::MultilineTextInput
    | @ui_protocol.A11yRole::CheckBox
    | @ui_protocol.A11yRole::Switch
    | @ui_protocol.A11yRole::ComboBox
    | @ui_protocol.A11yRole::Slider
    | @ui_protocol.A11yRole::Tab
    | @ui_protocol.A11yRole::RadioButton
    | @ui_protocol.A11yRole::MenuItem => true
    _ => false
  }
}

///|
/// Return all live, visible, non-disabled focusable node IDs in document pre-order
/// for keyboard accessibility (`Tab` / `Shift+Tab`) traversal.
/// When a visible modal `Dialog` is open, scopes traversal strictly to that dialog's subtree (Focus Trap).
pub fn NodeArena::focusable_node_ids(
  self : NodeArena,
) -> Array[@ui_protocol.NodeId] {
  let out : Array[@ui_protocol.NodeId] = []
  if self.root_slot == -1 || !self.alive[self.root_slot] {
    return out
  }
  let top_dialog = self.find_topmost_active_dialog_slot()
  let start_slot = if top_dialog != -1 { top_dialog } else { self.root_slot }
  fn walk(slot : Int32, acc_opacity : Float) -> Unit {
    if slot < 0 ||
      !self.alive[slot] ||
      self.slot_a11y_hidden(slot) ||
      self.visual_style[slot].pointer_events_none == Some(true) {
      return
    }
    let next_op = acc_opacity * self.slot_local_active_opacity(slot)
    if next_op <= (0.05 : Float) {
      return
    }
    let bits = self.slot_a11y_state_bits(slot)
    let disabled = (bits & @ui_protocol.A11Y_STATE_DISABLED) != 0U ||
      (self.inter_state[slot].to_int() & INTER_DISABLED.to_int()) != 0
    let explicit_role = match self.a11y_props.get(slot) {
      Some(p) => p.role
      None => None
    }
    let role = self.resolve_slot_a11y_role(slot, slot == self.root_slot)
    let has_click = self.event_handlers[slot].contains(
      @ui_protocol.EventKind::Click.to_byte(),
    )
    let is_backdrop_overlay = explicit_role is None &&
      (bits & @ui_protocol.A11Y_STATE_FOCUSABLE) == 0U &&
      self.layout_style[slot].position == Some(@ui_protocol.PositionMode::Fixed) &&
      (match self.layout_style[slot].z_index {
        Some(z) => z > 0
        None => false
      })
    let focusable = !disabled &&
      !is_backdrop_overlay &&
      is_interactive_focus_role(role) &&
      (
        (bits & @ui_protocol.A11Y_STATE_FOCUSABLE) != 0U ||
        has_click ||
        role == @ui_protocol.A11yRole::TextInput ||
        role == @ui_protocol.A11yRole::MultilineTextInput
      )
    if focusable {
      out.push(@ui_protocol.NodeId::new(self.slot_to_id[slot]))
    }
    let mut c = self.first_child[slot]
    while c != -1 {
      walk(c, next_op)
      c = self.next_sibling[c]
    }
  }
  walk(start_slot, 1.0)
  if top_dialog != -1 && out.length() == 0 {
    let bits = self.slot_a11y_state_bits(top_dialog)
    let disabled = (bits & @ui_protocol.A11Y_STATE_DISABLED) != 0U ||
      (self.inter_state[top_dialog].to_int() & INTER_DISABLED.to_int()) != 0
    if !disabled {
      out.push(@ui_protocol.NodeId::new(self.slot_to_id[top_dialog]))
    }
  }
  out
}

///|
/// Compute an incremental `A11yTreeUpdate` diff between `prev` and `next` snapshots,
/// including live-region screen reader announcements.
pub fn diff_a11y_trees(
  prev : A11yTreeSnapshot?,
  next : A11yTreeSnapshot,
) -> A11yTreeUpdate {
  let updated_nodes : Array[A11yNode] = []
  let removed_ids : Array[@ui_protocol.NodeId] = []
  let live_announcements : Array[(String, Bool)] = []
  match prev {
    None => {
      for n in next.nodes {
        updated_nodes.push(n)
        let assertive = (n.state_bits & @ui_protocol.A11Y_STATE_LIVE_ASSERTIVE) !=
          0U
        let polite = (n.state_bits & @ui_protocol.A11Y_STATE_LIVE_POLITE) != 0U
        if assertive || polite {
          let msg = if n.value.length() > 0 { n.value } else { n.label }
          if msg.length() > 0 {
            live_announcements.push((msg, assertive))
          }
        }
      }
      {
        root_id: next.root_id,
        focus_id: next.focus_id,
        updated_nodes,
        removed_ids,
        focus_changed: next.focus_id is Some(_),
        live_announcements,
      }
    }
    Some(old) => {
      let prev_map : Map[UInt32, A11yNode] = Map([])
      for n in old.nodes {
        prev_map[n.id.value] = n
      }
      let next_ids : Map[UInt32, Bool] = Map([])
      for n in next.nodes {
        next_ids[n.id.value] = true
        match prev_map.get(n.id.value) {
          Some(old_n) =>
            if old_n != n {
              updated_nodes.push(n)
              let assertive = (
                  n.state_bits & @ui_protocol.A11Y_STATE_LIVE_ASSERTIVE
                ) !=
                0U
              let polite = (n.state_bits & @ui_protocol.A11Y_STATE_LIVE_POLITE) !=
                0U
              if (assertive || polite) &&
                (old_n.label != n.label || old_n.value != n.value) {
                let msg = if n.value.length() > 0 { n.value } else { n.label }
                if msg.length() > 0 {
                  live_announcements.push((msg, assertive))
                }
              }
            }
          None => {
            updated_nodes.push(n)
            let assertive = (
                n.state_bits & @ui_protocol.A11Y_STATE_LIVE_ASSERTIVE
              ) !=
              0U
            let polite = (n.state_bits & @ui_protocol.A11Y_STATE_LIVE_POLITE) !=
              0U
            if assertive || polite {
              let msg = if n.value.length() > 0 { n.value } else { n.label }
              if msg.length() > 0 {
                live_announcements.push((msg, assertive))
              }
            }
          }
        }
      }
      for n in old.nodes {
        if !next_ids.contains(n.id.value) {
          removed_ids.push(n.id)
        }
      }
      {
        root_id: next.root_id,
        focus_id: next.focus_id,
        updated_nodes,
        removed_ids,
        focus_changed: old.focus_id != next.focus_id,
        live_announcements,
      }
    }
  }
}
