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
    @platform_window.WindowEvent::PointerDown(x=40.0, y=25.0, modifiers=b'\x00'),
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

  // On Windows and Linux, native anti-aliased glyph rasterizer produces non-empty grayscale coverage
  // for CJK & Latin and populates engine_core's in-memory glyph cache (0 re-rasterization on hits).
  if backend == "win32-gdi-imm32" || backend == "linux-x11-freetype" {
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
        @ui_dsl.text_dyn(fn() { label.get() }, test_id=Some("rw-label")),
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
