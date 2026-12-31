///|
fn synth_track_info(idx : Int32) -> (String, String, String) {
  match idx {
    1 => ("Neon Raindrop", "MoonBit Echo", "124 BPM")
    2 => ("Glass Horizon", "Chromatic Pulse", "112 BPM")
    3 => ("Solar Drift", "Orbital Analog", "128 BPM")
    _ => ("Midnight Aurora", "Kaguya Synth", "118 BPM")
  }
}

///|
fn synth_track_colors(idx : Int32) -> (@ui_protocol.Color, @ui_protocol.Color) {
  match idx {
    1 =>
      (@ui_protocol.Color::hex(0x06B6D4U), @ui_protocol.Color::hex(0x6366F1U))
    2 =>
      (@ui_protocol.Color::hex(0x10B981U), @ui_protocol.Color::hex(0x0EA5E9U))
    3 =>
      (@ui_protocol.Color::hex(0xF59E0BU), @ui_protocol.Color::hex(0xEC4899U))
    _ =>
      (@ui_protocol.Color::hex(0x6366F1U), @ui_protocol.Color::hex(0xEC4899U))
  }
}

///|
fn synth_track_fft(
  idx : Int32,
  gain : Float,
  freq_shift : Float,
) -> Array[Float] {
  let bins : Array[Float] = []
  let g = gain.to_double()
  let shift = freq_shift.to_double() * 2.4
  for i in 0..<24 {
    let phase = i.to_double() * (0.36 + shift * 0.08) + idx.to_double() * 1.15
    let raw = (@math.sin(phase) * 0.5 + 0.5) * 0.68 +
      (@math.cos(phase * 1.7 + shift) * 0.5 + 0.5) * 0.28
    let scaled = raw * (0.45 + g * 0.55)
    let clamped = if scaled > 1.0 {
      1.0
    } else if scaled < 0.06 {
      0.06
    } else {
      scaled
    }
    bins.push(Float::from_double(clamped))
  }
  bins
}

///|
fn seed_paint_canvas(
  canvas : @ui_gpu.MultiLayerCanvas,
  glow_layer : Int32,
) -> Unit {
  let stroke1 : Array[@ui_gpu.StrokePoint] = []
  let stroke2 : Array[@ui_gpu.StrokePoint] = []
  for i in 0..<32 {
    let u = i.to_double() / 31.0
    let x = Float::from_double(26.0 + u * 308.0)
    let y1 = Float::from_double(
      110.0 + @math.sin(u * 6.28318) * 52.0 + @math.cos(u * 12.566) * 14.0,
    )
    let y2 = Float::from_double(112.0 - @math.sin(u * 5.4 + 0.7) * 44.0)
    let p = Float::from_double(0.35 + @math.sin(u * 3.14159) * 0.85)
    stroke1.push({ x, y: y1, pressure: p, })
    stroke2.push({ x, y: y2, pressure: p * (0.85 : Float), })
  }
  canvas.stroke_polyline(
    0,
    stroke1,
    color=@ui_protocol.Color::hex(0x06B6D4U),
    base_radius=7.0,
  )
  canvas.stroke_polyline(
    glow_layer,
    stroke2,
    color=@ui_protocol.Color::hex(0xEC4899U),
    base_radius=7.5,
    hardness=0.55,
  )
}

///|
fn render_shader_audio_tab(ctx : @core.StudioContext) -> @ui_dsl.Node {
  let is_zh0 = ctx.is_zh_peek()
  let playing = @ui_reactive.use_signal(true)
  let track_key = @ui_reactive.use_signal("0")
  let gain = @ui_reactive.use_signal((0.76 : Float))
  let filter_freq = @ui_reactive.use_signal((0.58 : Float))
  let frost_amount = @ui_reactive.use_signal((0.68 : Float))
  let rain_clarity = @ui_reactive.use_signal((0.72 : Float))
  let beat_seq = @ui_reactive.use_signal((0.0 : Float))
  let pad0 = @ui_reactive.use_signal(true)
  let pad1 = @ui_reactive.use_signal(false)
  let pad2 = @ui_reactive.use_signal(true)
  let pad3 = @ui_reactive.use_signal(false)

  let track_idx = @ui_reactive.use_memo(fn() {
    match track_key.get() {
      "1" => 1
      "2" => 2
      "3" => 3
      _ => 0
    }
  })

  let weather_textures : Array[@ui_shader.EffectTexture] = [
    @ui_shader.EffectTexture::noise_tile(size=32, seed=11U),
    @ui_shader.EffectTexture::noise_tile(size=32, seed=47U),
  ]

  let make_drum_pad = fn(
    label_txt : String,
    active_sig : @ui_reactive.Signal[Bool],
    led_color : @ui_protocol.Color,
    tid : String,
  ) -> @ui_dsl.Node {
    let pad_box = @ui_shader.shader_box(
      effect=@ui_shader.pad_effect(),
      width=@ui_protocol.Size::Px(54.0),
      height=@ui_protocol.Size::Px(54.0),
      render_scale=0.6,
      label=label_txt,
      test_id=tid,
      params=fn(u) {
        u.set_float(
          0,
          if active_sig.get() {
            (1.0 : Float)
          } else {
            (0.2 : Float)
          },
        )
        u.set_float(1, beat_seq.get())
        u.set_rgb(2, led_color)
      },
    )
    let wrapped = lab_bind_clickable(pad_box, label_txt, fn() {
      active_sig.update(fn(v) { !v })
      beat_seq.update(fn(t) { t + (0.05 : Float) })
    })
    @ui_dsl.column(gap=4.0, align=@ui_protocol.Align::Center, children=[
      wrapped,
      @ui_dsl.text(
        label_txt,
        size=10.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_protocol.Color::hex(0xCBD5E1U),
      ),
    ])
  }

  // Flagship Aurora + Jelly Glass + Frost Glass + Spectrum Stage
  let stage = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.min_height(@ui_protocol.Size::Px(330.0)),
      @ui_dsl.radius(16.0),
      @ui_dsl.clip_overflow(enabled=true),
      @ui_dsl.bg(@ui_protocol.Color::hex(0x090D1AU)),
    ]),
    test_id="creative-aurora-stage",
    children=[
      @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Absolute,
        top=0.0,
        left=0.0,
        right=0.0,
        bottom=0.0,
        z_index=1,
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Fill,
        children=[
          @ui_shader.shader_box(
            effect=@ui_shader.aurora_effect(),
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Fill,
            render_scale=0.25,
            label="Aurora Shader Backdrop",
            test_id="creative-aurora-shader",
            params=fn(u) {
              let spd : Float = if playing.get() { 0.9 } else { 0.0 }
              let (c1, c2) = synth_track_colors(track_idx.get())
              u.set_float(0, spd)
              u.set_float(1, gain.get())
              u.set_rgb(2, c1)
              u.set_rgb(5, c2)
            },
          ),
        ],
      ),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad(16.0),
          @ui_dsl.gap(14.0),
          @ui_dsl.z_index(10),
        ]),
        children=[
          // Top row inside stage: Jelly Glass Track/Spectrum Card + CRT Telemetry Card
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=14.0,
            cross_gap=12.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            align=@ui_protocol.Align::Stretch,
            children=[
              @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.flex_grow(1.4),
                  @ui_dsl.flex_shrink(1.0),
                  @ui_dsl.min_width(@ui_protocol.Size::Px(260.0)),
                  @ui_dsl.radius(14.0),
                  @ui_dsl.pad(14.0),
                  @ui_dsl.gap(16.0),
                  @ui_dsl.cross_gap(10.0),
                  @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
                  @ui_dsl.align(@ui_protocol.Align::Center),
                  @ui_dsl.jelly_glass(
                    blur=16.0,
                    bevel=18.0,
                    depth=10.0,
                    tint=@ui_protocol.Color::rgba(15, 18, 32, 0.56),
                  ),
                ]),
                test_id="creative-jelly-deck",
                children=[
                  @ui_shader.shader_box(
                    effect=@ui_shader.spectrum_effect(),
                    width=@ui_protocol.Size::Px(136.0),
                    height=@ui_protocol.Size::Px(136.0),
                    render_scale=0.45,
                    label="Circular FFT Spectrum",
                    test_id="creative-spectrum-shader",
                    params=fn(u) {
                      let idx = track_idx.get()
                      let bins = synth_track_fft(
                        idx,
                        gain.get(),
                        filter_freq.get(),
                      )
                      u.set_floats(0, bins)
                      u.set_float(24, beat_seq.get())
                      let (c1, _) = synth_track_colors(idx)
                      u.set_rgb(25, c1)
                    },
                  ),
                  @ui_dsl.column(
                    style=@ui_dsl.Style::of([
                      @ui_dsl.flex_grow(1.0),
                      @ui_dsl.shrinkable(),
                      @ui_dsl.gap(6.0),
                    ]),
                    children=[
                      @ui_dsl.text(
                        "JELLY GLASS · FFT SPECTRUM",
                        size=10.5,
                        weight=@ui_protocol.FontWeight::Bold,
                        color=@ui_protocol.Color::hex(0x94A3B8U),
                      ),
                      @ui_dsl.text_dyn(
                        fn() { synth_track_info(track_idx.get()).0 },
                        size=18.0,
                        weight=@ui_protocol.FontWeight::Bold,
                        color=@ui_protocol.Color::hex(0xF8FAFCU),
                      ),
                      @ui_dsl.text_dyn(
                        fn() {
                          let (_, artist, bpm) = synth_track_info(
                            track_idx.get(),
                          )
                          "\{artist} · \{bpm}"
                        },
                        size=12.0,
                        color=@ui_protocol.Color::hex(0xCBD5E1U),
                      ),
                      @ui_dsl.text_dyn(
                        fn() {
                          if playing.get() {
                            "120Hz Render Thread (0 JS callbacks)"
                          } else {
                            "Paused — EffectClock 0Hz Idle Sleep"
                          }
                        },
                        size=11.0,
                        color=@ui_protocol.Color::hex(0x38BDF8U),
                      ),
                    ],
                  ),
                ],
              ),
              @ui_dsl.column(
                style=@ui_dsl.Style::of([
                  @ui_dsl.flex_grow(0.8),
                  @ui_dsl.flex_shrink(1.0),
                  @ui_dsl.min_width(@ui_protocol.Size::Px(200.0)),
                  @ui_dsl.radius(14.0),
                  @ui_dsl.pad(14.0),
                  @ui_dsl.gap(6.0),
                  @ui_dsl.crt_glass(
                    scanlines=125.0,
                    curvature=0.48,
                    vignette=0.62,
                  ),
                  @ui_dsl.bg(@ui_protocol.Color::hex(0x064E3BU)),
                ]),
                test_id="creative-crt-monitor",
                children=[
                  @ui_dsl.text(
                    "CRT GLASS · SHADER IR",
                    size=11.5,
                    weight=@ui_protocol.FontWeight::Bold,
                    color=@ui_protocol.Color::hex(0x34D399U),
                  ),
                  @ui_dsl.text_dyn(
                    fn() {
                      let g_pct = (gain.get() * (100.0 : Float)).to_int()
                      let f_pct = (filter_freq.get() * (100.0 : Float)).to_int()
                      "GAIN \{g_pct}%  ·  FREQ \{f_pct}%"
                    },
                    size=12.0,
                    color=@ui_protocol.Color::hex(0xA7F3D0U),
                  ),
                  @ui_dsl.text(
                    "Targets: HLSL 5.0 / GLSL 330 / GLES 300",
                    size=10.5,
                    color=@ui_protocol.Color::hex(0x6EE7B7U),
                  ),
                  @ui_dsl.text(
                    "Uniform Bus: 32x f32 (128B single flush)",
                    size=10.5,
                    color=@ui_protocol.Color::hex(0x6EE7B7U),
                  ),
                ],
              ),
            ],
          ),
          // Lower Frost Glass Synth Controls (Knobs + Drum Pads + Transport)
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.radius(14.0),
              @ui_dsl.pad_xy(14.0, 12.0),
              @ui_dsl.gap(14.0),
              @ui_dsl.cross_gap(10.0),
              @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
              @ui_dsl.frost_glass(
                strength=0.58,
                blur=16.0,
                rim_intensity=0.40,
                tint=@ui_protocol.Color::rgba(15, 23, 42, 0.54),
              ),
            ]),
            test_id="creative-frost-console",
            children=[
              @ui_dsl.row(
                gap=12.0,
                cross_gap=8.0,
                flex_wrap=@ui_protocol.FlexWrap::Wrap,
                align=@ui_protocol.Align::Center,
                children=[
                  @ui_dsl.column(gap=4.0, align=@ui_protocol.Align::Center, children=[
                    @ui_shader.shader_box(
                      effect=@ui_shader.knob_effect(),
                      width=@ui_protocol.Size::Px(56.0),
                      height=@ui_protocol.Size::Px(56.0),
                      render_scale=0.6,
                      label="Gain Knob",
                      test_id="creative-knob-gain",
                      params=fn(u) {
                        u.set_float(0, gain.get() / (1.5 : Float))
                        u.set_float(1, beat_seq.get())
                        u.set_rgb(2, @ui_protocol.Color::hex(0x38BDF8U))
                      },
                    ),
                    @ui_dsl.text(
                      "GAIN",
                      size=10.0,
                      weight=@ui_protocol.FontWeight::SemiBold,
                      color=@ui_protocol.Color::hex(0xCBD5E1U),
                    ),
                  ]),
                  @ui_dsl.column(gap=4.0, align=@ui_protocol.Align::Center, children=[
                    @ui_shader.shader_box(
                      effect=@ui_shader.knob_effect(),
                      width=@ui_protocol.Size::Px(56.0),
                      height=@ui_protocol.Size::Px(56.0),
                      render_scale=0.6,
                      label="Filter Knob",
                      test_id="creative-knob-filter",
                      params=fn(u) {
                        u.set_float(0, filter_freq.get())
                        u.set_float(1, beat_seq.get())
                        u.set_rgb(2, @ui_protocol.Color::hex(0xEC4899U))
                      },
                    ),
                    @ui_dsl.text(
                      "FILTER",
                      size=10.0,
                      weight=@ui_protocol.FontWeight::SemiBold,
                      color=@ui_protocol.Color::hex(0xCBD5E1U),
                    ),
                  ]),
                  make_drum_pad(
                    "KICK",
                    pad0,
                    @ui_protocol.Color::hex(0x10B981U),
                    "creative-pad-0",
                  ),
                  make_drum_pad(
                    "SNARE",
                    pad1,
                    @ui_protocol.Color::hex(0xF59E0BU),
                    "creative-pad-1",
                  ),
                  make_drum_pad(
                    "HAT",
                    pad2,
                    @ui_protocol.Color::hex(0x38BDF8U),
                    "creative-pad-2",
                  ),
                  make_drum_pad(
                    "SYNTH",
                    pad3,
                    @ui_protocol.Color::hex(0xEC4899U),
                    "creative-pad-3",
                  ),
                ],
              ),
              @ui_dsl.row(
                gap=8.0,
                cross_gap=8.0,
                flex_wrap=@ui_protocol.FlexWrap::Wrap,
                align=@ui_protocol.Align::Center,
                children=[
                  @ui_widgets.button(
                    if is_zh0 {
                      "播放 / 暂停"
                    } else {
                      "Play / Pause"
                    },
                    variant=@ui_widgets.ButtonVariant::Primary,
                    test_id="creative-play-btn",
                    on_click=fn() { playing.update(fn(p) { !p }) },
                  ),
                  @ui_widgets.button(
                    if is_zh0 {
                      "触发节拍脉冲"
                    } else {
                      "Pulse Beat"
                    },
                    variant=@ui_widgets.ButtonVariant::Secondary,
                    test_id="creative-beat-btn",
                    on_click=fn() {
                      beat_seq.update(fn(t) { t + (0.12 : Float) })
                    },
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  )

  // Bottom 2-column grid: Synth Uniform Sliders + Weather Pane Glass Shader
  let synth_controls_card = @ui_widgets.card(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::all(16.0),
    gap=12.0,
    test_id="creative-synth-controls",
    children=[
      lab_text_dyn(
        fn() {
          if ctx.is_zh() {
            "音频着色器 Uniform 实时调参"
          } else {
            "Realtime Shader Uniform Controls"
          }
        },
        size=15.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color_fn=fn(t) { t.text_primary },
      ),
      @ui_widgets.segmented_control(
        track_key,
        [("0", "Aurora"), ("1", "Raindrop"), ("2", "Horizon"), ("3", "Solar")],
        test_id="creative-track-select",
        on_change=fn(_) { beat_seq.update(fn(t) { t + (0.08 : Float) }) },
      ),
      @ui_dsl.column(gap=4.0, children=[
        lab_text_dyn(
          fn() {
            let pct = (gain.get() * (100.0 : Float)).to_int()
            if ctx.is_zh() {
              "能量增益 (Gain / Slot 1): \{pct}%"
            } else {
              "Energy Gain (Slot 1): \{pct}%"
            }
          },
          size=12.0,
          color_fn=fn(t) { t.text_secondary },
        ),
        @ui_widgets.slider(
          gain,
          min=0.0,
          max=1.5,
          step=0.05,
          width=260.0,
          label="Shader Energy Gain",
          test_id="creative-gain-slider",
        ),
      ]),
      @ui_dsl.column(gap=4.0, children=[
        lab_text_dyn(
          fn() {
            let pct = (filter_freq.get() * (100.0 : Float)).to_int()
            if ctx.is_zh() {
              "滤波频移 (Filter / FFT): \{pct}%"
            } else {
              "Filter Frequency (FFT): \{pct}%"
            }
          },
          size=12.0,
          color_fn=fn(t) { t.text_secondary },
        ),
        @ui_widgets.slider(
          filter_freq,
          min=0.0,
          max=1.0,
          step=0.02,
          width=260.0,
          label="Filter Frequency",
          test_id="creative-freq-slider",
        ),
      ]),
    ],
  )

  let weather_pane_card = @ui_widgets.card(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::all(16.0),
    gap=12.0,
    test_id="creative-weather-card",
    children=[
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        cross_gap=6.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_dsl.column(style=@ui_dsl.Style::of([@ui_dsl.shrinkable()]), children=[
            lab_text_dyn(
              fn() {
                if ctx.is_zh() {
                  "凝露毛玻璃着色器 (weather_pane_effect)"
                } else {
                  "Condensation Weather Pane Shader"
                }
              },
              size=15.0,
              weight=@ui_protocol.FontWeight::SemiBold,
              color_fn=fn(t) { t.text_primary },
            ),
          ]),
          @ui_widgets.badge(
            "Dual Backdrop",
            variant=@ui_widgets.BadgeVariant::Accent,
          ),
        ],
      ),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(120.0),
          @ui_dsl.radius(12.0),
          @ui_dsl.pad(10.0),
          @ui_dsl.clip_overflow(enabled=true),
          @ui_dsl.bg_gradient(
            @ui_protocol.Gradient::linear(
              @ui_protocol.Color::hex(0x0EA5E9U),
              @ui_protocol.Color::hex(0x6366F1U),
              angle_deg=35.0,
            ),
          ),
        ]),
        children=[
          @ui_shader.shader_box(
            effect=@ui_shader.weather_pane_effect(),
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Fill,
            radius=10.0,
            render_scale=0.45,
            textures=weather_textures,
            label="Weather Pane Shader",
            test_id="creative-weather-shader",
            params=fn(u) {
              u.set_float(0, frost_amount.get())
              u.set_float(1, rain_clarity.get())
              u.set_float(2, 0.78)
            },
            children=[
              @ui_dsl.column(padding=@ui_protocol.Edge::all(10.0), gap=4.0, children=[
                @ui_dsl.text(
                  "18°C · Tokyo Rain",
                  size=15.0,
                  weight=@ui_protocol.FontWeight::Bold,
                  color=@ui_protocol.Color::hex(0xF8FAFCU),
                ),
                @ui_dsl.text(
                  "backdrop_at + raw_backdrop_at + noise_tile(2)",
                  size=11.0,
                  color=@ui_protocol.Color::rgba(241, 245, 249, 0.85),
                ),
              ]),
            ],
          ),
        ],
      ),
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=12.0,
        cross_gap=8.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          @ui_dsl.column(gap=4.0, children=[
            lab_text_dyn(
              fn() {
                let p = (frost_amount.get() * (100.0 : Float)).to_int()
                if ctx.is_zh() {
                  "雾度: \{p}%"
                } else {
                  "Frost: \{p}%"
                }
              },
              size=11.5,
              color_fn=fn(t) { t.text_secondary },
            ),
            @ui_widgets.slider(
              frost_amount,
              min=0.0,
              max=1.0,
              step=0.05,
              width=150.0,
              label="Weather Frost",
              test_id="creative-frost-slider",
            ),
          ]),
          @ui_dsl.column(gap=4.0, children=[
            lab_text_dyn(
              fn() {
                let p = (rain_clarity.get() * (100.0 : Float)).to_int()
                if ctx.is_zh() {
                  "雨滴清晰度: \{p}%"
                } else {
                  "Droplets: \{p}%"
                }
              },
              size=11.5,
              color_fn=fn(t) { t.text_secondary },
            ),
            @ui_widgets.slider(
              rain_clarity,
              min=0.0,
              max=1.0,
              step=0.05,
              width=150.0,
              label="Rain Droplets",
              test_id="creative-rain-slider",
            ),
          ]),
        ],
      ),
    ],
  )

  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    gap=14.0,
    test_id="creative-tab-shader",
    children=[
      stage,
      @chrome.demo_grid([synth_controls_card, weather_pane_card]),
    ],
  )
}

///|
fn render_gpu_fluid_tab(ctx : @core.StudioContext) -> @ui_dsl.Node {
  let is_zh0 = ctx.is_zh_peek()

  // --- 1. Multi-Layer GPU Paint Canvas ---
  let canvas_w : Int32 = 360
  let canvas_h : Int32 = 220
  let paint_canvas = @ui_gpu.MultiLayerCanvas::new(
    width=canvas_w,
    height=canvas_h,
  )
  let glow_layer = paint_canvas.add_layer(
    "Neon Glow",
    blend_mode=@ui_gpu.LayerBlendMode::Additive,
    opacity=0.88,
  )
  seed_paint_canvas(paint_canvas, glow_layer)

  let swatches : Array[(String, @ui_protocol.Color)] = [
    ("Cyan", @ui_protocol.Color::hex(0x06B6D4U)),
    ("Magenta", @ui_protocol.Color::hex(0xEC4899U)),
    ("Emerald", @ui_protocol.Color::hex(0x10B981U)),
    ("Amber", @ui_protocol.Color::hex(0xF59E0BU)),
    ("Violet", @ui_protocol.Color::hex(0x8B5CF6U)),
  ]
  let brush_color_idx = @ui_reactive.use_signal(0)
  let brush_size = @ui_reactive.use_signal((7.0 : Float))
  let paint_layer_key = @ui_reactive.use_signal("glow")
  let stroke_count = @ui_reactive.use_signal(2)

  let active_brush_color = fn() -> @ui_protocol.Color {
    let idx = brush_color_idx.peek()
    if idx >= 0 && idx < swatches.length() {
      swatches[idx].1
    } else {
      @ui_protocol.Color::hex(0x06B6D4U)
    }
  }
  let active_layer_idx = fn() -> Int32 {
    if paint_layer_key.peek() == "base" {
      0
    } else {
      glow_layer
    }
  }

  let paint_node = @ui_gpu.gpu_paint_canvas(
    canvas=paint_canvas,
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Px(220.0),
    radius=12.0,
    label="Interactive GPU Paint Canvas",
    test_id="lab-gpu-paint-canvas",
  )
  let paint_rect = @ui_dsl.use_node_rect(paint_node)
  let is_drawing : Ref[Bool] = Ref(false)
  let prev_pt : Ref[@ui_gpu.StrokePoint?] = Ref(None)

  let to_canvas_pt = fn(lx : Float, ly : Float) -> @ui_gpu.StrokePoint {
    let r = paint_rect.peek()
    let sx = if r.width > (1.0 : Float) {
      lx * Float::from_int(canvas_w) / r.width
    } else {
      lx
    }
    let sy = if r.height > (1.0 : Float) {
      ly * Float::from_int(canvas_h) / r.height
    } else {
      ly
    }
    { x: sx, y: sy, pressure: 0.9, }
  }

  let paint_hid = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        local_x~,
        local_y~,
        ..
      ) => {
        is_drawing.val = true
        let pt = to_canvas_pt(local_x, local_y)
        prev_pt.val = Some(pt)
        paint_canvas.stroke_segment(
          active_layer_idx(),
          pt,
          pt,
          color=active_brush_color(),
          base_radius=brush_size.peek(),
          hardness=0.65,
        )
        ignore(paint_canvas.publish())
        stroke_count.update(fn(c) { c + 1 })
      }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        local_x~,
        local_y~,
        ..
      ) =>
        if is_drawing.val {
          let pt = to_canvas_pt(local_x, local_y)
          let p0 = prev_pt.val.unwrap_or(pt)
          paint_canvas.stroke_segment(
            active_layer_idx(),
            p0,
            pt,
            color=active_brush_color(),
            base_radius=brush_size.peek(),
            hardness=0.65,
          )
          prev_pt.val = Some(pt)
          ignore(paint_canvas.publish())
        }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        ..
      ) => {
        is_drawing.val = false
        prev_pt.val = None
      }
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    paint_node.id(),
    @ui_protocol.EventKind::PointerDown,
    paint_hid,
  )
  @ui_protocol.emit_bind_event(
    paint_node.id(),
    @ui_protocol.EventKind::PointerMove,
    paint_hid,
  )
  @ui_protocol.emit_bind_event(
    paint_node.id(),
    @ui_protocol.EventKind::PointerUp,
    paint_hid,
  )
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(paint_hid) })

  let swatch_nodes : Array[@ui_dsl.Node] = []
  for i in 0..<swatches.length() {
    let idx = i
    let (cname, col) = swatches[idx]
    let pill = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(26.0),
        @ui_dsl.h(26.0),
        @ui_dsl.radius(13.0),
        @ui_dsl.bg(col),
        @ui_dsl.border_dyn(fn() {
          if brush_color_idx.get() == idx {
            (2.5, @ui_dsl.use_theme().text_primary)
          } else {
            (1.0, @ui_dsl.use_theme().border_subtle)
          }
        }),
        @ui_dsl.animate(@ui_protocol.Transition::snappy()),
      ]),
      test_id="lab-paint-swatch-\{idx}",
    )
    swatch_nodes.push(
      lab_bind_clickable(pill, "Select brush color \{cname}", fn() {
        brush_color_idx.set(idx)
      }),
    )
  }

  let paint_card = @ui_widgets.card(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::all(16.0),
    gap=12.0,
    test_id="lab-paint-card",
    children=[
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        cross_gap=6.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          lab_text_dyn(
            fn() {
              if ctx.is_zh() {
                "GPU 多图层绘画画板 (StreamingSurface)"
              } else {
                "GPU Multi-Layer Paint Canvas"
              }
            },
            size=15.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_primary },
          ),
          lab_text_dyn(
            fn() {
              let n = stroke_count.get()
              if ctx.is_zh() {
                "笔触: \{n}"
              } else {
                "Strokes: \{n}"
              }
            },
            size=11.5,
            color_fn=fn(t) { t.text_muted },
          ),
        ],
      ),
      paint_node,
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=10.0,
        cross_gap=8.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_dsl.row(
            gap=8.0,
            cross_gap=6.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            align=@ui_protocol.Align::Center,
            children=swatch_nodes,
          ),
          @ui_widgets.segmented_control(
            paint_layer_key,
            [("base", "Normal"), ("glow", "Additive Glow")],
            test_id="lab-paint-layer",
          ),
        ],
      ),
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=12.0,
        cross_gap=8.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_dsl.column(gap=4.0, children=[
            lab_text_dyn(
              fn() {
                let sz = brush_size.get().to_int()
                if ctx.is_zh() {
                  "笔刷半径: \{sz}px"
                } else {
                  "Brush Size: \{sz}px"
                }
              },
              size=12.0,
              color_fn=fn(t) { t.text_secondary },
            ),
            @ui_widgets.slider(
              brush_size,
              min=2.0,
              max=18.0,
              step=1.0,
              width=170.0,
              label="Brush Size",
              test_id="lab-paint-size",
            ),
          ]),
          @ui_dsl.row(
            gap=8.0,
            cross_gap=6.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            children=[
              @ui_widgets.button(
                if is_zh0 {
                  "绘制样条"
                } else {
                  "Demo Stroke"
                },
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="lab-paint-demo-stroke",
                on_click=fn() {
                  let k = stroke_count.peek().to_double() * 0.85
                  let pts : Array[@ui_gpu.StrokePoint] = []
                  for i in 0..<24 {
                    let u = i.to_double() / 23.0
                    let x = Float::from_double(30.0 + u * 300.0)
                    let y = Float::from_double(
                      110.0 + @math.sin(u * 7.5 + k) * 60.0,
                    )
                    let p = Float::from_double(
                      0.4 + @math.sin(u * 3.14159) * 0.7,
                    )
                    pts.push({ x, y, pressure: p, })
                  }
                  paint_canvas.stroke_polyline(
                    active_layer_idx(),
                    pts,
                    color=active_brush_color(),
                    base_radius=brush_size.peek(),
                    hardness=0.6,
                  )
                  ignore(paint_canvas.publish())
                  stroke_count.update(fn(c) { c + 1 })
                },
              ),
              @ui_widgets.button(
                if is_zh0 {
                  "清空"
                } else {
                  "Clear"
                },
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="lab-paint-clear",
                on_click=fn() {
                  paint_canvas.clear_layer(0)
                  paint_canvas.clear_layer(glow_layer)
                  ignore(paint_canvas.publish())
                  stroke_count.set(0)
                },
              ),
            ],
          ),
        ],
      ),
    ],
  )

  // --- 2. 3D Particle Fluid Studio ---
  let fluid_sim = @ui_gpu.FluidSim3D::new(
    width=360,
    height=220,
    particle_count=260,
    material=@ui_gpu.FluidMaterial::Water,
  )
  fluid_sim.apply_impulse(0.0, -0.3, strength=2.6)
  for _ in 0..<8 {
    fluid_sim.step(0.016)
  }

  let fluid_mode = @ui_reactive.use_signal("water")
  let impulse_count = @ui_reactive.use_signal(1)

  let apply_fluid_impulse = fn(nx : Double, ny : Double) -> Unit {
    fluid_sim.apply_impulse(nx, ny, strength=3.0)
    for _ in 0..<4 {
      fluid_sim.step(0.016)
    }
    ignore(fluid_sim.publish())
    impulse_count.update(fn(c) { c + 1 })
  }

  let fluid_node = @ui_gpu.fluid_viewport(
    sim=fluid_sim,
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Px(220.0),
    radius=12.0,
    label="3D Particle Fluid Viewport",
    test_id="lab-fluid-viewport",
    children=[
      @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Absolute,
        top=10.0,
        left=10.0,
        z_index=5,
        style=@ui_dsl.Style::of([
          @ui_dsl.pad_xy(10.0, 5.0),
          @ui_dsl.radius(12.0),
          @ui_dsl.frost_glass(
            strength=0.45,
            blur=12.0,
            rim_intensity=0.35,
            tint=@ui_protocol.Color::rgba(15, 23, 42, 0.58),
          ),
        ]),
        children=[
          @ui_dsl.text_dyn(
            fn() {
              let mat = match fluid_mode.get() {
                "lava" => "Lava"
                "plasma" => "Plasma"
                _ => "Water"
              }
              "\{mat} · 260 Particles · Impulses: \{impulse_count.get()}"
            },
            size=11.0,
            weight=@ui_protocol.FontWeight::Bold,
            color=@ui_protocol.Color::hex(0xF8FAFCU),
          ),
        ],
      ),
    ],
  )
  let fluid_rect = @ui_dsl.use_node_rect(fluid_node)
  let fluid_hid = @ui_protocol.register_handler(fn(evt) {
    if evt
      is @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        local_x~,
        local_y~,
        ..
      ) {
      let r = fluid_rect.peek()
      let nx = if r.width > (1.0 : Float) {
        (local_x / r.width).to_double() * 2.0 - 1.0
      } else {
        0.0
      }
      let ny = if r.height > (1.0 : Float) {
        1.0 - (local_y / r.height).to_double() * 2.0
      } else {
        0.0
      }
      apply_fluid_impulse(nx, ny)
    }
  })
  @ui_protocol.emit_bind_event(
    fluid_node.id(),
    @ui_protocol.EventKind::PointerDown,
    fluid_hid,
  )
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(fluid_hid) })

  let fluid_card = @ui_widgets.card(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::all(16.0),
    gap=12.0,
    test_id="lab-fluid-card",
    children=[
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        cross_gap=6.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          lab_text_dyn(
            fn() {
              if ctx.is_zh() {
                "3D 粒子流体视口 (ExternalGpuTexture)"
              } else {
                "3D Particle Fluid Studio"
              }
            },
            size=15.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_primary },
          ),
          @ui_widgets.badge(
            "SharedGpuDevice",
            variant=@ui_widgets.BadgeVariant::Accent,
          ),
        ],
      ),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(220.0),
          @ui_dsl.radius(12.0),
          @ui_dsl.clip_overflow(enabled=true),
        ]),
        children=[fluid_node],
      ),
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=10.0,
        cross_gap=8.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_widgets.segmented_control(
            fluid_mode,
            [("water", "Water"), ("lava", "Lava"), ("plasma", "Plasma")],
            test_id="lab-fluid-material",
            on_change=fn(mode) {
              let mat = match mode {
                "lava" => @ui_gpu.FluidMaterial::Lava
                "plasma" => @ui_gpu.FluidMaterial::Plasma
                _ => @ui_gpu.FluidMaterial::Water
              }
              fluid_sim.set_material(mat)
              fluid_sim.step(0.016)
              ignore(fluid_sim.publish())
            },
          ),
          @ui_dsl.row(
            gap=8.0,
            cross_gap=6.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            children=[
              @ui_widgets.button(
                if is_zh0 {
                  "施加脉冲"
                } else {
                  "Trigger Impulse"
                },
                variant=@ui_widgets.ButtonVariant::Primary,
                test_id="lab-fluid-impulse",
                on_click=fn() {
                  let k = impulse_count.peek().to_double()
                  apply_fluid_impulse(@math.sin(k) * 0.55, -0.25)
                },
              ),
              @ui_widgets.button(
                if is_zh0 {
                  "步进 +10 帧"
                } else {
                  "Step +10"
                },
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="lab-fluid-step",
                on_click=fn() {
                  for _ in 0..<10 {
                    fluid_sim.step(0.016)
                  }
                  ignore(fluid_sim.publish())
                },
              ),
            ],
          ),
        ],
      ),
      lab_text_dyn(
        fn() {
          if ctx.is_zh() {
            "提示：可在左侧画板直接拖拽绘制，或直接点击右侧 3D 流体容器施加局部漩涡冲击。"
          } else {
            "Tip: drag directly on the paint canvas or click inside the 3D fluid tank to inject a local splash."
          }
        },
        size=11.5,
        color_fn=fn(t) { t.text_muted },
      ),
    ],
  )

  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    gap=14.0,
    test_id="creative-tab-gpu",
    children=[@chrome.demo_grid([paint_card, fluid_card])],
  )
}

///|
fn render_vector_lottie_tab(ctx : @core.StudioContext) -> @ui_dsl.Node {
  let is_zh0 = ctx.is_zh_peek()
  let wave_amp = @ui_reactive.use_signal((65.0 : Float))
  let wave_freq = @ui_reactive.use_signal((3.0 : Float))
  let wave_playing = @ui_reactive.use_signal(true)
  let svg_playing = @ui_reactive.use_signal(true)
  let svg_replay = @ui_reactive.use_signal(0)
  let lottie_playing = @ui_reactive.use_signal(true)
  let lottie_replay = @ui_reactive.use_signal(0)
  let lottie_scrub = @ui_reactive.use_signal((65.0 : Float))
  let lottie_scrub_d = @ui_reactive.use_signal(0.65)
  let lottie_speed_key = @ui_reactive.use_signal("1.0")

  let _ = @ui_reactive.use_effect(fn() {
    lottie_scrub_d.set(lottie_scrub.get().to_double() / 100.0)
  })

  // --- 1. Procedural Vector Canvas Card ---
  let vector_card = @ui_widgets.card(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::all(16.0),
    gap=12.0,
    test_id="lab-vector-canvas-card",
    children=[
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        cross_gap=6.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          lab_text_dyn(
            fn() {
              if ctx.is_zh() {
                "实时矢量画布 (@ui_svg.canvas)"
              } else {
                "Procedural Vector Canvas (@ui_svg.canvas)"
              }
            },
            size=15.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_primary },
          ),
          @ui_widgets.switch_toggle(
            wave_playing,
            label="120Hz",
            test_id="lab-wave-toggle",
          ),
        ],
      ),
      @ui_svg.canvas(
        width=360.0,
        height=136.0,
        animate=true,
        radius=12.0,
        label="Procedural Vector Wave Art",
        test_id="lab-vector-canvas",
        fn(surface, elapsed_ms) {
          let w = surface.width().to_double()
          let h = surface.height().to_double()
          let is_dark = ctx.theme_sig.peek().mode == @ui_dsl.ThemeMode::Dark
          let bg_c = if is_dark {
            @ui_protocol.Color::hex(0x0F172AU)
          } else {
            @ui_protocol.Color::hex(0xF1F5F9U)
          }
          surface.clear(color=bg_c)
          let amp = 10.0 + wave_amp.peek().to_double() / 100.0 * 36.0
          let freq = wave_freq.peek().to_double()
          let phase = if wave_playing.peek() {
            elapsed_ms * 0.0042
          } else {
            0.8
          }

          let grid_c = if is_dark {
            @ui_protocol.Color::rgba(148, 163, 184, 0.18)
          } else {
            @ui_protocol.Color::rgba(100, 116, 139, 0.18)
          }
          let grid_pb = @ui_svg.PathBuilder::new()
          grid_pb.add_line(14.0, h * 0.5, w - 14.0, h * 0.5)
          surface.stroke_path(
            grid_pb.build(),
            @ui_svg.StrokeStyle::solid(grid_c, width=1.0),
          )

          let wave_pb = @ui_svg.PathBuilder::new()
          let fill_pb = @ui_svg.PathBuilder::new()
          let steps = 54
          for i in 0..<=steps {
            let u = i.to_double() / steps.to_double()
            let x = 14.0 + u * (w - 28.0)
            let env = @math.sin(u * 3.1415926535)
            let y = h * 0.5 +
              @math.sin(u * 3.1415926535 * 2.0 * freq + phase) * amp * env +
              @math.cos(u * 6.283185 - phase * 0.65) * (amp * 0.3) * env
            if i == 0 {
              wave_pb.move_to(x, y)
              fill_pb.move_to(x, h - 8.0)
              fill_pb.line_to(x, y)
            } else {
              wave_pb.line_to(x, y)
              fill_pb.line_to(x, y)
            }
          }
          fill_pb.line_to(w - 14.0, h - 8.0)
          fill_pb.close()
          surface.fill_path(
            fill_pb.build(),
            @ui_svg.VectorPaint::LinearGradient(
              x0=0.0,
              y0=12.0,
              x1=0.0,
              y1=h - 8.0,
              stops=[
                {
                  offset: 0.0,
                  color: @ui_protocol.Color::rgba(99, 102, 241, 0.32),
                },
                {
                  offset: 1.0,
                  color: @ui_protocol.Color::rgba(16, 185, 129, 0.03),
                },
              ],
            ),
          )
          let stroke_grad = @ui_svg.VectorPaint::LinearGradient(
            x0=14.0,
            y0=0.0,
            x1=w - 14.0,
            y1=0.0,
            stops=[
              { offset: 0.0, color: @ui_protocol.Color::hex(0x6366F1U), },
              { offset: 0.5, color: @ui_protocol.Color::hex(0x06B6D4U), },
              { offset: 1.0, color: @ui_protocol.Color::hex(0x10B981U), },
            ],
          )
          surface.stroke_path(wave_pb.build(), {
            ..@ui_svg.StrokeStyle::solid(
              @ui_protocol.Color::hex(0x6366F1U),
              width=3.0,
            ),
            paint: stroke_grad,
          })
          true
        },
      ),
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=12.0,
        cross_gap=8.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          @ui_dsl.column(gap=4.0, children=[
            lab_text_dyn(
              fn() {
                let v = wave_amp.get().to_int()
                if ctx.is_zh() {
                  "振幅: \{v}%"
                } else {
                  "Amplitude: \{v}%"
                }
              },
              size=11.5,
              color_fn=fn(t) { t.text_secondary },
            ),
            @ui_widgets.slider(
              wave_amp,
              min=10.0,
              max=100.0,
              step=1.0,
              width=155.0,
              label="Wave Amplitude",
              test_id="lab-wave-amp",
            ),
          ]),
          @ui_dsl.column(gap=4.0, children=[
            lab_text_dyn(
              fn() {
                let f = wave_freq.get().to_int()
                if ctx.is_zh() {
                  "谐波频率: \{f}x"
                } else {
                  "Harmonics: \{f}x"
                }
              },
              size=11.5,
              color_fn=fn(t) { t.text_secondary },
            ),
            @ui_widgets.slider(
              wave_freq,
              min=1.0,
              max=6.0,
              step=1.0,
              width=155.0,
              label="Wave Frequency",
              test_id="lab-wave-freq",
            ),
          ]),
        ],
      ),
    ],
  )

  // --- 2. Lottie Stage with Scrubber & Speed Controls ---
  let make_orbit_at_speed = fn(spd : Double) -> @ui_dsl.Node {
    @ui_lottie.lottie_view(
      @ui_lottie.lottie_orbit_loader_json(),
      width=82.0,
      height=82.0,
      playing=lottie_playing,
      loop_anim=true,
      speed=spd,
      label="Orbit Loader Lottie",
      test_id="lab-lottie-orbit",
    )
  }

  let lottie_card = @ui_widgets.card(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::all(16.0),
    gap=12.0,
    test_id="lab-lottie-card",
    children=[
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        cross_gap=6.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          lab_text_dyn(
            fn() {
              if ctx.is_zh() {
                "Lottie 120Hz 动效舞台"
              } else {
                "Lottie 120Hz Stage"
              }
            },
            size=15.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_primary },
          ),
          @ui_dsl.row(gap=6.0, children=[
            @ui_widgets.button(
              if is_zh0 {
                "播放 / 暂停"
              } else {
                "Play / Pause"
              },
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="lab-lottie-play",
              on_click=fn() { lottie_playing.update(fn(p) { !p }) },
            ),
            @ui_widgets.button(
              if is_zh0 {
                "重播"
              } else {
                "Replay"
              },
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="lab-lottie-replay",
              on_click=fn() { lottie_replay.update(fn(n) { n + 1 }) },
            ),
          ]),
        ],
      ),
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=16.0,
        cross_gap=10.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        children=[
          @ui_dsl.show(
            fn() { lottie_speed_key.get() == "0.5" },
            fallback=fn() {
              @ui_dsl.show(
                fn() { lottie_speed_key.get() == "2.0" },
                fallback=fn() { make_orbit_at_speed(1.0) },
                fn() { make_orbit_at_speed(2.0) },
              )
            },
            fn() { make_orbit_at_speed(0.5) },
          ),
          @ui_lottie.lottie_view(
            @ui_lottie.lottie_success_check_json(),
            width=82.0,
            height=82.0,
            replay_trigger=lottie_replay,
            loop_anim=false,
            label="Success Check Lottie",
            test_id="lab-lottie-success",
          ),
          @ui_dsl.column(gap=6.0, align=@ui_protocol.Align::Center, children=[
            @ui_lottie.lottie_view(
              @ui_lottie.lottie_success_check_json(),
              width=68.0,
              height=68.0,
              progress=lottie_scrub_d,
              label="Scrubbed Lottie Check",
              test_id="lab-lottie-scrub-view",
            ),
            lab_text_dyn(
              fn() {
                let pct = lottie_scrub.get().to_int()
                if ctx.is_zh() {
                  "进度: \{pct}%"
                } else {
                  "Scrub: \{pct}%"
                }
              },
              size=11.0,
              color_fn=fn(t) { t.text_muted },
            ),
          ]),
        ],
      ),
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=12.0,
        cross_gap=8.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_widgets.slider(
            lottie_scrub,
            min=0.0,
            max=100.0,
            step=1.0,
            width=165.0,
            label="Lottie Progress Scrubber",
            test_id="lab-lottie-scrub",
          ),
          @ui_widgets.segmented_control(
            lottie_speed_key,
            [("0.5", "0.5x"), ("1.0", "1.0x"), ("2.0", "2.0x")],
            test_id="lab-lottie-speed",
          ),
        ],
      ),
    ],
  )

  // --- 3. SMIL Animated SVG & Iconify Gallery ---
  let smil_card = @ui_widgets.card(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::all(16.0),
    gap=12.0,
    test_id="lab-smil-gallery",
    children=[
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=10.0,
        cross_gap=6.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          lab_text_dyn(
            fn() {
              if ctx.is_zh() {
                "Iconify SVG 与 line-md SMIL 动画图标画廊"
              } else {
                "Iconify SVG & line-md SMIL Icon Gallery"
              }
            },
            size=15.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_primary },
          ),
          @ui_dsl.row(
            gap=10.0,
            cross_gap=6.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            align=@ui_protocol.Align::Center,
            children=[
              @ui_widgets.switch_toggle(
                svg_playing,
                label=if is_zh0 { "播放 SMIL" } else { "Play SMIL" },
                test_id="lab-smil-playing",
              ),
              @ui_widgets.button(
                if is_zh0 {
                  "重播动画"
                } else {
                  "Replay SMIL"
                },
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="lab-smil-replay",
                on_click=fn() { svg_replay.update(fn(n) { n + 1 }) },
              ),
            ],
          ),
        ],
      ),
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=16.0,
        cross_gap=12.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        children=[
          lab_text_dyn(
            fn() {
              if ctx.is_zh() {
                "静态主题图标："
              } else {
                "Theme Icons:"
              }
            },
            size=12.0,
            color_fn=fn(t) { t.text_muted },
          ),
          @ui_svg.svg_icon(
            @ui_svg.icon_iconify_sparkles(),
            size=26.0,
            follow_theme=true,
            label="Sparkles",
          ),
          @ui_svg.svg_icon(
            @ui_svg.icon_iconify_palette(),
            size=26.0,
            follow_theme=true,
            label="Palette",
          ),
          @ui_svg.svg_icon(
            @ui_svg.icon_iconify_sliders(),
            size=26.0,
            follow_theme=true,
            label="Sliders",
          ),
          @ui_svg.svg_icon(
            @ui_svg.icon_iconify_layers(),
            size=26.0,
            follow_theme=true,
            label="Layers",
          ),
          @ui_svg.svg_icon(
            @ui_svg.icon_iconify_rocket(),
            size=26.0,
            color=@ui_protocol.Color::hex(0x4F46E5U),
            label="Rocket",
          ),
          @ui_widgets.divider(vertical=true),
          lab_text_dyn(
            fn() { if ctx.is_zh() { "SMIL 动态：" } else { "SMIL Live:" } },
            size=12.0,
            color_fn=fn(t) { t.text_muted },
          ),
          @ui_svg.svg_animated(
            @ui_svg.icon_line_md_loading_loop(),
            size=28.0,
            color=@ui_protocol.Color::hex(0x6366F1U),
            playing=svg_playing,
            label="Loading Loop",
          ),
          @ui_svg.svg_animated(
            @ui_svg.icon_line_md_confirm_circle(),
            size=28.0,
            color=@ui_protocol.Color::hex(0x10B981U),
            playing=svg_playing,
            replay_trigger=svg_replay,
            label="Confirm Circle",
            test_id="lab-smil-confirm",
          ),
          @ui_svg.svg_animated(
            @ui_svg.icon_line_md_sun(),
            size=28.0,
            color=@ui_protocol.Color::hex(0xF59E0BU),
            playing=svg_playing,
            label="Sun",
          ),
          @ui_svg.svg_animated(
            @ui_svg.icon_line_md_moon(),
            size=28.0,
            color=@ui_protocol.Color::hex(0x818CF8U),
            playing=svg_playing,
            replay_trigger=svg_replay,
            label="Moon",
          ),
          @ui_svg.svg_animated(
            @ui_svg.icon_line_md_bell_alert(),
            size=28.0,
            color=@ui_protocol.Color::hex(0xEF4444U),
            playing=svg_playing,
            label="Bell Alert",
          ),
        ],
      ),
    ],
  )

  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    gap=14.0,
    test_id="creative-tab-vector",
    children=[@chrome.demo_grid([vector_card, lottie_card]), smil_card],
  )
}

///|
fn render_creative_gpu_lab(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let is_zh0 = ctx.is_zh_peek()
  let active_tab = @ui_reactive.use_signal("shader-audio")

  let lab_tabs = @ui_widgets.tabs(
    active_tab,
    [
      @ui_widgets.TabItem::new(
        id="shader-audio",
        label=if is_zh0 {
          "Shader 与音频控制台"
        } else {
          "Shader & Audio Deck"
        },
        fn() { render_shader_audio_tab(ctx) },
      ),
      @ui_widgets.TabItem::new(
        id="gpu-fluid",
        label=if is_zh0 {
          "GPU 绘画与 3D 流体"
        } else {
          "GPU Paint & 3D Fluid"
        },
        fn() { render_gpu_fluid_tab(ctx) },
      ),
      @ui_widgets.TabItem::new(
        id="vector-lottie",
        label=if is_zh0 {
          "矢量画布与 Lottie 舞台"
        } else {
          "Vector Canvas & Lottie"
        },
        fn() { render_vector_lottie_tab(ctx) },
      ),
    ],
    test_id="creative-gpu-tabs",
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=if is_zh0 {
          "创意 GPU / Shader / 向量与音频控制台"
        } else {
          "Creative GPU, Shader & Vector Studio"
        },
        subtitle=if is_zh0 {
          "聚合 MoonBit 强类型 Shader DSL、毛玻璃材质、多图层 GPU 绘画画板、3D 粒子流体模拟与 120Hz 矢量/Lottie 舞台。"
        } else {
          "Flagship visual studio combining typed MoonBit Shader DSL, glass materials, multi-layer GPU paint, 3D particle fluids, and 120Hz SVG/Lottie stages."
        },
        badge="GPU",
        test_id="creative-gpu-header",
      ),
      lab_tabs,
    ],
    test_id="lab-creative-gpu-page",
  )

  let toc : Array[(String, String)] = if is_zh0 {
    [
      ("shader-audio", "Shader 与音频控制台"),
      ("gpu-fluid", "GPU 绘画与 3D 流体"),
      ("vector-lottie", "矢量画布与 Lottie 舞台"),
    ]
  } else {
    [
      ("shader-audio", "Shader & Audio Deck"),
      ("gpu-fluid", "GPU Paint & 3D Fluid"),
      ("vector-lottie", "Vector Canvas & Lottie"),
    ]
  }

  (page, toc)
}
