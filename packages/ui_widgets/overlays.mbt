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
/// Visual presentation style for `tabs` (aligned with Naive UI `NTabs` `type`).
#derive(Eq, Debug)
pub(all) enum TabsVariant {
  Line
  Bar
  Card
  Segment
}

///|
/// Tab bar placement relative to the tab panel content.
#derive(Eq, Debug)
pub(all) enum TabsPlacement {
  Top
  Bottom
  Left
  Right
}

///|
/// Tab activation trigger mode (`Click` or `Hover`, matching Naive UI `n-tabs` `trigger`).
#derive(Eq, Debug)
pub(all) enum TabsTrigger {
  Click
  Hover
}

///|
/// Tabbed navigation container (`A11yRole::TabList` + `A11yRole::Tab` + directional sliding panels)
/// supporting pointer selection, hover feedback, `Line`/`Bar`/`Card`/`Segment` variants,
/// `Top`/`Bottom`/`Left`/`Right` placements, `size`, `trigger` (`Click`/`Hover`), custom `bar_width`,
/// `before_leave` guard hook, per-tab `disabled_ids`, `closable`/`addable` tabs,
/// `prefix`/`suffix` slots, `show_pane`, `justify_content`, keyboard switching,
/// and 120Hz sliding underline + directional panel transitions.
pub fn tabs(
  active : @ui_reactive.Signal[String],
  items : Array[TabItem],
  variant~ : TabsVariant = TabsVariant::Line,
  placement~ : TabsPlacement = TabsPlacement::Top,
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  trigger~ : TabsTrigger = TabsTrigger::Click,
  bar_width? : Float,
  before_leave? : (String, String) -> Bool,
  justify_content? : @ui_protocol.Justify,
  show_pane~ : Bool = true,
  disabled_ids~ : Array[String] = [],
  closable~ : Bool = false,
  addable~ : Bool = false,
  on_close? : (String) -> Unit,
  on_add? : () -> Unit,
  prefix? : () -> @ui_dsl.Node,
  suffix? : () -> @ui_dsl.Node,
  animated~ : Bool = true,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let n = items.length()
  let is_vertical = placement == TabsPlacement::Left ||
    placement == TabsPlacement::Right
  let (tab_font, pad_v_base, pad_h_card) : (Float, Float, Float) = match size {
    Tiny | Small => (12.5, 6.0, 10.0)
    Medium => (14.0, 9.0, 12.0)
    Large => (15.5, 11.0, 16.0)
  }
  let is_tab_disabled = fn(id : String) -> Bool { disabled_ids.contains(id) }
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
      if !is_tab_disabled(id) && id != active.peek() {
        if before_leave is Some(guard_fn) {
          if !guard_fn(id, active.peek()) {
            return
          }
        }
        active.set(id)
        on_change(id)
      }
    }
  }
  let transparent = @ui_protocol.Color::rgba(0, 0, 0, 0.0)
  let use_sliding_ink = variant == TabsVariant::Line ||
    variant == TabsVariant::Bar
  let tab_nodes : Array[@ui_dsl.Node] = Array(capacity=n)
  let tab_rects : Array[@ui_reactive.ReadonlySignal[@ui_dsl.NodeRect]] = Array(
    capacity=n,
  )
  for idx in 0..<n {
    let item = items[idx]
    let tid = item.id
    let tab_dis = is_tab_disabled(tid)
    let is_selected = fn() { active.get() == tid }
    let hovered = @ui_reactive.use_signal(false)
    let focused = @ui_reactive.use_signal(false)
    let init_sel = active.peek() == tid
    let lbl = @ui_dsl.text(
      item.label,
      size=tab_font,
      weight=if init_sel {
        @ui_protocol.FontWeight::Medium
      } else {
        @ui_protocol.FontWeight::Regular
      },
      color=if tab_dis {
        t0.text_muted
      } else if init_sel {
        t0.accent_primary
      } else {
        t0.text_secondary
      },
      align=@ui_protocol.TextAlign::Center,
      animate=@ui_dsl.theme_transition(),
    )
    @ui_dsl.bind_text_style(lbl, fn() {
      let t = @ui_dsl.use_theme()
      let sel = is_selected()
      let hov = hovered.get()
      {
        font_size: tab_font,
        weight: if sel {
          @ui_protocol.FontWeight::Medium
        } else {
          @ui_protocol.FontWeight::Regular
        },
        color: if tab_dis {
          t.text_muted
        } else if sel {
          match variant {
            Line | Bar => t.accent_primary
            Card | Segment => t.accent_primary
          }
        } else if hov {
          t.accent_primary
        } else {
          t.text_secondary
        },
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let label_children : Array[@ui_dsl.Node] = [lbl]
    if closable && !tab_dis {
      let close_txt = @ui_dsl.text(
        "×",
        size=13.0,
        weight=@ui_protocol.FontWeight::Medium,
        color=t0.text_muted,
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(close_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 13.0,
          weight: @ui_protocol.FontWeight::Medium,
          color: t.text_muted,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let close_btn = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(16.0),
          @ui_dsl.h(16.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        ]),
        test_id?=test_id.map(fn(p) { "\{p}-close-\{tid}" }),
        children=[close_txt],
      )
      let _ = @ui_base.headless_button(close_btn, "Close \{item.label}", on_press=fn() {
        if on_close is Some(cb) {
          cb(tid)
        }
      })
      label_children.push(close_btn)
    }
    let pad_h : Float = match variant {
      Card | Segment => pad_h_card
      Line | Bar => 2.0
    }
    let pad_v : Float = match variant {
      Segment => pad_v_base - (3.0 : Float)
      Card => pad_v_base - (2.0 : Float)
      Line | Bar => pad_v_base
    }
    let label_box = @ui_dsl.row(
      gap=6.0,
      padding=@ui_protocol.Edge::symmetric(vertical=pad_v, horizontal=pad_h),
      align=@ui_protocol.Align::Center,
      justify=@ui_protocol.Justify::Center,
      children=label_children,
    )
    let tab_tid = match test_id {
      Some(prefix_tid) => Some("\{prefix_tid}-tab-\{tid}")
      None => None
    }
    let tab_cursor = if tab_dis {
      @ui_protocol.CursorIcon::NotAllowed
    } else {
      @ui_protocol.CursorIcon::Pointer
    }
    let tab_node = match variant {
      Line | Bar =>
        if is_vertical {
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.cursor(tab_cursor),
              @ui_dsl.radius(t0.radius_sm),
            ]),
            align=@ui_protocol.Align::Stretch,
            opacity?=if tab_dis { Some((0.45 : Float)) } else { None },
            test_id?=tab_tid,
            children=[label_box],
          )
        } else {
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.cursor(tab_cursor),
              @ui_dsl.radius(t0.radius_sm),
            ]),
            align=@ui_protocol.Align::Stretch,
            opacity?=if tab_dis { Some((0.45 : Float)) } else { None },
            test_id?=tab_tid,
            children=[label_box],
          )
        }
      Card | Segment =>
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.cursor(tab_cursor),
            @ui_dsl.radius(t0.radius_sm),
            @ui_dsl.animate(@ui_dsl.motion_color_transition()),
          ]),
          flex_grow=if variant == TabsVariant::Segment {
            (1.0 : Float)
          } else {
            (0.0 : Float)
          },
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::Center,
          opacity?=if tab_dis { Some((0.45 : Float)) } else { None },
          test_id?=tab_tid,
          children=[label_box],
        )
    }
    if use_sliding_ink {
      tab_rects.push(@ui_dsl.use_node_rect(tab_node))
    }
    @ui_dsl.bind_visual_style(tab_node, fn() {
      let t = @ui_dsl.use_theme()
      let sel = is_selected()
      let _ = focused.get()
      let (bg_c, bw_c, bc_c) = match variant {
        Line | Bar => (None, None, None)
        Card =>
          if sel {
            (Some(t.bg_surface), Some((1.0 : Float)), Some(t.border))
          } else {
            (
              Some(t.bg_surface_secondary),
              Some((1.0 : Float)),
              Some(t.border_subtle),
            )
          }
        Segment =>
          if sel {
            (Some(t.bg_surface), Some((1.0 : Float)), Some(t.border_subtle))
          } else {
            (Some(transparent), Some((0.0 : Float)), Some(transparent))
          }
      }
      {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: bg_c,
        border_width: bw_c,
        border_color: bc_c,
        radius: Some(t.radius_sm),
        cursor: Some(tab_cursor),
      }
    })
    let _ = @ui_reactive.use_effect(fn() {
      let sel = is_selected()
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if tab_dis {
        bits = bits | @ui_protocol.A11Y_STATE_DISABLED
      }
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
    if !tab_dis {
      let nav_orient = if is_vertical {
        @ui_base.NavOrientation::Vertical
      } else {
        @ui_base.NavOrientation::Horizontal
      }
      let is_tab_idx_dis = fn(i : Int32) -> Bool {
        i < 0 || i >= n || is_tab_disabled(items[i].id)
      }
      let handler = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => select_idx(idx)
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerEnter,
            ..
          ) => {
            hovered.set(true)
            if trigger == TabsTrigger::Hover {
              select_idx(idx)
            }
          }
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerLeave,
            ..
          ) => hovered.set(false)
          @ui_protocol.EventFrame::Focus(focused=is_foc) => focused.set(is_foc)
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
                orientation=nav_orient,
                wrap=true,
              ) {
              @ui_base.RovingKeyAction::MoveTo(next) =>
                if is_tab_idx_dis(next) {
                  let delta = if key_code == @ui_protocol.KEY_LEFT ||
                    key_code == @ui_protocol.KEY_UP {
                    -1
                  } else {
                    1
                  }
                  select_idx(
                    @ui_base.roving_next_enabled(idx, n, delta, is_tab_idx_dis),
                  )
                } else {
                  select_idx(next)
                }
              @ui_base.RovingKeyAction::Activate(next) => select_idx(next)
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
      @ui_protocol.emit_bind_event(
        tab_node.id(),
        @ui_protocol.EventKind::FocusChange,
        handler,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
    }
    tab_nodes.push(tab_node)
  }
  if addable {
    let add_txt = @ui_dsl.text(
      "+",
      size=15.0,
      weight=@ui_protocol.FontWeight::SemiBold,
      color=t0.text_secondary,
      align=@ui_protocol.TextAlign::Center,
    )
    @ui_dsl.bind_text_style(add_txt, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 15.0,
        weight: @ui_protocol.FontWeight::SemiBold,
        color: t.text_secondary,
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let add_btn = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(28.0),
        @ui_dsl.h(28.0),
        @ui_dsl.radius(t0.radius_sm),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        @ui_dsl.border_dyn(fn() {
          ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
        }),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      ]),
      test_id?=test_id.map(fn(p) { "\{p}-add" }),
      children=[add_txt],
    )
    let _ = @ui_base.headless_button(add_btn, "Add tab", on_press=fn() {
      if on_add is Some(cb) {
        cb()
      }
    })
    tab_nodes.push(add_btn)
  }
  let tab_gap : Float = match variant {
    Line | Bar => 24.0
    Card => 4.0
    Segment => 4.0
  }
  let bar_items : Array[@ui_dsl.Node] = []
  if prefix is Some(pf) {
    bar_items.push(pf())
  }
  let strip_children = tab_nodes.copy()
  let strip_rect_ref : Ref[@ui_reactive.ReadonlySignal[@ui_dsl.NodeRect]?] = Ref(
    None,
  )
  if use_sliding_ink && n > 0 {
    let ink_tr = if animated {
      @ui_protocol.Transition::Tween(
        duration_ms=220.0,
        easing=@ui_protocol.Easing::CubicBezier(0.4, 0.0, 0.2, 1.0),
      )
    } else {
      @ui_protocol.Transition::Instant
    }
    let ink_bar = @ui_dsl.row(
      position=@ui_protocol.PositionMode::Absolute,
      left?=if is_vertical {
        if placement == TabsPlacement::Right {
          Some((0.0 : Float))
        } else {
          None
        }
      } else {
        Some((0.0 : Float))
      },
      right?=if is_vertical && placement == TabsPlacement::Left {
        Some((0.0 : Float))
      } else {
        None
      },
      top?=if is_vertical {
        Some((0.0 : Float))
      } else if placement == TabsPlacement::Bottom {
        Some((0.0 : Float))
      } else {
        None
      },
      bottom?=if !is_vertical && placement == TabsPlacement::Top {
        Some((0.0 : Float))
      } else {
        None
      },
      width=@ui_protocol.Size::Px(if is_vertical { 2.0 } else { 24.0 }),
      height=@ui_protocol.Size::Px(if is_vertical { 24.0 } else { 2.0 }),
      z_index=2,
      bg=t0.accent_primary,
      radius=1.0,
      style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
      animate=ink_tr,
      test_id?=test_id.map(fn(p) { "\{p}-ink-bar" }),
    )
    @ui_dsl.bind_visual_style(ink_bar, fn() {
      let t = @ui_dsl.use_theme()
      {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: Some(t.accent_primary),
        radius: Some((1.0 : Float)),
      }
    })
    let ink_metrics = fn() -> (Float, Float) {
      let cur_idx = index_of_tab(active.get())
      let safe_idx = if cur_idx >= 0 && cur_idx < tab_rects.length() {
        cur_idx
      } else {
        0
      }
      let tr = tab_rects[safe_idx].get()
      let sr = match strip_rect_ref.val {
        Some(s) => s.get()
        None => { x: 0.0, y: 0.0, width: 0.0, height: 0.0, }
      }
      if is_vertical {
        let raw_h = if tr.height > (0.5 : Float) {
          tr.height
        } else {
          (24.0 : Float)
        }
        let span = match bar_width {
          Some(bw) if bw > (1.0 : Float) && bw < raw_h => bw
          _ => raw_h
        }
        let rel_y = if tr.height > (0.5 : Float) {
          tr.y - sr.y + (raw_h - span) * (0.5 : Float)
        } else {
          (0.0 : Float)
        }
        (rel_y, span)
      } else {
        let raw_w = if tr.width > (0.5 : Float) {
          tr.width
        } else {
          (24.0 : Float)
        }
        let span = match bar_width {
          Some(bw) if bw > (1.0 : Float) && bw < raw_w => bw
          _ => raw_w
        }
        let rel_x = if tr.width > (0.5 : Float) {
          tr.x - sr.x + (raw_w - span) * (0.5 : Float)
        } else {
          (0.0 : Float)
        }
        (rel_x, span)
      }
    }
    @ui_dsl.bind_layout_style(ink_bar, fn() {
      let (_, span) = ink_metrics()
      if is_vertical {
        {
          ..@ui_protocol.LayoutStyle::empty(),
          height: Some(@ui_protocol.Size::Px(span)),
        }
      } else {
        {
          ..@ui_protocol.LayoutStyle::empty(),
          width: Some(@ui_protocol.Size::Px(span)),
        }
      }
    })
    @ui_dsl.bind_transform(ink_bar, fn() {
      let (pos, _) = ink_metrics()
      if is_vertical {
        @ui_protocol.Transform2D::translate(0.0, pos)
      } else {
        @ui_protocol.Transform2D::translate(pos, 0.0)
      }
    })
    strip_children.push(ink_bar)
  }
  let tab_strip = if is_vertical {
    @ui_dsl.column(
      position=@ui_protocol.PositionMode::Relative,
      gap=8.0,
      align=@ui_protocol.Align::Stretch,
      children=strip_children,
    )
  } else if variant == TabsVariant::Segment {
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.pad(3.0),
        @ui_dsl.gap(tab_gap),
        @ui_dsl.radius(t0.radius_md),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      ]),
      flex_grow=1.0,
      children=tab_nodes,
    )
  } else {
    @ui_dsl.row(
      position=@ui_protocol.PositionMode::Relative,
      flex_grow=1.0,
      gap=tab_gap,
      align=@ui_protocol.Align::End,
      justify=justify_content.unwrap_or(@ui_protocol.Justify::Start),
      children=strip_children,
    )
  }
  if use_sliding_ink {
    strip_rect_ref.val = Some(@ui_dsl.use_node_rect(tab_strip))
  }
  bar_items.push(tab_strip)
  if suffix is Some(sf) {
    bar_items.push(sf())
  }
  let tab_bar_core = if is_vertical {
    @ui_dsl.column(gap=8.0, children=bar_items)
  } else {
    @ui_dsl.row(
      width=@ui_protocol.Size::Fill,
      gap=12.0,
      align=@ui_protocol.Align::Center,
      children=bar_items,
    )
  }
  let hairline = @ui_dsl.row(
    width=if is_vertical {
      @ui_protocol.Size::Px(1.0)
    } else {
      @ui_protocol.Size::Fill
    },
    height=if is_vertical {
      @ui_protocol.Size::Fill
    } else {
      @ui_protocol.Size::Px(1.0)
    },
    bg=t0.border_subtle,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_visual_style(hairline, fn() {
    let t = @ui_dsl.use_theme()
    { ..@ui_protocol.VisualStyle::empty(), bg_color: Some(t.border_subtle), }
  })
  let show_hairline = variant == TabsVariant::Line ||
    variant == TabsVariant::Card
  let tablist = if is_vertical {
    let children_v : Array[@ui_dsl.Node] = if show_hairline {
      if placement == TabsPlacement::Right {
        [hairline, tab_bar_core]
      } else {
        [tab_bar_core, hairline]
      }
    } else {
      [tab_bar_core]
    }
    @ui_dsl.row(align=@ui_protocol.Align::Stretch, children=children_v)
  } else {
    let children_h : Array[@ui_dsl.Node] = if show_hairline {
      if placement == TabsPlacement::Bottom {
        [hairline, tab_bar_core]
      } else {
        [tab_bar_core, hairline]
      }
    } else {
      [tab_bar_core]
    }
    @ui_dsl.column(width=@ui_protocol.Size::Fill, children=children_h)
  }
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
    flex_grow=if is_vertical { (1.0 : Float) } else { (0.0 : Float) },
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
      Some(prefix_tid) => Some("\{prefix_tid}-panel-\{tid}")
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
            padding=if is_vertical {
              @ui_protocol.Edge::only(left=12.0, right=12.0)
            } else {
              @ui_protocol.Edge::only(top=10.0)
            },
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

  if !show_pane {
    return @ui_dsl.column(width=@ui_protocol.Size::Fill, test_id?, children=[
      tablist,
    ])
  }

  match placement {
    Top =>
      @ui_dsl.column(width=@ui_protocol.Size::Fill, test_id?, children=[
        tablist, panel_host,
      ])
    Bottom =>
      @ui_dsl.column(width=@ui_protocol.Size::Fill, test_id?, children=[
        panel_host, tablist,
      ])
    Left =>
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Start,
        test_id?,
        children=[tablist, panel_host],
      )
    Right =>
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Start,
        test_id?,
        children=[panel_host, tablist],
      )
  }
}

///|
/// Controlled dropdown selector (`A11yRole::ComboBox`) with viewport-clamped scrollable
/// popup menu (`Menu` / `MenuItem`), unified `ControlSize`/`InputStatus` (inheriting
/// `FormControlContext`), optional `clearable`, `filterable`, `disabled_values`, `groups`
/// (`OptGroup`), custom `render_option`, keyboard `ArrowUp`/`ArrowDown`/`Enter`/`Escape`,
/// and reactive `A11Y_STATE_EXPANDED`.
pub fn select(
  selected : @ui_reactive.Signal[String],
  options : Array[(String, String)],
  placeholder~ : String = "Select...",
  width~ : Float = 220.0,
  size? : @ui_dsl.ControlSize,
  status? : InputStatus,
  clearable~ : Bool = false,
  filterable~ : Bool = false,
  disabled_values~ : Array[String] = [],
  groups~ : Array[(String, Array[(String, String)])] = [],
  render_option? : (String, String) -> @ui_dsl.Node,
  disabled~ : Bool = false,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let (eff_size, eff_status, eff_disabled) = resolve_form_control(
    size, status, disabled,
  )
  let t0 = @ui_dsl.use_theme_peek()
  let box_w = if width < (80.0 : Float) { (80.0 : Float) } else { width }
  let box_h = eff_size.height(t0)
  let font_sz = eff_size.font_size(t0)
  let rad = eff_size.radius(t0)
  let open = @ui_reactive.use_signal(false)
  let filter_query = @ui_reactive.use_signal("")
  let highlight_idx = @ui_reactive.use_signal(-1)

  let all_flat : Array[(String, String)] = []
  for opt in options {
    all_flat.push(opt)
  }
  for grp in groups {
    for opt in grp.1 {
      all_flat.push(opt)
    }
  }
  let filtered_memo = @ui_reactive.use_memo(fn() {
    if !filterable {
      return all_flat
    }
    let q = fw_to_lower_ascii(filter_query.get().trim().to_owned())
    if q.is_empty() {
      all_flat
    } else {
      let out : Array[(String, String)] = []
      for opt in all_flat {
        if fw_to_lower_ascii(opt.1).contains(q) ||
          fw_to_lower_ascii(opt.0).contains(q) {
          out.push(opt)
        }
      }
      out
    }
  })
  let is_opt_disabled = fn(val : String) -> Bool {
    disabled_values.contains(val)
  }
  let find_label = fn(val : String) -> String? {
    for opt in all_flat {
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
  let close_menu = fn() {
    open.set(false)
    filter_query.set("")
    highlight_idx.set(-1)
  }
  let init_matched = find_label(selected.peek()) is Some(_)
  let trigger_label = @ui_dsl.text_dyn(
    fn() { label_for(selected.get()) },
    size=font_sz,
    color=if init_matched { t0.text_primary } else { t0.text_muted },
    overflow=@ui_protocol.TextOverflow::Ellipsis,
    animate=@ui_dsl.theme_transition(),
  )
  @ui_dsl.bind_text_style(trigger_label, fn() {
    let t = @ui_dsl.use_theme()
    let matched = find_label(selected.get()) is Some(_)
    {
      font_size: font_sz,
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
  let clear_btn = @ui_dsl.show(
    fn() { clearable && !eff_disabled && !selected.get().is_empty() },
    fn() {
      let x_txt = @ui_dsl.text(
        "×",
        size=13.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_dsl.use_theme_peek().text_muted,
        align=@ui_protocol.TextAlign::Center,
      )
      @ui_dsl.bind_text_style(x_txt, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 13.0,
          weight: @ui_protocol.FontWeight::SemiBold,
          color: t.text_muted,
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let cbtn = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(18.0),
          @ui_dsl.h(18.0),
          @ui_dsl.radius(999.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        ]),
        test_id?=test_id.map(fn(p) { "\{p}-clear" }),
        children=[x_txt],
      )
      @ui_base.headless_button(cbtn, "Clear selection", on_press=fn() {
        selected.set("")
        on_change("")
        close_menu()
      })
    },
  )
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
  let select_focused = @ui_reactive.use_signal(false)
  let trigger = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.cursor(
        if eff_disabled {
          @ui_protocol.CursorIcon::NotAllowed
        } else {
          @ui_protocol.CursorIcon::Pointer
        },
      ),
    ]),
    width=@ui_protocol.Size::Px(box_w),
    height=@ui_protocol.Size::Px(box_h),
    gap=8.0,
    padding=@ui_protocol.Edge::symmetric(vertical=0.0, horizontal=12.0),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::SpaceBetween,
    bg=t0.bg_surface,
    radius=rad,
    border_width=1.0,
    border_color=t0.border,
    opacity?=if eff_disabled { Some((0.5 : Float)) } else { None },
    animate=@ui_protocol.Transition::snappy(),
    test_id?,
    children=[
      @ui_dsl.row(flex_grow=1.0, min_width=@ui_protocol.Size::Px(0.0), children=[
        trigger_label,
      ]),
      @ui_dsl.row(gap=4.0, align=@ui_protocol.Align::Center, children=[
        clear_btn, chevron,
      ]),
    ],
  )
  @ui_dsl.bind_visual_style(trigger, fn() {
    let t = @ui_dsl.use_theme()
    let is_open = open.get()
    let is_foc = !eff_disabled && (is_open || select_focused.get())
    let st = eff_status()
    let (bc, ring_c) = match st {
      Error => (t.danger, t.danger)
      Warning => (t.warning, t.warning)
      Default =>
        (if is_foc { t.border_focus } else { t.border }, t.border_focus)
    }
    {
      ..@ui_protocol.VisualStyle::empty(),
      bg_color: Some(t.bg_surface),
      radius: Some(rad),
      border_width: Some(if is_foc { (1.5 : Float) } else { (1.0 : Float) }),
      border_color: Some(bc),
      shadow: Some(t.focus_ring_shadow(is_foc, color=ring_c)),
      opacity: if eff_disabled {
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
    if eff_disabled {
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
  if !eff_disabled {
    let move_highlight = fn(delta : Int32) {
      let opts = filtered_memo.peek()
      let total = opts.length()
      if total <= 0 {
        return
      }
      let cur = highlight_idx.peek()
      let mut next = if cur < 0 {
        if delta > 0 {
          0
        } else {
          total - 1
        }
      } else {
        (cur + delta + total) % total
      }
      for _ in 0..<total {
        if !is_opt_disabled(opts[next].0) {
          highlight_idx.set(next)
          return
        }
        next = (next + delta + total) % total
      }
    }
    let handler = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
          if open.peek() {
            close_menu()
          } else {
            open.set(true)
          }
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) =>
          if key_code == @ui_protocol.KEY_DOWN {
            if !open.peek() {
              open.set(true)
            }
            move_highlight(1)
          } else if key_code == @ui_protocol.KEY_UP {
            if !open.peek() {
              open.set(true)
            }
            move_highlight(-1)
          } else if key_code == @ui_protocol.KEY_ENTER {
            if open.peek() {
              let opts = filtered_memo.peek()
              let hi = highlight_idx.peek()
              if hi >= 0 && hi < opts.length() {
                let (v, _) = opts[hi]
                if !is_opt_disabled(v) {
                  selected.set(v)
                  on_change(v)
                  close_menu()
                }
              } else {
                close_menu()
              }
            } else {
              open.set(true)
            }
          } else if key_code == @ui_protocol.KEY_SPACE {
            if open.peek() {
              close_menu()
            } else {
              open.set(true)
            }
          } else if key_code == @ui_protocol.KEY_ESCAPE {
            close_menu()
          }
        @ui_protocol.EventFrame::Focus(focused=is_foc) =>
          select_focused.set(is_foc)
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
    @ui_protocol.emit_bind_event(
      trigger.id(),
      @ui_protocol.EventKind::FocusChange,
      handler,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
  }

  let trig_rect = @ui_dsl.use_node_rect(trigger)
  let backdrop_tid = match test_id {
    Some(prefix_tid) => Some("\{prefix_tid}-backdrop")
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
          close_menu()
        @ui_protocol.EventFrame::Key(
          kind=@ui_protocol.EventKind::KeyDown,
          key_code~,
          ..
        ) if key_code == @ui_protocol.KEY_ESCAPE => close_menu()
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
      let make_option_row = fn(
        opt_val : String,
        opt_label : String,
        flat_idx : Int32,
      ) -> @ui_dsl.Node {
        let opt_dis = is_opt_disabled(opt_val)
        let is_sel = fn() { selected.get() == opt_val }
        let init_sel = selected.peek() == opt_val
        let row_hov = @ui_reactive.use_signal(false)
        let content_node = match render_option {
          Some(render_fn) => render_fn(opt_val, opt_label)
          None => {
            let item_txt = @ui_dsl.text(
              opt_label,
              size=font_sz,
              weight=if init_sel {
                @ui_protocol.FontWeight::Medium
              } else {
                @ui_protocol.FontWeight::Regular
              },
              color=if opt_dis {
                t.text_muted
              } else if init_sel {
                t.accent_primary
              } else {
                t.text_primary
              },
              animate=@ui_dsl.theme_transition(),
            )
            @ui_dsl.bind_text_style(item_txt, fn() {
              let theme = @ui_dsl.use_theme()
              let sel = is_sel()
              {
                font_size: font_sz,
                weight: if sel {
                  @ui_protocol.FontWeight::Medium
                } else {
                  @ui_protocol.FontWeight::Regular
                },
                color: if opt_dis {
                  theme.text_muted
                } else if sel {
                  theme.accent_primary
                } else {
                  theme.text_primary
                },
                align: @ui_protocol.TextAlign::Left,
                monospace: false,
              }
            })
            item_txt
          }
        }
        let check_mark = @ui_dsl.text_dyn(
          fn() { if is_sel() { "✓" } else { "" } },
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
        let item_children : Array[@ui_dsl.Node] = [content_node, check_mark]
        let opt_tid = match test_id {
          Some(prefix_tid) => Some("\{prefix_tid}-option-\{opt_val}")
          None => None
        }
        let item_node = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.cursor(
              if opt_dis {
                @ui_protocol.CursorIcon::NotAllowed
              } else {
                @ui_protocol.CursorIcon::Pointer
              },
            ),
          ]),
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          padding=@ui_protocol.Edge::symmetric(vertical=7.0, horizontal=10.0),
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          bg?=if init_sel { Some(tint_for(t)) } else { None },
          radius=t.radius_sm,
          opacity?=if opt_dis { Some((0.5 : Float)) } else { None },
          animate=@ui_dsl.theme_transition(),
          test_id?=opt_tid,
          children=item_children,
        )
        @ui_dsl.bind_visual_style(item_node, fn() {
          let theme = @ui_dsl.use_theme()
          let sel = is_sel()
          let is_hi = !opt_dis &&
            (highlight_idx.get() == flat_idx || row_hov.get())
          let bg_c = if sel {
            Some(tint_for(theme))
          } else if is_hi {
            Some(theme.bg_surface_secondary)
          } else {
            None
          }
          {
            ..@ui_protocol.VisualStyle::empty(),
            bg_color: bg_c,
            radius: Some(theme.radius_sm),
          }
        })
        let _ = @ui_reactive.use_effect(fn() {
          let mut opt_bits = @ui_protocol.A11Y_STATE_FOCUSABLE
          if opt_dis {
            opt_bits = opt_bits | @ui_protocol.A11Y_STATE_DISABLED
          }
          if is_sel() {
            opt_bits = opt_bits | @ui_protocol.A11Y_STATE_SELECTED
          }
          @ui_protocol.emit_set_semantics(item_node.id(), {
            role: Some(@ui_protocol.A11yRole::MenuItem),
            label: Some(opt_label),
            value: Some(opt_val),
            description: None,
            state_bits: Some(opt_bits),
          })
        })
        if !opt_dis {
          let item_handler = @ui_protocol.register_handler(fn(evt) {
            match evt {
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::PointerEnter,
                ..
              ) => {
                row_hov.set(true)
                highlight_idx.set(flat_idx)
              }
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::PointerLeave,
                ..
              ) => row_hov.set(false)
              @ui_protocol.EventFrame::Pointer(
                kind=@ui_protocol.EventKind::Click,
                ..
              ) => {
                selected.set(opt_val)
                close_menu()
                on_change(opt_val)
              }
              _ => ()
            }
          })
          @ui_protocol.emit_bind_event(
            item_node.id(),
            @ui_protocol.EventKind::PointerEnter,
            item_handler,
          )
          @ui_protocol.emit_bind_event(
            item_node.id(),
            @ui_protocol.EventKind::PointerLeave,
            item_handler,
          )
          @ui_protocol.emit_bind_event(
            item_node.id(),
            @ui_protocol.EventKind::Click,
            item_handler,
          )
          @ui_reactive.on_cleanup(fn() {
            @ui_protocol.unregister_handler(item_handler)
          })
        }
        item_node
      }
      let menu_children : Array[@ui_dsl.Node] = []
      if filterable {
        menu_children.push(
          text_input(
            filter_query,
            placeholder="Filter...",
            size=InputSize::Small,
            width=@ui_protocol.Size::Fill,
            test_id?=test_id.map(fn(p) { "\{p}-search" }),
          ),
        )
      }
      if filterable {
        let filtered_indexed = @ui_reactive.use_memo(fn() {
          let arr = filtered_memo.get()
          let out : Array[(Int32, String, String)] = Array(
            capacity=arr.length(),
          )
          for i in 0..<arr.length() {
            out.push((i, arr[i].0, arr[i].1))
          }
          out
        })
        let filtered_node = @ui_dsl.for_each(
          fn() { filtered_indexed.get() },
          key=fn(entry) { entry.1 },
          fn(entry) { make_option_row(entry.1, entry.2, entry.0) },
          gap=2.0,
        )
        let empty_notice = @ui_dsl.show(
          fn() { filtered_memo.get().is_empty() },
          fn() {
            let em = @ui_dsl.text(
              "No matching options",
              size=12.5,
              color=@ui_dsl.use_theme_peek().text_muted,
            )
            @ui_dsl.bind_text_style(em, fn() {
              let th = @ui_dsl.use_theme()
              {
                font_size: 12.5,
                weight: @ui_protocol.FontWeight::Regular,
                color: th.text_muted,
                align: @ui_protocol.TextAlign::Center,
                monospace: false,
              }
            })
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              padding=@ui_protocol.Edge::symmetric(
                vertical=10.0,
                horizontal=8.0,
              ),
              justify=@ui_protocol.Justify::Center,
              children=[em],
            )
          },
        )
        menu_children.push(
          @ui_dsl.scroll_container(
            style=@ui_dsl.Style::of([
              @ui_dsl.max_height(@ui_protocol.Size::Px(220.0)),
            ]),
            width=@ui_protocol.Size::Fill,
            children=[filtered_node, empty_notice],
          ),
        )
      } else {
        let item_rows : Array[@ui_dsl.Node] = []
        let mut flat_i = 0
        for opt in options {
          item_rows.push(make_option_row(opt.0, opt.1, flat_i))
          flat_i += 1
        }
        for grp in groups {
          let grp_txt = @ui_dsl.text(
            grp.0,
            size=11.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=t.text_muted,
          )
          @ui_dsl.bind_text_style(grp_txt, fn() {
            let th = @ui_dsl.use_theme()
            {
              font_size: 11.0,
              weight: @ui_protocol.FontWeight::SemiBold,
              color: th.text_muted,
              align: @ui_protocol.TextAlign::Left,
              monospace: false,
            }
          })
          let grp_hdr = @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::only(
              top=6.0,
              bottom=2.0,
              left=10.0,
              right=10.0,
            ),
            children=[grp_txt],
          )
          item_rows.push(grp_hdr)
          for opt in grp.1 {
            item_rows.push(make_option_row(opt.0, opt.1, flat_i))
            flat_i += 1
          }
        }
        if item_rows.length() > 7 {
          menu_children.push(
            @ui_dsl.scroll_container(
              style=@ui_dsl.Style::of([
                @ui_dsl.max_height(@ui_protocol.Size::Px(240.0)),
              ]),
              width=@ui_protocol.Size::Fill,
              children=[
                @ui_dsl.column(
                  width=@ui_protocol.Size::Fill,
                  gap=2.0,
                  children=item_rows,
                ),
              ],
            ),
          )
        } else {
          for r in item_rows {
            menu_children.push(r)
          }
        }
      }
      let menu_tid = match test_id {
        Some(prefix_tid) => Some("\{prefix_tid}-menu")
        None => None
      }
      let menu_shadow = @ui_protocol.BoxShadow::new(
        offset_y=8.0,
        blur=20.0,
        color=@ui_protocol.Color::rgba(0, 0, 0, 0.28),
      )
      let menu = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        top=box_h + (6.0 : Float),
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
        children=menu_children,
      )
      @ui_dsl.bind_layout_style(menu, fn() {
        let r = trig_rect.get()
        let (vp_w_raw, vp_h_raw) = @ui_protocol.viewport_size()
        let vp_w = if vp_w_raw > (0.0 : Float) {
          vp_w_raw
        } else {
          (1280.0 : Float)
        }
        let vp_h = if vp_h_raw > (0.0 : Float) {
          vp_h_raw
        } else {
          (720.0 : Float)
        }
        let est_h : Float = if all_flat.length() > 7 {
          248.0
        } else {
          Float::from_int(all_flat.length()) * (34.0 : Float) +
          (if filterable { (48.0 : Float) } else { (16.0 : Float) })
        }
        let pos = @ui_base.compute_floating_position(
          anchor=r,
          floating_width=box_w,
          floating_height=est_h,
          viewport_width=vp_w,
          viewport_height=vp_h,
          placement=@ui_base.FloatingPlacement::BottomStart,
          offset=6.0,
        )
        {
          ..@ui_protocol.LayoutStyle::empty(),
          left: Some(pos.x),
          top: Some(pos.y),
        }
      })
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
          ) if key_code == @ui_protocol.KEY_ESCAPE => close_menu()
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
/// Lazily mounted via `@ui_dsl.show` (zero DOM/arena nodes when closed), integrates
/// `@ui_base.FocusTrapState` with automatic focus restoration on close, supports smooth
/// 120Hz open AND reverse close animations (`FromCursor` default or `FromCenter`),
/// optional viewport-clamped header dragging (`draggable=true`), traps pointer clicks while open,
/// and dismisses via backdrop click, close button, or `Escape`.
pub fn modal(
  open : @ui_reactive.Signal[Bool],
  title~ : String = "Dialog",
  width~ : Float = 420.0,
  animation~ : ModalAnimation = ModalAnimation::FromCursor,
  draggable~ : Bool = true,
  close_on_backdrop~ : Bool = true,
  focus_trap? : @ui_base.FocusTrapState,
  restore_focus_to? : @ui_protocol.NodeId,
  test_id? : String,
  on_close~ : () -> Unit = fn() {  },
  children~ : () -> Array[@ui_dsl.Node] = fn() { [] },
) -> @ui_dsl.Node {
  let trap = match focus_trap {
    Some(t) => t
    None =>
      @ui_base.FocusTrapState::new(focusable_ids=["modal-dialog", "modal-close"])
  }
  let close_now = fn() {
    if open.peek() {
      let _ = trap.deactivate()
      open.set(false)
      if restore_focus_to is Some(target_id) {
        @ui_protocol.request_focus(target_id)
      }
      on_close()
    }
  }
  let close_tid = match test_id {
    Some(tid) => Some("\{tid}-close")
    None => None
  }
  let drag_tid = match test_id {
    Some(tid) => Some("\{tid}-drag-handle")
    None => None
  }
  let backdrop_tid = match test_id {
    Some(tid) => Some("\{tid}-backdrop")
    None => None
  }
  let open_card_tr = @ui_protocol.Transition::spring_duration(
    duration_s=0.18,
    bounce=0.06,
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
  let active_card_ref : Ref[(@ui_protocol.NodeId, Float, Float)?] = Ref(None)
  let _ = @ui_reactive.use_effect(fn() {
    if !open.get() {
      if trap.is_active() {
        let _ = trap.deactivate()
      }
      if active_card_ref.val is Some((card_id, dx, dy)) {
        active_card_ref.val = None
        @ui_protocol.emit_set_transition(card_id, 0xFFFFU, close_bg_tr)
        @ui_protocol.emit_set_visual(card_id, {
          ..@ui_protocol.VisualStyle::empty(),
          opacity: Some((0.0 : Float)),
        })
        @ui_protocol.emit_set_transform(
          card_id,
          @ui_protocol.Transform2D::translate_scale(
            dx, dy, closed_scale, closed_scale,
          ),
        )
      }
    }
  })

  @ui_dsl.show(
    fn() { open.get() },
    exit_transition=close_bg_tr,
    exit_opacity=0.0,
    fn() {
      let t0 = @ui_dsl.use_theme_peek()
      let transparent = @ui_protocol.Color::rgba(0, 0, 0, 0.0)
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
        style=@ui_dsl.Style::of([
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        ]),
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
      trap.set_focusable_nodes([dialog_card.id(), close_btn.id()])
      trap.activate(restore_node?=restore_focus_to)
      @ui_reactive.on_cleanup(fn() { let _ = trap.deactivate() })
      @ui_protocol.emit_set_semantics(dialog_card.id(), {
        role: Some(@ui_protocol.A11yRole::Dialog),
        label: Some(title),
        value: None,
        description: None,
        state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
      })
      let card_handler = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            modifiers~,
            ..
          ) =>
            if key_code == @ui_protocol.KEY_ESCAPE {
              close_now()
            } else {
              ignore(trap.handle_tab(key_code, modifiers))
            }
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
      @ui_reactive.on_cleanup(fn() {
        @ui_protocol.unregister_handler(card_handler)
      })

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
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => if close_on_backdrop { close_now() }
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            modifiers~,
            ..
          ) =>
            if key_code == @ui_protocol.KEY_ESCAPE {
              close_now()
            } else {
              ignore(trap.handle_tab(key_code, modifiers))
            }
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

      let drag_x : Ref[Float] = Ref(0.0)
      let drag_y : Ref[Float] = Ref(0.0)
      let dragging : Ref[Bool] = Ref(false)
      let start_px : Ref[Float] = Ref(0.0)
      let start_py : Ref[Float] = Ref(0.0)
      let start_dx : Ref[Float] = Ref(0.0)
      let start_dy : Ref[Float] = Ref(0.0)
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
                active_card_ref.val = Some((dialog_card.id(), nx, ny))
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
      active_card_ref.val = Some((dialog_card.id(), dx, dy))
      @ui_reactive.on_cleanup(fn() { active_card_ref.val = None })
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
      @ui_protocol.request_focus(dialog_card.id())
      @ui_dsl.next_frame(fn() {
        if open.peek() {
          @ui_protocol.request_focus(dialog_card.id())
        }
      })
      backdrop
    },
  )
}
