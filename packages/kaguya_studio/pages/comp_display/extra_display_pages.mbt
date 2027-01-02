///|
/// Wave 22B (`T22-04`): Dedicated showcase pages for newly split and previously
/// zero-demo Data Display, Navigation & Shell, and Feedback & Overlays capabilities.

///|
/// Dedicated showcase page for `@ui_dynamic` Generative UI (live JSON schema -> native UI).
fn page_genui(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let initial_schema =
    #|{
    #|  "type": "card",
    #|  "title": "Release Pipeline",
    #|  "subtitle": "Live allow-listed GenUI via ui_dynamic",
    #|  "children": [
    #|    { "type": "badge", "label": "All Checks Green", "tone": "success" },
    #|    { "type": "progress", "value": 0.92 },
    #|    { "type": "button", "label": "Trigger Deploy", "action": "deploy_now" }
    #|  ]
    #|}
  let schema_sig = @ui_reactive.use_signal(initial_schema)
  let action_log = @ui_reactive.use_signal(
    zh_en(ctx, "等待交互动作...", "Waiting for action..."),
  )
  let reg = @ui_dynamic.DynamicActionRegistry::new()
  reg.register("deploy_now", fn(_p) {
    action_log.set(
      zh_en(
        ctx, "已执行白名单动作: deploy_now", "Dispatched: deploy_now",
      ),
    )
    ctx.message(
      zh_en(
        ctx, "GenUI 动作 deploy_now 已触发", "GenUI action deploy_now fired",
      ),
      variant=@ui_widgets.ToastVariant::Success,
    )
  })
  reg.register("rollback", fn(_p) {
    action_log.set(
      zh_en(ctx, "已执行白名单动作: rollback", "Dispatched: rollback"),
    )
  })

  let live_card = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "双栏实时 JSON → 原生 UI 预览", "Live Dual-Pane JSON → Native UI",
    ),
    description=zh_en(
      ctx, "左侧编辑白名单 JSON Schema，右侧即时渲染原生 Kaguya 节点树并拦截非法组件/动作。",
      "Edit allow-listed JSON schema on the left to render live native Kaguya widgets on the right.",
    ),
    code=(
      #|let reg = @ui_dynamic.DynamicActionRegistry::new()
      #|reg.register("deploy_now", fn(_p) { ... })
      #|@ui_dynamic.dynamic_ui_surface(schema_sig, reg)
    ),
    test_id="demo-genui-live",
    fn() {
      let editor_col = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.gap(8.0),
          @ui_dsl.shrinkable(),
        ]),
        children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=8.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            children=[
              @ui_widgets.button(
                zh_en(ctx, "发布卡片预设", "Deploy Card"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                size=@ui_dsl.ControlSize::Small,
                on_click=fn() { schema_sig.set(initial_schema) },
              ),
              @ui_widgets.button(
                zh_en(ctx, "告警回滚预设", "Rollback Alert"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                size=@ui_dsl.ControlSize::Small,
                on_click=fn() {
                  let rollback_schema =
                    #|{
                    #|  "type": "card",
                    #|  "title": "Latency Spike",
                    #|  "subtitle": "p99 > 16ms detected",
                    #|  "children": [
                    #|    { "type": "badge", "label": "Warning", "tone": "warning" },
                    #|    { "type": "button", "label": "Rollback", "action": "rollback" }
                    #|  ]
                    #|}
                  schema_sig.set(rollback_schema)
                },
              ),
              @ui_widgets.button(
                zh_en(ctx, "测试非法 Schema 拦截", "Test Invalid Guard"),
                variant=@ui_widgets.ButtonVariant::Ghost,
                size=@ui_dsl.ControlSize::Small,
                on_click=fn() {
                  schema_sig.set(
                    "{\"type\": \"script_inject\", \"action\": \"evil_op\"}",
                  )
                },
              ),
            ],
          ),
          @ui_widgets.textarea(
            schema_sig,
            min_rows=8,
            max_rows=12,
            width=@ui_protocol.Size::Fill,
            test_id="genui-schema-input",
          ),
        ],
      )
      let preview_col = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.gap(10.0),
          @ui_dsl.shrinkable(),
        ]),
        children=[
          @ui_dynamic.dynamic_ui_surface(
            schema_sig,
            reg,
            test_id="genui-live-surface",
          ),
          readout_pill(fn() { action_log.get() }, test_id="genui-action-log"),
        ],
      )
      @ui_dsl.grid(
        auto_fit_min=240.0,
        gap=12.0,
        row_gap=12.0,
        width=@ui_protocol.Size::Fill,
        children=[editor_col, preview_col],
      )
    },
  )

  let api = @chrome.api_table(ctx, title="ui_dynamic API", [
    (
      "dynamic_ui_surface",
      "(Signal[String], DynamicActionRegistry) -> Node",
      "-",
      zh_en(
        ctx, "响应式 Schema 渲染宿主", "Reactive allow-listed GenUI surface",
      ),
    ),
    (
      "parse_dynamic_ui",
      "(String, registry?, max_depth?, max_nodes?, strict_actions?) -> Result",
      "depth=16, nodes=256",
      zh_en(
        ctx, "严格白名单与深度/节点预算校验", "Strict schema, depth, node & action validation",
      ),
    ),
    (
      "DynamicActionRegistry::register",
      "(String, (Map[String, Json]) -> Unit) -> Unit",
      "-",
      zh_en(
        ctx, "注册允许 AI 触发的安全回调", "Register safe allow-listed action handlers",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(
          ctx, "生成式界面 GenUI / Dynamic UI", "GenUI / Dynamic UI",
        ),
        subtitle=zh_en(
          ctx, "基于严格白名单、节点预算与注册动作的声明式 JSON-to-Native 运行时渲染引擎。",
          "Safe allow-listed JSON-to-Native UI renderer with depth/node budgets and registered actions.",
        ),
        badge="ui_dynamic",
        test_id="page-header-genui",
      ),
      live_card,
      api,
    ],
    test_id="page-comp-genui",
  )
  (
    page,
    [
      (
        "live",
        zh_en(
          ctx, "双栏实时 JSON → 原生 UI 预览", "Live Dual-Pane JSON → Native UI",
        ),
      ),
      ("api", "API"),
    ],
  )
}

///|
/// Dedicated showcase page for `@ui_dsl.use_sortable_list` reorderable list.
fn page_sortable_list(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let items_sig : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
    "01 · Design Tokens & Focus Ring", "02 · Push-Pull Reactive Kernel", "03 · 120Hz Render-Thread Springs",
    "04 · Headless QA & Layout Audit",
  ])
  let sortable = @ui_dsl.use_sortable_list(items_sig)

  let demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "可排序列表 SortableList", "Interactive SortableList"),
    description=zh_en(
      ctx, "使用 @ui_dsl.use_sortable_list 驱动稳定 Key 重排与拖拽态指示，支持上移、下移与拖拽排序。",
      "Powered by @ui_dsl.use_sortable_list with stable-key reordering, drag state, and keyboard/button move controls.",
    ),
    code=(
      #|let sortable = @ui_dsl.use_sortable_list(items_sig)
      #|ignore(sortable.move_item(from_idx, to_idx))
    ),
    test_id="demo-sortable-list-basic",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.for_each(
          fn() { items_sig.get() },
          key=fn(item) { item },
          gap=8.0,
          fn(item) {
            let get_index = fn() -> Int32 {
              let arr = items_sig.peek()
              for i in 0..<arr.length() {
                if arr[i] == item {
                  return i
                }
              }
              -1
            }
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.pad_xy(12.0, 9.0),
                @ui_dsl.gap(10.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
                @ui_dsl.border_dyn(fn() {
                  ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
                }),
                @ui_dsl.animate(@ui_protocol.Transition::snappy()),
              ]),
              children=[
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.flex_grow(1.0),
                    @ui_dsl.shrinkable(),
                    @ui_dsl.gap(8.0),
                    @ui_dsl.align(@ui_protocol.Align::Center),
                  ]),
                  children=[
                    themed_text("≡", size=14.0, muted=true),
                    themed_text(
                      item,
                      size=13.0,
                      weight=@ui_protocol.FontWeight::Medium,
                    ),
                  ],
                ),
                @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
                  @ui_widgets.button(
                    "↑",
                    variant=@ui_widgets.ButtonVariant::Secondary,
                    size=@ui_dsl.ControlSize::Tiny,
                    on_click=fn() {
                      let idx = get_index()
                      if idx > 0 {
                        ignore(sortable.move_item(idx, idx - 1))
                      }
                    },
                  ),
                  @ui_widgets.button(
                    "↓",
                    variant=@ui_widgets.ButtonVariant::Secondary,
                    size=@ui_dsl.ControlSize::Tiny,
                    on_click=fn() {
                      let idx = get_index()
                      let len = items_sig.peek().length()
                      if idx >= 0 && idx + 1 < len {
                        ignore(sortable.move_item(idx, idx + 1))
                      }
                    },
                  ),
                ]),
              ],
            )
          },
        ),
        @ui_widgets.button(
          zh_en(ctx, "恢复默认顺序", "Reset Order"),
          variant=@ui_widgets.ButtonVariant::Ghost,
          size=@ui_dsl.ControlSize::Small,
          on_click=fn() {
            items_sig.set([
              "01 · Design Tokens & Focus Ring", "02 · Push-Pull Reactive Kernel",
              "03 · 120Hz Render-Thread Springs", "04 · Headless QA & Layout Audit",
            ])
          },
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="SortableList API", [
    (
      "use_sortable_list(Signal[Array[T]])",
      "SortableList[T]",
      "-",
      zh_en(
        ctx, "创建绑定数据源的排序控制器", "Create reactive sortable controller",
      ),
    ),
    (
      "begin_drag / hover / drop / cancel",
      "Methods",
      "-",
      zh_en(ctx, "拖拽生命周期方法", "Drag-and-drop lifecycle methods"),
    ),
    (
      "move_item(from, to)",
      "(Int32, Int32) -> Bool",
      "-",
      zh_en(
        ctx, "原地重排元素并触发 LIS 最小 DOM 移动", "Reorder items with LIS minimal moves",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "可排序列表 SortableList", "SortableList"),
        subtitle=zh_en(
          ctx, "基于 @ui_dsl.SortableList 与 Keyed for_each 的 120Hz 列表重排原语。",
          "120Hz list reordering controller backed by @ui_dsl.SortableList and keyed for_each.",
        ),
        badge="ui_dsl",
        test_id="page-header-sortable-list",
      ),
      demo,
      api,
    ],
    test_id="page-comp-sortable-list",
  )
  (
    page,
    [
      (
        "basic",
        zh_en(ctx, "可排序列表 SortableList", "Interactive SortableList"),
      ),
      ("api", "API"),
    ],
  )
}

///|
/// Dedicated showcase page for `@ui_webview.webview` using `MockWebViewBackend`.
fn page_webview(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let backend = @ui_webview.MockWebViewBackend::new()
  let handle = @ui_webview.WebViewHandle::new()
  let url_sig = @ui_reactive.use_signal("https://kaguya.unmbt.dev/docs")
  let js_expr = @ui_reactive.use_signal("document.title")
  let msg_log = @ui_reactive.use_signal(
    zh_en(ctx, "就绪（MockWebViewBackend）", "Ready (MockWebViewBackend)"),
  )

  let demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "嵌入式 WebView 交互沙盒", "Embedded WebView Sandbox",
    ),
    description=zh_en(
      ctx, "基于 MockWebViewBackend 演示纯 MoonBit 双端兼容的 navigate / set_html / eval_js / post_message 桥接。",
      "Demonstrates pure MoonBit navigate / set_html / eval_js / post_message bridging via MockWebViewBackend.",
    ),
    code=(
      #|let handle = @ui_webview.WebViewHandle::new()
      #|@ui_webview.webview(url="https://kaguya.unmbt.dev", handle~, backend~, on_message=fn(m) { ... })
    ),
    test_id="demo-webview-sandbox",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.text_input(
              url_sig,
              width=@ui_protocol.Size::Px(260.0),
              test_id="webview-url-input",
            ),
            @ui_widgets.button(
              zh_en(ctx, "导航 navigate", "Navigate"),
              variant=@ui_widgets.ButtonVariant::Primary,
              size=@ui_dsl.ControlSize::Small,
              test_id="webview-nav-btn",
              on_click=fn() {
                let target = url_sig.peek()
                ignore(handle.navigate(target))
                msg_log.set("navigate -> \{handle.current_url()}")
              },
            ),
            @ui_widgets.button(
              "set_html",
              variant=@ui_widgets.ButtonVariant::Secondary,
              size=@ui_dsl.ControlSize::Small,
              on_click=fn() {
                ignore(handle.set_html("<h1>Hello from Kaguya WebView</h1>"))
                msg_log.set("set_html -> <h1>Hello from Kaguya WebView</h1>")
              },
            ),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.text_input(
              js_expr,
              width=@ui_protocol.Size::Px(200.0),
              test_id="webview-js-input",
            ),
            @ui_widgets.button(
              "eval_js",
              variant=@ui_widgets.ButtonVariant::Secondary,
              size=@ui_dsl.ControlSize::Small,
              on_click=fn() {
                let res = handle.eval_js(js_expr.peek())
                msg_log.set("eval_js -> \{res}")
              },
            ),
            @ui_widgets.button(
              "post_message",
              variant=@ui_widgets.ButtonVariant::Secondary,
              size=@ui_dsl.ControlSize::Small,
              on_click=fn() {
                ignore(handle.post_message("{\"cmd\":\"ping\"}"))
                handle.dispatch_inbound_message("{\"reply\":\"pong\"}")
              },
            ),
          ],
        ),
        @ui_webview.webview(
          url="https://kaguya.unmbt.dev/docs",
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(150.0),
          handle~,
          backend~,
          test_id="webview-demo-node",
          on_message=fn(payload) { msg_log.set("on_message <- \{payload}") },
        ),
        readout_pill(fn() { msg_log.get() }, test_id="webview-log-pill"),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="ui_webview API", [
    (
      "webview(url?, html?, handle?, backend?, on_message?)",
      "Node",
      "-",
      zh_en(
        ctx, "挂载嵌入式 WebView 视图（未导入时 Release 零膨胀）",
        "Optional embedded WebView (0B Release delta when unused)",
      ),
    ),
    (
      "WebViewHandle::navigate / set_html / eval_js / post_message",
      "Methods",
      "-",
      zh_en(
        ctx, "宿主控制与双向 JS 消息通道", "Host navigation and bidirectional JS messaging",
      ),
    ),
    (
      "MockWebViewBackend",
      "Struct",
      "-",
      zh_en(
        ctx, "确定性 Headless 测试与双端沙盒后端", "Deterministic backend for Headless & dual-target tests",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "网页视图 WebView", "WebView"),
        subtitle=zh_en(
          ctx, "可选嵌入式 WebView 容器，支持自定义后端、双向消息通信与零膨胀按需链接。",
          "Optional embedded WebView with pluggable backends, JS bridge messaging, and 0B unused Release overhead.",
        ),
        badge="ui_webview",
        test_id="page-header-webview",
      ),
      demo,
      api,
    ],
    test_id="page-comp-webview",
  )
  (
    page,
    [
      (
        "sandbox",
        zh_en(ctx, "嵌入式 WebView 交互沙盒", "Embedded WebView Sandbox"),
      ),
      ("api", "API"),
    ],
  )
}

///|
/// Dedicated showcase page for `@ui_base` headless accessibility & floating primitives.
fn page_headless_primitives(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let disc_open = @ui_reactive.use_signal(true)
  let roving_idx = @ui_reactive.use_signal(0)
  let focus_trap = @ui_base.FocusTrapState::new(focusable_ids=[
    "trap-btn-1", "trap-btn-2", "trap-btn-3",
  ])
  let trap_status = @ui_reactive.use_signal(
    zh_en(ctx, "焦点陷阱未激活", "FocusTrap inactive"),
  )

  let disc_card = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "无样式折叠原语 headless_disclosure", "headless_disclosure",
    ),
    description=zh_en(
      ctx, "零视觉耦合，自动管理键盘 Enter/Space、展开态 A11y 语义与自定义渲染槽。",
      "Unstyled disclosure primitive managing keyboard activation, A11y expanded state, and custom render slots.",
    ),
    code="@ui_base.headless_disclosure(expanded~, render_trigger=..., render_content=..., render_container=...)",
    test_id="demo-ui-base-disclosure",
    fn() {
      @ui_base.headless_disclosure(
        expanded=disc_open,
        label="Headless Disclosure Demo",
        render_trigger=fn(exp, _hov, _toggle) {
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad_xy(12.0, 9.0),
              @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
              @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
              @ui_dsl.border_dyn(fn() {
                ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
              }),
            ]),
            children=[
              themed_text_dyn(fn() {
                if exp.get() {
                  zh_en(
                    ctx, "▾ 点击收起无样式面板", "▾ Click to collapse headless panel",
                  )
                } else {
                  zh_en(
                    ctx, "▸ 点击展开无样式面板", "▸ Click to expand headless panel",
                  )
                }
              }),
            ],
          )
        },
        render_content=fn(exp) {
          @ui_dsl.show(fn() { exp.get() }, fn() {
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.pad_xy(12.0, 10.0),
                @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                @ui_dsl.border_dyn(fn() {
                  ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
                }),
              ]),
              children=[
                themed_text(
                  zh_en(
                    ctx, "完全由业务自定义视觉样式，底层共享统一键盘与 A11y 状态机。",
                    "100% custom visual styling backed by shared keyboard & A11y state machines.",
                  ),
                  size=12.5,
                  muted=true,
                ),
              ],
            )
          })
        },
        render_container=fn(trig, body) {
          @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
            trig, body,
          ])
        },
      )
    },
  )

  let roving_trap_card = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "Roving 索引与 FocusTrap 状态机", "Roving Index & FocusTrapState",
    ),
    description=zh_en(
      ctx, "用于 Tabs / Menu / Dialog 的循环方向键索引计算与 Tab 闭环焦链管理。",
      "Deterministic arrow-key roving focus helpers and Tab focus-trap cycling for overlays.",
    ),
    code=(
      #|let next = @ui_base.roving_next_index(cur, 4, wrap=true)
      #|let target = focus_trap.handle_tab(@ui_protocol.KEY_TAB, b'\x00')
    ),
    test_id="demo-ui-base-roving-trap",
    fn() {
      let labels = ["Home", "Search", "Settings", "Profile"]
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=6.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "← Prev",
              variant=@ui_widgets.ButtonVariant::Secondary,
              size=@ui_dsl.ControlSize::Small,
              on_click=fn() {
                roving_idx.update(fn(i) {
                  @ui_base.roving_prev_index(i, labels.length(), wrap=true)
                })
              },
            ),
            @ui_widgets.button(
              "Next →",
              variant=@ui_widgets.ButtonVariant::Secondary,
              size=@ui_dsl.ControlSize::Small,
              on_click=fn() {
                roving_idx.update(fn(i) {
                  @ui_base.roving_next_index(i, labels.length(), wrap=true)
                })
              },
            ),
            @ui_widgets.button(
              zh_en(ctx, "模拟 Tab 焦点循环", "Simulate FocusTrap Tab"),
              variant=@ui_widgets.ButtonVariant::Primary,
              size=@ui_dsl.ControlSize::Small,
              on_click=fn() {
                if !focus_trap.is_active() {
                  focus_trap.activate(restore_target="trigger-origin")
                }
                let next_id = focus_trap.handle_tab(
                  @ui_protocol.KEY_TAB,
                  b'\x00',
                )
                let next_str = match next_id {
                  Some(id) => id
                  None => "none"
                }
                trap_status.set("FocusTrap active -> \{next_str}")
              },
            ),
          ],
        ),
        readout_pill(fn() {
          let i = roving_idx.get()
          "Roving focus: #\{i} (\{labels[i]})  |  \{trap_status.get()}"
        }),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="ui_base Primitives API", [
    (
      "headless_floating_popover / headless_tooltip",
      "Floating Primitives",
      "-",
      zh_en(
        ctx, "12 向定位、flip/shift 碰撞翻转与触发器管理", "12-way floating placement with flip/shift",
      ),
    ),
    (
      "headless_dialog / FocusTrapState",
      "Overlay Primitives",
      "-",
      zh_en(
        ctx, "模态对话框与 Tab 焦链锁定/归焦", "Dialog semantics & Tab focus trapping",
      ),
    ),
    (
      "headless_tabs / headless_select / headless_tree",
      "Navigation Primitives",
      "-",
      zh_en(
        ctx, "标准 WAI-ARIA 键盘与选中态原语", "WAI-ARIA keyboard & selection primitives",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(
          ctx, "无头交互原语 Headless Primitives", "Headless Primitives (ui_base)",
        ),
        subtitle=zh_en(
          ctx, "Kaguya 双层架构底层无样式原语：提供浮层碰撞计算、焦点陷阱、Roving 键盘导航与 A11y 语义。",
          "Unstyled interaction & A11y layer powering Kaguya widgets: floating positioning, focus trap, and roving focus.",
        ),
        badge="ui_base",
        test_id="page-header-headless-primitives",
      ),
      @chrome.demo_grid([disc_card, roving_trap_card]),
      api,
    ],
    test_id="page-comp-headless-primitives",
  )
  (
    page,
    [
      (
        "disclosure",
        zh_en(
          ctx, "无样式折叠原语 headless_disclosure", "headless_disclosure",
        ),
      ),
      (
        "roving",
        zh_en(
          ctx, "Roving 索引与 FocusTrap 状态机", "Roving Index & FocusTrapState",
        ),
      ),
      ("api", "API"),
    ],
  )
}

///|
/// Dedicated showcase page for `@ui_widgets.scroll_view`.
fn page_scroll_view(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let scroll_xy = @ui_reactive.use_signal(((0.0 : Float), (0.0 : Float)))
  let mode_sig = @ui_reactive.use_signal("overlay")

  let vert_card = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "垂直滚动与滚动条模式", "Vertical & Scrollbar Modes",
    ),
    description=zh_en(
      ctx, "支持 Overlay / Fixed / Hidden 三种滚动条显示策略，并实时回传 on_scroll 偏移坐标。",
      "Supports Overlay, Fixed, and Hidden scrollbar modes with live on_scroll (x, y) callbacks.",
    ),
    code=(
      #|@ui_widgets.scroll_view(
      #|  height=Px(180.0),
      #|  scrollbar_mode=@ui_protocol.ScrollbarMode::Hidden,
      #|  on_scroll=fn(x, y) { ... },
      #|  children=[...],
      #|)
    ),
    test_id="demo-scroll-view-vert",
    fn() {
      let rows : Array[@ui_dsl.Node] = []
      for i in 1..<=16 {
        rows.push(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad_xy(10.0, 8.0),
              @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            ]),
            children=[
              themed_text(
                zh_en(ctx, "滚动条目 #\{i}", "Scrollable Row #\{i}"),
                size=12.5,
              ),
            ],
          ),
        )
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.segmented_control(
          mode_sig,
          [("overlay", "Overlay"), ("fixed", "Fixed"), ("hidden", "Hidden")],
          test_id="scroll-view-mode-seg",
        ),
        @ui_dsl.show(
          fn() { mode_sig.get() == "hidden" },
          fallback=fn() {
            @ui_widgets.scroll_view(
              width=@ui_protocol.Size::Fill,
              height=@ui_protocol.Size::Px(160.0),
              scrollbar_mode=@ui_protocol.ScrollbarMode::Overlay,
              on_scroll=fn(sx, sy) { scroll_xy.set((sx, sy)) },
              test_id="scroll-view-demo-overlay",
              children=rows,
            )
          },
          fn() {
            @ui_widgets.scroll_view(
              width=@ui_protocol.Size::Fill,
              height=@ui_protocol.Size::Px(160.0),
              scrollbar_mode=@ui_protocol.ScrollbarMode::Hidden,
              on_scroll=fn(sx, sy) { scroll_xy.set((sx, sy)) },
              test_id="scroll-view-demo-hidden",
              children=rows,
            )
          },
        ),
        readout_pill(fn() {
          let (x, y) = scroll_xy.get()
          "scroll = (\{x.to_int()}px, \{y.to_int()}px)  |  mode = \{mode_sig.get()}"
        }),
      ])
    },
  )

  let horiz_card = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "横向滚动 x_scrollable", "Horizontal Scroll (x_scrollable)",
    ),
    description=zh_en(
      ctx, "开启 x_scrollable=true 支持宽内容横向平移浏览（如卡片带、时间轴或代码面板）。",
      "Enable x_scrollable=true for wide horizontal strips, galleries, or data panes.",
    ),
    code="@ui_widgets.scroll_view(x_scrollable=true, height=Px(96.0), children=[...])",
    test_id="demo-scroll-view-horiz",
    fn() {
      let chips : Array[@ui_dsl.Node] = []
      for i in 1..<=12 {
        chips.push(
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(110.0),
              @ui_dsl.h(64.0),
              @ui_dsl.flex_shrink(0.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
              @ui_dsl.border_dyn(fn() {
                ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
              }),
            ]),
            children=[themed_text("Card #\{i}", size=12.5)],
          ),
        )
      }
      @ui_widgets.scroll_view(
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Px(90.0),
        x_scrollable=true,
        test_id="scroll-view-demo-x",
        children=[@ui_dsl.row(gap=10.0, children=chips)],
      )
    },
  )

  let api = @chrome.api_table(ctx, title="scroll_view API", [
    (
      "scrollbar_mode",
      "ScrollbarMode",
      "Auto",
      zh_en(
        ctx, "Auto / Always / Hidden 滚动条模式", "Scrollbar visibility mode",
      ),
    ),
    (
      "x_scrollable",
      "Bool",
      "false",
      zh_en(ctx, "是否开启横向滚动", "Enable horizontal scrolling"),
    ),
    (
      "on_scroll",
      "(Float, Float) -> Unit",
      "None",
      zh_en(
        ctx, "滚动偏移 (scroll_x, scroll_y) 回调", "Scroll offset callback",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "滚动视图 ScrollView", "ScrollView"),
        subtitle=zh_en(
          ctx, "支持垂直/横向滚动、Hidden 隐藏滚动条模式与实时滚动坐标回调的通用滚动容器。",
          "Scrollable viewport supporting vertical/horizontal axes, Hidden scrollbar mode, and live on_scroll callbacks.",
        ),
        badge="ui_widgets",
        test_id="page-header-scroll-view",
      ),
      @chrome.demo_grid([vert_card, horiz_card]),
      api,
    ],
    test_id="page-comp-scroll-view",
  )
  (
    page,
    [
      (
        "vert",
        zh_en(
          ctx, "垂直滚动与滚动条模式", "Vertical & Scrollbar Modes",
        ),
      ),
      (
        "horiz",
        zh_en(
          ctx, "横向滚动 x_scrollable", "Horizontal Scroll (x_scrollable)",
        ),
      ),
      ("api", "API"),
    ],
  )
}

///|
/// Dedicated showcase page for `@ui_widgets.back_top` (also mounted live on Studio's scroll pane).
fn page_back_top(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let sim_scroll = @ui_reactive.use_signal((0.0 : Float))

  let demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "阈值显隐与平滑回顶", "Visibility Threshold & Smooth Scroll",
    ),
    description=zh_en(
      ctx, "Kaguya Studio 右下角已真实挂载全局 BackTop（滚动页面超过 240px 即自动浮现）；下方亦可拖动滑块模拟触发。",
      "Studio mounts a live BackTop on doc-content-scroll (appears past 240px); test visibility below via simulated offset.",
    ),
    code=(
      #|@ui_widgets.back_top(
      #|  scroll_y,
      #|  visibility_height=240.0,
      #|  on_click=fn() { @ui_protocol.scroll_to(sc.id(), 0.0, 0.0, smooth=true) },
      #|)
    ),
    test_id="demo-back-top-sim",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.slider(
          sim_scroll,
          min=0.0,
          max=600.0,
          step=20.0,
          width=260.0,
          label="Simulated Scroll Y",
          test_id="back-top-sim-slider",
        ),
        readout_pill(fn() {
          let sy = sim_scroll.get()
          let vis = sy >= (200.0 : Float)
          zh_en(
            ctx,
            "模拟滚动高度：\{sy.to_int()}px · 按钮状态：\{if vis { "可见" } else { "隐藏（阈值 200px）" }}",
            "Simulated scroll_y: \{sy.to_int()}px · Visible: \{vis} (threshold 200px)",
          )
        }),
        @ui_widgets.back_top(
          sim_scroll,
          visibility_height=200.0,
          right=92.0,
          bottom=84.0,
          test_id="demo-back-top-btn",
          on_click=fn() {
            sim_scroll.set((0.0 : Float))
            ctx.message(
              zh_en(ctx, "已平滑返回顶部", "Scrolled back to top"),
              variant=@ui_widgets.ToastVariant::Success,
            )
          },
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="back_top API", [
    (
      "scroll_offset",
      "Signal[Float]",
      "-",
      zh_en(
        ctx, "绑定的垂直滚动偏移信号", "Reactive vertical scroll offset signal",
      ),
    ),
    (
      "visibility_height",
      "Float",
      "200.0",
      zh_en(
        ctx, "显示回顶按钮的最小滚动阈值", "Scroll threshold before showing",
      ),
    ),
    (
      "right / bottom / on_click",
      "Float / Float / () -> Unit",
      "32.0 / 32.0",
      zh_en(
        ctx, "固定定位边距与回顶回调", "Fixed offset and click handler",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "回到顶部 BackTop", "BackTop"),
        subtitle=zh_en(
          ctx, "超过滚动阈值后 120Hz 淡入缩放浮现的圆形回顶按钮，已直接集成至 Studio 文档主滚动区。",
          "Floating back-to-top button with 120Hz fade/scale entrance, integrated directly into Studio's main scroll pane.",
        ),
        badge="ui_widgets",
        test_id="page-header-back-top",
      ),
      demo,
      api,
    ],
    test_id="page-comp-back-top",
  )
  (
    page,
    [
      (
        "sim",
        zh_en(
          ctx, "阈值显隐与平滑回顶", "Visibility Threshold & Smooth Scroll",
        ),
      ),
      ("api", "API"),
    ],
  )
}

///|
/// Dedicated showcase page for `@ui_widgets.split_pane` (split from `app-shell`).
fn page_split_pane(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let h_ratio = @ui_reactive.use_signal((0.42 : Float))
  let h_collapsed = @ui_reactive.use_signal(false)
  let v_ratio = @ui_reactive.use_signal((0.5 : Float))

  let horiz_card = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "水平拖拽分栏与折叠", "Horizontal Drag Splitter & Collapse",
    ),
    description=zh_en(
      ctx, "鼠标拖拽中间分割条（EwResize 光标与悬停高亮）实时调整分栏比例，支持一键折叠首栏。",
      "Drag the splitter handle (EwResize cursor & hover highlight) to resize panes, with collapse toggle.",
    ),
    code="@ui_widgets.split_pane(ratio, left_pane, right_pane, min_ratio=0.2, max_ratio=0.8, collapsed~)",
    test_id="demo-split-pane-h",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
          @ui_widgets.button(
            zh_en(ctx, "切换折叠首栏", "Toggle Collapse"),
            variant=@ui_widgets.ButtonVariant::Secondary,
            size=@ui_dsl.ControlSize::Small,
            on_click=fn() { h_collapsed.update(fn(c) { !c }) },
          ),
          @ui_widgets.button(
            zh_en(ctx, "重置 42%", "Reset 42%"),
            variant=@ui_widgets.ButtonVariant::Ghost,
            size=@ui_dsl.ControlSize::Small,
            on_click=fn() {
              h_collapsed.set(false)
              h_ratio.set((0.42 : Float))
            },
          ),
        ]),
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.h(180.0),
            @ui_dsl.clip_overflow(),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.border_dyn(fn() {
              ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
            }),
          ]),
          children=[
            @ui_widgets.split_pane(
              h_ratio,
              fn() {
                @ui_dsl.column(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w_fill(),
                    @ui_dsl.h_fill(),
                    @ui_dsl.pad(12.0),
                    @ui_dsl.bg_dyn(fn() {
                      @ui_dsl.use_theme().bg_surface_secondary
                    }),
                  ]),
                  children=[
                    themed_text(
                      zh_en(ctx, "左侧导航栏", "Left Pane"),
                      weight=@ui_protocol.FontWeight::SemiBold,
                    ),
                    themed_text_dyn(
                      fn() { "ratio = \{(h_ratio.get() * 100.0).to_int()}%" },
                      size=12.0,
                      muted=true,
                    ),
                  ],
                )
              },
              fn() {
                @ui_dsl.column(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w_fill(),
                    @ui_dsl.h_fill(),
                    @ui_dsl.pad(12.0),
                    @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
                  ]),
                  children=[
                    themed_text(
                      zh_en(ctx, "右侧工作区", "Right Workspace"),
                      weight=@ui_protocol.FontWeight::SemiBold,
                    ),
                    themed_text(
                      zh_en(
                        ctx, "按住分割条左右拖拽调整宽度。", "Drag the handle left/right to resize.",
                      ),
                      size=12.0,
                      muted=true,
                    ),
                  ],
                )
              },
              min_ratio=0.2,
              max_ratio=0.8,
              collapsed=h_collapsed,
              test_id="split-pane-demo-h",
            ),
          ],
        ),
      ])
    },
  )

  let vert_card = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "垂直上下分栏", "Vertical Split Pane"),
    description=zh_en(
      ctx, "设置 vertical=true 实现类似 IDE 编辑器 + 终端的上下可拖拽分栏（NsResize 光标）。",
      "Set vertical=true for IDE-style top/bottom resizable panes with NsResize cursor.",
    ),
    code="@ui_widgets.split_pane(v_ratio, top_pane, bottom_pane, vertical=true)",
    test_id="demo-split-pane-v",
    fn() {
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(200.0),
          @ui_dsl.clip_overflow(),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
        ]),
        children=[
          @ui_widgets.split_pane(
            v_ratio,
            fn() {
              @ui_dsl.column(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w_fill(),
                  @ui_dsl.h_fill(),
                  @ui_dsl.pad(12.0),
                  @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
                ]),
                children=[
                  themed_text(zh_en(ctx, "上部代码区", "Top Editor Pane")),
                ],
              )
            },
            fn() {
              @ui_dsl.column(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w_fill(),
                  @ui_dsl.h_fill(),
                  @ui_dsl.pad(12.0),
                  @ui_dsl.bg_dyn(fn() {
                    @ui_dsl.use_theme().bg_surface_secondary
                  }),
                ]),
                children=[
                  themed_text_dyn(fn() {
                    let pct = ((1.0 : Float) - v_ratio.get()) * (100.0 : Float)
                    zh_en(
                      ctx,
                      "底部终端区 (\{pct.to_int()}%)",
                      "Bottom Terminal (\{pct.to_int()}%)",
                    )
                  }),
                ],
              )
            },
            vertical=true,
            min_ratio=0.25,
            max_ratio=0.75,
            test_id="split-pane-demo-v",
          ),
        ],
      )
    },
  )

  let api = @chrome.api_table(ctx, title="split_pane API", [
    (
      "ratio",
      "Signal[Float]",
      "-",
      zh_en(
        ctx, "首栏占比信号 (0.0 ~ 1.0)", "Controlled primary pane ratio",
      ),
    ),
    (
      "vertical / min_ratio / max_ratio",
      "Bool / Float / Float",
      "false / 0.15 / 0.85",
      zh_en(
        ctx, "分栏方向与拖拽范围边界", "Split axis and drag bounds",
      ),
    ),
    (
      "collapsed",
      "Signal[Bool]?",
      "None",
      zh_en(
        ctx, "受控首栏折叠状态", "Controlled primary pane collapse state",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "可拖拽分栏 SplitPane", "SplitPane"),
        subtitle=zh_en(
          ctx, "支持水平/垂直鼠标拖拽调整、光标提示、安全占比边界与一键折叠的桌面双栏分割器。",
          "Desktop resizable two-pane splitter with mouse dragging, resize cursors, bounds, and collapse support.",
        ),
        badge="ui_widgets",
        test_id="page-header-split-pane",
      ),
      @chrome.demo_grid([horiz_card, vert_card]),
      api,
    ],
    test_id="page-comp-split-pane",
  )
  (
    page,
    [
      (
        "horiz",
        zh_en(
          ctx, "水平拖拽分栏与折叠", "Horizontal Drag Splitter & Collapse",
        ),
      ),
      ("vert", zh_en(ctx, "垂直上下分栏", "Vertical Split Pane")),
      ("api", "API"),
    ],
  )
}

///|
/// Dedicated showcase page for `@ui_widgets.spinner`, `spin_box`, and `spin_overlay`.
fn page_spin(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let loading = @ui_reactive.use_signal(true)
  let delayed_loading = @ui_reactive.use_signal(false)

  let sizes_card = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "尺寸梯度 Spinner", "Spinner Sizes"),
    description=zh_en(
      ctx, "纯渲染线程 120Hz 旋转指示器，提供 Sm / Md / Lg 三档尺寸。",
      "120Hz render-thread spinner in Sm, Md, and Lg sizes.",
    ),
    code=(
      #|@ui_widgets.spinner(size=@ui_widgets.SpinnerSize::Sm)
      #|@ui_widgets.spinner(size=@ui_widgets.SpinnerSize::Md)
      #|@ui_widgets.spinner(size=@ui_widgets.SpinnerSize::Lg)
    ),
    test_id="demo-spin-sizes",
    fn() {
      @ui_dsl.row(gap=20.0, align=@ui_protocol.Align::Center, children=[
        @ui_widgets.spinner(size=@ui_widgets.SpinnerSize::Sm, test_id="spin-sm"),
        @ui_widgets.spinner(size=@ui_widgets.SpinnerSize::Md, test_id="spin-md"),
        @ui_widgets.spinner(size=@ui_widgets.SpinnerSize::Lg, test_id="spin-lg"),
      ])
    },
  )

  let box_card = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "局部遮罩加载容器 spin_box", "Spin Container Overlay (spin_box)",
    ),
    description=zh_en(
      ctx, "包裹任意卡片或表格内容，加载态时平滑叠罩半透明遮罩与说明文案，并支持 delay_ms 防闪烁。",
      "Wraps arbitrary content with a smooth loading mask, optional description, and delay_ms anti-flicker.",
    ),
    code=(
      #|@ui_widgets.spin_box(
      #|  fn() { loading.get() },
      #|  content_card,
      #|  description="Loading data...",
      #|)
    ),
    test_id="demo-spin-box",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(gap=12.0, align=@ui_protocol.Align::Center, children=[
          @ui_widgets.switch_toggle(
            loading,
            label=zh_en(ctx, "加载中遮罩", "Toggle Loading"),
            test_id="spin-box-toggle",
          ),
          @ui_widgets.switch_toggle(
            delayed_loading,
            label=zh_en(ctx, "延迟 300ms 遮罩", "300ms Delay"),
            test_id="spin-delay-toggle",
          ),
        ]),
        @ui_widgets.spin_box(
          fn() { loading.get() },
          @ui_widgets.card(width=@ui_protocol.Size::Fill, gap=6.0, children=[
            themed_text(
              zh_en(ctx, "实时指标面板", "Live Telemetry Panel"),
              weight=@ui_protocol.FontWeight::SemiBold,
            ),
            themed_text(
              zh_en(
                ctx, "吞吐：12,480 ops/s · 帧耗时：1.8ms", "Throughput: 12,480 ops/s · Frame: 1.8ms",
              ),
              size=12.5,
              muted=true,
            ),
          ]),
          description=zh_en(ctx, "正在同步数据...", "Syncing metrics..."),
          test_id="spin-box-demo",
        ),
        @ui_widgets.spin_overlay(
          fn() { delayed_loading.get() },
          @ui_widgets.card(width=@ui_protocol.Size::Fill, children=[
            themed_text(
              zh_en(
                ctx, "防闪烁延迟加载区 (delay_ms=300)", "Anti-flicker region (delay_ms=300)",
              ),
              size=12.5,
              muted=true,
            ),
          ]),
          delay_ms=300.0,
          description=zh_en(ctx, "延迟加载中...", "Delayed loading..."),
          test_id="spin-overlay-demo",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Spin API", [
    (
      "spinner(size?)",
      "SpinnerSize",
      "Md",
      zh_en(
        ctx, "独立 120Hz 旋转加载指示器", "Standalone 120Hz spinner",
      ),
    ),
    (
      "spin_box / spin_overlay",
      "(() -> Bool, Node, size?, description?, delay_ms?) -> Node",
      "Md / \"\" / 0.0",
      zh_en(
        ctx, "局部加载遮罩容器与防闪烁延迟", "Scoped loading overlay with anti-flicker delay",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "加载中 Spin", "Spin"),
        subtitle=zh_en(
          ctx, "独立旋转指示器与局部容器遮罩加载（spin_box / spin_overlay），支持描述文案与防闪烁延迟。",
          "Standalone 120Hz spinner and scoped loading masks (spin_box / spin_overlay) with delay_ms anti-flicker.",
        ),
        badge="ui_widgets",
        test_id="page-header-spin",
      ),
      @chrome.demo_grid([sizes_card, box_card]),
      api,
    ],
    test_id="page-comp-spin",
  )
  (
    page,
    [
      ("sizes", zh_en(ctx, "尺寸梯度 Spinner", "Spinner Sizes")),
      (
        "box",
        zh_en(
          ctx, "局部遮罩加载容器 spin_box", "Spin Container Overlay (spin_box)",
        ),
      ),
      ("api", "API"),
    ],
  )
}

///|
/// Dedicated showcase page for `@ui_widgets.dropdown_menu` (separated from `menu`).
fn page_dropdown(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let last_action = @ui_reactive.use_signal(zh_en(ctx, "尚未选择", "None"))
  let items : Array[@ui_widgets.MenuActionItem] = [
    @ui_widgets.MenuActionItem::group(
      id="g-file",
      label=zh_en(ctx, "文档操作", "Document"),
    ),
    @ui_widgets.MenuActionItem::new(
      id="dup",
      label=zh_en(ctx, "复制副本", "Duplicate"),
      shortcut="Ctrl+D",
      fn() { last_action.set("Duplicate") },
    ),
    @ui_widgets.MenuActionItem::new(
      id="export",
      label=zh_en(ctx, "导出格式", "Export As"),
      children=[
        @ui_widgets.MenuActionItem::new(id="exp-png", label="PNG Snapshot", fn() {
          last_action.set("Export PNG")
        }),
        @ui_widgets.MenuActionItem::new(id="exp-svg", label="SVG Vector", fn() {
          last_action.set("Export SVG")
        }),
      ],
      fn() { () },
    ),
    @ui_widgets.MenuActionItem::divider(id="div-1"),
    @ui_widgets.MenuActionItem::new(
      id="del",
      label=zh_en(ctx, "删除项目", "Delete Item"),
      destructive=true,
      fn() { last_action.set("Delete Item") },
    ),
  ]

  let demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "下拉菜单、分组、子菜单与自定义触发器", "Dropdown Groups, Submenus & Custom Trigger",
    ),
    description=zh_en(
      ctx, "支持 Click / Hover 触发、分组标题、分割线、级联子菜单、快捷键徽标、危险态及任意 trigger_node。",
      "Supports Click/Hover triggers, groups, dividers, submenus, shortcuts, destructive actions, and custom trigger_node.",
    ),
    code="@ui_widgets.dropdown_menu(\"Actions\", items, trigger_mode=@ui_widgets.PopoverTrigger::Hover)",
    test_id="demo-dropdown-basic",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=10.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.dropdown_menu(
              zh_en(ctx, "点击展开 ▾", "Click Menu ▾"),
              items,
              trigger_mode=@ui_widgets.PopoverTrigger::Click,
              test_id="dropdown-demo-click",
            ),
            @ui_widgets.dropdown_menu(
              zh_en(ctx, "悬停展开 ▾", "Hover Menu ▾"),
              items,
              trigger_mode=@ui_widgets.PopoverTrigger::Hover,
              test_id="dropdown-demo-hover",
            ),
            @ui_widgets.dropdown_menu(
              "Avatar Menu",
              items,
              trigger_node=@ui_widgets.avatar("KU", size=32.0),
              test_id="dropdown-demo-custom",
            ),
          ],
        ),
        readout_pill(fn() {
          zh_en(
            ctx,
            "最近触发：\{last_action.get()}",
            "Last selected: \{last_action.get()}",
          )
        }),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="dropdown_menu API", [
    (
      "trigger_node",
      "Node?",
      "None",
      zh_en(
        ctx, "自定义触发节点（头像、图标按钮等）", "Custom trigger node (avatar, icon button, etc.)",
      ),
    ),
    (
      "trigger_mode / placement",
      "PopoverTrigger / FloatingPlacement",
      "Click / BottomStart",
      zh_en(
        ctx, "悬停/点击触发与防溢出定位", "Click/Hover trigger and viewport flip",
      ),
    ),
    (
      "MenuActionItem",
      "group / divider / children / destructive",
      "-",
      zh_en(
        ctx, "分组、分割线、子菜单与危险动作", "Groups, dividers, submenus, destructive items",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "下拉菜单 Dropdown", "Dropdown"),
        subtitle=zh_en(
          ctx, "支持任意触发元素、悬停/点击模式、分组分割线与多级子菜单的独立下拉浮层组件。",
          "Standalone dropdown menu with custom triggers, hover/click modes, groups, dividers, and submenus.",
        ),
        badge="ui_widgets",
        test_id="page-header-dropdown",
      ),
      demo,
      api,
    ],
    test_id="page-comp-dropdown",
  )
  (
    page,
    [
      (
        "basic",
        zh_en(
          ctx, "下拉菜单、分组、子菜单与自定义触发器", "Dropdown Groups, Submenus & Custom Trigger",
        ),
      ),
      ("api", "API"),
    ],
  )
}

///|
/// Dedicated showcase page for `@ui_dsl.resource_boundary` async state handling.
fn page_resource_boundary(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let state_sig = @ui_reactive.use_signal("ready")
  let retry_count = @ui_reactive.use_signal(0)

  let demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "声明式异步状态边界", "Declarative Async Resource Boundary",
    ),
    description=zh_en(
      ctx, "通过 @ui_dsl.resource_boundary 统一承接子树中注册资源的 Loading / Ready / Failed 状态并提供一键重试。",
      "Declaratively coordinates Loading, Ready, and Failed states with built-in retry hooks via @ui_dsl.resource_boundary.",
    ),
    code=(
      #|@ui_dsl.resource_boundary(
      #|  loading=fn() { @ui_widgets.skeleton(...) },
      #|  error=fn(msg, retry) { @ui_widgets.alert(msg, ...) },
      #|  fn() {
      #|    @ui_dsl.register_boundary_resource(status_fn, retry=...)
      #|    content_node
      #|  },
      #|)
    ),
    test_id="demo-resource-boundary",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.segmented_control(
          state_sig,
          [
            ("ready", zh_en(ctx, "就绪 Ready", "Ready")),
            ("loading", zh_en(ctx, "加载中 Loading", "Loading")),
            ("error", zh_en(ctx, "错误 Failed", "Failed")),
          ],
          test_id="rb-state-seg",
        ),
        @ui_dsl.resource_boundary(
          loading=fn() {
            @ui_widgets.card(width=@ui_protocol.Size::Fill, gap=8.0, children=[
              @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
                @ui_widgets.spinner(size=@ui_widgets.SpinnerSize::Sm),
                themed_text(
                  zh_en(
                    ctx, "正在拉取远端资源...", "Fetching remote resource...",
                  ),
                  size=13.0,
                ),
              ]),
              @ui_widgets.skeleton(
                width=@ui_protocol.Size::Fill,
                height=@ui_protocol.Size::Px(16.0),
              ),
              @ui_widgets.skeleton(
                width=@ui_protocol.Size::Px(220.0),
                height=@ui_protocol.Size::Px(14.0),
              ),
            ])
          },
          error=fn(msg, retry) {
            @ui_widgets.card(width=@ui_protocol.Size::Fill, gap=10.0, children=[
              @ui_widgets.alert(
                zh_en(ctx, "资源加载失败", "Resource Failed"),
                description=msg,
                variant=@ui_widgets.AlertVariant::Danger,
              ),
              @ui_widgets.button(
                zh_en(ctx, "重试加载", "Retry"),
                variant=@ui_widgets.ButtonVariant::Primary,
                size=@ui_dsl.ControlSize::Small,
                test_id="rb-retry-btn",
                on_click=retry,
              ),
            ])
          },
          test_id="rb-demo-host",
          fn() {
            @ui_dsl.register_boundary_resource(
              fn() {
                match state_sig.get() {
                  "loading" => @ui_dsl.ResourceStatus::Loading
                  "error" =>
                    @ui_dsl.ResourceStatus::Failed(
                      "HTTP 503 Service Unavailable",
                    )
                  _ => @ui_dsl.ResourceStatus::Ready
                }
              },
              retry=fn() {
                retry_count.update(fn(n) { n + 1 })
                state_sig.set("ready")
              },
            )
            @ui_widgets.card(width=@ui_protocol.Size::Fill, gap=6.0, children=[
              themed_text(
                zh_en(ctx, "资源已就绪", "Resource Ready"),
                weight=@ui_protocol.FontWeight::SemiBold,
              ),
              themed_text_dyn(
                fn() {
                  zh_en(
                    ctx,
                    "已成功渲染数据视图 · 累计重试次数：\{retry_count.get()}",
                    "Data rendered cleanly · Retry count: \{retry_count.get()}",
                  )
                },
                size=12.5,
                muted=true,
              ),
            ])
          },
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="resource_boundary API", [
    (
      "resource_boundary(loading~, error~, body)",
      "Node",
      "-",
      zh_en(
        ctx, "统一捕获子树资源加载与错误态", "Suspense-style boundary for async resources",
      ),
    ),
    (
      "register_boundary_resource(status, retry?)",
      "Unit",
      "-",
      zh_en(
        ctx, "向最近外层边界上报状态与重试回调", "Register resource status & retry handler",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(
          ctx, "异步资源边界 ResourceBoundary", "ResourceBoundary",
        ),
        subtitle=zh_en(
          ctx, "类 Suspense 声明式异步状态边界，统一编排骨架屏加载、错误兜底与一键重试。",
          "Suspense-like declarative async boundary coordinating loading skeletons, error views, and retry flows.",
        ),
        badge="ui_dsl",
        test_id="page-header-resource-boundary",
      ),
      demo,
      api,
    ],
    test_id="page-comp-resource-boundary",
  )
  (
    page,
    [
      (
        "demo",
        zh_en(
          ctx, "声明式异步状态边界", "Declarative Async Resource Boundary",
        ),
      ),
      ("api", "API"),
    ],
  )
}
