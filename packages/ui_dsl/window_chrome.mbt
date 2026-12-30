///|
let window_metrics_ctx : @ui_reactive.Context[
  @ui_reactive.Signal[@ui_protocol.WindowMetrics]?,
] = @ui_reactive.create_context(None)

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
  }
  node
}
