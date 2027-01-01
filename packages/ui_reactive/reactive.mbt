///|
/// Maximum re-execution passes allowed for a single `Effect` within one flush wave
/// before the scheduler breaks the cycle and reports `EffectCycleDetected`.
pub const MAX_FLUSH_PASSES : Int32 = 32

///|
/// Causal mutation record emitted when `--trace` / `set_trace_enabled(true)` is active.
#derive(Eq, Debug)
pub(all) struct SignalMutationEvent {
  signal_id : UInt32
  label : String
  instance_path : String
  source_loc : String
  effects_ran : Int32
}

///|
/// Runtime diagnostics emitted by `ui_reactive` guardrails (Dev / Headless mode).
#derive(Eq, Debug)
pub(all) enum ReactiveDiagnostic {
  UntrackedRead(instance_path~ : String, slot_key~ : String?)
  DisposedMemoRead(memo_id~ : UInt32)
  EffectCycleDetected(effect_id~ : UInt32, passes~ : Int32)
  DisposedDepended(
    source_id~ : UInt32,
    subscriber_id~ : UInt32,
    instance_path~ : String,
  )
}

///|
/// Push-Pull evaluation state for reactive subscribers (`Memo` and `Effect`).
#derive(Eq)
priv enum NodeState {
  Clean
  Check
  Dirty
}

///|
/// Upstream reactive source (leaf `Signal` or derived `Memo`).
priv struct SourceNode {
  id : UInt32
  mut version : UInt64
  mut subscribers : Array[SubscriberNode]
  /// Lazily refreshes a derived source; returns `true` iff its version changed.
  mut pull : (SourceNode) -> Bool
}

///|
/// Downstream reactive consumer (`Memo` or `Effect`) with bidirectional dep tracking.
priv struct SubscriberNode {
  id : UInt32
  is_effect : Bool
  owner_scope : ReactiveScope?
  mut state : NodeState
  mut disposed : Bool
  mut deps : Array[(SourceNode, UInt64)]
  mut dep_cursor : Int32
  mut queued : Bool
  mut pass_epoch : UInt32
  mut pass_count : Int32
  mut as_source : SourceNode?
  mut run_effect : (SubscriberNode) -> Unit
  mut cleanups : Array[() -> Unit]
}

///|
priv struct PendingDisposeAudit {
  source_id : UInt32
  subscribers : Array[SubscriberNode]
  instance_path : String
}

///|
/// Internal reactive runtime managing Push-Pull tracking, scopes, contexts, and batched updates.
priv struct ReactiveRuntime {
  mut next_id : UInt32
  /// `Some(sub)` tracks dependencies; `None` represents an `untracked(...)` barrier.
  tracking_stack : Array[SubscriberNode?]
  scope_stack : Array[ReactiveScope]
  /// `Some(cleanups)` binds `on_cleanup` to the active effect run; `None` falls through to `scope_stack`.
  effect_cleanup_stack : Array[Array[() -> Unit]?]
  instance_path_stack : Array[String]
  mut batch_depth : Int32
  mut flushing : Bool
  mut flush_epoch : UInt32
  pending_effects : Array[SubscriberNode]
  mut diagnostics_enabled : Bool
  diagnostics : Array[ReactiveDiagnostic]
  mut diagnostic_handler : ((ReactiveDiagnostic) -> Unit)?
  mut trace_enabled : Bool
  trace_events : Array[SignalMutationEvent]
  mut effect_runs_total : Int32
  mut graph_tracking_enabled : Bool
  tracked_signals : Map[UInt32, TrackedSignalEntry]
  tracked_subs : Map[UInt32, TrackedSubEntry]
  scope_owned_sources : Map[UInt32, Array[(SourceNode, String)]]
  scope_owned_effects : Map[UInt32, Array[SubscriberNode]]
  exiting_scopes : Map[UInt32, Bool]
  deferred_exit_audits : Map[UInt32, Array[PendingDisposeAudit]]
}

///|
let runtime : ReactiveRuntime = {
  next_id: 1U,
  tracking_stack: [],
  scope_stack: [],
  effect_cleanup_stack: [],
  instance_path_stack: [],
  batch_depth: 0,
  flushing: false,
  flush_epoch: 0U,
  pending_effects: [],
  diagnostics_enabled: target_default_diagnostics_enabled(),
  diagnostics: [],
  diagnostic_handler: None,
  trace_enabled: target_default_trace_enabled(),
  trace_events: [],
  effect_runs_total: 0,
  graph_tracking_enabled: false,
  tracked_signals: {},
  tracked_subs: {},
  scope_owned_sources: {},
  scope_owned_effects: {},
  exiting_scopes: {},
  deferred_exit_audits: {},
}

///|
/// Return a structured LLM-friendly self-healing `fix_hint` for a `ReactiveDiagnostic`.
pub fn diagnostic_fix_hint(diag : ReactiveDiagnostic) -> String {
  match diag {
    UntrackedRead(instance_path~, slot_key~) => {
      let sig_name = match slot_key {
        Some(k) => k
        None => "signal"
      }
      "In component '\{instance_path}', wrap \{sig_name}.get() inside a reactive binding closure such as text_dyn(fn() { ... }), show(fn() { ... }, ...), Style::of([bg_dyn(fn() { ... })]), or call \{sig_name}.peek() if a one-time read on mount is intentional."
    }
    DisposedMemoRead(memo_id~) =>
      "Memo #\{memo_id} belongs to an unmounted ReactiveScope. Move the shared Memo to a common ancestor scope or guard reads behind the same show()/for_each() lifecycle."
    EffectCycleDetected(effect_id~, passes~) =>
      "Effect #\{effect_id} re-triggered itself \{passes} times in one flush. Use sig.peek() or untracked(fn() { ... }) when reading a Signal that the same Effect writes, or guard updates with an equality check."
    DisposedDepended(source_id~, subscriber_id~, instance_path~) =>
      "Disposed source #\{source_id} in '\{instance_path}' is still subscribed by live external subscriber #\{subscriber_id}. Hoist shared state into a parent scope, dispose the subscriber with the child scope, or call mark_scope_exiting() during exit animations."
  }
}

///|
/// Return the short machine-readable code for a `ReactiveDiagnostic`.
pub fn diagnostic_code(diag : ReactiveDiagnostic) -> String {
  match diag {
    UntrackedRead(..) => "UNTRACKED_READ"
    DisposedMemoRead(..) => "DISPOSED_MEMO_READ"
    EffectCycleDetected(..) => "EFFECT_CYCLE_DETECTED"
    DisposedDepended(..) => "DISPOSED_DEPENDED"
  }
}

///|
/// Format a `ReactiveDiagnostic` into a human- and agent-readable warning message.
pub fn format_diagnostic(diag : ReactiveDiagnostic) -> String {
  match diag {
    UntrackedRead(instance_path~, slot_key~) => {
      let sig_name = match slot_key {
        Some(k) => "'\{k}'"
        None => "<anonymous>"
      }
      "[Kaguya Reactive Warning] Untracked Signal read (\{sig_name}) during one-time mount of '\{instance_path}'. Wrap dynamic UI bindings in a closure (e.g. text_dyn) or use untracked(...) if intentional."
    }
    DisposedMemoRead(memo_id~) =>
      "[Kaguya Reactive Warning] Read from disposed Memo #\{memo_id} (returning stale cached snapshot)."
    EffectCycleDetected(effect_id~, passes~) =>
      "[Kaguya Reactive Warning] Infinite effect cycle detected on Effect #\{effect_id} after \{passes} passes; cycle broken."
    DisposedDepended(source_id~, subscriber_id~, instance_path~) =>
      "[Kaguya Reactive Warning] Disposed source #\{source_id} in '\{instance_path}' still has live external subscriber #\{subscriber_id}. Move shared state to a common ancestor scope or call mark_scope_exiting() during exit transitions."
  }
}

///|
fn emit_diagnostic(diag : ReactiveDiagnostic) -> Unit {
  if runtime.diagnostics.length() < 256 {
    runtime.diagnostics.push(diag)
  }
  target_report_diagnostic(format_diagnostic(diag))
  if runtime.diagnostic_handler is Some(handler) {
    handler(diag)
  }
}

///|
/// Enable or disable Dev/Headless reactive guardrail diagnostics (untracked reads, disposed memos).
pub fn set_diagnostics_enabled(enabled : Bool) -> Unit {
  runtime.diagnostics_enabled = enabled
}

///|
/// Return whether Dev/Headless reactive guardrail diagnostics are currently enabled.
pub fn is_diagnostics_enabled() -> Bool {
  runtime.diagnostics_enabled
}

///|
/// Install or clear a callback invoked immediately whenever a reactive diagnostic is emitted.
pub fn set_diagnostic_handler(
  handler : ((ReactiveDiagnostic) -> Unit)?,
) -> Unit {
  runtime.diagnostic_handler = handler
}

///|
/// Drain and return all buffered reactive diagnostics since the last call.
pub fn take_diagnostics() -> Array[ReactiveDiagnostic] {
  let out = runtime.diagnostics.copy()
  runtime.diagnostics.clear()
  out
}

///|
/// Return a copy of all currently buffered reactive diagnostics without clearing them.
pub fn peek_diagnostics() -> Array[ReactiveDiagnostic] {
  runtime.diagnostics.copy()
}

///|
/// Enable or disable causal signal mutation tracing (`--trace`).
pub fn set_trace_enabled(enabled : Bool) -> Unit {
  runtime.trace_enabled = enabled
}

///|
/// Return whether causal signal mutation tracing is currently enabled.
pub fn is_trace_enabled() -> Bool {
  runtime.trace_enabled || target_default_trace_enabled()
}

///|
/// Drain and return all buffered causal signal mutation events since the last call.
pub fn take_trace_events() -> Array[SignalMutationEvent] {
  let out = runtime.trace_events.copy()
  runtime.trace_events.clear()
  out
}

///|
/// Return a non-destructive copy of buffered causal signal mutation events.
pub fn peek_trace_events() -> Array[SignalMutationEvent] {
  runtime.trace_events.copy()
}

///|
/// Return the cumulative number of `Effect` executions (used for O(delta) `bindings_run` assertions).
pub fn effect_run_count() -> Int32 {
  runtime.effect_runs_total
}

///|
/// Reset the cumulative `Effect` execution counter to `0`.
pub fn reset_effect_run_count() -> Unit {
  runtime.effect_runs_total = 0
}

///|
/// Return the active component instance path for scoped HMR state addressing.
pub fn current_instance_path() -> String {
  if runtime.instance_path_stack.length() == 0 {
    "root"
  } else {
    runtime.instance_path_stack[runtime.instance_path_stack.length() - 1]
  }
}

///|
/// Execute `f` with `path` pushed onto the active component instance path stack.
pub fn[T] with_instance_path(path : String, f : () -> T) -> T {
  runtime.instance_path_stack.push(path)
  let res = f()
  let _ = runtime.instance_path_stack.pop()
  res
}

///|
fn alloc_reactive_id() -> UInt32 {
  let id = runtime.next_id
  runtime.next_id = id + 1U
  id
}

///|
/// Return the active target's reactive state store backend name.
pub fn active_store_backend() -> String {
  state_store_backend()
}

///|
fn current_scope_opt() -> ReactiveScope? {
  if runtime.scope_stack.length() == 0 {
    None
  } else {
    Some(runtime.scope_stack[runtime.scope_stack.length() - 1])
  }
}

///|
/// Ownership scope tracking effects, nested scopes, context providers, and cleanup callbacks.
pub struct ReactiveScope {
  id : UInt32
  mut parent : ReactiveScope?
  mut disposed : Bool
  mut paused : Bool
  mut cleanups : Array[() -> Unit]
  mut children : Array[ReactiveScope]
  mut context_binders : Array[(UInt32) -> () -> Unit]
}

///|
/// Create a new reactive scope.
/// When `detached` is `false` (default), attaches to the current parent scope if active.
/// When `detached` is `true`, creates an independent root scope that will not be disposed
/// when the enclosing component scope unmounts (essential for lazily-initialized global stores).
pub fn ReactiveScope::new(detached~ : Bool = false) -> ReactiveScope {
  let parent = if detached { None } else { current_scope_opt() }
  let scope : ReactiveScope = {
    id: alloc_reactive_id(),
    parent,
    disposed: false,
    paused: false,
    cleanups: [],
    children: [],
    context_binders: [],
  }
  if parent is Some(p) {
    if p.children.length() >= 32 {
      let alive : Array[ReactiveScope] = []
      for ch in p.children {
        if !ch.disposed {
          alive.push(ch)
        }
      }
      p.children = alive
    }
    p.children.push(scope)
  }
  scope
}

///|
fn scope_is_effectively_paused(scope : ReactiveScope?) -> Bool {
  let mut cur = scope
  while cur is Some(sc) {
    if sc.paused {
      return true
    }
    cur = sc.parent
  }
  false
}

///|
/// Return whether this scope (or any of its ancestor scopes) is currently paused.
pub fn ReactiveScope::is_paused(self : ReactiveScope) -> Bool {
  scope_is_effectively_paused(Some(self))
}

///|
/// Pause this scope: upstream signal updates still mark effects `Dirty`/`Check`
/// but will not schedule or execute them until `resume()` is called.
pub fn ReactiveScope::pause(self : ReactiveScope) -> Unit {
  if self.disposed {
    return
  }
  self.paused = true
}

///|
fn collect_dirty_effects_for_resume(scope : ReactiveScope) -> Unit {
  if scope.disposed || scope.paused {
    return
  }
  if runtime.scope_owned_effects.get(scope.id) is Some(effs) {
    for eff in effs {
      if !eff.disposed && eff.state != Clean {
        enqueue_effect(eff)
      }
    }
  }
  for ch in scope.children {
    collect_dirty_effects_for_resume(ch)
  }
}

///|
/// Unpause (resume) this scope and flush any effects that became dirty while paused in a single batch.
pub fn ReactiveScope::unpause(self : ReactiveScope) -> Unit {
  if self.disposed || !self.paused {
    return
  }
  self.paused = false
  if scope_is_effectively_paused(self.parent) {
    return
  }
  batch(fn() { collect_dirty_effects_for_resume(self) })
}

///|
fn register_scope_owned_effect(
  scope : ReactiveScope?,
  sub : SubscriberNode,
) -> Unit {
  if scope is Some(sc) {
    match runtime.scope_owned_effects.get(sc.id) {
      Some(list) => list.push(sub)
      None => runtime.scope_owned_effects[sc.id] = [sub]
    }
  }
}

///|
fn register_scope_owned_source(src : SourceNode) -> Unit {
  if !runtime.diagnostics_enabled {
    return
  }
  if current_scope_opt() is Some(scope) {
    let path = current_instance_path()
    match runtime.scope_owned_sources.get(scope.id) {
      Some(list) => list.push((src, path))
      None => runtime.scope_owned_sources[scope.id] = [(src, path)]
    }
  }
}

///|
fn is_subscriber_externally_alive(sub : SubscriberNode) -> Bool {
  if sub.disposed {
    return false
  }
  match sub.owner_scope {
    Some(sc) => !sc.disposed
    None => true
  }
}

///|
fn run_dispose_audits(audits : Array[PendingDisposeAudit]) -> Unit {
  if !runtime.diagnostics_enabled {
    return
  }
  for audit in audits {
    for sub in audit.subscribers {
      if is_subscriber_externally_alive(sub) {
        emit_diagnostic(
          ReactiveDiagnostic::DisposedDepended(
            source_id=audit.source_id,
            subscriber_id=sub.id,
            instance_path=audit.instance_path,
          ),
        )
      }
    }
  }
}

///|
/// Mark a `ReactiveScope` as playing an exit transition, deferring `DisposedDepended`
/// dangling-subscriber diagnostics until `finish_scope_exit` is called when the transition settles.
pub fn mark_scope_exiting(scope : ReactiveScope) -> Unit {
  runtime.exiting_scopes[scope.id] = true
}

///|
/// Return whether `scope` is currently marked as playing an exit transition.
pub fn is_scope_exiting(scope : ReactiveScope) -> Bool {
  runtime.exiting_scopes.contains(scope.id)
}

///|
/// Complete an exit transition for `scope`, removing the exemption and running the final
/// `DisposedDepended` audit on any sources that were disposed while exiting.
pub fn finish_scope_exit(scope : ReactiveScope) -> Unit {
  runtime.exiting_scopes.remove(scope.id)
  if runtime.deferred_exit_audits.get(scope.id) is Some(audits) {
    runtime.deferred_exit_audits.remove(scope.id)
    run_dispose_audits(audits)
  }
}

///|
/// Dispose this scope, all nested child scopes, and run registered cleanup hooks in LIFO order.
/// When diagnostics are enabled, audits owned sources for live external subscribers
/// (unless `mark_scope_exiting` was set for an active exit transition).
pub fn ReactiveScope::dispose(self : ReactiveScope) -> Unit {
  if self.disposed {
    return
  }
  self.disposed = true
  self.paused = false
  runtime.scope_owned_effects.remove(self.id)
  let mut audits : Array[PendingDisposeAudit]? = None
  if runtime.diagnostics_enabled {
    if runtime.scope_owned_sources.get(self.id) is Some(owned) {
      runtime.scope_owned_sources.remove(self.id)
      let collected : Array[PendingDisposeAudit] = []
      for entry in owned {
        let (src, path) = entry
        if src.subscribers.length() > 0 {
          collected.push({
            source_id: src.id,
            subscribers: src.subscribers.copy(),
            instance_path: path,
          })
        }
      }
      if collected.length() > 0 {
        audits = Some(collected)
      }
    }
  } else if runtime.scope_owned_sources.length() > 0 {
    runtime.scope_owned_sources.remove(self.id)
  }
  let children = self.children
  self.children = []
  for i = children.length() - 1; i >= 0; i = i - 1 {
    children[i].dispose()
  }
  let cleanups = self.cleanups
  self.cleanups = []
  for i = cleanups.length() - 1; i >= 0; i = i - 1 {
    cleanups[i]()
  }
  self.context_binders = []
  self.parent = None
  if audits is Some(collected) {
    if runtime.exiting_scopes.contains(self.id) {
      runtime.deferred_exit_audits[self.id] = collected
    } else {
      run_dispose_audits(collected)
    }
  }
}

///|
/// Return whether there is currently an active enclosing `ReactiveScope` on the scope stack.
pub fn has_active_scope() -> Bool {
  runtime.scope_stack.length() > 0
}

///|
/// Run a closure within an explicit `ReactiveScope`, returning both result and scope.
pub fn[T] with_scope(f : () -> T) -> (T, ReactiveScope) {
  let scope = ReactiveScope::new()
  runtime.scope_stack.push(scope)
  // Barrier so `on_cleanup` inside the newly opened scope attaches to `scope` rather than an outer effect run.
  runtime.effect_cleanup_stack.push(None)
  let result = f()
  let _ = runtime.effect_cleanup_stack.pop()
  let _ = runtime.scope_stack.pop()
  (result, scope)
}

///|
/// Run a closure within an independent detached `ReactiveScope` that outlives the current parent scope.
pub fn[T] with_detached_scope(f : () -> T) -> (T, ReactiveScope) {
  let scope = ReactiveScope::new(detached=true)
  runtime.scope_stack.push(scope)
  runtime.effect_cleanup_stack.push(None)
  let result = f()
  let _ = runtime.effect_cleanup_stack.pop()
  let _ = runtime.scope_stack.pop()
  (result, scope)
}

///|
/// Register a cleanup callback.
/// Inside a `use_effect` execution, the cleanup runs before the next re-run and on effect disposal.
/// Inside a `ReactiveScope` (component/branch body), the cleanup runs when the scope is disposed.
pub fn on_cleanup(cleanup : () -> Unit) -> Unit {
  if runtime.effect_cleanup_stack.length() > 0 {
    if runtime.effect_cleanup_stack[runtime.effect_cleanup_stack.length() - 1]
      is Some(effect_cleanups) {
      effect_cleanups.push(cleanup)
      return
    }
  }
  if runtime.scope_stack.length() > 0 {
    let current = runtime.scope_stack[runtime.scope_stack.length() - 1]
    current.cleanups.push(cleanup)
  }
}

///|
/// Run `f` without tracking reactive dependencies while still returning up-to-date values.
pub fn[T] untracked(f : () -> T) -> T {
  runtime.tracking_stack.push(None)
  let res = f()
  let _ = runtime.tracking_stack.pop()
  res
}

///|
/// Scoped dependency-injection context resolved along the `ReactiveScope` parent chain.
struct Context[T] {
  default_value : T
  values : Map[UInt32, T]
}

///|
/// Create a typed context with a fallback default value.
pub fn[T] create_context(default_value : T) -> Context[T] {
  { default_value, values: {}, }
}

///|
/// Opaque snapshot of all active `Context[T]` bindings along the current `ReactiveScope` chain.
/// Captured once at mount time and replayed across dynamic branches (`show`, `for_each`, overlays, HMR swaps).
struct ContextSnapshot {
  binders : Array[(UInt32) -> () -> Unit]
}

///|
/// Capture all currently provided `Context[T]` values from outermost ancestor to innermost scope.
pub fn capture_context_snapshot() -> ContextSnapshot {
  let chain : Array[ReactiveScope] = []
  let mut cursor = current_scope_opt()
  while cursor is Some(scope) {
    chain.push(scope)
    cursor = scope.parent
  }
  let binders : Array[(UInt32) -> () -> Unit] = []
  for i = chain.length() - 1; i >= 0; i = i - 1 {
    for binder in chain[i].context_binders {
      binders.push(binder)
    }
  }
  { binders, }
}

///|
/// Execute `f` with every `Context[T]` captured in `snapshot` restored into the active scope chain.
pub fn[R] with_context_snapshot(snapshot : ContextSnapshot, f : () -> R) -> R {
  if snapshot.binders.length() == 0 {
    return f()
  }
  let has_parent = runtime.scope_stack.length() > 0
  let in_effect = runtime.effect_cleanup_stack.length() > 0 &&
    runtime.effect_cleanup_stack[runtime.effect_cleanup_stack.length() - 1]
    is Some(_)
  let scope : ReactiveScope = if in_effect {
    {
      id: alloc_reactive_id(),
      parent: current_scope_opt(),
      disposed: false,
      paused: false,
      cleanups: [],
      children: [],
      context_binders: snapshot.binders.copy(),
    }
  } else {
    let sc = ReactiveScope::new()
    for b in snapshot.binders {
      sc.context_binders.push(b)
    }
    sc
  }
  for binder in snapshot.binders {
    let cleanup = binder(scope.id)
    scope.cleanups.push(cleanup)
  }
  if in_effect {
    on_cleanup(fn() { scope.dispose() })
  }
  runtime.scope_stack.push(scope)
  let res = f()
  let _ = runtime.scope_stack.pop()
  if !has_parent && !in_effect {
    scope.dispose()
  }
  res
}

///|
/// Provide `value` for `ctx` across a nested scope running `f`.
/// Effects and memos created inside `f` retain access to `value` on subsequent re-runs
/// until the enclosing scope is disposed.
pub fn[T, R] provide(ctx : Context[T], value : T, f : () -> R) -> R {
  let has_parent = runtime.scope_stack.length() > 0
  let scope = ReactiveScope::new()
  ctx.values[scope.id] = value
  scope.cleanups.push(fn() { ctx.values.remove(scope.id) })
  scope.context_binders.push(fn(target_id : UInt32) {
    ctx.values[target_id] = value
    fn() { ctx.values.remove(target_id) }
  })
  runtime.scope_stack.push(scope)
  let res = f()
  let _ = runtime.scope_stack.pop()
  if !has_parent {
    // Top-level ephemeral provide with no enclosing owner: dispose immediately to avoid map leaks.
    scope.dispose()
  }
  res
}

///|
/// Look up the nearest provided value for `ctx` along the active `ReactiveScope` ancestry.
pub fn[T] use_context(ctx : Context[T]) -> T {
  let mut cursor = current_scope_opt()
  while cursor is Some(scope) {
    match ctx.values.get(scope.id) {
      Some(v) => return v
      None => cursor = scope.parent
    }
  }
  ctx.default_value
}

///|
fn remove_subscriber_from_source(src : SourceNode, sub_id : UInt32) -> Unit {
  let subs = src.subscribers
  let len = subs.length()
  if len == 0 {
    return
  }
  if len == 1 {
    if subs[0].id == sub_id {
      // Replace array so no stale RC pointer lingers in the old backing buffer.
      src.subscribers = []
    }
    return
  }
  let mut found = false
  for i in 0..<len {
    if subs[i].id == sub_id {
      found = true
      break
    }
  }
  if !found {
    return
  }
  let next : Array[SubscriberNode] = Array(capacity=len)
  for i in 0..<len {
    if subs[i].id != sub_id {
      next.push(subs[i])
    }
  }
  src.subscribers = next
}

///|
fn detach_deps(sub : SubscriberNode) -> Unit {
  let deps = sub.deps
  sub.dep_cursor = 0
  if deps.length() == 0 {
    return
  }
  // Replace backing array immediately so no stale SourceNode RC pointers survive in `deps`.
  sub.deps = []
  for entry in deps {
    let (src, _) = entry
    remove_subscriber_from_source(src, sub.id)
  }
}

///|
/// Detach any trailing dependencies from a previous execution that were not read in the
/// current execution (`sub.dep_cursor ..< sub.deps.length()`).
fn trim_unused_deps(sub : SubscriberNode) -> Unit {
  if sub.disposed {
    return
  }
  let used = sub.dep_cursor
  let total = sub.deps.length()
  if used >= total {
    return
  }
  for i in used..<total {
    remove_subscriber_from_source(sub.deps[i].0, sub.id)
  }
  if used == 0 {
    sub.deps = []
  } else {
    let kept : Array[(SourceNode, UInt64)] = Array(capacity=used)
    for i in 0..<used {
      kept.push(sub.deps[i])
    }
    sub.deps = kept
  }
}

///|
fn run_sub_cleanups_lifo(sub : SubscriberNode) -> Unit {
  let cleanups = sub.cleanups
  if cleanups.length() == 0 {
    return
  }
  sub.cleanups = []
  for i = cleanups.length() - 1; i >= 0; i = i - 1 {
    cleanups[i]()
  }
}

///|
fn track_source(src : SourceNode) -> Unit {
  if runtime.tracking_stack.length() == 0 {
    return
  }
  match runtime.tracking_stack[runtime.tracking_stack.length() - 1] {
    Some(sub) => {
      if sub.disposed {
        return
      }
      let cur = sub.dep_cursor
      let len = sub.deps.length()
      // O(1) zero-allocation optimistic fast path: same dependency in same order.
      if cur < len && sub.deps[cur].0.id == src.id {
        sub.deps[cur] = (src, src.version)
        sub.dep_cursor = cur + 1
        return
      }
      // Check if already tracked earlier in this execution.
      for i in 0..<cur {
        if sub.deps[i].0.id == src.id {
          return
        }
      }
      // Check if present in the not-yet-visited tail from the previous execution.
      for i in cur..<len {
        if sub.deps[i].0.id == src.id {
          if i != cur {
            let displaced = sub.deps[cur]
            sub.deps[cur] = (src, src.version)
            sub.deps[i] = displaced
          } else {
            sub.deps[cur] = (src, src.version)
          }
          sub.dep_cursor = cur + 1
          return
        }
      }
      // Brand new dependency for this run.
      if cur == len {
        sub.deps.push((src, src.version))
      } else {
        let displaced = sub.deps[cur]
        sub.deps[cur] = (src, src.version)
        sub.deps.push(displaced)
      }
      sub.dep_cursor = cur + 1
      src.subscribers.push(sub)
    }
    None => ()
  }
}

///|
fn enqueue_effect(sub : SubscriberNode) -> Unit {
  if sub.disposed {
    return
  }
  if scope_is_effectively_paused(sub.owner_scope) {
    return
  }
  if sub.queued {
    return
  }
  sub.queued = true
  runtime.pending_effects.push(sub)
}

///|
fn mark_check_downstream(src : SourceNode) -> Unit {
  for sub in src.subscribers {
    if sub.disposed {
      continue
    }
    let was_clean = sub.state == Clean
    if was_clean {
      sub.state = Check
    }
    if sub.is_effect {
      enqueue_effect(sub)
    } else if was_clean {
      if sub.as_source is Some(memo_src) {
        mark_check_downstream(memo_src)
      }
    }
  }
}

///|
fn push_dirty(src : SourceNode) -> Unit {
  src.version = src.version + 1UL
  // Snapshot subscriber list? Push only mutates state/pending queue, never subscribers.
  for sub in src.subscribers {
    if sub.disposed {
      continue
    }
    let was_clean = sub.state == Clean
    sub.state = Dirty
    if sub.is_effect {
      enqueue_effect(sub)
    } else if was_clean {
      if sub.as_source is Some(memo_src) {
        mark_check_downstream(memo_src)
      }
    }
  }
}

///|
/// Pull phase: verify whether `sub` genuinely needs re-evaluation by lazily checking upstream versions.
fn verify_needs_run(sub : SubscriberNode) -> Bool {
  if sub.disposed {
    return false
  }
  match sub.state {
    Clean => false
    Dirty => true
    Check => {
      for entry in sub.deps {
        let (dep_src, recorded_ver) = entry
        let _ = (dep_src.pull)(dep_src)
        if dep_src.version != recorded_ver {
          sub.state = Dirty
          return true
        }
      }
      sub.state = Clean
      false
    }
  }
}

///|
fn flush_pending() -> Unit {
  if runtime.batch_depth > 0 || runtime.flushing {
    return
  }
  if runtime.pending_effects.length() == 0 {
    return
  }
  runtime.flushing = true
  runtime.flush_epoch = runtime.flush_epoch + 1U
  if runtime.flush_epoch == 0U {
    runtime.flush_epoch = 1U
  }
  let epoch = runtime.flush_epoch
  let mut head = 0
  while head < runtime.pending_effects.length() {
    let eff = runtime.pending_effects[head]
    head = head + 1
    eff.queued = false
    if eff.disposed || scope_is_effectively_paused(eff.owner_scope) {
      continue
    }
    if verify_needs_run(eff) {
      let next_pass = if eff.pass_epoch == epoch {
        eff.pass_count + 1
      } else {
        1
      }
      if next_pass > MAX_FLUSH_PASSES {
        emit_diagnostic(
          ReactiveDiagnostic::EffectCycleDetected(
            effect_id=eff.id,
            passes=MAX_FLUSH_PASSES,
          ),
        )
        for rem in head..<runtime.pending_effects.length() {
          runtime.pending_effects[rem].queued = false
        }
        break
      }
      eff.pass_epoch = epoch
      eff.pass_count = next_pass
      (eff.run_effect)(eff)
    }
  }
  runtime.pending_effects.clear()
  runtime.flushing = false
}

///|
/// Group multiple signal writes into a single deduplicated update wave.
pub fn batch(f : () -> Unit) -> Unit {
  runtime.batch_depth = runtime.batch_depth + 1
  f()
  runtime.batch_depth = runtime.batch_depth - 1
  flush_pending()
}

///|
priv struct DirectSignal[T] {
  mut value : T
  persist : ((T) -> Unit)?
  source : SourceNode
}

///|
priv enum SignalBacking[T] {
  Direct(DirectSignal[T])
  Lens(
    get~ : () -> T,
    peek~ : () -> T,
    set~ : (T, String) -> Unit,
    set_unchecked~ : (T, String) -> Unit,
    source~ : SourceNode,
  )
}

///|
/// Fine-grained writable reactive signal (supports direct storage or a two-way field lens).
struct Signal[T] {
  backing : SignalBacking[T]
  key : String?
  ephemeral : Bool
}

///|
/// Read-only projection of a `Signal[T]` preventing external `.set()` / `.update()` mutations.
struct ReadonlySignal[T] {
  inner : Signal[T]
}

///|
/// Wrap a writable `Signal[T]` into a read-only `ReadonlySignal[T]` view.
pub fn[T] Signal::as_readonly(self : Signal[T]) -> ReadonlySignal[T] {
  { inner: self, }
}

///|
/// Read the current value of this read-only signal and register a reactive dependency.
pub fn[T] ReadonlySignal::get(self : ReadonlySignal[T]) -> T {
  self.inner.get()
}

///|
/// Read the current value of this read-only signal without tracking a dependency.
pub fn[T] ReadonlySignal::peek(self : ReadonlySignal[T]) -> T {
  self.inner.peek()
}

///|
/// Return the optional HMR slot key associated with the underlying signal.
pub fn[T] ReadonlySignal::slot_key(self : ReadonlySignal[T]) -> String? {
  self.inner.slot_key()
}

///|
/// Return the number of active subscribers observing the underlying signal.
pub fn[T] ReadonlySignal::subscriber_count(self : ReadonlySignal[T]) -> Int32 {
  self.inner.subscriber_count()
}

///|
fn[T] make_direct_signal(
  value : T,
  key : String?,
  ephemeral : Bool,
  persist : ((T) -> Unit)?,
  source : SourceNode,
) -> Signal[T] {
  { backing: Direct({ value, persist, source, }), key, ephemeral, }
}

///|
fn new_leaf_source() -> SourceNode {
  let src : SourceNode = {
    id: alloc_reactive_id(),
    version: 0UL,
    subscribers: [],
    pull: fn(_) { false },
  }
  register_scope_owned_source(src)
  src
}

///|
/// Create a reactive signal initialized with `initial`.
pub fn[T] use_signal(initial : T) -> Signal[T] {
  let source = new_leaf_source()
  register_tracked_signal(source, None)
  make_direct_signal(initial, None, false, None, source)
}

///|
/// Create a keyed reactive signal bound to a stable slot key.
pub fn[T] use_signal_keyed(key : String, initial : T) -> Signal[T] {
  let source = new_leaf_source()
  register_tracked_signal(source, Some(key))
  make_direct_signal(initial, Some(key), false, None, source)
}

///|
/// Create a retained keyed signal synchronized with the externalized host state store in Dev mode.
/// When `init_hash != 0UL` (injected automatically by `hmr_injector`), changing the source initial-value
/// expression resets this signal to the new initial value on hot reload while unchanged initializers
/// preserve live mutated state.
/// On Native Release builds without an active external store, this incurs zero serialization overhead.
pub fn[T : StateCodec] use_signal_retained(
  key : String,
  initial : T,
  init_hash~ : UInt64 = 0UL,
) -> Signal[T] {
  if !has_active_external_store() {
    let source = new_leaf_source()
    register_tracked_signal(source, Some(key))
    return make_direct_signal(initial, Some(key), false, None, source)
  }
  let path = current_instance_path()
  let base_tag = initial.state_type_tag()
  let type_tag = if init_hash != 0UL {
    "\{base_tag}@\{init_hash}"
  } else {
    base_tag
  }
  let restored = match external_state_get(path, key, type_tag) {
    StateLookup::Hit(bytes) =>
      match initial.decode_state(bytes) {
        Some(v) => v
        None => {
          external_state_set(path, key, type_tag, initial.encode_state())
          initial
        }
      }
    StateLookup::Miss | StateLookup::TypeMismatch => {
      external_state_set(path, key, type_tag, initial.encode_state())
      initial
    }
  }
  let source = new_leaf_source()
  register_tracked_signal(source, Some(key))
  make_direct_signal(
    restored,
    Some(key),
    false,
    Some(fn(next) {
      external_state_set(path, key, type_tag, next.encode_state())
    }),
    source,
  )
}

///|
/// Create a JSON-serialized retained keyed signal for structured application state across HMR.
/// Supports optional `init_hash` for initial-value-aware hot reset.
pub fn[T : ToJson + @json.FromJson] use_signal_json(
  key : String,
  type_tag : String,
  initial : T,
  init_hash~ : UInt64 = 0UL,
) -> Signal[T] {
  if !has_active_external_store() {
    let source = new_leaf_source()
    register_tracked_signal(source, Some(key))
    return make_direct_signal(initial, Some(key), false, None, source)
  }
  let path = current_instance_path()
  let full_tag = if init_hash != 0UL {
    "json:\{type_tag}@\{init_hash}"
  } else {
    "json:\{type_tag}"
  }
  let encode = fn(v : T) -> Bytes {
    @utf8.encode(ToJson::to_json(v).stringify())
  }
  let restored = match external_state_get(path, key, full_tag) {
    StateLookup::Hit(bytes) => {
      let decoded : T? = try {
        let text = @utf8.decode(bytes[:])
        let parsed = @json.parse(text)
        Some(@json.from_json(parsed))
      } catch {
        _ => None
      }
      match decoded {
        Some(v) => v
        None => {
          external_state_set(path, key, full_tag, encode(initial))
          initial
        }
      }
    }
    StateLookup::Miss | StateLookup::TypeMismatch => {
      external_state_set(path, key, full_tag, encode(initial))
      initial
    }
  }
  let source = new_leaf_source()
  register_tracked_signal(source, Some(key))
  make_direct_signal(
    restored,
    Some(key),
    false,
    Some(fn(next) { external_state_set(path, key, full_tag, encode(next)) }),
    source,
  )
}

///|
/// Unified zero-boilerplate retained state hook powered by MoonBit compiler trait dispatch
/// (`ToJson + @json.FromJson`, e.g. via `#derive(ToJson, FromJson)` or built-in scalars/arrays).
/// On Native Release builds without an external HMR state store, incurs zero serialization overhead.
pub fn[T : ToJson + @json.FromJson] use_state(
  key : String,
  initial : T,
  type_tag~ : String = "",
  init_hash~ : UInt64 = 0UL,
) -> Signal[T] {
  let tag = if type_tag.length() > 0 { type_tag } else { "state:\{key}" }
  use_signal_json(key, tag, initial, init_hash~)
}

///|
/// Create an ephemeral signal explicitly excluded from HMR state persistence.
pub fn[T] use_ephemeral(init : () -> T) -> Signal[T] {
  let source = new_leaf_source()
  register_tracked_signal(source, None)
  make_direct_signal(init(), None, true, None, source)
}

///|
fn[T] Signal::source_node(self : Signal[T]) -> SourceNode {
  match self.backing {
    Direct(d) => d.source
    Lens(source~, ..) => source
  }
}

///|
/// Create a two-way field lens `Signal[U]` derived from a parent `Signal[T]`.
/// Reads delegate to `self.get()` (tracking the parent signal), and writes route back
/// through `self.set(set(self.peek(), next))` with structural equality cutoff so existing
/// `ui_widgets` inputs (`switch_toggle`, `text_input`, etc.) bind directly to struct fields.
pub fn[T : Eq, U : Eq] Signal::lens(
  self : Signal[T],
  get~ : (T) -> U,
  set~ : (T, U) -> T,
) -> Signal[U] {
  let parent = self
  let source = parent.source_node()
  {
    backing: Lens(
      get=fn() { get(parent.get()) },
      peek=fn() { get(parent.peek()) },
      set=fn(next_u, loc) {
        let cur_t = parent.peek()
        if get(cur_t) == next_u {
          return
        }
        parent.set(set(cur_t, next_u), loc~)
      },
      set_unchecked=fn(next_u, loc) {
        let cur_t = parent.peek()
        parent.set(set(cur_t, next_u), loc~)
      },
      source~,
    ),
    key: parent.key,
    ephemeral: parent.ephemeral,
  }
}

///|
/// Read the current value and register dependency if inside an effect or memo.
/// When Dev/Headless diagnostics are enabled, warns if called directly inside a component scope
/// without an active observer or `untracked(...)` wrapper.
pub fn[T] Signal::get(self : Signal[T]) -> T {
  match self.backing {
    Direct(d) => {
      if runtime.diagnostics_enabled &&
        runtime.scope_stack.length() > 0 &&
        runtime.tracking_stack.length() == 0 {
        emit_diagnostic(
          ReactiveDiagnostic::UntrackedRead(
            instance_path=current_instance_path(),
            slot_key=self.key,
          ),
        )
      }
      track_source(d.source)
      d.value
    }
    Lens(get~, ..) => get()
  }
}

///|
/// Read the current value without tracking a reactive dependency.
pub fn[T] Signal::peek(self : Signal[T]) -> T {
  match self.backing {
    Direct(d) => d.value
    Lens(peek~, ..) => peek()
  }
}

///|
/// Return the optional HMR slot key associated with this signal.
pub fn[T] Signal::slot_key(self : Signal[T]) -> String? {
  self.key
}

///|
/// Return whether this signal is marked ephemeral.
pub fn[T] Signal::is_ephemeral(self : Signal[T]) -> Bool {
  self.ephemeral
}

///|
/// Return the number of active subscribers currently observing this signal.
pub fn[T] Signal::subscriber_count(self : Signal[T]) -> Int32 {
  self.source_node().subscribers.length()
}

///|
fn record_mutation_trace(
  sig_id : UInt32,
  key : String?,
  loc : String,
  effects_ran : Int32,
) -> Unit {
  let label = match key {
    Some(k) => k
    None => "sig#\{sig_id}"
  }
  let path = current_instance_path()
  if runtime.trace_events.length() < 256 {
    runtime.trace_events.push({
      signal_id: sig_id,
      label,
      instance_path: path,
      source_loc: loc,
      effects_ran,
    })
  }
  target_report_signal_trace(label, path, loc, effects_ran)
}

///|
/// Replace the signal value and notify subscribers (skipping structurally equal values).
pub fn[T : Eq] Signal::set(
  self : Signal[T],
  next : T,
  loc~ : String = "",
) -> Unit {
  match self.backing {
    Direct(d) => {
      if d.value == next {
        return
      }
      let tracing = is_trace_enabled()
      let before_runs = runtime.effect_runs_total
      d.value = next
      if d.persist is Some(save) {
        save(next)
      }
      push_dirty(d.source)
      flush_pending()
      if tracing {
        record_mutation_trace(
          d.source.id,
          self.key,
          loc,
          runtime.effect_runs_total - before_runs,
        )
      }
    }
    Lens(set~, ..) => set(next, loc)
  }
}

///|
/// Replace the signal value unconditionally (for types without `Eq`).
pub fn[T] Signal::set_unchecked(
  self : Signal[T],
  next : T,
  loc~ : String = "",
) -> Unit {
  match self.backing {
    Direct(d) => {
      let tracing = is_trace_enabled()
      let before_runs = runtime.effect_runs_total
      d.value = next
      if d.persist is Some(save) {
        save(next)
      }
      push_dirty(d.source)
      flush_pending()
      if tracing {
        record_mutation_trace(
          d.source.id,
          self.key,
          loc,
          runtime.effect_runs_total - before_runs,
        )
      }
    }
    Lens(set_unchecked~, ..) => set_unchecked(next, loc)
  }
}

///|
/// Transform the signal value with a pure updater function without creating a tracking dependency.
pub fn[T : Eq] Signal::update(
  self : Signal[T],
  f : (T) -> T,
  loc~ : String = "",
) -> Unit {
  self.set(f(self.peek()), loc~)
}

///|
/// Handle to a reactive side-effect subscription.
struct Effect {
  sub : SubscriberNode
}

///|
/// Dispose this effect, run its active per-run cleanups, and immediately detach all upstream dependencies.
pub fn Effect::dispose(self : Effect) -> Unit {
  if self.sub.disposed {
    return
  }
  self.sub.disposed = true
  unregister_tracked_sub(self.sub.id)
  run_sub_cleanups_lifo(self.sub)
  detach_deps(self.sub)
  self.sub.as_source = None
  self.sub.run_effect = fn(_) {  }
}

///|
/// Register an effect that runs immediately and re-runs whenever tracked signals or memos change.
/// Cleanups registered via `on_cleanup` inside `run` execute before each re-run and on disposal.
pub fn use_effect(run : () -> Unit) -> Effect {
  let id = alloc_reactive_id()
  let owner_scope = current_scope_opt()
  let execute = fn(sub : SubscriberNode) {
    if sub.disposed {
      return
    }
    runtime.effect_runs_total = runtime.effect_runs_total + 1
    run_sub_cleanups_lifo(sub)
    sub.dep_cursor = 0
    sub.state = Clean
    runtime.tracking_stack.push(Some(sub))
    runtime.effect_cleanup_stack.push(Some(sub.cleanups))
    let pushed_scope = match owner_scope {
      Some(sc) => {
        runtime.scope_stack.push(sc)
        true
      }
      None => false
    }
    run()
    if pushed_scope {
      let _ = runtime.scope_stack.pop()
    }
    let _ = runtime.effect_cleanup_stack.pop()
    let _ = runtime.tracking_stack.pop()
    trim_unused_deps(sub)
  }
  let sub : SubscriberNode = {
    id,
    is_effect: true,
    owner_scope,
    state: Dirty,
    disposed: false,
    deps: [],
    dep_cursor: 0,
    queued: false,
    pass_epoch: 0U,
    pass_count: 0,
    as_source: None,
    run_effect: execute,
    cleanups: [],
  }
  let effect : Effect = { sub, }
  register_tracked_sub(sub, "effect")
  register_scope_owned_effect(owner_scope, sub)
  // Register disposal with enclosing effect run or enclosing ReactiveScope.
  on_cleanup(fn() { effect.dispose() })
  if !scope_is_effectively_paused(owner_scope) {
    execute(sub)
  }
  effect
}

///|
/// Explicit watcher: tracks reactive dependencies ONLY inside `source`, runs `cb(next, prev)`
/// inside an `untracked(...)` barrier (preventing accidental feedback loops), and binds any
/// `on_cleanup` registered inside `cb` to the next invocation or disposal.
/// Defaults to lazy (`immediate=false`), firing only when `source()` changes to a non-equal value.
pub fn[T : Eq] use_watch(
  source : () -> T,
  cb : (T, T?) -> Unit,
  immediate~ : Bool = false,
  once~ : Bool = false,
) -> Effect {
  let memo = use_memo(source)
  let prev : Ref[T?] = Ref(None)
  let fired : Ref[Bool] = Ref(false)
  let eff_ref : Ref[Effect?] = Ref(None)
  let eff = use_effect(fn() {
    if once && fired.val {
      return
    }
    let next = memo.get()
    match prev.val {
      None => {
        prev.val = Some(next)
        if immediate {
          fired.val = true
          untracked(fn() { cb(next, None) })
          if once {
            memo.dispose()
            if eff_ref.val is Some(e) {
              e.dispose()
            }
          }
        }
      }
      Some(old) =>
        if old != next {
          prev.val = Some(next)
          fired.val = true
          untracked(fn() { cb(next, Some(old)) })
          if once {
            memo.dispose()
            if eff_ref.val is Some(e) {
              e.dispose()
            }
          }
        }
    }
  })
  eff_ref.val = Some(eff)
  if once && fired.val {
    memo.dispose()
    eff.dispose()
  }
  on_cleanup(fn() { memo.dispose() })
  eff
}

///|
/// Two-source explicit watcher convenience wrapper over `use_watch`.
pub fn[A : Eq, B : Eq] use_watch2(
  source_a : () -> A,
  source_b : () -> B,
  cb : ((A, B), (A, B)?) -> Unit,
  immediate~ : Bool = false,
  once~ : Bool = false,
) -> Effect {
  use_watch(fn() { (source_a(), source_b()) }, cb, immediate~, once~)
}

///|
/// Lazy Push-Pull cached derived computation with structural equality cutoff and zero-glitch diamonds.
struct Memo[T] {
  value : Ref[T?]
  source : SourceNode
  sub : SubscriberNode
}

///|
/// Create a lazy cached derived computation that recomputes only on demand when dependencies change.
pub fn[T : Eq] use_memo(compute : () -> T) -> Memo[T] {
  let id = alloc_reactive_id()
  let owner_scope = current_scope_opt()
  let value_ref : Ref[T?] = Ref(None)
  let sub : SubscriberNode = {
    id,
    is_effect: false,
    owner_scope,
    state: Dirty,
    disposed: false,
    deps: [],
    dep_cursor: 0,
    queued: false,
    pass_epoch: 0U,
    pass_count: 0,
    as_source: None,
    run_effect: fn(_) {  },
    cleanups: [],
  }
  let pull_fn = fn(src : SourceNode) -> Bool {
    if sub.disposed {
      return false
    }
    if value_ref.val is Some(_) && !verify_needs_run(sub) {
      return false
    }
    sub.dep_cursor = 0
    sub.state = Clean
    runtime.tracking_stack.push(Some(sub))
    runtime.effect_cleanup_stack.push(None)
    let pushed_scope = match owner_scope {
      Some(sc) => {
        runtime.scope_stack.push(sc)
        true
      }
      None => false
    }
    let next_val = compute()
    if pushed_scope {
      let _ = runtime.scope_stack.pop()
    }
    let _ = runtime.effect_cleanup_stack.pop()
    let _ = runtime.tracking_stack.pop()
    trim_unused_deps(sub)
    match value_ref.val {
      Some(prev_val) =>
        if prev_val == next_val {
          false
        } else {
          value_ref.val = Some(next_val)
          src.version = src.version + 1UL
          true
        }
      None => {
        value_ref.val = Some(next_val)
        false
      }
    }
  }
  let source : SourceNode = {
    id: alloc_reactive_id(),
    version: 0UL,
    subscribers: [],
    pull: pull_fn,
  }
  register_scope_owned_source(source)
  sub.as_source = Some(source)
  let memo : Memo[T] = { value: value_ref, source, sub, }
  register_tracked_sub(sub, "memo")
  on_cleanup(fn() { memo.dispose() })
  memo
}

///|
/// Return whether this memo has been disposed (either explicitly or by its enclosing `ReactiveScope`).
pub fn[T] Memo::is_disposed(self : Memo[T]) -> Bool {
  self.sub.disposed
}

///|
/// Read the memoized value (lazily recomputing if dirty) and register dependency if tracked.
pub fn[T] Memo::get(self : Memo[T]) -> T {
  if self.sub.disposed && runtime.diagnostics_enabled {
    emit_diagnostic(ReactiveDiagnostic::DisposedMemoRead(memo_id=self.sub.id))
  }
  let _ = (self.source.pull)(self.source)
  track_source(self.source)
  match self.value.val {
    Some(v) => v
    None => abort("Memo::get evaluated without producing a value")
  }
}

///|
/// Read the memoized value without registering a reactive dependency.
pub fn[T] Memo::peek(self : Memo[T]) -> T {
  if self.sub.disposed && runtime.diagnostics_enabled {
    emit_diagnostic(ReactiveDiagnostic::DisposedMemoRead(memo_id=self.sub.id))
  }
  let _ = (self.source.pull)(self.source)
  match self.value.val {
    Some(v) => v
    None => abort("Memo::peek evaluated without producing a value")
  }
}

///|
/// Dispose this memo and immediately detach all upstream dependencies.
/// Retains the last computed snapshot value so leaked closures reading a disposed memo
/// trigger `DisposedMemoRead` diagnostics instead of crashing the host.
pub fn[T] Memo::dispose(self : Memo[T]) -> Unit {
  if self.sub.disposed {
    return
  }
  self.sub.disposed = true
  unregister_tracked_sub(self.sub.id)
  detach_deps(self.sub)
  self.source.subscribers = []
  self.source.pull = fn(_) { false }
  self.sub.as_source = None
  self.sub.run_effect = fn(_) {  }
}

///|
/// O(1) keyed selection fan-out primitive: calling `selector.is_selected(k)` subscribes only to
/// transitions into or out of `k`, waking at most 2 subscribers (previous key + next key) instead of O(N).
struct Selector[K] {
  mut current : K
  sources : Map[K, SourceNode]
  mut prune_threshold : Int32
  mut disposed : Bool
  mut effect : Effect?
}

///|
/// Create an O(1) keyed `Selector[K]` tracking `source`.
pub fn[K : Eq + Hash] use_selector(source : () -> K) -> Selector[K] {
  let initial = untracked(source)
  let sel : Selector[K] = {
    current: initial,
    sources: {},
    prune_threshold: 64,
    disposed: false,
    effect: None,
  }
  let eff = use_effect(fn() {
    let next = source()
    let prev = sel.current
    if prev != next {
      sel.current = next
      batch(fn() {
        if sel.sources.get(prev) is Some(prev_src) {
          push_dirty(prev_src)
        }
        if sel.sources.get(next) is Some(next_src) {
          push_dirty(next_src)
        }
      })
    }
  })
  sel.effect = Some(eff)
  on_cleanup(fn() { sel.dispose() })
  sel
}

///|
/// Check whether `key` is currently selected and subscribe to changes for `key` only (O(1) fan-out).
pub fn[K : Eq + Hash] Selector::is_selected(
  self : Selector[K],
  key : K,
) -> Bool {
  if runtime.diagnostics_enabled &&
    runtime.scope_stack.length() > 0 &&
    runtime.tracking_stack.length() == 0 {
    emit_diagnostic(
      ReactiveDiagnostic::UntrackedRead(
        instance_path=current_instance_path(),
        slot_key=Some("selector"),
      ),
    )
  }
  if !self.disposed {
    let src = match self.sources.get(key) {
      Some(s) => s
      None => {
        if self.sources.length() >= self.prune_threshold {
          let dead_keys : Array[K] = []
          self.sources.each(fn(k, s) {
            if s.subscribers.length() == 0 {
              dead_keys.push(k)
            }
          })
          for dk in dead_keys {
            self.sources.remove(dk)
          }
          let next_thresh = self.sources.length() * 2
          self.prune_threshold = if next_thresh > 64 { next_thresh } else { 64 }
        }
        let s = new_leaf_source()
        self.sources[key] = s
        s
      }
    }
    track_source(src)
  }
  self.current == key
}

///|
/// Check whether `key` is currently selected without registering a reactive dependency.
pub fn[K : Eq] Selector::peek(self : Selector[K], key : K) -> Bool {
  self.current == key
}

///|
/// Return the number of currently tracked per-key subscriber buckets (for diagnostics/tests).
pub fn[K] Selector::tracked_key_count(self : Selector[K]) -> Int32 {
  self.sources.length()
}

///|
/// Dispose this selector and release its internal source map and watcher effect.
pub fn[K] Selector::dispose(self : Selector[K]) -> Unit {
  if self.disposed {
    return
  }
  self.disposed = true
  if self.effect is Some(eff) {
    eff.dispose()
    self.effect = None
  }
  self.sources.clear()
}
