///|
const SPLASH_AUTO_DISMISS_MS : Double = 1450.0

///|
/// Build the custom MoonBit Shader DSL celestial aurora backdrop for the fullscreen Splash screen.
/// Renders a deep indigo-obsidian night sky with flowing emerald, cyan, and violet aurora ribbons
/// and a softly pulsing crescent moon halo centered behind the Kaguya emblem.
pub fn kaguya_splash_shader() -> @ui_shader.EffectDef {
  @ui_shader.define_effect(
    "kaguya_studio_splash",
    caps=@ui_shader.EffectCaps::of(),
    clock=@ui_shader.EffectClock::continuous(),
    shade=fn(b) {
      let uv = b.let_v2(b.local_uv())
      let p = b.let_v2(b.centered())
      let t = b.let_f(b.time())
      let q = b.quality()

      // Deep indigo-obsidian celestial gradient backdrop
      let base_bg = b.let_v3(
        b.v3(0.03, 0.04, 0.10).mix(b.v3(0.07, 0.05, 0.16), uv.y()),
      )

      // Flowing FBM + sinusoidal aurora curtains
      let drift = b.vec2(
        uv.x().mul(b.f(2.2)).add(t.mul(b.f(0.24))),
        uv.y().mul(b.f(1.6)).sub(t.mul(b.f(0.11))),
      )
      let n1 = b.let_f(b.fbm(drift, octaves=3))
      let wave1 = b.let_f(
        uv.x().mul(b.f(3.8)).add(t.mul(b.f(0.65))).add(n1.mul(b.f(2.0))).sin(),
      )
      let band1 = b.let_f(
        b
        .f(1.0)
        .sub(
          uv.y().sub(b.f(0.36).add(wave1.mul(b.f(0.15)))).abs().mul(b.f(3.0)),
        )
        .clamp(b.f(0.0), b.f(1.0)),
      )
      let wave2 = b.let_f(
        uv.x().mul(b.f(2.9)).sub(t.mul(b.f(0.48))).add(n1.mul(b.f(1.5))).cos(),
      )
      let band2 = b.let_f(
        b
        .f(1.0)
        .sub(
          uv.y().sub(b.f(0.64).add(wave2.mul(b.f(0.14)))).abs().mul(b.f(2.5)),
        )
        .clamp(b.f(0.0), b.f(1.0)),
      )
      let ribbon = b.let_f(
        band1
        .pow(b.f(1.8))
        .mul(b.f(0.46))
        .add(band2.pow(b.f(2.1)).mul(b.f(0.38))),
      )

      // Emerald -> Violet -> Cyan perceptual aurora palette
      let c_emerald = b.v3(0.38, 0.89, 0.72)
      let c_violet = b.v3(0.65, 0.54, 0.98)
      let c_cyan = b.v3(0.22, 0.76, 0.97)
      let aurora_col = b.let_v3(
        b.oklch_mix(c_emerald, c_violet, uv.x()).mix(c_cyan, n1.mul(b.f(0.48))),
      )

      // Centered glowing crescent moon halo (balanced contrast behind white title/tagline)
      let mp = b.let_v2(p.sub(b.v2(0.0, -0.10)))
      let outer_d = b.let_f(b.sdf_circle(mp, b.f(0.36)))
      let cut_d = b.let_f(b.sdf_circle(mp.sub(b.v2(0.14, -0.07)), b.f(0.30)))
      let crescent_d = b.let_f(outer_d.max(cut_d.neg()))
      let pulse = b.let_f(b.f(0.88).add(t.mul(b.f(1.8)).sin().mul(b.f(0.12))))
      let halo = b.let_f(
        b.glow_falloff(outer_d.abs(), b.f(0.24)).mul(b.f(0.18)),
      )
      let crescent_glow = b.let_f(
        b
        .glow_falloff(crescent_d.max(b.f(0.0)), b.f(0.10))
        .mul(b.f(0.22))
        .mul(pulse),
      )

      // Soft radial vignette and quality-adaptive intensity
      let vig = b.let_f(
        b.f(1.0).sub(p.length().mul(b.f(0.42))).clamp(b.f(0.45), b.f(1.0)),
      )
      let detail_scale = b.let_f(q.sub(b.f(1.5)).select(b.f(0.55), b.f(0.95)))
      let lit = b.let_v3(
        base_bg
        .add(aurora_col.scale(ribbon.mul(detail_scale)))
        .add(b.v3(0.35, 0.82, 0.88).scale(halo.mul(pulse)))
        .add(b.v3(0.82, 0.98, 0.94).scale(crescent_glow))
        .scale(vig)
        .clamp01(),
      )
      b.rgba(lit, b.f(1.0))
    },
  )
}

///|
/// Animated SMIL SVG emblem for the Kaguya Moon-Prism splash hero.
fn kaguya_moon_emblem_svg() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 96 96\"><g fill=\"none\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><circle cx=\"48\" cy=\"48\" r=\"40\" stroke=\"#63E2B7\" stroke-opacity=\"0.24\" stroke-width=\"1.5\"/><g stroke=\"#70C0E8\" stroke-width=\"2\" stroke-dasharray=\"26 18 10 18\" stroke-opacity=\"0.72\"><circle cx=\"48\" cy=\"48\" r=\"35\"/><animateTransform attributeName=\"transform\" type=\"rotate\" from=\"0 48 48\" to=\"360 48 48\" dur=\"14s\" repeatCount=\"indefinite\"/></g><g stroke=\"#A78BFA\" stroke-width=\"1.6\" stroke-dasharray=\"12 20\" stroke-opacity=\"0.65\"><circle cx=\"48\" cy=\"48\" r=\"28\"/><animateTransform attributeName=\"transform\" type=\"rotate\" from=\"360 48 48\" to=\"0 48 48\" dur=\"9s\" repeatCount=\"indefinite\"/></g><path stroke=\"#63E2B7\" stroke-width=\"3.2\" stroke-dasharray=\"140\" stroke-dashoffset=\"140\" d=\"M46 25a19 19 0 0 0 22 22a23 23 0 1 1 -22 -22Z\"><animate fill=\"freeze\" attributeName=\"stroke-dashoffset\" dur=\"0.68s\" values=\"140;0\" keySplines=\"0.4 0 0.2 1\"/></path><g stroke=\"#F2C97D\" stroke-width=\"2.2\"><path d=\"M64 24v10M59 29h10\"/><animate attributeName=\"opacity\" values=\"0.35;1;0.35\" dur=\"1.8s\" repeatCount=\"indefinite\"/></g><g stroke=\"#F8FAFC\" stroke-width=\"1.8\"><path d=\"M28 64v6M25 67h6\"/><animate attributeName=\"opacity\" values=\"0.9;0.25;0.9\" dur=\"2.2s\" repeatCount=\"indefinite\"/></g></g></svg>"
}

///|
fn splash_skip_button(ctx : @core.StudioContext) -> @ui_dsl.Node {
  let label_node = @ui_dsl.text_dyn(
    fn() { ctx.t("splash.skip") },
    size=13.0,
    weight=@ui_protocol.FontWeight::Medium,
    color=@ui_protocol.Color::hex(0xE2E8F0U),
    align=@ui_protocol.TextAlign::Center,
  )
  let btn = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad_xy(18.0, 8.0),
      @ui_dsl.radius(999.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.bg(@ui_protocol.Color::rgba(15, 23, 42, 0.52)),
      @ui_dsl.border(1.0, @ui_protocol.Color::rgba(148, 163, 184, 0.36)),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
    ]),
    test_id="splash-skip-btn",
    children=[label_node],
  )
  let dismiss = fn() {
    if !ctx.splash_done.peek() {
      ctx.splash_done.set(true)
    }
  }
  let click_hid = @ui_protocol.register_handler(fn(ev) {
    if ev
      is @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        ..
      ) {
      dismiss()
    }
  })
  let key_hid = @ui_protocol.register_handler(fn(ev) {
    if ev
      is @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) {
      if key_code == @ui_protocol.KEY_ENTER ||
        key_code == @ui_protocol.KEY_SPACE {
        dismiss()
      }
    }
  })
  @ui_protocol.emit_bind_event(
    btn.id(),
    @ui_protocol.EventKind::Click,
    click_hid,
  )
  @ui_protocol.emit_bind_event(
    btn.id(),
    @ui_protocol.EventKind::KeyDown,
    key_hid,
  )
  let _ = @ui_reactive.use_effect(fn() {
    @ui_protocol.emit_set_semantics(btn.id(), {
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some(ctx.t("splash.skip")),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    })
  })
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(click_hid)
    @ui_protocol.unregister_handler(key_hid)
  })
  btn
}

///|
/// Fullscreen fixed Splash Animation overlay driven purely on the 120Hz render thread via
/// `kaguya_splash_shader`, SMIL animated SVG emblem, Lottie orbit loader, and spring entrances.
/// Automatically dismisses once after `1450ms` via a one-shot frame-step accumulator.
pub fn splash_overlay(ctx : @core.StudioContext) -> @ui_dsl.Node {
  @ui_dsl.show(
    fn() { !ctx.splash_done.get() },
    exit_transition=@ui_protocol.Transition::Tween(
      duration_ms=450.0,
      easing=@ui_protocol.Easing::EaseInOut,
    ),
    fn() {
      let elapsed : Ref[Double] = Ref(0.0)
      let settled : Ref[Bool] = Ref(false)

      @ui_dsl.on_frame_step(fn(dt_ms) {
        if settled.val || ctx.splash_done.peek() {
          settled.val = true
          return
        }
        if dt_ms > 0.0 {
          elapsed.val = elapsed.val + dt_ms
        }
        if elapsed.val >= SPLASH_AUTO_DISMISS_MS {
          settled.val = true
          ctx.splash_done.set(true)
        }
      })

      let emblem_wrap = @ui_dsl.column(
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        padding=@ui_protocol.Edge::all(10.0),
        radius=999.0,
        bg=@ui_protocol.Color::rgba(15, 23, 42, 0.36),
        border_width=1.0,
        border_color=@ui_protocol.Color::rgba(99, 226, 183, 0.32),
        children=[
          @ui_svg.svg_animated(
            kaguya_moon_emblem_svg(),
            size=92.0,
            color=@ui_protocol.Color::hex(0x63E2B7U),
            follow_theme=false,
            label="Kaguya Moon Prism Emblem",
            test_id="splash-emblem",
          ),
        ],
      )
      @ui_dsl.animate_enter(
        emblem_wrap,
        from_opacity=0.0,
        from_ty=28.0,
        transition=@ui_protocol.Transition::spring_duration(
          duration_s=0.65,
          bounce=0.22,
        ),
      )

      let heading = @ui_dsl.text(
        "Kaguya",
        size=52.0,
        weight=@ui_protocol.FontWeight::Bold,
        color=@ui_protocol.Color::hex(0xF8FAFCU),
        align=@ui_protocol.TextAlign::Center,
        test_id="splash-title",
      )
      @ui_dsl.animate_enter(
        heading,
        from_opacity=0.0,
        from_ty=22.0,
        delay_ms=140.0,
        transition=@ui_protocol.Transition::spring_duration(
          duration_s=0.60,
          bounce=0.18,
        ),
      )

      let tagline_block = @ui_dsl.column(
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        gap=12.0,
        children=[
          @ui_dsl.text_dyn(
            fn() { ctx.t("splash.tagline") },
            size=16.0,
            weight=@ui_protocol.FontWeight::Regular,
            color=@ui_protocol.Color::hex(0xCBD5E1U),
            align=@ui_protocol.TextAlign::Center,
            test_id="splash-tagline",
          ),
          @ui_dsl.row(
            padding=@ui_protocol.Edge::symmetric(vertical=4.0, horizontal=12.0),
            radius=999.0,
            bg=@ui_protocol.Color::rgba(99, 226, 183, 0.14),
            border_width=1.0,
            border_color=@ui_protocol.Color::rgba(99, 226, 183, 0.40),
            align=@ui_protocol.Align::Center,
            justify=@ui_protocol.Justify::Center,
            test_id="splash-version-pill",
            children=[
              @ui_dsl.text(
                "v" + @core.KAGUYA_VERSION,
                size=12.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                color=@ui_protocol.Color::hex(0x63E2B7U),
              ),
            ],
          ),
        ],
      )
      @ui_dsl.animate_enter(
        tagline_block,
        from_opacity=0.0,
        from_ty=18.0,
        delay_ms=280.0,
        transition=@ui_protocol.Transition::spring_duration(
          duration_s=0.55,
          bounce=0.15,
        ),
      )

      let loader_wrap = @ui_dsl.column(
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        margin=@ui_protocol.Edge::only(top=4.0),
        children=[
          @ui_lottie.lottie_view(
            @ui_lottie.lottie_orbit_loader_json(),
            width=44.0,
            height=44.0,
            loop_anim=true,
            label="Loading Kaguya Studio",
            test_id="splash-loader",
          ),
        ],
      )
      @ui_dsl.animate_enter(
        loader_wrap,
        from_opacity=0.0,
        from_ty=14.0,
        delay_ms=360.0,
        transition=@ui_protocol.Transition::spring_duration(
          duration_s=0.50,
          bounce=0.14,
        ),
      )

      let skip_wrap = @ui_dsl.column(
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        margin=@ui_protocol.Edge::only(top=6.0),
        children=[splash_skip_button(ctx)],
      )
      @ui_dsl.animate_enter(
        skip_wrap,
        from_opacity=0.0,
        from_ty=12.0,
        delay_ms=440.0,
        transition=@ui_protocol.Transition::spring_duration(
          duration_s=0.45,
          bounce=0.12,
        ),
      )

      let backdrop = @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Absolute,
        top=0.0,
        right=0.0,
        bottom=0.0,
        left=0.0,
        z_index=0,
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Fill,
        children=[splash_backdrop_layer(ctx)],
      )

      let foreground = @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::Center,
        gap=16.0,
        padding=@ui_protocol.Edge::all(24.0),
        z_index=1,
        children=[emblem_wrap, heading, tagline_block, loader_wrap, skip_wrap],
      )

      @ui_dsl.overlay(
        position=@ui_protocol.PositionMode::Fixed,
        top=0.0,
        right=0.0,
        bottom=0.0,
        left=0.0,
        z_index=2000,
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Fill,
        bg=@ui_protocol.Color::hex(0x080A18U),
        test_id="studio-splash",
        children=[backdrop, foreground],
      )
    },
  )
}

///|
fn splash_quality_key(q : @ui_protocol.EffectQuality) -> String {
  match q {
    @ui_protocol.EffectQuality::Auto => "auto"
    @ui_protocol.EffectQuality::Full => "full"
    @ui_protocol.EffectQuality::Reduced => "reduced"
    @ui_protocol.EffectQuality::Minimal => "minimal"
  }
}

///|
fn splash_backdrop_layer(ctx : @core.StudioContext) -> @ui_dsl.Node {
  let host = @ui_dsl.for_each(
    fn() { [ctx.effect_quality.get()] },
    key=fn(q) { "splash-q-\{splash_quality_key(q)}" },
    width=@ui_protocol.Size::Fill,
    fn(q) {
      @ui_shader.shader_box(
        effect=kaguya_splash_shader(),
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Fill,
        quality=q,
        label="Kaguya Celestial Aurora Splash",
        test_id="splash-shader-backdrop",
      )
    },
  )
  @ui_dsl.bind_layout_style(host, fn() {
    {
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      height: Some(@ui_protocol.Size::Fill),
    }
  })
  host
}
