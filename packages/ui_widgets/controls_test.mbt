///|
test "dual-target Phase 5 controls emit semantics, handle events, and react to theme switches" {
  @ui_protocol.reset_bridge()
  let mut visual_updates = 0
  let semantics_roles : Array[@ui_protocol.A11yRole] = []
  let handlers : Map[UInt32, Array[@ui_protocol.HandlerId]] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetVisualStyle(..) =>
        visual_updates = visual_updates + 1
      @ui_protocol.Command::SetSemantics(props~, ..) =>
        if props.role is Some(r) {
          semantics_roles.push(r)
        }
      @ui_protocol.Command::BindEvent(id~, handler_id~, ..) =>
        match handlers.get(id.value) {
          Some(arr) => arr.push(handler_id)
          None => handlers[id.value] = [handler_id]
        }
      _ => ()
    }
  })

  let theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::light())
  let checked = @ui_reactive.use_signal(false)
  let switched = @ui_reactive.use_signal(false)
  let radio = @ui_reactive.use_signal("a")
  let slider_v = @ui_reactive.use_signal((20.0 : Float))
  let tab = @ui_reactive.use_signal("t1")
  let expanded = @ui_reactive.use_signal(false)
  let choice = @ui_reactive.use_signal("x")
  let modal_open = @ui_reactive.use_signal(false)

  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.provide_theme(theme, fn() {
      @ui_widgets.card(children=[
        @ui_widgets.badge("New", variant=@ui_widgets.BadgeVariant::Success),
        @ui_widgets.divider(),
        @ui_widgets.checkbox(checked, label="Agree"),
        @ui_widgets.switch_toggle(switched, label="Dark"),
        @ui_widgets.radio_group(radio, [("a", "Alpha"), ("b", "Beta")]),
        @ui_widgets.slider(slider_v, min=0.0, max=100.0, step=10.0),
        @ui_widgets.progress_bar(fn() { slider_v.get() }),
        @ui_widgets.tabs(tab, [
          @ui_widgets.TabItem::new(id="t1", label="One", fn() {
            @ui_dsl.text("Panel 1")
          }),
          @ui_widgets.TabItem::new(id="t2", label="Two", fn() {
            @ui_dsl.text("Panel 2")
          }),
        ]),
        @ui_widgets.accordion(expanded, title="More", children=fn() {
          [@ui_dsl.text("Details")]
        }),
        @ui_widgets.select(choice, [("x", "X"), ("y", "Y")]),
        @ui_widgets.modal(modal_open, title="Modal"),
      ])
    })
  })

  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::CheckBox))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::Switch))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::RadioGroup))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::RadioButton))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::Slider))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::ProgressBar))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::TabList))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::Tab))
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::ComboBox))

  // Switching theme re-emits paint-only SetVisualStyle updates reactively.
  let before_visual = visual_updates
  theme.set(@ui_dsl.ThemeTokens::dark())
  assert_true(visual_updates > before_visual)

  // Opening modal mounts Dialog semantics dynamically with active Dark theme.
  modal_open.set(true)
  assert_true(semantics_roles.contains(@ui_protocol.A11yRole::Dialog))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "spinner renders svg-spinners:ring-resize morphing arc, rotates 360deg over 2s, and releases frame timer on dispose" {
  @ui_protocol.reset_bridge()
  let mut image_updates = 0
  let rotations : Array[Float] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetImage(width~, height~, rgba~, ..) =>
        if width >= 32 && height >= 32 && rgba.length() == width * height * 4 {
          image_updates = image_updates + 1
        }
      @ui_protocol.Command::SetTransform(transform~, ..) =>
        rotations.push(transform.rotation)
      _ => ()
    }
  })

  assert_true(
    @ui_widgets.svg_spinner_ring_resize().contains("stroke-dasharray"),
  )
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_widgets.spinner(
      size=@ui_widgets.SpinnerSize::Md,
      label="Loading...",
      test_id="loop-spinner",
    )
  })
  assert_true(image_updates >= 1)
  assert_eq(@ui_protocol.has_active_frame_timers(), true)

  // Step across >1 full 2000ms revolution (matching SvgSpinnersRingResize.svg dur="2s"):
  // rotation advances smoothly, wraps cleanly within [0, 2pi), and updates inner 1.5s morph frames.
  let _ = @ui_dsl.dispatch_frame_step_listeners(500.0)
  let _ = @ui_dsl.dispatch_frame_step_listeners(500.0)
  let _ = @ui_dsl.dispatch_frame_step_listeners(1200.0)
  assert_eq(rotations.length(), 3)
  assert_true(rotations[0] > (1.5 : Float) && rotations[0] < (1.7 : Float))
  assert_true(rotations[1] > rotations[0])
  assert_true(rotations[2] >= (0.0 : Float) && rotations[2] < (6.3 : Float))
  // After 2200ms (> 2000ms period), wrapped angle is 200ms/2000ms * 2pi (~0.628 rad), smaller than rotations[1]!
  assert_true(rotations[2] < rotations[1])
  assert_true(image_updates >= 3)

  // Disposing scope releases the frame timer cleanly.
  scope.dispose()
  assert_eq(@ui_protocol.has_active_frame_timers(), false)
  @ui_protocol.clear_direct_sink()
}

///|
test "Phase 21A: form controls align on 34px Medium grid and emit unified focus ring on FocusChange" {
  @ui_protocol.reset_bridge()
  let tid_to_id : Map[String, UInt32] = Map([])
  let heights : Map[UInt32, @ui_protocol.Size] = Map([])
  let focus_handlers : Map[UInt32, @ui_protocol.HandlerId] = Map([])
  let shadows : Map[UInt32, @ui_protocol.BoxShadow] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) =>
        tid_to_id[test_id] = id.value
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        if style.height is Some(h) {
          heights[id.value] = h
        }
      @ui_protocol.Command::BindEvent(
        id~,
        kind=@ui_protocol.EventKind::FocusChange,
        handler_id~,
      ) => focus_handlers[id.value] = handler_id
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        if style.shadow is Some(sh) {
          shadows[id.value] = sh
        }
      _ => ()
    }
  })

  let txt_val = @ui_reactive.use_signal("")
  let num_val = @ui_reactive.use_signal(10.0)
  let sel_val = @ui_reactive.use_signal("a")
  let date_val = @ui_reactive.use_signal("")
  let chk_val = @ui_reactive.use_signal(false)
  let sw_val = @ui_reactive.use_signal(false)
  let rad_val = @ui_reactive.use_signal("x")
  let sld_val = @ui_reactive.use_signal((50.0 : Float))
  let tab_val = @ui_reactive.use_signal("t1")

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.row(children=[
      @ui_widgets.button("Go", test_id="align-btn"),
      @ui_widgets.text_input(txt_val, test_id="align-input"),
      @ui_widgets.number_input(num_val, test_id="align-num"),
      @ui_widgets.select(sel_val, [("a", "A")], test_id="align-sel"),
      @ui_widgets.date_picker(date_val, test_id="align-date"),
      @ui_widgets.checkbox(chk_val, label="Chk", test_id="foc-chk"),
      @ui_widgets.switch_toggle(sw_val, label="Sw", test_id="foc-sw"),
      @ui_widgets.radio_group(rad_val, [("x", "X")], test_id="foc-rad"),
      @ui_widgets.slider(sld_val, test_id="foc-sld"),
      @ui_widgets.tabs(
        tab_val,
        [
          @ui_widgets.TabItem::new(id="t1", label="T1", fn() {
            @ui_dsl.text("1")
          }),
        ],
        test_id="foc-tabs",
      ),
    ])
  })

  // 1) All 5 row controls align on the exact 34px Medium grid.
  let btn_id = tid_to_id.get("align-btn").unwrap()
  let inp_id = tid_to_id.get("align-input").unwrap()
  let sel_id = tid_to_id.get("align-sel").unwrap()
  let date_id = tid_to_id.get("align-date-trigger").unwrap()
  assert_eq(heights.get(btn_id), Some(@ui_protocol.Size::Px(34.0)))
  assert_eq(heights.get(inp_id), Some(@ui_protocol.Size::Px(34.0)))
  assert_eq(heights.get(sel_id), Some(@ui_protocol.Size::Px(34.0)))
  assert_eq(heights.get(date_id), Some(@ui_protocol.Size::Px(34.0)))

  // 2) FocusChange(true) triggers visible focus ring on form controls (while Tabs stay clean with zero blur glow).
  for
    tid in [
      "align-btn", "align-sel", "foc-chk", "foc-sw", "foc-rad-x", "foc-sld",
    ] {
    let nid = tid_to_id.get(tid).unwrap()
    let hid = focus_handlers.get(nid).unwrap()
    shadows.clear()
    assert_true(
      @ui_protocol.dispatch_event(
        hid,
        @ui_protocol.EventFrame::Focus(focused=true),
      ),
    )
    let mut found_ring = false
    shadows.each(fn(_, sh) {
      if sh.blur == (4.0 : Float) &&
        sh.spread == (2.0 : Float) &&
        sh.color.a.to_int() > 0 {
        found_ring = true
      }
    })
    assert_true(found_ring)
    assert_true(
      @ui_protocol.dispatch_event(
        hid,
        @ui_protocol.EventFrame::Focus(focused=false),
      ),
    )
  }

  // Verify Tabs emit NO Gaussian blur focus halo on click/focus (Naive UI parity)
  let tab_nid = tid_to_id.get("foc-tabs-tab-t1").unwrap()
  let tab_hid = focus_handlers.get(tab_nid).unwrap()
  shadows.clear()
  assert_true(
    @ui_protocol.dispatch_event(
      tab_hid,
      @ui_protocol.EventFrame::Focus(focused=true),
    ),
  )
  assert_eq(shadows.length(), 0)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Naive UI parity: loading_signal scale-in/out, notification height-collapse, breadcrumb per-item sep, pagination slots, tree_select" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let texts : Array[String] = []
  let height_zero_nodes : Array[UInt32] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::SetText(content~, ..) => texts.push(content)
      @ui_protocol.Command::SetLayoutStyle(id~, style~) =>
        if style.height == Some(@ui_protocol.Size::Px(0.0)) {
          height_zero_nodes.push(id.value)
        }
      _ => ()
    }
  })

  let txt = @ui_reactive.use_signal("hello")
  let num = @ui_reactive.use_signal(42.0)
  let load_sig = @ui_reactive.use_signal(false)
  let toasts = @ui_widgets.ToastStore::new()
  let tid1 = toasts.push("Notice 1", description="Top notification")
  let _ = toasts.push("Notice 2", description="Slides up smoothly")
  let pg = @ui_reactive.use_signal(1)
  let ts_val = @ui_reactive.use_signal("")
  let ts_keys : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
    "a1",
  ])
  let ts_items : Array[@ui_base.HeadlessTreeItem] = [
    { id: "a", label: "Alpha", depth: 0, has_children: true, },
    { id: "a1", label: "Alpha-1", depth: 1, has_children: false, },
  ]

  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_widgets.text_input(txt, loading_signal=load_sig, test_id="ls-inp"),
      @ui_widgets.number_input(num, loading_signal=load_sig, test_id="ls-num"),
      @ui_widgets.toast_host(toasts, test_id="th-collapse"),
      @ui_widgets.breadcrumb(
        [("A", fn() { () }), ("B", fn() { () }), ("C", fn() { () })],
        item_separators=[">", "~"],
        test_id="bc-per-item",
      ),
      @ui_widgets.pagination(
        pg,
        10,
        item_count=100,
        prefix=fn(_p, _ps, ic, _pc) { @ui_dsl.text("Total \{ic}") },
        display_order=[
          @ui_widgets.PaginationSection::QuickJumper,
          @ui_widgets.PaginationSection::Pages,
          @ui_widgets.PaginationSection::SizePicker,
        ],
        test_id="pg-parity",
      ),
      @ui_widgets.tree_select(
        ts_val,
        ts_items,
        multiple=true,
        selected_keys=ts_keys,
        show_path=true,
        test_id="ts-parity",
      ),
    ])
  })

  // 1) Toggle loading_signal true -> false triggers scale-in mount & scale-out exit transition
  assert_true(id_by_tid.get("ls-inp-loading") is None)
  load_sig.set(true)
  assert_true(id_by_tid.get("ls-inp-loading") is Some(_))
  assert_true(id_by_tid.get("ls-num-loading") is Some(_))
  load_sig.set(false)
  assert_true(@ui_dsl.active_exiting_transition_count() >= 2)
  let _ = @ui_dsl.tick_exiting_transitions(300.0)

  // 2) Dismissing notification emits height -> Px(0.0) collapse so siblings glide up smoothly
  height_zero_nodes.clear()
  toasts.dismiss(tid1)
  assert_true(height_zero_nodes.length() >= 1)
  assert_true(@ui_dsl.active_exiting_transition_count() >= 1)
  let _ = @ui_dsl.tick_exiting_transitions(400.0)

  // 3) Breadcrumb per-item separators & Pagination prefix & TreeSelect show_path
  assert_true(texts.contains(">"))
  assert_true(texts.contains("~"))
  assert_true(texts.contains("Total 100"))
  assert_true(texts.contains("Alpha / Alpha-1"))

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "Naive UI visual parity: Switch visible dark rail, Ghost focus without Gaussian blur, and true dashed Button border" {
  @ui_protocol.reset_bridge()
  let tid_to_id : Map[String, UInt32] = Map([])
  let visuals : Map[UInt32, @ui_protocol.VisualStyle] = Map([])
  let focus_handlers : Map[UInt32, @ui_protocol.HandlerId] = Map([])
  let layout_handlers : Map[UInt32, @ui_protocol.HandlerId] = Map([])
  let images : Map[UInt32, (Int32, Int32, Bytes)] = Map([])
  let children_by_parent : Map[UInt32, Array[UInt32]] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) =>
        tid_to_id[test_id] = id.value
      @ui_protocol.Command::InsertChild(parent~, child~, ..) =>
        match children_by_parent.get(parent.value) {
          Some(arr) => arr.push(child.value)
          None => children_by_parent[parent.value] = [child.value]
        }
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        visuals[id.value] = style
      @ui_protocol.Command::BindEvent(
        id~,
        kind=@ui_protocol.EventKind::FocusChange,
        handler_id~,
      ) => focus_handlers[id.value] = handler_id
      @ui_protocol.Command::BindEvent(
        id~,
        kind=@ui_protocol.EventKind::LayoutChanged,
        handler_id~,
      ) => layout_handlers[id.value] = handler_id
      @ui_protocol.Command::SetImage(id~, width~, height~, rgba~, ..) =>
        images[id.value] = (width, height, rgba)
      _ => ()
    }
  })

  let theme_sig = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())
  let sw_off = @ui_reactive.use_signal(false)
  let sw_dis = @ui_reactive.use_signal(false)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.provide_theme(theme_sig, fn() {
      @ui_dsl.row(children=[
        @ui_widgets.switch_toggle(sw_off, label="Off", test_id="parity-sw-off"),
        @ui_widgets.switch_toggle(
          sw_dis,
          label="Disabled",
          disabled=true,
          test_id="parity-sw-dis",
        ),
        @ui_widgets.button(
          "Ghost",
          variant=@ui_widgets.ButtonVariant::Ghost,
          test_id="parity-btn-ghost",
        ),
        @ui_widgets.button(
          "Dashed",
          variant=@ui_widgets.ButtonVariant::Danger,
          dashed=true,
          test_id="parity-btn-dashed",
        ),
      ])
    })
  })

  // 1) Switch unchecked rail in Dark mode uses translucent white (clearly visible against dark cards, NOT bg_surface_secondary)
  let sw_off_id = tid_to_id.get("parity-sw-off").unwrap()
  let sw_track_id = children_by_parent.get(sw_off_id).unwrap()[0]
  let dark_rail = visuals.get(sw_track_id).unwrap().bg_color.unwrap()
  assert_true(dark_rail != @ui_dsl.ThemeTokens::dark().bg_surface_secondary)
  assert_eq(dark_rail.r, b'\xFF')
  assert_true(dark_rail.a.to_int() >= 45 && dark_rail.a.to_int() <= 70)

  // Disabled switch applies clean 0.45 opacity on the whole control
  let sw_dis_id = tid_to_id.get("parity-sw-dis").unwrap()
  assert_eq(visuals.get(sw_dis_id).unwrap().opacity, Some((0.45 : Float)))

  // Switching to Light theme switches rail to translucent black
  theme_sig.set(@ui_dsl.ThemeTokens::light())
  let light_rail = visuals.get(sw_track_id).unwrap().bg_color.unwrap()
  assert_eq(light_rail.r, b'\x00')
  assert_true(light_rail.a.to_int() >= 30 && light_rail.a.to_int() <= 55)

  // 2) Ghost button emits NO Gaussian blur focus shadow on Focus(true), using crisp flat bg tint instead
  let ghost_id = tid_to_id.get("parity-btn-ghost").unwrap()
  let ghost_foc_hid = focus_handlers.get(ghost_id).unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      ghost_foc_hid,
      @ui_protocol.EventFrame::Focus(focused=true),
    ),
  )
  let ghost_vis = visuals.get(ghost_id).unwrap()
  assert_true(ghost_vis.shadow is None)
  assert_true(ghost_vis.bg_color.unwrap().a > b'\x00')

  // 3) Dashed button has border_width == 0 (no solid border), no Gaussian blur shadow on focus,
  //    and renders a real dashed RGBA border texture with alternating opaque dashes & transparent gaps!
  let dashed_id = tid_to_id.get("parity-btn-dashed").unwrap()
  let dashed_img_id = tid_to_id.get("parity-btn-dashed-dashed-border").unwrap()
  let dashed_foc_hid = focus_handlers.get(dashed_id).unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      dashed_foc_hid,
      @ui_protocol.EventFrame::Focus(focused=true),
    ),
  )
  let dashed_vis = visuals.get(dashed_id).unwrap()
  assert_eq(dashed_vis.border_width, Some((0.0 : Float)))
  assert_true(dashed_vis.shadow is None)

  // Simulate layout pass reporting 100x34 button bounds -> dashed border RGBA texture rasterizes
  let dashed_lay_hid = layout_handlers.get(dashed_id).unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      dashed_lay_hid,
      @ui_protocol.EventFrame::LayoutChanged(
        x=0.0,
        y=0.0,
        width=100.0,
        height=34.0,
      ),
    ),
  )
  let (img_w, img_h, rgba) = images.get(dashed_img_id).unwrap()
  assert_true(img_w >= 100 && img_h >= 34)
  // Scan top border row (y=1 at 2x scale) across the middle straight segment: must see BOTH dashes and gaps!
  let mut opaque_count = 0
  let mut gap_count = 0
  let mut transitions = 0
  let mut prev_on = false
  let y_scan = 1
  for x in (img_w / 6)..<(img_w * 5 / 6) {
    let a = rgba[(y_scan * img_w + x) * 4 + 3].to_int()
    let on = a > 128
    if on {
      opaque_count = opaque_count + 1
    } else if a == 0 {
      gap_count = gap_count + 1
    }
    if x > img_w / 6 && on != prev_on {
      transitions = transitions + 1
    }
    prev_on = on
  }
  assert_true(opaque_count > 10)
  assert_true(gap_count > 10)
  assert_true(transitions >= 6)

  // 4. Card embedded=true removes border & elevation shadow (matching Naive UI embedded card)
  let embedded_card = @ui_widgets.card(
    title="Embedded",
    elevated=true,
    bordered=true,
    embedded=true,
    test_id="emb-card",
    children=[@ui_dsl.text("Body")],
  )
  let emb_vis = visuals.get(embedded_card.id().value).unwrap()
  assert_eq(emb_vis.border_width, Some((0.0 : Float)))
  assert_true(emb_vis.shadow is None)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
