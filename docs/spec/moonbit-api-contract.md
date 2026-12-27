# 高层公开 MoonBit API 契约

本规范定义开发者直接交互的四层公开 API 契约：`ui_reactive`、`ui_dsl`、`ui_widgets` 与 `engine_core` 的 `HeadlessApp`。所有声明式 API 均设计为 **100% 合法、惯用的纯 MoonBit 代码**，充分利用命名参数、默认值、ADT 枚举与闭包免借用样板。

> **说明**：以下签名为 SDD 规格契约（`Accepted` 基线），实际编码时按 Phase 逐步落地并由 `moon info` 生成的 `pkg.generated.mbti` 进行严格校验。

---

## 1. `ui_reactive` 响应式原语契约（Native + JS 双端）

```moonbit
///| 可写细粒度信号：支持读取（自动收集依赖）、写入与函数式更新
type Signal[T]

pub fn[T] use_signal(initial : T) -> Signal[T]
pub fn[T] use_signal_keyed(key : String, initial : T) -> Signal[T]
pub fn[T] use_ephemeral(init : () -> T) -> Signal[T] // 明确不参与 HMR 持久化

pub fn[T] Signal::get(self : Signal[T]) -> T
pub fn[T] Signal::peek(self : Signal[T]) -> T        // 无依赖追踪读取
pub fn[T] Signal::set(self : Signal[T], value : T) -> Unit
pub fn[T] Signal::update(self : Signal[T], f : (T) -> T) -> Unit

///| 懒求值/缓存派生信号（无 Glitch 拓扑重算）
type Memo[T]

pub fn[T : Eq] use_memo(compute : () -> T) -> Memo[T]
pub fn[T] Memo::get(self : Memo[T]) -> T

///| 副作用订阅与作用域清理
type Effect

pub fn use_effect(run : () -> Unit) -> Effect
pub fn on_cleanup(cleanup : () -> Unit) -> Unit

///| 手动合并多信号写入为单次批处理更新
pub fn batch(f : () -> Unit) -> Unit
```

### 语义不变量

1. **自动依赖追踪**：在 `Memo` 或 `Effect` 求值栈内调用 `Signal::get()` 自动建立订阅边；调用 `Signal::peek()` 绝不建立订阅边。
2. **值相等去重**：若 `T : Eq` 且新值与旧值相等，`Signal::set` 与 `Memo` 不触发下游重算与 UI 命令发射。
3. **作用域绑定**：在 `component` / `show` / `for_each` 作用域内创建的 `Memo`、`Effect` 与 `on_cleanup` 回调，在作用域销毁或 HMR 局部替换时保证被精确释放。
4. **双端一致**：Release 模式下 `use_signal_keyed` 忽略 `key` 参数并直接退化为普通 `Ref[T]`；Dev 模式下通过 `(ComponentInstancePath, key, TypeTag)` 与宿主 `HostStateStore` 同步。

---

## 2. `ui_dsl` 声明式原语与样式契约（Native + JS 双端）

### 2.1 基础样式与动画类型

```moonbit
pub(all) enum Align { Start; Center; End; Stretch }
pub(all) enum Justify { Start; Center; End; SpaceBetween; SpaceAround; SpaceEvenly }
pub(all) enum FontWeight { Regular; Medium; SemiBold; Bold }

pub(all) struct Edge {
  top : Double
  right : Double
  bottom : Double
  left : Double
}

pub fn Edge::all(v : Double) -> Edge
pub fn Edge::symmetric(vertical? : Double = 0.0, horizontal? : Double = 0.0) -> Edge
pub fn Edge::only(top? : Double = 0.0, right? : Double = 0.0, bottom? : Double = 0.0, left? : Double = 0.0) -> Edge

pub(all) struct Color {
  r : Byte
  g : Byte
  b : Byte
  a : Byte
}

pub fn Color::rgb(r : Int, g : Int, b : Int) -> Color
pub fn Color::rgba(r : Int, g : Int, b : Int, a : Double) -> Color
pub fn Color::hex(code : UInt) -> Color

///| 渲染线程独立动画配置（绝不回调 JS）
pub(all) enum Transition {
  Instant
  Spring(stiffness~ : Double, damping~ : Double, mass~ : Double)
  Tween(duration_ms~ : Double, easing~ : Easing)
}

pub fn Transition::spring(
  stiffness? : Double = 280.0,
  damping? : Double = 24.0,
  mass? : Double = 1.0,
) -> Transition
```

### 2.2 核心布局、文本与控制流原语

```moonbit
type Node

///| Phase 1 显式组件边界（Phase 2 由 Dev HMR 注入器为 /// @component 自动生成）
pub fn component(id : String, render : () -> Node) -> Node

///| 容器与布局
pub fn column(
  gap? : Double = 0.0,
  padding? : Edge = Edge::all(0.0),
  align? : Align = Start,
  justify? : Justify = Start,
  width? : Size = Auto,
  height? : Size = Auto,
  bg? : Color? = None,
  radius? : Double = 0.0,
  animate? : Transition = Instant,
  test_id? : String? = None,
  children? : Array[Node] = [],
) -> Node

pub fn row(
  gap? : Double = 0.0,
  padding? : Edge = Edge::all(0.0),
  align? : Align = Start,
  justify? : Justify = Start,
  width? : Size = Auto,
  height? : Size = Auto,
  bg? : Color? = None,
  radius? : Double = 0.0,
  animate? : Transition = Instant,
  test_id? : String? = None,
  children? : Array[Node] = [],
) -> Node

///| 静态与细粒度响应式文本
pub fn text(
  content : String,
  size? : Double = 14.0,
  weight? : FontWeight = Regular,
  color? : Color = Theme::text_primary(),
  test_id? : String? = None,
) -> Node

pub fn text_dyn(
  content : () -> String,
  size? : Double = 14.0,
  weight? : FontWeight = Regular,
  color? : Color = Theme::text_primary(),
  test_id? : String? = None,
) -> Node

///| 条件挂载与 keyed 列表（自带独立 ReactiveScope）
pub fn show(when : () -> Bool, fallback? : () -> Node, child : () -> Node) -> Node

pub fn[T, K : Eq + Hash] for_each(
  items : () -> Array[T],
  key~ : (T) -> K,
  render : (T) -> Node,
) -> Node
```

---

## 3. `ui_widgets` 标准组件契约（Native + JS 双端）

```moonbit
pub(all) enum ButtonVariant { Primary; Secondary; Ghost; Danger }

pub fn button(
  label : String,
  variant? : ButtonVariant = Primary,
  disabled? : Bool = false,
  test_id? : String? = None,
  on_click? : () -> Unit = fn() {},
) -> Node

pub fn text_input(
  value : Signal[String],
  placeholder? : String = "",
  disabled? : Bool = false,
  test_id? : String? = None,
  on_submit? : (String) -> Unit = fn(_) {},
) -> Node

pub fn scroll_view(
  width? : Size = Fill,
  height? : Size = Fill,
  test_id? : String? = None,
  children? : Array[Node] = [],
) -> Node
```

---

## 4. `HeadlessApp` 测试驱动契约（`engine_core`，Native）

面向单元测试、CI 截图回归与 AI Agent 闭环自检：

```moonbit
type HeadlessApp

pub fn HeadlessApp::new(
  width~ : Int = 800,
  height~ : Int = 600,
  scale_factor? : Double = 1.0,
  root : () -> Node,
) -> HeadlessApp

///| 虚拟时钟精确推进（驱动 120Hz 动画轨道、微任务与脏帧提交）
pub fn HeadlessApp::advance(self : HeadlessApp, ms~ : Double = 16.666) -> Unit

///| 脚本化输入注入
pub fn HeadlessApp::click(self : HeadlessApp, x : Double, y : Double) -> Unit
pub fn HeadlessApp::click_by_id(self : HeadlessApp, test_id : String) -> Unit raise TestError
pub fn HeadlessApp::type_text(self : HeadlessApp, text : String) -> Unit
pub fn HeadlessApp::scroll(self : HeadlessApp, x : Double, y : Double, dx : Double, dy : Double) -> Unit

///| 状态观测与截图输出
pub fn HeadlessApp::dump_tree(self : HeadlessApp) -> String
pub fn HeadlessApp::query_rect(self : HeadlessApp, test_id : String) -> Rect?
pub fn HeadlessApp::render_png(self : HeadlessApp, path : String) -> Unit raise IoError
pub fn HeadlessApp::stats(self : HeadlessApp) -> FrameStats // 校验遍历节点数、脏子树跳剪率与分配次数
```
