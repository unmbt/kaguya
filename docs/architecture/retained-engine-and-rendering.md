# 保留式引擎、渲染管线与 Headless 虚拟时钟

本章阐述 `ui_reactive` 与 `engine_core` 的内部工作机制：如何以 **Run-once 视图构建 + SoA 扁平 Arena + 位掩码脏标记 + 渲染线程弹簧动画 + Headless 虚拟时钟** 实现稳态帧零分配、120Hz 顺滑动画与确定性测试体验。

---

## 1. Run-once 细粒度响应式模型（`ui_reactive`）

传统 VDOM 框架在状态变更时会重新执行组件函数，构造整棵虚拟树并进行 $O(N)$ Diff。Kaguya 吸收 MyGo 与 Vue 3 的核心优势：

- **组件函数仅在挂载（或该组件 HMR）时执行一次**；
- 动态属性绑定（如 `text_dyn(fn() { ... })`、`style_dyn(...)`）和条件/列表原语（`show`、`for_each`）向相关 `Signal[T]` 注册细粒度 `Effect`；
- **Push-Pull 懒求值 + 动态依赖清理（ADR-006）**：当 `count.set(42)` 被调用时，仅将下游 `Memo` 标脏（`Dirty` / `Check`）并将受影响的 `Effect` 入队由 **Batch Scheduler** 在批次末尾去重执行；`Memo` 在被读取时按需惰性重算并以结构 `Eq` 截断无变化传播（任意深层钻石依赖严格 0 Glitch）；每次重跑自动解绑失效的条件分支旧依赖，避免动态分支泄漏；
- 每次状态更新的计算和命令发射复杂度严格为 **$O(\Delta)$**（仅与变更属性数量成正比，与界面总节点数 $N$ 无关）。

```text
count.set(n + 1)
   │
   ▼  O(1) 标记下游
doubled (Memo) ──► text_dyn Effect ──► Bridge::set_text(node_id, "42 (x2 = 84)")
                                              │
                                              ▼  不重跑 counter()，不动兄弟节点
                                     engine_core 仅标脏该文本节点的 TEXT | LAYOUT 位
```

### 作用域清理（`ReactiveScope`）、Effect 单轮清理与 `Context[T]`

每个组件实例、条件分支（`show`）与列表项（`for_each`）都拥有一个树形 `ReactiveScope`（记录父作用域链）：
- **Scope 卸载清理**：在组件/分支顶层创建的 `Memo`、`Effect` 与 `on_cleanup` 回调注册到当前 `ReactiveScope`，当分支切换、列表项移除或组件执行 HMR 子树替换时调用 `scope.dispose()` 一次性解除所有上游订阅并回收事件 `HandlerId`；
- **Effect 单轮清理**：在 `use_effect` 回调内部调用 `on_cleanup` 时，清理函数绑定到本次 Effect 执行轮次，在**下一次 Effect 重跑之前**及 **Effect 销毁时**自动逆序执行，防止定时器或临时订阅累积；
- **无追踪读取与上下文注入**：提供 `untracked(f)` 临时关闭依赖追踪，以及沿 `ReactiveScope` 父子链向上查找的 `create_context` / `provide` / `use_context`（用于动态 Theme、i18n 等跨层配置注入）。

### 运行期护栏与误用诊断（Dev / Headless 模式，ADR-007）

Run-once 细粒度响应式在工程实践中存在三类典型误用，框架在 Dev 与 Headless 模式下内置主动诊断护栏（Release 零开销）：

1. **组件顶层无追踪读告警（Untracked Read Guard）**：若用户在组件构造作用域顶层直接写 `text("Count: \{count.get()}")`（此时 `current_scope != None && current_observer == None`），该文本只会求值一次且后续静默不更新。Dev/Headless 下 `Signal::get()` 检测到该状态立即打印诊断日志并定位组件名，提示改用 `text_dyn(fn() { ... })` 或显式 `count.peek()`。
2. **已销毁 `Memo` 读取检测（Disposed Memo Guard）**：若子分支内创建的 `Memo` 被泄露到外部闭包，在 `show` / `for_each` 卸载后继续读取会拿到过期缓存。`Memo` 维护 `disposed : Bool` 标志，Dev/Headless 下读取已销毁 `Memo` 立即发出告警。
3. **副作用循环依赖熔断（`MAX_FLUSH_PASSES = 32`）**：若 `use_effect` 内部无条件写回自身订阅的 `Signal`，Batch Scheduler 在单帧内达到 `MAX_FLUSH_PASSES = 32` 轮仍未收敛时立即中断批处理并输出循环依赖诊断（Dev 模式下触发 Error Overlay），杜绝死循环卡死宿主。

---

## 2. 数据导向内存布局：SoA 扁平 Arena（`engine_core`）

借鉴 Rune 的数据导向设计（Data-Oriented Design），`engine_core` 不使用分散的堆对象指针树，而是以 **代际句柄（Generational `NodeId` = `index: UInt32` + `generation: UInt32`）** 索引一组并行的 **SoA（Structure of Arrays）扁平数组**：

```text
NodeArena (SoA Flat Arrays)
├── generations   : Array[UInt32]       # 防悬挂句柄校验
├── parent        : Array[Int32]        # 父节点索引 (-1 表示根)
├── first_child   : Array[Int32]        # 侵入式链表，零 Array[Node] 小对象分配
├── next_sibling  : Array[Int32]
├── node_kind     : Array[NodeKind]     # Box / Text / Image / Scroll / Custom
├── dirty_self    : Array[UInt32]       # 本节点脏位掩码
├── dirty_subtree : Array[UInt32]       # 子树聚合脏位掩码（剪枝关键）
├── style_target  : Array[StyleRecord]  # 视图声明的目标样式
├── style_current : Array[StyleRecord]  # 动画插值后的当前呈现样式
├── layout_rect   : Array[Rect]         # 计算后的 (x, y, width, height)
├── text_payload  : Array[TextSlot]     # 文本内容 + Shaping / Line-Break 缓存句柄
└── free_list     : Array[UInt32]       # 空闲槽位复用栈（稳态帧零分配）
```

### 工程收益

1. **缓存局部性极佳**：Layout 遍历只触碰 `parent`/`first_child`/`style_current`/`layout_rect` 等紧凑数组，Paint 遍历只触碰 `layout_rect`/`style_current`/`text_payload`，CPU Cache Miss 大幅降低。
2. **稳态帧零分配**：节点的增删复用 `free_list` 槽位；侵入式父子/兄弟索引避免每个节点单独维护小数组；稳态交互（如文字修改、颜色过渡、滚动偏移）全程不触发堆分配。
3. **代际安全**：旧命令或失效事件若携带已回收的 `NodeId`，`generation` 校验不通过直接安全忽略，杜绝 UAF 或误写复用槽位。

### Phase 3 SoA 演进硬化（吸收 `mygo` / `rune` 经验，ADR-007）

在既有 SoA `NodeArena` 之上，Phase 3 按以下五项不变量持续硬化大树性能与内存安全：

1. **透明控制流节点 `NodeKind::Group`（类 `display: contents`）**：`show`、`for_each` 与 `hmr_boundary` 在 Retained Tree 中作为透明分组锚点存在；布局器按逻辑流子节点（`first_flow_child` / `next_flow_child`）将其展平，既保留精确子树替换锚点，又不产生额外盒模型破坏父级 Flex/Grid 排版。
2. **延迟回收队列（Deferred Retirement）**：帧中途（Event / Reactive 阶段）移除的节点仅标记 `FLAG_REMOVED` 并推入 `retired` 队列，待本帧 `Present` 结束后统一清理冷侧表、回收关联动画轨道、递增 `generations[slot]` 并归还 `free_list`，彻底消除帧内 Paint/HitTest 悬垂读取。
3. **热冷字段分离（Sparse Cold Side Tables）**：高频访问的拓扑、脏位、标志、交互态与布局矩形保留在主 SoA 数组；文本扩展（`text_ext`）、滚动状态（`scroll_ext`）与输入框光标/IME 扩展（`input_ext`）按节点稀疏存放，普通 `Box` 节点零冷数据分配。
4. **原生交互态直处（`inter_state`: `hover` / `pressed` / `focused` / `disabled`）**：在 `[2. Event]` 阶段命中测试后直接更新目标节点 `inter_state` 并标记 `DIRTY_PAINT`（以及可选原生颜色/缩放弹簧），**纯视觉态反馈不往返 V8、不回调用户视图函数**。
5. **洁净子树 Quad 切片复用**：为每个子树记录上一帧发射的 `(quad_start, quad_count, last_paint_x, last_paint_y)`；当子树洁净或仅因父滚动/位移产生整体平移时，直接拷贝复用并做整像素偏移，避免重复构造图元。

---

## 3. 位掩码脏标记（Dirty Bitmask）与剪枝遍历

每个节点维护两个 32 位掩码：`dirty_self`（自身脏位）与 `dirty_subtree`（子树任意后代的脏位并集）：

| 位掩码常量 | 位值 | 触发场景 | 需要执行的管线阶段 |
| :--- | :--- | :--- | :--- |
| `DIRTY_NONE` | `0x00` | 干净节点 | **完全跳过整棵子树** |
| `DIRTY_PAINT` | `0x01` | 背景色、透明度、圆角、阴影、边框颜色变更 | 仅重绘（跳过 Layout 与 Text Shaping） |
| `DIRTY_TRANSFORM` | `0x02` | 平移/缩放/旋转变换、滚动偏移变化 | 更新合成变换矩阵 + 重绘（跳过 Layout） |
| `DIRTY_TEXT` | `0x04` | 文本内容、字号、字重变更 | 重新文本 Shaping/换行 → 可能连带触发 `DIRTY_LAYOUT` |
| `DIRTY_LAYOUT` | `0x08` | 宽高、Padding、Gap、Flex/Grid 属性、子节点增删 | 局部重排（Layout）→ 重绘 |
| `DIRTY_ANIMATION` | `0x10` | 节点上存在活跃的 Spring/Tween 动画轨道 | 每帧驱动物理步进 → 写入 `DIRTY_PAINT` 或 `DIRTY_TRANSFORM` / `DIRTY_LAYOUT` |
| `DIRTY_HIT_TEST` | `0x20` | 几何位置、裁剪区或交互句柄变更 | 刷新命中测试空间索引 |

### 向上冒泡、向下剪枝与紧约束重排边界（Relayout Boundary）

- **标记阶段（Mark）**：修改属性时设置目标节点的 `dirty_self |= flags`，并沿 `parent` 链向上传播 `dirty_subtree |= flags`，一旦遇到已包含所有 `flags` 的祖先立即停止冒泡（均摊 $O(1)$）。
- **消费阶段（Flush Frame）**：布局和绘制遍历在进入任意子树前检查 `(dirty_self | dirty_subtree) & PHASE_MASK == 0`，若为真直接跳过整棵子树。
- **紧约束重排边界（`FLAG_TIGHT`，Phase 3 硬化，ADR-007）**：
  - 当某节点的**主轴与交叉轴尺寸均由外部确定**（显式 `Px` 或受限 `Fill` / `Scroll` 视口）且不反向依赖子内容尺寸时，标记 `FLAG_TIGHT`；
  - 后代触发 `DIRTY_LAYOUT` 冒泡至 `FLAG_TIGHT` 边界时，**剥离 `DIRTY_LAYOUT` 的继续向上传播**，仅将该边界节点加入 `tight_dirty` 局部队列，从而在 3,000 行列表中修改单行文本时仅重排 `<= 4` 个节点而非冒泡至根；
  - **防误判边界条件**：任一轴为 `Auto` 或存在依赖子内容的 `min/max` 约束时严禁置位 `FLAG_TIGHT`；样式变更时无条件清零 `FLAG_TIGHT` 并在下次 Layout 重算。
- **脏位细分演进（Phase 3）**：在已有 Tier-1 Shaping / Tier-2 Line-Break 双层文本缓存基础上，将 `DIRTY_TEXT` 进一步细分为 `DIRTY_TEXT_SHAPE`（文本/字号/字重变更）与 `DIRTY_TEXT_WRAP`（仅可用宽度变化，跳过 Shaping）并新增 `DIRTY_SCROLL`（仅平移子 Quad 与更新裁剪，跳过 Layout）。

---

## 3.5 确定性 7 阶段帧生命周期与空闲零开销策略（ADR-007）

无论在真实桌面窗口循环还是 Headless 虚拟时钟测试中，每一帧严格按以下 7 个有序阶段推进：

```text
[1. Input] -> [2. Event] -> [3. Reactive] -> [4. Layout] -> [5. Spring] -> [6. Paint] -> [7. Present]
```

1. **Input**：原生平台层批量拉取本帧 OS 输入事件（鼠标/键盘/滚轮/IME/Resize）；空闲期休眠等待事件，动画期按刷新率推进；同步更新真实/虚拟时钟 `frame_time_ns`。
2. **Event**：执行 `catch_up` 时钟对齐（见下文），基于上一帧命中索引完成 HitTest；内置交互态（`hover`/`pressed`/`focused`）直接更新 `inter_state` 并标脏 `DIRTY_PAINT`；仅对订阅了对应 `HandlerId` 的节点派发业务回调（Dev 模式下批量写入 `__UI_EVT_BUF__` 唤醒 V8）。
3. **Reactive**：在 Batch Scheduler 中按 Push-Pull 规则收敛被唤醒的 `Memo`/`Effect`，将变更写入 `NodeArena`（Dev 模式经 `__UI_CMD_BUF__` 帧末单次 Flush 回放）。
4. **Layout**：仅遍历存在 `DIRTY_LAYOUT` 的子树与 `tight_dirty` 局部边界队列；依次更新 Tier-1 Shape / Tier-2 Wrap 缓存与 Flexbox/Grid 几何坐标（全链路使用逻辑坐标 DIP），随后刷新 HitTest 索引。
5. **Spring**：独立于视图与 JS 推进 `AnimationTrackArena` 的 120Hz 物理弹簧/缓动轨道，写入 `style_current` 并标脏对应视觉/变换位；收敛轨道自动休眠回收。
6. **Paint**：遍历脏子树生成 `DisplayList` / 实例化 `GpuQuad` 批次（洁净子树复用切片），并在发射阶段统一将 DIP 坐标乘以 `scale` 执行物理像素对齐与硬件 Scissor 裁剪。
7. **Present**：提交单次 GPU 实例化 Pass（或离屏软件光栅），完成后统一回收 `retired` 延迟销毁队列。

### 两项关键运行时不变量

- **空闲零开销跳过（Idle Zero-Work Skip）**：帧循环在进入 Layout/Paint/Present 前检查 `(dirty_self[root] | dirty_subtree[root]) & WORK_MASK == 0 && active_tracks == 0 && !force_redraw`；若成立则直接跳过整帧（0% CPU、0 次 GPU 提交）。
- **空闲恢复 `dt` 尖峰防护（`catch_up` 时钟对齐）**：若窗口空闲 5 秒后点击按钮启动新弹簧，直接用 `now - last_frame_time` 作为首帧 `dt` 会导致动画瞬间跳变到终点。必须在 `[2. Event]` 与 `[3. Reactive]` 之前将动画时钟对齐至当前 `frame_time_ns`，使新创建的轨道以 `t0 = frame_time_ns` 起步、首帧采样 `dt = 0`（或单帧上限），彻底消除跳变。

---

## 4. 渲染线程独立动画轨道（Decoupled 120Hz Springs）

借鉴 Rune 的核心理念：**动画彻底脱离视图代码与 JS/Signal 线程**。

```text
视图代码 (ui_dsl)                             engine_core (Retained Animation Tracks)
─────────────────                             ───────────────────────────────────────
box(                                          1. 收到 style_target 更新 (x: 0 → 240)
  bg=if active { Blue } else { Gray },        2. 自动为开启了 transition 的属性创建/重定向
  offset_x=if active { 240.0 } else { 0.0 },     SpringTrack (保留当前瞬时速度 v，丝滑打断)
  animate=Transition::spring(                 3. 每帧 VSync (60/120Hz) 仅在 Native 引擎推进：
    stiffness=280.0, damping=24.0                x(t+dt), v(t+dt) = rk4_spring_step(x, v, target, dt)
  ),                                          4. 直接写入 style_current + 标记 DIRTY_TRANSFORM
)                                             5. 绝不回调 JS / V8，绝不触发组件重跑
```

### SoA 动画轨道表（`AnimationTrackArena`，稳态零分配）

为保证 120Hz 动画推进与打断全程遵守**稳态零堆分配**（红线 #5），活跃动画轨道同样以扁平 SoA 数组存储在 `engine_core` 内部，而不是为每个动画属性堆分配独立闭包或对象：

```text
AnimationTrackArena (SoA Flat Arrays)
├── node_slot     : Array[Int32]   # 目标节点在 NodeArena 中的槽位
├── node_gen      : Array[UInt32]  # 代际校验，防止误写已复用槽位
├── prop_tag      : Array[Byte]    # OffsetX / OffsetY / Scale / Opacity / BgColor / Radius ...
├── curve_kind    : Array[Byte]    # Spring / Tween(Linear, EaseIn, EaseOut, EaseInOut)
├── current       : Array[Float]   # 当前插值（颜色属性展开为 4 通道或线性 sRGB 槽）
├── velocity      : Array[Float]   # 当前瞬时速度（弹簧打断时完整保留）
├── target        : Array[Float]   # 视图最新声明的目标值
├── param_a/b/c   : Array[Float]   # Spring: (stiffness, damping, mass) | Tween: (elapsed, duration, start)
├── active_indices: Array[Int32]   # 紧凑活跃轨道索引表（每帧仅线性扫活跃项，静止时长度为 0）
└── free_list     : Array[Int32]   # 空闲轨道复用栈
```

### 关键特性与生命周期闭环

- **物理可打断（Interruptible）**：目标值在动画中途变化时，按 `(node_slot, prop_tag)` 命中现有活跃轨道并直接改写 `target`，完整保留当前 `current` 与 `velocity`（Velocity Preservation），绝不跳变或归零重来。
- **语义化弹簧参数（Phase 3 扩展）**：在既有物理参数 `Transition::Spring(stiffness, damping, mass)` 之外，补充 SwiftUI / Rune 风格的 `Transition::spring_duration(duration_s, bounce)` 便捷构造（`bounce ∈ [-1.0, 1.0]`，自动换算等价阻尼参数或解析闭式求值），降低调参心智成本。
- **确定性步进与 `catch_up` 防跳变**：积分器接收显式 `dt_ms` 参数，在真实窗口下先执行 `catch_up` 时钟对齐再接入 VSync 时钟，在 Headless 测试中接入**虚拟时钟**，保证动画中间帧 100% 可断言、可截图回归。
- **自动休眠**：当速度与误差均低于静止阈值（`|x - target| < ε && |v| < ε_v`）时吸附至目标值，从 `active_indices` swap-remove 并压回 `free_list`，同时清除节点 `DIRTY_ANIMATION` 位（静止界面 0% CPU/GPU 占用）。
- **节点销毁与 HMR 替换清理**：`REMOVE_NODE` 回收子树时同步将关联轨道归还 `free_list`；HMR `REPLACE_SUBTREE` 替换子树时自动清理旧节点孤立轨道，并由 `node_gen` 兜底杜绝陈旧轨道误写复用槽位。

---

## 5. 布局、文本与渲染后端分层演进

为避免初期被底层图形与排版细节拖垮进度，`engine_core` 通过内部 Trait 接口解耦三大子系统，按阶段演进：

1. **布局引擎（Layout Engine）**：
   - **Phase 1**：极简 Flexbox 子集（支持 `column`/`row`/`gap`/`padding`/`align`/`justify`/`flex_grow`），快速跑通闭环；
   - **Phase 2+**：纯 MoonBit Flexbox + 2D Grid 布局器（`packages/engine_core/layout.mbt`），并在 `measure_slot` 中对宽/高均为确定尺寸（显式 `Px` 或有效 `Fill` 约束）的节点执行 $O(1)$ 测量短路，消除深层网格/卡片树在 `advance` 阶段的 $O(2^d)$ 重复递归测量，同时保持 `NODE_FLAG_TIGHT` 紧约束边界与 `nodes_laid_out` 统计语义完全不变。
2. **文本与字形排版（Text & Glyph Engine）**：
   - **Phase 1**：内置零依赖 5x7 ASCII 位图字库，确保 Headless 与跨平台（Native / JS / Wasm-GC）像素确定性；
   - **Phase 2**：在 `engine_core` 落地 **Tier-1 Shaping 缓存与 Tier-2 Line-Breaking 缓存严格分离**（窗口缩放时只重算断行，0 次重做 Shaping）、CJK/Emoji/BiDi 排版、IME 候选框锚点，以及可插拔 **`RasterizedGlyph` + 内存 `GlyphCache` + 物理 HiDPI 管线**（**Windows** 已接入 Per-Monitor HiDPI V2 + DirectWrite/ClearType 矢量 Segoe UI / Microsoft YaHei UI + IMM32；**Linux** 已接入零 `-devel` 依赖 `dlopen` X11/XIM/HiDPI + Fontconfig/FreeType2/HarfBuzz Noto Sans / Noto Sans CJK SC，稳态帧 0 次重光栅）；
   - **Phase 2.5 & 热路径硬化**：已落地纯 MoonBit 跨目标 **`GpuSceneCompiler` + 分架 LRU R8/RGBA8 GPU 图集**（`packages/engine_core/gpu_batch.mbt`，稳态帧 0 图集上传/0 扩容），并内嵌 `TextLayoutCache` 与 95 槽扁平 ASCII 字形缓存（按 `(phys_size, weight)` 直查，稳态帧 ASCII 字符 0 `String` 分配、0 `HashMap` 查找，彩色 Emoji 查询由 `has_color_glyphs` 守卫短路），同时统一使用无误差定点 `div255_round` 执行 RGBA 预乘。
3. **渲染后端（Render Backend）**：
   - 所有绘制指令统一输出为扁平 **DisplayList（展示列表）**与 80 字节 **`GpuQuad` 实例化批次**（圆角矩形、描边、解析外阴影、R8 字形、预乘 RGBA 图片，支持自定义矢量 `packages/ui_svg/vector.mbt` 的解析 9-slice 圆角/解析圆 SDF 与预计算斜率扫描线光栅）；
   - **纯 MoonBit Headless 软件光栅器**（`packages/engine_core/raster.mbt`）：100% 纯 MoonBit 跨全目标（`native`/`js`/`wasm`/`wasm-gc`），无窗口/GPU 依赖，采用定点 `div255_round` 混合、9-slice 圆角矩形、中空描边跳过、行提升/内部跳过阴影与 1:1 图像快路径，用于 Headless 确定性测试与 PNG 回归；
   - **原生窗口多线程 Tile CPU 软件光栅后端**（`packages/platform_window/cpu_raster.c`，ADR-014）：当窗口运行在 CPU 模式或 GPU 设备回退时，原生窗口直接将同一份 `GpuQuad` 批次、R8/RGBA8 图集与脏矩形交由 C 侧全局 OS 线程池（Win32 `CreateThread` / POSIX `pthread`，可用 `KAGUYA_CPU_THREADS` 配置；工作线程仅读写 C 自有缓冲，严格不触碰 MoonBit GC 堆）按 **64×64 L1 驻留 Tile + 原子 work-stealing + 不透明遮挡剔除 + SSE2 4 像素宽精确 `div255_round` 混合 + 阴影内部 Tile/平直行快速跳过 + 16.16 定点双线性缩图** 并行光栅化；呈现阶段在 Windows 使用持久化 `CreateDIBSection` + 脏区 `BitBlt`，在 Linux 动态 `dlopen("libXext.so.6")` 使用 MIT-SHM `XShmPutImage`（失败自动回退 `XPutImage`），并与 `engine_core/raster.mbt` 通过自动化像素一致性单测对齐；
   - **原生窗口 GPU 2D 加速后端**（Windows / Linux / macOS 已落地）：通过 `packages/platform_window/gpu_backend.c` 运行时动态加载图形 API（零额外 SDK/`-devel` 构建依赖），在单次实例化 Draw Call 内完成解析 SDF 圆角/描边、解析 `erf` 阴影与 R8/RGBA8 图集采样；Windows D3D11（`gpu_d3d11.c`）优先使用 **DXGI 1.2/1.5 `DXGI_SWAP_EFFECT_FLIP_DISCARD` 三缓冲 + `ALLOW_TEARING`**（支持无 VSync 撕裂直出与自动回退旧版 `DISCARD`，`FLIP_DISCARD` 下单 Pass 全帧绘制以杜绝后缓冲丢弃瑕疵，并在 `ResizeBuffers` 透传 `swapchain_flags`）；自动跳过软件 GL/WARP 驱动，支持 `RenderBackendPreference`、`KAGUYA_RENDERER`、`NativeWindow::set_vsync(Bool)` 与运行时热回退。
   - **Uber-Quad 精度与平台安全不变量（ADR-007）**：
     - **解析高斯外阴影（Analytic `erf` Box Shadow）**：Phase 3 在既有单管线 Uber-Quad 着色器中通过 `erf` 解析积分直接绘制圆角盒阴影，单次 Quad 完成柔和阴影，零多 Pass 模糊纹理开销；
     - **HiDPI 双边界像素对齐（Two-Edge Pixel Snapping）**：`NodeArena` 与布局全链路严格保持逻辑坐标（DIP）；在 Paint 发射图元与 Scissor 时统一乘以 `scale_factor` 并对静止矩形左右/上下边界分别对齐物理像素网格，避免 Retina（2x）或 150% 缩放屏出现半像素发虚或 1px 缝隙；
     - **预乘 Alpha 混合管线**：统一配置 `ONE / ONE_MINUS_SRC_ALPHA`，片元输出 `vec4(rgb * a, a)`，防止字形与半透明圆角边框交界处发黑；
     - **最小化 / `0x0` Resize 保护**：平台层在获取或调整 Swapchain 前强制检查 `pixel_w <= 0 || pixel_h <= 0`，直接跳过本帧渲染提交；Windows D3D11 Resize 前必须先释放旧 `ID3D11RenderTargetView` 再执行 `ResizeBuffers`，杜绝最小化崩溃。

---

## 6. 原生 Headless 模式与虚拟时钟（AI Agent 友好的测试底座）

Kaguya 把 **Headless 模式**作为引擎一等公民，而非事后补丁：

- **零窗口依赖**：无需显示器、无需 Xvfb/Wayland/macOS GUI 会话，可在任何 CI Runner 或终端直接运行；
- **虚拟时钟（Virtual Clock）与收敛辅助**：`app.advance(ms=16.666)` 精确推进单帧动画与微任务调度，`app.settle(max_frames=240)` *(Phase 3)* 推进虚拟时钟直至所有活跃弹簧收敛并返回收敛帧数，彻底消除 `sleep` 带来的不稳定测试（Flaky Tests）；
- **全观测、$O(\Delta)$ 预算统计与脚本化输入**：
  - `app.dump_tree()`：导出包含 `NodeId`、组件路径、布局框 `(x, y, w, h)`、文本、样式与脏位的结构化快照；
  - `app.stats()`：暴露细粒度帧预算统计（`visited_nodes` / `skipped_subtrees`，Phase 3 扩充 `bindings_run` / `nodes_laid_out` / `texts_shaped` / `texts_wrapped` / `quads_emitted` / `draw_calls` / `active_animations`），供 CI 直接对 3,000 行单点变更执行硬预算断言；
  - `app.click(x, y)` / `app.click_by_id("inc-btn")` / `app.type_text("hello")` / `app.scroll(dx, dy)`：脚本化模拟真实交互；
  - `app.render_png("snapshots/counter.png")`：离屏渲染像素级 PNG 并支持阈值比对；
  - `app.trigger_hmr(updated_source)`（Dev Headless 模式）：在单测中直接端到端验证热重载状态保留、局部替换与错误回滚！
