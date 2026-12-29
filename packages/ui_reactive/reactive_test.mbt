///|
test "signal and memo avoid diamond glitches" {
  let a = @ui_reactive.use_signal(1)
  let b = @ui_reactive.use_memo(fn() { a.get() * 2 })
  let c = @ui_reactive.use_memo(fn() { a.get() * 3 })
  let observed : Array[Int32] = []
  let eff = @ui_reactive.use_effect(fn() { observed.push(b.get() + c.get()) })
  assert_eq(observed, [5])

  a.set(2)
  // Both b and c recompute before the downstream effect executes once.
  assert_eq(observed, [5, 10])

  // Equal write produces no spurious re-run.
  a.set(2)
  assert_eq(observed, [5, 10])

  eff.dispose()
  b.dispose()
  c.dispose()
  a.set(3)
  assert_eq(observed, [5, 10])
}

///|
test "batch coalesces multiple signal writes into a single effect run" {
  let x = @ui_reactive.use_signal(1)
  let y = @ui_reactive.use_signal(10)
  let runs : Ref[Int32] = Ref(0)
  let last_sum : Ref[Int32] = Ref(0)
  let eff = @ui_reactive.use_effect(fn() {
    runs.val = runs.val + 1
    last_sum.val = x.get() + y.get()
  })
  assert_eq(runs.val, 1)
  assert_eq(last_sum.val, 11)

  @ui_reactive.batch(fn() {
    x.set(2)
    y.set(20)
  })
  assert_eq(runs.val, 2)
  assert_eq(last_sum.val, 22)
  eff.dispose()
}

///|
test "reactive scope disposes nested effects and runs cleanups" {
  let count = @ui_reactive.use_signal(0)
  let cleanup_called : Ref[Bool] = Ref(false)
  let effect_runs : Ref[Int32] = Ref(0)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_reactive.on_cleanup(fn() { cleanup_called.val = true })
    let _ = @ui_reactive.use_effect(fn() {
      let _ = count.get()
      effect_runs.val = effect_runs.val + 1
    })
  })
  assert_eq(effect_runs.val, 1)
  count.set(1)
  assert_eq(effect_runs.val, 2)

  scope.dispose()
  assert_true(cleanup_called.val)
  count.set(2)
  assert_eq(effect_runs.val, 2)
}

///|
test "externalized retained signals preserve state and reset safely on type mismatch" {
  let backing : Map[String, (String, Bytes)] = Map([])
  let mismatch_count : Ref[Int32] = Ref(0)
  @ui_reactive.set_state_store_hook({
    get: fn(path, slot, tag) {
      let key = "\{path}::\{slot}"
      match backing.get(key) {
        Some((stored_tag, payload)) =>
          if stored_tag == tag {
            @ui_reactive.StateLookup::Hit(payload)
          } else {
            backing.remove(key)
            mismatch_count.val = mismatch_count.val + 1
            @ui_reactive.StateLookup::TypeMismatch
          }
        None => @ui_reactive.StateLookup::Miss
      }
    },
    set: fn(path, slot, tag, payload) {
      backing["\{path}::\{slot}"] = (tag, payload)
    },
    remove: fn(path, slot) { backing.remove("\{path}::\{slot}") },
  })

  // First mount writes count=7 and structured JSON state.
  @ui_reactive.with_instance_path("root/counter#0", fn() {
    let count = @ui_reactive.use_signal_retained("count", 0)
    let tags = @ui_reactive.use_signal_json("tags", "Array[String]", ["a"])
    count.set(7)
    tags.set(["a", "b"])
  })

  // Second mount (simulated HMR) restores both count=7 and tags=["a", "b"].
  let (restored_count, restored_tags) = @ui_reactive.with_instance_path(
    "root/counter#0",
    fn() {
      let count = @ui_reactive.use_signal_retained("count", 0)
      let tags = @ui_reactive.use_signal_json("tags", "Array[String]", [])
      (count.get(), tags.get())
    },
  )
  assert_eq(restored_count, 7)
  assert_eq(restored_tags, ["a", "b"])

  // Third mount changes slot "count" type from Int32 to String -> safe fallback, zero crash.
  let restored_str = @ui_reactive.with_instance_path("root/counter#0", fn() {
    let count_str = @ui_reactive.use_signal_retained("count", "zero")
    count_str.get()
  })
  assert_eq(restored_str, "zero")
  assert_eq(mismatch_count.val, 1)

  // State request wire codec round-trip check.
  let get_req = @ui_reactive.encode_state_get_request("root/c#0", "n", "Int32")
  assert_eq(
    @ui_reactive.decode_state_get_request(get_req),
    Some(("root/c#0", "n", "Int32")),
  )
  let set_req = @ui_reactive.encode_state_set_request(
    "root/c#0", "n", "Int32", b"\x07\x00\x00\x00",
  )
  assert_eq(
    @ui_reactive.decode_state_set_request(set_req),
    Some(("root/c#0", "n", "Int32", b"\x07\x00\x00\x00")),
  )

  @ui_reactive.clear_state_store_hook()
}

///|
test "push-pull memo is lazy, cuts off equal values, and handles deep chained diamonds without glitches" {
  let a = @ui_reactive.use_signal(1)
  let m1_runs : Ref[Int32] = Ref(0)
  let m2_runs : Ref[Int32] = Ref(0)
  let parity_runs : Ref[Int32] = Ref(0)
  let effect_runs : Ref[Int32] = Ref(0)

  // Deep chain + diamond:
  // a -> m1 -> m2 ----\
  //   \                +-> combined -> effect
  //    -> parity ------/
  let m1 = @ui_reactive.use_memo(fn() {
    m1_runs.val = m1_runs.val + 1
    a.get() * 2
  })
  let m2 = @ui_reactive.use_memo(fn() {
    m2_runs.val = m2_runs.val + 1
    m1.get() + 10
  })
  let parity = @ui_reactive.use_memo(fn() {
    parity_runs.val = parity_runs.val + 1
    a.get() % 2
  })
  let unread = @ui_reactive.use_memo(fn() { a.get() * 100 })

  // True lazy evaluation: unread memos compute 0 times until read.
  assert_eq(m1_runs.val, 0)
  assert_eq(m2_runs.val, 0)
  a.set(2)
  assert_eq(m1_runs.val, 0)
  assert_eq(m2_runs.val, 0)

  // Parity-only subscriber must NOT re-run when parity stays identical (2 -> 4).
  let parity_observed : Array[Int32] = []
  let parity_eff = @ui_reactive.use_effect(fn() {
    parity_observed.push(parity.get())
  })
  assert_eq(parity_observed, [0])
  assert_eq(parity_runs.val, 1)

  // Deep diamond subscriber.
  let combined_observed : Array[Int32] = []
  let eff = @ui_reactive.use_effect(fn() {
    effect_runs.val = effect_runs.val + 1
    combined_observed.push(m2.get() + parity.get())
  })
  assert_eq(combined_observed, [14])
  assert_eq(m1_runs.val, 1)
  assert_eq(m2_runs.val, 1)
  assert_eq(effect_runs.val, 1)

  // Update a: 2 -> 4 (same parity 0, different m2 = 18).
  a.set(4)
  assert_eq(parity_runs.val, 2)
  // Structural Eq cutoff: parity_eff does NOT re-run because 4 % 2 == 0 == 2 % 2.
  assert_eq(parity_observed, [0])
  // Deep diamond runs exactly once with consistent (m2=18, parity=0).
  assert_eq(combined_observed, [14, 18])
  assert_eq(m1_runs.val, 2)
  assert_eq(m2_runs.val, 2)
  assert_eq(effect_runs.val, 2)

  // Update a: 4 -> 5 (parity flips to 1, m2 = 20).
  a.set(5)
  assert_eq(parity_observed, [0, 1])
  assert_eq(combined_observed, [14, 18, 21])
  assert_eq(effect_runs.val, 3)

  // Unread memo computes on demand when finally read.
  assert_eq(unread.get(), 500)

  eff.dispose()
  parity_eff.dispose()
  m1.dispose()
  m2.dispose()
  parity.dispose()
  unread.dispose()
  assert_eq(a.subscriber_count(), 0)
}

///|
test "dynamic branch switching purges stale dependencies immediately" {
  let flag = @ui_reactive.use_signal(true)
  let left = @ui_reactive.use_signal(10)
  let right = @ui_reactive.use_signal(20)
  let runs : Ref[Int32] = Ref(0)
  let last : Ref[Int32] = Ref(0)

  let eff = @ui_reactive.use_effect(fn() {
    runs.val = runs.val + 1
    last.val = if flag.get() { left.get() } else { right.get() }
  })
  assert_eq(runs.val, 1)
  assert_eq(last.val, 10)
  assert_eq(left.subscriber_count(), 1)
  assert_eq(right.subscriber_count(), 0)

  // Updating inactive branch does not trigger effect.
  right.set(25)
  assert_eq(runs.val, 1)

  // Switch branch to right -> left subscription must be purged immediately.
  flag.set(false)
  assert_eq(runs.val, 2)
  assert_eq(last.val, 25)
  assert_eq(left.subscriber_count(), 0)
  assert_eq(right.subscriber_count(), 1)

  // Mutating old branch no longer wakes the effect.
  left.set(99)
  assert_eq(runs.val, 2)

  eff.dispose()
  assert_eq(flag.subscriber_count(), 0)
  assert_eq(right.subscriber_count(), 0)
}

///|
test "effect per-run on_cleanup isolates from scope cleanup and disposes nested effects" {
  let step = @ui_reactive.use_signal(1)
  let inner_sig = @ui_reactive.use_signal(100)
  let log : Array[String] = []

  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_reactive.on_cleanup(fn() { log.push("scope_dispose") })
    let _ = @ui_reactive.use_effect(fn() {
      let cur = step.get()
      log.push("run:\{cur}")
      @ui_reactive.on_cleanup(fn() { log.push("cleanup:\{cur}") })
      // Nested effect created inside outer effect must auto-dispose before outer re-run.
      let _ = @ui_reactive.use_effect(fn() {
        let v = inner_sig.get()
        log.push("inner:\{cur}:\{v}")
      })
    })
  })
  assert_eq(log, ["run:1", "inner:1:100"])

  // Trigger outer effect re-run: old nested effect & cleanup:1 must run before run:2.
  step.set(2)
  assert_eq(log, ["run:1", "inner:1:100", "cleanup:1", "run:2", "inner:2:100"])

  // Only the live inner effect for step=2 should respond to inner_sig.
  inner_sig.set(200)
  assert_eq(log, [
    "run:1", "inner:1:100", "cleanup:1", "run:2", "inner:2:100", "inner:2:200",
  ])

  // Disposing scope runs remaining effect cleanup and scope cleanup.
  scope.dispose()
  assert_eq(log, [
    "run:1", "inner:1:100", "cleanup:1", "run:2", "inner:2:100", "inner:2:200", "cleanup:2",
    "scope_dispose",
  ])
  assert_eq(step.subscriber_count(), 0)
  assert_eq(inner_sig.subscriber_count(), 0)
}

///|
test "untracked prevents dependency capture and context resolves along scope chain" {
  let tracked = @ui_reactive.use_signal(1)
  let ignored = @ui_reactive.use_signal(10)
  let seen : Array[Int32] = []
  let eff = @ui_reactive.use_effect(fn() {
    let a = tracked.get()
    let b = @ui_reactive.untracked(fn() { ignored.get() })
    seen.push(a + b)
  })
  assert_eq(seen, [11])
  ignored.set(20)
  assert_eq(seen, [11])
  tracked.set(2)
  assert_eq(seen, [11, 22])
  eff.dispose()

  let theme_ctx = @ui_reactive.create_context("light")
  assert_eq(@ui_reactive.use_context(theme_ctx), "light")

  let trigger = @ui_reactive.use_signal(0)
  let sync_reads : Array[String] = []
  let captured_themes : Array[String] = []
  let (_, root_scope) = @ui_reactive.with_scope(fn() {
    @ui_reactive.provide(theme_ctx, "dark", fn() {
      sync_reads.push(@ui_reactive.use_context(theme_ctx))
      // Nested shadowing overrides only within its subtree.
      @ui_reactive.provide(theme_ctx, "high-contrast", fn() {
        sync_reads.push(@ui_reactive.use_context(theme_ctx))
      })
      sync_reads.push(@ui_reactive.use_context(theme_ctx))
      // Effect re-runs continue to see the provided context until scope disposes.
      let _ = @ui_reactive.use_effect(fn() {
        let _ = trigger.get()
        captured_themes.push(@ui_reactive.use_context(theme_ctx))
      })
    })
  })
  assert_eq(sync_reads, ["dark", "high-contrast", "dark"])
  assert_eq(captured_themes, ["dark"])
  trigger.set(1)
  assert_eq(captured_themes, ["dark", "dark"])
  root_scope.dispose()
  assert_eq(@ui_reactive.use_context(theme_ctx), "light")
}

///|
test "reactive diagnostics detect untracked component reads, disposed memos, and effect cycles" {
  let _ = @ui_reactive.take_diagnostics()
  @ui_reactive.set_diagnostics_enabled(true)
  @ui_reactive.reset_effect_run_count()

  // 1. Untracked read inside a component scope emits UntrackedRead, while peek() and untracked() do not.
  let count = @ui_reactive.use_signal_keyed("count", 1)
  let (_, scope) = @ui_reactive.with_instance_path("root/counter#0", fn() {
    @ui_reactive.with_scope(fn() {
      let _ = count.peek()
      let _ = @ui_reactive.untracked(fn() { count.get() })
      // Accidental direct read in component body -> triggers UntrackedRead warning.
      let _ = count.get()
      // Tracked read inside effect -> no UntrackedRead warning.
      let _ = @ui_reactive.use_effect(fn() { let _ = count.get() })
    })
  })
  assert_eq(@ui_reactive.effect_run_count(), 1)
  let diags1 = @ui_reactive.take_diagnostics()
  assert_eq(diags1, [
    @ui_reactive.ReactiveDiagnostic::UntrackedRead(
      instance_path="root/counter#0",
      slot_key=Some("count"),
    ),
  ])
  scope.dispose()

  // 2. Reading a disposed Memo warns with DisposedMemoRead and returns last cached snapshot safely.
  let base = @ui_reactive.use_signal(10)
  let (leaked_memo, memo_scope) = @ui_reactive.with_scope(fn() {
    let m = @ui_reactive.use_memo(fn() { base.get() * 2 })
    let _ = m.get()
    m
  })
  assert_eq(leaked_memo.is_disposed(), false)
  memo_scope.dispose()
  assert_eq(leaked_memo.is_disposed(), true)
  base.set(99)
  assert_eq(leaked_memo.get(), 20)
  let diags2 = @ui_reactive.take_diagnostics()
  assert_eq(diags2.length(), 1)
  assert_true(
    diags2[0] is @ui_reactive.ReactiveDiagnostic::DisposedMemoRead(..),
  )

  // 3. Unconditional self-writing Effect breaks cleanly at MAX_FLUSH_PASSES without hanging.
  let loop_sig = @ui_reactive.use_signal(0)
  let cycle_seen : Ref[Int32] = Ref(0)
  @ui_reactive.set_diagnostic_handler(
    Some(fn(diag) {
      if diag is @ui_reactive.ReactiveDiagnostic::EffectCycleDetected(..) {
        cycle_seen.val = cycle_seen.val + 1
      }
    }),
  )
  let bad_eff = @ui_reactive.use_effect(fn() {
    let cur = loop_sig.get()
    loop_sig.set(cur + 1)
  })
  assert_eq(cycle_seen.val, 1)
  assert_eq(loop_sig.peek(), @ui_reactive.MAX_FLUSH_PASSES + 1)
  let diags3 = @ui_reactive.take_diagnostics()
  assert_eq(diags3.length(), 1)
  assert_true(
    diags3[0]
    is @ui_reactive.ReactiveDiagnostic::EffectCycleDetected(passes=32, ..),
  )
  bad_eff.dispose()
  @ui_reactive.set_diagnostic_handler(None)
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "use_signal_retained preserves mutated state when init_hash matches and resets when init_hash changes" {
  let backing : Map[String, (String, Bytes)] = Map([])
  @ui_reactive.set_state_store_hook({
    get: fn(path, key, expected_tag) {
      let full = "\{path}::\{key}"
      match backing.get(full) {
        Some((tag, data)) =>
          if tag == expected_tag {
            @ui_reactive.StateLookup::Hit(data)
          } else {
            backing.remove(full)
            @ui_reactive.StateLookup::TypeMismatch
          }
        None => @ui_reactive.StateLookup::Miss
      }
    },
    set: fn(path, key, tag, data) { backing["\{path}::\{key}"] = (tag, data) },
    remove: fn(path, key) { backing.remove("\{path}::\{key}") },
  })

  let hash_zero : UInt64 = 0x1111_2222_3333_4444UL
  let hash_hundred : UInt64 = 0x5555_6666_7777_8888UL
  let hash_title : UInt64 = 0x9999_AAAA_BBBB_CCCCUL

  // Initial mount: count=0, title="Init", user mutates count->42 and title->"Edited".
  let (c0, t0) = @ui_reactive.with_instance_path("root/counter#0", fn() {
    let count = @ui_reactive.use_signal_retained(
      "count#0",
      0,
      init_hash=hash_zero,
    )
    let title = @ui_reactive.use_signal_retained(
      "title#0",
      "Init",
      init_hash=hash_title,
    )
    let initial_pair = (count.peek(), title.peek())
    count.set(42)
    title.set("Edited")
    initial_pair
  })
  assert_eq(c0, 0)
  assert_eq(t0, "Init")

  // Hot reload 1 (body-only edit, init_hash unchanged): both mutated values survive!
  let (c1, t1) = @ui_reactive.with_instance_path("root/counter#0", fn() {
    let count = @ui_reactive.use_signal_retained(
      "count#0",
      0,
      init_hash=hash_zero,
    )
    let title = @ui_reactive.use_signal_retained(
      "title#0",
      "Init",
      init_hash=hash_title,
    )
    (count.peek(), title.peek())
  })
  assert_eq(c1, 42)
  assert_eq(t1, "Edited")

  // Hot reload 2 (developer changed `use_signal(0)` -> `use_signal(100)`):
  // `count` resets cleanly to 100 while untouched sibling `title` keeps "Edited"!
  let (c2, t2) = @ui_reactive.with_instance_path("root/counter#0", fn() {
    let count = @ui_reactive.use_signal_retained(
      "count#0",
      100,
      init_hash=hash_hundred,
    )
    let title = @ui_reactive.use_signal_retained(
      "title#0",
      "Init",
      init_hash=hash_title,
    )
    let pair = (count.peek(), title.peek())
    count.set(105)
    pair
  })
  assert_eq(c2, 100)
  assert_eq(t2, "Edited")

  // Hot reload 3 (init_hash stays `hash_hundred`): newly mutated 105 persists!
  let c3 = @ui_reactive.with_instance_path("root/counter#0", fn() {
    let count = @ui_reactive.use_signal_retained(
      "count#0",
      100,
      init_hash=hash_hundred,
    )
    count.peek()
  })
  assert_eq(c3, 105)

  @ui_reactive.clear_state_store_hook()
}

///|
test "reactive dependency graph tracks Signal -> Memo -> Effect edges and cleans up on dispose" {
  @ui_reactive.clear_reactive_graph()
  @ui_reactive.set_graph_tracking_enabled(true)

  let ((sig_a, sig_b, doubled), scope) = @ui_reactive.with_instance_path(
    "root/calc#0",
    fn() {
      @ui_reactive.with_scope(fn() {
        let a = @ui_reactive.use_signal_keyed("a", 2)
        let b = @ui_reactive.use_signal_keyed("b", 3)
        let sum = @ui_reactive.use_memo(fn() { a.get() + b.get() })
        let _ = @ui_reactive.use_effect(fn() { let _ = sum.get() })
        (a, b, sum)
      })
    },
  )

  let snap1 = @ui_reactive.snapshot_reactive_graph()
  // 2 Signals + 1 Memo + 1 Effect = 4 nodes; a->sum, b->sum, sum->effect = 3 edges.
  assert_eq(snap1.nodes.length(), 4)
  assert_eq(snap1.edges.length(), 3)
  assert_true(snap1.summary().contains("2S / 1M / 1E"))
  assert_true(snap1.summary().contains("3 edges"))
  let dot = snap1.to_dot()
  assert_true(dot.contains("digraph KaguyaReactive"))
  assert_true(dot.contains(" -> "))
  let dump = snap1.dump()
  assert_true(dump.contains("root/calc#0"))

  sig_a.set(10)
  assert_eq(doubled.get(), 13)
  let _ = sig_b.peek()

  // Disposing scope removes tracked signals, memos, and effects cleanly (0 leaks).
  scope.dispose()
  let snap2 = @ui_reactive.snapshot_reactive_graph()
  assert_eq(snap2.nodes.length(), 0)
  assert_eq(snap2.edges.length(), 0)

  @ui_reactive.set_graph_tracking_enabled(false)
  @ui_reactive.clear_reactive_graph()
}

///|
test "ContextSnapshot captures and restores multiple nested contexts safely" {
  let ctx_a = @ui_reactive.create_context("default-a")
  let ctx_b = @ui_reactive.create_context(0)

  let snap_ref : Ref[@ui_reactive.ContextSnapshot?] = Ref(None)
  @ui_reactive.provide(ctx_a, "outer-a", fn() {
    @ui_reactive.provide(ctx_b, 42, fn() {
      @ui_reactive.provide(ctx_a, "inner-a", fn() {
        snap_ref.val = Some(@ui_reactive.capture_context_snapshot())
      })
    })
  })
  // Even after top-level ephemeral provide scopes disposed, snapshot preserves exact inner-wins bindings.
  assert_eq(@ui_reactive.use_context(ctx_a), "default-a")
  assert_eq(@ui_reactive.use_context(ctx_b), 0)

  let snap = snap_ref.val.unwrap()
  let trigger = @ui_reactive.use_signal(0)
  let observed : Array[(String, Int32)] = []
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_reactive.with_context_snapshot(snap, fn() {
      let _ = @ui_reactive.use_effect(fn() {
        let _ = trigger.get()
        observed.push(
          (@ui_reactive.use_context(ctx_a), @ui_reactive.use_context(ctx_b)),
        )
      })
    })
  })
  assert_eq(observed, [("inner-a", 42)])
  trigger.set(1)
  assert_eq(observed, [("inner-a", 42), ("inner-a", 42)])
  scope.dispose()
  assert_eq(@ui_reactive.use_context(ctx_a), "default-a")
}

///|
test "Selector[K] wakes O(1) subscribers (only old and new keys) across 100 items" {
  let selected = @ui_reactive.use_signal(0)
  let runs : Array[Int32] = Array::make(100, 0)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let sel = @ui_reactive.use_selector(fn() { selected.get() })
    for i in 0..<100 {
      let _ = @ui_reactive.use_effect(fn() {
        let _ = sel.is_selected(i)
        runs[i] = runs[i] + 1
      })
    }
  })
  // Initial mount runs each row effect once.
  for i in 0..<100 {
    assert_eq(runs[i], 1)
  }
  // Switch selection 0 -> 73: ONLY rows 0 and 73 should re-run!
  @ui_reactive.reset_effect_run_count()
  selected.set(73)
  assert_eq(runs[0], 2)
  assert_eq(runs[73], 2)
  for i in 0..<100 {
    if i != 0 && i != 73 {
      assert_eq(runs[i], 1)
    }
  }
  // Selector watcher + row 0 + row 73 = 3 effects total (O(1), independent of N=100).
  assert_eq(@ui_reactive.effect_run_count(), 3)
  scope.dispose()
}

///|
#derive(Eq, Debug, ToJson, @json.FromJson)
priv struct DerivedProfile {
  name : String
  level : Int32
}

///|
test "use_state persists #derive(ToJson, FromJson) structs and causal trace records source location and effect count" {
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
  let _ = @ui_reactive.take_trace_events()
  @ui_reactive.set_trace_enabled(true)

  let (_, scope) = @ui_reactive.with_instance_path("root/profile#0", fn() {
    @ui_reactive.with_scope(fn() {
      let profile = @ui_reactive.use_state("profile", {
        name: "Kaguya",
        level: 1,
      })
      let _ = @ui_reactive.use_effect(fn() { ignore(profile.get().level) })
      let _ = @ui_reactive.use_effect(fn() { ignore(profile.get().name) })
      profile.set({ name: "Kaguya", level: 7, }, loc="app.mbt:48")
    })
  })
  let events = @ui_reactive.take_trace_events()
  assert_eq(events.length(), 1)
  assert_eq(events[0].label, "profile")
  assert_eq(events[0].instance_path, "root/profile#0")
  assert_eq(events[0].source_loc, "app.mbt:48")
  assert_eq(events[0].effects_ran, 2)
  scope.dispose()

  // Simulate HMR remount: #derive(ToJson, FromJson) state restores cleanly via use_state!
  let restored : Ref[DerivedProfile] = Ref({ name: "", level: 0, })
  let (_, scope2) = @ui_reactive.with_instance_path("root/profile#0", fn() {
    @ui_reactive.with_scope(fn() {
      let profile = @ui_reactive.use_state("profile", {
        name: "Kaguya",
        level: 1,
      })
      restored.val = profile.peek()
    })
  })
  assert_eq(restored.val, { name: "Kaguya", level: 7, })
  scope2.dispose()
  @ui_reactive.set_trace_enabled(false)
  @ui_reactive.clear_state_store_hook()
}
