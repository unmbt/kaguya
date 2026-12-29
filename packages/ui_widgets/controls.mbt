///|
/// Visual emphasis variants for `badge` pills.
#derive(Eq, Debug)
pub(all) enum BadgeVariant {
  Neutral
  Accent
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
fn snap_slider_value(
  raw : Float,
  min : Float,
  max : Float,
  step : Float,
) -> Float {
  let lo = if min <= max { min } else { max }
  let hi = if max >= min { max } else { min }
  let clamped = clamp_f32(raw, lo, hi)
  if step <= (0.0 : Float) {
    return clamped
  }
  let steps = ((clamped - lo) / step + (0.5 : Float)).to_int()
  clamp_f32(lo + Float::from_int(steps) * step, lo, hi)
}

///|
fn parse_float_simple(s : String) -> Float? {
  let trimmed = s.trim()
  if trimmed.length() == 0 {
    return None
  }
  let mut sign : Double = 1.0
  let mut i = 0
  let chars = trimmed.to_array()
  if chars[0] == '-' {
    sign = -1.0
    i = 1
  } else if chars[0] == '+' {
    i = 1
  }
  if i >= chars.length() {
    return None
  }
  let mut int_part : Double = 0.0
  let mut frac_part : Double = 0.0
  let mut frac_scale : Double = 1.0
  let mut seen_dot = false
  let mut seen_digit = false
  while i < chars.length() {
    let ch = chars[i]
    if ch >= '0' && ch <= '9' {
      seen_digit = true
      let d = (ch.to_int() - '0'.to_int()).to_double()
      if seen_dot {
        frac_scale = frac_scale * 10.0
        frac_part = frac_part + d / frac_scale
      } else {
        int_part = int_part * 10.0 + d
      }
    } else if ch == '.' && !seen_dot {
      seen_dot = true
    } else {
      return None
    }
    i = i + 1
  }
  if !seen_digit {
    None
  } else {
    Some(Float::from_double(sign * (int_part + frac_part)))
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
/// Theme-reactive elevated surface container (`card`).
pub fn card(
  padding~ : @ui_protocol.Edge = @ui_protocol.Edge::all(16.0),
  gap~ : Float = 12.0,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Auto,
  elevated~ : Bool = false,
  test_id~ : String? = None,
  children~ : Array[@ui_dsl.Node] = [],
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let shadow : @ui_protocol.BoxShadow? = if elevated {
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
  let node = @ui_dsl.column(
    gap~,
    padding~,
    width~,
    height~,
    bg=Some(if elevated { t0.bg_surface_elevated } else { t0.bg_surface }),
    radius=t0.radius_lg,
    border_width=Some(1.0),
    border_color=Some(t0.border),
    shadow~,
    animate=@ui_dsl.theme_transition(),
    test_id~,
    children~,
  )
  @ui_dsl.bind_visual_style(node, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(
        if elevated {
          t.bg_surface_elevated
        } else {
          t.bg_surface
        },
      ),
      radius: Some(t.radius_lg),
      border_width: Some(1.0),
      border_color: Some(t.border),
      shadow,
    }
  })
  node
}

///|
/// Compact status pill badge with theme-aware semantic variants.
pub fn badge(
  label : String,
  variant~ : BadgeVariant = Neutral,
  test_id~ : String? = None,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let resolve_colors = fn(
    t : @ui_dsl.ThemeTokens,
  ) -> (@ui_protocol.Color, @ui_protocol.Color) {
    match variant {
      Neutral => (t.bg_surface_secondary, t.text_secondary)
      Accent => (t.accent_primary, t.text_on_accent)
      Success => (t.success, t.text_on_accent)
      Warning => (t.warning, @ui_protocol.Color::hex(0x0F172AU))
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
    bg=Some(bg0),
    radius=999.0,
    animate=@ui_dsl.theme_transition(),
    test_id~,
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
    }
  })
  node
}

///|
/// Hairline horizontal or vertical separator synced to active theme border token.
pub fn divider(
  vertical~ : Bool = false,
  thickness~ : Float = 1.0,
  test_id~ : String? = None,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let thick = if thickness < (1.0 : Float) { (1.0 : Float) } else { thickness }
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
    bg=Some(t0.border),
    animate=@ui_dsl.theme_transition(),
    test_id~,
  )
  @ui_dsl.bind_visual_style(node, fn() {
    let t = @ui_dsl.use_theme()
    { ..@ui_protocol.VisualStyle::empty(), bg_color: Some(t.border), }
  })
  node
}

///|
/// Controlled checkbox widget with reactive `A11yRole::CheckBox` semantics,
/// pointer click and keyboard (`Space`/`Enter`) toggling, and reactive theming.
pub fn checkbox(
  checked : @ui_reactive.Signal[Bool],
  label~ : String = "",
  disabled~ : Bool = false,
  test_id~ : String? = None,
  on_change~ : (Bool) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let mark = @ui_dsl.text_dyn(
    fn() { if checked.get() { "x" } else { "" } },
    size=12.0,
    weight=@ui_protocol.FontWeight::Bold,
    color=t0.text_on_accent,
  )
  let box_node = @ui_dsl.row(
    width=@ui_protocol.Size::Px(20.0),
    height=@ui_protocol.Size::Px(20.0),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    bg=Some(if checked.peek() { t0.accent_primary } else { t0.bg_surface }),
    radius=5.0,
    border_width=Some(1.5),
    border_color=Some(
      if checked.peek() {
        t0.accent_primary
      } else {
        t0.border
      },
    ),
    animate=@ui_protocol.Transition::spring_duration(
      duration_s=0.18,
      bounce=0.12,
    ),
    children=[mark],
  )
  @ui_dsl.bind_visual_style(box_node, fn() {
    let t = @ui_dsl.use_theme()
    let is_on = checked.get()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(if is_on { t.accent_primary } else { t.bg_surface }),
      radius: Some(5.0),
      border_width: Some(1.5),
      border_color: Some(if is_on { t.accent_primary } else { t.border }),
    }
  })
  @ui_dsl.bind_text_style(mark, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 12.0,
      weight: @ui_protocol.FontWeight::Bold,
      color: t.text_on_accent,
      align: @ui_protocol.TextAlign::Center,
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
      }
    })
    row_children.push(lbl)
  }
  let node = @ui_dsl.row(
    gap=8.0,
    padding=@ui_protocol.Edge::symmetric(vertical=4.0, horizontal=2.0),
    align=@ui_protocol.Align::Center,
    opacity=if disabled { Some((0.5 : Float)) } else { None },
    test_id~,
    children=row_children,
  )
  let _ = @ui_reactive.use_effect(fn() {
    let is_on = checked.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if is_on {
      bits = bits | @ui_protocol.A11Y_STATE_CHECKED
    }
    @ui_protocol.emit_set_semantics(node.id(), {
      role: Some(@ui_protocol.A11yRole::CheckBox),
      label: Some(if label.length() > 0 { label } else { "Checkbox" }),
      value: Some(if is_on { "checked" } else { "unchecked" }),
      description: None,
      state_bits: Some(bits),
    })
  })
  if !disabled {
    let toggle = fn() {
      let next = !checked.peek()
      checked.set(next)
      on_change(next)
    }
    let handler = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          toggle()
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_SPACE ||
          key_code == @ui_protocol.KEY_ENTER => toggle()
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::KeyDown,
      handler,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
  }
  node
}

///|
/// Controlled toggle switch widget (`A11yRole::Switch`) with 120Hz render-thread
/// spring-animated sliding thumb and zero frame-to-frame JS callbacks.
pub fn switch_toggle(
  checked : @ui_reactive.Signal[Bool],
  label~ : String = "",
  disabled~ : Bool = false,
  test_id~ : String? = None,
  on_change~ : (Bool) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let thumb = @ui_dsl.row(
    width=@ui_protocol.Size::Px(18.0),
    height=@ui_protocol.Size::Px(18.0),
    bg=Some(@ui_protocol.Color::hex(0xFFFFFFU)),
    radius=9.0,
    animate=@ui_protocol.Transition::spring_duration(
      duration_s=0.20,
      bounce=0.12,
    ),
  )
  @ui_dsl.bind_transform(thumb, fn() {
    let tx : Float = if checked.get() { 20.0 } else { 0.0 }
    @ui_protocol.Transform2D::translate(tx, 0.0)
  })
  let track = @ui_dsl.row(
    width=@ui_protocol.Size::Px(44.0),
    height=@ui_protocol.Size::Px(24.0),
    padding=@ui_protocol.Edge::all(3.0),
    align=@ui_protocol.Align::Center,
    bg=Some(
      if checked.peek() {
        t0.accent_primary
      } else {
        t0.bg_surface_secondary
      },
    ),
    radius=12.0,
    animate=@ui_protocol.Transition::spring_duration(
      duration_s=0.18,
      bounce=0.0,
    ),
    children=[thumb],
  )
  @ui_dsl.bind_visual_style(track, fn() {
    let t = @ui_dsl.use_theme()
    let is_on = checked.get()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(
        if is_on {
          t.accent_primary
        } else {
          t.bg_surface_secondary
        },
      ),
      radius: Some(12.0),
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
      }
    })
    row_children.push(lbl)
  }
  let node = @ui_dsl.row(
    gap=10.0,
    padding=@ui_protocol.Edge::symmetric(vertical=4.0, horizontal=2.0),
    align=@ui_protocol.Align::Center,
    opacity=if disabled { Some((0.5 : Float)) } else { None },
    test_id~,
    children=row_children,
  )
  let _ = @ui_reactive.use_effect(fn() {
    let is_on = checked.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if is_on {
      bits = bits | @ui_protocol.A11Y_STATE_CHECKED
    }
    @ui_protocol.emit_set_semantics(node.id(), {
      role: Some(@ui_protocol.A11yRole::Switch),
      label: Some(if label.length() > 0 { label } else { "Switch" }),
      value: Some(if is_on { "on" } else { "off" }),
      description: None,
      state_bits: Some(bits),
    })
  })
  if !disabled {
    let toggle = fn() {
      let next = !checked.peek()
      checked.set(next)
      on_change(next)
    }
    let handler = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          toggle()
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_SPACE ||
          key_code == @ui_protocol.KEY_ENTER => toggle()
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::KeyDown,
      handler,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
  }
  node
}

///|
/// Controlled radio button group (`A11yRole::RadioGroup` + `A11yRole::RadioButton`)
/// with click and arrow-key navigation.
pub fn radio_group(
  selected : @ui_reactive.Signal[String],
  options : Array[(String, String)],
  direction~ : @ui_protocol.Direction = @ui_protocol.Direction::Column,
  disabled~ : Bool = false,
  test_id~ : String? = None,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let select_index = fn(idx : Int32) {
    if idx >= 0 && idx < options.length() {
      let (opt_val, _) = options[idx]
      selected.set(opt_val)
      on_change(opt_val)
    }
  }
  let item_nodes : Array[@ui_dsl.Node] = []
  for idx in 0..<options.length() {
    let (opt_val, opt_label) = options[idx]
    let dot = @ui_dsl.row(
      width=@ui_protocol.Size::Px(8.0),
      height=@ui_protocol.Size::Px(8.0),
      radius=4.0,
      bg=Some(t0.accent_primary),
      opacity=Some(if selected.peek() == opt_val { 1.0 } else { 0.0 }),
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
      bg=Some(t0.bg_surface),
      radius=9.0,
      border_width=Some(1.5),
      border_color=Some(
        if selected.peek() == opt_val {
          t0.accent_primary
        } else {
          t0.border
        },
      ),
      animate=@ui_dsl.theme_transition(),
      children=[dot],
    )
    @ui_dsl.bind_visual_style(ring, fn() {
      let t = @ui_dsl.use_theme()
      let is_sel = selected.get() == opt_val
      {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: Some(t.bg_surface),
        radius: Some(9.0),
        border_width: Some(1.5),
        border_color: Some(if is_sel { t.accent_primary } else { t.border }),
      }
    })
    let lbl = @ui_dsl.text(
      opt_label,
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
      }
    })
    let opt_tid = match test_id {
      Some(prefix) => Some("\{prefix}-\{opt_val}")
      None => None
    }
    let item_row = @ui_dsl.row(
      gap=8.0,
      padding=@ui_protocol.Edge::symmetric(vertical=4.0, horizontal=2.0),
      align=@ui_protocol.Align::Center,
      opacity=if disabled { Some((0.5 : Float)) } else { None },
      test_id=opt_tid,
      children=[ring, lbl],
    )
    let _ = @ui_reactive.use_effect(fn() {
      let is_sel = selected.get() == opt_val
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if disabled {
        bits = bits | @ui_protocol.A11Y_STATE_DISABLED
      }
      if is_sel {
        bits = bits |
          @ui_protocol.A11Y_STATE_CHECKED |
          @ui_protocol.A11Y_STATE_SELECTED
      }
      @ui_protocol.emit_set_semantics(item_row.id(), {
        role: Some(@ui_protocol.A11yRole::RadioButton),
        label: Some(opt_label),
        value: Some(opt_val),
        description: None,
        state_bits: Some(bits),
      })
    })
    if !disabled {
      let n = options.length()
      let handler = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => select_index(idx)
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) =>
            if key_code == @ui_protocol.KEY_SPACE ||
              key_code == @ui_protocol.KEY_ENTER {
              select_index(idx)
            } else if key_code == @ui_protocol.KEY_DOWN ||
              key_code == @ui_protocol.KEY_RIGHT {
              select_index((idx + 1) % n)
            } else if key_code == @ui_protocol.KEY_UP ||
              key_code == @ui_protocol.KEY_LEFT {
              select_index((idx + n - 1) % n)
            }
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        item_row.id(),
        @ui_protocol.EventKind::Click,
        handler,
      )
      @ui_protocol.emit_bind_event(
        item_row.id(),
        @ui_protocol.EventKind::KeyDown,
        handler,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
    }
    item_nodes.push(item_row)
  }
  let group_node = match direction {
    @ui_protocol.Direction::Row =>
      @ui_dsl.row(
        gap=14.0,
        align=@ui_protocol.Align::Center,
        test_id~,
        children=item_nodes,
      )
    @ui_protocol.Direction::Column =>
      @ui_dsl.column(gap=6.0, test_id~, children=item_nodes)
  }
  @ui_protocol.emit_set_semantics(group_node.id(), {
    ..@ui_protocol.A11yProps::empty(),
    role: Some(@ui_protocol.A11yRole::RadioGroup),
  })
  group_node
}

///|
/// Controlled range slider widget (`A11yRole::Slider`) supporting pointer click/drag,
/// keyboard (`ArrowLeft`/`ArrowRight`/`Home`/`End`), and semantic `SetValue` automation.
pub fn slider(
  value : @ui_reactive.Signal[Float],
  min~ : Float = 0.0,
  max~ : Float = 100.0,
  step~ : Float = 1.0,
  width~ : Float = 220.0,
  label~ : String = "Slider",
  disabled~ : Bool = false,
  test_id~ : String? = None,
  on_change~ : (Float) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let track_w = if width < (48.0 : Float) { (48.0 : Float) } else { width }
  let thumb_size : Float = 16.0
  let half_thumb = thumb_size * (0.5 : Float)
  let travel = track_w - thumb_size
  let lo = if min <= max { min } else { max }
  let hi = if max >= min { max } else { min }
  let span = if hi - lo > (0.0001 : Float) { hi - lo } else { (1.0 : Float) }
  let ratio_of = fn(v : Float) -> Float { clamp_f32((v - lo) / span, 0.0, 1.0) }
  let fill_width_for = fn(frac : Float) -> Float {
    if frac <= (0.0 : Float) {
      (0.0 : Float)
    } else {
      half_thumb + frac * travel
    }
  }
  let slider_spring = @ui_protocol.Transition::spring_duration(
    duration_s=0.12,
    bounce=0.0,
  )
  let fill_bar = @ui_dsl.row(
    height=@ui_protocol.Size::Px(6.0),
    width=@ui_protocol.Size::Px(fill_width_for(ratio_of(value.peek()))),
    bg=Some(t0.accent_primary),
    radius=3.0,
    animate=slider_spring,
  )
  @ui_dsl.bind_layout_style(fill_bar, fn() {
    let frac = ratio_of(value.get())
    {
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(fill_width_for(frac))),
    }
  })
  @ui_dsl.bind_visual_style(fill_bar, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.accent_primary),
      radius: Some(3.0),
    }
  })
  let track = @ui_dsl.row(
    width=@ui_protocol.Size::Px(track_w),
    height=@ui_protocol.Size::Px(6.0),
    bg=Some(t0.bg_surface_secondary),
    radius=3.0,
    animate=@ui_dsl.theme_transition(),
    children=[fill_bar],
  )
  @ui_dsl.bind_visual_style(track, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface_secondary),
      radius: Some(3.0),
    }
  })
  let thumb = @ui_dsl.row(
    position=Some(@ui_protocol.PositionMode::Absolute),
    left=Some(0.0),
    top=Some(4.0),
    width=@ui_protocol.Size::Px(thumb_size),
    height=@ui_protocol.Size::Px(thumb_size),
    bg=Some(t0.bg_surface),
    radius=thumb_size * (0.5 : Float),
    border_width=Some(2.0),
    border_color=Some(t0.accent_primary),
    animate=slider_spring,
  )
  @ui_dsl.bind_transform(thumb, fn() {
    let frac = ratio_of(value.get())
    let travel = track_w - thumb_size
    @ui_protocol.Transform2D::translate(frac * travel, 0.0)
  })
  @ui_dsl.bind_visual_style(thumb, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      radius: Some(thumb_size * (0.5 : Float)),
      border_width: Some(2.0),
      border_color: Some(t.accent_primary),
    }
  })
  let node = @ui_dsl.row(
    width=@ui_protocol.Size::Px(track_w),
    height=@ui_protocol.Size::Px(24.0),
    align=@ui_protocol.Align::Center,
    opacity=if disabled { Some((0.5 : Float)) } else { None },
    test_id~,
    children=[track, thumb],
  )
  let _ = @ui_reactive.use_effect(fn() {
    let cur = value.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    @ui_protocol.emit_set_semantics(node.id(), {
      role: Some(@ui_protocol.A11yRole::Slider),
      label: Some(label),
      value: Some(format_slider_value(cur)),
      description: None,
      state_bits: Some(bits),
    })
  })
  if !disabled {
    let dragging : Ref[Bool] = Ref(false)
    let commit_val = fn(raw : Float) {
      let next = snap_slider_value(raw, lo, hi, step)
      value.set(next)
      on_change(next)
    }
    let from_local_x = fn(lx : Float) {
      let frac = clamp_f32((lx - half_thumb) / travel, 0.0, 1.0)
      commit_val(lo + frac * span)
    }
    let eff_step = if step > (0.0 : Float) {
      step
    } else {
      span * (0.05 : Float)
    }
    let set_drag_mode = fn(active : Bool) {
      let tr = if active {
        @ui_protocol.Transition::Instant
      } else {
        slider_spring
      }
      @ui_protocol.emit_set_transition(thumb.id(), 0xFFFFU, tr)
      @ui_protocol.emit_set_transition(fill_bar.id(), 0xFFFFU, tr)
    }
    let handler = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          local_x~,
          ..
        ) => {
          dragging.val = true
          set_drag_mode(true)
          from_local_x(local_x)
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerMove,
          local_x~,
          ..
        ) => if dragging.val { from_local_x(local_x) }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          ..
        ) => {
          dragging.val = false
          set_drag_mode(false)
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::Click,
          local_x~,
          ..
        ) => from_local_x(local_x)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_RIGHT ||
            key_code == @ui_protocol.KEY_UP {
            commit_val(value.peek() + eff_step)
          } else if key_code == @ui_protocol.KEY_LEFT ||
            key_code == @ui_protocol.KEY_DOWN {
            commit_val(value.peek() - eff_step)
          } else if key_code == @ui_protocol.KEY_HOME {
            commit_val(lo)
          } else if key_code == @ui_protocol.KEY_END {
            commit_val(hi)
          }
        @ui_protocol.EventFrame::Text(content~, ..) =>
          if parse_float_simple(content) is Some(parsed) {
            commit_val(parsed)
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerDown,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerMove,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::PointerUp,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::KeyDown,
      handler,
    )
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::TextInput,
      handler,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
  }
  node
}

///|
/// Determinate progress bar widget (`A11yRole::ProgressBar`) with reactive width updates.
pub fn progress_bar(
  value : () -> Float,
  max~ : Float = 100.0,
  width~ : Float = 220.0,
  height~ : Float = 8.0,
  label~ : String = "Progress",
  test_id~ : String? = None,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let bar_w = if width < (24.0 : Float) { (24.0 : Float) } else { width }
  let bar_h = if height < (4.0 : Float) { (4.0 : Float) } else { height }
  let denom = if max > (0.0001 : Float) { max } else { (1.0 : Float) }
  let rad = bar_h * (0.5 : Float)
  let fill = @ui_dsl.row(
    width=@ui_protocol.Size::Px(0.0),
    height=@ui_protocol.Size::Px(bar_h),
    bg=Some(t0.accent_primary),
    radius=rad,
    animate=@ui_protocol.Transition::spring_duration(
      duration_s=0.20,
      bounce=0.0,
    ),
  )
  @ui_dsl.bind_layout_style(fill, fn() {
    let frac = clamp_f32(value() / denom, 0.0, 1.0)
    {
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Px(frac * bar_w)),
    }
  })
  @ui_dsl.bind_visual_style(fill, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.accent_primary),
      radius: Some(rad),
    }
  })
  let node = @ui_dsl.row(
    width=@ui_protocol.Size::Px(bar_w),
    height=@ui_protocol.Size::Px(bar_h),
    bg=Some(t0.bg_surface_secondary),
    radius=rad,
    animate=@ui_dsl.theme_transition(),
    test_id~,
    children=[fill],
  )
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
  node
}
