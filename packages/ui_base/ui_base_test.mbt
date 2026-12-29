///|
test "roving navigation and FocusTrapState handle Arrow/Home/End/Tab/Shift+Tab/Escape" {
  assert_eq(
    @ui_base.handle_roving_key(
      @ui_protocol.KEY_DOWN,
      0,
      3,
      orientation=@ui_base.NavOrientation::Vertical,
    ),
    @ui_base.RovingKeyAction::MoveTo(1),
  )
  assert_eq(
    @ui_base.handle_roving_key(
      @ui_protocol.KEY_UP,
      0,
      3,
      orientation=@ui_base.NavOrientation::Vertical,
    ),
    @ui_base.RovingKeyAction::MoveTo(2),
  )
  assert_eq(
    @ui_base.handle_roving_key(@ui_protocol.KEY_END, 0, 4),
    @ui_base.RovingKeyAction::MoveTo(3),
  )
  assert_eq(
    @ui_base.handle_roving_key(@ui_protocol.KEY_HOME, 3, 4),
    @ui_base.RovingKeyAction::MoveTo(0),
  )
  assert_eq(
    @ui_base.handle_roving_key(@ui_protocol.KEY_ESCAPE, 1, 4),
    @ui_base.RovingKeyAction::Dismiss,
  )

  let trap = @ui_base.FocusTrapState::new(focusable_ids=["ok", "cancel", "help"])
  trap.activate(restore_target="open-btn")
  assert_eq(trap.current_focus(), Some("ok"))
  assert_eq(trap.handle_tab(@ui_protocol.KEY_TAB, b'\x00'), Some("cancel"))
  assert_eq(trap.handle_tab(@ui_protocol.KEY_TAB, b'\x00'), Some("help"))
  assert_eq(trap.handle_tab(@ui_protocol.KEY_TAB, b'\x00'), Some("ok"))
  assert_eq(
    trap.handle_tab(@ui_protocol.KEY_TAB, @ui_protocol.KEY_MOD_SHIFT),
    Some("help"),
  )
  assert_eq(trap.deactivate(), Some("open-btn"))
  assert_eq(trap.current_focus(), None)
}

///|
test "headless primitives emit zero visual styles while wiring A11y and keyboard interactions" {
  @ui_protocol.reset_bridge()
  let mut visual_cmds = 0
  let roles : Array[@ui_protocol.A11yRole] = []
  let handlers : Map[UInt32, Array[@ui_protocol.HandlerId]] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetVisualStyle(..) => visual_cmds = visual_cmds + 1
      @ui_protocol.Command::SetSemantics(props~, ..) =>
        if props.role is Some(r) {
          roles.push(r)
        }
      @ui_protocol.Command::BindEvent(id~, handler_id~, ..) =>
        match handlers.get(id.value) {
          Some(arr) => arr.push(handler_id)
          None => handlers[id.value] = [handler_id]
        }
      _ => ()
    }
  })

  let pressed : Ref[Int32] = Ref(0)
  let sw = @ui_reactive.use_signal(false)
  let tab = @ui_reactive.use_signal("a")
  let dlg_open = @ui_reactive.use_signal(true)
  let menu_open = @ui_reactive.use_signal(true)
  let menu_picked : Ref[String] = Ref("")
  let tree_sel = @ui_reactive.use_signal("root")
  let tree_exp : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let btn_id : Ref[@ui_protocol.NodeId?] = Ref(None)
  let dlg_id : Ref[@ui_protocol.NodeId?] = Ref(None)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let b = @ui_base.headless_button(
      @ui_dsl.row(children=[@ui_dsl.text("Run")]),
      "Run",
      on_press=fn() { pressed.val = pressed.val + 1 },
    )
    btn_id.val = Some(b.id())
    let _ = @ui_base.headless_switch(checked=sw, label="Enabled", render=fn(_) {
      @ui_dsl.row(children=[@ui_dsl.text("sw")])
    })
    let _ = @ui_base.headless_tabs(
      active=tab,
      [{ id: "a", label: "Tab A", }, { id: "b", label: "Tab B", }],
      render_tab=fn(spec, _) {
        @ui_dsl.row(children=[@ui_dsl.text(spec.label)])
      },
      render_panel=fn(id) { @ui_dsl.text(id) },
    )
    let _ = @ui_base.headless_dialog(dlg_open, title="Confirm", render=fn(
      _,
      _,
    ) {
      let d = @ui_dsl.column(children=[@ui_dsl.text("Body")])
      dlg_id.val = Some(d.id())
      d
    })
    let _ = @ui_base.headless_menu(
      menu_open,
      [{ id: "copy", label: "Copy", disabled: false, }],
      on_select=fn(id) { menu_picked.val = id },
      render_item=fn(item, _) {
        @ui_dsl.row(children=[@ui_dsl.text(item.label)])
      },
    )
    let _ = @ui_base.headless_tree(
      [
        { id: "root", label: "Root", depth: 0, has_children: true, },
        { id: "leaf", label: "Leaf", depth: 1, has_children: false, },
      ],
      selected=tree_sel,
      expanded=tree_exp,
      render_item=fn(item, _, _) {
        @ui_dsl.row(children=[@ui_dsl.text(item.label)])
      },
    )
  })

  // Zero default visual styling emitted by ui_base!
  assert_eq(visual_cmds, 0)
  assert_true(roles.contains(@ui_protocol.A11yRole::Button))
  assert_true(roles.contains(@ui_protocol.A11yRole::Switch))
  assert_true(roles.contains(@ui_protocol.A11yRole::TabList))
  assert_true(roles.contains(@ui_protocol.A11yRole::Tab))
  assert_true(roles.contains(@ui_protocol.A11yRole::Dialog))
  assert_true(roles.contains(@ui_protocol.A11yRole::Menu))
  assert_true(roles.contains(@ui_protocol.A11yRole::MenuItem))

  // Enter activates headless_button; Escape closes headless_dialog.
  if btn_id.val is Some(bid) && handlers.get(bid.value) is Some(hids) {
    let _ = @ui_protocol.dispatch_event(
      hids[0],
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_ENTER,
        modifiers=b'\x00',
        repeat=false,
      ),
    )
  }
  assert_eq(pressed.val, 1)
  if dlg_id.val is Some(did) && handlers.get(did.value) is Some(hids) {
    let _ = @ui_protocol.dispatch_event(
      hids[0],
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_ESCAPE,
        modifiers=b'\x00',
        repeat=false,
      ),
    )
  }
  assert_eq(dlg_open.peek(), false)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
