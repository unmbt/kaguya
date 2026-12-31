///|
fn theme_swatch_tile(
  token_name : String,
  color_fn : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
) -> @ui_dsl.Node {
  let swatch = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(34.0),
      @ui_dsl.h(34.0),
      @ui_dsl.radius(8.0),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.bg_dyn(fn() { color_fn(@ui_dsl.use_theme()) }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border) }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
  )
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.min_width(@ui_protocol.Size::Px(148.0)),
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.pad_xy(10.0, 8.0),
      @ui_dsl.gap(10.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[
      swatch,
      @ui_dsl.column(gap=2.0, children=[
        vdoc_text(
          token_name,
          size=12.0,
          weight=@ui_protocol.FontWeight::SemiBold,
          color_fn=fn(t) { t.text_primary },
        ),
        vdoc_text_dyn(
          fn() { vdoc_hex_rgb(color_fn(@ui_dsl.use_theme())) },
          size=11.5,
          color_fn=fn(t) { t.text_muted },
        ),
      ]),
    ],
  )
}

///|
fn theme_pref_label(pref : @ui_dsl.ThemePreference, is_zh : Bool) -> String {
  match pref {
    @ui_dsl.ThemePreference::System =>
      if is_zh {
        "跟随系统"
      } else {
        "System"
      }
    @ui_dsl.ThemePreference::Light =>
      if is_zh {
        "浅色模式"
      } else {
        "Light"
      }
    @ui_dsl.ThemePreference::Dark => if is_zh { "深色模式" } else { "Dark" }
  }
}

///|
fn theme_palette_demo(ctx : @core.StudioContext, is_zh : Bool) -> @ui_dsl.Node {
  let code =
    #|let card_style = @ui_dsl.Style::of([
    #|  @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
    #|  @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
    #|  @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
    #|  @ui_dsl.animate(@ui_dsl.theme_transition()),
    #|])
  @chrome.demo_card(
    ctx,
    title=if is_zh {
      "实时语义主题色板与预设切换"
    } else {
      "Live Semantic Theme Palette & Preset Switcher"
    },
    description=if is_zh {
      "点击切换深浅模式或品牌强调色预设，所有色块通过 bg_dyn + theme_transition() 以 O(Δ) 零重建平滑过渡。"
    } else {
      "Cycle Light/Dark mode or accent presets to observe O(Δ) zero-remount cross-fades across semantic token swatches."
    },
    code~,
    test_id="doc-theme-palette",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.button(
              if is_zh {
                "循环深浅主题"
              } else {
                "Cycle Theme Mode"
              },
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="doc-theme-cycle-mode",
              on_click=fn() { ctx.cycle_theme_pref() },
            ),
            @ui_widgets.button(
              if is_zh {
                "打开主题抽屉"
              } else {
                "Open Theme Drawer"
              },
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="doc-theme-open-drawer",
              on_click=fn() { ctx.theme_drawer_open.set(true) },
            ),
            @ui_widgets.button(
              "Emerald",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="doc-theme-preset-emerald",
              on_click=fn() { ctx.set_preset(@core.StudioPreset::Emerald) },
            ),
            @ui_widgets.button(
              "Ocean",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="doc-theme-preset-ocean",
              on_click=fn() { ctx.set_preset(@core.StudioPreset::Ocean) },
            ),
            @ui_widgets.button(
              "Violet",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="doc-theme-preset-violet",
              on_click=fn() { ctx.set_preset(@core.StudioPreset::Violet) },
            ),
            @ui_widgets.button(
              "Amber",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="doc-theme-preset-amber",
              on_click=fn() { ctx.set_preset(@core.StudioPreset::Amber) },
            ),
          ],
        ),
        vdoc_text_dyn(
          fn() {
            let pref_lbl = theme_pref_label(ctx.theme_pref.get(), is_zh)
            let preset_lbl = ctx.preset.get().label(is_zh)
            let resolved = if ctx.is_dark() { "Dark" } else { "Light" }
            if is_zh {
              "当前配置：\{pref_lbl}（解析：\{resolved}）· 强调色：\{preset_lbl}"
            } else {
              "Active: \{pref_lbl} (resolved: \{resolved}) · Accent: \{preset_lbl}"
            }
          },
          size=12.5,
          color_fn=fn(t) { t.text_secondary },
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=10.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            theme_swatch_tile("bg_canvas", fn(t) { t.bg_canvas }),
            theme_swatch_tile("bg_surface", fn(t) { t.bg_surface }),
            theme_swatch_tile("bg_surface_elevated", fn(t) {
              t.bg_surface_elevated
            }),
            theme_swatch_tile("accent_primary", fn(t) { t.accent_primary }),
            theme_swatch_tile("success", fn(t) { t.success }),
            theme_swatch_tile("warning", fn(t) { t.warning }),
            theme_swatch_tile("danger", fn(t) { t.danger }),
            theme_swatch_tile("border", fn(t) { t.border }),
          ],
        ),
      ])
    },
  )
}

///|
fn effect_quality_to_id(q : @ui_protocol.EffectQuality) -> String {
  match q {
    @ui_protocol.EffectQuality::Auto => "auto"
    @ui_protocol.EffectQuality::Full => "full"
    @ui_protocol.EffectQuality::Reduced => "reduced"
    @ui_protocol.EffectQuality::Minimal => "minimal"
  }
}

///|
fn effect_quality_from_id(id : String) -> @ui_protocol.EffectQuality {
  match id {
    "full" => @ui_protocol.EffectQuality::Full
    "reduced" => @ui_protocol.EffectQuality::Reduced
    "minimal" => @ui_protocol.EffectQuality::Minimal
    _ => @ui_protocol.EffectQuality::Auto
  }
}

///|
fn glass_fx_tile(
  title : String,
  subtitle : String,
  effect_prop : @ui_dsl.StyleProp,
  test_id : String,
) -> @ui_dsl.Node {
  let light_fg = @ui_protocol.Color::hex(0xF8FAFCU)
  let muted_fg = @ui_protocol.Color::hex(0xCBD5E1U)
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.min_width(@ui_protocol.Size::Px(148.0)),
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.pad(14.0),
      @ui_dsl.gap(6.0),
      @ui_dsl.radius(12.0),
      @ui_dsl.bg(@ui_protocol.Color::rgba(15, 23, 42, 0.36)),
      @ui_dsl.border(1.0, @ui_protocol.Color::rgba(255, 255, 255, 0.28)),
      effect_prop,
    ]),
    test_id~,
    children=[
      @ui_dsl.text(
        title,
        size=13.5,
        weight=@ui_protocol.FontWeight::Bold,
        color=light_fg,
      ),
      @ui_dsl.text(subtitle, size=11.5, color=muted_fg),
    ],
  )
}

///|
fn glass_glow_showcase_demo(
  ctx : @core.StudioContext,
  is_zh : Bool,
) -> @ui_dsl.Node {
  let quality_id = @ui_reactive.use_signal(
    effect_quality_to_id(ctx.effect_quality.peek()),
  )
  let code =
    #|@ui_dsl.column(
    #|  style=@ui_dsl.Style::of([
    #|    @ui_dsl.frost_glass(strength=0.85, blur=16.0, rim_intensity=0.65),
    #|    @ui_dsl.radius(12.0),
    #|  ]),
    #|)
    #|// Also available: jelly_glass(...), backdrop_blur(...), outer_glow(...), crt_glass(...)
  @chrome.demo_card(
    ctx,
    title=if is_zh {
      "GPU 毛玻璃、果冻玻璃、外发光与 CRT 材质"
    } else {
      "GPU Glass, Glow & CRT VisualEffect Showcase"
    },
    description=if is_zh {
      "在多彩渐变底板之上实时叠加 frost_glass、jelly_glass、outer_glow 与 crt_glass，并可切换全局 EffectQuality 画质分级。"
    } else {
      "Overlay frost_glass, jelly_glass, outer_glow, and crt_glass cards over a vivid gradient backdrop with interactive EffectQuality tiers."
    },
    code~,
    test_id="doc-theme-fx-glass",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          children=[
            @ui_widgets.segmented_control(
              quality_id,
              [
                ("auto", "Auto"),
                ("full", "Full"),
                ("reduced", "Reduced"),
                ("minimal", "Minimal"),
              ],
              test_id="doc-fx-quality-seg",
              on_change=fn(id) {
                ctx.set_effect_quality(effect_quality_from_id(id))
              },
            ),
            vdoc_text_dyn(
              fn() {
                let tier = effect_quality_to_id(ctx.effect_quality.get())
                if is_zh {
                  "当前画质分级：\{tier}"
                } else {
                  "EffectQuality tier: \{tier}"
                }
              },
              size=12.0,
              color_fn=fn(t) { t.text_secondary },
            ),
          ],
        ),
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad(16.0),
            @ui_dsl.gap(12.0),
            @ui_dsl.radius(14.0),
            @ui_dsl.bg_gradient(
              @ui_protocol.Gradient::linear(
                @ui_protocol.Color::hex(0x0F172AU),
                @ui_protocol.Color::hex(0x312E81U),
                angle_deg=135.0,
              ),
            ),
            @ui_dsl.border(1.0, @ui_protocol.Color::rgba(148, 163, 184, 0.25)),
            @ui_dsl.clip_overflow(enabled=true),
          ]),
          test_id="doc-fx-backdrop-stage",
          children=[
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              gap=10.0,
              align=@ui_protocol.Align::Center,
              children=[
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(42.0),
                    @ui_dsl.h(12.0),
                    @ui_dsl.radius(6.0),
                    @ui_dsl.bg(@ui_protocol.Color::hex(0x34D399U)),
                  ]),
                ),
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(56.0),
                    @ui_dsl.h(12.0),
                    @ui_dsl.radius(6.0),
                    @ui_dsl.bg(@ui_protocol.Color::hex(0x38BDF8U)),
                  ]),
                ),
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(48.0),
                    @ui_dsl.h(12.0),
                    @ui_dsl.radius(6.0),
                    @ui_dsl.bg(@ui_protocol.Color::hex(0xF472B6U)),
                  ]),
                ),
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(36.0),
                    @ui_dsl.h(12.0),
                    @ui_dsl.radius(6.0),
                    @ui_dsl.bg(@ui_protocol.Color::hex(0xFBBF24U)),
                  ]),
                ),
              ],
            ),
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              gap=12.0,
              cross_gap=12.0,
              flex_wrap=@ui_protocol.FlexWrap::Wrap,
              children=[
                glass_fx_tile(
                  "FrostGlass",
                  "frost_glass(blur=16, rim=0.65)",
                  @ui_dsl.frost_glass(
                    strength=0.85,
                    blur=16.0,
                    rim_intensity=0.65,
                    tint=@ui_protocol.Color::rgba(226, 232, 240, 0.16),
                  ),
                  "doc-fx-card-frost",
                ),
                glass_fx_tile(
                  "JellyGlass",
                  "jelly_glass(blur=14, bevel=10)",
                  @ui_dsl.jelly_glass(
                    blur=14.0,
                    bevel=10.0,
                    depth=0.8,
                    tint=@ui_protocol.Color::rgba(56, 189, 248, 0.18),
                  ),
                  "doc-fx-card-jelly",
                ),
                glass_fx_tile(
                  "OuterGlow",
                  "outer_glow(emerald, r=16)",
                  @ui_dsl.outer_glow(
                    @ui_protocol.Color::hex(0x34D399U),
                    radius=16.0,
                    strength=0.78,
                  ),
                  "doc-fx-card-glow",
                ),
                glass_fx_tile(
                  "CrtGlass",
                  "crt_glass(scanlines=0.45)",
                  @ui_dsl.crt_glass(
                    scanlines=0.45,
                    curvature=0.12,
                    vignette=0.35,
                  ),
                  "doc-fx-card-crt",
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
fn render_theme_fx_doc_body(
  ctx : @core.StudioContext,
  is_zh : Bool,
) -> @ui_dsl.Node {
  let theme_code =
    #|let theme_sig = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())
    #|@ui_dsl.provide_theme(theme_sig, fn() {
    #|  @ui_dsl.column(
    #|    style=@ui_dsl.Style::of([
    #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
    #|      @ui_dsl.animate(@ui_dsl.theme_transition()),
    #|    ]),
    #|    children=[...],
    #|  )
    #|})
  @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=if is_zh {
          "主题 Token 与毛玻璃特效"
        } else {
          "Theme Tokens & GPU Glass FX"
        },
        subtitle=if is_zh {
          "O(Δ) 零重建响应式 ThemeTokens、theme_transition() 跨帧渐变与 GPU VisualEffect 画质分级体系。"
        } else {
          "O(Δ) zero-remount reactive ThemeTokens, theme_transition() cross-fades, and tiered GPU VisualEffect materials."
        },
        badge="O(Δ)",
        test_id="doc-theme-fx-header",
      ),
      @chrome.doc_h2(
        if is_zh {
          "O(Δ) 语义主题体系"
        } else {
          "O(Δ) Semantic Theme System"
        },
      ),
      @chrome.doc_p(
        if is_zh {
          "Kaguya 通过 provide_theme(theme_sig, ...) 向下注入响应式 ThemeTokens。组件永不硬编码魔法 RGB 颜色，而是通过 bg_dyn / border_color_dyn / bind_text_style 订阅语义 Token。切换浅色/深色模式或强调色时，仅向受影响节点发送样式增量命令，整棵组件树 0 卸载、0 重建，配合 theme_transition() 在渲染线程完成 120Hz 色彩过渡。"
        } else {
          "Kaguya injects reactive ThemeTokens through provide_theme(theme_sig, ...). Components bind semantic tokens via bg_dyn, border_color_dyn, and bind_text_style rather than hardcoding raw RGB values. Switching themes emits only visual deltas with 0 component remounts and smooth 120Hz cross-fading via theme_transition()."
        },
      ),
      @chrome.doc_callout(
        title=if is_zh {
          "WCAG AA 对比度与无硬编码规范"
        } else {
          "WCAG AA Contrast & Zero Magic RGB Rule"
        },
        body=if is_zh {
          "将文字绑定到 text_primary / text_secondary / text_muted / text_on_accent，表面绑定到 bg_canvas / bg_surface / bg_surface_elevated，可在 Light 与 Dark 双主题及 HiDPI 下自动通过 dev_matrix_audit 对比度审计。"
        } else {
          "Bind copy to text_primary / text_secondary / text_muted / text_on_accent and surfaces to bg_canvas / bg_surface / bg_surface_elevated to pass dev_matrix_audit contrast checks across both Light and Dark themes."
        },
        variant=@ui_widgets.AlertVariant::Success,
      ),
      @chrome.doc_code_block(
        ctx,
        theme_code,
        title=if is_zh {
          "provide_theme 与动态 Token 绑定"
        } else {
          "provide_theme & Dynamic Token Binding"
        },
      ),
      @chrome.doc_h2(if is_zh { "交互演示" } else { "Interactive Demos" }),
      theme_palette_demo(ctx, is_zh),
      glass_glow_showcase_demo(ctx, is_zh),
      @chrome.doc_h2(
        if is_zh {
          "VisualEffect 与 EffectQuality 参考"
        } else {
          "VisualEffect & EffectQuality Reference"
        },
      ),
      @chrome.api_table(
        ctx,
        title=if is_zh {
          "GPU 表面特效与画质档位"
        } else {
          "GPU Surface Effects & Quality Tiers"
        },
        [
          (
            "frost_glass(...)",
            "strength, blur, rim_intensity, tint",
            "0.8 / 14px",
            if is_zh {
              "磨砂冰晶毛玻璃，带背景模糊与边缘高光折边"
            } else {
              "Frosted glass material with backdrop blur and specular rim lighting"
            },
          ),
          (
            "jelly_glass(...)",
            "blur, bevel, depth, tint",
            "12px / 8px",
            if is_zh {
              "液态果冻折射玻璃，支持斜角法线与深度折射"
            } else {
              "Refractive liquid glass with beveled normal highlights and depth"
            },
          ),
          (
            "backdrop_blur(...)",
            "radius, saturation, tint",
            "12px / 1.0",
            if is_zh {
              "轻量级实时背景高斯模糊与饱和度增强"
            } else {
              "Lightweight real-time backdrop blur with saturation boost"
            },
          ),
          (
            "outer_glow(...)",
            "color, radius, strength",
            "12px / 0.6",
            if is_zh {
              "节点外轮廓霓虹辉光，支持阴影扩张与强调高亮"
            } else {
              "Analytical outer bloom glow around rounded bounds"
            },
          ),
          (
            "crt_glass(...)",
            "scanlines, curvature, vignette",
            "0.4 / 0.1",
            if is_zh {
              "复古 CRT 扫描线、微曲面与暗角滤镜"
            } else {
              "Retro CRT scanlines, subtle screen curvature, and vignette"
            },
          ),
          (
            "EffectQuality",
            "Auto | Full | Reduced | Minimal",
            "Auto",
            if is_zh {
              "按设备性能或无障碍偏好自动降级模糊半径与采样分辨率"
            } else {
              "Scales blur passes and shader resolution for performance or reduced motion"
            },
          ),
        ],
      ),
    ],
    test_id="doc-theme-fx-page",
  )
}

///|
fn render_theme_fx_doc(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let is_zh = ctx.is_zh_peek()
  let toc = if is_zh {
    [
      ("tokens", "O(Δ) 语义主题体系"),
      ("palette", "实时主题色板"),
      ("glass-fx", "GPU 毛玻璃与画质分级"),
      ("api", "API 参考"),
    ]
  } else {
    [
      ("tokens", "O(Δ) Semantic Tokens"),
      ("palette", "Live Theme Palette"),
      ("glass-fx", "GPU Glass & Quality Tiers"),
      ("api", "API Reference"),
    ]
  }
  (vdoc_bilingual_page(ctx, render_theme_fx_doc_body), toc)
}
