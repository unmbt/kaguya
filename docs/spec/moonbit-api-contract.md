# 高层公开 MoonBit API 契约

本规范定义开发者直接交互的四层公开 API 契约：`ui_reactive`、`ui_dsl`、`ui_widgets` 与 `engine_core` 的 `HeadlessApp`。所有声明式 API 均设计为 **100% 合法、惯用的纯 MoonBit 代码**，充分利用命名参数、默认值、ADT 枚举与闭包免借用样板。

> **说明**：以下签名已与 Phase 1 落地生成的 `pkg.generated.mbti` 严格对齐（布局与几何数值统一采用 `Float`，与二进制协议 `f32` 及 GPU 精度零转换对齐）；Phase 2 扩展项以注释标明。

---

## 1. `ui_reactive` 响应式原语契约（Native + JS + Wasm）

```moonbit
///| 可写细粒度信号：支持读取（自动收集依赖）、写入与函数式更新
type Signal[T]

pub fn[T] use_signal(initial : T) -> Signal[T]
pub fn[T] use_signal_keyed(key : String, initial : T) -> Signal[T]
pub fn[T : StateCodec] use_signal_retained(key : String, initial : T) -> Signal[T]
pub fn[T : @json.ToJson + @json.FromJson] use_signal_json(key : String, type_tag : String, initial : T) -> Signal[T]
pub fn[T] use_ephemeral(init : () -> T) -> Signal[T] // 明确不参与 HMR 持久化

pub fn[T] Signal::get(self : Signal[T]) -> T
pub fn[T] Signal::peek(self : Signal[T]) -> T        // 无依赖追踪读取
pub fn[T : Eq] Signal::set(self : Signal[T], value : T) -> Unit
pub fn[T] Signal::set_unchecked(self : Signal[T], value : T) -> Unit // 非 Eq 类型或强制触发
pub fn[T : Eq] Signal::update(self : Signal[T], f : (T) -> T) -> Unit

///| HostStateStore 基础类型二进制直存编解码契约
pub(open) trait StateCodec {
  fn state_type_tag(Self) -> String
  fn encode_state(Self) -> Bytes
  fn decode_state(Self, Bytes) -> Self?
}
// 内置实现：Bool, Int32, Int64, Double, String, Bytes

///| 懒求值/缓存派生信号（无 Glitch 拓扑重算）
type Memo[T]

pub fn[T : Eq] use_memo(compute : () -> T) -> Memo[T]
pub fn[T] Memo::get(self : Memo[T]) -> T
pub fn[T] Memo::dispose(self : Memo[T]) -> Unit

///| 副作用订阅、单轮/作用域清理、无追踪读取与上下文注入
type Effect

pub fn use_effect(run : () -> Unit) -> Effect
pub fn Effect::dispose(self : Effect) -> Unit
pub fn on_cleanup(cleanup : () -> Unit) -> Unit
pub fn[T] untracked(f : () -> T) -> T

type Context[T]
pub fn[T] create_context(default_value : T) -> Context[T]
pub fn[T, R] provide(ctx : Context[T], value : T, f : () -> R) -> R
pub fn[T] use_context(ctx : Context[T]) -> T

///| 手动合并多信号写入为单次批处理更新
pub fn batch(f : () -> Unit) -> Unit
```

### 语义不变量

1. **自动依赖追踪**：在 `Memo` 或 `Effect` 求值栈内调用 `Signal::get()` 自动建立订阅边；调用 `Signal::peek()` 绝不建立订阅边。
2. **值相等去重**：`Signal::set` / `Signal::update` 要求 `T : Eq` 并在新旧值相等时跳过下游重算与 UI 命令发射；非 `Eq` 类型可使用 `Signal::set_unchecked`。
3. **作用域绑定**：在 `component` / `show` / `for_each` 作用域内创建的 `Memo`、`Effect` 与 `on_cleanup` 回调，在作用域销毁或 HMR 局部替换时保证被精确释放。
4. **双端一致**：Release 模式下 `use_signal_retained` / `use_signal_json` 直接退化为普通内存 `Ref[T]`；Dev 模式下通过 `(ComponentInstancePath, key, TypeTag)` 与宿主 `HostStateStore` 同步，类型变更时由 `StateLookup::TypeMismatch` 触发安全重置。
5. **Dev / Headless 运行期诊断护栏（Phase 3，ADR-007）**：
   - 在组件构造作用域顶层（`current_scope != None && current_observer == None`）误调 `Signal::get()` 时输出未追踪读取警告（建议改用 `text_dyn(...)` 或 `peek()`）；
   - `Memo` 在所属 `ReactiveScope` 销毁后置 `disposed = true`，若被外部泄露闭包再次读取则输出告警；
   - Batch Scheduler 单帧收敛轮次上限 `MAX_FLUSH_PASSES = 32`，超出即中断并报告循环依赖（Dev 模式触发 Error Overlay）。

---

## 2. `ui_dsl` 声明式原语与样式契约（Native + JS + Wasm）

### 2.1 基础样式与动画类型（定义于 `ui_protocol` 并由根包 re-export）

```moonbit
pub(all) enum Direction { Column; Row }
pub(all) enum Align { Start; Center; End; Stretch }
pub(all) enum Justify { Start; Center; End; SpaceBetween; SpaceAround; SpaceEvenly }
pub(all) enum FontWeight { Regular; Medium; SemiBold; Bold }
pub(all) enum TextAlign { Left; Center; Right }
pub(all) enum Size { Auto; Fill; Px(Float) }

pub(all) struct Edge {
  top : Float
  right : Float
  bottom : Float
  left : Float
}

pub fn Edge::all(v : Float) -> Edge
pub fn Edge::symmetric(vertical? : Float = 0.0, horizontal? : Float = 0.0) -> Edge
pub fn Edge::only(top? : Float = 0.0, right? : Float = 0.0, bottom? : Float = 0.0, left? : Float = 0.0) -> Edge

pub(all) struct Color {
  r : Byte
  g : Byte
  b : Byte
  a : Byte
}

pub fn Color::rgb(r : Int32, g : Int32, b : Int32) -> Color
pub fn Color::rgba(r : Int32, g : Int32, b : Int32, a : Double) -> Color
pub fn Color::hex(code : UInt32) -> Color

///| 渲染线程独立动画配置（绝不回调 JS）
pub(all) enum Transition {
  Instant
  Spring(stiffness~ : Float, damping~ : Float, mass~ : Float)
  Tween(duration_ms~ : Float, easing~ : Easing)
}

pub fn Transition::spring(
  stiffness? : Float = 280.0,
  damping? : Float = 24.0,
  mass? : Float = 1.0,
) -> Transition

///| Phase 3 扩展：SwiftUI / Rune 风格语义化弹簧构造（bounce ∈ [-1.0, 1.0]）
pub fn Transition::spring_duration(
  duration_s? : Float = 0.25,
  bounce? : Float = 0.0,
) -> Transition
```

### 2.2 核心布局、文本、主题 Token 与控制流原语

```moonbit
pub struct Node { id : NodeId }

///| Phase 1 显式组件边界与局部热替换（Phase 2 由 Dev HMR 注入器为 /// @component 自动生成）
pub fn component(id : String, render : () -> Node, instance_path? : String) -> Node
pub fn hot_swap_component(id : String, render : () -> Node) -> Int32

///| 默认主题颜色 Token
pub fn theme_text_primary() -> Color
pub fn theme_text_muted() -> Color
pub fn theme_accent_primary() -> Color
pub fn theme_surface_secondary() -> Color
pub fn theme_border() -> Color
pub fn theme_danger() -> Color

///| 容器与布局
pub fn column(
  gap? : Float = 0.0,
  padding? : Edge = Edge::all(0.0),
  align? : Align = Start,
  justify? : Justify = Start,
  width? : Size = Auto,
  height? : Size = Auto,
  flex_grow? : Float? = None,
  bg? : Color? = None,
  radius? : Float = 0.0,
  opacity? : Float? = None,
  border_width? : Float? = None,
  border_color? : Color? = None,
  animate? : Transition = Instant,
  test_id? : String? = None,
  children? : Array[Node] = [],
) -> Node

pub fn row(
  gap? : Float = 0.0,
  padding? : Edge = Edge::all(0.0),
  align? : Align = Start,
  justify? : Justify = Start,
  width? : Size = Auto,
  height? : Size = Auto,
  flex_grow? : Float? = None,
  bg? : Color? = None,
  radius? : Float = 0.0,
  opacity? : Float? = None,
  border_width? : Float? = None,
  border_color? : Color? = None,
  animate? : Transition = Instant,
  test_id? : String? = None,
  children? : Array[Node] = [],
) -> Node

///| 静态与细粒度响应式文本
pub fn text(
  content : String,
  size? : Float = 14.0,
  weight? : FontWeight = Regular,
  color? : Color = theme_text_primary(),
  align? : TextAlign = Left,
  test_id? : String? = None,
) -> Node

pub fn text_dyn(
  content : () -> String,
  size? : Float = 14.0,
  weight? : FontWeight = Regular,
  color? : Color = theme_text_primary(),
  align? : TextAlign = Left,
  test_id? : String? = None,
) -> Node

///| 条件挂载与 keyed 列表（自带独立 ReactiveScope）
pub fn show(when : () -> Bool, fallback? : () -> Node, child : () -> Node) -> Node

pub fn[T, K : Eq + Hash] for_each(
  items : () -> Array[T],
  key~ : (T) -> K,
  render : (T) -> Node,
  direction? : Direction = Column,
  gap? : Float = 0.0,
  test_id? : String? = None,
) -> Node
```

> **`for_each` 与控制流最佳实践（ADR-007）**：
> - **透明分组演进（Phase 3）**：`show`、`for_each` 与 `hmr_boundary` 将逐步采用透明 `NodeKind::Group`（类 `display: contents`），在不引入多余布局盒的前提下嵌入父级 `row` / `column` / `grid`。
> - **避免整行重建**：若直接将包含高频变化字段（如 `done` / `selected`）的整个 `Array[T]` 放入单个 `Signal`，修改某一行字段时同一 `key` 的值变化仍可能触发该行重建。建议将高频字段拆分为独立 `Signal` 或使用选择器模式（如 `is_selected(id)` 仅唤醒新旧两行），Phase 3 按需提供更高层 `for_store` 辅助。

---

## 3. `ui_widgets` 标准组件契约（Native + JS + Wasm）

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
  width? : Size = Fill,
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

## 4. `HeadlessApp` 测试驱动契约（`engine_core` + 根包挂载桥接）

面向单元测试、CI 截图回归与 AI Agent 闭环自检：

```moonbit
pub struct HeadlessApp { ... }

pub fn HeadlessApp::new(
  width? : Int32 = 800,
  height? : Int32 = 600,
  scale_factor? : Double = 1.0,
) -> HeadlessApp

///| 双路由挂载辅助（根包 unmbt/kaguya 提供：Direct 零序列化 vs Batched 协议回环）
pub fn mount_headless_direct(app : HeadlessApp, root : () -> Node) -> (Node, ReactiveScope)
pub fn mount_headless_batched(app : HeadlessApp, root : () -> Node) -> (Node, ReactiveScope)

///| 虚拟时钟精确推进（驱动 120Hz 动画轨道、微任务与脏帧提交）
pub fn HeadlessApp::advance(self : HeadlessApp, ms? : Double = 16.666) -> Unit
///| Phase 3 扩展：推进虚拟时钟直至所有活跃弹簧/补间收敛，返回消耗帧数（上限 max_frames 防死循环）
pub fn HeadlessApp::settle(self : HeadlessApp, max_frames? : Int32 = 240) -> Int32

///| 脚本化输入注入
pub fn HeadlessApp::click(self : HeadlessApp, x : Float, y : Float) -> Bool
pub fn HeadlessApp::click_by_id(self : HeadlessApp, test_id : String) -> Unit raise HeadlessError
pub fn HeadlessApp::press_key(self : HeadlessApp, key_code : UInt32, modifiers? : Byte = b'\x00', repeat? : Bool = false) -> Bool
pub fn HeadlessApp::type_text(self : HeadlessApp, text : String) -> Bool
pub fn HeadlessApp::scroll(self : HeadlessApp, x : Float, y : Float, dx : Float, dy : Float) -> Bool

///| 状态观测、离屏光栅与像素比对
pub fn HeadlessApp::dump_tree(self : HeadlessApp) -> String
pub fn HeadlessApp::query_rect(self : HeadlessApp, test_id : String) -> Rect?
pub fn HeadlessApp::render_framebuffer(self : HeadlessApp, bg? : Color) -> Framebuffer
pub fn HeadlessApp::render_png_bytes(self : HeadlessApp, bg? : Color) -> Bytes
pub fn HeadlessApp::stats(self : HeadlessApp) -> FrameStats // 校验遍历节点数、脏子树跳剪率（Phase 3 扩充 bindings_run / nodes_laid_out / texts_shaped / texts_wrapped / quads_emitted / draw_calls / active_animations）
pub fn diff_framebuffer(a : Framebuffer, b : Framebuffer, tolerance? : Int32 = 0) -> PixelDiffResult
pub fn encode_png(fb : Framebuffer) -> Bytes
```
