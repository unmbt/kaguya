///|
/// Production form & media widgets benchmarked against Naive UI (`NInput[type=textarea]`,
/// `NRate`, `NColorPicker` HSV+Alpha, `NUpload`, `NSelect[multiple]`, `NCascader`,
/// `NImagePreview`, `NBackTop`).
///
/// 100% pure MoonBit dual-target (`--target all`), zero external dependencies,
/// Run-Once compliant, and 120Hz render-thread animated.

///|
fn fw_clamp_f(v : Float, lo : Float, hi : Float) -> Float {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn fw_clamp_d(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn fw_clamp_i(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn fw_input_transition() -> @ui_protocol.Transition {
  @ui_protocol.Transition::Tween(
    duration_ms=200.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
}

///|
fn fw_popup_exit_transition() -> @ui_protocol.Transition {
  @ui_protocol.Transition::Tween(
    duration_ms=135.0,
    easing=@ui_protocol.Easing::EaseIn,
  )
}

///|
fn fw_focus_glow(
  c : @ui_protocol.Color,
  active : Bool,
) -> @ui_protocol.BoxShadow {
  @ui_dsl.use_theme_peek().focus_ring_shadow(active, color=c)
}

///|
fn fw_popup_shadow() -> @ui_protocol.BoxShadow {
  @ui_protocol.BoxShadow::new(
    offset_y=8.0,
    blur=22.0,
    color=@ui_protocol.Color::rgba(0, 0, 0, 0.26),
  )
}

///|
fn fw_clamp_popup_pos(
  r : @ui_dsl.NodeRect,
  panel_w : Float,
  panel_h : Float,
) -> (Float, Float) {
  let (vp_w_raw, vp_h_raw) = @ui_protocol.viewport_size()
  let vp_w = if vp_w_raw > (0.0 : Float) { vp_w_raw } else { (1280.0 : Float) }
  let vp_h = if vp_h_raw > (0.0 : Float) { vp_h_raw } else { (720.0 : Float) }
  let margin : Float = 8.0
  let gap : Float = 6.0
  let mut left_px = r.x
  let max_left = vp_w - panel_w - margin
  if left_px > max_left {
    left_px = max_left
  }
  if left_px < margin {
    left_px = margin
  }
  let below_top = r.y + r.height + gap
  let above_top = r.y - panel_h - gap
  let top_px = if below_top + panel_h <= vp_h - margin {
    below_top
  } else if above_top >= margin {
    above_top
  } else {
    let clamped = vp_h - panel_h - margin
    if clamped < margin {
      margin
    } else {
      clamped
    }
  }
  (left_px, top_px)
}

///|
fn fw_to_lower_ascii(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for c in s {
    if c >= 'A' && c <= 'Z' {
      sb.write_char(Int32::unsafe_to_char(c.to_int() + 32))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn fw_unicode_len(s : String) -> Int32 {
  let mut n = 0
  for _ in s {
    n += 1
  }
  n
}

///|
fn fw_truncate_chars(s : String, max_len : Int32) -> String {
  if max_len <= 0 {
    return ""
  }
  let mut n = 0
  let sb = StringBuilder(capacity=s.length())
  for c in s {
    if n >= max_len {
      break
    }
    sb.write_char(c)
    n += 1
  }
  sb.to_string()
}

///|
fn fw_count_lines(s : String) -> Int32 {
  let mut lines = 1
  for c in s {
    if c == '\n' {
      lines += 1
    }
  }
  lines
}

///|
fn fw_count_visual_lines(
  s : String,
  content_width : Float,
  font_size : Float,
) -> Int32 {
  if content_width <= (24.0 : Float) || font_size <= (1.0 : Float) {
    return fw_count_lines(s)
  }
  let ascii_w = font_size * (0.6 : Float)
  let cjk_w = font_size
  let mut lines = 1
  let mut line_w : Float = 0.0
  for c in s {
    if c == '\n' {
      lines += 1
      line_w = 0.0
    } else {
      let cw = if c.to_int() > 0x7F { cjk_w } else { ascii_w }
      if line_w > (0.0 : Float) && line_w + cw > content_width {
        lines += 1
        line_w = cw
      } else {
        line_w = line_w + cw
      }
    }
  }
  lines
}

///|
fn fw_caret_visual_line(
  s : String,
  caret_idx : Int32,
  content_width : Float,
  font_size : Float,
) -> Int32 {
  if caret_idx <= 0 {
    return 0
  }
  let wrap_enabled = content_width > (24.0 : Float) && font_size > (1.0 : Float)
  let ascii_w = font_size * (0.6 : Float)
  let cjk_w = font_size
  let mut line = 0
  let mut line_w : Float = 0.0
  let mut idx = 0
  for c in s {
    if idx >= caret_idx {
      break
    }
    if c == '\n' {
      line += 1
      line_w = 0.0
    } else if wrap_enabled {
      let cw = if c.to_int() > 0x7F { cjk_w } else { ascii_w }
      if line_w > (0.0 : Float) && line_w + cw > content_width {
        line += 1
        line_w = cw
      } else {
        line_w = line_w + cw
      }
    }
    idx += 1
  }
  line
}

///|
fn fw_format_1dp(v : Double) -> String {
  let scaled = (v * 10.0 + 0.5).to_int()
  let whole = scaled / 10
  let rem = scaled % 10
  if rem == 0 {
    "\{whole}"
  } else {
    "\{whole}.\{rem}"
  }
}

///|
fn fw_format_bytes(bytes : Int64) -> String {
  if bytes < 0L {
    return "0 B"
  }
  if bytes < 1024L {
    return "\{bytes} B"
  }
  let kb = bytes.to_double() / 1024.0
  if kb < 1024.0 {
    return "\{fw_format_1dp(kb)} KB"
  }
  let mb = kb / 1024.0
  if mb < 1024.0 {
    return "\{fw_format_1dp(mb)} MB"
  }
  let gb = mb / 1024.0
  "\{fw_format_1dp(gb)} GB"
}

///|
// ============================================================================
// 1. Textarea (Naive UI NInput[type="textarea"] with autosize & character count)
// ============================================================================

///|
/// Production multiline textarea with `autosize` (`min_rows`..`max_rows`), optional
/// `max_length` enforcement + live bottom-right character counter (`show_count`),
/// Naive UI hover/focus glow border transitions, undo/redo (`Ctrl+Z`/`Ctrl+Y`),
/// multiline selection, `Ctrl+Enter` submit, and `A11yRole::MultilineTextInput`.
pub fn textarea(
  value : @ui_reactive.Signal[String],
  placeholder~ : String = "",
  size? : @ui_dsl.ControlSize,
  status? : InputStatus,
  clearable~ : Bool = false,
  autosize~ : Bool = true,
  min_rows~ : Int32 = 3,
  max_rows~ : Int32 = 8,
  max_length? : Int32,
  show_count~ : Bool = false,
  disabled~ : Bool = false,
  read_only~ : Bool = false,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  font_size? : Float,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
  on_submit~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (eff_size, eff_status, disabled) = resolve_form_control(
    size, status, disabled,
  )
  let font_size = match font_size {
    Some(fs) => fs
    None => eff_size.font_size(@ui_dsl.use_theme_peek())
  }
  let eff_min = if min_rows < 1 { 1 } else { min_rows }
  let eff_max = if max_rows < eff_min { eff_min } else { max_rows }
  let line_h = font_size * (1.45 : Float)
  let clamp_text = fn(raw : String) -> String {
    match max_length {
      Some(limit) =>
        if limit >= 0 && fw_unicode_len(raw) > limit {
          fw_truncate_chars(raw, limit)
        } else {
          raw
        }
      None => raw
    }
  }
  let compute_height = fn(cur : String, content_w : Float) -> Float {
    let rows = if autosize {
      fw_clamp_i(
        fw_count_visual_lines(cur, content_w, font_size),
        eff_min,
        eff_max,
      )
    } else {
      eff_min
    }
    Float::from_int(rows) * line_h + (16.0 : Float)
  }

  let init_val = clamp_text(value.peek())
  let editor = TextEditState::new(initial=init_val, multiline=true)
  let container_id : Ref[@ui_protocol.NodeId?] = Ref(None)
  let focused = @ui_reactive.use_signal(false)
  let hovered = @ui_reactive.use_signal(false)
  let t0 = @ui_dsl.use_theme_peek()
  let area_cursor = if disabled {
    @ui_protocol.CursorIcon::NotAllowed
  } else {
    @ui_protocol.CursorIcon::Text
  }

  let text_node = @ui_dsl.text_dyn(
    fn() {
      let cur = value.get()
      editor.sync_external(cur)
      if container_id.val is Some(cid) {
        @ui_protocol.emit_set_semantics(cid, {
          ..@ui_protocol.A11yProps::empty(),
          value: Some(cur),
        })
      }
      if cur.length() == 0 {
        placeholder
      } else {
        cur
      }
    },
    size=font_size,
    color=if init_val.length() == 0 { t0.text_muted } else { t0.text_primary },
    cursor=area_cursor,
    animate=@ui_dsl.theme_transition(),
  )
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

  @ui_protocol.emit_set_layout(text_node.id(), {
    ..@ui_protocol.LayoutStyle::empty(),
    width: Some(@ui_protocol.Size::Fill),
    min_width: Some(@ui_protocol.Size::Px(0.0)),
  })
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

  let pad_x : Float = 12.0
  let pad_y : Float = 8.0
  let inner = @ui_dsl.column(
    padding=@ui_protocol.Edge::symmetric(vertical=pad_y, horizontal=pad_x),
    width=@ui_protocol.Size::Fill,
    children=[text_node],
  )
  let scroll_tid = match test_id {
    Some(tid) => Some("\{tid}-scroll")
    None => None
  }
  let scroll_box = @ui_dsl.scroll_container(
    style=@ui_dsl.Style::of([@ui_dsl.cursor(area_cursor)]),
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Px(compute_height(init_val, 0.0)),
    scrollbar_mode=@ui_protocol.ScrollbarMode::Overlay,
    test_id?=scroll_tid,
    children=[inner],
  )
  let scroll_rect = @ui_dsl.use_node_rect(scroll_box)
  let inner_rect = @ui_dsl.use_node_rect(inner)
  let cur_scroll_y : Ref[Float] = Ref(0.0)
  let scroll_hid = @ui_protocol.register_handler(fn(evt) {
    if evt is @ui_protocol.EventFrame::Scroll(scroll_y~, ..) {
      cur_scroll_y.val = if scroll_y < (0.0 : Float) {
        (0.0 : Float)
      } else {
        scroll_y
      }
    }
  })
  @ui_protocol.emit_bind_event(
    scroll_box.id(),
    @ui_protocol.EventKind::Scroll,
    scroll_hid,
  )
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(scroll_hid) })
  if autosize {
    @ui_dsl.bind_layout_style(scroll_box, fn() {
      let box_w = scroll_rect.get().width
      let content_w = if box_w > (40.0 : Float) {
        box_w - pad_x * (2.0 : Float)
      } else {
        (0.0 : Float)
      }
      let h = compute_height(value.get(), content_w)
      {
        ..@ui_protocol.LayoutStyle::empty(),
        height: Some(@ui_protocol.Size::Px(h)),
      }
    })
  }

  let wrapper_children : Array[@ui_dsl.Node] = [scroll_box]
  if clearable || show_count {
    let footer_items : Array[@ui_dsl.Node] = []
    if clearable && !disabled && !read_only {
      let clr_node = @ui_dsl.show(fn() { !value.get().is_empty() }, fn() {
        let clr_txt = @ui_dsl.text(
          "×",
          size=12.0,
          color=@ui_dsl.use_theme_peek().text_muted,
        )
        @ui_dsl.bind_text_style(clr_txt, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 12.0,
            weight: @ui_protocol.FontWeight::Medium,
            color: t.text_muted,
            align: @ui_protocol.TextAlign::Center,
            monospace: false,
          }
        })
        let clr_btn = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.pad_xy(6.0, 1.0),
            @ui_dsl.radius(4.0),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          ]),
          test_id?=test_id.map(fn(tid) { "\{tid}-clear" }),
          children=[clr_txt],
        )
        @ui_base.headless_button(clr_btn, "Clear textarea", on_press=fn() {
          editor.sync_external("")
          value.set("")
          on_change("")
        })
      })
      footer_items.push(clr_node)
    }
    if show_count {
      let count_tid = match test_id {
        Some(tid) => Some("\{tid}-count")
        None => None
      }
      let count_txt = @ui_dsl.text_dyn(
        fn() {
          let len = fw_unicode_len(value.get())
          match max_length {
            Some(limit) => "\{len} / \{limit}"
            None => "\{len}"
          }
        },
        size=11.5,
        color=t0.text_muted,
        align=@ui_protocol.TextAlign::Right,
        animate=@ui_dsl.theme_transition(),
        test_id?=count_tid,
      )
      @ui_dsl.bind_text_style(count_txt, fn() {
        let t = @ui_dsl.use_theme()
        let len = fw_unicode_len(value.get())
        let at_limit = match max_length {
          Some(limit) => limit >= 0 && len >= limit
          None => false
        }
        {
          font_size: 11.5,
          weight: @ui_protocol.FontWeight::Regular,
          color: if at_limit {
            t.danger
          } else {
            t.text_muted
          },
          align: @ui_protocol.TextAlign::Right,
          monospace: false,
        }
      })
      footer_items.push(count_txt)
    }
    let count_row = @ui_dsl.row(
      width=@ui_protocol.Size::Fill,
      gap=8.0,
      padding=@ui_protocol.Edge::only(right=10.0, bottom=5.0),
      align=@ui_protocol.Align::Center,
      justify=@ui_protocol.Justify::End,
      children=footer_items,
    )
    wrapper_children.push(count_row)
  }

  let node = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.clip_overflow(),
      @ui_dsl.cursor(area_cursor),
    ]),
    width~,
    bg=t0.bg_surface,
    radius=eff_size.radius(t0),
    border_width=1.0,
    border_color=t0.border,
    opacity?=if disabled { Some((0.5 : Float)) } else { None },
    animate=fw_input_transition(),
    test_id?,
    children=wrapper_children,
  )
  @ui_dsl.bind_visual_style(node, fn() {
    let t = @ui_dsl.use_theme()
    let is_focused = !disabled && focused.get()
    let is_hovered = !disabled && hovered.get()
    let st = eff_status()
    let (border_col, ring_col) = match st {
      Error => (t.danger, t.danger)
      Warning => (t.warning, t.warning)
      Default =>
        (
          if disabled {
            t.border
          } else if is_focused {
            t.border_focus
          } else if is_hovered {
            t.accent_hover
          } else {
            t.border
          },
          t.border_focus,
        )
    }
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      radius: Some(eff_size.radius(t)),
      border_width: Some((1.0 : Float)),
      border_color: Some(border_col),
      shadow: Some(fw_focus_glow(ring_col, is_focused)),
      opacity: Some(if disabled { (0.5 : Float) } else { (1.0 : Float) }),
      cursor: Some(area_cursor),
      clip_overflow: Some(true),
    }
  })

  container_id.val = Some(node.id())
  let mut state_bits = @ui_protocol.A11Y_STATE_FOCUSABLE
  if disabled {
    state_bits = state_bits | @ui_protocol.A11Y_STATE_DISABLED
  }
  if read_only {
    state_bits = state_bits | @ui_protocol.A11Y_STATE_READ_ONLY
  }
  @ui_protocol.emit_set_semantics(node.id(), {
    role: Some(@ui_protocol.A11yRole::MultilineTextInput),
    label: Some(placeholder),
    value: Some(init_val),
    description: None,
    state_bits: Some(state_bits),
  })

  if !disabled {
    let owner_id = text_node.id().value
    let dragging : Ref[Bool] = Ref(false)
    let dragged : Ref[Bool] = Ref(false)
    let last_local_x : Ref[Float] = Ref(0.0)
    let last_local_y : Ref[Float] = Ref(0.0)
    let edge_timer_active : Ref[Bool] = Ref(false)
    let node_rect_ref : Ref[@ui_dsl.NodeRect] = Ref({
      x: (0.0 : Float),
      y: (0.0 : Float),
      width: (0.0 : Float),
      height: (0.0 : Float),
    })

    let start_edge_timer = fn() {
      if !edge_timer_active.val {
        edge_timer_active.val = true
        @ui_protocol.begin_frame_timer()
      }
    }
    let stop_edge_timer = fn() {
      if edge_timer_active.val {
        edge_timer_active.val = false
        @ui_protocol.end_frame_timer()
      }
    }
    let viewport_metrics = fn() -> (Float, Float, Float, Float) {
      let nr = node_rect_ref.val
      let sr = scroll_rect.peek()
      let (off_x, off_y) = if nr.width > (0.0 : Float) &&
        sr.width > (0.0 : Float) {
        (sr.x - nr.x, sr.y - nr.y)
      } else {
        ((0.0 : Float), (0.0 : Float))
      }
      let content_w = if sr.width > pad_x * (2.0 : Float) + (12.0 : Float) {
        sr.width - pad_x * (2.0 : Float)
      } else {
        (0.0 : Float)
      }
      let vp_h = if sr.height > (1.0 : Float) {
        sr.height
      } else {
        compute_height(editor.text(), content_w)
      }
      (off_x, off_y, content_w, vp_h)
    }
    let max_scroll_y = fn() -> Float {
      let (_, _, content_w, vp_h) = viewport_metrics()
      let ir = inner_rect.peek()
      let content_h = if ir.height > (1.0 : Float) {
        ir.height
      } else {
        let lines = fw_count_visual_lines(editor.text(), content_w, font_size)
        Float::from_int(lines) * line_h + pad_y * (2.0 : Float)
      }
      let diff = content_h - vp_h
      if diff > (0.0 : Float) {
        diff
      } else {
        (0.0 : Float)
      }
    }
    let apply_scroll_y = fn(raw_y : Float) -> Bool {
      let clamped = fw_clamp_f(raw_y, 0.0, max_scroll_y())
      let diff = clamped - cur_scroll_y.val
      if diff > (0.01 : Float) || diff < (-0.01 : Float) {
        cur_scroll_y.val = clamped
        @ui_protocol.scroll_to(scroll_box.id(), 0.0, clamped, smooth=false)
        true
      } else {
        false
      }
    }
    let ensure_caret_visible = fn() -> Unit {
      let (_, _, content_w, vp_h) = viewport_metrics()
      let max_y = max_scroll_y()
      if cur_scroll_y.val > max_y {
        let _ = apply_scroll_y(max_y)
      }
      if max_y <= (0.0 : Float) || vp_h <= pad_y * (2.0 : Float) {
        return
      }
      let caret_line = fw_caret_visual_line(
        editor.text(),
        editor.caret(),
        content_w,
        font_size,
      )
      let caret_top = pad_y + Float::from_int(caret_line) * line_h
      let caret_bottom = caret_top + line_h
      let sy = cur_scroll_y.val
      if caret_top < sy + pad_y {
        let _ = apply_scroll_y(caret_top - pad_y)
      } else if caret_bottom > sy + vp_h - pad_y {
        let _ = apply_scroll_y(caret_bottom - vp_h + pad_y)
      }
    }

    let clear_selection = fn() {
      dragging.val = false
      dragged.val = false
      stop_edge_timer()
      editor.set_caret(editor.caret(), select=false)
      sync_selection()
    }
    let commit_editor = fn() {
      let raw = editor.text()
      let clamped = clamp_text(raw)
      if clamped != raw {
        editor.sync_external(clamped)
      }
      if value.peek() != clamped {
        value.set(clamped)
        on_change(clamped)
      }
      sync_selection()
      ensure_caret_visible()
      @ui_dsl.next_frame(fn() { ensure_caret_visible() })
    }
    let hit_pos = fn(local_x : Float, local_y : Float) -> Int32 {
      if editor.text().length() == 0 {
        return 0
      }
      let (off_x, off_y, _, _) = viewport_metrics()
      let vp_x = local_x - off_x
      let vp_y = local_y - off_y
      let scrolled_y = vp_y + cur_scroll_y.val
      match
        @ui_protocol.hit_test_text(
          text_node.id(),
          vp_x - pad_x,
          scrolled_y - pad_y,
        ) {
        Some(idx) => idx
        None =>
          editor.hit_test_approx(vp_x, scrolled_y, font_size, pad_x, pad_y)
      }
    }
    let compute_edge_delta = fn(local_y : Float, dt_ms : Double) -> Float {
      let (_, off_y, _, vp_h) = viewport_metrics()
      let max_y = max_scroll_y()
      if max_y <= (0.0 : Float) || vp_h <= (4.0 : Float) {
        return (0.0 : Float)
      }
      let vp_y = local_y - off_y
      let edge_zone : Float = 6.0
      let dt_sec = Float::from_double(fw_clamp_d(dt_ms, 1.0, 50.0) / 1000.0)
      if vp_y < edge_zone && cur_scroll_y.val > (0.0 : Float) {
        let overshoot = edge_zone - vp_y
        let speed = fw_clamp_f(
          (160.0 : Float) + overshoot * (7.0 : Float),
          160.0,
          960.0,
        )
        -speed * dt_sec
      } else if vp_y > vp_h - edge_zone && cur_scroll_y.val < max_y {
        let overshoot = vp_y - (vp_h - edge_zone)
        let speed = fw_clamp_f(
          (160.0 : Float) + overshoot * (7.0 : Float),
          160.0,
          960.0,
        )
        speed * dt_sec
      } else {
        (0.0 : Float)
      }
    }
    let step_edge_drag_scroll = fn(dt_ms : Double) -> Bool {
      if !dragging.val {
        stop_edge_timer()
        return false
      }
      let delta = compute_edge_delta(last_local_y.val, dt_ms)
      if delta == (0.0 : Float) {
        stop_edge_timer()
        return false
      }
      let moved = apply_scroll_y(cur_scroll_y.val + delta)
      if moved {
        let pos = hit_pos(last_local_x.val, last_local_y.val)
        if pos != editor.caret() {
          dragged.val = true
        }
        editor.set_caret(pos, select=true)
        sync_selection()
      }
      let next_delta = compute_edge_delta(last_local_y.val, 16.0)
      if next_delta == (0.0 : Float) {
        stop_edge_timer()
      }
      moved
    }

    @ui_dsl.on_frame_step(fn(dt_ms) {
      if dragging.val && edge_timer_active.val {
        let _ = step_edge_drag_scroll(dt_ms)
      }
    })

    let input_handler = @ui_protocol.register_handler(fn(evt) {
      editor.sync_external(value.peek())
      match evt {
        @ui_protocol.EventFrame::LayoutChanged(x~, y~, width~, height~) =>
          node_rect_ref.val = { x, y, width, height, }
        @ui_protocol.EventFrame::Focus(focused=is_f) => {
          focused.set(is_f)
          if !is_f {
            clear_selection()
            release_active_text_selection(owner_id)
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
        @ui_protocol.EventFrame::Text(content~, ..) =>
          if !read_only && editor.insert_text(content) {
            commit_editor()
          }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          modifiers~,
          ..
        ) =>
          match editor.handle_key(key_code, modifiers, read_only~) {
            TextKeyAction::TextChanged => commit_editor()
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
          last_local_x.val = local_x
          last_local_y.val = local_y
          stop_edge_timer()
          sync_selection()
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerMove,
          local_x~,
          local_y~,
          ..
        ) =>
          if dragging.val {
            last_local_x.val = local_x
            last_local_y.val = local_y
            let edge_delta = compute_edge_delta(local_y, 16.0)
            if edge_delta != (0.0 : Float) {
              let _ = apply_scroll_y(cur_scroll_y.val + edge_delta)
              start_edge_timer()
            } else {
              stop_edge_timer()
            }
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
          stop_edge_timer()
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
      stop_edge_timer()
      release_active_text_selection(owner_id)
      @ui_protocol.unregister_handler(input_handler)
    })
  }
  node
}

///|
// ============================================================================
// 2. Rate (Naive UI NRate star rating with half-star & keyboard support)
// ============================================================================

///|
/// Naive UI-inspired star rating widget (`A11yRole::Slider`) with interactive hover
/// preview, left/right half-star detection (`allow_half=true`), `allow_clear`,
/// spring scale feedback, and `ArrowLeft`/`ArrowRight`/`Home`/`End` keyboard control.
pub fn rate(
  value : @ui_reactive.Signal[Double],
  count~ : Int32 = 5,
  allow_half~ : Bool = false,
  allow_clear~ : Bool = true,
  clearable? : Bool,
  read_only~ : Bool = false,
  size~ : Float = 22.0,
  color? : @ui_protocol.Color,
  icon_char~ : String = "★",
  icon_node? : () -> @ui_dsl.Node,
  render_icon? : (Int32, Bool) -> @ui_dsl.Node,
  tooltips~ : Array[String] = [],
  on_hover_change? : (Double?) -> Unit,
  test_id? : String,
  on_change~ : (Double) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let eff_clearable = match clearable {
    Some(c) => c
    None => allow_clear
  }
  let n = if count < 1 { 1 } else { count }
  let max_val = n.to_double()
  let step : Double = if allow_half { 0.5 } else { 1.0 }
  let star_size = if size < (12.0 : Float) { (12.0 : Float) } else { size }
  let star_box_w = star_size + (6.0 : Float)
  let star_box_h = star_size * (1.35 : Float) + (2.0 : Float)
  let active_col = match color {
    Some(c) => c
    None => @ui_protocol.Color::hex(0xF5A623U)
  }
  let hover_val : @ui_reactive.Signal[Double?] = @ui_reactive.use_signal(None)
  let hovered_idx : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(-1)
  let t0 = @ui_dsl.use_theme_peek()

  let effective_val = fn() -> Double {
    match hover_val.get() {
      Some(hv) => hv
      None => value.get()
    }
  }
  let commit_rating = fn(candidate : Double) {
    let clamped = fw_clamp_d(candidate, 0.0, max_val)
    let next = if eff_clearable && (clamped - value.peek()).abs() < 1.0e-6 {
      0.0
    } else {
      clamped
    }
    value.set(next)
    on_change(next)
  }
  if on_hover_change is Some(hcb) {
    let _ = @ui_reactive.use_effect(fn() { hcb(hover_val.get()) })
  }

  let star_nodes : Array[@ui_dsl.Node] = Array(capacity=n)
  for i in 0..<n {
    let idx = i
    let star_num = (idx + 1).to_double()
    let half_num = star_num - 0.5
    let star_tid = match test_id {
      Some(prefix) => Some("\{prefix}-star-\{idx + 1}")
      None => None
    }

    let base_glyph : @ui_dsl.Node = match render_icon {
      Some(ri) => {
        let holder = @ui_dsl.show(
          fn() { effective_val() >= star_num - 1.0e-6 },
          fallback=fn() { ri(idx, false) },
          fn() { ri(idx, true) },
        )
        @ui_dsl.row(
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::Center,
          children=[holder],
        )
      }
      None =>
        match icon_node {
          Some(render_custom) => {
            let holder = @ui_dsl.row(
              align=@ui_protocol.Align::Center,
              justify=@ui_protocol.Justify::Center,
              children=[render_custom()],
            )
            @ui_dsl.bind_visual_style(holder, fn() {
              let v = effective_val()
              let is_full = v >= star_num - 1.0e-6
              {
                ..@ui_protocol.VisualStyle::empty(),
                opacity: Some(
                  if is_full {
                    (1.0 : Float)
                  } else {
                    (0.30 : Float)
                  },
                ),
              }
            })
            holder
          }
          None => {
            let g = @ui_dsl.text(
              icon_char,
              size=star_size,
              color=t0.border_strong,
              align=@ui_protocol.TextAlign::Center,
            )
            @ui_dsl.bind_text_style(g, fn() {
              let t = @ui_dsl.use_theme()
              let v = effective_val()
              let is_full = v >= star_num - 1.0e-6
              {
                font_size: star_size,
                weight: @ui_protocol.FontWeight::Regular,
                color: if is_full {
                  active_col
                } else {
                  t.border_strong
                },
                align: @ui_protocol.TextAlign::Center,
                monospace: false,
              }
            })
            g
          }
        }
    }

    let star_children : Array[@ui_dsl.Node] = [base_glyph]
    if allow_half {
      let half_glyph : @ui_dsl.Node = match render_icon {
        Some(ri) => ri(idx, true)
        None =>
          match icon_node {
            Some(rc) => rc()
            None =>
              @ui_dsl.text(
                icon_char,
                size=star_size,
                color=active_col,
                align=@ui_protocol.TextAlign::Center,
              )
          }
      }
      let half_inner = @ui_dsl.row(
        width=@ui_protocol.Size::Px(star_box_w),
        height=@ui_protocol.Size::Px(star_box_h),
        flex_shrink=0.0,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        children=[half_glyph],
      )
      let half_clip = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.clip_overflow(),
          @ui_dsl.pointer_events_none(),
        ]),
        position=@ui_protocol.PositionMode::Absolute,
        left=0.0,
        top=0.0,
        width=@ui_protocol.Size::Px(star_box_w * (0.5 : Float)),
        height=@ui_protocol.Size::Px(star_box_h),
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Start,
        opacity=0.0,
        children=[half_inner],
      )
      @ui_dsl.bind_visual_style(half_clip, fn() {
        let v = effective_val()
        let show_half = v >= half_num - 1.0e-6 && v < star_num - 1.0e-6
        {
          ..@ui_protocol.VisualStyle::empty(),
          opacity: Some(if show_half { (1.0 : Float) } else { (0.0 : Float) }),
          clip_overflow: Some(true),
          pointer_events_none: Some(true),
        }
      })
      star_children.push(half_clip)
    }

    let star_cell = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.position(@ui_protocol.PositionMode::Relative),
        @ui_dsl.cursor(
          if read_only {
            @ui_protocol.CursorIcon::Default
          } else {
            @ui_protocol.CursorIcon::Pointer
          },
        ),
      ]),
      width=@ui_protocol.Size::Px(star_box_w),
      height=@ui_protocol.Size::Px(star_box_h),
      align=@ui_protocol.Align::Center,
      justify=@ui_protocol.Justify::Center,
      animate=motion_spring_pop(),
      test_id?=star_tid,
      children=star_children,
    )
    @ui_protocol.emit_set_semantics(star_cell.id(), {
      role: Some(@ui_protocol.A11yRole::Group),
      label: None,
      value: None,
      description: None,
      state_bits: Some(@ui_protocol.A11Y_STATE_NONE),
    })
    @ui_dsl.bind_transform(star_cell, fn() {
      if !read_only && hovered_idx.get() == idx {
        @ui_protocol.Transform2D::scale(1.18, 1.18)
      } else {
        @ui_protocol.Transform2D::identity()
      }
    })

    if !read_only {
      let score_from_x = fn(local_x : Float) -> Double {
        if allow_half && local_x < star_box_w * (0.5 : Float) {
          half_num
        } else {
          star_num
        }
      }
      let star_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerEnter,
            local_x~,
            ..
          ) => {
            hovered_idx.set(idx)
            hover_val.set(Some(score_from_x(local_x)))
          }
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerMove,
            local_x~,
            ..
          ) => {
            hovered_idx.set(idx)
            hover_val.set(Some(score_from_x(local_x)))
          }
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerLeave,
            ..
          ) =>
            if hovered_idx.peek() == idx {
              hovered_idx.set(-1)
              hover_val.set(None)
            }
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            local_x~,
            ..
          ) => commit_rating(score_from_x(local_x))
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        star_cell.id(),
        @ui_protocol.EventKind::PointerEnter,
        star_hid,
      )
      @ui_protocol.emit_bind_event(
        star_cell.id(),
        @ui_protocol.EventKind::PointerMove,
        star_hid,
      )
      @ui_protocol.emit_bind_event(
        star_cell.id(),
        @ui_protocol.EventKind::PointerLeave,
        star_hid,
      )
      @ui_protocol.emit_bind_event(
        star_cell.id(),
        @ui_protocol.EventKind::Click,
        star_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(star_hid) })
    }
    star_nodes.push(star_cell)
  }

  if !tooltips.is_empty() {
    let tip_node = @ui_dsl.text_dyn(
      fn() {
        let v = effective_val()
        let idx = (v + 0.49).to_int() - 1
        if idx >= 0 && idx < tooltips.length() {
          tooltips[idx]
        } else {
          ""
        }
      },
      size=12.5,
      color=t0.text_secondary,
    )
    @ui_dsl.bind_text_style(tip_node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 12.5,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_secondary,
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    star_nodes.push(
      @ui_dsl.row(padding=@ui_protocol.Edge::only(left=6.0), children=[tip_node]),
    )
  }

  let container = @ui_dsl.row(
    gap=4.0,
    padding=@ui_protocol.Edge::symmetric(vertical=2.0, horizontal=2.0),
    align=@ui_protocol.Align::Center,
    test_id?,
    children=star_nodes,
  )

  let _ = @ui_reactive.use_effect(fn() {
    let cur = value.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if read_only {
      bits = bits | @ui_protocol.A11Y_STATE_READ_ONLY
    }
    @ui_protocol.emit_set_semantics(container.id(), {
      role: Some(@ui_protocol.A11yRole::Slider),
      label: Some("Rating"),
      value: Some("\{fw_format_1dp(cur)} / \{n}"),
      description: None,
      state_bits: Some(bits),
    })
  })

  if !read_only {
    let root_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => {
          hover_val.set(None)
          hovered_idx.set(-1)
        }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) => {
          let cur = value.peek()
          if key_code == @ui_protocol.KEY_RIGHT ||
            key_code == @ui_protocol.KEY_UP {
            let next = fw_clamp_d(cur + step, 0.0, max_val)
            value.set(next)
            on_change(next)
          } else if key_code == @ui_protocol.KEY_LEFT ||
            key_code == @ui_protocol.KEY_DOWN {
            let next = fw_clamp_d(cur - step, 0.0, max_val)
            value.set(next)
            on_change(next)
          } else if key_code == @ui_protocol.KEY_HOME {
            value.set(0.0)
            on_change(0.0)
          } else if key_code == @ui_protocol.KEY_END {
            value.set(max_val)
            on_change(max_val)
          }
        }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      container.id(),
      @ui_protocol.EventKind::PointerLeave,
      root_hid,
    )
    @ui_protocol.emit_bind_event(
      container.id(),
      @ui_protocol.EventKind::KeyDown,
      root_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(root_hid) })
  }
  container
}

///|
// ============================================================================
// 3. HSV + Alpha Hex ColorPicker (`hex_color_picker`, `#RRGGBB` / `#RRGGBBAA`)
// ============================================================================

///|
/// Convert HSV (`h` in `[0, 360)`, `s` in `[0, 1]`, `v` in `[0, 1]`) to `(r, g, b)` (`0..255`).
pub fn hsv_to_rgb(h : Double, s : Double, v : Double) -> (Int32, Int32, Int32) {
  let mut hh = h % 360.0
  if hh < 0.0 {
    hh = hh + 360.0
  }
  let ss = fw_clamp_d(s, 0.0, 1.0)
  let vv = fw_clamp_d(v, 0.0, 1.0)
  let c = vv * ss
  let sector = hh / 60.0
  let rem = sector % 2.0 - 1.0
  let x = c * (1.0 - (if rem < 0.0 { -rem } else { rem }))
  let m = vv - c
  let (r1, g1, b1) = if hh < 60.0 {
    (c, x, 0.0)
  } else if hh < 120.0 {
    (x, c, 0.0)
  } else if hh < 180.0 {
    (0.0, c, x)
  } else if hh < 240.0 {
    (0.0, x, c)
  } else if hh < 300.0 {
    (x, 0.0, c)
  } else {
    (c, 0.0, x)
  }
  let to_byte_i = fn(f : Double) -> Int32 {
    fw_clamp_i((f * 255.0 + 0.5).to_int(), 0, 255)
  }
  (to_byte_i(r1 + m), to_byte_i(g1 + m), to_byte_i(b1 + m))
}

///|
/// Convert `(r, g, b)` (`0..255`) to HSV `(h in 0..360, s in 0..1, v in 0..1)`.
pub fn rgb_to_hsv(r : Int32, g : Int32, b : Int32) -> (Double, Double, Double) {
  let rf = fw_clamp_d(r.to_double() / 255.0, 0.0, 1.0)
  let gf = fw_clamp_d(g.to_double() / 255.0, 0.0, 1.0)
  let bf = fw_clamp_d(b.to_double() / 255.0, 0.0, 1.0)
  let mut max_c = rf
  if gf > max_c {
    max_c = gf
  }
  if bf > max_c {
    max_c = bf
  }
  let mut min_c = rf
  if gf < min_c {
    min_c = gf
  }
  if bf < min_c {
    min_c = bf
  }
  let delta = max_c - min_c
  let h = if delta < 1.0e-6 {
    0.0
  } else if max_c == rf {
    let raw = 60.0 * ((gf - bf) / delta % 6.0)
    if raw < 0.0 {
      raw + 360.0
    } else {
      raw
    }
  } else if max_c == gf {
    60.0 * ((bf - rf) / delta + 2.0)
  } else {
    60.0 * ((rf - gf) / delta + 4.0)
  }
  let s = if max_c < 1.0e-6 { 0.0 } else { delta / max_c }
  (h, s, max_c)
}

///|
fn fw_hex_nibble(c : Char) -> Int32? {
  if c >= '0' && c <= '9' {
    Some(c.to_int() - '0'.to_int())
  } else if c >= 'a' && c <= 'f' {
    Some(c.to_int() - 'a'.to_int() + 10)
  } else if c >= 'A' && c <= 'F' {
    Some(c.to_int() - 'A'.to_int() + 10)
  } else {
    None
  }
}

///|
fn fw_hex_char(v : Int32) -> Char {
  let n = v & 0xF
  if n < 10 {
    Int32::unsafe_to_char('0'.to_int() + n)
  } else {
    Int32::unsafe_to_char('A'.to_int() + (n - 10))
  }
}

///|
/// Parse `#RGB`, `#RRGGBB`, or `#RRGGBBAA` (with or without leading `#`) into `@ui_protocol.Color`.
pub fn parse_hex_rgba(raw : String) -> @ui_protocol.Color? {
  let trimmed = raw.trim().to_owned()
  let chars = trimmed.to_array()
  let start = if chars.length() > 0 && chars[0] == '#' { 1 } else { 0 }
  let hex_len = chars.length() - start
  if hex_len != 3 && hex_len != 6 && hex_len != 8 {
    return None
  }
  let nibs : Array[Int32] = Array(capacity=hex_len)
  for i in start..<chars.length() {
    match fw_hex_nibble(chars[i]) {
      Some(n) => nibs.push(n)
      None => return None
    }
  }
  if hex_len == 3 {
    let r = nibs[0] * 17
    let g = nibs[1] * 17
    let b = nibs[2] * 17
    Some(@ui_protocol.Color::rgb(r, g, b))
  } else if hex_len == 6 {
    let r = nibs[0] * 16 + nibs[1]
    let g = nibs[2] * 16 + nibs[3]
    let b = nibs[4] * 16 + nibs[5]
    Some(@ui_protocol.Color::rgb(r, g, b))
  } else {
    let r = nibs[0] * 16 + nibs[1]
    let g = nibs[2] * 16 + nibs[3]
    let b = nibs[4] * 16 + nibs[5]
    let a = nibs[6] * 16 + nibs[7]
    Some(@ui_protocol.Color::rgba(r, g, b, a.to_double() / 255.0))
  }
}

///|
/// Format `@ui_protocol.Color` as `#RRGGBB` or `#RRGGBBAA`.
pub fn format_hex_rgba(
  c : @ui_protocol.Color,
  include_alpha~ : Bool = false,
) -> String {
  let sb = StringBuilder(capacity=if include_alpha { 9 } else { 7 })
  sb.write_char('#')
  let r = c.r.to_int()
  let g = c.g.to_int()
  let b = c.b.to_int()
  sb.write_char(fw_hex_char(r >> 4))
  sb.write_char(fw_hex_char(r))
  sb.write_char(fw_hex_char(g >> 4))
  sb.write_char(fw_hex_char(g))
  sb.write_char(fw_hex_char(b >> 4))
  sb.write_char(fw_hex_char(b))
  if include_alpha {
    let a = c.a.to_int()
    sb.write_char(fw_hex_char(a >> 4))
    sb.write_char(fw_hex_char(a))
  }
  sb.to_string()
}

///|
fn fw_default_hex_presets() -> Array[String] {
  [
    "#18A058", "#2080F0", "#7C3AED", "#F0A020", "#D03050", "#0EA5E9", "#EC4899",
    "#14B8A6", "#64748B", "#1E293B",
  ]
}

///|
/// Color format display/input mode for `hex_color_picker` (matches Naive UI `n-color-picker modes`).
#derive(Eq, Debug)
pub(all) enum ColorPickerMode {
  Hex
  Rgb
  Hsl
  Hsv
}

///|
/// Footer action buttons for `hex_color_picker` (matches Naive UI `n-color-picker actions`).
#derive(Eq, Debug)
pub(all) enum ColorPickerAction {
  Confirm
  Clear
}

///|
fn fw_rgb_to_hsl(r : Int32, g : Int32, b : Int32) -> (Int32, Int32, Int32) {
  let rf = r.to_double() / 255.0
  let gf = g.to_double() / 255.0
  let bf = b.to_double() / 255.0
  let maxc = fw_max_d(rf, fw_max_d(gf, bf))
  let minc = fw_min_d(rf, fw_min_d(gf, bf))
  let l = (maxc + minc) * 0.5
  let d = maxc - minc
  let s = if d <= 0.00001 {
    0.0
  } else if l > 0.5 {
    d / (2.0 - maxc - minc)
  } else {
    d / (maxc + minc)
  }
  let mut h = 0.0
  if d > 0.00001 {
    if maxc == rf {
      h = (gf - bf) / d + (if gf < bf { 6.0 } else { 0.0 })
    } else if maxc == gf {
      h = (bf - rf) / d + 2.0
    } else {
      h = (rf - gf) / d + 4.0
    }
    h = h * 60.0
  }
  (
    (h + 0.5).to_int(),
    fw_clamp_i((s * 100.0 + 0.5).to_int(), 0, 100),
    fw_clamp_i((l * 100.0 + 0.5).to_int(), 0, 100),
  )
}

///|
fn fw_format_color_mode(
  c : @ui_protocol.Color,
  mode : ColorPickerMode,
  show_alpha : Bool,
) -> String {
  let r = c.r.to_int()
  let g = c.g.to_int()
  let b = c.b.to_int()
  let a_pct = (c.a.to_int().to_double() * 100.0 / 255.0 + 0.5).to_int()
  match mode {
    Hex => format_hex_rgba(c, include_alpha=show_alpha && c.a.to_int() < 255)
    Rgb =>
      if show_alpha {
        "rgba(\{r}, \{g}, \{b}, \{a_pct}%)"
      } else {
        "rgb(\{r}, \{g}, \{b})"
      }
    Hsl => {
      let (h, s, l) = fw_rgb_to_hsl(r, g, b)
      if show_alpha {
        "hsla(\{h}, \{s}%, \{l}%, \{a_pct}%)"
      } else {
        "hsl(\{h}, \{s}%, \{l}%)"
      }
    }
    Hsv => {
      let (h, s, v) = rgb_to_hsv(r, g, b)
      let hi = (h + 0.5).to_int()
      let si = fw_clamp_i((s * 100.0 + 0.5).to_int(), 0, 100)
      let vi = fw_clamp_i((v * 100.0 + 0.5).to_int(), 0, 100)
      if show_alpha {
        "hsva(\{hi}, \{si}%, \{vi}%, \{a_pct}%)"
      } else {
        "hsv(\{hi}, \{si}%, \{vi}%)"
      }
    }
  }
}

///|
fn fw_color_mode_label(mode : ColorPickerMode) -> String {
  match mode {
    Hex => "HEX"
    Rgb => "RGB"
    Hsl => "HSL"
    Hsv => "HSV"
  }
}

///|
fn fw_hue_rainbow_rgba(w : Int32, h : Int32) -> Bytes {
  let buf = FixedArray::make(w * h * 4, b'\xFF')
  let wm1 = if w > 1 { (w - 1).to_double() } else { 1.0 }
  let mut x = 0
  while x < w {
    let hue_deg = x.to_double() * 360.0 / wm1
    let (r, g, b) = hsv_to_rgb(hue_deg, 1.0, 1.0)
    let mut y = 0
    while y < h {
      let off = (y * w + x) * 4
      buf[off] = r.to_byte()
      buf[off + 1] = g.to_byte()
      buf[off + 2] = b.to_byte()
      buf[off + 3] = b'\xFF'
      y = y + 1
    }
    x = x + 1
  }
  Bytes::from_array(buf)
}

///|
fn fw_alpha_checker_gradient_rgba(
  w : Int32,
  h : Int32,
  r : Int32,
  g : Int32,
  b : Int32,
) -> Bytes {
  let buf = FixedArray::make(w * h * 4, b'\xFF')
  let wm1 = if w > 1 { (w - 1).to_double() } else { 1.0 }
  let tile = 8
  let mut y = 0
  while y < h {
    let ty = y / tile
    let mut x = 0
    while x < w {
      let tx = x / tile
      let bg_v = if (tx + ty) % 2 == 0 { 255.0 } else { 214.0 }
      let a = x.to_double() / wm1
      let inv = 1.0 - a
      let cr = fw_clamp_i(
        (r.to_double() * a + bg_v * inv + 0.5).to_int(),
        0,
        255,
      )
      let cg = fw_clamp_i(
        (g.to_double() * a + bg_v * inv + 0.5).to_int(),
        0,
        255,
      )
      let cb = fw_clamp_i(
        (b.to_double() * a + bg_v * inv + 0.5).to_int(),
        0,
        255,
      )
      let off = (y * w + x) * 4
      buf[off] = cr.to_byte()
      buf[off + 1] = cg.to_byte()
      buf[off + 2] = cb.to_byte()
      buf[off + 3] = b'\xFF'
      x = x + 1
    }
    y = y + 1
  }
  Bytes::from_array(buf)
}

///|
fn fw_checkerboard_swatch_rgba(
  w : Int32,
  h : Int32,
  c : @ui_protocol.Color,
) -> Bytes {
  let buf = FixedArray::make(w * h * 4, b'\xFF')
  let tile = 8
  let a = c.a.to_int().to_double() / 255.0
  let inv = 1.0 - a
  let fr = c.r.to_int().to_double() * a
  let fg = c.g.to_int().to_double() * a
  let fb = c.b.to_int().to_double() * a
  let mut y = 0
  while y < h {
    let ty = y / tile
    let mut x = 0
    while x < w {
      let tx = x / tile
      let bg_v = if (tx + ty) % 2 == 0 { 255.0 } else { 214.0 }
      let off = (y * w + x) * 4
      buf[off] = fw_clamp_i((fr + bg_v * inv + 0.5).to_int(), 0, 255).to_byte()
      buf[off + 1] = fw_clamp_i((fg + bg_v * inv + 0.5).to_int(), 0, 255).to_byte()
      buf[off + 2] = fw_clamp_i((fb + bg_v * inv + 0.5).to_int(), 0, 255).to_byte()
      buf[off + 3] = b'\xFF'
      x = x + 1
    }
    y = y + 1
  }
  Bytes::from_array(buf)
}

///|
fn fw_contrast_text_on_color(c : @ui_protocol.Color) -> @ui_protocol.Color {
  let a = c.a.to_int().to_double() / 255.0
  let r = c.r.to_int().to_double() * a + 240.0 * (1.0 - a)
  let g = c.g.to_int().to_double() * a + 240.0 * (1.0 - a)
  let b = c.b.to_int().to_double() * a + 240.0 * (1.0 - a)
  let lum = 0.299 * r + 0.587 * g + 0.114 * b
  if lum > 155.0 {
    @ui_protocol.Color::rgb(31, 34, 37)
  } else {
    @ui_protocol.Color::rgb(255, 255, 255)
  }
}

///|
/// Full Naive UI-aligned HSV + Alpha ColorPicker (`Signal[String]` storing `#RRGGBB` / `#RRGGBBAA`)
/// with 2D SV gradient canvas + crosshair, continuous RGBA rainbow Hue slider & checkerboard Alpha
/// slider with color-filled circular handles, `HEX`/`RGB`/`HSL`/`HSV` mode switching, optional
/// `show_preview` swatch, curated preset swatches, customizable `actions`, `size`, and custom
/// `render_trigger` / `render_label` slots.
pub fn hex_color_picker(
  value : @ui_reactive.Signal[String],
  show_alpha~ : Bool = true,
  modes~ : Array[ColorPickerMode] = [
    ColorPickerMode::Hex,
    ColorPickerMode::Rgb,
    ColorPickerMode::Hsl,
    ColorPickerMode::Hsv,
  ],
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  show_preview~ : Bool = false,
  actions~ : Array[ColorPickerAction] = [
    ColorPickerAction::Clear,
    ColorPickerAction::Confirm,
  ],
  presets? : Array[String],
  render_trigger? : (@ui_protocol.Color, String) -> @ui_dsl.Node,
  render_label? : (String) -> @ui_dsl.Node,
  disabled~ : Bool = false,
  width~ : Float = 176.0,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let palette = match presets {
    Some(p) if !p.is_empty() => p
    _ => fw_default_hex_presets()
  }
  let active_modes : Array[ColorPickerMode] = if modes.is_empty() {
    [ColorPickerMode::Hex]
  } else {
    modes
  }
  let mode_idx = @ui_reactive.use_signal(0)
  let current_mode_get = fn() -> ColorPickerMode {
    let i = mode_idx.get()
    if i >= 0 && i < active_modes.length() {
      active_modes[i]
    } else {
      active_modes[0]
    }
  }
  let base_tid = match test_id {
    Some(tid) => tid
    None => "hex-color-picker"
  }
  let fallback_col = @ui_protocol.Color::hex(0x18A058U)
  let init_col = match parse_hex_rgba(value.peek()) {
    Some(c) => c
    None => fallback_col
  }
  let (h0, s0, v0) = rgb_to_hsv(
    init_col.r.to_int(),
    init_col.g.to_int(),
    init_col.b.to_int(),
  )
  let a0 = init_col.a.to_int().to_double() / 255.0

  let open = @ui_reactive.use_signal(false)
  let hovered = @ui_reactive.use_signal(false)
  let hue = @ui_reactive.use_signal(h0)
  let sat = @ui_reactive.use_signal(s0)
  let val = @ui_reactive.use_signal(v0)
  let alpha = @ui_reactive.use_signal(if show_alpha { a0 } else { 1.0 })
  let syncing_internal : Ref[Bool] = Ref(false)

  let current_color_get = fn() -> @ui_protocol.Color {
    let (r, g, b) = hsv_to_rgb(hue.get(), sat.get(), val.get())
    let a = if show_alpha { alpha.get() } else { 1.0 }
    @ui_protocol.Color::rgba(r, g, b, a)
  }
  let current_color_peek = fn() -> @ui_protocol.Color {
    let (r, g, b) = hsv_to_rgb(hue.peek(), sat.peek(), val.peek())
    let a = if show_alpha { alpha.peek() } else { 1.0 }
    @ui_protocol.Color::rgba(r, g, b, a)
  }
  let format_current_peek = fn() -> String {
    let c = current_color_peek()
    let inc_a = show_alpha && c.a.to_int() < 255
    format_hex_rgba(c, include_alpha=inc_a)
  }
  let emit_from_hsva = fn() {
    let hex = format_current_peek()
    syncing_internal.val = true
    value.set(hex)
    syncing_internal.val = false
    on_change(hex)
  }

  let _ = @ui_reactive.use_watch(fn() { value.get() }, fn(next_hex, _prev) {
    if !syncing_internal.val {
      if parse_hex_rgba(next_hex) is Some(c) {
        let (nh, ns, nv) = rgb_to_hsv(c.r.to_int(), c.g.to_int(), c.b.to_int())
        hue.set(nh)
        sat.set(ns)
        val.set(nv)
        if show_alpha {
          alpha.set(c.a.to_int().to_double() / 255.0)
        }
      }
    }
  })

  let t0 = @ui_dsl.use_theme_peek()
  let box_w = if width < (120.0 : Float) { (120.0 : Float) } else { width }
  let (trig_h, trig_fs) : (Float, Float) = match size {
    Tiny => (22.0, 11.5)
    Small => (28.0, 12.5)
    Medium => (34.0, 13.0)
    Large => (40.0, 14.0)
  }
  let trigger : @ui_dsl.Node = match render_trigger {
    Some(custom_trig) => {
      let c0 = match parse_hex_rgba(value.peek()) {
        Some(c) => c
        None => fallback_col
      }
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.cursor(
            if disabled {
              @ui_protocol.CursorIcon::NotAllowed
            } else {
              @ui_protocol.CursorIcon::Pointer
            },
          ),
        ]),
        test_id="\{base_tid}-trigger",
        children=[custom_trig(c0, value.peek())],
      )
    }
    None => {
      let fill_label : @ui_dsl.Node = match render_label {
        Some(rl) => rl(value.peek())
        None => {
          let txt = @ui_dsl.text_dyn(
            fn() {
              let raw = value.get().trim().to_owned()
              if raw.is_empty() {
                "Select color"
              } else {
                match parse_hex_rgba(raw) {
                  Some(c) =>
                    fw_format_color_mode(c, current_mode_get(), show_alpha)
                  None => raw
                }
              }
            },
            size=trig_fs,
            weight=@ui_protocol.FontWeight::Medium,
            color=fw_contrast_text_on_color(init_col),
            align=@ui_protocol.TextAlign::Center,
            overflow=@ui_protocol.TextOverflow::Ellipsis,
          )
          @ui_dsl.bind_text_style(txt, fn() {
            let t = @ui_dsl.use_theme()
            let raw = value.get().trim().to_owned()
            let col = if raw.is_empty() {
              t.text_muted
            } else {
              match parse_hex_rgba(raw) {
                Some(c) => fw_contrast_text_on_color(c)
                None => t.text_primary
              }
            }
            {
              font_size: trig_fs,
              weight: @ui_protocol.FontWeight::Medium,
              color: col,
              align: @ui_protocol.TextAlign::Center,
              monospace: false,
            }
          })
          txt
        }
      }
      let fill_bar = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h_fill(),
          @ui_dsl.radius(3.0),
          @ui_dsl.pad_xy(6.0, 0.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.clip_overflow(),
          @ui_dsl.animate(motion_color_transition()),
          @ui_dsl.bg_dyn(fn() {
            match parse_hex_rgba(value.get()) {
              Some(c) => c
              None => @ui_protocol.Color::rgba(0, 0, 0, 0.0)
            }
          }),
        ]),
        children=[fill_label],
      )
      let trig = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.cursor(
            if disabled {
              @ui_protocol.CursorIcon::NotAllowed
            } else {
              @ui_protocol.CursorIcon::Pointer
            },
          ),
        ]),
        width=@ui_protocol.Size::Px(box_w),
        height=@ui_protocol.Size::Px(trig_h),
        padding=@ui_protocol.Edge::all(4.0),
        align=@ui_protocol.Align::Center,
        bg=t0.bg_surface,
        radius=t0.radius_sm,
        border_width=1.0,
        border_color=t0.border,
        opacity?=if disabled { Some((0.5 : Float)) } else { None },
        animate=fw_input_transition(),
        test_id="\{base_tid}-trigger",
        children=[fill_bar],
      )
      @ui_dsl.bind_visual_style(trig, fn() {
        let t = @ui_dsl.use_theme()
        let is_open = !disabled && open.get()
        let is_hov = !disabled && hovered.get()
        let bc = if disabled {
          t.border
        } else if is_open {
          t.border_focus
        } else if is_hov {
          t.accent_hover
        } else {
          t.border
        }
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(t.bg_surface),
          radius: Some(t.radius_sm),
          border_width: Some((1.0 : Float)),
          border_color: Some(bc),
          shadow: Some(fw_focus_glow(t.border_focus, is_open)),
          opacity: Some(if disabled { (0.5 : Float) } else { (1.0 : Float) }),
          cursor: Some(
            if disabled {
              @ui_protocol.CursorIcon::NotAllowed
            } else {
              @ui_protocol.CursorIcon::Pointer
            },
          ),
        }
      })
      trig
    }
  }

  let _ = @ui_reactive.use_effect(fn() {
    let is_open = open.get()
    let cur = value.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if is_open {
      bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
    }
    @ui_protocol.emit_set_semantics(trigger.id(), {
      role: Some(@ui_protocol.A11yRole::ComboBox),
      label: Some("Color picker"),
      value: Some(cur),
      description: None,
      state_bits: Some(bits),
    })
  })

  if !disabled {
    let trig_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          open.set(!open.peek())
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_ENTER ||
            key_code == @ui_protocol.KEY_SPACE {
            open.set(!open.peek())
          } else if key_code == @ui_protocol.KEY_ESCAPE {
            open.set(false)
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerEnter,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerLeave,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::Click,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::KeyDown,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::FocusChange,
      trig_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(trig_hid) })
  }

  let wrapper = @ui_dsl.column(width=@ui_protocol.Size::Px(box_w), test_id?, children=[
    trigger,
  ])
  let trig_rect = @ui_dsl.use_node_rect(wrapper)
  let panel_w : Float = 248.0
  let sv_w : Float = 224.0
  let sv_h : Float = 144.0
  let est_h : Float = if show_alpha { 330.0 } else { 304.0 }

  let backdrop_layer = @ui_dsl.show(fn() { open.get() }, fn() {
    let bd = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Fixed,
      left=0.0,
      right=0.0,
      top=0.0,
      bottom=0.0,
      z_index=699,
      test_id="\{base_tid}-backdrop",
      children=[],
    )
    let bd_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          open.set(false)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_ESCAPE => open.set(false)
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(bd.id(), @ui_protocol.EventKind::Click, bd_hid)
    @ui_protocol.emit_bind_event(
      bd.id(),
      @ui_protocol.EventKind::KeyDown,
      bd_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(bd_hid) })
    bd
  })

  let popover_layer = @ui_dsl.show(
    fn() { open.get() },
    exit_transition=fw_popup_exit_transition(),
    exit_opacity=0.0,
    exit_sx=0.95,
    exit_sy=0.95,
    exit_ty=-4.0,
    fn() {
      // 1. 2D SV interactive gradient canvas + crosshair handle
      let white_grad = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.bg_gradient(
            @ui_protocol.Gradient::linear(
              @ui_protocol.Color::rgba(255, 255, 255, 1.0),
              @ui_protocol.Color::rgba(255, 255, 255, 0.0),
              angle_deg=90.0,
            ),
          ),
          @ui_dsl.pointer_events_none(),
        ]),
        position=@ui_protocol.PositionMode::Absolute,
        left=0.0,
        top=0.0,
        width=@ui_protocol.Size::Px(sv_w),
        height=@ui_protocol.Size::Px(sv_h),
      )
      let black_grad = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.bg_gradient(
            @ui_protocol.Gradient::linear(
              @ui_protocol.Color::rgba(0, 0, 0, 0.0),
              @ui_protocol.Color::rgba(0, 0, 0, 1.0),
              angle_deg=180.0,
            ),
          ),
          @ui_dsl.pointer_events_none(),
        ]),
        position=@ui_protocol.PositionMode::Absolute,
        left=0.0,
        top=0.0,
        width=@ui_protocol.Size::Px(sv_w),
        height=@ui_protocol.Size::Px(sv_h),
      )
      let crosshair = @ui_dsl.row(
        style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
        position=@ui_protocol.PositionMode::Absolute,
        left=0.0,
        top=0.0,
        width=@ui_protocol.Size::Px(12.0),
        height=@ui_protocol.Size::Px(12.0),
        radius=999.0,
        border_width=2.0,
        border_color=@ui_protocol.Color::hex(0xFFFFFFU),
        shadow=@ui_protocol.BoxShadow::new(
          offset_y=1.0,
          blur=3.0,
          color=@ui_protocol.Color::rgba(0, 0, 0, 0.55),
        ),
      )
      @ui_dsl.bind_transform(crosshair, fn() {
        let sx = Float::from_double(sat.get()) * sv_w - (6.0 : Float)
        let sy = Float::from_double(1.0 - val.get()) * sv_h - (6.0 : Float)
        @ui_protocol.Transform2D::translate(sx, sy)
      })
      let sv_canvas = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.position(@ui_protocol.PositionMode::Relative),
          @ui_dsl.clip_overflow(),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Crosshair),
        ]),
        width=@ui_protocol.Size::Px(sv_w),
        height=@ui_protocol.Size::Px(sv_h),
        radius=6.0,
        border_width=1.0,
        border_color=@ui_dsl.use_theme_peek().border_subtle,
        test_id="\{base_tid}-sv-canvas",
        children=[white_grad, black_grad, crosshair],
      )
      @ui_dsl.bind_visual_style(sv_canvas, fn() {
        let (r, g, b) = hsv_to_rgb(hue.get(), 1.0, 1.0)
        let t = @ui_dsl.use_theme()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(@ui_protocol.Color::rgb(r, g, b)),
          radius: Some((6.0 : Float)),
          border_width: Some((1.0 : Float)),
          border_color: Some(t.border_subtle),
          clip_overflow: Some(true),
          cursor: Some(@ui_protocol.CursorIcon::Crosshair),
        }
      })
      let sv_dragging : Ref[Bool] = Ref(false)
      let update_sv = fn(lx : Float, ly : Float) {
        let ns = fw_clamp_d((lx / sv_w).to_double(), 0.0, 1.0)
        let nv = fw_clamp_d(1.0 - (ly / sv_h).to_double(), 0.0, 1.0)
        sat.set(ns)
        val.set(nv)
        emit_from_hsva()
      }
      let sv_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerDown,
            local_x~,
            local_y~,
            button~,
            ..
          ) if button == b'\x00' => {
            sv_dragging.val = true
            update_sv(local_x, local_y)
          }
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerMove,
            local_x~,
            local_y~,
            ..
          ) => if sv_dragging.val { update_sv(local_x, local_y) }
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerUp,
            ..
          ) => sv_dragging.val = false
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            local_x~,
            local_y~,
            ..
          ) => update_sv(local_x, local_y)
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        sv_canvas.id(),
        @ui_protocol.EventKind::PointerDown,
        sv_hid,
      )
      @ui_protocol.emit_bind_event(
        sv_canvas.id(),
        @ui_protocol.EventKind::PointerMove,
        sv_hid,
      )
      @ui_protocol.emit_bind_event(
        sv_canvas.id(),
        @ui_protocol.EventKind::PointerUp,
        sv_hid,
      )
      @ui_protocol.emit_bind_event(
        sv_canvas.id(),
        @ui_protocol.EventKind::Click,
        sv_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(sv_hid) })

      // 2. Authentic Naive UI continuous Rainbow Hue slider (0°..360°) + color-filled circular handle
      let slider_w : Float = if show_preview {
        sv_w - (36.0 : Float)
      } else {
        sv_w
      }
      let hue_bmp_w = (slider_w * (2.0 : Float) + (0.5 : Float)).to_int()
      let hue_bmp = fw_hue_rainbow_rgba(hue_bmp_w, 24)
      let hue_img = @ui_dsl.image_rgba(
        hue_bmp,
        img_width=hue_bmp_w,
        img_height=24,
        width=@ui_protocol.Size::Px(slider_w),
        height=@ui_protocol.Size::Px(12.0),
        radius=6.0,
      )
      @ui_protocol.emit_set_visual(hue_img.id(), {
        ..@ui_protocol.VisualStyle::empty(),
        radius: Some((6.0 : Float)),
        pointer_events_none: Some(true),
      })
      let hue_handle_fill = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h_fill(),
          @ui_dsl.radius(999.0),
          @ui_dsl.pointer_events_none(),
          @ui_dsl.bg_dyn(fn() {
            let (r, g, b) = hsv_to_rgb(hue.get(), 1.0, 1.0)
            @ui_protocol.Color::rgb(r, g, b)
          }),
        ]),
      )
      let hue_handle = @ui_dsl.row(
        style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
        position=@ui_protocol.PositionMode::Absolute,
        left=0.0,
        top=0.0,
        width=@ui_protocol.Size::Px(14.0),
        height=@ui_protocol.Size::Px(14.0),
        padding=@ui_protocol.Edge::all(2.0),
        bg=@ui_protocol.Color::hex(0xFFFFFFU),
        radius=999.0,
        shadow=@ui_protocol.BoxShadow::new(
          offset_y=1.0,
          blur=3.0,
          color=@ui_protocol.Color::rgba(0, 0, 0, 0.42),
        ),
        children=[hue_handle_fill],
      )
      @ui_dsl.bind_transform(hue_handle, fn() {
        let travel = slider_w - (14.0 : Float)
        let hx = Float::from_double(hue.get() / 360.0) * travel
        @ui_protocol.Transform2D::translate(hx, 0.0)
      })
      let hue_slider = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.position(@ui_protocol.PositionMode::Relative),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        ]),
        width=@ui_protocol.Size::Px(slider_w),
        height=@ui_protocol.Size::Px(14.0),
        align=@ui_protocol.Align::Center,
        test_id="\{base_tid}-hue-slider",
        children=[hue_img, hue_handle],
      )
      let hue_dragging : Ref[Bool] = Ref(false)
      let update_hue = fn(lx : Float) {
        let frac = fw_clamp_d((lx / slider_w).to_double(), 0.0, 1.0)
        hue.set(frac * 360.0)
        emit_from_hsva()
      }
      let hue_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerDown,
            local_x~,
            button~,
            ..
          ) if button == b'\x00' => {
            hue_dragging.val = true
            update_hue(local_x)
          }
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerMove,
            local_x~,
            ..
          ) => if hue_dragging.val { update_hue(local_x) }
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerUp,
            ..
          ) => hue_dragging.val = false
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            local_x~,
            ..
          ) => update_hue(local_x)
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        hue_slider.id(),
        @ui_protocol.EventKind::PointerDown,
        hue_hid,
      )
      @ui_protocol.emit_bind_event(
        hue_slider.id(),
        @ui_protocol.EventKind::PointerMove,
        hue_hid,
      )
      @ui_protocol.emit_bind_event(
        hue_slider.id(),
        @ui_protocol.EventKind::PointerUp,
        hue_hid,
      )
      @ui_protocol.emit_bind_event(
        hue_slider.id(),
        @ui_protocol.EventKind::Click,
        hue_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hue_hid) })

      let slider_stack_children : Array[@ui_dsl.Node] = [hue_slider]

      // 3. Authentic Naive UI Checkerboard Alpha slider (0%..100%) + RGBA-filled circular handle
      if show_alpha {
        let (ir, ig, ib) = hsv_to_rgb(hue.peek(), sat.peek(), val.peek())
        let init_abmp = fw_alpha_checker_gradient_rgba(
          hue_bmp_w, 24, ir, ig, ib,
        )
        let alpha_img = @ui_dsl.image_rgba(
          init_abmp,
          img_width=hue_bmp_w,
          img_height=24,
          width=@ui_protocol.Size::Px(slider_w),
          height=@ui_protocol.Size::Px(12.0),
          radius=6.0,
        )
        @ui_protocol.emit_set_visual(alpha_img.id(), {
          ..@ui_protocol.VisualStyle::empty(),
          radius: Some((6.0 : Float)),
          pointer_events_none: Some(true),
        })
        let _ = @ui_reactive.use_effect(fn() {
          let (r, g, b) = hsv_to_rgb(hue.get(), sat.get(), val.get())
          let abmp = fw_alpha_checker_gradient_rgba(hue_bmp_w, 24, r, g, b)
          let aid = @ui_protocol.hash_rgba_image(hue_bmp_w, 24, abmp)
          @ui_protocol.emit_set_image(alpha_img.id(), aid, hue_bmp_w, 24, abmp)
        })
        let alpha_handle_fill = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.h_fill(),
            @ui_dsl.radius(999.0),
            @ui_dsl.pointer_events_none(),
            @ui_dsl.bg_dyn(fn() { current_color_get() }),
          ]),
        )
        let alpha_handle = @ui_dsl.row(
          style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
          position=@ui_protocol.PositionMode::Absolute,
          left=0.0,
          top=0.0,
          width=@ui_protocol.Size::Px(14.0),
          height=@ui_protocol.Size::Px(14.0),
          padding=@ui_protocol.Edge::all(2.0),
          bg=@ui_protocol.Color::hex(0xFFFFFFU),
          radius=999.0,
          shadow=@ui_protocol.BoxShadow::new(
            offset_y=1.0,
            blur=3.0,
            color=@ui_protocol.Color::rgba(0, 0, 0, 0.42),
          ),
          children=[alpha_handle_fill],
        )
        @ui_dsl.bind_transform(alpha_handle, fn() {
          let travel = slider_w - (14.0 : Float)
          let ax = Float::from_double(alpha.get()) * travel
          @ui_protocol.Transform2D::translate(ax, 0.0)
        })
        let alpha_slider = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.position(@ui_protocol.PositionMode::Relative),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          ]),
          width=@ui_protocol.Size::Px(slider_w),
          height=@ui_protocol.Size::Px(14.0),
          align=@ui_protocol.Align::Center,
          test_id="\{base_tid}-alpha-slider",
          children=[alpha_img, alpha_handle],
        )
        let alpha_dragging : Ref[Bool] = Ref(false)
        let update_alpha = fn(lx : Float) {
          let na = fw_clamp_d((lx / slider_w).to_double(), 0.0, 1.0)
          alpha.set(na)
          emit_from_hsva()
        }
        let alpha_hid = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerDown,
              local_x~,
              button~,
              ..
            ) if button == b'\x00' => {
              alpha_dragging.val = true
              update_alpha(local_x)
            }
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerMove,
              local_x~,
              ..
            ) => if alpha_dragging.val { update_alpha(local_x) }
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerUp,
              ..
            ) => alpha_dragging.val = false
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::Click,
              local_x~,
              ..
            ) => update_alpha(local_x)
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          alpha_slider.id(),
          @ui_protocol.EventKind::PointerDown,
          alpha_hid,
        )
        @ui_protocol.emit_bind_event(
          alpha_slider.id(),
          @ui_protocol.EventKind::PointerMove,
          alpha_hid,
        )
        @ui_protocol.emit_bind_event(
          alpha_slider.id(),
          @ui_protocol.EventKind::PointerUp,
          alpha_hid,
        )
        @ui_protocol.emit_bind_event(
          alpha_slider.id(),
          @ui_protocol.EventKind::Click,
          alpha_hid,
        )
        @ui_reactive.on_cleanup(fn() {
          @ui_protocol.unregister_handler(alpha_hid)
        })
        slider_stack_children.push(alpha_slider)
      }

      let sliders_section : @ui_dsl.Node = if show_preview {
        let init_prev = fw_checkerboard_swatch_rgba(
          52,
          52,
          current_color_peek(),
        )
        let prev_img = @ui_dsl.image_rgba(
          init_prev,
          img_width=52,
          img_height=52,
          width=@ui_protocol.Size::Px(28.0),
          height=@ui_protocol.Size::Px(28.0),
          radius=999.0,
          test_id="\{base_tid}-preview",
        )
        let _ = @ui_reactive.use_effect(fn() {
          let c = current_color_get()
          let pbmp = fw_checkerboard_swatch_rgba(52, 52, c)
          let pid = @ui_protocol.hash_rgba_image(52, 52, pbmp)
          @ui_protocol.emit_set_image(prev_img.id(), pid, 52, 52, pbmp)
        })
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_dsl.column(gap=8.0, children=slider_stack_children),
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w(28.0),
                @ui_dsl.h(28.0),
                @ui_dsl.radius(999.0),
                @ui_dsl.clip_overflow(),
                @ui_dsl.border_dyn(fn() {
                  ((1.0 : Float), @ui_dsl.use_theme().border)
                }),
              ]),
              children=[prev_img],
            ),
          ],
        )
      } else {
        @ui_dsl.column(gap=8.0, children=slider_stack_children)
      }
      let body_children : Array[@ui_dsl.Node] = [sv_canvas, sliders_section]

      // 4. Mode switcher (HEX / RGB / HSL / HSV) + live formatted readout
      let mode_btn_txt = @ui_dsl.text_dyn(
        fn() { fw_color_mode_label(current_mode_get()) },
        size=11.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_dsl.use_theme_peek().text_primary,
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(mode_btn_txt, fn() {
        {
          font_size: 11.0,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: @ui_dsl.use_theme().text_primary,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let mode_pill = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.pad_xy(7.0, 4.0),
          @ui_dsl.radius(4.0),
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.cursor(
            if active_modes.length() > 1 {
              @ui_protocol.CursorIcon::Pointer
            } else {
              @ui_protocol.CursorIcon::Default
            },
          ),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border)
          }),
        ]),
        test_id="\{base_tid}-mode",
        children=[mode_btn_txt],
      )
      let mode_btn = if active_modes.length() > 1 {
        @ui_base.headless_button(mode_pill, "Switch color mode", on_press=fn() {
          mode_idx.update(fn(i) { (i + 1) % active_modes.length() })
        })
      } else {
        mode_pill
      }
      let readout = @ui_dsl.text_dyn(
        fn() {
          fw_format_color_mode(
            current_color_get(),
            current_mode_get(),
            show_alpha,
          )
        },
        size=11.5,
        color=@ui_dsl.use_theme_peek().text_secondary,
        overflow=@ui_protocol.TextOverflow::Ellipsis,
        test_id="\{base_tid}-readout",
      )
      @ui_dsl.bind_text_style(readout, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 11.5,
          weight: @ui_protocol.FontWeight::Medium,
          color: t.text_secondary,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      body_children.push(
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=6.0,
          align=@ui_protocol.Align::Center,
          children=[
            mode_btn,
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.flex_grow(1.0),
                @ui_dsl.min_width(@ui_protocol.Size::Px(0.0)),
                @ui_dsl.pad_xy(8.0, 5.0),
                @ui_dsl.radius(4.0),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
                @ui_dsl.border_dyn(fn() {
                  ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
                }),
              ]),
              children=[readout],
            ),
          ],
        ),
      )

      // 5. Curated preset swatches row
      let preset_nodes : Array[@ui_dsl.Node] = []
      for i in 0..<palette.length() {
        let preset_hex = palette[i]
        let preset_col = match parse_hex_rgba(preset_hex) {
          Some(c) => c
          None => fallback_col
        }
        let sw = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(18.0),
            @ui_dsl.h(18.0),
            @ui_dsl.radius(3.0),
            @ui_dsl.bg(preset_col),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
            @ui_dsl.animate(motion_spring_pop()),
            @ui_dsl.border_dyn(fn() {
              let t = @ui_dsl.use_theme()
              let active = current_color_get() == preset_col
              if active {
                ((2.0 : Float), t.text_primary)
              } else {
                ((1.0 : Float), t.border_subtle)
              }
            }),
            @ui_dsl.transform_dyn(fn() {
              if current_color_get() == preset_col {
                @ui_protocol.Transform2D::scale(1.14, 1.14)
              } else {
                @ui_protocol.Transform2D::identity()
              }
            }),
          ]),
          test_id="\{base_tid}-preset-\{i}",
        )
        let _ = @ui_base.headless_button(sw, preset_hex, on_press=fn() {
          let (nh, ns, nv) = rgb_to_hsv(
            preset_col.r.to_int(),
            preset_col.g.to_int(),
            preset_col.b.to_int(),
          )
          hue.set(nh)
          sat.set(ns)
          val.set(nv)
          if show_alpha {
            alpha.set(preset_col.a.to_int().to_double() / 255.0)
          }
          emit_from_hsva()
        })
        preset_nodes.push(sw)
      }
      body_children.push(
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.gap(5.0),
            @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
          ]),
          children=preset_nodes,
        ),
      )

      // 6. Configurable Confirm / Clear footer buttons
      let make_action_btn = fn(
        label : String,
        primary : Bool,
        tid : String,
        on_press : () -> Unit,
      ) -> @ui_dsl.Node {
        let txt = @ui_dsl.text(
          label,
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          color=if primary {
            @ui_dsl.use_theme_peek().text_on_accent
          } else {
            @ui_dsl.use_theme_peek().text_primary
          },
        )
        @ui_dsl.bind_text_style(txt, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 12.0,
            weight: @ui_protocol.FontWeight::Medium,
            color: if primary {
              t.text_on_accent
            } else {
              t.text_primary
            },
            align: @ui_protocol.TextAlign::Center,
            monospace: false,
          }
        })
        let btn = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.pad_xy(10.0, 4.0),
            @ui_dsl.radius(4.0),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
            @ui_dsl.animate(motion_color_transition()),
            @ui_dsl.bg_dyn(fn() {
              let t = @ui_dsl.use_theme()
              if primary {
                t.accent_primary
              } else {
                t.bg_surface_secondary
              }
            }),
            @ui_dsl.border_dyn(fn() {
              let t = @ui_dsl.use_theme()
              ((1.0 : Float), if primary { t.accent_primary } else { t.border })
            }),
          ]),
          test_id=tid,
          children=[txt],
        )
        @ui_base.headless_button(btn, label, on_press~)
      }
      if !actions.is_empty() {
        let act_nodes : Array[@ui_dsl.Node] = []
        for act in actions {
          match act {
            Clear =>
              act_nodes.push(
                make_action_btn("Clear", false, "\{base_tid}-clear", fn() {
                  syncing_internal.val = true
                  value.set("")
                  syncing_internal.val = false
                  on_change("")
                  open.set(false)
                }),
              )
            Confirm =>
              act_nodes.push(
                make_action_btn("Confirm", true, "\{base_tid}-confirm", fn() {
                  emit_from_hsva()
                  open.set(false)
                }),
              )
          }
        }
        body_children.push(
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=6.0,
            justify=@ui_protocol.Justify::End,
            children=act_nodes,
          ),
        )
      }

      let panel = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        top=0.0,
        z_index=700,
        style=@ui_dsl.Style::of([
          @ui_dsl.w(panel_w),
          @ui_dsl.pad(12.0),
          @ui_dsl.gap(10.0),
          @ui_dsl.radius(10.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(fw_popup_shadow()),
        ]),
        test_id="\{base_tid}-panel",
        children=body_children,
      )
      @ui_protocol.emit_set_semantics(panel.id(), {
        role: Some(@ui_protocol.A11yRole::Group),
        label: Some("Color picker"),
        value: None,
        description: None,
        state_bits: Some(@ui_protocol.A11Y_STATE_NONE),
      })
      let esc_hid = @ui_protocol.register_handler(fn(evt) {
        if evt
          is @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) &&
          key_code == @ui_protocol.KEY_ESCAPE {
          open.set(false)
        }
      })
      @ui_protocol.emit_bind_event(
        panel.id(),
        @ui_protocol.EventKind::Click,
        esc_hid,
      )
      @ui_protocol.emit_bind_event(
        panel.id(),
        @ui_protocol.EventKind::KeyDown,
        esc_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(esc_hid) })

      @ui_dsl.bind_layout_style(panel, fn() {
        let (lx, ty) = fw_clamp_popup_pos(trig_rect.get(), panel_w, est_h)
        { ..@ui_protocol.LayoutStyle::empty(), left: Some(lx), top: Some(ty), }
      })
      @ui_dsl.animate_enter(
        panel,
        from_opacity=0.0,
        from_ty=-4.0,
        transition=motion_fade_in_scale_up(),
      )
      panel
    },
  )

  @ui_dsl.column(gap=0.0, children=[wrapper, backdrop_layer, popover_layer])
}

///|
// ============================================================================
// 4. Upload Dropzone (`upload_dropzone`, `UploadFileItem`, `UploadFileStatus`)
// ============================================================================

///|
/// Transfer lifecycle status of an item inside `upload_dropzone`.
#derive(Eq, Debug)
pub(all) enum UploadFileStatus {
  Pending
  Uploading
  Done
  Error
}

///|
/// Reactive file descriptor displayed in `upload` / `upload_dropzone`'s file list.
#derive(Eq, Debug)
pub(all) struct UploadFileItem {
  id : String
  name : String
  size_bytes : Int64
  progress : Float
  status : UploadFileStatus
  error_msg : String
  path : String
  url : String
}

///|
/// Construct an `UploadFileItem` with sensible defaults.
pub fn UploadFileItem::new(
  id~ : String,
  name~ : String,
  size_bytes~ : Int64 = 0L,
  progress~ : Float = 0.0,
  status~ : UploadFileStatus = UploadFileStatus::Pending,
  error_msg~ : String = "",
  path~ : String = "",
  url~ : String = "",
) -> UploadFileItem {
  { id, name, size_bytes, progress, status, error_msg, path, url, }
}

///|
fn fw_abs_d(v : Double) -> Double {
  if v < 0.0 {
    -v
  } else {
    v
  }
}

///|
fn fw_max_d(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn fw_min_d(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn fw_sd_rounded_box(
  px : Double,
  py : Double,
  cx : Double,
  cy : Double,
  hx : Double,
  hy : Double,
  r : Double,
) -> Double {
  let qx = fw_abs_d(px - cx) - (hx - r)
  let qy = fw_abs_d(py - cy) - (hy - r)
  let ox = fw_max_d(qx, 0.0)
  let oy = fw_max_d(qy, 0.0)
  (ox * ox + oy * oy).sqrt() + fw_min_d(fw_max_d(qx, qy), 0.0) - r
}

///|
fn fw_dashed_strip_rgba(length : Int32, color : @ui_protocol.Color) -> Bytes {
  let n = if length < 1 { 1 } else { length }
  let buf = FixedArray::make(n * 4, b'\x00')
  let mut i = 0
  while i < n {
    if i % 9 < 5 {
      let off = i * 4
      buf[off] = color.r
      buf[off + 1] = color.g
      buf[off + 2] = color.b
      buf[off + 3] = color.a
    }
    i = i + 1
  }
  Bytes::from_array(buf)
}

///|
/// Crisp anti-aliased Naive UI ArchiveOutline icon (`size x size` RGBA8) with
/// rounded lid, lower tray body, and centered handle bar.
fn fw_upload_archive_icon_rgba(
  size : Int32,
  color : @ui_protocol.Color,
) -> Bytes {
  let s = if size < 16 { 16 } else { size }
  let sd = s.to_double()
  let buf = FixedArray::make(s * s * 4, b'\x00')
  let sw = 0.028
  let mut y = 0
  while y < s {
    let v = (y.to_double() + 0.5) / sd
    let mut x = 0
    while x < s {
      let u = (x.to_double() + 0.5) / sd
      // Top lid outline: [0.10, 0.90] x [0.18, 0.34]
      let d_lid = fw_abs_d(fw_sd_rounded_box(u, v, 0.5, 0.26, 0.40, 0.08, 0.04)) -
        sw
      // Lower body outline: [0.16, 0.84] x [0.34, 0.82]
      let d_body_raw = fw_abs_d(
          fw_sd_rounded_box(u, v, 0.5, 0.58, 0.34, 0.24, 0.06),
        ) -
        sw
      // Trim the body's top stroke right underneath the lid seam so the lid stays clean
      let d_body = if v < 0.34 { 1.0 } else { d_body_raw }
      // Centered handle slot pill inside the box body: [0.38, 0.62], y = 0.50
      let d_handle = fw_sd_rounded_box(u, v, 0.5, 0.50, 0.12, 0.028, 0.028)
      let d = fw_min_d(fw_min_d(d_lid, d_body), d_handle)
      let cov = fw_clamp_d(0.5 - d * sd, 0.0, 1.0)
      if cov > 0.004 {
        let a_f = color.a.to_int().to_double() * cov
        let a_i = fw_clamp_i((a_f + 0.5).to_int(), 0, 255)
        let off = (y * s + x) * 4
        buf[off] = color.r
        buf[off + 1] = color.g
        buf[off + 2] = color.b
        buf[off + 3] = a_i.to_byte()
      }
      x = x + 1
    }
    y = y + 1
  }
  Bytes::from_array(buf)
}

///|
/// Clean Naive UI upload dragger archive icon without any surrounding box or
/// independent hover animation.
fn fw_upload_dragger_icon() -> @ui_dsl.Node {
  let icon_px = 48
  let t0 = @ui_dsl.use_theme_peek()
  let init_rgba = fw_upload_archive_icon_rgba(icon_px, t0.text_muted)
  let img = @ui_dsl.image_rgba(
    init_rgba,
    img_width=icon_px,
    img_height=icon_px,
    width=@ui_protocol.Size::Px(40.0),
    height=@ui_protocol.Size::Px(40.0),
  )
  let _ = @ui_reactive.use_effect(fn() {
    let t = @ui_dsl.use_theme()
    let rgba = fw_upload_archive_icon_rgba(icon_px, t.text_muted)
    let img_id = @ui_protocol.hash_rgba_image(icon_px, icon_px, rgba)
    @ui_protocol.emit_set_image(img.id(), img_id, icon_px, icon_px, rgba)
  })
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.margin_edge(@ui_protocol.Edge::only(bottom=6.0)),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.pointer_events_none(),
    ]),
    children=[img],
  )
}

///|
fn fw_dist_seg_d(
  px : Double,
  py : Double,
  ax : Double,
  ay : Double,
  bx : Double,
  by : Double,
) -> Double {
  let vx = bx - ax
  let vy = by - ay
  let denom = vx * vx + vy * vy
  let t = if denom > 1.0e-12 {
    fw_clamp_d(((px - ax) * vx + (py - ay) * vy) / denom, 0.0, 1.0)
  } else {
    0.0
  }
  let qx = ax + vx * t
  let qy = ay + vy * t
  ((px - qx) * (px - qx) + (py - qy) * (py - qy)).sqrt()
}

///|
/// Exact Naive UI paperclip attachment SVG (`viewBox="0 0 16 16"`, stroke half-width 0.5)
/// rasterized via analytic SDF anti-aliasing at `size x size` RGBA8.
fn fw_upload_paperclip_icon_rgba(
  size : Int32,
  color : @ui_protocol.Color,
) -> Bytes {
  let s = if size < 16 { 16 } else { size }
  let scale = 16.0 / s.to_double()
  let buf = FixedArray::make(s * s * 4, b'\x00')
  let half_w = 0.5
  let c1x = 9.62132034
  let c1y = 5.87867966
  let r1 = 3.0
  let c2x = 5.37867966
  let c2y = 12.24264069
  let r2 = 1.5
  let mut y = 0
  while y < s {
    let py = (y.to_double() + 0.5) * scale
    let mut x = 0
    while x < s {
      let px = (x.to_double() + 0.5) * scale
      // 3 straight segments along the exact 16x16 SVG centerline
      let d_s1 = fw_dist_seg_d(px, py, 2.90380592, 8.35355339, 7.5, 3.75735931)
      let d_s2 = fw_dist_seg_d(
        px, py, 11.74264069, 8.0, 6.43933983, 13.30330086,
      )
      let d_s3 = fw_dist_seg_d(
        px, py, 4.31801948, 11.18198052, 9.62132034, 5.87867966,
      )
      // Upper-right semicircle arc centered at C1, radius 3.0, on half-plane (px - c1x) - (py - c1y) >= 0
      let dx1 = px - c1x
      let dy1 = py - c1y
      let d_arc1 = if dx1 - dy1 >= 0.0 {
        fw_abs_d((dx1 * dx1 + dy1 * dy1).sqrt() - r1)
      } else {
        let de1 = ((px - 7.5) * (px - 7.5) +
        (py - 3.75735931) * (py - 3.75735931)).sqrt()
        let de2 = ((px - 11.74264069) * (px - 11.74264069) +
        (py - 8.0) * (py - 8.0)).sqrt()
        fw_min_d(de1, de2)
      }
      // Lower-left semicircle arc centered at C2, radius 1.5, on half-plane (px - c2x) - (py - c2y) <= 0
      let dx2 = px - c2x
      let dy2 = py - c2y
      let d_arc2 = if dx2 - dy2 <= 0.0 {
        fw_abs_d((dx2 * dx2 + dy2 * dy2).sqrt() - r2)
      } else {
        let de1 = ((px - 6.43933983) * (px - 6.43933983) +
        (py - 13.30330086) * (py - 13.30330086)).sqrt()
        let de2 = ((px - 4.31801948) * (px - 4.31801948) +
        (py - 11.18198052) * (py - 11.18198052)).sqrt()
        fw_min_d(de1, de2)
      }
      let d_center = fw_min_d(
        fw_min_d(d_s1, fw_min_d(d_s2, d_s3)),
        fw_min_d(d_arc1, d_arc2),
      )
      let sdf = d_center - half_w
      let cov = fw_clamp_d(0.5 - sdf / scale, 0.0, 1.0)
      if cov > 0.004 {
        let a_i = fw_clamp_i(
          (color.a.to_int().to_double() * cov + 0.5).to_int(),
          0,
          255,
        )
        let off = (y * s + x) * 4
        buf[off] = color.r
        buf[off + 1] = color.g
        buf[off + 2] = color.b
        buf[off + 3] = a_i.to_byte()
      }
      x = x + 1
    }
    y = y + 1
  }
  Bytes::from_array(buf)
}

///|
fn fw_upload_paperclip_icon(
  color_fn : () -> @ui_protocol.Color,
) -> @ui_dsl.Node {
  let px = 32
  let init_col = @ui_reactive.untracked(color_fn)
  let init_rgba = fw_upload_paperclip_icon_rgba(px, init_col)
  let img = @ui_dsl.image_rgba(
    init_rgba,
    img_width=px,
    img_height=px,
    width=@ui_protocol.Size::Px(15.0),
    height=@ui_protocol.Size::Px(15.0),
  )
  let _ = @ui_reactive.use_effect(fn() {
    let col = color_fn()
    let rgba = fw_upload_paperclip_icon_rgba(px, col)
    let id = @ui_protocol.hash_rgba_image(px, px, rgba)
    @ui_protocol.emit_set_image(img.id(), id, px, px, rgba)
  })
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(16.0),
      @ui_dsl.h(16.0),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.pointer_events_none(),
    ]),
    children=[img],
  )
}

///|
fn fw_dashed_border_layer(
  color_fn : () -> @ui_protocol.Color,
  opacity_fn : () -> Float,
  test_id? : String,
) -> @ui_dsl.Node {
  // Keep strip dimensions well under the GPU RGBA atlas limit while tiling two
  // horizontal segments to cover wide viewports up to 2016px cleanly on all 4 sides.
  let h_len = 1008
  let v_len = 480
  let init_col = @ui_reactive.untracked(color_fn)
  let init_h = fw_dashed_strip_rgba(h_len, init_col)
  let init_v = fw_dashed_strip_rgba(v_len, init_col)
  let init_h_id = @ui_protocol.hash_rgba_image(h_len, 1, init_h)
  let init_v_id = @ui_protocol.hash_rgba_image(1, v_len, init_v)
  let make_h_strip = fn() {
    @ui_dsl.image_rgba(
      init_h,
      img_width=h_len,
      img_height=1,
      image_id=init_h_id,
      width=@ui_protocol.Size::Px(Float::from_int(h_len)),
      height=@ui_protocol.Size::Px(1.0),
    )
  }
  let top_img_a = make_h_strip()
  let top_img_b = make_h_strip()
  let bottom_img_a = make_h_strip()
  let bottom_img_b = make_h_strip()
  let left_img = @ui_dsl.image_rgba(
    init_v,
    img_width=1,
    img_height=v_len,
    image_id=init_v_id,
    width=@ui_protocol.Size::Px(1.0),
    height=@ui_protocol.Size::Px(Float::from_int(v_len)),
  )
  let right_img = @ui_dsl.image_rgba(
    init_v,
    img_width=1,
    img_height=v_len,
    image_id=init_v_id,
    width=@ui_protocol.Size::Px(1.0),
    height=@ui_protocol.Size::Px(Float::from_int(v_len)),
  )
  let _ = @ui_reactive.use_effect(fn() {
    let col = color_fn()
    let h_rgba = fw_dashed_strip_rgba(h_len, col)
    let h_id = @ui_protocol.hash_rgba_image(h_len, 1, h_rgba)
    @ui_protocol.emit_set_image(top_img_a.id(), h_id, h_len, 1, h_rgba)
    @ui_protocol.emit_set_image(top_img_b.id(), h_id, h_len, 1, h_rgba)
    @ui_protocol.emit_set_image(bottom_img_a.id(), h_id, h_len, 1, h_rgba)
    @ui_protocol.emit_set_image(bottom_img_b.id(), h_id, h_len, 1, h_rgba)
    let v_rgba = fw_dashed_strip_rgba(v_len, col)
    let v_id = @ui_protocol.hash_rgba_image(1, v_len, v_rgba)
    @ui_protocol.emit_set_image(left_img.id(), v_id, 1, v_len, v_rgba)
    @ui_protocol.emit_set_image(right_img.id(), v_id, 1, v_len, v_rgba)
  })
  let top_edge = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.top(0.0),
      @ui_dsl.left(3.0),
      @ui_dsl.right(3.0),
      @ui_dsl.h(1.0),
      @ui_dsl.clip_overflow(),
      @ui_dsl.pointer_events_none(),
    ]),
    children=[top_img_a, top_img_b],
  )
  let bottom_edge = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.bottom(0.0),
      @ui_dsl.left(3.0),
      @ui_dsl.right(3.0),
      @ui_dsl.h(1.0),
      @ui_dsl.clip_overflow(),
      @ui_dsl.pointer_events_none(),
    ]),
    children=[bottom_img_a, bottom_img_b],
  )
  let left_edge = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.left(0.0),
      @ui_dsl.top(3.0),
      @ui_dsl.bottom(3.0),
      @ui_dsl.w(1.0),
      @ui_dsl.clip_overflow(),
      @ui_dsl.pointer_events_none(),
    ]),
    children=[left_img],
  )
  let right_edge = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.right(0.0),
      @ui_dsl.top(3.0),
      @ui_dsl.bottom(3.0),
      @ui_dsl.w(1.0),
      @ui_dsl.clip_overflow(),
      @ui_dsl.pointer_events_none(),
    ]),
    children=[right_img],
  )
  let layer = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.top(0.0),
      @ui_dsl.right(0.0),
      @ui_dsl.bottom(0.0),
      @ui_dsl.left(0.0),
      @ui_dsl.pointer_events_none(),
      @ui_dsl.animate(
        @ui_protocol.Transition::Tween(
          duration_ms=220.0,
          easing=@ui_protocol.Easing::EaseInOut,
        ),
      ),
    ]),
    test_id?,
    children=[top_edge, bottom_edge, left_edge, right_edge],
  )
  @ui_dsl.bind_visual_style(layer, fn() {
    {
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some(opacity_fn()),
      pointer_events_none: Some(true),
    }
  })
  layer
}

///|
/// Naive UI dashed border overlay: smoothly cross-fades dashed border color
/// from `theme.border` to `theme.accent_primary` on hover/focus without ever
/// altering the dragger background fill.
fn fw_dashed_border_overlay(
  hovered : @ui_reactive.Signal[Bool],
  focused : @ui_reactive.Signal[Bool],
  disabled : Bool,
  is_full_get : () -> Bool,
  active_test_id : String,
) -> Array[@ui_dsl.Node] {
  let is_active = fn() -> Bool {
    let blocked = disabled || is_full_get()
    !blocked && (hovered.get() || focused.get())
  }
  let base_layer = fw_dashed_border_layer(fn() { @ui_dsl.use_theme().border }, fn() {
    if is_active() {
      (0.0 : Float)
    } else {
      (1.0 : Float)
    }
  })
  let active_layer = fw_dashed_border_layer(
    fn() { @ui_dsl.use_theme().accent_primary },
    fn() { if is_active() { (1.0 : Float) } else { (0.0 : Float) } },
    test_id=active_test_id,
  )
  [base_layer, active_layer]
}

///|
/// Trigger presentation mode for Naive UI-inspired `upload` (`Button(label)` or `Dragger` panel).
#derive(Eq, Debug)
pub(all) enum UploadTriggerMode {
  Button(String)
  Dragger
}

///|
/// Naive UI-inspired `upload` (`NUpload`) supporting both bordered `Button(label)` trigger
/// and `Dragger` drop panel modes, optional manual submit workflow (`default_upload=false`),

///|
/// List presentation style for `upload` (`NUpload list-type`).
#derive(Eq, Debug)
pub(all) enum UploadListType {
  Text
  Image
  ImageCard
}

///|
/// OS file-drop integration, compact paperclip file list or `Image`/`ImageCard` photo wall,
/// slim 2px progress bar, optional download (`↓`) and remove (`×`) actions, and pure MoonBit
/// callbacks ready for `@platform_shell` native file dialogs.
pub fn upload(
  files : @ui_reactive.Signal[Array[UploadFileItem]],
  trigger_mode~ : UploadTriggerMode = UploadTriggerMode::Button("上传文件"),
  list_type~ : UploadListType = UploadListType::Text,
  dragger_title~ : String = "点击或者拖动文件到该区域来上传",
  dragger_subtitle~ : String = "支持单文件或批量上传",
  accept_hint~ : String = "",
  accept_extensions~ : Array[String] = [],
  max_files? : Int32,
  max_file_size_bytes? : Int64,
  disabled~ : Bool = false,
  show_file_list~ : Bool = true,
  show_download_button~ : Bool = false,
  show_remove_button~ : Bool = true,
  show_preview_button~ : Bool = true,
  show_retry_button~ : Bool = true,
  default_upload~ : Bool = true,
  submit_label~ : String = "上传文件",
  trigger? : () -> @ui_dsl.Node,
  render_thumbnail? : (UploadFileItem) -> @ui_dsl.Node,
  on_before_upload? : (String, Int64) -> Bool,
  custom_request? : (
    UploadFileItem,
    (Float) -> Unit,
    () -> Unit,
    (String) -> Unit,
  ) -> Unit,
  on_preview? : (UploadFileItem) -> Unit,
  on_retry? : (UploadFileItem) -> Unit,
  test_id? : String,
  on_pick~ : () -> Unit = fn() {  },
  on_submit~ : () -> Unit = fn() {  },
  on_download~ : (UploadFileItem) -> Unit = fn(_) {  },
  on_remove~ : (String) -> Unit = fn(_) {  },
  on_drop_paths~ : (Array[String]) -> Unit = fn(_) {  },
  on_rejected? : (Array[String]) -> Unit,
) -> @ui_dsl.Node {
  let base_tid = match test_id {
    Some(tid) => tid
    None => "upload"
  }
  let hovered = @ui_reactive.use_signal(false)
  let focused = @ui_reactive.use_signal(false)
  let is_full_get = fn() -> Bool {
    match max_files {
      Some(lim) => lim >= 0 && files.get().length() >= lim
      None => false
    }
  }
  let is_full_peek = fn() -> Bool {
    match max_files {
      Some(lim) => lim >= 0 && files.peek().length() >= lim
      None => false
    }
  }
  let run_custom_request = fn(item : UploadFileItem) {
    if custom_request is Some(req) {
      let item_id = item.id
      req(
        item,
        fn(prog) {
          files.update(fn(arr) {
            let out : Array[UploadFileItem] = []
            for it in arr {
              if it.id == item_id {
                out.push({
                  ..it,
                  progress: prog,
                  status: UploadFileStatus::Uploading,
                })
              } else {
                out.push(it)
              }
            }
            out
          })
        },
        fn() {
          files.update(fn(arr) {
            let out : Array[UploadFileItem] = []
            for it in arr {
              if it.id == item_id {
                out.push({
                  ..it,
                  progress: 1.0,
                  status: UploadFileStatus::Done,
                  error_msg: "",
                })
              } else {
                out.push(it)
              }
            }
            out
          })
        },
        fn(err_msg) {
          files.update(fn(arr) {
            let out : Array[UploadFileItem] = []
            for it in arr {
              if it.id == item_id {
                out.push({
                  ..it,
                  status: UploadFileStatus::Error,
                  error_msg: err_msg,
                })
              } else {
                out.push(it)
              }
            }
            out
          })
        },
      )
    }
  }
  let dispatch_dropped_paths = fn(paths : Array[String]) {
    if is_full_peek() || paths.is_empty() {
      return
    }
    let accepted : Array[String] = []
    let rejected : Array[String] = []
    let max_allow = match max_files {
      Some(lim) => lim - files.peek().length()
      None => paths.length()
    }
    for p in paths {
      let mut ok = true
      if !accept_extensions.is_empty() {
        let lp = fw_to_lower_ascii(p)
        ok = false
        for ext in accept_extensions {
          let le_raw = fw_to_lower_ascii(ext.trim().to_owned())
          let le = if le_raw.has_prefix(".") { le_raw } else { ".\{le_raw}" }
          if lp.has_suffix(le) {
            ok = true
            break
          }
        }
      }
      if ok {
        if on_before_upload is Some(check) {
          if !check(p, 0L) {
            ok = false
          }
        }
      }
      if ok && max_file_size_bytes is Some(lim_b) {
        if lim_b < 0L {
          ok = false
        }
      }
      if ok && accepted.length() < max_allow {
        accepted.push(p)
      } else {
        rejected.push(p)
      }
    }
    if !rejected.is_empty() {
      if on_rejected is Some(cb) {
        cb(rejected)
      }
    }
    if !accepted.is_empty() {
      on_drop_paths(accepted)
    }
  }
  let has_pending_get = fn() -> Bool {
    for it in files.get() {
      if it.status == UploadFileStatus::Pending {
        return true
      }
    }
    false
  }

  let trigger_section : @ui_dsl.Node = match trigger_mode {
    Button(btn_label) => {
      let t0 = @ui_dsl.use_theme_peek()
      let lbl_txt = @ui_dsl.text(
        btn_label,
        size=13.5,
        weight=@ui_protocol.FontWeight::Medium,
        color=t0.text_primary,
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(lbl_txt, fn() {
        let t = @ui_dsl.use_theme()
        let blocked = disabled || is_full_get()
        {
          font_size: 13.5,
          weight: @ui_protocol.FontWeight::Medium,
          color: if !blocked && (hovered.get() || focused.get()) {
            t.accent_primary
          } else {
            t.text_primary
          },
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let trigger_btn = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.h(34.0),
          @ui_dsl.pad_xy(14.0, 0.0),
          @ui_dsl.gap(6.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.animate(fw_input_transition()),
        ]),
        test_id="\{base_tid}-trigger",
        children=[lbl_txt],
      )
      @ui_dsl.bind_visual_style(trigger_btn, fn() {
        let t = @ui_dsl.use_theme()
        let blocked = disabled || is_full_get()
        let is_hov = !blocked && hovered.get()
        let is_foc = !blocked && focused.get()
        let bc = if blocked {
          t.border
        } else if is_foc {
          t.border_focus
        } else if is_hov {
          t.accent_hover
        } else {
          t.border
        }
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(t.bg_surface),
          radius: Some((5.0 : Float)),
          border_width: Some((1.0 : Float)),
          border_color: Some(bc),
          shadow: Some(fw_focus_glow(t.border_focus, is_foc)),
          opacity: Some(if blocked { (0.5 : Float) } else { (1.0 : Float) }),
          cursor: Some(
            if blocked {
              @ui_protocol.CursorIcon::NotAllowed
            } else {
              @ui_protocol.CursorIcon::Pointer
            },
          ),
        }
      })
      let _ = @ui_reactive.use_effect(fn() {
        let blocked = disabled || is_full_get()
        let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
        if blocked {
          bits = bits | @ui_protocol.A11Y_STATE_DISABLED
        }
        @ui_protocol.emit_set_semantics(trigger_btn.id(), {
          role: Some(@ui_protocol.A11yRole::Button),
          label: Some(btn_label),
          value: Some("\{files.get().length()} files"),
          description: None,
          state_bits: Some(bits),
        })
      })
      if !disabled {
        let trig_hid = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => hovered.set(true)
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => hovered.set(false)
            @ui_protocol.EventFrame::Focus(focused=is_f) => focused.set(is_f)
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::Click,
              ..
            ) => if !is_full_peek() { on_pick() }
            @ui_protocol.EventFrame::Key(
              kind=@ui_protocol.EventKind::KeyDown,
              key_code~,
              ..
            ) if key_code == @ui_protocol.KEY_ENTER ||
              key_code == @ui_protocol.KEY_SPACE =>
              if !is_full_peek() {
                on_pick()
              }
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          trigger_btn.id(),
          @ui_protocol.EventKind::PointerEnter,
          trig_hid,
        )
        @ui_protocol.emit_bind_event(
          trigger_btn.id(),
          @ui_protocol.EventKind::PointerLeave,
          trig_hid,
        )
        @ui_protocol.emit_bind_event(
          trigger_btn.id(),
          @ui_protocol.EventKind::FocusChange,
          trig_hid,
        )
        @ui_protocol.emit_bind_event(
          trigger_btn.id(),
          @ui_protocol.EventKind::Click,
          trig_hid,
        )
        @ui_protocol.emit_bind_event(
          trigger_btn.id(),
          @ui_protocol.EventKind::KeyDown,
          trig_hid,
        )
        @ui_reactive.on_cleanup(fn() {
          @ui_protocol.unregister_handler(trig_hid)
        })
        @ui_dsl.on_file_drop(trigger_btn, fn(paths, _x, _y) {
          dispatch_dropped_paths(paths)
        })
      }
      let bar_children : Array[@ui_dsl.Node] = [trigger_btn]
      if !default_upload {
        bar_children.push(
          button(
            submit_label,
            variant=ButtonVariant::Primary,
            disabled_when=fn() { disabled || !has_pending_get() },
            test_id="\{base_tid}-submit",
            on_click=on_submit,
          ),
        )
      }
      if !accept_hint.is_empty() || max_files is Some(_) {
        let hint_txt = @ui_dsl.text_dyn(
          fn() {
            let cur_n = files.get().length()
            match max_files {
              Some(lim) =>
                if accept_hint.is_empty() {
                  "\{cur_n} / \{lim}"
                } else {
                  "\{accept_hint}  ·  \{cur_n} / \{lim}"
                }
              None => accept_hint
            }
          },
          size=12.0,
          color=t0.text_muted,
        )
        @ui_dsl.bind_text_style(hint_txt, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 12.0,
            weight: @ui_protocol.FontWeight::Regular,
            color: t.text_muted,
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        bar_children.push(hint_txt)
      }
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        align=@ui_protocol.Align::Center,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=bar_children,
      )
    }
    Dragger => {
      let t0 = @ui_dsl.use_theme_peek()
      let icon_node = fw_upload_dragger_icon()
      let title_node = @ui_dsl.text(
        dragger_title,
        size=16.0,
        weight=@ui_protocol.FontWeight::Regular,
        color=t0.text_primary,
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(title_node, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 16.0,
          weight: @ui_protocol.FontWeight::Regular,
          color: t.text_primary,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let dragger_children : Array[@ui_dsl.Node] = [icon_node, title_node]
      if !dragger_subtitle.is_empty() {
        let sub_node = @ui_dsl.text(
          dragger_subtitle,
          size=13.0,
          color=t0.text_muted,
          align=@ui_protocol.TextAlign::Center,
        )
        @ui_dsl.bind_text_style(sub_node, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 13.0,
            weight: @ui_protocol.FontWeight::Regular,
            color: t.text_muted,
            align: @ui_protocol.TextAlign::Center,
            monospace: false,
          }
        })
        dragger_children.push(sub_node)
      }
      if !accept_hint.is_empty() || max_files is Some(_) {
        let meta_txt = @ui_dsl.text_dyn(
          fn() {
            let cur_n = files.get().length()
            match max_files {
              Some(lim) =>
                if accept_hint.is_empty() {
                  "\{cur_n} / \{lim} files"
                } else {
                  "\{accept_hint}  ·  \{cur_n} / \{lim}"
                }
              None => accept_hint
            }
          },
          size=12.0,
          color=t0.text_muted,
          align=@ui_protocol.TextAlign::Center,
        )
        @ui_dsl.bind_text_style(meta_txt, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 12.0,
            weight: @ui_protocol.FontWeight::Regular,
            color: t.text_muted,
            align: @ui_protocol.TextAlign::Center,
            monospace: false,
          }
        })
        dragger_children.push(meta_txt)
      }
      for
        border_layer in fw_dashed_border_overlay(
          hovered,
          focused,
          disabled,
          is_full_get,
          "\{base_tid}-border-active",
        ) {
        dragger_children.push(border_layer)
      }
      let dragger_box = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.position(@ui_protocol.PositionMode::Relative),
          @ui_dsl.w_fill(),
          @ui_dsl.pad_xy(16.0, 24.0),
          @ui_dsl.gap(6.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
        ]),
        test_id="\{base_tid}-area",
        children=dragger_children,
      )
      @ui_dsl.bind_visual_style(dragger_box, fn() {
        let t = @ui_dsl.use_theme()
        let blocked = disabled || is_full_get()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(t.bg_surface_secondary),
          radius: Some((4.0 : Float)),
          opacity: Some(if disabled { (0.5 : Float) } else { (1.0 : Float) }),
          cursor: Some(
            if blocked {
              @ui_protocol.CursorIcon::NotAllowed
            } else {
              @ui_protocol.CursorIcon::Pointer
            },
          ),
        }
      })
      let _ = @ui_reactive.use_effect(fn() {
        let blocked = disabled || is_full_get()
        let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
        if blocked {
          bits = bits | @ui_protocol.A11Y_STATE_DISABLED
        }
        @ui_protocol.emit_set_semantics(dragger_box.id(), {
          role: Some(@ui_protocol.A11yRole::Button),
          label: Some(dragger_title),
          value: Some("\{files.get().length()} files"),
          description: if dragger_subtitle.is_empty() {
            None
          } else {
            Some(dragger_subtitle)
          },
          state_bits: Some(bits),
        })
      })
      if !disabled {
        let zone_hid = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => hovered.set(true)
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => hovered.set(false)
            @ui_protocol.EventFrame::Focus(focused=is_f) => focused.set(is_f)
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::Click,
              ..
            ) => if !is_full_peek() { on_pick() }
            @ui_protocol.EventFrame::Key(
              kind=@ui_protocol.EventKind::KeyDown,
              key_code~,
              ..
            ) if key_code == @ui_protocol.KEY_ENTER ||
              key_code == @ui_protocol.KEY_SPACE =>
              if !is_full_peek() {
                on_pick()
              }
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          dragger_box.id(),
          @ui_protocol.EventKind::PointerEnter,
          zone_hid,
        )
        @ui_protocol.emit_bind_event(
          dragger_box.id(),
          @ui_protocol.EventKind::PointerLeave,
          zone_hid,
        )
        @ui_protocol.emit_bind_event(
          dragger_box.id(),
          @ui_protocol.EventKind::FocusChange,
          zone_hid,
        )
        @ui_protocol.emit_bind_event(
          dragger_box.id(),
          @ui_protocol.EventKind::Click,
          zone_hid,
        )
        @ui_protocol.emit_bind_event(
          dragger_box.id(),
          @ui_protocol.EventKind::KeyDown,
          zone_hid,
        )
        @ui_reactive.on_cleanup(fn() {
          @ui_protocol.unregister_handler(zone_hid)
        })
        @ui_dsl.on_file_drop(dragger_box, fn(paths, _x, _y) {
          dispatch_dropped_paths(paths)
        })
      }
      if !default_upload {
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
          dragger_box,
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            justify=@ui_protocol.Justify::End,
            children=[
              button(
                submit_label,
                variant=ButtonVariant::Primary,
                disabled_when=fn() { disabled || !has_pending_get() },
                test_id="\{base_tid}-submit",
                on_click=on_submit,
              ),
            ],
          ),
        ])
      } else {
        dragger_box
      }
    }
  }

  let root_children : Array[@ui_dsl.Node] = []
  if list_type != UploadListType::ImageCard {
    match trigger {
      Some(render_custom_trigger) => {
        let custom_wrap = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.cursor(
              if disabled {
                @ui_protocol.CursorIcon::NotAllowed
              } else {
                @ui_protocol.CursorIcon::Pointer
              },
            ),
          ]),
          test_id="\{base_tid}-trigger",
          children=[render_custom_trigger()],
        )
        let _ = @ui_base.headless_button(custom_wrap, "Upload", disabled~, on_press=fn() {
          if !is_full_peek() {
            on_pick()
          }
        })
        root_children.push(custom_wrap)
      }
      None => root_children.push(trigger_section)
    }
  }
  if show_file_list && list_type == UploadListType::ImageCard {
    let cards = @ui_dsl.for_each_reactive(
      fn() { files.get() },
      key=fn(item) { item.id },
      fn(item_id, item_memo) {
        let card_hov = @ui_reactive.use_signal(false)
        let t0 = @ui_dsl.use_theme_peek()
        let thumb_node : @ui_dsl.Node = match render_thumbnail {
          Some(rt) => rt(item_memo.peek())
          None => {
            let badge_txt = @ui_dsl.text_dyn(
              fn() {
                match item_memo.get().status {
                  Error => "!"
                  Uploading => {
                    let pct = fw_clamp_i(
                      (item_memo.get().progress * (100.0 : Float) +
                      (0.5 : Float)).to_int(),
                      0,
                      100,
                    )
                    "\{pct}%"
                  }
                  _ => "IMG"
                }
              },
              size=14.0,
              weight=@ui_protocol.FontWeight::SemiBold,
              color=t0.text_secondary,
              align=@ui_protocol.TextAlign::Center,
            )
            @ui_dsl.bind_text_style(badge_txt, fn() {
              let t = @ui_dsl.use_theme()
              {
                font_size: 14.0,
                weight: @ui_protocol.FontWeight::SemiBold,
                color: match item_memo.get().status {
                  Error => t.danger
                  Uploading => t.accent_primary
                  _ => t.text_secondary
                },
                align: @ui_protocol.TextAlign::Center,
                monospace: false,
              }
            })
            badge_txt
          }
        }
        let fname = @ui_dsl.text_dyn(
          fn() { item_memo.get().name },
          size=10.5,
          color=t0.text_secondary,
          overflow=@ui_protocol.TextOverflow::Ellipsis,
          align=@ui_protocol.TextAlign::Center,
        )
        @ui_dsl.bind_text_style(fname, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 10.5,
            weight: @ui_protocol.FontWeight::Regular,
            color: t.text_secondary,
            align: @ui_protocol.TextAlign::Center,
            monospace: false,
          }
        })
        let overlay_btns : Array[@ui_dsl.Node] = []
        if show_preview_button && on_preview is Some(prev_cb) {
          let pv_box = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(24.0),
              @ui_dsl.h(24.0),
              @ui_dsl.radius(4.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
              @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.16)),
            ]),
            test_id="\{base_tid}-preview-\{item_id}",
            children=[
              @ui_dsl.text(
                "👁",
                size=12.0,
                color=@ui_protocol.Color::rgb(255, 255, 255),
              ),
            ],
          )
          overlay_btns.push(
            @ui_base.headless_button(pv_box, "Preview image", on_press=fn() {
              prev_cb(item_memo.peek())
            }),
          )
        }
        if show_download_button {
          let dl_box = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(24.0),
              @ui_dsl.h(24.0),
              @ui_dsl.radius(4.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
              @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.16)),
            ]),
            test_id="\{base_tid}-download-\{item_id}",
            children=[
              @ui_dsl.text(
                "↓",
                size=13.0,
                color=@ui_protocol.Color::rgb(255, 255, 255),
              ),
            ],
          )
          overlay_btns.push(
            @ui_base.headless_button(dl_box, "Download image", on_press=fn() {
              on_download(item_memo.peek())
            }),
          )
        }
        if show_remove_button && !disabled {
          let rm_box = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(24.0),
              @ui_dsl.h(24.0),
              @ui_dsl.radius(4.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
              @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.16)),
            ]),
            test_id="\{base_tid}-remove-\{item_id}",
            children=[
              @ui_dsl.text(
                "×",
                size=14.0,
                color=@ui_protocol.Color::rgb(255, 255, 255),
              ),
            ],
          )
          overlay_btns.push(
            @ui_base.headless_button(rm_box, "Remove file", on_press=fn() {
              files.update(fn(arr) {
                let kept : Array[UploadFileItem] = []
                for it in arr {
                  if it.id != item_id {
                    kept.push(it)
                  }
                }
                kept
              })
              on_remove(item_id)
            }),
          )
        }
        let scrim = @ui_dsl.row(
          position=@ui_protocol.PositionMode::Absolute,
          top=0.0,
          right=0.0,
          bottom=0.0,
          left=0.0,
          style=@ui_dsl.Style::of([
            @ui_dsl.gap(4.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.bg(@ui_protocol.Color::rgba(0, 0, 0, 0.52)),
            @ui_dsl.animate(motion_color_transition()),
            @ui_dsl.opacity_dyn(fn() {
              if card_hov.get() {
                (1.0 : Float)
              } else {
                (0.0 : Float)
              }
            }),
          ]),
          children=overlay_btns,
        )
        let card = @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.position(@ui_protocol.PositionMode::Relative),
            @ui_dsl.w(96.0),
            @ui_dsl.h(96.0),
            @ui_dsl.pad(6.0),
            @ui_dsl.gap(4.0),
            @ui_dsl.radius(4.0),
            @ui_dsl.clip_overflow(),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() {
              let t = @ui_dsl.use_theme()
              let c = match item_memo.get().status {
                Error => t.danger
                _ => t.border
              }
              ((1.0 : Float), c)
            }),
          ]),
          test_id="\{base_tid}-card-\{item_id}",
          children=[thumb_node, fname, scrim],
        )
        let ch_hid = @ui_protocol.register_handler(fn(ev) {
          match ev {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => card_hov.set(true)
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => card_hov.set(false)
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          card.id(),
          @ui_protocol.EventKind::PointerEnter,
          ch_hid,
        )
        @ui_protocol.emit_bind_event(
          card.id(),
          @ui_protocol.EventKind::PointerLeave,
          ch_hid,
        )
        @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(ch_hid) })
        card
      },
      direction=@ui_protocol.Direction::Row,
      gap=8.0,
    )
    // Inline Naive UI 96x96 dashed "+" trigger card right beside the photo wall tiles
    let add_card_slot = @ui_dsl.show(fn() { !is_full_get() }, fn() {
      let add_hov = @ui_reactive.use_signal(false)
      let add_foc = @ui_reactive.use_signal(false)
      let plus_txt = @ui_dsl.text(
        "+",
        size=24.0,
        weight=@ui_protocol.FontWeight::Regular,
        color=@ui_dsl.use_theme_peek().text_muted,
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(plus_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 24.0,
          weight: @ui_protocol.FontWeight::Regular,
          color: if !disabled && (add_hov.get() || add_foc.get()) {
            t.accent_primary
          } else {
            t.text_muted
          },
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let add_lbl = @ui_dsl.text(
        "点击上传",
        size=11.5,
        color=@ui_dsl.use_theme_peek().text_muted,
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(add_lbl, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 11.5,
          weight: @ui_protocol.FontWeight::Regular,
          color: if !disabled && (add_hov.get() || add_foc.get()) {
            t.accent_primary
          } else {
            t.text_muted
          },
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let add_kids : Array[@ui_dsl.Node] = [plus_txt, add_lbl]
      for
        bl in fw_dashed_border_overlay(
          add_hov,
          add_foc,
          disabled,
          is_full_get,
          "\{base_tid}-card-trigger-border",
        ) {
        add_kids.push(bl)
      }
      let add_box = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.position(@ui_protocol.PositionMode::Relative),
          @ui_dsl.w(96.0),
          @ui_dsl.h(96.0),
          @ui_dsl.gap(2.0),
          @ui_dsl.radius(4.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          @ui_dsl.cursor(
            if disabled {
              @ui_protocol.CursorIcon::NotAllowed
            } else {
              @ui_protocol.CursorIcon::Pointer
            },
          ),
        ]),
        test_id="\{base_tid}-trigger",
        children=add_kids,
      )
      let ah_hid = @ui_protocol.register_handler(fn(ev) {
        match ev {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerEnter,
            ..
          ) => add_hov.set(true)
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerLeave,
            ..
          ) => add_hov.set(false)
          @ui_protocol.EventFrame::Focus(focused=is_f) => add_foc.set(is_f)
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        add_box.id(),
        @ui_protocol.EventKind::PointerEnter,
        ah_hid,
      )
      @ui_protocol.emit_bind_event(
        add_box.id(),
        @ui_protocol.EventKind::PointerLeave,
        ah_hid,
      )
      @ui_protocol.emit_bind_event(
        add_box.id(),
        @ui_protocol.EventKind::FocusChange,
        ah_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(ah_hid) })
      @ui_dsl.on_file_drop(add_box, fn(paths, _x, _y) {
        dispatch_dropped_paths(paths)
      })
      @ui_base.headless_button(add_box, "Upload image", disabled~, on_press=fn() {
        if !is_full_peek() {
          on_pick()
        }
      })
    })
    root_children.push(
      @ui_dsl.wrap(gap=8.0, cross_gap=8.0, width=@ui_protocol.Size::Fill, children=[
        cards, add_card_slot,
      ]),
    )
  } else if show_file_list {
    let file_list = @ui_dsl.for_each_reactive(
      fn() { files.get() },
      key=fn(item) { item.id },
      fn(item_id, item_memo) {
        let row_hovered = @ui_reactive.use_signal(false)
        let dl_hovered = @ui_reactive.use_signal(false)
        let rm_hovered = @ui_reactive.use_signal(false)
        let t0 = @ui_dsl.use_theme_peek()
        let clip_icon = fw_upload_paperclip_icon(fn() {
          let t = @ui_dsl.use_theme()
          match item_memo.get().status {
            Error => t.danger
            Done => t.accent_primary
            _ => t.text_muted
          }
        })
        let name_txt = @ui_dsl.text_dyn(
          fn() { item_memo.get().name },
          size=13.0,
          weight=@ui_protocol.FontWeight::Regular,
          color=t0.text_primary,
          overflow=@ui_protocol.TextOverflow::Ellipsis,
        )
        @ui_dsl.bind_text_style(name_txt, fn() {
          let t = @ui_dsl.use_theme()
          let st = item_memo.get().status
          {
            font_size: 13.0,
            weight: @ui_protocol.FontWeight::Regular,
            color: match st {
              Done => t.accent_primary
              Error => t.danger
              _ => t.text_primary
            },
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        let size_txt = @ui_dsl.text_dyn(
          fn() {
            let sz = item_memo.get().size_bytes
            if sz > 0L {
              fw_format_bytes(sz)
            } else {
              ""
            }
          },
          size=11.5,
          color=t0.text_muted,
        )
        @ui_dsl.bind_text_style(size_txt, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 11.5,
            weight: @ui_protocol.FontWeight::Regular,
            color: t.text_muted,
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        let status_txt = @ui_dsl.text_dyn(
          fn() {
            let it = item_memo.get()
            match it.status {
              Uploading => {
                let pct = fw_clamp_i(
                  (it.progress * (100.0 : Float) + (0.5 : Float)).to_int(),
                  0,
                  100,
                )
                "\{pct}%"
              }
              Pending => if default_upload { "" } else { "待上传" }
              Done => ""
              Error => "失败"
            }
          },
          size=11.5,
          weight=@ui_protocol.FontWeight::Medium,
        )
        @ui_dsl.bind_text_style(status_txt, fn() {
          let t = @ui_dsl.use_theme()
          let c = match item_memo.get().status {
            Uploading => t.accent_primary
            Error => t.danger
            _ => t.text_muted
          }
          {
            font_size: 11.5,
            weight: @ui_protocol.FontWeight::Medium,
            color: c,
            align: @ui_protocol.TextAlign::Right,
            monospace: false,
          }
        })
        let action_nodes : Array[@ui_dsl.Node] = [status_txt]
        if show_retry_button {
          action_nodes.push(
            @ui_dsl.show(
              fn() { item_memo.get().status == UploadFileStatus::Error },
              fn() {
                let rt_box = @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(22.0),
                    @ui_dsl.h(22.0),
                    @ui_dsl.radius(4.0),
                    @ui_dsl.align(@ui_protocol.Align::Center),
                    @ui_dsl.justify(@ui_protocol.Justify::Center),
                    @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
                  ]),
                  test_id="\{base_tid}-retry-\{item_id}",
                  children=[
                    @ui_dsl.text(
                      "↻",
                      size=13.0,
                      color=@ui_dsl.use_theme_peek().accent_primary,
                    ),
                  ],
                )
                @ui_base.headless_button(rt_box, "Retry upload", disabled~, on_press=fn() {
                  let cur = item_memo.peek()
                  if on_retry is Some(cb) {
                    cb(cur)
                  } else {
                    run_custom_request(cur)
                  }
                })
              },
            ),
          )
        }
        if show_download_button {
          let dl_glyph = @ui_dsl.text(
            "↓",
            size=13.0,
            weight=@ui_protocol.FontWeight::Medium,
            color=t0.text_muted,
            align=@ui_protocol.TextAlign::Center,
          )
          @ui_dsl.bind_text_style(dl_glyph, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: 13.0,
              weight: @ui_protocol.FontWeight::Medium,
              color: if dl_hovered.get() {
                t.accent_primary
              } else {
                t.text_muted
              },
              align: @ui_protocol.TextAlign::Center,
              monospace: false,
            }
          })
          let dl_btn = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(22.0),
              @ui_dsl.h(22.0),
              @ui_dsl.radius(4.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
              @ui_dsl.animate(motion_color_transition()),
              @ui_dsl.bg_dyn(fn() {
                let t = @ui_dsl.use_theme()
                if dl_hovered.get() {
                  widget_color_alpha(t.accent_primary, 0.14)
                } else {
                  @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                }
              }),
            ]),
            test_id="\{base_tid}-download-\{item_id}",
            children=[dl_glyph],
          )
          let dl_hid = @ui_protocol.register_handler(fn(evt) {
            match evt {
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::PointerEnter,
                ..
              ) => dl_hovered.set(true)
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::PointerLeave,
                ..
              ) => dl_hovered.set(false)
              _ => ()
            }
          })
          @ui_protocol.emit_bind_event(
            dl_btn.id(),
            @ui_protocol.EventKind::PointerEnter,
            dl_hid,
          )
          @ui_protocol.emit_bind_event(
            dl_btn.id(),
            @ui_protocol.EventKind::PointerLeave,
            dl_hid,
          )
          @ui_reactive.on_cleanup(fn() {
            @ui_protocol.unregister_handler(dl_hid)
          })
          action_nodes.push(
            @ui_base.headless_button(dl_btn, "Download file", disabled~, on_press=fn() {
              on_download(item_memo.peek())
            }),
          )
        }
        if show_remove_button {
          let rm_glyph = @ui_dsl.text(
            "×",
            size=14.0,
            weight=@ui_protocol.FontWeight::Medium,
            color=t0.text_muted,
            align=@ui_protocol.TextAlign::Center,
          )
          @ui_dsl.bind_text_style(rm_glyph, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: 14.0,
              weight: @ui_protocol.FontWeight::Medium,
              color: if rm_hovered.get() {
                t.danger
              } else {
                t.text_muted
              },
              align: @ui_protocol.TextAlign::Center,
              monospace: false,
            }
          })
          let rm_btn = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(22.0),
              @ui_dsl.h(22.0),
              @ui_dsl.radius(4.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
              @ui_dsl.animate(motion_color_transition()),
              @ui_dsl.bg_dyn(fn() {
                let t = @ui_dsl.use_theme()
                if rm_hovered.get() {
                  widget_color_alpha(t.danger, 0.14)
                } else {
                  @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                }
              }),
            ]),
            test_id="\{base_tid}-remove-\{item_id}",
            children=[rm_glyph],
          )
          let rm_hid = @ui_protocol.register_handler(fn(evt) {
            match evt {
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::PointerEnter,
                ..
              ) => rm_hovered.set(true)
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::PointerLeave,
                ..
              ) => rm_hovered.set(false)
              _ => ()
            }
          })
          @ui_protocol.emit_bind_event(
            rm_btn.id(),
            @ui_protocol.EventKind::PointerEnter,
            rm_hid,
          )
          @ui_protocol.emit_bind_event(
            rm_btn.id(),
            @ui_protocol.EventKind::PointerLeave,
            rm_hid,
          )
          @ui_reactive.on_cleanup(fn() {
            @ui_protocol.unregister_handler(rm_hid)
          })
          action_nodes.push(
            @ui_base.headless_button(rm_btn, "Remove file", disabled~, on_press=fn() {
              files.update(fn(arr) {
                let kept : Array[UploadFileItem] = []
                for it in arr {
                  if it.id != item_id {
                    kept.push(it)
                  }
                }
                kept
              })
              on_remove(item_id)
            }),
          )
        }
        let lead_icon : @ui_dsl.Node = if list_type == UploadListType::Image {
          match render_thumbnail {
            Some(rt) => rt(item_memo.peek())
            None => {
              let img_glyph = @ui_dsl.text(
                "🖼",
                size=16.0,
                color=t0.text_secondary,
                align=@ui_protocol.TextAlign::Center,
              )
              @ui_dsl.bind_text_style(img_glyph, fn() {
                let t = @ui_dsl.use_theme()
                {
                  font_size: 16.0,
                  weight: @ui_protocol.FontWeight::Regular,
                  color: t.text_secondary,
                  align: @ui_protocol.TextAlign::Center,
                  monospace: false,
                }
              })
              @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w(36.0),
                  @ui_dsl.h(36.0),
                  @ui_dsl.radius(5.0),
                  @ui_dsl.flex_shrink(0.0),
                  @ui_dsl.align(@ui_protocol.Align::Center),
                  @ui_dsl.justify(@ui_protocol.Justify::Center),
                  @ui_dsl.bg_dyn(fn() {
                    @ui_dsl.use_theme().bg_surface_secondary
                  }),
                  @ui_dsl.border_dyn(fn() {
                    ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
                  }),
                ]),
                children=[img_glyph],
              )
            }
          }
        } else {
          clip_icon
        }
        let main_row = @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          children=[
            @ui_dsl.row(
              flex_grow=1.0,
              min_width=@ui_protocol.Size::Px(0.0),
              gap=6.0,
              align=@ui_protocol.Align::Center,
              children=[lead_icon, name_txt, size_txt],
            ),
            @ui_dsl.row(
              gap=4.0,
              align=@ui_protocol.Align::Center,
              flex_shrink=0.0,
              children=action_nodes,
            ),
          ],
        )
        let progress_row = @ui_dsl.show(
          fn() { item_memo.get().status == UploadFileStatus::Uploading },
          fn() {
            let fill = @ui_dsl.row(
              height=@ui_protocol.Size::Px(2.0),
              width=@ui_protocol.Size::Px(0.0),
              radius=999.0,
              bg=@ui_dsl.use_theme_peek().accent_primary,
              animate=@ui_protocol.Transition::snappy(),
            )
            let track = @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.h(2.0),
                @ui_dsl.radius(999.0),
                @ui_dsl.clip_overflow(),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
              ]),
              children=[fill],
            )
            let track_rect = @ui_dsl.use_node_rect(track)
            @ui_dsl.bind_layout_style(fill, fn() {
              let frac = fw_clamp_f(item_memo.get().progress, 0.0, 1.0)
              let rw = track_rect.get().width
              let bar_w = if rw > (1.0 : Float) { rw } else { (220.0 : Float) }
              {
                ..@ui_protocol.LayoutStyle::empty(),
                width: Some(@ui_protocol.Size::Px(bar_w * frac)),
              }
            })
            @ui_dsl.bind_visual_style(fill, fn() {
              let t = @ui_dsl.use_theme()
              {
                ..@ui_protocol.VisualStyle::empty(),
                bg_color: Some(t.accent_primary),
                radius: Some((999.0 : Float)),
              }
            })
            track
          },
        )
        let err_row = @ui_dsl.show(
          fn() {
            let it = item_memo.get()
            it.status == UploadFileStatus::Error && !it.error_msg.is_empty()
          },
          fn() {
            @ui_dsl.text_dyn(
              fn() { item_memo.get().error_msg },
              size=11.5,
              color=@ui_dsl.use_theme_peek().danger,
            )
          },
        )
        let item_row = @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad_xy(10.0, 6.0),
            @ui_dsl.gap(4.0),
            @ui_dsl.radius(4.0),
            @ui_dsl.animate(motion_color_transition()),
            @ui_dsl.bg_dyn(fn() {
              let t = @ui_dsl.use_theme()
              if row_hovered.get() {
                t.bg_surface_secondary
              } else {
                @ui_protocol.Color::rgba(0, 0, 0, 0.0)
              }
            }),
          ]),
          test_id="\{base_tid}-item-\{item_id}",
          children=[main_row, progress_row, err_row],
        )
        let row_hid = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => row_hovered.set(true)
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => row_hovered.set(false)
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          item_row.id(),
          @ui_protocol.EventKind::PointerEnter,
          row_hid,
        )
        @ui_protocol.emit_bind_event(
          item_row.id(),
          @ui_protocol.EventKind::PointerLeave,
          row_hid,
        )
        @ui_reactive.on_cleanup(fn() {
          @ui_protocol.unregister_handler(row_hid)
        })
        item_row
      },
      gap=2.0,
    )
    root_children.push(file_list)
  }

  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    gap=8.0,
    test_id?,
    children=root_children,
  )
}

///|
// ============================================================================
// 5. Multi-Select (`multi_select`, tags + overflow + live search + Fixed popup)
// ============================================================================

///|
/// Naive UI-inspired Multi-Select dropdown (`A11yRole::ComboBox`) displaying removable
/// tag pills, `+N` overflow badge when exceeding `max_tag_count`, clear-all button,
/// and a viewport-clamped `Fixed` popover with live search and checkmarked option rows.
pub fn multi_select(
  selected : @ui_reactive.Signal[Array[String]],
  options : Array[(String, String)],
  placeholder~ : String = "Select items...",
  size? : @ui_dsl.ControlSize,
  status? : InputStatus,
  searchable~ : Bool = true,
  max_tag_count~ : Int32 = 3,
  max_selection? : Int32,
  tag_creatable~ : Bool = false,
  disabled_values~ : Array[String] = [],
  render_option? : (String, String) -> @ui_dsl.Node,
  disabled~ : Bool = false,
  width~ : Float = 280.0,
  test_id? : String,
  on_change~ : (Array[String]) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (eff_size, eff_status, disabled) = resolve_form_control(
    size, status, disabled,
  )
  let base_tid = match test_id {
    Some(tid) => tid
    None => "multi-select"
  }
  let box_w = if width < (140.0 : Float) { (140.0 : Float) } else { width }
  let max_tags = if max_tag_count < 1 { 1 } else { max_tag_count }
  let open = @ui_reactive.use_signal(false)
  let hovered = @ui_reactive.use_signal(false)
  let focused = @ui_reactive.use_signal(false)
  let search_query = @ui_reactive.use_signal("")

  let label_by_val : Map[String, String] = Map([])
  for opt in options {
    label_by_val[opt.0] = opt.1
  }
  let label_of = fn(val : String) -> String {
    match label_by_val.get(val) {
      Some(lbl) => lbl
      None => val
    }
  }
  let toggle_value = fn(val : String) {
    if disabled_values.contains(val) {
      return
    }
    let cur = selected.peek()
    let next : Array[String] = []
    let mut found = false
    for s in cur {
      if s == val {
        found = true
      } else {
        next.push(s)
      }
    }
    if !found {
      let allowed = match max_selection {
        Some(lim) => cur.length() < lim
        None => true
      }
      if !allowed {
        return
      }
      next.push(val)
    }
    selected.set(next)
    on_change(next)
  }
  let remove_value = fn(val : String) {
    let next : Array[String] = []
    for s in selected.peek() {
      if s != val {
        next.push(s)
      }
    }
    selected.set(next)
    on_change(next)
  }
  let close_popup = fn() {
    open.set(false)
    search_query.set("")
  }

  let t0 = @ui_dsl.use_theme_peek()
  let placeholder_node = @ui_dsl.show(fn() { selected.get().is_empty() }, fn() {
    let ph = @ui_dsl.text(
      placeholder,
      size=13.5,
      color=@ui_dsl.use_theme_peek().text_muted,
    )
    @ui_dsl.bind_text_style(ph, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 13.5,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_muted,
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    ph
  })

  let visible_tags = @ui_dsl.for_each(
    fn() {
      let arr = selected.get()
      let lim = if arr.length() < max_tags { arr.length() } else { max_tags }
      let out : Array[String] = Array(capacity=lim)
      for i in 0..<lim {
        out.push(arr[i])
      }
      out
    },
    key=fn(v) { v },
    fn(tag_val) {
      let lbl = @ui_dsl.text(
        label_of(tag_val),
        size=12.0,
        weight=@ui_protocol.FontWeight::Medium,
        color=@ui_dsl.use_theme_peek().text_primary,
      )
      @ui_dsl.bind_text_style(lbl, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 12.0,
          weight: @ui_protocol.FontWeight::Medium,
          color: t.text_primary,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let pill_children : Array[@ui_dsl.Node] = [lbl]
      if !disabled {
        let x_txt = @ui_dsl.text(
          "×",
          size=12.0,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=@ui_dsl.use_theme_peek().text_muted,
        )
        let x_btn = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
            @ui_dsl.pad_xy(2.0, 0.0),
          ]),
          test_id="\{base_tid}-tag-remove-\{tag_val}",
          children=[x_txt],
        )
        let x_hid = @ui_protocol.register_handler(fn(evt) {
          if evt
            is @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::Click,
              ..
            ) {
            remove_value(tag_val)
          }
        })
        @ui_protocol.emit_bind_event(
          x_btn.id(),
          @ui_protocol.EventKind::Click,
          x_hid,
        )
        @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(x_hid) })
        pill_children.push(x_btn)
      }
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.pad_xy(7.0, 2.0),
          @ui_dsl.gap(4.0),
          @ui_dsl.radius(4.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
        ]),
        test_id="\{base_tid}-tag-\{tag_val}",
        children=pill_children,
      )
    },
    direction=@ui_protocol.Direction::Row,
    gap=4.0,
  )

  let overflow_badge = @ui_dsl.show(
    fn() { selected.get().length() > max_tags },
    fn() {
      let ov_txt = @ui_dsl.text_dyn(
        fn() { "+\{selected.get().length() - max_tags}" },
        size=11.5,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_dsl.use_theme_peek().accent_primary,
      )
      @ui_dsl.bind_text_style(ov_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 11.5,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: t.accent_primary,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.pad_xy(6.0, 2.0),
          @ui_dsl.radius(4.0),
          @ui_dsl.bg_dyn(fn() {
            widget_color_alpha(@ui_dsl.use_theme().accent_primary, 0.14)
          }),
        ]),
        test_id="\{base_tid}-overflow",
        children=[ov_txt],
      )
    },
  )

  let clear_all_node = @ui_dsl.show(
    fn() { !disabled && !selected.get().is_empty() },
    fn() {
      let clr_txt = @ui_dsl.text(
        "×",
        size=13.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_dsl.use_theme_peek().text_muted,
        align=@ui_protocol.TextAlign::Center,
      )
      let clr_btn = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(18.0),
          @ui_dsl.h(18.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        ]),
        test_id="\{base_tid}-clear",
        children=[clr_txt],
      )
      let clr_hid = @ui_protocol.register_handler(fn(evt) {
        if evt
          is @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) {
          selected.set([])
          on_change([])
        }
      })
      @ui_protocol.emit_bind_event(
        clr_btn.id(),
        @ui_protocol.EventKind::Click,
        clr_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(clr_hid) })
      clr_btn
    },
  )

  let chevron = @ui_dsl.text_dyn(
    fn() { if open.get() { "▴" } else { "▾" } },
    size=12.0,
    color=t0.text_muted,
    align=@ui_protocol.TextAlign::Center,
  )
  @ui_dsl.bind_text_style(chevron, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 12.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: t.text_muted,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })

  let left_content = @ui_dsl.row(
    flex_grow=1.0,
    min_width=@ui_protocol.Size::Px(0.0),
    flex_wrap=@ui_protocol.FlexWrap::Wrap,
    gap=4.0,
    align=@ui_protocol.Align::Center,
    children=[placeholder_node, visible_tags, overflow_badge],
  )
  let right_controls = @ui_dsl.row(gap=4.0, align=@ui_protocol.Align::Center, children=[
    clear_all_node, chevron,
  ])

  let trigger = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.cursor(
        if disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    ]),
    width=@ui_protocol.Size::Px(box_w),
    min_height=@ui_protocol.Size::Px(eff_size.height(t0)),
    padding=@ui_protocol.Edge::symmetric(vertical=4.0, horizontal=10.0),
    gap=6.0,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::SpaceBetween,
    bg=t0.bg_surface,
    radius=eff_size.radius(t0),
    border_width=1.0,
    border_color=t0.border,
    opacity?=if disabled { Some((0.5 : Float)) } else { None },
    animate=fw_input_transition(),
    test_id="\{base_tid}-trigger",
    children=[left_content, right_controls],
  )
  @ui_dsl.bind_visual_style(trigger, fn() {
    let t = @ui_dsl.use_theme()
    let is_open = !disabled && open.get()
    let is_foc = !disabled && focused.get()
    let is_active = is_open || is_foc
    let is_hov = !disabled && hovered.get()
    let st = eff_status()
    let (bc, ring_c) = match st {
      Error => (t.danger, t.danger)
      Warning => (t.warning, t.warning)
      Default =>
        (
          if disabled {
            t.border
          } else if is_active {
            t.border_focus
          } else if is_hov {
            t.accent_hover
          } else {
            t.border
          },
          t.border_focus,
        )
    }
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      radius: Some(eff_size.radius(t)),
      border_width: Some((1.0 : Float)),
      border_color: Some(bc),
      shadow: Some(fw_focus_glow(ring_c, is_active)),
      opacity: Some(if disabled { (0.5 : Float) } else { (1.0 : Float) }),
      cursor: Some(
        if disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    }
  })

  let _ = @ui_reactive.use_effect(fn() {
    let is_open = open.get()
    let cur = selected.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if is_open {
      bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
    }
    @ui_protocol.emit_set_semantics(trigger.id(), {
      role: Some(@ui_protocol.A11yRole::ComboBox),
      label: Some(placeholder),
      value: Some("\{cur.length()} selected"),
      description: None,
      state_bits: Some(bits),
    })
  })

  if !disabled {
    let trig_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          if open.peek() {
            close_popup()
          } else {
            open.set(true)
          }
        @ui_protocol.EventFrame::Focus(focused=is_foc) => focused.set(is_foc)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_ENTER ||
            key_code == @ui_protocol.KEY_SPACE {
            if open.peek() {
              close_popup()
            } else {
              open.set(true)
            }
          } else if key_code == @ui_protocol.KEY_ESCAPE {
            close_popup()
          } else if key_code == @ui_protocol.KEY_BACKSPACE {
            let cur = selected.peek()
            if !cur.is_empty() {
              remove_value(cur[cur.length() - 1])
            }
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerEnter,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerLeave,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::Click,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::KeyDown,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::FocusChange,
      trig_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(trig_hid) })
  }

  let wrapper = @ui_dsl.column(width=@ui_protocol.Size::Px(box_w), test_id?, children=[
    trigger,
  ])
  let trig_rect = @ui_dsl.use_node_rect(wrapper)
  let est_h : Float = if searchable { 268.0 } else { 224.0 }

  let backdrop_layer = @ui_dsl.show(fn() { open.get() }, fn() {
    let bd = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Fixed,
      left=0.0,
      right=0.0,
      top=0.0,
      bottom=0.0,
      z_index=699,
      test_id="\{base_tid}-backdrop",
      children=[],
    )
    let bd_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          close_popup()
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_ESCAPE => close_popup()
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(bd.id(), @ui_protocol.EventKind::Click, bd_hid)
    @ui_protocol.emit_bind_event(
      bd.id(),
      @ui_protocol.EventKind::KeyDown,
      bd_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(bd_hid) })
    bd
  })

  let popover_layer = @ui_dsl.show(
    fn() { open.get() },
    exit_transition=fw_popup_exit_transition(),
    exit_opacity=0.0,
    exit_sx=0.95,
    exit_sy=0.95,
    exit_ty=-4.0,
    fn() {
      let panel_children : Array[@ui_dsl.Node] = []
      if searchable {
        panel_children.push(
          text_input(
            search_query,
            placeholder=if tag_creatable {
              "Search or create..."
            } else {
              "Search..."
            },
            width=@ui_protocol.Size::Fill,
            test_id="\{base_tid}-search",
            on_submit=fn(raw) {
              if tag_creatable {
                let trimmed = raw.trim().to_owned()
                if !trimmed.is_empty() {
                  toggle_value(trimmed)
                  search_query.set("")
                }
              }
            },
          ),
        )
      }
      let filtered_options = fn() -> Array[(String, String)] {
        let q_raw = search_query.get().trim().to_owned()
        let q = fw_to_lower_ascii(q_raw)
        if q.is_empty() {
          return options
        }
        let out : Array[(String, String)] = []
        let mut exact = false
        for opt in options {
          if fw_to_lower_ascii(opt.0) == q || fw_to_lower_ascii(opt.1) == q {
            exact = true
          }
          if fw_to_lower_ascii(opt.1).contains(q) ||
            fw_to_lower_ascii(opt.0).contains(q) {
            out.push(opt)
          }
        }
        if tag_creatable && !exact {
          out.push((q_raw, "+ Create \"\{q_raw}\""))
        }
        out
      }
      let option_list = @ui_dsl.for_each(
        filtered_options,
        key=fn(opt) { opt.0 },
        fn(opt) {
          let (opt_val, opt_label) = opt
          let opt_dis = disabled_values.contains(opt_val)
          let row_hov = @ui_reactive.use_signal(false)
          let is_sel = fn() { selected.get().contains(opt_val) }
          let lbl = match render_option {
            Some(rf) => rf(opt_val, opt_label)
            None => {
              let t_lbl = @ui_dsl.text(
                opt_label,
                size=13.5,
                color=@ui_dsl.use_theme_peek().text_primary,
              )
              @ui_dsl.bind_text_style(t_lbl, fn() {
                let t = @ui_dsl.use_theme()
                let sel = is_sel()
                {
                  font_size: 13.5,
                  weight: if sel {
                    @ui_protocol.FontWeight::SemiBold
                  } else {
                    @ui_protocol.FontWeight::Regular
                  },
                  color: if opt_dis {
                    t.text_muted
                  } else if sel {
                    t.accent_primary
                  } else {
                    t.text_primary
                  },
                  align: @ui_protocol.TextAlign::Left,
                  monospace: false,
                }
              })
              t_lbl
            }
          }
          let chk = @ui_dsl.text_dyn(
            fn() { if is_sel() { "✓" } else { "" } },
            size=13.0,
            weight=@ui_protocol.FontWeight::Bold,
            color=@ui_dsl.use_theme_peek().accent_primary,
            align=@ui_protocol.TextAlign::Right,
          )
          @ui_dsl.bind_text_style(chk, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: 13.0,
              weight: @ui_protocol.FontWeight::Bold,
              color: t.accent_primary,
              align: @ui_protocol.TextAlign::Right,
              monospace: false,
            }
          })
          let row_node = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad_xy(10.0, 7.0),
              @ui_dsl.gap(8.0),
              @ui_dsl.radius(5.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
              @ui_dsl.cursor(
                if opt_dis {
                  @ui_protocol.CursorIcon::NotAllowed
                } else {
                  @ui_protocol.CursorIcon::Pointer
                },
              ),
              @ui_dsl.animate(motion_color_transition()),
              @ui_dsl.bg_dyn(fn() {
                let t = @ui_dsl.use_theme()
                if opt_dis {
                  @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                } else if is_sel() {
                  widget_color_alpha(t.accent_primary, 0.14)
                } else if row_hov.get() {
                  t.bg_surface_secondary
                } else {
                  @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                }
              }),
            ]),
            opacity?=if opt_dis { Some((0.5 : Float)) } else { None },
            test_id="\{base_tid}-option-\{opt_val}",
            children=[lbl, chk],
          )
          let _ = @ui_reactive.use_effect(fn() {
            let sel = is_sel()
            let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
            if opt_dis {
              bits = bits | @ui_protocol.A11Y_STATE_DISABLED
            }
            if sel {
              bits = bits | @ui_protocol.A11Y_STATE_SELECTED
            }
            @ui_protocol.emit_set_semantics(row_node.id(), {
              role: Some(@ui_protocol.A11yRole::MenuItem),
              label: Some(opt_label),
              value: Some(opt_val),
              description: None,
              state_bits: Some(bits),
            })
          })
          if !opt_dis {
            let row_hid = @ui_protocol.register_handler(fn(evt) {
              match evt {
                @ui_protocol.EventFrame::Pointer(
                  kind=@ui_protocol.EventKind::PointerEnter,
                  ..
                ) => row_hov.set(true)
                @ui_protocol.EventFrame::Pointer(
                  kind=@ui_protocol.EventKind::PointerLeave,
                  ..
                ) => row_hov.set(false)
                @ui_protocol.EventFrame::Pointer(
                  kind=@ui_protocol.EventKind::Click,
                  ..
                ) => toggle_value(opt_val)
                _ => ()
              }
            })
            @ui_protocol.emit_bind_event(
              row_node.id(),
              @ui_protocol.EventKind::PointerEnter,
              row_hid,
            )
            @ui_protocol.emit_bind_event(
              row_node.id(),
              @ui_protocol.EventKind::PointerLeave,
              row_hid,
            )
            @ui_protocol.emit_bind_event(
              row_node.id(),
              @ui_protocol.EventKind::Click,
              row_hid,
            )
            @ui_reactive.on_cleanup(fn() {
              @ui_protocol.unregister_handler(row_hid)
            })
          }
          row_node
        },
        gap=2.0,
      )
      let empty_notice = @ui_dsl.show(fn() { filtered_options().is_empty() }, fn() {
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          padding=@ui_protocol.Edge::symmetric(vertical=12.0, horizontal=8.0),
          justify=@ui_protocol.Justify::Center,
          children=[
            @ui_dsl.text(
              "No matching options",
              size=12.5,
              color=@ui_dsl.use_theme_peek().text_muted,
            ),
          ],
        )
      })
      let scroll_body = @ui_dsl.scroll_container(
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Px(196.0),
        children=[
          @ui_dsl.column(width=@ui_protocol.Size::Fill, children=[
            option_list, empty_notice,
          ]),
        ],
      )
      panel_children.push(scroll_body)

      let panel = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        top=0.0,
        z_index=700,
        style=@ui_dsl.Style::of([
          @ui_dsl.w(box_w),
          @ui_dsl.pad(6.0),
          @ui_dsl.gap(6.0),
          @ui_dsl.radius(8.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(fw_popup_shadow()),
        ]),
        test_id="\{base_tid}-menu",
        children=panel_children,
      )
      @ui_protocol.emit_set_semantics(panel.id(), {
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::Menu),
        label: Some(placeholder),
      })
      let esc_hid = @ui_protocol.register_handler(fn(evt) {
        if evt
          is @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) &&
          key_code == @ui_protocol.KEY_ESCAPE {
          close_popup()
        }
      })
      @ui_protocol.emit_bind_event(
        panel.id(),
        @ui_protocol.EventKind::Click,
        esc_hid,
      )
      @ui_protocol.emit_bind_event(
        panel.id(),
        @ui_protocol.EventKind::KeyDown,
        esc_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(esc_hid) })

      @ui_dsl.bind_layout_style(panel, fn() {
        let (lx, ty) = fw_clamp_popup_pos(trig_rect.get(), box_w, est_h)
        { ..@ui_protocol.LayoutStyle::empty(), left: Some(lx), top: Some(ty), }
      })
      @ui_dsl.animate_enter(
        panel,
        from_opacity=0.0,
        from_ty=-4.0,
        transition=motion_fade_in_scale_up(),
      )
      panel
    },
  )

  @ui_dsl.column(gap=0.0, children=[wrapper, backdrop_layer, popover_layer])
}

///|
// ============================================================================
// 6. Cascader (`cascader`, `CascaderOption`, dynamic multi-column popover)
// ============================================================================

///|
/// Check strategy for `cascader` (`All` / `Parent` / `Child`, matching Naive UI `check-strategy`).
#derive(Eq, Debug)
pub(all) enum CascaderCheckStrategy {
  All
  Parent
  Child
}

///|
/// Hierarchical option node for `cascader`.
/// Set `is_leaf=false` with `children=[]` to mark an async lazy-load branch (`on_load`).
#derive(Eq, Debug)
pub(all) struct CascaderOption {
  value : String
  label : String
  children : Array[CascaderOption]
  disabled : Bool
  is_leaf : Bool
}

///|
/// Construct a `CascaderOption`.
pub fn CascaderOption::new(
  value~ : String,
  label~ : String,
  children~ : Array[CascaderOption] = [],
  disabled~ : Bool = false,
  is_leaf~ : Bool = true,
) -> CascaderOption {
  let leaf = if !children.is_empty() { false } else { is_leaf }
  { value, label, children, disabled, is_leaf: leaf, }
}

///|
fn fw_cascader_paths_eq(a : Array[String], b : Array[String]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i in 0..<a.length() {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
fn fw_cascader_paths_has(
  paths : Array[Array[String]],
  target : Array[String],
) -> Bool {
  for p in paths {
    if fw_cascader_paths_eq(p, target) {
      return true
    }
  }
  false
}

///|
fn fw_cascader_collect_desc_leaves(
  opt : CascaderOption,
  prefix : Array[String],
  out : Array[Array[String]],
) -> Unit {
  if opt.disabled {
    return
  }
  if opt.children.is_empty() {
    out.push(prefix)
  } else {
    for ch in opt.children {
      let next = prefix.copy()
      next.push(ch.value)
      fw_cascader_collect_desc_leaves(ch, next, out)
    }
  }
}

///|
fn fw_cascader_format_path(
  options : Array[CascaderOption],
  path : Array[String],
  separator : String,
  show_path : Bool,
) -> String {
  let labels = fw_resolve_cascader_labels(options, path)
  if labels.is_empty() {
    ""
  } else if show_path {
    fw_join_strings(labels, separator)
  } else {
    labels[labels.length() - 1]
  }
}

///|
fn fw_resolve_cascader_labels(
  options : Array[CascaderOption],
  path : Array[String],
) -> Array[String] {
  let labels : Array[String] = []
  let mut level = options
  for val in path {
    let mut found : CascaderOption? = None
    for opt in level {
      if opt.value == val {
        found = Some(opt)
        break
      }
    }
    match found {
      Some(opt) => {
        labels.push(opt.label)
        level = opt.children
      }
      None => {
        labels.push(val)
        break
      }
    }
  }
  labels
}

///|
fn fw_join_strings(parts : Array[String], sep : String) -> String {
  let sb = StringBuilder()
  for i in 0..<parts.length() {
    if i > 0 {
      sb.write_string(sep)
    }
    sb.write_string(parts[i])
  }
  sb.to_string()
}

///|
fn fw_cascader_columns_for_path(
  options : Array[CascaderOption],
  active_path : Array[String],
) -> Array[(Int32, Array[CascaderOption])] {
  let cols : Array[(Int32, Array[CascaderOption])] = [(0, options)]
  let mut level = options
  for depth in 0..<active_path.length() {
    let target = active_path[depth]
    let mut next_children : Array[CascaderOption] = []
    for opt in level {
      if opt.value == target {
        next_children = opt.children
        break
      }
    }
    if next_children.is_empty() {
      break
    }
    cols.push((depth + 1, next_children))
    level = next_children
  }
  cols
}

///|
/// Full Naive UI-aligned hierarchical Cascader (`A11yRole::ComboBox`) supporting single &
/// `multiple` checkbox selection with `cascade` + `check_strategy` (`All`/`Parent`/`Child`) +
/// removable tag chips + `max_tag_count`, `show_path`, `expand_on_hover`, `filterable`,
/// async lazy loading (`options_signal` + `loading_values` + `on_load` + `is_leaf=false`),
/// custom `render_label`, `action` footer slot, `size`, `status`, `clearable`, and `disabled`.
pub fn cascader(
  selected_path : @ui_reactive.Signal[Array[String]],
  options : Array[CascaderOption],
  options_signal? : @ui_reactive.Signal[Array[CascaderOption]],
  loading_values? : @ui_reactive.Signal[Array[String]],
  separator~ : String = " / ",
  placeholder~ : String = "Please select...",
  size? : @ui_dsl.ControlSize,
  status? : InputStatus,
  multiple~ : Bool = false,
  selected_paths? : @ui_reactive.Signal[Array[Array[String]]],
  cascade~ : Bool = true,
  cascade_signal? : @ui_reactive.Signal[Bool],
  check_strategy~ : CascaderCheckStrategy = CascaderCheckStrategy::Child,
  check_strategy_signal? : @ui_reactive.Signal[CascaderCheckStrategy],
  show_path~ : Bool = true,
  show_path_signal? : @ui_reactive.Signal[Bool],
  max_tag_count? : Int32,
  max_tag_count_signal? : @ui_reactive.Signal[Int32?],
  clearable~ : Bool = true,
  expand_on_hover~ : Bool = false,
  expand_on_hover_signal? : @ui_reactive.Signal[Bool],
  filterable~ : Bool = false,
  filterable_signal? : @ui_reactive.Signal[Bool],
  clear_filter_after_select~ : Bool = true,
  clear_filter_after_select_signal? : @ui_reactive.Signal[Bool],
  render_label? : (CascaderOption, Bool) -> @ui_dsl.Node,
  action? : () -> @ui_dsl.Node,
  on_load? : (Array[String]) -> Unit,
  disabled~ : Bool = false,
  width~ : Float = 260.0,
  test_id? : String,
  on_change~ : (Array[String]) -> Unit = fn(_) {  },
  on_change_multiple? : (Array[Array[String]]) -> Unit,
) -> @ui_dsl.Node {
  let (eff_size, eff_status, disabled) = resolve_form_control(
    size, status, disabled,
  )
  let base_tid = match test_id {
    Some(tid) => tid
    None => "cascader"
  }
  let get_cascade = fn() -> Bool {
    match cascade_signal {
      Some(s) => s.get()
      None => cascade
    }
  }
  let peek_cascade = fn() -> Bool {
    match cascade_signal {
      Some(s) => s.peek()
      None => cascade
    }
  }
  let get_strategy = fn() -> CascaderCheckStrategy {
    match check_strategy_signal {
      Some(s) => s.get()
      None => check_strategy
    }
  }
  let peek_strategy = fn() -> CascaderCheckStrategy {
    match check_strategy_signal {
      Some(s) => s.peek()
      None => check_strategy
    }
  }
  let get_show_path = fn() -> Bool {
    match show_path_signal {
      Some(s) => s.get()
      None => show_path
    }
  }
  let get_max_tag_count = fn() -> Int32? {
    match max_tag_count_signal {
      Some(s) => s.get()
      None => max_tag_count
    }
  }
  let peek_hover = fn() -> Bool {
    match expand_on_hover_signal {
      Some(s) => s.peek()
      None => expand_on_hover
    }
  }
  let get_filterable = fn() -> Bool {
    match filterable_signal {
      Some(s) => s.get()
      None => filterable
    }
  }
  let peek_clear_filter = fn() -> Bool {
    match clear_filter_after_select_signal {
      Some(s) => s.peek()
      None => clear_filter_after_select
    }
  }
  let get_options = fn() -> Array[CascaderOption] {
    match options_signal {
      Some(s) => s.get()
      None => options
    }
  }
  let peek_options = fn() -> Array[CascaderOption] {
    match options_signal {
      Some(s) => s.peek()
      None => options
    }
  }
  let multi_paths : @ui_reactive.Signal[Array[Array[String]]] = match
    selected_paths {
    Some(s) => s
    None => @ui_reactive.use_signal([])
  }
  let box_w = if width < (140.0 : Float) { (140.0 : Float) } else { width }
  let col_w : Float = 168.0
  let open = @ui_reactive.use_signal(false)
  let hovered = @ui_reactive.use_signal(false)
  let focused = @ui_reactive.use_signal(false)
  let filter_q = @ui_reactive.use_signal("")
  let active_path : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal(
    selected_path.peek().copy(),
  )
  let is_value_loading = fn(v : String) -> Bool {
    match loading_values {
      Some(lv) => lv.get().contains(v)
      None => false
    }
  }
  let toggle_multi_option = fn(opt : CascaderOption, opt_path : Array[String]) {
    let cur = multi_paths.peek()
    let eff_cas = peek_cascade()
    let eff_strat = peek_strategy()
    let targets : Array[Array[String]] = if eff_cas && !opt.children.is_empty() {
      let leaves : Array[Array[String]] = []
      fw_cascader_collect_desc_leaves(opt, opt_path.copy(), leaves)
      if eff_strat == CascaderCheckStrategy::Parent {
        [opt_path.copy()]
      } else {
        leaves
      }
    } else {
      [opt_path.copy()]
    }
    let mut all_checked = !targets.is_empty()
    for tp in targets {
      if !fw_cascader_paths_has(cur, tp) {
        all_checked = false
        break
      }
    }
    let next : Array[Array[String]] = []
    if all_checked {
      for p in cur {
        if !fw_cascader_paths_has(targets, p) {
          next.push(p)
        }
      }
    } else {
      for p in cur {
        next.push(p)
      }
      for tp in targets {
        if !fw_cascader_paths_has(next, tp) {
          next.push(tp)
        }
      }
    }
    multi_paths.set(next)
    if on_change_multiple is Some(cb) {
      cb(next)
    }
  }
  let multi_check_state = fn(
    opt : CascaderOption,
    opt_path : Array[String],
  ) -> Int32 {
    let cur = multi_paths.get()
    if !get_cascade() ||
      opt.children.is_empty() ||
      get_strategy() == CascaderCheckStrategy::Parent {
      if fw_cascader_paths_has(cur, opt_path) {
        2
      } else {
        0
      }
    } else {
      let leaves : Array[Array[String]] = []
      fw_cascader_collect_desc_leaves(opt, opt_path.copy(), leaves)
      if leaves.is_empty() {
        return 0
      }
      let mut cnt = 0
      for lp in leaves {
        if fw_cascader_paths_has(cur, lp) {
          cnt += 1
        }
      }
      if cnt == leaves.length() {
        2
      } else if cnt > 0 {
        1
      } else {
        0
      }
    }
  }

  let t0 = @ui_dsl.use_theme_peek()
  let has_selection_get = fn() -> Bool {
    if multiple {
      !multi_paths.get().is_empty()
    } else {
      !selected_path.get().is_empty()
    }
  }
  let display_text = fn() -> String {
    if multiple {
      let cur = multi_paths.get()
      if cur.is_empty() {
        placeholder
      } else {
        "\{cur.length()} selected"
      }
    } else {
      let cur = selected_path.get()
      if cur.is_empty() {
        placeholder
      } else {
        fw_cascader_format_path(get_options(), cur, separator, get_show_path())
      }
    }
  }
  let trig_content : @ui_dsl.Node = if multiple {
    let chips = @ui_dsl.for_each(
      fn() {
        let all_p = multi_paths.get()
        match get_max_tag_count() {
          Some(lim) if lim >= 0 && all_p.length() > lim => {
            let out : Array[Array[String]] = []
            for i in 0..<lim {
              out.push(all_p[i])
            }
            out
          }
          _ => all_p
        }
      },
      key=fn(p) { fw_join_strings(p, "/") },
      direction=@ui_protocol.Direction::Row,
      gap=4.0,
      cross_gap=4.0,
      flex_wrap=@ui_protocol.FlexWrap::Wrap,
      width=@ui_protocol.Size::Fill,
      fn(p) {
        let chip_lbl = @ui_dsl.text_dyn(
          fn() {
            fw_cascader_format_path(
              get_options(),
              p,
              separator,
              get_show_path(),
            )
          },
          size=11.5,
          color=t0.text_primary,
        )
        let rm_txt = @ui_dsl.text("×", size=11.5, color=t0.text_muted)
        let rm_btn = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(14.0),
            @ui_dsl.h(14.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          ]),
          children=[rm_txt],
        )
        let _ = @ui_base.headless_button(rm_btn, "Remove tag", disabled~, on_press=fn() {
          let next : Array[Array[String]] = []
          for cur_p in multi_paths.peek() {
            if !fw_cascader_paths_eq(cur_p, p) {
              next.push(cur_p)
            }
          }
          multi_paths.set(next)
          if on_change_multiple is Some(cb) {
            cb(next)
          }
        })
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.pad_xy(6.0, 2.0),
            @ui_dsl.gap(4.0),
            @ui_dsl.radius(4.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() {
              ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
            }),
          ]),
          children=[chip_lbl, rm_btn],
        )
      },
    )
    let overflow_badge = @ui_dsl.show(
      fn() {
        match get_max_tag_count() {
          Some(lim) if lim >= 0 => multi_paths.get().length() > lim
          _ => false
        }
      },
      fn() {
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.pad_xy(6.0, 2.0),
            @ui_dsl.radius(4.0),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          ]),
          children=[
            @ui_dsl.text_dyn(
              fn() {
                let lim = get_max_tag_count().unwrap_or(0)
                "+\{multi_paths.get().length() - lim}"
              },
              size=11.5,
              color=t0.text_secondary,
            ),
          ],
        )
      },
    )
    let ph_node = @ui_dsl.show(fn() { multi_paths.get().is_empty() }, fn() {
      @ui_dsl.text(placeholder, size=13.5, color=t0.text_muted)
    })
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.flex_grow(1.0),
        @ui_dsl.min_width(@ui_protocol.Size::Px(0.0)),
        @ui_dsl.gap(4.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
      ]),
      children=[ph_node, chips, overflow_badge],
    )
  } else {
    let trig_lbl = @ui_dsl.text_dyn(
      display_text,
      size=13.5,
      color=t0.text_primary,
      overflow=@ui_protocol.TextOverflow::Ellipsis,
    )
    @ui_dsl.bind_text_style(trig_lbl, fn() {
      let t = @ui_dsl.use_theme()
      let empty = selected_path.get().is_empty()
      {
        font_size: 13.5,
        weight: @ui_protocol.FontWeight::Regular,
        color: if empty {
          t.text_muted
        } else {
          t.text_primary
        },
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    @ui_dsl.row(flex_grow=1.0, min_width=@ui_protocol.Size::Px(0.0), children=[
      trig_lbl,
    ])
  }

  let clear_node = @ui_dsl.show(
    fn() { clearable && !disabled && has_selection_get() },
    fn() {
      let clr_txt = @ui_dsl.text(
        "×",
        size=13.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_dsl.use_theme_peek().text_muted,
        align=@ui_protocol.TextAlign::Center,
      )
      let clr_btn = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(18.0),
          @ui_dsl.h(18.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        ]),
        test_id="\{base_tid}-clear",
        children=[clr_txt],
      )
      let clr_hid = @ui_protocol.register_handler(fn(evt) {
        if evt
          is @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) {
          selected_path.set([])
          active_path.set([])
          on_change([])
          if multiple {
            multi_paths.set([])
            if on_change_multiple is Some(cb) {
              cb([])
            }
          }
        }
      })
      @ui_protocol.emit_bind_event(
        clr_btn.id(),
        @ui_protocol.EventKind::Click,
        clr_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(clr_hid) })
      clr_btn
    },
  )

  let chevron = @ui_dsl.text_dyn(
    fn() { if open.get() { "▴" } else { "▾" } },
    size=12.0,
    color=t0.text_muted,
    align=@ui_protocol.TextAlign::Center,
  )
  @ui_dsl.bind_text_style(chevron, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 12.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: t.text_muted,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })

  let trigger = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.cursor(
        if disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
      @ui_dsl.min_height(@ui_protocol.Size::Px(eff_size.height(t0))),
    ]),
    width=@ui_protocol.Size::Px(box_w),
    height=if multiple {
      @ui_protocol.Size::Auto
    } else {
      @ui_protocol.Size::Px(eff_size.height(t0))
    },
    padding=@ui_protocol.Edge::symmetric(
      vertical=if multiple { (4.0 : Float) } else { (0.0 : Float) },
      horizontal=12.0,
    ),
    gap=8.0,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::SpaceBetween,
    bg=t0.bg_surface,
    radius=eff_size.radius(t0),
    border_width=1.0,
    border_color=t0.border,
    opacity?=if disabled { Some((0.5 : Float)) } else { None },
    animate=fw_input_transition(),
    test_id="\{base_tid}-trigger",
    children=[
      trig_content,
      @ui_dsl.row(gap=4.0, align=@ui_protocol.Align::Center, children=[
        clear_node, chevron,
      ]),
    ],
  )
  @ui_dsl.bind_visual_style(trigger, fn() {
    let t = @ui_dsl.use_theme()
    let is_open = !disabled && open.get()
    let is_foc = !disabled && focused.get()
    let is_active = is_open || is_foc
    let is_hov = !disabled && hovered.get()
    let st = eff_status()
    let (bc, ring_c) = match st {
      Error => (t.danger, t.danger)
      Warning => (t.warning, t.warning)
      Default =>
        (
          if disabled {
            t.border
          } else if is_active {
            t.border_focus
          } else if is_hov {
            t.accent_hover
          } else {
            t.border
          },
          t.border_focus,
        )
    }
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      radius: Some(eff_size.radius(t)),
      border_width: Some((1.0 : Float)),
      border_color: Some(bc),
      shadow: Some(fw_focus_glow(ring_c, is_active)),
      opacity: Some(if disabled { (0.5 : Float) } else { (1.0 : Float) }),
      cursor: Some(
        if disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    }
  })

  let _ = @ui_reactive.use_effect(fn() {
    let is_open = open.get()
    let lbl = display_text()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if is_open {
      bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
    }
    @ui_protocol.emit_set_semantics(trigger.id(), {
      role: Some(@ui_protocol.A11yRole::ComboBox),
      label: Some(placeholder),
      value: Some(lbl),
      description: None,
      state_bits: Some(bits),
    })
  })

  if !disabled {
    let trig_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) => {
          let next_open = !open.peek()
          if next_open {
            active_path.set(selected_path.peek().copy())
            filter_q.set("")
          }
          open.set(next_open)
        }
        @ui_protocol.EventFrame::Focus(focused=is_foc) => focused.set(is_foc)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_ENTER ||
            key_code == @ui_protocol.KEY_SPACE {
            let next_open = !open.peek()
            if next_open {
              active_path.set(selected_path.peek().copy())
            }
            open.set(next_open)
          } else if key_code == @ui_protocol.KEY_ESCAPE {
            open.set(false)
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerEnter,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::PointerLeave,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::Click,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::KeyDown,
      trig_hid,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::FocusChange,
      trig_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(trig_hid) })
  }

  let wrapper = @ui_dsl.column(width=@ui_protocol.Size::Px(box_w), test_id?, children=[
    trigger,
  ])
  let trig_rect = @ui_dsl.use_node_rect(wrapper)
  let est_h : Float = 224.0

  let backdrop_layer = @ui_dsl.show(fn() { open.get() }, fn() {
    let bd = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Fixed,
      left=0.0,
      right=0.0,
      top=0.0,
      bottom=0.0,
      z_index=699,
      test_id="\{base_tid}-backdrop",
      children=[],
    )
    let bd_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          open.set(false)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_ESCAPE => open.set(false)
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(bd.id(), @ui_protocol.EventKind::Click, bd_hid)
    @ui_protocol.emit_bind_event(
      bd.id(),
      @ui_protocol.EventKind::KeyDown,
      bd_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(bd_hid) })
    bd
  })

  let popover_layer = @ui_dsl.show(
    fn() { open.get() },
    exit_transition=fw_popup_exit_transition(),
    exit_opacity=0.0,
    exit_sx=0.95,
    exit_sy=0.95,
    exit_ty=-4.0,
    fn() {
      let columns_node = @ui_dsl.for_each_reactive(
        fn() { fw_cascader_columns_for_path(get_options(), active_path.get()) },
        key=fn(col) { col.0 },
        fn(depth, col_memo) {
          let rows_node = @ui_dsl.for_each(
            fn() { col_memo.get().1 },
            key=fn(opt) { "\{depth}:\{opt.value}" },
            fn(opt) {
              let row_hov = @ui_reactive.use_signal(false)
              let has_kids = !opt.children.is_empty() || !opt.is_leaf
              let build_opt_path = fn() -> Array[String] {
                let cur = active_path.peek()
                let next_path : Array[String] = Array(capacity=depth + 1)
                for k in 0..<depth {
                  if k < cur.length() {
                    next_path.push(cur[k])
                  }
                }
                next_path.push(opt.value)
                next_path
              }
              let is_active = fn() -> Bool {
                let ap = active_path.get()
                depth < ap.length() && ap[depth] == opt.value
              }
              let is_committed_leaf = fn() -> Bool {
                if has_kids && get_strategy() == CascaderCheckStrategy::Child {
                  return false
                }
                let sp = selected_path.get()
                depth == sp.length() - 1 && sp[depth] == opt.value
              }
              let lbl_node : @ui_dsl.Node = match render_label {
                Some(rl) => rl(opt, is_active() || is_committed_leaf())
                None => {
                  let lbl = @ui_dsl.text(
                    opt.label,
                    size=13.0,
                    color=@ui_dsl.use_theme_peek().text_primary,
                    overflow=@ui_protocol.TextOverflow::Ellipsis,
                  )
                  @ui_dsl.bind_text_style(lbl, fn() {
                    let t = @ui_dsl.use_theme()
                    let act = is_active() || is_committed_leaf()
                    {
                      font_size: 13.0,
                      weight: if act {
                        @ui_protocol.FontWeight::SemiBold
                      } else {
                        @ui_protocol.FontWeight::Regular
                      },
                      color: if opt.disabled {
                        t.text_muted
                      } else if act {
                        t.accent_primary
                      } else {
                        t.text_primary
                      },
                      align: @ui_protocol.TextAlign::Left,
                      monospace: false,
                    }
                  })
                  lbl
                }
              }
              let suffix_node : @ui_dsl.Node = @ui_dsl.show(
                fn() { is_value_loading(opt.value) },
                fallback=fn() {
                  let suffix = @ui_dsl.text_dyn(
                    fn() {
                      if has_kids {
                        "›"
                      } else if !multiple && is_committed_leaf() {
                        "✓"
                      } else {
                        ""
                      }
                    },
                    size=13.0,
                    weight=@ui_protocol.FontWeight::SemiBold,
                    color=@ui_dsl.use_theme_peek().text_muted,
                  )
                  @ui_dsl.bind_text_style(suffix, fn() {
                    let t = @ui_dsl.use_theme()
                    let act = is_active() || is_committed_leaf()
                    {
                      font_size: 13.0,
                      weight: @ui_protocol.FontWeight::SemiBold,
                      color: if act {
                        t.accent_primary
                      } else {
                        t.text_muted
                      },
                      align: @ui_protocol.TextAlign::Right,
                      monospace: false,
                    }
                  })
                  suffix
                },
                fn() { spinner(size=SpinnerSize::Sm) },
              )
              let row_kids : Array[@ui_dsl.Node] = []
              if multiple {
                let st_fn = fn() -> Int32 {
                  multi_check_state(opt, build_opt_path())
                }
                let chk_glyph = @ui_dsl.text_dyn(
                  fn() {
                    match st_fn() {
                      2 => "✓"
                      1 => "−"
                      _ => ""
                    }
                  },
                  size=10.5,
                  weight=@ui_protocol.FontWeight::Bold,
                  color=@ui_dsl.use_theme_peek().text_on_accent,
                  align=@ui_protocol.TextAlign::Center,
                )
                let chk_box = @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(15.0),
                    @ui_dsl.h(15.0),
                    @ui_dsl.flex_shrink(0.0),
                    @ui_dsl.radius(3.0),
                    @ui_dsl.align(@ui_protocol.Align::Center),
                    @ui_dsl.justify(@ui_protocol.Justify::Center),
                    @ui_dsl.cursor(
                      if opt.disabled {
                        @ui_protocol.CursorIcon::NotAllowed
                      } else {
                        @ui_protocol.CursorIcon::Pointer
                      },
                    ),
                    @ui_dsl.bg_dyn(fn() {
                      let t = @ui_dsl.use_theme()
                      if st_fn() > 0 {
                        t.accent_primary
                      } else {
                        t.bg_surface
                      }
                    }),
                    @ui_dsl.border_dyn(fn() {
                      let t = @ui_dsl.use_theme()
                      (
                        (1.0 : Float),
                        if st_fn() > 0 {
                          t.accent_primary
                        } else {
                          t.border_strong
                        },
                      )
                    }),
                  ]),
                  test_id="\{base_tid}-check-\{opt.value}",
                  children=[chk_glyph],
                )
                let _ = @ui_base.headless_button(
                  chk_box,
                  "Toggle \{opt.label}",
                  disabled=opt.disabled,
                  on_press=fn() { toggle_multi_option(opt, build_opt_path()) },
                )
                row_kids.push(chk_box)
              }
              row_kids.push(
                @ui_dsl.row(
                  flex_grow=1.0,
                  min_width=@ui_protocol.Size::Px(0.0),
                  children=[lbl_node],
                ),
              )
              row_kids.push(suffix_node)
              let item_row = @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w_fill(),
                  @ui_dsl.pad_xy(10.0, 7.0),
                  @ui_dsl.gap(6.0),
                  @ui_dsl.radius(5.0),
                  @ui_dsl.align(@ui_protocol.Align::Center),
                  @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                  @ui_dsl.cursor(
                    if opt.disabled {
                      @ui_protocol.CursorIcon::NotAllowed
                    } else {
                      @ui_protocol.CursorIcon::Pointer
                    },
                  ),
                  @ui_dsl.animate(motion_color_transition()),
                  @ui_dsl.bg_dyn(fn() {
                    let t = @ui_dsl.use_theme()
                    if opt.disabled {
                      @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                    } else if is_active() || is_committed_leaf() {
                      widget_color_alpha(t.accent_primary, 0.14)
                    } else if row_hov.get() {
                      t.bg_surface_secondary
                    } else {
                      @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                    }
                  }),
                ]),
                opacity?=if opt.disabled { Some((0.5 : Float)) } else { None },
                test_id="\{base_tid}-opt-\{opt.value}",
                children=row_kids,
              )
              @ui_protocol.emit_set_semantics(item_row.id(), {
                role: Some(@ui_protocol.A11yRole::MenuItem),
                label: Some(opt.label),
                value: Some(opt.value),
                description: None,
                state_bits: Some(
                  if opt.disabled {
                    @ui_protocol.A11Y_STATE_DISABLED
                  } else {
                    @ui_protocol.A11Y_STATE_FOCUSABLE
                  },
                ),
              })
              if !opt.disabled {
                let item_hid = @ui_protocol.register_handler(fn(evt) {
                  match evt {
                    @ui_protocol.EventFrame::Pointer(
                      kind=@ui_protocol.EventKind::PointerEnter,
                      ..
                    ) => {
                      row_hov.set(true)
                      if peek_hover() && has_kids {
                        let next_path = build_opt_path()
                        active_path.set(next_path.copy())
                        if opt.children.is_empty() && !opt.is_leaf {
                          if on_load is Some(loader) {
                            loader(next_path)
                          }
                        }
                      }
                    }
                    @ui_protocol.EventFrame::Pointer(
                      kind=@ui_protocol.EventKind::PointerLeave,
                      ..
                    ) => row_hov.set(false)
                    @ui_protocol.EventFrame::Pointer(
                      kind=@ui_protocol.EventKind::Click,
                      ..
                    ) => {
                      let next_path = build_opt_path()
                      active_path.set(next_path.copy())
                      if has_kids {
                        if on_load is Some(loader) {
                          loader(next_path.copy())
                        }
                        if !multiple &&
                          peek_strategy() == CascaderCheckStrategy::All &&
                          !opt.children.is_empty() {
                          selected_path.set(next_path.copy())
                          on_change(next_path)
                        }
                      } else if multiple {
                        toggle_multi_option(opt, next_path)
                      } else {
                        selected_path.set(next_path.copy())
                        on_change(next_path)
                        open.set(false)
                      }
                    }
                    _ => ()
                  }
                })
                @ui_protocol.emit_bind_event(
                  item_row.id(),
                  @ui_protocol.EventKind::PointerEnter,
                  item_hid,
                )
                @ui_protocol.emit_bind_event(
                  item_row.id(),
                  @ui_protocol.EventKind::PointerLeave,
                  item_hid,
                )
                @ui_protocol.emit_bind_event(
                  item_row.id(),
                  @ui_protocol.EventKind::Click,
                  item_hid,
                )
                @ui_reactive.on_cleanup(fn() {
                  @ui_protocol.unregister_handler(item_hid)
                })
              }
              item_row
            },
            gap=2.0,
          )
          let col_scroll = @ui_dsl.scroll_container(
            width=@ui_protocol.Size::Px(col_w),
            height=@ui_protocol.Size::Px(212.0),
            children=[
              @ui_dsl.column(
                width=@ui_protocol.Size::Fill,
                padding=@ui_protocol.Edge::all(4.0),
                children=[rows_node],
              ),
            ],
          )
          let col_children : Array[@ui_dsl.Node] = []
          if depth > 0 {
            col_children.push(
              @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w(1.0),
                  @ui_dsl.h(212.0),
                  @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
                ]),
              ),
            )
          }
          col_children.push(col_scroll)
          @ui_dsl.row(test_id="\{base_tid}-col-\{depth}", children=col_children)
        },
        direction=@ui_protocol.Direction::Row,
        gap=0.0,
      )

      let panel_kids : Array[@ui_dsl.Node] = []
      let filter_input_bar = @ui_dsl.show(get_filterable, fn() {
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          padding=@ui_protocol.Edge::all(6.0),
          children=[
            text_input(
              filter_q,
              placeholder="Filter...",
              size=InputSize::Small,
              width=@ui_protocol.Size::Fill,
              test_id="\{base_tid}-filter",
            ),
          ],
        )
      })
      panel_kids.push(filter_input_bar)
      if filterable || filterable_signal is Some(_) {
        let leaf_paths : Array[(Array[String], String)] = []
        fn collect_leaves(
          opts : Array[CascaderOption],
          val_prefix : Array[String],
          lbl_prefix : Array[String],
        ) {
          for o in opts {
            if o.disabled {
              continue
            }
            let next_v = val_prefix.copy()
            next_v.push(o.value)
            let next_l = lbl_prefix.copy()
            next_l.push(o.label)
            if o.children.is_empty() {
              leaf_paths.push((next_v, fw_join_strings(next_l, separator)))
            } else {
              collect_leaves(o.children, next_v, next_l)
            }
          }
        }
        collect_leaves(peek_options(), [], [])
        let filtered_view = @ui_dsl.show(
          fn() { get_filterable() && !filter_q.get().trim().is_empty() },
          fallback=fn() { columns_node },
          fn() {
            let match_list = @ui_dsl.for_each(
              fn() {
                let q = fw_to_lower_ascii(filter_q.get().trim().to_owned())
                let out : Array[(Array[String], String)] = []
                for lp in leaf_paths {
                  if fw_to_lower_ascii(lp.1).contains(q) {
                    out.push(lp)
                  }
                }
                out
              },
              key=fn(lp) { lp.1 },
              fn(lp) {
                let (path_vals, path_lbl) = lp
                let f_hov = @ui_reactive.use_signal(false)
                let f_txt = @ui_dsl.text(
                  path_lbl,
                  size=13.0,
                  color=@ui_dsl.use_theme_peek().text_primary,
                  overflow=@ui_protocol.TextOverflow::Ellipsis,
                )
                @ui_dsl.bind_text_style(f_txt, fn() {
                  let t = @ui_dsl.use_theme()
                  {
                    font_size: 13.0,
                    weight: @ui_protocol.FontWeight::Regular,
                    color: t.text_primary,
                    align: @ui_protocol.TextAlign::Left,
                    monospace: false,
                  }
                })
                let f_row = @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w_fill(),
                    @ui_dsl.pad_xy(10.0, 6.0),
                    @ui_dsl.radius(5.0),
                    @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
                    @ui_dsl.bg_dyn(fn() {
                      if f_hov.get() {
                        @ui_dsl.use_theme().bg_surface_secondary
                      } else {
                        @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                      }
                    }),
                  ]),
                  children=[f_txt],
                )
                let f_hid = @ui_protocol.register_handler(fn(ev) {
                  match ev {
                    @ui_protocol.EventFrame::Pointer(
                      kind=@ui_protocol.EventKind::PointerEnter,
                      ..
                    ) => f_hov.set(true)
                    @ui_protocol.EventFrame::Pointer(
                      kind=@ui_protocol.EventKind::PointerLeave,
                      ..
                    ) => f_hov.set(false)
                    @ui_protocol.EventFrame::Pointer(
                      kind=@ui_protocol.EventKind::Click,
                      ..
                    ) =>
                      if multiple {
                        let cur = multi_paths.peek()
                        let next : Array[Array[String]] = []
                        let mut existed = false
                        for p in cur {
                          if fw_cascader_paths_eq(p, path_vals) {
                            existed = true
                          } else {
                            next.push(p)
                          }
                        }
                        if !existed {
                          next.push(path_vals.copy())
                        }
                        multi_paths.set(next)
                        if on_change_multiple is Some(cb) {
                          cb(next)
                        }
                        if peek_clear_filter() {
                          filter_q.set("")
                        }
                      } else {
                        selected_path.set(path_vals.copy())
                        active_path.set(path_vals.copy())
                        on_change(path_vals.copy())
                        if peek_clear_filter() {
                          filter_q.set("")
                        }
                        open.set(false)
                      }
                    _ => ()
                  }
                })
                @ui_protocol.emit_bind_event(
                  f_row.id(),
                  @ui_protocol.EventKind::PointerEnter,
                  f_hid,
                )
                @ui_protocol.emit_bind_event(
                  f_row.id(),
                  @ui_protocol.EventKind::PointerLeave,
                  f_hid,
                )
                @ui_protocol.emit_bind_event(
                  f_row.id(),
                  @ui_protocol.EventKind::Click,
                  f_hid,
                )
                @ui_reactive.on_cleanup(fn() {
                  @ui_protocol.unregister_handler(f_hid)
                })
                f_row
              },
              gap=2.0,
            )
            @ui_dsl.scroll_container(
              width=@ui_protocol.Size::Px(box_w),
              height=@ui_protocol.Size::Px(192.0),
              children=[
                @ui_dsl.column(
                  width=@ui_protocol.Size::Fill,
                  padding=@ui_protocol.Edge::all(4.0),
                  children=[match_list],
                ),
              ],
            )
          },
        )
        panel_kids.push(filtered_view)
      } else {
        panel_kids.push(columns_node)
      }
      if action is Some(render_action) {
        panel_kids.push(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad_xy(10.0, 8.0),
              @ui_dsl.border_dyn(fn() {
                ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
              }),
            ]),
            test_id="\{base_tid}-action",
            children=[render_action()],
          ),
        )
      }

      let panel = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        top=0.0,
        z_index=700,
        style=@ui_dsl.Style::of([
          @ui_dsl.radius(8.0),
          @ui_dsl.clip_overflow(),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(fw_popup_shadow()),
        ]),
        test_id="\{base_tid}-menu",
        children=panel_kids,
      )
      @ui_protocol.emit_set_semantics(panel.id(), {
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::Menu),
        label: Some(placeholder),
      })
      let esc_hid = @ui_protocol.register_handler(fn(evt) {
        if evt
          is @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) &&
          key_code == @ui_protocol.KEY_ESCAPE {
          open.set(false)
        }
      })
      @ui_protocol.emit_bind_event(
        panel.id(),
        @ui_protocol.EventKind::Click,
        esc_hid,
      )
      @ui_protocol.emit_bind_event(
        panel.id(),
        @ui_protocol.EventKind::KeyDown,
        esc_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(esc_hid) })

      @ui_dsl.bind_layout_style(panel, fn() {
        let num_cols = fw_cascader_columns_for_path(options, active_path.get()).length()
        let panel_w = Float::from_int(num_cols) * col_w + (4.0 : Float)
        let (lx, ty) = fw_clamp_popup_pos(trig_rect.get(), panel_w, est_h)
        { ..@ui_protocol.LayoutStyle::empty(), left: Some(lx), top: Some(ty), }
      })
      @ui_dsl.animate_enter(
        panel,
        from_opacity=0.0,
        from_ty=-4.0,
        transition=motion_fade_in_scale_up(),
      )
      panel
    },
  )

  @ui_dsl.column(gap=0.0, children=[wrapper, backdrop_layer, popover_layer])
}

///|
// ============================================================================
// 7A. Image Preview, Gallery & Thumbnails (`n-image`, `n-image-group`,
//     `n-image-preview`, z_index=750, GPU SetTransform)
// ============================================================================

///|
/// Item descriptor for Naive UI-inspired `image_preview_gallery`,
/// `previewable_image`, and `image_group`.
pub(all) struct ImagePreviewItem {
  title : String
  src_label : String
  width : Float
  height : Float
  rgba : Bytes?
  img_w : Int32
  img_h : Int32
  content : (() -> @ui_dsl.Node)?
}

///|
/// Construct an `ImagePreviewItem` with sensible Naive UI defaults.
pub fn ImagePreviewItem::new(
  title~ : String = "",
  src_label~ : String = "",
  width~ : Float = 560.0,
  height~ : Float = 380.0,
  rgba? : Bytes,
  img_w~ : Int32 = 0,
  img_h~ : Int32 = 0,
  content? : () -> @ui_dsl.Node,
) -> ImagePreviewItem {
  { title, src_label, width, height, rgba, img_w, img_h, content, }
}

///|
/// Fast pure-MoonBit sine approximation (period 2π, max error < 0.002) for
/// procedural demo artwork generation with zero extra package dependencies.
fn fw_fast_sin(x : Double) -> Double {
  let pi = 3.141592653589793
  let two_pi = 6.283185307179586
  let mut t = x - (x / two_pi).floor() * two_pi
  if t > pi {
    t = t - two_pi
  }
  let y = 1.2732395447351628 * t - 0.4052847345693511 * t * fw_abs_d(t)
  0.225 * (y * fw_abs_d(y) - y) + y
}

///|
fn fw_mix_d(a : Double, b : Double, t : Double) -> Double {
  a + (b - a) * fw_clamp_d(t, 0.0, 1.0)
}

///|
fn fw_put_rgb(
  buf : FixedArray[Byte],
  off : Int32,
  r : Double,
  g : Double,
  b : Double,
) -> Unit {
  buf[off] = fw_clamp_i((r + 0.5).to_int(), 0, 255).to_byte()
  buf[off + 1] = fw_clamp_i((g + 0.5).to_int(), 0, 255).to_byte()
  buf[off + 2] = fw_clamp_i((b + 0.5).to_int(), 0, 255).to_byte()
  buf[off + 3] = b'\xFF'
}

///|
/// Generate a crisp pure-MoonBit procedural RGBA8 demo artwork for image
/// previews and galleries without external assets or network I/O.
///
/// Presets (mod 4):
/// - `0`: Emerald Mountain Sunset
/// - `1`: Cyberpunk Neon Grid City
/// - `2`: Nordic Minimalist Ocean & Sun
/// - `3`: Kaguya Studio Prism Waves
pub fn demo_image_rgba(
  preset : Int32,
  width~ : Int32 = 320,
  height~ : Int32 = 220,
) -> Bytes {
  let w = if width < 1 { 1 } else { width }
  let h = if height < 1 { 1 } else { height }
  let p = (preset % 4 + 4) % 4
  let buf = FixedArray::make(w * h * 4, b'\x00')
  let inv_w = 1.0 / w.to_double()
  let inv_h = 1.0 / h.to_double()
  let aspect = w.to_double() / h.to_double()

  let mut y = 0
  while y < h {
    let ny = (y.to_double() + 0.5) * inv_h
    let mut x = 0
    while x < w {
      let nx = (x.to_double() + 0.5) * inv_w
      let off = (y * w + x) * 4
      if p == 0 {
        // Preset 0: Emerald Mountain Sunset
        let mut r = 0.0
        let mut g = 0.0
        let mut b = 0.0
        if ny < 0.72 {
          // Twilight sky gradient: midnight teal -> dusk violet -> warm amber horizon
          let t1 = fw_clamp_d(ny / 0.42, 0.0, 1.0)
          let t2 = fw_clamp_d((ny - 0.36) / 0.36, 0.0, 1.0)
          r = fw_mix_d(fw_mix_d(11.0, 74.0, t1), 248.0, t2)
          g = fw_mix_d(fw_mix_d(31.0, 48.0, t1), 156.0, t2)
          b = fw_mix_d(fw_mix_d(52.0, 102.0, t1), 98.0, t2)
          // Glowing sun disc + warm halo at (0.68, 0.36)
          let dx = (nx - 0.68) * aspect
          let dy = ny - 0.36
          let dist = (dx * dx + dy * dy).sqrt()
          if dist < 0.135 {
            let core = fw_clamp_d(1.0 - dist / 0.135, 0.0, 1.0)
            r = fw_mix_d(r, 255.0, fw_clamp_d(core * 2.2, 0.0, 1.0))
            g = fw_mix_d(g, 244.0, fw_clamp_d(core * 2.0, 0.0, 1.0))
            b = fw_mix_d(b, 198.0, fw_clamp_d(core * 1.8, 0.0, 1.0))
          } else if dist < 0.45 {
            let halo = 1.0 - (dist - 0.135) / 0.315
            let h2 = halo * halo * 0.55
            r = fw_mix_d(r, 255.0, h2)
            g = fw_mix_d(g, 196.0, h2 * 0.8)
            b = fw_mix_d(b, 120.0, h2 * 0.5)
          }
          // 3 layered mountain silhouettes
          let ridge1 = 0.53 +
            0.09 * fw_fast_sin(nx * 6.5 + 0.6) +
            0.04 * fw_fast_sin(nx * 14.0)
          let ridge2 = 0.60 +
            0.08 * fw_fast_sin(nx * 5.2 + 2.3) +
            0.035 * fw_fast_sin(nx * 11.5 + 1.0)
          let ridge3 = 0.67 +
            0.06 * fw_fast_sin(nx * 7.8 + 4.1) +
            0.025 * fw_fast_sin(nx * 16.0)
          if ny > ridge1 {
            r = 30.0
            g = 58.0
            b = 92.0
          }
          if ny > ridge2 {
            r = 16.0
            g = 82.0
            b = 64.0
          }
          if ny > ridge3 {
            r = 8.0
            g = 42.0
            b = 34.0
          }
        } else {
          // Calm lake reflection with shimmering golden sun trail
          let lt = (ny - 0.72) / 0.28
          let wave = 0.5 + 0.5 * fw_fast_sin(ny * 130.0 + nx * 18.0)
          r = fw_mix_d(28.0, 9.0, lt)
          g = fw_mix_d(66.0, 32.0, lt)
          b = fw_mix_d(72.0, 44.0, lt)
          let sun_dx = fw_abs_d(nx - 0.68)
          let spread = 0.04 + lt * 0.14
          if sun_dx < spread {
            let shimmer = (1.0 - sun_dx / spread) * (0.45 + 0.55 * wave)
            r = fw_mix_d(r, 255.0, shimmer * 0.85)
            g = fw_mix_d(g, 208.0, shimmer * 0.72)
            b = fw_mix_d(b, 128.0, shimmer * 0.45)
          }
        }
        fw_put_rgb(buf, off, r, g, b)
      } else if p == 1 {
        // Preset 1: Cyberpunk Neon Grid City
        let mut r = 0.0
        let mut g = 0.0
        let mut b = 0.0
        if ny < 0.62 {
          // Deep indigo-magenta synthwave night sky
          let st = ny / 0.62
          r = fw_mix_d(12.0, 56.0, st * st)
          g = fw_mix_d(8.0, 18.0, st)
          b = fw_mix_d(34.0, 98.0, st)
          // Retro striped neon sun at (0.5, 0.42)
          let dx = (nx - 0.5) * aspect
          let dy = ny - 0.42
          let dist = (dx * dx + dy * dy).sqrt()
          if dist < 0.22 {
            let stripe_gap = ny > 0.40 && (y % 7 == 0 || y % 7 == 1)
            if !stripe_gap {
              let sy = fw_clamp_d((ny - 0.20) / 0.44, 0.0, 1.0)
              r = 255.0
              g = fw_mix_d(214.0, 42.0, sy)
              b = fw_mix_d(68.0, 148.0, sy)
            }
          } else if dist < 0.42 {
            let glow = 1.0 - (dist - 0.22) / 0.20
            let g2 = glow * glow * 0.45
            r = fw_mix_d(r, 255.0, g2)
            g = fw_mix_d(g, 46.0, g2 * 0.7)
            b = fw_mix_d(b, 152.0, g2)
          }
          // Silhouette skyline buildings with lit cyan/amber windows
          let col_idx = (nx * 16.0).to_int()
          let bh_seed = (col_idx * 37 + 13) % 11
          let b_top = 0.40 + bh_seed.to_double() * 0.018
          if ny > b_top {
            r = 12.0
            g = 11.0
            b = 26.0
            let cell_x = x % 9
            let cell_y = y % 11
            if cell_x >= 2 &&
              cell_x <= 5 &&
              cell_y >= 2 &&
              cell_y <= 6 &&
              (col_idx * 7 + y / 11 * 13 + x / 9 * 5) % 5 != 0 {
              if (col_idx + y / 11) % 3 == 0 {
                r = 56.0
                g = 232.0
                b = 255.0
              } else {
                r = 255.0
                g = 186.0
                b = 73.0
              }
            }
          }
        } else {
          // Perspective neon grid floor
          let gt = (ny - 0.62) / 0.38
          let z = 1.0 / (gt + 0.08)
          let gx = (nx - 0.5) * z * 1.4
          let frac_x = fw_abs_d(gx - (gx + 0.5).floor())
          let frac_z = fw_abs_d(z * 0.55 - (z * 0.55 + 0.5).floor())
          let line_x = frac_x < 0.045 + gt * 0.03
          let line_z = frac_z < 0.055
          r = fw_mix_d(26.0, 8.0, gt)
          g = fw_mix_d(12.0, 6.0, gt)
          b = fw_mix_d(58.0, 22.0, gt)
          if line_x || line_z {
            let fade = fw_clamp_d(0.35 + gt * 0.65, 0.0, 1.0)
            r = fw_mix_d(r, 244.0, fade * 0.72)
            g = fw_mix_d(g, 72.0, fade * 0.55)
            b = fw_mix_d(b, 212.0, fade)
          }
          // Horizon neon cyan rim
          if gt < 0.035 {
            r = 92.0
            g = 242.0
            b = 255.0
          }
        }
        fw_put_rgb(buf, off, r, g, b)
      } else if p == 2 {
        // Preset 2: Nordic Minimalist Ocean & Sun
        let mut r = 0.0
        let mut g = 0.0
        let mut b = 0.0
        if ny < 0.56 {
          // Crisp pastel sky -> warm peach horizon
          let st = ny / 0.56
          r = fw_mix_d(214.0, 252.0, st)
          g = fw_mix_d(232.0, 228.0, st)
          b = fw_mix_d(246.0, 210.0, st)
          // Vermilion-coral geometric sun disc at (0.34, 0.41)
          let dx = (nx - 0.34) * aspect
          let dy = ny - 0.41
          let dist = (dx * dx + dy * dy).sqrt()
          if dist < 0.145 {
            let edge = fw_clamp_d((0.145 - dist) * 90.0, 0.0, 1.0)
            r = fw_mix_d(r, 240.0, edge)
            g = fw_mix_d(g, 100.0, edge)
            b = fw_mix_d(b, 73.0, edge)
          }
          // Distant misty Nordic coastal hill
          let hill = 0.51 +
            0.045 * fw_fast_sin(nx * 4.4 - 0.7) +
            0.02 * fw_fast_sin(nx * 9.0 + 1.4)
          if ny > hill {
            r = 108.0
            g = 142.0
            b = 164.0
          }
        } else {
          // Layered Scandinavian slate-teal ocean waves
          let ot = (ny - 0.56) / 0.44
          let w1 = 0.65 + 0.025 * fw_fast_sin(nx * 10.0 + 0.8)
          let w2 = 0.78 + 0.03 * fw_fast_sin(nx * 8.0 + 2.6)
          if ny < w1 {
            r = 35.0
            g = 94.0
            b = 122.0
          } else if ny < w2 {
            r = 24.0
            g = 68.0
            b = 92.0
          } else {
            r = 14.0
            g = 44.0
            b = 62.0
          }
          // Soft sun reflection on water
          let sdx = fw_abs_d(nx - 0.34)
          let sband = 0.05 + ot * 0.10
          if sdx < sband {
            let ripple = 0.5 + 0.5 * fw_fast_sin(ny * 95.0 + nx * 12.0)
            let amt = (1.0 - sdx / sband) * ripple * 0.55
            r = fw_mix_d(r, 248.0, amt)
            g = fw_mix_d(g, 152.0, amt)
            b = fw_mix_d(b, 120.0, amt)
          }
        }
        fw_put_rgb(buf, off, r, g, b)
      } else {
        // Preset 3: Kaguya Studio Prism Waves
        let mut r = fw_mix_d(10.0, 17.0, ny)
        let mut g = fw_mix_d(16.0, 26.0, ny)
        let mut b = fw_mix_d(30.0, 44.0, ny)
        // Flowing emerald, mint, cyan, and indigo silk ribbons
        let wave1 = 0.34 + 0.11 * fw_fast_sin(nx * 5.4 + 0.4)
        let wave2 = 0.50 + 0.12 * fw_fast_sin(nx * 4.6 + 1.8)
        let wave3 = 0.66 + 0.10 * fw_fast_sin(nx * 6.0 + 3.1)
        let d1 = fw_abs_d(ny - wave1)
        let d2 = fw_abs_d(ny - wave2)
        let d3 = fw_abs_d(ny - wave3)
        if d1 < 0.12 {
          let k = 1.0 - d1 / 0.12
          let k2 = k * k
          r = fw_mix_d(r, 24.0, k2 * 0.9)
          g = fw_mix_d(g, 160.0, k2 * 0.9)
          b = fw_mix_d(b, 88.0, k2 * 0.9)
        }
        if d2 < 0.13 {
          let k = 1.0 - d2 / 0.13
          let k2 = k * k
          r = fw_mix_d(r, 56.0, k2 * 0.85)
          g = fw_mix_d(g, 189.0, k2 * 0.85)
          b = fw_mix_d(b, 248.0, k2 * 0.85)
        }
        if d3 < 0.12 {
          let k = 1.0 - d3 / 0.12
          let k2 = k * k
          r = fw_mix_d(r, 129.0, k2 * 0.85)
          g = fw_mix_d(g, 140.0, k2 * 0.85)
          b = fw_mix_d(b, 248.0, k2 * 0.85)
        }
        // Luminous center prism diamond
        let pd = fw_abs_d((nx - 0.5) * aspect) + fw_abs_d(ny - 0.5)
        if pd < 0.24 {
          let rim = fw_abs_d(pd - 0.21)
          if rim < 0.014 {
            r = 226.0
            g = 252.0
            b = 240.0
          } else {
            let glow = (1.0 - pd / 0.24) * 0.35
            r = fw_mix_d(r, 99.0, glow)
            g = fw_mix_d(g, 226.0, glow)
            b = fw_mix_d(b, 183.0, glow)
          }
        }
        fw_put_rgb(buf, off, r, g, b)
      }
      x = x + 1
    }
    y = y + 1
  }
  Bytes::from_array(buf)
}

///|
fn fw_render_preview_item_node(
  item : ImagePreviewItem,
  target_w : Float,
  target_h : Float,
  radius : Float,
  fallback_preset : Int32,
) -> @ui_dsl.Node {
  match item.rgba {
    Some(bytes) if item.img_w > 0 && item.img_h > 0 =>
      @ui_dsl.image_rgba(
        bytes,
        img_width=item.img_w,
        img_height=item.img_h,
        width=@ui_protocol.Size::Px(target_w),
        height=@ui_protocol.Size::Px(target_h),
        radius~,
      )
    _ =>
      match item.content {
        Some(render_fn) => render_fn()
        None => {
          let fallback = demo_image_rgba(fallback_preset, width=320, height=220)
          @ui_dsl.image_rgba(
            fallback,
            img_width=320,
            img_height=220,
            width=@ui_protocol.Size::Px(target_w),
            height=@ui_protocol.Size::Px(target_h),
            radius~,
          )
        }
      }
  }
}

///|
fn fw_image_preview_lightbox(
  open : @ui_reactive.Signal[Bool],
  base_tid : String,
  zoom_step : Float,
  show_toolbar_tooltip : Bool,
  has_nav : Bool,
  rotate_cw_tid : String,
  dialog_label : String,
  dialog_value : String?,
  title_fn : () -> String,
  src_label_fn : () -> String,
  counter_fn : () -> String,
  stage_size_fn : () -> (Float, Float),
  stage_content_fn : () -> @ui_dsl.Node,
  on_prev_action : () -> Unit,
  on_next_action : () -> Unit,
  on_download_action : () -> Unit,
  on_close : () -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let eff_step = if zoom_step <= (0.01 : Float) {
    (0.25 : Float)
  } else {
    zoom_step
  }
  let scale = @ui_reactive.use_signal((1.0 : Float))
  let rotation_deg = @ui_reactive.use_signal(0)
  let pan_x = @ui_reactive.use_signal((0.0 : Float))
  let pan_y = @ui_reactive.use_signal((0.0 : Float))
  let dragging = @ui_reactive.use_signal(false)
  let tooltip_text = @ui_reactive.use_signal("")

  let drag_start_x : Ref[Float] = Ref(0.0)
  let drag_start_y : Ref[Float] = Ref(0.0)
  let pan_start_x : Ref[Float] = Ref(0.0)
  let pan_start_y : Ref[Float] = Ref(0.0)
  let drag_moved : Ref[Bool] = Ref(false)

  let reset_transform = fn() {
    scale.set(1.0)
    rotation_deg.set(0)
    pan_x.set(0.0)
    pan_y.set(0.0)
  }
  let close_now = fn() {
    dragging.set(false)
    tooltip_text.set("")
    open.set(false)
    on_close()
  }
  let zoom_in = fn() {
    scale.set(fw_clamp_f(scale.peek() + eff_step, 0.25, 4.0))
  }
  let zoom_out = fn() {
    scale.set(fw_clamp_f(scale.peek() - eff_step, 0.25, 4.0))
  }
  let rotate_left = fn() { rotation_deg.set(rotation_deg.peek() - 90) }
  let rotate_right = fn() { rotation_deg.set(rotation_deg.peek() + 90) }
  let do_prev = fn() {
    reset_transform()
    on_prev_action()
  }
  let do_next = fn() {
    reset_transform()
    on_next_action()
  }

  let _ = @ui_reactive.use_watch(fn() { open.get() }, fn(is_open, _prev) {
    if is_open {
      reset_transform()
      dragging.set(false)
      tooltip_text.set("")
    }
  })

  @ui_dsl.show(
    fn() { open.get() },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=150.0,
      easing=@ui_protocol.Easing::EaseIn,
    ),
    exit_opacity=0.0,
    exit_sx=0.92,
    exit_sy=0.92,
    fn() {
      let pill_bg = @ui_protocol.Color::rgba(0, 0, 0, 0.55)
      let pill_border = @ui_protocol.Color::rgba(255, 255, 255, 0.12)
      let fg_white = @ui_protocol.Color::rgba(255, 255, 255, 0.92)
      let fg_muted = @ui_protocol.Color::rgba(255, 255, 255, 0.68)

      // Subtle centered top caption pill (only visible when title or src_label is non-empty)
      let caption_bar = @ui_dsl.show(
        fn() { !title_fn().is_empty() || !src_label_fn().is_empty() },
        fn() {
          let title_txt = @ui_dsl.text_dyn(
            title_fn,
            size=13.0,
            weight=@ui_protocol.FontWeight::Medium,
            color=fg_white,
          )
          let src_txt = @ui_dsl.show(fn() { !src_label_fn().is_empty() }, fn() {
            @ui_dsl.text_dyn(src_label_fn, size=12.0, color=fg_muted)
          })
          let cap_pill = @ui_dsl.row(
            padding=@ui_protocol.Edge::symmetric(vertical=6.0, horizontal=14.0),
            gap=8.0,
            align=@ui_protocol.Align::Center,
            bg=pill_bg,
            radius=999.0,
            border_width=1.0,
            border_color=pill_border,
            children=[title_txt, src_txt],
          )
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.position(@ui_protocol.PositionMode::Fixed),
              @ui_dsl.top(20.0),
              @ui_dsl.left(0.0),
              @ui_dsl.right(0.0),
              @ui_dsl.z_index(752),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.pointer_events_none(),
            ]),
            children=[cap_pill],
          )
        },
      )

      let (init_w, init_h) = @ui_reactive.untracked(stage_size_fn)
      let stage = @ui_dsl.column(
        width=@ui_protocol.Size::Px(init_w),
        height=@ui_protocol.Size::Px(init_h),
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        radius=6.0,
        shadow=@ui_protocol.BoxShadow::new(
          offset_y=16.0,
          blur=36.0,
          color=@ui_protocol.Color::rgba(0, 0, 0, 0.45),
        ),
        animate=@ui_protocol.Transition::spring_duration(
          duration_s=0.22,
          bounce=0.05,
        ),
        test_id="\{base_tid}-stage",
        children=[stage_content_fn()],
      )
      @ui_dsl.bind_layout_style(stage, fn() {
        let (sw, sh) = stage_size_fn()
        {
          ..@ui_protocol.LayoutStyle::empty(),
          width: Some(@ui_protocol.Size::Px(sw)),
          height: Some(@ui_protocol.Size::Px(sh)),
        }
      })
      @ui_dsl.bind_visual_style(stage, fn() {
        {
          ..@ui_protocol.VisualStyle::empty(),
          radius: Some((6.0 : Float)),
          cursor: Some(
            if dragging.get() {
              @ui_protocol.CursorIcon::Grabbing
            } else {
              @ui_protocol.CursorIcon::Grab
            },
          ),
        }
      })
      @ui_dsl.bind_transform(stage, fn() {
        let s = scale.get()
        let rad = Float::from_double(
          rotation_deg.get().to_double() * 3.141592653589793 / 180.0,
        )
        { tx: pan_x.get(), ty: pan_y.get(), sx: s, sy: s, rotation: rad, }
      })
      @ui_protocol.emit_set_semantics(stage.id(), {
        role: Some(@ui_protocol.A11yRole::Group),
        label: None,
        value: None,
        description: None,
        state_bits: Some(@ui_protocol.A11Y_STATE_NONE),
      })
      // Drag-to-pan, scroll-to-zoom, and swallow clicks inside stage
      let stage_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerDown,
            x~,
            y~,
            button~,
            ..
          ) if button == b'\x00' => {
            dragging.set(true)
            drag_moved.val = false
            drag_start_x.val = x
            drag_start_y.val = y
            pan_start_x.val = pan_x.peek()
            pan_start_y.val = pan_y.peek()
          }
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerMove,
            x~,
            y~,
            ..
          ) =>
            if dragging.peek() {
              let dx = x - drag_start_x.val
              let dy = y - drag_start_y.val
              if dx * dx + dy * dy > (16.0 : Float) {
                drag_moved.val = true
              }
              pan_x.set(pan_start_x.val + dx)
              pan_y.set(pan_start_y.val + dy)
            }
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerUp,
            ..
          ) => dragging.set(false)
          @ui_protocol.EventFrame::Scroll(dy~, ..) =>
            if dy < (0.0 : Float) {
              zoom_in()
            } else if dy > (0.0 : Float) {
              zoom_out()
            }
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        stage.id(),
        @ui_protocol.EventKind::Click,
        stage_hid,
      )
      @ui_protocol.emit_bind_event(
        stage.id(),
        @ui_protocol.EventKind::PointerDown,
        stage_hid,
      )
      @ui_protocol.emit_bind_event(
        stage.id(),
        @ui_protocol.EventKind::PointerMove,
        stage_hid,
      )
      @ui_protocol.emit_bind_event(
        stage.id(),
        @ui_protocol.EventKind::PointerUp,
        stage_hid,
      )
      @ui_protocol.emit_bind_event(
        stage.id(),
        @ui_protocol.EventKind::Scroll,
        stage_hid,
      )
      @ui_reactive.on_cleanup(fn() {
        @ui_protocol.unregister_handler(stage_hid)
      })

      let make_tool_btn = fn(
        label : String,
        tip_label : String,
        tid : String,
        on_press : () -> Unit,
      ) -> @ui_dsl.Node {
        let btn_hov = @ui_reactive.use_signal(false)
        let txt = @ui_dsl.text(
          label,
          size=15.0,
          weight=@ui_protocol.FontWeight::Medium,
          color=fg_white,
          align=@ui_protocol.TextAlign::Center,
        )
        let btn = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.min_width(@ui_protocol.Size::Px(32.0)),
            @ui_dsl.h(32.0),
            @ui_dsl.pad_xy(8.0, 0.0),
            @ui_dsl.radius(999.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
            @ui_dsl.animate(motion_color_transition()),
            @ui_dsl.bg_dyn(fn() {
              if btn_hov.get() {
                @ui_protocol.Color::rgba(255, 255, 255, 0.16)
              } else {
                @ui_protocol.Color::rgba(0, 0, 0, 0.0)
              }
            }),
          ]),
          test_id=tid,
          children=[txt],
        )
        let h_hid = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => {
              btn_hov.set(true)
              if show_toolbar_tooltip {
                tooltip_text.set(tip_label)
              }
            }
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => {
              btn_hov.set(false)
              if show_toolbar_tooltip && tooltip_text.peek() == tip_label {
                tooltip_text.set("")
              }
            }
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          btn.id(),
          @ui_protocol.EventKind::PointerEnter,
          h_hid,
        )
        @ui_protocol.emit_bind_event(
          btn.id(),
          @ui_protocol.EventKind::PointerLeave,
          h_hid,
        )
        @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(h_hid) })
        @ui_base.headless_button(btn, tip_label, on_press~)
      }

      // Build exact Naive UI floating bottom capsule toolbar buttons
      let toolbar_items : Array[@ui_dsl.Node] = []
      if has_nav {
        toolbar_items.push(
          make_tool_btn("←", "上一张", "\{base_tid}-prev", do_prev),
        )
        toolbar_items.push(
          make_tool_btn("→", "下一张", "\{base_tid}-next", do_next),
        )
        let counter_txt = @ui_dsl.text_dyn(
          counter_fn,
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          color=fg_muted,
          align=@ui_protocol.TextAlign::Center,
          test_id="\{base_tid}-counter",
        )
        toolbar_items.push(
          @ui_dsl.row(
            padding=@ui_protocol.Edge::symmetric(vertical=0.0, horizontal=4.0),
            align=@ui_protocol.Align::Center,
            justify=@ui_protocol.Justify::Center,
            children=[counter_txt],
          ),
        )
        toolbar_items.push(
          @ui_dsl.row(
            width=@ui_protocol.Size::Px(1.0),
            height=@ui_protocol.Size::Px(16.0),
            bg=@ui_protocol.Color::rgba(255, 255, 255, 0.16),
            children=[],
          ),
        )
      }
      toolbar_items.push(
        make_tool_btn(
          "↺",
          "向左旋转",
          "\{base_tid}-rotate-left",
          rotate_left,
        ),
      )
      toolbar_items.push(
        make_tool_btn("↻", "向右旋转", rotate_cw_tid, rotate_right),
      )
      toolbar_items.push(
        make_tool_btn(
          "1:1",
          "缩放到原始大小",
          "\{base_tid}-reset",
          reset_transform,
        ),
      )
      toolbar_items.push(
        make_tool_btn("−", "缩小", "\{base_tid}-zoom-out", zoom_out),
      )
      let zoom_readout = @ui_dsl.text_dyn(
        fn() {
          let pct = (scale.get() * (100.0 : Float) + (0.5 : Float)).to_int()
          "\{pct}%"
        },
        size=12.0,
        weight=@ui_protocol.FontWeight::Medium,
        color=fg_muted,
        align=@ui_protocol.TextAlign::Center,
        test_id="\{base_tid}-zoom-label",
      )
      toolbar_items.push(
        @ui_dsl.row(
          width=@ui_protocol.Size::Px(42.0),
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::Center,
          children=[zoom_readout],
        ),
      )
      toolbar_items.push(
        make_tool_btn("+", "放大", "\{base_tid}-zoom-in", zoom_in),
      )
      toolbar_items.push(
        make_tool_btn(
          "↓",
          "下载",
          "\{base_tid}-download",
          on_download_action,
        ),
      )
      toolbar_items.push(
        make_tool_btn("×", "关闭", "\{base_tid}-close", close_now),
      )

      let toolbar_pill = @ui_dsl.row(
        padding=@ui_protocol.Edge::symmetric(vertical=6.0, horizontal=16.0),
        gap=6.0,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        bg=pill_bg,
        radius=999.0,
        border_width=1.0,
        border_color=pill_border,
        shadow=@ui_protocol.BoxShadow::new(
          offset_y=8.0,
          blur=24.0,
          color=@ui_protocol.Color::rgba(0, 0, 0, 0.42),
        ),
        style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none(enabled=false)]),
        test_id="\{base_tid}-toolbar",
        children=toolbar_items,
      )
      @ui_protocol.emit_set_semantics(toolbar_pill.id(), {
        role: Some(@ui_protocol.A11yRole::Group),
        label: Some("Image controls"),
        value: None,
        description: None,
        state_bits: Some(@ui_protocol.A11Y_STATE_NONE),
      })
      let tb_hid = @ui_protocol.register_handler(fn(_) {  })
      @ui_protocol.emit_bind_event(
        toolbar_pill.id(),
        @ui_protocol.EventKind::Click,
        tb_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(tb_hid) })

      let tooltip_banner = @ui_dsl.show(
        fn() { show_toolbar_tooltip && !tooltip_text.get().is_empty() },
        fn() {
          let tip_pill = @ui_dsl.row(
            padding=@ui_protocol.Edge::symmetric(vertical=4.0, horizontal=10.0),
            bg=@ui_protocol.Color::rgba(15, 23, 42, 0.88),
            radius=6.0,
            border_width=1.0,
            border_color=pill_border,
            children=[
              @ui_dsl.text_dyn(
                fn() { tooltip_text.get() },
                size=11.5,
                color=fg_white,
                align=@ui_protocol.TextAlign::Center,
              ),
            ],
          )
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.position(@ui_protocol.PositionMode::Fixed),
              @ui_dsl.left(0.0),
              @ui_dsl.right(0.0),
              @ui_dsl.bottom(92.0),
              @ui_dsl.z_index(753),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.pointer_events_none(),
            ]),
            children=[tip_pill],
          )
        },
      )

      // Full-width bottom dock centers the horizontal capsule pill cleanly at
      // any viewport width without blocking backdrop dismissal on the sides.
      let toolbar_dock = @ui_dsl.row(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        right=0.0,
        bottom=40.0,
        z_index=752,
        justify=@ui_protocol.Justify::Center,
        align=@ui_protocol.Align::Center,
        style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
        children=[toolbar_pill],
      )

      let backdrop = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        top=0.0,
        right=0.0,
        bottom=0.0,
        left=0.0,
        z_index=750,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        bg=@ui_protocol.Color::rgba(0, 0, 0, 0.62),
        test_id?,
        children=[caption_bar, stage, tooltip_banner, toolbar_dock],
      )
      @ui_protocol.emit_set_semantics(backdrop.id(), {
        role: Some(@ui_protocol.A11yRole::Dialog),
        label: Some(dialog_label),
        value: dialog_value,
        description: None,
        state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
      })
      let bd_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerMove,
            x~,
            y~,
            ..
          ) =>
            if dragging.peek() {
              let dx = x - drag_start_x.val
              let dy = y - drag_start_y.val
              if dx * dx + dy * dy > (16.0 : Float) {
                drag_moved.val = true
              }
              pan_x.set(pan_start_x.val + dx)
              pan_y.set(pan_start_y.val + dy)
            }
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerUp,
            ..
          ) => dragging.set(false)
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => if drag_moved.val { drag_moved.val = false } else { close_now() }
          @ui_protocol.EventFrame::Scroll(dy~, ..) =>
            if dy < (0.0 : Float) {
              zoom_in()
            } else if dy > (0.0 : Float) {
              zoom_out()
            }
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            modifiers~,
            ..
          ) =>
            if key_code == @ui_protocol.KEY_ESCAPE {
              close_now()
            } else if key_code == @ui_protocol.KEY_LEFT {
              if has_nav {
                do_prev()
              }
            } else if key_code == @ui_protocol.KEY_RIGHT {
              if has_nav {
                do_next()
              }
            } else if key_code == @ui_protocol.KEY_UP ||
              key_code == 187U ||
              key_code == 107U ||
              key_code == 43U {
              zoom_in()
            } else if key_code == @ui_protocol.KEY_DOWN ||
              key_code == 189U ||
              key_code == 109U ||
              key_code == 45U {
              zoom_out()
            } else if key_code == 48U || key_code == 96U {
              reset_transform()
            } else if key_code == 82U {
              if (modifiers & @ui_protocol.KEY_MOD_SHIFT) != b'\x00' {
                rotate_left()
              } else {
                rotate_right()
              }
            }
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        backdrop.id(),
        @ui_protocol.EventKind::Click,
        bd_hid,
      )
      @ui_protocol.emit_bind_event(
        backdrop.id(),
        @ui_protocol.EventKind::PointerMove,
        bd_hid,
      )
      @ui_protocol.emit_bind_event(
        backdrop.id(),
        @ui_protocol.EventKind::PointerUp,
        bd_hid,
      )
      @ui_protocol.emit_bind_event(
        backdrop.id(),
        @ui_protocol.EventKind::Scroll,
        bd_hid,
      )
      @ui_protocol.emit_bind_event(
        backdrop.id(),
        @ui_protocol.EventKind::KeyDown,
        bd_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(bd_hid) })
      @ui_dsl.on_mounted(fn() {
        if open.peek() {
          @ui_protocol.request_focus(backdrop.id())
        }
      })

      @ui_dsl.animate_enter(
        backdrop,
        from_opacity=0.0,
        transition=@ui_protocol.Transition::Tween(
          duration_ms=170.0,
          easing=@ui_protocol.Easing::EaseOut,
        ),
      )
      @ui_dsl.animate_enter(
        stage,
        from_opacity=0.0,
        from_ty=8.0,
        transition=motion_fade_in_scale_up(),
      )
      backdrop
    },
  )
}

///|
/// Full-viewport Naive UI-inspired Lightbox image preview (`z_index=750`) with
/// translucent backdrop, GPU-accelerated smooth pan/scale/rotation (`SetTransform`),
/// centered floating bottom pill toolbar (`←`, `→`, `↺`, `↻`, `1:1`, `−`, `+`, `↓`, `×`),
/// wheel zoom, drag-to-pan, keyboard shortcuts, and `Esc` + backdrop dismissal.
pub fn image_preview(
  open : @ui_reactive.Signal[Bool],
  title~ : String = "Image Preview",
  src_label~ : String = "",
  width~ : Float = 520.0,
  height~ : Float = 360.0,
  zoom_step~ : Float = 0.25,
  counter_label~ : String = "",
  show_toolbar_tooltip~ : Bool = true,
  test_id? : String,
  on_download? : () -> Unit,
  on_prev? : () -> Unit,
  on_next? : () -> Unit,
  on_close~ : () -> Unit = fn() {  },
  content~ : () -> @ui_dsl.Node = fn() { @ui_dsl.column(children=[]) },
) -> @ui_dsl.Node {
  let base_tid = match test_id {
    Some(tid) => tid
    None => "image-preview"
  }
  let has_nav = on_prev is Some(_) ||
    on_next is Some(_) ||
    !counter_label.is_empty()
  fw_image_preview_lightbox(
    open,
    base_tid,
    zoom_step,
    show_toolbar_tooltip,
    has_nav,
    "\{base_tid}-rotate",
    if title.is_empty() {
      "Image Preview"
    } else {
      title
    },
    if src_label.is_empty() {
      None
    } else {
      Some(src_label)
    },
    fn() { title },
    fn() { src_label },
    fn() { counter_label },
    fn() { (width, height) },
    content,
    fn() {
      match on_prev {
        Some(cb) => cb()
        None => ()
      }
    },
    fn() {
      match on_next {
        Some(cb) => cb()
        None => ()
      }
    },
    fn() {
      match on_download {
        Some(cb) => cb()
        None => ()
      }
    },
    on_close,
    test_id?,
  )
}

///|
/// Naive UI-inspired multi-image Lightbox gallery (`n-image-preview` +
/// `n-image-group` viewer) with Prev/Next navigation, live counter (`1 / N`),
/// counter-clockwise & clockwise 90° rotation, 1:1 original-size reset,
/// zoom in/out, wheel zoom, drag-to-pan, download callback, keyboard shortcuts,
/// and smooth GPU transforms.
pub fn image_preview_gallery(
  open : @ui_reactive.Signal[Bool],
  items : Array[ImagePreviewItem],
  current_index? : @ui_reactive.Signal[Int32],
  zoom_step~ : Float = 0.25,
  show_toolbar_tooltip~ : Bool = true,
  test_id? : String,
  on_download? : (Int32, ImagePreviewItem) -> Unit,
  on_close~ : () -> Unit = fn() {  },
) -> @ui_dsl.Node {
  let base_tid = match test_id {
    Some(tid) => tid
    None => "image-preview-gallery"
  }
  let idx_sig = match current_index {
    Some(s) => s
    None => @ui_reactive.use_signal(0)
  }
  let n = items.length()
  let clamp_idx = fn(i : Int32) -> Int32 {
    if n <= 0 {
      0
    } else {
      (i % n + n) % n
    }
  }
  let has_nav = n > 1

  fw_image_preview_lightbox(
    open,
    base_tid,
    zoom_step,
    show_toolbar_tooltip,
    has_nav,
    "\{base_tid}-rotate-right",
    "Image Gallery Preview",
    None,
    fn() { if n == 0 { "" } else { items[clamp_idx(idx_sig.get())].title } },
    fn() { if n == 0 { "" } else { items[clamp_idx(idx_sig.get())].src_label } },
    fn() {
      if n == 0 {
        "0 / 0"
      } else {
        "\{clamp_idx(idx_sig.get()) + 1} / \{n}"
      }
    },
    fn() {
      if n == 0 {
        ((520.0 : Float), (360.0 : Float))
      } else {
        let it = items[clamp_idx(idx_sig.get())]
        (it.width, it.height)
      }
    },
    fn() {
      if n == 0 {
        @ui_dsl.column(children=[])
      } else {
        @ui_dsl.for_each(fn() { [clamp_idx(idx_sig.get())] }, key=fn(i) { i }, fn(
          i,
        ) {
          let it = items[i]
          fw_render_preview_item_node(it, it.width, it.height, 6.0, i)
        })
      }
    },
    fn() { if n > 1 { idx_sig.set(clamp_idx(idx_sig.peek() - 1)) } },
    fn() { if n > 1 { idx_sig.set(clamp_idx(idx_sig.peek() + 1)) } },
    fn() {
      if n > 0 {
        let ci = clamp_idx(idx_sig.peek())
        match on_download {
          Some(cb) => cb(ci, items[ci])
          None => ()
        }
      }
    },
    on_close,
    test_id?,
  )
}

///|
fn fw_image_thumbnail_tile(
  item : ImagePreviewItem,
  index : Int32,
  thumb_width : Float,
  thumb_height : Float,
  radius : Float,
  preview_disabled : Bool,
  tile_tid : String,
  on_open : () -> Unit,
) -> @ui_dsl.Node {
  let hovered = @ui_reactive.use_signal(false)
  let t0 = @ui_dsl.use_theme_peek()
  let img_inner = @ui_dsl.row(
    width=@ui_protocol.Size::Px(thumb_width),
    height=@ui_protocol.Size::Px(thumb_height),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    animate=@ui_protocol.Transition::Tween(
      duration_ms=200.0,
      easing=@ui_protocol.Easing::EaseOut,
    ),
    children=[
      fw_render_preview_item_node(item, thumb_width, thumb_height, 0.0, index),
    ],
  )
  @ui_dsl.bind_transform(img_inner, fn() {
    if !preview_disabled && hovered.get() {
      @ui_protocol.Transform2D::scale(1.05, 1.05)
    } else {
      @ui_protocol.Transform2D::identity()
    }
  })

  let tile_children : Array[@ui_dsl.Node] = [img_inner]
  if !preview_disabled {
    let hover_scrim = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
        @ui_dsl.top(0.0),
        @ui_dsl.right(0.0),
        @ui_dsl.bottom(0.0),
        @ui_dsl.left(0.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.pointer_events_none(),
        @ui_dsl.bg(@ui_protocol.Color::rgba(0, 0, 0, 0.38)),
        @ui_dsl.animate(
          @ui_protocol.Transition::Tween(
            duration_ms=180.0,
            easing=@ui_protocol.Easing::EaseOut,
          ),
        ),
      ]),
      children=[
        @ui_dsl.text(
          "预览",
          size=13.0,
          weight=@ui_protocol.FontWeight::Medium,
          color=@ui_protocol.Color::rgba(255, 255, 255, 0.94),
          align=@ui_protocol.TextAlign::Center,
        ),
      ],
    )
    @ui_dsl.bind_visual_style(hover_scrim, fn() {
      {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: Some(@ui_protocol.Color::rgba(0, 0, 0, 0.38)),
        opacity: Some(if hovered.get() { (1.0 : Float) } else { (0.0 : Float) }),
        pointer_events_none: Some(true),
      }
    })
    tile_children.push(hover_scrim)
  }

  let card = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Relative),
      @ui_dsl.w(thumb_width),
      @ui_dsl.h(thumb_height),
      @ui_dsl.radius(radius),
      @ui_dsl.clip_overflow(),
      @ui_dsl.bg(t0.bg_surface_secondary),
      @ui_dsl.border(1.0, t0.border_subtle),
      @ui_dsl.cursor(
        if preview_disabled {
          @ui_protocol.CursorIcon::Default
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    ]),
    test_id=tile_tid,
    children=tile_children,
  )
  @ui_dsl.bind_visual_style(card, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface_secondary),
      radius: Some(radius),
      border_width: Some((1.0 : Float)),
      border_color: Some(
        if !preview_disabled && hovered.get() {
          t.accent_primary
        } else {
          t.border_subtle
        },
      ),
      clip_overflow: Some(true),
      cursor: Some(
        if preview_disabled {
          @ui_protocol.CursorIcon::Default
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    }
  })

  if !preview_disabled {
    let hov_hid = @ui_protocol.register_handler(fn(evt) {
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
      card.id(),
      @ui_protocol.EventKind::PointerEnter,
      hov_hid,
    )
    @ui_protocol.emit_bind_event(
      card.id(),
      @ui_protocol.EventKind::PointerLeave,
      hov_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hov_hid) })
    let a11y_lbl = if item.title.is_empty() {
      "Preview image"
    } else {
      "Preview \{item.title}"
    }
    @ui_base.headless_button(card, a11y_lbl, on_press=on_open)
  } else {
    @ui_protocol.emit_set_semantics(card.id(), {
      role: Some(@ui_protocol.A11yRole::Image),
      label: if item.title.is_empty() {
        Some("Image")
      } else {
        Some(item.title)
      },
      value: None,
      description: None,
      state_bits: Some(@ui_protocol.A11Y_STATE_NONE),
    })
    card
  }
}

///|
/// Naive UI-inspired `n-image` thumbnail card that renders an `ImagePreviewItem`
/// with hover zoom + `"预览"` scrim and opens the full `image_preview_gallery`
/// lightbox when clicked (unless `preview_disabled=true`).
pub fn previewable_image(
  item : ImagePreviewItem,
  thumb_width~ : Float = 140.0,
  thumb_height~ : Float = 100.0,
  radius~ : Float = 6.0,
  preview_disabled~ : Bool = false,
  on_download? : (ImagePreviewItem) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let base_tid = match test_id {
    Some(tid) => tid
    None => "previewable-image"
  }
  let open = @ui_reactive.use_signal(false)
  let tile = fw_image_thumbnail_tile(
    item,
    0,
    thumb_width,
    thumb_height,
    radius,
    preview_disabled,
    base_tid,
    fn() { open.set(true) },
  )
  if preview_disabled {
    tile
  } else {
    let lightbox = image_preview_gallery(
      open,
      [item],
      test_id="\{base_tid}-preview",
      on_download=fn(_idx, it) {
        match on_download {
          Some(cb) => cb(it)
          None => ()
        }
      },
    )
    @ui_dsl.group(children=[tile, lightbox])
  }
}

///|
/// Naive UI-inspired `n-image-group` multi-image thumbnail gallery. Clicking any
/// thumbnail opens the shared `image_preview_gallery` lightbox at that index
/// with working `←`/`→` switching, rotation, 1:1 reset, zoom, pan, download, and close.
pub fn image_group(
  items : Array[ImagePreviewItem],
  thumb_width~ : Float = 140.0,
  thumb_height~ : Float = 100.0,
  gap~ : Float = 12.0,
  radius~ : Float = 6.0,
  on_download? : (Int32, ImagePreviewItem) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let base_tid = match test_id {
    Some(tid) => tid
    None => "image-group"
  }
  let open = @ui_reactive.use_signal(false)
  let active_idx = @ui_reactive.use_signal(0)
  let thumbs : Array[@ui_dsl.Node] = []
  let mut i = 0
  while i < items.length() {
    let idx = i
    let item = items[idx]
    thumbs.push(
      fw_image_thumbnail_tile(
        item,
        idx,
        thumb_width,
        thumb_height,
        radius,
        false,
        "\{base_tid}-thumb-\{idx}",
        fn() {
          active_idx.set(idx)
          open.set(true)
        },
      ),
    )
    i = i + 1
  }
  let gallery_wrap = @ui_dsl.wrap(
    gap~,
    cross_gap=gap,
    test_id?,
    children=thumbs,
  )
  let lightbox = image_preview_gallery(
    open,
    items,
    current_index=active_idx,
    test_id="\{base_tid}-preview",
    on_download?,
  )
  @ui_dsl.group(children=[gallery_wrap, lightbox])
}

///|
// ============================================================================
// 7B. Back Top Floating Button (`back_top`, PositionMode::Fixed, z_index=300)
// ============================================================================

///|
/// Floating circular elevated Back-to-Top button (`PositionMode::Fixed`, `z_index=300`)
/// that smoothly fades & scales in when `scroll_offset.get() >= visibility_height` and
/// invokes `on_click` when activated via click or keyboard (`Enter`/`Space`).
pub fn back_top(
  scroll_offset : @ui_reactive.Signal[Float],
  on_click~ : () -> Unit = fn() {  },
  visibility_height~ : Float = 240.0,
  right~ : Float = 28.0,
  bottom~ : Float = 28.0,
  test_id? : String,
) -> @ui_dsl.Node {
  let hovered = @ui_reactive.use_signal(false)
  let threshold = if visibility_height < (0.0 : Float) {
    (0.0 : Float)
  } else {
    visibility_height
  }

  @ui_dsl.show(
    fn() { scroll_offset.get() >= threshold },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=150.0,
      easing=@ui_protocol.Easing::EaseIn,
    ),
    exit_opacity=0.0,
    exit_sx=0.82,
    exit_sy=0.82,
    exit_ty=8.0,
    fn() {
      let t = @ui_dsl.use_theme_peek()
      let arrow = @ui_dsl.text(
        "↑",
        size=18.0,
        weight=@ui_protocol.FontWeight::Bold,
        color=t.text_primary,
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(arrow, fn() {
        let theme = @ui_dsl.use_theme()
        {
          font_size: 18.0,
          weight: @ui_protocol.FontWeight::Bold,
          color: if hovered.get() {
            theme.accent_primary
          } else {
            theme.text_primary
          },
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let elev_shadow = @ui_protocol.BoxShadow::new(
        offset_y=6.0,
        blur=18.0,
        color=@ui_protocol.Color::rgba(0, 0, 0, 0.24),
      )
      let btn = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        right~,
        bottom~,
        z_index=300,
        width=@ui_protocol.Size::Px(44.0),
        height=@ui_protocol.Size::Px(44.0),
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        bg=t.bg_surface_elevated,
        radius=999.0,
        border_width=1.0,
        border_color=t.border_subtle,
        shadow=elev_shadow,
        animate=motion_spring_pop(),
        test_id?,
        children=[arrow],
      )
      @ui_dsl.bind_visual_style(btn, fn() {
        let theme = @ui_dsl.use_theme()
        let is_hov = hovered.get()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(theme.bg_surface_elevated),
          radius: Some((999.0 : Float)),
          border_width: Some((1.0 : Float)),
          border_color: Some(
            if is_hov {
              theme.accent_hover
            } else {
              theme.border_subtle
            },
          ),
          shadow: Some(elev_shadow),
          cursor: Some(@ui_protocol.CursorIcon::Pointer),
        }
      })
      @ui_dsl.bind_transform(btn, fn() {
        if hovered.get() {
          @ui_protocol.Transform2D::translate_scale(0.0, -2.0, 1.06, 1.06)
        } else {
          @ui_protocol.Transform2D::identity()
        }
      })
      let hov_hid = @ui_protocol.register_handler(fn(evt) {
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
        btn.id(),
        @ui_protocol.EventKind::PointerEnter,
        hov_hid,
      )
      @ui_protocol.emit_bind_event(
        btn.id(),
        @ui_protocol.EventKind::PointerLeave,
        hov_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hov_hid) })
      let wrapped = @ui_base.headless_button(
        btn,
        "Back to top",
        on_press=on_click,
      )
      @ui_dsl.animate_enter(
        wrapped,
        from_opacity=0.0,
        from_ty=10.0,
        transition=motion_spring_pop(),
      )
      wrapped
    },
  )
}
