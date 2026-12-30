///|
/// Audit record emitted whenever a store action executes via `store_action` / `store_undoable_action`.
#derive(Eq, Debug)
pub(all) struct StoreActionEvent {
  store_id : String
  action_name : String
  seq : UInt64
}

///|
priv struct StoreRuntime {
  mut next_seq : UInt64
  action_log : Array[StoreActionEvent]
  mut action_observer : ((StoreActionEvent) -> Unit)?
  mut undo_hook : ((String, String, () -> Unit) -> Unit)?
  resetters : Array[() -> Unit]
}

///|
let store_runtime : StoreRuntime = {
  next_seq: 1UL,
  action_log: [],
  action_observer: None,
  undo_hook: None,
  resetters: [],
}

///|
/// Definition handle for a Pinia-style singleton global store backed by a detached `ReactiveScope`
/// and a tree-independent HMR namespace `store:<id>`.
pub struct StoreDefinition[T] {
  id : String
  setup : () -> T
  mut instance : T?
  mut scope : @ui_reactive.ReactiveScope?
}

///|
/// Define a lazily-initialized global store with a stable `id`.
/// Signals created via `@ui_reactive.use_state` inside `setup` are persisted under the
/// global HMR namespace `"store:\{id}"` (independent of component `instance_path`), and all
/// `Memo`s / `Effect`s live inside a `detached` `ReactiveScope` so unmounting the first caller
/// never disposes the store.
pub fn[T] define_store(id : String, setup : () -> T) -> StoreDefinition[T] {
  let def : StoreDefinition[T] = { id, setup, instance: None, scope: None, }
  store_runtime.resetters.push(fn() { def.reset() })
  def
}

///|
/// Access the singleton instance of this store, lazily initializing it inside a detached
/// `ReactiveScope` and `"store:<id>"` HMR instance path on first access.
pub fn[T] StoreDefinition::use_store(self : StoreDefinition[T]) -> T {
  match self.instance {
    Some(inst) => inst
    None => {
      let store_path = "store:\{self.id}"
      let (inst, sc) = @ui_reactive.with_detached_scope(fn() {
        @ui_reactive.with_instance_path(store_path, self.setup)
      })
      self.instance = Some(inst)
      self.scope = Some(sc)
      inst
    }
  }
}

///|
/// Return the unique identifier of this store.
pub fn[T] StoreDefinition::id(self : StoreDefinition[T]) -> String {
  self.id
}

///|
/// Return whether this store has already been lazily initialized.
pub fn[T] StoreDefinition::is_initialized(self : StoreDefinition[T]) -> Bool {
  self.instance is Some(_)
}

///|
/// Dispose this store's detached `ReactiveScope` and clear its cached singleton instance.
pub fn[T] StoreDefinition::reset(self : StoreDefinition[T]) -> Unit {
  if self.scope is Some(sc) {
    sc.dispose()
    self.scope = None
  }
  self.instance = None
}

///|
/// Execute a store mutation action inside a single `@ui_reactive.batch`, recording a
/// `StoreActionEvent` for Dev Inspector / causal diagnostics.
pub fn[R] store_action(
  store_id : String,
  action_name : String,
  run : () -> R,
) -> R {
  let result_ref : Ref[R?] = Ref(None)
  @ui_reactive.batch(fn() { result_ref.val = Some(run()) })
  let seq = store_runtime.next_seq
  store_runtime.next_seq = seq + 1UL
  let evt : StoreActionEvent = { store_id, action_name, seq, }
  if store_runtime.action_log.length() < 256 {
    store_runtime.action_log.push(evt)
  }
  if store_runtime.action_observer is Some(obs) {
    obs(evt)
  }
  result_ref.val.unwrap()
}

///|
/// Execute a store mutation action and register its inverse `undo` closure with the active
/// undo journal hook (e.g. `ui_mcp`'s `AgentActionJournal`), keeping `ui_store` zero-coupled to `ui_mcp`.
pub fn[R] store_undoable_action(
  store_id : String,
  action_name : String,
  do_fn : () -> R,
  undo_fn : () -> Unit,
) -> R {
  let res = store_action(store_id, action_name, do_fn)
  if store_runtime.undo_hook is Some(hook) {
    hook(store_id, action_name, undo_fn)
  }
  res
}

///|
/// Install or clear an observer notified whenever a `store_action` executes.
pub fn set_store_action_observer(
  observer : ((StoreActionEvent) -> Unit)?,
) -> Unit {
  store_runtime.action_observer = observer
}

///|
/// Install or clear an undo journal hook invoked by `store_undoable_action`.
pub fn set_store_undo_hook(
  hook : ((String, String, () -> Unit) -> Unit)?,
) -> Unit {
  store_runtime.undo_hook = hook
}

///|
/// Return a non-destructive copy of recorded `StoreActionEvent`s.
pub fn peek_store_actions() -> Array[StoreActionEvent] {
  store_runtime.action_log.copy()
}

///|
/// Drain and return all recorded `StoreActionEvent`s.
pub fn take_store_actions() -> Array[StoreActionEvent] {
  let out = store_runtime.action_log.copy()
  store_runtime.action_log.clear()
  out
}

///|
/// Reset every defined store and clear action logs (for test isolation).
pub fn reset_all_stores() -> Unit {
  for r in store_runtime.resetters {
    r()
  }
  store_runtime.action_log.clear()
  store_runtime.next_seq = 1UL
}
