///|
/// Decision returned by a `before_each` or `before_each_async` navigation guard.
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
/// Type-erased navigation handle automatically provided by `provide_router`, allowing generic
/// components (toolbars, breadcrumbs, back/forward buttons) to interact with the active router
/// without knowing the concrete route enum `R`.
pub struct RouterNavigationHandle {
  current_url : () -> String
  navigate_url : (String) -> Bool
  back : () -> Bool
  forward : () -> Bool
  can_go_back : () -> Bool
  can_go_forward : () -> Bool
}

///|
let nav_handle_ctx : @ui_reactive.Context[RouterNavigationHandle?] = @ui_reactive.create_context(
  None,
)

///|
/// Strongly-typed context token for sharing a `Router[R]` across a component subtree via
/// `provide_router` and `use_router`.
struct RouterContext[R] {
  ctx : @ui_reactive.Context[Router[R]?]
}

///|
/// Create a typed `RouterContext[R]` token (typically defined once at module scope per app route enum).
pub fn[R] create_router_context() -> RouterContext[R] {
  { ctx: @ui_reactive.create_context(None), }
}

///|
/// Provide `router` to all descendants built inside `render` (also installing the type-erased
/// `RouterNavigationHandle` for `use_navigation()`).
pub fn[R : Eq, T] provide_router(
  router_ctx : RouterContext[R],
  router : Router[R],
  render : () -> T,
) -> T {
  let handle : RouterNavigationHandle = {
    current_url: fn() { router.current_url() },
    navigate_url: fn(url) { router.navigate_url(url) },
    back: fn() { router.back() },
    forward: fn() { router.forward() },
    can_go_back: fn() { router.can_go_back() },
    can_go_forward: fn() { router.can_go_forward() },
  }
  @ui_reactive.provide(router_ctx.ctx, Some(router), fn() {
    @ui_reactive.provide(nav_handle_ctx, Some(handle), render)
  })
}

///|
/// Read the nearest provided `Router[R]` from `router_ctx`.
pub fn[R] use_router(router_ctx : RouterContext[R]) -> Router[R]? {
  @ui_reactive.use_context(router_ctx.ctx)
}

///|
/// Read the type-erased `RouterNavigationHandle` installed by the nearest `provide_router`.
pub fn use_navigation() -> RouterNavigationHandle? {
  @ui_reactive.use_context(nav_handle_ctx)
}

///|
/// Register a component-scoped `before_leave(from, to) -> Bool` guard on the nearest
/// provided `Router[R]` from `router_ctx`. Automatically unregisters when the enclosing
/// `ReactiveScope` disposes.
pub fn[R] use_before_leave(
  router_ctx : RouterContext[R],
  nav_guard : (R, R) -> Bool,
) -> Unit {
  if use_router(router_ctx) is Some(router) {
    router.before_leave(nav_guard)
  }
}

///|
/// Strongly-typed ADT desktop router with HMR-retained history stack (via `HostStateStore`
/// slot `"__kaguya_router__"`), Vue Router-grade sync/async navigation guards
/// (`before_leave`, `before_each` / `on_before_each`, per-route `before_enter`,
/// `before_resolve`, `after_each` / `on_after_each`, `on_error`), history cap, Deep Link URL
/// codec, and MCP helpers.
pub struct Router[R] {
  priv history : @ui_reactive.Signal[RouterHistoryState[R]]
  codec : RouteCodec[R]?
  guards : Array[(R, R) -> GuardDecision[R]]
  priv indexed_before_guards : Array[(UInt32, (R, R) -> GuardDecision[R])]
  priv enter_guards : Array[(UInt32, (R) -> Bool, (R, R) -> GuardDecision[R])]
  priv resolve_guards_list : Array[(UInt32, (R, R) -> GuardDecision[R])]
  priv leave_guards : Array[(UInt32, (R, R) -> Bool)]
  priv async_guards : Array[(R, R, (GuardDecision[R]) -> Unit) -> Unit]
  priv after_hooks : Array[(R, R) -> Unit]
  priv indexed_after_hooks : Array[(UInt32, (R, R) -> Unit)]
  priv error_hooks : Array[(UInt32, (R, R, String) -> Unit)]
  priv mut next_guard_id : UInt32
  priv max_history : Int32
}

///|
/// Construct a `Router[R]` whose history stack survives Dev HMR under `"__kaguya_router__"`.
pub fn[R : ToJson + @json.FromJson] Router::new(
  initial : R,
  codec? : RouteCodec[R],
  store_key~ : String = "history",
  max_history~ : Int32 = 128,
) -> Router[R] {
  let history = @ui_reactive.with_instance_path("__kaguya_router__", fn() {
    @ui_reactive.use_state(store_key, RouterHistoryState::{
      entries: [initial],
      index: 0,
    })
  })
  let cap = if max_history < 2 { 2 } else { max_history }
  {
    history,
    codec,
    guards: [],
    indexed_before_guards: [],
    enter_guards: [],
    resolve_guards_list: [],
    leave_guards: [],
    async_guards: [],
    after_hooks: [],
    indexed_after_hooks: [],
    error_hooks: [],
    next_guard_id: 1U,
    max_history: cap,
  }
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
/// Register a synchronous `before_each(from, to)` navigation guard.
pub fn[R] Router::before_each(
  self : Router[R],
  nav_guard : (R, R) -> GuardDecision[R],
) -> Unit {
  self.guards.push(nav_guard)
}

///|
/// Register a removable synchronous `before_each(from, to)` navigation guard.
/// Call the returned closure to unregister the guard (idempotent).
pub fn[R] Router::on_before_each(
  self : Router[R],
  nav_guard : (R, R) -> GuardDecision[R],
) -> () -> Unit {
  let id = self.next_guard_id
  self.next_guard_id = id + 1U
  self.indexed_before_guards.push((id, nav_guard))
  fn() {
    let kept : Array[(UInt32, (R, R) -> GuardDecision[R])] = []
    for item in self.indexed_before_guards {
      if item.0 != id {
        kept.push(item)
      }
    }
    self.indexed_before_guards.clear()
    for item in kept {
      self.indexed_before_guards.push(item)
    }
  }
}

///|
/// Register a per-route `before_enter(from, to)` guard that runs only when `predicate(to)`
/// matches the target route (analogous to Vue Router route-level `beforeEnter`).
/// Call the returned closure to unregister the guard (idempotent).
pub fn[R] Router::before_enter(
  self : Router[R],
  predicate : (R) -> Bool,
  nav_guard : (R, R) -> GuardDecision[R],
) -> () -> Unit {
  let id = self.next_guard_id
  self.next_guard_id = id + 1U
  self.enter_guards.push((id, predicate, nav_guard))
  fn() {
    let kept : Array[(UInt32, (R) -> Bool, (R, R) -> GuardDecision[R])] = []
    for item in self.enter_guards {
      if item.0 != id {
        kept.push(item)
      }
    }
    self.enter_guards.clear()
    for item in kept {
      self.enter_guards.push(item)
    }
  }
}

///|
/// Register a global `before_resolve(from, to)` guard that runs AFTER all `before_leave`,
/// `before_each`, `before_enter`, and `before_each_async` guards pass, right before committing
/// navigation (analogous to Vue Router `router.beforeResolve`).
/// Call the returned closure to unregister the guard (idempotent).
pub fn[R] Router::before_resolve(
  self : Router[R],
  nav_guard : (R, R) -> GuardDecision[R],
) -> () -> Unit {
  let id = self.next_guard_id
  self.next_guard_id = id + 1U
  self.resolve_guards_list.push((id, nav_guard))
  fn() {
    let kept : Array[(UInt32, (R, R) -> GuardDecision[R])] = []
    for item in self.resolve_guards_list {
      if item.0 != id {
        kept.push(item)
      }
    }
    self.resolve_guards_list.clear()
    for item in kept {
      self.resolve_guards_list.push(item)
    }
  }
}

///|
/// Register an asynchronous `before_each_async(from, to, resolve)` navigation guard executed
/// by `push_async`. During execution, `@ui_protocol.begin_async_task` / `end_async_task` keeps
/// `HeadlessApp --settle` synchronized.
pub fn[R] Router::before_each_async(
  self : Router[R],
  nav_guard : (R, R, (GuardDecision[R]) -> Unit) -> Unit,
) -> Unit {
  self.async_guards.push(nav_guard)
}

///|
/// Register a component-scoped `before_leave(from, to) -> Bool` guard that automatically
/// unregisters when the enclosing `ReactiveScope` disposes (ideal for unsaved-form checks via
/// `ui_form.is_dirty()`). Returning `false` cancels the navigation.
pub fn[R] Router::before_leave(
  self : Router[R],
  nav_guard : (R, R) -> Bool,
) -> Unit {
  let id = self.next_guard_id
  self.next_guard_id = id + 1U
  self.leave_guards.push((id, nav_guard))
  @ui_reactive.on_cleanup(fn() {
    let kept : Array[(UInt32, (R, R) -> Bool)] = []
    for item in self.leave_guards {
      if item.0 != id {
        kept.push(item)
      }
    }
    self.leave_guards.clear()
    for item in kept {
      self.leave_guards.push(item)
    }
  })
}

///|
/// Register an `after_each(from, to)` post-navigation hook (window title sync, breadcrumbs,
/// analytics).
pub fn[R] Router::after_each(self : Router[R], hook : (R, R) -> Unit) -> Unit {
  self.after_hooks.push(hook)
}

///|
/// Register a removable `after_each(from, to)` post-navigation hook.
/// Call the returned closure to unregister the hook (idempotent).
pub fn[R] Router::on_after_each(
  self : Router[R],
  hook : (R, R) -> Unit,
) -> () -> Unit {
  let id = self.next_guard_id
  self.next_guard_id = id + 1U
  self.indexed_after_hooks.push((id, hook))
  fn() {
    let kept : Array[(UInt32, (R, R) -> Unit)] = []
    for item in self.indexed_after_hooks {
      if item.0 != id {
        kept.push(item)
      }
    }
    self.indexed_after_hooks.clear()
    for item in kept {
      self.indexed_after_hooks.push(item)
    }
  }
}

///|
/// Register a navigation error / denial listener `hook(from, to, reason)`.
/// Invoked whenever navigation is denied by `before_leave`, `before_each`, `before_enter`,
/// `before_each_async`, `before_resolve`, or aborted due to exceeding the redirect hop limit.
/// Call the returned closure to unregister the hook (idempotent).
pub fn[R] Router::on_error(
  self : Router[R],
  hook : (R, R, String) -> Unit,
) -> () -> Unit {
  let id = self.next_guard_id
  self.next_guard_id = id + 1U
  self.error_hooks.push((id, hook))
  fn() {
    let kept : Array[(UInt32, (R, R, String) -> Unit)] = []
    for item in self.error_hooks {
      if item.0 != id {
        kept.push(item)
      }
    }
    self.error_hooks.clear()
    for item in kept {
      self.error_hooks.push(item)
    }
  }
}

///|
fn[R] Router::notify_after_each(self : Router[R], from : R, to : R) -> Unit {
  let hooks = self.after_hooks.copy()
  for h in hooks {
    h(from, to)
  }
  let indexed = self.indexed_after_hooks.copy()
  for item in indexed {
    (item.1)(from, to)
  }
}

///|
fn[R] Router::notify_error(
  self : Router[R],
  from : R,
  to : R,
  reason : String,
) -> Unit {
  let hooks = self.error_hooks.copy()
  for item in hooks {
    (item.1)(from, to, reason)
  }
}

///|
fn[R] Router::check_leave_guards(self : Router[R], from : R, to : R) -> Bool {
  let snapshot = self.leave_guards.copy()
  for item in snapshot {
    if !(item.1)(from, to) {
      return false
    }
  }
  true
}

///|
/// Run `before_each`, removable `on_before_each`, and per-route `before_enter` guards in a
/// redirect loop starting at `start_hops`. Returns `Some((resolved_target, final_hops))` when
/// all pre-resolve guards allow, or `None` after firing `on_error` on denial/redirect limit.
fn[R] Router::resolve_pre_async_guards(
  self : Router[R],
  from : R,
  to : R,
  start_hops : Int32,
) -> (R, Int32)? {
  let mut target = to
  let mut hops = start_hops
  while hops < 8 {
    let mut redirected = false
    for g in self.guards.copy() {
      match g(from, target) {
        Allow => ()
        Deny => {
          self.notify_error(from, target, "before_each")
          return None
        }
        Redirect(next) => {
          target = next
          redirected = true
          break
        }
      }
    }
    if redirected {
      hops = hops + 1
      continue
    }
    for item in self.indexed_before_guards.copy() {
      match (item.1)(from, target) {
        Allow => ()
        Deny => {
          self.notify_error(from, target, "before_each")
          return None
        }
        Redirect(next) => {
          target = next
          redirected = true
          break
        }
      }
    }
    if redirected {
      hops = hops + 1
      continue
    }
    for item in self.enter_guards.copy() {
      if (item.1)(target) {
        match (item.2)(from, target) {
          Allow => ()
          Deny => {
            self.notify_error(from, target, "before_enter")
            return None
          }
          Redirect(next) => {
            target = next
            redirected = true
            break
          }
        }
      }
    }
    if !redirected {
      return Some((target, hops))
    }
    hops = hops + 1
  }
  self.notify_error(from, target, "redirect_limit")
  None
}

///|
fn[R] Router::run_before_resolve(
  self : Router[R],
  from : R,
  target : R,
) -> GuardDecision[R] {
  for item in self.resolve_guards_list.copy() {
    match (item.1)(from, target) {
      Allow => ()
      Deny => return Deny
      Redirect(next) => return Redirect(next)
    }
  }
  Allow
}

///|
fn[R] Router::resolve_guards(self : Router[R], from : R, to : R) -> R? {
  if !self.check_leave_guards(from, to) {
    self.notify_error(from, to, "before_leave")
    return None
  }
  let mut target = to
  let mut hops = 0
  while hops < 8 {
    match self.resolve_pre_async_guards(from, target, hops) {
      None => return None
      Some((pre_target, pre_hops)) => {
        target = pre_target
        hops = pre_hops
      }
    }
    match self.run_before_resolve(from, target) {
      Allow => return Some(target)
      Deny => {
        self.notify_error(from, target, "before_resolve")
        return None
      }
      Redirect(next) => {
        target = next
        hops = hops + 1
      }
    }
  }
  self.notify_error(from, target, "redirect_limit")
  None
}

///|
fn[R : Eq] Router::commit_push(
  self : Router[R],
  from : R,
  resolved : R,
) -> Unit {
  let st = self.history.peek()
  let next_entries : Array[R] = []
  for i in 0..<=st.index {
    next_entries.push(st.entries[i])
  }
  next_entries.push(resolved)
  while next_entries.length() > self.max_history {
    let _ = next_entries.remove(0)
  }
  self.history.set({ entries: next_entries, index: next_entries.length() - 1, })
  self.notify_after_each(from, resolved)
}

///|
/// Push `route` onto the navigation stack (truncating any forward history and enforcing
/// `max_history`). Returns `true` if navigation succeeded, `false` if blocked by a guard.
pub fn[R : Eq] Router::push(self : Router[R], route : R) -> Bool {
  let st = self.history.peek()
  let from = st.entries[st.index]
  match self.resolve_guards(from, route) {
    None => false
    Some(resolved) => {
      self.commit_push(from, resolved)
      true
    }
  }
}

///|
/// Push `route` asynchronously, running `before_leave`, synchronous `before_each`,
/// `before_enter`, all registered `before_each_async`, and `before_resolve` guards while
/// bracketing flight time with `@ui_protocol.begin_async_task` / `end_async_task`.
pub fn[R : Eq] Router::push_async(
  self : Router[R],
  route : R,
  on_complete? : (Bool) -> Unit,
) -> Unit {
  @ui_protocol.begin_async_task()
  let finish = fn(ok : Bool) {
    @ui_protocol.end_async_task()
    if on_complete is Some(cb) {
      cb(ok)
    }
  }
  let st = self.history.peek()
  let from = st.entries[st.index]
  if !self.check_leave_guards(from, route) {
    self.notify_error(from, route, "before_leave")
    finish(false)
    return
  }
  let guards_snapshot = self.async_guards.copy()
  if guards_snapshot.is_empty() {
    match self.resolve_guards(from, route) {
      None => finish(false)
      Some(resolved) => {
        self.commit_push(from, resolved)
        finish(true)
      }
    }
    return
  }
  match self.resolve_pre_async_guards(from, route, 0) {
    None => finish(false)
    Some((sync_target, start_hops)) => {
      fn run_step(
        router : Router[R],
        from_r : R,
        target : R,
        guard_idx : Int32,
        hops : Int32,
        guards : Array[(R, R, (GuardDecision[R]) -> Unit) -> Unit],
        done : (Bool) -> Unit,
      ) -> Unit {
        if hops >= 8 {
          router.notify_error(from_r, target, "redirect_limit")
          done(false)
          return
        }
        if guard_idx >= guards.length() {
          match router.run_before_resolve(from_r, target) {
            Allow => {
              router.commit_push(from_r, target)
              done(true)
            }
            Deny => {
              router.notify_error(from_r, target, "before_resolve")
              done(false)
            }
            Redirect(next_target) =>
              match
                router.resolve_pre_async_guards(from_r, next_target, hops + 1) {
                None => done(false)
                Some((re_resolved, next_hops)) =>
                  run_step(
                    router, from_r, re_resolved, 0, next_hops, guards, done,
                  )
              }
          }
          return
        }
        let settled = Ref(false)
        guards[guard_idx](from_r, target, fn(decision) {
          if settled.val {
            return
          }
          settled.val = true
          match decision {
            Allow =>
              run_step(
                router,
                from_r,
                target,
                guard_idx + 1,
                hops,
                guards,
                done,
              )
            Deny => {
              router.notify_error(from_r, target, "before_each_async")
              done(false)
            }
            Redirect(next_target) =>
              match
                router.resolve_pre_async_guards(from_r, next_target, hops + 1) {
                None => done(false)
                Some((re_resolved, next_hops)) =>
                  run_step(
                    router, from_r, re_resolved, 0, next_hops, guards, done,
                  )
              }
          }
        })
      }

      run_step(self, from, sync_target, 0, start_hops, guards_snapshot, finish)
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
      self.notify_after_each(from, resolved)
      true
    }
  }
}

///|
/// Navigate one step backward in history. Honors `GuardDecision::Redirect(resolved)` by landing
/// on `resolved` instead of silently ignoring the redirect target.
pub fn[R : Eq] Router::back(self : Router[R]) -> Bool {
  let st = self.history.peek()
  if st.index <= 0 {
    return false
  }
  let from = st.entries[st.index]
  let target = st.entries[st.index - 1]
  match self.resolve_guards(from, target) {
    None => false
    Some(resolved) => {
      if resolved == target {
        self.history.set({ entries: st.entries, index: st.index - 1, })
      } else {
        let next_entries = st.entries.copy()
        next_entries[st.index - 1] = resolved
        self.history.set({ entries: next_entries, index: st.index - 1, })
      }
      self.notify_after_each(from, resolved)
      true
    }
  }
}

///|
/// Navigate one step forward in history. Honors `GuardDecision::Redirect(resolved)`.
pub fn[R : Eq] Router::forward(self : Router[R]) -> Bool {
  let st = self.history.peek()
  if st.index + 1 >= st.entries.length() {
    return false
  }
  let from = st.entries[st.index]
  let target = st.entries[st.index + 1]
  match self.resolve_guards(from, target) {
    None => false
    Some(resolved) => {
      if resolved == target {
        self.history.set({ entries: st.entries, index: st.index + 1, })
      } else {
        let next_entries = st.entries.copy()
        next_entries[st.index + 1] = resolved
        self.history.set({ entries: next_entries, index: st.index + 1, })
      }
      self.notify_after_each(from, resolved)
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
/// Export the complete navigation history stack as JSON for persistence across app restarts.
pub fn[R : ToJson] Router::export_history_json(self : Router[R]) -> String {
  ToJson::to_json(self.history.peek()).stringify()
}

///|
/// Restore a previously exported history stack from JSON (returns `true` if valid and applied).
pub fn[R : Eq + @json.FromJson] Router::import_history_json(
  self : Router[R],
  raw : String,
) -> Bool {
  try {
    let parsed = @json.parse(raw)
    let restored : RouterHistoryState[R] = @json.from_json(parsed)
    if restored.entries.is_empty() ||
      restored.index < 0 ||
      restored.index >= restored.entries.length() {
      return false
    }
    self.history.set(restored)
    true
  } catch {
    _ => false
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
/// Declarative navigation link with automatic active-state styling, 120Hz hover/active
/// transitions, and reactive `A11Y_STATE_SELECTED` accessibility semantics.
pub fn[R : Eq] router_link(
  router : Router[R],
  to~ : R,
  label~ : String,
  active_style? : @ui_dsl.Style,
  style? : @ui_dsl.Style,
  is_active_fn? : (R, R) -> Bool,
  test_id? : String,
) -> @ui_dsl.Node {
  let pressed = @ui_reactive.use_signal(false)
  let check_active = fn() {
    let cur = router.current()
    match is_active_fn {
      Some(f) => f(cur, to)
      None => cur == to
    }
  }
  let transparent = @ui_protocol.Color::rgba(0, 0, 0, 0.0)
  let default_active = @ui_dsl.Style::of([
    @ui_dsl.bg_dyn(fn() {
      let c = @ui_dsl.use_theme().accent_primary
      { ..c, a: b'\x22', }
    }),
    @ui_dsl.border_dyn(fn() {
      let c = @ui_dsl.use_theme().accent_primary
      ((1.0 : Float), { ..c, a: b'\x88', })
    }),
  ])
  let effective_active = match active_style {
    Some(s) => s
    None => default_active
  }
  let base_style = @ui_dsl.Style::of([
    @ui_dsl.pad_xy(10.0, 6.0),
    @ui_dsl.radius(6.0),
    @ui_dsl.align(@ui_protocol.Align::Center),
    @ui_dsl.animate(
      @ui_protocol.Transition::Tween(
        duration_ms=160.0,
        easing=@ui_protocol.Easing::EaseOut,
      ),
    ),
    @ui_dsl.bg_dyn(fn() {
      let t = @ui_dsl.use_theme()
      if pressed.get() {
        t.bg_surface_secondary
      } else {
        transparent
      }
    }),
    @ui_dsl.border(1.0, transparent),
    @ui_dsl.when(check_active, effective_active),
  ])
  let final_style = match style {
    Some(extra) => base_style.concat(extra)
    None => base_style
  }
  let label_node = @ui_dsl.text(
    label,
    size=13.5,
    weight=@ui_protocol.FontWeight::Medium,
  )
  @ui_dsl.bind_text_style(label_node, fn() {
    let t = @ui_dsl.use_theme()
    let active = check_active()
    {
      font_size: 13.5,
      weight: if active {
        @ui_protocol.FontWeight::SemiBold
      } else {
        @ui_protocol.FontWeight::Medium
      },
      color: if active {
        t.accent_primary
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  let link_node = @ui_dsl.row(style=final_style, test_id?, children=[label_node])
  let _ = @ui_reactive.use_effect(fn() {
    let state_bits = if check_active() {
      @ui_protocol.A11Y_STATE_FOCUSABLE | @ui_protocol.A11Y_STATE_SELECTED
    } else {
      @ui_protocol.A11Y_STATE_FOCUSABLE
    }
    @ui_protocol.emit_set_semantics(link_node.id, {
      role: Some(@ui_protocol.A11yRole::Link),
      label: Some(label),
      value: None,
      description: None,
      state_bits: Some(state_bits),
    })
  })
  let down_hid = @ui_protocol.register_handler(fn(_) { pressed.set(true) })
  let up_hid = @ui_protocol.register_handler(fn(_) { pressed.set(false) })
  let click_hid = @ui_protocol.register_handler(fn(_) {
    let _ = router.push(to)
  })
  @ui_protocol.emit_bind_event(
    link_node.id,
    @ui_protocol.EventKind::PointerDown,
    down_hid,
  )
  @ui_protocol.emit_bind_event(
    link_node.id,
    @ui_protocol.EventKind::PointerUp,
    up_hid,
  )
  @ui_protocol.emit_bind_event(
    link_node.id,
    @ui_protocol.EventKind::Click,
    click_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(down_hid)
    @ui_protocol.unregister_handler(up_hid)
    @ui_protocol.unregister_handler(click_hid)
  })
  link_node
}

///|
/// Stack navigation outlet: mounts the active route inside an isolated `ReactiveScope` and
/// swaps subtrees on route changes, properly deferring node removal & scope disposal through
/// `@ui_dsl.schedule_exit_transition` when `exit_transition` is set.
pub fn[R : Eq] stack_outlet(
  router : Router[R],
  render~ : (R) -> @ui_dsl.Node,
  enter_transition? : @ui_protocol.Transition,
  enter_tx~ : Float = 0.0,
  enter_ty~ : Float = 8.0,
  exit_transition? : @ui_protocol.Transition,
) -> @ui_dsl.Node {
  let host_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(host_id, @ui_protocol.NodeKind::Box)
  @ui_protocol.emit_set_layout(host_id, {
    ..@ui_protocol.LayoutStyle::empty(),
    position: Some(@ui_protocol.PositionMode::Relative),
    width: Some(@ui_protocol.Size::Fill),
    height: Some(@ui_protocol.Size::Fill),
    flex_grow: Some(1.0),
    min_width: Some(@ui_protocol.Size::Px(0.0)),
    min_height: Some(@ui_protocol.Size::Px(0.0)),
  })
  @ui_protocol.emit_set_visual(host_id, {
    ..@ui_protocol.VisualStyle::empty(),
    clip_overflow: Some(true),
  })
  let has_transitions = enter_transition is Some(_) ||
    exit_transition is Some(_)
  let captured_ctx = @ui_reactive.capture_context_snapshot()
  let current_route : Ref[R?] = Ref(None)
  let current_node : Ref[@ui_dsl.Node?] = Ref(None)
  let current_scope : Ref[@ui_reactive.ReactiveScope?] = Ref(None)
  let _ = @ui_reactive.use_effect(fn() {
    let next_route = router.current()
    if current_route.val == Some(next_route) {
      return
    }
    let is_first_mount = current_route.val is None
    current_route.val = Some(next_route)
    let prev_node_opt = current_node.val
    let prev_scope_opt = current_scope.val
    let (next_node, next_scope) = @ui_reactive.with_scope(fn() {
      @ui_reactive.with_context_snapshot(captured_ctx, fn() {
        let inner = render(next_route)
        if has_transitions {
          @ui_dsl.column(
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Fill,
            flex_grow=1.0,
            min_width=@ui_protocol.Size::Px(0.0),
            min_height=@ui_protocol.Size::Px(0.0),
            children=[inner],
          )
        } else {
          inner
        }
      })
    })
    match (prev_node_opt, prev_scope_opt, exit_transition) {
      (Some(old_node), Some(old_scope), Some(tr)) => {
        // Detach exiting subtree out of normal flex flow so the incoming page mounts
        // immediately at (0, 0) filling 100% of the viewport without any top gap.
        @ui_protocol.emit_set_layout(old_node.id, {
          ..@ui_protocol.LayoutStyle::empty(),
          position: Some(@ui_protocol.PositionMode::Absolute),
          top: Some(0.0),
          left: Some(0.0),
          right: Some(0.0),
          bottom: Some(0.0),
          width: Some(@ui_protocol.Size::Fill),
          height: Some(@ui_protocol.Size::Fill),
        })
        @ui_protocol.emit_set_visual(old_node.id, {
          ..@ui_protocol.VisualStyle::empty(),
          pointer_events_none: Some(true),
        })
        @ui_protocol.emit_insert_child(host_id, next_node.id)
        @ui_dsl.schedule_exit_transition(old_node, old_scope, tr, to_ty=-6.0)
      }
      (Some(old_node), Some(old_scope), None) => {
        old_scope.dispose()
        @ui_protocol.emit_replace_subtree(host_id, old_node.id, next_node.id)
      }
      _ => @ui_protocol.emit_insert_child(host_id, next_node.id)
    }
    if !is_first_mount && enter_transition is Some(etr) {
      @ui_dsl.animate_enter(
        next_node,
        from_opacity=0.0,
        from_tx=enter_tx,
        from_ty=enter_ty,
        transition=etr,
      )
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
/// Axis for order-driven directional cross-slide transitions in `keyed_outlet` / `nested_outlet`.
#derive(Eq, Debug)
pub(all) enum SlideAxis {
  Horizontal
  Vertical
}

///|
/// Master-detail nested outlet: keeps the enclosing layout mounted while swapping only the
/// matched child branch `B` whenever `match_branch(router.current())` changes.
/// Supports optional enter/exit transitions (detaching the exiting subtree to absolute positioning
/// and deferring scope disposal through `@ui_dsl.schedule_exit_transition`) and optional
/// directional horizontal or vertical slide transitions via `order` + `slide_axis` + `slide_distance`.
pub fn[R, B : Eq] nested_outlet(
  router : Router[R],
  match_branch~ : (R) -> B?,
  render~ : (B) -> @ui_dsl.Node,
  fallback~ : () -> @ui_dsl.Node = fn() { @ui_dsl.group() },
  enter_transition? : @ui_protocol.Transition,
  enter_tx~ : Float = 0.0,
  enter_ty~ : Float = 0.0,
  exit_transition? : @ui_protocol.Transition,
  exit_tx~ : Float = 0.0,
  exit_ty~ : Float = 0.0,
  order? : (B) -> Int32,
  slide_axis~ : SlideAxis = SlideAxis::Horizontal,
  slide_distance~ : Float = 48.0,
) -> @ui_dsl.Node {
  let host_id = @ui_protocol.alloc_node_id()
  let has_transitions = enter_transition is Some(_) ||
    exit_transition is Some(_)
  if has_transitions {
    @ui_protocol.emit_create_node(host_id, @ui_protocol.NodeKind::Box)
    @ui_protocol.emit_set_layout(host_id, {
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Relative),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
      flex_grow: Some(1.0),
      min_width: Some(@ui_protocol.Size::Px(0.0)),
      min_height: Some(@ui_protocol.Size::Px(0.0)),
    })
    @ui_protocol.emit_set_visual(host_id, {
      ..@ui_protocol.VisualStyle::empty(),
      clip_overflow: Some(true),
    })
  } else {
    @ui_protocol.emit_create_node(host_id, @ui_protocol.NodeKind::Group)
  }
  let captured_ctx = @ui_reactive.capture_context_snapshot()
  let active_branch : Ref[B??] = Ref(None)
  let current_node : Ref[@ui_dsl.Node?] = Ref(None)
  let current_scope : Ref[@ui_reactive.ReactiveScope?] = Ref(None)
  let _ = @ui_reactive.use_effect(fn() {
    let matched = match_branch(router.current())
    if active_branch.val == Some(matched) {
      return
    }
    let prev_branch_opt = active_branch.val
    let is_first_mount = prev_branch_opt is None
    active_branch.val = Some(matched)
    let (eff_enter_tx, eff_enter_ty, eff_exit_tx, eff_exit_ty) : (
      Float,
      Float,
      Float,
      Float,
    ) = match (order, prev_branch_opt, matched) {
      (Some(rank_fn), Some(Some(prev_b)), Some(next_b)) => {
        let prev_rank = rank_fn(prev_b)
        let next_rank = rank_fn(next_b)
        if next_rank > prev_rank {
          match slide_axis {
            Horizontal =>
              // Moving forward left-to-right: outgoing exits LEFT, incoming enters from RIGHT.
              (slide_distance, 0.0, -slide_distance, 0.0)
            Vertical =>
              // Moving forward top-to-bottom: outgoing exits UP, incoming enters from BELOW.
              (0.0, slide_distance, 0.0, -slide_distance)
          }
        } else if next_rank < prev_rank {
          match slide_axis {
            Horizontal =>
              // Moving backward right-to-left: outgoing exits RIGHT, incoming enters from LEFT.
              (-slide_distance, 0.0, slide_distance, 0.0)
            Vertical =>
              // Moving backward bottom-to-top: outgoing exits DOWN, incoming enters from ABOVE.
              (0.0, -slide_distance, 0.0, slide_distance)
          }
        } else {
          (enter_tx, enter_ty, exit_tx, exit_ty)
        }
      }
      _ => (enter_tx, enter_ty, exit_tx, exit_ty)
    }
    let prev_node_opt = current_node.val
    let prev_scope_opt = current_scope.val
    let (next_node, next_scope) = @ui_reactive.with_scope(fn() {
      @ui_reactive.with_context_snapshot(captured_ctx, fn() {
        let inner = match matched {
          Some(b) => render(b)
          None => fallback()
        }
        // Always wrap inside a real Box when transitions are enabled so enter/exit
        // transform, opacity, and Absolute exit detachment work even when `render`
        // returns a transparent `NodeKind::Group` (e.g. `@ui_dsl.show(...)`).
        if has_transitions {
          @ui_dsl.column(
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Fill,
            flex_grow=1.0,
            min_width=@ui_protocol.Size::Px(0.0),
            min_height=@ui_protocol.Size::Px(0.0),
            children=[inner],
          )
        } else {
          inner
        }
      })
    })
    match (prev_node_opt, prev_scope_opt, exit_transition) {
      (Some(old_node), Some(old_scope), Some(tr)) => {
        @ui_protocol.emit_set_layout(old_node.id, {
          ..@ui_protocol.LayoutStyle::empty(),
          position: Some(@ui_protocol.PositionMode::Absolute),
          top: Some(0.0),
          left: Some(0.0),
          right: Some(0.0),
          bottom: Some(0.0),
          width: Some(@ui_protocol.Size::Fill),
          height: Some(@ui_protocol.Size::Fill),
        })
        @ui_protocol.emit_set_visual(old_node.id, {
          ..@ui_protocol.VisualStyle::empty(),
          pointer_events_none: Some(true),
        })
        @ui_protocol.emit_insert_child(host_id, next_node.id)
        @ui_dsl.schedule_exit_transition(
          old_node,
          old_scope,
          tr,
          to_opacity=0.0,
          to_tx=eff_exit_tx,
          to_ty=eff_exit_ty,
        )
      }
      (Some(old_node), Some(old_scope), None) => {
        old_scope.dispose()
        @ui_protocol.emit_replace_subtree(host_id, old_node.id, next_node.id)
      }
      _ => @ui_protocol.emit_insert_child(host_id, next_node.id)
    }
    if !is_first_mount && enter_transition is Some(etr) {
      @ui_dsl.animate_enter(
        next_node,
        from_opacity=0.0,
        from_tx=eff_enter_tx,
        from_ty=eff_enter_ty,
        transition=etr,
      )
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
/// Keyed navigation outlet: mounts `render(key(router.current()))` inside an isolated
/// `ReactiveScope` and ONLY unmounts/remounts and plays enter/exit transitions when
/// `key(router.current())` actually changes. Ideal for top-level section shells whose
/// persistent chrome (e.g. sidebars) must stay mounted while inner sub-routes change.
/// Pass `order` (mapping each key to its left-to-right visual rank) + optional `slide_distance`
/// to enable directional left/right cross-slide transitions.
pub fn[R, K : Eq] keyed_outlet(
  router : Router[R],
  key~ : (R) -> K,
  enter_transition? : @ui_protocol.Transition,
  enter_tx~ : Float = 0.0,
  enter_ty~ : Float = 0.0,
  exit_transition? : @ui_protocol.Transition,
  exit_tx~ : Float = 0.0,
  exit_ty~ : Float = 0.0,
  order? : (K) -> Int32,
  slide_axis~ : SlideAxis = SlideAxis::Horizontal,
  slide_distance~ : Float = 48.0,
  render~ : (K) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let host_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(host_id, @ui_protocol.NodeKind::Box)
  @ui_protocol.emit_set_layout(host_id, {
    ..@ui_protocol.LayoutStyle::empty(),
    position: Some(@ui_protocol.PositionMode::Relative),
    width: Some(@ui_protocol.Size::Fill),
    height: Some(@ui_protocol.Size::Fill),
    flex_grow: Some(1.0),
    min_width: Some(@ui_protocol.Size::Px(0.0)),
    min_height: Some(@ui_protocol.Size::Px(0.0)),
  })
  @ui_protocol.emit_set_visual(host_id, {
    ..@ui_protocol.VisualStyle::empty(),
    clip_overflow: Some(true),
  })
  let has_transitions = enter_transition is Some(_) ||
    exit_transition is Some(_)
  let captured_ctx = @ui_reactive.capture_context_snapshot()
  let current_key : Ref[K?] = Ref(None)
  let current_node : Ref[@ui_dsl.Node?] = Ref(None)
  let current_scope : Ref[@ui_reactive.ReactiveScope?] = Ref(None)
  let _ = @ui_reactive.use_effect(fn() {
    let next_key = key(router.current())
    if current_key.val == Some(next_key) {
      return
    }
    let prev_key_opt = current_key.val
    let is_first_mount = prev_key_opt is None
    current_key.val = Some(next_key)
    let (eff_enter_tx, eff_enter_ty, eff_exit_tx, eff_exit_ty) : (
      Float,
      Float,
      Float,
      Float,
    ) = match (order, prev_key_opt) {
      (Some(rank_fn), Some(prev_k)) => {
        let prev_rank = rank_fn(prev_k)
        let next_rank = rank_fn(next_key)
        if next_rank > prev_rank {
          match slide_axis {
            Horizontal => (slide_distance, 0.0, -slide_distance, 0.0)
            Vertical => (0.0, slide_distance, 0.0, -slide_distance)
          }
        } else if next_rank < prev_rank {
          match slide_axis {
            Horizontal => (-slide_distance, 0.0, slide_distance, 0.0)
            Vertical => (0.0, -slide_distance, 0.0, slide_distance)
          }
        } else {
          (enter_tx, enter_ty, exit_tx, exit_ty)
        }
      }
      _ => (enter_tx, enter_ty, exit_tx, exit_ty)
    }
    let prev_node_opt = current_node.val
    let prev_scope_opt = current_scope.val
    let (next_node, next_scope) = @ui_reactive.with_scope(fn() {
      @ui_reactive.with_context_snapshot(captured_ctx, fn() {
        let inner = render(next_key)
        if has_transitions {
          @ui_dsl.column(
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Fill,
            flex_grow=1.0,
            min_width=@ui_protocol.Size::Px(0.0),
            min_height=@ui_protocol.Size::Px(0.0),
            children=[inner],
          )
        } else {
          inner
        }
      })
    })
    match (prev_node_opt, prev_scope_opt, exit_transition) {
      (Some(old_node), Some(old_scope), Some(tr)) => {
        @ui_protocol.emit_set_layout(old_node.id, {
          ..@ui_protocol.LayoutStyle::empty(),
          position: Some(@ui_protocol.PositionMode::Absolute),
          top: Some(0.0),
          left: Some(0.0),
          right: Some(0.0),
          bottom: Some(0.0),
          width: Some(@ui_protocol.Size::Fill),
          height: Some(@ui_protocol.Size::Fill),
        })
        @ui_protocol.emit_set_visual(old_node.id, {
          ..@ui_protocol.VisualStyle::empty(),
          pointer_events_none: Some(true),
        })
        @ui_protocol.emit_insert_child(host_id, next_node.id)
        @ui_dsl.schedule_exit_transition(
          old_node,
          old_scope,
          tr,
          to_opacity=0.0,
          to_tx=eff_exit_tx,
          to_ty=eff_exit_ty,
        )
      }
      (Some(old_node), Some(old_scope), None) => {
        old_scope.dispose()
        @ui_protocol.emit_replace_subtree(host_id, old_node.id, next_node.id)
      }
      _ => @ui_protocol.emit_insert_child(host_id, next_node.id)
    }
    if !is_first_mount && enter_transition is Some(etr) {
      @ui_dsl.animate_enter(
        next_node,
        from_opacity=0.0,
        from_tx=eff_enter_tx,
        from_ty=eff_enter_ty,
        transition=etr,
      )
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
/// Metadata associated with an open tab inside `TabWorkspace[R]`.
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) struct TabEntry[R] {
  route : R
  title : String
  pinned : Bool
  dirty : Bool
}

///|
#derive(Eq, ToJson, @json.FromJson)
priv struct PersistedTabsState[R] {
  entries : Array[TabEntry[R]]
  active_index : Int32
  lru_order : Array[Int32]
}

///|
/// Desktop multi-tab Keep-Alive workspace state with HMR preservation (`"__kaguya_tabs__"`),
/// pinned-tab protection, dirty tracking, close guards, reordering, and LRU eviction cap.
pub struct TabWorkspace[R] {
  tabs : @ui_reactive.Signal[Array[R]]
  entries : @ui_reactive.Signal[Array[TabEntry[R]]]
  active_index : @ui_reactive.Signal[Int32]
  max_kept_alive : Int32
  lru_order : Array[Int32]
  priv persisted : @ui_reactive.Signal[PersistedTabsState[R]]
  priv close_guards : Array[(UInt32, (Int32, TabEntry[R]) -> Bool)]
  priv mut next_guard_id : UInt32
}

///|
fn[R] extract_routes(entries : Array[TabEntry[R]]) -> Array[R] {
  let out : Array[R] = []
  for e in entries {
    out.push(e.route)
  }
  out
}

///|
/// Create a `TabWorkspace[R]` backed by HMR-retained `use_state` under `"__kaguya_tabs__"`.
pub fn[R : ToJson + @json.FromJson] TabWorkspace::new(
  initial_tabs~ : Array[R] = [],
  max_kept_alive~ : Int32 = 16,
  store_key~ : String = "workspace_tabs",
) -> TabWorkspace[R] {
  let init_entries : Array[TabEntry[R]] = []
  let init_lru : Array[Int32] = []
  for i in 0..<initial_tabs.length() {
    init_entries.push({
      route: initial_tabs[i],
      title: "",
      pinned: false,
      dirty: false,
    })
    init_lru.push(i)
  }
  let init_active = if initial_tabs.length() > 0 { 0 } else { -1 }
  let persisted = @ui_reactive.with_instance_path("__kaguya_tabs__", fn() {
    @ui_reactive.use_state(store_key, PersistedTabsState::{
      entries: init_entries,
      active_index: init_active,
      lru_order: init_lru,
    })
  })
  let restored = persisted.peek()
  let lru_copy = restored.lru_order.copy()
  {
    tabs: @ui_reactive.use_signal(extract_routes(restored.entries)),
    entries: @ui_reactive.use_signal(restored.entries.copy()),
    active_index: @ui_reactive.use_signal(restored.active_index),
    max_kept_alive: if max_kept_alive < 1 {
      1
    } else {
      max_kept_alive
    },
    lru_order: lru_copy,
    persisted,
    close_guards: [],
    next_guard_id: 1U,
  }
}

///|
fn[R : Eq] TabWorkspace::sync_state(
  self : TabWorkspace[R],
  next_entries : Array[TabEntry[R]],
  next_active : Int32,
) -> Unit {
  @ui_reactive.batch(fn() {
    self.entries.set(next_entries)
    self.tabs.set(extract_routes(next_entries))
    self.active_index.set(next_active)
    self.persisted.set({
      entries: next_entries.copy(),
      active_index: next_active,
      lru_order: self.lru_order.copy(),
    })
  })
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
fn[R] TabWorkspace::remove_lru_index(
  self : TabWorkspace[R],
  removed_idx : Int32,
) -> Unit {
  let kept : Array[Int32] = []
  for item in self.lru_order {
    if item < removed_idx {
      kept.push(item)
    } else if item > removed_idx {
      kept.push(item - 1)
    }
  }
  self.lru_order.clear()
  for item in kept {
    self.lru_order.push(item)
  }
}

///|
fn[R] TabWorkspace::can_close_entry(
  self : TabWorkspace[R],
  index : Int32,
  entry : TabEntry[R],
  force : Bool,
) -> Bool {
  if force {
    return true
  }
  let guards = self.close_guards.copy()
  for g in guards {
    if !(g.1)(index, entry) {
      return false
    }
  }
  true
}

///|
/// Register a close-confirmation guard `(index, entry) -> Bool`. Returning `false` blocks
/// closing that tab (unless `force=true` is passed). Automatically unregisters on scope cleanup.
pub fn[R] TabWorkspace::on_before_close(
  self : TabWorkspace[R],
  guard_fn : (Int32, TabEntry[R]) -> Bool,
) -> Unit {
  let id = self.next_guard_id
  self.next_guard_id = id + 1U
  self.close_guards.push((id, guard_fn))
  @ui_reactive.on_cleanup(fn() {
    let kept : Array[(UInt32, (Int32, TabEntry[R]) -> Bool)] = []
    for g in self.close_guards {
      if g.0 != id {
        kept.push(g)
      }
    }
    self.close_guards.clear()
    for g in kept {
      self.close_guards.push(g)
    }
  })
}

///|
/// Return the metadata entry for tab at `index`.
pub fn[R] TabWorkspace::entry_at(
  self : TabWorkspace[R],
  index : Int32,
) -> TabEntry[R]? {
  let list = self.entries.peek()
  if index >= 0 && index < list.length() {
    Some(list[index])
  } else {
    None
  }
}

///|
/// Open a new tab (or focus an existing equal tab) and enforce `max_kept_alive` LRU eviction
/// while never evicting pinned tabs.
pub fn[R : Eq] TabWorkspace::open_tab(
  self : TabWorkspace[R],
  route : R,
  title~ : String = "",
) -> Int32 {
  let cur = self.entries.peek()
  for i in 0..<cur.length() {
    if cur[i].route == route {
      self.touch_lru(i)
      self.sync_state(cur, i)
      return i
    }
  }
  let next = cur.copy()
  next.push({ route, title, pinned: false, dirty: false, })
  if next.length() > self.max_kept_alive {
    // Evict least-recently-used UNPINNED tab (skipping newly added tab at last index).
    let mut evict_idx = -1
    for candidate in self.lru_order {
      if candidate >= 0 &&
        candidate < next.length() - 1 &&
        !next[candidate].pinned {
        evict_idx = candidate
        break
      }
    }
    if evict_idx < 0 {
      for i in 0..<(next.length() - 1) {
        if !next[i].pinned {
          evict_idx = i
          break
        }
      }
    }
    if evict_idx >= 0 {
      let trimmed : Array[TabEntry[R]] = []
      for i in 0..<next.length() {
        if i != evict_idx {
          trimmed.push(next[i])
        }
      }
      self.remove_lru_index(evict_idx)
      let new_idx = trimmed.length() - 1
      self.touch_lru(new_idx)
      self.sync_state(trimmed, new_idx)
      return new_idx
    }
  }
  let new_idx = next.length() - 1
  self.touch_lru(new_idx)
  self.sync_state(next, new_idx)
  new_idx
}

///|
/// Activate an existing tab by index.
pub fn[R : Eq] TabWorkspace::activate_tab(
  self : TabWorkspace[R],
  index : Int32,
) -> Bool {
  let cur = self.entries.peek()
  if index < 0 || index >= cur.length() {
    return false
  }
  self.touch_lru(index)
  self.sync_state(cur, index)
  true
}

///|
/// Pin a tab so it is exempt from LRU eviction, `close_other_tabs`, and `close_tabs_to_right`.
pub fn[R : Eq] TabWorkspace::pin_tab(
  self : TabWorkspace[R],
  index : Int32,
) -> Bool {
  let cur = self.entries.peek()
  if index < 0 || index >= cur.length() {
    return false
  }
  let next = cur.copy()
  next[index] = { ..next[index], pinned: true, }
  self.sync_state(next, self.active_index.peek())
  true
}

///|
/// Unpin a previously pinned tab.
pub fn[R : Eq] TabWorkspace::unpin_tab(
  self : TabWorkspace[R],
  index : Int32,
) -> Bool {
  let cur = self.entries.peek()
  if index < 0 || index >= cur.length() {
    return false
  }
  let next = cur.copy()
  next[index] = { ..next[index], pinned: false, }
  self.sync_state(next, self.active_index.peek())
  true
}

///|
/// Return whether the tab at `index` is pinned.
pub fn[R] TabWorkspace::is_pinned(
  self : TabWorkspace[R],
  index : Int32,
) -> Bool {
  match self.entry_at(index) {
    Some(e) => e.pinned
    None => false
  }
}

///|
/// Update the display title of the tab at `index`.
pub fn[R : Eq] TabWorkspace::set_tab_title(
  self : TabWorkspace[R],
  index : Int32,
  title : String,
) -> Bool {
  let cur = self.entries.peek()
  if index < 0 || index >= cur.length() {
    return false
  }
  let next = cur.copy()
  next[index] = { ..next[index], title, }
  self.sync_state(next, self.active_index.peek())
  true
}

///|
/// Mark or clear the unsaved (`dirty`) indicator on the tab at `index`.
pub fn[R : Eq] TabWorkspace::set_tab_dirty(
  self : TabWorkspace[R],
  index : Int32,
  dirty : Bool,
) -> Bool {
  let cur = self.entries.peek()
  if index < 0 || index >= cur.length() {
    return false
  }
  let next = cur.copy()
  next[index] = { ..next[index], dirty, }
  self.sync_state(next, self.active_index.peek())
  true
}

///|
/// Return whether the tab at `index` has unsaved (`dirty`) state.
pub fn[R] TabWorkspace::is_tab_dirty(
  self : TabWorkspace[R],
  index : Int32,
) -> Bool {
  match self.entry_at(index) {
    Some(e) => e.dirty
    None => false
  }
}

///|
/// Close a tab by index, honoring `on_before_close` guards (unless `force=true`), preserving
/// active tab selection, and accurately remapping `lru_order` indices.
pub fn[R : Eq] TabWorkspace::close_tab(
  self : TabWorkspace[R],
  index : Int32,
  force~ : Bool = false,
) -> Bool {
  let cur = self.entries.peek()
  if index < 0 || index >= cur.length() {
    return false
  }
  if !self.can_close_entry(index, cur[index], force) {
    return false
  }
  let next : Array[TabEntry[R]] = []
  for i in 0..<cur.length() {
    if i != index {
      next.push(cur[i])
    }
  }
  self.remove_lru_index(index)
  let prev_active = self.active_index.peek()
  let next_active = if next.length() == 0 {
    -1
  } else if index < prev_active {
    prev_active - 1
  } else if prev_active >= next.length() {
    next.length() - 1
  } else {
    prev_active
  }
  self.sync_state(next, next_active)
  true
}

///|
/// Close all unpinned tabs other than `keep_index`, respecting `on_before_close` guards.
/// Returns the number of tabs closed.
pub fn[R : Eq] TabWorkspace::close_other_tabs(
  self : TabWorkspace[R],
  keep_index : Int32,
  force~ : Bool = false,
) -> Int32 {
  let cur = self.entries.peek()
  if keep_index < 0 || keep_index >= cur.length() {
    return 0
  }
  let mut closed = 0
  let mut target_keep = keep_index
  let mut i = cur.length() - 1
  while i >= 0 {
    let entries_now = self.entries.peek()
    if i != target_keep && i < entries_now.length() && !entries_now[i].pinned {
      if self.close_tab(i, force~) {
        closed += 1
        if i < target_keep {
          target_keep -= 1
        }
      }
    }
    i -= 1
  }
  closed
}

///|
/// Close all unpinned tabs strictly to the right of `index`, respecting `on_before_close` guards.
/// Returns the number of tabs closed.
pub fn[R : Eq] TabWorkspace::close_tabs_to_right(
  self : TabWorkspace[R],
  index : Int32,
  force~ : Bool = false,
) -> Int32 {
  let cur = self.entries.peek()
  if index < 0 || index >= cur.length() {
    return 0
  }
  let mut closed = 0
  let mut i = cur.length() - 1
  while i > index {
    let entries_now = self.entries.peek()
    if i < entries_now.length() && !entries_now[i].pinned {
      if self.close_tab(i, force~) {
        closed += 1
      }
    }
    i -= 1
  }
  closed
}

///|
/// Reorder a tab from `from_index` to `to_index` (pairs directly with `@ui_dsl.SortableList`),
/// keeping the active tab selected and remapping `lru_order` indices.
pub fn[R : Eq] TabWorkspace::reorder_tab(
  self : TabWorkspace[R],
  from_index : Int32,
  to_index : Int32,
) -> Bool {
  let cur = self.entries.peek()
  let len = cur.length()
  if from_index < 0 ||
    from_index >= len ||
    to_index < 0 ||
    to_index >= len ||
    from_index == to_index {
    return false
  }
  let next = cur.copy()
  let moved = next.remove(from_index)
  next.insert(to_index, moved)
  let remap = fn(idx : Int32) -> Int32 {
    if idx == from_index {
      to_index
    } else if from_index < to_index && idx > from_index && idx <= to_index {
      idx - 1
    } else if from_index > to_index && idx >= to_index && idx < from_index {
      idx + 1
    } else {
      idx
    }
  }
  let next_lru : Array[Int32] = []
  for item in self.lru_order {
    next_lru.push(remap(item))
  }
  self.lru_order.clear()
  for item in next_lru {
    self.lru_order.push(item)
  }
  let prev_active = self.active_index.peek()
  let next_active = if prev_active >= 0 { remap(prev_active) } else { -1 }
  self.sync_state(next, next_active)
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
