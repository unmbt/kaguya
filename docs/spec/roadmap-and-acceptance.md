# 分阶段执行路线图与验收门禁

自研 GUI 框架最大的风险是**同时铺开过多战线**（渲染器、文本引擎、布局引擎、响应式、HMR、DSL 齐头并进导致长期无法运行闭环）。Kaguya 严格按 **Phase 0 → Phase 3** 串行推进，每个阶段都以可运行、可度量的硬门禁作为进入下一阶段的前提。

---

## 阶段总览

| 阶段 | 目标定位 | 周期预估 | 核心交付物 | 不可绕过门禁 |
| :--- | :--- | :--- | :--- | :--- |
| **Phase 0** | 架构骨架与单源协议底座 | 3–5 天 | 五层包骨架、`ui_protocol` 二进制编解码、极简 `HeadlessApp` 树壳子、`mbt-v8` `V8Buffer` 冒烟通路 | 双端 `moon check --deny-warn` + 协议往返单测 + `V8Buffer` 零拷贝联通 |
| **Phase 1** | **核心壁垒闭环**（Dev HMR + Release Native） | 2–3 周 | `ui_reactive`、`ui_dsl`（方案 B 显式 `component`）、SoA `NodeArena` + `Dirty Bitmask`、基础 Flexbox + 简单 2D 后端 + Headless PNG、`dev_host_v8`（状态外置 + 局部子树替换 + Error Overlay + Context 轮转） | **双模式等价测试 + 200 次 HMR 连续热更 0 泄漏（ASan/LSan）+ < 200ms HMR 延迟** |
| **Phase 2** | 核心渲染打磨与零样板 DX | 4–6 周 | 完整 Flexbox/Grid、三平台原生文本排版（Core Text / DirectWrite / Pango+HarfBuzz）与 IME、渲染线程 120Hz 物理弹簧轨道、**方案 A Dev-only 保留行号 HMR 注入器** | **虚拟时钟 60 帧动画期间 JS 回调 = 0 + 稳态帧 0 堆分配 + 注入器 1:1 行号测试** |
| **Phase 3** | 组件生态与开发者工具 | 持续迭代 | `virtual_list`、富文本/多行输入框、无障碍（A11y）树、实时 Dev Inspector、按需评估薄层 `.mui` SFC 可选前端 | **100k 行虚拟列表 120fps + 跨平台截图回归基线** |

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
1. **方案 A Dev-only 源码 HMR 注入器**：纯 MoonBit 保留行号重写器，支持 `/// @component` 与 `use_signal(...)` 自动改写为 `hmr_boundary` 与 `use_signal_keyed("var#idx", ...)`，彻底消除业务代码中的手工 HMR 样板。
2. **渲染线程 120Hz 动画轨道**：在 `engine_core` 实现 RK4 物理弹簧（速度保留可打断 + 静止休眠）与标准缓动补间（Tween），接入虚拟时钟确定性步进。
3. **完整布局引擎**：接入 Taffy/Yoga C ABI 或完善纯 MoonBit Flexbox + Grid 布局。
4. **系统原生文本与 IME**：macOS Core Text、Windows DirectWrite、Linux Pango/HarfBuzz，实现 Shaping 与 Line-Breaking 双层缓存分离及系统输入法组合框定位。

### 硬性验收门禁
- **注入器 1:1 行号门禁**：随机/回归测试集覆盖多行注释、字符串插值、嵌套闭包与泛型组件，重写前后行数 100% 相等，故意触发的运行时错误堆栈行号与原始 `.mbt` 完全一致。
- **动画零跨界门禁**：虚拟时钟推进 60 帧弹簧动画，断言 `dev_host_v8` 的 V8 调用计数增量严格为 `0`，且第 15/30/60 帧 Headless PNG 命中回归基线。
- **稳态帧零分配门禁**：在连续 1,000 帧属性/动画更新压测中，统计 Arena 扩容与稳态帧热路径堆分配次数为 `0`。

---

## Phase 3：组件生态、无障碍与开发者工具

### 交付切片
1. 高性能 `virtual_list`（动态/固定行高，仅挂载可视区 + 缓冲区节点）。
2. 完整 `text_input` / 多行富文本编辑（选区、剪贴板、撤销栈、IME 候选框）。
3. 平台原生无障碍（Accessibility）树桥接（AccessKit 或平台原生协议）。
4. 内置 **Kaguya Dev Inspector**（节点拾取、盒模型可视化、Signal 依赖图与脏位热力图）。
5. 根据社区反馈评估是否作为独立外围包提供编译到方案 A `.mbt` 的薄层 `.mui` SFC 语法糖。

---

## 通用提交与 CI 门禁命令

```bash
# 1. 格式与接口校验
moon fmt --check
moon info

# 2. 双目标零警告检查
moon check --deny-warn --target native
moon check --deny-warn --target js

# 3. 单元测试与 Headless 回归
moon test --target native -v
moon test --target js -v
```
