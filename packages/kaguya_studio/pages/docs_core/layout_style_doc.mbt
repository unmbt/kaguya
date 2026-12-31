///|
fn render_layout_style_doc(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh_toc = ctx.is_zh_peek()
  let toc : Array[(String, String)] = [
    ("flexbox-grid", bi(zh_toc, "Flexbox 与 2D CSS Grid", "Flexbox & 2D Grid")),
    (
      "position-style",
      bi(
        zh_toc, "定位模式与 Style::of 静态折叠", "Position & Style Folding",
      ),
    ),
    ("live-demos", bi(zh_toc, "实时交互沙盒", "Live Layout Sandboxes")),
    (
      "code-reference",
      bi(zh_toc, "综合布局代码示例", "Layout Code Reference"),
    ),
  ]

  // Demo A hoisted state: Flex Justify & Align sandbox
  let justify_mode : @ui_reactive.Signal[String] = @ui_reactive.use_signal(
    "start",
  )
  let align_mode : @ui_reactive.Signal[String] = @ui_reactive.use_signal(
    "center",
  )

  // Demo B hoisted state: 2D Grid columns & span toggle
  let grid_cols : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(3)
  let span_hero : @ui_reactive.Signal[Bool] = @ui_reactive.use_signal(true)

  let flex_snippet =
    #|@ui_dsl.row(
    #|  style=@ui_dsl.Style::of([
    #|    @ui_dsl.w_fill(),
    #|    @ui_dsl.h(120.0),
    #|    @ui_dsl.pad(12.0),
    #|    @ui_dsl.gap(10.0),
    #|    // Justify: Start | Center | End | SpaceBetween | SpaceAround | SpaceEvenly
    #|    @ui_dsl.justify(@ui_protocol.Justify::SpaceEvenly),
    #|    @ui_dsl.align(@ui_protocol.Align::Center),
    #|    @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
    #|  ]),
    #|  children=[box_a, box_b, box_c],
    #|)

  let grid_snippet =
    #|@ui_dsl.grid(
    #|  columns=[
    #|    @ui_protocol.GridTrack::Fr(1.0),
    #|    @ui_protocol.GridTrack::Fr(1.0),
    #|    @ui_protocol.GridTrack::Fr(1.0),
    #|  ],
    #|  gap=10.0,
    #|  row_gap=10.0,
    #|  width=@ui_protocol.Size::Fill,
    #|  children=[
    #|    @ui_dsl.column(grid_column_span=(2 : UInt16), children=[hero_tile]),
    #|    tile_2, tile_3, tile_4, tile_5,
    #|  ],
    #|)

  let folding_snippet =
    #|// Style::of([...]) folds static props into single LayoutStyle + VisualStyle structs
    #|// emitting at most 1 SetLayoutStyle + 1 SetVisualStyle command on mount!
    #|let badge_overlay = @ui_dsl.Style::of([
    #|  @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
    #|  @ui_dsl.top(8.0),
    #|  @ui_dsl.right(8.0),
    #|  @ui_dsl.z_index(10),
    #|  @ui_dsl.pad_xy(8.0, 4.0),
    #|  @ui_dsl.radius(999.0),
    #|  @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
    #|])

  let make_flex_box = fn(
    label : String,
    min_h : Float,
    accent_fill : Bool,
  ) -> @ui_dsl.Node {
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.min_width(@ui_protocol.Size::Px(56.0)),
        @ui_dsl.min_height(@ui_protocol.Size::Px(min_h)),
        @ui_dsl.pad_xy(12.0, 8.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if accent_fill {
            t.accent_primary
          } else {
            t.bg_surface_elevated
          }
        }),
        @ui_dsl.border_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if accent_fill {
            (1.0, t.accent_primary)
          } else {
            (1.0, t.border)
          }
        }),
        @ui_dsl.animate(@ui_protocol.Transition::snappy()),
      ]),
      children=[
        doc_text(
          label,
          size=12.5,
          weight=@ui_protocol.FontWeight::SemiBold,
          on_accent=accent_fill,
        ),
      ],
    )
  }

  let make_grid_tile = fn(
    label : String,
    accent_fill : Bool,
    dynamic_span : Bool,
  ) -> @ui_dsl.Node {
    let base_props : Array[@ui_dsl.StyleProp] = [
      @ui_dsl.w_fill(),
      @ui_dsl.min_height(@ui_protocol.Size::Px(52.0)),
      @ui_dsl.pad_xy(10.0, 10.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if accent_fill {
          color_alpha(t.accent_primary, b'\x28')
        } else {
          t.bg_surface_elevated
        }
      }),
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if accent_fill {
          (1.0, t.accent_primary)
        } else {
          (1.0, t.border_subtle)
        }
      }),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
    ]
    if dynamic_span {
      base_props.push(
        @ui_dsl.layout_dyn(fn() {
          let span : UInt16 = if span_hero.get() { 2 } else { 1 }
          {
            ..@ui_protocol.LayoutStyle::empty(),
            width: Some(@ui_protocol.Size::Fill),
            min_height: Some(@ui_protocol.Size::Px(52.0)),
            padding: Some(
              @ui_protocol.Edge::symmetric(vertical=10.0, horizontal=10.0),
            ),
            align: Some(@ui_protocol.Align::Center),
            justify: Some(@ui_protocol.Justify::Center),
            grid_column_span: Some(span),
          }
        }),
      )
    }
    @ui_dsl.row(style=@ui_dsl.Style::of(base_props), children=[
      if dynamic_span {
        doc_text_dyn(
          fn() {
            if span_hero.get() {
              label + " (span 2)"
            } else {
              label + " (span 1)"
            }
          },
          size=12.5,
          weight=@ui_protocol.FontWeight::SemiBold,
          accent=accent_fill,
        )
      } else {
        doc_text(label, size=12.5, weight=@ui_protocol.FontWeight::Medium)
      },
    ])
  }

  let node = bi_view(ctx, fn(zh) {
    let demo_flex = @chrome.demo_card(
      ctx,
      title=bi(
        zh, "Flexbox Justify & Align 实时沙盒", "Interactive Flex Justify & Align Sandbox",
      ),
      description=bi(
        zh, "点击切换主轴（Justify: Start / Center / End / SpaceBetween / SpaceAround / SpaceEvenly）与交叉轴（Align）对齐方式，实时预览重排与生成的 MoonBit 样式代码。",
        "Toggle main-axis (Justify: Start / Center / End / SpaceBetween / SpaceAround / SpaceEvenly) and cross-axis (Align) modes to preview live repositioning and generated MoonBit style code.",
      ),
      code=flex_snippet,
      test_id="layout-flex-demo",
      fn() {
        let stage = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.h(120.0),
            @ui_dsl.pad(12.0),
            @ui_dsl.gap(10.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
            @ui_dsl.layout_dyn(fn() {
              let j = match justify_mode.get() {
                "center" => @ui_protocol.Justify::Center
                "end" => @ui_protocol.Justify::End
                "between" => @ui_protocol.Justify::SpaceBetween
                "around" => @ui_protocol.Justify::SpaceAround
                "evenly" => @ui_protocol.Justify::SpaceEvenly
                _ => @ui_protocol.Justify::Start
              }
              let a = match align_mode.get() {
                "start" => @ui_protocol.Align::Start
                "end" => @ui_protocol.Align::End
                "stretch" => @ui_protocol.Align::Stretch
                _ => @ui_protocol.Align::Center
              }
              {
                ..@ui_protocol.LayoutStyle::empty(),
                direction: Some(@ui_protocol.Direction::Row),
                width: Some(@ui_protocol.Size::Fill),
                height: Some(@ui_protocol.Size::Px(120.0)),
                padding: Some(@ui_protocol.Edge::all(12.0)),
                gap: Some(10.0),
                justify: Some(j),
                align: Some(a),
              }
            }),
          ]),
          test_id="layout-flex-stage",
          children=[
            make_flex_box("A · 36", 36.0, true),
            make_flex_box("B · 58", 58.0, false),
            make_flex_box("C · 44", 44.0, false),
          ],
        )

        let live_flex_code = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad_xy(10.0, 6.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          test_id="layout-flex-live-code",
          children=[
            doc_text_dyn(
              fn() {
                let j_name = match justify_mode.get() {
                  "center" => "Center"
                  "end" => "End"
                  "between" => "SpaceBetween"
                  "around" => "SpaceAround"
                  "evenly" => "SpaceEvenly"
                  _ => "Start"
                }
                let a_name = match align_mode.get() {
                  "start" => "Start"
                  "end" => "End"
                  "stretch" => "Stretch"
                  _ => "Center"
                }
                "@ui_dsl.justify(@ui_protocol.Justify::\{j_name}), @ui_dsl.align(@ui_protocol.Align::\{a_name})"
              },
              size=12.0,
              weight=@ui_protocol.FontWeight::Medium,
              accent=true,
            ),
          ],
        )

        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=6.0,
            cross_gap=6.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            align=@ui_protocol.Align::Center,
            children=[
              doc_text(
                "Justify:",
                size=12.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                muted=true,
              ),
              toggle_chip(
                "Start",
                fn() { justify_mode.get() == "start" },
                test_id="layout-justify-start",
                on_click=fn() { justify_mode.set("start") },
              ),
              toggle_chip(
                "Center",
                fn() { justify_mode.get() == "center" },
                test_id="layout-justify-center",
                on_click=fn() { justify_mode.set("center") },
              ),
              toggle_chip(
                "End",
                fn() { justify_mode.get() == "end" },
                test_id="layout-justify-end",
                on_click=fn() { justify_mode.set("end") },
              ),
              toggle_chip(
                "SpaceBetween",
                fn() { justify_mode.get() == "between" },
                test_id="layout-justify-between",
                on_click=fn() { justify_mode.set("between") },
              ),
              toggle_chip(
                "SpaceAround",
                fn() { justify_mode.get() == "around" },
                test_id="layout-justify-around",
                on_click=fn() { justify_mode.set("around") },
              ),
              toggle_chip(
                "SpaceEvenly",
                fn() { justify_mode.get() == "evenly" },
                test_id="layout-justify-evenly",
                on_click=fn() { justify_mode.set("evenly") },
              ),
            ],
          ),
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=6.0,
            cross_gap=6.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            align=@ui_protocol.Align::Center,
            children=[
              doc_text(
                "Align:",
                size=12.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                muted=true,
              ),
              toggle_chip(
                "Start",
                fn() { align_mode.get() == "start" },
                test_id="layout-align-start",
                on_click=fn() { align_mode.set("start") },
              ),
              toggle_chip(
                "Center",
                fn() { align_mode.get() == "center" },
                test_id="layout-align-center",
                on_click=fn() { align_mode.set("center") },
              ),
              toggle_chip(
                "End",
                fn() { align_mode.get() == "end" },
                test_id="layout-align-end",
                on_click=fn() { align_mode.set("end") },
              ),
              toggle_chip(
                "Stretch",
                fn() { align_mode.get() == "stretch" },
                test_id="layout-align-stretch",
                on_click=fn() { align_mode.set("stretch") },
              ),
            ],
          ),
          stage,
          live_flex_code,
        ])
      },
    )

    let demo_grid_card = @chrome.demo_card(
      ctx,
      title=bi(
        zh, "2D CSS Grid 轨道与跨列（Fr / grid_column_span）", "Interactive 2D CSS Grid (Fr Tracks & Column Span)",
      ),
      description=bi(
        zh, "在 2 / 3 / 4 列 Fr(1.0) 网格之间切换，并开关首张卡片的 2 列跨度（grid_column_span）。",
        "Switch between 2 / 3 / 4 equal Fr(1.0) columns and toggle a 2-column span on Tile 1.",
      ),
      code=grid_snippet,
      test_id="layout-grid-demo",
      fn() {
        let stage = @ui_dsl.grid(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad(12.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
            @ui_dsl.layout_dyn(fn() {
              let tracks : Array[@ui_protocol.GridTrack] = match
                grid_cols.get() {
                2 =>
                  [
                    @ui_protocol.GridTrack::Fr(1.0),
                    @ui_protocol.GridTrack::Fr(1.0),
                  ]
                4 =>
                  [
                    @ui_protocol.GridTrack::Fr(1.0),
                    @ui_protocol.GridTrack::Fr(1.0),
                    @ui_protocol.GridTrack::Fr(1.0),
                    @ui_protocol.GridTrack::Fr(1.0),
                  ]
                _ =>
                  [
                    @ui_protocol.GridTrack::Fr(1.0),
                    @ui_protocol.GridTrack::Fr(1.0),
                    @ui_protocol.GridTrack::Fr(1.0),
                  ]
              }
              {
                ..@ui_protocol.LayoutStyle::empty(),
                display: Some(@ui_protocol.DisplayMode::Grid),
                grid_columns: Some(tracks),
                width: Some(@ui_protocol.Size::Fill),
                padding: Some(@ui_protocol.Edge::all(12.0)),
                gap: Some(10.0),
                cross_gap: Some(10.0),
                align: Some(@ui_protocol.Align::Stretch),
              }
            }),
          ]),
          columns=[
            @ui_protocol.GridTrack::Fr(1.0),
            @ui_protocol.GridTrack::Fr(1.0),
            @ui_protocol.GridTrack::Fr(1.0),
          ],
          gap=10.0,
          row_gap=10.0,
          width=@ui_protocol.Size::Fill,
          test_id="layout-grid-stage",
          children=[
            make_grid_tile("Tile 1", true, true),
            make_grid_tile("Tile 2", false, false),
            make_grid_tile("Tile 3", false, false),
            make_grid_tile("Tile 4", false, false),
            make_grid_tile("Tile 5", false, false),
          ],
        )

        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=8.0,
            cross_gap=8.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            align=@ui_protocol.Align::Center,
            children=[
              toggle_chip(
                bi(zh, "2 列", "2 Cols"),
                fn() { grid_cols.get() == 2 },
                test_id="layout-grid-cols-2",
                on_click=fn() { grid_cols.set(2) },
              ),
              toggle_chip(
                bi(zh, "3 列", "3 Cols"),
                fn() { grid_cols.get() == 3 },
                test_id="layout-grid-cols-3",
                on_click=fn() { grid_cols.set(3) },
              ),
              toggle_chip(
                bi(zh, "4 列", "4 Cols"),
                fn() { grid_cols.get() == 4 },
                test_id="layout-grid-cols-4",
                on_click=fn() { grid_cols.set(4) },
              ),
              @ui_widgets.switch_toggle(
                span_hero,
                label=bi(zh, "首块跨 2 列", "Tile 1 Span 2"),
                test_id="layout-grid-span-toggle",
              ),
            ],
          ),
          stage,
        ])
      },
    )

    @chrome.page_animated_shell(test_id="doc-page-layout-style", [
      @chrome.page_header(
        title=bi(zh, "布局与样式系统", "Layout & Style System"),
        subtitle=bi(
          zh, "Flexbox 与 2D CSS Grid 引擎、Relative / Absolute / Fixed 定位模式，以及 Style::of([...]) 零开销静态属性折叠。",
          "Flexbox and 2D CSS Grid engine, Relative / Absolute / Fixed positioning modes, and Style::of([...]) static property folding.",
        ),
        badge="Flex + Grid",
        test_id="doc-layout-header",
      ),
      @chrome.doc_h2(
        bi(zh, "布局引擎与定位能力", "Layout Engine & Positioning"),
      ),
      @chrome.doc_p(
        bi(
          zh, "engine_core 内置纯 MoonBit 实现的 Flexbox + 2D CSS Grid 布局引擎，与浏览器心智模型一致，同时保证在 Headless 测试与原生 GPU 窗口中完全像素一致。",
          "engine_core ships a pure MoonBit Flexbox + 2D CSS Grid solver matching standard web mental models while producing deterministic pixel-identical bounds across HeadlessApp tests and native GPU windows.",
        ),
      ),
      @chrome.doc_kv_list([
        (
          "Flexbox (row / column)",
          bi(
            zh, "支持 gap / cross_gap、flex_grow / flex_shrink、flex_wrap、justify 与 align，适合工具栏与表单流。",
            "Supports gap / cross_gap, flex_grow / flex_shrink, flex_wrap, justify, and align for toolbars and flow layouts.",
          ),
        ),
        (
          "2D CSS Grid (grid)",
          bi(
            zh, "通过 GridTrack::{Px, Fr, Auto} 定义行列轨道，支持 grid_column_span / grid_row_span 跨格排版。",
            "Defines column and row tracks via GridTrack::{Px, Fr, Auto} with grid_column_span and grid_row_span.",
          ),
        ),
        (
          "PositionMode",
          bi(
            zh, "支持 Relative（正常文档流）、Absolute（相对父容器定位）与 Fixed（相对视口固定，如浮层与 Toast），配合 top/right/bottom/left 与 z_index。",
            "Supports Relative (normal flow), Absolute (parent-anchored), and Fixed (viewport-anchored overlays & toasts) with inset edges and z_index.",
          ),
        ),
        (
          "Style::of([...])",
          bi(
            zh, "将全部静态布局/视觉属性在构建期折叠为单个 LayoutStyle / VisualStyle，动态项（bg_dyn / border_dyn / layout_dyn）仅在对应 Signal 变化时增量更新。",
            "Folds all static properties into single LayoutStyle and VisualStyle payloads while wiring dynamic props (bg_dyn, border_dyn, layout_dyn) to minimal reactive updates.",
          ),
        ),
      ]),
      @chrome.doc_h2(bi(zh, "实时交互沙盒", "Live Layout Sandboxes")),
      @chrome.demo_grid([demo_flex, demo_grid_card]),
      @chrome.doc_h2(
        bi(
          zh, "定位与静态折叠代码参考", "Position & Style Folding Reference",
        ),
      ),
      @chrome.doc_code_block(
        ctx,
        folding_snippet,
        title=bi(
          zh, "MoonBit — Style::of 静态折叠与 Absolute 定位", "MoonBit — Style::of Folding & Absolute Overlay",
        ),
      ),
    ])
  })
  (node, toc)
}
