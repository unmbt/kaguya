# Kaguya 响应式完备化、应用生态拼图与工程闭环演进方案（Phase 13–15）

> **文档状态**：`Phase 13–15 Implemented`（基于基线 `unmbt/kaguya` `v0.1.0` / commit `efb57e9` 全量源码核验定稿，承接已闭环的 Phase 0–12；Phase 13 响应式与生命周期完备化、Phase 14 业务数据流与状态/路由底座、Phase 15 桌面生产力组件/图片资源/表单国际化与分发闭环均已落地）
>
> **关联文档**：[SDD 规约](../sdd.md) · [Phase 10–12 演进方案](phase10-evolution-and-ai-native-roadmap.md) · [分阶段路线图与验收门禁](roadmap-and-acceptance.md) · [ADR 索引](../decisions/README.md)
>
> **架构前提**：严格坚守现有 **六条不可变架构红线**（Release 零膨胀、单源二进制协议、单帧单次 Flush、100% 合法 `.mbt`、渲染线程 120Hz 动画、Headless 优先验证）。所有新增生态包必须同时穿过两道窄门：
> 1. **双模式语义完全对称**：Dev 业务代码运行于裸 `mbt-v8` Isolate（非浏览器、非 Node.js，无 `fetch`/`localStorage`/`WebSocket`，JS 目标不可直调 C FFI），Release 为纯 Native AOT。凡涉及 I/O 的生态包均采用「**双端纯契约包 + `/native` 实现 + `dev_host_v8` 非阻塞宿主桥 + Headless 内存 Mock**」四位一体架构，且未引入时 Release 增量严格 `0B`。
> 2. **Run-Once $O(\Delta)$ + HMR 状态外置 + AI 可观测**：组件函数仅在挂载时执行一次（刻意不引入 Vue/React 式的组件重渲染与 `onBeforeUpdate`/`onUpdated`）；全局状态与路由接入 `HostStateStore` 保证 HMR 不丢失；异步请求通过解耦钩子联动 `HeadlessApp` `pending_tasks`，保证 `kaguya ctl --settle` 与无头单测确定性收敛。

---

## 0. 基线核验摘要与关键架构修正

在 `efb57e9` 基线上核验现有源码，确认以下现状与落地前必须前置对齐的 5 项设计细节：

1. **已就位底座**：双模式引擎（Dev `mbt-v8` + `HostStateStore` / Release Native AOT）、SoA `NodeArena` + Uber-Quad GPU/多线程 Tile CPU、`ui_reactive`（含 `KeyedStore` / `Selector` / `UiChannel` / `mark_scope_exiting`）、`ui_base`（8 个无头原语）、`ui_widgets`（17 个基础控件）、`ui_table` / `ui_markdown`（`StreamingMarkdownState`） / `ui_editor` / `ui_svg` / `ui_lottie` / `platform_shell`（`SignedUpdater` + `UpdateManifest`） / `ui_webview` / `ui_mcp`（`AgentActionJournal`） / `ui_dynamic`（`dynamic_ui_surface`）与 `cmd/kaguya`（当前 `component_registry_source` 含 `button`/`card`/`switch`/`dialog` 4 个模板，`cmd_bundle` 目前仅校验 `KGY003` 后调用 `moon build --release --target native`）。
2. **`Signal::lens` 必须向后兼容现有 `Signal[T]` 签名**：`ui_base` 与 `ui_widgets` 的 17 个控件均直接接收 `@ui_reactive.Signal[T]`。为避免全库破坏性签名重构，`Signal[T]` 内部应支持直存模式与透镜代理模式（读取走父级依赖追踪、写入回流父级 `update` 并保留 `Eq` 截断），使 `config.lens(get=..., set=...)` 直接产出可传入 `switch_toggle` / `text_input` 的 `Signal[U]`。
3. **`ui_query` 与 `HeadlessApp` 必须通过钩子反转解耦**：`ui_query` 属于双端纯 MoonBit 包，严禁反向依赖 `engine_core`（否则产生循环依赖并破坏 JS/Wasm 目标）。沿用 `ui_reactive::set_ui_wake_hook` 的依赖反转模式，在 `ui_reactive` 增加 `set_async_task_hooks(on_begin, on_end)` 与 `begin_async_task()` / `end_async_task()`，由 `HeadlessApp` 与 `dev_host_v8` 在初始化时注入。
4. **`Keep-Alive` 需补齐 `DisplayMode::None` 线协议**：当前 `packages/ui_protocol/types.mbt` 中 `DisplayMode` 仅有 `Flex(0x00)` 与 `Grid(0x01)`，尚无隐藏布局枚举。需在 `ui_protocol` 新增 `DisplayMode::None`（`0x02`），并在 `engine_core` 布局与光栅遍历中跳过 `DisplayMode::None` 子树的同时**保留其 `scroll_y` 与 `NodeId` 槽位**。
5. **Dev `mbt-v8` 宿主桥 I/O 必须全异步非阻塞**：`dev_host_v8` 共享主线程 V8 Isolate，宿主侧网络/存储桥接严禁在 JS FFI 回调内阻塞等待系统调用；须采用「JS 发请求 ID → Native 工作线程执行 → C 线程安全队列 + `kaguya_win_wake` → 主循环按帧回传完成/分块事件至 V8 Guest」的零阻塞模型，与 `UiChannel` / `EventFrame` 保持同一线程安全不变量。

---

## 1. 全局生态与内核演进总览

| 阶段 | 核心交付模块 | 对标定位 | 双模式与引擎协同核心设计 | 未引入 Release 开销 | 优先级 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Phase 13** (`Implemented`) | `ui_reactive` + `ui_dsl` + `ui_protocol` 响应式与生命周期完备化 | SolidJS / Vue 3.5 响应式与生命周期（剔除 VDOM 重渲染） | `use_watch`/`use_watch2`、`detached`/`pause`/`unpause` Scope、`Signal::lens`/`ReadonlySignal`、`on_mounted`/`next_frame`、`use_node_rect`、退场弹簧动画接线、`<keep_alive>` + `DisplayMode::None`、`resource_boundary` | 核心极轻量（纯 MoonBit，零 C FFI） | **P0** |
| **Phase 14A** (`Implemented`) | `packages/ui_store` | Pinia（HMR 保活） | 脱离组件 `instance_path` 的全局命名空间 `store:<id>`，依赖 `detached` Scope，直连 `CausalMutation` 与 `AgentActionJournal` | `0B` | **P0** |
| **Phase 14B** (`Implemented`) | `packages/ui_net` + `packages/ui_storage` + `packages/ui_query` | `fetch`/WS/SSE + `shared_preferences`/Keychain/SQLite + TanStack Query | 裸 V8 走非阻塞宿主桥、Release 走系统原生栈；`UiChannel` 回主线程并经反转钩子联动 `pending_tasks`；可插拔对接 `unmbt/ciallo` | `0B` | **P0** |
| **Phase 14C** (`Implemented`) | `packages/ui_router` | GoRouter + Vue Router + 桌面多标签 | MoonBit ADT 强类型路由，支持 `StackOutlet`（退场动画）、`NestedOutlet`、`WorkspaceTabRouter`（Keep-Alive + LRU），接入 `HostStateStore` 与可选 `ui_mcp` | `0B` | **P0** |
| **Phase 15A** (`Implemented`) | `packages/ui_image` + `ui_base` 浮层碰撞引擎 + `ui_widgets`/`kaguya add` 扩容 | `cached_network_image` + Floating UI + Radix/Naive UI/Shadcn | 后台解码/预缩放 + 内存/磁盘 LRU 喂给 `image_rgba`；锚点 `flip`/`shift` 碰撞定位；补齐 16+ 高频桌面控件与 18 个源码复制模板 | 按需链接（未引入 `0B`） | **P1** |
| **Phase 15B** (`Implemented`) | `packages/ui_form` + `packages/ui_i18n` + 系统拖拽/富剪贴板 + `kaguya bundle` 闭环 | React Hook Form + Vue I18n + 原生桌面分发 | 字段级 `Signal` 校验 + `A11Y_STATE_INVALID`；零重挂载多语言；文件拖入与 RGBA 剪贴板；三端打包产物与 `SignedUpdater` 清单联动 | 按需链接（未引入 `0B`） | **P2** |

---

## 2. Phase 13：响应式内核与组件生命周期完备化（纯 MoonBit L1/L3 闭环）

> **定位**：Phase 14–15 所有上层生态（`ui_store`、`ui_query`、`ui_router`、`ui_form`、浮层定位）的直接前置地基，全部在 `ui_reactive` / `ui_dsl` / `ui_protocol` / `engine_core` 现有骨架上顺水推舟完成，无 C FFI 膨胀。

### 2.1 `packages/ui_reactive` 三项核心原语补齐

当前 `packages/ui_reactive/reactive.mbt` 源码核验基线：`ReactiveScope::new`（L312）、`mark_scope_exiting`（L382）、`on_cleanup`（L466）、`Signal::set`（L1057）、`use_effect`（L1141）。

1. **显式侦听器 `use_watch` / `use_watch2`**：
   - 仅在 `source` 闭包内收集依赖；回调 `cb` 自动运行于 `untracked(...)` 屏障内，消除误读其他 Signal 触发 `MAX_FLUSH_PASSES = 32` 循环熔断的隐患；
   - 默认惰性（首次挂载仅采样初始值，不触发 `cb`），提供旧值 `(next, prev)`；
   - `cb` 内部调用 `on_cleanup` 绑定到下一次触发前与作用域销毁时；支持 `immediate` 与 `once` 选项。
   ```mbt nocheck
   pub fn[T : Eq] use_watch(
     source : () -> T,
     cb : (T, T?) -> Unit,
     immediate~ : Bool = false,
     once~ : Bool = false,
   ) -> Effect
   ```

2. **`ReactiveScope` 独立作用域与暂停/恢复**：
   - 新增 `ReactiveScope::new(detached~ : Bool = false)` 与 `with_detached_scope(...)`：当全局 Store 在弹窗/临时组件内首次懒初始化时，不会错误挂载到父组件作用域下导致弹窗关闭后 Store 计算全部被 `dispose()`；
   - 新增 `ReactiveScope::pause()` / `ReactiveScope::unpause()` / `is_paused()`（因 `resume` 为 MoonBit 保留关键字，采用 `unpause()`）：暂停期间上游变更仅标记 `Dirty` 而不推入 `pending_effects` 队列，`unpause()` 时在一个 `batch` 内一次性补刷脏 Effect，为 Keep-Alive 多标签页提供零后台开销底座；
   - 在 `ui_protocol` 新增依赖反转异步任务钩子：`set_async_task_hooks(on_begin, on_end)`、`begin_async_task()`、`end_async_task()`（保持 `ui_reactive` 零外部包依赖），由 `HeadlessApp` 与 `dev_host_v8` 在初始化时注入。

3. **字段透镜 `Signal::lens` 与只读视图 `ReadonlySignal[T]`**：
   - `Signal::lens(self, get~, set~)` 返回兼容现有 `ui_widgets` 全部输入控件签名的 `Signal[U]`，读走父级依赖追踪、写自动回流父级 `update`，彻底消除结构体配置表单拆分十几个零散 `use_state` 或手写同步 `Effect` 的痛点；
   - `Signal::as_readonly(self) -> ReadonlySignal[T]`（支持 `get()` / `peek()`），供 `ui_store` 对外暴露只读状态、强制经由 Action 修改。

### 2.2 `packages/ui_dsl` 与 `engine_core` 生命周期闭环

1. **挂载后与帧后时机（`on_mounted` / `next_frame` / `use_node_rect`）**：
   - 新增 `on_mounted(fn() { ... })` 与 `next_frame(fn() { ... })`，绑定当前 `ReactiveScope`（若同帧内作用域已销毁则自动取消），在帧末 `flush_frame()` 与引擎首次 `compute_layout` 完成后统一排空；用于弹窗自动聚焦、聊天列表自动滚底等场景；
   - 在 `ui_protocol` 新增按需订阅的 `EventFrame::LayoutChanged(node_id~, x~, y~, width~, height~)`（仅对显式注册 `use_node_rect(node)` 的锚点节点在布局尺寸/位置变化时回传），避免全量节点回传开销，直接支撑 `ui_base` 浮层碰撞定位引擎。

2. **完整 5 阶段组件生命周期与退场过渡接线**：
   - **`on_mounted`**：首次落盘与布局完成后触发一次；
   - **退场过渡（`animate_exit` + `mark_scope_exiting` / `finish_scope_exit`）**：在 `ui_dsl/dsl.mbt` 的 `show`（当前 L1182 直接 `old_scope.dispose()` 并立刻替换）、`for_each` 与 `ui_widgets::modal` 中串接已预埋的 `mark_scope_exiting`：条件变假时先标记 exiting 并推入 `engine_core` 120Hz 退场弹簧轨道，待轨道收敛后再移除节点并调用 `finish_scope_exit` 与 `dispose()`；
   - **`on_cleanup`**：作用域销毁时 LIFO 释放资源（已具备）；
   - **`on_activated` / `on_deactivated` + `<keep_alive>`**：配合 `ReactiveScope::pause/resume` 与 `DisplayMode::None`，在切入后台时隐藏节点并暂停响应式副作用、保留 `scroll_y` 与所有局部状态，切回前台时恢复并触发钩子；
   - **`on_hmr_restore(fn() { ... })`**：仅在 Dev 子树 HMR 替换完成后触发，供组件校准非序列化瞬态对象（如编辑器光标、自绘 `canvas` 瞬态状态）。

3. **子树级异步边界 `resource_boundary`**：
   - 贴合 MoonBit 静态类型错误模型（`Result` / `raise Error`），通过 `Context` 汇总子树内所有活跃异步资源的 `Loading` / `Error` 状态，统一渲染骨架屏或带「重试」回调的降级卡片，替代在每个子组件重复手写加载/错误分支。

### 2.3 Phase 13 验收门禁
- `ui_reactive` 全目标（`native` / `js` / `wasm-gc`）覆盖：`use_watch` 惰性/旧值/untracked 隔离/防循环、`detached` Scope 脱离父销毁、`pause`/`resume` 批量补刷、`Signal::lens` 双向读写直传 `ui_widgets::switch_toggle` 与 `text_input`；
- `show` / `modal` 退场动画在 `HeadlessApp` 虚拟时钟下收敛前节点存活、收敛后 `DisposedDepended` 审计 0 告警；
- `<keep_alive>` 隐藏标签页后背景 Signal 变更触发 0 次隐藏子树 Effect、切回后 `scroll_y` 与局部状态 100% 保留。

---

## 3. Phase 14：真实业务数据流与状态/路由底座（P0）

### 3.1 `packages/ui_store`（对标 Pinia）
- 提供 `define_store(id, setup)`，内部使用 Phase 13 的 `detached` `ReactiveScope` 与 `HostStateStore` 独立全局命名空间 `store:<id>:<slot_key>`；
- 任意组件、弹窗或 `ui_mcp` Tool 可随处 `use_xxx_store()` 直连，在 Dev HMR 与 V8 Context 50 次轮转下状态 100% 保留；
- Store Action 自动向 Dev Inspector 写入 `CausalMutation` 因果事件，并可选桥接 `AgentActionJournal` 支持 AI 操控撤销；
- 对外默认推荐导出 `ReadonlySignal[T]`，跨窗口状态同步作为多窗口运行时就绪后的 P2 扩展保留接口。

### 3.2 `packages/ui_net` + `packages/ui_net/native`（双模式网络栈）
- **四位一体架构**：纯 MoonBit 双端包 `packages/ui_net` 定义请求/响应/流式/取消令牌契约；Release 链接 `packages/ui_net/native`；Dev 通过 `dev_host_v8` 非阻塞宿主桥复用同一套 Native 实现（彻底规避浏览器 CORS 限制，保证 TLS/Cookie 行为与 Release 100% 一致）；Headless 测试注入内存 Mock Transport；
- **原生系统 HTTP/HTTPS 栈（零 OpenSSL/libcurl 静态体积爆炸）**：Windows 调系统 `WinHTTP`、macOS 调 `NSURLSession`（纯 C `objc_msgSend`）、Linux `dlopen("libcurl.so.4")`；支持超时、取消令牌（随 `on_cleanup` 自动 abort 飞行请求）、拦截器与 multipart 上传；
- **一等公民 SSE / Chunked 流式传输 + WebSocket**：后台线程收到的分块经 `UiChannel[Bytes]` + `win.wake()` 回主线程，可直接对接 `@ui_markdown.StreamingMarkdownState::append_chunk` 与 `@ui_dynamic.dynamic_ui_surface`；
- **与 `unmbt/ciallo` 全栈强类型闭环**：提供可插拔 Transport 适配器供 `ciallo-eden` 生成的 MoonBit 客户端直接挂载，实现前后端 Schema 变更编译期 `moon check` 零漂移校验。

### 3.3 `packages/ui_storage` + `packages/ui_storage/native`（三级本地存储）
1. **轻量偏好存储（`Preferences` + `use_persisted_state`）**：自动解析三端标准目录（`%APPDATA%` / `~/Library/Application Support` / `$XDG_CONFIG_HOME`），临时文件 + 原子 `rename` 落盘防损坏；支持 `use_persisted_state("theme_pref", ThemePreference::System)` 自动双向同步；
2. **系统安全凭据库（`Keychain / SecureStore`）**：封装 Windows `CredReadW/CredWriteW`（或 DPAPI）、macOS Keychain Services、Linux `dlopen("libsecret-1.so.0")`，严禁 API Key / OAuth Token 明文落盘；
3. **本地结构化数据库（`LocalDB / SQLite`）**：复用/抽取 `ciallo` 已验证的 WAL SQLite MoonBit 驱动，提供事务提交后的响应式表变更通知，自动失效匹配的 `ui_query` 缓存键，支撑 Local-First 桌面应用。

### 3.4 `packages/ui_query`（对标 TanStack Query）
- 提供 `use_query(key=fn() { ... }, fetcher=...)` 与 `use_mutation(...)`，返回细粒度 `data` / `status` / `error` Signal；
- 内置请求去重、过期窗口（`stale_time`）、竞态取消（旧请求自动丢弃防覆盖新结果）、作用域卸载安全护栏与乐观更新回滚；
- 请求飞行期间自动调用 `ui_reactive::begin_async_task()` / `end_async_task()`，与 `HeadlessApp` 和 `kaguya ctl --settle` 无缝收敛，并自动接入 Phase 13 的 `resource_boundary`。

### 3.5 `packages/ui_router`（ADT 强类型桌面多拓扑路由）
1. **MoonBit ADT 路由表 + 双向路径编解码**：天然打通桌面 Deep Link URL Scheme（如 `myapp://project/42/settings`）：
   ```mbt nocheck
   #derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
   pub(all) enum AppRoute {
     Home
     ProjectDetail(id~ : Int32, tab~ : String)
     Settings(section~ : String)
   }
   ```
2. **三种原生导航容器（Outlets）**：
   - **`StackOutlet`**：`push` / `pop` / `replace`，联动 Phase 13 退场弹簧动画后再释放旧页面 `ReactiveScope`；
   - **`NestedOutlet`**：主从分栏 / 侧边栏常驻不重绘，右侧按二级分支细粒度切换；
   - **`WorkspaceTabRouter`**：桌面多标签工作区，基于 `<keep_alive>` + `DisplayMode::None` 保留切换走的百万行表格/编辑器 `scroll_y` 与编辑状态，支持 `LRU Evict` 上限回收；
3. **导航守卫 + HMR 保活 + 可选 MCP 暴露**：路由历史以固定槽位写入 `HostStateStore`（Dev HMR 永不跳回首页）；若项目启用 `ui_mcp`，可一键暴露 `app://router/current` Resource 与接入 `AgentActionJournal` 的可撤销 `navigate_to` Tool。

### 3.6 Phase 14 验收门禁
- 未引入 `ui_store` / `ui_net` / `ui_storage` / `ui_query` / `ui_router` 时，Release `cmd/main` 体积与符号增量严格 `0B`；
- Dev V8 与 Release Native 跑同一份含异步请求、偏好持久化、全局 Store 与多标签切换的集成用例，行为与 `HeadlessApp` 快照 100% 一致；
- 连续 HMR 热更与 V8 Context 轮转后，当前路由栈与 `ui_store` 状态 0 丢失；`kaguya ctl press @eN --settle` 自动等待 `ui_query` 飞行请求落盘并完成重绘。

---

## 4. Phase 15：桌面生产力组件生态、资源管线与分发闭环（P1–P2）

### 4.1 `packages/ui_image` + 静态资源内嵌（P1）
- 在现有底层 `ui_dsl::image_rgba` 之上提供 `image(source, placeholder~, fallback~, fit~)`，支持本地路径、内嵌静态资源与远程 URL（经 `ui_net`）；
- 后台线程解码 PNG/JPEG/WebP（系统 WIC / ImageIO / `dlopen` 编解码器或轻量单头文件解码器）并按目标物理像素尺寸预缩放，避免 4K 原图撑爆 `GpuSceneCompiler` RGBA 图集；
- 内存 + 磁盘双层 LRU 缓存，配合 `kaguya bundle` 资源内嵌能力支持单文件分发。

### 4.2 `ui_base` 浮层锚点碰撞引擎与桌面组件矩阵扩容（P1）
- **定位路线**：不照搬移动端味重的 Material UI，采用「**`ui_base` 无头原语 + Naive UI/Linear 级高信息密度默认桌面风格（明暗双主题过 WCAG AA）+ `kaguya add` 源码复制定制**」三合一；
- **浮层锚点碰撞引擎（Floating Anchor Engine）**：依托 Phase 13 的 `use_node_rect` 与 `EventFrame::LayoutChanged`，在 `ui_base` 补齐 `placement`、`flip`（贴边自动翻转）、`shift`（视口内偏移避让）与滚动容器坐标跟随；
- **桌面高频组件扩容清单**（同步扩充 `ui_widgets` 与 `cmd/kaguya` `component_registry_source` 模板，突破当前 4 个硬编码模板）：
  1. **工作区骨架**：`SplitPane`（可拖拽分栏 + 最小宽度折叠）、`Drawer / Sheet`（120Hz Spring 侧边抽屉）、标准 `CommandPalette`（沉淀自 `examples/recipes`）；
  2. **反馈与浮层**：全局 `Toast / Notification` 队列、`Tooltip`（悬停延迟 + 边缘翻转）、`ContextMenu` & 多级 `DropdownMenu`（快捷键角标 + 方向键子菜单导航）、`AlertDialog` / `Popconfirm`；
  3. **高阶输入与导航**：`Combobox / Autocomplete`、`TagInput / MultiSelect`、`NumberInput`、`DatePicker / TimePicker`、`SegmentedControl`、`Breadcrumb`、`Pagination`、`Skeleton`。

### 4.3 `packages/ui_form`、`packages/ui_i18n` 与系统拖拽/富剪贴板（P2）
- **`packages/ui_form`**：基于字段级 `Signal`（含 `Signal::lens`）构建 `use_form`，支持脏值检测（窗口关闭前提示未保存修改）、同步/异步校验（可与 `ciallo` 共用 Schema）、提交失败自动 `set_focus` 至首个报错控件并联动 `A11Y_STATE_INVALID`；
- **系统级拖拽（Drag & Drop）与富剪贴板**：在现有 `clipboard_get_text / set_text` 基础上扩展 RGBA 图片剪贴板粘贴、外部文件管理器拖入文件事件（Win32 `WM_DROPFILES`/OLE、macOS `NSDraggingDestination`、Linux XDnD/Wayland data-device）以及应用内 120Hz Sortable 拖拽重排；
- **`packages/ui_i18n`**：基于全局 `Signal[Locale]` + 细粒度 `text_dyn`，切换语言仅触发文本节点 `SetText`（组件树零卸载、焦点零丢失、HMR 状态完好），并在 `kaguya vet` 增加缺失翻译键静态检查。

### 4.4 `kaguya bundle` 三端原生分发闭环（P2）
在当前 `cmd/kaguya/main.mbt` `cmd_bundle`（`KGY003` 零膨胀校验 + `moon build --release --target native`）基础上补齐终端分发产物：
- **Windows**：链接期注入 `.ico` 应用图标、DPI Awareness Manifest 与 `/SUBSYSTEM:WINDOWS`（消除双击黑框控制台），可选生成安装包；
- **macOS**：组装标准 `.app` Bundle（`Info.plist`、`.icns`、按需打入 `libaccesskit_c.dylib`），支持代码签名与 `.dmg` 打包；
- **Linux**：生成 `.desktop`、AppStream 元数据与 AppImage；
- **自动更新清单联动**：打包时直接产出符合 `packages/platform_shell` `UpdateManifest`（含 SHA-256 与签名载荷）的更新元数据 JSON，与 `SignedUpdater` 端到端衔接。

---

## 5. 推荐推进波次与 Dogfooding 验证策略

为避免战线过长，按以下 3 个串行波次落地，每波次均以 `moon check --deny-warn --target all`、`moon test --target all`、`moonx scripts/check_docs_sync.mbtx` 与 Release `0B` 增量校验收口：

1. **Wave 1（Phase 13 + Phase 14A/14B）**：先补齐 `ui_reactive` / `ui_dsl` 响应式与生命周期地基，再打通 `ui_store` + `ui_net` + `ui_storage` + `ui_query`；用 Kaguya 落地一个连接真实后端与本地 SQLite 的旗舰 Dogfooding 应用（如 AI 对话客户端或 SQLite 可视化管理器）验证双模式数据流。
2. **Wave 2（Phase 14C + Phase 15A）**：落地 `ui_router`（含 Keep-Alive 多标签工作区）、`ui_image` 与 `ui_base` 浮层锚点碰撞引擎，支撑多页面大型桌面应用。
3. **Wave 3（Phase 15A 扩容 + Phase 15B）**：横向扩充 `ui_widgets` & `kaguya add` 20+ 桌面组件、补齐 `ui_form` / `ui_i18n` / 系统拖拽与富剪贴板，最终收口 `kaguya bundle` 三端原生分发与签名更新闭环。
