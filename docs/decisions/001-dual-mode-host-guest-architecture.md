# ADR-001：双模式 Host/Guest 架构（Release 原生 AOT + Dev `mbt-v8` HMR）

- **状态**：`Accepted`
- **日期**：2026-12-28
- **关联需求**：`REQ-KGY-ARCH-01`, `REQ-KGY-ARCH-02`, `REQ-KGY-ARCH-03`

## 背景

传统跨平台 GUI 框架在“开发迭代速度”与“发布期性能/体积”之间长期存在二选一困境：
- **纯原生编译型 GUI（Rust / C++ / Go）**：发布体积小、性能高，但每次微调 UI 样式或文案都需要重新编译并静态链接整套渲染引擎与图形库，冷重启丢失所有界面状态，研发体验远不如前端 HMR。
- **嵌入式 VM / WebView GUI（Electron / Flutter / React Native）**：热重载快，但生产环境必须随二进制携带整套 JS 引擎或 Dart VM 运行时，带来可观的包体、冷启动与跨桥开销。

MoonBit 天然同时具备 **Native** 与 **JS** 双编译后端及包级条件编译能力，且团队已具备零 Rust 依赖的高性能原生 V8 绑定 `unmbt/v8`（`mbt-v8`）。

## 决策

将系统严格切分为 **常驻 Native 引擎（Host，`engine_core`）** 与 **应用 UI 逻辑（Guest，`ui_reactive` / `ui_protocol` / `ui_dsl` / `ui_widgets` + App 代码）** 两半，中间只通过极窄的 **Bridge** 交互：

1. **Release 模式**：Guest 直接 `moon build --target native`，通过 `bridge_native.mbt` 与 `engine_core` 静态链接。直接内部函数调用，**零 V8 依赖、零序列化、零跨界开销**。
2. **Dev 模式**：`engine_core` 与 `dev_host_v8`（链接 `unmbt/v8`）组成常驻原生宿主；Guest 通过 `moon build --target js` 增量编译并加载至 V8 运行，通过 `bridge_js.mbt` 与宿主通信实现组件级 HMR。
3. **强制语义等价**：应用业务代码无需为两种模式写任何分支；双端包（`ui_*`）必须在每次 CI 中同时通过 `--target native` 与 `--target js` 静态检查与测试。

## 后果与权衡

- **正面收益**：
  - 兼得前端级热重载反馈速度与原生 AOT 零开销生产产物；
  - 生产二进制完全不含 `libv8_monolith` 或任何开发期代码，保持极小发布体积与瞬时冷启动；
  - 宿主窗口、GPU 上下文、字形图集与状态在开发期常驻不重启。
- **工程代价与约束**：
  - `ui_reactive`、`ui_protocol`、`ui_dsl`、`ui_widgets` 必须 100% 保持纯 MoonBit，严禁混入仅 Native 可用的 C FFI 或 OS IO；
  - 必须建立持续运行的“双模式等价测试”，防止 `bridge_native.mbt` 与 `bridge_js.mbt` 出现语义分叉。
