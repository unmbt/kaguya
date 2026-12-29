///|
test "kaguya vet catches KGY001 top-level untracked .get() and ignores closures/untracked/map.get" {
  let bad_src =
    #|/// @component
    #|fn bad_card() -> @ui_dsl.Node {
    #|  let count = @ui_reactive.use_state("count", 0)
    #|  let bad = count.get()
    #|  let ok_map = m.get("key")
    #|  let ok_untracked = @ui_reactive.untracked(fn() { count.get() })
    #|  @ui_dsl.column(children=[
    #|    @ui_dsl.text_dyn(fn() { "ok: \{count.get()}" }),
    #|  ])
    #|}
  let diags = @hmr_injector.vet_source("app.mbt", bad_src)
  let kgy001 : Array[@hmr_injector.VetDiagnostic] = []
  for d in diags {
    if d.code == "KGY001" {
      kgy001.push(d)
    }
  }
  assert_eq(kgy001.length(), 1)
  assert_eq(kgy001[0].severity, @hmr_injector.VetSeverity::Error)
  assert_eq(kgy001[0].line, 4)
  assert_true(kgy001[0].format().contains("KGY001"))
}

///|
test "kaguya vet catches KGY002 unstable for_each keys and accepts business keys" {
  let src =
    #|fn list_view() -> @ui_dsl.Node {
    #|  let a = @ui_dsl.for_each(fn() { items.get() }, key=fn(_) { "const" }, fn(it) { @ui_dsl.text(it) })
    #|  let b = @ui_dsl.for_each(fn() { items.get() }, key=fn(idx) { idx }, fn(it) { @ui_dsl.text(it) })
    #|  let ok = @ui_dsl.for_each(fn() { items.get() }, key=fn(item) { item.id }, fn(it) { @ui_dsl.text(it.name) })
    #|  @ui_dsl.column(children=[a, b, ok])
    #|}
  let diags = @hmr_injector.vet_source("list.mbt", src)
  let kgy002 : Array[@hmr_injector.VetDiagnostic] = []
  for d in diags {
    if d.code == "KGY002" {
      kgy002.push(d)
    }
  }
  assert_eq(kgy002.length(), 2)
  assert_eq(kgy002[0].line, 2)
  assert_eq(kgy002[1].line, 3)
}

///|
test "kaguya vet KGY003 guards Release manifests while allowing test-only and dev packages" {
  let bad_pkg =
    #|import {
    #|  "unmbt/kaguya/packages/ui_dsl",
    #|  "unmbt/kaguya/packages/dev_host_v8",
    #|}
    #|import {
    #|  "unmbt/kaguya/packages/hmr_injector",
    #|} for "test"
  let diags = @hmr_injector.vet_package_manifest("cmd/main/moon.pkg", bad_pkg)
  assert_eq(diags.length(), 1)
  assert_eq(diags[0].code, "KGY003")
  assert_eq(diags[0].line, 3)

  // Dev package exempt.
  let dev_diags = @hmr_injector.vet_package_manifest(
    "packages/dev_host_v8/moon.pkg",
    bad_pkg,
    is_dev_package=true,
  )
  assert_eq(dev_diags.length(), 0)
}

///|
test "kaguya vet KGY004 warns on unlabeled interactive controls and serializes JSON cleanly" {
  let src =
    #|fn form() -> @ui_dsl.Node {
    #|  @ui_dsl.column(children=[
    #|    @ui_widgets.button(""),
    #|    @ui_widgets.text_input(name_sig),
    #|    @ui_widgets.button("Save", test_id="save-btn"),
    #|    @ui_widgets.text_input(name_sig, placeholder="Name"),
    #|  ])
    #|}
  let diags = @hmr_injector.vet_source("form.mbt", src)
  let kgy004 : Array[@hmr_injector.VetDiagnostic] = []
  for d in diags {
    if d.code == "KGY004" {
      kgy004.push(d)
    }
  }
  assert_eq(kgy004.length(), 2)
  assert_eq(kgy004[0].severity, @hmr_injector.VetSeverity::Warning)
  let json = @hmr_injector.vet_diagnostics_to_json(kgy004)
  assert_true(json.contains("\"code\":\"KGY004\""))
  assert_true(json.contains("\"fix_hint\":"))
}
