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
