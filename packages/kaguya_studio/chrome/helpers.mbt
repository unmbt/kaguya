///|
fn color_alpha(c : @ui_protocol.Color, alpha : Byte) -> @ui_protocol.Color {
  { ..c, a: alpha, }
}

///|
fn transparent() -> @ui_protocol.Color {
  @ui_protocol.Color::rgba(0, 0, 0, 0.0)
}

///|
fn opt_test_id(tid : String) -> String? {
  if tid.is_empty() {
    None
  } else {
    Some(tid)
  }
}

///|
fn estimate_code_height(
  code : String,
  min_h~ : Float = 90.0,
  max_h~ : Float = 260.0,
) -> Float {
  let mut lines = 1
  for ch in code {
    if ch == '\n' {
      lines = lines + 1
    }
  }
  let h = Float::from_int(lines) * (20.0 : Float) + (28.0 : Float)
  if h < min_h {
    min_h
  } else if h > max_h {
    max_h
  } else {
    h
  }
}

///|
fn format_scale_1dp(v : Float) -> String {
  let scaled = (v * (10.0 : Float) + (0.5 : Float)).to_int()
  let whole = scaled / 10
  let frac = scaled % 10
  "\{whole}.\{frac}x"
}

///|
fn char_display_units(ch : Char) -> Int32 {
  let code = ch.to_int()
  if code >= 0x1100 {
    2
  } else {
    1
  }
}

///|
/// Soft-wrap long single-line copy into multi-line text using CJK-aware display width units,
/// preserving explicit newlines and avoiding right-edge clipping in cards and docs.
pub fn soft_wrap_text(text : String, max_units : Int32) -> String {
  if max_units <= 4 || text.is_empty() {
    return text
  }
  let out = StringBuilder()
  let mut col = 0
  for ch in text {
    if ch == '\n' {
      out.write_char('\n')
      col = 0
      continue
    }
    let u = char_display_units(ch)
    if col > 0 && col + u > max_units {
      out.write_char('\n')
      col = 0
      if ch == ' ' {
        continue
      }
    }
    out.write_char(ch)
    col = col + u
  }
  out.to_string()
}

///|
fn themed_text(
  content : String,
  size~ : Float = 14.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  align~ : @ui_protocol.TextAlign = @ui_protocol.TextAlign::Left,
  color_fn~ : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let init_color = @ui_reactive.untracked(fn() { color_fn(t0) })
  let node = @ui_dsl.text(
    content,
    size~,
    weight~,
    color=init_color,
    align~,
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  @ui_dsl.bind_text_style(node, fn() {
    let t = @ui_dsl.use_theme()
    { font_size: size, weight, color: color_fn(t), align, monospace: false, }
  })
  node
}

///|
fn themed_text_dyn(
  content : () -> String,
  size~ : Float = 14.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  align~ : @ui_protocol.TextAlign = @ui_protocol.TextAlign::Left,
  overflow? : @ui_protocol.TextOverflow,
  animate? : @ui_protocol.Transition,
  color_fn~ : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  weight_fn? : () -> @ui_protocol.FontWeight,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let init_color = @ui_reactive.untracked(fn() { color_fn(t0) })
  let eff_anim = match animate {
    Some(tr) => tr
    None => @ui_dsl.theme_transition()
  }
  let node = @ui_dsl.text_dyn(
    content,
    size~,
    weight~,
    color=init_color,
    align~,
    overflow?,
    animate=eff_anim,
    test_id?,
  )
  @ui_dsl.bind_text_style(node, fn() {
    let t = @ui_dsl.use_theme()
    let eff_weight = match weight_fn {
      Some(wf) => wf()
      None => weight
    }
    {
      font_size: size,
      weight: eff_weight,
      color: color_fn(t),
      align,
      monospace: false,
    }
  })
  node
}

///|
fn bind_clickable(
  node : @ui_dsl.Node,
  label : String,
  role~ : @ui_protocol.A11yRole = @ui_protocol.A11yRole::Button,
  selected? : () -> Bool,
  on_click : () -> Unit,
) -> @ui_dsl.Node {
  match selected {
    Some(is_sel) => {
      let _ = @ui_reactive.use_effect(fn() {
        let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
        if is_sel() {
          bits = bits | @ui_protocol.A11Y_STATE_SELECTED
        }
        @ui_protocol.emit_set_semantics(node.id(), {
          role: Some(role),
          label: Some(label),
          value: None,
          description: None,
          state_bits: Some(bits),
        })
      })
    }
    None =>
      @ui_protocol.emit_set_semantics(node.id(), {
        role: Some(role),
        label: Some(label),
        value: None,
        description: None,
        state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
      })
  }
  let hid = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
        on_click()
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) if key_code == @ui_protocol.KEY_ENTER ||
        key_code == @ui_protocol.KEY_SPACE => on_click()
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(node.id(), @ui_protocol.EventKind::Click, hid)
  @ui_protocol.emit_bind_event(node.id(), @ui_protocol.EventKind::KeyDown, hid)
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  node
}
