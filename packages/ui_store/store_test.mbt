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
