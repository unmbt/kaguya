///|
test "injector preserves 1:1 line numbers and emits typed indirection slot for parameterized component" {
  let src =
    #|/// @component
    #|pub fn counter(title~ : String = "Counter") -> Node {
    #|  let count = use_signal(0)
    #|  let doubled = use_memo(fn() { count.get() * 2 })
    #|  text_dyn(fn() { "\{title}: \{count.get()} (x2 = \{doubled.get()})" })
    #|}
  let res = @hmr_injector.inject_hmr_source("app/counter", src)
  assert_eq(res.original_line_count, 6)
  assert_eq(res.preserved_line_count, 6)
  assert_eq(res.epilogue_line_count, 3)
  assert_eq(res.components.length(), 1)
  let comp = res.components[0]
  assert_eq(comp.component_id, "app/counter::counter")
  assert_eq(comp.fn_name, "counter")
  assert_eq(comp.is_generic, false)
  assert_eq(comp.slot_keys, ["count#0"])
  assert_eq(comp.start_line, 2)
  assert_eq(comp.end_line, 6)

  // Verify rewritten lines 1..6 match original line positions 1:1.
  let lines : Array[String] = []
  for part in res.code.split("\n") {
    lines.push(part.to_owned())
  }
  assert_eq(lines[0], "/// @component")
  assert_true(
    lines[1].has_prefix("fn __hmr_impl_counter(title : String) -> Node {"),
  )
  assert_true(
    lines[2].contains(
      "let count = use_signal_retained(\"count#0\", init_hash=0x",
    ) &&
    lines[2].has_suffix(", 0)"),
  )
  assert_eq(lines[5], "}")
  // Epilogue sits strictly after original line 6.
  assert_true(
    lines[6].contains(
      "let __hmr_slot_counter : Ref[(String) -> Node] = Ref(__hmr_impl_counter)",
    ),
  )
  assert_true(
    lines[7].contains("pub fn counter(title~ : String = \"Counter\") -> Node"),
  )
  assert_true(lines[7].contains("(__hmr_slot_counter.val)(title)"))
  assert_true(
    lines[8].contains("@ui_dsl.register_hmr_component(\"app/counter::counter\""),
  )
}

///|
test "hashes ignore comments and whitespace, flip body_hash on body edit, and flip sig_hash on signature edit" {
  let v1 =
    #|/// @component
    #|pub fn badge(label : String, count~ : Int = 0) -> Node {
    #|  let local_n = use_signal(count)
    #|  text("\{label}: \{local_n.get()}")
    #|}
  let v1_comment_ws =
    #|/// @component
    #|pub fn badge(  label : String,   count~ : Int = 0 ) -> Node {
    #|  // Added a comment and extra spaces above use_signal!
    #|
    #|  let local_n = use_signal(count)
    #|  // Another comment mentioning use_signal(999)
    #|  text("\{label}: \{local_n.get()}")
    #|}
  let v2_body_edit =
    #|/// @component
    #|pub fn badge(label : String, count~ : Int = 0) -> Node {
    #|  let local_n = use_signal(count)
    #|  text("UPDATED \{label}: \{local_n.get()}")
    #|}
  let v3_sig_edit =
    #|/// @component
    #|pub fn badge(label : String, count~ : Int = 0, accent~ : Bool = true) -> Node {
    #|  let local_n = use_signal(count)
    #|  text("\{label}: \{local_n.get()}")
    #|}

  let r1 = @hmr_injector.inject_hmr_source("app/badge", v1)
  let r1_ws = @hmr_injector.inject_hmr_source("app/badge", v1_comment_ws)
  let r2 = @hmr_injector.inject_hmr_source("app/badge", v2_body_edit)
  let r3 = @hmr_injector.inject_hmr_source("app/badge", v3_sig_edit)

  // Adding comments and blank lines keeps body_hash, sig_hash, AND slot_keys identical!
  assert_eq(r1.components[0].body_hash, r1_ws.components[0].body_hash)
  assert_eq(r1.components[0].sig_hash, r1_ws.components[0].sig_hash)
  assert_eq(r1.components[0].slot_keys, ["local_n#0"])
  assert_eq(r1_ws.components[0].slot_keys, ["local_n#0"])
  assert_eq(r1_ws.preserved_line_count, r1_ws.original_line_count)

  // Editing body changes body_hash while preserving sig_hash.
  assert_true(r1.components[0].body_hash != r2.components[0].body_hash)
  assert_eq(r1.components[0].sig_hash, r2.components[0].sig_hash)

  // Editing signature changes sig_hash.
  assert_true(r1.components[0].sig_hash != r3.components[0].sig_hash)
}

///|
test "injector handles multiline headers, strings/comments with use_signal, and generic components" {
  let src =
    #|fn helper() -> Int {
    #|  let raw = use_signal(1)
    #|  raw.get()
    #|}
    #|
    #|/// @component
    #|pub fn card(
    #|  title : String,
    #|  subtitle? : String,
    #|) -> Node {
    #|  let _doc = "use_signal(fake) \{title}"
    #|  let a = @ui_reactive.use_signal(10)
    #|  let a = use_signal(20)
    #|  let _ = use_signal(30)
    #|  column(children=[text(title)])
    #|}
    #|
    #|/// @component
    #|pub fn[T] generic_box(item : T) -> Node {
    #|  let _s = use_signal(0)
    #|  column(children=[])
    #|}

  let res = @hmr_injector.inject_hmr_source("app/cards", src)
  assert_eq(res.preserved_line_count, res.original_line_count)
  assert_eq(res.components.length(), 2)

  // Helper function outside @component must remain untouched.
  assert_true(res.code.contains("let raw = use_signal(1)"))
  // String literal mentioning use_signal must remain untouched.
  assert_true(res.code.contains("let _doc = \"use_signal(fake) \\{title}\""))

  // Multiline parameterized component: optional without default becomes `String?`, slot keys deduplicated.
  let c0 = res.components[0]
  assert_eq(c0.component_id, "app/cards::card")
  assert_eq(c0.is_generic, false)
  assert_eq(c0.slot_keys, ["a#0", "a#1", "_#0"])
  assert_true(
    res.code.contains("Ref[(String, String?) -> Node] = Ref(__hmr_impl_card)"),
  )

  // Generic component falls back cleanly to inline single-line `hmr_boundary` wrap.
  let c1 = res.components[1]
  assert_eq(c1.component_id, "app/cards::generic_box")
  assert_eq(c1.is_generic, true)
  assert_eq(c1.slot_keys, ["_s#0"])
  assert_true(
    res.code.contains(
      "pub fn[T] generic_box(item : T) -> Node { @ui_dsl.hmr_boundary(\"app/cards::generic_box\"",
    ),
  )
}

///|
test "injector emits normalized init_hash for initial-value-aware use_signal hot reset" {
  let v1 =
    #|/// @component
    #|pub fn panel() -> Node {
    #|  let count = use_signal(0)
    #|  let title = use_signal("Hello")
    #|  text(title.peek())
    #|}
  let v1_ws =
    #|/// @component
    #|pub fn panel() -> Node {
    #|  let count = use_signal(
    #|    // keep comment inside initializer
    #|    0
    #|  )
    #|  let title = use_signal( "Hello" )
    #|  text("Body changed: \{title.peek()}")
    #|}
  let v2_init_changed =
    #|/// @component
    #|pub fn panel() -> Node {
    #|  let count = use_signal(100)
    #|  let title = use_signal("Hello")
    #|  text("Body changed: \{title.peek()}")
    #|}

  let r1 = @hmr_injector.inject_hmr_source("app/panel", v1)
  let r1_ws = @hmr_injector.inject_hmr_source("app/panel", v1_ws)
  let r2 = @hmr_injector.inject_hmr_source("app/panel", v2_init_changed)

  assert_eq(r1.preserved_line_count, r1.original_line_count)
  assert_eq(r1_ws.preserved_line_count, r1_ws.original_line_count)
  assert_eq(r2.preserved_line_count, r2.original_line_count)

  // Extract lines for `count` and `title`.
  let lines_of = fn(code : String) -> Array[String] {
    let out : Array[String] = []
    for p in code.split("\n") {
      out.push(p.to_owned())
    }
    out
  }
  let l1 = lines_of(r1.code)
  let l1_ws = lines_of(r1_ws.code)
  let l2 = lines_of(r2.code)

  // Whitespace/comment inside use_signal(0) produces the exact same init_hash!
  let extract_init_hash = fn(line : String) -> String {
    let mut found = ""
    for part in line.split("init_hash=") {
      found = part.to_owned()
    }
    let sb = StringBuilder()
    for ch in found {
      if ch == ',' {
        break
      }
      sb.write_char(ch)
    }
    sb.to_string()
  }
  let h1_count = extract_init_hash(l1[2])
  let h1_ws_count = extract_init_hash(l1_ws[2])
  let h2_count = extract_init_hash(l2[2])
  let h1_title = extract_init_hash(l1[3])
  let h2_title = extract_init_hash(l2[3])

  assert_true(h1_count.has_prefix("0x"))
  assert_eq(h1_count, h1_ws_count)
  // Changing initial value `0` -> `100` flips count's init_hash while leaving title's init_hash untouched!
  assert_true(h1_count != h2_count)
  assert_eq(h1_title, h2_title)
}

///|
test "inject_hmr_source instruments local signal .set/.update with exact 1:1 source line loc" {
  let src =
    #|/// @component
    #|pub fn traced_counter() -> @ui_dsl.Node {
    #|  let count = @ui_reactive.use_signal(0)
    #|  let other = Map([])
    #|  let bump = fn() {
    #|    count.update(fn(n) { n + 1 })
    #|    count.set(42)
    #|    other.set("k", 1)
    #|  }
    #|  @ui_widgets.button("Inc", on_click=bump)
    #|}
  let res = @hmr_injector.inject_hmr_source("app.mbt", src)
  assert_eq(res.preserved_line_count, res.original_line_count)
  assert_true(res.code.contains("count.update(loc=\"app.mbt:6\", "))
  assert_true(res.code.contains("count.set(loc=\"app.mbt:7\", 42)"))
  // Non-signal `other.set(...)` must NOT be touched!
  assert_true(res.code.contains("other.set(\"k\", 1)"))
}
