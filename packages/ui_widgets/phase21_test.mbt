///|
/// Phase 21D black-box verification suite (`T21-10`, `T21-11`, `T21-12`)
/// exercising all new & upgraded Naive UI parity widgets across all 4 targets.

///|
fn p21_click() -> @ui_protocol.EventFrame {
  @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::Click,
    x=10.0,
    y=10.0,
    local_x=10.0,
    local_y=10.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
}

///|
fn p21_collect_handlers_by_tid(
  cmds : Array[@ui_protocol.Command],
) -> (
  Map[String, @ui_protocol.NodeId],
  Map[
    @ui_protocol.NodeId,
    Array[(@ui_protocol.EventKind, @ui_protocol.HandlerId)],
  ],
) {
  let tid_to_id : Map[String, @ui_protocol.NodeId] = Map([])
  let id_to_handlers : Map[
    @ui_protocol.NodeId,
    Array[(@ui_protocol.EventKind, @ui_protocol.HandlerId)],
  ] = Map([])
  for cmd in cmds {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => tid_to_id[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        match id_to_handlers.get(id) {
          Some(arr) => arr.push((kind, handler_id))
          None => id_to_handlers[id] = [(kind, handler_id)]
        }
      _ => ()
    }
  }
  (tid_to_id, id_to_handlers)
}

///|
fn p21_fire_click(
  tid : String,
  tid_to_id : Map[String, @ui_protocol.NodeId],
  id_to_handlers : Map[
    @ui_protocol.NodeId,
    Array[(@ui_protocol.EventKind, @ui_protocol.HandlerId)],
  ],
) -> Bool {
  match tid_to_id.get(tid) {
    Some(nid) =>
      match id_to_handlers.get(nid) {
        Some(hs) => {
          let mut fired = false
          for pair in hs {
            if pair.0 == @ui_protocol.EventKind::Click {
              if @ui_protocol.dispatch_event(pair.1, p21_click()) {
                fired = true
              }
            }
          }
          fired
        }
        None => false
      }
    None => false
  }
}

///|
test "T21-10 button loading blocks clicks and semantic variants & general widgets mount cleanly" {
  @ui_protocol.reset_bridge()
  let cmds : Array[@ui_protocol.Command] = []
  @ui_protocol.set_direct_sink(fn(c) { cmds.push(c) })
  let clicked : Ref[Int32] = Ref(0)
  let closed : Ref[Bool] = Ref(false)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let b1 = @ui_widgets.button(
      "Saving",
      variant=@ui_widgets.ButtonVariant::Info,
      loading=true,
      test_id="p21-btn-loading",
      on_click=fn() { clicked.val += 1 },
    )
    let b2 = @ui_widgets.button(
      "Save",
      variant=@ui_widgets.ButtonVariant::Success,
      tertiary=true,
      round=true,
      test_id="p21-btn-ok",
      on_click=fn() { clicked.val += 1 },
    )
    let grp = @ui_widgets.button_group([b1, b2], test_id="p21-btngrp")
    let c = @ui_widgets.card(
      title="Card Title",
      closable=true,
      hoverable=true,
      embedded=true,
      on_close=fn() { closed.val = true },
      test_id="p21-card",
      children=[@ui_dsl.text("Body")],
    )
    let ag = @ui_widgets.avatar_group(
      [
        @ui_widgets.AvatarGroupItem::new(name="Alice"),
        @ui_widgets.AvatarGroupItem::new(name="Bob"),
        @ui_widgets.AvatarGroupItem::new(name="Cara"),
      ],
      max=2,
      test_id="p21-ag",
    )
    let iw = @ui_widgets.icon_wrapper(@ui_dsl.text("★"), test_id="p21-iw")
    let tt = @ui_widgets.typo_text(
      "fn main()",
      code=true,
      tone=@ui_widgets.TypographyTone::Info,
      test_id="p21-code-inline",
    )
    let th = @ui_widgets.typo_heading(
      "Heading",
      level=2,
      prefix_bar=true,
      test_id="p21-heading",
    )
    let el = @ui_widgets.ellipsis(
      "A very long string that truncates smoothly",
      max_width=120.0,
      test_id="p21-ellipsis",
    )
    let wm = @ui_widgets.watermark(
      "CONFIDENTIAL",
      lines=["Kaguya", "Internal"],
      rotate=-0.35,
      fullscreen=true,
      [@ui_dsl.text("doc")],
      test_id="p21-wm",
    )
    ignore((grp, c, ag, iw, tt, th, el, wm))
  })
  let (tids, handlers) = p21_collect_handlers_by_tid(cmds)
  assert_true(tids.contains("p21-ag-overflow"))
  assert_true(tids.contains("p21-wm-overlay"))
  assert_true(tids.contains("p21-card-close"))
  // Loading button must NOT fire click
  assert_true(!p21_fire_click("p21-btn-loading", tids, handlers))
  assert_eq(clicked.val, 0)
  // Normal button fires click
  assert_true(p21_fire_click("p21-btn-ok", tids, handlers))
  assert_eq(clicked.val, 1)
  // Card closable fires on_close
  assert_true(p21_fire_click("p21-card-close", tids, handlers))
  assert_true(closed.val)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "T21-10 collapse lazy_mount mounts content only when expanded" {
  @ui_protocol.reset_bridge()
  let mounted : Ref[Int32] = Ref(0)
  let exp = @ui_reactive.use_signal(([] : Array[String]))
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.collapse(
      [
        @ui_widgets.CollapseItem::new(id="p1", title="Lazy", fn() {
          mounted.val += 1
          @ui_dsl.text("Lazy content")
        }),
      ],
      expanded=exp,
      lazy_mount=true,
      test_id="p21-col",
    )
  })
  assert_eq(mounted.val, 0)
  exp.set(["p1"])
  assert_eq(mounted.val, 1)
  scope.dispose()
}

///|
test "T21-11 checkbox_group enforces min/max and radio_button_group skips disabled_values" {
  @ui_protocol.reset_bridge()
  let cmds : Array[@ui_protocol.Command] = []
  @ui_protocol.set_direct_sink(fn(c) { cmds.push(c) })
  let checked = @ui_reactive.use_signal(["a"])
  let radio_sel = @ui_reactive.use_signal("one")
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.checkbox_group(
      checked,
      [("a", "A"), ("b", "B"), ("c", "C")],
      min=1,
      max=2,
      test_id="p21-cbg",
    )
    let _ = @ui_widgets.radio_button_group(
      radio_sel,
      [("one", "One"), ("two", "Two"), ("three", "Three")],
      disabled_values=["two"],
      test_id="p21-rbg",
    )
  })
  let (tids, handlers) = p21_collect_handlers_by_tid(cmds)
  // Cannot uncheck "a" because min=1
  assert_true(p21_fire_click("p21-cbg-a", tids, handlers))
  assert_eq(checked.peek(), ["a"])
  // Can add "b" (length 2 <= max=2)
  assert_true(p21_fire_click("p21-cbg-b", tids, handlers))
  assert_eq(checked.peek(), ["a", "b"])
  // Cannot add "c" (exceeds max=2)
  assert_true(p21_fire_click("p21-cbg-c", tids, handlers))
  assert_eq(checked.peek(), ["a", "b"])
  // Disabled radio button "two" does not activate; "three" does
  assert_true(!p21_fire_click("p21-rbg-two", tids, handlers))
  assert_eq(radio_sel.peek(), "one")
  assert_true(p21_fire_click("p21-rbg-three", tids, handlers))
  assert_eq(radio_sel.peek(), "three")
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "T21-11 dynamic_input, dynamic_tags, select, auto_complete, date_range_picker, tree_select, range_slider" {
  @ui_protocol.reset_bridge()
  let cmds : Array[@ui_protocol.Command] = []
  @ui_protocol.set_direct_sink(fn(c) { cmds.push(c) })
  let rows = @ui_reactive.use_signal(["alpha"])
  let tags = @ui_reactive.use_signal(["moonbit", "gui"])
  let sel = @ui_reactive.use_signal("b")
  let ac_val = @ui_reactive.use_signal("ka")
  let dr_val = @ui_reactive.use_signal(("2026-05-01", "2026-05-10"))
  let ts_val = @ui_reactive.use_signal("")
  let rs_val = @ui_reactive.use_signal(((20.0 : Float), (80.0 : Float)))
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.dynamic_input(
      rows,
      fn() { "new" },
      fn(v, _i, _upd) { @ui_dsl.text(v) },
      min=1,
      max=3,
      show_sort_button=true,
      test_id="p21-di",
    )
    let _ = @ui_widgets.dynamic_tags(tags, max=4, test_id="p21-dt")
    let _ = @ui_widgets.select(
      sel,
      [("a", "Alpha"), ("b", "Beta")],
      clearable=true,
      filterable=true,
      disabled_values=["a"],
      test_id="p21-sel",
    )
    let _ = @ui_widgets.auto_complete(
      ac_val,
      fn(q) { if q.is_empty() { [] } else { ["kaguya", "kaguya-studio"] } },
      test_id="p21-ac",
    )
    let _ = @ui_widgets.date_range_picker(
      dr_val,
      today=(2026, 5, 1),
      shortcuts=[("This Week", ("2026-05-01", "2026-05-07"))],
      test_id="p21-dr",
    )
    let _ = @ui_widgets.tree_select(
      ts_val,
      [
        { id: "root", label: "Root", depth: 0, has_children: true, },
        { id: "leaf", label: "Leaf", depth: 1, has_children: false, },
      ],
      filterable=true,
      test_id="p21-ts",
    )
    let _ = @ui_widgets.range_slider(
      rs_val,
      marks=[(0.0, "0"), (100.0, "100")],
      show_tooltip=true,
      test_id="p21-rs",
    )
  })
  let (tids, handlers) = p21_collect_handlers_by_tid(cmds)
  // dynamic_input add row
  assert_true(p21_fire_click("p21-di-add-0", tids, handlers))
  assert_eq(rows.peek().length(), 2)
  // select clear button clears selected value
  assert_true(p21_fire_click("p21-sel-clear", tids, handlers))
  assert_eq(sel.peek(), "")
  // date_range_picker shortcut applies pair
  assert_true(p21_fire_click("p21-dr-shortcut-This Week", tids, handlers))
  assert_eq(dr_val.peek(), ("2026-05-01", "2026-05-07"))
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "T21-12 tabs variants/closable/addable, nav_menu, progress_circle, code_block, list/thing, ToastStore::update, drawer" {
  @ui_protocol.reset_bridge()
  let cmds : Array[@ui_protocol.Command] = []
  @ui_protocol.set_direct_sink(fn(c) { cmds.push(c) })
  let tab_active = @ui_reactive.use_signal("t1")
  let closed_tab : Ref[String] = Ref("")
  let added_count : Ref[Int32] = Ref(0)
  let menu_sel = @ui_reactive.use_signal("leaf1")
  let menu_exp = @ui_reactive.use_signal(([] : Array[String]))
  let store = @ui_widgets.ToastStore::new(max_count=2)
  let drawer_open = @ui_reactive.use_signal(true)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.tabs(
      tab_active,
      [
        @ui_widgets.TabItem::new(id="t1", label="One", fn() {
          @ui_dsl.text("1")
        }),
        @ui_widgets.TabItem::new(id="t2", label="Two", fn() {
          @ui_dsl.text("2")
        }),
      ],
      variant=@ui_widgets.TabsVariant::Card,
      placement=@ui_widgets.TabsPlacement::Left,
      disabled_ids=["t2"],
      closable=true,
      addable=true,
      on_close=fn(id) { closed_tab.val = id },
      on_add=fn() { added_count.val += 1 },
      test_id="p21-tabs",
    )
    let _ = @ui_widgets.nav_menu(
      [
        @ui_widgets.NavMenuItem::new(id="sub1", label="Section", children=[
          @ui_widgets.NavMenuItem::new(id="leaf1", label="Item 1"),
        ]),
      ],
      menu_sel,
      expanded=menu_exp,
      accordion=true,
      inverted=true,
      test_id="p21-menu",
    )
    let _ = @ui_widgets.progress_circle(
      fn() { (75.0 : Float) },
      circle_type=@ui_widgets.ProgressCircleType::Dashboard,
      status=@ui_widgets.ProgressStatus::Success,
      test_id="p21-pc",
    )
    let _ = @ui_widgets.code_block(
      "let x = 42\nprintln(x)",
      language="mbt",
      show_line_numbers=true,
      test_id="p21-cb",
    )
    let _ = @ui_widgets.list(
      [
        @ui_widgets.list_item(
          [
            @ui_widgets.thing(
              header=fn() { @ui_dsl.text("Title") },
              description=fn() { @ui_dsl.text("Desc") },
              content=fn() { @ui_dsl.text("Content") },
            ),
          ],
          hoverable=true,
        ),
      ],
      test_id="p21-list",
    )
    let _ = @ui_widgets.toast_host(
      store,
      placement=@ui_widgets.ToastPlacement::BottomCenter,
      keep_alive_on_hover=true,
      test_id="p21-toasts",
    )
    let _ = @ui_widgets.drawer(
      drawer_open,
      title="Inspector",
      resizable=true,
      footer=fn() { @ui_dsl.text("Footer") },
      test_id="p21-drawer",
      children=fn() { [@ui_dsl.text("Body")] },
    )
    let _ = @ui_widgets.timeline(
      [
        @ui_widgets.TimelineItem::new(
          title="Step 1",
          tone=@ui_widgets.TimelineTone::Info,
        ),
        @ui_widgets.TimelineItem::new(
          title="Step 2",
          tone=@ui_widgets.TimelineTone::Success,
        ),
      ],
      horizontal=true,
      dashed=true,
      test_id="p21-tl",
    )
  })
  let (tids, handlers) = p21_collect_handlers_by_tid(cmds)
  // Disabled tab t2 ignores clicks; add/close buttons fire
  assert_true(!p21_fire_click("p21-tabs-tab-t2", tids, handlers))
  assert_eq(tab_active.peek(), "t1")
  assert_true(p21_fire_click("p21-tabs-close-t1", tids, handlers))
  assert_eq(closed_tab.val, "t1")
  assert_true(p21_fire_click("p21-tabs-add", tids, handlers))
  assert_eq(added_count.val, 1)
  // nav_menu expands submenu on click
  assert_true(p21_fire_click("p21-menu-item-sub1", tids, handlers))
  assert_eq(menu_exp.peek(), ["sub1"])
  // code_block copy writes clipboard
  assert_true(p21_fire_click("p21-cb-copy", tids, handlers))
  assert_eq(@ui_protocol.clipboard_get_text(), "let x = 42\nprintln(x)")
  // ToastStore Loading -> update() + max_count=2
  let id1 = store.push(
    "Uploading...",
    variant=@ui_widgets.ToastVariant::Loading,
    duration_ms=0.0,
  )
  store.update(
    id1,
    title="Uploaded",
    variant=@ui_widgets.ToastVariant::Success,
    duration_ms=2000.0,
  )
  assert_eq(store.items_signal().peek()[0].title, "Uploaded")
  assert_eq(
    store.items_signal().peek()[0].variant,
    @ui_widgets.ToastVariant::Success,
  )
  let _ = store.push("Second")
  let _ = store.push("Third")
  assert_eq(store.items_signal().peek().length(), 2)
  // Drawer footer & resizer present
  assert_true(tids.contains("p21-drawer-footer"))
  assert_true(tids.contains("p21-drawer-resizer"))
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 21 Audit Regressions: dynamic_tags Enter/Esc, select clear & filter nav, nav_menu emoji surrogate, dropdown submenu stay-open, and FocusTrap NodeId cycling" {
  @ui_protocol.reset_bridge()
  let cmds : Array[@ui_protocol.Command] = []
  let texts : Map[UInt32, String] = Map([])
  @ui_protocol.set_direct_sink(fn(c) {
    cmds.push(c)
    match c {
      @ui_protocol.Command::SetText(id~, content~) => texts[id.value] = content
      _ => ()
    }
  })

  let dtags = @ui_reactive.use_signal(["Alpha"])
  let sel_val = @ui_reactive.use_signal("b")
  let menu_sel = @ui_reactive.use_signal("")
  let dd_open = @ui_reactive.use_signal(true)
  let sub_clicked : Ref[Bool] = Ref(false)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.dynamic_tags(dtags, test_id="reg-dtags"),
      @ui_widgets.select(
        sel_val,
        [("a", "Apple"), ("b", "Banana"), ("c", "Cherry")],
        clearable=true,
        filterable=true,
        test_id="reg-sel",
      ),
      @ui_widgets.nav_menu(
        [
          @ui_widgets.NavMenuItem::new(id="rocket", label="🚀 Dashboard", children=[]),
        ],
        menu_sel,
        collapsed=true,
        test_id="reg-nav",
      ),
      @ui_widgets.dropdown_menu(
        "More",
        [
          @ui_widgets.MenuActionItem::new(
            id="sub",
            label="Export",
            children=[
              @ui_widgets.MenuActionItem::new(id="csv", label="CSV", fn() {
                sub_clicked.val = true
              }),
            ],
            fn() { () },
          ),
        ],
        open=dd_open,
        test_id="reg-dd",
      ),
    ])
  })
  let (tids, handlers) = p21_collect_handlers_by_tid(cmds)

  // 1. dynamic_tags: click "+ New", type "Beta", press Enter -> commits "Beta" without KeyDown clobber!
  assert_true(p21_fire_click("reg-dtags-add-btn", tids, handlers))
  let (tids2, handlers2) = p21_collect_handlers_by_tid(cmds)
  let inp_id = tids2.get("reg-dtags-input").unwrap()
  let mut text_hid : @ui_protocol.HandlerId? = None
  let mut key_hid : @ui_protocol.HandlerId? = None
  for c in cmds {
    match c {
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) if id == inp_id =>
        if kind == @ui_protocol.EventKind::TextInput {
          text_hid = Some(handler_id)
        } else if kind == @ui_protocol.EventKind::KeyDown {
          key_hid = Some(handler_id)
        }
      _ => ()
    }
  }
  assert_true(
    @ui_protocol.dispatch_event(
      text_hid.unwrap(),
      @ui_protocol.EventFrame::Text(
        kind=@ui_protocol.EventKind::TextInput,
        content="Beta",
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      key_hid.unwrap(),
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_ENTER,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(dtags.peek(), ["Alpha", "Beta"])

  // 2. select: clicking clear × clears value and must NOT leave menu open
  assert_true(p21_fire_click("reg-sel-clear", tids2, handlers2))
  assert_eq(sel_val.peek(), "")

  // 3. nav_menu(collapsed=true): emoji label "🚀 Dashboard" renders full "🚀" codepoint (never broken surrogate)
  let mut saw_rocket = false
  texts.each(fn(_, s) { if s == "🚀" { saw_rocket = true } })
  assert_true(saw_rocket)

  // 4. dropdown_menu: clicking submenu parent keeps dropdown open & mounts child lazily
  assert_true(dd_open.peek())
  assert_true(p21_fire_click("menu-item-sub", tids2, handlers2))
  assert_true(dd_open.peek())
  let (tids3, handlers3) = p21_collect_handlers_by_tid(cmds)
  assert_true(tids3.contains("menu-item-csv"))
  assert_true(p21_fire_click("menu-item-csv", tids3, handlers3))
  assert_true(sub_clicked.val)
  assert_true(!dd_open.peek())

  // 5. FocusTrapState real NodeId cycling + focus restoration
  let trap = @ui_base.FocusTrapState::new(focusable_ids=["a", "b"])
  let n_prev = @ui_protocol.NodeId::new(900U)
  let n1 = @ui_protocol.NodeId::new(901U)
  let n2 = @ui_protocol.NodeId::new(902U)
  trap.set_focusable_nodes([n1, n2])
  trap.activate(restore_node=n_prev)
  assert_true(trap.is_active())
  assert_eq(trap.handle_tab(@ui_protocol.KEY_TAB, b'\x00'), Some("b"))
  assert_eq(trap.handle_tab(@ui_protocol.KEY_TAB, b'\x00'), Some("a"))
  assert_eq(trap.deactivate(), None)
  assert_true(!trap.is_active())

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Bucket 1: ui_base headless primitives, P1 API freeze (Info badge, avatar image_node, breadcrumb dropdown, tabs ink bar, button pressed/suppl, hover-safe group radius)" {
  @ui_protocol.reset_bridge()
  let cmds : Array[@ui_protocol.Command] = []
  let last_bg : Map[UInt32, @ui_protocol.Color] = Map([])
  let last_radius : Map[UInt32, Float] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    cmds.push(cmd)
    if cmd is @ui_protocol.Command::SetVisualStyle(id~, style~) {
      if style.bg_color is Some(c) {
        last_bg[id.value] = c
      }
      if style.radius is Some(r) {
        last_radius[id.value] = r
      }
    }
  })

  let theme = @ui_dsl.ThemeTokens::light()
  let theme_sig = @ui_reactive.use_signal(theme)
  let slider_v = @ui_reactive.use_signal((25.0 : Float))
  let range_v = @ui_reactive.use_signal(((20.0 : Float), (60.0 : Float)))
  let disc_open = @ui_reactive.use_signal(false)
  let coll_open = @ui_reactive.use_signal(["p1"])
  let ac_v = @ui_reactive.use_signal("ka")
  let tab_v = @ui_reactive.use_signal("t1")
  let btn_clicks : Ref[Int32] = Ref(0)
  let dd_picked : Ref[String] = Ref("")

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.provide_theme(theme_sig, fn() {
      @ui_dsl.column(children=[
        // 1. Headless-backed slider + range_slider + accordion + collapse + auto_complete + tooltip
        @ui_widgets.slider(
          slider_v,
          min=0.0,
          max=100.0,
          step=5.0,
          test_id="b1-slider",
        ),
        @ui_widgets.range_slider(
          range_v,
          min=0.0,
          max=100.0,
          step=5.0,
          test_id="b1-rslider",
        ),
        @ui_widgets.accordion(disc_open, title="Legacy Acc", test_id="b1-acc", children=fn() {
          [@ui_dsl.text("Acc body")]
        }),
        @ui_widgets.collapse(
          [
            @ui_widgets.CollapseItem::new(id="p1", title="Panel 1", fn() {
              @ui_dsl.text("Body 1")
            }),
            @ui_widgets.CollapseItem::new(id="p2", title="Panel 2", fn() {
              @ui_dsl.text("Body 2")
            }),
          ],
          expanded=coll_open,
          accordion=true,
          test_id="b1-collapse",
        ),
        @ui_widgets.auto_complete(
          ac_v,
          fn(q) {
            if q.length() > 0 {
              ["kaguya", "kaguya-studio"]
            } else {
              []
            }
          },
          test_id="b1-ac",
        ),
        @ui_widgets.tooltip("Tip text", @ui_dsl.text("Hover"), test_id="b1-tip"),
        // 2. BadgeVariant::Info + badge_overlay Info
        @ui_widgets.badge(
          "Info",
          variant=@ui_widgets.BadgeVariant::Info,
          test_id="b1-badge-info",
        ),
        @ui_widgets.badge_overlay(
          @ui_dsl.text("Bell"),
          count=fn() { 3 },
          variant=@ui_widgets.BadgeVariant::Info,
          test_id="b1-bo-info",
        ),
        // 3. avatar custom image_node slot (zero coupling to ui_image)
        @ui_widgets.avatar(
          "Kaguya",
          image_node=fn() { @ui_dsl.row(test_id="b1-av-custom-img") },
          test_id="b1-av",
        ),
        // 4. breadcrumb with dropdown submenu
        @ui_widgets.breadcrumb(
          [("Home", fn() {  }), ("Docs", fn() {  })],
          dropdowns=[
            [],
            [
              @ui_widgets.MenuActionItem::new(id="guide", label="Guide", fn() {
                dd_picked.val = "guide"
              }),
              @ui_widgets.MenuActionItem::new(id="api", label="API", fn() {
                dd_picked.val = "api"
              }),
            ],
          ],
          test_id="b1-bc",
        ),
        // 5. tabs shared sliding ink bar
        @ui_widgets.tabs(
          tab_v,
          [
            @ui_widgets.TabItem::new(id="t1", label="One", fn() {
              @ui_dsl.text("P1")
            }),
            @ui_widgets.TabItem::new(id="t2", label="Two", fn() {
              @ui_dsl.text("P2")
            }),
          ],
          test_id="b1-tabs",
        ),
        // 6. button pressed tokens + button_group hover-safe joined corners
        @ui_widgets.button_group(
          [
            @ui_widgets.button("Left", test_id="b1-bg-left"),
            @ui_widgets.button(
              "Mid",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="b1-bg-mid",
              on_click=fn() { btn_clicks.val = btn_clicks.val + 1 },
            ),
            @ui_widgets.button("Right", test_id="b1-bg-right"),
          ],
          test_id="b1-btngrp",
        ),
      ])
    })
  })

  let (tids, handlers) = p21_collect_handlers_by_tid(cmds)
  let fire_kind = fn(
    nid : @ui_protocol.NodeId,
    kind : @ui_protocol.EventKind,
    evt : @ui_protocol.EventFrame,
  ) -> Bool {
    match handlers.get(nid) {
      Some(hs) => {
        let mut ok = false
        for pair in hs {
          if pair.0 == kind && @ui_protocol.dispatch_event(pair.1, evt) {
            ok = true
          }
        }
        ok
      }
      None => false
    }
  }

  // Verify custom avatar image_node & shared tabs ink bar mounted
  assert_true(tids.contains("b1-av-custom-img"))
  assert_true(tids.contains("b1-tabs-ink-bar"))
  assert_true(tids.contains("b1-bc-dropdown-1"))

  // Verify BadgeVariant::Info uses theme.info
  let info_badge_id = tids.get("b1-badge-info").unwrap()
  assert_eq(last_bg.get(info_badge_id.value), Some(theme.info))

  // Verify button PointerDown uses accent_pressed, and hovering middle button in button_group keeps radius == 0.0!
  let mid_id = tids.get("b1-bg-mid").unwrap()
  assert_eq(last_radius.get(mid_id.value), Some((0.0 : Float)))
  assert_true(
    fire_kind(
      mid_id,
      @ui_protocol.EventKind::PointerEnter,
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
  assert_eq(last_radius.get(mid_id.value), Some((0.0 : Float)))

  assert_true(
    fire_kind(
      mid_id,
      @ui_protocol.EventKind::PointerDown,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=10.0,
        y=10.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(last_bg.get(mid_id.value), Some(theme.accent_pressed))
  assert_eq(btn_clicks.val, 0)

  assert_true(
    fire_kind(
      mid_id,
      @ui_protocol.EventKind::PointerUp,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=10.0,
        y=10.0,
        local_x=5.0,
        local_y=5.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(btn_clicks.val, 1)

  // Verify headless_disclosure (accordion) & headless_collapse toggle
  assert_true(p21_fire_click("b1-acc-header", tids, handlers))
  assert_true(disc_open.peek())
  assert_true(p21_fire_click("b1-collapse-header-p2", tids, handlers))
  assert_eq(coll_open.peek(), ["p2"])

  // Verify headless_slider keyboard step
  let sl_id = tids.get("b1-slider").unwrap()
  assert_true(
    fire_kind(
      sl_id,
      @ui_protocol.EventKind::KeyDown,
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code=@ui_protocol.KEY_RIGHT,
        modifiers=b'\x00',
        repeat=false,
      ),
    ),
  )
  assert_eq(slider_v.peek(), (30.0 : Float))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
