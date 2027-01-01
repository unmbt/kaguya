///|
priv struct BenchCli {
  mut scene : String
  mut renderer : String
  mut vsync_mode : String
  mut duration_s : Double
  mut warmup_s : Double
  mut width : Int32
  mut height : Int32
  mut card_count : Int32
  mut flip_ms : Double
  mut headless : Bool
  mut json_out : String?
  mut snapshot_dir : String?
}

///|
fn parse_int_or(s : String, fallback : Int32) -> Int32 {
  if s.length() == 0 {
    return fallback
  }
  let mut neg = false
  let mut start = 0
  if s[0] == '-' {
    neg = true
    start = 1
  }
  if start >= s.length() {
    return fallback
  }
  let mut acc = 0
  for i in start..<s.length() {
    let ch = s[i]
    if ch < '0' || ch > '9' {
      return fallback
    }
    acc = acc * 10 + (ch.to_int() - '0'.to_int())
  }
  if neg {
    -acc
  } else {
    acc
  }
}

///|
fn parse_double_or(s : String, fallback : Double) -> Double {
  if s.length() == 0 {
    return fallback
  }
  let mut neg = false
  let mut start = 0
  if s[0] == '-' {
    neg = true
    start = 1
  }
  if start >= s.length() {
    return fallback
  }
  let mut int_part = 0.0
  let mut frac_part = 0.0
  let mut frac_scale = 0.1
  let mut seen_dot = false
  for i in start..<s.length() {
    let ch = s[i]
    if ch == '.' && !seen_dot {
      seen_dot = true
    } else if ch >= '0' && ch <= '9' {
      let d = (ch.to_int() - '0'.to_int()).to_double()
      if !seen_dot {
        int_part = int_part * 10.0 + d
      } else {
        frac_part = frac_part + d * frac_scale
        frac_scale = frac_scale * 0.1
      }
    } else {
      return fallback
    }
  }
  let val = int_part + frac_part
  if neg {
    -val
  } else {
    val
  }
}

///|
fn parse_cli(args : Array[String]) -> BenchCli {
  let cfg : BenchCli = {
    scene: "all",
    renderer: "both",
    vsync_mode: "off",
    duration_s: 8.0,
    warmup_s: 1.5,
    width: 1280,
    height: 720,
    card_count: 36,
    flip_ms: 650.0,
    headless: false,
    json_out: None,
    snapshot_dir: None,
  }
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--scene" && i + 1 < args.length() {
      cfg.scene = args[i + 1]
      i = i + 2
    } else if a == "--renderer" && i + 1 < args.length() {
      cfg.renderer = args[i + 1]
      i = i + 2
    } else if a == "--vsync" && i + 1 < args.length() {
      cfg.vsync_mode = args[i + 1]
      i = i + 2
    } else if a == "--duration" && i + 1 < args.length() {
      cfg.duration_s = parse_double_or(args[i + 1], cfg.duration_s)
      i = i + 2
    } else if a == "--warmup" && i + 1 < args.length() {
      cfg.warmup_s = parse_double_or(args[i + 1], cfg.warmup_s)
      i = i + 2
    } else if a == "--width" && i + 1 < args.length() {
      cfg.width = parse_int_or(args[i + 1], cfg.width)
      i = i + 2
    } else if a == "--height" && i + 1 < args.length() {
      cfg.height = parse_int_or(args[i + 1], cfg.height)
      i = i + 2
    } else if a == "--cards" && i + 1 < args.length() {
      cfg.card_count = parse_int_or(args[i + 1], cfg.card_count)
      i = i + 2
    } else if a == "--flip-ms" && i + 1 < args.length() {
      cfg.flip_ms = parse_double_or(args[i + 1], cfg.flip_ms)
      i = i + 2
    } else if a == "--headless" {
      cfg.headless = true
      i = i + 1
    } else if a == "--json" && i + 1 < args.length() {
      cfg.json_out = Some(args[i + 1])
      i = i + 2
    } else if a == "--snapshot-dir" && i + 1 < args.length() {
      cfg.snapshot_dir = Some(args[i + 1])
      i = i + 2
    } else if a == "--help" || a == "-h" {
      println(
        "Usage: kaguya bench [options]\n" +
        "  --scene <all|simple|complex|micro>     Scene(s) to benchmark (default: all)\n" +
        "  --renderer <both|gpu|cpu|d3d11|opengl> Renderer backend(s) (default: both)\n" +
        "  --vsync <off|on|both>                  VSync mode (default: off)\n" +
        "  --duration <sec>                       Measured duration per run (default: 8.0)\n" +
        "  --warmup <sec>                         Warmup duration before sampling (default: 1.5)\n" +
        "  --width <px>                           Logical viewport width (default: 1280)\n" +
        "  --height <px>                          Logical viewport height (default: 720)\n" +
        "  --cards <n>                            Card count in complex grid (default: 36)\n" +
        "  --flip-ms <ms>                         Animation phase toggle interval (default: 650)\n" +
        "  --headless                             Use headless window (CPU rasterizer only)\n" +
        "  --json <path>                          Write structured JSON results to file",
      )
      i = i + 1
    } else {
      i = i + 1
    }
  }
  cfg
}

///|
fn parse_renderer_pref(
  name : String,
) -> @platform_window.RenderBackendPreference {
  match name {
    "cpu" => @platform_window.RenderBackendPreference::CpuSoftware
    "d3d11" => @platform_window.RenderBackendPreference::GpuD3D11
    "opengl" => @platform_window.RenderBackendPreference::GpuOpenGL
    "metal" => @platform_window.RenderBackendPreference::GpuMetal
    "gpu" => @platform_window.RenderBackendPreference::GpuOnlyOrFallback
    _ => @platform_window.RenderBackendPreference::Auto
  }
}

///|
fn run_single_benchmark(
  scene_name : String,
  renderer_label : String,
  vsync : Bool,
  cfg : BenchCli,
) -> BenchResult {
  @platform_window.install_native_text_renderer()
  @platform_window.install_native_clipboard()
  @engine_core.clear_glyph_cache()
  @engine_core.clear_custom_animators()
  @ui_svg.clear_static_svg_cache()
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clear_batch_sink()

  let engine = @engine_core.HeadlessApp::new(width=cfg.width, height=cfg.height)
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })

  let phase = @ui_reactive.use_signal(true)
  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())

  let (_, scope) = @ui_reactive.with_scope(fn() {
    if scene_name == "simple" {
      build_simple_scene(phase, theme)
    } else {
      build_complex_scene(phase, theme, card_count=cfg.card_count)
    }
  })

  let pref = parse_renderer_pref(renderer_label)
  let vsync_tag = if vsync { "VSync ON" } else { "VSync OFF" }
  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Kaguya Bench [\{scene_name} | \{renderer_label} | \{vsync_tag}]",
      width=cfg.width,
      height=cfg.height,
      headless=cfg.headless,
      renderer=pref,
    ),
  )
  win.set_vsync(vsync)

  let scale = win.scale_factor()
  engine.set_scale_factor(scale)
  engine.advance(ms=0.0)
  let bg = theme.peek().bg_canvas
  let _ = win.render_and_present(engine, bg~)

  let info0 = win.renderer_info()
  println(
    "[bench] Running scene=\{scene_name} renderer=\{info0.backend_name} (\{info0.gpu_adapter}) vsync=\{vsync} warmup=\{fmt_fixed(cfg.warmup_s, 1)}s duration=\{fmt_fixed(cfg.duration_s, 1)}s ...",
  )

  let warmup_ms = cfg.warmup_s * 1000.0
  let duration_ms = cfg.duration_s * 1000.0
  let samples : Array[FrameSample] = Array(capacity=2048)

  let start_ms = @platform_window.monotonic_ms()
  let mut measure_start_ms = start_ms
  let mut measuring = warmup_ms <= 0.0
  let mut tcs_measure_start = engine.text_cache_stats()
  let mut prev_ms = start_ms
  let mut last_flip_ms = start_ms
  let mut flip_count = 0
  let mut keep_running = true

  while keep_running && win.is_open() {
    // Drain pending OS messages non-blockingly so the window remains responsive.
    while true {
      match win.poll_event() {
        None => break
        Some(@platform_window.WindowEvent::Close) => {
          win.close()
          keep_running = false
        }
        Some(@platform_window.WindowEvent::Resize(width~, height~)) =>
          engine.resize(width, height)
        Some(_) => ()
      }
    }
    if !keep_running || !win.is_open() {
      break
    }

    let frame_start = @platform_window.monotonic_ms()
    let raw_dt = frame_start - prev_ms
    let anim_dt = if raw_dt < 0.25 {
      0.25
    } else if raw_dt > 50.0 {
      50.0
    } else {
      raw_dt
    }

    // Periodically toggle animation phase (every ~650ms) so engine_core spring/tween tracks
    // continuously retarget on the render thread without per-frame Signal mutations.
    let react_t0 = @platform_window.monotonic_ms()
    if frame_start - last_flip_ms >= cfg.flip_ms {
      last_flip_ms = frame_start
      flip_count = flip_count + 1
      phase.set(!phase.peek())
      if scene_name == "complex" && flip_count % 4 == 0 {
        let next_theme = if theme.peek().mode == @ui_dsl.ThemeMode::Dark {
          @ui_dsl.ThemeTokens::light()
        } else {
          @ui_dsl.ThemeTokens::dark()
        }
        theme.set(next_theme)
      }
    }
    let react_t1 = @platform_window.monotonic_ms()

    let adv_t0 = react_t1
    let _ = @ui_reactive.drain_ui_tasks()
    engine.advance(ms=anim_dt)
    let adv_t1 = @platform_window.monotonic_ms()
    let fstats = engine.stats()

    let ren_t0 = adv_t1
    let cur_bg = theme.peek().bg_canvas
    let _ = win.render_and_present(engine, bg=cur_bg)
    let frame_end = @platform_window.monotonic_ms()

    let frame_ms = frame_end - prev_ms
    let reactive_ms = react_t1 - react_t0
    let advance_ms = adv_t1 - adv_t0
    let render_ms = frame_end - ren_t0
    prev_ms = frame_end

    if !measuring {
      if frame_end - start_ms >= warmup_ms {
        measuring = true
        measure_start_ms = frame_end
        tcs_measure_start = engine.text_cache_stats()
      }
    } else {
      samples.push({
        frame_ms,
        reactive_ms,
        advance_ms,
        render_ms,
        nodes_laid_out: fstats.nodes_laid_out,
        skipped_subtrees: fstats.skipped_subtrees,
      })
      if frame_end - measure_start_ms >= duration_ms {
        break
      }
    }
  }

  let tcs_measure_end = engine.text_cache_stats()
  let actual_elapsed_s = (@platform_window.monotonic_ms() - measure_start_ms) /
    1000.0
  let info = win.renderer_info()
  if cfg.snapshot_dir is Some(dir) && dir.length() > 0 {
    // Capture a deterministic snapshot at a fixed phase/theme so GPU and CPU PNGs can be compared directly.
    phase.set(true)
    theme.set(@ui_dsl.ThemeTokens::dark())
    let _ = @ui_reactive.drain_ui_tasks()
    engine.advance(ms=16.0)
    let _ = win.render_and_present(engine, bg=theme.peek().bg_canvas)
    if win.capture_png_bytes() is Some(png) {
      let path = "\{dir}/\{scene_name}_\{info.backend_name}.png"
      if @platform_window.write_png_file(path, png) {
        println("[bench] Saved PNG snapshot to \{path}")
      } else {
        println("[bench] WARNING: failed to save PNG snapshot to \{path}")
      }
    }
  }
  let live_nodes = engine.live_node_count()
  let active_anims = engine.active_animation_count()
  let rss = @platform_window.process_resident_memory_bytes()

  win.close()
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @engine_core.clear_custom_animators()
  @platform_window.clear_native_clipboard()
  @platform_window.clear_native_text_renderer()

  let result = compute_bench_result(
    scene=scene_name,
    requested_renderer=renderer_label,
    active_backend=info.backend_name,
    gpu_adapter=info.gpu_adapter,
    is_gpu=info.is_gpu_accelerated,
    vsync~,
    logical_width=cfg.width,
    logical_height=cfg.height,
    scale_factor=scale,
    duration_s=actual_elapsed_s,
    live_nodes~,
    active_animations=active_anims,
    last_quad_count=info.last_quad_count,
    atlas_glyph_count=info.atlas_glyph_count,
    rss_bytes=rss,
    shaping_misses_delta=tcs_measure_end.shaping_misses -
      tcs_measure_start.shaping_misses,
    linebreak_misses_delta=tcs_measure_end.linebreak_misses -
      tcs_measure_start.linebreak_misses,
    samples~,
  )
  println(format_single_report(result))
  result
}

///|
fn main {
  let cfg = parse_cli(@env.args())
  if cfg.scene == "micro" {
    run_micro_benchmarks()
    return
  }
  let scenes : Array[String] = match cfg.scene {
    "simple" => ["simple"]
    "complex" => ["complex"]
    _ => ["simple", "complex"]
  }
  let renderers : Array[String] = match cfg.renderer {
    "both" => ["gpu", "cpu"]
    r => [r]
  }
  let vsync_modes : Array[Bool] = match cfg.vsync_mode {
    "on" => [true]
    "both" => [false, true]
    _ => [false]
  }

  println(
    "================================================================================",
  )
  println("  Kaguya Native GUI Frame-Rate Benchmark")
  println(
    "  Platform: \{@platform_window.platform_backend_name()} | Viewport: \{cfg.width}x\{cfg.height} | Warmup: \{fmt_fixed(cfg.warmup_s, 1)}s | Duration: \{fmt_fixed(cfg.duration_s, 1)}s",
  )
  println(
    "================================================================================",
  )

  let results : Array[BenchResult] = []
  for scene in scenes {
    for renderer in renderers {
      for vsync in vsync_modes {
        // VSync only affects GPU swapchains; skip duplicate VSync ON run on CPU software backend
        if renderer == "cpu" && vsync && cfg.vsync_mode == "both" {
          continue
        }
        results.push(run_single_benchmark(scene, renderer, vsync, cfg))
      }
    }
  }

  println(format_summary_table(results))

  if cfg.json_out is Some(path) {
    let json = results_to_json(results)
    let ok = @platform_window.write_png_file(path, @utf8.encode(json))
    if ok {
      println("[bench] Wrote JSON report to \{path}")
    } else {
      println("[bench] WARNING: failed to write JSON report to \{path}")
    }
  }
}
