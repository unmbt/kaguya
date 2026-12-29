///|
#borrow(path_bytes, data_bytes)
extern "c" fn c_write_file_bytes(
  path_bytes : Bytes,
  data_bytes : Bytes,
) -> Int32 = "kaguya_write_file_bytes"

///|
#borrow(path_bytes)
extern "c" fn c_ensure_dir(path_bytes : Bytes) -> Bool = "kaguya_ensure_dir"

///|
#borrow(path_bytes)
extern "c" fn c_abs_path(path_bytes : Bytes) -> Bytes = "kaguya_abs_path"

///|
#borrow(dir_bytes)
extern "c" fn c_list_dir_entries(dir_bytes : Bytes) -> Bytes = "kaguya_list_dir_entries"

///|
#borrow(cmd_bytes)
extern "c" fn c_run_shell_cmd_capture(cmd_bytes : Bytes) -> Bytes = "kaguya_run_shell_cmd_capture"

///|
/// List non-directory file basenames inside `dir`.
pub fn list_dir_entries(dir : String) -> Array[String] {
  let raw = c_list_dir_entries(@utf8.encode(dir))
  if raw.length() == 0 {
    return []
  }
  let text = @utf8.decode_lossy(raw[:])
  let out : Array[String] = []
  let sb = StringBuilder()
  for ch in text {
    if ch == '\n' {
      let s = sb.to_string()
      if s.length() > 0 {
        out.push(s)
      }
      sb.reset()
    } else if ch != '\r' {
      sb.write_char(ch)
    }
  }
  let tail = sb.to_string()
  if tail.length() > 0 {
    out.push(tail)
  }
  out
}

///|
/// Recursively ensure directory `path` exists (equivalent to `mkdir -p`).
pub fn ensure_dir(path : String) -> Bool {
  c_ensure_dir(@utf8.encode(path))
}

///|
/// Resolve `path` to an absolute forward-slash normalized path (or empty string on failure).
pub fn abs_path(path : String) -> String {
  let raw = c_abs_path(@utf8.encode(path))
  if raw.length() == 0 {
    ""
  } else {
    @utf8.decode_lossy(raw[:])
  }
}

///|
/// Run a build command capturing combined stdout+stderr output and exit code.
pub fn run_build_command_capture(cmd : String) -> (Int32, String) {
  let raw = c_run_shell_cmd_capture(@utf8.encode(cmd))
  if raw.length() < 4 {
    return (-1, "")
  }
  let code_u = raw[0].to_uint() |
    (raw[1].to_uint() << 8) |
    (raw[2].to_uint() << 16) |
    (raw[3].to_uint() << 24)
  let rc = code_u.reinterpret_as_int()
  let out = if raw.length() > 4 { @utf8.decode_lossy(raw[4:]) } else { "" }
  (rc, out)
}

///|
/// Write a UTF-8 string to disk (used by the Dev HMR pipeline to emit shadow `.mbt` files).
pub fn write_utf8_file(
  path : String,
  content : String,
) -> Unit raise DevHostError {
  let rc = c_write_file_bytes(@utf8.encode(path), @utf8.encode(content))
  if rc != 0 {
    raise DevHostError::IoFailure(path~)
  }
}

///|
/// Diff summary produced by running `hmr_injector` over a `.mbt` source file in Dev mode.
#derive(Eq, Debug)
pub(all) struct HmrSourceDiff {
  module_path : String
  injected : @hmr_injector.InjectResult
  body_changed_ids : Array[String]
  signature_changed_ids : Array[String]
  added_ids : Array[String]
}

///|
/// Stateful Dev-mode HMR source pipeline connecting `packages/hmr_injector`
/// `(BodyHash, SignatureHash)` tracking to `DevHostRuntime`.
pub struct HmrPipeline {
  hashes : Map[String, (UInt64, UInt64)]
}

///|
/// Create an empty Dev HMR source pipeline.
pub fn HmrPipeline::new() -> HmrPipeline {
  { hashes: Map([]), }
}

///|
/// Inject 1:1 line-preserving HMR instrumentation into a `.mbt` source string and
/// classify every `@component` into `added`, `body_changed` (in-place Typed Indirection Slot),
/// or `signature_changed` (automatic parent-boundary bubble).
pub fn HmrPipeline::transform_source(
  self : HmrPipeline,
  module_path : String,
  source : String,
  js_shared_slots~ : Bool = false,
) -> HmrSourceDiff {
  let injected = @hmr_injector.inject_hmr_source(
    module_path,
    source,
    js_shared_slots~,
  )
  let body_changed_ids : Array[String] = []
  let signature_changed_ids : Array[String] = []
  let added_ids : Array[String] = []

  for comp in injected.components {
    match self.hashes.get(comp.component_id) {
      None => added_ids.push(comp.component_id)
      Some((prev_body, prev_sig)) =>
        if prev_sig != comp.sig_hash {
          signature_changed_ids.push(comp.component_id)
        } else if prev_body != comp.body_hash {
          body_changed_ids.push(comp.component_id)
        }
    }
    self.hashes[comp.component_id] = (comp.body_hash, comp.sig_hash)
  }

  { module_path, injected, body_changed_ids, signature_changed_ids, added_ids, }
}

///|
/// Read a `.mbt` source file, apply 1:1 line-preserving HMR injection, write the shadow `.mbt`
/// file to `output_path`, and return the classified component hash diff.
pub fn HmrPipeline::transform_file(
  self : HmrPipeline,
  module_path : String,
  input_path : String,
  output_path : String,
  js_shared_slots~ : Bool = false,
) -> HmrSourceDiff raise DevHostError {
  let source = read_utf8_file(input_path)
  let diff = self.transform_source(module_path, source, js_shared_slots~)
  write_utf8_file(output_path, diff.injected.code)
  diff
}

///|
/// Reset tracked `(BodyHash, SignatureHash)` state.
pub fn HmrPipeline::reset(self : HmrPipeline) -> Unit {
  self.hashes.clear()
}

///|
/// Outcome of auto-injecting a `.mbt` source file into a shadow workspace and
/// running an incremental `moon build --target js`.
pub(all) enum ShadowBuildOutcome {
  Built(js_code~ : String, diff~ : HmrSourceDiff, gen~ : Int32)
  BuildFailed(exit_code~ : Int32, diagnostics~ : String, diff~ : HmrSourceDiff)
}

///|
/// Single package import entry mirrored from a host `moon.pkg` / `moon.pkg.json`.
#derive(Eq, Debug)
pub(all) struct MirroredImport {
  pkg : String
  pkg_alias : String?
}

///|
fn is_native_only_pkg_for_hmr(pkg : String) -> Bool {
  pkg.contains("/dev_host_v8") ||
  pkg.has_prefix("unmbt/v8") ||
  pkg.has_suffix("/platform_window") ||
  pkg.has_suffix("/local_ipc") ||
  pkg.has_suffix("/native")
}

///|
fn is_native_only_mod_for_hmr(mod_spec : String) -> Bool {
  mod_spec.has_prefix("unmbt/v8") ||
  mod_spec.has_prefix("unmbt/kaguya-dev-host")
}

///|
fn trim_ws_str(s : String) -> String {
  s.trim(char_set=" \t\r\n").to_owned()
}

///|
fn extract_quoted_string_at(
  chars : Array[Char],
  start : Int32,
) -> (String, Int32)? {
  if start >= chars.length() || chars[start] != '"' {
    return None
  }
  let sb = StringBuilder()
  let mut i = start + 1
  while i < chars.length() {
    let ch = chars[i]
    if ch == '\\' && i + 1 < chars.length() {
      sb.write_char(chars[i + 1])
      i = i + 2
      continue
    }
    if ch == '"' {
      return Some((sb.to_string(), i + 1))
    }
    sb.write_char(ch)
    i = i + 1
  }
  None
}

///|
fn parse_modern_import_block_entries(body : String) -> Array[MirroredImport] {
  let out : Array[MirroredImport] = []
  let chars : Array[Char] = []
  for ch in body {
    chars.push(ch)
  }
  let mut i = 0
  while i < chars.length() {
    // Skip line comments
    if chars[i] == '/' && i + 1 < chars.length() && chars[i + 1] == '/' {
      while i < chars.length() && chars[i] != '\n' {
        i = i + 1
      }
      continue
    }
    if chars[i] == '"' {
      match extract_quoted_string_at(chars, i) {
        Some((pkg, next_i)) => {
          i = next_i
          // Skip horizontal whitespace to check for optional `@alias` or `as @alias`
          while i < chars.length() && (chars[i] == ' ' || chars[i] == '\t') {
            i = i + 1
          }
          let mut pkg_alias : String? = None
          // Support `as @alias` as well as `@alias`
          if i + 2 < chars.length() &&
            chars[i] == 'a' &&
            chars[i + 1] == 's' &&
            (chars[i + 2] == ' ' || chars[i + 2] == '\t') {
            i = i + 2
            while i < chars.length() && (chars[i] == ' ' || chars[i] == '\t') {
              i = i + 1
            }
          }
          if i < chars.length() && chars[i] == '@' {
            i = i + 1
            let ab = StringBuilder()
            while i < chars.length() {
              let c = chars[i]
              let code = c.to_int()
              let ok = (code >= 48 && code <= 57) ||
                (code >= 65 && code <= 90) ||
                (code >= 97 && code <= 122) ||
                c == '_' ||
                c == '-'
              if ok {
                ab.write_char(c)
                i = i + 1
              } else {
                break
              }
            }
            let a = ab.to_string()
            if a.length() > 0 {
              pkg_alias = Some(a)
            }
          }
          if pkg.length() > 0 {
            out.push({ pkg, pkg_alias, })
          }
        }
        None => break
      }
    } else {
      i = i + 1
    }
  }
  out
}

///|
/// Parse non-test package imports from a MoonBit `moon.pkg` (DSL) or legacy `moon.pkg.json` file.
pub fn parse_moon_pkg_imports(src : String) -> Array[MirroredImport] {
  let trimmed = trim_ws_str(src)
  if trimmed.has_prefix("{") {
    // Legacy `moon.pkg.json`
    let parsed = @json.parse(trimmed) catch { _ => return [] }
    let out : Array[MirroredImport] = []
    if parsed is Json::Object(root) {
      if root.get("import") is Some(Json::Array(arr)) {
        for item in arr {
          match item {
            Json::String(s) =>
              if s.length() > 0 {
                out.push({ pkg: s, pkg_alias: None, })
              }
            Json::Object(o) =>
              if o.get("path") is Some(Json::String(p)) && p.length() > 0 {
                let a = match o.get("alias") {
                  Some(Json::String(s)) if s.length() > 0 => Some(s)
                  _ => None
                }
                out.push({ pkg: p, pkg_alias: a, })
              }
            _ => ()
          }
        }
      }
    }
    return out
  }
  // Modern `moon.pkg` DSL: scan all `import { ... }` blocks, skipping `for "test"` / `for "wbtest"`.
  let out : Array[MirroredImport] = []
  let chars : Array[Char] = []
  for ch in src {
    chars.push(ch)
  }
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '/' && i + 1 < chars.length() && chars[i + 1] == '/' {
      while i < chars.length() && chars[i] != '\n' {
        i = i + 1
      }
      continue
    }
    if i + 6 <= chars.length() &&
      chars[i] == 'i' &&
      chars[i + 1] == 'm' &&
      chars[i + 2] == 'p' &&
      chars[i + 3] == 'o' &&
      chars[i + 4] == 'r' &&
      chars[i + 5] == 't' {
      let mut j = i + 6
      while j < chars.length() &&
            (
              chars[j] == ' ' ||
              chars[j] == '\t' ||
              chars[j] == '\r' ||
              chars[j] == '\n'
            ) {
        j = j + 1
      }
      if j < chars.length() && chars[j] == '{' {
        let body_start = j + 1
        let mut depth = 1
        j = body_start
        while j < chars.length() && depth > 0 {
          if chars[j] == '"' {
            match extract_quoted_string_at(chars, j) {
              Some((_, ni)) => j = ni
              None => break
            }
          } else {
            if chars[j] == '{' {
              depth = depth + 1
            } else if chars[j] == '}' {
              depth = depth - 1
            }
            j = j + 1
          }
        }
        let body_end = j - 1
        // Check whether followed by `for "test"` or `for "wbtest"`
        let mut k = j
        while k < chars.length() && (chars[k] == ' ' || chars[k] == '\t') {
          k = k + 1
        }
        let is_test_only = k + 3 <= chars.length() &&
          chars[k] == 'f' &&
          chars[k + 1] == 'o' &&
          chars[k + 2] == 'r'
        if !is_test_only && body_end > body_start {
          let sb = StringBuilder()
          for m in body_start..<body_end {
            sb.write_char(chars[m])
          }
          for entry in parse_modern_import_block_entries(sb.to_string()) {
            out.push(entry)
          }
        }
        i = j
        continue
      }
    }
    i = i + 1
  }
  out
}

///|
/// Parse module dependency specs (`"owner/mod@ver"`) from `moon.mod` (DSL) or `moon.mod.json`.
pub fn parse_moon_mod_imports(src : String) -> Array[String] {
  let trimmed = trim_ws_str(src)
  if trimmed.has_prefix("{") {
    let parsed = @json.parse(trimmed) catch { _ => return [] }
    let out : Array[String] = []
    if parsed is Json::Object(root) {
      if root.get("deps") is Some(Json::Object(deps)) {
        deps.each(fn(k, v) {
          if v is Json::String(ver) && ver.length() > 0 {
            out.push("\{k}@\{ver}")
          }
        })
      }
    }
    return out
  }
  let out : Array[String] = []
  for entry in parse_moon_pkg_imports(src) {
    out.push(entry.pkg)
  }
  out
}

///|
/// Render shadow `moon.mod` merging core `unmbt/kaguya@0.1.0` with host module dependencies.
pub fn render_shadow_moon_mod(host_mod_imports : Array[String]) -> String {
  let seen : Map[String, Bool] = Map([])
  let ordered : Array[String] = []
  let add_mod = fn(spec : String) {
    if spec.length() == 0 || is_native_only_mod_for_hmr(spec) {
      return
    }
    if !seen.contains(spec) {
      seen[spec] = true
      ordered.push(spec)
    }
  }
  add_mod("unmbt/kaguya@0.1.0")
  for spec in host_mod_imports {
    add_mod(spec)
  }
  let sb = StringBuilder()
  sb.write_string("name = \"unmbt/kaguya-hmr-shadow\"\n")
  sb.write_string("version = \"0.1.0\"\n")
  sb.write_string("preferred_target = \"js\"\n")
  sb.write_string("import {\n")
  for spec in ordered {
    sb.write_string("  \"\{spec}\",\n")
  }
  sb.write_string("}\n")
  sb.to_string()
}

///|
/// Render shadow `moon.pkg` merging Kaguya's 4 core JS-target runtime packages with every
/// JS-compatible package imported by the host package (including `ui_svg`, `ui_lottie`, `ui_mcp`,
/// `platform_shell`, `ui_webview`, and custom user packages with `@alias`).
pub fn render_shadow_moon_pkg(host_imports : Array[MirroredImport]) -> String {
  let seen : Map[String, Bool] = Map([])
  let ordered : Array[MirroredImport] = []
  let add_imp = fn(imp : MirroredImport) {
    if imp.pkg.length() == 0 || is_native_only_pkg_for_hmr(imp.pkg) {
      return
    }
    let key = match imp.pkg_alias {
      Some(a) => "\{imp.pkg}@\{a}"
      None => imp.pkg
    }
    if !seen.contains(key) {
      seen[key] = true
      ordered.push(imp)
    }
  }
  for
    core_pkg in [
      "unmbt/kaguya/packages/ui_dsl", "unmbt/kaguya/packages/ui_protocol", "unmbt/kaguya/packages/ui_reactive",
      "unmbt/kaguya/packages/ui_widgets",
    ] {
    add_imp({ pkg: core_pkg, pkg_alias: None, })
  }
  for imp in host_imports {
    add_imp(imp)
  }
  let sb = StringBuilder()
  sb.write_string("import {\n")
  for imp in ordered {
    match imp.pkg_alias {
      Some(a) => sb.write_string("  \"\{imp.pkg}\" @\{a},\n")
      None => sb.write_string("  \"\{imp.pkg}\",\n")
    }
  }
  sb.write_string("}\n")
  sb.write_string("pkgtype(kind: \"executable\")\n")
  sb.to_string()
}

///|
fn parent_dir_of(path : String) -> String {
  let chars : Array[Char] = []
  for ch in path {
    chars.push(if ch == '\\' { '/' } else { ch })
  }
  let mut last_slash = -1
  for i = chars.length() - 1; i >= 0; i = i - 1 {
    if chars[i] == '/' {
      last_slash = i
      break
    }
  }
  if last_slash <= 0 {
    return ""
  }
  let sb = StringBuilder()
  for i in 0..<last_slash {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn basename_of(path : String) -> String {
  let chars : Array[Char] = []
  for ch in path {
    chars.push(if ch == '\\' { '/' } else { ch })
  }
  let mut last_slash = -1
  for i = chars.length() - 1; i >= 0; i = i - 1 {
    if chars[i] == '/' {
      last_slash = i
      break
    }
  }
  let sb = StringBuilder()
  for i in (last_slash + 1)..<chars.length() {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn read_optional_utf8(path : String) -> String? {
  if path.length() == 0 || file_mtime_ms(path) <= 0L {
    return None
  }
  let txt = read_utf8_file(path) catch { _ => return None }
  Some(txt)
}

///|
fn find_nearest_mod_root(start_dir : String) -> String? {
  let mut cur = start_dir
  for _ in 0..<10 {
    if cur.length() == 0 {
      return None
    }
    if file_mtime_ms("\{cur}/moon.mod") > 0L ||
      file_mtime_ms("\{cur}/moon.mod.json") > 0L {
      return Some(cur)
    }
    let next = parent_dir_of(cur)
    if next == cur || next.length() == 0 {
      return None
    }
    cur = next
  }
  None
}

///|
/// Self-contained shadow MoonBit workspace that applies Dev-only 1:1 HMR source injection
/// (`js_shared_slots=true`) without modifying user `.mbt` files, dynamically mirrors host
/// `moon.mod`/`moon.pkg` imports and sibling `.mbt` files, and compiles incremental JS
/// artifacts ready for fine-grained V8 ESM local subtree HMR.
pub struct ShadowHmrProject {
  shadow_dir : String
  kaguya_root : String
  module_path : String
  mut entry_fn : String
  mut source_file : String
  pipeline : HmrPipeline
  mut last_moon_work : String
  mut last_moon_mod : String
  mut last_moon_pkg : String
  mut last_entry_written : String
  sibling_mtimes : Map[String, Int64]
  mut gen : Int32
}

///|
/// Create a shadow HMR build project rooted at `shadow_dir`, linking against local `kaguya_root`.
/// Pass `source_file` (path to the watched `.mbt` file) to dynamically mirror host package
/// `moon.pkg` / `moon.mod` imports and sibling `.mbt` files into the shadow workspace.
pub fn ShadowHmrProject::new(
  shadow_dir : String,
  kaguya_root : String,
  module_path~ : String = "app/hmr",
  entry_fn~ : String = "",
  source_file~ : String = "",
) -> ShadowHmrProject {
  {
    shadow_dir,
    kaguya_root,
    module_path,
    entry_fn,
    source_file,
    pipeline: HmrPipeline::new(),
    last_moon_work: "",
    last_moon_mod: "",
    last_moon_pkg: "",
    last_entry_written: "",
    sibling_mtimes: Map([]),
    gen: 0,
  }
}

///|
/// Update the watched host `.mbt` source path used for dynamic manifest & sibling mirroring.
pub fn ShadowHmrProject::set_source_file(
  self : ShadowHmrProject,
  source_file : String,
) -> Unit {
  self.source_file = source_file
}

///|
/// Expected compiled JS output path inside the shadow workspace.
pub fn ShadowHmrProject::js_output_path(self : ShadowHmrProject) -> String {
  "\{self.shadow_dir}/_build/js/debug/build/unmbt/kaguya-hmr-shadow/kaguya-hmr-shadow.js"
}

///|
fn ShadowHmrProject::sync_host_manifests_and_siblings(
  self : ShadowHmrProject,
) -> Unit raise DevHostError {
  let abs_root = abs_path(self.kaguya_root)
  let root_for_work = if abs_root.length() > 0 {
    abs_root
  } else {
    self.kaguya_root
  }
  let mut host_pkg_imports : Array[MirroredImport] = []
  let mut host_mod_imports : Array[String] = []
  let mut extra_work_member : String? = None

  if self.source_file.length() > 0 {
    let abs_src = abs_path(self.source_file)
    let eff_src = if abs_src.length() > 0 { abs_src } else { self.source_file }
    let pkg_dir = parent_dir_of(eff_src)
    let watched_base = basename_of(eff_src)
    if pkg_dir.length() > 0 {
      // 1. Dynamically mirror host `moon.pkg` or `moon.pkg.json`
      match read_optional_utf8("\{pkg_dir}/moon.pkg") {
        Some(pkg_src) => host_pkg_imports = parse_moon_pkg_imports(pkg_src)
        None =>
          if read_optional_utf8("\{pkg_dir}/moon.pkg.json") is Some(pkg_json) {
            host_pkg_imports = parse_moon_pkg_imports(pkg_json)
          }
      }
      // 2. Dynamically mirror nearest host `moon.mod` or `moon.mod.json`
      if find_nearest_mod_root(pkg_dir) is Some(mod_root) {
        if mod_root != root_for_work {
          extra_work_member = Some(mod_root)
        }
        match read_optional_utf8("\{mod_root}/moon.mod") {
          Some(mod_src) => host_mod_imports = parse_moon_mod_imports(mod_src)
          None =>
            if read_optional_utf8("\{mod_root}/moon.mod.json") is Some(mj) {
              host_mod_imports = parse_moon_mod_imports(mj)
            }
        }
      }
      // 3. Incrementally mirror sibling non-entry/non-test `.mbt` files in the same package
      for name in list_dir_entries(pkg_dir) {
        if !name.has_suffix(".mbt") ||
          name == watched_base ||
          name == "main.mbt" ||
          name.has_suffix("_test.mbt") ||
          name.has_suffix("_wbtest.mbt") ||
          name.has_suffix("_native.mbt") {
          continue
        }
        let sib_path = "\{pkg_dir}/\{name}"
        let mtime = file_mtime_ms(sib_path)
        let unchanged = match self.sibling_mtimes.get(name) {
          Some(prev) => prev == mtime && mtime > 0L
          None => false
        }
        if !unchanged {
          if read_optional_utf8(sib_path) is Some(sib_src) {
            write_utf8_file("\{self.shadow_dir}/\{name}", sib_src)
            self.sibling_mtimes[name] = mtime
          }
        }
      }
    }
  }

  let moon_work = match extra_work_member {
    Some(extra) =>
      "members = [\n  \"\{root_for_work}\",\n  \"\{extra}\",\n  \".\",\n]\n"
    None => "members = [\n  \"\{root_for_work}\",\n  \".\",\n]\n"
  }
  let moon_mod = render_shadow_moon_mod(host_mod_imports)
  let moon_pkg = render_shadow_moon_pkg(host_pkg_imports)

  // Only rewrite manifests when content actually changes to preserve incremental `_build` cache!
  if moon_work != self.last_moon_work {
    write_utf8_file("\{self.shadow_dir}/moon.work", moon_work)
    self.last_moon_work = moon_work
  }
  if moon_mod != self.last_moon_mod {
    write_utf8_file("\{self.shadow_dir}/moon.mod", moon_mod)
    self.last_moon_mod = moon_mod
  }
  if moon_pkg != self.last_moon_pkg {
    write_utf8_file("\{self.shadow_dir}/moon.pkg", moon_pkg)
    self.last_moon_pkg = moon_pkg
  }
}

///|
/// Inject 1:1 line-preserving HMR instrumentation into `source`, mirror host package dependencies
/// and sibling `.mbt` files into the shadow workspace, and run an incremental `moon build --target js`.
pub fn ShadowHmrProject::inject_and_build(
  self : ShadowHmrProject,
  source : String,
) -> ShadowBuildOutcome raise DevHostError {
  if !ensure_dir(self.shadow_dir) {
    raise DevHostError::IoFailure(path=self.shadow_dir)
  }
  let diff = self.pipeline.transform_source(
    self.module_path,
    source,
    js_shared_slots=true,
  )
  let resolved_entry = if self.entry_fn.length() > 0 {
    self.entry_fn
  } else if diff.injected.components.length() > 0 {
    diff.injected.components[diff.injected.components.length() - 1].fn_name
  } else {
    "app"
  }
  self.sync_host_manifests_and_siblings()
  if self.last_entry_written != resolved_entry {
    let main_mbt = "///|\nfn main {\n  @ui_protocol.install_event_bridge()\n  @ui_dsl.install_hmr_apply_hook()\n  if !@ui_dsl.is_hmr_patch_mode() {\n    let _ = @ui_reactive.with_scope(fn() { \{resolved_entry}() })\n    let _ = @ui_protocol.flush_frame()\n  }\n}\n"
    write_utf8_file("\{self.shadow_dir}/main.mbt", main_mbt)
    self.last_entry_written = resolved_entry
    self.entry_fn = resolved_entry
  }
  write_utf8_file("\{self.shadow_dir}/app.mbt", diff.injected.code)
  let abs_shadow = abs_path(self.shadow_dir)
  let dir_arg = if abs_shadow.length() > 0 {
    abs_shadow
  } else {
    self.shadow_dir
  }
  let (rc, diag) = run_build_command_capture(
    "moon -C \"\{dir_arg}\" build --target js",
  )
  if rc != 0 {
    return ShadowBuildOutcome::BuildFailed(
      exit_code=rc,
      diagnostics=diag,
      diff~,
    )
  }
  let js_code = read_utf8_file(self.js_output_path())
  self.gen = self.gen + 1
  ShadowBuildOutcome::Built(js_code~, diff~, gen=self.gen)
}

///|
/// Parsed target specification for single-component isolated sandbox preview (`--preview <pkg>:<fn>`).
#derive(Eq, Debug)
pub(all) struct PreviewTarget {
  /// Full MoonBit package import path (e.g. `"unmbt/kaguya/packages/demo_apps"`), empty for `.mbt` file preview.
  pkg_import : String
  /// Component function name to mount inside the preview sandbox.
  fn_name : String
  /// Optional source `.mbt` file path when previewing a single file directly (`path/to/app.mbt:fn_name`).
  watch_file : String?
}

///|
/// Parse a `--preview <pkg>:<component_fn>` specification into a structured `PreviewTarget`.
/// Supports:
/// - Package shorthand: `demo_apps:counter_app` -> `unmbt/kaguya/packages/demo_apps`
/// - Relative package path: `packages/demo_apps:showcase_app` -> `unmbt/kaguya/packages/demo_apps`
/// - Full package path: `unmbt/kaguya/packages/demo_apps:todo_app`
/// - Direct `.mbt` file: `cmd/hmr_demo/app.mbt:counter_card`
pub fn parse_preview_spec(
  spec : String,
  kaguya_root~ : String = ".",
) -> PreviewTarget? {
  let chars : Array[Char] = []
  for ch in spec {
    chars.push(ch)
  }
  let mut colon_idx = -1
  for i = chars.length() - 1; i >= 0; i = i - 1 {
    if chars[i] == ':' {
      colon_idx = i
      break
    }
  }
  if colon_idx <= 0 || colon_idx + 1 >= chars.length() {
    return None
  }
  let left_sb = StringBuilder()
  for i in 0..<colon_idx {
    left_sb.write_char(chars[i])
  }
  let right_sb = StringBuilder()
  for i in (colon_idx + 1)..<chars.length() {
    right_sb.write_char(chars[i])
  }
  let raw_pkg = left_sb.to_string()
  let fn_name = right_sb.to_string()
  if raw_pkg.length() == 0 || fn_name.length() == 0 {
    return None
  }
  if raw_pkg.has_suffix(".mbt") {
    let resolved_file = if file_mtime_ms(raw_pkg) > 0L {
      raw_pkg
    } else {
      "\{kaguya_root}/\{raw_pkg}"
    }
    return Some({ pkg_import: "", fn_name, watch_file: Some(resolved_file), })
  }
  let pkg_import = if raw_pkg.has_prefix("unmbt/kaguya/") {
    raw_pkg
  } else if raw_pkg.has_prefix("packages/") {
    "unmbt/kaguya/\{raw_pkg}"
  } else {
    "unmbt/kaguya/packages/\{raw_pkg}"
  }
  Some({ pkg_import, fn_name, watch_file: None, })
}

///|
/// Generate and build a single-component isolated preview sandbox in `self.shadow_dir`
/// for `target` (`--preview <pkg>:<component_fn>`), wrapping the component in a centered
/// theme-aware preview canvas ready for live GPU/Headless rendering and PNG capture.
pub fn ShadowHmrProject::build_preview(
  self : ShadowHmrProject,
  target : PreviewTarget,
) -> ShadowBuildOutcome raise DevHostError {
  if target.watch_file is Some(file_path) {
    self.entry_fn = target.fn_name
    self.source_file = file_path
    let src = read_utf8_file(file_path)
    return self.inject_and_build(src)
  }
  if !ensure_dir(self.shadow_dir) {
    raise DevHostError::IoFailure(path=self.shadow_dir)
  }
  let abs_root = abs_path(self.kaguya_root)
  let root_for_work = if abs_root.length() > 0 {
    abs_root
  } else {
    self.kaguya_root
  }
  let moon_work = "members = [\n  \"\{root_for_work}\",\n  \".\",\n]\n"
  let moon_mod =
    #|name = "unmbt/kaguya-hmr-shadow"
    #|version = "0.1.0"
    #|preferred_target = "js"
    #|import {
    #|  "unmbt/kaguya@0.1.0",
    #|}
    #|
  let moon_pkg = "import {\n" +
    "  \"unmbt/kaguya/packages/ui_dsl\",\n" +
    "  \"unmbt/kaguya/packages/ui_protocol\",\n" +
    "  \"unmbt/kaguya/packages/ui_reactive\",\n" +
    "  \"unmbt/kaguya/packages/ui_widgets\",\n" +
    "  \"\{target.pkg_import}\" @preview_target,\n" +
    "}\n" +
    "pkgtype(kind: \"executable\")\n"
  let main_mbt = "///|\n" +
    "fn main {\n" +
    "  @ui_protocol.install_event_bridge()\n" +
    "  @ui_dsl.install_hmr_apply_hook()\n" +
    "  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::light())\n" +
    "  let _ = @ui_reactive.with_scope(fn() {\n" +
    "    @ui_dsl.provide_theme(theme, fn() {\n" +
    "      @ui_dsl.column(\n" +
    "        width=@ui_protocol.Size::Fill,\n" +
    "        height=@ui_protocol.Size::Fill,\n" +
    "        padding=@ui_protocol.Edge::all(20.0),\n" +
    "        align=@ui_protocol.Align::Center,\n" +
    "        justify=@ui_protocol.Justify::Center,\n" +
    "        bg=@ui_dsl.use_theme_peek().bg_canvas,\n" +
    "        test_id=\"preview-sandbox-root\",\n" +
    "        children=[@preview_target.\{target.fn_name}()],\n" +
    "      )\n" +
    "    })\n" +
    "  })\n" +
    "  let _ = @ui_protocol.flush_frame()\n" +
    "}\n"
  write_utf8_file("\{self.shadow_dir}/moon.work", moon_work)
  write_utf8_file("\{self.shadow_dir}/moon.mod", moon_mod)
  write_utf8_file("\{self.shadow_dir}/moon.pkg", moon_pkg)
  write_utf8_file("\{self.shadow_dir}/main.mbt", main_mbt)
  write_utf8_file("\{self.shadow_dir}/app.mbt", "///|\n")
  let abs_shadow = abs_path(self.shadow_dir)
  let dir_arg = if abs_shadow.length() > 0 {
    abs_shadow
  } else {
    self.shadow_dir
  }
  let empty_diff : HmrSourceDiff = {
    module_path: target.pkg_import,
    injected: @hmr_injector.inject_hmr_source(target.pkg_import, ""),
    body_changed_ids: [],
    signature_changed_ids: [],
    added_ids: [],
  }
  let (rc, diag) = run_build_command_capture(
    "moon -C \"\{dir_arg}\" build --target js",
  )
  if rc != 0 {
    return ShadowBuildOutcome::BuildFailed(
      exit_code=rc,
      diagnostics=diag,
      diff=empty_diff,
    )
  }
  let js_code = read_utf8_file(self.js_output_path())
  self.gen = self.gen + 1
  ShadowBuildOutcome::Built(js_code~, diff=empty_diff, gen=self.gen)
}
