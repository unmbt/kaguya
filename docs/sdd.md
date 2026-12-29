# SDD 规约与 AI Vibe Coding 协同守则

## 1. 为什么 Kaguya 采用强约束 SDD

Kaguya 同时跨越四个高复杂度工程域：

1. **双编译目标协同**：同一套 `ui_reactive` / `ui_protocol` / `ui_dsl` 代码必须在 MoonBit `native`（Release）与 `js`（Dev）双后端下保持语义完全一致；
2. **宿主 / 客体二进制协议**：Dev 态通过 `mbt-v8` 的 `V8Buffer` 共享内存传递紧凑二进制指令与宿主事件；
3. **跨重载状态不变量**：组件级 HMR 依赖宿主外置状态库（Externalized Signal Store）与组件实例路径映射，任何槽位错配或旧订阅未清理都会导致幽灵回调或状态串位；
4. **高性能保留式引擎**：SoA Arena、位掩码脏更新、渲染线程弹簧动画与原生 FFI 必须在稳态帧下保持零分配、零泄漏。

为防止“战线拉长、架构漂移或边界腐化”，Kaguya 采用 **规格驱动开发（SDD, Spec-Driven Development）**：在编码前冻结分层边界、二进制协议与不可变红线，以可复现的 Headless 测试、HMR 自动化压测与 ASan 门禁驱动每个切片落地。

每个实现切片在编码前必须明确回答四个问题：

1. **归属哪一层包？**（它是否遵守单向依赖？双端包是否 100% 纯 MoonBit 且零 OS/GPU/V8 依赖？）
2. **双模式语义是否等价？**（在 Release `native` 直调与 Dev `js` 经 `V8Buffer` 批处理下，状态更新、事件派发与布局结果是否完全一致？）
3. **HMR 与资源生命周期是否闭环？**（卸载组件或子树热替换时，旧订阅者、旧句柄、旧事件槽位与已失效动画轨道是否完全回收？）
4. **用哪项自动化测试与门禁命令证明它成立？**（Headless 树快照 / PNG 像素比对 / HMR 100 次循环内存压测 / ASan 零泄漏？）

---

## 2. 需求追踪链路

```text
REQ-KGY-* ──▶ spec/ (协议 + API 契约) ──▶ 分层包实现 (双端 / Native) ──▶ Headless 测试 + HMR 压测 + 门禁回写
```

需求编号分类：

- `REQ-KGY-ARCH-*`：五层包拓扑、双模式切换、Release 零 V8 依赖与条件编译隔离。
- `REQ-KGY-REACT-*`：Run-once 视图构建、`Signal[T]`、`Memo[T]`、`Effect`、微任务批量调度（Batch Scheduler）与双端 Store 抽象。
- `REQ-KGY-PROTO-*`：单源 `ui_protocol`、`V8Buffer` 共享内存二进制命令流编解码、帧末单次 Flush 与事件反向派发协议。
- `REQ-KGY-HMR-*`：宿主外置状态库、组件边界注册与 `BodyHash` Diff、局部子树热替换、错误边界/Error Overlay 与 V8 Context 静默回收。
- `REQ-KGY-SYNTAX-*`：纯 MoonBit 声明式 API 人体工学、Phase 1 显式 `component(...)` 与 Phase 2 Dev-only 保留行号源码注入器。
- `REQ-KGY-ENGINE-*`：SoA 扁平 Arena、位掩码脏更新（Dirty Bitmask）、Flexbox/Grid 布局、系统原生文本排版与渲染线程 120Hz 弹簧动画。
- `REQ-KGY-TEST-*`：Headless 运行器、虚拟时钟确定性步进、节点树 Dump、脚本输入注入与 PNG 离屏截图回归。
- `REQ-KGY-AGENT-*`：统一 `AutomationDispatcher`、无头确定性批处理（`--tree`/`--snap`/`--strip`/`--script`）、Dev 本机 JSONL IPC（含 `state`/`errors`/`hmr_wait`/`rewind`）与低 Token `kaguya ctl` CLI。
- `REQ-KGY-MCP-*`：`platform_window` 跨线程唤醒原语与独立可选 `packages/ui_mcp`（单二进制 `--mcp-stdio` 薄代理 + Tier 1 业务 Tool/Resource + Tier 2 opt-in 通用 UI 操控）。

---

## 3. 六条不可变架构红线（Core Invariants）

任何阶段、任何贡献者或 AI Agent 都**绝不可**突破以下六条红线：

| 红线编号 | 红线名称 | 强制正确做法 | 严禁出现的反模式 |
| :--- | :--- | :--- | :--- |
| **红线 #1** | **Release 零 V8、零预处理器与按需链接** | Release 构建直接 `moon build --target native`，仅链接 `ui_*` 与 `engine_core`；`dev_host_v8` 隔离于独立子模块 `packages/dev_host_v8/moon.mod`（`moon.work`），`bridge_native.mbt` 直接调用引擎内部函数并保持 Pay-for-what-you-use 最小体积 | **严禁**将 `dev_host_v8` 或 `unmbt/v8` 引入根 `moon.mod` 或 Release 依赖图；**严禁**让 Release 源码依赖自定义预处理器才能通过 `moon check` |
| **红线 #2** | **协议单源无漂移** | 所有 `Opcode`、`Style` 枚举、`NodeType` 与二进制读写器统一定义于纯 MoonBit 包 `ui_protocol`，供 Native Host 与 JS Guest 共用 | **严禁**在 JS 侧手写一套编码器、在 Native/C 侧另手写一套解码器；**严禁**在热路径使用 JSON 字符串跨 V8 边界同步节点树 |
| **红线 #3** | **帧末单次跨界 Flush** | Dev 模式下，单帧内所有 `create_node` / `set_style` / `set_text` / `mount_child` 写入共享 `V8Buffer`，帧末仅触发**一次** `__host_flush(byte_len)` | **严禁**每个节点创建或每次属性变更单独调用一次 `register_value_fn` 跨 FFI 边界 |
| **红线 #4** | **业务源码 100% 合法 `.mbt`** | 开发者编写的组件源码必须是标准 MoonBit 语法，官方 LSP 100% 可解析、类型检查与跳转；Dev HMR 注入仅作用于临时构建副本并严格保持行号 1:1 对齐 | **严禁**为了语法糖发明破坏官方 `moonc` / LSP 的专有方言作为必选前提 |
| **红线 #5** | **动画脱离视图 & 稳态零分配** | 视图代码只声明目标样式与动画曲线参数；120Hz 物理插值（Spring/Tween）完全在 `engine_core` Retained Track 中推进，帧间不回调 JS；稳态帧（无节点增删）不触发堆扩容 | **严禁**在每帧渲染回调里唤醒 JS/Signal 推进动画帧；**严禁**全树重建式 VDOM Diff |
| **红线 #6** | **Headless 优先与状态安全隔离** | 所有布局、响应式、动画步进与 HMR 子树替换逻辑必须可在无窗口的 Headless + 虚拟时钟模式下确定性验证；HMR 异常必须被捕获并降级为 Error Overlay | **严禁**把核心引擎逻辑与真实 OS 窗口事件循环强耦合导致无法无头单测；**严禁**因 Guest 热更代码抛错导致 Native 宿主崩溃 |

---

## 4. 五步交付节奏

1. **锁定需求与切片边界**：在 [requirements.md](spec/requirements.md) 与 [roadmap-and-acceptance.md](spec/roadmap-and-acceptance.md) 认领单个 `REQ-KGY-*` 切片，明确所属 Phase 与输入输出。
2. **先对齐契约与 ADR**：校验 [protocol-and-bridge-contract.md](spec/protocol-and-bridge-contract.md) 与 [moonbit-api-contract.md](spec/moonbit-api-contract.md)；若需调整架构决策，必须在 `docs/decisions/` 新增递增编号 ADR，**严禁覆写历史已 `Accepted` 的 ADR**。
3. **最小切片实现**：遵循“双端纯 MoonBit 包同时过 `--target native` 和 `--target js`”原则，按单模块/单特性小步实现。
4. **门禁验证**：
   ```bash
   # 格式与静态检查（主模块全目标 + 独立 V8 Dev 宿主子模块）
   moon fmt --check
   moon info
   moon check --deny-warn --target all
   moon test --target native -v
   moon test --target js -v

   # 独立 V8 Dev 宿主工作区校验（仅 Native，不影响根模块零 V8 约束）
   cd packages/dev_host_v8 && moon check --deny-warn --target native . && moon test --target native -v .
   ```
   涉及 `engine_core` / `dev_host_v8` 跨 FFI 内存逻辑时，补充 Native ASan 压测门禁（详见 [roadmap-and-acceptance.md](spec/roadmap-and-acceptance.md)）。
5. **审阅 `.mbti` 并回写证据**：检查各包生成的 `pkg.generated.mbti` 确认公开 API 变更符合预期，并在 [requirements.md](spec/requirements.md) 回写需求状态与验证命令输出摘要。

---

## 5. AI Vibe Coding 协同守则

1. **禁止“一把梭”跨阶段生成**：严格遵循 **Phase 0 → Phase 1 → Phase 2 → Phase 3**。在 Phase 1 跑通 `V8Buffer` 命令流 + 宿主外置状态 + 组件级 HMR 闭环之前，**严禁**提前编写复杂富文本、自定义 SFC 编译器或重型控件库。
2. **双端编译即刻回归**：修改 `ui_reactive`、`ui_protocol`、`ui_dsl`、`ui_widgets` 任意文件后，必须同时运行 `moon check --target native` 与 `moon check --target js`，确保未误引入单后端专有 API。
3. **利用 Headless 自检闭环**：修改布局、渲染或 HMR 逻辑后，优先通过 `HeadlessApp` 导出节点树快照（JSON/Text Dump）与离屏 PNG，用确定性断言替代人工目测。
4. **尊重 `mbt-v8` 内存安全约定**：在 `dev_host_v8` 中调用 `unmbt/v8` 时，及时释放短生命周期 `V8Value`（`.dispose()`），在 Context 静默回收前完成 `V8Buffer` 与旧回调解除绑定，严禁绕过 `Isolate::heap_statistics()` 泄漏阈值守卫。
5. **自动化脚本统一 `.mbtx`**：所有工程辅助脚本（如构建 Dev Bundle、运行 HMR 压测、生成截图基线）统一编写为纯 MoonBit `.mbtx` 脚本，通过 `moonx` 执行。
