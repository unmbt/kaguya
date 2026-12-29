# ADR-011：无 `Some(...)` 可选参数、可组合 `Style::of` 样式包与响应式诊断护栏

- **状态**：`Implemented`
- **关联需求**：`REQ-KGY-DX-01`、`REQ-KGY-DX-02`
- **日期**：2026-12-29

---

## 1. 背景与问题

在 Phase 0–6 闭环落地后，实际业务示例（`packages/demo_apps/counter_todo.mbt`、`showcase.mbt`）暴露出三类开发体验（DX）摩擦：

1. **大量 `Some(...)` 包装噪音与样式不可复用**：`column` / `row` / `text` / `button` 的可选视觉与语义参数大多声明为 `param~ : T? = None`（强制调用方写 `bg=Some(...)`、`border_width=Some(1.0)`、`test_id=Some("...")`），且难以抽离跨组件复用的样式预设。
2. **已实现的响应式诊断护栏未在 Dev/Headless 默认接线**：`ui_reactive` 在 Phase 3 已实现 `ReactiveDiagnostic::{UntrackedRead, DisposedMemoRead, EffectCycleDetected}`，但 `dev_host_v8` / `kaguya_dev` / `HeadlessApp` 尚未默认开启 `set_diagnostics_enabled(true)`，导致新手或 AI Agent 在组件顶层裸读 `Signal::get()` 时仍会静默渲染静态首帧。
3. **自定义结构体 HMR 状态序列化样板冗余**：示例结构体手写了大量 `ToJson` / `FromJson` 代码，而轻量词法重写器 `hmr_injector` 不具备全量类型推导能力，不能靠词法猜测区分 `StateCodec` 与 JSON 类型。

---

## 2. 决策方向

1. **两层并举消除 `Some(...)` 噪音**：
   - 将声明式容器/控件的可选参数逐步迁移至 MoonBit 原生可选参数语法 `param? : T`（调用方直传裸值 `bg=color`、`test_id="row-1"`，零额外分配），保持语义清晰（不混淆 `test_id` 与列表 `key`）；
   - 新增不可变可组合样式包 `ui_dsl::Style::of([...])` 与 `.merge([...])`（后项覆盖前项含零值），在 Run-once 挂载期一次性折叠静态属性为单次协议指令，仅为动态绑定创建细粒度 `Effect`。
2. **默认启用并透传响应式运行期诊断**：
   - 在 `dev_host_v8`、`kaguya_dev` 与 `HeadlessApp` 默认开启 `@ui_reactive.set_diagnostics_enabled(true)`；
   - 审查并消除 `ui_dsl` / `ui_widgets` 内部假阳性，将诊断输出接入控制台、Dev Inspector 与 Dev IPC / Dev MCP。
3. **利用 MoonBit Trait 与 `#derive(ToJson, FromJson)` 消除状态序列化样板**：
   - 业务结构体统一使用 `#derive(ToJson, FromJson)`；
   - 保留基础标量 `StateCodec` 二进制快路径，并通过编译器 Trait 分派提供统一的 `use_state` / `use_signal_json` 入口，避免在 `hmr_injector` 词法层引入脆弱的类型猜测。
4. **源码级因果提交日志与单组件预览**：
   - 借助 `hmr_injector` 位置元数据提供 `--trace` 因果日志、Inspector 样式微调代码导出与 `kaguya_dev.mbtx --preview <pkg>:<fn>` 单组件隔离沙箱。
