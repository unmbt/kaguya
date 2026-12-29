# 分阶段执行路线图与验收门禁

自研 GUI 框架最大的风险是**同时铺开过多战线**（渲染器、文本引擎、布局引擎、响应式、HMR、DSL 齐头并进导致长期无法运行闭环）。Kaguya 严格按 **Phase 0 → Phase 3** 串行推进，每个阶段都以可运行、可度量的硬门禁作为进入下一阶段的前提。

---

## 阶段总览

| 阶段 | 状态 | 目标定位 | 周期预估 | 核心交付物 | 不可绕过门禁 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Phase 0** | `Implemented` | 架构骨架与单源协议底座 | 3–5 天 | 五层包骨架（`dev_host_v8` 独立子模块）、`ui_protocol` 二进制编解码、极简 `HeadlessApp` 树壳子、`mbt-v8` `V8Buffer` 冒烟通路 | 全目标 `moon check --deny-warn` + 协议往返单测 + `V8Buffer` 零拷贝联通 |
| **Phase 1** | `Implemented` *(核心闭环已完成)* | **核心壁垒闭环**（Dev HMR + Release Native） | 2–3 周 | `ui_reactive`、`ui_dsl`（方案 B 显式 `component`）、SoA `NodeArena` + `Dirty Bitmask`、基础 Flexbox + DisplayList 软件光栅 PNG、`dev_host_v8`（状态外置 + 局部子树替换 + Error Overlay + Context 轮转） | **双模式等价测试 + 200 次 HMR 连续热更堆稳定 + Release 266 KiB 零 V8 符号** *(原生窗口壳子与 Linux/macOS ASan CI 随 Phase 2 同步收口)* |
| **Phase 2** | `Implemented` *(Windows + Linux 全链路已闭环)* | 核心渲染打磨与零样板 DX | 4–6 周 | **方案 A Dev-only 保留行号 HMR 注入器（含带参组件间接槽、`SignatureHash` 冒泡、`dev_host_v8` `HmrPipeline` 与 `cmd/kaguya_dev` 监听热重载 CLI）**、渲染线程 SoA 120Hz 物理弹簧轨道、完整 Flexbox + 2D Grid、两级文本缓存（Shaping/Line-Break 分离 + CJK/Emoji/BiDi + IME）、**Windows（Win32 Per-Monitor HiDPI V2 + ClearType 矢量中英文 + IMM32）与 Linux（X11/XIM/HiDPI + `dlopen` Fontconfig/FreeType2 Noto Sans / Noto Sans CJK SC）原生交互窗口**、Linux ASan/LSan 零泄漏实机与 CI 门禁 | **虚拟时钟 60 帧动画期间 JS 回调 = 0 + 1,000 帧稳态 0 扩容 + 注入器 1:1 行号 & 带参热替换测试 + Windows/Linux 真机 HiDPI 中文 Todo 窗口渲染 + Linux ASan/LSan 根模块 38/38 & V8 HMR 200 次重载 6/6 全 0 泄漏 + 全目标（Native/JS/Wasm-GC）测试全绿** |
| **Phase 2.5** | `Implemented` *(Windows + Linux GPU 2D、GPU 回读 PNG 与一键 V8 细粒度 HMR 已闭环；macOS 暂缓)* | GPU 2D 加速管线、GPU 回读 PNG 与一键 V8 HMR 体验 | 2–3 周 | **`engine_core/gpu_batch.mbt`（纯 MoonBit 跨目标 `GpuSceneCompiler` + 货架打包 R8 GPU Glyph Atlas + 单次实例化 SDF/字形绘制批次）**、**Windows GPU 2D（Direct3D 11 → OpenGL 3.3 Core → GDI CPU）**、**Linux GPU 2D（GLX OpenGL 3.3 Core → EGL GLES 3.0 → X11 CPU）**、**框架内置 GPU/CPU 表面回读直出 PNG（`NativeWindow::capture_framebuffer` / `capture_png_bytes`）**、**一条命令 `moonx scripts/kaguya_dev.mbtx`（`.mbt` 保存自动影子注入 + 增量 `moon build --target js` + V8 15.9 细粒度 ESM 局部子树热换 + GPU 窗口实时预览）**；*(macOS Cocoa/Core Text/Metal 留待后续按需补齐)* | **Windows（D3D11 / OpenGL 3.3 / CPU）与 Linux（GLX OpenGL 3.3 / EGL GLES 3.0 / CPU）GPU vs CPU 像素级一致性 `0 / 655,200` 差异（`max_channel_delta <= 1`）+ Windows/Linux 真机 V8 15.9 7/7 通过 + 保存 `.mbt` 局部热换 `swapped=1 recycles=0` + Linux ASan/LSan 全 0 泄漏** |
| **Phase 3** | `Implemented` *(Sprint 1–4 全部核心目标已闭环)* | 引擎 $O(\Delta)$ 硬化、组件生态、无障碍与开发者工具 | 持续迭代 | **全部已落地**：透明 `NodeKind::Group`、`NODE_FLAG_TIGHT` 重排边界、帧末 `retired` 延迟回收、原生 `inter_state`、`catch_up`/`settle()`/`spring_duration`、`0x0` 最小化保护、GPU Uber-Quad 单 Pass 解析 `erf` 高斯外阴影 + HiDPI 双边界像素对齐 + 统一预乘 Alpha + `ImageRGBA`（含 RGBA8 懒分配 GPU 图集）、HMR Epoch 围栏 + 孤儿槽位 GC + 完整 `TransientSnapshot` + 信号级 `use_signal` 初始值感知热重置、响应式诊断护栏、`virtual_list`、**完整 `text_input` / 多行 `text_area`（选区/剪贴板/撤销重做/光标渲染/IME 光标锚定）**、**内置 Kaguya Dev Inspector（节点拾取/四层盒模型/脏位热力图/Signal 依赖图与 DOT 导出/`F12` 快捷键）**、**无障碍（A11y）语义树、增量 AccessKit Diff、Live Region 播报、辅助动作派发、`Tab`/`Shift+Tab` 焦点遍历与 Windows UIA / Linux AT-SPI 桥接**；*(macOS 后端与可选 `.mui` SFC 保持按需远期)* | **3,000 行单点变更 `nodes_laid_out == 2 (<= 4)` + 100k 行虚拟列表 `< 80` 挂载节点 + 解析 `erf` 阴影 & `ImageRGBA` & HiDPI 零缝隙 + 信号初始值热重置 + 空闲恢复无跳变 & 最小化 `0x0` 零崩溃 + 文本编辑/Dev Inspector/A11y 树全目标回归通过（Native 64/64、JS 59/59、Wasm-GC 59/59）** |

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
1. **方案 A Dev-only 源码 HMR 注入器**：纯 MoonBit 保留行号重写器，支持 `/// @component` 自动生成 `(BodyHash, SignatureHash)` 与**带参组件类型安全间接槽**，并将 `use_signal(...)` 重写为 `use_signal_retained` / `use_signal_json("var#idx", ...)`，彻底消除业务代码中的手工 HMR 样板。
2. **渲染线程 120Hz 动画轨道（SoA `AnimationTrackArena`）**：在 `engine_core` 实现 RK4 物理弹簧（速度保留可打断 + 静止休眠 + `REMOVE_NODE` 轨道回收）与标准缓动补间（Tween），接入虚拟时钟确定性步进。
3. **原生交互窗口与完整布局引擎**：在现有 `DisplayList` 上接入跨平台原生窗口与 GPU 2D 后端（SDL3/GLFW + wgpu/Skia），并接入 Taffy/Yoga C ABI 或完善纯 MoonBit Flexbox + Grid 布局。
4. **系统原生文本、字形光栅化与 IME**：
   - 两级缓存引擎（`engine_core/text.mbt`）：Tier-1 `ShapingCache` 与 Tier-2 `LineBreakCache` 分离，支持 CJK/Emoji 字素簇、BiDi 双向重排与 IME 候选框锚点；
   - 可插拔原生字形光栅与 `GlyphCache`（`RasterizedGlyph`）：**Windows** 已接入 Per-Monitor HiDPI V2 + ClearType 矢量光栅（Segoe UI / Microsoft YaHei UI + Win32 IMM32），**Linux** 已接入零 `-devel` 依赖的 `dlopen` X11/XIM/HiDPI + Fontconfig/FreeType2（Noto Sans / Noto Sans CJK SC 变体字体，Fedora 44 实机验证）；**Phase 2.5** 补齐 **macOS Core Text (`CTFontDrawGlyphs`) + Cocoa**、Windows DirectWrite 彩色 Emoji、Linux 原生 Wayland 以及 GPU Glyph Atlas 纹理图集。
5. **跨平台 ASan/LSan CI 门禁**：在 Linux/macOS CI 中对 `packages/dev_host_v8` 200 次连续 HMR 与 Context 静默轮转开启 `MOONBIT_ALLOCATOR=system` + `detect_leaks=1` 持续验证。

### 硬性验收门禁
- **注入器 1:1 行号与带参热替换门禁**：随机/回归测试集覆盖多行注释、字符串插值、命名/可选参数与泛型组件，重写前后原文件行数 100% 相等，故意触发的运行时错误堆栈行号与原始 `.mbt` 完全一致；仅改函数体时带参组件保留原有 Props 与状态，改签名时自动向父边界冒泡替换。
- **动画零跨界门禁**：虚拟时钟推进 60 帧弹簧动画，断言 `dev_host_v8` 的 V8 调用计数增量严格为 `0`，且第 15/30/60 帧 Headless PNG 命中回归基线。
- **稳态帧零分配门禁**：在连续 1,000 帧属性/动画更新压测中，统计 `NodeArena` 与 `AnimationTrackArena` 扩容及稳态帧热路径堆分配次数为 `0`。
- **Pay-for-what-you-use 体积回归门禁**：Release 最小示例二进制保持零 V8 符号且未引入未使用的可选重型子系统。

---

## Phase 3：引擎 $O(\Delta)$ 硬化、组件生态、无障碍与开发者工具

### 交付切片
1. **引擎 $O(\Delta)$ 与渲染精度硬化（ADR-007）**：
   - 透明控制流节点 `NodeKind::Group`（`show`/`for_each`/`hmr_boundary` 展平布局不产生额外盒模型）；
   - `FLAG_TIGHT` 紧约束重排边界 + `tight_dirty` 局部队列、帧末 `retired` 延迟回收、`DIRTY_TEXT_SHAPE` / `DIRTY_TEXT_WRAP` / `DIRTY_SCROLL` 细分与洁净子树 Quad 切片复用；
   - 原生 `inter_state`（Hover/Press/Focus 零 V8 往返）、确定性 7 阶段帧流水线、`catch_up` 时钟对齐（防空闲后首帧 `dt` 跳变）与 `Transition::spring_duration(duration_s, bounce)` / `HeadlessApp::settle()`；
   - Uber-Quad 解析 `erf` 高斯外阴影、`ImageRGBA`、HiDPI 双边界像素对齐（Two-Edge Pixel Snapping）、预乘 Alpha 统一与窗口最小化 `0x0` 安全保护。
2. **HMR 与响应式运行期护栏（ADR-007 & HMR DX 增强）**：
   - HMR Epoch 围栏（丢弃过期 epoch 异步回调/命令）、`HostStateStore` 孤儿槽位 GC（`last_epoch + 2 < current_epoch`）与完整 `TransientSnapshot`（含 `TextInput` 光标/选区/IME 组合态）；
   - **信号级 `use_signal(expr)` 初始值表达式变化感知**：Dev 注入器为 `use_signal` 初始值表达式生成归一化源码指纹并纳入槽位匹配——修改 UI/样式/事件回调时保留当前状态，修改 `use_signal(0)` → `use_signal(2)` 时仅自动重置该信号为新初始值（同组件其他未改初始值的信号保持不变，废弃旧槽位交由 Epoch GC 回收）；
   - Dev/Headless 响应式诊断：组件顶层 Untracked Read 告警、已销毁 `Memo` 读取检测与 Batch `MAX_FLUSH_PASSES = 32` 环路熔断。
3. 高性能 `virtual_list`（动态/固定行高，仅挂载可视区 + 缓冲区节点）。
4. 完整 `text_input` / 多行富文本编辑（选区、剪贴板、撤销栈、IME 候选框）。
5. 平台原生无障碍（Accessibility）树桥接（AccessKit 或平台原生协议）。
6. 内置 **Kaguya Dev Inspector**（节点拾取、盒模型可视化、Signal 依赖图与脏位热力图）。
7. 根据社区反馈评估是否作为独立外围包提供编译到方案 A `.mbt` 的薄层 `.mui` SFC 语法糖。

### 硬性验收门禁
- **$O(\Delta)$ 帧预算门禁**：3,000 行列表场景下仅修改单行文本，`HeadlessApp::stats()` 满足硬预算：`bindings_run == 1`、`texts_shaped == 1`、`nodes_laid_out <= 4`；窗口 Resize 仅触发 `texts_wrapped` 而不触发 `texts_shaped`。
- **空闲恢复与收敛门禁**：虚拟时钟空闲 5,000 ms 后触发点击启动弹簧动画，首帧位移增量无跳变，`HeadlessApp::settle()` 在预期帧数内收敛且期间 `bindings_run == 0` / V8 调用 `== 0`。
- **运行期护栏与边界异常门禁**：
  - 模拟窗口最小化 `0x0` 尺寸提交帧零崩溃；
  - 注入过期 HMR epoch 滞后命令被丢弃、删除 Signal 后孤儿状态槽位被回收；
  - 将 `use_signal(0)` 改为 `use_signal(2)` 保存后仅该信号立刻重置为 `2`、同组件其他信号与兄弟节点状态不受影响，随后仅修改文案/样式/事件回调时状态继续完整保留；
  - 模拟组件顶层无追踪读与 `use_effect` 自写死循环，均正确触发诊断告警/熔断而不挂起宿主。
- **100k 行虚拟列表门禁**：100,000 行虚拟列表滚动保持 120fps 且仅挂载可视区 + 缓冲区节点。

---

## 通用提交与 CI 门禁命令

```bash
# 1. 格式与接口校验
moon fmt --check
moon info

# 2. 根模块全目标零警告检查（验证双端纯包零平台污染）
moon check --deny-warn --target all

# 3. 根模块单元测试与 Headless 回归（Native + JS）
moon test --target native -v
moon test --target js -v

# 4. 独立 V8 Dev 宿主子模块检查与 HMR 压测（仅 Native）
cd packages/dev_host_v8
moon check --deny-warn --target native .
moon test --target native -v .
```
