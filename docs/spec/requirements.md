# 项目定位、硬边界与需求规格矩阵（`REQ-KGY-*`）

## 1. 项目定位

**Kaguya（`unmbt/kaguya`）** 是面向 **MoonBit** 的高性能声明式跨平台 GUI 框架。它通过“**Dev 态 `mbt-v8` 组件级热重载 + Release 态纯原生 AOT 零开销静态链接**”的双模式架构，将 Web 级别的即时开发反馈与原生桌面引擎的 120Hz 渲染性能合二为一。

## 2. 显式 Non-Goals（明确不做的事项）

为防止架构发散与战线失控，以下方向明确划出核心框架范围（`Rejected` / `Deferred`）：

| 编号 | Non-Goal | 排除理由 |
| :--- | :--- | :--- |
| **NG-01** | 在 Release 产物中打包 V8 或 JS 引擎 | 违背 Release 原生零开销与小体积原则；`unmbt/v8` 仅限 `dev_host_v8` 开发期使用 |
| **NG-02** | 强制引入专有模板方言 / SFC 编译器 | 破坏官方 MoonBit LSP 与 AI 友好度；核心永远以 100% 合法 `.mbt` 为一等公民（可选 `.mui` 前端仅作为远期外部扩展） |
| **NG-03** | 全树虚拟 DOM（VDOM）与每帧组件函数重跑 | 违背 Run-once + 细粒度 Signal 的 $O(\Delta)$ 更新原则 |
| **NG-04** | 在 JS/Signal 线程每帧回调驱动动画 | 导致跨 V8 边界抖动与掉帧；所有动画插值必须在 `engine_core` 渲染线程轨道完成 |
| **NG-05** | 兼容完整 Web DOM / CSS 全集（如浮动、表格布局、CSS 级联选择器） | 极大拖累布局复杂度与包体；Kaguya 聚焦现代应用的 Flexbox/Grid + 显式样式 Token |
| **NG-06** | Phase 1 阶段同时支持移动端（iOS/Android）与浏览器 Web 渲染 | 前期聚焦桌面三平台（macOS / Linux / Windows）+ Headless 闭环，移动端留待 Phase 3 后评估 |

---

## 3. 全量需求规格与验收追踪表（`REQ-KGY-*`）

### 3.1 架构与双模式隔离（`REQ-KGY-ARCH-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-ARCH-01` | Phase 0 | 建立五层包单向依赖拓扑（`ui_reactive` / `ui_protocol` / `ui_dsl` / `ui_widgets` / `engine_core` / `dev_host_v8`） | `moon check --target native` 与双端包 `moon check --target js` 均 0 warning 通过 | `Implemented` | `moon check --deny-warn --target all` + 独立工作区 `packages/dev_host_v8` 零告警通过 |
| `REQ-KGY-ARCH-02` | Phase 1 | Release 模式静态链接 `bridge_native.mbt`，完全剔除 `dev_host_v8` 与 `unmbt/v8` | `nm` / 链接清单验证 Release 二进制不含任何 V8 符号 | `Implemented` | `moon build --release --target native cmd/main` 产物 266 KiB，二进制符号扫描确认零 V8 符号 |
| `REQ-KGY-ARCH-03` | Phase 1 | 同一份示例 App 代码不改一行源码即可分别通过 Release（Native）与 Dev（JS + V8）运行 | Headless 树快照在双模式下 100% 一致 | `Implemented` | `packages/demo_apps`（Counter & Todo）在 Native Direct 与 V8 15.9 JS 下 `dump_tree()` 与 PNG 字节 100% 一致 |

### 3.2 细粒度响应式系统（`REQ-KGY-REACT-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-REACT-01` | Phase 1 | 实现 Run-once `Signal[T]`、`Memo[T]`、`Effect` 与 `ReactiveScope`（ADR-006 升级：动态分支清理 + Effect 单轮清理 + `untracked` + `Context[T]`） | 变更 `Signal` 仅重跑直接依赖 `Effect`，父组件函数执行计数严格为 `1`；条件分支切换即时清理旧依赖 | `Implemented` | `packages/ui_reactive/reactive_test.mbt` 8/8 通过（含动态分支清理、Effect 轮次清理与 `Context[T]` 遮蔽恢复） |
| `REQ-KGY-REACT-02` | Phase 1 | 实现无 Glitch Push-Pull 懒求值调度器（Batch Scheduler） | 深层串联钻石 `a -> m1 -> m2` + `a -> parity` 严格 0 Glitch、未读 `Memo` 0 空算、结构 `Eq` 截断无变化传播 | `Implemented` | `packages/ui_reactive/reactive_test.mbt` 深层串联钻石、懒求值与 `Eq` 截断单测通过 |
| `REQ-KGY-REACT-03` | Phase 1 | 抽象 `store_native.mbt` 与 `store_js.mbt` 状态存储层 | Native 直接内存 `Ref[T]`；JS 通过 `(InstancePath, SlotKey, TypeTag)` 桥接 Host State Store | `Implemented` | `store_native.mbt` / `store_js.mbt` / `store_wasm.mbt` + `state_store.mbt` 双端单测与 V8 集成测试通过 |
| `REQ-KGY-REACT-04` | Phase 3 | 实现 Dev/Headless 响应式运行期诊断护栏（组件顶层 Untracked Read 告警、已销毁 `Memo` 读取检测与 Batch `MAX_FLUSH_PASSES = 32` 环路熔断） | 误用单测 100% 触发诊断告警或环路中断且不卡死宿主；Release 零额外开销 | `Implemented` | `packages/ui_reactive/reactive.mbt`（`ReactiveDiagnostic`、`MAX_FLUSH_PASSES = 32`、`effect_run_count()`、`Memo::is_disposed()`）与 `reactive_test.mbt` 9/9 全绿（覆盖 UntrackedRead、DisposedMemoRead、EffectCycleDetected 熔断与 `untracked()`/`peek()` 零误报） |

### 3.3 单源二进制协议与 `V8Buffer` 桥接（`REQ-KGY-PROTO-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-PROTO-01` | Phase 0 | 在 `ui_protocol` 定义单源二进制 Command Buffer 编解码器与 Opcode 集合 | 覆盖所有指令的 Encode/Decode 往返单测与 fuzz/边界溢出测试通过 | `Implemented` | `packages/ui_protocol/codec_test.mbt` 7/7 通过 + `packages/dev_host_v8/v8_bridge_test.mbt` 1,000 条指令单次 `V8Buffer` Flush 通过 |
| `REQ-KGY-PROTO-02` | Phase 1 | 通过 `mbt-v8` `Isolate::new_buffer` + `attach_global("__UI_CMD_BUF__")` 实现帧末单次 `__host_flush(len)` | 挂载 1,000 个节点仅触发 `1` 次（或分段上限内最少次数）FFI Flush，无 JSON 序列化 | `Implemented` | `ui_protocol/bridge.mbt` 自动分段冲刷 + `v8_bridge_test.mbt` 单次 Flush 1,000 指令通过 |
| `REQ-KGY-PROTO-03` | Phase 1 | 实现 Host → Guest 事件反向派发 `__kaguya_dispatch` + `perform_microtask_checkpoint()` | 点击/键盘事件可端到端驱动 Signal 更新并在同帧内 Flush 回引擎 | `Implemented` | `__kaguya_dispatch` + `__UI_EVT_BUF__` + `perform_microtask_checkpoint` 驱动 Counter/Todo 点击与输入端到端通过 |

### 3.4 组件级 HMR 与防泄漏（`REQ-KGY-HMR-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-HMR-01` | Phase 1 | 实现 Native 宿主 `HostStateStore`，支持基础类型直存、可序列化结构保留与 `TypeTag` 不兼容安全重置 | 热重载修改组件文本/样式后 `count` 值完整保留；修改类型后安全回退不崩溃 | `Implemented` | `packages/dev_host_v8/state_store.mbt` + `v8_bridge_test.mbt` 验证 `count=7` 保留与 `TypeTag` 错配安全重置告警 |
| `REQ-KGY-HMR-02` | Phase 1 | 实现基于 `(ComponentId, BodyHash)` 的局部子树热替换（Subtree Swap） | 仅变更子组件时，父组件与未变兄弟节点 `NodeId`、焦点与滚动偏移 100% 保持不变 | `Implemented` | `DevHostRuntime::apply_hmr_esm` + `ui_dsl::hot_swap_component` 验证兄弟 `NodeId`、滚动偏移与焦点 100% 保留 |
| `REQ-KGY-HMR-03` | Phase 1 | 实现热更新错误边界与宿主 Error Overlay | 编译失败或 Guest 抛出 `V8Error::RuntimeError` 时旧 UI 完好回滚并展示 Overlay，宿主零崩溃 | `Implemented` | `v8_bridge_test.mbt` 注入语法错误与运行时异常均原子回滚、渲染 Error Overlay 并在修复后自动清除 |
| `REQ-KGY-HMR-04` | Phase 1 | 实现 `persist_modules=false` + 基于重载次数/堆占用的静默 Context 轮转 | 连续 200 次 HMR 压测后 `used_heap_size` 稳定在阈值内且原生 ASan/LSan 0 泄漏 | `Implemented` | `v8_bridge_test.mbt` 200 次连续 HMR 跨越 4 轮静默 Context 轮转通过，Linux Fedora 44 真机 `MOONBIT_ALLOCATOR=system` + `ASAN_OPTIONS=detect_leaks=1` 实测根模块 38/38 + `dev_host_v8` 6/6 全绿且 **0 UAF、0 bytes leaked** |
| `REQ-KGY-HMR-05` | Phase 3 | 实现 HMR Epoch 围栏（丢弃过期 epoch 滞后回调/命令）、`HostStateStore` 废弃槽位 GC（`last_epoch + 2 < current_epoch`）与完整 `TransientSnapshot`（含 `TextInput` 光标/选区/IME 组合态） | 注入滞后旧 epoch 回调被安全丢弃；重命名/删除 Signal 后孤儿槽位自动回收；热替换后焦点/滚动/光标/选区 100% 还原 | `Implemented` | `packages/dev_host_v8/state_store.mbt`（`prune_stale_slots` / `prune_stale_for_prefix` + 初始值变更诊断区分）、`v8_bridge.mbt`（`hmr_epoch` / `guard_epoch` / `__host_flush` epoch 校验与 Context 轮转 `TransientSnapshot`）、`packages/hmr_injector/injector.mbt` + `packages/ui_reactive/reactive.mbt`（信号级 `use_signal` `init_hash` 初始值感知热重置）及 `engine_core` `TransientSnapshot` 全部验收通过 |
| `REQ-KGY-HMR-06` | Phase 3 | 实现信号级 `use_signal(expr)` 初始值表达式变化感知：Dev 注入器为 `expr` 生成归一化源码指纹并纳入槽位匹配，仅当某 `use_signal` 初始值表达式被改动时重置该信号，改 UI/样式/事件回调及其他未改初始值信号仍完整保留状态 | 仅改文案/样式/点击回调时旧状态 100% 保留；将 `use_signal(0)` 改为 `use_signal(2)` 保存后仅该信号立刻更新为 `2`，同组件其他信号与兄弟节点不受影响，旧槽位由 Epoch GC 回收 | `Implemented` | `packages/hmr_injector/injector.mbt`（`hash_normalized_tokens` 注入 `init_hash`）+ `packages/ui_reactive/reactive.mbt`（`use_signal_retained` / `use_signal_json` `init_hash` 槽位匹配）+ `packages/dev_host_v8/state_store.mbt` 联动 Epoch GC，已通过 `injector_test.mbt`、`reactive_test.mbt` 与 `v8_bridge_test.mbt` 回归验收 |

### 3.5 纯 MoonBit 语法与 Dev HMR 注入器（`REQ-KGY-SYNTAX-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-SYNTAX-01` | Phase 1 | 提供纯 MoonBit 声明式原语（`column`/`row`/`text`/`text_dyn`/`show`/`for_each`/`button`）与 MVP 显式 `component(...)` | Counter / Todo 示例 100% 合法 `.mbt` 可直接 `moon check` | `Implemented` | `packages/ui_dsl`、`packages/ui_widgets`（含 `text_input`）与 `packages/demo_apps` 全目标 0 告警通过 |
| `REQ-KGY-SYNTAX-02` | Phase 2 | 实现纯 MoonBit Dev-only 轻量 HMR 源码注入器（识别 `/// @component` 与 `use_signal`，生成 `BodyHash` + `SignatureHash` 与带参间接槽），并打通一条命令保存 `.mbt` 自动注入 + 增量编 JS + V8 细粒度局部热替换 | 注入前后原文件行数 100% 相等；改函数体时带参组件保留原有 Props、状态与兄弟 `NodeId`，改签名时自动冒泡；Release 构建不经过注入器 | `Implemented` | `packages/hmr_injector` + `packages/dev_host_v8`（`ShadowHmrProject` + `apply_compiled_mbt_hmr`）+ `cmd/hmr_demo` + 一键脚本 `scripts/kaguya_dev.mbtx` 已在 Windows（D3D11 + V8 15.9）与 Linux（GLX OpenGL 3.3 + V8 15.9 + ASan/LSan 0 泄漏）双平台端到端实测通过；`v8_bridge_test.mbt` 7/7 全绿 |

### 3.6 保留式引擎、排版与动画（`REQ-KGY-ENGINE-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-ENGINE-01` | Phase 1 | 实现 SoA 扁平 `NodeArena`（代际 `NodeId` + `free_list`）与 `Dirty Bitmask` 剪枝遍历 | 修改叶子文本节点时，干净兄弟子树遍历访问次数为 `0` | `Implemented` | `packages/engine_core/engine_test.mbt` 6/6 通过，含脏子树剪枝、槽位代际复用与快照回滚 |
| `REQ-KGY-ENGINE-02` | Phase 1 | 实现 Phase 1 基础 Flexbox 布局 + 简单 2D 渲染（矩形、圆角、基础文本） | Counter / 表单 Demo 在桌面窗口与 Headless PNG 渲染一致 | `Implemented` | `engine_core/layout.mbt` Flexbox + `raster.mbt` DisplayList/SDF 圆角/边框/位图字体光栅与 PNG 导出已闭环（原生交互窗口壳子后续增量接入） |
| `REQ-KGY-ENGINE-03` | Phase 2 | 完整 Flexbox/Grid 布局 + 两级文本排版缓存（Shaping / Line-Break 分离）、CJK/Emoji/BiDi 与原生 IME | Shaping 与 Line-Break 缓存分离，支持 CJK/Emoji/双向文本与原生输入法候选框定位 | `Implemented` | `engine_core/layout.mbt`（Flex wrap/shrink/margin/min-max/align_self + 2D CSS Grid `Px`/`Auto`/`Fr` 与 span）、`engine_core/text.mbt`（Tier-1 Shaping + Tier-2 LineBreak + CJK/Emoji/BiDi + IME）与 `platform_window` Win32 IMM32 单测全通过 |
| `REQ-KGY-ENGINE-03b` | Phase 2 / 2.5 | 原生字形光栅化（Windows GDI ClearType · Linux FreeType2+Fontconfig · macOS Core Text）、**GPU 2D 加速管线与 R8 GPU Glyph Atlas（含自动硬件 API 探测、CPU 软光栅无缝回退与框架直出 GPU 回读 PNG）** | 桌面平台均支持高清抗锯齿矢量中英文字体、单次实例化 GPU 绘制、自动检测 GPU API 并在不可用/设备丢失时自动回退至 CPU 软光栅，且 GPU 与 CPU 像素级一致 | `In Progress` | **Windows 与 Linux 双平台 GPU 2D + GPU Glyph Atlas + 自动 CPU 回退 + GPU 回读 PNG 已全部实机落地**：`engine_core/gpu_batch.mbt`（纯 MoonBit 跨目标 `GpuSceneCompiler` + R8 Glyph Atlas + 80B 实例化 `GpuQuad`）；`platform_window/gpu_backend.c` 零额外 `-devel`/SDK 链接依赖探测链——**Windows**（D3D11 → OpenGL 3.3 Core → GDI CPU）与 **Linux**（GLX OpenGL 3.3 Core → EGL GLES 3.0 → X11 CPU）；`NativeWindow::capture_framebuffer()` / `capture_png_bytes()`（D3D11 Staging / OpenGL `glReadPixels` / CPU 回读）在 RTX 4070 SUPER 与 Fedora 44 真机实测 **GPU vs CPU 像素差异 `0 / 655,200`（`max_channel_delta <= 1`）**；macOS（Cocoa/Core Text/Metal）待有真机后按需补齐 |
| `REQ-KGY-ENGINE-04` | Phase 2 | 实现渲染线程 120Hz 物理弹簧/补间动画轨道（速度保留可打断 + 静止休眠） | 虚拟时钟推进 60 帧动画期间 JS 回调次数严格为 `0`，稳态帧 0 堆分配 | `Implemented` | `packages/engine_core/animation.mbt`（SoA `AnimationTrackArena` + RK4 弹簧 + Tween）与 `engine_test.mbt` 8/8 通过（0 回调、速度保留打断、自动休眠与槽位 0 扩容） |
| `REQ-KGY-ENGINE-05` | Phase 3 | 补齐虚拟列表（`virtual_list`）、富文本/多行输入框、无障碍（A11y）树与 Dev Inspector | 100,000 行虚拟列表滚动保持 120fps 且仅挂载可视区节点 | `Implemented` | **全部 4 项组件生态与开发者工具已闭环落地**（Native 64/64、JS 59/59、Wasm-GC 59/59 全绿）：① `virtual_list` 实测 100,000 行全程 `< 80` 挂载节点；② `ui_widgets/text_edit.mbt` + `ui_protocol` `SetTextSelection` / 剪贴板钩子 + `platform_window` Win32 原生 Unicode 剪贴板 + 引擎选区高亮/光标渲染与光标处 IME 锚定，支持单/多行编辑（`text_input` / `text_area`）、选区、词跳转、复制/剪切/粘贴与撤销/重做栈；③ `engine_core/inspector.mbt` + `ui_reactive/inspector.mbt` 实现节点拾取、四层盒模型叠加层、脏位热力图衰减、Signal→Memo→Effect 依赖图快照/DOT 导出、HUD 浮层与窗口 `F12`/`Alt+Click` 快捷键；④ `ui_protocol` `SetSemantics`/`A11yRole`/`A11yAction` + `engine_core/a11y.mbt`（语义树综合、`Group` 透明展平、`HIDDEN` 剪枝、增量 Diff `A11yTreeUpdate`、AccessKit JSON 导出、Live Region 播报、辅助技术动作派发与 `Tab`/`Shift+Tab` 焦点遍历）+ `platform_window/a11y_bridge.c`（Windows 动态加载 `uiautomationcore.dll` / `NotifyWinEvent` 与 Linux AT-SPI 桥接） |
| `REQ-KGY-ENGINE-06` | Phase 3 | 引擎 $O(\Delta)$ 性能与渲染精度硬化：透明 `NodeKind::Group`、`FLAG_TIGHT` 紧约束重排边界、帧末 `retired` 延迟回收、原生 `inter_state`（Hover/Press/Focus 零 V8 往返）、`catch_up` 时钟对齐防空闲 `dt` 跳变、解析高斯外阴影（`erf`）与 HiDPI 双边界像素对齐、`0x0` 最小化保护 | 3,000 行改单行文本满足 `bindings_run == 1`、`texts_shaped == 1`、`nodes_laid_out <= 4`；空闲 5 秒后启动弹簧首帧无跳变；窗口最小化 `0x0` 零崩溃；`HeadlessApp::settle()` 正常收敛 | `Implemented` | **全部核心与渲染精度硬化已落地并通过 51/51 根仓回归测试**：透明 `NodeKind::Group`（含 `ui_dsl::group` 与 `show` 零盒模型升级）、`NODE_FLAG_TIGHT` 紧约束重排边界（3,000 行/6,001 节点单点改文本实测 `nodes_laid_out == 2`、`texts_shaped == 1`、`visited_nodes == 3`）、帧末 `retire_node`/`flush_retired` 延迟回收、原生 `inter_state`（0 回调悬停/按下）、`catch_up_clock`/`advance_to`/`settle()`/`Transition::spring_duration`、`0x0` 最小化保护（引擎与 GPU 后端双层拦截）、单 Pass 解析高斯外阴影（`erf_approx` + 4-slice `erf` 积分，CPU/GLSL/HLSL 同源）、HiDPI 双边界像素对齐（`snap_rect_to_physical` 零缝隙验证）、统一预乘 Alpha（`ONE, ONE_MINUS_SRC_ALPHA`）与 `ImageRGBA` 双端图元（含懒分配 RGBA8 GPU 图集与稳态 0 上传） |

### 3.7 Headless 确定性测试底座（`REQ-KGY-TEST-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-TEST-01` | Phase 0 | 实现无窗口 `HeadlessApp`、虚拟时钟 `advance(ms)`、节点树 Dump 与脚本输入注入 | 在无图形界面的 CI 容器中完整执行点击、输入与布局断言 | `Implemented` | `packages/engine_core/engine_test.mbt` + `kaguya_test.mbt` 点击/输入/布局/双路由测试全部通过 |
| `REQ-KGY-TEST-02` | Phase 1 | 实现离屏软件光栅 PNG 导出与像素差异比对工具 | 关键组件与动画中间帧具备自动化 PNG 截图回归基线 | `Implemented` | `engine_core/png.mbt` + `raster.mbt`（`encode_png` / `diff_framebuffer`）通过 Native 与 V8 像素级比对 |

### 3.8 Agent-Native 自动化、Dev IPC 与可选 `ui_mcp`（`REQ-KGY-AGENT-*` / `REQ-KGY-MCP-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-AGENT-01` | Phase 4A | 在现有 `a11y.mbt` 语义树上补齐 `test_id`/`component_id`/`instance_path`/`inter_state` 投影，抽象无头与在线共用的 `AutomationDispatcher`（语义 `act` 与原始 `input` 分层 + 统一 `idle` 等待） | 无头与在线路径共享同一动作执行器；`act` / `input` / `idle` 单测在全目标通过 | `Implemented` | `packages/ui_protocol/types.mbt`（`InsertText`/`Expand`/`Collapse`/`A11Y_STATE_INVALID`）、`packages/engine_core/a11y.mbt` + `headless.mbt`（含最小化离屏捕获）+ `automation.mbt`（`AutomationDispatcher`、`AutomationSession`、`stitch_horizontal_strip`、`run_script_json`）；`engine_core` 25/25 Native/JS/Wasm-GC 全绿 |
| `REQ-KGY-AGENT-02` | Phase 4A | 基于 `HeadlessApp` 虚拟时钟提供无头批处理 CLI：`--tree`、`--snap`、`--strip`（关键帧长条图）与 `--script <steps.json>` | 无显示服务器 CI 下连续两次执行输出树 JSON 与 PNG 字节 100% 一致 | `Implemented` | `cmd/kaguya_headless`（`--demo`/`--tree`/`--snapshot`/`--snap`/`--strip`/`--strip-deltas`/`--script`）与 `kaguya_dev --headless` 实测连续两次运行树 JSON 与 PNG SHA-256 100% 字节一致 |
| `REQ-KGY-AGENT-03` | Phase 4A | 在 Dev 侧（`dev_host_v8`，Release 零链接）提供跨平台 JSONL 本机 IPC（统一收纳于 `.unmbt/kaguya/` 命名空间：Linux/macOS UDS `0700/0600` + Windows Named Pipe `unmbt-kaguya-*` + 多实例 `registry` 探活），暴露 `tree`/`capture`/`stats`/`act`/`input`/`idle` 及 Kaguya 专属 `state`/`errors`/`hmr_wait`/`rewind` | 跨进程端到端驱动运行中 `kaguya_dev`；多实例支持 `cwd`/显式消歧不串台；最小化窗口 `capture` 离线出图不阻塞；Release 0 符号增量 | `Implemented` | 可选 `packages/local_ipc`（Win32 Overlapped Named Pipe `PIPE_REJECT_REMOTE_CLIENTS` + POSIX UDS `0700/0600` + `.unmbt/kaguya/` 注册表与多实例路由）+ `packages/dev_host_v8`（`HostStateStore::snapshot_entries` 类型解码 + `RewindBuffer` + `DevAutomationServer` + `kaguya_dev` 接入）；`dev_host_v8` 10/10 全绿；Release `cmd/main` 验证 `has_ipc=False`、`has_v8=False`、`has_ui_mcp=False` |
| `REQ-KGY-AGENT-04` | Phase 4A | 提供面向 Coding Agent 的低 Token CLI `kaguya ctl`（`list` / `use` / `snapshot -i` / `press` / `fill --ime --settle` / `state` / `errors` / `hmr-wait` / `screenshot` / `skill`），支持 Session 级 `@eN` 代际防 stale（存于 `.unmbt/kaguya/sessions/`）与 `+ / - / / / =` 语义增量 Diff | `@eN` 元素失效或实例重启 100% 拒绝复用；`--settle` 自动等 `idle` 并仅输出增量 Diff；`kaguya ctl skill` 与当前 CLI 契约版本同步 | `Implemented` | `packages/dev_host_v8/cmd/kaguya_ctl` 完整落地全部子命令与 `skill` 自描述输出，Session 绑定持久化于 `.unmbt/kaguya/sessions/` |
| `REQ-KGY-MCP-01` | Phase 4B | 在 `platform_window` 补齐跨线程唤醒原语 `NativeWindow::wake()`（Win32 `SetEvent`/`PostMessage` / Linux `eventfd`）、主循环外部任务钩子与高层 `run_window` 封装；严守 C 线程纯字节队列、主线程同步 drain 的 MoonBit GC 线程安全红线 | 空闲态主线程 0% CPU 休眠，跨线程唤醒毫秒级响应；GC 单线程安全 | `Implemented` | `packages/platform_window`（`kaguya_win_wake` / `kaguya_win_wake_os_handle` / `run_loop(..., on_external_tasks~)` / `run_window`）；`platform_window` 5/5 全绿 |
| `REQ-KGY-MCP-02` | Phase 4B | 提供独立可选包 `packages/ui_mcp`（双端契约隔离）及 `packages/ui_mcp/native`，支持发布版单二进制双角色（`my_app --mcp-stdio` 薄代理 ↔ 运行中 GUI 本体 IPC，三连接策略）以及多开/多账号确定性消歧（`.unmbt/kaguya/registry/`、`set_instance_id`/`set_display_name`、`--instance` 静态绑定与 `kaguya_list_instances`/`kaguya_select_instance`/`AMBIGUOUS_INSTANCE` 动态路由） | 未引入 `@ui_mcp` 时 Release 体积增量为 0B；引入后零 V8 符号；多开多账号路由零串台、不盲猜；双 Agent 并发连同一 GUI 不重复弹窗且代理退出不杀 GUI；根仓 `--target all` 全绿 | `Implemented` | `packages/ui_mcp`（纯 MoonBit 全目标零告警通过）+ `packages/ui_mcp/native`（`McpWindowHost`、`McpProxyRouter`、`maybe_run_stdio_proxy`、`run_window_with_mcp`）；多账号消歧、双代理并发与断开隔离测试全绿 |
| `REQ-KGY-MCP-03` | Phase 4B | 实现 `ui_mcp` 两层能力模型与安全护栏：Tier 1 业务 Tools/Resources（直连 `Signal` + `Effect` 推送 `notifications/resources/updated`）与 Tier 2 通用 UI Tools（默认 `Off`，显式 `ReadOnly`/`Full` 授权）；Dev V8 模式下 Guest 业务 Tool 与 Host 能力对称 | 默认关闭 Tier 2 UI Tools；GUI 手动改 `Signal` 实时推送 Resource 变更通知；本机权限 `0700/0600` / `PIPE_REJECT_REMOTE_CLIENTS`，严禁监听 `0.0.0.0` | `Implemented` | `packages/ui_mcp/mcp_test.mbt`（Native + JS）与 `packages/ui_mcp/native/runtime_test.mbt` 验证默认 `UiToolMode::Off`、`Effect` 实时广播及 Dev V8 `globalThis.__kaguya_mcp_dispatch` 桥接 |

### 3.9 离流浮层、响应式主题与核心桌面组件库（`REQ-KGY-LAYOUT-*` / `REQ-KGY-THEME-*` / `REQ-KGY-WIDGET-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-LAYOUT-01` | Phase 5 | 在 `ui_protocol` 与 `engine_core` 实现 `PositionMode::{Relative, Absolute, Fixed}`、`inset(top/right/bottom/left)` 与全局 `z_index` 分层绘制/命中测试（含透明 `Group` 展平、非 `Scroll` 溢出命中与 `Fixed` 视口锚定） | 离流子节点不影响父容器固有尺寸；高层 `z_index` 严格晚于底层绘制并优先拦截命中，点击模态遮罩绝不穿透至底层按钮；协议编解码往返通过 | `Implemented` | `packages/ui_protocol`（`PositionMode` / `LAYOUT_MASK_POSITION|INSET|Z_INDEX`）、`packages/engine_core`（`layout.mbt` / `raster.mbt` / `hittest.mbt` / `inspector.mbt`）与 `overlay_test.mbt` 全绿 |
| `REQ-KGY-THEME-01` | Phase 5 | 在 `ui_dsl` 实现基于 `ui_reactive::Context` 的响应式 `ThemeTokens`（内置 Light/Dark 预设、`provide_theme`/`use_theme`/`use_theme_peek`）与细粒度样式绑定原语（`bind_visual_style`/`bind_text_style`/`bind_layout_style`/`bind_transform`），并在 `show`/`for_each` 动态分支中透传主题 Context | 浅色/深色主题切换触发纯绘制更新且满足 `nodes_laid_out == 0`，静态调用零 `UntrackedRead` 告警，延迟挂载的 Modal/Select/Tab 面板自动继承主题 | `Implemented` | `packages/ui_dsl/theme.mbt` + `dsl.mbt` + `phase5_test.mbt`（实测 Light→Dark 切换 `nodes_laid_out == 0`、`paint_nodes > 0`） |
| `REQ-KGY-WIDGET-01` | Phase 5 | 在纯 MoonBit 双端包 `packages/ui_widgets` 落地核心桌面交互组件套件（`card`/`badge`/`divider`/`checkbox`/`switch_toggle`/`radio_group`/`slider`/`progress_bar`/`tabs`/`accordion`/`select`/`modal`），全部内置响应式主题、键盘导航、完整 `A11yRole` 语义与 `AutomationDispatcher` 动作支持 | 全目标（Native/JS/Wasm-GC）零告警全绿；`switch_toggle` 走渲染线程 120Hz 弹簧收敛；`slider` 支持点击/键盘/`SetValue`；`select` 与 `accordion` 支持 `Expand`/`Collapse`；`modal` 遮罩完整拦截底层点击；内置 `cmd/kaguya_headless --demo showcase` 与 `cmd/showcase_window` 可运行示例 | `Implemented` | `packages/ui_widgets/{controls.mbt,overlays.mbt,widgets.mbt,controls_test.mbt}`、`packages/demo_apps/showcase.mbt`、`cmd/showcase_window` 与 `phase5_test.mbt` 全绿 |
| `REQ-KGY-ANIM-01` | Phase 5.5 | 补齐指针捕获拖拽（`NodeArena::captured_slot` + Win32 `SetCapture`）与全组件/主题 120Hz 动效（`border_color`/`text_color`/`width`/`height` 渲染线程轨道、`animate_enter` 与 `theme_transition`、OS 系统主题自动探测 + `ThemePreference::System` 实时跟随 + 原生深色标题栏） | 滑块跨纵向边界持续拖拽通过；Light↔Dark 120Hz 渐变期间每帧 `nodes_laid_out == 0` 且 `texts_shaped == 0`；`select`/`modal`/`accordion`/`tabs` 进场动画正常收敛；启动自动跟随系统深浅色且支持手动覆盖 | `Implemented` | `packages/engine_core/{animation.mbt,arena.mbt,headless.mbt}`、`packages/platform_window/{window_stub.c,window.mbt}`、`packages/ui_dsl/theme.mbt`、`packages/ui_widgets`、`cmd/showcase_window` 与 `phase5_test.mbt` 全绿 |

### 3.10 可选矢量图标、动态 SVG / Lottie 与自绘 `canvas`（`REQ-KGY-SVG-*` / `REQ-KGY-LOTTIE-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-SVG-01` | Phase 6A | 提供独立可选纯 MoonBit 包 `packages/ui_svg`，兼容 Iconify 矢量图标子集与 `currentColor` 主题跟随，并支持 `line-md` 风格动态 SVG（SMIL `<animate>`/`<animateTransform>`/`<set>` 驱动 `stroke-dasharray`/`stroke-dashoffset` 描边生长、`opacity` 与 `transform`） | 静态图标缓存于 GPU RGBA8 图集实现稳态 0 上传；`line-md` 动态图标在 120Hz 渲染线程推进且动画期间 JS 回调 `== 0`；未导入 `@ui_svg` 时 Release 体积增量为 `0` 字节 | `Implemented` | `packages/ui_svg/{vector.mbt,svg_parser.mbt,widget.mbt,presets.mbt,svg_test.mbt}` + `engine_core/custom_animator.mbt` + GPU 图集原地覆盖，Native/JS/Wasm-GC 5/5 全绿（0 稳态上传、0 主题换色重排、0 渲染线程 JS 回调、0 图集增长） |
| `REQ-KGY-LOTTIE-01` | Phase 6B | 提供独立可选包 `packages/ui_lottie`（复用 `ui_svg` 2D 矢量路径与 Trim Path/时间轴内核播放 Lottie JSON 动画）并开放 `NodeKind::Custom` 声明式矢量 `canvas(...)` 原语 | Lottie 矢量动画 120Hz 渲染线程 0 JS 回调；`canvas(...)` 在 Headless 与 GPU 2D 渲染一致；未导入时 Release 体积增量 `== 0` 字节 | `Implemented` | `packages/ui_lottie/{lottie.mbt,widget.mbt,presets.mbt,lottie_test.mbt}` + `packages/ui_svg::canvas` + `cmd/showcase_window` 交互展示，Native/JS/Wasm-GC 3/3 全绿（Trim Path/关键帧缓动/进度拖拽/0 回调/0 图集增长） |

### 3.11 Phase 7–9 演进规划需求（`Proposed`，详见 [phase7-evolution-and-hardening.md](phase7-evolution-and-hardening.md)）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-ENGINE-07` | Phase 7A | 引擎与协议硬化：`for_each` 稳定键 HMR 实例路径 + LIS 最小重排 + 全量 `Context` 快照透传；`V8Buffer` 跨块事务分段刷写与超大命令/大事件按需拉取；CPU/GPU 双图集分架 LRU；Linux 真实剪贴板/XIM 与根 `moon.mod` 默认 `native`；Dev/Headless 默认开启 `ReactiveDiagnostic` 接线；Release/Dev 静止零定时休眠 | 列表增删后 HMR 0 串台；256 KiB 粘贴与单条超大载荷 0 断流；10k 汉字滚动 0 全清尖峰；静止空闲 CPU `< 0.05%`；Dev 顶层裸读 100% 触发精确告警 | `Implemented` | Phase 7A 已在 Windows + Linux Fedora 44 全绿验收（关联 [ADR-011](../decisions/011-composable-style-bundles-and-untracked-signal-guards.md) / [ADR-013](../decisions/013-system-text-shaping-swapchain-damage-and-platform-shell.md)） |
| `REQ-KGY-ENGINE-08` | Phase 7B | 现代系统文本塑形（Windows DirectWrite / Linux `dlopen` HarfBuzz + 彩色 Emoji + ASCII 快路径）、GPU 交换链脏矩形局部重绘、解析解弹簧、`virtual_list` `Double` 偏移与动态行高锚点、预编译 `kaguya-dev-host` | 彩色 Emoji/连字/RTL 验收通过；局部更新仅重绘脏 Scissor；100 万行动态变高 0 精度抖动与 0 跳变；无 MSVC 裸机一键拉起 JS HMR | `Implemented` | Phase 7B 已在 Windows + Linux Fedora 44 全绿验收（关联 [ADR-013](../decisions/013-system-text-shaping-swapchain-damage-and-platform-shell.md)） |
| `REQ-KGY-PLAT-01` | Phase 7C | macOS 原生后端（Cocoa `NSWindow` + `CAMetalLayer` Uber-Quad MSL + `CADisplayLink` 120Hz + CoreText + `NSTextInputClient` + 剪贴板/深色标题栏） | macOS GPU(Metal) vs CPU 像素级一致；CJK/Emoji/IME 与跨进程剪贴板实机通过 | `Implemented` | Phase 7C 已在 Apple Silicon `macos-latest` CI 全绿实机验收（关联 [ADR-013](../decisions/013-system-text-shaping-swapchain-damage-and-platform-shell.md)） |
| `REQ-KGY-DX-01` | Phase 8 | 消除 `Some(...)` 样式样板（MoonBit 原生 `param? : T` + 可组合 `Style::of([...])` / `.merge([...])`）与基于 `#derive(ToJson, FromJson)` 的零样板 HMR 状态持久化 | 示例 UI 代码行数缩减 `>= 30%`；静态 `Style::of` 零额外 `Effect` 分配 | `Implemented` | `packages/ui_dsl/style.mbt`、`dsl.mbt`、`packages/ui_widgets`、`ui_svg`、`ui_lottie` 全面迁移至 `param? : T`；`ui_reactive::use_state` + `demo_apps` `#derive(ToJson, @json.FromJson)` 缩减样板代码 40%（381→229 行）；静态 `Style::of` 验证 0 额外 `Effect`；Native Direct vs V8 15.9 JS 字节一致 |
| `REQ-KGY-DX-02` | Phase 8 | `--trace` 源码行号级重绘因果日志、Dev Inspector 实时微调导出 `.mbt` 代码与 `--preview <pkg>:<fn>` 单组件隔离预览 | 帧提交因果链精确到 `.mbt` 行号与受影响 Effect/节点数；单组件预览支持热更与截图 | `Implemented` | `ui_reactive` `SignalMutationEvent` + `hmr_injector` 1:1 行号 `loc` 注入 + `engine_core/trace.mbt` + `kaguya_dev --trace` & Dev IPC `trace`；`engine_core/inspector.mbt` `tweak_node_style`/`export_node_style_mbt` + `platform_window` `Alt+[`/`]`/`-`/`=`/`,`/`.`/`C` 快捷键 + Dev IPC；`hmr_pipeline.mbt` `parse_preview_spec`/`build_preview` + `kaguya_dev --preview` |
| `REQ-KGY-SHELL-01` | Phase 8 / 9 | 独立可选 `packages/platform_shell`（菜单/托盘/对话框/通知/快捷键/更新器）、可选 `accesskit_c` 原生无障碍提供者桥与可选懒加载 `packages/ui_webview` | 未导入时 Release 增量严格 `== 0B`；OS 屏幕阅读器真实聚焦通过 | `Implemented` | `packages/platform_shell` + `packages/platform_shell/native`、`platform_window/a11y_bridge.c`（动态 `accesskit_c` + 原生 C 镜像 + Win32 `WM_GETOBJECT` UIA COM 提供者）以及独立可选懒加载 `packages/ui_webview` + `packages/ui_webview/native`（零额外链接库，首次挂载才加载 WebView2/WKWebView/WebKitGTK）全部落地；Release `cmd/main` 符号扫描确认 `has_platform_shell=False`、`has_ui_webview=False` |
| `REQ-KGY-AGENT-05` | Phase 7A / 9 | `AutomationSession` 单调持久化 `@eN` + 墓碑 `STALE_REF` + 2 空格层级缩进 + `secret=true` `[redacted]` 脱敏；Kaguya 专属 `AGENTS.md` / `SKILL.md` + CI 代码块门禁；统一 `DevAutomationServer` 之上的 Dev MCP Server 与 `HeadlessApp` 假桌面副作用桩 | 卸载/移位旧 `@eN` 100% 拒绝；密码框 0 明文泄露；文档代码块 CI 编译 100% 通过；`dev_audit_layout` 准确检出 4 类典型布局缺陷 | `Implemented` | `AGENTS.md`、`skills/kaguya/SKILL.md`、`scripts/check_docs_sync.mbtx`（`.github/workflows/stable_check.yml` 门禁全绿）、`engine_core/{audit.mbt,mock_desktop.mbt,automation.mbt}`、`dev_host_v8/{automation_ipc.mbt,dev_mcp.mbt}` 与 `kaguya_ctl`（`diagnostics`/`audit`/`trace`/`strip`/`export-wbtest`/`mcp-stdio`）全绿验收 |
| `REQ-KGY-MCP-04` | Phase 9 | `ui_mcp` 按组件 `ReactiveScope` 动态注册/注销工具（`use_mcp_tool` / `notifications/tools/list_changed`）、`virtual_list` 屏外检索协议与 `ui_act` Post-Settle 回执 | 模态框/路由卸载后作用域工具 100% 自动注销；100k 行虚拟列表一步定位目标行；回执包含 Live Region 与 `pending_tasks` | `Implemented` | `packages/ui_mcp/server.mbt`（`provide_mcp_server`/`use_mcp_tool`/`use_mcp_resource`/`unregister_tool`/`notifications/tools/list_changed`）、`packages/ui_widgets/widgets.mbt`（`virtual_list` 语义窗口 + `on_agent_query` + `SemanticListController`）与 `engine_core/automation.mbt`（`act_and_settle` Post-Settle 回执）全目标单测通过 |
| `REQ-KGY-MCP-05` | Phase 9 | 高危动作两阶段确认（`destructive=true` + UI 高亮 + 短效 `confirm_token`）与 `local_ipc` CSPRNG 分级会话令牌握手校验 | 无二次确认 100% 拦截高危副作用；无效会话令牌 100% 拒绝连接 | `Implemented` | `ui_protocol::A11Y_STATE_DESTRUCTIVE` + `engine_core/{raster.mbt,automation.mbt}` + `ui_widgets::button(destructive=true)` + `ui_mcp::Server::tool(destructive=true)` + `local_ipc`（OS CSPRNG `BCryptGenRandom`/`arc4random_buf`/`/dev/urandom` 分级 `readonly_token`/`control_token` + 恒定时间校验）全绿验收 |

### 3.12 Phase 20–22 性能、组件库与 Studio 重塑（详见 [phase20-22-requirements.md](phase20-22-requirements.md)）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-PERF-01` ~ `14` | Phase 20 | 全栈无损性能优化（`ui_reactive`/`ui_protocol`/`ui_dsl`/`engine_core`/`platform_window`/GPU 局部 Kawase Blur/CPU SIMD/字体/媒体/`ui_editor`/`ui_table`/`local_ipc`/`cmd/bench` 盲区补齐） | 100% 像素与布局无损，双端全目标单测与 `dev_host_v8` 回归全绿 | `Implemented` | `phase20-22-task-plan.md` `T20-01` ~ `T20-17` 全部闭环验收 |
| `REQ-KGY-UI-01` ~ `11` | Phase 21 | Design Tokens 统一（五色语义矩阵、四档 `ControlSize`、Focus Ring、`CubicBezier`）、8 项存量缺陷清零、Naive UI 深度对标组件体系（含 `ui_form`、`popover`/`popselect`、`pagination`、`tag`/`badge_overlay`、`spin_box`、`DataTable` 富单元格与左右三段固定列、容器测量动态 `watermark`、真虚线 `divider`/`timeline`） | 全目标零告警、Headless 交互回归全绿、Release 零膨胀 | `Implemented` | `T21-01` ~ `T21-12` 及 `P21-CO-01` ~ `P21-CO-07` 全量闭环验收 |
| `REQ-KGY-STUDIO-01` ~ `05` | Phase 22 | Kaguya Studio 全站中英热切换、`catalog.mbt` 校准与 `color-picker` 窄视口 0 溢出严格模式、`demo_apps`/`examples/recipes` 真实化、16 项寄生/零演示组件独立建页与 Studio 自身 `BackTop`、原子多卡体系升级、搜索键盘导航、文档响应式沙盒及 7 大核心组件 Interactive Props Playground | `studio_wbtest.mbt` 全路由双视口（`1280×820` & `640×760`）0 溢出 0 `UntrackedRead`，`check_docs_sync.mbtx` 100% 通过 | `Implemented` | `T22-01` ~ `T22-07` 全部完成，`studio_wbtest.mbt`、`examples/recipes` 与 `scripts/check_docs_sync.mbtx` 全绿 |
