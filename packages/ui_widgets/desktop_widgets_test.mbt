///|
test "ui_widgets: ToastStore push, dismiss, clear" {
  let store = @ui_widgets.ToastStore::new()
  let id1 = store.push(
    "Saved",
    description="All changes persisted",
    variant=@ui_widgets.ToastVariant::Success,
  )
  let id2 = store.push("Warning", variant=@ui_widgets.ToastVariant::Warning)
  assert_eq(store.items.peek().length(), 2)
  assert_eq(store.items.peek()[0].duration_ms, 3000.0)
  assert_eq(store.items.peek()[0].closable, true)
  store.dismiss(id1)
  assert_eq(store.items.peek().length(), 1)
  assert_eq(store.items.peek()[0].id, id2)
  store.clear()
  assert_eq(store.items.peek().length(), 0)
}

///|
test "ui_widgets: ToastStore caps active items at 5 and toast_host auto-dismisses on frame step" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let store = @ui_widgets.ToastStore::new()
  let _ = store.push("One", duration_ms=1000.0)
  let id2 = store.push("Two", duration_ms=1000.0)
  let _ = store.push("Three", duration_ms=2000.0)
  let _ = store.push("Four", duration_ms=0.0, closable=false)
  let _ = store.push("Five", duration_ms=500.0)
  let id6 = store.push("Six", duration_ms=500.0)
  let items = store.items.peek()
  assert_eq(items.length(), 5)
  assert_eq(items[0].id, id2)
  assert_eq(items[4].id, id6)
  assert_eq(items[2].duration_ms, 0.0)
  assert_eq(items[2].closable, false)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.toast_host(
      store,
      placement=@ui_widgets.ToastPlacement::TopRight,
      test_id="test-toast-host",
    )
  })
  // Advance 600ms: items with 500ms expire ("Five", "Six"), 3 remain.
  @ui_protocol.notify_frame_step(600.0)
  assert_eq(store.items.peek().length(), 3)
  // Advance 2000ms more: all timed items expire, persistent duration_ms=0.0 ("Four") stays!
  @ui_protocol.notify_frame_step(2000.0)
  assert_eq(store.items.peek().length(), 1)
  assert_eq(store.items.peek()[0].title, "Four")
  scope.dispose()
}

///|
test "ui_widgets: selectable_text supports Ctrl+A, Ctrl+C (selection & full fallback), Escape, and drag" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clipboard_set_text("")
  let key_handler : Ref[@ui_protocol.HandlerId?] = Ref(None)
  let last_sel : Ref[(Int32, Int32, Int32)] = Ref((0, 0, 0))
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::BindEvent(
        kind=@ui_protocol.EventKind::KeyDown,
        handler_id~,
        ..
      ) => key_handler.val = Some(handler_id)
      @ui_protocol.Command::SetTextSelection(caret~, sel_start~, sel_end~, ..) =>
        last_sel.val = (caret, sel_start, sel_end)
      _ => ()
    }
  })

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.selectable_text("Hello Kaguya UI", test_id="sel-text-1")
  })
  guard key_handler.val is Some(hid) else {
    fail("expected selectable_text KeyDown handler")
  }

  // Ctrl+C with empty selection copies full text.
  let copy_evt = @ui_protocol.EventFrame::Key(
    kind=@ui_protocol.EventKind::KeyDown,
    key_code=@ui_protocol.KEY_C,
    modifiers=@ui_protocol.KEY_MOD_CTRL,
    repeat=false,
  )
  assert_true(@ui_protocol.dispatch_event(hid, copy_evt))
  assert_eq(@ui_protocol.clipboard_get_text(), "Hello Kaguya UI")

  // Ctrl+A selects entire text range (0..15).
  @ui_protocol.clipboard_set_text("")
  let sel_all_evt = @ui_protocol.EventFrame::Key(
    kind=@ui_protocol.EventKind::KeyDown,
    key_code=@ui_protocol.KEY_A,
    modifiers=@ui_protocol.KEY_MOD_CTRL,
    repeat=false,
  )
  assert_true(@ui_protocol.dispatch_event(hid, sel_all_evt))
  assert_eq(last_sel.val.0, 15)
  assert_eq(last_sel.val.1, 0)
  assert_eq(last_sel.val.2, 15)
  assert_true(@ui_protocol.dispatch_event(hid, copy_evt))
  assert_eq(@ui_protocol.clipboard_get_text(), "Hello Kaguya UI")

  // Escape collapses selection.
  let esc_evt = @ui_protocol.EventFrame::Key(
    kind=@ui_protocol.EventKind::KeyDown,
    key_code=@ui_protocol.KEY_ESCAPE,
    modifiers=b'\x00',
    repeat=false,
  )
  assert_true(@ui_protocol.dispatch_event(hid, esc_evt))
  assert_eq(last_sel.val.1, last_sel.val.2)

  // Pointer drag selects substring and Ctrl+C copies only the selected slice.
  @ui_protocol.clipboard_set_text("")
  assert_true(
    @ui_protocol.dispatch_event(
      hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=0.0,
        y=0.0,
        local_x=0.0,
        local_y=4.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=42.0,
        y=0.0,
        local_x=42.0,
        local_y=4.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=42.0,
        y=0.0,
        local_x=42.0,
        local_y=4.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(last_sel.val.1, 0)
  assert_true(last_sel.val.2 > 0 && last_sel.val.2 < 15)
  assert_true(@ui_protocol.dispatch_event(hid, copy_evt))
  assert_eq(@ui_protocol.clipboard_get_text().length(), last_sel.val.2)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "ui_widgets: message_host activates frame timer for 3000ms idle auto-dismiss and releases when empty" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let store = @ui_widgets.ToastStore::new()
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.message_host(store, test_id="test-msg-host")
  })
  assert_eq(@ui_protocol.has_active_frame_timers(), false)

  let _ = store.push(
    "Saved successfully",
    variant=@ui_widgets.ToastVariant::Success,
  )
  assert_eq(store.items.peek()[0].duration_ms, 3000.0)
  assert_eq(@ui_protocol.has_active_frame_timers(), true)

  // Halfway through: still active
  @ui_protocol.notify_frame_step(1500.0)
  assert_eq(store.items.peek().length(), 1)
  assert_eq(@ui_protocol.has_active_frame_timers(), true)

  // Past 3000ms: dismissed -> 260ms Naive UI height-collapse exit transition plays, then timer releases back to 0% idle CPU
  @ui_protocol.notify_frame_step(1600.0)
  assert_eq(store.items.peek().length(), 0)
  @ui_protocol.notify_frame_step(280.0)
  assert_eq(@ui_protocol.has_active_frame_timers(), false)

  // Dispose while timed item is active must also release timer
  let _ = store.push("Pending message")
  assert_eq(@ui_protocol.has_active_frame_timers(), true)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  assert_eq(@ui_protocol.has_active_frame_timers(), false)
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: tooltip hover enter/leave uses wrapper without clobbering trigger click and marks pointer_events_none" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.set_viewport_size(1280.0, 720.0)
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let pointer_events_by_node : Map[UInt32, Bool] = Map([])
  let layouts : Map[UInt32, @ui_protocol.LayoutStyle] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        if style.pointer_events_none is Some(pe) {
          pointer_events_by_node[id.value] = pe
        }
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        layouts[id.value] = style
      _ => ()
    }
  })

  let clicked = Ref(false)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let btn = @ui_widgets.button("Save", test_id="tip-trigger-btn", on_click=fn() {
      clicked.val = true
    })
    let _ = @ui_widgets.tooltip(
      "Save current document to disk",
      btn,
      test_id="save-tip",
    )
  })

  // Trigger button click still works!
  guard id_by_tid.get("tip-trigger-btn") is Some(btn_id) else {
    fail("expected tip-trigger-btn")
  }
  guard handlers.get((btn_id.value, @ui_protocol.EventKind::Click.to_byte()))
    is Some(btn_click_hid) else {
    fail("expected trigger button Click handler")
  }
  assert_true(
    @ui_protocol.dispatch_event(
      btn_click_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=100.0,
        y=100.0,
        local_x=10.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(clicked.val, true)

  // Wrapper receives PointerEnter -> tooltip mounts as Fixed + pointer_events_none
  guard id_by_tid.get("save-tip") is Some(wrap_id) else {
    fail("expected save-tip wrapper")
  }
  guard handlers.get(
      (wrap_id.value, @ui_protocol.EventKind::PointerEnter.to_byte()),
    )
    is Some(enter_hid) else {
    fail("expected PointerEnter on tooltip wrapper")
  }
  guard handlers.get(
      (wrap_id.value, @ui_protocol.EventKind::PointerLeave.to_byte()),
    )
    is Some(leave_hid) else {
    fail("expected PointerLeave on tooltip wrapper")
  }
  assert_true(
    @ui_protocol.dispatch_event(
      enter_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerEnter,
        x=100.0,
        y=100.0,
        local_x=10.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  guard id_by_tid.get("save-tip-content") is Some(tip_id) else {
    fail("expected tooltip content node to mount on PointerEnter")
  }
  assert_eq(pointer_events_by_node.get(tip_id.value), Some(true))
  let _ = @ui_dsl.tick_exiting_transitions(200.0)

  // PointerLeave closes tooltip with exit transition
  assert_true(
    @ui_protocol.dispatch_event(
      leave_hid,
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
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  let _ = @ui_dsl.tick_exiting_transitions(200.0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: context_menu_area opens on right-click, bounds width, clamps to viewport, and closes on backdrop/Escape" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.set_viewport_size(800.0, 600.0)
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let menu_width : Ref[@ui_protocol.Size?] = Ref(None)
  let menu_left : Ref[Float?] = Ref(None)
  let menu_top : Ref[Float?] = Ref(None)
  let exit_transforms : Array[@ui_protocol.Transform2D] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetTransform(transform~, ..) =>
        exit_transforms.push(transform)
      @ui_protocol.Command::SetTransformWithVelocity(transform~, ..) =>
        exit_transforms.push(transform)
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        if id_by_tid.get("ctx-area-menu") == Some(id) {
          if style.width is Some(w) {
            menu_width.val = Some(w)
          }
          if style.left is Some(l) {
            menu_left.val = Some(l)
          }
          if style.top is Some(t) {
            menu_top.val = Some(t)
          }
        }
      _ => ()
    }
  })

  let ctx_open = @ui_reactive.use_signal(false)
  let picked = Ref("")
  let items = [
    @ui_widgets.MenuActionItem::new(
      id="copy",
      label="Copy",
      shortcut="Ctrl+C",
      fn() { () },
    ),
    @ui_widgets.MenuActionItem::new(
      id="paste",
      label="Paste",
      shortcut="Ctrl+V",
      fn() { () },
    ),
    @ui_widgets.MenuActionItem::new(
      id="delete",
      label="Delete",
      destructive=true,
      fn() { () },
    ),
  ]
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.context_menu_area(
      @ui_dsl.column(children=[@ui_dsl.text("Right-click target")]),
      items,
      open=ctx_open,
      width=204.0,
      test_id="ctx-area",
      on_select=fn(id) { picked.val = id },
    )
  })

  guard id_by_tid.get("ctx-area") is Some(area_id) else {
    fail("expected ctx-area")
  }
  guard handlers.get(
      (area_id.value, @ui_protocol.EventKind::PointerDown.to_byte()),
    )
    is Some(rclick_hid) else {
    fail("expected PointerDown on ctx-area")
  }

  // Left-click must NOT open context menu
  assert_true(
    @ui_protocol.dispatch_event(
      rclick_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=200.0,
        y=200.0,
        local_x=10.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(ctx_open.peek(), false)

  // Right-click near bottom-right corner (780, 590) -> opens & clamps inside 800x600
  assert_true(
    @ui_protocol.dispatch_event(
      rclick_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=780.0,
        y=590.0,
        local_x=10.0,
        local_y=10.0,
        button=b'\x02',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(ctx_open.peek(), true)
  guard menu_left.val is Some(clamped_x) else {
    fail("expected clamped left on context menu")
  }
  guard menu_top.val is Some(clamped_y) else {
    fail("expected clamped top on context menu")
  }
  assert_true(clamped_x <= (588.0 : Float))
  assert_true(clamped_y < (520.0 : Float))

  // Settle initial fallback branch exit from false->true open transition
  let _ = @ui_dsl.tick_exiting_transitions(200.0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  // Menu card binds Click swallow so padding clicks do not dismiss
  guard id_by_tid.get("ctx-area-menu") is Some(first_menu_id) else {
    fail("expected ctx-area-menu")
  }
  assert_true(
    handlers.contains(
      (first_menu_id.value, @ui_protocol.EventKind::Click.to_byte()),
    ),
  )

  // Backdrop dismisses immediately on left-button PointerDown with symmetric zoom/fade
  // exit animation (engine-level DOM two-phase hit-testing prevents menu-item clicks from
  // piercing through menu_card to the backdrop).
  guard id_by_tid.get("ctx-area-menu-backdrop") is Some(bd_id) else {
    fail("expected backdrop")
  }
  guard handlers.get(
      (bd_id.value, @ui_protocol.EventKind::PointerDown.to_byte()),
    )
    is Some(bd_pd_hid) else {
    fail("expected PointerDown on backdrop")
  }
  exit_transforms.clear()
  assert_true(
    @ui_protocol.dispatch_event(
      bd_pd_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=10.0,
        y=10.0,
        local_x=10.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(ctx_open.peek(), false)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  assert_true(
    exit_transforms.contains(
      @ui_protocol.Transform2D::translate_scale(0.0, -4.0, 0.92, 0.92),
    ),
  )
  assert_eq(@ui_dsl.tick_exiting_transitions(150.0), 1)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  // Re-open and right-click outside backdrop -> closes immediately with exit transition
  ctx_open.set(true)
  guard id_by_tid.get("ctx-area-menu-backdrop") is Some(bd_id2) else {
    fail("expected backdrop 2")
  }
  guard handlers.get(
      (bd_id2.value, @ui_protocol.EventKind::PointerDown.to_byte()),
    )
    is Some(bd_rclick_hid) else {
    fail("expected PointerDown on backdrop 2")
  }
  assert_true(
    @ui_protocol.dispatch_event(
      bd_rclick_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=10.0,
        y=10.0,
        local_x=10.0,
        local_y=10.0,
        button=b'\x02',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(ctx_open.peek(), false)
  let _ = @ui_dsl.tick_exiting_transitions(150.0)

  // Re-open and press Escape -> closes
  ctx_open.set(true)
  guard id_by_tid.get("ctx-area-menu") is Some(menu_id) else {
    fail("expected ctx-area-menu")
  }
  guard handlers.get((menu_id.value, @ui_protocol.EventKind::KeyDown.to_byte()))
    is Some(esc_hid) else {
    fail("expected KeyDown on ctx-area-menu")
  }
  assert_true(
    @ui_protocol.dispatch_event(
      esc_hid,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_ESCAPE,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(ctx_open.peek(), false)
  let _ = @ui_dsl.tick_exiting_transitions(150.0)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: drawer supports Top/Left/Right/Bottom sides, mask click dismissal, Escape, and directional exit" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let exit_transforms : Array[@ui_protocol.Transform2D] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetTransform(transform~, ..) =>
        exit_transforms.push(transform)
      @ui_protocol.Command::SetTransformWithVelocity(transform~, ..) =>
        exit_transforms.push(transform)
      _ => ()
    }
  })

  let open = @ui_reactive.use_signal(true)
  let close_count = Ref(0)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.drawer(
      open,
      title="Top Notifications",
      side=@ui_widgets.DrawerSide::Top,
      size=240.0,
      test_id="top-drawer",
      on_close=fn() { close_count.val += 1 },
      children=fn() { [@ui_dsl.text("Top sheet content")] },
    )
  })

  guard id_by_tid.get("top-drawer-mask") is Some(mask_id) else {
    fail("expected drawer mask")
  }
  guard handlers.get((mask_id.value, @ui_protocol.EventKind::Click.to_byte()))
    is Some(mask_click_hid) else {
    fail("expected click handler on drawer mask")
  }

  // Click mask -> closes drawer and schedules directional exit (ty = -240.0) + mask fade
  exit_transforms.clear()
  assert_true(
    @ui_protocol.dispatch_event(
      mask_click_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=10.0,
        y=500.0,
        local_x=10.0,
        local_y=500.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(open.peek(), false)
  assert_eq(close_count.val, 1)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 2)
  assert_true(
    exit_transforms.contains(@ui_protocol.Transform2D::translate(0.0, -240.0)),
  )
  let finished = @ui_dsl.tick_exiting_transitions(250.0)
  assert_eq(finished, 2)

  // Re-open and dismiss with Escape key
  open.set(true)
  guard id_by_tid.get("top-drawer") is Some(panel_id) else {
    fail("expected top-drawer panel")
  }
  guard handlers.get(
      (panel_id.value, @ui_protocol.EventKind::KeyDown.to_byte()),
    )
    is Some(esc_hid) else {
    fail("expected KeyDown on drawer panel")
  }
  assert_true(
    @ui_protocol.dispatch_event(
      esc_hid,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_ESCAPE,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(open.peek(), false)
  assert_eq(close_count.val, 2)
  let _ = @ui_dsl.tick_exiting_transitions(250.0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: date_picker, time_picker, and datetime_picker select values via popup cards" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.set_viewport_size(1280.0, 720.0)
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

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

  let click_tid = fn(tid : String) -> Unit {
    guard id_by_tid.get(tid) is Some(nid) else {
      abort("missing test_id: \{tid}")
    }
    guard handlers.get((nid.value, @ui_protocol.EventKind::Click.to_byte()))
      is Some(hid) else {
      abort("missing Click handler for: \{tid}")
    }
    let _ = @ui_protocol.dispatch_event(
      hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=10.0,
        y=10.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    )
  }

  let date_val = @ui_reactive.use_signal("")
  let time_val = @ui_reactive.use_signal("")
  let dt_val = @ui_reactive.use_signal("")
  let last_date = Ref("")
  let last_time = Ref("")
  let last_dt = Ref("")

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.date_picker(
        date_val,
        today=(2026, 4, 15),
        test_id="dp-date",
        on_change=fn(v) { last_date.val = v },
      ),
      @ui_widgets.time_picker(
        time_val,
        now_time=(9, 30, 0),
        test_id="dp-time",
        on_change=fn(v) { last_time.val = v },
      ),
      @ui_widgets.datetime_picker(
        dt_val,
        today=(2026, 4, 15),
        now_time=(9, 30, 0),
        test_id="dp-dt",
        on_change=fn(v) { last_dt.val = v },
      ),
    ])
  })

  // 1. Date picker: open -> click Today -> commits 2026-04-15
  click_tid("dp-date-trigger")
  assert_true(id_by_tid.contains("dp-date-panel"))
  click_tid("dp-date-today")
  assert_eq(date_val.peek(), "2026-04-15")
  assert_eq(last_date.val, "2026-04-15")
  let _ = @ui_dsl.tick_exiting_transitions(200.0)

  // Open again, advance 1 month (May 2026: May 1 is Friday -> slot 4), click slot 4
  click_tid("dp-date-trigger")
  click_tid("dp-date-next-month")
  click_tid("dp-date-day-4")
  assert_eq(date_val.peek(), "2026-05-01")
  let _ = @ui_dsl.tick_exiting_transitions(200.0)

  // Clear via trigger clear button
  click_tid("dp-date-trigger-clear")
  assert_eq(date_val.peek(), "")

  // 2. Time picker: open -> select 14:25:40 -> confirm
  click_tid("dp-time-trigger")
  assert_true(id_by_tid.contains("dp-time-panel"))
  click_tid("dp-time-hour-14")
  click_tid("dp-time-min-25")
  click_tid("dp-time-sec-40")
  click_tid("dp-time-confirm")
  assert_eq(time_val.peek(), "14:25:40")
  assert_eq(last_time.val, "14:25:40")
  let _ = @ui_dsl.tick_exiting_transitions(200.0)

  // 3. DateTime picker: open -> select April 2026 day 1 (Wed = slot 2) + 18:05:10 -> confirm
  click_tid("dp-dt-trigger")
  assert_true(id_by_tid.contains("dp-dt-panel"))
  click_tid("dp-dt-day-2")
  click_tid("dp-dt-hour-18")
  click_tid("dp-dt-min-5")
  click_tid("dp-dt-sec-10")
  click_tid("dp-dt-confirm")
  assert_eq(dt_val.peek(), "2026-04-01 18:05:10")
  assert_eq(last_dt.val, "2026-04-01 18:05:10")
  let _ = @ui_dsl.tick_exiting_transitions(200.0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: date_picker nav buttons and panel padding keep popup open without PointerDown trap" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.set_viewport_size(1280.0, 720.0)
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let text_by_node : Map[UInt32, String] = Map([])
  let exit_transforms : Array[@ui_protocol.Transform2D] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetText(id~, content~) =>
        text_by_node[id.value] = content
      @ui_protocol.Command::SetTransform(transform~, ..) =>
        exit_transforms.push(transform)
      @ui_protocol.Command::SetTransformWithVelocity(transform~, ..) =>
        exit_transforms.push(transform)
      _ => ()
    }
  })

  let click_tid = fn(tid : String) -> Unit {
    guard id_by_tid.get(tid) is Some(nid) else {
      abort("missing test_id: \{tid}")
    }
    guard handlers.get((nid.value, @ui_protocol.EventKind::Click.to_byte()))
      is Some(hid) else {
      abort("missing Click handler for: \{tid}")
    }
    let _ = @ui_protocol.dispatch_event(
      hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=10.0,
        y=10.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    )
  }

  let date_val = @ui_reactive.use_signal("")
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.date_picker(
      date_val,
      today=(2026, 4, 15),
      test_id="dp-nav",
    )
  })

  click_tid("dp-nav-trigger")
  let _ = @ui_dsl.tick_exiting_transitions(200.0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)
  guard id_by_tid.get("dp-nav-backdrop") is Some(bd_id) else {
    fail("expected dp-nav-backdrop")
  }
  guard id_by_tid.get("dp-nav-panel") is Some(panel_id) else {
    fail("expected dp-nav-panel")
  }
  guard id_by_tid.get("dp-nav-month-label") is Some(month_id) else {
    fail("expected dp-nav-month-label")
  }

  // Backdrop MUST NOT bind PointerDown (prevents closing on nav button PointerDown!).
  assert_eq(
    handlers.contains(
      (bd_id.value, @ui_protocol.EventKind::PointerDown.to_byte()),
    ),
    false,
  )
  assert_eq(
    handlers.contains((bd_id.value, @ui_protocol.EventKind::Click.to_byte())),
    true,
  )
  // Panel MUST bind Click swallow (not PointerDown) so padding clicks don't dismiss.
  assert_eq(
    handlers.contains((panel_id.value, @ui_protocol.EventKind::Click.to_byte())),
    true,
  )
  assert_eq(
    handlers.contains(
      (panel_id.value, @ui_protocol.EventKind::PointerDown.to_byte()),
    ),
    false,
  )

  assert_eq(text_by_node.get(month_id.value), Some("2026 年 04 月"))
  click_tid("dp-nav-next-month")
  assert_eq(text_by_node.get(month_id.value), Some("2026 年 05 月"))
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  click_tid("dp-nav-next-year")
  assert_eq(text_by_node.get(month_id.value), Some("2027 年 05 月"))
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  click_tid("dp-nav-prev-month")
  assert_eq(text_by_node.get(month_id.value), Some("2027 年 04 月"))
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  click_tid("dp-nav-prev-year")
  assert_eq(text_by_node.get(month_id.value), Some("2026 年 04 月"))
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  // Clicking blank panel padding keeps popup open.
  click_tid("dp-nav-panel")
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  // Clicking a day cell commits and closes with symmetric zoom + fade exit animation.
  exit_transforms.clear()
  click_tid("dp-nav-day-2")
  assert_eq(date_val.peek(), "2026-04-01")
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  assert_true(
    exit_transforms.contains(
      @ui_protocol.Transform2D::translate_scale(0.0, -6.0, 0.95, 0.95),
    ),
  )
  assert_eq(@ui_dsl.tick_exiting_transitions(150.0), 1)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: popconfirm floats Fixed with zero layout shift, flips near top edge, and plays zoom-fade exit" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.set_viewport_size(1280.0, 720.0)
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let layouts : Map[UInt32, @ui_protocol.LayoutStyle] = Map([])
  let parent_children : Map[UInt32, Array[UInt32]] = Map([])
  let exit_transforms : Array[@ui_protocol.Transform2D] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::InsertChild(parent~, child~, ..) => {
        let arr = match parent_children.get(parent.value) {
          Some(existing) => existing
          None => []
        }
        arr.push(child.value)
        parent_children[parent.value] = arr
      }
      @ui_protocol.Command::SetLayoutStyle(id~, style~) => {
        let prev = match layouts.get(id.value) {
          Some(s) => s
          None => @ui_protocol.LayoutStyle::empty()
        }
        layouts[id.value] = {
          ..prev,
          position: match style.position {
            Some(p) => Some(p)
            None => prev.position
          },
          z_index: match style.z_index {
            Some(z) => Some(z)
            None => prev.z_index
          },
          left: match style.left {
            Some(l) => Some(l)
            None => prev.left
          },
          top: match style.top {
            Some(t) => Some(t)
            None => prev.top
          },
        }
      }
      @ui_protocol.Command::SetTransform(transform~, ..) =>
        exit_transforms.push(transform)
      @ui_protocol.Command::SetTransformWithVelocity(transform~, ..) =>
        exit_transforms.push(transform)
      _ => ()
    }
  })

  let confirmed = Ref(0)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(test_id="pc-host-col", children=[
      @ui_widgets.popconfirm("Delete Item", "Are you sure?", test_id="pc", on_confirm=fn() {
        confirmed.val += 1
      }),
      @ui_dsl.text("Sibling below", test_id="pc-sibling"),
    ])
  })

  guard id_by_tid.get("pc") is Some(wrap_id) else {
    fail("expected pc wrapper")
  }
  guard id_by_tid.get("pc-trigger") is Some(trig_id) else {
    fail("expected pc-trigger")
  }
  guard handlers.get((trig_id.value, @ui_protocol.EventKind::Click.to_byte()))
    is Some(trig_click_hid) else {
    fail("expected Click handler on pc-trigger")
  }
  guard handlers.get(
      (wrap_id.value, @ui_protocol.EventKind::LayoutChanged.to_byte()),
    )
    is Some(layout_hid) else {
    fail("expected LayoutChanged observer on pc wrapper")
  }

  // Trigger wrapper only has the trigger button in flow (never in-flow popup content).
  let initial_wrap_children = match parent_children.get(wrap_id.value) {
    Some(arr) => arr.length()
    None => 0
  }
  assert_eq(initial_wrap_children, 1)

  // Report trigger rect centered in viewport at y=300
  assert_true(
    @ui_protocol.dispatch_event(
      layout_hid,
      @ui_protocol.EventFrame::LayoutChanged(
        x=200.0,
        y=300.0,
        width=120.0,
        height=36.0,
      ),
    ),
  )

  // Open popconfirm via trigger click
  assert_true(
    @ui_protocol.dispatch_event(
      trig_click_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=220.0,
        y=318.0,
        local_x=20.0,
        local_y=18.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  let _ = @ui_dsl.tick_exiting_transitions(200.0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  // Wrapper still has only 1 in-flow child (zero layout shift for sibling below!).
  let open_wrap_children = match parent_children.get(wrap_id.value) {
    Some(arr) => arr.length()
    None => 0
  }
  assert_eq(open_wrap_children, 1)

  guard id_by_tid.get("pc-backdrop") is Some(bd_id) else {
    fail("expected pc-backdrop")
  }
  guard id_by_tid.get("pc-card") is Some(card_id) else {
    fail("expected pc-card")
  }
  guard layouts.get(bd_id.value) is Some(bd_layout) else {
    fail("expected layout for pc-backdrop")
  }
  guard layouts.get(card_id.value) is Some(card_layout) else {
    fail("expected layout for pc-card")
  }
  assert_eq(bd_layout.position, Some(@ui_protocol.PositionMode::Fixed))
  assert_eq(bd_layout.z_index, Some(719))
  assert_eq(card_layout.position, Some(@ui_protocol.PositionMode::Fixed))
  assert_eq(card_layout.z_index, Some(720))
  // Positioned centered above trigger (y=300 -> top = 300 - 92 - 8 = 200)
  assert_true(card_layout.top is Some(top_above) && top_above < (300.0 : Float))

  // Near top edge (y=20) auto-flips below trigger (20 + 36 + 8 = 64)
  assert_true(
    @ui_protocol.dispatch_event(
      layout_hid,
      @ui_protocol.EventFrame::LayoutChanged(
        x=200.0,
        y=20.0,
        width=120.0,
        height=36.0,
      ),
    ),
  )
  guard layouts.get(card_id.value) is Some(flipped_layout) else {
    fail("expected flipped layout")
  }
  assert_eq(flipped_layout.top, Some((64.0 : Float)))

  // Click backdrop closes popconfirm with symmetric zoom + fade exit animation
  guard handlers.get((bd_id.value, @ui_protocol.EventKind::Click.to_byte()))
    is Some(bd_click_hid) else {
    fail("expected Click handler on pc-backdrop")
  }
  exit_transforms.clear()
  assert_true(
    @ui_protocol.dispatch_event(
      bd_click_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=10.0,
        y=10.0,
        local_x=10.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  assert_true(
    exit_transforms.contains(
      @ui_protocol.Transform2D::translate_scale(0.0, 4.0, 0.85, 0.85),
    ),
  )
  assert_eq(@ui_dsl.tick_exiting_transitions(150.0), 1)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  // Re-open and click confirm
  assert_true(
    @ui_protocol.dispatch_event(
      trig_click_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=220.0,
        y=38.0,
        local_x=20.0,
        local_y=18.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  let _ = @ui_dsl.tick_exiting_transitions(200.0)
  guard id_by_tid.get("pc-confirm") is Some(confirm_id) else {
    fail("expected pc-confirm")
  }
  guard handlers.get(
      (confirm_id.value, @ui_protocol.EventKind::Click.to_byte()),
    )
    is Some(confirm_hid) else {
    fail("expected Click on pc-confirm")
  }
  assert_true(
    @ui_protocol.dispatch_event(
      confirm_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=240.0,
        y=100.0,
        local_x=10.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(confirmed.val, 1)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  let _ = @ui_dsl.tick_exiting_transitions(150.0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: dropdown_menu closes on Fixed backdrop click and emits symmetric zoom-fade exit" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let layouts : Map[UInt32, @ui_protocol.LayoutStyle] = Map([])
  let exit_transforms : Array[@ui_protocol.Transform2D] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        layouts[id.value] = style
      @ui_protocol.Command::SetTransform(transform~, ..) =>
        exit_transforms.push(transform)
      @ui_protocol.Command::SetTransformWithVelocity(transform~, ..) =>
        exit_transforms.push(transform)
      _ => ()
    }
  })

  let open = @ui_reactive.use_signal(false)
  let items = [
    @ui_widgets.MenuActionItem::new(id="edit", label="Edit", fn() { () }),
    @ui_widgets.MenuActionItem::new(id="share", label="Share", fn() { () }),
  ]
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.dropdown_menu("Actions", items, open~, test_id="dd")
  })

  guard id_by_tid.get("dd-trigger") is Some(trig_id) else {
    fail("expected dd-trigger")
  }
  guard handlers.get((trig_id.value, @ui_protocol.EventKind::Click.to_byte()))
    is Some(trig_hid) else {
    fail("expected Click on dd-trigger")
  }
  assert_true(
    @ui_protocol.dispatch_event(
      trig_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=20.0,
        y=20.0,
        local_x=10.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(open.peek(), true)
  let _ = @ui_dsl.tick_exiting_transitions(200.0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  guard id_by_tid.get("dd-backdrop") is Some(bd_id) else {
    fail("expected dd-backdrop")
  }
  guard id_by_tid.get("dd-menu") is Some(menu_id) else {
    fail("expected dd-menu")
  }
  assert_eq(
    layouts.get(bd_id.value).map(fn(s) { (s.position, s.z_index) }),
    Some((Some(@ui_protocol.PositionMode::Fixed), Some(719))),
  )
  assert_eq(
    layouts.get(menu_id.value).map(fn(s) { s.z_index }),
    Some(Some(720)),
  )
  assert_eq(
    handlers.contains((menu_id.value, @ui_protocol.EventKind::Click.to_byte())),
    true,
  )

  // Clicking outside backdrop closes menu with symmetric zoom + fade exit animation
  guard handlers.get((bd_id.value, @ui_protocol.EventKind::Click.to_byte()))
    is Some(bd_hid) else {
    fail("expected Click on dd-backdrop")
  }
  exit_transforms.clear()
  assert_true(
    @ui_protocol.dispatch_event(
      bd_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=500.0,
        y=500.0,
        local_x=500.0,
        local_y=500.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(open.peek(), false)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  assert_true(
    exit_transforms.contains(
      @ui_protocol.Transform2D::translate_scale(0.0, -4.0, 0.94, 0.94),
    ),
  )
  assert_eq(@ui_dsl.tick_exiting_transitions(150.0), 1)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: drawer and alert_dialog close buttons are >= 30x30 with hover and alert_dialog exits symmetrically" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let layouts : Map[UInt32, @ui_protocol.LayoutStyle] = Map([])
  let cursors : Map[UInt32, @ui_protocol.CursorIcon] = Map([])
  let exit_transforms : Array[@ui_protocol.Transform2D] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        layouts[id.value] = style
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        if style.cursor is Some(c) {
          cursors[id.value] = c
        }
      @ui_protocol.Command::SetTransform(transform~, ..) =>
        exit_transforms.push(transform)
      @ui_protocol.Command::SetTransformWithVelocity(transform~, ..) =>
        exit_transforms.push(transform)
      _ => ()
    }
  })

  let drawer_open = @ui_reactive.use_signal(true)
  let dialog_open = @ui_reactive.use_signal(true)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.group(children=[
      @ui_widgets.drawer(
        drawer_open,
        title="Settings",
        test_id="sized-drawer",
        children=fn() { [@ui_dsl.text("Body")] },
      ),
      @ui_widgets.alert_dialog(
        dialog_open,
        title="Delete Project",
        description="Cannot be undone.",
        destructive=true,
        test_id="sym-alert",
        on_confirm=fn() { () },
      ),
    ])
  })

  // Drawer close button is >= 30x30 with Pointer cursor and hover handlers
  guard id_by_tid.get("sized-drawer-close") is Some(d_close_id) else {
    fail("expected sized-drawer-close")
  }
  guard layouts.get(d_close_id.value) is Some(d_close_layout) else {
    fail("expected layout for sized-drawer-close")
  }
  assert_eq(d_close_layout.width, Some(@ui_protocol.Size::Px(30.0)))
  assert_eq(d_close_layout.height, Some(@ui_protocol.Size::Px(30.0)))
  assert_eq(
    cursors.get(d_close_id.value),
    Some(@ui_protocol.CursorIcon::Pointer),
  )
  assert_eq(
    handlers.contains(
      (d_close_id.value, @ui_protocol.EventKind::PointerEnter.to_byte()),
    ),
    true,
  )
  assert_eq(
    handlers.contains(
      (d_close_id.value, @ui_protocol.EventKind::PointerLeave.to_byte()),
    ),
    true,
  )

  // AlertDialog close button is >= 30x30 and backdrop/dialog exit independently
  guard id_by_tid.get("sym-alert-close") is Some(a_close_id) else {
    fail("expected sym-alert-close")
  }
  guard layouts.get(a_close_id.value) is Some(a_close_layout) else {
    fail("expected layout for sym-alert-close")
  }
  assert_eq(a_close_layout.width, Some(@ui_protocol.Size::Px(30.0)))
  assert_eq(a_close_layout.height, Some(@ui_protocol.Size::Px(30.0)))

  guard id_by_tid.get("sym-alert-backdrop") is Some(a_bd_id) else {
    fail("expected sym-alert-backdrop")
  }
  assert_eq(
    layouts.get(a_bd_id.value).map(fn(s) { s.z_index }),
    Some(Some(649)),
  )
  guard handlers.get((a_bd_id.value, @ui_protocol.EventKind::Click.to_byte()))
    is Some(a_bd_hid) else {
    fail("expected Click on sym-alert-backdrop")
  }
  exit_transforms.clear()
  assert_true(
    @ui_protocol.dispatch_event(
      a_bd_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=10.0,
        y=10.0,
        local_x=10.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(dialog_open.peek(), false)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 2)
  assert_true(
    exit_transforms.contains(
      @ui_protocol.Transform2D::translate_scale(0.0, 8.0, 0.92, 0.92),
    ),
  )
  assert_eq(@ui_dsl.tick_exiting_transitions(200.0), 2)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: modal, drawer, and alert_dialog set A11yRole::Dialog and auto-focus on closed->open" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let roles : Map[UInt32, @ui_protocol.A11yRole] = Map([])
  let focused_reqs : Array[@ui_protocol.NodeId] = []
  @ui_protocol.set_focus_hook(Some(fn(nid) { focused_reqs.push(nid) }))
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::SetSemantics(id~, props~) =>
        if props.role is Some(r) {
          roles[id.value] = r
        }
      _ => ()
    }
  })

  let modal_open = @ui_reactive.use_signal(false)
  let drawer_open = @ui_reactive.use_signal(false)
  let alert_open = @ui_reactive.use_signal(false)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.group(children=[
      @ui_widgets.modal(
        modal_open,
        title="Confirm Action",
        test_id="af-modal",
        children=fn() { [@ui_dsl.text("Modal body")] },
      ),
      @ui_widgets.drawer(
        drawer_open,
        title="Inspector",
        close_on_esc=false,
        test_id="af-drawer",
        children=fn() { [@ui_dsl.text("Drawer body")] },
      ),
      @ui_widgets.alert_dialog(
        alert_open,
        title="Delete Item",
        description="Permanent action.",
        test_id="af-alert",
        on_confirm=fn() { () },
      ),
    ])
  })

  // Initially all closed -> no dialog auto-focus emitted yet
  assert_eq(focused_reqs.length(), 0)

  // 1. Modal closed -> open auto-focuses dialog card and has A11yRole::Dialog
  modal_open.set(true)
  guard id_by_tid.get("af-modal") is Some(modal_id) else {
    fail("expected af-modal")
  }
  assert_eq(roles.get(modal_id.value), Some(@ui_protocol.A11yRole::Dialog))
  assert_true(focused_reqs.contains(modal_id))

  // 2. Drawer closed -> open auto-focuses panel (even when close_on_esc=false) and has A11yRole::Dialog
  focused_reqs.clear()
  drawer_open.set(true)
  guard id_by_tid.get("af-drawer") is Some(drawer_id) else {
    fail("expected af-drawer")
  }
  assert_eq(roles.get(drawer_id.value), Some(@ui_protocol.A11yRole::Dialog))
  assert_true(focused_reqs.contains(drawer_id))

  // 3. AlertDialog closed -> open auto-focuses card and has A11yRole::Dialog
  focused_reqs.clear()
  alert_open.set(true)
  guard id_by_tid.get("af-alert") is Some(alert_id) else {
    fail("expected af-alert")
  }
  assert_eq(roles.get(alert_id.value), Some(@ui_protocol.A11yRole::Dialog))
  assert_true(focused_reqs.contains(alert_id))

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.set_focus_hook(None)
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: number_input Naive UI editable typing, ArrowUp/Down, precision, validator, parse/format, clearable, and placements" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let layouts : Map[UInt32, @ui_protocol.LayoutStyle] = Map([])
  let visuals : Map[UInt32, @ui_protocol.VisualStyle] = Map([])
  let semantics : Map[UInt32, @ui_protocol.A11yProps] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        layouts[id.value] = style
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        visuals[id.value] = style
      @ui_protocol.Command::SetSemantics(id~, props~) =>
        semantics[id.value] = props
      _ => ()
    }
  })

  let val1 = @ui_reactive.use_signal(12.5)
  let changes1 : Array[Double] = []
  let val_even = @ui_reactive.use_signal(4.0)
  let val_fmt = @ui_reactive.use_signal(1000.0)
  let val_nobtn = @ui_reactive.use_signal(5.0)
  let val_ro = @ui_reactive.use_signal(8.0)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      // 1. Default Right placement with precision=2, clearable, prefix/suffix, loading
      @ui_widgets.number_input(
        val1,
        min=0.0,
        max=100.0,
        step=0.5,
        size=@ui_widgets.NumberInputSize::Large,
        precision=2,
        clearable=true,
        loading=true,
        placeholder="Enter amount",
        prefix=fn() { @ui_dsl.text("￥", test_id="ni-prefix") },
        suffix=fn() { @ui_dsl.text("CNY", test_id="ni-suffix") },
        test_id="ni-main",
        on_change=fn(v) { changes1.push(v) },
      ),
      // 2. Both placement + validator (even numbers only) + Small size + Warning status
      @ui_widgets.number_input(
        val_even,
        min=0.0,
        max=20.0,
        step=1.0,
        size=@ui_widgets.NumberInputSize::Small,
        status=@ui_widgets.NumberInputStatus::Warning,
        button_placement=@ui_widgets.NumberInputButtonPlacement::Both,
        validator=fn(v) { v.to_int() % 2 == 0 },
        test_id="ni-even",
      ),
      // 3. Custom parse/format (currency prefix "$ ")
      @ui_widgets.number_input(
        val_fmt,
        min=0.0,
        max=100000.0,
        step=50.0,
        format=fn(v) { "$ \{v.to_int()}" },
        parse=fn(raw) {
          let sb = StringBuilder()
          for ch in raw {
            if (ch >= '0' && ch <= '9') || ch == '.' || ch == '-' {
              sb.write_char(ch)
            }
          }
          let s = sb.to_string()
          if s.length() == 0 {
            None
          } else {
            let mut acc = 0.0
            for ch in s {
              if ch >= '0' && ch <= '9' {
                acc = acc * 10.0 + (ch.to_int() - '0'.to_int()).to_double()
              }
            }
            Some(acc)
          }
        },
        test_id="ni-fmt",
      ),
      // 4. show_button=false + Error status
      @ui_widgets.number_input(
        val_nobtn,
        min=0.0,
        max=10.0,
        step=2.0,
        show_button=false,
        status=@ui_widgets.NumberInputStatus::Error,
        test_id="ni-nobtn",
      ),
      // 5. read_only=true
      @ui_widgets.number_input(
        val_ro,
        min=0.0,
        max=10.0,
        step=1.0,
        read_only=true,
        test_id="ni-ro",
      ),
    ])
  })

  // Size heights: Large=40px, Small=28px, Medium=34px
  let main_id = id_by_tid.get("ni-main").unwrap()
  let even_id = id_by_tid.get("ni-even").unwrap()
  let fmt_id = id_by_tid.get("ni-fmt").unwrap()
  let nobtn_id = id_by_tid.get("ni-nobtn").unwrap()
  assert_eq(
    layouts.get(main_id.value).unwrap().height,
    Some(@ui_protocol.Size::Px(40.0)),
  )
  assert_eq(
    layouts.get(even_id.value).unwrap().height,
    Some(@ui_protocol.Size::Px(28.0)),
  )
  assert_eq(
    layouts.get(nobtn_id.value).unwrap().height,
    Some(@ui_protocol.Size::Px(34.0)),
  )

  // Precision formatting "12.50", prefix/suffix/loading mounted, show_button=false hides buttons
  assert_eq(semantics.get(main_id.value).unwrap().value, Some("12.50"))
  assert_true(id_by_tid.contains("ni-prefix"))
  assert_true(id_by_tid.contains("ni-suffix"))
  assert_true(id_by_tid.contains("ni-main-loading"))
  assert_true(id_by_tid.contains("ni-main-inc"))
  assert_true(id_by_tid.contains("ni-main-dec"))
  assert_eq(id_by_tid.contains("ni-nobtn-inc"), false)
  assert_eq(id_by_tid.contains("ni-nobtn-dec"), false)

  // Error status sets A11Y_STATE_INVALID
  let nobtn_bits = semantics.get(nobtn_id.value).unwrap().state_bits.unwrap_or(
    0U,
  )
  assert_true((nobtn_bits & @ui_protocol.A11Y_STATE_INVALID) != 0U)

  // Click inc / dec buttons on ni-main
  let click_evt = @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::Click,
    x=10.0,
    y=10.0,
    local_x=5.0,
    local_y=5.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
  let inc_hid = handlers
    .get(
      (
        id_by_tid.get("ni-main-inc").unwrap().value,
        @ui_protocol.EventKind::Click.to_byte(),
      ),
    )
    .unwrap()
  assert_true(@ui_protocol.dispatch_event(inc_hid, click_evt))
  assert_eq(val1.peek(), 13.0)
  assert_eq(semantics.get(main_id.value).unwrap().value, Some("13.00"))

  // Direct text typing + precision rounding + Enter commit
  let main_key = handlers
    .get((main_id.value, @ui_protocol.EventKind::KeyDown.to_byte()))
    .unwrap()
  let main_text = handlers
    .get((main_id.value, @ui_protocol.EventKind::TextInput.to_byte()))
    .unwrap()
  // Ctrl+A -> type "18.456" -> Enter => rounded to 18.46, formatted "18.46"
  assert_true(
    @ui_protocol.dispatch_event(
      main_key,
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
      main_text,
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::TextInput,
        content="18.456",
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      main_key,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_ENTER,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(val1.peek(), 18.46)
  assert_eq(semantics.get(main_id.value).unwrap().value, Some("18.46"))

  // ArrowUp / ArrowDown stepping works even when show_button=false
  let nobtn_key = handlers
    .get((nobtn_id.value, @ui_protocol.EventKind::KeyDown.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      nobtn_key,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_UP,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(val_nobtn.peek(), 7.0)
  assert_true(
    @ui_protocol.dispatch_event(
      nobtn_key,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_DOWN,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(val_nobtn.peek(), 5.0)

  // Clearable button appears on hover and resets value to 0.0
  let main_enter = handlers
    .get((main_id.value, @ui_protocol.EventKind::PointerEnter.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      main_enter,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerEnter,
        x=10.0,
        y=10.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  guard id_by_tid.get("ni-main-clear") is Some(clr_id) else {
    fail("expected ni-main-clear on hover")
  }
  let clr_hid = handlers
    .get((clr_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(@ui_protocol.dispatch_event(clr_hid, click_evt))
  assert_eq(val1.peek(), 0.0)
  assert_true(changes1.length() >= 3)

  // Validator rejects odd number "5" on blur and reverts cleanly to "4"
  let even_key = handlers
    .get((even_id.value, @ui_protocol.EventKind::KeyDown.to_byte()))
    .unwrap()
  let even_text = handlers
    .get((even_id.value, @ui_protocol.EventKind::TextInput.to_byte()))
    .unwrap()
  let even_focus = handlers
    .get((even_id.value, @ui_protocol.EventKind::FocusChange.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      even_key,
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
      even_text,
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::TextInput,
        content="5",
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      even_focus,
      @ui_protocol.EventFrame::Focus(focused=false),
    ),
  )
  assert_eq(val_even.peek(), 4.0)
  assert_eq(semantics.get(even_id.value).unwrap().value, Some("4"))

  // Custom parse/format ("$ 1000" -> type "$ 2500" -> Enter -> 2500.0 & "$ 2500")
  assert_eq(semantics.get(fmt_id.value).unwrap().value, Some("$ 1000"))
  let fmt_key = handlers
    .get((fmt_id.value, @ui_protocol.EventKind::KeyDown.to_byte()))
    .unwrap()
  let fmt_text = handlers
    .get((fmt_id.value, @ui_protocol.EventKind::TextInput.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      fmt_key,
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
      fmt_text,
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::TextInput,
        content="$ 2500",
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      fmt_key,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_ENTER,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(val_fmt.peek(), 2500.0)
  assert_eq(semantics.get(fmt_id.value).unwrap().value, Some("$ 2500"))

  // read_only ignores button clicks and typing
  let ro_inc = handlers
    .get(
      (
        id_by_tid.get("ni-ro-inc").unwrap().value,
        @ui_protocol.EventKind::Click.to_byte(),
      ),
    )
    .unwrap()
  let _ = @ui_protocol.dispatch_event(ro_inc, click_evt)
  assert_eq(val_ro.peek(), 8.0)

  let _ = visuals
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: skeleton supports Naive UI animated 120Hz pulse, circle, round, sharp, text, and repeat with clean timer release" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let layouts : Map[UInt32, @ui_protocol.LayoutStyle] = Map([])
  let radii : Map[UInt32, Float] = Map([])
  let bg_history : Map[UInt32, Array[@ui_protocol.Color]] = Map([])
  let transitions : Map[UInt32, @ui_protocol.Transition] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        layouts[id.value] = style
      @ui_protocol.Command::SetVisualStyle(id~, style~) => {
        if style.radius is Some(r) {
          radii[id.value] = r
        }
        if style.bg_color is Some(c) {
          match bg_history.get(id.value) {
            Some(arr) => arr.push(c)
            None => bg_history[id.value] = [c]
          }
        }
      }
      @ui_protocol.Command::SetTransition(id~, transition~, ..) =>
        transitions[id.value] = transition
      _ => ()
    }
  })

  // Static skeleton must NOT activate frame timers
  let (_, static_scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.skeleton(
      width=@ui_protocol.Size::Px(120.0),
      height=@ui_protocol.Size::Px(14.0),
      animated=false,
      sharp=true,
      test_id="sk-static",
    )
  })
  assert_eq(@ui_protocol.has_active_frame_timers(), false)
  let static_id = id_by_tid.get("sk-static").unwrap()
  assert_eq(radii.get(static_id.value), Some((0.0 : Float)))
  static_scope.dispose()

  // Animated skeletons: circle, round, text+repeat=3
  let (_, anim_scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.skeleton(
        height=@ui_protocol.Size::Px(40.0),
        circle=true,
        test_id="sk-circle",
      ),
      @ui_widgets.skeleton(
        width=@ui_protocol.Size::Px(100.0),
        height=@ui_protocol.Size::Px(24.0),
        round=true,
        test_id="sk-round",
      ),
      @ui_widgets.skeleton(text=true, repeat=3, test_id="sk-lines"),
    ])
  })

  assert_eq(@ui_protocol.has_active_frame_timers(), true)
  let circle_id = id_by_tid.get("sk-circle").unwrap()
  let round_id = id_by_tid.get("sk-round").unwrap()
  assert_eq(
    layouts.get(circle_id.value).unwrap().width,
    Some(@ui_protocol.Size::Px(40.0)),
  )
  assert_eq(
    layouts.get(circle_id.value).unwrap().height,
    Some(@ui_protocol.Size::Px(40.0)),
  )
  assert_eq(radii.get(circle_id.value), Some((9999.0 : Float)))
  assert_eq(radii.get(round_id.value), Some((9999.0 : Float)))
  assert_true(id_by_tid.contains("sk-lines-line-0"))
  assert_true(id_by_tid.contains("sk-lines-line-1"))
  assert_true(id_by_tid.contains("sk-lines-line-2"))
  assert_eq(
    transitions.get(circle_id.value),
    Some(
      @ui_protocol.Transition::Tween(
        duration_ms=750.0,
        easing=@ui_protocol.Easing::EaseInOut,
      ),
    ),
  )

  // Advance virtual clock across two half-cycles: bg_color pulses lo -> hi -> lo (zero Signal mutations!)
  let count_before = bg_history.get(circle_id.value).unwrap().length()
  @ui_protocol.notify_frame_step(16.0)
  @ui_protocol.notify_frame_step(750.0)
  let hist = bg_history.get(circle_id.value).unwrap()
  assert_true(hist.length() >= count_before + 2)
  assert_true(hist[hist.length() - 1] != hist[hist.length() - 2])

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  anim_scope.dispose()
  // Cleanup MUST release all frame timers cleanly
  assert_eq(@ui_protocol.has_active_frame_timers(), false)
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "Phase 21B: split_pane drag, date_picker wall-clock, steps contrast, number_input nullable/hold, modal lazy+FocusTrap, input_group no-clip, upload accept_extensions" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  let tid_map : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let visuals : Map[UInt32, @ui_protocol.VisualStyle] = Map([])
  let texts : Map[UInt32, String] = Map([])
  let focused_reqs : Array[@ui_protocol.NodeId] = []
  @ui_protocol.set_focus_hook(Some(fn(nid) { focused_reqs.push(nid) }))
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => tid_map[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        visuals[id.value] = style
      @ui_protocol.Command::SetText(id~, content~) => texts[id.value] = content
      _ => ()
    }
  })

  // 1) split_pane mouse drag + EwResize cursor
  let sp_ratio = @ui_reactive.use_signal((0.5 : Float))
  // 2) date_picker injectable today
  let dp_val = @ui_reactive.use_signal("")
  // 3) number_input nullable clear + press-and-hold
  let ni_val = @ui_reactive.use_signal(10.0)
  let ni_cleared : Ref[Bool] = Ref(false)
  // 4) modal lazy mount (0 nodes when closed) + FocusTrap + restore focus
  let modal_open = @ui_reactive.use_signal(false)
  let modal_trap = @ui_base.FocusTrapState::new(focusable_ids=["a", "b"])
  let trigger_id = @ui_protocol.NodeId::new(999U)
  // 5) upload accept_extensions + on_rejected
  let up_files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]] = @ui_reactive.use_signal([],
  )
  let up_accepted : Array[String] = []
  let up_rejected : Array[String] = []

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.split_pane(
        sp_ratio,
        fn() { @ui_dsl.text("L") },
        fn() { @ui_dsl.text("R") },
        test_id="sp21",
      ),
      @ui_widgets.date_picker(dp_val, today=(2027, 8, 20), test_id="dp21"),
      @ui_widgets.number_input(
        ni_val,
        min=0.0,
        max=100.0,
        step=2.0,
        clearable=true,
        nullable=true,
        placeholder="Empty",
        on_clear=fn() { ni_cleared.val = true },
        test_id="ni21",
      ),
      @ui_widgets.modal(
        modal_open,
        title="LazyModal",
        focus_trap=modal_trap,
        restore_focus_to=trigger_id,
        test_id="m21",
        children=fn() { [@ui_dsl.text("Body", test_id="m21-body")] },
      ),
      @ui_widgets.input_group(
        [@ui_widgets.input_group_label("https://"), @ui_widgets.button("Go")],
        test_id="ig21",
      ),
      @ui_widgets.upload(
        up_files,
        trigger_mode=@ui_widgets.UploadTriggerMode::Dragger,
        accept_extensions=[".png", ".jpg"],
        on_drop_paths=fn(ps) {
          for p in ps {
            up_accepted.push(p)
          }
        },
        on_rejected=fn(ps) {
          for p in ps {
            up_rejected.push(p)
          }
        },
        test_id="up21",
      ),
    ])
  })

  // Check split_pane handle cursor and drag resizing
  let sp_h = tid_map.get("sp21-handle").unwrap()
  assert_eq(
    visuals.get(sp_h.value).bind(fn(v) { v.cursor }),
    Some(@ui_protocol.CursorIcon::EwResize),
  )
  let sp_down = handlers
    .get((sp_h.value, @ui_protocol.EventKind::PointerDown.to_byte()))
    .unwrap()
  let sp_move = handlers
    .get((sp_h.value, @ui_protocol.EventKind::PointerMove.to_byte()))
    .unwrap()
  let sp_up = handlers
    .get((sp_h.value, @ui_protocol.EventKind::PointerUp.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      sp_down,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=200.0,
        y=50.0,
        local_x=3.0,
        local_y=50.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      sp_move,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=280.0,
        y=50.0,
        local_x=83.0,
        local_y=50.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      sp_up,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=280.0,
        y=50.0,
        local_x=83.0,
        local_y=50.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(sp_ratio.peek() > (0.65 : Float))

  // Check date_picker today uses injected (2027, 8, 20)
  let dp_trig = tid_map.get("dp21-trigger").unwrap()
  let dp_clk = handlers
    .get((dp_trig.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      dp_clk,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=5.0,
        y=5.0,
        local_x=2.0,
        local_y=2.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  let dp_today = tid_map.get("dp21-today").unwrap()
  let dp_today_clk = handlers
    .get((dp_today.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      dp_today_clk,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=5.0,
        y=5.0,
        local_x=2.0,
        local_y=2.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(dp_val.peek(), "2027-08-20")

  // Check number_input press-and-hold auto-repeat + nullable clear
  let inc_id = tid_map.get("ni21-inc").unwrap()
  let inc_down = handlers
    .get((inc_id.value, @ui_protocol.EventKind::PointerDown.to_byte()))
    .unwrap()
  let inc_up = handlers
    .get((inc_id.value, @ui_protocol.EventKind::PointerUp.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      inc_down,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=2.0,
        y=2.0,
        local_x=2.0,
        local_y=2.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(ni_val.peek(), 12.0)
  // Step 400ms (initial hold repeat) + 80ms (second repeat) -> 16.0
  @ui_protocol.notify_frame_step(400.0)
  @ui_protocol.notify_frame_step(80.0)
  assert_eq(ni_val.peek(), 16.0)
  assert_true(
    @ui_protocol.dispatch_event(
      inc_up,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=2.0,
        y=2.0,
        local_x=2.0,
        local_y=2.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  // Hover ni21 to show clear button, click clear -> nullable empty state
  let ni_id = tid_map.get("ni21").unwrap()
  let ni_enter = handlers
    .get((ni_id.value, @ui_protocol.EventKind::PointerEnter.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      ni_enter,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerEnter,
        x=2.0,
        y=2.0,
        local_x=2.0,
        local_y=2.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  let clr_id = tid_map.get("ni21-clear").unwrap()
  let clr_clk = handlers
    .get((clr_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      clr_clk,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=2.0,
        y=2.0,
        local_x=2.0,
        local_y=2.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(ni_cleared.val)

  // Check modal lazy mount: closed modal created ZERO body nodes!
  assert_true(!tid_map.contains("m21"))
  assert_true(!tid_map.contains("m21-body"))
  assert_true(!modal_trap.is_active())
  modal_open.set(true)
  assert_true(tid_map.contains("m21"))
  assert_true(tid_map.contains("m21-body"))
  assert_true(modal_trap.is_active())
  assert_eq(modal_trap.current_focus(), Some("a"))
  let m_id = tid_map.get("m21").unwrap()
  let m_key = handlers
    .get((m_id.value, @ui_protocol.EventKind::KeyDown.to_byte()))
    .unwrap()
  // Tab advances inside FocusTrapState
  assert_true(
    @ui_protocol.dispatch_event(
      m_key,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_TAB,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(modal_trap.current_focus(), Some("b"))
  // Escape closes modal, deactivates trap, and restores focus to trigger_id
  focused_reqs.clear()
  assert_true(
    @ui_protocol.dispatch_event(
      m_key,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_ESCAPE,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(modal_open.peek(), false)
  assert_true(!modal_trap.is_active())
  assert_true(focused_reqs.contains(trigger_id))

  // Check input_group does NOT set clip_overflow=true
  let ig_id = tid_map.get("ig21").unwrap()
  assert_true(
    visuals.get(ig_id.value).bind(fn(v) { v.clip_overflow }) != Some(true),
  )

  // Check upload accept_extensions filters accepted vs rejected paths
  let up_zone = tid_map.get("up21-area").unwrap()
  let up_drop = handlers
    .get((up_zone.value, @ui_protocol.EventKind::FileDrop.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      up_drop,
      @ui_protocol.EventFrame::FileDrop(
        paths=["photo.png", "notes.txt", "cover.JPG"],
        x=10.0,
        y=10.0,
      ),
    ),
  )
  assert_eq(up_accepted, ["photo.png", "cover.JPG"])
  assert_eq(up_rejected, ["notes.txt"])

  scope.dispose()
  @ui_protocol.set_focus_hook(None)
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 21C: popover, popselect, tooltip delay, pagination slots/jumper, tag, badge_overlay, and spin_box" {
  @ui_protocol.reset_bridge()
  let tid_map : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let texts : Map[UInt32, String] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => tid_map[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetText(id~, content~) => texts[id.value] = content
      _ => ()
    }
  })

  let pop_open = @ui_reactive.use_signal(false)
  let ps_val = @ui_reactive.use_signal("a")
  let page = @ui_reactive.use_signal(1)
  let tag_chk = @ui_reactive.use_signal(false)
  let tag_closed : Ref[Bool] = Ref(false)
  let badge_cnt = @ui_reactive.use_signal(120)
  let spin_loading = @ui_reactive.use_signal(false)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.popover(
        trigger=fn() { @ui_dsl.text("OpenPop") },
        content=fn() { @ui_dsl.text("PopBody", test_id="pop21-body") },
        placement=@ui_base.FloatingPlacement::BottomStart,
        trigger_mode=@ui_widgets.PopoverTrigger::Click,
        open=pop_open,
        test_id="pop21",
      ),
      @ui_widgets.popselect(
        ps_val,
        [("a", "Alpha"), ("b", "Beta")],
        trigger=fn() { @ui_dsl.text("Pick") },
        test_id="ps21",
      ),
      @ui_widgets.tooltip(
        "Delayed tip",
        @ui_dsl.text("Hover"),
        delay_ms=200.0,
        test_id="tip21",
      ),
      @ui_widgets.pagination(
        page,
        20,
        item_count=200,
        show_quick_jumper=true,
        test_id="pg21",
      ),
      @ui_widgets.tag(
        "MoonBit",
        variant=@ui_widgets.TagVariant::Info,
        closable=true,
        checkable=true,
        checked=tag_chk,
        on_close=fn() { tag_closed.val = true },
        test_id="tag21",
      ),
      @ui_widgets.badge_overlay(
        @ui_dsl.text("Inbox"),
        count=fn() { badge_cnt.get() },
        max=99,
        test_id="bdg21",
      ),
      @ui_widgets.spin_box(
        fn() { spin_loading.get() },
        @ui_dsl.text("Content"),
        description="Loading...",
        delay_ms=100.0,
        test_id="spn21",
      ),
    ])
  })

  // Popover lazy mount
  assert_true(!tid_map.contains("pop21-body"))
  pop_open.set(true)
  assert_true(tid_map.contains("pop21-body"))

  // Tooltip delay_ms=200: hover then step 100ms (still hidden), step 120ms (shown!)
  let tip_id = tid_map.get("tip21").unwrap()
  let tip_enter = handlers
    .get((tip_id.value, @ui_protocol.EventKind::PointerEnter.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      tip_enter,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerEnter,
        x=1.0,
        y=1.0,
        local_x=1.0,
        local_y=1.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  @ui_protocol.notify_frame_step(100.0)
  assert_true(!tid_map.contains("tip21-content"))
  @ui_protocol.notify_frame_step(120.0)
  assert_true(tid_map.contains("tip21-content"))

  // Pagination: total=20 shows page 1, fast-next, page 20; clicking fast-next jumps to page 6
  assert_true(tid_map.contains("pg21-page-1"))
  assert_true(tid_map.contains("pg21-fast-next"))
  assert_true(tid_map.contains("pg21-page-20"))
  let fn_id = tid_map.get("pg21-fast-next").unwrap()
  let fn_clk = handlers
    .get((fn_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      fn_clk,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=1.0,
        y=1.0,
        local_x=1.0,
        local_y=1.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(page.peek(), 6)

  // Tag checkable + closable
  let tag_id = tid_map.get("tag21").unwrap()
  let tag_clk = handlers
    .get((tag_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      tag_clk,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=1.0,
        y=1.0,
        local_x=1.0,
        local_y=1.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(tag_chk.peek(), true)
  let tc_id = tid_map.get("tag21-close").unwrap()
  let tc_clk = handlers
    .get((tc_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      tc_clk,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=1.0,
        y=1.0,
        local_x=1.0,
        local_y=1.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(tag_closed.val, true)

  // Badge overlay caps 120 to "99+"
  let mut found_99plus = false
  texts.each(fn(_, s) { if s == "99+" { found_99plus = true } })
  assert_true(found_99plus)

  // SpinBox anti-flicker delay_ms=100
  spin_loading.set(true)
  @ui_protocol.notify_frame_step(50.0)
  assert_true(!tid_map.contains("spn21-mask"))
  @ui_protocol.notify_frame_step(60.0)
  assert_true(tid_map.contains("spn21-mask"))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "ui_widgets: number_input native PointerDown clear (no text-drag fallthrough) and animated loading spinner" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let visuals : Map[UInt32, @ui_protocol.VisualStyle] = Map([])
  let image_nodes : Array[UInt32] = []
  let transform_count : Ref[Int32] = Ref(0)
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        visuals[id.value] = style
      @ui_protocol.Command::SetImage(id~, ..) => image_nodes.push(id.value)
      @ui_protocol.Command::SetTransform(..) =>
        transform_count.val = transform_count.val + 1
      _ => ()
    }
  })

  let val_std = @ui_reactive.use_signal(42.0)
  let val_null = @ui_reactive.use_signal(15.0)
  let val_load = @ui_reactive.use_signal(7.0)
  let std_clears : Ref[Int32] = Ref(0)
  let null_clears : Ref[Int32] = Ref(0)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.number_input(
        val_std,
        min=0.0,
        max=100.0,
        clearable=true,
        on_clear=fn() { std_clears.val = std_clears.val + 1 },
        test_id="ni-native-clr",
      ),
      @ui_widgets.number_input(
        val_null,
        min=0.0,
        max=100.0,
        clearable=true,
        nullable=true,
        on_clear=fn() { null_clears.val = null_clears.val + 1 },
        test_id="ni-native-null",
      ),
      @ui_widgets.number_input(val_load, loading=true, test_id="ni-native-load"),
    ])
  })

  // 1) Non-nullable clear button binds PointerDown/PointerUp with Pointer cursor
  // and clears on native blur -> PointerDown -> PointerUp without needing Click.
  let std_id = id_by_tid.get("ni-native-clr").unwrap().value
  let std_clr_id = id_by_tid.get("ni-native-clr-clear").unwrap().value
  assert_eq(
    visuals.get(std_clr_id).bind(fn(v) { v.cursor }),
    Some(@ui_protocol.CursorIcon::Pointer),
  )
  let h_std_foc = handlers
    .get((std_id, @ui_protocol.EventKind::FocusChange.to_byte()))
    .unwrap()
  let h_std_down = handlers
    .get((std_clr_id, @ui_protocol.EventKind::PointerDown.to_byte()))
    .unwrap()
  let h_std_up = handlers
    .get((std_clr_id, @ui_protocol.EventKind::PointerUp.to_byte()))
    .unwrap()
  let h_std_clk = handlers
    .get((std_clr_id, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      h_std_foc,
      @ui_protocol.EventFrame::Focus(focused=true),
    ),
  )
  // Native platform_window blurs parent input before dispatching PointerDown to child clear button
  assert_true(
    @ui_protocol.dispatch_event(
      h_std_foc,
      @ui_protocol.EventFrame::Focus(focused=false),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      h_std_down,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=120.0,
        y=17.0,
        local_x=8.0,
        local_y=8.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      h_std_up,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=120.0,
        y=17.0,
        local_x=8.0,
        local_y=8.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(val_std.peek(), 0.0)
  assert_eq(std_clears.val, 1)
  // Trailing synthetic Click after PointerDown must not double-fire on_clear
  assert_true(
    @ui_protocol.dispatch_event(
      h_std_clk,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=120.0,
        y=17.0,
        local_x=8.0,
        local_y=8.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(std_clears.val, 1)

  // 2) Nullable clear button also clears on native PointerDown without Click
  let null_clr_id = id_by_tid.get("ni-native-null-clear").unwrap().value
  let h_null_down = handlers
    .get((null_clr_id, @ui_protocol.EventKind::PointerDown.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      h_null_down,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=120.0,
        y=50.0,
        local_x=8.0,
        local_y=8.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(null_clears.val, 1)

  // 3) Loading indicator uses the animated arc spinner (SetImage + frame-step rotation)
  assert_true(id_by_tid.contains("ni-native-load-loading"))
  assert_true(image_nodes.length() > 0)
  let before_xf = transform_count.val
  @ui_protocol.notify_frame_step(16.0)
  assert_true(transform_count.val > before_xf)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Regression: dropdown_menu bounds width and toast_host runs GPU exit transition on dismiss" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let widths : Map[UInt32, @ui_protocol.Size] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        if style.width is Some(w) {
          widths[id.value] = w
        }
      _ => ()
    }
  })

  let menu_open = @ui_reactive.use_signal(true)
  let toasts = @ui_widgets.ToastStore::new()
  let tid = toasts.push("Done", description="Saved cleanly")
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.dropdown_menu(
        "Open",
        [@ui_widgets.MenuActionItem::new(id="edit", label="Edit", fn() { () })],
        open=menu_open,
        test_id="dd-bound",
      ),
      @ui_widgets.toast_host(toasts, test_id="th-exit"),
    ])
  })

  // Dropdown menu card must have explicit bounded pixel width (never viewport-wide Auto/Fill)
  let menu_id = id_by_tid.get("dd-bound-menu").unwrap()
  assert_eq(widths.get(menu_id.value), Some(@ui_protocol.Size::Px(216.0)))

  // Removing toast initiates GPU exit slide/fade animation before unmounting
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)
  toasts.dismiss(tid)
  assert_true(@ui_dsl.active_exiting_transition_count() >= 1)
  let _ = @ui_dsl.tick_exiting_transitions(300.0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}
