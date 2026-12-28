///|
/// Parsed CLI options for the Kaguya one-command live GPU + V8 ESM HMR development runner.
priv struct CliConfig {
  mut watch_mbt : String?
  mut entry_fn : String
  mut kaguya_root : String
  mut shadow_dir : String
  mut bundle_path : String?
  mut mount_expr : String
  mut capture_png : String?
  mut width : Int32
  mut height : Int32
  mut headless : Bool
  mut once : Bool
}

///|
fn format_dev_error(err : @dev_host_v8.DevHostError) -> String {
  match err {
    @dev_host_v8.DevHostError::V8Failure(message~) => "V8Failure: \{message}"
    @dev_host_v8.DevHostError::ProtocolFailure(err~) =>
      "ProtocolFailure: \{@debug.to_string(err)}"
    @dev_host_v8.DevHostError::IoFailure(path~) => "IoFailure: \{path}"
    @dev_host_v8.DevHostError::Disposed => "Disposed"
  }
}

///|
fn parse_i32_or(s : String, fallback : Int32) -> Int32 {
  let mut acc = 0
  let mut has_digit = false
  for ch in s {
    let code = ch.to_int()
    if code >= 48 && code <= 57 {
      has_digit = true
      acc = acc * 10 + (code - 48)
    } else {
      return fallback
    }
  }
  if has_digit && acc > 0 {
    acc
  } else {
    fallback
  }
}

///|
fn detect_default_kaguya_root() -> String {
  if @dev_host_v8.file_mtime_ms("cmd/hmr_demo/app.mbt") > 0L {
    "."
  } else if @dev_host_v8.file_mtime_ms("../../cmd/hmr_demo/app.mbt") > 0L {
    "../.."
  } else {
    "."
  }
}

///|
fn truncate_diag(s : String, max_chars : Int32) -> String {
  let sb = StringBuilder()
  let mut n = 0
  for ch in s {
    if n >= max_chars {
      sb.write_string("...")
      break
    }
    if ch == '\r' {
      continue
    }
    sb.write_char(ch)
    n = n + 1
  }
  sb.to_string()
}

///|
fn parse_cli() -> CliConfig {
  let root = detect_default_kaguya_root()
  let cfg : CliConfig = {
    watch_mbt: None,
    entry_fn: "",
    kaguya_root: root,
    shadow_dir: "\{root}/_build/kaguya_hmr_shadow",
    bundle_path: None,
    mount_expr: "__kaguya_demo_mount_counter()",
    capture_png: None,
    width: 600,
    height: 440,
    headless: false,
    once: false,
  }
  let args = @env.args()
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    if (arg == "--watch" || arg == "--watch-mbt") && i + 1 < args.length() {
      cfg.watch_mbt = Some(args[i + 1])
      i = i + 2
    } else if arg == "--entry" && i + 1 < args.length() {
      cfg.entry_fn = args[i + 1]
      i = i + 2
    } else if arg == "--root" && i + 1 < args.length() {
      cfg.kaguya_root = args[i + 1]
      cfg.shadow_dir = "\{args[i + 1]}/_build/kaguya_hmr_shadow"
      i = i + 2
    } else if arg == "--shadow-dir" && i + 1 < args.length() {
      cfg.shadow_dir = args[i + 1]
      i = i + 2
    } else if arg == "--bundle" && i + 1 < args.length() {
      cfg.bundle_path = Some(args[i + 1])
      i = i + 2
    } else if arg == "--mount" && i + 1 < args.length() {
      cfg.mount_expr = args[i + 1]
      i = i + 2
    } else if arg == "--capture-png" && i + 1 < args.length() {
      cfg.capture_png = Some(args[i + 1])
      i = i + 2
    } else if arg == "--width" && i + 1 < args.length() {
      cfg.width = parse_i32_or(args[i + 1], cfg.width)
      i = i + 2
    } else if arg == "--height" && i + 1 < args.length() {
      cfg.height = parse_i32_or(args[i + 1], cfg.height)
      i = i + 2
    } else if arg == "--headless" {
      cfg.headless = true
      i = i + 1
    } else if arg == "--once" {
      cfg.once = true
      i = i + 1
    } else {
      i = i + 1
    }
  }
  if cfg.watch_mbt is None && cfg.bundle_path is None {
    cfg.watch_mbt = Some("\{cfg.kaguya_root}/cmd/hmr_demo/app.mbt")
  }
  cfg
}

///|
fn load_or_reload_bundle(
  host : @dev_host_v8.DevHostRuntime,
  bundle_path : String,
  mount_expr : String,
  is_reload : Bool,
) -> Unit {
  if is_reload {
    host.recycle_context_now() catch {
      err => {
        host.report_compile_error(
          format_dev_error(err),
          location=bundle_path,
          details="Context recycle failed.",
        )
        return
      }
    }
  }
  let _ = host.eval_guest_file(bundle_path) catch {
    err => {
      host.report_compile_error(
        format_dev_error(err),
        location=bundle_path,
        details="Fix the error and save to hot-reload automatically.",
      )
      return
    }
  }
  let _ = host.eval_guest_js(mount_expr, filename="kaguya_dev_mount.js") catch {
    err => {
      host.report_compile_error(
        format_dev_error(err),
        location=bundle_path,
        details=mount_expr,
      )
      return
    }
  }
  host.clear_error_overlay()
  host.advance_frame()
}

///|
fn apply_shadow_update(
  host : @dev_host_v8.DevHostRuntime,
  shadow : @dev_host_v8.ShadowHmrProject,
  mbt_path : String,
  mounted : Ref[Bool],
) -> Unit {
  let src = @dev_host_v8.read_utf8_file(mbt_path) catch {
    err => {
      host.report_compile_error(
        format_dev_error(err),
        location=mbt_path,
        details="Failed to read source file.",
      )
      return
    }
  }
  let build_res = shadow.inject_and_build(src) catch {
    err => {
      host.report_compile_error(
        format_dev_error(err),
        location=mbt_path,
        details="Shadow HMR workspace preparation failed.",
      )
      return
    }
  }
  match build_res {
    BuildFailed(exit_code~, diagnostics~, ..) => {
      println("[kaguya_dev] build failed (exit=\{exit_code}) for \{mbt_path}")
      host.report_compile_error(
        "MoonBit build exited with code \{exit_code}",
        location=mbt_path,
        details=truncate_diag(diagnostics, 240),
      )
    }
    Built(js_code~, diff~, gen~) =>
      if !mounted.val {
        let _ = host.eval_guest_js(js_code, filename="hmr_initial.js") catch {
          err => {
            host.report_compile_error(
              format_dev_error(err),
              location=mbt_path,
              details="Initial V8 mount failed.",
            )
            return
          }
        }
        mounted.val = true
        host.clear_error_overlay()
        host.advance_frame()
        println(
          "[kaguya_dev] initial mount ok components=\{diff.injected.components.length()} nodes=\{host.app().live_node_count()}",
        )
      } else {
        let (swapped, outcome) = host.apply_compiled_mbt_hmr(js_code, gen~) catch {
          err => {
            host.report_compile_error(
              format_dev_error(err),
              location=mbt_path,
              details="V8 ESM HMR patch failed.",
            )
            return
          }
        }
        match outcome {
          @dev_host_v8.HmrOutcome::NoChanges => ()
          @dev_host_v8.HmrOutcome::RolledBack(overlay~) =>
            println(
              "[kaguya_dev] runtime error rolled back: \{overlay.message}",
            )
          @dev_host_v8.HmrOutcome::Applied(..) =>
            if swapped > 0 {
              println(
                "[kaguya_dev] fine-grained V8 ESM HMR applied! swapped=\{swapped} body=\{diff.body_changed_ids.length()} sig=\{diff.signature_changed_ids.length()} nodes=\{host.app().live_node_count()} recycles=\{host.recycle_count()}",
              )
            } else {
              // No @component boundary changed (e.g. non-component helper edit):
              // safely recycle Context and re-mount while preserving HostStateStore.
              host.recycle_context_now() catch {
                err => {
                  host.report_compile_error(
                    format_dev_error(err),
                    location=mbt_path,
                    details="Context recycle fallback failed.",
                  )
                  return
                }
              }
              let _ = host.eval_guest_js(js_code, filename="hmr_remount.js") catch {
                err => {
                  host.report_compile_error(
                    format_dev_error(err),
                    location=mbt_path,
                    details="Remount after recycle failed.",
                  )
                  return
                }
              }
              host.clear_error_overlay()
              host.advance_frame()
              println(
                "[kaguya_dev] full context remount applied (HostStateStore preserved) nodes=\{host.app().live_node_count()}",
              )
            }
        }
      }
  }
}

///|
fn main {
  let cfg = parse_cli()
  @platform_window.install_native_text_renderer()
  let host_cfg = {
    ..@dev_host_v8.DevHostConfig::default(),
    viewport_width: cfg.width,
    viewport_height: cfg.height,
  }
  let host = @dev_host_v8.DevHostRuntime::new(config=host_cfg) catch {
    err => {
      println(
        "[kaguya_dev] failed to initialize V8 dev host: \{format_dev_error(err)}",
      )
      @platform_window.clear_native_text_renderer()
      return
    }
  }

  let mounted : Ref[Bool] = Ref(false)
  let mut shadow_opt : @dev_host_v8.ShadowHmrProject? = None
  let mut last_mbt_mtime : Int64 = -1L
  let mut last_bundle_mtime : Int64 = -1L

  match cfg.watch_mbt {
    Some(mbt_path) => {
      let shadow = @dev_host_v8.ShadowHmrProject::new(
        cfg.shadow_dir,
        cfg.kaguya_root,
        module_path="app/live",
        entry_fn=cfg.entry_fn,
      )
      shadow_opt = Some(shadow)
      last_mbt_mtime = @dev_host_v8.file_mtime_ms(mbt_path)
      apply_shadow_update(host, shadow, mbt_path, mounted)
    }
    None =>
      if cfg.bundle_path is Some(bundle_path) {
        last_bundle_mtime = @dev_host_v8.file_mtime_ms(bundle_path)
        load_or_reload_bundle(host, bundle_path, cfg.mount_expr, false)
        mounted.val = true
      }
  }

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Kaguya Dev V8 HMR (\{@platform_window.platform_backend_name()})",
      width=cfg.width,
      height=cfg.height,
      headless=cfg.headless,
    ),
  )
  let bg = @ui_protocol.Color::hex(0xF8FAFCU)
  host.app().set_scale_factor(win.scale_factor())
  let _ = win.render_and_present(host.app(), bg~)
  let info = win.renderer_info()
  let watch_desc = match cfg.watch_mbt {
    Some(p) => "watch=\{p}"
    None =>
      match cfg.bundle_path {
        Some(b) => "bundle=\{b}"
        None => "none"
      }
  }
  println(
    "[kaguya_dev] ready backend=\{@platform_window.platform_backend_name()} renderer=\{info.backend_name} gpu=\{info.is_gpu_accelerated} adapter=\"\{info.gpu_adapter}\" nodes=\{host.app().live_node_count()} \{watch_desc}",
  )

  if cfg.capture_png is Some(png_path) {
    if win.capture_png_bytes() is Some(png_bytes) {
      let ok = @platform_window.write_png_file(png_path, png_bytes)
      println(
        "[kaguya_dev] capture_png ok=\{ok} bytes=\{png_bytes.length()} path=\{png_path}",
      )
    }
  }

  if !cfg.once {
    let mut poll_ticks = 0
    while win.is_open() {
      let wait_ms = if host.app().active_animation_count() > 0 { 8 } else { 25 }
      win.wait_events(timeout_ms=wait_ms)
      let cur_scale = win.scale_factor()
      if cur_scale != host.app().scale_factor() {
        host.app().set_scale_factor(cur_scale)
      }
      if !win.pump_frame(host.app(), bg~) {
        break
      }
      poll_ticks = poll_ticks + 1
      if poll_ticks >= 6 {
        poll_ticks = 0
        match (cfg.watch_mbt, shadow_opt) {
          (Some(mbt_path), Some(shadow)) => {
            let mtime = @dev_host_v8.file_mtime_ms(mbt_path)
            if mtime > 0L && mtime != last_mbt_mtime {
              last_mbt_mtime = mtime
              println(
                "[kaguya_dev] detected save on \{mbt_path}, rebuilding...",
              )
              apply_shadow_update(host, shadow, mbt_path, mounted)
              let _ = win.render_and_present(host.app(), bg~)
            }
          }
          _ =>
            if cfg.bundle_path is Some(bundle_path) {
              let b_mtime = @dev_host_v8.file_mtime_ms(bundle_path)
              if b_mtime > 0L && b_mtime != last_bundle_mtime {
                last_bundle_mtime = b_mtime
                println("[kaguya_dev] hot-reloading \{bundle_path} ...")
                load_or_reload_bundle(host, bundle_path, cfg.mount_expr, true)
                let _ = win.render_and_present(host.app(), bg~)
              }
            }
        }
      }
    }
  }

  win.close()
  host.dispose()
  @platform_window.clear_native_text_renderer()
}
