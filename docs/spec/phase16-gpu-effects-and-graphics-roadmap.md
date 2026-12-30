# Kaguya 视觉表现力跃升、着色器特效与图形管线演进方案（Phase 16–18）

> **文档状态**：`Wave 1–3 (Phase 16–18) All Implemented`（基于 `unmbt/kaguya` 全量源码核验，并对照参考仓库 `D:\project\bun\skathi` 及其 6 个官方旗舰模板 `skathi-player` / `skathi-draw` / `skathi-weather` / `skathi-sequencer` / `skathi-rv32` / `skathi-fluidsim` 实证校准；**Wave 1 / Phase 16A–16D、Wave 2 / Phase 17A–17B 与 Wave 3 / Phase 18A–18C 已全部落地并通过全目标测试、实机 HLSL 编译、Release `0B` 隔离与 Showcase 视觉验收**）
>
> **关联文档**：[SDD 规约](../sdd.md) · [Phase 13–15 演进方案](phase13-reactive-and-ecosystem-roadmap.md) · [保留式引擎与渲染管线](../architecture/retained-engine-and-rendering.md) · [ADR-014 多线程 Tile CPU 与 Flip Model](../decisions/014-multithreaded-tile-cpu-rasterizer-and-flip-model.md) · [渲染性能基准](../benchmarks.md)
>
> **架构前提**：严格坚守现有 **六条不可变架构红线**（Release 零膨胀、单源二进制协议、单帧单次 Flush、100% 合法 `.mbt`、渲染线程 120Hz 动画、Headless 优先验证）。所有新增渲染与图形能力必须同时满足三条额外工程约束：
> 1. **零特效场景零性能回退**：当页面未使用离屏毛玻璃、内容后处理或自定义着色器时，GPU 管线必须 100% 走现有单 Pass 直绘路径，不分配额外离屏 FBO，不劣化现有 `cmd/bench` 1080p/4K 稳态帧基线；
> 2. **五端光栅一致与按需降级**：Kaguya 当前维护 D3D11、OpenGL 3.3/GLES 3.0、Metal、C 多线程 Tile CPU（`cpu_raster.c`）与 MoonBit Headless（`raster.mbt`）五套消费端；核心图元升级须五端同步，高阶 GPU 特效须具备显式动画门控、三档画质降级与 Headless 确定性验证路径；
> 3. **高阶图形包物理可选（未引入 `0B`）**：自定义着色器 EDSL（`packages/ui_shader`）与重度 GPU Render/Compute 管线（`packages/ui_gpu`）必须作为独立可选包存在，未导入时 Release `cmd/main` 体积与符号增量严格 `0B`。

---

## 0. 源码核验与提案审计勘误（Kaguya 现状 × Skathi 6 大模板实证对照）

在冻结演进路线前，先对初步技术评估与 6 个旗舰视觉场景逐项核验 **Kaguya 当前真实源码** 与 **Skathi 实际实现**，明确哪些判断成立、哪些存在偏差或盲区。

### 0.1 已核验成立的判断（保留并强化）

1. **总体能力判定与底座复用结论成立**：以当前架构直接制作 6 类旗舰应用，仅可覆盖布局骨架、120Hz 位移/缩放/颜色弹簧与 SVG/Lottie 图标（约 35%）；但 Kaguya 现有底座无需推倒重来：
   - **运行时 Shader 编译器三端已全部就位**：Windows `packages/platform_window/gpu_d3d11.c` 已动态加载 `d3dcompiler_47.dll`（`KgyD3DCompileFn`）；Linux/Windows `gpu_backend.c` 直接编译 GLSL 330/GLES 300 源码；macOS `macos_backend.c:1158` 已通过 `newLibraryWithSource:options:error:` 运行时编译 MSL——三端均不强依赖数百 MB 离线 SDK。
   - **120Hz 渲染线程解析弹簧与速度槽位已就位**：`packages/engine_core/animation.mbt` 的 `AnimationTrackArena` 已包含闭式解析解 `analytic_spring_step`、`velocity : Array[Float]` 与 `ANIM_PROP_ROTATION`（当前轨道已更新 `arena.transform[slot].rotation`，但渲染管线尚未消费该角度）。
   - **双模式 `V8Buffer` 单帧批量命令流天然适配低带宽 Uniform 同步**：Dev 态仅需每帧随命令流推送少量 `float32` 参数，渲染与时钟推进全部停留在 Native/GPU 侧。
2. **无边框沉浸窗口是 6 个案例的共同前提**：6 个模板全部隐藏系统默认标题栏，由内容画布直通窗口顶缘并配合自定义拖拽区与窗口控制按钮。
3. **共享 RGBA 图集不适合高频/大尺寸帧流**：`packages/engine_core/gpu_batch.mbt` 的 `u_rgba_atlas` 默认 `1024×1024` 且每次更新需 CPU 预乘 Alpha + `UpdateSubresource` + 货架装箱，高频大帧必须拆出独立动态纹理通道（`StreamingSurface`）。

### 0.2 实证审计发现的 6 项关键修正（原提案偏差与盲区）

通过直接审阅 `D:\project\bun\skathi` 与 6 个模板源码，并交叉核对 Kaguya 现有引擎实现，修正以下 6 项设计决策：

| # | 原建议假设 | 实证核验结论（Kaguya / Skathi 真实代码） | 修正后的架构决策 |
| :--- | :--- | :--- | :--- |
| **1** | 沿用「上一轮提到的 `animate_exit`」前置假设 | `animate_exit`、`mark_scope_exiting`、`on_mounted`、`<keep_alive>` 与 `DisplayMode::None` **已在 Phase 13 落地**。 | 本规划定位为 **Phase 16–18**，直接承接 Phase 13–15 基线，不重复排期已实现能力。 |
| **2** | 认为图 1 频谱发光与图 4 鼓机发光依赖**全局多 Pass HDR Bloom** | 实测 `skathi-player/shaders/spectrum.slang`、`skathi-sequencer/shaders/{knob,pad,meter}.slang` **均未使用全局 Bloom Pass**；光晕由元素片段着色器用解析 SDF 衰减（`exp(-max(d,0)/falloff)`）+ **`[SkBleed]` 几何外溢扩张**完成，频谱平滑与峰值掉落则靠 **`[SkHistory]` 每元素 Ping-Pong 历史缓冲**。 | **P0/P1 优先做 `bleed` 几何外溢 + `HistoryTarget` 历史缓冲**，以极低显存/带宽成本覆盖 95% 霓虹光晕与频谱物理；全局 HDR Bloom 降级为 P2 可选增强。 |
| **3** | 认为图 3 天气玻璃仅需「背景模糊 + 噪点」，图 5 CRT 仅需「后处理材质」 | 实测 `skathi-weather/shaders/pane.slang` 同时采样 **`backdropAtPx`（模糊背景）与 `rawBackdropAtPx`（未模糊清晰背景）**，配合宿主预计算圆角 **`input.sd` + `ddx/ddy` 边缘法线**与平铺 `SkTexture` 才做出雨滴清晰透镜与清道轨迹；`skathi-rv32/shaders/crt.slang` 依赖 **`[SkContent]`（`input.contentAtPx` 元素自身内容捕获）** 对 2D Canvas 帧做曲屏/扫描线重采样。 | 离屏帧图必须明确支持三种正交采样源：**`Backdrop`（含 `blurred` 与 `raw` 双视图）**、**`Content`（节点自身子树渲染结果）**、**`History`（上一帧输出）**，并向特效注入精确圆角距离场 `input.sd`。 |
| **4** | 假定 `u_time` 持续驱动特效动画，未区分静/动状态与电源画质 | Skathi 所有模板均强制使用 **`[SkAnimated]` / `[SkAnimatedFor(seconds)]` 按需重绘门控**（例如敲击鼓垫后仅续帧 `0.45s`，静止立即归零帧率）与 **`[SkQuality]`（`Full`/`Reduced`/`Minimal`）三档电源/负载降级**；同时 `skathi-windows` 采用继承式 `drag`/`no-drag` 与 `titlebar-area-*` 安全区。 | 在协议与特效元数据中一等公民内置 **动画活跃窗口（`Static` / `Continuous` / `Window`）** 与 **三档 `EffectQuality`**，严守 Kaguya 静止零定时唤醒红线；无边框窗口内置继承式 `Drag/NoDrag` 与安全区度量。 |
| **5** | 建议将 `GpuQuad` 扩至 `96B/112B` 塞入多类材质，并用约 1,500 行纯 MoonBit 写通用 WGSL 子集转译器 | ① `GpuQuad` 被 5 端光栅器共享，盲目扩至 `112B`（+40% 带宽）会拖累万级字形基准，且单 Quad 仍无法表达多色标渐变；② `compute_swapchain_damage` 的 4 帧局部脏矩形与 `backdrop_blur`/`bleed` 存在 Scissor 边界采样冲突；③ 通用 WGSL 编译器维护成本极高（Skathi 自身依赖构建期 `redslangc`）。 | ① 核心 `GpuQuad` 仅紧凑扩至 **`96B`（6×`vec4`）**，承载高频基础材质（2-stop 渐变、内阴影、旋转、圆角裁剪/加法标志），复杂特效拆入独立 **`EffectQuad`**；② 脏矩形计算显式叠加 `bleed + blur_radius + reach` 保护护栏；③ 着色器走**务实双轨**：纯 MoonBit 受限 **`EffectIR` + 四端内置前导库**（可软解释、免工具链），重度 Compute/3D 走可选 `packages/ui_gpu`。 |
| **6** | 建议在核心后端自研 `GpuCanvas2D`（含笔刷印章/图层混合）支撑图 2 绘板 | 实测 `skathi-draw/src/renderer.ts` 使用 4× MSAA + `depth32float` + 三角化笔迹网格 + 多图层离屏纹理 + 自定义混合着色器（192MB 顶点缓存 / 64MB 图层缓存），在 `platform_window` C 层硬编码 2D 笔刷 API 既臃肿又难以达到专业绘板上限；且 `skathi-fluidsim` 强调 **`SharedGpuDevice` + 设备丢失代际校验（`device_generation`）**。 | 核心不硬编码厚重笔刷引擎，拆分为三层正交能力：**`StreamingSurface`（高频 CPU→GPU 帧流）** + **`ExternalGpuTexture`/`SharedGpuDevice`（带 `device_generation` 的零拷贝挂载钩子）** + **独立可选 `packages/ui_gpu`**（同时承载专业绘板与 3D/Compute 仿真，未引入 `0B`）。 |

### 0.3 六大旗舰场景能力映射（核验后）

| 旗舰案例 | 关键视觉与交互技术栈（实证拆解） | 对应 Kaguya 演进切片 | 达成后状态 |
| :--- | :--- | :--- | :--- |
| **1. 音乐播放器**（`skathi-player`） | 无边框顶通窗 + 极光背景（`aurora`）+ 彩虹折射果冻玻璃侧栏（`jelly`：`Backdrop` + `sd` 法线色散）+ 环形 FFT 频谱（`spectrum`：`History` + `Bleed` + 24 段浮点参数）+ 专辑封面 FLIP 飞跃 | Phase 16A/16C/16D + Phase 17A/17B | **100% 原生还原** |
| **2. 绘图工作台**（`skathi-draw`） | 无边框工具栏 + 无限仿射视口 + 4× MSAA 压感笔迹网格 + 多图层离屏混合 + 玻璃浮层面板 | Phase 16A/16C + Phase 18B/18C | **100% 原生还原** |
| **3. 天气应用**（`skathi-weather`） | 全屏多层天空/地表/雨雪闪电着色器 + 结霜雨滴折射玻璃卡片（`pane`：`Backdrop` + `RawBackdrop` + `sd` + 2 张平铺 `SkTexture`）+ 高光渐变细描边 | Phase 16A/16B/16C + Phase 17A | **100% 原生还原** |
| **4. 鼓机合成器**（`skathi-sequencer`） | 金属面板纹理 + SDF 玻璃旋钮（`knob`：`Pointer` 光泽 + 弧形发光 + 3 档 `Quality`）+ 橡胶背光步进键（`pad`：内阴影/斜切 + `Bleed` 光溢 + `AnimatedFor(0.45s)`）+ LED 电平表 | Phase 16B/16D + Phase 17A | **100% 原生还原** |
| **5. RISC-V / Doom 工作台**（`skathi-rv32`） | `320×200` 高频模拟器帧缓冲流（`StreamingSurface`）+ `Glass` CRT 曲屏/扫描线/暗角滤镜（`Content` 捕获重采样 + `Quality` 降级）+ 右侧高性能寄存器面板 | Phase 16C/16D + Phase 18A | **100% 原生还原** |
| **6. GPU 流体模拟**（`skathi-fluidsim`） | 11.7 万粒子 GPU Compute 3D 水体/熔岩（`ui_gpu`）+ `ExternalGpuTexture` 零拷贝背景挂载 + 顶层毛玻璃胶囊 HUD 与 120Hz 控件 | Phase 16A/16C + Phase 18B/18C | **100% 原生还原** |

---

## 1. 全局演进总览（Phase 16–18）

| 阶段 | 核心交付模块 | 解决的核心卡点 | 核心包影响 / 未引入 Release 增量 | 优先级 |
| :--- | :--- | :--- | :--- | :--- |
| **Phase 16A** (`Implemented`) | 无边框沉浸窗口、继承式拖拽区与系统材质 | 6 大案例均无传统白/黑标题栏；安全区、Snap Layout 与拖拽防误触 | 核心轻量增量（`platform_window` / `ui_protocol` / `ui_dsl`） | **P0** |
| **Phase 16B** (`Implemented`) | 核心 `GpuQuad` 紧凑升级（`80B → 96B`）与真旋转/圆角裁剪 | 单纯色 `VisualStyle` 无渐变填充/渐变细描边/内阴影/加法混合；`Transform2D.rotation` 未接入绘制 | 核心零新增依赖（五端光栅同步，保留 10k 字形高速路径） | **P0** |
| **Phase 16C** (`Implemented`) | 后端无关多 Pass 离屏帧图（`KgyGpuFramePlan`）与按需 Dual Kawase Blur | 无 `Backdrop`（模糊+清晰双视图）、无 `Content` 捕获、无 `History` Ping-Pong，缺脏矩形扩张护栏 | 无特效帧 `0` 离屏分配、`0` 性能回退 | **P0** |
| **Phase 16D** (`Implemented`) | 内置参数化视觉特效（`frost` / `jelly_glass` / `glow` / `noise` / `crt`）与三档 `EffectQuality` | 无需用户写 Shader 即可一键做出毛玻璃、折射高光边、霓虹外溢与 CRT 屏幕 | 内置轻量着色器源码字符串（零外部工具链） | **P0** |
| **Phase 17A** (`Implemented`) | 独立可选包 `packages/ui_shader`（受限 `EffectIR` + 四端转译 + 软解释器） | 极光、雨雪闪电、环形 FFT 频谱、SDF 旋钮/鼓垫等可编程 2D 节点着色器 | **未引入 `0B`**（纯 MoonBit 双端包，120Hz 零 V8 回调） | **P1** |
| **Phase 17B** (`Implemented`) | 空间物理编排动效（FLIP `shared_id` / `animate_layout`、手势速度注入弹簧、`stagger`、特效插值） | 布局重排与跨状态共享元素飞跃、iOS/macOS 级甩动惯性回弹、歌单交错进退场 | 核心极轻量（复用现有 `AnimationTrackArena` 解析弹簧） | **P1** |
| **Phase 18A** (`Implemented`) | `StreamingSurface` 独立高频动态纹理通道 | 模拟器、视频播放器、大尺寸高频动态帧绕开共享 `u_rgba_atlas` 与货架淘汰 | 核心轻量增量（按需分配纹理，未用 `0` 显存） | **P2** |
| **Phase 18B** (`Implemented`) | `ExternalGpuTexture` & `SharedGpuDevice` 零拷贝桥（含 `device_generation` 丢失保护） | 外部 3D / Compute / 专业绘板纹理零回读合成到 Kaguya UI 节点树任意层级 | 核心极薄 C 句柄表（未用 `0` 开销） | **P2** |
| **Phase 18C** (`Implemented`) | 独立可选包 `packages/ui_gpu`（Render/Compute 管线与多图层 MSAA 画布基础） | 专业绘画工作台（`skathi-draw` 级）与 3D 物理粒子仿真（`skathi-fluidsim` 级） | **未引入 `0B`**（独立子模块/可选纯 MoonBit 包） | **P2** |

---

## 2. Phase 16：无边框沉浸窗口、紧凑材质升级与按需多 Pass 离屏底座（P0）

> **目标**：最小改动撬动最大视觉跃升。Phase 16 完成后，无需编写自定义着色器即可原生做出高质量毛玻璃、折射高光卡片、无边框通顶窗口、内发光拟物按键与 CRT 滤镜。

### 2.1 Phase 16A：无边框沉浸窗口与系统拖拽区（`platform_window` + `ui_protocol` + `ui_dsl`）

借鉴 `skathi-windows` 的跨平台实战经验，避免「手写鼠标拖拽卡顿、丢失 Win11 Snap Layout、macOS 红绿灯重叠、标题栏按钮被拖拽吞噬」四类经典坑：

1. **扩展 `WindowConfig`（保持向后兼容默认参数）**：
   - `title_bar_style : TitleBarStyle`：`Native`（默认）、`Hidden`（全无边框自绘标题栏）、`HiddenInset`（macOS 保留左上交通灯并扩展内容至全窗）；
   - `transparent : Bool`（默认 `false`）：允许窗口背景透明合成；
   - `window_backdrop : WindowBackdrop`：`None`（默认）、`Mica`、`Acrylic`、`Vibrancy`（系统级零着色器材质，仅在透明区域透出）。
2. **三端原生无边框与拖拽实现**：
   - **Windows（`window_stub.c`）**：拦截 `WM_NCCALCSIZE`（最大化时按 `MonitorInfo.rcWork` 扣除溢出边框）保留原生圆角与 DWM 阴影；拦截 `WM_NCHITTEST` 查询引擎最新布局命中区域，分别返回 `HTCAPTION`（触发系统原生拖动与双击最大化）、`HTMAXBUTTON`（原生支持 Win11 Snap Layouts 悬浮布局菜单）、`HTTOP`/`HTLEFT` 等 8 向调整边；
   - **macOS（`macos_backend.c`）**：开启 `NSWindowStyleMaskFullSizeContentView` + `titlebarAppearsTransparent = YES` + `titleVisibility = NSWindowTitleHidden`，并上报交通灯占位度量 `(titlebar_area_x, titlebar_area_height)`；
   - **Linux X11（`window_stub.c`）**：写入 `_MOTIF_WM_HINTS` 去除边框，命中 `Drag` 区域按下时发起 `_NET_WM_MOVERESIZE`（`_NET_WM_MOVERESIZE_MOVE`）交由窗口管理器原生拖拽。
3. **声明式继承命中区域与安全区 API**：
   - 在 `ui_protocol` 节点标志位增加 `WindowRegion::{Inherit, Drag, NoDrag}` 与 `WindowControl::{None, Minimize, Maximize, Close}`；
   - 所有交互控件（`button`、`text_input`、`slider`、`tabs` 等）默认声明 `NoDrag`，确保放在自定义标题栏内绝不被拖拽拦截；
   - 在 `ui_dsl` 暴露响应式窗口指标 `use_window_metrics()`（提供 `titlebar_inset_left`、`titlebar_height`、`is_maximized`、`is_fullscreen`）与 `window_drag_region(...)` / `window_control_button(...)`。

### 2.2 Phase 16B：核心 `GpuQuad` 紧凑材质升级（`80B → 96B`）与真旋转/圆角裁剪

1. **严守带宽预算：`GpuQuad` 仅扩 16 字节（`80B → 96B`，6 × `vec4<f32>`）**：
   - 保持字形（Kind `2`）与普通纯色矩形的热路径缓存行友好，新增 1 个 `vec4<f32>`（`aux0`）与位打包 `params.w`：
     - **2-Stop 线性 / 径向渐变填充与 1px 高光渐变描边**：`color` 为起点色，`aux0` 为终点色，`params.w` 编码渐变类型与角度/焦距（一步做出图 1/图 3 卡片的顶部高光描边与微渐变底色）；
     - **解析内阴影（Inset Shadow）**：新增 `GPU_QUAD_KIND_INSET_SHADOW`，直接复用 `gpu_d3d11.c` / `gpu_backend.c` / `macos_backend.c` 现有的 `kgy_erf` 解析积分函数取内侧反相并裁剪至圆角内部，零纹理成本画出拟物橡胶按键凹陷与内发光；
     - **加法混合（Additive Blend）标志**：允许光晕/指示灯 Quad 切换至 `ONE / ONE` 加法混合状态批次（保持相邻同混合态 Quad 单次实例化 DrawCall）；
     - **真 2D 旋转（打通 `Transform2D.rotation`）**：将 `NodeArena.transform[slot].rotation`（当前仅动画更新、未参与绘制）真正传入 `DisplayOp` 与顶点/片段 SDF 逆旋转坐标，同时在 `hittest.mbt` 做对应逆变换保证旋转后命中精准；
     - **父容器圆角裁剪（Rounded Clip SDF）**：当 `Scroll` / `Box` 具备 `radius > 0` 且开启裁剪时，将裁剪圆角半径传入片段着色器裁剪判定，消除滚动内容或图片在圆角卡片四角溢出的锯齿。
2. **五端光栅同步门禁**：
   - D3D11 HLSL（`gpu_d3d11.c`）、OpenGL 3.3 / GLES 3.0 GLSL（`gpu_backend.c`）、Metal MSL（`macos_backend.c`）、C 多线程 Tile CPU（`cpu_raster.c`）与 Headless MoonBit 软光栅（`engine_core/raster.mbt`）同步支持 96B 布局与新增 Kind，保持 GPU vs CPU 像素级一致性门禁（`max_channel_delta <= 2`）。

### 2.3 Phase 16C：后端无关多 Pass 离屏帧图（`KgyGpuFramePlan`）与按需 Dual Kawase Blur

1. **按需升降级（Zero-Cost Fast Path）**：
   - 在 `GpuSceneCompiler::compile` 中扫描本帧 `DisplayList`：若不含任何 `EffectPass`、`BackdropBlur`、`CaptureContent` 或 `HistoryTarget`，则直接产出与现有一致的单 Pass `GpuFrameBatch`，**不分配任何离屏纹理，不增加额外 RenderPass，确保稳态帧与 `cmd/bench` 零性能回退**。
2. **统一多 Pass 帧图原语（D3D11 / OpenGL / Metal 共用一套 C 协议）**：
   在 `GpuFrameBatch` 之上增加可选 `passes : Array[GpuRenderPass]`（按绘制顺序切片），所有后端实现同一组 5 个原语：
   - **`DrawQuads(start, count, blend_mode)`**：绘制切片内的 96B `GpuQuad` 批次；
   - **`CaptureBackdrop(rect, reach, blur_radius, need_raw)`**：
     1. 仅按 `rect` 外扩 `max(reach, blur_radius * 2)` 的包围盒拷贝当前主 RT 到 `raw_backdrop` 纹理（复用持久化尺寸池，避免每帧创建/销毁）；
     2. 当 `blur_radius > 0` 时，在 `1/2`、`1/4`（按半径最多 3 级）降采样 Ping-Pong 纹理上执行 **Dual Kawase Blur**（4-tap Downsample + 8-tap Upsample，1080p 现代核显 `< 0.2ms`），结果写入 `blurred_backdrop`；
   - **`BeginContentCapture(target_id, rect)` / `EndContentCapture(target_id)`**：将节点及其子树的绘制临时重定向至离屏 `content` 纹理，供 `crt` 等内容后处理特效读取；
   - **`RunEffectQuad(effect_id, rect, bleed, params[32], textures[4], flags)`**：
     - 几何四角自动外扩 `bleed` 物理像素（无需额外 FBO 即可让发光溢出卡片边界）；
     - 顶点/片段着色器自动计算并提供 `input.sd`（元素圆角矩形精确有向距离，支持 `ddx/ddy` 求取平滑边框法线）；
     - 若开启 `HISTORY` 标志，自动绑定上一帧 `history_prev` 并在输出后交换 Ping-Pong 槽位（节点销毁或窗口重置时同步回收）。
3. **与交换链局部脏矩形（`compute_swapchain_damage`）的严格协同护栏**：
   - `extract_quad_damage_rect` 对含 `bleed` 的 `EffectQuad` 自动外扩 `bleed` 像素；
   - 若本帧包含任何 `CaptureBackdrop` Pass，且脏矩形与模糊背景区域相交，必须将相关脏区向外扩张 `ceil(blur_radius * 2.5 + reach)`；当扩张后或存在 `HistoryTarget` 连续重绘时安全切换 `is_full_damage = true`，杜绝 Scissor 边界模糊断层与采样旧帧残影。
4. **CPU / Headless 确定性回退**：
   - `cpu_raster.c` 与 `engine_core/raster.mbt` 为 `CaptureBackdrop` 实现轻量 2-Pass 可分离盒式/近似 Kawase 模糊（按 1/2 降采样，约 100 行纯 C / MoonBit），保证 `KAGUYA_RENDERER=cpu` 与 `HeadlessApp` 截图仍可合理呈现毛玻璃层次。

### 2.4 Phase 16D：内置核心视觉特效与三档自适应画质

无需用户引入 `packages/ui_shader`，直接在核心框架内置 5 个高频参数化特效（对齐并扩展 Skathi 内置 `frost`/`noise`/`glow`），全部通过 `Style::of([...])` 声明：

1. **`backdrop_blur(radius~, saturation~, tint~)`**：Dual Kawase 真毛玻璃；
2. **`frost_glass(strength~, blur~, rim_intensity~, tint~)`**：毛玻璃 + 微噪点磨砂防色带 + 基于 `input.sd` 法线的 1px 高光描边；
3. **`jelly_glass(blur~, bevel~, depth~, tint~)`**：折射边缘色散玻璃（复刻 `skathi-player` `jelly.slang` 质感）；
4. **`outer_glow(color~, radius~, strength~)`**：基于 `bleed` 几何外溢的柔和霓虹光晕（零全局 Bloom Pass 成本）；
5. **`crt_glass(scanlines~, curvature~, vignette~)`**：基于 `CaptureContent` 的曲屏/扫描线/暗角滤镜（复刻 `skathi-rv32` `crt.slang`）。

同步在 `platform_window` 与 `engine_core` 引入全局三档 **`EffectQuality::{Full, Reduced, Minimal}`**（默认 `Auto` 随系统省电模式/电池状态动态调节，并支持开发期与 `kaguya_ctl quality <tier>` 强制覆盖验证）：
- `Full`：完整折射、色散、噪点与光晕；
- `Reduced`：降低模糊步数、关闭高成本指针高光/颗粒噪点；
- `Minimal`：跳过离屏模糊与曲屏畸变，直接降级为半透明纯色底 + 细描边，确保低功耗/高负载设备始终流畅。

### 2.5 Phase 16 验收门禁
- **零性能回退门禁**：现有 `cmd/bench`（不含特效节点）在 D3D11 / OpenGL3 / Tile CPU 下稳态帧耗与显存占用与基线持平（偏差 `<= 2%`）；
- **无边框真机门禁**：Windows 实机验证 `HTCAPTION` 原生拖拽、双击最大化、`HTMAXBUTTON` Win11 Snap Layout、按钮 `NoDrag` 不吞点击；Linux/macOS 验证安全区与无边框拖动；
- **五端一致性与脏矩形门禁**：96B `GpuQuad` 渐变、内阴影、真旋转与圆角裁剪在 GPU vs CPU 像素差异 `max_channel_delta <= 2`；含毛玻璃卡片的局部光标闪烁场景 0 接缝伪影；
- **省电静默门禁**：静态 `frost_glass` 卡片渲染完成后，主循环保持 `0` 主动重绘唤醒。

---

## 3. Phase 17：可选 `packages/ui_shader` 特效引擎与空间物理编排动效（P1）

> **目标**：补齐「可编程 2D 像素特效」与「iOS/macOS 级物理交互手感」，完整解锁图 1（极光频谱）、图 3（雨雪结霜玻璃）、图 4（SDF 发光旋钮与鼓垫）。

### 3.1 Phase 17A：独立可选包 `packages/ui_shader`（纯 MoonBit 双端，未引入 `0B`）

#### 为什么不做「通用 WGSL 编译器」而做「受限 `EffectIR` + 内置标准库模板」？
- 通用 WGSL/Slang 编译器需要完整词法/语法/类型推导/控制流/内存布局后端，在纯 MoonBit 中维护成本高昂且易踩三端驱动差异（GLSL Y 轴翻转、`ddx`/`dFdx`、`atan2`/`atan`、`frac`/`fract`、HLSL `cbuffer` 16B 对齐、GLES `highp`、MSL 地址空间）。
- 反观 UI 场景下的自定义特效（极光、频谱、雨雪、结霜玻璃、旋钮、鼓垫、CRT），全部符合**固定输入/输出契约的受限片段计算模型**。因此 `packages/ui_shader` 采用 **强类型 MoonBit EDSL → 紧凑 `EffectIR` → 四端代码生成（HLSL 5.0 / GLSL 330 / GLES 300 / MSL 2.1）** 架构：
  1. **固定 `EffectInput` 与宿主标准库前导**：
     - 宿主统一提供 `px`（物理像素）、`local`（`0..1`）、`centered()`（短边 `-1..1`）、`size`、`scale`（HiDPI 缩放）、`sd`（元素圆角距离场）、`time`、`pointer`、`press`、`release`、`quality`；
     - 宿主预置经四端实测验证的标准函数前导库：`kgy_sdf_*`（圆/圆角框/圆弧/平滑并集）、`kgy_hash*` / `kgy_value_noise` / `kgy_fbm`、`kgy_oklch_mix` / `kgy_palette`、`kgy_bevel_normal(sd)`、`kgy_over`（预乘合成）；
     - 资源能力显式声明（按需开启，避免无谓拷贝）：`needs_backdrop`、`needs_raw_backdrop`、`needs_content`、`needs_history`、`bleed_px`、`max_textures <= 4`。
  2. **严格遵守单帧单次 Flush 与固定参数槽位**：
     - 每个特效最多 **32 个 `float32` 参数槽（128B）**（与 Skathi `EFFECT_PARAM_SLOTS = 32` 对齐，支持标量、`Vec2`/`Vec4`、颜色及紧凑频谱数组），以及最多 **4 张纹理绑定**（支持 `Repeat` 平铺法线/遮罩贴图，支撑图 3 `condensation` / `frostMask`）；
     - 参数更新经 `ui_protocol` 单条 `SetEffectParams(node_id, effect_id, slot_offset, floats)` 写入 `V8Buffer`，与普通 UI 更新同帧单次 Flush；
     - Dev 态修改着色器定义后随组件 HMR 重新生成源码字符串并热替换后端 Pipeline 缓存，不重建窗口、不丢 `HostStateStore` 状态。
  3. **强制按需动画生命周期（杜绝空转 120Hz）**：
     - 特效必须显式声明驱动模式：
       - `EffectClock::Static`：仅在布局或参数变化时重绘（如静态装饰纹理）；
       - `EffectClock::Continuous(speed_slot~)`：当指定参数槽 `> 0` 时由 `engine_core` 渲染线程自动推进 `time`（播放极光/雨雪期间 **V8/JS 回调 = 0**），归零立即休眠；
       - `EffectClock::Window(trigger_slot~, duration_s~)`：仅在 `time - trigger_time < duration_s` 窗口内续帧（如敲击鼓垫、拨动旋钮、音频节拍冲击波），窗口结束自动停帧省电。
  4. **Headless 确定性测试与 AI 调优闭环**：
     - `packages/ui_shader` 内置纯 MoonBit `EffectIR` 软解释器，`HeadlessApp` 可在虚拟时钟指定 `time` 与 `quality` 下进行低分辨率确定性采样断言（无需真实 GPU 即可在 CI 中单测着色器逻辑与无 NaN/越界）；
     - GPU 真机通过 `--parity-check` 比对离屏回读结果；
     - `kaguya_ctl` 与 Dev MCP 新增 `effects list` / `effects set` / `quality <full|reduced|minimal>`，支持 AI Agent 实机调试参数与截图验收。

#### 声明式 API 预览（概念草案）

```mbt nocheck
// 示例：基于 packages/ui_shader 声明一个带按需动画窗口与历史平滑的音频频谱节点
let spectrum_fx : @ui_shader.EffectDef = @ui_shader.define_effect(
  "aurora_spectrum",
  caps=@ui_shader.EffectCaps::of(history=true, bleed=12.0),
  clock=@ui_shader.EffectClock::window(trigger_slot=24, duration_s=1.5),
  update=fn(b) { ... }, // 可选 Ping-Pong 历史状态更新 IR
  shade=fn(b) { ... },  // 主像素着色 IR（可调用 b.sdf_arc / b.fbm / b.history_at_px）
)

fn player_spectrum(fft_bins : @ui_reactive.Signal[Array[Float]], last_kick : @ui_reactive.Signal[Float]) -> @ui_dsl.Node {
  @ui_shader.shader_box(
    effect=spectrum_fx,
    width=@ui_protocol.Size::Px(320.0),
    height=@ui_protocol.Size::Px(320.0),
    params=fn(u) {
      u.set_floats(0, fft_bins.get()) // 写入 0..23 槽位，单帧 Flush
      u.set_float(24, last_kick.get())
    },
  )
}
```

### 3.2 Phase 17B：空间交互编排动效（`engine_core` + `ui_dsl`）

1. **FLIP 布局重排与共享元素飞跃（`animate_layout` / `shared_id`）**：
   - 在 `NodeArena` 布局计算前后对比带有 `animate_layout` 标记节点的 `Rect` 变化，将差值 `(old_x - new_x, old_y - new_y, old_w / new_w, old_h / new_h)` 自动写入反向 `Transform2D` 并驱动 120Hz 解析弹簧归零；
   - 引入帧级 `SharedElementRegistry`：同一帧内若带有相同 `shared_id="album-cover"` 的旧节点卸载且新节点挂载，自动继承旧节点屏幕几何与当前速度，实现封面从侧栏飞入中央大圆盘的零手算坐标过渡。
2. **手势速度直通解析弹簧（Gesture Velocity Handoff）**：
   - 在 `engine_core` 指针捕获期间维护 4 槽时间-坐标环形缓冲区（32ms 滑动窗口），计算松手瞬时速度 `(vx, vy)`；
   - 在 `AnimationTrackArena` 增加 `upsert_with_velocity(..., initial_velocity~)`，将手势末速度直接注入 `analytic_spring_step(x0, v0, ...)`，实现与原生 iOS/macOS 一致的拖拽甩动惯性与边界回弹。
3. **列表交错进退场（`stagger_ms`）与特效参数平滑过渡**：
   - 为 `for_each` 与 `animate_enter`/`animate_exit` 增加可选 `delay_ms`（在 `AnimationTrackArena` 轨道增加 `delay_remaining` 字段，零额外分配）；
   - 同类 `EffectQuad` 的数值/颜色/长度参数支持挂接 120Hz 渲染线程过渡（类似 Skathi `transition: --shading`），切歌切换极光配色时 0 JS 回调丝滑过渡。

### 3.3 Phase 17 验收门禁
- **零膨胀门禁**：未导入 `packages/ui_shader` 时 Release `cmd/main` 体积与符号增量严格 `== 0B`；
- **120Hz 零跨界门禁**：虚拟时钟推进 120 帧极光/频谱动画期间，V8/JS 回调计数增量严格为 `0`；`EffectClock::Window` 到期后主循环重绘计数立刻归 `0`；
- **四端编译与 Headless 门禁**：内置模板（`aurora`、`pane`、`knob`、`pad`、`spectrum`）在 HLSL / GLSL 330 / GLES 300 / MSL 四端编译通过，且 `HeadlessApp` 软解释与 GPU 真机 `--parity-check` 通过；
- **FLIP 与手势速度门禁**：`HeadlessApp` 虚拟时钟测试验证 `shared_id` 首帧位于旧节点坐标并按弹簧曲线收敛至新节点坐标；注入初速度 `v0 = 1200 px/s` 后首帧位移方向与超调量符合解析物理方程。

---

## 4. Phase 18：高速流式纹理、外部 GPU 零拷贝互操作与可选 `packages/ui_gpu`（P2）

> **目标**：打通高频帧流、重度专业绘板与 3D/Compute 仿真视口，使 Kaguya 在保持普通应用极简体积的同时，向上具备图形工作站级扩展上限。

### 4.1 Phase 18A：`StreamingSurface`（独立高速动态纹理通道）

1. **彻底脱离共享 `u_rgba_atlas`**：
   - 为模拟器画面（图 5 RISC-V Doom）、视频解码器、摄像头或大尺寸高频动态画布新增独立 `SurfaceId` 资源池（支持任意分辨率如 `320×200`、`1920×1080`、`3840×2160`，不受 `1024×1024` 图集限制、不触发货架淘汰）；
   - **三端高速上传路径**：
     - D3D11：`D3D11_USAGE_DYNAMIC` + `Map(D3D11_MAP_WRITE_DISCARD)` 直接写入；
     - OpenGL 3.3 / GLES 3.0：双缓冲 PBO（`GL_PIXEL_UNPACK_BUFFER`）异步上传 + `glTexSubImage2D`；
     - Metal：`MTLStorageModeShared` 共享内存纹理 `replaceRegion` 零额外拷贝；
   - **采样过滤模式可选**：支持 `FilterMode::Nearest`（像素风模拟器如 Doom 锐利放大，对应 CSS `image-rendering: pixelated`）与 `FilterMode::Linear`（视频平滑缩放）；
   - **直接组合 Phase 16 `CaptureContent` / `crt_glass`**：一行声明即可给模拟器屏幕套上 CRT 曲屏扫描线与玻璃反光。

### 4.2 Phase 18B：`ExternalGpuTexture` & `SharedGpuDevice`（带设备丢失保护的零拷贝桥）

借鉴 `sk-app/src/graphics.rs` 与 `shared_gpu.rs` 的生产经验，严防跨设备拷贝与 Windows GPU TDR 重置崩溃：

1. **设备丢失代际机制（`device_generation : UInt64`）**：
   - `platform_window` 每次初始化或从 `DXGI_ERROR_DEVICE_REMOVED` / `DXGI_ERROR_DEVICE_RESET` 重建 GPU 设备时单调递增 `device_generation`，并触发已注册的设备重建回调；
   - 任何挂载的 `ExternalGpuTexture` 必须携带创建时的 `device_generation`；渲染前若代际不匹配则安全跳过绘制并通知外部模块重建资源，绝不解引用悬空 `ID3D11ShaderResourceView*` / `MTLTexture`。
2. **极薄跨平台零拷贝句柄契约**：
   - 仅在 `platform_window` 暴露不透明原生句柄查询与注册 API（Windows: `ID3D11Device*` + `ID3D11ShaderResourceView*`；OpenGL: 共享上下文 + `GLuint`；Metal: `id<MTLDevice>` + `id<MTLTexture>`）；
   - `DisplayOp::DrawExternalTexture(rect~, radius~, handle~, generation~, opacity~)` 直接进入 Kaguya 节点树正常 Z-Index 渲染流——外部 3D/绘板视口可无缝置于底层，上层任意叠放毛玻璃工具栏、弹窗、120Hz 控件与 A11y 语义树，**全程零 CPU 回读**。

### 4.3 Phase 18C：独立可选包 `packages/ui_gpu`（未引入 `0B` 膨胀）

- **明确定位**：不把重型 3D/Compute/MSAA 笔刷引擎塞进核心 `engine_core` 或 `platform_window`，而是作为独立可选包（子模块）提供，**普通业务应用 `0B` 负担**；
- **技术路径（基于 `ExternalGpuTexture` + `SharedGpuDevice`）**：
  1. 封装薄层跨平台 Compute / Render Pipeline 调度能力（优先评估 `wgpu-native` 动态加载或三端原生 Render/Compute 桥，并支持通过 `kaguya` CLI 在构建期将 `.slang` / `.wgsl` 预编译为各后端字节码/源码包，避免重度 3D 着色器手写 MoonBit AST）；
  2. 在 `packages/ui_gpu` 之上沉淀两套高阶能力包示例：
     - **GPU 多图层 MSAA 2D 绘板层**（支持 `4× MSAA`、持久化图层 RenderTarget、混合模式合成与仿射无限画布相机，对标 `skathi-draw`）；
     - **GPU Compute / 3D 视口桥接层**（支持粒子 Compute Pass、深度/离屏合成与上层 Kaguya 毛玻璃 HUD 叠加，对标 `skathi-fluidsim`）。

### 4.4 Phase 18 验收门禁
- **零膨胀门禁**：未导入 `packages/ui_gpu` 时 Release `cmd/main` 体积与符号增量严格 `== 0B`；
- **高频帧流门禁**：`StreamingSurface` 以 `1920×1080 @ 60fps` 连续推帧 600 帧期间，`GpuSceneCompiler::rgba_shelf_evictions() == 0`、`full_atlas_resets() == 0` 且 ASan/LSan 0 泄漏；
- **设备丢失恢复门禁**：模拟 `device_generation` 递增切换，验证旧 `ExternalGpuTexture` 句柄被安全跳过且回调成功重建新纹理，进程 0 崩溃。

---

## 5. 推荐落地波次与里程碑 Showcase 验证

为避免战线过长并尽快产出高辨识度的旗舰视觉验证，建议按 3 个串行波次推进，每个波次均以全目标 `moon check --deny-warn --target all`、`moon test --target all`、`moonx scripts/check_docs_sync.mbtx`、`cmd/bench` 零回退与 Release `0B` 校验收口：

| 波次 | 覆盖切片 | 周期参考 | 旗舰 Showcase 里程碑（Dogfooding） |
| :--- | :--- | :--- | :--- |
| **Wave 1（高性价比破局）** | **Phase 16A + 16B + 16C + 16D**（无边框窗 + 96B Quad 渐变/内阴影/旋转/圆角裁剪 + 多 Pass Dual Kawase Blur + 5 个内置特效 + 3 档画质） | 1.5–2 周 | 升级现有 `cmd/showcase_window`：通顶无边框窗口、真毛玻璃/折射玻璃卡片、内发光控件、CRT 预览框，并跑通 GPU/CPU 一致性与 `cmd/bench` 零回退验证 |
| **Wave 2（可编程动效跃升）** | **Phase 17A + 17B**（可选 `packages/ui_shader` + FLIP `shared_id` + 手势速度弹簧 + `stagger`） | 2–3 周 | 落地 **Kaguya Music Player**（极光背景 + 折射玻璃侧栏 + 历史平滑环形频谱 + 封面 FLIP 飞跃）或 **Kaguya Weather**（全屏雨雪闪电 + 雨滴折射结霜玻璃卡片）旗舰 Demo |
| **Wave 3（工作站级上限）** | **Phase 18A + 18B + 18C**（`StreamingSurface` + `ExternalGpuTexture`/`SharedGpuDevice` + 可选 `packages/ui_gpu`） | 3–4 周 | 落地 **Kaguya CRT Workbench / 模拟器流** 与 **GPU 绘板 / Compute 3D 视口 + 毛玻璃 HUD** 旗舰验证 Demo，并完成三端 Release `0B` 隔离验收 |
