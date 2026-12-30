///|
fn dev_ascii_lower(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for ch in s {
    let c = ch.to_int()
    if c >= 65 && c <= 90 {
      sb.write_char((c + 32).unsafe_to_char())
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn dev_split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  for ch in s {
    if ch == '\n' {
      out.push(sb.to_string())
      sb.reset()
    } else if ch != '\r' {
      sb.write_char(ch)
    }
  }
  out.push(sb.to_string())
  out
}

///|
fn dev_join_path(a : String, b : String) -> String {
  if a.length() == 0 {
    b
  } else if a.has_suffix("/") || a.has_suffix("\\") {
    a + b
  } else {
    a + "/" + b
  }
}

///|
fn dev_try_read_text(path : String) -> String? {
  let raw = c_read_file_bytes(@utf8.encode(path))
  if raw.length() == 0 {
    None
  } else {
    Some(@utf8.decode_lossy(raw[:]))
  }
}

///|
fn dev_known_api_packages() -> Array[String] {
  [
    "ui_reactive", "ui_protocol", "ui_dsl", "ui_base", "ui_widgets", "ui_table",
    "ui_markdown", "ui_editor", "ui_dynamic", "engine_core", "ui_mcp", "ui_mcp/widgets",
    "ui_mcp/native", "platform_shell", "ui_svg", "ui_lottie", "ui_shader", "ui_gpu",
    "ui_webview", "hmr_injector",
  ]
}

///|
fn dev_extract_mod_version(mod_text : String) -> String {
  for line in dev_split_lines(mod_text) {
    let trimmed = line.trim(char_set=" \t").to_owned()
    if trimmed.has_prefix("version") && trimmed.contains("\"") {
      let mut first = -1
      let mut second = -1
      for i in 0..<trimmed.length() {
        if trimmed[i].to_int() == 34 {
          if first < 0 {
            first = i
          } else {
            second = i
            break
          }
        }
      }
      if first >= 0 && second > first + 1 {
        return trimmed[first + 1:second].to_owned()
      }
    }
  }
  ""
}

///|
fn dev_handle_query_api(
  root_dir : String,
  query : String,
  pkg_filter : String,
  limit : Int32,
) -> Json {
  let q_low = dev_ascii_lower(query.trim(char_set=" \t").to_owned())
  let p_low = dev_ascii_lower(pkg_filter.trim(char_set=" \t").to_owned())
  let eff_limit = if limit <= 0 {
    30
  } else if limit > 200 {
    200
  } else {
    limit
  }
  let matches : Array[Json] = []
  let scanned_pkgs : Array[String] = []
  let base_root = if root_dir.length() > 0 { root_dir } else { "." }

  for pkg_name in dev_known_api_packages() {
    if p_low.length() > 0 && !dev_ascii_lower(pkg_name).contains(p_low) {
      continue
    }
    let mbti_path = dev_join_path(
      base_root,
      "packages/\{pkg_name}/pkg.generated.mbti",
    )
    let alt_path = dev_join_path(
      base_root,
      "../../packages/\{pkg_name}/pkg.generated.mbti",
    )
    let content_opt = match dev_try_read_text(mbti_path) {
      Some(t) => Some(t)
      None => dev_try_read_text(alt_path)
    }
    guard content_opt is Some(mbti) else { continue }
    scanned_pkgs.push(pkg_name)
    for line in dev_split_lines(mbti) {
      let trimmed = line.trim(char_set=" \t").to_owned()
      let is_decl = trimmed.has_prefix("pub fn") ||
        trimmed.has_prefix("pub struct") ||
        trimmed.has_prefix("pub enum") ||
        trimmed.has_prefix("pub(all) struct") ||
        trimmed.has_prefix("pub(all) enum") ||
        trimmed.has_prefix("pub(all) suberror") ||
        trimmed.has_prefix("pub trait") ||
        trimmed.has_prefix("pub const")
      if !is_decl {
        continue
      }
      if q_low.length() == 0 || dev_ascii_lower(trimmed).contains(q_low) {
        if matches.length() < eff_limit {
          let item : Map[String, Json] = Map([])
          item["package"] = Json::string("unmbt/kaguya/packages/\{pkg_name}")
          item["signature"] = Json::string(trimmed)
          matches.push(Json::object(item))
        }
      }
    }
  }

  // Detect Skill vs workspace moon.mod version drift
  let mod_ver = match dev_try_read_text(dev_join_path(base_root, "moon.mod")) {
    Some(t) => dev_extract_mod_version(t)
    None =>
      match dev_try_read_text(dev_join_path(base_root, "../../moon.mod")) {
        Some(t) => dev_extract_mod_version(t)
        None => ""
      }
  }
  let skill_text = match
    dev_try_read_text(dev_join_path(base_root, "skills/kaguya/SKILL.md")) {
    Some(t) => Some(t)
    None =>
      dev_try_read_text(
        dev_join_path(base_root, "../../skills/kaguya/SKILL.md"),
      )
  }
  let drift_warning = match skill_text {
    None =>
      "skills/kaguya/SKILL.md not found in workspace; run `kaguya init` or copy latest SKILL.md"
    Some(sk) =>
      if mod_ver.length() > 0 && !sk.contains("kaguya") {
        "Skill file appears out of sync with moon.mod version \{mod_ver}"
      } else {
        ""
      }
  }

  let res : Map[String, Json] = Map([])
  res["query"] = Json::string(query)
  res["package_filter"] = Json::string(pkg_filter)
  res["workspace_version"] = Json::string(mod_ver)
  res["scanned_packages"] = Json::array(
    scanned_pkgs.map(fn(s) { Json::string(s) }),
  )
  res["count"] = Json::number(matches.length().to_double())
  res["matches"] = Json::array(matches)
  if drift_warning.length() > 0 {
    res["version_drift_warning"] = Json::string(drift_warning)
  }
  Json::object(res)
}

///|
fn dev_collect_vet_diagnostics(
  path : String,
  out : Array[@hmr_injector.VetDiagnostic],
) -> Unit {
  if path.has_suffix(".mbt") {
    if dev_try_read_text(path) is Some(src) {
      for d in @hmr_injector.vet_source(path, src) {
        out.push(d)
      }
    }
    return
  }
  let manifest_path = dev_join_path(path, "moon.pkg")
  if dev_try_read_text(manifest_path) is Some(pkg_text) {
    for d in @hmr_injector.vet_package_manifest(manifest_path, pkg_text) {
      out.push(d)
    }
  }
  for name in list_dir_entries(path) {
    if name.has_suffix(".mbt") &&
      !name.has_suffix("_test.mbt") &&
      !name.has_suffix("_wbtest.mbt") {
      let full = dev_join_path(path, name)
      if dev_try_read_text(full) is Some(src) {
        for d in @hmr_injector.vet_source(full, src) {
          out.push(d)
        }
      }
    }
  }
}
