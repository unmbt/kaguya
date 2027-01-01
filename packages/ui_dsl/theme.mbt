///|
/// High-level theme polarity (`Light` or `Dark`).
#derive(Eq, Debug)
pub(all) enum ThemeMode {
  Light
  Dark
}

///|
/// User-selectable theme preference supporting automatic OS theme following (`System`)
/// alongside explicit manual overrides (`Light` / `Dark`).
#derive(Eq, Debug)
pub(all) enum ThemePreference {
  System
  Light
  Dark
}

///|
/// Unified validation status shared across `ui_form` and `ui_widgets` inputs via Context.
#derive(Eq, Debug)
pub(all) enum FormStatus {
  Default
  Warning
  Error
}

///|
/// Inherited form-level control configuration propagated from `form` / `form_item`
/// down to descendant input widgets via reactive Context.
/// `status` is a reactive getter closure so descendant inputs update dynamically
/// whenever validation errors appear or clear after mount.
pub(all) struct FormControlContext {
  size : ControlSize
  disabled : Bool
  status : () -> FormStatus
}

///|
let form_control_ctx : @ui_reactive.Context[FormControlContext?] = @ui_reactive.create_context(
  None,
)

///|
/// Provide inherited `FormControlContext` (`size`, `disabled`, `status`) to descendants.
pub fn provide_form_control_context(
  ctx : FormControlContext,
  render : () -> Node,
) -> Node {
  @ui_reactive.provide(form_control_ctx, Some(ctx), render)
}

///|
/// Read the enclosing `FormControlContext`, if inside a `form` or `form_item`.
pub fn use_form_control_context() -> FormControlContext? {
  @ui_reactive.use_context(form_control_ctx)
}

///|
/// Resolve concrete `ThemeTokens` from a user `ThemePreference` and the host OS dark-mode flag.
pub fn ThemeTokens::resolve(
  pref : ThemePreference,
  system_dark~ : Bool,
) -> ThemeTokens {
  match pref {
    System =>
      if system_dark {
        ThemeTokens::dark()
      } else {
        ThemeTokens::light()
      }
    Light => ThemeTokens::light()
    Dark => ThemeTokens::dark()
  }
}

///|
/// Unified four-step control size grid strictly aligned with Naive UI
/// (`Tiny=22px`, `Small=28px`, `Medium=34px`, `Large=40px`).
#derive(Eq, Debug)
pub(all) enum ControlSize {
  Tiny
  Small
  Medium
  Large
}

///|
/// Resolve control height in logical pixels from `ThemeTokens`.
pub fn ControlSize::height(self : ControlSize, t : ThemeTokens) -> Float {
  match self {
    Tiny => t.height_tiny
    Small => t.height_sm
    Medium => t.height_md
    Large => t.height_lg
  }
}

///|
/// Resolve control typography size in logical pixels from `ThemeTokens`.
pub fn ControlSize::font_size(self : ControlSize, t : ThemeTokens) -> Float {
  match self {
    Tiny => t.font_xs
    Small => 12.0
    Medium => t.font_md
    Large => 15.0
  }
}

///|
/// Resolve horizontal inner padding in logical pixels for buttons and inputs.
pub fn ControlSize::padding_x(self : ControlSize) -> Float {
  match self {
    Tiny => 8.0
    Small => 10.0
    Medium => 14.0
    Large => 18.0
  }
}

///|
/// Resolve corner radius from `ThemeTokens` matching the control scale.
pub fn ControlSize::radius(self : ControlSize, t : ThemeTokens) -> Float {
  match self {
    Tiny | Small => t.radius_sm
    Medium | Large => t.radius_md
  }
}

///|
/// Complete semantic design token palette driving reactive Light/Dark/Custom themes
/// with O(delta) paint-only updates (zero subtree rebuilds, zero relayouts).
#derive(Eq, Debug)
pub(all) struct ThemeTokens {
  mode : ThemeMode
  bg_canvas : @ui_protocol.Color
  bg_surface : @ui_protocol.Color
  bg_surface_elevated : @ui_protocol.Color
  bg_surface_secondary : @ui_protocol.Color
  bg_backdrop : @ui_protocol.Color
  border : @ui_protocol.Color
  border_subtle : @ui_protocol.Color
  border_strong : @ui_protocol.Color
  border_focus : @ui_protocol.Color
  text_primary : @ui_protocol.Color
  text_secondary : @ui_protocol.Color
  text_muted : @ui_protocol.Color
  text_on_accent : @ui_protocol.Color
  accent_primary : @ui_protocol.Color
  accent_hover : @ui_protocol.Color
  accent_pressed : @ui_protocol.Color
  accent_suppl : @ui_protocol.Color
  info : @ui_protocol.Color
  info_hover : @ui_protocol.Color
  info_pressed : @ui_protocol.Color
  info_suppl : @ui_protocol.Color
  success : @ui_protocol.Color
  success_hover : @ui_protocol.Color
  success_pressed : @ui_protocol.Color
  success_suppl : @ui_protocol.Color
  warning : @ui_protocol.Color
  warning_hover : @ui_protocol.Color
  warning_pressed : @ui_protocol.Color
  warning_suppl : @ui_protocol.Color
  danger : @ui_protocol.Color
  danger_hover : @ui_protocol.Color
  danger_pressed : @ui_protocol.Color
  danger_suppl : @ui_protocol.Color
  radius_sm : Float
  radius_md : Float
  radius_lg : Float
  space_xs : Float
  space_sm : Float
  space_md : Float
  space_lg : Float
  space_xl : Float
  font_xs : Float
  font_sm : Float
  font_md : Float
  font_lg : Float
  font_xl : Float
  height_tiny : Float
  height_sm : Float
  height_md : Float
  height_lg : Float
  focus_ring_blur : Float
  focus_ring_spread : Float
  focus_ring_alpha : Float
  motion_fast_ms : Float
  motion_normal_ms : Float
  motion_slow_ms : Float
}

///|
/// Built-in crisp Light theme token palette (WCAG AA contrast compliant).
pub fn ThemeTokens::light() -> ThemeTokens {
  {
    mode: Light,
    bg_canvas: @ui_protocol.Color::hex(0xF8FAFCU),
    bg_surface: @ui_protocol.Color::hex(0xFFFFFFU),
    bg_surface_elevated: @ui_protocol.Color::hex(0xFFFFFFU),
    bg_surface_secondary: @ui_protocol.Color::hex(0xE2E8F0U),
    bg_backdrop: @ui_protocol.Color::rgba(15, 23, 42, 0.50),
    border: @ui_protocol.Color::hex(0xCBD5E1U),
    border_subtle: @ui_protocol.Color::hex(0xE2E8F0U),
    border_strong: @ui_protocol.Color::hex(0x94A3B8U),
    border_focus: @ui_protocol.Color::hex(0x4F46E5U),
    text_primary: @ui_protocol.Color::hex(0x0F172AU),
    text_secondary: @ui_protocol.Color::hex(0x334155U),
    text_muted: @ui_protocol.Color::hex(0x475569U),
    text_on_accent: @ui_protocol.Color::hex(0xFFFFFFU),
    accent_primary: @ui_protocol.Color::hex(0x4F46E5U),
    accent_hover: @ui_protocol.Color::hex(0x4338CAU),
    accent_pressed: @ui_protocol.Color::hex(0x3730A3U),
    accent_suppl: @ui_protocol.Color::hex(0x6366F1U),
    info: @ui_protocol.Color::hex(0x1D6FD8U),
    info_hover: @ui_protocol.Color::hex(0x2B7FE8U),
    info_pressed: @ui_protocol.Color::hex(0x175BB3U),
    info_suppl: @ui_protocol.Color::hex(0x3B82F6U),
    success: @ui_protocol.Color::hex(0x047857U),
    success_hover: @ui_protocol.Color::hex(0x059669U),
    success_pressed: @ui_protocol.Color::hex(0x065F46U),
    success_suppl: @ui_protocol.Color::hex(0x10B981U),
    warning: @ui_protocol.Color::hex(0xB45309U),
    warning_hover: @ui_protocol.Color::hex(0xD97706U),
    warning_pressed: @ui_protocol.Color::hex(0x92400EU),
    warning_suppl: @ui_protocol.Color::hex(0xF59E0BU),
    danger: @ui_protocol.Color::hex(0xDC2626U),
    danger_hover: @ui_protocol.Color::hex(0xEF4444U),
    danger_pressed: @ui_protocol.Color::hex(0xB91C1CU),
    danger_suppl: @ui_protocol.Color::hex(0xF87171U),
    radius_sm: 6.0,
    radius_md: 8.0,
    radius_lg: 12.0,
    space_xs: 4.0,
    space_sm: 8.0,
    space_md: 12.0,
    space_lg: 16.0,
    space_xl: 24.0,
    font_xs: 11.0,
    font_sm: 13.0,
    font_md: 14.0,
    font_lg: 18.0,
    font_xl: 24.0,
    height_tiny: 22.0,
    height_sm: 28.0,
    height_md: 34.0,
    height_lg: 40.0,
    focus_ring_blur: 4.0,
    focus_ring_spread: 2.0,
    focus_ring_alpha: 0.25,
    motion_fast_ms: 150.0,
    motion_normal_ms: 220.0,
    motion_slow_ms: 300.0,
  }
}

///|
/// Built-in high-contrast Dark theme token palette (WCAG AA contrast compliant
/// on both surface backgrounds and `text_on_accent`).
pub fn ThemeTokens::dark() -> ThemeTokens {
  {
    mode: Dark,
    bg_canvas: @ui_protocol.Color::hex(0x0B1120U),
    bg_surface: @ui_protocol.Color::hex(0x111827U),
    bg_surface_elevated: @ui_protocol.Color::hex(0x1E293BU),
    bg_surface_secondary: @ui_protocol.Color::hex(0x2B374BU),
    bg_backdrop: @ui_protocol.Color::rgba(2, 6, 23, 0.72),
    border: @ui_protocol.Color::hex(0x334155U),
    border_subtle: @ui_protocol.Color::hex(0x1E293BU),
    border_strong: @ui_protocol.Color::hex(0x475569U),
    border_focus: @ui_protocol.Color::hex(0x818CF8U),
    text_primary: @ui_protocol.Color::hex(0xF8FAFCU),
    text_secondary: @ui_protocol.Color::hex(0xCBD5E1U),
    text_muted: @ui_protocol.Color::hex(0x94A3B8U),
    text_on_accent: @ui_protocol.Color::hex(0x0B1120U),
    accent_primary: @ui_protocol.Color::hex(0x818CF8U),
    accent_hover: @ui_protocol.Color::hex(0xA5B4FCU),
    accent_pressed: @ui_protocol.Color::hex(0x6366F1U),
    accent_suppl: @ui_protocol.Color::hex(0x6366F1U),
    info: @ui_protocol.Color::hex(0x60A5FAU),
    info_hover: @ui_protocol.Color::hex(0x93C5FDU),
    info_pressed: @ui_protocol.Color::hex(0x3B82F6U),
    info_suppl: @ui_protocol.Color::hex(0x3B82F6U),
    success: @ui_protocol.Color::hex(0x34D399U),
    success_hover: @ui_protocol.Color::hex(0x6EE7B7U),
    success_pressed: @ui_protocol.Color::hex(0x10B981U),
    success_suppl: @ui_protocol.Color::hex(0x10B981U),
    warning: @ui_protocol.Color::hex(0xFBBF24U),
    warning_hover: @ui_protocol.Color::hex(0xFCD34DU),
    warning_pressed: @ui_protocol.Color::hex(0xF59E0BU),
    warning_suppl: @ui_protocol.Color::hex(0xF59E0BU),
    danger: @ui_protocol.Color::hex(0xF87171U),
    danger_hover: @ui_protocol.Color::hex(0xFCA5A5U),
    danger_pressed: @ui_protocol.Color::hex(0xEF4444U),
    danger_suppl: @ui_protocol.Color::hex(0xEF4444U),
    radius_sm: 6.0,
    radius_md: 8.0,
    radius_lg: 12.0,
    space_xs: 4.0,
    space_sm: 8.0,
    space_md: 12.0,
    space_lg: 16.0,
    space_xl: 24.0,
    font_xs: 11.0,
    font_sm: 13.0,
    font_md: 14.0,
    font_lg: 18.0,
    font_xl: 24.0,
    height_tiny: 22.0,
    height_sm: 28.0,
    height_md: 34.0,
    height_lg: 40.0,
    focus_ring_blur: 4.0,
    focus_ring_spread: 2.0,
    focus_ring_alpha: 0.25,
    motion_fast_ms: 150.0,
    motion_normal_ms: 220.0,
    motion_slow_ms: 300.0,
  }
}

///|
/// Unified keyboard focus ring shadow driven by `ThemeTokens` (`focus_ring_blur`,
/// `focus_ring_spread`, `focus_ring_alpha`). Always returns a concrete `BoxShadow`
/// (transparent when inactive) so 120Hz render-thread shadow transitions interpolate smoothly.
pub fn ThemeTokens::focus_ring_shadow(
  self : ThemeTokens,
  active : Bool,
  color? : @ui_protocol.Color,
) -> @ui_protocol.BoxShadow {
  if active {
    let base = match color {
      Some(c) => c
      None => self.border_focus
    }
    @ui_protocol.BoxShadow::new(
      offset_x=0.0,
      offset_y=0.0,
      blur=self.focus_ring_blur,
      spread=self.focus_ring_spread,
      color=@ui_protocol.Color::rgba(
        base.r.to_int(),
        base.g.to_int(),
        base.b.to_int(),
        self.focus_ring_alpha.to_double(),
      ),
    )
  } else {
    @ui_protocol.BoxShadow::new(
      offset_x=0.0,
      offset_y=0.0,
      blur=0.0,
      spread=0.0,
      color=@ui_protocol.Color::rgba(0, 0, 0, 0.0),
    )
  }
}

///|
let theme_ctx : @ui_reactive.Context[@ui_reactive.Signal[ThemeTokens]?] = @ui_reactive.create_context(
  None,
)

///|
/// Provide a reactive `Signal[ThemeTokens]` to all descendants in `render`.
/// Switching the signal updates bound widget colors in place via O(delta) paint-only mutations.
pub fn provide_theme(
  theme : @ui_reactive.Signal[ThemeTokens],
  render : () -> Node,
) -> Node {
  @ui_reactive.provide(theme_ctx, Some(theme), render)
}

///|
/// Access the active reactive theme signal if wrapped by `provide_theme`, or `None`.
pub fn use_theme_signal() -> @ui_reactive.Signal[ThemeTokens]? {
  @ui_reactive.use_context(theme_ctx)
}

///|
/// Access the underlying reactive theme `Context` (for extension packages re-entering effects).
pub fn theme_context() -> @ui_reactive.Context[
  @ui_reactive.Signal[ThemeTokens]?,
] {
  theme_ctx
}

///|
/// Read the active `ThemeTokens` reactively (subscribes the enclosing `Effect` / `Memo`
/// to theme changes when inside `provide_theme`).
pub fn use_theme() -> ThemeTokens {
  match @ui_reactive.use_context(theme_ctx) {
    Some(sig) => sig.get()
    None => ThemeTokens::light()
  }
}

///|
/// Read the active `ThemeTokens` without creating a reactive dependency (safe in static view bodies).
pub fn use_theme_peek() -> ThemeTokens {
  match @ui_reactive.use_context(theme_ctx) {
    Some(sig) => sig.peek()
    None => ThemeTokens::light()
  }
}

///|
/// Bind a fine-grained reactive paint-only `VisualStyle` computation onto an existing `Node`.
/// Only re-emits `SetVisualStyle` when the computed style actually changes (0 relayouts).
pub fn bind_visual_style(
  node : Node,
  compute : () -> @ui_protocol.VisualStyle,
) -> Unit {
  let last : Ref[@ui_protocol.VisualStyle?] = Ref(None)
  if @ui_reactive.has_active_scope() {
    let _ = @ui_reactive.use_effect(fn() {
      let style = compute()
      if last.val != Some(style) {
        last.val = Some(style)
        @ui_protocol.emit_set_visual(node.id, style)
      }
    })
  } else {
    let captured_ctx = @ui_reactive.capture_context_snapshot()
    let _ = @ui_reactive.use_effect(fn() {
      let style = @ui_reactive.with_context_snapshot(captured_ctx, compute)
      if last.val != Some(style) {
        last.val = Some(style)
        @ui_protocol.emit_set_visual(node.id, style)
      }
    })
  }
}

///|
/// Bind a fine-grained reactive `TextStyle` computation onto an existing text `Node`.
/// Only re-emits `SetTextStyle` when the computed style actually changes.
pub fn bind_text_style(
  node : Node,
  compute : () -> @ui_protocol.TextStyle,
) -> Unit {
  let last : Ref[@ui_protocol.TextStyle?] = Ref(None)
  if @ui_reactive.has_active_scope() {
    let _ = @ui_reactive.use_effect(fn() {
      let style = compute()
      if last.val != Some(style) {
        last.val = Some(style)
        @ui_protocol.emit_set_text_style(node.id, style)
      }
    })
  } else {
    let captured_ctx = @ui_reactive.capture_context_snapshot()
    let _ = @ui_reactive.use_effect(fn() {
      let style = @ui_reactive.with_context_snapshot(captured_ctx, compute)
      if last.val != Some(style) {
        last.val = Some(style)
        @ui_protocol.emit_set_text_style(node.id, style)
      }
    })
  }
}

///|
/// Bind a fine-grained reactive `LayoutStyle` delta onto an existing `Node`.
pub fn bind_layout_style(
  node : Node,
  compute : () -> @ui_protocol.LayoutStyle,
) -> Unit {
  let last : Ref[@ui_protocol.LayoutStyle?] = Ref(None)
  if @ui_reactive.has_active_scope() {
    let _ = @ui_reactive.use_effect(fn() {
      let style = compute()
      if last.val != Some(style) {
        last.val = Some(style)
        @ui_protocol.emit_set_layout(node.id, style)
      }
    })
  } else {
    let captured_ctx = @ui_reactive.capture_context_snapshot()
    let _ = @ui_reactive.use_effect(fn() {
      let style = @ui_reactive.with_context_snapshot(captured_ctx, compute)
      if last.val != Some(style) {
        last.val = Some(style)
        @ui_protocol.emit_set_layout(node.id, style)
      }
    })
  }
}

///|
/// Naive UI / Material standard ease-in-out curve `cubic-bezier(0.4, 0, 0.2, 1)`.
pub fn easing_standard() -> @ui_protocol.Easing {
  @ui_protocol.Easing::CubicBezier(0.4, 0.0, 0.2, 1.0)
}

///|
/// Naive UI / Material decelerate curve `cubic-bezier(0, 0, 0.2, 1)`.
pub fn easing_decelerate() -> @ui_protocol.Easing {
  @ui_protocol.Easing::CubicBezier(0.0, 0.0, 0.2, 1.0)
}

///|
/// Naive UI / Material accelerate curve `cubic-bezier(0.4, 0, 1, 1)`.
pub fn easing_accelerate() -> @ui_protocol.Easing {
  @ui_protocol.Easing::CubicBezier(0.4, 0.0, 1.0, 1.0)
}

///|
/// Default smooth paint-only transition curve for Light/Dark theme cross-fades (120Hz render thread).
pub fn theme_transition() -> @ui_protocol.Transition {
  @ui_protocol.Transition::Tween(duration_ms=220.0, easing=easing_decelerate())
}

///|
/// Naive UI `fade-in-scale-up` (200ms decelerate) for popovers, menus, color pickers, and badges.
pub fn motion_fade_in_scale_up() -> @ui_protocol.Transition {
  @ui_protocol.Transition::Tween(duration_ms=200.0, easing=easing_decelerate())
}

///|
/// Naive UI `fade-in-height-expand` / `fade-in-width-expand` (300ms standard) for
/// collapsible sidebars, tree branches, and alert dismissal.
pub fn motion_height_expand() -> @ui_protocol.Transition {
  @ui_protocol.Transition::Tween(duration_ms=300.0, easing=easing_standard())
}

///|
/// Naive UI `fade-down` (260ms decelerate) for dropdowns, result views, empty states, and timelines.
pub fn motion_fade_down() -> @ui_protocol.Transition {
  @ui_protocol.Transition::Tween(duration_ms=260.0, easing=easing_decelerate())
}

///|
/// Naive UI `icon-switch` (240ms standard) for chevron rotation, step indicators, and toggles.
pub fn motion_icon_switch() -> @ui_protocol.Transition {
  @ui_protocol.Transition::Tween(duration_ms=240.0, easing=easing_standard())
}

///|
/// Naive UI universal 300ms surface/border/color transition.
pub fn motion_color_transition() -> @ui_protocol.Transition {
  @ui_protocol.Transition::Tween(duration_ms=300.0, easing=easing_standard())
}

///|
/// Crisp spring micro-interaction preset (220ms, light bounce) for active pills, swatches, and OTP cells.
pub fn motion_spring_pop() -> @ui_protocol.Transition {
  @ui_protocol.Transition::spring_duration(duration_s=0.22, bounce=0.18)
}

///|
/// Schedule a zero-JS-callback render-thread enter animation on a freshly mounted `Node`
/// from `(from_opacity, from_tx, from_ty)` to `(1.0, 0.0, 0.0)` with optional stagger `delay_ms`.
/// Pass `from_opacity=-1.0` to keep opacity unchanged.
pub fn animate_enter(
  node : Node,
  from_opacity~ : Float = 0.0,
  from_tx~ : Float = 0.0,
  from_ty~ : Float = 0.0,
  from_sx~ : Float = 1.0,
  from_sy~ : Float = 1.0,
  delay_ms~ : Float = 0.0,
  transition~ : @ui_protocol.Transition = @ui_protocol.Transition::spring_duration(
    duration_s=0.20,
    bounce=0.10,
  ),
) -> Unit {
  let has_opacity = from_opacity >= (0.0 : Float)
  let has_xform = from_tx != (0.0 : Float) ||
    from_ty != (0.0 : Float) ||
    from_sx != (1.0 : Float) ||
    from_sy != (1.0 : Float)
  // 1) Set starting visual/transform instantly before attaching transition curve.
  @ui_protocol.emit_set_transition(
    node.id,
    0U,
    @ui_protocol.Transition::Instant,
  )
  if has_opacity {
    @ui_protocol.emit_set_visual(node.id, {
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some(from_opacity),
      transition_delay_ms: Some(delay_ms),
    })
  } else if delay_ms > (0.0 : Float) {
    @ui_protocol.emit_set_visual(node.id, {
      ..@ui_protocol.VisualStyle::empty(),
      transition_delay_ms: Some(delay_ms),
    })
  }
  if has_xform {
    @ui_protocol.emit_set_transform(
      node.id,
      @ui_protocol.Transform2D::translate_scale(
        from_tx, from_ty, from_sx, from_sy,
      ),
    )
  }
  // 2) Attach transition curve and immediately target settled rest state.
  @ui_protocol.emit_set_transition(node.id, 0xFFFFU, transition)
  if has_opacity {
    @ui_protocol.emit_set_visual(node.id, {
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some((1.0 : Float)),
      transition_delay_ms: Some(delay_ms),
    })
  }
  if has_xform {
    @ui_protocol.emit_set_transform_with_velocity(
      node.id,
      @ui_protocol.Transform2D::identity(),
      delay_ms~,
    )
  }
}

///|
/// Launch a 120Hz analytic spring transform targeting `(to_tx, to_ty)` with explicit initial
/// gesture velocity `(vx, vy)` in `px/s` (iOS/macOS inertia handoff).
pub fn fling_spring(
  node : Node,
  to_tx~ : Float = 0.0,
  to_ty~ : Float = 0.0,
  vx~ : Float = 0.0,
  vy~ : Float = 0.0,
  delay_ms~ : Float = 0.0,
  transition~ : @ui_protocol.Transition = @ui_protocol.Transition::spring_duration(
    duration_s=0.35,
    bounce=0.16,
  ),
) -> Unit {
  @ui_protocol.emit_set_transition(node.id, 0xFFFFU, transition)
  @ui_protocol.emit_set_transform_with_velocity(
    node.id,
    @ui_protocol.Transform2D::translate(to_tx, to_ty),
    vx~,
    vy~,
    delay_ms~,
  )
}

///|
/// Bind a fine-grained reactive `Transform2D` onto an existing `Node` (ideal for 120Hz spring slides).
pub fn bind_transform(
  node : Node,
  compute : () -> @ui_protocol.Transform2D,
) -> Unit {
  let last : Ref[@ui_protocol.Transform2D?] = Ref(None)
  if @ui_reactive.has_active_scope() {
    let _ = @ui_reactive.use_effect(fn() {
      let tr = compute()
      if last.val != Some(tr) {
        last.val = Some(tr)
        @ui_protocol.emit_set_transform(node.id, tr)
      }
    })
  } else {
    let captured_ctx = @ui_reactive.capture_context_snapshot()
    let _ = @ui_reactive.use_effect(fn() {
      let tr = @ui_reactive.with_context_snapshot(captured_ctx, compute)
      if last.val != Some(tr) {
        last.val = Some(tr)
        @ui_protocol.emit_set_transform(node.id, tr)
      }
    })
  }
}
