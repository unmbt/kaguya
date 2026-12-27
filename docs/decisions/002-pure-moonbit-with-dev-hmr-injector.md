# ADR-002：纯 MoonBit 一等公民语法 + Dev-only 保留行号 HMR 注入器

- **状态**：`Accepted`
- **日期**：2026-12-28
- **关联需求**：`REQ-KGY-SYNTAX-01`, `REQ-KGY-SYNTAX-02`

## 背景

在设计声明式 UI 写法时，存在三条路线：
- **方案 A**：纯 MoonBit 一等公民 + 仅在 Dev 模式运行的轻量源码 HMR 注入器；
- **方案 B**：纯 MoonBit + 显式 `component("Name", ...)` / `use_signal_keyed("k", ...)`（零预处理器）；
- **方案 C**：设计外部类 Vue SFC / JSX 模板方言（如 `.mui`），编写独立编译器转译为 `.mbt`。

大量新语言 GUI 框架陷入的典型陷阱是过早投入方案 C，最终把核心精力消耗在维护自定义 Parser、Formatter、SourceMap 与编辑器 LSP 插件上，且大幅降低 AI 编码模型的直接可用性。

## 决策

1. **永远以 100% 合法的纯 `.mbt` 源码作为框架一等公民**，充分借助 MoonBit 原生的命名参数、可选默认值、ADT 枚举、字符串插值与无借用样板闭包实现优雅声明式写法。
2. **渐进式落地方案 B → 方案 A**：
   - **Phase 1（MVP）采用方案 B**：先用显式 `component(...)` 与 `use_signal_keyed(...)` 零成本跑通全链路闭环；
   - **Phase 2 升级为方案 A**：在 `dev_host_v8` 中内置几百行纯 MoonBit 编写的 **Dev-only 保留行号 HMR 注入器**，仅对临时 Dev 构建副本自动为 `/// @component` 注入 `hmr_boundary(id, body_hash, ...)` 并将 `use_signal(...)` 重写为 `use_signal_keyed("var#idx", ...)`。
3. **Release 零预处理器铁律**：生产构建永远直接由官方 `moonc` 编译用户原始 `.mbt`，不经过任何自定义预处理器。
4. **方案 C 明确延后为可选外部扩展**：未来仅在核心框架完全成熟后，才评估是否提供严格编译到方案 A 标准 `.mbt` 的薄层 SFC 前端包。

## 后果与权衡

- **正面收益**：
  - 开发者开箱即享 100% 满血官方 MoonBit LSP（补全、跳转、重构、类型报错、格式化）；
  - 零两级 SourceMap 维护负担，报错行号与原始 `.mbt` 精确 1:1 对齐；
  - 对 AI Agent 极度友好，模型无需学习专有模板方言即可高质量编写与重构界面。
- **工程代价与约束**：
  - Dev 注入器必须严格遵守“单行内联包裹、绝不增删原文件换行符”不变量，并通过覆盖复杂语法边界的回归测试。
