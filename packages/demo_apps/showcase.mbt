///|
/// Phase 5 desktop widget showcase demonstrating reactive Light/Dark theming,
/// spring-animated `switch_toggle`, `checkbox`, `radio_group`, `slider`, `progress_bar`,
/// `tabs`, `accordion`, `select` (Absolute z=200 overlay), and `modal` (Fixed z=500 dialog).
pub fn showcase_app() -> @ui_dsl.Node {
  let dark_mode = @ui_reactive.use_signal(false)
  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::light())
  let active_tab = @ui_reactive.use_signal("controls")
  let notify_on = @ui_reactive.use_signal(true)
  let plan = @ui_reactive.use_signal("pro")
  let volume = @ui_reactive.use_signal((40.0 : Float))
  let region = @ui_reactive.use_signal("tokyo")
  let faq_open = @ui_reactive.use_signal(false)
  let modal_open = @ui_reactive.use_signal(false)
  let under_clicks = @ui_reactive.use_signal(0)

  let _ = @ui_reactive.use_effect(fn() {
    if dark_mode.get() {
      theme.set(@ui_dsl.ThemeTokens::dark())
    } else {
      theme.set(@ui_dsl.ThemeTokens::light())
    }
  })

  @ui_dsl.provide_theme(theme, fn() {
    let t0 = @ui_dsl.use_theme_peek()
    let title = @ui_dsl.text(
      "Kaguya Widget Kit",
      size=18.0,
      weight=@ui_protocol.FontWeight::Bold,
      color=t0.text_primary,
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(title, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 18.0,
        weight: @ui_protocol.FontWeight::Bold,
        color: t.text_primary,
        align: @ui_protocol.TextAlign::Left,
      }
    })
    let header = @ui_dsl.row(
      width=@ui_protocol.Size::Fill,
      align=@ui_protocol.Align::Center,
      justify=@ui_protocol.Justify::SpaceBetween,
      children=[
        @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
          title,
          @ui_widgets.badge(
            "Phase 5",
            variant=@ui_widgets.BadgeVariant::Accent,
            test_id=Some("showcase-badge"),
          ),
        ]),
        @ui_widgets.switch_toggle(
          dark_mode,
          label="Dark Mode",
          test_id=Some("theme-switch"),
        ),
      ],
    )

    let controls_panel = fn() {
      @ui_widgets.card(
        width=@ui_protocol.Size::Fill,
        gap=10.0,
        test_id=Some("controls-card"),
        children=[
          @ui_widgets.checkbox(
            notify_on,
            label="Enable desktop notifications",
            test_id=Some("notify-checkbox"),
          ),
          @ui_widgets.divider(),
          @ui_widgets.radio_group(
            plan,
            [("free", "Free"), ("pro", "Pro"), ("team", "Team")],
            direction=@ui_protocol.Direction::Row,
            test_id=Some("plan-radio"),
          ),
          @ui_widgets.slider(
            volume,
            min=0.0,
            max=100.0,
            step=5.0,
            width=240.0,
            label="Volume",
            test_id=Some("volume-slider"),
          ),
          @ui_widgets.progress_bar(
            fn() { volume.get() },
            max=100.0,
            width=240.0,
            label="Volume Level",
            test_id=Some("volume-progress"),
          ),
          @ui_widgets.select(
            region,
            [
              ("tokyo", "Tokyo"),
              ("singapore", "Singapore"),
              ("frankfurt", "Frankfurt"),
            ],
            placeholder="Region",
            width=220.0,
            test_id=Some("region-select"),
          ),
          @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
            @ui_widgets.button(
              "Open Modal",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id=Some("open-modal-btn"),
              on_click=fn() { modal_open.set(true) },
            ),
            @ui_widgets.button(
              "Background Action",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id=Some("under-btn"),
              on_click=fn() { under_clicks.update(fn(n) { n + 1 }) },
            ),
            @ui_dsl.text_dyn(
              fn() { "clicks=\{under_clicks.get()}" },
              size=12.0,
              test_id=Some("under-clicks-text"),
            ),
          ]),
        ],
      )
    }

    let details_panel = fn() {
      @ui_widgets.accordion(
        faq_open,
        title="Architecture Notes",
        test_id=Some("faq-accordion"),
        children=fn() {
          [
            @ui_dsl.text(
              "Zero-relayout reactive theming and z-ordered overlays.",
              size=13.0,
              test_id=Some("faq-body-text"),
            ),
          ]
        },
      )
    }

    let tab_view = @ui_widgets.tabs(
      active_tab,
      [
        @ui_widgets.TabItem::new(
          id="controls",
          label="Controls",
          controls_panel,
        ),
        @ui_widgets.TabItem::new(id="details", label="Details", details_panel),
      ],
      test_id=Some("main-tabs"),
    )

    let dialog = @ui_widgets.modal(
      modal_open,
      title="Confirm Action",
      width=320.0,
      test_id=Some("confirm-modal"),
      children=fn() {
        [
          @ui_dsl.text(
            "Modal overlays trap pointer events cleanly.",
            size=13.0,
            test_id=Some("modal-body-text"),
          ),
        ]
      },
    )

    let root = @ui_dsl.column(
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      padding=@ui_protocol.Edge::all(16.0),
      gap=12.0,
      bg=Some(t0.bg_canvas),
      animate=@ui_dsl.theme_transition(),
      test_id=Some("showcase-root"),
      children=[header, tab_view, dialog],
    )
    @ui_dsl.bind_visual_style(root, fn() {
      let t = @ui_dsl.use_theme()
      { ..@ui_protocol.VisualStyle::empty(), bg_color: Some(t.bg_canvas), }
    })
    root
  })
}
