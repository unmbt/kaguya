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
