///|
/// Phase 21C + Naive UI Parity: Universal styled `popover`, `popselect`, and
/// `popselect_multiple` strictly layered on `@ui_base.headless_floating_popover`
/// with full 12-way `FloatingPlacement`, automatic viewport `flip`/`shift`,
/// `overlap`, `raw`, `scrollable`, `match_trigger_width`, manual `anchor_point`,
/// clipped trigger-centered Naive UI arrow indicator, interactive `Hover`
/// (`keep_alive_on_hover`, `delay_ms`, `leave_delay_ms`) / `Click` / `Focus` /
/// `Manual` triggers, and `header`/`footer`/`action`/`empty` slots.

///|
/// Activation mode for `popover`, `popselect`, and `dropdown_menu`.
#derive(Eq, Debug)
pub(all) enum PopoverTrigger {
  Hover
  Click
  Focus
  Manual
}

///|
fn popover_trigger_to_base(
  mode : PopoverTrigger,
) -> @ui_base.FloatingTriggerMode {
  match mode {
    Hover => @ui_base.FloatingTriggerMode::Hover
    Click => @ui_base.FloatingTriggerMode::Click
    Focus => @ui_base.FloatingTriggerMode::Focus
    Manual => @ui_base.FloatingTriggerMode::Manual
  }
}

///|
fn popover_arrow_wrapper_layout(
  placement : @ui_base.FloatingPlacement,
) -> @ui_protocol.LayoutStyle {
  match placement {
    Top | TopStart | TopEnd =>
      {
        ..@ui_protocol.LayoutStyle::empty(),
        left: Some((0.0 : Float)),
        right: Some((0.0 : Float)),
        top: None,
        bottom: Some((-7.0 : Float)),
        width: None,
        height: Some(@ui_protocol.Size::Px(8.0)),
      }
    Bottom | BottomStart | BottomEnd =>
      {
        ..@ui_protocol.LayoutStyle::empty(),
        left: Some((0.0 : Float)),
        right: Some((0.0 : Float)),
        top: Some((-7.0 : Float)),
        bottom: None,
        width: None,
        height: Some(@ui_protocol.Size::Px(8.0)),
      }
    Left | LeftStart | LeftEnd =>
      {
        ..@ui_protocol.LayoutStyle::empty(),
        top: Some((0.0 : Float)),
        bottom: Some((0.0 : Float)),
        left: None,
        right: Some((-7.0 : Float)),
        width: Some(@ui_protocol.Size::Px(8.0)),
        height: None,
      }
    Right | RightStart | RightEnd =>
      {
        ..@ui_protocol.LayoutStyle::empty(),
        top: Some((0.0 : Float)),
        bottom: Some((0.0 : Float)),
        left: Some((-7.0 : Float)),
        right: None,
        width: Some(@ui_protocol.Size::Px(8.0)),
        height: None,
      }
  }
}

///|
fn popover_arrow_diamond_layout(
  placement : @ui_base.FloatingPlacement,
  ax : Float,
  ay : Float,
) -> @ui_protocol.LayoutStyle {
  match placement {
    Top | TopStart | TopEnd =>
      {
        ..@ui_protocol.LayoutStyle::empty(),
        top: Some((-4.25 : Float)),
        bottom: None,
        left: Some(ax),
        right: None,
      }
    Bottom | BottomStart | BottomEnd =>
      {
        ..@ui_protocol.LayoutStyle::empty(),
        top: None,
        bottom: Some((-4.25 : Float)),
        left: Some(ax),
        right: None,
      }
    Left | LeftStart | LeftEnd =>
      {
        ..@ui_protocol.LayoutStyle::empty(),
        top: Some(ay),
        bottom: None,
        left: Some((-4.25 : Float)),
        right: None,
      }
    Right | RightStart | RightEnd =>
      {
        ..@ui_protocol.LayoutStyle::empty(),
        top: Some(ay),
        bottom: None,
        left: None,
        right: Some((-4.25 : Float)),
      }
  }
}

///|
fn popover_arrow_node_dyn(
  resolved_placement : @ui_reactive.Signal[@ui_base.FloatingPlacement],
  bg_fn : () -> @ui_protocol.Color,
  border_fn : () -> @ui_protocol.Color,
  arrow_coords? : @ui_reactive.Signal[(Float, Float)],
  hidden_signal? : @ui_reactive.Signal[Bool],
) -> @ui_dsl.Node {
  let diamond = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.w(8.5),
      @ui_dsl.h(8.5),
      @ui_dsl.radius(1.0),
      @ui_dsl.pointer_events_none(),
      @ui_dsl.bg_dyn(bg_fn),
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), border_fn()) }),
    ]),
    children=[],
  )
  @ui_dsl.bind_layout_style(diamond, fn() {
    let p = resolved_placement.get()
    let (ax, ay) = match arrow_coords {
      Some(cs) => cs.get()
      None => ((14.0 : Float), (10.0 : Float))
    }
    popover_arrow_diamond_layout(p, ax, ay)
  })
  @ui_protocol.emit_set_transform(diamond.id(), {
    tx: (0.0 : Float),
    ty: (0.0 : Float),
    sx: (1.0 : Float),
    sy: (1.0 : Float),
    rotation: (0.78539816 : Float),
  })
  let wrapper = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.clip_overflow(),
      @ui_dsl.pointer_events_none(),
    ]),
    children=[diamond],
  )
  @ui_dsl.bind_layout_style(wrapper, fn() {
    popover_arrow_wrapper_layout(resolved_placement.get())
  })
  if hidden_signal is Some(hs) {
    @ui_dsl.bind_visual_style(wrapper, fn() {
      {
        ..@ui_protocol.VisualStyle::empty(),
        opacity: Some(if hs.get() { (0.0 : Float) } else { (1.0 : Float) }),
      }
    })
  }
  wrapper
}

///|
/// General-purpose styled Popover strictly layered on `@ui_base.headless_floating_popover`,
/// supporting 12-way `FloatingPlacement`, viewport collision `flip`/`shift`, `overlap`,
/// trigger-centered clipped Naive UI arrow indicator, interactive `Hover`
/// (`keep_alive_on_hover`, `delay_ms`, `leave_delay_ms`) / `Click` / `Focus` / `Manual`
/// activation, `raw` mode, `scrollable` + `max_height` / `max_width`, `match_trigger_width`,
/// manual `anchor_point`, and `header`/`footer` slots with custom padding overrides.
pub fn popover(
  trigger~ : () -> @ui_dsl.Node,
  content~ : () -> @ui_dsl.Node,
  placement~ : @ui_base.FloatingPlacement = @ui_base.FloatingPlacement::Top,
  trigger_mode~ : PopoverTrigger = PopoverTrigger::Hover,
  show_arrow~ : Bool = true,
  keep_alive_on_hover~ : Bool = true,
  delay_ms~ : Float = 0.0,
  leave_delay_ms~ : Float = 100.0,
  offset~ : Float = 10.0,
  flip~ : Bool = true,
  overlap~ : Bool = false,
  overlap_signal? : @ui_reactive.Signal[Bool],
  raw~ : Bool = false,
  scrollable~ : Bool = false,
  match_trigger_width~ : Bool = false,
  width? : Float,
  max_width? : Float,
  max_height? : Float,
  padding? : @ui_protocol.Edge,
  header_padding? : @ui_protocol.Edge,
  content_padding? : @ui_protocol.Edge,
  footer_padding? : @ui_protocol.Edge,
  anchor_point? : @ui_reactive.Signal[(Float, Float)],
  close_on_outside_click~ : Bool = true,
  header? : () -> @ui_dsl.Node,
  footer? : () -> @ui_dsl.Node,
  open? : @ui_reactive.Signal[Bool],
  on_open_change~ : (Bool) -> Unit = fn(_) {  },
  test_id? : String,
) -> @ui_dsl.Node {
  let base_tid = match test_id {
    Some(tid) => tid
    None => "popover"
  }
  let arrow_coords : @ui_reactive.Signal[(Float, Float)] = @ui_reactive.use_signal(
    ((14.0 : Float), (10.0 : Float)),
  )
  let eff_offset : Float = if overlap {
    (0.0 : Float)
  } else if show_arrow && !raw {
    offset
  } else if offset == (10.0 : Float) {
    (6.0 : Float)
  } else {
    offset
  }
  let fb_w = match width {
    Some(w) => w
    None =>
      match max_width {
        Some(mw) => mw
        None => (200.0 : Float)
      }
  }
  let fb_h = match max_height {
    Some(mh) => if mh < (160.0 : Float) { mh } else { (120.0 : Float) }
    None => (48.0 : Float)
  }
  @ui_base.headless_floating_popover(
    open?,
    trigger_mode=popover_trigger_to_base(trigger_mode),
    placement~,
    offset=eff_offset,
    flip~,
    overlap~,
    overlap_signal?,
    keep_alive_on_hover~,
    match_trigger_width~,
    anchor_point?,
    close_on_outside_click~,
    delay_ms~,
    leave_delay_ms~,
    fallback_width=fb_w,
    fallback_height=fb_h,
    backdrop_z_index=749,
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=130.0,
      easing=@ui_dsl.easing_accelerate(),
    ),
    exit_opacity=0.0,
    exit_sx=0.92,
    exit_sy=0.92,
    on_open_change~,
    on_position_computed=fn(pos, ar, fw, fh) {
      let next_arrow = @ui_base.compute_floating_arrow(
        pos.placement,
        ar,
        pos.x,
        pos.y,
        fw,
        fh,
        arrow_size=8.5,
        edge_padding=10.0,
      )
      if arrow_coords.peek() != next_arrow {
        arrow_coords.set(next_arrow)
      }
    },
    test_id?,
    render_trigger=fn(_) { trigger() },
    render_content=fn(_close, resolved_placement) {
      let default_pad = @ui_protocol.Edge::symmetric(
        vertical=8.0,
        horizontal=14.0,
      )
      let has_hdr_or_ftr = header is Some(_) || footer is Some(_)
      let card_children : Array[@ui_dsl.Node] = []
      if raw {
        card_children.push(content())
      } else if has_hdr_or_ftr || scrollable {
        if header is Some(render_hdr) {
          let hpad = match header_padding {
            Some(p) => p
            None => default_pad
          }
          card_children.push(
            @ui_dsl.column(width=@ui_protocol.Size::Fill, padding=hpad, children=[
              render_hdr(),
            ]),
          )
          card_children.push(divider())
        }
        let cpad = match content_padding {
          Some(p) => p
          None => default_pad
        }
        let body_node = if scrollable {
          let scroll_styles : Array[@ui_dsl.StyleProp] = [@ui_dsl.w_fill()]
          if max_height is Some(mh) {
            scroll_styles.push(@ui_dsl.max_height(@ui_protocol.Size::Px(mh)))
          } else {
            scroll_styles.push(@ui_dsl.max_height(@ui_protocol.Size::Px(240.0)))
          }
          @ui_dsl.scroll_container(
            style=@ui_dsl.Style::of(scroll_styles),
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Auto,
            children=[
              @ui_dsl.column(width=@ui_protocol.Size::Fill, padding=cpad, children=[
                content(),
              ]),
            ],
          )
        } else {
          @ui_dsl.column(width=@ui_protocol.Size::Fill, padding=cpad, children=[
            content(),
          ])
        }
        card_children.push(body_node)
        if footer is Some(render_ftr) {
          let fpad = match footer_padding {
            Some(p) => p
            None => default_pad
          }
          card_children.push(divider())
          card_children.push(
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              padding=fpad,
              justify=@ui_protocol.Justify::Start,
              gap=8.0,
              children=[render_ftr()],
            ),
          )
        }
      } else {
        card_children.push(content())
      }

      let show_arrow_effective = show_arrow && !raw && !overlap
      if show_arrow_effective {
        card_children.push(
          popover_arrow_node_dyn(
            resolved_placement,
            fn() { @ui_dsl.use_theme().bg_surface_elevated },
            fn() { @ui_dsl.use_theme().border_subtle },
            arrow_coords~,
            hidden_signal?=overlap_signal,
          ),
        )
      }

      let style_props : Array[@ui_dsl.StyleProp] = []
      if width is Some(w) {
        style_props.push(@ui_dsl.w(w))
      }
      if max_width is Some(mw) {
        style_props.push(@ui_dsl.max_width(@ui_protocol.Size::Px(mw)))
      }
      if !scrollable {
        if max_height is Some(mh) {
          style_props.push(@ui_dsl.max_height(@ui_protocol.Size::Px(mh)))
        }
      }
      if !raw {
        let outer_pad = match padding {
          Some(p) => p
          None =>
            if has_hdr_or_ftr || scrollable {
              @ui_protocol.Edge::all(0.0)
            } else {
              default_pad
            }
        }
        style_props.push(@ui_dsl.pad_edge(outer_pad))
        style_props.push(
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
        )
        style_props.push(
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
        )
        style_props.push(
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
        )
        style_props.push(
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=6.0,
              blur=20.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.24),
            ),
          ),
        )
        style_props.push(@ui_dsl.animate(@ui_dsl.theme_transition()))
      }

      let pop_node = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        top=0.0,
        z_index=750,
        style=@ui_dsl.Style::of(style_props),
        test_id="\{base_tid}-content",
        children=card_children,
      )
      @ui_dsl.animate_enter(
        pop_node,
        from_opacity=0.0,
        from_ty=-4.0,
        transition=@ui_dsl.motion_fade_in_scale_up(),
      )
      pop_node
    },
  )
}

///|
fn popselect_size_metrics(size : @ui_dsl.ControlSize) -> (Float, Float, Float) {
  match size {
    Tiny | Small => (12.5, 10.0, 5.0)
    Medium => (13.5, 12.0, 6.0)
    Large => (15.0, 14.0, 8.0)
  }
}

///|
fn popselect_build_panel(
  options : Array[(String, String)],
  disabled_values : Array[String],
  is_selected : (String) -> Bool,
  on_pick : (String) -> Unit,
  close_popup : () -> Unit,
  size : @ui_dsl.ControlSize,
  scrollable : Bool,
  max_height : Float,
  base_tid : String,
  empty : (() -> @ui_dsl.Node)?,
) -> @ui_dsl.Node {
  let (font_size, pad_x, pad_y) = popselect_size_metrics(size)
  if options.is_empty() {
    let empty_node = match empty {
      Some(render_empty) => render_empty()
      None =>
        @ui_dsl.text(
          "No Data",
          size=font_size,
          color=@ui_dsl.use_theme_peek().text_muted,
        )
    }
    return @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.pad_xy(16.0, 20.0),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      children=[empty_node],
    )
  }
  let rows : Array[@ui_dsl.Node] = []
  for opt in options {
    let (opt_val, opt_label) = opt
    let opt_dis = disabled_values.contains(opt_val)
    let hov = @ui_reactive.use_signal(false)
    let lbl = @ui_dsl.text(
      opt_label,
      size=font_size,
      color=@ui_dsl.use_theme_peek().text_primary,
    )
    @ui_dsl.bind_text_style(lbl, fn() {
      let t = @ui_dsl.use_theme()
      let sel = is_selected(opt_val)
      {
        font_size,
        weight: if sel {
          @ui_protocol.FontWeight::SemiBold
        } else {
          @ui_protocol.FontWeight::Regular
        },
        color: if opt_dis {
          t.text_muted
        } else if sel {
          t.accent_primary
        } else {
          t.text_primary
        },
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    let check = @ui_dsl.text_dyn(
      fn() { if is_selected(opt_val) { "✓" } else { "" } },
      size=12.0,
      weight=@ui_protocol.FontWeight::Bold,
      color=@ui_dsl.use_theme_peek().accent_primary,
    )
    @ui_dsl.bind_text_style(check, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: 12.0,
        weight: @ui_protocol.FontWeight::Bold,
        color: t.accent_primary,
        align: @ui_protocol.TextAlign::Right,
        monospace: false,
      }
    })
    let item_row = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.pad_xy(pad_x, pad_y),
        @ui_dsl.gap(12.0),
        @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        @ui_dsl.cursor(
          if opt_dis {
            @ui_protocol.CursorIcon::NotAllowed
          } else {
            @ui_protocol.CursorIcon::Pointer
          },
        ),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if opt_dis {
            @ui_protocol.Color::rgba(0, 0, 0, 0.0)
          } else if is_selected(opt_val) {
            widget_color_alpha(t.accent_primary, 0.12)
          } else if hov.get() {
            t.bg_surface_secondary
          } else {
            @ui_protocol.Color::rgba(0, 0, 0, 0.0)
          }
        }),
      ]),
      opacity?=if opt_dis { Some((0.48 : Float)) } else { None },
      test_id="\{base_tid}-opt-\{opt_val}",
      children=[lbl, check],
    )
    let _ = @ui_reactive.use_effect(fn() {
      let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
      if opt_dis {
        bits = bits | @ui_protocol.A11Y_STATE_DISABLED
      }
      if is_selected(opt_val) {
        bits = bits | @ui_protocol.A11Y_STATE_SELECTED
      }
      @ui_protocol.emit_set_semantics(item_row.id(), {
        role: Some(@ui_protocol.A11yRole::MenuItem),
        label: Some(opt_label),
        value: Some(opt_val),
        description: None,
        state_bits: Some(bits),
      })
    })
    if !opt_dis {
      let hid = @ui_protocol.register_handler(fn(ev) {
        match ev {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerEnter,
            ..
          ) => hov.set(true)
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerLeave,
            ..
          ) => hov.set(false)
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => on_pick(opt_val)
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            ..
          ) =>
            if key_code == @ui_protocol.KEY_ENTER ||
              key_code == @ui_protocol.KEY_SPACE {
              on_pick(opt_val)
            } else if key_code == @ui_protocol.KEY_ESCAPE {
              close_popup()
            }
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        item_row.id(),
        @ui_protocol.EventKind::PointerEnter,
        hid,
      )
      @ui_protocol.emit_bind_event(
        item_row.id(),
        @ui_protocol.EventKind::PointerLeave,
        hid,
      )
      @ui_protocol.emit_bind_event(
        item_row.id(),
        @ui_protocol.EventKind::Click,
        hid,
      )
      @ui_protocol.emit_bind_event(
        item_row.id(),
        @ui_protocol.EventKind::KeyDown,
        hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
    }
    rows.push(item_row)
  }
  let list_col = @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::all(4.0),
    gap=2.0,
    children=rows,
  )
  if scrollable {
    @ui_dsl.scroll_container(
      style=@ui_dsl.Style::of([
        @ui_dsl.max_height(@ui_protocol.Size::Px(max_height)),
      ]),
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Auto,
      children=[list_col],
    )
  } else {
    list_col
  }
}

///|
/// Naive UI-aligned `popselect`: lightweight selection list mounted inside a floating
/// `popover` anchored to any trigger `Node`, supporting `size`, `scrollable` / `max_height`,
/// `disabled_values`, `header` / `action` / `empty` slots, keyboard activation, and reactive theming.
pub fn popselect(
  selected : @ui_reactive.Signal[String],
  options : Array[(String, String)],
  trigger~ : () -> @ui_dsl.Node,
  placement~ : @ui_base.FloatingPlacement = @ui_base.FloatingPlacement::Bottom,
  trigger_mode~ : PopoverTrigger = PopoverTrigger::Click,
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  scrollable~ : Bool = false,
  disabled_values~ : Array[String] = [],
  max_height~ : Float = 240.0,
  width~ : Float = 200.0,
  header? : () -> @ui_dsl.Node,
  action? : () -> @ui_dsl.Node,
  empty? : () -> @ui_dsl.Node,
  test_id? : String,
  on_change~ : (String) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let open_sig = @ui_reactive.use_signal(false)
  let base_tid = match test_id {
    Some(tid) => tid
    None => "popselect"
  }
  popover(
    trigger~,
    placement~,
    trigger_mode~,
    show_arrow=false,
    width~,
    padding=@ui_protocol.Edge::all(0.0),
    header_padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0),
    content_padding=@ui_protocol.Edge::all(0.0),
    footer_padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0),
    header?,
    footer?=action,
    open=open_sig,
    test_id?,
    content=fn() {
      popselect_build_panel(
        options,
        disabled_values,
        fn(v) { selected.get() == v },
        fn(v) {
          selected.set(v)
          open_sig.set(false)
          on_change(v)
        },
        fn() { open_sig.set(false) },
        size,
        scrollable,
        max_height,
        base_tid,
        empty,
      )
    },
  )
}

///|
/// Naive UI-aligned multi-select `popselect_multiple`: toggles multiple option values
/// inside a floating menu without closing on each click, supporting `size`, `scrollable`,
/// `disabled_values`, and `header` / `action` / `empty` slots.
pub fn popselect_multiple(
  selected : @ui_reactive.Signal[Array[String]],
  options : Array[(String, String)],
  trigger~ : () -> @ui_dsl.Node,
  placement~ : @ui_base.FloatingPlacement = @ui_base.FloatingPlacement::Bottom,
  trigger_mode~ : PopoverTrigger = PopoverTrigger::Hover,
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  scrollable~ : Bool = false,
  disabled_values~ : Array[String] = [],
  max_height~ : Float = 240.0,
  width~ : Float = 200.0,
  header? : () -> @ui_dsl.Node,
  action? : () -> @ui_dsl.Node,
  empty? : () -> @ui_dsl.Node,
  test_id? : String,
  on_change~ : (Array[String]) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let open_sig = @ui_reactive.use_signal(false)
  let base_tid = match test_id {
    Some(tid) => tid
    None => "popselect-multi"
  }
  popover(
    trigger~,
    placement~,
    trigger_mode~,
    show_arrow=false,
    width~,
    padding=@ui_protocol.Edge::all(0.0),
    header_padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0),
    content_padding=@ui_protocol.Edge::all(0.0),
    footer_padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=12.0),
    header?,
    footer?=action,
    open=open_sig,
    test_id?,
    content=fn() {
      popselect_build_panel(
        options,
        disabled_values,
        fn(v) { selected.get().contains(v) },
        fn(v) {
          let cur = selected.peek()
          let next : Array[String] = []
          let mut removed = false
          for item in cur {
            if item == v {
              removed = true
            } else {
              next.push(item)
            }
          }
          if !removed {
            next.push(v)
          }
          selected.set(next)
          on_change(next)
        },
        fn() { open_sig.set(false) },
        size,
        scrollable,
        max_height,
        base_tid,
        empty,
      )
    },
  )
}
