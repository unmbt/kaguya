///|
priv struct CounterStore {
  count : @ui_reactive.Signal[Int32]
  doubled : @ui_reactive.Memo[Int32]
  readonly_count : @ui_reactive.ReadonlySignal[Int32]
}

///|
test "Phase 14A: ui_store detached scope survives modal unmount and uses store:<id> HMR namespace" {
  let seen_path = Ref("")
  let store_def = @ui_store.define_store("auth_counter", fn() {
    seen_path.val = @ui_reactive.current_instance_path()
    let count = @ui_reactive.use_state("count", 1)
    let doubled = @ui_reactive.use_memo(fn() { count.get() * 2 })
    { count, doubled, readonly_count: count.as_readonly(), }
  })
  assert_eq(store_def.is_initialized(), false)

  // First access happens inside a short-lived modal scope!
  let (first_vals, modal_scope) = @ui_reactive.with_scope(fn() {
    @ui_reactive.with_instance_path("root/modal#0", fn() {
      let st = store_def.use_store()
      (st.readonly_count.peek(), st.doubled.get())
    })
  })
  assert_eq(first_vals, (1, 2))
  assert_eq(store_def.is_initialized(), true)
  assert_eq(seen_path.val, "store:auth_counter")

  // Closing the modal MUST NOT dispose the global store's Memo or Signals!
  modal_scope.dispose()
  let st = store_def.use_store()
  let _ = @ui_store.store_action("auth_counter", "increment", fn() {
    st.count.update(fn(v) { v + 4 })
  })
  assert_eq(st.readonly_count.peek(), 5)
  assert_eq(st.doubled.get(), 10)
  assert_eq(st.doubled.is_disposed(), false)

  let actions = @ui_store.take_store_actions()
  assert_eq(actions.length(), 1)
  assert_eq(actions[0].store_id, "auth_counter")
  assert_eq(actions[0].action_name, "increment")

  store_def.reset()
  assert_eq(store_def.is_initialized(), false)
}

///|
test "Phase 14A: ui_store undoable action forwards inverse closure to journal hook" {
  let value = @ui_reactive.use_signal(10)
  let undo_stack : Array[(String, () -> Unit)] = []
  @ui_store.set_store_undo_hook(
    Some(fn(sid, act, undo) { undo_stack.push(("\{sid}:\{act}", undo)) }),
  )
  let prev = value.peek()
  let next = @ui_store.store_undoable_action(
    "cart",
    "set_qty",
    fn() {
      value.set(42)
      42
    },
    fn() { value.set(prev) },
  )
  assert_eq(next, 42)
  assert_eq(value.peek(), 42)
  assert_eq(undo_stack.length(), 1)
  assert_eq(undo_stack[0].0, "cart:set_qty")
  // Undo via journal hook restores previous state
  (undo_stack[0].1)()
  assert_eq(value.peek(), 10)
  @ui_store.set_store_undo_hook(None)
  let _ = @ui_store.take_store_actions()
}

///|
priv struct SettingsStore {
  theme : @ui_reactive.Signal[String]
  font_size : @ui_reactive.Signal[Int32]
}

///|
test "Phase 19.1: ui_store plugin pipeline, logger_plugin, and on_dispose" {
  @ui_store.clear_store_plugins()
  let logs : Array[String] = []
  let disposed = Ref(false)
  let seen_meta : Ref[String?] = Ref(None)
  let lifecycle_plugin : @ui_store.StorePlugin = {
    name: "lifecycle_probe",
    on_init: fn(ctx) {
      seen_meta.val = (ctx.get_meta)("persist")
      (ctx.on_dispose)(fn() { disposed.val = true })
    },
    on_before_action: None,
    on_after_action: None,
    on_reset: None,
  }
  @ui_store.register_store_plugin(
    @ui_store.logger_plugin(on_log=fn(msg) { logs.push(msg) }),
  )
  let def = @ui_store.define_store("settings_log", plugins=[lifecycle_plugin], fn() {
    @ui_store.set_store_meta("persist", "true")
    let theme = @ui_store.use_store_field("theme", "dark")
    let font_size = @ui_store.use_store_field("font_size", 14)
    { theme, font_size, }
  })
  let st = def.use_store()
  assert_eq(seen_meta.val, Some("true"))
  assert_eq(st.theme.peek(), "dark")
  let _ = @ui_store.store_action("settings_log", "switch_theme", fn() {
    st.theme.set("light")
  })
  assert_eq(st.theme.peek(), "light")
  def.reset()
  assert_eq(disposed.val, true)
  assert_true(logs.contains("[store:settings_log] init"))
  assert_true(logs.contains("[store:settings_log] state theme = \"light\""))
  assert_true(logs.contains("[store:settings_log] reset"))
  @ui_store.clear_store_plugins()
  let _ = @ui_store.take_store_actions()
}

///|
test "Phase 19.1: ui_store time_travel_plugin undo and redo with snapshot/hydrate" {
  let (tt_plugin, tt) = @ui_store.time_travel_plugin(max_snapshots=10)
  let def = @ui_store.define_store("editor_tt", plugins=[tt_plugin], fn() {
    let theme = @ui_store.use_store_field("theme", "dark")
    let font_size = @ui_store.use_store_field("font_size", 14)
    { theme, font_size, }
  })
  let st = def.use_store()
  assert_eq(tt.can_undo(), false)
  assert_eq(tt.can_redo(), false)
  assert_eq(tt.snapshot_count(), 1)

  st.font_size.set(16)
  st.theme.set("light")
  assert_eq(tt.snapshot_count(), 3)
  assert_eq(tt.can_undo(), true)

  assert_eq(tt.undo(), true)
  assert_eq(st.theme.peek(), "dark")
  assert_eq(st.font_size.peek(), 16)
  assert_eq(tt.can_redo(), true)

  assert_eq(tt.undo(), true)
  assert_eq(st.font_size.peek(), 14)
  assert_eq(tt.can_undo(), false)

  assert_eq(tt.redo(), true)
  assert_eq(st.font_size.peek(), 16)

  // Branching: mutating after undo drops future redo branch
  st.font_size.set(20)
  assert_eq(tt.can_redo(), false)
  assert_eq(st.font_size.peek(), 20)
  def.reset()
}

///|
test "Phase 19.1: ui_store register_store_snapshot for whole-state stores" {
  let box_val = Ref(0)
  let (tt_plugin, tt) = @ui_store.time_travel_plugin()
  let def = @ui_store.define_store("custom_snap", plugins=[tt_plugin], fn() {
    let sig = @ui_reactive.use_state("val", 1)
    @ui_store.register_store_snapshot(
      serialize=fn() {
        let obj : Map[String, @json.Json] = Map([])
        obj["val"] = ToJson::to_json(sig.peek())
        @json.Json::object(obj)
      },
      hydrate=fn(j) {
        match j {
          Object(obj) =>
            match obj.get("val") {
              Some(v) =>
                try {
                  let n : Int32 = @json.from_json(v)
                  sig.set(n)
                  box_val.val = n
                  true
                } catch {
                  _ => false
                }
              None => false
            }
          _ => false
        }
      },
    )
    sig
  })
  let sig = def.use_store()
  let _ = @ui_store.store_action("custom_snap", "set_99", fn() { sig.set(99) })
  assert_eq(sig.peek(), 99)
  assert_eq(tt.undo(), true)
  assert_eq(sig.peek(), 1)
  assert_eq(box_val.val, 1)
  def.reset()
  let _ = @ui_store.take_store_actions()
}
