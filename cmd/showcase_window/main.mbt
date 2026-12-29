///|
priv struct ShowcaseCli {
  mut theme_arg : String
  mut initial_tab : String
  mut open_modal : Bool
  mut capture_png : String?
  mut headless : Bool
  mut renderer : @platform_window.RenderBackendPreference
}

///|
fn parse_cli(args : Array[String]) -> ShowcaseCli {
  let cfg : ShowcaseCli = {
    theme_arg: "system",
    initial_tab: "controls",
    open_modal: false,
    capture_png: None,
    headless: false,
    renderer: @platform_window.RenderBackendPreference::Auto,
  }
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--theme" && i + 1 < args.length() {
      cfg.theme_arg = args[i + 1]
      i = i + 2
    } else if a == "--tab" && i + 1 < args.length() {
      cfg.initial_tab = args[i + 1]
      i = i + 2
    } else if a == "--open-modal" {
      cfg.open_modal = true
      i = i + 1
    } else if a == "--capture-png" && i + 1 < args.length() {
      cfg.capture_png = Some(args[i + 1])
      i = i + 2
    } else if a == "--headless" {
      cfg.headless = true
      i = i + 1
    } else if a == "--cpu" {
      cfg.renderer = @platform_window.RenderBackendPreference::CpuSoftware
      i = i + 1
    } else {
      i = i + 1
    }
  }
  cfg
}

///|
fn pref_from_key(key : String) -> @ui_dsl.ThemePreference {
  match key {
    "light" => @ui_dsl.ThemePreference::Light
    "dark" => @ui_dsl.ThemePreference::Dark
    _ => @ui_dsl.ThemePreference::System
  }
}

///|
/// Build the full Phase 5 desktop showcase view with OS-synced default theme + manual override.
fn build_showcase_view(
  theme_pref_key : @ui_reactive.Signal[String],
  system_dark : @ui_reactive.Signal[Bool],
  theme : @ui_reactive.Signal[@ui_dsl.ThemeTokens],
  initial_tab~ : String = "controls",
  initial_modal_open~ : Bool = false,
) -> @ui_dsl.Node {
  let dark_switch = @ui_reactive.use_signal(
    @ui_dsl.ThemeTokens::resolve(
      pref_from_key(theme_pref_key.peek()),
      system_dark=system_dark.peek(),
    ).mode ==
    @ui_dsl.ThemeMode::Dark,
  )
  let active_tab = @ui_reactive.use_signal(initial_tab)
  let notify_on = @ui_reactive.use_signal(true)
  let gpu_on = @ui_reactive.use_signal(true)
  let plan = @ui_reactive.use_signal("pro")
  let volume = @ui_reactive.use_signal((65.0 : Float))
  let region = @ui_reactive.use_signal("tokyo")
  let acc_theme_open = @ui_reactive.use_signal(true)
  let acc_overlay_open = @ui_reactive.use_signal(false)
  let modal_cursor_open = @ui_reactive.use_signal(initial_modal_open)
  let modal_center_open = @ui_reactive.use_signal(false)
  let title_input = @ui_reactive.use_signal("Kaguya Phase 5 Desktop")
  let notes_input = @ui_reactive.use_signal(
    "Switch between System / Light / Dark anytime.\nZero relayout on theme change!",
  )
  let action_count = @ui_reactive.use_signal(0)
  let svg_replay = @ui_reactive.use_signal(0)
  let lottie_playing = @ui_reactive.use_signal(true)
  let lottie_replay = @ui_reactive.use_signal(0)
  let lottie_scrub = @ui_reactive.use_signal((65.0 : Float))

  // Keep active ThemeTokens & switch position synchronized with (theme_pref_key, system_dark).
  let _ = @ui_reactive.use_effect(fn() {
    let pref = pref_from_key(theme_pref_key.get())
    let sys_is_dark = system_dark.get()
    let resolved = @ui_dsl.ThemeTokens::resolve(pref, system_dark=sys_is_dark)
    theme.set(resolved)
    dark_switch.set(resolved.mode == @ui_dsl.ThemeMode::Dark)
  })

  @ui_dsl.provide_theme(theme, fn() {
    let t0 = @ui_dsl.use_theme_peek()
    let heading_text = fn(s : String, sz : Float) -> @ui_dsl.Node {
      let n = @ui_dsl.text(
        s,
        size=sz,
        weight=@ui_protocol.FontWeight::Bold,
        color=t0.text_primary,
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(n, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: sz,
          weight: @ui_protocol.FontWeight::Bold,
          color: t.text_primary,
          align: @ui_protocol.TextAlign::Left,
        }
      })
      n
    }
    let body_text_dyn = fn(f : () -> String, muted : Bool) -> @ui_dsl.Node {
      let n = @ui_dsl.text_dyn(
        f,
        size=13.0,
        color=if muted { t0.text_muted } else { t0.text_secondary },
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(n, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 13.0,
          weight: @ui_protocol.FontWeight::Regular,
          color: if muted {
            t.text_muted
          } else {
            t.text_secondary
          },
          align: @ui_protocol.TextAlign::Left,
        }
      })
      n
    }

    let header = @ui_widgets.card(
      width=@ui_protocol.Size::Fill,
      padding=@ui_protocol.Edge::symmetric(vertical=12.0, horizontal=16.0),
      gap=10.0,
      test_id=Some("header-card"),
      children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          children=[
            @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_sparkles(),
                size=22.0,
                color=Some(@ui_protocol.Color::hex(0x4F46E5U)),
                label=Some("Kaguya"),
              ),
              heading_text("Kaguya Showcase", 20.0),
              @ui_widgets.badge(
                "Phase 6",
                variant=@ui_widgets.BadgeVariant::Accent,
              ),
              @ui_widgets.badge(
                if system_dark.peek() {
                  "OS: Dark"
                } else {
                  "OS: Light"
                },
                variant=@ui_widgets.BadgeVariant::Success,
                test_id=Some("os-theme-badge"),
              ),
            ]),
            @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
              @ui_dsl.show(
                fn() { theme.get().mode == @ui_dsl.ThemeMode::Dark },
                fallback=fn() {
                  @ui_svg.svg_animated(
                    @ui_svg.icon_line_md_sun(),
                    size=22.0,
                    color=Some(@ui_protocol.Color::hex(0xF59E0BU)),
                    label=Some("Light Theme"),
                  )
                },
                fn() {
                  @ui_svg.svg_animated(
                    @ui_svg.icon_line_md_moon(),
                    size=22.0,
                    color=Some(@ui_protocol.Color::hex(0x818CF8U)),
                    label=Some("Dark Theme"),
                  )
                },
              ),
              @ui_widgets.switch_toggle(
                dark_switch,
                label="Dark Mode",
                test_id=Some("dark-switch"),
                on_change=fn(is_dark) {
                  theme_pref_key.set(if is_dark { "dark" } else { "light" })
                },
              ),
            ]),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          children=[
            @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
              body_text_dyn(
                fn() {
                  let mode_s = match theme.get().mode {
                    @ui_dsl.ThemeMode::Dark => "Dark"
                    @ui_dsl.ThemeMode::Light => "Light"
                  }
                  let sys_s = if system_dark.get() { "Dark" } else { "Light" }
                  "Preference: \{theme_pref_key.get()}  |  Active: \{mode_s}  |  System: \{sys_s}"
                },
                true,
              ),
            ]),
            @ui_widgets.radio_group(
              theme_pref_key,
              [
                ("system", "Follow System"),
                ("light", "Light"),
                ("dark", "Dark"),
              ],
              direction=@ui_protocol.Direction::Row,
              test_id=Some("theme-pref-radio"),
            ),
          ],
        ),
      ],
    )

    let controls_tab = fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.card(width=@ui_protocol.Size::Fill, gap=12.0, children=[
          heading_text("Selection & Range Controls", 15.0),
          @ui_dsl.row(gap=24.0, align=@ui_protocol.Align::Center, children=[
            @ui_widgets.checkbox(
              notify_on,
              label="Desktop notifications",
              test_id=Some("notify-cb"),
            ),
            @ui_widgets.checkbox(
              gpu_on,
              label="GPU 2D Uber-Quad",
              test_id=Some("gpu-cb"),
            ),
          ]),
          @ui_widgets.divider(),
          @ui_dsl.row(gap=16.0, align=@ui_protocol.Align::Center, children=[
            body_text_dyn(fn() { "Plan Tier:" }, false),
            @ui_widgets.radio_group(
              plan,
              [("free", "Free"), ("pro", "Pro"), ("team", "Team")],
              direction=@ui_protocol.Direction::Row,
              test_id=Some("plan-radio"),
            ),
            body_text_dyn(fn() { "(selected: \{plan.get()})" }, true),
          ]),
          @ui_widgets.divider(),
          @ui_dsl.row(gap=16.0, align=@ui_protocol.Align::Center, children=[
            @ui_dsl.column(gap=6.0, children=[
              body_text_dyn(
                fn() { "Master Volume: \{volume.get().to_int()}%" },
                false,
              ),
              @ui_widgets.slider(
                volume,
                min=0.0,
                max=100.0,
                step=1.0,
                width=280.0,
                label="Master Volume",
                test_id=Some("vol-slider"),
              ),
            ]),
            @ui_dsl.column(gap=8.0, children=[
              body_text_dyn(fn() { "Live Progress Bar" }, true),
              @ui_widgets.progress_bar(
                fn() { volume.get() },
                max=100.0,
                width=240.0,
                height=10.0,
                label="Volume Progress",
                test_id=Some("vol-progress"),
              ),
            ]),
          ]),
        ]),
        @ui_widgets.card(width=@ui_protocol.Size::Fill, gap=12.0, children=[
          heading_text("Overlays, Z-Index & Actions", 15.0),
          @ui_dsl.row(gap=16.0, align=@ui_protocol.Align::Center, children=[
            body_text_dyn(fn() { "Deploy Region:" }, false),
            @ui_widgets.select(
              region,
              [
                ("tokyo", "Tokyo (ap-northeast-1)"),
                ("singapore", "Singapore (ap-southeast-1)"),
                ("frankfurt", "Frankfurt (eu-central-1)"),
                ("sf", "San Francisco (us-west-1)"),
              ],
              placeholder="Choose region",
              width=260.0,
              test_id=Some("region-select"),
            ),
            body_text_dyn(fn() { "Current: \{region.get()}" }, true),
          ]),
          @ui_widgets.divider(),
          @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
            @ui_widgets.button(
              "Modal (From Cursor)",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id=Some("open-modal-btn"),
              on_click=fn() { modal_cursor_open.set(true) },
            ),
            @ui_widgets.button(
              "Modal (From Center)",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id=Some("open-modal-center-btn"),
              on_click=fn() { modal_center_open.set(true) },
            ),
            @ui_widgets.button(
              "Count +1",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id=Some("inc-btn"),
              on_click=fn() { action_count.update(fn(n) { n + 1 }) },
            ),
            @ui_widgets.button(
              "Max Vol",
              variant=@ui_widgets.ButtonVariant::Danger,
              on_click=fn() { volume.set(100.0) },
            ),
            body_text_dyn(fn() { "Clicks: \{action_count.get()}" }, true),
          ]),
        ]),
      ])
    }

    let accordion_tab = fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.card(width=@ui_protocol.Size::Fill, gap=10.0, children=[
          heading_text("Semantic Badges", 15.0),
          @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
            @ui_widgets.badge(
              "Neutral",
              variant=@ui_widgets.BadgeVariant::Neutral,
            ),
            @ui_widgets.badge(
              "Accent",
              variant=@ui_widgets.BadgeVariant::Accent,
            ),
            @ui_widgets.badge(
              "Success",
              variant=@ui_widgets.BadgeVariant::Success,
            ),
            @ui_widgets.badge(
              "Warning",
              variant=@ui_widgets.BadgeVariant::Warning,
            ),
            @ui_widgets.badge(
              "Danger",
              variant=@ui_widgets.BadgeVariant::Danger,
            ),
          ]),
        ]),
        @ui_widgets.accordion(
          acc_theme_open,
          title="How O(delta) Reactive Theming Works",
          test_id=Some("acc-theme"),
          children=fn() {
            [
              body_text_dyn(
                fn() {
                  "ThemeTokens flow through ui_reactive::Context. Toggling Dark/Light updates paint-only styles in place with 0 layout recalculations."
                },
                false,
              ),
            ]
          },
        ),
        @ui_widgets.accordion(
          acc_overlay_open,
          title="How Z-Index Overlays & Modal Scrims Work",
          test_id=Some("acc-overlay"),
          children=fn() {
            [
              body_text_dyn(
                fn() {
                  "Absolute dropdowns (z=200) and Fixed modals (z=500) paint in a global ascending z-pass and intercept hit-tests in strict descending z-order."
                },
                false,
              ),
            ]
          },
        ),
      ])
    }

    let inputs_tab = fn() {
      @ui_widgets.card(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        heading_text("Theme-Aware Text Editing", 15.0),
        body_text_dyn(
          fn() { "Single-line Input (supports IME, Ctrl+C/V/Z):" },
          true,
        ),
        @ui_widgets.text_input(
          title_input,
          placeholder="Window title...",
          width=@ui_protocol.Size::Px(360.0),
          test_id=Some("showcase-input"),
        ),
        body_text_dyn(fn() { "Multiline Text Area:" }, true),
        @ui_widgets.text_area(
          notes_input,
          placeholder="Write notes...",
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(130.0),
          test_id=Some("showcase-textarea"),
        ),
        body_text_dyn(
          fn() {
            "Title len=\{title_input.get().length()}  |  Notes len=\{notes_input.get().length()}"
          },
          true,
        ),
      ])
    }

    let vectors_tab = fn() {
      let lottie_scrub_d = @ui_reactive.use_signal(0.65)
      let _ = @ui_reactive.use_effect(fn() {
        lottie_scrub_d.set(lottie_scrub.get().to_double() / 100.0)
      })
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.card(width=@ui_protocol.Size::Fill, gap=10.0, children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            align=@ui_protocol.Align::Center,
            justify=@ui_protocol.Justify::SpaceBetween,
            children=[
              heading_text("Iconify SVG (currentColor) & line-md SMIL", 15.0),
              @ui_widgets.button(
                "Replay line-md",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id=Some("replay-linemd-btn"),
                on_click=fn() { svg_replay.update(fn(n) { n + 1 }) },
              ),
            ],
          ),
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(36.0),
            gap=14.0,
            align=@ui_protocol.Align::Center,
            children=[
              body_text_dyn(fn() { "Iconify Static:" }, true),
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_sparkles(),
                size=26.0,
                label=Some("Sparkles"),
              ),
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_palette(),
                size=26.0,
                label=Some("Palette"),
              ),
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_sliders(),
                size=26.0,
                label=Some("Sliders"),
              ),
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_layers(),
                size=26.0,
                label=Some("Layers"),
              ),
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_rocket(),
                size=26.0,
                color=Some(@ui_protocol.Color::hex(0x4F46E5U)),
                label=Some("Rocket"),
              ),
              @ui_dsl.column(
                width=@ui_protocol.Size::Px(1.0),
                height=@ui_protocol.Size::Px(22.0),
                bg=Some(t0.border),
              ),
              body_text_dyn(fn() { "line-md Live:" }, true),
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_loading_loop(),
                size=28.0,
                color=Some(@ui_protocol.Color::hex(0x4F46E5U)),
                label=Some("Loading"),
              ),
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_confirm_circle(),
                size=28.0,
                color=Some(@ui_protocol.Color::hex(0x10B981U)),
                replay_trigger=Some(svg_replay),
                label=Some("Confirm"),
                test_id=Some("linemd-confirm"),
              ),
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_sun(),
                size=28.0,
                color=Some(@ui_protocol.Color::hex(0xF59E0BU)),
                label=Some("Sun"),
              ),
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_moon(),
                size=28.0,
                color=Some(@ui_protocol.Color::hex(0x6366F1U)),
                replay_trigger=Some(svg_replay),
                label=Some("Moon"),
              ),
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_bell_alert(),
                size=28.0,
                color=Some(@ui_protocol.Color::hex(0xEF4444U)),
                label=Some("Bell"),
              ),
            ],
          ),
        ]),
        @ui_dsl.row(width=@ui_protocol.Size::Fill, gap=12.0, children=[
          @ui_widgets.card(width=@ui_protocol.Size::Px(386.0), gap=10.0, children=[
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              align=@ui_protocol.Align::Center,
              justify=@ui_protocol.Justify::SpaceBetween,
              children=[
                heading_text("Lottie JSON (120Hz)", 15.0),
                @ui_dsl.row(gap=6.0, children=[
                  @ui_widgets.button(
                    "Play/Pause",
                    variant=@ui_widgets.ButtonVariant::Ghost,
                    on_click=fn() { lottie_playing.set(!lottie_playing.peek()) },
                  ),
                  @ui_widgets.button(
                    "Replay",
                    variant=@ui_widgets.ButtonVariant::Secondary,
                    on_click=fn() { lottie_replay.update(fn(n) { n + 1 }) },
                  ),
                ]),
              ],
            ),
            @ui_dsl.row(gap=16.0, align=@ui_protocol.Align::Center, children=[
              @ui_lottie.lottie_view(
                @ui_lottie.lottie_orbit_loader_json(),
                width=76.0,
                height=76.0,
                playing=Some(lottie_playing),
                loop_anim=true,
                label=Some("Orbit Loader"),
                test_id=Some("lottie-orbit"),
              ),
              @ui_lottie.lottie_view(
                @ui_lottie.lottie_success_check_json(),
                width=76.0,
                height=76.0,
                replay_trigger=Some(lottie_replay),
                loop_anim=false,
                label=Some("Success Check"),
                test_id=Some("lottie-success"),
              ),
              @ui_dsl.column(gap=4.0, children=[
                @ui_lottie.lottie_view(
                  @ui_lottie.lottie_success_check_json(),
                  width=60.0,
                  height=60.0,
                  progress=Some(lottie_scrub_d),
                  label=Some("Scrubbed Check"),
                ),
                @ui_widgets.slider(
                  lottie_scrub,
                  min=0.0,
                  max=100.0,
                  step=1.0,
                  width=110.0,
                  label="Scrub",
                ),
              ]),
            ]),
          ]),
          @ui_widgets.card(width=@ui_protocol.Size::Px(386.0), gap=10.0, children=[
            heading_text("Custom Vector canvas(...)", 15.0),
            body_text_dyn(
              fn() { "120Hz live gradient wave (tracks Master Volume)" },
              true,
            ),
            @ui_svg.canvas(
              width=352.0,
              height=110.0,
              animate=true,
              radius=10.0,
              label=Some("Live Vector Wave"),
              test_id=Some("wave-canvas"),
              fn(surface, elapsed_ms) {
                let w = surface.width().to_double()
                let h = surface.height().to_double()
                let is_dark = theme.peek().mode == @ui_dsl.ThemeMode::Dark
                let bg_c = if is_dark {
                  @ui_protocol.Color::hex(0x0F172AU)
                } else {
                  @ui_protocol.Color::hex(0xF1F5F9U)
                }
                surface.clear(color=bg_c)
                let amp = 8.0 + volume.peek().to_double() / 100.0 * 28.0
                let phase = elapsed_ms * 0.0045
                // Subtle baseline grid
                let grid_c = if is_dark {
                  @ui_protocol.Color::rgba(148, 163, 184, 0.16)
                } else {
                  @ui_protocol.Color::rgba(100, 116, 139, 0.16)
                }
                let grid_pb = @ui_svg.PathBuilder::new()
                grid_pb.add_line(12.0, h * 0.5, w - 12.0, h * 0.5)
                surface.stroke_path(
                  grid_pb.build(),
                  @ui_svg.StrokeStyle::solid(grid_c, width=1.0),
                )
                // Primary animated sine wave with linear gradient stroke
                let wave_pb = @ui_svg.PathBuilder::new()
                let fill_pb = @ui_svg.PathBuilder::new()
                let steps = 48
                for i in 0..<=steps {
                  let u = i.to_double() / steps.to_double()
                  let x = 12.0 + u * (w - 24.0)
                  let env = @math.sin(u * 3.1415926535)
                  let y = h * 0.5 +
                    @math.sin(u * 12.566 + phase) * amp * env +
                    @math.cos(u * 6.283 - phase * 0.7) * (amp * 0.32) * env
                  if i == 0 {
                    wave_pb.move_to(x, y)
                    fill_pb.move_to(x, h - 6.0)
                    fill_pb.line_to(x, y)
                  } else {
                    wave_pb.line_to(x, y)
                    fill_pb.line_to(x, y)
                  }
                }
                fill_pb.line_to(w - 12.0, h - 6.0)
                fill_pb.close()
                let area_grad = @ui_svg.VectorPaint::LinearGradient(
                  x0=0.0,
                  y0=10.0,
                  x1=0.0,
                  y1=h - 6.0,
                  stops=[
                    {
                      offset: 0.0,
                      color: @ui_protocol.Color::rgba(99, 102, 241, 0.30),
                    },
                    {
                      offset: 1.0,
                      color: @ui_protocol.Color::rgba(6, 182, 212, 0.02),
                    },
                  ],
                )
                surface.fill_path(fill_pb.build(), area_grad)
                let stroke_grad = @ui_svg.VectorPaint::LinearGradient(
                  x0=12.0,
                  y0=0.0,
                  x1=w - 12.0,
                  y1=0.0,
                  stops=[
                    { offset: 0.0, color: @ui_protocol.Color::hex(0x6366F1U), },
                    { offset: 0.5, color: @ui_protocol.Color::hex(0x06B6D4U), },
                    { offset: 1.0, color: @ui_protocol.Color::hex(0x10B981U), },
                  ],
                )
                surface.stroke_path(wave_pb.build(), {
                  ..@ui_svg.StrokeStyle::solid(
                    @ui_protocol.Color::hex(0x6366F1U),
                    width=3.0,
                  ),
                  paint: stroke_grad,
                })
                true
              },
            ),
          ]),
        ]),
      ])
    }

    let tab_view = @ui_widgets.tabs(
      active_tab,
      [
        @ui_widgets.TabItem::new(id="controls", label="Controls", controls_tab),
        @ui_widgets.TabItem::new(
          id="vectors",
          label="SVG, Lottie & Canvas",
          vectors_tab,
        ),
        @ui_widgets.TabItem::new(
          id="accordion",
          label="Accordion & Badges",
          accordion_tab,
        ),
        @ui_widgets.TabItem::new(id="inputs", label="Text & Inputs", inputs_tab),
      ],
      test_id=Some("showcase-tabs"),
    )

    let dialog_cursor = @ui_widgets.modal(
      modal_cursor_open,
      title="Modal (From Cursor)",
      width=460.0,
      animation=@ui_widgets.ModalAnimation::FromCursor,
      test_id=Some("showcase-modal"),
      children=fn() {
        [
          body_text_dyn(
            fn() {
              "Zooms out from your click point and reverses back on close."
            },
            false,
          ),
          body_text_dyn(
            fn() { "Click outside, press Escape, or click Close to dismiss." },
            true,
          ),
          @ui_dsl.row(
            gap=10.0,
            justify=@ui_protocol.Justify::End,
            width=@ui_protocol.Size::Fill,
            children=[
              @ui_widgets.button(
                "Toggle Theme Inside Modal",
                variant=@ui_widgets.ButtonVariant::Secondary,
                on_click=fn() {
                  let is_dark = theme.peek().mode == @ui_dsl.ThemeMode::Dark
                  theme_pref_key.set(if is_dark { "light" } else { "dark" })
                },
              ),
              @ui_widgets.button(
                "Done",
                variant=@ui_widgets.ButtonVariant::Primary,
                on_click=fn() { modal_cursor_open.set(false) },
              ),
            ],
          ),
        ]
      },
    )

    let dialog_center = @ui_widgets.modal(
      modal_center_open,
      title="Modal (From Center)",
      width=460.0,
      animation=@ui_widgets.ModalAnimation::FromCenter,
      test_id=Some("showcase-modal-center"),
      children=fn() {
        [
          body_text_dyn(
            fn() {
              "Scales gently from the application center and reverses on close."
            },
            false,
          ),
          body_text_dyn(
            fn() { "Click outside, press Escape, or click Close to dismiss." },
            true,
          ),
          @ui_dsl.row(
            gap=10.0,
            justify=@ui_protocol.Justify::End,
            width=@ui_protocol.Size::Fill,
            children=[
              @ui_widgets.button(
                "Done",
                variant=@ui_widgets.ButtonVariant::Primary,
                on_click=fn() { modal_center_open.set(false) },
              ),
            ],
          ),
        ]
      },
    )

    let root = @ui_dsl.column(
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      padding=@ui_protocol.Edge::all(18.0),
      gap=14.0,
      bg=Some(t0.bg_canvas),
      animate=@ui_dsl.theme_transition(),
      test_id=Some("showcase-window-root"),
      children=[header, tab_view, dialog_cursor, dialog_center],
    )
    @ui_dsl.bind_visual_style(root, fn() {
      let t = @ui_dsl.use_theme()
      { ..@ui_protocol.VisualStyle::empty(), bg_color: Some(t.bg_canvas), }
    })
    root
  })
}

///|
fn main {
  let cli = parse_cli(@env.args())
  let os_dark = @platform_window.system_prefers_dark_theme()
  let theme_pref_key = @ui_reactive.use_signal(cli.theme_arg)
  let system_dark = @ui_reactive.use_signal(os_dark)
  let initial_tokens = @ui_dsl.ThemeTokens::resolve(
    pref_from_key(cli.theme_arg),
    system_dark=os_dark,
  )
  let theme = @ui_reactive.use_signal(initial_tokens)
  let active_win : Ref[@platform_window.NativeWindow?] = Ref(None)

  let os_label = if os_dark { "Dark" } else { "Light" }
  println(
    "[kaguya showcase] OS theme detected: \{os_label} | preference: \{cli.theme_arg}",
  )

  if cli.capture_png is Some(out_path) {
    @platform_window.install_native_text_renderer()
    @platform_window.install_native_clipboard()
    let engine = @engine_core.HeadlessApp::new(width=820, height=640)
    let (_, scope) = @kaguya.mount_headless_direct(engine, fn() {
      build_showcase_view(
        theme_pref_key,
        system_dark,
        theme,
        initial_tab=cli.initial_tab,
        initial_modal_open=cli.open_modal,
      )
    })
    let _ = engine.settle(max_frames=120, step_ms=8.333)
    let png = engine.render_png_bytes(bg=theme.peek().bg_canvas)
    let wrote = @platform_window.write_png_file(out_path, png)
    println(
      "[kaguya showcase] captured \{out_path} (\{png.length()} bytes, ok=\{wrote})",
    )
    scope.dispose()
    @ui_protocol.clear_direct_sink()
    @platform_window.clear_native_clipboard()
    @platform_window.clear_native_text_renderer()
    return
  }

  @platform_window.run_window(
    app=fn() {
      let node = build_showcase_view(
        theme_pref_key,
        system_dark,
        theme,
        initial_tab=cli.initial_tab,
        initial_modal_open=cli.open_modal,
      )
      // Sync native OS titlebar whenever resolved theme mode changes.
      let _ = @ui_reactive.use_effect(fn() {
        let is_dark = theme.get().mode == @ui_dsl.ThemeMode::Dark
        if active_win.val is Some(w) {
          w.set_dark_titlebar(is_dark)
        }
      })
      node
    },
    title="Kaguya — Theme, Widgets, SVG & Lottie Showcase",
    width=820,
    height=640,
    headless=cli.headless,
    renderer=cli.renderer,
    bg_provider=Some(fn() { theme.peek().bg_canvas }),
    on_ready=fn(win, _app) {
      active_win.val = Some(win)
      win.set_dark_titlebar(theme.peek().mode == @ui_dsl.ThemeMode::Dark)
      let info = win.renderer_info()
      println(
        "[kaguya showcase] renderer=\{info.backend_name} adapter=\{info.gpu_adapter}",
      )
    },
    on_theme_change=fn(is_dark) { system_dark.set(is_dark) },
  )
}
