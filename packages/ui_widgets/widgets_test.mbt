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

///|
test "selectable_text uses exact hit_test_text hook, sets Text cursor, and coordinates single global selection" {
  @ui_protocol.reset_bridge()
  let latest_sel : Map[UInt32, (Int32, Int32, Int32)] = Map([])
  let latest_cursor : Map[UInt32, @ui_protocol.CursorIcon] = Map([])
  let node_handlers : Map[UInt32, @ui_protocol.HandlerId] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTextSelection(id~, caret~, sel_start~, sel_end~) =>
        latest_sel[id.value] = (caret, sel_start, sel_end)
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        if style.cursor is Some(c) {
          latest_cursor[id.value] = c
        }
      @ui_protocol.Command::BindEvent(id~, handler_id~, ..) =>
        node_handlers[id.value] = handler_id
      _ => ()
    }
  })
  // Exact hit-test hook returns distinct positions independent of hit_test_approx.
  @ui_protocol.set_text_hit_test_hook(
    Some(fn(_nid, lx, _ly) {
      if lx < (20.0 : Float) {
        Some(2)
      } else {
        Some(7)
      }
    }),
  )

  let t1_id : Ref[UInt32] = Ref(0U)
  let t2_id : Ref[UInt32] = Ref(0U)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let n1 = @ui_widgets.selectable_text("Hello World")
    let n2 = @ui_widgets.selectable_text("Second Line")
    t1_id.val = n1.id().value
    t2_id.val = n2.id().value
  })

  // Both selectable_text nodes must advertise the I-beam Text cursor.
  assert_eq(latest_cursor.get(t1_id.val), Some(@ui_protocol.CursorIcon::Text))
  assert_eq(latest_cursor.get(t2_id.val), Some(@ui_protocol.CursorIcon::Text))

  let h1 = node_handlers.get(t1_id.val).unwrap()
  let h2 = node_handlers.get(t2_id.val).unwrap()

  // Drag-select on t1 using exact hit_test_text indices (2..7).
  assert_true(
    @ui_protocol.dispatch_event(
      h1,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=10.0,
        y=5.0,
        local_x=10.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      h1,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=50.0,
        y=5.0,
        local_x=50.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      h1,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=50.0,
        y=5.0,
        local_x=50.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(latest_sel.get(t1_id.val), Some((7, 2, 7)))

  // Starting selection on t2 immediately clears t1's selection!
  assert_true(
    @ui_protocol.dispatch_event(
      h2,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=10.0,
        y=5.0,
        local_x=10.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      h2,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=50.0,
        y=5.0,
        local_x=50.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(latest_sel.get(t1_id.val), Some((7, 7, 7)))
  assert_eq(latest_sel.get(t2_id.val), Some((7, 2, 7)))

  // Blurring t2 clears its selection too.
  assert_true(
    @ui_protocol.dispatch_event(
      h2,
      @ui_protocol.EventFrame::Focus(focused=false),
    ),
  )
  assert_eq(latest_sel.get(t2_id.val), Some((7, 7, 7)))

  scope.dispose()
  @ui_protocol.set_text_hit_test_hook(None)
  @ui_protocol.clear_direct_sink()
}

///|
test "button supports reactive disabled_when, primary outward wave, hover, and secondary inner ripple" {
  @ui_protocol.reset_bridge()
  let visuals : Array[(UInt32, @ui_protocol.VisualStyle)] = []
  let transitions : Array[(UInt32, @ui_protocol.Transition)] = []
  let semantics : Map[UInt32, UInt32] = Map([])
  let node_handlers : Map[UInt32, @ui_protocol.HandlerId] = Map([])
  let children_of : Map[UInt32, Array[UInt32]] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        visuals.push((id.value, style))
      @ui_protocol.Command::SetTransition(id~, transition~, ..) =>
        transitions.push((id.value, transition))
      @ui_protocol.Command::SetSemantics(id~, props~) =>
        if props.state_bits is Some(bits) {
          semantics[id.value] = bits
        }
      @ui_protocol.Command::BindEvent(id~, handler_id~, ..) =>
        node_handlers[id.value] = handler_id
      @ui_protocol.Command::InsertChild(parent~, child~, ..) =>
        match children_of.get(parent.value) {
          Some(arr) => arr.push(child.value)
          None => children_of[parent.value] = [child.value]
        }
      _ => ()
    }
  })

  let locked = @ui_reactive.use_signal(true)
  let primary_clicks : Ref[Int32] = Ref(0)
  let secondary_clicks : Ref[Int32] = Ref(0)
  let primary_id : Ref[UInt32] = Ref(0U)
  let secondary_id : Ref[UInt32] = Ref(0U)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let p = @ui_widgets.button(
      "Save",
      variant=@ui_widgets.ButtonVariant::Primary,
      disabled_when=fn() { locked.get() },
      on_click=fn() { primary_clicks.val = primary_clicks.val + 1 },
    )
    let s = @ui_widgets.button(
      "Cancel",
      variant=@ui_widgets.ButtonVariant::Secondary,
      on_click=fn() { secondary_clicks.val = secondary_clicks.val + 1 },
    )
    primary_id.val = p.id().value
    secondary_id.val = s.id().value
  })

  let latest_visual = fn(nid : UInt32) -> @ui_protocol.VisualStyle {
    let mut found = @ui_protocol.VisualStyle::empty()
    for entry in visuals {
      if entry.0 == nid {
        found = entry.1
      }
    }
    found
  }

  // While locked == true: dimmed, NotAllowed cursor, A11Y_STATE_DISABLED set, click blocked.
  let v_locked = latest_visual(primary_id.val)
  assert_eq(v_locked.opacity, Some((0.5 : Float)))
  assert_eq(v_locked.cursor, Some(@ui_protocol.CursorIcon::NotAllowed))
  assert_true(
    (semantics.get(primary_id.val).unwrap() & @ui_protocol.A11Y_STATE_DISABLED) !=
    0U,
  )

  let hp = node_handlers.get(primary_id.val).unwrap()
  let click_evt = @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::Click,
    x=10.0,
    y=10.0,
    local_x=10.0,
    local_y=10.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
  assert_true(@ui_protocol.dispatch_event(hp, click_evt))
  assert_eq(primary_clicks.val, 0)

  // Unlock reactively: opacity -> 1.0, cursor -> Pointer, A11Y_STATE_DISABLED cleared.
  locked.set(false)
  let v_unlocked = latest_visual(primary_id.val)
  assert_eq(v_unlocked.opacity, Some((1.0 : Float)))
  assert_eq(v_unlocked.cursor, Some(@ui_protocol.CursorIcon::Pointer))
  assert_eq(
    semantics.get(primary_id.val).unwrap() & @ui_protocol.A11Y_STATE_DISABLED,
    0U,
  )

  // Hover shifts Primary bg to accent_hover.
  let t = @ui_dsl.use_theme_peek()
  assert_true(
    @ui_protocol.dispatch_event(
      hp,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerEnter,
        x=10.0,
        y=10.0,
        local_x=10.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(latest_visual(primary_id.val).bg_color, Some(t.accent_hover))

  // Clicking unlocked Primary button fires on_click AND emits crisp outward shadow wave (blur 0, spread 0 -> 5.5).
  let vis_before = visuals.length()
  assert_true(@ui_protocol.dispatch_event(hp, click_evt))
  assert_eq(primary_clicks.val, 1)
  let mut saw_wave_start = false
  let mut saw_wave_end = false
  for i in vis_before..<visuals.length() {
    if visuals[i].0 == primary_id.val && visuals[i].1.shadow is Some(sh) {
      if sh.blur == (0.0 : Float) &&
        sh.spread == (0.0 : Float) &&
        sh.color.a > b'\x00' {
        saw_wave_start = true
      }
      if sh.blur == (0.0 : Float) &&
        sh.spread == (5.5 : Float) &&
        sh.color.a == b'\x00' {
        saw_wave_end = true
      }
    }
  }
  assert_true(saw_wave_start)
  assert_true(saw_wave_end)
  // Primary button only has its label child (no inner ripple overlay child).
  assert_eq(children_of.get(primary_id.val).unwrap().length(), 1)

  // Secondary button keeps inner ripple overlay child with pointer_events_none=true and opacity 1.0 trigger.
  let sec_children = children_of.get(secondary_id.val).unwrap()
  assert_eq(sec_children.length(), 2)
  let ripple_id = sec_children[1]
  let mut saw_pe_none = false
  for entry in visuals {
    if entry.0 == ripple_id && entry.1.pointer_events_none == Some(true) {
      saw_pe_none = true
    }
  }
  assert_true(saw_pe_none)

  let vis_before_sec = visuals.length()
  let hs = node_handlers.get(secondary_id.val).unwrap()
  assert_true(@ui_protocol.dispatch_event(hs, click_evt))
  assert_eq(secondary_clicks.val, 1)
  let mut saw_ripple_full_opacity = false
  for i in vis_before_sec..<visuals.length() {
    if visuals[i].0 == ripple_id && visuals[i].1.opacity == Some((1.0 : Float)) {
      saw_ripple_full_opacity = true
    }
  }
  assert_true(saw_ripple_full_opacity)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "text_input and text_area support hover/focus glow, exact hit_test_text drag selection, and blur clear" {
  @ui_protocol.reset_bridge()
  let latest_visual : Map[UInt32, @ui_protocol.VisualStyle] = Map([])
  let latest_sel : Map[UInt32, (Int32, Int32, Int32)] = Map([])
  let node_handlers : Map[UInt32, @ui_protocol.HandlerId] = Map([])
  let text_nodes : Array[UInt32] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Text,
        ..
      ) => text_nodes.push(id.value)
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        latest_visual[id.value] = style
      @ui_protocol.Command::SetTextSelection(id~, caret~, sel_start~, sel_end~) =>
        latest_sel[id.value] = (caret, sel_start, sel_end)
      @ui_protocol.Command::BindEvent(id~, handler_id~, ..) =>
        node_handlers[id.value] = handler_id
      _ => ()
    }
  })
  @ui_protocol.set_text_hit_test_hook(
    Some(fn(_nid, lx, _ly) {
      if lx < (25.0 : Float) {
        Some(1)
      } else {
        Some(6)
      }
    }),
  )

  let val = @ui_reactive.use_signal("Hello Kaguya")
  let area_val = @ui_reactive.use_signal("Line 1\nLine 2")
  let input_id : Ref[UInt32] = Ref(0U)
  let area_id : Ref[UInt32] = Ref(0U)
  let sel_text_id : Ref[UInt32] = Ref(0U)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let inp = @ui_widgets.text_input(val, placeholder="Type...")
    let area = @ui_widgets.text_area(area_val, placeholder="Notes...")
    let st = @ui_widgets.selectable_text("Other selectable")
    input_id.val = inp.id().value
    area_id.val = area.id().value
    sel_text_id.val = st.id().value
  })

  let t = @ui_dsl.use_theme_peek()
  let input_text_id = text_nodes[0]
  let h_inp = node_handlers.get(input_id.val).unwrap()
  let h_area = node_handlers.get(area_id.val).unwrap()
  let h_st = node_handlers.get(sel_text_id.val).unwrap()

  // Initial visual state: 1px border, Text cursor, zero-alpha shadow.
  let v0 = latest_visual.get(input_id.val).unwrap()
  assert_eq(v0.border_width, Some((1.0 : Float)))
  assert_eq(v0.border_color, Some(t.border))
  assert_eq(v0.cursor, Some(@ui_protocol.CursorIcon::Text))
  assert_eq(v0.shadow.unwrap().color.a, b'\x00')

  // Hover highlights border to accent_hover without changing border width.
  assert_true(
    @ui_protocol.dispatch_event(
      h_inp,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerEnter,
        x=20.0,
        y=10.0,
        local_x=20.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  let v_hov = latest_visual.get(input_id.val).unwrap()
  assert_eq(v_hov.border_color, Some(t.accent_hover))
  assert_eq(v_hov.border_width, Some((1.0 : Float)))

  // Focus highlights border to border_focus AND emits Naive UI focus glow shadow.
  assert_true(
    @ui_protocol.dispatch_event(
      h_inp,
      @ui_protocol.EventFrame::Focus(focused=true),
    ),
  )
  let v_foc = latest_visual.get(input_id.val).unwrap()
  assert_eq(v_foc.border_color, Some(t.border_focus))
  assert_eq(v_foc.border_width, Some((1.0 : Float)))
  let glow = v_foc.shadow.unwrap()
  assert_eq(glow.blur, (4.0 : Float))
  assert_eq(glow.spread, (2.0 : Float))
  assert_true(glow.color.a > b'\x00')

  // Drag selection in text_input uses hit_test_text and survives trailing synthetic Click.
  assert_true(
    @ui_protocol.dispatch_event(
      h_inp,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=20.0,
        y=10.0,
        local_x=20.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      h_inp,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=80.0,
        y=10.0,
        local_x=80.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      h_inp,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=80.0,
        y=10.0,
        local_x=80.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      h_inp,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=80.0,
        y=10.0,
        local_x=80.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(latest_sel.get(input_text_id), Some((6, 1, 6)))

  // Selecting in selectable_text clears text_input's active selection!
  assert_true(
    @ui_protocol.dispatch_event(
      h_st,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=10.0,
        y=5.0,
        local_x=10.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(latest_sel.get(input_text_id), Some((6, 6, 6)))

  // Blur + PointerLeave clears focus glow and restores default border on text_input.
  assert_true(
    @ui_protocol.dispatch_event(
      h_inp,
      @ui_protocol.EventFrame::Focus(focused=false),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      h_inp,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerLeave,
        x=0.0,
        y=0.0,
        local_x=0.0,
        local_y=0.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  let v_blur = latest_visual.get(input_id.val).unwrap()
  assert_eq(v_blur.border_color, Some(t.border))
  assert_eq(v_blur.shadow.unwrap().color.a, b'\x00')
  assert_eq(v_blur.shadow.unwrap().blur, (0.0 : Float))

  // text_area also emits focus glow on focus and clears glow on blur.
  assert_true(
    @ui_protocol.dispatch_event(
      h_area,
      @ui_protocol.EventFrame::Focus(focused=true),
    ),
  )
  let va_foc = latest_visual.get(area_id.val).unwrap()
  assert_eq(va_foc.border_color, Some(t.border_focus))
  assert_true(va_foc.shadow.unwrap().color.a > b'\x00')
  assert_true(
    @ui_protocol.dispatch_event(
      h_area,
      @ui_protocol.EventFrame::Focus(focused=false),
    ),
  )
  assert_eq(
    latest_visual.get(area_id.val).unwrap().shadow.unwrap().color.a,
    b'\x00',
  )

  scope.dispose()
  @ui_protocol.set_text_hit_test_hook(None)
  @ui_protocol.clear_direct_sink()
}

///|
test "Primary and Danger buttons emit crisp blur=0 spread 0->5.5 outward wave, adapt to theme, and replay on rapid clicks" {
  @ui_protocol.reset_bridge()
  let cmd_log : Array[@ui_protocol.Command] = []
  let node_handlers : Map[UInt32, @ui_protocol.HandlerId] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    cmd_log.push(cmd)
    match cmd {
      @ui_protocol.Command::BindEvent(id~, handler_id~, ..) =>
        node_handlers[id.value] = handler_id
      _ => ()
    }
  })

  let theme_sig = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())
  let primary_id : Ref[UInt32] = Ref(0U)
  let danger_id : Ref[UInt32] = Ref(0U)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.provide_theme(theme_sig, fn() {
      let p = @ui_widgets.button(
        "Deploy",
        variant=@ui_widgets.ButtonVariant::Primary,
      )
      let d = @ui_widgets.button(
        "Delete",
        variant=@ui_widgets.ButtonVariant::Danger,
      )
      primary_id.val = p.id().value
      danger_id.val = d.id().value
      @ui_dsl.row(children=[p, d])
    })
  })

  let click_evt = @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::Click,
    x=20.0,
    y=14.0,
    local_x=20.0,
    local_y=14.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
  let hp = node_handlers.get(primary_id.val).unwrap()
  let hd = node_handlers.get(danger_id.val).unwrap()

  let assert_wave_sequence = fn(
    start_idx : Int32,
    nid : UInt32,
    expected_rgb : @ui_protocol.Color,
    expected_alpha : Double,
  ) -> Unit raise {
    let expected_a = (expected_alpha * 255.0 + 0.5).to_int().to_byte()
    let mut stage = 0
    for i in start_idx..<cmd_log.length() {
      match cmd_log[i] {
        @ui_protocol.Command::SetTransition(
          id~,
          transition=@ui_protocol.Transition::Instant,
          ..
        ) if id.value == nid && stage == 0 => stage = 1
        @ui_protocol.Command::SetVisualStyle(id~, style~) if id.value == nid &&
          stage == 1 => {
          let sh = style.shadow.unwrap()
          assert_eq(sh.offset_x, (0.0 : Float))
          assert_eq(sh.offset_y, (0.0 : Float))
          assert_eq(sh.blur, (0.0 : Float))
          assert_eq(sh.spread, (0.0 : Float))
          assert_eq(sh.color.r, expected_rgb.r)
          assert_eq(sh.color.g, expected_rgb.g)
          assert_eq(sh.color.b, expected_rgb.b)
          assert_eq(sh.color.a, expected_a)
          stage = 2
        }
        @ui_protocol.Command::SetTransition(
          id~,
          transition=@ui_protocol.Transition::Tween(
            duration_ms=600.0,
            easing=@ui_protocol.Easing::EaseOut,
          ),
          ..
        ) if id.value == nid && stage == 2 => stage = 3
        @ui_protocol.Command::SetVisualStyle(id~, style~) if id.value == nid &&
          stage == 3 => {
          let sh = style.shadow.unwrap()
          assert_eq(sh.offset_x, (0.0 : Float))
          assert_eq(sh.offset_y, (0.0 : Float))
          assert_eq(sh.blur, (0.0 : Float))
          assert_eq(sh.spread, (5.5 : Float))
          assert_eq(sh.color.r, expected_rgb.r)
          assert_eq(sh.color.g, expected_rgb.g)
          assert_eq(sh.color.b, expected_rgb.b)
          assert_eq(sh.color.a, b'\x00')
          stage = 4
        }
        @ui_protocol.Command::SetTransition(
          id~,
          transition=@ui_protocol.Transition::Tween(
            duration_ms=200.0,
            easing=@ui_protocol.Easing::EaseInOut,
          ),
          ..
        ) if id.value == nid && stage == 4 => stage = 5
        _ => ()
      }
    }
    assert_eq(stage, 5)
  }

  // Dark theme: Primary first click + rapid second click both emit full Instant(0) -> Tween(600ms, 5.5) wave at alpha=0.82.
  let dark = @ui_dsl.ThemeTokens::dark()
  let idx1 = cmd_log.length()
  assert_true(@ui_protocol.dispatch_event(hp, click_evt))
  assert_wave_sequence(idx1, primary_id.val, dark.accent_primary, 0.82)

  let idx2 = cmd_log.length()
  assert_true(@ui_protocol.dispatch_event(hp, click_evt))
  assert_wave_sequence(idx2, primary_id.val, dark.accent_primary, 0.82)

  // Danger button in dark theme emits danger color wave at alpha=0.82.
  let idx3 = cmd_log.length()
  assert_true(@ui_protocol.dispatch_event(hd, click_evt))
  assert_wave_sequence(idx3, danger_id.val, dark.danger, 0.82)

  // Switching to light theme adapts wave opacity cleanly to 0.65.
  let light = @ui_dsl.ThemeTokens::light()
  theme_sig.set(light)
  let idx4 = cmd_log.length()
  assert_true(@ui_protocol.dispatch_event(hp, click_evt))
  assert_wave_sequence(idx4, primary_id.val, light.accent_primary, 0.65)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "scroll_view, virtual_list, and virtual_list_dynamic forward scrollbar_mode and sync absolute scroll_y" {
  @ui_protocol.reset_bridge()
  let layout_modes : Map[UInt32, @ui_protocol.ScrollbarMode] = Map([])
  let scroll_handlers : Map[UInt32, @ui_protocol.HandlerId] = Map([])
  let latest_desc : Map[UInt32, String] = Map([])
  let rendered_fixed : Array[Int32] = []
  let rendered_overlay : Array[Int32] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        if style.scrollbar_mode is Some(m) {
          layout_modes[id.value] = m
        }
      @ui_protocol.Command::BindEvent(
        id~,
        kind=@ui_protocol.EventKind::Scroll,
        handler_id~,
      ) => scroll_handlers[id.value] = handler_id
      @ui_protocol.Command::SetSemantics(id~, props~) =>
        if props.description is Some(desc) {
          latest_desc[id.value] = desc
        }
      _ => ()
    }
  })

  let fixed_state = @ui_widgets.VirtualListState::new(default_height=40.0)
  let sv_default_id : Ref[UInt32] = Ref(0U)
  let sv_fixed_id : Ref[UInt32] = Ref(0U)
  let vl_fixed_id : Ref[UInt32] = Ref(0U)
  let vl_overlay_id : Ref[UInt32] = Ref(0U)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let sv_def = @ui_widgets.scroll_view(children=[@ui_dsl.text("A")])
    let sv_fix = @ui_widgets.scroll_view(
      scrollbar_mode=@ui_protocol.ScrollbarMode::Fixed,
      children=[@ui_dsl.text("B")],
    )
    let vl_fix = @ui_widgets.virtual_list_dynamic(
      fn() { 100 },
      state=fixed_state,
      viewport_height=200.0,
      overscan=2,
      scrollbar_mode=@ui_protocol.ScrollbarMode::Fixed,
      fn(idx) {
        rendered_fixed.push(idx)
        @ui_dsl.text("Fixed #\{idx}")
      },
    )
    let vl_ov = @ui_widgets.virtual_list(
      fn() { 100 },
      item_height=40.0,
      viewport_height=200.0,
      overscan=2,
      scrollbar_mode=@ui_protocol.ScrollbarMode::Overlay,
      fn(idx) {
        rendered_overlay.push(idx)
        @ui_dsl.text("Overlay #\{idx}")
      },
    )
    sv_default_id.val = sv_def.id().value
    sv_fixed_id.val = sv_fix.id().value
    vl_fixed_id.val = vl_fix.id().value
    vl_overlay_id.val = vl_ov.id().value
  })

  // Scrollbar modes are forwarded accurately to Scroll nodes.
  assert_eq(
    layout_modes.get(sv_default_id.val),
    Some(@ui_protocol.ScrollbarMode::Overlay),
  )
  assert_eq(
    layout_modes.get(sv_fixed_id.val),
    Some(@ui_protocol.ScrollbarMode::Fixed),
  )
  assert_eq(
    layout_modes.get(vl_fixed_id.val),
    Some(@ui_protocol.ScrollbarMode::Fixed),
  )
  assert_eq(
    layout_modes.get(vl_overlay_id.val),
    Some(@ui_protocol.ScrollbarMode::Overlay),
  )

  // Initial window starts at 0..7 (5 visible + 2 overscan).
  assert_eq(fixed_state.scroll_y(), 0.0)
  assert_eq(
    latest_desc.get(vl_fixed_id.val),
    Some("window=0..7 total=100 can_scroll_y=true"),
  )

  // Simulating scrollbar thumb drag / track jump uses absolute `scroll_y` (not incremental `dy`),
  // preventing drift even when `dy` does not match `scroll_y - prev_y`.
  let h_fixed = scroll_handlers.get(vl_fixed_id.val).unwrap()
  rendered_fixed.clear()
  assert_true(
    @ui_protocol.dispatch_event(
      h_fixed,
      @ui_protocol.EventFrame::Scroll(
        dx=0.0,
        dy=15.0,
        scroll_x=0.0,
        scroll_y=2000.0,
      ),
    ),
  )
  assert_eq(fixed_state.scroll_y(), 2000.0)
  assert_eq(fixed_state.anchor(), (50, 0.0))
  assert_eq(
    latest_desc.get(vl_fixed_id.val),
    Some("window=48..57 total=100 can_scroll_y=true"),
  )
  assert_true(rendered_fixed.contains(50))
  assert_true(rendered_fixed.contains(54))

  // Overshooting `scroll_y` beyond `total_h - viewport_height` (4000 - 200 = 3800) clamps cleanly.
  assert_true(
    @ui_protocol.dispatch_event(
      h_fixed,
      @ui_protocol.EventFrame::Scroll(
        dx=0.0,
        dy=9999.0,
        scroll_x=0.0,
        scroll_y=9999.0,
      ),
    ),
  )
  assert_eq(fixed_state.scroll_y(), 3800.0)
  assert_eq(
    latest_desc.get(vl_fixed_id.val),
    Some("window=93..100 total=100 can_scroll_y=true"),
  )

  // Overlay `virtual_list` also syncs visible window immediately on absolute `scroll_y` drag.
  let h_overlay = scroll_handlers.get(vl_overlay_id.val).unwrap()
  rendered_overlay.clear()
  assert_true(
    @ui_protocol.dispatch_event(
      h_overlay,
      @ui_protocol.EventFrame::Scroll(
        dx=0.0,
        dy=0.0,
        scroll_x=0.0,
        scroll_y=1200.0,
      ),
    ),
  )
  assert_eq(
    latest_desc.get(vl_overlay_id.val),
    Some("window=28..37 total=100 can_scroll_y=true"),
  )
  assert_true(rendered_overlay.contains(30))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
