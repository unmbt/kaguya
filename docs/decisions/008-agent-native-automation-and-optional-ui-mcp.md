# ADR-008：Agent-Native UI 自动化、Dev IPC 闭环与可选 `packages/ui_mcp` 双角色运行时

- **状态**：`Implemented`
- **日期**：2026-12-29
- **关联需求**：`REQ-KGY-AGENT-01` ~ `REQ-KGY-AGENT-04`, `REQ-KGY-MCP-01` ~ `REQ-KGY-MCP-03`

## 背景

在 Phase 0 ~ Phase 3 全部核心引擎、GPU 2D 管线、V8 15.9 细粒度 HMR、`SetSemantics` 语义树（`a11y.mbt`）与 Dev Inspector 闭环之后，面向 AI Agent 的两类高频诉求开始浮现：

1. **开发与调试期（Coding Agent / Vibe Coding）**：
   - 若让 AI Agent 通过 OS 辅助功能 API（macOS AX / Windows UIA / Linux AT-SPI）操控桌面窗口，需要维护三套平台客户端、在 macOS 上触发系统辅助功能权限弹窗、且跨帧元素 ID 不稳定、缺少业务 `test_id`；
   - 若仅靠全屏截图 + 坐标盲点，Token 消耗极高且定位脆弱；若直接吐出全量 JSON 树，同样浪费上下文且容易产生节点 ID 幻觉。
2. **发布期（Agent-Native 桌面应用）**：
   - 越来越多原生桌面应用需要作为 MCP Server 被外部 Agent（Claude Desktop、Cursor、OpenCode 等）协同操控；
   - 如果直接让 GUI 进程接管 `stdio`，会立刻遭遇四类经典冲突：① 桌面已开窗口时 Agent `spawn` 子进程导致多开重复窗口；② Agent 断开杀子进程连带闪退 GUI；③ 底层 C/GPU 驱动或调试输出污染 `stdout` 破坏 JSON-RPC 流；④ OS 窗口主循环与阻塞 `stdin` 互相卡死。

结合 `anomalyco/rune`（无头确定性批处理 + `--strip` 关键帧可视化 + 虚拟时钟脚本）与 `egoist/mygo`（引擎自有跨进程 JSONL IPC + 语义 `act` / 原始 `input` 分层 + `@eN` 短引用与 `--settle` 增量 Diff CLI）的工程经验，以及 Kaguya 独有的 **双模式隔离 + 宿主外置 `HostStateStore` + `ShadowHmrProject` + Run-once `Signal`** 架构红利，我们制定统一演进方案（Phase 4A / Phase 4B）。

## 决策

### 1. 复用 Phase 3 语义底座，不重复造语义协议

- 直接复用 Phase 3 已落地的 `ui_protocol::Opcode::SetSemantics`、`NodeArena.a11y_props` 稀疏冷字段、`engine_core/a11y.mbt`（`build_a11y_tree()` / `diff_a11y_trees()`）与 `HeadlessApp::dispatch_a11y_action()`；
- 仅做最小增量补齐：在语义快照投影中补充 `test_id`（稳定 `key=` 寻址）、`component_id`、`instance_path` 与 `inter_state`（`hovered`/`pressed`），并补齐 `InsertText` / `Expand` / `Collapse` 等语义动作；
- 在 `engine_core` 抽象统一的 `AutomationDispatcher`，分层暴露语义动作 `act` 与原始事件 `input` 及统一 `idle` 等待原语，同时服务“无头批处理”与“在线 IPC”双入口。

### 2. 开发/调试期采用“无头批处理 + 本机 IPC + 低 Token CLI (`kaguya ctl`)”（Phase 4A）

- **无头批处理（Rune 范式）**：基于 `HeadlessApp` 虚拟时钟提供 `--tree`、`--snap`、`--strip`（多时间点动画关键帧拼图）与 `--script <steps.json>`，用于 CI 与 Agent 写码后的秒级确定性自检。
- **在线 Dev IPC（MyGo 范式 + Kaguya Dev 红利）**：
  - 全部监听、实例发现、状态解码与帧回溯代码物理隔离在 `packages/dev_host_v8`（或独立 `packages/dev_automation`），**严禁进入根模块 Release 产物**；
  - 上层统一采用 **JSONL framing**；每个运行实例按 `(app_id, pid)` 独立绑定端点，传输层按平台选用最稳健原语并统一收纳在 `.unmbt/kaguya/` 命名空间下防目录冲突：
    - **Linux**：`$XDG_RUNTIME_DIR/.unmbt/kaguya/instances/<app_id>-<pid>.sock`（未设置时回退 `$HOME/.local/state/.unmbt/kaguya/`，`0700` 目录 + `0600` Socket 文件）；
    - **macOS（远期）**：短路径 `$TMPDIR/.unmbt/kaguya/instances/<app_id>-<pid>.sock`（规避 `sun_path` 104 字节限制，`0700`/`0600`）；
    - **Windows**：Named Pipe `\\.\pipe\unmbt-kaguya-<user_hash>-<app_id>-<pid>`（`PIPE_REJECT_REMOTE_CLIENTS` + 当前用户 DACL，进程退出由内核自动清理，避免 Windows `AF_UNIX` 权限差异与僵尸 `.sock` 残留）；
  - 轻量实例元数据（`app_id`、`instance_id`、`display_name`、`pid`、`cwd`、`mode`、`endpoint`）统一写入用户私有命名空间目录（Windows `%LOCALAPPDATA%\.unmbt\kaguya\registry\`、Linux `$XDG_RUNTIME_DIR/.unmbt/kaguya/registry/`、macOS `~/Library/Application Support/.unmbt/kaguya/registry/`），发现时自动探活清理已退出进程的失活条目；
  - 除 `tree`/`capture`（含最小化窗口按最近有效尺寸离屏回退）/`stats`/`act`/`input`/`idle` 外，额外暴露 Kaguya 独有的 **`state`**（`HostStateStore` 只读快照 + 按 `base_type_tag` 类型解码 + `ui_reactive::snapshot_reactive_graph()`）、**`errors`**（`ErrorOverlay` + 编译器诊断）、**`hmr_wait`** 与可选 **`rewind`**（基于 `NodeArena::clone_snapshot()` 的有界环形帧缓冲）。
- **低 Token Agent CLI（`kaguya ctl`）**：
  - 提供 `list` / `use <instance_id|pid>` / `snapshot -i` / `press` / `fill --ime --settle` / `state` / `errors` / `hmr-wait` / `screenshot` / `skill`；
  - Session 级 `@eN` 短引用与绑定目标存储于 `.unmbt/kaguya/sessions/`，直接绑定 `NodeArena` 代际 `NodeId` 与 `test_id`，元素消失或实例重启后立即报 stale 拒绝复用；`--settle` 自动等待 `idle` 后仅输出 `+ / - / / / =` 增量 Diff，把 PNG 降级为视觉验收与排错手段。

### 3. 发布版提供独立可选 `packages/ui_mcp`：单二进制双角色 + 两层能力模型（Phase 4B）

- **单二进制双角色与多实例确定性消歧**：
  - 同一个发布版 Native 可执行文件支持正常 GUI 模式与 `--mcp-stdio` 薄代理模式（零窗口、零 GPU、零 `stdout` 污染），通过本机受限 IPC 与运行中的 GUI 实例通信，支持“连已运行实例 / 自动拉起 GUI / `--headless` 本地无头”三种策略；
  - 针对多开/多账号桌面应用（如同时登录多个账号的 IM 或多窗口工作区），提供运行期元数据更新接口 `mcp.set_instance_id(...)` / `mcp.set_display_name(...)`（支持“先开窗口、后扫码登录”场景动态刷新 `.unmbt/kaguya/registry/`）；
  - 目标路由遵循严格优先级且**多实例时严禁盲猜**：① 显式 `--pid` / `--endpoint` / `--instance`（或 `KAGUYA_INSTANCE`）；② Dev 态按 `cwd` 自动匹配当前项目；③ 过滤后仅剩 1 个活体实例自动直连；④ 存在 ≥ 2 个候选实例时拒绝猜测——静态多账号可在 MCP 客户端分别配置 `--instance <id>`，未指定 `--instance` 时薄代理自动暴露内置元工具 `kaguya_list_instances` / `kaguya_select_instance` 并在未选定前返回结构化 `AMBIGUOUS_INSTANCE` 错误与候选列表。
- **MoonBit GC 线程安全红线与零空闲功耗**：
  - 在 `platform_window` 增加跨线程唤醒原语 `NativeWindow::wake()`（Win32 `PostMessage` / Linux `eventfd` / macOS `dispatch_async_f`）与主循环外部任务钩子；
  - **C 后台 I/O 线程严格只做纯 C 字节收发、互斥队列入队与调用 `wake()`，严禁触碰任何 MoonBit 堆对象、闭包、`Signal` 或 `NodeArena`**；所有 JSON-RPC 解码、Tool 执行与状态变更均在主线程醒来后同步 drain。
- **两层能力模型与 `Signal` 协同**：
  - **Tier 1（业务 Tools & Resources，发布版默认推荐）**：开发者显式注册业务 Tool（主线程直改 `Signal`，自动 $O(\Delta)$ 局部刷新与驱动弹簧）与只读 Resource，并可由 `Effect` 自动推送 `notifications/resources/updated` 实现人机双向同步；
  - **Tier 2（通用 UI 操控 Tools，发布版默认关闭）**：复用 `AutomationDispatcher` 暴露 `ui_snapshot`/`ui_act`/`ui_input`/`ui_screenshot`，默认 `UiToolMode::Off`，需显式 opt-in `ReadOnly` 或 `Full`（高危操作配合用户授权开关）。
- **Pay-for-what-you-use 与双端隔离**：
  - `packages/ui_mcp` 采用与 `ui_protocol` 一致的双端隔离：纯 MoonBit 契约层全目标过 `--target all`，OS 传输/代理仅 Native；
  - 不 `import` `@ui_mcp` 的普通发布应用 DCE 后体积增加为 **0 字节**；引入 `@ui_mcp` 的发布应用**零 V8 依赖**；
  - 在 `kaguya dev` 模式下，Guest（V8 JS）中注册的 Tier 1 业务 Tool 通过 V8 桥接转发到 Host 侧统一 MCP Server，与 `dev_*` 调试工具合并暴露，保持同一份源码在 Dev 与 Release 下行为等价。

## 后果与权衡

- **正面收益**：
  - 彻底绕开三平台 OS 辅助功能 API 差异与权限弹窗，一套引擎级协议同时打通 CI 无头回归、Coding Agent 低 Token 调试闭环与发布版 MCP 生态；
  - 放大 Kaguya 既有的 `HostStateStore`、`ShadowHmrProject`、`clone_snapshot()` 与 Run-once `Signal` 架构优势；
  - 严守 Release 零 V8、按需链接与 MoonBit GC 单线程安全边界。
- **工程约束与代价**：
  - 需维护 `kaguya ctl skill` 与 CLI 参数/协议版本同步，防止文档漂移；
  - Windows Named Pipe 与 POSIX UDS 需共用一套跨平台 JSONL 回归测试集与 ASan/LSan 并发连接断开压测。
