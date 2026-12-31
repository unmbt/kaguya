///|
test "Phase 19.4: copy-owned registry has 45+ unique templates, valid deps, zero thin wrappers, and zero vet_source diagnostics" {
  let all = all_component_templates()
  assert_true(all.length() >= 45)

  let seen : Map[String, Bool] = Map([])
  for tpl in all {
    assert_eq(seen.contains(tpl.name), false)
    seen[tpl.name] = true
    assert_true(!tpl.category.is_empty())
    assert_true(!tpl.summary.is_empty())
    // Enforce true copy-owned templates (no 1-line @ui_widgets forwarding wrappers)
    assert_eq(tpl.source.contains("@ui_widgets."), false)
    // Automated static gate: every template passes KGY001..KGY004 with 0 warnings/errors
    let diags = @hmr_injector.vet_source("\{tpl.name}.mbt", tpl.source)
    if !diags.is_empty() {
      fail("Template '\{tpl.name}' failed vet_source: \{diags[0].format()}")
    }
  }

  // Every declared dependency must exist and resolve with zero cycles
  let all_names : Array[String] = []
  for tpl in all {
    all_names.push(tpl.name)
    for dep in tpl.deps {
      assert_true(seen.contains(dep))
    }
  }
  match resolve_template_dependencies(all_names) {
    Ok(ordered) => assert_eq(ordered.length(), all.length())
    Err(err) => fail("Dependency resolution failed: \{err}")
  }

  // alert_dialog auto-pulls button + dialog before alert_dialog
  match resolve_template_dependencies(["alert_dialog"]) {
    Ok(list) => {
      assert_eq(list.length(), 3)
      assert_eq(list[0].name, "button")
      assert_eq(list[1].name, "dialog")
      assert_eq(list[2].name, "alert_dialog")
    }
    Err(err) => fail("Unexpected error: \{err}")
  }

  // Unknown component returns descriptive error
  assert_true(resolve_template_dependencies(["nonexistent_widget"]) is Err(_))

  // JSON listing parses cleanly as JSON array matching template count
  let json_str = registry_to_json()
  let parsed = @json.parse(json_str)
  match parsed {
    Array(arr) => assert_eq(arr.length(), all.length())
    _ => fail("Expected JSON array from registry_to_json()")
  }
  assert_true(format_registry_list().contains("[layout]"))
  assert_true(format_registry_list().contains("[input]"))
}
