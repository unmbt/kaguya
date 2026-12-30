///|
priv struct SequencerCli {
  mut capture_png : String?
  mut pattern_idx : Int32
  mut headless : Bool
  mut paused : Bool
  mut renderer : @platform_window.RenderBackendPreference
  mut window_frame : @platform_window.WindowFrameStyle
  mut focused : Bool
}

///|
fn parse_cli(args : Array[String]) -> SequencerCli {
  let cfg : SequencerCli = {
    capture_png: None,
    pattern_idx: 1,
    headless: false,
    paused: false,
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
    } else if a == "--pattern" && i + 1 < args.length() {
      cfg.pattern_idx = match args[i + 1] {
        "0" | "A" | "a" => 0
        "1" | "B" | "b" => 1
        "2" | "C" | "c" => 2
        "3" | "D" | "d" => 3
        _ => 1
      }
      i = i + 2
    } else if a == "--headless" {
      cfg.headless = true
      i = i + 1
    } else if a == "--paused" {
      cfg.paused = true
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
fn main {
  @gui_app.enable_windows_gui_subsystem()
  let cli = parse_cli(@env.args())
  let state = @sequencer.SequencerState::new()
  state.load_pattern(cli.pattern_idx)

  if cli.capture_png is Some(out_path) {
    @platform_window.install_native_text_renderer()
    @platform_window.install_native_clipboard()
    // Engage playback unless --paused and step to step 12 so all 16 amber LCD
    // spectrum columns, kick-pulse plate, and active playhead ring glow vibrantly!
    if !cli.paused {
      state.toggle_play()
      for _ in 0..<12 {
        state.tick((0.128 : Float))
      }
      state.tick((0.025 : Float))
    }
    let engine = @engine_core.HeadlessApp::new(width=1220, height=780)
    let (_, scope) = @kaguya.mount_headless_direct(engine, fn() {
      @sequencer.build_sequencer_app(state~, frameless=true)
    })
    let _ = engine.settle(max_frames=120, step_ms=8.333)
    let png = @platform_window.render_frameless_png_bytes(
      engine,
      bg=@ui_protocol.Color::hex(0x0F0D0CU),
      frame=cli.window_frame,
      focused=cli.focused,
    )
    let wrote = @platform_window.write_png_file(out_path, png)
    println(
      "[kaguya sk-16] captured \{out_path} (\{png.length()} bytes, ok=\{wrote})",
    )
    scope.dispose()
    @ui_protocol.clear_direct_sink()
    @platform_window.clear_native_clipboard()
    @platform_window.clear_native_text_renderer()
    return
  }

  // Start live 118 BPM playback on Pattern B immediately (unless --paused) so the
  // desktop window opens alive with the 16-band amber spectrum, playhead, and kick pulse.
  if !cli.paused {
    state.toggle_play()
  }

  let active_win : Ref[@platform_window.NativeWindow?] = Ref(None)
  let active_app : Ref[@engine_core.HeadlessApp?] = Ref(None)
  let last_tick_ms : Ref[Double] = Ref(0.0)

  @platform_window.run_window(
    app=fn() {
      let root = @sequencer.build_sequencer_app(state~, frameless=true)
      // Sync 4-mode EffectQuality to HeadlessApp and NativeWindow whenever quality_key changes.
      let _ = @ui_reactive.use_effect(fn() {
        let q = match state.quality_key.get() {
          "full" => @ui_protocol.EffectQuality::Full
          "reduced" => @ui_protocol.EffectQuality::Reduced
          "minimal" => @ui_protocol.EffectQuality::Minimal
          _ => @ui_protocol.EffectQuality::Auto
        }
        if active_app.val is Some(a) {
          a.set_effect_quality(q)
        }
        if active_win.val is Some(w) {
          w.set_effect_quality(q)
        }
      })
      root
    },
    title="SK-16 Rhythm Composer",
    width=1220,
    height=780,
    headless=cli.headless,
    renderer=cli.renderer,
    title_bar_style=@platform_window.TitleBarStyle::Hidden,
    window_frame=cli.window_frame,
    bg=@ui_protocol.Color::hex(0x0F0D0CU),
    on_ready=fn(win, app) {
      active_win.val = Some(win)
      active_app.val = Some(app)
      win.set_dark_titlebar(true)
      let q = state.effect_quality()
      app.set_effect_quality(q)
      win.set_effect_quality(q)
      let info = win.renderer_info()
      println(
        "[kaguya sk-16] renderer=\{info.backend_name} adapter=\{info.gpu_adapter}",
      )
    },
    on_external_tasks=fn(_win, _app) {
      if !state.playing.peek() && !state.has_active_meters() {
        last_tick_ms.val = 0.0
        return false
      }
      let now_ms = @platform_window.monotonic_ms()
      if last_tick_ms.val <= 0.0 {
        last_tick_ms.val = now_ms
        return true
      }
      let dt_ms = now_ms - last_tick_ms.val
      last_tick_ms.val = now_ms
      if dt_ms > 0.0 {
        let clamped_s = if dt_ms > 100.0 { 0.1 } else { dt_ms * 0.001 }
        state.tick(Float::from_double(clamped_s))
      }
      true
    },
  )
}
