# ADR-014：C 侧多线程 Tile CPU 软光栅后端、DXGI Flip Model 与渲染热路径优化

- **状态**：`Implemented`
- **关联需求**：`REQ-KGY-ENGINE-07`、`REQ-KGY-ENGINE-08`、`REQ-KGY-PLAT-01`
- **日期**：2026-12-30

---

## 1. 背景与问题

引入端到端性能基准套件 [`cmd/bench`](../../cmd/bench/main.mbt) 对简单界面（33 节点 / 39 活跃动画 / 288 Quad）与复杂界面（499 节点 / 818 活跃动画 / 1,475 Quad，含阴影、动态 SVG 图表、Lottie、36 张弹簧卡片与浮层）在 Windows 1080p/4K 与 Linux 2K 实机压测后，暴露出四类核心瓶颈：

1. **CPU 软光栅单线程吞吐不足**：原先桌面窗口的 CPU 回退路径直接复用单线程纯 MoonBit `engine_core/raster.mbt`，且呈现阶段在 Windows 使用 `StretchDIBits`、在 Linux 使用 `XPutImage` 逐帧整帧拷贝，导致 1080p 简单场景仅 ~14.9 FPS、复杂场景仅 ~5.4 FPS（Linux 2K 仅 ~1.8–3.8 FPS），在无 GPU 或虚拟机环境下几乎不可用。
2. **MoonBit 单线程 GC 约束与全目标纯包红线**：MoonBit 运行时当前不提供原生共享内存多线程 GC，且 `packages/engine_core` 必须保持 100% 纯 MoonBit（通过 `moon check --deny-warn --target all`），不能在 `engine_core` 内直接引入 C 线程或平台依赖。
3. **D3D11 旧式 `DISCARD` 交换链与 4K 呈现开销**：Windows D3D11 后端使用旧版 `DXGI_SWAP_EFFECT_DISCARD` 双缓冲，在 4K 高分辨率与无 VSync 压测下延迟与 1% Low 抖动偏高。
4. **`advance` 与批次编译阶段热路径开销**：深层固定尺寸容器在 `measure_slot` 中存在重复子测量；`GpuSceneCompiler` 每帧重复执行文本排版与 ASCII 字形键哈希；`ui_svg/vector.mbt` 对圆角矩形和圆形仍走通用多边形采样与高开销扫描线混合。

---

## 2. 架构决策

### 2.1 C 侧 64×64 Tile 多线程 CPU 光栅器，复用统一 `GpuQuad` 批次（`packages/platform_window/cpu_raster.c`）

- **单源渲染批次**：原生窗口在 `!is_gpu_accelerated()` 时不走另一套独立绘制逻辑，而是复用与 GPU 后端完全相同的 `GpuSceneCompiler` 输出——80 字节 `GpuQuad` 批次、R8 字形图集、预乘 RGBA8 图像图集与增量脏矩形（`buffer_age = 1`）。
- **严格隔离 MoonBit GC 堆**：线程池（Win32 `CreateThread` + `CRITICAL_SECTION`/`CONDITION_VARIABLE`；Linux/macOS `pthread`；线程数支持 `KAGUYA_CPU_THREADS` 覆盖）常驻在 `packages/platform_window/cpu_raster.c` 的 C 运行时侧。主线程先同步图集更新与只读 Quad 字节缓冲指针，工作线程**仅读写 C 侧拥有的帧缓冲与图集内存**，绝不触碰任何 MoonBit 堆对象。
- **Tile 并行与像素级一致性**：
  - 将视口划分为 `64×64` L1 友好 Tile，按带区预分桶并用原子索引 work-stealing 调度；
  - Tile 内部实现不透明遮挡剔除、SSE2 4 像素宽精确 `div255_round` 混合、9-slice 圆角矩形、中空描边跳过、阴影内部 Tile / 平直行免 `erf`/`sqrt` 快速跳过、1:1 字形/图片快路径与 16.16 定点双线性缩放（含 0-Alpha 4 邻域早退）；
  - 与纯 MoonBit `packages/engine_core/raster.mbt` 统一使用 `div255_round(x) = ((x + 128) + ((x + 128) >> 8)) >> 8`（对 `0..65025` 与精确 `(x + 127) / 255` 逐位等价且在 16-bit SSE2 通道无溢出），并通过 `packages/platform_window/window_test.mbt` 的 5 类图元 + 局部脏矩形像素一致性测试锁定零回归。
- **快速 OS 呈现**：Windows 使用持久化 `CreateDIBSection` + 脏区 `BitBlt`；Linux 通过 `dlopen("libXext.so.6")` 动态启用 MIT-SHM `XShmPutImage`（配合 `XSetErrorHandler` 在不支持 SHM 的环境安全回退 `XPutImage`，且立即 `IPC_RMID` 防止共享内存段泄漏）。

### 2.2 D3D11 升级 DXGI 1.2/1.5 Flip Model（`packages/platform_window/gpu_d3d11.c`）

- 优先通过 `IDXGIFactory2::CreateSwapChainForHwnd` 创建 3 缓冲 `DXGI_SWAP_EFFECT_FLIP_DISCARD` 交换链，探测支持时启用 `DXGI_SWAP_CHAIN_FLAG_ALLOW_TEARING` 并在 `vsync == 0` 时以 `DXGI_PRESENT_ALLOW_TEARING` 提交；不可用时自动降级到旧版 `DXGI_SWAP_EFFECT_DISCARD`。
- **防后缓冲丢弃瑕疵不变量**：在 `FLIP_DISCARD` 模式下，DXGI 允许 `Present` 后丢弃或轮换后缓冲内容，因此禁用跨帧增量 Scissor 局部重绘，统一走单次全帧实例化 Draw Call；同时 `ResizeBuffers` 必须显式透传 `swapchain_flags`，防止窗口缩放后撕裂标志失效或失败。

### 2.3 纯 MoonBit 引擎热路径与矢量光栅优化

- **`packages/engine_core/layout.mbt`**：在 `measure_slot` 中对宽/高均由外部确定（`Px` 或有效 `Fill`）的节点执行 $O(1)$ 短路，避免重复测量子树；不修改 `is_tight_eligible` 判定与 `nodes_laid_out` 语义。
- **`packages/engine_core/gpu_batch.mbt`**：将 `TextLayoutCache` 嵌入 `GpuSceneCompiler`，并新增按 `(phys_size, weight)` 键控的 95 槽扁平 ASCII 字形直查表（货架淘汰或重置时同步清空），彩色 Emoji 查询由 `has_color_glyphs` 守卫短路。
- **`packages/ui_svg/vector.mbt`**：为 `fill_rounded_rect` 与 `fill_circle` 提供解析 9-slice / SDF 直绘路径；在 `fill_path` 预计算 `dx_dy` 边斜率并外提纯色/垂直渐变/线性渐变分支；在 `stroke_path` 外提端点样式并前置距离平方剔除。

---

## 3. 收益与权衡

- **收益**（详测见 [docs/benchmarks.md](../benchmarks.md)）：
  - **Windows 1080p CPU**：简单场景 14.9 → **780.6 FPS**（+52×），复杂场景 5.4 → **115.9 FPS**（+21×）；
  - **Windows 4K（3840×2160）**：复杂场景 D3D11 77.6 → **198.7 FPS**（1% Low 34.1 → **119.2 FPS**），CPU 54.3 → **102.4 FPS**（1% Low 23.2 → **62.4 FPS**）；
  - **Linux 2K（2560×1440）**：复杂场景 GLX 125.6 → **178.6 FPS**，CPU 1.8 → **68.0 FPS**（+38×）；
  - 全目标静态检查与测试（`wasm` / `wasm-gc` / `js` / `native`）保持 0 警告、0 外部构建依赖，GPU 与 CPU 离屏 PNG 肉眼无差异。
- **权衡与边界**：
  - `cpu_raster.c` 与 `engine_core/raster.mbt` 需同步维护图元语义，靠自动化像素一致性测试（`window_test.mbt`）与基准抓图（`--snapshot-dir`）防漂移；
  - 纯 Headless 无窗口模式（`--headless` / 非 native 目标）继续沿用纯 MoonBit `engine_core/raster.mbt`（同样受益于本轮定点混合与 9-slice/阴影优化）。
