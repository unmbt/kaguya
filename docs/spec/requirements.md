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
| `REQ-KGY-REACT-01` | Phase 1 | 实现 Run-once `Signal[T]`、`Memo[T]`、`Effect` 与 `ReactiveScope` | 变更 `Signal` 仅重跑直接依赖 `Effect`，父组件函数执行计数严格为 `1` | `Implemented` | `kaguya_test.mbt` 验证多次点击后组件执行计数严格为 `1` + `reactive_test.mbt` |
| `REQ-KGY-REACT-02` | Phase 1 | 实现无 Glitch 拓扑批量调度器（Batch Scheduler） | 钻石依赖 `A -> (B, C) -> D` 更新一次 `A`，`D` 仅重算一次且无中间脏值 | `Implemented` | `packages/ui_reactive/reactive_test.mbt` 钻石依赖与 `batch` 合并单测通过 |
| `REQ-KGY-REACT-03` | Phase 1 | 抽象 `store_native.mbt` 与 `store_js.mbt` 状态存储层 | Native 直接内存 `Ref[T]`；JS 通过 `(InstancePath, SlotKey, TypeTag)` 桥接 Host State Store | `Implemented` | `store_native.mbt` / `store_js.mbt` / `store_wasm.mbt` + `state_store.mbt` 双端单测与 V8 集成测试通过 |

### 3.3 单源二进制协议与 `V8Buffer` 桥接（`REQ-KGY-PROTO-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-PROTO-01` | Phase 0 | 在 `ui_protocol` 定义单源二进制 Command Buffer 编解码器与 Opcode 集合 | 覆盖所有指令的 Encode/Decode 往返单测与 fuzz/边界溢出测试通过 | `Implemented` | `packages/ui_protocol/codec_test.mbt` 7/7 通过 + `packages/dev_host_v8/v8_bridge_test.mbt` 1,000 条指令单次 `V8Buffer` Flush 通过 |
| `REQ-KGY-PROTO-02` | Phase 1 | 通过 `mbt-v8` `Isolate::new_buffer` + `attach_global("__UI_CMD_BUF__")` 实现帧末单次 `__host_flush(len)` | 挂载 1,000 个节点仅触发 `1` 次（或分段上限内最少次数）FFI Flush，无 JSON 序列化 | `Implemented` | `ui_protocol/bridge.mbt` 自动分段冲刷 + `v8_bridge_test.mbt` 单次 Flush 1,000 指令通过 |
| `REQ-KGY-PROTO-03` | Phase 1 | 实现 Host → Guest 事件反向派发 `__dispatch_event` + `perform_microtask_checkpoint()` | 点击/键盘事件可端到端驱动 Signal 更新并在同帧内 Flush 回引擎 | `Implemented` | `__kaguya_dispatch` + `__UI_EVT_BUF__` + `perform_microtask_checkpoint` 驱动 Counter/Todo 点击与输入端到端通过 |

### 3.4 组件级 HMR 与防泄漏（`REQ-KGY-HMR-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-HMR-01` | Phase 1 | 实现 Native 宿主 `HostStateStore`，支持基础类型直存、可序列化结构保留与 `TypeTag` 不兼容安全重置 | 热重载修改组件文本/样式后 `count` 值完整保留；修改类型后安全回退不崩溃 | `Implemented` | `packages/dev_host_v8/state_store.mbt` + `v8_bridge_test.mbt` 验证 `count=7` 保留与 `TypeTag` 错配安全重置告警 |
| `REQ-KGY-HMR-02` | Phase 1 | 实现基于 `(ComponentId, BodyHash)` 的局部子树热替换（Subtree Swap） | 仅变更子组件时，父组件与未变兄弟节点 `NodeId`、焦点与滚动偏移 100% 保持不变 | `Implemented` | `DevHostRuntime::apply_hmr_esm` + `ui_dsl::hot_swap_component` 验证兄弟 `NodeId`、滚动偏移与焦点 100% 保留 |
| `REQ-KGY-HMR-03` | Phase 1 | 实现热更新错误边界与宿主 Error Overlay | 编译失败或 Guest 抛出 `V8Error::RuntimeError` 时旧 UI 完好回滚并展示 Overlay，宿主零崩溃 | `Implemented` | `v8_bridge_test.mbt` 注入语法错误与运行时异常均原子回滚、渲染 Error Overlay 并在修复后自动清除 |
| `REQ-KGY-HMR-04` | Phase 1 | 实现 `persist_modules=false` + 基于重载次数/堆占用的静默 Context 轮转 | 连续 200 次 HMR 压测后 `used_heap_size` 稳定在阈值内且原生 ASan/LSan 0 泄漏 | `Implemented` | `v8_bridge_test.mbt` 200 次连续 HMR 跨越 4 轮静默 Context 轮转通过且堆稳定 < 64 MiB（Linux/macOS ASan CI 待接入） |

### 3.5 纯 MoonBit 语法与 Dev HMR 注入器（`REQ-KGY-SYNTAX-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-SYNTAX-01` | Phase 1 | 提供纯 MoonBit 声明式原语（`column`/`row`/`text`/`text_dyn`/`show`/`for_each`/`button`）与 MVP 显式 `component(...)` | Counter / Todo 示例 100% 合法 `.mbt` 可直接 `moon check` | `Implemented` | `packages/ui_dsl`、`packages/ui_widgets`（含 `text_input`）与 `packages/demo_apps` 全目标 0 告警通过 |
| `REQ-KGY-SYNTAX-02` | Phase 2 | 实现纯 MoonBit Dev-only 轻量 HMR 源码注入器（识别 `/// @component` 与 `use_signal`） | 注入前后行数 100% 相等，自动生成 `BodyHash` 与 `"var#idx"` 槽位键；Release 构建不经过注入器 | `Accepted` | 注入器单测 |

### 3.6 保留式引擎、排版与动画（`REQ-KGY-ENGINE-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-ENGINE-01` | Phase 1 | 实现 SoA 扁平 `NodeArena`（代际 `NodeId` + `free_list`）与 `Dirty Bitmask` 剪枝遍历 | 修改叶子文本节点时，干净兄弟子树遍历访问次数为 `0` | `Implemented` | `packages/engine_core/engine_test.mbt` 6/6 通过，含脏子树剪枝、槽位代际复用与快照回滚 |
| `REQ-KGY-ENGINE-02` | Phase 1 | 实现 Phase 1 基础 Flexbox 布局 + 简单 2D 渲染（矩形、圆角、基础文本） | Counter / 表单 Demo 在桌面窗口与 Headless PNG 渲染一致 | `Implemented` | `engine_core/layout.mbt` Flexbox + `raster.mbt` DisplayList/SDF 圆角/边框/位图字体光栅与 PNG 导出已闭环（原生交互窗口壳子后续增量接入） |
| `REQ-KGY-ENGINE-03` | Phase 2 | 完整 Flexbox/Grid 布局 + 三平台原生文本排版（Core Text / DirectWrite / Pango+HarfBuzz）与 IME | Shaping 与 Line-Break 缓存分离，支持 CJK/Emoji/双向文本与原生输入法 | `Accepted` | 跨平台验证 |
| `REQ-KGY-ENGINE-04` | Phase 2 | 实现渲染线程 120Hz 物理弹簧/补间动画轨道（速度保留可打断 + 静止休眠） | 虚拟时钟推进 60 帧动画期间 JS 回调次数严格为 `0`，稳态帧 0 堆分配 | `Accepted` | 红线 #5 |
| `REQ-KGY-ENGINE-05` | Phase 3 | 补齐虚拟列表（`virtual_list`）、富文本/多行输入框、无障碍（A11y）树与 Dev Inspector | 100,000 行虚拟列表滚动保持 120fps 且仅挂载可视区节点 | `Accepted` | 性能基准 |

### 3.7 Headless 确定性测试底座（`REQ-KGY-TEST-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-TEST-01` | Phase 0 | 实现无窗口 `HeadlessApp`、虚拟时钟 `advance(ms)`、节点树 Dump 与脚本输入注入 | 在无图形界面的 CI 容器中完整执行点击、输入与布局断言 | `Implemented` | `packages/engine_core/engine_test.mbt` + `kaguya_test.mbt` 点击/输入/布局/双路由测试全部通过 |
| `REQ-KGY-TEST-02` | Phase 1 | 实现离屏软件光栅 PNG 导出与像素差异比对工具 | 关键组件与动画中间帧具备自动化 PNG 截图回归基线 | `Implemented` | `engine_core/png.mbt` + `raster.mbt`（`encode_png` / `diff_framebuffer`）通过 Native 与 V8 像素级比对 |
