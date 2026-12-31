///|
fn ci_collapse_body(text : String) -> @ui_dsl.Node {
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.min_width(@ui_protocol.Size::Px(0.0)),
    ]),
    children=[
      @ui_widgets.selectable_text(text, size=13.0, color_fn=fn(t) {
        t.text_secondary
      }),
    ],
  )
}

///|
/// Showcase page for `@ui_widgets.collapse` (Naive UI-style Collapse with 120Hz smooth height motion).
fn render_collapse_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let basic_expanded : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "hmr",
    ],
  )
  let single_expanded : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "phase1",
    ],
  )
  let nested_outer : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "arch",
    ],
  )
  let nested_inner : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "layout",
    ],
  )
  let extra_expanded : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "gpu",
    ],
  )
  let arrow_right = @ui_reactive.use_signal(true)
  let bordered_expanded : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "release",
    ],
  )

  // 1. Basic Multi-Open + Smooth Height Motion
  let basic_code =
    #|let expanded = @ui_reactive.use_signal(["hmr"])
    #|@ui_widgets.collapse(
    #|  [
    #|    @ui_widgets.CollapseItem::new(id="hmr", title="Dev V8 HMR & AOT", fn() { ... }),
    #|    @ui_widgets.CollapseItem::new(id="runonce", title="Run-once Reactivity", fn() { ... }),
    #|  ],
    #|  expanded~,
    #|  bordered=false,
    #|  test_id="collapse-basic",
    #|)
  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "基础用法（120Hz 平滑高度动画）", "Basic Multi-Open (120Hz Height Motion)",
    ),
    description=ci_pick(
      zh, "Naive UI 极简细分割线风格，展开与收起由渲染线程 120Hz 高度轨道平滑过渡，自然推动下方同级元素移动而非生硬跳变。",
      "Minimalist Naive UI hairline style with 120Hz render-thread height interpolation that smoothly pushes sibling elements below instead of snapping.",
    ),
    code=basic_code,
    test_id="demo-collapse-basic",
    fn() {
      let items : Array[@ui_widgets.CollapseItem] = [
        @ui_widgets.CollapseItem::new(
          id="hmr",
          title=ci_pick(
            zh, "1. Dev 热重载与 Release AOT", "1. Dev HMR & Release AOT",
          ),
          fn() {
            ci_collapse_body(
              ci_pick(
                zh, "开发期在 mbt-v8 中运行组件级热更新并保留 Signal 状态；发布期静态链接纯原生 AOT 二进制，零 V8 体积膨胀。",
                "Dev runs component-level HMR in mbt-v8 preserving Signal slots; Release statically links pure Native AOT with 0B V8 bloat.",
              ),
            )
          },
        ),
        @ui_widgets.CollapseItem::new(
          id="runonce",
          title=ci_pick(
            zh, "2. Run-once 细粒度响应", "2. Run-once Reactivity",
          ),
          fn() {
            ci_collapse_body(
              ci_pick(
                zh, "组件函数仅在挂载时执行一次，无需虚拟 DOM Diff，仅更新订阅该 Signal 的局部节点属性。",
                "Components mount once without Virtual DOM diffing; Signal updates patch only subscribed leaf bindings.",
              ),
            )
          },
        ),
        @ui_widgets.CollapseItem::new(
          id="headless",
          title=ci_pick(
            zh, "3. Headless 确定性测试", "3. Headless Verification",
          ),
          fn() {
            ci_collapse_body(
              ci_pick(
                zh, "通过 HeadlessApp 与 AutomationDispatcher 按 test_id 验证布局、动画帧与无障碍语义树。",
                "Verify layout, motion frames, and accessibility semantics deterministically via HeadlessApp + test_id.",
              ),
            )
          },
        ),
      ]
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.gap(8.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
            @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
          ]),
          children=[
            ci_readout_chip(
              fn() {
                let ids = basic_expanded.get()
                if ctx.is_zh() {
                  "当前展开：\{ids.length()} / 3"
                } else {
                  "Expanded: \{ids.length()} / 3"
                }
              },
              test_id="collapse-basic-count",
            ),
            ci_wrap_row(
              [
                @ui_widgets.button(
                  ci_pick(zh, "全部展开", "Expand All"),
                  variant=@ui_widgets.ButtonVariant::Secondary,
                  test_id="collapse-basic-expand-all",
                  on_click=fn() {
                    basic_expanded.set(["hmr", "runonce", "headless"])
                  },
                ),
                @ui_widgets.button(
                  ci_pick(zh, "全部收起", "Collapse All"),
                  variant=@ui_widgets.ButtonVariant::Ghost,
                  test_id="collapse-basic-collapse-all",
                  on_click=fn() { basic_expanded.set([]) },
                ),
              ],
              gap=6.0,
            ),
          ],
        ),
        @ui_widgets.collapse(
          items,
          expanded=basic_expanded,
          bordered=false,
          test_id="collapse-demo-basic",
        ),
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad_xy(10.0, 7.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
          ]),
          test_id="collapse-basic-sibling-bar",
          children=[
            ci_text(
              ci_pick(
                zh, "同级底部栏 — 切换面板时观察此区域随高度平滑推移",
                "Sibling footer bar — glides smoothly as panels expand/collapse",
              ),
              size=12.0,
              tone=CiTone::Muted,
            ),
          ],
        ),
      ])
    },
  )

  // 2. Accordion Mode
  let single_code =
    #|let active = @ui_reactive.use_signal(["phase1"])
    #|@ui_widgets.collapse(
    #|  [
    #|    @ui_widgets.CollapseItem::new(id="phase1", title="Layout Pass", fn() { ... }),
    #|    @ui_widgets.CollapseItem::new(id="phase2", title="120Hz Motion", fn() { ... }),
    #|    @ui_widgets.CollapseItem::new(id="phase3", title="GPU Submit", fn() { ... }),
    #|  ],
    #|  expanded=active,
    #|  accordion=true,
    #|  bordered=false,
    #|)
  let single_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "手风琴模式 (accordion=true)", "Accordion Mode (accordion=true)",
    ),
    description=ci_pick(
      zh, "开启 accordion=true 后每次仅展开一项：展开新面板的同时前一个面板同步平滑收起。",
      "With accordion=true only one panel stays open: opening a new item smoothly collapses the previous one in tandem.",
    ),
    code=single_code,
    test_id="demo-collapse-single",
    fn() {
      let items : Array[@ui_widgets.CollapseItem] = [
        @ui_widgets.CollapseItem::new(
          id="phase1",
          title=ci_pick(
            zh, "阶段一：确定性弹性/网格布局", "Stage 1: Flex & Grid Layout",
          ),
          fn() {
            ci_collapse_body(
              ci_pick(
                zh, "在 engine_core 中完成 O(N) 确定性布局计算，Headless 与原生窗口共享完全一致的几何坐标。",
                "Deterministic O(N) layout solved in engine_core so Headless CI and native windows share exact rects.",
              ),
            )
          },
        ),
        @ui_widgets.CollapseItem::new(
          id="phase2",
          title=ci_pick(
            zh, "阶段二：120Hz 渲染线程动画", "Stage 2: 120Hz Motion Tracks",
          ),
          fn() {
            ci_collapse_body(
              ci_pick(
                zh, "所有高度展开、弹簧与颜色缓动均在渲染线程独立步进，不依赖 JS 定时器或轮询修改 Signal。",
                "Height expand, spring, and color tracks advance on the render thread without mutating Signals on timers.",
              ),
            )
          },
        ),
        @ui_widgets.CollapseItem::new(
          id="phase3",
          title=ci_pick(
            zh, "阶段三：单帧合批 GPU 提交", "Stage 3: Batched GPU Frame",
          ),
          fn() {
            ci_collapse_body(
              ci_pick(
                zh, "每帧仅合并提交一次二进制指令缓冲至 wgpu / D3D11 / Metal / OpenGL 后端，保证极低延迟。",
                "Guest flushes one binary command buffer per frame to wgpu / D3D11 / Metal / OpenGL.",
              ),
            )
          },
        ),
      ]
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.collapse(
          items,
          expanded=single_expanded,
          accordion=true,
          bordered=false,
          test_id="collapse-demo-single",
          on_change=fn(ids) {
            let label = if ids.is_empty() {
              ci_pick(ctx.is_zh_peek(), "全部收起", "All collapsed")
            } else {
              ci_join_strings(ids, ", ")
            }
            ctx.message(
              ci_pick(
                ctx.is_zh_peek(),
                "当前展开项：\{label}",
                "Active panel: \{label}",
              ),
              variant=@ui_widgets.ToastVariant::Info,
            )
          },
        ),
        ci_readout_chip(
          fn() {
            let ids = single_expanded.get()
            let cur = if ids.is_empty() {
              "—"
            } else {
              ci_join_strings(ids, ", ")
            }
            if ctx.is_zh() {
              "激活面板：\{cur}"
            } else {
              "Active: \{cur}"
            }
          },
          tone=CiTone::Accent,
          test_id="collapse-single-readout",
        ),
      ])
    },
  )

  // 3. Nested Collapse (Reactive Measured Height Growth)
  let nested_code =
    #|@ui_widgets.collapse(
    #|  [
    #|    @ui_widgets.CollapseItem::new(id="arch", title="Kaguya 引擎分层", fn() {
    #|      @ui_widgets.collapse(
    #|        [
    #|          @ui_widgets.CollapseItem::new(id="layout", title="Layout & Grid", fn() { ... }),
    #|          @ui_widgets.CollapseItem::new(id="motion", title="120Hz Motion", fn() { ... }),
    #|        ],
    #|        expanded=inner_expanded,
    #|      )
    #|    }),
    #|  ],
    #|  expanded=outer_expanded,
    #|)
  let nested_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "嵌套折叠面板", "Nested Collapse"),
    description=ci_pick(
      zh, "在折叠面板内嵌套子级 collapse，验证展开/收起内层面板时外层实测高度响应式平滑伸展，绝不裁切或溢出。",
      "Nest a child collapse inside a parent panel to demonstrate reactive measured height growing and shrinking smoothly without clipping.",
    ),
    code=nested_code,
    test_id="demo-collapse-nested",
    fn() {
      let inner_items : Array[@ui_widgets.CollapseItem] = [
        @ui_widgets.CollapseItem::new(
          id="layout",
          title=ci_pick(zh, "Flex / Grid 布局器", "Flex & Grid Solver"),
          extra=fn() {
            @ui_widgets.badge("O(N)", variant=@ui_widgets.BadgeVariant::Accent)
          },
          fn() {
            ci_collapse_body(
              ci_pick(
                zh, "支持 FlexWrap、AutoFit 网格与动态测量高度回传，让嵌套容器平滑自适应。",
                "Supports FlexWrap, AutoFit grids, and dynamic measured heights for seamless nested growth.",
              ),
            )
          },
        ),
        @ui_widgets.CollapseItem::new(
          id="motion",
          title=ci_pick(zh, "120Hz 高度动画轨", "120Hz Height Track"),
          extra=fn() {
            @ui_widgets.badge(
              "Smooth",
              variant=@ui_widgets.BadgeVariant::Success,
            )
          },
          fn() {
            ci_collapse_body(
              ci_pick(
                zh, "内层展开时自动通知外层面板同步更新目标高度并平滑插值，下方同级项自然推移。",
                "Opening inner items updates the outer target height smoothly while pushing siblings below.",
              ),
            )
          },
        ),
      ]
      let outer_items : Array[@ui_widgets.CollapseItem] = [
        @ui_widgets.CollapseItem::new(
          id="arch",
          title=ci_pick(
            zh, "Kaguya 核心引擎（含嵌套子面板）", "Kaguya Core (Nested Children)",
          ),
          extra=fn() {
            @ui_widgets.badge(
              ci_pick(zh, "2 子项", "2 nested"),
              variant=@ui_widgets.BadgeVariant::Neutral,
            )
          },
          fn() {
            @ui_widgets.collapse(
              inner_items,
              expanded=nested_inner,
              bordered=false,
              test_id="collapse-demo-nested-inner",
            )
          },
        ),
        @ui_widgets.CollapseItem::new(
          id="tooling",
          title=ci_pick(zh, "工具链与构建验证", "Tooling & CI Checks"),
          fn() {
            ci_collapse_body(
              ci_pick(
                zh, "统一使用 moon check --deny-warn --target all 与 Headless 布局审计保证跨端零回归。",
                "Verified via moon check --deny-warn --target all and Headless layout audits across viewports.",
              ),
            )
          },
        ),
      ]
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.collapse(
          outer_items,
          expanded=nested_outer,
          bordered=false,
          test_id="collapse-demo-nested-outer",
        ),
        ci_readout_chip(
          fn() {
            let o = nested_outer.get().length()
            let i = nested_inner.get().length()
            if ctx.is_zh() {
              "外层展开：\{o} · 内层展开：\{i}"
            } else {
              "Outer open: \{o} · Inner open: \{i}"
            }
          },
          test_id="collapse-nested-readout",
        ),
      ])
    },
  )

  // 4. Arrow Placement & Header Extra Slot
  let extra_code =
    #|@ui_widgets.collapse(
    #|  [
    #|    @ui_widgets.CollapseItem::new(
    #|      id="gpu",
    #|      title="Render Pipeline",
    #|      extra=fn() { @ui_widgets.badge("120Hz", variant=@ui_widgets.BadgeVariant::Success) },
    #|      fn() { ... },
    #|    ),
    #|  ],
    #|  arrow_placement=@ui_widgets.CollapseArrowPlacement::Right,
    #|  bordered=false,
    #|)
  let extra_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "箭头位置与额外内容", "Arrow Placement & Extra"),
    description=ci_pick(
      zh, "切换 arrow_placement（Left / Right）并通过 extra 插槽在标题右侧挂载徽标或状态标签。",
      "Toggle arrow_placement between Left and Right and mount badges or metadata in the header extra slot.",
    ),
    code=extra_code,
    test_id="demo-collapse-extra",
    fn() {
      let build_extra_collapse = fn(
        placement : @ui_widgets.CollapseArrowPlacement,
        tid : String,
      ) -> @ui_dsl.Node {
        @ui_widgets.collapse(
          [
            @ui_widgets.CollapseItem::new(
              id="gpu",
              title=ci_pick(zh, "图形渲染管线", "Render Pipeline"),
              extra=fn() {
                @ui_widgets.badge(
                  "120Hz",
                  variant=@ui_widgets.BadgeVariant::Success,
                )
              },
              fn() {
                ci_collapse_body(
                  ci_pick(
                    zh, "支持 SDF 圆角、柔光阴影、增量字形图集与多层裁剪栈。",
                    "Supports SDF rounded corners, soft shadows, incremental glyph atlas, and clip stacks.",
                  ),
                )
              },
            ),
            @ui_widgets.CollapseItem::new(
              id="mcp",
              title=ci_pick(zh, "AI 原生 MCP", "AI-Native MCP"),
              extra=fn() {
                @ui_widgets.badge(
                  "JSON-RPC",
                  variant=@ui_widgets.BadgeVariant::Accent,
                )
              },
              fn() {
                ci_collapse_body(
                  ci_pick(
                    zh, "暴露组件语义树快照与安全动作调用，支持开发期实时视觉排查。",
                    "Exposes semantic tree snapshots and safe tool actions for live inspection.",
                  ),
                )
              },
            ),
          ],
          expanded=extra_expanded,
          arrow_placement=placement,
          bordered=false,
          test_id=tid,
        )
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.switch_toggle(
          arrow_right,
          label=ci_pick(zh, "右侧箭头 (Right)", "Right arrow"),
          test_id="collapse-arrow-placement-switch",
        ),
        @ui_dsl.show(
          fn() { arrow_right.get() },
          fallback=fn() {
            build_extra_collapse(
              @ui_widgets.CollapseArrowPlacement::Left,
              "collapse-demo-arrow-left",
            )
          },
          fn() {
            build_extra_collapse(
              @ui_widgets.CollapseArrowPlacement::Right,
              "collapse-demo-arrow-right",
            )
          },
        ),
      ])
    },
  )

  // 5. Bordered Card & Disabled Item
  let bordered_code =
    #|@ui_widgets.collapse(
    #|  [
    #|    @ui_widgets.CollapseItem::new(id="release", title="Release Checklist", fn() { ... }),
    #|    @ui_widgets.CollapseItem::new(id="locked", title="Locked (Disabled)", disabled=true, fn() { ... }),
    #|  ],
    #|  bordered=true,
    #|)
  let bordered_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "边框卡片与禁用项", "Bordered Card & Disabled"),
    description=ci_pick(
      zh, "设置 bordered=true 呈现完整圆角卡片容器，对单项设置 disabled=true 禁止点击展开并降低透明度。",
      "Enable bordered=true for a framed card container, and pass disabled=true on individual items to lock toggling.",
    ),
    code=bordered_code,
    test_id="demo-collapse-bordered",
    fn() {
      let items : Array[@ui_widgets.CollapseItem] = [
        @ui_widgets.CollapseItem::new(
          id="release",
          title=ci_pick(zh, "发布前检查清单", "Release Checklist"),
          extra=fn() {
            @ui_widgets.badge(
              ci_pick(zh, "就绪", "Ready"),
              variant=@ui_widgets.BadgeVariant::Success,
            )
          },
          fn() {
            ci_collapse_body(
              ci_pick(
                zh, "确认 moon check --deny-warn --target all、全量单元测试及零 V8 依赖隔离均通过。",
                "Verify moon check --deny-warn --target all, unit tests, and 0B V8 isolation before release.",
              ),
            )
          },
        ),
        @ui_widgets.CollapseItem::new(
          id="security",
          title=ci_pick(zh, "沙箱与权限边界", "Sandbox Boundary"),
          fn() {
            ci_collapse_body(
              ci_pick(
                zh, "文件对话框与系统拖拽能力通过 platform_shell 可插拔后端严格隔离。",
                "File dialogs and OS drag-and-drop are isolated behind the pluggable platform_shell backend.",
              ),
            )
          },
        ),
        @ui_widgets.CollapseItem::new(
          id="locked",
          title=ci_pick(zh, "受限项 (disabled)", "Locked (disabled)"),
          extra=fn() {
            @ui_widgets.badge(
              ci_pick(zh, "锁定", "Locked"),
              variant=@ui_widgets.BadgeVariant::Neutral,
            )
          },
          disabled=true,
          fn() {
            ci_collapse_body(
              ci_pick(
                zh, "此项已禁用，无法展开。", "Disabled item cannot be toggled.",
              ),
            )
          },
        ),
      ]
      @ui_widgets.collapse(
        items,
        expanded=bordered_expanded,
        bordered=true,
        test_id="collapse-demo-bordered",
      )
    },
  )

  let api = @chrome.api_table(ctx, title="collapse & CollapseItem API", [
    (
      "items",
      "Array[CollapseItem]",
      "-",
      ci_pick(zh, "折叠面板项列表", "Ordered list of collapse panels"),
    ),
    (
      "expanded",
      "Signal[Array[String]]?",
      "None",
      ci_pick(
        zh, "受控展开项 id 列表；省略时组件内部自动管理展开状态",
        "Controlled signal of expanded item IDs; managed internally when omitted",
      ),
    ),
    (
      "accordion",
      "Bool",
      "false",
      ci_pick(
        zh, "手风琴互斥模式：为 true 时每次仅允许展开一项", "Accordion mode: when true, opening a panel smoothly collapses others",
      ),
    ),
    (
      "arrow_placement",
      "CollapseArrowPlacement",
      "Left",
      ci_pick(
        zh, "展开箭头位置：Left | Right", "Chevron placement: Left | Right",
      ),
    ),
    (
      "bordered",
      "Bool",
      "false",
      ci_pick(
        zh, "false 为 Naive UI 极简细分割线，true 为圆角边框卡片",
        "false renders minimalist hairline dividers; true renders a bordered card",
      ),
    ),
    (
      "on_change",
      "(Array[String]) -> Unit",
      "fn(_) {}",
      ci_pick(
        zh, "展开列表变更时触发的回调", "Callback invoked whenever expanded IDs change",
      ),
    ),
    (
      "CollapseItem::new",
      "(id~, title~, extra?, disabled?, () -> Node)",
      "disabled=false",
      ci_pick(
        zh, "构造折叠项，支持标题右侧 extra 扩展插槽与单项禁用",
        "Construct a collapse item with optional right-aligned extra slot and disabled flag",
      ),
    ),
    (
      "test_id",
      "String?",
      "None",
      ci_pick(
        zh, "自动化测试定位 ID", "Stable selector ID for automation",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "折叠面板 Collapse", "Collapse"),
        subtitle=ci_pick(
          zh, "Naive UI 风格可折叠内容区域，内置 120Hz 平滑高度展开/收起动画、手风琴模式、响应式嵌套面板、左右箭头切换与边框样式。",
          "Naive UI-style collapsible panels featuring 120Hz smooth height expand/collapse animation, accordion mode, reactive nested panels, arrow placement, and bordered cards.",
        ),
        badge="ui_widgets",
        test_id="page-header-collapse",
      ),
      @chrome.demo_grid([
        basic_card, single_card, nested_card, extra_card, bordered_card,
      ]),
      api,
    ],
    test_id="page-comp-collapse",
  )

  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "基础用法", "Basic Multi-Open")),
    ("accordion", ci_pick(zh, "手风琴模式", "Accordion Mode")),
    ("nested", ci_pick(zh, "嵌套面板", "Nested Collapse")),
    ("extra", ci_pick(zh, "箭头与扩展", "Arrow & Extra")),
    ("bordered", ci_pick(zh, "边框与禁用", "Bordered & Disabled")),
    ("api", "API"),
  ]
  (page, toc)
}
