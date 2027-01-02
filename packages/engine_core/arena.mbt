///|
/// Axis-aligned 2D layout bounding rectangle.
#derive(Eq, Debug)
pub(all) struct Rect {
  x : Float
  y : Float
  width : Float
  height : Float
}

///|
/// Zero-initialized rectangle.
pub fn Rect::zero() -> Rect {
  { x: 0.0, y: 0.0, width: 0.0, height: 0.0, }
}

///|
/// Return true when point `(px, py)` falls inside this rectangle.
pub fn Rect::contains(self : Rect, px : Float, py : Float) -> Bool {
  px >= self.x &&
  px <= self.x + self.width &&
  py >= self.y &&
  py <= self.y + self.height
}

///|
/// Diagnostic metrics collected during dirty-tree traversal and frame flushes.
#derive(Eq, Debug)
pub(all) struct FrameStats {
  mut visited_nodes : Int32
  mut skipped_subtrees : Int32
  mut layout_nodes : Int32
  mut paint_nodes : Int32
  mut total_applied_commands : Int32
  mut nodes_laid_out : Int32
  mut texts_shaped : Int32
  mut texts_wrapped : Int32
  mut glyphs_rasterized : Int32
  mut active_animations : Int32
  mut idle_skipped : Bool
}

///|
/// Create zeroed frame diagnostics.
pub fn FrameStats::empty() -> FrameStats {
  {
    visited_nodes: 0,
    skipped_subtrees: 0,
    layout_nodes: 0,
    paint_nodes: 0,
    total_applied_commands: 0,
    nodes_laid_out: 0,
    texts_shaped: 0,
    texts_wrapped: 0,
    glyphs_rasterized: 0,
    active_animations: 0,
    idle_skipped: false,
  }
}

///|
/// Snapshot of transient UI interaction state (focus, scroll offsets, text caret/selection, IME)
/// captured before HMR subtree replacement or silent V8 Context recycling.
#derive(Eq, Debug)
pub(all) struct TransientSnapshot {
  focused_key : String
  scroll_offsets : Map[String, (Double, Double)]
  text_selections : Map[String, (Int32, Int32, Int32)]
  ime_composition : ImeComposition?
}

///|
/// Sparse cold-field RGBA8 image payload stored only for `NodeKind::Image` slots.
#derive(Eq, Debug)
pub(all) struct ImagePayload {
  image_id : UInt32
  revision : UInt32
  width : Int32
  height : Int32
  rgba : Bytes
}

///|
/// Captured geometry and instantaneous velocity of a recently unmounted shared element (`shared_id`),
/// consumed on the same/next layout pass by a mounting node carrying the matching `shared_id`.
#derive(Eq, Debug)
pub(all) struct SharedElementRecord {
  rect : Rect
  vx : Float
  vy : Float
  epoch : Int32
}

///|
/// Structure-of-Arrays (SoA) retained node arena with intrusive hierarchy and dirty bitmasks.
pub struct NodeArena {
  // Maps protocol NodeId.value -> dense SoA slot index
  id_to_slot : Map[UInt32, Int32]
  test_id_to_slot : Map[String, Int32]
  image_data : Map[Int32, ImagePayload]
  custom_animator_active : Map[Int32, Bool]
  a11y_props : Map[Int32, @ui_protocol.A11yProps]
  animate_layout_slots : Map[Int32, Bool]
  shimmer_slots : Map[Int32, Bool]
  shared_ids : Map[Int32, String]
  shared_element_registry : Map[String, SharedElementRecord]
  effect_params : Map[Int32, Array[Float]]
  streaming_surfaces : Map[Int32, StreamingSurfaceBinding]
  external_textures : Map[Int32, ExternalTextureBinding]
  slot_to_id : Array[UInt32]
  generations : Array[UInt32]
  alive : Array[Bool]
  parent : Array[Int32]
  first_child : Array[Int32]
  last_child : Array[Int32]
  prev_sibling : Array[Int32]
  next_sibling : Array[Int32]
  node_kind : Array[@ui_protocol.NodeKind]
  dirty_self : Array[UInt32]
  dirty_subtree : Array[UInt32]
  last_dirty_bits : Array[UInt32]
  dirty_heat : Array[Int32]
  node_flags : Array[UInt32]
  inter_state : Array[Byte]
  layout_style : Array[@ui_protocol.LayoutStyle]
  visual_style : Array[@ui_protocol.VisualStyle]
  transform : Array[@ui_protocol.Transform2D]
  text_content : Array[String]
  text_style : Array[@ui_protocol.TextStyle]
  caret_pos : Array[Int32]
  selection_start : Array[Int32]
  selection_end : Array[Int32]
  component_id : Array[String]
  instance_path : Array[String]
  test_id : Array[String]
  event_handlers : Array[Map[Byte, UInt32]]
  focus_listeners : Map[Int32, Array[UInt32]]
  layout_observer_slots : Map[Int32, UInt32]
  last_reported_layout : Map[Int32, Rect]
  scroll_x : Array[Double]
  scroll_y : Array[Double]
  smooth_scroll_targets : Map[Int32, (Double, Double)]
  user_scrolled_slots : Map[Int32, Bool]
  scrollbar_alpha : Map[Int32, Float]
  pending_scroll_events : Array[
    (@ui_protocol.HandlerId, @ui_protocol.EventFrame),
  ]
  layout_rect : Array[Rect]
  overflow_right : Array[Float]
  overflow_bottom : Array[Float]
  transition_bits : Array[UInt32]
  transition_cfg : Array[@ui_protocol.Transition]
  transition_delay_ms : Array[Float]
  animations : AnimationTrackArena
  text_cache : TextLayoutCache
  mut ime_composition : ImeComposition?
  tight_dirty : Array[Int32]
  retired : Array[Int32]
  free_list : Array[Int32]
  mut root_slot : Int32
  mut focused_slot : Int32
  mut caret_blink_elapsed_ms : Double
  mut ambient_anim_elapsed_ms : Double
  mut keyboard_focus_visible : Bool
  mut hovered_slot : Int32
  mut hovered_scrollbar_slot : Int32
  mut dragging_scrollbar_slot : Int32
  mut scrollbar_drag_start_y : Float
  mut scrollbar_drag_start_scroll_y : Double
  mut pressed_slot : Int32
  mut captured_slot : Int32
  mut confirmation_highlight_slot : Int32
  mut live_count : Int32
  mut last_layout_count : Int32
  mut layout_epoch : Int32
  mut hit_region_epoch : Int32
  mut last_viewport_w : Float
  mut last_viewport_h : Float
  priv meas_epoch : Array[Int32]
  priv meas_aw : Array[Float]
  priv meas_ah : Array[Float]
  priv meas_flags : Array[Byte]
  priv meas_w : Array[Float]
  priv meas_h : Array[Float]
  priv mut pointer_move_handlers : Int32
}

///|
/// Construct an empty SoA retained node arena.
pub fn NodeArena::new() -> NodeArena {
  {
    id_to_slot: Map([]),
    test_id_to_slot: Map([]),
    image_data: Map([]),
    custom_animator_active: Map([]),
    a11y_props: Map([]),
    animate_layout_slots: Map([]),
    shimmer_slots: Map([]),
    shared_ids: Map([]),
    shared_element_registry: Map([]),
    effect_params: Map([]),
    streaming_surfaces: Map([]),
    external_textures: Map([]),
    slot_to_id: [],
    generations: [],
    alive: [],
    parent: [],
    first_child: [],
    last_child: [],
    prev_sibling: [],
    next_sibling: [],
    node_kind: [],
    dirty_self: [],
    dirty_subtree: [],
    last_dirty_bits: [],
    dirty_heat: [],
    node_flags: [],
    inter_state: [],
    layout_style: [],
    visual_style: [],
    transform: [],
    text_content: [],
    text_style: [],
    caret_pos: [],
    selection_start: [],
    selection_end: [],
    component_id: [],
    instance_path: [],
    test_id: [],
    event_handlers: [],
    focus_listeners: Map([]),
    layout_observer_slots: {},
    last_reported_layout: {},
    scroll_x: [],
    scroll_y: [],
    smooth_scroll_targets: Map([]),
    user_scrolled_slots: Map([]),
    scrollbar_alpha: Map([]),
    pending_scroll_events: [],
    layout_rect: [],
    overflow_right: [],
    overflow_bottom: [],
    transition_bits: [],
    transition_cfg: [],
    transition_delay_ms: [],
    animations: AnimationTrackArena::new(),
    text_cache: TextLayoutCache::new(),
    ime_composition: None,
    tight_dirty: [],
    retired: [],
    free_list: [],
    root_slot: -1,
    focused_slot: -1,
    caret_blink_elapsed_ms: 0.0,
    ambient_anim_elapsed_ms: 0.0,
    keyboard_focus_visible: false,
    hovered_slot: -1,
    hovered_scrollbar_slot: -1,
    dragging_scrollbar_slot: -1,
    scrollbar_drag_start_y: 0.0,
    scrollbar_drag_start_scroll_y: 0.0,
    pressed_slot: -1,
    captured_slot: -1,
    confirmation_highlight_slot: -1,
    live_count: 0,
    last_layout_count: 0,
    layout_epoch: 0,
    hit_region_epoch: 0,
    last_viewport_w: 800.0,
    last_viewport_h: 600.0,
    meas_epoch: [],
    meas_aw: [],
    meas_ah: [],
    meas_flags: [],
    meas_w: [],
    meas_h: [],
    pointer_move_handlers: 0,
  }
}

///|
/// Deep-clone the arena state for atomic HMR transaction rollback.
pub fn NodeArena::clone_snapshot(self : NodeArena) -> NodeArena {
  let id_to_slot : Map[UInt32, Int32] = Map([])
  self.id_to_slot.each(fn(k, v) { id_to_slot[k] = v })
  let test_id_to_slot : Map[String, Int32] = Map([])
  self.test_id_to_slot.each(fn(k, v) { test_id_to_slot[k] = v })
  let image_data : Map[Int32, ImagePayload] = Map([])
  self.image_data.each(fn(k, v) { image_data[k] = v })
  let custom_animator_active : Map[Int32, Bool] = Map([])
  self.custom_animator_active.each(fn(k, v) { custom_animator_active[k] = v })
  let a11y_props : Map[Int32, @ui_protocol.A11yProps] = Map([])
  self.a11y_props.each(fn(k, v) { a11y_props[k] = v })
  let animate_layout_slots : Map[Int32, Bool] = Map([])
  self.animate_layout_slots.each(fn(k, v) { animate_layout_slots[k] = v })
  let shimmer_slots : Map[Int32, Bool] = Map([])
  self.shimmer_slots.each(fn(k, v) { shimmer_slots[k] = v })
  let shared_ids : Map[Int32, String] = Map([])
  self.shared_ids.each(fn(k, v) { shared_ids[k] = v })
  let shared_element_registry : Map[String, SharedElementRecord] = Map([])
  self.shared_element_registry.each(fn(k, v) { shared_element_registry[k] = v })
  let effect_params : Map[Int32, Array[Float]] = Map([])
  self.effect_params.each(fn(k, v) { effect_params[k] = v.copy() })
  let streaming_surfaces : Map[Int32, StreamingSurfaceBinding] = Map([])
  self.streaming_surfaces.each(fn(k, v) { streaming_surfaces[k] = v })
  let external_textures : Map[Int32, ExternalTextureBinding] = Map([])
  self.external_textures.each(fn(k, v) { external_textures[k] = v })
  let event_handlers : Array[Map[Byte, UInt32]] = []
  for m in self.event_handlers {
    let copied : Map[Byte, UInt32] = Map([])
    m.each(fn(k, v) { copied[k] = v })
    event_handlers.push(copied)
  }
  let focus_listeners : Map[Int32, Array[UInt32]] = Map([])
  self.focus_listeners.each(fn(k, v) { focus_listeners[k] = v.copy() })
  {
    id_to_slot,
    test_id_to_slot,
    image_data,
    custom_animator_active,
    a11y_props,
    animate_layout_slots,
    shimmer_slots,
    shared_ids,
    shared_element_registry,
    effect_params,
    streaming_surfaces,
    external_textures,
    slot_to_id: self.slot_to_id.copy(),
    generations: self.generations.copy(),
    alive: self.alive.copy(),
    parent: self.parent.copy(),
    first_child: self.first_child.copy(),
    last_child: self.last_child.copy(),
    prev_sibling: self.prev_sibling.copy(),
    next_sibling: self.next_sibling.copy(),
    node_kind: self.node_kind.copy(),
    dirty_self: self.dirty_self.copy(),
    dirty_subtree: self.dirty_subtree.copy(),
    last_dirty_bits: self.last_dirty_bits.copy(),
    dirty_heat: self.dirty_heat.copy(),
    node_flags: self.node_flags.copy(),
    inter_state: self.inter_state.copy(),
    layout_style: self.layout_style.copy(),
    visual_style: self.visual_style.copy(),
    transform: self.transform.copy(),
    text_content: self.text_content.copy(),
    text_style: self.text_style.copy(),
    caret_pos: self.caret_pos.copy(),
    selection_start: self.selection_start.copy(),
    selection_end: self.selection_end.copy(),
    component_id: self.component_id.copy(),
    instance_path: self.instance_path.copy(),
    test_id: self.test_id.copy(),
    event_handlers,
    focus_listeners,
    layout_observer_slots: self.layout_observer_slots.copy(),
    last_reported_layout: self.last_reported_layout.copy(),
    scroll_x: self.scroll_x.copy(),
    scroll_y: self.scroll_y.copy(),
    smooth_scroll_targets: self.smooth_scroll_targets.copy(),
    user_scrolled_slots: self.user_scrolled_slots.copy(),
    scrollbar_alpha: self.scrollbar_alpha.copy(),
    pending_scroll_events: [],
    layout_rect: self.layout_rect.copy(),
    overflow_right: self.overflow_right.copy(),
    overflow_bottom: self.overflow_bottom.copy(),
    transition_bits: self.transition_bits.copy(),
    transition_cfg: self.transition_cfg.copy(),
    transition_delay_ms: self.transition_delay_ms.copy(),
    animations: self.animations.clone_snapshot(),
    text_cache: TextLayoutCache::new(),
    ime_composition: self.ime_composition,
    tight_dirty: self.tight_dirty.copy(),
    retired: self.retired.copy(),
    free_list: self.free_list.copy(),
    root_slot: self.root_slot,
    focused_slot: self.focused_slot,
    caret_blink_elapsed_ms: self.caret_blink_elapsed_ms,
    ambient_anim_elapsed_ms: self.ambient_anim_elapsed_ms,
    keyboard_focus_visible: self.keyboard_focus_visible,
    hovered_slot: self.hovered_slot,
    hovered_scrollbar_slot: -1,
    dragging_scrollbar_slot: -1,
    scrollbar_drag_start_y: 0.0,
    scrollbar_drag_start_scroll_y: 0.0,
    pressed_slot: self.pressed_slot,
    captured_slot: self.captured_slot,
    confirmation_highlight_slot: self.confirmation_highlight_slot,
    live_count: self.live_count,
    last_layout_count: self.last_layout_count,
    layout_epoch: self.layout_epoch,
    hit_region_epoch: self.hit_region_epoch,
    last_viewport_w: self.last_viewport_w,
    last_viewport_h: self.last_viewport_h,
    meas_epoch: [],
    meas_aw: [],
    meas_ah: [],
    meas_flags: [],
    meas_w: [],
    meas_h: [],
    pointer_move_handlers: self.pointer_move_handlers,
  }
}

///|
/// Overwrite this arena in place from a previously captured `NodeArena` snapshot.
pub fn NodeArena::restore_from(self : NodeArena, snap : NodeArena) -> Unit {
  self.id_to_slot.clear()
  snap.id_to_slot.each(fn(k, v) { self.id_to_slot[k] = v })
  self.test_id_to_slot.clear()
  snap.test_id_to_slot.each(fn(k, v) { self.test_id_to_slot[k] = v })
  self.image_data.clear()
  snap.image_data.each(fn(k, v) { self.image_data[k] = v })
  self.custom_animator_active.clear()
  snap.custom_animator_active.each(fn(k, v) {
    self.custom_animator_active[k] = v
  })
  self.a11y_props.clear()
  snap.a11y_props.each(fn(k, v) { self.a11y_props[k] = v })
  self.animate_layout_slots.clear()
  snap.animate_layout_slots.each(fn(k, v) { self.animate_layout_slots[k] = v })
  self.shimmer_slots.clear()
  snap.shimmer_slots.each(fn(k, v) { self.shimmer_slots[k] = v })
  self.shared_ids.clear()
  snap.shared_ids.each(fn(k, v) { self.shared_ids[k] = v })
  self.shared_element_registry.clear()
  snap.shared_element_registry.each(fn(k, v) {
    self.shared_element_registry[k] = v
  })
  self.effect_params.clear()
  snap.effect_params.each(fn(k, v) { self.effect_params[k] = v.copy() })
  self.streaming_surfaces.clear()
  snap.streaming_surfaces.each(fn(k, v) { self.streaming_surfaces[k] = v })
  self.external_textures.clear()
  snap.external_textures.each(fn(k, v) { self.external_textures[k] = v })
  self.slot_to_id.clear()
  for v in snap.slot_to_id {
    self.slot_to_id.push(v)
  }
  self.generations.clear()
  for v in snap.generations {
    self.generations.push(v)
  }
  self.alive.clear()
  for v in snap.alive {
    self.alive.push(v)
  }
  self.parent.clear()
  for v in snap.parent {
    self.parent.push(v)
  }
  self.first_child.clear()
  for v in snap.first_child {
    self.first_child.push(v)
  }
  self.last_child.clear()
  for v in snap.last_child {
    self.last_child.push(v)
  }
  self.prev_sibling.clear()
  for v in snap.prev_sibling {
    self.prev_sibling.push(v)
  }
  self.next_sibling.clear()
  for v in snap.next_sibling {
    self.next_sibling.push(v)
  }
  self.node_kind.clear()
  for v in snap.node_kind {
    self.node_kind.push(v)
  }
  self.dirty_self.clear()
  for v in snap.dirty_self {
    self.dirty_self.push(v)
  }
  self.dirty_subtree.clear()
  for v in snap.dirty_subtree {
    self.dirty_subtree.push(v)
  }
  self.last_dirty_bits.clear()
  for v in snap.last_dirty_bits {
    self.last_dirty_bits.push(v)
  }
  self.dirty_heat.clear()
  for v in snap.dirty_heat {
    self.dirty_heat.push(v)
  }
  self.node_flags.clear()
  for v in snap.node_flags {
    self.node_flags.push(v)
  }
  self.inter_state.clear()
  for v in snap.inter_state {
    self.inter_state.push(v)
  }
  self.layout_style.clear()
  for v in snap.layout_style {
    self.layout_style.push(v)
  }
  self.visual_style.clear()
  for v in snap.visual_style {
    self.visual_style.push(v)
  }
  self.transform.clear()
  for v in snap.transform {
    self.transform.push(v)
  }
  self.text_content.clear()
  for v in snap.text_content {
    self.text_content.push(v)
  }
  self.text_style.clear()
  for v in snap.text_style {
    self.text_style.push(v)
  }
  self.caret_pos.clear()
  for v in snap.caret_pos {
    self.caret_pos.push(v)
  }
  self.selection_start.clear()
  for v in snap.selection_start {
    self.selection_start.push(v)
  }
  self.selection_end.clear()
  for v in snap.selection_end {
    self.selection_end.push(v)
  }
  self.component_id.clear()
  for v in snap.component_id {
    self.component_id.push(v)
  }
  self.instance_path.clear()
  for v in snap.instance_path {
    self.instance_path.push(v)
  }
  self.test_id.clear()
  for v in snap.test_id {
    self.test_id.push(v)
  }
  self.event_handlers.clear()
  for m in snap.event_handlers {
    let copied : Map[Byte, UInt32] = Map([])
    m.each(fn(k, v) { copied[k] = v })
    self.event_handlers.push(copied)
  }
  self.focus_listeners.clear()
  snap.focus_listeners.each(fn(k, v) { self.focus_listeners[k] = v.copy() })
  self.scroll_x.clear()
  self.layout_observer_slots.clear()
  snap.layout_observer_slots.each(fn(k, v) { self.layout_observer_slots[k] = v })
  self.last_reported_layout.clear()
  snap.last_reported_layout.each(fn(k, v) { self.last_reported_layout[k] = v })
  for v in snap.scroll_x {
    self.scroll_x.push(v)
  }
  self.scroll_y.clear()
  for v in snap.scroll_y {
    self.scroll_y.push(v)
  }
  self.smooth_scroll_targets.clear()
  snap.smooth_scroll_targets.each(fn(k, v) { self.smooth_scroll_targets[k] = v })
  self.user_scrolled_slots.clear()
  snap.user_scrolled_slots.each(fn(k, v) { self.user_scrolled_slots[k] = v })
  self.scrollbar_alpha.clear()
  snap.scrollbar_alpha.each(fn(k, v) { self.scrollbar_alpha[k] = v })
  self.pending_scroll_events.clear()
  self.layout_rect.clear()
  for v in snap.layout_rect {
    self.layout_rect.push(v)
  }
  self.overflow_right.clear()
  for v in snap.overflow_right {
    self.overflow_right.push(v)
  }
  self.overflow_bottom.clear()
  for v in snap.overflow_bottom {
    self.overflow_bottom.push(v)
  }
  self.transition_bits.clear()
  for v in snap.transition_bits {
    self.transition_bits.push(v)
  }
  self.transition_cfg.clear()
  for v in snap.transition_cfg {
    self.transition_cfg.push(v)
  }
  self.transition_delay_ms.clear()
  for v in snap.transition_delay_ms {
    self.transition_delay_ms.push(v)
  }
  self.animations.restore_from(snap.animations)
  self.layout_epoch = snap.layout_epoch
  self.hit_region_epoch = snap.hit_region_epoch
  self.ime_composition = snap.ime_composition
  self.tight_dirty.clear()
  for v in snap.tight_dirty {
    self.tight_dirty.push(v)
  }
  self.retired.clear()
  for v in snap.retired {
    self.retired.push(v)
  }
  self.free_list.clear()
  for v in snap.free_list {
    self.free_list.push(v)
  }
  self.root_slot = snap.root_slot
  self.focused_slot = snap.focused_slot
  self.caret_blink_elapsed_ms = snap.caret_blink_elapsed_ms
  self.ambient_anim_elapsed_ms = snap.ambient_anim_elapsed_ms
  self.keyboard_focus_visible = snap.keyboard_focus_visible
  self.hovered_slot = snap.hovered_slot
  self.pressed_slot = snap.pressed_slot
  self.confirmation_highlight_slot = snap.confirmation_highlight_slot
  self.live_count = snap.live_count
  self.last_layout_count = snap.last_layout_count
  self.meas_epoch.clear()
  self.meas_aw.clear()
  self.meas_ah.clear()
  self.meas_flags.clear()
  self.meas_w.clear()
  self.meas_h.clear()
  self.pointer_move_handlers = snap.pointer_move_handlers
}

///|
/// Clear all nodes and reset the arena to an empty state.
pub fn NodeArena::clear(self : NodeArena) -> Unit {
  self.restore_from(NodeArena::new())
}

///|
/// Total number of currently alive nodes in the arena.
pub fn NodeArena::live_node_count(self : NodeArena) -> Int32 {
  self.live_count
}

///|
/// Total allocated slot capacity (including reusable free slots).
pub fn NodeArena::slot_capacity(self : NodeArena) -> Int32 {
  self.alive.length()
}

///|
/// Look up dense slot index for a protocol `NodeId`.
pub fn NodeArena::slot_of(self : NodeArena, id : @ui_protocol.NodeId) -> Int32? {
  match self.id_to_slot.get(id.value) {
    Some(slot) => if self.alive[slot] { Some(slot) } else { None }
    None => None
  }
}

///|
/// Look up dense slot index by assigned `test_id`.
pub fn NodeArena::slot_by_test_id(self : NodeArena, test_id : String) -> Int32? {
  match self.test_id_to_slot.get(test_id) {
    Some(slot) => if self.alive[slot] { Some(slot) } else { None }
    None => None
  }
}

///|
/// Look up protocol `NodeId` by assigned `test_id`.
pub fn NodeArena::node_id_by_test_id(
  self : NodeArena,
  test_id : String,
) -> @ui_protocol.NodeId? {
  self
  .slot_by_test_id(test_id)
  .map(fn(s) { @ui_protocol.NodeId::new(self.slot_to_id[s]) })
}

///|
/// Return the computed layout rectangle for a node.
pub fn NodeArena::layout_rect_of(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> Rect? {
  self.slot_of(id).map(fn(s) { self.layout_rect[s] })
}

///|
/// Return the computed container overflow `(overflow_right, overflow_bottom)` in logical pixels
/// from the most recent layout pass (`(0.0, 0.0)` when within bounds or not alive).
pub fn NodeArena::overflow_of(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> (Float, Float) {
  match self.slot_of(id) {
    Some(slot) => (self.overflow_right[slot], self.overflow_bottom[slot])
    None => ((0.0 : Float), (0.0 : Float))
  }
}

///|
fn NodeArena::cursor_for_slot_chain(
  self : NodeArena,
  start_slot : Int32,
  is_captured : Bool,
) -> @ui_protocol.CursorIcon {
  let mut cur = start_slot
  while cur >= 0 && cur < self.alive.length() && self.alive[cur] {
    if self.visual_style[cur].cursor is Some(c) &&
      c != @ui_protocol.CursorIcon::Auto {
      return c
    }
    if self.a11y_props.get(cur) is Some(p) {
      let is_disabled = match p.state_bits {
        Some(b) => (b & @ui_protocol.A11Y_STATE_DISABLED) != 0U
        None => false
      }
      let is_ro = match p.state_bits {
        Some(b) => (b & @ui_protocol.A11Y_STATE_READ_ONLY) != 0U
        None => false
      }
      if is_disabled &&
        (p.role is Some(_) || self.event_handlers[cur].length() > 0) {
        return @ui_protocol.CursorIcon::NotAllowed
      }
      match p.role {
        Some(
          @ui_protocol.A11yRole::TextInput
          | @ui_protocol.A11yRole::MultilineTextInput,
        ) => return @ui_protocol.CursorIcon::Text
        Some(@ui_protocol.A11yRole::Slider) =>
          return if is_captured {
            @ui_protocol.CursorIcon::Grabbing
          } else {
            @ui_protocol.CursorIcon::Grab
          }
        Some(
          @ui_protocol.A11yRole::Button
          | @ui_protocol.A11yRole::Link
          | @ui_protocol.A11yRole::CheckBox
          | @ui_protocol.A11yRole::Switch
          | @ui_protocol.A11yRole::RadioButton
          | @ui_protocol.A11yRole::Tab
          | @ui_protocol.A11yRole::ComboBox
          | @ui_protocol.A11yRole::MenuItem,
        ) => return @ui_protocol.CursorIcon::Pointer
        _ =>
          if is_ro &&
            self.event_handlers[cur].contains(
              @ui_protocol.EventKind::PointerDown.to_byte(),
            ) {
            return @ui_protocol.CursorIcon::Text
          }
      }
    }
    if self.event_handlers[cur].contains(
        @ui_protocol.EventKind::Click.to_byte(),
      ) {
      return @ui_protocol.CursorIcon::Pointer
    }
    cur = self.parent[cur]
  }
  @ui_protocol.CursorIcon::Default
}

///|
/// Resolve the semantic OS pointer cursor at logical viewport coordinates `(x, y)`,
/// honoring active pointer capture, explicit `VisualStyle.cursor` overrides, `A11yProps`
/// roles/disabled states, and bound `Click` handlers up the ancestor chain.
pub fn NodeArena::resolve_cursor_at(
  self : NodeArena,
  x : Float,
  y : Float,
) -> @ui_protocol.CursorIcon {
  if self.captured_slot >= 0 &&
    self.captured_slot < self.alive.length() &&
    self.alive[self.captured_slot] {
    return self.cursor_for_slot_chain(self.captured_slot, true)
  }
  match self.hit_test_top_slot(x, y) {
    Some(s) => self.cursor_for_slot_chain(s, false)
    None => @ui_protocol.CursorIcon::Default
  }
}

///|
/// Return the currently focused node identifier, if any.
pub fn NodeArena::focused_node_id(self : NodeArena) -> @ui_protocol.NodeId? {
  if self.focused_slot >= 0 && self.alive[self.focused_slot] {
    Some(@ui_protocol.NodeId::new(self.slot_to_id[self.focused_slot]))
  } else {
    None
  }
}

///|
/// Return hit/miss statistics for the arena's two-tier text layout cache.
pub fn NodeArena::text_cache_stats(self : NodeArena) -> TextCacheStats {
  self.text_cache.stats()
}

///|
/// Return the currently active IME composition state, if any.
pub fn NodeArena::ime_composition(self : NodeArena) -> ImeComposition? {
  self.ime_composition
}

///|
/// Locate the target `NodeKind::Text` slot for IME composition on `slot`,
/// preferring an editable text descendant (`NODE_FLAG_EDITABLE_TEXT`) in tree
/// order (skipping prefix icons/labels and descending through scroll containers).
fn NodeArena::find_ime_text_slot(self : NodeArena, slot : Int32) -> Int32 {
  if slot < 0 || slot >= self.alive.length() || !self.alive[slot] {
    return slot
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Text {
    return slot
  }
  let queue : Array[(Int32, Int32)] = []
  let mut c = self.first_child[slot]
  while c != -1 && c < self.alive.length() {
    if self.alive[c] {
      queue.push((c, 1))
    }
    c = self.next_sibling[c]
  }
  let mut fallback_text : Int32 = -1
  let mut head = 0
  while head < queue.length() {
    let (cur, depth) = queue[head]
    head = head + 1
    if self.node_kind[cur] == @ui_protocol.NodeKind::Text {
      if (self.node_flags[cur] & NODE_FLAG_EDITABLE_TEXT) != 0U {
        return cur
      }
      if fallback_text == -1 {
        fallback_text = cur
      }
    } else if depth < 8 {
      let mut ch = self.first_child[cur]
      while ch != -1 && ch < self.alive.length() {
        if self.alive[ch] {
          queue.push((ch, depth + 1))
        }
        ch = self.next_sibling[ch]
      }
    }
  }
  if fallback_text != -1 {
    fallback_text
  } else {
    slot
  }
}

///|
/// Return true when `text_slot` belongs to an input container whose current
/// accessibility value is empty (meaning `text_slot` is displaying placeholder
/// text that should be hidden while active IME preedit is rendered inline).
fn NodeArena::is_ime_placeholder_slot(
  self : NodeArena,
  owner_slot : Int32,
  text_slot : Int32,
) -> Bool {
  if owner_slot < 0 ||
    owner_slot == text_slot ||
    owner_slot >= self.alive.length() ||
    !self.alive[owner_slot] {
    return false
  }
  match self.a11y_props.get(owner_slot) {
    Some(props) =>
      match props.role {
        Some(@ui_protocol.A11yRole::TextInput)
        | Some(@ui_protocol.A11yRole::MultilineTextInput) =>
          match props.value {
            Some(v) => v.is_empty()
            None => false
          }
        _ => false
      }
    None => false
  }
}

///|
/// Splice an IME preedit string into `text_slot`'s text content at the active
/// caret (or replacing the active selection / placeholder).
/// Returns `(merged_text, preedit_start, preedit_end, caret_offset, is_placeholder)`.
fn NodeArena::splice_ime_preedit(
  self : NodeArena,
  owner_slot : Int32,
  text_slot : Int32,
  preedit : String,
  cursor_end : Int32,
) -> (String, Int32, Int32, Int32, Bool) {
  let is_placeholder = self.is_ime_placeholder_slot(owner_slot, text_slot)
  let base = if is_placeholder { "" } else { self.text_content[text_slot] }
  let base_chars : Array[Char] = []
  for ch in base {
    base_chars.push(ch)
  }
  let total_base = base_chars.length()
  let (rep_lo, rep_hi) = if is_placeholder {
    (0, 0)
  } else if (self.node_flags[text_slot] & NODE_FLAG_EDITABLE_TEXT) != 0U {
    let raw_s = self.selection_start[text_slot]
    let raw_e = self.selection_end[text_slot]
    if raw_s != raw_e {
      let lo0 = if raw_s < raw_e { raw_s } else { raw_e }
      let hi0 = if raw_s > raw_e { raw_s } else { raw_e }
      let lo = if lo0 < 0 {
        0
      } else if lo0 > total_base {
        total_base
      } else {
        lo0
      }
      let hi = if hi0 < lo {
        lo
      } else if hi0 > total_base {
        total_base
      } else {
        hi0
      }
      (lo, hi)
    } else {
      let cpos = self.caret_pos[text_slot]
      let clamped = if cpos < 0 {
        0
      } else if cpos > total_base {
        total_base
      } else {
        cpos
      }
      (clamped, clamped)
    }
  } else {
    (total_base, total_base)
  }
  let merged = if rep_lo == total_base && rep_hi == total_base {
    base + preedit
  } else if rep_lo == 0 && rep_hi == total_base {
    preedit
  } else {
    let sb = StringBuilder(capacity=base.length() + preedit.length())
    for i in 0..<rep_lo {
      sb.write_char(base_chars[i])
    }
    sb.write_string(preedit)
    for i in rep_hi..<total_base {
      sb.write_char(base_chars[i])
    }
    sb.to_string()
  }
  let mut p_len = 0
  for _ in preedit {
    p_len = p_len + 1
  }
  let preedit_end = rep_lo + p_len
  let caret_offset = if cursor_end > 0 && cursor_end <= p_len {
    rep_lo + cursor_end
  } else {
    preedit_end
  }
  (merged, rep_lo, preedit_end, caret_offset, is_placeholder)
}

///|
/// Clear any active IME composition state.
pub fn NodeArena::clear_ime_composition(self : NodeArena) -> Unit {
  if self.ime_composition is Some(comp) {
    self.ime_composition = None
    if self.slot_of(comp.node_id) is Some(slot) {
      self.mark_dirty(slot, DIRTY_PAINT)
      let text_slot = self.find_ime_text_slot(slot)
      if text_slot >= 0 && text_slot != slot {
        self.mark_dirty(text_slot, DIRTY_PAINT)
      }
    }
  }
}

///|
/// Clear keyboard focus from any currently focused node.
pub fn NodeArena::clear_focus(self : NodeArena) -> Unit {
  self.clear_ime_composition()
  if self.focused_slot >= 0 && self.alive[self.focused_slot] {
    self.set_inter_state_mask(self.focused_slot, INTER_FOCUSED, false)
  }
  self.focused_slot = -1
  self.caret_blink_elapsed_ms = 0.0
  self.keyboard_focus_visible = false
}

///|
fn NodeArena::is_caret_blink_visible(self : NodeArena) -> Bool {
  let cycle = self.caret_blink_elapsed_ms -
    (self.caret_blink_elapsed_ms / 1060.0).floor() * 1060.0
  cycle < 530.0
}

///|
fn NodeArena::find_focused_editable_text_slot(
  self : NodeArena,
  slot : Int32,
  depth : Int32,
) -> Int32 {
  if slot < 0 || slot >= self.alive.length() || !self.alive[slot] || depth > 3 {
    return -1
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Text &&
    (self.node_flags[slot] & NODE_FLAG_EDITABLE_TEXT) != 0U &&
    (self.slot_a11y_state_bits(slot) & @ui_protocol.A11Y_STATE_READ_ONLY) == 0U {
    return slot
  }
  let mut c = self.first_child[slot]
  while c != -1 {
    if self.alive[c] {
      let found = self.find_focused_editable_text_slot(c, depth + 1)
      if found >= 0 {
        return found
      }
    }
    c = self.next_sibling[c]
  }
  -1
}

///|
/// Return true when keyboard focus is currently on (or within 3 hops above) an editable,
/// non-read-only, visible text node that displays a blinking text caret.
pub fn NodeArena::has_focused_editable_text(self : NodeArena) -> Bool {
  let fslot = self.focused_slot
  if fslot < 0 ||
    fslot >= self.alive.length() ||
    !self.alive[fslot] ||
    self.is_slot_effectively_hidden(fslot) {
    return false
  }
  if (self.slot_a11y_state_bits(fslot) & @ui_protocol.A11Y_STATE_READ_ONLY) !=
    0U {
    return false
  }
  self.find_focused_editable_text_slot(fslot, 0) >= 0
}

///|
/// Return true when at least one visible alive node has an active ambient animation
/// (such as a `VisualStyle.shimmer` skeleton wave or an ambient custom animator).
/// Does NOT affect `active_animation_count()` or `HeadlessApp::is_idle()`.
pub fn NodeArena::has_active_ambient_animations(self : NodeArena) -> Bool {
  if self.has_active_ambient_custom_animators() {
    return true
  }
  if self.shimmer_slots.length() == 0 {
    return false
  }
  let mut found = false
  self.shimmer_slots.each(fn(slot, enabled) {
    if !found &&
      enabled &&
      slot >= 0 &&
      slot < self.alive.length() &&
      self.alive[slot] &&
      !self.is_slot_effectively_hidden(slot) {
      found = true
    }
  })
  found
}

///|
/// Advance ambient visual animations (shimmer waves and ambient custom animators) by `dt_ms`,
/// marking visible participating nodes `DIRTY_PAINT` without setting `DIRTY_ANIMATION`.
pub fn NodeArena::step_ambient_animations(
  self : NodeArena,
  dt_ms : Double,
) -> Int32 {
  if dt_ms <= 0.0 {
    return 0
  }
  let mut stepped = 0
  if self.shimmer_slots.length() > 0 {
    self.ambient_anim_elapsed_ms = self.ambient_anim_elapsed_ms + dt_ms
    self.shimmer_slots.each(fn(slot, enabled) {
      if enabled &&
        slot >= 0 &&
        slot < self.alive.length() &&
        self.alive[slot] &&
        !self.is_slot_effectively_hidden(slot) {
        self.mark_dirty(slot, DIRTY_PAINT)
        stepped = stepped + 1
      }
    })
  }
  stepped + self.step_ambient_custom_animators(dt_ms)
}

///|
/// Return whether the keyboard `:focus-visible` ring is currently active.
pub fn NodeArena::is_keyboard_focus_visible(self : NodeArena) -> Bool {
  self.keyboard_focus_visible
}

///|
/// Return true when `slot` is dead, hidden (`DisplayMode::None` / `A11Y_STATE_HIDDEN`),
/// has a hidden ancestor, or has effective active opacity <= 0.05.
fn NodeArena::is_slot_effectively_hidden(
  self : NodeArena,
  slot : Int32,
) -> Bool {
  if slot < 0 || slot >= self.alive.length() || !self.alive[slot] {
    return true
  }
  self.slot_active_opacity(slot) <= (0.05 : Float)
}

///|
/// Merge accessibility semantic metadata delta onto `id`.
pub fn NodeArena::set_semantics(
  self : NodeArena,
  id : @ui_protocol.NodeId,
  props : @ui_protocol.A11yProps,
) -> Unit {
  if self.slot_of(id) is Some(slot) {
    let cur = match self.a11y_props.get(slot) {
      Some(existing) => existing
      None => @ui_protocol.A11yProps::empty()
    }
    let sticky_mask = @ui_protocol.A11Y_STATE_SECRET |
      @ui_protocol.A11Y_STATE_DISABLED |
      @ui_protocol.A11Y_STATE_READ_ONLY |
      @ui_protocol.A11Y_STATE_DESTRUCTIVE |
      @ui_protocol.A11Y_STATE_CAN_SCROLL_Y
    let merged_state_bits : UInt32? = match (props.state_bits, cur.state_bits) {
      (Some(new_bits), Some(old_bits)) =>
        if props.role is None {
          if props.label is None &&
            props.value is None &&
            props.description is Some(_) {
            // Partial validation/description patch (e.g. FormField::bind_node):
            // preserve all existing widget state bits except INVALID toggled by new_bits.
            Some((old_bits & @ui_protocol.A11Y_STATE_INVALID.lnot()) | new_bits)
          } else {
            // Partial state patch (e.g. HIDDEN toggle): preserve widget-inherent sticky flags.
            Some((old_bits & sticky_mask) | new_bits)
          }
        } else {
          Some(new_bits)
        }
      (Some(new_bits), None) => Some(new_bits)
      (None, _) => cur.state_bits
    }
    let merged : @ui_protocol.A11yProps = {
      role: match props.role {
        Some(_) => props.role
        None => cur.role
      },
      label: match props.label {
        Some(_) => props.label
        None => cur.label
      },
      value: match props.value {
        Some(_) => props.value
        None => cur.value
      },
      description: match props.description {
        Some(_) => props.description
        None => cur.description
      },
      state_bits: merged_state_bits,
    }
    self.a11y_props[slot] = merged
    if merged.state_bits is Some(bits) {
      let disabled = (bits & @ui_protocol.A11Y_STATE_DISABLED) != 0U
      self.set_inter_state_mask(slot, INTER_DISABLED, disabled)
      if (bits & @ui_protocol.A11Y_STATE_HIDDEN) != 0U &&
        self.focused_slot >= 0 &&
        self.slot_in_subtree(slot, self.focused_slot) {
        self.clear_focus()
      }
    }
  }
}

///|
/// Read the retained accessibility semantic metadata attached to `id`, if any.
pub fn NodeArena::semantics_of(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> @ui_protocol.A11yProps? {
  self.slot_of(id).bind(fn(slot) { self.a11y_props.get(slot) })
}

///|
/// Set keyboard focus to the specified node identifier, updating native `INTER_FOCUSED` bits.
pub fn NodeArena::set_focus(self : NodeArena, id : @ui_protocol.NodeId) -> Unit {
  self.clear_ime_composition()
  if self.focused_slot >= 0 && self.alive[self.focused_slot] {
    self.set_inter_state_mask(self.focused_slot, INTER_FOCUSED, false)
  }
  self.caret_blink_elapsed_ms = 0.0
  match self.slot_of(id) {
    Some(slot) => {
      self.focused_slot = slot
      self.set_inter_state_mask(slot, INTER_FOCUSED, true)
    }
    None => self.focused_slot = -1
  }
}

///|
/// Set or clear an interaction state bit directly in `engine_core`, marking only `DIRTY_PAINT` on change.
fn NodeArena::set_inter_state_mask(
  self : NodeArena,
  slot : Int32,
  bit : Byte,
  enabled : Bool,
) -> Unit {
  if slot < 0 || slot >= self.alive.length() || !self.alive[slot] {
    return
  }
  let cur = self.inter_state[slot]
  let next = if enabled {
    (cur.to_int() | bit.to_int()).to_byte()
  } else {
    (cur.to_int() & bit.to_int().lnot()).to_byte()
  }
  if next != cur {
    self.inter_state[slot] = next
    self.mark_dirty(slot, DIRTY_PAINT)
  }
}

///|
/// Read the native engine-managed interaction state bitmask (`INTER_*`) for `id`.
pub fn NodeArena::inter_state_of(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> Byte {
  match self.slot_of(id) {
    Some(slot) => self.inter_state[slot]
    None => INTER_NONE
  }
}

///|
/// Return whether `id` is currently marked as a tight relayout boundary (`NODE_FLAG_TIGHT`).
pub fn NodeArena::is_tight_boundary(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> Bool {
  match self.slot_of(id) {
    Some(slot) => (self.node_flags[slot] & NODE_FLAG_TIGHT) != 0U
    None => false
  }
}

///|
/// Record text input caret position and selection range on a node.
pub fn NodeArena::set_text_selection(
  self : NodeArena,
  id : @ui_protocol.NodeId,
  caret : Int32,
  selection_start : Int32,
  selection_end : Int32,
) -> Unit {
  if self.slot_of(id) is Some(slot) {
    self.caret_pos[slot] = caret
    self.selection_start[slot] = selection_start
    self.selection_end[slot] = selection_end
    self.caret_blink_elapsed_ms = 0.0
    if caret >= 0 || selection_start != selection_end {
      self.node_flags[slot] = self.node_flags[slot] | NODE_FLAG_EDITABLE_TEXT
    } else {
      self.node_flags[slot] = self.node_flags[slot] &
        NODE_FLAG_EDITABLE_TEXT.lnot()
    }
    self.mark_dirty(slot, DIRTY_PAINT)
  }
}

///|
/// Return true when `slot` or an immediate ancestor container (`<= 3` hops) currently holds focus.
fn NodeArena::is_slot_focus_active(self : NodeArena, slot : Int32) -> Bool {
  if self.focused_slot < 0 {
    return false
  }
  let mut cur = slot
  let mut hops = 0
  while cur != -1 && hops <= 3 {
    if cur == self.focused_slot {
      return true
    }
    cur = self.parent[cur]
    hops = hops + 1
  }
  false
}

///|
/// Decay dirty heatmap intensities by one step per frame for Dev Inspector visualization.
pub fn NodeArena::decay_dirty_heatmap(self : NodeArena) -> Unit {
  for slot in 0..<self.dirty_heat.length() {
    let h = self.dirty_heat[slot]
    if h > 1 {
      self.dirty_heat[slot] = h - 1
    } else if h == 1 {
      self.dirty_heat[slot] = 0
      self.last_dirty_bits[slot] = DIRTY_NONE
    }
  }
}

///|
/// Read the retained text input `(caret, selection_start, selection_end)` for `id`.
pub fn NodeArena::text_selection_of(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> (Int32, Int32, Int32)? {
  self
  .slot_of(id)
  .map(fn(slot) {
    (self.caret_pos[slot], self.selection_start[slot], self.selection_end[slot])
  })
}

///|
fn NodeArena::transient_key_for_slot(self : NodeArena, slot : Int32) -> String {
  if slot < 0 || !self.alive[slot] {
    return ""
  }
  if self.test_id[slot].length() > 0 {
    "tid:\{self.test_id[slot]}"
  } else if self.instance_path[slot].length() > 0 {
    "path:\{self.instance_path[slot]}"
  } else {
    ""
  }
}

///|
/// Capture a full `TransientSnapshot` (focus, scroll offsets, text caret/selection, IME)
/// across the arena for HMR subtree replacement or silent V8 Context recycling.
pub fn NodeArena::capture_transient_snapshot(
  self : NodeArena,
) -> TransientSnapshot {
  let focused_key = self.transient_key_for_slot(self.focused_slot)
  let scroll_offsets : Map[String, (Double, Double)] = Map([])
  let text_selections : Map[String, (Int32, Int32, Int32)] = Map([])
  for slot in 0..<self.alive.length() {
    if !self.alive[slot] {
      continue
    }
    let key = self.transient_key_for_slot(slot)
    if key.length() == 0 {
      continue
    }
    if self.scroll_x[slot] != 0.0 || self.scroll_y[slot] != 0.0 {
      scroll_offsets[key] = (self.scroll_x[slot], self.scroll_y[slot])
    }
    if self.caret_pos[slot] != 0 ||
      self.selection_start[slot] != 0 ||
      self.selection_end[slot] != 0 {
      text_selections[key] = (
        self.caret_pos[slot],
        self.selection_start[slot],
        self.selection_end[slot],
      )
    }
  }
  {
    focused_key,
    scroll_offsets,
    text_selections,
    ime_composition: self.ime_composition,
  }
}

///|
/// Restore transient UI state (focus, scroll offsets, text caret/selection, IME)
/// onto matching nodes after HMR subtree replacement or Context recycling.
pub fn NodeArena::restore_transient_snapshot(
  self : NodeArena,
  snap : TransientSnapshot,
) -> Unit {
  let mut restored_focus_slot = -1
  for slot in 0..<self.alive.length() {
    if !self.alive[slot] {
      continue
    }
    let key = self.transient_key_for_slot(slot)
    if key.length() == 0 {
      continue
    }
    if snap.focused_key.length() > 0 && key == snap.focused_key {
      restored_focus_slot = slot
    }
    if snap.scroll_offsets.get(key) is Some((sx, sy)) {
      self.scroll_x[slot] = sx
      self.scroll_y[slot] = sy
      self.mark_dirty(
        slot,
        DIRTY_SCROLL | DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT,
      )
    }
    if snap.text_selections.get(key) is Some((caret, sel_s, sel_e)) {
      self.caret_pos[slot] = caret
      self.selection_start[slot] = sel_s
      self.selection_end[slot] = sel_e
      self.mark_dirty(slot, DIRTY_PAINT)
    }
  }
  if restored_focus_slot >= 0 {
    self.focused_slot = restored_focus_slot
    self.set_inter_state_mask(restored_focus_slot, INTER_FOCUSED, true)
    if snap.ime_composition is Some(comp) {
      self.ime_composition = Some({
        ..comp,
        node_id: @ui_protocol.NodeId::new(self.slot_to_id[restored_focus_slot]),
      })
    }
  }
}

///|
/// Read the retained scroll offset `(scroll_x, scroll_y)` as `Float` for a node.
pub fn NodeArena::scroll_offset(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> (Float, Float) {
  match self.slot_of(id) {
    Some(slot) =>
      (
        Float::from_double(self.scroll_x[slot]),
        Float::from_double(self.scroll_y[slot]),
      )
    None => (0.0, 0.0)
  }
}

///|
/// Read the full-precision `Double` scroll offset `(scroll_x, scroll_y)` for million-row lists.
pub fn NodeArena::scroll_offset_f64(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> (Double, Double) {
  match self.slot_of(id) {
    Some(slot) => (self.scroll_x[slot], self.scroll_y[slot])
    None => (0.0, 0.0)
  }
}

///|
fn NodeArena::has_deferred_offscreen_child(
  self : NodeArena,
  slot : Int32,
) -> Bool {
  let mut c = self.first_child[slot]
  while c != -1 {
    if self.alive[c] &&
      (self.node_flags[c] & NODE_FLAG_OFFSCREEN_DEFERRED) != 0U {
      return true
    }
    c = self.next_sibling[c]
  }
  false
}

///|
/// Update the scroll offset for a node and mark transform/hit-test dirty.
pub fn NodeArena::set_scroll_offset(
  self : NodeArena,
  id : @ui_protocol.NodeId,
  x : Float,
  y : Float,
) -> Unit {
  self.set_scroll_offset_f64(id, x.to_double(), y.to_double())
}

///|
/// Update the full-precision `Double` scroll offset for a node.
pub fn NodeArena::set_scroll_offset_f64(
  self : NodeArena,
  id : @ui_protocol.NodeId,
  x : Double,
  y : Double,
) -> Unit {
  if self.slot_of(id) is Some(slot) {
    self.smooth_scroll_targets.remove(slot)
    self.user_scrolled_slots.remove(slot)
    self.scroll_x[slot] = x
    self.scroll_y[slot] = y
    let extra = if self.has_deferred_offscreen_child(slot) {
      DIRTY_LAYOUT
    } else {
      DIRTY_NONE
    }
    self.mark_dirty(
      slot,
      DIRTY_SCROLL | DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT | extra,
    )
  }
}

///|
fn NodeArena::collect_scroll_extent_recursive(
  self : NodeArena,
  slot : Int32,
  max_r : Ref[Float],
  max_b : Ref[Float],
  has_child : Ref[Bool],
) -> Unit {
  let mut c = self.first_child[slot]
  while c != -1 {
    if self.alive[c] {
      let cs = self.layout_style[c]
      if cs.display != Some(@ui_protocol.DisplayMode::None) {
        if self.node_kind[c] == @ui_protocol.NodeKind::Group {
          self.collect_scroll_extent_recursive(c, max_r, max_b, has_child)
        } else if cs.position != Some(@ui_protocol.PositionMode::Fixed) {
          has_child.val = true
          let cr = self.layout_rect[c]
          let cm = match cs.margin {
            Some(m) => m
            None => @ui_protocol.Edge::all(0.0)
          }
          let right_e = cr.x + cr.width + cm.right
          let bot_e = cr.y + cr.height + cm.bottom
          if right_e > max_r.val {
            max_r.val = right_e
          }
          if bot_e > max_b.val {
            max_b.val = bot_e
          }
        }
      }
    }
    c = self.next_sibling[c]
  }
}

///|
/// Return the computed scrollable content dimensions `(content_w, content_h)` for a `Scroll` slot.
pub fn NodeArena::scroll_content_size_slot(
  self : NodeArena,
  slot : Int32,
) -> (Double, Double) {
  if slot < 0 || slot >= self.alive.length() || !self.alive[slot] {
    return (0.0, 0.0)
  }
  let rect = self.layout_rect[slot]
  let pad = match self.layout_style[slot].padding {
    Some(p) => p
    None => @ui_protocol.Edge::all(0.0)
  }
  let max_r : Ref[Float] = Ref(rect.x)
  let max_b : Ref[Float] = Ref(rect.y)
  let has_child : Ref[Bool] = Ref(false)
  self.collect_scroll_extent_recursive(slot, max_r, max_b, has_child)
  if !has_child.val {
    return (rect.width.to_double(), rect.height.to_double())
  }
  let cw = (max_r.val + pad.right - rect.x).to_double()
  let ch = (max_b.val + pad.bottom - rect.y).to_double()
  (
    if cw > rect.width.to_double() {
      cw
    } else {
      rect.width.to_double()
    },
    if ch > rect.height.to_double() {
      ch
    } else {
      rect.height.to_double()
    },
  )
}

///|
/// Return the maximum valid scroll offsets `(max_scroll_x, max_scroll_y)` for a `Scroll` slot.
pub fn NodeArena::max_scroll_bounds_slot(
  self : NodeArena,
  slot : Int32,
) -> (Double, Double) {
  if slot < 0 || slot >= self.alive.length() || !self.alive[slot] {
    return (0.0, 0.0)
  }
  let rect = self.layout_rect[slot]
  let (cw, ch) = self.scroll_content_size_slot(slot)
  let mx = cw - rect.width.to_double()
  let my = ch - rect.height.to_double()
  (if mx > 0.0 { mx } else { 0.0 }, if my > 0.0 { my } else { 0.0 })
}

///|
/// Clamp all live `Scroll` containers (and active smooth-scroll targets) to their laid-out bounds.
fn NodeArena::clamp_scroll_offsets_after_layout(self : NodeArena) -> Unit {
  let n = self.alive.length()
  for slot in 0..<n {
    if self.alive[slot] && self.node_kind[slot] == @ui_protocol.NodeKind::Scroll {
      let cur_x = self.scroll_x[slot]
      let cur_y = self.scroll_y[slot]
      let has_target = self.smooth_scroll_targets.contains(slot)
      let is_user_scrolled = self.user_scrolled_slots.contains(slot)
      if has_target || is_user_scrolled {
        let (max_x, max_y) = self.max_scroll_bounds_slot(slot)
        let cx = if cur_x < 0.0 {
          0.0
        } else if cur_x > max_x {
          max_x
        } else {
          cur_x
        }
        let cy = if cur_y < 0.0 {
          0.0
        } else if cur_y > max_y {
          max_y
        } else {
          cur_y
        }
        if cx != cur_x || cy != cur_y {
          self.scroll_x[slot] = cx
          self.scroll_y[slot] = cy
          self.mark_dirty(
            slot,
            DIRTY_SCROLL | DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT,
          )
        }
        if self.smooth_scroll_targets.get(slot) is Some((tx, ty)) {
          let ntx = if tx < 0.0 { 0.0 } else if tx > max_x { max_x } else { tx }
          let nty = if ty < 0.0 { 0.0 } else if ty > max_y { max_y } else { ty }
          self.smooth_scroll_targets[slot] = (ntx, nty)
        }
      }
    }
  }
}

///|
/// Accumulate a smooth-scroll wheel delta `(dx, dy)` onto `slot`, clamping the target to content bounds.
fn NodeArena::enqueue_smooth_scroll(
  self : NodeArena,
  slot : Int32,
  dx : Double,
  dy : Double,
) -> Bool {
  if slot < 0 || slot >= self.alive.length() || !self.alive[slot] {
    return false
  }
  let (max_x, max_y) = self.max_scroll_bounds_slot(slot)
  let (base_x, base_y) = match self.smooth_scroll_targets.get(slot) {
    Some(pair) => pair
    None => (self.scroll_x[slot], self.scroll_y[slot])
  }
  let raw_x = base_x + dx
  let raw_y = base_y + dy
  let tx = if raw_x < 0.0 { 0.0 } else if raw_x > max_x { max_x } else { raw_x }
  let ty = if raw_y < 0.0 { 0.0 } else if raw_y > max_y { max_y } else { raw_y }
  if max_x > 0.5 || max_y > 0.5 {
    self.scrollbar_alpha[slot] = (1.0 : Float)
  }
  self.user_scrolled_slots[slot] = true
  let delta_x = tx - self.scroll_x[slot]
  let delta_y = ty - self.scroll_y[slot]
  if delta_x > 0.05 || delta_x < -0.05 || delta_y > 0.05 || delta_y < -0.05 {
    self.smooth_scroll_targets[slot] = (tx, ty)
    self.mark_dirty(slot, DIRTY_ANIMATION | DIRTY_PAINT)
    true
  } else {
    self.smooth_scroll_targets.remove(slot)
    if max_x > 0.5 || max_y > 0.5 {
      self.mark_dirty(slot, DIRTY_PAINT)
    }
    false
  }
}

///|
/// Advance all active smooth-scroll interpolations and fading overlay scrollbars by `dt_ms`.
fn NodeArena::step_smooth_scroll(self : NodeArena, dt_ms : Double) -> Int32 {
  let eff_dt = if dt_ms < 0.0 {
    0.0
  } else if dt_ms > 50.0 {
    50.0
  } else {
    dt_ms
  }
  let mut stepped = 0
  if self.smooth_scroll_targets.length() > 0 {
    // Exponential smoothing (~52ms time constant) gives crisp, browser-grade smooth wheel motion
    // that stays frame-rate independent across 60Hz, 120Hz, 144Hz, and 240Hz displays.
    let alpha = if eff_dt <= 0.0 {
      0.0
    } else {
      1.0 - @math.exp(-eff_dt / 52.0)
    }
    let done : Array[Int32] = []
    self.smooth_scroll_targets.each(fn(slot, target) {
      if slot < 0 ||
        slot >= self.alive.length() ||
        !self.alive[slot] ||
        self.node_kind[slot] != @ui_protocol.NodeKind::Scroll {
        done.push(slot)
        return
      }
      stepped = stepped + 1
      let (max_x, max_y) = self.max_scroll_bounds_slot(slot)
      let tx = if target.0 < 0.0 {
        0.0
      } else if target.0 > max_x {
        max_x
      } else {
        target.0
      }
      let ty = if target.1 < 0.0 {
        0.0
      } else if target.1 > max_y {
        max_y
      } else {
        target.1
      }
      let prev_x = self.scroll_x[slot]
      let prev_y = self.scroll_y[slot]
      let diff_x = tx - prev_x
      let diff_y = ty - prev_y
      let abs_dx = if diff_x < 0.0 { -diff_x } else { diff_x }
      let abs_dy = if diff_y < 0.0 { -diff_y } else { diff_y }
      let (nx, ny, finished) = if abs_dx < 0.25 && abs_dy < 0.25 {
        (tx, ty, true)
      } else {
        (prev_x + diff_x * alpha, prev_y + diff_y * alpha, false)
      }
      self.scroll_x[slot] = nx
      self.scroll_y[slot] = ny
      if max_x > 0.5 || max_y > 0.5 {
        self.scrollbar_alpha[slot] = (1.0 : Float)
      }
      let extra = if self.has_deferred_offscreen_child(slot) {
        DIRTY_LAYOUT
      } else {
        DIRTY_NONE
      }
      let anim_flag = if finished { DIRTY_NONE } else { DIRTY_ANIMATION }
      self.mark_dirty(
        slot,
        DIRTY_SCROLL |
        DIRTY_TRANSFORM |
        DIRTY_HIT_TEST |
        DIRTY_PAINT |
        extra |
        anim_flag,
      )
      if self.event_handlers[slot].get(@ui_protocol.EventKind::Scroll.to_byte())
        is Some(hid) {
        let evt = @ui_protocol.EventFrame::Scroll(
          dx=Float::from_double(nx - prev_x),
          dy=Float::from_double(ny - prev_y),
          scroll_x=Float::from_double(nx),
          scroll_y=Float::from_double(ny),
        )
        self.pending_scroll_events.push((@ui_protocol.HandlerId::new(hid), evt))
      }
      if finished {
        done.push(slot)
      }
    })
    for s in done {
      self.smooth_scroll_targets.remove(s)
    }
  }
  if self.scrollbar_alpha.length() > 0 && eff_dt > 0.0 {
    let faded : Array[Int32] = []
    let decay = Float::from_double(eff_dt / 700.0)
    self.scrollbar_alpha.each(fn(slot, a) {
      if slot < 0 || slot >= self.alive.length() || !self.alive[slot] {
        faded.push(slot)
        return
      }
      if self.smooth_scroll_targets.contains(slot) ||
        slot == self.hovered_scrollbar_slot ||
        slot == self.dragging_scrollbar_slot {
        return
      }
      stepped = stepped + 1
      let next_a = a - decay
      if next_a <= (0.005 : Float) {
        faded.push(slot)
        self.mark_dirty(slot, DIRTY_PAINT)
      } else {
        self.scrollbar_alpha[slot] = next_a
        self.mark_dirty(slot, DIRTY_PAINT | DIRTY_ANIMATION)
      }
    })
    for s in faded {
      self.scrollbar_alpha.remove(s)
    }
  }
  stepped
}

///|
/// Return the monotonically increasing layout computation epoch (used by native shells to skip redundant hit-region syncs).
pub fn NodeArena::layout_epoch(self : NodeArena) -> Int32 {
  self.layout_epoch
}

///|
/// Return a monotonically increasing epoch bumped on layout passes and window hit-region/control mutations.
pub fn NodeArena::hit_region_epoch(self : NodeArena) -> Int32 {
  self.layout_epoch + self.hit_region_epoch
}

///|
/// Current generation counter for a dense arena slot.
pub fn NodeArena::slot_generation(self : NodeArena, slot : Int32) -> UInt32 {
  self.generations[slot]
}

///|
/// Current dirty flags of a node slot (`dirty_self`).
pub fn NodeArena::node_dirty_self(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> UInt32 {
  match self.slot_of(id) {
    Some(slot) => self.dirty_self[slot]
    None => DIRTY_NONE
  }
}

///|
/// Current subtree aggregate dirty flags of a node slot (`dirty_subtree`).
pub fn NodeArena::node_dirty_subtree(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> UInt32 {
  match self.slot_of(id) {
    Some(slot) => self.dirty_subtree[slot]
    None => DIRTY_NONE
  }
}

///|
/// Read the retained text payload for a node.
pub fn NodeArena::node_text(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> String? {
  match self.slot_of(id) {
    Some(slot) => Some(self.text_content[slot])
    None => None
  }
}

///|
/// Allocate or reuse an arena slot for `id` and `kind`.
pub fn NodeArena::create_node(
  self : NodeArena,
  id : @ui_protocol.NodeId,
  kind : @ui_protocol.NodeKind,
) -> Int32 {
  if self.slot_of(id) is Some(existing) {
    self.node_kind[existing] = kind
    self.mark_dirty(existing, DIRTY_LAYOUT | DIRTY_PAINT)
    return existing
  }
  let slot = match self.free_list.pop() {
    Some(reused) => {
      self.slot_to_id[reused] = id.value
      self.generations[reused] = self.generations[reused] + 1U
      self.alive[reused] = true
      self.parent[reused] = -1
      self.first_child[reused] = -1
      self.last_child[reused] = -1
      self.prev_sibling[reused] = -1
      self.next_sibling[reused] = -1
      self.node_kind[reused] = kind
      self.dirty_self[reused] = DIRTY_LAYOUT | DIRTY_PAINT
      self.dirty_subtree[reused] = DIRTY_NONE
      self.last_dirty_bits[reused] = DIRTY_LAYOUT | DIRTY_PAINT
      self.dirty_heat[reused] = 4
      self.node_flags[reused] = 0U
      self.inter_state[reused] = INTER_NONE
      self.layout_style[reused] = @ui_protocol.LayoutStyle::empty()
      self.visual_style[reused] = @ui_protocol.VisualStyle::empty()
      self.transform[reused] = @ui_protocol.Transform2D::identity()
      self.text_content[reused] = ""
      self.text_style[reused] = @ui_protocol.TextStyle::default()
      self.caret_pos[reused] = 0
      self.selection_start[reused] = 0
      self.selection_end[reused] = 0
      self.component_id[reused] = ""
      self.instance_path[reused] = ""
      self.test_id[reused] = ""
      if self.event_handlers[reused].contains(
          @ui_protocol.EventKind::PointerMove.to_byte(),
        ) {
        self.pointer_move_handlers = self.pointer_move_handlers - 1
      }
      self.event_handlers[reused].clear()
      self.focus_listeners.remove(reused)
      self.image_data.remove(reused)
      self.a11y_props.remove(reused)
      self.scroll_x[reused] = 0.0
      self.scroll_y[reused] = 0.0
      self.smooth_scroll_targets.remove(reused)
      self.user_scrolled_slots.remove(reused)
      self.scrollbar_alpha.remove(reused)
      self.layout_rect[reused] = Rect::zero()
      self.overflow_right[reused] = 0.0
      self.overflow_bottom[reused] = 0.0
      self.transition_bits[reused] = 0U
      self.transition_cfg[reused] = @ui_protocol.Transition::Instant
      self.transition_delay_ms[reused] = 0.0
      self.animate_layout_slots.remove(reused)
      self.shimmer_slots.remove(reused)
      self.shared_ids.remove(reused)
      self.effect_params.remove(reused)
      self.streaming_surfaces.remove(reused)
      self.external_textures.remove(reused)
      reused
    }
    None => {
      let next_slot = self.alive.length()
      self.slot_to_id.push(id.value)
      self.generations.push(1U)
      self.alive.push(true)
      self.parent.push(-1)
      self.first_child.push(-1)
      self.last_child.push(-1)
      self.prev_sibling.push(-1)
      self.next_sibling.push(-1)
      self.node_kind.push(kind)
      self.dirty_self.push(DIRTY_LAYOUT | DIRTY_PAINT)
      self.dirty_subtree.push(DIRTY_NONE)
      self.last_dirty_bits.push(DIRTY_LAYOUT | DIRTY_PAINT)
      self.dirty_heat.push(4)
      self.node_flags.push(0U)
      self.inter_state.push(INTER_NONE)
      self.layout_style.push(@ui_protocol.LayoutStyle::empty())
      self.visual_style.push(@ui_protocol.VisualStyle::empty())
      self.transform.push(@ui_protocol.Transform2D::identity())
      self.text_content.push("")
      self.text_style.push(@ui_protocol.TextStyle::default())
      self.caret_pos.push(0)
      self.selection_start.push(0)
      self.selection_end.push(0)
      self.component_id.push("")
      self.instance_path.push("")
      self.test_id.push("")
      self.event_handlers.push(Map([]))
      self.scroll_x.push(0.0)
      self.scroll_y.push(0.0)
      self.layout_rect.push(Rect::zero())
      self.overflow_right.push(0.0)
      self.overflow_bottom.push(0.0)
      self.transition_bits.push(0U)
      self.transition_cfg.push(@ui_protocol.Transition::Instant)
      self.transition_delay_ms.push(0.0)
      next_slot
    }
  }
  self.id_to_slot[id.value] = slot
  self.live_count = self.live_count + 1
  if self.root_slot == -1 {
    self.root_slot = slot
  }
  slot
}

///|
/// Mark `slot` dirty with `flags` and propagate upward until an ancestor already carries `flags`.
/// When layout/text invalidation reaches a `NODE_FLAG_TIGHT` relayout boundary ancestor,
/// layout propagation stops at that boundary and queues it in `tight_dirty` for O(delta) local relayout.
pub fn NodeArena::mark_dirty(
  self : NodeArena,
  slot : Int32,
  flags : UInt32,
) -> Unit {
  if slot < 0 || slot >= self.alive.length() || !self.alive[slot] {
    return
  }
  self.dirty_self[slot] = self.dirty_self[slot] | flags
  self.last_dirty_bits[slot] = self.last_dirty_bits[slot] | flags
  let heat_boost = if (flags & (DIRTY_LAYOUT | DIRTY_TEXT)) != DIRTY_NONE {
    6
  } else {
    3
  }
  let next_heat = self.dirty_heat[slot] + heat_boost
  self.dirty_heat[slot] = if next_heat > 12 { 12 } else { next_heat }
  let layout_mask = DIRTY_LAYOUT | DIRTY_TEXT | DIRTY_TEXT_WRAP
  let mut up_flags = flags
  // If this tight boundary itself receives a child/internal layout dirty mark (not its own size change),
  // keep it local; if its own style changed, SetLayoutStyle already cleared NODE_FLAG_TIGHT first.
  if (self.node_flags[slot] & NODE_FLAG_TIGHT) != 0U &&
    (up_flags & layout_mask) != DIRTY_NONE {
    if (self.node_flags[slot] & NODE_FLAG_IN_TIGHT_QUEUE) == 0U {
      self.node_flags[slot] = self.node_flags[slot] | NODE_FLAG_IN_TIGHT_QUEUE
      self.tight_dirty.push(slot)
    }
    up_flags = up_flags & layout_mask.lnot()
    if up_flags == DIRTY_NONE {
      return
    }
  }
  let mut cursor = self.parent[slot]
  while cursor != -1 {
    let existing = self.dirty_subtree[cursor]
    if (self.node_flags[cursor] & NODE_FLAG_TIGHT) != 0U &&
      (up_flags & layout_mask) != DIRTY_NONE {
      self.dirty_subtree[cursor] = existing | up_flags
      if (self.node_flags[cursor] & NODE_FLAG_IN_TIGHT_QUEUE) == 0U {
        self.node_flags[cursor] = self.node_flags[cursor] |
          NODE_FLAG_IN_TIGHT_QUEUE
        self.tight_dirty.push(cursor)
      }
      up_flags = up_flags & layout_mask.lnot()
      if up_flags == DIRTY_NONE {
        break
      }
      cursor = self.parent[cursor]
      continue
    }
    if (existing & up_flags) == up_flags {
      break
    }
    self.dirty_subtree[cursor] = existing | up_flags
    cursor = self.parent[cursor]
  }
}

///|
fn NodeArena::detach_from_parent(self : NodeArena, slot : Int32) -> Unit {
  let p = self.parent[slot]
  if p == -1 {
    return
  }
  let prev = self.prev_sibling[slot]
  let next = self.next_sibling[slot]
  if prev != -1 {
    self.next_sibling[prev] = next
  } else {
    self.first_child[p] = next
  }
  if next != -1 {
    self.prev_sibling[next] = prev
  } else {
    self.last_child[p] = prev
  }
  self.parent[slot] = -1
  self.prev_sibling[slot] = -1
  self.next_sibling[slot] = -1
  self.mark_dirty(p, DIRTY_LAYOUT | DIRTY_HIT_TEST)
}

///|
/// Insert `child` into `parent` at `index` (`-1` appends to the tail).
pub fn NodeArena::insert_child(
  self : NodeArena,
  parent_id : @ui_protocol.NodeId,
  child_id : @ui_protocol.NodeId,
  index : Int32,
) -> Unit {
  let p = match self.slot_of(parent_id) {
    Some(s) => s
    None => return
  }
  let c = match self.slot_of(child_id) {
    Some(s) => s
    None => return
  }
  if p == c {
    return
  }
  self.detach_from_parent(c)
  if self.root_slot == c {
    self.root_slot = p
  }
  self.parent[c] = p
  if index < 0 || self.first_child[p] == -1 {
    let tail = self.last_child[p]
    if tail == -1 {
      self.first_child[p] = c
      self.last_child[p] = c
    } else {
      self.next_sibling[tail] = c
      self.prev_sibling[c] = tail
      self.last_child[p] = c
    }
  } else {
    let mut cur = self.first_child[p]
    let mut pos = 0
    while cur != -1 && pos < index {
      cur = self.next_sibling[cur]
      pos = pos + 1
    }
    if cur == -1 {
      let tail = self.last_child[p]
      self.next_sibling[tail] = c
      self.prev_sibling[c] = tail
      self.last_child[p] = c
    } else {
      let prev = self.prev_sibling[cur]
      self.prev_sibling[c] = prev
      self.next_sibling[c] = cur
      self.prev_sibling[cur] = c
      if prev != -1 {
        self.next_sibling[prev] = c
      } else {
        self.first_child[p] = c
      }
    }
  }
  let child_agg = self.dirty_self[c] | self.dirty_subtree[c]
  if child_agg != DIRTY_NONE {
    self.dirty_subtree[p] = self.dirty_subtree[p] | child_agg
  }
  self.mark_dirty(p, DIRTY_LAYOUT | DIRTY_HIT_TEST)
  if child_agg != DIRTY_NONE {
    // Propagate child subtree dirty flags to ancestors of `p` without polluting `dirty_self[p]`.
    let mut anc = self.parent[p]
    let mut up = child_agg
    let layout_mask = DIRTY_LAYOUT | DIRTY_TEXT | DIRTY_TEXT_WRAP
    if (self.node_flags[p] & NODE_FLAG_TIGHT) != 0U &&
      (up & layout_mask) != DIRTY_NONE {
      if (self.node_flags[p] & NODE_FLAG_IN_TIGHT_QUEUE) == 0U {
        self.node_flags[p] = self.node_flags[p] | NODE_FLAG_IN_TIGHT_QUEUE
        self.tight_dirty.push(p)
      }
      up = up & layout_mask.lnot()
    }
    while anc != -1 && up != DIRTY_NONE {
      let existing = self.dirty_subtree[anc]
      if (self.node_flags[anc] & NODE_FLAG_TIGHT) != 0U &&
        (up & layout_mask) != DIRTY_NONE {
        self.dirty_subtree[anc] = existing | up
        if (self.node_flags[anc] & NODE_FLAG_IN_TIGHT_QUEUE) == 0U {
          self.node_flags[anc] = self.node_flags[anc] | NODE_FLAG_IN_TIGHT_QUEUE
          self.tight_dirty.push(anc)
        }
        up = up & layout_mask.lnot()
        anc = self.parent[anc]
        continue
      }
      if (existing & up) == up {
        break
      }
      self.dirty_subtree[anc] = existing | up
      anc = self.parent[anc]
    }
  }
}

///|
fn NodeArena::slot_in_subtree(
  self : NodeArena,
  root_slot : Int32,
  target_slot : Int32,
) -> Bool {
  if root_slot < 0 || target_slot < 0 {
    return false
  }
  let mut cur = target_slot
  while cur != -1 {
    if cur == root_slot {
      return true
    }
    cur = self.parent[cur]
  }
  false
}

///|
fn NodeArena::recycle_subtree(self : NodeArena, slot : Int32) -> Unit {
  if slot < 0 || !self.alive[slot] {
    return
  }
  let mut child = self.first_child[slot]
  while child != -1 {
    let next = self.next_sibling[child]
    self.recycle_subtree(child)
    child = next
  }
  let raw_id = self.slot_to_id[slot]
  if self.shared_ids.get(slot) is Some(sid) && sid.length() > 0 {
    let sr = self.slot_screen_rect(slot)
    if sr.width > (0.0 : Float) && sr.height > (0.0 : Float) {
      let vx = self.animations
        .track_velocity(slot, ANIM_PROP_TX)
        .unwrap_or((0.0 : Float))
      let vy = self.animations
        .track_velocity(slot, ANIM_PROP_TY)
        .unwrap_or((0.0 : Float))
      self.shared_element_registry[sid] = {
        rect: sr,
        vx,
        vy,
        epoch: self.layout_epoch,
      }
    }
    self.shared_ids.remove(slot)
  }
  self.animate_layout_slots.remove(slot)
  self.shimmer_slots.remove(slot)
  self.effect_params.remove(slot)
  self.streaming_surfaces.remove(slot)
  self.external_textures.remove(slot)
  self.id_to_slot.remove(raw_id)
  let tid = self.test_id[slot]
  if tid.length() > 0 && self.test_id_to_slot.get(tid) == Some(slot) {
    self.test_id_to_slot.remove(tid)
  }
  if self.focused_slot == slot {
    self.focused_slot = -1
    self.ime_composition = None
  }
  if self.hovered_slot == slot {
    self.hovered_slot = -1
  }
  if self.pressed_slot == slot {
    self.pressed_slot = -1
  }
  if self.captured_slot == slot {
    self.captured_slot = -1
  }
  self.alive[slot] = false
  self.parent[slot] = -1
  self.first_child[slot] = -1
  self.last_child[slot] = -1
  self.prev_sibling[slot] = -1
  self.next_sibling[slot] = -1
  self.dirty_self[slot] = DIRTY_NONE
  self.dirty_subtree[slot] = DIRTY_NONE
  self.last_dirty_bits[slot] = DIRTY_NONE
  self.dirty_heat[slot] = 0
  self.node_flags[slot] = 0U
  self.inter_state[slot] = INTER_NONE
  self.caret_pos[slot] = 0
  self.selection_start[slot] = 0
  self.selection_end[slot] = 0
  self.test_id[slot] = ""
  if self.event_handlers[slot].contains(
      @ui_protocol.EventKind::PointerMove.to_byte(),
    ) {
    self.pointer_move_handlers = self.pointer_move_handlers - 1
  }
  self.event_handlers[slot].clear()
  self.focus_listeners.remove(slot)
  self.layout_observer_slots.remove(slot)
  self.last_reported_layout.remove(slot)
  self.image_data.remove(slot)
  self.custom_animator_active.remove(slot)
  unregister_custom_animator(@ui_protocol.NodeId::new(raw_id))
  self.a11y_props.remove(slot)
  self.scroll_x[slot] = 0.0
  self.scroll_y[slot] = 0.0
  self.overflow_right[slot] = 0.0
  self.overflow_bottom[slot] = 0.0
  self.smooth_scroll_targets.remove(slot)
  self.user_scrolled_slots.remove(slot)
  self.scrollbar_alpha.remove(slot)
  if self.hovered_scrollbar_slot == slot {
    self.hovered_scrollbar_slot = -1
  }
  if self.dragging_scrollbar_slot == slot {
    self.dragging_scrollbar_slot = -1
  }
  self.transition_bits[slot] = 0U
  self.transition_cfg[slot] = @ui_protocol.Transition::Instant
  self.transition_delay_ms[slot] = 0.0
  self.animations.reap_node(slot)
  self.free_list.push(slot)
  self.live_count = self.live_count - 1
  if self.root_slot == slot {
    self.root_slot = -1
  }
}

///|
/// Collect `EventFrame::LayoutChanged` notifications for every alive node that opted in
/// via `BindEvent(LayoutChanged)` whose live viewport screen `Rect` (accounting for
/// ancestor scroll offsets and transforms) changed since the last report.
/// Runs in O(observers) with zero work when no layout observers are registered.
pub fn NodeArena::collect_layout_changes(
  self : NodeArena,
) -> Array[(@ui_protocol.HandlerId, @ui_protocol.EventFrame)] {
  if self.layout_observer_slots.length() == 0 {
    return []
  }
  let out : Array[(@ui_protocol.HandlerId, @ui_protocol.EventFrame)] = []
  self.layout_observer_slots.each(fn(slot, hid) {
    if slot >= 0 && slot < self.alive.length() && self.alive[slot] {
      let rect = self.slot_screen_rect(slot)
      let changed = match self.last_reported_layout.get(slot) {
        Some(prev) => prev != rect
        None => true
      }
      if changed {
        self.last_reported_layout[slot] = rect
        out.push(
          (
            @ui_protocol.HandlerId::new(hid),
            @ui_protocol.EventFrame::LayoutChanged(
              x=rect.x,
              y=rect.y,
              width=rect.width,
              height=rect.height,
            ),
          ),
        )
      }
    }
  })
  out
}

///|
fn NodeArena::mark_subtree_retired(self : NodeArena, slot : Int32) -> Unit {
  if slot < 0 || !self.alive[slot] {
    return
  }
  let mut child = self.first_child[slot]
  while child != -1 {
    let next = self.next_sibling[child]
    self.mark_subtree_retired(child)
    child = next
  }
  let raw_id = self.slot_to_id[slot]
  if self.shared_ids.get(slot) is Some(sid) && sid.length() > 0 {
    let sr = self.slot_screen_rect(slot)
    if sr.width > (0.0 : Float) && sr.height > (0.0 : Float) {
      let vx = self.animations
        .track_velocity(slot, ANIM_PROP_TX)
        .unwrap_or((0.0 : Float))
      let vy = self.animations
        .track_velocity(slot, ANIM_PROP_TY)
        .unwrap_or((0.0 : Float))
      self.shared_element_registry[sid] = {
        rect: sr,
        vx,
        vy,
        epoch: self.layout_epoch,
      }
    }
    self.shared_ids.remove(slot)
  }
  self.animate_layout_slots.remove(slot)
  self.shimmer_slots.remove(slot)
  self.effect_params.remove(slot)
  self.streaming_surfaces.remove(slot)
  self.external_textures.remove(slot)
  self.id_to_slot.remove(raw_id)
  let tid = self.test_id[slot]
  if tid.length() > 0 && self.test_id_to_slot.get(tid) == Some(slot) {
    self.test_id_to_slot.remove(tid)
  }
  if self.focused_slot == slot {
    self.focused_slot = -1
    self.ime_composition = None
  }
  if self.hovered_slot == slot {
    self.hovered_slot = -1
  }
  if self.pressed_slot == slot {
    self.pressed_slot = -1
  }
  if self.captured_slot == slot {
    self.captured_slot = -1
  }
  self.alive[slot] = false
  self.node_flags[slot] = self.node_flags[slot] | NODE_FLAG_REMOVED
  self.parent[slot] = -1
  self.first_child[slot] = -1
  self.last_child[slot] = -1
  self.prev_sibling[slot] = -1
  self.next_sibling[slot] = -1
  self.live_count = self.live_count - 1
  if self.root_slot == slot {
    self.root_slot = -1
  }
  self.retired.push(slot)
}

///|
/// Defer node retirement until end-of-frame `flush_retired()` to prevent mid-frame dangling reads
/// during Paint/HitTest while immediately detaching the subtree from the live hierarchy.
pub fn NodeArena::retire_node(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> Unit {
  match self.slot_of(id) {
    Some(slot) => {
      self.detach_from_parent(slot)
      self.mark_subtree_retired(slot)
    }
    None => ()
  }
}

///|
/// Reclaim all deferred-retired slots at end-of-frame (Present completion),
/// clearing side tables, reaping animation tracks, and returning slots to `free_list`.
pub fn NodeArena::flush_retired(self : NodeArena) -> Int32 {
  let count = self.retired.length()
  if count == 0 {
    return 0
  }
  for slot in self.retired {
    self.dirty_self[slot] = DIRTY_NONE
    self.dirty_subtree[slot] = DIRTY_NONE
    self.last_dirty_bits[slot] = DIRTY_NONE
    self.dirty_heat[slot] = 0
    self.node_flags[slot] = 0U
    self.inter_state[slot] = INTER_NONE
    self.caret_pos[slot] = 0
    self.selection_start[slot] = 0
    self.selection_end[slot] = 0
    self.test_id[slot] = ""
    if self.event_handlers[slot].contains(
        @ui_protocol.EventKind::PointerMove.to_byte(),
      ) {
      self.pointer_move_handlers = self.pointer_move_handlers - 1
    }
    self.event_handlers[slot].clear()
    self.focus_listeners.remove(slot)
    self.image_data.remove(slot)
    self.custom_animator_active.remove(slot)
    self.shimmer_slots.remove(slot)
    unregister_custom_animator(@ui_protocol.NodeId::new(self.slot_to_id[slot]))
    self.a11y_props.remove(slot)
    self.scroll_x[slot] = 0.0
    self.scroll_y[slot] = 0.0
    self.overflow_right[slot] = 0.0
    self.overflow_bottom[slot] = 0.0
    self.smooth_scroll_targets.remove(slot)
    self.user_scrolled_slots.remove(slot)
    self.scrollbar_alpha.remove(slot)
    self.transition_bits[slot] = 0U
    self.transition_cfg[slot] = @ui_protocol.Transition::Instant
    self.animations.reap_node(slot)
    self.free_list.push(slot)
  }
  self.retired.clear()
  count
}

///|
/// Number of node slots awaiting end-of-frame deferred retirement.
pub fn NodeArena::deferred_retirement_count(self : NodeArena) -> Int32 {
  self.retired.length()
}

///|
/// Remove a node and recycle its entire subtree into `free_list`.
pub fn NodeArena::remove_node(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> Unit {
  match self.slot_of(id) {
    Some(slot) => {
      self.detach_from_parent(slot)
      self.recycle_subtree(slot)
    }
    None => ()
  }
}

///|
/// Replace `old_root` in `parent` with `new_root` in place, preserving sibling order,
/// scroll offset, and focus mapping.
pub fn NodeArena::replace_subtree(
  self : NodeArena,
  parent_id : @ui_protocol.NodeId,
  old_root_id : @ui_protocol.NodeId,
  new_root_id : @ui_protocol.NodeId,
) -> Unit {
  let old_slot = match self.slot_of(old_root_id) {
    Some(s) => s
    None => return
  }
  let new_slot = match self.slot_of(new_root_id) {
    Some(s) => s
    None => return
  }
  // Preserve transient scroll offset, focus, text caret/selection, and IME state across HMR subtree swap.
  let saved_scroll_x = self.scroll_x[old_slot]
  let saved_scroll_y = self.scroll_y[old_slot]
  let saved_caret = self.caret_pos[old_slot]
  let saved_sel_start = self.selection_start[old_slot]
  let saved_sel_end = self.selection_end[old_slot]
  let had_focus = self.slot_in_subtree(old_slot, self.focused_slot)
  let focused_tid = if had_focus { self.test_id[self.focused_slot] } else { "" }
  let saved_focused_caret = if had_focus {
    self.caret_pos[self.focused_slot]
  } else {
    0
  }
  let saved_focused_sel_start = if had_focus {
    self.selection_start[self.focused_slot]
  } else {
    0
  }
  let saved_focused_sel_end = if had_focus {
    self.selection_end[self.focused_slot]
  } else {
    0
  }
  let saved_ime = if had_focus { self.ime_composition } else { None }

  if parent_id == @ui_protocol.NodeId::invalid() && self.root_slot == old_slot {
    self.detach_from_parent(new_slot)
    self.root_slot = new_slot
    self.scroll_x[new_slot] = saved_scroll_x
    self.scroll_y[new_slot] = saved_scroll_y
    self.caret_pos[new_slot] = saved_caret
    self.selection_start[new_slot] = saved_sel_start
    self.selection_end[new_slot] = saved_sel_end
    self.recycle_subtree(old_slot)
    if had_focus {
      let target_focus = if focused_tid.length() > 0 &&
        self.slot_by_test_id(focused_tid) is Some(restored) {
        restored
      } else {
        new_slot
      }
      self.focused_slot = target_focus
      self.set_inter_state_mask(target_focus, INTER_FOCUSED, true)
      self.caret_pos[target_focus] = saved_focused_caret
      self.selection_start[target_focus] = saved_focused_sel_start
      self.selection_end[target_focus] = saved_focused_sel_end
      if saved_ime is Some(comp) {
        self.ime_composition = Some({
          ..comp,
          node_id: @ui_protocol.NodeId::new(self.slot_to_id[target_focus]),
        })
      }
    }
    self.mark_dirty(new_slot, DIRTY_LAYOUT | DIRTY_PAINT | DIRTY_HIT_TEST)
    return
  }

  let p = match self.slot_of(parent_id) {
    Some(s) => s
    None => return
  }
  if self.parent[old_slot] != p {
    return
  }
  self.detach_from_parent(new_slot)
  let prev = self.prev_sibling[old_slot]
  let next = self.next_sibling[old_slot]
  self.parent[new_slot] = p
  self.prev_sibling[new_slot] = prev
  self.next_sibling[new_slot] = next
  if prev != -1 {
    self.next_sibling[prev] = new_slot
  } else {
    self.first_child[p] = new_slot
  }
  if next != -1 {
    self.prev_sibling[next] = new_slot
  } else {
    self.last_child[p] = new_slot
  }
  self.scroll_x[new_slot] = saved_scroll_x
  self.scroll_y[new_slot] = saved_scroll_y
  self.caret_pos[new_slot] = saved_caret
  self.selection_start[new_slot] = saved_sel_start
  self.selection_end[new_slot] = saved_sel_end
  self.parent[old_slot] = -1
  self.prev_sibling[old_slot] = -1
  self.next_sibling[old_slot] = -1
  self.recycle_subtree(old_slot)
  if had_focus {
    let target_focus = if focused_tid.length() > 0 &&
      self.slot_by_test_id(focused_tid) is Some(restored) {
      restored
    } else {
      new_slot
    }
    self.focused_slot = target_focus
    self.set_inter_state_mask(target_focus, INTER_FOCUSED, true)
    self.caret_pos[target_focus] = saved_focused_caret
    self.selection_start[target_focus] = saved_focused_sel_start
    self.selection_end[target_focus] = saved_focused_sel_end
    if saved_ime is Some(comp) {
      self.ime_composition = Some({
        ..comp,
        node_id: @ui_protocol.NodeId::new(self.slot_to_id[target_focus]),
      })
    }
  }
  self.mark_dirty(p, DIRTY_LAYOUT | DIRTY_PAINT | DIRTY_HIT_TEST)
}

///|
/// Merge non-empty layout delta fields onto an existing style record.
fn merge_layout(
  dst : @ui_protocol.LayoutStyle,
  delta : @ui_protocol.LayoutStyle,
) -> @ui_protocol.LayoutStyle {
  {
    direction: match delta.direction {
      Some(_) => delta.direction
      None => dst.direction
    },
    gap: match delta.gap {
      Some(_) => delta.gap
      None => dst.gap
    },
    padding: match delta.padding {
      Some(_) => delta.padding
      None => dst.padding
    },
    align: match delta.align {
      Some(_) => delta.align
      None => dst.align
    },
    justify: match delta.justify {
      Some(_) => delta.justify
      None => dst.justify
    },
    width: match delta.width {
      Some(_) => delta.width
      None => dst.width
    },
    height: match delta.height {
      Some(_) => delta.height
      None => dst.height
    },
    flex_grow: match delta.flex_grow {
      Some(_) => delta.flex_grow
      None => dst.flex_grow
    },
    display: match delta.display {
      Some(_) => delta.display
      None => dst.display
    },
    flex_wrap: match delta.flex_wrap {
      Some(_) => delta.flex_wrap
      None => dst.flex_wrap
    },
    flex_shrink: match delta.flex_shrink {
      Some(_) => delta.flex_shrink
      None => dst.flex_shrink
    },
    cross_gap: match delta.cross_gap {
      Some(_) => delta.cross_gap
      None => dst.cross_gap
    },
    margin: match delta.margin {
      Some(_) => delta.margin
      None => dst.margin
    },
    align_self: match delta.align_self {
      Some(_) => delta.align_self
      None => dst.align_self
    },
    min_width: match delta.min_width {
      Some(_) => delta.min_width
      None => dst.min_width
    },
    max_width: match delta.max_width {
      Some(_) => delta.max_width
      None => dst.max_width
    },
    min_height: match delta.min_height {
      Some(_) => delta.min_height
      None => dst.min_height
    },
    max_height: match delta.max_height {
      Some(_) => delta.max_height
      None => dst.max_height
    },
    grid_columns: match delta.grid_columns {
      Some(_) => delta.grid_columns
      None => dst.grid_columns
    },
    grid_rows: match delta.grid_rows {
      Some(_) => delta.grid_rows
      None => dst.grid_rows
    },
    grid_column_span: match delta.grid_column_span {
      Some(_) => delta.grid_column_span
      None => dst.grid_column_span
    },
    grid_row_span: match delta.grid_row_span {
      Some(_) => delta.grid_row_span
      None => dst.grid_row_span
    },
    position: match delta.position {
      Some(_) => delta.position
      None => dst.position
    },
    top: match delta.top {
      Some(_) => delta.top
      None => dst.top
    },
    right: match delta.right {
      Some(_) => delta.right
      None => dst.right
    },
    bottom: match delta.bottom {
      Some(_) => delta.bottom
      None => dst.bottom
    },
    left: match delta.left {
      Some(_) => delta.left
      None => dst.left
    },
    z_index: match delta.z_index {
      Some(_) => delta.z_index
      None => dst.z_index
    },
    grid_auto_fit_min: match delta.grid_auto_fit_min {
      Some(_) => delta.grid_auto_fit_min
      None => dst.grid_auto_fit_min
    },
    scrollbar_mode: match delta.scrollbar_mode {
      Some(_) => delta.scrollbar_mode
      None => dst.scrollbar_mode
    },
  }
}

///|
/// Merge non-empty visual delta fields onto an existing visual style record.
fn merge_visual(
  dst : @ui_protocol.VisualStyle,
  delta : @ui_protocol.VisualStyle,
) -> @ui_protocol.VisualStyle {
  {
    bg_color: match delta.bg_color {
      Some(_) => delta.bg_color
      None => dst.bg_color
    },
    radius: match delta.radius {
      Some(_) => delta.radius
      None => dst.radius
    },
    opacity: match delta.opacity {
      Some(_) => delta.opacity
      None => dst.opacity
    },
    border_width: match delta.border_width {
      Some(_) => delta.border_width
      None => dst.border_width
    },
    border_color: match delta.border_color {
      Some(_) => delta.border_color
      None => dst.border_color
    },
    shadow: match delta.shadow {
      Some(_) => delta.shadow
      None => dst.shadow
    },
    bg_gradient: match delta.bg_gradient {
      Some(_) => delta.bg_gradient
      None => dst.bg_gradient
    },
    border_gradient: match delta.border_gradient {
      Some(_) => delta.border_gradient
      None => dst.border_gradient
    },
    inset_shadow: match delta.inset_shadow {
      Some(_) => delta.inset_shadow
      None => dst.inset_shadow
    },
    blend_mode: match delta.blend_mode {
      Some(_) => delta.blend_mode
      None => dst.blend_mode
    },
    clip_overflow: match delta.clip_overflow {
      Some(_) => delta.clip_overflow
      None => dst.clip_overflow
    },
    effect: match delta.effect {
      Some(_) => delta.effect
      None => dst.effect
    },
    window_region: match delta.window_region {
      Some(_) => delta.window_region
      None => dst.window_region
    },
    window_control: match delta.window_control {
      Some(_) => delta.window_control
      None => dst.window_control
    },
    animate_layout: match delta.animate_layout {
      Some(_) => delta.animate_layout
      None => dst.animate_layout
    },
    shared_id: match delta.shared_id {
      Some(_) => delta.shared_id
      None => dst.shared_id
    },
    transition_delay_ms: match delta.transition_delay_ms {
      Some(_) => delta.transition_delay_ms
      None => dst.transition_delay_ms
    },
    cursor: match delta.cursor {
      Some(_) => delta.cursor
      None => dst.cursor
    },
    text_overflow: match delta.text_overflow {
      Some(_) => delta.text_overflow
      None => dst.text_overflow
    },
    pointer_events_none: match delta.pointer_events_none {
      Some(_) => delta.pointer_events_none
      None => dst.pointer_events_none
    },
    shimmer: match delta.shimmer {
      Some(_) => delta.shimmer
      None => dst.shimmer
    },
  }
}

///|
fn NodeArena::sync_visual_metadata(
  self : NodeArena,
  slot : Int32,
  style : @ui_protocol.VisualStyle,
) -> Unit {
  if style.animate_layout is Some(enabled) {
    if enabled {
      self.node_flags[slot] = self.node_flags[slot] | NODE_FLAG_ANIMATE_LAYOUT
      self.animate_layout_slots[slot] = true
    } else {
      self.node_flags[slot] = self.node_flags[slot] &
        NODE_FLAG_ANIMATE_LAYOUT.lnot()
      self.animate_layout_slots.remove(slot)
    }
  }
  if style.shimmer is Some(enabled) {
    if enabled {
      self.shimmer_slots[slot] = true
    } else {
      self.shimmer_slots.remove(slot)
    }
  }
  if style.shared_id is Some(sid) {
    if sid.length() > 0 {
      self.shared_ids[slot] = sid
    } else {
      self.shared_ids.remove(slot)
    }
  }
  if style.transition_delay_ms is Some(d) {
    self.transition_delay_ms[slot] = if d > (0.0 : Float) {
      d
    } else {
      (0.0 : Float)
    }
  }
}

///|
fn NodeArena::spawn_effect_transition(
  self : NodeArena,
  slot : Int32,
  gen : UInt32,
  old_eff : @ui_protocol.VisualEffect,
  new_eff : @ui_protocol.VisualEffect,
  cfg : @ui_protocol.Transition,
  delay_ms : Float,
) -> Bool {
  let upsert_c = fn(
    old_c : @ui_protocol.Color,
    new_c : @ui_protocol.Color,
  ) -> Bool {
    let a = self.animations.upsert_with_velocity(
      slot,
      gen,
      ANIM_PROP_EFFECT_TINT_R,
      Float::from_int(old_c.r.to_int()),
      Float::from_int(new_c.r.to_int()),
      cfg,
      delay_ms~,
    )
    let b = self.animations.upsert_with_velocity(
      slot,
      gen,
      ANIM_PROP_EFFECT_TINT_G,
      Float::from_int(old_c.g.to_int()),
      Float::from_int(new_c.g.to_int()),
      cfg,
      delay_ms~,
    )
    let c = self.animations.upsert_with_velocity(
      slot,
      gen,
      ANIM_PROP_EFFECT_TINT_B,
      Float::from_int(old_c.b.to_int()),
      Float::from_int(new_c.b.to_int()),
      cfg,
      delay_ms~,
    )
    let d = self.animations.upsert_with_velocity(
      slot,
      gen,
      ANIM_PROP_EFFECT_TINT_A,
      Float::from_int(old_c.a.to_int()),
      Float::from_int(new_c.a.to_int()),
      cfg,
      delay_ms~,
    )
    a || b || c || d
  }
  match (old_eff, new_eff) {
    (
      BackdropBlur(radius=r0, saturation=s0, tint=t0),
      BackdropBlur(radius=r1, saturation=s1, tint=t1),
    ) => {
      let a = self.animations.upsert_with_velocity(
        slot,
        gen,
        ANIM_PROP_EFFECT_P0,
        r0,
        r1,
        cfg,
        delay_ms~,
      )
      let b = self.animations.upsert_with_velocity(
        slot,
        gen,
        ANIM_PROP_EFFECT_P1,
        s0,
        s1,
        cfg,
        delay_ms~,
      )
      let c = upsert_c(t0, t1)
      a || b || c
    }
    (
      FrostGlass(strength=st0, blur=b0, rim_intensity=ri0, tint=t0),
      FrostGlass(strength=st1, blur=b1, rim_intensity=ri1, tint=t1),
    ) => {
      let a = self.animations.upsert_with_velocity(
        slot,
        gen,
        ANIM_PROP_EFFECT_P0,
        st0,
        st1,
        cfg,
        delay_ms~,
      )
      let b = self.animations.upsert_with_velocity(
        slot,
        gen,
        ANIM_PROP_EFFECT_P1,
        b0,
        b1,
        cfg,
        delay_ms~,
      )
      let c = self.animations.upsert_with_velocity(
        slot,
        gen,
        ANIM_PROP_EFFECT_P2,
        ri0,
        ri1,
        cfg,
        delay_ms~,
      )
      let d = upsert_c(t0, t1)
      a || b || c || d
    }
    (
      JellyGlass(blur=b0, bevel=bv0, depth=d0, tint=t0),
      JellyGlass(blur=b1, bevel=bv1, depth=d1, tint=t1),
    ) => {
      let a = self.animations.upsert_with_velocity(
        slot,
        gen,
        ANIM_PROP_EFFECT_P0,
        b0,
        b1,
        cfg,
        delay_ms~,
      )
      let b = self.animations.upsert_with_velocity(
        slot,
        gen,
        ANIM_PROP_EFFECT_P1,
        bv0,
        bv1,
        cfg,
        delay_ms~,
      )
      let c = self.animations.upsert_with_velocity(
        slot,
        gen,
        ANIM_PROP_EFFECT_P2,
        d0,
        d1,
        cfg,
        delay_ms~,
      )
      let d = upsert_c(t0, t1)
      a || b || c || d
    }
    (
      OuterGlow(color=c0, radius=r0, strength=s0),
      OuterGlow(color=c1, radius=r1, strength=s1),
    ) => {
      let a = self.animations.upsert_with_velocity(
        slot,
        gen,
        ANIM_PROP_EFFECT_P0,
        r0,
        r1,
        cfg,
        delay_ms~,
      )
      let b = self.animations.upsert_with_velocity(
        slot,
        gen,
        ANIM_PROP_EFFECT_P1,
        s0,
        s1,
        cfg,
        delay_ms~,
      )
      let c = upsert_c(c0, c1)
      a || b || c
    }
    (
      CrtGlass(scanlines=sc0, curvature=cv0, vignette=v0),
      CrtGlass(scanlines=sc1, curvature=cv1, vignette=v1),
    ) => {
      let a = self.animations.upsert_with_velocity(
        slot,
        gen,
        ANIM_PROP_EFFECT_P0,
        sc0,
        sc1,
        cfg,
        delay_ms~,
      )
      let b = self.animations.upsert_with_velocity(
        slot,
        gen,
        ANIM_PROP_EFFECT_P1,
        cv0,
        cv1,
        cfg,
        delay_ms~,
      )
      let c = self.animations.upsert_with_velocity(
        slot,
        gen,
        ANIM_PROP_EFFECT_P2,
        v0,
        v1,
        cfg,
        delay_ms~,
      )
      a || b || c
    }
    _ => false
  }
}

///|
/// Read the 32-float custom shader parameter buffer stored on `id`, if any.
pub fn NodeArena::effect_params_of(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> Array[Float]? {
  match self.slot_of(id) {
    Some(slot) => self.effect_params.get(slot).map(fn(a) { a.copy() })
    None => None
  }
}

///|
/// Mark every alive retained node bound to `surface_id` paint-dirty after a streaming frame update.
pub fn NodeArena::mark_streaming_surface_dirty(
  self : NodeArena,
  surface_id : UInt32,
) -> Int32 {
  let mut marked = 0
  self.streaming_surfaces.each(fn(slot, binding) {
    if binding.surface_id == surface_id &&
      slot >= 0 &&
      slot < self.alive.length() &&
      self.alive[slot] {
      self.mark_dirty(slot, DIRTY_PAINT)
      marked = marked + 1
    }
  })
  marked
}

///|
/// Apply a single decoded protocol `Command` directly onto the retained SoA arena.
pub fn NodeArena::apply_command(
  self : NodeArena,
  cmd : @ui_protocol.Command,
) -> Unit {
  match cmd {
    CreateNode(id~, kind~, ..) => {
      let _ = self.create_node(id, kind)
    }
    RemoveNode(id~) => self.remove_node(id)
    InsertChild(parent~, child~, index~) =>
      self.insert_child(parent, child, index)
    ReplaceSubtree(parent~, old_root~, new_root~) =>
      self.replace_subtree(parent, old_root, new_root)
    SetLayoutStyle(id~, style~) =>
      if self.slot_of(id) is Some(slot) {
        let cur = self.layout_style[slot]
        let cfg = self.transition_cfg[slot]
        let bits = self.transition_bits[slot]
        let delay = self.transition_delay_ms[slot]
        let gen = self.generations[slot]
        let mut merged = merge_layout(cur, style)
        let mut spawned = false
        if cfg == @ui_protocol.Transition::Instant || bits == 0U {
          if style.width is Some(_) {
            self.animations.cancel_prop(slot, gen, ANIM_PROP_WIDTH)
          }
          if style.height is Some(_) {
            self.animations.cancel_prop(slot, gen, ANIM_PROP_HEIGHT)
          }
          if style.max_height is Some(_) {
            self.animations.cancel_prop(slot, gen, ANIM_PROP_MAX_HEIGHT)
          }
        } else {
          match style.width {
            Some(@ui_protocol.Size::Px(tw)) if (bits & ANIM_BIT_WIDTH) != 0U => {
              let start_w : Float? = match cur.width {
                Some(@ui_protocol.Size::Px(ow)) => Some(ow)
                _ =>
                  if self.layout_rect[slot].width > (0.0 : Float) {
                    Some(self.layout_rect[slot].width)
                  } else {
                    None
                  }
              }
              if start_w is Some(ow) &&
                self.animations.upsert_with_velocity(
                  slot,
                  gen,
                  ANIM_PROP_WIDTH,
                  ow,
                  tw,
                  cfg,
                  delay_ms=delay,
                ) {
                spawned = true
                merged = { ..merged, width: Some(@ui_protocol.Size::Px(ow)), }
              }
            }
            Some(_) => self.animations.cancel_prop(slot, gen, ANIM_PROP_WIDTH)
            None => ()
          }
          match style.height {
            Some(@ui_protocol.Size::Px(th)) if (bits & ANIM_BIT_HEIGHT) != 0U => {
              let start_h : Float? = match cur.height {
                Some(@ui_protocol.Size::Px(oh)) => Some(oh)
                _ =>
                  if self.layout_rect[slot].height > (0.0 : Float) {
                    Some(self.layout_rect[slot].height)
                  } else {
                    None
                  }
              }
              if start_h is Some(oh) &&
                self.animations.upsert_with_velocity(
                  slot,
                  gen,
                  ANIM_PROP_HEIGHT,
                  oh,
                  th,
                  cfg,
                  delay_ms=delay,
                ) {
                spawned = true
                merged = { ..merged, height: Some(@ui_protocol.Size::Px(oh)), }
              }
            }
            Some(_) => self.animations.cancel_prop(slot, gen, ANIM_PROP_HEIGHT)
            None => ()
          }
          match style.max_height {
            Some(@ui_protocol.Size::Px(tmh)) if (bits & ANIM_BIT_HEIGHT) != 0U => {
              let start_mh : Float? = match cur.max_height {
                Some(@ui_protocol.Size::Px(omh)) => Some(omh)
                _ =>
                  if self.layout_rect[slot].height > (0.0 : Float) {
                    Some(self.layout_rect[slot].height)
                  } else {
                    None
                  }
              }
              if start_mh is Some(omh) &&
                self.animations.upsert_with_velocity(
                  slot,
                  gen,
                  ANIM_PROP_MAX_HEIGHT,
                  omh,
                  tmh,
                  cfg,
                  delay_ms=delay,
                ) {
                spawned = true
                merged = {
                  ..merged,
                  max_height: Some(@ui_protocol.Size::Px(omh)),
                }
              }
            }
            Some(_) =>
              self.animations.cancel_prop(slot, gen, ANIM_PROP_MAX_HEIGHT)
            None => ()
          }
        }
        self.layout_style[slot] = merged
        if style.display == Some(@ui_protocol.DisplayMode::None) &&
          self.focused_slot >= 0 &&
          self.slot_in_subtree(slot, self.focused_slot) {
          self.clear_focus()
        }
        // Conservatively clear NODE_FLAG_TIGHT whenever layout style changes so parent relayout runs.
        self.node_flags[slot] = self.node_flags[slot] & NODE_FLAG_TIGHT.lnot()
        let anim_flag = if spawned { DIRTY_ANIMATION } else { DIRTY_NONE }
        self.mark_dirty(
          slot,
          DIRTY_LAYOUT | DIRTY_HIT_TEST | DIRTY_PAINT | anim_flag,
        )
      }
    SetVisualStyle(id~, style~) =>
      if self.slot_of(id) is Some(slot) {
        self.sync_visual_metadata(slot, style)
        if style.window_region is Some(_) || style.window_control is Some(_) {
          self.hit_region_epoch = self.hit_region_epoch + 1
        }
        let cfg = self.transition_cfg[slot]
        let bits = self.transition_bits[slot]
        let delay = self.transition_delay_ms[slot]
        let extra_dirty = (if style.text_overflow is Some(_) {
            DIRTY_LAYOUT
          } else {
            DIRTY_NONE
          }) |
          (if style.cursor is Some(_) { DIRTY_HIT_TEST } else { DIRTY_NONE })
        if cfg == @ui_protocol.Transition::Instant || bits == 0U {
          let gen = self.generations[slot]
          if style.shadow is Some(_) {
            self.animations.cancel_prop(slot, gen, ANIM_PROP_SHADOW_BLUR)
            self.animations.cancel_prop(slot, gen, ANIM_PROP_SHADOW_SPREAD)
            self.animations.cancel_prop(slot, gen, ANIM_PROP_SHADOW_R)
            self.animations.cancel_prop(slot, gen, ANIM_PROP_SHADOW_G)
            self.animations.cancel_prop(slot, gen, ANIM_PROP_SHADOW_B)
            self.animations.cancel_prop(slot, gen, ANIM_PROP_SHADOW_A)
          }
          if style.opacity is Some(_) {
            self.animations.cancel_prop(slot, gen, ANIM_PROP_OPACITY)
          }
          self.visual_style[slot] = merge_visual(self.visual_style[slot], style)
          // Paint-only mutation never sets DIRTY_LAYOUT (unless text_overflow changed).
          self.mark_dirty(slot, DIRTY_PAINT | extra_dirty)
        } else {
          let cur = self.visual_style[slot]
          let gen = self.generations[slot]
          let mut spawned = false
          let mut next_bg = cur.bg_color
          if style.bg_color is Some(target_c) {
            if (bits & ANIM_BIT_BG_COLOR) != 0U && cur.bg_color is Some(old_c) {
              let a = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_BG_R,
                Float::from_int(old_c.r.to_int()),
                Float::from_int(target_c.r.to_int()),
                cfg,
                delay_ms=delay,
              )
              let b = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_BG_G,
                Float::from_int(old_c.g.to_int()),
                Float::from_int(target_c.g.to_int()),
                cfg,
                delay_ms=delay,
              )
              let c = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_BG_B,
                Float::from_int(old_c.b.to_int()),
                Float::from_int(target_c.b.to_int()),
                cfg,
                delay_ms=delay,
              )
              let d = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_BG_A,
                Float::from_int(old_c.a.to_int()),
                Float::from_int(target_c.a.to_int()),
                cfg,
                delay_ms=delay,
              )
              if a || b || c || d {
                spawned = true
              } else {
                next_bg = Some(target_c)
              }
            } else {
              next_bg = Some(target_c)
            }
          }
          let mut next_radius = cur.radius
          if style.radius is Some(target_r) {
            if (bits & ANIM_BIT_RADIUS) != 0U {
              let old_r = match cur.radius {
                Some(r) => r
                None => (0.0 : Float)
              }
              if self.animations.upsert_with_velocity(
                  slot,
                  gen,
                  ANIM_PROP_RADIUS,
                  old_r,
                  target_r,
                  cfg,
                  delay_ms=delay,
                ) {
                spawned = true
              } else {
                next_radius = Some(target_r)
              }
            } else {
              next_radius = Some(target_r)
            }
          }
          let mut next_opacity = cur.opacity
          if style.opacity is Some(target_op) {
            if (bits & ANIM_BIT_OPACITY) != 0U {
              let old_op = match cur.opacity {
                Some(o) => o
                None => (1.0 : Float)
              }
              if self.animations.upsert_with_velocity(
                  slot,
                  gen,
                  ANIM_PROP_OPACITY,
                  old_op,
                  target_op,
                  cfg,
                  delay_ms=delay,
                ) {
                spawned = true
              } else {
                next_opacity = Some(target_op)
              }
            } else {
              next_opacity = Some(target_op)
            }
          }
          let mut next_border_color = cur.border_color
          if style.border_color is Some(target_bc) {
            if (bits & ANIM_BIT_BORDER_COLOR) != 0U &&
              cur.border_color is Some(old_bc) {
              let a = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_BORDER_R,
                Float::from_int(old_bc.r.to_int()),
                Float::from_int(target_bc.r.to_int()),
                cfg,
                delay_ms=delay,
              )
              let b = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_BORDER_G,
                Float::from_int(old_bc.g.to_int()),
                Float::from_int(target_bc.g.to_int()),
                cfg,
                delay_ms=delay,
              )
              let c = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_BORDER_B,
                Float::from_int(old_bc.b.to_int()),
                Float::from_int(target_bc.b.to_int()),
                cfg,
                delay_ms=delay,
              )
              let d = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_BORDER_A,
                Float::from_int(old_bc.a.to_int()),
                Float::from_int(target_bc.a.to_int()),
                cfg,
                delay_ms=delay,
              )
              if a || b || c || d {
                spawned = true
              } else {
                next_border_color = Some(target_bc)
              }
            } else {
              next_border_color = Some(target_bc)
            }
          }
          let mut next_effect = cur.effect
          if style.effect is Some(target_eff) {
            if (bits & ANIM_BIT_EFFECT) != 0U && cur.effect is Some(old_eff) {
              if self.spawn_effect_transition(
                  slot, gen, old_eff, target_eff, cfg, delay,
                ) {
                spawned = true
              } else {
                next_effect = Some(target_eff)
              }
            } else {
              next_effect = Some(target_eff)
            }
          }
          let mut next_shadow = cur.shadow
          if style.shadow is Some(target_sh) {
            if (bits & ANIM_BIT_SHADOW) != 0U {
              let old_sh = match cur.shadow {
                Some(existing) =>
                  if existing.color.a == b'\x00' && target_sh.color.a != b'\x00' {
                    {
                      ..existing,
                      offset_x: target_sh.offset_x,
                      offset_y: target_sh.offset_y,
                      color: { ..target_sh.color, a: b'\x00', },
                    }
                  } else {
                    existing
                  }
                None =>
                  {
                    offset_x: target_sh.offset_x,
                    offset_y: target_sh.offset_y,
                    blur: 0.0,
                    spread: 0.0,
                    color: { ..target_sh.color, a: b'\x00', },
                  }
              }
              let eff_target_color = if target_sh.color.a == b'\x00' &&
                old_sh.color.a != b'\x00' {
                { ..old_sh.color, a: b'\x00', }
              } else {
                target_sh.color
              }
              let s_blur = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_SHADOW_BLUR,
                old_sh.blur,
                target_sh.blur,
                cfg,
                delay_ms=delay,
              )
              let s_spread = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_SHADOW_SPREAD,
                old_sh.spread,
                target_sh.spread,
                cfg,
                delay_ms=delay,
              )
              let s_r = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_SHADOW_R,
                Float::from_int(old_sh.color.r.to_int()),
                Float::from_int(eff_target_color.r.to_int()),
                cfg,
                delay_ms=delay,
              )
              let s_g = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_SHADOW_G,
                Float::from_int(old_sh.color.g.to_int()),
                Float::from_int(eff_target_color.g.to_int()),
                cfg,
                delay_ms=delay,
              )
              let s_b = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_SHADOW_B,
                Float::from_int(old_sh.color.b.to_int()),
                Float::from_int(eff_target_color.b.to_int()),
                cfg,
                delay_ms=delay,
              )
              let s_a = self.animations.upsert_with_velocity(
                slot,
                gen,
                ANIM_PROP_SHADOW_A,
                Float::from_int(old_sh.color.a.to_int()),
                Float::from_int(eff_target_color.a.to_int()),
                cfg,
                delay_ms=delay,
              )
              if s_blur || s_spread || s_r || s_g || s_b || s_a {
                spawned = true
                next_shadow = Some({
                  ..old_sh,
                  offset_x: target_sh.offset_x,
                  offset_y: target_sh.offset_y,
                })
              } else {
                next_shadow = Some(target_sh)
              }
            } else {
              next_shadow = Some(target_sh)
            }
          }
          self.visual_style[slot] = {
            bg_color: next_bg,
            radius: next_radius,
            opacity: next_opacity,
            border_width: match style.border_width {
              Some(_) => style.border_width
              None => cur.border_width
            },
            border_color: next_border_color,
            shadow: next_shadow,
            bg_gradient: match style.bg_gradient {
              Some(_) => style.bg_gradient
              None => cur.bg_gradient
            },
            border_gradient: match style.border_gradient {
              Some(_) => style.border_gradient
              None => cur.border_gradient
            },
            inset_shadow: match style.inset_shadow {
              Some(_) => style.inset_shadow
              None => cur.inset_shadow
            },
            blend_mode: match style.blend_mode {
              Some(_) => style.blend_mode
              None => cur.blend_mode
            },
            clip_overflow: match style.clip_overflow {
              Some(_) => style.clip_overflow
              None => cur.clip_overflow
            },
            effect: next_effect,
            window_region: match style.window_region {
              Some(_) => style.window_region
              None => cur.window_region
            },
            window_control: match style.window_control {
              Some(_) => style.window_control
              None => cur.window_control
            },
            animate_layout: match style.animate_layout {
              Some(_) => style.animate_layout
              None => cur.animate_layout
            },
            shared_id: match style.shared_id {
              Some(_) => style.shared_id
              None => cur.shared_id
            },
            transition_delay_ms: match style.transition_delay_ms {
              Some(_) => style.transition_delay_ms
              None => cur.transition_delay_ms
            },
            cursor: match style.cursor {
              Some(_) => style.cursor
              None => cur.cursor
            },
            text_overflow: match style.text_overflow {
              Some(_) => style.text_overflow
              None => cur.text_overflow
            },
            pointer_events_none: match style.pointer_events_none {
              Some(_) => style.pointer_events_none
              None => cur.pointer_events_none
            },
            shimmer: match style.shimmer {
              Some(_) => style.shimmer
              None => cur.shimmer
            },
          }
          let anim_flag = if spawned { DIRTY_ANIMATION } else { DIRTY_NONE }
          // Paint-only mutation never sets DIRTY_LAYOUT (unless text_overflow changed).
          self.mark_dirty(slot, DIRTY_PAINT | anim_flag | extra_dirty)
        }
      }
    SetTransform(id~, transform~) =>
      if self.slot_of(id) is Some(slot) {
        let cfg = self.transition_cfg[slot]
        let bits = self.transition_bits[slot]
        if cfg == @ui_protocol.Transition::Instant || bits == 0U {
          self.transform[slot] = transform
          self.mark_dirty(slot, DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT)
        } else {
          let cur = self.transform[slot]
          let gen = self.generations[slot]
          let mut spawned = false
          let next_tx = if (bits & ANIM_BIT_TX) != 0U &&
            self.animations.upsert(
              slot,
              gen,
              ANIM_PROP_TX,
              cur.tx,
              transform.tx,
              cfg,
            ) {
            spawned = true
            cur.tx
          } else {
            transform.tx
          }
          let next_ty = if (bits & ANIM_BIT_TY) != 0U &&
            self.animations.upsert(
              slot,
              gen,
              ANIM_PROP_TY,
              cur.ty,
              transform.ty,
              cfg,
            ) {
            spawned = true
            cur.ty
          } else {
            transform.ty
          }
          let next_sx = if (bits & ANIM_BIT_SX) != 0U &&
            self.animations.upsert(
              slot,
              gen,
              ANIM_PROP_SX,
              cur.sx,
              transform.sx,
              cfg,
            ) {
            spawned = true
            cur.sx
          } else {
            transform.sx
          }
          let next_sy = if (bits & ANIM_BIT_SY) != 0U &&
            self.animations.upsert(
              slot,
              gen,
              ANIM_PROP_SY,
              cur.sy,
              transform.sy,
              cfg,
            ) {
            spawned = true
            cur.sy
          } else {
            transform.sy
          }
          let next_rot = if (bits & ANIM_BIT_ROTATION) != 0U &&
            self.animations.upsert(
              slot,
              gen,
              ANIM_PROP_ROTATION,
              cur.rotation,
              transform.rotation,
              cfg,
            ) {
            spawned = true
            cur.rotation
          } else {
            transform.rotation
          }
          self.transform[slot] = {
            tx: next_tx,
            ty: next_ty,
            sx: next_sx,
            sy: next_sy,
            rotation: next_rot,
          }
          let anim_flag = if spawned { DIRTY_ANIMATION } else { DIRTY_NONE }
          self.mark_dirty(
            slot,
            DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT | anim_flag,
          )
        }
      }
    SetTransition(id~, prop_bits~, transition~) =>
      if self.slot_of(id) is Some(slot) {
        self.transition_bits[slot] = prop_bits
        self.transition_cfg[slot] = transition
        if transition == @ui_protocol.Transition::Instant {
          self.animations.reap_node(slot)
        } else {
          self.mark_dirty(slot, DIRTY_ANIMATION)
        }
      }
    SetTransformWithVelocity(id~, transform~, vx~, vy~, delay_ms~) =>
      if self.slot_of(id) is Some(slot) {
        let cfg = match self.transition_cfg[slot] {
          @ui_protocol.Transition::Instant =>
            @ui_protocol.Transition::spring_duration(
              duration_s=0.35,
              bounce=0.16,
            )
          other => other
        }
        let bits = if self.transition_bits[slot] == 0U {
          ANIM_BIT_ALL
        } else {
          self.transition_bits[slot]
        }
        let cur = self.transform[slot]
        let gen = self.generations[slot]
        let eff_delay = if delay_ms > (0.0 : Float) {
          delay_ms
        } else {
          self.transition_delay_ms[slot]
        }
        let mut spawned = false
        let next_tx = if (bits & ANIM_BIT_TX) != 0U &&
          self.animations.upsert_with_velocity(
            slot,
            gen,
            ANIM_PROP_TX,
            cur.tx,
            transform.tx,
            cfg,
            initial_velocity=vx,
            delay_ms=eff_delay,
          ) {
          spawned = true
          cur.tx
        } else {
          transform.tx
        }
        let next_ty = if (bits & ANIM_BIT_TY) != 0U &&
          self.animations.upsert_with_velocity(
            slot,
            gen,
            ANIM_PROP_TY,
            cur.ty,
            transform.ty,
            cfg,
            initial_velocity=vy,
            delay_ms=eff_delay,
          ) {
          spawned = true
          cur.ty
        } else {
          transform.ty
        }
        let next_sx = if (bits & ANIM_BIT_SX) != 0U &&
          self.animations.upsert_with_velocity(
            slot,
            gen,
            ANIM_PROP_SX,
            cur.sx,
            transform.sx,
            cfg,
            delay_ms=eff_delay,
          ) {
          spawned = true
          cur.sx
        } else {
          transform.sx
        }
        let next_sy = if (bits & ANIM_BIT_SY) != 0U &&
          self.animations.upsert_with_velocity(
            slot,
            gen,
            ANIM_PROP_SY,
            cur.sy,
            transform.sy,
            cfg,
            delay_ms=eff_delay,
          ) {
          spawned = true
          cur.sy
        } else {
          transform.sy
        }
        let next_rot = if (bits & ANIM_BIT_ROTATION) != 0U &&
          self.animations.upsert_with_velocity(
            slot,
            gen,
            ANIM_PROP_ROTATION,
            cur.rotation,
            transform.rotation,
            cfg,
            delay_ms=eff_delay,
          ) {
          spawned = true
          cur.rotation
        } else {
          transform.rotation
        }
        self.transform[slot] = {
          tx: next_tx,
          ty: next_ty,
          sx: next_sx,
          sy: next_sy,
          rotation: next_rot,
        }
        let anim_flag = if spawned { DIRTY_ANIMATION } else { DIRTY_NONE }
        self.mark_dirty(
          slot,
          DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT | anim_flag,
        )
      }
    SetText(id~, content~) =>
      if self.slot_of(id) is Some(slot) {
        if self.text_content[slot] != content {
          self.text_content[slot] = content
          if self.is_slot_focus_active(slot) {
            self.caret_blink_elapsed_ms = 0.0
          }
          self.mark_dirty(slot, DIRTY_TEXT | DIRTY_LAYOUT | DIRTY_PAINT)
        }
      }
    SetTextStyle(id~, style~) =>
      if self.slot_of(id) is Some(slot) {
        let cur = self.text_style[slot]
        let layout_changed = cur.font_size != style.font_size ||
          cur.weight != style.weight ||
          cur.align != style.align ||
          cur.monospace != style.monospace
        let cfg = self.transition_cfg[slot]
        let bits = self.transition_bits[slot]
        if cur.color != style.color &&
          cfg != @ui_protocol.Transition::Instant &&
          (bits & ANIM_BIT_TEXT_COLOR) != 0U {
          if layout_changed {
            self.text_style[slot] = { ..style, color: cur.color, }
          }
          let gen = self.generations[slot]
          let a = self.animations.upsert(
            slot,
            gen,
            ANIM_PROP_TEXT_R,
            Float::from_int(cur.color.r.to_int()),
            Float::from_int(style.color.r.to_int()),
            cfg,
          )
          let b = self.animations.upsert(
            slot,
            gen,
            ANIM_PROP_TEXT_G,
            Float::from_int(cur.color.g.to_int()),
            Float::from_int(style.color.g.to_int()),
            cfg,
          )
          let c = self.animations.upsert(
            slot,
            gen,
            ANIM_PROP_TEXT_B,
            Float::from_int(cur.color.b.to_int()),
            Float::from_int(style.color.b.to_int()),
            cfg,
          )
          let d = self.animations.upsert(
            slot,
            gen,
            ANIM_PROP_TEXT_A,
            Float::from_int(cur.color.a.to_int()),
            Float::from_int(style.color.a.to_int()),
            cfg,
          )
          let base_dirty = if layout_changed {
            DIRTY_TEXT | DIRTY_LAYOUT | DIRTY_PAINT
          } else {
            DIRTY_PAINT
          }
          if a || b || c || d {
            self.mark_dirty(slot, base_dirty | DIRTY_ANIMATION)
          } else {
            self.text_style[slot] = style
            self.mark_dirty(slot, base_dirty)
          }
        } else {
          self.text_style[slot] = style
          if layout_changed {
            self.mark_dirty(slot, DIRTY_TEXT | DIRTY_LAYOUT | DIRTY_PAINT)
          } else {
            self.mark_dirty(slot, DIRTY_PAINT)
          }
        }
      }
    SetImage(id~, image_id~, width~, height~, rgba~) =>
      if self.slot_of(id) is Some(slot) {
        let (next_rev, dims_changed) = match self.image_data.get(slot) {
          Some(prev) => {
            let rev = if prev.image_id == image_id && prev.rgba != rgba {
              prev.revision + 1U
            } else {
              0U
            }
            (rev, prev.width != width || prev.height != height)
          }
          None => (0U, true)
        }
        self.image_data[slot] = {
          image_id,
          revision: next_rev,
          width,
          height,
          rgba,
        }
        if dims_changed {
          self.mark_dirty(slot, DIRTY_LAYOUT | DIRTY_PAINT)
        } else {
          self.mark_dirty(slot, DIRTY_PAINT)
        }
      }
    SetTextSelection(id~, caret~, sel_start~, sel_end~) =>
      self.set_text_selection(id, caret, sel_start, sel_end)
    SetSemantics(id~, props~) => self.set_semantics(id, props)
    SetEffectParams(id~, effect_id~, slot_offset~, values~) =>
      if self.slot_of(id) is Some(slot) {
        let buf = match self.effect_params.get(slot) {
          Some(existing) => existing
          None => {
            let fresh = Array::make(
              @ui_protocol.EFFECT_PARAM_SLOTS,
              (0.0 : Float),
            )
            self.effect_params[slot] = fresh
            fresh
          }
        }
        let base = slot_offset.to_int()
        for i in 0..<values.length() {
          let dst = base + i
          if dst >= 0 && dst < @ui_protocol.EFFECT_PARAM_SLOTS {
            buf[dst] = values[i]
          }
        }
        notify_effect_params_updated(id, effect_id, slot_offset, values)
        self.mark_dirty(slot, DIRTY_PAINT)
      }
    SetStreamingSurface(id~, surface_id~, width~, height~, filter~) =>
      if self.slot_of(id) is Some(slot) {
        let dims_changed = match self.streaming_surfaces.get(slot) {
          Some(prev) => prev.width != width || prev.height != height
          None => true
        }
        self.streaming_surfaces[slot] = { surface_id, width, height, filter, }
        if dims_changed {
          self.mark_dirty(slot, DIRTY_LAYOUT | DIRTY_PAINT)
        } else {
          self.mark_dirty(slot, DIRTY_PAINT)
        }
      }
    SetExternalTexture(id~, handle~, generation~, width~, height~, opacity~) =>
      if self.slot_of(id) is Some(slot) {
        let dims_changed = match self.external_textures.get(slot) {
          Some(prev) => prev.width != width || prev.height != height
          None => true
        }
        self.external_textures[slot] = {
          handle,
          generation,
          width,
          height,
          opacity,
        }
        if dims_changed {
          self.mark_dirty(slot, DIRTY_LAYOUT | DIRTY_PAINT)
        } else {
          self.mark_dirty(slot, DIRTY_PAINT)
        }
      }
    BindEvent(id~, kind~, handler_id~) =>
      if self.slot_of(id) is Some(slot) {
        if handler_id.value == 0U {
          let kb = kind.to_byte()
          if kind == @ui_protocol.EventKind::PointerMove &&
            self.event_handlers[slot].contains(kb) {
            self.pointer_move_handlers = self.pointer_move_handlers - 1
          }
          self.event_handlers[slot].remove(kb)
          if kind == @ui_protocol.EventKind::FocusChange {
            self.focus_listeners.remove(slot)
          }
          if kind == @ui_protocol.EventKind::LayoutChanged {
            self.layout_observer_slots.remove(slot)
            self.last_reported_layout.remove(slot)
          }
        } else {
          let kb = kind.to_byte()
          if kind == @ui_protocol.EventKind::PointerMove &&
            !self.event_handlers[slot].contains(kb) {
            self.pointer_move_handlers = self.pointer_move_handlers + 1
          }
          self.event_handlers[slot][kb] = handler_id.value
          if kind == @ui_protocol.EventKind::FocusChange {
            match self.focus_listeners.get(slot) {
              Some(list) => {
                let mut exists = false
                for h in list {
                  if h == handler_id.value {
                    exists = true
                    break
                  }
                }
                if !exists {
                  list.push(handler_id.value)
                }
              }
              None => self.focus_listeners[slot] = [handler_id.value]
            }
          }
          if kind == @ui_protocol.EventKind::LayoutChanged {
            self.layout_observer_slots[slot] = handler_id.value
            self.mark_dirty(slot, DIRTY_LAYOUT)
          }
        }
        self.mark_dirty(slot, DIRTY_HIT_TEST)
      }
    MarkComponentBoundary(id~, component_id~, instance_path~) =>
      if self.slot_of(id) is Some(slot) {
        self.component_id[slot] = component_id
        self.instance_path[slot] = instance_path
      }
    SetTestId(id~, test_id~) =>
      if self.slot_of(id) is Some(slot) {
        let prev_tid = self.test_id[slot]
        if prev_tid.length() > 0 &&
          self.test_id_to_slot.get(prev_tid) == Some(slot) {
          self.test_id_to_slot.remove(prev_tid)
        }
        self.test_id[slot] = test_id
        if test_id.length() > 0 {
          self.test_id_to_slot[test_id] = slot
        }
      }
    BeginTx(..) | CommitTx(..) => ()
  }
}

///|
/// Pruned dirty-subtree flush pass: skips clean subtrees in O(1) and clears processed bits.
pub fn NodeArena::flush_dirty_tree(
  self : NodeArena,
  mask~ : UInt32 = DIRTY_ALL,
) -> FrameStats {
  let stats = FrameStats::empty()
  if self.root_slot != -1 {
    self.visit_dirty_slot(self.root_slot, mask, stats)
  }
  stats
}

///|
fn NodeArena::visit_dirty_slot(
  self : NodeArena,
  slot : Int32,
  mask : UInt32,
  stats : FrameStats,
) -> Unit {
  if slot < 0 || !self.alive[slot] {
    return
  }
  let combined = self.dirty_self[slot] | self.dirty_subtree[slot]
  if (combined & mask) == DIRTY_NONE {
    stats.skipped_subtrees = stats.skipped_subtrees + 1
    return
  }
  stats.visited_nodes = stats.visited_nodes + 1
  let self_bits = self.dirty_self[slot] & mask
  if (self_bits & (DIRTY_LAYOUT | DIRTY_TEXT)) != DIRTY_NONE {
    stats.layout_nodes = stats.layout_nodes + 1
  }
  if (self_bits & (DIRTY_PAINT | DIRTY_TRANSFORM | DIRTY_TEXT)) != DIRTY_NONE {
    stats.paint_nodes = stats.paint_nodes + 1
  }
  if (self.dirty_subtree[slot] & mask) != DIRTY_NONE {
    let mut child = self.first_child[slot]
    while child != -1 {
      self.visit_dirty_slot(child, mask, stats)
      child = self.next_sibling[child]
    }
  }
  self.dirty_self[slot] = self.dirty_self[slot] & mask.lnot()
  self.dirty_subtree[slot] = self.dirty_subtree[slot] & mask.lnot()
}

///|
fn kind_label(kind : @ui_protocol.NodeKind) -> String {
  match kind {
    Box => "Box"
    Text => "Text"
    Image => "Image"
    Scroll => "Scroll"
    Custom => "Custom"
    Group => "Group"
  }
}

///|
/// Format the retained node tree into a deterministic indented snapshot string.
pub fn NodeArena::dump_tree(self : NodeArena) -> String {
  if self.root_slot == -1 {
    return "<empty>"
  }
  let buf = StringBuilder(capacity=256)
  self.dump_slot(self.root_slot, 0, buf)
  buf.to_string()
}

///|
fn NodeArena::dump_slot(
  self : NodeArena,
  slot : Int32,
  depth : Int32,
  buf : StringBuilder,
) -> Unit {
  if slot < 0 || !self.alive[slot] {
    return
  }
  for _ in 0..<depth {
    buf.write_string("  ")
  }
  buf.write_string(kind_label(self.node_kind[slot]))
  buf.write_string("#")
  buf.write_string(self.slot_to_id[slot].to_string())
  if self.test_id[slot].length() > 0 {
    buf.write_string(" @")
    buf.write_string(self.test_id[slot])
  }
  if self.component_id[slot].length() > 0 {
    buf.write_string(" [")
    buf.write_string(self.component_id[slot])
    buf.write_string("]")
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Text {
    buf.write_string(" \"")
    buf.write_string(self.text_content[slot])
    buf.write_string("\"")
  }
  buf.write_string("\n")
  let mut child = self.first_child[slot]
  while child != -1 {
    self.dump_slot(child, depth + 1, buf)
    child = self.next_sibling[child]
  }
}
