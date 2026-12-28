///|
test "run-once component updates dynamic text node without re-executing view" {
  @ui_protocol.reset_bridge()
  let emitted : Array[@ui_protocol.Command] = []
  @ui_protocol.set_direct_sink(fn(cmd) { emitted.push(cmd) })

  let component_runs : Ref[Int32] = Ref(0)
  let count = @ui_reactive.use_signal(0)
  let doubled = @ui_reactive.use_memo(fn() { count.get() * 2 })

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.component("app/counter::counter", fn() {
      component_runs.val = component_runs.val + 1
      @ui_dsl.column(gap=12.0, children=[
        @ui_dsl.text("Counter"),
        @ui_dsl.text_dyn(fn() { "\{count.get()} (x2 = \{doubled.get()})" }),
      ])
    })
  })

  assert_eq(component_runs.val, 1)
  let initial_count = emitted.length()

  count.set(5)
  // Parent component did NOT re-execute; only a single SetText command was emitted.
  assert_eq(component_runs.val, 1)
  assert_eq(emitted.length(), initial_count + 1)
  assert_true(
    emitted[emitted.length() - 1]
    is @ui_protocol.Command::SetText(content="5 (x2 = 10)", ..),
  )

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
