# ADR-010：可选纯 MoonBit 矢量引擎（`packages/ui_svg` / `packages/ui_lottie`）与声明式自绘 `canvas`

- **状态**：`Implemented`
- **关联需求**：`REQ-KGY-SVG-01`、`REQ-KGY-LOTTIE-01`、`REQ-KGY-ANIM-01`
- **日期**：2026-12-29

---

## 1. 背景与问题

Phase 5.5 完成后，Kaguya 已具备覆盖主流桌面应用的核心组件库与 120Hz 渲染线程动效。但在真实桌面与工具类应用开发中，仍存在三类高频矢量需求：

1. **图标生态（Iconify 20w+ 图标）与 `line-md` 动态 SVG**：需要直接贴入 Iconify / Lucide / Tabler 静态 SVG 及 `line-md` SMIL 动态描边 SVG，并原生支持 `currentColor` 随浅/深色主题零重排变色；
2. **Lottie JSON 矢量微动效**：加载态、成功打勾、空状态等复杂多图层矢量动画（含 Trim Path 描边裁剪与贝塞尔缓动关键帧）需要在 120Hz 渲染线程运行，不能每帧回跳 JS/响应式层；
3. **自定义矢量自绘 `canvas(...)`**：当标准组件无法覆盖波形图、仪表盘、自定义曲线等场景时，应用需要基于 `NodeKind::Custom` 声明式绘制抗锯齿路径、描边与渐变。

同时，必须严守 Kaguya 的核心架构不变量：**Pay-for-what-you-use（未导入时 Release 体积增量 == 0B）**、**零外部 C 库 / 全目标（Native/JS/Wasm/Wasm-GC）纯 MoonBit**，以及 **120Hz 动画期间 0 JS/响应式回调**。

---

## 2. 决策

### 2.1 引擎层极简扩展（零体积依赖耦合）
1. **渲染线程 `CustomFrameOutput` 挂钩（`packages/engine_core/custom_animator.mbt`）**：
   - `engine_core` 不依赖 `ui_svg` 或 `ui_lottie`，仅暴露轻量的 `register_custom_animator(NodeId, (dt_ms, pw, ph) -> CustomFrameOutput?)` 与 `wake_custom_animator(NodeId)`；
   - `NodeArena::step_animations(dt_ms)` 同步推进物理弹簧轨道与活跃自定义动画器，产出 `ImagePayload(image_id, revision, ...)` 并仅置位 `DIRTY_PAINT`（0 重排、0 响应式/JS 回调）；
   - `SetImage` 在图片尺寸未变时仅置位 `DIRTY_PAINT`，确保 `currentColor` 主题换色与静态 `canvas` 重绘零重排；
   - 有限动画完成后返回 `still_active = false`，`HeadlessApp::settle()` 自动收敛，窗口主循环回归 0% 空闲 CPU。
2. **GPU RGBA8 图集原地覆盖（`packages/engine_core/gpu_batch.mbt`）**：
   - `DisplayOp::DrawImageRgba` 与 `AtlasImageSlot` 新增 `revision : UInt32`；
   - 静态图标使用内容哈希 `image_id`（`revision = 0`），首帧上传后稳态 **0 GPU 上传**；
   - 动态 SVG / Lottie / 动画 `canvas` 复用固定 `image_id = 0x80000000U | node_id`，每帧仅递增 `revision` 并对同一 `(x, y, w, h)` 图集槽位执行原地 `TexSubImage2D` / `UpdateSubresource`，**120Hz 持续播放零图集增长、零驱逐抖动**。
3. **缩放文本几何防抖修复（`raster.mbt` / `gpu_batch.mbt` / `gpu_backend.c`）**：
   - `DisplayOp::DrawText` 保持未缩放布局字号并携带 `(scale_x, scale_y)`，避免弹窗等 2D 缩放动画每帧按变化字号重塑字体与整数 hinting 导致的文字换行/位置跳动与字形图集抖动，配合 GPU 线性字形采样实现丝滑无跳变缩放。

### 2.2 独立可选纯 MoonBit 矢量包
1. **`packages/ui_svg`**（未纳入根 `moon.pkg`）：
   - `vector.mbt`：共享 2D 仿射变换 `Affine2D`、`PathBuilder`（直线/二三次贝塞尔/W3C F.6.5 椭圆弧/圆/椭圆/圆角矩形）、弧长参数化 `dash_vector_path` 与 `trim_vector_path`、线性/径向渐变 `VectorPaint`，以及抗锯齿 `VectorCanvas`（4x 扫描线亚像素填充 + 解析胶囊/矩形 SDF 描边，接缝零重复叠色）；
   - `svg_parser.mbt`：零依赖 XML 解析器、完整 20 指令 SVG `<path d>`（支持 Iconify/SVGO 紧凑弧标志如 `a2 2 0 012 2` 与省略空格负号）、`transform`/`currentColor` 解析，以及完整 **`line-md` SMIL 引擎**（`<animate>`/`<animateTransform>`/`<set>`、`stroke-dasharray`/`stroke-dashoffset`、`opacity`、`transform`、`begin`/`dur`/`fill="freeze"`/`repeatCount`/`keySplines`）；
   - `widget.mbt` & `presets.mbt`：提供 `svg_icon`（静态缓存 + `currentColor` 主题绑定 + 动画自动分流）、`svg_animated`（120Hz 渲染线程播放/暂停/重播）、声明式自绘 `canvas(...)`，以及内置 Iconify & `line-md` 图标预设。
2. **`packages/ui_lottie`**（依赖 `packages/ui_svg` 与 `moonbitlang/core/json`，未纳入根 `moon.pkg`）：
   - `lottie.mbt`：Bodymovin / Lottie JSON 解码与求值器，支持图层父子变换链、关键帧三次贝塞尔缓动与 Hold 帧、形状组（`gr`）、椭圆（`el`）、圆角矩形（`rc`）、可形变贝塞尔路径（`sh`）、填充（`fl`）、描边（`st`）与直接复用 `ui_svg::trim_vector_path` 的 Trim Paths（`tm`）；
   - `widget.mbt` & `presets.mbt`：提供 `lottie_view`（120Hz 渲染线程播放/暂停/重播/进度 `progress` 拖拽预览）及内置 Lottie JSON 示例。

---

## 3. 验收证据

- 全目标静态检查：`moon check --deny-warn --target all` 覆盖 `packages/ui_svg` 与 `packages/ui_lottie` 零警告通过；
- 双端单测：`packages/ui_svg` 5/5、`packages/ui_lottie` 3/3 在 Native / JS / Wasm-GC 全绿，验证：
  - `line-md` `confirm-circle` 与 `lottie_success_check_json` 120Hz 步进期间 `effect_run_count` 增量严格为 `0` 且有限动画自动收敛至 `active_animation_count == 0`；
  - 静态 Iconify 图标稳态 GPU 上传次数 `== 0`，`currentColor` 切换浅/深色 `nodes_laid_out == 0`；
  - 循环动画持续 25 帧复用单一 GPU 图集槽位（`rgba_atlas_image_count == 1`）；
  - 缩放文本渲染期间 `atlas_glyph_count` 与 `texts_shaped` 保持恒定（0 抖动、0 图集膨胀）；
- Release 零泄漏验证：`cmd/main` Release 产物不链接任何 `ui_svg` / `ui_lottie` 代码；
- `cmd/showcase_window` 新增 **SVG, Lottie & Canvas** 标签页与标题栏动态 `line-md` 日/月图标，完成浅/深色 PNG 视觉核验。
