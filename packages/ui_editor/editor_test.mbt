///|
test "PieceTable performs O(pieces) insert, delete, and line splitting accurately" {
  let pt = @ui_editor.PieceTable::new(initial="fn main {\n  println(\"hi\")\n}")
  assert_eq(pt.piece_count(), 1)
  pt.insert(10, "  let x = 1\n")
  assert_true(pt.piece_count() == 3)
  assert_eq(pt.lines().length(), 4)
  pt.delete(10, 12)
  assert_eq(pt.text(), "fn main {\n  println(\"hi\")\n}")
}

///|
test "CodeEditorState supports multi-cursor edits, undo/redo, IME commit, and MoonBit highlighting" {
  let ed = @ui_editor.CodeEditorState::new(
    initial="let a = 1\nlet b = 2",
    language=@ui_editor.SyntaxLanguage::MoonBit,
  )
  // Place two cursors at end of line 1 (offset 9) and end of line 2 (offset 19).
  ed.set_cursors([9, 19])
  ed.insert_at_cursors("0")
  assert_eq(ed.text(), "let a = 10\nlet b = 20")

  ed.backspace_at_cursors()
  assert_eq(ed.text(), "let a = 1\nlet b = 2")

  assert_true(ed.undo())
  assert_eq(ed.text(), "let a = 10\nlet b = 20")
  assert_true(ed.redo())
  assert_eq(ed.text(), "let a = 1\nlet b = 2")

  // IME preedit & commit.
  ed.set_preedit("huiye")
  ed.commit_preedit("辉夜")
  assert_true(ed.text().contains("辉夜"))

  // MoonBit syntax highlighting classifies keywords, types, numbers, strings, comments.
  let spans = @ui_editor.highlight_line(
    @ui_editor.SyntaxLanguage::MoonBit,
    "pub fn foo() -> Node { let n = 42 // hi",
  )
  let kinds = spans.map(fn(s) { s.kind })
  assert_true(kinds.contains(@ui_editor.SyntaxTokenKind::Keyword))
  assert_true(kinds.contains(@ui_editor.SyntaxTokenKind::TypeName))
  assert_true(kinds.contains(@ui_editor.SyntaxTokenKind::NumberLit))
  assert_true(kinds.contains(@ui_editor.SyntaxTokenKind::Comment))
}

///|
test "code_editor mounts with MultilineTextInput semantics" {
  @ui_protocol.reset_bridge()
  let mut saw_role = false
  @ui_protocol.set_direct_sink(fn(cmd) {
    if cmd is @ui_protocol.Command::SetSemantics(props~, ..) &&
      props.role == Some(@ui_protocol.A11yRole::MultilineTextInput) {
      saw_role = true
    }
  })
  let ed = @ui_editor.CodeEditorState::new(initial="let x = 1")
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_editor.code_editor(ed, test_id="code-ed")
  })
  assert_true(saw_role)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "CodeEditorState selection, line selection, clear, and clipboard copy" {
  @ui_protocol.reset_bridge()
  @ui_protocol.clear_clipboard_backend()
  let ed = @ui_editor.CodeEditorState::new(
    initial="let a = \"辉夜\"\nlet b = 2\r\nlet c = 3",
    language=@ui_editor.SyntaxLanguage::MoonBit,
  )
  assert_eq(ed.has_selection(), false)
  assert_eq(ed.selected_text(), "")

  // Copy with no active selection falls back to copying the full document.
  let copied_all_fallback = ed.copy_selection_or_all()
  assert_eq(copied_all_fallback, ed.text())
  assert_eq(@ui_protocol.clipboard_get_text(), ed.text())

  // Line selection handles Unicode and CRLF accurately and ignores out-of-bounds indices.
  ed.select_line(0)
  assert_true(ed.has_selection())
  assert_eq(ed.selected_text(), "let a = \"辉夜\"")
  assert_eq(ed.copy_selection_or_all(), "let a = \"辉夜\"")
  assert_eq(@ui_protocol.clipboard_get_text(), "let a = \"辉夜\"")

  ed.select_line(1)
  assert_eq(ed.selected_text(), "let b = 2")
  assert_eq(ed.copy_selection_or_all(), "let b = 2")
  assert_eq(@ui_protocol.clipboard_get_text(), "let b = 2")

  ed.select_line(2)
  assert_eq(ed.selected_text(), "let c = 3")

  // Out-of-bounds line indices are safely ignored.
  ed.select_line(-1)
  ed.select_line(99)
  assert_eq(ed.selected_text(), "let c = 3")

  // select_all replaces multiple cursors with a single full-document selection.
  ed.set_cursors([0, 5])
  assert_eq(ed.cursors().length(), 2)
  ed.select_all()
  assert_eq(ed.cursors().length(), 1)
  assert_eq(ed.cursors()[0].anchor, 0)
  assert_eq(ed.cursors()[0].caret, ed.text().to_array().length())
  assert_true(ed.has_selection())
  assert_eq(ed.selected_text(), ed.text())

  // clear_selection collapses selection without altering text.
  ed.clear_selection()
  assert_eq(ed.has_selection(), false)
  assert_eq(ed.selected_text(), "")
  assert_eq(ed.copy_selection_or_all(), ed.text())

  // Empty document select_all keeps a single collapsed cursor at 0.
  let empty_ed = @ui_editor.CodeEditorState::new()
  empty_ed.select_all()
  assert_eq(empty_ed.cursors().length(), 1)
  assert_eq(empty_ed.has_selection(), false)
  assert_eq(empty_ed.selected_text(), "")
}

///|
test "code_editor read_only semantics, no full-line tint or click-select, and keyboard shortcuts" {
  @ui_protocol.reset_bridge()
  @ui_protocol.clear_clipboard_backend()
  let mut focused_node : @ui_protocol.NodeId? = None
  @ui_protocol.set_focus_hook(Some(fn(nid) { focused_node = Some(nid) }))

  let mut saw_read_only_bits = false
  let mut saw_caret_in_ro = false
  let mut container_key_handler : @ui_protocol.HandlerId? = None
  let mut container_text_handler : @ui_protocol.HandlerId? = None
  let mut container_click_handler : @ui_protocol.HandlerId? = None
  let row_click_handlers : Array[(@ui_protocol.NodeId, @ui_protocol.HandlerId)] = []
  let mut saw_accent_tint = false
  let mut container_id_opt : @ui_protocol.NodeId? = None

  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetSemantics(id~, props~) =>
        if props.role == Some(@ui_protocol.A11yRole::MultilineTextInput) {
          container_id_opt = Some(id)
          if props.state_bits ==
            Some(
              @ui_protocol.A11Y_STATE_FOCUSABLE |
              @ui_protocol.A11Y_STATE_READ_ONLY,
            ) {
            saw_read_only_bits = true
          }
        }
      @ui_protocol.Command::SetTextSelection(caret~, ..) =>
        if caret >= 0 {
          saw_caret_in_ro = true
        }
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        if Some(id) == container_id_opt {
          match kind {
            @ui_protocol.EventKind::KeyDown =>
              container_key_handler = Some(handler_id)
            @ui_protocol.EventKind::TextInput =>
              container_text_handler = Some(handler_id)
            @ui_protocol.EventKind::Click =>
              container_click_handler = Some(handler_id)
            _ => ()
          }
        } else if kind == @ui_protocol.EventKind::Click {
          row_click_handlers.push((id, handler_id))
        }
      @ui_protocol.Command::SetVisualStyle(style~, ..) =>
        if style.bg_color is Some(c) && c.a == b'\x26' {
          saw_accent_tint = true
        }
      _ => ()
    }
  })

  let ed = @ui_editor.CodeEditorState::new(
    initial="let first = 1\nlet second = 2",
    language=@ui_editor.SyntaxLanguage::MoonBit,
  )
  let (node, scope) = @ui_reactive.with_scope(fn() {
    @ui_editor.code_editor(ed, read_only=true, test_id="ro-code")
  })
  assert_true(saw_read_only_bits)
  assert_eq(saw_caret_in_ro, false)
  assert_true(container_click_handler is Some(_))
  // Line rows must NOT bind a single-click whole-line selector.
  assert_eq(row_click_handlers.length(), 0)

  // Clicking the container focuses it without selecting an entire line.
  let c_click = match container_click_handler {
    Some(h) => h
    None => fail("missing container Click handler")
  }
  let click_evt = @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::Click,
    x=12.0,
    y=24.0,
    local_x=12.0,
    local_y=4.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
  assert_true(@ui_protocol.dispatch_event(c_click, click_evt))
  assert_eq(focused_node, Some(node.id()))
  assert_eq(ed.has_selection(), false)

  // Explicit programmatic line selection still works without full-line row background tint.
  ed.select_line(1)
  assert_eq(ed.selected_text(), "let second = 2")
  assert_eq(saw_accent_tint, false)
  assert_eq(saw_caret_in_ro, false)

  // Ctrl+C copies the selected line to clipboard.
  let key_hid = match container_key_handler {
    Some(h) => h
    None => fail("missing container KeyDown handler")
  }
  assert_true(
    @ui_protocol.dispatch_event(
      key_hid,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_C,
        modifiers=@ui_protocol.KEY_MOD_CTRL,
        repeat=false,
      ),
    ),
  )
  assert_eq(@ui_protocol.clipboard_get_text(), "let second = 2")

  // Cmd+A selects all and Cmd+C copies all (still with zero full-line row tint).
  assert_true(
    @ui_protocol.dispatch_event(
      key_hid,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_A,
        modifiers=@ui_protocol.KEY_MOD_META,
        repeat=false,
      ),
    ),
  )
  assert_eq(ed.selected_text(), "let first = 1\nlet second = 2")
  assert_eq(saw_accent_tint, false)
  assert_true(
    @ui_protocol.dispatch_event(
      key_hid,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_C,
        modifiers=@ui_protocol.KEY_MOD_META,
        repeat=false,
      ),
    ),
  )
  assert_eq(@ui_protocol.clipboard_get_text(), "let first = 1\nlet second = 2")

  // Escape clears selection.
  assert_true(
    @ui_protocol.dispatch_event(
      key_hid,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_ESCAPE,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(ed.has_selection(), false)

  // Destructive mutations are ignored in read_only mode.
  let text_hid = match container_text_handler {
    Some(h) => h
    None => fail("missing container TextInput handler")
  }
  assert_true(
    @ui_protocol.dispatch_event(
      text_hid,
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::TextInput,
        content="MUTATED",
      ),
    ),
  )
  let destructive_keys : Array[(UInt32, Byte)] = [
    (@ui_protocol.KEY_BACKSPACE, b'\x00'),
    (@ui_protocol.KEY_DELETE, b'\x00'),
    (@ui_protocol.KEY_ENTER, b'\x00'),
    (@ui_protocol.KEY_TAB, b'\x00'),
    (@ui_protocol.KEY_Z, @ui_protocol.KEY_MOD_CTRL),
    (@ui_protocol.KEY_Y, @ui_protocol.KEY_MOD_CTRL),
    (@ui_protocol.KEY_X, @ui_protocol.KEY_MOD_CTRL),
    (@ui_protocol.KEY_V, @ui_protocol.KEY_MOD_CTRL),
  ]
  for pair in destructive_keys {
    let (kc, mods) = pair
    assert_true(
      @ui_protocol.dispatch_event(
        key_hid,
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code=kc,
          modifiers=mods,
          repeat=false,
        ),
      ),
    )
  }
  assert_eq(ed.text(), "let first = 1\nlet second = 2")
  assert_eq(saw_caret_in_ro, false)

  scope.dispose()
  @ui_protocol.set_focus_hook(None)
  @ui_protocol.clear_direct_sink()
}

///|
test "code_editor updates syntax highlight text styles reactively on Light/Dark theme switch" {
  @ui_protocol.reset_bridge()
  let dark_tokens = @ui_dsl.ThemeTokens::dark()
  let mut saw_dark_keyword_color = false
  let mut saw_dark_plain_color = false
  let mut saw_monospace_span = false
  @ui_protocol.set_direct_sink(fn(cmd) {
    if cmd is @ui_protocol.Command::SetTextStyle(style~, ..) {
      if style.monospace {
        saw_monospace_span = true
      }
      if style.color == dark_tokens.border_focus {
        saw_dark_keyword_color = true
      }
      if style.color == dark_tokens.text_primary {
        saw_dark_plain_color = true
      }
    }
  })
  let theme_sig = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::light())
  let ed = @ui_editor.CodeEditorState::new(
    initial="let value = 42",
    language=@ui_editor.SyntaxLanguage::MoonBit,
  )
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.provide_theme(theme_sig, fn() {
      @ui_editor.code_editor(ed, read_only=true, test_id="themed-code")
    })
  })
  assert_true(saw_monospace_span)
  assert_eq(saw_dark_keyword_color, false)
  assert_eq(saw_dark_plain_color, false)

  theme_sig.set(dark_tokens)
  assert_true(saw_dark_keyword_color)
  assert_true(saw_dark_plain_color)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "code_editor multi-line downward drag selection via HeadlessApp, Ctrl+C copy, and blur clear" {
  @ui_protocol.reset_bridge()
  @ui_protocol.clear_clipboard_backend()
  let app = @engine_core.HeadlessApp::new(width=640, height=360)
  @ui_protocol.set_direct_sink(fn(cmd) { app.arena().apply_command(cmd) })

  let ed = @ui_editor.CodeEditorState::new(
    initial="let alpha = 1\nlet beta = 2\nlet gamma = 3",
    language=@ui_editor.SyntaxLanguage::MoonBit,
  )
  let outside_clicked = Ref(false)
  let outside_handler = @ui_protocol.register_handler(fn(_) {
    outside_clicked.val = true
  })
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let outside = @ui_dsl.row(
      width=@ui_protocol.Size::Px(200.0),
      height=@ui_protocol.Size::Px(40.0),
      test_id="outside-target",
      children=[@ui_dsl.text("Outside")],
    )
    @ui_protocol.emit_bind_event(
      outside.id(),
      @ui_protocol.EventKind::PointerDown,
      outside_handler,
    )
    @ui_dsl.column(
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      children=[
        @ui_editor.code_editor(
          ed,
          width=@ui_protocol.Size::Px(500.0),
          height=@ui_protocol.Size::Px(180.0),
          read_only=true,
          test_id="drag-code",
        ),
        outside,
      ],
    )
  })
  app.advance(ms=0.0)

  // ThemeTokens::light() defaults: space_sm = 8.0, font_sm = 13.0.
  // Code area starts at x = 8.0 (container pad) + 4.0 (row pad) + 36.0 (gutter) = 48.0.
  // Deterministic ASCII advance = 13.0 * 0.6 = 7.8 px; row stride = 13.0 * 1.25 + 2.0 + 2.0 = 20.25 px.
  let code_x0 : Float = 48.0
  let char_w : Float = 7.8
  let stride : Float = 20.25
  let line0_col2_x = code_x0 + (2.0 : Float) * char_w
  let line0_y : Float = 8.0 + 8.0
  let line2_col5_x = code_x0 + (5.0 : Float) * char_w
  let line2_y = (8.0 : Float) + (2.0 : Float) * stride + (8.0 : Float)

  // Hovering over code content resolves CursorIcon::Text.
  let _ = app.pointer_move(line0_col2_x, line0_y)
  assert_eq(app.resolved_cursor(), @ui_protocol.CursorIcon::Text)

  // Drag from line 0 col 2 to line 2 col 5.
  assert_true(app.pointer_down(line0_col2_x, line0_y))
  assert_true(app.pointer_move(line2_col5_x, line2_y))
  assert_true(app.pointer_up(line2_col5_x, line2_y))

  assert_true(ed.has_selection())
  assert_eq(ed.selected_text(), "t alpha = 1\nlet beta = 2\nlet g")

  // Ctrl+C copies the exact multi-line selected substring.
  assert_true(
    app.press_key(@ui_protocol.KEY_C, modifiers=@ui_protocol.KEY_MOD_CTRL),
  )
  assert_eq(
    @ui_protocol.clipboard_get_text(),
    "t alpha = 1\nlet beta = 2\nlet g",
  )

  // Clicking outside triggers FocusChange(focused=false) and clears the selection.
  assert_true(app.pointer_down(40.0, 200.0))
  assert_true(outside_clicked.val)
  assert_eq(ed.has_selection(), false)
  assert_eq(ed.selected_text(), "")

  @ui_protocol.unregister_handler(outside_handler)
  scope.dispose()
  @ui_protocol.set_focus_hook(None)
  @ui_protocol.set_text_hit_test_hook(None)
  @ui_protocol.set_async_task_hooks(None, None)
  @ui_protocol.clear_direct_sink()
}

///|
test "code_editor upward multi-line drag selection (line 2 -> line 0) and partial single-line drag" {
  @ui_protocol.reset_bridge()
  @ui_protocol.clear_clipboard_backend()
  let app = @engine_core.HeadlessApp::new(width=640, height=360)
  @ui_protocol.set_direct_sink(fn(cmd) { app.arena().apply_command(cmd) })

  let ed = @ui_editor.CodeEditorState::new(
    initial="let alpha = 1\nlet beta = 2\nlet gamma = 3",
    language=@ui_editor.SyntaxLanguage::MoonBit,
  )
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_editor.code_editor(
      ed,
      width=@ui_protocol.Size::Px(500.0),
      height=@ui_protocol.Size::Px(180.0),
      read_only=true,
      test_id="upward-code",
    )
  })
  app.advance(ms=0.0)

  let code_x0 : Float = 48.0
  let char_w : Float = 7.8
  let stride : Float = 20.25
  let line0_col2_x = code_x0 + (2.0 : Float) * char_w
  let line0_y : Float = 8.0 + 8.0
  let line2_col5_x = code_x0 + (5.0 : Float) * char_w
  let line2_y = (8.0 : Float) + (2.0 : Float) * stride + (8.0 : Float)

  // Drag UPWARD from line 2 col 5 to line 0 col 2.
  assert_true(app.pointer_down(line2_col5_x, line2_y))
  assert_true(app.pointer_move(line0_col2_x, line0_y))
  assert_true(app.pointer_up(line0_col2_x, line0_y))

  assert_true(ed.has_selection())
  assert_true(ed.primary_cursor().anchor > ed.primary_cursor().caret)
  assert_eq(ed.selected_text(), "t alpha = 1\nlet beta = 2\nlet g")

  // Partial single-line drag on line 1 ("let beta = 2"): col 4..8 -> "beta".
  let line1_y = (8.0 : Float) + stride + (8.0 : Float)
  let line1_col4_x = code_x0 + (4.0 : Float) * char_w
  let line1_col8_x = code_x0 + (8.0 : Float) * char_w
  assert_true(app.pointer_down(line1_col4_x, line1_y))
  assert_true(app.pointer_move(line1_col8_x, line1_y))
  assert_true(app.pointer_up(line1_col8_x, line1_y))
  assert_eq(ed.selected_text(), "beta")

  // Verify character-level SetTextSelection was applied in engine_core on selected spans
  // and cleared cleanly when selection clears.
  let mut active_sel_spans = 0
  for slot in 0..<app.arena().alive.length() {
    if app.arena().alive[slot] &&
      app.arena().selection_start[slot] != app.arena().selection_end[slot] {
      active_sel_spans += 1
    }
  }
  assert_true(active_sel_spans >= 1)

  ed.clear_selection()
  let mut after_clear_sel_spans = 0
  for slot in 0..<app.arena().alive.length() {
    if app.arena().alive[slot] &&
      app.arena().selection_start[slot] != app.arena().selection_end[slot] {
      after_clear_sel_spans += 1
    }
  }
  assert_eq(after_clear_sel_spans, 0)

  scope.dispose()
  @ui_protocol.set_focus_hook(None)
  @ui_protocol.set_text_hit_test_hook(None)
  @ui_protocol.set_async_task_hooks(None, None)
  @ui_protocol.clear_direct_sink()
}

///|
fn count_caret_draw_ops(app : @engine_core.HeadlessApp) -> Int32 {
  let mut count = 0
  for op in app.build_display_list() {
    if op is @engine_core.DisplayOp::FillRoundedRect(rect~, radius~, ..) &&
      radius == (0.0 : Float) &&
      rect.width == (1.0 : Float) &&
      rect.height > (0.0 : Float) {
      count = count + 1
    }
  }
  count
}

///|
test "code_editor editable caret visibility, arrow/Home/End/Shift/Delete navigation, and empty line caret" {
  @ui_protocol.reset_bridge()
  @ui_protocol.clear_clipboard_backend()
  let app = @engine_core.HeadlessApp::new(width=640, height=360)
  @ui_protocol.set_direct_sink(fn(cmd) { app.arena().apply_command(cmd) })

  let ed = @ui_editor.CodeEditorState::new(
    initial="let alpha = 1\n\nlet beta = 2",
    language=@ui_editor.SyntaxLanguage::MoonBit,
  )
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.column(
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      children=[
        @ui_editor.code_editor(
          ed,
          width=@ui_protocol.Size::Px(500.0),
          height=@ui_protocol.Size::Px(180.0),
          read_only=false,
          test_id="editable-code",
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Px(200.0),
          height=@ui_protocol.Size::Px(40.0),
          test_id="blur-target",
          children=[@ui_dsl.text("Blur")],
        ),
      ],
    )
  })
  app.advance(ms=0.0)

  // Before focusing, no caret beam is painted.
  assert_eq(count_caret_draw_ops(app), 0)

  // Single-click at line 0 col 4 ("let |alpha = 1"): focuses editor, places caret at 4,
  // does NOT select the whole line, and renders exactly 1 visible caret beam.
  let code_x0 : Float = 48.0
  let char_w : Float = 7.8
  let line0_y : Float = 16.0
  let col4_x = code_x0 + (4.0 : Float) * char_w
  assert_true(app.pointer_down(col4_x, line0_y))
  assert_true(app.pointer_up(col4_x, line0_y))
  assert_eq(ed.has_selection(), false)
  assert_eq(ed.primary_cursor().caret, 4)
  assert_eq(count_caret_draw_ops(app), 1)

  // Arrow Right / Left / Home / End navigation updates caret position and keeps exactly 1 visible caret.
  assert_true(app.press_key(@ui_protocol.KEY_RIGHT))
  assert_eq(ed.primary_cursor().caret, 5)
  assert_eq(count_caret_draw_ops(app), 1)

  assert_true(app.press_key(@ui_protocol.KEY_LEFT))
  assert_eq(ed.primary_cursor().caret, 4)

  assert_true(app.press_key(@ui_protocol.KEY_END))
  assert_eq(ed.primary_cursor().caret, 13)
  assert_eq(count_caret_draw_ops(app), 1)

  assert_true(app.press_key(@ui_protocol.KEY_HOME))
  assert_eq(ed.primary_cursor().caret, 0)
  assert_eq(count_caret_draw_ops(app), 1)

  // Move Down onto empty line 1 (offset 14): empty line renders its own visible caret beam!
  assert_true(app.press_key(@ui_protocol.KEY_DOWN))
  assert_eq(ed.primary_cursor().caret, 14)
  assert_eq(count_caret_draw_ops(app), 1)

  // Move Down onto line 2 (offset 15), then Shift+Right x3 selects "let", then Delete removes it.
  assert_true(app.press_key(@ui_protocol.KEY_DOWN))
  assert_eq(ed.primary_cursor().caret, 15)
  assert_true(
    app.press_key(@ui_protocol.KEY_RIGHT, modifiers=@ui_protocol.KEY_MOD_SHIFT),
  )
  assert_true(
    app.press_key(@ui_protocol.KEY_RIGHT, modifiers=@ui_protocol.KEY_MOD_SHIFT),
  )
  assert_true(
    app.press_key(@ui_protocol.KEY_RIGHT, modifiers=@ui_protocol.KEY_MOD_SHIFT),
  )
  assert_eq(ed.selected_text(), "let")
  assert_true(app.press_key(@ui_protocol.KEY_DELETE))
  assert_eq(ed.text(), "let alpha = 1\n\n beta = 2")
  assert_eq(ed.primary_cursor().caret, 15)

  // Forward Delete with collapsed caret deletes the space right after caret.
  assert_true(app.press_key(@ui_protocol.KEY_DELETE))
  assert_eq(ed.text(), "let alpha = 1\n\nbeta = 2")
  app.advance(ms=0.0)
  assert_eq(count_caret_draw_ops(app), 1)

  // Blurring hides the caret beam.
  app.arena().clear_focus()
  assert_eq(count_caret_draw_ops(app), 0)

  scope.dispose()
  @ui_protocol.set_focus_hook(None)
  @ui_protocol.set_text_hit_test_hook(None)
  @ui_protocol.set_async_task_hooks(None, None)
  @ui_protocol.clear_direct_sink()
}

///|
test "code_editor drag selection stays accurate after vertical scrolling and uses no full-line row fill" {
  @ui_protocol.reset_bridge()
  @ui_protocol.clear_clipboard_backend()
  let app = @engine_core.HeadlessApp::new(width=640, height=360)
  @ui_protocol.set_direct_sink(fn(cmd) { app.arena().apply_command(cmd) })

  let ed = @ui_editor.CodeEditorState::new(
    initial="let line0 = 0\nlet line1 = 1\nlet line2 = 2\nlet line3 = 3\nlet line4 = 4\nlet line5 = 5",
    language=@ui_editor.SyntaxLanguage::MoonBit,
  )
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_editor.code_editor(
      ed,
      width=@ui_protocol.Size::Px(400.0),
      height=@ui_protocol.Size::Px(72.0),
      read_only=true,
      test_id="scrolled-code",
    )
  })
  app.advance(ms=0.0)

  // Scroll down by 2 line strides (40.5 px) so line 2 is now at the top visible row.
  let stride : Float = 20.25
  assert_true(app.scroll(100.0, 30.0, 0.0, stride * (2.0 : Float)))
  app.advance(ms=0.0)

  // Drag from col 4 to col 9 on the top visible row (which is now line 2: "let line2 = 2").
  let code_x0 : Float = 48.0
  let char_w : Float = 7.8
  let top_vis_y : Float = 16.0
  let x_start = code_x0 + (4.0 : Float) * char_w
  let x_end = code_x0 + (9.0 : Float) * char_w
  assert_true(app.pointer_down(x_start, top_vis_y))
  assert_true(app.pointer_move(x_end, top_vis_y))
  assert_true(app.pointer_up(x_end, top_vis_y))
  assert_eq(ed.selected_text(), "line2")

  // Read-only editor never draws a caret beam even when focused.
  assert_eq(count_caret_draw_ops(app), 0)

  scope.dispose()
  @ui_protocol.set_focus_hook(None)
  @ui_protocol.set_text_hit_test_hook(None)
  @ui_protocol.set_async_task_hooks(None, None)
  @ui_protocol.clear_direct_sink()
}
