///|
fn drawer_option_pill(
  label_fn : () -> String,
  a11y_label : String,
  test_id : String,
  is_active : () -> Bool,
  on_click : () -> Unit,
) -> @ui_dsl.Node {
  let txt = themed_text_dyn(
    label_fn,
    size=12.5,
    weight=@ui_protocol.FontWeight::Medium,
    color_fn=fn(t) {
      if is_active() {
        t.text_on_accent
      } else {
        t.text_primary
      }
    },
    weight_fn=fn() {
      if is_active() {
        @ui_protocol.FontWeight::SemiBold
      } else {
        @ui_protocol.FontWeight::Medium
      }
    },
  )
  let pill = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.shrinkable(),
      @ui_dsl.pad_xy(10.0, 8.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if is_active() {
          t.accent_primary
        } else {
          t.bg_surface_secondary
        }
      }),
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if is_active() {
          (1.0, t.accent_primary)
        } else {
          (1.0, t.border_subtle)
        }
      }),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
    ]),
    test_id~,
    children=[txt],
  )
  bind_clickable(pill, a11y_label, selected=is_active, on_click)
}

///|
/// Floating bottom-right Theme Editor FAB + slide-over live Theme & Visual customization Drawer.
pub fn theme_editor_overlay(ctx : @core.StudioContext) -> @ui_dsl.Node {
  let fab_icon = @ui_svg.svg_icon(
    @ui_svg.icon_iconify_sparkles(),
    size=20.0,
    follow_theme=true,
    label="Theme Editor",
  )
  let fab_btn = bind_clickable(
    @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Fixed,
      right=24.0,
      bottom=24.0,
      z_index=500,
      style=@ui_dsl.Style::of([
        @ui_dsl.w(48.0),
        @ui_dsl.h(48.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.radius(24.0),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
        @ui_dsl.border_dyn(fn() { (1.5, @ui_dsl.use_theme().accent_primary) }),
        @ui_dsl.shadow(
          @ui_protocol.BoxShadow::new(
            offset_y=6.0,
            blur=18.0,
            color=@ui_protocol.Color::rgba(15, 23, 42, 0.28),
          ),
        ),
        @ui_dsl.animate(@ui_protocol.Transition::snappy()),
      ]),
      test_id="theme-editor-fab",
      children=[fab_icon],
    ),
    "Open Theme Editor",
    fn() { ctx.theme_drawer_open.set(true) },
  )

  let drawer_title = @ui_reactive.untracked(fn() { ctx.t("theme_editor.title") })

  let drawer_node = @ui_widgets.drawer(
    ctx.theme_drawer_open,
    title=drawer_title,
    side=@ui_widgets.DrawerSide::Right,
    size=340.0,
    test_id="theme-editor-drawer",
    children=fn() {
      // 1. Theme Mode selector (System / Light / Dark)
      let mode_section = @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        children=[
          themed_text_dyn(
            fn() { ctx.t("theme_editor.mode") },
            size=13.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_primary },
          ),
          @ui_dsl.row(width=@ui_protocol.Size::Fill, gap=6.0, children=[
            drawer_option_pill(
              fn() { ctx.t("theme.system") },
              "System Theme",
              "theme-mode-system",
              fn() { ctx.theme_pref.get() == @ui_dsl.ThemePreference::System },
              fn() { ctx.set_theme_pref(@ui_dsl.ThemePreference::System) },
            ),
            drawer_option_pill(
              fn() { ctx.t("theme.light") },
              "Light Theme",
              "theme-mode-light",
              fn() { ctx.theme_pref.get() == @ui_dsl.ThemePreference::Light },
              fn() { ctx.set_theme_pref(@ui_dsl.ThemePreference::Light) },
            ),
            drawer_option_pill(
              fn() { ctx.t("theme.dark") },
              "Dark Theme",
              "theme-mode-dark",
              fn() { ctx.theme_pref.get() == @ui_dsl.ThemePreference::Dark },
              fn() { ctx.set_theme_pref(@ui_dsl.ThemePreference::Dark) },
            ),
          ]),
        ],
      )

      // 2. Accent Preset selector (Emerald / Ocean / Violet / Amber)
      let preset_cards : Array[@ui_dsl.Node] = []
      for preset in @core.StudioPreset::all() {
        let p = preset
        let is_active = fn() -> Bool { ctx.preset.get() == p }
        let swatch = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(14.0),
            @ui_dsl.h(14.0),
            @ui_dsl.radius(7.0),
            @ui_dsl.bg_dyn(fn() {
              @ui_protocol.Color::hex(p.accent_hex(ctx.is_dark()))
            }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
        )
        let lbl = themed_text_dyn(
          fn() { p.label(ctx.is_zh()) },
          size=12.5,
          weight=@ui_protocol.FontWeight::Medium,
          color_fn=fn(t) {
            if is_active() {
              t.accent_primary
            } else {
              t.text_primary
            }
          },
          weight_fn=fn() {
            if is_active() {
              @ui_protocol.FontWeight::SemiBold
            } else {
              @ui_protocol.FontWeight::Medium
            }
          },
        )
        let card = bind_clickable(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad_xy(10.0, 9.0),
              @ui_dsl.gap(8.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
              @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
              @ui_dsl.bg_dyn(fn() {
                let t = @ui_dsl.use_theme()
                if is_active() {
                  color_alpha(t.accent_primary, b'\x22')
                } else {
                  t.bg_surface_secondary
                }
              }),
              @ui_dsl.border_dyn(fn() {
                let t = @ui_dsl.use_theme()
                if is_active() {
                  (1.5, t.accent_primary)
                } else {
                  (1.0, t.border_subtle)
                }
              }),
              @ui_dsl.animate(@ui_protocol.Transition::snappy()),
            ]),
            test_id="theme-preset-" + p.id(),
            children=[swatch, lbl],
          ),
          p.label(false),
          selected=is_active,
          fn() { ctx.set_preset(p) },
        )
        preset_cards.push(card)
      }
      let preset_section = @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        children=[
          themed_text_dyn(
            fn() { ctx.t("theme_editor.preset") },
            size=13.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_primary },
          ),
          @ui_dsl.grid(
            columns=[
              @ui_protocol.GridTrack::Fr(1.0),
              @ui_protocol.GridTrack::Fr(1.0),
            ],
            gap=8.0,
            row_gap=8.0,
            width=@ui_protocol.Size::Fill,
            children=preset_cards,
          ),
        ],
      )

      // 3. Corner Radius Scale slider (0.5 to 1.6)
      let radius_section = @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        children=[
          @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
            themed_text_dyn(
              fn() { ctx.t("theme_editor.radius") },
              size=13.0,
              weight=@ui_protocol.FontWeight::SemiBold,
              color_fn=fn(t) { t.text_primary },
            ),
            themed_text_dyn(
              fn() { format_scale_1dp(ctx.radius_scale.get()) },
              size=12.5,
              weight=@ui_protocol.FontWeight::SemiBold,
              color_fn=fn(t) { t.accent_primary },
            ),
          ]),
          @ui_widgets.slider(
            ctx.radius_scale,
            min=0.5,
            max=1.6,
            step=0.1,
            width=288.0,
            label="Corner Radius Scale",
            test_id="theme-radius-slider",
            on_change=fn(v) { ctx.set_radius_scale(v) },
          ),
        ],
      )

      // 4. GPU Effect Quality selector (Auto / Low / Balanced / High)
      let quality_section = @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        children=[
          themed_text_dyn(
            fn() { ctx.t("theme_editor.quality") },
            size=13.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_primary },
          ),
          @ui_dsl.grid(
            columns=[
              @ui_protocol.GridTrack::Fr(1.0),
              @ui_protocol.GridTrack::Fr(1.0),
            ],
            gap=6.0,
            row_gap=6.0,
            width=@ui_protocol.Size::Fill,
            children=[
              drawer_option_pill(
                fn() { if ctx.is_zh() { "自动" } else { "Auto" } },
                "Auto Effect Quality",
                "theme-quality-auto",
                fn() {
                  ctx.effect_quality.get() == @ui_protocol.EffectQuality::Auto
                },
                fn() {
                  ctx.set_effect_quality(@ui_protocol.EffectQuality::Auto)
                },
              ),
              drawer_option_pill(
                fn() { if ctx.is_zh() { "低画质" } else { "Low" } },
                "Low Effect Quality",
                "theme-quality-low",
                fn() {
                  ctx.effect_quality.get() ==
                  @ui_protocol.EffectQuality::Minimal
                },
                fn() {
                  ctx.set_effect_quality(@ui_protocol.EffectQuality::Minimal)
                },
              ),
              drawer_option_pill(
                fn() { if ctx.is_zh() { "均衡" } else { "Balanced" } },
                "Balanced Effect Quality",
                "theme-quality-balanced",
                fn() {
                  ctx.effect_quality.get() ==
                  @ui_protocol.EffectQuality::Reduced
                },
                fn() {
                  ctx.set_effect_quality(@ui_protocol.EffectQuality::Reduced)
                },
              ),
              drawer_option_pill(
                fn() { if ctx.is_zh() { "高画质" } else { "High" } },
                "High Effect Quality",
                "theme-quality-high",
                fn() {
                  ctx.effect_quality.get() == @ui_protocol.EffectQuality::Full
                },
                fn() {
                  ctx.set_effect_quality(@ui_protocol.EffectQuality::Full)
                },
              ),
            ],
          ),
        ],
      )

      // 5. Reset Theme button
      let reset_btn = bind_clickable(
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad_xy(12.0, 9.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border) }),
            @ui_dsl.animate(@ui_protocol.Transition::snappy()),
          ]),
          test_id="theme-reset-btn",
          children=[
            themed_text_dyn(
              fn() { ctx.t("theme_editor.reset") },
              size=13.0,
              weight=@ui_protocol.FontWeight::Medium,
              color_fn=fn(t) { t.text_primary },
            ),
          ],
        ),
        "Reset Theme",
        fn() {
          ctx.reset_theme()
          let msg = @ui_reactive.untracked(fn() { ctx.t("theme_editor.reset") })
          ctx.message(msg, variant=@ui_widgets.ToastVariant::Info)
        },
      )

      let body = @ui_dsl.column(
        style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(14.0)]),
        children=[
          mode_section,
          preset_section,
          radius_section,
          quality_section,
          @ui_widgets.divider(),
          reset_btn,
        ],
      )

      [body]
    },
  )

  @ui_dsl.group(children=[fab_btn, drawer_node])
}
