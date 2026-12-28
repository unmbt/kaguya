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
  <a href="./docs/README.md"><img src="https://img.shields.io/badge/状态-Spec%20Ready-F59E0B?style=flat-square" alt="状态: Spec Ready" /></a>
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

## 📦 五层包拓扑

严格的单向五层包边界保证双端业务包保持 100% 纯 MoonBit，且 Release 构建彻底剥离 `unmbt/v8`：

| 层级 | 包路径 | 编译目标 | 核心职责 |
| :---: | :--- | :--- | :--- |
| **L1** | `packages/ui_reactive` | `native` + `js` | `Signal[T]`、`Memo[T]`、`Effect`、无 Glitch 批量调度器、`ReactiveScope`、`store_native.mbt` / `store_js.mbt` |
| **L2** | `packages/ui_protocol` | `native` + `js` | 单源 `Opcode`、样式/布局枚举、小端序二进制 Command Buffer 编解码器、事件帧与 `bridge_native.mbt` / `bridge_js.mbt` |
| **L3** | `packages/ui_dsl` & `packages/ui_widgets` | `native` + `js` | 声明式原语（`column`、`row`、`text`、`text_dyn`、`show`、`for_each`、`component`）、主题 Token 与标准组件（`button`、`text_input`、`scroll_view`） |
| **L4** | `packages/engine_core` | 仅 `native` | SoA `NodeArena`、位掩码脏更新、Flexbox/Grid 布局、系统原生文本与 IME、120Hz 弹簧轨道、2D/GPU 绘制、**`HeadlessApp` + 虚拟时钟** |
| **L5** | `packages/dev_host_v8` | 仅 `native`（仅 Dev） | 文件监听、Dev-only 保留行号 HMR 注入器、`mbt-v8` `V8Buffer` 桥接、`HostStateStore`、子树热替换、Error Overlay 与静默 Context 轮转 |

---

## 🗺️ 路线图

Kaguya 遵循强门禁 **SDD** 节奏，先攻克最具差异化的双模式 HMR 闭环，再打磨渲染、DX 与生态：

| 阶段 | 里程碑 | 核心目标与硬性验收门禁 | 状态 |
| :---: | :--- | :--- | :---: |
| **Phase 0** | **骨架与单源协议底座** | 五层包拓扑、`ui_protocol` 往返与畸形帧测试、`mbt-v8` `V8Buffer` 冒烟通路、最小 `HeadlessApp` 树导出 | 🟢 `Done` |
| **Phase 1** | **核心闭环（HMR + 原生 AOT）** | `ui_reactive` + `ui_dsl`（`show`/`for_each`/`component`）、SoA Arena + Dirty Bitmask、Flexbox + 2D 软件光栅与 PNG 导出、`dev_host_v8` 状态保留子树热更 + Error Overlay + **200 次热更 Context 轮转与双模式像素一致性门禁** | 🟢 `Done (Headless + V8 HMR)` |
| **Phase 2** | **渲染打磨与零样板 DX** | 桌面原生 GPU 窗口后端、完整 Flexbox/Grid、三平台原生文本（Core Text / DirectWrite / Pango+HarfBuzz）与 IME、渲染线程 120Hz RK4 弹簧（**动画期间 JS 回调 = 0**）、**方案 A Dev-only 保留行号 HMR 注入器** | ⚪ `Next` |
| **Phase 3** | **组件生态与开发者工具** | `virtual_list`（10 万行 120fps）、富文本/多行输入、无障碍（A11y）树、实时 Dev Inspector、按需评估可选 `.mui` SFC 薄层前端 | ⚪ `Planned` |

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
| [**`docs/spec/roadmap-and-acceptance.md`**](./docs/spec/roadmap-and-acceptance.md) | Phase 0 ~ Phase 3 交付切片、延迟/零分配指标与 ASan / Headless 验收门禁 |
| [**`docs/decisions/README.md`**](./docs/decisions/README.md) | 架构决策记录（**ADR-001 ~ ADR-005**） |

---

## 📄 开源协议

本项目基于 [MIT License](./LICENSE) 协议开源。

<div align="center">
  <sub>由 <strong>unmbt</strong> 为 <strong>MoonBit</strong> 生态打造 · 开发期热重载引擎由 <a href="https://github.com/unmbt/mbt-v8"><code>unmbt/v8</code></a> 驱动</sub>
</div>
