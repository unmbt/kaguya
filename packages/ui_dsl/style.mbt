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
  Shrinkable
  FlexWrap(@ui_protocol.FlexWrap)
  GridAutoFitMin(Float)
  ScrollbarMode(@ui_protocol.ScrollbarMode)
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
  BgGradient(@ui_protocol.Gradient)
  ClearBgGradient
  BorderGradient(@ui_protocol.Gradient)
  ClearBorderGradient
  InsetShadow(@ui_protocol.BoxShadow)
  ClearInsetShadow
  BlendMode(@ui_protocol.BlendMode)
  ClipOverflow(Bool)
  Effect(@ui_protocol.VisualEffect)
  ClearEffect
  WindowRegion(@ui_protocol.WindowRegion)
  WindowControl(@ui_protocol.WindowControl)
  AnimateLayout(Bool)
  SharedId(String)
  TransitionDelay(Float)
  Cursor(@ui_protocol.CursorIcon)
  TextOverflow(@ui_protocol.TextOverflow)
  PointerEventsNone(Bool)
  Shimmer(Bool)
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
  Conditional(() -> Bool, Style, Style)
}

///|
const STYLE_FLAG_DYN_VISUAL : UInt32 = 1U

///|
const STYLE_FLAG_DYN_LAYOUT : UInt32 = 2U

///|
const STYLE_FLAG_DYN_TRANSFORM : UInt32 = 4U

///|
const STYLE_FLAG_CONDITIONAL : UInt32 = 8U

///|
const STYLE_FLAG_STATIC_LAYOUT : UInt32 = 16U

///|
const STYLE_FLAG_STATIC_VISUAL : UInt32 = 32U

///|
const STYLE_FLAG_TRANSITION : UInt32 = 64U

///|
const STYLE_FLAG_ANY_DYNAMIC : UInt32 = 15U

///|
fn compute_style_flags(props : Array[StyleProp]) -> UInt32 {
  let mut f = 0U
  for p in props {
    match p {
      BgDyn(_)
      | BgOptDyn(_)
      | RadiusDyn(_)
      | OpacityDyn(_)
      | BorderColorDyn(_)
      | BorderDyn(_)
      | VisualDyn(_) => f = f | STYLE_FLAG_DYN_VISUAL
      LayoutDyn(_) => f = f | STYLE_FLAG_DYN_LAYOUT
      TransformDyn(_) => f = f | STYLE_FLAG_DYN_TRANSFORM
      Conditional(_, _, _) =>
        f = f | STYLE_FLAG_CONDITIONAL | STYLE_FLAG_DYN_VISUAL
      Animate(_) => f = f | STYLE_FLAG_TRANSITION
      Gap(_)
      | CrossGap(_)
      | Padding(_)
      | Margin(_)
      | Width(_)
      | Height(_)
      | MinWidth(_)
      | MaxWidth(_)
      | MinHeight(_)
      | MaxHeight(_)
      | Align(_)
      | Justify(_)
      | AlignSelf(_)
      | FlexGrow(_)
      | FlexShrink(_)
      | Shrinkable
      | FlexWrap(_)
      | GridAutoFitMin(_)
      | ScrollbarMode(_)
      | GridColumnSpan(_)
      | GridRowSpan(_)
      | Position(_)
      | Top(_)
      | Right(_)
      | Bottom(_)
      | Left(_)
      | ZIndex(_) => f = f | STYLE_FLAG_STATIC_LAYOUT
      _ => f = f | STYLE_FLAG_STATIC_VISUAL
    }
  }
  f
}

///|
/// Immutable, composable style bundle supporting last-write-wins merging (including explicit
/// zero-value overrides such as `pad(0.0)` and `radius(0.0)`), Run-once static folding,
/// and fine-grained dynamic reactive bindings.
struct Style {
  props : Array[StyleProp]
  flags : UInt32
}

///|
/// Empty style bundle (zero props, zero allocations on mount).
pub fn Style::empty() -> Style {
  { props: [], flags: 0U, }
}

///|
/// Construct a composable style bundle from an ordered array of `StyleProp` entries.
/// Later entries override earlier ones (including explicit zero values).
pub fn Style::of(props : Array[StyleProp]) -> Style {
  let copied = props.copy()
  { props: copied, flags: compute_style_flags(copied), }
}

///|
/// Return a new `Style` combining `self` with overriding `extra` properties.
pub fn Style::merge(self : Style, extra : Array[StyleProp]) -> Style {
  let combined = self.props.copy()
  for p in extra {
    combined.push(p)
  }
  { props: combined, flags: self.flags | compute_style_flags(extra), }
}

///|
/// Return a new `Style` concatenating `other` on top of `self` (later properties win).
pub fn Style::concat(self : Style, other : Style) -> Style {
  let combined = self.props.copy()
  for p in other.props {
    combined.push(p)
  }
  { props: combined, flags: self.flags | other.flags, }
}

///|
/// Return the number of property entries in this style bundle.
pub fn Style::length(self : Style) -> Int32 {
  self.props.length()
}

///|
/// Return whether this style bundle contains any dynamic (`*_dyn` / `when`) reactive entries.
pub fn Style::has_dynamic(self : Style) -> Bool {
  (self.flags & STYLE_FLAG_ANY_DYNAMIC) != 0U
}

///|
/// Return whether this style bundle contains any dynamic visual bindings.
fn Style::has_dynamic_visual(self : Style) -> Bool {
  (self.flags & STYLE_FLAG_DYN_VISUAL) != 0U
}

///|
fn Style::has_conditional_layout(self : Style) -> Bool {
  if (self.flags & STYLE_FLAG_CONDITIONAL) == 0U {
    return false
  }
  for p in self.props {
    match p {
      Conditional(_, a, b) =>
        if (a.flags & STYLE_FLAG_STATIC_LAYOUT) != 0U ||
          (b.flags & STYLE_FLAG_STATIC_LAYOUT) != 0U {
          return true
        }
      _ => ()
    }
  }
  false
}

///|
/// Single-pass static fold returning `(LayoutStyle, VisualStyle, Transition?)` without
/// re-scanning `self.props` multiple times on container mount.
fn Style::fold_static(
  self : Style,
) -> (
  @ui_protocol.LayoutStyle,
  @ui_protocol.VisualStyle,
  @ui_protocol.Transition?,
) {
  let want_layout = (self.flags & STYLE_FLAG_STATIC_LAYOUT) != 0U
  let want_visual = (self.flags & STYLE_FLAG_STATIC_VISUAL) != 0U
  let want_tr = (self.flags & STYLE_FLAG_TRANSITION) != 0U
  if !want_layout && !want_visual && !want_tr {
    return (
      @ui_protocol.LayoutStyle::empty(),
      @ui_protocol.VisualStyle::empty(),
      None,
    )
  }
  let mut display : @ui_protocol.DisplayMode? = None
  let mut gap : Float? = None
  let mut cross_gap : Float? = None
  let mut padding : @ui_protocol.Edge? = None
  let mut margin : @ui_protocol.Edge? = None
  let mut width : @ui_protocol.Size? = None
  let mut height : @ui_protocol.Size? = None
  let mut min_width : @ui_protocol.Size? = None
  let mut max_width : @ui_protocol.Size? = None
  let mut min_height : @ui_protocol.Size? = None
  let mut max_height : @ui_protocol.Size? = None
  let mut align : @ui_protocol.Align? = None
  let mut justify : @ui_protocol.Justify? = None
  let mut align_self : @ui_protocol.Align? = None
  let mut flex_grow : Float? = None
  let mut flex_shrink : Float? = None
  let mut flex_wrap : @ui_protocol.FlexWrap? = None
  let mut grid_auto_fit_min : Float? = None
  let mut scrollbar_mode : @ui_protocol.ScrollbarMode? = None
  let mut grid_column_span : UInt16? = None
  let mut grid_row_span : UInt16? = None
  let mut position : @ui_protocol.PositionMode? = None
  let mut top : Float? = None
  let mut right : Float? = None
  let mut bottom : Float? = None
  let mut left : Float? = None
  let mut z_index : Int32? = None

  let mut bg_color : @ui_protocol.Color? = None
  let mut radius : Float? = None
  let mut opacity : Float? = None
  let mut border_width : Float? = None
  let mut border_color : @ui_protocol.Color? = None
  let mut shadow : @ui_protocol.BoxShadow? = None
  let mut bg_gradient : @ui_protocol.Gradient? = None
  let mut border_gradient : @ui_protocol.Gradient? = None
  let mut inset_shadow : @ui_protocol.BoxShadow? = None
  let mut blend_mode : @ui_protocol.BlendMode? = None
  let mut clip_overflow : Bool? = None
  let mut effect : @ui_protocol.VisualEffect? = None
  let mut window_region : @ui_protocol.WindowRegion? = None
  let mut window_control : @ui_protocol.WindowControl? = None
  let mut animate_layout : Bool? = None
  let mut shared_id : String? = None
  let mut transition_delay_ms : Float? = None
  let mut cursor : @ui_protocol.CursorIcon? = None
  let mut text_overflow : @ui_protocol.TextOverflow? = None
  let mut pointer_events_none : Bool? = None
  let mut shimmer : Bool? = None

  let mut tr : @ui_protocol.Transition? = None

  for p in self.props {
    match p {
      Gap(v) => gap = Some(v)
      CrossGap(v) => cross_gap = Some(v)
      Padding(e) => padding = Some(e)
      Margin(e) => margin = Some(e)
      Width(s) => width = Some(s)
      Height(s) => height = Some(s)
      MinWidth(s) => min_width = Some(s)
      MaxWidth(s) => max_width = Some(s)
      MinHeight(s) => min_height = Some(s)
      MaxHeight(s) => max_height = Some(s)
      Align(a) => align = Some(a)
      Justify(j) => justify = Some(j)
      AlignSelf(a) => align_self = Some(a)
      FlexGrow(v) => flex_grow = Some(v)
      FlexShrink(v) => flex_shrink = Some(v)
      Shrinkable => {
        flex_shrink = Some((1.0 : Float))
        min_width = Some(@ui_protocol.Size::Px((0.0 : Float)))
      }
      FlexWrap(w) => flex_wrap = Some(w)
      GridAutoFitMin(min_w) => {
        display = Some(@ui_protocol.DisplayMode::Grid)
        grid_auto_fit_min = Some(min_w)
      }
      ScrollbarMode(sm) => scrollbar_mode = Some(sm)
      GridColumnSpan(c) => grid_column_span = Some(c)
      GridRowSpan(r) => grid_row_span = Some(r)
      Position(pos) => position = Some(pos)
      Top(v) => top = Some(v)
      Right(v) => right = Some(v)
      Bottom(v) => bottom = Some(v)
      Left(v) => left = Some(v)
      ZIndex(z) => z_index = Some(z)
      Bg(c) => bg_color = Some(c)
      ClearBg => bg_color = None
      Radius(r) => radius = Some(r)
      Opacity(o) => opacity = Some(o)
      BorderWidth(w) => border_width = Some(w)
      BorderColor(c) => border_color = Some(c)
      Border(w, c) => {
        border_width = Some(w)
        border_color = Some(c)
      }
      Shadow(s) => shadow = Some(s)
      ClearShadow => shadow = None
      BgGradient(g) => bg_gradient = Some(g)
      ClearBgGradient => bg_gradient = None
      BorderGradient(g) => border_gradient = Some(g)
      ClearBorderGradient => border_gradient = None
      InsetShadow(s) => inset_shadow = Some(s)
      ClearInsetShadow => inset_shadow = None
      BlendMode(m) => blend_mode = Some(m)
      ClipOverflow(c) => clip_overflow = Some(c)
      Effect(e) => effect = Some(e)
      ClearEffect => effect = Some(@ui_protocol.VisualEffect::None)
      WindowRegion(r) => window_region = Some(r)
      WindowControl(c) => window_control = Some(c)
      AnimateLayout(al) => animate_layout = Some(al)
      SharedId(sid) => shared_id = Some(sid)
      TransitionDelay(d) => transition_delay_ms = Some(d)
      Cursor(icon) => cursor = Some(icon)
      TextOverflow(mode) => text_overflow = Some(mode)
      PointerEventsNone(pe) => pointer_events_none = Some(pe)
      Shimmer(sh) => shimmer = Some(sh)
      Animate(t) => tr = Some(t)
      _ => ()
    }
  }
  let layout : @ui_protocol.LayoutStyle = if want_layout {
    {
      ..@ui_protocol.LayoutStyle::empty(),
      display,
      gap,
      cross_gap,
      padding,
      margin,
      width,
      height,
      min_width,
      max_width,
      min_height,
      max_height,
      align,
      justify,
      align_self,
      flex_grow,
      flex_shrink,
      flex_wrap,
      grid_auto_fit_min,
      scrollbar_mode,
      grid_column_span,
      grid_row_span,
      position,
      top,
      right,
      bottom,
      left,
      z_index,
    }
  } else {
    @ui_protocol.LayoutStyle::empty()
  }
  let visual : @ui_protocol.VisualStyle = if want_visual {
    {
      bg_color,
      radius,
      opacity,
      border_width,
      border_color,
      shadow,
      bg_gradient,
      border_gradient,
      inset_shadow,
      blend_mode,
      clip_overflow,
      effect,
      window_region,
      window_control,
      animate_layout,
      shared_id,
      transition_delay_ms,
      cursor,
      text_overflow,
      pointer_events_none,
      shimmer,
    }
  } else {
    @ui_protocol.VisualStyle::empty()
  }
  (layout, visual, tr)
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
      Shrinkable =>
        layout = {
          ..layout,
          flex_shrink: Some((1.0 : Float)),
          min_width: Some(@ui_protocol.Size::Px((0.0 : Float))),
        }
      FlexWrap(w) => layout = { ..layout, flex_wrap: Some(w), }
      GridAutoFitMin(min_w) =>
        layout = {
          ..layout,
          display: Some(@ui_protocol.DisplayMode::Grid),
          grid_auto_fit_min: Some(min_w),
        }
      ScrollbarMode(sm) => layout = { ..layout, scrollbar_mode: Some(sm), }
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
      BgGradient(g) => visual = { ..visual, bg_gradient: Some(g), }
      ClearBgGradient => visual = { ..visual, bg_gradient: None, }
      BorderGradient(g) => visual = { ..visual, border_gradient: Some(g), }
      ClearBorderGradient => visual = { ..visual, border_gradient: None, }
      InsetShadow(s) => visual = { ..visual, inset_shadow: Some(s), }
      ClearInsetShadow => visual = { ..visual, inset_shadow: None, }
      BlendMode(m) => visual = { ..visual, blend_mode: Some(m), }
      ClipOverflow(c) => visual = { ..visual, clip_overflow: Some(c), }
      Effect(e) => visual = { ..visual, effect: Some(e), }
      ClearEffect =>
        visual = { ..visual, effect: Some(@ui_protocol.VisualEffect::None), }
      WindowRegion(r) => visual = { ..visual, window_region: Some(r), }
      WindowControl(c) => visual = { ..visual, window_control: Some(c), }
      AnimateLayout(al) => visual = { ..visual, animate_layout: Some(al), }
      SharedId(sid) => visual = { ..visual, shared_id: Some(sid), }
      TransitionDelay(d) => visual = { ..visual, transition_delay_ms: Some(d), }
      Cursor(icon) => visual = { ..visual, cursor: Some(icon), }
      TextOverflow(mode) => visual = { ..visual, text_overflow: Some(mode), }
      PointerEventsNone(pe) =>
        visual = { ..visual, pointer_events_none: Some(pe), }
      Shimmer(sh) => visual = { ..visual, shimmer: Some(sh), }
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
    bg_gradient: match override_v.bg_gradient {
      Some(g) => Some(g)
      None => base.bg_gradient
    },
    border_gradient: match override_v.border_gradient {
      Some(g) => Some(g)
      None => base.border_gradient
    },
    inset_shadow: match override_v.inset_shadow {
      Some(s) => Some(s)
      None => base.inset_shadow
    },
    blend_mode: match override_v.blend_mode {
      Some(m) => Some(m)
      None => base.blend_mode
    },
    clip_overflow: match override_v.clip_overflow {
      Some(c) => Some(c)
      None => base.clip_overflow
    },
    effect: match override_v.effect {
      Some(e) => Some(e)
      None => base.effect
    },
    window_region: match override_v.window_region {
      Some(r) => Some(r)
      None => base.window_region
    },
    window_control: match override_v.window_control {
      Some(c) => Some(c)
      None => base.window_control
    },
    animate_layout: match override_v.animate_layout {
      Some(al) => Some(al)
      None => base.animate_layout
    },
    shared_id: match override_v.shared_id {
      Some(sid) => Some(sid)
      None => base.shared_id
    },
    transition_delay_ms: match override_v.transition_delay_ms {
      Some(d) => Some(d)
      None => base.transition_delay_ms
    },
    cursor: match override_v.cursor {
      Some(c) => Some(c)
      None => base.cursor
    },
    text_overflow: match override_v.text_overflow {
      Some(ov) => Some(ov)
      None => base.text_overflow
    },
    pointer_events_none: match override_v.pointer_events_none {
      Some(pe) => Some(pe)
      None => base.pointer_events_none
    },
    shimmer: match override_v.shimmer {
      Some(sh) => Some(sh)
      None => base.shimmer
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
  v.shadow is Some(_) ||
  v.bg_gradient is Some(_) ||
  v.border_gradient is Some(_) ||
  v.inset_shadow is Some(_) ||
  v.blend_mode is Some(_) ||
  v.clip_overflow is Some(_) ||
  v.effect is Some(_) ||
  v.window_region is Some(_) ||
  v.window_control is Some(_) ||
  v.animate_layout is Some(_) ||
  v.shared_id is Some(_) ||
  v.transition_delay_ms is Some(_) ||
  v.cursor is Some(_) ||
  v.text_overflow is Some(_) ||
  v.pointer_events_none is Some(_) ||
  v.shimmer is Some(_)
}

///|
fn eval_style_visual(
  props : Array[StyleProp],
  base : @ui_protocol.VisualStyle,
) -> @ui_protocol.VisualStyle {
  let mut vis = base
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
      BgGradient(g) => vis = { ..vis, bg_gradient: Some(g), }
      ClearBgGradient => vis = { ..vis, bg_gradient: None, }
      BorderGradient(g) => vis = { ..vis, border_gradient: Some(g), }
      ClearBorderGradient => vis = { ..vis, border_gradient: None, }
      InsetShadow(s) => vis = { ..vis, inset_shadow: Some(s), }
      ClearInsetShadow => vis = { ..vis, inset_shadow: None, }
      BlendMode(m) => vis = { ..vis, blend_mode: Some(m), }
      ClipOverflow(c) => vis = { ..vis, clip_overflow: Some(c), }
      Effect(e) => vis = { ..vis, effect: Some(e), }
      ClearEffect =>
        vis = { ..vis, effect: Some(@ui_protocol.VisualEffect::None), }
      WindowRegion(r) => vis = { ..vis, window_region: Some(r), }
      WindowControl(c) => vis = { ..vis, window_control: Some(c), }
      AnimateLayout(al) => vis = { ..vis, animate_layout: Some(al), }
      SharedId(sid) => vis = { ..vis, shared_id: Some(sid), }
      TransitionDelay(d) => vis = { ..vis, transition_delay_ms: Some(d), }
      Cursor(icon) => vis = { ..vis, cursor: Some(icon), }
      TextOverflow(mode) => vis = { ..vis, text_overflow: Some(mode), }
      PointerEventsNone(pe) => vis = { ..vis, pointer_events_none: Some(pe), }
      Shimmer(sh) => vis = { ..vis, shimmer: Some(sh), }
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
      Conditional(cond, active_s, fallback_s) => {
        let chosen = if cond() { active_s } else { fallback_s }
        vis = eval_style_visual(chosen.props, vis)
      }
      _ => ()
    }
  }
  vis
}

///|
fn merge_layout_override(
  base : @ui_protocol.LayoutStyle,
  ov : @ui_protocol.LayoutStyle,
) -> @ui_protocol.LayoutStyle {
  {
    direction: match ov.direction {
      Some(v) => Some(v)
      None => base.direction
    },
    gap: match ov.gap {
      Some(v) => Some(v)
      None => base.gap
    },
    padding: match ov.padding {
      Some(v) => Some(v)
      None => base.padding
    },
    align: match ov.align {
      Some(v) => Some(v)
      None => base.align
    },
    justify: match ov.justify {
      Some(v) => Some(v)
      None => base.justify
    },
    width: match ov.width {
      Some(v) => Some(v)
      None => base.width
    },
    height: match ov.height {
      Some(v) => Some(v)
      None => base.height
    },
    flex_grow: match ov.flex_grow {
      Some(v) => Some(v)
      None => base.flex_grow
    },
    display: match ov.display {
      Some(v) => Some(v)
      None => base.display
    },
    flex_wrap: match ov.flex_wrap {
      Some(v) => Some(v)
      None => base.flex_wrap
    },
    flex_shrink: match ov.flex_shrink {
      Some(v) => Some(v)
      None => base.flex_shrink
    },
    cross_gap: match ov.cross_gap {
      Some(v) => Some(v)
      None => base.cross_gap
    },
    margin: match ov.margin {
      Some(v) => Some(v)
      None => base.margin
    },
    align_self: match ov.align_self {
      Some(v) => Some(v)
      None => base.align_self
    },
    min_width: match ov.min_width {
      Some(v) => Some(v)
      None => base.min_width
    },
    max_width: match ov.max_width {
      Some(v) => Some(v)
      None => base.max_width
    },
    min_height: match ov.min_height {
      Some(v) => Some(v)
      None => base.min_height
    },
    max_height: match ov.max_height {
      Some(v) => Some(v)
      None => base.max_height
    },
    grid_columns: match ov.grid_columns {
      Some(v) => Some(v)
      None => base.grid_columns
    },
    grid_rows: match ov.grid_rows {
      Some(v) => Some(v)
      None => base.grid_rows
    },
    grid_column_span: match ov.grid_column_span {
      Some(v) => Some(v)
      None => base.grid_column_span
    },
    grid_row_span: match ov.grid_row_span {
      Some(v) => Some(v)
      None => base.grid_row_span
    },
    position: match ov.position {
      Some(v) => Some(v)
      None => base.position
    },
    top: match ov.top {
      Some(v) => Some(v)
      None => base.top
    },
    right: match ov.right {
      Some(v) => Some(v)
      None => base.right
    },
    bottom: match ov.bottom {
      Some(v) => Some(v)
      None => base.bottom
    },
    left: match ov.left {
      Some(v) => Some(v)
      None => base.left
    },
    z_index: match ov.z_index {
      Some(v) => Some(v)
      None => base.z_index
    },
    grid_auto_fit_min: match ov.grid_auto_fit_min {
      Some(v) => Some(v)
      None => base.grid_auto_fit_min
    },
    scrollbar_mode: match ov.scrollbar_mode {
      Some(v) => Some(v)
      None => base.scrollbar_mode
    },
  }
}

///|
/// Attach any dynamic (`*_dyn` / `when`) bindings from `style` onto `node`, folding all visual
/// dynamic properties into at most ONE `Effect` while preserving static visual properties.
pub fn apply_style_dynamics(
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
      eval_style_visual(props, resolved_static_visual)
    })
  }
  if style.has_conditional_layout() {
    let props = style.props
    let base_layout = style.static_layout()
    bind_layout_style(node, fn() {
      let mut cur = base_layout
      for p in props {
        match p {
          Conditional(cond, active_s, fallback_s) => {
            let chosen = if cond() { active_s } else { fallback_s }
            cur = merge_layout_override(cur, chosen.static_layout())
          }
          _ => ()
        }
      }
      cur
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
/// Opt-in CSS-style shrinking for flex items (`flex_shrink: 1.0`, `min_width: Px(0.0)`),
/// allowing text and nested containers to shrink cleanly inside narrow parents.
pub fn shrinkable() -> StyleProp {
  StyleProp::Shrinkable
}

///|
/// Set flex wrap behavior.
pub fn flex_wrap(v : @ui_protocol.FlexWrap) -> StyleProp {
  StyleProp::FlexWrap(v)
}

///|
/// Configure an auto-fit CSS Grid container (`display: Grid`, `grid_auto_fit_min: min_col_width`),
/// automatically fitting as many `1fr` columns of at least `min_col_width` px as available width permits.
pub fn grid_auto_fit(min_col_width : Float) -> StyleProp {
  StyleProp::GridAutoFitMin(min_col_width)
}

///|
/// Configure scrollbar behavior (`Overlay`, `Fixed` reserved gutter, or `Hidden`) on `scroll_container`.
pub fn scrollbar_mode(mode : @ui_protocol.ScrollbarMode) -> StyleProp {
  StyleProp::ScrollbarMode(mode)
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
/// Explicitly clear a previously merged background gradient.
pub fn clear_bg_gradient() -> StyleProp {
  StyleProp::ClearBgGradient
}

///|
/// Explicitly clear a previously merged border gradient.
pub fn clear_border_gradient() -> StyleProp {
  StyleProp::ClearBorderGradient
}

///|
/// Explicitly clear a previously merged inner shadow.
pub fn clear_inset_shadow() -> StyleProp {
  StyleProp::ClearInsetShadow
}

///|
/// Explicitly clear a previously merged visual effect.
pub fn clear_effect() -> StyleProp {
  StyleProp::ClearEffect
}

///|
/// Set a GPU-native 2-stop linear or radial background gradient fill.
pub fn bg_gradient(g : @ui_protocol.Gradient) -> StyleProp {
  StyleProp::BgGradient(g)
}

///|
/// Set a GPU-native 2-stop linear or radial gradient border stroke (e.g. 1px glass rim highlight).
pub fn border_gradient(width : Float, g : @ui_protocol.Gradient) -> Style {
  Style::of([StyleProp::BorderWidth(width), StyleProp::BorderGradient(g)])
}

///|
/// Set a GPU-native border gradient without modifying `border_width`.
pub fn border_gradient_only(g : @ui_protocol.Gradient) -> StyleProp {
  StyleProp::BorderGradient(g)
}

///|
/// Set an analytic Gaussian inner shadow (clipped inside the node's rounded rect).
pub fn inset_shadow(s : @ui_protocol.BoxShadow) -> StyleProp {
  StyleProp::InsetShadow(s)
}

///|
/// Set the node's compositing blend mode (`Normal` or `Additive` neon glow).
pub fn blend_mode(mode : @ui_protocol.BlendMode) -> StyleProp {
  StyleProp::BlendMode(mode)
}

///|
/// Clip child content to this node's rounded rectangle (`radius`).
pub fn clip_overflow(enabled~ : Bool = true) -> StyleProp {
  StyleProp::ClipOverflow(enabled)
}

///|
/// Apply a built-in `VisualEffect` to this node.
pub fn visual_effect(effect : @ui_protocol.VisualEffect) -> StyleProp {
  StyleProp::Effect(effect)
}

///|
/// Apply an on-demand Dual Kawase backdrop blur (`radius` in logical px, `saturation` multiplier, `tint` overlay).
pub fn backdrop_blur(
  radius~ : Float = 16.0,
  saturation~ : Float = 1.2,
  tint~ : @ui_protocol.Color = @ui_protocol.Color::rgba(255, 255, 255, 0.08),
) -> StyleProp {
  StyleProp::Effect(
    @ui_protocol.VisualEffect::BackdropBlur(radius~, saturation~, tint~),
  )
}

///|
/// Apply built-in frosted glass effect (blurred backdrop + subtle crystalline grain + 1px bevel rim highlight).
pub fn frost_glass(
  strength~ : Float = 0.65,
  blur~ : Float = 18.0,
  rim_intensity~ : Float = 0.35,
  tint~ : @ui_protocol.Color = @ui_protocol.Color::rgba(22, 24, 36, 0.45),
) -> StyleProp {
  StyleProp::Effect(
    @ui_protocol.VisualEffect::FrostGlass(
      strength~,
      blur~,
      rim_intensity~,
      tint~,
    ),
  )
}

///|
/// Apply built-in chromatic refractive jelly glass (bevel dispersion + pastel rainbow rim highlight).
pub fn jelly_glass(
  blur~ : Float = 18.0,
  bevel~ : Float = 18.0,
  depth~ : Float = 10.0,
  tint~ : @ui_protocol.Color = @ui_protocol.Color::rgba(22, 21, 28, 0.68),
) -> StyleProp {
  StyleProp::Effect(
    @ui_protocol.VisualEffect::JellyGlass(blur~, bevel~, depth~, tint~),
  )
}

///|
/// Apply an analytical SDF outer glow with automatic quad `bleed` expansion (zero extra FBO pass).
pub fn outer_glow(
  color : @ui_protocol.Color,
  radius~ : Float = 16.0,
  strength~ : Float = 0.8,
) -> StyleProp {
  StyleProp::Effect(
    @ui_protocol.VisualEffect::OuterGlow(color~, radius~, strength~),
  )
}

///|
/// Apply a CRT picture-tube content post-process (barrel curvature, scanlines, vignette, glass reflection).
pub fn crt_glass(
  scanlines~ : Float = 200.0,
  curvature~ : Float = 0.6,
  vignette~ : Float = 0.65,
) -> StyleProp {
  StyleProp::Effect(
    @ui_protocol.VisualEffect::CrtGlass(scanlines~, curvature~, vignette~),
  )
}

///|
/// Mark a node's frameless OS window hit-test region (`Drag`, `NoDrag`, or `Inherit`).
pub fn window_region(region : @ui_protocol.WindowRegion) -> StyleProp {
  StyleProp::WindowRegion(region)
}

///|
/// Mark a node as a native window caption control (`Minimize`, `Maximize`, `Close`).
pub fn window_control(control : @ui_protocol.WindowControl) -> StyleProp {
  StyleProp::WindowControl(control)
}

///|
/// Opt this node into automatic 120Hz FLIP layout-change animations (smoothly animates position/size deltas).
pub fn animate_layout(enabled~ : Bool = true) -> StyleProp {
  StyleProp::AnimateLayout(enabled)
}

///|
/// Tag this node with a cross-subtree shared element identifier (e.g. `"album-cover"`).
/// When an element with the same `shared_id` unmounts and another mounts in the same/next layout pass,
/// the engine automatically FLIP-springs from the old screen rect and velocity into the new rect.
pub fn shared_id(id : String) -> StyleProp {
  StyleProp::SharedId(id)
}

///|
/// Configure a render-thread transition start delay in milliseconds (used for staggered list entrances).
pub fn transition_delay(delay_ms : Float) -> StyleProp {
  StyleProp::TransitionDelay(delay_ms)
}

///|
/// Set the native OS pointer cursor shape displayed when hovering this node.
pub fn cursor(icon : @ui_protocol.CursorIcon) -> StyleProp {
  StyleProp::Cursor(icon)
}

///|
/// Set text line-wrapping and overflow truncation behavior (`Wrap`, `Clip`, or `Ellipsis`).
pub fn text_overflow(mode : @ui_protocol.TextOverflow) -> StyleProp {
  StyleProp::TextOverflow(mode)
}

///|
/// Shorthand for `text_overflow(TextOverflow::Ellipsis)` (single-line truncation with `...`).
pub fn ellipsis() -> StyleProp {
  StyleProp::TextOverflow(@ui_protocol.TextOverflow::Ellipsis)
}

///|
/// Make this node (and its subtree) transparent to pointer hit-testing (CSS `pointer-events: none`).
pub fn pointer_events_none(enabled~ : Bool = true) -> StyleProp {
  StyleProp::PointerEventsNone(enabled)
}

///|
/// Enable a continuous 120Hz render-thread shimmer highlight sweep across this node
/// (ideal for `skeleton` loading placeholders; zero Signal timers and does not block `HeadlessApp::settle()`).
pub fn shimmer(enabled~ : Bool = true) -> StyleProp {
  StyleProp::Shimmer(enabled)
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

///|
/// Conditionally apply `active` style bundle when `cond()` returns `true`, or `fallback` otherwise.
/// Evaluates reactively inside a single folded visual/layout effect without scattering individual `*_dyn` calls.
pub fn when(
  cond : () -> Bool,
  active : Style,
  fallback~ : Style = Style::empty(),
) -> StyleProp {
  StyleProp::Conditional(cond, active, fallback)
}

///|
/// Preset semantic card style (theme-reactive surface, subtle border, medium padding & rounded corners).
pub fn Style::card(elevated~ : Bool = false) -> Style {
  let t0 = use_theme_peek()
  let props : Array[StyleProp] = [
    pad(t0.space_lg),
    gap(t0.space_md),
    radius(t0.radius_lg),
    bg_dyn(fn() {
      let t = use_theme()
      if elevated {
        t.bg_surface_elevated
      } else {
        t.bg_surface
      }
    }),
    border_dyn(fn() { (1.0, use_theme().border_subtle) }),
    animate(theme_transition()),
  ]
  if elevated {
    props.push(
      shadow(
        @ui_protocol.BoxShadow::new(
          offset_y=6.0,
          blur=18.0,
          color=@ui_protocol.Color::rgba(15, 23, 42, 0.16),
        ),
      ),
    )
  }
  Style::of(props)
}

///|
/// Preset horizontal row style with `SpaceBetween` justification and vertically centered items.
pub fn Style::row_between(gap_px~ : Float = 8.0) -> Style {
  Style::of([
    w_fill(),
    gap(gap_px),
    align(@ui_protocol.Align::Center),
    justify(@ui_protocol.Justify::SpaceBetween),
  ])
}

///|
/// Preset compact vertical stack spacing (`gap=8.0`, `pad=8.0`).
pub fn Style::stack_sm() -> Style {
  let t0 = use_theme_peek()
  Style::of([gap(t0.space_sm), pad(t0.space_sm)])
}

///|
/// Preset standard vertical stack spacing (`gap=12.0`, `pad=16.0`).
pub fn Style::stack_md() -> Style {
  let t0 = use_theme_peek()
  Style::of([gap(t0.space_md), pad(t0.space_lg)])
}
