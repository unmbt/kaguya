# ADR-004：宿主外置状态库 + 局部子树热替换 + 阈值静默 Context 轮转

- **状态**：`Accepted`
- **日期**：2026-12-28
- **关联需求**：`REQ-KGY-HMR-01`, `REQ-KGY-HMR-02`, `REQ-KGY-HMR-03`, `REQ-KGY-HMR-04`

## 背景

MoonBit JS 后端当前以包/整程序粒度产出 JS，而不是单文件细粒度 ESM 热模块图。若文件保存后粗暴重新运行整个 JS 程序，会立刻面临三个致命问题：
1. 闭包与 `Signal` 状态全部丢失，开发者每改一行样式都要重新点击回到测试页面；
2. 整棵界面树重建导致输入框焦点、滚动位置与未修改组件的局部状态全部重置；
3. 长时间开发过程中在同一个 V8 `Context` 反复 `load_esm` 会持续积累模块记录与闭包对象，引发内存泄漏。

## 决策

通过三层机制彻底解决组件级 HMR 的状态保留、局部替换与长会话内存稳定问题：

1. **宿主外置状态库（Externalized Signal Store）**：
   - Dev 模式下，`ui_reactive/store_js.mbt` 将 `Signal[T]` 的持久化副本同步托管至 Native Host 的 `HostStateStore`，以 `(ComponentInstancePath, SlotKey, TypeTag)` 为寻址键；
   - 基础类型（`Bool`/`Int`/`Int64`/`Double`/`String`/`Bytes`）二进制直存，可序列化结构体走序列化保存，不可保留临时对象标为 `Ephemeral` 安全重建；
   - 当 `TypeTag` 不匹配（例如开发者修改了状态类型）时自动丢弃旧槽位并安全回退到新初始值。
2. **基于 `(ComponentId, BodyHash)` 的局部子树热替换**：
   - 重载新 JS 模块后对比所有组件的 `BodyHash`；
   - 未变更组件完全不动（保留 Retained Node、焦点、滚动位置与子状态）；
   - 仅卸载已变更组件实例的旧 `ReactiveScope` 与旧子槽位，在事务保护下重跑新组件函数并自动认领 Host 中的旧状态；
   - 编译失败或运行时抛出 `V8Error::RuntimeError` 时原子回滚旧子树并展示 Error Overlay，绝不崩宿主进程。
3. **防内存膨胀的静默 Context 轮转**：
   - 加载新模块统一禁用持久化模块缓存（`persist_modules=false`）；
   - 当累计热更新次数达到阈值（默认 `50` 次）或 `Isolate::heap_statistics().used_heap_size` 超过阈值（默认 `128 MB`）时，冻结一帧渲染、新建干净 `Context`、从 `HostStateStore` 瞬间恢复整棵组件树与滚动/焦点，再销毁旧 `Context` 并调用 `low_memory_notification()`。

## 后果与权衡

- **正面收益**：
  - 不依赖 MoonBit 编译器额外提供细粒度 ESM HMR，立刻获得组件级不丢状态的热重载能力；
  - 长时间开发会话内存封顶，永不 OOM；
  - 报错回滚与 Error Overlay 保证开发流不中断。
- **工程代价与约束**：
  - 不可序列化的非基本类型状态无法跨 Context 轮转保留（需明确文档告知并使用 `use_ephemeral` 显式区分）；
  - 需保证 `for_each` 列表项提供稳定 `key`，以确保列表项组件路径在热更后准确认领各自状态。
