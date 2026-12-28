# 纯 MoonBit UI 语法与 Dev-only 无侵入 HMR 注入器

本章给出 Kaguya 在“自定义 DSL vs 纯 `.mbt`”上的系统性权衡结论，以及如何在**完全不破坏官方 MoonBit 工具链与 LSP**的前提下，实现无样板代码的组件级 HMR。

---

## 1. 核心选型对比：为什么拒绝过早造外部 DSL？

许多 GUI 框架在早期为了追求类似 Vue SFC / JSX 的观感而自造模板方言，最终将 80% 的研发精力耗死在词法解析器、代码生成器、SourceMap、Formatter 与自定义 IDE 插件上。

| 评估维度 | 方案 A（主力推荐）：纯 `.mbt` + Dev-only 轻量注入 | 方案 B（V0.1 MVP）：纯 `.mbt` + 显式边界 | 方案 C（远期可选）：自定义 SFC/JSX DSL → `.mbt` |
| :--- | :--- | :--- | :--- |
| **IDE / LSP 体验** | **100% 满血官方 LSP**（补全、跳转、重构、类型推导） | **100% 满血官方 LSP** | 极差，必须自建 Volar 级语言服务与编辑器插件 |
| **报错与调试** | 原生行号、原生类型错误，零认知断层 | 原生行号、原生类型错误 | 需维护 `.dsl → .mbt → .js` 两级 SourceMap |
| **代码简洁度** | **极高**（命名参数 + 可选默认值 + ADT 枚举 + 尾随数组） | 高（需手写一层 `component("Name", ...)` 与 key） | 最高（HTML/CSS 直觉） |
| **组件级 HMR** | **极佳**（Dev 期自动注入 `ComponentId`、`BodyHash` 与 `SlotKey`） | 良好（依赖手动标注组件名与状态键） | **极佳**（编译器掌握所有模板边界） |
| **AI Agent 友好度** | **极高**（标准 MoonBit 语法，零方言幻觉） | **极高** | 较低（需额外喂养方言规范且易出错） |
| **工程维护成本** | **低**（几百行纯 MoonBit 保留行号源码重写器） | **最低（零预处理器）** | **极高**（Lexer/Parser/Codegen/Formatter/LSP 全家桶） |

---

## 2. 纯 MoonBit 声明式 UI 的人体工学

相比 Go 缺乏命名/可选参数、Rust 缺乏默认参数且受限于借用检查器闭包，MoonBit 的语言特性让纯 `.mbt` 写 UI 天然优雅：

```moonbit
/// @component
pub fn counter(title~ : String = "Counter") -> Node {
  let count = use_signal(0)
  let doubled = use_memo(fn() { count.get() * 2 })

  column(
    gap=12.0,
    padding=Edge::all(16.0),
    align=Center,
    children=[
      text(title, size=14.0, color=theme_text_muted()),
      // 细粒度绑定：count 变化仅更新此文本节点，不重跑 counter()
      text_dyn(
        fn() { "\{count.get()} (x2 = \{doubled.get()})" },
        size=32.0,
        weight=Bold,
      ),
      row(gap=8.0, children=[
        button(
          label="-1",
          variant=Secondary,
          on_click=fn() { count.update(fn(n) { n - 1 }) },
        ),
        button(
          label="+1",
          variant=Primary,
          on_click=fn() { count.update(fn(n) { n + 1 }) },
        ),
      ]),
    ],
  )
}
```

> **核心结论**：MoonBit 原生语法已经消解了 80% 引入外部 DSL 的动机；保留 100% 合法 `.mbt` 源码能直接复用官方 `moonc`、`moon fmt`、`moon ide` 与 AI 模型的原生 MoonBit 能力。

---

## 3. 渐进式三步演进策略（B → A → C）

1. **Phase 1（V0.1 MVP，已完成）— 方案 B：零预处理器显式边界**
   - 架构验证期不编写任何源码改写器；
   - 开发者显式使用 `component("Counter", fn() { let count = use_signal_retained("count", 0); ... })`（可序列化自定义结构用 `use_signal_json`）；
   - 集中火力跑通 `engine_core ↔ V8Buffer ↔ mbt-v8 ↔ HostStateStore` 全链路。
2. **Phase 2（主力形态）— 方案 A：Dev-only 保留行号 HMR 注入器**
   - 业务代码完全回归干净的 `/// @component` + `use_signal(0)`，无任何字符串 Key 噪音；
   - **Release 构建完全绕过注入器**，直接执行 `moon build --target native`；
   - **仅 Dev 构建**由 `dev_host_v8` 将变更的 `.mbt` 在临时工作目录（`.kaguya/dev-src/`）中做极轻量源码重写后再交给 `moon build --target js`。
3. **Phase 3+（远期可选）— 方案 C：薄层 `.mui` SFC 前端**
   - 仅当引擎、布局、文本、组件生态完全成熟后，再按需提供一个**严格降级编译到方案 A 标准 `.mbt`** 的可选语法糖包；核心框架永远不绑定该前端。

---

## 4. Dev-only 无侵入 HMR 注入器设计（方案 A）

注入器以**纯 MoonBit** 编写（不引入外部编译器工具链），以单文件粒度增量运行，必须满足以下四个严格不变量：

### 四个设计不变量

1. **严格 1:1 行号对齐（Line-Number Preservation）**：所有注入代码通过单行内联包裹与文件尾声（原文件末行之后）完成，**绝不增删原文件的任何换行符**，确保 V8 报错栈和 `moonc` 编译错误的行号与用户真实 `.mbt` 源文件精确一致。
2. **零语义入侵与带参热替换**：不改变原函数的公开类型签名，不破坏外部调用方的命名/可选参数传递；通过**类型安全间接槽（Typed Indirection Slot）**，在热更函数体时自动沿用调用方原本传入的强类型实参（无需任何反射或 Props 序列化）。
3. **双哈希变更判定（`BodyHash` + `SignatureHash`）**：对函数体 Token 流剔除注释与空白后计算 `BodyHash`，对参数签名计算 `SignatureHash`。仅修改注释/空白时不触发重挂载；仅修改函数体时做局部间接槽热替换；签名改变时自动向父组件边界冒泡替换。
4. **作用域局部槽位键（`SlotKey`）**：自动识别组件函数体内的 `use_signal(...)` 调用，结合绑定变量名与出现序号生成稳定键（例如 `let count = use_signal(0)` → 对支持 `StateCodec` 的基础类型改写为 `use_signal_retained("count#0", 0)`，对实现 `ToJson + FromJson` 的结构走 `use_signal_json`，其余走 `use_signal_keyed`），使增删空行或上方加注释时**不会破坏状态键匹配**。

### 重写前后示例（含带参组件间接槽）

**用户编写的原始 `.mbt`（5 行，Release 直接原样编译）：**

```moonbit
/// @component
pub fn counter(title~ : String = "Counter") -> Node {
  let count = use_signal(0)
  text_dyn(fn() { "\{title}: \{count.get()}" })
}
```

**Dev 临时副本 `.kaguya/dev-src/counter.mbt`（原 5 行保持精确行号 1:1 对齐）：**

```moonbit
/// @component
fn __hmr_impl_counter(title : String) -> Node {
  let count = use_signal_retained("count#0", 0)
  text_dyn(fn() { "\{title}: \{count.get()}" })
}
```

在文件末尾（第 5 行之后，不影响原文件第 1–5 行的任何报错行号）追加单行桥接壳与模块注册尾声：

```moonbit
let __hmr_slot_counter : Ref[(String) -> Node] = { val: __hmr_impl_counter }
pub fn counter(title~ : String = "Counter") -> Node { @ui_dsl.hmr_boundary("app/counter::counter", 0x9F3A_12B4_77C1_00E8UL, 0x1A2B_3C4D_5E6F_7081UL, fn() { (__hmr_slot_counter.val)(title) }) }
fn init { @ui_dsl.register_hmr_component("app/counter::counter", 0x9F3A_12B4_77C1_00E8UL, 0x1A2B_3C4D_5E6F_7081UL, fn() { __hmr_slot_counter.val = __hmr_impl_counter }) }
```

> **工作机制**：
> 1. 原始函数体仍在第 2–5 行，任何类型错误或运行时异常栈行号与用户源码完全一致；
> 2. 外部调用 `counter(title="Inbox")` 时，公开包装函数捕获 `title="Inbox"` 到零参闭包 `fn() { (__hmr_slot_counter.val)(title) }` 并注册到 `hmr_boundary`；
> 3. 当用户修改 `counter` 函数体并保存后，新模块更新 `__hmr_slot_counter.val`（通过全局 JS 槽表同步至旧实例的间接槽），`hmr_swap` 只需重跑该零参闭包，即可用新实现体 + 原 `title="Inbox"` 重建子树，并自动从 `HostStateStore` 认领 `count#0` 的旧值；
> 4. 若用户改了 `counter` 的参数签名，`SignatureHash` 变化会触发父组件边界冒泡重跑。

### 为什么使用 `"<var_name>#<occurrence>"` 而不是纯行号？

- 如果使用 `"line_3_count"`，开发者在组件顶部增加一条注释或一个新的 `let` 语句，下方所有 `Signal` 的行号都会偏移导致状态丢失；
- 采用 `"<binding_name>#<occurrence_in_component>"`（匿名调用降级为 `"_anon#<occurrence>"`），只要变量名不变，任意调整函数内空行、注释和样式代码，状态都能 100% 稳定保留；
- 当变量名修改或类型改变时，结合 `HostStateStore` 的 `TypeTag` 校验自动安全重置该槽位。
