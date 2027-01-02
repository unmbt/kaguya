///|
/// Visual hierarchy variants for standard button widgets (Naive UI semantic matrix).
#derive(Eq, Debug)
pub(all) enum ButtonVariant {
  Primary
  Secondary
  Ghost
  Danger
  Info
  Success
  Warning
}

///|
fn widget_color_alpha(
  c : @ui_protocol.Color,
  alpha : Double,
) -> @ui_protocol.Color {
  @ui_protocol.Color::rgba(c.r.to_int(), c.g.to_int(), c.b.to_int(), alpha)
}

///|
/// Attach a 120Hz render-thread radial click-ripple overlay to `node` (enabling `clip_overflow`).
/// Returns a trigger callback `(local_x, local_y) -> Unit` that drives the expanding ripple
/// purely on the render thread with zero timers and zero reactive signal mutations.
pub fn attach_click_ripple(
  node : @ui_dsl.Node,
  color_fn~ : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color = fn(t) {
    @ui_protocol.Color::rgba(
      t.text_on_accent.r.to_int(),
      t.text_on_accent.g.to_int(),
      t.text_on_accent.b.to_int(),
      0.36,
    )
  },
) -> (Float, Float) -> Unit {
  @ui_protocol.emit_set_visual(node.id(), {
    ..@ui_protocol.VisualStyle::empty(),
    clip_overflow: Some(true),
  })
  let t0 = @ui_dsl.use_theme_peek()
  let ripple_id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(ripple_id, @ui_protocol.NodeKind::Box)
  @ui_protocol.emit_set_layout(ripple_id, {
    ..@ui_protocol.LayoutStyle::empty(),
    position: Some(@ui_protocol.PositionMode::Absolute),
    left: Some((0.0 : Float)),
    top: Some((0.0 : Float)),
    width: Some(@ui_protocol.Size::Px(40.0)),
    height: Some(@ui_protocol.Size::Px(40.0)),
  })
  @ui_protocol.emit_set_visual(ripple_id, {
    ..@ui_protocol.VisualStyle::empty(),
    bg_color: Some(color_fn(t0)),
    radius: Some((999.0 : Float)),
    opacity: Some((0.0 : Float)),
    pointer_events_none: Some(true),
  })
  @ui_protocol.emit_set_transform(
    ripple_id,
    @ui_protocol.Transform2D::scale(0.25, 0.25),
  )
  @ui_protocol.emit_insert_child(node.id(), ripple_id)
  let ripple = @ui_dsl.node_from_id(ripple_id)
  if @ui_dsl.use_theme_signal() is Some(_) {
    @ui_dsl.bind_visual_style(ripple, fn() {
      let t = @ui_dsl.use_theme()
      { ..@ui_protocol.VisualStyle::empty(), bg_color: Some(color_fn(t)), }
    })
  }
  fn(local_x : Float, local_y : Float) -> Unit {
    @ui_protocol.emit_set_transition(
      ripple_id,
      0xFFFFU,
      @ui_protocol.Transition::Instant,
    )
    @ui_protocol.emit_set_layout(ripple_id, {
      ..@ui_protocol.LayoutStyle::empty(),
      left: Some(local_x - (20.0 : Float)),
      top: Some(local_y - (20.0 : Float)),
    })
    @ui_protocol.emit_set_visual(ripple_id, {
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some((1.0 : Float)),
    })
    @ui_protocol.emit_set_transform(
      ripple_id,
      @ui_protocol.Transform2D::scale(0.25, 0.25),
    )
    @ui_protocol.emit_set_transition(
      ripple_id,
      0xFFFFU,
      @ui_protocol.Transition::Tween(
        duration_ms=440.0,
        easing=@ui_protocol.Easing::EaseOut,
      ),
    )
    @ui_protocol.emit_set_visual(ripple_id, {
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some((0.0 : Float)),
    })
    @ui_protocol.emit_set_transform(
      ripple_id,
      @ui_protocol.Transform2D::scale(3.6, 3.6),
    )
  }
}

///|
/// Standard clickable button widget emitting a styled container, 120Hz tactile feedback
/// (Naive UI outward border wave for `Primary`/`Danger`; internal radial water ripple for
/// `Secondary`/`Ghost`), smooth hover transitions, reactive `disabled_when`, and accessible
/// click/keyboard handler.
/// Pass `destructive=true` for irreversible actions so Agent automation enforces

///|
let joined_radius_overrides : Map[@ui_protocol.NodeId, Float] = Map([])

///|
fn register_joined_radius(
  node_id : @ui_protocol.NodeId,
  radius : Float,
) -> Unit {
  joined_radius_overrides[node_id] = radius
  @ui_reactive.on_cleanup(fn() { joined_radius_overrides.remove(node_id) })
}

///|
fn resolve_joined_radius(
  node_id : @ui_protocol.NodeId,
  fallback : Float,
) -> Float {
  match joined_radius_overrides.get(node_id) {
    Some(r) => r
    None => fallback
  }
}

///|
/// Rasterize an anti-aliased rounded-rectangle dashed border (`1px` stroke, seamless
/// periodic dashes curving smoothly around corners, pills, and circles) into an RGBA buffer.
fn render_dashed_rounded_rect_rgba(
  logical_w : Float,
  logical_h : Float,
  radius : Float,
  color : @ui_protocol.Color,
) -> (Int32, Int32, Bytes) {
  let w_d = logical_w.to_double()
  let h_d = logical_h.to_double()
  let max_dim = if w_d > h_d { w_d } else { h_d }
  let scale : Int32 = if max_dim <= 420.0 { 2 } else { 1 }
  let scale_d = scale.to_double()
  let raw_pw = (w_d * scale_d + 0.5).to_int()
  let raw_ph = (h_d * scale_d + 0.5).to_int()
  let pw = if raw_pw < 2 { 2 } else if raw_pw > 1024 { 1024 } else { raw_pw }
  let ph = if raw_ph < 2 { 2 } else if raw_ph > 512 { 512 } else { raw_ph }
  let buf : Array[Byte] = Array::make(pw * ph * 4, b'\x00')
  let inset = 0.55
  let hx = if w_d * 0.5 - inset > 0.0 { w_d * 0.5 - inset } else { 0.0 }
  let hy = if h_d * 0.5 - inset > 0.0 { h_d * 0.5 - inset } else { 0.0 }
  let min_h = if hx < hy { hx } else { hy }
  let r_raw = radius.to_double() - inset
  let r = if r_raw < 0.0 { 0.0 } else if r_raw > min_h { min_h } else { r_raw }
  let bx = hx - r
  let by = hy - r
  let cx = w_d * 0.5
  let cy = h_d * 0.5
  let half_pi = 1.5707963267948966
  let l_top = 2.0 * bx
  let l_arc = half_pi * r
  let l_right = 2.0 * by
  let l_bot = 2.0 * bx
  let l_left = 2.0 * by
  let perimeter = l_top + l_right + l_bot + l_left + 4.0 * l_arc
  if perimeter <= 1.0 {
    return (pw, ph, Bytes::from_array(buf))
  }
  let target_period = 6.0
  let n_raw = (perimeter / target_period + 0.5).to_int()
  let n_dashes = if n_raw < 4 { 4 } else { n_raw }
  let period = perimeter / n_dashes.to_double()
  let dash_len = period * 0.54
  let stroke_half = 0.55
  let aa = 0.45
  let max_dist = stroke_half + aa
  let dash_aa = 0.45
  let cr = color.r
  let cg = color.g
  let cb = color.b
  let ca_base = color.a.to_int().to_double() / 255.0
  let inv_sx = w_d / pw.to_double()
  let inv_sy = h_d / ph.to_double()
  for py in 0..<ph {
    let ly = (py.to_double() + 0.5) * inv_sy
    let ry = ly - cy
    let ary = if ry < 0.0 { -ry } else { ry }
    let dy = ary - by
    let oy = if dy > 0.0 { dy } else { 0.0 }
    let oy2 = oy * oy
    for px in 0..<pw {
      let lx = (px.to_double() + 0.5) * inv_sx
      let rx = lx - cx
      let arx = if rx < 0.0 { -rx } else { rx }
      let dx = arx - bx
      let ox = if dx > 0.0 { dx } else { 0.0 }
      let inner = if dx > dy { dx } else { dy }
      let sdf = (ox * ox + oy2).sqrt() +
        (if inner < 0.0 { inner } else { 0.0 }) -
        r
      let ad = if sdf < 0.0 { -sdf } else { sdf }
      if ad >= max_dist {
        continue
      }
      let radial_raw = (max_dist - ad) / (2.0 * aa)
      let radial_a = if radial_raw > 1.0 { 1.0 } else { radial_raw }
      let s = if arx <= bx && ry <= 0.0 {
        rx + bx
      } else if rx > bx && ry < -by {
        l_top + r * @math.atan2(rx - bx, -(ry + by))
      } else if rx >= 0.0 && ary <= by {
        l_top + l_arc + (ry + by)
      } else if rx > bx && ry > by {
        l_top + l_arc + l_right + r * @math.atan2(ry - by, rx - bx)
      } else if arx <= bx && ry > 0.0 {
        l_top + 2.0 * l_arc + l_right + (bx - rx)
      } else if rx < -bx && ry > by {
        l_top +
        2.0 * l_arc +
        l_right +
        l_bot +
        r * @math.atan2(-(rx + bx), ry - by)
      } else if rx < 0.0 && ary <= by {
        l_top + 3.0 * l_arc + l_right + l_bot + (by - ry)
      } else {
        l_top +
        3.0 * l_arc +
        l_right +
        l_bot +
        l_left +
        r * @math.atan2(-(ry + by), -(rx + bx))
      }
      let s_pos = if s < 0.0 { s + perimeter } else { s }
      let k = (s_pos / period).to_int().to_double()
      let mut u = s_pos - k * period
      if u < 0.0 {
        u = u + period
      } else if u >= period {
        u = u - period
      }
      let dash_a = if u < dash_len {
        let edge_in = if u < dash_aa { u / dash_aa } else { 1.0 }
        let edge_out = if dash_len - u < dash_aa {
          (dash_len - u) / dash_aa
        } else {
          1.0
        }
        if edge_in < edge_out {
          edge_in
        } else {
          edge_out
        }
      } else if period - u < dash_aa {
        (dash_aa - (period - u)) / dash_aa * 0.25
      } else {
        0.0
      }
      let alpha_f = ca_base * radial_a * dash_a
      if alpha_f > 0.004 {
        let a_i = (alpha_f * 255.0 + 0.5).to_int()
        let a_b = (if a_i > 255 { 255 } else { a_i }).to_byte()
        let off = (py * pw + px) * 4
        buf[off] = cr
        buf[off + 1] = cg
        buf[off + 2] = cb
        buf[off + 3] = a_b
      }
    }
  }
  (pw, ph, Bytes::from_array(buf))
}

///|
/// two-phase confirmation (`CONFIRM_REQUIRED` + one-time `confirm_token`).
pub fn button(
  label : String,
  variant~ : ButtonVariant = Primary,
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  tertiary~ : Bool = false,
  quaternary~ : Bool = false,
  dashed~ : Bool = false,
  text_only~ : Bool = false,
  round~ : Bool = false,
  circle~ : Bool = false,
  block~ : Bool = false,
  loading~ : Bool = false,
  icon? : () -> @ui_dsl.Node,
  icon_after? : () -> @ui_dsl.Node,
  disabled~ : Bool = false,
  disabled_when? : () -> Bool,
  destructive~ : Bool = false,
  test_id? : String,
  on_click~ : () -> Unit = fn() {  },
) -> @ui_dsl.Node {
  let initial_theme = @ui_dsl.use_theme_peek()
  let theme_sig_opt = @ui_dsl.use_theme_signal()
  let hovered = @ui_reactive.use_signal(false)
  let pressed = @ui_reactive.use_signal(false)
  let focused = @ui_reactive.use_signal(false)
  let prev_focused : Ref[Bool] = Ref(false)
  let is_disabled = fn() -> Bool {
    if disabled || loading {
      true
    } else {
      match disabled_when {
        Some(f) => f()
        None => false
      }
    }
  }
  let is_disabled_peek = fn() -> Bool {
    if disabled || loading {
      true
    } else {
      match disabled_when {
        Some(f) => @ui_reactive.untracked(f)
        None => false
      }
    }
  }
  let init_disabled = is_disabled_peek()
  let btn_transition = @ui_protocol.Transition::Tween(
    duration_ms=200.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  let btn_height = size.height(initial_theme)
  let btn_font = size.font_size(initial_theme)
  let btn_px = if circle { (0.0 : Float) } else { size.padding_x() }
  let btn_radius = fn(t : @ui_dsl.ThemeTokens) -> Float {
    if circle || round {
      (999.0 : Float)
    } else {
      size.radius(t)
    }
  }
  let tone_triad = fn(
    t : @ui_dsl.ThemeTokens,
  ) -> (@ui_protocol.Color, @ui_protocol.Color, @ui_protocol.Color) {
    match variant {
      Primary => (t.accent_primary, t.accent_hover, t.accent_pressed)
      Info => (t.info, t.info_hover, t.info_pressed)
      Success => (t.success, t.success_hover, t.success_pressed)
      Warning => (t.warning, t.warning_hover, t.warning_pressed)
      Danger => (t.danger, t.danger_hover, t.danger_pressed)
      Secondary => (t.text_primary, t.accent_primary, t.accent_pressed)
      Ghost => (t.text_primary, t.text_primary, t.text_primary)
    }
  }
  let resolve_bg = fn(
    t : @ui_dsl.ThemeTokens,
    is_hov : Bool,
    is_act : Bool,
    is_foc : Bool,
  ) -> @ui_protocol.Color? {
    let transparent = @ui_protocol.Color::rgba(0, 0, 0, 0.0)
    if text_only {
      return Some(transparent)
    }
    if quaternary {
      let (base, _, _) = tone_triad(t)
      return Some(
        if is_act {
          widget_color_alpha(base, 0.18)
        } else if is_hov || is_foc {
          widget_color_alpha(base, 0.12)
        } else {
          transparent
        },
      )
    }
    if tertiary {
      let (base, _, _) = tone_triad(t)
      return Some(
        if is_act {
          widget_color_alpha(base, 0.28)
        } else if is_hov || is_foc {
          widget_color_alpha(base, 0.20)
        } else {
          widget_color_alpha(base, 0.12)
        },
      )
    }
    if dashed {
      let (base, _, _) = tone_triad(t)
      return Some(
        if is_act {
          widget_color_alpha(base, 0.14)
        } else if is_hov || is_foc {
          widget_color_alpha(base, 0.08)
        } else {
          transparent
        },
      )
    }
    match variant {
      Primary =>
        Some(
          if is_act {
            t.accent_pressed
          } else if is_hov {
            t.accent_hover
          } else {
            t.accent_primary
          },
        )
      Info =>
        Some(
          if is_act {
            t.info_pressed
          } else if is_hov {
            t.info_hover
          } else {
            t.info
          },
        )
      Success =>
        Some(
          if is_act {
            t.success_pressed
          } else if is_hov {
            t.success_hover
          } else {
            t.success
          },
        )
      Warning =>
        Some(
          if is_act {
            t.warning_pressed
          } else if is_hov {
            t.warning_hover
          } else {
            t.warning
          },
        )
      Secondary =>
        Some(
          if is_act {
            widget_color_alpha(t.accent_primary, 0.12)
          } else {
            t.bg_surface_secondary
          },
        )
      Ghost =>
        Some(
          if is_act {
            widget_color_alpha(t.text_primary, 0.14)
          } else if is_hov || is_foc {
            widget_color_alpha(t.text_primary, 0.08)
          } else {
            transparent
          },
        )
      Danger =>
        Some(
          if is_act {
            t.danger_pressed
          } else if is_hov {
            t.danger_hover
          } else {
            t.danger
          },
        )
    }
  }
  let resolve_fg = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    if text_only || tertiary || quaternary || dashed {
      let (base, _, _) = tone_triad(t)
      return base
    }
    match variant {
      Primary | Info | Success | Warning | Danger => t.text_on_accent
      Secondary | Ghost => t.text_primary
    }
  }
  let resolve_dashed_color = fn(
    t : @ui_dsl.ThemeTokens,
    is_hov : Bool,
    is_act : Bool,
    is_foc : Bool,
  ) -> @ui_protocol.Color {
    match variant {
      Secondary | Ghost =>
        if is_act {
          t.accent_pressed
        } else if is_hov || is_foc {
          t.accent_hover
        } else {
          t.border
        }
      _ => {
        let (base, hov, act) = tone_triad(t)
        if is_act {
          act
        } else if is_hov || is_foc {
          hov
        } else {
          base
        }
      }
    }
  }
  let resolve_border = fn(
    t : @ui_dsl.ThemeTokens,
    is_hov : Bool,
    is_act : Bool,
  ) -> (Float, @ui_protocol.Color) {
    let transparent = @ui_protocol.Color::rgba(0, 0, 0, 0.0)
    if text_only || tertiary || quaternary || dashed {
      return ((0.0 : Float), transparent)
    }
    match variant {
      Primary =>
        (
          (1.0 : Float),
          if is_act {
            t.accent_pressed
          } else if is_hov {
            t.accent_hover
          } else {
            t.accent_primary
          },
        )
      Info =>
        (
          (1.0 : Float),
          if is_act {
            t.info_pressed
          } else if is_hov {
            t.info_hover
          } else {
            t.info
          },
        )
      Success =>
        (
          (1.0 : Float),
          if is_act {
            t.success_pressed
          } else if is_hov {
            t.success_hover
          } else {
            t.success
          },
        )
      Warning =>
        (
          (1.0 : Float),
          if is_act {
            t.warning_pressed
          } else if is_hov {
            t.warning_hover
          } else {
            t.warning
          },
        )
      Secondary =>
        (
          (1.0 : Float),
          if is_act {
            t.accent_pressed
          } else if is_hov {
            t.accent_primary
          } else {
            t.border_subtle
          },
        )
      Danger =>
        (
          (1.0 : Float),
          if is_act {
            t.danger_pressed
          } else if is_hov {
            t.danger_hover
          } else {
            t.danger
          },
        )
      Ghost => ((0.0 : Float), transparent)
    }
  }
  let (bw0, bc0) = resolve_border(initial_theme, false, false)
  let btn_children : Array[@ui_dsl.Node] = []
  if loading {
    btn_children.push(loading_arc_spinner(btn_font, 2.0, color_fn=resolve_fg))
  } else if icon is Some(render_icon) {
    btn_children.push(render_icon())
  }
  if !label.is_empty() {
    let label_node = @ui_dsl.text(
      label,
      size=btn_font,
      weight=@ui_protocol.FontWeight::Medium,
      color=resolve_fg(initial_theme),
      animate=@ui_dsl.theme_transition(),
    )
    if @ui_dsl.use_theme_signal() is Some(_) {
      @ui_dsl.bind_text_style(label_node, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: size.font_size(t),
          weight: @ui_protocol.FontWeight::Medium,
          color: resolve_fg(t),
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
    }
    btn_children.push(label_node)
  }
  if icon_after is Some(render_after) {
    btn_children.push(render_after())
  }
  let dashed_img_opt : @ui_dsl.Node? = if dashed {
    let blank = Bytes::from_array([b'\x00', b'\x00', b'\x00', b'\x00'])
    let img = @ui_dsl.image_rgba(
      blank,
      img_width=1,
      img_height=1,
      image_id=@ui_protocol.hash_rgba_image(1, 1, blank),
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      test_id?=test_id.map(fn(p) { "\{p}-dashed-border" }),
    )
    @ui_protocol.emit_set_layout(img.id(), {
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Absolute),
      top: Some((0.0 : Float)),
      right: Some((0.0 : Float)),
      bottom: Some((0.0 : Float)),
      left: Some((0.0 : Float)),
    })
    @ui_protocol.emit_set_visual(img.id(), {
      ..@ui_protocol.VisualStyle::empty(),
      pointer_events_none: Some(true),
    })
    btn_children.push(img)
    Some(img)
  } else {
    None
  }
  let btn_width : @ui_protocol.Size = if circle {
    @ui_protocol.Size::Px(btn_height)
  } else if block {
    @ui_protocol.Size::Fill
  } else {
    @ui_protocol.Size::Auto
  }
  let node = @ui_dsl.row(
    position?=if dashed {
      Some(@ui_protocol.PositionMode::Relative)
    } else {
      None
    },
    style=@ui_dsl.Style::of([
      @ui_dsl.cursor(
        if init_disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    ]),
    width=btn_width,
    height=@ui_protocol.Size::Px(btn_height),
    gap=6.0,
    padding=@ui_protocol.Edge::symmetric(vertical=0.0, horizontal=btn_px),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    bg?=resolve_bg(initial_theme, false, false, false),
    radius=btn_radius(initial_theme),
    border_width=bw0,
    border_color=bc0,
    opacity?=if init_disabled { Some((0.5 : Float)) } else { None },
    animate=btn_transition,
    test_id?,
    children=btn_children,
  )
  if dashed_img_opt is Some(dashed_img) {
    let btn_rect = @ui_dsl.use_node_rect(node)
    let last_sig : Ref[(Int32, Int32, Int32, @ui_protocol.Color)?] = Ref(None)
    let _ = @ui_reactive.use_effect(fn() {
      let r = btn_rect.get()
      let t = @ui_dsl.use_theme()
      let dis = is_disabled()
      let hov = !dis && hovered.get()
      let act = !dis && pressed.get()
      let foc = !dis && focused.get()
      let rw = r.width
      let rh = r.height
      if rw < (2.0 : Float) || rh < (2.0 : Float) {
        return
      }
      let rad = resolve_joined_radius(node.id(), btn_radius(t))
      let col = resolve_dashed_color(t, hov, act, foc)
      let key = (
        (rw * (2.0 : Float)).to_int(),
        (rh * (2.0 : Float)).to_int(),
        (rad * (2.0 : Float)).to_int(),
        col,
      )
      if last_sig.val == Some(key) {
        return
      }
      last_sig.val = Some(key)
      let (pw, ph, rgba) = render_dashed_rounded_rect_rgba(rw, rh, rad, col)
      let img_id = @ui_protocol.hash_rgba_image(pw, ph, rgba)
      @ui_protocol.emit_set_image(dashed_img.id(), img_id, pw, ph, rgba)
    })
  }
  @ui_dsl.bind_visual_style(node, fn() {
    let t = @ui_dsl.use_theme()
    let dis = is_disabled()
    let hov = !dis && hovered.get()
    let act = !dis && pressed.get()
    let foc = !dis && focused.get()
    let was_foc = prev_focused.val
    prev_focused.val = foc
    let (bw, bc) = resolve_border(t, hov, act)
    let focus_color = match variant {
      Danger => t.danger
      Info => t.info
      Success => t.success
      Warning => t.warning
      _ => t.border_focus
    }
    // Naive UI parity: never emit a Gaussian blur shadow behind transparent/subtle
    // Ghost, Secondary, Quaternary, Tertiary, Dashed, or Text-only buttons.
    let use_focus_glow = match variant {
      Ghost | Secondary => false
      _ => !tertiary && !quaternary && !dashed && !text_only
    }
    let shadow : @ui_protocol.BoxShadow? = if use_focus_glow && foc {
      Some(t.focus_ring_shadow(true, color=focus_color))
    } else if use_focus_glow && was_foc {
      Some(t.focus_ring_shadow(false))
    } else {
      None
    }
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: resolve_bg(t, hov, act, foc),
      radius: Some(resolve_joined_radius(node.id(), btn_radius(t))),
      border_width: Some(bw),
      border_color: Some(
        if foc && bw > (0.0 : Float) {
          focus_color
        } else {
          bc
        },
      ),
      shadow,
      opacity: Some(if dis { (0.5 : Float) } else { (1.0 : Float) }),
      cursor: Some(
        if dis {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    }
  })
  let emit_btn_semantics = fn(dis : Bool) {
    let mut state = @ui_protocol.A11Y_STATE_FOCUSABLE
    if dis {
      state = state | @ui_protocol.A11Y_STATE_DISABLED
    }
    if destructive {
      state = state | @ui_protocol.A11Y_STATE_DESTRUCTIVE
    }
    @ui_protocol.emit_set_semantics(node.id(), {
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some(label),
      state_bits: Some(state),
    })
  }
  match disabled_when {
    Some(_) => {
      let _ = @ui_reactive.use_effect(fn() { emit_btn_semantics(is_disabled()) })
    }
    None => emit_btn_semantics(disabled || loading)
  }
  if !disabled && !loading {
    let trigger_feedback : (Float, Float) -> Unit = match variant {
      Primary | Info | Success | Warning | Danger =>
        fn(_local_x : Float, _local_y : Float) -> Unit {
          let t = match theme_sig_opt {
            Some(sig) => sig.peek()
            None => initial_theme
          }
          let wave_color = match variant {
            Danger => t.danger
            Info => t.info
            Success => t.success
            Warning => t.warning
            _ => t.accent_primary
          }
          let is_dark = t.bg_canvas.r.to_int() +
            t.bg_canvas.g.to_int() +
            t.bg_canvas.b.to_int() <
            384
          let wave_alpha = if is_dark { 0.82 } else { 0.65 }
          @ui_protocol.emit_set_transition(
            node.id(),
            0xFFFFU,
            @ui_protocol.Transition::Instant,
          )
          @ui_protocol.emit_set_visual(node.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            shadow: Some(
              @ui_protocol.BoxShadow::new(
                offset_x=0.0,
                offset_y=0.0,
                blur=0.0,
                spread=0.0,
                color=widget_color_alpha(wave_color, wave_alpha),
              ),
            ),
          })
          @ui_protocol.emit_set_transition(
            node.id(),
            0xFFFFU,
            @ui_protocol.Transition::Tween(
              duration_ms=600.0,
              easing=@ui_protocol.Easing::EaseOut,
            ),
          )
          @ui_protocol.emit_set_visual(node.id(), {
            ..@ui_protocol.VisualStyle::empty(),
            shadow: Some(
              @ui_protocol.BoxShadow::new(
                offset_x=0.0,
                offset_y=0.0,
                blur=0.0,
                spread=5.5,
                color=widget_color_alpha(wave_color, 0.0),
              ),
            ),
          })
          @ui_protocol.emit_set_transition(node.id(), 0xFFFFU, btn_transition)
        }
      Secondary | Ghost =>
        attach_click_ripple(node, color_fn=fn(t) {
          widget_color_alpha(t.accent_suppl, 0.24)
        })
    }
    let handler_id = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => if !is_disabled_peek() { hovered.set(true) }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => {
          hovered.set(false)
          pressed.set(false)
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          button~,
          ..
        ) if button == b'\x00' => if !is_disabled_peek() { pressed.set(true) }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          local_x~,
          local_y~,
          button~,
          ..
        ) if button == b'\x00' => {
          let was_pressed = pressed.peek()
          pressed.set(false)
          if was_pressed && !is_disabled_peek() {
            trigger_feedback(local_x, local_y)
            on_click()
          }
        }
        @ui_protocol.EventFrame::Focus(focused=is_foc) =>
          focused.set(is_foc && !is_disabled_peek())
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::Click,
          local_x~,
          local_y~,
          ..
        ) => {
          if is_disabled_peek() {
            return
          }
          trigger_feedback(local_x, local_y)
          on_click()
        }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_ENTER ||
            key_code == @ui_protocol.KEY_SPACE {
            if is_disabled_peek() {
              return
            }
            trigger_feedback(44.0, 18.0)
            on_click()
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerDown,
      handler_id,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerUp,
      handler_id,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      handler_id,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::KeyDown,
      handler_id,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerEnter,
      handler_id,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerLeave,
      handler_id,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::FocusChange,
      handler_id,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler_id) })
  }
  node
}

///|
/// Size presets for `text_input`, `input_group_label`, and `input_pair`
/// (Naive UI `22px` / `28px` / `34px` / `40px`).
#derive(Eq, Debug)
pub(all) enum InputSize {
  Tiny
  Small
  Medium
  Large
}

///|
/// Validation status variants for `text_input` and `input_pair`.
#derive(Eq, Debug)
pub(all) enum InputStatus {
  Default
  Warning
  Error
}

///|
/// Password visibility toggle trigger mode for `text_input(..., secret=true, show_password_on=...)`.
#derive(Eq, Debug)
pub(all) enum PasswordToggleMode {
  Click
  Mousedown
}

///|
fn input_size_metrics(
  size : InputSize,
  round : Bool,
) -> (Float, Float, Float, Float, Float) {
  let (h, fs, px, py, vph) : (Float, Float, Float, Float, Float) = match size {
    Tiny => (22.0, 11.5, 8.0, 2.0, 16.0)
    Small => (28.0, 12.0, 10.0, 4.0, 18.0)
    Medium => (34.0, 14.0, 12.0, 6.0, 20.0)
    Large => (40.0, 15.0, 14.0, 8.0, 22.0)
  }
  let eff_px = if round { px + (4.0 : Float) } else { px }
  (h, fs, eff_px, py, vph)
}

///|
fn input_char_count(s : String) -> Int32 {
  let mut n : Int32 = 0
  for _ in s {
    n = n + 1
  }
  n
}

///|
fn input_chars(s : String) -> Array[Char] {
  let out : Array[Char] = Array(capacity=s.length())
  for ch in s {
    out.push(ch)
  }
  out
}

///|
fn input_normalize_single_line(raw : String) -> String {
  let sb = StringBuilder(capacity=raw.length())
  for ch in raw {
    if ch != '\r' && ch != '\n' {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn input_take_chars(s : String, limit : Int32) -> String {
  if limit <= 0 {
    return ""
  }
  let sb = StringBuilder(capacity=s.length())
  let mut n : Int32 = 0
  for ch in s {
    if n >= limit {
      break
    }
    sb.write_char(ch)
    n = n + 1
  }
  sb.to_string()
}

///|
fn input_simulate_replace(
  cur : String,
  sel_lo : Int32,
  sel_hi : Int32,
  insert : String,
) -> String {
  let chars = input_chars(cur)
  let len = chars.length()
  let lo = if sel_lo < 0 { 0 } else if sel_lo > len { len } else { sel_lo }
  let hi = if sel_hi < lo { lo } else if sel_hi > len { len } else { sel_hi }
  let sb = StringBuilder(capacity=cur.length() + insert.length())
  for i in 0..<lo {
    sb.write_char(chars[i])
  }
  sb.write_string(insert)
  for i in hi..<len {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn input_mask_secret_visual(raw : String) -> String {
  let sb = StringBuilder(capacity=raw.length() * 3)
  for _ in raw {
    sb.write_char('•')
  }
  sb.to_string()
}

///|
fn input_status_border_and_glow(
  t : @ui_dsl.ThemeTokens,
  status : InputStatus,
  disabled : Bool,
  is_focused : Bool,
  is_hovered : Bool,
) -> (@ui_protocol.Color, @ui_protocol.BoxShadow) {
  let border_col = if disabled {
    t.border
  } else {
    match status {
      Warning => t.warning
      Error => t.danger
      Default =>
        if is_focused {
          t.border_focus
        } else if is_hovered {
          t.accent_hover
        } else {
          t.border
        }
    }
  }
  let glow_base = match status {
    Warning => t.warning
    Error => t.danger
    Default => t.border_focus
  }
  let focus_shadow = t.focus_ring_shadow(is_focused, color=glow_base)
  (border_col, focus_shadow)
}

///|
fn input_char_advance(ch : Char, font_size : Float) -> Float {
  let cp = ch.to_int()
  if (cp >= 0x1100 && cp <= 0x115F) ||
    (cp >= 0x2E80 && cp <= 0xA4CF) ||
    (cp >= 0xAC00 && cp <= 0xD7A3) ||
    (cp >= 0xF900 && cp <= 0xFAFF) ||
    (cp >= 0xFF01 && cp <= 0xFF60) ||
    (cp >= 0x1F300 && cp <= 0x1FAFF) {
    font_size
  } else if ch == ' ' {
    font_size * (0.32 : Float)
  } else if ch == 'i' ||
    ch == 'l' ||
    ch == 'I' ||
    ch == '!' ||
    ch == '.' ||
    ch == ',' ||
    ch == ':' ||
    ch == ';' ||
    ch == '\'' ||
    ch == '|' {
    font_size * (0.34 : Float)
  } else if ch == 'm' || ch == 'w' || ch == 'M' || ch == 'W' {
    font_size * (0.84 : Float)
  } else if cp >= 'A'.to_int() && cp <= 'Z'.to_int() {
    font_size * (0.66 : Float)
  } else {
    font_size * (0.56 : Float)
  }
}

///|
fn input_estimate_prefix_width(
  s : String,
  up_to_char : Int32,
  font_size : Float,
) -> Float {
  if up_to_char <= 0 {
    return (0.0 : Float)
  }
  let mut w : Float = 0.0
  let mut idx : Int32 = 0
  for ch in s {
    if idx >= up_to_char {
      break
    }
    w = w + input_char_advance(ch, font_size)
    idx = idx + 1
  }
  w
}

///|
fn input_clear_button(
  hovered : @ui_reactive.Signal[Bool],
  visible_fn : () -> Bool,
  test_id? : String,
  on_clear : () -> Unit,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let glyph = @ui_dsl.text(
    "×",
    size=12.0,
    weight=@ui_protocol.FontWeight::Medium,
    color=t0.text_muted,
    align=@ui_protocol.TextAlign::Center,
  )
  @ui_dsl.bind_text_style(glyph, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 12.0,
      weight: @ui_protocol.FontWeight::Medium,
      color: if hovered.get() {
        t.text_primary
      } else {
        t.text_muted
      },
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let btn = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(16.0),
      @ui_dsl.h(16.0),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.radius(999.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if hovered.get() {
          t.bg_surface_secondary
        } else {
          @ui_protocol.Color::rgba(0, 0, 0, 0.0)
        }
      }),
      @ui_dsl.opacity_dyn(fn() {
        if visible_fn() {
          (1.0 : Float)
        } else {
          (0.0 : Float)
        }
      }),
    ]),
    test_id?,
    children=[glyph],
  )
  @ui_protocol.emit_set_semantics(btn.id(), {
    ..@ui_protocol.A11yProps::empty(),
    role: Some(@ui_protocol.A11yRole::Button),
    label: Some("Clear input"),
    state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
  })
  let cleared_on_down : Ref[Bool] = Ref(false)
  let hid = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerEnter,
        ..
      ) => hovered.set(true)
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerLeave,
        ..
      ) => hovered.set(false)
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        button~,
        ..
      ) =>
        if button == b'\x00' {
          // Execute immediately on primary PointerDown so native `platform_window`
          // (which skips `Click` when `PointerDown` is captured) and focus-blur
          // transitions never swallow the clear action.
          cleared_on_down.val = true
          on_clear()
        }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        ..
      ) => ()
      @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
        if cleared_on_down.val {
          cleared_on_down.val = false
        } else {
          on_clear()
        }
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) =>
        if key_code == @ui_protocol.KEY_ENTER ||
          key_code == @ui_protocol.KEY_SPACE {
          on_clear()
        }
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    btn.id(),
    @ui_protocol.EventKind::PointerEnter,
    hid,
  )
  @ui_protocol.emit_bind_event(
    btn.id(),
    @ui_protocol.EventKind::PointerLeave,
    hid,
  )
  @ui_protocol.emit_bind_event(
    btn.id(),
    @ui_protocol.EventKind::PointerDown,
    hid,
  )
  @ui_protocol.emit_bind_event(btn.id(), @ui_protocol.EventKind::PointerUp, hid)
  @ui_protocol.emit_bind_event(btn.id(), @ui_protocol.EventKind::Click, hid)
  @ui_protocol.emit_bind_event(btn.id(), @ui_protocol.EventKind::KeyDown, hid)
  @ui_reactive.on_cleanup(fn() {
    hovered.set(false)
    @ui_protocol.unregister_handler(hid)
  })
  btn
}

///|
fn input_password_toggle_button(
  visible : @ui_reactive.Signal[Bool],
  mode : PasswordToggleMode,
  disabled : Bool,
  test_id? : String,
) -> @ui_dsl.Node {
  let hovered = @ui_reactive.use_signal(false)
  let t0 = @ui_dsl.use_theme_peek()
  let glyph = @ui_dsl.text_dyn(
    fn() { if visible.get() { "◉" } else { "◎" } },
    size=13.0,
    color=t0.text_muted,
    align=@ui_protocol.TextAlign::Center,
  )
  @ui_dsl.bind_text_style(glyph, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 13.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: if visible.get() || hovered.get() {
        t.text_primary
      } else {
        t.text_muted
      },
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let btn = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(20.0),
      @ui_dsl.h(20.0),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.radius(4.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.cursor(
        if disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if !disabled && hovered.get() {
          t.bg_surface_secondary
        } else {
          @ui_protocol.Color::rgba(0, 0, 0, 0.0)
        }
      }),
    ]),
    test_id?,
    children=[glyph],
  )
  @ui_protocol.emit_set_semantics(btn.id(), {
    ..@ui_protocol.A11yProps::empty(),
    role: Some(@ui_protocol.A11yRole::Button),
    label: Some("Toggle password visibility"),
    state_bits: Some(
      if disabled {
        @ui_protocol.A11Y_STATE_FOCUSABLE | @ui_protocol.A11Y_STATE_DISABLED
      } else {
        @ui_protocol.A11Y_STATE_FOCUSABLE
      },
    ),
  })
  if !disabled {
    let pressed : Ref[Bool] = Ref(false)
    let toggled_on_up : Ref[Bool] = Ref(false)
    let hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => {
          hovered.set(false)
          pressed.val = false
          if mode == PasswordToggleMode::Mousedown {
            visible.set(false)
          }
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          button~,
          ..
        ) =>
          if button == b'\x00' {
            toggled_on_up.val = false
            match mode {
              PasswordToggleMode::Mousedown => visible.set(true)
              PasswordToggleMode::Click => pressed.val = true
            }
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          button~,
          ..
        ) =>
          match mode {
            PasswordToggleMode::Mousedown => visible.set(false)
            PasswordToggleMode::Click =>
              if button == b'\x00' && pressed.val {
                pressed.val = false
                toggled_on_up.val = true
                visible.update(fn(v) { !v })
              }
          }
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          if mode == PasswordToggleMode::Click {
            if toggled_on_up.val {
              toggled_on_up.val = false
            } else {
              pressed.val = false
              visible.update(fn(v) { !v })
            }
          }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_ENTER ||
            key_code == @ui_protocol.KEY_SPACE {
            visible.update(fn(v) { !v })
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      btn.id(),
      @ui_protocol.EventKind::PointerEnter,
      hid,
    )
    @ui_protocol.emit_bind_event(
      btn.id(),
      @ui_protocol.EventKind::PointerLeave,
      hid,
    )
    @ui_protocol.emit_bind_event(
      btn.id(),
      @ui_protocol.EventKind::PointerDown,
      hid,
    )
    @ui_protocol.emit_bind_event(
      btn.id(),
      @ui_protocol.EventKind::PointerUp,
      hid,
    )
    @ui_protocol.emit_bind_event(btn.id(), @ui_protocol.EventKind::Click, hid)
    @ui_protocol.emit_bind_event(btn.id(), @ui_protocol.EventKind::KeyDown, hid)
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  }
  btn
}

///|
/// Single-line controlled text input widget bound to a reactive `Signal[String]`.
/// Supports Naive UI `n-input` features (`size`, `status`, `round`, `clearable`,
/// `show_password_on`, `prefix`, `suffix`, `loading`, `max_length`, `show_count`,
/// `allow_input`, `on_input`/`on_focus`/`on_blur`/`on_clear`), caret navigation,
/// end-of-text click caret positioning, Shift/Ctrl selection, mouse drag selection,
/// clipboard Copy/Cut/Paste, Undo/Redo history, hover/focus glow transitions, and IME.
pub fn text_input(
  value : @ui_reactive.Signal[String],
  placeholder~ : String = "",
  placeholder_dyn? : () -> String,
  disabled~ : Bool = false,
  read_only~ : Bool = false,
  secret~ : Bool = false,
  size? : InputSize,
  status? : InputStatus,
  round~ : Bool = false,
  clearable~ : Bool = false,
  show_password_on? : PasswordToggleMode,
  prefix? : () -> @ui_dsl.Node,
  suffix? : () -> @ui_dsl.Node,
  loading~ : Bool = false,
  loading_signal? : @ui_reactive.Signal[Bool],
  max_length? : Int32,
  show_count~ : Bool = false,
  allow_input? : (String) -> Bool,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Px(240.0),
  test_id? : String,
  on_input? : (String) -> Unit,
  on_focus? : () -> Unit,
  on_blur? : () -> Unit,
  on_clear? : () -> Unit,
  on_key_down? : (UInt32, Byte) -> Bool,
  on_submit~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let form_ctx = @ui_dsl.use_form_control_context()
  let eff_size : InputSize = match size {
    Some(s) => s
    None =>
      match form_ctx {
        Some(c) => control_size_to_input_size(c.size)
        None => InputSize::Medium
      }
  }
  let eff_disabled = disabled ||
    (match form_ctx {
      Some(c) => c.disabled
      None => false
    })
  let eff_status_fn = fn() -> InputStatus {
    match status {
      Some(st) => st
      None =>
        match form_ctx {
          Some(c) =>
            match (c.status)() {
              @ui_dsl.FormStatus::Default => InputStatus::Default
              @ui_dsl.FormStatus::Warning => InputStatus::Warning
              @ui_dsl.FormStatus::Error => InputStatus::Error
            }
          None => InputStatus::Default
        }
    }
  }
  text_input_impl(
    value,
    placeholder~,
    placeholder_dyn?,
    disabled=eff_disabled,
    read_only~,
    secret~,
    size=eff_size,
    status_fn=eff_status_fn,
    round~,
    clearable~,
    show_password_on?,
    prefix?,
    suffix?,
    loading~,
    loading_signal?,
    max_length?,
    show_count~,
    allow_input?,
    width~,
    borderless=false,
    test_id?,
    on_input?,
    on_focus?,
    on_blur?,
    on_clear?,
    on_key_down?,
    on_submit~,
  )
}

///|
fn text_input_impl(
  value : @ui_reactive.Signal[String],
  placeholder~ : String,
  placeholder_dyn? : () -> String,
  disabled~ : Bool,
  read_only~ : Bool,
  secret~ : Bool,
  size~ : InputSize,
  status_fn~ : () -> InputStatus,
  round~ : Bool,
  clearable~ : Bool,
  show_password_on? : PasswordToggleMode,
  prefix? : () -> @ui_dsl.Node,
  suffix? : () -> @ui_dsl.Node,
  loading~ : Bool,
  loading_signal? : @ui_reactive.Signal[Bool],
  max_length? : Int32,
  show_count~ : Bool,
  allow_input? : (String) -> Bool,
  width~ : @ui_protocol.Size,
  borderless~ : Bool,
  test_id? : String,
  on_input? : (String) -> Unit,
  on_focus? : () -> Unit,
  on_blur? : () -> Unit,
  on_clear? : () -> Unit,
  on_key_down? : (UInt32, Byte) -> Bool,
  on_submit~ : (String) -> Unit,
) -> @ui_dsl.Node {
  let editor = TextEditState::new(initial=value.peek(), multiline=false)
  let (box_h, font_size, pad_x, pad_y, vp_h) = input_size_metrics(size, round)
  let container_id : Ref[@ui_protocol.NodeId?] = Ref(None)
  let focused = @ui_reactive.use_signal(false)
  let hovered = @ui_reactive.use_signal(false)
  let clear_hovered = @ui_reactive.use_signal(false)
  let password_visible = @ui_reactive.use_signal(false)
  let scroll_x : Ref[Float] = Ref(0.0)
  let text_canvas_w : Ref[Float] = Ref(0.0)
  let initial_theme = @ui_dsl.use_theme_peek()
  let init_val = value.peek()
  let eff_pad_x = if borderless { (4.0 : Float) } else { pad_x }
  let eff_pad_y = if borderless { (0.0 : Float) } else { pad_y }
  let fallback_vp_w : Float = match width {
    @ui_protocol.Size::Px(px) => {
      let inner = px - eff_pad_x * (2.0 : Float)
      if inner > (40.0 : Float) {
        inner
      } else {
        (40.0 : Float)
      }
    }
    _ => (216.0 : Float)
  }
  let input_cursor = if disabled {
    @ui_protocol.CursorIcon::NotAllowed
  } else {
    @ui_protocol.CursorIcon::Text
  }
  let input_transition = @ui_protocol.Transition::Tween(
    duration_ms=200.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  let display_string_peek = fn() -> String {
    let raw = editor.text()
    if secret && !password_visible.peek() {
      input_mask_secret_visual(raw)
    } else {
      raw
    }
  }
  let text_node = @ui_dsl.text_dyn(
    fn() {
      let cur = value.get()
      let is_masked = secret && !password_visible.get()
      editor.sync_external(cur)
      if container_id.val is Some(cid) {
        @ui_protocol.emit_set_semantics(cid, {
          ..@ui_protocol.A11yProps::empty(),
          value: Some(
            if secret {
              if cur.length() > 0 {
                "[redacted]"
              } else {
                ""
              }
            } else {
              cur
            },
          ),
        })
      }
      if cur.length() == 0 {
        match placeholder_dyn {
          Some(pfn) => pfn()
          None => placeholder
        }
      } else if is_masked {
        input_mask_secret_visual(cur)
      } else {
        cur
      }
    },
    size=font_size,
    color=if init_val.length() == 0 {
      initial_theme.text_muted
    } else {
      initial_theme.text_primary
    },
    overflow=@ui_protocol.TextOverflow::Clip,
    cursor=input_cursor,
    animate=@ui_dsl.theme_transition(),
  )
  // Give `text_node` an explicit pixel width strictly wider than its single-line text so:
  // 1) `TextOverflow::Clip` prevents wrapping while never cropping the 1px end-of-text caret, and
  // 2) `Transform2D::translate(-scroll_x, 0)` smoothly reveals overflowing text inside `text_viewport`.
  let sync_text_canvas_width = fn(vp_w : Float, text_w : Float) -> Unit {
    let needed = {
      let a = vp_w + (32.0 : Float)
      let b = text_w + (96.0 : Float)
      let m = if a > b { a } else { b }
      if m < (512.0 : Float) {
        (512.0 : Float)
      } else {
        m
      }
    }
    if text_canvas_w.val < needed ||
      text_canvas_w.val > needed + (256.0 : Float) {
      text_canvas_w.val = needed
      @ui_protocol.emit_set_layout(text_node.id(), {
        ..@ui_protocol.LayoutStyle::empty(),
        width: Some(@ui_protocol.Size::Px(needed)),
        flex_shrink: Some((0.0 : Float)),
      })
    }
  }
  sync_text_canvas_width(
    fallback_vp_w,
    input_estimate_prefix_width(init_val, input_char_count(init_val), font_size),
  )
  let sync_selection = fn() {
    let (sel_lo, sel_hi) = editor.selection_range()
    @ui_protocol.emit_set_text_selection(
      text_node.id(),
      editor.caret(),
      sel_lo,
      sel_hi,
    )
  }
  sync_selection()
  let text_viewport = @ui_dsl.row(
    style=@ui_dsl.Style::of([@ui_dsl.clip_overflow()]),
    flex_grow=1.0,
    min_width=@ui_protocol.Size::Px(0.0),
    height=@ui_protocol.Size::Px(vp_h),
    align=@ui_protocol.Align::Center,
    children=[text_node],
  )
  let vp_rect = @ui_dsl.use_node_rect(text_viewport)

  let current_vp_width = fn() -> Float {
    let vr = vp_rect.peek()
    if vr.width > (1.0 : Float) {
      vr.width
    } else {
      fallback_vp_w
    }
  }
  let apply_scroll_x = fn(next_sx : Float) -> Unit {
    let disp = display_string_peek()
    let total_chars = input_char_count(disp)
    let vp_w = current_vp_width()
    let text_w = input_estimate_prefix_width(disp, total_chars, font_size)
    sync_text_canvas_width(vp_w, text_w)
    let max_sx = if text_w + (16.0 : Float) > vp_w {
      text_w + (16.0 : Float) - vp_w
    } else {
      (0.0 : Float)
    }
    let clamped = if next_sx < (0.0 : Float) {
      (0.0 : Float)
    } else if next_sx > max_sx {
      max_sx
    } else {
      next_sx
    }
    let diff = clamped - scroll_x.val
    let abs_diff = if diff < (0.0 : Float) { -diff } else { diff }
    if abs_diff > (0.25 : Float) ||
      (clamped == (0.0 : Float) && scroll_x.val != (0.0 : Float)) {
      scroll_x.val = clamped
      @ui_protocol.emit_set_transform(
        text_node.id(),
        @ui_protocol.Transform2D::translate(-clamped, (0.0 : Float)),
      )
    }
  }
  let ensure_caret_visible = fn() -> Unit {
    let disp = display_string_peek()
    let total_chars = input_char_count(disp)
    let vp_w = current_vp_width()
    if total_chars == 0 {
      apply_scroll_x((0.0 : Float))
      return
    }
    let caret_x = input_estimate_prefix_width(disp, editor.caret(), font_size)
    let margin : Float = 8.0
    if caret_x < scroll_x.val + margin {
      apply_scroll_x(caret_x - margin)
    } else if caret_x > scroll_x.val + vp_w - margin {
      apply_scroll_x(caret_x - vp_w + margin)
    } else {
      apply_scroll_x(scroll_x.val)
    }
  }

  let row_children : Array[@ui_dsl.Node] = []
  if prefix is Some(render_prefix) {
    row_children.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
        ]),
        children=[render_prefix()],
      ),
    )
  }
  row_children.push(text_viewport)

  if clearable && !disabled && !read_only {
    let clear_tid = test_id.map(fn(p) { "\{p}-clear" })
    // Mount whenever non-empty (not toggled by hover/focus) so moving onto `×` or
    // losing focus during `PointerDown` never unmounts/disposes the clear handler!
    row_children.push(
      @ui_dsl.show(fn() { value.get().length() > 0 }, fn() {
        input_clear_button(
          clear_hovered,
          fn() { hovered.get() || clear_hovered.get() || focused.get() },
          test_id?=clear_tid,
          fn() {
            value.set("")
            editor.sync_external("")
            editor.set_caret(0, select=false)
            sync_selection()
            apply_scroll_x((0.0 : Float))
            if container_id.val is Some(cid) {
              @ui_protocol.request_focus(cid)
            }
            if on_clear is Some(f) {
              f()
            }
            if on_input is Some(f) {
              f("")
            }
          },
        )
      }),
    )
  }

  if show_count {
    let count_tid = test_id.map(fn(p) { "\{p}-count" })
    let count_txt = @ui_dsl.text_dyn(
      fn() {
        let n = input_char_count(value.get())
        match max_length {
          Some(limit) => "\{n} / \{limit}"
          None => "\{n}"
        }
      },
      size=12.0,
      color=initial_theme.text_muted,
      test_id?=count_tid,
    )
    @ui_dsl.bind_text_style(count_txt, fn() {
      let t = @ui_dsl.use_theme()
      let over = match max_length {
        Some(limit) => input_char_count(value.get()) > limit
        None => false
      }
      {
        font_size: 12.0,
        weight: @ui_protocol.FontWeight::Regular,
        color: if over {
          t.danger
        } else {
          t.text_muted
        },
        align: @ui_protocol.TextAlign::Right,
        monospace: false,
      }
    })
    row_children.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
        ]),
        children=[count_txt],
      ),
    )
  }

  if loading || loading_signal is Some(_) {
    let load_tid = test_id.map(fn(p) { "\{p}-loading" })
    row_children.push(
      loading_indicator_slot(
        loading,
        loading_signal,
        15.0,
        2.0,
        test_id?=load_tid,
      ),
    )
  }

  if secret && show_password_on is Some(toggle_mode) {
    let pw_tid = test_id.map(fn(p) { "\{p}-password-toggle" })
    row_children.push(
      input_password_toggle_button(
        password_visible,
        toggle_mode,
        disabled,
        test_id?=pw_tid,
      ),
    )
  }

  if suffix is Some(render_suffix) {
    row_children.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
        ]),
        children=[render_suffix()],
      ),
    )
  }

  let init_status = @ui_reactive.untracked(status_fn)
  let (init_border_col, _) = input_status_border_and_glow(
    initial_theme, init_status, disabled, false, false,
  )
  let init_radius = if borderless {
    (0.0 : Float)
  } else if round {
    (999.0 : Float)
  } else {
    initial_theme.radius_sm
  }
  let eff_height : @ui_protocol.Size = if borderless {
    @ui_protocol.Size::Fill
  } else {
    @ui_protocol.Size::Px(box_h)
  }
  let node_style_props : Array[@ui_dsl.StyleProp] = [
    @ui_dsl.clip_overflow(),
    @ui_dsl.cursor(input_cursor),
  ]
  if borderless {
    node_style_props.push(@ui_dsl.flex_grow(1.0))
    node_style_props.push(@ui_dsl.min_width(@ui_protocol.Size::Px(0.0)))
  }
  let node = @ui_dsl.row(
    style=@ui_dsl.Style::of(node_style_props),
    gap=6.0,
    padding=@ui_protocol.Edge::symmetric(
      vertical=eff_pad_y,
      horizontal=eff_pad_x,
    ),
    align=@ui_protocol.Align::Center,
    width~,
    height=eff_height,
    bg=if borderless {
      @ui_protocol.Color::rgba(0, 0, 0, 0.0)
    } else {
      initial_theme.bg_surface
    },
    radius=init_radius,
    border_width=if borderless { (0.0 : Float) } else { (1.0 : Float) },
    border_color=if borderless {
      @ui_protocol.Color::rgba(0, 0, 0, 0.0)
    } else {
      init_border_col
    },
    opacity?=if disabled && !borderless { Some((0.5 : Float)) } else { None },
    animate=input_transition,
    test_id?,
    children=row_children,
  )
  if !borderless {
    @ui_dsl.bind_visual_style(node, fn() {
      let t = @ui_dsl.use_theme()
      let is_focused = !disabled && focused.get()
      let is_hovered = !disabled && hovered.get()
      let (border_col, focus_shadow) = input_status_border_and_glow(
        t,
        status_fn(),
        disabled,
        is_focused,
        is_hovered,
      )
      {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: Some(t.bg_surface),
        radius: Some(
          resolve_joined_radius(
            node.id(),
            if round {
              (999.0 : Float)
            } else {
              t.radius_sm
            },
          ),
        ),
        border_width: Some((1.0 : Float)),
        border_color: Some(border_col),
        shadow: Some(focus_shadow),
        opacity: if disabled {
          Some((0.5 : Float))
        } else {
          Some((1.0 : Float))
        },
        cursor: Some(input_cursor),
        clip_overflow: Some(true),
      }
    })
  }
  @ui_dsl.bind_text_style(text_node, fn() {
    let t = @ui_dsl.use_theme()
    let is_empty = value.get().length() == 0
    {
      font_size,
      weight: @ui_protocol.FontWeight::Regular,
      color: if is_empty {
        t.text_muted
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  container_id.val = Some(node.id())
  let _ = @ui_reactive.use_effect(fn() {
    let mut input_state = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      input_state = input_state | @ui_protocol.A11Y_STATE_DISABLED
    }
    if read_only {
      input_state = input_state | @ui_protocol.A11Y_STATE_READ_ONLY
    }
    if secret {
      input_state = input_state | @ui_protocol.A11Y_STATE_SECRET
    }
    if status_fn() == InputStatus::Error {
      input_state = input_state | @ui_protocol.A11Y_STATE_INVALID
    }
    @ui_protocol.emit_set_semantics(node.id(), {
      ..@ui_protocol.A11yProps::empty(),
      state_bits: Some(input_state),
    })
  })
  let mut input_state = @ui_protocol.A11Y_STATE_FOCUSABLE
  if disabled {
    input_state = input_state | @ui_protocol.A11Y_STATE_DISABLED
  }
  if read_only {
    input_state = input_state | @ui_protocol.A11Y_STATE_READ_ONLY
  }
  if secret {
    input_state = input_state | @ui_protocol.A11Y_STATE_SECRET
  }
  if @ui_reactive.untracked(status_fn) == InputStatus::Error {
    input_state = input_state | @ui_protocol.A11Y_STATE_INVALID
  }
  @ui_protocol.emit_set_semantics(node.id(), {
    role: Some(@ui_protocol.A11yRole::TextInput),
    label: Some(placeholder),
    value: Some(
      if secret {
        if init_val.length() > 0 {
          "[redacted]"
        } else {
          ""
        }
      } else {
        init_val
      },
    ),
    description: None,
    state_bits: Some(input_state),
  })
  if !disabled {
    let owner_id = text_node.id().value
    let dragging : Ref[Bool] = Ref(false)
    let dragged : Ref[Bool] = Ref(false)
    let last_drag_local_x : Ref[Float] = Ref(0.0)
    let last_drag_local_y : Ref[Float] = Ref(0.0)
    let edge_timer_on : Ref[Bool] = Ref(false)
    let node_rect_ref : Ref[@ui_dsl.NodeRect] = Ref({
      x: (0.0 : Float),
      y: (0.0 : Float),
      width: (0.0 : Float),
      height: (0.0 : Float),
    })
    let start_edge_scroll = fn() -> Unit {
      if !edge_timer_on.val {
        edge_timer_on.val = true
        @ui_protocol.begin_frame_timer()
      }
    }
    let stop_edge_scroll = fn() -> Unit {
      if edge_timer_on.val {
        edge_timer_on.val = false
        @ui_protocol.end_frame_timer()
      }
    }
    let viewport_offsets = fn() -> (Float, Float) {
      let nr = node_rect_ref.val
      let vr = vp_rect.peek()
      if nr.width > (0.0 : Float) && vr.width > (0.0 : Float) {
        (vr.x - nr.x, vr.y - nr.y)
      } else {
        (eff_pad_x, eff_pad_y)
      }
    }
    let clear_selection = fn() {
      dragging.val = false
      dragged.val = false
      stop_edge_scroll()
      editor.set_caret(editor.caret(), select=false)
      sync_selection()
    }
    let hit_pos = fn(local_x : Float, local_y : Float) -> Int32 {
      let char_len = input_char_count(editor.text())
      if char_len == 0 {
        return 0
      }
      let (off_x, off_y) = viewport_offsets()
      let rel_x = local_x - off_x + scroll_x.val
      let rel_y = local_y - off_y
      let raw_idx = match
        @ui_protocol.hit_test_text(text_node.id(), rel_x, rel_y) {
        Some(idx) => idx
        None =>
          editor.hit_test_approx(
            local_x + scroll_x.val,
            local_y,
            font_size,
            off_x,
            off_y,
          )
      }
      if raw_idx < 0 {
        0
      } else if raw_idx > char_len {
        char_len
      } else {
        raw_idx
      }
    }
    let step_edge_drag_scroll = fn(dt_ms : Double, immediate : Bool) -> Unit {
      if !dragging.val {
        stop_edge_scroll()
        return
      }
      let (off_x, _) = viewport_offsets()
      let vp_w = current_vp_width()
      let vp_left = off_x
      let vp_right = off_x + vp_w
      let edge_zone : Float = 14.0
      let lx = last_drag_local_x.val
      let ly = last_drag_local_y.val
      let mut delta : Float = 0.0
      if lx > vp_right - edge_zone {
        let over = lx - (vp_right - edge_zone)
        if immediate {
          let raw = over * (0.45 : Float)
          delta = if raw < (8.0 : Float) {
            (8.0 : Float)
          } else if raw > (36.0 : Float) {
            (36.0 : Float)
          } else {
            raw
          }
        } else {
          let rate = (160.0 : Float) + over * (6.0 : Float)
          let capped = if rate > (480.0 : Float) {
            (480.0 : Float)
          } else {
            rate
          }
          delta = capped * Float::from_double(dt_ms / 1000.0)
        }
        start_edge_scroll()
      } else if lx < vp_left + edge_zone && scroll_x.val > (0.0 : Float) {
        let over = vp_left + edge_zone - lx
        if immediate {
          let raw = over * (0.45 : Float)
          delta = -(if raw < (8.0 : Float) {
              (8.0 : Float)
            } else if raw > (36.0 : Float) {
              (36.0 : Float)
            } else {
              raw
            })
        } else {
          let rate = (160.0 : Float) + over * (6.0 : Float)
          let capped = if rate > (480.0 : Float) {
            (480.0 : Float)
          } else {
            rate
          }
          delta = -(capped * Float::from_double(dt_ms / 1000.0))
        }
        start_edge_scroll()
      } else {
        stop_edge_scroll()
      }
      if delta != (0.0 : Float) {
        let prev_sx = scroll_x.val
        apply_scroll_x(prev_sx + delta)
        if scroll_x.val != prev_sx {
          let pos = hit_pos(lx, ly)
          if pos != editor.caret() {
            dragged.val = true
          }
          editor.set_caret(pos, select=true)
          sync_selection()
        }
      }
    }
    @ui_dsl.on_frame_step(fn(dt_ms) {
      if dragging.val && edge_timer_on.val && dt_ms > 0.0 {
        editor.sync_external(value.peek())
        step_edge_drag_scroll(dt_ms, false)
      }
    })
    let try_insert = fn(raw : String) -> Unit {
      if read_only {
        return
      }
      let norm = input_normalize_single_line(raw)
      let (sel_lo, sel_hi) = editor.selection_range()
      if norm.length() == 0 && sel_lo == sel_hi {
        return
      }
      let cur_len = input_char_count(editor.text())
      let to_insert = match max_length {
        Some(limit) => {
          let lim = if limit < 0 { 0 } else { limit }
          let sel_len = sel_hi - sel_lo
          let remaining = lim - (cur_len - sel_len)
          if remaining <= 0 {
            ""
          } else {
            input_take_chars(norm, remaining)
          }
        }
        None => norm
      }
      if to_insert.length() == 0 && sel_lo == sel_hi {
        return
      }
      let candidate = input_simulate_replace(
        editor.text(),
        sel_lo,
        sel_hi,
        to_insert,
      )
      if max_length is Some(limit) {
        let lim = if limit < 0 { 0 } else { limit }
        let cand_len = input_char_count(candidate)
        if cand_len > lim && cand_len >= cur_len {
          return
        }
      }
      if allow_input is Some(pred) && !pred(candidate) {
        return
      }
      if editor.insert_text(to_insert) {
        let next = editor.text()
        value.set(next)
        if on_input is Some(f) {
          f(next)
        }
        sync_selection()
        ensure_caret_visible()
      }
    }
    let input_handler = @ui_protocol.register_handler(fn(evt) {
      editor.sync_external(value.peek())
      match evt {
        @ui_protocol.EventFrame::LayoutChanged(x~, y~, width~, height~) => {
          node_rect_ref.val = { x, y, width, height, }
          apply_scroll_x(scroll_x.val)
        }
        @ui_protocol.EventFrame::Focus(focused=is_f) => {
          focused.set(is_f)
          if is_f {
            sync_selection()
            ensure_caret_visible()
            if on_focus is Some(f) {
              f()
            }
          } else {
            clear_selection()
            release_active_text_selection(owner_id)
            if on_blur is Some(f) {
              f()
            }
          }
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Scroll(dx~, dy~, ..) => {
          let delta = if dx != (0.0 : Float) { dx } else { dy }
          if delta != (0.0 : Float) {
            apply_scroll_x(scroll_x.val + delta)
          }
        }
        @ui_protocol.EventFrame::Text(content~, ..) => try_insert(content)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          modifiers~,
          ..
        ) => {
          if on_key_down is Some(f) && f(key_code, modifiers) {
            return
          }
          let m = modifiers.to_int()
          let ctrl = (
              m &
              (
                @ui_protocol.KEY_MOD_CTRL.to_int() |
                @ui_protocol.KEY_MOD_META.to_int()
              )
            ) !=
            0
          let vk = if key_code >= 97U && key_code <= 122U {
            key_code - 32U
          } else {
            key_code
          }
          if ctrl && vk == @ui_protocol.KEY_V {
            if !read_only {
              let clip = @ui_protocol.clipboard_get_text()
              if clip.length() > 0 {
                try_insert(clip)
              }
            }
            return
          }
          let prev_text = editor.text()
          match editor.handle_key(key_code, modifiers, read_only~) {
            TextKeyAction::TextChanged => {
              let next = editor.text()
              let over_limit = match max_length {
                Some(limit) =>
                  input_char_count(next) > (if limit < 0 { 0 } else { limit })
                None => false
              }
              let rejected = over_limit ||
                (allow_input is Some(pred) && !pred(next))
              if rejected {
                if !editor.undo() {
                  editor.sync_external(prev_text)
                }
                sync_selection()
              } else {
                value.set(next)
                if on_input is Some(f) {
                  f(next)
                }
                sync_selection()
                ensure_caret_visible()
              }
            }
            TextKeyAction::CursorMoved => {
              if editor.has_selection() {
                claim_active_text_selection(owner_id, clear_selection)
              }
              sync_selection()
              ensure_caret_visible()
            }
            TextKeyAction::Submit => on_submit(editor.text())
            TextKeyAction::Ignored => ()
          }
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          local_x~,
          local_y~,
          modifiers~,
          ..
        ) => {
          @ui_protocol.request_focus(node.id())
          claim_active_text_selection(owner_id, clear_selection)
          let shift = (modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()) !=
            0
          let pos = hit_pos(local_x, local_y)
          editor.set_caret(pos, select=shift)
          dragging.val = true
          dragged.val = false
          last_drag_local_x.val = local_x
          last_drag_local_y.val = local_y
          sync_selection()
          ensure_caret_visible()
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerMove,
          local_x~,
          local_y~,
          ..
        ) =>
          if dragging.val {
            last_drag_local_x.val = local_x
            last_drag_local_y.val = local_y
            step_edge_drag_scroll(16.0, true)
            let pos = hit_pos(local_x, local_y)
            if pos != editor.caret() {
              dragged.val = true
            }
            editor.set_caret(pos, select=true)
            sync_selection()
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          ..
        ) => {
          dragging.val = false
          stop_edge_scroll()
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::Click,
          local_x~,
          local_y~,
          modifiers~,
          ..
        ) =>
          if dragged.val {
            dragged.val = false
          } else {
            @ui_protocol.request_focus(node.id())
            claim_active_text_selection(owner_id, clear_selection)
            let shift = (
                modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()
              ) !=
              0
            let pos = hit_pos(local_x, local_y)
            editor.set_caret(pos, select=shift)
            sync_selection()
            ensure_caret_visible()
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::LayoutChanged,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::FocusChange,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerEnter,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerLeave,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Scroll,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerDown,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerMove,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerUp,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::TextInput,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::ImeCommit,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::KeyDown,
      input_handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      input_handler,
    )
    @ui_reactive.on_cleanup(fn() {
      stop_edge_scroll()
      release_active_text_selection(owner_id)
      @ui_protocol.unregister_handler(input_handler)
    })
  }
  node
}

///|
/// Naive UI `n-input-group` container that seamlessly joins adjacent inputs, addon labels,
/// and action buttons along a horizontal row with collapsed seams and unified outer rounding.
pub fn input_group(
  children : Array[@ui_dsl.Node],
  width~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  test_id? : String,
) -> @ui_dsl.Node {
  let n = children.length()
  let r_sm = @ui_dsl.use_theme_peek().radius_sm
  if n > 1 {
    for i in 0..<n {
      let cid = children[i].id()
      let child_radius : Float = if i == 0 || i == n - 1 {
        r_sm
      } else {
        register_joined_radius(cid, (0.0 : Float))
        (0.0 : Float)
      }
      @ui_protocol.emit_set_visual(cid, {
        ..@ui_protocol.VisualStyle::empty(),
        radius: Some(child_radius),
      })
      if i > 0 {
        @ui_protocol.emit_set_layout(cid, {
          ..@ui_protocol.LayoutStyle::empty(),
          margin: Some(@ui_protocol.Edge::only(left=(-1.0 : Float))),
        })
      }
    }
  }
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
    ]),
    gap=0.0,
    width~,
    test_id?,
    children~,
  )
}

///|
/// Naive UI `n-input-group-label` static addon label (e.g. `"https://"` or `".com"`)
/// sized to align flush with `text_input` inside an `input_group`.
pub fn input_group_label(
  text : String,
  size~ : InputSize = InputSize::Medium,
  test_id? : String,
) -> @ui_dsl.Node {
  let (box_h, font_size, _, _, _) = input_size_metrics(size, false)
  let t0 = @ui_dsl.use_theme_peek()
  let txt = @ui_dsl.text(
    text,
    size=font_size,
    color=t0.text_secondary,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(txt, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size,
      weight: @ui_protocol.FontWeight::Regular,
      color: t.text_secondary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.h(box_h),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.pad_xy(12.0, 0.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
    ]),
    test_id?,
    children=[txt],
  )
}

///|
/// Naive UI `type="pair"` dual-value input inside one unified bordered shell with
/// central separator and optional shared clear button.
pub fn input_pair(
  start : @ui_reactive.Signal[String],
  end : @ui_reactive.Signal[String],
  start_placeholder~ : String = "From",
  end_placeholder~ : String = "To",
  separator~ : String = "–",
  size~ : InputSize = InputSize::Medium,
  round~ : Bool = false,
  clearable~ : Bool = false,
  status~ : InputStatus = InputStatus::Default,
  disabled~ : Bool = false,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Px(280.0),
  test_id? : String,
) -> @ui_dsl.Node {
  let (box_h, font_size, pad_x, _, _) = input_size_metrics(size, round)
  let t0 = @ui_dsl.use_theme_peek()
  let start_focused = @ui_reactive.use_signal(false)
  let end_focused = @ui_reactive.use_signal(false)
  let hovered = @ui_reactive.use_signal(false)
  let clear_hovered = @ui_reactive.use_signal(false)
  let start_tid = test_id.map(fn(p) { "\{p}-start" })
  let end_tid = test_id.map(fn(p) { "\{p}-end" })
  let clear_tid = test_id.map(fn(p) { "\{p}-clear" })

  let start_node = text_input_impl(
    start,
    placeholder=start_placeholder,
    disabled~,
    read_only=false,
    secret=false,
    size~,
    status_fn=fn() { status },
    round=false,
    clearable=false,
    loading=false,
    show_count=false,
    width=@ui_protocol.Size::Fill,
    borderless=true,
    test_id?=start_tid,
    on_focus=fn() { start_focused.set(true) },
    on_blur=fn() { start_focused.set(false) },
    on_submit=fn(_) {  },
  )
  let sep_txt = @ui_dsl.text(
    separator,
    size=font_size,
    color=t0.text_muted,
    align=@ui_protocol.TextAlign::Center,
  )
  @ui_dsl.bind_text_style(sep_txt, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size,
      weight: @ui_protocol.FontWeight::Regular,
      color: t.text_muted,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let sep_node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.pad_xy(4.0, 0.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
    ]),
    children=[sep_txt],
  )
  let end_node = text_input_impl(
    end,
    placeholder=end_placeholder,
    disabled~,
    read_only=false,
    secret=false,
    size~,
    status_fn=fn() { status },
    round=false,
    clearable=false,
    loading=false,
    show_count=false,
    width=@ui_protocol.Size::Fill,
    borderless=true,
    test_id?=end_tid,
    on_focus=fn() { end_focused.set(true) },
    on_blur=fn() { end_focused.set(false) },
    on_submit=fn(_) {  },
  )
  let shell_children : Array[@ui_dsl.Node] = [start_node, sep_node, end_node]
  if clearable && !disabled {
    shell_children.push(
      @ui_dsl.show(
        fn() { start.get().length() > 0 || end.get().length() > 0 },
        fn() {
          input_clear_button(
            clear_hovered,
            fn() {
              hovered.get() ||
              clear_hovered.get() ||
              start_focused.get() ||
              end_focused.get()
            },
            test_id?=clear_tid,
            fn() {
              start.set("")
              end.set("")
              @ui_protocol.request_focus(start_node.id())
            },
          )
        },
      ),
    )
  }
  let (init_border_col, _) = input_status_border_and_glow(
    t0, status, disabled, false, false,
  )
  let pair_transition = @ui_protocol.Transition::Tween(
    duration_ms=200.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  let shell = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.clip_overflow(),
      @ui_dsl.cursor(
        if disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Text
        },
      ),
    ]),
    gap=4.0,
    padding=@ui_protocol.Edge::symmetric(
      vertical=0.0,
      horizontal=pad_x - (4.0 : Float),
    ),
    align=@ui_protocol.Align::Center,
    width~,
    height=@ui_protocol.Size::Px(box_h),
    bg=t0.bg_surface,
    radius=if round { (999.0 : Float) } else { t0.radius_sm },
    border_width=1.0,
    border_color=init_border_col,
    opacity?=if disabled { Some((0.5 : Float)) } else { None },
    animate=pair_transition,
    test_id?,
    children=shell_children,
  )
  @ui_dsl.bind_visual_style(shell, fn() {
    let t = @ui_dsl.use_theme()
    let is_focused = !disabled && (start_focused.get() || end_focused.get())
    let is_hovered = !disabled && hovered.get()
    let (border_col, focus_shadow) = input_status_border_and_glow(
      t, status, disabled, is_focused, is_hovered,
    )
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      radius: Some(if round { (999.0 : Float) } else { t.radius_sm }),
      border_width: Some((1.0 : Float)),
      border_color: Some(border_col),
      shadow: Some(focus_shadow),
      opacity: Some(if disabled { (0.5 : Float) } else { (1.0 : Float) }),
      clip_overflow: Some(true),
    }
  })
  if !disabled {
    let hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      shell.id(),
      @ui_protocol.EventKind::PointerEnter,
      hid,
    )
    @ui_protocol.emit_bind_event(
      shell.id(),
      @ui_protocol.EventKind::PointerLeave,
      hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  }
  shell
}

///|
/// Scrollable container widget with optional horizontal scrolling (`x_scrollable`)
/// and live `(scroll_x, scroll_y)` scroll callback (`on_scroll`).
pub fn scroll_view(
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  scrollbar_mode~ : @ui_protocol.ScrollbarMode = @ui_protocol.ScrollbarMode::Overlay,
  x_scrollable~ : Bool = false,
  on_scroll? : (Float, Float) -> Unit,
  test_id? : String,
  children~ : Array[@ui_dsl.Node] = [],
) -> @ui_dsl.Node {
  let content = if x_scrollable {
    [
      @ui_dsl.row(
        width=@ui_protocol.Size::Auto,
        align=@ui_protocol.Align::Start,
        children~,
      ),
    ]
  } else {
    children
  }
  let sc = @ui_dsl.scroll_container(
    width~,
    height~,
    scrollbar_mode~,
    test_id?,
    children=content,
  )
  if on_scroll is Some(cb) {
    let hid = @ui_protocol.register_handler(fn(ev) {
      match ev {
        @ui_protocol.EventFrame::Scroll(scroll_x~, scroll_y~, ..) =>
          cb(scroll_x, scroll_y)
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(sc.id(), @ui_protocol.EventKind::Scroll, hid)
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  }
  sc
}

///|
/// Full-precision (`Double`) virtual list controller with Anchor-Row + Top-Delta stabilization.
/// Prevents `Float` mantissa jitter at 1,000,000+ rows and prevents viewport jump when dynamic rows
/// above the current anchor change height.
pub struct VirtualListState {
  default_height : Double
  scroll_y : @ui_reactive.Signal[Double]
  mut anchor_index : Int32
  mut anchor_top_delta : Double
  height_overrides : Map[Int32, Double]
  override_version : @ui_reactive.Signal[Int32]
  priv mut overrides_dirty : Bool
  priv override_keys : Array[Int32]
  priv override_prefix : Array[Double]
}

///|
/// Construct a `VirtualListState` with default row height `default_height`.
pub fn VirtualListState::new(
  default_height~ : Double = 40.0,
) -> VirtualListState {
  let dh = if default_height < 1.0 { 1.0 } else { default_height }
  {
    default_height: dh,
    scroll_y: @ui_reactive.use_signal(0.0),
    anchor_index: 0,
    anchor_top_delta: 0.0,
    height_overrides: Map([]),
    override_version: @ui_reactive.use_signal(0),
    overrides_dirty: false,
    override_keys: [],
    override_prefix: [],
  }
}

///|
fn VirtualListState::ensure_override_prefix(self : VirtualListState) -> Unit {
  if !self.overrides_dirty {
    return
  }
  self.overrides_dirty = false
  self.override_keys.clear()
  self.override_prefix.clear()
  if self.height_overrides.length() == 0 {
    return
  }
  self.height_overrides.each(fn(k, _h) {
    if k >= 0 {
      self.override_keys.push(k)
    }
  })
  self.override_keys.sort()
  let mut acc = 0.0
  for k in self.override_keys {
    let h = self.height_overrides.get(k).unwrap_or(self.default_height)
    acc = acc + (h - self.default_height)
    self.override_prefix.push(acc)
  }
}

///|
/// Read the height of row `index` (`default_height` unless overridden).
pub fn VirtualListState::row_height(
  self : VirtualListState,
  index : Int32,
) -> Double {
  match self.height_overrides.get(index) {
    Some(h) => h
    None => self.default_height
  }
}

///|
/// Compute the exact `Double` pixel Y offset of row `index` from the top of the list.
pub fn VirtualListState::item_offset(
  self : VirtualListState,
  index : Int32,
) -> Double {
  if index <= 0 {
    return 0.0
  }
  let mut off = index.to_double() * self.default_height
  if self.height_overrides.length() > 0 {
    self.ensure_override_prefix()
    // Binary search for largest key < index.
    let mut lo = 0
    let mut hi = self.override_keys.length()
    while lo < hi {
      let mid = lo + (hi - lo) / 2
      if self.override_keys[mid] < index {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    if lo > 0 {
      off = off + self.override_prefix[lo - 1]
    }
  }
  if off < 0.0 {
    0.0
  } else {
    off
  }
}

///|
/// Compute total content height in `Double` pixels for `total` rows.
pub fn VirtualListState::total_height(
  self : VirtualListState,
  total : Int32,
) -> Double {
  if total <= 0 {
    return 0.0
  }
  self.item_offset(total)
}

///|
fn VirtualListState::recompute_anchor(
  self : VirtualListState,
  scroll_y : Double,
) -> Unit {
  let sy = if scroll_y < 0.0 { 0.0 } else { scroll_y }
  if self.height_overrides.length() == 0 {
    let idx = (sy / self.default_height).to_int()
    let clamped = if idx < 0 { 0 } else { idx }
    self.anchor_index = clamped
    self.anchor_top_delta = sy - clamped.to_double() * self.default_height
    return
  }
  // Start from estimated index and step to exact row containing `sy`.
  let mut idx = (sy / self.default_height).to_int()
  if idx < 0 {
    idx = 0
  }
  let mut off = self.item_offset(idx)
  while idx > 0 && off > sy {
    idx = idx - 1
    off = off - self.row_height(idx)
  }
  while off + self.row_height(idx) <= sy {
    off = off + self.row_height(idx)
    idx = idx + 1
  }
  self.anchor_index = idx
  self.anchor_top_delta = sy - off
}

///|
/// Current full-precision `Double` vertical scroll position.
pub fn VirtualListState::scroll_y(self : VirtualListState) -> Double {
  self.scroll_y.peek()
}

///|
/// Current viewport anchor `(anchor_row_index, top_delta_px)`.
pub fn VirtualListState::anchor(self : VirtualListState) -> (Int32, Double) {
  (self.anchor_index, self.anchor_top_delta)
}

///|
/// Set the vertical scroll offset in `Double` pixels and refresh the anchor row.
pub fn VirtualListState::set_scroll_y(
  self : VirtualListState,
  y : Double,
) -> Unit {
  let clamped = if y < 0.0 { 0.0 } else { y }
  self.recompute_anchor(clamped)
  self.scroll_y.set(clamped)
}

///|
/// Scroll relatively by `dy` pixels in `Double` precision.
pub fn VirtualListState::scroll_by(
  self : VirtualListState,
  dy : Double,
) -> Unit {
  self.set_scroll_y(self.scroll_y.peek() + dy)
}

///|
/// Jump directly so row `index` is aligned to the top of the viewport.
pub fn VirtualListState::scroll_to_index(
  self : VirtualListState,
  index : Int32,
) -> Unit {
  let idx = if index < 0 { 0 } else { index }
  self.set_scroll_y(self.item_offset(idx))
}

///|
/// Update a dynamic row's measured height; if `index < anchor_index`, shifts `scroll_y`
/// by the exact height delta so the visible anchor row experiences 0px visual jump!
pub fn VirtualListState::set_item_height(
  self : VirtualListState,
  index : Int32,
  new_height : Double,
) -> Unit {
  if index < 0 {
    return
  }
  let nh = if new_height < 1.0 { 1.0 } else { new_height }
  let old_h = self.row_height(index)
  if (nh - old_h).abs() < 1.0e-6 {
    return
  }
  if (nh - self.default_height).abs() < 1.0e-6 {
    self.height_overrides.remove(index)
  } else {
    self.height_overrides[index] = nh
  }
  self.overrides_dirty = true
  let delta = nh - old_h
  if index < self.anchor_index {
    let next_sy = self.scroll_y.peek() + delta
    let clamped = if next_sy < 0.0 { 0.0 } else { next_sy }
    self.scroll_y.set(clamped)
    // Anchor row index and top delta remain invariant!
  }
  self.override_version.set(self.override_version.peek() + 1)
}

///|
/// Compute the visible `(start, end, top_spacer_px, bottom_spacer_px)` window in `Double` precision.
pub fn VirtualListState::visible_window(
  self : VirtualListState,
  total : Int32,
  viewport_height : Double,
  overscan~ : Int32 = 3,
) -> (Int32, Int32, Double, Double) {
  let _ = self.override_version.get()
  let sy = self.scroll_y.get()
  let n = if total < 0 { 0 } else { total }
  if n == 0 {
    return (0, 0, 0.0, 0.0)
  }
  let pad = if overscan < 0 { 0 } else { overscan }
  let vp = if viewport_height < 1.0 { 1.0 } else { viewport_height }
  let total_h = self.total_height(n)
  let max_sy = if total_h > vp { total_h - vp } else { 0.0 }
  let clamped_sy = if sy < 0.0 {
    0.0
  } else if sy > max_sy {
    max_sy
  } else {
    sy
  }
  self.recompute_anchor(clamped_sy)
  let first_vis = if self.anchor_index > n { n } else { self.anchor_index }
  let start = if first_vis - pad < 0 { 0 } else { first_vis - pad }
  let mut y_cursor = self.item_offset(first_vis)
  let end_y = clamped_sy + vp
  let mut last_vis = first_vis
  while last_vis < n && y_cursor < end_y {
    y_cursor = y_cursor + self.row_height(last_vis)
    last_vis = last_vis + 1
  }
  let end = if last_vis + pad > n { n } else { last_vis + pad }
  let top_h = self.item_offset(start)
  let end_off = self.item_offset(end)
  let bottom_h = if total_h > end_off { total_h - end_off } else { 0.0 }
  (start, end, top_h, bottom_h)
}

///|
/// High-performance virtualized list widget mounting only the visible viewport window
/// plus `overscan` buffer items. Uses `Double` scroll math for 1,000,000+ rows in O(viewport) nodes,
/// exposes semantic window metadata (`window=start..end total=N can_scroll_y=true`),
/// and supports `scroll_to_index` / `scroll_page` / `on_agent_query` offscreen reachability.
pub fn virtual_list(
  item_count : () -> Int32,
  item_height~ : Float,
  viewport_height~ : Float,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  overscan~ : Int32 = 3,
  scrollbar_mode~ : @ui_protocol.ScrollbarMode = @ui_protocol.ScrollbarMode::Overlay,
  label~ : String = "",
  test_id? : String,
  on_agent_query? : (String) -> Array[Int32],
  render_item : (Int32) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let row_h = if item_height < (1.0 : Float) {
    (1.0 : Float)
  } else {
    item_height
  }
  let vp_h = if viewport_height < (1.0 : Float) {
    (1.0 : Float)
  } else {
    viewport_height
  }
  let state = VirtualListState::new(default_height=row_h.to_double())
  virtual_list_dynamic(
    item_count,
    state~,
    viewport_height=vp_h,
    width~,
    overscan~,
    scrollbar_mode~,
    label~,
    test_id?,
    on_agent_query?,
    render_item,
  )
}

///|
/// Dynamic-height virtualized list backed by `VirtualListState` (`Double` offset + Anchor-Row stability)
/// with offscreen semantic window projection and Agent `scroll_to_index`/`scroll_page`/`on_agent_query`.
pub fn virtual_list_dynamic(
  item_count : () -> Int32,
  state~ : VirtualListState,
  viewport_height~ : Float,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  overscan~ : Int32 = 3,
  scrollbar_mode~ : @ui_protocol.ScrollbarMode = @ui_protocol.ScrollbarMode::Overlay,
  auto_row_height~ : Bool = false,
  label~ : String = "",
  test_id? : String,
  on_agent_query? : (String) -> Array[Int32],
  render_item : (Int32) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let vp_h = if viewport_height < (1.0 : Float) {
    (1.0 : Float)
  } else {
    viewport_height
  }
  let window = @ui_reactive.use_memo(fn() {
    let raw_total = item_count()
    let (start, end, top_h, bottom_h) = state.visible_window(
      raw_total,
      vp_h.to_double(),
      overscan~,
    )
    (start, end, top_h, bottom_h)
  })

  let top_spacer = @ui_dsl.column(width=@ui_protocol.Size::Fill)
  let bottom_spacer = @ui_dsl.column(width=@ui_protocol.Size::Fill)

  let _ = @ui_reactive.use_effect(fn() {
    let (_, _, top_h, bottom_h) = window.get()
    @ui_protocol.emit_set_layout(top_spacer.id(), {
      ..@ui_protocol.LayoutStyle::empty(),
      height: Some(@ui_protocol.Size::Px(Float::from_double(top_h))),
    })
    @ui_protocol.emit_set_layout(bottom_spacer.id(), {
      ..@ui_protocol.LayoutStyle::empty(),
      height: Some(@ui_protocol.Size::Px(Float::from_double(bottom_h))),
    })
  })

  let visible_indices = @ui_reactive.use_memo(fn() {
    let (start, end, _, _) = window.get()
    let out : Array[Int32] = Array(capacity=end - start)
    for i in start..<end {
      out.push(i)
    }
    out
  })

  let list_body = @ui_dsl.for_each(
    fn() { visible_indices.get() },
    // kaguya-vet: allow(KGY002)
    key=fn(idx) { idx },
    fn(idx) {
      let rh = Float::from_double(state.row_height(idx))
      let row_node = if auto_row_height {
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          min_height=@ui_protocol.Size::Px(rh),
          height=@ui_protocol.Size::Auto,
          children=[render_item(idx)],
        )
      } else {
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.layout_dyn(fn() {
              let _ = state.override_version.get()
              let next_h = Float::from_double(state.row_height(idx))
              {
                ..@ui_protocol.LayoutStyle::empty(),
                height: Some(@ui_protocol.Size::Px(next_h)),
              }
            }),
          ]),
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(rh),
          children=[render_item(idx)],
        )
      }
      @ui_protocol.emit_set_semantics(row_node.id(), {
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::ListItem),
      })
      row_node
    },
  )
  @ui_protocol.emit_set_layout(list_body.id(), {
    ..@ui_protocol.LayoutStyle::empty(),
    width: Some(@ui_protocol.Size::Fill),
    align: Some(@ui_protocol.Align::Stretch),
  })

  let scroller = @ui_dsl.scroll_container(
    width~,
    height=@ui_protocol.Size::Px(vp_h),
    scrollbar_mode~,
    test_id?,
    children=[top_spacer, list_body, bottom_spacer],
  )

  // Synchronize programmatic scroll changes (`state.scroll_to_index` / `set_scroll_y` /
  // anchor-row dynamic height compensation) to the engine's Scroll node so the viewport
  // actually moves to `top_spacer` instead of rendering blank spacer space.
  let last_engine_scroll_y : Ref[Double] = Ref(0.0)
  let syncing_to_engine : Ref[Bool] = Ref(false)
  let engine_echoed_y : Ref[Double?] = Ref(None)
  let mounted : Ref[Bool] = Ref(false)
  let push_scroll_to_engine = fn(target_y : Double) -> Unit {
    syncing_to_engine.val = true
    engine_echoed_y.val = None
    last_engine_scroll_y.val = target_y
    @ui_protocol.scroll_to(
      scroller.id(),
      (0.0 : Float),
      Float::from_double(target_y),
      smooth=false,
    )
    syncing_to_engine.val = false
  }
  let _ = @ui_reactive.use_effect(fn() {
    let raw_total = item_count()
    let _ = state.override_version.get()
    let target_y = state.scroll_y.get()
    let total_h = state.total_height(raw_total)
    let max_scroll = if total_h > vp_h.to_double() {
      total_h - vp_h.to_double()
    } else {
      0.0
    }
    let clamped = if target_y < 0.0 {
      0.0
    } else if target_y > max_scroll {
      max_scroll
    } else {
      target_y
    }
    if (clamped - last_engine_scroll_y.val).abs() > 0.5 {
      push_scroll_to_engine(clamped)
      let needs_post_layout = match engine_echoed_y.val {
        Some(echoed) => (echoed - clamped).abs() > 0.5
        None => !mounted.val
      }
      if needs_post_layout {
        @ui_dsl.next_frame(fn() {
          let cur_total = @ui_reactive.untracked(item_count)
          let cur_total_h = state.total_height(cur_total)
          let cur_max = if cur_total_h > vp_h.to_double() {
            cur_total_h - vp_h.to_double()
          } else {
            0.0
          }
          let cur_y = state.scroll_y.peek()
          let cur_clamped = if cur_y < 0.0 {
            0.0
          } else if cur_y > cur_max {
            cur_max
          } else {
            cur_y
          }
          push_scroll_to_engine(cur_clamped)
        })
      }
    }
  })
  @ui_dsl.on_mounted(fn() { mounted.val = true })

  let _ = @ui_reactive.use_effect(fn() {
    let raw_total = item_count()
    let (start, end, _, _) = window.get()
    let total_h = state.total_height(raw_total)
    let can_scroll = total_h > vp_h.to_double() + 0.5
    let meta = "window=\{start}..\{end} total=\{raw_total} can_scroll_y=\{can_scroll}"
    let state_bits = if can_scroll {
      @ui_protocol.A11Y_STATE_CAN_SCROLL_Y
    } else {
      @ui_protocol.A11Y_STATE_NONE
    }
    @ui_protocol.emit_set_semantics(scroller.id(), {
      role: Some(@ui_protocol.A11yRole::List),
      label: if label.length() > 0 {
        Some(label)
      } else {
        None
      },
      value: None,
      description: Some(meta),
      state_bits: Some(state_bits),
    })
  })
  @ui_protocol.register_list_controller(scroller.id(), {
    scroll_to_index: fn(index) {
      let total = @ui_reactive.untracked(item_count)
      let clamped = if index < 0 {
        0
      } else if total > 0 && index >= total {
        total - 1
      } else {
        index
      }
      state.scroll_to_index(clamped)
      true
    },
    scroll_page: fn(down) {
      let step = vp_h.to_double() * 0.85
      let dy = if down { step } else { -step }
      state.scroll_by(dy)
      true
    },
    query: fn(q) {
      match on_agent_query {
        Some(f) => f(q)
        None => []
      }
    },
  })

  let scroll_handler = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Scroll(scroll_y~, ..) => {
        let total = @ui_reactive.untracked(item_count)
        let total_h = state.total_height(total)
        let max_scroll = if total_h > vp_h.to_double() {
          total_h - vp_h.to_double()
        } else {
          0.0
        }
        let target = scroll_y.to_double()
        let clamped = if target < 0.0 {
          0.0
        } else if target > max_scroll {
          max_scroll
        } else {
          target
        }
        last_engine_scroll_y.val = clamped
        if syncing_to_engine.val {
          engine_echoed_y.val = Some(clamped)
        } else {
          state.set_scroll_y(clamped)
        }
      }
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    scroller.id(),
    @ui_protocol.EventKind::Scroll,
    scroll_handler,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(scroll_handler)
    @ui_protocol.unregister_list_controller(scroller.id())
  })
  scroller
}
