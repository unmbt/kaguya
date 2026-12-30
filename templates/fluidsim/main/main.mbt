///|
priv struct FluidCli {
  mut capture_png : String?
  mut scene : @fluidsim.SceneId
  mut panel : String
  mut debug_view : @fluidsim.DebugView
  mut headless : Bool
  mut renderer : @platform_window.RenderBackendPreference
  mut window_frame : @platform_window.WindowFrameStyle
  mut focused : Bool
}

///|
fn parse_cli(args : Array[String]) -> FluidCli {
  let cfg : FluidCli = {
    capture_png: None,
    scene: @fluidsim.SceneId::Water,
    panel: "none",
    debug_view: @fluidsim.DebugView::Final,
    headless: false,
    renderer: @platform_window.RenderBackendPreference::Auto,
    window_frame: @platform_window.WindowFrameStyle::System,
    focused: true,
  }
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--capture-png" && i + 1 < args.length() {
      cfg.capture_png = Some(args[i + 1])
      i = i + 2
    } else if a == "--scene" && i + 1 < args.length() {
      cfg.scene = @fluidsim.SceneId::from_string(args[i + 1])
      i = i + 2
    } else if a == "--panel" && i + 1 < args.length() {
      cfg.panel = args[i + 1]
      i = i + 2
    } else if a == "--debug-view" && i + 1 < args.length() {
      cfg.debug_view = @fluidsim.DebugView::from_string(args[i + 1])
      i = i + 2
    } else if a == "--headless" {
      cfg.headless = true
      i = i + 1
    } else if a == "--cpu" {
      cfg.renderer = @platform_window.RenderBackendPreference::CpuSoftware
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
fn initial_ui_mode(panel : String) -> (Bool, @fluidsim.PopoverKind) {
  match panel {
    "settings" => (true, @fluidsim.PopoverKind::None)
    "debugger" => (false, @fluidsim.PopoverKind::Debugger)
    "shortcuts" => (false, @fluidsim.PopoverKind::Shortcuts)
    "timings" => (false, @fluidsim.PopoverKind::Timings)
    _ => (false, @fluidsim.PopoverKind::None)
  }
}

///|
fn main {
  @gui_app.enable_windows_gui_subsystem()
  let cli = parse_cli(@env.args())
  let dark_bg = @ui_protocol.Color::hex(0x0B0D10U)
  let _ = @ui_dsl.ThemeTokens::dark()
  let (panel_open, popover) = initial_ui_mode(cli.panel)

  if cli.capture_png is Some(out_path) {
    @platform_window.install_native_text_renderer()
    let _ = @ui_reactive.take_diagnostics()
    let engine = @engine_core.HeadlessApp::new(width=1280, height=800)
    let state = @fluidsim.FluidSimState::new(
      initial_scene=cli.scene,
      initial_quality=@fluidsim.QualityLevel::Ultra,
      initial_panel_open=panel_open,
      initial_popover=popover,
      initial_debug_view=cli.debug_view,
      render_w=640,
      render_h=400,
      bake_w=320,
      bake_h=240,
    )
    let (_, scope) = @kaguya.mount_headless_direct(
      engine,
      fn() { @fluidsim.build_fluidsim_app(state~, frameless=true) },
      diagnostics=true,
    )
    // Settle a few simulation ticks so wave crests and swirling foam look vibrant
    for _ in 0..<8 {
      let _ = state.tick((0.022 : Float))
      engine.advance(ms=16.667)
    }
    let diags = @ui_reactive.take_diagnostics()
    let png = @platform_window.render_frameless_png_bytes(
      engine,
      bg=dark_bg,
      frame=cli.window_frame,
      focused=cli.focused,
    )
    let wrote = @platform_window.write_png_file(out_path, png)
    println(
      "[kaguya fluidsim] captured \{out_path} (\{png.length()} bytes, scene=\{cli.scene.key()}, debug=\{cli.debug_view.key()}, ok=\{wrote}, diagnostics=\{diags.length()})",
    )
    scope.dispose()
    @ui_protocol.clear_direct_sink()
    @platform_window.clear_native_text_renderer()
    return
  }

  let state = @fluidsim.FluidSimState::new(
    initial_scene=cli.scene,
    initial_quality=@fluidsim.QualityLevel::High,
    initial_panel_open=panel_open,
    initial_popover=popover,
    initial_debug_view=cli.debug_view,
    bake_w=256,
    bake_h=192,
  )
  let last_tick_ms : Ref[Double] = Ref(@platform_window.monotonic_ms())

  @platform_window.run_window(
    app=fn() { @fluidsim.build_fluidsim_app(state~, frameless=true) },
    title="Kaguya FluidSim",
    width=1280,
    height=800,
    headless=cli.headless,
    renderer=cli.renderer,
    title_bar_style=@platform_window.TitleBarStyle::Hidden,
    window_frame=cli.window_frame,
    bg=dark_bg,
    on_ready=fn(win, _app) {
      win.set_dark_titlebar(true)
      last_tick_ms.val = @platform_window.monotonic_ms()
      let info = win.renderer_info()
      println(
        "[kaguya fluidsim] renderer=\{info.backend_name} adapter=\{info.gpu_adapter} scene=\{cli.scene.key()}",
      )
    },
    on_key=fn(code, mods, is_down) { state.handle_key(code, mods, is_down) },
    on_external_tasks=fn(_win, _app) {
      let now = @platform_window.monotonic_ms()
      let raw_dt = (now - last_tick_ms.val) * 0.001
      if state.paused.peek() && !state.dirty_render {
        last_tick_ms.val = now
        return false
      }
      if raw_dt < 0.014 && !state.dirty_render {
        return true
      }
      let dt = if raw_dt > 0.05 { 0.05 } else { raw_dt }
      last_tick_ms.val = now
      let _ = state.tick(Float::from_double(dt))
      true
    },
  )
}
