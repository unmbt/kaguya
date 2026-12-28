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
fn NodeArena::hit_test_slot(
  self : NodeArena,
  slot : Int32,
  px : Float,
  py : Float,
  kind_byte : Byte,
) -> HitResult? {
  if slot < 0 || !self.alive[slot] {
    return None
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Group {
    let mut child = self.last_child[slot]
    while child != -1 {
      if self.hit_test_slot(child, px, py, kind_byte) is Some(hit) {
        return Some(hit)
      }
      child = self.prev_sibling[child]
    }
    return None
  }
  let rect = self.layout_rect[slot]
  let tr = self.transform[slot]
  let adj_x = px - tr.tx
  let adj_y = py - tr.ty
  if !rect.contains(adj_x, adj_y) {
    return None
  }
  // Descend into children in reverse paint order (top-most child first).
  let child_px = adj_x + self.scroll_x[slot]
  let child_py = adj_y + self.scroll_y[slot]
  let mut child = self.last_child[slot]
  while child != -1 {
    if self.hit_test_slot(child, child_px, child_py, kind_byte) is Some(hit) {
      return Some(hit)
    }
    child = self.prev_sibling[child]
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
) -> Int32? {
  if slot < 0 || !self.alive[slot] {
    return None
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Group {
    let mut child = self.last_child[slot]
    while child != -1 {
      if self.hit_test_top_slot_recursive(child, px, py) is Some(hit) {
        return Some(hit)
      }
      child = self.prev_sibling[child]
    }
    return None
  }
  let rect = self.layout_rect[slot]
  let tr = self.transform[slot]
  let adj_x = px - tr.tx
  let adj_y = py - tr.ty
  if !rect.contains(adj_x, adj_y) {
    return None
  }
  let child_px = adj_x + self.scroll_x[slot]
  let child_py = adj_y + self.scroll_y[slot]
  let mut child = self.last_child[slot]
  while child != -1 {
    if self.hit_test_top_slot_recursive(child, child_px, child_py) is Some(hit) {
      return Some(hit)
    }
    child = self.prev_sibling[child]
  }
  Some(slot)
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
  self.hit_test_top_slot_recursive(self.root_slot, x, y)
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
  self.hit_test_slot(self.root_slot, x, y, kind.to_byte())
}

///|
fn NodeArena::hit_test_scroll_recursive(
  self : NodeArena,
  slot : Int32,
  px : Float,
  py : Float,
) -> Int32? {
  if slot < 0 || !self.alive[slot] {
    return None
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Group {
    let mut child = self.last_child[slot]
    while child != -1 {
      if self.hit_test_scroll_recursive(child, px, py) is Some(found) {
        return Some(found)
      }
      child = self.prev_sibling[child]
    }
    return None
  }
  let rect = self.layout_rect[slot]
  let tr = self.transform[slot]
  let adj_x = px - tr.tx
  let adj_y = py - tr.ty
  if !rect.contains(adj_x, adj_y) {
    return None
  }
  let child_px = adj_x + self.scroll_x[slot]
  let child_py = adj_y + self.scroll_y[slot]
  let mut child = self.last_child[slot]
  while child != -1 {
    if self.hit_test_scroll_recursive(child, child_px, child_py) is Some(found) {
      return Some(found)
    }
    child = self.prev_sibling[child]
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Scroll {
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
  self.hit_test_scroll_recursive(self.root_slot, x, y)
}
