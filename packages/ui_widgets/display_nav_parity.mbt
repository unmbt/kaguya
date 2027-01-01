///|
/// Phase 21D (`REQ-KGY-UI-11`) Naive UI Data Display & Navigation Parity Widgets:
/// `progress_circle` (`Circle` / `Dashboard`), multi-level `nav_menu` (`Submenu`,
/// `accordion`, `collapsed` tooltip, `horizontal`, `inverted`), `code_block`
/// (line numbers, wrap, copy button), and `list` / `list_item` / `thing`.

///|
/// Geometry style for `progress_circle`.
#derive(Eq, Debug)
pub(all) enum ProgressCircleType {
  Circle
  Dashboard
}

///|
fn render_progress_arc_rgba(
  size : Int32,
  stroke_px : Double,
  frac : Double,
  fg : @ui_protocol.Color,
  track : @ui_protocol.Color,
  is_dashboard : Bool,
) -> Bytes {
  let buf : Array[Byte] = Array::make(size * size * 4, b'\x00')
  let half = size.to_double() * 0.5
  let raw_r = half - stroke_px * 0.5 - 1.5
  let r = if raw_r < 1.0 { 1.0 } else { raw_r }
  let half_s = stroke_px * 0.5
  let pi = 3.141592653589793
  let two_pi = 6.283185307179586
  // Start angle in standard math coords (0 = +x, +pi/2 = +y down).
  // Circle starts at top (-pi/2) with full 2*pi span.
  // Dashboard starts at bottom-left (+0.75*pi) with 1.5*pi (270 deg) span.
  let start_ang = if is_dashboard { 0.75 * pi } else { -0.5 * pi }
  let total_span = if is_dashboard { 1.5 * pi } else { two_pi }
  let clamped = if frac < 0.0 { 0.0 } else if frac > 1.0 { 1.0 } else { frac }
  let active_span = total_span * clamped
  let clamp01 = fn(v : Double) -> Double {
    if v < 0.0 {
      0.0
    } else if v > 1.0 {
      1.0
    } else {
      v
    }
  }
  let end_ang = start_ang + active_span
  let s_cx = half + r * @math.cos(start_ang)
  let s_cy = half + r * @math.sin(start_ang)
  let e_cx = half + r * @math.cos(end_ang)
  let e_cy = half + r * @math.sin(end_ang)
  let ts_cx = s_cx
  let ts_cy = s_cy
  let te_ang = start_ang + total_span
  let te_cx = half + r * @math.cos(te_ang)
  let te_cy = half + r * @math.sin(te_ang)
  let fr = fg.r.to_double()
  let fg_g = fg.g.to_double()
  let fb = fg.b.to_double()
  let tr = track.r.to_double()
  let tg = track.g.to_double()
  let tb = track.b.to_double()
  for y in 0..<size {
    let py = y.to_double() + 0.5
    let dy = py - half
    for x in 0..<size {
      let px = x.to_double() + 0.5
      let dx = px - half
      let dist = (dx * dx + dy * dy).sqrt()
      let d_ring = (dist - r).abs() - half_s
      let mut rel = @math.atan2(dy, dx) - start_ang
      while rel < 0.0 {
        rel = rel + two_pi
      }
      while rel >= two_pi {
        rel = rel - two_pi
      }
      let d_track = if !is_dashboard || rel <= total_span {
        d_ring
      } else {
        let d1 = ((px - ts_cx) * (px - ts_cx) + (py - ts_cy) * (py - ts_cy)).sqrt() -
          half_s
        let d2 = ((px - te_cx) * (px - te_cx) + (py - te_cy) * (py - te_cy)).sqrt() -
          half_s
        if d1 < d2 {
          d1
        } else {
          d2
        }
      }
      let track_cov = clamp01(0.5 - d_track) * 0.25
      let arc_cov = if clamped <= 0.0001 {
        0.0
      } else if clamped >= 0.9999 && !is_dashboard {
        clamp01(0.5 - d_ring)
      } else if rel <= active_span {
        clamp01(0.5 - d_ring)
      } else {
        let d1 = ((px - s_cx) * (px - s_cx) + (py - s_cy) * (py - s_cy)).sqrt() -
          half_s
        let d2 = ((px - e_cx) * (px - e_cx) + (py - e_cy) * (py - e_cy)).sqrt() -
          half_s
        let dc = if d1 < d2 { d1 } else { d2 }
        clamp01(0.5 - dc)
      }
      let out_a = arc_cov + (1.0 - arc_cov) * track_cov
      if out_a > 0.002 {
        let inv = 1.0 / out_a
        let out_r = (arc_cov * fr + (1.0 - arc_cov) * track_cov * tr) * inv
        let out_g = (arc_cov * fg_g + (1.0 - arc_cov) * track_cov * tg) * inv
        let out_b = (arc_cov * fb + (1.0 - arc_cov) * track_cov * tb) * inv
        let to_b = fn(v : Double) -> Byte {
          let i = (v + 0.5).to_int()
          if i < 0 {
            b'\x00'
          } else if i > 255 {
            b'\xFF'
          } else {
            i.to_byte()
          }
        }
        let off = (y * size + x) * 4
        buf[off] = to_b(out_r)
        buf[off + 1] = to_b(out_g)
        buf[off + 2] = to_b(out_b)
        buf[off + 3] = to_b(out_a * 255.0)
      }
    }
  }
  Bytes::from_array(buf)
}

///|
/// Naive UI `NProgress` in `Circle` or `Dashboard` (270° gauge) geometry, rendered
/// via analytic anti-aliased RGBA arc with semantic `ProgressStatus` and center indicator.
pub fn progress_circle(
  value : () -> Float,
  max~ : Float = 100.0,
  size~ : Float = 96.0,
  stroke_width~ : Float = 7.0,
  circle_type~ : ProgressCircleType = ProgressCircleType::Circle,
  status~ : ProgressStatus = ProgressStatus::Default,
  show_indicator~ : Bool = true,
  indicator? : (Float) -> @ui_dsl.Node,
  indicator_dyn? : () -> @ui_dsl.Node,
  label~ : String = "Progress",
  test_id? : String,
) -> @ui_dsl.Node {
  let eff_size = if size < (32.0 : Float) { (32.0 : Float) } else { size }
  let raw_bmp = (eff_size * (2.0 : Float) + (0.5 : Float)).to_int()
  let bmp_px = if raw_bmp > 256 {
    256
  } else if raw_bmp < 32 {
    32
  } else {
    raw_bmp
  }
  let bmp_scale = bmp_px.to_double() / eff_size.to_double()
  let bmp_stroke = stroke_width.to_double() * bmp_scale
  let denom = if max > (0.0001 : Float) { max } else { (1.0 : Float) }
  let is_dash = circle_type == ProgressCircleType::Dashboard
  let color_for = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match status {
      Default => t.accent_primary
      Info => t.info
      Success => t.success
      Warning => t.warning
      Error => t.danger
    }
  }
  let t0 = @ui_dsl.use_theme_peek()
  let init_frac_f = clamp_f32(@ui_reactive.untracked(value) / denom, 0.0, 1.0)
  let init_frac = init_frac_f.to_double()
  let init_rgba = render_progress_arc_rgba(
    bmp_px,
    bmp_stroke,
    init_frac,
    color_for(t0),
    t0.text_muted,
    is_dash,
  )
  let stable_id = @ui_protocol.hash_rgba_image(bmp_px, bmp_px, init_rgba)
  let arc_img = @ui_dsl.image_rgba(
    init_rgba,
    img_width=bmp_px,
    img_height=bmp_px,
    image_id=stable_id,
    width=@ui_protocol.Size::Px(eff_size),
    height=@ui_protocol.Size::Px(eff_size),
  )
  let init_pct_key = (init_frac_f * (200.0 : Float) + (0.5 : Float)).to_int()
  let last_pct : Ref[Int32] = Ref(init_pct_key)
  let last_fg : Ref[@ui_protocol.Color] = Ref(color_for(t0))
  let last_track : Ref[@ui_protocol.Color] = Ref(t0.text_muted)
  let _ = @ui_reactive.use_effect(fn() {
    let t = @ui_dsl.use_theme()
    let fg = color_for(t)
    let frac = clamp_f32(value() / denom, 0.0, 1.0)
    let pct_key = (frac * (200.0 : Float) + (0.5 : Float)).to_int()
    if pct_key != last_pct.val ||
      fg != last_fg.val ||
      t.text_muted != last_track.val {
      last_pct.val = pct_key
      last_fg.val = fg
      last_track.val = t.text_muted
      let next_rgba = render_progress_arc_rgba(
        bmp_px,
        bmp_stroke,
        frac.to_double(),
        fg,
        t.text_muted,
        is_dash,
      )
      // Reuse stable_id so the engine updates the RGBA texture in-place with zero cache bloat.
      @ui_protocol.emit_set_image(
        arc_img.id(),
        stable_id,
        bmp_px,
        bmp_px,
        next_rgba,
      )
    }
  })
  let kids : Array[@ui_dsl.Node] = [arc_img]
  if show_indicator {
    let center_node = match indicator_dyn {
      Some(render_dyn) => render_dyn()
      None =>
        match indicator {
          Some(render_ind) => render_ind(@ui_reactive.untracked(value))
          None => {
            let pct_txt = @ui_dsl.text_dyn(
              fn() {
                let pct = (clamp_f32(value() / denom, 0.0, 1.0) *
                (100.0 : Float) +
                (0.5 : Float)).to_int()
                "\{pct}%"
              },
              size=eff_size * (0.20 : Float),
              weight=@ui_protocol.FontWeight::SemiBold,
              color=t0.text_primary,
              align=@ui_protocol.TextAlign::Center,
            )
            @ui_dsl.bind_text_style(pct_txt, fn() {
              let t = @ui_dsl.use_theme()
              {
                font_size: eff_size * (0.20 : Float),
                weight: @ui_protocol.FontWeight::SemiBold,
                color: t.text_primary,
                align: @ui_protocol.TextAlign::Center,
                monospace: false,
              }
            })
            pct_txt
          }
        }
    }
    kids.push(
      @ui_dsl.row(
        position=@ui_protocol.PositionMode::Absolute,
        top=0.0,
        right=0.0,
        bottom=0.0,
        left=0.0,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        children=[center_node],
      ),
    )
  }
  let root = @ui_dsl.row(
    position=@ui_protocol.PositionMode::Relative,
    width=@ui_protocol.Size::Px(eff_size),
    height=@ui_protocol.Size::Px(eff_size),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    test_id?,
    children=kids,
  )
  let _ = @ui_reactive.use_effect(fn() {
    let pct = (clamp_f32(value() / denom, 0.0, 1.0) * (100.0 : Float) +
    (0.5 : Float)).to_int()
    @ui_protocol.emit_set_semantics(root.id(), {
      role: Some(@ui_protocol.A11yRole::ProgressBar),
      label: Some(label),
      value: Some("\{pct}%"),
      description: None,
      state_bits: Some(@ui_protocol.A11Y_STATE_NONE),
    })
  })
  root
}

///|
/// Recursive navigation menu item descriptor for `nav_menu` (`NMenu`).
pub(all) struct NavMenuItem {
  id : String
  label : String
  icon : String
  disabled : Bool
  children : Array[NavMenuItem]
}

///|
/// Construct a `NavMenuItem` (leaf or submenu parent).
pub fn NavMenuItem::new(
  id~ : String,
  label~ : String,
  icon~ : String = "",
  disabled~ : Bool = false,
  children~ : Array[NavMenuItem] = [],
) -> NavMenuItem {
  { id, label, icon, disabled, children, }
}

///|
/// Naive UI `NMenu`: multi-level navigation menu supporting nested collapsible `Submenu`s,
/// exclusive `accordion` mode, icon-only `collapsed` mode with hover `tooltip`,
/// `horizontal` top bar layout, and dark `inverted` surface.
pub fn nav_menu(
  items : Array[NavMenuItem],
  selected : @ui_reactive.Signal[String],
  expanded? : @ui_reactive.Signal[Array[String]],
  accordion~ : Bool = false,
  collapsed~ : Bool = false,
  horizontal~ : Bool = false,
  inverted~ : Bool = false,
  indent~ : Float = 18.0,
  width~ : Float = 220.0,
  test_id? : String,
  on_select~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let base_tid = match test_id {
    Some(p) => p
    None => "nav-menu"
  }
  let exp_sig = match expanded {
    Some(s) => s
    None => @ui_reactive.use_signal([])
  }
  let is_expanded = fn(id : String) -> Bool { exp_sig.get().contains(id) }
  let toggle_expand = fn(id : String) {
    let cur = exp_sig.peek()
    if cur.contains(id) {
      let next : Array[String] = []
      for x in cur {
        if x != id {
          next.push(x)
        }
      }
      exp_sig.set(next)
    } else if accordion {
      exp_sig.set([id])
    } else {
      let next = cur.copy()
      next.push(id)
      exp_sig.set(next)
    }
  }
  let resolve_surface = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    if inverted {
      @ui_protocol.Color::hex(0x001529U)
    } else {
      t.bg_surface
    }
  }
  let resolve_fg = fn(
    t : @ui_dsl.ThemeTokens,
    sel : Bool,
    dis : Bool,
  ) -> @ui_protocol.Color {
    if dis {
      if inverted {
        @ui_protocol.Color::rgba(255, 255, 255, 0.35)
      } else {
        t.text_muted
      }
    } else if sel {
      if inverted {
        @ui_protocol.Color::hex(0xFFFFFFU)
      } else {
        t.accent_primary
      }
    } else if inverted {
      @ui_protocol.Color::rgba(255, 255, 255, 0.78)
    } else {
      t.text_primary
    }
  }
  fn render_item(item : NavMenuItem, depth : Int32) -> @ui_dsl.Node {
    let has_kids = !item.children.is_empty()
    let hov = @ui_reactive.use_signal(false)
    let is_sel = fn() { selected.get() == item.id }
    let t0 = @ui_dsl.use_theme_peek()
    let pad_left : Float = if horizontal || collapsed {
      (12.0 : Float)
    } else {
      (12.0 : Float) + Float::from_int(depth) * indent
    }
    let row_kids : Array[@ui_dsl.Node] = []
    if !item.icon.is_empty() {
      let ic = @ui_dsl.text(
        item.icon,
        size=14.0,
        color=resolve_fg(t0, selected.peek() == item.id, item.disabled),
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(ic, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 14.0,
          weight: @ui_protocol.FontWeight::Medium,
          color: resolve_fg(t, is_sel(), item.disabled),
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      row_kids.push(ic)
    } else if collapsed {
      let mut mono = "•"
      for ch in item.label {
        let sb = StringBuilder()
        sb.write_char(ch)
        mono = sb.to_string()
        break
      }
      let mono_txt = @ui_dsl.text(
        mono,
        size=13.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=resolve_fg(t0, selected.peek() == item.id, item.disabled),
      )
      @ui_dsl.bind_text_style(mono_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 13.0,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: resolve_fg(t, is_sel(), item.disabled),
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      row_kids.push(mono_txt)
    }
    if !collapsed {
      let lbl = @ui_dsl.text(
        item.label,
        size=13.5,
        weight=if selected.peek() == item.id {
          @ui_protocol.FontWeight::SemiBold
        } else {
          @ui_protocol.FontWeight::Regular
        },
        color=resolve_fg(t0, selected.peek() == item.id, item.disabled),
        overflow=@ui_protocol.TextOverflow::Ellipsis,
      )
      @ui_dsl.bind_text_style(lbl, fn() {
        let t = @ui_dsl.use_theme()
        let sel = is_sel()
        {
          font_size: 13.5,
          weight: if sel {
            @ui_protocol.FontWeight::SemiBold
          } else {
            @ui_protocol.FontWeight::Regular
          },
          color: resolve_fg(t, sel, item.disabled),
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      row_kids.push(
        @ui_dsl.row(
          flex_grow=if horizontal { (0.0 : Float) } else { (1.0 : Float) },
          min_width=@ui_protocol.Size::Px(0.0),
          children=[lbl],
        ),
      )
      if has_kids && !horizontal {
        let chev = @ui_dsl.text_dyn(
          fn() { if is_expanded(item.id) { "▾" } else { "▸" } },
          size=12.0,
          color=resolve_fg(t0, false, item.disabled),
        )
        @ui_dsl.bind_text_style(chev, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 12.0,
            weight: @ui_protocol.FontWeight::Regular,
            color: resolve_fg(t, false, item.disabled),
            align: @ui_protocol.TextAlign::Center,
            monospace: false,
          }
        })
        row_kids.push(chev)
      }
    }
    let item_row = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        if horizontal {
          @ui_dsl.pad_xy(12.0, 8.0)
        } else {
          @ui_dsl.pad_edge(
            @ui_protocol.Edge::only(
              top=8.0,
              bottom=8.0,
              left=pad_left,
              right=12.0,
            ),
          )
        },
        if horizontal {
          @ui_dsl.width(@ui_protocol.Size::Auto)
        } else {
          @ui_dsl.w_fill()
        },
        @ui_dsl.gap(8.0),
        @ui_dsl.radius(6.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(
          if collapsed {
            @ui_protocol.Justify::Center
          } else {
            @ui_protocol.Justify::Start
          },
        ),
        @ui_dsl.cursor(
          if item.disabled {
            @ui_protocol.CursorIcon::NotAllowed
          } else {
            @ui_protocol.CursorIcon::Pointer
          },
        ),
        @ui_dsl.animate(@ui_dsl.motion_color_transition()),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if item.disabled {
            @ui_protocol.Color::rgba(0, 0, 0, 0.0)
          } else if is_sel() {
            if inverted {
              t.accent_primary
            } else {
              widget_color_alpha(t.accent_primary, 0.14)
            }
          } else if hov.get() {
            if inverted {
              @ui_protocol.Color::rgba(255, 255, 255, 0.08)
            } else {
              t.bg_surface_secondary
            }
          } else {
            @ui_protocol.Color::rgba(0, 0, 0, 0.0)
          }
        }),
      ]),
      opacity?=if item.disabled { Some((0.45 : Float)) } else { None },
      test_id="\{base_tid}-item-\{item.id}",
      children=row_kids,
    )
    let _ = @ui_reactive.use_effect(fn() {
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if item.disabled {
        bits = bits | @ui_protocol.A11Y_STATE_DISABLED
      }
      if is_sel() {
        bits = bits | @ui_protocol.A11Y_STATE_SELECTED
      }
      if has_kids && is_expanded(item.id) {
        bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
      }
      @ui_protocol.emit_set_semantics(item_row.id(), {
        role: Some(@ui_protocol.A11yRole::MenuItem),
        label: Some(item.label),
        value: Some(item.id),
        description: None,
        state_bits: Some(bits),
      })
    })
    if !item.disabled {
      let activate = fn() {
        if has_kids && !collapsed && !horizontal {
          toggle_expand(item.id)
        } else if !has_kids {
          selected.set(item.id)
          on_select(item.id)
        }
      }
      let hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerEnter,
            ..
          ) => hov.set(true)
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerLeave,
            ..
          ) => hov.set(false)
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => activate()
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) =>
            if key_code == @ui_protocol.KEY_ENTER ||
              key_code == @ui_protocol.KEY_SPACE {
              activate()
            }
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        item_row.id(),
        @ui_protocol.EventKind::PointerEnter,
        hid,
      )
      @ui_protocol.emit_bind_event(
        item_row.id(),
        @ui_protocol.EventKind::PointerLeave,
        hid,
      )
      @ui_protocol.emit_bind_event(
        item_row.id(),
        @ui_protocol.EventKind::Click,
        hid,
      )
      @ui_protocol.emit_bind_event(
        item_row.id(),
        @ui_protocol.EventKind::KeyDown,
        hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
    }
    let wrapped = if has_kids && (collapsed || horizontal) {
      let fly_open = @ui_reactive.use_signal(false)
      popover(
        trigger=fn() { item_row },
        content=fn() {
          let pop_rows : Array[@ui_dsl.Node] = []
          for ch in item.children {
            let child_item = ch
            let ch_hov = @ui_reactive.use_signal(false)
            let ch_sel = fn() { selected.get() == child_item.id }
            let ch_lbl = @ui_dsl.text(
              child_item.label,
              size=13.0,
              color=resolve_fg(
                t0,
                selected.peek() == child_item.id,
                child_item.disabled,
              ),
            )
            @ui_dsl.bind_text_style(ch_lbl, fn() {
              let t = @ui_dsl.use_theme()
              {
                font_size: 13.0,
                weight: if ch_sel() {
                  @ui_protocol.FontWeight::SemiBold
                } else {
                  @ui_protocol.FontWeight::Regular
                },
                color: resolve_fg(t, ch_sel(), child_item.disabled),
                align: @ui_protocol.TextAlign::Left,
                monospace: false,
              }
            })
            let ch_row = @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.pad_xy(10.0, 6.0),
                @ui_dsl.radius(5.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.cursor(
                  if child_item.disabled {
                    @ui_protocol.CursorIcon::NotAllowed
                  } else {
                    @ui_protocol.CursorIcon::Pointer
                  },
                ),
                @ui_dsl.bg_dyn(fn() {
                  let t = @ui_dsl.use_theme()
                  if child_item.disabled {
                    @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                  } else if ch_sel() {
                    if inverted {
                      t.accent_primary
                    } else {
                      widget_color_alpha(t.accent_primary, 0.14)
                    }
                  } else if ch_hov.get() {
                    if inverted {
                      @ui_protocol.Color::rgba(255, 255, 255, 0.08)
                    } else {
                      t.bg_surface_secondary
                    }
                  } else {
                    @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                  }
                }),
              ]),
              test_id="\{base_tid}-item-\{child_item.id}",
              children=[ch_lbl],
            )
            if !child_item.disabled {
              let ch_hid = @ui_protocol.register_handler(fn(ev) {
                match ev {
                  @ui_protocol.EventFrame::Pointer(
                    kind=@ui_protocol.EventKind::PointerEnter,
                    ..
                  ) => ch_hov.set(true)
                  @ui_protocol.EventFrame::Pointer(
                    kind=@ui_protocol.EventKind::PointerLeave,
                    ..
                  ) => ch_hov.set(false)
                  @ui_protocol.EventFrame::Pointer(
                    kind=@ui_protocol.EventKind::Click,
                    ..
                  ) => {
                    selected.set(child_item.id)
                    on_select(child_item.id)
                    fly_open.set(false)
                  }
                  _ => ()
                }
              })
              @ui_protocol.emit_bind_event(
                ch_row.id(),
                @ui_protocol.EventKind::PointerEnter,
                ch_hid,
              )
              @ui_protocol.emit_bind_event(
                ch_row.id(),
                @ui_protocol.EventKind::PointerLeave,
                ch_hid,
              )
              @ui_protocol.emit_bind_event(
                ch_row.id(),
                @ui_protocol.EventKind::Click,
                ch_hid,
              )
              @ui_reactive.on_cleanup(fn() {
                @ui_protocol.unregister_handler(ch_hid)
              })
            }
            pop_rows.push(ch_row)
          }
          @ui_dsl.column(
            width=@ui_protocol.Size::Px(168.0),
            gap=2.0,
            test_id="\{base_tid}-sub-\{item.id}",
            children=pop_rows,
          )
        },
        open=fly_open,
        trigger_mode=PopoverTrigger::Hover,
        placement=if collapsed {
          @ui_base.FloatingPlacement::Right
        } else {
          @ui_base.FloatingPlacement::BottomStart
        },
        show_arrow=false,
      )
    } else if collapsed {
      tooltip(item.label, item_row, placement=@ui_base.FloatingPlacement::Right)
    } else {
      item_row
    }
    if !has_kids || collapsed || horizontal {
      return wrapped
    }
    let sub_node = @ui_dsl.show(fn() { is_expanded(item.id) }, fn() {
      let child_nodes : Array[@ui_dsl.Node] = []
      for ch in item.children {
        child_nodes.push(render_item(ch, depth + 1))
      }
      @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        gap=2.0,
        test_id="\{base_tid}-sub-\{item.id}",
        children=child_nodes,
      )
    })
    @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=2.0, children=[
      wrapped, sub_node,
    ])
  }
  let top_nodes : Array[@ui_dsl.Node] = []
  for it in items {
    top_nodes.push(render_item(it, 0))
  }
  let root_node = if horizontal {
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.pad_xy(8.0, 4.0),
        @ui_dsl.gap(4.0),
        @ui_dsl.radius(8.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.bg_dyn(fn() { resolve_surface(@ui_dsl.use_theme()) }),
        @ui_dsl.border_dyn(fn() {
          ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
        }),
      ]),
      test_id?,
      children=top_nodes,
    )
  } else {
    @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(if collapsed { (56.0 : Float) } else { width }),
        @ui_dsl.pad(6.0),
        @ui_dsl.gap(2.0),
        @ui_dsl.radius(8.0),
        @ui_dsl.bg_dyn(fn() { resolve_surface(@ui_dsl.use_theme()) }),
        @ui_dsl.border_dyn(fn() {
          ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
        }),
      ]),
      test_id?,
      children=top_nodes,
    )
  }
  @ui_protocol.emit_set_semantics(root_node.id(), {
    ..@ui_protocol.A11yProps::empty(),
    role: Some(@ui_protocol.A11yRole::Menu),
  })
  root_node
}

///|
/// Naive UI `NCode`: lightweight display-only monospace code block with optional
/// `language` badge, `show_line_numbers`, `word_wrap`, and one-click copy button.
pub fn code_block(
  code : String,
  language~ : String = "",
  show_line_numbers~ : Bool = false,
  word_wrap~ : Bool = false,
  copyable~ : Bool = true,
  font_size~ : Float = 12.5,
  test_id? : String,
) -> @ui_dsl.Node {
  let base_tid = match test_id {
    Some(p) => p
    None => "code-block"
  }
  let t0 = @ui_dsl.use_theme_peek()
  let copied = @ui_reactive.use_signal(false)
  let header_children : Array[@ui_dsl.Node] = []
  if !language.is_empty() {
    let lang_txt = @ui_dsl.text(
      language,
      size=11.0,
      weight=@ui_protocol.FontWeight::SemiBold,
      color=t0.text_muted,
      monospace=true,
    )
    @ui_dsl.bind_text_style(lang_txt, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 11.0,
        weight: @ui_protocol.FontWeight::SemiBold,
        color: t.text_muted,
        align: @ui_protocol.TextAlign::Left,
        monospace: true,
      }
    })
    header_children.push(lang_txt)
  } else {
    header_children.push(@ui_dsl.row(children=[]))
  }
  if copyable {
    let copy_lbl = @ui_dsl.text_dyn(
      fn() { if copied.get() { "Copied ✓" } else { "Copy" } },
      size=11.5,
      weight=@ui_protocol.FontWeight::Medium,
      color=t0.text_secondary,
    )
    @ui_dsl.bind_text_style(copy_lbl, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 11.5,
        weight: @ui_protocol.FontWeight::Medium,
        color: if copied.get() {
          t.success
        } else {
          t.text_secondary
        },
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let copy_btn = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.pad_xy(8.0, 3.0),
        @ui_dsl.radius(4.0),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        @ui_dsl.border_dyn(fn() {
          ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
        }),
      ]),
      test_id="\{base_tid}-copy",
      children=[copy_lbl],
    )
    header_children.push(
      @ui_base.headless_button(copy_btn, "Copy code", on_press=fn() {
        @ui_protocol.clipboard_set_text(code)
        copied.set(true)
      }),
    )
  }
  let code_body : @ui_dsl.Node = if show_line_numbers {
    let lines : Array[String] = []
    for part in code.split("\n") {
      lines.push(part.to_owned())
    }
    let line_rows : Array[@ui_dsl.Node] = []
    for i in 0..<lines.length() {
      let num_txt = @ui_dsl.text(
        "\{i + 1}",
        size=font_size,
        color=t0.text_muted,
        monospace=true,
        align=@ui_protocol.TextAlign::Right,
      )
      @ui_dsl.bind_text_style(num_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size,
          weight: @ui_protocol.FontWeight::Regular,
          color: t.text_muted,
          align: @ui_protocol.TextAlign::Right,
          monospace: true,
        }
      })
      let src_txt = @ui_dsl.text(
        lines[i],
        size=font_size,
        color=t0.text_primary,
        monospace=true,
        overflow=if word_wrap {
          @ui_protocol.TextOverflow::Wrap
        } else {
          @ui_protocol.TextOverflow::Clip
        },
      )
      @ui_dsl.bind_text_style(src_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size,
          weight: @ui_protocol.FontWeight::Regular,
          color: t.text_primary,
          align: @ui_protocol.TextAlign::Left,
          monospace: true,
        }
      })
      line_rows.push(
        @ui_dsl.row(width=@ui_protocol.Size::Fill, gap=12.0, children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Px(28.0),
            justify=@ui_protocol.Justify::End,
            children=[num_txt],
          ),
          @ui_dsl.row(flex_grow=1.0, min_width=@ui_protocol.Size::Px(0.0), children=[
            src_txt,
          ]),
        ]),
      )
    }
    @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=2.0, children=line_rows)
  } else {
    let src = @ui_dsl.text(
      code,
      size=font_size,
      color=t0.text_primary,
      monospace=true,
      overflow=if word_wrap {
        @ui_protocol.TextOverflow::Wrap
      } else {
        @ui_protocol.TextOverflow::Clip
      },
    )
    @ui_dsl.bind_text_style(src, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_primary,
        align: @ui_protocol.TextAlign::Left,
        monospace: true,
      }
    })
    src
  }
  let children : Array[@ui_dsl.Node] = []
  if !language.is_empty() || copyable {
    children.push(
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        padding=@ui_protocol.Edge::only(bottom=6.0),
        children=header_children,
      ),
    )
  }
  children.push(code_body)
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad(12.0),
      @ui_dsl.gap(4.0),
      @ui_dsl.radius(8.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() {
        ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
      }),
    ]),
    test_id?,
    children~,
  )
}

///|
/// Naive UI `NListItem`: structured row with optional `prefix` and `suffix` slots.
pub fn list_item(
  children : Array[@ui_dsl.Node],
  prefix? : () -> @ui_dsl.Node,
  suffix? : () -> @ui_dsl.Node,
  hoverable~ : Bool = false,
  on_click? : () -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let hov = @ui_reactive.use_signal(false)
  let row_kids : Array[@ui_dsl.Node] = []
  if prefix is Some(pf) {
    row_kids.push(pf())
  }
  row_kids.push(
    @ui_dsl.column(
      flex_grow=1.0,
      min_width=@ui_protocol.Size::Px(0.0),
      gap=4.0,
      children~,
    ),
  )
  if suffix is Some(sf) {
    row_kids.push(sf())
  }
  let node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad_xy(16.0, 12.0),
      @ui_dsl.gap(12.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.cursor(
        if on_click is Some(_) {
          @ui_protocol.CursorIcon::Pointer
        } else {
          @ui_protocol.CursorIcon::Default
        },
      ),
      @ui_dsl.animate(@ui_dsl.motion_color_transition()),
      @ui_dsl.bg_dyn(fn() {
        if hoverable && hov.get() {
          @ui_dsl.use_theme().bg_surface_secondary
        } else {
          @ui_protocol.Color::rgba(0, 0, 0, 0.0)
        }
      }),
    ]),
    test_id?,
    children=row_kids,
  )
  if hoverable || on_click is Some(_) {
    let hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hov.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hov.set(false)
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          if on_click is Some(cb) {
            cb()
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerEnter,
      hid,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerLeave,
      hid,
    )
    if on_click is Some(_) {
      @ui_protocol.emit_bind_event(
        node.id(),
        @ui_protocol.EventKind::Click,
        hid,
      )
    }
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  }
  node
}

///|
/// Naive UI `NList`: structured list container with optional `header`, `footer`,
/// `bordered` frame, and automatic row hairlines (`show_divider`).
pub fn list(
  children : Array[@ui_dsl.Node],
  header? : () -> @ui_dsl.Node,
  footer? : () -> @ui_dsl.Node,
  bordered~ : Bool = true,
  show_divider~ : Bool = true,
  test_id? : String,
) -> @ui_dsl.Node {
  let rows : Array[@ui_dsl.Node] = []
  if header is Some(hf) {
    rows.push(
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        padding=@ui_protocol.Edge::symmetric(vertical=10.0, horizontal=16.0),
        children=[hf()],
      ),
    )
    if show_divider {
      rows.push(divider())
    }
  }
  for i in 0..<children.length() {
    if i > 0 && show_divider {
      rows.push(divider())
    }
    rows.push(children[i])
  }
  if footer is Some(ff) {
    if show_divider {
      rows.push(divider())
    }
    rows.push(
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        padding=@ui_protocol.Edge::symmetric(vertical=10.0, horizontal=16.0),
        children=[ff()],
      ),
    )
  }
  let props : Array[@ui_dsl.StyleProp] = [
    @ui_dsl.w_fill(),
    @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
    @ui_dsl.clip_overflow(),
    @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
  ]
  if bordered {
    props.push(
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
    )
  }
  @ui_dsl.column(style=@ui_dsl.Style::of(props), test_id?, children=rows)
}

///|
/// Naive UI `NThing`: versatile media-object block (`avatar`, `header`, `header_extra`,
/// `description`, `content`, `footer`, `action`) commonly used inside `list_item`.
pub fn thing(
  avatar_slot? : () -> @ui_dsl.Node,
  header? : () -> @ui_dsl.Node,
  header_extra? : () -> @ui_dsl.Node,
  description? : () -> @ui_dsl.Node,
  content? : () -> @ui_dsl.Node,
  footer? : () -> @ui_dsl.Node,
  action? : () -> @ui_dsl.Node,
  test_id? : String,
) -> @ui_dsl.Node {
  let body_rows : Array[@ui_dsl.Node] = []
  if header is Some(_) || header_extra is Some(_) {
    let hdr_kids : Array[@ui_dsl.Node] = []
    if header is Some(hf) {
      hdr_kids.push(hf())
    }
    if header_extra is Some(he) {
      hdr_kids.push(he())
    }
    body_rows.push(
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        gap=8.0,
        children=hdr_kids,
      ),
    )
  }
  if description is Some(df) {
    body_rows.push(df())
  }
  if content is Some(cf) {
    body_rows.push(
      @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        padding=@ui_protocol.Edge::only(top=4.0),
        children=[cf()],
      ),
    )
  }
  if footer is Some(ff) {
    body_rows.push(
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        padding=@ui_protocol.Edge::only(top=6.0),
        gap=8.0,
        align=@ui_protocol.Align::Center,
        children=[ff()],
      ),
    )
  }
  if action is Some(af) {
    body_rows.push(
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        padding=@ui_protocol.Edge::only(top=6.0),
        gap=8.0,
        align=@ui_protocol.Align::Center,
        children=[af()],
      ),
    )
  }
  let outer : Array[@ui_dsl.Node] = []
  if avatar_slot is Some(av) {
    outer.push(av())
  }
  outer.push(
    @ui_dsl.column(
      flex_grow=1.0,
      min_width=@ui_protocol.Size::Px(0.0),
      gap=4.0,
      children=body_rows,
    ),
  )
  @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    gap=12.0,
    align=@ui_protocol.Align::Start,
    test_id?,
    children=outer,
  )
}
