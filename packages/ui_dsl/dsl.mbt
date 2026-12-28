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
/// Tracked live component mount anchor enabling O(delta) partial subtree hot-swapping.
priv struct ComponentMount {
  component_id : String
  instance_path : String
  mut parent_id : @ui_protocol.NodeId
  mut root_id : @ui_protocol.NodeId
  mut scope : @ui_reactive.ReactiveScope
  mut disposed : Bool
}

///|
priv struct DslRuntime {
  mounts : Array[ComponentMount]
  root_to_mount : Map[UInt32, ComponentMount]
  child_counters : Array[Map[String, Int32]]
  mut next_tx_id : UInt32
  mut swapping_component_id : String?
}

///|
let dsl_runtime : DslRuntime = {
  mounts: [],
  root_to_mount: {},
  child_counters: [{}],
  next_tx_id: 1U,
  swapping_component_id: None,
}

///|
/// Reset DSL mount tracking state (used when starting a fresh mount session).
pub fn reset_dsl_mounts() -> Unit {
  dsl_runtime.mounts.clear()
  dsl_runtime.root_to_mount.clear()
  dsl_runtime.child_counters.clear()
  dsl_runtime.child_counters.push({})
  dsl_runtime.next_tx_id = 1U
  dsl_runtime.swapping_component_id = None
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
  @ui_protocol.Color::hex(0x0F172AU)
}

///|
/// Muted secondary text color token.
pub fn theme_text_muted() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0x64748BU)
}

///|
/// Primary brand accent color token.
pub fn theme_accent_primary() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0x4F46E5U)
}

///|
/// Secondary surface background color token.
pub fn theme_surface_secondary() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0xE2E8F0U)
}

///|
/// Default border color token for inputs and cards.
pub fn theme_border() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0xCBD5E1U)
}

///|
/// Danger / destructive action color token.
pub fn theme_danger() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0xEF4444U)
}

///|
/// Explicit component boundary wrapper marking a node for scoped HMR state and subtree hot-swap.
pub fn component(
  id : String,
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
  dsl_runtime.child_counters.push({})
  let (node, scope) = @ui_reactive.with_instance_path(path, fn() {
    @ui_reactive.with_scope(render)
  })
  let _ = dsl_runtime.child_counters.pop()
  @ui_protocol.emit_component_boundary(node.id, id, path)
  let mount : ComponentMount = {
    component_id: id,
    instance_path: path,
    parent_id: @ui_protocol.NodeId::invalid(),
    root_id: node.id,
    scope,
    disposed: false,
  }
  dsl_runtime.mounts.push(mount)
  dsl_runtime.root_to_mount[node.id.value] = mount
  @ui_reactive.on_cleanup(fn() {
    mount.disposed = true
    dsl_runtime.root_to_mount.remove(mount.root_id.value)
    mount.scope.dispose()
  })
  node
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
    let old_root = m.root_id
    dsl_runtime.root_to_mount.remove(old_root.value)
    m.scope.dispose()
    dsl_runtime.child_counters.push({})
    dsl_runtime.swapping_component_id = Some(m.component_id)
    let (new_node, new_scope) = @ui_reactive.with_instance_path(
      m.instance_path,
      fn() { @ui_reactive.with_scope(new_render) },
    )
    dsl_runtime.swapping_component_id = None
    let _ = dsl_runtime.child_counters.pop()
    @ui_protocol.emit_component_boundary(
      new_node.id,
      m.component_id,
      m.instance_path,
    )
    @ui_protocol.emit_replace_subtree(m.parent_id, old_root, new_node.id)
    m.root_id = new_node.id
    m.scope = new_scope
    dsl_runtime.root_to_mount[new_node.id.value] = m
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
  bg : @ui_protocol.Color?,
  radius : Float,
  opacity : Float?,
  border_width : Float?,
  border_color : @ui_protocol.Color?,
  animate : @ui_protocol.Transition,
  test_id : String?,
  children : Array[Node],
) -> Node {
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Box)
  @ui_protocol.emit_set_layout(id, {
    direction: Some(direction),
    gap: Some(gap),
    padding: Some(padding),
    align: Some(align),
    justify: Some(justify),
    width: Some(width),
    height: Some(height),
    flex_grow,
  })
  if bg is Some(_) ||
    radius > 0.0 ||
    opacity is Some(_) ||
    border_width is Some(_) ||
    border_color is Some(_) {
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
  bg~ : @ui_protocol.Color? = None,
  radius~ : Float = 0.0,
  opacity~ : Float? = None,
  border_width~ : Float? = None,
  border_color~ : @ui_protocol.Color? = None,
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
    bg,
    radius,
    opacity,
    border_width,
    border_color,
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
  bg~ : @ui_protocol.Color? = None,
  radius~ : Float = 0.0,
  opacity~ : Float? = None,
  border_width~ : Float? = None,
  border_color~ : @ui_protocol.Color? = None,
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
    bg,
    radius,
    opacity,
    border_width,
    border_color,
    animate,
    test_id,
    children,
  )
}

///|
/// Scrollable viewport container primitive.
pub fn scroll_container(
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  test_id~ : String? = None,
  children~ : Array[Node] = [],
) -> Node {
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Scroll)
  @ui_protocol.emit_set_layout(id, {
    direction: Some(@ui_protocol.Direction::Column),
    gap: None,
    padding: None,
    align: None,
    justify: None,
    width: Some(width),
    height: Some(height),
    flex_grow: None,
  })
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
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(id, tid)
  }
  let _ = @ui_reactive.use_effect(fn() {
    @ui_protocol.emit_set_text(id, content())
  })
  { id, }
}

///|
/// Conditional mounting primitive with isolated `ReactiveScope` per branch.
pub fn show(
  when : () -> Bool,
  fallback~ : () -> Node = fn() { column() },
  child : () -> Node,
) -> Node {
  let host_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(host_id, @ui_protocol.NodeKind::Box)
  @ui_protocol.emit_set_layout(host_id, {
    direction: Some(@ui_protocol.Direction::Column),
    gap: Some(0.0),
    padding: Some(@ui_protocol.Edge::all(0.0)),
    align: Some(@ui_protocol.Align::Start),
    justify: Some(@ui_protocol.Justify::Start),
    width: Some(@ui_protocol.Size::Auto),
    height: Some(@ui_protocol.Size::Auto),
    flex_grow: None,
  })
  let base_path = @ui_reactive.current_instance_path()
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
    let (next_node, next_scope) = @ui_reactive.with_instance_path(branch_path, fn() {
      @ui_reactive.with_scope(if cond { child } else { fallback })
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
/// Keyed list reconciliation primitive with per-item `ReactiveScope` and stable node reuse.
pub fn[T, K : Eq + Hash] for_each(
  items : () -> Array[T],
  key~ : (T) -> K,
  render : (T) -> Node,
  direction~ : @ui_protocol.Direction = @ui_protocol.Direction::Column,
  gap~ : Float = 0.0,
  test_id~ : String? = None,
) -> Node {
  let host_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(host_id, @ui_protocol.NodeKind::Box)
  @ui_protocol.emit_set_layout(host_id, {
    direction: Some(direction),
    gap: Some(gap),
    padding: Some(@ui_protocol.Edge::all(0.0)),
    align: Some(@ui_protocol.Align::Start),
    justify: Some(@ui_protocol.Justify::Start),
    width: Some(@ui_protocol.Size::Auto),
    height: Some(@ui_protocol.Size::Auto),
    flex_grow: None,
  })
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(host_id, tid)
  }
  let base_path = @ui_reactive.current_instance_path()
  let mounted : Map[K, (Node, @ui_reactive.ReactiveScope)] = Map([])
  let prev_order : Array[K] = []
  let _ = @ui_reactive.use_effect(fn() {
    let next_items = items()
    let next_keys : Array[K] = []
    let next_key_set : Map[K, Bool] = Map([])
    for item in next_items {
      let k = key(item)
      next_keys.push(k)
      next_key_set[k] = true
    }
    // Remove keys that are no longer present.
    for old_k in prev_order {
      if !next_key_set.contains(old_k) {
        if mounted.get(old_k) is Some((old_node, old_scope)) {
          old_scope.dispose()
          @ui_protocol.emit_remove_node(old_node.id)
          mounted.remove(old_k)
        }
      }
    }
    // Mount new items and reconcile positions for existing items.
    for idx in 0..<next_items.length() {
      let item = next_items[idx]
      let k = next_keys[idx]
      match mounted.get(k) {
        Some((existing_node, _)) => {
          let already_in_place = idx < prev_order.length() &&
            prev_order[idx] == k
          if !already_in_place {
            attach_child_to_parent(host_id, existing_node.id, index=idx)
          }
        }
        None => {
          let item_path = "\{base_path}/item#\{idx}"
          let (node, scope) = @ui_reactive.with_instance_path(item_path, fn() {
            @ui_reactive.with_scope(fn() { render(item) })
          })
          mounted[k] = (node, scope)
          attach_child_to_parent(host_id, node.id, index=idx)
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
    prev_order.clear()
  })
  { id: host_id, }
}
