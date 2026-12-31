///|
/// Metadata & self-contained MoonBit source for a Copy-Owned UI component template
/// installed into a project via `kaguya add`.
struct ComponentTemplate {
  name : String
  category : String
  summary : String
  deps : Array[String]
  source : String
}

///|
fn all_component_templates() -> Array[ComponentTemplate] {
  let out : Array[ComponentTemplate] = []
  for t in layout_component_templates() {
    out.push(t)
  }
  for t in input_component_templates() {
    out.push(t)
  }
  for t in display_component_templates() {
    out.push(t)
  }
  for t in feedback_component_templates() {
    out.push(t)
  }
  out
}

///|
fn resolve_template_dependencies(
  requested : Array[String],
) -> Result[Array[ComponentTemplate], String] {
  let catalog : Map[String, ComponentTemplate] = Map([])
  for tpl in all_component_templates() {
    catalog[tpl.name] = tpl
  }
  let state : Map[String, Int32] = Map([]) // 1 = visiting, 2 = done
  let ordered : Array[ComponentTemplate] = []
  fn visit(name : String) -> Result[Unit, String] {
    match state.get(name) {
      Some(2) => return Ok(())
      Some(1) => return Err("Cyclic template dependency involving '\{name}'")
      _ => ()
    }
    match catalog.get(name) {
      None => Err("Unknown component '\{name}'")
      Some(tpl) => {
        state[name] = 1
        for dep in tpl.deps {
          match visit(dep) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
        }
        state[name] = 2
        ordered.push(tpl)
        Ok(())
      }
    }
  }

  for req in requested {
    match visit(req) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  Ok(ordered)
}

///|
fn format_registry_list() -> String {
  let categories = [
    "layout", "input", "display", "feedback", "navigation", "overlay",
  ]
  let all = all_component_templates()
  let sb = StringBuilder()
  sb.write_string("Available Kaguya Copy-Owned Templates (\{all.length()}):\n")
  for cat in categories {
    let items : Array[ComponentTemplate] = []
    for tpl in all {
      if tpl.category == cat {
        items.push(tpl)
      }
    }
    if items.is_empty() {
      continue
    }
    sb.write_string("\n[\{cat}] (\{items.length()})\n")
    for tpl in items {
      let dep_note = if tpl.deps.is_empty() {
        ""
      } else {
        let joined = StringBuilder()
        for idx in 0..<tpl.deps.length() {
          if idx > 0 {
            joined.write_string(", ")
          }
          joined.write_string(tpl.deps[idx])
        }
        " (deps: \{joined.to_string()})"
      }
      sb.write_string("  - \{tpl.name}: \{tpl.summary}\{dep_note}\n")
    }
  }
  sb.to_string()
}

///|
fn registry_to_json() -> String {
  let items : Array[@json.Json] = []
  for tpl in all_component_templates() {
    let obj : Map[String, @json.Json] = Map([])
    obj["name"] = @json.Json::string(tpl.name)
    obj["category"] = @json.Json::string(tpl.category)
    obj["summary"] = @json.Json::string(tpl.summary)
    let deps_json : Array[@json.Json] = []
    for d in tpl.deps {
      deps_json.push(@json.Json::string(d))
    }
    obj["deps"] = @json.Json::array(deps_json)
    items.push(@json.Json::object(obj))
  }
  @json.Json::array(items).stringify(indent=2)
}
