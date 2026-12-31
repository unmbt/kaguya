///|
fn render_introduction_doc(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh_toc = ctx.is_zh_peek()
  let toc : Array[(String, String)] = [
    ("overview", bi(zh_toc, "框架定位", "Overview")),
    ("dual-track", bi(zh_toc, "双轨架构", "Dual-Track Architecture")),
    ("invariants", bi(zh_toc, "六大核心不变式", "Six Invariants")),
    ("quick-links", bi(zh_toc, "继续探索", "Explore Next")),
  ]

  let arch_snippet =
    #|// Same 100% valid MoonBit component runs in BOTH tracks:
    #|// 1) Dev track: compiles to JS inside mbt-v8 with component-level HMR
    #|// 2) Release track: compiles via Native AOT with 0B V8 / HMR overhead
    #|/// @component
    #|pub fn hello_banner() -> @ui_dsl.Node {
    #|  let count = @ui_reactive.use_state("count", 0)
    #|  @ui_dsl.row(
    #|    style=@ui_dsl.Style::of([
    #|      @ui_dsl.gap(12.0),
    #|      @ui_dsl.pad(14.0),
    #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
    #|    ]),
    #|    children=[
    #|      @ui_dsl.text_dyn(fn() { "Clicks: \{count.get()}" }),
    #|      @ui_widgets.button("Click", on_click=fn() {
    #|        count.update(fn(v) { v + 1 })
    #|      }),
    #|    ],
    #|  )
    #|}

  let node = bi_view(ctx, fn(zh) {
    let quick_cards = @ui_dsl.row(
      width=@ui_protocol.Size::Fill,
      gap=10.0,
      cross_gap=10.0,
      flex_wrap=@ui_protocol.FlexWrap::Wrap,
      children=[
        @ui_widgets.button(
          bi(zh, "快速上手 →", "Getting Started →"),
          variant=@ui_widgets.ButtonVariant::Primary,
          test_id="intro-link-start",
          on_click=fn() {
            ctx.navigate(@core.StudioRoute::Doc("getting-started"))
          },
        ),
        @ui_widgets.button(
          bi(zh, "响应式系统 →", "Reactivity →"),
          variant=@ui_widgets.ButtonVariant::Secondary,
          test_id="intro-link-reactivity",
          on_click=fn() { ctx.navigate(@core.StudioRoute::Doc("reactivity")) },
        ),
        @ui_widgets.button(
          bi(zh, "组件库一览 →", "Components →"),
          variant=@ui_widgets.ButtonVariant::Secondary,
          test_id="intro-link-components",
          on_click=fn() { ctx.navigate(@core.StudioRoute::Component("button")) },
        ),
        @ui_widgets.button(
          bi(zh, "交互实验室 →", "Interactive Labs →"),
          variant=@ui_widgets.ButtonVariant::Ghost,
          test_id="intro-link-labs",
          on_click=fn() { ctx.navigate(@core.StudioRoute::Lab("mcp-todo")) },
        ),
      ],
    )

    @chrome.page_animated_shell(test_id="doc-page-introduction", [
      @chrome.page_header(
        title=bi(zh, "Kaguya 简介", "Introduction to Kaguya"),
        subtitle=bi(
          zh, "MoonBit 声明式跨平台桌面 GUI 框架：开发态组件级热重载 + 发布态纯原生 AOT 零膨胀静态链接。",
          "A declarative cross-platform GUI framework for MoonBit featuring Dev component-level HMR and Release pure Native AOT static linking.",
        ),
        badge="v" + @core.KAGUYA_VERSION,
        test_id="doc-intro-header",
      ),
      @chrome.doc_h2(bi(zh, "框架定位", "What is Kaguya?")),
      @chrome.doc_p(
        bi(
          zh, "Kaguya 以原生性能与丝滑开发体验为第一性原理：所有 UI 代码均为 100% 合法的 MoonBit，摒弃虚拟 DOM Diff，通过细粒度响应式信号直连二进制命令协议与 120Hz GPU 渲染线程。",
          "Kaguya is engineered for native performance without sacrificing iteration speed. Every UI screen is 100% standard MoonBit—replacing Virtual DOM diffing with fine-grained reactive signals connected directly to a single binary command protocol and a 120Hz GPU render thread.",
        ),
      ),
      @chrome.doc_callout(
        title=bi(
          zh, "双轨运行模型：Dev mbt-v8 HMR + Release Pure Native AOT", "Dual-Track Architecture: Dev mbt-v8 HMR + Release Pure Native AOT",
        ),
        body=bi(
          zh, "开发模式下，UI 逻辑编译至 JS 运行在嵌入式 V8 Guest 中，通过单一二进制帧刷新驱动原生宿主渲染并实现亚秒级组件热更新；发布模式下，同一份源码经 MoonBit Native AOT 静态编译直连引擎核心，彻底剥离 V8 与 HMR 依赖（0B 额外体积）。",
          "In Dev mode, UI code targets JS inside an embedded V8 Guest that drives the native host over a single per-frame binary batch with sub-second component HMR. In Release mode, the exact same MoonBit source compiles natively via AOT directly against engine_core with 0B of V8 or HMR overhead.",
        ),
        variant=@ui_widgets.AlertVariant::Info,
      ),
      @chrome.doc_h2(
        bi(
          zh, "同一份源码，双轨运行", "One Codebase, Dual-Track Execution",
        ),
      ),
      @chrome.doc_code_block(
        ctx,
        arch_snippet,
        title=bi(
          zh, "MoonBit — 双轨组件示例", "MoonBit — Dual-Track Component",
        ),
      ),
      @chrome.doc_h2(
        bi(
          zh, "六大不可妥协的架构不变式", "Six Non-Negotiable Architecture Invariants",
        ),
      ),
      @chrome.doc_kv_list([
        (
          bi(zh, "1. Release 零膨胀", "1. Release Zero Bloat"),
          bi(
            zh, "严禁在 Release 目标引入 dev_host_v8 / v8 / hmr_injector / local_ipc；未使用的可选包（ui_mcp、ui_svg、ui_lottie、ui_webview）产生 0B 发布体积增量。",
            "Release targets never import dev_host_v8, v8, hmr_injector, or local_ipc. Unused optional packages (ui_mcp, ui_svg, ui_lottie, ui_webview) add 0B binary delta.",
          ),
        ),
        (
          bi(
            zh, "2. 单一二进制协议源", "2. Single-Source Binary Protocol",
          ),
          bi(
            zh, "所有 Host/Guest 命令与事件编码统一定义在 packages/ui_protocol，不在 JS 或 C 侧重复维护线格式。",
            "All Host/Guest commands and event frames live solely in packages/ui_protocol—never duplicated across JS or C stubs.",
          ),
        ),
        (
          bi(zh, "3. 每帧单次刷新", "3. Single Flush Per Frame"),
          bi(
            zh, "Guest 将变更批量写入命令缓冲区，每帧统一提交一次（或使用事务分片提交），严禁按属性逐次跨 FFI 调用。",
            "Guest batches mutations and flushes once per frame (or via segmented transactions), avoiding chatty per-property FFI calls.",
          ),
        ),
        (
          bi(zh, "4. 100% 合法 .mbt", "4. 100% Valid .mbt First-Class"),
          bi(
            zh, "零私有模板语法，发布构建不依赖预处理器；热更新边界标记仅存于标准 MoonBit 文档注释（/// @component）。",
            "Zero proprietary template DSL and zero Release preprocessors. HMR markers live cleanly inside standard /// @component doc comments.",
          ),
        ),
        (
          bi(
            zh, "5. 渲染线程 120Hz 动画", "5. Render-Thread 120Hz Animations",
          ),
          bi(
            zh, "全部弹簧与缓动轨道由 engine_core 在渲染线程解析插值，禁止用定时器频繁改写 Signal 驱动帧动画。",
            "Spring and tween tracks interpolate natively on the 120Hz render thread in engine_core—never by mutating Signals on timers.",
          ),
        ),
        (
          bi(zh, "6. Headless 优先验证", "6. Headless-First Verification"),
          bi(
            zh, "通过 HeadlessApp 与 AutomationDispatcher 确定性验证布局、响应性、动画与语义树，再结合视觉像素回归。",
            "Verify layout, reactivity, animations, and semantics deterministically via HeadlessApp + AutomationDispatcher before visual PNG checks.",
          ),
        ),
      ]),
      @chrome.doc_h2(bi(zh, "继续探索", "Explore Next")),
      @chrome.doc_p(
        bi(
          zh, "直接前往快速上手体验 CLI 工作流，或探索响应式引擎、50+ 组件库与实时 MCP / GPU 实验室。",
          "Jump into Getting Started for the CLI workflow, or explore the reactivity engine, 50+ themed widgets, and live MCP / GPU labs.",
        ),
      ),
      quick_cards,
    ])
  })
  (node, toc)
}

///|
fn render_getting_started_doc(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh_toc = ctx.is_zh_peek()
  let toc : Array[(String, String)] = [
    ("cli-workflow", bi(zh_toc, "安装与 CLI 工具链", "CLI & Workflow")),
    ("first-component", bi(zh_toc, "首个组件", "First Component")),
    (
      "live-counter",
      bi(zh_toc, "交互式计数器演示", "Live Counter Demo"),
    ),
    (
      "headless-test",
      bi(zh_toc, "Headless 确定性测试", "Headless Verification"),
    ),
  ]

  // Hoisted interactive demo state persists across zh-CN / en-US locale switches.
  let count : @ui_reactive.Signal[Int32] = @ui_reactive.use_state(
    "docs_gs_counter", 1,
  )
  let doubled = @ui_reactive.use_memo(fn() { count.get() * 2 })
  let show_milestone : @ui_reactive.Signal[Bool] = @ui_reactive.use_signal(true)

  let cli_snippet =
    #|# Create a new Kaguya desktop workspace
    #|kaguya init my_app && cd my_app
    #|
    #|# Launch Dev mode with mbt-v8 component-level HMR
    #|kaguya dev
    #|
    #|# Static lint (KGY001..KGY004) & verify
    #|kaguya vet
    #|
    #|# Add optional zero-bloat modules (e.g. ui_svg, ui_mcp, ui_store_persist)
    #|kaguya add ui_svg ui_mcp
    #|
    #|# Build pure Native AOT Release bundle (0B V8/HMR overhead)
    #|kaguya bundle --release

  let counter_snippet =
    #|///|
    #|fn counter_card() -> @ui_dsl.Node {
    #|  let count = @ui_reactive.use_state("count", 1)
    #|  let doubled = @ui_reactive.use_memo(fn() { count.get() * 2 })
    #|  @ui_dsl.column(
    #|    style=@ui_dsl.Style::of([
    #|      @ui_dsl.gap(10.0),
    #|      @ui_dsl.pad(14.0),
    #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
    #|    ]),
    #|    children=[
    #|      @ui_dsl.text_dyn(fn() {
    #|        "Count: \{count.get()} (2x = \{doubled.get()})"
    #|      }),
    #|      @ui_dsl.show(fn() { count.get() >= 5 }, fn() {
    #|        @ui_widgets.badge("Milestone >= 5!", variant=@ui_widgets.BadgeVariant::Success)
    #|      }),
    #|      @ui_widgets.button("+1", on_click=fn() {
    #|        count.update(fn(v) { v + 1 })
    #|      }),
    #|    ],
    #|  )
    #|}

  let headless_snippet =
    #|///|
    #|test "counter increments deterministically in HeadlessApp" {
    #|  let app = @ui_headless.HeadlessApp::mount(
    #|    fn() { counter_card() },
    #|    width=800.0,
    #|    height=600.0,
    #|  )
    #|  assert_true(app.click_by_test_id("gs-counter-inc"))
    #|  assert_true(app.text_by_test_id("gs-counter-readout").contains("2"))
    #|}

  let node = bi_view(ctx, fn(zh) {
    let live_counter_demo = @chrome.demo_card(
      ctx,
      title=bi(
        zh, "实时交互：use_state + use_memo + text_dyn + show", "Live Interactive: use_state + use_memo + text_dyn + show",
      ),
      description=bi(
        zh, "点击按钮体验 Run-once 组件中的细粒度文本更新与条件渲染（达到 5 以上将弹出里程碑徽章）。",
        "Click the controls to observe fine-grained text_dyn updates, memo derivation, and reactive show() mounting when count reaches 5+.",
      ),
      code=counter_snippet,
      test_id="gs-counter-demo",
      fn() {
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=10.0,
            cross_gap=8.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            align=@ui_protocol.Align::Center,
            children=[
              metric_chip(
                fn() { bi(zh, "当前计数: ", "Count: ") + "\{count.get()}" },
                accent=true,
                test_id="gs-counter-readout",
              ),
              metric_chip(
                fn() { bi(zh, "派生 2x: ", "Memo 2x: ") + "\{doubled.get()}" },
                test_id="gs-counter-doubled",
              ),
              @ui_dsl.show(
                fn() { show_milestone.get() && count.get() >= 5 },
                exit_transition=@ui_protocol.Transition::snappy(),
                fn() {
                  @ui_widgets.badge(
                    bi(zh, "里程碑 ≥ 5", "Milestone >= 5"),
                    variant=@ui_widgets.BadgeVariant::Success,
                    test_id="gs-counter-milestone-badge",
                  )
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
              @ui_widgets.button(
                "-1",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="gs-counter-dec",
                on_click=fn() { count.update(fn(v) { v - 1 }) },
              ),
              @ui_widgets.button(
                "+1",
                variant=@ui_widgets.ButtonVariant::Primary,
                test_id="gs-counter-inc",
                on_click=fn() { count.update(fn(v) { v + 1 }) },
              ),
              @ui_widgets.button(
                "+5",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="gs-counter-add5",
                on_click=fn() { count.update(fn(v) { v + 5 }) },
              ),
              @ui_widgets.button(
                bi(zh, "重置", "Reset"),
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="gs-counter-reset",
                on_click=fn() { count.set(1) },
              ),
              @ui_widgets.switch_toggle(
                show_milestone,
                label=bi(zh, "显示里程碑", "Show milestone"),
                test_id="gs-counter-milestone-toggle",
              ),
            ],
          ),
        ])
      },
    )

    @chrome.page_animated_shell(test_id="doc-page-getting-started", [
      @chrome.page_header(
        title=bi(zh, "快速上手", "Getting Started"),
        subtitle=bi(
          zh, "使用 Kaguya CLI 初始化项目、编写首个响应式组件，并在 Headless 环境中确定性验证。",
          "Scaffold a workspace with the Kaguya CLI, author your first reactive component, and verify it deterministically in HeadlessApp.",
        ),
        badge="Quickstart",
        test_id="doc-gs-header",
      ),
      @chrome.doc_h2(
        bi(zh, "安装与 CLI 工作流", "Installation & CLI Workflow"),
      ),
      @chrome.doc_kv_list([
        (
          "kaguya init",
          bi(
            zh, "生成标准双轨 MoonBit GUI 工程脚手架与默认主题配置。",
            "Scaffold a dual-track MoonBit GUI workspace with default theme and package layout.",
          ),
        ),
        (
          "kaguya dev",
          bi(
            zh, "启动原生宿主与 mbt-v8 热更新会话，保存 .mbt 即时增量刷新组件。",
            "Launch the native host with mbt-v8 component-level HMR on every .mbt save.",
          ),
        ),
        (
          "kaguya vet",
          bi(
            zh, "静态检查顶层裸读 Signal（KGY001）、索引 Key（KGY002）与架构约束。",
            "Run static diagnostics (KGY001..KGY004) catching untracked reads and unstable keys.",
          ),
        ),
        (
          "kaguya add",
          bi(
            zh, "按需添加零膨胀生态包（ui_svg / ui_lottie / ui_mcp / ui_store_persist）。",
            "Install optional zero-bloat modules (ui_svg, ui_lottie, ui_mcp, ui_store_persist).",
          ),
        ),
        (
          "kaguya bundle",
          bi(
            zh, "编译纯 Native AOT 可执行文件并打包跨平台桌面分发产物。",
            "Compile a pure Native AOT release binary and package cross-platform desktop artifacts.",
          ),
        ),
      ]),
      @chrome.doc_code_block(
        ctx,
        cli_snippet,
        title=bi(
          zh, "Shell — Kaguya CLI 常用命令", "Shell — Kaguya CLI Commands",
        ),
      ),
      @chrome.doc_h2(
        bi(zh, "交互式计数器演示", "Interactive Counter Demo"),
      ),
      @chrome.doc_p(
        bi(
          zh, "组件函数只在挂载时执行一次（Run-once），所有动态文本、样式和分支均通过闭包订阅最小粒度的 Signal。",
          "Component functions execute once on mount (Run-once). Dynamic text, styles, and conditional subtrees subscribe precisely to only the signals they read.",
        ),
      ),
      @chrome.demo_grid([live_counter_demo], single_col=true),
      @chrome.doc_h2(
        bi(zh, "Headless 确定性测试", "Headless-First Verification"),
      ),
      @chrome.doc_callout(
        title=bi(
          zh, "零窗口依赖的 CI 回归验证", "Windowless Deterministic CI Testing",
        ),
        body=bi(
          zh, "所有纯 MoonBit 包同时支持 moon check --target all 与 moon test --target all。使用 HeadlessApp 可直接按 test_id 触发点击与文本断言，无需打开 GPU 窗口。",
          "All pure MoonBit packages pass moon check --target all and moon test --target all. HeadlessApp dispatches clicks and asserts semantic text by test_id without creating a GPU window.",
        ),
        variant=@ui_widgets.AlertVariant::Success,
      ),
      @chrome.doc_code_block(
        ctx,
        headless_snippet,
        title=bi(
          zh, "MoonBit — HeadlessApp 测试", "MoonBit — HeadlessApp Test",
        ),
      ),
    ])
  })
  (node, toc)
}
