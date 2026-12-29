# Kaguya 架构优化、开发体验（DX）跃升与 AI 原生演进实施方案（Phase 10–12）

> **文档状态**：`Phase 10–12 Implemented`（基于基线 `unmbt/kaguya` `v0.1.0` / commit `30e5e71` 全量源码核验后定稿，承接已落地的 Phase 0–9；Phase 10、Phase 11 与 Phase 12 已全部闭环落地）
>
> **关联文档**：[SDD 规约](../sdd.md) · [Phase 7–9 演进规范](phase7-evolution-and-hardening.md) · [分阶段路线图与验收门禁](roadmap-and-acceptance.md) · [ADR 索引](../decisions/README.md)
>
> **架构前提**：严格坚守现有 **六大不可妥协架构不变量**（Release 零膨胀、单一二进制协议源、单帧单次 Flush、100% 合法 `.mbt` 语法、渲染线程 120Hz 动画、无头优先确定性验证）。**不推倒双模式分层（Dev `mbt-v8` + `HostStateStore` / Release Native AOT）与扁平代际 SoA `NodeArena` 核心骨架**，将后续三个波次（Phase 10 / 11 / 12）的全部工程投入聚焦在底层安全边界收敛、平台补齐、开发体验提效与 AI 原生运行时升级。

---

## 1. 架构设计优化方案（底层加固与技术债清理）

当前上层响应式图与 `ui_protocol` 二进制边界非常干净，真正需要动刀的架构问题集中在 **平台 C 桥接层、IPC/MCP 安全边界、HMR 影子构建管线、响应式生命周期闭环与布局/光栅一致性** 七个具体模块。

### 1.1 [P0] 补齐三端系统级原生无障碍桥与动作回流（OS Accessibility Bridge）

- **源码定位与核验现状**：
  - `packages/platform_window/a11y_bridge.c:265-305` 与 `362-403` 中：
    - **Windows** 仅实现了窗口根级 `IRawElementProviderSimple` VTable 与 `UiaReturnRawElementProvider` / `UiaRaiseAutomationEvent`，尚未暴露子节点级 `IRawElementProviderFragmentRoot` / `Fragment` 与 `IInvokeProvider` / `IValueProvider`；
    - **Linux**（第 266–287 行）与 **macOS**（第 288–301 行）仅调用 `dlopen("libaccesskit_c.so" / "libaccesskit_c.dylib")` 探测可用性后立即 `dlclose(ak)`，未注册任何系统无障碍节点；且 macOS 在第 399 行硬编码 `win->a11y.active_clients = 0`。
  - 这导致 VoiceOver、Orca 以及依赖操作系统级无障碍树的外部桌面 Agent（Computer-Use Agents）无法真正读取子树控件或派发原生无障碍动作。
- **实施方案（严守零强制重 SDK 构建依赖路线）**：
  1. **首选路线（运行时动态加载 AccessKit C 完整绑定）**：将 `engine_core` 每帧维护的语义节点变更增量序列化为 `accesskit_tree_update`，在 `platform_window` 中保留零强制链接标志原则，通过 `dlopen` / `LoadLibrary` 完整绑定 `accesskit_c` 适配器符号表（覆盖 Windows UIA、macOS `NSAccessibility`、Unix AT-SPI），并在工具链/打包产物中按需随附 `accesskit_c` 动态库；仅在系统读屏器或自动化客户端激活时按需推送增量树，避免无客户端时的序列化开销。
  2. **兜底路线（轻量原生桥）**：在未安装 `accesskit_c` 动态库时提供零外部依赖的最小原生子树暴露：
     - Windows：将 `KgyUiaProvider` 扩展至 `IRawElementProviderFragmentRoot` + 子节点 `Fragment`（支持 `BoundingRectangle`、`Name`、`ControlType`、`Invoke`、`Value`）；
     - macOS：在 `macos_backend.c`（纯 C `objc_msgSend`）中实现按 `NodeId` 缓存的 `NSAccessibilityElement` 代理（`AXRole`、`AXTitle`、`AXValue`、`AXFrame`、`AXChildren`、`AXPerformAction` 及虚拟列表 `AXVisibleRows`），并探测真实 VoiceOver / AX 客户端激活态替代硬编码 `0`；
     - Linux：补齐基于 D-Bus `org.a11y.atspi`（或 `dlopen` 轻量桥）的最小节点暴露。
  3. **动作回流闭环**：将系统无障碍触发的 `Press`、`SetValue`、`Focus`、`ScrollToMakeVisible` 统一编码为标准 `ui_protocol` 事件帧推入主线程 C 队列并调用 `kaguya_win_wake`，严格遵守 MoonBit 单线程 GC 不变量。

### 1.2 [P0] 修复 Local IPC 与 Native MCP 的三处安全边界瑕疵

- **源码定位与核验现状**：
  1. **伪随机熵回退风险**（`packages/local_ipc/ipc_stub.c:1456-1513`）：
     - Windows 虽已优先尝试 `BCryptGenRandom(..., 0x00000002UL)` 并回退 `SystemFunction036`，macOS 已使用 `arc4random_buf`，但 **Windows 两者均失败时（第 1481–1488 行）** 与 **Linux `/dev/urandom` 读取不足时（第 1502–1509 行）** 会退化为 `GetTickCount64() / now_ms ^ (pid << 32) ^ (uintptr_t)buf` 的 xorshift 伪随机算法生成 `readonly_token` / `control_token`。会话鉴权令牌属于高敏凭据，绝不能降级到可预测的时间戳/PID 种子。
  2. **Unix Domain Socket `umask` 竞态窗口**（`packages/local_ipc/ipc_stub.c:1099-1105`）：
     - 当前依次执行 `unlink(endpoint)` → `bind(fd, ...)` → `chmod(endpoint, 0600)`。在 `bind` 完成到 `chmod` 生效之间的微秒窗口内，若宿主进程 `umask` 较宽（如 `0022`），同机其他本地用户可抢先连接或探测套接口。
  3. **畸形 JSON 鉴权 Fail-Open 放行**（`packages/ui_mcp/native/runtime.mbt:173-201`）：
     - `McpWindowHost::check_request_auth` 在 `self.require_auth == true` 时，若 `@json.parse(line)` 抛错（第 180 行）或顶层不是 `Json::Object`（第 199 行，含 JSON-RPC Batch `Json::Array`），直接返回 `None`（语义为“鉴权通过”），把未鉴权报文放行至下游 `@ui_mcp.Server::handle_jsonrpc_line`。
- **实施方案**：
  1. **熵源严格 Fail-Closed**：
     - 保留 Windows `BCryptGenRandom(..., BCRYPT_USE_SYSTEM_PREFERRED_RNG)` 与 macOS `arc4random_buf`；
     - Linux 优先调用 `getrandom(2)`（`GRND_NONBLOCK` 不可用或 `ENOSYS` 时回退 `/dev/urandom` 并严格校验读满 `count` 字节）；
     - **彻底删除 Windows 与 Linux 的 xorshift 伪随机回退分支**；一旦系统 CSPRNG 失败，返回空 `Bytes` / 明确错误码，由上层 `local_ipc` 拒绝启动监听而非颁发弱令牌。
  2. **原子化私有目录 Socket 创建**：
     - 在已校验归属（`uid == geteuid()`、`0700` 权限、无符号链接穿透）的用户私有运行时目录（如 `$XDG_RUNTIME_DIR/kaguya-<uid>/`）的私有临时子目录中完成 `bind()` 与 `chmod(0600)`，再通过 `rename()` 原子移入目标路径（同时在启动期确保父目录 `0700` 隔离，消除任何进程级 `umask` 竞态窗口）。
  3. **鉴权入口严格 Fail-Closed**：
     - 修改 `McpWindowHost::check_request_auth`，当 `self.require_auth` 为真时：
       - `@json.parse(line)` 失败直接返回 `Some(proxy_jsonrpc_err(Json::null(), -32700, "PARSE_ERROR: malformed JSON before auth"))`；
       - 若顶层为 `Json::Array`（JSON-RPC Batch），逐项校验每个元素必须为 `Json::Object` 且满足 `required_scope_for_mcp_line` 与 `validate_session_token`，任一元素缺失令牌或越权立即返回 `-32005 UNAUTHORIZED`；
       - 其他非对象顶层 JSON 直接返回 `-32600 INVALID_REQUEST`。

### 1.3 [P1] 解除 HMR 影子工作区的硬编码包依赖并降低热更新延迟

- **源码定位与核验现状**：
  - `packages/dev_host_v8/hmr_pipeline.mbt:223-241` 中，`ShadowHmrProject::inject_and_build` 生成的影子 `moon.mod` 与 `moon.pkg` 硬编码仅导入了 `ui_dsl`、`ui_protocol`、`ui_reactive`、`ui_widgets` 四个包。一旦业务组件使用了 `ui_svg`、`ui_lottie`、`ui_mcp`、`platform_shell`、`ui_webview` 或用户自定义子包，HMR 编译即报未解析包错误。
  - 同时，每次保存都覆盖写 `app.mbt` 并冷启动子进程 `moon -C "<dir>" build --target js`（第 259 行），且单文件影子工作区不支持同步镜像同包内多个 `.mbt` 源文件。
- **实施方案**：
  1. **动态镜像真实包配置（P1 必做）**：
     - 在初始化及目标包 `moon.mod` / `moon.pkg`（兼容遗留 `moon.mod.json` / `moon.pkg.json`）mtime 变化时，自动解析宿主工程的真实 `import` 列表、别名（alias）与外部依赖，1:1 注入影子 `moon.mod` 与 `moon.pkg`，仅在清单内容发生实质变化时重写（保护 `_build` 增量缓存）；
     - 支持同包内多个非入口 `.mbt` 文件的增量同步镜像与高频保存防抖合并（debounce）。
  2. **快速字面量热补丁通道（P2 探索）**：
     - 在严格遵守红线 #4（100% 合法 `.mbt`）与红线 #2（单一协议源）的前提下，探索当 `hmr_injector` 对比前后 Token 流发现仅静态颜色/数值/文案常量发生变化、组件签名与控制流结构哈希未变时，通过轻量常量表热更新跳过全量 `moon build` 子进程（目标 `< 50ms`）。若涉及表达式或控制流变化，自动回落至标准增量 `moon build` 通道。

### 1.4 [P1] 补完响应式作用域销毁泄漏检测与主线程安全异步投递

- **源码定位与核验现状**：
  - `packages/ui_reactive/reactive.mbt` 已具备 `UntrackedRead`、`DisposedMemoRead` 与 `MAX_FLUSH_PASSES = 32` 循环熔断，但在 `ReactiveScope::dispose`（第 287 行）销毁子树时，如果父级仍存活的 `Memo` 或 `Effect` 意外持有了指向该已销毁作用域内 `SourceNode` / `Memo` 的订阅边，当前只能在下次读取时被动发现，缺少销毁瞬间的悬挂依赖主动审计。
  - 当原生异步 I/O 或后台线程需要将结果写回单线程响应式图时，缺少框架级统一投递原语。
- **实施方案（严守双端纯包隔离）**：
  1. **新增 `ReactiveDiagnostic::DisposedDepended` 诊断**：
     - 在 `ReactiveScope::dispose` 阶段（开启诊断时）扫描随该作用域销毁的 `SourceNode` / `Memo` 的活跃订阅者列表；若存在归属于未销毁外部 `ReactiveScope` 的存活订阅者，立即记录包含组件 `instance_path` 与节点 ID 的诊断告警；
     - 为正在播放退场动画（exit transition）的挂载点提供 `mark_scope_exiting()` 豁免标记，待退场动画收敛真正回收节点时再执行终态检查。
  2. **分层主线程调度原语（零 Native FFI 污染 `ui_reactive`）**：
     - 在纯 MoonBit 双端包 `packages/ui_reactive` 中新增 `UiChannel[T]` / `schedule_on_ui(fn() { ... })` / `drain_ui_tasks()` 与可注入的纯闭包唤醒钩子 `set_ui_wake_hook(() -> Unit)`（保证 `ui_reactive` 继续 100% 通过 `moon check --deny-warn --target all`）；
     - 在 `packages/platform_window` 的 `run_window` / `run_loop` 初始化时将 `win.wake()` 注入该钩子，并在每帧外部任务阶段统一于 GUI 主线程 `batch` 消费队列并触发 `flush`，彻底杜绝跨线程触碰 MoonBit 堆与响应式图。

### 1.5 [P1] 拆分平台巨型 C 文件、补齐零唤醒收口与 Wayland 演进

- **源码定位与核验现状**：
  - `packages/platform_window/window_stub.c`（3,786 行）、`gpu_backend.c`（2,871 行）与 `macos_backend.c`（2,268 行）将窗口生命周期、IME、剪贴板线程、字体塑形光栅化与 D3D11/GLX/Metal 渲染混写在一起，维护成本随特性增长急剧上升；Linux 目前仅支持 X11 + GLX/EGL，缺少原生 Wayland surface 支持。
  - **空闲零唤醒（Zero-Idle-Wake）现状核验**：Phase 7A 已将 `NativeWindow::run_loop` / `run_window` 默认升级为 `idle_wait_ms = -1`（Win32 `INFINITE`、Linux `poll(-1)`、macOS `NSDate.distantFuture`），且 `kaguya_dev` 在 Windows (`ReadDirectoryChangesW`) 与 Linux (`inotify`) 已实现 `-1` 零轮询等待；但仍存在 **三处残留缺口**：
    1. `packages/ui_mcp/native/runtime.mbt:257` 中 `run_window_with_mcp` 仍默认传入 `idle_wait_ms~ : Int32 = 5000`（实则已接线 `win.wake()`，无须 5 秒定时唤醒）；
    2. `packages/dev_host_v8/file_io.c` 尚未实现 macOS 的 `kqueue` / `FSEvents` 文件监视，导致 macOS 上 `kaguya_dev` 退化为 `250ms` 轮询；
    3. CI 尚无“静止窗口 5 秒唤醒次数 == 0”的量化回归门禁。
- **实施方案**：
  1. **按平台与子系统模块化拆分 C 源文件**：
     - 将 `platform_window` 下巨型 C 文件拆分为职责单一的编译单元（继续沿用零额外链接标志的纯 C / `dlopen` / `objc_msgSend` 方案）：`win32_window.c`、`win32_ime_clip.c`、`d3d11_gpu.c`、`dwrite_text.c`、`linux_x11.c`、`linux_wayland.c`（新增按需 `dlopen` Wayland 表面支持）、`gl_gpu.c`、`linux_text_hb.c`、`macos_cocoa.c`、`macos_metal.c`、`macos_coretext.c`、`a11y_bridge.c`，共享内部头文件 `kaguya_window_internal.h`。
  2. **空闲零唤醒全路径收口与门禁**：
     - 将 `run_window_with_mcp` 默认 `idle_wait_ms` 改为 `-1`；
     - 在 `packages/dev_host_v8/file_io.c` 补齐 macOS `kqueue` 文件监视并触发 `kaguya_win_wake`；
     - 在 CI 中增加静止窗口 5 秒事件循环唤醒次数（要求 `== 0`）与 Release 二进制体积基准门禁。

### 1.6 [P2] 接入标准布局 Fixture 测试集与深层切片对账原语

- **源码定位与核验现状**：
  - `packages/engine_core/layout.mbt`（1,452 行）自研了 Flex + 2D Grid + Overlay 与 `compute_tight_layouts` 增量重排，代码精简，但在嵌套百分比宽高、`min/max` 约束冲突、基线对齐与 Grid 自动跨行跨列放置等边缘场景缺少工业级一致性基准集。
  - `ui_dsl` 已具备 `for_each(..., key=...)`（LIS 最小重排 + 稳定键 HMR 路径）与 `for_each_reactive`（传入 `(K, Memo[T])`），但针对后端/MCP 推送的全量数组缺少结构化字段级原地对账（Reconcile）工具。
- **实施方案**：
  1. **引入 Taffy 标准布局测试集转译脚本**：编写 `.mbtx` 脚本将社区标准 Flexbox / CSS Grid 核心 Fixture 批量转译为 `engine_core` 的 `HeadlessApp` 布局白盒测试（`layout_taffy_fixtures_wbtest.mbt`），逐项对齐盒模型边缘语义。
  2. **在 `ui_reactive` 提供 `reconcile_array` / `KeyedStore`**：对全量 JSON/Struct 数组按业务主键执行原地 Diff，仅触发字段真正发生变化的子项 Signal，避免全量替换引发下游无关节点的冗余重算。

### 1.7 [P2] 消除纯无头 5×7 位图字体偏差并补齐高阶生产力组件

- **源码定位与核验现状**：
  - `packages/engine_core/raster.mbt` 在未挂载原生窗口字体光栅器（如纯 CLI 无头单测）时回退至内置 5×7 位图字模（`glyph_5x7` / `fallback_5x7_scale`），导致纯无头 `audit_layout` 的文字裁切判定和离线 PNG 快照与真机 DirectWrite / CoreText / FreeType 渲染度量存在偏差（虽然 `kaguya_headless` 支持 `--native-font`，但三端系统字体度量仍不完全一致）。
  - `packages/ui_widgets`（约 3,738 行）已包含基础表单/浮层控件、一维定高/动态变高虚拟列表（`virtual_list` / `virtual_list_dynamic` + `VirtualListState`）与基础多行编辑框（`text_area` / `TextEditState`），但仍缺少桌面级生产力应用所需的三类高阶组件。
- **实施方案**：
  1. **统一无头确定性 TrueType 光栅度量**：在测试与 Dev 工具链中提供可选捆绑的固定度量开源字体子集（如 Inter / JetBrains Mono / Noto Sans 子集）与确定性轮廓光栅度量后端，使 `HeadlessApp` 在 Windows、Linux、macOS CI 上产出的文字换行、光标位置和 PNG 像素 100% 确定一致（不增加未启用的 Release 二进制体积）。
  2. **分批建设三大高阶生产力组件**（均作为按需链接的可选纯 MoonBit 包，严守不用时 `0B` Release 增量）：
     - **`packages/ui_table`（或扩展 `virtual_table`）**：基于现有 `VirtualListState` 演进的二维虚拟数据表格，支持列宽拖拽、固定表头/冻结列、排序筛选与 `AutomationDispatcher` 屏外行列寻址；
     - **`packages/ui_markdown`**：基于 AST 直出 `ui_dsl.Node` 树的流式 Markdown 渲染器（专为 AI 对话高频流式输出优化，增量追加块不重排历史段落，支持代码块与表格）；
     - **`packages/ui_editor`**：面向大文件/代码编辑的高阶编辑器核心（Piece Table 或 Rope 缓冲、行号槽、多光标、增量语法高亮装饰层，复用现有 IME 预编辑与撤销栈语义）。

---

## 2. 开发体验（DX）跃升方案

Kaguya 已在 Phase 8 落地了纯 `.mbt` 语法、无 `Some(...)` 原生可选参数与动静分离的 `Style::of([...])`。要让开发者从“能写”跃升到“极速、顺手、不易出错”，需推进以下五项升级。

### 2.1 拆分无头行为层（`packages/ui_base`）与可定制主题组件层（`packages/ui_widgets`）

目前 `ui_widgets` 将状态机、键盘导航、无障碍属性与默认视觉样式耦合在同一套函数里，应用深度定制视觉外观时容易被迫重写整个控件并丢失焦点管理与 A11y 语义。

- **双层解耦架构**：
  1. **底层 `packages/ui_base`（纯 MoonBit、零视觉样式的行为原语）**：只负责状态机、键盘可访问性（`Tab` / `Shift+Tab` 焦点环、菜单/列表方向键游走、`Home`/`End`、`Enter`/`Space` 激活、`Escape` 关闭浮层、模态框 Focus Trap 焦点陷阱）、A11y Role 与受控/非受控 Signal 绑定，**不预设任何圆角、配色或阴影**。涵盖：`headless_button`、`headless_switch`、`headless_select`、`headless_dialog`、`headless_popover`、`headless_tabs`、`headless_menu`、`headless_tree`。
  2. **上层 `packages/ui_widgets` + 可复制源码注册表（`kaguya add <component>`）**：基于 `ui_base` 与语义化 `ThemeTokens` 封装开箱即用的美观组件；同时支持通过 CLI 将单个组件的 `.mbt` 源码复制到用户项目的 `src/ui/` 目录（类 shadcn 模式），让团队拥有 100% 样式控制权且不丢失底层键盘与无障碍能力。

### 2.2 编译期静态规则检查器（`kaguya vet`）将运行时错误左移

目前“在单次执行的组件顶层裸调 `sig.get()`”（`UntrackedRead`）和“`for_each` 误用数组下标做 `key`”主要靠运行期或 `HeadlessApp` 捕获。

- **新增 `kaguya vet`（支持 CLI、CI 与保存自动触发）**：
  复用 `packages/hmr_injector` 已有的 MoonBit 词法/语法扫描能力，扩充静态语义规则检查：
  - **`KGY001` 顶层未追踪读取检测**：在标记 `/// @component`（或返回 `@ui_dsl.Node`）的函数体顶层（非 `fn() { ... }` 闭包内、非 `untracked(...)` 内）检测到 `.get()` 调用时，直接给出行列号报错并提示改用 `text_dyn` / `show` / `bg_dyn` 或显式 `.peek()`；
  - **`KGY002` 不稳定列表 Key 检测**：检测 `for_each` / `for_each_reactive` 的 `key` 闭包是否返回常量或循环索引；
  - **`KGY003` Release 零膨胀边界守卫**：扫描非 Dev 包的 `moon.pkg` / `moon.mod`，禁止误导入 `dev_host_v8`、`unmbt/v8`、`hmr_injector` 或未声明隔离的 `local_ipc`；
  - **`KGY004` 交互控件缺失语义标识提醒**：对无可见文本标签且未提供 `a11y_label` / `test_id` 的可点击/可输入控件发出可配置 Lint 提示。

### 2.3 API 人体工学增强：预设样式组合、条件样式与完善主题刻度

- **现状核验**：`packages/ui_dsl/theme.mbt` 已具备完整的 17 色明暗 `ThemeTokens`（`bg_canvas`、`bg_surface`、`bg_surface_elevated`、`bg_surface_secondary`、`bg_backdrop`、`border`、`border_focus`、`text_primary`、`text_secondary`、`text_muted`、`text_on_accent`、`accent_primary`、`accent_hover`、`success`、`warning`、`danger`）与 3 档圆角（`radius_sm/md/lg`）。
- **增量升级点**：
  1. **补齐语义刻度与边界层级**：在 `ThemeTokens` 中扩展 `border_subtle` / `border_strong`、标准间距刻度（`space_xs..xl`）与字号层级（`font_xs..xl`），并在测试中校验内置明暗主题全部前后景组合满足 WCAG AA 对比度；
  2. **预设语义样式与条件样式辅助**：在 `ui_dsl` 增补高频组合构造（如 `Style::card()`、`Style::row_between()`、`Style::stack_sm()`）、条件动态样式辅助 `when(fn() { active.get() }, active_style, fallback=idle_style)`，以及内置物理弹簧预设 `Transition::snappy()` / `Transition::smooth()`，进一步减少散碎 `bg_dyn`/`border_color_dyn` 样板代码。

### 2.4 将内置 Error Overlay & Dev Inspector 升级为窗口内交互调试台

- **现状核验**：`engine_core` + `platform_window` + `dev_host_v8` 已内置了编译/V8 异常保活的 `ErrorOverlay` 渲染与 `F12` 唤起的 `DevInspector`（悬停/Alt+点击节点拾取、四层盒模型绘制、脏位热力图、`Alt+[`/`]` 样式微调与 `Alt+C` 复制 `Style::of` 片段）；但操作仍偏快捷键与命令行驱动。
- **增量升级点**（仅 Dev 宿主挂载，Release 彻底零存在）：
  1. **可交互 Error Overlay 操作条**：在报错浮层增加直接可点击动作（或明确快捷键提示）：**“复制结构化错误上下文（供粘贴给 AI）”**、**“一键回退至 `RewindBuffer` 上一健康帧”**、**“忽略并继续”**；
  2. **窗口内 Live Signal & 因果面板**：在 `F12`（兼容 `Ctrl+Shift+I` / `Cmd+Shift+I`）Inspector 侧栏中直接图形化渲染 `ui_reactive` 的节点图与 `SignalMutationEvent` 因果链路（`file.mbt:line` → 触发的 `Effect` → `DIRTY_LAYOUT`/`DIRTY_PAINT` 节点数与帧耗时），并支持双击原地修改 `HostStateStore` 中的 Signal 值实时预览边界状态；
  3. **60 帧 `RewindBuffer` 时光机滑块**：把 `dev_host_v8` 已实现的 60 帧回放缓冲接入窗口内可视化滑块，支持拖动逐帧审视交互与布局变化。

### 2.5 统一顶层 CLI（`kaguya`）打通脚手架、预览与多端打包

将目前分散在 `scripts/kaguya_dev.mbtx`、`packages/dev_host_v8/cmd/kaguya_dev` 和 `kaguya_ctl` 的命令收口为统一的 `kaguya` CLI 入口：

| 子命令 | 核心职责与工作流体验 |
| :--- | :--- |
| `kaguya init <name>` | 生成标准工程模板（可选 `--mcp` 开启 AI 可操控运行时模板），并自动安装与当前框架版本匹配的 `SKILL.md` 至 `.agents/skills/` 与 `.claude/skills/` |
| `kaguya dev` | 启动 `mbt-v8` HMR 宿主、零轮询文件监视、交互式 Dev Overlay 与后台 `local_ipc` 调试端点（优先复用预编译 `kaguya-dev-host`） |
| `kaguya vet` | 执行 `moon check --deny-warn --target all` + Kaguya 专属静态响应式/架构不变量 Lint（`KGY001..KGY004`） |
| `kaguya ctl <...>` | 完整承接原 `kaguya_ctl` 的所有快照、动作注入、布局审计、因果追踪与 `mcp-stdio` 能力 |
| `kaguya preview` | 封装现有 `--preview <pkg>:<fn>` 与新增 `/// @preview` 组件故事卡，一键并排生成 Light/Dark 与多视口宽度对比图及像素 Diff |
| `kaguya doctor` | 自检本地 MoonBit 工具链、平台图形后端（D3D11/GL/Metal）、字体库、预编译 Dev Host 与 AccessKit 无障碍环境 |
| `kaguya bundle` | 一键构建 Release 纯原生 AOT 产物并校验零 V8/Dev 符号，封装各平台分发包（Windows `.exe`/安装包、macOS `.app`/`.dmg`、Linux 二进制/AppImage） |

---

## 3. 面向 AI Coding Agent 开发应用（Authoring Loop）增强方案

Kaguya 已落地 `skills/kaguya/SKILL.md`、`scripts/check_docs_sync.mbtx` 以及 `kaguya_ctl mcp-stdio` 暴露的 9 个开发态 MCP 工具。为让 Claude Code、Codex、Cursor、Gemini CLI 等 Coding Agent 能够**一次性写出零 Bug 且具备高水准视觉质感的 Kaguya 应用**，推进以下四项建设。

### 3.1 拆分为“工程约束 Skill + 界面与动效设计 Skill”双套件，并自动生成 `llms-full.txt`

现有 `skills/kaguya/SKILL.md`（79 行）有效约束了响应式与双端架构边界，但尚未给 Agent 提供视觉排版与交互品质标尺。

- **新增 `skills/kaguya-design/SKILL.md`**：
  1. **编码前强制清单（Pre-Code UI & Motion Spec）**：要求 Agent 在写复杂页面前先明确：① 布局骨架与滚动归属（固定区、`scroll_container`、`w_fill`/`h_fill`）；② 语义色 Token 映射（禁止硬编码裸 RGB 魔法值，强制走明暗双主题 `ThemeTokens`）；③ 动效清单（列表增删、抽屉展开、悬停按压对应的 `Transition::spring_duration` 渲染线程动画）；④ 空状态、加载态、错误态与超长文本截断策略。
  2. **编码后自检闭环（Mandatory Headless & Audit Gate）**：强制 Agent 在交付前依次运行 `kaguya vet` → `dev_audit_layout`（确保 **0 个** 文字裁切、**0 个** 0px 塌陷、**0 个** 浮层遮挡、**0 个** WCAG 对比度不达标） → 切换 Light/Dark 主题各跑一次快照校验。
- **自动构建发布 `docs/llms.txt` 与 `docs/llms-full.txt`**：
  扩展 `scripts/check_docs_sync.mbtx`（或独立生成脚本并在 CI 校验同步），每次 API 更新时从各包的 `pkg.generated.mbti` 接口签名文件与核心规范自动汇总生成紧凑索引 `docs/llms.txt` 与完整签名参考 `docs/llms-full.txt`，利用 MoonBit `.mbti` 零实现噪音的精确类型签名彻底消除大模型虚构函数名与参数名错误。

### 3.2 升级 Dev MCP Server（`packages/dev_host_v8/dev_mcp.mbt`）至 13 个全闭环工具

在现有 9 个运行时工具（`dev_get_diagnostics`、`dev_audit_layout`、`dev_trace_reactivity`、`dev_capture_strip`、`dev_export_wbtest`、`dev_snapshot`、`dev_act`、`dev_state`、`dev_hmr_status`）基础上，新增 4 个高杠杆工具，让 Agent 在单一 MCP 会话内完成“查 API → 写代码 → 静态检错 → 多断点视觉回归 → 固化测试”：

1. **`dev_query_api`**：按关键字或包名检索当前工作区锁定的 Kaguya `.mbti` 真实函数签名、可选参数默认值及最小用法示例，并在检测到项目依赖版本与 Skill 版本不一致时返回漂移警告。
2. **`dev_vet_and_build`**：触发 `kaguya vet` + HMR 影子增量编译，返回结构化 JSON 诊断数组（精确文件、行号、列号、错误码 `KGY001..` 与修复建议），免去 Agent 拼接终端命令解析文本。
3. **`dev_matrix_audit`**：一条指令在后台 `HeadlessApp` 上遍历指定视口矩阵（如 `800x600`、`1280x800`、`1440x900` × `Light`/`Dark` × `1.0x`/`2.0x` DPI），一次性汇总所有断点下的 `audit_layout` 异常，专治固定像素宽高导致的窄屏溢出。
4. **`dev_diff_visual`**：基于 `engine_core/raster.mbt` 已有的 `diff_framebuffer` 对比修改前后无头渲染帧，返回变更包围盒坐标、像素变化比例与差异高亮叠图，帮助 Agent 精确确认视觉改动仅影响预期区域。

### 3.3 面向 AI 代码生成的黄金模板库（Golden Recipes）与自愈诊断

- **单文件自包含黄金范式（`examples/recipes/`）**：提供经过严格 `dev_audit_layout`、明暗双主题与无障碍认证的 8–10 个高频桌面骨架（主从分栏设置台、带搜索过滤的虚拟化数据表、命令面板 `Cmd+K`、多标签工作区、流式 AI 聊天面板、表单向导与通知吐司），在 `SKILL.md` 中提供按场景直达的索引。
- **结构化自愈提示（Self-Healing `fix_hint`）**：为 `ReactiveDiagnostic`、`AutomationDispatcher` 错误与 `audit_layout` 报告统一补充面向 LLM 的 `fix_hint` 字段（例如 `TEXT_CLIPPED` 直接返回 `"Parent node #42 (key=card-title) has fixed width 120px while shaped text needs 168px; replace w(120.0) with min_width(...) or enable text wrap"`），缩短 Agent 修复轮次。

### 3.4 安全可控的运行时动态 UI 协议子集（面向 GenUI / AI 动态界面）

得益于 Kaguya 将所有渲染与交互指令收敛在纯数据驱动的 `packages/ui_protocol` 与 `ui_dsl` 上，可新增独立可选纯 MoonBit 包 **`packages/ui_dynamic`**（不用时 Release 增幅 `0B`）：

- 允许宿主应用接收大模型在运行时流式输出的受限 JSON UI Schema（仅限白名单布局容器、标准 `ui_widgets` 及预注册的宿主 Action ID，不含任意脚本执行权限），直接在原生 `NodeArena` 上挂载为 120Hz 原生控件树，并自动享有内置 `audit_layout` 校验与无障碍支持——无需嵌入 WebView 即可提供高质量原生 Generative UI。

---

## 4. 让构建出的应用更方便给 AI 操作（AI-Operable Runtime）升级方案

Kaguya 的 `packages/ui_mcp` + `packages/ui_mcp/native` + `AutomationSession` 已实现了组件作用域动态 `use_mcp_tool` / `use_mcp_resource`、单调墓碑化 `@eN`、`secret=true` 自动 `[redacted]` 脱敏、`destructive=true` 两阶段 `CONFIRM_REQUIRED` 确认以及单二进制 `--mcp-stdio` 代理（含 `ConnectExisting` / `AutoLaunch` / `Headless`）。在此基础上补齐以下五块拼图，使 Kaguya 桌面应用成为外部 AI Agent 的一等公民工作台。

### 4.1 升级单二进制自举体验（`myapp mcp` + `--background` 静默就绪）

- **现状核验**：`packages/ui_mcp/native/runtime.mbt` 已实现 `maybe_run_stdio_proxy(...)` 与 `run_window_with_mcp(...)`，支持 `--mcp-stdio`、`--auto-launch`、`--headless` 及 `kaguya_list_instances` / `kaguya_select_instance`。
- **增量升级点**：
  1. **一行统一入口 `@ui_mcp_native.handle_cli_or_run(...)`**：合并 `maybe_run_stdio_proxy` 与 `run_window_with_mcp`，同时支持简洁子命令 `myapp mcp`（等价于 `--mcp-stdio`，零破坏向后兼容）；
  2. **无打扰静默后台拉起（`--background`）**：`AutoLaunch` 拉起新实例时支持以隐藏/最小化托盘态就绪，避免后台 Agent 调用工具时突然弹出抢焦点窗口；仅当显式调用 `show_app` 或触发需要人工点击审批的 `CONFIRM_REQUIRED` 确认卡片时才唤起前台窗口。

### 4.2 引入“批量事务、暂存预览与按 Agent 来源一键回滚（Source-Filtered Undo）”

目前安全机制呈二元分布：普通操作直接生效，破坏性操作（`destructive=true`）返回 `CONFIRM_REQUIRED` 阻塞等待确认。但在真实业务中，AI Agent 常需连续执行 5–20 步可逆编辑——每步弹窗会打断自动化，不弹窗又会让用户担心无法复原。

- **在 `packages/ui_mcp` 中升级三级操作信任模型（Read / Undoable Mutation / Irreversible Destructive）**：
  1. **新增可撤销工具契约 `use_mcp_undoable_tool`**（贴合 Kaguya 现有 `ToolArgs` / `ToolResult raise ToolError` 与原生可选参数风格）：
     ```mbt nocheck
     pub fn use_mcp_undoable_tool(
       name : String,
       server? : Server,
       description? : String,
       schema? : Schema,
       summary : (ToolArgs) -> String,
       apply : (ToolArgs) -> (ToolResult, () -> Unit) raise ToolError,
     ) -> String
     ```
  2. **按 Agent 会话隔离的事务与回滚栈（`AgentActionJournal`）**：
     - 协议层新增 `mcp_begin_batch` / `mcp_preview_batch` / `mcp_commit_batch` / `mcp_undo_last`；
     - Agent 提交的每一次（或每一批）状态修改均附带 `actor_session_id` 与人类可读摘要压入应用级 `AgentActionJournal`；
     - 可逆变更无阻塞即时生效，同时在界面角落轻提示“AI 已执行 N 项修改 · [撤销]”；无论用户中途是否进行过其他不冲突的浏览操作，均可**按 Agent 会话精准一键回滚（Source-Filtered Undo）**；仅真正不可逆的外部副作用（删盘、网络发送、资金操作）才触发 `CONFIRM_REQUIRED` 强确认。

### 4.3 补齐 MCP `prompts/*` 工作流剧本与子树裁剪快照

- **Tier 1（首选：领域语义层）**：在 `packages/ui_mcp/server.mbt` 中补齐标准 MCP `prompts/list` 与 `prompts/get` 能力（`Server::prompt` / `use_mcp_prompt`），并鼓励以稳定业务领域 ID（如 `note:local:108`、`task:inbox:42`）暴露能力，让外部 Agent 连上即可发现应用自带的标准高阶操作剧本。
- **Tier 2（兜底：受控 UI 自动化层）**：在现有 `interactive_only` 过滤基础上，为 `AutomationSession::snapshot` / `kaguya_ctl snapshot` / `dev_snapshot` 新增 **`--scope @eN`（仅展开指定面板子树）** 与 **`--depth N`（最大层级深度）** 参数，将复杂大型界面的单次快照 Token 消耗进一步压缩 70% 以上。

### 4.4 消除原生系统弹窗与内嵌 WebView 的自动化“盲区”

当应用调用 `packages/platform_shell` 打开系统原生文件选择框、消息弹窗、托盘菜单，或挂载 `packages/ui_webview` 时，纯 `NodeArena` 快照无法看到窗口外部原生状态，容易导致外部 Agent 卡死或误判。

- **打通 `platform_shell` / `ui_webview` 与 `AutomationSession` 的状态桥**：
  1. 当 `platform_shell` 处于活跃模态对话框时，在 `AutomationSession::snapshot` 顶层显式输出 `@modal [file_dialog] mode=open filters=[...]` 状态节点，并返回明确状态 `WAITING_FOR_USER_FILE_PICK`（或按授权策略接入可控路径注入钩子），杜绝静默挂起；
  2. 为托盘图标与原生系统菜单提供与 `NodeArena` 一致的语义枚举与触发接口；
  3. 配合 **1.1 节的系统级原生无障碍桥**，使不走 MCP、直接基于操作系统全局无障碍树的通用桌面 Agent 也能零配置无缝操控 Kaguya 应用。

### 4.5 开箱即用的“AI Agent 连接与审计中心”标准组件

提供可选高阶组件（例如 `packages/ui_mcp/widgets` 或独立可选包，严守未导入 `0B` 增量），让每个 Kaguya 应用只需一行代码即可挂载用户可见、可控的 AI 治理面板（`agent_settings_panel(server)`）：

- **可视化开关与权限分级**：一键开启/暂停外部 AI 接入，或在 **“仅只读观测（Read-Only Token）”** 与 **“允许可撤销控制（Control Token）”** 间实时切换；
- **主流客户端一键配置**：自动生成或一键导出 Claude Desktop、Claude Code、Cursor、VS Code、Gemini CLI 的标准 MCP 配置片段；
- **实时活动流与审批/回滚台**：实时展示已连接的 Agent 会话、最近调用的工具与资源、待人工批准的 `CONFIRM_REQUIRED` 卡片，以及每一笔 `AgentActionJournal` 可撤销事务的 **[一键撤销]** 按钮。

---

## 5. 分阶段落地路线图与量化验收门禁（Phase 10–12）

延续 Kaguya 串行硬门禁节奏，分三个阶段依序推进，每阶段均需保持根模块 `moon check --deny-warn --target all`、`moon test --target all`、`packages/dev_host_v8` 校验与 `moonx scripts/check_docs_sync.mbtx` 全绿：

| 阶段 | 聚焦主题 | 核心涉及包 / 模块 | 关键交付物与量化验收标准 |
| :--- | :--- | :--- | :--- |
| **Phase 10（Wave 1）** *(`Implemented`)* | **安全闭环、平台补齐与 HMR 解绑** | `local_ipc`、`ui_mcp/native`、`platform_window`、`dev_host_v8` | 1. 删除 `ipc_stub.c` 伪随机熵回退（100% Fail-Closed + Linux `getrandom(2)`），Unix Socket 改为 `0700` 私有目录原子创建，`check_request_auth` 100% 拦截畸形与未授权批量 JSON；<br>2. 三端补齐动态 `accesskit_c` 绑定及轻量原生子树/动作回流（Windows UIA Fragment / macOS `NSAccessibility` / Linux AT-SPI），系统读屏器与 UIA/AX 探针可识别控件树与动作；<br>3. `hmr_pipeline.mbt` 自动镜像宿主真实 `moon.mod`/`moon.pkg` 与同包多文件，支持 `ui_svg`/`ui_lottie`/`ui_mcp` 无缝 HMR；<br>4. 拆分 `platform_window` 巨型 C 文件，修复 `run_window_with_mcp` 默认 `idle_wait_ms = -1` 并补齐 macOS `kqueue` 文件监视，CI 实测静止窗口唤醒次数 `== 0`。 |
| **Phase 11（Wave 2）** *(`Implemented`)* | **DX 跃升、组件分层与编译期防呆** | `ui_base`、`ui_widgets`、`ui_dsl`、`ui_reactive`、`engine_core`、`cmd/kaguya`、`ui_table`、`ui_markdown`、`ui_editor` | 1. 发布纯 MoonBit 零样式行为与焦点/键盘管理层 `packages/ui_base`，重构 `ui_widgets` 对齐增强后的 `ThemeTokens` 刻度与预设样式；<br>2. 落地统一 `kaguya` CLI 与 `kaguya vet`（静态拦截 `KGY001` 顶层 `sig.get()` 与 `KGY003` Release 依赖越界）；补齐 `ReactiveDiagnostic::DisposedDepended` 与分层 `UiChannel` 主线程投递；<br>3. 升级内置 Error Overlay 交互操作条、实时 Signal 因果图可编辑面板与 60 帧 `RewindBuffer` 滑块；<br>4. 接入确定性无头 TrueType 字形度量并通过 Taffy 核心布局 Fixture 测试集，按需孵化可选 `ui_table` / 流式 `ui_markdown` / `ui_editor`。 |
| **Phase 12（Wave 3）** *(`Implemented`)* | **AI 原生开发与可操控运行时产品化** | `ui_mcp`、`ui_mcp/widgets`、`ui_dynamic`、`dev_host_v8/dev_mcp`、`skills/`、`platform_shell`、`examples/recipes` | 1. 发布 `skills/kaguya-design/SKILL.md` 及从 `.mbti` 自动同步生成的 `docs/llms.txt` / `docs/llms-full.txt`；<br>2. Dev MCP 扩充至 13 个工具（新增 `dev_query_api`、`dev_vet_and_build`、`dev_matrix_audit`、`dev_diff_visual`）并附带结构化 `fix_hint` 与 8 个明暗双主题 0 缺陷黄金模板库 `examples/recipes/`；<br>3. `ui_mcp` 支持 `myapp mcp` + `--background` 静默就绪、标准 MCP `prompts/*`、`--scope @eN` / `--depth N` 子树快照裁剪、`use_mcp_undoable_tool` + `AgentActionJournal` 按会话一键 Undo；<br>4. 提供开箱即用的 `agent_settings_panel` 授权与审计组件，打通 `platform_shell` 模态框/托盘快照桥，落地可选纯 MoonBit `ui_dynamic` GenUI 沙箱。 |

---

## 6. 架构复盘触发条件（何时才需要调整核心路线）

在桌面端与高性能跨平台自绘应用范畴内，**坚定深耕当前的“双模 MoonBit + Uber-Quad GPU 自绘引擎 + 原生 `ui_mcp`”路线投入产出比最高**。仅当未来出现以下两类明确业务边界变化时，才需触发底层渲染后端扩展评审：

1. **重度移动端系统原生体感需求**：若未来目标扩展至 iOS / Android 消费级移动应用，且强依赖系统级原生滚动弹性、长按系统选词放大镜/翻译菜单及原生导航转场，可在保持 `ui_reactive` + `ui_dsl` + `ui_protocol` 完全不变的前提下，于 `ui_protocol` 下方新增一条 `MountBatch` 平台原生视图后端（UIKit / Android Views），与现有 GPU Uber-Quad 后端并存。
2. **第三方不受信任插件生态需求**：若应用需要允许第三方开发者或 AI 在生产环境分发带复杂业务逻辑的动态扩展包，可复用并裁剪 `dev_host_v8` 已验证成熟的二进制 `ui_protocol` 沙箱协议，引入带显式能力授权清单（网络域名白名单、存储配额、MCP 工具权限）的轻量字节码/Wasm 插件宿主，而无需改动主引擎核心。
