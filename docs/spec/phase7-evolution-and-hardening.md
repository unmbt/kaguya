# Kaguya 架构审计勘误、体验优化与 AI-Native 演进规划（Phase 7–9）

> 文档状态：`Proposed`（基于 `unmbt/kaguya` commit `0ce3afd`，Phase 0–6B 基线，并经源码逐项核验勘误）
>
> 关联文档：[分阶段路线图与验收门禁](roadmap-and-acceptance.md) · [需求规格矩阵](requirements.md) · [ADR 索引](../decisions/README.md) · [SDD 规约](../sdd.md)

## 1. 总体架构评估结论

Kaguya 现有的五层架构（`ui_reactive` → `ui_protocol` → `ui_dsl / ui_widgets` → `engine_core / platform_window` → `dev_host_v8 / hmr_injector`）以及三大核心设计——**基于 `mbt-v8` 与 Native AOT 的同源双模架构**、**带代际句柄的保留式 SoA `NodeArena` + 单 Pass Uber-Quad GPU 管线**、**一等公民虚拟时钟 Headless + 可选双角色 `ui_mcp`**——在编译型跨平台 GUI 领域具备清晰且稳健的差异化优势，**顶层架构无需推翻重构**。

后续演进聚焦三条主线，并严守 [SDD 六条不可变架构红线](../sdd.md)：
1. **底层契约硬化与平台断层收口（Phase 7A）**：修复源码审计定位的 `for_each` HMR 槽位错位、`V8Buffer` 单命令/大事件边界、`AutomationSession` `@eN` 重编号移位误点、CPU/GPU 双字形缓存全清尖峰、Linux 系统剪贴板桩与 Dev/Headless 诊断接线缺口。
2. **渲染、文本塑形、大列表与三端补齐（Phase 7B / 7C）**：将 Windows/Linux 现代文本塑形（DirectWrite / HarfBuzz + 彩色 Emoji）、GPU 交换链脏矩形局部重绘、解析解弹簧、大列表 `Double` 偏移与预编译 `kaguya-dev-host`（Phase 7B）与 macOS 原生后端（Phase 7C）解耦推进，避免单平台真机条件阻塞整体节奏。
3. **零噪音 DX 与 AI-Native 开发/操控双闭环深化（Phase 8 / 9）**：结合 MoonBit 原生可选参数与可组合 `Style::of([...])` 消除 `Some(...)` 样板噪音；在统一 `DevAutomationServer` 底座上补齐 Dev MCP 布局审计与回放导出，并升级 `ui_mcp` 的作用域动态工具注册、虚拟列表屏外可达性与安全防注入护栏。

---

## 2. 必修硬化与底层改进清单（Phase 7A，P0–P1）

以下条目均已在基线代码库中精确定位并核验现状边界：

### 2.1 `ui_dsl::for_each` 的 HMR 状态槽位冲突、重排冗余与上下文断链

- **源码定位**：`packages/ui_dsl/dsl.mbt:956-1103`
- **核验现状**：
  1. **下标路径导致 HMR 串状态**：第 `1068` 行使用 `let item_path = "\{base_path}/item#\{idx}"`（当前数组下标而非业务主键 `k`）构造组件实例路径；列表头部/中部增删元素并触发 HMR 后，存活项在 `HostStateStore` 中的 `(ComponentInstancePath, SlotKey, TypeTag)` 键全部错位。
  2. **重排比较基准陈旧**：第 `1060-1064` 行将新索引直接与删除前的 `prev_order` 比较，删除首项后下方所有未变动元素都会触发 `attach_child_to_parent` 重排指令。
  3. **自定义 Context 断链**：`show`（第 `963` 行）与 `for_each`（第 `1029` 行）仅手动捕获并重注入了 `theme_ctx`，父级通过 `@ui_reactive.provide(...)` 提供的自定义上下文在动态分支重跑时会丢失。
  4. **列表项内部更新粒度**：`render(item)` 仅在新 key 首次挂载时执行一次，同 key 项内部字段变化时需调用方手动拆分细粒度 `Signal`。
- **改进方案**：
  - **兼容式稳定键路径**：当前 `for_each` 泛型签名为 `pub fn[T, K : Eq + Hash] for_each(...)`（`K` 无 `Show` 约束）。新增稳定实例键编码（提供 `key_id~ : ((K) -> String)?` 可选参数或基于 `K : Show` 的 `for_each_keyed` / 稳定哈希回退），使 `item_path` 变为 `"\{base_path}/key#\{escape_instance_key(...)}"`，杜绝下标错位并保持 API 平滑演进。
  - **最小重排**：先从 `prev_order` 过滤本轮已移除 key 得到 `surviving_order`，再结合最长递增子序列（LIS）或首尾匹配跳过无需移动的节点。
  - **全量上下文快照透传**：在 `ui_reactive` 新增 `capture_context_snapshot()` / `with_context_snapshot(snap, f)`，由 `show`、`for_each` 与 `overlay` 统一继承完整 `Context` 链。
  - **列表项响应式增强**：引入 `Selector[K]`（选中行切换 $O(1)$ 仅唤醒旧/新 2 项）与可选变体 `for_each_reactive`（向 `render` 传入 `(key : K, item_sig : Memo[T])`）。

### 2.2 `V8Buffer` 大载荷命令、反向大事件与事务分段刷写

- **源码定位**：`packages/ui_protocol/bridge.mbt:3, 211-218`、`packages/ui_protocol/bridge_js.mbt:10-30`、`packages/dev_host_v8/v8_bridge.mbt:3-7, 213-242, 305-320`
- **核验现状**：
  - `ui_protocol/bridge.mbt` **已具备** `DEFAULT_AUTO_FLUSH_BYTES = 3 MiB` 的自动分段冲刷，普通大列表挂载多条小指令不会因 `4 MiB` 上限直接失败；
  - **真实剩余风险点有三处**：
    1. **单条超大命令硬失败**：单条命令编码超过 `4 MiB`（如高分辨率内联 `SetImage` RGBA 载荷）时 `bridge_js.mbt:15` 直接返回 `-1`；
    2. **反向大事件硬失败**：`DEFAULT_EVT_BUF_BYTES` 固定 `64 KiB`，粘贴/拖放超过 `64 KiB` 的富文本时 `v8_bridge.mbt:311` 直接返回 `-2` 丢弃事件；
    3. **事务中段过早提交**：当 `BeginTx..CommitTx` 区间内触发自动分段冲刷时，当前 `__host_flush` 会直接应用半截事务帧。
- **改进方案（严守红线 #2 协议单源无漂移）**：
  - **不另写 JS 专属编码器**，保留 `ui_protocol/codec.mbt` 纯 MoonBit 单源 `CommandWriter`；
  - 将共享传输拆分为 `__host_flush_chunk(len, epoch)`（仅追加消费至宿主帧暂存队列，不提前触发提交）与帧末 `__host_commit(len, epoch)`，保证跨块事务原子性；
  - 对单条超大载荷命令（`> 3 MiB`）提供分片传输或宿主侧二进制句柄（`blob_id`），对超过 `16 KiB` 的反向事件载荷（剪贴板粘贴/拖放）改为事件帧携带临时 `payload_id`、由 Guest 按需分段拉取。

### 2.3 `AutomationSession` 的 `@eN` 单调持久化、层级缩进与密码框脱敏

- **源码定位**：`packages/engine_core/automation.mbt:195-335`、`packages/ui_protocol/types.mbt`
- **核验现状**：
  1. 虽然 `resolve_ref` 已校验 `(node_id, generation, test_id)`，但 `build_compact_lines` 每次执行 `snapshot` 或 `diff_with_current`（含 `ui_act(..., settle=true)`）时都会重置 `idx = 1` 并清空重填 `self.refs`。若上方新插入控件，原有 `@e3` 会被静默覆写为相邻控件，导致旧记忆中的 `@e3` 误点错误按钮。
  2. 当前紧凑快照为单层扁平列表，丢失容器层级上下文（无法区分不同列表行中的同名 `"Delete"` 按钮）。
  3. `format_compact_node_body` 与 `A11yTreeSnapshot` 当前明文输出所有 `TextInput` 的 `value`，缺少敏感输入脱敏标记。
- **改进方案**：
  - 在 `AutomationSession` 中维护会话期单调递增 `next_ref_seq : Int32`、`node_to_ref : Map[(UInt32, UInt32), String]`（以 `(NodeId, Generation)` 为键）以及已卸载墓碑集 `tombstones`：存活节点在会话期内恒定保持同一 `@eN`，卸载后永不复用，访问墓碑或失效引用一律返回 `STALE_REF`。
  - 紧凑文本快照按语义树深度添加 2 空格缩进，保留父容器归属上下文。
  - 在 `A11yProps` 与 `text_input` 新增 `secret~ : Bool = false`（`A11Y_STATE_SECRET` 标志位）；在紧凑快照、AccessKit JSON 与日志输出中强制掩码为 `value="[redacted]"`，零明文泄露。

### 2.4 CPU `glyph_cache` 与 GPU R8/RGBA8 图集的分架 LRU 淘汰

- **源码定位**：`packages/engine_core/text.mbt:104, 189-191`、`packages/engine_core/gpu_batch.mbt:370-377, 436-443`
- **核验现状**：
  - CPU 侧 `glyph_cache` 达到 `MAX_GLYPH_CACHE_ENTRIES (4096)` 时直接整表 `glyph_cache.clear()`；
  - GPU 侧 `GpuSceneCompiler` 的 R8 `entries` 与 RGBA8 `rgba_entries` 货架满页时同样整表 `.clear()` 并触发全页重建，CJK 大字符集长列表滚动或字号变化期间易引发周期性重光栅化尖峰。
- **改进方案**：
  - CPU `glyph_cache` 升级为双代（Two-Generation）或访问帧戳 LRU 淘汰；
  - GPU R8/RGBA8 图集按 Shelf 记录 `last_used_frame`，满页时优先回收最冷的整条 Shelf（禁止整页 `clear()` 抖动）。

### 2.5 平台桥接真实度、根模块默认目标与 Dev 诊断默认接线

- **源码定位**：`packages/platform_window/window_stub.c:1576, 2418-2523`、`packages/platform_window/window.mbt:1027`、`packages/dev_host_v8/cmd/kaguya_dev/main.mbt:512-560`、`packages/ui_reactive/reactive.mbt:102, 683-695`、`moon.mod:24`
- **核验现状与改进**：
  1. **Linux 真实剪贴板与 XIM 锚点**：当前非 Windows 剪贴板仅使用 `64 KiB` 静态进程内缓冲区 `g_kgy_clip_fallback`，`kaguya_win_set_ime_rect` 仅实装 Windows。Phase 7A 补齐 Linux X11 Selections（`CLIPBOARD` / `UTF8_STRING`）与 XIM `XNSpotLocation` 候选框坐标同步。
  2. **根 `moon.mod` 默认目标**：将 `preferred_target = "wasm"` 修正为 `preferred_target = "native"`（双端纯包继续通过 CI `moon check --deny-warn --target all` 门禁），避免本地直接执行 `moon test` 因 `platform_window` / `cmd/*` 报错。
  3. **响应式诊断护栏默认接线**：`ui_reactive` 在 Phase 3 **已实现** `ReactiveDiagnostic::{UntrackedRead, DisposedMemoRead, EffectCycleDetected}`，但目前仅在单测中启用。Phase 7A 将在 `dev_host_v8`、`kaguya_dev` 与 `HeadlessApp` 默认开启 `set_diagnostics_enabled(true)`，审查并消除 `ui_dsl`/`ui_widgets` 内部假阳性，并将告警透传至控制台、Dev Inspector 与 Dev IPC。
  4. **彻底静止零唤醒（Release + Dev 双收口）**：`NativeWindow::run_loop` 已基于 `wait_events`/`wake()`，但空闲仍带 `idle_wait_ms = 5000` 定时唤醒，且 `kaguya_dev` 仍为 `25ms` 轮询 + 定时 `stat(mtime)`。Phase 7A 将 `run_loop` 无动画等待升级为无限阻塞（`-1` / `INFINITE`，仅由 OS 事件或 `wake()` 唤醒），并将 `kaguya_dev` 文件变更检测改造为 OS 文件监视（Win32 `ReadDirectoryChangesW` / Linux `inotify`）触发 `wake()`，实现 Release 与 Dev 双态空闲 CPU `< 0.05%`。

---

## 3. 跨框架能力演进与取舍矩阵（Phase 7B–9）

| 拓展特性 | 策略与落点 | 收益与边界条件 |
| :--- | :--- | :--- |
| **现代文本塑形（DirectWrite / HarfBuzz）+ 彩色 Emoji + ASCII 快路径** | **必做（Phase 7B）** | 替换 Windows GDI `GetTextExtentPoint32W` 与 Linux 单码点 `FT_Load_Glyph`；纯 ASCII 走零分配快路径，复杂脚本/连字/Kerning/RTL 走动态加载 DirectWrite（Windows）与 `dlopen` HarfBuzz+FreeType（Linux）；彩色 Emoji 路由至现有预乘 `u_rgba_atlas`（Kind `4`）。 |
| **GPU 交换链脏矩形局部重绘（Swapchain Damage `Ages`）** | **必做（Phase 7B）** | 追踪最近 4 个后备缓冲区历史脏矩形并集（最多合并 8 个不相交 Scissor），光标闪烁/按钮悬停等局部变化不再全屏重绘。 |
| **`virtual_list` `Double` 偏移、动态行高锚点与离屏测量裁剪** | **必做（Phase 7B）** | 消除百万行级 `Float` 尾数精度抖动，引入“首可见锚点行 + 相对偏移”防上方变高跳变，普通 `scroll_view` 对离屏子树延迟精细文本测量。 |
| **渲染线程解析解弹簧（Analytic Spring）** | **推荐（Phase 7B）** | 以阻尼谐振子闭合解析解替代 `rk4_spring_step` 固定步长数值积分，虚拟时钟大步进（如一次 `500ms`）与千轨并发均保持 $O(1)$ 精确求值与速度连续性。 |
| **预编译 `kaguya-dev-host` 分发** | **高优（Phase 7B）** | 消除当前 `scripts/kaguya_dev.mbtx` 需本机 MSVC (`vcvars64.bat`) 现场编译链接 `dev_host_v8` 的门槛，仅需 `moonc` 编译纯 JS 即可秒启 GPU HMR 窗口。 |
| **macOS 原生后端（Cocoa + Metal + CoreText + IME）** | **必做但独立解耦（Phase 7C）** | 延续零重型外部 SDK 胶水路线，单 `.m` 文件封装 `NSWindow`、`CAMetalLayer`（复用 5 原语 Uber-Quad MSL）、`CADisplayLink` 120Hz、CoreText、`NSTextInputClient` 与剪贴板；独立切分为 Phase 7C 避免阻塞 Windows/Linux 迭代。 |
| **零 `Some(...)` 可选参数 + 可组合 `Style::of([...])` + 零样板 HMR 状态** | **必做（Phase 8）** | 双管齐下降低声明式代码噪音（详见第 4 节 & ADR-011）。 |
| **可选桌面外壳套件（`packages/platform_shell`）与 `accesskit_c` 无障碍桥** | **推荐（Phase 8）** | 独立可选包提供原生菜单、托盘、文件对话框、系统通知、全局快捷键与签名更新器（未导入 Release 增幅 `0B`）；通过可选 `accesskit_c` 或最小 UIA/AT-SPI/NSAccessibility 提供者桥接补齐真实屏幕阅读器聚焦。 |
| **AI-Native Dev MCP + 作用域动态 `ui_mcp` + 屏外检索与安全护栏** | **必做（Phase 9）** | 详见第 5 节 & ADR-012。 |
| **按需懒加载混合 WebView（`packages/ui_webview`）** | **可选拓展（Phase 9）** | 严禁进入 `engine_core`；独立包 + 首次挂载节点才 `dlopen` WebView2 / WKWebView / WebKitGTK，零冷启动与体积税。 |
| **GPU 矢量轮廓直接渲染字体** | **远期探索（Deferred）** | 适合无限缩放画布/白板场景；常规桌面 UI 保持系统塑形 + LRU 图集性价比最高。 |
| **机器码进程内热补丁 / 全量改用 OS 原生控件树** | **明确不采纳（Rejected）** | 违背 Kaguya 同源 `mbt-v8` + Release AOT 双模架构与保留式自绘 GPU 性能优势（见 NG-01 ~ NG-05）。 |

---

## 4. 开发体验（DX）系统性提升方案（Phase 8，对应 ADR-011）

### 4.1 两层并举消除 `Some(...)` 样板噪音

核验 `packages/ui_dsl/dsl.mbt` 可知：`radius~ : Float = 0.0` 已无需 `Some(...)`，但 `bg~ : Color? = None`、`border_width~ : Float? = None`、`border_color~ : Color? = None`、`opacity~ : Float? = None`、`shadow~ : BoxShadow? = None`、`test_id~ : String? = None` 等仍强制调用方书写 `Some(...)`。

改进采用**向后兼容的两层方案**：
1. **利用 MoonBit 原生可选参数 `param? : T`**：将新/升级后的容器与控件可选样式参数（如 `bg? : Color`、`border_width? : Float`、`border_color? : Color`、`test_id? : String`）迁移为 MoonBit 原生 `param? : T` 签名，调用方可直接写 `bg=color`、`border_width=1.0`、`test_id="todo-row"`，**零数组分配、零额外概念**（兼容透传 `Option` 时使用 `bg?=opt`）。
2. **引入可组合样式包 `Style::of([...])`**：面向跨组件复用与动态响应式样式覆盖场景，提供不可变可合并样式包（后项覆盖前项，显式支持零值覆盖如 `pad(0.0)`；纯静态属性在挂载期一次性折叠为单次 `SetLayoutStyle`/`SetVisualStyle`，仅动态属性创建细粒度 `Effect`，保证 Run-once 零稳态开销）：

```mbt nocheck
let base_card = Style::of([
  gap(8.0),
  pad_xy(12.0, 8.0),
  bg_dyn(fn() { use_theme().bg_surface }),
  border(1.0, theme_border()),
  radius(8.0),
])

row(style=base_card.merge([pad(16.0)]), test_id="todo-row", children=[
  text_dyn(fn() { "Count: \{count.get()}" }, size=16.0),
])
```

> 注：保持 `test_id`（语义与自动化锚点）与列表 `key`（`for_each` diff 主键）语义正交，不混用命名。

### 4.2 基于 `#derive(ToJson, FromJson)` 的零样板 HMR 状态持久化

- **现状核验**：`ui_reactive::use_signal_json` 本身已基于 `T : ToJson + @json.FromJson` 约束，示例 `counter_todo.mbt` 仍手写数十行 `ToJson`/`FromJson`。此外，`hmr_injector` 是轻量词法/语法重写器而非全量类型推导器，**不应**在词法层猜测局部变量的静态类型。
- **改进方案**：
  - 将示例与业务结构体全面迁移至 MoonBit 标准 `#derive(ToJson, FromJson)`；
  - 在 `ui_reactive` 提供统一的状态保留接口策略：保留基础标量 `StateCodec` 二进制快路径，并为支持 `ToJson + @json.FromJson` 的所有类型（涵盖标量、数组与派生结构体）提供统一的 `use_state` / `use_signal_json` 简写，由 MoonBit 编译器 Trait 分派而非脆弱的词法类型猜测完成零样板持久化。

### 4.3 因果重绘追踪、Inspector 样式导出与单组件 `--preview`

- **因果提交日志（`--trace`）**：利用 `hmr_injector` 注入源码位置元数据与 `ui_reactive` 依赖图，在 Dev 模式与 `kaguya_ctl` 中输出每帧因果摘要：
  `[Frame #142] 1.18ms | signal 'todos#1' mutated at app.mbt:48 -> 3 effects ran, 4 nodes laid out, 0 glyphs rasterized`
- **Dev Inspector 增强**：在现有 `F12` 拾取与四层盒模型基础上支持实时微调 `gap` / `padding` / `radius` / 主题色并一键复制对应 MoonBit `Style::of([...])` 代码片段。
- **单组件沙箱预览**：`moonx scripts/kaguya_dev.mbtx --preview <pkg>:<component_fn>` 支持隔离挂载、热更与截图回归单个组件，无需启动完整应用路由。

---

## 5. AI-Native 双闭环架构升级（Phase 9，对应 ADR-012）

### 5.1 Build Loop：让 AI Agent 高效、零漂移地编写与自修复 Kaguya 应用

1. **Kaguya 专属 `AGENTS.md` + 随工具链同步的 `SKILL.md` + CI 代码块门禁**：
   - 将根目录当前 53 行通用 MoonBit 模板 `AGENTS.md` 升级为 Kaguya 专属架构守则（涵盖六条不可变红线、Run-once 禁止顶层裸读 `Signal::get()`、`/// @component` 规范、`for_each` 稳定键约定、双端包禁止混入 Native FFI 与无头自检命令流）；
   - 扩充现有 `kaguya_ctl skill`（已具备简版 CLI 指南）并与仓库内 `skills/kaguya/SKILL.md` 同源同步；
   - 在 CI 中新增 `check_docs_sync` 门禁，自动提取 `README` / `docs/` / `SKILL.md` 中的可编译 MoonBit 代码块执行 `moon check --deny-warn`，防止文档 API 漂移。
2. **基于统一 `DevAutomationServer` 暴露开发态 Dev MCP Server**：
   - 避免与现有 `DevAutomationServer` 重复造协议：先在 `DevAutomationServer` IPC 与 `kaguya_ctl` 扩展以下 5 项开发态能力，再通过薄 MCP Stdio 代理（复用 `packages/ui_mcp` JSON-RPC 2.0 内核）向编码 Agent 暴露：
     - `dev_get_diagnostics`：返回结构化 `moonc` 编译错误、HMR 注入错误、V8 异常堆栈（1:1 `.mbt` 行号）与 `ReactiveDiagnostic`（含 `UntrackedRead`）。
     - `dev_audit_layout`：自动扫描 `NodeArena` 布局/视觉缺陷——文本溢出裁剪、Flex 子项坍缩至 `0px`、兄弟浮层遮挡可交互节点、前背景对比度不足 WCAG 阈值——返回精确 `component_id` 与 `instance_path`。
     - `dev_trace_reactivity`：返回最近 N 帧 Signal 变更因果链与未追踪读取记录。
     - `dev_capture_strip`：按指定虚拟时间点序列生成关键帧长条 PNG。
     - `dev_export_wbtest`：将探索性交互会话与最终语义快照导出为标准 `*_wbtest.mbt` 虚拟时钟回归测试。
3. **`HeadlessApp` 假桌面副作用桩**：
   - 内置可编程 Mock Clipboard、预设文件对话框返回路径、通知/外链捕获记录与多窗口焦点切换桩，让 Agent 在无图形界面 Linux CI 中端到端验收桌面业务流。

### 5.2 Operate Loop：让构建出的应用更安全、精准地被 AI Agent 操控

1. **按组件 `ReactiveScope` 动态注册/注销业务 MCP 工具**：
   - 在 `packages/ui_mcp` 新增 `Server::unregister_tool` / `unregister_resource` 与 `notifications/tools/list_changed` 广播，并提供 `use_mcp_tool(...)` / `use_mcp_resource(...)` 钩子：随路由页面、抽屉或 `modal` 挂载自动暴露专属业务工具，随 `ui_reactive::on_cleanup` 卸载自动注销；多窗口/多实例同名冲突时通过 `window_id` 或组件前缀显式消歧。
2. **虚拟列表与折叠容器的“屏外语义可达性”**：
   - 在 `virtual_list` / `scroll_view` 语义节点输出窗口化元数据：`@e12 [list] "Orders" window=0..24 total=100000 can_scroll_y=true`；
   - 在 `ui_act` 扩充 `scroll_to_index(index=...)` 与 `scroll_page(direction=...)`，并支持 `virtual_list` 绑定纯数据检索回调 `on_agent_query~ : ((String) -> Array[Int32])?` 实现一步定位与 `reveal_and_focus`。
3. **确定性因果收敛回执（Post-Settle Receipt）**：
   - 扩展 `ui_act(..., settle=true)` 返回结构：除单调 `@eN` 的 `+ / - / /` 语义增量 Diff 外，附带本轮触发的 Live Region 播报文本列表与挂起异步任务计数（`pending_tasks`），彻底消除 Agent 侧盲目 `sleep` 轮询。
4. **运行时隐私脱敏、两阶段高危确认与 IPC 分级会话令牌**：
   - **密码框脱敏**：复用 Phase 7A 的 `secret=true`（`[redacted]`），保障快照与日志零明文凭证泄露；
   - **高危动作两阶段确认**：支持对 Tier 1 业务工具与 Tier 2 按钮声明 `destructive=true` 策略；首次调用触发 UI 高亮确认态并返回短效一次性 `confirm_token` 与影响摘要，仅在用户确认（HITL）或高权限宿主携带 `confirm_token` 二次确认后执行，阻断间接 Prompt Injection；
   - **IPC 分级会话令牌**：升级 `packages/local_ipc`，宿主启动时通过 CSPRNG 生成分级令牌（`readonly_token` / `control_token`）写入 `0600` / 用户 DACL 受限注册表并在握手帧校验，用于防无意串连、防端点路径猜测以及统一支持未来可选的 `127.0.0.1` Streamable HTTP 鉴权（说明：同 OS 用户下能读取受限注册表的恶意进程仍属于 OS 同用户信任边界，因此高危副作用的最终防线应依赖进程内 UI 确认与两阶段 `confirm_token`）。
