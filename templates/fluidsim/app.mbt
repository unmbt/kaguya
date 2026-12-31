///|
fn pill_fill() -> @ui_protocol.Color {
  @ui_protocol.Color::rgba(28, 28, 30, 0.91)
}

///|
fn pill_border() -> @ui_protocol.Color {
  @ui_protocol.Color::rgba(255, 255, 255, 0.12)
}

///|
fn pill_shadow() -> @ui_protocol.BoxShadow {
  @ui_protocol.BoxShadow::new(
    offset_y=12.0,
    blur=32.0,
    color=@ui_protocol.Color::rgba(0, 0, 0, 0.34),
  )
}

///|
fn active_fill() -> @ui_protocol.Color {
  @ui_protocol.Color::rgba(255, 255, 255, 0.15)
}

///|
fn transparent_color() -> @ui_protocol.Color {
  @ui_protocol.Color::rgba(0, 0, 0, 0.0)
}

///|
fn glass_pill_style(radius_px~ : Float = 18.0) -> Array[@ui_dsl.StyleProp] {
  [
    @ui_dsl.bg(pill_fill()),
    @ui_dsl.border(1.0, pill_border()),
    @ui_dsl.radius(radius_px),
    @ui_dsl.shadow(pill_shadow()),
    @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
  ]
}

///|
fn make_icon_button(
  label : String,
  svg : String,
  size~ : Float = 17.0,
  active_fn~ : () -> Bool = fn() { false },
  color~ : @ui_protocol.Color = @ui_protocol.Color::rgba(242, 242, 244, 0.88),
  test_id~ : String,
  on_press~ : () -> Unit,
) -> @ui_dsl.Node {
  let body = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(32.0),
      @ui_dsl.h(32.0),
      @ui_dsl.radius(16.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
      @ui_dsl.bg_dyn(fn() {
        if active_fn() {
          active_fill()
        } else {
          transparent_color()
        }
      }),
    ]),
    test_id~,
    children=[@ui_svg.svg_icon(svg, size~, color~, follow_theme=false)],
  )
  @ui_base.headless_button(body, label, on_press~)
}

///|
fn build_viewport(state : FluidSimState) -> @ui_dsl.Node {
  let viewport = @ui_dsl.streaming_surface(
    surface_id=state.surface_id,
    source_width=state.render_w,
    source_height=state.render_h,
    filter=@ui_protocol.FilterMode::Linear,
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.top(0.0),
      @ui_dsl.left(0.0),
      @ui_dsl.right(0.0),
      @ui_dsl.bottom(0.0),
      @ui_dsl.z_index(0),
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
    ]),
    label="Fluid simulation 3D viewport",
    test_id="fluidsim-viewport",
  )

  // Re-emit surface binding whenever frame_rev increments so CPU and GPU backends repaint cleanly.
  let _ = @ui_reactive.use_effect(fn() {
    let _ = state.frame_rev.get()
    @ui_protocol.emit_set_streaming_surface(
      viewport.id(),
      state.surface_id,
      state.render_w,
      state.render_h,
      filter=@ui_protocol.FilterMode::Linear,
    )
  })

  let handler = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::LayoutChanged(width~, height~, ..) => {
        if width > (1.0 : Float) {
          state.viewport_w = width
        }
        if height > (1.0 : Float) {
          state.viewport_h = height
        }
      }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        local_x~,
        local_y~,
        button~,
        modifiers~,
        ..
      ) => {
        state.close_popovers()
        let alt = (modifiers.to_int() & @ui_protocol.KEY_MOD_ALT.to_int()) != 0
        let eff_btn = if button == b'\x00' && alt { b'\x02' } else { button }
        state.pointer_down = true
        state.pointer_button = eff_btn
        state.pointer_x = local_x
        state.pointer_y = local_y
        state.last_drag_x = local_x
        state.last_drag_y = local_y
        if eff_btn == b'\x00' {
          let t = state.tool.peek()
          if t == ToolKind::Obstacle {
            state.apply_tool_at_screen(local_x, local_y, (0.02 : Float))
          } else if t != ToolKind::Orbit {
            state.apply_tool_at_screen(local_x, local_y, (0.028 : Float))
            state.step_simulation((0.014 : Float))
            state.render_frame()
          }
        }
      }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        local_x~,
        local_y~,
        modifiers~,
        ..
      ) =>
        if state.pointer_down {
          let dx = local_x - state.last_drag_x
          let dy = local_y - state.last_drag_y
          state.last_drag_x = local_x
          state.last_drag_y = local_y
          state.pointer_x = local_x
          state.pointer_y = local_y
          let shift = (modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()) !=
            0
          if state.pointer_button == b'\x01' ||
            (state.pointer_button == b'\x02' && shift) {
            state.pan_camera(dx, dy)
          } else if state.pointer_button == b'\x02' ||
            (
              state.pointer_button == b'\x00' &&
              state.tool.peek() == ToolKind::Orbit
            ) {
            state.orbit_camera(dx, dy)
          } else if state.pointer_button == b'\x00' {
            let t = state.tool.peek()
            if t != ToolKind::Orbit && t != ToolKind::Obstacle {
              state.apply_tool_at_screen(local_x, local_y, (0.024 : Float))
              state.step_simulation((0.012 : Float))
              state.render_frame()
            }
          }
        }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        ..
      ) => state.pointer_down = false
      @ui_protocol.EventFrame::Scroll(dy~, ..) => state.zoom_camera(dy)
      _ => ()
    }
  })

  @ui_protocol.emit_bind_event(
    viewport.id(),
    @ui_protocol.EventKind::PointerDown,
    handler,
  )
  @ui_protocol.emit_bind_event(
    viewport.id(),
    @ui_protocol.EventKind::PointerMove,
    handler,
  )
  @ui_protocol.emit_bind_event(
    viewport.id(),
    @ui_protocol.EventKind::PointerUp,
    handler,
  )
  @ui_protocol.emit_bind_event(
    viewport.id(),
    @ui_protocol.EventKind::Scroll,
    handler,
  )
  @ui_protocol.emit_bind_event(
    viewport.id(),
    @ui_protocol.EventKind::LayoutChanged,
    handler,
  )
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
  viewport
}

///|
fn build_scene_pill(state : FluidSimState) -> @ui_dsl.Node {
  let make_tab = fn(id : SceneId) -> @ui_dsl.Node {
    let txt = @ui_dsl.text(
      id.label(),
      size=13.0,
      weight=@ui_protocol.FontWeight::Medium,
      color=@ui_protocol.Color::rgba(242, 242, 244, 0.72),
    )
    @ui_dsl.bind_text_style(txt, fn() {
      let on = state.scene.get() == id
      {
        font_size: (13.0 : Float),
        weight: if on {
          @ui_protocol.FontWeight::Medium
        } else {
          @ui_protocol.FontWeight::Regular
        },
        color: if on {
          @ui_protocol.Color::hex(0xFFFFFFU)
        } else {
          @ui_protocol.Color::rgba(242, 242, 244, 0.72)
        },
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
    let btn = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.h(30.0),
        @ui_dsl.pad_xy(14.0, 0.0),
        @ui_dsl.radius(15.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
        @ui_dsl.bg_dyn(fn() {
          if state.scene.get() == id {
            active_fill()
          } else {
            transparent_color()
          }
        }),
      ]),
      test_id="fluidsim-scene-\{id.key()}",
      children=[txt],
    )
    @ui_base.headless_button(btn, "\{id.label()} scene", on_press=fn() {
      state.set_scene(id)
    })
  }

  let props = glass_pill_style(radius_px=18.0)
  props.push(@ui_dsl.h(36.0))
  props.push(@ui_dsl.pad_xy(3.0, 0.0))
  props.push(@ui_dsl.gap(2.0))
  props.push(@ui_dsl.align(@ui_protocol.Align::Center))
  @ui_dsl.row(style=@ui_dsl.Style::of(props), test_id="fluidsim-scene-pill", children=[
    make_tab(Water),
    make_tab(Slime),
    make_tab(Lava),
  ])
}

///|
fn build_transport_pill(state : FluidSimState) -> @ui_dsl.Node {
  let play_btn_body = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(32.0),
      @ui_dsl.h(32.0),
      @ui_dsl.radius(16.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
    ]),
    test_id="fluidsim-play-btn",
    children=[
      @ui_dsl.show(
        fn() { state.paused.get() },
        fallback=fn() {
          @ui_svg.svg_icon(
            svg_pause(),
            size=17.0,
            color=@ui_protocol.Color::rgba(242, 242, 244, 0.90),
            follow_theme=false,
          )
        },
        fn() {
          @ui_svg.svg_icon(
            svg_play(),
            size=17.0,
            color=@ui_protocol.Color::rgba(242, 242, 244, 0.90),
            follow_theme=false,
          )
        },
      ),
    ],
  )
  let play_btn = @ui_base.headless_button(play_btn_body, "Play or Pause", on_press=fn() {
    state.toggle_pause()
  })

  let step_btn = make_icon_button(
    "Step one frame",
    svg_step(),
    size=17.0,
    test_id="fluidsim-step-btn",
    on_press=fn() { state.step_once() },
  )
  let reset_btn = make_icon_button(
    "Reset scene",
    svg_reset(),
    size=17.0,
    test_id="fluidsim-reset-btn",
    on_press=fn() { state.reset_scene() },
  )

  let divider = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(1.0),
      @ui_dsl.h(18.0),
      @ui_dsl.margin_xy(4.0, 0.0),
      @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.12)),
    ]),
  )

  let bright = @ui_protocol.Color::hex(0xF2F2F4U)
  let muted = @ui_protocol.Color::rgba(242, 242, 244, 0.62)

  let telemetry_body = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.h(30.0),
      @ui_dsl.pad_xy(10.0, 0.0),
      @ui_dsl.radius(15.0),
      @ui_dsl.gap(11.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
      @ui_dsl.bg_dyn(fn() {
        if state.popover.get() == PopoverKind::Timings {
          @ui_protocol.Color::rgba(255, 255, 255, 0.10)
        } else {
          transparent_color()
        }
      }),
    ]),
    test_id="fluidsim-telemetry-btn",
    children=[
      @ui_dsl.row(gap=3.0, align=@ui_protocol.Align::Center, children=[
        @ui_dsl.text_dyn(
          fn() { "\{(state.fps.get() + (0.5 : Float)).to_int()}" },
          size=12.0,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=bright,
          monospace=true,
        ),
        @ui_dsl.text("fps", size=12.0, color=muted, monospace=true),
      ]),
      @ui_dsl.row(gap=3.0, align=@ui_protocol.Align::Center, children=[
        @ui_dsl.text("frame", size=12.0, color=muted, monospace=true),
        @ui_dsl.text_dyn(
          fn() { format_fixed_1(state.frame_ms.get()) },
          size=12.0,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=bright,
          monospace=true,
        ),
        @ui_dsl.text("ms", size=12.0, color=muted, monospace=true),
      ]),
      @ui_dsl.row(gap=3.0, align=@ui_protocol.Align::Center, children=[
        @ui_dsl.text("sim", size=12.0, color=muted, monospace=true),
        @ui_dsl.text_dyn(
          fn() { format_fixed_2(state.sim_ms.get()) },
          size=12.0,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=bright,
          monospace=true,
        ),
        @ui_dsl.text("ms", size=12.0, color=muted, monospace=true),
      ]),
      @ui_dsl.row(gap=3.0, align=@ui_protocol.Align::Center, children=[
        @ui_dsl.text_dyn(
          fn() { format_count(state.active_cells.get()) },
          size=12.0,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=bright,
          monospace=true,
        ),
        @ui_dsl.text("cells", size=12.0, color=muted, monospace=true),
      ]),
    ],
  )
  let telemetry_btn = @ui_base.headless_button(
    telemetry_body,
    "Toggle timing breakdown",
    on_press=fn() { state.toggle_popover(PopoverKind::Timings) },
  )

  let props = glass_pill_style(radius_px=18.0)
  props.push(@ui_dsl.h(36.0))
  props.push(
    @ui_dsl.pad_edge(
      @ui_protocol.Edge::only(top=0.0, right=4.0, bottom=0.0, left=2.0),
    ),
  )
  props.push(@ui_dsl.gap(2.0))
  props.push(@ui_dsl.align(@ui_protocol.Align::Center))
  @ui_dsl.row(
    style=@ui_dsl.Style::of(props),
    test_id="fluidsim-transport-pill",
    children=[play_btn, step_btn, reset_btn, divider, telemetry_btn],
  )
}

///|
fn build_right_pills(state : FluidSimState, frameless : Bool) -> @ui_dsl.Node {
  let debug_btn_body = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.h(30.0),
      @ui_dsl.pad_edge(
        @ui_protocol.Edge::only(top=0.0, right=9.0, bottom=0.0, left=8.0),
      ),
      @ui_dsl.radius(15.0),
      @ui_dsl.gap(6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
      @ui_dsl.bg_dyn(fn() {
        if state.popover.get() == PopoverKind::Debugger ||
          state.debug_view.get() != DebugView::Final {
          active_fill()
        } else {
          transparent_color()
        }
      }),
    ]),
    test_id="fluidsim-debugger-btn",
    children=[
      @ui_svg.svg_icon(
        svg_layers(),
        size=16.0,
        color=@ui_protocol.Color::rgba(242, 242, 244, 0.88),
        follow_theme=false,
      ),
      @ui_dsl.text_dyn(
        fn() { state.debug_view.get().label() },
        size=12.0,
        weight=@ui_protocol.FontWeight::Medium,
        color=@ui_protocol.Color::hex(0xF2F2F4U),
      ),
      @ui_svg.svg_icon(
        svg_down(),
        size=13.0,
        color=@ui_protocol.Color::rgba(242, 242, 244, 0.72),
        follow_theme=false,
      ),
    ],
  )
  let debug_btn = @ui_base.headless_button(debug_btn_body, "Frame debugger", on_press=fn() {
    state.toggle_popover(PopoverKind::Debugger)
  })

  let hdr_text = @ui_dsl.text(
    "HDR",
    size=12.0,
    weight=@ui_protocol.FontWeight::SemiBold,
    color=@ui_protocol.Color::rgba(242, 242, 244, 0.65),
  )
  @ui_dsl.bind_text_style(hdr_text, fn() {
    let on = state.hdr.get()
    {
      font_size: (12.0 : Float),
      weight: @ui_protocol.FontWeight::SemiBold,
      color: if on {
        @ui_protocol.Color::hex(0xFFD36BU)
      } else {
        @ui_protocol.Color::rgba(242, 242, 244, 0.65)
      },
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let hdr_body = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.h(30.0),
      @ui_dsl.pad_xy(10.0, 0.0),
      @ui_dsl.radius(15.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
      @ui_dsl.bg_dyn(fn() {
        if state.hdr.get() {
          active_fill()
        } else {
          transparent_color()
        }
      }),
    ]),
    test_id="fluidsim-hdr-btn",
    children=[hdr_text],
  )
  let hdr_btn = @ui_base.headless_button(hdr_body, "Toggle HDR", on_press=fn() {
    state.toggle_hdr()
  })

  let settings_btn = make_icon_button(
    "Settings",
    svg_sliders(),
    size=17.0,
    active_fn=fn() { state.panel_open.get() },
    test_id="fluidsim-settings-btn",
    on_press=fn() { state.toggle_panel() },
  )
  let shortcuts_btn = make_icon_button(
    "Shortcuts",
    svg_keyboard(),
    size=17.0,
    active_fn=fn() { state.popover.get() == PopoverKind::Shortcuts },
    test_id="fluidsim-shortcuts-btn",
    on_press=fn() { state.toggle_popover(PopoverKind::Shortcuts) },
  )

  let insp_props = glass_pill_style(radius_px=18.0)
  insp_props.push(@ui_dsl.h(36.0))
  insp_props.push(@ui_dsl.pad_xy(3.0, 0.0))
  insp_props.push(@ui_dsl.gap(2.0))
  insp_props.push(@ui_dsl.align(@ui_protocol.Align::Center))
  let inspector_pill = @ui_dsl.row(
    style=@ui_dsl.Style::of(insp_props),
    test_id="fluidsim-inspector-pill",
    children=[debug_btn, hdr_btn, settings_btn, shortcuts_btn],
  )

  if !frameless {
    return inspector_pill
  }

  let cap_color = @ui_protocol.Color::rgba(242, 242, 244, 0.78)
  let cap_btn_style = @ui_dsl.Style::of([
    @ui_dsl.radius(16.0),
    @ui_dsl.clear_bg(),
    @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
  ])
  let win_props = glass_pill_style(radius_px=18.0)
  win_props.push(@ui_dsl.h(36.0))
  win_props.push(@ui_dsl.pad_xy(2.0, 0.0))
  win_props.push(@ui_dsl.gap(1.0))
  win_props.push(@ui_dsl.align(@ui_protocol.Align::Center))
  let window_pill = @ui_dsl.row(
    style=@ui_dsl.Style::of(win_props),
    test_id="fluidsim-window-pill",
    children=[
      @ui_dsl.window_control_button(
        @ui_protocol.WindowControl::Minimize,
        "-",
        icon=@ui_svg.svg_icon(
          @ui_svg.icon_win_minimize(),
          size=11.0,
          color=cap_color,
          follow_theme=false,
        ),
        width=32.0,
        height=32.0,
        style=cap_btn_style,
        test_id="fluidsim-win-min",
      ),
      @ui_dsl.window_control_button(
        @ui_protocol.WindowControl::Maximize,
        "[]",
        icon=@ui_svg.svg_icon(
          @ui_svg.icon_win_maximize(),
          size=11.0,
          color=cap_color,
          follow_theme=false,
        ),
        width=32.0,
        height=32.0,
        style=cap_btn_style,
        test_id="fluidsim-win-max",
      ),
      @ui_dsl.window_control_button(
        @ui_protocol.WindowControl::Close,
        "X",
        icon=@ui_svg.svg_icon(
          @ui_svg.icon_win_close(),
          size=11.0,
          color=cap_color,
          follow_theme=false,
        ),
        width=32.0,
        height=32.0,
        style=cap_btn_style,
        test_id="fluidsim-win-close",
      ),
    ],
  )

  @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
    inspector_pill, window_pill,
  ])
}

///|
fn build_top_strip(state : FluidSimState, frameless : Bool) -> @ui_dsl.Node {
  let content_grid = @ui_dsl.grid(
    columns=[
      @ui_protocol.GridTrack::Fr(1.0),
      @ui_protocol.GridTrack::Auto,
      @ui_protocol.GridTrack::Fr(1.0),
    ],
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(36.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    children=[
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.justify(@ui_protocol.Justify::Start),
          @ui_dsl.align(@ui_protocol.Align::Center),
        ]),
        children=[build_scene_pill(state)],
      ),
      build_transport_pill(state),
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.justify(@ui_protocol.Justify::End),
          @ui_dsl.align(@ui_protocol.Align::Center),
        ]),
        children=[build_right_pills(state, frameless)],
      ),
    ],
  )

  @ui_dsl.window_drag_region(
    height=44.0,
    padding=@ui_protocol.Edge::only(top=6.0, right=8.0, bottom=0.0, left=8.0),
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.top(0.0),
      @ui_dsl.left(0.0),
      @ui_dsl.right(0.0),
      @ui_dsl.z_index(20),
    ]),
    test_id="fluidsim-top-strip",
    children=[content_grid],
  )
}

///|
fn build_tool_rail(state : FluidSimState) -> @ui_dsl.Node {
  let tools : Array[ToolKind] = [Orbit, Stir, Pull, Pour, Drain, Obstacle]
  let children : Array[@ui_dsl.Node] = []
  for t in tools {
    children.push(
      make_icon_button(
        "\{t.label()} (\{t.shortcut()})",
        svg_tool(t),
        size=17.0,
        active_fn=fn() { state.tool.get() == t },
        test_id="fluidsim-tool-\{t.key()}",
        on_press=fn() { state.set_tool(t) },
      ),
    )
  }
  children.push(
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(20.0),
        @ui_dsl.h(1.0),
        @ui_dsl.margin_xy(6.0, 4.0),
        @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.12)),
      ]),
    ),
  )
  children.push(
    make_icon_button(
      "Remove obstacles",
      svg_trash(),
      size=17.0,
      test_id="fluidsim-clear-obstacles",
      on_press=fn() { state.clear_obstacles() },
    ),
  )

  let props = glass_pill_style(radius_px=19.0)
  props.push(@ui_dsl.position(@ui_protocol.PositionMode::Absolute))
  props.push(@ui_dsl.left(8.0))
  props.push(@ui_dsl.top(268.0))
  props.push(@ui_dsl.z_index(18))
  props.push(@ui_dsl.w(38.0))
  props.push(@ui_dsl.pad(3.0))
  props.push(@ui_dsl.gap(2.0))
  props.push(@ui_dsl.align(@ui_protocol.Align::Center))
  @ui_dsl.column(
    style=@ui_dsl.Style::of(props),
    test_id="fluidsim-tool-rail",
    children~,
  )
}

///|
fn build_section_heading(title : String) -> @ui_dsl.Node {
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad_edge(
        @ui_protocol.Edge::only(top=8.0, right=6.0, bottom=2.0, left=6.0),
      ),
    ]),
    children=[
      @ui_dsl.text(
        title,
        size=10.5,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_protocol.Color::rgba(242, 242, 244, 0.48),
      ),
    ],
  )
}

///|
fn build_setting_slider(
  label : String,
  value_fn : () -> Float,
  min_val~ : Float,
  max_val~ : Float,
  fmt~ : (Float) -> String,
  test_id~ : String,
  on_change~ : (Float) -> Unit,
) -> @ui_dsl.Node {
  let track_w : Float = 264.0
  let fill = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.top(0.0),
      @ui_dsl.left(0.0),
      @ui_dsl.bottom(0.0),
      @ui_dsl.h(30.0),
      @ui_dsl.radius(9.0),
      @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.14)),
    ]),
  )
  @ui_dsl.bind_layout_style(fill, fn() {
    let v = value_fn()
    let frac = clamp_f(
      (v - min_val) / (max_val - min_val),
      (0.0 : Float),
      (1.0 : Float),
    )
    {
      ..@ui_protocol.LayoutStyle::empty(),
      position: Some(@ui_protocol.PositionMode::Absolute),
      top: Some(0.0),
      left: Some(0.0),
      width: Some(@ui_protocol.Size::Px(frac * track_w)),
      height: Some(@ui_protocol.Size::Px(30.0)),
    }
  })

  let row_node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(track_w),
      @ui_dsl.h(30.0),
      @ui_dsl.radius(9.0),
      @ui_dsl.clip_overflow(enabled=true),
      @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.06)),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.pad_xy(10.0, 0.0),
      @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
    ]),
    test_id~,
    children=[
      fill,
      @ui_dsl.text(
        label,
        size=12.0,
        color=@ui_protocol.Color::rgba(242, 242, 244, 0.86),
      ),
      @ui_dsl.text_dyn(
        fn() { fmt(value_fn()) },
        size=12.0,
        weight=@ui_protocol.FontWeight::Medium,
        color=@ui_protocol.Color::rgba(242, 242, 244, 0.92),
        monospace=true,
      ),
    ],
  )

  let dragging : Ref[Bool] = Ref(false)
  let apply_x = fn(lx : Float) {
    let frac = clamp_f(lx / track_w, (0.0 : Float), (1.0 : Float))
    on_change(min_val + frac * (max_val - min_val))
  }
  let handler = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        local_x~,
        ..
      ) => {
        dragging.val = true
        apply_x(local_x)
      }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        local_x~,
        ..
      ) => if dragging.val { apply_x(local_x) }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        ..
      ) => dragging.val = false
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        local_x~,
        ..
      ) => apply_x(local_x)
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    row_node.id(),
    @ui_protocol.EventKind::PointerDown,
    handler,
  )
  @ui_protocol.emit_bind_event(
    row_node.id(),
    @ui_protocol.EventKind::PointerMove,
    handler,
  )
  @ui_protocol.emit_bind_event(
    row_node.id(),
    @ui_protocol.EventKind::PointerUp,
    handler,
  )
  @ui_protocol.emit_bind_event(
    row_node.id(),
    @ui_protocol.EventKind::Click,
    handler,
  )
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
  row_node
}

///|
fn build_setting_switch(
  label : String,
  checked_fn : () -> Bool,
  test_id~ : String,
  on_toggle~ : () -> Unit,
) -> @ui_dsl.Node {
  let thumb = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(12.0),
      @ui_dsl.h(12.0),
      @ui_dsl.radius(6.0),
      @ui_dsl.bg(@ui_protocol.Color::hex(0xF2F2F4U)),
      @ui_dsl.transform_dyn(fn() {
        let tx : Float = if checked_fn() { 12.0 } else { 0.0 }
        @ui_protocol.Transform2D::translate(tx, 0.0)
      }),
    ]),
  )
  let track = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(28.0),
      @ui_dsl.h(16.0),
      @ui_dsl.radius(8.0),
      @ui_dsl.pad(2.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.bg_dyn(fn() {
        if checked_fn() {
          @ui_protocol.Color::hex(0x3D8BFFU)
        } else {
          @ui_protocol.Color::rgba(255, 255, 255, 0.18)
        }
      }),
    ]),
    children=[thumb],
  )
  let body = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(264.0),
      @ui_dsl.h(32.0),
      @ui_dsl.radius(10.0),
      @ui_dsl.pad_xy(10.0, 0.0),
      @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.06)),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
    ]),
    test_id~,
    children=[
      @ui_dsl.text(
        label,
        size=12.0,
        color=@ui_protocol.Color::rgba(242, 242, 244, 0.88),
      ),
      track,
    ],
  )
  @ui_base.headless_button(body, label, on_press=on_toggle)
}

///|
fn build_settings_panel(state : FluidSimState) -> @ui_dsl.Node {
  let make_tab_btn = fn(tab : SettingsTab) -> @ui_dsl.Node {
    let body = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.flex_grow(1.0),
        @ui_dsl.h(28.0),
        @ui_dsl.radius(9.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.bg_dyn(fn() {
          if state.settings_tab.get() == tab {
            active_fill()
          } else {
            transparent_color()
          }
        }),
      ]),
      test_id="fluidsim-settings-tab-\{tab.label()}",
      children=[
        @ui_dsl.text(
          tab.label(),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          color=@ui_protocol.Color::hex(0xF2F2F4U),
        ),
      ],
    )
    @ui_base.headless_button(body, "\{tab.label()} tab", on_press=fn() {
      state.settings_tab.set(tab)
    })
  }

  let make_qual_btn = fn(q : QualityLevel) -> @ui_dsl.Node {
    let body = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.flex_grow(1.0),
        @ui_dsl.h(26.0),
        @ui_dsl.radius(8.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.bg_dyn(fn() {
          if state.quality.get() == q {
            active_fill()
          } else {
            transparent_color()
          }
        }),
      ]),
      test_id="fluidsim-quality-\{q.label()}",
      children=[
        @ui_dsl.text(
          q.label(),
          size=11.5,
          color=@ui_protocol.Color::rgba(242, 242, 244, 0.88),
        ),
      ],
    )
    @ui_base.headless_button(body, "Quality \{q.label()}", on_press=fn() {
      state.set_quality(q)
    })
  }

  let fluid_tab_content = @ui_dsl.column(gap=4.0, children=[
    build_section_heading("QUALITY"),
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(264.0),
        @ui_dsl.pad(2.0),
        @ui_dsl.gap(2.0),
        @ui_dsl.radius(10.0),
        @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.05)),
      ]),
      children=[
        make_qual_btn(Low),
        make_qual_btn(Medium),
        make_qual_btn(High),
        make_qual_btn(Ultra),
      ],
    ),
    build_section_heading("SOLVER"),
    build_setting_slider(
      "Time scale",
      fn() { state.time_scale.get() },
      min_val=0.1,
      max_val=2.0,
      fmt=format_fixed_2,
      test_id="fluidsim-slider-timescale",
      on_change=fn(v) { state.time_scale.set(v) },
    ),
    build_setting_slider(
      "Gravity (m/s²)",
      fn() { state.gravity.get() },
      min_val=0.0,
      max_val=20.0,
      fmt=format_fixed_1,
      test_id="fluidsim-slider-gravity",
      on_change=fn(v) { state.gravity.set(v) },
    ),
    build_setting_slider(
      "Viscosity",
      fn() { state.viscosity.get() },
      min_val=0.0,
      max_val=1.6,
      fmt=format_fixed_2,
      test_id="fluidsim-slider-viscosity",
      on_change=fn(v) { state.viscosity.set(v) },
    ),
    build_section_heading("TOOLS & SOURCES"),
    build_setting_slider(
      "Tool radius (m)",
      fn() { state.tool_radius.get() },
      min_val=0.12,
      max_val=1.40,
      fmt=format_fixed_2,
      test_id="fluidsim-slider-tool-radius",
      on_change=fn(v) { state.tool_radius.set(v) },
    ),
    build_setting_slider(
      "Tool strength",
      fn() { state.tool_strength.get() },
      min_val=0.1,
      max_val=2.5,
      fmt=format_fixed_2,
      test_id="fluidsim-slider-tool-strength",
      on_change=fn(v) { state.tool_strength.set(v) },
    ),
    build_setting_switch(
      "Emitter",
      fn() { state.emitter_on.get() },
      test_id="fluidsim-switch-emitter",
      on_toggle=fn() { state.emitter_on.update(fn(v) { !v }) },
    ),
    build_setting_switch(
      "Wave paddle",
      fn() { state.waves_on.get() },
      test_id="fluidsim-switch-waves",
      on_toggle=fn() { state.waves_on.update(fn(v) { !v }) },
    ),
  ])

  let surface_tab_content = @ui_dsl.column(gap=4.0, children=[
    build_section_heading("OPTICAL SURFACE"),
    build_setting_slider(
      "Foam & spray",
      fn() { state.foam_amount.get() },
      min_val=0.0,
      max_val=2.2,
      fmt=format_fixed_2,
      test_id="fluidsim-slider-foam",
      on_change=fn(v) {
        state.foam_amount.set(v)
        state.dirty_render = true
        state.render_frame()
      },
    ),
    build_setting_slider(
      "Caustics",
      fn() { state.caustics_amount.get() },
      min_val=0.0,
      max_val=3.0,
      fmt=format_fixed_2,
      test_id="fluidsim-slider-caustics",
      on_change=fn(v) {
        state.caustics_amount.set(v)
        state.dirty_render = true
        state.render_frame()
      },
    ),
    build_setting_slider(
      "Refraction",
      fn() { state.refraction_amount.get() },
      min_val=0.0,
      max_val=2.0,
      fmt=format_fixed_2,
      test_id="fluidsim-slider-refraction",
      on_change=fn(v) {
        state.refraction_amount.set(v)
        state.dirty_render = true
        state.render_frame()
      },
    ),
    build_section_heading("LIGHTING"),
    build_setting_switch(
      "Sun shadows",
      fn() { state.sun_shadows.get() },
      test_id="fluidsim-switch-shadows",
      on_toggle=fn() {
        state.sun_shadows.update(fn(v) { !v })
        state.dirty_render = true
        state.render_frame()
      },
    ),
  ])

  let post_tab_content = @ui_dsl.column(gap=4.0, children=[
    build_section_heading("POST PROCESSING"),
    build_setting_slider(
      "Exposure",
      fn() { state.exposure.get() },
      min_val=0.4,
      max_val=2.2,
      fmt=format_fixed_2,
      test_id="fluidsim-slider-exposure",
      on_change=fn(v) {
        state.exposure.set(v)
        state.dirty_render = true
        state.render_frame()
      },
    ),
    build_setting_slider(
      "Specular bloom",
      fn() { state.bloom_amount.get() },
      min_val=0.0,
      max_val=2.0,
      fmt=format_fixed_2,
      test_id="fluidsim-slider-bloom",
      on_change=fn(v) {
        state.bloom_amount.set(v)
        state.dirty_render = true
        state.render_frame()
      },
    ),
    build_setting_switch(
      "HDR tone output",
      fn() { state.hdr.get() },
      test_id="fluidsim-switch-hdr",
      on_toggle=fn() { state.toggle_hdr() },
    ),
  ])

  @ui_dsl.show(fn() { state.panel_open.get() }, fn() {
    let props = glass_pill_style(radius_px=16.0)
    props.push(@ui_dsl.position(@ui_protocol.PositionMode::Absolute))
    props.push(@ui_dsl.right(8.0))
    props.push(@ui_dsl.top(50.0))
    props.push(@ui_dsl.bottom(8.0))
    props.push(@ui_dsl.z_index(24))
    props.push(@ui_dsl.w(288.0))
    props.push(@ui_dsl.pad(10.0))
    props.push(@ui_dsl.gap(6.0))
    @ui_dsl.column(
      style=@ui_dsl.Style::of(props),
      test_id="fluidsim-settings-panel",
      children=[
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(264.0),
            @ui_dsl.pad(2.0),
            @ui_dsl.gap(2.0),
            @ui_dsl.radius(11.0),
            @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.05)),
          ]),
          children=[
            make_tab_btn(Fluid),
            make_tab_btn(Surface),
            make_tab_btn(Post),
          ],
        ),
        @ui_dsl.show(fn() { state.settings_tab.get() == SettingsTab::Fluid }, fn() {
          fluid_tab_content
        }),
        @ui_dsl.show(
          fn() { state.settings_tab.get() == SettingsTab::Surface },
          fn() { surface_tab_content },
        ),
        @ui_dsl.show(fn() { state.settings_tab.get() == SettingsTab::Post }, fn() {
          post_tab_content
        }),
      ],
    )
  })
}

///|
fn build_debugger_popover(state : FluidSimState) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { state.popover.get() == PopoverKind::Debugger }, fn() {
    let menu_items : Array[@ui_dsl.Node] = []
    let views = all_debug_views()
    for i in 0..<views.length() {
      let v = views[i]
      if i == 1 {
        menu_items.push(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(216.0),
              @ui_dsl.h(1.0),
              @ui_dsl.margin_xy(8.0, 4.0),
              @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.09)),
            ]),
          ),
        )
      }
      let item_body = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(232.0),
          @ui_dsl.h(30.0),
          @ui_dsl.pad_xy(10.0, 0.0),
          @ui_dsl.radius(9.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
          @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
          @ui_dsl.bg_dyn(fn() {
            if state.debug_view.get() == v {
              @ui_protocol.Color::rgba(255, 255, 255, 0.12)
            } else {
              transparent_color()
            }
          }),
        ]),
        test_id="fluidsim-debug-\{v.key()}",
        children=[
          @ui_dsl.text(
            v.label(),
            size=12.0,
            color=@ui_protocol.Color::hex(0xF2F2F4U),
          ),
          @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
            @ui_dsl.text(
              v.kind_tag(),
              size=11.0,
              color=@ui_protocol.Color::rgba(242, 242, 244, 0.42),
            ),
            @ui_dsl.show(fn() { state.debug_view.get() == v }, fn() {
              @ui_svg.svg_icon(
                svg_check(),
                size=14.0,
                color=@ui_protocol.Color::hex(0xFFFFFFU),
                follow_theme=false,
              )
            }),
          ]),
        ],
      )
      menu_items.push(
        @ui_base.headless_button(item_body, "View \{v.label()}", on_press=fn() {
          state.set_debug_view(v)
        }),
      )
    }

    let menu_col = @ui_dsl.column(
      style=@ui_dsl.Style::of([@ui_dsl.w(232.0), @ui_dsl.gap(2.0)]),
      children=menu_items,
    )

    let timing_col = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(244.0),
        @ui_dsl.pad_edge(
          @ui_protocol.Edge::only(top=4.0, right=6.0, bottom=6.0, left=6.0),
        ),
        @ui_dsl.gap(4.0),
      ]),
      children=[
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(232.0),
            @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
            @ui_dsl.pad_xy(6.0, 2.0),
          ]),
          children=[
            @ui_dsl.text(
              "TIME BY STAGE",
              size=10.5,
              weight=@ui_protocol.FontWeight::SemiBold,
              color=@ui_protocol.Color::rgba(242, 242, 244, 0.48),
            ),
            @ui_dsl.text_dyn(
              fn() {
                let mut sum : Float = 0.0
                for s in state.stage_timings.get() {
                  sum = sum + s.ms
                }
                "\{format_fixed_2(sum)} ms"
              },
              size=11.0,
              color=@ui_protocol.Color::rgba(242, 242, 244, 0.72),
              monospace=true,
            ),
          ],
        ),
        @ui_dsl.for_each(
          fn() { state.stage_timings.get() },
          key=fn(st) { st.name },
          gap=4.0,
          fn(st) {
            let bar_w = clamp_f(
                st.ms / (6.0 : Float),
                (0.05 : Float),
                (1.0 : Float),
              ) *
              (220.0 : Float)
            @ui_dsl.column(
              style=@ui_dsl.Style::of([
                @ui_dsl.w(232.0),
                @ui_dsl.pad_xy(6.0, 2.0),
                @ui_dsl.gap(3.0),
              ]),
              children=[
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(220.0),
                    @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                  ]),
                  children=[
                    @ui_dsl.text(
                      st.name,
                      size=11.5,
                      color=@ui_protocol.Color::rgba(242, 242, 244, 0.84),
                    ),
                    @ui_dsl.text(
                      format_fixed_2(st.ms),
                      size=11.5,
                      color=@ui_protocol.Color::rgba(242, 242, 244, 0.62),
                      monospace=true,
                    ),
                  ],
                ),
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(bar_w),
                    @ui_dsl.h(2.5),
                    @ui_dsl.radius(1.25),
                    @ui_dsl.bg(@ui_protocol.Color::rgba(91, 140, 255, 0.75)),
                  ]),
                ),
              ],
            )
          },
        ),
      ],
    )

    let props = glass_pill_style(radius_px=16.0)
    props.push(@ui_dsl.position(@ui_protocol.PositionMode::Absolute))
    props.push(@ui_dsl.right(128.0))
    props.push(@ui_dsl.top(48.0))
    props.push(@ui_dsl.z_index(26))
    props.push(@ui_dsl.w(498.0))
    props.push(@ui_dsl.pad(6.0))
    props.push(@ui_dsl.gap(4.0))
    props.push(@ui_dsl.align(@ui_protocol.Align::Start))
    @ui_dsl.row(
      style=@ui_dsl.Style::of(props),
      test_id="fluidsim-debugger-popover",
      children=[
        menu_col,
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(1.0),
            @ui_dsl.h(216.0),
            @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.10)),
          ]),
        ),
        timing_col,
      ],
    )
  })
}

///|
fn build_shortcuts_popover(state : FluidSimState) -> @ui_dsl.Node {
  let rows : Array[(String, String)] = [
    ("Tools", "1 - 6"),
    ("Water, slime, lava", "Ctrl+1 - 3"),
    ("Pause", "Space"),
    ("Step one frame", "S"),
    ("Reset the scene", "R"),
    ("Tool radius", "[  ]"),
    ("Settings", "Tab"),
    ("Next, prev debug view", "F  Shift+F"),
    ("HDR output", "H"),
    ("Orbit with any tool", "Right drag"),
    ("Pan", "Middle drag"),
    ("Zoom", "Wheel"),
  ]
  @ui_dsl.show(fn() { state.popover.get() == PopoverKind::Shortcuts }, fn() {
    let items : Array[@ui_dsl.Node] = [build_section_heading("SHORTCUTS")]
    for pair in rows {
      items.push(
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(244.0),
            @ui_dsl.pad_xy(8.0, 3.0),
            @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
          ]),
          children=[
            @ui_dsl.text(
              pair.0,
              size=12.0,
              color=@ui_protocol.Color::rgba(242, 242, 244, 0.84),
            ),
            @ui_dsl.text(
              pair.1,
              size=11.5,
              color=@ui_protocol.Color::rgba(242, 242, 244, 0.52),
              monospace=true,
            ),
          ],
        ),
      )
    }
    let props = glass_pill_style(radius_px=16.0)
    props.push(@ui_dsl.position(@ui_protocol.PositionMode::Absolute))
    props.push(@ui_dsl.right(8.0))
    props.push(@ui_dsl.top(48.0))
    props.push(@ui_dsl.z_index(26))
    props.push(@ui_dsl.w(260.0))
    props.push(@ui_dsl.pad(8.0))
    props.push(@ui_dsl.gap(2.0))
    @ui_dsl.column(
      style=@ui_dsl.Style::of(props),
      test_id="fluidsim-shortcuts-popover",
      children=items,
    )
  })
}

///|
fn build_timings_popover(state : FluidSimState) -> @ui_dsl.Node {
  @ui_dsl.show(fn() { state.popover.get() == PopoverKind::Timings }, fn() {
    let props = glass_pill_style(radius_px=16.0)
    props.push(@ui_dsl.position(@ui_protocol.PositionMode::Absolute))
    props.push(@ui_dsl.left(508.0))
    props.push(@ui_dsl.top(48.0))
    props.push(@ui_dsl.z_index(26))
    props.push(@ui_dsl.w(264.0))
    props.push(@ui_dsl.pad(8.0))
    props.push(@ui_dsl.gap(3.0))
    @ui_dsl.column(
      style=@ui_dsl.Style::of(props),
      test_id="fluidsim-timings-popover",
      children=[
        build_section_heading("TIME BY STAGE"),
        @ui_dsl.for_each(
          fn() { state.stage_timings.get() },
          key=fn(st) { st.name },
          gap=2.0,
          fn(st) {
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w(246.0),
                @ui_dsl.pad_xy(8.0, 3.0),
                @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
              ]),
              children=[
                @ui_dsl.text(
                  st.name,
                  size=12.0,
                  color=@ui_protocol.Color::rgba(242, 242, 244, 0.84),
                ),
                @ui_dsl.text(
                  "\{format_fixed_2(st.ms)} ms",
                  size=12.0,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  color=@ui_protocol.Color::hex(0xF2F2F4U),
                  monospace=true,
                ),
              ],
            )
          },
        ),
      ],
    )
  })
}

///|
/// Build the full Kaguya FluidSim application tree.
pub fn build_fluidsim_app(
  state~ : FluidSimState,
  frameless~ : Bool = true,
) -> @ui_dsl.Node {
  let theme_sig = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())
  @ui_dsl.provide_theme(theme_sig, fn() {
    @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h_fill(),
        @ui_dsl.bg(@ui_protocol.Color::hex(0x0B0D10U)),
        @ui_dsl.clip_overflow(enabled=true),
      ]),
      test_id="fluidsim-root",
      children=[
        build_viewport(state),
        build_top_strip(state, frameless),
        build_tool_rail(state),
        build_debugger_popover(state),
        build_shortcuts_popover(state),
        build_timings_popover(state),
        build_settings_panel(state),
      ],
    )
  })
}
