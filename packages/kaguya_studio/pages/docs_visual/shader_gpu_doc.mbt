///|
fn shader_live_preview_node(
  preset : String,
  speed_sig : @ui_reactive.Signal[Float],
  intensity_sig : @ui_reactive.Signal[Float],
  trigger_sig : @ui_reactive.Signal[Float],
  quality_sig : @ui_reactive.Signal[@ui_protocol.EffectQuality],
) -> @ui_dsl.Node {
  let q = quality_sig.peek()
  match preset {
    "spectrum" =>
      @ui_shader.shader_box(
        effect=@ui_shader.spectrum_effect(),
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Px(176.0),
        radius=12.0,
        render_scale=0.55,
        quality=q,
        label="Live Spectrum Shader",
        test_id="doc-shader-box-spectrum",
        params=fn(w) {
          let energy = intensity_sig.get()
          let phase = speed_sig.get()
          let trig = trigger_sig.get()
          for i in 0..<24 {
            let fi = Float::from_int(i)
            let wave = @math.sin(
              fi.to_double() * 0.48 + phase.to_double() * 2.1 + trig.to_double(),
            )
            let mag_d = (0.35 + 0.55 * (wave * 0.5 + 0.5)) * energy.to_double()
            let mag = Float::from_double(mag_d)
            w.set_float(i, mag)
          }
          w.set_float(24, trig)
          w.set_rgb(25, @ui_dsl.use_theme().accent_primary)
        },
      )
    "knob" =>
      @ui_shader.shader_box(
        effect=@ui_shader.knob_effect(),
        width=@ui_protocol.Size::Px(176.0),
        height=@ui_protocol.Size::Px(176.0),
        radius=12.0,
        render_scale=0.65,
        quality=q,
        label="Live SDF Knob Shader",
        test_id="doc-shader-box-knob",
        params=fn(w) {
          w.set_float(0, intensity_sig.get())
          w.set_float(1, trigger_sig.get())
          w.set_rgb(2, @ui_dsl.use_theme().accent_primary)
        },
      )
    "pad" =>
      @ui_shader.shader_box(
        effect=@ui_shader.pad_effect(),
        width=@ui_protocol.Size::Px(176.0),
        height=@ui_protocol.Size::Px(176.0),
        radius=12.0,
        render_scale=0.65,
        quality=q,
        label="Live Sequencer Pad Shader",
        test_id="doc-shader-box-pad",
        params=fn(w) {
          w.set_float(0, intensity_sig.get())
          w.set_float(1, trigger_sig.get())
          w.set_rgb(2, @ui_dsl.use_theme().accent_primary)
        },
      )
    "weather" =>
      @ui_shader.shader_box(
        effect=@ui_shader.weather_pane_effect(),
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Px(176.0),
        radius=12.0,
        render_scale=0.55,
        quality=q,
        textures=[
          @ui_shader.EffectTexture::noise_tile(size=32, seed=1U),
          @ui_shader.EffectTexture::noise_tile(size=32, seed=7U),
        ],
        label="Live Weather Glass Shader",
        test_id="doc-shader-box-weather",
        params=fn(w) {
          let spd = speed_sig.get() / (2.5 : Float)
          let clamped_spd = if spd > (1.0 : Float) {
            (1.0 : Float)
          } else {
            spd
          }
          w.set_float(0, intensity_sig.get())
          w.set_float(1, clamped_spd)
          w.set_float(2, (0.75 : Float))
        },
      )
    _ =>
      @ui_shader.shader_box(
        effect=@ui_shader.aurora_effect(),
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Px(176.0),
        radius=12.0,
        render_scale=0.5,
        quality=q,
        label="Live Aurora Shader",
        test_id="doc-shader-box-aurora",
        params=fn(w) {
          w.set_float(0, speed_sig.get())
          w.set_float(1, intensity_sig.get() * (1.8 : Float))
          w.set_rgb(2, @ui_dsl.use_theme().accent_primary)
        },
      )
  }
}

///|
fn live_shader_demo(ctx : @core.StudioContext, is_zh : Bool) -> @ui_dsl.Node {
  let preset = @ui_reactive.use_signal("aurora")
  let speed : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    (1.0 : Float),
  )
  let intensity : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    (0.72 : Float),
  )
  let trigger : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    (1.0 : Float),
  )
  let code =
    #|@ui_shader.shader_box(
    #|  effect=@ui_shader.aurora_effect(),
    #|  width=@ui_protocol.Size::Fill,
    #|  height=@ui_protocol.Size::Px(176.0),
    #|  radius=12.0,
    #|  params=fn(w) {
    #|    w.set_float(0, speed.get())
    #|    w.set_float(1, intensity.get() * 1.8)
    #|    w.set_rgb(2, @ui_dsl.use_theme().accent_primary)
    #|  },
    #|)
  @chrome.demo_card(
    ctx,
    title=if is_zh {
      "实时多效果 Shader Box（5 款内置着色器）"
    } else {
      "Live Multi-Effect Shader Box (5 Built-in Effects)"
    },
    description=if is_zh {
      "在 aurora、spectrum、knob、pad 与 weather_pane 之间实时切换，并通过 Uniform 滑块以零帧回调方式驱动着色器参数。"
    } else {
      "Switch live between aurora, spectrum, knob, pad, and weather_pane effects while updating 32-slot uniforms reactively with zero per-frame callbacks."
    },
    code~,
    test_id="doc-shader-live",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.segmented_control(
          preset,
          [
            ("aurora", "Aurora"),
            ("spectrum", "Spectrum"),
            ("knob", "Knob"),
            ("pad", "Pad"),
            ("weather", "Weather"),
          ],
          test_id="doc-shader-preset-seg",
        ),
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.min_height(@ui_protocol.Size::Px(188.0)),
            @ui_dsl.pad(6.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          children=[
            @ui_dsl.show(fn() { preset.get() == "aurora" }, fn() {
              shader_live_preview_node(
                "aurora",
                speed,
                intensity,
                trigger,
                ctx.effect_quality,
              )
            }),
            @ui_dsl.show(fn() { preset.get() == "spectrum" }, fn() {
              shader_live_preview_node(
                "spectrum",
                speed,
                intensity,
                trigger,
                ctx.effect_quality,
              )
            }),
            @ui_dsl.show(fn() { preset.get() == "knob" }, fn() {
              shader_live_preview_node(
                "knob",
                speed,
                intensity,
                trigger,
                ctx.effect_quality,
              )
            }),
            @ui_dsl.show(fn() { preset.get() == "pad" }, fn() {
              shader_live_preview_node(
                "pad",
                speed,
                intensity,
                trigger,
                ctx.effect_quality,
              )
            }),
            @ui_dsl.show(fn() { preset.get() == "weather" }, fn() {
              shader_live_preview_node(
                "weather",
                speed,
                intensity,
                trigger,
                ctx.effect_quality,
              )
            }),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=14.0,
          cross_gap=10.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_dsl.column(gap=4.0, children=[
              vdoc_text_dyn(
                fn() {
                  let v = vdoc_format_2dp(speed.get())
                  if is_zh {
                    "速度 / 相位：\{v}"
                  } else {
                    "Speed / Phase: \{v}"
                  }
                },
                size=12.0,
                color_fn=fn(t) { t.text_secondary },
              ),
              @ui_widgets.slider(
                speed,
                min=0.0,
                max=2.5,
                step=0.05,
                width=190.0,
                label="Shader Speed",
                test_id="doc-shader-speed-slider",
              ),
            ]),
            @ui_dsl.column(gap=4.0, children=[
              vdoc_text_dyn(
                fn() {
                  let v = vdoc_format_2dp(intensity.get())
                  if is_zh {
                    "强度 / 数值：\{v}"
                  } else {
                    "Intensity / Value: \{v}"
                  }
                },
                size=12.0,
                color_fn=fn(t) { t.text_secondary },
              ),
              @ui_widgets.slider(
                intensity,
                min=0.0,
                max=1.0,
                step=0.02,
                width=190.0,
                label="Shader Intensity",
                test_id="doc-shader-intensity-slider",
              ),
            ]),
            @ui_widgets.button(
              if is_zh {
                "触发 Window 脉冲"
              } else {
                "Trigger Window Pulse"
              },
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="doc-shader-trigger-btn",
              on_click=fn() { trigger.update(fn(v) { v + (1.0 : Float) }) },
            ),
          ],
        ),
      ])
    },
  )
}

///|
fn count_shader_lines(src : String) -> Int32 {
  let mut lines : Int32 = 1
  for ch in src {
    if ch == '\n' {
      lines = lines + 1
    }
  }
  lines
}

///|
fn shader_target_from_id(id : String) -> @ui_shader.EffectTarget {
  match id {
    "glsl" => @ui_shader.EffectTarget::Glsl330
    "gles" => @ui_shader.EffectTarget::Gles300
    "msl" => @ui_shader.EffectTarget::Msl21
    _ => @ui_shader.EffectTarget::Hlsl50
  }
}

///|
fn shader_compiler_inspector_demo(
  ctx : @core.StudioContext,
  is_zh : Bool,
) -> @ui_dsl.Node {
  let target_id = @ui_reactive.use_signal("hlsl")
  let aurora = @ui_shader.aurora_effect()
  let compiled = @ui_reactive.use_memo(fn() {
    @ui_shader.compile_effect(aurora, shader_target_from_id(target_id.get()))
  })
  let code =
    #|let effect = @ui_shader.aurora_effect()
    #|let hlsl = @ui_shader.compile_effect(effect, @ui_shader.EffectTarget::Hlsl50)
    #|let glsl = @ui_shader.compile_effect(effect, @ui_shader.EffectTarget::Glsl330)
    #|let gles = @ui_shader.compile_effect(effect, @ui_shader.EffectTarget::Gles300)
    #|let msl  = @ui_shader.compile_effect(effect, @ui_shader.EffectTarget::Msl21)
  @chrome.demo_card(
    ctx,
    title=if is_zh {
      "实时多后端 Shader 编译器检视器"
    } else {
      "Live Multi-Backend Shader Compiler Inspector"
    },
    description=if is_zh {
      "直接调用 @ui_shader.compile_effect(aurora_effect(), target)，实时查看同一份 MoonBit IR 输出的 HLSL 5.0 / GLSL 3.3 / GLES 3.0 / MSL 2.1 着色器源码。"
    } else {
      "Calls @ui_shader.compile_effect(aurora_effect(), target) live to inspect real HLSL 5.0, GLSL 3.3, GLES 3.0, and MSL 2.1 code emitted from a single MoonBit IR."
    },
    code~,
    test_id="doc-shader-compiler",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          children=[
            @ui_widgets.segmented_control(
              target_id,
              [
                ("hlsl", "HLSL 5.0"),
                ("glsl", "GLSL 3.3"),
                ("gles", "GLES 3.0"),
                ("msl", "MSL 2.1"),
              ],
              test_id="doc-shader-target-seg",
            ),
            @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
              vdoc_text_dyn(
                fn() {
                  let src = compiled.get()
                  let lines = count_shader_lines(src)
                  if is_zh {
                    "\{lines} 行 · \{src.length()} 字符"
                  } else {
                    "\{lines} lines · \{src.length()} chars"
                  }
                },
                size=12.0,
                color_fn=fn(t) { t.text_muted },
              ),
              @ui_widgets.button(
                if is_zh {
                  "复制编译结果"
                } else {
                  "Copy Output"
                },
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="doc-shader-copy-compiled",
                on_click=fn() {
                  @ui_protocol.clipboard_set_text(compiled.peek())
                  ctx.notify(
                    if is_zh {
                      "已复制编译后的着色器代码"
                    } else {
                      "Compiled shader source copied"
                    },
                    variant=@ui_widgets.ToastVariant::Success,
                  )
                },
              ),
            ]),
          ],
        ),
        @ui_dsl.scroll_container(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.h(220.0),
            @ui_dsl.pad(12.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          test_id="doc-shader-compiled-scroll",
          children=[
            vdoc_text_dyn(
              fn() { compiled.get() },
              size=11.5,
              color_fn=fn(t) { t.text_primary },
              test_id="doc-shader-compiled-code",
            ),
          ],
        ),
      ])
    },
  )
}

///|
fn render_shader_gpu_doc_body(
  ctx : @core.StudioContext,
  is_zh : Bool,
) -> @ui_dsl.Node {
  let dsl_sample =
    #|pub fn custom_pulse_effect() -> @ui_shader.EffectDef {
    #|  @ui_shader.define_effect(
    #|    "pulse_ring",
    #|    caps=@ui_shader.EffectCaps::of(bleed=8.0),
    #|    clock=@ui_shader.EffectClock::continuous(speed_slot=0),
    #|    shade=fn(b) {
    #|      let p = b.let_v2(b.centered())
    #|      let ring = b.sdf_circle(p, b.f(0.55)).abs()
    #|      let glow = b.glow_falloff(ring, b.f(0.08))
    #|      let col = b.oklch_mix(b.v3(0.2, 0.8, 0.7), b.v3(0.5, 0.3, 0.95), glow)
    #|      b.rgba(col.scale(glow).clamp01(), glow.clamp(b.f(0.0), b.f(1.0)))
    #|    },
    #|  )
    #|}
  @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=if is_zh {
          "Shader DSL 与 GPU 渲染管线"
        } else {
          "Shader DSL & GPU Rendering"
        },
        subtitle=if is_zh {
          "用纯 MoonBit 强类型 EDSL 编写一次着色器，自动编译到 HLSL 5.0 / GLSL 3.3 / GLES 3.0 / MSL 2.1，并与 CPU 解释器像素级对齐。"
        } else {
          "Author shaders once in a typed MoonBit EDSL that compiles to HLSL 5.0, GLSL 3.3, GLES 3.0, and MSL 2.1 with deterministic CPU parity."
        },
        badge="GPU",
        test_id="doc-shader-header",
      ),
      @chrome.doc_h2(
        if is_zh {
          "强类型 MoonBit Shader DSL"
        } else {
          "Typed MoonBit Shader DSL"
        },
      ),
      @chrome.doc_p(
        if is_zh {
          "ui_shader 通过 define_effect 与 ShaderBuilder 构建不可变着色器 IR（EffectProgram），内置有向距离场（SDF）、ValueNoise / FBM 噪声、OKLCH 感知色彩空间混合、斜角法线光照与多通道采样原语。同一份 IR 既可在桌面 GPU 后端编译为原生像素着色器，也能在 HeadlessApp 与无 GPU 环境下通过 CPU 解释器执行确定性像素回退与回归测试。"
        } else {
          "ui_shader constructs an immutable typed shader IR (EffectProgram) via define_effect and ShaderBuilder, shipping with built-in SDF primitives, ValueNoise/FBM, OKLCH perceptual mixing, bevel lighting, and history/backdrop samplers. The same IR compiles to native GPU shaders and evaluates deterministically on CPU for HeadlessApp pixel regression tests."
        },
      ),
      @chrome.doc_code_block(
        ctx,
        dsl_sample,
        title=if is_zh {
          "自定义 MoonBit Shader EDSL 示例"
        } else {
          "Custom MoonBit Shader EDSL Example"
        },
      ),
      @chrome.doc_h2(if is_zh { "交互演示" } else { "Interactive Demos" }),
      live_shader_demo(ctx, is_zh),
      shader_compiler_inspector_demo(ctx, is_zh),
      @chrome.doc_h2(
        if is_zh {
          "ui_gpu 专业 GPU 画布与流式表面"
        } else {
          "ui_gpu Canvases & Streaming Surfaces"
        },
      ),
      @chrome.doc_p(
        if is_zh {
          "除 2D 着色器节点外，ui_gpu 与 ui_dsl 还提供高吞吐量 GPU 绘制与外部纹理集成接口，可直接在界面树中嵌入实时绘画画布、3D 流体模拟与视频/相机帧流。"
        } else {
          "Beyond 2D shader boxes, ui_gpu and ui_dsl expose high-throughput GPU surfaces for live paint canvases, 3D fluid simulations, and zero-copy external texture viewports."
        },
      ),
      @chrome.doc_kv_list([
        (
          "ui_gpu::gpu_paint_canvas",
          if is_zh {
            "压感笔刷、多层混合与脏区增量上传的 GPU 绘图画布"
          } else {
            "Pressure-aware layered GPU painting surface with dirty-rect uploads"
          },
        ),
        (
          "ui_gpu::fluid_viewport",
          if is_zh {
            "交互式实时流体/粒子视口，按需睡眠并在指针扰动时唤醒"
          } else {
            "Interactive real-time fluid viewport with pointer impulse injection"
          },
        ),
        (
          "ui_dsl::streaming_surface",
          if is_zh {
            "双缓冲 RGBA 流式帧表面，适配视频解码、仿真与摄像头画面"
          } else {
            "Double-buffered streaming RGBA surface for video frames and live captures"
          },
        ),
        (
          "ui_dsl::external_gpu_viewport",
          if is_zh {
            "零拷贝外部 GPU 纹理句柄接入（D3D11 / OpenGL / Metal 共享表面）"
          } else {
            "Zero-copy external GPU texture handle integration across D3D11/GL/Metal"
          },
        ),
      ]),
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad_xy(16.0, 14.0),
          @ui_dsl.gap(12.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
          @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
          @ui_dsl.bg_dyn(fn() {
            vdoc_color_alpha(@ui_dsl.use_theme().accent_primary, b'\x18')
          }),
          @ui_dsl.border_dyn(fn() {
            (1.0, vdoc_color_alpha(@ui_dsl.use_theme().accent_primary, b'\x55'))
          }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        children=[
          @ui_dsl.column(gap=4.0, children=[
            vdoc_text(
              if is_zh {
                "体验完整 GPU 绘画与 3D 流体实验室"
              } else {
                "Launch the Full Creative GPU & Fluid Lab"
              },
              size=14.5,
              weight=@ui_protocol.FontWeight::SemiBold,
              color_fn=fn(t) { t.text_primary },
            ),
            vdoc_text(
              if is_zh {
                "在独立实验室中直接试玩实时着色器、毛玻璃参数与多轨道音频频谱。"
              } else {
                "Experiment with live GPU paint brushes, fluid physics, glass tuning, and reactive spectrums."
              },
              size=12.5,
              color_fn=fn(t) { t.text_secondary },
            ),
          ]),
          @ui_widgets.button(
            if is_zh {
              "前往 Creative GPU 实验室 →"
            } else {
              "Open Creative GPU Lab →"
            },
            variant=@ui_widgets.ButtonVariant::Primary,
            test_id="doc-shader-jump-lab",
            on_click=fn() {
              ctx.navigate(@core.StudioRoute::Lab("creative-gpu"))
            },
          ),
        ],
      ),
      @chrome.doc_h2(
        if is_zh {
          "核心 API 参考"
        } else {
          "Shader API Reference"
        },
      ),
      @chrome.api_table(
        ctx,
        title=if is_zh {
          "ui_shader 关键函数与类型"
        } else {
          "ui_shader Key Functions & Types"
        },
        [
          (
            "define_effect(name, ...)",
            "(ShaderBuilder) -> V4Expr",
            "Static clock",
            if is_zh {
              "定义具名着色器，支持可选 update 历史缓冲通道与 caps 声明"
            } else {
              "Defines a named effect with optional history update pass and capability flags"
            },
          ),
          (
            "shader_box(effect~, ...)",
            "EffectDef + params writer",
            "120x120",
            if is_zh {
              "将 EffectDef 挂载为声明式 UI 节点，按 EffectClock 自动休眠或 120Hz 步进"
            } else {
              "Mounts an EffectDef as a declarative UI node with automatic clock sleep gating"
            },
          ),
          (
            "compile_effect(def, target)",
            "EffectTarget -> String",
            "shade pass",
            if is_zh {
              "将 EffectDef IR 编译为 Hlsl50 / Glsl330 / Gles300 / Msl21 源码"
            } else {
              "Compiles EffectDef IR into Hlsl50, Glsl330, Gles300, or Msl21 source"
            },
          ),
          (
            "EffectClock",
            "Static | Continuous | Window",
            "Static",
            if is_zh {
              "按需睡眠时钟模型：静止时 0 GPU 唤醒，脉冲窗口到期后自动休眠"
            } else {
              "On-demand sleep gating: 0 wakeups when idle and automatic post-window sleep"
            },
          ),
        ],
      ),
    ],
    test_id="doc-shader-gpu-page",
  )
}

///|
fn render_shader_gpu_doc(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let is_zh = ctx.is_zh_peek()
  let toc = if is_zh {
    [
      ("dsl", "MoonBit Shader DSL"),
      ("demos", "实时效果与多后端编译"),
      ("ui-gpu", "ui_gpu 与流式表面"),
      ("api", "API 参考"),
    ]
  } else {
    [
      ("dsl", "MoonBit Shader DSL"),
      ("demos", "Live Effects & Compiler"),
      ("ui-gpu", "ui_gpu & Streaming Surfaces"),
      ("api", "API Reference"),
    ]
  }
  (vdoc_bilingual_page(ctx, render_shader_gpu_doc_body), toc)
}
