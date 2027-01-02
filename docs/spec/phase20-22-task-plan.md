# Kaguya 下一阶段任务拆解与实施计划（Phase 20–22 WBS）

> **文档定位**：面向开发团队与 AI Agent 新会话的直接可执行任务清单（WBS），承接 [phase20-22-requirements.md](phase20-22-requirements.md) 与已闭环的 Phase 0–19。
>
> **使用方式**：按 **Wave（波次）** 顺序推进；同一 Wave 内无前置依赖的任务可并行分发给多个开发者/Subagent。每个任务完成后均须通过其独立验证项，每个 Phase 结束前跑通全量门禁。

---

## 1. 全局推进拓扑与并行泳道

```mermaid
flowchart LR
  subgraph P20["Phase 20: 无损性能优化与基准"]
    W20A["Wave 20A: 基准补盲 + Reactive/DSL/Protocol"]
    W20B["Wave 20B: Engine 布局/动画/文本/命中"]
    W20C["Wave 20C: Native GPU/Event/Font/CPU/IPC"]
    W20D["Wave 20D: Image/SVG/Lottie + Table/Editor"]
    W20A --> W20B --> W20C
    W20B --> W20D
  end

  subgraph P21["Phase 21: Design Tokens 与 Naive UI 对标"]
    W21A["Wave 21A: ThemeTokens / ControlSize / Focus / Easing"]
    W21B["Wave 21B: 存量 8 大 Bug 修复 + API 收敛"]
    W21C["Wave 21C: P0 核心缺口组件 (Form/Popover/Pagination/Tag/Spin/Table)"]
    W21D["Wave 21D: P1 高频组件补齐与深度对标"]
    W21A --> W21B --> W21C --> W21D
  end

  subgraph P22["Phase 22: Studio 与示例全面重塑"]
    W22A["Wave 22A: Studio P0 语言热切换 + 溢出/Demo 修复"]
    W22B["Wave 22B: 独立路由重构 + 0 演示全补齐"]
    W22C["Wave 22C: 47 页 Naive UI 原子多卡升级"]
    W22D["Wave 22D: 搜索导航 / 沙盒 / Props Playground"]
    W22A --> W22B --> W22C --> W22D
  end

  W20D --> W21C
  W21B --> W22A
  W21C --> W22B
  W21D --> W22C
```

> **快速见效建议（Wave 0 应急止血包）**：若希望先立竿见影消除用户侧最痛的体验问题，可优先并发切出 3 个极短平快任务：**`T22-01`（Studio 全站语言切换冻结 P0 修复）**、**`T20-07`（HiDPI 冷启动双重光栅 OPT-01）** 与 **`T21-03`（`split_pane` 鼠标拖拽 + `date_picker` 真实时间 + `steps` 对比度 + `ui_image` `ImageFit`）**。

---

## 2. Phase 20：全栈无损性能优化与基准观测体系

> **核心纪律**：所有任务均为 **100% 行为/像素无损优化（Bit-Identical）**。建议**先执行 `T20-01` 补齐 `cmd/bench` 基准并记录基线**，再逐波落地并量化收益。

### Wave 20A：基准补盲与响应式 / DSL / 协议热路径

| 任务 ID | 关联需求 | 优先级 | 目标文件与精确位置 | 具体实施要点 | 独立验证 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **T20-01** | `REQ-KGY-PERF-14` | **P1** | `cmd/bench/main.mbt:276-293`<br>`cmd/bench/scenes.mbt`<br>`cmd/bench/stats.mbt` | 1. 拆分统计 `reactive_ms`（将 `phase.set`/`theme.set` 计入专项指标及总耗时）；<br>2. 新增 3 个基准场景：Keyed `for_each`（挂载/过滤/洗牌）、`CommandWriter`/`decode_batch` 编解码、多行折行/`Ellipsis`/滚动+合成 `pointer_move`；<br>3. 在 `BenchResult` 导出 `nodes_laid_out`、`skipped_subtrees`、`shaping_misses`、`linebreak_misses` 并记录优化前基线。 | `moon run --target native cmd/bench` 产出完整基线 JSON/报表。 |
| **T20-02** | `REQ-KGY-PERF-01` | **P0** | `packages/ui_reactive/reactive.mbt:51-62, 83-84, 415-424, 492-507, 699-793, 860-893, 1356, 1497`<br>`packages/ui_reactive/dispatch.mbt:60-70, 148` | 1. `SubscriberNode` 新增 `dep_cursor`，重跑 `Effect`/`Memo` 命中未变依赖 $O(1)$ 原地更新版本号，尾部多余再拆卸并避免 `capacity=len-1` 二次扩容；<br>2. `flush_pending` 改读游标 `head` + `clear()`，内联 `queued`/`pass_epoch`/`pass_count` 移除 `pending_ids` 与 `pass_counts` `Map`；<br>3. `register_scope_owned_source` 与 `dispose` `audits` 仅在 `diagnostics_enabled` 时执行；<br>4. `drain_ui_tasks` 维护 COW `poller_snapshot`；`UiChannel::try_recv` 改读游标队列。 | `moon test --target all packages/ui_reactive` 全绿；新增 200 订阅者翻转单测验证通知顺序、循环检测与耗时线性扩展。 |
| **T20-03** | `REQ-KGY-PERF-02` | **P0** | `packages/ui_reactive/reactive.mbt:621-660`<br>`packages/ui_dsl/theme.mbt:205-253, 350-363` | 1. `@ui_reactive` 暴露 `has_active_scope() -> Bool`；<br>2. `bind_visual_style` / `bind_text_style` / `bind_layout_style` / `bind_transform` 在 `has_active_scope()` 为真时跳过 `capture_context_snapshot()` 与 `with_context_snapshot`，直接依赖 `use_effect` 已绑定的 `owner_scope` 祖先链。 | `moon test --target all packages/ui_dsl` 全绿；核验嵌套 `provide_theme` 切换后动态样式更新完全一致。 |
| **T20-04** | `REQ-KGY-PERF-03` | **P0** | `packages/ui_protocol/codec.mbt:3-37, 742-758` | 将 `CommandWriter` 内部缓冲改为几何扩容 `FixedArray[Byte]` + `len`，`finish()` 原地回填前 8B `BatchHeader` 并单次切片输出（保留零额外拷贝路径）；至少用 `blit_from_bytes` 替代标量循环。 | `moon test --target all packages/ui_protocol` 全绿；协议基准吞吐提升 ≥2x。 |
| **T20-05** | `REQ-KGY-PERF-04` | **P0** | `packages/ui_dsl/dsl.mbt:459-540, 888-958, 1251-1258, 1463-1529, 1625-1679`<br>`packages/ui_dsl/style.mbt:91-270`<br>`packages/engine_core/arena.mbt:1891-1912` | 1. `for_each` / `for_each_reactive` 空列表或全量替换走正向 `0..<n` 尾插（`index=-1`）；常规重排改用索引结构/锚点 $O(1)$ 插入；移除 `for_each_reactive` 冗余 `item_memo`；<br>2. `Style::of` 构造时计算位掩码 `flags` 并新增单遍 `Style::fold_static()`，避免 6–8 遍遍历与大结构体拷贝。 | `moon test --target all packages/ui_dsl packages/engine_core`；Keyed `for_each` 1,000 项基准验证 $O(N)$/$O(N\log N)$ 加速。 |

### Wave 20B：引擎核心（布局、动画、文本缓存、软光栅、命中测试）

| 任务 ID | 关联需求 | 优先级 | 目标文件与精确位置 | 具体实施要点 | 独立验证 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **T20-06** | `REQ-KGY-PERF-05` | **P0** | `packages/engine_core/layout.mbt:516-971, 1020-1060, 1515-1519, 1610, 1865`<br>`packages/engine_core/arena.mbt:1791-1830` | 1. `NodeArena` 新增 SoA 同帧测量缓存（每 `slot` 2 槽位按 `layout_epoch` 校验）；<br>2. Grid 在 `content_w > 0` 且无 `GridTrack::Auto` 列时跳过第一遍全量测量；<br>3. `layout_slot` 自顶向下传递 `size_externally_fixed`，为外部定尺寸容器（如定宽列下 `Fill × Px`、固定/Fr Grid 单元格）置位 `NODE_FLAG_TIGHT`。 | `moon test --target native packages/engine_core`；`cmd/bench` `complex` 中 `nodes_laid_out` 从 ~650 降至 ~80。 |
| **T20-07** | `REQ-KGY-PERF-06` | **P0** | `packages/engine_core/animation.mbt:431-444, 470-488, 513-547, 606-617`<br>`packages/engine_core/a11y.mbt:625-641`<br>`packages/engine_core/headless.mbt:1964-2114` | 1. `AnimationTrackArena` 新增 `active_lookup : Map[UInt64, Int32]`，同步维护 swap-remove 映射与 `clone_snapshot`/`restore_from`；<br>2. `HeadlessApp::pointer_move` 单次 `hit_test_top_slot` 后复用 `next` 沿 `parent` 链处理滚动条、冒泡 `PointerMove` 与光标解析。 | `engine_core` 动画与事件测试全绿；`pointer_move` 基准耗时下降 ≥60%。 |
| **T20-08** | `REQ-KGY-PERF-07` | **P0** | `packages/engine_core/text.mbt:1072-1258`<br>`packages/engine_core/gpu_batch.mbt:1697, 2002`<br>`packages/engine_core/raster.mbt:1804-1810, 2600` | 1. 引入 `#derive(Eq, Hash)` `ShapingKey` / `LineBreakKey` 实现零字符串分配查表；<br>2. 修复 `get_or_layout` 中 `fits_unwrapped` 写入键与查找键不一致的永久 Miss；<br>3. 新增 `TextLayoutCache::get_or_truncate_ellipsis`（复用 `get_or_shape` 与 `"…"` 宽度）接入 `emit_display_slot`；<br>4. `Framebuffer::draw_text` 接入缓存；`GpuSceneCompiler` 增加 `image_entries : Map[UInt64, AtlasImageSlot]` 替代 `"I:..."` 键。 | 稳态帧 `shaping_misses`/`linebreak_misses` 为 `0`；Ellipsis 表格滚动/悬停测试 0 像素差异。 |
| **T20-09** | `REQ-KGY-PERF-08` | **P1** | `packages/engine_core/effects_raster.mbt:80-124, 216-471`<br>`packages/engine_core/raster.mbt:1918-1919, 2977`<br>`packages/engine_core/gpu_batch.mbt:381-386, 691-710, 1065-1113, 1707`<br>`packages/engine_core/a11y.mbt:564-605`<br>`packages/platform_window/window.mbt:1691-1725` | 1. `effects_raster.mbt` 将 `cos`/`sin` 提至像素循环外、`clip_radius <= 0.01` 短路、`draw_text` 改整数 `div255_round`；<br>2. `compute_swapchain_damage`/`ensure_quad_capacity` 改用 `blit_to`；复用 `scratch_premul` 消除动态画布每帧预乘分配；<br>3. `sync_a11y` 复用单次 `A11yTreeSnapshot`、`emit_a11y_slot` 自顶向下传 `(has_scroll_ancestor, ox, oy)` 并删除冗余结构体拷贝、`build_display_list` 按 `live_count * 2` 预分配容量。 | Headless 软光栅像素回归 bit-identical；A11y 树单测全绿。 |

### Wave 20C：原生窗口、GPU/CPU 光栅、原生字体、A11y 桥接与 Dev IPC

| 任务 ID | 关联需求 | 优先级 | 目标文件与精确位置 | 具体实施要点 | 独立验证 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **T20-10** | `REQ-KGY-PERF-09` | **P0** | `packages/platform_window/window.mbt:1254-1266, 2017-2028, 2214-2216, 2466-2536, 2707-2759`<br>`packages/platform_window/window_stub.c:123-156, 222-331, 405-436, 1100-1102, 3836-3881` | 1. **OPT-01**：`run_window` 在挂载组件前立即 `engine.set_scale_factor(win.scale_factor())`；<br>2. **OPT-05**：缓存 `is_linux_backend`、Win32 `dwmapi`/`advapi32` 函数指针与强调色（`WM_SETTINGCHANGE` 刷新），消除 Linux 每帧 `fopen(kdeglobals)`；`idle_skipped` 且外围视觉状态不变时跳过 `render_and_present`；拆分 `c_win_pump_os_messages` + 复用 `FixedArray[Byte]` 零分配 `poll_event`；合并 `window_metrics` FFI。 | Windows HiDPI（125%/150%）实机启动验证首帧无二次重排；空闲定时器 CPU/GPU 占用近 0。 |
| **T20-11** | `REQ-KGY-PERF-10` | **P0** | `packages/platform_window/gpu_d3d11.c:693-796, 1289-1581, 1925-1970`<br>`packages/platform_window/gpu_backend.c:992-1039, 1157-1173, 1427-1476, 2749-2885, 3202-3270`<br>`packages/platform_window/macos_backend.c:1179-1198, 1358-1449, 1586-1588`<br>`packages/platform_window/window.mbt:1405` | 1. **OPT-04 局部 Kawase Blur**：保持全屏 Viewport、按玻璃节点 `clip` 外扩因果依赖半径 $R$（4px 对齐）用 `CopySubresourceRegion` + `RSSetScissorRects` 执行局部模糊，相邻同参数无遮挡玻璃复用结果；<br>2. MoonBit 传入 `has_special` 取消 C 端全扫，`buffer_age == 0` 跳过 `sync_damage_rects`；<br>3. Atlas 改用 GPU `ClearRenderTargetView`/FBO `glClear` 并延迟创建首张目标纹理；<br>4. 缓存 `cb_viewport`、GL Context、macOS 静态 `KgyObjcSel`/`drawableSize`、D3D11 `staging_tex`。 | 毛玻璃模板（`weather`/`player`）与 Studio 特效页截图对比 0 视觉偏差；`cmd/bench` GPU 帧耗时下降。 |
| **T20-12** | `REQ-KGY-PERF-13` | **P1** | `packages/platform_window/text_backend.c:889-925, 1084-1127, 1437-1445`<br>`packages/platform_window/macos_backend.c:683-828`<br>`packages/platform_window/cpu_raster.c:912-1041, 1450-1455, 1885-1920, 2133-2223, 2349-2493`<br>`packages/platform_window/window_stub.c:86-98` | 1. **OPT-09**：Linux 缓存 `hb_fonts[8]`/`hb_buf`；macOS 缓存 `CGColorSpace`/可扩容 `CGBitmapContext`；Win32 删 `BindDC` 前冗余 `memset` + 64-bit 跳空行 + 拆分 Emoji 分支；减少字形二次切片拷贝；<br>2. **OPT-10**：SSE2/NEON 矢量化 `fast_1to1` 字形/图像混合与 RGBA↔BGRA；增加 64-bit `band_xmasks` 过滤；持久复用 `BackdropEffect` 缓冲；`StreamingSurface` 走常规多线程脏瓦片管线。 | `cmd/bench --cpu` 文本/图像吞吐提升 2x–4x；与标量结果逐像素比对 0 误差。 |
| **T20-13** | `REQ-KGY-PERF-13` | **P1** | `packages/platform_window/a11y_bridge.c:738-825, 1335-1346, 1536-1562`<br>`packages/local_ipc/ipc_stub.c:394-495, 733-785`<br>`packages/dev_host_v8/v8_bridge.mbt:508-518, 675-726` | 1. **OPT-11**：`a11y_bridge.c` 构建 `id -> idx` 开放寻址哈希与兄弟链表，AccessKit JSON 改为按需惰性序列化；<br>2. **OPT-12**：`ipc_stub.c` 内嵌 8KiB 读缓冲与连接级持久 `OVERLAPPED` 事件；`dev_host_v8` 按 `Context` 生命周期缓存 `__kaguya_dispatch` 函数句柄。 | `packages/local_ipc`、`packages/dev_host_v8` 测试全绿；`kaguya_ctl tree/snap` 吞吐显著提升。 |

### Wave 20D：媒体解码与大数据量组件（`ui_image`, `ui_svg`, `ui_lottie`, `ui_editor`, `ui_table`）

| 任务 ID | 关联需求 | 优先级 | 目标文件与精确位置 | 具体实施要点 | 独立验证 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **T20-14** | `REQ-KGY-PERF-12` | **P0** | `packages/ui_image/image.mbt:282, 317, 487-577`<br>`packages/ui_image/native/native.mbt:41, 76-83`<br>`packages/ui_image/native/image_stub.c:328-360, 466-475` | **OPT-06**：`DecodedImage` 绑定稳定共享 `image_id`；`slice.to_array()` 改 `.to_owned()`；`use_image` 合并相同 `cache_key` 并发 URL 请求；Win32 缓存静态 `IWICImagingFactory *`；修复 `decode_file_rgba` 失败双重解码。 | `moon test --target all packages/ui_image`；单测验证 30 个同源 `image()` 共享唯一 `image_id`。 |
| **T20-15** | `REQ-KGY-PERF-12` | **P0** | `packages/ui_svg/{widget.mbt, icon.mbt, svg_parser.mbt, vector.mbt}`<br>`packages/ui_lottie/lottie.mbt:841-843, 1027-1030` | **OPT-07**：新增 `SvgDocument` LRU 缓存；`svg_icon` 命中 `static_svg_cache` 直接跳过 XML 解析；解析阶段预编译静态 `<path d>` 为 `VectorPath` 及 SMIL 数值数组；`LottieAnimation::parse` 预编译 `AnimShape::Static` 与 `by_ind` 表；`VectorCanvas` 持有可复用 `cov_scratch`/`row_cov_scratch`。 | `moon test --target all packages/ui_svg packages/ui_lottie`；`cmd/bench` `complex` 矢量帧耗时与 RSS 明显下降。 |
| **T20-16** | `REQ-KGY-PERF-11` | **P0** | `packages/ui_editor/editor.mbt:532-547, 647-656, 898-934, 1014-1052, 1256-1308, 1567-1785` | **OPT-03**：`EditorUndoEntry` 改为快照 `(pieces.copy(), total_len, cursors)`；拆分 `doc_version` 与 `cursor_version` 并缓存 `line_offsets`（$O(\log N)$）；移除每 Span 独立选区 `use_effect` 改为顶层单 Effect 增量更新；实现定高行垂直虚拟化（上下 Spacer）与 $O(1)$ `hit_test_editor`。 | `moon test --target all packages/ui_editor`；新增 2,000 行大文件挂载/输入/方向键/Undo 压力测试，验证挂起节点数仅为可视行数。 |
| **T20-17** | `REQ-KGY-PERF-11` | **P0** | `packages/ui_table/table.mbt:46-123, 136-251, 308-344, 576-969`<br>`packages/ui_widgets/widgets.mbt:2575-2593, 2727-2749` | **OPT-08**：`TableState` 内部维护 `selected_set`/`expanded_set` `Map` 实现 $O(1)$ 查询与计数；排序采用 Schwartzian 预提取键数组；过滤采用零分配 ASCII 忽略大小写匹配；按 `col_id` 拆分独立 `Signal[Float]` 列宽信号；优化 `VirtualListState::item_offset` 遍历开销。 | `moon test --target all packages/ui_table packages/ui_widgets`；新增 10,000 行全选/排序/列拖拽单测。 |

---

## 3. Phase 21：Design Tokens 统一与组件库 Naive UI 深度对标

### Wave 21A：Design Tokens、尺寸、Focus Ring 与缓动曲线底座

| 任务 ID | 关联需求 | 优先级 | 目标文件 | 具体实施要点 | 独立验证 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **T21-01** | `REQ-KGY-UI-01` | **P0** | `packages/ui_dsl/theme.mbt`<br>`packages/ui_widgets/*.mbt` | 新增 `info`/`info_hover`/`info_pressed`/`info_suppl` 及 `accent`/`success`/`warning`/`danger` 完整 `*_hover`/`*_pressed`/`*_suppl` Token；提亮 `ThemeTokens::dark()` 主色与悬停态；将 `alert`/`toast`/`timeline`/`result` 的 `Info` 切换至 `t.info`；清除 `widget_brighten_color` 与散落透明度硬编码。 | 明暗双主题对比度单测；现有组件测试全绿。 |
| **T21-02** | `REQ-KGY-UI-02` | **P0** | `packages/ui_protocol/style.mbt`<br>`packages/engine_core/animation.mbt`<br>`packages/ui_dsl/theme.mbt`<br>`packages/ui_widgets/*.mbt` | 1. 引入统一 `ControlSize::{Tiny, Small, Medium, Large}` 与高度 Token（`22/28/34/40px`），对齐圆角与字号 Token 消费；<br>2. 抽离统一 Focus Ring Helper 替换 4 处重复实现，为 `button`/`select`/`checkbox`/`radio_group`/`switch_toggle`/`slider`/`tabs` 全补齐键盘 Focus Ring；<br>3. `@ui_protocol.Easing` 支持 `CubicBezier(x1, y1, x2, y2)` 并在 `engine_core` 实现求值，动效预设统一至 `ui_dsl/theme.mbt`。 | 同行控件高度对齐单测；`CubicBezier` 曲线单测；Tab 焦点环 Headless 断言。 |

### Wave 21B：存量组件 8 大真实 Bug 清零与 API 收敛

| 任务 ID | 关联需求 | 优先级 | 目标文件 | 具体实施要点 | 独立验证 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **T21-03** | `REQ-KGY-UI-03` | **P0** | `packages/ui_widgets/desktop_widgets.mbt:628-678, 3156`<br>`packages/ui_widgets/date_picker.mbt:15-30`<br>`packages/ui_widgets/desktop_widgets_extra.mbt:721`<br>`packages/ui_image/image.mbt:559`<br>`packages/ui_widgets/form_widgets.mbt` | 1. `split_pane` 增加鼠标 `PointerDown/Move/Up` 拖拽、`EwResize`/`NsResize` 光标与 hover 高亮；<br>2. `ui_image::image` 实现 `Contain/Cover/Fill/ScaleDown` 裁剪/缩放并支持开启 `previewable_image` 灯箱；<br>3. `date_picker` 去除 `2026-04-15` 硬编码，接入真实时间并支持注入 `today`；<br>4. `steps` 徽标绑定动态高对比文字色；<br>5. `number_input` 支持可空清空语义与长按步进。 | 5 项缺陷各配 Headless 回归单测并全绿。 |
| **T21-04** | `REQ-KGY-UI-03` | **P0** | `packages/ui_widgets/overlays.mbt`<br>`packages/ui_widgets/desktop_widgets.mbt`<br>`packages/ui_widgets/widgets.mbt:1908`<br>`packages/ui_markdown/markdown.mbt:466` | 1. `modal` 改为 `show()` 懒挂载，`modal`/`alert_dialog`/`drawer` 全面接入 `@ui_base.FocusTrapState`（含关闭归焦）；<br>2. `input_group` 移除裁切子光晕的 `clip_overflow()` 改用边界圆角方案；<br>3. `ui_markdown` `MarkdownInline::Link` 绑定指针/下划线/`on_link_click` 回调，补齐有序列表 `1.`。 | `modal` 未开时 0 弹窗节点断言；Tab 锁焦单测；Markdown 链接点击与有序列表单测。 |
| **T21-05** | `REQ-KGY-UI-04` | **P1** | `packages/ui_widgets/{widgets.mbt, form_widgets.mbt, desktop_widgets_extra.mbt, overlays.mbt, deprecated.mbt}` | 收敛重复组件：`textarea` 吸收 `text_area`、`color_picker` 整合 `hex_color_picker` 可编辑输入框与色板、`upload` 吸收 `file_dropzone` 的 `accept_extensions`/`on_rejected` 与 `upload_dropzone`、将 `accordion` 移至 `deprecated.mbt` 并保留兼容签名。 | `moon info` 审阅 `.mbti` 确认零破坏性删除；全目标测试通过。 |

### Wave 21C：P0 核心缺失组件与企业级阻断能力补齐

| 任务 ID | 关联需求 | 优先级 | 目标文件 | 具体实施要点 | 独立验证 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **T21-06** | `REQ-KGY-UI-05` | **P0** | `packages/ui_form/form.mbt`<br>`packages/ui_widgets/form_widgets.mbt` | 实现可视化 `form` 与 `form_item` 组件（`label`/`label_placement`/`label_width`/`inline`/必填 `*`/底部错误展开动画），通过 Context 自动向内部输入控件下发 `size`/`disabled`/`InputStatus`。 | 全控件综合表单 Headless 测试（含 `matches_field` 与延迟异步 `validating`）。 |
| **T21-07** | `REQ-KGY-UI-06` | **P0** | `packages/ui_widgets/overlays.mbt`<br>`packages/ui_widgets/desktop_widgets.mbt:2350` | 基于 `ui_base::headless_popover` + `compute_floating_position` 封装带样式 `popover`（12 向、`flip`/`shift`、箭头、`Hover`/`Click`/`Focus`/`Manual`、`header`/`footer`）与 `popselect`；同步改造 `tooltip`（12 向、`delay_ms`、反转深底）、`popconfirm`（任意 `Node` 触发、紧凑按钮、异步 `loading`）与 `dropdown_menu`（任意 `Node` 触发、hover、视口防溢出、子菜单/分组/分割线/图标）。 | 视口四角边缘翻转防溢出 Headless 单测；任意 `Node` 触发器交互测试。 |
| **T21-08** | `REQ-KGY-UI-07` | **P0** | `packages/ui_widgets/{controls.mbt, desktop_widgets.mbt, desktop_widgets_extra.mbt}` | 1. 升级 `pagination`：页码按钮组、省略号快翻（`«`/`»`）、`page_sizes`、`show_quick_jumper`、总条数、禁用语义；<br>2. 拆分 `tag`（语义浅底/边框、四档尺寸、`closable`/`checkable`/`round`/`bordered`/`icon`）与角标 `badge_overlay`（`children`/`count`/`max=99`/`dot`/`show_zero`/`offset`/`processing`）；<br>3. 新增 `spin_box` / `spin_overlay` 遮罩容器（支持描述文案与 `delay_ms`）。 | 各组件 Headless 交互、边界值（0/99+/多页省略）与明暗主题单测全绿。 |
| **T21-09** | `REQ-KGY-UI-08` | **P0** | `packages/ui_table/table.mbt` | 补齐 `render_cell : (Row, Int32) -> Node`、自定义 `sorter`、横向滚动表头同步 + 右侧固定列、列头筛选下拉、内置分页联动、汇总行 `summary`、空数据 `empty_state`、`loading` 遮罩、`striped`、`align` 及轻量静态 `table`。 | 富单元格渲染 + 数值排序 + 空态 + 右侧冻结列 Headless 测试。 |

### Wave 21D：P1 高频业务组件补齐与存量组件深度对标 Naive UI

| 任务 ID | 关联需求 | 优先级 | 目标文件 | 具体实施要点 | 独立验证 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **T21-10** | `REQ-KGY-UI-09` | **P1** | `packages/ui_widgets/{widgets.mbt, controls.mbt, desktop_widgets_extra.mbt}` | 深度升级 `button`（4 尺寸、完整语义色、`tertiary`/`quaternary`/`dashed`/`text`/`round`/`circle`/`block`、`icon` 插槽、`loading`、`button_group`）、`card`（结构化插槽与变体）、`avatar_group`、`divider`（内嵌标题/`dashed`）、`watermark`（`rotate`/`fullscreen`/动态平铺）、`collapse`（懒挂载）、`scroll_view`（`x_scrollable`/`on_scroll`）；新增 `icon_wrapper`、`typography`（语义 `text`/色条标题）与 `ellipsis`（自动 Tooltip + `line_clamp`）。 | 通用组件全变体双端测试全绿。 |
| **T21-11** | `REQ-KGY-UI-10` | **P1** | `packages/ui_widgets/{controls.mbt, overlays.mbt, form_widgets.mbt, desktop_widgets.mbt, date_picker.mbt}` | 深度升级 `select`/`multi_select`（尺寸/状态/搜索/清空/键盘/`Fixed` 滚动/`OptGroup`/单禁用/`tag`/`remote`/`virtual_scroll`/`render_option`/`max_selection`/`Backspace`）；浮动 `auto_complete` 替代平铺 `combobox`；`checkbox` 半选 + `checkbox_group`；`radio_button_group` + 单项禁用；`switch`（尺寸/`loading`/插槽/方形）；`slider`（`range`/Tooltip/`marks`/`vertical`/`Fill`）；`date_range_picker`/`datetime_range_picker`/年月面板/`is_date_disabled`/`shortcuts`/`TimePicker` 自动滚至选中；`cascader` 多选/hover/搜索；新增 `tree_select`、`dynamic_input`、原位 `dynamic_tags`；`upload` `image-card`/`image`；`textarea`/`input_otp`/`rate` 补齐缺失态。 | 录入组件统一高度、校验态与键盘操作全量 Headless 单测。 |
| **T21-12** | `REQ-KGY-UI-11` | **P1** | `packages/ui_widgets/{overlays.mbt, controls.mbt, desktop_widgets.mbt, desktop_widgets_extra.mbt}` | 深度升级多级 `menu`/`sidebar`（`Submenu`/手风琴/折叠 Tooltip/水平/`inverted`）、`tabs`（`card`/`bar`/`line`/`segment`/`closable`/`addable`/垂直方位/禁用/插槽/共享滑行条）、`breadcrumb`（hover/图标/下拉）、`progress`（`circle`/`dashboard`/百分比/`status`/`processing`/`Fill`）、`tree_view`（虚拟滚动/拖拽/懒加载/图标/虚线/单禁用/右键）、`descriptions`（`Node` 值/左标签）、`drawer`（滚动正文/`footer`/`header_extra`/`resizable`）、`message`/`toast`（`Loading`+`update`/`keep_alive_on_hover`/全方位/`action`/`max`）、`timeline`（水平/交替/虚线/图标）、`result`/`empty`/`stat_card` 补齐插槽与尺寸；新增轻量 `code_block` 与 `list`/`list_item`/`thing`。 | 展示/导航/反馈组件双端编译与 Headless 回归全绿。 |
| **T21-13** | `REQ-KGY-UI-12` | **P2** | `packages/ui_widgets/`（按需分文件） | P2 扩展池（按业务需求逐个排期）：`transfer`、`carousel`、`calendar`、`number_animation`、`countdown`、`affix`、`anchor`、`mention`、`qr_code`、`log_viewer`、`relative_time`。 | 按单个组件独立 PR 与单测交付。 |

### Phase 21 三路审计收口与分层排期（Phase 22 协同调优 & Phase 22 后增量切片）

> Phase 21 全部 P0/CRITICAL 缺陷、核心双层抽离与 API 冻结项在 Phase 22 动工前完成；其余视觉细节调优与高复杂度增强按收益与依赖分为以下两档持久化跟踪，避免阻塞 Phase 22 主线：

#### A. 和 Phase 22 一起改（边做页面边验收 —— 靠双视口实机页面驱动调优）

| 跟踪项 | 联动 Phase 22 任务 | 目标文件 | 具体优化与验收要点 |
| :--- | :--- | :--- | :--- |
| **P21-CO-01** | `T22-06`（`VirtualTable` 页） | `packages/ui_table/table.mbt` | 补齐 `DataTable` 横向滚动表头同步与真 sticky 左右固定列，在 `1280×820` 与 `640×760` 双视口实机页面中联调并纳入 `studio_wbtest.mbt` 零溢出验收。 |
| **P21-CO-02** | `T22-04`（`Typography & Ellipsis` 页） | `packages/ui_widgets/general_widgets.mbt` | 将 `ellipsis` 升级为基于容器实测宽度/文本溢出的自适应 Tooltip 触发，避免非溢出场景误弹提示。 |
| **P21-CO-03** | `T22-06`（`Watermark` 页） | `packages/ui_widgets/desktop_widgets_extra.mbt` | `watermark` 接入容器实测尺寸动态计算平铺行列，替换静态网格估算，验证明暗与窗口缩放效果。 |
| **P21-CO-04** | `T22-04`（`Pagination` 独立页） | `packages/ui_widgets/desktop_widgets.mbt` | 统一 `pagination` 页码按钮、`page_sizes` 下拉与 `quick_jumper` 输入框高度对齐至 `30px`（基线一致、窄屏可优雅折行）。 |
| **P21-CO-05** | `T22-05` / `T22-06`（`Divider` / `Timeline` 页） | `packages/ui_widgets/controls.mbt`<br>`packages/ui_widgets/desktop_widgets_extra.mbt` | `divider(dashed=true)` 与 `timeline` 虚线连接线升级为真实虚线段渲染（替代实线降级），在对应组件页直观验收。 |
| **P21-CO-06** | `T22-05` / `T22-06`（`Modal` / `Drawer` / `Tabs` / `Select` 页） | `packages/ui_widgets/overlays.mbt`<br>`packages/ui_widgets/desktop_widgets.mbt` | 将存量 `modal` / `drawer` / `tabs` / `select` 内部进一步迁至 `@ui_base.headless_dialog` / `headless_tabs` / `headless_select`（保持对外签名 100% 兼容，借双视口回归与交互页面同步验证）。 |
| **P21-CO-07** | Phase 22 收口 | `README.md` | 修复既有 `README.md` 中 `readme_doc_counter` 未定义导致的 `check_docs_sync.mbtx` 校验失败，确保 Phase 22 收口时文档同步检查 100% 绿灯。 |

#### B. 放在 Phase 22 之后（独立增量切片 —— 复杂度高且不阻塞 Phase 22 验收）

| 跟踪项 | 目标包/文件 | 具体能力范围 | 独立交付原则 |
| :--- | :--- | :--- | :--- |
| **P21-POST-01** | `packages/ui_widgets/desktop_widgets_extra.mbt`<br>`packages/ui_widgets/overlays.mbt` | `tree_view` 与 `select` 接入大数据量 `virtual_scroll` 虚拟滚动（复用 `VirtualListState` 定高窗口化渲染与键盘滚动定位）。 | 独立切片 + 10,000 节点压力单测。 |
| **P21-POST-02** | `packages/ui_widgets/desktop_widgets_extra.mbt` | `tree_view` 支持 `draggable` 节点拖拽重排（含落点上/内/下指示线、跨层级移动回调与祖先循环防呆）。 | 独立切片 + Headless 拖拽单测。 |
| **P21-POST-03** | `packages/ui_widgets/form_widgets.mbt` | `cascader` 多选模式（`multiple`、父子级联勾选策略 `all`/`parent`/`child`、已选 Tag 折叠展示与单项删除）。 | 独立切片 + 级联勾选回归单测。 |
| **P21-POST-04** | `packages/ui_widgets/date_picker.mbt` | `date_picker` 季度选择面板（`Quarter` / `QuarterRange`，Q1–Q4 网格、快捷项与区间禁用校验）。 | 独立切片 + 季度边界日期单测。 |
| **P21-POST-05** | `packages/ui_widgets/`（`T21-13` P2 扩展池） | 按业务需求逐个排期交付：`transfer`、`carousel`、`calendar`、`number_animation`、`countdown`、`affix`、`anchor`、`mention`、`qr_code`、`log_viewer`、`relative_time`。 | 每组件独立 PR、独立单测与 Studio 演示页。 |

---

## 4. Phase 22：Kaguya Studio / Demo Apps / Examples 全面重塑

### Wave 22A：P0/P1 阻断缺陷修复（语言切换、溢出、文案校准与示例清理）

| 任务 ID | 关联需求 | 优先级 | 目标文件与精确位置 | 具体实施要点 | 独立验证 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **T22-01** | `REQ-KGY-STUDIO-01` | **P0** | `packages/kaguya_studio/app.mbt:73-101`<br>`packages/kaguya_studio/pages/comp_inputs/*.mbt`<br>`packages/kaguya_studio/pages/comp_display/dispatch.mbt:2-8`<br>`packages/kaguya_studio/pages/labs/*.mbt`<br>`packages/kaguya_studio/chrome/{doc_layout.mbt, search_modal.mbt:35-44, theme_drawer.mbt:101}` | 1. 消除组件页、实验室页、`doc_layout` TOC 及 `search_modal`/`theme_drawer` 标题中的 `ctx.is_zh_peek()` / `untracked` 静态快照；<br>2. 让路由内容容器或标题/卡片/API 表/`toc_sig` 响应式订阅 `ctx.i18n.current_locale()`，确保点击 `header-lang-btn` 全站零延迟同步切换。 | 在 `studio_wbtest.mbt` 新增语言切换回归测试：停留在任意组件页与文档页点击 `header-lang-btn`，断言标题、正文、TOC、搜索弹窗标题均同步变为英文再切回中文。 |
| **T22-02** | `REQ-KGY-STUDIO-02` | **P1** | `packages/kaguya_studio/core/catalog.mbt`<br>`packages/kaguya_studio/pages/comp_inputs/picker_pages.mbt:310`<br>`packages/kaguya_studio/studio_wbtest.mbt:391` | 1. 逐项核对 `catalog.mbt` 中 7 处（`watermark`/`tooltip`/`checkbox`/`date-picker`/`multi-select`/`progress`/`rate`）及全量条目文案与真实实现完全一致；<br>2. 修复 `render_color_picker_page` 在 `640×760` 视口下的横向溢出，并将 `studio_wbtest.mbt:391` 的 `strict_overflow` 改回 `true`。 | `moon test --target native packages/kaguya_studio` 双视口全路由 0 溢出全绿。 |
| **T22-03** | `REQ-KGY-STUDIO-02` | **P1** | `packages/demo_apps/{counter_todo.mbt:8-138, showcase.mbt:48-157}`<br>`examples/recipes/recipes.mbt:4-344` | 1. `counter_todo.mbt` 移除硬编码 `0xFFFFFFU` 白底与静态主题快照，补齐 Todo 勾选框与删除交互；<br>2. `showcase.mbt` 移除 `"Phase 8"` 残留并绑定动态文字色；<br>3. `recipes.mbt` 真实化改造：`master_detail_settings` 按分组渲染真实不同表单、`command_palette_panel` 接入标准 `@ui_widgets.command_palette`、`form_wizard_with_toast` 接入 `ui_form` + `steps` + `toast_host`。 | `demo_apps` 与 `examples/recipes` 双端编译通过；暗色主题切换与交互行为 Headless 测试全绿。 |

### Wave 22B：信息架构重构与 0 演示 / 寄生组件独立建页

| 任务 ID | 关联需求 | 优先级 | 目标文件 | 具体实施要点 | 独立验证 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **T22-04** | `REQ-KGY-STUDIO-03` | **P1** | `packages/kaguya_studio/core/catalog.mbt`<br>`packages/kaguya_studio/pages/{comp_inputs, comp_display}/*.mbt` | 1. 将 8 个寄生组件独立成页：`Pagination`、`DynamicTags`、`GenUI / Dynamic UI`、`TimePicker`、`Spin`（归入 Feedback）、`SegmentedControl`（去重）、`Dropdown`、`SplitPane`（消除 `Menubar` 重复）；<br>2. 新增 0 演示能力独立页：`BackTop`（并挂载到 Studio 自身 `doc-content-scroll`）、`ScrollView`（含 `Hidden` 模式）、`WebView`（基于 `MockWebViewBackend` 演示 `navigate`/`set_html`/`eval_js`/`post_message`）、`SortableList`、`ResourceBoundary`、`Headless Primitives (ui_base)`、`Typography & Ellipsis`、`Popover`、`Tag` & `Badge`；<br>3. 补全所有 `catalog.mbt` 中英文关键词与别名。 | Studio 公开组件覆盖率 100%；`Ctrl+K` 搜索 `pagination`/`分页`/`tag_input`/`genui`/`spinner`/`back_top`/`webview` 等全部精准命中。 |

### Wave 22C：组件页对标 Naive UI 原子多卡体系升级

| 任务 ID | 关联需求 | 优先级 | 目标文件 | 具体实施要点 | 独立验证 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **T22-05** | `REQ-KGY-STUDIO-04` | **P1** | `packages/kaguya_studio/pages/comp_inputs/{general_pages.mbt, input_pages.mbt, selection_pages.mbt, picker_pages.mbt, upload_page.mbt}` | 升级 General 与 Data Input 全部组件页至原子多卡范式：`Button`/`Icon`（补占位与 Fallback）/`Tag`&`Badge`/`Avatar`（真实 `image_rgba` + `AvatarGroup` + 失败回退）/`Card`/`Kbd`（真实键盘高亮）/`Divider`/`Input`（`"🔍"` 换 `iconify_icon`）/`Textarea`/`Checkbox`（真半选态 + Group）/`Switch`/`Radio`/`Slider`/`Select`/`MultiSelect`/`Cascader`/`DatePicker`（Range/Shortcuts/禁用）/`ColorPicker`/`Rate`/`Upload`（照片墙/超限拒绝/禁用）/`InputOTP`/`Form`（全控件综合表单 + `matches_field` + 真延迟 `validating`）。 | `studio_wbtest.mbt` 全路由布局审计全绿；无 UntrackedRead 告警。 |
| **T22-06** | `REQ-KGY-STUDIO-04` | **P1** | `packages/kaguya_studio/pages/comp_display/{data_display_pages.mbt, data_display_advanced_pages.mbt, navigation_pages.mbt, feedback_pages.mbt}` | 升级 Data Display、Navigation 与 Feedback 全部组件页：`StatCard`/`Descriptions`/`Image`（4 种 `ImageFit` 对比 + 破损回退）/`Watermark`/`Timeline`（消除 4 个互斥 `show` 重建闪烁）/`Tree`/`VirtualTable`（空态 + 富单元格 + 分页）/`Markdown` & `GenUI`（左源码编辑 + 右实时预览双栏）/`CodeEditor`（多光标 + 底部 `Ln/Col`）/`Progress`/`Empty`&`Result`（SVG/Lottie 插画）/`Tabs`/`Breadcrumb`/`Steps`/`AppShell`/`CommandPalette`（消除与顶层 `Ctrl+K` 冲突）/`Modal`（强制模态/嵌套 Esc 出栈）/`Drawer`（长表单滚动/`mask_closable=false`）/`Toast`（全方位/`duration_ms=0`）/`Alert`/`Popconfirm`/`Tooltip`&`Popover`/`Menu`。 | `studio_wbtest.mbt` 全路由双视口零溢出；逐页核对代码预览与实机渲染一致性（含修复 `virtual-list` 400 vs 1000 与跳转 #350 vs #500 偏差）。 |

### Wave 22D：搜索导航、文档页沙盒与 Interactive Props Playground

| 任务 ID | 关联需求 | 优先级 | 目标文件 | 具体实施要点 | 独立验证 |
| :--- | :--- | :---: | :--- | :--- | :--- |
| **T22-07** | `REQ-KGY-STUDIO-05` | **P2** | `packages/kaguya_studio/chrome/search_modal.mbt`<br>`packages/kaguya_studio/pages/docs_visual/{platform_mcp_doc.mbt:246-248, shader_gpu_doc.mbt:9, i18n_net_query_doc.mbt}`<br>`packages/kaguya_studio/pages/home/splash.mbt:349`<br>`packages/kaguya_studio/pages/comp_*/` | 1. `search_modal` 补齐 `ArrowUp`/`ArrowDown` 键盘高亮导航，并索引 `demo_card` 标题与寄生组件别名；<br>2. 修复 `platform_mcp_doc` 订阅 `governance_revision()`、`shader_gpu_doc`/`splash` 响应 `quality` 切换；<br>3. `i18n_net_query_doc` 新增 `ui_query` + `resource_boundary` 交互沙盒（模拟延迟/缓存命中/网络错误重试）；<br>4. 为 `Button`/`Card`/`Switch`/`Select`/`Tabs`/`Modal`/`Toast` 7 大高频页顶置 Interactive Props Playground（实时切换属性 + 生成可复制 MoonBit 代码）。 | 键盘全流程跳转测试通过；Playground 切换属性实时生效且生成代码符合 `AGENTS.md` 规范。 |

---

## 5. 风险清单与缓解措施

| 风险项 | 影响范围 | 缓解与防回归措施 |
| :--- | :--- | :--- |
| **优化引入细微像素/布局偏移** | Phase 20（`T20-06`/`T20-08`/`T20-11`/`T20-12`） | 严格保留优化前 `cmd/bench` 与 Headless PNG 快照；局部 Kawase Blur 必须保留全屏 Viewport 仅缩 Scissor 并外扩数学因果半径 $R$；SSE2 混合公式使用与标量 0 误差的精确 `div255_round`。 |
| **响应式游标或 `for_each` 重排破坏 HMR 槽位顺序** | Phase 20（`T20-02`/`T20-05`） | 必须运行 `packages/dev_host_v8` 完整 HMR 循环与子树热替换回归单测，确保 `use_state` 槽位与 `item_path` 100% 稳定。 |
| **ThemeTokens 与 `ControlSize` 调整引发既有页面布局溢出** | Phase 21（`T21-01`/`T21-02`） | 所有新字段提供向后兼容默认值；每次修改 `ui_widgets` 高度/圆角后立即运行 `studio_wbtest.mbt` 双视口（`1280×820` & `640×760`）布局溢出审计。 |
| **文档中新增代码示例破坏 `check_docs_sync.mbtx`** | 全阶段 | 未实现草案代码块统一标注 `mbt nocheck`，已落地公开 API 示例走标准 `mbt` 代码块并在每个 Phase 末执行 `moonx scripts/check_docs_sync.mbtx`。 |

---

## 6. 阶段收口检查清单（Phase Sign-off Checklist）

每个 Phase 交付前依次核验并勾选：

- [x] **Phase 20 收口**：`T20-01` ~ `T20-17` 全部完成；`cmd/bench` 产出优化前后 GPU/CPU 与新增场景对比报告；`moon check --deny-warn --target all`、`moon test --target all` 与 `packages/dev_host_v8` 校验全绿。
- [x] **Phase 21 收口**：`T21-01` ~ `T21-12`（及协同项 `P21-CO-01` ~ `P21-CO-07`）全部完成；`moon info` 审阅全部 `.mbti` 确认零破坏；Release `cmd/main` 体积/依赖零膨胀；`docs/llms.txt` 与 `docs/llms-full.txt` 重新生成。
- [x] **Phase 22 收口**：`T22-01` ~ `T22-07` 全部完成；`studio_wbtest.mbt` 全路由双视口 0 溢出（含 `color-picker` 严格模式）+ 语言热切换回归 + 键盘搜索与 7 大 Props Playground 回归全绿；`moonx scripts/check_docs_sync.mbtx` 通过；更新 `docs/README.md` 与 `docs/spec/requirements.md` 最终状态。
