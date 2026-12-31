///|
/// Audit record emitted whenever a store action executes via `store_action` / `store_undoable_action`.
#derive(Eq, Debug)
pub(all) struct StoreActionEvent {
  store_id : String
  action_name : String
  seq : UInt64
}

///|
priv struct StoreFieldEntry {
  key : String
  read_json : () -> @json.Json
  write_json : (@json.Json) -> Bool
}

///|
priv struct StoreCustomSnapshot {
  serialize : () -> @json.Json
  hydrate : (@json.Json) -> Bool
}

///|
priv struct StoreRecord {
  id : String
  fields : Array[StoreFieldEntry]
  custom_snapshots : Array[StoreCustomSnapshot]
  meta : Map[String, String]
  state_listeners : Array[(String, @json.Json) -> Unit]
  dispose_callbacks : Array[() -> Unit]
}

///|
fn StoreRecord::new(id : String) -> StoreRecord {
  {
    id,
    fields: [],
    custom_snapshots: [],
    meta: Map([]),
    state_listeners: [],
    dispose_callbacks: [],
  }
}

///|
fn path_allowed(key : String, paths : Array[String]?) -> Bool {
  match paths {
    None => true
    Some(allow) => {
      for p in allow {
        if p == key {
          return true
        }
      }
      false
    }
  }
}

///|
fn filter_json_object(
  obj : Map[String, @json.Json],
  paths : Array[String]?,
) -> Map[String, @json.Json] {
  match paths {
    None => obj.copy()
    Some(_) => {
      let out : Map[String, @json.Json] = Map([])
      obj.each(fn(k, v) { if path_allowed(k, paths) { out[k] = v } })
      out
    }
  }
}

///|
fn StoreRecord::notify_state_change(
  self : StoreRecord,
  key : String,
  value : @json.Json,
) -> Unit {
  let snapshot = self.state_listeners.copy()
  for cb in snapshot {
    cb(key, value)
  }
}

///|
fn StoreRecord::take_snapshot(
  self : StoreRecord,
  paths : Array[String]?,
) -> @json.Json {
  if self.fields.is_empty() && self.custom_snapshots.length() == 1 {
    let raw = (self.custom_snapshots[0].serialize)()
    match raw {
      Object(obj) =>
        match paths {
          None => raw
          Some(_) => @json.Json::object(filter_json_object(obj, paths))
        }
      _ => raw
    }
  } else {
    let out : Map[String, @json.Json] = Map([])
    for field in self.fields {
      if path_allowed(field.key, paths) {
        out[field.key] = (field.read_json)()
      }
    }
    for custom in self.custom_snapshots {
      match (custom.serialize)() {
        Object(obj) =>
          obj.each(fn(k, v) { if path_allowed(k, paths) { out[k] = v } })
        _ => ()
      }
    }
    @json.Json::object(out)
  }
}

///|
fn StoreRecord::apply_hydrate(
  self : StoreRecord,
  payload : @json.Json,
  paths : Array[String]?,
) -> Bool {
  let ok_ref = Ref(false)
  let had_error = Ref(false)
  @ui_reactive.batch(fn() {
    match payload {
      Object(obj) => {
        for field in self.fields {
          if path_allowed(field.key, paths) {
            if obj.get(field.key) is Some(v) {
              if (field.write_json)(v) {
                ok_ref.val = true
              } else {
                had_error.val = true
              }
            }
          }
        }
        if !self.custom_snapshots.is_empty() {
          let custom_payload = match paths {
            None => payload
            Some(_) => @json.Json::object(filter_json_object(obj, paths))
          }
          for custom in self.custom_snapshots {
            if (custom.hydrate)(custom_payload) {
              ok_ref.val = true
            } else {
              had_error.val = true
            }
          }
        }
      }
      _ =>
        for custom in self.custom_snapshots {
          if (custom.hydrate)(payload) {
            ok_ref.val = true
          } else {
            had_error.val = true
          }
        }
    }
  })
  ok_ref.val && !had_error.val
}

///|
fn StoreRecord::to_plugin_context(self : StoreRecord) -> StorePluginContext {
  {
    store_id: self.id,
    snapshot: fn(paths) { self.take_snapshot(paths) },
    hydrate: fn(payload, paths) { self.apply_hydrate(payload, paths) },
    on_state_change: fn(cb) { self.state_listeners.push(cb) },
    get_meta: fn(k) { self.meta.get(k) },
    on_dispose: fn(cb) { self.dispose_callbacks.push(cb) },
  }
}

///|
/// Unified handle passed to `StorePlugin` hooks to inspect/hydrate state, subscribe to
/// field mutations, read store metadata, and register disposal callbacks.
pub struct StorePluginContext {
  store_id : String
  snapshot : (Array[String]?) -> @json.Json
  hydrate : (@json.Json, Array[String]?) -> Bool
  on_state_change : ((String, @json.Json) -> Unit) -> Unit
  get_meta : (String) -> String?
  on_dispose : (() -> Unit) -> Unit
}

///|
/// Pinia-style store plugin contract for cross-cutting persistence, logging, time-travel,
/// telemetry, or DevTools extensions.
pub(all) struct StorePlugin {
  name : String
  on_init : (StorePluginContext) -> Unit
  on_before_action : ((StoreActionEvent, StorePluginContext) -> Unit)?
  on_after_action : ((StoreActionEvent, StorePluginContext) -> Unit)?
  on_reset : ((StorePluginContext) -> Unit)?
}

///|
priv struct ActiveStoreEntry {
  ctx : StorePluginContext
  plugins : Array[StorePlugin]
  record : StoreRecord
}

///|
priv struct StoreRuntime {
  mut next_seq : UInt64
  action_log : Array[StoreActionEvent]
  mut action_observer : ((StoreActionEvent) -> Unit)?
  mut undo_hook : ((String, String, () -> Unit) -> Unit)?
  resetters : Array[() -> Unit]
  global_plugins : Array[StorePlugin]
  active_stores : Map[String, ActiveStoreEntry]
  setup_stack : Array[StoreRecord]
}

///|
let store_runtime : StoreRuntime = {
  next_seq: 1UL,
  action_log: [],
  action_observer: None,
  undo_hook: None,
  resetters: [],
  global_plugins: [],
  active_stores: Map([]),
  setup_stack: [],
}

///|
fn current_setup_record() -> StoreRecord? {
  let len = store_runtime.setup_stack.length()
  if len == 0 {
    None
  } else {
    Some(store_runtime.setup_stack[len - 1])
  }
}

///|
/// Declare a reactive, HMR-retained field inside `define_store`'s `setup` closure and register
/// its type-erased JSON serialization/hydration bridge with the active `StorePluginContext`.
pub fn[T : Eq + ToJson + @json.FromJson] use_store_field(
  key : String,
  initial : T,
) -> @ui_reactive.Signal[T] {
  let sig = @ui_reactive.use_state(key, initial)
  if current_setup_record() is Some(rec) {
    let field_entry : StoreFieldEntry = {
      key,
      read_json: fn() { ToJson::to_json(sig.peek()) },
      write_json: fn(j) {
        try {
          let parsed : T = @json.from_json(j)
          sig.set(parsed)
          true
        } catch {
          _ => false
        }
      },
    }
    rec.fields.push(field_entry)
    let _ = @ui_reactive.use_watch(fn() { sig.get() }, fn(next, _prev) {
      rec.notify_state_change(key, ToJson::to_json(next))
    })
  }
  sig
}

///|
/// Register a whole-store JSON serializer/hydrator inside `define_store`'s `setup` closure
/// (ideal for stores backed by a single large struct `Signal[AppState]`).
pub fn register_store_snapshot(
  serialize~ : () -> @json.Json,
  hydrate~ : (@json.Json) -> Bool,
) -> Unit {
  if current_setup_record() is Some(rec) {
    rec.custom_snapshots.push({ serialize, hydrate, })
  }
}

///|
/// Attach string metadata to the active store inside `define_store`'s `setup` closure
/// (e.g. `set_store_meta("persist", "true")` or `set_store_meta("persist_key", "user_prefs")`).
pub fn set_store_meta(key : String, value : String) -> Unit {
  if current_setup_record() is Some(rec) {
    rec.meta[key] = value
  }
}

///|
/// Register a global `StorePlugin` applied to every subsequently initialized store.
pub fn register_store_plugin(plugin : StorePlugin) -> Unit {
  store_runtime.global_plugins.push(plugin)
}

///|
/// Remove all globally registered `StorePlugin`s (useful for test isolation).
pub fn clear_store_plugins() -> Unit {
  store_runtime.global_plugins.clear()
}

///|
/// Definition handle for a Pinia-style singleton global store backed by a detached `ReactiveScope`
/// and a tree-independent HMR namespace `store:<id>`.
pub struct StoreDefinition[T] {
  id : String
  plugins : Array[StorePlugin]
  setup : () -> T
  mut instance : T?
  mut scope : @ui_reactive.ReactiveScope?
}

///|
/// Define a lazily-initialized global store with a stable `id`.
/// Signals created via `@ui_reactive.use_state` or `use_store_field` inside `setup` are persisted
/// under the global HMR namespace `"store:\{id}"` (independent of component `instance_path`), and
/// all `Memo`s / `Effect`s live inside a `detached` `ReactiveScope` so unmounting the first caller
/// never disposes the store.
pub fn[T] define_store(
  id : String,
  plugins~ : Array[StorePlugin] = [],
  setup : () -> T,
) -> StoreDefinition[T] {
  let def : StoreDefinition[T] = {
    id,
    plugins: plugins.copy(),
    setup,
    instance: None,
    scope: None,
  }
  store_runtime.resetters.push(fn() { def.reset() })
  def
}

///|
/// Access the singleton instance of this store, lazily initializing it inside a detached
/// `ReactiveScope` and `"store:<id>"` HMR instance path on first access, then running all
/// global and store-local `StorePlugin::on_init` hooks inside that detached scope.
pub fn[T] StoreDefinition::use_store(self : StoreDefinition[T]) -> T {
  match self.instance {
    Some(inst) => inst
    None => {
      let store_path = "store:\{self.id}"
      let record = StoreRecord::new(self.id)
      let active_plugins : Array[StorePlugin] = []
      for p in store_runtime.global_plugins {
        active_plugins.push(p)
      }
      for p in self.plugins {
        active_plugins.push(p)
      }
      let (inst, sc) = @ui_reactive.with_detached_scope(fn() {
        @ui_reactive.with_instance_path(store_path, fn() {
          store_runtime.setup_stack.push(record)
          let created = (self.setup)()
          let _ = store_runtime.setup_stack.pop()
          let ctx = record.to_plugin_context()
          store_runtime.active_stores[self.id] = {
            ctx,
            plugins: active_plugins,
            record,
          }
          for plugin in active_plugins {
            (plugin.on_init)(ctx)
          }
          created
        })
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
/// Dispose this store's detached `ReactiveScope`, notify plugins via `on_reset` and `on_dispose`,
/// and clear its cached singleton instance.
pub fn[T] StoreDefinition::reset(self : StoreDefinition[T]) -> Unit {
  if store_runtime.active_stores.get(self.id) is Some(entry) {
    for plugin in entry.plugins {
      if plugin.on_reset is Some(cb) {
        cb(entry.ctx)
      }
    }
    let disposers = entry.record.dispose_callbacks.copy()
    for cb in disposers {
      cb()
    }
    store_runtime.active_stores.remove(self.id)
  }
  if self.scope is Some(sc) {
    sc.dispose()
    self.scope = None
  }
  self.instance = None
}

///|
/// Execute a store mutation action inside a single `@ui_reactive.batch`, firing `on_before_action`
/// / `on_after_action` plugin hooks and recording a `StoreActionEvent` for Dev Inspector / causal
/// diagnostics.
pub fn[R] store_action(
  store_id : String,
  action_name : String,
  run : () -> R,
) -> R {
  let seq = store_runtime.next_seq
  store_runtime.next_seq = seq + 1UL
  let evt : StoreActionEvent = { store_id, action_name, seq, }
  if store_runtime.active_stores.get(store_id) is Some(entry) {
    for plugin in entry.plugins {
      if plugin.on_before_action is Some(cb) {
        cb(evt, entry.ctx)
      }
    }
  }
  let result_ref : Ref[R?] = Ref(None)
  @ui_reactive.batch(fn() { result_ref.val = Some(run()) })
  if store_runtime.action_log.length() < 256 {
    store_runtime.action_log.push(evt)
  }
  if store_runtime.action_observer is Some(obs) {
    obs(evt)
  }
  if store_runtime.active_stores.get(store_id) is Some(entry) {
    for plugin in entry.plugins {
      if plugin.on_after_action is Some(cb) {
        cb(evt, entry.ctx)
      }
    }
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
  store_runtime.active_stores.clear()
  store_runtime.action_log.clear()
  store_runtime.next_seq = 1UL
}

///|
/// Built-in zero-dependency logger plugin emitting human-readable lifecycle, action, and
/// state-change entries to `on_log`.
pub fn logger_plugin(on_log~ : (String) -> Unit) -> StorePlugin {
  {
    name: "logger",
    on_init: fn(ctx) {
      on_log("[store:\{ctx.store_id}] init")
      (ctx.on_state_change)(fn(field, val) {
        on_log("[store:\{ctx.store_id}] state \{field} = \{val.stringify()}")
      })
    },
    on_before_action: Some(fn(evt, _ctx) {
      on_log(
        "[store:\{evt.store_id}] before action #\{evt.seq} \{evt.action_name}",
      )
    }),
    on_after_action: Some(fn(evt, _ctx) {
      on_log(
        "[store:\{evt.store_id}] after action #\{evt.seq} \{evt.action_name}",
      )
    }),
    on_reset: Some(fn(ctx) { on_log("[store:\{ctx.store_id}] reset") }),
  }
}

///|
priv struct StoreTimeTravelState {
  ctx : StorePluginContext
  snapshots : Array[@json.Json]
  mut cursor : Int32
  mut restoring : Bool
}

///|
/// Controller paired with `time_travel_plugin` providing snapshot-based `undo()` / `redo()`.
struct TimeTravelController {
  max_snapshots : Int32
  states : Map[String, StoreTimeTravelState]
  mut default_store_id : String?
}

///|
fn TimeTravelController::record_snapshot(
  self : TimeTravelController,
  store_id : String,
) -> Unit {
  if self.states.get(store_id) is Some(st) {
    if st.restoring {
      return
    }
    let next = (st.ctx.snapshot)(None)
    if st.cursor >= 0 &&
      st.cursor < st.snapshots.length() &&
      st.snapshots[st.cursor] == next {
      return
    }
    while st.snapshots.length() > st.cursor + 1 {
      let _ = st.snapshots.pop()
    }
    st.snapshots.push(next)
    while st.snapshots.length() > self.max_snapshots &&
          st.snapshots.length() > 1 {
      let _ = st.snapshots.remove(0)
    }
    st.cursor = st.snapshots.length() - 1
  }
}

///|
/// Step backward one snapshot on the attached store (or `store_id` when shared across stores).
pub fn TimeTravelController::undo(
  self : TimeTravelController,
  store_id? : String,
) -> Bool {
  let target = match store_id {
    Some(id) => Some(id)
    None => self.default_store_id
  }
  match target {
    None => false
    Some(id) =>
      match self.states.get(id) {
        None => false
        Some(st) => {
          if st.cursor <= 0 {
            return false
          }
          st.cursor -= 1
          st.restoring = true
          let ok = (st.ctx.hydrate)(st.snapshots[st.cursor], None)
          st.restoring = false
          ok
        }
      }
  }
}

///|
/// Step forward one snapshot on the attached store (or `store_id` when shared across stores).
pub fn TimeTravelController::redo(
  self : TimeTravelController,
  store_id? : String,
) -> Bool {
  let target = match store_id {
    Some(id) => Some(id)
    None => self.default_store_id
  }
  match target {
    None => false
    Some(id) =>
      match self.states.get(id) {
        None => false
        Some(st) => {
          if st.cursor + 1 >= st.snapshots.length() {
            return false
          }
          st.cursor += 1
          st.restoring = true
          let ok = (st.ctx.hydrate)(st.snapshots[st.cursor], None)
          st.restoring = false
          ok
        }
      }
  }
}

///|
/// Return whether at least one older snapshot is available to undo.
pub fn TimeTravelController::can_undo(
  self : TimeTravelController,
  store_id? : String,
) -> Bool {
  let target = match store_id {
    Some(id) => Some(id)
    None => self.default_store_id
  }
  match target {
    Some(id) =>
      match self.states.get(id) {
        Some(st) => st.cursor > 0
        None => false
      }
    None => false
  }
}

///|
/// Return whether at least one newer snapshot is available to redo.
pub fn TimeTravelController::can_redo(
  self : TimeTravelController,
  store_id? : String,
) -> Bool {
  let target = match store_id {
    Some(id) => Some(id)
    None => self.default_store_id
  }
  match target {
    Some(id) =>
      match self.states.get(id) {
        Some(st) => st.cursor + 1 < st.snapshots.length()
        None => false
      }
    None => false
  }
}

///|
/// Return the number of recorded snapshots for the attached store.
pub fn TimeTravelController::snapshot_count(
  self : TimeTravelController,
  store_id? : String,
) -> Int32 {
  let target = match store_id {
    Some(id) => Some(id)
    None => self.default_store_id
  }
  match target {
    Some(id) =>
      match self.states.get(id) {
        Some(st) => st.snapshots.length()
        None => 0
      }
    None => 0
  }
}

///|
/// Built-in zero-dependency time-travel plugin based on `snapshot` / `hydrate`.
/// Returns `(StorePlugin, TimeTravelController)` for passing to `define_store(..., plugins=[plugin])`
/// and calling `controller.undo()` / `controller.redo()`.
pub fn time_travel_plugin(
  max_snapshots~ : Int32 = 50,
) -> (StorePlugin, TimeTravelController) {
  let limit = if max_snapshots < 2 { 2 } else { max_snapshots }
  let controller : TimeTravelController = {
    max_snapshots: limit,
    states: Map([]),
    default_store_id: None,
  }
  let plugin : StorePlugin = {
    name: "time_travel",
    on_init: fn(ctx) {
      let initial = (ctx.snapshot)(None)
      controller.states[ctx.store_id] = {
        ctx,
        snapshots: [initial],
        cursor: 0,
        restoring: false,
      }
      controller.default_store_id = Some(ctx.store_id)
      (ctx.on_state_change)(fn(_field, _val) {
        controller.record_snapshot(ctx.store_id)
      })
    },
    on_before_action: None,
    on_after_action: Some(fn(evt, _ctx) {
      controller.record_snapshot(evt.store_id)
    }),
    on_reset: Some(fn(ctx) { controller.states.remove(ctx.store_id) }),
  }
  (plugin, controller)
}
