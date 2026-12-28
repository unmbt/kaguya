# 系统架构总览与五层包拓扑

## 1. 架构愿景：双后端合一的闭环设计

**Kaguya（辉夜 / かぐや）** 取意“月亮（MoonBit）+ 光辉（GPU 渲染）”。它不是对 Web DOM 的模拟器，也不是重型 VDOM 框架，而是专为 **MoonBit 语言特性** 量身打造的保留式（Retained-Mode）声明式 GUI 架构：

- **同一份纯 `.mbt` 业务代码，两种零割裂链接方式**：
  - **Release 模式**：应用 UI 与引擎核心全部编译为 MoonBit Native 并静态链接，**无 V8、无跨界序列化、无解释器开销**。
  - **Dev 模式**：常驻 Native 引擎托管窗口、GPU 上下文、字形图集、布局树与动画轨道；应用 UI 编译为 MoonBit JS 运行在嵌入式 `mbt-v8` 中，通过零拷贝 `V8Buffer` 二进制命令流与宿主外置状态库实现**毫秒级组件级热重载（HMR）且不丢状态**。
- **充分利用 MoonBit 语言优势**：
  - **无借用检查器闭包地狱**：编写事件回调 `on_click=fn() { count.update(fn(n) { n + 1 }) }` 无需 Rust 式的 `Rc<RefCell<>>`、`cx.listener` 或满屏 `clone!`。
  - **高可读声明式表达力**：命名参数（`gap=12.0`）、可选默认值（`title~ : String = "Counter"`）、ADT 枚举（`Align::Center`）与尾随数组字面量，使纯 `.mbt` 天然具备极高可读性。
  - **原生双后端与目标文件隔离**：利用 `moon.pkg` 的目标条件编译，在 `ui_reactive` 与 `ui_protocol` 下干净切换 `*_native.mbt` 与 `*_js.mbt`。

---

## 2. 框架基因取舍矩阵

Kaguya 拒绝无原则拼接特性，只吸收每类优秀框架在工程上最经得起验证的一层：

| 参考来源 | 吸收的核心设计 | 明确舍弃的包袱 | 在 Kaguya 中的落地模块 |
| :--- | :--- | :--- | :--- |
| **MyGo（`ui` 1.0）** | **Run-once 视图函数** + 细粒度 `Signal` + **位掩码脏标记（Dirty Bitmask）**；帧开销 $O(\Delta)$；按需链接低体积 | Go 缺乏命名参数/默认参数导致的冗长链式样式写法 | `ui_reactive` + `engine_core`（Retained Tree） |
| **Rune（`anomalyco/rune`）** | **动画脱离视图**（渲染线程 120Hz 弹簧轨道）、**SoA 扁平 Arena**（稳态帧零分配）、**原生 Headless + 虚拟时钟** | Rust 复杂的生命周期标注与借用闭包样板 | `engine_core`（Arena / Animation / Headless） |
| **Flutter** | **三层树分离**（声明式配置 / 保留式元素与状态 / 布局与渲染节点）与“替换构建逻辑、保留节点状态”的热重载模型 | 依赖独立 Dart VM 运行时打包进生产二进制 | `ui_dsl` + `dev_host_v8`（Subtree Swap） |
| **Vue & React** | Vue 细粒度依赖追踪（无全树 Diff）+ React 函数式组件组合、单向数据流与 **Fast Refresh 错误边界 / 局部降级** | React 全树重渲染心智负担、JSX 自定义编译器、Vue 必选 SFC 工具链 | `ui_reactive` + `ui_dsl` + `dev_host_v8`（Error Overlay） |

---

## 3. 双模式运行拓扑

```text
================================================================================
                          同一份纯 MoonBit 应用代码 (App UI)
                     (ui_dsl / ui_widgets / ui_reactive / ui_protocol)
================================================================================
                        │                                    │
       ┌────────────────┴────────────────┐  ┌────────────────┴────────────────┐
       │        Release 构建模式          │  │          Dev 热重载模式         │
       │    moon build --target native   │  │     moon build --target js      │
       └────────────────┬────────────────┘  └────────────────┬────────────────┘
                        │                                    │
                        ▼                                    ▼
         ┌─────────────────────────────┐      ┌─────────────────────────────┐
         │      bridge_native.mbt      │      │        bridge_js.mbt        │
         │   直接函数调用（零开销）      │      │  打包紧凑二进制命令至共享内存 │
         └──────────────┬──────────────┘      └──────────────┬──────────────┘
                        │                                    │ V8Buffer (Uint8Array)
                        │                                    │ 帧末单次 __host_flush()
                        │                                    ▼
                        │                     ┌─────────────────────────────┐
                        │                     │    dev_host_v8 (unmbt/v8)   │
                        │                     │ • Externalized Signal Store │
                        │                     │ • Component Hash Diff/Swap  │
                        │                     │ • Realm 回收 / Error Overlay│
                        │                     └──────────────┬──────────────┘
                        │                                    │ 解码并应用命令流
                        ▼                                    ▼
         ┌──────────────────────────────────────────────────────────────────┐
         │                    engine_core (Native 引擎常驻宿主)               │
         │  • Retained Tree (SoA Arena) & Dirty Bitmask                     │
         │  • Layout (Flexbox/Grid)  • Native Text (CoreText/DWrite/Pango)  │
         │  • 120Hz Spring/Tween Animation Tracks                           │
         │  • GPU / 2D Backend  &  Headless Virtual Clock Runner            │
         └──────────────────────────────────────────────────────────────────┘
```

### 三层树分离映射

借鉴 Flutter 的三层树分离，但在 Kaguya 中由于采用了 Run-once 细粒度响应式，**配置层仅在挂载或局部热替换时短暂存在**，不参与每帧重建：

1. **声明层（View / Descriptor，`ui_dsl`）**：组件函数返回轻量描述树或直接发射构建指令，只在挂载与该组件热更新时执行一次。
2. **保留元素与状态层（Retained Element & Reactive Scope，`ui_reactive` + `dev_host_v8`）**：管理组件边界（`ComponentInstancePath`）、`Signal` 槽位生命周期、子槽位索引与事件句柄表；Dev 态真实状态值托管在 Native Host 的 Externalized Signal Store 中。
3. **布局与渲染节点层（Layout & Render Arena，`engine_core`）**：以 SoA 扁平数组存储样式目标、脏位掩码、布局盒（`x, y, w, h`）、文本排版缓存与正在插值的动画轨道。

---

## 4. 五层包拓扑与依赖约束

为保证双后端干净复用与 Release 零冗余，仓库按五层包严格划分单向依赖：

```text
                 ┌─────────────────────────────────────────┐
                 │             应用代码 (App)               │
                 └──────────┬───────────────────┬──────────┘
                            │                   │ (仅 Dev 运行时)
                            ▼                   ▼
                 ┌──────────────────┐   ┌──────────────────┐
                 │  ui_widgets /    │   │   dev_host_v8    │  ◀── 仅 Native，依赖 unmbt/v8
                 │  ui_dsl          │   │ (HMR/V8/Store)   │      Release 构建不链接
                 └────────┬─────────┘   └────────┬─────────┘
                          │                      │
               ┌──────────┴──────────┐           │
               ▼                     ▼           │
     ┌──────────────────┐  ┌──────────────────┐  │
     │   ui_reactive    │  │   ui_protocol    │◀─┤  ◀── 纯 MoonBit，Native + JS 双端共用
     │ (Signal/Memo/    │  │ (Style/NodeType/ │  │      零 OS / GPU / V8 依赖
     │  Batch/Store)    │  │  Binary Codec)   │  │
     └──────────────────┘  └────────┬─────────┘  │
                                    │            │
                                    ▼            ▼
                           ┌─────────────────────────────┐
                           │         engine_core         │  ◀── Native 专用（+ C/Rust FFI 胶水）
                           │ (SoA Arena / Dirty Bitmask  │
                           │  Layout / Text / Anim / GPU │
                           │  Headless Virtual Clock)    │
                           └─────────────────────────────┘
```

### 各包职责与目标矩阵

| 包路径 | 编译目标 | 外部依赖 | 核心职责 | 严禁包含的内容 |
| :--- | :--- | :--- | :--- | :--- |
| `packages/ui_reactive` | `native` + `js` (+ `wasm` 回退) | 无（仅 `moonbitlang/core`） | `Signal[T]`、`Memo[T]`、`Effect`、Batch Scheduler、`ReactiveScope`、`StateCodec`、双端状态存储抽象（`store_native.mbt` / `store_js.mbt` / `store_wasm.mbt`） | 任何渲染、布局或 V8 句柄类型 |
| `packages/ui_protocol` | `native` + `js` (+ `wasm` 回退) | 无（仅 `moonbitlang/core`） | `NodeId`、`HandlerId`、`LayoutStyle`、`VisualStyle`、`Edge`、`Align`、`Transition`、`CommandWriter` / `decode_batch`、`EventFrame`、`bridge_native/js/wasm.mbt` | 任何 FFI 或平台特定 IO |
| `packages/ui_dsl` | `native` + `js` (+ `wasm`) | `ui_reactive`, `ui_protocol` | 基础声明式原语（`column`、`row`、`scroll_container`、`text`、`text_dyn`、`show`、`for_each`、`component`、`hot_swap_component`）与 `theme_*` Token | 任何 OS 窗口、GPU 或 V8 调用 |
| `packages/ui_widgets` | `native` + `js` (+ `wasm`) | `ui_dsl`, `ui_reactive`, `ui_protocol` | 标准高阶组件（`button`、`text_input`、`scroll_view`；Phase 3 扩充 `virtual_list` 等）与无障碍语义标注 | 任何底层绘制 API |
| `packages/engine_core` | `native` 专用（核心算法纯包可编译） | `ui_protocol` + C/Rust 渲染/布局 FFI（Phase 2+） | SoA `NodeArena`、Dirty Bitmask 传播、Flexbox/Grid 布局、DisplayList + 软件光栅/PNG、原生文本排版、120Hz 动画轨道、**`HeadlessApp` 虚拟时钟** | 任何 `unmbt/v8` 或 HMR 编译器逻辑 |
| `packages/dev_host_v8` | **独立子模块**（`unmbt/kaguya-dev-host-v8`，仅 `native`） | `unmbt/kaguya`, `unmbt/v8` | 文件监听、Dev-only HMR 源码注入器（Phase 2）、`moon build --target js` 触发、Component `BodyHash` Diff、`HostStateStore`、局部子树热替换、V8 Context 静默回收与 Error Overlay | 严禁出现在根 `moon.mod` 依赖图中 |
| `packages/demo_apps` / `cmd/main` / `cmd/guest_demo` | 双端示例与入口 | `unmbt/kaguya` | 同一份 Counter / Todo 应用同时验证 Release Native（`cmd/main`）与 Dev JS Guest（`cmd/guest_demo`）语义等价与体积基线 | 不得引入 V8 依赖 |
| `cmd/kaguya` *(Phase 2)* | `native` 专用 | `unmbt/kaguya-dev-host-v8` | 开发者 CLI（`kaguya dev` / `kaguya build` / `kaguya snapshot` / `kaguya doctor`） | 不作为运行时库被 App 链接 |

### 按需链接（Pay for what you use）与独立工作区隔离

吸收 MyGo 的低体积工程纪律，Kaguya 在构建图层面硬性保证“**不用不链接、开发期零泄漏到发布包**”：

1. **物理独立子模块隔离**：`packages/dev_host_v8` 拥有独立的 `moon.mod`（`unmbt/kaguya-dev-host-v8`）和 `moon.work`（关联根模块 `../..`），根 `moon.mod` 永远不声明 `unmbt/v8` 依赖。这从包管理器层面杜绝了 Release 构建误拉取或链接 V8 的可能。
2. **细粒度无副作用组件包**：`ui_dsl` 与 `ui_widgets` 避免在 `init` 中注册全局大表，使未使用的控件、高阶组件与测试工具在 Release AOT 编译时被死代码消除（DCE）完全裁除（Phase 1 Release `cmd/main` 实测二进制体积仅 **266 KiB**）。
3. **可选后端插件化**：Phase 2 引入的平台文本后端、GPU 渲染后端与 Phase 3 可选 `.mui` 前端均通过独立包接入，不膨胀核心 `ui_*` 与 `engine_core` 的最小体积。

---

## 5. 条件编译与文件隔离规范

MoonBit 原生支持按目标后端过滤源文件（通过 `moon.pkg` 的 `targets` 配置）。Kaguya 统一采用如下文件命名约定隔离多端实现：

```text
packages/ui_reactive/
├── moon.pkg                 # targets: native -> store_native, js -> store_js, wasm/wasm-gc -> store_wasm
├── signal.mbt               # 通用 Signal / Memo / Effect / StateCodec 核心图算法（全端共享）
├── store_native.mbt         # Release/Native：直接 Ref[T] 内存存储（支持测试 Hook），零序列化
├── store_js.mbt             # Dev/JS：按 (InstancePath, SlotKey, TypeTag) 读写 Host Externalized Store
└── store_wasm.mbt           # wasm/wasm-gc 内存回退实现（保障全目标静态检查通过）

packages/ui_protocol/
├── moon.pkg                 # targets: native -> bridge_native, js -> bridge_js, wasm/wasm-gc -> bridge_wasm
├── types.mbt                # 共享二进制 Opcode、EventKind 与样式类型定义
├── codec.mbt                # 共享紧凑二进制编解码器（小端序、边界校验）
├── bridge.mbt               # 双端统一命令发射与自动分段冲刷逻辑
├── bridge_native.mbt        # Release/Native：直接调用注册的 direct_sink / batch_sink
├── bridge_js.mbt            # Dev/JS：写入 globalThis.__UI_CMD_BUF__ 并帧末调 __host_flush(len)
└── bridge_wasm.mbt          # wasm/wasm-gc 回退传输实现

packages/dev_host_v8/        # 独立子模块（仅 Dev 链接，不进入根 moon.mod）
├── moon.mod                 # name = "unmbt/kaguya-dev-host-v8", import unmbt/v8
├── moon.work                # members = ["../..", "."]
├── state_store.mbt          # Native HostStateStore（直存 + TypeTag 校验）
└── v8_bridge.mbt            # V8Buffer、HMR 事务、Error Overlay 与 Context 静默轮转
```

该设计确保：
- 业务代码完全感知不到自己运行在 Native 还是 JS；
- `moon check --target all` 能 100% 静态校验根模块下所有双端业务与框架代码；
- Release 产物经死代码消除（DCE）与静态链接后，不包含任何 `V8Buffer`、字符串协议键或 `mbt-v8` 符号。
