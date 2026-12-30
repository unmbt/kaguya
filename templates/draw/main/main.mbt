///|
priv struct DrawCli {
  mut capture_png : String?
  mut headless : Bool
  mut blank : Bool
  mut popover : @draw.PopoverKind
  mut navigator : Bool
  mut renderer : @platform_window.RenderBackendPreference
  mut window_frame : @platform_window.WindowFrameStyle
  mut focused : Bool
}

///|
fn parse_popover_arg(name : String) -> (@draw.PopoverKind, Bool) {
  match name {
    "layers" => (@draw.PopoverKind::Layers, false)
    "brush" => (@draw.PopoverKind::Brush, false)
    "color" | "palette" => (@draw.PopoverKind::Color, false)
    "symmetry" => (@draw.PopoverKind::Symmetry, false)
    "shape" | "shapes" => (@draw.PopoverKind::Shape, false)
    "more" | "menu" => (@draw.PopoverKind::More, false)
    "recording" => (@draw.PopoverKind::Recording, false)
    "export" => (@draw.PopoverKind::Export, false)
    "shortcuts" => (@draw.PopoverKind::Shortcuts, false)
    "navigator" => (@draw.PopoverKind::None, true)
    _ => (@draw.PopoverKind::None, false)
  }
}

///|
fn parse_cli(args : Array[String]) -> DrawCli {
  let cfg : DrawCli = {
    capture_png: None,
    headless: false,
    blank: false,
    popover: @draw.PopoverKind::None,
    navigator: false,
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
    } else if a == "--popover" && i + 1 < args.length() {
      let (pop, nav) = parse_popover_arg(args[i + 1])
      cfg.popover = pop
      cfg.navigator = nav
      i = i + 2
    } else if a == "--headless" {
      cfg.headless = true
      i = i + 1
    } else if a == "--cpu" {
      cfg.renderer = @platform_window.RenderBackendPreference::CpuSoftware
      i = i + 1
    } else if a == "--blank" {
      cfg.blank = true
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
fn main {
  @gui_app.enable_windows_gui_subsystem()
  let cli = parse_cli(@env.args())
  let dark_bg = @ui_protocol.Color::hex(0x1C1C1EU)
  let light_bg = @ui_protocol.Color::hex(0xF7F5F0U)
  let _ = @ui_dsl.ThemeTokens::dark()

  if cli.capture_png is Some(out_path) {
    @platform_window.install_native_text_renderer()
    let _ = @ui_reactive.take_diagnostics()
    let engine = @engine_core.HeadlessApp::new(
      width=@draw.VIEW_W,
      height=@draw.VIEW_H,
    )
    let state = @draw.DrawState::new(
      blank=cli.blank,
      initial_popover=cli.popover,
      initial_navigator=cli.navigator,
    )
    state.set_export_handler(fn(bytes, path) {
      @platform_window.write_png_file(path, bytes)
    })
    let (_, scope) = @kaguya.mount_headless_direct(
      engine,
      fn() { @draw.build_draw_app(state~, frameless=true) },
      diagnostics=true,
    )
    let _ = engine.settle(max_frames=16, step_ms=16.667)
    let diags = @ui_reactive.take_diagnostics()
    let bg = if state.dark.peek() { dark_bg } else { light_bg }
    let png = @platform_window.render_frameless_png_bytes(
      engine,
      bg~,
      frame=cli.window_frame,
      focused=cli.focused,
    )
    let wrote = @platform_window.write_png_file(out_path, png)
    println(
      "[kaguya draw] captured \{out_path} (\{png.length()} bytes, ok=\{wrote}, diagnostics=\{diags.length()})",
    )
    scope.dispose()
    @ui_protocol.clear_direct_sink()
    @platform_window.clear_native_text_renderer()
    return
  }

  let state = @draw.DrawState::new(
    blank=cli.blank,
    initial_popover=cli.popover,
    initial_navigator=cli.navigator,
  )
  state.set_export_handler(fn(bytes, path) {
    @platform_window.write_png_file(path, bytes)
  })
  let last_tick_ms : Ref[Double] = Ref(@platform_window.monotonic_ms())
  let last_synced_rev : Ref[Int32] = Ref(0)

  @platform_window.run_window(
    app=fn() { @draw.build_draw_app(state~, frameless=true) },
    title="Kaguya Draw",
    width=@draw.VIEW_W,
    height=@draw.VIEW_H,
    headless=cli.headless,
    renderer=cli.renderer,
    title_bar_style=@platform_window.TitleBarStyle::Hidden,
    window_frame=cli.window_frame,
    bg=dark_bg,
    bg_provider=Some(fn() { if state.dark.peek() { dark_bg } else { light_bg } }),
    on_ready=fn(win, _app) {
      win.set_dark_titlebar(true)
      last_tick_ms.val = @platform_window.monotonic_ms()
      let info = win.renderer_info()
      println(
        "[kaguya draw] renderer=\{info.backend_name} adapter=\{info.gpu_adapter} zoom=\{state.zoom_pct.peek()}%",
      )
    },
    on_key=fn(code, mods, is_down) { state.handle_key(code, mods, is_down) },
    on_external_tasks=fn(_win, app) {
      let mut dirty = false
      let cur_rev = state.render_rev.peek()
      if cur_rev != last_synced_rev.val {
        last_synced_rev.val = cur_rev
        let _ = app.arena().mark_streaming_surface_dirty(state.surface_id)
        dirty = true
      }
      let now = @platform_window.monotonic_ms()
      let dt = now - last_tick_ms.val
      last_tick_ms.val = now
      if state.tick(dt) {
        dirty = true
      }
      dirty
    },
  )
}
