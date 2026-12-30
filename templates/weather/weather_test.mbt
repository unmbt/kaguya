///|
fn read_text_by_id(app : @engine_core.HeadlessApp, tid : String) -> String {
  match app.arena().node_id_by_test_id(tid) {
    Some(id) => app.arena().node_text(id).unwrap_or("")
    None => ""
  }
}

///|
test "weather shaders validate, compile to HLSL 5.0 and all GPU targets, and render RGBA" {
  let scene = @weather.weather_scene_effect()
  let pane = @weather.weather_glass_pane_effect()
  let radar = @weather.rain_radar_effect()
  assert_true(scene.validate() is Ok(_))
  assert_true(pane.validate() is Ok(_))
  assert_true(radar.validate() is Ok(_))

  // Verify HLSL 5.0 codegen for all 3 shaders
  let scene_hlsl = @ui_shader.compile_effect(
    scene,
    @ui_shader.EffectTarget::Hlsl50,
  )
  let pane_hlsl = @ui_shader.compile_effect(
    pane,
    @ui_shader.EffectTarget::Hlsl50,
  )
  let radar_hlsl = @ui_shader.compile_effect(
    radar,
    @ui_shader.EffectTarget::Hlsl50,
  )
  assert_true(scene_hlsl.length() > 256)
  assert_true(scene_hlsl.contains("ps_effect"))
  assert_true(scene_hlsl.contains("u_tex0"))
  assert_true(scene_hlsl.contains("u_tex1"))
  assert_true(pane_hlsl.length() > 256)
  assert_true(pane_hlsl.contains("ps_effect"))
  assert_true(pane_hlsl.contains("u_backdrop"))
  assert_true(pane_hlsl.contains("u_raw_backdrop"))
  assert_true(pane_hlsl.contains("kgy_bevel_normal"))
  assert_true(radar_hlsl.length() > 128)
  assert_true(radar_hlsl.contains("ps_effect"))

  // Verify cross-backend codegen targets also emit valid shaders
  let pane_glsl = @ui_shader.compile_effect(
    pane,
    @ui_shader.EffectTarget::Glsl330,
  )
  let pane_gles = @ui_shader.compile_effect(
    pane,
    @ui_shader.EffectTarget::Gles300,
  )
  let pane_msl = @ui_shader.compile_effect(pane, @ui_shader.EffectTarget::Msl21)
  assert_true(pane_glsl.length() > 256)
  assert_true(pane_gles.length() > 256)
  assert_true(pane_msl.length() > 256)

  // Software render_effect_rgba verification for all 3 shaders (storm + snow + blended cross-fade regimes)
  let b_storm = @weather.BlendedAtmosphere::from_weather(
    @weather.WeatherCondition::Storm,
    @weather.DayPhase::Day,
  )
  let scene_params : Array[Float] = [
    1.0,
    b_storm.rain,
    b_storm.snow,
    b_storm.top_r,
    b_storm.top_g,
    b_storm.top_b,
    b_storm.horizon_r,
    b_storm.horizon_g,
    b_storm.horizon_b,
    b_storm.accent_r,
    b_storm.accent_g,
    b_storm.accent_b,
    b_storm.cloud,
    b_storm.daylight,
    0.0,
    b_storm.storm,
    0.0,
    b_storm.sun_y,
  ]
  let scene_rgba = @ui_shader.render_effect_rgba(
    scene,
    48,
    32,
    params=scene_params,
    time=0.25,
  )
  assert_eq(scene_rgba.length(), 48 * 32 * 4)

  // Simultaneous cross-fade mid-transition (rain + snow + storm active together)
  let scene_blend_params : Array[Float] = [
    1.0,
    0.55,
    0.42,
    b_storm.top_r,
    b_storm.top_g,
    b_storm.top_b,
    b_storm.horizon_r,
    b_storm.horizon_g,
    b_storm.horizon_b,
    b_storm.accent_r,
    b_storm.accent_g,
    b_storm.accent_b,
    0.85,
    0.35,
    0.0,
    0.58,
    0.0,
    0.25,
  ]
  let scene_blend_rgba = @ui_shader.render_effect_rgba(
    scene,
    48,
    32,
    params=scene_blend_params,
    time=0.40,
  )
  assert_eq(scene_blend_rgba.length(), 48 * 32 * 4)

  let noise0 = @ui_shader.EffectTexture::noise_tile(size=16, seed=101U)
  let noise1 = @ui_shader.EffectTexture::noise_tile(size=16, seed=202U)
  let pane_snow_rgba = @ui_shader.render_effect_rgba(
    pane,
    48,
    32,
    params=[0.0, 0.96, 0.0, 0.78, 1.0, 0.0, 0.16, 1.0],
    time=0.50,
    radius=10.0,
    textures=[noise0, noise1],
  )
  assert_eq(pane_snow_rgba.length(), 48 * 32 * 4)

  let pane_storm_rgba = @ui_shader.render_effect_rgba(
    pane,
    48,
    32,
    params=[0.96, 0.0, 1.0, 0.78, 1.0, 137.0, 0.16, 1.0],
    time=0.25,
    radius=10.0,
    textures=[noise0, noise1],
  )
  assert_eq(pane_storm_rgba.length(), 48 * 32 * 4)

  let pane_blend_rgba = @ui_shader.render_effect_rgba(
    pane,
    48,
    32,
    params=[0.52, 0.44, 0.56, -0.20, 1.0, 42.0, 0.16, 1.0],
    time=0.40,
    radius=10.0,
    textures=[noise0, noise1],
  )
  assert_eq(pane_blend_rgba.length(), 48 * 32 * 4)

  let radar_rgba = @ui_shader.render_effect_rgba(
    radar,
    48,
    48,
    params=[1.0, 0.85, 1.8],
    time=0.65,
  )
  assert_eq(radar_rgba.length(), 48 * 48 * 4)
}

///|
test "weather app headless interactions, zero diagnostics, 5 views, and framebuffer render" {
  let _ = @ui_reactive.take_diagnostics()
  let engine = @engine_core.HeadlessApp::new(width=1240, height=780)
  engine.set_effect_quality(@ui_protocol.EffectQuality::Minimal)
  let state = @weather.WeatherState::new(
    initial_city=0,
    initial_view=@weather.WeatherView::Now,
    animate_backdrop=false,
  )
  let (_, scope) = @kaguya.mount_headless_direct(
    engine,
    fn() { @weather.build_weather_app(state~, frameless=true) },
    diagnostics=true,
  )
  let _ = engine.settle(max_frames=3, step_ms=16.667)

  // Zero reactive diagnostics on initial mount
  let diags = @ui_reactive.take_diagnostics()
  assert_eq(diags.length(), 0)

  // Initial state: Amsterdam, NL, Snow, Day, Celsius (8°)
  assert_eq(read_text_by_id(engine, "hero-city"), "Amsterdam, NL")
  assert_eq(read_text_by_id(engine, "hero-temp"), "8°")
  assert_eq(read_text_by_id(engine, "hero-condition"), "Snow")

  // Layout bounds sanity at 1240x780 (no vertical overflow out of viewport)
  assert_true(engine.query_rect("weather-root") is Some(_))
  match engine.query_rect("daily-card") {
    Some(r) => {
      assert_true(r.width > (400.0 : Float))
      assert_true(r.y + r.height <= (780.5 : Float))
    }
    None => assert_true(false)
  }
  match engine.query_rect("radar-card") {
    Some(r) => {
      assert_true(r.width > (250.0 : Float))
      assert_true(r.y + r.height <= (780.5 : Float))
    }
    None => assert_true(false)
  }

  // Open city picker popover via topbar search button and switch cities
  engine.click_by_id("topbar-search-btn")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_true(state.city_menu_open.peek())

  engine.click_by_id("city-btn-1")
  state.snap_transition()
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.city_index.peek(), 1)
  assert_eq(state.condition.peek(), @weather.WeatherCondition::Clear)
  assert_eq(read_text_by_id(engine, "hero-city"), "Tokyo, JP")
  assert_eq(read_text_by_id(engine, "hero-temp"), "18°")
  assert_true(!state.city_menu_open.peek())

  // Click hero city row to cycle Tokyo -> Reykjavik
  engine.click_by_id("hero-city-btn")
  state.snap_transition()
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.city_index.peek(), 2)
  assert_eq(state.condition.peek(), @weather.WeatherCondition::Snow)
  assert_eq(read_text_by_id(engine, "hero-city"), "Reykjavik, IS")
  assert_eq(read_text_by_id(engine, "hero-temp"), "-2°")

  // Switch back to Amsterdam via city popover
  engine.click_by_id("topbar-search-btn")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  engine.click_by_id("city-btn-0")
  state.snap_transition()
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(read_text_by_id(engine, "hero-city"), "Amsterdam, NL")

  // Switch conditions via compact top-right condition pills: Storm -> Rain -> Clear -> Snow
  engine.click_by_id("cond-btn-storm")
  state.snap_transition()
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.condition.peek(), @weather.WeatherCondition::Storm)
  assert_eq(read_text_by_id(engine, "hero-condition"), "Thunderstorm")

  engine.click_by_id("cond-btn-rain")
  state.snap_transition()
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.condition.peek(), @weather.WeatherCondition::Rain)
  assert_eq(read_text_by_id(engine, "hero-condition"), "Light Rain")

  engine.click_by_id("cond-btn-clear")
  state.snap_transition()
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.condition.peek(), @weather.WeatherCondition::Clear)
  assert_eq(read_text_by_id(engine, "hero-condition"), "Sunny")

  engine.click_by_id("cond-btn-snow")
  state.snap_transition()
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.condition.peek(), @weather.WeatherCondition::Snow)
  assert_eq(read_text_by_id(engine, "hero-condition"), "Snow")

  // Open atmosphere preview popover and cycle day phase
  engine.click_by_id("topbar-sliders-btn")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_true(state.preview_popover_open.peek())
  let phase0 = state.phase.peek()
  engine.click_by_id("phase-cycle-btn")
  state.snap_transition()
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.phase.peek(), @weather.phase_next(phase0))
  engine.click_by_id("topbar-sliders-btn")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_true(!state.preview_popover_open.peek())

  // Toggle °C / °F via left rail button (8°C -> 46°F -> 8°C)
  engine.click_by_id("rail-unit-btn")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_true(state.use_fahrenheit.peek())
  assert_eq(read_text_by_id(engine, "hero-temp"), "46°")

  engine.click_by_id("rail-unit-btn")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_true(!state.use_fahrenheit.peek())
  assert_eq(read_text_by_id(engine, "hero-temp"), "8°")

  // Switch across all 5 views: Now -> Radar -> Calendar -> Charts -> Settings -> Now
  engine.click_by_id("nav-radar")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.view.peek(), @weather.WeatherView::Radar)
  assert_true(engine.query_rect("radar-large-box") is Some(_))

  engine.click_by_id("nav-calendar")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.view.peek(), @weather.WeatherView::Calendar)
  assert_true(engine.query_rect("calendar-grid") is Some(_))

  engine.click_by_id("nav-charts")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.view.peek(), @weather.WeatherView::Charts)
  assert_true(engine.query_rect("charts-temp-canvas") is Some(_))
  assert_true(engine.query_rect("charts-precip-canvas") is Some(_))

  engine.click_by_id("nav-settings")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.view.peek(), @weather.WeatherView::Settings)
  assert_true(engine.query_rect("settings-view") is Some(_))

  // Verify EffectQuality switching inside Settings
  engine.click_by_id("settings-quality-reduced")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.effect_quality.peek(), @ui_protocol.EffectQuality::Reduced)

  engine.click_by_id("settings-quality-minimal")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.effect_quality.peek(), @ui_protocol.EffectQuality::Minimal)

  engine.click_by_id("settings-quality-full")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.effect_quality.peek(), @ui_protocol.EffectQuality::Full)

  engine.click_by_id("nav-now")
  let _ = engine.settle(max_frames=2, step_ms=16.667)
  assert_eq(state.view.peek(), @weather.WeatherView::Now)

  // Verify zero reactive diagnostics accumulated across all interactions & view switches
  assert_eq(@ui_reactive.take_diagnostics().length(), 0)

  // Render full 1240x780 RGBA framebuffer and confirm non-blank output
  let bg = @weather.sky_palette(state.condition.peek(), state.phase.peek()).bg_fallback
  let fb = engine.render_framebuffer(bg~)
  assert_eq(fb.width(), 1240)
  assert_eq(fb.height(), 780)
  let px = fb.raw_pixels()
  assert_eq(px.length(), 1240 * 780 * 4)
  let p_top = fb.pixel_at(200, 80)
  let p_mid = fb.pixel_at(400, 420)
  let p_rad = fb.pixel_at(980, 560)
  assert_true(p_top != p_mid || p_mid != p_rad)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_dsl.reset_dsl_mounts()
}

///|
test "weather smooth 2s transition cross-fades snow to storm and settles to zero idle" {
  let state = @weather.WeatherState::new(
    initial_city=0,
    initial_condition=@weather.WeatherCondition::Snow,
    initial_phase=@weather.DayPhase::Day,
  )

  // Frame 0 starts immediately at target Snow state with zero unwanted fade-in
  let b0 = state.blended.peek()
  assert_true(b0.snow > (0.9 : Float))
  assert_eq(b0.rain, (0.0 : Float))
  assert_eq(b0.storm, (0.0 : Float))
  assert_true(!state.transition_active)
  assert_true(!state.needs_transition())
  assert_true(!state.tick_transition(0.016))

  // Switch Snow -> Storm: mid-transition must smoothly cross-fade Snow + Rain + Storm simultaneously
  state.condition.set(@weather.WeatherCondition::Storm)
  assert_true(state.needs_transition())
  let active_mid = state.tick_transition(0.4)
  assert_true(active_mid)
  assert_true(state.transition_active)
  let b_mid = state.blended.peek()
  assert_true(b_mid.snow > (0.1 : Float))
  assert_true(b_mid.rain > (0.1 : Float))
  assert_true(b_mid.storm > (0.1 : Float))

  // Tick to completion and verify clean convergence & 0Hz idle settle
  let mut steps = 0
  let mut running = true
  while running && steps < 200 {
    running = state.tick_transition(0.05)
    steps = steps + 1
  }
  assert_true(!running)
  assert_true(steps > 10 && steps < 120)
  let b_end = state.blended.peek()
  assert_eq(b_end.snow, (0.0 : Float))
  assert_eq(b_end.storm, (1.0 : Float))
  assert_true(b_end.rain > (0.9 : Float))
  assert_true(!state.transition_active)
  assert_true(!state.needs_transition())
  assert_true(!state.tick_transition(0.016))

  // Verify Day -> Night smooth daylight interpolation and snap_transition()
  state.phase.set(@weather.DayPhase::Night)
  assert_true(state.tick_transition(0.4))
  let b_dusk = state.blended.peek()
  assert_true(b_dusk.daylight < b_end.daylight)
  assert_true(
    b_dusk.daylight > @weather.phase_daylight(@weather.DayPhase::Night),
  )
  state.snap_transition()
  assert_true(!state.needs_transition())
  assert_eq(
    state.blended.peek().daylight,
    @weather.phase_daylight(@weather.DayPhase::Night),
  )

  // Verify all 3 shaders validate and compile cleanly to HLSL 5.0
  let scene = @weather.weather_scene_effect()
  let pane = @weather.weather_glass_pane_effect()
  let radar = @weather.rain_radar_effect()
  assert_true(scene.validate() is Ok(_))
  assert_true(pane.validate() is Ok(_))
  assert_true(radar.validate() is Ok(_))
  assert_true(
    @ui_shader.compile_effect(scene, @ui_shader.EffectTarget::Hlsl50).contains(
      "ps_effect",
    ),
  )
  assert_true(
    @ui_shader.compile_effect(pane, @ui_shader.EffectTarget::Hlsl50).contains(
      "ps_effect",
    ),
  )
  assert_true(
    @ui_shader.compile_effect(radar, @ui_shader.EffectTarget::Hlsl50).contains(
      "ps_effect",
    ),
  )
}
