///|
test "Phase 5 end-to-end showcase: O(delta) theme switch, spring switch, slider, select overlay, accordion, and click-trapping modal" {
  let app = @kaguya.HeadlessApp::new(width=640, height=560)
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @demo_apps.showcase_app()
  })
  let dispatcher = @kaguya.AutomationDispatcher::new(app)
  let session = @kaguya.AutomationSession::new(instance_key="showcase")

  // Initial compact snapshot must include interactive controls across the showcase.
  let snap0 = session.snapshot(dispatcher.tree())
  assert_true(snap0.contains("theme-switch"))
  assert_true(snap0.contains("notify-checkbox"))
  assert_true(snap0.contains("volume-slider"))
  assert_true(snap0.contains("region-select"))
  assert_true(snap0.contains("open-modal-btn"))

  // 1) Reactive Light -> Dark theme switch via spring switch_toggle:
  // capture Light framebuffer first, toggle switch, settle spring animation, verify Dark pixels differ.
  let light_fb = app.render_framebuffer()
  let sw_res = dispatcher.act(
    @kaguya.AutomationTarget::TestId("theme-switch"),
    @kaguya.AutomationAct::Press,
  )
  assert_true(sw_res.ok)
  // Spring track on switch thumb is now running on render thread.
  assert_true(app.active_animation_count() > 0)
  let idle_res = dispatcher.idle(max_frames=180, step_ms=8.333)
  assert_true(idle_res.settled)
  let dark_fb = app.render_framebuffer()
  let theme_diff = @kaguya.diff_framebuffer(light_fb, dark_fb)
  assert_true(theme_diff.different_pixels > 50000)

  // 2) Checkbox toggle & Radio selection via AutomationDispatcher.
  assert_true(
    dispatcher.act(
      @kaguya.AutomationTarget::TestId("notify-checkbox"),
      @kaguya.AutomationAct::Press,
    ).ok,
  )
  let cb_node = dispatcher.tree().find_by_test_id("notify-checkbox").unwrap()
  assert_eq(cb_node.value, "unchecked")

  assert_true(
    dispatcher.act(
      @kaguya.AutomationTarget::TestId("plan-radio-team"),
      @kaguya.AutomationAct::Press,
    ).ok,
  )
  let radio_team = dispatcher.tree().find_by_test_id("plan-radio-team").unwrap()
  assert_true((radio_team.state_bits & @ui_protocol.A11Y_STATE_CHECKED) != 0U)

  // 3) Slider semantic SetValue + keyboard ArrowRight step.
  assert_true(
    dispatcher.act(
      @kaguya.AutomationTarget::TestId("volume-slider"),
      @kaguya.AutomationAct::SetValue(value="75"),
    ).ok,
  )
  app.advance()
  assert_eq(
    dispatcher.tree().find_by_test_id("volume-slider").unwrap().value,
    "75",
  )
  assert_eq(
    dispatcher.tree().find_by_test_id("volume-progress").unwrap().value,
    "75%",
  )
  assert_true(app.press_key(@ui_protocol.KEY_RIGHT))
  app.advance()
  assert_eq(
    dispatcher.tree().find_by_test_id("volume-slider").unwrap().value,
    "80",
  )

  // 4) Select ComboBox: Expand opens Absolute z=200 menu overlapping buttons below; clicking option selects & collapses.
  assert_true(
    dispatcher.act(
      @kaguya.AutomationTarget::TestId("region-select"),
      @kaguya.AutomationAct::Expand,
    ).ok,
  )
  app.advance()
  assert_true(
    dispatcher.tree().find_by_test_id("region-select-menu") is Some(_),
  )
  // Click the 'frankfurt' option at its real screen center (which overlaps controls below!).
  let opt_rect = app.query_rect("region-select-option-frankfurt").unwrap()
  assert_true(
    app.click(
      opt_rect.x + opt_rect.width * (0.5 : Float),
      opt_rect.y + opt_rect.height * (0.5 : Float),
    ),
  )
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_eq(
    dispatcher.tree().find_by_test_id("region-select").unwrap().value,
    "Frankfurt",
  )
  assert_true(dispatcher.tree().find_by_test_id("region-select-menu") is None)

  // 5) Modal Fixed z=500 overlay traps clicks behind it (under-btn must NOT receive clicks while modal is open).
  let under_rect = app.query_rect("under-btn").unwrap()
  let under_cx = under_rect.x + under_rect.width * (0.5 : Float)
  let under_cy = under_rect.y + under_rect.height * (0.5 : Float)
  // Click under-btn while modal is closed -> clicks=1.
  assert_true(app.click(under_cx, under_cy))
  app.advance()
  assert_true(app.dump_tree().contains("clicks=1"))

  // Open modal and wait for FromCursor zoom-in animation to settle at viewport center.
  assert_true(
    dispatcher.act(
      @kaguya.AutomationTarget::TestId("open-modal-btn"),
      @kaguya.AutomationAct::Press,
    ).ok,
  )
  let _ = app.settle(max_frames=180, step_ms=8.333)
  assert_true(dispatcher.tree().find_by_test_id("confirm-modal") is Some(_))

  // Click inside the dialog card: must NOT close modal and must NOT click under-btn.
  let modal_rect = app.query_rect("confirm-modal").unwrap()
  assert_true(
    app.click(
      modal_rect.x + modal_rect.width * (0.5 : Float),
      modal_rect.y + modal_rect.height * (0.5 : Float),
    ),
  )
  app.advance()
  assert_true(dispatcher.tree().find_by_test_id("confirm-modal") is Some(_))
  assert_true(app.dump_tree().contains("clicks=1"))

  // Click at under-btn coordinates while modal is open: intercepted by modal layer, under-btn MUST stay clicks=1!
  assert_true(app.click(under_cx, under_cy))
  app.advance()
  assert_true(app.dump_tree().contains("clicks=1"))

  // Click backdrop scrim outside dialog card (10, 10) -> closes modal cleanly, under-btn still clicks=1!
  if dispatcher.tree().find_by_test_id("confirm-modal") is Some(_) {
    assert_true(app.click(10.0, 10.0))
    app.advance()
  }
  assert_true(dispatcher.tree().find_by_test_id("confirm-modal") is None)
  assert_true(app.dump_tree().contains("clicks=1"))

  // 6) Tabs + Accordion Expand / Collapse.
  assert_true(
    dispatcher.act(
      @kaguya.AutomationTarget::TestId("main-tabs-tab-details"),
      @kaguya.AutomationAct::Press,
    ).ok,
  )
  app.advance()
  assert_true(
    dispatcher.act(
      @kaguya.AutomationTarget::TestId("faq-accordion-header-arch"),
      @kaguya.AutomationAct::Expand,
    ).ok,
  )
  app.advance()
  assert_true(app.dump_tree().contains("Zero-relayout reactive theming"))
  assert_true(
    dispatcher.act(
      @kaguya.AutomationTarget::TestId("faq-accordion-header-arch"),
      @kaguya.AutomationAct::Collapse,
    ).ok,
  )
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_true(!app.dump_tree().contains("Zero-relayout reactive theming"))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 5 reactive ThemeTokens switch is strictly paint-only (0 layout recalculations)" {
  let theme = @kaguya.use_signal(@kaguya.ThemeTokens::light())
  let app = @kaguya.HeadlessApp::new(width=400, height=240)
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @kaguya.provide_theme(theme, fn() {
      @kaguya.card(width=@kaguya.Size::Fill, children=[
        @kaguya.badge("Live", variant=@kaguya.BadgeVariant::Accent),
        @kaguya.divider(),
        @kaguya.button("Save", variant=@kaguya.ButtonVariant::Primary),
      ])
    })
  })

  // Initial mount already laid out; advance one clean idle frame to establish baseline.
  let _ = app.settle()
  app.advance()
  assert_eq(app.stats().nodes_laid_out, 0)

  // Switch Light -> Dark theme: spawns smooth 120Hz bg/border/text color tracks with 0 relayouts & 0 re-shaping!
  theme.set(@kaguya.ThemeTokens::dark())
  assert_true(app.active_animation_count() > 0)
  app.advance(ms=16.666)
  assert_eq(app.stats().nodes_laid_out, 0)
  assert_eq(app.stats().texts_shaped, 0)
  assert_true(app.stats().paint_nodes > 0)
  let frames = app.settle(max_frames=120, step_ms=8.333)
  assert_true(frames > 0)
  assert_eq(app.active_animation_count(), 0)
  assert_eq(app.stats().nodes_laid_out, 0)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 5.5 slider drag with pointer capture tracks outside vertical bounds and overlays run 120Hz enter animations" {
  let app = @kaguya.HeadlessApp::new(width=640, height=560)
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @demo_apps.showcase_app()
  })
  let dispatcher = @kaguya.AutomationDispatcher::new(app)
  let _ = app.settle()

  // 1) Pointer-captured slider drag: thumb center aligns with cursor from 0% to 100%,
  // and dragging cursor 120px below / 80px above track still tracks continuously!
  let sr = app.query_rect("volume-slider").unwrap()
  let cy = sr.y + sr.height * (0.5 : Float)
  let half_thumb : Float = 8.0
  let travel = sr.width - (16.0 : Float)
  assert_true(app.pointer_down(sr.x + half_thumb + travel * (0.20 : Float), cy))
  app.advance()
  assert_eq(
    dispatcher.tree().find_by_test_id("volume-slider").unwrap().value,
    "20",
  )
  // Left edge of thumb center (lx = 8) maps cleanly to 0%, right edge (lx = width - 8) maps to 100%.
  assert_true(app.pointer_move(sr.x + half_thumb, cy + 120.0))
  app.advance()
  assert_eq(
    dispatcher.tree().find_by_test_id("volume-slider").unwrap().value,
    "0",
  )
  assert_true(
    app.pointer_move(sr.x + half_thumb + travel * (0.75 : Float), cy + 120.0),
  )
  app.advance()
  assert_eq(
    dispatcher.tree().find_by_test_id("volume-slider").unwrap().value,
    "75",
  )
  // Move far above the slider track vertically while held -> continues dragging to 100%!
  assert_true(app.pointer_move(sr.x + half_thumb + travel, cy - 80.0))
  app.advance()
  assert_eq(
    dispatcher.tree().find_by_test_id("volume-slider").unwrap().value,
    "100",
  )
  // Release pointer capture; subsequent move must NOT alter slider value.
  assert_true(app.pointer_up(sr.x + half_thumb + travel, cy - 80.0))
  let _ = app.pointer_move(sr.x + half_thumb + travel * (0.10 : Float), cy)
  app.advance()
  assert_eq(
    dispatcher.tree().find_by_test_id("volume-slider").unwrap().value,
    "100",
  )

  // 2) Opening select dropdown spawns 120Hz enter animation tracks and settles cleanly.
  let _ = app.settle()
  assert_true(
    dispatcher.act(
      @kaguya.AutomationTarget::TestId("region-select"),
      @kaguya.AutomationAct::Expand,
    ).ok,
  )
  assert_true(app.active_animation_count() > 0)
  assert_true(dispatcher.idle(max_frames=180, step_ms=8.333).settled)
  assert_true(
    dispatcher.act(
      @kaguya.AutomationTarget::TestId("region-select"),
      @kaguya.AutomationAct::Collapse,
    ).ok,
  )
  let _ = app.settle()

  // 3) Opening modal (FromCursor default) spawns 120Hz zoom-from-cursor tracks AND closing runs reverse exit animation!
  assert_true(
    dispatcher.act(
      @kaguya.AutomationTarget::TestId("open-modal-btn"),
      @kaguya.AutomationAct::Press,
    ).ok,
  )
  let modal_id = dispatcher.tree().find_by_test_id("confirm-modal").unwrap().id
  assert_true(app.active_animation_count() > 0)
  // Initial open transform starts zoomed-down near the click point (sx < 0.5).
  let open_tr0 = app.arena().transform_of(modal_id).unwrap()
  assert_true(open_tr0.sx < (0.5 : Float))
  assert_true(dispatcher.idle(max_frames=180, step_ms=8.333).settled)
  let settled_tr = app.arena().transform_of(modal_id).unwrap()
  assert_eq(settled_tr.sx, (1.0 : Float))

  // Closing via backdrop click immediately hides from hit/A11y AND spawns reverse shrink-to-cursor animation,
  // then unmounts lazily once settled (REQ-KGY-UI-03)!
  assert_true(app.click(10.0, 10.0))
  assert_true(dispatcher.tree().find_by_test_id("confirm-modal") is None)
  assert_true(app.active_animation_count() > 0)
  // Step partway through the exit animation to verify reverse shrink-to-cursor transform
  app.advance(ms=80.0)
  let mid_close_tr = app.arena().transform_of(modal_id).unwrap()
  assert_true(mid_close_tr.sx < (0.85 : Float))
  assert_true(dispatcher.idle(max_frames=180, step_ms=8.333).settled)
  // After exit finishes, lazy modal subtree is cleanly unmounted (0 lingering nodes)
  assert_true(app.arena().transform_of(modal_id) is None)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 5.5 ModalAnimation::FromCenter zooms from center and reverses smoothly on close" {
  let open = @kaguya.use_signal(false)
  let app = @kaguya.HeadlessApp::new(width=640, height=480)
  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @kaguya.column(width=@kaguya.Size::Fill, height=@kaguya.Size::Fill, children=[
      @kaguya.modal(
        open,
        title="Center Modal",
        animation=@kaguya.ModalAnimation::FromCenter,
        test_id="center-modal",
      ),
    ])
  })
  let dispatcher = @kaguya.AutomationDispatcher::new(app)
  assert_true(dispatcher.tree().find_by_test_id("center-modal") is None)

  open.set(true)
  let modal_id = dispatcher.tree().find_by_test_id("center-modal").unwrap().id
  let start_tr = app.arena().transform_of(modal_id).unwrap()
  // FromCenter starts centered horizontally (tx == 0) with gentle zoom (sx == 0.84).
  assert_eq(start_tr.tx, (0.0 : Float))
  assert_true(start_tr.sx > (0.8 : Float) && start_tr.sx < (0.9 : Float))
  assert_true(app.active_animation_count() > 0)
  let _ = app.settle(max_frames=180, step_ms=8.333)
  assert_eq(app.arena().transform_of(modal_id).unwrap().sx, (1.0 : Float))

  open.set(false)
  assert_true(dispatcher.tree().find_by_test_id("center-modal") is None)
  assert_true(app.active_animation_count() > 0)
  app.advance(ms=80.0)
  let mid_tr = app.arena().transform_of(modal_id).unwrap()
  assert_eq(mid_tr.tx, (0.0 : Float))
  assert_true(mid_tr.sx < (0.98 : Float))
  let _ = app.settle(max_frames=180, step_ms=8.333)
  assert_true(app.arena().transform_of(modal_id) is None)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
