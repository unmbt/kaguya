///|
/// Bind no-op pointer/scroll handlers onto floating pills & popovers so clicks and
/// wheel scrolls on UI chrome never leak through to the canvas beneath.
fn absorb_canvas_events(node : @ui_dsl.Node) -> @ui_dsl.Node {
  let h_noop = @ui_protocol.register_handler(fn(_ev) { () })
  @ui_protocol.emit_bind_event(
    node.id,
    @ui_protocol.EventKind::PointerDown,
    h_noop,
  )
  @ui_protocol.emit_bind_event(
    node.id,
    @ui_protocol.EventKind::PointerMove,
    h_noop,
  )
  @ui_protocol.emit_bind_event(
    node.id,
    @ui_protocol.EventKind::PointerUp,
    h_noop,
  )
  @ui_protocol.emit_bind_event(node.id, @ui_protocol.EventKind::Scroll, h_noop)
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(h_noop) })
  node
}

///|
/// Bind a click handler on a custom UI node with automatic cleanup.
fn bind_click(
  node : @ui_dsl.Node,
  label : String,
  on_click : () -> Unit,
  disabled? : () -> Bool,
) -> @ui_dsl.Node {
  let h = @ui_protocol.register_handler(fn(_ev) {
    match disabled {
      Some(check) => if !check() { on_click() }
      None => on_click()
    }
  })
  @ui_protocol.emit_bind_event(node.id, @ui_protocol.EventKind::Click, h)
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(h) })
  @ui_dsl.with_semantics(
    node,
    role=@ui_protocol.A11yRole::Button,
    label~,
    state_bits=@ui_protocol.A11Y_STATE_FOCUSABLE,
  )
}

///|
fn pill_bg(dark : Bool) -> @ui_protocol.Color {
  if dark {
    @ui_protocol.Color::rgba(42, 42, 45, 0.96)
  } else {
    @ui_protocol.Color::rgba(28, 28, 30, 0.96)
  }
}

///|
fn pill_border(dark : Bool) -> @ui_protocol.Color {
  if dark {
    @ui_protocol.Color::rgba(255, 255, 255, 0.15)
  } else {
    @ui_protocol.Color::rgba(255, 255, 255, 0.08)
  }
}

///|
fn pill_shadow() -> @ui_protocol.BoxShadow {
  @ui_protocol.BoxShadow::new(
    offset_x=0.0,
    offset_y=10.0,
    blur=28.0,
    spread=0.0,
    color=@ui_protocol.Color::rgba(0, 0, 0, 0.28),
  )
}

///|
fn glass_pill_style(
  state : DrawState,
  radius_px~ : Float = 18.0,
  extra~ : Array[@ui_dsl.StyleProp] = [],
) -> @ui_dsl.Style {
  let props : Array[@ui_dsl.StyleProp] = [
    @ui_dsl.radius(radius_px),
    @ui_dsl.shadow(pill_shadow()),
    @ui_dsl.bg_dyn(fn() { pill_bg(state.dark.get()) }),
    @ui_dsl.border_dyn(fn() { (1.0, pill_border(state.dark.get())) }),
    @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
    @ui_dsl.pointer_events_none(enabled=false),
  ]
  for p in extra {
    props.push(p)
  }
  @ui_dsl.Style::of(props)
}

///|
fn make_icon_btn(
  svg : String,
  label : String,
  test_id : String,
  on_click : () -> Unit,
  active? : () -> Bool,
  disabled? : () -> Bool,
  icon_size~ : Float = 17.0,
  btn_size~ : Float = 32.0,
  btn_radius~ : Float = 16.0,
  badge? : @ui_dsl.Node,
) -> @ui_dsl.Node {
  let children : Array[@ui_dsl.Node] = [
    @ui_svg.svg_icon(
      svg,
      size=icon_size,
      color=@ui_protocol.Color::rgba(242, 242, 244, 0.88),
      follow_theme=false,
    ),
  ]
  if badge is Some(b) {
    children.push(b)
  }
  let props : Array[@ui_dsl.StyleProp] = [
    @ui_dsl.w(btn_size),
    @ui_dsl.h(btn_size),
    @ui_dsl.radius(btn_radius),
    @ui_dsl.align(@ui_protocol.Align::Center),
    @ui_dsl.justify(@ui_protocol.Justify::Center),
    @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
    @ui_dsl.animate(@ui_protocol.Transition::snappy()),
  ]
  match active {
    Some(is_on) =>
      props.push(
        @ui_dsl.bg_dyn(fn() {
          if is_on() {
            @ui_protocol.Color::rgba(255, 255, 255, 0.16)
          } else {
            @ui_protocol.Color::rgba(255, 255, 255, 0.0)
          }
        }),
      )
    None => ()
  }
  match disabled {
    Some(is_dis) =>
      props.push(
        @ui_dsl.opacity_dyn(fn() { if is_dis() { 0.34 } else { 1.0 } }),
      )
    None => ()
  }
  let node = @ui_dsl.row(style=@ui_dsl.Style::of(props), test_id~, children~)
  bind_click(node, label, on_click, disabled?)
}

///|
/// Compact dark-glass horizontal slider matching `skathi-draw/src/components/Slider.vue`.
fn build_glass_slider(
  label : String,
  value_text : () -> String,
  ratio_fn : () -> Double,
  on_ratio : (Double) -> Unit,
  track_w~ : Float = 240.0,
  test_id~ : String,
) -> @ui_dsl.Node {
  let track = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(track_w),
      @ui_dsl.h(22.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    test_id~,
    children=[
      // Track rail background
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(track_w),
          @ui_dsl.h(4.0),
          @ui_dsl.radius(2.0),
          @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.16)),
        ]),
        children=[
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.h(4.0),
              @ui_dsl.radius(2.0),
              @ui_dsl.bg(@ui_protocol.Color::hex(0xF2F2F4U)),
              @ui_dsl.layout_dyn(fn() {
                let r = clamp_d(ratio_fn(), 0.0, 1.0)
                {
                  ..@ui_protocol.LayoutStyle::empty(),
                  width: Some(
                    @ui_protocol.Size::Px(
                      Float::from_double(r * track_w.to_double()),
                    ),
                  ),
                }
              }),
            ]),
          ),
        ],
      ),
      // Circular thumb knob
      @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Absolute,
        left=0.0,
        top=4.0,
        z_index=2,
        children=[
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(14.0),
              @ui_dsl.h(14.0),
              @ui_dsl.radius(7.0),
              @ui_dsl.bg(@ui_protocol.Color::hex(0xFFFFFFU)),
              @ui_dsl.transform_dyn(fn() {
                let r = clamp_d(ratio_fn(), 0.0, 1.0)
                let x = Float::from_double(r * (track_w.to_double() - 14.0))
                @ui_protocol.Transform2D::translate(x, 0.0)
              }),
            ]),
          ),
        ],
      ),
    ],
  )
  let dragging : Ref[Bool] = Ref(false)
  let apply_x = fn(lx : Float) -> Unit {
    let r = clamp_d(lx.to_double() / track_w.to_double(), 0.0, 1.0)
    on_ratio(r)
  }
  let h_down = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Pointer(local_x~, ..) => {
        dragging.val = true
        apply_x(local_x)
      }
      _ => ()
    }
  })
  let h_move = @ui_protocol.register_handler(fn(ev) {
    if dragging.val {
      match ev {
        @ui_protocol.EventFrame::Pointer(local_x~, ..) => apply_x(local_x)
        _ => ()
      }
    }
  })
  let h_up = @ui_protocol.register_handler(fn(_ev) { dragging.val = false })
  @ui_protocol.emit_bind_event(
    track.id,
    @ui_protocol.EventKind::PointerDown,
    h_down,
  )
  @ui_protocol.emit_bind_event(
    track.id,
    @ui_protocol.EventKind::PointerMove,
    h_move,
  )
  @ui_protocol.emit_bind_event(
    track.id,
    @ui_protocol.EventKind::PointerUp,
    h_up,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(h_down)
    @ui_protocol.unregister_handler(h_move)
    @ui_protocol.unregister_handler(h_up)
  })
  @ui_dsl.column(gap=3.0, children=[
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(track_w),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      children=[
        @ui_dsl.text(
          label,
          size=12.0,
          color=@ui_protocol.Color::rgba(242, 242, 244, 0.8),
        ),
        @ui_dsl.text_dyn(
          value_text,
          size=11.5,
          color=@ui_protocol.Color::rgba(242, 242, 244, 0.62),
          monospace=true,
        ),
      ],
    ),
    track,
  ])
}

///|
/// Build the fullscreen infinite dotted canvas backed by `streaming_surface`.
fn build_canvas_viewport(state : DrawState) -> @ui_dsl.Node {
  let canvas = @ui_dsl.streaming_surface(
    surface_id=state.surface_id,
    source_width=state.engine.view_w,
    source_height=state.engine.view_h,
    filter=@ui_protocol.FilterMode::Linear,
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Fill,
    radius=0.0,
    label="Drawing Canvas",
    test_id="draw-canvas",
  )

  // Re-notify retained arena whenever canvas pixels are updated
  let _ = @ui_reactive.use_effect(fn() {
    let _ = state.render_rev.get()
    @ui_protocol.emit_set_streaming_surface(
      canvas.id,
      state.surface_id,
      state.engine.view_w,
      state.engine.view_h,
      filter=@ui_protocol.FilterMode::Linear,
    )
  })

  let h_down = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Pointer(
        local_x~,
        local_y~,
        button~,
        modifiers~,
        ..
      ) => state.on_canvas_pointer_down(local_x, local_y, button, modifiers)
      _ => ()
    }
  })
  let h_move = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Pointer(local_x~, local_y~, ..) =>
        state.on_canvas_pointer_move(local_x, local_y)
      _ => ()
    }
  })
  let h_up = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Pointer(local_x~, local_y~, ..) =>
        state.on_canvas_pointer_up(local_x, local_y)
      _ => ()
    }
  })
  let h_scroll = @ui_protocol.register_handler(fn(ev) {
    match ev {
      @ui_protocol.EventFrame::Scroll(dx~, dy~, ..) =>
        state.on_canvas_scroll(dx, dy)
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    canvas.id,
    @ui_protocol.EventKind::PointerDown,
    h_down,
  )
  @ui_protocol.emit_bind_event(
    canvas.id,
    @ui_protocol.EventKind::PointerMove,
    h_move,
  )
  @ui_protocol.emit_bind_event(
    canvas.id,
    @ui_protocol.EventKind::PointerUp,
    h_up,
  )
  @ui_protocol.emit_bind_event(
    canvas.id,
    @ui_protocol.EventKind::Scroll,
    h_scroll,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(h_down)
    @ui_protocol.unregister_handler(h_move)
    @ui_protocol.unregister_handler(h_up)
    @ui_protocol.unregister_handler(h_scroll)
  })
  canvas
}

///|
/// Build Top Floating Strip (`window_drag_region` + Undo/Redo pill + Record/Utility/Window pills).
fn build_top_strip(state : DrawState, frameless : Bool) -> @ui_dsl.Node {
  let undo_redo_pill = absorb_canvas_events(
    @ui_dsl.row(
      style=glass_pill_style(state, radius_px=18.0, extra=[
        @ui_dsl.h(36.0),
        @ui_dsl.pad_xy(2.0, 0.0),
        @ui_dsl.gap(2.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      test_id="draw-undo-pill",
      children=[
        make_icon_btn(
          svg_undo(),
          "Undo",
          "draw-undo-btn",
          fn() { state.undo() },
          disabled=fn() { !state.can_undo.get() },
        ),
        make_icon_btn(
          svg_redo(),
          "Redo",
          "draw-redo-btn",
          fn() { state.redo() },
          disabled=fn() { !state.can_redo.get() },
        ),
      ],
    ),
  )

  let record_btn = bind_click(
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.h(32.0),
        @ui_dsl.min_width(@ui_protocol.Size::Px(32.0)),
        @ui_dsl.pad_xy(9.0, 0.0),
        @ui_dsl.gap(7.0),
        @ui_dsl.radius(16.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
        @ui_dsl.bg_dyn(fn() {
          if state.open_popover.get() == PopoverKind::Recording {
            @ui_protocol.Color::rgba(255, 255, 255, 0.14)
          } else {
            @ui_protocol.Color::rgba(255, 255, 255, 0.0)
          }
        }),
      ]),
      test_id="draw-record-btn",
      children=[
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(10.0),
            @ui_dsl.h(10.0),
            @ui_dsl.radius(5.0),
            @ui_dsl.bg_dyn(fn() {
              if state.recording.get() {
                @ui_protocol.Color::hex(0xFF5A52U)
              } else {
                @ui_protocol.Color::rgba(0, 0, 0, 0.0)
              }
            }),
            @ui_dsl.border_dyn(fn() {
              if state.recording.get() {
                (0.0, @ui_protocol.Color::rgba(0, 0, 0, 0.0))
              } else {
                (1.5, @ui_protocol.Color::hex(0xF2F2F4U))
              }
            }),
          ]),
        ),
        @ui_dsl.show(fn() { state.recording.get() }, fn() {
          @ui_dsl.text_dyn(
            fn() { format_record_time(state.recording_secs.get()) },
            size=12.0,
            color=@ui_protocol.Color::hex(0xF2F2F4U),
            monospace=true,
          )
        }),
      ],
    ),
    "Recording",
    fn() { state.toggle_popover(PopoverKind::Recording) },
  )

  let record_pill = absorb_canvas_events(
    @ui_dsl.row(
      style=glass_pill_style(state, radius_px=18.0, extra=[
        @ui_dsl.h(36.0),
        @ui_dsl.pad_xy(2.0, 0.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      test_id="draw-record-pill",
      children=[record_btn],
    ),
  )

  let utility_pill = absorb_canvas_events(
    @ui_dsl.row(
      style=glass_pill_style(state, radius_px=18.0, extra=[
        @ui_dsl.h(36.0),
        @ui_dsl.pad_xy(2.0, 0.0),
        @ui_dsl.gap(2.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      test_id="draw-utility-pill",
      children=[
        make_icon_btn(
          svg_export(),
          "Export",
          "draw-export-btn",
          fn() { state.toggle_popover(PopoverKind::Export) },
          active=fn() { state.open_popover.get() == PopoverKind::Export },
        ),
        make_icon_btn(
          svg_layers(),
          "Layers",
          "draw-layers-btn",
          fn() { state.toggle_popover(PopoverKind::Layers) },
          active=fn() { state.open_popover.get() == PopoverKind::Layers },
        ),
        make_icon_btn(
          svg_more(),
          "More",
          "draw-more-btn",
          fn() { state.toggle_popover(PopoverKind::More) },
          active=fn() { state.open_popover.get() == PopoverKind::More },
        ),
      ],
    ),
  )

  let right_pills : Array[@ui_dsl.Node] = [record_pill, utility_pill]
  if frameless {
    let win_btn_style = @ui_dsl.Style::of([
      @ui_dsl.radius(16.0),
      @ui_dsl.clear_bg(),
    ])
    let win_color = @ui_protocol.Color::rgba(242, 242, 244, 0.82)
    let win_pill = absorb_canvas_events(
      @ui_dsl.row(
        style=glass_pill_style(state, radius_px=18.0, extra=[
          @ui_dsl.h(36.0),
          @ui_dsl.pad_xy(2.0, 0.0),
          @ui_dsl.gap(2.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
        ]),
        test_id="draw-window-pill",
        children=[
          @ui_dsl.window_control_button(
            @ui_protocol.WindowControl::Minimize,
            "Minimize",
            icon=@ui_svg.svg_icon(
              svg_win_min(),
              size=16.0,
              color=win_color,
              follow_theme=false,
            ),
            width=32.0,
            height=32.0,
            style=win_btn_style,
            test_id="draw-win-min",
          ),
          @ui_dsl.window_control_button(
            @ui_protocol.WindowControl::Maximize,
            "Maximize",
            icon=@ui_svg.svg_icon(
              svg_win_max(),
              size=16.0,
              color=win_color,
              follow_theme=false,
            ),
            width=32.0,
            height=32.0,
            style=win_btn_style,
            test_id="draw-win-max",
          ),
          @ui_dsl.window_control_button(
            @ui_protocol.WindowControl::Close,
            "Close",
            icon=@ui_svg.svg_icon(
              svg_win_close(),
              size=16.0,
              color=win_color,
              follow_theme=false,
            ),
            width=32.0,
            height=32.0,
            style=win_btn_style,
            test_id="draw-win-close",
          ),
        ],
      ),
    )
    right_pills.push(win_pill)
  }

  let right_cluster = @ui_dsl.row(
    gap=8.0,
    align=@ui_protocol.Align::Center,
    children=right_pills,
  )

  @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Absolute,
    top=0.0,
    left=0.0,
    right=0.0,
    z_index=10,
    children=[
      @ui_dsl.window_drag_region(
        height=48.0,
        respect_safe_area=false,
        padding=@ui_protocol.Edge::only(
          top=8.0,
          right=12.0,
          bottom=0.0,
          left=12.0,
        ),
        align=@ui_protocol.Align::Start,
        justify=@ui_protocol.Justify::SpaceBetween,
        test_id="draw-top-strip",
        children=[undo_redo_pill, right_cluster],
      ),
    ],
  )
}

///|
/// Build Left Vertical Tool Rail (`left: 12`, vertically centered, `w: 40, r: 20`).
fn build_left_rail(state : DrawState) -> @ui_dsl.Node {
  // Shape button displays active shape icon + tiny bottom-right indicator dot
  let shape_corner_dot = @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Absolute,
    right=5.0,
    bottom=5.0,
    z_index=2,
    children=[
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(3.5),
          @ui_dsl.h(3.5),
          @ui_dsl.radius(1.0),
          @ui_dsl.bg(@ui_protocol.Color::rgba(242, 242, 244, 0.55)),
        ]),
      ),
    ],
  )
  let shape_btn = bind_click(
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(32.0),
        @ui_dsl.h(32.0),
        @ui_dsl.radius(16.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.bg_dyn(fn() {
          if state.mode.get() == DrawMode::Shape ||
            state.open_popover.get() == PopoverKind::Shape {
            @ui_protocol.Color::rgba(255, 255, 255, 0.17)
          } else {
            @ui_protocol.Color::rgba(255, 255, 255, 0.0)
          }
        }),
      ]),
      test_id="draw-mode-shape",
      children=[
        @ui_dsl.for_each(
          fn() { [state.shape.get()] },
          key=fn(s) { shape_id(s) },
          gap=0.0,
          fn(s) {
            @ui_svg.svg_icon(
              svg_shape_for(s),
              size=17.0,
              color=@ui_protocol.Color::rgba(242, 242, 244, 0.88),
              follow_theme=false,
            )
          },
        ),
        shape_corner_dot,
      ],
    ),
    "Shapes",
    fn() {
      if state.mode.peek() == DrawMode::Shape {
        state.toggle_popover(PopoverKind::Shape)
      } else {
        state.set_mode(DrawMode::Shape)
        state.toggle_popover(PopoverKind::Shape)
      }
    },
  )

  let sym_dot = @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Absolute,
    right=5.0,
    top=5.0,
    z_index=2,
    children=[
      @ui_dsl.show(fn() { state.symmetry.get() != SymmetryMode::Off }, fn() {
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(6.0),
            @ui_dsl.h(6.0),
            @ui_dsl.radius(3.0),
            @ui_dsl.bg(@ui_protocol.Color::hex(0x3B82F6U)),
            @ui_dsl.border(1.0, @ui_protocol.Color::hex(0x2A2A2DU)),
          ]),
        )
      }),
    ],
  )

  let rail_pill = absorb_canvas_events(
    @ui_dsl.column(
      style=glass_pill_style(state, radius_px=20.0, extra=[
        @ui_dsl.w(40.0),
        @ui_dsl.pad_xy(0.0, 4.0),
        @ui_dsl.gap(4.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      test_id="draw-tool-rail",
      children=[
        make_icon_btn(
          svg_lasso(),
          "Lasso select",
          "draw-mode-select",
          fn() { state.set_mode(DrawMode::Select) },
          active=fn() { state.mode.get() == DrawMode::Select },
        ),
        shape_btn,
        make_icon_btn(
          svg_eyedropper(),
          "Eyedropper",
          "draw-mode-eyedropper",
          fn() { state.set_mode(DrawMode::Eyedropper) },
          active=fn() { state.mode.get() == DrawMode::Eyedropper },
        ),
        make_icon_btn(
          svg_hand(),
          "Hand",
          "draw-mode-hand",
          fn() { state.set_mode(DrawMode::Hand) },
          active=fn() { state.mode.get() == DrawMode::Hand },
        ),
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(20.0),
            @ui_dsl.h(1.0),
            @ui_dsl.margin_xy(0.0, 2.0),
            @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.12)),
          ]),
        ),
        make_icon_btn(
          svg_mirror(),
          "Symmetry",
          "draw-symmetry-btn",
          fn() { state.toggle_popover(PopoverKind::Symmetry) },
          active=fn() { state.open_popover.get() == PopoverKind::Symmetry },
          badge=sym_dot,
        ),
      ],
    ),
  )

  @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Absolute,
    left=12.0,
    top=0.0,
    bottom=0.0,
    z_index=10,
    width=@ui_protocol.Size::Px(40.0),
    justify=@ui_protocol.Justify::Center,
    align=@ui_protocol.Align::Center,
    style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
    children=[rail_pill],
  )
}

///|
/// Build a single illustrated 28x72 dock tool button whose vertical rise animates
/// smoothly when selected, and whose RGBA nib/band artwork updates with active color.
fn build_dock_tool_btn(state : DrawState, tool : DrawTool) -> @ui_dsl.Node {
  let spec = tool_spec(tool)
  let init_tip = if tool == DrawTool::Eraser {
    @ui_protocol.Color::hex(0xD8B9BFU)
  } else {
    resolve_ui_color(state.color.peek(), state.dark.peek())
  }
  let init_sel = state.mode.peek() == DrawMode::Tool(tool)
  let init_band : @ui_protocol.Color? = if init_sel && tool != DrawTool::Smudge {
    Some(init_tip)
  } else {
    None
  }
  let init_rgba = render_tool_glyph_rgba(tool, init_tip, init_band)
  let glyph_img = @ui_dsl.image_rgba(
    init_rgba,
    img_width=56,
    img_height=144,
    width=@ui_protocol.Size::Px(28.0),
    height=@ui_protocol.Size::Px(72.0),
    radius=0.0,
  )

  // Re-render nib illustration whenever active color, theme, or selected state changes
  let _ = @ui_reactive.use_effect(fn() {
    let col_key = state.color.get()
    let is_dark = state.dark.get()
    let is_sel = state.mode.get() == DrawMode::Tool(tool)
    let tip = if tool == DrawTool::Eraser {
      @ui_protocol.Color::hex(0xD8B9BFU)
    } else {
      resolve_ui_color(col_key, is_dark)
    }
    let band : @ui_protocol.Color? = if is_sel && tool != DrawTool::Smudge {
      Some(tip)
    } else {
      None
    }
    let rgba = render_tool_glyph_rgba(tool, tip, band)
    let img_id = @ui_protocol.hash_rgba_image(56, 144, rgba)
    @ui_protocol.emit_set_image(glyph_img.id, img_id, 56, 144, rgba)
  })

  let btn = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(28.0),
      @ui_dsl.h(72.0),
      @ui_dsl.align(@ui_protocol.Align::End),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.animate(
        @ui_protocol.Transition::spring_duration(duration_s=0.18, bounce=0.22),
      ),
      @ui_dsl.transform_dyn(fn() {
        let sel = state.mode.get() == DrawMode::Tool(tool)
        let ty : Float = if sel { 11.0 } else { 25.0 }
        @ui_protocol.Transform2D::translate(0.0, ty)
      }),
    ]),
    test_id="draw-tool-\{spec.id}",
    children=[glyph_img],
  )
  bind_click(btn, spec.name, fn() { state.select_tool(tool) })
}

///|
/// Build a single 28x28 circular swatch inside a 34x34 frame with crisp double-ring
/// selection highlight (2px white ring + 1px dark pill gap + full 28px color disc).
fn build_color_swatch(
  state : DrawState,
  color_key : String,
  name : String,
  idx : Int32,
) -> @ui_dsl.Node {
  let inner = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(28.0),
      @ui_dsl.h(28.0),
      @ui_dsl.radius(14.0),
      @ui_dsl.bg_dyn(fn() { resolve_ui_color(color_key, state.dark.get()) }),
      @ui_dsl.border(1.0, @ui_protocol.Color::rgba(255, 255, 255, 0.18)),
    ]),
  )
  let ring = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(34.0),
      @ui_dsl.h(34.0),
      @ui_dsl.radius(17.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.border_dyn(fn() {
        if state.color.get() == color_key {
          (2.0, @ui_protocol.Color::hex(0xFFFFFFU))
        } else {
          (0.0, @ui_protocol.Color::rgba(0, 0, 0, 0.0))
        }
      }),
    ]),
    test_id="draw-swatch-\{idx}",
    children=[inner],
  )
  bind_click(ring, name, fn() { state.select_color(color_key) })
}

///|
/// Build the Bottom Floating Dock (`bottom: 16`, centered, `h: 80, r: 22, clip_overflow=true`).
fn build_bottom_dock(state : DrawState) -> @ui_dsl.Node {
  // 1. All 10 illustrated tools
  let tool_nodes : Array[@ui_dsl.Node] = []
  for t in all_draw_tools() {
    tool_nodes.push(build_dock_tool_btn(state, t))
  }
  let tools_row = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.h(80.0),
      @ui_dsl.gap(8.0),
      @ui_dsl.align(@ui_protocol.Align::End),
      @ui_dsl.pad_xy(2.0, 0.0),
    ]),
    test_id="draw-tools-row",
    children=tool_nodes,
  )

  let make_divider = fn() -> @ui_dsl.Node {
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(1.0),
        @ui_dsl.h(40.0),
        @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.12)),
      ]),
    )
  }

  // 2. 6 Circular swatches in 3x2 grid + Conic rainbow color wheel
  let sw = primary_swatches()
  let row1 = @ui_dsl.row(gap=2.0, align=@ui_protocol.Align::Center, children=[
    build_color_swatch(state, sw[0].0, sw[0].1, 0),
    build_color_swatch(state, sw[1].0, sw[1].1, 1),
    build_color_swatch(state, sw[2].0, sw[2].1, 2),
  ])
  let row2 = @ui_dsl.row(gap=2.0, align=@ui_protocol.Align::Center, children=[
    build_color_swatch(state, sw[3].0, sw[3].1, 3),
    build_color_swatch(state, sw[4].0, sw[4].1, 4),
    build_color_swatch(state, sw[5].0, sw[5].1, 5),
  ])
  let swatches_grid = @ui_dsl.column(gap=2.0, children=[row1, row2])

  let init_wheel_rgba = render_color_wheel_rgba(None, false)
  let wheel_img = @ui_dsl.image_rgba(
    init_wheel_rgba,
    img_width=56,
    img_height=56,
    width=@ui_protocol.Size::Px(28.0),
    height=@ui_protocol.Size::Px(28.0),
    radius=14.0,
  )
  let _ = @ui_reactive.use_effect(fn() {
    let col = state.color.get()
    let is_custom = !is_primary_swatch(col)
    let is_open = state.open_popover.get() == PopoverKind::Color
    let fill : @ui_protocol.Color? = if is_custom {
      Some(resolve_ui_color(col, state.dark.get()))
    } else {
      None
    }
    let rgba = render_color_wheel_rgba(fill, is_custom || is_open)
    let img_id = @ui_protocol.hash_rgba_image(56, 56, rgba)
    @ui_protocol.emit_set_image(wheel_img.id, img_id, 56, 56, rgba)
  })
  let wheel_btn = bind_click(
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(28.0),
        @ui_dsl.h(28.0),
        @ui_dsl.radius(14.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
      ]),
      test_id="draw-color-wheel",
      children=[wheel_img],
    ),
    "More colors",
    fn() { state.toggle_popover(PopoverKind::Color) },
  )

  let colors_section = @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
    swatches_grid, wheel_btn,
  ])

  // 3. Brush size indicator (56x64): dynamic dot preview + monospace size caption (`3.2`)
  let dot_node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.layout_dyn(fn() {
        let t = state.active_brush_tool()
        let spec = tool_spec(t)
        let sz = state.brush_size.get()
        let span = if spec.max_size - spec.min_size > 1.0 {
          spec.max_size - spec.min_size
        } else {
          1.0
        }
        let u = clamp_d((sz - spec.min_size) / span, 0.0, 1.0).sqrt()
        let d = Float::from_double(4.0 + u * 20.0)
        {
          ..@ui_protocol.LayoutStyle::empty(),
          width: Some(@ui_protocol.Size::Px(d)),
          height: Some(@ui_protocol.Size::Px(d)),
        }
      }),
      @ui_dsl.radius_dyn(fn() {
        let t = state.active_brush_tool()
        let spec = tool_spec(t)
        let sz = state.brush_size.get()
        let span = if spec.max_size - spec.min_size > 1.0 {
          spec.max_size - spec.min_size
        } else {
          1.0
        }
        let u = clamp_d((sz - spec.min_size) / span, 0.0, 1.0).sqrt()
        Float::from_double((4.0 + u * 20.0) * 0.5)
      }),
      @ui_dsl.bg_dyn(fn() {
        if state.active_brush_tool() == DrawTool::Eraser {
          @ui_protocol.Color::rgba(0, 0, 0, 0.0)
        } else {
          resolve_ui_color(state.color.get(), state.dark.get())
        }
      }),
      @ui_dsl.border_dyn(fn() {
        if state.active_brush_tool() == DrawTool::Eraser {
          (1.5, @ui_protocol.Color::rgba(242, 242, 244, 0.7))
        } else {
          (0.8, @ui_protocol.Color::rgba(255, 255, 255, 0.18))
        }
      }),
      @ui_dsl.opacity_dyn(fn() {
        if state.active_brush_tool() == DrawTool::Eraser {
          1.0
        } else {
          Float::from_double(clamp_d(state.brush_opacity.get(), 0.2, 1.0))
        }
      }),
    ]),
  )

  let brush_btn = bind_click(
    @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(56.0),
        @ui_dsl.h(64.0),
        @ui_dsl.radius(12.0),
        @ui_dsl.gap(4.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.bg_dyn(fn() {
          if state.open_popover.get() == PopoverKind::Brush {
            @ui_protocol.Color::rgba(255, 255, 255, 0.1)
          } else {
            @ui_protocol.Color::rgba(255, 255, 255, 0.0)
          }
        }),
      ]),
      test_id="draw-brush-btn",
      children=[
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(30.0),
            @ui_dsl.h(30.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
          ]),
          children=[dot_node],
        ),
        @ui_dsl.text_dyn(
          fn() { format_brush_size(state.brush_size.get()) },
          size=11.0,
          color=@ui_protocol.Color::rgba(242, 242, 244, 0.68),
          monospace=true,
          test_id="draw-brush-size-label",
        ),
      ],
    ),
    "Brush settings",
    fn() { state.toggle_popover(PopoverKind::Brush) },
  )

  let dock_pill = absorb_canvas_events(
    @ui_dsl.row(
      style=glass_pill_style(state, radius_px=22.0, extra=[
        @ui_dsl.h(80.0),
        @ui_dsl.pad_edge(
          @ui_protocol.Edge::only(top=0.0, right=14.0, bottom=0.0, left=18.0),
        ),
        @ui_dsl.gap(16.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.clip_overflow(enabled=true),
      ]),
      test_id="draw-bottom-dock",
      children=[
        tools_row,
        make_divider(),
        colors_section,
        make_divider(),
        brush_btn,
      ],
    ),
  )

  @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Absolute,
    left=0.0,
    right=0.0,
    bottom=16.0,
    z_index=10,
    height=@ui_protocol.Size::Px(80.0),
    justify=@ui_protocol.Justify::Center,
    align=@ui_protocol.Align::Center,
    style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
    children=[dock_pill],
  )
}

///|
/// Build Bottom-Right Zoom Pill (`right: 16, bottom: 16, h: 36, r: 18`).
fn build_zoom_pill(state : DrawState) -> @ui_dsl.Node {
  let zoom_reset_btn = bind_click(
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.min_width(@ui_protocol.Size::Px(52.0)),
        @ui_dsl.h(32.0),
        @ui_dsl.pad_xy(8.0, 0.0),
        @ui_dsl.radius(16.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
      ]),
      test_id="draw-zoom-reset",
      children=[
        @ui_dsl.text_dyn(
          fn() { "\{state.zoom_pct.get()}%" },
          size=12.0,
          color=@ui_protocol.Color::hex(0xF2F2F4U),
          monospace=true,
          test_id="draw-zoom-label",
        ),
      ],
    ),
    "Reset zoom 100%",
    fn() { state.zoom_reset_100() },
  )

  let pill = absorb_canvas_events(
    @ui_dsl.row(
      style=glass_pill_style(state, radius_px=18.0, extra=[
        @ui_dsl.h(36.0),
        @ui_dsl.pad_xy(2.0, 0.0),
        @ui_dsl.gap(2.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      test_id="draw-zoom-pill",
      children=[
        make_icon_btn(
          svg_minus(),
          "Zoom out",
          "draw-zoom-out",
          fn() { state.zoom_out() },
          icon_size=15.0,
        ),
        zoom_reset_btn,
        make_icon_btn(
          svg_plus(),
          "Zoom in",
          "draw-zoom-in",
          fn() { state.zoom_in() },
          icon_size=15.0,
        ),
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(1.0),
            @ui_dsl.h(18.0),
            @ui_dsl.margin_xy(2.0, 0.0),
            @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.12)),
          ]),
        ),
        make_icon_btn(
          svg_map(),
          "Navigator",
          "draw-navigator-btn",
          fn() { state.toggle_navigator() },
          active=fn() { state.navigator_open.get() },
          icon_size=16.0,
        ),
      ],
    ),
  )

  @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Absolute,
    right=16.0,
    bottom=16.0,
    z_index=10,
    children=[pill],
  )
}

///|
/// Build the 216x144 Navigator minimap card with `#3B82F6` viewport box and click-to-pan.
fn build_navigator_card(state : DrawState) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { state.navigator_open.get() }, fn() {
    state.sync_navigator_surface()
    let thumb = @ui_dsl.streaming_surface(
      surface_id=state.nav_surface_id,
      source_width=NAV_W,
      source_height=NAV_H,
      filter=@ui_protocol.FilterMode::Linear,
      width=@ui_protocol.Size::Px(216.0),
      height=@ui_protocol.Size::Px(144.0),
      radius=13.0,
      label="Navigator Minimap",
      test_id="draw-navigator-map",
    )
    let _ = @ui_reactive.use_effect(fn() {
      let _ = state.nav_rev.get()
      @ui_protocol.emit_set_streaming_surface(
        thumb.id,
        state.nav_surface_id,
        NAV_W,
        NAV_H,
        filter=@ui_protocol.FilterMode::Linear,
      )
    })
    let dragging : Ref[Bool] = Ref(false)
    let pan_to = fn(lx : Float, ly : Float) -> Unit {
      let wx = (lx.to_double() / NAV_W.to_double() - 0.5) * DOC_W.to_double()
      let wy = (ly.to_double() / NAV_H.to_double() - 0.5) * DOC_H.to_double()
      state.center_camera_on_world(wx, wy)
    }
    let h_down = @ui_protocol.register_handler(fn(ev) {
      match ev {
        @ui_protocol.EventFrame::Pointer(local_x~, local_y~, ..) => {
          dragging.val = true
          pan_to(local_x, local_y)
        }
        _ => ()
      }
    })
    let h_move = @ui_protocol.register_handler(fn(ev) {
      if dragging.val {
        match ev {
          @ui_protocol.EventFrame::Pointer(local_x~, local_y~, ..) =>
            pan_to(local_x, local_y)
          _ => ()
        }
      }
    })
    let h_up = @ui_protocol.register_handler(fn(_ev) { dragging.val = false })
    @ui_protocol.emit_bind_event(
      thumb.id,
      @ui_protocol.EventKind::PointerDown,
      h_down,
    )
    @ui_protocol.emit_bind_event(
      thumb.id,
      @ui_protocol.EventKind::PointerMove,
      h_move,
    )
    @ui_protocol.emit_bind_event(
      thumb.id,
      @ui_protocol.EventKind::PointerUp,
      h_up,
    )
    @ui_reactive.on_cleanup(fn() {
      @ui_protocol.unregister_handler(h_down)
      @ui_protocol.unregister_handler(h_move)
      @ui_protocol.unregister_handler(h_up)
    })
    @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      right=16.0,
      bottom=60.0,
      z_index=20,
      children=[
        @ui_dsl.row(
          style=glass_pill_style(state, radius_px=14.0, extra=[
            @ui_dsl.w(218.0),
            @ui_dsl.h(146.0),
            @ui_dsl.clip_overflow(enabled=true),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
          ]),
          test_id="draw-navigator-card",
          children=[thumb],
        ),
      ],
    )
  })
}

///|
fn make_popover_item(
  label : String,
  test_id : String,
  on_click : () -> Unit,
  icon_svg? : String,
  trailing? : String,
  danger~ : Bool = false,
) -> @ui_dsl.Node {
  let text_col = if danger {
    @ui_protocol.Color::hex(0xFF7A72U)
  } else {
    @ui_protocol.Color::hex(0xF2F2F4U)
  }
  let left_children : Array[@ui_dsl.Node] = []
  if icon_svg is Some(svg) {
    left_children.push(
      @ui_svg.svg_icon(
        svg,
        size=16.0,
        color=if danger {
          @ui_protocol.Color::hex(0xFF7A72U)
        } else {
          @ui_protocol.Color::rgba(242, 242, 244, 0.72)
        },
        follow_theme=false,
      ),
    )
  }
  left_children.push(@ui_dsl.text(label, size=13.0, color=text_col))
  let row_children : Array[@ui_dsl.Node] = [
    @ui_dsl.row(
      gap=10.0,
      align=@ui_protocol.Align::Center,
      children=left_children,
    ),
  ]
  if trailing is Some(t) {
    row_children.push(
      @ui_dsl.text(
        t,
        size=11.5,
        color=@ui_protocol.Color::rgba(242, 242, 244, 0.45),
        monospace=true,
      ),
    )
  }
  let item = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(34.0),
      @ui_dsl.pad_xy(10.0, 0.0),
      @ui_dsl.radius(10.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
    ]),
    test_id~,
    children=row_children,
  )
  bind_click(item, label, on_click)
}

///|
/// Build Layers Popover (`top: 54, right: 12, w: 280`).
fn build_layers_popover(state : DrawState) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { state.open_popover.get() == PopoverKind::Layers }, fn() {
    let list_node = @ui_dsl.for_each(
      fn() {
        let _ = state.layers_rev.get()
        // Display top-most layer first
        let ids : Array[String] = []
        let mut i = state.engine.layers.length() - 1
        while i >= 0 {
          ids.push(state.engine.layers[i].id)
          i = i - 1
        }
        ids
      },
      key=fn(id) { id },
      gap=4.0,
      fn(layer_id) {
        let eye_btn = bind_click(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(28.0),
              @ui_dsl.h(28.0),
              @ui_dsl.radius(8.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
            ]),
            test_id="draw-layer-vis-\{layer_id}",
            children=[
              @ui_dsl.show(
                fn() {
                  let _ = state.layers_rev.get()
                  match state.engine.layer_by_id(layer_id) {
                    Some(l) => l.visible
                    None => false
                  }
                },
                fallback=fn() {
                  @ui_svg.svg_icon(
                    svg_hidden(),
                    size=15.0,
                    color=@ui_protocol.Color::rgba(242, 242, 244, 0.4),
                    follow_theme=false,
                  )
                },
                fn() {
                  @ui_svg.svg_icon(
                    svg_eye(),
                    size=15.0,
                    color=@ui_protocol.Color::rgba(242, 242, 244, 0.85),
                    follow_theme=false,
                  )
                },
              ),
            ],
          ),
          "Toggle visibility",
          fn() { state.toggle_layer_visibility(layer_id) },
        )

        let row_node = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.h(36.0),
            @ui_dsl.pad_xy(6.0, 0.0),
            @ui_dsl.gap(8.0),
            @ui_dsl.radius(10.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
            @ui_dsl.bg_dyn(fn() {
              if state.active_layer_id.get() == layer_id {
                @ui_protocol.Color::rgba(255, 255, 255, 0.14)
              } else {
                @ui_protocol.Color::rgba(255, 255, 255, 0.03)
              }
            }),
          ]),
          test_id="draw-layer-row-\{layer_id}",
          children=[
            @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
              eye_btn,
              @ui_dsl.text_dyn(
                fn() {
                  let _ = state.layers_rev.get()
                  match state.engine.layer_by_id(layer_id) {
                    Some(l) => l.name
                    None => layer_id
                  }
                },
                size=13.0,
                color=@ui_protocol.Color::hex(0xF2F2F4U),
              ),
            ]),
            @ui_dsl.text_dyn(
              fn() {
                let _ = state.layers_rev.get()
                match state.engine.layer_by_id(layer_id) {
                  Some(l) => {
                    let pct = (l.opacity * 100.0 + 0.5).to_int()
                    if pct < 100 {
                      "\{pct}%"
                    } else if l.stroke_count > 0 {
                      "\{l.stroke_count}"
                    } else {
                      ""
                    }
                  }
                  None => ""
                }
              },
              size=11.0,
              color=@ui_protocol.Color::rgba(242, 242, 244, 0.45),
              monospace=true,
            ),
          ],
        )
        bind_click(row_node, "Select layer", fn() {
          state.select_layer(layer_id)
        })
      },
    )

    // Blend mode selector chips
    let blend_chips : Array[@ui_dsl.Node] = []
    for bm in all_blend_modes() {
      let chip = bind_click(
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.flex_grow(1.0),
            @ui_dsl.h(26.0),
            @ui_dsl.radius(8.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.bg_dyn(fn() {
              let _ = state.layers_rev.get()
              let active_bm = match state.engine.active_layer() {
                Some(l) => l.blend_mode
                None => LayerBlendMode::Normal
              }
              if active_bm == bm {
                @ui_protocol.Color::rgba(255, 255, 255, 0.18)
              } else {
                @ui_protocol.Color::rgba(255, 255, 255, 0.0)
              }
            }),
          ]),
          test_id="draw-blend-\{blend_mode_name(bm)}",
          children=[
            @ui_dsl.text(
              blend_mode_name(bm),
              size=11.0,
              color=@ui_protocol.Color::hex(0xF2F2F4U),
            ),
          ],
        ),
        blend_mode_name(bm),
        fn() { state.set_layer_blend_mode(state.engine.active_layer_id, bm) },
      )
      blend_chips.push(chip)
    }

    let opacity_slider = build_glass_slider(
      "Opacity",
      fn() {
        let _ = state.layers_rev.get()
        let op = match state.engine.active_layer() {
          Some(l) => l.opacity
          None => 1.0
        }
        "\{(op * 100.0 + 0.5).to_int()}%"
      },
      fn() {
        let _ = state.layers_rev.get()
        match state.engine.active_layer() {
          Some(l) => l.opacity
          None => 1.0
        }
      },
      fn(r) { state.set_layer_opacity(state.engine.active_layer_id, r) },
      track_w=252.0,
      test_id="draw-layer-opacity-slider",
    )

    let footer = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.pad_edge(
          @ui_protocol.Edge::only(top=8.0, right=2.0, bottom=0.0, left=2.0),
        ),
      ]),
      children=[
        bind_click(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.h(30.0),
              @ui_dsl.pad_xy(8.0, 0.0),
              @ui_dsl.gap(6.0),
              @ui_dsl.radius(9.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.08)),
            ]),
            test_id="draw-add-layer-btn",
            children=[
              @ui_svg.svg_icon(
                svg_plus(),
                size=15.0,
                color=@ui_protocol.Color::hex(0xF2F2F4U),
                follow_theme=false,
              ),
              @ui_dsl.text(
                "New layer",
                size=12.5,
                color=@ui_protocol.Color::hex(0xF2F2F4U),
              ),
            ],
          ),
          "New layer",
          fn() { state.add_layer() },
        ),
        @ui_dsl.row(gap=4.0, align=@ui_protocol.Align::Center, children=[
          make_icon_btn(
            svg_copy(),
            "Duplicate layer",
            "draw-dup-layer-btn",
            fn() { state.duplicate_active_layer() },
            icon_size=15.0,
            btn_size=28.0,
            btn_radius=8.0,
          ),
          make_icon_btn(
            svg_merge(),
            "Merge down",
            "draw-merge-layer-btn",
            fn() { state.merge_active_down() },
            disabled=fn() {
              let _ = state.layers_rev.get()
              state.engine.active_layer_index() < 1
            },
            icon_size=15.0,
            btn_size=28.0,
            btn_radius=8.0,
          ),
          make_icon_btn(
            svg_trash(),
            "Delete layer",
            "draw-del-layer-btn",
            fn() { state.delete_active_layer() },
            disabled=fn() {
              let _ = state.layers_rev.get()
              state.engine.layers.length() < 2
            },
            icon_size=15.0,
            btn_size=28.0,
            btn_radius=8.0,
          ),
        ]),
      ],
    )

    let panel = absorb_canvas_events(
      @ui_dsl.column(
        style=glass_pill_style(state, radius_px=16.0, extra=[
          @ui_dsl.w(280.0),
          @ui_dsl.pad(12.0),
          @ui_dsl.gap(10.0),
        ]),
        test_id="draw-layers-popover",
        children=[
          @ui_dsl.text(
            "LAYERS",
            size=11.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=@ui_protocol.Color::rgba(242, 242, 244, 0.5),
          ),
          list_node,
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad(2.0),
              @ui_dsl.gap(2.0),
              @ui_dsl.radius(10.0),
              @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.06)),
            ]),
            children=blend_chips,
          ),
          opacity_slider,
          footer,
        ],
      ),
    )

    @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      top=54.0,
      right=12.0,
      z_index=30,
      children=[panel],
    )
  })
}

///|
/// Build Brush Settings Popover (`bottom: 106`, centered-right, `w: 272`).
fn build_brush_popover(state : DrawState) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { state.open_popover.get() == PopoverKind::Brush }, fn() {
    let head = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      children=[
        @ui_dsl.text_dyn(
          fn() { tool_spec(state.active_brush_tool()).name },
          size=13.5,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=@ui_protocol.Color::hex(0xF2F2F4U),
        ),
        bind_click(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.h(26.0),
              @ui_dsl.pad_xy(8.0, 0.0),
              @ui_dsl.radius(8.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.08)),
            ]),
            test_id="draw-brush-reset-btn",
            children=[
              @ui_dsl.text(
                "Reset",
                size=12.0,
                color=@ui_protocol.Color::rgba(242, 242, 244, 0.8),
              ),
            ],
          ),
          "Reset brush",
          fn() { state.reset_brush_settings() },
        ),
      ],
    )

    let size_slider = build_glass_slider(
      "Size",
      fn() { format_brush_size(state.brush_size.get()) },
      fn() {
        let spec = tool_spec(state.active_brush_tool())
        let span = spec.max_size - spec.min_size
        if span <= 0.001 {
          0.5
        } else {
          clamp_d((state.brush_size.get() - spec.min_size) / span, 0.0, 1.0).sqrt()
        }
      },
      fn(r) {
        let spec = tool_spec(state.active_brush_tool_peek())
        let sz = spec.min_size + r * r * (spec.max_size - spec.min_size)
        state.set_brush_size(sz)
      },
      track_w=244.0,
      test_id="draw-brush-size-slider",
    )

    let opacity_slider = build_glass_slider(
      "Opacity",
      fn() { "\{(state.brush_opacity.get() * 100.0 + 0.5).to_int()}%" },
      fn() { clamp_d((state.brush_opacity.get() - 0.05) / 0.95, 0.0, 1.0) },
      fn(r) { state.set_brush_opacity(0.05 + r * 0.95) },
      track_w=244.0,
      test_id="draw-brush-opacity-slider",
    )

    let hardness_slider = build_glass_slider(
      "Hardness",
      fn() { "\{(state.brush_hardness.get() * 100.0 + 0.5).to_int()}%" },
      fn() { clamp_d(state.brush_hardness.get(), 0.0, 1.0) },
      fn(r) { state.set_brush_hardness(r) },
      track_w=244.0,
      test_id="draw-brush-hardness-slider",
    )

    let panel = absorb_canvas_events(
      @ui_dsl.column(
        style=glass_pill_style(state, radius_px=16.0, extra=[
          @ui_dsl.w(272.0),
          @ui_dsl.pad(14.0),
          @ui_dsl.gap(12.0),
        ]),
        test_id="draw-brush-popover",
        children=[head, size_slider, opacity_slider, hardness_slider],
      ),
    )

    @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      left=0.0,
      right=0.0,
      bottom=106.0,
      z_index=30,
      justify=@ui_protocol.Justify::Center,
      style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
      children=[
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(680.0),
            @ui_dsl.justify(@ui_protocol.Justify::End),
          ]),
          children=[panel],
        ),
      ],
    )
  })
}

///|
/// Build Color Palette Popover (`bottom: 106`, HSV swatch grid + recent colors + eyedropper).
fn build_color_popover(state : DrawState) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { state.open_popover.get() == PopoverKind::Color }, fn() {
    let grid_colors = popover_color_grid()
    let rows : Array[@ui_dsl.Node] = []
    let mut r = 0
    while r < 4 {
      let row_items : Array[@ui_dsl.Node] = []
      for c in 0..<6 {
        let hex = grid_colors[r * 6 + c]
        let chip = bind_click(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(28.0),
              @ui_dsl.h(28.0),
              @ui_dsl.radius(14.0),
              @ui_dsl.bg(resolve_ui_color(hex, true)),
              @ui_dsl.border_dyn(fn() {
                if state.color.get() == hex {
                  (2.0, @ui_protocol.Color::hex(0xFFFFFFU))
                } else {
                  (1.0, @ui_protocol.Color::rgba(255, 255, 255, 0.16))
                }
              }),
            ]),
            test_id="draw-color-chip-\{r * 6 + c}",
          ),
          hex,
          fn() { state.select_color(hex) },
        )
        row_items.push(chip)
      }
      rows.push(@ui_dsl.row(gap=10.0, children=row_items))
      r = r + 1
    }

    let recents_row = @ui_dsl.for_each(
      fn() { state.recents.get() },
      key=fn(c) { c },
      direction=@ui_protocol.Direction::Row,
      gap=8.0,
      fn(hex) {
        bind_click(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(22.0),
              @ui_dsl.h(22.0),
              @ui_dsl.radius(11.0),
              @ui_dsl.bg(resolve_ui_color(hex, true)),
              @ui_dsl.border(1.0, @ui_protocol.Color::rgba(255, 255, 255, 0.2)),
            ]),
          ),
          hex,
          fn() { state.select_color(hex) },
        )
      },
    )

    let sample_btn = bind_click(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(32.0),
          @ui_dsl.pad_xy(10.0, 0.0),
          @ui_dsl.gap(8.0),
          @ui_dsl.radius(10.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.08)),
        ]),
        test_id="draw-color-sample-btn",
        children=[
          @ui_svg.svg_icon(
            svg_eyedropper(),
            size=15.0,
            color=@ui_protocol.Color::hex(0xF2F2F4U),
            follow_theme=false,
          ),
          @ui_dsl.text(
            "Sample from canvas (I)",
            size=12.0,
            color=@ui_protocol.Color::hex(0xF2F2F4U),
          ),
        ],
      ),
      "Sample color",
      fn() {
        state.close_popover()
        state.set_mode(DrawMode::Eyedropper)
      },
    )

    let panel = absorb_canvas_events(
      @ui_dsl.column(
        style=glass_pill_style(state, radius_px=16.0, extra=[
          @ui_dsl.w(248.0),
          @ui_dsl.pad(14.0),
          @ui_dsl.gap(10.0),
        ]),
        test_id="draw-color-popover",
        children=[
          @ui_dsl.text(
            "PALETTE",
            size=11.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=@ui_protocol.Color::rgba(242, 242, 244, 0.5),
          ),
          @ui_dsl.column(gap=8.0, children=rows),
          @ui_dsl.text(
            "RECENT",
            size=11.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=@ui_protocol.Color::rgba(242, 242, 244, 0.5),
          ),
          recents_row,
          sample_btn,
        ],
      ),
    )

    @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      left=0.0,
      right=0.0,
      bottom=106.0,
      z_index=30,
      justify=@ui_protocol.Justify::Center,
      style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
      children=[
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(520.0),
            @ui_dsl.justify(@ui_protocol.Justify::End),
          ]),
          children=[panel],
        ),
      ],
    )
  })
}

///|
/// Build Symmetry Popover (`left: 62`, vertically centered, `w: 264`).
fn build_symmetry_popover(state : DrawState) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { state.open_popover.get() == PopoverKind::Symmetry }, fn() {
    let seg_btn = fn(
      label : String,
      tid : String,
      is_on : () -> Bool,
      on_click : () -> Unit,
      icon : String?,
    ) -> @ui_dsl.Node {
      let ch : Array[@ui_dsl.Node] = []
      if icon is Some(svg) {
        ch.push(
          @ui_svg.svg_icon(
            svg,
            size=15.0,
            color=@ui_protocol.Color::hex(0xF2F2F4U),
            follow_theme=false,
          ),
        )
      }
      ch.push(
        @ui_dsl.text(label, size=12.0, color=@ui_protocol.Color::hex(0xF2F2F4U)),
      )
      bind_click(
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.flex_grow(1.0),
            @ui_dsl.h(30.0),
            @ui_dsl.gap(5.0),
            @ui_dsl.radius(9.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.bg_dyn(fn() {
              if is_on() {
                @ui_protocol.Color::rgba(255, 255, 255, 0.18)
              } else {
                @ui_protocol.Color::rgba(255, 255, 255, 0.0)
              }
            }),
          ]),
          test_id=tid,
          children=ch,
        ),
        label,
        on_click,
      )
    }

    let segmented = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.pad(2.0),
        @ui_dsl.gap(2.0),
        @ui_dsl.radius(11.0),
        @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.06)),
      ]),
      children=[
        seg_btn(
          "Off",
          "draw-sym-off",
          fn() { state.symmetry.get() == SymmetryMode::Off },
          fn() { state.set_symmetry(SymmetryMode::Off) },
          None,
        ),
        seg_btn(
          "Mirror",
          "draw-sym-mirror",
          fn() { state.symmetry.get() == SymmetryMode::Mirror },
          fn() { state.set_symmetry(SymmetryMode::Mirror) },
          Some(svg_mirror()),
        ),
        seg_btn(
          "Radial",
          "draw-sym-radial",
          fn() {
            match state.symmetry.get() {
              Radial(..) => true
              _ => false
            }
          },
          fn() {
            state.set_symmetry(
              SymmetryMode::Radial(segments=6, mirror_each=true),
            )
          },
          Some(svg_radial()),
        ),
      ],
    )

    let radial_opts = @ui_dsl.show(
      fn() {
        match state.symmetry.get() {
          Radial(..) => true
          _ => false
        }
      },
      fn() {
        @ui_dsl.column(gap=8.0, children=[
          build_glass_slider(
            "Segments",
            fn() {
              match state.symmetry.get() {
                Radial(segments~, ..) => "\{segments}"
                _ => "6"
              }
            },
            fn() {
              match state.symmetry.get() {
                Radial(segments~, ..) => (segments - 2).to_double() / 10.0
                _ => 0.4
              }
            },
            fn(r) {
              let segs = clamp_i32((2.0 + r * 10.0 + 0.5).to_int(), 2, 12)
              let mir = match state.symmetry.peek() {
                Radial(mirror_each~, ..) => mirror_each
                _ => true
              }
              state.set_symmetry(
                SymmetryMode::Radial(segments=segs, mirror_each=mir),
              )
            },
            track_w=236.0,
            test_id="draw-sym-segments-slider",
          ),
          make_popover_item(
            "Mirror each segment",
            "draw-sym-kaleidoscope",
            fn() {
              match state.symmetry.peek() {
                Radial(segments~, mirror_each~) =>
                  state.set_symmetry(
                    SymmetryMode::Radial(segments~, mirror_each=!mirror_each),
                  )
                _ => ()
              }
            },
            icon_svg=svg_mirror(),
          ),
        ])
      },
    )

    let panel = absorb_canvas_events(
      @ui_dsl.column(
        style=glass_pill_style(state, radius_px=16.0, extra=[
          @ui_dsl.w(264.0),
          @ui_dsl.pad(12.0),
          @ui_dsl.gap(10.0),
        ]),
        test_id="draw-symmetry-popover",
        children=[
          @ui_dsl.text(
            "SYMMETRY",
            size=11.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=@ui_protocol.Color::rgba(242, 242, 244, 0.5),
          ),
          segmented,
          radial_opts,
          @ui_dsl.show(fn() { state.symmetry.get() != SymmetryMode::Off }, fn() {
            make_popover_item("Center on view", "draw-sym-center-btn", fn() {
              state.center_symmetry_on_view()
            })
          }),
        ],
      ),
    )

    @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      left=62.0,
      top=0.0,
      bottom=0.0,
      z_index=30,
      justify=@ui_protocol.Justify::Center,
      style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
      children=[panel],
    )
  })
}

///|
/// Build Shapes Popover (`left: 62`, vertically centered, `w: 300`).
fn build_shape_popover(state : DrawState) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { state.open_popover.get() == PopoverKind::Shape }, fn() {
    let items : Array[@ui_dsl.Node] = []
    for sh in all_shapes() {
      let btn = bind_click(
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.flex_grow(1.0),
            @ui_dsl.h(54.0),
            @ui_dsl.gap(4.0),
            @ui_dsl.radius(9.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.bg_dyn(fn() {
              if state.shape.get() == sh {
                @ui_protocol.Color::rgba(255, 255, 255, 0.18)
              } else {
                @ui_protocol.Color::rgba(255, 255, 255, 0.0)
              }
            }),
          ]),
          test_id="draw-shape-\{shape_id(sh)}",
          children=[
            @ui_svg.svg_icon(
              svg_shape_for(sh),
              size=18.0,
              color=@ui_protocol.Color::hex(0xF2F2F4U),
              follow_theme=false,
            ),
            @ui_dsl.text(
              shape_name(sh),
              size=11.0,
              color=@ui_protocol.Color::rgba(242, 242, 244, 0.85),
            ),
          ],
        ),
        shape_name(sh),
        fn() { state.select_shape(sh) },
      )
      items.push(btn)
    }

    let panel = absorb_canvas_events(
      @ui_dsl.column(
        style=glass_pill_style(state, radius_px=16.0, extra=[
          @ui_dsl.w(300.0),
          @ui_dsl.pad(10.0),
          @ui_dsl.gap(8.0),
        ]),
        test_id="draw-shape-popover",
        children=[
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad(2.0),
              @ui_dsl.gap(2.0),
              @ui_dsl.radius(11.0),
              @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.06)),
            ]),
            children=items,
          ),
          @ui_dsl.text(
            "Drag on the canvas to draw crisp vector-guided shapes.",
            size=11.5,
            color=@ui_protocol.Color::rgba(242, 242, 244, 0.55),
          ),
        ],
      ),
    )

    @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      left=62.0,
      top=0.0,
      bottom=0.0,
      z_index=30,
      justify=@ui_protocol.Justify::Center,
      style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
      children=[panel],
    )
  })
}

///|
/// Build More Menu Popover (`top: 54, right: 12, w: 244`):
/// Paper theme (Dark/Light), Paper Grid (Plain/Dots/Lines/Squares), Load Poppy Study, Clear Canvas, Shortcuts.
fn build_more_popover(state : DrawState) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { state.open_popover.get() == PopoverKind::More }, fn() {
    let theme_seg = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.pad(2.0),
        @ui_dsl.gap(2.0),
        @ui_dsl.radius(11.0),
        @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.06)),
      ]),
      children=[
        bind_click(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.h(30.0),
              @ui_dsl.radius(9.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.bg_dyn(fn() {
                if state.dark.get() {
                  @ui_protocol.Color::rgba(255, 255, 255, 0.18)
                } else {
                  @ui_protocol.Color::rgba(255, 255, 255, 0.0)
                }
              }),
            ]),
            test_id="draw-theme-dark",
            children=[
              @ui_dsl.text(
                "Dark paper",
                size=12.0,
                color=@ui_protocol.Color::hex(0xF2F2F4U),
              ),
            ],
          ),
          "Dark paper",
          fn() { state.set_dark(true) },
        ),
        bind_click(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.h(30.0),
              @ui_dsl.radius(9.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.bg_dyn(fn() {
                if !state.dark.get() {
                  @ui_protocol.Color::rgba(255, 255, 255, 0.18)
                } else {
                  @ui_protocol.Color::rgba(255, 255, 255, 0.0)
                }
              }),
            ]),
            test_id="draw-theme-light",
            children=[
              @ui_dsl.text(
                "Light paper",
                size=12.0,
                color=@ui_protocol.Color::hex(0xF2F2F4U),
              ),
            ],
          ),
          "Light paper",
          fn() { state.set_dark(false) },
        ),
      ],
    )

    let paper_btns : Array[@ui_dsl.Node] = []
    for p in all_papers() {
      paper_btns.push(
        bind_click(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.h(34.0),
              @ui_dsl.radius(9.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.bg_dyn(fn() {
                if state.paper.get() == p {
                  @ui_protocol.Color::rgba(255, 255, 255, 0.18)
                } else {
                  @ui_protocol.Color::rgba(255, 255, 255, 0.0)
                }
              }),
            ]),
            test_id="draw-paper-\{paper_id(p)}",
            children=[
              @ui_svg.svg_icon(
                svg_paper_icon(p),
                size=16.0,
                color=@ui_protocol.Color::hex(0xF2F2F4U),
                follow_theme=false,
              ),
            ],
          ),
          paper_name(p),
          fn() { state.set_paper(p) },
        ),
      )
    }
    let paper_seg = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.pad(2.0),
        @ui_dsl.gap(2.0),
        @ui_dsl.radius(11.0),
        @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.06)),
      ]),
      children=paper_btns,
    )

    let rule = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(1.0),
        @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.1)),
      ]),
    )

    let panel = absorb_canvas_events(
      @ui_dsl.column(
        style=glass_pill_style(state, radius_px=16.0, extra=[
          @ui_dsl.w(244.0),
          @ui_dsl.pad(10.0),
          @ui_dsl.gap(8.0),
        ]),
        test_id="draw-more-popover",
        children=[
          @ui_dsl.text(
            "PAPER",
            size=11.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=@ui_protocol.Color::rgba(242, 242, 244, 0.5),
          ),
          theme_seg,
          paper_seg,
          rule,
          make_popover_item(
            "Load Poppy Study",
            "draw-load-poppy-btn",
            fn() { state.load_poppy_study() },
            icon_svg=svg_flower(),
          ),
          make_popover_item(
            "Shortcuts",
            "draw-shortcuts-btn",
            fn() { state.open_popover.set(PopoverKind::Shortcuts) },
            icon_svg=svg_keyboard(),
            trailing="?",
          ),
          make_popover_item(
            "Clear Canvas",
            "draw-clear-canvas-btn",
            fn() { state.clear_canvas() },
            icon_svg=svg_trash(),
            danger=true,
          ),
        ],
      ),
    )

    @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      top=54.0,
      right=12.0,
      z_index=30,
      children=[panel],
    )
  })
}

///|
/// Build Recording Popover (`top: 54, right: 120, w: 248`).
fn build_recording_popover(state : DrawState) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { state.open_popover.get() == PopoverKind::Recording }, fn() {
    let toggle_btn = bind_click(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(34.0),
          @ui_dsl.radius(10.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.bg_dyn(fn() {
            if state.recording.get() {
              @ui_protocol.Color::hex(0xFF5A52U)
            } else {
              @ui_protocol.Color::hex(0xF2F2F4U)
            }
          }),
        ]),
        test_id="draw-record-toggle-btn",
        children=[
          @ui_dsl.text_dyn(
            fn() {
              if state.recording.get() {
                "Stop recording"
              } else {
                "Start recording"
              }
            },
            size=13.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=@ui_protocol.Color::hex(0x1C1C1EU),
          ),
        ],
      ),
      "Toggle recording",
      fn() { state.toggle_recording() },
    )

    let panel = absorb_canvas_events(
      @ui_dsl.column(
        style=glass_pill_style(state, radius_px=16.0, extra=[
          @ui_dsl.w(248.0),
          @ui_dsl.pad(14.0),
          @ui_dsl.gap(10.0),
        ]),
        test_id="draw-recording-popover",
        children=[
          @ui_dsl.text(
            "TIMELAPSE RECORDING",
            size=11.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=@ui_protocol.Color::rgba(242, 242, 244, 0.5),
          ),
          @ui_dsl.text_dyn(
            fn() {
              if state.recording.get() {
                "Live · \{format_record_time(state.recording_secs.get())} · \{state.recording_events.get()} strokes"
              } else {
                "Capture strokes and layer edits cleanly."
              }
            },
            size=12.0,
            color=@ui_protocol.Color::rgba(242, 242, 244, 0.72),
          ),
          toggle_btn,
        ],
      ),
    )

    @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      top=54.0,
      right=120.0,
      z_index=30,
      children=[panel],
    )
  })
}

///|
/// Build Export Popover (`top: 54, right: 48, w: 248`).
fn build_export_popover(state : DrawState) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { state.open_popover.get() == PopoverKind::Export }, fn() {
    let transparent_seg = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.pad(2.0),
        @ui_dsl.gap(2.0),
        @ui_dsl.radius(10.0),
        @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.06)),
      ]),
      children=[
        bind_click(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.h(28.0),
              @ui_dsl.radius(8.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.bg_dyn(fn() {
                if !state.export_transparent.get() {
                  @ui_protocol.Color::rgba(255, 255, 255, 0.18)
                } else {
                  @ui_protocol.Color::rgba(255, 255, 255, 0.0)
                }
              }),
            ]),
            test_id="draw-export-paper",
            children=[
              @ui_dsl.text(
                "With paper",
                size=12.0,
                color=@ui_protocol.Color::hex(0xF2F2F4U),
              ),
            ],
          ),
          "With paper",
          fn() { state.export_transparent.set(false) },
        ),
        bind_click(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.h(28.0),
              @ui_dsl.radius(8.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.bg_dyn(fn() {
                if state.export_transparent.get() {
                  @ui_protocol.Color::rgba(255, 255, 255, 0.18)
                } else {
                  @ui_protocol.Color::rgba(255, 255, 255, 0.0)
                }
              }),
            ]),
            test_id="draw-export-transparent",
            children=[
              @ui_dsl.text(
                "Transparent",
                size=12.0,
                color=@ui_protocol.Color::hex(0xF2F2F4U),
              ),
            ],
          ),
          "Transparent",
          fn() { state.export_transparent.set(true) },
        ),
      ],
    )

    let save_btn = bind_click(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(34.0),
          @ui_dsl.radius(10.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.bg(@ui_protocol.Color::hex(0xF2F2F4U)),
        ]),
        test_id="draw-export-save-btn",
        children=[
          @ui_dsl.text(
            "Save PNG (\{DOC_W}×\{DOC_H})",
            size=13.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=@ui_protocol.Color::hex(0x1C1C1EU),
          ),
        ],
      ),
      "Save PNG",
      fn() { let _ = state.trigger_export_png() },
    )

    let panel = absorb_canvas_events(
      @ui_dsl.column(
        style=glass_pill_style(state, radius_px=16.0, extra=[
          @ui_dsl.w(248.0),
          @ui_dsl.pad(14.0),
          @ui_dsl.gap(10.0),
        ]),
        test_id="draw-export-popover",
        children=[
          @ui_dsl.text(
            "EXPORT IMAGE",
            size=11.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=@ui_protocol.Color::rgba(242, 242, 244, 0.5),
          ),
          transparent_seg,
          save_btn,
        ],
      ),
    )

    @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      top=54.0,
      right=48.0,
      z_index=30,
      children=[panel],
    )
  })
}

///|
/// Build Keyboard Shortcuts reference sheet (`PopoverKind::Shortcuts`).
fn build_shortcuts_popover(state : DrawState) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { state.open_popover.get() == PopoverKind::Shortcuts }, fn() {
    let pairs : Array[(String, String)] = [
      ("Pen / Brush / Marker / Pencil", "P / B / M / N"),
      ("Eraser / Spray / Airbrush", "E / S / A"),
      ("Bucket / Lasso Fill / Smudge", "K / F / D"),
      ("Select / Shapes / Eyedropper / Hand", "L / U / I / H"),
      ("Undo / Redo", "Ctrl+Z / Ctrl+Shift+Z"),
      ("Brush Size", "[ / ]"),
      ("Symmetry / Paper Grid / Minimap", "Y / G / Shift+N"),
      ("Hold Pan / Hold Eyedropper", "Space / Alt"),
      ("Zoom 100%", "0"),
    ]
    let rows : Array[@ui_dsl.Node] = []
    for p in pairs {
      rows.push(
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
            @ui_dsl.align(@ui_protocol.Align::Center),
          ]),
          children=[
            @ui_dsl.text(
              p.0,
              size=12.0,
              color=@ui_protocol.Color::rgba(242, 242, 244, 0.85),
            ),
            @ui_dsl.text(
              p.1,
              size=11.5,
              color=@ui_protocol.Color::rgba(242, 242, 244, 0.55),
              monospace=true,
            ),
          ],
        ),
      )
    }
    let panel = absorb_canvas_events(
      @ui_dsl.column(
        style=glass_pill_style(state, radius_px=18.0, extra=[
          @ui_dsl.w(380.0),
          @ui_dsl.pad(18.0),
          @ui_dsl.gap(10.0),
        ]),
        test_id="draw-shortcuts-popover",
        children=[
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
              @ui_dsl.align(@ui_protocol.Align::Center),
            ]),
            children=[
              @ui_dsl.text(
                "Keyboard Shortcuts",
                size=14.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                color=@ui_protocol.Color::hex(0xF2F2F4U),
              ),
              bind_click(
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(28.0),
                    @ui_dsl.h(28.0),
                    @ui_dsl.radius(14.0),
                    @ui_dsl.align(@ui_protocol.Align::Center),
                    @ui_dsl.justify(@ui_protocol.Justify::Center),
                  ]),
                  test_id="draw-shortcuts-close",
                  children=[
                    @ui_svg.svg_icon(
                      svg_win_close(),
                      size=15.0,
                      color=@ui_protocol.Color::hex(0xF2F2F4U),
                      follow_theme=false,
                    ),
                  ],
                ),
                "Close shortcuts",
                fn() { state.close_popover() },
              ),
            ],
          ),
          @ui_dsl.column(gap=8.0, children=rows),
        ],
      ),
    )
    @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      top=0.0,
      right=0.0,
      bottom=0.0,
      left=0.0,
      z_index=35,
      align=@ui_protocol.Align::Center,
      justify=@ui_protocol.Justify::Center,
      style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
      children=[panel],
    )
  })
}

///|
/// Build transient floating toast notice above the bottom dock.
fn build_notice_toast(state : DrawState) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { state.notice.get().length() > 0 }, fn() {
    @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      left=0.0,
      right=0.0,
      bottom=106.0,
      z_index=25,
      justify=@ui_protocol.Justify::Center,
      style=@ui_dsl.Style::of([@ui_dsl.pointer_events_none()]),
      children=[
        @ui_dsl.row(
          style=glass_pill_style(state, radius_px=16.0, extra=[
            @ui_dsl.pad_xy(14.0, 8.0),
          ]),
          test_id="draw-notice-toast",
          children=[
            @ui_dsl.text_dyn(
              fn() { state.notice.get() },
              size=12.0,
              color=@ui_protocol.Color::hex(0xF2F2F4U),
            ),
          ],
        ),
      ],
    )
  })
}

///|
/// Build the flagship **Kaguya Draw** declarative application UI (100% pure MoonBit).
/// Faithfully replicates `skathi-draw` and `draw.png` with an infinite dotted multi-layer
/// canvas, 10 illustrated dock instruments, floating dark-glass pills, and popovers.
pub fn build_draw_app(
  state? : DrawState,
  frameless~ : Bool = true,
) -> @ui_dsl.Node {
  let st = match state {
    Some(s) => s
    None => DrawState::new()
  }
  let theme_sig = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())
  let _ = @ui_reactive.use_effect(fn() {
    if st.dark.get() {
      theme_sig.set(@ui_dsl.ThemeTokens::dark())
    } else {
      theme_sig.set(@ui_dsl.ThemeTokens::light())
    }
  })

  @ui_dsl.provide_theme(theme_sig, fn() {
    @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h_fill(),
        @ui_dsl.clip_overflow(enabled=true),
        @ui_dsl.bg_dyn(fn() {
          if st.dark.get() {
            @ui_protocol.Color::hex(0x1C1C1EU)
          } else {
            @ui_protocol.Color::hex(0xF7F5F0U)
          }
        }),
      ]),
      test_id="draw-root",
      children=[
        build_canvas_viewport(st),
        build_top_strip(st, frameless),
        build_left_rail(st),
        build_bottom_dock(st),
        build_zoom_pill(st),
        build_navigator_card(st),
        build_layers_popover(st),
        build_brush_popover(st),
        build_color_popover(st),
        build_symmetry_popover(st),
        build_shape_popover(st),
        build_more_popover(st),
        build_recording_popover(st),
        build_export_popover(st),
        build_shortcuts_popover(st),
        build_notice_toast(st),
      ],
    )
  })
}
