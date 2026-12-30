///|
/// Result of a spatial hit-test query matching a bound event handler.
#derive(Eq, Debug)
pub(all) struct HitResult {
  slot : Int32
  node_id : @ui_protocol.NodeId
  handler_id : @ui_protocol.HandlerId
  local_x : Float
  local_y : Float
}

///|
priv struct HitOverlay {
  slot : Int32
  z_index : Int32
  order : Int32
  ox : Float
  oy : Float
}

///|
fn sort_hit_overlays_desc(items : Array[HitOverlay]) -> Unit {
  let n = items.length()
  for i in 1..<n {
    let key = items[i]
    let mut j = i - 1
    while j >= 0 &&
          (
            items[j].z_index < key.z_index ||
            (items[j].z_index == key.z_index && items[j].order < key.order)
          ) {
      items[j + 1] = items[j]
      j = j - 1
    }
    items[j + 1] = key
  }
}

///|
fn NodeArena::is_slot_hidden_for_hit(self : NodeArena, slot : Int32) -> Bool {
  self.layout_style[slot].display == Some(@ui_protocol.DisplayMode::None) ||
  (self.slot_a11y_state_bits(slot) & @ui_protocol.A11Y_STATE_HIDDEN) != 0U
}

///|
fn NodeArena::collect_hit_overlays(
  self : NodeArena,
  slot : Int32,
  ox : Float,
  oy : Float,
  out : Array[HitOverlay],
) -> Unit {
  if slot < 0 || !self.alive[slot] || self.is_slot_hidden_for_hit(slot) {
    return
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Group {
    let mut child = self.first_child[slot]
    while child != -1 {
      self.collect_hit_overlays(child, ox, oy, out)
      child = self.next_sibling[child]
    }
    return
  }
  let lstyle = self.layout_style[slot]
  let is_fixed = lstyle.position == Some(@ui_protocol.PositionMode::Fixed)
  let base_ox = if is_fixed { (0.0 : Float) } else { ox }
  let base_oy = if is_fixed { (0.0 : Float) } else { oy }
  if lstyle.z_index is Some(z) && z > 0 {
    out.push({
      slot,
      z_index: z,
      order: out.length(),
      ox: base_ox,
      oy: base_oy,
    })
  }
  let tr = self.transform[slot]
  let child_ox = base_ox + tr.tx - Float::from_double(self.scroll_x[slot])
  let child_oy = base_oy + tr.ty - Float::from_double(self.scroll_y[slot])
  let mut child = self.first_child[slot]
  while child != -1 {
    self.collect_hit_overlays(child, child_ox, child_oy, out)
    child = self.next_sibling[child]
  }
}

///|
fn NodeArena::hit_test_slot(
  self : NodeArena,
  slot : Int32,
  px : Float,
  py : Float,
  kind_byte : Byte,
  skip_z : Bool,
) -> HitResult? {
  if slot < 0 || !self.alive[slot] || self.is_slot_hidden_for_hit(slot) {
    return None
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Group {
    let mut child = self.last_child[slot]
    while child != -1 {
      if self.hit_test_slot(child, px, py, kind_byte, skip_z) is Some(hit) {
        return Some(hit)
      }
      child = self.prev_sibling[child]
    }
    return None
  }
  let lstyle = self.layout_style[slot]
  if skip_z {
    if lstyle.z_index is Some(z) && z > 0 {
      return None
    }
  }
  let rect = self.layout_rect[slot]
  let tr = self.transform[slot]
  let adj_x = px - tr.tx
  let adj_y = py - tr.ty
  let inside = rect.contains(adj_x, adj_y)
  if !inside && self.node_kind[slot] == @ui_protocol.NodeKind::Scroll {
    return None
  }
  // Descend into children in reverse paint order (top-most child first).
  let child_px = adj_x + Float::from_double(self.scroll_x[slot])
  let child_py = adj_y + Float::from_double(self.scroll_y[slot])
  let mut child = self.last_child[slot]
  while child != -1 {
    if inside ||
      self.node_kind[child] == @ui_protocol.NodeKind::Group ||
      is_out_of_flow_position(self.layout_style[child]) {
      if self.hit_test_slot(child, child_px, child_py, kind_byte, true)
        is Some(hit) {
        return Some(hit)
      }
    }
    child = self.prev_sibling[child]
  }
  if !inside {
    return None
  }
  // Check if this node handles the requested event kind (event bubbling).
  match self.event_handlers[slot].get(kind_byte) {
    Some(hid) =>
      Some({
        slot,
        node_id: @ui_protocol.NodeId::new(self.slot_to_id[slot]),
        handler_id: @ui_protocol.HandlerId::new(hid),
        local_x: adj_x - rect.x,
        local_y: adj_y - rect.y,
      })
    None => None
  }
}

///|
fn NodeArena::hit_test_top_slot_recursive(
  self : NodeArena,
  slot : Int32,
  px : Float,
  py : Float,
  skip_z : Bool,
) -> Int32? {
  if slot < 0 || !self.alive[slot] || self.is_slot_hidden_for_hit(slot) {
    return None
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Group {
    let mut child = self.last_child[slot]
    while child != -1 {
      if self.hit_test_top_slot_recursive(child, px, py, skip_z) is Some(hit) {
        return Some(hit)
      }
      child = self.prev_sibling[child]
    }
    return None
  }
  let lstyle = self.layout_style[slot]
  if skip_z {
    if lstyle.z_index is Some(z) && z > 0 {
      return None
    }
  }
  let rect = self.layout_rect[slot]
  let tr = self.transform[slot]
  let adj_x = px - tr.tx
  let adj_y = py - tr.ty
  let inside = rect.contains(adj_x, adj_y)
  if !inside && self.node_kind[slot] == @ui_protocol.NodeKind::Scroll {
    return None
  }
  let child_px = adj_x + Float::from_double(self.scroll_x[slot])
  let child_py = adj_y + Float::from_double(self.scroll_y[slot])
  let mut child = self.last_child[slot]
  while child != -1 {
    if inside ||
      self.node_kind[child] == @ui_protocol.NodeKind::Group ||
      is_out_of_flow_position(self.layout_style[child]) {
      if self.hit_test_top_slot_recursive(child, child_px, child_py, true)
        is Some(hit) {
        return Some(hit)
      }
    }
    child = self.prev_sibling[child]
  }
  if inside {
    Some(slot)
  } else {
    None
  }
}

///|
/// Find the top-most live non-Group node slot containing `(x, y)` (for native hover/press tracking).
pub fn NodeArena::hit_test_top_slot(
  self : NodeArena,
  x : Float,
  y : Float,
) -> Int32? {
  if self.root_slot == -1 {
    return None
  }
  let overlays : Array[HitOverlay] = []
  self.collect_hit_overlays(self.root_slot, 0.0, 0.0, overlays)
  if overlays.length() > 0 {
    sort_hit_overlays_desc(overlays)
    for ov in overlays {
      if self.hit_test_top_slot_recursive(ov.slot, x - ov.ox, y - ov.oy, false)
        is Some(hit) {
        return Some(hit)
      }
    }
  }
  self.hit_test_top_slot_recursive(self.root_slot, x, y, true)
}

///|
/// Hit-test the retained tree for the top-most node at `(x, y)` handling `kind`.
pub fn NodeArena::hit_test(
  self : NodeArena,
  x : Float,
  y : Float,
  kind : @ui_protocol.EventKind,
) -> HitResult? {
  if self.root_slot == -1 {
    return None
  }
  let kind_byte = kind.to_byte()
  let overlays : Array[HitOverlay] = []
  self.collect_hit_overlays(self.root_slot, 0.0, 0.0, overlays)
  if overlays.length() > 0 {
    sort_hit_overlays_desc(overlays)
    for ov in overlays {
      if self.hit_test_slot(ov.slot, x - ov.ox, y - ov.oy, kind_byte, false)
        is Some(hit) {
        return Some(hit)
      }
    }
  }
  self.hit_test_slot(self.root_slot, x, y, kind_byte, true)
}

///|
fn NodeArena::hit_test_scroll_recursive(
  self : NodeArena,
  slot : Int32,
  px : Float,
  py : Float,
  skip_z : Bool,
) -> Int32? {
  if slot < 0 || !self.alive[slot] || self.is_slot_hidden_for_hit(slot) {
    return None
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Group {
    let mut child = self.last_child[slot]
    while child != -1 {
      if self.hit_test_scroll_recursive(child, px, py, skip_z) is Some(found) {
        return Some(found)
      }
      child = self.prev_sibling[child]
    }
    return None
  }
  let lstyle = self.layout_style[slot]
  if skip_z {
    if lstyle.z_index is Some(z) && z > 0 {
      return None
    }
  }
  let rect = self.layout_rect[slot]
  let tr = self.transform[slot]
  let adj_x = px - tr.tx
  let adj_y = py - tr.ty
  let inside = rect.contains(adj_x, adj_y)
  if !inside && self.node_kind[slot] == @ui_protocol.NodeKind::Scroll {
    return None
  }
  let child_px = adj_x + Float::from_double(self.scroll_x[slot])
  let child_py = adj_y + Float::from_double(self.scroll_y[slot])
  let mut child = self.last_child[slot]
  while child != -1 {
    if inside ||
      self.node_kind[child] == @ui_protocol.NodeKind::Group ||
      is_out_of_flow_position(self.layout_style[child]) {
      if self.hit_test_scroll_recursive(child, child_px, child_py, true)
        is Some(found) {
        return Some(found)
      }
    }
    child = self.prev_sibling[child]
  }
  if inside && self.node_kind[slot] == @ui_protocol.NodeKind::Scroll {
    Some(slot)
  } else {
    None
  }
}

///|
/// Find the deepest `Scroll` container slot containing `(x, y)`.
pub fn NodeArena::hit_test_scroll_slot(
  self : NodeArena,
  x : Float,
  y : Float,
) -> Int32? {
  if self.root_slot == -1 {
    return None
  }
  let overlays : Array[HitOverlay] = []
  self.collect_hit_overlays(self.root_slot, 0.0, 0.0, overlays)
  if overlays.length() > 0 {
    sort_hit_overlays_desc(overlays)
    for ov in overlays {
      if self.hit_test_scroll_recursive(ov.slot, x - ov.ox, y - ov.oy, false)
        is Some(found) {
        return Some(found)
      }
    }
  }
  self.hit_test_scroll_recursive(self.root_slot, x, y, true)
}
