///|
/// Flattened top-to-bottom hit-test rectangle describing frameless OS window drag regions
/// and native caption control buttons (`WM_NCHITTEST` / macOS / X11).
#derive(Eq, Debug)
pub(all) struct WindowHitRegion {
  rect : Rect
  region : @ui_protocol.WindowRegion
  control : @ui_protocol.WindowControl
}

///|
fn inverse_transform_point(
  rect : Rect,
  tr : @ui_protocol.Transform2D,
  px : Float,
  py : Float,
) -> (Float, Float) {
  let tx = px - tr.tx
  let ty = py - tr.ty
  let rot = tr.rotation.to_double()
  let has_rot = rot > 1.0e-5 || rot < -1.0e-5
  let has_scale = tr.sx != (1.0 : Float) || tr.sy != (1.0 : Float)
  if !has_rot && !has_scale {
    return (tx, ty)
  }
  let cx = (rect.x + rect.width * (0.5 : Float)).to_double()
  let cy = (rect.y + rect.height * (0.5 : Float)).to_double()
  let mut dx = tx.to_double() - cx
  let mut dy = ty.to_double() - cy
  if has_rot {
    let c = @math.cos(-rot)
    let s = @math.sin(-rot)
    let rx = dx * c - dy * s
    let ry = dx * s + dy * c
    dx = rx
    dy = ry
  }
  if has_scale {
    let sx = tr.sx.to_double()
    let sy = tr.sy.to_double()
    if sx > 1.0e-4 || sx < -1.0e-4 {
      dx = dx / sx
    }
    if sy > 1.0e-4 || sy < -1.0e-4 {
      dy = dy / sy
    }
  }
  (Float::from_double(cx + dx), Float::from_double(cy + dy))
}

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
  clip_rect : Rect?
  inherited_pe_none : Bool
}

///|
priv struct HitPathEntry {
  slot : Int32
  local_x : Float
  local_y : Float
}

///|
fn sort_hit_overlays_asc(items : Array[HitOverlay]) -> Unit {
  let n = items.length()
  for i in 1..<n {
    let key = items[i]
    let mut j = i - 1
    while j >= 0 &&
          (
            items[j].z_index > key.z_index ||
            (items[j].z_index == key.z_index && items[j].order > key.order)
          ) {
      items[j + 1] = items[j]
      j = j - 1
    }
    items[j + 1] = key
  }
}

///|
fn NodeArena::is_slot_hidden_from_tree(self : NodeArena, slot : Int32) -> Bool {
  self.layout_style[slot].display == Some(@ui_protocol.DisplayMode::None) ||
  (self.slot_a11y_state_bits(slot) & @ui_protocol.A11Y_STATE_HIDDEN) != 0U
}

///|
fn NodeArena::resolve_pointer_events_none(
  self : NodeArena,
  slot : Int32,
  inherited_pe_none : Bool,
) -> Bool {
  match self.visual_style[slot].pointer_events_none {
    Some(pe) => pe
    None => inherited_pe_none
  }
}

///|
fn NodeArena::is_slot_hidden_for_hit(self : NodeArena, slot : Int32) -> Bool {
  self.is_slot_hidden_from_tree(slot) ||
  self.visual_style[slot].pointer_events_none == Some(true)
}

///|
/// Collect direct child `z_index > 0` overlays from `slot` (mirroring `raster.mbt`'s
/// wave-based deferred overlay paint order). When `defer_z` is true and `slot` has
/// `z_index > 0`, it is pushed to `out` and recursion stops so nested `z_index > 0`
/// overlays inside it are collected in the next wave.
fn NodeArena::collect_hit_overlays(
  self : NodeArena,
  slot : Int32,
  ox : Float,
  oy : Float,
  active_clip : Rect?,
  inherited_pe_none : Bool,
  defer_z : Bool,
  out : Array[HitOverlay],
) -> Unit {
  if slot < 0 || !self.alive[slot] || self.is_slot_hidden_from_tree(slot) {
    return
  }
  let eff_pe_none = self.resolve_pointer_events_none(slot, inherited_pe_none)
  if self.node_kind[slot] == @ui_protocol.NodeKind::Group {
    let mut child = self.first_child[slot]
    while child != -1 {
      self.collect_hit_overlays(
        child, ox, oy, active_clip, eff_pe_none, true, out,
      )
      child = self.next_sibling[child]
    }
    return
  }
  let lstyle = self.layout_style[slot]
  let is_fixed = lstyle.position == Some(@ui_protocol.PositionMode::Fixed)
  let base_ox = if is_fixed { (0.0 : Float) } else { ox }
  let base_oy = if is_fixed { (0.0 : Float) } else { oy }
  let cur_clip : Rect? = if is_fixed { None } else { active_clip }
  if defer_z && lstyle.z_index is Some(z) && z > 0 {
    let overlay_clip : Rect? = if is_out_of_flow_position(lstyle) {
      None
    } else {
      cur_clip
    }
    out.push({
      slot,
      z_index: z,
      order: out.length(),
      ox: base_ox,
      oy: base_oy,
      clip_rect: overlay_clip,
      inherited_pe_none,
    })
    return
  }
  let tr = self.transform[slot]
  let do_clip = self.node_kind[slot] == @ui_protocol.NodeKind::Scroll ||
    self.visual_style[slot].clip_overflow == Some(true)
  let child_clip : Rect? = if do_clip {
    let r = self.layout_rect[slot]
    let sr : Rect = {
      x: r.x + base_ox + tr.tx,
      y: r.y + base_oy + tr.ty,
      width: r.width,
      height: r.height,
    }
    match cur_clip {
      Some(prev_cr) => Some(intersect_rect(prev_cr, sr))
      None => Some(sr)
    }
  } else {
    cur_clip
  }
  let child_ox = base_ox + tr.tx - Float::from_double(self.scroll_x[slot])
  let child_oy = base_oy + tr.ty - Float::from_double(self.scroll_y[slot])
  let mut child = self.first_child[slot]
  while child != -1 {
    self.collect_hit_overlays(
      child, child_ox, child_oy, child_clip, eff_pe_none, true, out,
    )
    child = self.next_sibling[child]
  }
}

///|
/// Phase-1 visual hit-test: locate the single top-most non-pass-through node at `(px, py)`
/// and record its ancestor chain (deepest target first) into `path`.
/// Implements CSS-standard `pointer_events_none` inheritance (descendants with
/// `pointer_events_none=Some(false)` opt back in) so opaque overlays/masks/cards never
/// allow pointer or wheel events to pierce through to siblings or lower `z_index` layers.
fn NodeArena::hit_test_top_path_recursive(
  self : NodeArena,
  slot : Int32,
  px : Float,
  py : Float,
  skip_z : Bool,
  inherited_pe_none : Bool,
  path : Array[HitPathEntry],
) -> Bool {
  if slot < 0 || !self.alive[slot] || self.is_slot_hidden_from_tree(slot) {
    return false
  }
  let eff_pe_none = self.resolve_pointer_events_none(slot, inherited_pe_none)
  if self.node_kind[slot] == @ui_protocol.NodeKind::Group {
    let mut child = self.last_child[slot]
    while child != -1 {
      if self.hit_test_top_path_recursive(
          child, px, py, skip_z, eff_pe_none, path,
        ) {
        return true
      }
      child = self.prev_sibling[child]
    }
    return false
  }
  let lstyle = self.layout_style[slot]
  if skip_z {
    if lstyle.z_index is Some(z) && z > 0 {
      return false
    }
  }
  let rect = self.layout_rect[slot]
  let tr = self.transform[slot]
  let (adj_x, adj_y) = inverse_transform_point(rect, tr, px, py)
  let inside = rect.contains(adj_x, adj_y)
  if !inside && self.node_kind[slot] == @ui_protocol.NodeKind::Scroll {
    return false
  }
  let child_px = adj_x + Float::from_double(self.scroll_x[slot])
  let child_py = adj_y + Float::from_double(self.scroll_y[slot])
  let mut child = self.last_child[slot]
  while child != -1 {
    if inside ||
      self.node_kind[child] == @ui_protocol.NodeKind::Group ||
      is_out_of_flow_position(self.layout_style[child]) {
      if self.hit_test_top_path_recursive(
          child, child_px, child_py, true, eff_pe_none, path,
        ) {
        path.push({ slot, local_x: adj_x - rect.x, local_y: adj_y - rect.y, })
        return true
      }
    }
    child = self.prev_sibling[child]
  }
  if inside && !eff_pe_none {
    path.push({ slot, local_x: adj_x - rect.x, local_y: adj_y - rect.y, })
    true
  } else {
    false
  }
}

///|
fn NodeArena::collect_hit_overlay_waves(
  self : NodeArena,
) -> Array[Array[HitOverlay]] {
  // Mirror `raster.mbt`'s wave-based deferred overlay paint order exactly so
  // hit-testing and window drag-region collection maintain 100% WYSIWYG parity
  // even for nested `z_index > 0` stacking layers.
  let waves : Array[Array[HitOverlay]] = [
    [
      {
        slot: self.root_slot,
        z_index: 0,
        order: 0,
        ox: 0.0,
        oy: 0.0,
        clip_rect: None,
        inherited_pe_none: false,
      },
    ],
  ]
  let mut w = 0
  while w < waves.length() && w < 64 {
    let next_wave : Array[HitOverlay] = []
    for ov in waves[w] {
      self.collect_hit_overlays(
        ov.slot,
        ov.ox,
        ov.oy,
        ov.clip_rect,
        ov.inherited_pe_none,
        false,
        next_wave,
      )
    }
    if next_wave.length() > 0 {
      sort_hit_overlays_asc(next_wave)
      waves.push(next_wave)
    }
    w = w + 1
  }
  waves
}

///|
fn NodeArena::hit_test_top_path(
  self : NodeArena,
  x : Float,
  y : Float,
) -> Array[HitPathEntry] {
  let path : Array[HitPathEntry] = []
  if self.root_slot == -1 {
    return path
  }
  let waves = self.collect_hit_overlay_waves()
  let mut wi = waves.length() - 1
  while wi >= 0 {
    let wave = waves[wi]
    let mut oi = wave.length() - 1
    while oi >= 0 {
      let ov = wave[oi]
      if !(ov.clip_rect is Some(cr) && !cr.contains(x, y)) {
        if self.hit_test_top_path_recursive(
            ov.slot,
            x - ov.ox,
            y - ov.oy,
            false,
            ov.inherited_pe_none,
            path,
          ) {
          return path
        }
      }
      oi = oi - 1
    }
    wi = wi - 1
  }
  path
}

///|
/// Find the top-most live non-Group node slot containing `(x, y)` (for native hover/press tracking).
pub fn NodeArena::hit_test_top_slot(
  self : NodeArena,
  x : Float,
  y : Float,
) -> Int32? {
  let path = self.hit_test_top_path(x, y)
  if path.length() > 0 {
    Some(path[0].slot)
  } else {
    None
  }
}

///|
/// Hit-test the retained tree for the top-most node at `(x, y)` handling `kind`.
/// Uses DOM-standard two-phase hit-testing: locate the single top-most visual hit target
/// first, then bubble strictly up its ancestor chain (never piercing through opaque overlays,
/// backdrops, or cards into unrelated siblings or lower `z_index` layers).
pub fn NodeArena::hit_test(
  self : NodeArena,
  x : Float,
  y : Float,
  kind : @ui_protocol.EventKind,
) -> HitResult? {
  let path = self.hit_test_top_path(x, y)
  if path.length() == 0 {
    return None
  }
  let kind_byte = kind.to_byte()
  for entry in path {
    let slot = entry.slot
    match self.event_handlers[slot].get(kind_byte) {
      Some(hid) =>
        return Some({
          slot,
          node_id: @ui_protocol.NodeId::new(self.slot_to_id[slot]),
          handler_id: @ui_protocol.HandlerId::new(hid),
          local_x: entry.local_x,
          local_y: entry.local_y,
        })
      None => ()
    }
  }
  None
}

///|
/// Find the deepest `Scroll` container slot along the top-most visual hit path at `(x, y)`
/// so modal/drawer backdrops automatically block background page scrolling.
pub fn NodeArena::hit_test_scroll_slot(
  self : NodeArena,
  x : Float,
  y : Float,
) -> Int32? {
  let path = self.hit_test_top_path(x, y)
  for entry in path {
    if self.node_kind[entry.slot] == @ui_protocol.NodeKind::Scroll {
      return Some(entry.slot)
    }
  }
  None
}

///|
fn NodeArena::slot_is_interactive_for_drag(
  self : NodeArena,
  slot : Int32,
) -> Bool {
  let handlers = self.event_handlers[slot]
  if handlers.contains(@ui_protocol.EventKind::Click.to_byte()) ||
    handlers.contains(@ui_protocol.EventKind::PointerDown.to_byte()) ||
    handlers.contains(@ui_protocol.EventKind::TextInput.to_byte()) {
    return true
  }
  (self.slot_a11y_state_bits(slot) & @ui_protocol.A11Y_STATE_FOCUSABLE) != 0U
}

///|
fn NodeArena::collect_window_regions_recursive(
  self : NodeArena,
  slot : Int32,
  ox : Float,
  oy : Float,
  in_drag : Bool,
  skip_z : Bool,
  out : Array[WindowHitRegion],
) -> Unit {
  if slot < 0 || !self.alive[slot] || self.is_slot_hidden_for_hit(slot) {
    return
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Group {
    let mut child = self.last_child[slot]
    while child != -1 {
      self.collect_window_regions_recursive(child, ox, oy, in_drag, skip_z, out)
      child = self.prev_sibling[child]
    }
    return
  }
  let lstyle = self.layout_style[slot]
  if skip_z && lstyle.z_index is Some(z) && z > 0 {
    return
  }
  let vstyle = self.visual_style[slot]
  let rect = self.layout_rect[slot]
  let tr = self.transform[slot]
  let is_fixed = lstyle.position == Some(@ui_protocol.PositionMode::Fixed)
  let base_ox = if is_fixed { (0.0 : Float) } else { ox }
  let base_oy = if is_fixed { (0.0 : Float) } else { oy }
  let screen_rect : Rect = {
    x: rect.x + base_ox + tr.tx,
    y: rect.y + base_oy + tr.ty,
    width: rect.width,
    height: rect.height,
  }
  let eff_region = match vstyle.window_region {
    Some(r) => r
    None => @ui_protocol.WindowRegion::Inherit
  }
  let eff_ctrl = match vstyle.window_control {
    Some(c) => c
    None => @ui_protocol.WindowControl::None
  }
  let next_in_drag = match eff_region {
    Drag => true
    NoDrag => false
    Inherit => in_drag
  }
  // Visit children in reverse paint order so top-most children take precedence.
  let child_ox = base_ox + tr.tx - Float::from_double(self.scroll_x[slot])
  let child_oy = base_oy + tr.ty - Float::from_double(self.scroll_y[slot])
  let mut child = self.last_child[slot]
  while child != -1 {
    self.collect_window_regions_recursive(
      child, child_ox, child_oy, next_in_drag, true, out,
    )
    child = self.prev_sibling[child]
  }
  if screen_rect.width <= (0.0 : Float) || screen_rect.height <= (0.0 : Float) {
    return
  }
  if eff_ctrl != @ui_protocol.WindowControl::None {
    out.push({
      rect: screen_rect,
      region: @ui_protocol.WindowRegion::NoDrag,
      control: eff_ctrl,
    })
  } else if eff_region == @ui_protocol.WindowRegion::NoDrag {
    out.push({
      rect: screen_rect,
      region: @ui_protocol.WindowRegion::NoDrag,
      control: @ui_protocol.WindowControl::None,
    })
  } else if eff_region == @ui_protocol.WindowRegion::Drag {
    out.push({
      rect: screen_rect,
      region: @ui_protocol.WindowRegion::Drag,
      control: @ui_protocol.WindowControl::None,
    })
  } else if in_drag && self.slot_is_interactive_for_drag(slot) {
    // Interactive widgets inside a Drag bar automatically opt out of OS dragging.
    out.push({
      rect: screen_rect,
      region: @ui_protocol.WindowRegion::NoDrag,
      control: @ui_protocol.WindowControl::None,
    })
  }
}

///|
/// Collect frameless window hit-test regions ordered top-to-bottom (first match wins).
pub fn NodeArena::collect_window_hit_regions(
  self : NodeArena,
) -> Array[WindowHitRegion] {
  let out : Array[WindowHitRegion] = []
  if self.root_slot == -1 {
    return out
  }
  let waves = self.collect_hit_overlay_waves()
  let mut wi = waves.length() - 1
  while wi >= 0 {
    let wave = waves[wi]
    let mut oi = wave.length() - 1
    while oi >= 0 {
      let ov = wave[oi]
      if !(ov.clip_rect is Some(cr) &&
        (cr.width <= (0.0 : Float) || cr.height <= (0.0 : Float))) {
        self.collect_window_regions_recursive(
          ov.slot,
          ov.ox,
          ov.oy,
          false,
          false,
          out,
        )
      }
      oi = oi - 1
    }
    wi = wi - 1
  }
  out
}

///|
/// Query the effective frameless window hit-test region and caption control role at logical `(x, y)`.
pub fn NodeArena::window_hit_at(
  self : NodeArena,
  x : Float,
  y : Float,
) -> (@ui_protocol.WindowRegion, @ui_protocol.WindowControl) {
  let regions = self.collect_window_hit_regions()
  for r in regions {
    if r.rect.contains(x, y) {
      return (r.region, r.control)
    }
  }
  (@ui_protocol.WindowRegion::NoDrag, @ui_protocol.WindowControl::None)
}
