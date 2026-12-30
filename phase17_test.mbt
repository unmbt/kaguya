///|
/// Phase 17A: Verify all 5 flagship `ui_shader` presets validate cleanly and compile
/// to all 4 GPU targets (HLSL 5.0, GLSL 330, GLES 300, MSL 2.1) with required stdlib preambles.
test "phase17a ui_shader four-backend codegen and validation" {
  let presets = [
    @ui_shader.aurora_effect(),
    @ui_shader.spectrum_effect(),
    @ui_shader.weather_pane_effect(),
    @ui_shader.knob_effect(),
    @ui_shader.pad_effect(),
  ]
  for def in presets {
    assert_true(def.validate() is Ok(_))
    let hlsl = @ui_shader.compile_effect(def, @ui_shader.EffectTarget::Hlsl50)
    let glsl = @ui_shader.compile_effect(def, @ui_shader.EffectTarget::Glsl330)
    let gles = @ui_shader.compile_effect(def, @ui_shader.EffectTarget::Gles300)
    let msl = @ui_shader.compile_effect(def, @ui_shader.EffectTarget::Msl21)
    assert_true(hlsl.contains("cbuffer KgyEffectCB"))
    assert_true(hlsl.contains("ps_effect("))
    assert_true(glsl.contains("#version 330 core"))
    assert_true(glsl.contains("kgy_gl_uv("))
    assert_true(gles.contains("#version 300 es"))
    assert_true(gles.contains("precision highp float;"))
    assert_true(msl.contains("using namespace metal;"))
    assert_true(msl.contains("fragment float4 ps_effect("))
  }
  // Spectrum also provides a ping-pong history update pass
  let spec_upd = @ui_shader.compile_effect(
    @ui_shader.spectrum_effect(),
    @ui_shader.EffectTarget::Hlsl50,
    update_pass=true,
  )
  assert_true(spec_upd.contains("ps_effect_update("))
}

///|
/// Phase 17A: Verify pure MoonBit `EffectIR` software interpreter determinism,
/// finite outputs, ping-pong `HistoryBuffer` persistence, and 3-tier `EffectQuality`.
test "phase17a ui_shader software interpreter history and quality tiers" {
  let spec = @ui_shader.spectrum_effect()
  let hist = @ui_shader.HistoryBuffer::new(24, 2)
  let params = Array::make(@ui_protocol.EFFECT_PARAM_SLOTS, (0.0 : Float))
  for i in 0..<24 {
    params[i] = (0.85 : Float)
  }
  params[24] = (0.0 : Float)
  let frame1 = @ui_shader.render_effect_rgba(
    spec,
    24,
    24,
    params~,
    time=0.05,
    history=hist,
  )
  assert_eq(frame1.length(), 24 * 24 * 4)
  // Frame 2 with zeroed input should retain decayed energy from ping-pong HistoryBuffer
  let zero_params = Array::make(@ui_protocol.EFFECT_PARAM_SLOTS, (0.0 : Float))
  zero_params[24] = (0.0 : Float)
  let frame2 = @ui_shader.render_effect_rgba(
    spec,
    24,
    24,
    params=zero_params,
    time=0.10,
    history=hist,
  )
  let mut lit_pixels = 0
  for i in 0..<(24 * 24) {
    if frame2[i * 4 + 3].to_int() > 10 {
      lit_pixels = lit_pixels + 1
    }
  }
  assert_true(lit_pixels > 20)

  // Weather pane reacts deterministically to Full vs Minimal quality tier
  let wp = @ui_shader.weather_pane_effect()
  let wp_params : Array[Float] = [0.7, 0.6, 0.5]
  let tex0 = @ui_shader.EffectTexture::noise_tile(size=16, seed=42U)
  let tex1 = @ui_shader.EffectTexture::noise_tile(size=16, seed=99U)
  let full_px = @ui_shader.render_effect_rgba(
    wp,
    16,
    16,
    params=wp_params,
    quality=@ui_protocol.EffectQuality::Full,
    textures=[tex0, tex1],
  )
  let min_px = @ui_shader.render_effect_rgba(
    wp,
    16,
    16,
    params=wp_params,
    quality=@ui_protocol.EffectQuality::Minimal,
    textures=[tex0, tex1],
  )
  assert_true(full_px != min_px)
}

///|
/// Phase 17A: Verify mandatory `EffectClock` lifecycle gating (`Static` = 0 wakeups,
/// `Continuous(speed_slot)` advances with 0 reactive callbacks & sleeps when speed=0,
/// `Window(trigger_slot, duration_s)` sleeps automatically once window expires).
test "phase17a shader_box clock gating zero callbacks and auto sleep" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @engine_core.clear_custom_animators()

  let app = @engine_core.HeadlessApp::new(width=400, height=300)
  let aurora_speed = @ui_reactive.use_signal((1.0 : Float))
  let pad_trigger = @ui_reactive.use_signal((0.0 : Float))
  let reactive_runs = Ref(0)

  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
      @ui_shader.shader_box(
        effect=@ui_shader.aurora_effect(),
        width=@ui_protocol.Size::Px(80.0),
        height=@ui_protocol.Size::Px(40.0),
        render_scale=0.25,
        test_id="test-aurora",
        params=fn(u) {
          reactive_runs.val = reactive_runs.val + 1
          u.set_float(0, aurora_speed.get())
          u.set_float(1, 0.5)
        },
      ),
      @ui_shader.shader_box(
        effect=@ui_shader.pad_effect(),
        width=@ui_protocol.Size::Px(48.0),
        height=@ui_protocol.Size::Px(48.0),
        render_scale=0.25,
        test_id="test-pad",
        params=fn(u) {
          u.set_float(0, 1.0)
          u.set_float(1, pad_trigger.get())
        },
      ),
    ])
  })

  // Advance 120 frames of continuous aurora playback -> 0 additional reactive callback invocations!
  let runs_after_mount = reactive_runs.val
  for _ in 0..<120 {
    app.advance(ms=8.333)
  }
  assert_eq(reactive_runs.val, runs_after_mount)
  // Pad's 0.45s Window expired (120 * 8.333ms = 1.0s), while aurora (speed=1.0) stays active.
  assert_eq(app.active_animation_count(), 1)

  // Setting aurora speed to 0.0 immediately puts the whole engine to sleep!
  aurora_speed.set(0.0)
  app.advance(ms=16.666)
  app.advance(ms=16.666)
  assert_eq(app.active_animation_count(), 0)
  assert_true(app.is_idle())

  // Dev MCP / engine_core effect inspector hooks discover active shader nodes & override params
  let active_list = @engine_core.list_active_effects()
  assert_eq(active_list.length(), 2)
  assert_true(@engine_core.set_active_effect_param("test-aurora", 0, 1.25))
  app.advance(ms=8.333)
  assert_true(app.active_animation_count() >= 1)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @engine_core.clear_custom_animators()
}

///|
/// Phase 17B: Verify FLIP `animate_layout` and cross-tree `shared_id` element handoff
/// start at old geometry on frame 0 and converge smoothly via 120Hz springs.
test "phase17b flip animate_layout and shared_id handoff" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()

  let app = @engine_core.HeadlessApp::new(width=600, height=400)
  let expanded = @ui_reactive.use_signal(false)
  let swapped = @ui_reactive.use_signal(false)

  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
      // 1) animate_layout node that shifts downward when `swapped` flips
      @ui_dsl.show(fn() { swapped.get() }, fn() {
        @ui_dsl.column(
          width=@ui_protocol.Size::Px(100.0),
          height=@ui_protocol.Size::Px(80.0),
        )
      }),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(120.0),
          @ui_dsl.h(40.0),
          @ui_dsl.animate_layout(),
          @ui_dsl.bg(@ui_protocol.Color::hex(0x4F46E5U)),
        ]),
        test_id="flip-box",
      ),
      // 2) shared_id element flying from small sidebar tile (60x60) to hero cover (160x160)
      @ui_dsl.show(
        fn() { expanded.get() },
        fallback=fn() {
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(60.0),
              @ui_dsl.h(60.0),
              @ui_dsl.shared_id("album-cover"),
              @ui_dsl.bg(@ui_protocol.Color::hex(0xEC4899U)),
            ]),
            test_id="cover-small",
          )
        },
        fn() {
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::only(left=180.0, top=40.0),
            children=[
              @ui_dsl.column(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w(160.0),
                  @ui_dsl.h(160.0),
                  @ui_dsl.shared_id("album-cover"),
                  @ui_dsl.bg(@ui_protocol.Color::hex(0xEC4899U)),
                ]),
                test_id="cover-hero",
              ),
            ],
          )
        },
      ),
    ])
  })

  let _ = app.settle(max_frames=30)
  let flip_id = app.arena().node_id_by_test_id("flip-box").unwrap()
  let y_before = app.query_rect("flip-box").unwrap().y

  // Trigger layout shift on flip-box
  swapped.set(true)
  app.advance(ms=0.0)
  let y_after = app.query_rect("flip-box").unwrap().y
  assert_true(y_after > y_before + (50.0 : Float))
  // Immediately after layout, inverse FLIP transform holds the box at its previous visual Y!
  let tr_flip = app.arena().transform_of(flip_id).unwrap()
  assert_true(tr_flip.ty < (-50.0 : Float))
  assert_true(app.active_animation_count() >= 1)
  let _ = app.settle(max_frames=180)
  let tr_settled = app.arena().transform_of(flip_id).unwrap()
  assert_eq(tr_settled.ty, (0.0 : Float))

  // Trigger shared_id handoff from cover-small (x=0, w=60) -> cover-hero (x=180, w=160)
  expanded.set(true)
  app.advance(ms=0.0)
  let hero_id = app.arena().node_id_by_test_id("cover-hero").unwrap()
  let tr_hero0 = app.arena().transform_of(hero_id).unwrap()
  assert_true(tr_hero0.tx < (-100.0 : Float))
  assert_true(tr_hero0.sx < (0.6 : Float))
  // Advance and verify smooth convergence back to identity (0, 0, 1, 1)
  let _ = app.settle(max_frames=200)
  let tr_hero_end = app.arena().transform_of(hero_id).unwrap()
  assert_eq(tr_hero_end.tx, (0.0 : Float))
  assert_eq(tr_hero_end.sx, (1.0 : Float))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
/// Phase 17B: Verify 4-slot 32ms Gesture Velocity Handoff, spring overshoot from `v0 = 1200 px/s`,
/// staggered list entrance delays (`delay_remaining`), and render-thread effect interpolation.
test "phase17b gesture velocity handoff stagger delay and effect interpolation" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()

  let app = @engine_core.HeadlessApp::new(width=600, height=400)
  let items = @ui_reactive.use_signal(["Track A", "Track B", "Track C"])
  let glow_strong = @ui_reactive.use_signal(false)

  let (_, scope) = @kaguya.mount_headless_direct(app, fn() {
    @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(120.0),
          @ui_dsl.h(60.0),
          @ui_dsl.animate(
            @ui_protocol.Transition::spring_duration(
              duration_s=0.35,
              bounce=0.25,
            ),
          ),
          @ui_dsl.visual_dyn(fn() {
            let rad : Float = if glow_strong.get() { 28.0 } else { 8.0 }
            {
              ..@ui_protocol.VisualStyle::empty(),
              effect: Some(
                @ui_protocol.VisualEffect::OuterGlow(
                  color=@ui_protocol.Color::hex(0xFB923CU),
                  radius=rad,
                  strength=0.85,
                ),
              ),
            }
          }),
        ]),
        test_id="fling-card",
      ),
      @ui_dsl.for_each(fn() { items.get() }, key=fn(s) { s }, stagger_ms=40.0, fn(
        s,
      ) {
        @ui_dsl.column(
          width=@ui_protocol.Size::Px(200.0),
          height=@ui_protocol.Size::Px(28.0),
          test_id="row-\{s}",
          children=[@ui_dsl.text(s)],
        )
      }),
    ])
  })

  // Stagger check: after 20ms, Track A (delay 0ms) has started fading in,
  // while Track C (delay 80ms) is still waiting at opacity 0.0!
  app.advance(ms=20.0)
  let row_a = app.arena().node_id_by_test_id("row-Track A").unwrap()
  let row_c = app.arena().node_id_by_test_id("row-Track C").unwrap()
  let op_a = app.arena().visual_style_of(row_a).unwrap().opacity.unwrap_or(0.0)
  let op_c = app.arena().visual_style_of(row_c).unwrap().opacity.unwrap_or(0.0)
  assert_true(op_a > (0.05 : Float))
  assert_eq(op_c, (0.0 : Float))

  // Settle all staggered rows to full opacity 1.0
  let _ = app.settle(max_frames=200)
  let op_c_done = app.arena().visual_style_of(row_c).unwrap().opacity.unwrap_or(
    0.0,
  )
  assert_eq(op_c_done, (1.0 : Float))

  // 4-slot 32ms pointer velocity ring buffer tracking
  let _ = app.pointer_down(100.0, 100.0)
  app.advance(ms=10.0)
  let _ = app.pointer_move(112.0, 100.0)
  app.advance(ms=10.0)
  let _ = app.pointer_move(124.0, 100.0)
  let (vx, _) = app.pointer_velocity()
  // 24px over 20ms = ~1200 px/s
  assert_true(vx > (1000.0 : Float) && vx < (1400.0 : Float))

  // Fling node from tx=0 toward target tx=0 with initial velocity v0 = 1200 px/s -> positive overshoot!
  let card_id = app.arena().node_id_by_test_id("fling-card").unwrap()
  app.fling_node(card_id, to_tx=0.0, to_ty=0.0, vx=1200.0, vy=0.0)
  app.advance(ms=16.666)
  let tr1 = app.arena().transform_of(card_id).unwrap()
  assert_true(tr1.tx > (10.0 : Float))
  let _ = app.settle(max_frames=240)
  assert_eq(app.arena().transform_of(card_id).unwrap().tx, (0.0 : Float))

  // Render-thread effect parameter interpolation (radius 8.0 -> 28.0 smoothly)
  glow_strong.set(true)
  app.advance(ms=24.0)
  match app.arena().visual_style_of(card_id).unwrap().effect {
    Some(@ui_protocol.VisualEffect::OuterGlow(radius~, ..)) =>
      assert_true(radius > (8.1 : Float) && radius < (27.9 : Float))
    _ => assert_true(false)
  }
  let _ = app.settle(max_frames=240)
  match app.arena().visual_style_of(card_id).unwrap().effect {
    Some(@ui_protocol.VisualEffect::OuterGlow(radius~, ..)) =>
      assert_true(radius >= (27.9 : Float))
    _ => assert_true(false)
  }

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
