///|
#derive(Eq)
priv struct Phase13FormCfg {
  dark : Bool
  host : String
  port : Int32
}

///|
test "Phase 13: use_watch lazy, old/new values, untracked callback, cleanup, immediate, and once" {
  let query = @ui_reactive.use_signal("hello")
  let unrelated = @ui_reactive.use_signal(10)
  let log : Array[String] = []
  let cleanups : Array[String] = []
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_reactive.use_watch(fn() { query.get() }, fn(next, prev) {
      // Reading `unrelated.get()` inside cb MUST be untracked (no subscription!)
      let extra = unrelated.get()
      let prev_str = match prev {
        Some(p) => p
        None => "<none>"
      }
      log.push("\{prev_str}->\{next}@\{extra}")
      @ui_reactive.on_cleanup(fn() { cleanups.push("clean:\{next}") })
    })
  })
  // Lazy by default: should not run on mount
  assert_eq(log.length(), 0)
  // Mutating `unrelated` must not trigger watcher
  unrelated.set(20)
  assert_eq(log.length(), 0)
  // Mutating `query` triggers watcher with old/new
  query.set("world")
  assert_eq(log, ["hello->world@20"])
  assert_eq(cleanups.length(), 0)
  // Setting equal value does not re-trigger or prematurely run cleanup
  query.set("world")
  assert_eq(log.length(), 1)
  assert_eq(cleanups.length(), 0)
  // Next change runs previous cleanup first
  query.set("kaguya")
  assert_eq(cleanups, ["clean:world"])
  assert_eq(log, ["hello->world@20", "world->kaguya@20"])
  // Disposing scope runs final cleanup and detaches watcher
  scope.dispose()
  assert_eq(cleanups, ["clean:world", "clean:kaguya"])
  query.set("after-dispose")
  assert_eq(log.length(), 2)

  // Immediate + once
  let flag = @ui_reactive.use_signal(1)
  let imm_log : Array[Int32] = []
  let _ = @ui_reactive.use_watch(
    fn() { flag.get() },
    fn(next, _prev) { imm_log.push(next) },
    immediate=true,
    once=true,
  )
  assert_eq(imm_log, [1])
  flag.set(2)
  assert_eq(imm_log, [1])

  // Lazy + once
  let once_sig = @ui_reactive.use_signal("a")
  let once_log : Array[String] = []
  let _ = @ui_reactive.use_watch(
    fn() { once_sig.get() },
    fn(next, _prev) { once_log.push(next) },
    once=true,
  )
  assert_eq(once_log.length(), 0)
  once_sig.set("b")
  once_sig.set("c")
  assert_eq(once_log, ["b"])
}

///|
test "Phase 13: use_watch2 tracks both sources and reports tuple diffs" {
  let a = @ui_reactive.use_signal(1)
  let b = @ui_reactive.use_signal("x")
  let seen : Array[String] = []
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_reactive.use_watch2(fn() { a.get() }, fn() { b.get() }, fn(
      next,
      prev,
    ) {
      let (na, nb) = next
      let p = match prev {
        Some((pa, pb)) => "\{pa}:\{pb}"
        None => "none"
      }
      seen.push("\{p}->\{na}:\{nb}")
    })
  })
  assert_eq(seen.length(), 0)
  @ui_reactive.batch(fn() {
    a.set(2)
    b.set("y")
  })
  assert_eq(seen, ["1:x->2:y"])
  scope.dispose()
}

///|
test "Phase 13: detached ReactiveScope survives parent disposal" {
  let count = @ui_reactive.use_signal(1)
  let observed = Ref(0)
  let detached_ref : Ref[@ui_reactive.ReactiveScope?] = Ref(None)
  let (_, modal_scope) = @ui_reactive.with_scope(fn() {
    let (_, store_scope) = @ui_reactive.with_detached_scope(fn() {
      let _ = @ui_reactive.use_effect(fn() { observed.val = count.get() * 10 })
    })
    detached_ref.val = Some(store_scope)
  })
  assert_eq(observed.val, 10)
  // Closing the modal disposes `modal_scope`, but `store_scope` MUST stay alive!
  modal_scope.dispose()
  count.set(3)
  assert_eq(observed.val, 30)
  // Explicitly disposing detached scope cleans it up
  if detached_ref.val is Some(ds) {
    ds.dispose()
  }
  count.set(5)
  assert_eq(observed.val, 30)
}

///|
test "Phase 13: ReactiveScope pause and resume defers and batches dirty effects" {
  let tick = @ui_reactive.use_signal(0)
  let runs = Ref(0)
  let last_seen = Ref(-1)
  let (_, tab_scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_reactive.use_effect(fn() {
      runs.val = runs.val + 1
      last_seen.val = tick.get()
    })
  })
  assert_eq(runs.val, 1)
  assert_eq(last_seen.val, 0)
  assert_eq(tab_scope.is_paused(), false)

  // Pause background tab: upstream updates must NOT run effects
  tab_scope.pause()
  assert_eq(tab_scope.is_paused(), true)
  tick.set(1)
  tick.set(2)
  tick.set(3)
  assert_eq(runs.val, 1)
  assert_eq(last_seen.val, 0)

  // Unpause (resume) tab: flushes once with latest value
  tab_scope.unpause()
  assert_eq(tab_scope.is_paused(), false)
  assert_eq(runs.val, 2)
  assert_eq(last_seen.val, 3)

  // Subsequent updates run normally again
  tick.set(4)
  assert_eq(runs.val, 3)
  assert_eq(last_seen.val, 4)
  tab_scope.dispose()
}

///|
test "Phase 13: Signal::lens two-way projection and ReadonlySignal" {
  let cfg = @ui_reactive.use_signal(Phase13FormCfg::{
    dark: true,
    host: "127.0.0.1",
    port: 8080,
  })
  let dark_lens = cfg.lens(get=fn(c) { c.dark }, set=fn(c, next_dark) {
    { ..c, dark: next_dark, }
  })
  let host_lens = cfg.lens(get=fn(c) { c.host }, set=fn(c, next_host) {
    { ..c, host: next_host, }
  })
  let ro_dark = dark_lens.as_readonly()
  let seen_dark : Array[Bool] = []
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_reactive.use_effect(fn() { seen_dark.push(ro_dark.get()) })
  })
  assert_eq(seen_dark, [true])
  assert_eq(ro_dark.peek(), true)

  // Writing through lens updates parent struct and notifies subscribers
  dark_lens.set(false)
  assert_eq(cfg.peek().dark, false)
  assert_eq(cfg.peek().host, "127.0.0.1")
  assert_eq(seen_dark, [true, false])

  // Writing equal value through lens is a no-op
  dark_lens.set(false)
  assert_eq(seen_dark, [true, false])

  // Updating sibling field through another lens preserves `dark`
  host_lens.update(fn(h) { "\{h}:alt" })
  assert_eq(cfg.peek().host, "127.0.0.1:alt")
  assert_eq(cfg.peek().dark, false)
  scope.dispose()
}
