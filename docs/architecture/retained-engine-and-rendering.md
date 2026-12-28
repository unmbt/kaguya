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

### 向上冒泡、向下剪枝

- **标记阶段（Mark）**：修改属性时设置目标节点的 `dirty_self |= flags`，并沿 `parent` 链向上传播 `dirty_subtree |= flags`，一旦遇到已包含所有 `flags` 的祖先立即停止冒泡（均摊 $O(1)$）。
- **消费阶段（Flush Frame）**：布局和绘制遍历在进入任意子树前检查 `(dirty_self | dirty_subtree) & PHASE_MASK == 0`，若为真直接跳过整棵子树。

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
- **确定性步进**：弹簧积分器接收显式 `dt_ms` 参数，在真实窗口下接入 VSync 时钟，在 Headless 测试中接入**虚拟时钟**，保证动画中间帧 100% 可断言、可截图回归。
- **自动休眠**：当速度与误差均低于静止阈值（`|x - target| < ε && |v| < ε_v`）时吸附至目标值，从 `active_indices` swap-remove 并压回 `free_list`，同时清除节点 `DIRTY_ANIMATION` 位（静止界面 0% CPU/GPU 占用）。
- **节点销毁与 HMR 替换清理**：`REMOVE_NODE` 回收子树时同步将关联轨道归还 `free_list`；HMR `REPLACE_SUBTREE` 替换子树时自动清理旧节点孤立轨道，并由 `node_gen` 兜底杜绝陈旧轨道误写复用槽位。

---

## 5. 布局、文本与渲染后端分层演进

为避免初期被底层图形与排版细节拖垮进度，`engine_core` 通过内部 Trait 接口解耦三大子系统，按阶段演进：

1. **布局引擎（Layout Engine）**：
   - **Phase 1**：极简 Flexbox 子集（支持 `column`/`row`/`gap`/`padding`/`align`/`justify`/`flex_grow`），快速跑通闭环；
   - **Phase 2**：接入成熟 C ABI 布局引擎（Taffy C ABI / Yoga）或完善纯 MoonBit Flexbox + Grid，保证 CSS 级布局完备性。
2. **文本与字形排版（Text & Glyph Engine）**：
   - **Phase 1**：内置零依赖 5x7 ASCII 位图字库，确保 Headless 与跨平台（Native / JS / Wasm-GC）像素确定性；
   - **Phase 2**：在 `engine_core` 落地 **Tier-1 Shaping 缓存与 Tier-2 Line-Breaking 缓存严格分离**（窗口缩放时只重算断行，0 次重做 Shaping）、CJK/Emoji/BiDi 排版、IME 候选框锚点，以及可插拔 **`RasterizedGlyph` + 内存 `GlyphCache` + 物理 HiDPI 管线**（**Windows** 已接入 Per-Monitor HiDPI V2 + ClearType 矢量 Segoe UI / Microsoft YaHei UI + IMM32；**Linux** 已接入零 `-devel` 依赖 `dlopen` X11/XIM/HiDPI + Fontconfig/FreeType2 Noto Sans / Noto Sans CJK SC，稳态帧 0 次重光栅）；
   - **Phase 2.5**：已落地纯 MoonBit 跨目标 **`GpuSceneCompiler` + 货架打包 R8 GPU Glyph Atlas**（`packages/engine_core/gpu_batch.mbt`，稳态帧 0 图集上传/0 扩容），并接入 **Windows（Direct3D 11 → OpenGL 3.3 Core → CPU GDI）**与 **Linux（GLX OpenGL 3.3 Core → EGL OpenGL ES 3.0 → CPU X11）**单次实例化 SDF/字形 GPU 2D 管线与自动 CPU 软光栅回退；macOS Core Text/Metal 与 DirectWrite 彩色 Emoji 待后续按需补齐。
3. **渲染后端（Render Backend）**：
   - 所有绘制指令统一输出为扁平 **DisplayList（展示列表）**（圆角矩形、描边、裁剪栈、字形批次）；
   - **Headless 软件光栅器**（Phase 0/1 交付）：零 GPU/窗口依赖，直接渲染 RGBA 帧缓冲并导出 PNG，并作为桌面窗口 GPU 不可用/设备丢失时的确定性自动回退后端；
   - **原生窗口 GPU 2D 加速后端**（Phase 2.5 Windows + Linux 已落地）：通过 `packages/platform_window/gpu_backend.c` 运行时动态加载图形 API（零额外 SDK/`-devel` 构建依赖），在单次实例化 Draw Call 内完成解析 SDF 圆角/描边、每实例裁剪与 R8 GPU Glyph Atlas 采样；自动跳过无硬件加速的软件 GL/WARP 驱动并支持 `RenderBackendPreference`、`KAGUYA_RENDERER` 与运行时热回退。

---

## 6. 原生 Headless 模式与虚拟时钟（AI Agent 友好的测试底座）

Kaguya 把 **Headless 模式**作为引擎一等公民，而非事后补丁：

- **零窗口依赖**：无需显示器、无需 Xvfb/Wayland/macOS GUI 会话，可在任何 CI Runner 或终端直接运行；
- **虚拟时钟（Virtual Clock）**：`app.advance(ms=16.666)` 精确推进单帧动画与微任务调度，彻底消除 `sleep` 带来的不稳定测试（Flaky Tests）；
- **全观测与脚本化输入**：
  - `app.dump_tree()`：导出包含 `NodeId`、组件路径、布局框 `(x, y, w, h)`、文本、样式与脏位的结构化快照；
  - `app.click(x, y)` / `app.click_by_id("inc-btn")` / `app.type_text("hello")` / `app.scroll(dx, dy)`：脚本化模拟真实交互；
  - `app.render_png("snapshots/counter.png")`：离屏渲染像素级 PNG 并支持阈值比对；
  - `app.trigger_hmr(updated_source)`（Dev Headless 模式）：在单测中直接端到端验证热重载状态保留、局部替换与错误回滚！
