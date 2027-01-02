///|
/// Navigation 1/6: Tabs & SegmentedControl (`tabs`, all 16 Naive UI Tabs demos)
fn page_tabs(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let make_demo_items = fn() -> Array[@ui_widgets.TabItem] {
    [
      @ui_widgets.TabItem::new(id="oasis", label="Oasis", fn() {
        themed_text(
          "Wonderwall — Smooth 120Hz sliding underline & pane transition.",
          size=13.0,
        )
      }),
      @ui_widgets.TabItem::new(id="beatles", label="the Beatles", fn() {
        themed_text(
          "Hey Jude — Zero Gaussian blur focus halo on click.",
          size=13.0,
        )
      }),
      @ui_widgets.TabItem::new(id="jay", label="Jay Chou", fn() {
        themed_text(
          zh_en(
            ctx, "七里香 — 丝滑 120Hz 下划线随动。", "Qilixiang — Silky 120Hz sliding ink bar.",
          ),
          size=13.0,
        )
      }),
    ]
  }
  let t1 = @ui_reactive.use_signal("oasis")
  let t2 = @ui_reactive.use_signal("oasis")
  let t3 = @ui_reactive.use_signal("oasis")
  let t4 = @ui_reactive.use_signal("oasis")
  let t5 = @ui_reactive.use_signal("oasis")
  let t6 = @ui_reactive.use_signal("oasis")
  let t7_sm = @ui_reactive.use_signal("oasis")
  let t7_md = @ui_reactive.use_signal("oasis")
  let t7_lg = @ui_reactive.use_signal("oasis")
  let t8 = @ui_reactive.use_signal("tab-1")
  let dyn_tab_seq : Ref[Int32] = Ref(3)
  let dyn_tabs = @ui_reactive.use_signal(["tab-1", "tab-2", "tab-3"])
  let t9 = @ui_reactive.use_signal("oasis")
  let t10 = @ui_reactive.use_signal("oasis")
  let t11 = @ui_reactive.use_signal("oasis")
  let t12 = @ui_reactive.use_signal("oasis")
  let t13 = @ui_reactive.use_signal("oasis")
  let t14_pos = @ui_reactive.use_signal("top")
  let t14 = @ui_reactive.use_signal("oasis")
  let t15 = @ui_reactive.use_signal("oasis")
  let t16_anim = @ui_reactive.use_signal(true)
  let t16 = @ui_reactive.use_signal("oasis")
  let density = @ui_reactive.use_signal("comfortable")

  // 1. Basic Line
  let c1 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "基础用法 (Line)", "Basic (Line)"),
    description=zh_en(
      ctx, "基础线条标签页，下划线从当前标签平滑滑动至目标标签，点击无模糊光晕。",
      "Basic Line tabs with smooth 120Hz sliding underline and zero blur halo.",
    ),
    code="#|@ui_widgets.tabs(active, items, variant=@ui_widgets.TabsVariant::Line)",
    test_id="demo-tabs-segmented",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.tabs(
          t1,
          make_demo_items(),
          variant=@ui_widgets.TabsVariant::Line,
          test_id="demo-tabs",
        ),
        readout_pill(
          fn() { "Active: \{t1.get()}" },
          test_id="tabs-segmented-readout",
        ),
      ])
    },
  )
  // 2. Segment
  let c2 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "分段样式 (Segment)", "Segment"),
    description=zh_en(
      ctx, "仅对标 Naive UI 的 segment 标签页与紧凑 segmented_control。",
      "Naive UI Segment tabs plus standalone segmented_control.",
    ),
    code="#|@ui_widgets.tabs(active, items, variant=@ui_widgets.TabsVariant::Segment)",
    test_id="demo-segmented-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.tabs(
          t2,
          make_demo_items(),
          variant=@ui_widgets.TabsVariant::Segment,
        ),
        @ui_widgets.segmented_control(
          density,
          [
            ("compact", "Compact"),
            ("comfortable", "Comfortable"),
            ("spacious", "Spacious"),
          ],
          test_id="demo-segmented",
        ),
      ])
    },
  )
  // 3. Card
  let c3 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "卡片样式 (Card)", "Card"),
    description=zh_en(
      ctx, "带边框的经典卡片式标签页。", "Bordered Card-style tabs.",
    ),
    code="#|@ui_widgets.tabs(active, items, variant=@ui_widgets.TabsVariant::Card)",
    test_id="demo-tabs-card",
    fn() {
      @ui_widgets.tabs(
        t3,
        make_demo_items(),
        variant=@ui_widgets.TabsVariant::Card,
      )
    },
  )
  // 4. Bar
  let c4 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "条状样式 (Bar)", "Bar"),
    description=zh_en(
      ctx, "无底部通栏分割线的清爽滑动下划线标签页。", "Clean Bar variant without full-width hairline divider.",
    ),
    code="#|@ui_widgets.tabs(active, items, variant=@ui_widgets.TabsVariant::Bar)",
    test_id="demo-tabs-bar",
    fn() {
      @ui_widgets.tabs(
        t4,
        make_demo_items(),
        variant=@ui_widgets.TabsVariant::Bar,
      )
    },
  )
  // 5. Flex Label (Justify Space-Evenly)
  let c5 = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "标签等分对齐 (Flex Label)", "Flex Label (Space-Evenly)",
    ),
    description=zh_en(
      ctx, "通过 justify_content=SpaceEvenly 均匀撑满整个标签栏。", "Distribute tabs evenly across full width via `justify_content=SpaceEvenly`.",
    ),
    code="#|@ui_widgets.tabs(active, items, justify_content=@ui_protocol.Justify::SpaceEvenly)",
    test_id="demo-tabs-flex",
    fn() {
      @ui_widgets.tabs(
        t5,
        make_demo_items(),
        justify_content=@ui_protocol.Justify::SpaceEvenly,
      )
    },
  )
  // 6. Prefix & Suffix
  let c6 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "前缀与后缀 (Prefix / Suffix)", "Prefix & Suffix"),
    description=zh_en(
      ctx, "在标签栏左右两侧插入自定义操作按钮或徽标。", "Insert custom nodes before and after the tab strip.",
    ),
    code="#|@ui_widgets.tabs(active, items, prefix=..., suffix=...)",
    test_id="demo-tabs-prefix",
    fn() {
      let compact_items : Array[@ui_widgets.TabItem] = [
        @ui_widgets.TabItem::new(id="oasis", label="Oasis", fn() {
          themed_text("Prefix & suffix tab 1.", size=13.0)
        }),
        @ui_widgets.TabItem::new(id="beatles", label="Beatles", fn() {
          themed_text("Prefix & suffix tab 2.", size=13.0)
        }),
        @ui_widgets.TabItem::new(id="jay", label="Jay", fn() {
          themed_text("Prefix & suffix tab 3.", size=13.0)
        }),
      ]
      @ui_widgets.tabs(
        t6,
        compact_items,
        size=@ui_dsl.ControlSize::Small,
        prefix=fn() {
          @ui_widgets.badge("Pre", variant=@ui_widgets.BadgeVariant::Info)
        },
        suffix=fn() {
          @ui_widgets.button(
            "Act",
            size=@ui_dsl.ControlSize::Tiny,
            variant=@ui_widgets.ButtonVariant::Secondary,
          )
        },
      )
    },
  )
  // 7. Size
  let c7 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "尺寸 (Size)", "Size"),
    description=zh_en(
      ctx, "Small / Medium / Large 三档字号与内边距。", "Small, Medium, and Large tab typography and spacing.",
    ),
    code="#|@ui_widgets.tabs(active, items, size=@ui_dsl.ControlSize::Small)",
    test_id="demo-tabs-size",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.tabs(
          t7_sm,
          make_demo_items(),
          size=@ui_dsl.ControlSize::Small,
          show_pane=false,
        ),
        @ui_widgets.tabs(
          t7_md,
          make_demo_items(),
          size=@ui_dsl.ControlSize::Medium,
          show_pane=false,
        ),
        @ui_widgets.tabs(
          t7_lg,
          make_demo_items(),
          size=@ui_dsl.ControlSize::Large,
          show_pane=false,
        ),
      ])
    },
  )
  // 8. Addable & Closable
  let c8 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "动态增减标签 (Addable)", "Addable & Closable"),
    description=zh_en(
      ctx, "卡片模式支持点击 + 新增标签与 × 关闭标签。", "Dynamically add (+) and close (×) card tabs.",
    ),
    code="#|@ui_widgets.tabs(active, items, variant=Card, closable=true, addable=true, on_add=..., on_close=...)",
    test_id="demo-tabs-addable",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        @ui_dsl.for_each(fn() { [dyn_tabs.get().length()] }, key=fn(k) { k }, fn(
          _,
        ) {
          let cur_ids = dyn_tabs.peek()
          let tab_items : Array[@ui_widgets.TabItem] = []
          for id in cur_ids {
            let tid = id
            tab_items.push(
              @ui_widgets.TabItem::new(id=tid, label=tid, fn() {
                themed_text("Panel for \{tid}", size=13.0)
              }),
            )
          }
          @ui_widgets.tabs(
            t8,
            tab_items,
            variant=@ui_widgets.TabsVariant::Card,
            closable=cur_ids.length() > 1,
            addable=true,
            on_add=fn() {
              dyn_tab_seq.val = dyn_tab_seq.val + 1
              let next_id = "tab-\{dyn_tab_seq.val}"
              dyn_tabs.update(fn(arr) {
                let out = arr.copy()
                out.push(next_id)
                out
              })
              t8.set(next_id)
            },
            on_close=fn(cid) {
              let next : Array[String] = []
              for x in dyn_tabs.peek() {
                if x != cid {
                  next.push(x)
                }
              }
              if !next.is_empty() {
                dyn_tabs.set(next)
                if t8.peek() == cid {
                  t8.set(next[0])
                }
              }
            },
          )
        }),
      ])
    },
  )
  // 9. Before Leave Guard
  let c9 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "切换前拦截 (Before Leave)", "Before Leave Guard"),
    description=zh_en(
      ctx, "通过 before_leave 钩子阻止切换到指定标签（此处禁止切至 Jay Chou）。",
      "Intercept tab switches via `before_leave` (blocks switching to Jay Chou).",
    ),
    code="#|@ui_widgets.tabs(active, items, before_leave=fn(next, _prev) { next != \"jay\" })",
    test_id="demo-tabs-before-leave",
    fn() {
      @ui_widgets.tabs(t9, make_demo_items(), before_leave=fn(
        next_id,
        _prev_id,
      ) {
        if next_id == "jay" {
          ctx.message(
            zh_en(
              ctx, "before_leave 拦截了切换到 Jay Chou", "Blocked switch to Jay Chou",
            ),
            variant=@ui_widgets.ToastVariant::Warning,
          )
          false
        } else {
          true
        }
      })
    },
  )
  // 10. No Pane
  let c10 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "无内容区 (No Pane)", "No Pane"),
    description=zh_en(
      ctx, "设置 show_pane=false 仅作为纯头部导航条使用。", "Set `show_pane=false` for header-only tab navigation.",
    ),
    code="#|@ui_widgets.tabs(active, items, show_pane=false)",
    test_id="demo-tabs-no-pane",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        @ui_widgets.tabs(t10, make_demo_items(), show_pane=false),
        readout_pill(fn() { "Header-only selected: \{t10.get()}" }),
      ])
    },
  )
  // 11. Controlled / Programmatic Switch
  let c11 = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "受控切换与手动更新", "Controlled Programmatic Switch",
    ),
    description=zh_en(
      ctx, "外部修改 Signal[String] 时下划线自动平滑滑向新标签。",
      "Updating the active Signal externally slides the underline smoothly.",
    ),
    code="#|active.set(\"jay\")",
    test_id="demo-tabs-controlled",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        @ui_dsl.row(gap=6.0, children=[
          @ui_widgets.button(
            "-> Oasis",
            size=@ui_dsl.ControlSize::Tiny,
            variant=@ui_widgets.ButtonVariant::Secondary,
            on_click=fn() { t11.set("oasis") },
          ),
          @ui_widgets.button(
            "-> Beatles",
            size=@ui_dsl.ControlSize::Tiny,
            variant=@ui_widgets.ButtonVariant::Secondary,
            on_click=fn() { t11.set("beatles") },
          ),
          @ui_widgets.button(
            "-> Jay Chou",
            size=@ui_dsl.ControlSize::Tiny,
            variant=@ui_widgets.ButtonVariant::Secondary,
            on_click=fn() { t11.set("jay") },
          ),
        ]),
        @ui_widgets.tabs(t11, make_demo_items()),
      ])
    },
  )
  // 12. Custom Bar Width
  let c12 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "自定义条宽 (Bar Width)", "Custom Bar Width"),
    description=zh_en(
      ctx, "固定 28px 居中短下划线，随选中标签平滑滑动。", "Fixed 28px centered underline sliding smoothly across tabs.",
    ),
    code="#|@ui_widgets.tabs(active, items, bar_width=28.0)",
    test_id="demo-tabs-bar-width",
    fn() { @ui_widgets.tabs(t12, make_demo_items(), bar_width=28.0) },
  )
  // 13. Trigger (Hover)
  let c13 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "悬浮触发 (Hover Trigger)", "Hover Trigger"),
    description=zh_en(
      ctx, "设置 trigger=TabsTrigger::Hover，鼠标划过即刻切换。", "Switch tabs immediately on mouse hover via `TabsTrigger::Hover`.",
    ),
    code="#|@ui_widgets.tabs(active, items, trigger=@ui_widgets.TabsTrigger::Hover)",
    test_id="demo-tabs-trigger",
    fn() {
      @ui_widgets.tabs(
        t13,
        make_demo_items(),
        trigger=@ui_widgets.TabsTrigger::Hover,
      )
    },
  )
  // 14. Placement (Top / Bottom / Left / Right)
  let c14 = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "标签位置 (Placement)", "Placement (Top / Bottom / Left / Right)",
    ),
    description=zh_en(
      ctx, "支持 Top、Bottom、Left、Right 四方位布局与对应方向滑条。",
      "Supports Top, Bottom, Left, and Right tab bar placements.",
    ),
    code="#|@ui_widgets.tabs(active, items, placement=@ui_widgets.TabsPlacement::Left)",
    test_id="demo-tabs-placement",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.segmented_control(t14_pos, [
          ("top", "Top"),
          ("bottom", "Bottom"),
          ("left", "Left"),
          ("right", "Right"),
        ]),
        @ui_dsl.for_each(fn() { [t14_pos.get()] }, key=fn(p) { p }, fn(p) {
          let pl = match p {
            "bottom" => @ui_widgets.TabsPlacement::Bottom
            "left" => @ui_widgets.TabsPlacement::Left
            "right" => @ui_widgets.TabsPlacement::Right
            _ => @ui_widgets.TabsPlacement::Top
          }
          @ui_widgets.tabs(t14, make_demo_items(), placement=pl)
        }),
      ])
    },
  )
  // 15. Disabled Tab
  let c15 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "禁用标签 (Disabled)", "Disabled Tab"),
    description=zh_en(
      ctx, "通过 disabled_ids 禁用单个或多个标签项（跳过键盘焦点）。",
      "Disable individual tabs via `disabled_ids` (skipped by arrow keys).",
    ),
    code="#|@ui_widgets.tabs(active, items, disabled_ids=[\"beatles\"])",
    test_id="demo-tabs-disabled",
    fn() { @ui_widgets.tabs(t15, make_demo_items(), disabled_ids=["beatles"]) },
  )
  // 16. Animation Toggle
  let c16 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "动效开关 (Animated)", "Animated Toggle"),
    description=zh_en(
      ctx, "可动态对比开启/关闭 120Hz 滑动指示条与面板入场动画。",
      "Compare animated 120Hz sliding ink bar vs instant switching.",
    ),
    code="#|@ui_widgets.tabs(active, items, animated=true)",
    test_id="demo-tabs-animated",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.switch_toggle(
          t16_anim,
          label=zh_en(ctx, "开启动画 (animated)", "Animated"),
        ),
        @ui_dsl.show(
          fn() { t16_anim.get() },
          fallback=fn() {
            @ui_widgets.tabs(t16, make_demo_items(), animated=false)
          },
          fn() { @ui_widgets.tabs(t16, make_demo_items(), animated=true) },
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Tabs & SegmentedControl API", [
    (
      "variant",
      "TabsVariant",
      "Line",
      zh_en(
        ctx, "Line / Bar / Card / Segment 四种样式", "Line, Bar, Card, or Segment variant",
      ),
    ),
    (
      "placement / size",
      "TabsPlacement / ControlSize",
      "Top / Medium",
      zh_en(
        ctx, "四方位布局与三档尺寸", "Top/Bottom/Left/Right placement and control sizes",
      ),
    ),
    (
      "trigger / bar_width / justify_content",
      "Enum / Float? / Justify?",
      "Click / None",
      zh_en(
        ctx, "点击或悬浮触发、自定义条宽与对齐方式", "Click/Hover trigger, fixed bar width, and strip justify",
      ),
    ),
    (
      "before_leave / show_pane / animated",
      "Fn? / Bool / Bool",
      "None / true / true",
      zh_en(
        ctx, "切换前拦截、无内容区与 120Hz 滑动动画开关", "Before-leave guard, pane toggle, and 120Hz animation toggle",
      ),
    ),
    (
      "closable / addable / prefix / suffix",
      "Bool / Fn?",
      "false / None",
      zh_en(
        ctx, "动态增删标签与前后缀插槽", "Addable/closable tabs and prefix/suffix slots",
      ),
    ),
  ])

  let pg_tab_active = @ui_reactive.use_signal("oasis")
  let pg_tab_variant = @ui_reactive.use_signal("line")
  let pg_tab_size = @ui_reactive.use_signal("medium")
  let pg_tab_animated = @ui_reactive.use_signal(true)

  let tabs_playground = @chrome.props_playground(
    ctx,
    title=zh_en(ctx, "交互式属性演练场", "Interactive Props Playground"),
    description=zh_en(
      ctx, "实时切换 Tabs 的 4 种风格（Line / Bar / Card / Segment）、3 档尺寸与 120Hz 面板切换动效。",
      "Live-switch Tabs variant (Line / Bar / Card / Segment), size, and 120Hz pane animation.",
    ),
    test_id="playground-tabs",
    code_fn=fn() {
      let v_expr = match pg_tab_variant.get() {
        "bar" => "@ui_widgets.TabsVariant::Bar"
        "card" => "@ui_widgets.TabsVariant::Card"
        "segment" => "@ui_widgets.TabsVariant::Segment"
        _ => "@ui_widgets.TabsVariant::Line"
      }
      let s_expr = match pg_tab_size.get() {
        "small" => "@ui_dsl.ControlSize::Small"
        "large" => "@ui_dsl.ControlSize::Large"
        _ => "@ui_dsl.ControlSize::Medium"
      }
      "@ui_widgets.tabs(active, items, variant=\{v_expr}, size=\{s_expr}, animated=\{pg_tab_animated.get()})"
    },
    controls=fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.segmented_control(
              pg_tab_variant,
              [
                ("line", "Line"),
                ("bar", "Bar"),
                ("card", "Card"),
                ("segment", "Segment"),
              ],
              test_id="playground-tabs-variant",
            ),
            @ui_widgets.segmented_control(
              pg_tab_size,
              [("small", "Small"), ("medium", "Medium"), ("large", "Large")],
              test_id="playground-tabs-size",
            ),
            @ui_widgets.switch_toggle(
              pg_tab_animated,
              label="animated",
              test_id="playground-tabs-animated",
            ),
          ],
        ),
      ])
    },
    preview=fn() {
      @ui_dsl.for_each(
        fn() {
          [(pg_tab_variant.get(), pg_tab_size.get(), pg_tab_animated.get())]
        },
        key=fn(p) { "\{p.0}-\{p.1}-\{p.2}" },
        width=@ui_protocol.Size::Fill,
        fn(p) {
          let variant = match p.0 {
            "bar" => @ui_widgets.TabsVariant::Bar
            "card" => @ui_widgets.TabsVariant::Card
            "segment" => @ui_widgets.TabsVariant::Segment
            _ => @ui_widgets.TabsVariant::Line
          }
          let size = match p.1 {
            "small" => @ui_dsl.ControlSize::Small
            "large" => @ui_dsl.ControlSize::Large
            _ => @ui_dsl.ControlSize::Medium
          }
          @ui_widgets.tabs(
            pg_tab_active,
            make_demo_items(),
            variant~,
            size~,
            animated=p.2,
            test_id="playground-tabs-live",
          )
        },
      )
    },
  )

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "标签页 Tabs", "Tabs & SegmentedControl"),
        subtitle=zh_en(
          ctx, "完整对标 Naive UI 的 16 组标签页演示：无模糊光晕、真实 120Hz 滑动下划线、四种风格、四方位布局、悬浮触发与切换拦截。",
          "Full 16-demo Naive UI Tabs showcase: clean click focus, true 120Hz sliding underline, 4 variants, 4 placements, hover trigger, and before-leave guards.",
        ),
        badge="Navigation",
        test_id="page-header-tabs",
      ),
      tabs_playground,
      @chrome.demo_grid([
        c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14, c15, c16,
      ]),
      api,
    ],
    test_id="page-tabs",
  )

  let toc = [
    ("variants", zh_en(ctx, "风格与对齐", "Variants & Alignment")),
    (
      "controls",
      zh_en(ctx, "增删、拦截与条宽", "Addable, Guard & Bar Width"),
    ),
    (
      "placement",
      zh_en(ctx, "位置、触发与动效", "Placement, Trigger & Motion"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Navigation 2/6: Breadcrumb (`breadcrumb`, all 4 Naive UI Breadcrumb demos + Router Guards)
fn page_breadcrumb(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let active_crumb = @ui_reactive.use_signal(
    "Beijing Headquarter / Tianjin Branch / Pingshan Account",
  )
  let crumb_items = [
    (
      zh_en(ctx, "北京总行", "Beijing HQ"),
      fn() { active_crumb.set("Beijing HQ") },
    ),
    (
      zh_en(ctx, "天津分行", "Tianjin Branch"),
      fn() { active_crumb.set("Beijing HQ / Tianjin Branch") },
    ),
    (
      zh_en(ctx, "平山道支行", "Pingshan Sub-branch"),
      fn() { active_crumb.set("Beijing HQ / Tianjin Branch / Pingshan") },
    ),
  ]

  // 1. Basic
  let c_basic = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "基础用法", "Basic"),
    description=zh_en(
      ctx, "展示当前页面层级路径，点击祖先节点触发导航。",
      "Displays hierarchical trail with clickable ancestor items.",
    ),
    code="#|@ui_widgets.breadcrumb([(\"北京总行\", ...), (\"天津分行\", ...), (\"平山道支行\", ...)])",
    test_id="demo-breadcrumb-pagination",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.breadcrumb(crumb_items, test_id="demo-breadcrumb"),
        readout_pill(
          fn() { "Location: \{active_crumb.get()}" },
          test_id="breadcrumb-readout",
        ),
      ])
    },
  )

  // 2. Custom Dropdown Menu & Icons
  let dd_branch = [
    @ui_widgets.MenuActionItem::new(
      id="tj",
      label=zh_en(ctx, "天津分行", "Tianjin Branch"),
      fn() { active_crumb.set("Tianjin Branch") },
    ),
    @ui_widgets.MenuActionItem::new(
      id="sh",
      label=zh_en(ctx, "上海分行", "Shanghai Branch"),
      fn() { active_crumb.set("Shanghai Branch") },
    ),
    @ui_widgets.MenuActionItem::new(
      id="sz",
      label=zh_en(ctx, "深圳分行", "Shenzhen Branch"),
      fn() { active_crumb.set("Shenzhen Branch") },
    ),
  ]
  let dd_sub = [
    @ui_widgets.MenuActionItem::new(
      id="ps",
      label=zh_en(ctx, "平山道支行", "Pingshan"),
      fn() { active_crumb.set("Pingshan") },
    ),
    @ui_widgets.MenuActionItem::new(
      id="bh",
      label=zh_en(ctx, "滨海支行", "Binhai"),
      fn() { active_crumb.set("Binhai") },
    ),
  ]
  let c_dropdown = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "下拉菜单与图标", "Dropdown Menu & Icons"),
    description=zh_en(
      ctx, "对标 Naive UI `custom.demo.vue`：每个面包屑节点可配置前置图标与悬浮下拉子菜单。",
      "Naive UI `custom` demo: per-item icons and hover dropdown submenus.",
    ),
    code="#|@ui_widgets.breadcrumb(items, icons=[\"🏦\", \"🏢\", \"📍\"], dropdowns=[[], dd_branch, dd_sub])",
    test_id="demo-breadcrumb-dropdown",
    fn() {
      @ui_widgets.breadcrumb(
        crumb_items,
        icons=["🏦", "🏢", "📍"],
        dropdowns=[[], dd_branch, dd_sub],
        test_id="demo-breadcrumb-dd",
      )
    },
  )

  // 3. Global Custom Separator
  let c_sep = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "自定义全局分隔符", "Custom Separator"),
    description=zh_en(
      ctx, "通过 separator 设置全局分隔符（如 `>` 或 `→`）。", "Customize the separator globally via `separator`.",
    ),
    code="#|@ui_widgets.breadcrumb(items, separator=\">\")",
    test_id="demo-breadcrumb-sep",
    fn() {
      @ui_dsl.column(gap=8.0, children=[
        @ui_widgets.breadcrumb(
          crumb_items,
          separator=">",
          test_id="demo-breadcrumb-chevron",
        ),
        @ui_widgets.breadcrumb(crumb_items, separator="→"),
      ])
    },
  )

  // 4. Per-Item Custom Separator
  let c_per_item = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "自定义每项分隔符", "Custom Per-Item Separator"),
    description=zh_en(
      ctx, "对标 Naive UI `separator-per-item`：使用 item_separators 为每一级指定不同分隔符。",
      "Naive UI `separator-per-item` demo: specify distinct separators per breadcrumb level.",
    ),
    code="#|@ui_widgets.breadcrumb(items, item_separators=[\">\", \"~\"])",
    test_id="demo-breadcrumb-per-item",
    fn() {
      @ui_widgets.breadcrumb(
        crumb_items,
        item_separators=[">", "~"],
        test_id="demo-breadcrumb-per-item-bar",
      )
    },
  )

  // Router Navigation Guards Sandbox
  let guard_router : @ui_router.Router[String] = @ui_router.Router::new(
    "/home",
    store_key="studio_nav_guards_demo",
  )
  let guard_bar = @ui_widgets.LoadingBarController::new()
  let guard_auth = @ui_reactive.use_signal(false)
  let guard_dirty = @ui_reactive.use_signal(false)
  let trace_seq : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1)
  let guard_traces : @ui_reactive.Signal[Array[(Int32, String)]] = @ui_reactive.use_signal([
      (0, "Ready at /home · Toggle Auth or Dirty, then click a route below."),
    ],
  )
  let push_trace = fn(msg : String) -> Unit {
    let id = trace_seq.peek()
    trace_seq.set(id + 1)
    guard_traces.update(fn(arr) {
      let out : Array[(Int32, String)] = [(id, msg)]
      let limit = if arr.length() > 6 { 6 } else { arr.length() }
      for i in 0..<limit {
        out.push(arr[i])
      }
      out
    })
  }
  guard_router.before_leave(fn(from, to) {
    if guard_dirty.peek() {
      push_trace("1. before_leave(\{from} -> \{to}) => BLOCKED (dirty)")
      false
    } else {
      push_trace("1. before_leave(\{from} -> \{to}) => Allow")
      true
    }
  })
  let unsub_before = guard_router.on_before_each(fn(from, to) {
    guard_bar.start()
    push_trace("2. on_before_each(\{from} -> \{to}) => loading_bar.start()")
    @ui_router.GuardDecision::Allow
  })
  let unsub_enter = guard_router.before_enter(fn(to) { to == "/admin" }, fn(
    from,
    to,
  ) {
    if guard_auth.peek() {
      push_trace("3. before_enter(\{from} -> \{to}) => Auth OK")
      @ui_router.GuardDecision::Allow
    } else {
      push_trace("3. before_enter(\{from} -> \{to}) => Redirect(/login)")
      @ui_router.GuardDecision::Redirect("/login")
    }
  })
  let unsub_resolve = guard_router.before_resolve(fn(from, to) {
    push_trace("4. before_resolve(\{from} -> \{to}) => Allow")
    @ui_router.GuardDecision::Allow
  })
  let unsub_after = guard_router.on_after_each(fn(from, to) {
    guard_bar.finish()
    push_trace("5. after_each(\{from} -> \{to}) => loading_bar.finish()")
  })
  let unsub_error = guard_router.on_error(fn(from, to, reason) {
    guard_bar.error()
    push_trace("x. on_error(\{from} -> \{to}): \{reason}")
  })
  @ui_reactive.on_cleanup(fn() {
    unsub_before()
    unsub_enter()
    unsub_resolve()
    unsub_after()
    unsub_error()
  })
  let guards_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "路由守卫与加载条联动 Navigation Guards", "Router Navigation Guards + LoadingBar",
    ),
    description=zh_en(
      ctx, "独立沙箱演示 before_leave / before_each / before_enter / after_each 与 LoadingBar 联动。",
      "Self-contained router guard lifecycle sandbox wired to LoadingBar.",
    ),
    code="#|router.before_leave(...); router.before_enter(...)",
    test_id="demo-router-guards",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(gap=14.0, flex_wrap=@ui_protocol.FlexWrap::Wrap, children=[
          @ui_widgets.switch_toggle(
            guard_auth,
            label=zh_en(ctx, "已登录 Auth", "Authenticated"),
            test_id="guard-auth-toggle",
          ),
          @ui_widgets.switch_toggle(
            guard_dirty,
            label=zh_en(ctx, "表单未保存 Dirty", "Unsaved Dirty"),
            test_id="guard-dirty-toggle",
          ),
        ]),
        @ui_dsl.row(gap=8.0, flex_wrap=@ui_protocol.FlexWrap::Wrap, children=[
          @ui_widgets.button(
            "/home",
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="guard-nav-home-btn",
            on_click=fn() { let _ = guard_router.push("/home") },
          ),
          @ui_widgets.button(
            "/dashboard",
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="guard-nav-dashboard-btn",
            on_click=fn() { let _ = guard_router.push("/dashboard") },
          ),
          @ui_widgets.button(
            "/admin",
            variant=@ui_widgets.ButtonVariant::Primary,
            test_id="guard-nav-admin-btn",
            on_click=fn() { let _ = guard_router.push("/admin") },
          ),
          @ui_widgets.button(
            "Back",
            variant=@ui_widgets.ButtonVariant::Ghost,
            test_id="guard-nav-back-btn",
            on_click=fn() { let _ = guard_router.back() },
          ),
        ]),
        @ui_widgets.loading_bar_container(
          guard_bar,
          height=3.0,
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad(12.0),
            @ui_dsl.gap(6.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          ]),
          test_id="guard-sandbox-panel",
          [
            themed_text_dyn(
              fn() { "Active Route: \{guard_router.current()}" },
              size=13.5,
              weight=@ui_protocol.FontWeight::SemiBold,
              accent=true,
              test_id="guard-current-route-readout",
            ),
            @ui_dsl.for_each(
              fn() { guard_traces.get() },
              key=fn(e) { e.0 },
              fn(e) { themed_text("• \{e.1}", size=12.0) },
              gap=2.0,
            ),
          ],
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Breadcrumb API", [
    (
      "items",
      "Array[(String, () -> Unit)]",
      "-",
      zh_en(
        ctx, "面包屑节点文案与点击回调", "Breadcrumb labels and click handlers",
      ),
    ),
    (
      "separator / item_separators",
      "String / Array[String]",
      "\"/\" / []",
      zh_en(
        ctx, "全局分隔符与逐项自定义分隔符", "Global separator and per-item separator overrides",
      ),
    ),
    (
      "render_separator",
      "(Int32) -> Node?",
      "None",
      zh_en(
        ctx, "自定义分隔符节点渲染闭包", "Custom separator node builder",
      ),
    ),
    (
      "icons / dropdowns",
      "Array[String] / Array[Array[MenuActionItem]]",
      "[]",
      zh_en(
        ctx, "前置图标与悬浮下拉菜单", "Leading icons and hover dropdown menus",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "面包屑 Breadcrumb", "Breadcrumb"),
        subtitle=zh_en(
          ctx, "完整对标 Naive UI 的面包屑组件：基础路径、下拉菜单、自定义全局分隔符与自定义每项分隔符。",
          "Full Naive UI Breadcrumb showcase: basic trail, dropdown menus, global separator, and per-item separators.",
        ),
        badge="Navigation",
        test_id="page-header-breadcrumb",
      ),
      @chrome.demo_grid([c_basic, c_dropdown, c_sep, c_per_item]),
      @chrome.demo_grid([guards_demo], single_col=true),
      api,
    ],
    test_id="page-breadcrumb",
  )

  let toc = [
    ("basic", zh_en(ctx, "基础与下拉菜单", "Basic & Dropdown")),
    ("separator", zh_en(ctx, "自定义分隔符", "Custom Separators")),
    ("guards", zh_en(ctx, "路由守卫", "Router Guards")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Navigation 3/6: Pagination (`pagination`, all 12 Naive UI Pagination demos)
fn page_pagination(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let p1 = @ui_reactive.use_signal(2)
  let p2 = @ui_reactive.use_signal(2)
  let p3 = @ui_reactive.use_signal(5)
  let p4 = @ui_reactive.use_signal(2)
  let p5_s = @ui_reactive.use_signal(2)
  let p5_m = @ui_reactive.use_signal(2)
  let p5_l = @ui_reactive.use_signal(2)
  let p6 = @ui_reactive.use_signal(1)
  let p6_sz = @ui_reactive.use_signal(20)
  let p7 = @ui_reactive.use_signal(2)
  let p8 = @ui_reactive.use_signal(1)
  let p8_sz = @ui_reactive.use_signal(10)
  let p9 = @ui_reactive.use_signal(2)
  let p10 = @ui_reactive.use_signal(2)
  let p11 = @ui_reactive.use_signal(1)
  let p11_sz = @ui_reactive.use_signal(15)
  let p12 = @ui_reactive.use_signal(2)
  let p12_sz = @ui_reactive.use_signal(10)

  let d1 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "基础用法", "Basic"),
    description=zh_en(
      ctx, "标准 Naive UI 风格分页器与省略号快进。", "Standard Naive UI pagination with fast-jump ellipsis.",
    ),
    code="#|@ui_widgets.pagination(page, 100)",
    test_id="demo-pagination-card",
    fn() { @ui_widgets.pagination(p1, 100, test_id="demo-pagination") },
  )
  let d2 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "简单分页 (Simple)", "Simple"),
    description=zh_en(
      ctx, "简洁输入框分页模式，回车快速跳转。", "Compact simple mode with inline editable page input.",
    ),
    code="#|@ui_widgets.pagination(page, 100, simple=true)",
    test_id="demo-pagination-simple",
    fn() { @ui_widgets.pagination(p2, 100, simple=true) },
  )
  let d3 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "页码槽位数量 (Page Slot)", "Page Slot"),
    description=zh_en(
      ctx, "通过 page_slot 控制同时展示的页码按钮数量（7 / 9）。",
      "Control visible numbered slot count via `page_slot`.",
    ),
    code="#|@ui_widgets.pagination(page, 100, page_slot=7)",
    test_id="demo-pagination-slot",
    fn() {
      @ui_dsl.column(gap=8.0, children=[
        @ui_widgets.pagination(p3, 100, page_slot=7),
        @ui_widgets.pagination(p3, 100, page_slot=9),
      ])
    },
  )
  let d4 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "快速跳跃 (Quick Jumper)", "Quick Jumper"),
    description=zh_en(
      ctx, "启用 show_quick_jumper 输入页码回车直达。", "Enable Go-to quick jumper input.",
    ),
    code="#|@ui_widgets.pagination(page, 100, show_quick_jumper=true)",
    test_id="demo-pagination-jumper",
    fn() { @ui_widgets.pagination(p4, 100, show_quick_jumper=true) },
  )
  let d5 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "尺寸 (Size)", "Size"),
    description=zh_en(
      ctx, "Small (24px) / Medium (28px) / Large (34px) 三档尺寸。", "Small, Medium, and Large pagination sizes.",
    ),
    code="#|@ui_widgets.pagination(page, 20, size=@ui_dsl.ControlSize::Small)",
    test_id="demo-pagination-size",
    fn() {
      @ui_dsl.column(gap=10.0, children=[
        @ui_widgets.pagination(p5_s, 20, size=@ui_dsl.ControlSize::Small),
        @ui_widgets.pagination(p5_m, 20, size=@ui_dsl.ControlSize::Medium),
        @ui_widgets.pagination(p5_l, 20, size=@ui_dsl.ControlSize::Large),
      ])
    },
  )
  let d6 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "每页条数选择器 (Size Picker)", "Size Picker"),
    description=zh_en(
      ctx, "搭配 show_size_picker 与 page_sizes 动态切换每页展示数量。",
      "Interactive page size selector dropdown.",
    ),
    code="#|@ui_widgets.pagination(page, 100, page_size=ps, page_sizes=[10, 20, 30, 40])",
    test_id="demo-pagination-size-picker",
    fn() {
      @ui_widgets.pagination(p6, 100, page_size=p6_sz, page_sizes=[
        10, 20, 30, 40,
      ])
    },
  )
  let d7 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "禁用 (Disabled)", "Disabled"),
    description=zh_en(
      ctx, "禁用全部页码按钮、选择框与快速跳转。", "Disable all pagination controls.",
    ),
    code="#|@ui_widgets.pagination(page, 100, show_size_picker=true, show_quick_jumper=true, disabled=true)",
    test_id="demo-pagination-disabled",
    fn() {
      @ui_widgets.pagination(
        p7,
        100,
        show_size_picker=true,
        show_quick_jumper=true,
        disabled=true,
      )
    },
  )
  let d8 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "数据总条数 (Item Count)", "Item Count"),
    description=zh_en(
      ctx, "传入 item_count=101 与 page_sizes，切换每页条数时自动重算总页数。",
      "Recomputes total pages automatically from `item_count` and `page_size`.",
    ),
    code="#|@ui_widgets.pagination(page, 1, item_count=101, page_size=ps, page_sizes=[10, 20, 30])",
    test_id="demo-pagination-item-count",
    fn() {
      @ui_widgets.pagination(p8, 1, item_count=101, page_size=p8_sz, page_sizes=[
        10, 20, 30,
      ])
    },
  )
  let d9 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "自定义上/下一页", "Custom Prev & Next"),
    description=zh_en(
      ctx, "通过 prev_node 与 next_node 定制翻页按钮文案或图标。",
      "Replace Prev/Next arrows via `prev_node` and `next_node`.",
    ),
    code="#|@ui_widgets.pagination(page, 10, prev_node=fn() { ... }, next_node=fn() { ... })",
    test_id="demo-pagination-prev",
    fn() {
      @ui_widgets.pagination(
        p9,
        10,
        prev_node=fn() {
          themed_text(zh_en(ctx, "上一页", "Prev"), size=12.5)
        },
        next_node=fn() {
          themed_text(zh_en(ctx, "下一页", "Next"), size=12.5)
        },
      )
    },
  )
  let d10 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "前缀与后缀插槽", "Prefix & Suffix"),
    description=zh_en(
      ctx, "使用 prefix 与 suffix 在分页两端渲染汇总统计信息。",
      "Render total count and page metadata via `prefix` and `suffix` slots.",
    ),
    code="#|@ui_widgets.pagination(page, 10, item_count=233, prefix=..., suffix=...)",
    test_id="demo-pagination-prefix",
    fn() {
      @ui_widgets.pagination(
        p10,
        10,
        item_count=233,
        prefix=fn(_p, _ps, ic, _pc) {
          themed_text(
            zh_en(ctx, "共 \{ic} 条", "Total \{ic} items"),
            size=12.5,
            muted=true,
          )
        },
        suffix=fn(_p, _ps, _ic, pc) {
          themed_text(
            zh_en(ctx, "共 \{pc} 页", "\{pc} pages"),
            size=12.5,
            muted=true,
          )
        },
      )
    },
  )
  let d11 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "自定义每页条数选项", "Custom Page Size Options"),
    description=zh_en(
      ctx, "自定义非常规每页条数梯度（15 / 30 / 60 / 120）。", "Custom page size options (15 / 30 / 60 / 120).",
    ),
    code="#|@ui_widgets.pagination(page, 1, item_count=360, page_size=ps, page_sizes=[15, 30, 60, 120])",
    test_id="demo-pagination-ps-opts",
    fn() {
      @ui_widgets.pagination(p11, 1, item_count=360, page_size=p11_sz, page_sizes=[
        15, 30, 60, 120,
      ])
    },
  )
  let d12 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "自定义展示顺序 (Display Order)", "Display Order"),
    description=zh_en(
      ctx, "通过 display_order 自由重排 QuickJumper / Pages / SizePicker 的展示顺序。",
      "Reorder sections via `display_order=[QuickJumper, Pages, SizePicker]`.",
    ),
    code="#|@ui_widgets.pagination(page, 50, show_quick_jumper=true, show_size_picker=true, display_order=[QuickJumper, Pages, SizePicker])",
    test_id="demo-pagination-order",
    fn() {
      @ui_widgets.pagination(
        p12,
        50,
        page_size=p12_sz,
        show_size_picker=true,
        show_quick_jumper=true,
        display_order=[
          @ui_widgets.PaginationSection::QuickJumper,
          @ui_widgets.PaginationSection::Pages,
          @ui_widgets.PaginationSection::SizePicker,
        ],
      )
    },
  )

  let api = @chrome.api_table(ctx, title="Pagination API", [
    (
      "page / total_pages / item_count",
      "Signal[Int32] / Int32 / Int32?",
      "-",
      zh_en(
        ctx, "受控当前页、总页数与总条数", "Controlled page, total pages, and total item count",
      ),
    ),
    (
      "size / simple / disabled / page_slot",
      "Enum / Bool / Int32",
      "Medium / false / false / 9",
      zh_en(
        ctx, "尺寸、简单分页、禁用与页码槽位数", "Size, simple mode, disabled, and visible slot count",
      ),
    ),
    (
      "show_size_picker / page_size / page_sizes",
      "Bool / Signal / Array",
      "false / 10",
      zh_en(
        ctx, "每页条数选择器与梯度选项", "Page size dropdown and options",
      ),
    ),
    (
      "show_quick_jumper / display_order",
      "Bool / Array[PaginationSection]",
      "false",
      zh_en(
        ctx, "快速跳转输入框与区块展示顺序", "Quick jumper and section ordering",
      ),
    ),
    (
      "prefix / suffix / prev_node / next_node",
      "Fn?",
      "None",
      zh_en(
        ctx, "前后缀与翻页按钮自定义插槽", "Custom prefix, suffix, prev, and next renderers",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "分页 Pagination", "Pagination"),
        subtitle=zh_en(
          ctx, "独立分页组件页面，严格对标 Naive UI 的样式与全部 12 组演示：基础、简单分页、页码槽位、快速跳跃、尺寸、每页条数、总条数、自定义翻页与展示顺序。",
          "Dedicated Pagination showcase strictly matching Naive UI's style and all 12 demos.",
        ),
        badge="Navigation",
        test_id="page-header-pagination",
      ),
      @chrome.demo_grid(
        [d1, d2, d3, d4, d5, d6, d7, d8, d9, d10, d11, d12],
        single_col=true,
      ),
      api,
    ],
    test_id="page-pagination",
  )

  let toc = [
    ("basic", zh_en(ctx, "基础与简单分页", "Basic & Simple")),
    (
      "controls",
      zh_en(ctx, "跳转、尺寸与条数", "Jumper, Size & Picker"),
    ),
    ("slots", zh_en(ctx, "插槽与展示顺序", "Slots & Display Order")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Navigation 3/5: Steps (`steps`)
fn page_steps(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let wizard_step : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1)
  let vertical_step : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(2)

  let steps_code =
    #|let cur_step = @ui_reactive.use_signal(1)
    #|@ui_widgets.steps(
    #|  cur_step,
    #|  [
    #|    @ui_widgets.StepItem::new(title="Configure", description="Theme & targets"),
    #|    @ui_widgets.StepItem::new(title="Build", description="Compile packages"),
    #|    @ui_widgets.StepItem::new(title="Verify", description="Headless audit"),
    #|    @ui_widgets.StepItem::new(title="Release", description="Static Native AOT"),
    #|  ],
    #|  on_step_click=fn(idx) { cur_step.set(idx) },
    #|)

  let vertical_code =
    #|@ui_widgets.steps(
    #|  step_sig,
    #|  [
    #|    @ui_widgets.StepItem::new(title="Schema Freeze", status=@ui_widgets.StepStatus::Done),
    #|    @ui_widgets.StepItem::new(title="GPU Shader Check", status=@ui_widgets.StepStatus::Error),
    #|    @ui_widgets.StepItem::new(title="Final Packaging", status=@ui_widgets.StepStatus::Pending),
    #|  ],
    #|  vertical=true,
    #|)

  let step_titles = [
    "Configure workspace targets & theme tokens", "Compile pure MoonBit packages across native + js",
    "Verify layout geometry & snapshots in HeadlessApp", "Link pure Native AOT release binary with zero bloat",
  ]

  let horizontal_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "水平四步向导 Horizontal 4-Step Wizard", "Interactive 4-Step Wizard",
    ),
    description=zh_en(
      ctx, "支持直接点击步骤节点或使用上一步 / 下一步按钮流转进度。",
      "Interactive 4-step workflow supporting Prev/Next buttons and direct step clicking.",
    ),
    code=steps_code,
    test_id="demo-steps",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        @ui_widgets.steps(
          wizard_step,
          [
            @ui_widgets.StepItem::new(
              title="Configure",
              description="Theme & targets",
            ),
            @ui_widgets.StepItem::new(
              title="Build",
              description="Compile packages",
            ),
            @ui_widgets.StepItem::new(
              title="Verify",
              description="Headless audit",
            ),
            @ui_widgets.StepItem::new(
              title="Release",
              description="Static Native AOT",
            ),
          ],
          on_step_click=fn(idx) { wizard_step.set(idx) },
          test_id="demo-steps-widget",
        ),
        readout_pill(
          fn() {
            let idx = wizard_step.get()
            let safe = if idx < 0 {
              0
            } else if idx >= step_titles.length() {
              step_titles.length() - 1
            } else {
              idx
            }
            "Step \{safe + 1}/4: \{step_titles[safe]}"
          },
          test_id="steps-readout",
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Previous",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="steps-prev-btn",
              on_click=fn() {
                wizard_step.update(fn(s) { if s > 0 { s - 1 } else { 0 } })
              },
            ),
            @ui_widgets.button(
              "Next Step",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="steps-next-btn",
              on_click=fn() {
                wizard_step.update(fn(s) { if s < 3 { s + 1 } else { 3 } })
              },
            ),
            @ui_widgets.button(
              "Reset",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="steps-reset-btn",
              on_click=fn() { wizard_step.set(0) },
            ),
          ],
        ),
      ])
    },
  )

  let vertical_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "垂直步骤条与异常状态 Vertical & Error Status", "Vertical Steps & Explicit Statuses",
    ),
    description=zh_en(
      ctx, "开启 `vertical=true` 并在 `StepItem` 上显式覆盖 `StepStatus::Done / Error / Active / Pending`。",
      "Vertical orientation with explicit per-step `StepStatus` overrides including `Error`.",
    ),
    code=vertical_code,
    test_id="demo-steps-vertical",
    fn() {
      @ui_widgets.steps(
        vertical_step,
        [
          @ui_widgets.StepItem::new(
            title="Protocol Binary Freeze",
            description="Single-source opcodes verified",
            status=@ui_widgets.StepStatus::Done,
          ),
          @ui_widgets.StepItem::new(
            title="Visual Diff Gate",
            description="Layout audit caught 1 clipped label — fixed",
            status=@ui_widgets.StepStatus::Error,
          ),
          @ui_widgets.StepItem::new(
            title="Release Static Link",
            description="Linking Native AOT executable",
            status=@ui_widgets.StepStatus::Active,
          ),
          @ui_widgets.StepItem::new(
            title="Publish Artifacts",
            description="Waiting for static link completion",
            status=@ui_widgets.StepStatus::Pending,
          ),
        ],
        vertical=true,
        on_step_click=fn(idx) { vertical_step.set(idx) },
        test_id="demo-steps-vertical-widget",
      )
    },
  )

  let api = @chrome.api_table(ctx, title="Steps API", [
    (
      "steps(current, items, vertical?, on_step_click?)",
      "(Signal[Int32], Array[StepItem], Bool, (Int32) -> Unit)",
      "vertical=false",
      zh_en(
        ctx, "水平或垂直流程步骤条，支持点击回调", "Horizontal or vertical multi-step indicator with click handler",
      ),
    ),
    (
      "StepItem::new(title~, description?, status?)",
      "(String, String, StepStatus?)",
      "None",
      zh_en(
        ctx, "声明步骤标题、描述及可选状态覆盖", "Declares a step's title, subtitle, and optional status override",
      ),
    ),
    (
      "StepStatus",
      "Pending | Active | Done | Error",
      "—",
      zh_en(
        ctx, "步骤语义状态枚举", "Explicit semantic state enum for individual steps",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "步骤条 Steps", "Steps"),
        subtitle=zh_en(
          ctx, "引导用户按顺序完成多阶段任务或展示流水线当前进度，支持水平、垂直与显式错误状态。",
          "Guides users through multi-stage workflows in horizontal or vertical layouts with explicit status overrides.",
        ),
        badge="Navigation",
        test_id="page-header-steps",
      ),
      @chrome.demo_grid([horizontal_demo, vertical_demo], single_col=true),
      api,
    ],
    test_id="page-steps",
  )

  let toc = [
    (
      "horizontal-wizard",
      zh_en(ctx, "水平四步向导", "Horizontal 4-Step Wizard"),
    ),
    (
      "vertical-steps",
      zh_en(ctx, "垂直步骤条与异常状态", "Vertical Steps"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Navigation 4/5: Desktop App Shell (`app-shell`)
fn page_app_shell(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let active_menu = @ui_reactive.use_signal("")
  let active_nav = @ui_reactive.use_signal("ws-explorer")
  let sidebar_collapsed = @ui_reactive.use_signal(false)
  let split_ratio : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(0.56)
  let last_event = @ui_reactive.use_signal(
    "Ready · Try the menubar, sidebar collapse, and split pane controls",
  )

  let shell_code =
    #|let nav = @ui_reactive.use_signal("ws-explorer")
    #|let collapsed = @ui_reactive.use_signal(false)
    #|let ratio = @ui_reactive.use_signal((0.56 : Float))
    #|@ui_dsl.column(height=@ui_protocol.Size::Px(420.0), children=[
    #|  @ui_widgets.menubar([...]),
    #|  @ui_widgets.toolbar(left=[...], right=[@ui_widgets.kbd(["Ctrl", "S"])]),
    #|  @ui_dsl.row(flex_grow=1.0, children=[
    #|    @ui_widgets.sidebar(nav, [...], collapsed~),
    #|    @ui_widgets.split_pane(ratio, fn() { ... }, fn() { ... }),
    #|  ]),
    #|  @ui_widgets.status_bar(left=[...], right=[...]),
    #|])

  let shell_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "桌面工作区壳层 Desktop Workspace Shell", "Interactive Desktop App Shell",
    ),
    description=zh_en(
      ctx, "完整组合 `menubar`、`toolbar`、可折叠 `sidebar`、可调比例 `split_pane` 与底部 `status_bar`。",
      "Full desktop skeleton composing menubar, toolbar, collapsible sidebar, split_pane, and status_bar.",
    ),
    code=shell_code,
    test_id="demo-app-shell",
    fn() {
      let menus = [
        @ui_widgets.MenubarMenu::new(id="file", label="File", [
          @ui_widgets.MenuActionItem::new(
            id="new-file",
            label="New Module",
            shortcut="Ctrl+N",
            fn() {
              active_menu.set("")
              last_event.set("Menubar: File -> New Module")
            },
          ),
          @ui_widgets.MenuActionItem::new(
            id="save-file",
            label="Save All",
            shortcut="Ctrl+S",
            fn() {
              active_menu.set("")
              last_event.set("Menubar: File -> Save All")
            },
          ),
        ]),
        @ui_widgets.MenubarMenu::new(id="view", label="View", [
          @ui_widgets.MenuActionItem::new(
            id="toggle-side",
            label="Toggle Sidebar",
            shortcut="Ctrl+B",
            fn() {
              active_menu.set("")
              sidebar_collapsed.update(fn(c) { !c })
              last_event.set("Menubar: View -> Toggle Sidebar")
            },
          ),
          @ui_widgets.MenuActionItem::new(
            id="reset-split",
            label="Reset Split Ratio",
            fn() {
              active_menu.set("")
              split_ratio.set(0.56)
              last_event.set("Menubar: View -> Reset Split Ratio (56%)")
            },
          ),
        ]),
      ]

      let sidebar_items = [
        @ui_widgets.SidebarItem::new(
          id="ws-explorer",
          label="Explorer",
          icon="F",
          section="WORKSPACE",
        ),
        @ui_widgets.SidebarItem::new(
          id="ws-search",
          label="Search",
          icon="?",
          section="WORKSPACE",
        ),
        @ui_widgets.SidebarItem::new(
          id="ws-git",
          label="Source",
          icon="G",
          badge="3",
          section="TOOLS",
        ),
        @ui_widgets.SidebarItem::new(
          id="ws-debug",
          label="Inspector",
          icon="D",
          section="TOOLS",
        ),
      ]

      let workspace_frame = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(410.0),
          @ui_dsl.clip_overflow(),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
          @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border) }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id="app-shell-frame",
        children=[
          @ui_widgets.menubar(menus, active_menu~, test_id="shell-demo-menubar"),
          @ui_widgets.toolbar(
            left=[
              @ui_widgets.button(
                "Toggle",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="shell-toggle-sidebar-btn",
                on_click=fn() {
                  sidebar_collapsed.update(fn(c) { !c })
                  last_event.set("Toolbar: Toggled sidebar collapse")
                },
              ),
              @ui_widgets.button(
                "Build",
                variant=@ui_widgets.ButtonVariant::Primary,
                test_id="shell-run-btn",
                on_click=fn() {
                  last_event.set("Toolbar: Triggered moon check --target all")
                  ctx.notify(
                    "Workspace build triggered",
                    variant=@ui_widgets.ToastVariant::Info,
                  )
                },
              ),
            ],
            center=[
              themed_text_dyn(
                fn() { "Active: \{active_nav.get()}" },
                size=12.5,
                weight=@ui_protocol.FontWeight::SemiBold,
              ),
            ],
            right=[@ui_widgets.kbd(["Ctrl", "B"])],
            test_id="shell-demo-toolbar",
          ),
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.h_fill(),
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.shrinkable(),
              @ui_dsl.clip_overflow(),
            ]),
            children=[
              @ui_widgets.sidebar(
                active_nav,
                sidebar_items,
                collapsed=sidebar_collapsed,
                width=148.0,
                collapsed_width=48.0,
                on_select=fn(id) {
                  last_event.set("Sidebar: Switched view to \{id}")
                },
                test_id="shell-demo-sidebar",
              ),
              @ui_widgets.split_pane(
                split_ratio,
                fn() {
                  @ui_dsl.column(
                    style=@ui_dsl.Style::of([
                      @ui_dsl.w_fill(),
                      @ui_dsl.h_fill(),
                      @ui_dsl.shrinkable(),
                      @ui_dsl.clip_overflow(),
                      @ui_dsl.pad(12.0),
                      @ui_dsl.gap(10.0),
                      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
                    ]),
                    children=[
                      themed_text(
                        "Primary Editor Pane",
                        size=13.5,
                        weight=@ui_protocol.FontWeight::SemiBold,
                      ),
                      themed_text_dyn(
                        fn() {
                          let pct = (split_ratio.get() * (100.0 : Float)).to_int()
                          "Split: \{pct}% / \{100 - pct}% · Adjust via divider or buttons:"
                        },
                        size=12.0,
                        muted=true,
                        test_id="shell-split-readout",
                      ),
                      @ui_dsl.row(
                        width=@ui_protocol.Size::Fill,
                        gap=6.0,
                        cross_gap=6.0,
                        flex_wrap=@ui_protocol.FlexWrap::Wrap,
                        children=[
                          @ui_widgets.button(
                            "-10%",
                            variant=@ui_widgets.ButtonVariant::Secondary,
                            test_id="shell-split-dec-btn",
                            on_click=fn() {
                              split_ratio.update(fn(r) {
                                let next = r - (0.1 : Float)
                                if next < (0.25 : Float) {
                                  (0.25 : Float)
                                } else {
                                  next
                                }
                              })
                            },
                          ),
                          @ui_widgets.button(
                            "+10%",
                            variant=@ui_widgets.ButtonVariant::Secondary,
                            test_id="shell-split-inc-btn",
                            on_click=fn() {
                              split_ratio.update(fn(r) {
                                let next = r + (0.1 : Float)
                                if next > (0.75 : Float) {
                                  (0.75 : Float)
                                } else {
                                  next
                                }
                              })
                            },
                          ),
                        ],
                      ),
                    ],
                  )
                },
                fn() {
                  @ui_dsl.column(
                    style=@ui_dsl.Style::of([
                      @ui_dsl.w_fill(),
                      @ui_dsl.h_fill(),
                      @ui_dsl.shrinkable(),
                      @ui_dsl.clip_overflow(),
                      @ui_dsl.pad(12.0),
                      @ui_dsl.gap(8.0),
                      @ui_dsl.bg_dyn(fn() {
                        @ui_dsl.use_theme().bg_surface_secondary
                      }),
                    ]),
                    children=[
                      themed_text(
                        "Inspector Pane",
                        size=13.5,
                        weight=@ui_protocol.FontWeight::SemiBold,
                      ),
                      themed_text_dyn(
                        fn() { last_event.get() },
                        size=12.0,
                        accent=true,
                        test_id="shell-event-readout",
                      ),
                    ],
                  )
                },
                min_ratio=0.25,
                max_ratio=0.75,
                test_id="shell-demo-split",
              ),
            ],
          ),
          @ui_widgets.status_bar(
            left=[
              @ui_widgets.StatusBarItem::new(
                id="sb-branch",
                text="main",
                accent=true,
                on_click=fn() {
                  last_event.set("StatusBar: Checked git branch main")
                },
              ),
              @ui_widgets.StatusBarItem::new(id="sb-target", text="Native AOT"),
            ],
            right=[
              @ui_widgets.StatusBarItem::new(id="sb-utf8", text="UTF-8"),
              @ui_widgets.StatusBarItem::new(id="sb-hz", text="120Hz"),
            ],
            test_id="shell-demo-statusbar",
          ),
        ],
      )

      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        workspace_frame,
        readout_pill(
          fn() {
            let pct = (split_ratio.get() * (100.0 : Float)).to_int()
            let side_state = if sidebar_collapsed.get() {
              "Collapsed"
            } else {
              "Expanded"
            }
            "Sidebar: \{side_state} · View: \{active_nav.get()} · Split: \{pct}% · \{last_event.get()}"
          },
          test_id="shell-summary-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Desktop App Shell API", [
    (
      "menubar(menus, active_menu?)",
      "(Array[MenubarMenu], Signal[String])",
      "—",
      zh_en(
        ctx, "桌面顶部下拉菜单栏", "Top-level desktop application menu bar",
      ),
    ),
    (
      "toolbar(left?, center?, right?)",
      "Array[@ui_dsl.Node]",
      "[]",
      zh_en(
        ctx, "三段式对齐工具栏容器", "Three-slot aligned action toolbar",
      ),
    ),
    (
      "sidebar(active, items, collapsed?)",
      "(Signal[String], Array[SidebarItem], Signal[Bool])",
      "—",
      zh_en(
        ctx, "支持分组标题、角标与 120Hz 宽度折叠的侧边栏", "Grouped sidebar with badges and 120Hz width collapse",
      ),
    ),
    (
      "split_pane(ratio, first, second)",
      "(Signal[Float], () -> Node, () -> Node)",
      "—",
      zh_en(
        ctx, "支持最小/最大比例约束与键盘微调的双栏分割器",
        "Resizable two-pane splitter with ratio clamping and keyboard nudging",
      ),
    ),
    (
      "status_bar(left?, right?)",
      "Array[StatusBarItem]",
      "[]",
      zh_en(
        ctx, "底部可点击状态信息栏", "Bottom desktop status strip",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "应用壳层 App Shell", "App Shell"),
        subtitle=zh_en(
          ctx, "一站式桌面级工作区骨架：菜单栏、工具栏、可折叠侧边栏、分栏器与状态栏。",
          "Complete desktop workspace skeleton: menubar, toolbar, sidebar, split_pane, and status_bar.",
        ),
        badge="Desktop",
        test_id="page-header-app-shell",
      ),
      @chrome.demo_grid([shell_demo], single_col=true),
      api,
    ],
    test_id="page-app-shell",
  )

  let toc = [
    (
      "workspace-shell",
      zh_en(ctx, "桌面工作区壳层", "Desktop App Shell"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Navigation 5/5: Command Palette (`command-palette`)
fn page_command_palette(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let palette_open = @ui_reactive.use_signal(false)
  let log_seq : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1)
  let recent_logs : @ui_reactive.Signal[Array[(Int32, String)]] = @ui_reactive.use_signal([
      (0, "Ready — Open the Command Palette and execute any grouped command."),
    ],
  )

  let append_action = fn(msg : String) -> Unit {
    let next_id = log_seq.peek()
    log_seq.set(next_id + 1)
    recent_logs.update(fn(arr) {
      let out : Array[(Int32, String)] = [(next_id, msg)]
      let limit = if arr.length() > 7 { 7 } else { arr.length() }
      for i in 0..<limit {
        out.push(arr[i])
      }
      out
    })
  }

  let commands = [
    @ui_widgets.CommandItem::new(
      id="cmd-cycle-theme",
      label="Cycle Theme Preference (System / Light / Dark)",
      shortcut="Ctrl+T",
      group="Theme",
      fn() {
        ctx.cycle_theme_pref()
        append_action("Executed: Cycle Theme Preference")
      },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-preset-emerald",
      label="Switch Accent Preset -> Emerald",
      shortcut="Alt+1",
      group="Theme",
      fn() {
        ctx.set_preset(@core.StudioPreset::Emerald)
        append_action("Executed: Accent Preset -> Emerald")
      },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-preset-ocean",
      label="Switch Accent Preset -> Ocean",
      shortcut="Alt+2",
      group="Theme",
      fn() {
        ctx.set_preset(@core.StudioPreset::Ocean)
        append_action("Executed: Accent Preset -> Ocean")
      },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-preset-violet",
      label="Switch Accent Preset -> Violet",
      shortcut="Alt+3",
      group="Theme",
      fn() {
        ctx.set_preset(@core.StudioPreset::Violet)
        append_action("Executed: Accent Preset -> Violet")
      },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-toast",
      label="Dispatch Test Success Toast",
      shortcut="Ctrl+Shift+T",
      group="Actions",
      fn() {
        ctx.notify(
          "Command Palette action dispatched!",
          variant=@ui_widgets.ToastVariant::Success,
        )
        append_action("Executed: Dispatch Test Success Toast")
      },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-audit",
      label="Simulate Multi-Viewport Layout Audit",
      shortcut="Ctrl+Shift+A",
      group="Diagnostics",
      fn() {
        append_action(
          "Executed: Layout Audit -> 0 findings across 800x600 & 1280x800",
        )
      },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-clear-log",
      label="Clear Recent Command Log",
      group="Diagnostics",
      fn() {
        recent_logs.set([])
        append_action("Cleared previous command history")
      },
    ),
  ]

  let palette_code =
    #|let open = @ui_reactive.use_signal(false)
    #|let commands = [
    #|  @ui_widgets.CommandItem::new(
    #|    id="theme",
    #|    label="Cycle Theme Mode",
    #|    shortcut="Ctrl+T",
    #|    group="Theme",
    #|    fn() { ctx.cycle_theme_pref() },
    #|  ),
    #|]
    #|@ui_widgets.button("Open Palette", on_click=fn() { open.set(true) })
    #|@ui_widgets.command_palette(
    #|  open,
    #|  commands,
    #|  placeholder="Type a command...",
    #|  on_close=fn() { open.set(false) },
    #|)

  let palette_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "全局命令面板 Command Palette", "Interactive Command Palette",
    ),
    description=zh_en(
      ctx, "支持关键词实时过滤、分组动作执行与最近执行日志追踪。",
      "Filterable launcher executing real theme/toast/diagnostic actions with live execution history.",
    ),
    code=palette_code,
    test_id="demo-command-palette",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Open Command Palette",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="cmd-palette-open-btn",
              on_click=fn() { palette_open.set(true) },
            ),
            @ui_widgets.kbd(["Ctrl", "Shift", "P"]),
            themed_text(
              zh_en(
                ctx, "（注：Studio 顶层全局搜索占用 Ctrl+K）", "(Note: Studio global search reserves Ctrl+K)",
              ),
              size=12.0,
              muted=true,
            ),
            @ui_widgets.button(
              "Clear Log",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="cmd-palette-clear-btn",
              on_click=fn() { recent_logs.set([]) },
            ),
          ],
        ),
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad(12.0),
            @ui_dsl.gap(6.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          test_id="cmd-palette-log-box",
          children=[
            themed_text(
              "Recent Action Log",
              size=12.5,
              weight=@ui_protocol.FontWeight::SemiBold,
              muted=true,
            ),
            @ui_dsl.for_each(
              fn() { recent_logs.get() },
              key=fn(entry) { entry.0 },
              fn(entry) { themed_text("• \{entry.1}", size=13.0) },
              gap=4.0,
            ),
          ],
        ),
        @ui_widgets.command_palette(
          palette_open,
          commands,
          placeholder="Search commands (theme, preset, toast, audit)...",
          test_id="demo-cmd-palette-modal",
          on_close=fn() { palette_open.set(false) },
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Command Palette API", [
    (
      "command_palette(open, items)",
      "(Signal[Bool], Array[CommandItem])",
      "—",
      zh_en(
        ctx, "受控开关与命令集合", "Controlled visibility signal and command list",
      ),
    ),
    (
      "placeholder",
      "String",
      "\"Type a command...\"",
      zh_en(
        ctx, "顶部搜索输入框占位提示", "Search input placeholder text",
      ),
    ),
    (
      "on_close",
      "(() -> Unit)?",
      "None",
      zh_en(
        ctx, "按 Escape 或点击遮罩关闭时触发", "Invoked when dismissed",
      ),
    ),
    (
      "CommandItem::new(id~, label~, shortcut?, group?, on_run)",
      "(String, String, String, String, () -> Unit)",
      "—",
      zh_en(
        ctx, "声明单个带分组与快捷键标识的可执行命令", "Constructs a grouped command item with optional shortcut badge",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "命令面板 Command Palette", "Command Palette"),
        subtitle=zh_en(
          ctx, "键盘优先的全局搜索与快捷命令启动器。", "Keyboard-first filterable command launcher with grouped instant actions.",
        ),
        badge="Ctrl+K",
        test_id="page-header-command-palette",
      ),
      @chrome.demo_grid([palette_demo], single_col=true),
      api,
    ],
    test_id="page-command-palette",
  )

  let toc = [
    (
      "launcher",
      zh_en(ctx, "全局命令面板", "Interactive Command Palette"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}
