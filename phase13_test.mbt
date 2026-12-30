///|
#derive(Eq)
priv struct Phase13AppSettings {
  dark_mode : Bool
  endpoint : String
}

///|
fn setup_phase13_headless(
  width~ : Int32 = 400,
  height~ : Int32 = 300,
) -> @engine_core.HeadlessApp {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let app = @engine_core.HeadlessApp::new(width~, height~)
  @ui_protocol.set_direct_sink(fn(cmd) { app.apply_command(cmd) })
  app
}

///|
test "Phase 13 E2E: Signal::lens binds directly to ui_widgets switch_toggle and text_input" {
  let app = setup_phase13_headless()
  let settings = @ui_reactive.use_signal(Phase13AppSettings::{
    dark_mode: false,
    endpoint: "https://api.local",
  })
  let dark_sig = settings.lens(get=fn(s) { s.dark_mode }, set=fn(s, next) {
    { ..s, dark_mode: next, }
  })
  let endpoint_sig = settings.lens(get=fn(s) { s.endpoint }, set=fn(s, next) {
    { ..s, endpoint: next, }
  })
  let _ = @ui_dsl.column(gap=8.0, children=[
    @ui_widgets.switch_toggle(dark_sig, label="Dark", test_id="p13-dark"),
    @ui_widgets.text_input(endpoint_sig, test_id="p13-endpoint"),
  ])
  app.advance(ms=16.0)
  // Click the switch toggle -> updates parent struct's `dark_mode` field via lens!
  let dispatcher = @kaguya.AutomationDispatcher::new(app)
  assert_true(
    dispatcher.act(
      @kaguya.AutomationTarget::TestId("p13-dark"),
      @kaguya.AutomationAct::Press,
    ).ok,
  )
  app.advance(ms=16.0)
  assert_eq(settings.peek().dark_mode, true)
  assert_eq(settings.peek().endpoint, "https://api.local")
  // Mutating sibling lens preserves `dark_mode`
  endpoint_sig.set("https://api.prod")
  assert_eq(settings.peek().dark_mode, true)
  assert_eq(settings.peek().endpoint, "https://api.prod")
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 13 E2E: on_mounted, next_frame cancellation, and use_node_rect LayoutChanged" {
  let app = setup_phase13_headless(width=500, height=300)
  let mounted_log : Array[String] = []
  let box_w = @ui_reactive.use_signal((120.0 : Float))
  let rect_ref : Ref[@ui_reactive.ReadonlySignal[@ui_dsl.NodeRect]?] = Ref(None)
  let (_, root_scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.on_mounted(fn() { mounted_log.push("root-mounted") })
    let (_, short_scope) = @ui_reactive.with_scope(fn() {
      @ui_dsl.on_mounted(fn() { mounted_log.push("should-cancel") })
    })
    // Disposed before first layout -> must NOT execute!
    short_scope.dispose()
    let anchor = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.layout_dyn(fn() {
          {
            ..@ui_protocol.LayoutStyle::empty(),
            width: Some(@ui_protocol.Size::Px(box_w.get())),
            height: Some(@ui_protocol.Size::Px(48.0)),
          }
        }),
      ]),
      test_id="p13-anchor",
      children=[@ui_dsl.text("Anchor")],
    )
    rect_ref.val = Some(@ui_dsl.use_node_rect(anchor))
    @ui_dsl.column(children=[anchor])
  })
  // Before layout: on_mounted has not run yet
  assert_eq(mounted_log.length(), 0)
  // First frame layout triggers LayoutChanged + on_mounted
  app.advance(ms=16.0)
  assert_eq(mounted_log, ["root-mounted"])
  let rect_sig = rect_ref.val.unwrap()
  assert_eq(rect_sig.peek().width, (120.0 : Float))
  assert_eq(rect_sig.peek().height, (48.0 : Float))

  // Resizing anchor updates ReadonlySignal[NodeRect] via LayoutChanged
  box_w.set(240.0)
  app.advance(ms=16.0)
  assert_eq(rect_sig.peek().width, (240.0 : Float))
  root_scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 13 E2E: show exit_transition defers removal and cleans up with 0 DisposedDepended" {
  let app = setup_phase13_headless()
  let prev_diag = @ui_reactive.is_diagnostics_enabled()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()
  let visible = @ui_reactive.use_signal(true)
  let cleaned = Ref(false)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_dsl.show(
        fn() { visible.get() },
        exit_transition=@ui_protocol.Transition::Tween(
          duration_ms=100.0,
          easing=@ui_protocol.Easing::Linear,
        ),
        fn() {
          @ui_reactive.on_cleanup(fn() { cleaned.val = true })
          @ui_dsl.column(test_id="p13-exiting-card", children=[
            @ui_dsl.text("Farewell"),
          ])
        },
      ),
    ])
  })
  app.advance(ms=16.0)
  assert_true(app.arena().node_id_by_test_id("p13-exiting-card") is Some(_))
  // Hide branch -> exiting transition starts, node stays mounted mid-animation!
  visible.set(false)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  app.advance(ms=50.0)
  assert_eq(cleaned.val, false)
  assert_true(app.arena().node_id_by_test_id("p13-exiting-card") is Some(_))
  // Advance past 100ms -> node removed, scope disposed, finish_scope_exit completes cleanly
  app.advance(ms=60.0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)
  assert_eq(cleaned.val, true)
  assert_true(app.arena().node_id_by_test_id("p13-exiting-card") is None)
  let diags = @ui_reactive.take_diagnostics()
  let mut disposed_dep_count = 0
  for d in diags {
    if d is @ui_reactive.ReactiveDiagnostic::DisposedDepended(..) {
      disposed_dep_count = disposed_dep_count + 1
    }
  }
  assert_eq(disposed_dep_count, 0)
  scope.dispose()
  @ui_reactive.set_diagnostics_enabled(prev_diag)
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 13 E2E: keep_alive hides via DisplayMode::None, pauses effects, preserves scroll_y, fires hooks" {
  let app = setup_phase13_headless(width=400, height=200)
  let active_tab = @ui_reactive.use_signal(true)
  let tick = @ui_reactive.use_signal(0)
  let bg_runs = Ref(0)
  let hooks_log : Array[String] = []
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_dsl.keep_alive(fn() { active_tab.get() }, fn() {
        @ui_dsl.on_activated(fn() { hooks_log.push("activated") })
        @ui_dsl.on_deactivated(fn() { hooks_log.push("deactivated") })
        let _ = @ui_reactive.use_effect(fn() {
          let _ = tick.get()
          bg_runs.val = bg_runs.val + 1
        })
        let rows : Array[@ui_dsl.Node] = []
        for i in 0..<20 {
          rows.push(@ui_dsl.text("Row \{i}", size=16.0))
        }
        @ui_dsl.scroll_container(
          width=@ui_protocol.Size::Px(300.0),
          height=@ui_protocol.Size::Px(100.0),
          test_id="p13-ka-scroll",
          children=rows,
        )
      }),
    ])
  })
  app.advance(ms=16.0)
  assert_eq(bg_runs.val, 1)
  // Scroll the keep-alive scroll container down
  let scroll_id = app.arena().node_id_by_test_id("p13-ka-scroll").unwrap()
  let _ = app.arena().set_scroll_offset(scroll_id, 0.0, 125.0)
  assert_eq(
    app.arena().scroll_offset(scroll_id),
    ((0.0 : Float), (125.0 : Float)),
  )

  // Deactivate tab: DisplayMode::None hides from display list, pauses scope, fires on_deactivated
  active_tab.set(false)
  app.advance(ms=16.0)
  assert_eq(hooks_log, ["deactivated"])
  let dl_hidden = app.arena().build_display_list(400.0, 200.0)
  // No text ops should be emitted while DisplayMode::None
  let mut text_ops = 0
  for op in dl_hidden {
    if op is @engine_core.DisplayOp::DrawText(..) {
      text_ops = text_ops + 1
    }
  }
  assert_eq(text_ops, 0)
  // Upstream ticks while hidden MUST run 0 effects
  tick.set(1)
  tick.set(2)
  tick.set(3)
  assert_eq(bg_runs.val, 1)

  // Reactivate tab: restores display, batch-flushes dirty effect once, preserves scroll_y, fires on_activated
  active_tab.set(true)
  app.advance(ms=16.0)
  assert_eq(hooks_log, ["deactivated", "activated"])
  assert_eq(bg_runs.val, 2)
  assert_eq(
    app.arena().scroll_offset(scroll_id),
    ((0.0 : Float), (125.0 : Float)),
  )
  let dl_restored = app.arena().build_display_list(400.0, 200.0)
  let mut restored_text_ops = 0
  for op in dl_restored {
    if op is @engine_core.DisplayOp::DrawText(..) {
      restored_text_ops = restored_text_ops + 1
    }
  }
  assert_true(restored_text_ops > 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 13 E2E: on_hmr_restore fires only on hot_swap_component, not initial mount" {
  let app = setup_phase13_headless()
  let restore_calls = Ref(0)
  let _ = @ui_dsl.column(children=[
    @ui_dsl.component("p13_hmr_card", fn() {
      @ui_dsl.on_hmr_restore(fn() { restore_calls.val = restore_calls.val + 1 })
      @ui_dsl.text("v1")
    }),
  ])
  app.advance(ms=16.0)
  assert_eq(restore_calls.val, 0)
  let swapped = @ui_dsl.hot_swap_component("p13_hmr_card", fn() {
    @ui_dsl.on_hmr_restore(fn() { restore_calls.val = restore_calls.val + 1 })
    @ui_dsl.text("v2")
  })
  assert_eq(swapped, 1)
  assert_eq(restore_calls.val, 1)
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 13 E2E: resource_boundary coordinates Loading/Failed/Retry/Ready without unmounting child" {
  let app = setup_phase13_headless()
  let status_sig = @ui_reactive.use_signal(@ui_dsl.ResourceStatus::Loading)
  let child_mounts = Ref(0)
  let retry_fn_ref : Ref[(() -> Unit)?] = Ref(None)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_dsl.resource_boundary(
        loading=fn() {
          @ui_dsl.text("Loading skeleton...", test_id="p13-loading")
        },
        error=fn(msg, retry) {
          retry_fn_ref.val = Some(retry)
          @ui_dsl.text("Error: \{msg}", test_id="p13-error")
        },
        fn() {
          child_mounts.val = child_mounts.val + 1
          @ui_dsl.register_boundary_resource(fn() { status_sig.get() }, retry=fn() {
            status_sig.set(@ui_dsl.ResourceStatus::Ready)
          })
          @ui_dsl.text("Loaded Content", test_id="p13-content")
        },
      ),
    ])
  })
  app.advance(ms=16.0)
  assert_eq(child_mounts.val, 1)
  assert_true(app.arena().node_id_by_test_id("p13-loading") is Some(_))

  // Transition to Failed
  status_sig.set(@ui_dsl.ResourceStatus::Failed("network timeout"))
  app.advance(ms=16.0)
  assert_true(app.arena().node_id_by_test_id("p13-error") is Some(_))
  assert_eq(child_mounts.val, 1)

  // Invoke retry -> transitions to Ready, child stays mounted once
  retry_fn_ref.val.unwrap()()
  app.advance(ms=16.0)
  assert_true(app.arena().node_id_by_test_id("p13-error") is None)
  assert_true(app.arena().node_id_by_test_id("p13-loading") is None)
  assert_true(app.arena().node_id_by_test_id("p13-content") is Some(_))
  assert_eq(child_mounts.val, 1)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 13 E2E: ui_protocol async task hooks wire directly to HeadlessApp::pending_tasks" {
  let app = setup_phase13_headless()
  assert_eq(app.pending_tasks(), 0)
  @ui_protocol.begin_async_task()
  @ui_protocol.begin_async_task()
  assert_eq(app.pending_tasks(), 2)
  @ui_protocol.end_async_task()
  assert_eq(app.pending_tasks(), 1)
  @ui_protocol.end_async_task()
  assert_eq(app.pending_tasks(), 0)
  @ui_protocol.clear_direct_sink()
}
