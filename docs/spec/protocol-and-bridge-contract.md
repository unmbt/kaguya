# 二进制命令协议与 Bridge 契约（`ui_protocol`）

本规范冻结 `ui_protocol` 包的**单源二进制命令流格式（Command Buffer Wire Format）**、**反向事件派发帧（Event Dispatch Frame）**以及 **`bridge_native.mbt` / `bridge_js.mbt` 双端接口契约**。

---

## 1. 设计原则

1. **单源编解码（Single Source of Truth）**：编码器（`CommandWriter`）与解码器（`CommandReader`）全部由纯 MoonBit 编写于 `packages/ui_protocol`，分别编译到 JS Guest 与 Native Host，杜绝协议漂移。
2. **紧凑小端序二进制**：全部多字节整数与浮点统一采用 **Little-Endian（小端序）** 编码，直接读写 `V8Buffer`（JS 侧 `DataView` / `Uint8Array`，Native 侧 `Bytes` 切片）。
3. **帧末批量提交 + 自动分段冲刷**：单块共享缓冲默认 **4 MiB**，自动分段水位线默认 **3 MiB**（`DEFAULT_AUTO_FLUSH_BYTES = 3,145,728`）；当写入缓冲即将触及水位线时，`bridge` 自动中途触发一次 `__host_flush(byte_len)` 并重置批次，保证大树首次挂载永不溢出。
4. **逻辑句柄与引擎内部代际安全分离**：线协议中所有节点引用统一采用紧凑 **32 位逻辑 `NodeId(UInt32)`**（`0` 为非法哨兵）；`engine_core` 内部的 `NodeArena` 通过 `id_to_slot : Map[UInt32, Int32]` 与 `generations : Array[UInt32]` 实现槽位复用与 ABA/UAF 防护，既保持每条命令最紧凑的 4 字节寻址，又确保引擎内部代际安全。

---

## 2. 共享内存缓冲槽位约定（Dev 模式）

Host 在初始化 V8 `Context` 时注册以下全局对象与函数：

| 全局标识 | 类型 | 方向 | 职责 |
| :--- | :--- | :--- | :--- |
| `globalThis.__UI_CMD_BUF__` | `Uint8Array`（`V8Buffer`，默认 4 MiB） | Guest → Host | 存放单帧批量 UI 变更命令流 |
| `globalThis.__UI_EVT_BUF__` | `Uint8Array`（`V8Buffer`，默认 64 KiB） | Host → Guest | 存放宿主派发的输入/窗口/状态同步负载 |
| `globalThis.__host_flush(byte_len: Int32) -> Int32` | `register_value_fn` | Guest → Host | 提交 `[0, byte_len)` 区间命令；返回 `0` 表示成功，非零为协议错误码 |
| `globalThis.__host_state_op(op: Int32, byte_len: Int32) -> Int32` | `register_value_fn` | Guest ↔ Host | 读写 `HostStateStore`（仅组件挂载/HMR 与状态持久化时低频调用，结果回写 `__UI_EVT_BUF__` 并返回字节长） |
| `globalThis.__kaguya_dispatch(handler_id: Int32, evt_len: Int32)` | JS 导出函数（Host 持有 `V8Value`） | Host → Guest | 反向派发命中事件至 Guest 注册的闭包处理器 |
| `globalThis.__kaguya_hmr_swap(manifest_len: Int32)` | JS 导出函数（Host 持有 `V8Value`） | Host → Guest | 触发指定 `ComponentId` 实例集合的局部子树热替换 |

---

## 3. Command Buffer 二进制帧格式

每个批次由一个 **8 字节帧头** + 若干连续 **变长命令记录** 构成：

### 3.1 批次帧头（8 Bytes）

| 偏移 | 大小 | 类型 | 说明 |
| :--- | :--- | :--- | :--- |
| `0` | 2 B | `UInt16` | Magic：`0x4B47`（ASCII `"KG"`） |
| `2` | 1 B | `UInt8` | Protocol Version：当前 `1` |
| `3` | 1 B | `UInt8` | Flags：`bit0 = IS_HMR_TRANSACTION`，`bit1 = COMMIT_TX`，`bit2 = ROLLBACK_TX` |
| `4` | 4 B | `UInt32` | `cmd_count`：本批次包含的命令总条数（用于解码器完整性校验） |

### 3.2 单条命令通用前缀

| 偏移 | 大小 | 类型 | 说明 |
| :--- | :--- | :--- | :--- |
| `+0` | 1 B | `UInt8` | `Opcode` |
| `+1` | 1 B | `UInt8` | `SubFlags` / 保留位 |
| `+2` | 4 B | `UInt32` | `TargetNodeId`（或根/事务操作填 `0`） |
| `+6` | 变长 | Payload | 依 `Opcode` 严格定长或 `u32 len + utf8 bytes` |

### 3.3 核心 Opcode 清单（V1）

| Opcode | 名称 | Payload 结构 | 引擎脏位影响 |
| :--- | :--- | :--- | :--- |
| `0x01` | `CREATE_NODE` | `kind: u8`, `flags: u8`, `component_slot_id: u32` | 分配 Arena 槽位，`DIRTY_LAYOUT \| DIRTY_PAINT` |
| `0x02` | `REMOVE_NODE` | *(无额外负载)* | 从父节点摘除并回收子树与动画轨道，父节点标 `DIRTY_LAYOUT` |
| `0x03` | `INSERT_CHILD` | `child_id: u32`, `index: i32`（`-1` 表示追加到末尾） | 挂载侵入式链表，父节点标 `DIRTY_LAYOUT \| DIRTY_HIT_TEST` |
| `0x04` | `REPLACE_SUBTREE` | *(TargetNodeId = `parent_id`)* `old_root_id: u32`, `new_root_id: u32` | HMR 原子替换锚点槽位，保留滚动/焦点映射 |
| `0x10` | `SET_LAYOUT_STYLE` | `prop_mask: u32` + 按位序排列的紧凑字段（`f32`/`u8`） | `DIRTY_LAYOUT \| DIRTY_HIT_TEST` |
| `0x11` | `SET_VISUAL_STYLE` | `prop_mask: u32` + 颜色(`u32 RGBA`)/圆角(`f32`)/透明度(`f32`)/边框(`f32` + `u32 RGBA`) | `DIRTY_PAINT`（不触发重排！） |
| `0x12` | `SET_TRANSFORM` | `tx: f32`, `ty: f32`, `sx: f32`, `sy: f32`, `rot: f32` | `DIRTY_TRANSFORM \| DIRTY_HIT_TEST` |
| `0x13` | `SET_TRANSITION` | `prop_bits: u32`, `curve_kind: u8`, `p1: f32`, `p2: f32`, `p3: f32` | 配置该节点的渲染线程 Spring/Tween 参数 |
| `0x20` | `SET_TEXT` | `byte_len: u32`, `utf8_bytes[byte_len]` | `DIRTY_TEXT \| DIRTY_LAYOUT \| DIRTY_PAINT` |
| `0x21` | `SET_TEXT_STYLE` | `font_size: f32`, `weight: u16`, `color_rgba: u32`, `align: u8` | `DIRTY_TEXT \| DIRTY_LAYOUT \| DIRTY_PAINT` |
| `0x30` | `BIND_EVENT` | `event_kind: u8`, `handler_id: u32`（`0` 表示解绑） | `DIRTY_HIT_TEST` |
| `0x40` | `MARK_COMPONENT_BOUNDARY` | `comp_id_len: u16`, `comp_id_utf8`, `inst_path_len: u16`, `inst_path_utf8` | 仅 Dev/Inspector 模式记录组件边界锚点 |
| `0x41` | `SET_TEST_ID` | `byte_len: u32`, `utf8_bytes[byte_len]` | 绑定 Headless / Inspector 查询用 `test_id` 索引 |
| `0x50` | `BEGIN_TX` | `tx_id: u32` | HMR 事务起始边界，触发引擎保存回滚快照 |
| `0x51` | `COMMIT_TX` | `tx_id: u32` | HMR 事务提交边界，确认变更生效 |

> **关键性能细节**：`SET_LAYOUT_STYLE` 与 `SET_VISUAL_STYLE` 严格拆分 Opcode，确保修改背景色/悬停高亮/透明度时**绝对不会误触 Layout 重排**。

---

## 4. 反向事件派发帧（Host → Guest）

写入 `__UI_EVT_BUF__` 后由 Host 调用 `globalThis.__kaguya_dispatch(handler_id, evt_len)`：

| EventKind (`u8`) | 名称 | 对应 `EventFrame` 变体与 Payload 结构 |
| :--- | :--- | :--- |
| `0x01` / `0x02` / `0x03` / `0x04` | `PointerDown` / `PointerUp` / `PointerMove` / `Click` | `Pointer`: `x: f32`, `y: f32`, `local_x: f32`, `local_y: f32`, `button: u8`, `modifiers: u8` |
| `0x05` | `Scroll` | `Scroll`: `dx: f32`, `dy: f32`, `scroll_x: f32`, `scroll_y: f32` |
| `0x06` / `0x07` | `KeyDown` / `KeyUp` | `Key`: `key_code: u32`, `modifiers: u8`, `repeat: u8` |
| `0x08` / `0x09` | `TextInput` / `ImeCommit` | `Text`: `byte_len: u32`, `utf8_bytes[byte_len]` |
| `0x0A` | `FocusChange` | `Focus`: `focused: u8`（`0` / `1`） |
| `0x0B` | `WindowResize` | `WindowResize`: `width: f32`, `height: f32`, `scale_factor: f32` |

---

## 5. 多端 Bridge 契约（`bridge_native.mbt` / `bridge_js.mbt` / `bridge_wasm.mbt`）

`ui_dsl` 只面向 `ui_protocol` 提供的统一抽象操作界面，永不感知底层传输方式：

```moonbit
///| 全端统一的命令发射器接口（packages/ui_protocol）
pub fn alloc_node_id() -> NodeId
pub fn emit_create_node(id : NodeId, kind : NodeKind, flags? : Byte = b'\x00', component_slot_id? : UInt32 = 0U) -> Unit
pub fn emit_remove_node(id : NodeId) -> Unit
pub fn emit_insert_child(parent : NodeId, child : NodeId, index? : Int32 = -1) -> Unit
pub fn emit_replace_subtree(parent : NodeId, old_root : NodeId, new_root : NodeId) -> Unit
pub fn emit_set_layout(id : NodeId, style : LayoutStyle) -> Unit
pub fn emit_set_visual(id : NodeId, style : VisualStyle) -> Unit
pub fn emit_set_transform(id : NodeId, transform : Transform2D) -> Unit
pub fn emit_set_transition(id : NodeId, prop_bits : UInt32, transition : Transition) -> Unit
pub fn emit_set_text(id : NodeId, content : String) -> Unit
pub fn emit_set_text_style(id : NodeId, style : TextStyle) -> Unit
pub fn emit_bind_event(id : NodeId, kind : EventKind, handler_id : HandlerId) -> Unit
pub fn emit_component_boundary(id : NodeId, component_id : String, instance_path : String) -> Unit
pub fn emit_set_test_id(id : NodeId, test_id : String) -> Unit
pub fn emit_begin_tx(tx_id : UInt32) -> Unit
pub fn emit_commit_tx(tx_id : UInt32) -> Unit
pub fn flush_frame() -> Int32
```

### 各目标实现差异

- **`bridge_native.mbt`（Release / Native Headless）**：
  - 支持 `set_direct_sink((Command) -> Unit)` 与 `set_batch_sink((Bytes) -> Int32)` 两种路由；Release / Direct 路径直接调用 `engine_core` 的 `NodeArena::apply_command`，**零序列化、零拷贝、零 V8 依赖**；Batched 路径可在 Native 单测中直接验证二进制编码等价性。
- **`bridge_js.mbt`（Dev / JS in `mbt-v8`）**：
  - `emit_*` 通过 `CommandWriter` 将紧凑小端序二进制指令追加到 `globalThis.__UI_CMD_BUF__`；
  - 达到 `DEFAULT_AUTO_FLUSH_BYTES` 水位线或帧末调用 `flush_frame()` 时，触发一次 `__host_flush(byte_len)` 并重置批次缓冲。
- **`bridge_wasm.mbt`（`wasm` / `wasm-gc` 回退）**：
  - 提供纯内存命令缓冲实现，保证根模块双端纯包始终通过 `moon check --target all`。

---

## 6. 协议错误处理、事件过滤与演进契约（ADR-007）

1. 解码器遇到非法 `Magic`、不支持的 `Version`、截断的 Payload 或未知 `Opcode` 时，**严禁 Panic 崩溃宿主**，必须丢弃当前损坏批次并返回非零错误码，在 Dev 模式下向宿主弹出协议诊断 Overlay。
2. 所有变长字符串/字节段必须先检查 `cursor + len <= buf_len` 边界校验再切片读取。
3. **超大单条负载防护**：`bridge` 除在水位线（`DEFAULT_AUTO_FLUSH_BYTES`）前自动分段冲刷外，写入任意指令前必须检查 `offset + needed <= buf_cap`；遇到超过单帧缓冲阈值的超大字符串/数据块（如 > 2 MiB 文本）时，走先冲刷缓冲 + 分块或专用宿主调用通道，严禁越界写 `V8Buffer`。
4. **事件零订阅不回传原则**：`engine_core` 仅向 `__UI_EVT_BUF__` 编码目标节点已通过 `BIND_EVENT` 显式订阅的事件类型；未订阅的 `PointerMove` / Hover 事件完全在 Native 侧更新 `inter_state` 并标 `DIRTY_PAINT`，零 V8 唤醒。
5. **协议 V2 演进预留（Epoch 围栏）**：当前 V1 帧头保持 8 字节向后兼容；后续演进至 V2 帧头时在 `cmd_count` 后追加 `epoch: UInt32`（12 字节帧头）以支持线协议级过期 HMR epoch 命令丢弃，并同步在 `ui_protocol/codec_test.mbt` 补充双端往返与畸形帧测试。
6. 协议变更必须先在 `ui_protocol/codec_test.mbt` 补充往返与畸形帧测试并同时通过 `--target native` 与 `--target js`。
