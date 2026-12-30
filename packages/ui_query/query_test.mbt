///|
test "Phase 14B: ui_query race-condition protection, pending_tasks tracking, and table invalidation" {
  let pending = Ref(0)
  @ui_protocol.set_async_task_hooks(
    Some(fn() { pending.val = pending.val + 1 }),
    Some(fn() { pending.val = pending.val - 1 }),
  )
  let client = @ui_query.QueryClient::new()
  let search = @ui_reactive.use_signal("first")
  let callbacks : Array[(String, (Result[String, String]) -> Unit)] = []

  let (q, scope) = @ui_reactive.with_scope(fn() {
    @ui_query.use_query(
      key=fn() { "search:\{search.get()}" },
      fetcher=fn(k, done) { callbacks.push((k, done)) },
      client~,
      tables=["docs"],
    )
  })
  assert_eq(pending.val, 1)
  assert_eq(q.status.peek(), @ui_query.QueryStatus::Loading)
  assert_eq(callbacks.length(), 1)

  // Trigger a second request BEFORE the first resolves (classic race condition!)
  search.set("second")
  assert_eq(callbacks.length(), 2)
  assert_eq(pending.val, 1)

  // Second (fast) request resolves first
  (callbacks[1].1)(Ok("result:second"))
  assert_eq(pending.val, 0)
  assert_eq(q.data.peek(), Some("result:second"))
  assert_eq(q.status.peek(), @ui_query.QueryStatus::Success)

  // First (slow, stale) request arrives later -> MUST BE DISCARDED!
  (callbacks[0].1)(Ok("result:first-stale"))
  assert_eq(q.data.peek(), Some("result:second"))
  assert_eq(pending.val, 0)

  // LocalDb table mutation triggers automatic refetch
  @ui_storage.notify_table_changed("docs")
  assert_eq(callbacks.length(), 3)
  assert_eq(pending.val, 1)

  // Unmounting scope while in-flight cleanly decrements pending_tasks and ignores late callbacks
  scope.dispose()
  assert_eq(pending.val, 0)
  (callbacks[2].1)(Ok("after-unmount"))
  assert_eq(q.data.peek(), Some("result:second"))
  @ui_protocol.set_async_task_hooks(None, None)
}

///|
test "Phase 14B: ui_query use_mutation optimistic update and error rollback" {
  let items = @ui_reactive.use_signal(["A"])
  let mut_cb : Ref[((Result[String, String]) -> Unit)?] = Ref(None)
  let (m, scope) = @ui_reactive.with_scope(fn() {
    @ui_query.use_mutation(
      mutator=fn(_item : String, done) { mut_cb.val = Some(done) },
      on_mutate=fn(new_item) {
        let prev = items.peek().copy()
        let next = prev.copy()
        next.push(new_item)
        items.set(next)
        prev
      },
      on_error=fn(_err, _in, prev) { items.set(prev) },
    )
  })
  m.mutate("B")
  // Optimistically applied immediately
  assert_eq(items.peek(), ["A", "B"])
  assert_eq(m.status.peek(), @ui_query.QueryStatus::Loading)
  // Server fails -> automatically rolls back to ["A"]
  mut_cb.val.unwrap()(Err("500 server error"))
  assert_eq(items.peek(), ["A"])
  assert_eq(m.status.peek(), @ui_query.QueryStatus::Error("500 server error"))
  scope.dispose()
}
