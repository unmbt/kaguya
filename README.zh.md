<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./docs/assets/kaguya-dark-bg.jpeg" />
  <source media="(prefers-color-scheme: light)" srcset="./docs/assets/kaguya-light-bg.jpeg" />
  <img src="./docs/assets/kaguya-light-bg.jpeg" alt="Kaguya（辉夜）— MoonBit GUI 框架" width="100%" />
</picture>

<br />

<p>
  <a href="./README.md">English</a> &nbsp;|&nbsp; <strong>简体中文</strong>
</p>

<p>
  <a href="./docs/README.md"><img src="https://img.shields.io/badge/状态-Phase%200--9%20已闭环-10B981?style=flat-square" alt="状态: Phase 0-9 已闭环" /></a>
  <a href="https://www.moonbitlang.com/"><img src="https://img.shields.io/badge/语言-MoonBit%20Native%20%2B%20JS-7C3AED?style=flat-square" alt="MoonBit Native + JS" /></a>
  <a href="https://github.com/unmbt/mbt-v8"><img src="https://img.shields.io/badge/Dev%20热重载-mbt--v8%20(V8Buffer)-0EA5E9?style=flat-square" alt="Dev 热重载: mbt-v8" /></a>
  <a href="./LICENSE"><img src="https://img.shields.io/badge/协议-MIT-10B981?style=flat-square" alt="协议: MIT" /></a>
</p>

<p>
  <strong>月华辉映原生界面。</strong><br />
  只写一份 <strong>100% 纯 MoonBit</strong> 业务代码——开发期依托 <code>mbt-v8</code> 畅享 <strong>&lt;200ms 不丢状态的组件级热重载</strong>，<br />
  发布期静态链接为 <strong>零 V8、零序列化、零跨界开销的全原生 AOT 二进制</strong>。
</p>

<p>
  <a href="#-为什么选择-kaguya">核心特性</a> &nbsp;·&nbsp;
  <a href="#-纯-moonbit-声明式代码体验">代码体验</a> &nbsp;·&nbsp;
  <a href="#-双模式核心架构">双模式架构</a> &nbsp;·&nbsp;
  <a href="#-ai-agent-协同与-vibe-开发调试">AI Agent 与 Vibe 调试</a> &nbsp;·&nbsp;
  <a href="#-五层包拓扑">包拓扑</a> &nbsp;·&nbsp;
  <a href="#-路线图">路线图</a> &nbsp;·&nbsp;
  <a href="./docs/README.md">SDD 架构文档</a>
</p>

</div>

---

## 🌙 为什么选择 Kaguya？

> **Kaguya（辉夜 / かぐや）** 取意竹取物语，自带 **“月亮（MoonBit）+ 光辉（GPU 渲染）”** 双重意象。

跨平台原生 GUI 框架长期困于“二选一”魔咒：**要么内嵌庞大 VM 换取热重载，要么纯原生编译但每次改样式都要重链接且状态清零**。

MoonBit 天生具备 **Native / JS 双后端** 与目标文件条件编译，加上零 Rust 依赖的高性能原生 V8 绑定 [`unmbt/v8`](https://github.com/unmbt/mbt-v8)（`mbt-v8`），让 Kaguya 构建出一条几乎没有割裂感的闭环架构：

| 核心支柱 | 工程价值 |
| :--- | :--- |
| **⚡ Host / Guest 双模式合一** | **Dev 态**：常驻 Native 引擎托管窗口/GPU/状态，应用 UI 编译为 JS 运行于 `mbt-v8`。<br>**Release 态**：业务代码直接编译为 Native 并经 `bridge_native.mbt` 静态链接——**零 V8、零序列化、零额外包体**。 |
| **🧬 组件级 HMR 且不丢状态** | 状态外置到 Native 宿主的 **Externalized Signal Store**（以 `(ComponentInstancePath, SlotKey, TypeTag)` 索引）。仅对 `BodyHash` 发生变化的组件做局部子树热替换，未变组件的焦点与滚动位置纹丝不动；报错自动回滚并弹 **Error Overlay**，内置 **阈值静默 Context 轮转** 杜绝长会话内存膨胀。 |
| **🚀 `V8Buffer` 共享内存二进制命令流** | 彻底告别逐节点 FFI 与 JSON 编解码。单帧内所有 UI 变更写入共享 `Uint8Array`（`V8Buffer`），帧末仅触发 **一次** `__host_flush(len)`；双端共用纯 MoonBit `ui_protocol` 编解码器，永不漂移。 |
| **🎯 Run-Once $O(\Delta)$ 响应式与 SoA 引擎** | 组件函数只在挂载时执行一次。细粒度 `Signal` / `Memo` / `Effect` 直接驱动 **SoA 扁平 Arena** 与 **位掩码脏树（Dirty Bitmask）**，跳过全部干净子树，稳态帧 **零堆分配**。 |
| **🌊 渲染线程 120Hz 独立弹簧动画** | 视图代码只声明目标样式与弹簧参数（`Transition::spring(...)`）；RK4 物理积分与可打断速度保留完全运行在 Native 渲染线程轨道，**帧间零 JS 回调**。 |
| **🧪 原生 Headless + 虚拟时钟** | 无需打开 OS 窗口即可确定性推进动画时钟、导出节点树快照、脚本化注入点击/键盘事件、验证 HMR 并离屏渲染 **PNG 截图回归**——单测与 AI Agent 自检体验极佳。 |

---

## ✨ 纯 MoonBit 声明式代码体验

无需自定义模板方言，不破坏官方 LSP，也没有 `Some(...)` 样式包装噪音或 Rust 的 `Rc<RefCell<>>` 闭包地狱。借助 MoonBit 原生可选参数 `param? : T`、可组合样式包 `Style::of([...])` 与 `#derive(ToJson, @json.FromJson)` 状态保留，100% 合法 `.mbt` 写出来就已经足够优雅：

```mbt nocheck
///|
/// @component
fn readme_zh_counter(title~ : String = "Counter") -> @ui_dsl.Node {
  let count = @ui_reactive.use_state("count", 0)
  let doubled = @ui_reactive.use_memo(fn() { count.get() * 2 })
  let card = @ui_dsl.Style::of([
    @ui_dsl.gap(12.0),
    @ui_dsl.pad(16.0),
    @ui_dsl.radius(12.0),
    @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
  ])

  @ui_dsl.column(style=card, test_id="readme-counter", children=[
    @ui_dsl.text(title, size=14.0, color=@ui_dsl.theme_text_muted()),
    // 细粒度绑定：count 变化只更新这一个文本节点，绝不重跑组件函数
    @ui_dsl.text_dyn(
      fn() { "\{count.get()} (x2 = \{doubled.get()})" },
      size=28.0,
      weight=@ui_protocol.FontWeight::Bold,
    ),
    @ui_dsl.row(gap=8.0, children=[
      @ui_widgets.button("-1", variant=@ui_widgets.ButtonVariant::Secondary, on_click=fn() {
        count.update(fn(n) { n - 1 })
      }),
      @ui_widgets.button("+1", variant=@ui_widgets.ButtonVariant::Primary, on_click=fn() {
        count.update(fn(n) { n + 1 })
      }),
    ]),
  ])
}
```

> **零样板 HMR 与免编译秒启**：在 **Release 模式**下，`moonc` 直接原样编译上述源码，**不经过任何预处理器**；在 **Dev 模式**下，内置的纯 MoonBit **保留行号 HMR 注入器**会自动包裹 `/// @component`、注入 1:1 源码行号用于 `--trace` 因果追踪，并自动保留 `use_signal`/`use_state` 状态；同时通过 `.github/workflows/release_dev_host.yml` 分发三平台预编译 `kaguya-dev-host`，无需本机 MSVC / C 工具链即可秒启热重载。

---

## 🏛️ 双模式核心架构

```text
╔══════════════════════════════════════════════════════════════════════════════╗
║                        同一份纯 MoonBit 应用源码 (App UI)                      ║
║               (ui_dsl / ui_widgets / ui_reactive / ui_protocol)              ║
╚══════════════════════════════════════╦═══════════════════════════════════════╝
                                       │
              ┌────────────────────────┴────────────────────────┐
              │                                                 │
              ▼                                                 ▼
┌───────────────────────────┐                     ┌───────────────────────────┐
│     Release 模式（原生）    │                     │    Dev 模式（JS 热重载）   │
│ moon build --target native│                     │  moon build --target js   │
└─────────────┬─────────────┘                     └─────────────┬─────────────┘
              │                                                 │
              ▼                                                 ▼
┌───────────────────────────┐                     ┌───────────────────────────┐
│     bridge_native.mbt     │                     │       bridge_js.mbt       │
│  直接内联函数调用           │                     │  紧凑小端序二进制指令      │
│  零 V8 · 零序列化          │                     │  → 共享 V8Buffer (4 MiB)  │
└─────────────┬─────────────┘                     └─────────────┬─────────────┘
              │                                                 │ 帧末单次 __host_flush(len)
              │                                                 ▼
              │                                   ┌───────────────────────────┐
              │                                   │   dev_host_v8 (mbt-v8)    │
              │                                   │ • Externalized SignalStore│
              │                                   │ • BodyHash 局部子树替换    │
              │                                   │ • Error Overlay / 内存守卫 │
              │                                   └─────────────┬─────────────┘
              │                                                 │ 线性批量解码
              └────────────────────────┬────────────────────────┘
                                       ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│                       engine_core（常驻 Native 引擎宿主）                      │
│  • SoA 扁平 NodeArena & 位掩码脏剪枝      • Flexbox / Grid 布局引擎            │
│  • 系统原生文本 (Core Text / DirectWrite / Pango)   • 120Hz 物理弹簧轨道       │
│  • 可插拔 2D / GPU 后端                   • Headless 运行器 + 确定性虚拟时钟   │
└──────────────────────────────────────────────────────────────────────────────┘
```

---

## 🧩 各家基因精华提取

Kaguya 不做大杂烩，只吸收每个参考框架在工程上被验证过最能打的那一层：

| 参考对象 | 吸收的核心设计 | 明确舍弃的包袱 |
| :--- | :--- | :--- |
| **MyGo（`ui` 1.0）** | Run-once 视图函数、细粒度 Signal、位掩码脏标记（$O(\Delta)$ 帧开销）、按需链接低体积 | 缺乏命名/默认参数导致的冗长链式调用 |
| **Rune（`anomalyco/rune`）** | 动画脱离视图代码（渲染线程 120Hz 弹簧轨道）、SoA 扁平 Arena（稳态帧零分配）、原生 Headless + 虚拟时钟 | Rust 借用检查器闭包样板（`Rc<RefCell<>>` / `clone!`） |
| **Flutter** | 三层树分离（声明配置 / 保留元素与状态 / 布局渲染节点）与“替换构建逻辑、保留节点状态”的热重载心智 | 生产二进制强制携带完整 VM 运行时 |
| **Vue & React** | Vue 细粒度依赖追踪 + React 函数式组合、单向数据流与 Fast Refresh 错误边界 / 局部降级 | 全树 VDOM Diff 与必选自定义模板编译器 |
| **MoonBit** | Native / JS 原生双后端、目标文件条件编译、命名默认值、ADT 枚举与无负担闭包 | — |

---

## 🤖 AI Agent 协同与 Vibe 开发调试

Kaguya 从底层架构就面向 **AI-Native 工作流** 设计——既让 Coding Agent 在开发期低 Token、确定性地完成 **Vibe Coding 改码 → 自检 → 排错闭环**，也让发布版原生应用可按需安全接入外部 Agent 生态。

### 1. 当前已开箱即用的能力（Phase 0–3 已落地）

AI Agent 无需盲点屏幕坐标或反复手动重编译，可以直接依托引擎底座完成高频验证：

- **100% 合法 `.mbt` + 全目标强校验**：没有专有模板编译器，官方 MoonBit LSP 与 `moon check --deny-warn --target all` 可在毫秒级精准拦住类型与双端污染问题；配合纯 `.mbtx` 脚本，Agent 无需拼装脆弱的外部构建胶水。
- **无头确定性自检（`HeadlessApp` + 虚拟时钟）**：无需打开 OS 窗口即可脚本化注入 `click_by_id`、`type_text`、`ime_preedit`/`ime_commit`、`press_key`、`scroll`，用 `advance()`/`settle()` 确定性收敛弹簧动画，直接导出语义树（`a11y_tree()` / `diff_a11y_trees()`）、派发 `A11yAction`，并在需要视觉确认时用 `render_png_bytes()` + `diff_framebuffer()` 做像素级回归比对。
- **一键 GPU + V8 15.9 细粒度热重载**：执行 `moonx scripts/kaguya_dev.mbtx`，Agent 每次保存 `.mbt` 后自动完成影子注入 + 增量编译 JS + V8 局部子树热换并保留 `HostStateStore` 状态；若改错代码，自动原子回滚并展示 Error Overlay，绝不拖垮宿主。
- **内置 Dev Inspector 与真机抓图**：运行中按 `F12` 呼出检查器（`Alt+Click` 节点拾取、四层盒模型、脏位热力图、`snapshot_reactive_graph().to_dot()` 导出 Signal 依赖图），并可通过 `--capture-png <out.png>` / `--parity-check` 直接回读 GPU/CPU 渲染帧进行视觉核验。

```bash
# AI Agent 标准快速验证闭环（全目标静态校验 + 双端单测 + 独立 V8 Dev 宿主校验）
moon fmt --check && moon check --deny-warn --target all
moon test --target native -v && moon test --target js -v
cd packages/dev_host_v8 && moon check --deny-warn --target native . && moon test --target native -v .
```

### 2. AI-Native 开发与操控双闭环（Phase 4 & Phase 9 已全面闭环）

为了绕开碎片化且权限受限的 OS 辅助功能 API（macOS AX / Windows UIA / Linux AT-SPI）以及重型 Web 协议，**Phase 4 & Phase 9**（[ADR-008](./docs/decisions/008-agent-native-automation-and-optional-ui-mcp.md)、[ADR-012](./docs/decisions/012-monotonic-semantic-refs-scoped-mcp-and-agent-security.md)）直接在 `SetSemantics` / `A11yTreeSnapshot` / `HostStateStore` 底座上落地了完整的 **Build Loop + Operate Loop**：

- **Build Loop（Dev IPC、统一 Dev MCP Server 与 `kaguya_ctl` CLI）**：
  - **无头批处理（`cmd/kaguya_headless`）与假桌面桩**：支持 `--tree` / `--snap` / `--strip` / `--script`，并在 `HeadlessApp::desktop_mocks()` 内置可编程 Mock 剪贴板、文件对话框队列、通知/外链捕获与多窗口焦点切换。
  - **统一 Dev MCP Server 与低 Token `kaguya_ctl`**（`packages/dev_host_v8`）：运行 `kaguya_ctl mcp-stdio` 即可将统一 Dev MCP Server 接入 Claude / Cursor / Antigravity；所有本机 IPC（`.unmbt/kaguya/`，**Release 零链接**）强制校验 CSPRNG 分级会话令牌，具备 **单调持久化 `@eN` + 墓碑 `STALE_REF`**、2 空格树层级缩进、`secret=true` `[redacted]` 脱敏与 Post-Settle 回执（`diff` + Live Region 播报 + `pending_tasks`）：

```bash
kaguya_ctl list                                       # 发现运行中的 kaguya_dev 实例
kaguya_ctl snapshot -i                                # 单调 @eN 层级树（含虚拟列表 window/total 元数据）
kaguya_ctl fill @e1 "测试中文" --ime --settle         # IME 输入 + idle 收敛 + 增量 Diff & Live Region 回执
kaguya_ctl press @e2 --settle                         # 点击按钮（destructive=true 触发两阶段 confirm_token）
kaguya_ctl diagnostics                                # 编译错误、HMR 状态、ErrorOverlay 与 UntrackedRead 告警
kaguya_ctl audit                                      # 自动检出文本裁剪、0px 坍缩、浮层遮挡与 WCAG 对比度问题
kaguya_ctl trace --limit 10                           # 源码行号级重绘因果链 (file.mbt:line -> effects -> layout)
kaguya_ctl strip anim.png --deltas 0,32,64,128        # 虚拟时钟动画关键帧长条图 PNG
kaguya_ctl export-wbtest --name flow                  # 导出探索会话为可编译 *_wbtest.mbt 回归测试
kaguya_ctl mcp-stdio                                  # 通过 stdio 暴露统一 Dev MCP Server
```

- **Operate Loop（发布版可选 `packages/ui_mcp` + `packages/ui_mcp/native`，可运行于 [`cmd/kaguya_studio`](./cmd/kaguya_studio/main.mbt)）**：
  - **单二进制双角色与 CSPRNG 分级令牌**：同一 Release 二进制可作为桌面 GUI 或 `--mcp-stdio` 薄代理运行，受控于 `0600`/DACL 注册表中的 `readonly_token` / `control_token` 握手鉴权。
  - **按组件 `ReactiveScope` 动态注册与高危护栏**：`use_mcp_tool` / `use_mcp_resource` 随页面/弹窗挂载自动暴露、随 `on_cleanup` 自动注销并广播 `notifications/tools/list_changed`；高危 Tier 1 工具与 `button(..., destructive=true)` 强制两阶段 `CONFIRM_REQUIRED` + 一次性 `confirm_token`（含 UI 高亮）。
  - **虚拟列表屏外可达性**：`virtual_list` 输出 `window=start..end total=N can_scroll_y=true`，支持 `scroll_to_index`、`scroll_page` 与 `on_agent_query`。
  - **文档与 Skill CI 门禁**：[AGENTS.md](./AGENTS.md) 与 [skills/kaguya/SKILL.md](./skills/kaguya/SKILL.md)（与 `kaguya_ctl skill` 同源）由 CI `moonx scripts/check_docs_sync.mbtx` 持续校验防漂移。

```moonbit
// 完整可运行示例：cmd/kaguya_studio/main.mbt（实验室 -> MCP Agent Todo 演练场）
// 1) 正常启动 GUI：moon run --target native cmd/kaguya_studio -- --route /labs/mcp-todo
// 2) MCP 薄代理（直连活体 GUI 或 --headless）：moon run --target native cmd/kaguya_studio -- --mcp-stdio
let mcp = @ui_mcp.Server::new(app_id="kaguya-todo", name="kaguya-todo", version="0.1.0")
if @ui_mcp_native.maybe_run_stdio_proxy(mcp) {
  return
}
let items = @kaguya.use_signal(initial_todos())
mcp.tool("add_todo", description="添加待办", schema=..., (args) => {
  items.update(fn(list) { push_todo(list, args.require_string("title")) })
  @ui_mcp.text("Added")
})
mcp.resource("todo://list", description="当前待办", fn() { encode_todos(items.peek()) })
let _ = mcp.watch_resource("todo://list", fn() { ignore(items.get()) })
mcp.enable_ui_tools(mode=@ui_mcp.UiToolMode::ReadOnly)
@ui_mcp_native.run_window_with_mcp(app=fn() { todo_view(items) }, mcp~)
```

---

## 📦 五层包拓扑

严格的单向五层包边界保证双端业务包保持 100% 纯 MoonBit，且 Release 构建彻底剥离 `unmbt/v8`：

| 层级 | 包路径 | 编译目标 | 核心职责 |
| :---: | :--- | :--- | :--- |
| **L1** | `packages/ui_reactive` | `native` + `js` | `Signal[T]`、`Memo[T]`、`Effect`、无 Glitch 批量调度器、`ReactiveScope`、`store_native.mbt` / `store_js.mbt` |
| **L2** | `packages/ui_protocol` | `native` + `js` | 单源 `Opcode`、样式/布局枚举、小端序二进制 Command Buffer 编解码器、事件帧与 `bridge_native.mbt` / `bridge_js.mbt` |
| **L3** | `packages/ui_dsl` & `packages/ui_widgets` | `native` + `js` | 声明式原语（`column`、`row`、`grid`、`group`、`text`、`text_dyn`、`show`、`for_each`、`component`、`with_semantics`）、主题 Token 与标准组件（`button`、`text_input`、`text_area`、`scroll_view`、`virtual_list`） |
| **L4** | `packages/engine_core` & `packages/platform_window` | 仅 `native` | SoA `NodeArena`、位掩码脏更新与紧约束重排边界、Flexbox/Grid、原生文本与 IME、120Hz 弹簧轨道、Uber-Quad GPU 2D（DXGI Flip Model / GLX / Metal）+ 多线程 64×64 Tile CPU 软光栅回退（`DIBSection` / MIT-SHM）、无障碍语义树、Dev Inspector、**`HeadlessApp` + 虚拟时钟** |
| **L5** | `packages/dev_host_v8` & `packages/hmr_injector` | 仅 `native`（仅 Dev） | 保留行号 HMR 注入器、`ShadowHmrProject`、`mbt-v8` `V8Buffer` 桥接、`HostStateStore` + 状态解码快照、子树热替换、Error Overlay、静默 Context 轮转、`DevAutomationServer` JSONL IPC、`RewindBuffer` 与 `kaguya_ctl` CLI |
| **可选** | `packages/local_ipc`、`packages/ui_mcp` & `packages/ui_mcp/native` | `native` + `js`（契约）/ 仅 `native`（IPC） | 发布版 Agent-Native MCP 运行时与 `.unmbt/kaguya/` 本机 IPC：单二进制 `--mcp-stdio` 薄代理、多账号消歧（`AMBIGUOUS_INSTANCE`）、Tier 1 直连 `Signal` 业务 Tool/Resource（`Effect` 推送）与默认关闭的 Tier 2 UI 操控（**未引入 0 字节增幅、零 V8 依赖**） |
| **可选** | `packages/ui_svg` & `packages/ui_lottie` | `native` + `js` + `wasm` | 纯 MoonBit 零 C 依赖矢量生态（**未引入 0 字节增幅**）：Iconify 静态图标（`currentColor` 主题零重排、稳态 0 GPU 上传）、`line-md` SMIL 动态描边/旋转 120Hz 渲染线程动画、Lottie JSON 播放器（Trim Path + 贝塞尔关键帧 + 进度拖拽）与声明式自绘矢量 `canvas(...)` |
| **可选** | `packages/platform_shell` & `packages/platform_shell/native` | `native` + `js` + `wasm`（契约）/ 仅 `native` | 独立可选桌面外壳套件（**未引入 0B 增幅**、零额外链接库）：原生菜单、系统托盘、文件对话框、系统通知、全局快捷键、纯 MoonBit SHA-256 签名更新器与 CI 用 `MockShellBackend` |
| **可选** | `packages/ui_webview` & `packages/ui_webview/native` | `native` + `js` + `wasm`（契约）/ 仅 `native` | 独立可选按需懒加载混合 WebView（**未引入 0B 增幅**、零冷启动税）：首次挂载 `webview(...)` 才动态探测加载 WebView2 / WKWebView / WebKitGTK，配套无头 CI `MockWebViewBackend` |

---

## 🗺️ 路线图

Kaguya 遵循强门禁 **SDD** 节奏，先攻克最具差异化的双模式 HMR 与 $O(\Delta)$ 引擎闭环，再推进生态与 Agent-Native 能力：

| 阶段 | 里程碑 | 核心目标与硬性验收门禁 | 状态 |
| :---: | :--- | :--- | :---: |
| **Phase 0** | **骨架与单源协议底座** | 五层包拓扑、`ui_protocol` 往返与畸形帧测试、`mbt-v8` `V8Buffer` 冒烟通路、最小 `HeadlessApp` 树导出 | 🟢 `Done` |
| **Phase 1** | **核心闭环（HMR + 原生 AOT）** | `ui_reactive` + `ui_dsl`、SoA Arena + Dirty Bitmask、Flexbox + 2D 软件光栅与 PNG 导出、`dev_host_v8` 状态保留子树热更 + Error Overlay + **200 次热更 Context 轮转与 Release 零 V8 门禁** | 🟢 `Done` |
| **Phase 2 & 2.5** | **GPU 2D、原生文本与零样板 HMR** | 完整 Flexbox/2D Grid、120Hz RK4 弹簧（**动画期间 JS 回调 = 0**）、Windows（D3D11/GL3.3/GDI + ClearType/IMM32）与 Linux（GLX/EGL/X11 + Fontconfig/FreeType2/XIM）GPU 2D + **GPU/CPU 零差异回读 PNG**、保留行号 HMR 注入器（`/// @component`）+ 一键 `scripts/kaguya_dev.mbtx`、Linux ASan/LSan 0 泄漏 | 🟢 `Done (Win + Linux)` |
| **Phase 3** | **$O(\Delta)$ 硬化、组件生态、A11y 与 Inspector** | `NodeKind::Group`、`NODE_FLAG_TIGHT`（**3,000 行单点变更仅重排 2 节点**）、解析 `erf` 阴影 + `ImageRGBA` + HiDPI 双边界对齐、HMR Epoch 围栏 + 信号初始值感知热重置、`virtual_list`（10 万行 `< 80` 挂载节点）、完整 `text_input`/`text_area`、Dev Inspector（`F12`）、`SetSemantics` 无障碍树与 UIA/AT-SPI 桥接 | 🟢 `Done` |
| **Phase 4A** | **Agent-Native 自动化与 `kaguya ctl`** | 统一 `AutomationDispatcher`（`act`/`input`/`idle`）、Rune 范式无头批处理（`cmd/kaguya_headless`：`--tree`/`--snap`/`--strip`/`--script`）、MyGo 范式 Dev 本机 JSONL IPC（`.unmbt/kaguya/` Named Pipe/UDS + `state`/`errors`/`hmr_wait`/`rewind`）与低 Token `kaguya_ctl` CLI（`list`、`use`、`snapshot -i`、`@eN`、`--settle` 增量 Diff、`skill`） | 🟢 `Done` |
| **Phase 4B** | **发布版 `ui_mcp` 运行时与跨线程唤醒** | `NativeWindow::wake()`（空闲 0% CPU + GC 安全纯 C 字节队列）与 `run_window`、独立可选 `packages/ui_mcp` + `packages/ui_mcp/native` 单二进制 `--mcp-stdio` 薄代理 ↔ 活体 GUI IPC、多账号消歧（`AMBIGUOUS_INSTANCE` + `kaguya_list_instances`/`kaguya_select_instance`）、Tier 1 直连 `Signal` 业务 Tool/Resource + `Effect` 推送、默认关闭的 Tier 2 通用 UI Tools、Dev V8 Guest 业务 Tool 桥接 | 🟢 `Done` |
| **Phase 5 & 5.5** | **浮层分层、OS 跟随主题、核心组件与全 120Hz 动效** | `PositionMode::{Relative, Absolute, Fixed}` + 全局 `z_index` 分层绘制/命中拦截、OS 主题自动探测与实时跟随（`ThemePreference::System` + Win32 深色标题栏）、$O(\Delta)$ 主题色 120Hz 平滑渐变（`nodes_laid_out == 0` / `texts_shaped == 0`）、指针捕获滑块流畅拖拽、全套双端桌面组件（含下拉/弹窗/折叠面板/标签页 120Hz 进场动效）与 `cmd/kaguya_studio` | 🟢 `Done` |
| **Phase 6A & 6B** | **可选 `ui_svg`（Iconify / `line-md`）、`ui_lottie` 与 `canvas`** | 独立可选纯 MoonBit SVG 矢量引擎（Iconify 20w+ 图标 + `currentColor` 零重排变色 + `line-md` SMIL `stroke-dashoffset` 120Hz 渲染线程动画与原地 GPU 图集覆盖）、复用同源矢量内核的 `packages/ui_lottie` JSON 播放器（Trim Path / 贝塞尔关键帧 / 进度拖拽）与 `NodeKind::Custom` 声明式矢量 `canvas(...)`（按需链接 0 体积污染） | 🟢 `Done` |
| **Phase 7A / 7B / 7C** | **引擎硬化、现代文本/局部重绘、百万行列表与 macOS Metal** | `for_each` 稳定键 LIS + 全量 Context 快照、`V8Buffer` 分段事务 + 256 KiB 事件、单调 `@eN` + `[redacted]`、CPU/GPU 分架 LRU、DirectWrite/HarfBuzz/CoreText + 彩色 Emoji、GPU 交换链脏矩形 `Ages`、解析解弹簧、百万行 `Double` 虚拟列表、macOS 原生 Cocoa/`CAMetalLayer` 后端与静止零唤醒休眠 | 🟢 `Done (Win + Linux + macOS)` |
| **Phase 8** | **零噪音 DX、`--trace`、`--preview` 与可选桌面外壳** | 原生 `param? : T`（`Some(...)` 清零）、可组合 `Style::of([...])` / `.merge`（0 额外 `Effect`）、`#derive(ToJson, @json.FromJson)` + `use_state`、`--trace` 源码行号级因果追踪、Dev Inspector 实时微调导出（`Alt+C`）、`--preview <pkg>:<fn>`、可选 `packages/platform_shell` 与 Windows UIA / `accesskit_c` 原生 A11y 提供者桥 | 🟢 `Done` |
| **Phase 9** | **AI-Native 双闭环正式版、安全护栏与 `ui_webview`** | Kaguya 专属 `AGENTS.md` + `skills/kaguya/SKILL.md` + CI `check_docs_sync.mbtx` 代码块编译门禁、统一 Dev MCP Server（`dev_get_diagnostics` / `dev_audit_layout` / `dev_trace_reactivity` / `dev_capture_strip` / `dev_export_wbtest`，`kaguya_ctl mcp-stdio`）、`HeadlessDesktopMocks`、`ReactiveScope` 作用域 `use_mcp_tool` + `list_changed`、`virtual_list` 屏外 `on_agent_query`、Post-Settle Live Region 回执、两阶段 `destructive=true` `confirm_token`、CSPRNG 分级 IPC 令牌与可选懒加载 `packages/ui_webview` | 🟢 `Done` |

---

## 📚 架构设计与 SDD 文档索引

全部架构设计、二进制协议规范、公开 API 契约与架构决策记录（ADR）均沉淀于 [`docs/`](./docs/README.md)：

| 文档路径 | 内容概览 |
| :--- | :--- |
| [**`docs/README.md`**](./docs/README.md) | SDD 文档导航、推荐阅读顺序、平台支持矩阵与工具链基线 |
| [**`docs/sdd.md`**](./docs/sdd.md) | SDD 规约、`REQ-KGY-*` 需求追踪链路、六条不可变红线与 AI 协同守则 |
| [**`docs/architecture/system-overview.md`**](./docs/architecture/system-overview.md) | 框架基因取舍、Host/Guest 双模式拓扑、三层树映射与五层包边界 |
| [**`docs/architecture/hmr-and-v8-bridge.md`**](./docs/architecture/hmr-and-v8-bridge.md) | `V8Buffer` 批量命令流、宿主外置状态库、局部子树热替换与 V8 Context 静默回收 |
| [**`docs/architecture/retained-engine-and-rendering.md`**](./docs/architecture/retained-engine-and-rendering.md) | Run-once 响应式、SoA 扁平 Arena、位掩码脏更新、120Hz 弹簧轨道与 Headless 虚拟时钟 |
| [**`docs/architecture/syntax-and-hmr-injector.md`**](./docs/architecture/syntax-and-hmr-injector.md) | 纯 `.mbt` vs 自定义 DSL 权衡、方案 B→A→C 演进与保留行号 HMR 注入器 |
| [**`docs/spec/requirements.md`**](./docs/spec/requirements.md) | 显式 Non-Goals 与全量 `REQ-KGY-*` 需求规格及验收追踪矩阵 |
| [**`docs/spec/protocol-and-bridge-contract.md`**](./docs/spec/protocol-and-bridge-contract.md) | 二进制 Command Buffer 线协议、Opcode 清单、反向事件帧与双端 Bridge 契约 |
| [**`docs/spec/moonbit-api-contract.md`**](./docs/spec/moonbit-api-contract.md) | `ui_reactive`、`ui_dsl`、`ui_widgets` 与 `HeadlessApp` 公开 MoonBit API 契约 |
| [**`docs/spec/roadmap-and-acceptance.md`**](./docs/spec/roadmap-and-acceptance.md) | Phase 0 ~ Phase 9 交付切片、Agent/MCP 门禁、macOS Metal、SVG/Lottie/Canvas 与 ASan / Headless 验收门禁 |
| [**`docs/benchmarks.md`**](./docs/benchmarks.md) | `cmd/bench` GPU 与多线程 Tile CPU 性能基准用法及 1080p/2K/4K 实测基线 |
| [**`docs/decisions/README.md`**](./docs/decisions/README.md) | 架构决策记录（**ADR-001 ~ ADR-014**） |

---

## 📄 开源协议

本项目基于 [MIT License](./LICENSE) 协议开源。

<div align="center">
  <sub>由 <strong>unmbt</strong> 为 <strong>MoonBit</strong> 生态打造 · 开发期热重载引擎由 <a href="https://github.com/unmbt/mbt-v8"><code>unmbt/v8</code></a> 驱动</sub>
</div>
