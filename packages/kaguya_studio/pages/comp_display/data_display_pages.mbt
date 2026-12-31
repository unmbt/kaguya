///|
fn dd_join_strings(arr : Array[String], sep : String) -> String {
  let sb = StringBuilder()
  for i in 0..<arr.length() {
    if i > 0 {
      sb.write_string(sep)
    }
    sb.write_string(arr[i])
  }
  sb.to_string()
}

///|
/// Page 1: StatCard, Descriptions, Collapse, ImagePreview & Watermark (`stat-descriptions`)
fn page_stat_descriptions(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let active_nodes : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1420)
  let frame_hz : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(120)
  let heap_kb : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(648)
  let compact_desc = @ui_reactive.use_signal(false)
  let collapse_mode = @ui_reactive.use_signal("multi")
  let collapse_multi_exp : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "motion", "protocol",
    ],
  )
  let collapse_acc_exp : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "motion",
    ],
  )
  let preview_open = @ui_reactive.use_signal(false)
  let preview_clicks : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let wm_clicks : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let wm_dense = @ui_reactive.use_signal(false)

  let stat_code =
    #|let active_nodes = @ui_reactive.use_signal(1420)
    #|@ui_dsl.row(gap=12.0, flex_wrap=@ui_protocol.FlexWrap::Wrap, children=[
    #|  @ui_widgets.stat_card(
    #|    "Active Nodes",
    #|    fn() { "\{active_nodes.get()}" },
    #|    trend="+18.4%",
    #|    trend_positive=true,
    #|    subtitle="Render-thread arena",
    #|  ),
    #|  @ui_widgets.button("+100 Nodes", on_click=fn() {
    #|    active_nodes.update(fn(v) { v + 100 })
    #|  }),
    #|])

  let desc_code =
    #|@ui_widgets.descriptions(
    #|  [
    #|    @ui_widgets.DescriptionItem::new(label="Framework", value="Kaguya 0.1.0"),
    #|    @ui_widgets.DescriptionItem::new(label="Release Target", value="Native AOT"),
    #|    @ui_widgets.DescriptionItem::new(label="Protocol", value="Single-source binary"),
    #|    @ui_widgets.DescriptionItem::new(label="Frame Budget", value="8.33 ms (120Hz)"),
    #|    @ui_widgets.DescriptionItem::new(
    #|      label="Notes",
    #|      value="Zero C FFI in dual-target packages; O(delta) theme switching.",
    #|      span=2,
    #|    ),
    #|  ],
    #|  title="Runtime Telemetry Summary",
    #|  columns=2,
    #|  bordered=true,
    #|)

  let stat_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "指标卡片 StatCard", "KPI Stat Cards"),
    description=zh_en(
      ctx, "响应式指标数值闭包与正/负趋势标签，点击按钮实时增量更新。",
      "Reactive KPI cards with trend badges and interactive live increment controls.",
    ),
    code=stat_code,
    test_id="demo-stat-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.grid(
          auto_fit_min=200.0,
          gap=12.0,
          row_gap=12.0,
          width=@ui_protocol.Size::Fill,
          align=@ui_protocol.Align::Stretch,
          children=[
            @ui_widgets.stat_card(
              "Active Nodes",
              fn() { "\{active_nodes.get()}" },
              trend="+18.4%",
              trend_positive=true,
              subtitle="Live NodeArena slots",
              test_id="stat-card-nodes",
            ),
            @ui_widgets.stat_card(
              "Render Cadence",
              fn() { "\{frame_hz.get()} Hz" },
              trend="100% on-time",
              trend_positive=true,
              subtitle="Render-thread spring tracks",
              test_id="stat-card-hz",
            ),
            @ui_widgets.stat_card(
              "Heap Footprint",
              fn() { "\{heap_kb.get()} KB" },
              trend="-4.2%",
              trend_positive=false,
              subtitle="Delta since last flush",
              test_id="stat-card-heap",
            ),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "+100 Nodes",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="stat-inc-btn",
              on_click=fn() {
                active_nodes.update(fn(v) { v + 100 })
                heap_kb.update(fn(v) { v + 12 })
              },
            ),
            @ui_widgets.button(
              "Toggle 60/120Hz",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="stat-hz-btn",
              on_click=fn() {
                frame_hz.update(fn(hz) { if hz == 120 { 60 } else { 120 } })
              },
            ),
            @ui_widgets.button(
              "Reset",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="stat-reset-btn",
              on_click=fn() {
                active_nodes.set(1420)
                frame_hz.set(120)
                heap_kb.set(648)
              },
            ),
          ],
        ),
      ])
    },
  )

  let desc_items = [
    @ui_widgets.DescriptionItem::new(label="Framework", value="Kaguya 0.1.0"),
    @ui_widgets.DescriptionItem::new(
      label="Release Target",
      value="Native AOT Static Link",
    ),
    @ui_widgets.DescriptionItem::new(
      label="Wire Protocol",
      value="ui_protocol Binary Batch",
    ),
    @ui_widgets.DescriptionItem::new(
      label="Animation Engine",
      value="120Hz Spring + Tween",
    ),
    @ui_widgets.DescriptionItem::new(
      label="Theme Switching",
      value="O(delta) Zero-Rebuild",
    ),
    @ui_widgets.DescriptionItem::new(
      label="Verification",
      value="HeadlessApp + Automation",
    ),
    @ui_widgets.DescriptionItem::new(
      label="Architecture Note",
      value="100% valid MoonBit DSL with Run-Once components and zero release bloat.",
      span=2,
    ),
  ]

  let desc_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "描述列表 Descriptions", "Bordered Descriptions"),
    description=zh_en(
      ctx, "支持多列网格、跨列 `span` 以及带边框 / 紧凑样式切换。",
      "Multi-column metadata grid supporting column spans and bordered / compact layouts.",
    ),
    code=desc_code,
    test_id="demo-descriptions",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.button(
              "Toggle Bordered / 3-Col",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="desc-toggle-layout",
              on_click=fn() { compact_desc.update(fn(v) { !v }) },
            ),
            themed_text_dyn(
              fn() {
                if compact_desc.get() {
                  "Mode: 3 columns, borderless"
                } else {
                  "Mode: 2 columns, bordered"
                }
              },
              size=12.5,
              muted=true,
            ),
          ],
        ),
        @ui_dsl.show(
          fn() { !compact_desc.get() },
          fallback=fn() {
            @ui_widgets.descriptions(
              desc_items,
              title="Runtime Telemetry Summary (3-Col)",
              columns=3,
              bordered=false,
              test_id="desc-compact",
            )
          },
          fn() {
            @ui_widgets.descriptions(
              desc_items,
              title="Runtime Telemetry Summary",
              columns=2,
              bordered=true,
              test_id="desc-bordered",
            )
          },
        ),
      ])
    },
  )

  let collapse_items : Array[@ui_widgets.CollapseItem] = [
    @ui_widgets.CollapseItem::new(
      id="motion",
      title=zh_en(
        ctx, "120Hz 渲染线程弹簧动画", "120Hz Render-Thread Spring Motion",
      ),
      fn() {
        themed_text(
          zh_en(
            ctx, "所有动画轨道均在渲染线程独立插值，无需在定时器中修改 Signal，稳定维持 8.33ms 帧预算。",
            "All spring and tween tracks interpolate directly on the render thread without mutating Signals on timers, locking in an 8.33ms frame budget.",
          ),
          size=13.0,
          muted=true,
        )
      },
    ),
    @ui_widgets.CollapseItem::new(
      id="protocol",
      title=zh_en(
        ctx, "单一二进制协议 ui_protocol", "Single-Source Binary Protocol",
      ),
      fn() {
        themed_text(
          zh_en(
            ctx, "Host 与 Guest 共享同一套二进制帧批处理协议，每帧单次 Flush 提交，避免逐属性 FFI 调用开销。",
            "Host and Guest share one binary batch protocol with a single flush per frame, avoiding per-property FFI overhead.",
          ),
          size=13.0,
          muted=true,
        )
      },
    ),
    @ui_widgets.CollapseItem::new(
      id="release",
      title=zh_en(
        ctx, "Release 零膨胀静态链接", "Zero Release Bloat Static Linking",
      ),
      fn() {
        themed_text(
          zh_en(
            ctx, "开发期使用 mbt-v8 组件级热重载；发布期纯 Native AOT 静态编译，未使用可选包产生 0B 体积增量。",
            "Dev builds use component-level mbt-v8 HMR while Release compiles pure Native AOT with 0B delta for unused optional packages.",
          ),
          size=13.0,
          muted=true,
        )
      },
    ),
  ]

  let collapse_code =
    #|let expanded = @ui_reactive.use_signal(["motion"])
    #|@ui_widgets.collapse(
    #|  [
    #|    @ui_widgets.CollapseItem::new(id="motion", title="120Hz Motion", fn() { @ui_dsl.text("...") }),
    #|    @ui_widgets.CollapseItem::new(id="protocol", title="Binary Protocol", fn() { @ui_dsl.text("...") }),
    #|  ],
    #|  expanded~,
    #|  accordion=true, // false = multi-open, true = single exclusive panel
    #|)

  let collapse_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "折叠面板 Collapse (手风琴 & 多展开)", "Collapse (Accordion & Multi-Open)",
    ),
    description=zh_en(
      ctx, "支持多面板同时展开（accordion=false）与手风琴互斥展开（accordion=true），附带旋转指示箭头、A11Y_STATE_EXPANDED 与 120Hz 进出场过渡。",
      "Multi-panel disclosure supporting both multi-open (accordion=false) and exclusive accordion (accordion=true) modes with animated chevrons and A11y expanded states.",
    ),
    code=collapse_code,
    test_id="demo-collapse",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.segmented_control(
              collapse_mode,
              [
                ("multi", zh_en(ctx, "多展开 Multi-Open", "Multi-Open")),
                ("accordion", zh_en(ctx, "手风琴 Accordion", "Accordion")),
              ],
              test_id="collapse-mode-switch",
            ),
            themed_text_dyn(
              fn() {
                let ids = if collapse_mode.get() == "accordion" {
                  collapse_acc_exp.get()
                } else {
                  collapse_multi_exp.get()
                }
                let joined = if ids.is_empty() {
                  "none"
                } else {
                  dd_join_strings(ids, ", ")
                }
                if ctx.is_zh() {
                  "当前展开：[\{joined}]"
                } else {
                  "Expanded: [\{joined}]"
                }
              },
              size=12.5,
              muted=true,
              test_id="collapse-status-readout",
            ),
          ],
        ),
        @ui_dsl.show(
          fn() { collapse_mode.get() == "accordion" },
          fallback=fn() {
            @ui_widgets.collapse(
              collapse_items,
              expanded=collapse_multi_exp,
              accordion=false,
              test_id="demo-collapse-multi",
            )
          },
          fn() {
            @ui_widgets.collapse(
              collapse_items,
              expanded=collapse_acc_exp,
              accordion=true,
              test_id="demo-collapse-accordion",
            )
          },
        ),
      ])
    },
  )

  let render_preview_artwork = fn(large : Bool) -> @ui_dsl.Node {
    let art_h : Float = if large { 280.0 } else { 148.0 }
    let badge_sz : Float = if large { 14.0 } else { 11.5 }
    let title_sz : Float = if large { 22.0 } else { 15.0 }
    @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(art_h),
        @ui_dsl.pad(18.0),
        @ui_dsl.gap(10.0),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        @ui_dsl.radius(10.0),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
        @ui_dsl.border_dyn(fn() {
          ((1.5 : Float), @ui_dsl.use_theme().accent_primary)
        }),
        @ui_dsl.animate(@ui_dsl.theme_transition()),
      ]),
      children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          justify=@ui_protocol.Justify::SpaceBetween,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.badge(
              "KAGUYA RENDER TARGET",
              variant=@ui_widgets.BadgeVariant::Accent,
            ),
            themed_text("120Hz · GPU Transform", size=badge_sz, muted=true),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_dsl.column(
              style=@ui_dsl.Style::of([
                @ui_dsl.w(if large { (56.0 : Float) } else { (38.0 : Float) }),
                @ui_dsl.h(if large { (56.0 : Float) } else { (38.0 : Float) }),
                @ui_dsl.radius(12.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::Center),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
              ]),
              children=[
                @ui_dsl.text(
                  "✦",
                  size=if large { (26.0 : Float) } else { (18.0 : Float) },
                  weight=@ui_protocol.FontWeight::Bold,
                  color=@ui_dsl.use_theme_peek().text_on_accent,
                ),
              ],
            ),
            @ui_dsl.column(gap=4.0, children=[
              themed_text(
                "Kaguya Studio Visual Spec",
                size=title_sz,
                weight=@ui_protocol.FontWeight::Bold,
              ),
              themed_text(
                if large {
                  "Use -, +, ↻ 90°, Reset or press Esc to dismiss"
                } else {
                  "Click thumbnail to open Lightbox preview"
                },
                size=badge_sz,
                muted=true,
              ),
            ]),
          ],
        ),
        @ui_dsl.row(width=@ui_protocol.Size::Fill, gap=8.0, children=[
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.h(8.0),
              @ui_dsl.radius(4.0),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
            ]),
          ),
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.h(8.0),
              @ui_dsl.radius(4.0),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().success }),
            ]),
          ),
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.h(8.0),
              @ui_dsl.radius(4.0),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().warning }),
            ]),
          ),
        ]),
      ],
    )
  }

  let image_preview_code =
    #|let open = @ui_reactive.use_signal(false)
    #|@ui_widgets.button("Open Lightbox", on_click=fn() { open.set(true) })
    #|@ui_widgets.image_preview(
    #|  open,
    #|  title="Kaguya Studio Visual Spec",
    #|  src_label="1920 × 1080 · GPU Transform",
    #|  width=480.0,
    #|  height=320.0,
    #|  zoom_step=0.25,
    #|  on_close=fn() { open.set(false) },
    #|  content=fn() { render_artwork() },
    #|)

  let image_preview_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "图片灯箱预览 ImagePreview (缩放 / 旋转 / Esc)", "Image Preview Lightbox (Zoom / Rotate / Esc)",
    ),
    description=zh_en(
      ctx, "点击下方缩略图卡片即可唤起全屏暗色灯箱（z_index=750），通过 GPU SetTransform 平滑缩放（- / 100% / +）、90° 旋转、重置，并支持按 Esc 或点击遮罩关闭。",
      "Click the thumbnail card below to launch the full-viewport Lightbox (z_index=750) with GPU-accelerated zoom, 90° rotation, Reset, and Esc / backdrop dismissal.",
    ),
    code=image_preview_code,
    test_id="demo-image-preview",
    fn() {
      let thumb_card = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        ]),
        test_id="image-preview-thumb",
        children=[render_preview_artwork(false)],
      )
      let _ = @ui_base.headless_button(
        thumb_card,
        "Open image preview lightbox",
        on_press=fn() {
          preview_clicks.update(fn(c) { c + 1 })
          preview_open.set(true)
        },
      )
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        thumb_card,
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              zh_en(ctx, "打开灯箱预览", "Open Lightbox"),
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="image-preview-open-btn",
              on_click=fn() {
                preview_clicks.update(fn(c) { c + 1 })
                preview_open.set(true)
              },
            ),
            themed_text_dyn(
              fn() {
                let opened = preview_clicks.get()
                if ctx.is_zh() {
                  "已打开灯箱 \{opened} 次 · 灯箱中支持 - / + / ↻ 90° / Esc"
                } else {
                  "Opened \{opened} time(s) · Supports - / + / ↻ 90° / Esc"
                }
              },
              size=12.5,
              muted=true,
              test_id="image-preview-readout",
            ),
          ],
        ),
        @ui_widgets.image_preview(
          preview_open,
          title=zh_en(
            ctx, "Kaguya Studio 视觉规范预览", "Kaguya Studio Visual Spec",
          ),
          src_label="1920 × 1080 · 120Hz GPU Transform",
          width=480.0,
          height=320.0,
          zoom_step=0.25,
          test_id="demo-image-preview-lightbox",
          on_close=fn() { preview_open.set(false) },
          content=fn() { render_preview_artwork(true) },
        ),
      ])
    },
  )

  let watermark_code =
    #|@ui_widgets.watermark(
    #|  "Kaguya Studio",
    #|  [
    #|    @ui_widgets.card(children=[
    #|      @ui_dsl.text("Protected Enterprise Telemetry"),
    #|      @ui_widgets.button("Clicks pass right through watermark!"),
    #|    ]),
    #|  ],
    #|  font_size=13.0,
    #|  opacity=0.14,
    #|  rows=3,
    #|  columns=2,
    #|)

  let watermark_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "防泄密水印 Watermark (穿透点击)", "Tiled Watermark (Pointer-Events Pass-Through)",
    ),
    description=zh_en(
      ctx, "在任意内容表面平铺半透明错行水印层，且设置 pointer_events_none=true 确保底层按钮与交互完全不受遮挡。",
      "Renders a staggered translucent watermark overlay with pointer_events_none so underlying buttons and inputs remain fully interactive.",
    ),
    code=watermark_code,
    test_id="demo-watermark",
    fn() {
      let render_wm_body = fn() -> @ui_dsl.Node {
        @ui_widgets.card(
          padding=@ui_protocol.Edge::all(16.0),
          gap=10.0,
          width=@ui_protocol.Size::Fill,
          children=[
            themed_text(
              zh_en(
                ctx, "受保护的内部架构文档", "Confidential Architecture Brief",
              ),
              size=14.5,
              weight=@ui_protocol.FontWeight::SemiBold,
            ),
            themed_text(
              zh_en(
                ctx, "水印层自动裁切在容器范围内（clip_overflow），点击下方按钮验证事件零拦截穿透。",
                "The watermark layer clips cleanly to its container while allowing clicks to pass straight through to the button below.",
              ),
              size=13.0,
              muted=true,
            ),
            @ui_dsl.row(
              gap=8.0,
              align=@ui_protocol.Align::Center,
              flex_wrap=@ui_protocol.FlexWrap::Wrap,
              children=[
                @ui_widgets.button(
                  zh_en(ctx, "穿透点击测试", "Test Click Pass-Through"),
                  variant=@ui_widgets.ButtonVariant::Secondary,
                  test_id="watermark-passthrough-btn",
                  on_click=fn() { wm_clicks.update(fn(c) { c + 1 }) },
                ),
                themed_text_dyn(
                  fn() {
                    if ctx.is_zh() {
                      "底层按钮点击：\{wm_clicks.get()} 次"
                    } else {
                      "Underlying clicks: \{wm_clicks.get()}"
                    }
                  },
                  size=12.5,
                  accent=true,
                  test_id="watermark-click-readout",
                ),
              ],
            ),
          ],
        )
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.switch_toggle(
          wm_dense,
          label=zh_en(
            ctx, "高可见度水印 (opacity=0.22)", "High Visibility (opacity=0.22)",
          ),
          test_id="watermark-density-toggle",
        ),
        @ui_dsl.show(
          fn() { wm_dense.get() },
          fallback=fn() {
            @ui_widgets.watermark(
              "Kaguya Studio",
              [render_wm_body()],
              font_size=13.0,
              opacity=0.12,
              rows=3,
              columns=2,
              gap_x=36.0,
              gap_y=28.0,
              test_id="demo-watermark-subtle",
            )
          },
          fn() {
            @ui_widgets.watermark(
              "KAGUYA INTERNAL",
              [render_wm_body()],
              font_size=13.0,
              opacity=0.22,
              rows=4,
              columns=2,
              gap_x=32.0,
              gap_y=22.0,
              test_id="demo-watermark-dense",
            )
          },
        ),
      ])
    },
  )

  let api = @chrome.api_table(
    ctx,
    title="StatCard, Descriptions, Collapse, ImagePreview & Watermark API",
    [
      (
        "stat_card(label, value)",
        "(String, () -> String)",
        "—",
        zh_en(
          ctx, "指标标题与响应式数值读取闭包", "KPI title and reactive value getter closure",
        ),
      ),
      (
        "descriptions(items, columns?, bordered?)",
        "(Array[DescriptionItem], Int32, Bool)",
        "2 / true",
        zh_en(
          ctx, "键值描述项多列网格，支持 span 跨列与边框开关",
          "Key-value metadata grid supporting column spans and bordered cells",
        ),
      ),
      (
        "collapse(items, expanded?, accordion?)",
        "(Array[CollapseItem], Signal[Array[String]]?, Bool)",
        "accordion=false",
        zh_en(
          ctx, "折叠面板组，支持多展开或手风琴互斥模式与 A11y 状态同步",
          "Multi-panel disclosure supporting multi-open or exclusive accordion mode",
        ),
      ),
      (
        "image_preview(open, title?, zoom_step?, content?)",
        "(Signal[Bool], String, Float, () -> Node)",
        "zoom_step=0.25",
        zh_en(
          ctx, "全视口图片灯箱预览（z_index=750），支持 GPU 缩放、90° 旋转、重置与 Esc 关闭",
          "Full-viewport lightbox (z_index=750) with GPU zoom, 90° rotate, Reset, and Esc close",
        ),
      ),
      (
        "watermark(content, children, opacity?, rows?, columns?)",
        "(String, Array[Node], Float, Int32, Int32)",
        "0.10 / 4 / 3",
        zh_en(
          ctx, "错行平铺防泄密水印层，pointer_events_none 保证底层完全可点击",
          "Staggered tiled watermark overlay with pointer_events_none pass-through",
        ),
      ),
    ],
  )

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(
          ctx, "指标、描述、折叠与媒体展示 Data Display", "Stat, Descriptions, Collapse & Media",
        ),
        subtitle=zh_en(
          ctx, "仪表盘 KPI 指标卡、多列描述列表、手风琴折叠面板、灯箱图片预览与穿透式平铺水印。",
          "KPI stat cards, bordered descriptions, accordion Collapse, Lightbox ImagePreview, and pointer-transparent Watermark.",
        ),
        badge="Data",
        test_id="page-header-stat-descriptions",
      ),
      @chrome.demo_grid(
        [
          stat_demo, desc_demo, collapse_demo, image_preview_demo, watermark_demo,
        ],
        single_col=true,
      ),
      api,
    ],
    test_id="page-stat-descriptions",
  )

  let toc = [
    ("stat-card", zh_en(ctx, "指标卡片 StatCard", "StatCard")),
    ("descriptions", zh_en(ctx, "描述列表 Descriptions", "Descriptions")),
    ("collapse", zh_en(ctx, "折叠面板 Collapse", "Collapse")),
    ("image-preview", zh_en(ctx, "图片灯箱 ImagePreview", "ImagePreview")),
    ("watermark", zh_en(ctx, "水印 Watermark", "Watermark")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
fn tree_path_for_id(id : String) -> String {
  match id {
    "kaguya" => "kaguya/"
    "packages" => "kaguya/packages/"
    "ui_dsl" => "kaguya/packages/ui_dsl/node.mbt"
    "ui_reactive" => "kaguya/packages/ui_reactive/signal.mbt"
    "ui_widgets" => "kaguya/packages/ui_widgets/desktop_widgets.mbt"
    "ui_table" => "kaguya/packages/ui_table/table.mbt"
    "engine_core" => "kaguya/packages/engine_core/headless_app.mbt"
    "cmd" => "kaguya/cmd/"
    "main_mbt" => "kaguya/cmd/main/main.mbt"
    _ => "kaguya/\{id}"
  }
}

///|
/// Page 2: Timeline & TreeView (`timeline-tree`)
fn page_timeline_tree(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let replay_rev : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let selected_node = @ui_reactive.use_signal("ui_widgets")
  let expanded_nodes : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "kaguya", "packages",
    ],
  )
  let checkable_mode = @ui_reactive.use_signal(true)
  let checked_nodes : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "ui_dsl", "ui_widgets",
    ],
  )
  let tree_filter = @ui_reactive.use_signal("")
  let last_toggle = @ui_reactive.use_signal(
    zh_en(
      ctx, "已默认勾选 2 个子包（父级分支自动呈现半选态 −）",
      "2 leaf packages pre-checked (parent branches display indeterminate − state)",
    ),
  )

  let milestones = [
    @ui_widgets.TimelineItem::new(
      title="v0.1.0 Protocol Freeze",
      description="Single-source binary batch opcodes locked in ui_protocol.",
      timestamp="09:00",
      tone=@ui_widgets.TimelineTone::Default,
    ),
    @ui_widgets.TimelineItem::new(
      title="Dev V8 HMR Connected",
      description="Component-level hot swap with retained Signal state slots.",
      timestamp="10:15",
      tone=@ui_widgets.TimelineTone::Info,
    ),
    @ui_widgets.TimelineItem::new(
      title="120Hz Spring Verification Passed",
      description="HeadlessApp multi-viewport audit passed with 0 layout issues.",
      timestamp="11:40",
      tone=@ui_widgets.TimelineTone::Success,
    ),
    @ui_widgets.TimelineItem::new(
      title="Shader Fallback Activated",
      description="EffectQuality stepped down to Reduced on integrated GPU.",
      timestamp="13:05",
      tone=@ui_widgets.TimelineTone::Warning,
    ),
    @ui_widgets.TimelineItem::new(
      title="Unsafe GenUI Node Blocked",
      description="DynamicActionRegistry rejected unregistered script payload.",
      timestamp="14:20",
      tone=@ui_widgets.TimelineTone::Danger,
    ),
  ]

  let tree_items : Array[@ui_base.HeadlessTreeItem] = [
    { id: "kaguya", label: "kaguya", depth: 0, has_children: true, },
    { id: "packages", label: "packages", depth: 1, has_children: true, },
    { id: "ui_dsl", label: "ui_dsl", depth: 2, has_children: false, },
    { id: "ui_reactive", label: "ui_reactive", depth: 2, has_children: false, },
    { id: "ui_widgets", label: "ui_widgets", depth: 2, has_children: false, },
    { id: "ui_table", label: "ui_table", depth: 2, has_children: false, },
    { id: "engine_core", label: "engine_core", depth: 2, has_children: false, },
    { id: "cmd", label: "cmd", depth: 1, has_children: true, },
    { id: "main_mbt", label: "main.mbt", depth: 2, has_children: false, },
  ]

  let timeline_code =
    #|@ui_widgets.timeline(
    #|  [
    #|    @ui_widgets.TimelineItem::new(
    #|      title="Protocol Freeze",
    #|      description="Binary opcodes locked in ui_protocol.",
    #|      timestamp="09:00",
    #|      tone=@ui_widgets.TimelineTone::Default,
    #|    ),
    #|    @ui_widgets.TimelineItem::new(
    #|      title="120Hz Verification Passed",
    #|      timestamp="11:40",
    #|      tone=@ui_widgets.TimelineTone::Success,
    #|    ),
    #|  ],
    #|  stagger_ms=45.0,
    #|)

  let tree_code =
    #|let selected = @ui_reactive.use_signal("ui_widgets")
    #|let expanded = @ui_reactive.use_signal(["kaguya", "packages"])
    #|let checked = @ui_reactive.use_signal(["ui_dsl", "ui_widgets"])
    #|let filter_query = @ui_reactive.use_signal("")
    #|// One-liner Expand All using tree_collect_all_ids(items):
    #|@ui_widgets.button("Expand All", on_click=fn() {
    #|  expanded.set(@ui_widgets.tree_collect_all_ids(items))
    #|})
    #|@ui_widgets.tree_view(
    #|  items,
    #|  selected~,
    #|  expanded~,
    #|  checkable=true, // Cascade check + indeterminate (−) branch state
    #|  checked~,
    #|  filter_query~,  // Live search with ancestor auto-expansion
    #|  indent_px=18.0,
    #|)

  let timeline_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "时间轴 Timeline", "Release Milestones Timeline"),
    description=zh_en(
      ctx, "涵盖 5 种 `TimelineTone` 语义色调与错峰入场动画。", "All 5 TimelineTone variants with staggered 120Hz enter animations.",
    ),
    code=timeline_code,
    test_id="demo-timeline",
    fn() {
      let render_tl = fn() -> @ui_dsl.Node {
        @ui_widgets.timeline(
          milestones,
          stagger_ms=45.0,
          test_id="demo-timeline-list",
        )
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
          @ui_widgets.button(
            "Replay Stagger",
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="timeline-replay-btn",
            on_click=fn() { replay_rev.update(fn(r) { r + 1 }) },
          ),
          themed_text_dyn(
            fn() { "Stagger: 45ms · Runs: \{replay_rev.get() + 1}" },
            size=12.5,
            muted=true,
          ),
        ]),
        @ui_dsl.show(
          fn() { replay_rev.get() % 2 == 0 },
          fallback=render_tl,
          render_tl,
        ),
      ])
    },
  )

  let tree_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "树形视图 TreeView (实时搜索 + 三态级联勾选)", "Kaguya Package TreeView (Live Filter & Tri-State Check)",
    ),
    description=zh_en(
      ctx, "支持绑定 filter_query 实时搜索并自动展开匹配祖先；通过 @ui_widgets.tree_collect_all_ids 一键全部展开/收起；默认开启 checkable=true，勾选子项时父级分支实时呈现半选（−）与全选级联。",
      "Supports live filter_query search with automatic ancestor expansion, one-click Expand/Collapse All via @ui_widgets.tree_collect_all_ids, and checkable=true tri-state cascade (− indeterminate / ✓ checked) checkboxes.",
    ),
    code=tree_code,
    test_id="demo-tree-view",
    fn() {
      let render_tree = fn(is_checkable : Bool) -> @ui_dsl.Node {
        @ui_widgets.tree_view(
          tree_items,
          selected=selected_node,
          expanded=expanded_nodes,
          label="Kaguya Workspace Tree",
          indent_px=18.0,
          checkable=is_checkable,
          checked=checked_nodes,
          filter_query=tree_filter,
          on_check=fn(ids) {
            ctx.message(
              zh_en(
                ctx,
                "已勾选 \{ids.length()} 个树节点",
                "Checked \{ids.length()} tree node(s)",
              ),
              variant=@ui_widgets.ToastVariant::Info,
            )
          },
          on_select=fn(id) { selected_node.set(id) },
          on_toggle_expand=fn(id, is_exp) {
            let state = if is_exp { "Expanded" } else { "Collapsed" }
            last_toggle.set("\{state} branch: \{id}")
          },
          test_id="demo-pkg-tree",
        )
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.text_input(
              tree_filter,
              placeholder=zh_en(
                ctx, "搜索节点（如 main、widget、table）...", "Filter nodes (e.g. main, widget, table)...",
              ),
              width=@ui_protocol.Size::Px(220.0),
              test_id="tree-filter-input",
            ),
            @ui_widgets.button(
              zh_en(ctx, "清空搜索", "Clear"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="tree-filter-clear-btn",
              on_click=fn() { tree_filter.set("") },
            ),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              zh_en(ctx, "全部展开", "Expand All"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="tree-expand-all-btn",
              on_click=fn() {
                expanded_nodes.set(@ui_widgets.tree_collect_all_ids(tree_items))
                last_toggle.set(
                  zh_en(
                    ctx, "已通过 tree_collect_all_ids 展开全部节点", "Expanded all nodes via tree_collect_all_ids",
                  ),
                )
              },
            ),
            @ui_widgets.button(
              zh_en(ctx, "全部收起", "Collapse All"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="tree-collapse-all-btn",
              on_click=fn() {
                expanded_nodes.set([])
                last_toggle.set(
                  zh_en(
                    ctx, "已收起全部目录", "Collapsed all directories",
                  ),
                )
              },
            ),
            @ui_widgets.switch_toggle(
              checkable_mode,
              label=zh_en(
                ctx, "三态勾选 (checkable)", "Tri-State Checkable",
              ),
              test_id="tree-checkable-toggle",
            ),
          ],
        ),
        @ui_dsl.show(
          fn() { checkable_mode.get() },
          fallback=fn() { render_tree(false) },
          fn() { render_tree(true) },
        ),
        readout_pill(
          fn() {
            let base = "Selected: \{tree_path_for_id(selected_node.get())} · \{last_toggle.get()}"
            if checkable_mode.get() {
              let cnt = checked_nodes.get().length()
              if ctx.is_zh() {
                "\{base} · 已勾选：\{cnt} 项"
              } else {
                "\{base} · Checked: \{cnt}"
              }
            } else {
              base
            }
          },
          test_id="tree-selected-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Timeline & TreeView API", [
    (
      "timeline(items, stagger_ms?)",
      "(Array[TimelineItem], Float)",
      "stagger_ms=40.0",
      zh_en(
        ctx, "错峰入场时间轴，支持 5 种 TimelineTone 语义色调", "Staggered event timeline supporting 5 TimelineTone semantic tones",
      ),
    ),
    (
      "tree_view(items)",
      "Array[@ui_base.HeadlessTreeItem]",
      "—",
      zh_en(
        ctx, "扁平深度描述的树节点数组", "Flat depth-annotated tree item descriptors",
      ),
    ),
    (
      "filter_query",
      "@ui_reactive.Signal[String]?",
      "None",
      zh_en(
        ctx, "响应式搜索关键字，自动展开匹配项的祖先路径并高亮",
        "Reactive filter query with automatic ancestor expansion and match tinting",
      ),
    ),
    (
      "tree_collect_all_ids(items)",
      "Array[HeadlessTreeItem] -> Array[String]",
      "—",
      zh_en(
        ctx, "提取全部节点 ID，一行实现全部展开/全选", "Collect all node IDs for one-liner Expand All / Check All",
      ),
    ),
    (
      "checkable / checked / on_check",
      "Bool / Signal[Array[String]]? / (Array[String]) -> Unit",
      "false",
      zh_en(
        ctx, "启用父子级联与半选（−）三态复选框多选模式", "Enable tri-state cascade (− indeterminate / ✓ checked) checkbox mode",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(
          ctx, "时间轴与树形视图 Timeline & Tree", "Timeline & Tree",
        ),
        subtitle=zh_en(
          ctx, "错峰入场事件时间轴与键盘友好的层级文件树。",
          "Staggered release timelines and keyboard-accessible hierarchical tree views.",
        ),
        badge="Data",
        test_id="page-header-timeline-tree",
      ),
      @chrome.demo_grid([timeline_demo, tree_demo]),
      api,
    ],
    test_id="page-timeline-tree",
  )

  let toc = [
    ("timeline", zh_en(ctx, "时间轴 Timeline", "Timeline")),
    ("tree-view", zh_en(ctx, "树形视图 TreeView", "TreeView")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
fn table_cell_value(row_idx : Int32, col_id : String) -> String {
  let pkgs = [
    "ui_dsl", "ui_reactive", "ui_widgets", "ui_table", "ui_markdown", "ui_editor",
    "ui_dynamic", "engine_core", "ui_protocol", "platform_shell",
  ]
  let tiers = ["Core", "Widget", "Engine", "AI-Native", "Shell"]
  let statuses = ["Active", "Active", "Healthy", "Warning", "Active"]
  let p = pkgs[row_idx % pkgs.length()]
  let tier = tiers[row_idx % tiers.length()]
  let status = statuses[row_idx % statuses.length()]
  let frame_ms = 2 + row_idx % 9
  match col_id {
    "id" => "ROW-\{row_idx + 1}"
    "pkg" => "\{p}#\{row_idx + 1}"
    "tier" => tier
    "status" => status
    "latency" => "\{frame_ms}.\{row_idx % 10} ms"
    _ => ""
  }
}

///|
/// Page 3: VirtualList & VirtualTable (`virtual-list-table`)
fn page_virtual_list_table(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let clicked_vlist_row : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(
    -1,
  )
  let vlist_sb_key = @ui_reactive.use_signal("overlay")
  let fixed_sb = @ui_reactive.use_signal(false)

  let table_state = @ui_table.TableState::new(
    [
      @ui_table.TableColumn::new(
        id="id",
        title="ID",
        width=76.0,
        min_width=60.0,
        frozen=true,
      ),
      @ui_table.TableColumn::new(
        id="pkg",
        title="Package",
        width=142.0,
        min_width=96.0,
      ),
      @ui_table.TableColumn::new(
        id="tier",
        title="Tier",
        width=90.0,
        min_width=72.0,
      ),
      @ui_table.TableColumn::new(
        id="status",
        title="Status",
        width=92.0,
        min_width=72.0,
      ),
      @ui_table.TableColumn::new(
        id="latency",
        title="Frame",
        width=84.0,
        min_width=68.0,
      ),
    ],
    row_height=34.0,
  )
  let filter_text = @ui_reactive.use_signal("")
  let selected_table_row : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(
    -1,
  )
  let _ = @ui_reactive.use_effect(fn() {
    table_state.set_filter(filter_text.get())
  })

  let vlist_code =
    #|let selected = @ui_reactive.use_signal(-1)
    #|let fixed_sb = @ui_reactive.use_signal(false)
    #|@ui_widgets.virtual_list(
    #|  fn() { 10000 },
    #|  item_height=36.0,
    #|  viewport_height=240.0,
    #|  width=@ui_protocol.Size::Fill,
    #|  overscan=4,
    #|  // Overlay (auto-hide, hover stays visible) | Fixed (12px gutter) | Hidden
    #|  scrollbar_mode=@ui_protocol.ScrollbarMode::Overlay,
    #|  fn(idx) {
    #|    @ui_base.headless_button(
    #|      @ui_dsl.row(children=[@ui_dsl.text("Row #\{idx + 1}")]),
    #|      "Select row #\{idx + 1}",
    #|      on_press=fn() { selected.set(idx) },
    #|    )
    #|  },
    #|)

  let vtable_code =
    #|let state = @ui_table.TableState::new([
    #|  @ui_table.TableColumn::new(id="id", title="ID", width=76.0, frozen=true),
    #|  @ui_table.TableColumn::new(id="pkg", title="Package", width=142.0),
    #|  @ui_table.TableColumn::new(id="status", title="Status", width=92.0),
    #|])
    #|@ui_table.virtual_table(
    #|  fn() { 500 },
    #|  state~,
    #|  cell_text=fn(row, col) { ... },
    #|  viewport_height=280.0,
    #|  width=@ui_protocol.Size::Fill,
    #|  selectable=true, // Multi-row checkboxes + indeterminate header select-all
    #|  render_expanded=fn(row) { @ui_dsl.text("Detail for row #\{row + 1}") },
    #|  on_row_select=fn(row) { ... },
    #|)

  let vlist_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "10,000 行虚拟列表 VirtualList（双模式可拖拽滚动条）",
      "10,000-Row VirtualList (Dual-Mode Draggable Scrollbar)",
    ),
    description=zh_en(
      ctx, "仅挂载可见窗口与 overscan 缓冲区；支持「浮动自动隐藏 (Overlay)」与「固定占位宽度 (Fixed · 12px)」两种滚动条模式，均可直接拖拽滑块或点击轨道跳转。",
      "Mounts only visible viewport rows + overscan; switch between Overlay (auto-hide, stays visible on hover) and Fixed (12px reserved gutter) draggable scrollbars.",
    ),
    code=vlist_code,
    test_id="demo-virtual-list",
    fn() {
      let render_vlist = fn(mode : @ui_protocol.ScrollbarMode) -> @ui_dsl.Node {
        @ui_widgets.virtual_list(
          fn() { 10000 },
          item_height=36.0,
          viewport_height=240.0,
          width=@ui_protocol.Size::Fill,
          overscan=4,
          scrollbar_mode=mode,
          label="10000 Virtual Rows",
          test_id="demo-vlist-10k",
          fn(idx) {
            let row_lbl = @ui_dsl.text(
              "Row #\{idx + 1} — Telemetry Event",
              size=13.0,
              weight=@ui_protocol.FontWeight::Medium,
              color=@ui_dsl.use_theme_peek().text_primary,
              animate=@ui_dsl.theme_transition(),
            )
            @ui_dsl.bind_text_style(row_lbl, fn() {
              let t = @ui_dsl.use_theme()
              let is_sel = clicked_vlist_row.get() == idx
              {
                font_size: 13.0,
                weight: if is_sel {
                  @ui_protocol.FontWeight::SemiBold
                } else {
                  @ui_protocol.FontWeight::Medium
                },
                color: if is_sel {
                  t.text_on_accent
                } else {
                  t.text_primary
                },
                align: @ui_protocol.TextAlign::Left,
                monospace: false,
              }
            })
            let row_node = @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.h(34.0),
                @ui_dsl.pad_xy(12.0, 6.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                @ui_dsl.radius(4.0),
                @ui_dsl.bg_dyn(fn() {
                  let t = @ui_dsl.use_theme()
                  if clicked_vlist_row.get() == idx {
                    t.accent_primary
                  } else if idx % 2 == 0 {
                    t.bg_surface
                  } else {
                    t.bg_surface_secondary
                  }
                }),
                @ui_dsl.animate(@ui_dsl.theme_transition()),
              ]),
              test_id="vlist-row-\{idx}",
              children=[
                row_lbl,
                @ui_widgets.badge(
                  if idx % 3 == 0 {
                    "OK"
                  } else {
                    "SYNC"
                  },
                  variant=if idx % 3 == 0 {
                    @ui_widgets.BadgeVariant::Success
                  } else {
                    @ui_widgets.BadgeVariant::Neutral
                  },
                ),
              ],
            )
            @ui_base.headless_button(row_node, "Select row \{idx + 1}", on_press=fn() {
              clicked_vlist_row.set(idx)
            })
          },
        )
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            themed_text(
              zh_en(ctx, "滚动条模式：", "Scrollbar Mode:"),
              size=12.5,
              muted=true,
            ),
            @ui_widgets.segmented_control(
              vlist_sb_key,
              [
                (
                  "overlay",
                  zh_en(
                    ctx, "浮动自动隐藏 (Overlay)", "Overlay Auto-Hide",
                  ),
                ),
                (
                  "fixed",
                  zh_en(
                    ctx, "固定占位宽度 (Fixed)", "Fixed Gutter (12px)",
                  ),
                ),
              ],
              test_id="vlist-scrollbar-mode-switch",
              on_change=fn(mode) { fixed_sb.set(mode == "fixed") },
            ),
          ],
        ),
        themed_text_dyn(
          fn() {
            if fixed_sb.get() {
              zh_en(
                ctx, "固定占位宽度 (ScrollbarMode::Fixed)：右侧固定占用 12px 宽度，常驻显示且可拖拽",
                "Fixed (ScrollbarMode::Fixed): reserves 12px width on the right, always visible and draggable",
              )
            } else {
              zh_en(
                ctx, "浮动自动隐藏 (ScrollbarMode::Overlay)：浮动在内容上方，悬停显示不消失，可直接拖拽",
                "Overlay (ScrollbarMode::Overlay): floats over content, stays visible on hover, directly draggable",
              )
            }
          },
          size=12.5,
          muted=true,
          test_id="vlist-scrollbar-mode-desc",
        ),
        readout_pill(
          fn() {
            let idx = clicked_vlist_row.get()
            let mode_lbl = if fixed_sb.get() {
              "Fixed (12px)"
            } else {
              "Overlay"
            }
            if idx < 0 {
              "Mode: \{mode_lbl} · Total rows: 10,000 · Drag scrollbar or click any row below"
            } else {
              "Mode: \{mode_lbl} · Selected virtual row #\{idx + 1} / 10,000 — Stream event payload #\{idx + 1}"
            }
          },
          test_id="vlist-selected-readout",
        ),
        @ui_dsl.show(
          fn() { fixed_sb.get() },
          fallback=fn() { render_vlist(@ui_protocol.ScrollbarMode::Overlay) },
          fn() { render_vlist(@ui_protocol.ScrollbarMode::Fixed) },
        ),
      ])
    },
  )

  let vtable_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "500 行虚拟数据表 @ui_table.virtual_table (多选 / 列宽拖拽 / 行展开)",
      "500-Row VirtualTable (Selectable, Column Resize & Expandable Rows)",
    ),
    description=zh_en(
      ctx, "支持表头三态全选/多行勾选（selectable=true）、列头右边缘拖拽实时调整列宽、点击行首 ▸ 展开详情面板（render_expanded）、冻结首列、排序与实时搜索过滤。",
      "Multi-row selection with indeterminate select-all (selectable=true), draggable column-header resize handles, expandable row detail panels (render_expanded), frozen leading column, sorting, and live filtering.",
    ),
    code=vtable_code,
    test_id="demo-virtual-table",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.text_input(
              filter_text,
              placeholder=zh_en(
                ctx, "过滤行（如 Core、Warning）...", "Filter rows (Core, Warning)...",
              ),
              width=@ui_protocol.Size::Px(220.0),
              test_id="vtable-filter-input",
            ),
            @ui_widgets.button(
              "Sort Package",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="vtable-sort-pkg-btn",
              on_click=fn() { let _ = table_state.toggle_sort("pkg") },
            ),
            @ui_widgets.button(
              "Sort Status",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="vtable-sort-status-btn",
              on_click=fn() { let _ = table_state.toggle_sort("status") },
            ),
            @ui_widgets.button(
              zh_en(ctx, "重置列宽", "Reset Widths"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="vtable-reset-widths-btn",
              on_click=fn() {
                table_state.set_column_width("id", 76.0)
                table_state.set_column_width("pkg", 142.0)
                table_state.set_column_width("tier", 90.0)
                table_state.set_column_width("status", 92.0)
                table_state.set_column_width("latency", 84.0)
              },
            ),
            @ui_widgets.button(
              zh_en(ctx, "清空勾选", "Clear Selection"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="vtable-clear-sel-btn",
              on_click=fn() { table_state.clear_selection() },
            ),
            @ui_widgets.button(
              zh_en(ctx, "清空过滤", "Clear Filter"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="vtable-filter-clear-btn",
              on_click=fn() { filter_text.set("") },
            ),
          ],
        ),
        @ui_table.virtual_table(
          fn() { 500 },
          state=table_state,
          cell_text=table_cell_value,
          viewport_height=280.0,
          width=@ui_protocol.Size::Fill,
          label="500-Row Package Telemetry Table",
          selectable=true,
          render_expanded=fn(row_idx) {
            let rid = table_cell_value(row_idx, "id")
            let pkg = table_cell_value(row_idx, "pkg")
            let tier = table_cell_value(row_idx, "tier")
            let status = table_cell_value(row_idx, "status")
            let lat = table_cell_value(row_idx, "latency")
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              gap=12.0,
              cross_gap=6.0,
              align=@ui_protocol.Align::Center,
              justify=@ui_protocol.Justify::SpaceBetween,
              flex_wrap=@ui_protocol.FlexWrap::Wrap,
              children=[
                @ui_dsl.column(gap=4.0, children=[
                  themed_text(
                    "\{rid} · \{pkg} (\{tier})",
                    size=13.0,
                    weight=@ui_protocol.FontWeight::SemiBold,
                  ),
                  themed_text(
                    "Status: \{status} · Frame budget: \{lat} · Drag column header right edges to resize columns.",
                    size=12.0,
                    muted=true,
                  ),
                ]),
                @ui_widgets.button(
                  zh_en(ctx, "检查行遥测", "Inspect Telemetry"),
                  variant=@ui_widgets.ButtonVariant::Secondary,
                  on_click=fn() {
                    ctx.message(
                      "Inspected \{rid} (\{pkg})",
                      variant=@ui_widgets.ToastVariant::Info,
                    )
                  },
                ),
              ],
            )
          },
          test_id="demo-vtable-500",
          on_row_select=fn(row_idx) { selected_table_row.set(row_idx) },
        ),
        readout_pill(
          fn() {
            let sort_desc = match table_state.sort.get() {
              Some(s) => {
                let dir = match s.direction {
                  @ui_table.SortDirection::Asc => "Asc"
                  @ui_table.SortDirection::Desc => "Desc"
                  @ui_table.SortDirection::None => "None"
                }
                "\{s.column_id} (\{dir})"
              }
              None => "None"
            }
            let r = selected_table_row.get()
            let sel_cnt = table_state.selected_rows.get().length()
            let exp_cnt = table_state.expanded_rows.get().length()
            let pkg_w = table_state.column_width("pkg").to_int()
            let row_info = if r < 0 {
              "None"
            } else {
              "\{table_cell_value(r, "id")} (\{table_cell_value(r, "pkg")})"
            }
            "Sort: \{sort_desc} · Checked: \{sel_cnt} · Expanded: \{exp_cnt} · pkg_w: \{pkg_w}px · Focus: \{row_info}"
          },
          test_id="vtable-selected-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="VirtualList & VirtualTable API", [
    (
      "virtual_list(count, item_height~, viewport_height~)",
      "(() -> Int32, Float, Float)",
      "—",
      zh_en(
        ctx, "定高虚拟滚动容器，按需挂载可见窗口", "Fixed-height virtualized scroller mounting only visible rows",
      ),
    ),
    (
      "scrollbar_mode",
      "@ui_protocol.ScrollbarMode (Overlay | Fixed | Hidden)",
      "Overlay",
      zh_en(
        ctx, "滚动条模式：Overlay（浮动自动隐藏、悬停常显可拖拽）、Fixed（固定占用 12px 右侧宽度）或 Hidden",
        "Scrollbar presentation: Overlay (floats over content), Fixed (12px reserved gutter), or Hidden",
      ),
    ),
    (
      "@ui_table.TableState::new(cols)",
      "Array[TableColumn]",
      "—",
      zh_en(
        ctx, "管理列宽拖拽调整、冻结列、排序、过滤、多行勾选与行展开状态",
        "Manages interactive column widths, frozen columns, sort, filter, multi-selection, and expanded rows",
      ),
    ),
    (
      "selectable",
      "Bool",
      "false",
      zh_en(
        ctx, "启用行复选框与表头三态全选/半选复选框", "Enable row checkboxes and indeterminate header select-all checkbox",
      ),
    ),
    (
      "render_expanded",
      "((Int32) -> @ui_dsl.Node)?",
      "None",
      zh_en(
        ctx, "自定义行展开详情渲染器，自动在行首渲染 ▸/▾ 展开按钮",
        "Custom expandable row detail renderer with leading ▸/▾ disclosure toggle",
      ),
    ),
    (
      "on_row_select",
      "((Int32) -> Unit)?",
      "None",
      zh_en(
        ctx, "行点击选中回调，传入源数据行索引", "Row click callback receiving the underlying dataset row index",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(
          ctx, "虚拟列表与数据表 VirtualList & Table", "VirtualList & VirtualTable",
        ),
        subtitle=zh_en(
          ctx, "万级行虚拟窗口与可排序、可过滤的冻结列虚拟数据表。",
          "10,000-row virtualized list and sortable, filterable 500-row virtual table.",
        ),
        badge="10k+",
        test_id="page-header-virtual-list-table",
      ),
      @chrome.demo_grid([vlist_demo, vtable_demo], single_col=true),
      api,
    ],
    test_id="page-virtual-list-table",
  )

  let toc = [
    (
      "virtual-list",
      zh_en(ctx, "虚拟列表 VirtualList", "VirtualList (10k)"),
    ),
    (
      "virtual-table",
      zh_en(ctx, "虚拟数据表 VirtualTable", "VirtualTable (500)"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Page 4: Markdown, CodeEditor & Dynamic UI (`markdown-editor`)
fn page_markdown_editor(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let md_arch =
    #|### Kaguya Dual-Track Architecture
    #|
    #|Kaguya combines **Dev V8 HMR** with pure **Native AOT** release builds.
    #|
    #|- Single-source binary protocol in `ui_protocol`
    #|- 120Hz render-thread springs via `engine_core`
    #|- Zero release bloat when optional packages are unused
    #|
    #|> Run-once components prevent accidental full-tree rerenders.
  let md_table =
    #|### Package Benchmarks
    #|
    #|| Package | Target | C FFI |
    #|| --- | --- | --- |
    #|| ui_dsl | all | None |
    #|| ui_markdown | all | None |
    #|| ui_dynamic | all | None |
    #|
    #|```mbt
    #|let count = @ui_reactive.use_signal(0)
    #|@ui_dsl.text_dyn(fn() { "Count: \{count.get()}" })
    #|```

  let md_source = @ui_reactive.use_signal(md_arch)

  let stream_chunks = [
    "### AI Architecture Assistant\n\n", "Analyzing **Kaguya** reactive graph... ",
    "Found `0` untracked reads across all mounted components.\n\n", "- Render cadence locked at **120Hz**\n",
    "- Binary batch flushed once per frame\n\n", "> Stream complete: ready for Native AOT verification.\n",
  ]
  let stream_state = @ui_markdown.StreamingMarkdownState::new(
    initial="### Live AI Stream\n\nClick **Append AI Token** to stream Markdown blocks incrementally.\n\n",
  )
  let stream_step : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)

  let mbt_sample =
    #|///|
    #|fn counter_card() -> @ui_dsl.Node {
    #|  let count = @ui_reactive.use_state("count", 0)
    #|  @ui_dsl.column(gap=8.0, children=[
    #|    @ui_dsl.text_dyn(fn() { "Count: \{count.get()}" }),
    #|    @ui_widgets.button("Increment", on_click=fn() {
    #|      count.update(fn(v) { v + 1 })
    #|    }),
    #|  ])
    #|}
  let json_sample =
    #|{
    #|  "type": "card",
    #|  "title": "Kaguya GenUI Payload",
    #|  "children": [
    #|    { "type": "badge", "label": "Verified", "tone": "success" },
    #|    { "type": "progress", "value": 0.85 }
    #|  ]
    #|}

  let editor_lang = @ui_reactive.use_signal("mbt")
  let show_lines = @ui_reactive.use_signal(true)
  let mbt_editor_state = @ui_editor.CodeEditorState::new(
    initial=mbt_sample,
    language=@ui_editor.SyntaxLanguage::MoonBit,
  )
  let json_editor_state = @ui_editor.CodeEditorState::new(
    initial=json_sample,
    language=@ui_editor.SyntaxLanguage::Json,
  )
  let editor_ops : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)

  let genui_preset_release =
    #|{
    #|  "type": "card",
    #|  "title": "Release Readiness Card",
    #|  "subtitle": "Rendered natively from constrained GenUI JSON",
    #|  "test_id": "genui-release-card",
    #|  "children": [
    #|    {
    #|      "type": "row",
    #|      "gap": 8,
    #|      "children": [
    #|        { "type": "badge", "label": "Native AOT", "tone": "accent" },
    #|        { "type": "badge", "label": "0 Audit Issues", "tone": "success" }
    #|      ]
    #|    },
    #|    { "type": "progress", "value": 0.82 },
    #|    { "type": "button", "label": "Deploy v0.1.0", "action": "deploy_release", "payload": { "version": "0.1.0" }, "variant": "primary", "test_id": "genui-deploy-btn" }
    #|  ]
    #|}
  let genui_preset_ops =
    #|{
    #|  "type": "card",
    #|  "title": "Canary Health Panel",
    #|  "subtitle": "Live allow-listed action dispatch without eval/WebView",
    #|  "test_id": "genui-ops-card",
    #|  "children": [
    #|    { "type": "alert", "title": "Canary 120Hz Stable", "body": "99.98% frames within 8.33ms budget.", "tone": "success" },
    #|    { "type": "switch", "label": "Enable Canary Rollout", "checked": true, "action": "toggle_canary" },
    #|    { "type": "button", "label": "Run Layout Audit", "action": "run_audit", "variant": "secondary", "test_id": "genui-audit-btn" }
    #|  ]
    #|}
  let genui_preset_unsafe =
    #|{
    #|  "type": "script",
    #|  "text": "alert('blocked by whitelist')"
    #|}

  let dynamic_json = @ui_reactive.use_signal(genui_preset_release)
  let dynamic_action_log = @ui_reactive.use_signal(
    "Click any button inside the Dynamic UI surface to trigger an allow-listed host action.",
  )
  let registry = @ui_dynamic.DynamicActionRegistry::new()
  registry.register("deploy_release", fn(payload) {
    let ver = match payload.get("version") {
      Some(Json::String(v)) => v
      _ => "latest"
    }
    dynamic_action_log.set(
      "Dispatched allow-listed action: deploy_release (version=\{ver})",
    )
    ctx.notify(
      "GenUI action: deploy_release (\{ver})",
      variant=@ui_widgets.ToastVariant::Success,
    )
  })
  registry.register("toggle_canary", fn(_payload) {
    dynamic_action_log.set("Dispatched allow-listed action: toggle_canary")
    ctx.notify(
      "GenUI action: toggle_canary",
      variant=@ui_widgets.ToastVariant::Info,
    )
  })
  registry.register("run_audit", fn(_payload) {
    dynamic_action_log.set(
      "Dispatched allow-listed action: run_audit -> 0 defects",
    )
    ctx.notify(
      "GenUI action: run_audit passed",
      variant=@ui_widgets.ToastVariant::Success,
    )
  })

  let md_code =
    #|let source = @ui_reactive.use_signal("### Hello **Kaguya**")
    #|@ui_markdown.markdown_view(source)
    #|
    #|let stream = @ui_markdown.StreamingMarkdownState::new()
    #|stream.append_chunk("Streaming **token** chunk...\n\n")
    #|@ui_markdown.streaming_markdown_view(stream)

  let editor_code =
    #|let state = @ui_editor.CodeEditorState::new(
    #|  initial="let x = 42",
    #|  language=@ui_editor.SyntaxLanguage::MoonBit,
    #|)
    #|@ui_editor.code_editor(
    #|  state,
    #|  width=@ui_protocol.Size::Fill,
    #|  height=@ui_protocol.Size::Px(220.0),
    #|  show_line_numbers=true,
    #|)

  let dynamic_code =
    #|let registry = @ui_dynamic.DynamicActionRegistry::new()
    #|registry.register("deploy_release", fn(_payload) { ... })
    #|let payload = @ui_reactive.use_signal("{\"type\":\"card\",\"title\":\"AI Card\",\"children\":[]}")
    #|@ui_dynamic.dynamic_ui_surface(payload, registry)

  let md_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "Markdown 与流式渲染", "Markdown & Streaming Markdown",
    ),
    description=zh_en(
      ctx, "纯 MoonBit 块级解析与增量流式 AI Token 渲染（已稳定块零重建）。",
      "Pure MoonBit Markdown renderer plus incremental streaming view for live AI tokens.",
    ),
    code=md_code,
    test_id="demo-markdown",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Doc: Architecture",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="md-preset-arch",
              on_click=fn() { md_source.set(md_arch) },
            ),
            @ui_widgets.button(
              "Doc: Table & Code",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="md-preset-table",
              on_click=fn() { md_source.set(md_table) },
            ),
          ],
        ),
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad(12.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          children=[
            @ui_markdown.markdown_view(md_source, test_id="demo-md-view"),
          ],
        ),
        @ui_widgets.divider(),
        @ui_dsl.row(
          gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Append AI Token",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="md-stream-append-btn",
              on_click=fn() {
                let idx = stream_step.peek()
                if idx < stream_chunks.length() {
                  stream_state.append_chunk(stream_chunks[idx])
                  stream_step.set(idx + 1)
                } else {
                  stream_state.append_chunk(
                    "- Additional streamed insight #\{idx + 1}\n",
                  )
                  stream_step.set(idx + 1)
                }
              },
            ),
            @ui_widgets.button(
              "Finish Stream",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="md-stream-finish-btn",
              on_click=fn() { stream_state.finish() },
            ),
            @ui_widgets.button(
              "Reset Stream",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="md-stream-reset-btn",
              on_click=fn() {
                stream_state.reset()
                stream_step.set(0)
              },
            ),
            themed_text_dyn(
              fn() {
                let _ = stream_step.get()
                "Settled blocks: \{stream_state.settled_blocks.get().length()}"
              },
              size=12.5,
              muted=true,
            ),
          ],
        ),
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad(12.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          children=[
            @ui_markdown.streaming_markdown_view(
              stream_state,
              test_id="demo-md-stream-view",
            ),
          ],
        ),
      ])
    },
  )

  let editor_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "代码编辑器 @ui_editor.code_editor", "Live Code Editor",
    ),
    description=zh_en(
      ctx, "内置 PieceTable 编辑缓冲区、MoonBit / JSON 语法高亮、行号开关与撤销重做。",
      "Editable PieceTable buffer with MoonBit / JSON highlighting, line numbers, and undo/redo.",
    ),
    code=editor_code,
    test_id="demo-code-editor",
    fn() {
      let active_editor = fn() -> @ui_editor.CodeEditorState {
        if editor_lang.peek() == "json" {
          json_editor_state
        } else {
          mbt_editor_state
        }
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.segmented_control(
              editor_lang,
              [("mbt", "MoonBit"), ("json", "JSON")],
              test_id="editor-lang-switch",
            ),
            @ui_widgets.button(
              "Insert Comment",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="editor-insert-btn",
              on_click=fn() {
                let st = active_editor()
                if editor_lang.peek() == "json" {
                  st.insert_at_cursors(" ")
                } else {
                  st.insert_at_cursors("// edited\n")
                }
                editor_ops.update(fn(n) { n + 1 })
              },
            ),
            @ui_widgets.button(
              "Undo",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="editor-undo-btn",
              on_click=fn() {
                let _ = active_editor().undo()
                editor_ops.update(fn(n) { n + 1 })
              },
            ),
            @ui_widgets.button(
              "Redo",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="editor-redo-btn",
              on_click=fn() {
                let _ = active_editor().redo()
                editor_ops.update(fn(n) { n + 1 })
              },
            ),
            @ui_widgets.switch_toggle(
              show_lines,
              label="Line Numbers",
              test_id="editor-line-numbers-toggle",
            ),
          ],
        ),
        @ui_dsl.show(fn() { editor_lang.get() == "mbt" && show_lines.get() }, fn() {
          @ui_editor.code_editor(
            mbt_editor_state,
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(220.0),
            show_line_numbers=true,
            label="MoonBit Code Editor",
            test_id="demo-editor-mbt",
          )
        }),
        @ui_dsl.show(fn() { editor_lang.get() == "mbt" && !show_lines.get() }, fn() {
          @ui_editor.code_editor(
            mbt_editor_state,
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(220.0),
            show_line_numbers=false,
            label="MoonBit Code Editor (No Line Numbers)",
            test_id="demo-editor-mbt-plain",
          )
        }),
        @ui_dsl.show(fn() { editor_lang.get() == "json" && show_lines.get() }, fn() {
          @ui_editor.code_editor(
            json_editor_state,
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(220.0),
            show_line_numbers=true,
            label="JSON Code Editor",
            test_id="demo-editor-json",
          )
        }),
        @ui_dsl.show(
          fn() { editor_lang.get() == "json" && !show_lines.get() },
          fn() {
            @ui_editor.code_editor(
              json_editor_state,
              width=@ui_protocol.Size::Fill,
              height=@ui_protocol.Size::Px(220.0),
              show_line_numbers=false,
              label="JSON Code Editor (No Line Numbers)",
              test_id="demo-editor-json-plain",
            )
          },
        ),
        readout_pill(
          fn() {
            let lang_lbl = if editor_lang.get() == "json" {
              "JSON"
            } else {
              "MoonBit"
            }
            "Language: \{lang_lbl} · Line numbers: \{show_lines.get()} · Edits: \{editor_ops.get()}"
          },
          test_id="editor-status-readout",
        ),
      ])
    },
  )

  let dynamic_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "安全生成式 UI 沙箱 @ui_dynamic.dynamic_ui_surface", "Safe JSON Generative UI Sandbox",
    ),
    description=zh_en(
      ctx, "点击预设实时切换 JSON 载荷并渲染原生组件；仅允许白名单节点与已注册动作。",
      "Swap constrained JSON payloads to render native UI dynamically with strict action allow-listing.",
    ),
    code=dynamic_code,
    test_id="demo-dynamic-ui",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Preset: Release Card",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="genui-preset-release",
              on_click=fn() { dynamic_json.set(genui_preset_release) },
            ),
            @ui_widgets.button(
              "Preset: Canary Ops",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="genui-preset-ops",
              on_click=fn() { dynamic_json.set(genui_preset_ops) },
            ),
            @ui_widgets.button(
              "Preset: Blocked <script>",
              variant=@ui_widgets.ButtonVariant::Danger,
              test_id="genui-preset-unsafe",
              on_click=fn() { dynamic_json.set(genui_preset_unsafe) },
            ),
          ],
        ),
        @ui_dynamic.dynamic_ui_surface(
          dynamic_json,
          registry,
          test_id="demo-genui-surface",
        ),
        readout_pill(
          fn() { dynamic_action_log.get() },
          test_id="genui-action-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(
    ctx,
    title="Markdown, CodeEditor & Dynamic UI API",
    [
      (
        "@ui_markdown.markdown_view(sig)",
        "@ui_reactive.Signal[String]",
        "—",
        zh_en(
          ctx, "响应式 Markdown 全量渲染器", "Reactive Markdown document renderer",
        ),
      ),
      (
        "@ui_markdown.streaming_markdown_view(state)",
        "StreamingMarkdownState",
        "—",
        zh_en(
          ctx, "支持 append_chunk / finish / reset 的增量流式视图", "Incremental streaming view with append_chunk / finish / reset",
        ),
      ),
      (
        "@ui_editor.code_editor(state)",
        "CodeEditorState",
        "—",
        zh_en(
          ctx, "支持 MoonBit / Json / Plain 语法高亮与行号的代码编辑器",
          "Syntax-highlighted editor supporting MoonBit / Json / Plain",
        ),
      ),
      (
        "@ui_dynamic.dynamic_ui_surface(json, registry)",
        "(Signal[String], DynamicActionRegistry)",
        "—",
        zh_en(
          ctx, "白名单校验的 JSON 生成式 UI 渲染沙箱", "Whitelist-validated JSON Generative UI rendering surface",
        ),
      ),
    ],
  )

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(
          ctx, "Markdown / 代码编辑器 / 生成式 UI", "Markdown, CodeEditor & Dynamic UI",
        ),
        subtitle=zh_en(
          ctx, "纯 MoonBit 富文档流式渲染、语法高亮代码编辑器与安全 JSON 生成式界面。",
          "Streaming Markdown, PieceTable code editor, and whitelist-safe Generative UI.",
        ),
        badge="AI-Native",
        test_id="page-header-markdown-editor",
      ),
      @chrome.demo_grid([md_demo, editor_demo, dynamic_demo], single_col=true),
      api,
    ],
    test_id="page-markdown-editor",
  )

  let toc = [
    ("markdown", zh_en(ctx, "Markdown 与流式渲染", "Markdown & Streaming")),
    ("code-editor", zh_en(ctx, "代码编辑器", "CodeEditor")),
    ("dynamic-ui", zh_en(ctx, "生成式 UI 沙箱", "Dynamic UI Surface")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Page 5: Progress, Spinner, Skeleton, EmptyState & ResultView (`feedback-states`)
fn page_feedback_states(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let progress : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(60.0)
  let skeleton_loaded = @ui_reactive.use_signal(false)
  let empty_action_count : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(
    0,
  )
  let result_mode = @ui_reactive.use_signal("success")

  let progress_code =
    #|let progress = @ui_reactive.use_signal((60.0 : Float))
    #|@ui_widgets.progress_bar(
    #|  fn() { progress.get() },
    #|  max=100.0,
    #|  width=280.0,
    #|  height=10.0,
    #|  label="Build Progress",
    #|)
    #|@ui_widgets.spinner(size=@ui_widgets.SpinnerSize::Md, label="Syncing...")

  let skeleton_code =
    #|@ui_dsl.column(gap=10.0, children=[
    #|  @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
    #|    @ui_widgets.skeleton(width=@ui_protocol.Size::Px(40.0), height=@ui_protocol.Size::Px(40.0), radius=20.0),
    #|    @ui_widgets.skeleton(width=@ui_protocol.Size::Px(160.0), height=@ui_protocol.Size::Px(16.0), radius=6.0),
    #|  ]),
    #|  @ui_widgets.skeleton(width=@ui_protocol.Size::Fill, height=@ui_protocol.Size::Px(14.0), radius=6.0),
    #|])

  let empty_code =
    #|@ui_widgets.empty_state(
    #|  "No Snapshots Yet",
    #|  description="Capture a baseline snapshot to compare visual regressions.",
    #|  icon_text="[ ]",
    #|  action_label="Create Snapshot",
    #|  on_action=fn() { ... },
    #|)

  let result_code =
    #|@ui_widgets.result_view(
    #|  @ui_widgets.ResultStatus::Success,
    #|  "Release Verified",
    #|  subtitle="All 120Hz layout and visual diff gates passed.",
    #|  actions=[@ui_widgets.button("View Report")],
    #|)

  let progress_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "进度条与加载指示 Progress & Spinner", "ProgressBar & Spinner",
    ),
    description=zh_en(
      ctx, "支持 +10/-10 交互控制的进度条与 Sm / Md / Lg 三档加载指示器。",
      "Interactive progress bar with +10/-10 controls and Sm / Md / Lg spinners.",
    ),
    code=progress_code,
    test_id="demo-progress-spinner",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
          @ui_widgets.progress_bar(
            fn() { progress.get() },
            max=100.0,
            width=280.0,
            height=10.0,
            label="AOT Compilation",
            test_id="demo-progress-bar",
          ),
          @ui_dsl.row(
            gap=8.0,
            align=@ui_protocol.Align::Center,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            children=[
              @ui_widgets.button(
                "-10%",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="progress-dec-btn",
                on_click=fn() {
                  progress.update(fn(v) {
                    let next = v - (10.0 : Float)
                    if next < (0.0 : Float) {
                      (0.0 : Float)
                    } else {
                      next
                    }
                  })
                },
              ),
              @ui_widgets.button(
                "+10%",
                variant=@ui_widgets.ButtonVariant::Primary,
                test_id="progress-inc-btn",
                on_click=fn() {
                  progress.update(fn(v) {
                    let next = v + (10.0 : Float)
                    if next > (100.0 : Float) {
                      (100.0 : Float)
                    } else {
                      next
                    }
                  })
                },
              ),
              themed_text_dyn(
                fn() { "\{progress.get().to_int()}%" },
                size=13.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                accent=true,
                test_id="progress-readout",
              ),
            ],
          ),
        ]),
        @ui_widgets.divider(),
        @ui_dsl.row(
          gap=18.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.spinner(
              size=@ui_widgets.SpinnerSize::Sm,
              label="Sm",
              test_id="demo-spinner-sm",
            ),
            @ui_widgets.spinner(
              size=@ui_widgets.SpinnerSize::Md,
              label="Md",
              test_id="demo-spinner-md",
            ),
            @ui_widgets.spinner(
              size=@ui_widgets.SpinnerSize::Lg,
              label="Lg",
              test_id="demo-spinner-lg",
            ),
          ],
        ),
      ])
    },
  )

  let skeleton_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "骨架屏 Skeleton", "Skeleton Placeholder Card"),
    description=zh_en(
      ctx, "在异步资源就绪前维持布局几何稳定，防止页面跳动。",
      "Preserves layout geometry before async data settles; toggle to preview loaded state.",
    ),
    code=skeleton_code,
    test_id="demo-skeleton",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.button(
          "Toggle Loaded State",
          variant=@ui_widgets.ButtonVariant::Secondary,
          test_id="skeleton-toggle-btn",
          on_click=fn() { skeleton_loaded.update(fn(v) { !v }) },
        ),
        @ui_dsl.show(
          fn() { !skeleton_loaded.get() },
          fallback=fn() {
            @ui_widgets.card(
              padding=@ui_protocol.Edge::all(14.0),
              gap=10.0,
              width=@ui_protocol.Size::Fill,
              test_id="skeleton-loaded-card",
              children=[
                @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
                  @ui_widgets.avatar(
                    "Kaguya Engine",
                    size=40.0,
                    status=@ui_widgets.AvatarStatus::Online,
                  ),
                  @ui_dsl.column(gap=2.0, children=[
                    themed_text(
                      "Kaguya Engine Core",
                      size=14.0,
                      weight=@ui_protocol.FontWeight::SemiBold,
                    ),
                    themed_text(
                      "Loaded in 4.2ms · 120Hz ready",
                      size=12.0,
                      muted=true,
                    ),
                  ]),
                ]),
                themed_text(
                  "All layout tracks and typography metrics hydrated seamlessly.",
                  size=13.0,
                ),
              ],
            )
          },
          fn() {
            @ui_widgets.card(
              padding=@ui_protocol.Edge::all(14.0),
              gap=10.0,
              width=@ui_protocol.Size::Fill,
              test_id="skeleton-placeholder-card",
              children=[
                @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
                  @ui_widgets.skeleton(
                    width=@ui_protocol.Size::Px(40.0),
                    height=@ui_protocol.Size::Px(40.0),
                    radius=20.0,
                    test_id="skeleton-avatar",
                  ),
                  @ui_dsl.column(flex_grow=1.0, gap=6.0, children=[
                    @ui_widgets.skeleton(
                      width=@ui_protocol.Size::Px(150.0),
                      height=@ui_protocol.Size::Px(14.0),
                      radius=4.0,
                    ),
                    @ui_widgets.skeleton(
                      width=@ui_protocol.Size::Px(100.0),
                      height=@ui_protocol.Size::Px(10.0),
                      radius=4.0,
                    ),
                  ]),
                ]),
                @ui_widgets.skeleton(
                  width=@ui_protocol.Size::Fill,
                  height=@ui_protocol.Size::Px(12.0),
                  radius=4.0,
                ),
                @ui_widgets.skeleton(
                  width=@ui_protocol.Size::Px(200.0),
                  height=@ui_protocol.Size::Px(12.0),
                  radius=4.0,
                ),
              ],
            )
          },
        ),
      ])
    },
  )

  let empty_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "空状态 EmptyState", "Empty State with Recovery CTA"),
    description=zh_en(
      ctx, "当列表或检索为空时提供清晰的引导与恢复动作按钮。",
      "Clear empty-list placeholder with a primary recovery CTA.",
    ),
    code=empty_code,
    test_id="demo-empty-state",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.empty_state(
          "No Visual Snapshots Yet",
          description="Run your first HeadlessApp capture to establish a baseline.",
          icon_text="[ ]",
          action_label="Create Snapshot",
          on_action=fn() {
            empty_action_count.update(fn(c) { c + 1 })
            ctx.notify(
              "Baseline snapshot queued",
              variant=@ui_widgets.ToastVariant::Success,
            )
          },
          test_id="demo-empty-widget",
        ),
        readout_pill(
          fn() { "Recovery CTA triggered: \{empty_action_count.get()} times" },
          test_id="empty-cta-readout",
        ),
      ])
    },
  )

  let result_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "结果页 ResultView", "Switchable ResultView"),
    description=zh_en(
      ctx, "一键切换 Success / Error / Warning / Info / NotFound 五种结果语义状态。",
      "Switch live across Success, Error, Warning, Info, and NotFound result states.",
    ),
    code=result_code,
    test_id="demo-result-view",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.segmented_control(
          result_mode,
          [
            ("success", "Success"),
            ("error", "Error"),
            ("warning", "Warning"),
            ("info", "Info"),
            ("notfound", "NotFound"),
          ],
          test_id="result-status-switch",
        ),
        @ui_dsl.show(fn() { result_mode.get() == "success" }, fn() {
          @ui_widgets.result_view(
            @ui_widgets.ResultStatus::Success,
            "Build & Audit Passed",
            subtitle="0 warnings across Native AOT and JS dual targets.",
            actions=[
              @ui_widgets.button(
                "Continue",
                variant=@ui_widgets.ButtonVariant::Primary,
                on_click=fn() {
                  ctx.notify(
                    "Continuing workflow",
                    variant=@ui_widgets.ToastVariant::Success,
                  )
                },
              ),
            ],
            test_id="result-view-success",
          )
        }),
        @ui_dsl.show(fn() { result_mode.get() == "error" }, fn() {
          @ui_widgets.result_view(
            @ui_widgets.ResultStatus::Error,
            "Shader Validation Failed",
            subtitle="Uniform binding slot 2 expected Float4 but received Float2.",
            actions=[
              @ui_widgets.button(
                "Retry Check",
                variant=@ui_widgets.ButtonVariant::Danger,
                on_click=fn() { result_mode.set("success") },
              ),
            ],
            test_id="result-view-error",
          )
        }),
        @ui_dsl.show(fn() { result_mode.get() == "warning" }, fn() {
          @ui_widgets.result_view(
            @ui_widgets.ResultStatus::Warning,
            "Reduced Effect Quality",
            subtitle="Backdrop blur radius clamped to maintain 120Hz frame budget.",
            actions=[
              @ui_widgets.button(
                "Inspect Settings",
                variant=@ui_widgets.ButtonVariant::Secondary,
                on_click=fn() { result_mode.set("info") },
              ),
            ],
            test_id="result-view-warning",
          )
        }),
        @ui_dsl.show(fn() { result_mode.get() == "info" }, fn() {
          @ui_widgets.result_view(
            @ui_widgets.ResultStatus::Info,
            "HMR Patch Applied",
            subtitle="Swapped 2 component boundaries while preserving all Signal state.",
            actions=[
              @ui_widgets.button(
                "Dismiss",
                variant=@ui_widgets.ButtonVariant::Ghost,
                on_click=fn() { result_mode.set("success") },
              ),
            ],
            test_id="result-view-info",
          )
        }),
        @ui_dsl.show(fn() { result_mode.get() == "notfound" }, fn() {
          @ui_widgets.result_view(
            @ui_widgets.ResultStatus::NotFound,
            "404 · Route Not Found",
            subtitle="No Studio showcase matches the requested slug.",
            actions=[
              @ui_widgets.button(
                "Reset View",
                variant=@ui_widgets.ButtonVariant::Primary,
                on_click=fn() { result_mode.set("success") },
              ),
            ],
            test_id="result-view-notfound",
          )
        }),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Loading & State Views API", [
    (
      "progress_bar(value, max?)",
      "(() -> Float, Float)",
      "max=100.0",
      zh_en(
        ctx, "响应式进度条（0..max）", "Reactive progress bar (0..max)",
      ),
    ),
    (
      "spinner(size?, label?)",
      "(SpinnerSize, String?)",
      "Md / None",
      zh_en(
        ctx, "三档尺寸（Sm/Md/Lg）加载指示器", "Loading indicator in Sm / Md / Lg sizes",
      ),
    ),
    (
      "skeleton(width?, height?, radius?)",
      "(Size, Size, Float)",
      "—",
      zh_en(
        ctx, "自定义尺寸与圆角的骨架占位块", "Customizable placeholder block",
      ),
    ),
    (
      "empty_state(title, action_label?, on_action?)",
      "(String, String?, () -> Unit)",
      "—",
      zh_en(
        ctx, "带恢复 CTA 的空状态视图", "Empty placeholder with recovery CTA",
      ),
    ),
    (
      "result_view(status, title, subtitle?, actions?)",
      "(ResultStatus, String, String?, Array[Node])",
      "—",
      zh_en(
        ctx, "完整结果页（Success/Error/Warning/Info/Forbidden/NotFound）",
        "Outcome page for Success/Error/Warning/Info/Forbidden/NotFound",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(
          ctx, "加载与状态页 Loading & States", "Loading & States",
        ),
        subtitle=zh_en(
          ctx, "进度条、加载指示器、骨架屏、空状态与结果页全套状态反馈组件。",
          "ProgressBar, Spinner, Skeleton, EmptyState, and ResultView feedback primitives.",
        ),
        badge="States",
        test_id="page-header-feedback-states",
      ),
      @chrome.demo_grid([progress_demo, skeleton_demo, empty_demo, result_demo]),
      api,
    ],
    test_id="page-feedback-states",
  )

  let toc = [
    ("progress-spinner", zh_en(ctx, "进度与加载", "Progress & Spinner")),
    ("skeleton", zh_en(ctx, "骨架屏 Skeleton", "Skeleton")),
    ("empty-state", zh_en(ctx, "空状态 EmptyState", "EmptyState")),
    ("result-view", zh_en(ctx, "结果页 ResultView", "ResultView")),
    ("api", "API"),
  ]
  (node, toc)
}
