///|
/// CLI configuration for the Kaguya headless deterministic batch runner (`--tree`/`--snap`/`--strip`/`--script`).
priv struct HeadlessCliConfig {
  mut demo : String
  mut width : Int32
  mut height : Int32
  mut scale : Double
  mut native_font : Bool
  mut emit_tree : Bool
  mut emit_snapshot : Bool
  mut snapshot_interactive : Bool
  mut snap_path : String?
  mut strip_path : String?
  mut strip_deltas : Array[Double]
  mut script_path : String?
  mut out_dir : String
}

///|
fn parse_i32_positive(s : String, fallback : Int32) -> Int32 {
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
fn parse_double_simple(s : String) -> Double? {
  let mut int_part = 0.0
  let mut frac_part = 0.0
  let mut frac_scale = 0.1
  let mut in_frac = false
  let mut has_digit = false
  for ch in s {
    if ch == ' ' || ch == '\t' {
      continue
    }
    if ch == '.' && !in_frac {
      in_frac = true
      continue
    }
    let code = ch.to_int()
    if code >= 48 && code <= 57 {
      has_digit = true
      let d = (code - 48).to_double()
      if in_frac {
        frac_part = frac_part + d * frac_scale
        frac_scale = frac_scale * 0.1
      } else {
        int_part = int_part * 10.0 + d
      }
    } else {
      return None
    }
  }
  if has_digit {
    Some(int_part + frac_part)
  } else {
    None
  }
}

///|
fn parse_deltas_csv(raw : String) -> Array[Double] {
  let out : Array[Double] = []
  let sb = StringBuilder()
  for ch in raw {
    if ch == ',' {
      if parse_double_simple(sb.to_string()) is Some(v) {
        out.push(v)
      }
      sb.reset()
    } else {
      sb.write_char(ch)
    }
  }
  let tail = sb.to_string()
  if tail.length() > 0 {
    if parse_double_simple(tail) is Some(v) {
      out.push(v)
    }
  }
  out
}

///|
fn parse_headless_args(args : Array[String]) -> HeadlessCliConfig {
  let cfg : HeadlessCliConfig = {
    demo: "counter",
    width: 480,
    height: 360,
    scale: 1.0,
    native_font: false,
    emit_tree: false,
    emit_snapshot: false,
    snapshot_interactive: true,
    snap_path: None,
    strip_path: None,
    strip_deltas: [0.0, 32.0, 64.0, 128.0],
    script_path: None,
    out_dir: "",
  }
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    if arg == "--demo" && i + 1 < args.length() {
      cfg.demo = args[i + 1]
      i = i + 2
    } else if arg == "--width" && i + 1 < args.length() {
      cfg.width = parse_i32_positive(args[i + 1], cfg.width)
      i = i + 2
    } else if arg == "--height" && i + 1 < args.length() {
      cfg.height = parse_i32_positive(args[i + 1], cfg.height)
      i = i + 2
    } else if arg == "--scale" && i + 1 < args.length() {
      if parse_double_simple(args[i + 1]) is Some(sc) && sc > 0.0 {
        cfg.scale = sc
      }
      i = i + 2
    } else if arg == "--native-font" {
      cfg.native_font = true
      i = i + 1
    } else if arg == "--tree" {
      cfg.emit_tree = true
      i = i + 1
    } else if arg == "--snapshot" {
      cfg.emit_snapshot = true
      cfg.snapshot_interactive = true
      i = i + 1
    } else if arg == "--snapshot-all" {
      cfg.emit_snapshot = true
      cfg.snapshot_interactive = false
      i = i + 1
    } else if arg == "--snap" && i + 1 < args.length() {
      cfg.snap_path = Some(args[i + 1])
      i = i + 2
    } else if arg == "--strip" && i + 1 < args.length() {
      cfg.strip_path = Some(args[i + 1])
      i = i + 2
    } else if arg == "--strip-deltas" && i + 1 < args.length() {
      let parsed = parse_deltas_csv(args[i + 1])
      if parsed.length() > 0 {
        cfg.strip_deltas = parsed
      }
      i = i + 2
    } else if arg == "--script" && i + 1 < args.length() {
      cfg.script_path = Some(args[i + 1])
      i = i + 2
    } else if arg == "--out-dir" && i + 1 < args.length() {
      cfg.out_dir = args[i + 1]
      i = i + 2
    } else {
      i = i + 1
    }
  }
  cfg
}

///|
fn join_out_path(out_dir : String, name : String) -> String {
  if out_dir.length() == 0 {
    name
  } else if out_dir.has_suffix("/") || out_dir.has_suffix("\\") {
    "\{out_dir}\{name}"
  } else {
    "\{out_dir}/\{name}"
  }
}

///|
fn run_headless_batch(
  cfg : HeadlessCliConfig,
  script_override~ : String? = None,
) -> (Bool, Array[String]) {
  let logs : Array[String] = []
  if cfg.native_font {
    @platform_window.install_native_text_renderer()
  }
  let app = @kaguya.HeadlessApp::new(
    width=cfg.width,
    height=cfg.height,
    scale_factor=cfg.scale,
  )
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    match cfg.demo {
      "todo" => @demo_apps.todo_app()
      "showcase" => @demo_apps.showcase_app()
      _ => @demo_apps.counter_app()
    }
  })
  let dispatcher = @engine_core.AutomationDispatcher::new(app)
  let session = @engine_core.AutomationSession::new(
    instance_key="headless:\{cfg.demo}",
  )
  let mut ok = true

  let script_text : String? = match script_override {
    Some(s) => Some(s)
    None =>
      match cfg.script_path {
        Some(path) =>
          match @platform_window.read_utf8_file(path) {
            Some(s) => Some(s)
            None => {
              logs.push("ERROR: unable to read script file: \{path}")
              ok = false
              None
            }
          }
        None => None
      }
  }
  if script_text is Some(raw_script) {
    let report = dispatcher.run_script_json(raw_script, session=Some(session))
    for t in report.trees {
      logs.push(t)
    }
    for s in report.snapshots {
      logs.push(s)
    }
    report.png_outputs.each(fn(name, png) {
      let target = join_out_path(cfg.out_dir, name)
      let wrote = @platform_window.write_png_file(target, png)
      if !wrote {
        logs.push("ERROR: failed to write PNG output: \{target}")
        ok = false
      }
    })
    if !report.ok {
      ok = false
      for f in report.failures {
        logs.push("FAIL: \{f}")
      }
    } else {
      logs.push(
        "SCRIPT OK steps=\{report.steps_executed} assertions=\{report.assertions_passed}",
      )
    }
  }

  if cfg.emit_tree {
    logs.push(dispatcher.tree().to_accesskit_json())
  }
  if cfg.emit_snapshot {
    logs.push(
      session.snapshot(
        dispatcher.tree(),
        interactive_only=cfg.snapshot_interactive,
      ),
    )
  }
  if cfg.snap_path is Some(path) {
    let png = dispatcher.capture_png_bytes()
    if !@platform_window.write_png_file(path, png) {
      logs.push("ERROR: failed to write snap PNG: \{path}")
      ok = false
    }
  }
  if cfg.strip_path is Some(path) {
    let png = dispatcher.render_keyframe_strip_png(cfg.strip_deltas)
    if !@platform_window.write_png_file(path, png) {
      logs.push("ERROR: failed to write strip PNG: \{path}")
      ok = false
    }
  }

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  if cfg.native_font {
    @platform_window.clear_native_text_renderer()
  }
  (ok, logs)
}

///|
fn main {
  let cfg = parse_headless_args(@env.args())
  let (ok, logs) = run_headless_batch(cfg)
  for line in logs {
    println(line)
  }
  if !ok {
    abort("kaguya_headless failed")
  }
}
