///|
/// Computed layout rectangle reported by the engine for an observed node.
#derive(Eq, Debug)
pub(all) struct NodeRect {
  x : Float
  y : Float
  width : Float
  height : Float
}

///|
priv struct PendingPostLayout {
  cb : () -> Unit
  cancelled : Ref[Bool]
}

///|
priv struct ExitingBranch {
  node_id : @ui_protocol.NodeId
  scope : @ui_reactive.ReactiveScope
  mut remaining_ms : Double
}

///|
priv struct FrameStepListener {
  id : UInt32
  cb : (Double) -> Unit
}

///|
priv struct LifecycleRuntime {
  mut post_layout_queue : Array[PendingPostLayout]
  mut hmr_restore_queue : Array[PendingPostLayout]
  mut exiting_branches : Array[ExitingBranch]
  mut frame_listeners : Array[FrameStepListener]
  mut next_listener_id : UInt32
  mut hooks_installed : Bool
}

///|
let lifecycle_runtime : LifecycleRuntime = {
  post_layout_queue: [],
  hmr_restore_queue: [],
  exiting_branches: [],
  frame_listeners: [],
  next_listener_id: 1U,
  hooks_installed: false,
}

///|
fn ensure_lifecycle_hooks_installed() -> Unit {
  if !lifecycle_runtime.hooks_installed {
    lifecycle_runtime.hooks_installed = true
    @ui_protocol.set_post_layout_hook(
      Some(fn() { let _ = flush_post_layout() }),
    )
    @ui_protocol.set_frame_step_hook(
      Some(fn(dt_ms) {
        let _ = tick_exiting_transitions(dt_ms)
        let _ = dispatch_frame_step_listeners(dt_ms)
      }),
    )
  }
}

///|
fn reset_lifecycle_runtime() -> Unit {
  lifecycle_runtime.post_layout_queue.clear()
  lifecycle_runtime.hmr_restore_queue.clear()
  for entry in lifecycle_runtime.exiting_branches {
    entry.scope.dispose()
    @ui_reactive.finish_scope_exit(entry.scope)
  }
  lifecycle_runtime.exiting_branches.clear()
  lifecycle_runtime.frame_listeners.clear()
  lifecycle_runtime.hooks_installed = false
}

///|
/// Register a scoped per-frame step listener (`dt_ms`) that coexists safely with exit
/// transitions and automatically unregisters when the enclosing `ReactiveScope` disposes.
pub fn on_frame_step(cb : (Double) -> Unit) -> Unit {
  ensure_lifecycle_hooks_installed()
  let id = lifecycle_runtime.next_listener_id
  lifecycle_runtime.next_listener_id = id + 1U
  lifecycle_runtime.frame_listeners.push({ id, cb, })
  @ui_reactive.on_cleanup(fn() {
    let kept : Array[FrameStepListener] = []
    for item in lifecycle_runtime.frame_listeners {
      if item.id != id {
        kept.push(item)
      }
    }
    lifecycle_runtime.frame_listeners = kept
  })
}

///|
/// Dispatch all registered `on_frame_step` listeners inside an `untracked` barrier.
pub fn dispatch_frame_step_listeners(dt_ms : Double) -> Int32 {
  if lifecycle_runtime.frame_listeners.length() == 0 {
    return 0
  }
  let snapshot = lifecycle_runtime.frame_listeners.copy()
  let mut ran = 0
  for item in snapshot {
    @ui_reactive.untracked(fn() { (item.cb)(dt_ms) })
    ran = ran + 1
  }
  ran
}

///|
/// Schedule `cb` to run once after the current frame's commands have flushed and
/// the engine has completed layout (`onMounted` equivalent).
/// Automatically cancels if the enclosing `ReactiveScope` is disposed before layout completes.
pub fn on_mounted(cb : () -> Unit) -> Unit {
  ensure_lifecycle_hooks_installed()
  let cancelled : Ref[Bool] = Ref(false)
  @ui_reactive.on_cleanup(fn() { cancelled.val = true })
  lifecycle_runtime.post_layout_queue.push({ cb, cancelled, })
}

///|
/// Schedule `cb` to run after the next layout pass (`nextTick` / post-layout equivalent).
/// Automatically cancels if the enclosing `ReactiveScope` is disposed beforehand.
pub fn next_frame(cb : () -> Unit) -> Unit {
  on_mounted(cb)
}

///|
/// Drain and execute all queued `on_mounted` / `next_frame` callbacks inside an `untracked` barrier.
/// Returns the number of callbacks actually executed (excluding cancelled ones).
pub fn flush_post_layout() -> Int32 {
  if lifecycle_runtime.post_layout_queue.length() == 0 {
    return 0
  }
  let batch = lifecycle_runtime.post_layout_queue
  lifecycle_runtime.post_layout_queue = []
  let mut ran = 0
  for item in batch {
    if !item.cancelled.val {
      @ui_reactive.untracked(item.cb)
      ran = ran + 1
    }
  }
  ran
}

///|
/// Register a callback invoked ONLY when this component is re-mounted during a Dev HMR subtree swap.
/// Useful for re-synchronizing non-serialized transient state (e.g. editor caret or custom canvas handles)
/// while `use_state` preserves serialized data. No-op on initial mount and Release builds.
pub fn on_hmr_restore(cb : () -> Unit) -> Unit {
  if dsl_runtime.swapping_component_id is Some(_) {
    let cancelled : Ref[Bool] = Ref(false)
    @ui_reactive.on_cleanup(fn() { cancelled.val = true })
    lifecycle_runtime.hmr_restore_queue.push({ cb, cancelled, })
  }
}

///|
fn flush_hmr_restore_callbacks() -> Unit {
  if lifecycle_runtime.hmr_restore_queue.length() == 0 {
    return
  }
  let batch = lifecycle_runtime.hmr_restore_queue
  lifecycle_runtime.hmr_restore_queue = []
  for item in batch {
    if !item.cancelled.val {
      @ui_reactive.untracked(item.cb)
    }
  }
}

///|
/// Observe layout rectangle `(x, y, width, height)` changes for a specific anchor `node`.
/// Opts in via `BindEvent(LayoutChanged)` so unobserved nodes incur zero layout-reporting overhead.
pub fn use_node_rect(node : Node) -> @ui_reactive.ReadonlySignal[NodeRect] {
  let rect_sig = @ui_reactive.use_signal(NodeRect::{
    x: (0.0 : Float),
    y: (0.0 : Float),
    width: (0.0 : Float),
    height: (0.0 : Float),
  })
  let hid = @ui_protocol.register_handler(fn(evt) {
    if evt is @ui_protocol.EventFrame::LayoutChanged(x~, y~, width~, height~) {
      rect_sig.set({ x, y, width, height, })
    }
  })
  @ui_protocol.emit_bind_event(
    node.id,
    @ui_protocol.EventKind::LayoutChanged,
    hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.emit_bind_event(
      node.id,
      @ui_protocol.EventKind::LayoutChanged,
      @ui_protocol.HandlerId::new(0U),
    )
    @ui_protocol.unregister_handler(hid)
  })
  rect_sig.as_readonly()
}

///|
/// Observe a specific container `node`'s layout width via `use_node_rect(node)` and classify it
/// into a discretized `Breakpoint` (`Compact`, `Medium`, or `Expanded`).
/// Falls back to `Breakpoint::Expanded` while `rect.width <= 0.0` (before first layout).
/// Memoized so downstream subscribers only fire when crossing a breakpoint boundary.
pub fn use_container_breakpoint(
  node : Node,
  compact_max~ : Float = 480.0,
  medium_max~ : Float = 820.0,
) -> @ui_reactive.Memo[Breakpoint] {
  let rect_sig = use_node_rect(node)
  @ui_reactive.use_memo(fn() {
    let r = rect_sig.get()
    if r.width <= (0.0 : Float) {
      Breakpoint::Expanded
    } else {
      classify_breakpoint(r.width, compact_max~, medium_max~)
    }
  })
}

///|
/// Trigger an exit visual transition on `node` (fading opacity and optionally translating/scaling with `delay_ms`).
pub fn animate_exit(
  node : Node,
  to_opacity~ : Float = (0.0 : Float),
  to_tx~ : Float = (0.0 : Float),
  to_ty~ : Float = (0.0 : Float),
  to_sx~ : Float = (1.0 : Float),
  to_sy~ : Float = (1.0 : Float),
  collapse_height~ : Bool = false,
  delay_ms~ : Float = (0.0 : Float),
  transition~ : @ui_protocol.Transition = @ui_protocol.Transition::snappy(),
) -> Unit {
  @ui_protocol.emit_set_semantics(node.id, {
    ..@ui_protocol.A11yProps::empty(),
    state_bits: Some(@ui_protocol.A11Y_STATE_HIDDEN),
  })
  @ui_protocol.emit_set_transition(node.id, 0xFFFFU, transition)
  @ui_protocol.emit_set_visual(node.id, {
    ..@ui_protocol.VisualStyle::empty(),
    opacity: Some(to_opacity),
    clip_overflow: if collapse_height {
      Some(true)
    } else {
      None
    },
    pointer_events_none: Some(true),
    transition_delay_ms: if delay_ms > (0.0 : Float) {
      Some(delay_ms)
    } else {
      None
    },
  })
  if collapse_height {
    @ui_protocol.emit_set_layout(node.id, {
      ..@ui_protocol.LayoutStyle::empty(),
      min_height: Some(@ui_protocol.Size::Px(0.0)),
      height: Some(@ui_protocol.Size::Px(0.0)),
      max_height: Some(@ui_protocol.Size::Px(0.0)),
    })
  }
  if to_tx != (0.0 : Float) ||
    to_ty != (0.0 : Float) ||
    to_sx != (1.0 : Float) ||
    to_sy != (1.0 : Float) {
    @ui_protocol.emit_set_transform_with_velocity(
      node.id,
      @ui_protocol.Transform2D::translate_scale(to_tx, to_ty, to_sx, to_sy),
      delay_ms~,
    )
  }
}

///|
fn transition_exit_duration_ms(tr : @ui_protocol.Transition) -> Double {
  match tr {
    Instant => 0.0
    Tween(duration_ms~, ..) => duration_ms.to_double()
    Spring(stiffness~, damping~, ..) => {
      // Conservative deterministic settle estimate for spring exit transitions.
      let ratio = if stiffness > (0.0 : Float) {
        damping.to_double() / stiffness.to_double()
      } else {
        0.1
      }
      let est = 250.0 + ratio * 200.0
      if est < 120.0 {
        120.0
      } else if est > 800.0 {
        800.0
      } else {
        est
      }
    }
  }
}

///|
fn enqueue_exiting_branch(
  node : Node,
  scope : @ui_reactive.ReactiveScope,
  tr : @ui_protocol.Transition,
  to_opacity~ : Float = 0.0,
  to_tx~ : Float = 0.0,
  to_ty~ : Float = 0.0,
  to_sx~ : Float = 1.0,
  to_sy~ : Float = 1.0,
  collapse_height~ : Bool = false,
) -> Unit {
  ensure_lifecycle_hooks_installed()
  let duration_ms = transition_exit_duration_ms(tr)
  if duration_ms <= 0.0 {
    @ui_protocol.emit_remove_node(node.id)
    scope.dispose()
    return
  }
  @ui_reactive.mark_scope_exiting(scope)
  scope.pause()
  animate_exit(
    node,
    to_opacity~,
    to_tx~,
    to_ty~,
    to_sx~,
    to_sy~,
    collapse_height~,
    transition=tr,
  )
  @ui_protocol.begin_frame_timer()
  lifecycle_runtime.exiting_branches.push({
    node_id: node.id,
    scope,
    remaining_ms: duration_ms,
  })
}

///|
/// Schedule a delayed exit transition for `node` and its owning `ReactiveScope`, pausing the
/// scope during the 120Hz exit animation and removing the node + disposing the scope once
/// `tick_exiting_transitions` settles (shared by `show` and `ui_router::stack_outlet`).
pub fn schedule_exit_transition(
  node : Node,
  scope : @ui_reactive.ReactiveScope,
  transition : @ui_protocol.Transition,
  to_opacity~ : Float = 0.0,
  to_tx~ : Float = 0.0,
  to_ty~ : Float = 0.0,
  to_sx~ : Float = 1.0,
  to_sy~ : Float = 1.0,
  collapse_height~ : Bool = false,
) -> Unit {
  enqueue_exiting_branch(
    node,
    scope,
    transition,
    to_opacity~,
    to_tx~,
    to_ty~,
    to_sx~,
    to_sy~,
    collapse_height~,
  )
}

///|
/// Advance all active exit transitions by `dt_ms`, removing nodes and completing
/// `finish_scope_exit` + `dispose()` once each transition settles.
pub fn tick_exiting_transitions(dt_ms : Double) -> Int32 {
  if lifecycle_runtime.exiting_branches.length() == 0 {
    return 0
  }
  let remaining : Array[ExitingBranch] = []
  let mut completed = 0
  for entry in lifecycle_runtime.exiting_branches {
    entry.remaining_ms = entry.remaining_ms - dt_ms
    if entry.remaining_ms <= 0.0 {
      @ui_protocol.end_frame_timer()
      @ui_protocol.emit_remove_node(entry.node_id)
      entry.scope.dispose()
      @ui_reactive.finish_scope_exit(entry.scope)
      completed = completed + 1
    } else {
      remaining.push(entry)
    }
  }
  lifecycle_runtime.exiting_branches = remaining
  completed
}

///|
/// Return the number of branches currently playing an exit transition.
pub fn active_exiting_transition_count() -> Int32 {
  lifecycle_runtime.exiting_branches.length()
}

///|
priv struct KeepAliveHooks {
  on_activate : Array[(UInt32, () -> Unit)]
  on_deactivate : Array[(UInt32, () -> Unit)]
  mut next_id : UInt32
}

///|
let keep_alive_context : @ui_reactive.Context[KeepAliveHooks?] = @ui_reactive.create_context(
  None,
)

///|
/// Register a callback invoked whenever an enclosing `keep_alive` subtree transitions from hidden to active.
pub fn on_activated(cb : () -> Unit) -> Unit {
  if @ui_reactive.use_context(keep_alive_context) is Some(hooks) {
    let id = hooks.next_id
    hooks.next_id = id + 1U
    hooks.on_activate.push((id, cb))
    @ui_reactive.on_cleanup(fn() {
      let kept : Array[(UInt32, () -> Unit)] = []
      for item in hooks.on_activate {
        if item.0 != id {
          kept.push(item)
        }
      }
      hooks.on_activate.clear()
      for item in kept {
        hooks.on_activate.push(item)
      }
    })
  }
}

///|
/// Register a callback invoked whenever an enclosing `keep_alive` subtree transitions from active to hidden.
pub fn on_deactivated(cb : () -> Unit) -> Unit {
  if @ui_reactive.use_context(keep_alive_context) is Some(hooks) {
    let id = hooks.next_id
    hooks.next_id = id + 1U
    hooks.on_deactivate.push((id, cb))
    @ui_reactive.on_cleanup(fn() {
      let kept : Array[(UInt32, () -> Unit)] = []
      for item in hooks.on_deactivate {
        if item.0 != id {
          kept.push(item)
        }
      }
      hooks.on_deactivate.clear()
      for item in kept {
        hooks.on_deactivate.push(item)
      }
    })
  }
}

///|
/// Keep-Alive container primitive: mounts `child` once, hiding it with `DisplayMode::None` and
/// pausing its `ReactiveScope` when `active()` is `false` (preserving `scroll_y`, local state,
/// and `NodeId`s with zero background effect execution), and unpausing/restoring when `active()` returns `true`.
pub fn keep_alive(
  active : () -> Bool,
  child : () -> Node,
  test_id? : String,
) -> Node {
  let host_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(host_id, @ui_protocol.NodeKind::Group)
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(host_id, tid)
  }
  let hooks : KeepAliveHooks = {
    on_activate: [],
    on_deactivate: [],
    next_id: 1U,
  }
  let captured_ctx = @ui_reactive.capture_context_snapshot()
  let (child_node, child_scope) = @ui_reactive.with_scope(fn() {
    @ui_reactive.with_context_snapshot(captured_ctx, fn() {
      @ui_reactive.provide(keep_alive_context, Some(hooks), child)
    })
  })
  attach_child_to_parent(host_id, child_node.id)
  let was_active : Ref[Bool?] = Ref(None)
  let _ = @ui_reactive.use_effect(fn() {
    let is_active = active()
    match was_active.val {
      None => {
        was_active.val = Some(is_active)
        if !is_active {
          @ui_protocol.emit_set_layout(host_id, {
            ..@ui_protocol.LayoutStyle::empty(),
            display: Some(@ui_protocol.DisplayMode::None),
          })
          child_scope.pause()
        }
      }
      Some(prev) =>
        if prev != is_active {
          was_active.val = Some(is_active)
          if is_active {
            @ui_protocol.emit_set_layout(host_id, {
              ..@ui_protocol.LayoutStyle::empty(),
              display: Some(@ui_protocol.DisplayMode::Flex),
            })
            child_scope.unpause()
            @ui_reactive.untracked(fn() {
              for item in hooks.on_activate {
                (item.1)()
              }
            })
          } else {
            @ui_protocol.emit_set_layout(host_id, {
              ..@ui_protocol.LayoutStyle::empty(),
              display: Some(@ui_protocol.DisplayMode::None),
            })
            child_scope.pause()
            @ui_reactive.untracked(fn() {
              for item in hooks.on_deactivate {
                (item.1)()
              }
            })
          }
        }
    }
  })
  @ui_reactive.on_cleanup(fn() { child_scope.dispose() })
  { id: host_id, }
}

///|
/// Status reported by an async resource to an enclosing `resource_boundary`.
#derive(Eq, Debug)
pub(all) enum ResourceStatus {
  Loading
  Ready
  Failed(String)
}

///|
priv struct BoundaryResourceEntry {
  id : UInt32
  status : () -> ResourceStatus
  retry : () -> Unit
}

///|
priv struct ResourceBoundaryController {
  entries : @ui_reactive.Signal[Array[BoundaryResourceEntry]]
  mut next_id : UInt32
}

///|
let resource_boundary_context : @ui_reactive.Context[
  ResourceBoundaryController?,
] = @ui_reactive.create_context(None)

///|
/// Register a reactive async resource with the nearest enclosing `resource_boundary`.
/// Automatically unregisters when the caller's `ReactiveScope` is disposed.
pub fn register_boundary_resource(
  status : () -> ResourceStatus,
  retry~ : () -> Unit = fn() {  },
) -> Unit {
  if @ui_reactive.use_context(resource_boundary_context) is Some(ctrl) {
    let id = ctrl.next_id
    ctrl.next_id = id + 1U
    let next = ctrl.entries.peek().copy()
    next.push({ id, status, retry, })
    ctrl.entries.set_unchecked(next)
    @ui_reactive.on_cleanup(fn() {
      let kept : Array[BoundaryResourceEntry] = []
      for item in ctrl.entries.peek() {
        if item.id != id {
          kept.push(item)
        }
      }
      ctrl.entries.set_unchecked(kept)
    })
  }
}

///|
/// Subtree-level async coordination boundary (MoonBit-idiomatic Suspense + ErrorBoundary).
/// Keeps `child` mounted (hidden via `DisplayMode::None`) while any registered descendant
/// resource is `Loading` or `Failed`, displaying `loading()` or `error(msg, retry_all)` instead.
pub fn resource_boundary(
  loading~ : () -> Node,
  error~ : (String, () -> Unit) -> Node,
  child : () -> Node,
  test_id? : String,
) -> Node {
  let host_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(host_id, @ui_protocol.NodeKind::Group)
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(host_id, tid)
  }
  let ctrl : ResourceBoundaryController = {
    entries: @ui_reactive.use_signal([]),
    next_id: 1U,
  }
  let aggregate_status = @ui_reactive.use_memo(fn() -> ResourceStatus {
    let items = ctrl.entries.get()
    let mut has_loading = false
    for item in items {
      match (item.status)() {
        Failed(msg) => return ResourceStatus::Failed(msg)
        Loading => has_loading = true
        Ready => ()
      }
    }
    if has_loading {
      ResourceStatus::Loading
    } else {
      ResourceStatus::Ready
    }
  })
  let retry_all = fn() {
    let items = ctrl.entries.peek()
    for item in items {
      if (item.status)() is Failed(_) {
        (item.retry)()
      }
    }
  }
  // Mount `child` inside a `Group` wrapper whose display toggles to `None` while Loading/Failed,
  // preserving the child's ReactiveScope so in-flight async fetches are never aborted.
  let content_wrap_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(content_wrap_id, @ui_protocol.NodeKind::Group)
  let captured_ctx = @ui_reactive.capture_context_snapshot()
  let (child_node, child_scope) = @ui_reactive.with_scope(fn() {
    @ui_reactive.with_context_snapshot(captured_ctx, fn() {
      @ui_reactive.provide(resource_boundary_context, Some(ctrl), child)
    })
  })
  attach_child_to_parent(content_wrap_id, child_node.id)
  attach_child_to_parent(host_id, content_wrap_id)

  // Fallback slot (Loading or Error UI)
  let fallback_host_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(fallback_host_id, @ui_protocol.NodeKind::Group)
  attach_child_to_parent(host_id, fallback_host_id)
  let current_fb_node : Ref[Node?] = Ref(None)
  let current_fb_scope : Ref[@ui_reactive.ReactiveScope?] = Ref(None)
  let last_status : Ref[ResourceStatus?] = Ref(None)

  let _ = @ui_reactive.use_effect(fn() {
    let st = aggregate_status.get()
    if last_status.val == Some(st) {
      return
    }
    last_status.val = Some(st)
    if current_fb_scope.val is Some(old_sc) {
      old_sc.dispose()
      current_fb_scope.val = None
    }
    match st {
      Ready => {
        @ui_protocol.emit_set_layout(content_wrap_id, {
          ..@ui_protocol.LayoutStyle::empty(),
          display: Some(@ui_protocol.DisplayMode::Flex),
        })
        if current_fb_node.val is Some(old_n) {
          @ui_protocol.emit_remove_node(old_n.id)
          current_fb_node.val = None
        }
      }
      Loading => {
        @ui_protocol.emit_set_layout(content_wrap_id, {
          ..@ui_protocol.LayoutStyle::empty(),
          display: Some(@ui_protocol.DisplayMode::None),
        })
        let (fb_node, fb_scope) = @ui_reactive.with_scope(fn() {
          @ui_reactive.with_context_snapshot(captured_ctx, loading)
        })
        match current_fb_node.val {
          Some(old_n) =>
            @ui_protocol.emit_replace_subtree(
              fallback_host_id,
              old_n.id,
              fb_node.id,
            )
          None => attach_child_to_parent(fallback_host_id, fb_node.id)
        }
        current_fb_node.val = Some(fb_node)
        current_fb_scope.val = Some(fb_scope)
      }
      Failed(msg) => {
        @ui_protocol.emit_set_layout(content_wrap_id, {
          ..@ui_protocol.LayoutStyle::empty(),
          display: Some(@ui_protocol.DisplayMode::None),
        })
        let (fb_node, fb_scope) = @ui_reactive.with_scope(fn() {
          @ui_reactive.with_context_snapshot(captured_ctx, fn() {
            error(msg, retry_all)
          })
        })
        match current_fb_node.val {
          Some(old_n) =>
            @ui_protocol.emit_replace_subtree(
              fallback_host_id,
              old_n.id,
              fb_node.id,
            )
          None => attach_child_to_parent(fallback_host_id, fb_node.id)
        }
        current_fb_node.val = Some(fb_node)
        current_fb_scope.val = Some(fb_scope)
      }
    }
  })
  @ui_reactive.on_cleanup(fn() {
    if current_fb_scope.val is Some(sc) {
      sc.dispose()
      current_fb_scope.val = None
    }
    child_scope.dispose()
  })
  { id: host_id, }
}

///|
/// Phase 15B: Bind an OS file-drop handler (`EventKind::FileDrop`) to `node`,
/// automatically unbinding when the enclosing `ReactiveScope` disposes.
pub fn on_file_drop(
  node : Node,
  handler : (Array[String], Float, Float) -> Unit,
) -> Unit {
  let hid = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::FileDrop(paths~, x~, y~) => handler(paths, x, y)
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(node.id, @ui_protocol.EventKind::FileDrop, hid)
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(hid)
    @ui_protocol.emit_bind_event(
      node.id,
      @ui_protocol.EventKind::FileDrop,
      @ui_protocol.HandlerId::new(0U),
    )
  })
}

///|
/// Phase 15B: In-app 120Hz sortable drag-and-drop list controller.
pub struct SortableList[T] {
  items : @ui_reactive.Signal[Array[T]]
  dragging_index : @ui_reactive.Signal[Int32?]
  hover_index : @ui_reactive.Signal[Int32?]
}

///|
pub fn[T] use_sortable_list(
  items : @ui_reactive.Signal[Array[T]],
) -> SortableList[T] {
  {
    items,
    dragging_index: @ui_reactive.use_signal(None),
    hover_index: @ui_reactive.use_signal(None),
  }
}

///|
pub fn[T] SortableList::begin_drag(
  self : SortableList[T],
  index : Int32,
) -> Unit {
  let len = self.items.peek().length()
  if index >= 0 && index < len {
    self.dragging_index.set(Some(index))
    self.hover_index.set(Some(index))
  }
}

///|
pub fn[T] SortableList::hover(self : SortableList[T], index : Int32) -> Unit {
  if self.dragging_index.peek() is Some(_) {
    let len = self.items.peek().length()
    if index >= 0 && index < len {
      self.hover_index.set(Some(index))
    }
  }
}

///|
pub fn[T : Eq] SortableList::move_item(
  self : SortableList[T],
  from : Int32,
  to : Int32,
) -> Bool {
  let cur = self.items.peek()
  let len = cur.length()
  if from < 0 || from >= len || to < 0 || to >= len || from == to {
    return false
  }
  let next : Array[T] = []
  let moved = cur[from]
  for i in 0..<len {
    if i != from {
      next.push(cur[i])
    }
  }
  let out : Array[T] = []
  for i in 0..<next.length() {
    if i == to {
      out.push(moved)
    }
    out.push(next[i])
  }
  if to >= next.length() {
    out.push(moved)
  }
  self.items.set(out)
  true
}

///|
pub fn[T : Eq] SortableList::drop(self : SortableList[T]) -> Bool {
  let moved = match (self.dragging_index.peek(), self.hover_index.peek()) {
    (Some(from), Some(to)) => self.move_item(from, to)
    _ => false
  }
  self.dragging_index.set(None)
  self.hover_index.set(None)
  moved
}

///|
pub fn[T] SortableList::cancel(self : SortableList[T]) -> Unit {
  self.dragging_index.set(None)
  self.hover_index.set(None)
}
