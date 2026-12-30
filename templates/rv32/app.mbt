///|
/// Flagship Kaguya RV32 Workbench declarative UI (`1200x880`, frameless CRT
/// bezel + live RV32IM inspector), faithfully matching `rv32.png`.

///|
fn col_back() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0x111214U)
}

///|
fn col_panel() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0x17191CU)
}

///|
fn col_raised() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0x202328U)
}

///|
fn col_line() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0x2E333BU)
}

///|
fn col_text() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0xDCDFE4U)
}

///|
fn col_muted() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0x858C98U)
}

///|
fn col_accent() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0xF2B33DU)
}

///|
fn col_warn() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0xE8C46AU)
}

///|
fn col_ink() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0x15110AU)
}

///|
fn col_bezel() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(0x050506U)
}

///|
fn col_transparent() -> @ui_protocol.Color {
  @ui_protocol.Color::rgba(0, 0, 0, 0.0)
}

///|
fn mono_style(
  size : Float,
  color : @ui_protocol.Color,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
) -> @ui_protocol.TextStyle {
  {
    font_size: size,
    weight,
    color,
    align: @ui_protocol.TextAlign::Left,
    monospace: true,
  }
}

///|
fn build_titlebar(frameless : Bool) -> @ui_dsl.Node {
  let brand = @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.bg(col_accent()),
        @ui_dsl.radius(4.0),
        @ui_dsl.pad_xy(7.0, 2.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      children=[
        @ui_dsl.text(
          "RV32",
          size=12.0,
          weight=@ui_protocol.FontWeight::Bold,
          color=col_ink(),
          monospace=true,
        ),
      ],
    ),
    @ui_dsl.text(
      "WORKBENCH",
      size=11.0,
      weight=@ui_protocol.FontWeight::Regular,
      color=col_muted(),
      monospace=true,
    ),
  ])
  if !frameless {
    return @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(40.0),
        @ui_dsl.bg(col_panel()),
        @ui_dsl.pad_edge(
          @ui_protocol.Edge::only(top=0.0, right=16.0, bottom=0.0, left=16.0),
        ),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      ]),
      test_id="rv32-titlebar",
      children=[brand],
    )
  }
  @ui_dsl.window_drag_region(
    height=40.0,
    bg=col_panel(),
    padding=@ui_protocol.Edge::only(top=0.0, right=0.0, bottom=0.0, left=16.0),
    justify=@ui_protocol.Justify::SpaceBetween,
    test_id="rv32-titlebar",
    children=[
      brand,
      @ui_svg.win11_window_controls(
        color=col_muted(),
        width=46.0,
        height=40.0,
        test_id_prefix="rv32-win",
      ),
    ],
  )
}

///|
fn build_control_button(
  label_fn : () -> String,
  active_fn : () -> Bool,
  a11y_label : String,
  test_id : String,
  width_px~ : Float? = None,
  on_press : () -> Unit,
) -> @ui_dsl.Node {
  let label_node = @ui_dsl.text_dyn(
    label_fn,
    size=12.5,
    weight=@ui_protocol.FontWeight::Medium,
    color=col_text(),
    monospace=true,
  )
  @ui_dsl.bind_text_style(label_node, fn() {
    if active_fn() {
      mono_style(12.5, col_ink(), weight=@ui_protocol.FontWeight::SemiBold)
    } else {
      mono_style(12.5, col_text(), weight=@ui_protocol.FontWeight::Regular)
    }
  })
  let props : Array[@ui_dsl.StyleProp] = [
    @ui_dsl.h(28.0),
    @ui_dsl.radius(6.0),
    @ui_dsl.align(@ui_protocol.Align::Center),
    @ui_dsl.justify(@ui_protocol.Justify::Center),
    @ui_dsl.bg_dyn(fn() {
      if active_fn() {
        col_accent()
      } else {
        col_raised()
      }
    }),
    @ui_dsl.border_dyn(fn() {
      if active_fn() {
        ((1.0 : Float), col_accent())
      } else {
        ((1.0 : Float), col_line())
      }
    }),
  ]
  match width_px {
    Some(w) => props.push(@ui_dsl.w(w))
    None => props.push(@ui_dsl.pad_xy(12.0, 0.0))
  }
  let btn_box = @ui_dsl.row(style=@ui_dsl.Style::of(props), test_id~, children=[
    label_node,
  ])
  @ui_base.headless_button(btn_box, a11y_label, on_press~)
}

///|
fn build_toolbar(state : WorkbenchState) -> @ui_dsl.Node {
  let btn_run = build_control_button(
    fn() { if state.running.get() { "Pause" } else { "Run" } },
    fn() { true },
    "Pause or Run emulator",
    "rv32-run-btn",
    width_px=Some(76.0),
    fn() { state.toggle_run() },
  )
  let btn_step = build_control_button(
    fn() { "Step" },
    fn() { false },
    "Step one instruction",
    "rv32-step-btn",
    fn() { state.step() },
  )
  let btn_frame = build_control_button(
    fn() { "Frame" },
    fn() { false },
    "Advance one frame",
    "rv32-frame-btn",
    fn() { state.step_frame() },
  )
  let btn_reset = build_control_button(
    fn() { "Reset" },
    fn() { false },
    "Reset RV32 machine",
    "rv32-reset-btn",
    fn() { state.reset() },
  )
  let btn_glass = build_control_button(
    fn() { "Glass" },
    fn() { state.glass.get() },
    "Toggle CRT glass shader",
    "rv32-glass-btn",
    fn() { state.toggle_glass() },
  )

  let readout = @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.bg(col_raised()),
        @ui_dsl.radius(4.0),
        @ui_dsl.pad_xy(6.0, 2.0),
      ]),
      children=[
        @ui_dsl.text(
          "AOT",
          size=12.0,
          weight=@ui_protocol.FontWeight::Bold,
          color=col_accent(),
          monospace=true,
        ),
      ],
    ),
    @ui_dsl.text_dyn(
      fn() {
        if state.running.get() {
          let f = state.fps.get().to_int()
          let m = state.mips.get().to_int()
          "\{f} fps · \{m} MIPS"
        } else {
          "paused"
        }
      },
      size=12.5,
      color=col_muted(),
      monospace=true,
      test_id="rv32-telemetry",
    ),
  ])

  @ui_dsl.column(style=@ui_dsl.Style::of([@ui_dsl.w_fill()]), children=[
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.bg(col_panel()),
        @ui_dsl.pad_edge(
          @ui_protocol.Edge::only(top=8.0, right=16.0, bottom=10.0, left=16.0),
        ),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      ]),
      test_id="rv32-toolbar",
      children=[
        @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
          btn_run, btn_step, btn_frame, btn_reset, btn_glass,
        ]),
        readout,
      ],
    ),
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(1.0),
        @ui_dsl.bg(col_line()),
      ]),
    ),
  ])
}

///|
fn build_legend_binding(keys : String, does : String) -> @ui_dsl.Node {
  @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.bg(col_raised()),
        @ui_dsl.border(1.0, col_line()),
        @ui_dsl.radius(4.0),
        @ui_dsl.pad_xy(6.0, 2.0),
      ]),
      children=[@ui_dsl.text(keys, size=12.5, color=col_text(), monospace=true)],
    ),
    @ui_dsl.text(does, size=12.5, color=col_muted(), monospace=true),
  ])
}

///|
fn build_left_column(state : WorkbenchState) -> @ui_dsl.Node {
  // 4:3 CRT viewport sized cleanly for 1200x880 (left col = 778px -> inner = 756x567)
  let screen_w : Float = 756.0
  let screen_h : Float = 567.0
  let crt_surface = @ui_dsl.streaming_surface(
    surface_id=state.surface_id,
    source_width=FB_WIDTH,
    source_height=FB_HEIGHT,
    filter=@ui_protocol.FilterMode::Nearest,
    width=@ui_protocol.Size::Px(screen_w),
    height=@ui_protocol.Size::Px(screen_h),
    radius=8.0,
    label="RV32 320x200 CRT framebuffer",
    test_id="rv32-screen",
  )

  let tube = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(screen_w),
      @ui_dsl.h(screen_h),
      @ui_dsl.radius(8.0),
      @ui_dsl.bg(@ui_protocol.Color::hex(0x000000U)),
      @ui_dsl.clip_overflow(enabled=true),
      @ui_dsl.when(
        fn() { state.glass.get() },
        @ui_dsl.Style::of([
          @ui_dsl.crt_glass(curvature=0.6, scanlines=200.0, vignette=0.45),
        ]),
        fallback=@ui_dsl.Style::of([@ui_dsl.clear_effect()]),
      ),
    ]),
    test_id="rv32-tube",
    children=[crt_surface],
  )

  let bezel = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad(10.0),
      @ui_dsl.bg(col_bezel()),
      @ui_dsl.border(1.0, col_line()),
      @ui_dsl.radius(12.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
    ]),
    test_id="rv32-bezel",
    children=[tube],
  )

  let legend = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
      @ui_dsl.gap(14.0),
      @ui_dsl.cross_gap(6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    test_id="rv32-legend",
    children=[
      build_legend_binding("↑ ↓", "walk"),
      build_legend_binding("← →", "turn"),
      build_legend_binding("Alt", "strafe"),
      build_legend_binding("Shift", "run"),
      build_legend_binding("Ctrl", "fire"),
      build_legend_binding("Space", "open"),
      build_legend_binding("1–7", "weapon"),
      build_legend_binding("Tab", "map"),
      build_legend_binding("Enter", "choose"),
      build_legend_binding("Esc", "menu"),
    ],
  )

  let console_lines : Array[@ui_dsl.Node] = []
  for idx in 0..<4 {
    let line_idx = idx
    console_lines.push(
      @ui_dsl.text_dyn(
        fn() {
          let _ = state.frame_rev.get()
          let tail = state.machine.console_tail(4)
          if line_idx < tail.length() {
            tail[line_idx]
          } else {
            ""
          }
        },
        size=11.5,
        color=col_muted(),
        monospace=true,
      ),
    )
  }

  let console_panel = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.min_height(@ui_protocol.Size::Px(64.0)),
      @ui_dsl.bg(col_panel()),
      @ui_dsl.radius(6.0),
      @ui_dsl.pad_xy(10.0, 8.0),
      @ui_dsl.gap(2.0),
      @ui_dsl.justify(@ui_protocol.Justify::End),
      @ui_dsl.clip_overflow(enabled=true),
    ]),
    test_id="rv32-console",
    children=console_lines,
  )

  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.h_fill(),
      @ui_dsl.gap(10.0),
    ]),
    children=[bezel, legend, console_panel],
  )
}

///|
fn build_counter_cell(
  label : String,
  value_fn : () -> String,
  test_id : String,
) -> @ui_dsl.Node {
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.bg(col_panel()),
      @ui_dsl.radius(4.0),
      @ui_dsl.pad_xy(7.0, 4.0),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    test_id~,
    children=[
      @ui_dsl.text(label, size=11.5, color=col_muted(), monospace=true),
      @ui_dsl.text_dyn(value_fn, size=11.5, color=col_text(), monospace=true),
    ],
  )
}

///|
fn build_register_cell(state : WorkbenchState, index : Int32) -> @ui_dsl.Node {
  let name = register_names[index]
  let name_node = @ui_dsl.text(
    name,
    size=10.5,
    color=col_muted(),
    monospace=true,
  )
  let val_node = @ui_dsl.text_dyn(
    fn() {
      let _ = state.frame_rev.get()
      hex_u32(state.machine.cpu.x[index])
    },
    size=10.5,
    color=col_text(),
    monospace=true,
  )
  @ui_dsl.bind_text_style(name_node, fn() {
    if state.register_changed(index) {
      mono_style(10.5, col_ink())
    } else {
      mono_style(10.5, col_muted())
    }
  })
  @ui_dsl.bind_text_style(val_node, fn() {
    if state.register_changed(index) {
      mono_style(10.5, col_ink(), weight=@ui_protocol.FontWeight::SemiBold)
    } else {
      mono_style(10.5, col_text())
    }
  })
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.radius(4.0),
      @ui_dsl.pad_xy(4.0, 2.5),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.bg_dyn(fn() {
        if state.register_changed(index) {
          col_accent()
        } else {
          col_panel()
        }
      }),
    ]),
    test_id="rv32-reg-\{name}",
    children=[name_node, val_node],
  )
}

///|
fn build_listing_row(state : WorkbenchState, row_idx : Int32) -> @ui_dsl.Node {
  let addr_node = @ui_dsl.text_dyn(
    fn() {
      let (addr, _, _) = state.listing_row(row_idx)
      addr
    },
    size=12.0,
    color=col_muted(),
    monospace=true,
  )
  let text_node = @ui_dsl.text_dyn(
    fn() {
      let (_, ins_text, _) = state.listing_row(row_idx)
      ins_text
    },
    size=12.0,
    color=col_text(),
    monospace=true,
  )
  @ui_dsl.bind_text_style(addr_node, fn() {
    let (_, _, cur) = state.listing_row(row_idx)
    if cur {
      mono_style(12.0, col_ink(), weight=@ui_protocol.FontWeight::SemiBold)
    } else {
      mono_style(12.0, col_muted())
    }
  })
  @ui_dsl.bind_text_style(text_node, fn() {
    let (_, _, cur) = state.listing_row(row_idx)
    if cur {
      mono_style(12.0, col_ink(), weight=@ui_protocol.FontWeight::SemiBold)
    } else {
      mono_style(12.0, col_text())
    }
  })
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(20.0),
      @ui_dsl.pad_xy(10.0, 1.0),
      @ui_dsl.gap(14.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.bg_dyn(fn() {
        let (_, _, cur) = state.listing_row(row_idx)
        if cur {
          col_accent()
        } else {
          col_transparent()
        }
      }),
    ]),
    test_id="rv32-ins-\{row_idx}",
    children=[addr_node, text_node],
  )
}

///|
fn build_inspector(state : WorkbenchState) -> @ui_dsl.Node {
  // 1. Status pill
  let status_label = @ui_dsl.text_dyn(
    fn() { state.status_text() },
    size=12.5,
    color=col_text(),
    monospace=true,
  )
  @ui_dsl.bind_text_style(status_label, fn() {
    if state.is_halted_banner() {
      mono_style(12.5, col_ink(), weight=@ui_protocol.FontWeight::SemiBold)
    } else {
      mono_style(12.5, col_text())
    }
  })
  let status_pill = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.radius(6.0),
      @ui_dsl.pad_xy(10.0, 6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.bg_dyn(fn() {
        if state.is_halted_banner() {
          col_warn()
        } else {
          col_raised()
        }
      }),
    ]),
    test_id="rv32-status",
    children=[status_label],
  )

  // 2. Machine section
  let machine_section = @ui_dsl.column(
    style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(6.0)]),
    children=[
      @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
        @ui_dsl.text(
          "MACHINE",
          size=11.0,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=col_muted(),
          monospace=true,
        ),
        @ui_dsl.text(
          "RV32IM, \{format_size(state.memory_size)}",
          size=11.0,
          color=col_muted(),
          monospace=true,
        ),
      ]),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(4.0)]),
        children=[
          @ui_dsl.row(
            style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(4.0)]),
            children=[
              build_counter_cell(
                "pc",
                fn() {
                  let _ = state.frame_rev.get()
                  hex_u32(state.machine.cpu.pc)
                },
                "rv32-counter-pc",
              ),
              build_counter_cell(
                "frames",
                fn() {
                  let _ = state.frame_rev.get()
                  format_commas(state.machine.frames.to_int64())
                },
                "rv32-counter-frames",
              ),
              build_counter_cell(
                "keys",
                fn() {
                  let _ = state.frame_rev.get()
                  format_commas(state.machine.keys_read.to_int64())
                },
                "rv32-counter-keys",
              ),
            ],
          ),
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.bg(col_panel()),
              @ui_dsl.radius(4.0),
              @ui_dsl.pad_xy(8.0, 4.0),
              @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
              @ui_dsl.align(@ui_protocol.Align::Center),
            ]),
            test_id="rv32-counter-insns",
            children=[
              @ui_dsl.text(
                "instructions",
                size=11.5,
                color=col_muted(),
                monospace=true,
              ),
              @ui_dsl.text_dyn(
                fn() {
                  let _ = state.frame_rev.get()
                  format_commas(state.machine.cpu.cycles)
                },
                size=11.5,
                color=col_text(),
                monospace=true,
              ),
            ],
          ),
        ],
      ),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(1.0)]),
        children=[
          @ui_dsl.text(
            "\{state.image_name} \{format_size(state.image.length())} at \{hex_u32(LOAD_ADDRESS, digits=6)}",
            size=11.5,
            color=col_muted(),
            monospace=true,
          ),
          @ui_dsl.text(
            state.wad_subtitle,
            size=11.5,
            color=col_muted(),
            monospace=true,
          ),
        ],
      ),
    ],
  )

  // 3. Registers 8x4 grid
  let reg_rows : Array[@ui_dsl.Node] = []
  for r in 0..<8 {
    let cols : Array[@ui_dsl.Node] = []
    for c in 0..<4 {
      cols.push(build_register_cell(state, r * 4 + c))
    }
    reg_rows.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(3.0)]),
        children=cols,
      ),
    )
  }
  let registers_section = @ui_dsl.column(
    style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(6.0)]),
    test_id="rv32-registers",
    children=[
      @ui_dsl.text(
        "REGISTERS",
        size=11.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=col_muted(),
        monospace=true,
      ),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(3.0)]),
        children=reg_rows,
      ),
    ],
  )

  // 4. Next instructions (9 rows)
  let ins_rows : Array[@ui_dsl.Node] = []
  for i in 0..<9 {
    ins_rows.push(build_listing_row(state, i))
  }
  let listing_section = @ui_dsl.column(
    style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(6.0)]),
    test_id="rv32-listing",
    children=[
      @ui_dsl.text(
        "NEXT INSTRUCTIONS",
        size=11.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=col_muted(),
        monospace=true,
      ),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.bg(col_panel()),
          @ui_dsl.radius(6.0),
          @ui_dsl.pad_xy(0.0, 4.0),
          @ui_dsl.clip_overflow(enabled=true),
        ]),
        children=ins_rows,
      ),
    ],
  )

  // 5. Timing section
  let btn_time = build_control_button(
    fn() { if state.timing.get() { "Stop" } else { "Time \{TIMED_DEMO}" } },
    fn() { state.timing.get() },
    "Time demo1 benchmark",
    "rv32-time-btn",
    fn() { state.toggle_timing() },
  )

  let timed_badge = @ui_dsl.show(fn() { state.timed_result.get() is Some(_) }, fn() {
    @ui_dsl.row(
      gap=6.0,
      align=@ui_protocol.Align::Center,
      test_id="rv32-timed-result",
      children=[
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.bg(col_raised()),
            @ui_dsl.radius(4.0),
            @ui_dsl.pad_xy(6.0, 2.0),
          ]),
          children=[
            @ui_dsl.text(
              "AOT",
              size=11.5,
              weight=@ui_protocol.FontWeight::Bold,
              color=col_accent(),
              monospace=true,
            ),
          ],
        ),
        @ui_dsl.text_dyn(
          fn() {
            match state.timed_result.get() {
              Some(res) =>
                "\{res.fps.to_int()} fps · \{res.mips.to_int()} MIPS · \{format_commas(res.frames.to_int64())} frames"
              None => ""
            }
          },
          size=12.0,
          color=col_text(),
          monospace=true,
        ),
      ],
    )
  })

  let timing_section = @ui_dsl.column(
    style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(6.0)]),
    children=[
      @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
        @ui_dsl.text(
          "TIMING",
          size=11.0,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=col_muted(),
          monospace=true,
        ),
        @ui_dsl.text(
          "the recorded demo, as fast as it goes",
          size=11.0,
          color=col_muted(),
          monospace=true,
        ),
      ]),
      @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[btn_time]),
      timed_badge,
    ],
  )

  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(372.0),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.gap(12.0),
    ]),
    test_id="rv32-inspector",
    children=[
      status_pill, machine_section, registers_section, listing_section, timing_section,
    ],
  )
}

///|
/// Build the root Kaguya RV32 Workbench application node (`1200x880`).
pub fn build_rv32_app(
  state~ : WorkbenchState,
  frameless~ : Bool = true,
) -> @ui_dsl.Node {
  let body = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.pad(16.0),
      @ui_dsl.gap(18.0),
      @ui_dsl.align(@ui_protocol.Align::Start),
    ]),
    children=[build_left_column(state), build_inspector(state)],
  )
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.bg(col_back()),
    ]),
    test_id="rv32-root",
    children=[build_titlebar(frameless), build_toolbar(state), body],
  )
}
