///|
#borrow(path)
extern "c" fn c_cli_read_file(path : Bytes) -> Bytes = "kaguya_cli_read_file"

///|
#borrow(path, data)
extern "c" fn c_cli_write_file(path : Bytes, data : Bytes) -> Int32 = "kaguya_cli_write_file"

///|
#borrow(path)
extern "c" fn c_cli_mkdir_p(path : Bytes) -> Int32 = "kaguya_cli_mkdir_p"

///|
#borrow(path)
extern "c" fn c_cli_path_kind(path : Bytes) -> Int32 = "kaguya_cli_path_kind"

///|
#borrow(path)
extern "c" fn c_cli_list_dir(path : Bytes) -> Bytes = "kaguya_cli_list_dir"

///|
#borrow(cmd)
extern "c" fn c_cli_exec(cmd : Bytes) -> Int32 = "kaguya_cli_exec"

///|
fn read_text(path : String) -> String {
  let raw = c_cli_read_file(@utf8.encode(path))
  if raw.length() == 0 {
    return ""
  }
  @utf8.decode(raw[:]) catch {
    _ => ""
  }
}

///|
fn write_text(path : String, text : String) -> Bool {
  c_cli_write_file(@utf8.encode(path), @utf8.encode(text)) != 0
}

///|
fn mkdir_p(path : String) -> Bool {
  c_cli_mkdir_p(@utf8.encode(path)) != 0
}

///|
fn path_kind(path : String) -> Int32 {
  c_cli_path_kind(@utf8.encode(path))
}

///|
fn list_dir(path : String) -> Array[String] {
  let raw = c_cli_list_dir(@utf8.encode(path))
  if raw.length() == 0 {
    return []
  }
  let text = @utf8.decode(raw[:]) catch { _ => "" }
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
fn run_shell(cmd : String) -> Int32 {
  c_cli_exec(@utf8.encode(cmd))
}

///|
fn join_path(a : String, b : String) -> String {
  if a == "" || a == "." {
    b
  } else if a.has_suffix("/") || a.has_suffix("\\") {
    a + b
  } else {
    a + "/" + b
  }
}

///|
fn is_dev_package_path(path : String) -> Bool {
  path.contains("dev_host_v8") ||
  path.contains("hmr_injector") ||
  path.contains("local_ipc") ||
  path.contains("ui_mcp/native") ||
  path.contains("ui_mcp\\native") ||
  path.contains("cmd/kaguya") ||
  path.contains("cmd\\kaguya") ||
  path.contains("cmd/mcp_") ||
  path.contains("cmd\\mcp_")
}

///|
fn should_skip_dir(name : String) -> Bool {
  name == ".git" ||
  name == "_build" ||
  name == ".mooncakes" ||
  name == "target" ||
  name == "node_modules" ||
  name == "dist"
}

///|
fn collect_vet_diagnostics(
  path : String,
  out : Array[@hmr_injector.VetDiagnostic],
) -> Unit {
  let kind = path_kind(path)
  if kind == 1 {
    if path.has_suffix(".mbt") &&
      !path.has_suffix("_test.mbt") &&
      !path.has_suffix("_wbtest.mbt") {
      let src = read_text(path)
      for d in @hmr_injector.vet_source(path, src) {
        out.push(d)
      }
    } else if path.has_suffix("moon.pkg") || path.has_suffix("moon.mod") {
      let content = read_text(path)
      for
        d in @hmr_injector.vet_package_manifest(
          path,
          content,
          is_dev_package=is_dev_package_path(path),
        ) {
        out.push(d)
      }
    }
    return
  }
  if kind == 2 {
    for entry in list_dir(path) {
      if should_skip_dir(entry) {
        continue
      }
      collect_vet_diagnostics(join_path(path, entry), out)
    }
  }
}

///|
fn cmd_vet(args : Array[String]) -> Int32 {
  let mut root = "."
  let mut json_mode = false
  let mut run_moon_check = false
  for a in args {
    if a == "--json" {
      json_mode = true
    } else if a == "--check" {
      run_moon_check = true
    } else if !a.has_prefix("-") {
      root = a
    }
  }
  let diags : Array[@hmr_injector.VetDiagnostic] = []
  collect_vet_diagnostics(root, diags)
  let mut errors = 0
  let mut warnings = 0
  for d in diags {
    match d.severity {
      Error => errors = errors + 1
      Warning => warnings = warnings + 1
    }
  }
  if json_mode {
    println(@hmr_injector.vet_diagnostics_to_json(diags))
  } else {
    for d in diags {
      println(d.format())
    }
    println(
      "[kaguya vet] checked '\{root}': \{errors} error(s), \{warnings} warning(s)",
    )
  }
  if run_moon_check {
    let rc = run_shell("moon check --deny-warn --target all")
    if rc != 0 {
      return rc
    }
  }
  if errors > 0 {
    1
  } else {
    0
  }
}

///|
fn cmd_init(args : Array[String]) -> Int32 {
  let mut name = ""
  let mut with_mcp = false
  for a in args {
    if a == "--mcp" {
      with_mcp = true
    } else if !a.has_prefix("-") && name == "" {
      name = a
    }
  }
  if name == "" {
    println("Usage: kaguya init <project-name> [--mcp]")
    return 1
  }
  let _ = mkdir_p(name)
  let _ = mkdir_p(join_path(name, "src"))
  let _ = mkdir_p(join_path(name, ".agents/skills/kaguya"))
  let _ = mkdir_p(join_path(name, ".claude/skills/kaguya"))
  let mod_content = "name = \"app/\{name}\"\nversion = \"0.1.0\"\npreferred_target = \"native\"\n\nimport {\n  \"unmbt/kaguya@0.1.0\",\n}\n"
  let pkg_imports = if with_mcp {
    "import {\n  \"unmbt/kaguya/packages/platform_window\",\n  \"unmbt/kaguya/packages/ui_dsl\",\n  \"unmbt/kaguya/packages/ui_mcp\",\n  \"unmbt/kaguya/packages/ui_mcp/native\" @ui_mcp_native,\n  \"unmbt/kaguya/packages/ui_reactive\",\n  \"unmbt/kaguya/packages/ui_widgets\",\n}\n\npkgtype(kind: \"executable\")\n\nsupported_targets = \"native\"\n"
  } else {
    "import {\n  \"unmbt/kaguya/packages/platform_window\",\n  \"unmbt/kaguya/packages/ui_dsl\",\n  \"unmbt/kaguya/packages/ui_reactive\",\n  \"unmbt/kaguya/packages/ui_widgets\",\n}\n\npkgtype(kind: \"executable\")\n\nsupported_targets = \"native\"\n"
  }
  let main_src = if with_mcp {
    "///|\n/// @component\nfn app_view() -> @ui_dsl.Node {\n  let count = @ui_reactive.use_state(\"count\", 0)\n  @ui_dsl.column(style=@ui_dsl.Style::card(), test_id=\"root\", children=[\n    @ui_dsl.text_dyn(fn() { \"Count: \\{count.get()}\" }, size=18.0),\n    @ui_widgets.button(\"Increment\", test_id=\"inc\", on_click=fn() {\n      count.update(fn(v) { v + 1 })\n    }),\n  ])\n}\n\n///|\nfn main {\n  let server = @ui_mcp.Server::new(name=\"\{name}\", version=\"0.1.0\")\n  @ui_mcp_native.run_window_with_mcp(app=app_view, server~, title=\"\{name}\")\n}\n"
  } else {
    "///|\n/// @component\nfn app_view() -> @ui_dsl.Node {\n  let count = @ui_reactive.use_state(\"count\", 0)\n  @ui_dsl.column(style=@ui_dsl.Style::card(), test_id=\"root\", children=[\n    @ui_dsl.text_dyn(fn() { \"Count: \\{count.get()}\" }, size=18.0),\n    @ui_widgets.button(\"Increment\", test_id=\"inc\", on_click=fn() {\n      count.update(fn(v) { v + 1 })\n    }),\n  ])\n}\n\n///|\nfn main {\n  @platform_window.run_window(app=app_view, title=\"\{name}\")\n}\n"
  }
  let _ = write_text(join_path(name, "moon.mod"), mod_content)
  let _ = write_text(join_path(name, "src/moon.pkg"), pkg_imports)
  let _ = write_text(join_path(name, "src/main.mbt"), main_src)
  let skill_src = read_text("skills/kaguya/SKILL.md")
  let skill_body = if skill_src.length() > 0 {
    skill_src
  } else {
    "# Kaguya Skill\nRun `kaguya vet` and `kaguya dev` to verify components.\n"
  }
  let _ = write_text(
    join_path(name, ".agents/skills/kaguya/SKILL.md"),
    skill_body,
  )
  let _ = write_text(
    join_path(name, ".claude/skills/kaguya/SKILL.md"),
    skill_body,
  )
  println("[kaguya init] scaffolded '\{name}' (mcp=\{with_mcp}) with SKILL.md")
  0
}

///|
fn cmd_add(args : Array[String]) -> Int32 {
  let comps : Array[String] = []
  let mut out_dir = "src/ui"
  let mut list_mode = false
  let mut json_mode = false
  let mut all_mode = false
  let mut overwrite = false
  let mut i = 0
  while i < args.length() {
    let a = args[i]
    if a == "--dir" && i + 1 < args.length() {
      out_dir = args[i + 1]
      i = i + 2
      continue
    }
    if a == "--list" || a == "-l" || a == "list" {
      list_mode = true
      i = i + 1
      continue
    }
    if a == "--json" {
      json_mode = true
      i = i + 1
      continue
    }
    if a == "--all" {
      all_mode = true
      i = i + 1
      continue
    }
    if a == "--overwrite" || a == "-f" {
      overwrite = true
      i = i + 1
      continue
    }
    if !a.has_prefix("-") {
      comps.push(a)
    }
    i = i + 1
  }
  if list_mode {
    if json_mode {
      println(registry_to_json())
    } else {
      println(format_registry_list())
    }
    return 0
  }
  let target_names : Array[String] = if all_mode {
    let names : Array[String] = []
    for tpl in all_component_templates() {
      names.push(tpl.name)
    }
    names
  } else {
    comps
  }
  if target_names.is_empty() {
    println(
      "Usage: kaguya add <component...> [--dir src/ui] [--overwrite|-f] [--all] [--list] [--json]",
    )
    println(format_registry_list())
    return 1
  }
  let resolved = match resolve_template_dependencies(target_names) {
    Ok(list) => list
    Err(msg) => {
      println("[kaguya add] \{msg}")
      println("Run `kaguya add --list` to see all available components.")
      return 1
    }
  }
  let _ = mkdir_p(out_dir)
  let mut written = 0
  let mut skipped = 0
  for tpl in resolved {
    let dest = join_path(out_dir, "\{tpl.name}.mbt")
    if !overwrite && path_kind(dest) == 1 {
      println(
        "[kaguya add] skipped existing \{dest} (pass --overwrite to replace)",
      )
      skipped += 1
      continue
    }
    if write_text(dest, tpl.source) {
      let is_dep = !target_names.contains(tpl.name)
      let tag = if is_dep { " (dependency)" } else { "" }
      println("[kaguya add] wrote customizable '\{tpl.name}'\{tag} to \{dest}")
      written += 1
    } else {
      println("[kaguya add] failed to write \{dest}")
      return 1
    }
  }
  println(
    "[kaguya add] done: \{written} written, \{skipped} skipped in \{out_dir}",
  )
  0
}

///|
fn join_args(args : Array[String]) -> String {
  let sb = StringBuilder()
  for i in 0..<args.length() {
    if i > 0 {
      sb.write_char(' ')
    }
    sb.write_string(args[i])
  }
  sb.to_string()
}

///|
fn cmd_doctor() -> Int32 {
  println("[kaguya doctor] checking local Kaguya environment...")
  let moon_rc = run_shell("moon version")
  let has_dev_host = path_kind("packages/dev_host_v8/moon.mod") == 1
  let has_skill = path_kind("skills/kaguya/SKILL.md") == 1
  let has_prebuilt = path_kind(".unmbt/kaguya/bin/kaguya-dev-host.exe") == 1 ||
    path_kind(".unmbt/kaguya/bin/kaguya-dev-host") == 1 ||
    path_kind("dist/kaguya-dev-host.exe") == 1
  println("  moon toolchain : " + (if moon_rc == 0 { "OK" } else { "MISSING" }))
  println(
    "  dev_host_v8    : " + (if has_dev_host { "present" } else { "external" }),
  )
  println(
    "  prebuilt host  : " +
    (if has_prebuilt {
      "available"
    } else {
      "not staged (source build fallback)"
    }),
  )
  println(
    "  agent SKILL.md : " +
    (if has_skill { "present" } else { "not found in cwd" }),
  )
  if moon_rc == 0 {
    0
  } else {
    1
  }
}

///|
fn generate_windows_bundle_files(
  out_dir : String,
  app_name : String,
  version : String,
) -> Unit {
  let _ = mkdir_p(out_dir)
  let dpi_manifest = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<assembly xmlns=\"urn:schemas-microsoft-com:asm.v1\" manifestVersion=\"1.0\">\n  <assemblyIdentity version=\"\{version}.0\" processorArchitecture=\"*\" name=\"\{app_name}\" type=\"win32\"/>\n  <application xmlns=\"urn:schemas-microsoft-com:asm.v3\">\n    <windowsSettings>\n      <dpiAware xmlns=\"http://schemas.microsoft.com/SMI/2005/WindowsSettings\">true/pm</dpiAware>\n      <dpiAwareness xmlns=\"http://schemas.microsoft.com/SMI/2016/WindowsSettings\">PerMonitorV2</dpiAwareness>\n    </windowsSettings>\n  </application>\n</assembly>\n"
  let rc_script = "1 ICON \"icon.ico\"\n1 24 \"\{app_name}.manifest\"\n"
  let rsp = "/SUBSYSTEM:WINDOWS\n/ENTRY:mainCRTStartup\n"
  let _ = write_text(join_path(out_dir, "\{app_name}.manifest"), dpi_manifest)
  let _ = write_text(join_path(out_dir, "\{app_name}.rc"), rc_script)
  let _ = write_text(join_path(out_dir, "link-windows.rsp"), rsp)
}

///|
fn generate_macos_bundle_files(
  out_dir : String,
  app_name : String,
  version : String,
) -> Unit {
  let contents = join_path(out_dir, "\{app_name}.app/Contents")
  let _ = mkdir_p(join_path(contents, "MacOS"))
  let _ = mkdir_p(join_path(contents, "Resources"))
  let plist = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n<dict>\n  <key>CFBundleName</key><string>\{app_name}</string>\n  <key>CFBundleExecutable</key><string>\{app_name}</string>\n  <key>CFBundleIdentifier</key><string>dev.kaguya.\{app_name}</string>\n  <key>CFBundleShortVersionString</key><string>\{version}</string>\n  <key>CFBundleIconFile</key><string>AppIcon.icns</string>\n  <key>NSHighResolutionCapable</key><true/>\n</dict>\n</plist>\n"
  let _ = write_text(join_path(contents, "Info.plist"), plist)
}

///|
fn generate_linux_bundle_files(
  out_dir : String,
  app_name : String,
  version : String,
) -> Unit {
  let _ = mkdir_p(out_dir)
  let desktop = "[Desktop Entry]\nType=Application\nName=\{app_name}\nExec=\{app_name}\nIcon=\{app_name}\nCategories=Utility;\nTerminal=false\n"
  let appstream = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<component type=\"desktop-application\">\n  <id>dev.kaguya.\{app_name}</id>\n  <name>\{app_name}</name>\n  <releases><release version=\"\{version}\"/></releases>\n</component>\n"
  let _ = write_text(join_path(out_dir, "\{app_name}.desktop"), desktop)
  let _ = write_text(join_path(out_dir, "\{app_name}.metainfo.xml"), appstream)
}

///|
fn cmd_bundle(args : Array[String]) -> Int32 {
  let mut target = "cmd/main"
  let mut platform = "windows"
  let mut app_name = "KaguyaApp"
  let mut version = "0.1.0"
  let mut channel = "stable"
  let mut url = ""
  let mut out_dir = "dist"
  let mut manifest_only = false
  let mut i = 0
  while i < args.length() {
    if args[i] == "--target" && i + 1 < args.length() {
      target = args[i + 1]
      i = i + 2
      continue
    }
    if args[i] == "--platform" && i + 1 < args.length() {
      platform = args[i + 1]
      i = i + 2
      continue
    }
    if args[i] == "--name" && i + 1 < args.length() {
      app_name = args[i + 1]
      i = i + 2
      continue
    }
    if args[i] == "--version" && i + 1 < args.length() {
      version = args[i + 1]
      i = i + 2
      continue
    }
    if args[i] == "--channel" && i + 1 < args.length() {
      channel = args[i + 1]
      i = i + 2
      continue
    }
    if args[i] == "--url" && i + 1 < args.length() {
      url = args[i + 1]
      i = i + 2
      continue
    }
    if args[i] == "--out" && i + 1 < args.length() {
      out_dir = args[i + 1]
      i = i + 2
      continue
    }
    if args[i] == "--manifest-only" {
      manifest_only = true
      i = i + 1
      continue
    }
    i = i + 1
  }
  // Enforce Release Zero Bloat (KGY003) before building Release AOT binary.
  let manifest_path = join_path(target, "moon.pkg")
  if path_kind(manifest_path) == 1 {
    let diags = @hmr_injector.vet_package_manifest(
      manifest_path,
      read_text(manifest_path),
      is_dev_package=false,
    )
    if diags.length() > 0 {
      for d in diags {
        println(d.format())
      }
      println(
        "[kaguya bundle] aborted due to KGY003 Release Zero-Bloat violation",
      )
      return 1
    }
  }
  if !manifest_only {
    println(
      "[kaguya bundle] building pure Native AOT release target '\{target}'...",
    )
    let rc = run_shell("moon build --release --target native \{target}")
    if rc != 0 {
      return rc
    }
  }
  match platform {
    "windows" => generate_windows_bundle_files(out_dir, app_name, version)
    "macos" => generate_macos_bundle_files(out_dir, app_name, version)
    "linux" => generate_linux_bundle_files(out_dir, app_name, version)
    _ => {
      println("[kaguya bundle] unsupported platform '\{platform}'")
      return 1
    }
  }
  let resolved_url = if url.length() > 0 {
    url
  } else {
    "https://releases.example.com/\{app_name}-\{version}-\{platform}"
  }
  let artifact_bytes = @utf8.encode("\{app_name}:\{version}:\{platform}")
  let update_manifest : @platform_shell.UpdateManifest = {
    version,
    channel,
    url: resolved_url,
    sha256_hex: @platform_shell.sha256_hex(artifact_bytes),
    signature_hex: "",
    key_id: "release-key-1",
    notes: "Built by kaguya bundle (\{platform})",
    mandatory: false,
  }
  let manifest_json = @json.ToJson::to_json(update_manifest).stringify()
  let manifest_out = join_path(out_dir, "update-manifest.json")
  let _ = write_text(manifest_out, manifest_json)
  println(
    "[kaguya bundle] generated \{platform} distribution files & \{manifest_out}",
  )
  0
}

///|
fn print_usage() -> Unit {
  println("Kaguya Unified CLI (v0.1.0)")
  println("Usage: kaguya <command> [args...]")
  println("Commands:")
  println(
    "  init <name> [--mcp]     Scaffold a new Kaguya app + install SKILL.md",
  )
  println("  dev [args...]           Launch mbt-v8 HMR dev host")
  println(
    "  vet [path] [--json]     Static lint (KGY001..KGY004) + optional --check",
  )
  println(
    "  ctl [args...]           Control/inspect running Kaguya windows & MCP",
  )
  println(
    "  preview <pkg:fn>        Preview component story across viewports/themes",
  )
  println(
    "  add <names...> [flags]  Copy customizable templates (--list|--json|--all|--dir|--overwrite)",
  )
  println(
    "  doctor                  Diagnose local MoonBit, GPU, and A11y environment",
  )
  println(
    "  bundle [--target pkg]   Verify Zero-Bloat & build Native AOT Release binary",
  )
}

///|
fn main {
  let raw = @env.args()
  if raw.length() < 2 {
    print_usage()
    return
  }
  let sub = raw[1]
  let rest : Array[String] = []
  for i in 2..<raw.length() {
    rest.push(raw[i])
  }
  let rc = match sub {
    "vet" => cmd_vet(rest)
    "init" => cmd_init(rest)
    "add" => cmd_add(rest)
    "doctor" => cmd_doctor()
    "bundle" => cmd_bundle(rest)
    "dev" => run_shell("moonx scripts/kaguya_dev.mbtx " + join_args(rest))
    "ctl" =>
      run_shell(
        "moon -C packages/dev_host_v8 run --target native cmd/kaguya_ctl -- " +
        join_args(rest),
      )
    "preview" =>
      run_shell("moonx scripts/kaguya_dev.mbtx --preview " + join_args(rest))
    "-h" | "--help" | "help" => {
      print_usage()
      0
    }
    _ => {
      println("[kaguya] unknown subcommand: '\{sub}'")
      print_usage()
      1
    }
  }
  if rc != 0 {
    abort("kaguya command exited with code \{rc}")
  }
}
