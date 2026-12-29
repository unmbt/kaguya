# 分阶段执行路线图与验收门禁

自研 GUI 框架最大的风险是**同时铺开过多战线**（渲染器、文本引擎、布局引擎、响应式、HMR、DSL 齐头并进导致长期无法运行闭环）。Kaguya 严格按 **Phase 0 → Phase 4** 串行推进，每个阶段都以可运行、可度量的硬门禁作为进入下一阶段的前提。

---

## 阶段总览

| 阶段 | 状态 | 目标定位 | 周期预估 | 核心交付物 | 不可绕过门禁 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Phase 0** | `Implemented` | 架构骨架与单源协议底座 | 3–5 天 | 五层包骨架（`dev_host_v8` 独立子模块）、`ui_protocol` 二进制编解码、极简 `HeadlessApp` 树壳子、`mbt-v8` `V8Buffer` 冒烟通路 | 全目标 `moon check --deny-warn` + 协议往返单测 + `V8Buffer` 零拷贝联通 |
| **Phase 1** | `Implemented` *(核心闭环已完成)* | **核心壁垒闭环**（Dev HMR + Release Native） | 2–3 周 | `ui_reactive`、`ui_dsl`（方案 B 显式 `component`）、SoA `NodeArena` + `Dirty Bitmask`、基础 Flexbox + DisplayList 软件光栅 PNG、`dev_host_v8`（状态外置 + 局部子树替换 + Error Overlay + Context 轮转） | **双模式等价测试 + 200 次 HMR 连续热更堆稳定 + Release 266 KiB 零 V8 符号** *(原生窗口壳子与 Linux/macOS ASan CI 随 Phase 2 同步收口)* |
| **Phase 2** | `Implemented` *(Windows + Linux 全链路已闭环)* | 核心渲染打磨与零样板 DX | 4–6 周 | **方案 A Dev-only 保留行号 HMR 注入器（含带参组件间接槽、`SignatureHash` 冒泡、`dev_host_v8` `HmrPipeline` 与 `cmd/kaguya_dev` 监听热重载 CLI）**、渲染线程 SoA 120Hz 物理弹簧轨道、完整 Flexbox + 2D Grid、两级文本缓存（Shaping/Line-Break 分离 + CJK/Emoji/BiDi + IME）、**Windows（Win32 Per-Monitor HiDPI V2 + ClearType 矢量中英文 + IMM32）与 Linux（X11/XIM/HiDPI + `dlopen` Fontconfig/FreeType2 Noto Sans / Noto Sans CJK SC）原生交互窗口**、Linux ASan/LSan 零泄漏实机与 CI 门禁 | **虚拟时钟 60 帧动画期间 JS 回调 = 0 + 1,000 帧稳态 0 扩容 + 注入器 1:1 行号 & 带参热替换测试 + Windows/Linux 真机 HiDPI 中文 Todo 窗口渲染 + Linux ASan/LSan 根模块 38/38 & V8 HMR 200 次重载 6/6 全 0 泄漏 + 全目标（Native/JS/Wasm-GC）测试全绿** |
| **Phase 2.5** | `Implemented` *(Windows + Linux GPU 2D、GPU 回读 PNG 与一键 V8 细粒度 HMR 已闭环；macOS 暂缓)* | GPU 2D 加速管线、GPU 回读 PNG 与一键 V8 HMR 体验 | 2–3 周 | **`engine_core/gpu_batch.mbt`（纯 MoonBit 跨目标 `GpuSceneCompiler` + 货架打包 R8 GPU Glyph Atlas + 单次实例化 SDF/字形绘制批次）**、**Windows GPU 2D（Direct3D 11 → OpenGL 3.3 Core → GDI CPU）**、**Linux GPU 2D（GLX OpenGL 3.3 Core → EGL GLES 3.0 → X11 CPU）**、**框架内置 GPU/CPU 表面回读直出 PNG（`NativeWindow::capture_framebuffer` / `capture_png_bytes`）**、**一条命令 `moonx scripts/kaguya_dev.mbtx`（`.mbt` 保存自动影子注入 + 增量 `moon build --target js` + V8 15.9 细粒度 ESM 局部子树热换 + GPU 窗口实时预览）**；*(macOS Cocoa/Core Text/Metal 留待后续按需补齐)* | **Windows（D3D11 / OpenGL 3.3 / CPU）与 Linux（GLX OpenGL 3.3 / EGL GLES 3.0 / CPU）GPU vs CPU 像素级一致性 `0 / 655,200` 差异（`max_channel_delta <= 1`）+ Windows/Linux 真机 V8 15.9 7/7 通过 + 保存 `.mbt` 局部热换 `swapped=1 recycles=0` + Linux ASan/LSan 全 0 泄漏** |
| **Phase 3** | `Implemented` *(Sprint 1–4 全部核心目标已闭环)* | 引擎 $O(\Delta)$ 硬化、组件生态、无障碍与开发者工具 | 持续迭代 | **全部已落地**：透明 `NodeKind::Group`、`NODE_FLAG_TIGHT` 重排边界、帧末 `retired` 延迟回收、原生 `inter_state`、`catch_up`/`settle()`/`spring_duration`、`0x0` 最小化保护、GPU Uber-Quad 单 Pass 解析 `erf` 高斯外阴影 + HiDPI 双边界像素对齐 + 统一预乘 Alpha + `ImageRGBA`（含 RGBA8 懒分配 GPU 图集）、HMR Epoch 围栏 + 孤儿槽位 GC + 完整 `TransientSnapshot` + 信号级 `use_signal` 初始值感知热重置、响应式诊断护栏、`virtual_list`、**完整 `text_input` / 多行 `text_area`（选区/剪贴板/撤销重做/光标渲染/IME 光标锚定）**、**内置 Kaguya Dev Inspector（节点拾取/四层盒模型/脏位热力图/Signal 依赖图与 DOT 导出/`F12` 快捷键）**、**无障碍（A11y）语义树、增量 AccessKit Diff、Live Region 播报、辅助动作派发、`Tab`/`Shift+Tab` 焦点遍历与 Windows UIA / Linux AT-SPI 桥接**；*(macOS 后端与可选 `.mui` SFC 保持按需远期)* | **3,000 行单点变更 `nodes_laid_out == 2 (<= 4)` + 100k 行虚拟列表 `< 80` 挂载节点 + 解析 `erf` 阴影 & `ImageRGBA` & HiDPI 零缝隙 + 信号初始值热重置 + 空闲恢复无跳变 & 最小化 `0x0` 零崩溃 + 文本编辑/Dev Inspector/A11y 树全目标回归通过（Native 64/64、JS 59/59、Wasm-GC 59/59）** |
| **Phase 4A** | `Implemented` | **Agent-Native 自动化与 Dev IPC 闭环**（Rune 无头批处理 + MyGo 在线 IPC & 低 Token CLI） | 2–3 周 | 语义树补齐 `test_id`/`component_id`/`instance_path`/`inter_state` 投影与统一 `AutomationDispatcher`；无头批处理 CLI（`cmd/kaguya_headless`：`--tree` / `--snap` / `--strip` 关键帧长条图 / `--script` 虚拟时钟脚本）；独立可选 `packages/local_ipc` + `dev_host_v8` 跨平台 JSONL IPC（`.unmbt/kaguya/` 隔离命名空间：Linux/macOS UDS `0700/0600` + Windows Overlapped Named Pipe `unmbt-kaguya-*` + 多实例 `registry` 探活消歧）暴露 `tree`/`capture`/`stats`/`act`/`input`/`idle` + Kaguya 专属 `state`/`errors`/`hmr_wait`/`rewind`；面向 Agent 的 `kaguya_ctl` 短命令 CLI（`list`/`use`/`snapshot -i`、`@eN` 代际防 stale、`--settle` `+ / - / / / =` 增量 Diff、`skill`） | **无头 `--script` + `--strip` 确定性字节一致回归全绿 + `kaguya_ctl` / `DevAutomationServer` 端到端全绿（多实例消歧、中文 IME/点击/状态检视/HMR 报错自修复/60 帧 Rewind）+ Release 二进制 0 IPC/Dev 符号增量** |
| **Phase 4B** | `Implemented` | **发布版 Agent-Native 应用框架**（跨线程唤醒 + 可选 `packages/ui_mcp` 双角色运行时） | 2–3 周 | `platform_window` 跨线程唤醒原语 `NativeWindow::wake()`（Win32 `CreateEventW`/`MsgWaitForMultipleObjects`/`PostMessageW` / Linux `eventfd`）、主循环外部任务钩子与高层 `run_window`；独立可选包 `packages/ui_mcp` + `packages/ui_mcp/native`（双端契约隔离 + 单二进制 `--mcp-stdio` 薄代理 ↔ 运行中 GUI 本体 IPC + 多账号/多实例动态路由与 `AMBIGUOUS_INSTANCE` 消歧）；两层能力模型（Tier 1 业务 Tools/Resources 直连 `Signal` 与 `Effect` 变更推送 + Tier 2 通用 UI Tools 默认 `Off` 显式 `ReadOnly`/`Full` 授权）；Dev V8 Guest 业务 Tool 桥接与可运行示例 `cmd/mcp_todo_window` | **未导入 `@ui_mcp` 时 Release 体积增量 == 0B + 导入后零 V8 符号 + 多账号并发多开与双 Agent 路由零串台且断开不杀 GUI + 空闲主线程按需唤醒 + C 线程纯队列主线程同步 drain + 根模块 `--target all` 全绿** |
| **Phase 5** | `Implemented` | **桌面应用生产组件套件**（离流浮层 + $O(\Delta)$ 响应式主题 + 核心交互组件库） | 1–2 周 | `PositionMode::{Relative, Absolute, Fixed}`、`inset` 与全局 `z_index` 分层绘制/命中拦截（含 `overlay(...)` 原语与 9 个新桌面 `A11yRole`）；基于 `ui_reactive::Context` 的响应式 `ThemeTokens`（Light/Dark、`ThemePreference::{System, Light, Dark}`、OS 主题自动探测 + Win32 实时监听与深色标题栏同步、`provide_theme`/`use_theme`）；纯 MoonBit 双端核心组件库（`card`/`badge`/`divider`/`checkbox`/`switch_toggle` 120Hz 弹簧/`radio_group`/`slider`/`progress_bar`/`tabs`/`accordion`/`select` `z=200` 下拉/`modal` `z=500` 遮罩弹窗）与 `cmd/showcase_window` 交互窗口示例 | **Light→Dark 主题切换 `nodes_laid_out == 0` + `z_index` 浮层绘制与跨兄弟/模态遮罩命中拦截 100% 通过 + OS 主题自动跟随与手动覆盖闭环 + 全目标（Native/JS/Wasm-GC）测试全绿** |
| **Phase 5.5** | `Implemented` | **全组件 120Hz 动效、主题色渐变与指针捕获拖拽** | 3–5 天 | `NodeArena` 指针捕获（`captured_slot` + Win32 `SetCapture`/`ReleaseCapture`）修复并完善滑块跨边界流畅拖拽；`AnimationTrackArena` 新增 `border_color`、`text_color`（0 重排/0 重塑）、`width`/`height` 120Hz 轨道；`ui_dsl::animate_enter` / `theme_transition` 与全套组件默认微动效（主题背景/卡片/边框/文本丝滑渐变、滑块与进度条弹簧跟随、下拉/弹窗/折叠面板/标签页 120Hz 进场动效） | **滑块跨轨垂直偏移 120px 持续拖拽通过 + 主题 120Hz 渐变期间每帧 `nodes_laid_out == 0` 且 `texts_shaped == 0` + `select`/`modal`/`accordion`/`tabs` 进场动画收敛 + 全目标测试全绿** |
| **Phase 6A** | `Implemented` | **可选 `packages/ui_svg`：Iconify 矢量图标与 `line-md` 动态 SVG 动画** | 2–3 周 | 独立可选纯 MoonBit 包 `packages/ui_svg`（零外部 C 库、未引入 Release 0 字节增幅）：完整解析 Iconify SVG 子集（`<path d>` M/L/H/V/C/S/Q/T/A/Z 含紧凑弧标志、基础几何图元、`<g transform>`、`currentColor` 响应式跟随 `ThemeTokens`）；抗锯齿 4x 扫描线填充与解析 SDF 圆头/方头描边光栅化；静态图标按 `(svg_hash, size, color)` 缓存至 GPU RGBA8 图集（稳态 0 上传）；**支持 `line-md` 风格动态 SVG（SMIL `<animate>` / `<animateTransform>` / `<set>` 驱动弧长参数化 `stroke-dasharray`/`stroke-dashoffset` 描边生长、`opacity` 与 `transform`，在渲染线程 120Hz 时钟推进，0 JS 回调，原地 GPU 图集覆盖 0 扩容）** | **静态 Iconify 图标稳态 GPU 0 上传 + `currentColor` 换色 0 重排 + `line-md` 动态图标 120Hz 步进期间 JS/响应式回调 == 0 + 原地 GPU 图集 0 扩容 + 未引入 `@ui_svg` 时 Release 体积增量 == 0B** |
| **Phase 6B** | `Implemented` | **可选 `packages/ui_lottie` 矢量动画与 `NodeKind::Custom` 自绘 `canvas`** | 2–3 周 | 独立可选纯 MoonBit 包 `packages/ui_lottie`：复用 `ui_svg` 的 2D 贝塞尔矢量路径、Trim Path（描边裁剪）、层级变换与渲染线程 120Hz 时间轴内核解码播放 Lottie JSON 动画（支持播放/暂停/循环/倍速/进度 `progress` 拖拽预览）；开放 `NodeKind::Custom` 声明式矢量自绘 `canvas(...)` 原语（路径、填充、描边、线性/径向渐变），并在 `cmd/showcase_window` 落地 **SVG, Lottie & Canvas** 交互展示 | **Lottie 矢量微动效 120Hz 渲染线程 0 JS/响应式回调 + 有限动画自动收敛 + 原地 GPU 图集 0 扩容 + `canvas(...)` Headless PNG 与 GPU 2D 一致 + 按需链接零体积污染** |
| **Phase 7A** | `Implemented` *(Windows + Linux Fedora 44 全绿验证)* | **引擎边界硬化、协议/引用安全与 Dev 诊断默认接线** | 1–2 周 | `for_each` 稳定键 HMR 实例路径 + LIS 最小重排 + `ui_reactive` 全量 `ContextSnapshot` 快照透传 + `Selector[K]` / `for_each_reactive`；`V8Buffer` 跨块事务分段刷写（`__host_flush_chunk`）、单条超大载荷与 `> 16 KiB` 反向大事件按需拉取（`__host_pull_event_chunk`，严守单源协议）；`AutomationSession` 单调持久化 `@eN` + 墓碑 `STALE_REF` + 2 空格层级缩进 + `text_input(secret=true)` `[redacted]` 脱敏；CPU `glyph_cache` 双代 LRU 与 GPU R8/RGBA8 分架 LRU 淘汰；Linux X11 跨进程剪贴板（含无窗口后台选区宿主线程与 NUL 修剪）/XIM `XNSpotLocation` 与根 `moon.mod` `preferred_target = "native"`；Dev/Headless 默认开启 `ReactiveDiagnostic` 接线；`run_loop` 无限休眠（`INFINITE`/`poll(-1)`）与 `kaguya_dev` OS 文件监视唤醒（`ReadDirectoryChangesW`/`inotify`） | **列表头/中部增删项后 HMR 状态槽位 0 串台 + 单条超大载荷与粘贴 256 KiB 文本 0 断流 + 卸载/移位旧 `@eN` 100% 返回 `STALE_REF` + `secret=true` 快照/日志 0 明文泄露 + 5,000+ 汉字滚动 CPU/GPU 缓存 0 全清尖峰 + Linux 跨进程 X11 剪贴板通过 + Dev 顶层裸读 `sig.get()` 100% 触发精确告警 + Release/Dev 静止零定时唤醒** |
| **Phase 7B** | `Implemented` *(Windows + Linux Fedora 44 全绿验证)* | **现代文本塑形、GPU 局部重绘、百万行列表与免 C 工具链 Dev Host** | 2–3 周 | Windows 动态加载 DirectWrite + Direct2D（含 COLR/CPAL 彩色 Emoji，零额外链接库）与 Linux `dlopen` HarfBuzz + FreeType + Cairo COLRv1 彩色 Emoji + 纯 ASCII 零分配快速路径（彩色 Emoji 路由至现有 `u_rgba_atlas` Kind `4`）；GPU 交换链脏矩形 `Ages`（4 帧环历史、最多 8 个不相交 Scissor 裁剪框，D3D11 + OpenGL3/GLES3 局部重绘）；渲染线程解析解弹簧（Analytic Spring，$O(1)$ 任意步长精确求值）；`scroll_y` 升级 `Double` + `VirtualListState` / `virtual_list_dynamic` 动态行高锚点稳定与 `scroll_view` 离屏测量延迟；`scripts/kaguya_dev.mbtx --stage-prebuilt` 预编译 `kaguya-dev-host` 查找与分发 | **Windows DirectWrite + Linux HarfBuzz/Cairo COLRv1 彩色 Emoji 与 GPU RGBA8 图集验收通过 + 局部光标闪烁仅重绘 1 块小脏 Scissor 且 20 散点合并 `<= 8` + 100 万行动态变高虚拟列表 0 精度抖动与 0px 视口跳变 + 虚拟时钟 200ms 单步弹簧 $O(1)$ 精确收敛 + 预编译 `kaguya-dev-host.exe` 实机秒启 D3D11 V8 HMR** |
| **Phase 7C** | `Implemented` *(Apple Silicon `macos-latest` / `macos-26-arm64` CI 全绿实机验收)* | **macOS 原生后端（与 Windows/Linux 迭代解耦）** | 2–3 周 | 延续零外部重 SDK 与零 `cc-link-flags` 路线，单文件纯 C `dlopen` + `objc_msgSend`（[macos_backend.c](../../packages/platform_window/macos_backend.c)）封装 Cocoa `NSWindow`、`CAMetalLayer`（1:1 复刻 D3D11 5 原语 Uber-Quad MSL + 离屏 `MTLTexture` 像素回读）、CoreText 文本塑形与彩色 Emoji、`NSTextInputClient` IME、原生 `NSPasteboard` 剪贴板、深色标题栏与 `NSAutoreleasePool` 600 帧内存门禁；同步修复 5×7 回退点阵重叠并为 `cmd/kaguya_headless` 增加 `--native-font`/`--scale`，配套 `.github/workflows/macos_debug.yml`（`macos-latest` ASan + PNG Artifact + 按需 `tmate` SSH） | **macOS GPU(Metal) vs CPU 像素一致性达标（`max_channel_delta <= 2`）+ 真实 Cocoa `NSWindow`/`CAMetalLayer` 与 CoreText 中英文/Color Emoji/2× Retina 视觉验收通过 + 600 帧 `NSAutoreleasePool` RSS 零泄漏 + Apple Silicon `macos-latest` & 全平台 CI 5/5 全绿** |
| **Phase 8** | `Implemented` *(全目标 Native/JS/Wasm-GC + V8 15.9 实机全绿验证)* | **零噪音 DX、因果追踪与可选桌面外壳/原生无障碍桥** | 2–3 周 | 容器/控件可选参数全面迁移至 MoonBit 原生 `param? : T`（`ui_dsl` / `ui_widgets` / `ui_svg` / `ui_lottie`）+ 新增可组合 `ui_dsl::Style::of([...])` / `.merge([...])`（Run-once 静态折叠，0 额外 `Effect`，显式零值覆盖）；全面启用 `#derive(ToJson, @json.FromJson)` 与 `ui_reactive::use_state`；`--trace` 源码行号级重绘因果日志（`hmr_injector` 1:1 `loc` 注入 + `ui_reactive` + `engine_core` + `kaguya_dev` / Dev IPC `trace`）；Dev Inspector 实时微调样式（`Alt+[`/`]`、`Alt+-`/`=`、`Alt+,`/`.`、`Alt+C` 复制 `Style::of([...])` 与 Dev IPC）+ `--preview <pkg>:<component_fn>` 单组件隔离预览；独立可选 `packages/platform_shell` + `packages/platform_shell/native`（菜单/托盘/文件对话框/通知/全局快捷键/纯 MoonBit SHA-256 签名更新器 + `MockShellBackend`）与原生 A11y 提供者桥（动态探测 `accesskit_c` + 原生 C 语义树镜像 + Windows `WM_GETOBJECT` UIA COM 提供者与焦点/脱敏查询） | **示例应用 `counter_todo.mbt` + `showcase.mbt` UI 代码缩减 40%（`>= 30%`）+ `Some(...)` 样式包装清零 + 静态 `Style::of` 严格 `0` 额外 `Effect` + Native Direct vs V8 15.9 JS 字节一致 + 未导入 `platform_shell` 时 Release `cmd/main` 零 `kaguya_shell_`/`v8`/`ui_mcp`/`ipc` 符号 + 根模块 Native 114/114、JS 94/94、Wasm-GC 94/94 & `dev_host_v8` 12/12 全绿** |
| **Phase 9** | `Implemented` *(全目标 Native/JS/Wasm-GC + V8 15.9 + `check_docs_sync.mbtx` 全绿验证)* | **AI-Native 开发与操控双闭环正式版** | 2–3 周 | Kaguya 专属根 `AGENTS.md` + 与 `kaguya_ctl skill` 同源的 `skills/kaguya/SKILL.md` + CI `scripts/check_docs_sync.mbtx` 代码块编译同步门禁；基于统一 `DevAutomationServer` 暴露开发态 Dev MCP Server（`packages/dev_host_v8/dev_mcp.mbt` + `kaguya_ctl mcp-stdio`：`dev_get_diagnostics` / `dev_audit_layout` / `dev_trace_reactivity` / `dev_capture_strip` / `dev_export_wbtest`）与 `HeadlessApp` 假桌面副作用桩（`engine_core/mock_desktop.mbt`）；`ui_mcp` 组件 `ReactiveScope` 动态 `use_mcp_tool` / `use_mcp_resource` / `unregister_tool` + `notifications/tools/list_changed`、`virtual_list` 屏外检索协议（`window=start..end total=N can_scroll_y=true`、`scroll_to_index` / `scroll_page` / `on_agent_query`）、`ui_act` Post-Settle Live Region & `pending_tasks` 回执、高危两阶段确认（`destructive=true` UI 红色高亮 + 短效一次性 `confirm_token`）与 `local_ipc` CSPRNG 分级会话令牌（`readonly_token` / `control_token`）；独立可选按需懒加载 `packages/ui_webview` + `packages/ui_webview/native` | **文档与 `SKILL.md` 代码块 CI 编译通过率 100% + `dev_audit_layout` 自动检出文本裁剪/0 尺寸坍缩/浮层遮挡/低对比度 + 模态框关闭后作用域 MCP 工具 100% 自动注销 + 高危工具/按钮无二次确认 100% 拦截 + 无效/越权会话令牌 IPC 握手 100% 拒绝 + 未导入 `ui_webview` 时 Release 增量 `== 0B`** |

---

## Phase 0：骨架、单源协议与 `V8Buffer` 通路

### 交付切片
1. 建立五层包目录与 `moon.pkg` 目标配置（`native` + `js` 双端隔离）。
2. 完成 `ui_protocol` V1 全部 Opcode 定义、小端序 `CommandWriter`/`CommandReader` 与畸形帧容错测试。
3. 打通 `dev_host_v8` 最小验证程序：创建 `unmbt/v8` `Isolate` + `V8Buffer` (`__UI_CMD_BUF__`)，JS 写入 1,000 条协议命令并单次 `__host_flush`，Native 解码核验 100% 一致。
4. 搭建最小 `HeadlessApp` 骨架（无窗口初始化 + `dump_tree()`）。

### 验收门禁
- `moon check --deny-warn --target native` 与双端包 `moon check --deny-warn --target js` 全绿；
- `ui_protocol` 编解码往返 + 越界截断单测 100% 通过；
- `V8Buffer` 跨边界读写单测在 Native 下通过。

---

## Phase 1：核心闭环（Dev 组件级 HMR + Release 全原生）

> **阶段首要目标**：先做 **Headless + 轻量 2D 后端**，把 Kaguya 最具差异化的护城河——**双模式同一份业务代码 + `V8Buffer` 批量流 + 宿主外置状态 + 局部子树热替换 + 防泄漏回收**——彻底跑通并压测达标。

### 交付切片
1. **`ui_reactive`**：`Signal[T]`、`Memo[T]`、`Effect`、无 Glitch Batch Scheduler、`ReactiveScope`、`store_native.mbt` / `store_js.mbt`。
2. **`ui_dsl` / 基础 `ui_widgets`**：`component`、`column`、`row`、`text`、`text_dyn`、`show`、`for_each`、`button`（纯 `.mbt` 方案 B）。
3. **`engine_core`**：SoA `NodeArena`、代际 `NodeId`、`Dirty Bitmask` 向上冒泡与向下剪枝、MVP Flexbox 布局、基础 2D 窗口渲染（SDL3/GLFW + Skia 或轻量 wgpu/OpenGL 矩形+基础文字）与 Headless 软件光栅 PNG 导出。
4. **`dev_host_v8`**：
   - `HostStateStore`（基础类型直存 + JSON 序列化保留 + `TypeTag` 安全降级）；
   - `(ComponentId, BodyHash)` 注册表与局部子树热替换；
   - `V8Error::RuntimeError` 捕获、事务回滚与 Error Overlay；
   - `persist_modules=false` + 阈值触发的静默 Context 轮转。
5. **端到端示例**：Counter 与 Todo App（同一源码分别以 `kaguya dev` 与 `moon build --release --target native` 构建运行）。

### 硬性验收门禁（不达标严禁进入 Phase 2）
- **双模式一致性门禁**：同一 Counter/Todo 示例在 Release Native 与 Dev V8 模式下跑同一批脚本点击，两者 `HeadlessApp::dump_tree()` 与 PNG 像素完全一致。
- **Release 零 V8 门禁**：检查 Release 编译产物链接清单与符号表，确认不含任何 `unmbt/v8` 或 `libv8_monolith` 符号。
- **HMR 状态与局部替换门禁**：
  - 将 Counter 点击至 `count = 7`，热修改组件标题与样式颜色，验证新界面 `count` 仍为 `7`；
  - 仅修改子组件 `B`，验证未修改兄弟组件 `A` 的 `NodeId`、焦点与滚动位置未发生重建。
- **HMR 异常不崩宿主门禁**：注入语法错误与运行时 `throw` 的新源码，验证旧树完好回滚、展示 Error Overlay，修复源码后一键恢复正常。
- **200 次 HMR 内存零泄漏门禁**：在自动化 Headless Dev 测试中连续执行 200 次组件热更新（跨越多轮静默 Context 轮转），验证：
  - `Isolate::heap_statistics().used_heap_size` 始终受控于设定阈值以下；
  - 在 Native AddressSanitizer（`MOONBIT_ALLOCATOR=system` + `detect_leaks=1`）下 **0 UAF、0 内存泄漏**。

---

## Phase 2：核心渲染打磨与零样板 DX

### 交付切片
1. **方案 A Dev-only 源码 HMR 注入器**：纯 MoonBit 保留行号重写器，支持 `/// @component` 自动生成 `(BodyHash, SignatureHash)` 与**带参组件类型安全间接槽**，并将 `use_signal(...)` 重写为 `use_signal_retained` / `use_signal_json("var#idx", ...)`，彻底消除业务代码中的手工 HMR 样板。
2. **渲染线程 120Hz 动画轨道（SoA `AnimationTrackArena`）**：在 `engine_core` 实现 RK4 物理弹簧（速度保留可打断 + 静止休眠 + `REMOVE_NODE` 轨道回收）与标准缓动补间（Tween），接入虚拟时钟确定性步进。
3. **原生交互窗口与完整布局引擎**：在现有 `DisplayList` 上接入跨平台原生窗口与 GPU 2D 后端（SDL3/GLFW + wgpu/Skia），并接入 Taffy/Yoga C ABI 或完善纯 MoonBit Flexbox + Grid 布局。
4. **系统原生文本、字形光栅化与 IME**：
   - 两级缓存引擎（`engine_core/text.mbt`）：Tier-1 `ShapingCache` 与 Tier-2 `LineBreakCache` 分离，支持 CJK/Emoji 字素簇、BiDi 双向重排与 IME 候选框锚点；
   - 可插拔原生字形光栅与 `GlyphCache`（`RasterizedGlyph`）：**Windows** 已接入 Per-Monitor HiDPI V2 + ClearType 矢量光栅（Segoe UI / Microsoft YaHei UI + Win32 IMM32），**Linux** 已接入零 `-devel` 依赖的 `dlopen` X11/XIM/HiDPI + Fontconfig/FreeType2（Noto Sans / Noto Sans CJK SC 变体字体，Fedora 44 实机验证）；**Phase 2.5** 补齐 **macOS Core Text (`CTFontDrawGlyphs`) + Cocoa**、Windows DirectWrite 彩色 Emoji、Linux 原生 Wayland 以及 GPU Glyph Atlas 纹理图集。
5. **跨平台 ASan/LSan CI 门禁**：在 Linux/macOS CI 中对 `packages/dev_host_v8` 200 次连续 HMR 与 Context 静默轮转开启 `MOONBIT_ALLOCATOR=system` + `detect_leaks=1` 持续验证。

### 硬性验收门禁
- **注入器 1:1 行号与带参热替换门禁**：随机/回归测试集覆盖多行注释、字符串插值、命名/可选参数与泛型组件，重写前后原文件行数 100% 相等，故意触发的运行时错误堆栈行号与原始 `.mbt` 完全一致；仅改函数体时带参组件保留原有 Props 与状态，改签名时自动向父边界冒泡替换。
- **动画零跨界门禁**：虚拟时钟推进 60 帧弹簧动画，断言 `dev_host_v8` 的 V8 调用计数增量严格为 `0`，且第 15/30/60 帧 Headless PNG 命中回归基线。
- **稳态帧零分配门禁**：在连续 1,000 帧属性/动画更新压测中，统计 `NodeArena` 与 `AnimationTrackArena` 扩容及稳态帧热路径堆分配次数为 `0`。
- **Pay-for-what-you-use 体积回归门禁**：Release 最小示例二进制保持零 V8 符号且未引入未使用的可选重型子系统。

---

## Phase 3：引擎 $O(\Delta)$ 硬化、组件生态、无障碍与开发者工具

### 交付切片
1. **引擎 $O(\Delta)$ 与渲染精度硬化（ADR-007）**：
   - 透明控制流节点 `NodeKind::Group`（`show`/`for_each`/`hmr_boundary` 展平布局不产生额外盒模型）；
   - `FLAG_TIGHT` 紧约束重排边界 + `tight_dirty` 局部队列、帧末 `retired` 延迟回收、`DIRTY_TEXT_SHAPE` / `DIRTY_TEXT_WRAP` / `DIRTY_SCROLL` 细分与洁净子树 Quad 切片复用；
   - 原生 `inter_state`（Hover/Press/Focus 零 V8 往返）、确定性 7 阶段帧流水线、`catch_up` 时钟对齐（防空闲后首帧 `dt` 跳变）与 `Transition::spring_duration(duration_s, bounce)` / `HeadlessApp::settle()`；
   - Uber-Quad 解析 `erf` 高斯外阴影、`ImageRGBA`、HiDPI 双边界像素对齐（Two-Edge Pixel Snapping）、预乘 Alpha 统一与窗口最小化 `0x0` 安全保护。
2. **HMR 与响应式运行期护栏（ADR-007 & HMR DX 增强）**：
   - HMR Epoch 围栏（丢弃过期 epoch 异步回调/命令）、`HostStateStore` 孤儿槽位 GC（`last_epoch + 2 < current_epoch`）与完整 `TransientSnapshot`（含 `TextInput` 光标/选区/IME 组合态）；
   - **信号级 `use_signal(expr)` 初始值表达式变化感知**：Dev 注入器为 `use_signal` 初始值表达式生成归一化源码指纹并纳入槽位匹配——修改 UI/样式/事件回调时保留当前状态，修改 `use_signal(0)` → `use_signal(2)` 时仅自动重置该信号为新初始值（同组件其他未改初始值的信号保持不变，废弃旧槽位交由 Epoch GC 回收）；
   - Dev/Headless 响应式诊断：组件顶层 Untracked Read 告警、已销毁 `Memo` 读取检测与 Batch `MAX_FLUSH_PASSES = 32` 环路熔断。
3. 高性能 `virtual_list`（动态/固定行高，仅挂载可视区 + 缓冲区节点）。
4. 完整 `text_input` / 多行富文本编辑（选区、剪贴板、撤销栈、IME 候选框）。
5. 平台原生无障碍（Accessibility）树桥接（AccessKit 或平台原生协议）。
6. 内置 **Kaguya Dev Inspector**（节点拾取、盒模型可视化、Signal 依赖图与脏位热力图）。
7. 根据社区反馈评估是否作为独立外围包提供编译到方案 A `.mbt` 的薄层 `.mui` SFC 语法糖。

### 硬性验收门禁
- **$O(\Delta)$ 帧预算门禁**：3,000 行列表场景下仅修改单行文本，`HeadlessApp::stats()` 满足硬预算：`bindings_run == 1`、`texts_shaped == 1`、`nodes_laid_out <= 4`；窗口 Resize 仅触发 `texts_wrapped` 而不触发 `texts_shaped`。
- **空闲恢复与收敛门禁**：虚拟时钟空闲 5,000 ms 后触发点击启动弹簧动画，首帧位移增量无跳变，`HeadlessApp::settle()` 在预期帧数内收敛且期间 `bindings_run == 0` / V8 调用 `== 0`。
- **运行期护栏与边界异常门禁**：
  - 模拟窗口最小化 `0x0` 尺寸提交帧零崩溃；
  - 注入过期 HMR epoch 滞后命令被丢弃、删除 Signal 后孤儿状态槽位被回收；
  - 将 `use_signal(0)` 改为 `use_signal(2)` 保存后仅该信号立刻重置为 `2`、同组件其他信号与兄弟节点状态不受影响，随后仅修改文案/样式/事件回调时状态继续完整保留；
  - 模拟组件顶层无追踪读与 `use_effect` 自写死循环，均正确触发诊断告警/熔断而不挂起宿主。
- **100k 行虚拟列表门禁**：100,000 行虚拟列表滚动保持 120fps 且仅挂载可视区 + 缓冲区节点。

---

## Phase 4：Agent-Native 自动化、Dev IPC 闭环与可选 `ui_mcp` 运行时（ADR-008）

> **阶段定位**：在 Phase 3 已落地的 `SetSemantics` / `A11yTreeSnapshot` / `diff_a11y_trees` / `dispatch_a11y_action` / `Dev Inspector` 底座之上，绕开碎片化且权限受限的 OS 辅助功能 API（macOS AX / Windows UIA / Linux AT-SPI）与重型 Web 协议，融合 **Rune（无头确定性批处理 + 关键帧可视化）** 与 **MyGo（运行中进程外部 IPC + 低 Token `@eN` Diff CLI）** 两种互补范式，并进一步提供面向发布版应用的 **独立可选 `packages/ui_mcp`**，使 Kaguya 同时成为**最适合 AI Vibe Coding 开发调试的框架**与**发布版即可被外部 Agent 安全协同操控的 Agent-Native 应用框架**。

### Phase 4A：引擎自动化底座、无头批处理与 `kaguya ctl` Dev 闭环

#### 交付切片
1. **语义视图补齐与统一 `AutomationDispatcher`（复用 Phase 3 `a11y.mbt`）**：
   - 在现有 `A11yNode` / `A11yTreeSnapshot` 上补齐 `test_id`（用于稳定 `key=` 寻址）、`component_id`、`instance_path` 与 `inter_state`（`hovered`/`pressed`）投影，避免重复建设语义层；
   - 在 `A11yAction` 中补全 `InsertText`、`Expand`、`Collapse` 等高频语义动作，并在 `engine_core` 抽象无头与在线共用的 `AutomationDispatcher`：严格区分**语义动作 `act`**（`press` / `focus` / `set_value` / `insert_text` / `select_text` / `scroll_into_view` / `expand` / `collapse`）与**原始事件 `input`**（透传 `pointer_*` / `click` / `type_text` / `ime_preedit` / `ime_commit` / `press_key` / `scroll`），并提供统一的 `idle` 等待原语（复用 `HeadlessApp::settle` 判定条件：无活跃动画、无脏位、无待回收节点，带超时保护）。
2. **无头确定性批处理入口（借鉴 Rune，用于 CI 与 Agent 写码后秒级自检）**：
   - 基于 `HeadlessApp` 虚拟时钟提供无窗口 CLI 能力：
     - `--tree`：导出结构化语义树 JSON（含 `test_id`、`role`、`bounds`、状态与可执行 `actions`）；
     - `--snap <out.png>` / `--strip <out.png>`：单帧离屏 PNG 截图，或按多个虚拟时间点横向拼接交互/弹簧动画关键帧长条图，让多模态 Agent 一次看懂过渡过程；
     - `--script <steps.json>`：按序执行 `act` / `input` / `advance` / `settle` / `assert` / `snap`，完全不依赖显示服务器。
3. **Dev 在线本机 IPC（借鉴 MyGo，物理隔离在 `packages/dev_host_v8` 或独立 `packages/dev_automation`）**：
   - 跨平台统一 JSONL 协议，按 `(app_id, pid)` 独立监听端点，所有运行时数据统一收纳在 **`.unmbt/kaguya/`** 命名空间下避免撞目录：
     - **Linux**：`$XDG_RUNTIME_DIR/.unmbt/kaguya/`（未设置时回退 `$HOME/.local/state/.unmbt/kaguya/`，`0700` 目录 + `0600` Socket 文件）；
     - **macOS（远期）**：元数据在 `~/Library/Application Support/.unmbt/kaguya/registry/`，Unix Socket 放短路径 `$TMPDIR/.unmbt/kaguya/instances/`（规避 `sun_path` 104 字节上限，`0700`/`0600`）；
     - **Windows**：元数据在 `%LOCALAPPDATA%\.unmbt\kaguya\registry\`，传输层使用 Named Pipe `\\.\pipe\unmbt-kaguya-<user_hash>-<app_id>-<pid>`（`PIPE_REJECT_REMOTE_CLIENTS` + 当前用户 DACL，进程退出由内核自动回收）；
   - 实例注册表记录 `app_id` / `instance_id` / `display_name` / `pid` / `cwd` / `mode` / `endpoint`，发现时自动探活剔除死进程残留；多实例路由遵循“显式 `--pid`/`--endpoint`/`--instance` → Dev 按 `cwd` 自动匹配 → 单实例直连 → 多实例拒绝盲猜”规则；
   - 协议方法精简为三组：
     - **感知**：`tree`、`capture`（返回 PNG 或落盘；窗口最小化/遮挡时按最近有效非零尺寸回退至 `HeadlessApp` 离屏光栅，防止空图或 OS 休眠阻塞）、`stats`（透出 `FrameStats`、`TextCacheStats`、`RendererInfo`）；
     - **操控与等待**：`act`、`input`、`idle`；
     - **Kaguya 专属 Dev / HMR 能力**：
       - `state`：给 `HostStateStore` 增加只读 `snapshot_entries(prefix~)` 与按 `base_type_tag` 的二进制/JSON 可读解码器，同时整合 `ui_reactive::snapshot_reactive_graph()`，让 Agent 直接检视每个 `ComponentInstancePath` 下的实时 Signal 值与依赖边；
       - `errors`：返回当前 `ErrorOverlay` 与 `ShadowBuildOutcome::BuildFailed` 的精确编译器诊断文本；
       - `hmr_wait` / `hmr_reload`：等待增量编译与子树热替换完成，返回 `body_changed_ids` / `signature_changed_ids` / `swapped`；
       - `rewind`（可选进阶）：复用 `NodeArena::clone_snapshot()` 维护有界环形历史缓冲（如最近 60 帧），支持按帧号回溯语义树与 PNG。
4. **面向 Agent 的低 Token 短命令 CLI（`kaguya ctl`）与自描述 Skill**：
   - 提供 `kaguya ctl` 子命令集：`list`（实例发现 `PID / instance_id / display_name / cwd / mode`）、`use <instance_id|pid>`（将目标绑定到当前 Session）、`snapshot -i`（仅输出可交互控件的紧凑单行树，如 `@e2 [button] "Add" key=todo-add`）、`press @eN --settle`、`fill @eN "测试中文" --ime --settle`、`state --component <Name>`、`errors`、`hmr-wait`、`screenshot <path>`、`skill`（打印与当前版本严格同步的 `SKILL.md`）；
   - Session 级 `@eN` 短引用与目标绑定存于 `.unmbt/kaguya/sessions/`，直接绑定 `NodeArena` 代际 `NodeId` 与 `test_id`，元素消失或实例重启时直接报 stale 拒绝误操作；`--settle` 执行完毕自动输出相对上次快照的紧凑增量 Diff（`-` 消失、`/` 变化、`+` 新增、`=` 上下文），把 PNG 降级为最终视觉验收/排错手段。

#### Phase 4A 硬性验收门禁
- **无头确定性门禁**：同一 `--script` 与 `--strip` 用例在无显示服务器的 CI 环境中连续运行两次，语义树 JSON、断言结果与关键帧长条图 PNG 字节 100% 一致。
- **在线 Dev 闭环门禁**：`kaguya ctl` 跨进程驱动运行中的 `kaguya_dev` 完成 `snapshot -i` → `fill --ime --settle` → `press --settle`（验证 `+ / - / / / =` 增量 Diff 与 stale `@eN` 拒错）→ `state` 检视 Signal → 故意注入语法错误后 `errors` 拿到精确诊断 → 修复保存后 `hmr-wait` 自动恢复。
- **最小化离屏兜底与零泄漏门禁**：窗口最小化状态调用 `capture` 正常输出非空 PNG；Linux ASan/LSan 下完成多轮 IPC 连接、断开与 HMR 压测 **0 UAF、0 字节泄漏**。
- **Release 零泄漏门禁**：检查根模块 Release 产物符号表，确认不含任何 IPC / `dev_automation` / `dev_host_v8` 符号，体积回归为 `0` 额外增幅。

---

### Phase 4B：跨线程唤醒原语与发布版可选 `packages/ui_mcp` 运行时

#### 交付切片
1. **跨线程唤醒原语与高层应用入口（`platform_window` + 根包）**：
   - 在 `packages/platform_window` C 胶水层新增 `NativeWindow::wake()`（Win32 `PostMessage(hwnd, WM_APP + ...)` / Linux `eventfd` 或自管道加入 `pollfd` / macOS `dispatch_async_f`）与主循环外部任务排空钩子，让 GUI 空闲态从固定 33ms 轮询升级为真正的按需唤醒（0% 空闲 CPU）；
   - 严守 **MoonBit GC 线程安全红线**：后台 C I/O 线程仅操作纯 C 字节缓冲区与互斥队列并调用 `kaguya_win_wake`，**绝不触碰任何 MoonBit 堆对象或闭包**；所有 JSON-RPC 解码、Tool 回调执行、`Signal.set` 与 `NodeArena` 访问均在主线程醒来后同步 drain；
   - 提供高层 `@kaguya.run_window(app=..., mcp=...)` 封装，统一窗口初始化、主循环与可选 MCP 挂载。
2. **独立可选包 `packages/ui_mcp`（Pay-for-what-you-use + 双端隔离）**：
   - 遵循 `ui_protocol` 同款目标隔离：纯 MoonBit 契约层（Tool/Resource 注册表、Schema 构建器、JSON-RPC 2.0 编解码）在 `native` / `js` / `wasm` 全目标零告警通过；OS 本机 IPC 与 `--mcp-stdio` 代理隔离在 Native 实现中；
   - **单二进制双角色架构与多实例路由**：发布版应用同一个可执行文件同时承担两种角色：
     - 正常启动：运行桌面 GUI 本体，按 `(app_id, pid)` 监听本机受限 IPC 端点，并在 `.unmbt/kaguya/registry/` 登记元数据；支持运行期调用 `mcp.set_instance_id(...)` / `mcp.set_display_name(...)`（适配先开窗口、后扫码登录的多账号桌面应用）；
     - `my_app --mcp-stdio`：以极薄代理模式启动（不创建窗口、不初始化 GPU、零 `stdout` 污染），通过本机 IPC 桥接外部 MCP 客户端（Claude / Cursor / OpenCode 等）与运行中的 GUI 实例；支持三种连接策略：① 仅连已运行实例；② 未运行时自动拉起 GUI；③ `--mcp-stdio --headless` 直接在当前进程运行无头 `HeadlessApp`；
     - **多开/多账号确定性消歧**：静态多账号可通过 `--instance <id>` 精确绑定目标实例；未指定 `--instance` 且检测到多个活体实例时，薄代理严禁盲连第一个实例，而是自动暴露内置元工具 `kaguya_list_instances` / `kaguya_select_instance`，未选定前调用业务 Tool 返回结构化 `AMBIGUOUS_INSTANCE` 错误与候选列表。
   - **两层能力模型与 `Signal` 双向协同**：
     - **Tier 1（业务领域 Tools & Resources，发布版默认推荐）**：开发者在 `main.mbt` 显式注册语义 Tool 与只读 Resource，回调在主线程直接读写 `Signal[T]` 驱动 $O(\Delta)$ 局部刷新与弹簧动画；结合 `ui_reactive` `Effect` 自动向已连接 Agent 推送 `notifications/resources/updated`，实现人机双向实时协同；
     - **Tier 2（通用 UI 操控 Tools，发布版默认关闭）**：复用 `AutomationDispatcher` 暴露 `ui_snapshot` / `ui_act` / `ui_input` / `ui_screenshot`，默认 `UiToolMode::Off`，仅在开发者显式开启 `ReadOnly` 或 `Full`（建议配合应用内用户确认开关）后可用。
   - **Dev 模式双端对称与安全护栏**：
     - 在 `kaguya dev` 模式下，Guest（V8 JS）中注册的 Tier 1 业务 Tool 通过 V8 桥接转发至 Host 侧统一 MCP/IPC Server，并与 `dev_hmr_status` / `dev_errors` / `dev_state` 合并暴露，保持同一份应用源码在 Dev 与 Release 下行为一致；
     - 本机 IPC 严格限定当前用户权限（POSIX `0700`/`0600`，Windows `PIPE_REJECT_REMOTE_CLIENTS` + 用户 DACL），严禁监听 `0.0.0.0`；若未来可选开启本地 `Streamable HTTP`（仅 `127.0.0.1`），必须强制校验 `Origin` 头与每次启动随机生成的 Bearer Token。

#### Phase 4B 硬性验收门禁
- **按需链接与零 V8 门禁**：未 `import` `@ui_mcp` 的 Release 应用经 DCE 后体积增量为 `0` 字节；引入 `@ui_mcp` 的 Release 应用符号表中 `0` 个 `unmbt/v8` / `dev_host_v8` 符号；根模块 `moon check --deny-warn --target all` 全绿。
- **单二进制双角色、多账号消歧与多 Agent 并发门禁**：启动两个同应用 GUI 实例（分别设置不同 `instance_id` / `display_name`）并验证：① 带 `--instance` 的代理精准路由不串台；② 未带 `--instance` 的代理不盲猜并正确返回 `AMBIGUOUS_INSTANCE` 与 `kaguya_list_instances` / `kaguya_select_instance` 动态切换；③ 双 Agent 并发连同一个活体 GUI 窗口不重复弹窗、任一代理断开或被杀掉不影响 GUI 进程存活，且 GUI 侧手动操作 `Signal` 能通过 `notifications/resources/updated` 实时推送至代理。
- **默认安全与线程/内存门禁**：未显式调用 `enable_ui_tools(...)` 时，Tier 2 通用 UI Tools 在 `tools/list` 中完全不可见；空闲等待状态下主线程 CPU 占用趋近 `0%`；Linux ASan/LSan 下并发高频 MCP 请求与断开压测 **0 UAF、0 字节泄漏**。

---

## Phase 5：桌面应用生产组件套件（离流浮层、响应式 Theme 与核心交互组件库，ADR-009）

### 交付切片
1. **离流定位与全局 Z-Layer 叠放（`ui_protocol` + `engine_core` + `ui_dsl`）**：
   - `PositionMode::{Relative, Absolute, Fixed}`、`inset(top/right/bottom/left)`、`z_index`、`KEY_SPACE`、`Transform2D::translate` 与 9 个桌面语义角色（`RadioButton`、`RadioGroup`、`Slider`、`ProgressBar`、`Tab`、`TabList`、`ComboBox`、`Menu`、`MenuItem`）；
   - `layout.mbt` 离流隔离与视口固定锚定、`raster.mbt` 零开销常规路径 + 延迟 `z_index > 0` 稳定升序绘制、`hittest.mbt` 严格逆序高层拦截与溢出下拉菜单命中、`ui_dsl::overlay(...)` 原语。
2. **$O(\Delta)$ 响应式主题系统（`packages/ui_dsl/theme.mbt`）**：
   - `ThemeMode`、`ThemeTokens::light()` / `ThemeTokens::dark()`、`provide_theme` / `use_theme` / `use_theme_peek`、`bind_visual_style` / `bind_text_style` / `bind_layout_style` / `bind_transform`，以及 `show`/`for_each` 动态分支 Context 透传。
3. **双端纯 MoonBit 核心桌面组件库（`packages/ui_widgets`）与 Showcase 示例**：
   - `card`、`badge`、`divider`、`checkbox`、`switch_toggle`（120Hz 物理弹簧）、`radio_group`、`slider`、`progress_bar`、`tabs`、`accordion`、`select`（`Absolute` `z=200` 浮层）、`modal`（`Fixed` `z=500` 遮罩弹窗），以及 `button`/`text_input`/`text_area` 主题响应式升级；
   - `packages/demo_apps/showcase.mbt` 与 `cmd/kaguya_headless --demo showcase`。

### 硬性验收门禁
- **主题零重排门禁**：Light ↔ Dark 切换期间 `HeadlessApp::stats().nodes_laid_out == 0` 且 `paint_nodes > 0`。
- **浮层绘制与命中拦截门禁**：`z_index=200` 溢出下拉菜单与 `z_index=500` 模态遮罩在绘制顺序与点击命中上 100% 优先于底层兄弟节点，打开模态后底层按钮点击计数绝不增加。
- **全目标与自动化闭环门禁**：全套组件在 Native / JS / Wasm-GC 全目标 0 警告通过，并经 `AutomationDispatcher` 完成 `Press`/`SetValue`/`Expand`/`Collapse` + 弹簧 `idle()` 端到端回归。

---

## Phase 5.5：全组件 120Hz 动效、主题色渐变与指针捕获拖拽

### 交付切片
1. **指针捕获与拖拽基础设施（`engine_core` + `platform_window`）**：
   - `NodeArena::captured_slot` + `HeadlessApp::pointer_down/move/up` 指针捕获路由，配合 Win32 `SetCapture`/`ReleaseCapture`，确保拖拽滑块时鼠标移出控件纵向边界甚至移出窗口边界仍流畅跟手；
   - 修复 `window.mbt` 中 `PointerDown` 误触发重复 `Click` 导致拖拽中断的问题。
2. **渲染线程 120Hz 动效轨道补齐（`engine_core/animation.mbt` + `arena.mbt`）**：
   - 新增 `ANIM_PROP_BORDER_R/G/B/A`（边框色渐变）、`ANIM_PROP_TEXT_R/G/B/A`（文本色纯绘制渐变，0 重排、0 文本重塑）与 `ANIM_PROP_WIDTH/HEIGHT`（显式 `Size::Px` 尺寸插值）；
   - 在 `ui_dsl` 提供 `theme_transition()` 与 `animate_enter(...)`，为全套内置组件开启主题色平滑渐变、滑块拖拽即时跟随/点击弹簧过渡、进度条平滑伸缩，以及 `select`/`modal`/`accordion`/`tabs` 120Hz 进场动画。
3. **OS 主题跟随与可运行桌面 Showcase（`platform_window` + `cmd/showcase_window`）**：
   - `system_prefers_dark_theme()`（Windows 注册表 / Linux GTK & KDE 配置）+ Win32 `WM_SETTINGCHANGE("ImmersiveColorSet")` 实时事件 `WindowEvent::ThemeChanged` + Win32 DWM 深色标题栏 `set_dark_titlebar`；
   - `ThemePreference::{System, Light, Dark}` + 完整桌面交互窗口 `cmd/showcase_window`。

---

## Phase 6：可选矢量图标/动画生态（SVG / Iconify / `line-md` / Lottie）与自绘 `canvas`

### Phase 6A：可选 `packages/ui_svg`（Iconify 20w+ 图标 & `line-md` 动态 SVG）
1. **纯 MoonBit SVG 矢量子集与抗锯齿光栅器**：
   - 支持 Iconify 生态通用 SVG 语法（`viewBox`、`<path d>` 含三次/二次贝塞尔与椭圆弧、`<circle>`/`<rect>`/`<line>`/`<polyline>`/`<polygon>`/`<ellipse>`、`<g transform>`、`fill`/`stroke`/`stroke-width`/`stroke-linecap`/`stroke-linejoin`/`opacity`）；
   - 原生支持 `currentColor` 自动绑定 `ui_dsl::use_theme()`，随浅/深色主题零重排变色；静态图标按 `(svg_hash, size, color)` 缓存至现有 GPU RGBA8 图集。
2. **`line-md` 动态 SVG 渲染线程动画引擎**：
   - 支持弧长参数化路径切片与 **`stroke-dasharray` / `stroke-dashoffset`** 描边绘制动画；
   - 解析 SMIL `<animate>` / `<animateTransform>` / `<set>`（`begin`、`dur`、`values`/`from`/`to`、`fill="freeze"`、`repeatCount`、`calcMode`/`keySplines`），直接在引擎 120Hz 渲染线程虚拟时钟推进，保持 **动画期间 0 JS 回调** 与 Headless `--strip` 确定性回归。

### Phase 6B：可选 `packages/ui_lottie` 与自定义矢量 `canvas`
1. **可选 `packages/ui_lottie`**：复用 `ui_svg` 的 2D 矢量路径、Trim Path、贝塞尔关键帧与渲染线程时间轴内核，提供零外部 C 依赖的 Lottie JSON 动画播放控件（播放/暂停/循环/倍速/进度 Signal 绑定）。
2. **自定义矢量自绘 `canvas(...)`**：开放 `NodeKind::Custom` 的声明式矢量绘制原语，支撑业务自定义图表、曲线、波形与复杂交互可视化组件；未使用 `@ui_svg` / `@ui_lottie` 时 Release 产物保持 **0 字节体积增量**。

---

## Phase 7–9：引擎硬化、三端渲染能效、零噪音 DX 与 AI-Native 演进（ADR-011 ~ ADR-013）

> 完整源码审计定位、跨框架取舍矩阵与设计细则见 [Phase 7–9 架构审计与演进规划](phase7-evolution-and-hardening.md)。

### Phase 7A：引擎边界硬化、协议/引用安全与 Dev 诊断默认接线
1. **`ui_dsl::for_each` 与全量 Context 透传**：引入基于稳定业务键的 HMR 实例路径（兼容现有 `K : Eq + Hash` 约束）、过滤已删键后的 LIS 最小重排、`ui_reactive` 全量 `Context` 快照透传（覆盖 `show` / `for_each` / `overlay`），以及 `Selector[K]` / `for_each_reactive`。
2. **`V8Buffer` 大载荷与跨块事务刷写**：严守红线 #2 单源纯 MoonBit `CommandWriter`，拆分 `__host_flush_chunk` / `__host_commit` 保障跨块事务原子性，补齐单条超大命令载荷与 `> 16 KiB` 反向大事件的句柄按需拉取。
3. **`AutomationSession` 安全与隐私硬化**：会话级单调递增 `@eN` + `(NodeId, Generation)` 双向表 + 墓碑集永不复用（杜绝插删控件后的移位误点）、2 空格语义树层级缩进，以及 `text_input(secret=true)` 快照/JSON/日志 `[redacted]` 脱敏。
4. **CPU/GPU 双图集 LRU 与平台/休眠收口**：CPU `glyph_cache` 与 GPU R8/RGBA8 图集升级为双代/分架 LRU 淘汰；补齐 Linux X11 跨进程剪贴板与 XIM 候选框同步；根 `moon.mod` 默认目标调整为 `"native"`；在 Dev/Headless 默认开启已实现的 `ReactiveDiagnostic` 护栏接线；将 `run_loop` 无动画空闲升级为无限阻塞等待并将 `kaguya_dev` 改造成 OS 文件监视事件唤醒。

### Phase 7B：现代文本塑形、GPU 局部重绘、百万行列表与免 C 工具链 Dev Host
1. **现代文本塑形与彩色 Emoji**：纯 ASCII 零分配快速宽度路径 + Windows 动态加载 DirectWrite（含彩色 Emoji）+ Linux `dlopen` HarfBuzz+FreeType，彩色 Emoji 复用现有预乘 `u_rgba_atlas`。
2. **GPU 交换链脏矩形局部重绘与解析解弹簧**：交换链 4 帧历史脏矩形追踪（最多 8 个不相交 Scissor 裁剪框）；以阻尼谐振子闭合解析解替换固定步长 RK4 数值积分。
3. **百万行动态虚拟列表与预编译 Dev Host**：`scroll_y` 升级 `Double` + 动态行高锚点稳定 + `scroll_view` 离屏测量延迟；发布各平台预编译 `kaguya-dev-host` 二进制，消除本地 MSVC/C 工具链启动门槛。

### Phase 7C：macOS 原生后端（与 Windows/Linux 主线解耦）
1. 延续零外部重 SDK 与零 `cc-link-flags` 路线，单文件纯 C `packages/platform_window/macos_backend.c`（动态 `dlopen` + 严格类型化 `objc_msgSend`）封装 `NSWindow`、`CAMetalLayer`（1:1 复刻 D3D11 5 原语 Uber-Quad MSL + 离屏 `MTLTexture` 像素回读）、CoreText 文本塑形与彩色 Emoji、`NSTextInputClient` IME、`NSPasteboard` 剪贴板、深色标题栏与 `objc_autoreleasePoolPush/Pop` 内存护栏，并配套 `.github/workflows/macos_debug.yml` 在 GitHub Actions `macos-15`（Apple Silicon `arm64` + 虚拟化 Metal GPU）进行 ASan、PNG Artifact 回传与按需 `tmate` 交互调试。

### Phase 8：零噪音 DX、因果追踪与可选桌面外壳/原生无障碍桥（ADR-011 / ADR-013）
1. **消除 `Some(...)` 样板**：将声明式可选参数逐步迁移为 MoonBit 原生 `param? : T`，并新增可组合可覆盖的 `Style::of([...])` / `.merge([...])` 样式包（Run-once 静态折叠，动态细粒度绑定）。
2. **零样板 HMR 状态与调试增强**：全面使用 `#derive(ToJson, FromJson)` 与编译器 Trait 分派的统一持久化入口；新增 `--trace` 源码行号级因果提交日志、Inspector 实时微调导出 `.mbt` 代码与 `--preview <pkg>:<fn>` 单组件隔离预览。
3. **可选桌面外壳与原生无障碍提供者**：提供独立可选包 `packages/platform_shell`（菜单/托盘/文件对话框/通知/全局快捷键/签名更新器，未导入 Release 增量 `0B`）与可选 `accesskit_c` 原生无障碍提供者桥接。

### Phase 9：AI-Native 开发与操控双闭环正式版（ADR-012 / ADR-013）
1. **Build Loop**：升级 Kaguya 专属根 `AGENTS.md`、与 `kaguya_ctl skill` 同源的 `skills/kaguya/SKILL.md` 及 CI `check_docs_sync` 代码块编译门禁；基于统一 `DevAutomationServer` 暴露 Dev MCP Server（`dev_get_diagnostics` / `dev_audit_layout` / `dev_trace_reactivity` / `dev_capture_strip` / `dev_export_wbtest`）与 `HeadlessApp` 假桌面副作用桩。
2. **Operate Loop 与可选混合 WebView**：`ui_mcp` 新增绑定 `ReactiveScope` 的 `use_mcp_tool` / `use_mcp_resource` 自动注册注销与 `notifications/tools/list_changed`、`virtual_list` 屏外检索与窗口化元数据、`ui_act` Post-Settle Live Region & `pending_tasks` 回执、高危两阶段 `confirm_token` 与 `local_ipc` CSPRNG 分级会话令牌；按需提供懒加载可选包 `packages/ui_webview`（未导入 Release 增量 `0B`）。

---

## 通用提交与 CI 门禁命令

```bash
# 1. 格式与接口校验
moon fmt --check
moon info

# 2. 根模块全目标零警告检查（验证双端纯包零平台污染）
moon check --deny-warn --target all

# 3. 根模块单元测试与 Headless 回归（Native + JS）
moon test --target native -v
moon test --target js -v

# 4. 独立 V8 Dev 宿主子模块检查与 HMR 压测（仅 Native）
cd packages/dev_host_v8
moon check --deny-warn --target native .
moon test --target native -v .
```
