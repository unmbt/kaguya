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
  <a href="./docs/README.md"><img src="https://img.shields.io/badge/状态-Phase%200--6%20已闭环-10B981?style=flat-square" alt="状态: Phase 0-6 已闭环" /></a>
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

无需自定义模板方言，不破坏官方 LSP，也没有 Rust 的 `Rc<RefCell<>>` / `clone!` 闭包地狱。借助 MoonBit 原生的**命名参数 + 可选默认值 + ADT 枚举 + 尾随数组**，100% 合法 `.mbt` 写出来就已经足够优雅：

```moonbit
/// @component
pub fn counter(title~ : String = "Counter") -> Node {
  let count = use_signal(0)
  let doubled = use_memo(fn() { count.get() * 2 })

  column(
    gap=12.0,
    padding=Edge::all(16.0),
    align=Center,
    children=[
      text(title, size=14.0, color=Theme::text_muted()),
      // 细粒度绑定：count 变化只更新这一个文本节点，绝不重跑 counter()
      text_dyn(
        fn() { "\{count.get()} (x2 = \{doubled.get()})" },
        size=32.0,
        weight=Bold,
      ),
      row(gap=8.0, children=[
        button(
          label="-1",
          variant=Secondary,
          on_click=fn() { count.update(fn(n) { n - 1 }) },
        ),
        button(
          label="+1",
          variant=Primary,
          on_click=fn() { count.update(fn(n) { n + 1 }) },
        ),
      ]),
    ],
  )
}
```

> **零样板 HMR 的秘密**：在 **Release 模式** 下，`moonc` 直接原样编译上述源码，**不经过任何预处理器**；仅在 **Dev 模式** 下，内置的纯 MoonBit **保留行号 HMR 注入器** 会在临时构建副本中为 `/// @component` 自动包裹 `hmr_boundary` 并将 `use_signal(...)` 改写为 `use_signal_keyed("count#0", ...)`——报错行号 1:1 精确对齐，官方 LSP 100% 满血工作。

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

### 2. Agent-Native 自动化与可选 `ui_mcp`（Phase 4 已落地）

为了绕开碎片化且权限受限的 OS 辅助功能 API（macOS AX / Windows UIA / Linux AT-SPI）以及重型 Web 协议，**Phase 4**（[ADR-008](./docs/decisions/008-agent-native-automation-and-optional-ui-mcp.md)）直接在 `SetSemantics` / `A11yTreeSnapshot` / `HostStateStore` 底座上落地了两条一等公民工作流：

- **开发/Vibe 调试闭环（`Phase 4A` — 融合 Rune + MyGo 范式）**：
  - **无头确定性批处理（`cmd/kaguya_headless`）**：基于 `HeadlessApp` 提供 `--tree`、`--snap <out.png>`、`--strip <out.png>`（把交互/弹簧动画多个虚拟时间点横向拼成关键帧长条图，让多模态 Agent 一次看懂过渡）与 `--script <steps.json>`。
  - **运行中进程本机 IPC + 低 Token `kaguya_ctl` CLI（`packages/dev_host_v8/cmd/kaguya_ctl`）**：`kaguya_dev` 挂载仅当前用户可访问的 JSONL IPC（统一收纳于 `.unmbt/kaguya/` 命名空间：Linux/macOS 用 UDS `0700/0600`，Windows 用 Named Pipe `PIPE_REJECT_REMOTE_CLIENTS`，**绝不链接进 Release 产物**），把 90% 的日常交互压缩为极省上下文的语义树与 `+ / - / / / =` 增量 Diff，仅在最终验收时才截取 PNG：

```bash
kaguya_ctl list                                  # 发现运行中的 kaguya_dev 实例 (PID / instance_id / cwd)
kaguya_ctl snapshot -i                           # 紧凑交互树: @e1 [TextInput] "" key=todo-input
kaguya_ctl fill @e1 "测试中文" --ime --settle    # 自动走 IME/TextInput，等 idle 后只返回 + / - / = Diff
kaguya_ctl press @e2 --settle                    # 点击按钮（@eN 绑定代际 NodeId，失效即报 stale）
kaguya_ctl state --component TodoApp             # 直接检视 HostStateStore 实时 Signal 值与依赖图
kaguya_ctl errors                                # 精准获取 HMR 编译诊断或 ErrorOverlay 报错自修复
kaguya_ctl screenshot /tmp/check.png             # 仅在需要视觉验收/排错时截图给多模态模型
```

- **发布版 Agent-Native 应用框架（`Phase 4B` — 独立可选 `packages/ui_mcp` + `packages/ui_mcp/native`，完整可运行示例见 [`cmd/mcp_todo_window`](./cmd/mcp_todo_window/main.mbt)）**：
  - **单二进制双角色**：同一个发布版 Native 可执行文件既可作为正常桌面 GUI 启动，也能以 `mcp_todo_window --mcp-stdio` 薄代理模式启动（零窗口、零 GPU、零 `stdout` 污染），通过本机 IPC 连接桌面上正在运行的 GUI 实例（也支持 `--mcp-stdio --headless` 无头模式）——多个 Agent 共享同一活体窗口，不重复弹窗、代理断开不杀 GUI，多账号多开通过 `--instance` 或 `kaguya_list_instances`/`kaguya_select_instance` 确定性消歧，且借助跨线程 `NativeWindow::wake()` 保持主线程空闲 0% CPU 与 MoonBit GC 单线程安全。
  - **两层能力模型**：**Tier 1** 业务 Tools & Resources 在主线程直连 `Signal[T]`（自动 $O(\Delta)$ 局部刷新并可由 `Effect` 推送 `notifications/resources/updated` 实现人机双向同步）；**Tier 2** 通用 UI 操控 Tools（`ui_snapshot` / `ui_act` / `ui_screenshot`）在发布版**默认关闭**，需显式开启 `ReadOnly` 或 `Full`。
  - **按需链接零污染**：不引入 `@ui_mcp` 的普通发布应用 DCE 体积增量为 **0 字节**；引入后依然保持 **零 V8 依赖**。

```moonbit
// 完整可运行示例：cmd/mcp_todo_window/main.mbt
// 1) 正常启动 GUI：moon run --target native cmd/mcp_todo_window -- --instance work
// 2) MCP 薄代理（直连活体 GUI 或 --headless）：moon run --target native cmd/mcp_todo_window -- --mcp-stdio --instance work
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
| **L4** | `packages/engine_core` & `packages/platform_window` | 仅 `native` | SoA `NodeArena`、位掩码脏更新与紧约束重排边界、Flexbox/Grid、原生文本与 IME、120Hz 弹簧轨道、Uber-Quad GPU 2D + CPU 回退、无障碍语义树、Dev Inspector、**`HeadlessApp` + 虚拟时钟** |
| **L5** | `packages/dev_host_v8` & `packages/hmr_injector` | 仅 `native`（仅 Dev） | 保留行号 HMR 注入器、`ShadowHmrProject`、`mbt-v8` `V8Buffer` 桥接、`HostStateStore` + 状态解码快照、子树热替换、Error Overlay、静默 Context 轮转、`DevAutomationServer` JSONL IPC、`RewindBuffer` 与 `kaguya_ctl` CLI |
| **可选** | `packages/local_ipc`、`packages/ui_mcp` & `packages/ui_mcp/native` | `native` + `js`（契约）/ 仅 `native`（IPC） | 发布版 Agent-Native MCP 运行时与 `.unmbt/kaguya/` 本机 IPC：单二进制 `--mcp-stdio` 薄代理、多账号消歧（`AMBIGUOUS_INSTANCE`）、Tier 1 直连 `Signal` 业务 Tool/Resource（`Effect` 推送）与默认关闭的 Tier 2 UI 操控（**未引入 0 字节增幅、零 V8 依赖**） |
| **可选** | `packages/ui_svg` & `packages/ui_lottie` | `native` + `js` + `wasm` | 纯 MoonBit 零 C 依赖矢量生态（**未引入 0 字节增幅**）：Iconify 静态图标（`currentColor` 主题零重排、稳态 0 GPU 上传）、`line-md` SMIL 动态描边/旋转 120Hz 渲染线程动画、Lottie JSON 播放器（Trim Path + 贝塞尔关键帧 + 进度拖拽）与声明式自绘矢量 `canvas(...)` |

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
| **Phase 5 & 5.5** | **浮层分层、OS 跟随主题、核心组件与全 120Hz 动效** | `PositionMode::{Relative, Absolute, Fixed}` + 全局 `z_index` 分层绘制/命中拦截、OS 主题自动探测与实时跟随（`ThemePreference::System` + Win32 深色标题栏）、$O(\Delta)$ 主题色 120Hz 平滑渐变（`nodes_laid_out == 0` / `texts_shaped == 0`）、指针捕获滑块流畅拖拽、全套双端桌面组件（含下拉/弹窗/折叠面板/标签页 120Hz 进场动效）与 `cmd/showcase_window` | 🟢 `Done` |
| **Phase 6A & 6B** | **可选 `ui_svg`（Iconify / `line-md`）、`ui_lottie` 与 `canvas`** | 独立可选纯 MoonBit SVG 矢量引擎（Iconify 20w+ 图标 + `currentColor` 零重排变色 + `line-md` SMIL `stroke-dashoffset` 120Hz 渲染线程动画与原地 GPU 图集覆盖）、复用同源矢量内核的 `packages/ui_lottie` JSON 播放器（Trim Path / 贝塞尔关键帧 / 进度拖拽）与 `NodeKind::Custom` 声明式矢量 `canvas(...)`（按需链接 0 体积污染） | 🟢 `Done` |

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
| [**`docs/spec/roadmap-and-acceptance.md`**](./docs/spec/roadmap-and-acceptance.md) | Phase 0 ~ Phase 6 交付切片、Agent/MCP 门禁、SVG/Lottie/Canvas 与 ASan / Headless 验收门禁 |
| [**`docs/decisions/README.md`**](./docs/decisions/README.md) | 架构决策记录（**ADR-001 ~ ADR-010**） |

---

## 📄 开源协议

本项目基于 [MIT License](./LICENSE) 协议开源。

<div align="center">
  <sub>由 <strong>unmbt</strong> 为 <strong>MoonBit</strong> 生态打造 · 开发期热重载引擎由 <a href="https://github.com/unmbt/mbt-v8"><code>unmbt/v8</code></a> 驱动</sub>
</div>
