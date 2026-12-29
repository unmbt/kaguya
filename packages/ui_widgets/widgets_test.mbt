///|
test "button binds click event and cleans up handler on scope disposal" {
  @ui_protocol.reset_bridge()
  let bound_handlers : Array[@ui_protocol.HandlerId] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::BindEvent(handler_id~, ..) =>
        bound_handlers.push(handler_id)
      _ => ()
    }
  })

  let clicks : Ref[Int32] = Ref(0)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.button(
      "+1",
      variant=@ui_widgets.ButtonVariant::Primary,
      on_click=fn() { clicks.val = clicks.val + 1 },
    )
  })
  assert_true(bound_handlers.length() >= 1)
  let hid = bound_handlers[0]
  let click_evt = @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::Click,
    x=10.0,
    y=10.0,
    local_x=5.0,
    local_y=5.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
  assert_true(@ui_protocol.dispatch_event(hid, click_evt))
  assert_eq(clicks.val, 1)
  // Keyboard activation via ui_base::headless_button
  let enter_evt = @ui_protocol.EventFrame::Key(
    kind=@ui_protocol.EventKind::KeyDown,
    key_code=@ui_protocol.KEY_ENTER,
    modifiers=b'\x00',
    repeat=false,
  )
  assert_true(@ui_protocol.dispatch_event(hid, enter_evt))
  assert_eq(clicks.val, 2)

  scope.dispose()
  assert_true(!@ui_protocol.dispatch_event(hid, click_evt))
  @ui_protocol.clear_direct_sink()
}

///|
test "TextEditState supports Unicode selection, word jumps, clipboard, undo/redo, and read_only" {
  @ui_protocol.reset_bridge()
  let ed = @ui_widgets.TextEditState::new(initial="Hello 辉夜 World")
  assert_eq(ed.caret(), 14)
  assert_eq(ed.has_selection(), false)

  // Ctrl+Shift+Left selects "World", Ctrl+C copies it, Ctrl+X cuts it.
  let shift_ctrl = (@ui_protocol.KEY_MOD_SHIFT.to_int() |
  @ui_protocol.KEY_MOD_CTRL.to_int()).to_byte()
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_LEFT, shift_ctrl),
    @ui_widgets.TextKeyAction::CursorMoved,
  )
  assert_eq(ed.selected_text(), "World")
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_C, @ui_protocol.KEY_MOD_CTRL),
    @ui_widgets.TextKeyAction::Ignored,
  )
  assert_eq(@ui_protocol.clipboard_get_text(), "World")
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_X, @ui_protocol.KEY_MOD_CTRL),
    @ui_widgets.TextKeyAction::TextChanged,
  )
  assert_eq(ed.text(), "Hello 辉夜 ")

  // Type replacement + paste from clipboard.
  assert_true(ed.insert_text("MoonBit "))
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_V, @ui_protocol.KEY_MOD_CTRL),
    @ui_widgets.TextKeyAction::TextChanged,
  )
  assert_eq(ed.text(), "Hello 辉夜 MoonBit World")

  // Undo twice restores original text; Redo replays cleanly.
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_Z, @ui_protocol.KEY_MOD_CTRL),
    @ui_widgets.TextKeyAction::TextChanged,
  )
  assert_eq(ed.text(), "Hello 辉夜 MoonBit ")
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_Z, @ui_protocol.KEY_MOD_CTRL),
    @ui_widgets.TextKeyAction::TextChanged,
  )
  assert_eq(ed.text(), "Hello 辉夜 ")
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_Y, @ui_protocol.KEY_MOD_CTRL),
    @ui_widgets.TextKeyAction::TextChanged,
  )
  assert_eq(ed.text(), "Hello 辉夜 MoonBit ")
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_Z, shift_ctrl),
    @ui_widgets.TextKeyAction::TextChanged,
  )
  assert_eq(ed.text(), "Hello 辉夜 MoonBit World")

  // Single-line mode strips newlines and Enter emits Submit.
  assert_true(ed.insert_text("!\nignored"))
  assert_eq(ed.text(), "Hello 辉夜 MoonBit World!ignored")
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_ENTER, b'\x00'),
    @ui_widgets.TextKeyAction::Submit,
  )

  // read_only blocks edits/paste/undo while still permitting selection & copy.
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_A, @ui_protocol.KEY_MOD_CTRL, read_only=true),
    @ui_widgets.TextKeyAction::CursorMoved,
  )
  assert_eq(ed.selected_text(), "Hello 辉夜 MoonBit World!ignored")
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_BACKSPACE, b'\x00', read_only=true),
    @ui_widgets.TextKeyAction::Ignored,
  )
  assert_eq(ed.text(), "Hello 辉夜 MoonBit World!ignored")
}

///|
test "TextEditState multiline navigation preserves preferred column and supports Tab/Ctrl+Enter" {
  let ed = @ui_widgets.TextEditState::new(
    initial="abcdef\nxy\n123456",
    multiline=true,
  )
  assert_eq(ed.line_count(), 3)
  assert_eq(ed.line_col(), (2, 6))

  // Move up from col 6 -> line 1 clamps to col 2 ("xy") -> moving up again restores col 6 on line 0!
  ed.move_up()
  assert_eq(ed.line_col(), (1, 2))
  ed.move_up()
  assert_eq(ed.line_col(), (0, 6))

  // Shift+Down selects across lines; Enter inserts newline; Tab inserts 2 spaces; Ctrl+Enter submits.
  ed.move_home()
  assert_eq(ed.line_col(), (0, 0))
  ed.move_down(select=true)
  assert_eq(ed.selected_text(), "abcdef\n")
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_TAB, b'\x00'),
    @ui_widgets.TextKeyAction::TextChanged,
  )
  assert_eq(ed.text(), "  xy\n123456")
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_ENTER, b'\x00'),
    @ui_widgets.TextKeyAction::TextChanged,
  )
  assert_eq(ed.line_count(), 3)
  assert_eq(
    ed.handle_key(@ui_protocol.KEY_ENTER, @ui_protocol.KEY_MOD_CTRL),
    @ui_widgets.TextKeyAction::Submit,
  )
}

///|
test "VirtualListState handles 1,000,000 rows in Double precision with 0px anchor jump on dynamic row resize" {
  let state = @ui_widgets.VirtualListState::new(default_height=40.0)
  let total = 1_000_000
  assert_eq(state.total_height(total), 40_000_000.0)

  // Scroll deep into row 500,000 with 12.5px sub-row offset (beyond Float 24-bit integer ceiling!).
  state.set_scroll_y(20_000_012.5)
  assert_eq(state.scroll_y(), 20_000_012.5)
  assert_eq(state.anchor(), (500_000, 12.5))

  let (s1, e1, top1, _) = state.visible_window(total, 400.0, overscan=2)
  assert_eq(s1, 499_998)
  assert_true(e1 >= 500_010 && e1 <= 500_015)
  assert_eq(top1, 499_998.0 * 40.0)

  // Dynamically expand row #100 (above anchor 500,000) from 40px -> 160px (+120px):
  // scroll_y shifts by exact +120.0 while anchor stays pinned at (500_000, 12.5) — 0px visual jump!
  state.set_item_height(100, 160.0)
  assert_eq(state.scroll_y(), 20_000_132.5)
  assert_eq(state.anchor(), (500_000, 12.5))
  assert_eq(state.item_offset(500_000), 20_000_120.0)
  assert_eq(state.scroll_y() - state.item_offset(500_000), 12.5)

  // Dynamically resizing row #600,000 (below anchor) leaves scroll_y and anchor untouched!
  state.set_item_height(600_000, 200.0)
  assert_eq(state.scroll_y(), 20_000_132.5)
  assert_eq(state.anchor(), (500_000, 12.5))
}
