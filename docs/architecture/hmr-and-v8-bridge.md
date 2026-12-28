# Host/Guest 边界、`V8Buffer` 桥接与组件级 HMR

本章详细说明 Kaguya 最核心的差异化壁垒：**如何在 MoonBit JS 后端以包/整程序为产物粒度的前提下，依托 `unmbt/v8`（`mbt-v8`）实现低延迟、不丢状态、永不内存膨胀、出错不崩宿主的组件级热重载（HMR）**。

---

## 1. 为什么不能逐调用 FFI + JSON？

在 Dev 模式下，Guest（MoonBit 编译出的 JS）运行在 Native Host 托管的 `mbt-v8` Isolate 内。如果每次 `create_node`、`set_style`、`set_text` 都直接调用 `Context::register_value_fn` 并传递 JSON 字符串：

- 首次挂载 5,000 个节点将产生 **20,000+ 次 C++/V8/MoonBit 跨边界调用**；
- 每次调用都要做 UTF-16 ↔ UTF-8 转换、JSON 序列化/反序列化与临时堆分配；
- 在高频交互（如滚动或拖拽联动）下会迅速击穿 16.6ms（60Hz）甚至 8.3ms（120Hz）帧预算。

### 解决方案：`V8Buffer` 共享内存 + 帧末单次 Batch Flush

`unmbt/v8` 原生提供了基于 `std::shared_ptr<v8::BackingStore>` 的零拷贝二进制缓冲区 `V8Buffer`，支持直接挂载为 V8 全局 `Uint8Array` 并从 Native 侧按切片高效读取：

```text
Guest (MoonBit JS in mbt-v8)                         Native Host (dev_host_v8 + engine_core)
────────────────────────────                         ───────────────────────────────────────
1. create_node / set_style / set_text
   └─► ui_protocol/codec.mbt 直接写入
       globalThis.__UI_CMD_BUF__ (Uint8Array)
       (纯 JS 内存写入，0 次 FFI)
                                                     [共享底层 BackingStore]
2. 微任务 / 帧末 Batch Scheduler 收口
   └─► 仅触发 1 次 FFI:
       __host_flush(written_byte_len) ─────────────► 3. V8Buffer::read_bytes(offset=0, length=len)
                                                     4. ui_protocol/codec.mbt 线性解码所有指令
                                                     5. 批量应用至 engine_core Retained Tree
                                                     6. 标记 Dirty Bitmask，等待本帧 Layout/Paint
```

#### 关键 `mbt-v8` API 映射

1. **初始化共享缓冲**：
   - Host 调用 `let cmd_buf = isolate.new_buffer(4 * 1024 * 1024)`（默认 4 MB，支持按需分段 Flush：写满阈值前自动中途触发一次 `__host_flush`，绝不越界）。
   - 调用 `cmd_buf.attach_global(ctx, "__UI_CMD_BUF__")` 将其暴露给 JS 侧作为 `Uint8Array`。
2. **帧末批量提交**：
   - Host 通过 `ctx.register_value_fn("__host_flush", fn(ctx, args) { ... })` 注册唯一热路径提交入口。
   - 当 JS 写完本批次指令后调用 `__host_flush(byte_len)`，Host 调用 `cmd_buf.read_bytes(offset=0, length=byte_len)` 一次性取出紧凑二进制字节流，交给 `ui_protocol` 解码器批量写入 `engine_core`。
3. **事件反向派发（Host → Guest）**：
   - 宿主捕获鼠标/键盘/IME/滚动/窗口尺寸事件后，先在 `engine_core` 完成命中测试（Hit-Testing），定位目标 `HandlerId`。
   - Host 将事件编入共享事件缓冲 `__UI_EVT_BUF__`，通过缓存的 `V8Value` 函数句柄调用 `globalThis.__kaguya_dispatch(handler_id, evt_len)`（使用 `V8Value::call` + `timeout_ms` 沙箱超时守卫）。
   - 调用结束后立即执行 `ctx.perform_microtask_checkpoint(timeout_ms=500)`，一次性跑完所有微任务、派生 `Memo` 重算与 `Effect` 批处理，再由批处理尾声自动触发 `__host_flush`。

---

## 2. 组件级 HMR 与状态保留的三层机制

直接重启 JS 模块会导致闭包内所有 `Signal` 状态归零。Kaguya 通过**三层协同机制**，在保持 MoonBit JS 整体编译简单性的同时，达到与 Flutter Hot Reload / React Fast Refresh 同等甚至更稳健的体验：

```text
                       .mbt 源码保存
                            │
                            ▼
            ┌───────────────────────────────┐
            │ 1. Dev-only 轻量 HMR 注入器    │  (保留 1:1 行号，注入 ComponentId、
            │    + moon build --target js   │   BodyHash 与 use_signal_keyed)
            └───────────────┬───────────────┘
                            │ 生成新 JS 产物
                            ▼
            ┌───────────────────────────────┐
            │ 2. Component BodyHash Diff    │  对比旧模块与新模块的注册表：
            │    仅筛出变化的 ComponentId    │  • 未变化组件：完全不动
            └───────────────┬───────────────┘  • 已变化组件：进入局部子树替换
                            │
                            ▼
            ┌───────────────────────────────┐
            │ 3. 局部子树热替换 (Subtree Swap)│  • 仅清理变化实例的旧 JS 订阅与旧子槽位
            │    + Externalized Signal Store │  • 在原挂载点重跑新组件函数
            └───────────────┬───────────────┘  • 按 (InstancePath, SlotKey) 认领旧状态
                            │
                  ┌─────────┴─────────┐
                  │ 成功              │ 抛错 / 签名不兼容
                  ▼                   ▼
          保留焦点/滚动/状态     捕获 V8Error::RuntimeError
          增量重排与重绘         回滚该子树 + 渲染 Error Overlay
```

### 机制一：宿主外置状态库（Externalized Signal Store）

在 **Release 模式**下，`Signal[T]` 仅持有普通的内存 `Ref[T]` 与订阅者列表，零额外开销。

在 **Dev 模式**下，`store_js.mbt` 将状态的“权威副本”外置到 Native Host 的 `HostStateStore` 中：

- **复合寻址键**：`StateKey = (ComponentInstancePath, SlotKey, TypeTag)`
  - `ComponentInstancePath`：从根组件到当前实例的稳定路径（例如 `"root/app#0/sidebar#0/counter#1"`，对于 `for_each` 列表项使用用户提供的稳定项键 `item_key`）。
  - `SlotKey`：由源码注入器（Option A）或显式参数（Option B）生成的槽位键（例如 `"line_3_count"` 或 `"count"`）。
  - `TypeTag`：类型指纹（如 `"Int"`、`"String"`、`"Struct(TodoItem:v2)"`），用于检测热更新期间**状态类型变更**。
- **状态编解码分级**：
  1. **基础值直存（Fast Path）**：`Bool`、`Int`、`Int64`、`Double`、`String`、`Bytes` 通过固定二进制编码直接读写 Host State Store，零 JSON 开销。
  2. **可序列化结构（`HmrState` / `ToJson` + `FromJson`）**：支持跨热重载无缝保留。
  3. **不可保留的临时对象（Ephemeral）**：如闭包、外部句柄、未实现序列化的临时缓存，标记为 `Ephemeral`，热重载时安全执行初始工厂函数重建，不报错也不污染其他状态。
- **类型不兼容安全回退**：
  - 当组件重新执行 `use_signal_keyed("count", "0")`（旧值为 `Int`，新初始值为 `String`）时，Host 检测到 `TypeTag` 不匹配，自动丢弃旧槽位、写入新初始值并发出一条非阻断诊断日志，避免类型错乱崩溃。
- **废弃槽位 Epoch GC（ADR-007）**：
  - 每条 `StateEntry` 记录最近被访问的 `last_epoch : UInt`；每次 HMR 事务提交后，扫描并回收 `last_epoch + 2 < current_epoch` 的孤儿状态槽位（如开发者重命名或删除 Signal 后遗留的旧键），避免长会话期间 Native 堆缓慢累积。
- **信号级初始值表达式变化感知（Phase 3 / `REQ-KGY-HMR-06`）**：
  - Dev 注入器在改写 `use_signal(expr)` 时提取归一化初始值表达式指纹并纳入槽位匹配（仅对 Dev 影子代码生效，Release 零开销）：仅改动组件 UI、样式或事件回调时指纹不变，已有运行态状态 100% 保留；当开发者显式修改 `use_signal(0)` → `use_signal(2)` 时仅该信号槽位指纹变更并立刻采用新初始值 `2`（同组件其余信号状态不受影响），旧指纹槽位随上述 Epoch GC 自动回收。

### 机制二：组件边界注册、带参组件间接槽与局部子树热替换（Subtree Swap）

每个组件在 Dev 构建时都会向模块注册表登记 `(ComponentId, BodyHash, SignatureHash, ImplFn)`：

- `ComponentId`：全局稳定标识，格式为 `"<pkg_path>/<file_stem>::<fn_name>"`（如 `"app/pages/home::counter"`）。
- `BodyHash`：由该组件函数体规范化 Token 流（忽略注释与无关空白）计算的 64 位哈希（XXH64 / FNV-1a 64）。
- `SignatureHash`：由函数参数列表（参数名、类型、默认值与泛型参数）计算的签名哈希，用于区分“仅实现体变更”与“调用签名变更”。

#### 带参组件如何零反射保留 Props（Typed Indirection Slot）

MoonBit 是无运行时反射的强静态类型语言，每个组件的入参签名不同（如 `counter(title~ : String = "Counter") -> Node`）。为避免在热更时反序列化或擦除 Props，Kaguya 采用**类型安全间接槽（Typed Indirection Slot）**模式：

- **仅 `BodyHash` 变更、`SignatureHash` 未变（95% 场景）**：
  - 首次挂载时，组件边界捕获一个零参重渲染闭包（thunk），闭包内部持有父调用点传入的强类型实参（如 `title`），并通过可变间接槽调用最新实现体 `hmr_slot(title)`；
  - 新模块载入后，仅将新实现体写入对应 `ComponentId` 的间接槽，随后 `hmr_swap` 在原挂载点重新执行该零参 thunk —— **无需任何反射或 Props 序列化**，即可用最新函数体 + 原有强类型入参重绘该子树。
- **`SignatureHash` 发生变更（参数增删或类型修改）**：
  - HMR 协调器自动将该组件的替换边界**向上冒泡（Parent Bubble）**一级至最近的未变父组件（必要时退回根组件）重新求值调用表达式；未受影响的兄弟与深层后代实例仍通过 `HostStateStore` 完整保留状态。

当文件改动并完成增量 `moon build --target js` 后，Host 执行以下精确替换流程：

1. **加载新版本模块**：通过 `ctx.load_esm(..., persist_modules=false)` 载入新版本 JS 模块（带唯一版本查询串如 `app.js?v=42`）。
2. **计算变化集合**：对比新旧注册表的 `(BodyHash, SignatureHash)`，生成待替换集合 `swap_targets : Set[ComponentId]`（若某组件 `SignatureHash` 变化，将其直接父组件边界纳入替换集合）。
   - **未变更组件**：完全跳过。其 Retained Node、子组件树、输入框焦点、光标位置、滚动偏移与正在运行的弹簧动画**纹丝不动**。
3. **定位受影响实例**：遍历宿主维护的 `ComponentInstanceTree`，按**自顶向下、最浅覆盖原则**找出所有挂载了 `swap_targets` 的组件实例（若父组件已变更且会重建子组件，则直接从父组件边界开始替换，避免重复执行）。
4. **原子级局部卸载与重挂载**：
   - 对每个受影响实例，开启一个 **Transaction（事务批次）**并保存 `NodeArena` 回滚快照；
   - 暂停并销毁该实例旧的 `ReactiveScope`（清理所有旧 `Effect` 订阅与旧事件 `HandlerId`）；
   - 记录该实例根挂载锚点（`ParentNodeId` + `SlotIndex`）与已保存的瞬态 UI 状态快照 `TransientSnapshot`（聚焦节点路径 `focused_path`、滚动位置 `scroll_x/y` 与惯性速度，以及 `TextInput` 的光标位置 `caret`、选区范围 `selection_start/end` 与 IME 组合态）；
   - 通过新模块更新后的间接槽重新执行实例 thunk（或在 Phase 1 显式模式中调用 `hot_swap_component`），期间所有 `use_signal_retained` / `use_signal_json` 自动从 `HostStateStore` 认领旧值并挂接新订阅者；
   - 通过 `REPLACE_SUBTREE` 用新子树原子替换旧锚点槽位，释放不再被引用的旧节点 Arena 槽位与孤立动画轨道，并按路径/Key 回填 `TransientSnapshot`（焦点、滚动偏移、光标与选区）。
5. **错误边界与零崩溃降级**：
   - 若新模块存在语法/编译错误：`moon build --target js` 失败，保留当前运行中的旧 UI，仅在宿主顶层叠加层渲染**编译错误 Error Overlay**（附带精准 `.mbt` 文件路径与行号）。
   - 若新组件在热替换重跑期间抛出运行时异常或超限：捕获 `V8Error::RuntimeError` / `V8Error::ExecutionTerminated`，**回滚当前事务**（旧 Retained Tree 完好无损），并弹出可一键关闭/跳转源码的 **Runtime Error Overlay**。

### 机制三：V8 模块缓存与堆内存泄漏防护

在长时间桌面端开发会话（如连续工作 6 小时、热更数百次）中，V8 内反复加载 ESM 模块会逐步累积旧闭包、代码对象与模块记录。Kaguya 在 `dev_host_v8` 中建立**双保险回收机制**：

1. **禁止模块缓存累积**：加载热更新脚本时统一设置 `persist_modules=false`，或在受控子域 `Context::new_realm()` 中隔离加载新版本逻辑；热替换完成后立即 `.dispose()` 废弃的旧模块命名空间与旧函数 `V8Value`。
2. **基于阈值与堆统计的静默 Context 轮转（Silent Context Recycling）**：
   - 每次热更新完成后，读取 `isolate.heap_statistics()` 与热更计数器 `reload_count`；
   - 当满足以下任一条件时触发静默轮转：
     - `reload_count >= 50`（可配置）；
     - `heap_stats.used_heap_size >= 128 * 1024 * 1024`（128 MB，可配置）；
     - `heap_stats.number_of_detached_contexts >= 8`。
   - **静默轮转流程（开发者完全无感）**：
     1. 冻结一帧渲染输出（`render_frozen = true`，避免视觉闪烁）并抓取当前 `NodeArena` 的完整 `TransientSnapshot`（焦点路径、滚动偏移、`TextInput` 光标/选区与 IME 组合态）；
     2. 创建全新的干净 `Context` 并重新挂载 `V8Buffer`（`__UI_CMD_BUF__` / `__UI_EVT_BUF__`）与宿主回调，清空并重置 `NodeArena` 与新 `Context` 内的 `NodeId` 分配器（防止新旧 `Context` 句柄冲突）；
     3. 在新 `Context` 中加载当前最新 JS 模块并从根组件执行一次完整挂载；
     4. 所有组件的 `Signal` 自动从 **Native Host 的 `HostStateStore`** 瞬间恢复，随后按路径恢复焦点、滚动位置与输入框光标/选区；
     5. 销毁旧 `Context` 并调用 `isolate.low_memory_notification()` 释放内存；
     6. 解冻渲染并提交新帧（典型耗时 < 15 ms）。

### 机制四：Epoch 围栏与 `V8Buffer` 所有权安全红线（ADR-007）

针对高频热重载和长时间开发会话中的两类隐蔽边界故障，冻结以下两条运行时安全红线：

1. **Epoch 围栏（防旧异步回调幽灵写入）**：每次 HMR 事务递增 `hmr_epoch : UInt`。旧模块注册的异步回调、微任务或定时器若在热替换后滞后触发并尝试冲刷命令，Host 在校验 `epoch != current_epoch` 时直接丢弃该过期批次与滞后事件；同时旧 `ReactiveScope::dispose()` 必须即时取消该边界下的所有清理句柄。
2. **`V8Buffer` 归属 `Isolate` 而非 `Context`**：在 `unmbt/v8` 中，`V8Buffer` 底层由 `Isolate` 持有的 `std::shared_ptr<v8::BackingStore>` 支撑。**严禁**对共享命令/事件缓冲调用 `Context::detach_array_buffer`（否则后续 `read_bytes`/`write_bytes` 将触发 `V8Error`）；Context 静默轮转时只需对新 `Context` 重新调用 `attach_global` 即可零拷贝复用同一块底层内存，仅在 `DevHostRuntime::dispose()` 时释放 `V8Buffer`。

---

## 3. 热更新全链路时序与性能目标

| 阶段 | 负责模块 | 目标耗时（中型应用） | 关键优化手段 |
| :--- | :--- | :--- | :--- |
| 源码监听 + Dev HMR 注入 | `dev_host_v8` | < 5 ms | 仅对变更文件做轻量单文件词法/结构扫描，缓存未变文件 AST 摘要 |
| `moon build --target js` 增量编译 | MoonBit 工具链 | 50–150 ms | 增量包构建，保持双端业务包轻量化 |
| V8 模块载入与 Hash Diff | `dev_host_v8` + `mbt-v8` | < 10 ms | `load_esm(..., persist_modules=false)`，直接字节码编译 |
| 局部子树替换 + `V8Buffer` Flush | `ui_protocol` + `engine_core` | < 5 ms | 共享内存零拷贝 + Dirty Bitmask 局部重排 |
| **端到端感知延迟** | 全链路 | **< 200 ms** | 状态、滚动条与焦点完整保留 |
