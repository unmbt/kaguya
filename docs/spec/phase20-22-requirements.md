# Kaguya 下一阶段需求规格说明书（Phase 20–22：无损性能优化、Naive UI 深度对标与 Studio 重塑）

> **文档状态**：`Implemented`（Phase 20 全栈无损性能优化、Phase 21 Naive UI 深度对标组件体系、Phase 22 Kaguya Studio/Demo Apps/Examples 全面重塑及文档门禁均已完成闭环验收）
>
> **前置基线**：Phase 0–19 均已闭环落地（双模式 Host/Guest 协议、Push-Pull 响应式、SoA 引擎、多 Pass GPU 特效管线、`ui_store` 插件与持久化、`ui_router` 守卫与工作区、`kaguya add` 模板体系、51 页 Kaguya Studio）。
>
> **关联文档**：
> - 任务拆解与实施计划：[phase20-22-task-plan.md](phase20-22-task-plan.md)
> - 架构红线与 SDD 规约：[../sdd.md](../sdd.md)
> - 全量需求总表：[requirements.md](requirements.md)
> - 渲染性能基准：[../benchmarks.md](../benchmarks.md)

---

## 1. 背景与阶段目标

经过 Phase 0–19 的快速能力扩张，Kaguya 已具备跨平台原生渲染、120Hz 渲染线程动画、全套桌面应用生态与 50+ 组件雏形。然而针对源码、组件库与 Studio 画廊的深度审计暴露出三大结构性短板：

1. **性能热路径与内存分配隐患**：响应式依赖拆卸重装存在 $O(N^2)$ 扩容、动态样式重跑存在临时 Scope 分配风暴、单行文本缓存因键不一致每帧固定未命中、`Ellipsis` 截断与 HiDPI 启动存在重复塑形、局部毛玻璃触发全屏 Blur、万行表格与千行编辑器在大规模交互时退化为全量扫描或全树挂载、`cmd/bench` 存在测量盲区。
2. **Design Tokens 碎片化与组件库对标 Naive UI 存在代差**：缺失 `info` 语义色、暗色主色对比度不足、缺 `hover/pressed/suppl` 派生 Token、四档控件高度不统一、多类控件缺失键盘 Focus Ring；同时存在 `split_pane` 不可鼠标拖拽、`ui_image::image` 忽略 `ImageFit`、`date_picker` 硬编码日期、`steps` 亮色文字对比度错误等真实缺陷，并缺少可视化 `FormItem`、通用 `Popover`、完整 `Pagination`、独立 `Tag`/角标 `Badge`、`Spin` 遮罩容器与 `DataTable` 富单元格渲染。
3. **Kaguya Studio 交互缺陷与演示覆盖断层**：存在全站切换语言时 51 个组件页与 TOC 冻结不更新的 P0 缺陷、多个高频组件被隐藏寄生导致 `Ctrl+K` 搜不到、`catalog.mbt` 文案超前宣传、`color-picker` 窄视口溢出被特批跳过、47 个组件页停留在 1–2 张卡片，且 `demo_apps` / `examples/recipes` 存在硬编码白底与伪交互实现。

本阶段（**Phase 20 – Phase 22**）确立三大核心目标：

| 阶段 | 核心主题 | 关键交付结果 |
| :--- | :--- | :--- |
| **Phase 20** | **全栈无损性能优化与基准观测体系** | 100% 像素/行为无损前提下，消除响应式/协议/引擎/GPU/CPU/字体/媒体/表格/编辑器/IPC 全栈 $O(N^2)$ 与每帧堆分配热点，补齐 `cmd/bench` 全部测量盲区 |
| **Phase 21** | **Design Tokens 统一与组件库 Naive UI 深度对标** | 建立统一色彩/尺寸/圆角/焦点环/动效 Token 体系，清零存量组件真实 Bug，补齐 P0/P1 高频业务组件与跨组件一致微交互 |
| **Phase 22** | **Kaguya Studio / 示例全面重塑与文档对齐** | 修复全站热切换语言等 P0/P1 缺陷，消除 0 演示与寄生组件盲区，按 Naive UI 原子多卡范式重构组件画廊与示例应用 |

---

## 2. 硬性约束与非目标（Non-Goals）

### 2.1 不可变工程约束

除严格遵守 [SDD 六条架构红线](../sdd.md#3-六条不可变架构红线core-invariants) 外，Phase 20–22 必须满足以下附加约束：

1. **Bit-Identical 无损优化约束（Phase 20）**：所有性能优化严禁改变渲染像素输出（GPU/CPU 误差保持 `0` 或既有 `max_channel_delta <= 2` 门禁）、布局几何 `Rect`、动画弹簧曲线、事件冒泡顺序与 A11y 语义。
2. **双端纯 MoonBit 与 Release 零膨胀**：`ui_reactive`、`ui_protocol`、`ui_dsl`、`ui_base`、`ui_widgets`、`ui_form`、`ui_table`、`ui_image`（核心）、`ui_svg`、`ui_lottie`、`ui_markdown`、`ui_editor` 严禁引入 C FFI，必须通过 `moon check --deny-warn --target all` 与 `moon test --target all`；可选包未导入时 Release `cmd/main` 体积增量保持 `0B`。
3. **API 向后兼容与平滑弃用**：新增 `ControlSize`、`status`、插槽等参数一律使用 MoonBit 原生可选参数（禁止 `Some(...)` 包裹），存量调用签名零破坏；重复冗余组件（如 `accordion`、`text_area`）迁入 `deprecated.mbt` 并保留兼容桥。
4. **单线程 MoonBit GC 安全**：所有 C 层缓存与优化（`window_stub.c`、`gpu_d3d11.c`、`gpu_backend.c`、`cpu_raster.c`、`text_backend.c`、`a11y_bridge.c`、`ipc_stub.c`）严禁在工作线程访问 MoonBit 堆对象。
5. **Headless 优先验证与零文案虚标**：所有新增/改造组件必须具备 Headless 确定性测试；`kaguya_studio/core/catalog.mbt` 中每一项能力宣称必须对应真实公开 API 与可交互 Demo。

### 2.2 本阶段明确 Non-Goals

- 不引入任何外部 C/C++ UI 依赖或预处理器语法糖；
- 不在 Phase 21 内强制一次性交付全部 P2 垂直低频组件（`Transfer` / `Carousel` / `Calendar` / `QRCode` / `Mention` 等归入可选 P2 池，按需迭代）；
- 不改变既有双模式 `V8Buffer` 单帧单次 Flush 的顶层协议模型。

---

## 3. 需求规格矩阵（`REQ-KGY-*`）

### 3.1 Phase 20：全栈无损性能优化与基准观测体系（`REQ-KGY-PERF-*`）

#### A. 响应式内核、协议编解码与声明式 DSL

| 需求编号 | 优先级 | 目标模块 | 需求规格描述 | 验收标准（Acceptance Criteria） |
| :--- | :---: | :--- | :--- | :--- |
| `REQ-KGY-PERF-01` | **P0** | `packages/ui_reactive` | **乐观依赖游标复用与 $O(K)$ 无 Map Flush 调度**：在 `SubscriberNode` 引入 `dep_cursor` 复用未变依赖边消除 $O(N^2)$ 拆卸重装与 `capacity=len-1` 扩容风暴；`flush_pending` 改用读游标 + 内联 `queued`/`pass_epoch`/`pass_count` 消除 `remove(0)` 与 `Map` 分配；Native Release 下跳过 `scope_owned_sources` 诊断记录；`drain_ui_tasks` 使用 COW 轮询快照，`UiChannel::try_recv` 消除 `remove(0)`。 | 180+ 订阅者稳态信号翻转降为严格 $O(N)$、依赖数组 0 扩容；`ui_reactive` 全目标单测 100% 通过，Effect 通知顺序与 `MAX_FLUSH_PASSES=32` 守卫不变。 |
| `REQ-KGY-PERF-02` | **P0** | `packages/ui_dsl` | **消除动态样式 `with_context_snapshot` 临时 Scope 风暴**：提供 `@ui_reactive.has_active_scope()`；在 `bind_visual_style` / `bind_text_style` / `bind_layout_style` / `bind_transform` 处于活跃 Scope 内时直接执行 `compute()`，复用 `use_effect` 已捕获的 `owner_scope` 祖先链。 | 复杂场景状态翻转零新增临时 `ReactiveScope` 与 Context 清理闭包；主题/视口切换动态样式行为与现有测试 100% 一致。 |
| `REQ-KGY-PERF-03` | **P0** | `packages/ui_protocol` | **`CommandWriter` 单缓冲原地回填**：以几何扩容可复用 `FixedArray[Byte]` + `len` 替换 `Buffer`，`finish()` 原地写入 8B `BatchHeader` 并单次切片输出（或最小化使用 `blit_from_bytes`），消除双倍整块分配与逐字节标量拷贝。 | 编码产物与既有协议测试逐字节一致；大批量（≥1000 指令）序列化耗时与临时分配减半以上。 |
| `REQ-KGY-PERF-04` | **P0** | `packages/ui_dsl`, `packages/engine_core` | **`for_each` $O(N)$ 挂载 / $O(N\log N)$ 重排与 `Style::of` 单遍折叠**：空/全量挂载走正向尾插快路径（`index=-1` 命中 `last_child` $O(1)$）；常规重排支持锚点 $O(1)$ 链表插入；移除 `for_each_reactive` 透传 `item_memo`；`Style::of` 预计算位掩码 `flags` 并提供单遍 `fold_static()`。 | 1,000 项列表首次挂载与洗牌重排从 $O(N^2)$ 降至 $O(N)$ / $O(N\log N)$，子节点顺序、稳定 `item_path` 与 `stagger_ms` 完全一致；容器挂载 `Style` 遍历从 6–8 遍降为 1 遍。 |

#### B. 引擎布局、动画、文本缓存与命中测试

| 需求编号 | 优先级 | 目标模块 | 需求规格描述 | 验收标准（Acceptance Criteria） |
| :--- | :---: | :--- | :--- | :--- |
| `REQ-KGY-PERF-05` | **P0** | `packages/engine_core` | **同帧测量缓存、Grid 免双遍测量与 `NODE_FLAG_TIGHT` 扩展**：在 `NodeArena` 增加按 `layout_epoch` 索引的 SoA 测量缓存（`(slot, avail_w, avail_h) -> (w, h)`）；Grid 无 `Auto` 列且 `content_w > 0` 时跳过第一遍无用测量；`layout_slot` 自顶向下传递 `size_externally_fixed`，为定宽列下 `Fill × Px` 等容器启用 `NODE_FLAG_TIGHT`。 | 所有布局单测与截图回归 0 像素差异；`complex` 场景每帧 `nodes_laid_out` 从 ~650 降至 ~80，`compute_layout` 耗时下降 ≥40%。 |
| `REQ-KGY-PERF-06` | **P0** | `packages/engine_core` | **`AnimationTrackArena` $O(1)$ 查找表与 `pointer_move` 单次命中**：引入 `active_lookup : Map[UInt64, Int32]` 加速 `upsert_with_velocity`/`cancel_prop`/`track_velocity`/`slot_local_active_opacity`；`HeadlessApp::pointer_move` 单次 `hit_test_top_slot` 后复用 `next` 推导滚动条、冒泡 `PointerMove` 与光标链。 | 200+ 并发轨道重定向无 $O(T^2)$ 帧毛刺；普通鼠标移动全树命中测试从 4 次降至 1 次，交互语义不变。 |
| `REQ-KGY-PERF-07` | **P0** | `packages/engine_core` | **文本与图像缓存零分配查表与 `Ellipsis` 缓存化**：以 `#derive(Eq, Hash)` 值结构 `ShapingKey`/`LineBreakKey` 替换字符串键拼接；修复 `fits_unwrapped` 永久首查 Miss；新增 `TextLayoutCache::get_or_truncate_ellipsis` 并在 `emit_display_slot` 接入；`Framebuffer::draw_text` 接入缓存；`GpuSceneCompiler` 增加 `Map[UInt64, AtlasImageSlot]` 替代 `"I:..."` 字符串键。 | 稳态 120Hz 帧中静态文本与 `Ellipsis` 单元格每帧塑形与键字符串分配归零，`shaping_misses`/`linebreak_misses` 稳态为 `0`。 |
| `REQ-KGY-PERF-08` | **P1** | `packages/engine_core`, `packages/platform_window` | **软光栅三角函数外提、块拷贝与 A11y 单次构建**：`effects_raster.mbt` 将 `sin`/`cos` 外提至像素循环外、`clip_radius <= 0.01` 跳过裁剪掩码、`draw_text` 走整数混合；`compute_swapchain_damage` 与 `ensure_quad_capacity` 改用 `blit_to`；复用 `scratch_premul` 消除动态矢量每帧分配；`sync_a11y` 复用单次 `A11yTreeSnapshot`、`emit_a11y_slot` 自顶向下 $O(N)$ 传参、`build_display_list` 预分配容量。 | 软件光栅像素与既有基线 bit-identical，渐变/旋转光栅提速 2x–4x；`sync_a11y` 消除重复整树构建。 |

#### C. 原生窗口、GPU/CPU 渲染后端、字体、媒体、大数据组件与 IPC

| 需求编号 | 优先级 | 目标模块 | 需求规格描述 | 验收标准（Acceptance Criteria） |
| :--- | :---: | :--- | :--- | :--- |
| `REQ-KGY-PERF-09` | **P0** | `packages/platform_window` | **HiDPI 冷启动修复与事件循环零冗余（OPT-01, OPT-05）**：`run_window` 在挂载组件与首帧 `advance()` 前先同步 `engine.set_scale_factor(win.scale_factor())`；缓存 `is_linux_backend`、Win32 DLL 指针与系统强调色（消除 Linux 120Hz `fopen(kdeglobals)` 与 Win32 反复 `LoadLibrary`/查注册表）；`idle_skipped` 且视觉状态未变时跳过 `render_and_present`；拆分 `c_win_pump_os_messages` + 复用缓冲区实现零分配 `poll_event`；合并 `window_metrics` FFI。 | HiDPI（1.25x/1.5x/2.0x）冷启动首帧排版/光栅次数减半；空闲定时器下 0 无效 GPU Present；空事件轮询 0 GC 分配。 |
| `REQ-KGY-PERF-10` | **P0** | `packages/platform_window` | **D3D11/GL/Metal 局部 Kawase Blur 与驱动状态去重（OPT-04）**：为毛玻璃节点按裁剪包围盒外扩因果依赖半径 $R$（4px 对齐）执行局部 `CopySubresourceRegion` + Scissor 模糊，相邻同半径无遮挡玻璃复用结果；MoonBit 直接传入 `has_special` 取消 C 端全扫；`buffer_age == 0` 跳过 `sync_damage_rects`；Atlas 改用 GPU Clear 消除 5MB CPU `calloc` 与 `1x1` 过渡纹理；缓存 `cb_viewport`、GL Context、macOS `SEL` 与 D3D11 `staging_tex`。 | 局部毛玻璃因果锥内与全屏模糊 100% 像素一致；2K/4K 屏下局部毛玻璃 GPU 带宽降低 85%–97%；首帧消除 5MB CPU 峰值分配。 |
| `REQ-KGY-PERF-11` | **P0** | `packages/ui_editor`, `packages/ui_table` | **大数据量组件虚拟化与细粒度响应（OPT-03, OPT-08）**：`ui_editor` 改为 PieceTable 轻量 Undo 快照（`pieces.copy()`）、拆分 `doc_version`/`cursor_version` + 缓存 `line_offsets`（$O(\log N)$）、顶层单 Effect 增量更新选区、引入定高垂直行虚拟化与 $O(1)$ `hit_test_editor`；`ui_table` 引入 $O(1)$ `selected_set`/`expanded_set`、Schwartzian 排序（`N` 次 `cell_text`）、零分配 ASCII 过滤与按列 `Signal[Float]` 宽度，优化 `VirtualListState::item_offset`。 | 2,000 行代码文件仅挂载可视行、按键/光标移动不再唤醒全量 Span；50,000 行表格全选/悬停降为 $O(1)$、排序提速 10x+、拖拽单列仅刷新该列。 |
| `REQ-KGY-PERF-12` | **P0** | `packages/ui_image`, `packages/ui_svg`, `packages/ui_lottie` | **媒体解码共享图集与 120Hz 矢量缓存（OPT-06, OPT-07）**：`DecodedImage` 绑定稳定共享 `image_id`、切片解码改用 `.to_owned()`、并发同 URL 请求合并、Win32 缓存静态 `IWICImagingFactory`、修复失败文件双重解码；`ui_svg` 增加 `SvgDocument` LRU 缓存、预编译静态 `<path d>` 与 SMIL 关键帧、`VectorCanvas` 复用 `cov_scratch`；`ui_lottie` 预编译 `AnimShape::Static` 与 `by_ind`；消除动画帧 3 次全画布拷贝。 | 复用图片 GPU RGBA 图集占用降至 `1/N`；120Hz SVG/Lottie/Canvas 动画帧 CPU 与 GC 分配下降 60%–85%。 |
| `REQ-KGY-PERF-13` | **P1** | `packages/platform_window`, `packages/local_ipc`, `packages/dev_host_v8` | **原生字体缓存、CPU 光栅 SIMD、A11y 哈希索引与 Dev IPC 缓冲（OPT-09, OPT-10, OPT-11, OPT-12）**：Linux 缓存 `hb_fonts[8]`/`hb_buf`、macOS 缓存 `CGColorSpace`/`CGBitmapContext`、Win32 移除冗余 `memset` + 64-bit 跳空行；`cpu_raster.c` 对 `fast_1to1` 字形/图像混合与 RGBA↔BGRA 启用 SSE2/NEON、增加 64-bit `band_xmasks`、持久复用模糊缓冲并将 `StreamingSurface` 纳入并行脏瓦片管线；`a11y_bridge.c` 构建 `id -> idx` 哈希表与兄弟索引并惰性序列化 JSON；`ipc_stub.c` 启用 8KiB 读缓冲与连接级持久 `OVERLAPPED` 事件；`dev_host_v8` 缓存 `__kaguya_dispatch` 句柄。 | CPU 软光栅结果与标量 `kgy_div255_round` 0 误差、文本/图像吞吐提升 2x–4x；IPC 100KB 传输系统调用减少 4000x+；A11y 树查询降为 $O(1)$。 |
| `REQ-KGY-PERF-14` | **P1** | `cmd/bench` | **基准测试盲区补齐与细粒度指标导出**：单独统计 `reactive_ms`（或纳入 `advance_ms`）；新增 Keyed `for_each`、二进制协议编解码、文本折行/`Ellipsis`/滚动与合成 `pointer_move` 基准场景；导出 `nodes_laid_out`、`skipped_subtrees`、`shaping_misses`、`linebreak_misses`。 | `cmd/bench` 可一键输出优化前后全维度对比数据，作为 Phase 20 门禁证据。 |

---

### 3.2 Phase 21：设计规范统一与组件库对标 Naive UI 全面升级（`REQ-KGY-UI-*`）

#### A. Design Tokens、动效与交互底座

| 需求编号 | 优先级 | 目标模块 | 需求规格描述 | 验收标准（Acceptance Criteria） |
| :--- | :---: | :--- | :--- | :--- |
| `REQ-KGY-UI-01` | **P0** | `packages/ui_dsl`, `packages/ui_protocol` | **ThemeTokens 五色语义矩阵与状态派生完备化**：新增 `info` 语义色；为 `primary`/`info`/`success`/`warning`/`danger` 及中性控件提供 `*_hover` / `*_pressed` / `*_suppl` 完整状态 Token；修复 `ThemeTokens::dark()` 主色与悬停态明度（确保深色底 `#111827` 上达到 WCAG AA 对比度），统一组件默认主色基因。 | 切换任意品牌主色时 `Info` 提示仍保持独立信息蓝语义；暗色模式下文字、选中态、按钮按下态均由 Token 驱动，清除硬编码 RGB `+18` 与散落透明度常量。 |
| `REQ-KGY-UI-02` | **P0** | `packages/ui_dsl`, `packages/ui_widgets`, `packages/ui_protocol` | **统一四档尺寸、圆角、Focus Ring 与缓动 Token**：在 `ThemeTokens` 定义四档控件高度（`height_tiny=22`, `height_sm=28`, `height_md=34`, `height_lg=40`）与统一 `ControlSize::{Tiny, Small, Medium, Large}`；对齐同级控件圆角与字号 Token 消费；抽离统一 Focus Ring Helper 并在 `button`/`select`/`checkbox`/`radio_group`/`switch_toggle`/`slider`/`tabs` 全覆盖键盘聚焦光环；`@ui_protocol.Easing` 支持 `CubicBezier(x1, y1, x2, y2)` 并将动效预设下沉至 `ui_dsl/theme.mbt`。 | 同一表单行并排放置 `button`、`text_input`、`number_input`、`select`、`date_picker` 时高度与圆角严丝合缝（默认均 `34px`）；全键盘 Tab 遍历每个交互控件均显示统一聚焦环。 |

#### B. 存量组件真实 Bug 修复与 API 收敛

| 需求编号 | 优先级 | 目标模块 | 需求规格描述 | 验收标准（Acceptance Criteria） |
| :--- | :---: | :--- | :--- | :--- |
| `REQ-KGY-UI-03` | **P0** | `packages/ui_widgets`, `packages/ui_image`, `packages/ui_markdown` | **存量组件 8 项已知缺陷清零**：① `split_pane` 补齐鼠标 `PointerDown/Move/Up` 拖拽、`EwResize`/`NsResize` 光标与 hover 高亮；② `ui_image::image` 真正实现 `ImageFit::{Contain, Cover, Fill, ScaleDown}` 并打通 `previewable_image` 灯箱预览；③ `date_picker` 移除 `2026-04-15` 硬编码常量，接入系统时钟并提供可注入 `now` 供 Headless 确定性测试；④ `steps` 徽标绑定动态高对比文字色；⑤ `modal`/`alert_dialog`/`drawer` 接入 `show()` 懒挂载与 `@ui_base.FocusTrapState`（含关闭归焦）；⑥ `input_group` 修复外层 `clip_overflow` 裁切子焦点光晕；⑦ `ui_markdown` 支持可点击链接（指针/下划线/`on_link_click`）与有序列表 `1.`；⑧ `number_input` 支持可空清空语义（显示 placeholder）与长按步进。 | 全部 8 项缺陷拥有独立 Headless 回归单测并全部通过；未打开的 `modal` 不产生多余子树节点。 |
| `REQ-KGY-UI-04` | **P1** | `packages/ui_widgets` | **重复重叠 API 收敛与平滑弃用**：统一 `textarea`（收敛 `text_area`）、统一 `color_picker`（合并 `hex_color_picker` 可编辑色值与色板）、统一 `upload`（吸收 `file_dropzone` 的 `accept_extensions` / `on_rejected` 与 `upload_dropzone`）、将旧版 `accordion` 迁入 `deprecated.mbt` 并指向 `collapse`。 | 保留兼容导出且 `deprecated.mbt` 标注清晰；无功能倒退。 |

#### C. P0 核心缺失组件与阻断能力补齐

| 需求编号 | 优先级 | 目标模块 | 需求规格描述 | 验收标准（Acceptance Criteria） |
| :--- | :---: | :--- | :--- | :--- |
| `REQ-KGY-UI-05` | **P0** | `packages/ui_form`, `packages/ui_widgets` | **可视化 `Form` & `FormItem` UI 体系**：基于 `ui_form` 封装 `form(...)` 与 `form_item(...)`，支持 `label`、`label_placement` (`Top`/`Left`)、`label_width`、`inline`、必填红星 `*`、底部 `feedback` 动画，并通过 Context 向子录入组件统一下发 `size`/`disabled`/`InputStatus`。 | 单一综合表单可联动 `text_input`/`number_input`/`select`/`checkbox`/`radio`/`switch`/`slider`/`date_picker` 与 `matches_field`、`validating` 异步态，错误自动标红并滚动聚焦。 |
| `REQ-KGY-UI-06` | **P0** | `packages/ui_widgets`, `packages/ui_base` | **通用 `Popover`/`Popselect` 与浮层触发器全面升级**：基于 `ui_base::headless_popover` 封装带样式 `popover`（支持任意 `trigger : Node`、12 向 `FloatingPlacement`、防溢出 `flip`/`shift`、三角箭头、`Hover`/`Click`/`Focus`/`Manual` 触发、`header`/`footer` 插槽）与 `popselect`；同步升级 `tooltip`（12 向、`delay_ms`、亮色反转深底、箭头）、`popconfirm`（任意 `Node` 触发、紧凑小按钮、危险确认变体、异步 `loading`）与 `dropdown_menu`（任意 `Node` 触发、hover 触发、视口防溢出、子菜单/分组/分割线/图标）。 | 12 方位浮层在视口边缘自动翻转不裁切；`popconfirm`/`dropdown_menu` 可包裹图标按钮、头像等任意节点。 |
| `REQ-KGY-UI-07` | **P0** | `packages/ui_widgets` | **完整版 `Pagination`、独立 `Tag` vs 真正角标 `Badge`、`Spin` 遮罩容器**：① `pagination` 支持页码按钮组、省略号快翻（`«`/`»`）、`page_sizes`、`show_quick_jumper`、总条数与正确禁用态；② 拆分 `tag`（浅色语义底+边框、四档尺寸、`closable`/`checkable`/`round`/`bordered`/`icon`）与包裹式角标 `badge_overlay`（`count`/`max=99`/`dot`/`show_zero`/`offset`/`processing` 呼吸动效）；③ 新增 `spin_box` / `spin_overlay` 局部遮罩加载容器（支持描述文案与 `delay_ms` 防闪烁）。 | 全部组件纯 MoonBit 双端编译通过，明暗双主题与键盘/A11y 行为验证绿灯。 |
| `REQ-KGY-UI-08` | **P0** | `packages/ui_table` | **`DataTable` 企业级能力补齐**：新增自定义单元格插槽 `render_cell : (Row, ColId) -> Node`、自定义列排序器 `sorter`（修复数字按字典序错排）、横向滚动表头同步 + 右侧固定列、列头筛选下拉、内置分页联动、汇总行 `summary`、自动 `empty_state` 兜底、`loading` 遮罩、`striped` 斑马纹、列对齐 `align`，并提供轻量静态 `table`。 | 单元格可流畅渲染 `Tag`/`Badge`/`Avatar`/`Button`/`Switch`；数值列排序与搜索空态正确无误。 |

#### D. P1 高频业务组件与存量组件深度对标 Naive UI

| 需求编号 | 优先级 | 目标模块 | 需求规格描述 | 验收标准（Acceptance Criteria） |
| :--- | :---: | :--- | :--- | :--- |
| `REQ-KGY-UI-09` | **P1** | `packages/ui_widgets` | **通用组件深度对标**：`button` 补齐四档尺寸、`info`/`success`/`warning`、`tertiary`/`quaternary`/`dashed`/`text`/`round`/`circle`/`block`、`icon` 前后插槽、`loading` 防重入与 `button_group`；`card` 补齐 `title`/`header_extra`/`cover`/`footer`/`action`/`size`/`hoverable`/`closable`/`bordered`/`segmented`/`embedded`；`avatar` 打通 `ui_image` 与 `avatar_group` (`+N`)；`divider` 支持内嵌标题对齐与 `dashed`；`watermark` 支持 `rotate`、`fullscreen`、多行与动态平铺；`collapse` 补齐懒挂载 `display_directive="if"`；新增 `icon_wrapper`、`typography`（语义 `text` / `code` / `delete` / `underline` / 带色条标题）与 `ellipsis`（溢出自动 Tooltip + `line_clamp`）。 | 对标 Naive UI 对应组件全部核心变体与插槽，通过 Headless 布局与交互测试。 |
| `REQ-KGY-UI-10` | **P1** | `packages/ui_widgets` | **数据录入组件深度对标**：单选 `select` 与 `multi_select` 对齐尺寸/校验态/`clearable`/`filterable`/键盘导航/`Fixed` 滚动浮层/单项 `disabled`/`OptGroup`/`tag` 创建/`remote`/`virtual_scroll`/`render_option`/`max_selection`/`Backspace` 删标签；新增浮动 `auto_complete` 替代平铺 `combobox`；`checkbox` 补齐 `indeterminate` 与 `checkbox_group`（`min`/`max`）；`radio` 补齐 `radio_button_group`、单项 `disabled` 与边框态；`switch` 补齐尺寸/`loading`/轨内插槽/方形；`slider` 补齐双滑块 `range`/悬浮 `Tooltip`/`marks`/`vertical`/`Size::Fill`；`date_picker`/`time_picker` 补齐 `date_range_picker`/`datetime_range_picker`、年月季度面板、`is_date_disabled`、`shortcuts`、12h 与打开自动滚到选中项；`cascader` 补齐多选/hover 展开/`filterable`/懒加载；新增 `tree_select`、`dynamic_input`、原位展开 `dynamic_tags`；`upload` 补齐 `image-card`/`image` 照片墙；`textarea`/`input_otp` 补齐 `size`/`status`/`clearable`；`rate` 补齐 `tooltips`/自定义图标。 | 所有录入组件共享同一套 `ControlSize` 与 `InputStatus`，支持受控与 `ui_form` 联动。 |
| `REQ-KGY-UI-11` | **P1** | `packages/ui_widgets` | **数据展示、导航与反馈深度对标**：`menu`/`sidebar` 支持多级 `Submenu`（含手风琴）、折叠态 Tooltip/浮动子菜单、水平模式与 `inverted`；`tabs` 支持 `card`/`bar`/`line`/`segment`、`closable`/`addable`、垂直方位（`left`/`right`/`bottom`）、单 Tab 禁用、`prefix`/`suffix`、共享滑行墨水条；`breadcrumb` 支持 hover/指针/末级区分/图标/下拉；`progress` 支持 `circle`/`dashboard`/百分比文字/语义 `status`/`processing` 流光/`Size::Fill`；`tree_view` 支持 `virtual_scroll`/`draggable`/`on_load`/`prefix`/`suffix`/`show_line`/单节点禁用/右键回调；`descriptions` 支持 `Node` 值与左对齐标签；`drawer` 支持正文滚动/`footer`/`header_extra`/`resizable`；`message`/`toast` 支持 `Loading` + `ToastStore::update`、`keep_alive_on_hover`、全 6 方位、`action` 插槽与 `max`；`timeline` 支持水平/交替/虚线/自定义图标；`result`/`empty`/`stat_card` 补齐尺寸与 `Node` 插槽；新增轻量展示型 `code_block`（含一键复制与换行）及 `list`/`list_item`/`thing`。 | 无硬编码纯文本符号限制（允许传入 `ui_svg`/`ui_lottie` 节点）；全部交互通过 Headless 测试。 |
| `REQ-KGY-UI-12` | **P2** | `packages/ui_widgets` | **垂直扩展组件池（按需排期）**：`transfer`、`carousel`、`calendar`、`number_animation`、`countdown`、`affix`、`anchor`、`mention`、`qr_code`、`log_viewer`、`relative_time`。 | 独立切片按需交付，不阻塞 Phase 21 主线验收。 |

---

### 3.3 Phase 22：Kaguya Studio / Demo Apps / Examples 全面重塑（`REQ-KGY-STUDIO-*`）

| 需求编号 | 优先级 | 目标模块 | 需求规格描述 | 验收标准（Acceptance Criteria） |
| :--- | :---: | :--- | :--- | :--- |
| `REQ-KGY-STUDIO-01` | **P0** | `packages/kaguya_studio` | **全站中英文响应式热切换修复**：消除全部 51 个组件页、2 个实验室页、`doc_layout` 右侧 `toc` 以及 `search_modal` / `theme_drawer` 标题对 `ctx.is_zh_peek()` / `untracked` 的一次性快照读取，统一订阅 `ctx.i18n.current_locale()`。 | 在任意组件页/文档页/实验室点击 `header-lang-btn` 切换语言，页面标题、卡片说明、控件文案、API 表、右侧 TOC 及弹窗标题立即同步刷新，无需切换路由。 |
| `REQ-KGY-STUDIO-02` | **P1** | `packages/kaguya_studio`, `packages/demo_apps`, `examples/recipes` | **一致性、窄视口溢出与示例质量修复**：① 全面核对 `core/catalog.mbt` 中英文描述与组件真实能力，消除全部“文案超前宣传”；② 修复 `color-picker` 在 `640×760` 视口下的横向溢出并在 `studio_wbtest.mbt:391` 开启 `strict_overflow=true`；③ 修复 `demo_apps/counter_todo.mbt`（移除硬编码白底/静态主题，补齐 Todo 勾选与删除）与 `showcase.mbt`（清除 `"Phase 8"` 残留，绑定动态文字色）；④ 重写 `examples/recipes/recipes.mbt` 真实接入 `ui_widgets.command_palette`（忽略大小写）、`ui_form` + `steps` + `toast_host` 以及真正切换表单内容的 `master_detail_settings`。 | `studio_wbtest.mbt` 全路由在 `1280×820` 与 `640×760` 下 `ContainerOverflow` 零例外全绿；深浅主题切换在所有 Demo/Recipes 中完全响应。 |
| `REQ-KGY-STUDIO-03` | **P1** | `packages/kaguya_studio` | **信息架构重组（独立路由 + 0 演示全覆盖 + 搜索索引补全）**：将所有寄生组件拆分为独立路由页（`Pagination`、`DynamicTags`、`GenUI / Dynamic UI`、`TimePicker`、`Spin`、`SegmentedControl`、`Dropdown`、`SplitPane`）；新增 0 演示能力独立页（`BackTop` 并挂载到 Studio 自身滚动区、`ScrollView`、`WebView` 基于 `MockWebViewBackend`、`SortableList`、`ResourceBoundary`、`Headless Primitives (ui_base)`、`Typography & Ellipsis`、`Popover`、`Tag` & `Badge`、综合 `Form`）；消除 `SegmentedControl` / `Menubar` 重复演示；完善 `catalog.mbt` 中英文别名关键词。 | 所有公开组件与核心交互原语在 Studio 演示覆盖率达到 **100%**；按 `Ctrl+K` 搜索任意组件中英文名与别名均可精确命中。 |
| `REQ-KGY-STUDIO-04` | **P1** | `packages/kaguya_studio` | **组件页对标 Naive UI 原子多卡体系升级**：将 47 个 1–2 卡页面按分类（General / Data Input / Data Display / Navigation & Shell / Feedback & Overlays）升级为 4–10 张渐进式原子卡片，覆盖所有已实现未演示属性；修复具体体验问题（`input` 搜索图标改 `iconify_icon`、`kbd` 绑定真实按键高亮、`form` 真延迟异步 `validating`、`timeline` 消除重建闪烁、`markdown`/`genui` 双栏实时编辑预览、`code_editor` 多光标与 `Ln/Col` 状态栏、`virtual_table` 空态与富单元格、`command_palette` 消除与顶层 `Ctrl+K` 冲突、`empty`/`result` 接入矢量插画）。 | 每个核心组件页均覆盖“基础→尺寸→变体/插槽→状态/校验→受控与边界”完整梯度，所有 `demo_card` 代码片段与实际预览 100% 一致。 |
| `REQ-KGY-STUDIO-05` | **P2** | `packages/kaguya_studio` | **搜索键盘导航、文档页响应式与 Interactive Props Playground**：① `search_modal` 支持 `ArrowUp`/`ArrowDown` 焦点移动与卡片级/别名索引；② 修复 `platform_mcp_doc` 权限徽章与 `shader_gpu_doc`/`splash` `quality` 静态快照；③ `i18n_net_query_doc` 新增 `ui_query` + `resource_boundary` 交互沙盒；④ 为高频核心组件页（`Button`/`Card`/`Switch`/`Select`/`Tabs`/`Modal`/`Toast`）增加顶置交互式 Props Playground（实时切换属性并生成可复制 MoonBit 代码）。 | 键盘纯操作可在 `Ctrl+K` 中精准跳转任意页面/卡片；Playground 生成代码符合 Kaguya 规范且可直接复制运行。 |

---

## 4. 核心接口与数据结构契约草案

> 以下契约用于统一 Phase 20–21 跨包演进方向（采用 `mbt nocheck` 标注，实现时由 `.mbti` 最终冻结）。

### 4.1 统一控件尺寸、状态与语义色 Token（`packages/ui_dsl/theme.mbt`）

```mbt nocheck
/// 统一四档控件尺寸枚举（严格对齐 Naive UI 22 / 28 / 34 / 40px 高度网格）
pub(all) enum ControlSize {
  Tiny
  Small
  Medium
  Large
}

/// 统一表单校验/视觉状态（跨 Input / Select / DatePicker / FormItem 复用）
pub(all) enum InputStatus {
  Default
  Warning
  Error
}

/// 扩展 ThemeTokens（保留所有既有字段与默认值，向后兼容）
/// 新增字段包括：
/// - info / info_hover / info_pressed / info_suppl
/// - accent_pressed / accent_suppl（并提亮 Dark 模式 accent_primary / accent_hover）
/// - success_hover / success_pressed / warning_hover / warning_pressed / danger_hover / danger_pressed
/// - height_tiny (22.0) / height_sm (28.0) / height_md (34.0) / height_lg (40.0)
/// - focus_ring_blur (4.0) / focus_ring_spread (2.0) / focus_ring_alpha (0.25)
/// - motion_fast_ms / motion_normal_ms / motion_slow_ms
```

### 4.2 可视化表单上下文与通用 `Popover` 契约（`packages/ui_widgets`）

```mbt nocheck
/// Form 上下文向下统一下发 size / disabled / label 布局
pub fn form(
  controller : @ui_form.FormController,
  size? : @ui_dsl.ControlSize,
  disabled? : Bool,
  label_placement? : FormLabelPlacement, // Top | Left
  label_width? : Float,
  inline? : Bool,
  children~ : Array[@ui_dsl.Node],
) -> @ui_dsl.Node

pub fn form_item(
  label~ : String,
  field? : @ui_form.FormField[?], // 或绑定 error/validating 信号
  required? : Bool,
  children~ : () -> @ui_dsl.Node,
) -> @ui_dsl.Node

/// 基于 ui_base::headless_popover 的通用带样式浮层
pub fn popover(
  trigger~ : () -> @ui_dsl.Node,
  content~ : () -> @ui_dsl.Node,
  placement? : @ui_base.FloatingPlacement,
  trigger_mode? : PopoverTrigger, // Hover | Click | Focus | Manual
  show_arrow? : Bool,
  delay_ms? : Float,
  open? : @ui_reactive.Signal[Bool],
) -> @ui_dsl.Node
```

### 4.3 `DataTable` 富单元格与自定义排序器契约（`packages/ui_table`）

```mbt nocheck
/// 在保留既有 cell_text 极速路径的同时，支持可选富节点单元格渲染与类型化排序器
pub(all) struct TableColumn[Row] {
  id : String
  title : String
  width : Float
  align? : ColumnAlign // Left | Center | Right
  fixed? : ColumnFixed // None | Left | Right
  render_cell? : (Row, Int32) -> @ui_dsl.Node
  sorter? : (Row, Row) -> Int32
  filter_options? : Array[(String, String)]
}
```

### 4.4 `engine_core` 零分配文本缓存键与 `ui_reactive` 游标契约

```mbt nocheck
/// packages/engine_core/text.mbt — 消除每帧字符串拼接查表
priv struct ShapingKey {
  content : String
  fs_bits : UInt32
  weight_mono : UInt16
} derive(Eq, Hash)

priv struct LineBreakKey {
  content : String
  fs_bits : UInt32
  weight_mono_align : UInt32
  width_q : Int32 // -1 表示 None (unwrapped)
} derive(Eq, Hash)
```

---

## 5. 全局验收门禁（Definition of Done）

每个 Phase 合并前必须满足以下门禁，全部命令零警告零失败：

1. **双端静态校验与格式**：
   ```bash
   moon info && moon fmt --check
   moon check --deny-warn --target all
   moon test --target all
   ```
2. **Dev V8 宿主工作区校验**：
   ```bash
   cd packages/dev_host_v8 && moon info && moon fmt --check && moon check --deny-warn --target native && moon test --target native
   ```
3. **文档与 Skill 同步校验**：
   ```bash
   moonx scripts/check_docs_sync.mbtx
   ```
4. **性能与像素无损校验（Phase 20 强制）**：
   - 运行 `cmd/bench`（GPU + CPU 双后端、含新增 Keyed/Protocol/Text/Pointer 场景），留存优化前后基线对比表；
   - 运行全量 Headless 截图与布局回归测试（含 `studio_wbtest.mbt` 双视口 `1280×820` & `640×760` 零 `ContainerOverflow`）；
   - 涉及 C 层改动（`platform_window` / `local_ipc` / `ui_image/native`）须验证无内存越界与泄漏（Windows/Linux 实机或 ASan）。
5. **Release 零膨胀核验**：确认 `cmd/main` 依赖图未引入 `dev_host_v8`、`unmbt/v8` 或未使用的可选包。
