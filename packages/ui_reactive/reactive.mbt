///|
/// Internal reactive runtime managing dependency tracking, scopes, and batched updates.
priv struct ReactiveRuntime {
  mut next_id : UInt32
  tracking_stack : Array[Observer]
  scope_stack : Array[ReactiveScope]
  instance_path_stack : Array[String]
  mut batch_depth : Int32
  mut flushing : Bool
  pending_effects : Array[Observer]
  pending_ids : Map[UInt32, Bool]
}

///|
priv struct Observer {
  id : UInt32
  depth : Int32
  run : () -> Unit
  mut disposed : Bool
}

///|
let runtime : ReactiveRuntime = {
  next_id: 1U,
  tracking_stack: [],
  scope_stack: [],
  instance_path_stack: [],
  batch_depth: 0,
  flushing: false,
  pending_effects: [],
  pending_ids: {},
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
/// Ownership scope tracking effects and cleanup callbacks for deterministic disposal.
pub struct ReactiveScope {
  mut disposed : Bool
  cleanups : Array[() -> Unit]
  children : Array[ReactiveScope]
}

///|
/// Create a new reactive scope, attaching it to the current parent scope if active.
pub fn ReactiveScope::new() -> ReactiveScope {
  let scope : ReactiveScope = { disposed: false, cleanups: [], children: [], }
  if runtime.scope_stack.length() > 0 {
    let parent = runtime.scope_stack[runtime.scope_stack.length() - 1]
    parent.children.push(scope)
  }
  scope
}

///|
/// Dispose this scope, all nested child scopes, and run registered cleanup hooks.
pub fn ReactiveScope::dispose(self : ReactiveScope) -> Unit {
  if self.disposed {
    return
  }
  self.disposed = true
  for i = self.children.length() - 1; i >= 0; i = i - 1 {
    self.children[i].dispose()
  }
  self.children.clear()
  for i = self.cleanups.length() - 1; i >= 0; i = i - 1 {
    self.cleanups[i]()
  }
  self.cleanups.clear()
}

///|
/// Run a closure within an explicit `ReactiveScope`, returning both result and scope.
pub fn[T] with_scope(f : () -> T) -> (T, ReactiveScope) {
  let scope = ReactiveScope::new()
  runtime.scope_stack.push(scope)
  let result = f()
  let _ = runtime.scope_stack.pop()
  (result, scope)
}

///|
/// Register a cleanup callback on the current active `ReactiveScope`.
pub fn on_cleanup(cleanup : () -> Unit) -> Unit {
  if runtime.scope_stack.length() > 0 {
    let current = runtime.scope_stack[runtime.scope_stack.length() - 1]
    current.cleanups.push(cleanup)
  }
}

///|
fn schedule_observer(obs : Observer) -> Unit {
  if obs.disposed {
    return
  }
  if runtime.pending_ids.contains(obs.id) {
    return
  }
  runtime.pending_ids[obs.id] = true
  runtime.pending_effects.push(obs)
}

///|
fn flush_pending() -> Unit {
  if runtime.batch_depth > 0 || runtime.flushing {
    return
  }
  runtime.flushing = true
  while runtime.pending_effects.length() > 0 {
    // Select the lowest topological depth observer so all upstream memos settle before effects.
    let mut best_idx = 0
    for i in 1..<runtime.pending_effects.length() {
      if runtime.pending_effects[i].depth <
        runtime.pending_effects[best_idx].depth {
        best_idx = i
      }
    }
    let obs = runtime.pending_effects.remove(best_idx)
    runtime.pending_ids.remove(obs.id)
    if !obs.disposed {
      (obs.run)()
    }
  }
  runtime.flushing = false
}

///|
/// Group multiple signal writes into a single deduplicated topological update.
pub fn batch(f : () -> Unit) -> Unit {
  runtime.batch_depth = runtime.batch_depth + 1
  f()
  runtime.batch_depth = runtime.batch_depth - 1
  flush_pending()
}

///|
/// Fine-grained writable reactive signal.
struct Signal[T] {
  mut value : T
  key : String?
  ephemeral : Bool
  persist : ((T) -> Unit)?
  subscribers : Map[UInt32, Observer]
}

///|
/// Create a reactive signal initialized with `initial`.
pub fn[T] use_signal(initial : T) -> Signal[T] {
  {
    value: initial,
    key: None,
    ephemeral: false,
    persist: None,
    subscribers: {},
  }
}

///|
/// Create a keyed reactive signal bound to a stable slot key.
pub fn[T] use_signal_keyed(key : String, initial : T) -> Signal[T] {
  {
    value: initial,
    key: Some(key),
    ephemeral: false,
    persist: None,
    subscribers: {},
  }
}

///|
/// Create a retained keyed signal synchronized with the externalized host state store in Dev mode.
/// On Native Release builds without an active external store, this incurs zero serialization overhead.
pub fn[T : StateCodec] use_signal_retained(
  key : String,
  initial : T,
) -> Signal[T] {
  if !has_active_external_store() {
    return {
      value: initial,
      key: Some(key),
      ephemeral: false,
      persist: None,
      subscribers: {},
    }
  }
  let path = current_instance_path()
  let type_tag = initial.state_type_tag()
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
  {
    value: restored,
    key: Some(key),
    ephemeral: false,
    persist: Some(fn(next) {
      external_state_set(path, key, type_tag, next.encode_state())
    }),
    subscribers: {},
  }
}

///|
/// Create a JSON-serialized retained keyed signal for structured application state across HMR.
pub fn[T : ToJson + @json.FromJson] use_signal_json(
  key : String,
  type_tag : String,
  initial : T,
) -> Signal[T] {
  if !has_active_external_store() {
    return {
      value: initial,
      key: Some(key),
      ephemeral: false,
      persist: None,
      subscribers: {},
    }
  }
  let path = current_instance_path()
  let full_tag = "json:\{type_tag}"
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
  {
    value: restored,
    key: Some(key),
    ephemeral: false,
    persist: Some(fn(next) {
      external_state_set(path, key, full_tag, encode(next))
    }),
    subscribers: {},
  }
}

///|
/// Create an ephemeral signal explicitly excluded from HMR state persistence.
pub fn[T] use_ephemeral(init : () -> T) -> Signal[T] {
  { value: init(), key: None, ephemeral: true, persist: None, subscribers: {}, }
}

///|
/// Read the current value and register dependency if inside an effect or memo.
pub fn[T] Signal::get(self : Signal[T]) -> T {
  if runtime.tracking_stack.length() > 0 {
    let obs = runtime.tracking_stack[runtime.tracking_stack.length() - 1]
    if !obs.disposed {
      self.subscribers[obs.id] = obs
    }
  }
  self.value
}

///|
/// Read the current value without tracking a reactive dependency.
pub fn[T] Signal::peek(self : Signal[T]) -> T {
  self.value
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
/// Replace the signal value and notify subscribers (skipping equal values).
pub fn[T : Eq] Signal::set(self : Signal[T], next : T) -> Unit {
  if self.value == next {
    return
  }
  self.value = next
  if self.persist is Some(save) {
    save(next)
  }
  self.notify()
}

///|
/// Replace the signal value unconditionally (for types without `Eq`).
pub fn[T] Signal::set_unchecked(self : Signal[T], next : T) -> Unit {
  self.value = next
  if self.persist is Some(save) {
    save(next)
  }
  self.notify()
}

///|
/// Transform the signal value with a pure updater function.
pub fn[T : Eq] Signal::update(self : Signal[T], f : (T) -> T) -> Unit {
  self.set(f(self.value))
}

///|
fn[T] Signal::notify(self : Signal[T]) -> Unit {
  let stale : Array[UInt32] = []
  let active : Array[Observer] = []
  self.subscribers.each(fn(id, obs) {
    if obs.disposed {
      stale.push(id)
    } else {
      active.push(obs)
    }
  })
  for id in stale {
    self.subscribers.remove(id)
  }
  for obs in active {
    schedule_observer(obs)
  }
  flush_pending()
}

///|
/// Handle to a reactive side-effect subscription.
struct Effect {
  observer : Observer
}

///|
/// Dispose this effect so future signal mutations no longer invoke it.
pub fn Effect::dispose(self : Effect) -> Unit {
  self.observer.disposed = true
}

///|
/// Register an effect that runs immediately and re-runs whenever tracked signals change.
pub fn use_effect(run : () -> Unit) -> Effect {
  let depth = runtime.tracking_stack.length() + 100
  let id = alloc_reactive_id()
  let obs_ref : Ref[Observer?] = Ref(None)
  let execute = fn() {
    match obs_ref.val {
      Some(obs) =>
        if !obs.disposed {
          runtime.tracking_stack.push(obs)
          run()
          let _ = runtime.tracking_stack.pop()
        }
      None => ()
    }
  }
  let observer : Observer = { id, depth, run: execute, disposed: false, }
  obs_ref.val = Some(observer)
  let effect : Effect = { observer, }
  on_cleanup(fn() { effect.dispose() })
  execute()
  effect
}

///|
/// Cached derived reactive computation with equality deduplication.
struct Memo[T] {
  inner : Signal[T]
  observer : Observer
}

///|
/// Create a cached derived computation that updates downstream observers only on change.
pub fn[T : Eq] use_memo(compute : () -> T) -> Memo[T] {
  let depth = runtime.tracking_stack.length() + 1
  let id = alloc_reactive_id()
  let obs_ref : Ref[Observer?] = Ref(None)
  let signal_ref : Ref[Signal[T]?] = Ref(None)
  let recompute = fn() {
    match obs_ref.val {
      Some(obs) =>
        if !obs.disposed {
          runtime.tracking_stack.push(obs)
          let next_val = compute()
          let _ = runtime.tracking_stack.pop()
          match signal_ref.val {
            Some(sig) => sig.set(next_val)
            None => ()
          }
        }
      None => ()
    }
  }
  let observer : Observer = { id, depth, run: recompute, disposed: false, }
  obs_ref.val = Some(observer)
  runtime.tracking_stack.push(observer)
  let initial = compute()
  let _ = runtime.tracking_stack.pop()
  let inner = use_signal(initial)
  signal_ref.val = Some(inner)
  on_cleanup(fn() { observer.disposed = true })
  { inner, observer, }
}

///|
/// Read the memoized value and register dependency if tracked.
pub fn[T] Memo::get(self : Memo[T]) -> T {
  self.inner.get()
}

///|
/// Dispose this memo's upstream subscription.
pub fn[T] Memo::dispose(self : Memo[T]) -> Unit {
  self.observer.disposed = true
}
