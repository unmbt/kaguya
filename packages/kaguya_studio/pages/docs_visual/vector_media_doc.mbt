///|
fn svg_icon_chip(label : String, icon_node : @ui_dsl.Node) -> @ui_dsl.Node {
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.min_width(@ui_protocol.Size::Px(82.0)),
      @ui_dsl.pad_xy(10.0, 10.0),
      @ui_dsl.gap(6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[
      icon_node,
      vdoc_text(label, size=11.0, color_fn=fn(t) { t.text_secondary }),
    ],
  )
}

///|
fn svg_and_canvas_demo(ctx : @core.StudioContext, is_zh : Bool) -> @ui_dsl.Node {
  let smil_playing = @ui_reactive.use_signal(true)
  let smil_replay : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let ring_count : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    (4.0 : Float),
  )
  let wave_freq : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    (3.0 : Float),
  )
  let code =
    #|@ui_svg.svg_icon(@ui_svg.icon_iconify_sparkles(), size=24.0, follow_theme=true)
    #|@ui_svg.svg_animated(@ui_svg.icon_line_md_loading_loop(), size=28.0, playing=smil_playing)
    #|@ui_svg.canvas(width=240.0, height=136.0, radius=10.0, fn(surface, _t) {
    #|  let t = @ui_dsl.use_theme()
    #|  let pb = @ui_svg.PathBuilder::new()
    #|  pb.add_circle(120.0, 68.0, 42.0)
    #|  surface.stroke_path(pb.build(), @ui_svg.StrokeStyle::solid(t.accent_primary, width=2.0))
    #|  false
    #|})
  @chrome.demo_card(
    ctx,
    title=if is_zh {
      "SVG 图标 + SMIL 动效 + 2D 矢量画布"
    } else {
      "SVG Icons + SMIL Animation + 2D Vector Canvas"
    },
    description=if is_zh {
      "静态 Iconify 与 SMIL line-md 图标自动跟随主题 currentColor；下方 2D VectorCanvas 实时绘制同心几何环与谐波曲线。"
    } else {
      "Static Iconify and SMIL line-md icons follow theme currentColor; the custom 2D VectorCanvas below draws concentric rings and harmonic waves."
    },
    code~,
    test_id="doc-vector-svg",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        vdoc_text(
          if is_zh {
            "内置静态 Iconify 图标（follow_theme=true，自动缓存 RGBA8）"
          } else {
            "Built-in Static Iconify Icons (follow_theme=true, cached RGBA8)"
          },
          size=12.5,
          weight=@ui_protocol.FontWeight::SemiBold,
          color_fn=fn(t) { t.text_secondary },
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            svg_icon_chip(
              "sparkles",
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_sparkles(),
                size=24.0,
                follow_theme=true,
                label="Sparkles icon",
              ),
            ),
            svg_icon_chip(
              "palette",
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_palette(),
                size=24.0,
                follow_theme=true,
                label="Palette icon",
              ),
            ),
            svg_icon_chip(
              "layers",
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_layers(),
                size=24.0,
                follow_theme=true,
                label="Layers icon",
              ),
            ),
            svg_icon_chip(
              "rocket",
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_rocket(),
                size=24.0,
                follow_theme=true,
                label="Rocket icon",
              ),
            ),
            svg_icon_chip(
              "sliders",
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_sliders(),
                size=24.0,
                follow_theme=true,
                label="Sliders icon",
              ),
            ),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          children=[
            vdoc_text(
              if is_zh {
                "SMIL line-md 渲染线程矢量动画"
              } else {
                "SMIL line-md Render-Thread Animated Icons"
              },
              size=12.5,
              weight=@ui_protocol.FontWeight::SemiBold,
              color_fn=fn(t) { t.text_secondary },
            ),
            @ui_dsl.row(gap=6.0, children=[
              @ui_widgets.button(
                if is_zh {
                  "播放 / 暂停"
                } else {
                  "Play / Pause"
                },
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="doc-svg-smil-toggle",
                on_click=fn() { smil_playing.update(fn(v) { !v }) },
              ),
              @ui_widgets.button(
                if is_zh {
                  "重播 SMIL"
                } else {
                  "Replay SMIL"
                },
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="doc-svg-smil-replay",
                on_click=fn() { smil_replay.update(fn(v) { v + 1 }) },
              ),
            ]),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            svg_icon_chip(
              "loading",
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_loading_loop(),
                size=26.0,
                follow_theme=true,
                playing=smil_playing,
                replay_trigger=smil_replay,
                label="Loading loop SMIL",
              ),
            ),
            svg_icon_chip(
              "confirm",
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_confirm_circle(),
                size=26.0,
                follow_theme=true,
                playing=smil_playing,
                replay_trigger=smil_replay,
                label="Confirm circle SMIL",
              ),
            ),
            svg_icon_chip(
              "sun",
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_sun(),
                size=26.0,
                follow_theme=true,
                playing=smil_playing,
                replay_trigger=smil_replay,
                label="Sun SMIL",
              ),
            ),
            svg_icon_chip(
              "moon",
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_moon(),
                size=26.0,
                follow_theme=true,
                playing=smil_playing,
                replay_trigger=smil_replay,
                label="Moon SMIL",
              ),
            ),
            svg_icon_chip(
              "bell",
              @ui_svg.svg_animated(
                @ui_svg.icon_line_md_bell_alert(),
                size=26.0,
                follow_theme=true,
                playing=smil_playing,
                replay_trigger=smil_replay,
                label="Bell alert SMIL",
              ),
            ),
          ],
        ),
        @ui_widgets.divider(),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=16.0,
          cross_gap=12.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_svg.canvas(
              width=240.0,
              height=136.0,
              radius=10.0,
              label="Concentric Rings and Harmonic Wave Vector Canvas",
              test_id="doc-svg-custom-canvas",
              fn(surface, _elapsed) {
                let t = @ui_dsl.use_theme()
                let rings = ring_count.get().to_int()
                let freq = wave_freq.get().to_double()
                surface.clear(color=t.bg_surface_secondary)
                // Soft radial glow behind concentric rings
                let grad = @ui_svg.VectorPaint::RadialGradient(
                  cx=120.0,
                  cy=68.0,
                  r=64.0,
                  stops=[
                    {
                      offset: 0.0,
                      color: vdoc_color_alpha(t.accent_primary, b'\x48'),
                    },
                    {
                      offset: 1.0,
                      color: vdoc_color_alpha(t.accent_primary, b'\x00'),
                    },
                  ],
                )
                surface.fill_circle(120.0, 68.0, 62.0, grad)
                // Concentric geometric rings
                let max_r = if rings < 1 { 1 } else { rings }
                for i in 1..<=max_r {
                  let radius = 12.0 + i.to_double() * 10.5
                  let pb = @ui_svg.PathBuilder::new()
                  pb.add_circle(120.0, 68.0, radius)
                  let alpha : Byte = if i % 2 == 0 { b'\x90' } else { b'\xDD' }
                  surface.stroke_path(
                    pb.build(),
                    @ui_svg.StrokeStyle::solid(
                      vdoc_color_alpha(t.accent_primary, alpha),
                      width=1.8,
                    ),
                  )
                }
                // Harmonic sine wave overlay
                let wave = @ui_svg.PathBuilder::new()
                for step in 0..<=48 {
                  let frac = step.to_double() / 48.0
                  let x = 14.0 + frac * 212.0
                  let y = 68.0 + @math.sin(frac * 6.2831853 * freq) * 26.0
                  if step == 0 {
                    wave.move_to(x, y)
                  } else {
                    wave.line_to(x, y)
                  }
                }
                surface.stroke_path(
                  wave.build(),
                  @ui_svg.StrokeStyle::solid(
                    t.warning,
                    width=2.2,
                    cap=@ui_svg.LineCap::Round,
                    join=@ui_svg.LineJoin::Round,
                  ),
                )
                false
              },
            ),
            @ui_dsl.column(
              flex_grow=1.0,
              min_width=@ui_protocol.Size::Px(180.0),
              gap=10.0,
              children=[
                vdoc_text_dyn(
                  fn() {
                    let n = ring_count.get().to_int()
                    if is_zh {
                      "同心圆环数：\{n}"
                    } else {
                      "Concentric Rings: \{n}"
                    }
                  },
                  size=12.0,
                  color_fn=fn(t) { t.text_secondary },
                ),
                @ui_widgets.slider(
                  ring_count,
                  min=1.0,
                  max=6.0,
                  step=1.0,
                  width=180.0,
                  label="Ring Count",
                  test_id="doc-svg-rings-slider",
                ),
                vdoc_text_dyn(
                  fn() {
                    let f = vdoc_format_1dp(wave_freq.get())
                    if is_zh {
                      "谐波频率：\{f}x"
                    } else {
                      "Wave Frequency: \{f}x"
                    }
                  },
                  size=12.0,
                  color_fn=fn(t) { t.text_secondary },
                ),
                @ui_widgets.slider(
                  wave_freq,
                  min=1.0,
                  max=6.0,
                  step=0.5,
                  width=180.0,
                  label="Wave Frequency",
                  test_id="doc-svg-wave-slider",
                ),
              ],
            ),
          ],
        ),
      ])
    },
  )
}

///|
fn lottie_speed_from_id(id : String) -> Double {
  match id {
    "0.5x" => 0.5
    "2.0x" => 2.0
    _ => 1.0
  }
}

///|
fn lottie_player_demo(ctx : @core.StudioContext, is_zh : Bool) -> @ui_dsl.Node {
  let clip_id = @ui_reactive.use_signal("orbit")
  let speed_id = @ui_reactive.use_signal("1.0x")
  let playing = @ui_reactive.use_signal(true)
  let scrub_mode = @ui_reactive.use_signal(false)
  let scrub_f : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    (0.35 : Float),
  )
  let scrub_d : @ui_reactive.Signal[Double] = @ui_reactive.use_signal(0.35)
  let replay_seq : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let code =
    #|@ui_lottie.lottie_view(
    #|  @ui_lottie.lottie_orbit_loader_json(),
    #|  width=128.0,
    #|  height=128.0,
    #|  playing=playing,
    #|  replay_trigger=replay_seq,
    #|  speed=1.0,
    #|  loop_anim=true,
    #|)
  @chrome.demo_card(
    ctx,
    title=if is_zh {
      "Lottie 矢量动效播放器"
    } else {
      "Lottie Vector Animation Player"
    },
    description=if is_zh {
      "在内置 Orbit Loader 与 Success Check 之间切换，支持 120Hz 渲染线程播放/暂停、重播、倍速切换与手动进度拖动（Scrubber）。"
    } else {
      "Switch between built-in Orbit Loader and Success Check animations with Play/Pause, Replay, Speed presets, and a manual Progress scrubber."
    },
    code~,
    test_id="doc-vector-lottie",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          children=[
            @ui_widgets.segmented_control(
              clip_id,
              [("orbit", "Orbit Loader"), ("success", "Success Check")],
              test_id="doc-lottie-clip-seg",
            ),
            @ui_widgets.segmented_control(
              speed_id,
              [("0.5x", "0.5x"), ("1.0x", "1.0x"), ("2.0x", "2.0x")],
              test_id="doc-lottie-speed-seg",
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
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w(152.0),
                @ui_dsl.h(152.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::Center),
                @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
                @ui_dsl.border_dyn(fn() {
                  (1.0, @ui_dsl.use_theme().border_subtle)
                }),
                @ui_dsl.animate(@ui_dsl.theme_transition()),
              ]),
              children=[
                @ui_dsl.for_each(
                  fn() {
                    let c = clip_id.get()
                    let s = speed_id.get()
                    let m = if scrub_mode.get() { "scrub" } else { "live" }
                    ["\{c}|\{s}|\{m}"]
                  },
                  key=fn(k) { k },
                  fn(_) {
                    let cur_clip = clip_id.peek()
                    let json = if cur_clip == "success" {
                      @ui_lottie.lottie_success_check_json()
                    } else {
                      @ui_lottie.lottie_orbit_loader_json()
                    }
                    let spd = lottie_speed_from_id(speed_id.peek())
                    if scrub_mode.peek() {
                      @ui_lottie.lottie_view(
                        json,
                        width=128.0,
                        height=128.0,
                        progress=scrub_d,
                        loop_anim=true,
                        speed=spd,
                        label="Lottie Vector Preview",
                        test_id="doc-lottie-player-node",
                      )
                    } else {
                      @ui_lottie.lottie_view(
                        json,
                        width=128.0,
                        height=128.0,
                        playing~,
                        replay_trigger=replay_seq,
                        loop_anim=true,
                        speed=spd,
                        label="Lottie Vector Preview",
                        test_id="doc-lottie-player-node",
                      )
                    }
                  },
                ),
              ],
            ),
            @ui_dsl.column(
              flex_grow=1.0,
              min_width=@ui_protocol.Size::Px(200.0),
              gap=10.0,
              children=[
                @ui_dsl.row(gap=8.0, flex_wrap=@ui_protocol.FlexWrap::Wrap, children=[
                  @ui_widgets.button(
                    if is_zh {
                      "播放 / 暂停"
                    } else {
                      "Play / Pause"
                    },
                    variant=@ui_widgets.ButtonVariant::Primary,
                    test_id="doc-lottie-play-btn",
                    on_click=fn() {
                      if scrub_mode.peek() {
                        scrub_mode.set(false)
                        playing.set(true)
                      } else {
                        playing.update(fn(v) { !v })
                      }
                    },
                  ),
                  @ui_widgets.button(
                    if is_zh {
                      "重播"
                    } else {
                      "Replay"
                    },
                    variant=@ui_widgets.ButtonVariant::Secondary,
                    test_id="doc-lottie-replay-btn",
                    on_click=fn() {
                      scrub_mode.set(false)
                      playing.set(true)
                      replay_seq.update(fn(v) { v + 1 })
                    },
                  ),
                ]),
                vdoc_text_dyn(
                  fn() {
                    if scrub_mode.get() {
                      let pct = (scrub_f.get() * (100.0 : Float) + (0.5 : Float)).to_int()
                      if is_zh {
                        "状态：手动进度拖动 (\{pct}%)"
                      } else {
                        "State: Manual Scrub (\{pct}%)"
                      }
                    } else if playing.get() {
                      let spd = speed_id.get()
                      if is_zh {
                        "状态：120Hz 播放中 (\{spd})"
                      } else {
                        "State: Playing @ 120Hz (\{spd})"
                      }
                    } else if is_zh {
                      "状态：已暂停"
                    } else {
                      "State: Paused"
                    }
                  },
                  size=12.5,
                  color_fn=fn(t) { t.text_secondary },
                ),
                @ui_dsl.column(gap=4.0, children=[
                  vdoc_text(
                    if is_zh {
                      "进度拖动器（拖动后自动进入帧定位模式）"
                    } else {
                      "Progress Scrubber (drag to inspect any normalized frame)"
                    },
                    size=11.5,
                    color_fn=fn(t) { t.text_muted },
                  ),
                  @ui_widgets.slider(
                    scrub_f,
                    min=0.0,
                    max=1.0,
                    step=0.02,
                    width=210.0,
                    label="Lottie Progress Scrubber",
                    test_id="doc-lottie-scrubber",
                    on_change=fn(v) {
                      scrub_mode.set(true)
                      scrub_d.set(v.to_double())
                    },
                  ),
                ]),
              ],
            ),
          ],
        ),
      ])
    },
  )
}

///|
fn render_vector_media_doc_body(
  ctx : @core.StudioContext,
  is_zh : Bool,
) -> @ui_dsl.Node {
  @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=if is_zh {
          "SVG / Lottie / 图像与媒体"
        } else {
          "SVG, Lottie & Media Pipelines"
        },
        subtitle=if is_zh {
          "100% 纯 MoonBit 矢量光栅化引擎（ui_svg）、Lottie JSON 动效播放器（ui_lottie）以及图像与混合 WebView 管线。"
        } else {
          "100% pure MoonBit vector rasterizer (ui_svg), Lottie JSON player (ui_lottie), image decoding (ui_image), and hybrid ui_webview."
        },
        badge="Vector",
        test_id="doc-vector-media-header",
      ),
      @chrome.doc_h2(
        if is_zh {
          "零 C 依赖纯 MoonBit 矢量引擎"
        } else {
          "Zero-FFI Pure MoonBit Vector Engine"
        },
      ),
      @chrome.doc_p(
        if is_zh {
          "ui_svg 与 ui_lottie 均为不依赖 Cairo/Skia/librsvg 的纯 MoonBit 可选包：支持路径、贝塞尔曲线、线性/径向渐变、SMIL 属性/变换动画与 Lottie 矢量图层，在 Release 构建中未被引用时产生 0 字节体积增量。动态图标与 Lottie 均在 120Hz 渲染线程复用同一 GPU RGBA8 纹理槽位就地更新。"
        } else {
          "Both ui_svg and ui_lottie are optional 100% pure MoonBit packages with zero Cairo/Skia/librsvg dependencies and 0B Release delta when unused. Animated SMIL icons and Lottie players reuse a single GPU RGBA8 atlas slot on the 120Hz render thread."
        },
      ),
      @chrome.doc_h2(if is_zh { "交互演示" } else { "Interactive Demos" }),
      svg_and_canvas_demo(ctx, is_zh),
      lottie_player_demo(ctx, is_zh),
      @chrome.doc_h2(
        if is_zh {
          "图像与混合 WebView（ui_image & ui_webview）"
        } else {
          "Images & Hybrid WebView (ui_image & ui_webview)"
        },
      ),
      @chrome.doc_kv_list([
        (
          "ui_image",
          if is_zh {
            "支持 PNG/JPEG/RGBA 位图解码、异步加载状态与纹理 LRU 缓存；纯协议层亦可直接调用 @ui_dsl.image_rgba"
          } else {
            "PNG/JPEG/RGBA decoding with LRU texture caching; raw bitmaps can also be mounted directly via @ui_dsl.image_rgba"
          },
        ),
        (
          "ui_webview",
          if is_zh {
            "可选嵌入式 WebView 容器，用于展示 OAuth 登录页、富文档或遗留网页模块，支持双向 JS Bridge 消息通道"
          } else {
            "Optional embedded WebView surface for OAuth flows, rich web content, or legacy modules with bidirectional JS bridge"
          },
        ),
        (
          "Release 零膨胀不变式",
          if is_zh {
            "ui_svg / ui_lottie / ui_webview 均为按需引入的可选包，不使用时链接器彻底裁剪，Release 增量严格为 0B"
          } else {
            "Optional packages incur strictly 0B Release binary delta when not imported by your application"
          },
        ),
      ]),
      @chrome.doc_h2(
        if is_zh {
          "核心 API 参考"
        } else {
          "Vector & Media API"
        },
      ),
      @chrome.api_table(
        ctx,
        title=if is_zh {
          "ui_svg 与 ui_lottie 常用原语"
        } else {
          "ui_svg & ui_lottie Primitives"
        },
        [
          (
            "svg_icon(markup, ...)",
            "size, follow_theme, color",
            "24.0 / true",
            if is_zh {
              "渲染静态或自动识别 SMIL 的 SVG 图标；静态图按 (hash, size, color) 缓存"
            } else {
              "Renders static (cached) or SMIL-animated SVG icons with automatic theme color binding"
            },
          ),
          (
            "svg_animated(markup, ...)",
            "playing, replay_trigger, speed",
            "1.0x",
            if is_zh {
              "显式控制 SMIL / line-md 动画播放状态、重播触发器与倍速"
            } else {
              "Explicitly controls SMIL / line-md playback, replay trigger, and speed"
            },
          ),
          (
            "canvas(width~, height~, draw)",
            "(VectorCanvas, Double) -> Bool",
            "animate=false",
            if is_zh {
              "自定义抗锯齿 2D 矢量画布，支持响应式重绘或 120Hz 动画循环"
            } else {
              "Custom anti-aliased 2D vector canvas supporting reactive redraws or 120Hz loops"
            },
          ),
          (
            "lottie_view(json, ...)",
            "playing, progress, replay_trigger, speed",
            "96x96 / loop",
            if is_zh {
              "渲染线程驱动的 Lottie JSON 播放器，支持播放控制与归一化进度拖动"
            } else {
              "Render-thread Lottie JSON player with playback controls and normalized frame scrubbing"
            },
          ),
        ],
      ),
    ],
    test_id="doc-vector-media-page",
  )
}

///|
fn render_vector_media_doc(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let is_zh = ctx.is_zh_peek()
  let toc = if is_zh {
    [
      ("engine", "纯 MoonBit 矢量引擎"),
      ("svg-canvas", "SVG 与 2D 画布演示"),
      ("lottie", "Lottie 播放器演示"),
      ("media", "ui_image 与 ui_webview"),
      ("api", "API 参考"),
    ]
  } else {
    [
      ("engine", "Pure MoonBit Vector Engine"),
      ("svg-canvas", "SVG & 2D Canvas Demo"),
      ("lottie", "Lottie Player Demo"),
      ("media", "ui_image & ui_webview"),
      ("api", "API Reference"),
    ]
  }
  (vdoc_bilingual_page(ctx, render_vector_media_doc_body), toc)
}
