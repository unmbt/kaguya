# 二进制命令协议与 Bridge 契约（`ui_protocol`）

本规范冻结 `ui_protocol` 包的**单源二进制命令流格式（Command Buffer Wire Format）**、**反向事件派发帧（Event Dispatch Frame）**以及 **`bridge_native.mbt` / `bridge_js.mbt` 双端接口契约**。

---

## 1. 设计原则

1. **单源编解码（Single Source of Truth）**：编码器（`CommandWriter`）与解码器（`CommandReader`）全部由纯 MoonBit 编写于 `packages/ui_protocol`，分别编译到 JS Guest 与 Native Host，杜绝协议漂移。
2. **紧凑小端序二进制**：全部多字节整数与浮点统一采用 **Little-Endian（小端序）** 编码，直接读写 `V8Buffer`（JS 侧 `DataView` / `Uint8Array`，Native 侧 `Bytes` 切片）。
3. **帧末批量提交 + 自动分段冲刷**：单块共享缓冲默认 **4 MiB**；若单次批处理写入即将超出容量（剩余不足写入下一条指令），`CommandWriter` 自动中途调用一次 `__host_flush(offset)` 并归零游标，保证大树首次挂载永不溢出。
4. **代际安全句柄**：所有节点引用采用 64 位打包 `NodeId = (generation: UInt32 << 32) | index: UInt32`（或 MVP 阶段的 `UInt32` 索引 + 独立 `UInt32` 代际校验）。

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
| `0x04` | `REPLACE_SUBTREE` | `old_root_id: u32`, `new_root_id: u32` | HMR 原子替换锚点槽位，保留滚动/焦点映射 |
| `0x10` | `SET_LAYOUT_STYLE` | `prop_mask: u32` + 按位序排列的紧凑字段（`f32`/`u8`） | `DIRTY_LAYOUT \| DIRTY_HIT_TEST` |
| `0x11` | `SET_VISUAL_STYLE` | `prop_mask: u32` + 颜色(`u32 RGBA`)/圆角(`f32`)/透明度(`f32`)等 | `DIRTY_PAINT`（不触发重排！） |
| `0x12` | `SET_TRANSFORM` | `tx: f32`, `ty: f32`, `sx: f32`, `sy: f32`, `rot: f32` | `DIRTY_TRANSFORM \| DIRTY_HIT_TEST` |
| `0x13` | `SET_TRANSITION` | `prop_bits: u32`, `curve_kind: u8`, `p1: f32`, `p2: f32`, `p3: f32` | 配置该节点的渲染线程 Spring/Tween 参数 |
| `0x20` | `SET_TEXT` | `byte_len: u32`, `utf8_bytes[byte_len]` | `DIRTY_TEXT \| DIRTY_LAYOUT \| DIRTY_PAINT` |
| `0x21` | `SET_TEXT_STYLE` | `font_size: f32`, `weight: u16`, `color_rgba: u32`, `align: u8` | `DIRTY_TEXT \| DIRTY_LAYOUT \| DIRTY_PAINT` |
| `0x30` | `BIND_EVENT` | `event_kind: u8`, `handler_id: u32`（`0` 表示解绑） | `DIRTY_HIT_TEST` |
| `0x40` | `MARK_COMPONENT_BOUNDARY` | `comp_id_len: u16`, `comp_id_utf8`, `inst_path_len: u16`, `inst_path_utf8` | 仅 Dev/Inspector 模式记录组件边界锚点 |
| `0x50` | `BEGIN_TX` / `COMMIT_TX` | `tx_id: u32` | HMR 事务起止边界，出错时支持原子回滚 |

> **关键性能细节**：`SET_LAYOUT_STYLE` 与 `SET_VISUAL_STYLE` 严格拆分 Opcode，确保修改背景色/悬停高亮/透明度时**绝对不会误触 Layout 重排**。

---

## 4. 反向事件派发帧（Host → Guest）

写入 `__UI_EVT_BUF__` 后由 Host 调用 `__kaguya_dispatch(handler_id, evt_len)`：

| EventKind (`u8`) | 名称 | Payload 结构 |
| :--- | :--- | :--- |
| `0x01` | `POINTER_DOWN` / `UP` / `MOVE` / `CLICK` | `x: f32`, `y: f32`, `local_x: f32`, `local_y: f32`, `button: u8`, `modifiers: u8` |
| `0x02` | `SCROLL` | `dx: f32`, `dy: f32`, `scroll_x: f32`, `scroll_y: f32` |
| `0x03` | `KEY_DOWN` / `KEY_UP` | `key_code: u32`, `modifiers: u8`, `repeat: u8` |
| `0x04` | `TEXT_INPUT` / `IME_COMMIT` | `byte_len: u32`, `utf8_bytes[byte_len]` |
| `0x05` | `FOCUS_CHANGE` | `focused: u8`（`0` / `1`） |
| `0x06` | `WINDOW_RESIZE` | `width: f32`, `height: f32`, `scale_factor: f32` |

---

## 5. 双端 Bridge 契约（`bridge_native.mbt` vs `bridge_js.mbt`）

`ui_dsl` 只面向 `ui_protocol` 提供的统一抽象操作界面，永不感知底层传输方式：

```moonbit
///| 双端统一的命令发射器接口（ui_protocol）
pub fn alloc_node_id() -> NodeId
pub fn emit_create_node(id : NodeId, kind : NodeKind) -> Unit
pub fn emit_remove_node(id : NodeId) -> Unit
pub fn emit_insert_child(parent : NodeId, child : NodeId, index? : Int = -1) -> Unit
pub fn emit_set_layout(id : NodeId, style : LayoutStyle) -> Unit
pub fn emit_set_visual(id : NodeId, style : VisualStyle) -> Unit
pub fn emit_set_transition(id : NodeId, prop : AnimProp, transition : Transition) -> Unit
pub fn emit_set_text(id : NodeId, content : String) -> Unit
pub fn emit_bind_event(id : NodeId, kind : EventKind, handler_id : HandlerId) -> Unit
pub fn flush_frame() -> Unit
```

### 双端实现差异

- **`bridge_native.mbt`（Release / Native Headless）**：
  - `emit_*` 函数直接内联调用注册在当前线程引擎上下文中的 `EngineSink` 方法，直接写入 `engine_core` 的 SoA Arena；
  - `flush_frame()` 为空操作或仅触发一次本帧脏队列收口，**零序列化、零拷贝、零 V8 依赖**。
- **`bridge_js.mbt`（Dev / JS in `mbt-v8`）**：
  - `emit_*` 函数通过 `CommandWriter` 将紧凑小端序二进制指令追加到 `globalThis.__UI_CMD_BUF__`；
  - 批处理尾声调用 `flush_frame()`，触发一次 `__host_flush(writer.offset)` 并重置 `writer.offset = 8`（预留帧头）。

---

## 6. 协议错误处理与健壮性契约

1. 解码器遇到非法 `Magic`、不支持的 `Version`、截断的 Payload 或未知 `Opcode` 时，**严禁 Panic 崩溃宿主**，必须丢弃当前损坏批次并返回非零错误码，在 Dev 模式下向宿主弹出协议诊断 Overlay。
2. 所有变长字符串/字节段必须先检查 `cursor + len <= buf_len` 边界校验再切片读取。
3. 协议变更必须先在 `ui_protocol/codec_test.mbt` 补充往返与畸形帧测试并同时通过 `--target native` 与 `--target js`。
