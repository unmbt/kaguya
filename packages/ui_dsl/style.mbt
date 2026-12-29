///|
/// Declarative style property entry for composable `Style::of([...])` bundles.
/// Static entries fold at mount time into a single layout/visual protocol command with zero
/// extra `Effect` allocations; only `*_dyn` entries attach fine-grained reactive bindings.
pub enum StyleProp {
  Gap(Float)
  CrossGap(Float)
  Padding(@ui_protocol.Edge)
  Margin(@ui_protocol.Edge)
  Width(@ui_protocol.Size)
  Height(@ui_protocol.Size)
  MinWidth(@ui_protocol.Size)
  MaxWidth(@ui_protocol.Size)
  MinHeight(@ui_protocol.Size)
  MaxHeight(@ui_protocol.Size)
  Align(@ui_protocol.Align)
  Justify(@ui_protocol.Justify)
  AlignSelf(@ui_protocol.Align)
  FlexGrow(Float)
  FlexShrink(Float)
  FlexWrap(@ui_protocol.FlexWrap)
  GridColumnSpan(UInt16)
  GridRowSpan(UInt16)
  Position(@ui_protocol.PositionMode)
  Top(Float)
  Right(Float)
  Bottom(Float)
  Left(Float)
  ZIndex(Int32)
  Bg(@ui_protocol.Color)
  ClearBg
  Radius(Float)
  Opacity(Float)
  BorderWidth(Float)
  BorderColor(@ui_protocol.Color)
  Border(Float, @ui_protocol.Color)
  Shadow(@ui_protocol.BoxShadow)
  ClearShadow
  Animate(@ui_protocol.Transition)
  BgDyn(() -> @ui_protocol.Color)
  BgOptDyn(() -> @ui_protocol.Color?)
  RadiusDyn(() -> Float)
  OpacityDyn(() -> Float)
  BorderColorDyn(() -> @ui_protocol.Color)
  BorderDyn(() -> (Float, @ui_protocol.Color))
  VisualDyn(() -> @ui_protocol.VisualStyle)
  LayoutDyn(() -> @ui_protocol.LayoutStyle)
  TransformDyn(() -> @ui_protocol.Transform2D)
}

///|
/// Immutable, composable style bundle supporting last-write-wins merging (including explicit
/// zero-value overrides such as `pad(0.0)` and `radius(0.0)`), Run-once static folding,
/// and fine-grained dynamic reactive bindings.
struct Style {
  props : Array[StyleProp]
}

///|
/// Empty style bundle (zero props, zero allocations on mount).
pub fn Style::empty() -> Style {
  { props: [], }
}

///|
/// Construct a composable style bundle from an ordered array of `StyleProp` entries.
/// Later entries override earlier ones (including explicit zero values).
pub fn Style::of(props : Array[StyleProp]) -> Style {
  { props: props.copy(), }
}

///|
/// Return a new `Style` combining `self` with overriding `extra` properties.
pub fn Style::merge(self : Style, extra : Array[StyleProp]) -> Style {
  let combined = self.props.copy()
  for p in extra {
    combined.push(p)
  }
  { props: combined, }
}

///|
/// Return a new `Style` concatenating `other` on top of `self` (later properties win).
pub fn Style::concat(self : Style, other : Style) -> Style {
  self.merge(other.props)
}

///|
/// Return the number of property entries in this style bundle.
pub fn Style::length(self : Style) -> Int32 {
  self.props.length()
}

///|
/// Return whether this style bundle contains any dynamic (`*_dyn`) reactive entries.
pub fn Style::has_dynamic(self : Style) -> Bool {
  for p in self.props {
    match p {
      BgDyn(_)
      | BgOptDyn(_)
      | RadiusDyn(_)
      | OpacityDyn(_)
      | BorderColorDyn(_)
      | BorderDyn(_)
      | VisualDyn(_)
      | LayoutDyn(_)
      | TransformDyn(_) => return true
      _ => ()
    }
  }
  false
}

///|
/// Return whether this style bundle contains any dynamic visual bindings.
fn Style::has_dynamic_visual(self : Style) -> Bool {
  for p in self.props {
    match p {
      BgDyn(_)
      | BgOptDyn(_)
      | RadiusDyn(_)
      | OpacityDyn(_)
      | BorderColorDyn(_)
      | BorderDyn(_)
      | VisualDyn(_) => return true
      _ => ()
    }
  }
  false
}

///|
/// Fold all static layout properties in `self` into a single `LayoutStyle` delta.
pub fn Style::static_layout(self : Style) -> @ui_protocol.LayoutStyle {
  let mut layout = @ui_protocol.LayoutStyle::empty()
  for p in self.props {
    match p {
      Gap(v) => layout = { ..layout, gap: Some(v), }
      CrossGap(v) => layout = { ..layout, cross_gap: Some(v), }
      Padding(e) => layout = { ..layout, padding: Some(e), }
      Margin(e) => layout = { ..layout, margin: Some(e), }
      Width(s) => layout = { ..layout, width: Some(s), }
      Height(s) => layout = { ..layout, height: Some(s), }
      MinWidth(s) => layout = { ..layout, min_width: Some(s), }
      MaxWidth(s) => layout = { ..layout, max_width: Some(s), }
      MinHeight(s) => layout = { ..layout, min_height: Some(s), }
      MaxHeight(s) => layout = { ..layout, max_height: Some(s), }
      Align(a) => layout = { ..layout, align: Some(a), }
      Justify(j) => layout = { ..layout, justify: Some(j), }
      AlignSelf(a) => layout = { ..layout, align_self: Some(a), }
      FlexGrow(v) => layout = { ..layout, flex_grow: Some(v), }
      FlexShrink(v) => layout = { ..layout, flex_shrink: Some(v), }
      FlexWrap(w) => layout = { ..layout, flex_wrap: Some(w), }
      GridColumnSpan(c) => layout = { ..layout, grid_column_span: Some(c), }
      GridRowSpan(r) => layout = { ..layout, grid_row_span: Some(r), }
      Position(pos) => layout = { ..layout, position: Some(pos), }
      Top(v) => layout = { ..layout, top: Some(v), }
      Right(v) => layout = { ..layout, right: Some(v), }
      Bottom(v) => layout = { ..layout, bottom: Some(v), }
      Left(v) => layout = { ..layout, left: Some(v), }
      ZIndex(z) => layout = { ..layout, z_index: Some(z), }
      _ => ()
    }
  }
  layout
}

///|
/// Fold all static visual properties in `self` into a single `VisualStyle`.
pub fn Style::static_visual(self : Style) -> @ui_protocol.VisualStyle {
  let mut visual = @ui_protocol.VisualStyle::empty()
  for p in self.props {
    match p {
      Bg(c) => visual = { ..visual, bg_color: Some(c), }
      ClearBg => visual = { ..visual, bg_color: None, }
      Radius(r) => visual = { ..visual, radius: Some(r), }
      Opacity(o) => visual = { ..visual, opacity: Some(o), }
      BorderWidth(w) => visual = { ..visual, border_width: Some(w), }
      BorderColor(c) => visual = { ..visual, border_color: Some(c), }
      Border(w, c) =>
        visual = { ..visual, border_width: Some(w), border_color: Some(c), }
      Shadow(s) => visual = { ..visual, shadow: Some(s), }
      ClearShadow => visual = { ..visual, shadow: None, }
      _ => ()
    }
  }
  visual
}

///|
/// Return the last static `Animate(...)` transition specified in `self`, if any.
pub fn Style::static_transition(self : Style) -> @ui_protocol.Transition? {
  let mut tr : @ui_protocol.Transition? = None
  for p in self.props {
    match p {
      Animate(t) => tr = Some(t)
      _ => ()
    }
  }
  tr
}

///|
fn merge_visual_override(
  base : @ui_protocol.VisualStyle,
  override_v : @ui_protocol.VisualStyle,
) -> @ui_protocol.VisualStyle {
  {
    bg_color: match override_v.bg_color {
      Some(c) => Some(c)
      None => base.bg_color
    },
    radius: match override_v.radius {
      Some(r) => Some(r)
      None => base.radius
    },
    opacity: match override_v.opacity {
      Some(o) => Some(o)
      None => base.opacity
    },
    border_width: match override_v.border_width {
      Some(w) => Some(w)
      None => base.border_width
    },
    border_color: match override_v.border_color {
      Some(c) => Some(c)
      None => base.border_color
    },
    shadow: match override_v.shadow {
      Some(s) => Some(s)
      None => base.shadow
    },
  }
}

///|
fn has_any_visual(v : @ui_protocol.VisualStyle) -> Bool {
  v.bg_color is Some(_) ||
  v.radius is Some(_) ||
  v.opacity is Some(_) ||
  v.border_width is Some(_) ||
  v.border_color is Some(_) ||
  v.shadow is Some(_)
}

///|
/// Attach any dynamic (`*_dyn`) bindings from `style` onto `node`, folding all visual
/// dynamic properties into at most ONE `Effect` while preserving static visual properties.
fn apply_style_dynamics(
  node : Node,
  style : Style,
  resolved_static_visual : @ui_protocol.VisualStyle,
) -> Unit {
  if !style.has_dynamic() {
    return
  }
  if style.has_dynamic_visual() {
    let props = style.props
    bind_visual_style(node, fn() {
      let mut vis = resolved_static_visual
      for p in props {
        match p {
          Bg(c) => vis = { ..vis, bg_color: Some(c), }
          ClearBg => vis = { ..vis, bg_color: None, }
          Radius(r) => vis = { ..vis, radius: Some(r), }
          Opacity(o) => vis = { ..vis, opacity: Some(o), }
          BorderWidth(w) => vis = { ..vis, border_width: Some(w), }
          BorderColor(c) => vis = { ..vis, border_color: Some(c), }
          Border(w, c) =>
            vis = { ..vis, border_width: Some(w), border_color: Some(c), }
          Shadow(s) => vis = { ..vis, shadow: Some(s), }
          ClearShadow => vis = { ..vis, shadow: None, }
          BgDyn(f) => vis = { ..vis, bg_color: Some(f()), }
          BgOptDyn(f) => vis = { ..vis, bg_color: f(), }
          RadiusDyn(f) => vis = { ..vis, radius: Some(f()), }
          OpacityDyn(f) => vis = { ..vis, opacity: Some(f()), }
          BorderColorDyn(f) => vis = { ..vis, border_color: Some(f()), }
          BorderDyn(f) => {
            let (w, c) = f()
            vis = { ..vis, border_width: Some(w), border_color: Some(c), }
          }
          VisualDyn(f) => vis = merge_visual_override(vis, f())
          _ => ()
        }
      }
      vis
    })
  }
  for p in style.props {
    match p {
      LayoutDyn(f) => bind_layout_style(node, f)
      TransformDyn(f) => bind_transform(node, f)
      _ => ()
    }
  }
}

///|
/// Set main-axis gap between flex/grid children.
pub fn gap(v : Float) -> StyleProp {
  StyleProp::Gap(v)
}

///|
/// Set cross-axis / row gap between wrapped flex lines or grid rows.
pub fn cross_gap(v : Float) -> StyleProp {
  StyleProp::CrossGap(v)
}

///|
/// Set uniform padding on all four edges (supports explicit `pad(0.0)` override).
pub fn pad(v : Float) -> StyleProp {
  StyleProp::Padding(@ui_protocol.Edge::all(v))
}

///|
/// Set symmetric horizontal (`x`) and vertical (`y`) padding.
pub fn pad_xy(horizontal : Float, vertical : Float) -> StyleProp {
  StyleProp::Padding(@ui_protocol.Edge::symmetric(vertical~, horizontal~))
}

///|
/// Set explicit per-side padding `Edge`.
pub fn pad_edge(edge : @ui_protocol.Edge) -> StyleProp {
  StyleProp::Padding(edge)
}

///|
/// Set uniform outer margin on all four edges.
pub fn margin(v : Float) -> StyleProp {
  StyleProp::Margin(@ui_protocol.Edge::all(v))
}

///|
/// Set symmetric horizontal (`x`) and vertical (`y`) margin.
pub fn margin_xy(horizontal : Float, vertical : Float) -> StyleProp {
  StyleProp::Margin(@ui_protocol.Edge::symmetric(vertical~, horizontal~))
}

///|
/// Set explicit per-side margin `Edge`.
pub fn margin_edge(edge : @ui_protocol.Edge) -> StyleProp {
  StyleProp::Margin(edge)
}

///|
/// Set explicit width `Size` (`Px`, `Fill`, `Auto`, `Percent`).
pub fn width(size : @ui_protocol.Size) -> StyleProp {
  StyleProp::Width(size)
}

///|
/// Set explicit height `Size` (`Px`, `Fill`, `Auto`, `Percent`).
pub fn height(size : @ui_protocol.Size) -> StyleProp {
  StyleProp::Height(size)
}

///|
/// Shorthand for `width(Size::Px(px))`.
pub fn w(px : Float) -> StyleProp {
  StyleProp::Width(@ui_protocol.Size::Px(px))
}

///|
/// Shorthand for `height(Size::Px(px))`.
pub fn h(px : Float) -> StyleProp {
  StyleProp::Height(@ui_protocol.Size::Px(px))
}

///|
/// Shorthand for `width(Size::Fill)`.
pub fn w_fill() -> StyleProp {
  StyleProp::Width(@ui_protocol.Size::Fill)
}

///|
/// Shorthand for `height(Size::Fill)`.
pub fn h_fill() -> StyleProp {
  StyleProp::Height(@ui_protocol.Size::Fill)
}

///|
/// Set minimum width constraint.
pub fn min_width(size : @ui_protocol.Size) -> StyleProp {
  StyleProp::MinWidth(size)
}

///|
/// Set maximum width constraint.
pub fn max_width(size : @ui_protocol.Size) -> StyleProp {
  StyleProp::MaxWidth(size)
}

///|
/// Set minimum height constraint.
pub fn min_height(size : @ui_protocol.Size) -> StyleProp {
  StyleProp::MinHeight(size)
}

///|
/// Set maximum height constraint.
pub fn max_height(size : @ui_protocol.Size) -> StyleProp {
  StyleProp::MaxHeight(size)
}

///|
/// Set cross-axis alignment for children.
pub fn align(value : @ui_protocol.Align) -> StyleProp {
  StyleProp::Align(value)
}

///|
/// Set main-axis distribution for children.
pub fn justify(value : @ui_protocol.Justify) -> StyleProp {
  StyleProp::Justify(value)
}

///|
/// Override cross-axis alignment for this node inside its parent.
pub fn align_self(value : @ui_protocol.Align) -> StyleProp {
  StyleProp::AlignSelf(value)
}

///|
/// Set flex grow factor.
pub fn flex_grow(v : Float) -> StyleProp {
  StyleProp::FlexGrow(v)
}

///|
/// Set flex shrink factor.
pub fn flex_shrink(v : Float) -> StyleProp {
  StyleProp::FlexShrink(v)
}

///|
/// Set flex wrap behavior.
pub fn flex_wrap(v : @ui_protocol.FlexWrap) -> StyleProp {
  StyleProp::FlexWrap(v)
}

///|
/// Set CSS Grid column span for a grid child.
pub fn grid_column_span(span : UInt16) -> StyleProp {
  StyleProp::GridColumnSpan(span)
}

///|
/// Set CSS Grid row span for a grid child.
pub fn grid_row_span(span : UInt16) -> StyleProp {
  StyleProp::GridRowSpan(span)
}

///|
/// Set layout positioning mode (`Relative`, `Absolute`, `Fixed`).
pub fn position(mode : @ui_protocol.PositionMode) -> StyleProp {
  StyleProp::Position(mode)
}

///|
/// Set top inset offset for `Absolute`/`Fixed` nodes.
pub fn top(v : Float) -> StyleProp {
  StyleProp::Top(v)
}

///|
/// Set right inset offset for `Absolute`/`Fixed` nodes.
pub fn right(v : Float) -> StyleProp {
  StyleProp::Right(v)
}

///|
/// Set bottom inset offset for `Absolute`/`Fixed` nodes.
pub fn bottom(v : Float) -> StyleProp {
  StyleProp::Bottom(v)
}

///|
/// Set left inset offset for `Absolute`/`Fixed` nodes.
pub fn left(v : Float) -> StyleProp {
  StyleProp::Left(v)
}

///|
/// Set global Z-layer stacking index.
pub fn z_index(z : Int32) -> StyleProp {
  StyleProp::ZIndex(z)
}

///|
/// Set static background fill color.
pub fn bg(color : @ui_protocol.Color) -> StyleProp {
  StyleProp::Bg(color)
}

///|
/// Explicitly clear a previously merged background fill color.
pub fn clear_bg() -> StyleProp {
  StyleProp::ClearBg
}

///|
/// Set corner radius (supports explicit `radius(0.0)` override).
pub fn radius(r : Float) -> StyleProp {
  StyleProp::Radius(r)
}

///|
/// Set opacity in `[0.0, 1.0]`.
pub fn opacity(o : Float) -> StyleProp {
  StyleProp::Opacity(o)
}

///|
/// Set both border width and border color in one concise entry.
pub fn border(width : Float, color : @ui_protocol.Color) -> StyleProp {
  StyleProp::Border(width, color)
}

///|
/// Set static border stroke width.
pub fn border_width(width : Float) -> StyleProp {
  StyleProp::BorderWidth(width)
}

///|
/// Set static border stroke color.
pub fn border_color(color : @ui_protocol.Color) -> StyleProp {
  StyleProp::BorderColor(color)
}

///|
/// Set analytic Gaussian outer drop shadow.
pub fn shadow(s : @ui_protocol.BoxShadow) -> StyleProp {
  StyleProp::Shadow(s)
}

///|
/// Explicitly clear a previously merged outer drop shadow.
pub fn clear_shadow() -> StyleProp {
  StyleProp::ClearShadow
}

///|
/// Attach a render-thread 120Hz transition curve.
pub fn animate(transition : @ui_protocol.Transition) -> StyleProp {
  StyleProp::Animate(transition)
}

///|
/// Bind a reactive background color (creates a fine-grained paint-only binding).
pub fn bg_dyn(compute : () -> @ui_protocol.Color) -> StyleProp {
  StyleProp::BgDyn(compute)
}

///|
/// Bind an optional reactive background color.
pub fn bg_opt_dyn(compute : () -> @ui_protocol.Color?) -> StyleProp {
  StyleProp::BgOptDyn(compute)
}

///|
/// Bind a reactive corner radius.
pub fn radius_dyn(compute : () -> Float) -> StyleProp {
  StyleProp::RadiusDyn(compute)
}

///|
/// Bind a reactive opacity.
pub fn opacity_dyn(compute : () -> Float) -> StyleProp {
  StyleProp::OpacityDyn(compute)
}

///|
/// Bind a reactive border color.
pub fn border_color_dyn(compute : () -> @ui_protocol.Color) -> StyleProp {
  StyleProp::BorderColorDyn(compute)
}

///|
/// Bind reactive `(border_width, border_color)`.
pub fn border_dyn(compute : () -> (Float, @ui_protocol.Color)) -> StyleProp {
  StyleProp::BorderDyn(compute)
}

///|
/// Bind a full reactive `VisualStyle` delta.
pub fn visual_dyn(compute : () -> @ui_protocol.VisualStyle) -> StyleProp {
  StyleProp::VisualDyn(compute)
}

///|
/// Bind a reactive `LayoutStyle` delta.
pub fn layout_dyn(compute : () -> @ui_protocol.LayoutStyle) -> StyleProp {
  StyleProp::LayoutDyn(compute)
}

///|
/// Bind a reactive `Transform2D`.
pub fn transform_dyn(compute : () -> @ui_protocol.Transform2D) -> StyleProp {
  StyleProp::TransformDyn(compute)
}
