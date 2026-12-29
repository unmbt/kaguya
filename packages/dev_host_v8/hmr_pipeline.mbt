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
#borrow(cmd_bytes)
extern "c" fn c_run_shell_cmd_capture(cmd_bytes : Bytes) -> Bytes = "kaguya_run_shell_cmd_capture"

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
/// Self-contained shadow MoonBit workspace that applies Dev-only 1:1 HMR source injection
/// (`js_shared_slots=true`) without modifying user `.mbt` files and compiles incremental JS
/// artifacts ready for fine-grained V8 ESM local subtree HMR.
pub struct ShadowHmrProject {
  shadow_dir : String
  kaguya_root : String
  module_path : String
  mut entry_fn : String
  pipeline : HmrPipeline
  mut initialized : Bool
  mut last_entry_written : String
  mut gen : Int32
}

///|
/// Create a shadow HMR build project rooted at `shadow_dir`, linking against local `kaguya_root`.
pub fn ShadowHmrProject::new(
  shadow_dir : String,
  kaguya_root : String,
  module_path~ : String = "app/hmr",
  entry_fn~ : String = "",
) -> ShadowHmrProject {
  {
    shadow_dir,
    kaguya_root,
    module_path,
    entry_fn,
    pipeline: HmrPipeline::new(),
    initialized: false,
    last_entry_written: "",
    gen: 0,
  }
}

///|
/// Expected compiled JS output path inside the shadow workspace.
pub fn ShadowHmrProject::js_output_path(self : ShadowHmrProject) -> String {
  "\{self.shadow_dir}/_build/js/debug/build/unmbt/kaguya-hmr-shadow/kaguya-hmr-shadow.js"
}

///|
/// Inject 1:1 line-preserving HMR instrumentation into `source`, write to the shadow package,
/// and run an incremental `moon build --target js`.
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
  if !self.initialized {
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
    let moon_pkg =
      #|import {
      #|  "unmbt/kaguya/packages/ui_dsl",
      #|  "unmbt/kaguya/packages/ui_protocol",
      #|  "unmbt/kaguya/packages/ui_reactive",
      #|  "unmbt/kaguya/packages/ui_widgets",
      #|}
      #|pkgtype(kind: "executable")
      #|
    write_utf8_file("\{self.shadow_dir}/moon.work", moon_work)
    write_utf8_file("\{self.shadow_dir}/moon.mod", moon_mod)
    write_utf8_file("\{self.shadow_dir}/moon.pkg", moon_pkg)
    self.initialized = true
  }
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
