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
      text(title, size=14.0, color=Theme::text_muted()),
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

1. **Phase 1（V0.1 MVP）— 方案 B：零预处理器显式边界**
   - 架构验证期不编写任何源码改写器；
   - 开发者显式使用 `component("Counter", fn() { let count = use_signal_keyed("count", 0); ... })`；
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

1. **严格 1:1 行号对齐（Line-Number Preservation）**：所有注入代码通过单行内联包裹完成，**不增删原文件的任何换行符**，确保 V8 报错栈和 `moonc` 编译错误的行号与用户真实 `.mbt` 源文件精确一致。
2. **零语义入侵**：不改变原函数的公开类型签名，不破坏外部调用方的参数传递。
3. **稳定哈希（`BodyHash`）**：对函数体 Token 流剔除注释与空白后计算 64 位哈希，避免仅改注释或格式化时误触发组件重挂载。
4. **作用域局部槽位键（`SlotKey`）**：自动识别组件函数体内的 `use_signal(...)`、`use_state(...)` 调用，结合绑定变量名与出现序号生成稳定键（例如 `let count = use_signal(0)` → `let count = use_signal_keyed("count#0", 0)`），使增删空行或上方加注释时**不会破坏状态键匹配**。

### 重写前后示例

**用户编写的原始 `.mbt`（Release 直接原样编译）：**

```moonbit
/// @component
pub fn counter(title~ : String = "Counter") -> Node {
  let count = use_signal(0)
  text_dyn(fn() { "\{title}: \{count.get()}" })
}
```

**Dev 临时副本 `.kaguya/dev-src/counter.mbt`（保持精确 5 行）：**

```moonbit
/// @component
pub fn counter(title~ : String = "Counter") -> Node { @ui_dsl.hmr_boundary("app/counter::counter", 0x9F3A_12B4_77C1_00E8UL, fn() {
  let count = use_signal_keyed("count#0", 0)
  text_dyn(fn() { "\{title}: \{count.get()}" })
}) }
```

同时在文件末尾追加一行模块注册尾声（位于原文件最后一行之后，不影响原文件任何行号）：

```moonbit
fn init { @ui_dsl.register_hmr_component("app/counter::counter", 0x9F3A_12B4_77C1_00E8UL) }
```

### 为什么使用 `"<var_name>#<occurrence>"` 而不是纯行号？

- 如果使用 `"line_3_count"`，开发者在组件顶部增加一条注释或一个新的 `let` 语句，下方所有 `Signal` 的行号都会偏移导致状态丢失；
- 采用 `"<binding_name>#<occurrence_in_component>"`（匿名调用降级为 `"_anon#<occurrence>"`），只要变量名不变，任意调整函数内空行、注释和样式代码，状态都能 100% 稳定保留；
- 当变量名修改或类型改变时，结合 `HostStateStore` 的 `TypeTag` 校验自动安全重置该槽位。
