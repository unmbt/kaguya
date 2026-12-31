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
  if active {
    @ui_protocol.BoxShadow::new(
      offset_x=0.0,
      offset_y=0.0,
      blur=4.0,
      spread=2.0,
      color=widget_color_alpha(c, 0.25),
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
  autosize~ : Bool = true,
  min_rows~ : Int32 = 3,
  max_rows~ : Int32 = 8,
  max_length? : Int32,
  show_count~ : Bool = false,
  disabled~ : Bool = false,
  read_only~ : Bool = false,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  font_size~ : Float = 14.0,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
  on_submit~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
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
  let compute_height = fn(cur : String) -> Float {
    let rows = if autosize {
      fw_clamp_i(fw_count_lines(cur), eff_min, eff_max)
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

  let inner = @ui_dsl.column(
    padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0),
    width=@ui_protocol.Size::Fill,
    children=[text_node],
  )
  let scroll_box = @ui_dsl.scroll_container(
    style=@ui_dsl.Style::of([@ui_dsl.cursor(area_cursor)]),
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Px(compute_height(init_val)),
    children=[inner],
  )
  if autosize {
    @ui_dsl.bind_layout_style(scroll_box, fn() {
      let h = compute_height(value.get())
      {
        ..@ui_protocol.LayoutStyle::empty(),
        height: Some(@ui_protocol.Size::Px(h)),
      }
    })
  }

  let wrapper_children : Array[@ui_dsl.Node] = [scroll_box]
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
    let count_row = @ui_dsl.row(
      width=@ui_protocol.Size::Fill,
      padding=@ui_protocol.Edge::only(right=10.0, bottom=5.0),
      justify=@ui_protocol.Justify::End,
      children=[count_txt],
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
    radius=t0.radius_sm,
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
    let border_col = if disabled {
      t.border
    } else if is_focused {
      t.border_focus
    } else if is_hovered {
      t.accent_hover
    } else {
      t.border
    }
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      radius: Some(t.radius_sm),
      border_width: Some((1.0 : Float)),
      border_color: Some(border_col),
      shadow: Some(fw_focus_glow(t.border_focus, is_focused)),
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
    let clear_selection = fn() {
      dragging.val = false
      dragged.val = false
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
    }
    let hit_pos = fn(local_x : Float, local_y : Float) -> Int32 {
      if editor.text().length() == 0 {
        return 0
      }
      match
        @ui_protocol.hit_test_text(
          text_node.id(),
          local_x - (12.0 : Float),
          local_y - (8.0 : Float),
        ) {
        Some(idx) => idx
        None => editor.hit_test_approx(local_x, local_y, font_size, 12.0, 8.0)
      }
    }
    let input_handler = @ui_protocol.register_handler(fn(evt) {
      editor.sync_external(value.peek())
      match evt {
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
          sync_selection()
        }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerMove,
          local_x~,
          local_y~,
          ..
        ) =>
          if dragging.val {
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
        ) => dragging.val = false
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
  read_only~ : Bool = false,
  size~ : Float = 22.0,
  color? : @ui_protocol.Color,
  test_id? : String,
  on_change~ : (Double) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let n = if count < 1 { 1 } else { count }
  let max_val = n.to_double()
  let step : Double = if allow_half { 0.5 } else { 1.0 }
  let star_size = if size < (12.0 : Float) { (12.0 : Float) } else { size }
  let star_box_w = star_size + (4.0 : Float)
  let star_box_h = star_size + (4.0 : Float)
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
    let next = if allow_clear && (clamped - value.peek()).abs() < 1.0e-6 {
      0.0
    } else {
      clamped
    }
    value.set(next)
    on_change(next)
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

    let base_glyph = @ui_dsl.text_dyn(
      fn() {
        let v = effective_val()
        if v >= star_num - 1.0e-6 {
          "★"
        } else {
          "☆"
        }
      },
      size=star_size,
      color=t0.text_muted,
      align=@ui_protocol.TextAlign::Center,
      animate=motion_color_transition(),
    )
    @ui_dsl.bind_text_style(base_glyph, fn() {
      let t = @ui_dsl.use_theme()
      let v = effective_val()
      let is_full = v >= star_num - 1.0e-6
      {
        font_size: star_size,
        weight: @ui_protocol.FontWeight::Regular,
        color: if is_full {
          active_col
        } else {
          t.text_muted
        },
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })

    let star_children : Array[@ui_dsl.Node] = [base_glyph]
    if allow_half {
      let half_glyph = @ui_dsl.text(
        "★",
        size=star_size,
        color=active_col,
        align=@ui_protocol.TextAlign::Center,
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
        animate=motion_color_transition(),
        children=[half_glyph],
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
          ) => if hovered_idx.peek() == idx { hovered_idx.set(-1) }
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
/// Full Naive UI-inspired HSV + Alpha hex-string ColorPicker (`Signal[String]` storing
/// `#RRGGBB` or `#RRGGBBAA`) with a 2D draggable SV gradient canvas + crosshair handle,
/// rainbow Hue slider, optional Alpha slider, curated preset swatches, live HEX/RGB readout,
/// Confirm/Clear actions, viewport-clamped `Fixed` popover (`z_index=700`), and Esc/backdrop close.
pub fn hex_color_picker(
  value : @ui_reactive.Signal[String],
  show_alpha~ : Bool = true,
  presets? : Array[String],
  disabled~ : Bool = false,
  width~ : Float = 176.0,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let palette = match presets {
    Some(p) if !p.is_empty() => p
    _ => fw_default_hex_presets()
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
  let swatch_box = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(20.0),
      @ui_dsl.h(20.0),
      @ui_dsl.radius(4.0),
      @ui_dsl.clip_overflow(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() {
        ((1.0 : Float), @ui_dsl.use_theme().border_strong)
      }),
    ]),
    children=[
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h_fill(),
          @ui_dsl.animate(motion_color_transition()),
          @ui_dsl.bg_dyn(fn() {
            match parse_hex_rgba(value.get()) {
              Some(c) => c
              None => @ui_protocol.Color::rgba(0, 0, 0, 0.0)
            }
          }),
        ]),
      ),
    ],
  )
  let hex_label = @ui_dsl.text_dyn(
    fn() {
      let cur = value.get().trim().to_owned()
      if cur.is_empty() {
        "Select color"
      } else {
        cur
      }
    },
    size=13.0,
    weight=@ui_protocol.FontWeight::Medium,
    color=t0.text_primary,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(hex_label, fn() {
    let t = @ui_dsl.use_theme()
    let empty = value.get().trim().to_owned().is_empty()
    {
      font_size: 13.0,
      weight: @ui_protocol.FontWeight::Medium,
      color: if empty {
        t.text_muted
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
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
    ]),
    width=@ui_protocol.Size::Px(box_w),
    height=@ui_protocol.Size::Px(36.0),
    padding=@ui_protocol.Edge::symmetric(vertical=6.0, horizontal=10.0),
    gap=8.0,
    align=@ui_protocol.Align::Center,
    bg=t0.bg_surface,
    radius=t0.radius_sm,
    border_width=1.0,
    border_color=t0.border,
    opacity?=if disabled { Some((0.5 : Float)) } else { None },
    animate=fw_input_transition(),
    test_id="\{base_tid}-trigger",
    children=[swatch_box, hex_label],
  )
  @ui_dsl.bind_visual_style(trigger, fn() {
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
            ..
          ) => {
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

      // 2. Rainbow Hue slider (0°..360°)
      let seg_w = sv_w / (6.0 : Float)
      let hue_stops : Array[(@ui_protocol.Color, @ui_protocol.Color)] = [
        (
          @ui_protocol.Color::rgb(255, 0, 0),
          @ui_protocol.Color::rgb(255, 255, 0),
        ),
        (
          @ui_protocol.Color::rgb(255, 255, 0),
          @ui_protocol.Color::rgb(0, 255, 0),
        ),
        (
          @ui_protocol.Color::rgb(0, 255, 0),
          @ui_protocol.Color::rgb(0, 255, 255),
        ),
        (
          @ui_protocol.Color::rgb(0, 255, 255),
          @ui_protocol.Color::rgb(0, 0, 255),
        ),
        (
          @ui_protocol.Color::rgb(0, 0, 255),
          @ui_protocol.Color::rgb(255, 0, 255),
        ),
        (
          @ui_protocol.Color::rgb(255, 0, 255),
          @ui_protocol.Color::rgb(255, 0, 0),
        ),
      ]
      let hue_segs : Array[@ui_dsl.Node] = []
      for stop in hue_stops {
        hue_segs.push(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.bg_gradient(
                @ui_protocol.Gradient::linear(stop.0, stop.1, angle_deg=90.0),
              ),
              @ui_dsl.pointer_events_none(),
            ]),
            width=@ui_protocol.Size::Px(seg_w),
            height=@ui_protocol.Size::Px(12.0),
          ),
        )
      }
      let hue_handle = @ui_dsl.row(
        style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
        position=@ui_protocol.PositionMode::Absolute,
        left=0.0,
        top=0.0,
        width=@ui_protocol.Size::Px(14.0),
        height=@ui_protocol.Size::Px(14.0),
        bg=@ui_protocol.Color::hex(0xFFFFFFU),
        radius=999.0,
        border_width=2.0,
        border_color=@ui_protocol.Color::rgba(15, 23, 42, 0.35),
        shadow=@ui_protocol.BoxShadow::new(
          offset_y=1.0,
          blur=3.0,
          color=@ui_protocol.Color::rgba(0, 0, 0, 0.35),
        ),
      )
      @ui_dsl.bind_transform(hue_handle, fn() {
        let travel = sv_w - (14.0 : Float)
        let hx = Float::from_double(hue.get() / 360.0) * travel
        @ui_protocol.Transform2D::translate(hx, 0.0)
      })
      let hue_track = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.clip_overflow(),
          @ui_dsl.pointer_events_none(),
        ]),
        width=@ui_protocol.Size::Px(sv_w),
        height=@ui_protocol.Size::Px(12.0),
        radius=999.0,
        children=hue_segs,
      )
      let hue_slider = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.position(@ui_protocol.PositionMode::Relative),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        ]),
        width=@ui_protocol.Size::Px(sv_w),
        height=@ui_protocol.Size::Px(14.0),
        align=@ui_protocol.Align::Center,
        test_id="\{base_tid}-hue-slider",
        children=[hue_track, hue_handle],
      )
      let hue_dragging : Ref[Bool] = Ref(false)
      let update_hue = fn(lx : Float) {
        let frac = fw_clamp_d((lx / sv_w).to_double(), 0.0, 1.0)
        hue.set(frac * 360.0)
        emit_from_hsva()
      }
      let hue_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerDown,
            local_x~,
            ..
          ) => {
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

      let body_children : Array[@ui_dsl.Node] = [sv_canvas, hue_slider]

      // 3. Optional Alpha slider (0%..100%)
      if show_alpha {
        let alpha_grad = @ui_dsl.row(
          style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
          width=@ui_protocol.Size::Px(sv_w),
          height=@ui_protocol.Size::Px(12.0),
          radius=999.0,
        )
        @ui_dsl.bind_visual_style(alpha_grad, fn() {
          let (r, g, b) = hsv_to_rgb(hue.get(), sat.get(), val.get())
          {
            ..@ui_protocol.VisualStyle::empty(),
            bg_gradient: Some(
              @ui_protocol.Gradient::linear(
                @ui_protocol.Color::rgba(r, g, b, 0.0),
                @ui_protocol.Color::rgba(r, g, b, 1.0),
                angle_deg=90.0,
              ),
            ),
            radius: Some((999.0 : Float)),
            pointer_events_none: Some(true),
          }
        })
        let alpha_track = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.clip_overflow(),
            @ui_dsl.pointer_events_none(),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() {
              ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
            }),
          ]),
          width=@ui_protocol.Size::Px(sv_w),
          height=@ui_protocol.Size::Px(12.0),
          radius=999.0,
          children=[alpha_grad],
        )
        let alpha_handle = @ui_dsl.row(
          style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
          position=@ui_protocol.PositionMode::Absolute,
          left=0.0,
          top=0.0,
          width=@ui_protocol.Size::Px(14.0),
          height=@ui_protocol.Size::Px(14.0),
          bg=@ui_protocol.Color::hex(0xFFFFFFU),
          radius=999.0,
          border_width=2.0,
          border_color=@ui_protocol.Color::rgba(15, 23, 42, 0.35),
          shadow=@ui_protocol.BoxShadow::new(
            offset_y=1.0,
            blur=3.0,
            color=@ui_protocol.Color::rgba(0, 0, 0, 0.35),
          ),
        )
        @ui_dsl.bind_transform(alpha_handle, fn() {
          let travel = sv_w - (14.0 : Float)
          let ax = Float::from_double(alpha.get()) * travel
          @ui_protocol.Transform2D::translate(ax, 0.0)
        })
        let alpha_slider = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.position(@ui_protocol.PositionMode::Relative),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          ]),
          width=@ui_protocol.Size::Px(sv_w),
          height=@ui_protocol.Size::Px(14.0),
          align=@ui_protocol.Align::Center,
          test_id="\{base_tid}-alpha-slider",
          children=[alpha_track, alpha_handle],
        )
        let alpha_dragging : Ref[Bool] = Ref(false)
        let update_alpha = fn(lx : Float) {
          let na = fw_clamp_d((lx / sv_w).to_double(), 0.0, 1.0)
          alpha.set(na)
          emit_from_hsva()
        }
        let alpha_hid = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerDown,
              local_x~,
              ..
            ) => {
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
        body_children.push(alpha_slider)
      }

      // 4. Curated preset swatches row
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
            @ui_dsl.radius(4.0),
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

      // 5. Live HEX / RGB readout
      let readout = @ui_dsl.text_dyn(
        fn() {
          let c = current_color_get()
          let hex_s = format_hex_rgba(
            c,
            include_alpha=show_alpha && c.a.to_int() < 255,
          )
          let r = c.r.to_int()
          let g = c.g.to_int()
          let b = c.b.to_int()
          if show_alpha {
            let pct = (c.a.to_int().to_double() * 100.0 / 255.0 + 0.5).to_int()
            "\{hex_s}  rgba(\{r}, \{g}, \{b}, \{pct}%)"
          } else {
            "\{hex_s}  rgb(\{r}, \{g}, \{b})"
          }
        },
        size=11.5,
        color=@ui_dsl.use_theme_peek().text_secondary,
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
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad_xy(8.0, 5.0),
            @ui_dsl.radius(5.0),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() {
              ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
            }),
          ]),
          children=[readout],
        ),
      )

      // 6. Confirm / Clear footer buttons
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
            @ui_dsl.radius(5.0),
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
      body_children.push(
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=6.0,
          justify=@ui_protocol.Justify::End,
          children=[
            make_action_btn("Clear", false, "\{base_tid}-clear", fn() {
              syncing_internal.val = true
              value.set("")
              syncing_internal.val = false
              on_change("")
              open.set(false)
            }),
            make_action_btn("Confirm", true, "\{base_tid}-confirm", fn() {
              emit_from_hsva()
              open.set(false)
            }),
          ],
        ),
      )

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
/// Reactive file descriptor displayed in `upload_dropzone`'s file list.
#derive(Eq, Debug)
pub(all) struct UploadFileItem {
  id : String
  name : String
  size_bytes : Int64
  progress : Float
  status : UploadFileStatus
  error_msg : String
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
) -> UploadFileItem {
  { id, name, size_bytes, progress, status, error_msg, }
}

///|
/// Naive UI-inspired Upload Dropzone with hoverable pick/drop surface, `accept_hint`,
/// `max_files` limit, `on_pick` callback (for `@platform_shell.open_file_dialog` or custom
/// uploaders), OS file-drop integration, and a reactive file list featuring human-readable
/// byte sizes, animated progress bars, status badges, and hoverable remove buttons.
pub fn upload_dropzone(
  files : @ui_reactive.Signal[Array[UploadFileItem]],
  title~ : String = "Click or drag files to upload",
  subtitle~ : String = "Single or batch upload supported",
  accept_hint~ : String = "",
  max_files? : Int32,
  disabled~ : Bool = false,
  test_id? : String,
  on_pick~ : () -> Unit = fn() {  },
  on_remove~ : (String) -> Unit = fn(_) {  },
  on_drop_paths~ : (Array[String]) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let base_tid = match test_id {
    Some(tid) => tid
    None => "upload-dropzone"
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

  let icon_glyph = @ui_dsl.text(
    "↑",
    size=18.0,
    weight=@ui_protocol.FontWeight::Bold,
    color=@ui_dsl.use_theme_peek().accent_primary,
    align=@ui_protocol.TextAlign::Center,
  )
  @ui_dsl.bind_text_style(icon_glyph, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 18.0,
      weight: @ui_protocol.FontWeight::Bold,
      color: t.accent_primary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let icon_circle = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(38.0),
      @ui_dsl.h(38.0),
      @ui_dsl.radius(999.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.animate(motion_color_transition()),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if hovered.get() && !disabled && !is_full_get() {
          widget_color_alpha(t.accent_primary, 0.16)
        } else {
          t.bg_surface
        }
      }),
      @ui_dsl.border_dyn(fn() {
        ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
      }),
    ]),
    children=[icon_glyph],
  )
  let title_node = @ui_dsl.text(
    title,
    size=14.0,
    weight=@ui_protocol.FontWeight::SemiBold,
    align=@ui_protocol.TextAlign::Center,
  )
  @ui_dsl.bind_text_style(title_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 14.0,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let sub_node = @ui_dsl.text(
    subtitle,
    size=12.0,
    color=@ui_dsl.use_theme_peek().text_secondary,
    align=@ui_protocol.TextAlign::Center,
  )
  @ui_dsl.bind_text_style(sub_node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 12.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: t.text_secondary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })

  let drop_children : Array[@ui_dsl.Node] = [icon_circle, title_node, sub_node]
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
      size=11.5,
      color=@ui_dsl.use_theme_peek().text_muted,
      align=@ui_protocol.TextAlign::Center,
    )
    @ui_dsl.bind_text_style(meta_txt, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 11.5,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_muted,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    drop_children.push(meta_txt)
  }

  let drop_zone = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad(20.0),
      @ui_dsl.gap(6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.animate(fw_input_transition()),
    ]),
    test_id="\{base_tid}-area",
    children=drop_children,
  )
  @ui_dsl.bind_visual_style(drop_zone, fn() {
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
      t.border_strong
    }
    let bg = if is_hov {
      widget_color_alpha(t.accent_primary, 0.06)
    } else {
      t.bg_surface_secondary
    }
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(bg),
      radius: Some(t.radius_md),
      border_width: Some((1.5 : Float)),
      border_color: Some(bc),
      shadow: Some(fw_focus_glow(t.border_focus, is_foc)),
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
    @ui_protocol.emit_set_semantics(drop_zone.id(), {
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some(title),
      value: Some("\{files.get().length()} files"),
      description: if subtitle.is_empty() {
        None
      } else {
        Some(subtitle)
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
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          if !is_full_peek() {
            on_pick()
          }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_ENTER ||
          key_code == @ui_protocol.KEY_SPACE => if !is_full_peek() { on_pick() }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      drop_zone.id(),
      @ui_protocol.EventKind::PointerEnter,
      zone_hid,
    )
    @ui_protocol.emit_bind_event(
      drop_zone.id(),
      @ui_protocol.EventKind::PointerLeave,
      zone_hid,
    )
    @ui_protocol.emit_bind_event(
      drop_zone.id(),
      @ui_protocol.EventKind::FocusChange,
      zone_hid,
    )
    @ui_protocol.emit_bind_event(
      drop_zone.id(),
      @ui_protocol.EventKind::Click,
      zone_hid,
    )
    @ui_protocol.emit_bind_event(
      drop_zone.id(),
      @ui_protocol.EventKind::KeyDown,
      zone_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(zone_hid) })
    @ui_dsl.on_file_drop(drop_zone, fn(paths, _x, _y) {
      if !is_full_peek() && !paths.is_empty() {
        on_drop_paths(paths)
      }
    })
  }

  let file_list = @ui_dsl.for_each_reactive(
    fn() { files.get() },
    key=fn(item) { item.id },
    fn(item_id, item_memo) {
      let rm_hovered = @ui_reactive.use_signal(false)
      let name_txt = @ui_dsl.text_dyn(
        fn() { item_memo.get().name },
        size=13.0,
        weight=@ui_protocol.FontWeight::Medium,
        overflow=@ui_protocol.TextOverflow::Ellipsis,
      )
      @ui_dsl.bind_text_style(name_txt, fn() {
        let t = @ui_dsl.use_theme()
        let st = item_memo.get().status
        {
          font_size: 13.0,
          weight: @ui_protocol.FontWeight::Medium,
          color: if st == UploadFileStatus::Error {
            t.danger
          } else {
            t.text_primary
          },
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
      let size_txt = @ui_dsl.text_dyn(
        fn() { fw_format_bytes(item_memo.get().size_bytes) },
        size=11.5,
        color=@ui_dsl.use_theme_peek().text_muted,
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
            Pending => "Pending"
            Uploading => {
              let pct = fw_clamp_i(
                (it.progress * (100.0 : Float) + (0.5 : Float)).to_int(),
                0,
                100,
              )
              "\{pct}%"
            }
            Done => "Done"
            Error => "Error"
          }
        },
        size=11.0,
        weight=@ui_protocol.FontWeight::SemiBold,
      )
      @ui_dsl.bind_text_style(status_txt, fn() {
        let t = @ui_dsl.use_theme()
        let c = match item_memo.get().status {
          Pending => t.text_secondary
          Uploading => t.accent_primary
          Done => t.success
          Error => t.danger
        }
        {
          font_size: 11.0,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: c,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let status_pill = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.pad_xy(8.0, 2.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.animate(motion_color_transition()),
          @ui_dsl.bg_dyn(fn() {
            let t = @ui_dsl.use_theme()
            match item_memo.get().status {
              Pending => t.bg_surface_secondary
              Uploading => widget_color_alpha(t.accent_primary, 0.14)
              Done => widget_color_alpha(t.success, 0.15)
              Error => widget_color_alpha(t.danger, 0.15)
            }
          }),
        ]),
        children=[status_txt],
      )

      let rm_glyph = @ui_dsl.text(
        "×",
        size=14.0,
        weight=@ui_protocol.FontWeight::Medium,
        color=@ui_dsl.use_theme_peek().text_muted,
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
          @ui_dsl.radius(999.0),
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
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(rm_hid) })
      let rm_wrapped = @ui_base.headless_button(
        rm_btn,
        "Remove file",
        disabled~,
        on_press=fn() {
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
        },
      )

      let top_row = @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_dsl.row(
            flex_grow=1.0,
            min_width=@ui_protocol.Size::Px(0.0),
            gap=8.0,
            align=@ui_protocol.Align::Center,
            children=[name_txt, size_txt],
          ),
          @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
            status_pill, rm_wrapped,
          ]),
        ],
      )

      let progress_row = @ui_dsl.show(
        fn() { item_memo.get().status == UploadFileStatus::Uploading },
        fn() {
          let bar_w : Float = 220.0
          let fill = @ui_dsl.row(
            height=@ui_protocol.Size::Px(4.0),
            width=@ui_protocol.Size::Px(0.0),
            radius=999.0,
            bg=@ui_dsl.use_theme_peek().accent_primary,
            animate=@ui_protocol.Transition::snappy(),
          )
          @ui_dsl.bind_layout_style(fill, fn() {
            let frac = fw_clamp_f(item_memo.get().progress, 0.0, 1.0)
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
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(bar_w),
              @ui_dsl.h(4.0),
              @ui_dsl.radius(999.0),
              @ui_dsl.clip_overflow(),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            ]),
            children=[fill],
          )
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

      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad_xy(12.0, 8.0),
          @ui_dsl.gap(5.0),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
          @ui_dsl.animate(motion_color_transition()),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
          @ui_dsl.border_dyn(fn() {
            let t = @ui_dsl.use_theme()
            let bc = if item_memo.get().status == UploadFileStatus::Error {
              widget_color_alpha(t.danger, 0.5)
            } else {
              t.border_subtle
            }
            ((1.0 : Float), bc)
          }),
        ]),
        test_id="\{base_tid}-item-\{item_id}",
        children=[top_row, progress_row, err_row],
      )
    },
    gap=6.0,
  )

  @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, test_id?, children=[
    drop_zone, file_list,
  ])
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
  searchable~ : Bool = true,
  max_tag_count~ : Int32 = 3,
  disabled~ : Bool = false,
  width~ : Float = 280.0,
  test_id? : String,
  on_change~ : (Array[String]) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let base_tid = match test_id {
    Some(tid) => tid
    None => "multi-select"
  }
  let box_w = if width < (140.0 : Float) { (140.0 : Float) } else { width }
  let max_tags = if max_tag_count < 1 { 1 } else { max_tag_count }
  let open = @ui_reactive.use_signal(false)
  let hovered = @ui_reactive.use_signal(false)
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
    min_height=@ui_protocol.Size::Px(36.0),
    padding=@ui_protocol.Edge::symmetric(vertical=5.0, horizontal=10.0),
    gap=6.0,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::SpaceBetween,
    bg=t0.bg_surface,
    radius=t0.radius_sm,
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
            placeholder="Search...",
            width=@ui_protocol.Size::Fill,
            test_id="\{base_tid}-search",
          ),
        )
      }
      let filtered_options = fn() -> Array[(String, String)] {
        let q = fw_to_lower_ascii(search_query.get().trim().to_owned())
        if q.is_empty() {
          return options
        }
        let out : Array[(String, String)] = []
        for opt in options {
          if fw_to_lower_ascii(opt.1).contains(q) ||
            fw_to_lower_ascii(opt.0).contains(q) {
            out.push(opt)
          }
        }
        out
      }
      let option_list = @ui_dsl.for_each(
        filtered_options,
        key=fn(opt) { opt.0 },
        fn(opt) {
          let (opt_val, opt_label) = opt
          let row_hov = @ui_reactive.use_signal(false)
          let is_sel = fn() { selected.get().contains(opt_val) }
          let lbl = @ui_dsl.text(
            opt_label,
            size=13.5,
            color=@ui_dsl.use_theme_peek().text_primary,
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
              color: if sel {
                t.accent_primary
              } else {
                t.text_primary
              },
              align: @ui_protocol.TextAlign::Left,
              monospace: false,
            }
          })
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
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
              @ui_dsl.animate(motion_color_transition()),
              @ui_dsl.bg_dyn(fn() {
                let t = @ui_dsl.use_theme()
                if is_sel() {
                  widget_color_alpha(t.accent_primary, 0.14)
                } else if row_hov.get() {
                  t.bg_surface_secondary
                } else {
                  @ui_protocol.Color::rgba(0, 0, 0, 0.0)
                }
              }),
            ]),
            test_id="\{base_tid}-option-\{opt_val}",
            children=[lbl, chk],
          )
          let _ = @ui_reactive.use_effect(fn() {
            let sel = is_sel()
            let bits = @ui_protocol.A11Y_STATE_FOCUSABLE |
              (if sel {
                @ui_protocol.A11Y_STATE_SELECTED
              } else {
                @ui_protocol.A11Y_STATE_NONE
              })
            @ui_protocol.emit_set_semantics(row_node.id(), {
              role: Some(@ui_protocol.A11yRole::MenuItem),
              label: Some(opt_label),
              value: Some(opt_val),
              description: None,
              state_bits: Some(bits),
            })
          })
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
/// Hierarchical option node for `cascader`.
#derive(Eq, Debug)
pub(all) struct CascaderOption {
  value : String
  label : String
  children : Array[CascaderOption]
  disabled : Bool
}

///|
/// Construct a `CascaderOption`.
pub fn CascaderOption::new(
  value~ : String,
  label~ : String,
  children~ : Array[CascaderOption] = [],
  disabled~ : Bool = false,
) -> CascaderOption {
  { value, label, children, disabled, }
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
/// Naive UI-inspired hierarchical Cascader (`A11yRole::ComboBox`) displaying joined
/// breadcrumb labels in the trigger and opening a viewport-clamped `Fixed` multi-column
/// popover where clicking a parent opens its child column and clicking a leaf commits.
pub fn cascader(
  selected_path : @ui_reactive.Signal[Array[String]],
  options : Array[CascaderOption],
  separator~ : String = " / ",
  placeholder~ : String = "Please select...",
  clearable~ : Bool = true,
  disabled~ : Bool = false,
  width~ : Float = 260.0,
  test_id? : String,
  on_change~ : (Array[String]) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let base_tid = match test_id {
    Some(tid) => tid
    None => "cascader"
  }
  let box_w = if width < (140.0 : Float) { (140.0 : Float) } else { width }
  let col_w : Float = 168.0
  let open = @ui_reactive.use_signal(false)
  let hovered = @ui_reactive.use_signal(false)
  let active_path : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal(
    selected_path.peek().copy(),
  )

  let t0 = @ui_dsl.use_theme_peek()
  let display_text = fn() -> String {
    let cur = selected_path.get()
    if cur.is_empty() {
      placeholder
    } else {
      fw_join_strings(fw_resolve_cascader_labels(options, cur), separator)
    }
  }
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

  let clear_node = @ui_dsl.show(
    fn() { clearable && !disabled && !selected_path.get().is_empty() },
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
    ]),
    width=@ui_protocol.Size::Px(box_w),
    height=@ui_protocol.Size::Px(36.0),
    padding=@ui_protocol.Edge::symmetric(vertical=6.0, horizontal=12.0),
    gap=8.0,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::SpaceBetween,
    bg=t0.bg_surface,
    radius=t0.radius_sm,
    border_width=1.0,
    border_color=t0.border,
    opacity?=if disabled { Some((0.5 : Float)) } else { None },
    animate=fw_input_transition(),
    test_id="\{base_tid}-trigger",
    children=[
      @ui_dsl.row(flex_grow=1.0, min_width=@ui_protocol.Size::Px(0.0), children=[
        trig_lbl,
      ]),
      @ui_dsl.row(gap=4.0, align=@ui_protocol.Align::Center, children=[
        clear_node, chevron,
      ]),
    ],
  )
  @ui_dsl.bind_visual_style(trigger, fn() {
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
          }
          open.set(next_open)
        }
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
        fn() { fw_cascader_columns_for_path(options, active_path.get()) },
        key=fn(col) { col.0 },
        fn(depth, col_memo) {
          let rows_node = @ui_dsl.for_each(
            fn() { col_memo.get().1 },
            key=fn(opt) { "\{depth}:\{opt.value}" },
            fn(opt) {
              let row_hov = @ui_reactive.use_signal(false)
              let has_kids = !opt.children.is_empty()
              let is_active = fn() -> Bool {
                let ap = active_path.get()
                depth < ap.length() && ap[depth] == opt.value
              }
              let is_committed_leaf = fn() -> Bool {
                if has_kids {
                  return false
                }
                let sp = selected_path.get()
                depth == sp.length() - 1 && sp[depth] == opt.value
              }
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
              let suffix = @ui_dsl.text_dyn(
                fn() {
                  if has_kids {
                    "›"
                  } else if is_committed_leaf() {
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
                children=[lbl, suffix],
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
                    ) => row_hov.set(true)
                    @ui_protocol.EventFrame::Pointer(
                      kind=@ui_protocol.EventKind::PointerLeave,
                      ..
                    ) => row_hov.set(false)
                    @ui_protocol.EventFrame::Pointer(
                      kind=@ui_protocol.EventKind::Click,
                      ..
                    ) => {
                      let cur = active_path.peek()
                      let next_path : Array[String] = Array(capacity=depth + 1)
                      for k in 0..<depth {
                        if k < cur.length() {
                          next_path.push(cur[k])
                        }
                      }
                      next_path.push(opt.value)
                      active_path.set(next_path)
                      if !has_kids {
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
        children=[columns_node],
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
// 7A. Image Preview Lightbox (`image_preview`, z_index=750, GPU SetTransform)
// ============================================================================

///|
/// Full-viewport Naive UI-inspired Lightbox image preview (`z_index=750`) with dark
/// backdrop, GPU-accelerated smooth `scale` & `rotation` (`SetTransform`), floating
/// toolbar (`-`, `100%`, `+`, `↻ 90°`, `Reset`, `×`), symmetric enter/exit animations,
/// and `Esc` + backdrop dismissal.
pub fn image_preview(
  open : @ui_reactive.Signal[Bool],
  title~ : String = "Image Preview",
  src_label~ : String = "",
  width~ : Float = 520.0,
  height~ : Float = 360.0,
  zoom_step~ : Float = 0.25,
  test_id? : String,
  on_close~ : () -> Unit = fn() {  },
  content~ : () -> @ui_dsl.Node = fn() { @ui_dsl.column(children=[]) },
) -> @ui_dsl.Node {
  let base_tid = match test_id {
    Some(tid) => tid
    None => "image-preview"
  }
  let eff_step = if zoom_step <= (0.01 : Float) {
    (0.25 : Float)
  } else {
    zoom_step
  }
  let scale = @ui_reactive.use_signal((1.0 : Float))
  let rotation_deg = @ui_reactive.use_signal(0)

  let close_now = fn() {
    open.set(false)
    on_close()
  }
  let zoom_in = fn() {
    scale.set(fw_clamp_f(scale.peek() + eff_step, 0.25, 4.0))
  }
  let zoom_out = fn() {
    scale.set(fw_clamp_f(scale.peek() - eff_step, 0.25, 4.0))
  }
  let rotate_90 = fn() { rotation_deg.set(rotation_deg.peek() + 90) }
  let reset_view = fn() {
    scale.set(1.0)
    rotation_deg.set(0)
  }

  let _ = @ui_reactive.use_watch(fn() { open.get() }, fn(is_open, _prev) {
    if is_open {
      scale.set(1.0)
      rotation_deg.set(0)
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
      let pill_bg = @ui_protocol.Color::rgba(15, 23, 42, 0.78)
      let pill_border = @ui_protocol.Color::rgba(255, 255, 255, 0.16)
      let fg_white = @ui_protocol.Color::hex(0xF8FAFCU)
      let fg_muted = @ui_protocol.Color::rgba(248, 250, 252, 0.72)

      let header_children : Array[@ui_dsl.Node] = [
        @ui_dsl.text(
          title,
          size=13.5,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=fg_white,
        ),
      ]
      if !src_label.is_empty() {
        header_children.push(@ui_dsl.text(src_label, size=12.0, color=fg_muted))
      }
      let header_bar = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        top=20.0,
        left=24.0,
        z_index=752,
        padding=@ui_protocol.Edge::symmetric(vertical=7.0, horizontal=14.0),
        gap=10.0,
        align=@ui_protocol.Align::Center,
        bg=pill_bg,
        radius=999.0,
        border_width=1.0,
        border_color=pill_border,
        children=header_children,
      )

      let stage_content = content()
      let stage = @ui_dsl.column(
        width=@ui_protocol.Size::Px(width),
        height=@ui_protocol.Size::Px(height),
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        radius=8.0,
        shadow=@ui_protocol.BoxShadow::new(
          offset_y=16.0,
          blur=36.0,
          color=@ui_protocol.Color::rgba(0, 0, 0, 0.45),
        ),
        animate=@ui_protocol.Transition::spring_duration(
          duration_s=0.22,
          bounce=0.06,
        ),
        test_id="\{base_tid}-stage",
        children=[stage_content],
      )
      @ui_dsl.bind_transform(stage, fn() {
        let s = scale.get()
        let rad = Float::from_double(
          rotation_deg.get().to_double() * 3.141592653589793 / 180.0,
        )
        { tx: 0.0, ty: 0.0, sx: s, sy: s, rotation: rad, }
      })
      // Swallow clicks inside stage so they don't close the lightbox
      let stage_hid = @ui_protocol.register_handler(fn(_) {  })
      @ui_protocol.emit_bind_event(
        stage.id(),
        @ui_protocol.EventKind::Click,
        stage_hid,
      )
      @ui_reactive.on_cleanup(fn() {
        @ui_protocol.unregister_handler(stage_hid)
      })

      let make_tool_btn = fn(
        label : String,
        a11y_label : String,
        tid : String,
        on_press : () -> Unit,
      ) -> @ui_dsl.Node {
        let btn_hov = @ui_reactive.use_signal(false)
        let txt = @ui_dsl.text(
          label,
          size=13.5,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=fg_white,
          align=@ui_protocol.TextAlign::Center,
        )
        let btn = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.pad_xy(10.0, 6.0),
            @ui_dsl.radius(999.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
            @ui_dsl.animate(motion_color_transition()),
            @ui_dsl.bg_dyn(fn() {
              if btn_hov.get() {
                @ui_protocol.Color::rgba(255, 255, 255, 0.18)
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
            ) => btn_hov.set(true)
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => btn_hov.set(false)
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
        @ui_base.headless_button(btn, a11y_label, on_press~)
      }

      let zoom_readout = @ui_dsl.text_dyn(
        fn() {
          let pct = (scale.get() * (100.0 : Float) + (0.5 : Float)).to_int()
          "\{pct}%"
        },
        size=12.5,
        weight=@ui_protocol.FontWeight::Medium,
        color=fg_white,
        align=@ui_protocol.TextAlign::Center,
        test_id="\{base_tid}-zoom-label",
      )
      let toolbar = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        bottom=26.0,
        z_index=752,
        padding=@ui_protocol.Edge::symmetric(vertical=6.0, horizontal=12.0),
        gap=4.0,
        align=@ui_protocol.Align::Center,
        bg=pill_bg,
        radius=999.0,
        border_width=1.0,
        border_color=pill_border,
        shadow=@ui_protocol.BoxShadow::new(
          offset_y=8.0,
          blur=24.0,
          color=@ui_protocol.Color::rgba(0, 0, 0, 0.45),
        ),
        test_id="\{base_tid}-toolbar",
        children=[
          make_tool_btn("-", "Zoom out", "\{base_tid}-zoom-out", zoom_out),
          @ui_dsl.row(
            width=@ui_protocol.Size::Px(50.0),
            justify=@ui_protocol.Justify::Center,
            children=[zoom_readout],
          ),
          make_tool_btn("+", "Zoom in", "\{base_tid}-zoom-in", zoom_in),
          make_tool_btn(
            "↻ 90°",
            "Rotate 90 degrees",
            "\{base_tid}-rotate",
            rotate_90,
          ),
          make_tool_btn(
            "Reset",
            "Reset transform",
            "\{base_tid}-reset",
            reset_view,
          ),
          make_tool_btn("×", "Close preview", "\{base_tid}-close", close_now),
        ],
      )
      let tb_hid = @ui_protocol.register_handler(fn(_) {  })
      @ui_protocol.emit_bind_event(
        toolbar.id(),
        @ui_protocol.EventKind::Click,
        tb_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(tb_hid) })

      let backdrop = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        top=0.0,
        right=0.0,
        bottom=0.0,
        left=0.0,
        z_index=750,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        bg=@ui_protocol.Color::rgba(0, 0, 0, 0.78),
        test_id?,
        children=[header_bar, stage, toolbar],
      )
      @ui_protocol.emit_set_semantics(backdrop.id(), {
        role: Some(@ui_protocol.A11yRole::Dialog),
        label: Some(title),
        value: if src_label.is_empty() {
          None
        } else {
          Some(src_label)
        },
        description: None,
        state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
      })
      let bd_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => close_now()
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) =>
            if key_code == @ui_protocol.KEY_ESCAPE {
              close_now()
            } else if key_code == @ui_protocol.KEY_UP {
              zoom_in()
            } else if key_code == @ui_protocol.KEY_DOWN {
              zoom_out()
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
        @ui_protocol.EventKind::KeyDown,
        bd_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(bd_hid) })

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
