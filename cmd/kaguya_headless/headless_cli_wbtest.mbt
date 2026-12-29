///|
test "kaguya_headless --tree, --snapshot, --script, and --strip determinism on counter and todo demos" {
  let script =
    #|{
    #|  "steps": [
    #|    {"op": "snapshot", "interactive": true},
    #|    {"op": "act", "target": "key=btn-inc", "action": "press", "settle": true},
    #|    {"op": "act", "target": "key=btn-inc", "action": "press", "settle": true},
    #|    {"op": "assert", "text_contains": "Count: 2 (x2 = 4)"},
    #|    {"op": "tree"}
    #|  ]
    #|}
  let cfg = parse_headless_args([
    "kaguya_headless", "--demo", "counter", "--width", "400", "--height", "300",
    "--tree", "--snapshot", "--strip-deltas", "0,16,32",
  ])
  let (ok1, logs1) = run_headless_batch(cfg, script_override=Some(script))
  let (ok2, logs2) = run_headless_batch(cfg, script_override=Some(script))
  assert_eq(ok1, true)
  assert_eq(ok2, true)
  assert_eq(logs1, logs2)
  assert_true(logs1.any(fn(s) { s.contains("key=btn-inc") }))
  assert_true(logs1.any(fn(s) { s.contains("\"testId\":\"btn-inc\"") }))

  // Also test todo demo with IME/text input via script.
  let todo_script =
    #|{
    #|  "steps": [
    #|    {"op": "snapshot", "interactive": true},
    #|    {"op": "act", "target": "key=todo-input", "action": "set_value", "value": "Ship Phase 4", "settle": true},
    #|    {"op": "act", "target": "key=todo-add", "action": "press", "settle": true},
    #|    {"op": "assert", "text_contains": "Ship Phase 4"}
    #|  ]
    #|}
  let todo_cfg = parse_headless_args([
    "kaguya_headless", "--demo", "todo", "--width", "480", "--height", "400",
  ])
  let (tok, tlogs) = run_headless_batch(
    todo_cfg,
    script_override=Some(todo_script),
  )
  assert_eq(tok, true)
  assert_true(tlogs.any(fn(s) { s.contains("SCRIPT OK") }))
}

///|
test "kaguya_headless parses --native-font and --scale flags and runs showcase cleanly" {
  let cfg = parse_headless_args([
    "kaguya_headless", "--demo", "showcase", "--width", "480", "--height", "360",
    "--native-font", "--scale", "2.0", "--snapshot",
  ])
  assert_eq(cfg.native_font, true)
  assert_eq(cfg.scale, 2.0)
  let (ok, logs) = run_headless_batch(cfg)
  assert_eq(ok, true)
  assert_true(logs.length() > 0)
}
