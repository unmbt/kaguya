///|
test "native window shell pumps clicks, resize, IME preedit/commit, and reuses BGRA buffer" {
  let backend = @platform_window.platform_backend_name()
  assert_true(
    backend == "win32-gdi-imm32" ||
    backend == "macos-cocoa-coretext" ||
    backend == "linux-x11-freetype",
  )

  let app = @engine_core.HeadlessApp::new(width=320, height=200)
  let root = @ui_protocol.NodeId::new(1U)
  let btn = @ui_protocol.NodeId::new(2U)
  let label = @ui_protocol.NodeId::new(3U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
      padding: Some(@ui_protocol.Edge::all(10.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=btn,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=btn, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(140.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=label,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(@ui_protocol.Command::SetText(id=label, content="Input"))
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=btn, child=label, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=btn,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(1U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=btn,
      kind=@ui_protocol.EventKind::ImeCommit,
      handler_id=@ui_protocol.HandlerId::new(2U),
    ),
  )

  let clicks : Ref[Int32] = Ref(0)
  let commits : Array[String] = []
  app.set_event_dispatcher(fn(hid, evt) {
    if hid.value == 1U {
      clicks.val = clicks.val + 1
    } else if hid.value == 2U {
      match evt {
        @ui_protocol.EventFrame::Text(content~, ..) => commits.push(content)
        _ => ()
      }
    }
  })

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Kaguya Test",
      width=320,
      height=200,
      headless=true,
    ),
  )
  assert_true(win.is_open())

  // First frame computes layout and allocates BGRA presentation buffer once.
  assert_true(win.pump_frame(app))
  assert_eq(win.present_count(), 1)
  let cap_after_first = win.bgra_capacity()
  assert_eq(cap_after_first, 320 * 200 * 4)

  // Inject click on button (x=40, y=25) -> focuses btn, then IME preedit + commit.
  win.inject_event(
    @platform_window.WindowEvent::PointerDown(
      x=40.0,
      y=25.0,
      modifiers=b'\x00',
      button=b'\x00',
    ),
  )
  win.inject_event(@platform_window.WindowEvent::ImePreedit(preedit="kaguya"))
  assert_true(win.pump_frame(app))
  assert_eq(clicks.val, 1)
  assert_true(app.ime_composition() is Some(_))
  // BGRA buffer capacity must stay constant across steady-state frames (0 realloc).
  assert_eq(win.bgra_capacity(), cap_after_first)

  win.inject_event(@platform_window.WindowEvent::ImeCommit(content="辉夜"))
  win.inject_event(@platform_window.WindowEvent::Resize(width=400, height=240))
  assert_true(win.pump_frame(app))
  assert_eq(commits, ["辉夜"])
  assert_eq(app.viewport_width(), 400)
  assert_eq(app.viewport_height(), 240)
  assert_eq(win.bgra_capacity(), 400 * 240 * 4)

  // Native cluster measurement returns positive advance width for both ASCII and CJK.
  let adv_a = @platform_window.measure_cluster_native(
    "A",
    16.0,
    @ui_protocol.FontWeight::Regular,
  )
  let adv_cjk = @platform_window.measure_cluster_native(
    "辉",
    16.0,
    @ui_protocol.FontWeight::Regular,
  )
  assert_true(adv_a > (0.0 : Float))
  assert_true(adv_cjk > (0.0 : Float))

  // On Windows, Linux, and macOS, native anti-aliased glyph rasterizer produces non-empty coverage
  // for CJK & Latin and populates engine_core's in-memory glyph cache (0 re-rasterization on hits).
  if backend == "win32-gdi-imm32" ||
    backend == "linux-x11-freetype" ||
    backend == "macos-cocoa-coretext" {
    @platform_window.install_native_text_renderer()
    let g_cjk = @engine_core.lookup_or_rasterize_glyph(
      "辉",
      18.0,
      @ui_protocol.FontWeight::Bold,
    )
    assert_true(g_cjk is Some(_))
    if g_cjk is Some(g) {
      assert_true(g.width > 0 && g.height > 0)
      assert_eq(g.alpha.length(), g.width * g.height)
      assert_true(g.advance > (0.0 : Float))
    }
    let cached_after_one = @engine_core.glyph_cache_size()
    assert_eq(cached_after_one, 1)
    let _ = @engine_core.lookup_or_rasterize_glyph(
      "辉",
      18.0,
      @ui_protocol.FontWeight::Bold,
    )
    assert_eq(@engine_core.glyph_cache_size(), cached_after_one)
    @platform_window.clear_native_text_renderer()
  }

  win.inject_event(@platform_window.WindowEvent::Close)
  assert_eq(win.pump_frame(app), false)
  assert_eq(win.is_open(), false)
}

///|
test "renderer auto-detection, explicit CpuSoftware preference, and mid-flight fallback" {
  let app = @engine_core.HeadlessApp::new(width=320, height=200)
  let root = @ui_protocol.NodeId::new(1U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=root, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x4F46E5U)),
      radius: Some(8.0),
    }),
  )
  app.advance()

  // Headless mode deterministically selects CPU software rasterizer with a clear reason.
  let win_headless = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Headless Auto",
      width=320,
      height=200,
      headless=true,
      renderer=@platform_window.RenderBackendPreference::Auto,
    ),
  )
  let info_h = win_headless.renderer_info()
  assert_eq(info_h.backend, @platform_window.ActiveRenderBackend::CpuSoftware)
  assert_eq(info_h.backend_name, "cpu-software")
  assert_eq(info_h.is_gpu_accelerated, false)
  assert_true(info_h.fallback_reason.length() > 0)
  assert_true(win_headless.render_and_present(app))
  assert_eq(win_headless.present_count(), 1)
  // Framework-native surface readback matches CPU framebuffer pixel-for-pixel and encodes PNG.
  let cpu_ref = app.render_framebuffer()
  match win_headless.capture_framebuffer() {
    Some(cap_fb) => {
      let diff = @engine_core.diff_framebuffer(cap_fb, cpu_ref, tolerance=0)
      assert_eq(diff.dimension_mismatch, false)
      assert_eq(diff.different_pixels, 0)
    }
    None => assert_true(false)
  }
  match win_headless.capture_png_bytes() {
    Some(png) => {
      assert_true(png.length() > 64)
      assert_eq(png[0], b'\x89')
      assert_eq(png[1], b'P')
      assert_eq(png[2], b'N')
      assert_eq(png[3], b'G')
    }
    None => assert_true(false)
  }
  win_headless.close()

  // Explicit CpuSoftware preference + runtime force_cpu_fallback records reason cleanly.
  let win_cpu = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Explicit CPU",
      width=320,
      height=200,
      headless=true,
      renderer=@platform_window.RenderBackendPreference::CpuSoftware,
    ),
  )
  win_cpu.force_cpu_fallback(reason="simulated device lost")
  let info_c = win_cpu.renderer_info()
  assert_eq(info_c.backend, @platform_window.ActiveRenderBackend::CpuSoftware)
  assert_eq(info_c.fallback_reason, "simulated device lost")
  assert_true(win_cpu.render_and_present(app))
  assert_eq(win_cpu.present_count(), 1)

  // Minimized 0x0 viewport is skipped safely without crashing or advancing present_count.
  app.resize(0, 0)
  assert_eq(app.is_minimized(), true)
  assert_true(win_cpu.render_and_present(app))
  assert_eq(win_cpu.present_count(), 1)
  app.resize(320, 200)
  assert_true(win_cpu.render_and_present(app))
  assert_eq(win_cpu.present_count(), 2)
  win_cpu.close()
}

///|
test "native clipboard hook roundtrips UTF-8 text and F12/Alt+Click drive Dev Inspector" {
  @platform_window.install_native_clipboard()
  @ui_protocol.clipboard_set_text("Kaguya 剪贴板测试 123")
  assert_eq(@ui_protocol.clipboard_get_text(), "Kaguya 剪贴板测试 123")
  @platform_window.clear_native_clipboard()

  let app = @engine_core.HeadlessApp::new(width=320, height=200)
  let root = @ui_protocol.NodeId::new(1U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(120.0)),
      height: Some(@ui_protocol.Size::Px(60.0)),
    }),
  )
  app.advance()

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Inspector Pump Test",
      width=320,
      height=200,
      headless=true,
    ),
  )
  assert_eq(app.inspector_config().enabled, false)
  win.inject_event(
    @platform_window.WindowEvent::KeyDown(
      key_code=@ui_protocol.KEY_F12,
      modifiers=b'\x00',
    ),
  )
  win.inject_event(
    @platform_window.WindowEvent::PointerDown(
      x=40.0,
      y=20.0,
      modifiers=@ui_protocol.KEY_MOD_ALT,
      button=b'\x00',
    ),
  )
  assert_eq(win.pump_frame(app), true)
  assert_eq(app.inspector_config().enabled, true)
  assert_eq(app.inspector_config().selected_node, Some(root))
  win.close()
}

///|
test "native window A11y bridge syncs incremental AccessKit JSON, live announcements, and Tab focus" {
  let app = @engine_core.HeadlessApp::new(width=320, height=200)
  let root = @ui_protocol.NodeId::new(1U)
  let btn1 = @ui_protocol.NodeId::new(2U)
  let btn2 = @ui_protocol.NodeId::new(3U)
  let alert = @ui_protocol.NodeId::new(4U)

  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=btn1,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn1, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("First"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=btn2,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn2, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Second"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=alert,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetText(id=alert, content="Connected"),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=alert, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Alert),
      state_bits: Some(@ui_protocol.A11Y_STATE_LIVE_POLITE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn1, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn2, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=alert, index=-1),
  )
  app.advance()

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="A11y Bridge Test",
      width=320,
      height=200,
      headless=true,
    ),
  )
  // Initial pump syncs tree + polite live announcement.
  assert_eq(win.pump_frame(app), true)
  let info1 = win.a11y_info()
  assert_eq(info1.backend_name, "headless-a11y")
  assert_eq(info1.synced_nodes, 4)
  assert_eq(info1.update_count, 1)
  assert_eq(info1.announcement_count, 1)
  assert_eq(info1.last_announcement, "Connected")
  assert_true(win.a11y_last_json().contains("\"name\":\"First\""))

  // Clean steady frame skips redundant bridge push (update_count remains 1).
  assert_eq(win.pump_frame(app), true)
  assert_eq(win.a11y_info().update_count, 1)

  // Tab key advances focus to btn1, second Tab advances to btn2, Shift+Tab returns to btn1.
  win.inject_event(
    @platform_window.WindowEvent::KeyDown(
      key_code=@ui_protocol.KEY_TAB,
      modifiers=b'\x00',
    ),
  )
  assert_eq(win.pump_frame(app), true)
  assert_eq(app.arena().focused_node_id(), Some(btn1))
  assert_eq(win.a11y_info().update_count, 2)

  win.inject_event(
    @platform_window.WindowEvent::KeyDown(
      key_code=@ui_protocol.KEY_TAB,
      modifiers=b'\x00',
    ),
  )
  assert_eq(win.pump_frame(app), true)
  assert_eq(app.arena().focused_node_id(), Some(btn2))

  win.inject_event(
    @platform_window.WindowEvent::KeyDown(
      key_code=@ui_protocol.KEY_TAB,
      modifiers=@ui_protocol.KEY_MOD_SHIFT,
    ),
  )
  assert_eq(win.pump_frame(app), true)
  assert_eq(app.arena().focused_node_id(), Some(btn1))

  // Phase 10: OS A11y action loopback via thread-safe C queue + wake() -> HeadlessApp::dispatch_a11y_action
  let clicked = Ref(false)
  app.set_event_dispatcher(fn(hid, ev) {
    if hid == @ui_protocol.HandlerId::new(1U) &&
      ev
      is @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        ..
      ) {
      clicked.val = true
    }
  })
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=btn2,
      kind=@ui_protocol.EventKind::Click,
      handler_id=@ui_protocol.HandlerId::new(1U),
    ),
  )
  let wakes_before = win.wake_count()
  win.inject_a11y_action(btn2, @ui_protocol.A11yAction::Focus)
  win.inject_a11y_action(btn2, @ui_protocol.A11yAction::Click)
  assert_eq(win.wake_count(), wakes_before + 2)
  assert_eq(win.pump_frame(app), true)
  assert_eq(app.arena().focused_node_id(), Some(btn2))
  assert_eq(clicked.val, true)
  assert_eq(win.poll_a11y_action(), None)
  win.close()
}

///|
test "NativeWindow::wake unblocks wait_events immediately and run_window drains external tasks cleanly" {
  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Wake Test",
      width=320,
      height=200,
      headless=true,
    ),
  )
  assert_true(win.wake_os_handle() != 0L)
  assert_eq(win.wake_count(), 0)
  // Pre-signaling wake() must immediately unblock a long wait_events(timeout_ms=5000).
  win.wake()
  assert_eq(win.wake_count(), 1)
  win.wait_events(timeout_ms=5000)
  win.close()

  // Verify run_window mounts declarative tree, executes on_external_tasks on main thread, and cleans up.
  let external_ticks : Ref[Int32] = Ref(0)
  let closed_flag : Ref[Bool] = Ref(false)
  @platform_window.run_window(
    title="Run Window Test",
    width=300,
    height=200,
    headless=true,
    idle_wait_ms=10,
    app=fn() {
      let label = @ui_reactive.use_signal("initial")
      @ui_dsl.column(children=[
        @ui_dsl.text_dyn(fn() { label.get() }, test_id="rw-label"),
      ])
    },
    on_ready=fn(w, _eng) { w.wake() },
    on_external_tasks=fn(w, _eng) {
      external_ticks.val = external_ticks.val + 1
      w.close()
      true
    },
    on_close=fn() { closed_flag.val = true },
  )
  assert_eq(external_ticks.val, 1)
  assert_eq(closed_flag.val, true)
}

///|
test "OS system theme detection and live ThemeChanged event round-trip" {
  // Query host OS theme preference safely without crashing on any OS.
  let _ = @platform_window.system_prefers_dark_theme()
  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Theme Test",
      width=320,
      height=200,
      headless=true,
    ),
  )
  win.set_dark_titlebar(true)
  win.set_dark_titlebar(false)
  win.inject_event(@platform_window.WindowEvent::ThemeChanged(dark=true))
  assert_eq(
    win.poll_event(),
    Some(@platform_window.WindowEvent::ThemeChanged(dark=true)),
  )
  win.inject_event(@platform_window.WindowEvent::ThemeChanged(dark=false))
  assert_eq(
    win.poll_event(),
    Some(@platform_window.WindowEvent::ThemeChanged(dark=false)),
  )
  win.close()
}

///|
test "native DirectWrite/HarfBuzz text shaping rasterizes Latin, CJK, and color Emoji into GPU RGBA atlas" {
  @platform_window.install_native_text_renderer()

  // 1. ASCII fast width path matches shape_text exactly.
  let ascii_w = @engine_core.measure_ascii_width_fast("Hello World 123!", 16.0)
  let shaped_ascii = @engine_core.shape_text("Hello World 123!", 16.0)
  assert_eq(ascii_w, Some(shaped_ascii.natural_width))
  assert_true(shaped_ascii.natural_width > (50.0 : Float))
  // Non-ASCII returns None on fast path and shapes through full Unicode pipeline.
  assert_eq(@engine_core.measure_ascii_width_fast("你好🚀", 16.0), None)

  // 2. Latin & CJK rasterize with non-empty grayscale coverage.
  let g_latin = @engine_core.lookup_or_rasterize_glyph(
    "A",
    18.0,
    @ui_protocol.FontWeight::Regular,
  )
  assert_true(g_latin is Some(_))
  assert_true(g_latin.unwrap().width > 0)
  let g_cjk = @engine_core.lookup_or_rasterize_glyph(
    "汉",
    18.0,
    @ui_protocol.FontWeight::Regular,
  )
  assert_true(g_cjk is Some(_))
  assert_true(g_cjk.unwrap().width > 0)

  // 3. Color Emoji routes cleanly into GPU RGBA8 atlas (Kind 4) when OS provides color emoji font.
  let g_emoji = @engine_core.lookup_or_rasterize_glyph(
    "🚀",
    24.0,
    @ui_protocol.FontWeight::Regular,
  )
  assert_true(g_emoji is Some(_))
  let em = g_emoji.unwrap()
  assert_true(em.width > 0 && em.height > 0)
  let compiler = @engine_core.GpuSceneCompiler::new()
  let ops : Array[@engine_core.DisplayOp] = [
    @engine_core.DisplayOp::DrawText(
      x=8.0,
      y=8.0,
      content="Hi 汉 🚀",
      style={ ..@ui_protocol.TextStyle::default(), font_size: 24.0, },
      opacity=1.0,
      scale_x=1.0,
      scale_y=1.0,
      max_width=None,
    ),
  ]
  let batch = compiler.compile(300, 80, ops)
  assert_true(batch.quad_count >= 4)
  if em.is_color() {
    assert_true(batch.rgba_atlas_uploads.length() >= 1)
    assert_true(batch.rgba_atlas_image_count >= 1)
  }

  // Also verify CPU framebuffer renders color Emoji without error.
  let fb = @engine_core.rasterize_display_list(300, 80, ops)
  assert_eq(fb.width(), 300)

  @platform_window.clear_native_text_renderer()
}

///|
test "macos Metal offscreen Uber-Quad matches CPU rasterizer and stays leak-free over 600 frames" {
  if @platform_window.platform_backend_name() != "macos-cocoa-coretext" {
    // Non-macOS hosts return None from Metal offscreen helper cleanly.
    let compiler = @engine_core.GpuSceneCompiler::new()
    let batch = compiler.compile(64, 64, [])
    assert_true(@platform_window.metal_offscreen_render_batch(batch) is None)
    return
  }

  @platform_window.install_native_text_renderer()
  let w = 320
  let h = 200
  let bg = @ui_protocol.Color::hex(0xF8FAFCU)
  let card_rect : @engine_core.Rect = {
    x: 24.0,
    y: 24.0,
    width: 180.0,
    height: 96.0,
  }
  let ops : Array[@engine_core.DisplayOp] = [
    @engine_core.DisplayOp::BoxShadow(
      rect=card_rect,
      radius=12.0,
      blur=6.0,
      color=@ui_protocol.Color::rgba(15, 23, 42, 0.25),
      opacity=1.0,
    ),
    @engine_core.DisplayOp::FillRoundedRect(
      rect=card_rect,
      radius=12.0,
      color=@ui_protocol.Color::hex(0x4F46E5U),
      opacity=1.0,
    ),
    @engine_core.DisplayOp::StrokeRoundedRect(
      rect=card_rect,
      radius=12.0,
      width=2.0,
      color=@ui_protocol.Color::hex(0x1E1B4BU),
      opacity=1.0,
    ),
    @engine_core.DisplayOp::DrawText(
      x=40.0,
      y=54.0,
      content="Kaguya 辉夜 🚀",
      style={
        ..@ui_protocol.TextStyle::default(),
        font_size: 20.0,
        color: @ui_protocol.Color::hex(0xFFFFFFU),
      },
      opacity=1.0,
      scale_x=1.0,
      scale_y=1.0,
      max_width=None,
    ),
  ]

  let cpu_fb = @engine_core.rasterize_display_list(w, h, ops, bg~)
  let compiler = @engine_core.GpuSceneCompiler::new()
  let batch = compiler.compile(w, h, ops, bg~)
  let mtl_opt = @platform_window.metal_offscreen_render_batch(batch)
  assert_true(mtl_opt is Some(_))
  let mtl_fb = mtl_opt.unwrap()

  if @env.get_env_var("KAGUYA_MACOS_SNAP_DIR") is Some(dir) && dir.length() > 0 {
    let _ = @platform_window.write_png_file(
      dir + "/metal_offscreen.png",
      @engine_core.encode_png(mtl_fb),
    )
    let _ = @platform_window.write_png_file(
      dir + "/cpu_ref.png",
      @engine_core.encode_png(cpu_fb),
    )
  }

  // Verify exact pixel parity on geometric primitives (rounded rect + border + shadow).
  let geo_ops : Array[@engine_core.DisplayOp] = [ops[0], ops[1], ops[2]]
  let cpu_geo = @engine_core.rasterize_display_list(w, h, geo_ops, bg~)
  let geo_compiler = @engine_core.GpuSceneCompiler::new()
  let geo_batch = geo_compiler.compile(w, h, geo_ops, bg~)
  let mtl_geo = @platform_window.metal_offscreen_render_batch(geo_batch).unwrap()
  let diff = @engine_core.diff_framebuffer(mtl_geo, cpu_geo, tolerance=2)
  assert_eq(diff.dimension_mismatch, false)
  assert_true(diff.max_channel_delta <= 2)

  // NSAutoreleasePool hygiene guard: 600 Metal frames + 600 CoreText measurements must not leak.
  let rss_before = @platform_window.process_resident_memory_bytes()
  assert_true(rss_before > 0UL)
  for _ in 0..<600 {
    let _ = @platform_window.measure_cluster_native(
      "辉",
      16.0,
      @ui_protocol.FontWeight::Regular,
    )
    let f = @platform_window.metal_offscreen_render_batch(geo_batch)
    assert_true(f is Some(_))
  }
  let rss_after = @platform_window.process_resident_memory_bytes()
  let growth = if rss_after > rss_before { rss_after - rss_before } else { 0UL }
  // 48 MiB ceiling easily catches un-drained autorelease pools while allowing allocator slack.
  assert_true(growth < 48UL * 1024UL * 1024UL)

  @platform_window.clear_native_text_renderer()
}

///|
test "macos Cocoa NSWindow and CAMetalLayer live window smoke when enabled" {
  if @platform_window.platform_backend_name() != "macos-cocoa-coretext" {
    return
  }
  if @env.get_env_var("KAGUYA_TEST_MACOS_WINDOW") != Some("1") {
    return
  }
  @platform_window.install_native_text_renderer()
  let app = @engine_core.HeadlessApp::new(width=360, height=220)
  let root = @ui_protocol.NodeId::new(1U)
  let label = @ui_protocol.NodeId::new(2U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
      padding: Some(@ui_protocol.Edge::all(16.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=root, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x0F172AU)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=label,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetText(
      id=label,
      content="Kaguya macOS Metal 辉夜 🚀",
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetTextStyle(id=label, style={
      ..@ui_protocol.TextStyle::default(),
      font_size: 20.0,
      color: @ui_protocol.Color::hex(0xF8FAFCU),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=label, index=-1),
  )
  app.advance()

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Kaguya macOS CI Window",
      width=360,
      height=220,
      headless=false,
      renderer=@platform_window.RenderBackendPreference::GpuMetal,
    ),
  )
  let info = win.renderer_info()
  assert_eq(info.backend, @platform_window.ActiveRenderBackend::MacosMetal)
  assert_eq(info.backend_name, "macos-metal")
  assert_eq(info.is_gpu_accelerated, true)
  win.set_dark_titlebar(true)
  assert_true(win.pump_frame(app))
  if @env.get_env_var("KAGUYA_MACOS_SNAP_DIR") is Some(dir) && dir.length() > 0 {
    if win.capture_png_bytes() is Some(png) {
      let _ = @platform_window.write_png_file(
        dir + "/macos_window_live.png",
        png,
      )
    }
  }
  win.close()
  @platform_window.clear_native_text_renderer()
}

///|
test "Phase 8 native A11y provider bridge mirrors semantic tree, focused node summary, redaction, and hit-testing" {
  let app = @engine_core.HeadlessApp::new(width=480, height=320)
  let root = @ui_protocol.NodeId::new(1U)
  let btn = @ui_protocol.NodeId::new(2U)
  let secret_in = @ui_protocol.NodeId::new(3U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      padding: Some(@ui_protocol.Edge::all(12.0)),
      gap: Some(10.0),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=btn,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=btn, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(140.0)),
      height: Some(@ui_protocol.Size::Px(36.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn, props={
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Submit Order"),
      value: Some(""),
      description: None,
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=secret_in,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=secret_in, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(32.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=secret_in, props={
      role: Some(@ui_protocol.A11yRole::TextInput),
      label: Some("API Token"),
      value: Some("super-secret-token"),
      description: None,
      state_bits: Some(
        @ui_protocol.A11Y_STATE_FOCUSABLE | @ui_protocol.A11Y_STATE_SECRET,
      ),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=secret_in, index=-1),
  )
  app.advance()

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="A11y Provider Test",
      width=480,
      height=320,
      headless=true,
    ),
  )
  // Focus button and sync to native provider mirror.
  assert_eq(app.focus_next(), Some(btn))
  let _ = win.sync_a11y(app)
  let info = win.a11y_info()
  assert_true(info.provider_ready)
  assert_true(info.synced_nodes >= 3)
  let focused_btn = win.a11y_focused_provider_summary()
  assert_true(focused_btn.contains("[Button]"))
  assert_true(focused_btn.contains("\"Submit Order\""))

  // Hit-testing native C provider bounds locates the button.
  assert_eq(win.a11y_hit_test_provider(30.0, 24.0), Some(btn))

  // Tab focus to secret input: native provider must expose `[redacted]` and NEVER plaintext!
  assert_eq(app.focus_next(), Some(secret_in))
  let _ = win.sync_a11y(app)
  let focused_secret = win.a11y_focused_provider_summary()
  assert_true(focused_secret.contains("[TextInput]"))
  assert_true(focused_secret.contains("\"API Token\""))
  assert_true(focused_secret.contains("[redacted]"))
  assert_true(!focused_secret.contains("super-secret-token"))
  assert_true(win.a11y_info().provider_queries >= 3)

  win.close()
}

///|
test "Phase 10 zero-idle-wake budget: settled window triggers 0 spurious wakes while blocked" {
  let app = @engine_core.HeadlessApp::new(width=320, height=200)
  let root = @ui_protocol.NodeId::new(1U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.advance()
  assert_eq(app.active_animation_count(), 0)

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Zero Idle Wake Gate",
      width=320,
      height=200,
      headless=true,
    ),
  )
  assert_eq(win.pump_frame(app), true)
  let initial_presents = win.present_count()
  assert_eq(win.wake_count(), 0)

  // Wait across multiple idle slices with zero active animations and zero incoming events:
  // wake_count and present_count must remain completely flat (0 spurious timer wakes!).
  for _ in 0..<3 {
    win.wait_events(timeout_ms=25)
  }
  assert_eq(win.wake_count(), 0)
  assert_eq(win.present_count(), initial_presents)
  assert_eq(win.poll_event(), None)
  assert_eq(win.poll_a11y_action(), None)

  // Explicit wake() immediately increments wake_count and unblocks a long wait cleanly.
  win.wake()
  assert_eq(win.wake_count(), 1)
  win.wait_events(timeout_ms=5000)
  assert_eq(win.wake_count(), 1)
  win.close()
}

///|
test "native multithreaded tile CPU rasterizer matches engine_core across all primitives and partial damage" {
  @platform_window.install_native_text_renderer()
  let app = @engine_core.HeadlessApp::new(width=480, height=320)
  let root = @ui_protocol.NodeId::new(1U)
  let card = @ui_protocol.NodeId::new(2U)
  let badge = @ui_protocol.NodeId::new(3U)
  let title = @ui_protocol.NodeId::new(4U)
  let img_node = @ui_protocol.NodeId::new(5U)

  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      padding: Some(@ui_protocol.Edge::all(20.0)),
      gap: Some(14.0),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=root, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x0F172AU)),
    }),
  )

  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=card,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=card, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      padding: Some(@ui_protocol.Edge::all(16.0)),
      gap: Some(10.0),
      width: Some(@ui_protocol.Size::Px(320.0)),
      height: Some(@ui_protocol.Size::Px(150.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=card, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x1E293BU)),
      border_width: Some(2.0),
      border_color: Some(@ui_protocol.Color::hex(0x6366F1U)),
      radius: Some(14.0),
      shadow: Some({
        offset_x: 0.0,
        offset_y: 8.0,
        blur: 16.0,
        spread: 0.0,
        color: @ui_protocol.Color::rgba(0, 0, 0, 0.45),
      }),
    }),
  )

  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=title,
      kind=@ui_protocol.NodeKind::Text,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetText(id=title, content="Kaguya 辉夜 CPU Tile"),
  )
  app.apply_command(
    @ui_protocol.Command::SetTextStyle(id=title, style={
      ..@ui_protocol.TextStyle::default(),
      font_size: 18.0,
      weight: @ui_protocol.FontWeight::Bold,
      color: @ui_protocol.Color::hex(0xF8FAFCU),
    }),
  )

  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=badge,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=badge, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(120.0)),
      height: Some(@ui_protocol.Size::Px(28.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=badge, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::rgba(79, 70, 229, 0.75)),
      radius: Some(8.0),
    }),
  )

  // 24x24 RGBA image with gradient + alpha
  let iw = 24
  let ih = 24
  let rgba_arr = FixedArray::make(iw * ih * 4, b'\x00')
  for y in 0..<ih {
    for x in 0..<iw {
      let off = (y * iw + x) * 4
      rgba_arr[off + 0] = (x * 10).to_byte()
      rgba_arr[off + 1] = (y * 10).to_byte()
      rgba_arr[off + 2] = (200).to_byte()
      rgba_arr[off + 3] = (if (x + y) % 3 == 0 { 160 } else { 255 }).to_byte()
    }
  }
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=img_node,
      kind=@ui_protocol.NodeKind::Image,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=img_node, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(24.0)),
      height: Some(@ui_protocol.Size::Px(24.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetImage(
      id=img_node,
      image_id=42U,
      width=iw,
      height=ih,
      rgba=Bytes::from_array(rgba_arr),
    ),
  )

  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=card, child=title, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=card, child=badge, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=card, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=img_node, index=-1),
  )
  app.advance()

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="CPU Tile Parity",
      width=480,
      height=320,
      headless=true,
      renderer=@platform_window.RenderBackendPreference::CpuSoftware,
    ),
  )
  assert_true(win.render_and_present(app))
  let ref1 = app.render_framebuffer()
  let cap1 = win.capture_framebuffer().unwrap()
  let diff1 = @engine_core.diff_framebuffer(cap1, ref1, tolerance=1)
  assert_eq(diff1.dimension_mismatch, false)
  assert_eq(diff1.different_pixels, 0)

  // Frame 2: Partial damage update (only badge color changes) must match fresh full render!
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=badge, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x10B981U)),
      radius: Some(8.0),
    }),
  )
  app.advance()
  assert_true(win.render_and_present(app))
  let ref2 = app.render_framebuffer()
  let cap2 = win.capture_framebuffer().unwrap()
  let diff2 = @engine_core.diff_framebuffer(cap2, ref2, tolerance=1)
  assert_eq(diff2.dimension_mismatch, false)
  assert_eq(diff2.different_pixels, 0)

  win.close()
  @platform_window.clear_native_text_renderer()
}

///|
test "phase16: frameless WindowConfig, hit-region sync, maximize toggle, and 96B CPU/Headless parity" {
  let app = @engine_core.HeadlessApp::new(width=320, height=220)
  let root = @ui_protocol.NodeId::new(1U)
  let bar = @ui_protocol.NodeId::new(2U)
  let max_btn = @ui_protocol.NodeId::new(3U)
  let grad_card = @ui_protocol.NodeId::new(4U)
  let frost_card = @ui_protocol.NodeId::new(5U)
  for
    pair in [
      (root, @ui_protocol.NodeKind::Box),
      (bar, @ui_protocol.NodeKind::Box),
      (max_btn, @ui_protocol.NodeKind::Box),
      (grad_card, @ui_protocol.NodeKind::Box),
      (frost_card, @ui_protocol.NodeKind::Box),
    ] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id=pair.0,
        kind=pair.1,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
      direction: Some(@ui_protocol.Direction::Column),
      gap: Some(12.0),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=bar, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Px(36.0)),
      direction: Some(@ui_protocol.Direction::Row),
      justify: Some(@ui_protocol.Justify::End),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=bar, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x0F172AU)),
      window_region: Some(@ui_protocol.WindowRegion::Drag),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=max_btn, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(36.0)),
      height: Some(@ui_protocol.Size::Px(28.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=max_btn, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::hex(0x334155U)),
      window_region: Some(@ui_protocol.WindowRegion::NoDrag),
      window_control: Some(@ui_protocol.WindowControl::Maximize),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=grad_card, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(70.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=grad_card, style={
      ..@ui_protocol.VisualStyle::empty(),
      radius: Some(12.0),
      bg_gradient: Some(
        @ui_protocol.Gradient::linear(
          @ui_protocol.Color::hex(0x6366F1U),
          @ui_protocol.Color::hex(0xEC4899U),
          angle_deg=25.0,
        ),
      ),
      border_width: Some(1.5),
      border_gradient: Some(
        @ui_protocol.Gradient::linear(
          @ui_protocol.Color::rgba(255, 255, 255, 0.75),
          @ui_protocol.Color::rgba(255, 255, 255, 0.1),
          angle_deg=135.0,
        ),
      ),
      inset_shadow: Some(
        @ui_protocol.BoxShadow::new(
          offset_y=2.0,
          blur=6.0,
          color=@ui_protocol.Color::rgba(0, 0, 0, 0.35),
        ),
      ),
      effect: Some(
        @ui_protocol.VisualEffect::OuterGlow(
          color=@ui_protocol.Color::hex(0xEC4899U),
          radius=10.0,
          strength=0.65,
        ),
      ),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=frost_card, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Absolute),
      top: Some(72.0),
      left: Some(60.0),
      width: Some(@ui_protocol.Size::Px(140.0)),
      height: Some(@ui_protocol.Size::Px(64.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=frost_card, style={
      ..@ui_protocol.VisualStyle::empty(),
      radius: Some(12.0),
      effect: Some(
        @ui_protocol.VisualEffect::FrostGlass(
          strength=0.5,
          blur=8.0,
          rim_intensity=0.35,
          tint=@ui_protocol.Color::rgba(15, 23, 42, 0.4),
        ),
      ),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=bar, child=max_btn, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=bar, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=grad_card, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=frost_card, index=-1),
  )
  app.advance()

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Frameless Wave1",
      width=320,
      height=220,
      headless=true,
      renderer=@platform_window.RenderBackendPreference::CpuSoftware,
      title_bar_style=@platform_window.TitleBarStyle::Hidden,
      transparent=true,
      window_backdrop=@platform_window.WindowBackdrop::Mica,
    ),
  )
  let m0 = win.window_metrics()
  assert_eq(m0.is_maximized, false)
  assert_true(m0.titlebar_height >= (36.0 : Float))
  win.toggle_maximize()
  assert_eq(win.window_metrics().is_maximized, true)
  win.toggle_maximize()
  assert_eq(win.window_metrics().is_maximized, false)

  // Render 96B materials + frost backdrop through C multithreaded tile CPU rasterizer and verify parity!
  assert_true(win.render_and_present(app))
  let ref_fb = app.render_framebuffer()
  let cap_fb = win.capture_framebuffer().unwrap()
  let diff = @engine_core.diff_framebuffer(cap_fb, ref_fb, tolerance=3)
  assert_eq(diff.dimension_mismatch, false)
  assert_eq(diff.different_pixels, 0)
  win.close()
}

///|
test "phase17a: real D3DCompile validation of all 5 generated ui_shader HLSL 5.0 shaders" {
  let presets = [
    @ui_shader.aurora_effect(),
    @ui_shader.spectrum_effect(),
    @ui_shader.weather_pane_effect(),
    @ui_shader.knob_effect(),
    @ui_shader.pad_effect(),
  ]
  for def in presets {
    let hlsl = @ui_shader.compile_effect(def, @ui_shader.EffectTarget::Hlsl50)
    match
      @platform_window.validate_hlsl_pixel_shader(hlsl, entry_point="ps_effect") {
      Ok(bytes) => assert_true(bytes > 0 || bytes == -1)
      Err(diag) => fail("HLSL compile failed for \{def.name}: \{diag}")
    }
  }
  let spec_upd = @ui_shader.compile_effect(
    @ui_shader.spectrum_effect(),
    @ui_shader.EffectTarget::Hlsl50,
    update_pass=true,
  )
  match
    @platform_window.validate_hlsl_pixel_shader(
      spec_upd,
      entry_point="ps_effect_update",
    ) {
    Ok(bytes) => assert_true(bytes > 0 || bytes == -1)
    Err(diag) => fail("HLSL update pass compile failed: \{diag}")
  }
}

///|
test "phase18: NativeWindow StreamingSurface CPU upload, ExternalGpuTexture registration, and device_generation reset" {
  @engine_core.clear_streaming_surfaces()
  @engine_core.clear_external_textures()
  let app = @engine_core.HeadlessApp::new(width=200, height=140)
  let root = @ui_protocol.NodeId::new(1U)
  let surf_node = @ui_protocol.NodeId::new(2U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=surf_node,
      kind=@ui_protocol.NodeKind::Custom,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=surf_node, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(120.0)),
      height: Some(@ui_protocol.Size::Px(80.0)),
    }),
  )
  let sid = @engine_core.alloc_streaming_surface_id()
  let px = FixedArray::make(16 * 16 * 4, b'\xFF')
  for i in 0..<(16 * 16) {
    px[i * 4] = b'\x30'
    px[i * 4 + 1] = b'\xC0'
    px[i * 4 + 2] = b'\xF0'
  }
  let _ = @engine_core.update_streaming_surface(
    sid,
    16,
    16,
    Bytes::from_array(px),
  )
  app.apply_command(
    @ui_protocol.Command::SetStreamingSurface(
      id=surf_node,
      surface_id=sid,
      width=16,
      height=16,
      filter=@ui_protocol.FilterMode::Nearest,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=surf_node, index=-1),
  )
  app.advance()

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Wave3 Surface",
      width=200,
      height=140,
      headless=true,
      renderer=@platform_window.RenderBackendPreference::CpuSoftware,
    ),
  )
  assert_true(win.render_and_present(app))
  let cap = win.capture_framebuffer().unwrap()
  // Verify the cyan streaming surface rendered into the native CPU framebuffer!
  let sample_off = (40 * 200 + 60) * 4
  assert_true(cap.pixels[sample_off + 2].to_int() > 200)

  // Verify ExternalGpuTexture handle registration & device_generation reset propagation
  let g0 = win.device_generation()
  let (h, h_gen) = win.register_external_texture(
    native_handle=0xCAFEBABEUL,
    width=64,
    height=64,
  )
  assert_true(h != 0UL)
  assert_eq(h_gen, g0)
  let g1 = win.simulate_device_reset()
  assert_eq(g1, g0 + 1UL)
  assert_eq(@engine_core.current_device_generation(), g1)
  win.unregister_external_texture(h)
  win.close()
  @engine_core.clear_streaming_surfaces()
  @engine_core.clear_external_textures()
}

///|
test "crash handler installation and lock-free breadcrumb ring buffer roundtrip" {
  @platform_window.install_crash_handler(
    app_name="kaguya_test",
    show_dialog=false,
  )
  assert_eq(@platform_window.is_crash_handler_installed(), true)
  assert_true(@platform_window.crash_log_dir().length() > 0)
  @platform_window.set_crash_gui_dialog(false)
  @platform_window.record_crash_breadcrumb("step-alpha")
  @platform_window.record_crash_breadcrumb("step-beta")
  let dumped = @platform_window.dump_crash_breadcrumbs()
  assert_true(dumped.contains("step-alpha"))
  assert_true(dumped.contains("step-beta"))
}

///|
test "headless NativeWindow cursor switching and PointerMove over Button, TextInput, and background" {
  let app = @engine_core.HeadlessApp::new(width=400, height=240)
  let root = @ui_protocol.NodeId::new(1U)
  let btn = @ui_protocol.NodeId::new(2U)
  let input = @ui_protocol.NodeId::new(3U)

  for id in [root, btn, input] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      direction: Some(@ui_protocol.Direction::Column),
      padding: Some(@ui_protocol.Edge::all(16.0)),
      gap: Some(12.0),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=btn, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(140.0)),
      height: Some(@ui_protocol.Size::Px(36.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=btn, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some("Primary Action"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=input, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(36.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetSemantics(id=input, props={
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::TextInput),
      label: Some("Search Box"),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=btn, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=input, index=-1),
  )
  app.advance()

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Cursor Switch Test",
      width=400,
      height=240,
      headless=true,
    ),
  )

  // Direct set_cursor / current_cursor round-trip and deduplication
  assert_eq(win.current_cursor(), @ui_protocol.CursorIcon::Default)
  win.set_cursor(@ui_protocol.CursorIcon::EwResize)
  assert_eq(win.current_cursor(), @ui_protocol.CursorIcon::EwResize)
  win.set_cursor(@ui_protocol.CursorIcon::Default)
  assert_eq(win.current_cursor(), @ui_protocol.CursorIcon::Default)

  // Hover over Button (x=16..156, y=16..52) -> Pointer
  win.inject_event(
    @platform_window.WindowEvent::PointerMove(x=50.0, y=30.0, modifiers=b'\x00'),
  )
  assert_eq(win.pump_frame(app), true)
  assert_eq(win.current_cursor(), @ui_protocol.CursorIcon::Pointer)

  // Hover over TextInput (x=16..216, y=64..100) -> Text
  win.inject_event(
    @platform_window.WindowEvent::PointerMove(x=80.0, y=80.0, modifiers=b'\x00'),
  )
  assert_eq(win.pump_frame(app), true)
  assert_eq(win.current_cursor(), @ui_protocol.CursorIcon::Text)

  // Hover over background area (x=320, y=200) -> Default
  win.inject_event(
    @platform_window.WindowEvent::PointerMove(
      x=320.0,
      y=200.0,
      modifiers=b'\x00',
    ),
  )
  assert_eq(win.pump_frame(app), true)
  assert_eq(win.current_cursor(), @ui_protocol.CursorIcon::Default)

  win.close()
}

///|
test "cpu_raster.c preserves Z-order: StreamingSurface (Kind 10) behind solid rect (Kind 0) stays behind" {
  let app = @engine_core.HeadlessApp::new(width=200, height=140)
  let root = @ui_protocol.NodeId::new(1U)
  let surf_node = @ui_protocol.NodeId::new(2U)
  let hud_overlay = @ui_protocol.NodeId::new(3U)

  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=surf_node,
      kind=@ui_protocol.NodeKind::Custom,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=hud_overlay,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=surf_node, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=hud_overlay, style={
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Absolute),
      left: Some(40.0),
      top: Some(30.0),
      width: Some(@ui_protocol.Size::Px(60.0)),
      height: Some(@ui_protocol.Size::Px(40.0)),
      z_index: Some(10),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetVisualStyle(id=hud_overlay, style={
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(@ui_protocol.Color::rgb(240, 20, 20)),
    }),
  )
  let sid = @engine_core.alloc_streaming_surface_id()
  let px = FixedArray::make(8 * 8 * 4, b'\xFF')
  for i in 0..<(8 * 8) {
    px[i * 4 + 0] = b'\x10'
    px[i * 4 + 1] = b'\xE0'
    px[i * 4 + 2] = b'\xF0'
  }
  let _ = @engine_core.update_streaming_surface(
    sid,
    8,
    8,
    Bytes::from_array(px),
  )
  app.apply_command(
    @ui_protocol.Command::SetStreamingSurface(
      id=surf_node,
      surface_id=sid,
      width=8,
      height=8,
      filter=@ui_protocol.FilterMode::Linear,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=surf_node, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=hud_overlay, index=-1),
  )
  app.advance()

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Z-Order Test",
      width=200,
      height=140,
      headless=true,
      renderer=@platform_window.RenderBackendPreference::CpuSoftware,
    ),
  )
  assert_true(win.render_and_present(app))
  let cap = win.capture_framebuffer().unwrap()
  // Inside HUD overlay (70, 50) must be bright RED (overlay on top of StreamingSurface).
  let hud_off = (50 * 200 + 70) * 4
  assert_true(cap.pixels[hud_off + 0].to_int() > 220)
  assert_true(cap.pixels[hud_off + 2].to_int() < 40)
  // Outside HUD overlay (150, 100) must be CYAN from the StreamingSurface.
  let bg_off = (100 * 200 + 150) * 4
  assert_true(cap.pixels[bg_off + 0].to_int() < 40)
  assert_true(cap.pixels[bg_off + 2].to_int() > 220)
  win.close()
  @engine_core.clear_streaming_surfaces()
}

///|
test "NativeWindow forwards pointer buttons, modifiers, KeyUp, and global on_key" {
  @ui_protocol.reset_bridge()
  let app = @engine_core.HeadlessApp::new(width=300, height=200)
  let root = @ui_protocol.NodeId::new(1U)
  app.apply_command(
    @ui_protocol.Command::CreateNode(
      id=root,
      kind=@ui_protocol.NodeKind::Box,
      flags=b'\x00',
      component_slot_id=0U,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }),
  )
  let clicks : Ref[Int32] = Ref(0)
  let last_btn : Ref[Byte] = Ref(b'\xFF')
  let last_mod : Ref[Byte] = Ref(b'\x00')
  let last_up_key : Ref[UInt32] = Ref(0U)
  let h_click = @ui_protocol.register_handler(fn(_) {
    clicks.val = clicks.val + 1
  })
  let h_down = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Pointer(button~, modifiers~, ..) => {
        last_btn.val = button
        last_mod.val = modifiers
      }
      _ => ()
    }
  })
  let h_keyup = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyUp,
        key_code~,
        ..
      ) => last_up_key.val = key_code
      _ => ()
    }
  })
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=root,
      kind=@ui_protocol.EventKind::Click,
      handler_id=h_click,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=root,
      kind=@ui_protocol.EventKind::PointerDown,
      handler_id=h_down,
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=root,
      kind=@ui_protocol.EventKind::KeyUp,
      handler_id=h_keyup,
    ),
  )
  app.advance()

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="Input Plumbing",
      width=300,
      height=200,
      headless=true,
    ),
  )
  // Right-click should report button=2 + ALT modifier and NOT trigger Click fallback.
  win.inject_event(
    @platform_window.WindowEvent::PointerDown(
      x=50.0,
      y=50.0,
      button=b'\x02',
      modifiers=@ui_protocol.KEY_MOD_ALT,
    ),
  )
  win.inject_event(
    @platform_window.WindowEvent::KeyUp(key_code=18U, modifiers=b'\x00'),
  )
  assert_true(win.pump_frame(app))
  assert_eq(last_btn.val, b'\x02')
  assert_eq(last_mod.val, @ui_protocol.KEY_MOD_ALT)
  assert_eq(clicks.val, 0)
  assert_eq(last_up_key.val, 18U)

  // Verify global on_key hook in run_loop receives both KeyDown (true) and KeyUp (false).
  let seen_keys : Array[(UInt32, Bool)] = []
  win.inject_event(
    @platform_window.WindowEvent::KeyDown(key_code=87U, modifiers=b'\x00'),
  )
  win.inject_event(
    @platform_window.WindowEvent::KeyUp(key_code=87U, modifiers=b'\x00'),
  )
  win.inject_event(@platform_window.WindowEvent::Close)
  win.run_loop(app, idle_wait_ms=1, on_key=fn(code, _mods, is_down) {
    seen_keys.push((code, is_down))
    true
  })
  assert_eq(seen_keys, [(87U, true), (87U, false)])
  win.close()
}

///|
test "WindowFrameStyle, system_accent_color, FocusChanged, and render_frameless_png_bytes" {
  let accent = @platform_window.system_accent_color()
  assert_eq(accent.a, b'\xFF')

  let cfg = @platform_window.WindowConfig::default(
    title="Frameless Chrome",
    width=120,
    height=80,
    headless=true,
    title_bar_style=@platform_window.TitleBarStyle::Hidden,
  )
  assert_eq(cfg.window_frame, @platform_window.WindowFrameStyle::System)

  let win = @platform_window.NativeWindow::create(config=cfg)
  assert_true(win.is_focused())

  // FocusChanged event inject/poll round-trip
  win.inject_event(@platform_window.WindowEvent::FocusChanged(focused=false))
  assert_eq(
    win.poll_event(),
    Some(@platform_window.WindowEvent::FocusChanged(focused=false)),
  )
  win.inject_event(@platform_window.WindowEvent::FocusChanged(focused=true))
  assert_eq(
    win.poll_event(),
    Some(@platform_window.WindowEvent::FocusChanged(focused=true)),
  )

  // Runtime switching between None, Custom, and System
  win.set_window_frame(@platform_window.WindowFrameStyle::None)
  win.set_window_frame(
    @platform_window.WindowFrameStyle::Custom(
      radius=12.0,
      focused_border=@ui_protocol.Color::hex(0x22C55EU),
      unfocused_border=@ui_protocol.Color::hex(0x334155U),
    ),
  )
  win.set_window_frame(@platform_window.WindowFrameStyle::System)

  // Offscreen PNG capture helper: None vs System(focused) vs System(unfocused) vs Custom
  let app = @engine_core.HeadlessApp::new(width=80, height=60)
  app.advance()
  let bg = @ui_protocol.Color::hex(0x0F172AU)
  let png_none = @platform_window.render_frameless_png_bytes(
    app,
    bg~,
    frame=@platform_window.WindowFrameStyle::None,
  )
  let png_sys_focused = @platform_window.render_frameless_png_bytes(
    app,
    bg~,
    frame=@platform_window.WindowFrameStyle::System,
    focused=true,
  )
  let png_sys_unfocused = @platform_window.render_frameless_png_bytes(
    app,
    bg~,
    frame=@platform_window.WindowFrameStyle::System,
    focused=false,
  )
  let png_custom = @platform_window.render_frameless_png_bytes(
    app,
    bg~,
    frame=@platform_window.WindowFrameStyle::Custom(
      radius=10.0,
      focused_border=@ui_protocol.Color::hex(0xF97316U),
      unfocused_border=@ui_protocol.Color::hex(0x475569U),
    ),
    focused=true,
  )
  assert_eq(png_none, app.render_png_bytes(bg~))
  assert_eq(png_sys_focused[0], b'\x89')
  assert_eq(png_sys_focused[1], b'P')
  assert_eq(png_sys_focused[2], b'N')
  assert_eq(png_sys_focused[3], b'G')
  assert_true(png_sys_focused != png_none)
  assert_true(png_sys_unfocused != png_none)
  assert_true(png_custom != png_none)
  win.close()
}

///|
test "NativeWindow routes OS FileDragOver, FileDragLeave, and FileDrop events to dropzone handlers" {
  let app = @engine_core.HeadlessApp::new(width=320, height=200)
  let root = @ui_protocol.NodeId::new(1U)
  let dropzone = @ui_protocol.NodeId::new(2U)

  for id in [root, dropzone] {
    app.apply_command(
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Box,
        flags=b'\x00',
        component_slot_id=0U,
      ),
    )
  }
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=root, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
      padding: Some(@ui_protocol.Edge::all(16.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::SetLayoutStyle(id=dropzone, style={
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(200.0)),
      height: Some(@ui_protocol.Size::Px(100.0)),
    }),
  )
  app.apply_command(
    @ui_protocol.Command::InsertChild(parent=root, child=dropzone, index=-1),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=dropzone,
      kind=@ui_protocol.EventKind::PointerEnter,
      handler_id=@ui_protocol.HandlerId::new(10U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=dropzone,
      kind=@ui_protocol.EventKind::PointerLeave,
      handler_id=@ui_protocol.HandlerId::new(11U),
    ),
  )
  app.apply_command(
    @ui_protocol.Command::BindEvent(
      id=dropzone,
      kind=@ui_protocol.EventKind::FileDrop,
      handler_id=@ui_protocol.HandlerId::new(12U),
    ),
  )

  let hover_state : Ref[Bool] = Ref(false)
  let dropped_files : Array[String] = []
  app.set_event_dispatcher(fn(hid, evt) {
    if hid.value == 10U {
      hover_state.val = true
    } else if hid.value == 11U {
      hover_state.val = false
    } else if hid.value == 12U {
      match evt {
        @ui_protocol.EventFrame::FileDrop(paths~, ..) =>
          for p in paths {
            dropped_files.push(p)
          }
        _ => ()
      }
    }
  })

  let win = @platform_window.NativeWindow::create(
    config=@platform_window.WindowConfig::default(
      title="DnD Test",
      width=320,
      height=200,
      headless=true,
    ),
  )
  assert_true(win.pump_frame(app))

  // Verify inject/poll round-trip for all 3 OS drag-and-drop events.
  win.inject_event(@platform_window.WindowEvent::FileDragOver(x=60.0, y=50.0))
  assert_eq(
    win.poll_event(),
    Some(@platform_window.WindowEvent::FileDragOver(x=60.0, y=50.0)),
  )
  win.inject_event(@platform_window.WindowEvent::FileDragLeave)
  assert_eq(win.poll_event(), Some(@platform_window.WindowEvent::FileDragLeave))
  win.inject_event(
    @platform_window.WindowEvent::FileDrop(
      paths=["C:\\temp\\report.pdf", "C:\\temp\\封面.png"],
      x=60.0,
      y=50.0,
    ),
  )
  assert_eq(
    win.poll_event(),
    Some(
      @platform_window.WindowEvent::FileDrop(
        paths=["C:\\temp\\report.pdf", "C:\\temp\\封面.png"],
        x=60.0,
        y=50.0,
      ),
    ),
  )

  // Verify end-to-end pump_frame hover feedback + hit-tested FileDrop dispatch.
  win.inject_event(@platform_window.WindowEvent::FileDragOver(x=60.0, y=50.0))
  assert_true(win.pump_frame(app))
  assert_eq(hover_state.val, true)

  win.inject_event(@platform_window.WindowEvent::FileDragLeave)
  assert_true(win.pump_frame(app))
  assert_eq(hover_state.val, false)

  win.inject_event(
    @platform_window.WindowEvent::FileDrop(
      paths=["C:\\docs\\spec.md", "C:\\docs\\diagram.svg"],
      x=60.0,
      y=50.0,
    ),
  )
  assert_true(win.pump_frame(app))
  assert_eq(dropped_files, ["C:\\docs\\spec.md", "C:\\docs\\diagram.svg"])
  win.close()
}
