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
  doubled.dispose()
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

///|
test "for_each uses stable key HMR paths, LIS minimal reorder, and forwards custom contexts" {
  let backing : Map[String, (String, Bytes)] = Map([])
  @ui_reactive.set_state_store_hook({
    get: fn(path, key, expected_tag) {
      let full = "\{path}::\{key}"
      match backing.get(full) {
        Some((tag, data)) =>
          if tag == expected_tag {
            @ui_reactive.StateLookup::Hit(data)
          } else {
            @ui_reactive.StateLookup::TypeMismatch
          }
        None => @ui_reactive.StateLookup::Miss
      }
    },
    set: fn(path, key, tag, data) { backing["\{path}::\{key}"] = (tag, data) },
    remove: fn(path, key) { backing.remove("\{path}::\{key}") },
  })
  let cmds : Array[@ui_protocol.Command] = []
  @ui_protocol.set_direct_sink(fn(c) { cmds.push(c) })
  @ui_dsl.reset_dsl_mounts()

  let user_ctx = @ui_reactive.create_context("guest")
  let items = @ui_reactive.use_signal(["a", "b", "c", "d"])
  let item_counters : Map[String, @ui_reactive.Signal[Int32]] = Map([])
  let observed_ctx : Array[String] = []
  let show_flag = @ui_reactive.use_signal(false)

  let (_, scope1) = @ui_reactive.with_scope(fn() {
    @ui_reactive.provide(user_ctx, "alice", fn() {
      let _ = @ui_dsl.show(fn() { show_flag.get() }, fn() {
        observed_ctx.push("show:" + @ui_reactive.use_context(user_ctx))
        @ui_dsl.text("shown")
      })
      let _ = @ui_dsl.for_each(
        fn() { items.get() },
        key=fn(k) { k },
        key_id=Some(fn(k) { k }),
        fn(k) {
          observed_ctx.push("row:\{k}:" + @ui_reactive.use_context(user_ctx))
          let c = @ui_reactive.use_signal_retained("clicks", 0)
          item_counters[k] = c
          @ui_dsl.text(k)
        },
      )
    })
  })
  // Flip show after mount: custom context must still be "alice".
  show_flag.set(true)
  assert_true(observed_ctx.contains("show:alice"))
  assert_true(observed_ctx.contains("row:b:alice"))

  // Mutate retained state for "a" -> 11, "b" -> 22, "c" -> 33.
  item_counters.get("a").unwrap().set(11)
  item_counters.get("b").unwrap().set(22)
  item_counters.get("c").unwrap().set(33)

  // Delete head item "a": LIS must emit ZERO InsertChild reorder commands!
  cmds.clear()
  items.set(["b", "c", "d"])
  let mut insert_count_after_head_delete = 0
  for c in cmds {
    if c is @ui_protocol.Command::InsertChild(..) {
      insert_count_after_head_delete = insert_count_after_head_delete + 1
    }
  }
  assert_eq(insert_count_after_head_delete, 0)

  // Reorder ["b", "c", "d"] -> ["d", "b", "c"]: LIS is ["b", "c"], so ONLY 1 InsertChild move ("d")!
  cmds.clear()
  items.set(["d", "b", "c"])
  let mut move_count = 0
  for c in cmds {
    if c is @ui_protocol.Command::InsertChild(..) {
      move_count = move_count + 1
    }
  }
  assert_eq(move_count, 1)

  // Simulate HMR reload with "a" deleted and order ["d", "b", "c"]:
  // "b" must still restore 22 and "c" must still restore 33 (zero index slot bleeding!).
  scope1.dispose()
  let restored_vals : Map[String, Int32] = Map([])
  let (_, scope2) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.for_each(
      fn() { items.get() },
      key=fn(k) { k },
      key_id=Some(fn(k) { k }),
      fn(k) {
        let c = @ui_reactive.use_signal_retained("clicks", 0)
        restored_vals[k] = c.peek()
        @ui_dsl.text(k)
      },
    )
  })
  assert_eq(restored_vals.get("b"), Some(22))
  assert_eq(restored_vals.get("c"), Some(33))
  assert_eq(restored_vals.get("d"), Some(0))

  scope2.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.clear_state_store_hook()
}

///|
test "for_each_reactive updates item Memo in-place without remounting rows" {
  let cmds : Array[@ui_protocol.Command] = []
  @ui_protocol.set_direct_sink(fn(c) { cmds.push(c) })
  @ui_dsl.reset_dsl_mounts()

  let rows = @ui_reactive.use_signal([(1, "alpha"), (2, "beta")])
  let mounts : Ref[Int32] = Ref(0)
  let labels : Map[Int32, String] = Map([])

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.for_each_reactive(
      fn() { rows.get() },
      key=fn(pair) { pair.0 },
      fn(k, item_memo) {
        mounts.val = mounts.val + 1
        let _ = @ui_reactive.use_effect(fn() { labels[k] = item_memo.get().1 })
        @ui_dsl.text_dyn(fn() { item_memo.get().1 })
      },
    )
  })
  assert_eq(mounts.val, 2)
  assert_eq(labels.get(1), Some("alpha"))
  assert_eq(labels.get(2), Some("beta"))

  // Update key=2's label in place: mounts stays 2 (no remount!), key=2 label updates.
  rows.set([(1, "alpha"), (2, "BETA-UPDATED")])
  assert_eq(mounts.val, 2)
  assert_eq(labels.get(1), Some("alpha"))
  assert_eq(labels.get(2), Some("BETA-UPDATED"))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
