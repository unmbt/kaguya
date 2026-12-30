///|
/// Decision returned by a `before_each` navigation guard.
#derive(Eq, Debug)
pub(all) enum GuardDecision[R] {
  Allow
  Deny
  Redirect(R)
}

///|
/// Bidirectional URL / Deep Link codec for an ADT route type `R`
/// (e.g. `myapp://project/42/settings` <-> `AppRoute::Project(id=42, tab="settings")`).
pub(all) struct RouteCodec[R] {
  encode : (R) -> String
  decode : (String) -> R?
}

///|
#derive(Eq, ToJson, @json.FromJson)
priv struct RouterHistoryState[R] {
  entries : Array[R]
  index : Int32
}

///|
/// Strongly-typed ADT desktop router with HMR-retained history stack (via `HostStateStore`
/// slot `"__kaguya_router__"`), navigation guards, Deep Link URL codec, and MCP helpers.
pub struct Router[R] {
  priv history : @ui_reactive.Signal[RouterHistoryState[R]]
  codec : RouteCodec[R]?
  guards : Array[(R, R) -> GuardDecision[R]]
}

///|
/// Construct a `Router[R]` whose history stack survives Dev HMR under `"__kaguya_router__"`.
pub fn[R : ToJson + @json.FromJson] Router::new(
  initial : R,
  codec? : RouteCodec[R],
  store_key~ : String = "history",
) -> Router[R] {
  let history = @ui_reactive.with_instance_path("__kaguya_router__", fn() {
    @ui_reactive.use_state(store_key, RouterHistoryState::{
      entries: [initial],
      index: 0,
    })
  })
  { history, codec, guards: [], }
}

///|
/// Read the active route reactively (registers a dependency in effects/memos).
pub fn[R] Router::current(self : Router[R]) -> R {
  let st = self.history.get()
  st.entries[st.index]
}

///|
/// Read the active route without registering a reactive dependency.
pub fn[R] Router::current_peek(self : Router[R]) -> R {
  let st = self.history.peek()
  st.entries[st.index]
}

///|
/// Encode the active route as a URL / Deep Link string using the configured `RouteCodec`.
pub fn[R] Router::current_url(self : Router[R]) -> String {
  match self.codec {
    Some(c) => (c.encode)(self.current_peek())
    None => ""
  }
}

///|
/// Return whether `back()` can navigate to a previous history entry.
pub fn[R] Router::can_go_back(self : Router[R]) -> Bool {
  self.history.get().index > 0
}

///|
/// Return whether `forward()` can navigate to a next history entry.
pub fn[R] Router::can_go_forward(self : Router[R]) -> Bool {
  let st = self.history.get()
  st.index + 1 < st.entries.length()
}

///|
/// Return the number of entries in the navigation history stack.
pub fn[R] Router::history_len(self : Router[R]) -> Int32 {
  self.history.get().entries.length()
}

///|
/// Register a `before_each(from, to)` navigation guard.
pub fn[R] Router::before_each(
  self : Router[R],
  nav_guard : (R, R) -> GuardDecision[R],
) -> Unit {
  self.guards.push(nav_guard)
}

///|
fn[R] Router::resolve_guards(self : Router[R], from : R, to : R) -> R? {
  let mut target = to
  let mut hops = 0
  while hops < 8 {
    let mut redirected = false
    for g in self.guards {
      match g(from, target) {
        Allow => ()
        Deny => return None
        Redirect(next) => {
          target = next
          redirected = true
          break
        }
      }
    }
    if !redirected {
      return Some(target)
    }
    hops = hops + 1
  }
  None
}

///|
/// Push `route` onto the navigation stack (truncating any forward history).
/// Returns `true` if navigation succeeded, `false` if blocked by a guard.
pub fn[R : Eq] Router::push(self : Router[R], route : R) -> Bool {
  let st = self.history.peek()
  let from = st.entries[st.index]
  match self.resolve_guards(from, route) {
    None => false
    Some(resolved) => {
      let next_entries : Array[R] = []
      for i in 0..<=st.index {
        next_entries.push(st.entries[i])
      }
      next_entries.push(resolved)
      self.history.set({
        entries: next_entries,
        index: next_entries.length() - 1,
      })
      true
    }
  }
}

///|
/// Replace the current history entry with `route` without growing the stack.
pub fn[R : Eq] Router::replace(self : Router[R], route : R) -> Bool {
  let st = self.history.peek()
  let from = st.entries[st.index]
  match self.resolve_guards(from, route) {
    None => false
    Some(resolved) => {
      let next_entries = st.entries.copy()
      next_entries[st.index] = resolved
      self.history.set({ entries: next_entries, index: st.index, })
      true
    }
  }
}

///|
/// Navigate one step backward in history.
pub fn[R : Eq] Router::back(self : Router[R]) -> Bool {
  let st = self.history.peek()
  if st.index <= 0 {
    return false
  }
  let from = st.entries[st.index]
  let target = st.entries[st.index - 1]
  match self.resolve_guards(from, target) {
    None => false
    Some(_) => {
      self.history.set({ entries: st.entries, index: st.index - 1, })
      true
    }
  }
}

///|
/// Navigate one step forward in history.
pub fn[R : Eq] Router::forward(self : Router[R]) -> Bool {
  let st = self.history.peek()
  if st.index + 1 >= st.entries.length() {
    return false
  }
  let from = st.entries[st.index]
  let target = st.entries[st.index + 1]
  match self.resolve_guards(from, target) {
    None => false
    Some(_) => {
      self.history.set({ entries: st.entries, index: st.index + 1, })
      true
    }
  }
}

///|
/// Decode a Deep Link / URL string using the router's `RouteCodec` and push the route.
pub fn[R : Eq] Router::navigate_url(self : Router[R], url : String) -> Bool {
  match self.codec {
    Some(c) =>
      match (c.decode)(url) {
        Some(r) => self.push(r)
        None => false
      }
    None => false
  }
}

///|
/// Serialize the current route and history metadata as JSON (ready to expose via `ui_mcp` `app://router/current`).
pub fn[R : ToJson] Router::describe_current_json(self : Router[R]) -> String {
  let st = self.history.peek()
  let obj : Map[String, @json.Json] = Map([])
  obj["route"] = ToJson::to_json(st.entries[st.index])
  obj["url"] = @json.Json::string(self.current_url())
  obj["index"] = @json.Json::number(st.index.to_double())
  obj["history_len"] = @json.Json::number(st.entries.length().to_double())
  @json.Json::object(obj).stringify()
}

///|
/// Push `route` and return an inverse undo closure restoring the prior route
/// (for one-line integration with `ui_mcp`'s `AgentActionJournal`).
pub fn[R : Eq] Router::navigate_undoable(
  self : Router[R],
  route : R,
) -> (() -> Unit)? {
  let prev_state = self.history.peek()
  if self.push(route) {
    Some(fn() { self.history.set(prev_state) })
  } else {
    None
  }
}

///|
/// Stack navigation outlet: mounts the active route inside an isolated `ReactiveScope` and
/// swaps subtrees on route changes, optionally playing a Phase 13 exit transition.
pub fn[R : Eq] stack_outlet(
  router : Router[R],
  render~ : (R) -> @ui_dsl.Node,
  exit_transition? : @ui_protocol.Transition,
) -> @ui_dsl.Node {
  let host_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(host_id, @ui_protocol.NodeKind::Group)
  let captured_ctx = @ui_reactive.capture_context_snapshot()
  let current_route : Ref[R?] = Ref(None)
  let current_node : Ref[@ui_dsl.Node?] = Ref(None)
  let current_scope : Ref[@ui_reactive.ReactiveScope?] = Ref(None)
  let _ = @ui_reactive.use_effect(fn() {
    let next_route = router.current()
    if current_route.val == Some(next_route) {
      return
    }
    current_route.val = Some(next_route)
    let prev_node_opt = current_node.val
    let prev_scope_opt = current_scope.val
    let (next_node, next_scope) = @ui_reactive.with_scope(fn() {
      @ui_reactive.with_context_snapshot(captured_ctx, fn() {
        render(next_route)
      })
    })
    match (prev_node_opt, prev_scope_opt, exit_transition) {
      (Some(old_node), Some(old_scope), Some(tr)) => {
        @ui_protocol.emit_insert_child(host_id, next_node.id)
        @ui_reactive.mark_scope_exiting(old_scope)
        old_scope.pause()
        @ui_dsl.animate_exit(old_node, transition=tr)
        @ui_protocol.emit_remove_node(old_node.id)
        old_scope.dispose()
        @ui_reactive.finish_scope_exit(old_scope)
      }
      (Some(old_node), Some(old_scope), None) => {
        old_scope.dispose()
        @ui_protocol.emit_replace_subtree(host_id, old_node.id, next_node.id)
      }
      _ => @ui_protocol.emit_insert_child(host_id, next_node.id)
    }
    current_node.val = Some(next_node)
    current_scope.val = Some(next_scope)
  })
  @ui_reactive.on_cleanup(fn() {
    if current_scope.val is Some(sc) {
      sc.dispose()
      current_scope.val = None
    }
  })
  @ui_dsl.node_from_id(host_id)
}

///|
/// Master-detail nested outlet: keeps the enclosing layout mounted while swapping only the
/// matched child branch `B` whenever `match_branch(router.current())` changes.
pub fn[R, B : Eq] nested_outlet(
  router : Router[R],
  match_branch~ : (R) -> B?,
  render~ : (B) -> @ui_dsl.Node,
  fallback~ : () -> @ui_dsl.Node = fn() { @ui_dsl.group() },
) -> @ui_dsl.Node {
  let host_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(host_id, @ui_protocol.NodeKind::Group)
  let captured_ctx = @ui_reactive.capture_context_snapshot()
  let active_branch : Ref[B??] = Ref(None)
  let current_node : Ref[@ui_dsl.Node?] = Ref(None)
  let current_scope : Ref[@ui_reactive.ReactiveScope?] = Ref(None)
  let _ = @ui_reactive.use_effect(fn() {
    let matched = match_branch(router.current())
    if active_branch.val == Some(matched) {
      return
    }
    active_branch.val = Some(matched)
    if current_scope.val is Some(old_sc) {
      old_sc.dispose()
      current_scope.val = None
    }
    let (next_node, next_scope) = @ui_reactive.with_scope(fn() {
      @ui_reactive.with_context_snapshot(captured_ctx, fn() {
        match matched {
          Some(b) => render(b)
          None => fallback()
        }
      })
    })
    match current_node.val {
      Some(old_node) =>
        @ui_protocol.emit_replace_subtree(host_id, old_node.id, next_node.id)
      None => @ui_protocol.emit_insert_child(host_id, next_node.id)
    }
    current_node.val = Some(next_node)
    current_scope.val = Some(next_scope)
  })
  @ui_reactive.on_cleanup(fn() {
    if current_scope.val is Some(sc) {
      sc.dispose()
      current_scope.val = None
    }
  })
  @ui_dsl.node_from_id(host_id)
}

///|
/// Desktop multi-tab Keep-Alive workspace state with LRU eviction cap.
pub struct TabWorkspace[R] {
  tabs : @ui_reactive.Signal[Array[R]]
  active_index : @ui_reactive.Signal[Int32]
  max_kept_alive : Int32
  lru_order : Array[Int32]
}

///|
/// Create a `TabWorkspace[R]` initialized with `initial_tabs`.
pub fn[R] TabWorkspace::new(
  initial_tabs~ : Array[R] = [],
  max_kept_alive~ : Int32 = 16,
) -> TabWorkspace[R] {
  let lru : Array[Int32] = []
  for i in 0..<initial_tabs.length() {
    lru.push(i)
  }
  {
    tabs: @ui_reactive.use_signal(initial_tabs),
    active_index: @ui_reactive.use_signal(
      if initial_tabs.length() > 0 {
        0
      } else {
        -1
      },
    ),
    max_kept_alive: if max_kept_alive < 1 {
      1
    } else {
      max_kept_alive
    },
    lru_order: lru,
  }
}

///|
fn[R] TabWorkspace::touch_lru(self : TabWorkspace[R], idx : Int32) -> Unit {
  let kept : Array[Int32] = []
  for item in self.lru_order {
    if item != idx {
      kept.push(item)
    }
  }
  kept.push(idx)
  self.lru_order.clear()
  for item in kept {
    self.lru_order.push(item)
  }
}

///|
/// Open a new tab (or focus an existing equal tab) and enforce `max_kept_alive` LRU eviction.
pub fn[R : Eq] TabWorkspace::open_tab(
  self : TabWorkspace[R],
  route : R,
) -> Int32 {
  let cur = self.tabs.peek()
  for i in 0..<cur.length() {
    if cur[i] == route {
      self.active_index.set(i)
      self.touch_lru(i)
      return i
    }
  }
  let next = cur.copy()
  next.push(route)
  if next.length() > self.max_kept_alive {
    // Evict least-recently-used tab (index 0 in lru_order, skipping newly added).
    let evict_idx = if self.lru_order.length() > 0 {
      self.lru_order[0]
    } else {
      0
    }
    let trimmed : Array[R] = []
    for i in 0..<next.length() {
      if i != evict_idx {
        trimmed.push(next[i])
      }
    }
    self.lru_order.clear()
    for i in 0..<trimmed.length() {
      self.lru_order.push(i)
    }
    @ui_reactive.batch(fn() {
      self.tabs.set(trimmed)
      self.active_index.set(trimmed.length() - 1)
    })
    return trimmed.length() - 1
  }
  let new_idx = next.length() - 1
  self.touch_lru(new_idx)
  @ui_reactive.batch(fn() {
    self.tabs.set(next)
    self.active_index.set(new_idx)
  })
  new_idx
}

///|
/// Activate an existing tab by index.
pub fn[R] TabWorkspace::activate_tab(
  self : TabWorkspace[R],
  index : Int32,
) -> Bool {
  let len = self.tabs.peek().length()
  if index < 0 || index >= len {
    return false
  }
  self.touch_lru(index)
  self.active_index.set(index)
  true
}

///|
/// Close a tab by index, adjusting `active_index` to a valid neighbor.
pub fn[R : Eq] TabWorkspace::close_tab(
  self : TabWorkspace[R],
  index : Int32,
) -> Bool {
  let cur = self.tabs.peek()
  if index < 0 || index >= cur.length() {
    return false
  }
  let next : Array[R] = []
  for i in 0..<cur.length() {
    if i != index {
      next.push(cur[i])
    }
  }
  let prev_active = self.active_index.peek()
  let next_active = if next.length() == 0 {
    -1
  } else if prev_active >= next.length() {
    next.length() - 1
  } else {
    prev_active
  }
  @ui_reactive.batch(fn() {
    self.tabs.set(next)
    self.active_index.set(next_active)
  })
  true
}

///|
/// Return the currently active tab's route, if any.
pub fn[R] TabWorkspace::active_route(self : TabWorkspace[R]) -> R? {
  let list = self.tabs.get()
  let idx = self.active_index.get()
  if idx >= 0 && idx < list.length() {
    Some(list[idx])
  } else {
    None
  }
}

///|
/// Render a `TabWorkspace[R]` where every open tab is mounted inside `@ui_dsl.keep_alive`
/// (preserving `scroll_y` and local state with `DisplayMode::None` + paused `ReactiveScope` when inactive).
pub fn[R, K : Eq + Hash] workspace_tab_outlet(
  workspace : TabWorkspace[R],
  key~ : (R) -> K,
  render~ : (R) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  @ui_dsl.for_each(fn() { workspace.tabs.get() }, key~, fn(tab_route) {
    let tab_key = key(tab_route)
    @ui_dsl.keep_alive(
      fn() {
        match workspace.active_route() {
          Some(active) => key(active) == tab_key
          None => false
        }
      },
      fn() { render(tab_route) },
    )
  })
}
