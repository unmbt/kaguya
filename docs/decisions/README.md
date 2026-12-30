# 架构决策记录（ADR）

本目录记录 **Kaguya（`unmbt/kaguya`）** 的核心架构决策及其权衡依据。如需变更已标记为 `Accepted` 的决策，必须新增递增编号的 ADR 进行替代或修订，**严禁直接篡改历史 ADR 结论**。

| 编号 | 决策主题 | 状态 |
| :--- | :--- | :--- |
| [ADR-001](001-dual-mode-host-guest-architecture.md) | 双模式 Host/Guest 架构：Release 纯原生 AOT 静态链接 + Dev `mbt-v8` JS 热重载 | `Accepted` |
| [ADR-002](002-pure-moonbit-with-dev-hmr-injector.md) | 纯 MoonBit 一等公民语法 + Dev-only 保留行号轻量 HMR 注入器（拒绝过早自造 DSL） | `Accepted` |
| [ADR-003](003-v8buffer-binary-command-stream.md) | 基于 `mbt-v8` `V8Buffer` 的单源二进制批量命令流（取代逐调用 FFI 与 JSON） | `Accepted` |
| [ADR-004](004-externalized-signal-store-and-subtree-hmr.md) | 宿主外置状态库 + `BodyHash` 局部子树热替换 + 阈值驱动静默 Context 轮转 | `Accepted` |
| [ADR-005](005-retained-soa-engine-and-headless-first.md) | Run-once 细粒度响应式 + SoA 扁平 Arena + 位掩码脏更新 + 渲染线程弹簧动画 + Headless 优先 | `Accepted` |
| [ADR-006](006-self-hosted-push-pull-ui-reactive.md) | 坚持自研零依赖 `ui_reactive` 并采用 Push-Pull 细粒度响应式内核（不直接依赖 `mizchi/signals`） | `Accepted` |
| [ADR-007](007-engine-hardening-and-safety-invariants.md) | 引擎 $O(\Delta)$ 性能硬化、Uber-Quad 渲染精度与 HMR/响应式运行期安全不变量 | `Accepted` |
| [ADR-008](008-agent-native-automation-and-optional-ui-mcp.md) | Agent-Native UI 自动化、Dev IPC 闭环与可选 `packages/ui_mcp` 双角色运行时 | `Implemented` |
| [ADR-009](009-overlay-layering-reactive-theme-and-widget-kit.md) | 离流浮层与 Z-Index 分层、$O(\Delta)$ 响应式 Theme 与核心桌面组件库 | `Implemented` |
| [ADR-010](010-optional-vector-svg-lottie-and-canvas.md) | 可选纯 MoonBit 矢量引擎（`packages/ui_svg` / `packages/ui_lottie`）与声明式自绘 `canvas` | `Implemented` |
| [ADR-011](011-composable-style-bundles-and-untracked-signal-guards.md) | 无 `Some(...)` 可选参数、可组合 `Style::of` 样式包与响应式诊断护栏 | `Implemented` |
| [ADR-012](012-monotonic-semantic-refs-scoped-mcp-and-agent-security.md) | 单调持久化 `@eN` 语义引用、作用域动态 MCP 与 Agent 安全护栏 | `Implemented` |
| [ADR-013](013-system-text-shaping-swapchain-damage-and-platform-shell.md) | 现代系统文本塑形、交换链脏矩形局部重绘、macOS 后端与可选外壳边界 | `Implemented` |
| [ADR-014](014-multithreaded-tile-cpu-rasterizer-and-flip-model.md) | C 侧多线程 Tile CPU 软光栅后端、DXGI Flip Model 与渲染热路径优化 | `Implemented` |
