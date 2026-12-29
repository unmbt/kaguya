///|
/// Mounted declarative UI node handle wrapping a protocol `NodeId`.
#derive(Eq, Debug)
pub struct Node {
  id : @ui_protocol.NodeId
}

///|
/// Access the underlying protocol node identifier.
pub fn Node::id(self : Node) -> @ui_protocol.NodeId {
  self.id
}

///|
/// Wrap an already-allocated protocol `NodeId` into a declarative `Node` handle
/// (used by optional extension packages such as `ui_svg` and `ui_lottie`).
pub fn node_from_id(id : @ui_protocol.NodeId) -> Node {
  { id, }
}

///|
/// Attach explicit accessibility semantics (`role`, `label`, `value`, `description`, `state_bits`)
/// to any declarative `Node` and return it for fluent composition.
pub fn with_semantics(
  node : Node,
  role~ : @ui_protocol.A11yRole? = None,
  label~ : String? = None,
  value~ : String? = None,
  description~ : String? = None,
  state_bits~ : UInt32? = None,
) -> Node {
  @ui_protocol.emit_set_semantics(node.id, {
    role,
    label,
    value,
    description,
    state_bits,
  })
  node
}

///|
/// Tracked live component mount anchor enabling O(delta) partial subtree hot-swapping.
priv struct ComponentMount {
  component_id : String
  instance_path : String
  parent_mount : ComponentMount?
  captured_ctx : @ui_reactive.ContextSnapshot
  render_thunk : () -> Node
  mut parent_id : @ui_protocol.NodeId
  mut root_id : @ui_protocol.NodeId
  mut scope : @ui_reactive.ReactiveScope
  mut disposed : Bool
}

///|
#derive(Eq)
priv enum HmrChangeKind {
  BodyChanged
  SignatureChanged
}

///|
priv struct HmrComponentRecord {
  mut body_hash : UInt64
  mut sig_hash : UInt64
}

///|
priv struct DslRuntime {
  mounts : Array[ComponentMount]
  mount_stack : Array[ComponentMount]
  root_to_mount : Map[UInt32, ComponentMount]
  child_counters : Array[Map[String, Int32]]
  hmr_registry : Map[String, HmrComponentRecord]
  pending_hmr_changes : Map[String, HmrChangeKind]
  mut next_tx_id : UInt32
  mut swapping_component_id : String?
}

///|
let dsl_runtime : DslRuntime = dsl_shared_runtime({
  mounts: [],
  mount_stack: [],
  root_to_mount: {},
  child_counters: [{}],
  hmr_registry: {},
  pending_hmr_changes: {},
  next_tx_id: 1U,
  swapping_component_id: None,
})

///|
/// Reset DSL mount tracking state (used when starting a fresh mount session).
pub fn reset_dsl_mounts() -> Unit {
  dsl_runtime.mounts.clear()
  dsl_runtime.mount_stack.clear()
  dsl_runtime.root_to_mount.clear()
  dsl_runtime.child_counters.clear()
  dsl_runtime.child_counters.push({})
  dsl_runtime.hmr_registry.clear()
  dsl_runtime.pending_hmr_changes.clear()
  dsl_runtime.next_tx_id = 1U
  dsl_runtime.swapping_component_id = None
  clear_shared_hmr_slots()
}

///|
fn next_component_ordinal(id : String) -> Int32 {
  if dsl_runtime.child_counters.length() == 0 {
    dsl_runtime.child_counters.push({})
  }
  let top = dsl_runtime.child_counters[dsl_runtime.child_counters.length() - 1]
  let cur = match top.get(id) {
    Some(n) => n
    None => 0
  }
  top[id] = cur + 1
  cur
}

///|
/// Default theme color tokens shared across declarative primitives and widgets.
pub fn theme_text_primary() -> @ui_protocol.Color {
  use_theme_peek().text_primary
}

///|
/// Muted secondary text color token.
pub fn theme_text_muted() -> @ui_protocol.Color {
  use_theme_peek().text_muted
}

///|
/// Primary brand accent color token.
pub fn theme_accent_primary() -> @ui_protocol.Color {
  use_theme_peek().accent_primary
}

///|
/// Secondary surface background color token.
pub fn theme_surface_secondary() -> @ui_protocol.Color {
  use_theme_peek().bg_surface_secondary
}

///|
/// Default border color token for inputs and cards.
pub fn theme_border() -> @ui_protocol.Color {
  use_theme_peek().border
}

///|
/// Danger / destructive action color token.
pub fn theme_danger() -> @ui_protocol.Color {
  use_theme_peek().danger
}

///|
/// Explicit component boundary wrapper marking a node for scoped HMR state and subtree hot-swap.
pub fn component(
  id : String,
  render : () -> Node,
  instance_path~ : String = "",
) -> Node {
  hmr_boundary(id, 0UL, 0UL, render, instance_path~)
}

///|
/// Dev HMR component boundary capturing `(body_hash, sig_hash)` and a zero-arg re-render thunk
/// (which calls a typed indirection slot so parameterized components preserve props across hot reload).
pub fn hmr_boundary(
  id : String,
  body_hash : UInt64,
  sig_hash : UInt64,
  render : () -> Node,
  instance_path~ : String = "",
) -> Node {
  if dsl_runtime.swapping_component_id == Some(id) {
    dsl_runtime.swapping_component_id = None
    return render()
  }
  let path = if instance_path.length() > 0 {
    instance_path
  } else {
    let parent_path = @ui_reactive.current_instance_path()
    let ord = next_component_ordinal(id)
    "\{parent_path}/\{id}#\{ord}"
  }
  let parent_mount = if dsl_runtime.mount_stack.length() > 0 {
    Some(dsl_runtime.mount_stack[dsl_runtime.mount_stack.length() - 1])
  } else {
    None
  }
  let _ = (body_hash, sig_hash)
  let captured_ctx = @ui_reactive.capture_context_snapshot()
  let placeholder_mount : ComponentMount = {
    component_id: id,
    instance_path: path,
    parent_mount,
    captured_ctx,
    render_thunk: render,
    parent_id: @ui_protocol.NodeId::invalid(),
    root_id: @ui_protocol.NodeId::invalid(),
    scope: @ui_reactive.ReactiveScope::new(),
    disposed: false,
  }
  dsl_runtime.mount_stack.push(placeholder_mount)
  dsl_runtime.child_counters.push({})
  let (node, scope) = @ui_reactive.with_instance_path(path, fn() {
    @ui_reactive.with_scope(render)
  })
  let _ = dsl_runtime.child_counters.pop()
  let _ = dsl_runtime.mount_stack.pop()
  placeholder_mount.root_id = node.id
  placeholder_mount.scope = scope
  @ui_protocol.emit_component_boundary(node.id, id, path)
  dsl_runtime.mounts.push(placeholder_mount)
  dsl_runtime.root_to_mount[node.id.value] = placeholder_mount
  @ui_reactive.on_cleanup(fn() {
    placeholder_mount.disposed = true
    dsl_runtime.root_to_mount.remove(placeholder_mount.root_id.value)
    placeholder_mount.scope.dispose()
  })
  node
}

///|
/// Register a Dev HMR component's `(body_hash, sig_hash)` and slot updater.
/// - Same hashes: no-op.
/// - Body changed, signature unchanged: updates typed indirection slot and schedules in-place swap.
/// - Signature changed: updates slot and schedules parent-boundary bubble swap.
pub fn register_hmr_component(
  id : String,
  body_hash : UInt64,
  sig_hash : UInt64,
  update_slot : () -> Unit,
) -> Unit {
  match dsl_runtime.hmr_registry.get(id) {
    None => {
      dsl_runtime.hmr_registry[id] = { body_hash, sig_hash, }
      update_slot()
    }
    Some(existing) =>
      if existing.sig_hash != sig_hash {
        existing.body_hash = body_hash
        existing.sig_hash = sig_hash
        update_slot()
        dsl_runtime.pending_hmr_changes[id] = HmrChangeKind::SignatureChanged
      } else if existing.body_hash != body_hash {
        existing.body_hash = body_hash
        update_slot()
        if dsl_runtime.pending_hmr_changes.get(id) !=
          Some(HmrChangeKind::SignatureChanged) {
          dsl_runtime.pending_hmr_changes[id] = HmrChangeKind::BodyChanged
        }
      }
  }
}

///|
fn swap_mount_in_place(m : ComponentMount, render_fn : () -> Node) -> Unit {
  let old_root = m.root_id
  dsl_runtime.root_to_mount.remove(old_root.value)
  m.scope.dispose()
  dsl_runtime.mount_stack.push(m)
  dsl_runtime.child_counters.push({})
  dsl_runtime.swapping_component_id = Some(m.component_id)
  let (new_node, new_scope) = @ui_reactive.with_instance_path(m.instance_path, fn() {
    @ui_reactive.with_scope(fn() {
      @ui_reactive.with_context_snapshot(m.captured_ctx, render_fn)
    })
  })
  dsl_runtime.swapping_component_id = None
  let _ = dsl_runtime.child_counters.pop()
  let _ = dsl_runtime.mount_stack.pop()
  @ui_protocol.emit_component_boundary(
    new_node.id,
    m.component_id,
    m.instance_path,
  )
  @ui_protocol.emit_replace_subtree(m.parent_id, old_root, new_node.id)
  m.root_id = new_node.id
  m.scope = new_scope
  dsl_runtime.root_to_mount[new_node.id.value] = m
}

///|
fn is_ancestor_of(ancestor : ComponentMount, node : ComponentMount) -> Bool {
  let mut cursor = node.parent_mount
  while cursor is Some(p) {
    if p.instance_path == ancestor.instance_path {
      return true
    }
    cursor = p.parent_mount
  }
  false
}

///|
/// Apply all pending registered HMR component changes in a single atomic transaction:
/// - Body-only changes re-execute the mount's captured zero-arg thunk (preserving typed props).
/// - Signature changes bubble up to the nearest live parent component boundary.
/// Returns the number of swapped component instances.
pub fn hmr_apply_updates() -> Int32 {
  if dsl_runtime.pending_hmr_changes.length() == 0 {
    return 0
  }
  let raw_targets : Array[ComponentMount] = []
  for m in dsl_runtime.mounts {
    if m.disposed {
      continue
    }
    match dsl_runtime.pending_hmr_changes.get(m.component_id) {
      Some(HmrChangeKind::BodyChanged) => raw_targets.push(m)
      Some(HmrChangeKind::SignatureChanged) =>
        match m.parent_mount {
          Some(parent) =>
            if !parent.disposed {
              raw_targets.push(parent)
            } else {
              raw_targets.push(m)
            }
          None => raw_targets.push(m)
        }
      None => ()
    }
  }
  dsl_runtime.pending_hmr_changes.clear()
  if raw_targets.length() == 0 {
    return 0
  }
  // Deduplicate by instance_path and drop descendants whose ancestor is already scheduled.
  let dedup : Array[ComponentMount] = []
  let seen : Map[String, Bool] = Map([])
  for cand in raw_targets {
    if seen.contains(cand.instance_path) {
      continue
    }
    let mut covered = false
    for other in raw_targets {
      if is_ancestor_of(other, cand) {
        covered = true
        break
      }
    }
    if !covered {
      seen[cand.instance_path] = true
      dedup.push(cand)
    }
  }
  let tx_id = dsl_runtime.next_tx_id
  dsl_runtime.next_tx_id = tx_id + 1U
  @ui_protocol.emit_begin_tx(tx_id)
  let mut swapped = 0
  for m in dedup {
    if m.disposed {
      continue
    }
    swap_mount_in_place(m, m.render_thunk)
    swapped = swapped + 1
  }
  @ui_protocol.emit_commit_tx(tx_id)
  swapped
}

///|
/// Hot-swap every live mounted instance of `component_id` in place using `new_render`.
/// Sibling components and parent nodes keep their existing `NodeId`s untouched.
/// Returns the number of swapped component instances.
pub fn hot_swap_component(
  component_id : String,
  new_render : () -> Node,
) -> Int32 {
  let targets : Array[ComponentMount] = []
  for m in dsl_runtime.mounts {
    if !m.disposed && m.component_id == component_id {
      targets.push(m)
    }
  }
  if targets.length() == 0 {
    return 0
  }
  let tx_id = dsl_runtime.next_tx_id
  dsl_runtime.next_tx_id = tx_id + 1U
  @ui_protocol.emit_begin_tx(tx_id)
  let mut swapped = 0
  for m in targets {
    if m.disposed {
      continue
    }
    swap_mount_in_place(m, new_render)
    swapped = swapped + 1
  }
  @ui_protocol.emit_commit_tx(tx_id)
  swapped
}

///|
fn attach_child_to_parent(
  parent_id : @ui_protocol.NodeId,
  child_id : @ui_protocol.NodeId,
  index~ : Int32 = -1,
) -> Unit {
  if dsl_runtime.root_to_mount.get(child_id.value) is Some(mount) {
    mount.parent_id = parent_id
  }
  @ui_protocol.emit_insert_child(parent_id, child_id, index~)
}

///|
fn build_container(
  direction : @ui_protocol.Direction,
  gap : Float,
  padding : @ui_protocol.Edge,
  align : @ui_protocol.Align,
  justify : @ui_protocol.Justify,
  width : @ui_protocol.Size,
  height : @ui_protocol.Size,
  flex_grow : Float?,
  flex_shrink : Float?,
  flex_wrap : @ui_protocol.FlexWrap?,
  cross_gap : Float?,
  margin : @ui_protocol.Edge?,
  align_self : @ui_protocol.Align?,
  min_width : @ui_protocol.Size?,
  max_width : @ui_protocol.Size?,
  min_height : @ui_protocol.Size?,
  max_height : @ui_protocol.Size?,
  grid_column_span : UInt16?,
  grid_row_span : UInt16?,
  position : @ui_protocol.PositionMode?,
  top : Float?,
  right : Float?,
  bottom : Float?,
  left : Float?,
  z_index : Int32?,
  bg : @ui_protocol.Color?,
  radius : Float,
  opacity : Float?,
  border_width : Float?,
  border_color : @ui_protocol.Color?,
  shadow : @ui_protocol.BoxShadow?,
  animate : @ui_protocol.Transition,
  test_id : String?,
  children : Array[Node],
) -> Node {
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Box)
  @ui_protocol.emit_set_layout(id, {
    ..@ui_protocol.LayoutStyle::empty(),
    direction: Some(direction),
    gap: Some(gap),
    padding: Some(padding),
    align: Some(align),
    justify: Some(justify),
    width: Some(width),
    height: Some(height),
    flex_grow,
    flex_shrink,
    flex_wrap,
    cross_gap,
    margin,
    align_self,
    min_width,
    max_width,
    min_height,
    max_height,
    grid_column_span,
    grid_row_span,
    position,
    top,
    right,
    bottom,
    left,
    z_index,
  })
  if bg is Some(_) ||
    radius > 0.0 ||
    opacity is Some(_) ||
    border_width is Some(_) ||
    border_color is Some(_) ||
    shadow is Some(_) {
    @ui_protocol.emit_set_visual(id, {
      bg_color: bg,
      radius: if radius > 0.0 {
        Some(radius)
      } else {
        None
      },
      opacity,
      border_width,
      border_color,
      shadow,
    })
  }
  if animate != @ui_protocol.Transition::Instant {
    @ui_protocol.emit_set_transition(id, 0xFFFFU, animate)
  }
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(id, tid)
  }
  for child in children {
    attach_child_to_parent(id, child.id)
  }
  { id, }
}

///|
/// Vertical flex container primitive.
pub fn column(
  gap~ : Float = 0.0,
  padding~ : @ui_protocol.Edge = @ui_protocol.Edge::all(0.0),
  align~ : @ui_protocol.Align = @ui_protocol.Align::Start,
  justify~ : @ui_protocol.Justify = @ui_protocol.Justify::Start,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  flex_grow~ : Float? = None,
  flex_shrink~ : Float? = None,
  flex_wrap~ : @ui_protocol.FlexWrap? = None,
  cross_gap~ : Float? = None,
  margin~ : @ui_protocol.Edge? = None,
  align_self~ : @ui_protocol.Align? = None,
  min_width~ : @ui_protocol.Size? = None,
  max_width~ : @ui_protocol.Size? = None,
  min_height~ : @ui_protocol.Size? = None,
  max_height~ : @ui_protocol.Size? = None,
  grid_column_span~ : UInt16? = None,
  grid_row_span~ : UInt16? = None,
  position~ : @ui_protocol.PositionMode? = None,
  top~ : Float? = None,
  right~ : Float? = None,
  bottom~ : Float? = None,
  left~ : Float? = None,
  z_index~ : Int32? = None,
  bg~ : @ui_protocol.Color? = None,
  radius~ : Float = 0.0,
  opacity~ : Float? = None,
  border_width~ : Float? = None,
  border_color~ : @ui_protocol.Color? = None,
  shadow~ : @ui_protocol.BoxShadow? = None,
  animate~ : @ui_protocol.Transition = @ui_protocol.Transition::Instant,
  test_id~ : String? = None,
  children~ : Array[Node] = [],
) -> Node {
  build_container(
    @ui_protocol.Direction::Column,
    gap,
    padding,
    align,
    justify,
    width,
    height,
    flex_grow,
    flex_shrink,
    flex_wrap,
    cross_gap,
    margin,
    align_self,
    min_width,
    max_width,
    min_height,
    max_height,
    grid_column_span,
    grid_row_span,
    position,
    top,
    right,
    bottom,
    left,
    z_index,
    bg,
    radius,
    opacity,
    border_width,
    border_color,
    shadow,
    animate,
    test_id,
    children,
  )
}

///|
/// Horizontal flex container primitive.
pub fn row(
  gap~ : Float = 0.0,
  padding~ : @ui_protocol.Edge = @ui_protocol.Edge::all(0.0),
  align~ : @ui_protocol.Align = @ui_protocol.Align::Start,
  justify~ : @ui_protocol.Justify = @ui_protocol.Justify::Start,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  flex_grow~ : Float? = None,
  flex_shrink~ : Float? = None,
  flex_wrap~ : @ui_protocol.FlexWrap? = None,
  cross_gap~ : Float? = None,
  margin~ : @ui_protocol.Edge? = None,
  align_self~ : @ui_protocol.Align? = None,
  min_width~ : @ui_protocol.Size? = None,
  max_width~ : @ui_protocol.Size? = None,
  min_height~ : @ui_protocol.Size? = None,
  max_height~ : @ui_protocol.Size? = None,
  grid_column_span~ : UInt16? = None,
  grid_row_span~ : UInt16? = None,
  position~ : @ui_protocol.PositionMode? = None,
  top~ : Float? = None,
  right~ : Float? = None,
  bottom~ : Float? = None,
  left~ : Float? = None,
  z_index~ : Int32? = None,
  bg~ : @ui_protocol.Color? = None,
  radius~ : Float = 0.0,
  opacity~ : Float? = None,
  border_width~ : Float? = None,
  border_color~ : @ui_protocol.Color? = None,
  shadow~ : @ui_protocol.BoxShadow? = None,
  animate~ : @ui_protocol.Transition = @ui_protocol.Transition::Instant,
  test_id~ : String? = None,
  children~ : Array[Node] = [],
) -> Node {
  build_container(
    @ui_protocol.Direction::Row,
    gap,
    padding,
    align,
    justify,
    width,
    height,
    flex_grow,
    flex_shrink,
    flex_wrap,
    cross_gap,
    margin,
    align_self,
    min_width,
    max_width,
    min_height,
    max_height,
    grid_column_span,
    grid_row_span,
    position,
    top,
    right,
    bottom,
    left,
    z_index,
    bg,
    radius,
    opacity,
    border_width,
    border_color,
    shadow,
    animate,
    test_id,
    children,
  )
}

///|
/// Out-of-flow overlay container (`PositionMode::Absolute` relative to parent or `Fixed` relative to viewport)
/// with explicit `z_index` stacking for modals, popovers, dropdown menus, tooltips, and toasts.
pub fn overlay(
  position~ : @ui_protocol.PositionMode = @ui_protocol.PositionMode::Absolute,
  top~ : Float? = None,
  right~ : Float? = None,
  bottom~ : Float? = None,
  left~ : Float? = None,
  z_index~ : Int32 = 100,
  gap~ : Float = 0.0,
  padding~ : @ui_protocol.Edge = @ui_protocol.Edge::all(0.0),
  align~ : @ui_protocol.Align = @ui_protocol.Align::Start,
  justify~ : @ui_protocol.Justify = @ui_protocol.Justify::Start,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  bg~ : @ui_protocol.Color? = None,
  radius~ : Float = 0.0,
  opacity~ : Float? = None,
  border_width~ : Float? = None,
  border_color~ : @ui_protocol.Color? = None,
  shadow~ : @ui_protocol.BoxShadow? = None,
  animate~ : @ui_protocol.Transition = @ui_protocol.Transition::Instant,
  test_id~ : String? = None,
  children~ : Array[Node] = [],
) -> Node {
  column(
    gap~,
    padding~,
    align~,
    justify~,
    width~,
    height~,
    position=Some(position),
    top~,
    right~,
    bottom~,
    left~,
    z_index=Some(z_index),
    bg~,
    radius~,
    opacity~,
    border_width~,
    border_color~,
    shadow~,
    animate~,
    test_id~,
    children~,
  )
}

///|
/// 2D CSS Grid container primitive supporting `Px`, `Auto`, and `Fr` tracks plus multi-cell spans.
pub fn grid(
  columns~ : Array[@ui_protocol.GridTrack] = [@ui_protocol.GridTrack::Fr(1.0)],
  rows~ : Array[@ui_protocol.GridTrack]? = None,
  gap~ : Float = 0.0,
  row_gap~ : Float? = None,
  padding~ : @ui_protocol.Edge = @ui_protocol.Edge::all(0.0),
  align~ : @ui_protocol.Align = @ui_protocol.Align::Stretch,
  justify~ : @ui_protocol.Justify = @ui_protocol.Justify::Start,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  margin~ : @ui_protocol.Edge? = None,
  position~ : @ui_protocol.PositionMode? = None,
  top~ : Float? = None,
  right~ : Float? = None,
  bottom~ : Float? = None,
  left~ : Float? = None,
  z_index~ : Int32? = None,
  bg~ : @ui_protocol.Color? = None,
  radius~ : Float = 0.0,
  opacity~ : Float? = None,
  border_width~ : Float? = None,
  border_color~ : @ui_protocol.Color? = None,
  shadow~ : @ui_protocol.BoxShadow? = None,
  animate~ : @ui_protocol.Transition = @ui_protocol.Transition::Instant,
  test_id~ : String? = None,
  children~ : Array[Node] = [],
) -> Node {
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Box)
  @ui_protocol.emit_set_layout(id, {
    ..@ui_protocol.LayoutStyle::empty(),
    display: Some(@ui_protocol.DisplayMode::Grid),
    gap: Some(gap),
    cross_gap: row_gap,
    padding: Some(padding),
    margin,
    align: Some(align),
    justify: Some(justify),
    width: Some(width),
    height: Some(height),
    grid_columns: Some(columns),
    grid_rows: rows,
    position,
    top,
    right,
    bottom,
    left,
    z_index,
  })
  if bg is Some(_) ||
    radius > 0.0 ||
    opacity is Some(_) ||
    border_width is Some(_) ||
    border_color is Some(_) ||
    shadow is Some(_) {
    @ui_protocol.emit_set_visual(id, {
      bg_color: bg,
      radius: if radius > 0.0 {
        Some(radius)
      } else {
        None
      },
      opacity,
      border_width,
      border_color,
      shadow,
    })
  }
  if animate != @ui_protocol.Transition::Instant {
    @ui_protocol.emit_set_transition(id, 0xFFFFU, animate)
  }
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(id, tid)
  }
  for child in children {
    attach_child_to_parent(id, child.id)
  }
  { id, }
}

///|
/// Scrollable viewport container primitive.
pub fn scroll_container(
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  bg~ : @ui_protocol.Color? = None,
  radius~ : Float = 0.0,
  border_width~ : Float? = None,
  border_color~ : @ui_protocol.Color? = None,
  animate~ : @ui_protocol.Transition = @ui_protocol.Transition::Instant,
  test_id~ : String? = None,
  children~ : Array[Node] = [],
) -> Node {
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Scroll)
  @ui_protocol.emit_set_layout(id, {
    ..@ui_protocol.LayoutStyle::empty(),
    direction: Some(@ui_protocol.Direction::Column),
    width: Some(width),
    height: Some(height),
  })
  if bg is Some(_) ||
    radius > 0.0 ||
    border_width is Some(_) ||
    border_color is Some(_) {
    @ui_protocol.emit_set_visual(id, {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: bg,
      radius: if radius > 0.0 {
        Some(radius)
      } else {
        None
      },
      border_width,
      border_color,
    })
  }
  if animate != @ui_protocol.Transition::Instant {
    @ui_protocol.emit_set_transition(id, 0xFFFFU, animate)
  }
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(id, tid)
  }
  for child in children {
    attach_child_to_parent(id, child.id)
  }
  { id, }
}

///|
/// Static text node primitive.
pub fn text(
  content : String,
  size~ : Float = 14.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  color~ : @ui_protocol.Color = theme_text_primary(),
  align~ : @ui_protocol.TextAlign = @ui_protocol.TextAlign::Left,
  animate~ : @ui_protocol.Transition = @ui_protocol.Transition::Instant,
  test_id~ : String? = None,
) -> Node {
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Text)
  @ui_protocol.emit_set_text_style(id, {
    font_size: size,
    weight,
    color,
    align,
  })
  @ui_protocol.emit_set_text(id, content)
  if animate != @ui_protocol.Transition::Instant {
    @ui_protocol.emit_set_transition(id, 0xFFFFU, animate)
  }
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(id, tid)
  }
  { id, }
}

///|
/// Fine-grained reactive text node that updates in place without re-running parent views.
pub fn text_dyn(
  content : () -> String,
  size~ : Float = 14.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  color~ : @ui_protocol.Color = theme_text_primary(),
  align~ : @ui_protocol.TextAlign = @ui_protocol.TextAlign::Left,
  animate~ : @ui_protocol.Transition = @ui_protocol.Transition::Instant,
  test_id~ : String? = None,
) -> Node {
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Text)
  @ui_protocol.emit_set_text_style(id, {
    font_size: size,
    weight,
    color,
    align,
  })
  if animate != @ui_protocol.Transition::Instant {
    @ui_protocol.emit_set_transition(id, 0xFFFFU, animate)
  }
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(id, tid)
  }
  let _ = @ui_reactive.use_effect(fn() {
    @ui_protocol.emit_set_text(id, content())
  })
  { id, }
}

///|
/// Retained RGBA8 bitmap image primitive (`NodeKind::Image`) with optional rounded-corner clip
/// and outer drop shadow. Uses intrinsic image dimensions when `width` / `height` is `Size::Auto`.
pub fn image_rgba(
  rgba : Bytes,
  img_width~ : Int32,
  img_height~ : Int32,
  image_id~ : UInt32 = 0U,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  radius~ : Float = 0.0,
  opacity~ : Float? = None,
  shadow~ : @ui_protocol.BoxShadow? = None,
  test_id~ : String? = None,
) -> Node {
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Image)
  @ui_protocol.emit_set_layout(id, {
    ..@ui_protocol.LayoutStyle::empty(),
    width: Some(width),
    height: Some(height),
  })
  if radius > 0.0 || opacity is Some(_) || shadow is Some(_) {
    @ui_protocol.emit_set_visual(id, {
      ..@ui_protocol.VisualStyle::empty(),
      radius: if radius > 0.0 {
        Some(radius)
      } else {
        None
      },
      opacity,
      shadow,
    })
  }
  let resolved_id = if image_id != 0U {
    image_id
  } else {
    @ui_protocol.hash_rgba_image(img_width, img_height, rgba)
  }
  @ui_protocol.emit_set_image(id, resolved_id, img_width, img_height, rgba)
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(id, tid)
  }
  { id, }
}

///|
/// Transparent grouping container (`NodeKind::Group`, analogous to CSS `display: contents`).
/// Flattens children into the enclosing Flex/Grid layout without introducing an extra layout box.
pub fn group(children~ : Array[Node] = []) -> Node {
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Group)
  for child in children {
    attach_child_to_parent(id, child.id)
  }
  { id, }
}

///|
/// Escape a user key string so it forms a collision-free HMR instance path segment.
pub fn escape_instance_key(raw : String) -> String {
  let sb = StringBuilder()
  for ch in raw {
    match ch {
      '%' => sb.write_string("%25")
      '/' => sb.write_string("%2F")
      '#' => sb.write_string("%23")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
/// Compute the Longest Increasing Subsequence membership mask for `positions` (ignoring `-1` entries)
/// in O(N log N) time so list reconciliation moves only the strict minimum `N - |LIS|` nodes.
fn compute_lis_mask(positions : Array[Int32]) -> Array[Bool] {
  let n = positions.length()
  let in_lis : Array[Bool] = Array::make(n, false)
  let tails_val : Array[Int32] = []
  let tails_idx : Array[Int32] = []
  let prev_idx : Array[Int32] = Array::make(n, -1)
  for i in 0..<n {
    let v = positions[i]
    if v < 0 {
      continue
    }
    // Binary search first tail >= v.
    let mut lo = 0
    let mut hi = tails_val.length()
    while lo < hi {
      let mid = lo + (hi - lo) / 2
      if tails_val[mid] < v {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    if lo > 0 {
      prev_idx[i] = tails_idx[lo - 1]
    }
    if lo == tails_val.length() {
      tails_val.push(v)
      tails_idx.push(i)
    } else {
      tails_val[lo] = v
      tails_idx[lo] = i
    }
  }
  if tails_idx.length() > 0 {
    let mut cur = tails_idx[tails_idx.length() - 1]
    while cur != -1 {
      in_lis[cur] = true
      cur = prev_idx[cur]
    }
  }
  in_lis
}

///|
fn[K : Eq] find_key_index(arr : Array[K], target : K) -> Int32 {
  for i in 0..<arr.length() {
    if arr[i] == target {
      return i
    }
  }
  -1
}

///|
fn[K : Eq + Hash] resolve_stable_item_path(
  base_path : String,
  k : K,
  key_id : ((K) -> String)?,
  assigned_paths : Map[K, String],
  used_path_counts : Map[String, Int32],
) -> String {
  if assigned_paths.get(k) is Some(existing) {
    return existing
  }
  let raw_seg = match key_id {
    Some(f) => escape_instance_key(f(k))
    None => "h\{Hash::hash(k).reinterpret_as_uint()}"
  }
  let base_seg = "\{base_path}/key#\{raw_seg}"
  let path = match used_path_counts.get(base_seg) {
    None => {
      used_path_counts[base_seg] = 1
      base_seg
    }
    Some(count) => {
      used_path_counts[base_seg] = count + 1
      "\{base_seg}~\{count}"
    }
  }
  assigned_paths[k] = path
  path
}

///|
/// Conditional mounting primitive with isolated `ReactiveScope` per branch.
/// Backed by a transparent `NodeKind::Group` anchor so conditional branches never disturb parent Flex/Grid layout.
pub fn show(
  when : () -> Bool,
  fallback~ : () -> Node = fn() { group() },
  child : () -> Node,
) -> Node {
  let host_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(host_id, @ui_protocol.NodeKind::Group)
  let base_path = @ui_reactive.current_instance_path()
  let captured_ctx = @ui_reactive.capture_context_snapshot()
  let active_branch : Ref[Bool?] = Ref(None)
  let current_node : Ref[Node?] = Ref(None)
  let current_scope : Ref[@ui_reactive.ReactiveScope?] = Ref(None)
  let _ = @ui_reactive.use_effect(fn() {
    let cond = when()
    if active_branch.val == Some(cond) {
      return
    }
    active_branch.val = Some(cond)
    if current_scope.val is Some(old_scope) {
      old_scope.dispose()
      current_scope.val = None
    }
    let branch_path = if cond {
      "\{base_path}/show#then"
    } else {
      "\{base_path}/show#else"
    }
    let render_branch = if cond { child } else { fallback }
    let (next_node, next_scope) = @ui_reactive.with_instance_path(branch_path, fn() {
      @ui_reactive.with_scope(fn() {
        @ui_reactive.with_context_snapshot(captured_ctx, render_branch)
      })
    })
    match current_node.val {
      Some(old_node) => {
        if dsl_runtime.root_to_mount.get(next_node.id.value) is Some(mount) {
          mount.parent_id = host_id
        }
        @ui_protocol.emit_replace_subtree(host_id, old_node.id, next_node.id)
      }
      None => attach_child_to_parent(host_id, next_node.id)
    }
    current_node.val = Some(next_node)
    current_scope.val = Some(next_scope)
  })
  @ui_reactive.on_cleanup(fn() {
    if current_scope.val is Some(old_scope) {
      old_scope.dispose()
      current_scope.val = None
    }
  })
  { id: host_id, }
}

///|
/// Keyed list reconciliation primitive with per-item `ReactiveScope`, stable key-based HMR paths,
/// full context forwarding, and LIS-based minimal DOM reordering.
pub fn[T, K : Eq + Hash] for_each(
  items : () -> Array[T],
  key~ : (T) -> K,
  render : (T) -> Node,
  direction~ : @ui_protocol.Direction = @ui_protocol.Direction::Column,
  gap~ : Float = 0.0,
  test_id~ : String? = None,
  key_id~ : ((K) -> String)? = None,
) -> Node {
  let host_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(host_id, @ui_protocol.NodeKind::Box)
  @ui_protocol.emit_set_layout(host_id, {
    ..@ui_protocol.LayoutStyle::empty(),
    direction: Some(direction),
    gap: Some(gap),
    padding: Some(@ui_protocol.Edge::all(0.0)),
    align: Some(@ui_protocol.Align::Start),
    justify: Some(@ui_protocol.Justify::Start),
    width: Some(@ui_protocol.Size::Auto),
    height: Some(@ui_protocol.Size::Auto),
  })
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(host_id, tid)
  }
  let base_path = @ui_reactive.current_instance_path()
  let captured_ctx = @ui_reactive.capture_context_snapshot()
  let mounted : Map[K, (Node, @ui_reactive.ReactiveScope)] = Map([])
  let assigned_paths : Map[K, String] = Map([])
  let used_path_counts : Map[String, Int32] = Map([])
  let prev_order : Array[K] = []
  let _ = @ui_reactive.use_effect(fn() {
    let raw_items = items()
    let next_items : Array[T] = []
    let next_keys : Array[K] = []
    let next_key_set : Map[K, Bool] = Map([])
    for item in raw_items {
      let k = key(item)
      if !next_key_set.contains(k) {
        next_key_set[k] = true
        next_items.push(item)
        next_keys.push(k)
      }
    }
    // 1. Remove keys no longer present and build surviving_order in current DOM order.
    let surviving_order : Array[K] = []
    let surviving_pos : Map[K, Int32] = Map([])
    for old_k in prev_order {
      if !next_key_set.contains(old_k) {
        if mounted.get(old_k) is Some((old_node, old_scope)) {
          old_scope.dispose()
          @ui_protocol.emit_remove_node(old_node.id)
          mounted.remove(old_k)
        }
      } else {
        surviving_pos[old_k] = surviving_order.length()
        surviving_order.push(old_k)
      }
    }
    // 2. Compute LIS over surviving positions so stationary nodes emit 0 move commands.
    let n = next_keys.length()
    let old_positions : Array[Int32] = Array::make(n, -1)
    for idx in 0..<n {
      if surviving_pos.get(next_keys[idx]) is Some(pos) {
        old_positions[idx] = pos
      }
    }
    let in_lis = compute_lis_mask(old_positions)
    let current_dom : Array[K] = surviving_order.copy()
    // 3. Reconcile right-to-left: skip LIS nodes; place moved/new nodes immediately before next_keys[idx + 1].
    for idx = n - 1; idx >= 0; idx = idx - 1 {
      if in_lis[idx] {
        continue
      }
      let k = next_keys[idx]
      let item = next_items[idx]
      let (node, was_existing) = match mounted.get(k) {
        Some((existing_node, _)) => (existing_node, true)
        None => {
          let item_path = resolve_stable_item_path(
            base_path, k, key_id, assigned_paths, used_path_counts,
          )
          let (new_node, new_scope) = @ui_reactive.with_instance_path(
            item_path,
            fn() {
              @ui_reactive.with_scope(fn() {
                @ui_reactive.with_context_snapshot(captured_ctx, fn() {
                  render(item)
                })
              })
            },
          )
          mounted[k] = (new_node, new_scope)
          (new_node, false)
        }
      }
      if was_existing {
        let old_dom_idx = find_key_index(current_dom, k)
        if old_dom_idx >= 0 {
          let _ = current_dom.remove(old_dom_idx)
        }
      }
      if idx == n - 1 {
        current_dom.push(k)
        attach_child_to_parent(host_id, node.id, index=-1)
      } else {
        let anchor_key = next_keys[idx + 1]
        let anchor_pos = find_key_index(current_dom, anchor_key)
        if anchor_pos >= 0 {
          current_dom.insert(anchor_pos, k)
          attach_child_to_parent(host_id, node.id, index=anchor_pos)
        } else {
          current_dom.push(k)
          attach_child_to_parent(host_id, node.id, index=-1)
        }
      }
    }
    prev_order.clear()
    for k in next_keys {
      prev_order.push(k)
    }
  })
  @ui_reactive.on_cleanup(fn() {
    mounted.each(fn(_, entry) { entry.1.dispose() })
    mounted.clear()
    assigned_paths.clear()
    used_path_counts.clear()
    prev_order.clear()
  })
  { id: host_id, }
}

///|
/// Reactive-item variant of `for_each`: each mounted row receives a lazy `Memo[T]` that updates
/// in place whenever the item for the same key changes, without remounting the row subtree.
pub fn[T : Eq, K : Eq + Hash] for_each_reactive(
  items : () -> Array[T],
  key~ : (T) -> K,
  render : (K, @ui_reactive.Memo[T]) -> Node,
  direction~ : @ui_protocol.Direction = @ui_protocol.Direction::Column,
  gap~ : Float = 0.0,
  test_id~ : String? = None,
  key_id~ : ((K) -> String)? = None,
) -> Node {
  let host_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(host_id, @ui_protocol.NodeKind::Box)
  @ui_protocol.emit_set_layout(host_id, {
    ..@ui_protocol.LayoutStyle::empty(),
    direction: Some(direction),
    gap: Some(gap),
    padding: Some(@ui_protocol.Edge::all(0.0)),
    align: Some(@ui_protocol.Align::Start),
    justify: Some(@ui_protocol.Justify::Start),
    width: Some(@ui_protocol.Size::Auto),
    height: Some(@ui_protocol.Size::Auto),
  })
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(host_id, tid)
  }
  let base_path = @ui_reactive.current_instance_path()
  let captured_ctx = @ui_reactive.capture_context_snapshot()
  let mounted : Map[
    K,
    (Node, @ui_reactive.ReactiveScope, @ui_reactive.Signal[T]),
  ] = Map([])
  let assigned_paths : Map[K, String] = Map([])
  let used_path_counts : Map[String, Int32] = Map([])
  let prev_order : Array[K] = []
  let _ = @ui_reactive.use_effect(fn() {
    let raw_items = items()
    let next_items : Array[T] = []
    let next_keys : Array[K] = []
    let next_key_set : Map[K, Bool] = Map([])
    for item in raw_items {
      let k = key(item)
      if !next_key_set.contains(k) {
        next_key_set[k] = true
        next_items.push(item)
        next_keys.push(k)
      }
    }
    let surviving_order : Array[K] = []
    let surviving_pos : Map[K, Int32] = Map([])
    for old_k in prev_order {
      if !next_key_set.contains(old_k) {
        if mounted.get(old_k) is Some((old_node, old_scope, _)) {
          old_scope.dispose()
          @ui_protocol.emit_remove_node(old_node.id)
          mounted.remove(old_k)
        }
      } else {
        surviving_pos[old_k] = surviving_order.length()
        surviving_order.push(old_k)
      }
    }
    let n = next_keys.length()
    // Batch in-place item signal updates for surviving rows.
    @ui_reactive.batch(fn() {
      for idx in 0..<n {
        let k = next_keys[idx]
        if mounted.get(k) is Some((_, _, item_sig)) {
          item_sig.set(next_items[idx])
        }
      }
    })
    let old_positions : Array[Int32] = Array::make(n, -1)
    for idx in 0..<n {
      if surviving_pos.get(next_keys[idx]) is Some(pos) {
        old_positions[idx] = pos
      }
    }
    let in_lis = compute_lis_mask(old_positions)
    let current_dom : Array[K] = surviving_order.copy()
    for idx = n - 1; idx >= 0; idx = idx - 1 {
      if in_lis[idx] {
        continue
      }
      let k = next_keys[idx]
      let item = next_items[idx]
      let (node, was_existing) = match mounted.get(k) {
        Some((existing_node, _, _)) => (existing_node, true)
        None => {
          let item_path = resolve_stable_item_path(
            base_path, k, key_id, assigned_paths, used_path_counts,
          )
          let item_sig_ref : Ref[@ui_reactive.Signal[T]?] = Ref(None)
          let (new_node, new_scope) = @ui_reactive.with_instance_path(
            item_path,
            fn() {
              @ui_reactive.with_scope(fn() {
                @ui_reactive.with_context_snapshot(captured_ctx, fn() {
                  let item_sig = @ui_reactive.use_signal(item)
                  item_sig_ref.val = Some(item_sig)
                  let item_memo = @ui_reactive.use_memo(fn() { item_sig.get() })
                  render(k, item_memo)
                })
              })
            },
          )
          match item_sig_ref.val {
            Some(sig) => mounted[k] = (new_node, new_scope, sig)
            None => ()
          }
          (new_node, false)
        }
      }
      if was_existing {
        let old_dom_idx = find_key_index(current_dom, k)
        if old_dom_idx >= 0 {
          let _ = current_dom.remove(old_dom_idx)
        }
      }
      if idx == n - 1 {
        current_dom.push(k)
        attach_child_to_parent(host_id, node.id, index=-1)
      } else {
        let anchor_key = next_keys[idx + 1]
        let anchor_pos = find_key_index(current_dom, anchor_key)
        if anchor_pos >= 0 {
          current_dom.insert(anchor_pos, k)
          attach_child_to_parent(host_id, node.id, index=anchor_pos)
        } else {
          current_dom.push(k)
          attach_child_to_parent(host_id, node.id, index=-1)
        }
      }
    }
    prev_order.clear()
    for k in next_keys {
      prev_order.push(k)
    }
  })
  @ui_reactive.on_cleanup(fn() {
    mounted.each(fn(_, entry) { entry.1.dispose() })
    mounted.clear()
    assigned_paths.clear()
    used_path_counts.clear()
    prev_order.clear()
  })
  { id: host_id, }
}
