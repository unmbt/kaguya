# 保留式引擎、渲染管线与 Headless 虚拟时钟

本章阐述 `ui_reactive` 与 `engine_core` 的内部工作机制：如何以 **Run-once 视图构建 + SoA 扁平 Arena + 位掩码脏标记 + 渲染线程弹簧动画 + Headless 虚拟时钟** 实现稳态帧零分配、120Hz 顺滑动画与确定性测试体验。

---

## 1. Run-once 细粒度响应式模型（`ui_reactive`）

传统 VDOM 框架在状态变更时会重新执行组件函数，构造整棵虚拟树并进行 $O(N)$ Diff。Kaguya 吸收 MyGo 与 Vue 3 的核心优势：

- **组件函数仅在挂载（或该组件 HMR）时执行一次**；
- 动态属性绑定（如 `text_dyn(fn() { ... })`、`style_dyn(...)`）和条件/列表原语（`show`、`for_each`）向相关 `Signal[T]` 注册细粒度 `Effect`；
- 当 `count.set(42)` 被调用时，仅将受影响的 `Memo` 与 `Effect` 标记为待刷新，由 **Batch Scheduler** 在当前事件/微任务末尾按拓扑层级（Topological Depth）去重执行一次（彻底避免钻石依赖 Glitch）；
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

### 作用域清理（`ReactiveScope`）

每个组件实例、条件分支（`show`）与列表项（`for_each`）都拥有一个树形 `ReactiveScope`：
- 在作用域内创建的所有 `Memo`、`Effect` 与事件回调句柄自动注册到当前 Scope；
- 当分支切换、列表项移除或组件执行 HMR 子树替换时，调用 `scope.dispose()` 一次性解除所有上游 `Signal` 订阅并回收事件 `HandlerId`，杜绝内存泄漏与幽灵更新。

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

### 关键特性

- **物理可打断（Interruptible）**：目标值在动画中途变化时，复用当前活跃轨道的位置与速度（Velocity Preservation），不会出现瞬间跳变或归零重来。
- **确定性步进**：弹簧积分器接收显式 `dt_ms` 参数，在真实窗口下接入 VSync 时钟，在 Headless 测试中接入**虚拟时钟**，保证动画中间帧 100% 可断言、可截图回归。
- **自动休眠**：当速度与误差均低于静止阈值（`|x - target| < ε && |v| < ε_v`）时自动吸附至目标值并移除活跃轨道，彻底停止空转渲染（静止界面 0% CPU/GPU 占用）。

---

## 5. 布局、文本与渲染后端分层演进

为避免初期被底层图形与排版细节拖垮进度，`engine_core` 通过内部 Trait 接口解耦三大子系统，按阶段演进：

1. **布局引擎（Layout Engine）**：
   - **Phase 1**：极简 Flexbox 子集（支持 `column`/`row`/`gap`/`padding`/`align`/`justify`/`flex_grow`），快速跑通闭环；
   - **Phase 2**：接入成熟 C ABI 布局引擎（Taffy C ABI / Yoga）或完善纯 MoonBit Flexbox + Grid，保证 CSS 级布局完备性。
2. **文本与字形排版（Text & Glyph Engine）**：
   - **Phase 1**：固定字体光栅缓存（stb_truetype / 简单字形图集）支持中英文基础测量与渲染；
   - **Phase 2**：切换至各平台原生排版管线（macOS Core Text、Windows DirectWrite、Linux Pango/HarfBuzz），严格**分离 Shaping 缓存与 Line-Breaking 缓存**（窗口缩放时只重算断行，不重做昂贵的字形 Shaping），并接入系统原生 IME 组合输入法。
3. **渲染后端（Render Backend）**：
   - 所有绘制指令统一输出为扁平 **DisplayList（展示列表）**（圆角矩形、阴影、裁剪栈、图片、字形批次）；
   - **Headless 软件光栅器**（Phase 0/1 首批交付）：零 GPU/窗口依赖，直接渲染 RGBA 帧缓冲并导出 PNG；
   - **原生窗口 GPU 后端**（Phase 1/2）：SDL3 / GLFW 窗口 + wgpu / Skia 或轻量 OpenGL 2D 管线。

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
