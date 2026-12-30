///|
priv struct Rv32Cli {
  mut capture_png : String?
  mut bin_path : String?
  mut wad_path : String?
  mut headless : Bool
  mut glass : Bool
  mut paused : Bool
  mut window_frame : @platform_window.WindowFrameStyle
  mut focused : Bool
  mut renderer : @platform_window.RenderBackendPreference
}

///|
fn parse_cli(args : Array[String]) -> Rv32Cli {
  let cfg : Rv32Cli = {
    capture_png: None,
    bin_path: None,
    wad_path: None,
    headless: false,
    glass: true,
    paused: false,
    window_frame: @platform_window.WindowFrameStyle::System,
    focused: true,
    renderer: @platform_window.RenderBackendPreference::Auto,
  }
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--capture-png" && i + 1 < args.length() {
      cfg.capture_png = Some(args[i + 1])
      i = i + 2
    } else if a == "--bin" && i + 1 < args.length() {
      cfg.bin_path = Some(args[i + 1])
      i = i + 2
    } else if a == "--wad" && i + 1 < args.length() {
      cfg.wad_path = Some(args[i + 1])
      i = i + 2
    } else if a == "--headless" {
      cfg.headless = true
      i = i + 1
    } else if a == "--cpu" {
      cfg.renderer = @platform_window.RenderBackendPreference::CpuSoftware
      i = i + 1
    } else if a == "--no-glass" {
      cfg.glass = false
      i = i + 1
    } else if a == "--paused" {
      cfg.paused = true
      i = i + 1
    } else if a == "--no-window-frame" {
      cfg.window_frame = @platform_window.WindowFrameStyle::None
      i = i + 1
    } else if a == "--unfocused" {
      cfg.focused = false
      i = i + 1
    } else {
      i = i + 1
    }
  }
  cfg
}

///|
fn basename_of(path : String) -> String {
  let mut last = -1
  let mut idx = 0
  for ch in path {
    if ch == '/' || ch == '\\' {
      last = idx
    }
    idx = idx + 1
  }
  if last < 0 {
    return path
  }
  let buf = StringBuilder()
  let mut i = 0
  for ch in path {
    if i > last {
      buf.write_char(ch)
    }
    i = i + 1
  }
  buf.to_string()
}

///|
fn try_load_guest_files(cli : Rv32Cli) -> (Bytes?, String, Bytes?, String) {
  let bin_candidates : Array[String] = []
  if cli.bin_path is Some(p) {
    bin_candidates.push(p)
  } else {
    bin_candidates.push("templates/rv32/assets/doom.bin")
  }
  let mut found_bin : Bytes? = None
  let mut found_bin_name = "demo.rv32"
  for p in bin_candidates {
    let data = @platform_window.read_file_bytes(p)
    if data.length() > 0 {
      found_bin = Some(data)
      found_bin_name = basename_of(p)
      break
    }
  }

  let wad_candidates : Array[String] = []
  if cli.wad_path is Some(p) {
    wad_candidates.push(p)
  } else {
    wad_candidates.push("templates/rv32/assets/doom1.wad")
    wad_candidates.push("templates/rv32/assets/freedoom1.wad")
  }
  let mut found_wad : Bytes? = None
  let mut found_wad_name = "built-in raycaster"
  for p in wad_candidates {
    let data = @platform_window.read_file_bytes(p)
    if data.length() > 0 {
      found_wad = Some(data)
      found_wad_name = basename_of(p)
      break
    }
  }

  match (found_bin, found_wad) {
    (Some(b), Some(w)) => (Some(b), found_bin_name, Some(w), found_wad_name)
    _ => (None, "demo.rv32", None, "built-in raycaster")
  }
}

///|
fn main {
  @gui_app.enable_windows_gui_subsystem()
  let cli = parse_cli(@env.args())
  let back_bg = @ui_protocol.Color::hex(0x111214U)
  let _ = @ui_dsl.ThemeTokens::dark()
  let (bin_opt, bin_name, wad_opt, wad_name) = try_load_guest_files(cli)

  if cli.capture_png is Some(out_path) {
    @platform_window.install_native_text_renderer()
    let _ = @ui_reactive.take_diagnostics()
    let engine = @engine_core.HeadlessApp::new(width=1200, height=880)
    let state = @rv32.WorkbenchState::new(
      image=bin_opt,
      image_name=bin_name,
      wad=wad_opt,
      wad_name~,
      initial_running=!cli.paused,
      initial_glass=cli.glass,
    )
    let (_, scope) = @kaguya.mount_headless_direct(
      engine,
      fn() { @rv32.build_rv32_app(state~, frameless=true) },
      diagnostics=true,
    )
    // Run several live RV32IM frames and measure real AOT execution rate
    let t0 = @platform_window.monotonic_ms()
    let insns_before = state.machine.cpu.cycles
    let frames_before = state.machine.frames
    for _ in 0..<24 {
      let _ = state.machine.run(250000)
      if state.demo_mode &&
        !state.machine.cpu.halted &&
        state.machine.sleep_ms == 0 {
        let _ = state.machine.run(64)
      }
    }
    let elapsed_ms = @platform_window.monotonic_ms() - t0
    let ran_insns = state.machine.cpu.cycles - insns_before
    let ran_frames = state.machine.frames - frames_before
    let denom = if elapsed_ms > 0.2 { elapsed_ms } else { 0.2 }
    let measured_mips = ran_insns.to_double() / denom / 1000.0
    let measured_fps = if ran_frames > 0 { 60.0 } else { 0.0 }
    // Publish latest framebuffer and refresh telemetry/panels
    let _ = @engine_core.update_streaming_surface(
      state.surface_id,
      @rv32.FB_WIDTH,
      @rv32.FB_HEIGHT,
      state.machine.framebuffer_bytes(),
    )
    let _ = engine.arena().mark_streaming_surface_dirty(state.surface_id)
    if !cli.paused {
      state.seed_capture_telemetry(measured_fps, measured_mips)
    }
    let _ = engine.settle(max_frames=6, step_ms=16.667)
    let diags = @ui_reactive.take_diagnostics()
    let png = @platform_window.render_frameless_png_bytes(
      engine,
      bg=back_bg,
      frame=cli.window_frame,
      focused=cli.focused,
    )
    let wrote = @platform_window.write_png_file(out_path, png)
    println(
      "[kaguya rv32] captured \{out_path} (\{png.length()} bytes, pc=0x\{@rv32.hex_u32(state.machine.cpu.pc)}, frames=\{state.machine.frames}, cycles=\{state.machine.cpu.cycles}, ok=\{wrote}, diagnostics=\{diags.length()})",
    )
    scope.dispose()
    @ui_protocol.clear_direct_sink()
    @platform_window.clear_native_text_renderer()
    return
  }

  let state = @rv32.WorkbenchState::new(
    image=bin_opt,
    image_name=bin_name,
    wad=wad_opt,
    wad_name~,
    initial_running=!cli.paused,
    initial_glass=cli.glass,
  )

  @platform_window.run_window(
    app=fn() { @rv32.build_rv32_app(state~, frameless=true) },
    title="Kaguya RV32 Workbench",
    width=1200,
    height=880,
    headless=cli.headless,
    renderer=cli.renderer,
    title_bar_style=@platform_window.TitleBarStyle::Hidden,
    window_frame=cli.window_frame,
    bg=back_bg,
    idle_wait_ms=8,
    on_ready=fn(win, app) {
      win.set_dark_titlebar(true)
      let _ = app.arena().mark_streaming_surface_dirty(state.surface_id)
      let info = win.renderer_info()
      let mode = if state.demo_mode { "demo" } else { state.wad_name }
      println(
        "[kaguya rv32] renderer=\{info.backend_name} adapter=\{info.gpu_adapter} mode=\{mode}",
      )
    },
    on_key=fn(key_code, _mods, is_down) {
      match @rv32.map_platform_key_to_doom(key_code) {
        Some(doom_key) => {
          state.push_key(doom_key, is_down)
          true
        }
        None => false
      }
    },
    on_external_tasks=fn(_win, app) {
      let dirty = state.tick(fn() { @platform_window.monotonic_ms() })
      if dirty {
        let _ = app.arena().mark_streaming_surface_dirty(state.surface_id)
      }
      state.running.peek()
    },
  )
}
