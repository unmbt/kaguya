# ADR-003：基于 `V8Buffer` 的单源二进制批量命令流

- **状态**：`Accepted`
- **日期**：2026-12-28
- **关联需求**：`REQ-KGY-PROTO-01`, `REQ-KGY-PROTO-02`, `REQ-KGY-PROTO-03`

## 背景

在 Dev 模式下，Guest（JS）需要频繁通知 Native Host 创建节点、修改样式、更新文本与绑定事件。如果采用传统的逐调用 FFI（每个操作调用一次宿主注册函数）或 JSON 字符串编解码：
- 单次大界面挂载会触发数万次 V8 ↔ C++ ↔ MoonBit 跨界跳转；
- 字符串编码转换与 JSON 解析开销会导致交互掉帧；
- JS 侧与 Native 侧各自维护协议解析代码容易产生字段名与版本漂移。

`unmbt/v8` 已经提供基于 `std::shared_ptr<v8::BackingStore>` 的零拷贝 `V8Buffer`（`Isolate::new_buffer`、`V8Buffer::attach_global`、`V8Buffer::read_bytes`）。

## 决策

1. **单源二进制协议（`packages/ui_protocol`）**：全部 `Opcode`、样式字段位掩码、布局/文本/动画枚举以及小端序 `CommandWriter`/`CommandReader` 全部用纯 MoonBit 实现于 `ui_protocol`，供 Native Host 与 JS Guest 共用同一份代码。
2. **共享内存批处理**：Host 启动时通过 `Isolate::new_buffer(4 MiB)` 分配命令缓冲并 `attach_global(ctx, "__UI_CMD_BUF__")` 暴露给 V8 侧为 `Uint8Array`。JS 侧单帧内所有 UI 变更直接顺序写入该缓冲，帧末（或缓冲区写满前）仅触发**一次** `__host_flush(byte_len)`，由 Host 通过 `V8Buffer::read_bytes` 一次性解码并写入 `engine_core`。
3. **布局与视觉指令拆分**：将 `SET_LAYOUT_STYLE` 与 `SET_VISUAL_STYLE` 设为独立 Opcode，确保颜色/透明度/阴影变化仅触发 `DIRTY_PAINT`，绝不误触重排。
4. **反向事件 + 微任务刷空**：宿主将命中事件编入 `__UI_EVT_BUF__`，调用 `__kaguya_dispatch(handler_id, evt_len)` 后立刻调用 `Context::perform_microtask_checkpoint()`，在同一帧内收口所有派生更新与命令提交。

## 后果与权衡

- **正面收益**：
  - 跨 FFI 次数从每帧 $O(N)$ 降至 $O(1)$（通常仅 1 次）；
  - 零 JSON 解析与零临时大字符串分配；
  - 双端共用一套 MoonBit 编解码代码，编译期保证协议 100% 同步。
- **工程代价与约束**：
  - 需要在 `ui_protocol` 编写严格边界校验与畸形帧防护测试，防止损坏二进制流引发 Native 侧越界访问。
