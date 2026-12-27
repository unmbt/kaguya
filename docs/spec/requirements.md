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
| `REQ-KGY-ARCH-01` | Phase 0 | 建立五层包单向依赖拓扑（`ui_reactive` / `ui_protocol` / `ui_dsl` / `ui_widgets` / `engine_core` / `dev_host_v8`） | `moon check --target native` 与双端包 `moon check --target js` 均 0 warning 通过 | `Accepted` | 待 Phase 0 落地 |
| `REQ-KGY-ARCH-02` | Phase 1 | Release 模式静态链接 `bridge_native.mbt`，完全剔除 `dev_host_v8` 与 `unmbt/v8` | `nm` / 链接清单验证 Release 二进制不含任何 V8 符号 | `Accepted` | 红线 #1 |
| `REQ-KGY-ARCH-03` | Phase 1 | 同一份示例 App 代码不改一行源码即可分别通过 Release（Native）与 Dev（JS + V8）运行 | Headless 树快照在双模式下 100% 一致 | `Accepted` | 双模式等价测试 |

### 3.2 细粒度响应式系统（`REQ-KGY-REACT-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-REACT-01` | Phase 1 | 实现 Run-once `Signal[T]`、`Memo[T]`、`Effect` 与 `ReactiveScope` | 变更 `Signal` 仅重跑直接依赖 `Effect`，父组件函数执行计数严格为 `1` | `Accepted` | 双端单测 |
| `REQ-KGY-REACT-02` | Phase 1 | 实现无 Glitch 拓扑批量调度器（Batch Scheduler） | 钻石依赖 `A -> (B, C) -> D` 更新一次 `A`，`D` 仅重算一次且无中间脏值 | `Accepted` | 双端单测 |
| `REQ-KGY-REACT-03` | Phase 1 | 抽象 `store_native.mbt` 与 `store_js.mbt` 状态存储层 | Native 直接内存 `Ref[T]`；JS 通过 `(InstancePath, SlotKey, TypeTag)` 桥接 Host State Store | `Accepted` | 双目标条件编译 |

### 3.3 单源二进制协议与 `V8Buffer` 桥接（`REQ-KGY-PROTO-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-PROTO-01` | Phase 0 | 在 `ui_protocol` 定义单源二进制 Command Buffer 编解码器与 Opcode 集合 | 覆盖所有指令的 Encode/Decode 往返单测与 fuzz/边界溢出测试通过 | `Accepted` | 红线 #2 |
| `REQ-KGY-PROTO-02` | Phase 1 | 通过 `mbt-v8` `Isolate::new_buffer` + `attach_global("__UI_CMD_BUF__")` 实现帧末单次 `__host_flush(len)` | 挂载 1,000 个节点仅触发 `1` 次（或分段上限内最少次数）FFI Flush，无 JSON 序列化 | `Accepted` | 红线 #3 |
| `REQ-KGY-PROTO-03` | Phase 1 | 实现 Host → Guest 事件反向派发 `__dispatch_event` + `perform_microtask_checkpoint()` | 点击/键盘事件可端到端驱动 Signal 更新并在同帧内 Flush 回引擎 | `Accepted` | 含 `timeout_ms` 守卫 |

### 3.4 组件级 HMR 与防泄漏（`REQ-KGY-HMR-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-HMR-01` | Phase 1 | 实现 Native 宿主 `HostStateStore`，支持基础类型直存、可序列化结构保留与 `TypeTag` 不兼容安全重置 | 热重载修改组件文本/样式后 `count` 值完整保留；修改类型后安全回退不崩溃 | `Accepted` | HMR 集成测试 |
| `REQ-KGY-HMR-02` | Phase 1 | 实现基于 `(ComponentId, BodyHash)` 的局部子树热替换（Subtree Swap） | 仅变更子组件时，父组件与未变兄弟节点 `NodeId`、焦点与滚动偏移 100% 保持不变 | `Accepted` | HMR 集成测试 |
| `REQ-KGY-HMR-03` | Phase 1 | 实现热更新错误边界与宿主 Error Overlay | 编译失败或 Guest 抛出 `V8Error::RuntimeError` 时旧 UI 完好回滚并展示 Overlay，宿主零崩溃 | `Accepted` | 红线 #6 |
| `REQ-KGY-HMR-04` | Phase 1 | 实现 `persist_modules=false` + 基于重载次数/堆占用的静默 Context 轮转 | 连续 200 次 HMR 压测后 `used_heap_size` 稳定在阈值内且原生 ASan/LSan 0 泄漏 | `Accepted` | HMR 压测门禁 |

### 3.5 纯 MoonBit 语法与 Dev HMR 注入器（`REQ-KGY-SYNTAX-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-SYNTAX-01` | Phase 1 | 提供纯 MoonBit 声明式原语（`column`/`row`/`text`/`text_dyn`/`show`/`for_each`/`button`）与 MVP 显式 `component(...)` | Counter / Todo 示例 100% 合法 `.mbt` 可直接 `moon check` | `Accepted` | 红线 #4 |
| `REQ-KGY-SYNTAX-02` | Phase 2 | 实现纯 MoonBit Dev-only 轻量 HMR 源码注入器（识别 `/// @component` 与 `use_signal`） | 注入前后行数 100% 相等，自动生成 `BodyHash` 与 `"var#idx"` 槽位键；Release 构建不经过注入器 | `Accepted` | 注入器单测 |

### 3.6 保留式引擎、排版与动画（`REQ-KGY-ENGINE-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-ENGINE-01` | Phase 1 | 实现 SoA 扁平 `NodeArena`（代际 `NodeId` + `free_list`）与 `Dirty Bitmask` 剪枝遍历 | 修改叶子文本节点时，干净兄弟子树遍历访问次数为 `0` | `Accepted` | 引擎白盒测试 |
| `REQ-KGY-ENGINE-02` | Phase 1 | 实现 Phase 1 基础 Flexbox 布局 + 简单 2D 渲染（矩形、圆角、基础文本） | Counter / 表单 Demo 在桌面窗口与 Headless PNG 渲染一致 | `Accepted` | 截图回归 |
| `REQ-KGY-ENGINE-03` | Phase 2 | 完整 Flexbox/Grid 布局 + 三平台原生文本排版（Core Text / DirectWrite / Pango+HarfBuzz）与 IME | Shaping 与 Line-Break 缓存分离，支持 CJK/Emoji/双向文本与原生输入法 | `Accepted` | 跨平台验证 |
| `REQ-KGY-ENGINE-04` | Phase 2 | 实现渲染线程 120Hz 物理弹簧/补间动画轨道（速度保留可打断 + 静止休眠） | 虚拟时钟推进 60 帧动画期间 JS 回调次数严格为 `0`，稳态帧 0 堆分配 | `Accepted` | 红线 #5 |
| `REQ-KGY-ENGINE-05` | Phase 3 | 补齐虚拟列表（`virtual_list`）、富文本/多行输入框、无障碍（A11y）树与 Dev Inspector | 100,000 行虚拟列表滚动保持 120fps 且仅挂载可视区节点 | `Accepted` | 性能基准 |

### 3.7 Headless 确定性测试底座（`REQ-KGY-TEST-*`）

| 需求编号 | 所属 Phase | 需求描述 | 核心验收标准 | 状态 | 证据 / 备注 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `REQ-KGY-TEST-01` | Phase 0 | 实现无窗口 `HeadlessApp`、虚拟时钟 `advance(ms)`、节点树 Dump 与脚本输入注入 | 在无图形界面的 CI 容器中完整执行点击、输入与布局断言 | `Accepted` | 红线 #6 |
| `REQ-KGY-TEST-02` | Phase 1 | 实现离屏软件光栅 PNG 导出与像素差异比对工具 | 关键组件与动画中间帧具备自动化 PNG 截图回归基线 | `Accepted` | 视觉回归测试 |
