///|
test "LoadingBarController lifecycle: start, update, finish, error, reset, and generation restarts" {
  let ctrl = @ui_widgets.LoadingBarController::new()
  assert_eq(ctrl.status_peek(), @ui_widgets.LoadingBarStatus::Idle)
  assert_eq(ctrl.progress_peek(), (0.0 : Float))
  assert_eq(ctrl.is_visible_peek(), false)
  assert_eq(ctrl.generation.peek(), 0)

  // start() transitions to Loading, progress=0.8, visible=true, increments generation
  ctrl.start()
  assert_eq(ctrl.status_peek(), @ui_widgets.LoadingBarStatus::Loading)
  assert_eq(ctrl.progress_peek(), (0.8 : Float))
  assert_eq(ctrl.is_visible_peek(), true)
  assert_eq(ctrl.generation.peek(), 1)

  // Manual update() clamps 0..100 to 0.0..1.0 without bumping start generation
  ctrl.update(45.0)
  assert_eq(ctrl.status_peek(), @ui_widgets.LoadingBarStatus::Loading)
  assert_eq(ctrl.progress_peek(), (0.45 : Float))
  assert_eq(ctrl.generation.peek(), 1)

  ctrl.update(150.0)
  assert_eq(ctrl.progress_peek(), (1.0 : Float))
  ctrl.update(-20.0)
  assert_eq(ctrl.progress_peek(), (0.0 : Float))

  // finish() sets Finishing, progress=1.0, visible=false
  ctrl.finish()
  assert_eq(ctrl.status_peek(), @ui_widgets.LoadingBarStatus::Finishing)
  assert_eq(ctrl.progress_peek(), (1.0 : Float))
  assert_eq(ctrl.is_visible_peek(), false)

  // Rapid re-start() bumps generation cleanly
  ctrl.start()
  assert_eq(ctrl.status_peek(), @ui_widgets.LoadingBarStatus::Loading)
  assert_eq(ctrl.progress_peek(), (0.8 : Float))
  assert_eq(ctrl.is_visible_peek(), true)
  assert_eq(ctrl.generation.peek(), 2)

  // error() sets Error, progress=1.0, visible=false
  ctrl.error()
  assert_eq(ctrl.status_peek(), @ui_widgets.LoadingBarStatus::Error)
  assert_eq(ctrl.progress_peek(), (1.0 : Float))
  assert_eq(ctrl.is_visible_peek(), false)

  // reset() immediately returns to Idle / 0% / hidden
  ctrl.reset()
  assert_eq(ctrl.status_peek(), @ui_widgets.LoadingBarStatus::Idle)
  assert_eq(ctrl.progress_peek(), (0.0 : Float))
  assert_eq(ctrl.is_visible_peek(), false)

  // Reactive status() tracks updates inside effects
  let seen : Array[@ui_widgets.LoadingBarStatus] = []
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_reactive.use_effect(fn() { seen.push(ctrl.status()) })
  })
  ctrl.start()
  ctrl.finish()
  assert_eq(seen, [
    @ui_widgets.LoadingBarStatus::Idle,
    @ui_widgets.LoadingBarStatus::Loading,
    @ui_widgets.LoadingBarStatus::Finishing,
  ])
  scope.dispose()
}

///|
test "provide_loading_bar and use_loading_bar context propagation" {
  assert_true(@ui_widgets.use_loading_bar() is None)
  let ctrl = @ui_widgets.LoadingBarController::new()
  let resolved = @ui_widgets.provide_loading_bar(ctrl, fn() {
    match @ui_widgets.use_loading_bar() {
      Some(found) => {
        found.start()
        true
      }
      None => false
    }
  })
  assert_eq(resolved, true)
  assert_eq(ctrl.status_peek(), @ui_widgets.LoadingBarStatus::Loading)
  assert_true(@ui_widgets.use_loading_bar() is None)
}

///|
test "loading_bar_host global fixed mode drives 120Hz transitions, colors, semantics, and pointer pass-through" {
  @ui_protocol.reset_bridge()
  let commands : Array[@ui_protocol.Command] = []
  @ui_protocol.set_direct_sink(fn(cmd) { commands.push(cmd) })

  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())
  let ctrl = @ui_widgets.LoadingBarController::new()
  let (host_node, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.provide_theme(theme, fn() {
      @ui_widgets.loading_bar_host(
        ctrl,
        fixed=true,
        height=3.0,
        top_offset=4.0,
        z_index=980,
        test_id="global-loading-bar",
      )
    })
  })

  // Verify fixed layout, pointer_events_none, clip_overflow, and ProgressBar semantics on mount
  let mut saw_fixed = false
  let mut saw_pe_none = false
  let mut saw_progress_role = false
  for cmd in commands {
    match cmd {
      @ui_protocol.Command::SetLayoutStyle(id~, style~) if id == host_node.id() =>
        if style.position == Some(@ui_protocol.PositionMode::Fixed) &&
          style.top == Some((4.0 : Float)) &&
          style.left == Some((0.0 : Float)) &&
          style.right == Some((0.0 : Float)) &&
          style.z_index == Some(980) {
          saw_fixed = true
        }
      @ui_protocol.Command::SetVisualStyle(id~, style~) if id == host_node.id() =>
        if style.pointer_events_none == Some(true) &&
          style.clip_overflow == Some(true) {
          saw_pe_none = true
        }
      @ui_protocol.Command::SetSemantics(id~, props~) if id == host_node.id() =>
        if props.role == Some(@ui_protocol.A11yRole::ProgressBar) {
          saw_progress_role = true
        }
      _ => ()
    }
  }
  assert_eq(saw_fixed, true)
  assert_eq(saw_pe_none, true)
  assert_eq(saw_progress_role, true)

  // start() emits slow 2400ms EaseOut progress ramp and makes host opacity=1.0
  commands.clear()
  ctrl.start()
  let mut saw_2400_ramp = false
  let mut saw_visible_opacity = false
  for cmd in commands {
    match cmd {
      @ui_protocol.Command::SetTransition(transition~, ..) =>
        if transition ==
          @ui_protocol.Transition::Tween(
            duration_ms=2400.0,
            easing=@ui_protocol.Easing::EaseOut,
          ) {
          saw_2400_ramp = true
        }
      @ui_protocol.Command::SetVisualStyle(id~, style~) if id == host_node.id() =>
        if style.opacity == Some((1.0 : Float)) {
          saw_visible_opacity = true
        }
      _ => ()
    }
  }
  assert_eq(saw_2400_ramp, true)
  assert_eq(saw_visible_opacity, true)

  // update(50.0) smoothly retargets without resetting to 0% (no Instant transition on fill)
  commands.clear()
  ctrl.update(50.0)
  let mut saw_instant_on_update = false
  let mut saw_220_retarget = false
  for cmd in commands {
    if cmd is @ui_protocol.Command::SetTransition(transition~, ..) {
      if transition == @ui_protocol.Transition::Instant {
        saw_instant_on_update = true
      } else if transition ==
        @ui_protocol.Transition::Tween(
          duration_ms=220.0,
          easing=@ui_protocol.Easing::EaseOut,
        ) {
        saw_220_retarget = true
      }
    }
  }
  assert_eq(saw_instant_on_update, false)
  assert_eq(saw_220_retarget, true)

  // finish() sweeps to 100% (tx=0.0) in 250ms and fades host opacity to 0.0 with delay
  commands.clear()
  ctrl.finish()
  let mut saw_finish_250 = false
  let mut saw_full_tx = false
  let mut saw_delayed_fade = false
  for cmd in commands {
    match cmd {
      @ui_protocol.Command::SetTransition(transition~, ..) =>
        if transition ==
          @ui_protocol.Transition::Tween(
            duration_ms=250.0,
            easing=@ui_protocol.Easing::EaseOut,
          ) {
          saw_finish_250 = true
        }
      @ui_protocol.Command::SetTransform(transform~, ..) =>
        if transform.tx == (0.0 : Float) {
          saw_full_tx = true
        }
      @ui_protocol.Command::SetVisualStyle(id~, style~) if id == host_node.id() =>
        if style.opacity == Some((0.0 : Float)) &&
          style.transition_delay_ms == Some((220.0 : Float)) {
          saw_delayed_fade = true
        }
      _ => ()
    }
  }
  assert_eq(saw_finish_250, true)
  assert_eq(saw_full_tx, true)
  assert_eq(saw_delayed_fade, true)

  // error() switches fill to theme.danger, emits A11Y_STATE_INVALID, and fades after 360ms hold
  ctrl.start()
  commands.clear()
  ctrl.error()
  let danger_color = theme.peek().danger
  let mut saw_danger_bg = false
  let mut saw_invalid_a11y = false
  let mut saw_error_fade = false
  for cmd in commands {
    match cmd {
      @ui_protocol.Command::SetVisualStyle(id~, style~) => {
        if id != host_node.id() && style.bg_color == Some(danger_color) {
          saw_danger_bg = true
        }
        if id == host_node.id() &&
          style.opacity == Some((0.0 : Float)) &&
          style.transition_delay_ms == Some((360.0 : Float)) {
          saw_error_fade = true
        }
      }
      @ui_protocol.Command::SetSemantics(id~, props~) if id == host_node.id() =>
        if props.state_bits is Some(bits) &&
          (bits & @ui_protocol.A11Y_STATE_INVALID) != 0U {
          saw_invalid_a11y = true
        }
      _ => ()
    }
  }
  assert_eq(saw_danger_bg, true)
  assert_eq(saw_invalid_a11y, true)
  assert_eq(saw_error_fade, true)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "loading_bar_host local mode (fixed=false) and loading_bar_container isolate scoped progress bars" {
  @ui_protocol.reset_bridge()
  let commands : Array[@ui_protocol.Command] = []
  @ui_protocol.set_direct_sink(fn(cmd) { commands.push(cmd) })

  let ctrl_a = @ui_widgets.LoadingBarController::new()
  let ctrl_b = @ui_widgets.LoadingBarController::new()
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.loading_bar_container(
      ctrl_a,
      height=3.0,
      test_id="card-a",
      [@ui_dsl.text("Card A")],
    )
    let _ = @ui_widgets.loading_bar_host(
      ctrl_b,
      fixed=false,
      height=2.0,
      test_id="local-bar-b",
    )
  })

  let mut abs_count = 0
  let mut fixed_count = 0
  for cmd in commands {
    if cmd is @ui_protocol.Command::SetLayoutStyle(style~, ..) {
      if style.position == Some(@ui_protocol.PositionMode::Absolute) {
        abs_count += 1
      } else if style.position == Some(@ui_protocol.PositionMode::Fixed) {
        fixed_count += 1
      }
    }
  }
  assert_eq(abs_count, 2)
  assert_eq(fixed_count, 0)

  // Controllers operate completely independently
  ctrl_a.start()
  assert_eq(ctrl_a.status_peek(), @ui_widgets.LoadingBarStatus::Loading)
  assert_eq(ctrl_b.status_peek(), @ui_widgets.LoadingBarStatus::Idle)

  ctrl_b.error()
  assert_eq(ctrl_a.status_peek(), @ui_widgets.LoadingBarStatus::Loading)
  assert_eq(ctrl_b.status_peek(), @ui_widgets.LoadingBarStatus::Error)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "loading_bar error() directly from Idle plays full-width red breath pulse and releases frame timer" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let commands : Array[@ui_protocol.Command] = []
  @ui_protocol.set_direct_sink(fn(cmd) { commands.push(cmd) })

  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())
  let ctrl = @ui_widgets.LoadingBarController::new()
  let (host_node, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.provide_theme(theme, fn() {
      @ui_widgets.loading_bar_host(ctrl, fixed=true, test_id="idle-err-bar")
    })
  })
  assert_eq(@ui_protocol.has_active_frame_timers(), false)

  // Calling error() directly from Idle (before start()) must immediately snap fill to
  // full width (tx=0.0) in theme.danger and breathe host opacity 0 -> 1.0 (NOT overwritten by 0.0).
  commands.clear()
  ctrl.error()
  assert_eq(ctrl.status_peek(), @ui_widgets.LoadingBarStatus::Error)
  assert_eq(@ui_protocol.has_active_frame_timers(), true)

  let danger = theme.peek().danger
  let mut saw_danger = false
  let mut saw_full_width = false
  let mut last_host_opacity : Float? = None
  for cmd in commands {
    match cmd {
      @ui_protocol.Command::SetVisualStyle(id~, style~) => {
        if id != host_node.id() && style.bg_color == Some(danger) {
          saw_danger = true
        }
        if id == host_node.id() && style.opacity is Some(op) {
          last_host_opacity = Some(op)
        }
      }
      @ui_protocol.Command::SetTransform(id~, transform~) if id !=
        host_node.id() =>
        if transform.tx == (0.0 : Float) {
          saw_full_width = true
        }
      _ => ()
    }
  }
  assert_eq(saw_danger, true)
  assert_eq(saw_full_width, true)
  // During breath-in + peak hold, host target opacity is 1.0 (visible!).
  assert_eq(last_host_opacity, Some((1.0 : Float)))

  // Stepping halfway (200ms < 340ms): still holding peak visibility, timer still active.
  commands.clear()
  let _ = @ui_dsl.dispatch_frame_step_listeners(200.0)
  assert_eq(@ui_protocol.has_active_frame_timers(), true)

  // Stepping past 340ms total: releases frame timer and smoothly fades host opacity to 0.0.
  commands.clear()
  let _ = @ui_dsl.dispatch_frame_step_listeners(200.0)
  assert_eq(@ui_protocol.has_active_frame_timers(), false)
  let mut faded_to_zero = false
  for cmd in commands {
    if cmd is @ui_protocol.Command::SetVisualStyle(id~, style~) &&
      id == host_node.id() &&
      style.opacity == Some((0.0 : Float)) {
      faded_to_zero = true
    }
  }
  assert_eq(faded_to_zero, true)

  // Calling error() a second time while still in Error status retriggers a fresh breath!
  commands.clear()
  ctrl.error()
  assert_eq(@ui_protocol.has_active_frame_timers(), true)
  // Disposing scope cleanly releases active breath timer (no leak).
  scope.dispose()
  assert_eq(@ui_protocol.has_active_frame_timers(), false)
  @ui_protocol.clear_direct_sink()
}

///|
test "loading_bar_container keeps clip_overflow on rounded outer card and local host omits square clip" {
  @ui_protocol.reset_bridge()
  let commands : Array[@ui_protocol.Command] = []
  @ui_protocol.set_direct_sink(fn(cmd) { commands.push(cmd) })

  let ctrl = @ui_widgets.LoadingBarController::new()
  let (container_node, scope) = @ui_reactive.with_scope(fn() {
    @ui_widgets.loading_bar_container(
      ctrl,
      height=3.0,
      style=@ui_dsl.Style::of([@ui_dsl.radius(12.0)]),
      test_id="rounded-card",
      [@ui_dsl.text("Scoped Content")],
    )
  })

  // Find the local loading_bar_host child id (the node positioned Absolute).
  let mut local_host_id : @ui_protocol.NodeId? = None
  let mut local_host_z : Int32? = None
  for cmd in commands {
    if cmd is @ui_protocol.Command::SetLayoutStyle(id~, style~) &&
      style.position == Some(@ui_protocol.PositionMode::Absolute) {
      local_host_id = Some(id)
      local_host_z = style.z_index
    }
  }
  assert_true(local_host_id is Some(_))
  assert_eq(local_host_z, Some(0))

  // Outer container MUST have both radius=12.0 and clip_overflow=true;
  // local host MUST NOT emit clip_overflow=true (which would override rounded corners).
  let mut container_has_radius = false
  let mut container_has_clip = false
  let mut local_host_has_clip = false
  for cmd in commands {
    if cmd is @ui_protocol.Command::SetVisualStyle(id~, style~) {
      if id == container_node.id() {
        if style.radius == Some((12.0 : Float)) {
          container_has_radius = true
        }
        if style.clip_overflow == Some(true) {
          container_has_clip = true
        }
      } else if Some(id) == local_host_id {
        if style.clip_overflow == Some(true) {
          local_host_has_clip = true
        }
      }
    }
  }
  assert_eq(container_has_radius, true)
  assert_eq(container_has_clip, true)
  assert_eq(local_host_has_clip, false)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
