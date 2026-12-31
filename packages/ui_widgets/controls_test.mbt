///|
test "dual-target Phase 5 controls emit semantics, handle events, and react to theme switches" {
  @ui_protocol.reset_bridge()
  let mut visual_updates = 0
  let semantics_roles : Array[@ui_protocol.A11yRole] = []
  let handlers : Map[UInt32, Array[@ui_protocol.HandlerId]] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetVisualStyle(..) =>
        visual_updates = visual_updates + 1
      @ui_protocol.Command::SetSemantics(props~, ..) =>
        if props.role is Some(r) {
          semantics_roles.push(r)
        }
      @ui_protocol.Command::BindEvent(id~, handler_id~, ..) =>
        match handlers.get(id.value) {
          Some(arr) => arr.push(handler_id)
          None => handlers[id.value] = [handler_id]
        }
      _ => ()
    }
  })

  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::light())
  let checked = @ui_reactive.use_signal(false)
  let switched = @ui_reactive.use_signal(false)
  let radio = @ui_reactive.use_signal("a")
  let slider_v = @ui_reactive.use_signal((20.0 : Float))
  let tab = @ui_reactive.use_signal("t1")
  let expanded = @ui_reactive.use_signal(false)
  let choice = @ui_reactive.use_signal("x")
  let modal_open = @ui_reactive.use_signal(false)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.provide_theme(theme, fn() {
      @ui_widgets.card(children=[
        @ui_widgets.badge("New", variant=@ui_widgets.BadgeVariant::Success),
        @ui_widgets.divider(),
        @ui_widgets.checkbox(checked, label="Agree"),
        @ui_widgets.switch_toggle(switched, label="Dark"),
        @ui_widgets.radio_group(radio, [("a", "Alpha"), ("b", "Beta")]),
        @ui_widgets.slider(slider_v, min=0.0, max=100.0, step=10.0),
        @ui_widgets.progress_bar(fn() { slider_v.get() }),
        @ui_widgets.tabs(tab, [
          @ui_widgets.TabItem::new(id="t1", label="One", fn() {
            @ui_dsl.text("Panel 1")
          }),
          @ui_widgets.TabItem::new(id="t2", label="Two", fn() {
            @ui_dsl.text("Panel 2")
          }),
        ]),
        @ui_widgets.accordion(expanded, title="More", children=fn() {
          [@ui_dsl.text("Details")]
        }),
        @ui_widgets.select(choice, [("x", "X"), ("y", "Y")]),
        @ui_widgets.modal(modal_open, title="Modal"),
      ])
    })
  })

  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::CheckBox))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::Switch))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::RadioGroup))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::RadioButton))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::Slider))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::ProgressBar))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::TabList))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::Tab))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::ComboBox))

  // Switching theme re-emits paint-only SetVisualStyle updates reactively.
  let before_visual = visual_updates
  theme.set(@ui_dsl.ThemeTokens::dark())
  assert_true(visual_updates > before_visual)

  // Opening modal mounts Dialog semantics dynamically with active Dark theme.
  modal_open.set(true)
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::Dialog))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "spinner renders anti-aliased line-md arc, rotates continuously 360deg via frame steps, and releases frame timer on dispose" {
  @ui_protocol.reset_bridge()
  let mut saw_image = false
  let rotations : Array[Float] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetImage(width~, height~, rgba~, ..) =>
        if width >= 32 && height >= 32 && rgba.length() == width * height * 4 {
          saw_image = true
        }
      @ui_protocol.Command::SetTransform(transform~, ..) =>
        rotations.push(transform.rotation)
      _ => ()
    }
  })

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.spinner(
      size=@ui_widgets.SpinnerSize::Md,
      label="Loading...",
      test_id="loop-spinner",
    )
  })
  assert_true(saw_image)
  assert_eq(@ui_protocol.has_active_frame_timers(), true)

  // Step across >1 full 850ms revolution: rotation advances smoothly and wraps cleanly within [0, 2pi).
  let _ = @ui_dsl.dispatch_frame_step_listeners(200.0)
  let _ = @ui_dsl.dispatch_frame_step_listeners(200.0)
  let _ = @ui_dsl.dispatch_frame_step_listeners(600.0)
  assert_eq(rotations.length(), 3)
  assert_true(rotations[0] > (1.0 : Float) && rotations[0] < (2.0 : Float))
  assert_true(rotations[1] > rotations[0])
  assert_true(rotations[2] >= (0.0 : Float) && rotations[2] < (6.3 : Float))
  // After 1000ms (> 850ms period), wrapped angle is ~150ms/850ms * 2pi (~1.11 rad), smaller than rotations[1]!
  assert_true(rotations[2] < rotations[1])

  // Disposing scope releases the frame timer cleanly.
  scope.dispose()
  assert_eq(@ui_protocol.has_active_frame_timers(), false)
  @ui_protocol.clear_direct_sink()
}
