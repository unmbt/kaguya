///|
fn studio_hardware_theme() -> @ui_dsl.ThemeTokens {
  let dark = @ui_dsl.ThemeTokens::dark()
  {
    ..dark,
    mode: @ui_dsl.ThemeMode::Dark,
    bg_canvas: @ui_protocol.Color::hex(0x0F0D0CU),
    bg_surface: @ui_protocol.Color::hex(0x1B1714U),
    bg_surface_elevated: @ui_protocol.Color::hex(0x25201CU),
    bg_surface_secondary: @ui_protocol.Color::hex(0x2A2420U),
    border: @ui_protocol.Color::hex(0x3A332DU),
    border_subtle: @ui_protocol.Color::hex(0x2B2521U),
    border_strong: @ui_protocol.Color::hex(0x524840U),
    border_focus: @ui_protocol.Color::hex(0xFFB45CU),
    text_primary: @ui_protocol.Color::hex(0xF0EAE2U),
    text_secondary: @ui_protocol.Color::hex(0xC8BBAEU),
    text_muted: @ui_protocol.Color::hex(0x8D857BU),
    text_on_accent: @ui_protocol.Color::hex(0x1A1208U),
    accent_primary: @ui_protocol.Color::hex(0xFFB45CU),
    accent_hover: @ui_protocol.Color::hex(0xF59E0BU),
    success: @ui_protocol.Color::hex(0x7BE3A0U),
    warning: @ui_protocol.Color::hex(0xFFB45CU),
    danger: @ui_protocol.Color::hex(0xFF6B5CU),
    radius_sm: 5.0,
    radius_md: 8.0,
    radius_lg: 12.0,
  }
}

///|
fn two_digits(n : Int32) -> String {
  if n < 10 {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
fn pct_int_str(v : Float) -> String {
  let p = (v * (100.0 : Float) + (0.5 : Float)).to_int()
  "\{p}"
}

///|
fn step_dial_delta(cur : Float) -> Float {
  if cur >= (0.94 : Float) {
    (0.20 : Float) - cur
  } else {
    (0.14 : Float)
  }
}

///|
fn quality_key_upper(key : String) -> String {
  match key {
    "full" => "FULL"
    "reduced" => "REDUCED"
    "minimal" => "MINIMAL"
    _ => "AUTO"
  }
}

///|
fn quality_cpu_status(key : String) -> String {
  match key {
    "reduced" => "CPU REDUCED"
    "minimal" => "CPU MINIMAL"
    _ => "CPU NOMINAL"
  }
}

///|
/// 1. TitleBar (`38px`, frameless drag region): `SK-16  RHYTHM COMPOSER` + Win11 SVG controls.
fn build_title_bar() -> @ui_dsl.Node {
  @ui_dsl.window_drag_region(
    height=38.0,
    padding=@ui_protocol.Edge::only(top=0.0, right=4.0, bottom=0.0, left=22.0),
    style=@ui_dsl.Style::of([
      @ui_dsl.bg(@ui_protocol.Color::rgba(11, 9, 8, 0.42)),
      @ui_dsl.border_width(1.0),
      @ui_dsl.border_color(@ui_protocol.Color::rgba(0, 0, 0, 0.68)),
    ]),
    test_id="seq-titlebar",
    children=[
      @ui_dsl.row(gap=12.0, align=@ui_protocol.Align::Center, children=[
        @ui_dsl.text(
          "SK-16",
          size=13.0,
          weight=@ui_protocol.FontWeight::Bold,
          color=@ui_protocol.Color::hex(0xF0EAE2U),
        ),
        @ui_dsl.text(
          "RHYTHM COMPOSER",
          size=10.0,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=@ui_protocol.Color::hex(0x8D857BU),
        ),
      ]),
      @ui_dsl.row(
        align=@ui_protocol.Align::Center,
        style=@ui_dsl.Style::of([
          @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
        ]),
        children=[
          @ui_svg.win11_window_controls(
            color=@ui_protocol.Color::rgba(235, 228, 220, 0.78),
            test_id_prefix="seq-win",
          ),
        ],
      ),
    ],
  )
}

///|
/// Sleek dark anodized hardware key (`22px..24px` high) matching SK-16 `Transport.svelte`.
fn build_hardware_key(
  label_fn : () -> String,
  active_fn : () -> Bool,
  width_px : Float,
  height_px : Float,
  tid : String,
  a11y_label : String,
  on_press : () -> Unit,
) -> @ui_dsl.Node {
  let txt = @ui_dsl.text_dyn(
    label_fn,
    size=10.0,
    weight=@ui_protocol.FontWeight::SemiBold,
    color=@ui_protocol.Color::hex(0x9C9288U),
  )
  @ui_dsl.bind_text_style(txt, fn() {
    let on = active_fn()
    {
      font_size: 10.0,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: if on {
        @ui_protocol.Color::hex(0xFFB45CU)
      } else {
        @ui_protocol.Color::hex(0xA69C91U)
      },
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let box = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(width_px),
      @ui_dsl.h(height_px),
      @ui_dsl.radius(5.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.bg_gradient(
        @ui_protocol.Gradient::linear(
          @ui_protocol.Color::hex(0x2C2826U),
          @ui_protocol.Color::hex(0x1C1917U),
          angle_deg=180.0,
        ),
      ),
      @ui_dsl.border_width(1.0),
      @ui_dsl.border_color_dyn(fn() {
        if active_fn() {
          @ui_protocol.Color::rgba(255, 180, 92, 0.55)
        } else {
          @ui_protocol.Color::hex(0x0B0908U)
        }
      }),
    ]),
    test_id=tid,
    children=[txt],
  )
  @ui_base.headless_button(box, a11y_label, on_press~)
}

///|
/// 2. Top Header Row (`80px`, `gap=16px`): Mint PLAY/STOP pad + Wide Amber 16-Band LCD + 3 Stacked Keys.
fn build_top_header(state : SequencerState) -> @ui_dsl.Node {
  // Left (108x76px): Backlit mint-green rubber STOP / PLAY pad
  let play_label = @ui_dsl.text_dyn(
    fn() { if state.playing.get() { "STOP" } else { "PLAY" } },
    size=12.0,
    weight=@ui_protocol.FontWeight::Bold,
    color=@ui_protocol.Color::hex(0xB8AEA3U),
  )
  @ui_dsl.bind_text_style(play_label, fn() {
    let is_on = state.playing.get()
    {
      font_size: 12.0,
      weight: @ui_protocol.FontWeight::Bold,
      color: if is_on {
        @ui_protocol.Color::hex(0x0C1C12U)
      } else {
        @ui_protocol.Color::hex(0xB8AEA3U)
      },
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let play_pad = @ui_shader.shader_box(
    effect=sk16_pad_effect(),
    style=@ui_dsl.Style::of([
      @ui_dsl.w(108.0),
      @ui_dsl.h(76.0),
      @ui_dsl.radius(12.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
    ]),
    render_scale=1.0,
    test_id="seq-play-btn",
    params=fn(u) {
      let on = state.playing.get()
      u.set_float(0, if on { (1.0 : Float) } else { (0.14 : Float) })
      u.set_float(1, (0.0 : Float))
      u.set_float(
        2,
        if on {
          state.play_started_at.get()
        } else {
          (-10000.0 : Float)
        },
      )
      u.set_rgb(3, @ui_protocol.Color::hex(0x7BE3A0U))
      u.set_float(6, (12.0 : Float))
    },
    children=[play_label],
  )
  let play_btn = @ui_base.headless_button(play_pad, "Play or Stop Sequencer", on_press=fn() {
    state.toggle_play()
  })

  // Center (flex_grow=1.0, height=76px): Recessed dark LCD Spectrum Screen
  let lcd_readout = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(14.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
    ]),
    children=[
      @ui_dsl.text_dyn(
        fn() { "\{state.bpm.get()} BPM" },
        size=10.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_protocol.Color::rgba(255, 200, 140, 0.72),
      ),
      @ui_dsl.text_dyn(
        fn() {
          let pat = pattern_name(state.pattern_idx.get())
          if !state.playing.get() {
            "\{pat}  ·  STOPPED"
          } else {
            let bar = two_digits(state.bar_index.get())
            let step = two_digits(state.current_step.get() + 1)
            "\{pat}  ·  BAR \{bar}  ·  STEP \{step}"
          }
        },
        size=10.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_protocol.Color::rgba(255, 204, 148, 0.80),
        test_id="seq-step-readout",
      ),
      @ui_dsl.text_dyn(
        fn() { quality_cpu_status(state.quality_key.get()) },
        size=10.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_protocol.Color::rgba(255, 200, 140, 0.65),
      ),
    ],
  )

  let spectrum_shader = @ui_shader.shader_box(
    effect=sk16_meter_effect(),
    style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.h(50.0)]),
    render_scale=1.0,
    test_id="seq-spectrum-meter",
    params=fn(u) {
      let bands = state.spectrum_bands.get()
      u.set_floats(0, bands)
      u.set_float(16, state.kick_at.get())
      u.set_rgb(17, @ui_protocol.Color::hex(0xFFB45CU))
    },
  )

  let lcd_screen = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.h(76.0),
      @ui_dsl.radius(10.0),
      @ui_dsl.pad_edge(
        @ui_protocol.Edge::only(top=6.0, right=12.0, bottom=5.0, left=12.0),
      ),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.bg_gradient(
        @ui_protocol.Gradient::linear(
          @ui_protocol.Color::hex(0x060707U),
          @ui_protocol.Color::hex(0x0D0E0EU),
          angle_deg=180.0,
        ),
      ),
      @ui_dsl.border(1.0, @ui_protocol.Color::hex(0x2E2925U)),
      @ui_dsl.inset_shadow(
        @ui_protocol.BoxShadow::new(
          offset_x=0.0,
          offset_y=2.0,
          blur=8.0,
          color=@ui_protocol.Color::rgba(0, 0, 0, 0.92),
        ),
      ),
      @ui_dsl.clip_overflow(),
    ]),
    test_id="seq-lcd-screen",
    children=[lcd_readout, spectrum_shader],
  )

  // Right (148px): 3 stacked sleek dark hardware keys (gap=5px -> 22*3 + 10 = 76px)
  let right_keys = @ui_dsl.column(
    style=@ui_dsl.Style::of([@ui_dsl.w(148.0), @ui_dsl.gap(5.0)]),
    children=[
      build_hardware_key(
        fn() { "EFFECTS: \{quality_key_upper(state.quality_key.get())}" },
        fn() { state.quality_key.get() != "auto" },
        148.0,
        22.0,
        "seq-quality-btn",
        "Cycle shader quality tier",
        fn() { state.cycle_quality() },
      ),
      build_hardware_key(
        fn() { "CLEAR" },
        fn() { false },
        148.0,
        22.0,
        "seq-clear-btn",
        "Clear current pattern",
        fn() { state.clear_pattern() },
      ),
      build_hardware_key(
        fn() {
          if state.copied_feedback.get() {
            "COPIED"
          } else {
            "COPY PATTERN"
          }
        },
        fn() { state.copied_feedback.get() },
        148.0,
        22.0,
        "seq-copy-btn",
        "Copy active pattern",
        fn() { let _ = state.copy_pattern_text() },
      ),
    ],
  )

  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(80.0),
      @ui_dsl.gap(16.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    test_id="seq-top-header",
    children=[play_btn, lcd_screen, right_keys],
  )
}

///|
/// Backlit amber square slot button (`A`, `B`, `C`, `D`) in the Pattern Bank.
fn build_pattern_slot(state : SequencerState, idx : Int32) -> @ui_dsl.Node {
  let letter = pattern_name(idx)
  let txt = @ui_dsl.text(
    letter,
    size=14.0,
    weight=@ui_protocol.FontWeight::Bold,
    color=@ui_protocol.Color::hex(0x8D857BU),
  )
  @ui_dsl.bind_text_style(txt, fn() {
    let selected = state.pattern_idx.get() == idx
    {
      font_size: 14.0,
      weight: @ui_protocol.FontWeight::Bold,
      color: if selected {
        @ui_protocol.Color::hex(0x1A1208U)
      } else {
        @ui_protocol.Color::hex(0x8D857BU)
      },
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let pad = @ui_shader.shader_box(
    effect=sk16_pad_effect(),
    style=@ui_dsl.Style::of([
      @ui_dsl.w(44.0),
      @ui_dsl.h(44.0),
      @ui_dsl.radius(8.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
    ]),
    render_scale=1.0,
    test_id="seq-pat-\{idx}",
    params=fn(u) {
      let selected = state.pattern_idx.get() == idx
      let playing = state.playing.get()
      let lamp : Float = if selected && playing {
        1.0
      } else if selected {
        0.62
      } else {
        0.0
      }
      u.set_float(0, lamp)
      u.set_float(1, if selected { (1.0 : Float) } else { (0.0 : Float) })
      u.set_float(2, (-10000.0 : Float))
      u.set_rgb(3, @ui_protocol.Color::hex(0xFFB45CU))
      u.set_float(6, (8.0 : Float))
    },
    children=[txt],
  )
  @ui_base.headless_button(pad, "Select Pattern \{letter}", on_press=fn() {
    state.load_pattern(idx)
  })
}

///|
/// Subtle vertical hairline section divider between knob groups.
fn build_section_divider() -> @ui_dsl.Node {
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(1.0),
      @ui_dsl.h(92.0),
      @ui_dsl.bg_gradient(
        @ui_protocol.Gradient::linear(
          @ui_protocol.Color::rgba(255, 255, 255, 0.0),
          @ui_protocol.Color::rgba(255, 255, 255, 0.11),
          angle_deg=180.0,
        ),
      ),
    ]),
  )
}

///|
/// Giant ticked rotary studio dial (`86x86px` shader + centered value/unit + min/max + label).
fn build_giant_dial(
  label : String,
  unit : String,
  min_label : String,
  max_label : String,
  accent : @ui_protocol.Color,
  tid : String,
  norm_fn : () -> Float,
  value_text_fn : () -> String,
  touched_sig : @ui_reactive.Signal[Float],
  on_press : () -> Unit,
) -> @ui_dsl.Node {
  let center_readout = @ui_dsl.column(
    gap=1.0,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    children=[
      @ui_dsl.text_dyn(
        value_text_fn,
        size=16.0,
        weight=@ui_protocol.FontWeight::Bold,
        color=@ui_protocol.Color::hex(0xF0EAE2U),
      ),
      @ui_dsl.text(
        unit,
        size=9.0,
        weight=@ui_protocol.FontWeight::Medium,
        color=@ui_protocol.Color::hex(0x8D857BU),
      ),
    ],
  )
  let dial_shader = @ui_shader.shader_box(
    effect=sk16_knob_effect(),
    style=@ui_dsl.Style::of([
      @ui_dsl.w(86.0),
      @ui_dsl.h(86.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
    ]),
    render_scale=1.0,
    test_id=tid,
    params=fn(u) {
      u.set_float(0, norm_fn())
      u.set_float(1, touched_sig.get())
      u.set_rgb(2, accent)
    },
    children=[center_readout],
  )
  let dial_btn = @ui_base.headless_button(
    dial_shader,
    "Adjust \{label}",
    on_press~,
  )
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(98.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.gap(2.0),
    ]),
    children=[
      dial_btn,
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(78.0),
          @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        ]),
        children=[
          @ui_dsl.text(
            min_label,
            size=9.0,
            color=@ui_protocol.Color::hex(0x787067U),
          ),
          @ui_dsl.text(
            max_label,
            size=9.0,
            color=@ui_protocol.Color::hex(0x787067U),
          ),
        ],
      ),
      @ui_dsl.text(
        label,
        size=10.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_protocol.Color::hex(0x9C9288U),
      ),
    ],
  )
}

///|
/// 3. Second Row (`134px`): Pattern Bank (`A..D`, `CHAIN`, `COPY ->`) + 6 Giant Ticked Rotary Dials.
fn build_knobs_row(state : SequencerState) -> @ui_dsl.Node {
  let pattern_bank = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(200.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.gap(8.0),
    ]),
    test_id="seq-pattern-bank",
    children=[
      @ui_dsl.row(gap=8.0, children=[
        build_pattern_slot(state, 0),
        build_pattern_slot(state, 1),
        build_pattern_slot(state, 2),
        build_pattern_slot(state, 3),
      ]),
      @ui_dsl.row(gap=8.0, children=[
        build_hardware_key(
          fn() { "CHAIN" },
          fn() { state.chain.get() },
          96.0,
          24.0,
          "seq-chain-btn",
          "Toggle pattern chain",
          fn() { state.toggle_chain() },
        ),
        build_hardware_key(
          fn() { "COPY ->" },
          fn() { false },
          96.0,
          24.0,
          "seq-dup-btn",
          "Copy pattern to next slot",
          fn() { state.duplicate_pattern() },
        ),
      ]),
      @ui_dsl.text(
        "PATTERN",
        size=10.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_protocol.Color::hex(0x8D857BU),
      ),
    ],
  )

  let tempo_dial = build_giant_dial(
    "TEMPO",
    "BPM",
    "60",
    "200",
    @ui_protocol.Color::hex(0xE8DFD3U),
    "seq-knob-tempo",
    fn() { Float::from_int(state.bpm.get() - 60) / (140.0 : Float) },
    fn() { "\{state.bpm.get()}" },
    state.knob_touched[0],
    fn() { state.step_tempo() },
  )

  let swing_dial = build_giant_dial(
    "SWING",
    "%",
    "0",
    "50",
    @ui_protocol.Color::hex(0xFFB45CU),
    "seq-knob-swing",
    fn() { state.swing.get() / (0.50 : Float) },
    fn() { pct_int_str(state.swing.get()) },
    state.knob_touched[1],
    fn() { state.step_swing() },
  )

  let drive_dial = build_giant_dial(
    "DRIVE",
    "%",
    "0",
    "100",
    @ui_protocol.Color::hex(0xFF6B5CU),
    "seq-knob-drive",
    fn() { state.master_drive.get() },
    fn() { pct_int_str(state.master_drive.get()) },
    state.knob_touched[2],
    fn() { state.step_drive() },
  )

  let echo_dial = build_giant_dial(
    "ECHO",
    "%",
    "0",
    "70",
    @ui_protocol.Color::hex(0x6BC5FFU),
    "seq-knob-echo",
    fn() { state.master_echo.get() / (0.70 : Float) },
    fn() { pct_int_str(state.master_echo.get()) },
    state.knob_touched[3],
    fn() { state.step_echo() },
  )

  let room_dial = build_giant_dial(
    "ROOM",
    "%",
    "0",
    "60",
    @ui_protocol.Color::hex(0xB48CFFU),
    "seq-knob-room",
    fn() { state.master_room.get() / (0.60 : Float) },
    fn() { pct_int_str(state.master_room.get()) },
    state.knob_touched[4],
    fn() { state.step_room() },
  )

  let volume_dial = build_giant_dial(
    "VOLUME",
    "%",
    "0",
    "100",
    @ui_protocol.Color::hex(0x7BE3A0U),
    "seq-knob-volume",
    fn() { state.master_gain.get() },
    fn() { pct_int_str(state.master_gain.get()) },
    state.knob_touched[5],
    fn() { state.step_volume() },
  )

  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(134.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.pad_xy(4.0, 0.0),
    ]),
    test_id="seq-knobs-row",
    children=[
      pattern_bank,
      build_section_divider(),
      @ui_dsl.row(gap=18.0, align=@ui_protocol.Align::Center, children=[
        tempo_dial, swing_dial,
      ]),
      build_section_divider(),
      @ui_dsl.row(gap=18.0, align=@ui_protocol.Align::Center, children=[
        drive_dial, echo_dial, room_dial,
      ]),
      build_section_divider(),
      volume_dial,
    ],
  )
}

///|
/// Compact ticked rotary knob (`44x44px`) inside each voice row with centered numeric readout.
fn build_compact_voice_knob(
  accent : @ui_protocol.Color,
  tid : String,
  a11y_label : String,
  norm_fn : () -> Float,
  text_fn : () -> String,
  on_press : () -> Unit,
) -> @ui_dsl.Node {
  let num_txt = @ui_dsl.text_dyn(
    text_fn,
    size=10.0,
    weight=@ui_protocol.FontWeight::Bold,
    color=@ui_protocol.Color::hex(0xF0EAE2U),
  )
  let dial = @ui_shader.shader_box(
    effect=sk16_knob_effect(),
    style=@ui_dsl.Style::of([
      @ui_dsl.w(44.0),
      @ui_dsl.h(44.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
    ]),
    render_scale=1.0,
    test_id=tid,
    params=fn(u) {
      u.set_float(0, norm_fn())
      u.set_float(1, (-10000.0 : Float))
      u.set_rgb(2, accent)
    },
    children=[num_txt],
  )
  @ui_base.headless_button(dial, a11y_label, on_press~)
}

///|
/// Micro action key (`<`, `>`, `x`) at the right end of each voice row (`22x24px`).
fn build_row_micro_key(
  symbol : String,
  tid : String,
  a11y_label : String,
  on_press : () -> Unit,
) -> @ui_dsl.Node {
  let box = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(22.0),
      @ui_dsl.h(24.0),
      @ui_dsl.radius(5.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.bg_gradient(
        @ui_protocol.Gradient::linear(
          @ui_protocol.Color::hex(0x2C2826U),
          @ui_protocol.Color::hex(0x1C1917U),
          angle_deg=180.0,
        ),
      ),
      @ui_dsl.border(1.0, @ui_protocol.Color::hex(0x0A0908U)),
    ]),
    test_id=tid,
    children=[
      @ui_dsl.text(
        symbol,
        size=11.0,
        weight=@ui_protocol.FontWeight::Bold,
        color=@ui_protocol.Color::hex(0x9C9288U),
      ),
    ],
  )
  @ui_base.headless_button(box, a11y_label, on_press~)
}

///|
/// Step ruler (`1..16`) aligned pixel-for-pixel above the 16 pads (`48px` each, 4 beat groups).
fn build_step_ruler(state : SequencerState) -> @ui_dsl.Node {
  let groups : Array[@ui_dsl.Node] = []
  for bar in 0..<4 {
    let cells : Array[@ui_dsl.Node] = []
    for offset in 0..<4 {
      let step = bar * 4 + offset
      let is_downbeat = offset == 0
      let num_txt = @ui_dsl.text(
        "\{step + 1}",
        size=10.0,
        weight=if is_downbeat {
          @ui_protocol.FontWeight::Bold
        } else {
          @ui_protocol.FontWeight::Medium
        },
        color=if is_downbeat {
          @ui_protocol.Color::hex(0x9C9288U)
        } else {
          @ui_protocol.Color::hex(0x5D554EU)
        },
      )
      @ui_dsl.bind_text_style(num_txt, fn() {
        let active = state.playing.get() && state.current_step.get() == step
        {
          font_size: 10.0,
          weight: if active || is_downbeat {
            @ui_protocol.FontWeight::Bold
          } else {
            @ui_protocol.FontWeight::Medium
          },
          color: if active {
            @ui_protocol.Color::hex(0xF0EAE2U)
          } else if is_downbeat {
            @ui_protocol.Color::hex(0x9C9288U)
          } else {
            @ui_protocol.Color::hex(0x5D554EU)
          },
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let bar_line = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(46.0),
          @ui_dsl.h(2.0),
          @ui_dsl.radius(1.0),
          @ui_dsl.bg_dyn(fn() {
            let active = state.playing.get() && state.current_step.get() == step
            if active {
              @ui_protocol.Color::hex(0xF0EAE2U)
            } else if is_downbeat {
              @ui_protocol.Color::hex(0x4A423CU)
            } else {
              @ui_protocol.Color::hex(0x2A2522U)
            }
          }),
        ]),
      )
      cells.push(
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w(48.0),
            @ui_dsl.h(20.0),
            @ui_dsl.gap(3.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::End),
          ]),
          test_id="seq-ruler-\{step}",
          children=[num_txt, bar_line],
        ),
      )
    }
    groups.push(@ui_dsl.row(gap=4.0, children=cells))
  }
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(22.0),
      @ui_dsl.gap(10.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
    ]),
    test_id="seq-step-ruler",
    children=[
      @ui_dsl.row(style=@ui_dsl.Style::of([@ui_dsl.w(194.0), @ui_dsl.h(1.0)])),
      @ui_dsl.row(gap=8.0, children=groups),
      @ui_dsl.row(style=@ui_dsl.Style::of([@ui_dsl.w(74.0), @ui_dsl.h(1.0)])),
    ],
  )
}

///|
/// Single drum voice row (`194px` strip + `10px` + 16×`48px` pads + `10px` + `74px` `< > x`).
fn build_voice_row(state : SequencerState, v : Int32) -> @ui_dsl.Node {
  let spec = state.voices[v]

  // Dark pill mute button (96x32px) with glowing 6px colored dot + bold voice name
  let led_dot = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(6.0),
      @ui_dsl.h(6.0),
      @ui_dsl.radius(3.0),
      @ui_dsl.bg_dyn(fn() {
        if state.voice_muted[v].get() {
          @ui_protocol.Color::hex(0x3A3431U)
        } else {
          spec.color
        }
      }),
    ]),
  )
  let name_txt = @ui_dsl.text(
    spec.name,
    size=10.0,
    weight=@ui_protocol.FontWeight::SemiBold,
    color=@ui_protocol.Color::hex(0xF0EAE2U),
  )
  @ui_dsl.bind_text_style(name_txt, fn() {
    let muted = state.voice_muted[v].get()
    {
      font_size: 10.0,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: if muted {
        @ui_protocol.Color::hex(0x6D655EU)
      } else {
        @ui_protocol.Color::hex(0xF0EAE2U)
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  let mute_pill = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(96.0),
      @ui_dsl.h(32.0),
      @ui_dsl.radius(6.0),
      @ui_dsl.pad_xy(9.0, 0.0),
      @ui_dsl.gap(7.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.bg_gradient(
        @ui_protocol.Gradient::linear(
          @ui_protocol.Color::hex(0x2C2826U),
          @ui_protocol.Color::hex(0x1C1917U),
          angle_deg=180.0,
        ),
      ),
      @ui_dsl.border(1.0, @ui_protocol.Color::hex(0x0A0908U)),
    ]),
    test_id="seq-mute-\{v}",
    children=[led_dot, name_txt],
  )
  let mute_btn = @ui_base.headless_button(mute_pill, "Mute \{spec.name}", on_press=fn() {
    state.toggle_mute(v)
  })

  // Compact Volume & Decay/Steps knobs (44x44px each -> 96 + 5 + 44 + 5 + 44 = 194px)
  let vol_knob = build_compact_voice_knob(
    spec.color,
    "seq-vol-\{v}",
    "Adjust \{spec.name} volume",
    fn() { state.voice_gain[v].get() },
    fn() { pct_int_str(state.voice_gain[v].get()) },
    fn() {
      let cur = state.voice_gain[v].peek()
      state.adjust_knob_gain(v, step_dial_delta(cur))
    },
  )
  let decay_knob = build_compact_voice_knob(
    @ui_protocol.Color::hex(0xD8D2CCU),
    "seq-tone-\{v}",
    "Adjust \{spec.name} decay steps",
    fn() { Float::from_int(state.voice_decay[v].get()) / (16.0 : Float) },
    fn() { "\{state.voice_decay[v].get()}" },
    fn() { state.step_voice_decay(v) },
  )

  let voice_strip = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(194.0),
      @ui_dsl.h(52.0),
      @ui_dsl.gap(5.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    test_id="seq-voice-strip-\{v}",
    children=[mute_btn, vol_knob, decay_knob],
  )

  // 16 Tactile Backlit Step Pads (48x48px, 4 beat groups of 4)
  let groups : Array[@ui_dsl.Node] = []
  for bar in 0..<4 {
    let pads : Array[@ui_dsl.Node] = []
    for offset in 0..<4 {
      let s = bar * 4 + offset
      let pad_node = @ui_shader.shader_box(
        effect=sk16_pad_effect(),
        style=@ui_dsl.Style::of([
          @ui_dsl.w(48.0),
          @ui_dsl.h(48.0),
          @ui_dsl.radius(8.0),
        ]),
        render_scale=1.0,
        test_id="seq-pad-\{v}-\{s}",
        params=fn(u) {
          let lvl = state.steps[v][s].get()
          let muted = state.voice_muted[v].get()
          let playing = state.playing.get()
          let is_now = playing && state.current_step.get() == s
          let ht = state.hit_times[v][s].get()
          let base_lamp : Float = if lvl >= STEP_ACCENT {
            1.0
          } else if lvl == STEP_NORMAL {
            0.52
          } else {
            0.0
          }
          let dim : Float = if muted { 0.32 } else { 1.0 }
          let lamp = clamp01(base_lamp * dim)
          let flash_t : Float = if playing &&
            lvl > STEP_OFF &&
            !muted &&
            ht > (-9000.0 : Float) {
            ht
          } else {
            -10000.0
          }
          u.set_float(0, lamp)
          u.set_float(1, if is_now { (1.0 : Float) } else { (0.0 : Float) })
          u.set_float(2, flash_t)
          u.set_rgb(3, spec.color)
          u.set_float(6, (10.0 : Float))
        },
      )
      pads.push(
        @ui_base.headless_button(pad_node, "\{spec.name} step \{s + 1}", on_press=fn() {
          state.cycle_step(v, s)
        }),
      )
    }
    groups.push(@ui_dsl.row(gap=4.0, children=pads))
  }

  // Row action micro-keys: < (rotate left), > (rotate right), x (clear row)
  let row_tools = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(74.0),
      @ui_dsl.gap(4.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]),
    children=[
      build_row_micro_key(
        "<",
        "seq-shift-left-\{v}",
        "Rotate \{spec.name} left",
        fn() { state.rotate_voice(v, -1) },
      ),
      build_row_micro_key(
        ">",
        "seq-shift-right-\{v}",
        "Rotate \{spec.name} right",
        fn() { state.rotate_voice(v, 1) },
      ),
      build_row_micro_key("x", "seq-clear-row-\{v}", "Clear \{spec.name} row", fn() {
        state.clear_voice(v)
      }),
    ],
  )

  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(54.0),
      @ui_dsl.gap(10.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
    ]),
    test_id="seq-row-\{v}",
    children=[voice_strip, @ui_dsl.row(gap=8.0, children=groups), row_tools],
  )
}

///|
/// Build the complete SK-16 Rhythm Composer hardware drum sequencer UI tree (`1220x780`).
pub fn build_sequencer_app(
  state? : SequencerState,
  frameless~ : Bool = true,
) -> @ui_dsl.Node {
  let st = match state {
    Some(s) => s
    None => SequencerState::new()
  }
  let theme_sig = @ui_reactive.use_signal(studio_hardware_theme())
  @ui_dsl.provide_theme(theme_sig, fn() {
    let voice_rows : Array[@ui_dsl.Node] = []
    for v in 0..<VOICE_COUNT {
      voice_rows.push(build_voice_row(st, v))
    }

    // 4. Bottom Section: Recessed dark well (#12100e) containing Step Ruler + 6x16 Pad Matrix
    let matrix_panel = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.flex_grow(1.0),
        @ui_dsl.radius(12.0),
        @ui_dsl.pad_edge(
          @ui_protocol.Edge::symmetric(vertical=10.0, horizontal=14.0),
        ),
        @ui_dsl.gap(8.0),
        @ui_dsl.bg(@ui_protocol.Color::rgba(18, 16, 14, 0.74)),
        @ui_dsl.border(1.0, @ui_protocol.Color::rgba(0, 0, 0, 0.80)),
        @ui_dsl.inset_shadow(
          @ui_protocol.BoxShadow::new(
            offset_x=0.0,
            offset_y=2.0,
            blur=8.0,
            color=@ui_protocol.Color::rgba(0, 0, 0, 0.78),
          ),
        ),
      ]),
      test_id="seq-matrix-panel",
      children=[
        build_step_ruler(st),
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.flex_grow(1.0),
            @ui_dsl.gap(6.0),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
          ]),
          test_id="seq-matrix-rows",
          children=voice_rows,
        ),
      ],
    )

    let footer_bar = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(18.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      ]),
      test_id="seq-footer",
      children=[
        @ui_dsl.text(
          "Click step pads to cycle Off / Normal / Accent  ·  Click dials to step Tempo, Swing, Drive, Echo, Room & Volume  ·  Use < > x to shift or clear rows",
          size=10.0,
          color=@ui_protocol.Color::hex(0x8D857BU),
        ),
        @ui_dsl.text_dyn(
          fn() { "FX: \{quality_key_upper(st.quality_key.get())}" },
          size=10.0,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=@ui_protocol.Color::hex(0x8D857BU),
        ),
      ],
    )

    let deck = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.flex_grow(1.0),
        @ui_dsl.pad_edge(
          @ui_protocol.Edge::only(top=12.0, right=22.0, bottom=10.0, left=22.0),
        ),
        @ui_dsl.gap(12.0),
      ]),
      test_id="seq-deck",
      children=[
        build_top_header(st),
        build_knobs_row(st),
        matrix_panel,
        footer_bar,
      ],
    )

    let fg_children : Array[@ui_dsl.Node] = if frameless {
      [build_title_bar(), deck]
    } else {
      [deck]
    }

    @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h_fill(),
        @ui_dsl.bg(@ui_protocol.Color::hex(0x0F0D0CU)),
      ]),
      test_id="seq-root",
      children=[
        // Full-bleed brushed dark anodized aluminum chassis backdrop
        @ui_shader.shader_box(
          effect=metal_plate_effect(),
          style=@ui_dsl.Style::of([
            @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
            @ui_dsl.top(0.0),
            @ui_dsl.right(0.0),
            @ui_dsl.bottom(0.0),
            @ui_dsl.left(0.0),
            @ui_dsl.w_fill(),
            @ui_dsl.h_fill(),
            @ui_dsl.z_index(0),
          ]),
          render_scale=0.5,
          test_id="seq-metal-plate",
          params=fn(u) {
            u.set_float(0, st.kick_at.get())
            u.set_rgb(1, @ui_protocol.Color::hex(0xFF6B5CU))
          },
        ),
        // Foreground SK-16 hardware layout
        @ui_dsl.overlay(
          position=@ui_protocol.PositionMode::Absolute,
          top=0.0,
          right=0.0,
          bottom=0.0,
          left=0.0,
          z_index=10,
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Fill,
          children=fg_children,
        ),
      ],
    )
  })
}
