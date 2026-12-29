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
/// Tabbed navigation container (`A11yRole::TabList` + `A11yRole::Tab` + reactive panels)
/// supporting pointer selection and `ArrowLeft`/`ArrowRight` keyboard switching.
pub fn tabs(
  active : @ui_reactive.Signal[String],
  items : Array[TabItem],
  test_id~ : String? = None,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let select_idx = fn(idx : Int32) {
    if idx >= 0 && idx < items.length() {
      let id = items[idx].id
      active.set(id)
      on_change(id)
    }
  }
  let tab_buttons : Array[@ui_dsl.Node] = []
  let panels : Array[@ui_dsl.Node] = []
  let n = items.length()
  for idx in 0..<n {
    let item = items[idx]
    let tid = item.id
    let lbl = @ui_dsl.text(
      item.label,
      size=14.0,
      weight=@ui_protocol.FontWeight::Medium,
      color=if active.peek() == tid {
        t0.text_on_accent
      } else {
        t0.text_secondary
      },
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(lbl, fn() {
      let t = @ui_dsl.use_theme()
      let is_sel = active.get() == tid
      {
        font_size: 14.0,
        weight: if is_sel {
          @ui_protocol.FontWeight::SemiBold
        } else {
          @ui_protocol.FontWeight::Medium
        },
        color: if is_sel {
          t.text_on_accent
        } else {
          t.text_secondary
        },
        align: @ui_protocol.TextAlign::Center,
      }
    })
    let tab_tid = match test_id {
      Some(prefix) => Some("\{prefix}-tab-\{tid}")
      None => None
    }
    let tab_btn = @ui_dsl.row(
      padding=@ui_protocol.Edge::symmetric(vertical=7.0, horizontal=14.0),
      align=@ui_protocol.Align::Center,
      justify=@ui_protocol.Justify::Center,
      bg=Some(
        if active.peek() == tid {
          t0.accent_primary
        } else {
          t0.bg_surface_secondary
        },
      ),
      radius=t0.radius_sm,
      animate=@ui_dsl.theme_transition(),
      test_id=tab_tid,
      children=[lbl],
    )
    @ui_dsl.bind_visual_style(tab_btn, fn() {
      let t = @ui_dsl.use_theme()
      let is_sel = active.get() == tid
      {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: Some(
          if is_sel {
            t.accent_primary
          } else {
            t.bg_surface_secondary
          },
        ),
        radius: Some(t.radius_sm),
      }
    })
    let _ = @ui_reactive.use_effect(fn() {
      let is_sel = active.get() == tid
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if is_sel {
        bits = bits | @ui_protocol.A11Y_STATE_SELECTED
      }
      @ui_protocol.emit_set_semantics(tab_btn.id(), {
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
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_ENTER ||
            key_code == @ui_protocol.KEY_SPACE {
            select_idx(idx)
          } else if key_code == @ui_protocol.KEY_RIGHT {
            select_idx((idx + 1) % n)
          } else if key_code == @ui_protocol.KEY_LEFT {
            select_idx((idx + n - 1) % n)
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      tab_btn.id(),
      @ui_protocol.EventKind::Click,
      handler,
    )
    @ui_protocol.emit_bind_event(
      tab_btn.id(),
      @ui_protocol.EventKind::KeyDown,
      handler,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
    tab_buttons.push(tab_btn)
    panels.push(
      @ui_dsl.show(fn() { active.get() == tid }, fn() {
        let panel_box = @ui_dsl.column(width=@ui_protocol.Size::Fill, children=[
          (item.content)(),
        ])
        @ui_dsl.animate_enter(
          panel_box,
          from_opacity=Some((0.0 : Float)),
          from_ty=5.0,
          transition=@ui_protocol.Transition::spring_duration(
            duration_s=0.18,
            bounce=0.0,
          ),
        )
        panel_box
      }),
    )
  }
  let bar = @ui_dsl.row(
    gap=6.0,
    align=@ui_protocol.Align::Center,
    children=tab_buttons,
  )
  @ui_protocol.emit_set_semantics(bar.id(), {
    ..@ui_protocol.A11yProps::empty(),
    role: Some(@ui_protocol.A11yRole::TabList),
  })
  let panel_host = @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::only(top=10.0),
    children=panels,
  )
  @ui_dsl.column(width=@ui_protocol.Size::Fill, test_id~, children=[
    bar, panel_host,
  ])
}

///|
/// Collapsible disclosure section (`accordion`) with reactive `A11Y_STATE_EXPANDED`
/// and full `A11yAction::Expand` / `Collapse` automation support.
pub fn accordion(
  expanded : @ui_reactive.Signal[Bool],
  title~ : String = "Details",
  test_id~ : String? = None,
  children~ : () -> Array[@ui_dsl.Node] = fn() { [] },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let header_text = @ui_dsl.text_dyn(
    fn() {
      let glyph = if expanded.get() { "v" } else { ">" }
      "\{glyph} \{title}"
    },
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
    }
  })
  let header_tid = match test_id {
    Some(tid) => Some("\{tid}-header")
    None => None
  }
  let header = @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::symmetric(vertical=10.0, horizontal=12.0),
    align=@ui_protocol.Align::Center,
    bg=Some(t0.bg_surface_secondary),
    radius=t0.radius_sm,
    animate=@ui_dsl.theme_transition(),
    test_id=header_tid,
    children=[header_text],
  )
  @ui_dsl.bind_visual_style(header, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface_secondary),
      radius: Some(t.radius_sm),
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

  let body = @ui_dsl.show(fn() { expanded.get() }, fn() {
    let body_box = @ui_dsl.column(
      gap=8.0,
      padding=@ui_protocol.Edge::all(12.0),
      width=@ui_protocol.Size::Fill,
      children=children(),
    )
    @ui_dsl.animate_enter(
      body_box,
      from_opacity=Some((0.0 : Float)),
      from_ty=-6.0,
      transition=@ui_protocol.Transition::spring_duration(
        duration_s=0.20,
        bounce=0.05,
      ),
    )
    body_box
  })
  let wrapper = @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    bg=Some(t0.bg_surface),
    radius=t0.radius_md,
    border_width=Some(1.0),
    border_color=Some(t0.border),
    animate=@ui_dsl.theme_transition(),
    test_id~,
    children=[header, body],
  )
  @ui_dsl.bind_visual_style(wrapper, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      radius: Some(t.radius_md),
      border_width: Some(1.0),
      border_color: Some(t.border),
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
  test_id~ : String? = None,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let box_w = if width < (80.0 : Float) { (80.0 : Float) } else { width }
  let open = @ui_reactive.use_signal(false)
  let label_for = fn(val : String) -> String {
    for opt in options {
      if opt.0 == val {
        return opt.1
      }
    }
    placeholder
  }
  let trigger_label = @ui_dsl.text_dyn(
    fn() {
      let cur = label_for(selected.get())
      let arrow = if open.get() { " ^" } else { " v" }
      "\{cur}\{arrow}"
    },
    size=14.0,
    color=t0.text_primary,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(trigger_label, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 14.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: t.text_primary,
      align: @ui_protocol.TextAlign::Left,
    }
  })
  let trigger = @ui_dsl.row(
    width=@ui_protocol.Size::Px(box_w),
    height=@ui_protocol.Size::Px(36.0),
    padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::SpaceBetween,
    bg=Some(t0.bg_surface),
    radius=t0.radius_sm,
    border_width=Some(1.0),
    border_color=Some(t0.border),
    opacity=if disabled { Some((0.5 : Float)) } else { None },
    animate=@ui_dsl.theme_transition(),
    test_id~,
    children=[trigger_label],
  )
  @ui_dsl.bind_visual_style(trigger, fn() {
    let t = @ui_dsl.use_theme()
    let is_open = open.get()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      radius: Some(t.radius_sm),
      border_width: Some(1.0),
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

  let popup = @ui_dsl.show(fn() { open.get() }, fn() {
    let t = @ui_dsl.use_theme_peek()
    let menu_items : Array[@ui_dsl.Node] = []
    for opt in options {
      let (opt_val, opt_label) = opt
      let is_sel = selected.peek() == opt_val
      let item_txt = @ui_dsl.text(
        opt_label,
        size=14.0,
        weight=if is_sel {
          @ui_protocol.FontWeight::SemiBold
        } else {
          @ui_protocol.FontWeight::Regular
        },
        color=if is_sel { t.text_on_accent } else { t.text_primary },
      )
      let opt_tid = match test_id {
        Some(prefix) => Some("\{prefix}-option-\{opt_val}")
        None => None
      }
      let item_node = @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0),
        align=@ui_protocol.Align::Center,
        bg=if is_sel { Some(t.accent_primary) } else { None },
        radius=4.0,
        test_id=opt_tid,
        children=[item_txt],
      )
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
    let menu = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      top=Some(40.0),
      left=Some(0.0),
      z_index=200,
      width=@ui_protocol.Size::Px(box_w),
      padding=@ui_protocol.Edge::all(4.0),
      gap=2.0,
      bg=Some(t.bg_surface_elevated),
      radius=t.radius_md,
      border_width=Some(1.0),
      border_color=Some(t.border),
      shadow=Some(
        @ui_protocol.BoxShadow::new(
          offset_y=8.0,
          blur=20.0,
          color=@ui_protocol.Color::rgba(15, 23, 42, 0.22),
        ),
      ),
      test_id=menu_tid,
      children=menu_items,
    )
    @ui_protocol.emit_set_semantics(menu.id(), {
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Menu),
      label: Some(placeholder),
    })
    @ui_dsl.animate_enter(
      menu,
      from_opacity=Some((0.0 : Float)),
      from_ty=-8.0,
      transition=@ui_protocol.Transition::spring_duration(
        duration_s=0.18,
        bounce=0.08,
      ),
    )
    menu
  })

  @ui_dsl.column(width=@ui_protocol.Size::Px(box_w), children=[trigger, popup])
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
/// traps pointer clicks while open, and dismisses via backdrop click, close button, or `Escape`.
pub fn modal(
  open : @ui_reactive.Signal[Bool],
  title~ : String = "Dialog",
  width~ : Float = 420.0,
  animation~ : ModalAnimation = ModalAnimation::FromCursor,
  close_on_backdrop~ : Bool = true,
  test_id~ : String? = None,
  on_close~ : () -> Unit = fn() {  },
  children~ : () -> Array[@ui_dsl.Node] = fn() { [] },
) -> @ui_dsl.Node {
  let close_now = fn() {
    open.set(false)
    on_close()
  }
  let t0 = @ui_dsl.use_theme_peek()
  let close_tid = match test_id {
    Some(tid) => Some("\{tid}-close")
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
    }
  })
  let header_row = @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::SpaceBetween,
    children=[
      title_txt,
      button(
        "Close",
        variant=ButtonVariant::Ghost,
        test_id=close_tid,
        on_click=close_now,
      ),
    ],
  )
  let dialog_children : Array[@ui_dsl.Node] = [header_row, divider()]
  for ch in children() {
    dialog_children.push(ch)
  }
  let dialog_card = @ui_dsl.column(
    width=@ui_protocol.Size::Px(width),
    padding=@ui_protocol.Edge::all(20.0),
    gap=14.0,
    bg=Some(t0.bg_surface_elevated),
    radius=t0.radius_lg,
    opacity=Some((0.0 : Float)),
    border_width=Some(1.0),
    border_color=Some(t0.border),
    shadow=Some(
      @ui_protocol.BoxShadow::new(
        offset_y=12.0,
        blur=28.0,
        color=@ui_protocol.Color::rgba(15, 23, 42, 0.32),
      ),
    ),
    test_id~,
    children=dialog_children,
  )
  @ui_dsl.bind_visual_style(dialog_card, fn() {
    let t = @ui_dsl.use_theme()
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface_elevated),
      radius: Some(t.radius_lg),
      border_width: Some(1.0),
      border_color: Some(t.border),
      shadow: Some(
        @ui_protocol.BoxShadow::new(
          offset_y=12.0,
          blur=28.0,
          color=@ui_protocol.Color::rgba(15, 23, 42, 0.32),
        ),
      ),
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
    top=Some(0.0),
    right=Some(0.0),
    bottom=Some(0.0),
    left=Some(0.0),
    z_index=500,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    bg=Some(t0.bg_backdrop),
    opacity=Some((0.0 : Float)),
    test_id=backdrop_tid,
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

  // Bidirectional open / reverse-close 120Hz animation controller.
  let was_open : Ref[Bool] = Ref(false)
  let saved_dx : Ref[Float] = Ref(0.0)
  let saved_dy : Ref[Float] = Ref(0.0)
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
      if !was_open.val {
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
      @ui_protocol.emit_set_semantics(backdrop.id(), {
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
        @ui_protocol.emit_set_transform(
          dialog_card.id(),
          @ui_protocol.Transform2D::translate_scale(
            saved_dx.val,
            saved_dy.val,
            closed_scale,
            closed_scale,
          ),
        )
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
