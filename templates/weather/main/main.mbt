///|
priv struct WeatherCli {
  mut capture_png : String?
  mut assets_dir : String?
  mut condition : @weather.WeatherCondition?
  mut phase : @weather.DayPhase?
  mut view : @weather.WeatherView
  mut city : Int32
  mut headless : Bool
  mut renderer : @platform_window.RenderBackendPreference
  mut window_frame : @platform_window.WindowFrameStyle
  mut focused : Bool
}

///|
fn parse_city_arg(s : String) -> Int32 {
  match s {
    "0" | "amsterdam" | "ams" => 0
    "1" | "tokyo" => 1
    "2" | "reykjavik" => 2
    "3" | "zurich" => 3
    "4" | "sf" | "san-francisco" => 4
    _ => 0
  }
}

///|
fn parse_cli(args : Array[String]) -> WeatherCli {
  let cfg : WeatherCli = {
    capture_png: None,
    assets_dir: None,
    condition: None,
    phase: None,
    view: @weather.WeatherView::Now,
    city: 0,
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
    } else if a == "--assets" && i + 1 < args.length() {
      cfg.assets_dir = Some(args[i + 1])
      i = i + 2
    } else if a == "--condition" && i + 1 < args.length() {
      cfg.condition = @weather.condition_from_str(args[i + 1])
      i = i + 2
    } else if a == "--phase" && i + 1 < args.length() {
      cfg.phase = @weather.phase_from_str(args[i + 1])
      i = i + 2
    } else if a == "--view" && i + 1 < args.length() {
      if @weather.view_from_str(args[i + 1]) is Some(v) {
        cfg.view = v
      }
      i = i + 2
    } else if a == "--city" && i + 1 < args.length() {
      cfg.city = parse_city_arg(args[i + 1])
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
fn load_effect_texture(
  path : String,
  max_w : Int32,
  max_h : Int32,
  repeat~ : Bool = false,
) -> @ui_shader.EffectTexture? {
  let decoded : @ui_image.DecodedImage? = @native.decode_file_rgba(
    path,
    max_width=max_w,
    max_height=max_h,
  )
  match decoded {
    Some(img) =>
      Some({ width: img.width, height: img.height, rgba: img.rgba, repeat, })
    None => None
  }
}

///|
fn load_effect_texture_from_dirs(
  dirs : Array[String],
  file : String,
  max_w : Int32,
  max_h : Int32,
  repeat~ : Bool = false,
) -> @ui_shader.EffectTexture? {
  for dir in dirs {
    if load_effect_texture("\{dir}/\{file}", max_w, max_h, repeat~) is Some(tex) {
      return Some(tex)
    }
  }
  None
}

///|
fn load_skathi_textures(custom_dir : String?) -> @weather.WeatherTextures {
  let dirs : Array[String] = []
  if custom_dir is Some(d) {
    dirs.push(d)
  }
  if @env.get_env_vars().get("KAGUYA_WEATHER_ASSETS") is Some(env_d) &&
    env_d.length() > 0 {
    dirs.push(env_d)
  }
  dirs.push("templates/weather/assets/textures")
  dirs.push("../skathi/skathi-weather/assets/textures")
  dirs.push("../skathi-weather/assets/textures")
  dirs.push("E:/project/bun/skathi/skathi-weather/assets/textures")
  dirs.push("D:/project/bun/skathi-weather/assets/textures")
  {
    sky_day: load_effect_texture_from_dirs(
      dirs,
      "sky-day.jpg",
      1586,
      992,
      repeat=false,
    ),
    land_day: load_effect_texture_from_dirs(
      dirs,
      "land-day.webp",
      1586,
      992,
      repeat=false,
    ),
    sky_dusk: load_effect_texture_from_dirs(
      dirs,
      "sky-dusk.jpg",
      1586,
      992,
      repeat=false,
    ),
    land_dusk: load_effect_texture_from_dirs(
      dirs,
      "land-dusk.webp",
      1586,
      992,
      repeat=false,
    ),
    sky_night: load_effect_texture_from_dirs(
      dirs,
      "sky-night.jpg",
      1586,
      992,
      repeat=false,
    ),
    land_night: load_effect_texture_from_dirs(
      dirs,
      "land-night.webp",
      1586,
      992,
      repeat=false,
    ),
    frost: load_effect_texture_from_dirs(
      dirs,
      "frost.jpg",
      512,
      512,
      repeat=true,
    ),
    glass_normal: load_effect_texture_from_dirs(
      dirs,
      "glass-normal.png",
      512,
      512,
      repeat=true,
    ),
  }
}

///|
fn main {
  @gui_app.enable_windows_gui_subsystem()
  let cli = parse_cli(@env.args())
  let textures = load_skathi_textures(cli.assets_dir)
  let has_day = textures.sky_day is Some(_) && textures.land_day is Some(_)
  let has_night = textures.sky_night is Some(_) &&
    textures.land_night is Some(_)
  let has_glass = textures.frost is Some(_) && textures.glass_normal is Some(_)
  println(
    "[kaguya weather] textures day=\{has_day} night=\{has_night} glass=\{has_glass}",
  )

  let state = @weather.WeatherState::new(
    initial_city=cli.city,
    initial_condition?=cli.condition,
    initial_phase?=cli.phase,
    initial_view=cli.view,
    textures~,
  )

  if cli.capture_png is Some(out_path) {
    state.snap_transition()
    @platform_window.install_native_text_renderer()
    @platform_window.install_native_clipboard()
    let engine = @engine_core.HeadlessApp::new(width=1240, height=780)
    engine.set_effect_quality(state.effect_quality.peek())
    let (_, scope) = @kaguya.mount_headless_direct(engine, fn() {
      @weather.build_weather_app(state~, frameless=true)
    })
    let _ = engine.settle(max_frames=12, step_ms=16.667)
    let bg = state.blended.peek().bg_color()
    let png = @platform_window.render_frameless_png_bytes(
      engine,
      bg~,
      frame=cli.window_frame,
      focused=cli.focused,
    )
    let wrote = @platform_window.write_png_file(out_path, png)
    println(
      "[kaguya weather] captured \{out_path} (\{png.length()} bytes, ok=\{wrote})",
    )
    scope.dispose()
    @ui_protocol.clear_direct_sink()
    @platform_window.clear_native_clipboard()
    @platform_window.clear_native_text_renderer()
    return
  }

  let active_win : Ref[@platform_window.NativeWindow?] = Ref(None)
  let active_app : Ref[@engine_core.HeadlessApp?] = Ref(None)
  let last_ms : Ref[Double] = Ref(@platform_window.monotonic_ms())

  @platform_window.run_window(
    app=fn() {
      let node = @weather.build_weather_app(state~, frameless=true)
      let _ = @ui_reactive.use_effect(fn() {
        let q = state.effect_quality.get()
        if active_app.val is Some(a) {
          a.set_effect_quality(q)
        }
        if active_win.val is Some(w) {
          w.set_effect_quality(q)
        }
      })
      node
    },
    title="Kaguya Weather",
    width=1240,
    height=780,
    headless=cli.headless,
    renderer=cli.renderer,
    title_bar_style=@platform_window.TitleBarStyle::Hidden,
    window_frame=cli.window_frame,
    bg_provider=Some(fn() { state.blended.peek().bg_color() }),
    on_external_tasks=fn(_win, _app) {
      let now_ms = @platform_window.monotonic_ms()
      let raw_dt = (now_ms - last_ms.val) / 1000.0
      last_ms.val = now_ms
      if state.needs_transition() {
        let dt_s : Float = if raw_dt <= 0.0 {
          (0.008333 : Float)
        } else if raw_dt > 0.05 {
          (0.016667 : Float)
        } else {
          Float::from_double(raw_dt)
        }
        state.tick_transition(dt_s)
      } else {
        false
      }
    },
    on_ready=fn(win, app) {
      active_win.val = Some(win)
      active_app.val = Some(app)
      win.set_dark_titlebar(true)
      let q = state.effect_quality.peek()
      app.set_effect_quality(q)
      win.set_effect_quality(q)
      let info = win.renderer_info()
      println(
        "[kaguya weather] renderer=\{info.backend_name} adapter=\{info.gpu_adapter}",
      )
    },
  )
}
