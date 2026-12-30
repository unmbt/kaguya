///|
priv struct ShowcaseCli {
  mut theme_arg : String
  mut initial_tab : String
  mut open_modal : Bool
  mut capture_png : String?
  mut headless : Bool
  mut frameless : Bool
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
    frameless: false,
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
    } else if a == "--frameless" {
      cfg.frameless = true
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
  quality_key? : @ui_reactive.Signal[String],
  initial_tab~ : String = "controls",
  initial_modal_open~ : Bool = false,
  frameless~ : Bool = false,
) -> @ui_dsl.Node {
  let quality_key = match quality_key {
    Some(q) => q
    None => @ui_reactive.use_signal("full")
  }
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
  // Wave 2 Music Player state
  let music_playing = @ui_reactive.use_signal(true)
  let music_track = @ui_reactive.use_signal(0)
  let music_hero = @ui_reactive.use_signal(true)
  let music_beat_t = @ui_reactive.use_signal((0.0 : Float))
  let music_gain = @ui_reactive.use_signal((0.72 : Float))
  let music_filter = @ui_reactive.use_signal((0.58 : Float))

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
          monospace: false,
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
          monospace: false,
        }
      })
      n
    }

    let header = @ui_widgets.card(
      width=@ui_protocol.Size::Fill,
      padding=@ui_protocol.Edge::symmetric(vertical=12.0, horizontal=16.0),
      gap=10.0,
      test_id="header-card",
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
                color=@ui_protocol.Color::hex(0x4F46E5U),
                label="Kaguya",
              ),
              heading_text("Kaguya Showcase", 20.0),
              @ui_widgets.badge(
                "Phase 8",
                variant=@ui_widgets.BadgeVariant::Accent,
              ),
              @ui_widgets.badge(
                if system_dark.peek() {
                  "OS: Dark"
                } else {
                  "OS: Light"
                },
                variant=@ui_widgets.BadgeVariant::Success,
                test_id="os-theme-badge",
              ),
            ]),
            @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
              @ui_dsl.show(
                fn() { theme.get().mode == @ui_dsl.ThemeMode::Dark },
                fallback=fn() {
                  @ui_svg.svg_animated(
                    @ui_svg.icon_line_md_sun(),
                    size=22.0,
                    color=@ui_protocol.Color::hex(0xF59E0BU),
                    label="Light Theme",
                  )
                },
                fn() {
                  @ui_svg.svg_animated(
                    @ui_svg.icon_line_md_moon(),
                    size=22.0,
                    color=@ui_protocol.Color::hex(0x818CF8U),
                    label="Dark Theme",
                  )
                },
              ),
              @ui_widgets.switch_toggle(
                dark_switch,
                label="Dark Mode",
                test_id="dark-switch",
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
              test_id="theme-pref-radio",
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
              test_id="notify-cb",
            ),
            @ui_widgets.checkbox(
              gpu_on,
              label="GPU 2D Uber-Quad",
              test_id="gpu-cb",
            ),
          ]),
          @ui_widgets.divider(),
          @ui_dsl.row(gap=16.0, align=@ui_protocol.Align::Center, children=[
            body_text_dyn(fn() { "Plan Tier:" }, false),
            @ui_widgets.radio_group(
              plan,
              [("free", "Free"), ("pro", "Pro"), ("team", "Team")],
              direction=@ui_protocol.Direction::Row,
              test_id="plan-radio",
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
                test_id="vol-slider",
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
                test_id="vol-progress",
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
              test_id="region-select",
            ),
            body_text_dyn(fn() { "Current: \{region.get()}" }, true),
          ]),
          @ui_widgets.divider(),
          @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
            @ui_widgets.button(
              "Modal (From Cursor)",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="open-modal-btn",
              on_click=fn() { modal_cursor_open.set(true) },
            ),
            @ui_widgets.button(
              "Modal (From Center)",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="open-modal-center-btn",
              on_click=fn() { modal_center_open.set(true) },
            ),
            @ui_widgets.button(
              "Count +1",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="inc-btn",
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
          test_id="acc-theme",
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
          test_id="acc-overlay",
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
          test_id="showcase-input",
        ),
        body_text_dyn(fn() { "Multiline Text Area:" }, true),
        @ui_widgets.text_area(
          notes_input,
          placeholder="Write notes...",
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(130.0),
          test_id="showcase-textarea",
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
                test_id="replay-linemd-btn",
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
                label="Sparkles",
              ),
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_palette(),
                size=26.0,
                label="Palette",
              ),
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_sliders(),
                size=26.0,
                label="Sliders",
              ),
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_layers(),
                size=26.0,
                label="Layers",
              ),
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_rocket(),
                size=26.0,
                color=@ui_protocol.Color::hex(0x4F46E5U),
                label="Rocket",
              ),
              @ui_dsl.column(
                width=@ui_protocol.Size::Px(1.0),
                height=@ui_protocol.Size::Px(22.0),
                bg=t0.border,
              ),
              body_text_dyn(fn() { "line-md Live:" }, true),
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_loading_loop(),
                size=28.0,
                color=@ui_protocol.Color::hex(0x4F46E5U),
                label="Loading",
              ),
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_confirm_circle(),
                size=28.0,
                color=@ui_protocol.Color::hex(0x10B981U),
                replay_trigger=svg_replay,
                label="Confirm",
                test_id="linemd-confirm",
              ),
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_sun(),
                size=28.0,
                color=@ui_protocol.Color::hex(0xF59E0BU),
                label="Sun",
              ),
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_moon(),
                size=28.0,
                color=@ui_protocol.Color::hex(0x6366F1U),
                replay_trigger=svg_replay,
                label="Moon",
              ),
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_bell_alert(),
                size=28.0,
                color=@ui_protocol.Color::hex(0xEF4444U),
                label="Bell",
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
                playing=lottie_playing,
                loop_anim=true,
                label="Orbit Loader",
                test_id="lottie-orbit",
              ),
              @ui_lottie.lottie_view(
                @ui_lottie.lottie_success_check_json(),
                width=76.0,
                height=76.0,
                replay_trigger=lottie_replay,
                loop_anim=false,
                label="Success Check",
                test_id="lottie-success",
              ),
              @ui_dsl.column(gap=4.0, children=[
                @ui_lottie.lottie_view(
                  @ui_lottie.lottie_success_check_json(),
                  width=60.0,
                  height=60.0,
                  progress=lottie_scrub_d,
                  label="Scrubbed Check",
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
              label="Live Vector Wave",
              test_id="wave-canvas",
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

    let glass_fx_tab = fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        @ui_widgets.card(width=@ui_protocol.Size::Fill, gap=10.0, children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            justify=@ui_protocol.Justify::SpaceBetween,
            align=@ui_protocol.Align::Center,
            children=[
              heading_text("Phase 16 GPU Materials, Backdrop Glass & CRT", 15.0),
              @ui_widgets.radio_group(
                quality_key,
                [
                  ("full", "Full"),
                  ("reduced", "Reduced"),
                  ("minimal", "Minimal"),
                ],
                direction=@ui_protocol.Direction::Row,
                test_id="fx-quality-radio",
              ),
            ],
          ),
          // Vibrant aurora-like gradient backdrop stage with floating glass cards
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.h(220.0),
              @ui_dsl.radius(16.0),
              @ui_dsl.pad(16.0),
              @ui_dsl.gap(12.0),
              @ui_dsl.clip_overflow(enabled=true),
              @ui_dsl.bg_gradient(
                @ui_protocol.Gradient::linear(
                  @ui_protocol.Color::hex(0x312E81U),
                  @ui_protocol.Color::hex(0x9D174DU),
                  angle_deg=35.0,
                ),
              ),
            ]),
            test_id="fx-stage",
            children=[
              @ui_dsl.row(width=@ui_protocol.Size::Fill, gap=14.0, children=[
                @ui_dsl.column(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.flex_grow(1.0),
                    @ui_dsl.h(120.0),
                    @ui_dsl.radius(14.0),
                    @ui_dsl.pad(14.0),
                    @ui_dsl.gap(6.0),
                    @ui_dsl.frost_glass(
                      strength=0.65,
                      blur=18.0,
                      rim_intensity=0.42,
                      tint=@ui_protocol.Color::rgba(15, 23, 42, 0.35),
                    ),
                  ]),
                  test_id="fx-frost-card",
                  children=[
                    @ui_dsl.text(
                      "Frost Glass (Dual Kawase)",
                      size=14.0,
                      weight=@ui_protocol.FontWeight::Bold,
                      color=@ui_protocol.Color::hex(0xF8FAFCU),
                    ),
                    @ui_dsl.text(
                      "Blurred backdrop + crystalline grain + bevel rim",
                      size=11.0,
                      color=@ui_protocol.Color::rgba(241, 245, 249, 0.85),
                    ),
                  ],
                ),
                @ui_dsl.column(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.flex_grow(1.0),
                    @ui_dsl.h(120.0),
                    @ui_dsl.radius(14.0),
                    @ui_dsl.pad(14.0),
                    @ui_dsl.gap(6.0),
                    @ui_dsl.jelly_glass(
                      blur=16.0,
                      bevel=20.0,
                      depth=12.0,
                      tint=@ui_protocol.Color::rgba(24, 20, 36, 0.42),
                    ),
                  ]),
                  test_id="fx-jelly-card",
                  children=[
                    @ui_dsl.text(
                      "Jelly Glass (Chromatic Rim)",
                      size=14.0,
                      weight=@ui_protocol.FontWeight::Bold,
                      color=@ui_protocol.Color::hex(0xF8FAFCU),
                    ),
                    @ui_dsl.text(
                      "Bevel RGB dispersion + rainbow rim",
                      size=11.0,
                      color=@ui_protocol.Color::rgba(241, 245, 249, 0.85),
                    ),
                  ],
                ),
                @ui_dsl.column(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(180.0),
                    @ui_dsl.h(120.0),
                    @ui_dsl.radius(12.0),
                    @ui_dsl.pad(12.0),
                    @ui_dsl.gap(6.0),
                    @ui_dsl.crt_glass(
                      scanlines=120.0,
                      curvature=0.55,
                      vignette=0.65,
                    ),
                    @ui_dsl.bg(@ui_protocol.Color::hex(0x064E3BU)),
                  ]),
                  test_id="fx-crt-card",
                  children=[
                    @ui_dsl.text(
                      "CRT GLASS",
                      size=14.0,
                      weight=@ui_protocol.FontWeight::Bold,
                      color=@ui_protocol.Color::hex(0x34D399U),
                    ),
                    @ui_dsl.text(
                      "Content capture + scanlines",
                      size=11.0,
                      color=@ui_protocol.Color::hex(0xA7F3D0U),
                    ),
                  ],
                ),
              ]),
              @ui_dsl.row(gap=16.0, align=@ui_protocol.Align::Center, children=[
                @ui_dsl.column(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(160.0),
                    @ui_dsl.h(46.0),
                    @ui_dsl.radius(12.0),
                    @ui_dsl.align(@ui_protocol.Align::Center),
                    @ui_dsl.justify(@ui_protocol.Justify::Center),
                    @ui_dsl.outer_glow(
                      @ui_protocol.Color::hex(0xFB923CU),
                      radius=16.0,
                      strength=0.85,
                    ),
                    @ui_dsl.bg_gradient(
                      @ui_protocol.Gradient::linear(
                        @ui_protocol.Color::hex(0xF97316U),
                        @ui_protocol.Color::hex(0xEC4899U),
                        angle_deg=0.0,
                      ),
                    ),
                  ]),
                  test_id="fx-glow-btn",
                  children=[
                    @ui_dsl.text(
                      "SDF Outer Glow",
                      size=12.0,
                      weight=@ui_protocol.FontWeight::Bold,
                      color=@ui_protocol.Color::hex(0xFFFFFFU),
                    ),
                  ],
                ),
                @ui_dsl.column(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(170.0),
                    @ui_dsl.h(46.0),
                    @ui_dsl.radius(10.0),
                    @ui_dsl.align(@ui_protocol.Align::Center),
                    @ui_dsl.justify(@ui_protocol.Justify::Center),
                    @ui_dsl.bg(@ui_protocol.Color::hex(0x1E293BU)),
                    @ui_dsl.inset_shadow(
                      @ui_protocol.BoxShadow::new(
                        offset_y=3.0,
                        blur=10.0,
                        color=@ui_protocol.Color::rgba(0, 0, 0, 0.72),
                      ),
                    ),
                    @ui_dsl.border_width(1.0),
                    @ui_dsl.border_gradient_only(
                      @ui_protocol.Gradient::linear(
                        @ui_protocol.Color::rgba(255, 255, 255, 0.5),
                        @ui_protocol.Color::rgba(255, 255, 255, 0.05),
                        angle_deg=90.0,
                      ),
                    ),
                  ]),
                  test_id="fx-inset-pad",
                  children=[
                    @ui_dsl.text(
                      "Inset Shadow Key",
                      size=12.0,
                      weight=@ui_protocol.FontWeight::Medium,
                      color=@ui_protocol.Color::hex(0xE2E8F0U),
                    ),
                  ],
                ),
              ]),
            ],
          ),
        ]),
      ])
    }

    let music_player_tab = fn() {
      let tracks : Array[(Int32, String, String, String)] = [
        (0, "Midnight Aurora", "Kaguya Synth", "118 BPM"),
        (1, "Neon Raindrop", "MoonBit Echo", "124 BPM"),
        (2, "Glass Horizon", "Chromatic Pulse", "112 BPM"),
        (3, "Solar Drift", "Orbital Analog", "128 BPM"),
      ]
      let track_fft = fn(idx : Int32) -> Array[Float] {
        let bins : Array[Float] = []
        for i in 0..<24 {
          let phase = i.to_double() * 0.42 + idx.to_double() * 1.15
          let wave = (@math.sin(phase) * 0.5 + 0.5) * 0.72 +
            (@math.cos(phase * 1.7) * 0.5 + 0.5) * 0.24
          bins.push(Float::from_double(wave))
        }
        bins
      }
      let track_colors = fn(
        idx : Int32,
      ) -> (@ui_protocol.Color, @ui_protocol.Color) {
        match idx {
          1 =>
            (
              @ui_protocol.Color::hex(0x06B6D4U),
              @ui_protocol.Color::hex(0x6366F1U),
            )
          2 =>
            (
              @ui_protocol.Color::hex(0x10B981U),
              @ui_protocol.Color::hex(0x0EA5E9U),
            )
          3 =>
            (
              @ui_protocol.Color::hex(0xF59E0BU),
              @ui_protocol.Color::hex(0xEC4899U),
            )
          _ =>
            (
              @ui_protocol.Color::hex(0x6366F1U),
              @ui_protocol.Color::hex(0xEC4899U),
            )
        }
      }
      let album_badge = fn(sz : Float, tid : String) -> @ui_dsl.Node {
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(sz),
            @ui_dsl.h(sz),
            @ui_dsl.radius(if sz > (100.0 : Float) { 20.0 } else { 10.0 }),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.shared_id("album-cover"),
            @ui_dsl.animate_layout(),
            @ui_dsl.bg_gradient(
              @ui_protocol.Gradient::linear(
                @ui_protocol.Color::hex(0x6366F1U),
                @ui_protocol.Color::hex(0xEC4899U),
                angle_deg=45.0,
              ),
            ),
            @ui_dsl.border_width(1.5),
            @ui_dsl.border_gradient_only(
              @ui_protocol.Gradient::linear(
                @ui_protocol.Color::rgba(255, 255, 255, 0.7),
                @ui_protocol.Color::rgba(255, 255, 255, 0.12),
                angle_deg=90.0,
              ),
            ),
          ]),
          test_id=tid,
          children=[
            @ui_dsl.text(
              if sz > (100.0 : Float) {
                "VINYL"
              } else {
                "LP"
              },
              size=if sz > (100.0 : Float) { 16.0 } else { 11.0 },
              weight=@ui_protocol.FontWeight::Bold,
              color=@ui_protocol.Color::hex(0xFFFFFFU),
            ),
          ],
        )
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        // Full-bleed Aurora Shader Stage with floating Jelly Glass sidebar + FFT Spectrum
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.h(370.0),
            @ui_dsl.radius(16.0),
            @ui_dsl.clip_overflow(enabled=true),
            @ui_dsl.bg(@ui_protocol.Color::hex(0x090D1AU)),
          ]),
          test_id="music-stage",
          children=[
            // Background live aurora shader layer (absolute full-bleed)
            @ui_dsl.overlay(
              position=@ui_protocol.PositionMode::Absolute,
              top=0.0,
              left=0.0,
              z_index=1,
              width=@ui_protocol.Size::Fill,
              height=@ui_protocol.Size::Fill,
              children=[
                @ui_shader.shader_box(
                  effect=@ui_shader.aurora_effect(),
                  width=@ui_protocol.Size::Px(784.0),
                  height=@ui_protocol.Size::Px(370.0),
                  render_scale=0.22,
                  test_id="music-aurora-bg",
                  params=fn(u) {
                    let speed : Float = if music_playing.get() {
                      0.85
                    } else {
                      0.0
                    }
                    let (c1, c2) = track_colors(music_track.get())
                    u.set_float(0, speed)
                    u.set_float(1, music_gain.get())
                    u.set_rgb(2, c1)
                    u.set_rgb(5, c2)
                  },
                ),
              ],
            ),
            // Foreground Glass UI Layer over Aurora
            @ui_dsl.overlay(
              position=@ui_protocol.PositionMode::Absolute,
              top=0.0,
              left=0.0,
              z_index=10,
              width=@ui_protocol.Size::Fill,
              height=@ui_protocol.Size::Fill,
              padding=@ui_protocol.Edge::all(14.0),
              children=[
                @ui_dsl.row(
                  width=@ui_protocol.Size::Fill,
                  height=@ui_protocol.Size::Fill,
                  gap=14.0,
                  children=[
                    // Left Jelly Glass Playlist Sidebar
                    @ui_dsl.column(
                      style=@ui_dsl.Style::of([
                        @ui_dsl.w(230.0),
                        @ui_dsl.h_fill(),
                        @ui_dsl.radius(14.0),
                        @ui_dsl.pad(12.0),
                        @ui_dsl.gap(8.0),
                        @ui_dsl.jelly_glass(
                          blur=18.0,
                          bevel=18.0,
                          depth=10.0,
                          tint=@ui_protocol.Color::rgba(15, 18, 32, 0.56),
                        ),
                      ]),
                      test_id="music-sidebar",
                      children=[
                        @ui_dsl.row(
                          width=@ui_protocol.Size::Fill,
                          justify=@ui_protocol.Justify::SpaceBetween,
                          align=@ui_protocol.Align::Center,
                          children=[
                            @ui_dsl.text(
                              "KAGUYA PLAYER",
                              size=12.0,
                              weight=@ui_protocol.FontWeight::Bold,
                              color=@ui_protocol.Color::hex(0xF8FAFCU),
                            ),
                            @ui_widgets.button(
                              "FLIP",
                              variant=@ui_widgets.ButtonVariant::Ghost,
                              test_id="music-flip-btn",
                              on_click=fn() {
                                music_hero.set(!music_hero.peek())
                              },
                            ),
                          ],
                        ),
                        @ui_dsl.show(fn() { !music_hero.get() }, fn() {
                          @ui_dsl.row(
                            gap=10.0,
                            align=@ui_protocol.Align::Center,
                            children=[
                              album_badge(54.0, "album-cover-mini"),
                              @ui_dsl.text(
                                "Mini Deck",
                                size=12.0,
                                color=@ui_protocol.Color::hex(0xCBD5E1U),
                              ),
                            ],
                          )
                        }),
                        @ui_dsl.for_each(
                          fn() { tracks },
                          key=fn(item) { item.0 },
                          gap=6.0,
                          stagger_ms=25.0,
                          fn(item) {
                            let (idx, title, artist, bpm) = item
                            @ui_dsl.column(
                              style=@ui_dsl.Style::of([
                                @ui_dsl.w(204.0),
                                @ui_dsl.pad_xy(10.0, 7.0),
                                @ui_dsl.radius(9.0),
                                @ui_dsl.bg_dyn(fn() {
                                  if music_track.get() == idx {
                                    @ui_protocol.Color::rgba(99, 102, 241, 0.42)
                                  } else {
                                    @ui_protocol.Color::rgba(
                                      255, 255, 255, 0.06,
                                    )
                                  }
                                }),
                              ]),
                              test_id="music-track-\{idx}",
                              children=[
                                @ui_dsl.row(
                                  width=@ui_protocol.Size::Fill,
                                  justify=@ui_protocol.Justify::SpaceBetween,
                                  children=[
                                    @ui_dsl.text(
                                      title,
                                      size=12.0,
                                      weight=@ui_protocol.FontWeight::Bold,
                                      color=@ui_protocol.Color::hex(0xF8FAFCU),
                                    ),
                                    @ui_dsl.text(
                                      bpm,
                                      size=10.0,
                                      color=@ui_protocol.Color::hex(0x94A3B8U),
                                    ),
                                  ],
                                ),
                                @ui_dsl.text(
                                  artist,
                                  size=10.0,
                                  color=@ui_protocol.Color::hex(0xCBD5E1U),
                                ),
                              ],
                            )
                          },
                        ),
                      ],
                    ),
                    // Right Main Stage: Circular Spectrum + Hero Cover + Synth Controls
                    @ui_dsl.column(
                      style=@ui_dsl.Style::of([
                        @ui_dsl.flex_grow(1.0),
                        @ui_dsl.h_fill(),
                        @ui_dsl.gap(12.0),
                      ]),
                      children=[
                        // Upper Hero Row
                        @ui_dsl.row(
                          width=@ui_protocol.Size::Fill,
                          flex_grow=1.0,
                          gap=16.0,
                          align=@ui_protocol.Align::Center,
                          justify=@ui_protocol.Justify::Center,
                          children=[
                            @ui_shader.shader_box(
                              effect=@ui_shader.spectrum_effect(),
                              width=@ui_protocol.Size::Px(176.0),
                              height=@ui_protocol.Size::Px(176.0),
                              render_scale=0.45,
                              test_id="music-spectrum",
                              params=fn(u) {
                                let bins = track_fft(music_track.get())
                                u.set_floats(0, bins)
                                u.set_float(24, music_beat_t.get())
                                let (c1, _) = track_colors(music_track.get())
                                u.set_rgb(25, c1)
                              },
                            ),
                            @ui_dsl.column(
                              gap=10.0,
                              align=@ui_protocol.Align::Start,
                              children=[
                                @ui_dsl.show(fn() { music_hero.get() }, fn() {
                                  album_badge(116.0, "album-cover-hero")
                                }),
                                @ui_dsl.text_dyn(
                                  fn() {
                                    let idx = music_track.get()
                                    if idx >= 0 && idx < tracks.length() {
                                      tracks[idx].1
                                    } else {
                                      "Midnight Aurora"
                                    }
                                  },
                                  size=18.0,
                                  weight=@ui_protocol.FontWeight::Bold,
                                  color=@ui_protocol.Color::hex(0xFFFFFFU),
                                ),
                                @ui_dsl.text_dyn(
                                  fn() {
                                    let st = if music_playing.get() {
                                      "Playing 120Hz (0 JS callbacks)"
                                    } else {
                                      "Paused (Idle 0Hz sleep)"
                                    }
                                    st
                                  },
                                  size=11.0,
                                  color=@ui_protocol.Color::hex(0xCBD5E1U),
                                ),
                              ],
                            ),
                          ],
                        ),
                        // Lower Frost Glass Synth & Transport Bar
                        @ui_dsl.row(
                          style=@ui_dsl.Style::of([
                            @ui_dsl.w_fill(),
                            @ui_dsl.h(92.0),
                            @ui_dsl.radius(14.0),
                            @ui_dsl.pad_xy(14.0, 10.0),
                            @ui_dsl.gap(16.0),
                            @ui_dsl.align(@ui_protocol.Align::Center),
                            @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                            @ui_dsl.frost_glass(
                              strength=0.55,
                              blur=16.0,
                              rim_intensity=0.38,
                              tint=@ui_protocol.Color::rgba(15, 23, 42, 0.52),
                            ),
                          ]),
                          test_id="music-deck",
                          children=[
                            @ui_dsl.row(
                              gap=12.0,
                              align=@ui_protocol.Align::Center,
                              children=[
                                @ui_dsl.column(
                                  gap=2.0,
                                  align=@ui_protocol.Align::Center,
                                  children=[
                                    @ui_shader.shader_box(
                                      effect=@ui_shader.knob_effect(),
                                      width=@ui_protocol.Size::Px(52.0),
                                      height=@ui_protocol.Size::Px(52.0),
                                      render_scale=0.6,
                                      test_id="music-knob-gain",
                                      params=fn(u) {
                                        u.set_float(0, music_gain.get())
                                        u.set_float(1, music_beat_t.get())
                                      },
                                    ),
                                    @ui_dsl.text(
                                      "GAIN",
                                      size=9.0,
                                      color=@ui_protocol.Color::hex(0xCBD5E1U),
                                    ),
                                  ],
                                ),
                                @ui_dsl.column(
                                  gap=2.0,
                                  align=@ui_protocol.Align::Center,
                                  children=[
                                    @ui_shader.shader_box(
                                      effect=@ui_shader.knob_effect(),
                                      width=@ui_protocol.Size::Px(52.0),
                                      height=@ui_protocol.Size::Px(52.0),
                                      render_scale=0.6,
                                      test_id="music-knob-filter",
                                      params=fn(u) {
                                        u.set_float(0, music_filter.get())
                                        u.set_float(1, music_beat_t.get())
                                        u.set_rgb(
                                          2,
                                          @ui_protocol.Color::hex(0xEC4899U),
                                        )
                                      },
                                    ),
                                    @ui_dsl.text(
                                      "FILTER",
                                      size=9.0,
                                      color=@ui_protocol.Color::hex(0xCBD5E1U),
                                    ),
                                  ],
                                ),
                                @ui_shader.shader_box(
                                  effect=@ui_shader.pad_effect(),
                                  width=@ui_protocol.Size::Px(48.0),
                                  height=@ui_protocol.Size::Px(48.0),
                                  render_scale=0.6,
                                  test_id="music-pad-beat",
                                  params=fn(u) {
                                    u.set_float(
                                      0,
                                      if music_playing.get() {
                                        1.0
                                      } else {
                                        0.25
                                      },
                                    )
                                    u.set_float(1, music_beat_t.get())
                                  },
                                ),
                              ],
                            ),
                            @ui_dsl.row(
                              gap=8.0,
                              align=@ui_protocol.Align::Center,
                              children=[
                                @ui_widgets.button(
                                  "Play / Pause",
                                  variant=@ui_widgets.ButtonVariant::Primary,
                                  test_id="music-play-btn",
                                  on_click=fn() {
                                    music_playing.set(!music_playing.peek())
                                  },
                                ),
                                @ui_widgets.button(
                                  "Next Track",
                                  variant=@ui_widgets.ButtonVariant::Secondary,
                                  test_id="music-next-btn",
                                  on_click=fn() {
                                    music_track.update(fn(i) { (i + 1) % 4 })
                                    music_beat_t.set(0.0)
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ])
    }

    let gpu_workbench_tab = fn() {
      // 1) RISC-V / Doom 320x200 StreamingSurface (FilterMode::Nearest + CRT Glass)
      let doom_sid = @engine_core.alloc_streaming_surface_id()
      let doom_rgba = @ui_gpu.render_retro_raycaster_rgba(
        width=320,
        height=200,
        time_s=0.42,
      )
      let _ = @engine_core.update_streaming_surface(
        doom_sid, 320, 200, doom_rgba,
      )

      // 2) Multi-Layer Infinite Paint Canvas (Normal + Additive neon glow layers)
      let paint_canvas = @ui_gpu.MultiLayerCanvas::new(width=280, height=148)
      let glow_l = paint_canvas.add_layer(
        "Neon Glow",
        blend_mode=@ui_gpu.LayerBlendMode::Additive,
        opacity=0.88,
      )
      let stroke1 : Array[@ui_gpu.StrokePoint] = []
      let stroke2 : Array[@ui_gpu.StrokePoint] = []
      for i in 0..<28 {
        let u = i.to_double() / 27.0
        let x = Float::from_double(22.0 + u * 236.0)
        let y1 = Float::from_double(
          74.0 + @math.sin(u * 6.283) * 38.0 + @math.cos(u * 12.56) * 10.0,
        )
        let y2 = Float::from_double(76.0 - @math.sin(u * 5.2 + 0.7) * 32.0)
        let p = Float::from_double(0.35 + @math.sin(u * 3.14159) * 0.85)
        stroke1.push({ x, y: y1, pressure: p, })
        stroke2.push({ x, y: y2, pressure: p * (0.85 : Float), })
      }
      paint_canvas.stroke_polyline(
        0,
        stroke1,
        color=@ui_protocol.Color::hex(0x06B6D4U),
        base_radius=6.5,
      )
      paint_canvas.stroke_polyline(
        glow_l,
        stroke2,
        color=@ui_protocol.Color::hex(0xEC4899U),
        base_radius=7.0,
        hardness=0.55,
      )

      // 3) 3D Particle Fluid Simulation Viewport (ExternalGpuTexture + Frost Glass HUD)
      let fluid_sim = @ui_gpu.FluidSim3D::new(
        width=280,
        height=148,
        particle_count=260,
        material=@ui_gpu.FluidMaterial::Water,
      )
      fluid_sim.apply_impulse(0.0, -0.35, strength=2.6)
      for _ in 0..<10 {
        fluid_sim.step(0.016)
      }

      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        // Top Row: RISC-V / Doom CRT Workbench + Live Register Panel
        @ui_dsl.row(width=@ui_protocol.Size::Fill, gap=12.0, children=[
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(340.0),
              @ui_dsl.h(202.0),
              @ui_dsl.radius(14.0),
              @ui_dsl.pad(6.0),
              @ui_dsl.bg(@ui_protocol.Color::hex(0x060A12U)),
              @ui_dsl.border(1.0, @ui_protocol.Color::rgba(148, 163, 184, 0.25)),
            ]),
            test_id="gpu-crt-frame",
            children=[
              @ui_dsl.streaming_surface(
                surface_id=doom_sid,
                source_width=320,
                source_height=200,
                width=@ui_protocol.Size::Px(326.0),
                height=@ui_protocol.Size::Px(188.0),
                filter=@ui_protocol.FilterMode::Nearest,
                radius=10.0,
                effect=@ui_protocol.VisualEffect::CrtGlass(
                  scanlines=140.0,
                  curvature=0.52,
                  vignette=0.62,
                ),
                test_id="gpu-doom-surface",
              ),
            ],
          ),
          @ui_widgets.card(
            width=@ui_protocol.Size::Px(432.0),
            height=@ui_protocol.Size::Px(202.0),
            gap=8.0,
            test_id="gpu-rv32-regs",
            children=[
              @ui_dsl.row(
                width=@ui_protocol.Size::Fill,
                justify=@ui_protocol.Justify::SpaceBetween,
                align=@ui_protocol.Align::Center,
                children=[
                  heading_text("RV32IM Workbench", 14.0),
                  @ui_widgets.badge(
                    "0 Atlas Evictions",
                    variant=@ui_widgets.BadgeVariant::Success,
                  ),
                ],
              ),
              body_text_dyn(
                fn() { "320x200 Nearest StreamingSurface + CRT Glass" },
                true,
              ),
              @ui_widgets.divider(),
              @ui_dsl.row(width=@ui_protocol.Size::Fill, gap=14.0, children=[
                @ui_dsl.column(gap=4.0, children=[
                  @ui_dsl.text(
                    "PC   0x80004A1C",
                    size=11.0,
                    color=@ui_protocol.Color::hex(0x34D399U),
                  ),
                  @ui_dsl.text(
                    "SP   0x801FFEC0",
                    size=11.0,
                    color=@ui_protocol.Color::hex(0x38BDF8U),
                  ),
                  @ui_dsl.text(
                    "RA   0x80001248",
                    size=11.0,
                    color=@ui_protocol.Color::hex(0xCBD5E1U),
                  ),
                ]),
                @ui_dsl.column(gap=4.0, children=[
                  @ui_dsl.text(
                    "A0   0x00000140  (320px)",
                    size=11.0,
                    color=@ui_protocol.Color::hex(0xFBBF24U),
                  ),
                  @ui_dsl.text(
                    "A1   0x000000C8  (200px)",
                    size=11.0,
                    color=@ui_protocol.Color::hex(0xFBBF24U),
                  ),
                  @ui_dsl.text(
                    "GEN  #\{@engine_core.current_device_generation()} (Valid)",
                    size=11.0,
                    color=@ui_protocol.Color::hex(0xA78BFAU),
                  ),
                ]),
              ]),
            ],
          ),
        ]),
        // Bottom Row: Multi-Layer Infinite Paint Canvas + 3D Fluid Viewport with Frost Glass HUD
        @ui_dsl.row(width=@ui_protocol.Size::Fill, gap=12.0, children=[
          @ui_widgets.card(
            width=@ui_protocol.Size::Px(386.0),
            gap=8.0,
            test_id="gpu-paint-card",
            children=[
              @ui_dsl.row(
                width=@ui_protocol.Size::Fill,
                justify=@ui_protocol.Justify::SpaceBetween,
                align=@ui_protocol.Align::Center,
                children=[
                  heading_text("Multi-Layer Paint (ui_gpu)", 13.0),
                  @ui_widgets.badge(
                    "Additive + Pressure",
                    variant=@ui_widgets.BadgeVariant::Accent,
                  ),
                ],
              ),
              @ui_gpu.gpu_paint_canvas(
                canvas=paint_canvas,
                width=@ui_protocol.Size::Px(356.0),
                height=@ui_protocol.Size::Px(148.0),
                radius=10.0,
                test_id="gpu-paint-viewport",
              ),
            ],
          ),
          @ui_widgets.card(
            width=@ui_protocol.Size::Px(386.0),
            gap=8.0,
            test_id="gpu-fluid-card",
            children=[
              @ui_dsl.row(
                width=@ui_protocol.Size::Fill,
                justify=@ui_protocol.Justify::SpaceBetween,
                align=@ui_protocol.Align::Center,
                children=[
                  heading_text("3D Fluid Viewport (ExternalGpuTexture)", 13.0),
                  @ui_widgets.badge(
                    "260 Particles",
                    variant=@ui_widgets.BadgeVariant::Accent,
                  ),
                ],
              ),
              @ui_dsl.column(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w(356.0),
                  @ui_dsl.h(148.0),
                  @ui_dsl.radius(10.0),
                  @ui_dsl.clip_overflow(enabled=true),
                ]),
                children=[
                  @ui_gpu.fluid_viewport(
                    sim=fluid_sim,
                    width=@ui_protocol.Size::Px(356.0),
                    height=@ui_protocol.Size::Px(148.0),
                    radius=10.0,
                    test_id="gpu-fluid-viewport",
                    children=[
                      @ui_dsl.overlay(
                        position=@ui_protocol.PositionMode::Absolute,
                        top=8.0,
                        left=8.0,
                        z_index=5,
                        style=@ui_dsl.Style::of([
                          @ui_dsl.pad_xy(10.0, 4.0),
                          @ui_dsl.radius(12.0),
                          @ui_dsl.frost_glass(
                            strength=0.45,
                            blur=12.0,
                            rim_intensity=0.35,
                            tint=@ui_protocol.Color::rgba(15, 23, 42, 0.55),
                          ),
                        ]),
                        children=[
                          @ui_dsl.text(
                            "Water Sim • SharedGpuDevice HUD",
                            size=10.0,
                            weight=@ui_protocol.FontWeight::Bold,
                            color=@ui_protocol.Color::hex(0xF8FAFCU),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ]),
      ])
    }

    let tab_view = @ui_widgets.tabs(
      active_tab,
      [
        @ui_widgets.TabItem::new(id="controls", label="Controls", controls_tab),
        @ui_widgets.TabItem::new(id="glass", label="Glass & FX", glass_fx_tab),
        @ui_widgets.TabItem::new(
          id="music",
          label="Music Player",
          music_player_tab,
        ),
        @ui_widgets.TabItem::new(id="gpu", label="CRT & GPU", gpu_workbench_tab),
        @ui_widgets.TabItem::new(
          id="vectors",
          label="SVG & Lottie",
          vectors_tab,
        ),
        @ui_widgets.TabItem::new(id="accordion", label="Badges", accordion_tab),
        @ui_widgets.TabItem::new(id="inputs", label="Inputs", inputs_tab),
      ],
      test_id="showcase-tabs",
    )

    let dialog_cursor = @ui_widgets.modal(
      modal_cursor_open,
      title="Modal (From Cursor)",
      width=460.0,
      animation=@ui_widgets.ModalAnimation::FromCursor,
      test_id="showcase-modal",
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
      test_id="showcase-modal-center",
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

    let root_style = @ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.pad(if frameless { 0.0 } else { 18.0 }),
      @ui_dsl.gap(if frameless { 0.0 } else { 14.0 }),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ])
    let root_children : Array[@ui_dsl.Node] = if frameless {
      let titlebar = @ui_dsl.window_drag_region(
        height=38.0,
        test_id="showcase-titlebar",
        children=[
          heading_text("Kaguya Showcase (Frameless)", 13.0),
          @ui_dsl.row(gap=4.0, children=[
            @ui_dsl.window_control_button(
              @ui_protocol.WindowControl::Minimize,
              "-",
              test_id="showcase-win-min",
            ),
            @ui_dsl.window_control_button(
              @ui_protocol.WindowControl::Maximize,
              "[]",
              test_id="showcase-win-max",
            ),
            @ui_dsl.window_control_button(
              @ui_protocol.WindowControl::Close,
              "X",
              test_id="showcase-win-close",
            ),
          ]),
        ],
      )
      [
        titlebar,
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.flex_grow(1.0),
            @ui_dsl.pad(18.0),
            @ui_dsl.gap(14.0),
          ]),
          children=[header, tab_view, dialog_cursor, dialog_center],
        ),
      ]
    } else {
      [header, tab_view, dialog_cursor, dialog_center]
    }
    @ui_dsl.column(
      style=root_style,
      test_id="showcase-window-root",
      children=root_children,
    )
  })
}

///|
fn main {
  let cli = parse_cli(@env.args())
  let os_dark = @platform_window.system_prefers_dark_theme()
  let theme_pref_key = @ui_reactive.use_signal(cli.theme_arg)
  let quality_key = @ui_reactive.use_signal("full")
  let system_dark = @ui_reactive.use_signal(os_dark)
  let initial_tokens = @ui_dsl.ThemeTokens::resolve(
    pref_from_key(cli.theme_arg),
    system_dark=os_dark,
  )
  let theme = @ui_reactive.use_signal(initial_tokens)
  let active_win : Ref[@platform_window.NativeWindow?] = Ref(None)
  let active_app : Ref[@engine_core.HeadlessApp?] = Ref(None)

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
        quality_key~,
        initial_tab=cli.initial_tab,
        initial_modal_open=cli.open_modal,
        frameless=cli.frameless,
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
        quality_key~,
        initial_tab=cli.initial_tab,
        initial_modal_open=cli.open_modal,
        frameless=cli.frameless,
      )
      // Sync native OS titlebar whenever resolved theme mode changes.
      let _ = @ui_reactive.use_effect(fn() {
        let is_dark = theme.get().mode == @ui_dsl.ThemeMode::Dark
        if active_win.val is Some(w) {
          w.set_dark_titlebar(is_dark)
        }
      })
      // Sync 3-tier EffectQuality when toggled in the Glass & FX tab.
      let _ = @ui_reactive.use_effect(fn() {
        let q = match quality_key.get() {
          "reduced" => @ui_protocol.EffectQuality::Reduced
          "minimal" => @ui_protocol.EffectQuality::Minimal
          _ => @ui_protocol.EffectQuality::Full
        }
        if active_app.val is Some(a) {
          a.set_effect_quality(q)
        }
        if active_win.val is Some(w) {
          w.set_effect_quality(q)
        }
      })
      node
    },
    title="Kaguya — Theme, Widgets, Glass FX, SVG & Lottie Showcase",
    width=820,
    height=640,
    headless=cli.headless,
    renderer=cli.renderer,
    title_bar_style=if cli.frameless {
      @platform_window.TitleBarStyle::Hidden
    } else {
      @platform_window.TitleBarStyle::Native
    },
    bg_provider=Some(fn() { theme.peek().bg_canvas }),
    on_ready=fn(win, app) {
      active_win.val = Some(win)
      active_app.val = Some(app)
      win.set_dark_titlebar(theme.peek().mode == @ui_dsl.ThemeMode::Dark)
      let info = win.renderer_info()
      println(
        "[kaguya showcase] renderer=\{info.backend_name} adapter=\{info.gpu_adapter}",
      )
    },
    on_theme_change=fn(is_dark) { system_dark.set(is_dark) },
  )
}
