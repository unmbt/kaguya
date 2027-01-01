///|
/// Phase 21C: Universal styled `popover` & `popselect` strictly layered on
/// `@ui_base.headless_floating_popover` with full 12-way `FloatingPlacement`,
/// automatic viewport `flip`/`shift`, reactive flipped arrow indicator,
/// interactive `Hover` (with hover-bridge leave grace) / `Click` / `Focus` / `Manual`
/// triggers, `delay_ms`, and `header`/`footer` slots.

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
fn popover_arrow_layout_for(
  placement : @ui_base.FloatingPlacement,
) -> @ui_protocol.LayoutStyle {
  let (top_opt, bottom_opt, left_opt, right_opt) : (
    Float?,
    Float?,
    Float?,
    Float?,
  ) = match placement {
    Top => (None, Some((-4.0 : Float)), Some((16.0 : Float)), None)
    TopStart => (None, Some((-4.0 : Float)), Some((14.0 : Float)), None)
    TopEnd => (None, Some((-4.0 : Float)), None, Some((14.0 : Float)))
    Bottom => (Some((-4.0 : Float)), None, Some((16.0 : Float)), None)
    BottomStart => (Some((-4.0 : Float)), None, Some((14.0 : Float)), None)
    BottomEnd => (Some((-4.0 : Float)), None, None, Some((14.0 : Float)))
    Left | LeftStart | LeftEnd =>
      (Some((12.0 : Float)), None, None, Some((-4.0 : Float)))
    Right | RightStart | RightEnd =>
      (Some((12.0 : Float)), None, Some((-4.0 : Float)), None)
  }
  {
    ..@ui_protocol.LayoutStyle::empty(),
    top: top_opt,
    bottom: bottom_opt,
    left: left_opt,
    right: right_opt,
  }
}

///|
fn popover_arrow_node_dyn(
  resolved_placement : @ui_reactive.Signal[@ui_base.FloatingPlacement],
  bg_fn : () -> @ui_protocol.Color,
  border_fn : () -> @ui_protocol.Color,
) -> @ui_dsl.Node {
  let node = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.w(8.0),
      @ui_dsl.h(8.0),
      @ui_dsl.radius(1.5),
      @ui_dsl.pointer_events_none(),
      @ui_dsl.bg_dyn(bg_fn),
      @ui_dsl.border_dyn(fn() { ((1.0 : Float), border_fn()) }),
    ]),
    children=[],
  )
  @ui_dsl.bind_layout_style(node, fn() {
    popover_arrow_layout_for(resolved_placement.get())
  })
  @ui_protocol.emit_set_transform(node.id(), {
    tx: (0.0 : Float),
    ty: (0.0 : Float),
    sx: (1.0 : Float),
    sy: (1.0 : Float),
    rotation: (0.78539816 : Float),
  })
  node
}

///|
/// General-purpose styled Popover strictly layered on `@ui_base.headless_floating_popover`,
/// supporting 12-way `FloatingPlacement`, viewport collision `flip`/`shift`, reactive
/// flipped arrow indicator, interactive `Hover` (with hover-bridge grace) / `Click` /
/// `Focus` / `Manual` activation, optional `delay_ms`, and `header`/`footer` slots.
pub fn popover(
  trigger~ : () -> @ui_dsl.Node,
  content~ : () -> @ui_dsl.Node,
  placement~ : @ui_base.FloatingPlacement = @ui_base.FloatingPlacement::Top,
  trigger_mode~ : PopoverTrigger = PopoverTrigger::Hover,
  show_arrow~ : Bool = true,
  delay_ms~ : Float = 0.0,
  offset~ : Float = 8.0,
  width~ : Float = 240.0,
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
  @ui_base.headless_floating_popover(
    open?,
    trigger_mode=popover_trigger_to_base(trigger_mode),
    placement~,
    offset~,
    delay_ms~,
    leave_delay_ms=100.0,
    fallback_width=width,
    fallback_height=96.0,
    backdrop_z_index=749,
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=130.0,
      easing=@ui_dsl.easing_accelerate(),
    ),
    exit_opacity=0.0,
    exit_sx=0.92,
    exit_sy=0.92,
    on_open_change~,
    test_id?,
    render_trigger=fn(_) { trigger() },
    render_content=fn(_close, resolved_placement) {
      let card_children : Array[@ui_dsl.Node] = []
      if header is Some(render_hdr) {
        card_children.push(
          @ui_dsl.column(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::only(bottom=8.0),
            children=[render_hdr()],
          ),
        )
        card_children.push(divider())
      }
      card_children.push(content())
      if footer is Some(render_ftr) {
        card_children.push(divider())
        card_children.push(
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::only(top=8.0),
            justify=@ui_protocol.Justify::End,
            gap=8.0,
            children=[render_ftr()],
          ),
        )
      }
      if show_arrow {
        card_children.push(
          popover_arrow_node_dyn(
            resolved_placement,
            fn() { @ui_dsl.use_theme().bg_surface_elevated },
            fn() { @ui_dsl.use_theme().border_subtle },
          ),
        )
      }
      let pop_node = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        left=0.0,
        top=0.0,
        z_index=750,
        style=@ui_dsl.Style::of([
          @ui_dsl.w(width),
          @ui_dsl.pad(12.0),
          @ui_dsl.gap(8.0),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
          @ui_dsl.shadow(
            @ui_protocol.BoxShadow::new(
              offset_y=8.0,
              blur=24.0,
              color=@ui_protocol.Color::rgba(0, 0, 0, 0.28),
            ),
          ),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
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
/// Naive UI-inspired `popselect`: lightweight selection list mounted inside a floating
/// `popover` anchored to any trigger `Node`, with optional `disabled_values`, scrolling
/// (`max_height`), keyboard activation, and reactive theming.
pub fn popselect(
  selected : @ui_reactive.Signal[String],
  options : Array[(String, String)],
  trigger~ : () -> @ui_dsl.Node,
  placement~ : @ui_base.FloatingPlacement = @ui_base.FloatingPlacement::BottomStart,
  trigger_mode~ : PopoverTrigger = PopoverTrigger::Click,
  disabled_values~ : Array[String] = [],
  max_height~ : Float = 240.0,
  width~ : Float = 180.0,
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
    open=open_sig,
    test_id?,
    content=fn() {
      let rows : Array[@ui_dsl.Node] = []
      for opt in options {
        let (opt_val, opt_label) = opt
        let opt_dis = disabled_values.contains(opt_val)
        let hov = @ui_reactive.use_signal(false)
        let is_sel = fn() { selected.get() == opt_val }
        let lbl = @ui_dsl.text(
          opt_label,
          size=13.5,
          color=@ui_dsl.use_theme_peek().text_primary,
        )
        @ui_dsl.bind_text_style(lbl, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: 13.5,
            weight: if is_sel() {
              @ui_protocol.FontWeight::SemiBold
            } else {
              @ui_protocol.FontWeight::Regular
            },
            color: if opt_dis {
              t.text_muted
            } else if is_sel() {
              t.accent_primary
            } else {
              t.text_primary
            },
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        let check = @ui_dsl.text_dyn(
          fn() { if is_sel() { "✓" } else { "" } },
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
            @ui_dsl.pad_xy(10.0, 6.0),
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
              } else if is_sel() {
                widget_color_alpha(t.accent_primary, 0.12)
              } else if hov.get() {
                t.bg_surface_secondary
              } else {
                @ui_protocol.Color::rgba(0, 0, 0, 0.0)
              }
            }),
          ]),
          opacity?=if opt_dis { Some((0.5 : Float)) } else { None },
          test_id="\{base_tid}-opt-\{opt_val}",
          children=[lbl, check],
        )
        let _ = @ui_reactive.use_effect(fn() {
          let mut bits = @ui_protocol.A11Y_STATE_FOCUSABLE
          if opt_dis {
            bits = bits | @ui_protocol.A11Y_STATE_DISABLED
          }
          if is_sel() {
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
          let choose = fn() {
            selected.set(opt_val)
            open_sig.set(false)
            on_change(opt_val)
          }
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
              ) => choose()
              @ui_protocol.EventFrame::Key(
                kind=@ui_protocol.EventKind::KeyDown,
                key_code~,
                ..
              ) =>
                if key_code == @ui_protocol.KEY_ENTER ||
                  key_code == @ui_protocol.KEY_SPACE {
                  choose()
                } else if key_code == @ui_protocol.KEY_ESCAPE {
                  open_sig.set(false)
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
      @ui_dsl.scroll_container(
        style=@ui_dsl.Style::of([
          @ui_dsl.max_height(@ui_protocol.Size::Px(max_height)),
        ]),
        width=@ui_protocol.Size::Fill,
        children=[
          @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=2.0, children=rows),
        ],
      )
    },
  )
}
