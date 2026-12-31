///|
priv struct PlayerCli {
  mut capture_png : String?
  mut assets_dir : String?
  mut headless : Bool
  mut track_idx : Int32
  mut renderer : @platform_window.RenderBackendPreference
  mut window_frame : @platform_window.WindowFrameStyle
  mut focused : Bool
}

///|
fn parse_nonneg_int(s : String) -> Int32? {
  if s.length() == 0 {
    return None
  }
  let mut acc : Int32 = 0
  for ch in s {
    if ch < '0' || ch > '9' {
      return None
    }
    acc = acc * 10 + (ch.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
fn parse_cli(args : Array[String]) -> PlayerCli {
  let cfg : PlayerCli = {
    capture_png: None,
    assets_dir: None,
    headless: false,
    track_idx: 5,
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
    } else if a == "--assets" && i + 1 < args.length() {
      cfg.assets_dir = Some(args[i + 1])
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
    } else if a == "--track" && i + 1 < args.length() {
      if parse_nonneg_int(args[i + 1]) is Some(idx) {
        cfg.track_idx = idx
      }
      i = i + 2
    } else {
      i = i + 1
    }
  }
  cfg
}

///|
fn load_cover_art(custom_dir : String?) -> Map[String, (Bytes, Int32, Int32)] {
  let covers : Map[String, (Bytes, Int32, Int32)] = Map([])
  let dirs : Array[String] = []
  if custom_dir is Some(d) {
    dirs.push(d)
  }
  if @env.get_env_vars().get("KAGUYA_PLAYER_ASSETS") is Some(env_d) &&
    env_d.length() > 0 {
    dirs.push(env_d)
  }
  dirs.push("templates/player/assets/covers")
  dirs.push("../skathi/skathi-player/assets/covers")
  dirs.push("../skathi-player/assets/covers")
  dirs.push("E:/project/bun/skathi/skathi-player/assets/covers")
  dirs.push("D:/project/bun/skathi-player/assets/covers")
  let ids = [
    "neon-petals", "sugar-halo", "oh-yes", "skathi", "emberline", "demons",
  ]
  for id in ids {
    for dir in dirs {
      let path = "\{dir}/\{id}.jpg"
      let decoded : @ui_image.DecodedImage? = @native.decode_file_rgba(
        path,
        max_width=256,
        max_height=256,
      )
      if decoded is Some(img) {
        covers[id] = (img.rgba, img.width, img.height)
        break
      }
    }
  }
  covers
}

///|
fn main {
  @gui_app.enable_windows_gui_subsystem()
  let cli = parse_cli(@env.args())
  let dark_bg = @ui_protocol.Color::hex(0x17161EU)
  let _ = @ui_dsl.ThemeTokens::dark()
  let covers = load_cover_art(cli.assets_dir)

  if cli.capture_png is Some(out_path) {
    @platform_window.install_native_text_renderer()
    let _ = @ui_reactive.take_diagnostics()
    let engine = @engine_core.HeadlessApp::new(width=1240, height=800)
    let state = @player.PlayerState::new(
      initial_track=cli.track_idx,
      initial_playing=true,
      covers~,
    )
    let (_, scope) = @kaguya.mount_headless_direct(
      engine,
      fn() { @player.build_player_app(state~, frameless=true) },
      diagnostics=true,
    )
    // Advance 0.6s across 36 frames so aurora curtains and spectrum history peak caps settle vibrantly
    let dt_s : Float = (0.6 : Float) / (36.0 : Float)
    for _ in 0..<36 {
      state.tick(dt_s)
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
      "[kaguya player] captured \{out_path} (\{png.length()} bytes, covers=\{covers.length()}, ok=\{wrote}, diagnostics=\{diags.length()})",
    )
    scope.dispose()
    @ui_protocol.clear_direct_sink()
    @platform_window.clear_native_text_renderer()
    return
  }

  let state = @player.PlayerState::new(
    initial_track=cli.track_idx,
    initial_playing=true,
    covers~,
  )
  let last_tick_ms : Ref[Double] = Ref(@platform_window.monotonic_ms())

  @platform_window.run_window(
    app=fn() { @player.build_player_app(state~, frameless=true) },
    title="Kaguya Player",
    width=1240,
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
        "[kaguya player] renderer=\{info.backend_name} adapter=\{info.gpu_adapter} covers=\{covers.length()}",
      )
    },
    on_external_tasks=fn(_win, _app) {
      let now = @platform_window.monotonic_ms()
      if !state.playing.peek() {
        last_tick_ms.val = now
        return false
      }
      let raw_dt = (now - last_tick_ms.val) * 0.001
      if raw_dt < 0.015 {
        return true
      }
      let dt = if raw_dt > 0.1 { 0.1 } else { raw_dt }
      last_tick_ms.val = now
      state.tick(Float::from_double(dt))
      true
    },
  )
}
