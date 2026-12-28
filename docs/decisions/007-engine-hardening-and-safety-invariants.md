# ADR-007：引擎 $O(\Delta)$ 性能硬化、Uber-Quad 渲染精度与 HMR/响应式运行期安全不变量

- **状态**：`Accepted`
- **日期**：2026-12-28
- **关联需求**：`REQ-KGY-ENGINE-06`, `REQ-KGY-REACT-04`, `REQ-KGY-HMR-05`

## 背景

在完成 Phase 0 ~ Phase 2.5 核心闭环后，结合对 `mygo`、`rune`、`unmbt/mbt-v8` 及原生图形后端（D3D11 / OpenGL / Metal）的深度复盘，我们识别出多类在大规模节点树（3,000+ 行）、高 DPI 显示、长时间 Dev HMR 会话与边界异常场景下极易暴露的工程隐患：

1. **布局与树操作盲区**：`show`/`for_each`/`hmr_boundary` 若引入实体容器盒会破坏父级 Flex/Grid 布局；缺少紧约束重排边界（Relayout Boundary）会导致固定尺寸容器内叶子文本变更仍冒泡重排到根节点；帧中途直接回收节点存在悬垂读风险；
2. **高频交互与空闲恢复抖动**：鼠标悬停/按下等纯视觉交互态若每次都跨越 V8 边界会引入不必要抖动；窗口长时间空闲后触发新弹簧动画若未对齐时钟，首帧会把空闲时长灌入 `dt` 导致动画跳变；
3. **渲染精度与异常窗口状态**：缺少解析外阴影、HiDPI 双边界像素对齐与预乘 Alpha 规范容易出现发虚或暗边；Windows 最小化时 `0x0` 像素尺寸若不拦截会触发 Swapchain 断言失败；
4. **长会话 HMR 与响应式误用**：热替换后旧 epoch 异步回调/定时器可能造成幽灵写入；重命名/删除 Signal 后 `HostStateStore` 孤儿槽位会缓慢累积；Run-once 模型下在组件顶层直接调 `Signal::get()` 或在 `use_effect` 内循环写自身依赖缺乏及时诊断护栏。

同时，我们也重新评估了“是否将已落地的零 SDK 原生平台层替换为 SDL3 + `sokol_gfx`”以及“是否将 `-> Node` 返回值 DSL 改为隐式栈 `-> Unit` 闭包”。

## 决策

### 1. 吸收并冻结四组引擎与运行期安全硬化机制（作为 Phase 3 演进契约）

1. **Retained Tree $O(\Delta)$ 硬化（吸收 `mygo` 核心设计）**：
   - 引入透明控制流节点 `NodeKind::Group`（类 `display: contents`），Layout 展平遍历子节点流，不引入额外盒模型；
   - 引入紧约束重排边界 `FLAG_TIGHT`（仅当主轴与交叉轴均由外部确定且无反向内容依赖时置位，样式变更时无条件清零重算），拦截 `DIRTY_LAYOUT` 向上冒泡并转入 `tight_dirty` 队列；
   - 引入帧末延迟回收队列 `retired`（帧中仅标 `FLAG_REMOVED`，Present 结束后统一清侧表、回收动画轨道、递增 `generations` 并归还 `free_list`）；
   - 在 `[2. Event]` 阶段由 `engine_core` 原生维护 `inter_state`（`hover`/`pressed`/`focused`/`disabled`），纯视觉态变更直接标 `DIRTY_PAINT` 并可触发原生弹簧，零 V8 往返；
   - 细分 `DIRTY_TEXT_SHAPE` / `DIRTY_TEXT_WRAP` / `DIRTY_SCROLL` 并支持洁净子树 Quad 切片复用与冷字段稀疏侧表。

2. **确定性 7 阶段帧生命周期与动画精度硬化（吸收 `rune` 核心设计）**：
   - 明确 `[1. Input] -> [2. Event] -> [3. Reactive] -> [4. Layout] -> [5. Spring] -> [6. Paint] -> [7. Present]` 统一管线；
   - 空闲零开销跳过：`(dirty[root] & WORK_MASK) == 0 && active_tracks == 0 && !force_redraw` 时直接跳过整帧；
   - `catch_up` 时钟对齐：事件与 Reactive 执行前将动画时钟对齐到当前 `frame_time_ns`，新启动轨道首帧 `dt = 0`（或钳制至单帧），杜绝空闲后跳变；
   - 在既有 `Transition::Spring(stiffness, damping, mass)` 之上补充语义化构造 `Transition::spring_duration(duration_s, bounce)` 与 `HeadlessApp::settle(max_frames)`。

3. **Uber-Quad GPU 渲染精度与健壮性硬化**：
   - 在既有单管线实例化 Uber-Quad（`gpu_batch.mbt` + `gpu_backend.c`）中扩展解析高斯外阴影（`erf` 近似，零多 Pass 模糊纹理）与 `ImageRGBA` 图元；
   - 严格区分逻辑坐标（Layout 全链路 DIP）与物理像素（Paint/Scissor 发射边界统一乘以 `scale` 并执行双边界像素对齐 Two-Edge Pixel Snapping）；统一使用预乘 Alpha 混合（`ONE, ONE_MINUS_SRC_ALPHA`）；
   - 原生窗口与 Swapchain 在 `pixel_w <= 0 || pixel_h <= 0`（最小化/折叠）时直接跳过渲染提交，D3D11 Resize 前严格释放旧 RTV。

4. **HMR 与 `ui_reactive` 运行期安全护栏（吸收 `mbt-v8` 与 `mygo` 经验）**：
   - **Epoch 围栏**：引入 `hmr_epoch` 编号并随命令/事件帧校验，丢弃过期 epoch 的滞后异步命令与事件；
   - **`HostStateStore` 孤儿槽位 GC**：记录每条 `StateEntry.last_epoch`，HMR 提交后清理 `last_epoch + 2 < current_epoch` 的废弃槽位；
   - **`V8Buffer` 所有权红线**：明确 `V8Buffer` 归属 `Isolate` 而非 `Context`，严禁调用 `Context::detach_array_buffer`，Context 静默轮转时直接对新 `Context` 重新 `attach_global` 零拷贝复用；
   - **完整瞬态状态快照**：HMR 与 Context 轮转期间快照并恢复焦点路径、滚动偏移以及 `TextInput` 光标位置、选区范围与 IME 组合态；
   - **响应式诊断护栏**：Dev/Headless 下检测组件顶层无追踪读 `Signal::get()`、读取已销毁 `Memo`，并在 Batch Scheduler 设置 `MAX_FLUSH_PASSES = 32` 环路中断保护（触发 Error Overlay）。

### 2. 明确不采用的外部方案与保留既有优势

1. **不替换为 SDL3 + `sokol_gfx`**：Kaguya 在 Phase 2.5 已落地零额外 SDK/`-devel` 依赖的原生窗口与 GPU 2D 后端（Windows D3D11/GL3.3/GDI + ClearType/IMM32，Linux GLX GL3.3/EGL GLES3/X11 + `dlopen` Fontconfig/FreeType2/XIM，且具备 GPU 回读 PNG 像素级校验），引入 SDL3 会破坏零系统开发包依赖与极简构建优势；保留现有 `platform_window` + `gpu_backend.c` 路线，仅吸收其解析阴影、双边界像素对齐、预乘 Alpha 与 `0x0` Resize 保护等算法与工程经验。
2. **不改写 `-> Node` 返回值 DSL 为隐式栈 `-> Unit` 闭包**：现有 `-> Node` + `children=[...]` 与带参组件类型安全间接槽（Typed Indirection Slot）已在 Phase 1–2.5 全目标稳定通过，静态类型组合清晰且无需隐式父栈上下文，继续沿用并辅以透明 `NodeKind::Group` 消除控制流多余盒模型。

## 后果与权衡

- **正面收益**：
  - 将大树单点更新从“冒泡至根重排”进一步压缩到严格局部 $O(\Delta)$（3,000 行改单行文本仅重排 `<= 4` 个节点）；
  - 彻底堵住空闲后动画跳变、窗口最小化崩溃、过期 epoch 幽灵回调、状态库孤儿泄漏与 Run-once 误用等生产级暗坑；
  - 保护已验收的零 SDK 平台层与双端 API 稳定性，避免推倒重来。
- **工程代价与约束**：
  - `FLAG_TIGHT` 边界判定必须保守并配合样式变更清零与回归单测，严禁误判导致 `Auto` 尺寸父容器未撑开；
  - 新增 `Epoch` 字段升级协议帧头时需同步更新 `ui_protocol/codec_test.mbt` 与 `dev_host_v8` 双端测试。
