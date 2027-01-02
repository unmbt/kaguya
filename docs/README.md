# `kaguya`（辉夜）架构设计与 SDD 文档总览

> 状态：**`Phase 0–22 Implemented`（双模式协议、Push-Pull 响应式、保留式 SoA $O(\Delta)$ 引擎、全栈无损性能优化、Naive UI 深度对标组件体系、全站中英热切换与多卡交互式 Kaguya Studio、Flexbox/2D Grid/离流浮层与全局 Z-Index、$O(\Delta)$ 响应式 Light/Dark Theme 与 OS 主题跟随、全组件 120Hz 动效与指针捕获拖拽、可选纯 MoonBit `packages/ui_svg` Iconify/`line-md` 动态 SVG、`packages/ui_lottie` 矢量动画与自绘 `canvas(...)`、Windows/Linux/macOS GPU 2D + Uber-Quad 解析阴影/ImageRGBA + 多 Pass 特效、1:1 行号 HMR 注入器与 V8 15.9 细粒度热重载、Agent-Native `AutomationDispatcher` + `kaguya_headless` + Dev JSONL IPC / `kaguya_ctl` + 可选 `packages/ui_mcp` 双角色运行时均已闭环验收）**
>
> **Kaguya（辉夜 / かぐや，`unmbt/kaguya`）** 是面向 **MoonBit** 的下一代高性能声明式跨平台 GUI 框架。它结合 **MoonBit Native / JS 双后端**与 [`unmbt/v8`](https://github.com/unmbt/mbt-v8)（`mbt-v8`），以一套纯 `.mbt` 业务代码同时实现 **Dev 态毫秒级组件热重载（不丢状态）** 与 **Release 态全原生零开销 AOT 静态链接**；并融合了 MyGo 的 Run-once 细粒度响应式、Rune 的 SoA 数据导向引擎与渲染线程弹簧动画、Flutter 的三层树与状态保留模型，以及原生 Headless + 虚拟时钟确定性测试能力。

## 阅读顺序

1. [SDD 规约与 AI 协同守则](sdd.md)：需求追踪链路（`REQ-KGY-*`）、六条不可变架构红线、双端协议单源约束与五步交付节奏。
2. [项目定位、硬边界与需求规格矩阵](spec/requirements.md)：项目定位、平台矩阵、显式 Non-Goals 与全量 `REQ-KGY-*` 需求追踪表。
3. [系统总览与五层包拓扑](architecture/system-overview.md)：各框架基因取舍、Host/Guest 双模式拓扑、五层包边界（`ui_reactive` / `ui_protocol` / `ui_dsl` / `engine_core` / `dev_host_v8`）与目标文件隔离策略。
4. [Host/Guest 边界、`V8Buffer` 桥接与组件级 HMR](architecture/hmr-and-v8-bridge.md)：基于 `mbt-v8` 的共享内存二进制命令流、宿主外置状态库（Externalized Signal Store）、组件子树热替换、V8 Context/Realm 内存回收与 Error Overlay。
5. [保留式引擎、渲染管线与 Headless 虚拟时钟](architecture/retained-engine-and-rendering.md)：Run-once 视图构建、SoA 扁平 Arena、位掩码脏更新（Dirty Bitmask）、渲染线程 120Hz 弹簧动画轨道、原生文本排版与 Headless 确定性测试。
6. [纯 MoonBit UI 语法与 Dev-only 无侵入 HMR 注入器](architecture/syntax-and-hmr-injector.md)：DSL 与纯 `.mbt` 权衡、MoonBit 声明式人体工学、保留行号的 Dev-only 源码重写器与 Option B → A → C 演进路线。
7. [二进制命令协议与 Bridge 契约](spec/protocol-and-bridge-contract.md)：`V8Buffer` 共享内存布局、Command Buffer 二进制帧格式、Opcode 清单、事件反向派发帧与 `bridge_native.mbt` / `bridge_js.mbt` 契约。
8. [公开 MoonBit API 契约](spec/moonbit-api-contract.md)：`ui_reactive`、`ui_dsl`、`ui_widgets`、`HeadlessApp` 与主题 Token 的 `declare` 级公开签名规范。
9. [分阶段路线图与验收门禁](spec/roadmap-and-acceptance.md)：Phase 0 ~ Phase 6 交付切片与 Phase 7 ~ Phase 9 演进路线、HMR 延迟/零泄漏门禁、Headless 截图回归、Agent 自动化/MCP、浮层/主题/组件套件、可选 SVG/Lottie/`canvas` 与稳态帧零分配基准。
10. [Phase 7–9 架构审计与演进规划](spec/phase7-evolution-and-hardening.md)：基于 `0ce3afd` 基线的源码核验勘误清单、跨框架能力取舍矩阵、DX 降噪方案与 AI-Native 双闭环演进规范（已落地）。
11. [Phase 10–12 架构优化、DX 跃升与 AI 原生演进方案](spec/phase10-evolution-and-ai-native-roadmap.md)：基于 `30e5e71` 核验后的 P0 安全与跨平台无障碍补齐、HMR 动态依赖镜像、无头 `ui_base` / `kaguya vet`、Dev MCP 13 工具闭环、`ui_mcp` 可撤销事务栈与 `ui_dynamic` GenUI 沙箱（Phase 10–12 `Implemented`）。
12. [Phase 13–15 响应式完备化、应用生态拼图与工程闭环演进方案](spec/phase13-reactive-and-ecosystem-roadmap.md)：基于 `efb57e9` 核验后的响应式/生命周期地基（`use_watch`、`detached`/`pause` Scope、`Signal::lens`、`on_mounted`、退场过渡、`<keep_alive>`）与 7 大应用生态拼图（`ui_store`/`ui_net`/`ui_storage`/`ui_query`/`ui_router`/`ui_image`/`ui_form`/`ui_i18n`、浮层定位与 `kaguya bundle` 分发闭环，Phase 13–15 `Implemented`）。
13. [Phase 16–18 视觉表现力跃升、着色器特效与图形管线演进方案](spec/phase16-gpu-effects-and-graphics-roadmap.md)：对照 Kaguya 五端渲染现状与 Skathi 6 大模板实证核验后的无边框沉浸窗口、96B 紧凑 Uber-Quad 升级（渐变/内阴影/真旋转/圆角裁剪）、按需多 Pass Dual Kawase Blur 与 `Backdrop`/`Content`/`History` 离屏帧图、可选 `packages/ui_shader` 受限 `EffectIR`、FLIP/手势速度弹簧与 `StreamingSurface`/`ExternalGpuTexture`/`packages/ui_gpu` 路线图（Phase 16–18 `Implemented`）。
14. [Phase 19 `ui_store` 插件生态、`ui_router` 完备化、高频桌面组件与 `kaguya add` CLI 工程化](spec/phase19-store-plugins-widgets-cli-plan.md)：Pinia 风格 `StorePlugin` 与可选零膨胀 `packages/ui_store_persist`（Preferences/JSON File/Keychain/SQLite）、`ui_router` 延迟退场/守卫/URL 解析/`router_link`/桌面多标签增强、18 个带 Naive UI 120Hz 动效的高频桌面组件，以及 50 个零薄包装 Copy-Owned 模板的 `kaguya add` 注册表工程化（Phase 19 `Implemented`）。
15. [Phase 20–22 需求规格说明书（无损性能优化、Naive UI 深度对标与 Studio 重塑）](spec/phase20-22-requirements.md)：基于 `9e5994a` 全栈只读审计整理的下一阶段正式需求矩阵（`REQ-KGY-PERF-*` / `REQ-KGY-UI-*` / `REQ-KGY-STUDIO-*`）、核心接口契约与验收门禁（Phase 20–22 `Implemented`）。
16. [Phase 20–22 分阶段任务拆解与实施计划（WBS）](spec/phase20-22-task-plan.md)：面向开发与 Agent 执行的 Wave 拓扑、37 项带精确文件/行号定位的可执行任务（`T20-01` ~ `T22-07`）、风险缓解与阶段收口清单（Phase 20–22 `Implemented`）。
17. [桌面旗舰模板说明与已知限制（`templates/README.md`）](../templates/README.md)：6 个模板（`player` / `weather` / `sequencer` / `draw` / `rv32` / `fluidsim`）的运行方式与原型状态说明（当前仅实现基本功能，仍有较多 bug 且未与原版完成 1:1 全功能对齐）。
18. [架构决策记录（ADR）](decisions/README.md)：关键架构选型与不可变约束（ADR-001 ~ ADR-014 均已落地）。
19. [渲染与动画性能基准（`cmd/bench`）](benchmarks.md)：GPU 与多线程 Tile CPU 软光栅在 Windows（1080p / 4K）及 Linux（2K）下的压测参数、环境变量与实测基线。

## 文档目录结构

```text
docs/
├── README.md                                              # 本导航文档
├── sdd.md                                                 # SDD 规约、不可变红线与 AI Vibe Coding 守则
├── benchmarks.md                                          # cmd/bench GPU/CPU 性能基准指南与 1080p/2K/4K 基线
├── architecture/
│   ├── system-overview.md                                 # 五层包拓扑、双模式运行架构与框架基因融合
│   ├── hmr-and-v8-bridge.md                               # mbt-v8 V8Buffer 命令流、状态外置与组件级 HMR
│   ├── retained-engine-and-rendering.md                   # SoA Arena、位掩码脏更新、弹簧动画轨道与 Headless 引擎
│   └── syntax-and-hmr-injector.md                         # 纯 .mbt 语法选型与 Dev-only 无侵入 HMR 注入器
├── spec/
│   ├── requirements.md                                    # 硬边界、平台支持矩阵、Non-Goals 与 REQ-KGY-* 追踪表
│   ├── protocol-and-bridge-contract.md                    # 二进制 Command Buffer 线协议与双端 Bridge 契约
│   ├── moonbit-api-contract.md                            # 高层公开 MoonBit API 契约（Signal / DSL / Widgets / Headless）
│   ├── roadmap-and-acceptance.md                          # Phase 0 ~ Phase 9 路线图、里程碑与验收门禁
│   ├── phase7-evolution-and-hardening.md                  # Phase 7 ~ Phase 9 架构审计勘误、DX 优化与 AI-Native 演进规范
│   ├── phase10-evolution-and-ai-native-roadmap.md         # [Phase 10-12 Implemented] Phase 10 ~ Phase 12 演进方案
│   ├── phase13-reactive-and-ecosystem-roadmap.md          # [Implemented] Phase 13 ~ Phase 15 响应式完备化与桌面应用生态路线图
│   ├── phase16-gpu-effects-and-graphics-roadmap.md        # [Implemented] Phase 16 ~ Phase 18 视觉特效、多 Pass 离屏与图形管线路线图
│   ├── phase19-store-plugins-widgets-cli-plan.md          # [Implemented] Phase 19 ui_store 插件持久化、ui_router 完备化、18 高频组件与 CLI 注册表
│   ├── phase20-22-requirements.md                         # [Implemented] Phase 20 ~ Phase 22 无损性能优化、Naive UI 对标与 Studio 重塑需求规格
│   └── phase20-22-task-plan.md                            # [Implemented] Phase 20 ~ Phase 22 分阶段任务拆解与实施计划（WBS）
├── llms.txt                                               # 自动生成的 LLM 紧凑包索引
├── llms-full.txt                                          # 自动生成的全量 .mbti 精确 API 签名参考
└── decisions/
    ├── README.md                                          # ADR 索引
    ├── 001-dual-mode-host-guest-architecture.md           # 双模式 Host/Guest 架构：Release 原生 AOT + Dev mbt-v8 HMR
    ├── 002-pure-moonbit-with-dev-hmr-injector.md          # 纯 MoonBit 一等公民 + Dev-only 轻量源码注入器
    ├── 003-v8buffer-binary-command-stream.md              # V8Buffer 共享内存二进制批量命令流
    ├── 004-externalized-signal-store-and-subtree-hmr.md   # 宿主外置状态库 + 局部子树热替换 + Context 静默回收
    ├── 005-retained-soa-engine-and-headless-first.md      # SoA 保留式引擎 + 位掩码脏更新 + 渲染线程动画 + Headless 优先
    ├── 006-self-hosted-push-pull-ui-reactive.md           # 自研零依赖 Push-Pull 响应式内核（不直接依赖外部 signals 库）
    ├── 007-engine-hardening-and-safety-invariants.md      # 引擎性能硬化、渲染精度与 HMR/响应式运行期安全不变量
    ├── 008-agent-native-automation-and-optional-ui-mcp.md # Agent-Native 自动化、Dev IPC 闭环与可选 ui_mcp 双角色运行时
    ├── 009-overlay-layering-reactive-theme-and-widget-kit.md # 离流浮层、Z-Index 分层、响应式 Theme 与核心桌面组件库
    ├── 010-optional-vector-svg-lottie-and-canvas.md       # 可选纯 MoonBit 矢量引擎（ui_svg / ui_lottie）与自绘 canvas
    ├── 011-composable-style-bundles-and-untracked-signal-guards.md # 无 Some(...) 可选参数、Style::of 与诊断护栏
    ├── 012-monotonic-semantic-refs-scoped-mcp-and-agent-security.md # 单调 @eN、作用域动态 MCP 与 Agent 安全护栏
    ├── 013-system-text-shaping-swapchain-damage-and-platform-shell.md # 系统文本塑形、交换链脏矩形、macOS 与可选外壳
    └── 014-multithreaded-tile-cpu-rasterizer-and-flip-model.md # C 侧多线程 Tile CPU 软光栅、DXGI Flip Model 与渲染热路径优化
```

## 运行模式与目标矩阵

| 运行模式 | Guest（应用 UI）目标 | Host（引擎核心）目标 | Bridge 实现 | `dev_host_v8` 链接 | 典型用途 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Release 模式** | MoonBit `native` | MoonBit `native` | `bridge_native.mbt`（直接函数调用，零序列化） | **否（物理独立子模块，零 V8 体积）** | 生产发布、性能基准（按需链接） |
| **Dev 模式（HMR）** | MoonBit `js`（运行于 `mbt-v8`） | MoonBit `native`（常驻宿主） | `bridge_js.mbt`（`V8Buffer` 二进制批量流） | **是（独立工作区 `unmbt/kaguya-dev-host-v8`）** | 日常开发、组件级热重载 |
| **Headless 测试模式** | MoonBit `native` 或 `js` | MoonBit `native`（虚拟时钟 + 离屏光栅） | 视测试目标切换 | 可选（验证 HMR 链路时启用） | 单元测试、截图回归、AI Agent 自检 |
| **全目标静态校验** | MoonBit `native` / `js` / `wasm` / `wasm-gc` | `ui_*` 纯包全目标，`engine_core` 聚焦 `native` | `bridge_wasm.mbt`（内存回退实现） | 独立工作区单独校验 | 确保双端纯包零平台污染 |

## 平台支持矩阵

| 平台 | 架构 | 文本与字形原生后端 | 窗口 / GPU 后端 | 状态 |
| :--- | :--- | :--- | :--- | :--- |
| Windows | `x86_64`（MSVC） | Win32 DirectWrite/ClearType 矢量光栅（Segoe UI / Microsoft YaHei UI）+ IMM32 | Win32 Per-Monitor HiDPI V2 + 零 SDK 动态加载 GPU 2D（D3D11 DXGI `FLIP_DISCARD` → OpenGL 3.3 Core → 多线程 Tile CPU + `DIBSection` 回退） | **已实机落地** |
| Linux | `x86_64`（glibc） | 零 `-devel` 依赖 `dlopen` Fontconfig + FreeType2/HarfBuzz（Noto Sans / Noto Sans CJK SC）+ XIM | X11 HiDPI + 零 `-devel` 依赖 GPU 2D（GLX OpenGL 3.3 Core → EGL GLES 3.0 → 多线程 Tile CPU + MIT-SHM 回退） | **已实机落地** |
| macOS | `arm64`（Apple Silicon） | Core Text | Cocoa + Metal（延续零外部 SDK 胶水路线，按需补齐） | Deferred（待真机验证） |

## 状态标记约定

| 标记 | 含义 |
| :--- | :--- |
| `Proposed` | 已提出，细节或跨平台基准待原型验证 |
| `Accepted` | 架构与接口契约已冻结，可进入对应 Phase 编码实现 |
| `Implemented` | 已完成实现并具备可复现的测试 / Headless / ASan 门禁证据 |
| `Deferred` | 明确延后至后续阶段（如可选 `.mui` SFC 前端、移动端后端） |
| `Rejected` | 明确不纳入核心范围（Non-Goal，如强制自定义 DSL、全树 VDOM Diff） |

## 工具链基线

- **MoonBit 工具链**：`moon 0.1.20261126+` / `moonc v1.0.0-rc1+`（支持现代 `moon.mod` / `moon.pkg` DSL 与条件编译文件后缀）
- **嵌入式 JS 引擎（仅 Dev 模式）**：[`unmbt/v8`](https://github.com/unmbt/mbt-v8)（V8 `15.9.128.73`，零 Rust 依赖，内置 `V8Buffer`、`Context::load_esm`、`Context::new_realm` 与 `Isolate::heap_statistics`）
- **自动化脚本**：纯 MoonBit `.mbtx` 脚本（不引入 Node.js / Python 构建胶水）
