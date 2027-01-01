///|
test "Phase 19.3: workspace skeleton widgets (sidebar, toolbar, status_bar, menubar, steps) mount with zero untracked reads" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let active_nav = @ui_reactive.use_signal("home")
  let collapsed = @ui_reactive.use_signal(false)
  let active_menu = @ui_reactive.use_signal("")
  let cur_step = @ui_reactive.use_signal(1)
  let clicked_menu = Ref(false)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.menubar(
        [
          @ui_widgets.MenubarMenu::new(id="file", label="File", [
            @ui_widgets.MenuActionItem::new(
              id="new",
              label="New",
              shortcut="Ctrl+N",
              fn() { clicked_menu.val = true },
            ),
          ]),
        ],
        active_menu~,
        test_id="p19-menubar",
      ),
      @ui_widgets.toolbar(
        left=[@ui_widgets.button("Save")],
        center=[@ui_dsl.text("Workspace")],
        right=[@ui_widgets.kbd(["Ctrl", "K"])],
        test_id="p19-toolbar",
      ),
      @ui_widgets.sidebar(
        active_nav,
        [
          @ui_widgets.SidebarItem::new(
            id="home",
            label="Home",
            icon="H",
            section="GENERAL",
          ),
          @ui_widgets.SidebarItem::new(
            id="settings",
            label="Settings",
            icon="S",
            badge="2",
            section="GENERAL",
          ),
        ],
        collapsed~,
        test_id="p19-sidebar",
      ),
      @ui_widgets.steps(
        cur_step,
        [
          @ui_widgets.StepItem::new(title="Account", description="Sign in"),
          @ui_widgets.StepItem::new(title="Workspace", description="Choose dir"),
          @ui_widgets.StepItem::new(title="Ready"),
        ],
        test_id="p19-steps",
      ),
      @ui_widgets.status_bar(
        left=[
          @ui_widgets.StatusBarItem::new(id="branch", text="main", accent=true),
        ],
        right=[@ui_widgets.StatusBarItem::new(id="enc", text="UTF-8")],
        test_id="p19-statusbar",
      ),
    ])
  })

  // Toggle sidebar collapse & active step & active menu
  collapsed.set(true)
  active_menu.set("file")
  cur_step.set(2)
  assert_eq(collapsed.peek(), true)
  assert_eq(active_menu.peek(), "file")
  assert_eq(cur_step.peek(), 2)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "Phase 19.3: info display widgets (avatar, empty_state, stat_card, descriptions, timeline, kbd, tree_view)" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let metric = @ui_reactive.use_signal(128)
  let selected_tree = @ui_reactive.use_signal("src")
  let expanded_tree = @ui_reactive.use_signal(["src"])

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.avatar(
        "Ada Lovelace",
        status=@ui_widgets.AvatarStatus::Online,
        test_id="p19-avatar",
      ),
      @ui_widgets.empty_state(
        "No items yet",
        description="Create your first project",
        action_label="Create",
        test_id="p19-empty",
      ),
      @ui_widgets.stat_card(
        "Active Users",
        fn() { "\{metric.get()}" },
        trend="+12%",
        subtitle="Last 24h",
        test_id="p19-stat",
      ),
      @ui_widgets.descriptions(
        [
          @ui_widgets.DescriptionItem::new(label="Version", value="0.19.0"),
          @ui_widgets.DescriptionItem::new(label="Target", value="Native AOT"),
        ],
        title="Build Info",
        columns=2,
        test_id="p19-desc",
      ),
      @ui_widgets.timeline(
        [
          @ui_widgets.TimelineItem::new(
            title="Compiled",
            timestamp="09:30",
            tone=@ui_widgets.TimelineTone::Success,
          ),
          @ui_widgets.TimelineItem::new(
            title="Deployed",
            timestamp="09:35",
            tone=@ui_widgets.TimelineTone::Info,
          ),
        ],
        test_id="p19-timeline",
      ),
      @ui_widgets.kbd(["Ctrl", "Shift", "P"], test_id="p19-kbd"),
      @ui_widgets.tree_view(
        [
          { id: "src", label: "src", depth: 0, has_children: true, },
          { id: "main", label: "main.mbt", depth: 1, has_children: false, },
        ],
        selected=selected_tree,
        expanded=expanded_tree,
        test_id="p19-tree",
      ),
    ])
  })

  metric.set(256)
  assert_eq(metric.peek(), 256)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "Phase 19.3: feedback & input widgets (alert exit animation, spinner, result_view, file_dropzone, color_picker, pin_input)" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let alert_visible = @ui_reactive.use_signal(true)
  let dropped_files : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([],
  )
  let picked_color = @ui_reactive.use_signal(@ui_protocol.Color::hex(0x2080F0U))
  let pin_val = @ui_reactive.use_signal("")
  let completed_pin = Ref("")

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.alert(
        "Update Available",
        description="Version 2.0 is ready",
        variant=@ui_widgets.AlertVariant::Info,
        closable=true,
        visible=alert_visible,
        test_id="p19-alert",
      ),
      @ui_widgets.spinner(
        size=@ui_widgets.SpinnerSize::Md,
        label="Loading...",
        test_id="p19-spinner",
      ),
      @ui_widgets.result_view(
        @ui_widgets.ResultStatus::Success,
        "All Done",
        subtitle="Workspace synced",
        actions=[@ui_widgets.button("Open")],
        test_id="p19-result",
      ),
      @ui_widgets.file_dropzone(
        dropped_files,
        accept_extensions=[".png", ".jpg"],
        test_id="p19-dropzone",
      ),
      @ui_widgets.color_picker(picked_color, test_id="p19-color"),
      @ui_widgets.pin_input(
        pin_val,
        length=4,
        on_complete=fn(code) { completed_pin.val = code },
        test_id="p19-pin",
      ),
    ])
  })

  // Dismiss alert -> Naive UI height-expand exit transition queued!
  alert_visible.set(false)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  let done = @ui_dsl.tick_exiting_transitions(350.0)
  assert_eq(done, 1)

  // Verify hex color parsing helper
  assert_eq(
    @ui_widgets.parse_hex_color("#18A058"),
    Some(@ui_protocol.Color::rgb(0x18, 0xA0, 0x58)),
  )
  assert_true(@ui_widgets.parse_hex_color("invalid") is None)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: tree_view supports checkable checkboxes, hover, and branch expand/collapse" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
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

  let selected = @ui_reactive.use_signal("src")
  let expanded = @ui_reactive.use_signal(["src"])
  let checked : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let last_checked : Ref[Array[String]] = Ref([])

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.tree_view(
      [
        { id: "src", label: "src", depth: 0, has_children: true, },
        { id: "main", label: "main.mbt", depth: 1, has_children: false, },
      ],
      selected~,
      expanded~,
      checkable=true,
      checked~,
      on_check=fn(arr) { last_checked.val = arr },
      test_id="polish-tree",
    )
  })

  // Toggle checkbox on leaf node
  guard id_by_tid.get("tree-check-main") is Some(chk_id) else {
    fail("expected tree-check-main")
  }
  guard handlers.get((chk_id.value, @ui_protocol.EventKind::Click.to_byte()))
    is Some(chk_hid) else {
    fail("expected Click handler on tree checkbox")
  }
  assert_true(
    @ui_protocol.dispatch_event(
      chk_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=10.0,
        y=10.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(checked.peek(), ["main"])
  assert_eq(last_checked.val, ["main"])

  // Click branch node collapses it
  guard id_by_tid.get("tree-node-src") is Some(src_id) else {
    fail("expected tree-node-src")
  }
  guard handlers.get((src_id.value, @ui_protocol.EventKind::Click.to_byte()))
    is Some(src_hid) else {
    fail("expected Click on tree-node-src")
  }
  assert_true(
    @ui_protocol.dispatch_event(
      src_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=10.0,
        y=10.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(expanded.peek().length(), 0)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: input_otp / pin_input handles cell click, typing, overwriting, backspace, arrows, paste, and unique test_ids" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let focused_reqs : Array[@ui_protocol.NodeId] = []
  @ui_protocol.set_focus_hook(Some(fn(nid) { focused_reqs.push(nid) }))
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      _ => ()
    }
  })

  let otp_a = @ui_reactive.use_signal("")
  let otp_b = @ui_reactive.use_signal("")
  let completed = Ref("")

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.input_otp(
        otp_a,
        length=4,
        on_complete=fn(code) { completed.val = code },
        test_id="otp-a",
      ),
      @ui_widgets.pin_input(otp_b, length=4, test_id="otp-b"),
    ])
  })

  // Unique prefixed cell test_ids prevent collision between sibling OTP inputs
  assert_true(id_by_tid.contains("otp-a-cell-0"))
  assert_true(id_by_tid.contains("otp-a-cell-3"))
  assert_true(id_by_tid.contains("otp-b-cell-0"))
  assert_true(id_by_tid.get("otp-a-cell-0") != id_by_tid.get("otp-b-cell-0"))

  let cell0 = id_by_tid.get("otp-a-cell-0").unwrap()
  let cell1 = id_by_tid.get("otp-a-cell-1").unwrap()

  // Clicking cell 0 focuses it and accepts TextInput directly on the cell!
  let click0 = handlers
    .get((cell0.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  let text0 = handlers
    .get((cell0.value, @ui_protocol.EventKind::TextInput.to_byte()))
    .unwrap()
  let key0 = handlers
    .get((cell0.value, @ui_protocol.EventKind::KeyDown.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      click0,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=10.0,
        y=10.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(focused_reqs.contains(cell0))

  // Type 1, 2, 3, 4 -> fills all 4 slots and triggers on_complete
  for ch in ["1", "2", "3", "4"] {
    assert_true(
      @ui_protocol.dispatch_event(
        text0,
        @ui_protocol.EventFrame::Text(
          kind=@ui_protocol.EventKind::TextInput,
          content=ch,
        ),
      ),
    )
  }
  assert_eq(otp_a.peek(), "1234")
  assert_eq(completed.val, "1234")

  // Click cell 1 and overwrite with '9' -> "1934"
  let click1 = handlers
    .get((cell1.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  let text1 = handlers
    .get((cell1.value, @ui_protocol.EventKind::TextInput.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      click1,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=50.0,
        y=10.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      text1,
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::TextInput,
        content="9",
      ),
    ),
  )
  assert_eq(otp_a.peek(), "1934")

  // ArrowLeft back to slot 1, Backspace clears slot 1 -> "134", second Backspace clears slot 0 -> "34"
  assert_true(
    @ui_protocol.dispatch_event(
      key0,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_LEFT,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      key0,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_BACKSPACE,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(otp_a.peek(), "134")
  assert_true(
    @ui_protocol.dispatch_event(
      key0,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_BACKSPACE,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(otp_a.peek(), "34")

  // Paste "5678" via Ctrl+V at slot 0 -> distributes across all 4 slots
  @ui_protocol.clipboard_set_text("5678")
  assert_true(
    @ui_protocol.dispatch_event(
      key0,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_V,
        modifiers=@ui_protocol.KEY_MOD_CTRL,
        repeat=false,
      ),
    ),
  )
  assert_eq(otp_a.peek(), "5678")
  assert_eq(completed.val, "5678")

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.set_focus_hook(None)
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: tabs slides left on tab1->tab2, slides right on tab2->tab1, with full-width indicator and hover" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let transforms : Array[(UInt32, @ui_protocol.Transform2D)] = []
  let exit_transforms : Array[(UInt32, @ui_protocol.Transform2D)] = []
  let layouts : Array[(UInt32, @ui_protocol.LayoutStyle)] = []
  let visuals : Map[UInt32, @ui_protocol.VisualStyle] = Map([])

  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetTransform(id~, transform~) =>
        transforms.push((id.value, transform))
      @ui_protocol.Command::SetTransformWithVelocity(id~, transform~, ..) =>
        exit_transforms.push((id.value, transform))
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        layouts.push((id.value, style))
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        visuals[id.value] = style
      _ => ()
    }
  })

  let active = @ui_reactive.use_signal("tab1")
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.tabs(
      active,
      [
        @ui_widgets.TabItem::new(id="tab1", label="概览 Overview", fn() {
          @ui_dsl.text("Tab 1 content")
        }),
        @ui_widgets.TabItem::new(id="tab2", label="设置 Settings", fn() {
          @ui_dsl.text("Tab 2 content")
        }),
      ],
      test_id="dir-tabs",
    )
  })

  guard id_by_tid.get("dir-tabs-tab-tab1") is Some(tab1_btn) else {
    fail("expected dir-tabs-tab-tab1")
  }
  guard id_by_tid.get("dir-tabs-panel-tab1") is Some(pane1_id) else {
    fail("expected initial dir-tabs-panel-tab1")
  }
  // Tab headers advertise Pointer cursor.
  assert_eq(
    visuals.get(tab1_btn.value).bind(fn(v) { v.cursor }),
    Some(@ui_protocol.CursorIcon::Pointer),
  )

  // Switch tab1 -> tab2: tab1 exits LEFT (to_tx < 0) in Absolute layout, tab2 enters from RIGHT (from_tx > 0).
  transforms.clear()
  exit_transforms.clear()
  layouts.clear()
  active.set("tab2")

  guard id_by_tid.get("dir-tabs-panel-tab2") is Some(pane2_id) else {
    fail("expected dir-tabs-panel-tab2")
  }
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  let mut pane1_detached_abs = false
  for entry in layouts {
    if entry.0 == pane1_id.value &&
      entry.1.position == Some(@ui_protocol.PositionMode::Absolute) {
      pane1_detached_abs = true
    }
  }
  assert_true(pane1_detached_abs)

  let mut pane1_exited_left = false
  for entry in exit_transforms {
    if entry.0 == pane1_id.value && entry.1.tx < (0.0 : Float) {
      pane1_exited_left = true
    }
  }
  assert_true(pane1_exited_left)

  let mut pane2_entered_from_right = false
  for entry in transforms {
    if entry.0 == pane2_id.value && entry.1.tx > (0.0 : Float) {
      pane2_entered_from_right = true
    }
  }
  assert_true(pane2_entered_from_right)

  // Settle exiting tab1 transition
  assert_eq(@ui_dsl.tick_exiting_transitions(260.0), 1)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  // Switch tab2 -> tab1: reverses direction! tab2 exits RIGHT (to_tx > 0), new tab1 enters from LEFT (from_tx < 0).
  transforms.clear()
  exit_transforms.clear()
  active.set("tab1")

  guard id_by_tid.get("dir-tabs-panel-tab1") is Some(pane1_new_id) else {
    fail("expected remounted dir-tabs-panel-tab1")
  }
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  let mut pane2_exited_right = false
  for entry in exit_transforms {
    if entry.0 == pane2_id.value && entry.1.tx > (0.0 : Float) {
      pane2_exited_right = true
    }
  }
  assert_true(pane2_exited_right)

  let mut pane1_entered_from_left = false
  for entry in transforms {
    if entry.0 == pane1_new_id.value && entry.1.tx < (0.0 : Float) {
      pane1_entered_from_left = true
    }
  }
  assert_true(pane1_entered_from_left)

  // Hover on inactive tab2 triggers PointerEnter/PointerLeave cleanly without diagnostics.
  guard id_by_tid.get("dir-tabs-tab-tab2") is Some(tab2_btn) else {
    fail("expected dir-tabs-tab-tab2")
  }
  let enter_hid = handlers
    .get((tab2_btn.value, @ui_protocol.EventKind::PointerEnter.to_byte()))
    .unwrap()
  let leave_hid = handlers
    .get((tab2_btn.value, @ui_protocol.EventKind::PointerLeave.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      enter_hid,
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
  assert_true(
    @ui_protocol.dispatch_event(
      leave_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerLeave,
        x=10.0,
        y=10.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )

  let _ = @ui_dsl.tick_exiting_transitions(300.0)
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: modal drags within viewport bounds, clamps all 4 edges, and close button still closes" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()
  @ui_protocol.set_viewport_size(800.0, 600.0)

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let latest_transform : Map[UInt32, @ui_protocol.Transform2D] = Map([])
  let latest_visual : Map[UInt32, @ui_protocol.VisualStyle] = Map([])

  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetTransform(id~, transform~) =>
        latest_transform[id.value] = transform
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        latest_visual[id.value] = style
      _ => ()
    }
  })

  let open = @ui_reactive.use_signal(true)
  let closed_count = Ref(0)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.modal(
      open,
      title="Draggable Modal",
      width=420.0,
      on_close=fn() { closed_count.val = closed_count.val + 1 },
      test_id="drag-modal",
      children=fn() { [@ui_dsl.text("Modal body")] },
    )
  })

  guard id_by_tid.get("drag-modal") is Some(card_id) else {
    fail("expected drag-modal card")
  }
  guard id_by_tid.get("drag-modal-drag-handle") is Some(handle_id) else {
    fail("expected drag-modal-drag-handle")
  }
  guard id_by_tid.get("drag-modal-close") is Some(close_id) else {
    fail("expected drag-modal-close")
  }

  // Close button has Pointer cursor and MUST NOT bind PointerDown (so window.mbt click always works).
  assert_eq(
    latest_visual.get(close_id.value).bind(fn(v) { v.cursor }),
    Some(@ui_protocol.CursorIcon::Pointer),
  )
  assert_true(
    handlers.get(
      (close_id.value, @ui_protocol.EventKind::PointerDown.to_byte()),
    )
    is None,
  )
  // Drag handle advertises Grab cursor before drag.
  assert_eq(
    latest_visual.get(handle_id.value).bind(fn(v) { v.cursor }),
    Some(@ui_protocol.CursorIcon::Grab),
  )

  // Report centered base layout rect of dialog_card: (190, 150, 420, 300) in 800x600 viewport.
  let layout_hid = handlers
    .get((card_id.value, @ui_protocol.EventKind::LayoutChanged.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      layout_hid,
      @ui_protocol.EventFrame::LayoutChanged(
        x=190.0,
        y=150.0,
        width=420.0,
        height=300.0,
      ),
    ),
  )

  let down_hid = handlers
    .get((handle_id.value, @ui_protocol.EventKind::PointerDown.to_byte()))
    .unwrap()
  let move_hid = handlers
    .get((handle_id.value, @ui_protocol.EventKind::PointerMove.to_byte()))
    .unwrap()
  let up_hid = handlers
    .get((handle_id.value, @ui_protocol.EventKind::PointerUp.to_byte()))
    .unwrap()

  // Start drag at (300, 170) -> cursor switches to Grabbing.
  assert_true(
    @ui_protocol.dispatch_event(
      down_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=300.0,
        y=170.0,
        local_x=50.0,
        local_y=12.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(
    latest_visual.get(handle_id.value).bind(fn(v) { v.cursor }),
    Some(@ui_protocol.CursorIcon::Grabbing),
  )

  // Drag within bounds by (+50, +30) -> transform translates by (50, 30).
  assert_true(
    @ui_protocol.dispatch_event(
      move_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=350.0,
        y=200.0,
        local_x=50.0,
        local_y=12.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(
    latest_transform.get(card_id.value),
    Some(@ui_protocol.Transform2D::translate(50.0, 30.0)),
  )

  // Drag far beyond TOP-LEFT (-500, -500) -> clamped strictly to (-190, -150) so left >= 0, top >= 0!
  assert_true(
    @ui_protocol.dispatch_event(
      move_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=-500.0,
        y=-500.0,
        local_x=0.0,
        local_y=0.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  let tr_tl = latest_transform.get(card_id.value).unwrap()
  assert_eq(tr_tl.tx, (-190.0 : Float))
  assert_eq(tr_tl.ty, (-150.0 : Float))
  assert_eq((190.0 : Float) + tr_tl.tx, (0.0 : Float))
  assert_eq((150.0 : Float) + tr_tl.ty, (0.0 : Float))

  // Drag far beyond BOTTOM-RIGHT (+1200, +1200) -> clamped strictly to (+190, +150) so right <= 800, bottom <= 600!
  assert_true(
    @ui_protocol.dispatch_event(
      move_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=1200.0,
        y=1200.0,
        local_x=0.0,
        local_y=0.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  let tr_br = latest_transform.get(card_id.value).unwrap()
  assert_eq(tr_br.tx, (190.0 : Float))
  assert_eq(tr_br.ty, (150.0 : Float))
  assert_eq((190.0 : Float) + tr_br.tx + (420.0 : Float), (800.0 : Float))
  assert_eq((150.0 : Float) + tr_br.ty + (300.0 : Float), (600.0 : Float))

  // PointerUp ends drag and restores Grab cursor.
  assert_true(
    @ui_protocol.dispatch_event(
      up_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=1200.0,
        y=1200.0,
        local_x=0.0,
        local_y=0.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(
    latest_visual.get(handle_id.value).bind(fn(v) { v.cursor }),
    Some(@ui_protocol.CursorIcon::Grab),
  )

  // Clicking close button still closes the modal cleanly!
  let close_click_hid = handlers
    .get((close_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      close_click_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=600.0,
        y=170.0,
        local_x=15.0,
        local_y=15.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(open.peek(), false)
  assert_eq(closed_count.val, 1)
  // Close animation stays anchored near dragged offset (tx == 190.0), not snapping back to 0.
  assert_eq(latest_transform.get(card_id.value).unwrap().tx, (190.0 : Float))

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: select and accordion emit symmetric exit transitions on close and select backdrop dismisses" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let exit_transforms : Array[(UInt32, @ui_protocol.Transform2D)] = []
  let latest_visual : Map[UInt32, @ui_protocol.VisualStyle] = Map([])

  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetTransformWithVelocity(id~, transform~, ..) =>
        exit_transforms.push((id.value, transform))
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        latest_visual[id.value] = style
      _ => ()
    }
  })

  let chosen = @ui_reactive.use_signal("a")
  let expanded = @ui_reactive.use_signal(true)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.select(
        chosen,
        [("a", "Alpha"), ("b", "Beta")],
        test_id="sym-select",
      ),
      @ui_widgets.accordion(expanded, title="Details", test_id="sym-acc", children=fn() {
        [@ui_dsl.text("Expanded content")]
      }),
    ])
  })

  // Accordion header advertises Pointer cursor.
  guard id_by_tid.get("sym-acc-header") is Some(acc_hdr) else {
    fail("expected sym-acc-header")
  }
  assert_eq(
    latest_visual.get(acc_hdr.value).bind(fn(v) { v.cursor }),
    Some(@ui_protocol.CursorIcon::Pointer),
  )

  // Collapse accordion -> queues symmetric exit transition (to_ty = -4.0).
  exit_transforms.clear()
  expanded.set(false)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  let mut saw_acc_exit_ty = false
  for entry in exit_transforms {
    if entry.1.ty == (-4.0 : Float) {
      saw_acc_exit_ty = true
    }
  }
  assert_true(saw_acc_exit_ty)
  assert_eq(@ui_dsl.tick_exiting_transitions(180.0), 1)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  // Open select via trigger click -> backdrop & menu mount.
  guard id_by_tid.get("sym-select") is Some(sel_trigger) else {
    fail("expected sym-select")
  }
  let trig_click = handlers
    .get((sel_trigger.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      trig_click,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=10.0,
        y=10.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  guard id_by_tid.get("sym-select-backdrop") is Some(sel_backdrop) else {
    fail("expected sym-select-backdrop")
  }
  guard id_by_tid.get("sym-select-menu") is Some(sel_menu) else {
    fail("expected sym-select-menu")
  }
  // Drain any exit transition from the hidden fallback branch created on open.
  let _ = @ui_dsl.tick_exiting_transitions(200.0)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  // Click outside on backdrop -> closes select and queues symmetric exit transition (sx=0.95, sy=0.95, ty=-4.0).
  exit_transforms.clear()
  let bd_click = handlers
    .get((sel_backdrop.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      bd_click,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=400.0,
        y=400.0,
        local_x=400.0,
        local_y=400.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(@ui_dsl.active_exiting_transition_count(), 1)
  let mut saw_sel_exit = false
  for entry in exit_transforms {
    if entry.0 == sel_menu.value &&
      entry.1.sx == (0.95 : Float) &&
      entry.1.sy == (0.95 : Float) &&
      entry.1.ty == (-4.0 : Float) {
      saw_sel_exit = true
    }
  }
  assert_true(saw_sel_exit)
  assert_eq(@ui_dsl.tick_exiting_transitions(150.0), 1)
  assert_eq(@ui_dsl.active_exiting_transition_count(), 0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: tree_view indeterminate checkbox cascade, tree_collect_all_ids, and reactive filter_query" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let items : Array[@ui_base.HeadlessTreeItem] = [
    { id: "src", label: "src", depth: 0, has_children: true, },
    { id: "main", label: "main.mbt", depth: 1, has_children: false, },
    { id: "util", label: "util.mbt", depth: 1, has_children: false, },
    { id: "docs", label: "docs", depth: 0, has_children: true, },
    { id: "readme", label: "README.md", depth: 1, has_children: false, },
  ]
  assert_eq(@ui_widgets.tree_collect_all_ids(items), [
    "src", "main", "util", "docs", "readme",
  ])
  assert_eq(
    @ui_widgets.tree_node_check_state(items, [], "src"),
    @ui_widgets.TreeCheckState::Unchecked,
  )
  assert_eq(
    @ui_widgets.tree_node_check_state(items, ["main"], "src"),
    @ui_widgets.TreeCheckState::Indeterminate,
  )
  assert_eq(
    @ui_widgets.tree_node_check_state(items, ["main", "util"], "src"),
    @ui_widgets.TreeCheckState::Checked,
  )

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let texts : Map[UInt32, String] = Map([])
  let text_styles : Map[UInt32, @ui_protocol.TextStyle] = Map([])
  let parent_children : Map[UInt32, Array[UInt32]] = Map([])
  let unmounted : Map[UInt32, Bool] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetText(id~, content~) => texts[id.value] = content
      @ui_protocol.Command::SetTextStyle(id~, style~) =>
        text_styles[id.value] = style
      @ui_protocol.Command::RemoveNode(id~) => unmounted[id.value] = true
      @ui_protocol.Command::ReplaceSubtree(old_root~, ..) =>
        unmounted[old_root.value] = true
      @ui_protocol.Command::InsertChild(parent~, child~, ..) => {
        let arr = match parent_children.get(parent.value) {
          Some(existing) => existing
          None => []
        }
        arr.push(child.value)
        parent_children[parent.value] = arr
      }
      _ => ()
    }
  })

  let expanded = @ui_reactive.use_signal(["src"])
  let checked : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let filter_query = @ui_reactive.use_signal("")
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.tree_view(
      items,
      expanded~,
      checkable=true,
      checked~,
      filter_query~,
      test_id="prod-tree",
    )
  })

  let click_evt = @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::Click,
    x=10.0,
    y=10.0,
    local_x=5.0,
    local_y=5.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
  let src_chk_id = id_by_tid.get("tree-check-src").unwrap()
  let src_chk_glyph = parent_children.get(src_chk_id.value).unwrap()[0]
  let main_chk_id = id_by_tid.get("tree-check-main").unwrap()

  // Checking 1 of 2 leaves under "src" puts "src" into Indeterminate ("−") state
  let main_chk_hid = handlers
    .get((main_chk_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(@ui_protocol.dispatch_event(main_chk_hid, click_evt))
  assert_eq(checked.peek(), ["main"])
  assert_eq(texts.get(src_chk_glyph), Some("−"))

  // Clicking indeterminate branch "src" cascades check to ALL its descendant leaves!
  let src_chk_hid = handlers
    .get((src_chk_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(@ui_protocol.dispatch_event(src_chk_hid, click_evt))
  assert_eq(checked.peek(), ["main", "util"])
  assert_eq(texts.get(src_chk_glyph), Some("✓"))

  // Clicking checked branch "src" cascades uncheck to ALL its descendant leaves!
  assert_true(@ui_protocol.dispatch_event(src_chk_hid, click_evt))
  assert_eq(checked.peek(), [])
  assert_eq(texts.get(src_chk_glyph), Some(""))

  // Reactive filter_query: searching "README" (case-insensitive) auto-expands collapsed "docs"
  // so "readme" mounts with accent tint, while unrelated "src" branch is unmounted via ReplaceSubtree!
  assert_eq(id_by_tid.contains("tree-node-readme"), false)
  let src_node_id = id_by_tid.get("tree-node-src").unwrap()
  filter_query.set("readme")
  assert_true(id_by_tid.contains("tree-node-readme"))
  assert_true(id_by_tid.contains("tree-node-docs"))
  assert_eq(unmounted.get(src_node_id.value), Some(true))
  // Matched node label ("README.md") is tinted with theme accent_primary
  let readme_row_id = id_by_tid.get("tree-node-readme").unwrap()
  let readme_children = parent_children.get(readme_row_id.value).unwrap()
  let readme_lbl_id = readme_children[readme_children.length() - 1]
  assert_eq(
    text_styles.get(readme_lbl_id).map(fn(s) { s.color }),
    Some(@ui_dsl.ThemeTokens::light().accent_primary),
  )

  // Clearing filter_query restores normal visibility
  filter_query.set("")
  assert_true(id_by_tid.contains("tree-node-src"))

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: collapse accordion mode and non-interactive watermark overlay" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let pointer_events : Map[UInt32, Bool] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        if style.pointer_events_none is Some(pe) {
          pointer_events[id.value] = pe
        }
      _ => ()
    }
  })

  let exp = @ui_reactive.use_signal(["a"])
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.watermark(
      "CONFIDENTIAL",
      [
        @ui_widgets.collapse(
          [
            @ui_widgets.CollapseItem::new(id="a", title="Section A", fn() {
              @ui_dsl.text("Content A")
            }),
            @ui_widgets.CollapseItem::new(id="b", title="Section B", fn() {
              @ui_dsl.text("Content B")
            }),
          ],
          expanded=exp,
          accordion=true,
          test_id="acc-grp",
        ),
      ],
      test_id="wm-box",
    )
  })

  // Watermark overlay marks pointer_events_none so underlying widgets stay clickable
  guard id_by_tid.get("wm-box-overlay") is Some(wm_id) else {
    fail("expected wm-box-overlay")
  }
  assert_eq(pointer_events.get(wm_id.value), Some(true))

  // Clicking Section B header in accordion=true mode switches expanded exclusively to ["b"]
  guard id_by_tid.get("acc-grp-header-b") is Some(hdr_b) else {
    fail("expected acc-grp-header-b")
  }
  let click_b = handlers
    .get((hdr_b.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      click_b,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=10.0,
        y=10.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(exp.peek(), ["b"])
  let _ = @ui_dsl.tick_exiting_transitions(200.0)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: collapse Naive UI arrow_placement, extra slot, bordered mode, disabled item, and tree empty-branch tri-state" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  // Empty branch (`has_children: true` with no actual child items) is treated consistently as a leaf
  let tree_items : Array[@ui_base.HeadlessTreeItem] = [
    { id: "root", label: "root", depth: 0, has_children: true, },
    { id: "empty_dir", label: "empty_dir", depth: 1, has_children: true, },
    { id: "file_a", label: "a.mbt", depth: 1, has_children: false, },
  ]
  assert_eq(
    @ui_widgets.tree_node_check_state(tree_items, ["file_a"], "root"),
    @ui_widgets.TreeCheckState::Indeterminate,
  )
  assert_eq(
    @ui_widgets.tree_node_check_state(
      tree_items,
      ["empty_dir", "file_a"],
      "root",
    ),
    @ui_widgets.TreeCheckState::Checked,
  )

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

  let exp = @ui_reactive.use_signal(["p1"])
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.collapse(
      [
        @ui_widgets.CollapseItem::new(
          id="p1",
          title="Panel 1",
          extra=fn() { @ui_dsl.text("Extra 1", test_id="c-extra-1") },
          fn() { @ui_dsl.text("Body 1") },
        ),
        @ui_widgets.CollapseItem::new(
          id="p2",
          title="Disabled Panel",
          disabled=true,
          fn() { @ui_dsl.text("Body 2") },
        ),
      ],
      expanded=exp,
      arrow_placement=@ui_widgets.CollapseArrowPlacement::Right,
      bordered=true,
      test_id="n-col",
    )
  })

  assert_true(id_by_tid.contains("c-extra-1"))
  // Clicking disabled panel header must NOT toggle expanded state
  guard id_by_tid.get("n-col-header-p2") is Some(dis_hdr) else {
    fail("expected n-col-header-p2")
  }
  if handlers.get((dis_hdr.value, @ui_protocol.EventKind::Click.to_byte()))
    is Some(click_hid) {
    let _ = @ui_protocol.dispatch_event(
      click_hid,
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
  assert_eq(exp.peek(), ["p1"])

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "ui_widgets: collapse smoothly animates height and opacity via use_node_rect and 240ms Tween without instant snap" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let height_history : Map[UInt32, Array[@ui_protocol.Size]] = Map([])
  let opacity_by_node : Map[UInt32, Float] = Map([])
  let pe_by_node : Map[UInt32, Bool] = Map([])
  let semantics_bits : Map[UInt32, UInt32] = Map([])
  let transitions : Map[UInt32, @ui_protocol.Transition] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        if style.height is Some(h) {
          match height_history.get(id.value) {
            Some(arr) => arr.push(h)
            None => height_history[id.value] = [h]
          }
        }
      @ui_protocol.Command::SetVisualStyle(id~, style~) => {
        if style.opacity is Some(op) {
          opacity_by_node[id.value] = op
        }
        if style.pointer_events_none is Some(pe) {
          pe_by_node[id.value] = pe
        }
      }
      @ui_protocol.Command::SetSemantics(id~, props~) =>
        if props.state_bits is Some(bits) {
          semantics_bits[id.value] = bits
        }
      @ui_protocol.Command::SetTransition(id~, transition~, ..) =>
        transitions[id.value] = transition
      _ => ()
    }
  })

  let exp = @ui_reactive.use_signal(([] : Array[String]))
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.collapse(
      [
        @ui_widgets.CollapseItem::new(id="p1", title="Animated Panel", fn() {
          @ui_dsl.text("Smooth expanding body content")
        }),
      ],
      expanded=exp,
      test_id="anim-col",
    )
  })

  let panel_id = id_by_tid.get("anim-col-panel-p1").unwrap()
  let content_id = id_by_tid.get("anim-col-content-p1").unwrap()
  let hdr_id = id_by_tid.get("anim-col-header-p1").unwrap()

  // Closed initial state: height=Px(0.0), opacity=0.0, pointer_events_none=true, A11Y_STATE_HIDDEN, 240ms Tween
  assert_eq(
    transitions.get(panel_id.value),
    Some(
      @ui_protocol.Transition::Tween(
        duration_ms=240.0,
        easing=@ui_protocol.Easing::EaseInOut,
      ),
    ),
  )
  let h0 = height_history.get(panel_id.value).unwrap()
  assert_eq(h0[h0.length() - 1], @ui_protocol.Size::Px(0.0))
  assert_eq(opacity_by_node.get(panel_id.value), Some((0.0 : Float)))
  assert_eq(pe_by_node.get(panel_id.value), Some(true))
  assert_true(
    (
      semantics_bits.get(panel_id.value).unwrap_or(0U) &
      @ui_protocol.A11Y_STATE_HIDDEN
    ) !=
    0U,
  )

  // Engine reports inner content's natural height = 96px while panel is still clipped at 0px
  let layout_hid = handlers
    .get((content_id.value, @ui_protocol.EventKind::LayoutChanged.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      layout_hid,
      @ui_protocol.EventFrame::LayoutChanged(
        x=0.0,
        y=40.0,
        width=360.0,
        height=96.0,
      ),
    ),
  )

  // Click header to expand: transitions directly from Px(0.0) -> Px(96.0) (triggering 120Hz height tween!)
  let click_hid = handlers
    .get((hdr_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  let click_evt = @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::Click,
    x=10.0,
    y=10.0,
    local_x=5.0,
    local_y=5.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
  assert_true(@ui_protocol.dispatch_event(click_hid, click_evt))
  let h1 = height_history.get(panel_id.value).unwrap()
  assert_eq(h1[h1.length() - 1], @ui_protocol.Size::Px(96.0))
  assert_eq(opacity_by_node.get(panel_id.value), Some((1.0 : Float)))
  assert_eq(pe_by_node.get(panel_id.value), Some(false))
  assert_eq(
    semantics_bits.get(panel_id.value).unwrap_or(0U) &
    @ui_protocol.A11Y_STATE_HIDDEN,
    0U,
  )

  // Dynamic inner content resize (e.g. nested collapse expanding) smoothly tracks 96px -> 164px
  assert_true(
    @ui_protocol.dispatch_event(
      layout_hid,
      @ui_protocol.EventFrame::LayoutChanged(
        x=0.0,
        y=40.0,
        width=360.0,
        height=164.0,
      ),
    ),
  )
  let h2 = height_history.get(panel_id.value).unwrap()
  assert_eq(h2[h2.length() - 1], @ui_protocol.Size::Px(164.0))

  // Click header to collapse: transitions directly from Px(164.0) -> Px(0.0)
  assert_true(@ui_protocol.dispatch_event(click_hid, click_evt))
  let h3 = height_history.get(panel_id.value).unwrap()
  assert_eq(h3[h3.length() - 1], @ui_protocol.Size::Px(0.0))
  assert_eq(opacity_by_node.get(panel_id.value), Some((0.0 : Float)))
  assert_eq(pe_by_node.get(panel_id.value), Some(true))
  assert_true(
    (
      semantics_bits.get(panel_id.value).unwrap_or(0U) &
      @ui_protocol.A11Y_STATE_HIDDEN
    ) !=
    0U,
  )

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "Naive UI parity: alert collapse/variants, timeline_reactive stable mount, pin_input allow_input, tree_view async+multiple+file_tree" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let text_mount_count : Map[String, Int32] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::SetText(content~, ..) =>
        text_mount_count[content] = text_mount_count.get(content).unwrap_or(0) +
          1
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      _ => ()
    }
  })

  let tl_items = @ui_reactive.use_signal([
    @ui_widgets.TimelineItem::new(
      title="Build",
      description="Compiled",
      timestamp="10:00",
    ),
  ])
  let otp_val = @ui_reactive.use_signal("")
  let tree_items : @ui_reactive.Signal[Array[@ui_base.HeadlessTreeItem]] = @ui_reactive.use_signal([
      { id: "dir", label: "src", depth: 0, has_children: true, },
      { id: "f1", label: "main.mbt", depth: 1, has_children: false, },
      { id: "f2", label: "locked.mbt", depth: 1, has_children: false, },
      { id: "lazy", label: "Async Node", depth: 0, has_children: true, },
    ],
  )
  let tree_loading : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([],
  )
  let tree_multi : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([],
  )
  let tree_expanded = @ui_reactive.use_signal(["dir"])
  let alert_closed = Ref(false)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.alert(
        "Closable alert",
        variant=@ui_widgets.AlertVariant::Default,
        bordered=false,
        closable=true,
        marquee_scroll=true,
        test_id="al-parity",
        on_close=fn() { alert_closed.val = true },
      ),
      @ui_widgets.timeline_reactive(
        fn() { tl_items.get() },
        item_placement=@ui_widgets.TimelineItemPlacement::Right,
        test_id="tl-parity",
      ),
      @ui_widgets.pin_input(
        otp_val,
        length=4,
        block=true,
        placeholder="0",
        allow_input=fn(ch) { ch >= '0' && ch <= '9' },
        separator=fn(i) {
          if i == 1 {
            Some(@ui_dsl.text("-", size=12.0))
          } else {
            None
          }
        },
        test_id="otp-parity",
      ),
      @ui_widgets.tree_view(
        [],
        items_signal=tree_items,
        loading_ids=tree_loading,
        expanded=tree_expanded,
        multiple=true,
        selected_keys=tree_multi,
        file_tree=true,
        disabled_ids=["f2"],
        test_id="tree-parity",
      ),
    ])
  })

  // 1) Alert close triggers GPU height-collapse exit transition
  let close_id = id_by_tid.get("al-parity-close").unwrap()
  let close_hid = handlers
    .get((close_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      close_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=5.0,
        y=5.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(alert_closed.val)
  assert_true(@ui_dsl.active_exiting_transition_count() >= 1)
  let _ = @ui_dsl.tick_exiting_transitions(300.0)

  // 2) timeline_reactive appends without remounting existing stage 0 ("Build")
  assert_eq(text_mount_count.get("Build").unwrap_or(0), 1)
  tl_items.update(fn(arr) {
    let next = arr.copy()
    next.push(@ui_widgets.TimelineItem::new(title="Deploy", timestamp="10:05"))
    next
  })
  assert_eq(text_mount_count.get("Build").unwrap_or(0), 1)
  assert_eq(text_mount_count.get("Deploy").unwrap_or(0), 1)

  // 3) pin_input allow_input blocks letters and accepts digits
  let cell0 = id_by_tid.get("otp-parity-cell-0").unwrap()
  let cell0_hid = handlers
    .get((cell0.value, @ui_protocol.EventKind::TextInput.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      cell0_hid,
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::TextInput,
        content="a",
      ),
    ),
  )
  assert_eq(otp_val.peek(), "")
  assert_true(
    @ui_protocol.dispatch_event(
      cell0_hid,
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::TextInput,
        content="7",
      ),
    ),
  )
  assert_eq(otp_val.peek(), "7")

  // 4) tree_view multiple selection + disabled_ids guard + reactive items_signal
  let f1_id = id_by_tid.get("tree-node-f1").unwrap()
  let f1_hid = handlers
    .get((f1_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      f1_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=5.0,
        y=5.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(tree_multi.peek(), ["f1"])
  // Disabled node "f2" does not bind Click
  let f2_id = id_by_tid.get("tree-node-f2").unwrap()
  assert_true(
    handlers.get((f2_id.value, @ui_protocol.EventKind::Click.to_byte())) is None,
  )

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}
