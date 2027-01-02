///|
/// Visual emphasis variants for `badge` pills.
#derive(Eq, Debug)
pub(all) enum BadgeVariant {
  Neutral
  Accent
  Info
  Success
  Warning
  Danger
}

///|
fn clamp_f32(v : Float, lo : Float, hi : Float) -> Float {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn format_slider_value(v : Float) -> String {
  let rounded = (v +
  (if v >= (0.0 : Float) { (0.5 : Float) } else { (-0.5 : Float) })).to_int()
  let diff = v - Float::from_int(rounded)
  let abs_diff = if diff < (0.0 : Float) { -diff } else { diff }
  if abs_diff < (0.005 : Float) {
    rounded.to_string()
  } else {
    let scaled = (v * (100.0 : Float) +
    (if v >= (0.0 : Float) { (0.5 : Float) } else { (-0.5 : Float) })).to_int()
    let whole = scaled / 100
    let rem = scaled % 100
    let abs_rem = if rem < 0 { -rem } else { rem }
    if abs_rem < 10 {
      "\{whole}.0\{abs_rem}"
    } else {
      "\{whole}.\{abs_rem}"
    }
  }
}

///|
/// Theme-reactive elevated surface container (`card`) with Naive UI structured slots
/// (`title`, `header_extra`, `cover`, `footer`, `action`), `size`, `hoverable`,
/// `closable`, `bordered`, `segmented`, and `embedded` variants.
pub fn card(
  padding? : @ui_protocol.Edge,
  gap~ : Float = 12.0,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  elevated~ : Bool = false,
  title? : String,
  header_extra? : () -> @ui_dsl.Node,
  cover? : () -> @ui_dsl.Node,
  footer? : () -> @ui_dsl.Node,
  action? : () -> @ui_dsl.Node,
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  hoverable~ : Bool = false,
  closable~ : Bool = false,
  on_close? : () -> Unit,
  bordered~ : Bool = true,
  segmented~ : Bool = false,
  embedded~ : Bool = false,
  test_id? : String,
  children~ : Array[@ui_dsl.Node] = [],
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let hovered = @ui_reactive.use_signal(false)
  let eff_pad = match padding {
    Some(p) => p
    None =>
      match size {
        Tiny => @ui_protocol.Edge::all(10.0)
        Small => @ui_protocol.Edge::all(12.0)
        Medium => @ui_protocol.Edge::all(16.0)
        Large => @ui_protocol.Edge::all(22.0)
      }
  }
  // In Naive UI (`n-card--embedded`), embedded cards use a recessed/tinted surface
  // without a border or drop shadow unless hovered with `hoverable=true`.
  let show_border = bordered && !embedded
  let eff_elevated = elevated && !embedded
  let base_shadow : @ui_protocol.BoxShadow? = if eff_elevated {
    Some(
      @ui_protocol.BoxShadow::new(
        offset_y=6.0,
        blur=18.0,
        color=@ui_protocol.Color::rgba(15, 23, 42, 0.16),
      ),
    )
  } else {
    None
  }
  let hover_shadow = @ui_protocol.BoxShadow::new(
    offset_y=8.0,
    blur=22.0,
    color=@ui_protocol.Color::rgba(15, 23, 42, 0.22),
  )
  let has_slots = title is Some(_) ||
    header_extra is Some(_) ||
    cover is Some(_) ||
    footer is Some(_) ||
    action is Some(_) ||
    closable
  let card_children : Array[@ui_dsl.Node] = if !has_slots {
    children
  } else {
    let out : Array[@ui_dsl.Node] = []
    if cover is Some(render_cover) {
      out.push(render_cover())
    }
    if title is Some(_) || header_extra is Some(_) || closable {
      let hdr_right : Array[@ui_dsl.Node] = []
      if header_extra is Some(render_extra) {
        hdr_right.push(render_extra())
      }
      if closable {
        let close_tid = test_id.map(fn(p) { "\{p}-close" })
        hdr_right.push(
          button(
            "×",
            variant=ButtonVariant::Ghost,
            size=@ui_dsl.ControlSize::Tiny,
            test_id?=close_tid,
            on_click=fn() { if on_close is Some(cb) { cb() } },
          ),
        )
      }
      let hdr_left = match title {
        Some(ttl) => {
          let t_node = @ui_dsl.text(
            ttl,
            size=size.font_size(t0) + (1.5 : Float),
            weight=@ui_protocol.FontWeight::SemiBold,
            color=t0.text_primary,
          )
          @ui_dsl.bind_text_style(t_node, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: size.font_size(t) + (1.5 : Float),
              weight: @ui_protocol.FontWeight::SemiBold,
              color: t.text_primary,
              align: @ui_protocol.TextAlign::Left,
              monospace: false,
            }
          })
          t_node
        }
        None => @ui_dsl.column(children=[])
      }
      out.push(
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          gap=8.0,
          children=[
            hdr_left,
            @ui_dsl.row(
              gap=6.0,
              align=@ui_protocol.Align::Center,
              children=hdr_right,
            ),
          ],
        ),
      )
      if segmented {
        out.push(divider())
      }
    }
    for ch in children {
      out.push(ch)
    }
    if footer is Some(render_footer) {
      if segmented {
        out.push(divider())
      }
      out.push(render_footer())
    }
    if action is Some(render_action) {
      out.push(divider())
      out.push(
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          padding=@ui_protocol.Edge::only(top=4.0),
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::End,
          gap=8.0,
          children=[render_action()],
        ),
      )
    }
    out
  }
  let resolve_bg = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    if embedded {
      if t.mode == @ui_dsl.ThemeMode::Light {
        @ui_protocol.Color::hex(0xFAFAFCU)
      } else {
        t.bg_surface_secondary
      }
    } else if eff_elevated {
      t.bg_surface_elevated
    } else {
      t.bg_surface
    }
  }
  let node = @ui_dsl.column(
    gap~,
    padding=eff_pad,
    width~,
    height~,
    bg=resolve_bg(t0),
    radius=t0.radius_lg,
    border_width=if show_border { (1.0 : Float) } else { (0.0 : Float) },
    border_color=t0.border,
    shadow?=base_shadow,
    animate=@ui_dsl.theme_transition(),
    test_id?,
    children=card_children,
  )
  @ui_dsl.bind_visual_style(node, fn() {
    let t = @ui_dsl.use_theme()
    let is_hov = hoverable && hovered.get()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(resolve_bg(t)),
      radius: Some(t.radius_lg),
      border_width: Some(
        if show_border {
          (1.0 : Float)
        } else {
          (0.0 : Float)
        },
      ),
      border_color: Some(if is_hov { t.border_strong } else { t.border }),
      shadow: if is_hov {
        Some(hover_shadow)
      } else {
        base_shadow
      },
    }
  })
  if hoverable {
    let hid = @ui_protocol.register_handler(fn(ev) {
      match ev {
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
      node.id(),
      @ui_protocol.EventKind::PointerEnter,
      hid,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerLeave,
      hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  }
  node
}

///|
/// Compact status pill badge with theme-aware semantic variants.
pub fn badge(
  label : String,
  variant~ : BadgeVariant = Neutral,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let resolve_colors = fn(
    t : @ui_dsl.ThemeTokens,
  ) -> (@ui_protocol.Color, @ui_protocol.Color) {
    match variant {
      Neutral => (t.bg_surface_secondary, t.text_secondary)
      Accent => (t.accent_primary, t.text_on_accent)
      Info => (t.info, t.text_on_accent)
      Success => (t.success, t.text_on_accent)
      Warning => (t.warning, t.text_on_accent)
      Danger => (t.danger, t.text_on_accent)
    }
  }
  let (bg0, fg0) = resolve_colors(t0)
  let txt = @ui_dsl.text(
    label,
    size=12.0,
    weight=@ui_protocol.FontWeight::SemiBold,
    color=fg0,
    animate=@ui_dsl.theme_transition(),
  )
  let node = @ui_dsl.row(
    padding=@ui_protocol.Edge::symmetric(vertical=3.0, horizontal=10.0),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    bg=bg0,
    radius=999.0,
    animate=@ui_dsl.theme_transition(),
    test_id?,
    children=[txt],
  )
  @ui_dsl.bind_visual_style(node, fn() {
    let (bg, _) = resolve_colors(@ui_dsl.use_theme())
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(bg),
      radius: Some(999.0),
    }
  })
  @ui_dsl.bind_text_style(txt, fn() {
    let (_, fg) = resolve_colors(@ui_dsl.use_theme())
    {
      font_size: 12.0,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: fg,
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  node
}

///|
/// Title alignment for labeled horizontal `divider`.
#derive(Eq, Debug)
pub(all) enum DividerTitlePlacement {
  Left
  Center
  Right
}

///|
/// Hairline horizontal or vertical separator synced to active theme border token,
/// optionally supporting embedded `title` (`Left` / `Center` / `Right`) and `dashed` style.
pub fn divider(
  vertical~ : Bool = false,
  thickness~ : Float = 1.0,
  title? : String,
  title_placement~ : DividerTitlePlacement = DividerTitlePlacement::Center,
  dashed~ : Bool = false,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let thick = if thickness < (1.0 : Float) { (1.0 : Float) } else { thickness }
  let line_color = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    if dashed {
      widget_color_alpha(t.border_strong, 0.72)
    } else {
      t.border
    }
  }
  let make_dashed_track = fn(
    is_vert : Bool,
    grow : Float,
    fixed_len : Float?,
    tid : String?,
  ) -> @ui_dsl.Node {
    let container = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        if is_vert {
          @ui_dsl.w(thick)
        } else {
          match fixed_len {
            Some(w) => @ui_dsl.w(w)
            None => @ui_dsl.w_fill()
          }
        },
        if is_vert {
          match fixed_len {
            Some(h) => @ui_dsl.h(h)
            None => @ui_dsl.h_fill()
          }
        } else {
          @ui_dsl.h(thick)
        },
        @ui_dsl.flex_grow(grow),
        @ui_dsl.clip_overflow(),
        @ui_dsl.pointer_events_none(),
      ]),
      test_id?=tid,
      children=[],
    )
    let rect_sig = @ui_dsl.use_node_rect(container)
    let dash_indices = @ui_reactive.use_memo(fn() -> Array[Int32] {
      let r = rect_sig.get()
      let measured = if is_vert { r.height } else { r.width }
      let span : Float = if measured > (1.0 : Float) {
        measured
      } else {
        match fixed_len {
          Some(fl) => fl
          None => (240.0 : Float)
        }
      }
      let raw_n = (span / (10.0 : Float)).to_int() + 1
      let n = if raw_n < 2 { 2 } else if raw_n > 140 { 140 } else { raw_n }
      let out : Array[Int32] = []
      for i in 0..<n {
        out.push(i)
      }
      out
    })
    let dashes = @ui_dsl.for_each(
      fn() { dash_indices.get() },
      key=fn(i) { i },
      direction=if is_vert {
        @ui_protocol.Direction::Column
      } else {
        @ui_protocol.Direction::Row
      },
      gap=4.0,
      fn(_) {
        let seg = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(if is_vert { thick } else { (6.0 : Float) }),
            @ui_dsl.h(if is_vert { (6.0 : Float) } else { thick }),
            @ui_dsl.flex_shrink(0.0),
            @ui_dsl.bg_dyn(fn() { line_color(@ui_dsl.use_theme()) }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          children=[],
        )
        seg
      },
    )
    @ui_protocol.emit_insert_child(container.id(), dashes.id(), index=-1)
    container
  }
  let make_line = fn(grow : Float, fixed_w : Float?) -> @ui_dsl.Node {
    if dashed {
      return make_dashed_track(false, grow, fixed_w, None)
    }
    let n = @ui_dsl.row(
      width=match fixed_w {
        Some(w) => @ui_protocol.Size::Px(w)
        None => @ui_protocol.Size::Fill
      },
      height=@ui_protocol.Size::Px(thick),
      flex_grow=grow,
      bg=line_color(t0),
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_visual_style(n, fn() {
      let t = @ui_dsl.use_theme()
      { ..@ui_protocol.VisualStyle::empty(), bg_color: Some(line_color(t)), }
    })
    n
  }
  if !vertical && title is Some(ttl) && !ttl.is_empty() {
    let lbl = @ui_dsl.text(
      ttl,
      size=12.5,
      weight=@ui_protocol.FontWeight::Medium,
      color=t0.text_secondary,
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(lbl, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 12.5,
        weight: @ui_protocol.FontWeight::Medium,
        color: t.text_secondary,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let (left_line, right_line) = match title_placement {
      Left => (make_line(0.0, Some(24.0)), make_line(1.0, None))
      Center => (make_line(1.0, None), make_line(1.0, None))
      Right => (make_line(1.0, None), make_line(0.0, Some(24.0)))
    }
    return @ui_dsl.row(
      width=@ui_protocol.Size::Fill,
      gap=10.0,
      align=@ui_protocol.Align::Center,
      test_id?,
      children=[left_line, lbl, right_line],
    )
  }
  if dashed {
    return make_dashed_track(vertical, 0.0, None, test_id)
  }
  let node = @ui_dsl.row(
    width=if vertical {
      @ui_protocol.Size::Px(thick)
    } else {
      @ui_protocol.Size::Fill
    },
    height=if vertical {
      @ui_protocol.Size::Fill
    } else {
      @ui_protocol.Size::Px(thick)
    },
    bg=line_color(t0),
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  @ui_dsl.bind_visual_style(node, fn() {
    let t = @ui_dsl.use_theme()
    { ..@ui_protocol.VisualStyle::empty(), bg_color: Some(line_color(t)), }
  })
  node
}

///|
/// Controlled checkbox widget with reactive `A11yRole::CheckBox` semantics,
/// `indeterminate` half-checked state, pointer click and keyboard (`Space`/`Enter`)
/// toggling, and reactive theming.
pub fn checkbox(
  checked : @ui_reactive.Signal[Bool],
  label~ : String = "",
  indeterminate~ : Bool = false,
  indeterminate_when? : () -> Bool,
  disabled~ : Bool = false,
  test_id? : String,
  on_change~ : (Bool) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (_, _, eff_disabled) = resolve_form_control(None, None, disabled)
  let is_indet = fn() -> Bool {
    match indeterminate_when {
      Some(f) => f()
      None => indeterminate
    }
  }
  let t0 = @ui_dsl.use_theme_peek()
  @ui_base.headless_checkbox(
    checked,
    indeterminate=is_indet,
    label=if label.length() > 0 { label } else { "Checkbox" },
    disabled=eff_disabled,
    on_change~,
    render=fn(chk_sig, focused) {
      let mark = @ui_dsl.text_dyn(
        fn() {
          if is_indet() {
            "−"
          } else if chk_sig.get() {
            "✓"
          } else {
            ""
          }
        },
        size=12.0,
        weight=@ui_protocol.FontWeight::Bold,
        color=t0.text_on_accent,
        align=@ui_protocol.TextAlign::Center,
      )
      let init_filled = @ui_reactive.untracked(is_indet) || chk_sig.peek()
      let box_node = @ui_dsl.row(
        width=@ui_protocol.Size::Px(18.0),
        height=@ui_protocol.Size::Px(18.0),
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        bg=if init_filled { t0.accent_primary } else { t0.bg_surface },
        radius=3.0,
        border_width=1.5,
        border_color=if init_filled { t0.accent_primary } else { t0.border },
        animate=@ui_protocol.Transition::spring_duration(
          duration_s=0.18,
          bounce=0.12,
        ),
        children=[mark],
      )
      @ui_dsl.bind_visual_style(box_node, fn() {
        let t = @ui_dsl.use_theme()
        let is_on = is_indet() || chk_sig.get()
        let is_foc = !eff_disabled && focused.get()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(if is_on { t.accent_primary } else { t.bg_surface }),
          radius: Some(3.0),
          border_width: Some(1.5),
          border_color: Some(
            if is_foc {
              t.border_focus
            } else if is_on {
              t.accent_primary
            } else {
              t.border
            },
          ),
          shadow: Some(t.focus_ring_shadow(is_foc)),
        }
      })
      @ui_dsl.bind_text_style(mark, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 12.0,
          weight: @ui_protocol.FontWeight::Bold,
          color: t.text_on_accent,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let row_children : Array[@ui_dsl.Node] = [box_node]
      if label.length() > 0 {
        let lbl = @ui_dsl.text(
          label,
          size=14.0,
          color=t0.text_primary,
          animate=@ui_dsl.theme_transition(),
        )
        @ui_dsl.bind_text_style(lbl, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 14.0,
            weight: @ui_protocol.FontWeight::Regular,
            color: t.text_primary,
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        row_children.push(lbl)
      }
      @ui_dsl.row(
        gap=8.0,
        padding=@ui_protocol.Edge::symmetric(vertical=4.0, horizontal=2.0),
        align=@ui_protocol.Align::Center,
        opacity?=if eff_disabled { Some((0.5 : Float)) } else { None },
        test_id?,
        children=row_children,
      )
    },
  )
}

///|
/// Controlled toggle switch widget (`A11yRole::Switch`) with 120Hz render-thread
/// spring-animated sliding thumb, `ControlSize` tiers, `loading` spinner, square
/// (`round=false`) variant, and optional in-rail `checked_label`/`unchecked_label`.
pub fn switch_toggle(
  checked : @ui_reactive.Signal[Bool],
  label~ : String = "",
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  loading~ : Bool = false,
  round~ : Bool = true,
  checked_label~ : String = "",
  unchecked_label~ : String = "",
  disabled~ : Bool = false,
  test_id? : String,
  on_change~ : (Bool) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (_, _, form_disabled) = resolve_form_control(None, None, disabled)
  let t0 = @ui_dsl.use_theme_peek()
  let focused = @ui_reactive.use_signal(false)
  let eff_disabled = form_disabled || loading
  let has_rail_labels = !checked_label.is_empty() || !unchecked_label.is_empty()
  let (base_w, track_h, thumb_d, pad) : (Float, Float, Float, Float) = match
    size {
    Tiny => (34.0, 18.0, 14.0, 2.0)
    Small => (38.0, 20.0, 16.0, 2.0)
    Medium => (44.0, 24.0, 18.0, 3.0)
    Large => (52.0, 28.0, 22.0, 3.0)
  }
  let track_w = if has_rail_labels { base_w + (16.0 : Float) } else { base_w }
  let travel = track_w - thumb_d - pad * (2.0 : Float)
  let track_r = if round { track_h * (0.5 : Float) } else { t0.radius_sm }
  let thumb_r = if round { thumb_d * (0.5 : Float) } else { (3.0 : Float) }
  let thumb_children : Array[@ui_dsl.Node] = if loading {
    [loading_arc_spinner(thumb_d - (4.0 : Float), 1.8)]
  } else {
    []
  }
  let thumb = @ui_dsl.row(
    position=@ui_protocol.PositionMode::Absolute,
    left=pad,
    top=pad,
    width=@ui_protocol.Size::Px(thumb_d),
    height=@ui_protocol.Size::Px(thumb_d),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    bg=@ui_protocol.Color::hex(0xFFFFFFU),
    radius=thumb_r,
    shadow=@ui_protocol.BoxShadow::new(
      offset_y=1.0,
      blur=4.0,
      color=@ui_protocol.Color::rgba(0, 0, 0, 0.32),
    ),
    animate=@ui_protocol.Transition::spring_duration(
      duration_s=0.20,
      bounce=0.12,
    ),
    children=thumb_children,
  )
  @ui_dsl.bind_transform(thumb, fn() {
    let tx : Float = if checked.get() { travel } else { 0.0 }
    @ui_protocol.Transform2D::translate(tx, 0.0)
  })
  let track_children : Array[@ui_dsl.Node] = []
  if has_rail_labels {
    let on_lbl = @ui_dsl.text(
      checked_label,
      size=10.0,
      weight=@ui_protocol.FontWeight::SemiBold,
      color=t0.text_on_accent,
    )
    @ui_dsl.bind_text_style(on_lbl, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 10.0,
        weight: @ui_protocol.FontWeight::SemiBold,
        color: t.text_on_accent,
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    let off_lbl = @ui_dsl.text(
      unchecked_label,
      size=10.0,
      weight=@ui_protocol.FontWeight::SemiBold,
      color=t0.text_secondary,
    )
    @ui_dsl.bind_text_style(off_lbl, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 10.0,
        weight: @ui_protocol.FontWeight::SemiBold,
        color: t.text_secondary,
        align: @ui_protocol.TextAlign::Right,
        monospace: false,
      }
    })
    track_children.push(
      @ui_dsl.row(
        position=@ui_protocol.PositionMode::Absolute,
        left=pad + (4.0 : Float),
        top=0.0,
        bottom=0.0,
        align=@ui_protocol.Align::Center,
        style=@ui_dsl.Style::of([
          @ui_dsl.pointer_events_none(),
          @ui_dsl.opacity_dyn(fn() { if checked.get() { 1.0 } else { 0.0 } }),
        ]),
        children=[on_lbl],
      ),
    )
    track_children.push(
      @ui_dsl.row(
        position=@ui_protocol.PositionMode::Absolute,
        right=pad + (4.0 : Float),
        top=0.0,
        bottom=0.0,
        align=@ui_protocol.Align::Center,
        style=@ui_dsl.Style::of([
          @ui_dsl.pointer_events_none(),
          @ui_dsl.opacity_dyn(fn() { if checked.get() { 0.0 } else { 1.0 } }),
        ]),
        children=[off_lbl],
      ),
    )
  }
  track_children.push(thumb)
  let switch_rail_off = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match t.mode {
      @ui_dsl.ThemeMode::Dark => @ui_protocol.Color::rgba(255, 255, 255, 0.22)
      @ui_dsl.ThemeMode::Light => @ui_protocol.Color::rgba(0, 0, 0, 0.16)
    }
  }
  let track = @ui_dsl.row(
    position=@ui_protocol.PositionMode::Relative,
    width=@ui_protocol.Size::Px(track_w),
    height=@ui_protocol.Size::Px(track_h),
    align=@ui_protocol.Align::Center,
    bg=if checked.peek() { t0.accent_primary } else { switch_rail_off(t0) },
    radius=track_r,
    animate=@ui_protocol.Transition::spring_duration(
      duration_s=0.18,
      bounce=0.0,
    ),
    children=track_children,
  )
  @ui_dsl.bind_visual_style(track, fn() {
    let t = @ui_dsl.use_theme()
    let is_on = checked.get()
    let is_foc = !eff_disabled && focused.get()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(if is_on { t.accent_primary } else { switch_rail_off(t) }),
      radius: Some(track_r),
      shadow: Some(t.focus_ring_shadow(is_foc)),
    }
  })
  let row_children : Array[@ui_dsl.Node] = [track]
  if label.length() > 0 {
    let lbl = @ui_dsl.text(
      label,
      size=14.0,
      color=t0.text_primary,
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(lbl, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 14.0,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_primary,
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    row_children.push(lbl)
  }
  let sw_node = @ui_base.headless_switch(
    checked~,
    label=if label.length() > 0 { label } else { "Switch" },
    disabled=eff_disabled,
    on_change~,
    render=fn(_) {
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.cursor(
            if eff_disabled {
              @ui_protocol.CursorIcon::NotAllowed
            } else {
              @ui_protocol.CursorIcon::Pointer
            },
          ),
        ]),
        gap=10.0,
        padding=@ui_protocol.Edge::symmetric(vertical=4.0, horizontal=2.0),
        align=@ui_protocol.Align::Center,
        opacity?=if form_disabled { Some((0.45 : Float)) } else { None },
        test_id?,
        children=row_children,
      )
    },
  )
  if !eff_disabled {
    let foc_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Focus(focused=is_foc) => focused.set(is_foc)
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      sw_node.id(),
      @ui_protocol.EventKind::FocusChange,
      foc_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(foc_hid) })
  }
  sw_node
}

///|
/// Controlled radio button group (`A11yRole::RadioGroup` + `A11yRole::RadioButton`)
/// with click and arrow-key navigation, per-item `disabled_values`, and optional `bordered` pills.
pub fn radio_group(
  selected : @ui_reactive.Signal[String],
  options : Array[(String, String)],
  direction~ : @ui_protocol.Direction = @ui_protocol.Direction::Column,
  disabled~ : Bool = false,
  disabled_values~ : Array[String] = [],
  bordered~ : Bool = false,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let ctx_disabled = match @ui_dsl.use_form_control_context() {
    Some(ctx) => ctx.disabled
    None => false
  }
  let eff_disabled = disabled || ctx_disabled
  let t0 = @ui_dsl.use_theme_peek()
  @ui_base.headless_radio_group(
    selected,
    options,
    disabled=eff_disabled,
    disabled_values~,
    on_change~,
    render_item=fn(_idx, opt_val, opt_label, opt_dis, opt_focused) {
      let dot = @ui_dsl.row(
        width=@ui_protocol.Size::Px(8.0),
        height=@ui_protocol.Size::Px(8.0),
        radius=4.0,
        bg=t0.accent_primary,
        opacity=if selected.peek() == opt_val { 1.0 } else { 0.0 },
        animate=@ui_protocol.Transition::spring_duration(
          duration_s=0.18,
          bounce=0.15,
        ),
      )
      @ui_dsl.bind_visual_style(dot, fn() {
        let t = @ui_dsl.use_theme()
        let is_sel = selected.get() == opt_val
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(t.accent_primary),
          radius: Some(4.0),
          opacity: Some(if is_sel { 1.0 } else { 0.0 }),
        }
      })
      let ring = @ui_dsl.row(
        width=@ui_protocol.Size::Px(18.0),
        height=@ui_protocol.Size::Px(18.0),
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        bg=t0.bg_surface,
        radius=9.0,
        border_width=1.5,
        border_color=if selected.peek() == opt_val {
          t0.accent_primary
        } else {
          t0.border
        },
        animate=@ui_dsl.theme_transition(),
        children=[dot],
      )
      @ui_dsl.bind_visual_style(ring, fn() {
        let t = @ui_dsl.use_theme()
        let is_sel = selected.get() == opt_val
        let is_foc = !opt_dis && opt_focused.get()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(t.bg_surface),
          radius: Some(9.0),
          border_width: Some(1.5),
          border_color: Some(
            if is_foc {
              t.border_focus
            } else if is_sel {
              t.accent_primary
            } else {
              t.border
            },
          ),
          shadow: Some(t.focus_ring_shadow(is_foc)),
        }
      })
      let lbl = @ui_dsl.text(
        opt_label,
        size=14.0,
        color=if opt_dis { t0.text_muted } else { t0.text_primary },
        animate=@ui_dsl.theme_transition(),
      )
      @ui_dsl.bind_text_style(lbl, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 14.0,
          weight: @ui_protocol.FontWeight::Regular,
          color: if opt_dis {
            t.text_muted
          } else {
            t.text_primary
          },
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let opt_tid = match test_id {
        Some(prefix) => Some("\{prefix}-\{opt_val}")
        None => None
      }
      let item_row = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.cursor(
            if opt_dis {
              @ui_protocol.CursorIcon::NotAllowed
            } else {
              @ui_protocol.CursorIcon::Pointer
            },
          ),
        ]),
        gap=8.0,
        padding=if bordered {
          @ui_protocol.Edge::symmetric(vertical=6.0, horizontal=12.0)
        } else {
          @ui_protocol.Edge::symmetric(vertical=4.0, horizontal=2.0)
        },
        align=@ui_protocol.Align::Center,
        radius?=if bordered { Some(t0.radius_sm) } else { None },
        border_width?=if bordered { Some((1.0 : Float)) } else { None },
        border_color?=if bordered { Some(t0.border) } else { None },
        opacity?=if opt_dis { Some((0.5 : Float)) } else { None },
        test_id?=opt_tid,
        children=[ring, lbl],
      )
      if bordered {
        @ui_dsl.bind_visual_style(item_row, fn() {
          let t = @ui_dsl.use_theme()
          let is_sel = selected.get() == opt_val
          {
            ..@ui_protocol.VisualStyle::empty(),
            radius: Some(t.radius_sm),
            border_width: Some((1.0 : Float)),
            border_color: Some(if is_sel { t.accent_primary } else { t.border }),
            bg_color: Some(
              if is_sel {
                widget_color_alpha(t.accent_primary, 0.08)
              } else {
                t.bg_surface
              },
            ),
          }
        })
      }
      item_row
    },
    render_group=fn(item_nodes) {
      match direction {
        @ui_protocol.Direction::Row =>
          @ui_dsl.row(
            gap=14.0,
            align=@ui_protocol.Align::Center,
            test_id?,
            children=item_nodes,
          )
        @ui_protocol.Direction::Column =>
          @ui_dsl.column(gap=6.0, test_id?, children=item_nodes)
      }
    },
  )
}

///|
/// Controlled range slider widget (`A11yRole::Slider`) supporting pointer click/drag,
/// keyboard (`ArrowLeft`/`ArrowRight`/`Home`/`End`), semantic `SetValue` automation,
/// optional `marks`, floating value `show_tooltip`, `vertical` orientation, and `fill_width`.
pub fn slider(
  value : @ui_reactive.Signal[Float],
  min~ : Float = 0.0,
  max~ : Float = 100.0,
  step~ : Float = 1.0,
  width~ : Float = 220.0,
  height~ : Float = 180.0,
  vertical~ : Bool = false,
  fill_width~ : Bool = false,
  show_tooltip~ : Bool = false,
  marks~ : Array[(Float, String)] = [],
  label~ : String = "Slider",
  disabled~ : Bool = false,
  test_id? : String,
  on_change~ : (Float) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let track_len = if vertical {
    if height < (64.0 : Float) {
      (64.0 : Float)
    } else {
      height
    }
  } else if width < (48.0 : Float) {
    (48.0 : Float)
  } else {
    width
  }
  let thumb_size : Float = 16.0
  let half_thumb = thumb_size * (0.5 : Float)
  let lo = if min <= max { min } else { max }
  let hi = if max >= min { max } else { min }
  let span = if hi - lo > (0.0001 : Float) { hi - lo } else { (1.0 : Float) }
  let ratio_of = fn(v : Float) -> Float { clamp_f32((v - lo) / span, 0.0, 1.0) }
  let slider_spring = @ui_protocol.Transition::spring_duration(
    duration_s=0.12,
    bounce=0.0,
  )
  let fill_id_ref : Ref[@ui_protocol.NodeId?] = Ref(None)
  let thumb_id_ref : Ref[@ui_protocol.NodeId?] = Ref(None)
  let node = @ui_base.headless_slider(
    value,
    min~,
    max~,
    step~,
    vertical~,
    thumb_size~,
    fallback_length=track_len,
    use_measured_length=fill_width,
    label~,
    disabled~,
    on_change~,
    on_drag_change=fn(active) {
      let tr = if active {
        @ui_protocol.Transition::Instant
      } else {
        slider_spring
      }
      if thumb_id_ref.val is Some(tid) {
        @ui_protocol.emit_set_transition(tid, 0xFFFFU, tr)
      }
      if fill_id_ref.val is Some(fid) {
        @ui_protocol.emit_set_transition(fid, 0xFFFFU, tr)
      }
    },
    render=fn(hs) {
      let fill_bar = @ui_dsl.row(
        width=@ui_protocol.Size::Px(if vertical { 6.0 } else { 0.0 }),
        height=@ui_protocol.Size::Px(if vertical { 0.0 } else { 6.0 }),
        bg=t0.accent_primary,
        radius=999.0,
        animate=slider_spring,
      )
      fill_id_ref.val = Some(fill_bar.id())
      @ui_dsl.bind_visual_style(fill_bar, fn() {
        let t = @ui_dsl.use_theme()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(t.accent_primary),
          radius: Some(999.0),
        }
      })
      let track = if vertical {
        @ui_dsl.column(
          width=@ui_protocol.Size::Px(6.0),
          height=@ui_protocol.Size::Px(track_len),
          justify=@ui_protocol.Justify::End,
          bg=t0.bg_surface_secondary,
          radius=999.0,
          animate=@ui_dsl.theme_transition(),
          children=[fill_bar],
        )
      } else {
        @ui_dsl.row(
          width=if fill_width {
            @ui_protocol.Size::Fill
          } else {
            @ui_protocol.Size::Px(track_len)
          },
          height=@ui_protocol.Size::Px(6.0),
          flex_grow=if fill_width { (1.0 : Float) } else { (0.0 : Float) },
          bg=t0.bg_surface_secondary,
          radius=999.0,
          animate=@ui_dsl.theme_transition(),
          children=[fill_bar],
        )
      }
      @ui_dsl.bind_visual_style(track, fn() {
        let t = @ui_dsl.use_theme()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(t.bg_surface_secondary),
          radius: Some(999.0),
        }
      })
      let thumb_shadow = @ui_protocol.BoxShadow::new(
        offset_y=2.0,
        blur=6.0,
        color=@ui_protocol.Color::rgba(0, 0, 0, 0.35),
      )
      let thumb_children : Array[@ui_dsl.Node] = []
      if show_tooltip {
        let tip_txt = @ui_dsl.text_dyn(
          fn() { format_slider_value(hs.value.get()) },
          size=11.0,
          weight=@ui_protocol.FontWeight::Medium,
          color=@ui_protocol.Color::hex(0xFFFFFFU),
          align=@ui_protocol.TextAlign::Center,
        )
        let tip = @ui_dsl.row(
          position=@ui_protocol.PositionMode::Absolute,
          top=if vertical { (-2.0 : Float) } else { (-30.0 : Float) },
          left=if vertical { (22.0 : Float) } else { (-12.0 : Float) },
          z_index=600,
          style=@ui_dsl.Style::of([
            @ui_dsl.pad_xy(6.0, 3.0),
            @ui_dsl.radius(4.0),
            @ui_dsl.pointer_events_none(),
            @ui_dsl.bg_dyn(fn() {
              let t = @ui_dsl.use_theme()
              if t.bg_surface.r.to_int() < 128 {
                t.bg_surface_elevated
              } else {
                @ui_protocol.Color::hex(0x1E293BU)
              }
            }),
            @ui_dsl.opacity_dyn(fn() {
              if hs.hovered.get() || hs.dragging.get() || hs.focused.get() {
                (1.0 : Float)
              } else {
                (0.0 : Float)
              }
            }),
            @ui_dsl.animate(@ui_dsl.motion_color_transition()),
          ]),
          test_id?=test_id.map(fn(p) { "\{p}-tooltip" }),
          children=[tip_txt],
        )
        thumb_children.push(tip)
      }
      let thumb = @ui_dsl.row(
        position=@ui_protocol.PositionMode::Absolute,
        left=if vertical { (4.0 : Float) } else { (0.0 : Float) },
        top=if vertical { (0.0 : Float) } else { (4.0 : Float) },
        width=@ui_protocol.Size::Px(thumb_size),
        height=@ui_protocol.Size::Px(thumb_size),
        bg=@ui_protocol.Color::hex(0xFFFFFFU),
        radius=999.0,
        border_width=2.0,
        border_color=t0.accent_primary,
        shadow=thumb_shadow,
        animate=slider_spring,
        children=thumb_children,
      )
      thumb_id_ref.val = Some(thumb.id())
      @ui_dsl.bind_visual_style(thumb, fn() {
        let t = @ui_dsl.use_theme()
        let is_foc = !disabled && hs.focused.get()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(@ui_protocol.Color::hex(0xFFFFFFU)),
          radius: Some(999.0),
          border_width: Some(2.0),
          border_color: Some(
            if is_foc {
              t.border_focus
            } else {
              t.accent_primary
            },
          ),
          shadow: Some(
            if is_foc {
              t.focus_ring_shadow(true)
            } else {
              thumb_shadow
            },
          ),
        }
      })
      @ui_dsl.bind_layout_style(fill_bar, fn() {
        let frac = hs.ratio()
        let len = hs.length()
        let travel = if len > thumb_size {
          len - thumb_size
        } else {
          (1.0 : Float)
        }
        let fill_sz = if frac <= (0.0 : Float) {
          (0.0 : Float)
        } else {
          half_thumb + frac * travel
        }
        if vertical {
          {
            ..@ui_protocol.LayoutStyle::empty(),
            height: Some(@ui_protocol.Size::Px(fill_sz)),
          }
        } else {
          {
            ..@ui_protocol.LayoutStyle::empty(),
            width: Some(@ui_protocol.Size::Px(fill_sz)),
          }
        }
      })
      @ui_dsl.bind_transform(thumb, fn() {
        let frac = hs.ratio()
        let len = hs.length()
        let travel = if len > thumb_size {
          len - thumb_size
        } else {
          (1.0 : Float)
        }
        if vertical {
          @ui_protocol.Transform2D::translate(
            0.0,
            ((1.0 : Float) - frac) * travel,
          )
        } else {
          @ui_protocol.Transform2D::translate(frac * travel, 0.0)
        }
      })
      let slider_children : Array[@ui_dsl.Node] = [track, thumb]
      if vertical {
        @ui_dsl.column(
          width=@ui_protocol.Size::Px(24.0),
          height=@ui_protocol.Size::Px(track_len),
          align=@ui_protocol.Align::Center,
          opacity?=if disabled { Some((0.5 : Float)) } else { None },
          test_id?=if marks.is_empty() { test_id } else { None },
          children=slider_children,
        )
      } else {
        @ui_dsl.row(
          width=if fill_width {
            @ui_protocol.Size::Fill
          } else {
            @ui_protocol.Size::Px(track_len)
          },
          height=@ui_protocol.Size::Px(24.0),
          flex_grow=if fill_width { (1.0 : Float) } else { (0.0 : Float) },
          align=@ui_protocol.Align::Center,
          opacity?=if disabled { Some((0.5 : Float)) } else { None },
          test_id?=if marks.is_empty() { test_id } else { None },
          children=slider_children,
        )
      }
    },
  )
  if marks.is_empty() {
    return node
  }
  let mark_nodes : Array[@ui_dsl.Node] = []
  let mark_travel = if track_len > thumb_size {
    track_len - thumb_size
  } else {
    (1.0 : Float)
  }
  for pair in marks {
    let (mv, mlabel) = pair
    let frac = ratio_of(mv)
    let mtxt = @ui_dsl.text(mlabel, size=11.0, color=t0.text_muted)
    @ui_dsl.bind_text_style(mtxt, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 11.0,
        weight: if (value.get() - mv).abs() <=
          step * (0.5 : Float) + (0.01 : Float) {
          @ui_protocol.FontWeight::SemiBold
        } else {
          @ui_protocol.FontWeight::Regular
        },
        color: if (value.get() - mv).abs() <=
          step * (0.5 : Float) + (0.01 : Float) {
          t.text_primary
        } else {
          t.text_muted
        },
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    if vertical {
      let top_px = clamp_f32(
        ((1.0 : Float) - frac) * mark_travel,
        0.0,
        mark_travel,
      )
      mark_nodes.push(
        @ui_dsl.row(
          position=@ui_protocol.PositionMode::Absolute,
          top=top_px,
          left=0.0,
          children=[mtxt],
        ),
      )
    } else {
      let left_px = clamp_f32(frac * mark_travel, 0.0, mark_travel)
      mark_nodes.push(
        @ui_dsl.row(
          position=@ui_protocol.PositionMode::Absolute,
          left=left_px,
          top=0.0,
          children=[mtxt],
        ),
      )
    }
  }
  if vertical {
    let mark_col = @ui_dsl.column(
      position=@ui_protocol.PositionMode::Relative,
      width=@ui_protocol.Size::Px(48.0),
      height=@ui_protocol.Size::Px(track_len),
      children=mark_nodes,
    )
    @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, test_id?, children=[
      node, mark_col,
    ])
  } else {
    let mark_row = @ui_dsl.row(
      position=@ui_protocol.PositionMode::Relative,
      width=if fill_width {
        @ui_protocol.Size::Fill
      } else {
        @ui_protocol.Size::Px(track_len)
      },
      height=@ui_protocol.Size::Px(16.0),
      children=mark_nodes,
    )
    @ui_dsl.column(
      width=if fill_width {
        @ui_protocol.Size::Fill
      } else {
        @ui_protocol.Size::Px(track_len)
      },
      gap=2.0,
      test_id?,
      children=[node, mark_row],
    )
  }
}

///|
/// Semantic status tone for `progress_bar` and `progress_circle`.
#derive(Eq, Debug)
pub(all) enum ProgressStatus {
  Default
  Info
  Success
  Warning
  Error
}

///|
/// Determinate progress bar widget (`A11yRole::ProgressBar`) with reactive width updates,
/// semantic `status`, optional percentage indicator (`show_indicator`), `processing` shimmer,
/// and optional `fill_width` fluid sizing.
pub fn progress_bar(
  value : () -> Float,
  max~ : Float = 100.0,
  width~ : Float = 220.0,
  height~ : Float = 8.0,
  status~ : ProgressStatus = ProgressStatus::Default,
  show_indicator~ : Bool = false,
  processing~ : Bool = false,
  fill_width~ : Bool = false,
  label~ : String = "Progress",
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let bar_w = if width < (24.0 : Float) { (24.0 : Float) } else { width }
  let bar_h = if height < (4.0 : Float) { (4.0 : Float) } else { height }
  let denom = if max > (0.0001 : Float) { max } else { (1.0 : Float) }
  let rad = bar_h * (0.5 : Float)
  let fill_color = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match status {
      Default => t.accent_primary
      Info => t.info
      Success => t.success
      Warning => t.warning
      Error => t.danger
    }
  }
  let fill_props : Array[@ui_dsl.StyleProp] = []
  if processing {
    fill_props.push(@ui_dsl.shimmer())
  }
  let fill = @ui_dsl.row(
    style=@ui_dsl.Style::of(fill_props),
    width=@ui_protocol.Size::Px(0.0),
    height=@ui_protocol.Size::Px(bar_h),
    bg=fill_color(t0),
    radius=rad,
    animate=@ui_protocol.Transition::spring_duration(
      duration_s=0.20,
      bounce=0.0,
    ),
  )
  let node = @ui_dsl.row(
    width=if fill_width {
      @ui_protocol.Size::Fill
    } else {
      @ui_protocol.Size::Px(bar_w)
    },
    height=@ui_protocol.Size::Px(bar_h),
    flex_grow=if fill_width { (1.0 : Float) } else { (0.0 : Float) },
    bg=t0.bg_surface_secondary,
    radius=rad,
    animate=@ui_dsl.theme_transition(),
    test_id?=if show_indicator { None } else { test_id },
    children=[fill],
  )
  let track_rect = @ui_dsl.use_node_rect(node)
  @ui_dsl.bind_layout_style(fill, fn() {
    let frac = clamp_f32(value() / denom, 0.0, 1.0)
    let w = if fill_width {
      let rw = track_rect.get().width
      if rw > (1.0 : Float) {
        rw
      } else {
        bar_w
      }
    } else {
      bar_w
    }
    {
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(frac * w)),
    }
  })
  @ui_dsl.bind_visual_style(fill, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(fill_color(t)),
      radius: Some(rad),
    }
  })
  @ui_dsl.bind_visual_style(node, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface_secondary),
      radius: Some(rad),
    }
  })
  let _ = @ui_reactive.use_effect(fn() {
    let frac = clamp_f32(value() / denom, 0.0, 1.0)
    let pct = (frac * (100.0 : Float) + (0.5 : Float)).to_int()
    @ui_protocol.emit_set_semantics(node.id(), {
      role: Some(@ui_protocol.A11yRole::ProgressBar),
      label: Some(label),
      value: Some("\{pct}%"),
      description: None,
      state_bits: Some(@ui_protocol.A11Y_STATE_NONE),
    })
  })
  if !show_indicator {
    node
  } else {
    let pct_txt = @ui_dsl.text_dyn(
      fn() {
        let frac = clamp_f32(value() / denom, 0.0, 1.0)
        let pct = (frac * (100.0 : Float) + (0.5 : Float)).to_int()
        "\{pct}%"
      },
      size=12.5,
      weight=@ui_protocol.FontWeight::Medium,
      color=t0.text_secondary,
    )
    @ui_dsl.bind_text_style(pct_txt, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 12.5,
        weight: @ui_protocol.FontWeight::Medium,
        color: t.text_secondary,
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    @ui_dsl.row(
      width=if fill_width {
        @ui_protocol.Size::Fill
      } else {
        @ui_protocol.Size::Auto
      },
      gap=8.0,
      align=@ui_protocol.Align::Center,
      test_id?,
      children=[node, pct_txt],
    )
  }
}

///|
/// Canonical unified loading spinner SVG (`iconify: svg-spinners:ring-resize`),
/// embedded in code for zero external asset dependency across all targets.
pub const SVG_SPINNER_RING_RESIZE : String = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"32\" height=\"32\" viewBox=\"0 0 24 24\"><g stroke=\"currentColor\"><circle cx=\"12\" cy=\"12\" r=\"9.5\" fill=\"none\" stroke-linecap=\"round\" stroke-width=\"3\"><animate attributeName=\"stroke-dasharray\" calcMode=\"spline\" dur=\"1.5s\" keySplines=\"0.42,0,0.58,1;0.42,0,0.58,1;0.42,0,0.58,1\" keyTimes=\"0;0.475;0.95;1\" repeatCount=\"indefinite\" values=\"0 150;42 150;42 150;42 150\"/><animate attributeName=\"stroke-dashoffset\" calcMode=\"spline\" dur=\"1.5s\" keySplines=\"0.42,0,0.58,1;0.42,0,0.58,1;0.42,0,0.58,1\" keyTimes=\"0;0.475;0.95;1\" repeatCount=\"indefinite\" values=\"0;-16;-59;-59\"/></circle><animateTransform attributeName=\"transform\" dur=\"2s\" repeatCount=\"indefinite\" type=\"rotate\" values=\"0 12 12;360 12 12\"/></g></svg>"

///|
/// Return the canonical `svg-spinners:ring-resize` SVG markup used as Kaguya's unified
/// loading indicator across `spinner`, `text_input`, `number_input`, `button`, and `toast_host`.
pub fn svg_spinner_ring_resize() -> String {
  SVG_SPINNER_RING_RESIZE
}

///|
/// Evaluate CSS `cubic-bezier(0.42, 0.0, 0.58, 1.0)` (`ease-in-out`) matching
/// `svg-spinners:ring-resize` `keySplines="0.42,0,0.58,1"`.
fn ring_resize_ease_in_out(x : Double) -> Double {
  let xc = if x <= 0.0 { return 0.0 } else if x >= 1.0 { return 1.0 } else { x }
  let mut t = xc
  for _ in 0..<6 {
    let inv = 1.0 - t
    let bx = 3.0 * inv * inv * t * 0.42 + 3.0 * inv * t * t * 0.58 + t * t * t
    let dx = 3.0 * inv * inv * 0.42 +
      6.0 * inv * t * (0.58 - 0.42) +
      3.0 * t * t * (1.0 - 0.58)
    if dx.abs() < 1.0e-6 {
      break
    }
    t = t - (bx - xc) / dx
    if t < 0.0 {
      t = 0.0
    } else if t > 1.0 {
      t = 1.0
    }
  }
  let inv = 1.0 - t
  3.0 * inv * t * t + t * t * t
}

///|
/// Compute the `(start_rad, end_rad)` visible arc for normalized cycle `u in [0, 1)`
/// of `svg-spinners:ring-resize` (`r=9.5`, `C=2*pi*9.5=59.69026`, `keyTimes=0;0.475;0.95;1`,
/// `dasharray=0->42->42->42`, `dashoffset=0->-16->-59->-59`).
fn ring_resize_arc_angles(u : Double) -> (Double, Double) {
  let two_pi : Double = 6.283185307179586
  let circ : Double = two_pi * 9.5
  let (dash_len, dash_off) : (Double, Double) = if u < 0.475 {
    let e = ring_resize_ease_in_out(u / 0.475)
    (42.0 * e, -16.0 * e)
  } else if u < 0.95 {
    let e = ring_resize_ease_in_out((u - 0.475) / 0.475)
    (42.0, -16.0 - 43.0 * e)
  } else {
    (42.0, -59.0)
  }
  let s0 = if -dash_off < 0.0 {
    0.0
  } else if -dash_off > circ {
    circ
  } else {
    -dash_off
  }
  let raw_s1 = -dash_off + dash_len
  let s1 = if raw_s1 < s0 { s0 } else if raw_s1 > circ { circ } else { raw_s1 }
  (s0 / circ * two_pi, s1 / circ * two_pi)
}

///|
fn render_ring_resize_frame_rgba(
  px : Int32,
  stroke_px : Double,
  color : @ui_protocol.Color,
  start_rad : Double,
  end_rad : Double,
) -> Bytes {
  let size = if px < 8 { 8 } else { px }
  let buf = FixedArray::make(size * size * 4, b'\x00')
  let sd = size.to_double()
  let cx = sd * 0.5
  let cy = sd * 0.5
  // Match `viewBox="0 0 24 24"`, `r=9.5`, `stroke-width=3` proportions while respecting stroke_px.
  let scale = sd / 24.0
  let half_stroke = if stroke_px > 0.0 { stroke_px * 0.5 } else { 1.5 * scale }
  let ring_r = 9.5 * scale
  let two_pi : Double = 6.283185307179586
  let sx = ring_r * @math.cos(start_rad)
  let sy = ring_r * @math.sin(start_rad)
  let ex = ring_r * @math.cos(end_rad)
  let ey = ring_r * @math.sin(end_rad)
  let span = end_rad - start_rad
  let cr = color.r
  let cg = color.g
  let cb = color.b
  let base_alpha = color.a.to_int().to_double() / 255.0
  for y in 0..<size {
    let dy = y.to_double() + 0.5 - cy
    for x in 0..<size {
      let dx = x.to_double() + 0.5 - cx
      let d_arc = if span <= 0.005 {
        ((dx - sx) * (dx - sx) + (dy - sy) * (dy - sy)).sqrt() - half_stroke
      } else {
        let mut theta = @math.atan2(dy, dx)
        if theta < 0.0 {
          theta = theta + two_pi
        }
        if theta >= start_rad && theta <= end_rad {
          let r = (dx * dx + dy * dy).sqrt()
          (r - ring_r).abs() - half_stroke
        } else {
          let ds = ((dx - sx) * (dx - sx) + (dy - sy) * (dy - sy)).sqrt()
          let de = ((dx - ex) * (dx - ex) + (dy - ey) * (dy - ey)).sqrt()
          (if ds < de { ds } else { de }) - half_stroke
        }
      }
      let cov = 0.5 - d_arc
      if cov > 0.002 {
        let clamped = if cov > 1.0 { 1.0 } else { cov }
        let a_i = (clamped * base_alpha * 255.0 + 0.5).to_int()
        let a_b = if a_i > 255 {
          b'\xFF'
        } else if a_i < 0 {
          b'\x00'
        } else {
          a_i.to_byte()
        }
        let off = (y * size + x) * 4
        buf[off] = cr
        buf[off + 1] = cg
        buf[off + 2] = cb
        buf[off + 3] = a_b
      }
    }
  }
  Bytes::from_array(buf)
}

///|
const RING_RESIZE_FRAME_COUNT : Int32 = 36

///|
let ring_resize_cache : Map[(Int32, UInt32), Array[(UInt32, Bytes)]] = Map([])

///|
fn ring_resize_frames_for(
  bmp_px : Int32,
  bmp_stroke : Double,
  color : @ui_protocol.Color,
) -> Array[(UInt32, Bytes)] {
  let color_key = (color.r.to_uint() << 24) |
    (color.g.to_uint() << 16) |
    (color.b.to_uint() << 8) |
    color.a.to_uint()
  let stroke_q = (bmp_stroke * 10.0 + 0.5).to_int()
  let size_key = bmp_px * 1000 + stroke_q
  match ring_resize_cache.get((size_key, color_key)) {
    Some(cached) => cached
    None => {
      let frames : Array[(UInt32, Bytes)] = Array(
        capacity=RING_RESIZE_FRAME_COUNT,
      )
      let n_d = RING_RESIZE_FRAME_COUNT.to_double()
      for i in 0..<RING_RESIZE_FRAME_COUNT {
        let u = i.to_double() / n_d
        let (a0, a1) = ring_resize_arc_angles(u)
        let rgba = render_ring_resize_frame_rgba(
          bmp_px, bmp_stroke, color, a0, a1,
        )
        let img_id = @ui_protocol.hash_rgba_image(bmp_px, bmp_px, rgba)
        frames.push((img_id, rgba))
      }
      // Cap cache growth across arbitrary custom theme colors.
      if ring_resize_cache.length() > 48 {
        ring_resize_cache.clear()
      }
      ring_resize_cache[(size_key, color_key)] = frames
      frames
    }
  }
}

///|
/// Unified 120Hz `svg-spinners:ring-resize` animated loading indicator matching
/// `SvgSpinnersRingResize.svg` (2.0s continuous outer rotation + 1.5s cubic-bezier
/// stroke-dasharray/dashoffset resize cycle), rendered via cached HiDPI analytic
/// anti-aliased RGBA frames with zero reactive Signal timers.
fn loading_arc_spinner(
  logical_px : Float,
  stroke_px : Double,
  color_fn? : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  test_id? : String,
) -> @ui_dsl.Node {
  let bmp_px = (logical_px * (2.0 : Float) + (0.5 : Float)).to_int()
  let bmp_stroke = stroke_px * 2.0
  let resolve_col = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match color_fn {
      Some(f) => f(t)
      None => t.accent_primary
    }
  }
  let t0 = @ui_dsl.use_theme_peek()
  let init_col = resolve_col(t0)
  let frames_ref : Ref[Array[(UInt32, Bytes)]] = Ref(
    ring_resize_frames_for(bmp_px, bmp_stroke, init_col),
  )
  // Start at frame 8 (~22% into cycle) so initial static frame shows a clean visible arc.
  let init_idx = 8
  let (init_img_id, init_rgba) = frames_ref.val[init_idx]
  let arc_node = @ui_dsl.image_rgba(
    init_rgba,
    img_width=bmp_px,
    img_height=bmp_px,
    image_id=init_img_id,
    width=@ui_protocol.Size::Px(logical_px),
    height=@ui_protocol.Size::Px(logical_px),
    test_id?,
  )
  @ui_protocol.emit_set_visual(arc_node.id(), {
    ..@ui_protocol.VisualStyle::empty(),
    pointer_events_none: Some(true),
  })
  let cur_frame_idx : Ref[Int32] = Ref(init_idx)
  if @ui_dsl.use_theme_signal() is Some(_) {
    let prev_color : Ref[@ui_protocol.Color] = Ref(init_col)
    let _ = @ui_reactive.use_effect(fn() {
      let c = resolve_col(@ui_dsl.use_theme())
      if c != prev_color.val {
        prev_color.val = c
        let next_frames = ring_resize_frames_for(bmp_px, bmp_stroke, c)
        frames_ref.val = next_frames
        let (nid, nrgba) = next_frames[cur_frame_idx.val]
        @ui_protocol.emit_set_image(arc_node.id(), nid, bmp_px, bmp_px, nrgba)
      }
    })
  }
  let two_pi : Double = 6.283185307179586
  let rot_period_ms : Double = 2000.0
  let morph_period_ms : Double = 1500.0
  let angle : Ref[Double] = Ref(0.0)
  let morph_ms : Ref[Double] = Ref(
    init_idx.to_double() / RING_RESIZE_FRAME_COUNT.to_double() * morph_period_ms,
  )
  @ui_protocol.begin_frame_timer()
  @ui_reactive.on_cleanup(fn() { @ui_protocol.end_frame_timer() })
  @ui_dsl.on_frame_step(fn(dt_ms) {
    if dt_ms <= 0.0 {
      return
    }
    let raw_rot = angle.val + dt_ms * (two_pi / rot_period_ms)
    let next_rot = raw_rot - (raw_rot / two_pi).floor() * two_pi
    angle.val = next_rot
    @ui_protocol.emit_set_transform(arc_node.id(), {
      tx: (0.0 : Float),
      ty: (0.0 : Float),
      sx: (1.0 : Float),
      sy: (1.0 : Float),
      rotation: Float::from_double(next_rot),
    })
    let raw_m = morph_ms.val + dt_ms
    let next_m = raw_m - (raw_m / morph_period_ms).floor() * morph_period_ms
    morph_ms.val = next_m
    let next_idx = (next_m /
      morph_period_ms *
      RING_RESIZE_FRAME_COUNT.to_double()).to_int() %
      RING_RESIZE_FRAME_COUNT
    if next_idx != cur_frame_idx.val {
      cur_frame_idx.val = next_idx
      let (nid, nrgba) = frames_ref.val[next_idx]
      @ui_protocol.emit_set_image(arc_node.id(), nid, bmp_px, bmp_px, nrgba)
    }
  })
  arc_node
}

///|
/// Reactive loading indicator slot with 120Hz scale-in / fade-in on appear and
/// scale-out / fade-out on disappear when driven by `loading_signal`.
fn loading_indicator_slot(
  loading : Bool,
  loading_signal : @ui_reactive.Signal[Bool]?,
  logical_px : Float,
  stroke_px : Double,
  color_fn? : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  test_id? : String,
) -> @ui_dsl.Node {
  let make_wrapped = fn(animate_in : Bool) -> @ui_dsl.Node {
    let wrap = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.flex_shrink(0.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
      ]),
      test_id?,
      children=[loading_arc_spinner(logical_px, stroke_px, color_fn?)],
    )
    if animate_in {
      @ui_dsl.animate_enter(
        wrap,
        from_opacity=0.0,
        from_sx=0.35,
        from_sy=0.35,
        transition=@ui_protocol.Transition::spring_duration(
          duration_s=0.22,
          bounce=0.10,
        ),
      )
    }
    wrap
  }
  match loading_signal {
    Some(sig) => {
      let has_mounted : Ref[Bool] = Ref(false)
      @ui_dsl.show(
        fn() { loading || sig.get() },
        exit_transition=@ui_protocol.Transition::Tween(
          duration_ms=170.0,
          easing=@ui_protocol.Easing::EaseIn,
        ),
        exit_opacity=0.0,
        exit_sx=0.35,
        exit_sy=0.35,
        fn() {
          let do_anim = has_mounted.val
          has_mounted.val = true
          make_wrapped(do_anim)
        },
      )
    }
    None => if loading { make_wrapped(false) } else { @ui_dsl.group() }
  }
}
