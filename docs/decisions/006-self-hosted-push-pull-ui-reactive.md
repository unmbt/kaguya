# ADR-006：坚持自研 `ui_reactive` 并采用 Push-Pull 细粒度响应式内核

- **状态**：`Accepted`
- **日期**：2026-12-28
- **关联需求**：`REQ-KGY-REACT-01`, `REQ-KGY-REACT-02`, `REQ-KGY-REACT-03`, `REQ-KGY-ARCH-03`

## 背景

在评估 MoonBit 社区现有的响应式库（以 `mizchi/signals@0.6.8` 为代表，受 `alien-signals` 与 Solid.js 启发）时，我们对比了“直接引入外部信号库”与“演进自研 `packages/ui_reactive`”两条路线。

虽然 `mizchi/signals` 具备 `alien-signals` 风格的双向链表依赖追踪、`Owner`/`Context` 与丰富的组合子，但其核心设计与 Kaguya 的双模式 HMR 架构存在四项结构性不匹配：

1. **引用判等 vs 结构判等**：`mizchi/signals` 的 `CoreSignal::set` 使用 `physical_equal`（引用相等）而非结构 `Eq`。GUI 热路径中高频产生的新构造 `String`、`Color`、`Edge` 与结构体会被误判为“值已变化”，触发冗余 `Effect` 与跨 `V8Buffer` 命令发射；且其 `CoreSignal::update` 内部调用 `.get()` 而非 `.peek()`，在副作用内更新易引入意外自依赖。
2. **双端异步调度分裂与裸 V8 兼容问题**：其 `effect()` 在 JS 目标依赖浏览器/Node 的 `queueMicrotask`，而在 Native/Wasm 目标退化为同步立即执行。这既违背 Kaguya 的 Dev(JS) / Release(Native) 语义等价原则，又在裸嵌入式 V8（`mbt-v8`，无 DOM `queueMicrotask`）下存在运行时兼容性风险。
3. **外置状态库强耦合逃不掉二次封装**：Kaguya 的 `use_signal_retained` / `use_signal_json` 需在信号读写热路径直接挂接 `(ComponentInstancePath, SlotKey, TypeTag)` → `HostStateStore` 并保证 Release 零开销退化；即便引入第三方库，也仍需二次封装全部对外类型并承担 pre-1.0 上游破坏性变更风险。
4. **Pay-for-what-you-use 体积纪律**：`packages/ui_reactive` 已是零外部依赖的极简核心包，无需为响应式核心引入整套未使用的 `LensStore` / `SplitStore` / 组合子集合。

## 决策

1. **坚持自研零依赖 `packages/ui_reactive`** 作为 Kaguya 唯一响应式内核，不引入 `mizchi/signals` 作为核心运行时依赖。
2. **吸收 `alien-signals` / Solid.js 的四项经工程验证的核心能力**，在 `packages/ui_reactive` 中直接实现：
   - **双向依赖边与动态分支依赖清理（Dynamic Dep Purging）**：每次 `Memo` / `Effect` 重新求值前自动解绑失效依赖边，彻底消除条件分支（`if flag.get() { a.get() } else { b.get() }`）残留订阅；
   - **真正的 Push-Pull 懒求值 `Memo[T]`**：引入 `Clean` / `Check` / `Dirty` 状态位与惰性依赖验证，确保任意深度的串联与钻石依赖（`m1 -> m2 -> m3 -> d`）严格 0 Glitch 且未被读取时不空算；
   - **Effect 单轮清理与 Scope 卸载清理分离**：在 `use_effect` 内部调用的 `on_cleanup` 会在每次 Effect 重跑前以及 Effect 销毁时触发；在组件/Scope 顶层调用的 `on_cleanup` 仅在 `ReactiveScope::dispose` 时触发；
   - **`untracked` 与树形 `Context[T]`（`create_context` / `provide` / `use_context`）**：依托 `ReactiveScope` 父子链实现零额外依赖的上下文注入，用于承载动态主题（Light/Dark Theme）与国际化配置。

## 后果与权衡

- **正面收益**：
  - 彻底消除外部依赖与双层包装开销，保持 Release 产物极小体积与结构 `Eq` 精准剪枝；
  - Native / JS / Wasm 三端调度行为 100% 确定性一致，裸 V8 零 polyfill 依赖；
  - 补齐动态分支清理、任意深度钻石零 Glitch、Effect 轮次清理与 `Context[T]` 注入等生产级特性。
- **工程代价与约束**：
  - 需在 `packages/ui_reactive/reactive_test.mbt` 中维护覆盖深层钻石、动态分支切换、嵌套 Effect 轮次清理与 `Context` 遮蔽恢复的完整回归测试集。
