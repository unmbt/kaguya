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

///|
test "text_input end-of-text click places caret at end, fills viewport width so caret is never clipped, and respects prefix rect offset" {
  @ui_protocol.reset_bridge()
  let latest_sel : Map[UInt32, (Int32, Int32, Int32)] = Map([])
  let layout_widths : Map[UInt32, @ui_protocol.Size] = Map([])
  let node_handlers : Map[UInt32, @ui_protocol.HandlerId] = Map([])
  let layout_handlers : Map[UInt32, @ui_protocol.HandlerId] = Map([])
  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let text_nodes : Array[UInt32] = []
  let focused_ids : Array[UInt32] = []
  let hit_xs : Array[Float] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Text,
        ..
      ) => text_nodes.push(id.value)
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        if style.width is Some(w) {
          layout_widths[id.value] = w
        }
      @ui_protocol.Command::SetTextSelection(id~, caret~, sel_start~, sel_end~) =>
        latest_sel[id.value] = (caret, sel_start, sel_end)
      @ui_protocol.Command::BindEvent(
        id~,
        kind=@ui_protocol.EventKind::LayoutChanged,
        handler_id~,
      ) => layout_handlers[id.value] = handler_id
      @ui_protocol.Command::BindEvent(id~, handler_id~, ..) =>
        node_handlers[id.value] = handler_id
      _ => ()
    }
  })
  @ui_protocol.set_focus_hook(Some(fn(nid) { focused_ids.push(nid.value) }))
  @ui_protocol.set_text_hit_test_hook(
    Some(fn(_nid, lx, _ly) {
      hit_xs.push(lx)
      if lx > (50.0 : Float) {
        Some(999)
      } else if lx <= (0.0 : Float) {
        Some(0)
      } else {
        Some(2)
      }
    }),
  )

  let val = @ui_reactive.use_signal("Hello")
  let empty_val = @ui_reactive.use_signal("")
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.text_input(
      val,
      placeholder="Search...",
      prefix=fn() { @ui_dsl.text("🔍") },
      test_id="prefixed-inp",
    )
    let _ = @ui_widgets.text_input(
      empty_val,
      placeholder="Empty input...",
      test_id="empty-inp",
    )
  })

  let inp_id = id_by_tid.get("prefixed-inp").unwrap().value
  let empty_id = id_by_tid.get("empty-inp").unwrap().value
  let inp_text_id = text_nodes[0]
  let empty_text_id = text_nodes[2]

  // text_node MUST be wider than its viewport (`Px >= 512`) so TextOverflow::Clip never clips the
  // end-of-text caret and Transform2D horizontal scrolling can reveal overflowing single-line text.
  assert_true(
    match layout_widths.get(inp_text_id) {
      Some(@ui_protocol.Size::Px(w)) => w >= (512.0 : Float)
      _ => false
    },
  )
  assert_true(
    match layout_widths.get(empty_text_id) {
      Some(@ui_protocol.Size::Px(w)) => w >= (512.0 : Float)
      _ => false
    },
  )

  // Simulate post-layout rects where prefix shifts text_viewport to x=44 inside container x=10 (offset = 34px).
  let inp_layout_h = layout_handlers.get(inp_id).unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      inp_layout_h,
      @ui_protocol.EventFrame::LayoutChanged(
        x=10.0,
        y=20.0,
        width=240.0,
        height=34.0,
      ),
    ),
  )
  // Find viewport's layout handler (distinct from inp_id and empty_id).
  layout_handlers.each(fn(nid, hid) {
    if nid != inp_id && nid != empty_id {
      let _ = @ui_protocol.dispatch_event(
        hid,
        @ui_protocol.EventFrame::LayoutChanged(
          x=44.0,
          y=27.0,
          width=190.0,
          height=20.0,
        ),
      )
    }
  })

  // Click far right after text end (local_x=200): rel_x = 200 - 34 = 166 > 50 -> clamped cleanly to end (5)!
  let h_inp = node_handlers.get(inp_id).unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      h_inp,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=210.0,
        y=34.0,
        local_x=200.0,
        local_y=14.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(hit_xs[0], (166.0 : Float))
  assert_eq(latest_sel.get(inp_text_id), Some((5, 5, 5)))
  assert_true(focused_ids.contains(inp_id))

  // Click anywhere in empty input focuses it and positions caret cleanly at 0.
  let h_empty = node_handlers.get(empty_id).unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      h_empty,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=180.0,
        y=34.0,
        local_x=180.0,
        local_y=14.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(latest_sel.get(empty_text_id), Some((0, 0, 0)))
  assert_true(focused_ids.contains(empty_id))

  scope.dispose()
  @ui_protocol.set_text_hit_test_hook(None)
  @ui_protocol.set_focus_hook(None)
  @ui_protocol.clear_direct_sink()
}

///|
test "text_input Naive UI parity: size, status, round, clearable, show_password_on, loading, max_length, show_count, allow_input, callbacks, input_group, input_pair" {
  @ui_protocol.reset_bridge()
  let latest_visual : Map[UInt32, @ui_protocol.VisualStyle] = Map([])
  let latest_height : Map[UInt32, @ui_protocol.Size] = Map([])
  let latest_margin : Map[UInt32, @ui_protocol.Edge] = Map([])
  let latest_text : Map[UInt32, String] = Map([])
  let latest_sem : Map[UInt32, UInt32] = Map([])
  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let text_nodes : Array[UInt32] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Text,
        ..
      ) => text_nodes.push(id.value)
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        latest_visual[id.value] = style
      @ui_protocol.Command::SetLayoutStyle(id~, style~) => {
        if style.height is Some(h) {
          latest_height[id.value] = h
        }
        if style.margin is Some(m) {
          latest_margin[id.value] = m
        }
      }
      @ui_protocol.Command::SetText(id~, content~) =>
        latest_text[id.value] = content
      @ui_protocol.Command::SetSemantics(id~, props~) =>
        if props.state_bits is Some(bits) {
          latest_sem[id.value] = bits
        }
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      _ => ()
    }
  })

  let digits = @ui_reactive.use_signal("12")
  let pw_click = @ui_reactive.use_signal("abc")
  let pw_hold = @ui_reactive.use_signal("xyz")
  let pair_start = @ui_reactive.use_signal("10")
  let pair_end = @ui_reactive.use_signal("20")
  let host_val = @ui_reactive.use_signal("kaguya")
  let input_events : Array[String] = []
  let focus_count : Ref[Int32] = Ref(0)
  let blur_count : Ref[Int32] = Ref(0)
  let clear_count : Ref[Int32] = Ref(0)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.text_input(
      digits,
      size=@ui_widgets.InputSize::Small,
      status=@ui_widgets.InputStatus::Error,
      round=true,
      clearable=true,
      loading=true,
      max_length=4,
      show_count=true,
      allow_input=fn(s) {
        for ch in s {
          if ch < '0' || ch > '9' {
            return false
          }
        }
        true
      },
      test_id="ni-digits",
      on_input=fn(s) { input_events.push(s) },
      on_focus=fn() { focus_count.val = focus_count.val + 1 },
      on_blur=fn() { blur_count.val = blur_count.val + 1 },
      on_clear=fn() { clear_count.val = clear_count.val + 1 },
    )
    let _ = @ui_widgets.text_input(
      pw_click,
      secret=true,
      show_password_on=@ui_widgets.PasswordToggleMode::Click,
      size=@ui_widgets.InputSize::Large,
      status=@ui_widgets.InputStatus::Warning,
      test_id="ni-pw-click",
    )
    let _ = @ui_widgets.text_input(
      pw_hold,
      secret=true,
      show_password_on=@ui_widgets.PasswordToggleMode::Mousedown,
      test_id="ni-pw-hold",
    )
    let _ = @ui_widgets.input_group(
      [
        @ui_widgets.input_group_label("https://", test_id="ni-grp-pre"),
        @ui_widgets.text_input(host_val, test_id="ni-grp-inp"),
        @ui_widgets.input_group_label(".dev", test_id="ni-grp-suf"),
      ],
      test_id="ni-grp",
    )
    let _ = @ui_widgets.input_pair(
      pair_start,
      pair_end,
      clearable=true,
      round=true,
      status=@ui_widgets.InputStatus::Warning,
      test_id="ni-pair",
    )
  })

  let t = @ui_dsl.use_theme_peek()
  let dig_id = id_by_tid.get("ni-digits").unwrap().value
  let pwc_id = id_by_tid.get("ni-pw-click").unwrap().value
  let pwh_id = id_by_tid.get("ni-pw-hold").unwrap().value

  // Sizes: Small=28, Medium=34, Large=40
  assert_eq(latest_height.get(dig_id), Some(@ui_protocol.Size::Px(28.0)))
  assert_eq(latest_height.get(pwh_id), Some(@ui_protocol.Size::Px(34.0)))
  assert_eq(latest_height.get(pwc_id), Some(@ui_protocol.Size::Px(40.0)))

  // Round pill radius=999, Error border=danger + A11Y_STATE_INVALID, Warning border=warning
  assert_eq(latest_visual.get(dig_id).unwrap().radius, Some((999.0 : Float)))
  assert_eq(latest_visual.get(dig_id).unwrap().border_color, Some(t.danger))
  assert_true(
    (latest_sem.get(dig_id).unwrap() & @ui_protocol.A11Y_STATE_INVALID) != 0U,
  )
  assert_eq(latest_visual.get(pwc_id).unwrap().border_color, Some(t.warning))

  // Loading indicator and character count mounted
  assert_true(id_by_tid.contains("ni-digits-loading"))
  let count_id = id_by_tid.get("ni-digits-count").unwrap().value
  assert_eq(latest_text.get(count_id), Some("2 / 4"))

  // allow_input rejects letters, accepts digits, and max_length=4 truncates overflow
  let h_dig_txt = handlers
    .get((dig_id, @ui_protocol.EventKind::TextInput.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      h_dig_txt,
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::TextInput,
        content="ab",
      ),
    ),
  )
  assert_eq(digits.peek(), "12")
  assert_eq(input_events.length(), 0)
  assert_true(
    @ui_protocol.dispatch_event(
      h_dig_txt,
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::TextInput,
        content="3456",
      ),
    ),
  )
  assert_eq(digits.peek(), "1234")
  assert_eq(latest_text.get(count_id), Some("4 / 4"))
  assert_eq(input_events, ["1234"])

  // Focus + blur callbacks and clearable button lifecycle
  let h_dig_foc = handlers
    .get((dig_id, @ui_protocol.EventKind::FocusChange.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      h_dig_foc,
      @ui_protocol.EventFrame::Focus(focused=true),
    ),
  )
  assert_eq(focus_count.val, 1)
  let clear_id = id_by_tid.get("ni-digits-clear").unwrap().value
  let h_clr = handlers
    .get((clear_id, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      h_clr,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=0.0,
        y=0.0,
        local_x=0.0,
        local_y=0.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(digits.peek(), "")
  assert_eq(clear_count.val, 1)
  assert_eq(input_events, ["1234", ""])
  assert_true(
    @ui_protocol.dispatch_event(
      h_dig_foc,
      @ui_protocol.EventFrame::Focus(focused=false),
    ),
  )
  assert_eq(blur_count.val, 1)

  // PasswordToggleMode::Click reveals and re-masks secret text
  let pw_click_tid_node = id_by_tid.get("ni-pw-click-password-toggle").unwrap().value
  let h_pwc = handlers
    .get((pw_click_tid_node, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  let mut pwc_text_id : UInt32 = 0U
  for tid in text_nodes {
    if latest_text.get(tid) == Some("•••") && pwc_text_id == 0U {
      pwc_text_id = tid
    }
  }
  assert_true(pwc_text_id != 0U)
  let click_evt = @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::Click,
    x=0.0,
    y=0.0,
    local_x=0.0,
    local_y=0.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
  assert_true(@ui_protocol.dispatch_event(h_pwc, click_evt))
  assert_eq(latest_text.get(pwc_text_id), Some("abc"))
  assert_true(@ui_protocol.dispatch_event(h_pwc, click_evt))
  assert_eq(latest_text.get(pwc_text_id), Some("•••"))

  // PasswordToggleMode::Mousedown reveals on PointerDown and re-masks on PointerUp
  let pw_hold_btn = id_by_tid.get("ni-pw-hold-password-toggle").unwrap().value
  let mut pwh_text_id : UInt32 = 0U
  for tid in text_nodes {
    if tid != pwc_text_id && latest_text.get(tid) == Some("•••") {
      pwh_text_id = tid
    }
  }
  assert_true(pwh_text_id != 0U)
  let h_pwh_down = handlers
    .get((pw_hold_btn, @ui_protocol.EventKind::PointerDown.to_byte()))
    .unwrap()
  let h_pwh_up = handlers
    .get((pw_hold_btn, @ui_protocol.EventKind::PointerUp.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      h_pwh_down,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=0.0,
        y=0.0,
        local_x=0.0,
        local_y=0.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(latest_text.get(pwh_text_id), Some("xyz"))
  assert_true(
    @ui_protocol.dispatch_event(
      h_pwh_up,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=0.0,
        y=0.0,
        local_x=0.0,
        local_y=0.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(latest_text.get(pwh_text_id), Some("•••"))

  // input_group collapses adjacent seams via left margin -1px
  let grp_inp_id = id_by_tid.get("ni-grp-inp").unwrap().value
  assert_eq(
    latest_margin.get(grp_inp_id),
    Some(@ui_protocol.Edge::only(left=(-1.0 : Float))),
  )

  // input_pair unified focus glow + shared clear clears both signals
  let pair_id = id_by_tid.get("ni-pair").unwrap().value
  let pair_start_id = id_by_tid.get("ni-pair-start").unwrap().value
  let h_ps_foc = handlers
    .get((pair_start_id, @ui_protocol.EventKind::FocusChange.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      h_ps_foc,
      @ui_protocol.EventFrame::Focus(focused=true),
    ),
  )
  assert_true(
    latest_visual.get(pair_id).unwrap().shadow.unwrap().color.a > b'\x00',
  )
  let pair_clear_id = id_by_tid.get("ni-pair-clear").unwrap().value
  let h_pclr = handlers
    .get((pair_clear_id, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(@ui_protocol.dispatch_event(h_pclr, click_evt))
  assert_eq(pair_start.peek(), "")
  assert_eq(pair_end.peek(), "")

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "virtual_list_dynamic programmatic scroll_to_index syncs engine scroll_y so jumped rows stay visible and non-blank" {
  @ui_protocol.reset_bridge()
  let spacer_heights : Map[UInt32, Float] = Map([])
  let children_of : Map[UInt32, Array[UInt32]] = Map([])
  let scroll_handlers : Map[UInt32, @ui_protocol.HandlerId] = Map([])
  let engine_scroll_y : Ref[Double] = Ref(0.0)
  let scroll_calls : Array[(UInt32, Float, Bool)] = []
  let mounted_rows : Array[Int32] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::InsertChild(parent~, child~, ..) =>
        match children_of.get(parent.value) {
          Some(arr) => arr.push(child.value)
          None => children_of[parent.value] = [child.value]
        }
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        if style.height is Some(@ui_protocol.Size::Px(h)) {
          spacer_heights[id.value] = h
        }
      @ui_protocol.Command::BindEvent(
        id~,
        kind=@ui_protocol.EventKind::Scroll,
        handler_id~,
      ) => scroll_handlers[id.value] = handler_id
      _ => ()
    }
  })

  let state = @ui_widgets.VirtualListState::new(default_height=40.0)
  // Configure dynamic varying row heights before jumping.
  for i in 0..<200 {
    if i % 3 == 0 {
      state.set_item_height(i, 72.0)
    } else if i % 3 == 1 {
      state.set_item_height(i, 52.0)
    }
  }

  let vp_h : Double = 240.0
  let total_rows = 1000
  let scroller_id : Ref[UInt32] = Ref(0U)
  @ui_protocol.set_scroll_to_hook(
    Some(fn(nid, _x, y, smooth) {
      scroll_calls.push((nid.value, y, smooth))
      let total_h = state.total_height(total_rows)
      let max_y = if total_h > vp_h { total_h - vp_h } else { 0.0 }
      let cy = if y.to_double() < 0.0 {
        0.0
      } else if y.to_double() > max_y {
        max_y
      } else {
        y.to_double()
      }
      engine_scroll_y.val = cy
      if scroll_handlers.get(nid.value) is Some(hid) {
        let _ = @ui_protocol.dispatch_event(
          hid,
          @ui_protocol.EventFrame::Scroll(
            dx=0.0,
            dy=0.0,
            scroll_x=0.0,
            scroll_y=Float::from_double(cy),
          ),
        )
      }
    }),
  )

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let vl = @ui_widgets.virtual_list_dynamic(
      fn() { total_rows },
      state~,
      viewport_height=Float::from_double(vp_h),
      overscan=2,
      fn(idx) {
        mounted_rows.push(idx)
        @ui_dsl.text("Row #\{idx}")
      },
    )
    scroller_id.val = vl.id().value
  })
  let _ = @ui_dsl.flush_post_layout()
  let top_spacer_id = children_of.get(scroller_id.val).unwrap()[0]

  // Programmatic jump to row #500 must update BOTH VirtualListState AND engine scroll_y!
  mounted_rows.clear()
  state.scroll_to_index(500)
  let expected_500 = state.item_offset(500)
  assert_eq(state.scroll_y(), expected_500)
  assert_eq(engine_scroll_y.val, expected_500)
  assert_true(scroll_calls.length() >= 1)
  assert_true(mounted_rows.contains(500))
  // Top spacer ends BEFORE engine_scroll_y (due to overscan), so visible rows sit inside [scroll_y, scroll_y + vp_h]!
  let top_h_500 = spacer_heights.get(top_spacer_id).unwrap().to_double()
  assert_true(top_h_500 <= engine_scroll_y.val)
  assert_true(engine_scroll_y.val - top_h_500 < vp_h)

  // Jumping to the very last row (#999) clamps cleanly to max_scroll and keeps viewport populated.
  mounted_rows.clear()
  state.scroll_to_index(999)
  let max_scroll = state.total_height(total_rows) - vp_h
  assert_eq(engine_scroll_y.val, max_scroll)
  assert_true(mounted_rows.contains(999))
  let top_h_end = spacer_heights.get(top_spacer_id).unwrap().to_double()
  assert_true(top_h_end <= engine_scroll_y.val)

  // Dynamic height change ABOVE anchor shifts engine scroll_y by the exact delta too.
  state.scroll_to_index(500)
  let before_y = engine_scroll_y.val
  state.set_item_height(10, 140.0)
  let after_y = state.scroll_y()
  assert_true(after_y > before_y)
  assert_eq(engine_scroll_y.val, after_y)

  scope.dispose()
  @ui_protocol.set_scroll_to_hook(None)
  @ui_protocol.clear_direct_sink()
}

///|
test "text_input clearable and PasswordToggleMode::Click work via real PointerDown+PointerUp native event flow without Click fallback" {
  @ui_protocol.reset_bridge()
  let latest_text : Map[UInt32, String] = Map([])
  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let text_nodes : Array[UInt32] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Text,
        ..
      ) => text_nodes.push(id.value)
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::SetText(id~, content~) =>
        latest_text[id.value] = content
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      _ => ()
    }
  })

  let clear_val = @ui_reactive.use_signal("hello world")
  let pair_a = @ui_reactive.use_signal("10")
  let pair_b = @ui_reactive.use_signal("99")
  let pwd_val = @ui_reactive.use_signal("secret123")
  let cleared_events : Ref[Int32] = Ref(0)
  let input_events : Array[String] = []

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.text_input(
      clear_val,
      clearable=true,
      test_id="native-clr",
      on_clear=fn() { cleared_events.val = cleared_events.val + 1 },
      on_input=fn(v) { input_events.push(v) },
    )
    let _ = @ui_widgets.input_pair(
      pair_a,
      pair_b,
      clearable=true,
      test_id="native-pair",
    )
    let _ = @ui_widgets.text_input(
      pwd_val,
      secret=true,
      show_password_on=@ui_widgets.PasswordToggleMode::Click,
      test_id="native-pwd",
    )
  })

  // 1. Clear button is mounted while non-empty; simulate real native flow where
  // PointerDown blurs the input container first and NEVER emits a synthetic Click!
  let inp_id = id_by_tid.get("native-clr").unwrap().value
  let clr_id = id_by_tid.get("native-clr-clear").unwrap().value
  let h_inp_foc = handlers
    .get((inp_id, @ui_protocol.EventKind::FocusChange.to_byte()))
    .unwrap()
  let h_clr_down = handlers
    .get((clr_id, @ui_protocol.EventKind::PointerDown.to_byte()))
    .unwrap()
  let h_clr_up = handlers
    .get((clr_id, @ui_protocol.EventKind::PointerUp.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      h_inp_foc,
      @ui_protocol.EventFrame::Focus(focused=true),
    ),
  )
  // Native platform_window blurs parent input BEFORE dispatching PointerDown to child button!
  assert_true(
    @ui_protocol.dispatch_event(
      h_inp_foc,
      @ui_protocol.EventFrame::Focus(focused=false),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      h_clr_down,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=220.0,
        y=17.0,
        local_x=8.0,
        local_y=8.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  let _ = @ui_protocol.dispatch_event(
    h_clr_up,
    @ui_protocol.EventFrame::Pointer(
      kind=@ui_protocol.EventKind::PointerUp,
      x=220.0,
      y=17.0,
      local_x=8.0,
      local_y=8.0,
      button=b'\x00',
      modifiers=b'\x00',
    ),
  )
  assert_eq(clear_val.peek(), "")
  assert_eq(cleared_events.val, 1)
  assert_eq(input_events, [""])

  // 2. input_pair shared clear button clears both signals on PointerDown+PointerUp (no Click event).
  let pclr_id = id_by_tid.get("native-pair-clear").unwrap().value
  let h_pclr_down = handlers
    .get((pclr_id, @ui_protocol.EventKind::PointerDown.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      h_pclr_down,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=260.0,
        y=17.0,
        local_x=8.0,
        local_y=8.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(pair_a.peek(), "")
  assert_eq(pair_b.peek(), "")

  // 3. PasswordToggleMode::Click toggles reveal on PointerDown + PointerUp without needing Click!
  let pwd_btn_id = id_by_tid.get("native-pwd-password-toggle").unwrap().value
  let h_pwd_down = handlers
    .get((pwd_btn_id, @ui_protocol.EventKind::PointerDown.to_byte()))
    .unwrap()
  let h_pwd_up = handlers
    .get((pwd_btn_id, @ui_protocol.EventKind::PointerUp.to_byte()))
    .unwrap()
  let mut pwd_text_id : UInt32 = 0U
  for tid in text_nodes {
    if latest_text.get(tid) == Some("•••••••••") {
      pwd_text_id = tid
    }
  }
  assert_true(pwd_text_id != 0U)
  let down_evt = @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::PointerDown,
    x=220.0,
    y=17.0,
    local_x=10.0,
    local_y=10.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
  let up_evt = @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::PointerUp,
    x=220.0,
    y=17.0,
    local_x=10.0,
    local_y=10.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
  assert_true(@ui_protocol.dispatch_event(h_pwd_down, down_evt))
  assert_true(@ui_protocol.dispatch_event(h_pwd_up, up_evt))
  assert_eq(latest_text.get(pwd_text_id), Some("secret123"))
  // Trailing synthetic Click after PointerDown+PointerUp MUST NOT double-toggle.
  let h_pwd_click = handlers
    .get((pwd_btn_id, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      h_pwd_click,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=220.0,
        y=17.0,
        local_x=10.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(latest_text.get(pwd_text_id), Some("secret123"))
  // Second press+release re-masks.
  assert_true(@ui_protocol.dispatch_event(h_pwd_down, down_evt))
  assert_true(@ui_protocol.dispatch_event(h_pwd_up, up_evt))
  assert_eq(latest_text.get(pwd_text_id), Some("•••••••••"))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "text_input strictly enforces max_length on typing, Unicode IME commit, selection replacement, and Ctrl+V paste" {
  @ui_protocol.reset_bridge()
  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      _ => ()
    }
  })

  let val = @ui_reactive.use_signal("最多 20 个字符 ✨")
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.text_input(
      val,
      max_length=20,
      show_count=true,
      test_id="cap20",
    )
  })
  let inp_id = id_by_tid.get("cap20").unwrap().value
  let h_txt = handlers
    .get((inp_id, @ui_protocol.EventKind::TextInput.to_byte()))
    .unwrap()
  let h_ime = handlers
    .get((inp_id, @ui_protocol.EventKind::ImeCommit.to_byte()))
    .unwrap()
  let h_key = handlers
    .get((inp_id, @ui_protocol.EventKind::KeyDown.to_byte()))
    .unwrap()

  let count_codepoints = fn(s : String) -> Int32 {
    let mut n = 0
    for _ in s {
      n = n + 1
    }
    n
  }

  // Type 25 ASCII characters one by one -> MUST cap cleanly at exact 20 Unicode codepoints!
  for _ in 0..<25 {
    assert_true(
      @ui_protocol.dispatch_event(
        h_txt,
        @ui_protocol.EventFrame::Text(
          kind=@ui_protocol.EventKind::TextInput,
          content="a",
        ),
      ),
    )
  }
  assert_eq(count_codepoints(val.peek()), 20)

  // IME commit at cap is blocked.
  assert_true(
    @ui_protocol.dispatch_event(
      h_ime,
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::ImeCommit,
        content="辉夜",
      ),
    ),
  )
  assert_eq(count_codepoints(val.peek()), 20)

  // Ctrl+A then Ctrl+V paste of 30 characters truncates to exact 20 codepoints!
  @ui_protocol.clipboard_set_text("0123456789abcdefghijKLMNOPQRST")
  assert_true(
    @ui_protocol.dispatch_event(
      h_key,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_A,
        modifiers=@ui_protocol.KEY_MOD_CTRL,
        repeat=false,
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      h_key,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_V,
        modifiers=@ui_protocol.KEY_MOD_CTRL,
        repeat=false,
      ),
    ),
  )
  assert_eq(val.peek(), "0123456789abcdefghij")
  assert_eq(count_codepoints(val.peek()), 20)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "text_input single-line overflow scrolls horizontally on caret movement, wheel scroll, and edge drag selection" {
  @ui_protocol.reset_bridge()
  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let transforms : Map[UInt32, @ui_protocol.Transform2D] = Map([])
  let latest_sel : Map[UInt32, (Int32, Int32, Int32)] = Map([])
  let text_nodes : Array[UInt32] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::CreateNode(
        id~,
        kind=@ui_protocol.NodeKind::Text,
        ..
      ) => text_nodes.push(id.value)
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::SetTransform(id~, transform~) =>
        transforms[id.value] = transform
      @ui_protocol.Command::SetTextSelection(id~, caret~, sel_start~, sel_end~) =>
        latest_sel[id.value] = (caret, sel_start, sel_end)
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      _ => ()
    }
  })

  let long_str = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789abcdefghijklmnopqrstuvwxyz_end"
  let val = @ui_reactive.use_signal(long_str)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.text_input(
      val,
      width=@ui_protocol.Size::Px(140.0),
      test_id="overflow-inp",
    )
  })
  let inp_id = id_by_tid.get("overflow-inp").unwrap().value
  let txt_id = text_nodes[0]
  let h_key = handlers
    .get((inp_id, @ui_protocol.EventKind::KeyDown.to_byte()))
    .unwrap()
  let h_scroll = handlers
    .get((inp_id, @ui_protocol.EventKind::Scroll.to_byte()))
    .unwrap()
  let h_down = handlers
    .get((inp_id, @ui_protocol.EventKind::PointerDown.to_byte()))
    .unwrap()
  let h_move = handlers
    .get((inp_id, @ui_protocol.EventKind::PointerMove.to_byte()))
    .unwrap()
  let h_up = handlers
    .get((inp_id, @ui_protocol.EventKind::PointerUp.to_byte()))
    .unwrap()

  // Pressing End scrolls text_node left (negative tx) so the end of the long line is visible.
  assert_true(
    @ui_protocol.dispatch_event(
      h_key,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_END,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  let tx_end = transforms.get(txt_id).unwrap().tx
  assert_true(tx_end < (-100.0 : Float))

  // Pressing Home scrolls back to tx == 0.0.
  assert_true(
    @ui_protocol.dispatch_event(
      h_key,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_HOME,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(transforms.get(txt_id).unwrap().tx, (0.0 : Float))

  // Mouse wheel scroll shifts horizontally through overflowing text.
  assert_true(
    @ui_protocol.dispatch_event(
      h_scroll,
      @ui_protocol.EventFrame::Scroll(
        dx=0.0,
        dy=80.0,
        scroll_x=0.0,
        scroll_y=0.0,
      ),
    ),
  )
  assert_eq(transforms.get(txt_id).unwrap().tx, (-80.0 : Float))

  // Reset to 0, then drag-select past the right edge: auto-scrolls right and extends selection!
  assert_true(
    @ui_protocol.dispatch_event(
      h_scroll,
      @ui_protocol.EventFrame::Scroll(
        dx=0.0,
        dy=-200.0,
        scroll_x=0.0,
        scroll_y=0.0,
      ),
    ),
  )
  assert_eq(transforms.get(txt_id).unwrap().tx, (0.0 : Float))
  assert_true(
    @ui_protocol.dispatch_event(
      h_down,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=20.0,
        y=16.0,
        local_x=20.0,
        local_y=16.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      h_move,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=170.0,
        y=16.0,
        local_x=170.0,
        local_y=16.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  // Frame steps while held past right edge continue auto-scrolling & expanding selection!
  let _ = @ui_dsl.dispatch_frame_step_listeners(120.0)
  let _ = @ui_dsl.dispatch_frame_step_listeners(120.0)
  let tx_after_right_drag = transforms.get(txt_id).unwrap().tx
  assert_true(tx_after_right_drag < (-40.0 : Float))
  let (caret_r, sel_s_r, sel_e_r) = latest_sel.get(txt_id).unwrap()
  assert_true(sel_e_r > sel_s_r && caret_r > 12)

  // Drag past left edge: auto-scrolls back left!
  assert_true(
    @ui_protocol.dispatch_event(
      h_move,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=-10.0,
        y=16.0,
        local_x=-10.0,
        local_y=16.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  let _ = @ui_dsl.dispatch_frame_step_listeners(120.0)
  let tx_after_left_drag = transforms.get(txt_id).unwrap().tx
  assert_true(tx_after_left_drag > tx_after_right_drag)

  // Releasing pointer stops the edge-scroll frame timer cleanly (no timer leak!).
  assert_true(
    @ui_protocol.dispatch_event(
      h_up,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=-10.0,
        y=16.0,
        local_x=-10.0,
        local_y=16.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(@ui_protocol.has_active_frame_timers(), false)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
