///|
/// Desktop widget showcase demonstrating reactive Light/Dark theming,
/// composable `Style::of([...])`, zero `Some(...)` optional parameters,
/// and the full interactive widget kit.
pub fn showcase_app() -> @ui_dsl.Node {
  let dark_mode = @ui_reactive.use_signal(false)
  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::light())
  let active_tab = @ui_reactive.use_signal("controls")
  let notify_on = @ui_reactive.use_signal(true)
  let plan = @ui_reactive.use_signal("pro")
  let volume = @ui_reactive.use_signal((40.0 : Float))
  let region = @ui_reactive.use_signal("tokyo")
  let faq_expanded : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([],
  )
  let modal_open = @ui_reactive.use_signal(false)
  let under_clicks = @ui_reactive.use_signal(0)

  let _ = @ui_reactive.use_effect(fn() {
    theme.set(
      if dark_mode.get() {
        @ui_dsl.ThemeTokens::dark()
      } else {
        @ui_dsl.ThemeTokens::light()
      },
    )
  })

  @ui_dsl.provide_theme(theme, fn() {
    let t0 = @ui_dsl.use_theme_peek()
    let title = @ui_dsl.text(
      "Kaguya Widget Kit",
      size=18.0,
      weight=Bold,
      color=t0.text_primary,
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(title, fn() {
      {
        font_size: 18.0,
        weight: Bold,
        color: @ui_dsl.use_theme().text_primary,
        align: Left,
        monospace: false,
      }
    })
    let header = @ui_dsl.row(width=Fill, align=Center, justify=SpaceBetween, children=[
      @ui_dsl.row(gap=8.0, align=Center, children=[
        title,
        @ui_widgets.badge("Kaguya UI", variant=Accent, test_id="showcase-badge"),
      ]),
      @ui_widgets.switch_toggle(
        dark_mode,
        label="Dark Mode",
        test_id="theme-switch",
      ),
    ])

    let controls_panel = fn() {
      @ui_widgets.card(width=Fill, gap=10.0, test_id="controls-card", children=[
        @ui_widgets.checkbox(
          notify_on,
          label="Enable desktop notifications",
          test_id="notify-checkbox",
        ),
        @ui_widgets.divider(),
        @ui_widgets.radio_group(
          plan,
          [("free", "Free"), ("pro", "Pro"), ("team", "Team")],
          direction=Row,
          test_id="plan-radio",
        ),
        @ui_widgets.slider(
          volume,
          min=0.0,
          max=100.0,
          step=5.0,
          width=240.0,
          label="Volume",
          test_id="volume-slider",
        ),
        @ui_widgets.progress_bar(
          fn() { volume.get() },
          max=100.0,
          width=240.0,
          label="Volume Level",
          test_id="volume-progress",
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
          test_id="region-select",
        ),
        @ui_dsl.row(gap=8.0, align=Center, children=[
          @ui_widgets.button(
            "Open Modal",
            variant=Primary,
            test_id="open-modal-btn",
            on_click=fn() { modal_open.set(true) },
          ),
          @ui_widgets.button(
            "Background Action",
            variant=Secondary,
            test_id="under-btn",
            on_click=fn() { under_clicks.update(fn(n) { n + 1 }) },
          ),
          demo_themed_text_dyn(
            fn() { "clicks=\{under_clicks.get()}" },
            size=12.0,
            muted=true,
            test_id="under-clicks-text",
          ),
        ]),
      ])
    }

    let details_panel = fn() {
      @ui_widgets.collapse(
        [
          @ui_widgets.CollapseItem::new(id="arch", title="Architecture Notes", fn() {
            demo_themed_text(
              "Zero-relayout reactive theming and z-ordered overlays.",
              size=13.0,
              test_id="faq-body-text",
            )
          }),
        ],
        expanded=faq_expanded,
        lazy_mount=true,
        test_id="faq-accordion",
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
      test_id="main-tabs",
    )

    let dialog = @ui_widgets.modal(
      modal_open,
      title="Confirm Action",
      width=320.0,
      test_id="confirm-modal",
      children=fn() {
        [
          demo_themed_text(
            "Modal overlays trap pointer events cleanly.",
            size=13.0,
            test_id="modal-body-text",
          ),
        ]
      },
    )

    let root_style = @ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.pad(16.0),
      @ui_dsl.gap(12.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ])
    @ui_dsl.column(style=root_style, test_id="showcase-root", children=[
      header, tab_view, dialog,
    ])
  })
}
