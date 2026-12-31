///|
/// Declarative tab descriptor used by `tabs`.
pub(all) struct TabItem {
  id : String
  label : String
  content : () -> @ui_dsl.Node
}

///|
/// Construct a `TabItem` descriptor.
pub fn TabItem::new(
  id~ : String,
  label~ : String,
  content : () -> @ui_dsl.Node,
) -> TabItem {
  { id, label, content, }
}

///|
/// Tabbed navigation container (`A11yRole::TabList` + `A11yRole::Tab` + directional sliding panels)
/// supporting pointer selection, hover feedback, full-width active ink bars,
/// `ArrowLeft`/`ArrowRight`/`Home`/`End` keyboard switching, and directional left/right
/// slide transitions (`tab1 -> tab2` slides left; `tab2 -> tab1` slides right).
pub fn tabs(
  active : @ui_reactive.Signal[String],
  items : Array[TabItem],
  animated~ : Bool = true,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let n = items.length()
  let content_by_id : Map[String, () -> @ui_dsl.Node] = Map([])
  for item in items {
    content_by_id[item.id] = item.content
  }
  let index_of_tab = fn(id : String) -> Int32 {
    for i in 0..<n {
      if items[i].id == id {
        return i
      }
    }
    0
  }
  let select_idx = fn(idx : Int32) {
    if idx >= 0 && idx < n {
      let id = items[idx].id
      active.set(id)
      on_change(id)
    }
  }
  let transparent = @ui_protocol.Color::rgba(0, 0, 0, 0.0)
  let tab_nodes : Array[@ui_dsl.Node] = Array(capacity=n)
  for idx in 0..<n {
    let item = items[idx]
    let tid = item.id
    let is_selected = fn() { active.get() == tid }
    let hovered = @ui_reactive.use_signal(false)
    let init_sel = active.peek() == tid
    let lbl = @ui_dsl.text(
      item.label,
      size=14.0,
      weight=if init_sel {
        @ui_protocol.FontWeight::SemiBold
      } else {
        @ui_protocol.FontWeight::Regular
      },
      color=if init_sel { t0.text_primary } else { t0.text_secondary },
      align=@ui_protocol.TextAlign::Center,
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(lbl, fn() {
      let t = @ui_dsl.use_theme()
      let sel = is_selected()
      let hov = hovered.get()
      {
        font_size: 14.0,
        weight: if sel {
          @ui_protocol.FontWeight::SemiBold
        } else {
          @ui_protocol.FontWeight::Regular
        },
        color: if sel || hov {
          t.text_primary
        } else {
          t.text_secondary
        },
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let indicator = @ui_dsl.row(
      width=@ui_protocol.Size::Auto,
      height=@ui_protocol.Size::Px(2.0),
      bg=if init_sel { t0.accent_primary } else { transparent },
      radius=1.0,
      animate=@ui_protocol.Transition::snappy(),
    )
    @ui_dsl.bind_visual_style(indicator, fn() {
      let t = @ui_dsl.use_theme()
      let sel = is_selected()
      {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: Some(if sel { t.accent_primary } else { transparent }),
        radius: Some(1.0),
      }
    })
    let label_box = @ui_dsl.row(
      padding=@ui_protocol.Edge::symmetric(vertical=9.0, horizontal=4.0),
      align=@ui_protocol.Align::Center,
      justify=@ui_protocol.Justify::Center,
      children=[lbl],
    )
    let tab_tid = match test_id {
      Some(prefix) => Some("\{prefix}-tab-\{tid}")
      None => None
    }
    let tab_node = @ui_dsl.column(
      style=@ui_dsl.Style::of([@ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer)]),
      align=@ui_protocol.Align::Stretch,
      test_id?=tab_tid,
      children=[label_box, indicator],
    )
    let _ = @ui_reactive.use_effect(fn() {
      let sel = is_selected()
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if sel {
        bits = bits | @ui_protocol.A11Y_STATE_SELECTED
      }
      @ui_protocol.emit_set_semantics(tab_node.id(), {
        role: Some(@ui_protocol.A11yRole::Tab),
        label: Some(item.label),
        value: Some(tid),
        description: None,
        state_bits: Some(bits),
      })
    })
    let handler = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          select_idx(idx)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => hovered.set(false)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          match
            @ui_base.handle_roving_key(
              key_code,
              idx,
              n,
              orientation=@ui_base.NavOrientation::Horizontal,
              wrap=true,
            ) {
            @ui_base.RovingKeyAction::MoveTo(next)
            | @ui_base.RovingKeyAction::Activate(next) => select_idx(next)
            _ => ()
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      tab_node.id(),
      @ui_protocol.EventKind::Click,
      handler,
    )
    @ui_protocol.emit_bind_event(
      tab_node.id(),
      @ui_protocol.EventKind::KeyDown,
      handler,
    )
    @ui_protocol.emit_bind_event(
      tab_node.id(),
      @ui_protocol.EventKind::PointerEnter,
      handler,
    )
    @ui_protocol.emit_bind_event(
      tab_node.id(),
      @ui_protocol.EventKind::PointerLeave,
      handler,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
    tab_nodes.push(tab_node)
  }
  let tab_row = @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    gap=24.0,
    align=@ui_protocol.Align::End,
    children=tab_nodes,
  )
  let hairline = @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Px(1.0),
    bg=t0.border_subtle,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_visual_style(hairline, fn() {
    let t = @ui_dsl.use_theme()
    { ..@ui_protocol.VisualStyle::empty(), bg_color: Some(t.border_subtle), }
  })
  let tablist = @ui_dsl.column(width=@ui_protocol.Size::Fill, children=[
    tab_row, hairline,
  ])
  @ui_protocol.emit_set_semantics(tablist.id(), {
    ..@ui_protocol.A11yProps::empty(),
    role: Some(@ui_protocol.A11yRole::TabList),
  })

  // Directional sliding tab panel viewport
  let panel_host = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Relative),
      @ui_dsl.clip_overflow(),
      @ui_dsl.w_fill(),
    ]),
    width=@ui_protocol.Size::Fill,
    children=[],
  )
  let captured_ctx = @ui_reactive.capture_context_snapshot()
  let base_path = @ui_reactive.current_instance_path()
  let prev_idx : Ref[Int32] = Ref(-1)
  let current_id : Ref[String?] = Ref(None)
  let current_node : Ref[@ui_dsl.Node?] = Ref(None)
  let current_scope : Ref[@ui_reactive.ReactiveScope?] = Ref(None)
  let slide_px : Float = 56.0
  let exit_tr = @ui_protocol.Transition::Tween(
    duration_ms=240.0,
    easing=@ui_protocol.Easing::EaseOut,
  )
  let enter_tr = @ui_protocol.Transition::Tween(
    duration_ms=260.0,
    easing=@ui_protocol.Easing::EaseOut,
  )
  let _ = @ui_reactive.use_effect(fn() {
    let tid = active.get()
    if current_id.val == Some(tid) {
      return
    }
    let new_idx = index_of_tab(tid)
    let old_idx = prev_idx.val
    let is_switch = current_id.val is Some(_)
    let dir : Float = if new_idx >= old_idx {
      (1.0 : Float)
    } else {
      (-1.0 : Float)
    }
    match (current_node.val, current_scope.val) {
      (Some(old_node), Some(old_scope)) =>
        if animated {
          @ui_protocol.emit_set_layout(old_node.id(), {
            ..@ui_protocol.LayoutStyle::empty(),
            position: Some(@ui_protocol.PositionMode::Absolute),
            top: Some((0.0 : Float)),
            left: Some((0.0 : Float)),
            right: Some((0.0 : Float)),
          })
          @ui_dsl.schedule_exit_transition(
            old_node,
            old_scope,
            exit_tr,
            to_opacity=0.0,
            to_tx=-dir * slide_px,
            to_ty=0.0,
          )
        } else {
          old_scope.dispose()
          @ui_protocol.emit_remove_node(old_node.id())
        }
      _ => ()
    }
    let pane_path = "\{base_path}/tab#\{@ui_dsl.escape_instance_key(tid)}"
    let pane_tid = match test_id {
      Some(prefix) => Some("\{prefix}-panel-\{tid}")
      None => None
    }
    let (next_node, next_scope) = @ui_reactive.with_instance_path(pane_path, fn() {
      @ui_reactive.with_scope(fn() {
        @ui_reactive.with_context_snapshot(captured_ctx, fn() {
          let body = match content_by_id.get(tid) {
            Some(render_fn) => render_fn()
            None => @ui_dsl.column(children=[])
          }
          @ui_dsl.column(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::only(top=10.0),
            test_id?=pane_tid,
            children=[body],
          )
        })
      })
    })
    @ui_protocol.emit_insert_child(panel_host.id(), next_node.id())
    if is_switch && animated {
      @ui_dsl.animate_enter(
        next_node,
        from_opacity=0.0,
        from_tx=dir * slide_px,
        from_ty=0.0,
        transition=enter_tr,
      )
    }
    current_id.val = Some(tid)
    prev_idx.val = new_idx
    current_node.val = Some(next_node)
    current_scope.val = Some(next_scope)
  })
  @ui_reactive.on_cleanup(fn() {
    if current_scope.val is Some(sc) {
      sc.dispose()
      current_scope.val = None
    }
  })

  @ui_dsl.column(width=@ui_protocol.Size::Fill, test_id?, children=[
    tablist, panel_host,
  ])
}

///|
/// Collapsible disclosure section (`accordion`) with 120Hz rotating chevron,
/// reactive `A11Y_STATE_EXPANDED`, and full `A11yAction::Expand` / `Collapse` automation support.
pub fn accordion(
  expanded : @ui_reactive.Signal[Bool],
  title~ : String = "Details",
  test_id? : String,
  children~ : () -> Array[@ui_dsl.Node] = fn() { [] },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let chevron_glyph = @ui_dsl.text_dyn(
    fn() { if expanded.get() { "▾" } else { "▸" } },
    size=13.0,
    weight=@ui_protocol.FontWeight::SemiBold,
    color=t0.text_secondary,
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(chevron_glyph, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 13.0,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: t.text_secondary,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let chevron_box = @ui_dsl.row(
    width=@ui_protocol.Size::Px(16.0),
    height=@ui_protocol.Size::Px(16.0),
    flex_shrink=0.0,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    children=[chevron_glyph],
  )
  let header_text = @ui_dsl.text(
    title,
    size=14.0,
    weight=@ui_protocol.FontWeight::SemiBold,
    color=t0.text_primary,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(header_text, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 14.0,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  let title_wrap = @ui_dsl.column(
    flex_grow=1.0,
    min_width=@ui_protocol.Size::Px(0.0),
    children=[header_text],
  )
  let header_tid = match test_id {
    Some(tid) => Some("\{tid}-header")
    None => None
  }
  let header = @ui_dsl.row(
    style=@ui_dsl.Style::of([@ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer)]),
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::symmetric(vertical=11.0, horizontal=14.0),
    gap=10.0,
    align=@ui_protocol.Align::Center,
    bg=t0.bg_surface,
    animate=@ui_dsl.theme_transition(),
    test_id?=header_tid,
    children=[chevron_box, title_wrap],
  )
  @ui_dsl.bind_visual_style(header, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      cursor: Some(@ui_protocol.CursorIcon::Pointer),
    }
  })
  let _ = @ui_reactive.use_effect(fn() {
    let is_open = expanded.get()
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if is_open {
      bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
    }
    @ui_protocol.emit_set_semantics(header.id(), {
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some(title),
      value: Some(if is_open { "expanded" } else { "collapsed" }),
      description: None,
      state_bits: Some(bits),
    })
  })
  let toggle = fn() { expanded.set(!expanded.peek()) }
  let handler = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
        toggle()
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) if key_code == @ui_protocol.KEY_ENTER ||
        key_code == @ui_protocol.KEY_SPACE => toggle()
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    header.id(),
    @ui_protocol.EventKind::Click,
    handler,
  )
  @ui_protocol.emit_bind_event(
    header.id(),
    @ui_protocol.EventKind::KeyDown,
    handler,
  )
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })

  let body = @ui_dsl.show(
    fn() { expanded.get() },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=160.0,
      easing=@ui_protocol.Easing::EaseInOut,
    ),
    exit_opacity=0.0,
    exit_ty=-4.0,
    fn() {
      let t_cur = @ui_dsl.use_theme_peek()
      let hairline = @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Px(1.0),
        bg=t_cur.border_subtle,
        animate=@ui_dsl.theme_transition(),
        children=[],
      )
      @ui_dsl.bind_visual_style(hairline, fn() {
        let t = @ui_dsl.use_theme()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(t.border_subtle),
        }
      })
      let body_content = @ui_dsl.column(
        gap=8.0,
        padding=@ui_protocol.Edge::symmetric(vertical=12.0, horizontal=14.0),
        width=@ui_protocol.Size::Fill,
        min_width=@ui_protocol.Size::Px(0.0),
        children=children(),
      )
      let body_box = @ui_dsl.column(
        style=@ui_dsl.Style::of([@ui_dsl.clip_overflow()]),
        width=@ui_protocol.Size::Fill,
        min_width=@ui_protocol.Size::Px(0.0),
        children=[hairline, body_content],
      )
      @ui_dsl.animate_enter(
        body_box,
        from_opacity=0.0,
        from_ty=-6.0,
        transition=@ui_protocol.Transition::spring_duration(
          duration_s=0.20,
          bounce=0.05,
        ),
      )
      body_box
    },
  )
  let wrapper = @ui_dsl.column(
    style=@ui_dsl.Style::of([@ui_dsl.clip_overflow()]),
    width=@ui_protocol.Size::Fill,
    min_width=@ui_protocol.Size::Px(0.0),
    bg=t0.bg_surface,
    radius=t0.radius_md,
    border_width=1.0,
    border_color=t0.border_subtle,
    animate=@ui_dsl.theme_transition(),
    test_id?,
    children=[header, body],
  )
  @ui_dsl.bind_visual_style(wrapper, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      radius: Some(t.radius_md),
      border_width: Some(1.0),
      border_color: Some(t.border_subtle),
      clip_overflow: Some(true),
    }
  })
  wrapper
}

///|
/// Controlled dropdown selector (`A11yRole::ComboBox`) with an out-of-flow
/// `PositionMode::Absolute` + `z_index=200` popup menu (`Menu` / `MenuItem`),
/// reactive `A11Y_STATE_EXPANDED`, keyboard `Enter`/`Space`/`Escape`, and
/// `A11yAction::Expand`/`Collapse` automation support.
pub fn select(
  selected : @ui_reactive.Signal[String],
  options : Array[(String, String)],
  placeholder~ : String = "Select...",
  width~ : Float = 220.0,
  disabled~ : Bool = false,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let box_w = if width < (80.0 : Float) { (80.0 : Float) } else { width }
  let open = @ui_reactive.use_signal(false)
  let find_label = fn(val : String) -> String? {
    for opt in options {
      if opt.0 == val {
        return Some(opt.1)
      }
    }
    None
  }
  let label_for = fn(val : String) -> String {
    match find_label(val) {
      Some(lbl) => lbl
      None => placeholder
    }
  }
  let init_matched = find_label(selected.peek()) is Some(_)
  let trigger_label = @ui_dsl.text_dyn(
    fn() { label_for(selected.get()) },
    size=14.0,
    color=if init_matched { t0.text_primary } else { t0.text_muted },
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(trigger_label, fn() {
    let t = @ui_dsl.use_theme()
    let matched = find_label(selected.get()) is Some(_)
    {
      font_size: 14.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: if matched {
        t.text_primary
      } else {
        t.text_muted
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  let chevron = @ui_dsl.text_dyn(
    fn() { if open.get() { "▴" } else { "▾" } },
    size=12.0,
    color=t0.text_muted,
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(chevron, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 12.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: t.text_muted,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let trigger = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.cursor(
        if disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    ]),
    width=@ui_protocol.Size::Px(box_w),
    height=@ui_protocol.Size::Px(36.0),
    gap=8.0,
    padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::SpaceBetween,
    bg=t0.bg_surface,
    radius=t0.radius_sm,
    border_width=1.0,
    border_color=t0.border,
    opacity?=if disabled { Some((0.5 : Float)) } else { None },
    animate=@ui_protocol.Transition::snappy(),
    test_id?,
    children=[trigger_label, chevron],
  )
  @ui_dsl.bind_visual_style(trigger, fn() {
    let t = @ui_dsl.use_theme()
    let is_open = open.get()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      radius: Some(t.radius_sm),
      border_width: Some(if is_open { (1.5 : Float) } else { (1.0 : Float) }),
      border_color: Some(if is_open { t.border_focus } else { t.border }),
      opacity: if disabled {
        Some((0.5 : Float))
      } else {
        Some((1.0 : Float))
      },
    }
  })
  let _ = @ui_reactive.use_effect(fn() {
    let is_open = open.get()
    let cur_label = label_for(selected.get())
    let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
    if disabled {
      bits = bits | @ui_protocol.A11Y_STATE_DISABLED
    }
    if is_open {
      bits = bits | @ui_protocol.A11Y_STATE_EXPANDED
    }
    @ui_protocol.emit_set_semantics(trigger.id(), {
      role: Some(@ui_protocol.A11yRole::ComboBox),
      label: Some(placeholder),
      value: Some(cur_label),
      description: None,
      state_bits: Some(bits),
    })
  })
  if !disabled {
    let handler = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          open.set(!open.peek())
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_ENTER ||
            key_code == @ui_protocol.KEY_SPACE {
            open.set(!open.peek())
          } else if key_code == @ui_protocol.KEY_ESCAPE {
            open.set(false)
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::Click,
      handler,
    )
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::KeyDown,
      handler,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
  }

  let backdrop_tid = match test_id {
    Some(prefix) => Some("\{prefix}-backdrop")
    None => None
  }
  let backdrop_layer = @ui_dsl.show(fn() { open.get() }, fn() {
    let bd = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Fixed,
      left=0.0,
      right=0.0,
      top=0.0,
      bottom=0.0,
      z_index=689,
      test_id?=backdrop_tid,
      children=[],
    )
    let bd_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          open.set(false)
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_ESCAPE => open.set(false)
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(bd.id(), @ui_protocol.EventKind::Click, bd_hid)
    @ui_protocol.emit_bind_event(
      bd.id(),
      @ui_protocol.EventKind::KeyDown,
      bd_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(bd_hid) })
    bd
  })

  let popup = @ui_dsl.show(
    fn() { open.get() },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=130.0,
      easing=@ui_protocol.Easing::EaseIn,
    ),
    exit_opacity=0.0,
    exit_sx=0.95,
    exit_sy=0.95,
    exit_ty=-4.0,
    fn() {
      let t = @ui_dsl.use_theme_peek()
      let tint_for = fn(theme : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
        @ui_protocol.Color::rgba(
          theme.accent_primary.r.to_int(),
          theme.accent_primary.g.to_int(),
          theme.accent_primary.b.to_int(),
          0.14,
        )
      }
      let menu_items : Array[@ui_dsl.Node] = []
      for opt in options {
        let (opt_val, opt_label) = opt
        let is_sel = selected.peek() == opt_val
        let item_txt = @ui_dsl.text(
          opt_label,
          size=14.0,
          weight=if is_sel {
            @ui_protocol.FontWeight::Medium
          } else {
            @ui_protocol.FontWeight::Regular
          },
          color=if is_sel { t.accent_primary } else { t.text_primary },
          animate=@ui_dsl.theme_transition(),
        )
        @ui_dsl.bind_text_style(item_txt, fn() {
          let theme = @ui_dsl.use_theme()
          {
            font_size: 14.0,
            weight: if is_sel {
              @ui_protocol.FontWeight::Medium
            } else {
              @ui_protocol.FontWeight::Regular
            },
            color: if is_sel {
              theme.accent_primary
            } else {
              theme.text_primary
            },
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        let item_children : Array[@ui_dsl.Node] = [item_txt]
        if is_sel {
          let check_mark = @ui_dsl.text(
            "✓",
            size=13.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=t.accent_primary,
            align=@ui_protocol.TextAlign::Right,
            animate=@ui_dsl.theme_transition(),
          )
          @ui_dsl.bind_text_style(check_mark, fn() {
            let theme = @ui_dsl.use_theme()
            {
              font_size: 13.0,
              weight: @ui_protocol.FontWeight::SemiBold,
              color: theme.accent_primary,
              align: @ui_protocol.TextAlign::Right,
              monospace: false,
            }
          })
          item_children.push(check_mark)
        }
        let opt_tid = match test_id {
          Some(prefix) => Some("\{prefix}-option-\{opt_val}")
          None => None
        }
        let item_node = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          ]),
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          padding=@ui_protocol.Edge::symmetric(vertical=7.0, horizontal=10.0),
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          bg?=if is_sel { Some(tint_for(t)) } else { None },
          radius=t.radius_sm,
          animate=@ui_dsl.theme_transition(),
          test_id?=opt_tid,
          children=item_children,
        )
        if is_sel {
          @ui_dsl.bind_visual_style(item_node, fn() {
            let theme = @ui_dsl.use_theme()
            {
              ..@ui_protocol.VisualStyle::empty(),
              bg_color: Some(tint_for(theme)),
              radius: Some(theme.radius_sm),
            }
          })
        }
        @ui_protocol.emit_set_semantics(item_node.id(), {
          role: Some(@ui_protocol.A11yRole::MenuItem),
          label: Some(opt_label),
          value: Some(opt_val),
          description: None,
          state_bits: Some(
            @ui_protocol.A11Y_STATE_FOCUSABLE |
            (if is_sel {
              @ui_protocol.A11Y_STATE_SELECTED
            } else {
              @ui_protocol.A11Y_STATE_NONE
            }),
          ),
        })
        let item_handler = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::Click,
              ..
            ) => {
              selected.set(opt_val)
              open.set(false)
              on_change(opt_val)
            }
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          item_node.id(),
          @ui_protocol.EventKind::Click,
          item_handler,
        )
        @ui_reactive.on_cleanup(fn() {
          @ui_protocol.unregister_handler(item_handler)
        })
        menu_items.push(item_node)
      }
      let menu_tid = match test_id {
        Some(prefix) => Some("\{prefix}-menu")
        None => None
      }
      let menu_shadow = @ui_protocol.BoxShadow::new(
        offset_y=8.0,
        blur=20.0,
        color=@ui_protocol.Color::rgba(0, 0, 0, 0.28),
      )
      let menu = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Absolute,
        top=40.0,
        left=0.0,
        z_index=690,
        width=@ui_protocol.Size::Px(box_w),
        padding=@ui_protocol.Edge::all(4.0),
        gap=2.0,
        bg=t.bg_surface_elevated,
        radius=t.radius_md,
        border_width=1.0,
        border_color=t.border_subtle,
        shadow=menu_shadow,
        test_id?=menu_tid,
        children=menu_items,
      )
      @ui_dsl.bind_visual_style(menu, fn() {
        let theme = @ui_dsl.use_theme()
        {
          ..@ui_protocol.VisualStyle::empty(),
          bg_color: Some(theme.bg_surface_elevated),
          radius: Some(theme.radius_md),
          border_width: Some(1.0),
          border_color: Some(theme.border_subtle),
          shadow: Some(menu_shadow),
        }
      })
      @ui_protocol.emit_set_semantics(menu.id(), {
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::Menu),
        label: Some(placeholder),
      })
      let menu_hid = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) if key_code == @ui_protocol.KEY_ESCAPE => open.set(false)
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        menu.id(),
        @ui_protocol.EventKind::Click,
        menu_hid,
      )
      @ui_protocol.emit_bind_event(
        menu.id(),
        @ui_protocol.EventKind::KeyDown,
        menu_hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(menu_hid) })
      @ui_dsl.animate_enter(
        menu,
        from_opacity=0.0,
        from_ty=-8.0,
        transition=@ui_protocol.Transition::spring_duration(
          duration_s=0.18,
          bounce=0.08,
        ),
      )
      menu
    },
  )

  @ui_dsl.column(
    width=@ui_protocol.Size::Px(box_w),
    position=@ui_protocol.PositionMode::Relative,
    children=[trigger, backdrop_layer, popup],
  )
}

///|
/// Open/close animation origin style for `modal` dialogs.
/// - `FromCursor` (default): zooms & fades out from the triggering pointer click position and reverses back on close.
/// - `FromCenter`: zooms & fades gently from the application viewport center and reverses on close.
#derive(Eq, Debug)
pub(all) enum ModalAnimation {
  FromCursor
  FromCenter
}

///|
/// Full-viewport modal dialog (`A11yRole::Dialog`) rendered via `PositionMode::Fixed` + `z_index=500`.
/// Supports smooth 120Hz open AND reverse close animations (`FromCursor` default or `FromCenter`),
/// optional viewport-clamped header dragging (`draggable=true`), traps pointer clicks while open,
/// and dismisses via backdrop click, close button, or `Escape`.
pub fn modal(
  open : @ui_reactive.Signal[Bool],
  title~ : String = "Dialog",
  width~ : Float = 420.0,
  animation~ : ModalAnimation = ModalAnimation::FromCursor,
  draggable~ : Bool = true,
  close_on_backdrop~ : Bool = true,
  test_id? : String,
  on_close~ : () -> Unit = fn() {  },
  children~ : () -> Array[@ui_dsl.Node] = fn() { [] },
) -> @ui_dsl.Node {
  let close_now = fn() {
    open.set(false)
    on_close()
  }
  let t0 = @ui_dsl.use_theme_peek()
  let transparent = @ui_protocol.Color::rgba(0, 0, 0, 0.0)
  let close_tid = match test_id {
    Some(tid) => Some("\{tid}-close")
    None => None
  }
  let drag_tid = match test_id {
    Some(tid) => Some("\{tid}-drag-handle")
    None => None
  }
  let title_txt = @ui_dsl.text(
    title,
    size=16.0,
    weight=@ui_protocol.FontWeight::Bold,
    color=t0.text_primary,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(title_txt, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 16.0,
      weight: @ui_protocol.FontWeight::Bold,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  let is_dragging_sig = @ui_reactive.use_signal(false)
  let drag_handle = @ui_dsl.row(
    flex_grow=1.0,
    min_width=@ui_protocol.Size::Px(0.0),
    align=@ui_protocol.Align::Center,
    test_id?=drag_tid,
    children=[title_txt],
  )
  if draggable {
    @ui_dsl.bind_visual_style(drag_handle, fn() {
      {
        ..@ui_protocol.VisualStyle::empty(),
        cursor: Some(
          if is_dragging_sig.get() {
            @ui_protocol.CursorIcon::Grabbing
          } else {
            @ui_protocol.CursorIcon::Grab
          },
        ),
      }
    })
  }
  let close_hovered = @ui_reactive.use_signal(false)
  let close_glyph = @ui_dsl.text(
    "×",
    size=20.0,
    weight=@ui_protocol.FontWeight::Medium,
    color=t0.text_muted,
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(close_glyph, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 20.0,
      weight: @ui_protocol.FontWeight::Medium,
      color: if close_hovered.get() {
        t.text_primary
      } else {
        t.text_muted
      },
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let close_row = @ui_dsl.row(
    style=@ui_dsl.Style::of([@ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer)]),
    width=@ui_protocol.Size::Px(30.0),
    height=@ui_protocol.Size::Px(30.0),
    flex_shrink=0.0,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    radius=6.0,
    animate=@ui_dsl.theme_transition(),
    test_id?=close_tid,
    children=[close_glyph],
  )
  @ui_dsl.bind_visual_style(close_row, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(
        if close_hovered.get() {
          t.bg_surface_secondary
        } else {
          transparent
        },
      ),
      radius: Some((6.0 : Float)),
      cursor: Some(@ui_protocol.CursorIcon::Pointer),
    }
  })
  let close_hover_hid = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerEnter,
        ..
      ) => close_hovered.set(true)
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerLeave,
        ..
      ) => close_hovered.set(false)
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    close_row.id(),
    @ui_protocol.EventKind::PointerEnter,
    close_hover_hid,
  )
  @ui_protocol.emit_bind_event(
    close_row.id(),
    @ui_protocol.EventKind::PointerLeave,
    close_hover_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(close_hover_hid)
  })
  let close_btn = @ui_base.headless_button(
    close_row,
    "Close",
    on_press=close_now,
  )
  let header_row = @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    gap=8.0,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::SpaceBetween,
    children=[drag_handle, close_btn],
  )
  let dialog_children : Array[@ui_dsl.Node] = [header_row, divider()]
  for ch in children() {
    dialog_children.push(ch)
  }
  let dialog_shadow = @ui_protocol.BoxShadow::new(
    offset_y=12.0,
    blur=28.0,
    color=@ui_protocol.Color::rgba(0, 0, 0, 0.36),
  )
  let dialog_card = @ui_dsl.column(
    width=@ui_protocol.Size::Px(width),
    padding=@ui_protocol.Edge::all(20.0),
    gap=14.0,
    bg=t0.bg_surface_elevated,
    radius=t0.radius_lg,
    opacity=0.0,
    border_width=1.0,
    border_color=t0.border_subtle,
    shadow=dialog_shadow,
    test_id?,
    children=dialog_children,
  )
  let card_rect = @ui_dsl.use_node_rect(dialog_card)
  @ui_dsl.bind_visual_style(dialog_card, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface_elevated),
      radius: Some(t.radius_lg),
      border_width: Some(1.0),
      border_color: Some(t.border_subtle),
      shadow: Some(dialog_shadow),
    }
  })
  @ui_protocol.emit_set_semantics(dialog_card.id(), {
    role: Some(@ui_protocol.A11yRole::Dialog),
    label: Some(title),
    value: None,
    description: None,
    state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
  })
  // Swallow clicks inside the dialog card so they do not bubble to backdrop dismissal; handle Escape.
  let card_handler = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) if key_code == @ui_protocol.KEY_ESCAPE => close_now()
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    dialog_card.id(),
    @ui_protocol.EventKind::Click,
    card_handler,
  )
  @ui_protocol.emit_bind_event(
    dialog_card.id(),
    @ui_protocol.EventKind::KeyDown,
    card_handler,
  )
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(card_handler) })

  let backdrop_tid = match test_id {
    Some(tid) => Some("\{tid}-backdrop")
    None => None
  }
  let backdrop = @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Fixed,
    top=0.0,
    right=0.0,
    bottom=0.0,
    left=0.0,
    z_index=500,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    bg=t0.bg_backdrop,
    opacity=0.0,
    test_id?=backdrop_tid,
    children=[dialog_card],
  )
  @ui_dsl.bind_visual_style(backdrop, fn() {
    let t = @ui_dsl.use_theme()
    { ..@ui_protocol.VisualStyle::empty(), bg_color: Some(t.bg_backdrop), }
  })
  let backdrop_handler = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
        if close_on_backdrop {
          close_now()
        }
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) if key_code == @ui_protocol.KEY_ESCAPE => close_now()
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    backdrop.id(),
    @ui_protocol.EventKind::Click,
    backdrop_handler,
  )
  @ui_protocol.emit_bind_event(
    backdrop.id(),
    @ui_protocol.EventKind::KeyDown,
    backdrop_handler,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(backdrop_handler)
  })

  // Bidirectional open / reverse-close 120Hz animation controller + viewport-clamped dragging.
  let was_open : Ref[Bool] = Ref(false)
  let saved_dx : Ref[Float] = Ref(0.0)
  let saved_dy : Ref[Float] = Ref(0.0)
  let drag_x : Ref[Float] = Ref(0.0)
  let drag_y : Ref[Float] = Ref(0.0)
  let dragging : Ref[Bool] = Ref(false)
  let start_px : Ref[Float] = Ref(0.0)
  let start_py : Ref[Float] = Ref(0.0)
  let start_dx : Ref[Float] = Ref(0.0)
  let start_dy : Ref[Float] = Ref(0.0)
  let open_card_tr = @ui_protocol.Transition::spring_duration(
    duration_s=0.18,
    bounce=0.06,
  )
  let close_card_tr = @ui_protocol.Transition::Tween(
    duration_ms=145.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  let open_bg_tr = @ui_protocol.Transition::Tween(
    duration_ms=135.0,
    easing=@ui_protocol.Easing::EaseOut,
  )
  let close_bg_tr = @ui_protocol.Transition::Tween(
    duration_ms=135.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  let closed_scale : Float = match animation {
    FromCursor => 0.22
    FromCenter => 0.84
  }
  let clamp_drag = fn(dx : Float, dy : Float) -> (Float, Float) {
    let r = card_rect.peek()
    let (vp_w, vp_h) = @ui_protocol.viewport_size()
    let mut nx = dx
    let mut ny = dy
    if r.width > (0.0 : Float) && vp_w > (0.0 : Float) {
      let min_dx = -r.x
      let max_dx = vp_w - r.x - r.width
      if max_dx < min_dx {
        nx = min_dx
      } else if nx < min_dx {
        nx = min_dx
      } else if nx > max_dx {
        nx = max_dx
      }
    }
    if r.height > (0.0 : Float) && vp_h > (0.0 : Float) {
      let min_dy = -r.y
      let max_dy = vp_h - r.y - r.height
      if max_dy < min_dy {
        ny = min_dy
      } else if ny < min_dy {
        ny = min_dy
      } else if ny > max_dy {
        ny = max_dy
      }
    }
    (nx, ny)
  }
  if draggable {
    let drag_handler = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          x~,
          y~,
          button~,
          ..
        ) =>
          if button == b'\x00' {
            dragging.val = true
            is_dragging_sig.set(true)
            start_px.val = x
            start_py.val = y
            start_dx.val = drag_x.val
            start_dy.val = drag_y.val
            @ui_protocol.emit_set_transition(
              dialog_card.id(),
              0U,
              @ui_protocol.Transition::Instant,
            )
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerMove,
          x~,
          y~,
          ..
        ) =>
          if dragging.val {
            let (nx, ny) = clamp_drag(
              start_dx.val + (x - start_px.val),
              start_dy.val + (y - start_py.val),
            )
            drag_x.val = nx
            drag_y.val = ny
            @ui_protocol.emit_set_transform(
              dialog_card.id(),
              @ui_protocol.Transform2D::translate(nx, ny),
            )
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          ..
        ) =>
          if dragging.val {
            dragging.val = false
            is_dragging_sig.set(false)
            @ui_protocol.emit_set_transition(
              dialog_card.id(),
              0xFFFFU,
              open_card_tr,
            )
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      drag_handle.id(),
      @ui_protocol.EventKind::PointerDown,
      drag_handler,
    )
    @ui_protocol.emit_bind_event(
      drag_handle.id(),
      @ui_protocol.EventKind::PointerMove,
      drag_handler,
    )
    @ui_protocol.emit_bind_event(
      drag_handle.id(),
      @ui_protocol.EventKind::PointerUp,
      drag_handler,
    )
    @ui_reactive.on_cleanup(fn() {
      @ui_protocol.unregister_handler(drag_handler)
    })
  }

  let _ = @ui_reactive.use_effect(fn() {
    let is_open = open.get()
    if is_open {
      let (dx, dy) = match animation {
        FromCursor =>
          match @ui_protocol.last_pointer_pos() {
            Some((px, py)) => {
              let (vw, vh) = @ui_protocol.viewport_size()
              (px - vw * (0.5 : Float), py - vh * (0.5 : Float))
            }
            None => ((0.0 : Float), (0.0 : Float))
          }
        FromCenter => ((0.0 : Float), (12.0 : Float))
      }
      saved_dx.val = dx
      saved_dy.val = dy
      @ui_protocol.emit_set_semantics(backdrop.id(), {
        ..@ui_protocol.A11yProps::empty(),
        state_bits: Some(@ui_protocol.A11Y_STATE_NONE),
      })
      @ui_protocol.emit_set_semantics(dialog_card.id(), {
        ..@ui_protocol.A11yProps::empty(),
        state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
      })
      if !was_open.val {
        drag_x.val = 0.0
        drag_y.val = 0.0
        dragging.val = false
        is_dragging_sig.set(false)
        @ui_protocol.emit_set_transition(
          dialog_card.id(),
          0U,
          @ui_protocol.Transition::Instant,
        )
        @ui_protocol.emit_set_transform(
          dialog_card.id(),
          @ui_protocol.Transform2D::translate_scale(
            dx, dy, closed_scale, closed_scale,
          ),
        )
        @ui_protocol.emit_set_visual(dialog_card.id(), {
          ..@ui_protocol.VisualStyle::empty(),
          opacity: Some((0.0 : Float)),
        })
        @ui_protocol.request_focus(dialog_card.id())
        @ui_dsl.next_frame(fn() {
          if open.peek() {
            @ui_protocol.request_focus(dialog_card.id())
          }
        })
      }
      @ui_protocol.emit_set_transition(backdrop.id(), 0xFFFFU, open_bg_tr)
      @ui_protocol.emit_set_visual(backdrop.id(), {
        ..@ui_protocol.VisualStyle::empty(),
        opacity: Some((1.0 : Float)),
      })
      @ui_protocol.emit_set_transition(dialog_card.id(), 0xFFFFU, open_card_tr)
      @ui_protocol.emit_set_visual(dialog_card.id(), {
        ..@ui_protocol.VisualStyle::empty(),
        opacity: Some((1.0 : Float)),
      })
      @ui_protocol.emit_set_transform(
        dialog_card.id(),
        @ui_protocol.Transform2D::identity(),
      )
      was_open.val = true
    } else {
      dragging.val = false
      is_dragging_sig.set(false)
      @ui_protocol.emit_set_semantics(backdrop.id(), {
        ..@ui_protocol.A11yProps::empty(),
        state_bits: Some(@ui_protocol.A11Y_STATE_HIDDEN),
      })
      @ui_protocol.emit_set_semantics(dialog_card.id(), {
        ..@ui_protocol.A11yProps::empty(),
        state_bits: Some(@ui_protocol.A11Y_STATE_HIDDEN),
      })
      if was_open.val {
        @ui_protocol.emit_set_transition(backdrop.id(), 0xFFFFU, close_bg_tr)
        @ui_protocol.emit_set_visual(backdrop.id(), {
          ..@ui_protocol.VisualStyle::empty(),
          opacity: Some((0.0 : Float)),
        })
        @ui_protocol.emit_set_transition(
          dialog_card.id(),
          0xFFFFU,
          close_card_tr,
        )
        @ui_protocol.emit_set_visual(dialog_card.id(), {
          ..@ui_protocol.VisualStyle::empty(),
          opacity: Some((0.0 : Float)),
        })
        let close_transform = if drag_x.val != (0.0 : Float) ||
          drag_y.val != (0.0 : Float) {
          @ui_protocol.Transform2D::translate_scale(
            drag_x.val,
            drag_y.val + (10.0 : Float),
            0.88,
            0.88,
          )
        } else {
          @ui_protocol.Transform2D::translate_scale(
            saved_dx.val,
            saved_dy.val,
            closed_scale,
            closed_scale,
          )
        }
        @ui_protocol.emit_set_transform(dialog_card.id(), close_transform)
        was_open.val = false
      } else {
        @ui_protocol.emit_set_transition(
          backdrop.id(),
          0U,
          @ui_protocol.Transition::Instant,
        )
        @ui_protocol.emit_set_visual(backdrop.id(), {
          ..@ui_protocol.VisualStyle::empty(),
          opacity: Some((0.0 : Float)),
        })
        @ui_protocol.emit_set_transition(
          dialog_card.id(),
          0U,
          @ui_protocol.Transition::Instant,
        )
        @ui_protocol.emit_set_visual(dialog_card.id(), {
          ..@ui_protocol.VisualStyle::empty(),
          opacity: Some((0.0 : Float)),
        })
        @ui_protocol.emit_set_transform(
          dialog_card.id(),
          @ui_protocol.Transform2D::translate_scale(
            0.0, 0.0, closed_scale, closed_scale,
          ),
        )
      }
    }
  })

  backdrop
}
