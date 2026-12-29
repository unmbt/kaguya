///|
/// Visual hierarchy variants for standard button widgets.
#derive(Eq, Debug)
pub(all) enum ButtonVariant {
  Primary
  Secondary
  Ghost
  Danger
}

///|
/// Standard clickable button widget emitting a styled container and click handler.
pub fn button(
  label : String,
  variant~ : ButtonVariant = Primary,
  disabled~ : Bool = false,
  test_id~ : String? = None,
  on_click~ : () -> Unit = fn() {  },
) -> @ui_dsl.Node {
  let initial_theme = @ui_dsl.use_theme_peek()
  let resolve_bg = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color? {
    match variant {
      Primary => Some(t.accent_primary)
      Secondary => Some(t.bg_surface_secondary)
      Ghost => None
      Danger => Some(t.danger)
    }
  }
  let resolve_fg = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match variant {
      Primary | Danger => t.text_on_accent
      Secondary | Ghost => t.text_primary
    }
  }
  let label_node = @ui_dsl.text(
    label,
    size=14.0,
    weight=@ui_protocol.FontWeight::Medium,
    color=resolve_fg(initial_theme),
    animate=@ui_dsl.theme_transition(),
  )
  let node = @ui_dsl.row(
    padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=16.0),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    bg=resolve_bg(initial_theme),
    radius=initial_theme.radius_md,
    opacity=if disabled { Some((0.5 : Float)) } else { None },
    animate=@ui_dsl.theme_transition(),
    test_id~,
    children=[label_node],
  )
  if @ui_dsl.use_theme_signal() is Some(_) {
    @ui_dsl.bind_visual_style(node, fn() {
      let t = @ui_dsl.use_theme()
      {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: resolve_bg(t),
        radius: Some(t.radius_md),
        opacity: if disabled {
          Some((0.5 : Float))
        } else {
          Some((1.0 : Float))
        },
      }
    })
    @ui_dsl.bind_text_style(label_node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 14.0,
        weight: @ui_protocol.FontWeight::Medium,
        color: resolve_fg(t),
        align: @ui_protocol.TextAlign::Left,
      }
    })
  }
  let btn_state = @ui_protocol.A11Y_STATE_FOCUSABLE |
    (if disabled {
      @ui_protocol.A11Y_STATE_DISABLED
    } else {
      @ui_protocol.A11Y_STATE_NONE
    })
  @ui_protocol.emit_set_semantics(node.id(), {
    ..@ui_protocol.A11yProps::empty(),
    role: Some(@ui_protocol.A11yRole::Button),
    label: Some(label),
    state_bits: Some(btn_state),
  })
  if !disabled {
    let handler_id = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          on_click()
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      node.id(),
      @ui_protocol.EventKind::Click,
      handler_id,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler_id) })
  }
  node
}

///|
/// Single-line controlled text input widget bound to a reactive `Signal[String]`.
/// Supports caret navigation, Shift/Ctrl selection, clipboard Copy/Cut/Paste,
/// Undo/Redo history, and IME composition.
pub fn text_input(
  value : @ui_reactive.Signal[String],
  placeholder~ : String = "",
  disabled~ : Bool = false,
  read_only~ : Bool = false,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Px(240.0),
  test_id~ : String? = None,
  on_submit~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let editor = TextEditState::new(initial=value.peek(), multiline=false)
  let font_size : Float = 14.0
  let container_id : Ref[@ui_protocol.NodeId?] = Ref(None)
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
    color=@ui_dsl.theme_text_primary(),
    animate=@ui_dsl.theme_transition(),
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
  let initial_theme = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.row(
    padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0),
    align=@ui_protocol.Align::Center,
    width~,
    bg=Some(initial_theme.bg_surface),
    radius=initial_theme.radius_sm,
    border_width=Some(1.0),
    border_color=Some(initial_theme.border),
    animate=@ui_dsl.theme_transition(),
    test_id~,
    children=[text_node],
  )
  if @ui_dsl.use_theme_signal() is Some(_) {
    @ui_dsl.bind_visual_style(node, fn() {
      let t = @ui_dsl.use_theme()
      {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: Some(t.bg_surface),
        radius: Some(t.radius_sm),
        border_width: Some(1.0),
        border_color: Some(t.border),
      }
    })
    @ui_dsl.bind_text_style(text_node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_primary,
        align: @ui_protocol.TextAlign::Left,
      }
    })
  }
  container_id.val = Some(node.id())
  let mut input_state = @ui_protocol.A11Y_STATE_FOCUSABLE
  if disabled {
    input_state = input_state | @ui_protocol.A11Y_STATE_DISABLED
  }
  if read_only {
    input_state = input_state | @ui_protocol.A11Y_STATE_READ_ONLY
  }
  @ui_protocol.emit_set_semantics(node.id(), {
    role: Some(@ui_protocol.A11yRole::TextInput),
    label: Some(placeholder),
    value: Some(value.peek()),
    description: None,
    state_bits: Some(input_state),
  })
  if !disabled {
    let input_handler = @ui_protocol.register_handler(fn(evt) {
      editor.sync_external(value.peek())
      match evt {
        @ui_protocol.EventFrame::Text(content~, ..) =>
          if !read_only && editor.insert_text(content) {
            value.set(editor.text())
            sync_selection()
          }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          modifiers~,
          ..
        ) =>
          match editor.handle_key(key_code, modifiers, read_only~) {
            TextKeyAction::TextChanged => {
              value.set(editor.text())
              sync_selection()
            }
            TextKeyAction::CursorMoved => sync_selection()
            TextKeyAction::Submit => on_submit(editor.text())
            TextKeyAction::Ignored => ()
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::Click,
          local_x~,
          local_y~,
          modifiers~,
          ..
        ) => {
          let shift = (modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()) !=
            0
          let pos = editor.hit_test_approx(
            local_x, local_y, font_size, 12.0, 8.0,
          )
          editor.set_caret(pos, select=shift)
          sync_selection()
        }
        _ => ()
      }
    })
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
      @ui_protocol.unregister_handler(input_handler)
    })
  }
  node
}

///|
/// Multiline controlled text editor widget bound to a reactive `Signal[String]`.
/// Supports multiline editing (`Enter` newline, `Tab` indent, `Ctrl+Enter` submit),
/// Up/Down column-preserving navigation, selection, clipboard Copy/Cut/Paste,
/// Undo/Redo history, scrollable viewport, and IME composition.
pub fn text_area(
  value : @ui_reactive.Signal[String],
  placeholder~ : String = "",
  disabled~ : Bool = false,
  read_only~ : Bool = false,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Px(140.0),
  font_size~ : Float = 14.0,
  test_id~ : String? = None,
  on_submit~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let editor = TextEditState::new(initial=value.peek(), multiline=true)
  let container_id : Ref[@ui_protocol.NodeId?] = Ref(None)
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
    color=@ui_dsl.theme_text_primary(),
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
  let inner = @ui_dsl.column(
    padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0),
    width=@ui_protocol.Size::Fill,
    children=[text_node],
  )
  let initial_theme = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.scroll_container(
    width~,
    height~,
    bg=Some(initial_theme.bg_surface),
    radius=initial_theme.radius_sm,
    border_width=Some(1.0),
    border_color=Some(initial_theme.border),
    animate=@ui_dsl.theme_transition(),
    test_id~,
    children=[inner],
  )
  if @ui_dsl.use_theme_signal() is Some(_) {
    @ui_dsl.bind_visual_style(node, fn() {
      let t = @ui_dsl.use_theme()
      {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: Some(t.bg_surface),
        radius: Some(t.radius_sm),
        border_width: Some(1.0),
        border_color: Some(t.border),
      }
    })
    @ui_dsl.bind_text_style(text_node, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size,
        weight: @ui_protocol.FontWeight::Regular,
        color: t.text_primary,
        align: @ui_protocol.TextAlign::Left,
      }
    })
  }
  container_id.val = Some(node.id())
  let mut area_state = @ui_protocol.A11Y_STATE_FOCUSABLE
  if disabled {
    area_state = area_state | @ui_protocol.A11Y_STATE_DISABLED
  }
  if read_only {
    area_state = area_state | @ui_protocol.A11Y_STATE_READ_ONLY
  }
  @ui_protocol.emit_set_semantics(node.id(), {
    role: Some(@ui_protocol.A11yRole::MultilineTextInput),
    label: Some(placeholder),
    value: Some(value.peek()),
    description: None,
    state_bits: Some(area_state),
  })
  if !disabled {
    let input_handler = @ui_protocol.register_handler(fn(evt) {
      editor.sync_external(value.peek())
      match evt {
        @ui_protocol.EventFrame::Text(content~, ..) =>
          if !read_only && editor.insert_text(content) {
            value.set(editor.text())
            sync_selection()
          }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          modifiers~,
          ..
        ) =>
          match editor.handle_key(key_code, modifiers, read_only~) {
            TextKeyAction::TextChanged => {
              value.set(editor.text())
              sync_selection()
            }
            TextKeyAction::CursorMoved => sync_selection()
            TextKeyAction::Submit => on_submit(editor.text())
            TextKeyAction::Ignored => ()
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::Click,
          local_x~,
          local_y~,
          modifiers~,
          ..
        ) => {
          let shift = (modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()) !=
            0
          let pos = editor.hit_test_approx(
            local_x, local_y, font_size, 12.0, 8.0,
          )
          editor.set_caret(pos, select=shift)
          sync_selection()
        }
        _ => ()
      }
    })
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
      @ui_protocol.unregister_handler(input_handler)
    })
  }
  node
}

///|
/// Scrollable container widget.
pub fn scroll_view(
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  test_id~ : String? = None,
  children~ : Array[@ui_dsl.Node] = [],
) -> @ui_dsl.Node {
  @ui_dsl.scroll_container(width~, height~, test_id~, children~)
}

///|
/// High-performance virtualized list widget mounting only the visible viewport window
/// plus `overscan` buffer items. Handles 100,000+ rows in O(viewport) retained nodes.
pub fn virtual_list(
  item_count : () -> Int32,
  item_height~ : Float,
  viewport_height~ : Float,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  overscan~ : Int32 = 3,
  test_id~ : String? = None,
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
  let pad_rows = if overscan < 0 { 0 } else { overscan }
  let scroll_y = @ui_reactive.use_signal((0.0 : Float))

  let window = @ui_reactive.use_memo(fn() {
    let raw_total = item_count()
    let total = if raw_total < 0 { 0 } else { raw_total }
    let sy = scroll_y.get()
    let clamped_sy = if sy < (0.0 : Float) { (0.0 : Float) } else { sy }
    let first_visible = (clamped_sy / row_h).to_int()
    let visible_rows = (vp_h / row_h).to_int() + 1
    let start_raw = first_visible - pad_rows
    let start = if start_raw < 0 {
      0
    } else if start_raw > total {
      total
    } else {
      start_raw
    }
    let end_raw = first_visible + visible_rows + pad_rows
    let end = if end_raw < start {
      start
    } else if end_raw > total {
      total
    } else {
      end_raw
    }
    (start, end, total)
  })

  let top_spacer = @ui_dsl.column(width=@ui_protocol.Size::Fill)
  let bottom_spacer = @ui_dsl.column(width=@ui_protocol.Size::Fill)

  let _ = @ui_reactive.use_effect(fn() {
    let (start, end, total) = window.get()
    let top_h = Float::from_int(start) * row_h
    let bottom_h = Float::from_int(total - end) * row_h
    @ui_protocol.emit_set_layout(top_spacer.id(), {
      ..@ui_protocol.LayoutStyle::empty(),
      height: Some(@ui_protocol.Size::Px(top_h)),
    })
    @ui_protocol.emit_set_layout(bottom_spacer.id(), {
      ..@ui_protocol.LayoutStyle::empty(),
      height: Some(@ui_protocol.Size::Px(bottom_h)),
    })
  })

  let visible_indices = @ui_reactive.use_memo(fn() {
    let (start, end, _) = window.get()
    let out : Array[Int32] = Array(capacity=end - start)
    for i in start..<end {
      out.push(i)
    }
    out
  })

  let list_body = @ui_dsl.for_each(
    fn() { visible_indices.get() },
    key=fn(idx) { idx },
    fn(idx) {
      let row_node = @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Px(row_h),
        children=[render_item(idx)],
      )
      @ui_protocol.emit_set_semantics(row_node.id(), {
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::ListItem),
      })
      row_node
    },
  )

  let scroller = @ui_dsl.scroll_container(
    width~,
    height=@ui_protocol.Size::Px(vp_h),
    test_id~,
    children=[top_spacer, list_body, bottom_spacer],
  )
  @ui_protocol.emit_set_semantics(scroller.id(), {
    ..@ui_protocol.A11yProps::empty(),
    role: Some(@ui_protocol.A11yRole::List),
  })

  let scroll_handler = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Scroll(scroll_y=next_y, ..) =>
        scroll_y.set(next_y)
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
  })
  scroller
}
