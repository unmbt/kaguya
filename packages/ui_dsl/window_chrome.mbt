///|
/// Discretized responsive layout breakpoint buckets (prevents per-pixel reactive thrashing).
#derive(Eq, Debug)
pub(all) enum Breakpoint {
  Compact
  Medium
  Expanded
}

///|
/// Classify a logical pixel `width` into a discrete `Breakpoint` bucket:
/// - `width <= compact_max` -> `Compact`
/// - `width <= medium_max` -> `Medium`
/// - otherwise -> `Expanded`
pub fn classify_breakpoint(
  width : Float,
  compact_max~ : Float = 720.0,
  medium_max~ : Float = 1100.0,
) -> Breakpoint {
  if width <= compact_max {
    Breakpoint::Compact
  } else if width <= medium_max {
    Breakpoint::Medium
  } else {
    Breakpoint::Expanded
  }
}

///|
let window_metrics_ctx : @ui_reactive.Context[
  @ui_reactive.Signal[@ui_protocol.WindowMetrics]?,
] = @ui_reactive.create_context(None)

///|
let viewport_size_ctx : @ui_reactive.Context[
  @ui_reactive.Signal[(Float, Float)]?,
] = @ui_reactive.create_context(None)

///|
/// Provide a reactive `(width, height)` logical viewport size signal to a component subtree.
pub fn[T] provide_viewport_size(
  size : @ui_reactive.Signal[(Float, Float)],
  render : () -> T,
) -> T {
  @ui_reactive.provide(viewport_size_ctx, Some(size), render)
}

///|
/// Subscribe to the discretized window-width `Breakpoint` (`Compact`, `Medium`, or `Expanded`).
/// Uses the nearest `provide_viewport_size` signal when provided; otherwise observes
/// `@ui_protocol.viewport_size()` synchronized on frame steps and `window_metrics` updates.
/// Memoized so downstream subscribers only fire when crossing a breakpoint boundary.
pub fn use_window_breakpoint(
  compact_max~ : Float = 720.0,
  medium_max~ : Float = 1100.0,
) -> @ui_reactive.Memo[Breakpoint] {
  match @ui_reactive.use_context(viewport_size_ctx) {
    Some(sig) =>
      @ui_reactive.use_memo(fn() {
        let (w, _) = sig.get()
        let eff_w = if w > (0.0 : Float) { w } else { (1280.0 : Float) }
        classify_breakpoint(eff_w, compact_max~, medium_max~)
      })
    None => {
      let metrics_sig_opt = @ui_reactive.use_context(window_metrics_ctx)
      let (init_w, _) = @ui_protocol.viewport_size()
      let width_sig = @ui_reactive.use_signal(
        if init_w > (0.0 : Float) {
          init_w
        } else {
          (1280.0 : Float)
        },
      )
      on_frame_step(fn(_) {
        let (vw, _) = @ui_protocol.viewport_size()
        if vw > (0.0 : Float) && vw != width_sig.peek() {
          width_sig.set(vw)
        }
      })
      @ui_reactive.use_memo(fn() {
        if metrics_sig_opt is Some(msig) {
          let _ = msig.get()
        }
        let cur = width_sig.get()
        let (vw, _) = @ui_protocol.viewport_size()
        let eff_w = if vw > (0.0 : Float) { vw } else { cur }
        classify_breakpoint(eff_w, compact_max~, medium_max~)
      })
    }
  }
}

///|
/// Provide a reactive OS `WindowMetrics` signal (safe-area insets, maximize/fullscreen state)
/// to a component subtree.
pub fn[T] provide_window_metrics(
  metrics : @ui_reactive.Signal[@ui_protocol.WindowMetrics],
  render : () -> T,
) -> T {
  @ui_reactive.provide(window_metrics_ctx, Some(metrics), render)
}

///|
/// Subscribe to the nearest reactive `WindowMetrics` (titlebar safe area and window state).
pub fn use_window_metrics() -> @ui_protocol.WindowMetrics {
  match @ui_reactive.use_context(window_metrics_ctx) {
    Some(sig) => sig.get()
    None => @ui_protocol.WindowMetrics::default()
  }
}

///|
/// Read the current `WindowMetrics` once without tracking reactive dependencies.
pub fn use_window_metrics_peek() -> @ui_protocol.WindowMetrics {
  match @ui_reactive.use_context(window_metrics_ctx) {
    Some(sig) => sig.peek()
    None => @ui_protocol.WindowMetrics::default()
  }
}

///|
/// Construct a frameless custom titlebar drag region (`WindowRegion::Drag`).
/// Interactive children (`button`, `text_input`, or `window_region(NoDrag)`) automatically opt out
/// of OS dragging so clicks are never swallowed.
pub fn window_drag_region(
  height~ : Float = 38.0,
  respect_safe_area~ : Bool = true,
  padding? : @ui_protocol.Edge,
  gap? : Float,
  align? : @ui_protocol.Align,
  justify? : @ui_protocol.Justify,
  bg? : @ui_protocol.Color,
  style? : Style,
  test_id? : String,
  children~ : Array[Node] = [],
) -> Node {
  let m0 = use_window_metrics_peek()
  let eff_h = if m0.titlebar_height > height {
    m0.titlebar_height
  } else {
    height
  }
  let base_pad = match padding {
    Some(p) => p
    None => @ui_protocol.Edge::symmetric(vertical=0.0, horizontal=12.0)
  }
  let final_pad : @ui_protocol.Edge = if respect_safe_area &&
    m0.titlebar_inset_left > base_pad.left {
    { ..base_pad, left: m0.titlebar_inset_left + (8.0 : Float), }
  } else {
    base_pad
  }
  let base_style = Style::of([
    w_fill(),
    h(eff_h),
    pad_edge(final_pad),
    window_region(@ui_protocol.WindowRegion::Drag),
  ])
  let merged_style = match style {
    Some(s) => base_style.concat(s)
    None => base_style
  }
  row(
    gap?,
    align=align.unwrap_or(@ui_protocol.Align::Center),
    justify=justify.unwrap_or(@ui_protocol.Justify::SpaceBetween),
    bg?,
    style=merged_style,
    test_id?,
    children~,
  )
}

///|
/// Construct a native frameless window caption button (`Minimize`, `Maximize`, or `Close`).
/// Automatically marks `WindowRegion::NoDrag` and `WindowControl` so Windows 11 Snap Layouts
/// (`HTMAXBUTTON`) and native caption dispatch work out of the box.
pub fn window_control_button(
  control : @ui_protocol.WindowControl,
  label : String,
  on_click? : () -> Unit,
  icon? : Node,
  width~ : Float = 36.0,
  height~ : Float = 28.0,
  style? : Style,
  test_id? : String,
) -> Node {
  let base_style = Style::of([
    w(width),
    h(height),
    radius(6.0),
    align(@ui_protocol.Align::Center),
    justify(@ui_protocol.Justify::Center),
    window_region(@ui_protocol.WindowRegion::NoDrag),
    window_control(control),
  ])
  let merged_style = match style {
    Some(s) => base_style.concat(s)
    None => base_style
  }
  let role_label = match control {
    Minimize => "Minimize Window"
    Maximize => "Maximize Window"
    Close => "Close Window"
    None => label
  }
  let child = match icon {
    Some(n) => n
    None => text(label, size=12.0)
  }
  let node = row(style=merged_style, test_id?, children=[child])
  @ui_protocol.emit_set_semantics(node.id, {
    ..@ui_protocol.A11yProps::empty(),
    role: Some(@ui_protocol.A11yRole::Button),
    label: Some(role_label),
    state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
  })
  if on_click is Some(cb) {
    let hid = @ui_protocol.register_handler(fn(_) { cb() })
    @ui_protocol.emit_bind_event(node.id, @ui_protocol.EventKind::Click, hid)
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  }
  node
}
