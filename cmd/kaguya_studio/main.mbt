///|
priv struct StudioCli {
  mut route_arg : String
  mut theme_arg : String
  mut lang_arg : String
  mut skip_splash : Bool
  mut frameless : Bool
  mut headless : Bool
  mut capture_png : String?
  mut width : Int32
  mut height : Int32
  mut renderer : @platform_window.RenderBackendPreference
  mut ui_tools : @ui_mcp.UiToolMode
}

///|
fn parse_int32_opt(s : String) -> Int32? {
  if s.is_empty() {
    return None
  }
  let mut acc = 0
  for ch in s {
    if ch < '0' || ch > '9' {
      return None
    }
    acc = acc * 10 + (ch.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
fn parse_studio_cli(args : Array[String]) -> StudioCli {
  let cfg : StudioCli = {
    route_arg: "/",
    theme_arg: "system",
    lang_arg: "zh-CN",
    skip_splash: false,
    frameless: false,
    headless: false,
    capture_png: None,
    width: 1280,
    height: 820,
    renderer: @platform_window.RenderBackendPreference::Auto,
    ui_tools: @ui_mcp.UiToolMode::ReadOnly,
  }
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--route" && i + 1 < args.length() {
      cfg.route_arg = args[i + 1]
      i = i + 2
    } else if a == "--theme" && i + 1 < args.length() {
      cfg.theme_arg = args[i + 1]
      i = i + 2
    } else if a == "--lang" && i + 1 < args.length() {
      cfg.lang_arg = if args[i + 1] == "en" || args[i + 1] == "en-US" {
        "en-US"
      } else {
        "zh-CN"
      }
      i = i + 2
    } else if a == "--skip-splash" {
      cfg.skip_splash = true
      i = i + 1
    } else if a == "--frameless" {
      cfg.frameless = true
      i = i + 1
    } else if a == "--headless" {
      cfg.headless = true
      i = i + 1
    } else if a == "--capture-png" && i + 1 < args.length() {
      cfg.capture_png = Some(args[i + 1])
      i = i + 2
    } else if a == "--width" && i + 1 < args.length() {
      if parse_int32_opt(args[i + 1]) is Some(w) && w >= 400 {
        cfg.width = w
      }
      i = i + 2
    } else if a == "--height" && i + 1 < args.length() {
      if parse_int32_opt(args[i + 1]) is Some(h) && h >= 320 {
        cfg.height = h
      }
      i = i + 2
    } else if a == "--cpu" {
      cfg.renderer = @platform_window.RenderBackendPreference::CpuSoftware
      i = i + 1
    } else if a == "--ui-tools" && i + 1 < args.length() {
      cfg.ui_tools = match args[i + 1] {
        "off" => @ui_mcp.UiToolMode::Off
        "full" => @ui_mcp.UiToolMode::Full
        _ => @ui_mcp.UiToolMode::ReadOnly
      }
      i = i + 2
    } else {
      i = i + 1
    }
  }
  cfg
}

///|
fn theme_pref_from_cli(key : String) -> @ui_dsl.ThemePreference {
  match key {
    "light" => @ui_dsl.ThemePreference::Light
    "dark" => @ui_dsl.ThemePreference::Dark
    _ => @ui_dsl.ThemePreference::System
  }
}

///|
fn route_from_cli(path : String) -> @studio_core.StudioRoute {
  let codec = @studio_core.studio_route_codec()
  match (codec.decode)(path) {
    Some(r) => r
    None => @studio_core.StudioRoute::Home
  }
}

///|
fn main {
  let args = @env.args()
  let cli = parse_studio_cli(args)
  @platform_window.install_crash_handler(
    app_name="kaguya_studio",
    show_dialog=!cli.headless && cli.capture_png is None,
  )
  let initial_route = route_from_cli(cli.route_arg)
  let initial_pref = theme_pref_from_cli(cli.theme_arg)
  let os_dark = @platform_window.system_prefers_dark_theme()

  @platform_shell_native.install_native_shell()
  @platform_window.install_native_clipboard()
  @ui_image_native.install_native_image_backend()
  @ui_net_native.install_native_net_transport()
  @ui_svg_native.install_native_svg_backend()

  // Build shared context first so `--mcp-stdio` proxy and GUI window share identical MCP tools.
  let mcp_probe_ctx = @studio_core.StudioContext::new(
    initial_route~,
    initial_pref~,
    system_dark=os_dark,
    skip_splash=cli.skip_splash,
    initial_locale=cli.lang_arg,
  )
  mcp_probe_ctx.mcp.server.enable_ui_tools(mode=cli.ui_tools)

  // Single-binary dual role:
  //   - `kaguya_studio --mcp-stdio`            -> thin stdio proxy forwarding to live GUI window
  //   - `kaguya_studio --mcp-stdio --headless` -> headless in-process MCP server
  if @ui_mcp_native.maybe_run_stdio_proxy(
      mcp_probe_ctx.mcp.server,
      headless_app=Some(fn() {
        @studio_ui.studio_app_node(
          initial_route~,
          initial_pref~,
          system_dark=os_dark,
          skip_splash=true,
          initial_locale=cli.lang_arg,
        )
      }),
      headless_width=cli.width,
      headless_height=cli.height,
    ) {
    return
  }

  // Deterministic offscreen PNG capture mode (for visual verification & docs screenshots)
  if cli.capture_png is Some(out_path) {
    @platform_window.install_native_text_renderer()
    let engine = @engine_core.HeadlessApp::new(
      width=cli.width,
      height=cli.height,
    )
    let ctx_ref : Ref[@studio_core.StudioContext?] = Ref(None)
    let (_, scope) = @kaguya.mount_headless_direct(engine, fn() {
      let (node, ctx) = @studio_ui.studio_app(
        initial_route~,
        initial_pref~,
        system_dark=os_dark,
        skip_splash=cli.skip_splash,
        initial_locale=cli.lang_arg,
      )
      ctx_ref.val = Some(ctx)
      node
    })
    let frames = if cli.skip_splash { 90 } else { 30 }
    for _ in 0..<frames {
      engine.advance(ms=16.0)
    }
    let bg = match ctx_ref.val {
      Some(c) => c.theme_sig.peek().bg_canvas
      None => @ui_protocol.Color::hex(0x101014U)
    }
    let png = engine.render_png_bytes(bg~)
    let wrote = @platform_window.write_png_file(out_path, png)
    println(
      "[kaguya-studio] captured \{out_path} (\{png.length()} bytes, ok=\{wrote})",
    )
    scope.dispose()
    @ui_protocol.clear_direct_sink()
    @platform_window.clear_native_text_renderer()
    @platform_window.clear_native_clipboard()
    @platform_shell_native.clear_native_shell()
    return
  }

  let active_win : Ref[@platform_window.NativeWindow?] = Ref(None)
  let active_app : Ref[@engine_core.HeadlessApp?] = Ref(None)
  let active_ctx : Ref[@studio_core.StudioContext?] = Ref(None)
  let mcp_host_ref : Ref[@ui_mcp_native.McpWindowHost?] = Ref(None)

  @platform_window.run_window(
    app=fn() {
      let (node, ctx) = @studio_ui.studio_app(
        initial_route~,
        initial_pref~,
        system_dark=os_dark,
        skip_splash=cli.skip_splash,
        initial_locale=cli.lang_arg,
      )
      ctx.mcp.server.enable_ui_tools(mode=cli.ui_tools)
      active_ctx.val = Some(ctx)

      // Keep OS dark titlebar synchronized with Kaguya Studio's resolved theme mode.
      let _ = @ui_reactive.use_effect(fn() {
        let is_dark = ctx.theme_sig.get().mode == @ui_dsl.ThemeMode::Dark
        if active_win.val is Some(w) {
          w.set_dark_titlebar(is_dark)
        }
      })
      // Keep GPU/software EffectQuality synchronized with Theme Drawer controls.
      let _ = @ui_reactive.use_effect(fn() {
        let q = ctx.effect_quality.get()
        if active_app.val is Some(a) {
          a.set_effect_quality(q)
        }
        if active_win.val is Some(w) {
          w.set_effect_quality(q)
        }
      })
      // Record active Studio route transitions in the crash breadcrumb ring buffer.
      let _ = @ui_reactive.use_effect(fn() {
        @platform_window.record_crash_breadcrumb(
          "studio:route \{ctx.router.current_url()}",
        )
      })
      node
    },
    title="Kaguya Studio v\{@studio_core.KAGUYA_VERSION} — Docs, Components & Labs",
    width=cli.width,
    height=cli.height,
    headless=cli.headless,
    renderer=cli.renderer,
    title_bar_style=if cli.frameless {
      @platform_window.TitleBarStyle::Hidden
    } else {
      @platform_window.TitleBarStyle::Native
    },
    bg_provider=Some(fn() {
      match active_ctx.val {
        Some(c) => c.theme_sig.peek().bg_canvas
        None => @ui_protocol.Color::hex(0x101014U)
      }
    }),
    on_ready=fn(win, app) {
      active_win.val = Some(win)
      active_app.val = Some(app)
      @ui_net_native.set_native_net_wake_handle(win.wake_os_handle())
      if active_ctx.val is Some(c) {
        win.set_dark_titlebar(c.is_dark())
        let host = @ui_mcp_native.McpWindowHost::start(c.mcp.server, mode="gui")
        host.attach_window(win)
        mcp_host_ref.val = Some(host)
        println(
          "[kaguya-studio] MCP host ready endpoint=\{host.endpoint()} route=\{c.router.current_url()}",
        )
      }
      let info = win.renderer_info()
      @platform_window.record_crash_breadcrumb(
        "studio:ready renderer=\{info.backend_name} adapter=\{info.gpu_adapter}",
      )
      println(
        "[kaguya-studio] renderer=\{info.backend_name} adapter=\{info.gpu_adapter}",
      )
    },
    on_external_tasks=fn(_win, app) {
      match mcp_host_ref.val {
        Some(host) => host.poll_and_handle(app) > 0
        None => false
      }
    },
    on_theme_change=fn(is_dark) {
      if active_ctx.val is Some(c) {
        c.set_system_dark(is_dark)
      }
    },
    on_close=fn() {
      @ui_net_native.set_native_net_wake_handle(0L)
      if mcp_host_ref.val is Some(host) {
        host.stop()
        mcp_host_ref.val = None
      }
      @platform_shell_native.clear_native_shell()
    },
  )
}
