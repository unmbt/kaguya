///|
/// Phase 21C: Independent `tag`, corner `badge_overlay`, and `spin_box`/`spin_overlay`
/// loading container aligned with Naive UI `NTag`, `NBadge`, and `NSpin`.

///|
/// Semantic color variants for `tag`.
#derive(Eq, Debug)
pub(all) enum TagVariant {
  Default
  Primary
  Info
  Success
  Warning
  Danger
}

///|
fn tag_semantic_colors(
  variant : TagVariant,
  t : @ui_dsl.ThemeTokens,
  is_checked : Bool,
) -> (@ui_protocol.Color, @ui_protocol.Color, @ui_protocol.Color) {
  let base = match variant {
    Default => t.text_secondary
    Primary => t.accent_primary
    Info => t.info
    Success => t.success
    Warning => t.warning
    Danger => t.danger
  }
  if is_checked {
    let solid = match variant {
      Default => t.accent_primary
      _ => base
    }
    (solid, t.text_on_accent, solid)
  } else {
    match variant {
      Default => (t.bg_surface_secondary, t.text_primary, t.border)
      _ =>
        (widget_color_alpha(base, 0.14), base, widget_color_alpha(base, 0.42))
    }
  }
}

///|
/// Naive UI-inspired semantic `tag` with tinted background & border, 4 `ControlSize` tiers,
/// `closable`, `checkable`, `round`, `bordered`, `disabled`, and optional leading `icon` slot.
pub fn tag(
  label : String,
  variant~ : TagVariant = TagVariant::Default,
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  closable~ : Bool = false,
  checkable~ : Bool = false,
  checked? : @ui_reactive.Signal[Bool],
  round~ : Bool = false,
  bordered~ : Bool = true,
  disabled~ : Bool = false,
  icon? : () -> @ui_dsl.Node,
  on_close? : () -> Unit,
  on_checked_change~ : (Bool) -> Unit = fn(_) {  },
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let checked_sig = match checked {
    Some(s) => s
    None => @ui_reactive.use_signal(false)
  }
  let (h, fs, px) : (Float, Float, Float) = match size {
    Tiny => (18.0, 11.0, 6.0)
    Small => (22.0, 12.0, 7.0)
    Medium => (28.0, 13.0, 9.0)
    Large => (34.0, 14.0, 11.0)
  }
  let rad = if round { (999.0 : Float) } else { t0.radius_sm }
  let is_chk_get = fn() { checkable && checked_sig.get() }
  let (bg0, fg0, bc0) = tag_semantic_colors(
    variant,
    t0,
    checkable && checked_sig.peek(),
  )
  let txt = @ui_dsl.text(
    label,
    size=fs,
    weight=@ui_protocol.FontWeight::Medium,
    color=fg0,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(txt, fn() {
    let t = @ui_dsl.use_theme()
    let (_, fg, _) = tag_semantic_colors(variant, t, is_chk_get())
    {
      font_size: fs,
      weight: @ui_protocol.FontWeight::Medium,
      color: fg,
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  let row_children : Array[@ui_dsl.Node] = []
  if icon is Some(render_icon) {
    row_children.push(render_icon())
  }
  row_children.push(txt)
  if closable && !disabled {
    let close_tid = match test_id {
      Some(tid) => Some("\{tid}-close")
      None => None
    }
    let close_glyph = @ui_dsl.text(
      "×",
      size=fs,
      weight=@ui_protocol.FontWeight::Bold,
      color=fg0,
      align=@ui_protocol.TextAlign::Center,
    )
    @ui_dsl.bind_text_style(close_glyph, fn() {
      let t = @ui_dsl.use_theme()
      let (_, fg, _) = tag_semantic_colors(variant, t, is_chk_get())
      {
        font_size: fs,
        weight: @ui_protocol.FontWeight::Bold,
        color: fg,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let close_btn = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(16.0),
        @ui_dsl.h(16.0),
        @ui_dsl.radius(999.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      ]),
      test_id?=close_tid,
      children=[close_glyph],
    )
    let _ = @ui_base.headless_button(close_btn, "Remove \{label}", on_press=fn() {
      if on_close is Some(cb) {
        cb()
      }
    })
    row_children.push(close_btn)
  }
  let node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.h(h),
      @ui_dsl.pad_xy(px, 0.0),
      @ui_dsl.gap(5.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.cursor(
        if disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else if checkable {
          @ui_protocol.CursorIcon::Pointer
        } else {
          @ui_protocol.CursorIcon::Default
        },
      ),
    ]),
    bg=bg0,
    radius=rad,
    border_width=if bordered { (1.0 : Float) } else { (0.0 : Float) },
    border_color=bc0,
    opacity?=if disabled { Some((0.5 : Float)) } else { None },
    animate=@ui_dsl.theme_transition(),
    test_id?,
    children=row_children,
  )
  @ui_dsl.bind_visual_style(node, fn() {
    let t = @ui_dsl.use_theme()
    let (bg, _, bc) = tag_semantic_colors(variant, t, is_chk_get())
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(bg),
      radius: Some(if round { (999.0 : Float) } else { t.radius_sm }),
      border_width: Some(if bordered { (1.0 : Float) } else { (0.0 : Float) }),
      border_color: Some(bc),
      opacity: Some(if disabled { (0.5 : Float) } else { (1.0 : Float) }),
    }
  })
  if checkable && !disabled {
    let tag_focused = @ui_reactive.use_signal(false)
    let _ = @ui_reactive.use_effect(fn() {
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if is_chk_get() {
        bits = bits | @ui_protocol.A11Y_STATE_CHECKED
      }
      @ui_protocol.emit_set_semantics(node.id(), {
        role: Some(@ui_protocol.A11yRole::CheckBox),
        label: Some(label),
        value: Some(if is_chk_get() { "true" } else { "false" }),
        description: None,
        state_bits: Some(bits),
      })
    })
    @ui_dsl.bind_visual_style(node, fn() {
      let t = @ui_dsl.use_theme()
      let (bg, _, bc) = tag_semantic_colors(variant, t, is_chk_get())
      let is_foc = tag_focused.get()
      {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: Some(bg),
        radius: Some(if round { (999.0 : Float) } else { t.radius_sm }),
        border_width: Some(if bordered { (1.0 : Float) } else { (0.0 : Float) }),
        border_color: Some(if is_foc { t.border_focus } else { bc }),
        shadow: Some(t.focus_ring_shadow(is_foc)),
        opacity: Some((1.0 : Float)),
      }
    })
    let toggle_chk = fn() {
      let next = !checked_sig.peek()
      checked_sig.set(next)
      on_checked_change(next)
    }
    let hid = @ui_protocol.register_handler(fn(ev) {
      match ev {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          toggle_chk()
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_SPACE ||
          key_code == @ui_protocol.KEY_ENTER => toggle_chk()
        @ui_protocol.EventFrame::Focus(focused=is_foc) =>
          tag_focused.set(is_foc)
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(node.id(), @ui_protocol.EventKind::Click, hid)
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::KeyDown,
      hid,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::FocusChange,
      hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  }
  node
}

///|
/// Naive UI-inspired corner notification `badge_overlay` wrapping any child `Node`
/// with a top-right superscript count (`max=99` -> `"99+"`), status `dot`, `show_zero`,
/// custom `offset_x`/`offset_y`, and 120Hz render-thread `processing` breathing pulse.
pub fn badge_overlay(
  children : @ui_dsl.Node,
  count~ : () -> Int32 = fn() { 0 },
  max~ : Int32 = 99,
  dot~ : Bool = false,
  show_zero~ : Bool = false,
  processing~ : Bool = false,
  variant~ : BadgeVariant = BadgeVariant::Danger,
  offset_x~ : Float = 0.0,
  offset_y~ : Float = 0.0,
  value_text? : () -> String,
  test_id? : String,
) -> @ui_dsl.Node {
  let resolve_bg = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match variant {
      Neutral => t.text_muted
      Accent => t.accent_primary
      Info => t.info
      Success => t.success
      Warning => t.warning
      Danger => t.danger
    }
  }
  let is_visible = fn() -> Bool {
    if dot {
      true
    } else {
      match value_text {
        Some(f) => f().length() > 0
        None => {
          let n = count()
          n > 0 || show_zero
        }
      }
    }
  }
  let sup_tid = match test_id {
    Some(tid) => Some("\{tid}-sup")
    None => None
  }
  let sup_layer = @ui_dsl.show(is_visible, fn() {
    let t0 = @ui_dsl.use_theme_peek()
    let bg0 = resolve_bg(t0)
    let sup_node = if dot {
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
          @ui_dsl.top((-4.0 : Float) + offset_y),
          @ui_dsl.right((-4.0 : Float) - offset_x),
          @ui_dsl.w(9.0),
          @ui_dsl.h(9.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.pointer_events_none(),
          @ui_dsl.bg_dyn(fn() { resolve_bg(@ui_dsl.use_theme()) }),
          @ui_dsl.border_dyn(fn() {
            ((1.5 : Float), @ui_dsl.use_theme().bg_surface)
          }),
        ]),
        test_id?=sup_tid,
        children=[],
      )
    } else {
      let lbl = @ui_dsl.text_dyn(
        fn() {
          match value_text {
            Some(f) => f()
            None => {
              let n = count()
              if max > 0 && n > max {
                "\{max}+"
              } else {
                "\{n}"
              }
            }
          }
        },
        size=10.5,
        weight=@ui_protocol.FontWeight::Bold,
        color=t0.text_on_accent,
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(lbl, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 10.5,
          weight: @ui_protocol.FontWeight::Bold,
          color: t.text_on_accent,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
          @ui_dsl.top((-8.0 : Float) + offset_y),
          @ui_dsl.right((-8.0 : Float) - offset_x),
          @ui_dsl.min_width(@ui_protocol.Size::Px(18.0)),
          @ui_dsl.h(18.0),
          @ui_dsl.pad_xy(5.0, 0.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.pointer_events_none(),
          @ui_dsl.bg_dyn(fn() { resolve_bg(@ui_dsl.use_theme()) }),
          @ui_dsl.border_dyn(fn() {
            ((1.5 : Float), @ui_dsl.use_theme().bg_surface)
          }),
        ]),
        bg=bg0,
        test_id?=sup_tid,
        children=[lbl],
      )
    }
    if processing {
      let expanded : Ref[Bool] = Ref(false)
      let elapsed : Ref[Double] = Ref(0.0)
      let pulse_tr = @ui_protocol.Transition::Tween(
        duration_ms=700.0,
        easing=@ui_dsl.easing_standard(),
      )
      @ui_protocol.emit_set_transition(sup_node.id(), 0xFFFFU, pulse_tr)
      @ui_protocol.begin_frame_timer()
      @ui_reactive.on_cleanup(fn() { @ui_protocol.end_frame_timer() })
      @ui_dsl.on_frame_step(fn(dt_ms) {
        if dt_ms <= 0.0 {
          return
        }
        elapsed.val = elapsed.val + dt_ms
        if elapsed.val >= 700.0 {
          elapsed.val = elapsed.val - (elapsed.val / 700.0).floor() * 700.0
          expanded.val = !expanded.val
          let t = @ui_dsl.use_theme_peek()
          let c = resolve_bg(t)
          @ui_protocol.emit_set_visual(sup_node.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            shadow: Some(
              @ui_protocol.BoxShadow::new(
                offset_x=0.0,
                offset_y=0.0,
                blur=if expanded.val { (6.0 : Float) } else { (0.0 : Float) },
                spread=if expanded.val { (4.0 : Float) } else { (0.0 : Float) },
                color=widget_color_alpha(
                  c,
                  if expanded.val {
                    0.0
                  } else {
                    0.55
                  },
                ),
              ),
            ),
          })
        }
      })
    }
    sup_node
  })
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Relative),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    test_id?,
    children=[children, sup_layer],
  )
}

///|
/// Naive UI-inspired `spin_box` (`NSpin` container mode): wraps any content subtree with
/// a translucent loading overlay, centered rotating spinner, optional description label,
/// and anti-flicker `delay_ms` (fast loads completing within `delay_ms` never flash).
pub fn spin_box(
  loading : () -> Bool,
  children : @ui_dsl.Node,
  size~ : SpinnerSize = SpinnerSize::Md,
  description~ : String = "",
  delay_ms~ : Float = 0.0,
  test_id? : String,
) -> @ui_dsl.Node {
  let shown = @ui_reactive.use_signal(
    if delay_ms <= (0.0 : Float) {
      @ui_reactive.untracked(loading)
    } else {
      false
    },
  )
  let elapsed : Ref[Double] = Ref(0.0)
  let waiting : Ref[Bool] = Ref(false)
  let timer_on : Ref[Bool] = Ref(false)
  let stop_delay = fn() {
    waiting.val = false
    elapsed.val = 0.0
    if timer_on.val {
      timer_on.val = false
      @ui_protocol.end_frame_timer()
    }
  }
  let _ = @ui_reactive.use_effect(fn() {
    let is_load = loading()
    if !is_load {
      stop_delay()
      shown.set(false)
    } else if delay_ms <= (0.0 : Float) {
      stop_delay()
      shown.set(true)
    } else if !shown.peek() && !waiting.val {
      waiting.val = true
      elapsed.val = 0.0
      if !timer_on.val {
        timer_on.val = true
        @ui_protocol.begin_frame_timer()
      }
    }
  })
  if delay_ms > (0.0 : Float) {
    @ui_dsl.on_frame_step(fn(dt_ms) {
      if !waiting.val || dt_ms <= 0.0 {
        return
      }
      elapsed.val = elapsed.val + dt_ms
      if elapsed.val >= delay_ms.to_double() {
        stop_delay()
        if @ui_reactive.untracked(loading) {
          shown.set(true)
        }
      }
    })
  }
  @ui_reactive.on_cleanup(fn() { stop_delay() })

  let overlay_tid = match test_id {
    Some(tid) => Some("\{tid}-mask")
    None => None
  }
  let mask_layer = @ui_dsl.show(
    fn() { shown.get() },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=140.0,
      easing=@ui_dsl.easing_standard(),
    ),
    exit_opacity=0.0,
    fn() {
      let inner : Array[@ui_dsl.Node] = [spinner(size~)]
      if !description.is_empty() {
        let desc = @ui_dsl.text(
          description,
          size=13.0,
          weight=@ui_protocol.FontWeight::Medium,
          color=@ui_dsl.use_theme_peek().accent_primary,
          align=@ui_protocol.TextAlign::Center,
        )
        @ui_dsl.bind_text_style(desc, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 13.0,
            weight: @ui_protocol.FontWeight::Medium,
            color: t.accent_primary,
            align: @ui_protocol.TextAlign::Center,
            monospace: false,
          }
        })
        inner.push(desc)
      }
      let mask = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
          @ui_dsl.top(0.0),
          @ui_dsl.right(0.0),
          @ui_dsl.bottom(0.0),
          @ui_dsl.left(0.0),
          @ui_dsl.z_index(10),
          @ui_dsl.gap(8.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.bg_dyn(fn() {
            widget_color_alpha(@ui_dsl.use_theme().bg_surface, 0.72)
          }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id?=overlay_tid,
        children=inner,
      )
      @ui_dsl.animate_enter(
        mask,
        from_opacity=0.0,
        transition=@ui_dsl.motion_fade_in_scale_up(),
      )
      mask
    },
  )

  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Relative),
      @ui_dsl.w_fill(),
    ]),
    test_id?,
    children=[children, mask_layer],
  )
}

///|
/// Alias for `spin_box` (`spin_overlay`) matching Naive UI container loading terminology.
pub fn spin_overlay(
  loading : () -> Bool,
  children : @ui_dsl.Node,
  size~ : SpinnerSize = SpinnerSize::Md,
  description~ : String = "",
  delay_ms~ : Float = 0.0,
  test_id? : String,
) -> @ui_dsl.Node {
  spin_box(loading, children, size~, description~, delay_ms~, test_id?)
}
