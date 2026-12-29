///|
/// Parsed CLI options for the Kaguya one-command live GPU + V8 ESM HMR development runner.
priv struct CliConfig {
  mut watch_mbt : String?
  mut preview_spec : String?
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
  mut no_ipc : Bool
  mut app_id : String
  mut instance_id : String
  mut display_name : String
  mut emit_tree : Bool
  mut strip_path : String?
  mut script_path : String?
  mut trace : Bool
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
    preview_spec: None,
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
    no_ipc: false,
    app_id: "kaguya_dev",
    instance_id: "",
    display_name: "",
    emit_tree: false,
    strip_path: None,
    script_path: None,
    trace: false,
  }
  let args = @env.args()
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    if (arg == "--watch" || arg == "--watch-mbt") && i + 1 < args.length() {
      cfg.watch_mbt = Some(args[i + 1])
      i = i + 2
    } else if arg == "--preview" && i + 1 < args.length() {
      cfg.preview_spec = Some(args[i + 1])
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
    } else if (arg == "--capture-png" || arg == "--snap") &&
      i + 1 < args.length() {
      cfg.capture_png = Some(args[i + 1])
      i = i + 2
    } else if arg == "--strip" && i + 1 < args.length() {
      cfg.strip_path = Some(args[i + 1])
      i = i + 2
    } else if arg == "--script" && i + 1 < args.length() {
      cfg.script_path = Some(args[i + 1])
      i = i + 2
    } else if arg == "--tree" {
      cfg.emit_tree = true
      i = i + 1
    } else if arg == "--app-id" && i + 1 < args.length() {
      cfg.app_id = args[i + 1]
      i = i + 2
    } else if arg == "--instance" && i + 1 < args.length() {
      cfg.instance_id = args[i + 1]
      i = i + 2
    } else if arg == "--display-name" && i + 1 < args.length() {
      cfg.display_name = args[i + 1]
      i = i + 2
    } else if arg == "--no-ipc" {
      cfg.no_ipc = true
      i = i + 1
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
    } else if arg == "--trace" {
      cfg.trace = true
      i = i + 1
    } else {
      i = i + 1
    }
  }
  if cfg.watch_mbt is None &&
    cfg.bundle_path is None &&
    cfg.preview_spec is None {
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
  ipc_srv : @dev_host_v8.DevAutomationServer?,
) -> Unit {
  let src = @dev_host_v8.read_utf8_file(mbt_path) catch {
    err => {
      let msg = format_dev_error(err)
      host.report_compile_error(
        msg,
        location=mbt_path,
        details="Failed to read source file.",
      )
      if ipc_srv is Some(s) {
        s.record_hmr_failed(-1, mbt_path, msg)
      }
      return
    }
  }
  let build_res = shadow.inject_and_build(src) catch {
    err => {
      let msg = format_dev_error(err)
      host.report_compile_error(
        msg,
        location=mbt_path,
        details="Shadow HMR workspace preparation failed.",
      )
      if ipc_srv is Some(s) {
        s.record_hmr_failed(-1, mbt_path, msg)
      }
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
      if ipc_srv is Some(s) {
        s.record_hmr_failed(exit_code, mbt_path, diagnostics)
      }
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
        if ipc_srv is Some(s) {
          s.record_hmr_built(
            gen,
            0,
            diff.body_changed_ids,
            diff.signature_changed_ids,
          )
        }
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
              if ipc_srv is Some(s) {
                s.record_hmr_built(
                  gen,
                  swapped,
                  diff.body_changed_ids,
                  diff.signature_changed_ids,
                )
              }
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
              if ipc_srv is Some(s) {
                s.record_hmr_built(
                  gen,
                  0,
                  diff.body_changed_ids,
                  diff.signature_changed_ids,
                )
              }
              println(
                "[kaguya_dev] full context remount applied (HostStateStore preserved) nodes=\{host.app().live_node_count()}",
              )
            }
        }
      }
  }
}

///|
fn renderer_info_to_json_string(info : @platform_window.RendererInfo) -> String {
  let m : Map[String, Json] = Map([])
  m["backend_name"] = Json::string(info.backend_name)
  m["gpu_adapter"] = Json::string(info.gpu_adapter)
  m["is_gpu_accelerated"] = Json::boolean(info.is_gpu_accelerated)
  m["fallback_reason"] = Json::string(info.fallback_reason)
  m["atlas_width"] = Json::number(info.atlas_width.to_double())
  m["atlas_height"] = Json::number(info.atlas_height.to_double())
  m["atlas_glyph_count"] = Json::number(info.atlas_glyph_count.to_double())
  m["last_quad_count"] = Json::number(info.last_quad_count.to_double())
  m["last_frame_ms"] = Json::number(info.last_frame_ms.to_double())
  Json::object(m).stringify()
}

///|
fn main {
  let cfg = parse_cli()
  @platform_window.install_native_text_renderer()
  let host_cfg = {
    ..@dev_host_v8.DevHostConfig::default(),
    viewport_width: cfg.width,
    viewport_height: cfg.height,
    trace_enabled: cfg.trace,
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

  let ipc_srv : @dev_host_v8.DevAutomationServer? = if !cfg.no_ipc && !cfg.once {
    let srv = @dev_host_v8.DevAutomationServer::start(
      app_id=cfg.app_id,
      instance_id=cfg.instance_id,
      display_name=cfg.display_name,
    )
    println("[kaguya_dev] ipc listening endpoint=\{srv.endpoint()}")
    Some(srv)
  } else {
    None
  }

  match cfg.preview_spec {
    Some(spec) =>
      match @dev_host_v8.parse_preview_spec(spec, kaguya_root=cfg.kaguya_root) {
        Some(target) =>
          match target.watch_file {
            Some(mbt_path) => {
              cfg.watch_mbt = Some(mbt_path)
              cfg.entry_fn = target.fn_name
            }
            None => {
              let shadow = @dev_host_v8.ShadowHmrProject::new(
                "\{cfg.shadow_dir}_preview",
                cfg.kaguya_root,
                module_path=target.pkg_import,
                entry_fn=target.fn_name,
              )
              shadow_opt = Some(shadow)
              let build_res : @dev_host_v8.ShadowBuildOutcome? = Some(
                shadow.build_preview(target),
              ) catch {
                err => {
                  host.report_compile_error(
                    format_dev_error(err),
                    location=spec,
                    details="Preview sandbox build failed.",
                  )
                  None
                }
              }
              match build_res {
                None => ()
                Some(BuildFailed(exit_code~, diagnostics~, ..)) => {
                  println(
                    "[kaguya_dev] preview build failed (exit=\{exit_code}) for \{spec}",
                  )
                  host.report_compile_error(
                    "Preview build exited with code \{exit_code}",
                    location=spec,
                    details=truncate_diag(diagnostics, 240),
                  )
                }
                Some(Built(js_code~, ..)) => {
                  let _ = host.eval_guest_js(js_code, filename="hmr_preview.js") catch {
                    err => {
                      host.report_compile_error(
                        format_dev_error(err),
                        location=spec,
                        details="Preview mount failed.",
                      )
                      ""
                    }
                  }
                  mounted.val = true
                  host.clear_error_overlay()
                  host.advance_frame()
                  println(
                    "[kaguya_dev] preview mounted spec=\{spec} nodes=\{host.app().live_node_count()}",
                  )
                }
              }
            }
          }
        None =>
          println(
            "[kaguya_dev] invalid --preview spec '\{spec}' (expected <pkg>:<component_fn>)",
          )
      }
    None => ()
  }

  match cfg.watch_mbt {
    Some(mbt_path) => {
      let shadow = @dev_host_v8.ShadowHmrProject::new(
        cfg.shadow_dir,
        cfg.kaguya_root,
        module_path="app/live",
        entry_fn=cfg.entry_fn,
        source_file=mbt_path,
      )
      shadow_opt = Some(shadow)
      last_mbt_mtime = @dev_host_v8.file_mtime_ms(mbt_path)
      apply_shadow_update(host, shadow, mbt_path, mounted, ipc_srv)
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
  if ipc_srv is Some(s) {
    s.set_wake_handle(win.wake_os_handle())
    s.record_frame(host.app())
  }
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

  let dispatcher = @engine_core.AutomationDispatcher::new(host.app())
  if cfg.script_path is Some(sp) {
    if @platform_window.read_utf8_file(sp) is Some(script_src) {
      let rep = dispatcher.run_script_json(script_src)
      for t in rep.trees {
        println(t)
      }
      for s in rep.snapshots {
        println(s)
      }
      rep.png_outputs.each(fn(name, bytes) {
        let _ = @platform_window.write_png_file(name, bytes)
      })
      println(
        "[kaguya_dev] script ok=\{rep.ok} steps=\{rep.steps_executed} assertions=\{rep.assertions_passed}",
      )
    }
  }
  if cfg.emit_tree {
    println(dispatcher.tree().to_accesskit_json())
  }
  if cfg.strip_path is Some(sp) {
    let strip_png = dispatcher.render_keyframe_strip_png([
      0.0, 32.0, 64.0, 128.0,
    ])
    let ok = @platform_window.write_png_file(sp, strip_png)
    println(
      "[kaguya_dev] strip ok=\{ok} bytes=\{strip_png.length()} path=\{sp}",
    )
  }

  if cfg.capture_png is Some(png_path) {
    if win.capture_png_bytes() is Some(png_bytes) {
      let ok = @platform_window.write_png_file(png_path, png_bytes)
      println(
        "[kaguya_dev] capture_png ok=\{ok} bytes=\{png_bytes.length()} path=\{png_path}",
      )
    }
  }

  if !cfg.once {
    let watch_target : String? = match (cfg.watch_mbt, cfg.bundle_path) {
      (Some(p), _) => Some(p)
      (None, Some(p)) => Some(p)
      _ => None
    }
    let watcher_opt : @dev_host_v8.FileWatcher? = match watch_target {
      Some(p) => {
        let w = @dev_host_v8.FileWatcher::start(p, win.wake_os_handle())
        if w.is_active() {
          Some(w)
        } else {
          None
        }
      }
      None => None
    }
    let mut poll_ticks = 0
    while win.is_open() {
      let has_watcher = watcher_opt is Some(_)
      // True zero-timer idle sleep (-1 / INFINITE) when OS file watcher is active and no animations run!
      let wait_ms = if host.app().active_animation_count() > 0 {
        8
      } else if has_watcher {
        -1
      } else {
        250
      }
      win.wait_events(timeout_ms=wait_ms)
      let cur_scale = win.scale_factor()
      if cur_scale != host.app().scale_factor() {
        host.app().set_scale_factor(cur_scale)
      }
      if ipc_srv is Some(srv) {
        let rinfo = renderer_info_to_json_string(win.renderer_info())
        let handled = srv.poll_and_handle(host, renderer_info_json=rinfo, on_reload=fn() {
          match (cfg.watch_mbt, shadow_opt) {
            (Some(mbt_path), Some(shadow)) => {
              apply_shadow_update(host, shadow, mbt_path, mounted, ipc_srv)
              true
            }
            _ => false
          }
        })
        if handled > 0 {
          srv.record_frame(host.app())
        }
      }
      if !win.pump_frame(host.app(), bg~) {
        break
      }
      if cfg.trace {
        let fms = win.renderer_info().last_frame_ms.to_double()
        if host.flush_causal_trace(frame_ms=fms) is Some(trace_line) {
          println(trace_line)
        }
      }
      let should_check_files = match watcher_opt {
        Some(w) => w.take_changed()
        None => {
          poll_ticks = poll_ticks + 1
          if poll_ticks >= 2 {
            poll_ticks = 0
            true
          } else {
            false
          }
        }
      }
      if should_check_files {
        match (cfg.watch_mbt, shadow_opt) {
          (Some(mbt_path), Some(shadow)) => {
            let mtime = @dev_host_v8.file_mtime_ms(mbt_path)
            if mtime > 0L && mtime != last_mbt_mtime {
              last_mbt_mtime = mtime
              println(
                "[kaguya_dev] detected save on \{mbt_path}, rebuilding...",
              )
              apply_shadow_update(host, shadow, mbt_path, mounted, ipc_srv)
              let _ = win.render_and_present(host.app(), bg~)
              if ipc_srv is Some(srv) {
                srv.record_frame(host.app())
              }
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
                if ipc_srv is Some(srv) {
                  srv.record_frame(host.app())
                }
              }
            }
        }
      }
    }
    if watcher_opt is Some(w) {
      w.stop()
    }
  }

  if ipc_srv is Some(srv) {
    srv.stop()
  }
  win.close()
  host.dispose()
  @platform_window.clear_native_text_renderer()
}
