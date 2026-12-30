///|
/// Build a clean, lightweight layout + continuous 120Hz `engine_core` spring/tween animation scene.
/// ~40 live nodes: header bar, 3 summary cards with rounded borders & subtle shadow,
/// spring-animated floating pill/orb track, animated progress bar, and animated SVG spinner.
pub fn build_simple_scene(
  phase : @ui_reactive.Signal[Bool],
  theme : @ui_reactive.Signal[@ui_dsl.ThemeTokens],
) -> @ui_dsl.Node {
  let spring_tr = @ui_protocol.Transition::spring_duration(
    duration_s=0.65,
    bounce=0.22,
  )
  let color_tr = @ui_protocol.Transition::Tween(
    duration_ms=520.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  @ui_dsl.provide_theme(theme, fn() {
    let t0 = @ui_dsl.use_theme_peek()
    let metric_card = fn(
      idx : Int32,
      title : String,
      value_a : String,
      value_b : String,
      accent_a : @ui_protocol.Color,
      accent_b : @ui_protocol.Color,
    ) -> @ui_dsl.Node {
      let card_style = @ui_dsl.Style::of([
        @ui_dsl.flex_grow(1.0),
        @ui_dsl.pad(18.0),
        @ui_dsl.gap(10.0),
        @ui_dsl.radius(14.0),
        @ui_dsl.border_width(1.0),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        @ui_dsl.border_color_dyn(fn() {
          if phase.get() {
            accent_a
          } else {
            accent_b
          }
        }),
        @ui_dsl.shadow(
          @ui_protocol.BoxShadow::new(
            offset_x=0.0,
            offset_y=6.0,
            blur=16.0,
            color=@ui_protocol.Color::rgba(15, 23, 42, 0.14),
          ),
        ),
        @ui_dsl.transform_dyn(fn() {
          let shift = if phase.get() {
            Float::from_int(idx - 1) * (4.0 : Float)
          } else {
            Float::from_int(1 - idx) * (4.0 : Float)
          }
          let dy = if phase.get() { (-4.0 : Float) } else { (4.0 : Float) }
          @ui_protocol.Transform2D::translate(shift, dy)
        }),
        @ui_dsl.animate(spring_tr),
      ])
      @ui_dsl.column(style=card_style, test_id="simple-card-\{idx}", children=[
        @ui_dsl.text(title, size=13.0, color=t0.text_muted),
        @ui_dsl.text_dyn(
          fn() { if phase.get() { value_a } else { value_b } },
          size=26.0,
          weight=@ui_protocol.FontWeight::Bold,
          color=t0.text_primary,
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(8.0),
          radius=4.0,
          bg=t0.bg_surface_secondary,
          children=[
            @ui_dsl.column(
              style=@ui_dsl.Style::of([
                @ui_dsl.h(8.0),
                @ui_dsl.radius(4.0),
                @ui_dsl.bg_dyn(fn() {
                  if phase.get() {
                    accent_a
                  } else {
                    accent_b
                  }
                }),
                @ui_dsl.layout_dyn(fn() {
                  let w = if phase.get() {
                    (120.0 : Float) + Float::from_int(idx) * (48.0 : Float)
                  } else {
                    (260.0 : Float) - Float::from_int(idx) * (36.0 : Float)
                  }
                  {
                    ..@ui_protocol.LayoutStyle::empty(),
                    width: Some(@ui_protocol.Size::Px(w)),
                    height: Some(@ui_protocol.Size::Px(8.0)),
                  }
                }),
                @ui_dsl.animate(spring_tr),
              ]),
            ),
          ],
        ),
      ])
    }

    let orb_style = @ui_dsl.Style::of([
      @ui_dsl.w(96.0),
      @ui_dsl.h(96.0),
      @ui_dsl.radius_dyn(fn() {
        if phase.get() {
          (48.0 : Float)
        } else {
          (18.0 : Float)
        }
      }),
      @ui_dsl.bg_dyn(fn() {
        if phase.get() {
          @ui_protocol.Color::hex(0x4F46E5U)
        } else {
          @ui_protocol.Color::hex(0x06B6D4U)
        }
      }),
      @ui_dsl.opacity_dyn(fn() {
        if phase.get() {
          (1.0 : Float)
        } else {
          (0.84 : Float)
        }
      }),
      @ui_dsl.shadow(
        @ui_protocol.BoxShadow::new(
          offset_x=0.0,
          offset_y=12.0,
          blur=28.0,
          color=@ui_protocol.Color::rgba(79, 70, 229, 0.35),
        ),
      ),
      @ui_dsl.transform_dyn(fn() {
        if phase.get() {
          @ui_protocol.Transform2D::translate_scale(540.0, 0.0, 1.12, 1.12)
        } else {
          @ui_protocol.Transform2D::translate_scale(0.0, 0.0, 0.92, 0.92)
        }
      }),
      @ui_dsl.animate(spring_tr),
    ])

    let badge_style = @ui_dsl.Style::of([
      @ui_dsl.pad_xy(12.0, 6.0),
      @ui_dsl.radius(999.0),
      @ui_dsl.bg_dyn(fn() {
        if phase.get() {
          @ui_protocol.Color::rgba(99, 102, 241, 0.18)
        } else {
          @ui_protocol.Color::rgba(16, 185, 129, 0.18)
        }
      }),
      @ui_dsl.animate(color_tr),
    ])

    @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h_fill(),
        @ui_dsl.pad(28.0),
        @ui_dsl.gap(24.0),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
      ]),
      test_id="simple-bench-root",
      children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          children=[
            @ui_dsl.row(gap=12.0, align=@ui_protocol.Align::Center, children=[
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_loading_loop(),
                size=28.0,
                color=@ui_protocol.Color::hex(0x6366F1U),
                label="Bench Spinner",
              ),
              @ui_dsl.column(gap=2.0, children=[
                @ui_dsl.text(
                  "Kaguya Benchmark · 简单布局 + 弹簧动画 (Simple)",
                  size=20.0,
                  weight=@ui_protocol.FontWeight::Bold,
                  color=t0.text_primary,
                ),
                @ui_dsl.text(
                  "Lightweight flex layout with 120Hz engine_core spring & color transitions",
                  size=13.0,
                  color=t0.text_muted,
                ),
              ]),
            ]),
            @ui_dsl.row(style=badge_style, children=[
              @ui_dsl.text_dyn(
                fn() {
                  if phase.get() {
                    "Phase A · Active"
                  } else {
                    "Phase B · Return"
                  }
                },
                size=12.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                color=t0.text_primary,
              ),
            ]),
          ],
        ),
        @ui_dsl.row(width=@ui_protocol.Size::Fill, gap=16.0, children=[
          metric_card(
            0,
            "Frame Pacing / 帧节奏",
            "120 Hz",
            "Spring",
            @ui_protocol.Color::hex(0x6366F1U),
            @ui_protocol.Color::hex(0x06B6D4U),
          ),
          metric_card(
            1,
            "Render Pipeline / 渲染管线",
            "Instanced",
            "SDF 2D",
            @ui_protocol.Color::hex(0x10B981U),
            @ui_protocol.Color::hex(0xF59E0BU),
          ),
          metric_card(
            2,
            "Animation Tracks / 动画轨道",
            "SoA Arena",
            "Zero Alloc",
            @ui_protocol.Color::hex(0xEC4899U),
            @ui_protocol.Color::hex(0x8B5CF6U),
          ),
        ]),
        @ui_dsl.column(
          width=@ui_protocol.Size::Fill,
          flex_grow=1.0,
          padding=@ui_protocol.Edge::all(24.0),
          radius=16.0,
          border_width=1.0,
          border_color=t0.border,
          bg=t0.bg_surface,
          justify=@ui_protocol.Justify::Center,
          gap=18.0,
          children=[
            @ui_dsl.text(
              "Continuous Spring Motion Track (Translate + Scale + Radius + Color + Shadow)",
              size=14.0,
              weight=@ui_protocol.FontWeight::SemiBold,
              color=t0.text_secondary,
            ),
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              height=@ui_protocol.Size::Px(120.0),
              padding=@ui_protocol.Edge::all(12.0),
              radius=14.0,
              bg=t0.bg_surface_secondary,
              align=@ui_protocol.Align::Center,
              children=[
                @ui_dsl.column(style=orb_style, test_id="simple-spring-orb"),
              ],
            ),
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              gap=12.0,
              align=@ui_protocol.Align::Center,
              children=[
                @ui_dsl.text("Pipeline Load:", size=13.0, color=t0.text_muted),
                @ui_widgets.progress_bar(
                  fn() {
                    if phase.get() {
                      (82.0 : Float)
                    } else {
                      (28.0 : Float)
                    }
                  },
                  max=100.0,
                  width=420.0,
                  height=10.0,
                  test_id="simple-progress",
                ),
              ],
            ),
          ],
        ),
      ],
    )
  })
}

///|
fn accent_palette(idx : Int32) -> (@ui_protocol.Color, @ui_protocol.Color) {
  match idx % 6 {
    0 =>
      (@ui_protocol.Color::hex(0x6366F1U), @ui_protocol.Color::hex(0x818CF8U))
    1 =>
      (@ui_protocol.Color::hex(0x06B6D4U), @ui_protocol.Color::hex(0x22D3EEU))
    2 =>
      (@ui_protocol.Color::hex(0x10B981U), @ui_protocol.Color::hex(0x34D399U))
    3 =>
      (@ui_protocol.Color::hex(0xF59E0BU), @ui_protocol.Color::hex(0xFBBF24U))
    4 =>
      (@ui_protocol.Color::hex(0xEC4899U), @ui_protocol.Color::hex(0xF472B6U))
    _ =>
      (@ui_protocol.Color::hex(0x8B5CF6U), @ui_protocol.Color::hex(0xA78BFAU))
  }
}

///|
/// Build a very complex, production-scale desktop studio UI with dense nested layouts & animations.
/// Includes:
/// - Left navigation sidebar (14 items with animated active highlight, badges, borders)
/// - Top toolbar with animated status pills, CJK+Latin text, buttons, and theme-reactive surface
/// - 4-column CSS Grid of KPI cards with analytic `BoxShadow`, animated progress bars & transforms
/// - Live animated vector strip: 2 `ui_svg.canvas(animate=true)` charts + `ui_lottie.lottie_view` + 4 `svg_animated`
/// - Dense 6-column CSS Grid of `card_count` (default 36) animated service/telemetry cards with rounded
///   corners, borders, soft shadows, status dots, badges, animated bars, and spring transform/color/opacity
/// - Floating `PositionMode::Fixed` Z-index=500 notification toast with `BoxShadow` & spring animation
/// All visible inside a 1280x720 viewport (~650+ live nodes, 150+ simultaneous animation tracks).
pub fn build_complex_scene(
  phase : @ui_reactive.Signal[Bool],
  theme : @ui_reactive.Signal[@ui_dsl.ThemeTokens],
  card_count~ : Int32 = 36,
) -> @ui_dsl.Node {
  let spring_tr = @ui_protocol.Transition::spring_duration(
    duration_s=0.68,
    bounce=0.18,
  )
  let color_tr = @ui_protocol.Transition::Tween(
    duration_ms=540.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  @ui_dsl.provide_theme(theme, fn() {
    let t0 = @ui_dsl.use_theme_peek()

    // 1. Sidebar navigation (14 items)
    let nav_labels = [
      "总览 Overview", "节点集群 Nodes", "管线 Pipeline", "动画轨道 Tracks",
      "图集 Atlas", "布局 Layout", "着色器 Shader", "内存 Memory", "日志 Logs",
      "告警 Alerts", "指标 Metrics", "网络 Network", "插件 Plugins", "设置 Settings",
    ]
    let nav_children : Array[@ui_dsl.Node] = [
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Center,
        gap=8.0,
        padding=@ui_protocol.Edge::only(bottom=6.0),
        children=[
          @ui_svg.svg_icon(
            @ui_svg.icon_iconify_sparkles(),
            size=18.0,
            color=@ui_protocol.Color::hex(0x6366F1U),
          ),
          @ui_dsl.text(
            "Kaguya Studio",
            size=14.0,
            weight=@ui_protocol.FontWeight::Bold,
            color=t0.text_primary,
          ),
        ],
      ),
    ]
    for i in 0..<nav_labels.length() {
      let idx = i
      let is_active_a = idx == 0
      let is_active_b = idx == 3
      let item_style = @ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(32.0),
        @ui_dsl.pad_xy(8.0, 4.0),
        @ui_dsl.radius(8.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        @ui_dsl.bg_dyn(fn() {
          let active = if phase.get() { is_active_a } else { is_active_b }
          if active {
            @ui_protocol.Color::rgba(99, 102, 241, 0.22)
          } else {
            @ui_dsl.use_theme().bg_surface
          }
        }),
        @ui_dsl.animate(color_tr),
      ])
      let (dot_a, dot_b) = accent_palette(idx)
      nav_children.push(
        @ui_dsl.row(style=item_style, children=[
          @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
            @ui_dsl.column(
              style=@ui_dsl.Style::of([
                @ui_dsl.w(6.0),
                @ui_dsl.h(6.0),
                @ui_dsl.radius(3.0),
                @ui_dsl.bg_dyn(fn() { if phase.get() { dot_a } else { dot_b } }),
                @ui_dsl.animate(color_tr),
              ]),
            ),
            @ui_dsl.text(nav_labels[idx], size=11.0, color=t0.text_primary),
          ]),
          @ui_dsl.column(
            padding=@ui_protocol.Edge::symmetric(vertical=2.0, horizontal=5.0),
            radius=6.0,
            bg=t0.bg_surface_secondary,
            children=[
              @ui_dsl.text("\{idx * 3 + 4}", size=9.0, color=t0.text_muted),
            ],
          ),
        ]),
      )
    }

    let sidebar = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(176.0),
        @ui_dsl.h_fill(),
        @ui_dsl.pad(10.0),
        @ui_dsl.gap(4.0),
        @ui_dsl.radius(12.0),
        @ui_dsl.border_width(1.0),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        @ui_dsl.border_color_dyn(fn() { @ui_dsl.use_theme().border }),
        @ui_dsl.shadow(
          @ui_protocol.BoxShadow::new(
            offset_x=0.0,
            offset_y=4.0,
            blur=14.0,
            color=@ui_protocol.Color::rgba(0, 0, 0, 0.14),
          ),
        ),
        @ui_dsl.animate(color_tr),
      ]),
      test_id="complex-sidebar",
      children=nav_children,
    )

    // 2. Top toolbar
    let topbar = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(44.0),
        @ui_dsl.pad_xy(14.0, 6.0),
        @ui_dsl.radius(10.0),
        @ui_dsl.border_width(1.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        @ui_dsl.border_color_dyn(fn() { @ui_dsl.use_theme().border }),
        @ui_dsl.animate(color_tr),
      ]),
      children=[
        @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
          @ui_svg.svg_animated(
            @ui_svg.icon_line_md_loading_loop(),
            size=20.0,
            color=@ui_protocol.Color::hex(0x6366F1U),
          ),
          @ui_dsl.text(
            "Kaguya Complex UI Benchmark · 复杂界面+高密度动画压测",
            size=14.0,
            weight=@ui_protocol.FontWeight::Bold,
            color=t0.text_primary,
          ),
          @ui_widgets.badge(
            "\{card_count} Live Cards",
            variant=@ui_widgets.BadgeVariant::Accent,
          ),
        ]),
        @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
          @ui_svg.svg_animated(
            @ui_svg.icon_line_md_sun(),
            size=18.0,
            color=@ui_protocol.Color::hex(0xF59E0BU),
          ),
          @ui_svg.svg_animated(
            @ui_svg.icon_line_md_bell_alert(),
            size=18.0,
            color=@ui_protocol.Color::hex(0xEF4444U),
          ),
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.pad_xy(10.0, 4.0),
              @ui_dsl.radius(999.0),
              @ui_dsl.bg_dyn(fn() {
                if phase.get() {
                  @ui_protocol.Color::hex(0x4F46E5U)
                } else {
                  @ui_protocol.Color::hex(0x0D9488U)
                }
              }),
              @ui_dsl.animate(color_tr),
            ]),
            children=[
              @ui_dsl.text_dyn(
                fn() {
                  if phase.get() {
                    "SYNC · PEAK"
                  } else {
                    "SYNC · FLOW"
                  }
                },
                size=11.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                color=@ui_protocol.Color::hex(0xFFFFFFU),
              ),
            ],
          ),
        ]),
      ],
    )

    // 3. 4-Column KPI Grid + Animated Shadows & Progress Bars
    let kpi_defs = [
      ("吞吐 Throughput", "98.4k/s", "104.2k/s", 88.0, 62.0),
      ("渲染队列 Quads", "2,480", "2,612", 74.0, 91.0),
      ("动画轨道 Tracks", "180+", "210+", 66.0, 84.0),
      ("内存占用 RSS", "Stable", "ZeroGC", 42.0, 77.0),
    ]
    let kpi_cards : Array[@ui_dsl.Node] = []
    for i in 0..<kpi_defs.length() {
      let idx = i
      let (lbl, va, vb, pa, pb) = kpi_defs[idx]
      let (c_a, c_b) = accent_palette(idx)
      let kpi_style = @ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(68.0),
        @ui_dsl.pad_xy(12.0, 8.0),
        @ui_dsl.gap(4.0),
        @ui_dsl.radius(10.0),
        @ui_dsl.border_width(1.0),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        @ui_dsl.border_color_dyn(fn() { if phase.get() { c_a } else { c_b } }),
        @ui_dsl.shadow(
          @ui_protocol.BoxShadow::new(
            offset_x=0.0,
            offset_y=4.0,
            blur=12.0,
            color=@ui_protocol.Color::rgba(15, 23, 42, 0.16),
          ),
        ),
        @ui_dsl.transform_dyn(fn() {
          let dy = if (idx % 2 == 0) == phase.get() {
            (-2.5 : Float)
          } else {
            (2.5 : Float)
          }
          @ui_protocol.Transform2D::translate(0.0, dy)
        }),
        @ui_dsl.animate(spring_tr),
      ])
      kpi_cards.push(
        @ui_dsl.column(style=kpi_style, children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            justify=@ui_protocol.Justify::SpaceBetween,
            align=@ui_protocol.Align::Center,
            children=[
              @ui_dsl.text(lbl, size=10.0, color=t0.text_muted),
              @ui_dsl.text_dyn(
                fn() { if phase.get() { va } else { vb } },
                size=14.0,
                weight=@ui_protocol.FontWeight::Bold,
                color=t0.text_primary,
              ),
            ],
          ),
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(6.0),
            radius=3.0,
            bg=t0.bg_surface_secondary,
            children=[
              @ui_dsl.column(
                style=@ui_dsl.Style::of([
                  @ui_dsl.h(6.0),
                  @ui_dsl.radius(3.0),
                  @ui_dsl.bg_dyn(fn() { if phase.get() { c_a } else { c_b } }),
                  @ui_dsl.layout_dyn(fn() {
                    let frac = if phase.get() { pa } else { pb }
                    let w = Float::from_double(frac * 2.1)
                    {
                      ..@ui_protocol.LayoutStyle::empty(),
                      width: Some(@ui_protocol.Size::Px(w)),
                      height: Some(@ui_protocol.Size::Px(6.0)),
                    }
                  }),
                  @ui_dsl.animate(spring_tr),
                ]),
              ),
            ],
          ),
        ]),
      )
    }

    let kpi_grid = @ui_dsl.grid(
      width=@ui_protocol.Size::Fill,
      columns=[
        @ui_protocol.GridTrack::Fr(1.0),
        @ui_protocol.GridTrack::Fr(1.0),
        @ui_protocol.GridTrack::Fr(1.0),
        @ui_protocol.GridTrack::Fr(1.0),
      ],
      gap=10.0,
      children=kpi_cards,
    )

    // 4. Live Vector Strip: animated gradient wave canvas + animated spectrum bars + Lottie loader
    let wave_canvas = @ui_svg.canvas(
      width=480.0,
      height=76.0,
      animate=true,
      radius=8.0,
      label="Telemetry Wave",
      fn(surface, elapsed_ms) {
        let w = surface.width().to_double()
        let h = surface.height().to_double()
        surface.clear(color=@ui_protocol.Color::hex(0x0F172AU))
        let phase_rad = elapsed_ms * 0.0055
        let wave_pb = @ui_svg.PathBuilder::new()
        let fill_pb = @ui_svg.PathBuilder::new()
        let steps = 40
        for i in 0..<=steps {
          let u = i.to_double() / steps.to_double()
          let x = 8.0 + u * (w - 16.0)
          let env = @math.sin(u * 3.1415926535)
          let y = h * 0.5 +
            @math.sin(u * 14.0 + phase_rad) * 20.0 * env +
            @math.cos(u * 7.0 - phase_rad * 0.8) * 8.0 * env
          if i == 0 {
            wave_pb.move_to(x, y)
            fill_pb.move_to(x, h - 4.0)
            fill_pb.line_to(x, y)
          } else {
            wave_pb.line_to(x, y)
            fill_pb.line_to(x, y)
          }
        }
        fill_pb.line_to(w - 8.0, h - 4.0)
        fill_pb.close()
        surface.fill_path(
          fill_pb.build(),
          @ui_svg.VectorPaint::LinearGradient(
            x0=0.0,
            y0=8.0,
            x1=0.0,
            y1=h - 4.0,
            stops=[
              {
                offset: 0.0,
                color: @ui_protocol.Color::rgba(99, 102, 241, 0.36),
              },
              {
                offset: 1.0,
                color: @ui_protocol.Color::rgba(6, 182, 212, 0.04),
              },
            ],
          ),
        )
        surface.stroke_path(wave_pb.build(), {
          ..@ui_svg.StrokeStyle::solid(
            @ui_protocol.Color::hex(0x6366F1U),
            width=2.5,
          ),
          paint: @ui_svg.VectorPaint::LinearGradient(
            x0=8.0,
            y0=0.0,
            x1=w - 8.0,
            y1=0.0,
            stops=[
              { offset: 0.0, color: @ui_protocol.Color::hex(0x6366F1U), },
              { offset: 0.5, color: @ui_protocol.Color::hex(0x06B6D4U), },
              { offset: 1.0, color: @ui_protocol.Color::hex(0x10B981U), },
            ],
          ),
        })
        true
      },
    )

    let bar_canvas = @ui_svg.canvas(
      width=360.0,
      height=76.0,
      animate=true,
      radius=8.0,
      label="Load Spectrum",
      fn(surface, elapsed_ms) {
        let w = surface.width().to_double()
        let h = surface.height().to_double()
        surface.clear(color=@ui_protocol.Color::hex(0x0F172AU))
        let bars = 18
        let gap = 4.0
        let bar_w = (w - 16.0 - gap * (bars - 1).to_double()) / bars.to_double()
        let t = elapsed_ms * 0.004
        for i in 0..<bars {
          let fi = i.to_double()
          let frac = 0.25 + 0.65 * (0.5 + 0.5 * @math.sin(t + fi * 0.55))
          let bh = (h - 14.0) * frac
          let bx = 8.0 + fi * (bar_w + gap)
          let by = h - 7.0 - bh
          let col = if i % 3 == 0 {
            @ui_protocol.Color::hex(0x6366F1U)
          } else if i % 3 == 1 {
            @ui_protocol.Color::hex(0x06B6D4U)
          } else {
            @ui_protocol.Color::hex(0x10B981U)
          }
          surface.fill_rounded_rect(
            bx,
            by,
            bar_w,
            bh,
            3.0,
            @ui_svg.VectorPaint::Solid(col),
          )
        }
        true
      },
    )

    let vector_strip = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(92.0),
        @ui_dsl.pad_xy(12.0, 8.0),
        @ui_dsl.gap(12.0),
        @ui_dsl.radius(10.0),
        @ui_dsl.border_width(1.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        @ui_dsl.border_color_dyn(fn() { @ui_dsl.use_theme().border }),
        @ui_dsl.animate(color_tr),
      ]),
      children=[
        wave_canvas,
        bar_canvas,
        @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
          @ui_lottie.lottie_view(
            @ui_lottie.lottie_orbit_loader_json(),
            width=64.0,
            height=64.0,
            loop_anim=true,
            label="Lottie Orbit",
          ),
          @ui_dsl.column(gap=4.0, children=[
            @ui_dsl.text(
              "120Hz Vector + Lottie",
              size=11.0,
              weight=@ui_protocol.FontWeight::SemiBold,
              color=t0.text_primary,
            ),
            @ui_dsl.text(
              "Live RGBA atlas upload",
              size=10.0,
              color=t0.text_muted,
            ),
          ]),
        ]),
      ],
    )

    // 5. Dense 6-column animated card matrix (default 36 cards -> ~430+ nodes alone)
    let cards : Array[@ui_dsl.Node] = Array(capacity=card_count)
    for i in 0..<card_count {
      let idx = i
      let (c_a, c_b) = accent_palette(idx)
      let bar_a : Float = (28.0 : Float) + Float::from_int(idx * 17 % 85)
      let bar_b : Float = (118.0 : Float) - Float::from_int(idx * 13 % 75)
      let card_style = @ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(68.0),
        @ui_dsl.pad_xy(8.0, 6.0),
        @ui_dsl.gap(4.0),
        @ui_dsl.radius(8.0),
        @ui_dsl.border_width(1.0),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        @ui_dsl.border_color_dyn(fn() {
          if (idx % 2 == 0) == phase.get() {
            c_a
          } else {
            @ui_dsl.use_theme().border
          }
        }),
        @ui_dsl.opacity_dyn(fn() {
          if (idx % 3 == 0) == phase.get() {
            (1.0 : Float)
          } else {
            (0.86 : Float)
          }
        }),
        @ui_dsl.shadow(
          @ui_protocol.BoxShadow::new(
            offset_x=0.0,
            offset_y=2.0,
            blur=8.0,
            color=@ui_protocol.Color::rgba(15, 23, 42, 0.14),
          ),
        ),
        @ui_dsl.transform_dyn(fn() {
          let active = (idx % 2 == 0) == phase.get()
          let dx : Float = if active { (2.0 : Float) } else { (-2.0 : Float) }
          let dy : Float = if active { (-2.0 : Float) } else { (2.0 : Float) }
          let sc : Float = if active {
            (1.015 : Float)
          } else {
            (0.985 : Float)
          }
          @ui_protocol.Transform2D::translate_scale(dx, dy, sc, sc)
        }),
        @ui_dsl.animate(spring_tr),
      ])
      cards.push(
        @ui_dsl.column(style=card_style, children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            align=@ui_protocol.Align::Center,
            justify=@ui_protocol.Justify::SpaceBetween,
            children=[
              @ui_dsl.row(gap=5.0, align=@ui_protocol.Align::Center, children=[
                @ui_dsl.column(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(7.0),
                    @ui_dsl.h(7.0),
                    @ui_dsl.radius(4.0),
                    @ui_dsl.bg_dyn(fn() { if phase.get() { c_a } else { c_b } }),
                    @ui_dsl.animate(color_tr),
                  ]),
                ),
                @ui_dsl.text(
                  "Node #\{idx + 1}",
                  size=11.0,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  color=t0.text_primary,
                ),
              ]),
              @ui_dsl.column(
                padding=@ui_protocol.Edge::symmetric(
                  vertical=1.0,
                  horizontal=5.0,
                ),
                radius=4.0,
                bg=t0.bg_surface_secondary,
                children=[
                  @ui_dsl.text_dyn(
                    fn() {
                      if (idx % 2 == 0) == phase.get() {
                        "RUN"
                      } else {
                        "OK"
                      }
                    },
                    size=9.0,
                    color=t0.text_muted,
                  ),
                ],
              ),
            ],
          ),
          @ui_dsl.text(
            "集群负载 \{idx * 2 + 12}% · 延迟 \{idx % 9 + 1}ms",
            size=10.0,
            color=t0.text_secondary,
          ),
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(5.0),
            radius=3.0,
            bg=t0.bg_surface_secondary,
            children=[
              @ui_dsl.column(
                style=@ui_dsl.Style::of([
                  @ui_dsl.h(5.0),
                  @ui_dsl.radius(3.0),
                  @ui_dsl.bg_dyn(fn() { if phase.get() { c_a } else { c_b } }),
                  @ui_dsl.layout_dyn(fn() {
                    let w = if phase.get() { bar_a } else { bar_b }
                    {
                      ..@ui_protocol.LayoutStyle::empty(),
                      width: Some(@ui_protocol.Size::Px(w)),
                      height: Some(@ui_protocol.Size::Px(5.0)),
                    }
                  }),
                  @ui_dsl.animate(spring_tr),
                ]),
              ),
            ],
          ),
        ]),
      )
    }

    let card_grid = @ui_dsl.grid(
      width=@ui_protocol.Size::Fill,
      columns=[
        @ui_protocol.GridTrack::Fr(1.0),
        @ui_protocol.GridTrack::Fr(1.0),
        @ui_protocol.GridTrack::Fr(1.0),
        @ui_protocol.GridTrack::Fr(1.0),
        @ui_protocol.GridTrack::Fr(1.0),
        @ui_protocol.GridTrack::Fr(1.0),
      ],
      gap=8.0,
      row_gap=8.0,
      children=cards,
    )

    // 6. Floating Fixed Z-Index Overlay Toast with shadow & spring animation
    let toast = @ui_dsl.overlay(
      style=@ui_dsl.Style::of([
        @ui_dsl.position(@ui_protocol.PositionMode::Fixed),
        @ui_dsl.right(20.0),
        @ui_dsl.bottom(16.0),
        @ui_dsl.z_index(500),
        @ui_dsl.pad_xy(14.0, 10.0),
        @ui_dsl.radius(12.0),
        @ui_dsl.border_width(1.0),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
        @ui_dsl.border_color_dyn(fn() {
          if phase.get() {
            @ui_protocol.Color::hex(0x6366F1U)
          } else {
            @ui_protocol.Color::hex(0x10B981U)
          }
        }),
        @ui_dsl.opacity_dyn(fn() {
          if phase.get() {
            (0.98 : Float)
          } else {
            (0.86 : Float)
          }
        }),
        @ui_dsl.shadow(
          @ui_protocol.BoxShadow::new(
            offset_x=0.0,
            offset_y=8.0,
            blur=24.0,
            color=@ui_protocol.Color::rgba(0, 0, 0, 0.32),
          ),
        ),
        @ui_dsl.transform_dyn(fn() {
          if phase.get() {
            @ui_protocol.Transform2D::translate_scale(0.0, 0.0, 1.0, 1.0)
          } else {
            @ui_protocol.Transform2D::translate_scale(-12.0, -6.0, 0.96, 0.96)
          }
        }),
        @ui_dsl.animate(spring_tr),
      ]),
      test_id="complex-toast",
      children=[
        @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
          @ui_svg.svg_animated(
            @ui_svg.icon_line_md_confirm_circle(),
            size=18.0,
            color=@ui_protocol.Color::hex(0x10B981U),
          ),
          @ui_dsl.text_dyn(
            fn() {
              if phase.get() {
                "Overlay Z=500 · Spring Phase A"
              } else {
                "Overlay Z=500 · Spring Phase B"
              }
            },
            size=11.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=t0.text_primary,
          ),
        ]),
      ],
    )

    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h_fill(),
        @ui_dsl.pad(12.0),
        @ui_dsl.gap(12.0),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
        @ui_dsl.animate(color_tr),
      ]),
      test_id="complex-bench-root",
      children=[
        sidebar,
        @ui_dsl.column(flex_grow=1.0, height=@ui_protocol.Size::Fill, gap=8.0, children=[
          topbar, kpi_grid, vector_strip, card_grid,
        ]),
        toast,
      ],
    )
  })
}
