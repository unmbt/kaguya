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

///|
test "typed indirection slot preserves props on body HMR and bubbles to parent on signature change" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let emitted : Array[@ui_protocol.Command] = []
  @ui_protocol.set_direct_sink(fn(cmd) { emitted.push(cmd) })

  let parent_runs : Ref[Int32] = Ref(0)
  let child_slot : Ref[(String) -> @ui_dsl.Node] = Ref(fn(title) {
    @ui_dsl.text("v1:\{title}")
  })
  let rendered_texts : Array[String] = []

  // Initial module registration.
  @ui_dsl.register_hmr_component("app::parent", 0x100UL, 0xA00UL, fn() {  })
  @ui_dsl.register_hmr_component("app::badge", 0x200UL, 0xB00UL, fn() {
    child_slot.val = fn(title) {
      rendered_texts.push("v1:\{title}")
      @ui_dsl.text("v1:\{title}")
    }
  })

  let badge = fn(title : String) -> @ui_dsl.Node {
    @ui_dsl.hmr_boundary("app::badge", 0x200UL, 0xB00UL, fn() {
      (child_slot.val)(title)
    })
  }

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.hmr_boundary("app::parent", 0x100UL, 0xA00UL, fn() {
      parent_runs.val = parent_runs.val + 1
      @ui_dsl.column(children=[badge("Inbox")])
    })
  })
  assert_eq(parent_runs.val, 1)
  assert_eq(rendered_texts, ["v1:Inbox"])

  // 1. No-op reload (same body_hash & sig_hash): 0 swaps.
  @ui_dsl.register_hmr_component("app::badge", 0x200UL, 0xB00UL, fn() {  })
  assert_eq(@ui_dsl.hmr_apply_updates(), 0)
  assert_eq(parent_runs.val, 1)

  // 2. Body-only HMR (new body_hash, identical sig_hash):
  //    Updates typed indirection slot and re-runs badge thunk with original title="Inbox",
  //    WITHOUT re-executing parent!
  @ui_dsl.register_hmr_component("app::badge", 0x201UL, 0xB00UL, fn() {
    child_slot.val = fn(title) {
      rendered_texts.push("v2:\{title}")
      @ui_dsl.text("v2:\{title}")
    }
  })
  assert_eq(@ui_dsl.hmr_apply_updates(), 1)
  assert_eq(parent_runs.val, 1)
  assert_eq(rendered_texts, ["v1:Inbox", "v2:Inbox"])

  // 3. Signature-change HMR (new sig_hash): automatically bubbles up to parent boundary!
  @ui_dsl.register_hmr_component("app::badge", 0x202UL, 0xB01UL, fn() {
    child_slot.val = fn(title) {
      rendered_texts.push("v3:\{title}")
      @ui_dsl.text("v3:\{title}")
    }
  })
  assert_eq(@ui_dsl.hmr_apply_updates(), 1)
  assert_eq(parent_runs.val, 2)
  assert_eq(rendered_texts, ["v1:Inbox", "v2:Inbox", "v3:Inbox"])

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
