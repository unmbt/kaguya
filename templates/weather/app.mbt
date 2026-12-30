///|
/// Optional GPU texture bundle for painted alpine sky/landscape plates and frosted glass maps.
/// When omitted (e.g. Headless tests or CI without local asset files), all shaders fall back
/// seamlessly to pure procedural sky/mountains, raindrops, and crystalline frost.
pub(all) struct WeatherTextures {
  sky_day : @ui_shader.EffectTexture?
  land_day : @ui_shader.EffectTexture?
  sky_dusk : @ui_shader.EffectTexture?
  land_dusk : @ui_shader.EffectTexture?
  sky_night : @ui_shader.EffectTexture?
  land_night : @ui_shader.EffectTexture?
  frost : @ui_shader.EffectTexture?
  glass_normal : @ui_shader.EffectTexture?
}

///|
/// Empty texture bundle triggering pure procedural fallback paths in all shaders.
pub fn WeatherTextures::empty() -> WeatherTextures {
  {
    sky_day: None,
    land_day: None,
    sky_dusk: None,
    land_dusk: None,
    sky_night: None,
    land_night: None,
    frost: None,
    glass_normal: None,
  }
}

///|
/// Continuously interpolated atmospheric shader weights & sky colors for silky 2.0s weather transitions.
#derive(Eq, Debug)
pub(all) struct BlendedAtmosphere {
  rain : Float
  snow : Float
  storm : Float
  cloud : Float
  daylight : Float
  sun_y : Float
  top_r : Float
  top_g : Float
  top_b : Float
  horizon_r : Float
  horizon_g : Float
  horizon_b : Float
  accent_r : Float
  accent_g : Float
  accent_b : Float
  radar_intensity : Float
}

///|
/// Compute the exact steady-state target `BlendedAtmosphere` for any `(WeatherCondition, DayPhase)`.
pub fn BlendedAtmosphere::from_weather(
  condition : WeatherCondition,
  phase : DayPhase,
) -> BlendedAtmosphere {
  let pal = sky_palette(condition, phase)
  let (rain, snow, storm, radar_intensity) : (Float, Float, Float, Float) = match
    condition {
    Clear => (0.0, 0.0, 0.0, 0.28)
    Cloudy => (0.0, 0.0, 0.0, 0.44)
    Rain => (0.88, 0.0, 0.0, 0.78)
    Snow => (0.0, 0.96, 0.0, 0.66)
    Storm => (0.96, 0.0, 1.0, 0.94)
  }
  {
    rain,
    snow,
    storm,
    cloud: pal.cloud_cover,
    daylight: pal.daylight,
    sun_y: pal.sun_y,
    top_r: pal.top.0,
    top_g: pal.top.1,
    top_b: pal.top.2,
    horizon_r: pal.horizon.0,
    horizon_g: pal.horizon.1,
    horizon_b: pal.horizon.2,
    accent_r: pal.accent.0,
    accent_g: pal.accent.1,
    accent_b: pal.accent.2,
    radar_intensity,
  }
}

///|
/// Convert the blended sky top RGB into a fallback window clear color.
pub fn BlendedAtmosphere::bg_color(
  self : BlendedAtmosphere,
) -> @ui_protocol.Color {
  rgb_to_color((self.top_r, self.top_g, self.top_b))
}

///|
fn abs_diff_f(a : Float, b : Float) -> Float {
  let d = a - b
  if d < (0.0 : Float) {
    -d
  } else {
    d
  }
}

///|
fn max_f(a : Float, b : Float) -> Float {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn blended_max_delta(a : BlendedAtmosphere, b : BlendedAtmosphere) -> Float {
  let mut m = abs_diff_f(a.rain, b.rain)
  m = max_f(m, abs_diff_f(a.snow, b.snow))
  m = max_f(m, abs_diff_f(a.storm, b.storm))
  m = max_f(m, abs_diff_f(a.cloud, b.cloud))
  m = max_f(m, abs_diff_f(a.daylight, b.daylight))
  m = max_f(m, abs_diff_f(a.sun_y, b.sun_y))
  m = max_f(m, abs_diff_f(a.top_r, b.top_r))
  m = max_f(m, abs_diff_f(a.top_g, b.top_g))
  m = max_f(m, abs_diff_f(a.top_b, b.top_b))
  m = max_f(m, abs_diff_f(a.horizon_r, b.horizon_r))
  m = max_f(m, abs_diff_f(a.horizon_g, b.horizon_g))
  m = max_f(m, abs_diff_f(a.horizon_b, b.horizon_b))
  m = max_f(m, abs_diff_f(a.accent_r, b.accent_r))
  m = max_f(m, abs_diff_f(a.accent_g, b.accent_g))
  m = max_f(m, abs_diff_f(a.accent_b, b.accent_b))
  m = max_f(m, abs_diff_f(a.radar_intensity, b.radar_intensity))
  m
}

///|
/// Reactive application state for the Kaguya Weather desktop template.
pub struct WeatherState {
  city_index : @ui_reactive.Signal[Int32]
  condition : @ui_reactive.Signal[WeatherCondition]
  phase : @ui_reactive.Signal[DayPhase]
  blended : @ui_reactive.Signal[BlendedAtmosphere]
  mut transition_active : Bool
  view : @ui_reactive.Signal[WeatherView]
  use_fahrenheit : @ui_reactive.Signal[Bool]
  effect_quality : @ui_reactive.Signal[@ui_protocol.EffectQuality]
  animate_backdrop : @ui_reactive.Signal[Bool]
  radar_playing : @ui_reactive.Signal[Bool]
  radar_intensity_override : @ui_reactive.Signal[Float]
  city_menu_open : @ui_reactive.Signal[Bool]
  preview_popover_open : @ui_reactive.Signal[Bool]
  cities : Array[CityWeather]
  textures : WeatherTextures
}

///|
/// Construct a new `WeatherState` with optional CLI / test overrides and GPU texture bundle.
pub fn WeatherState::new(
  initial_city~ : Int32 = 0,
  initial_condition? : WeatherCondition,
  initial_phase? : DayPhase,
  initial_view~ : WeatherView = WeatherView::Now,
  use_fahrenheit~ : Bool = false,
  effect_quality~ : @ui_protocol.EffectQuality = @ui_protocol.EffectQuality::Full,
  animate_backdrop~ : Bool = true,
  textures~ : WeatherTextures = WeatherTextures::empty(),
) -> WeatherState {
  let cities = sample_cities()
  let clamped = if initial_city < 0 {
    0
  } else if initial_city >= cities.length() {
    cities.length() - 1
  } else {
    initial_city
  }
  let city = cities[clamped]
  let cond = match initial_condition {
    Some(c) => c
    None => city.condition
  }
  let ph = match initial_phase {
    Some(p) => p
    None => city.phase
  }
  let initial_blended = BlendedAtmosphere::from_weather(cond, ph)
  {
    city_index: @ui_reactive.use_signal(clamped),
    condition: @ui_reactive.use_signal(cond),
    phase: @ui_reactive.use_signal(ph),
    blended: @ui_reactive.use_signal(initial_blended),
    transition_active: false,
    view: @ui_reactive.use_signal(initial_view),
    use_fahrenheit: @ui_reactive.use_signal(use_fahrenheit),
    effect_quality: @ui_reactive.use_signal(effect_quality),
    animate_backdrop: @ui_reactive.use_signal(animate_backdrop),
    radar_playing: @ui_reactive.use_signal(true),
    radar_intensity_override: @ui_reactive.use_signal((-1.0 : Float)),
    city_menu_open: @ui_reactive.use_signal(false),
    preview_popover_open: @ui_reactive.use_signal(false),
    cities,
    textures,
  }
}

///|
/// Return whether the blended atmosphere currently differs from the target condition/phase.
pub fn WeatherState::needs_transition(self : WeatherState) -> Bool {
  self.transition_active ||
  self.blended.peek() !=
  BlendedAtmosphere::from_weather(self.condition.peek(), self.phase.peek())
}

///|
/// Immediately snap the blended atmosphere to the current `(condition, phase)` target
/// (useful for deterministic `--capture-png` snapshots).
pub fn WeatherState::snap_transition(self : WeatherState) -> Unit {
  let target = BlendedAtmosphere::from_weather(
    self.condition.peek(),
    self.phase.peek(),
  )
  self.blended.set(target)
  self.transition_active = false
}

///|
/// Step the frame-rate-independent exponential weather transition (`alpha = 1 - exp(-dt_s * 2.4)`).
/// Returns `true` while transitioning, or `false` once snapped cleanly to target so idle CPU drops to 0%.
pub fn WeatherState::tick_transition(self : WeatherState, dt_s : Float) -> Bool {
  let target = BlendedAtmosphere::from_weather(
    self.condition.peek(),
    self.phase.peek(),
  )
  let cur = self.blended.peek()
  if cur == target {
    self.transition_active = false
    return false
  }
  if dt_s <= (0.0 : Float) {
    self.transition_active = true
    return true
  }
  if blended_max_delta(cur, target) < (0.002 : Float) {
    self.blended.set(target)
    self.transition_active = false
    return false
  }
  let decay = @math.exp(-dt_s.to_double() * 2.4)
  let alpha = clamp01_f(Float::from_double(1.0 - decay))
  let next : BlendedAtmosphere = {
    rain: lerp_f(cur.rain, target.rain, alpha),
    snow: lerp_f(cur.snow, target.snow, alpha),
    storm: lerp_f(cur.storm, target.storm, alpha),
    cloud: lerp_f(cur.cloud, target.cloud, alpha),
    daylight: lerp_f(cur.daylight, target.daylight, alpha),
    sun_y: lerp_f(cur.sun_y, target.sun_y, alpha),
    top_r: lerp_f(cur.top_r, target.top_r, alpha),
    top_g: lerp_f(cur.top_g, target.top_g, alpha),
    top_b: lerp_f(cur.top_b, target.top_b, alpha),
    horizon_r: lerp_f(cur.horizon_r, target.horizon_r, alpha),
    horizon_g: lerp_f(cur.horizon_g, target.horizon_g, alpha),
    horizon_b: lerp_f(cur.horizon_b, target.horizon_b, alpha),
    accent_r: lerp_f(cur.accent_r, target.accent_r, alpha),
    accent_g: lerp_f(cur.accent_g, target.accent_g, alpha),
    accent_b: lerp_f(cur.accent_b, target.accent_b, alpha),
    radar_intensity: lerp_f(cur.radar_intensity, target.radar_intensity, alpha),
  }
  if blended_max_delta(next, target) < (0.002 : Float) {
    self.blended.set(target)
    self.transition_active = false
    false
  } else {
    self.blended.set(next)
    self.transition_active = true
    true
  }
}

///|
/// Switch active city and synchronize condition + day phase to that city's current weather.
pub fn WeatherState::select_city(self : WeatherState, idx : Int32) -> Unit {
  if idx < 0 || idx >= self.cities.length() {
    return
  }
  let city = self.cities[idx]
  @ui_reactive.batch(fn() {
    self.city_index.set(idx)
    self.condition.set(city.condition)
    self.phase.set(city.phase)
    self.city_menu_open.set(false)
  })
  if self.blended.peek() !=
    BlendedAtmosphere::from_weather(city.condition, city.phase) {
    self.transition_active = true
  }
}

///|
/// Cycle to the next city in `self.cities`.
pub fn WeatherState::next_city(self : WeatherState) -> Unit {
  let next = (self.city_index.peek() + 1) % self.cities.length()
  self.select_city(next)
}

///|
/// Read the currently selected `CityWeather` reactively (call ONLY inside reactive closures).
pub fn WeatherState::current_city(self : WeatherState) -> CityWeather {
  let idx = self.city_index.get()
  if idx >= 0 && idx < self.cities.length() {
    self.cities[idx]
  } else {
    self.cities[0]
  }
}

///|
/// Read the currently selected `CityWeather` without tracking dependencies.
pub fn WeatherState::current_city_peek(self : WeatherState) -> CityWeather {
  let idx = self.city_index.peek()
  if idx >= 0 && idx < self.cities.length() {
    self.cities[idx]
  } else {
    self.cities[0]
  }
}

///|
fn scene_texture_binding(
  tex : WeatherTextures,
) -> (Array[@ui_shader.EffectTexture], Bool, Bool) {
  match (tex.sky_day, tex.land_day) {
    (Some(sd), Some(ld)) => {
      let night_pair = match (tex.sky_night, tex.land_night) {
        (Some(sn), Some(ln)) => Some((sn, ln))
        _ =>
          match (tex.sky_dusk, tex.land_dusk) {
            (Some(sk), Some(lk)) => Some((sk, lk))
            _ => None
          }
      }
      match night_pair {
        Some((sn, ln)) => ([sd, ld, sn, ln], true, true)
        None => ([sd, ld], true, false)
      }
    }
    _ => ([], false, false)
  }
}

///|
fn pane_texture_binding(
  tex : WeatherTextures,
) -> (Array[@ui_shader.EffectTexture], Bool) {
  match (tex.frost, tex.glass_normal) {
    (Some(f), Some(n)) => ([f, n], true)
    (Some(f), None) =>
      ([f, @ui_shader.EffectTexture::noise_tile(size=64, seed=4242U)], true)
    _ =>
      (
        [
          @ui_shader.EffectTexture::noise_tile(size=64, seed=1337U),
          @ui_shader.EffectTexture::noise_tile(size=64, seed=4242U),
        ],
        false,
      )
  }
}

///|
fn effective_radar_intensity(state : WeatherState) -> Float {
  let ov = state.radar_intensity_override.get()
  if ov >= (0.0 : Float) {
    ov
  } else {
    state.blended.get().radar_intensity
  }
}

///|
fn svg_nav_now() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.8\"><path d=\"M7 18h10a4 4 0 0 0 .5 -7.97a5.5 5.5 0 0 0 -10.6 -1.53A3.5 3.5 0 0 0 7 18Z\"/></g></svg>"
}

///|
fn svg_nav_calendar() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.8\"><rect x=\"3\" y=\"5\" width=\"18\" height=\"16\" rx=\"3\"/><line x1=\"8\" y1=\"3\" x2=\"8\" y2=\"7\"/><line x1=\"16\" y1=\"3\" x2=\"16\" y2=\"7\"/><line x1=\"3\" y1=\"10\" x2=\"21\" y2=\"10\"/></g></svg>"
}

///|
fn svg_nav_map() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.8\"><polygon points=\"3 6 9 3 15 6 21 3 21 18 15 21 9 18 3 21 3 6\"/><line x1=\"9\" y1=\"3\" x2=\"9\" y2=\"18\"/><line x1=\"15\" y1=\"6\" x2=\"15\" y2=\"21\"/></g></svg>"
}

///|
fn svg_nav_charts() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.8\"><path d=\"M4 19h16\"/><path d=\"M4 5v14\"/><path d=\"M7 15l4 -4l3 2l5 -6\"/></g></svg>"
}

///|
fn svg_nav_settings() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.8\"><circle cx=\"12\" cy=\"12\" r=\"3\"/><path d=\"M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1 -2.83 2.83l-.06-.06a1.65 1.65 0 0 0 -1.82-.33a1.65 1.65 0 0 0 -1 1.51V21a2 2 0 1 1 -4 0v-.09a1.65 1.65 0 0 0 -1 -1.51a1.65 1.65 0 0 0 -1.82.33l-.06.06a2 2 0 1 1 -2.83 -2.83l.06-.06a1.65 1.65 0 0 0 .33 -1.82a1.65 1.65 0 0 0 -1.51 -1H3a2 2 0 1 1 0 -4h.09a1.65 1.65 0 0 0 1.51 -1a1.65 1.65 0 0 0 -.33 -1.82l-.06-.06a2 2 0 1 1 2.83 -2.83l.06.06a1.65 1.65 0 0 0 1.82.33h.01a1.65 1.65 0 0 0 1 -1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51a1.65 1.65 0 0 0 1.82 -.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0 -.33 1.82v.01a1.65 1.65 0 0 0 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0 -1.51 1Z\"/></g></svg>"
}

///|
fn svg_pin() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.9\"><path d=\"M12 21s-6 -5.4 -6 -10.5a6 6 0 1 1 12 0c0 5.1 -6 10.5 -6 10.5Z\"/><circle cx=\"12\" cy=\"10.5\" r=\"2.2\"/></g></svg>"
}

///|
fn svg_chevron_down() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"2\"><polyline points=\"6 9 12 15 18 9\"/></g></svg>"
}

///|
fn svg_search() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.9\"><circle cx=\"11\" cy=\"11\" r=\"7\"/><line x1=\"20\" y1=\"20\" x2=\"16.65\" y2=\"16.65\"/></g></svg>"
}

///|
fn svg_wind() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.8\"><path d=\"M3 8h11a2.5 2.5 0 1 0 -2.5 -2.5\"/><path d=\"M3 12h15a2.5 2.5 0 1 1 -2.5 2.5\"/><path d=\"M3 16h7a2 2 0 1 1 -2 2\"/></g></svg>"
}

///|
fn svg_drop() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.8\"><path d=\"M12 3.5C12 3.5 6 10.2 6 14.5a6 6 0 0 0 12 0C18 10.2 12 3.5 12 3.5Z\"/></g></svg>"
}

///|
fn svg_gauge() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.8\"><path d=\"M4.5 16.5a8 8 0 1 1 15 0\"/><line x1=\"12\" y1=\"14\" x2=\"16\" y2=\"10\"/><circle cx=\"12\" cy=\"14.5\" r=\"1.3\" fill=\"currentColor\"/></g></svg>"
}

///|
fn svg_eye() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.8\"><path d=\"M2.5 12s3.5 -6 9.5 -6s9.5 6 9.5 6s-3.5 6 -9.5 6s-9.5 -6 -9.5 -6Z\"/><circle cx=\"12\" cy=\"12\" r=\"2.6\"/></g></svg>"
}

///|
fn svg_sun_small() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.8\"><circle cx=\"12\" cy=\"12\" r=\"4\"/><line x1=\"12\" y1=\"3\" x2=\"12\" y2=\"5\"/><line x1=\"12\" y1=\"19\" x2=\"12\" y2=\"21\"/><line x1=\"3\" y1=\"12\" x2=\"5\" y2=\"12\"/><line x1=\"19\" y1=\"12\" x2=\"21\" y2=\"12\"/><line x1=\"5.6\" y1=\"5.6\" x2=\"7.1\" y2=\"7.1\"/><line x1=\"16.9\" y1=\"16.9\" x2=\"18.4\" y2=\"18.4\"/><line x1=\"18.4\" y1=\"5.6\" x2=\"16.9\" y2=\"7.1\"/><line x1=\"7.1\" y1=\"16.9\" x2=\"5.6\" y2=\"18.4\"/></g></svg>"
}

///|
fn svg_expand() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.9\"><polyline points=\"15 4 20 4 20 9\"/><polyline points=\"9 20 4 20 4 15\"/><line x1=\"20\" y1=\"4\" x2=\"14\" y2=\"10\"/><line x1=\"4\" y1=\"20\" x2=\"10\" y2=\"14\"/></g></svg>"
}

///|
fn svg_play() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><polygon points=\"8 5.5 19 12 8 18.5\" fill=\"currentColor\"/></svg>"
}

///|
fn svg_pause() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><rect x=\"6.5\" y=\"5.5\" width=\"3.6\" height=\"13\" rx=\"1\" fill=\"currentColor\"/><rect x=\"13.9\" y=\"5.5\" width=\"3.6\" height=\"13\" rx=\"1\" fill=\"currentColor\"/></svg>"
}

///|
/// Draw Skathi-style soft fluffy multi-circle cloud into a `VectorCanvas` (normalized to 64x64).
fn draw_fluffy_cloud(
  cv : @ui_svg.VectorCanvas,
  s : Double,
  ox : Double,
  oy : Double,
  dark : Bool,
) -> Unit {
  let grad = if dark {
    @ui_svg.VectorPaint::LinearGradient(
      x0=0.0,
      y0=(18.0 + oy) * s,
      x1=0.0,
      y1=(50.0 + oy) * s,
      stops=[
        { offset: 0.0, color: @ui_protocol.Color::hex(0xCFC9E8U), },
        { offset: 0.55, color: @ui_protocol.Color::hex(0x968EC0U), },
        { offset: 1.0, color: @ui_protocol.Color::hex(0x635B8DU), },
      ],
    )
  } else {
    @ui_svg.VectorPaint::LinearGradient(
      x0=0.0,
      y0=(18.0 + oy) * s,
      x1=0.0,
      y1=(50.0 + oy) * s,
      stops=[
        { offset: 0.0, color: @ui_protocol.Color::hex(0xFFFFFFU), },
        { offset: 0.58, color: @ui_protocol.Color::hex(0xF2EFFEU), },
        { offset: 1.0, color: @ui_protocol.Color::hex(0xC2B9EBU), },
      ],
    )
  }
  // Soft drop shadow
  let sh = @ui_svg.VectorPaint::Solid(
    @ui_protocol.Color::rgba(36, 22, 82, 0.24),
  )
  cv.fill_rounded_rect(
    (11.0 + ox) * s,
    (36.0 + oy) * s,
    41.0 * s,
    14.0 * s,
    7.0 * s,
    sh,
  )
  // Fluffy lobes + base pill
  cv.fill_circle((23.0 + ox) * s, (37.0 + oy) * s, 11.5 * s, grad)
  cv.fill_circle((34.5 + ox) * s, (29.5 + oy) * s, 13.5 * s, grad)
  cv.fill_circle((45.5 + ox) * s, (37.5 + oy) * s, 10.5 * s, grad)
  cv.fill_rounded_rect(
    (13.5 + ox) * s,
    (33.5 + oy) * s,
    38.0 * s,
    14.5 * s,
    7.2 * s,
    grad,
  )
}

///|
/// Draw crisp glossy colorful weather icon matching `WeatherIcon.vue` in `weather1.png` & `weather2.png`.
fn reactive_weather_icon(
  size : Float,
  read_cond : () -> (WeatherCondition, Bool),
  test_id? : String,
) -> @ui_dsl.Node {
  @ui_svg.canvas(width=size, height=size, animate=false, test_id?, fn(cv, _t) {
    let (cond, is_night) = read_cond()
    let s = size.to_double() / 64.0

    let sun_orb = fn(cx : Double, cy : Double, r : Double) {
      let halo = @ui_svg.VectorPaint::RadialGradient(
        cx=cx * s,
        cy=cy * s,
        r=r * 1.75 * s,
        stops=[
          {
            offset: 0.35,
            color: @ui_protocol.Color::rgba(255, 204, 102, 0.56),
          },
          { offset: 1.0, color: @ui_protocol.Color::rgba(255, 179, 92, 0.0), },
        ],
      )
      cv.fill_circle(cx * s, cy * s, r * 1.75 * s, halo)
      let orb = @ui_svg.VectorPaint::RadialGradient(
        cx=(cx - r * 0.25) * s,
        cy=(cy - r * 0.25) * s,
        r=r * 1.35 * s,
        stops=[
          { offset: 0.0, color: @ui_protocol.Color::hex(0xFFF8D6U), },
          { offset: 0.45, color: @ui_protocol.Color::hex(0xFFD65EU), },
          { offset: 1.0, color: @ui_protocol.Color::hex(0xFF9A3CU), },
        ],
      )
      cv.fill_circle(cx * s, cy * s, r * s, orb)
    }

    let drop_paint = @ui_svg.VectorPaint::LinearGradient(
      x0=0.0,
      y0=46.0 * s,
      x1=0.0,
      y1=60.0 * s,
      stops=[
        { offset: 0.0, color: @ui_protocol.Color::hex(0xC4E4FFU), },
        { offset: 1.0, color: @ui_protocol.Color::hex(0x5F86FFU), },
      ],
    )
    let draw_drop = fn(x : Double, y : Double) {
      let pb = @ui_svg.PathBuilder::new()
      pb.move_to(x * s, y * s)
      pb.line_to((x - 2.9) * s, (y + 5.2) * s)
      pb.line_to((x + 2.9) * s, (y + 5.2) * s)
      pb.close()
      cv.fill_path(pb.build(), drop_paint)
      cv.fill_circle(x * s, (y + 5.4) * s, 2.9 * s, drop_paint)
    }

    match cond {
      Clear =>
        if is_night {
          let moon_p = @ui_svg.VectorPaint::RadialGradient(
            cx=27.0 * s,
            cy=26.0 * s,
            r=22.0 * s,
            stops=[
              { offset: 0.0, color: @ui_protocol.Color::hex(0xFFFBE8U), },
              { offset: 0.6, color: @ui_protocol.Color::hex(0xFFE9A8U), },
              { offset: 1.0, color: @ui_protocol.Color::hex(0xE9B860U), },
            ],
          )
          cv.fill_circle(31.0 * s, 32.0 * s, 14.5 * s, moon_p)
          cv.fill_circle(
            38.5 * s,
            25.5 * s,
            11.0 * s,
            @ui_svg.VectorPaint::Solid(
              @ui_protocol.Color::rgba(28, 22, 64, 0.85),
            ),
          )
          cv.fill_circle(
            48.0 * s,
            18.0 * s,
            1.8 * s,
            @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0xFFF6D8U)),
          )
        } else {
          sun_orb(32.0, 32.0, 14.5)
        }
      Cloudy => {
        if !is_night {
          sun_orb(42.0, 23.0, 11.0)
        }
        draw_fluffy_cloud(cv, s, -2.5, 2.0, false)
      }
      Rain => {
        draw_fluffy_cloud(cv, s, 0.0, -5.0, false)
        draw_drop(22.5, 47.0)
        draw_drop(32.5, 50.0)
        draw_drop(42.5, 47.0)
      }
      Snow => {
        draw_fluffy_cloud(cv, s, 0.0, -5.0, false)
        let w1 = @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0xFFFFFFU))
        let w2 = @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0xE4E0FFU))
        cv.fill_circle(22.5 * s, 51.0 * s, 2.8 * s, w1)
        cv.fill_circle(32.5 * s, 56.5 * s, 2.8 * s, w1)
        cv.fill_circle(42.5 * s, 51.0 * s, 2.8 * s, w1)
        cv.fill_circle(27.5 * s, 60.0 * s, 1.8 * s, w2)
        cv.fill_circle(38.5 * s, 60.0 * s, 1.8 * s, w2)
      }
      Storm => {
        // Back puff + dark front storm cloud + blue drops + golden lightning bolt
        let back_g = @ui_svg.VectorPaint::LinearGradient(
          x0=0.0,
          y0=10.0 * s,
          x1=0.0,
          y1=38.0 * s,
          stops=[
            { offset: 0.0, color: @ui_protocol.Color::hex(0xDDD8F2U), },
            { offset: 1.0, color: @ui_protocol.Color::hex(0x8D85B8U), },
          ],
        )
        cv.fill_circle(42.0 * s, 22.0 * s, 11.0 * s, back_g)
        draw_fluffy_cloud(cv, s, -1.0, -5.5, true)
        draw_drop(22.5, 47.0)
        draw_drop(42.5, 47.0)
        let bolt_p = @ui_svg.VectorPaint::LinearGradient(
          x0=32.0 * s,
          y0=36.0 * s,
          x1=32.0 * s,
          y1=61.0 * s,
          stops=[
            { offset: 0.0, color: @ui_protocol.Color::hex(0xFFF3A8U), },
            { offset: 1.0, color: @ui_protocol.Color::hex(0xFFA228U), },
          ],
        )
        let pb = @ui_svg.PathBuilder::new()
        pb.move_to(35.0 * s, 38.0 * s)
        pb.line_to(27.5 * s, 49.5 * s)
        pb.line_to(33.0 * s, 49.5 * s)
        pb.line_to(29.5 * s, 60.5 * s)
        pb.line_to(40.0 * s, 46.5 * s)
        pb.line_to(34.5 * s, 46.5 * s)
        pb.close()
        cv.fill_path(pb.build(), bolt_p)
      }
    }
    false
  })
}

///|
/// Real GPU frosted, raindrop-refracting & snow-capped glass container backed by
/// `weather_glass_pane_effect()` (`u_backdrop` + `u_raw_backdrop` + `frost.jpg` + `glass-normal.png`).
fn glass_card(
  state : WeatherState,
  panel_seed~ : Float = 0.0,
  radius_px~ : Float = 20.0,
  pad_v~ : Float = 14.0,
  pad_h~ : Float = 18.0,
  gap_px~ : Float = 8.0,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  height? : @ui_protocol.Size,
  flex_grow? : Float,
  tint_density~ : Float = 0.15,
  test_id? : String,
  children~ : Array[@ui_dsl.Node] = [],
) -> @ui_dsl.Node {
  let (pane_tex, has_pane_tex) = pane_texture_binding(state.textures)
  let outer_props : Array[@ui_dsl.StyleProp] = [
    @ui_dsl.width(width),
    @ui_dsl.radius(radius_px),
    @ui_dsl.clip_overflow(enabled=true),
    @ui_dsl.border(1.0, @ui_protocol.Color::rgba(255, 255, 255, 0.24)),
    @ui_dsl.shadow(
      @ui_protocol.BoxShadow::new(
        offset_y=16.0,
        blur=32.0,
        color=@ui_protocol.Color::rgba(14, 7, 36, 0.40),
      ),
    ),
  ]
  if height is Some(h) {
    outer_props.push(@ui_dsl.height(h))
  }
  if flex_grow is Some(fg) {
    outer_props.push(@ui_dsl.flex_grow(fg))
  }
  let inner_props : Array[@ui_dsl.StyleProp] = [
    @ui_dsl.w_fill(),
    @ui_dsl.pad_edge(
      @ui_protocol.Edge::symmetric(vertical=pad_v, horizontal=pad_h),
    ),
    @ui_dsl.gap(gap_px),
    @ui_dsl.z_index(2),
  ]
  if height is Some(_) || flex_grow is Some(_) {
    inner_props.push(@ui_dsl.flex_grow(1.0))
  }
  @ui_dsl.column(style=@ui_dsl.Style::of(outer_props), test_id?, children=[
    @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      top=0.0,
      right=0.0,
      bottom=0.0,
      left=0.0,
      z_index=0,
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      children=[
        @ui_shader.shader_box(
          effect=weather_glass_pane_effect(),
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Fill,
          radius=radius_px,
          render_scale=0.35,
          textures=pane_tex,
          params=fn(u) {
            let b = state.blended.get()
            let target = BlendedAtmosphere::from_weather(
              state.condition.get(),
              state.phase.get(),
            )
            let transitioning = b != target
            let anim = state.animate_backdrop.get()
            let live_v : Float = if transitioning ||
              (
                anim &&
                (
                  b.rain > (0.01 : Float) ||
                  b.snow > (0.01 : Float) ||
                  b.storm > (0.01 : Float)
                )
              ) {
              1.0
            } else {
              0.0
            }
            u.set_float(0, b.rain)
            u.set_float(1, b.snow)
            u.set_float(2, b.storm)
            u.set_float(3, b.daylight)
            u.set_float(4, live_v)
            u.set_float(5, panel_seed)
            u.set_float(6, tint_density)
            u.set_float(7, if has_pane_tex { 1.0 } else { 0.0 })
          },
        ),
      ],
    ),
    @ui_dsl.column(style=@ui_dsl.Style::of(inner_props), children~),
  ])
}

///|
fn glass_pill_button(
  label : String,
  is_active : () -> Bool,
  on_press : () -> Unit,
  test_id? : String,
  no_drag~ : Bool = false,
) -> @ui_dsl.Node {
  let props : Array[@ui_dsl.StyleProp] = [
    @ui_dsl.pad_xy(10.0, 5.0),
    @ui_dsl.radius(999.0),
    @ui_dsl.align(@ui_protocol.Align::Center),
    @ui_dsl.justify(@ui_protocol.Justify::Center),
    @ui_dsl.bg_dyn(fn() {
      if is_active() {
        @ui_protocol.Color::rgba(255, 255, 255, 0.26)
      } else {
        @ui_protocol.Color::rgba(255, 255, 255, 0.10)
      }
    }),
    @ui_dsl.border_dyn(fn() {
      if is_active() {
        ((1.0 : Float), @ui_protocol.Color::rgba(255, 255, 255, 0.44))
      } else {
        ((1.0 : Float), @ui_protocol.Color::rgba(255, 255, 255, 0.16))
      }
    }),
  ]
  if no_drag {
    props.push(@ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag))
  }
  let pill = @ui_dsl.row(style=@ui_dsl.Style::of(props), test_id?, children=[
    @ui_dsl.text(
      label,
      size=11.0,
      weight=@ui_protocol.FontWeight::Medium,
      color=@ui_protocol.Color::hex(0xF8FAFCU),
    ),
  ])
  @ui_base.headless_button(pill, label, on_press~)
}

///|
fn round_icon_button(
  icon_svg : String,
  label : String,
  is_active : () -> Bool,
  on_press : () -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let btn = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(36.0),
      @ui_dsl.h(36.0),
      @ui_dsl.radius(18.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.window_region(@ui_protocol.WindowRegion::NoDrag),
      @ui_dsl.bg_dyn(fn() {
        if is_active() {
          @ui_protocol.Color::rgba(255, 255, 255, 0.28)
        } else {
          @ui_protocol.Color::rgba(255, 255, 255, 0.12)
        }
      }),
      @ui_dsl.border(1.0, @ui_protocol.Color::rgba(255, 255, 255, 0.22)),
    ]),
    test_id?,
    children=[
      @ui_svg.svg_icon(
        icon_svg,
        size=16.0,
        color=@ui_protocol.Color::rgba(255, 255, 255, 0.92),
        follow_theme=false,
        label~,
      ),
    ],
  )
  @ui_base.headless_button(btn, label, on_press~)
}

///|
/// Transparent frameless top bar matching `weather1.png` & `weather2.png`: invisible drag strip,
/// subtle compact condition chips, circular Search & Sliders buttons, and crisp Win11 caption controls.
fn build_top_bar(state : WeatherState, frameless : Bool) -> @ui_dsl.Node {
  let quick_conds : Array[(WeatherCondition, String, String)] = [
    (Snow, "Snow", "cond-btn-snow"),
    (Storm, "Storm", "cond-btn-storm"),
    (Rain, "Rain", "cond-btn-rain"),
    (Clear, "Clear", "cond-btn-clear"),
  ]
  let cond_pills : Array[@ui_dsl.Node] = []
  for item in quick_conds {
    let (cond, lbl, tid) = item
    cond_pills.push(
      glass_pill_button(
        lbl,
        fn() { state.condition.get() == cond },
        fn() { state.condition.set(cond) },
        test_id=tid,
        no_drag=true,
      ),
    )
  }

  let search_btn = round_icon_button(
    svg_search(),
    "Select City",
    fn() { state.city_menu_open.get() },
    fn() {
      let next = !state.city_menu_open.peek()
      @ui_reactive.batch(fn() {
        state.city_menu_open.set(next)
        if next {
          state.preview_popover_open.set(false)
        }
      })
    },
    test_id="topbar-search-btn",
  )

  let sliders_btn = round_icon_button(
    @ui_svg.icon_iconify_sliders(),
    "Preview Atmosphere",
    fn() { state.preview_popover_open.get() },
    fn() {
      let next = !state.preview_popover_open.peek()
      @ui_reactive.batch(fn() {
        state.preview_popover_open.set(next)
        if next {
          state.city_menu_open.set(false)
        }
      })
    },
    test_id="topbar-sliders-btn",
  )

  let right_tools : Array[@ui_dsl.Node] = [
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.gap(6.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.pad_edge(@ui_protocol.Edge::only(top=10.0, right=6.0)),
      ]),
      children=cond_pills,
    ),
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.gap(10.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.pad_edge(@ui_protocol.Edge::only(top=10.0, right=14.0)),
      ]),
      children=[search_btn, sliders_btn],
    ),
  ]
  if frameless {
    right_tools.push(
      @ui_svg.win11_window_controls(
        color=@ui_protocol.Color::rgba(255, 255, 255, 0.84),
        width=44.0,
        height=34.0,
        test_id_prefix="weather-win",
      ),
    )
  }

  let right_bar = @ui_dsl.row(
    align=@ui_protocol.Align::Start,
    children=right_tools,
  )

  let spacer = @ui_dsl.row(flex_grow=1.0, height=@ui_protocol.Size::Px(52.0))

  if frameless {
    @ui_dsl.window_drag_region(
      height=54.0,
      padding=@ui_protocol.Edge::only(left=16.0, right=0.0),
      align=@ui_protocol.Align::Start,
      justify=@ui_protocol.Justify::SpaceBetween,
      test_id="weather-topbar",
      children=[spacer, right_bar],
    )
  } else {
    @ui_dsl.row(
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Px(54.0),
      padding=@ui_protocol.Edge::only(left=16.0, right=12.0),
      align=@ui_protocol.Align::Start,
      justify=@ui_protocol.Justify::SpaceBetween,
      test_id="weather-topbar",
      children=[spacer, right_bar],
    )
  }
}

///|
/// Floating frosted popover for picking cities (`topbar-search-btn` or clicking the hero city name).
fn build_city_popover(state : WeatherState) -> @ui_dsl.Node {
  let rows : Array[@ui_dsl.Node] = []
  for i in 0..<state.cities.length() {
    let idx = i
    let city = state.cities[idx]
    let item = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.pad_xy(12.0, 9.0),
        @ui_dsl.radius(12.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        @ui_dsl.bg_dyn(fn() {
          if state.city_index.get() == idx {
            @ui_protocol.Color::rgba(255, 255, 255, 0.22)
          } else {
            @ui_protocol.Color::rgba(255, 255, 255, 0.04)
          }
        }),
      ]),
      test_id="city-btn-\{idx}",
      children=[
        @ui_dsl.column(gap=2.0, children=[
          @ui_dsl.text(
            "\{city.name}, \{city.country}",
            size=14.0,
            weight=@ui_protocol.FontWeight::Medium,
            color=@ui_protocol.Color::hex(0xFFFFFFU),
          ),
          @ui_dsl.text(
            city.region,
            size=11.0,
            color=@ui_protocol.Color::rgba(255, 255, 255, 0.65),
          ),
        ]),
        @ui_dsl.text_dyn(
          fn() { format_temp(city.temp_c, state.use_fahrenheit.get()) },
          size=15.0,
          weight=@ui_protocol.FontWeight::SemiBold,
          color=@ui_protocol.Color::hex(0xFFFFFFU),
        ),
      ],
    )
    rows.push(
      @ui_base.headless_button(item, city.name, on_press=fn() {
        state.select_city(idx)
      }),
    )
  }

  @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Absolute,
    top=60.0,
    right=148.0,
    z_index=40,
    width=@ui_protocol.Size::Px(264.0),
    children=[
      glass_card(
        state,
        panel_seed=701.0,
        radius_px=18.0,
        pad_v=10.0,
        pad_h=10.0,
        gap_px=4.0,
        tint_density=0.38,
        test_id="city-popover",
        children=rows,
      ),
    ],
  )
}

///|
/// Floating frosted popover for previewing any condition + time-of-day phase (`topbar-sliders-btn`).
fn build_preview_popover(state : WeatherState) -> @ui_dsl.Node {
  let cond_specs : Array[(WeatherCondition, String, String)] = [
    (Clear, "Clear", "pop-cond-clear"),
    (Cloudy, "Cloudy", "cond-btn-cloudy"),
    (Rain, "Rain", "pop-cond-rain"),
    (Snow, "Snow", "pop-cond-snow"),
    (Storm, "Storm", "pop-cond-storm"),
  ]
  let cond_row : Array[@ui_dsl.Node] = []
  for item in cond_specs {
    let (c, lbl, tid) = item
    cond_row.push(
      glass_pill_button(
        lbl,
        fn() { state.condition.get() == c },
        fn() { state.condition.set(c) },
        test_id=tid,
      ),
    )
  }
  let phase_specs : Array[(DayPhase, String, String)] = [
    (Dawn, "Dawn", "pop-phase-dawn"),
    (Day, "Day", "pop-phase-day"),
    (Dusk, "Dusk", "pop-phase-dusk"),
    (Night, "Night", "pop-phase-night"),
  ]
  let phase_row : Array[@ui_dsl.Node] = []
  for item in phase_specs {
    let (p, lbl, tid) = item
    phase_row.push(
      glass_pill_button(
        lbl,
        fn() { state.phase.get() == p },
        fn() { state.phase.set(p) },
        test_id=tid,
      ),
    )
  }

  let phase_cycle = glass_pill_button(
    "Cycle Phase",
    fn() { false },
    fn() { state.phase.set(phase_next(state.phase.peek())) },
    test_id="phase-cycle-btn",
  )

  @ui_dsl.overlay(
    position=@ui_protocol.PositionMode::Absolute,
    top=60.0,
    right=98.0,
    z_index=40,
    width=@ui_protocol.Size::Px(296.0),
    children=[
      glass_card(
        state,
        panel_seed=809.0,
        radius_px=18.0,
        pad_v=14.0,
        pad_h=16.0,
        gap_px=10.0,
        tint_density=0.40,
        test_id="preview-popover",
        children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            align=@ui_protocol.Align::Center,
            justify=@ui_protocol.Justify::SpaceBetween,
            children=[
              @ui_dsl.text(
                "Atmosphere Preview",
                size=14.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                color=@ui_protocol.Color::hex(0xFFFFFFU),
              ),
              phase_cycle,
            ],
          ),
          @ui_dsl.text(
            "Condition",
            size=11.0,
            color=@ui_protocol.Color::rgba(255, 255, 255, 0.70),
          ),
          @ui_dsl.row(
            gap=6.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            children=cond_row,
          ),
          @ui_dsl.text(
            "Time of Day",
            size=11.0,
            color=@ui_protocol.Color::rgba(255, 255, 255, 0.70),
          ),
          @ui_dsl.row(gap=6.0, children=phase_row),
        ],
      ),
    ],
  )
}

///|
/// Floating minimal left icon-only rail matching `weather1.png` & `weather2.png`
/// (NO heavy full-height box border — icons float over the alpine sky with a subtle active squircle).
fn build_left_rail(state : WeatherState) -> @ui_dsl.Node {
  let items : Array[(WeatherView, String, String, String)] = [
    (Now, "Now", svg_nav_now(), "nav-now"),
    (Calendar, "Calendar", svg_nav_calendar(), "nav-calendar"),
    (Radar, "Rain Map", svg_nav_map(), "nav-radar"),
    (Charts, "Charts", svg_nav_charts(), "nav-charts"),
    (Settings, "Settings", svg_nav_settings(), "nav-settings"),
  ]
  let buttons : Array[@ui_dsl.Node] = []
  for item in items {
    let (v, label, icon_svg, tid) = item
    let btn_box = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(46.0),
        @ui_dsl.h(46.0),
        @ui_dsl.radius(15.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.bg_dyn(fn() {
          if state.view.get() == v {
            @ui_protocol.Color::rgba(255, 255, 255, 0.22)
          } else {
            @ui_protocol.Color::rgba(255, 255, 255, 0.0)
          }
        }),
        @ui_dsl.border_dyn(fn() {
          if state.view.get() == v {
            ((1.0 : Float), @ui_protocol.Color::rgba(255, 255, 255, 0.30))
          } else {
            ((0.0 : Float), @ui_protocol.Color::rgba(255, 255, 255, 0.0))
          }
        }),
      ]),
      test_id=tid,
      children=[
        @ui_svg.svg_icon(
          icon_svg,
          size=20.0,
          color=@ui_protocol.Color::rgba(255, 255, 255, 0.90),
          follow_theme=false,
          label~,
        ),
      ],
    )
    buttons.push(
      @ui_base.headless_button(btn_box, label, on_press=fn() {
        state.view.set(v)
      }),
    )
  }

  let unit_chip = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(38.0),
      @ui_dsl.h(28.0),
      @ui_dsl.radius(10.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.10)),
      @ui_dsl.border(1.0, @ui_protocol.Color::rgba(255, 255, 255, 0.18)),
    ]),
    test_id="rail-unit-btn",
    children=[
      @ui_dsl.text_dyn(
        fn() { if state.use_fahrenheit.get() { "°F" } else { "°C" } },
        size=11.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color=@ui_protocol.Color::rgba(255, 255, 255, 0.90),
      ),
    ],
  )

  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(66.0),
      @ui_dsl.h_fill(),
      @ui_dsl.pad_edge(@ui_protocol.Edge::only(top=74.0, bottom=22.0)),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
    ]),
    test_id="weather-rail",
    children=[
      @ui_dsl.column(
        gap=12.0,
        align=@ui_protocol.Align::Center,
        children=buttons,
      ),
      @ui_base.headless_button(unit_chip, "Toggle Temperature Unit", on_press=fn() {
        state.use_fahrenheit.set(!state.use_fahrenheit.peek())
      }),
    ],
  )
}

///|
/// Clean minimalist hero floating directly over the alpine peaks (`weather1.png` / `weather2.png`).
fn build_hero_section(state : WeatherState) -> @ui_dsl.Node {
  let place_btn = @ui_base.headless_button(
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.gap(8.0),
        @ui_dsl.pad_xy(6.0, 4.0),
        @ui_dsl.radius(12.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      test_id="hero-city-btn",
      children=[
        @ui_svg.svg_icon(
          svg_pin(),
          size=19.0,
          color=@ui_protocol.Color::rgba(255, 255, 255, 0.92),
          follow_theme=false,
        ),
        @ui_dsl.text_dyn(
          fn() {
            let c = state.current_city()
            "\{c.name}, \{c.country}"
          },
          size=21.0,
          weight=@ui_protocol.FontWeight::Medium,
          color=@ui_protocol.Color::hex(0xFFFFFFU),
          test_id="hero-city",
        ),
        @ui_svg.svg_icon(
          svg_chevron_down(),
          size=16.0,
          color=@ui_protocol.Color::rgba(255, 255, 255, 0.78),
          follow_theme=false,
        ),
      ],
    ),
    "Cycle City",
    on_press=fn() { state.next_city() },
  )

  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad_edge(
        @ui_protocol.Edge::only(top=14.0, right=8.0, bottom=10.0, left=14.0),
      ),
      @ui_dsl.gap(6.0),
    ]),
    test_id="hero-section",
    children=[
      place_btn,
      @ui_dsl.row(
        align=@ui_protocol.Align::Center,
        gap=12.0,
        padding=@ui_protocol.Edge::only(top=10.0),
        children=[
          @ui_dsl.text_dyn(
            fn() {
              format_temp(
                state.current_city().temp_c,
                state.use_fahrenheit.get(),
              )
            },
            size=68.0,
            weight=@ui_protocol.FontWeight::Regular,
            color=@ui_protocol.Color::hex(0xFFFFFFU),
            test_id="hero-temp",
          ),
          reactive_weather_icon(
            68.0,
            fn() {
              (state.condition.get(), state.phase.get() == DayPhase::Night)
            },
            test_id="hero-icon",
          ),
        ],
      ),
      @ui_dsl.text_dyn(
        fn() { condition_label(state.condition.get()) },
        size=26.0,
        weight=@ui_protocol.FontWeight::Regular,
        color=@ui_protocol.Color::hex(0xFFFFFFU),
        test_id="hero-condition",
      ),
      @ui_dsl.text_dyn(
        fn() {
          let c = state.current_city()
          let u = state.use_fahrenheit.get()
          "Feels like \{format_temp(c.feels_like_c, u)}  ·  H \{format_temp(c.high_c, u)}   L \{format_temp(c.low_c, u)}"
        },
        size=14.0,
        weight=@ui_protocol.FontWeight::Regular,
        color=@ui_protocol.Color::rgba(255, 255, 255, 0.84),
        test_id="hero-meta",
      ),
    ],
  )
}

///|
/// Frosted/raindrop glass 8-hour strip matching `weather1.png` & `weather2.png`.
fn build_hourly_card(state : WeatherState) -> @ui_dsl.Node {
  let slots : Array[@ui_dsl.Node] = []
  for i in 0..<8 {
    let idx = i
    let is_now = idx == 0
    let slot_props : Array[@ui_dsl.StyleProp] = [
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.pad_xy(4.0, 9.0),
      @ui_dsl.radius(15.0),
      @ui_dsl.gap(6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
    ]
    if is_now {
      slot_props.push(@ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.18)))
      slot_props.push(
        @ui_dsl.border(1.0, @ui_protocol.Color::rgba(255, 255, 255, 0.24)),
      )
    }
    slots.push(
      @ui_dsl.column(
        style=@ui_dsl.Style::of(slot_props),
        test_id="hourly-slot-\{idx}",
        children=[
          @ui_dsl.text_dyn(
            fn() {
              let h = state.current_city().hourly
              if idx < h.length() {
                h[idx].label
              } else {
                ""
              }
            },
            size=12.0,
            weight=if is_now {
              @ui_protocol.FontWeight::SemiBold
            } else {
              @ui_protocol.FontWeight::Regular
            },
            color=if is_now {
              @ui_protocol.Color::hex(0xFFFFFFU)
            } else {
              @ui_protocol.Color::rgba(255, 255, 255, 0.82)
            },
          ),
          reactive_weather_icon(32.0, fn() {
            if is_now {
              (state.condition.get(), state.phase.get() == DayPhase::Night)
            } else {
              let h = state.current_city().hourly
              if idx < h.length() {
                (h[idx].condition, !h[idx].is_day)
              } else {
                (WeatherCondition::Clear, false)
              }
            }
          }),
          @ui_dsl.text_dyn(
            fn() {
              let h = state.current_city().hourly
              if idx < h.length() {
                format_temp(h[idx].temp_c, state.use_fahrenheit.get())
              } else {
                "--"
              }
            },
            size=16.0,
            weight=@ui_protocol.FontWeight::Medium,
            color=@ui_protocol.Color::hex(0xFFFFFFU),
          ),
        ],
      ),
    )
  }

  glass_card(
    state,
    panel_seed=0.0,
    radius_px=22.0,
    pad_v=11.0,
    pad_h=12.0,
    gap_px=0.0,
    test_id="hourly-card",
    children=[
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        align=@ui_protocol.Align::Center,
        children=slots,
      ),
    ],
  )
}

///|
/// Clean minimalist 5-day forecast glass card matching `weather1.png` & `weather2.png`
/// (NO clunky color bars — clean Day, colorful icon, condition text, high, muted low).
fn build_daily_card(state : WeatherState) -> @ui_dsl.Node {
  let rows : Array[@ui_dsl.Node] = []
  for i in 0..<5 {
    let idx = i
    if idx > 0 {
      rows.push(
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.h(1.0),
            @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.12)),
          ]),
        ),
      )
    }
    rows.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(46.0),
          @ui_dsl.gap(16.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
        ]),
        test_id="daily-row-\{idx}",
        children=[
          @ui_dsl.row(width=@ui_protocol.Size::Px(112.0), children=[
            @ui_dsl.text_dyn(
              fn() {
                let d = state.current_city().daily
                if idx < d.length() {
                  d[idx].day
                } else {
                  ""
                }
              },
              size=15.0,
              weight=@ui_protocol.FontWeight::Regular,
              color=@ui_protocol.Color::hex(0xFFFFFFU),
            ),
          ]),
          reactive_weather_icon(28.0, fn() {
            let d = state.current_city().daily
            if idx < d.length() {
              (d[idx].condition, false)
            } else {
              (WeatherCondition::Clear, false)
            }
          }),
          @ui_dsl.row(
            flex_grow=1.0,
            padding=@ui_protocol.Edge::only(left=6.0),
            children=[
              @ui_dsl.text_dyn(
                fn() {
                  let d = state.current_city().daily
                  if idx < d.length() {
                    condition_label(d[idx].condition)
                  } else {
                    ""
                  }
                },
                size=14.0,
                color=@ui_protocol.Color::rgba(255, 255, 255, 0.84),
              ),
            ],
          ),
          @ui_dsl.row(
            width=@ui_protocol.Size::Px(44.0),
            justify=@ui_protocol.Justify::End,
            children=[
              @ui_dsl.text_dyn(
                fn() {
                  let d = state.current_city().daily
                  if idx < d.length() {
                    format_temp(d[idx].high_c, state.use_fahrenheit.get())
                  } else {
                    ""
                  }
                },
                size=16.0,
                weight=@ui_protocol.FontWeight::Regular,
                color=@ui_protocol.Color::hex(0xFFFFFFU),
              ),
            ],
          ),
          @ui_dsl.row(
            width=@ui_protocol.Size::Px(40.0),
            justify=@ui_protocol.Justify::End,
            children=[
              @ui_dsl.text_dyn(
                fn() {
                  let d = state.current_city().daily
                  if idx < d.length() {
                    format_temp(d[idx].low_c, state.use_fahrenheit.get())
                  } else {
                    ""
                  }
                },
                size=16.0,
                weight=@ui_protocol.FontWeight::Regular,
                color=@ui_protocol.Color::rgba(255, 255, 255, 0.62),
              ),
            ],
          ),
        ],
      ),
    )
  }

  glass_card(
    state,
    panel_seed=173.0,
    radius_px=22.0,
    pad_v=10.0,
    pad_h=24.0,
    gap_px=0.0,
    flex_grow=1.0,
    test_id="daily-card",
    children=rows,
  )
}

///|
/// Dotted Sun Arc with glowing radial-gradient sun orb matching `Details.vue` in `weather1.png` / `weather2.png`.
fn build_sun_arc_canvas(state : WeatherState) -> @ui_dsl.Node {
  @ui_svg.canvas(
    width=292.0,
    height=72.0,
    animate=false,
    test_id="details-sun-arc",
    fn(cv, _t) {
      let city = state.current_city()
      let phase = state.phase.get()
      let prog : Double = match phase {
        Dawn => 0.12
        Day => city.sun_progress.to_double()
        Dusk => 0.86
        Night => 0.98
      }
      let cx = 146.0
      let base_y = 64.0
      let rx = 114.0
      let ry = 54.0
      let pi = 3.141592653589793

      // Full dotted arc
      let full_pb = @ui_svg.PathBuilder::new()
      for i in 0..<=36 {
        let u = i.to_double() / 36.0
        let x = cx - rx * @math.cos(pi * u)
        let y = base_y - ry * @math.sin(pi * u)
        if i == 0 {
          full_pb.move_to(x, y)
        } else {
          full_pb.line_to(x, y)
        }
      }
      cv.stroke_path(
        full_pb.build(),
        @ui_svg.StrokeStyle::solid(
          @ui_protocol.Color::rgba(255, 255, 255, 0.36),
          width=1.5,
          cap=@ui_svg.LineCap::Round,
          dasharray=[2.0, 5.0],
        ),
      )

      // Solid passed arc
      let steps = (prog * 36.0).to_int()
      if steps >= 1 {
        let pass_pb = @ui_svg.PathBuilder::new()
        for i in 0..<=steps {
          let u = i.to_double() / 36.0
          let x = cx - rx * @math.cos(pi * u)
          let y = base_y - ry * @math.sin(pi * u)
          if i == 0 {
            pass_pb.move_to(x, y)
          } else {
            pass_pb.line_to(x, y)
          }
        }
        cv.stroke_path(
          pass_pb.build(),
          @ui_svg.StrokeStyle::solid(
            @ui_protocol.Color::rgba(255, 255, 255, 0.88),
            width=2.0,
            cap=@ui_svg.LineCap::Round,
          ),
        )
      }

      // Glowing golden sun orb
      let sx = cx - rx * @math.cos(pi * prog)
      let sy = base_y - ry * @math.sin(pi * prog)
      let glow = @ui_svg.VectorPaint::RadialGradient(cx=sx, cy=sy, r=15.0, stops=[
        { offset: 0.25, color: @ui_protocol.Color::rgba(255, 210, 122, 0.72), },
        { offset: 1.0, color: @ui_protocol.Color::rgba(255, 210, 122, 0.0), },
      ])
      cv.fill_circle(sx, sy, 15.0, glow)
      let orb = @ui_svg.VectorPaint::RadialGradient(
        cx=sx - 2.0,
        cy=sy - 2.0,
        r=9.0,
        stops=[
          { offset: 0.0, color: @ui_protocol.Color::hex(0xFFF8D6U), },
          { offset: 0.5, color: @ui_protocol.Color::hex(0xFFD65EU), },
          { offset: 1.0, color: @ui_protocol.Color::hex(0xFF9A3CU), },
        ],
      )
      cv.fill_circle(sx, sy, 7.0, orb)
      false
    },
  )
}

///|
/// Single minimalist horizontal detail row (NO boxed sub-card, hairline top divider).
fn detail_metric_row(
  icon_svg : String,
  label : String,
  value_fn : () -> String,
  extra_badge? : @ui_dsl.Node,
  test_id? : String,
) -> @ui_dsl.Node {
  let right_items : Array[@ui_dsl.Node] = [
    @ui_dsl.text_dyn(
      value_fn,
      size=14.0,
      weight=@ui_protocol.FontWeight::Regular,
      color=@ui_protocol.Color::hex(0xFFFFFFU),
    ),
  ]
  if extra_badge is Some(b) {
    right_items.push(b)
  }
  @ui_dsl.column(width=@ui_protocol.Size::Fill, children=[
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(1.0),
        @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.12)),
      ]),
    ),
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(42.0),
        @ui_dsl.gap(12.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
      ]),
      test_id?,
      children=[
        @ui_svg.svg_icon(
          icon_svg,
          size=18.0,
          color=@ui_protocol.Color::rgba(255, 255, 255, 0.82),
          follow_theme=false,
        ),
        @ui_dsl.row(flex_grow=1.0, children=[
          @ui_dsl.text(
            label,
            size=14.0,
            weight=@ui_protocol.FontWeight::Regular,
            color=@ui_protocol.Color::rgba(255, 255, 255, 0.85),
          ),
        ]),
        @ui_dsl.row(
          gap=8.0,
          align=@ui_protocol.Align::Center,
          children=right_items,
        ),
      ],
    ),
  ])
}

///|
/// Top-right frosted Details card matching `weather1.png` & `weather2.png`:
/// dotted Sun Arc + Sunrise / Daylight / Sunset + 5 clean horizontal rows + green UV `Low` pill.
fn build_details_card(state : WeatherState) -> @ui_dsl.Node {
  let uv_pill = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad_xy(9.0, 2.0),
      @ui_dsl.radius(999.0),
      @ui_dsl.bg_dyn(fn() { uv_category(state.current_city().uv_index).1 }),
    ]),
    children=[
      @ui_dsl.text_dyn(
        fn() { uv_category(state.current_city().uv_index).0 },
        size=11.0,
        weight=@ui_protocol.FontWeight::Medium,
        color=@ui_protocol.Color::hex(0x9FF0C4U),
      ),
    ],
  )

  glass_card(
    state,
    panel_seed=349.0,
    radius_px=22.0,
    pad_v=14.0,
    pad_h=20.0,
    gap_px=8.0,
    test_id="details-card",
    children=[
      @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Center,
        children=[
          build_sun_arc_canvas(state),
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            justify=@ui_protocol.Justify::SpaceBetween,
            padding=@ui_protocol.Edge::only(top=2.0, bottom=4.0),
            children=[
              @ui_dsl.column(gap=2.0, children=[
                @ui_dsl.text(
                  "Sunrise",
                  size=11.0,
                  color=@ui_protocol.Color::rgba(255, 255, 255, 0.70),
                ),
                @ui_dsl.text_dyn(
                  fn() { state.current_city().sunrise },
                  size=15.0,
                  weight=@ui_protocol.FontWeight::Regular,
                  color=@ui_protocol.Color::hex(0xFFFFFFU),
                ),
              ]),
              @ui_dsl.column(gap=2.0, align=@ui_protocol.Align::Center, children=[
                @ui_dsl.text(
                  "Daylight",
                  size=11.0,
                  color=@ui_protocol.Color::rgba(255, 255, 255, 0.70),
                ),
                @ui_dsl.text_dyn(
                  fn() { state.current_city().daylight_label },
                  size=15.0,
                  weight=@ui_protocol.FontWeight::Regular,
                  color=@ui_protocol.Color::hex(0xFFFFFFU),
                ),
              ]),
              @ui_dsl.column(gap=2.0, align=@ui_protocol.Align::End, children=[
                @ui_dsl.text(
                  "Sunset",
                  size=11.0,
                  color=@ui_protocol.Color::rgba(255, 255, 255, 0.70),
                ),
                @ui_dsl.text_dyn(
                  fn() { state.current_city().sunset },
                  size=15.0,
                  weight=@ui_protocol.FontWeight::Regular,
                  color=@ui_protocol.Color::hex(0xFFFFFFU),
                ),
              ]),
            ],
          ),
        ],
      ),
      @ui_dsl.column(width=@ui_protocol.Size::Fill, children=[
        detail_metric_row(
          svg_wind(),
          "Wind",
          fn() {
            let c = state.current_city()
            "\{format_speed(c.wind_kmh, state.use_fahrenheit.get())} \{c.wind_dir}"
          },
          test_id="metric-wind",
        ),
        detail_metric_row(
          svg_drop(),
          "Humidity",
          fn() { "\{state.current_city().humidity}%" },
          test_id="metric-humidity",
        ),
        detail_metric_row(
          svg_gauge(),
          "Pressure",
          fn() {
            format_pressure(
              state.current_city().pressure_hpa,
              state.use_fahrenheit.get(),
            )
          },
          test_id="metric-pressure",
        ),
        detail_metric_row(
          svg_eye(),
          "Visibility",
          fn() {
            format_visibility(
              state.current_city().visibility_km,
              state.use_fahrenheit.get(),
            )
          },
          test_id="metric-visibility",
        ),
        detail_metric_row(
          svg_sun_small(),
          "UV Index",
          fn() { "\{state.current_city().uv_index}" },
          extra_badge=uv_pill,
          test_id="metric-uv",
        ),
      ]),
    ],
  )
}

///|
fn build_nowcast_mini_bars(
  state : WeatherState,
  width_px~ : Float = 236.0,
  height_px~ : Float = 16.0,
) -> @ui_dsl.Node {
  @ui_svg.canvas(width=width_px, height=height_px, animate=false, fn(cv, _t) {
    let arr = state.current_city().nowcast_mm
    let n = arr.length()
    if n == 0 {
      return false
    }
    let gap = 3.0
    let w_total = width_px.to_double()
    let h_total = height_px.to_double()
    let bw = (w_total - gap * (n - 1).to_double()) / n.to_double()
    for i in 0..<n {
      let v = arr[i].to_double()
      let h = 3.0 + v * (h_total - 3.0)
      let x = i.to_double() * (bw + gap)
      let col = if i < n / 2 {
        @ui_protocol.Color::rgba(255, 255, 255, 0.44)
      } else {
        @ui_protocol.Color::rgba(255, 255, 255, 0.72)
      }
      cv.fill_rounded_rect(
        x,
        h_total - h,
        bw,
        h,
        1.5,
        @ui_svg.VectorPaint::Solid(col),
      )
    }
    false
  })
}

///|
/// Bottom-right Rain Map / Radar card matching `weather1.png` & `weather2.png`:
/// crisp violet-indigo radar shader + expand button + sleek frosted Play / 60 min footer bar.
fn build_radar_card_compact(state : WeatherState) -> @ui_dsl.Node {
  let expand_btn = @ui_base.headless_button(
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(32.0),
        @ui_dsl.h(32.0),
        @ui_dsl.radius(10.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.14)),
        @ui_dsl.border(1.0, @ui_protocol.Color::rgba(255, 255, 255, 0.22)),
      ]),
      test_id="radar-expand-btn",
      children=[
        @ui_svg.svg_icon(
          svg_expand(),
          size=15.0,
          color=@ui_protocol.Color::hex(0xFFFFFFU),
          follow_theme=false,
          label="Expand Rain Map",
        ),
      ],
    ),
    "Expand Rain Map",
    on_press=fn() { state.view.set(WeatherView::Radar) },
  )

  let play_btn = @ui_base.headless_button(
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(36.0),
        @ui_dsl.h(36.0),
        @ui_dsl.radius(18.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.bg(@ui_protocol.Color::rgba(255, 255, 255, 0.18)),
        @ui_dsl.border(1.0, @ui_protocol.Color::rgba(255, 255, 255, 0.26)),
      ]),
      test_id="radar-play-btn",
      children=[
        @ui_dsl.show(
          fn() { state.radar_playing.get() },
          fallback=fn() {
            @ui_svg.svg_icon(
              svg_play(),
              size=15.0,
              color=@ui_protocol.Color::hex(0xFFFFFFU),
              follow_theme=false,
              label="Play Radar",
            )
          },
          fn() {
            @ui_svg.svg_icon(
              svg_pause(),
              size=15.0,
              color=@ui_protocol.Color::hex(0xFFFFFFU),
              follow_theme=false,
              label="Pause Radar",
            )
          },
        ),
      ],
    ),
    "Toggle Radar Playback",
    on_press=fn() { state.radar_playing.set(!state.radar_playing.peek()) },
  )

  glass_card(
    state,
    panel_seed=521.0,
    radius_px=22.0,
    pad_v=0.0,
    pad_h=0.0,
    gap_px=0.0,
    flex_grow=1.0,
    test_id="radar-card",
    children=[
      // Top: dark violet-indigo regional rain radar canvas with floating expand button
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.flex_grow(1.0),
          @ui_dsl.clip_overflow(enabled=true),
        ]),
        children=[
          @ui_shader.shader_box(
            effect=rain_radar_effect(),
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Fill,
            render_scale=0.50,
            label="Regional Rain Radar Map",
            test_id="now-radar-box",
            params=fn(u) {
              let spd : Float = if state.radar_playing.get() &&
                state.animate_backdrop.get() {
                1.0
              } else {
                0.0
              }
              u.set_float(0, spd)
              u.set_float(1, effective_radar_intensity(state))
              u.set_float(2, state.current_city().radar_seed)
            },
          ),
          @ui_dsl.overlay(
            position=@ui_protocol.PositionMode::Absolute,
            top=10.0,
            right=10.0,
            z_index=4,
            children=[expand_btn],
          ),
        ],
      ),
      // Bottom sleek translucent footer bar (`Play` + `Rain forecast` + `60 min` + tiny bars)
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(62.0),
          @ui_dsl.pad_xy(14.0, 8.0),
          @ui_dsl.gap(12.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.bg(@ui_protocol.Color::rgba(20, 14, 44, 0.36)),
          @ui_dsl.border(1.0, @ui_protocol.Color::rgba(255, 255, 255, 0.12)),
        ]),
        children=[
          play_btn,
          @ui_dsl.column(flex_grow=1.0, gap=6.0, children=[
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              justify=@ui_protocol.Justify::SpaceBetween,
              align=@ui_protocol.Align::Center,
              children=[
                @ui_dsl.text(
                  "Rain forecast",
                  size=12.0,
                  weight=@ui_protocol.FontWeight::Medium,
                  color=@ui_protocol.Color::rgba(255, 255, 255, 0.92),
                ),
                @ui_dsl.text(
                  "60 min",
                  size=11.0,
                  color=@ui_protocol.Color::rgba(255, 255, 255, 0.62),
                ),
              ],
            ),
            build_nowcast_mini_bars(state, width_px=236.0, height_px=14.0),
          ]),
        ],
      ),
    ],
  )
}

///|
fn build_now_view(state : WeatherState) -> @ui_dsl.Node {
  @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Fill,
    gap=22.0,
    test_id="now-view",
    children=[
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.flex_grow(1.0),
          @ui_dsl.h_fill(),
          @ui_dsl.gap(16.0),
        ]),
        children=[
          build_hero_section(state),
          build_hourly_card(state),
          build_daily_card(state),
        ],
      ),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(336.0),
          @ui_dsl.h_fill(),
          @ui_dsl.gap(18.0),
        ]),
        children=[build_details_card(state), build_radar_card_compact(state)],
      ),
    ],
  )
}

///|
fn radar_legend_pill(
  label : String,
  color : @ui_protocol.Color,
) -> @ui_dsl.Node {
  @ui_dsl.row(gap=5.0, align=@ui_protocol.Align::Center, children=[
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(8.0),
        @ui_dsl.h(8.0),
        @ui_dsl.radius(4.0),
        @ui_dsl.bg(color),
      ]),
    ),
    @ui_dsl.text(
      label,
      size=11.0,
      color=@ui_protocol.Color::rgba(255, 255, 255, 0.80),
    ),
  ])
}

///|
fn build_radar_view(state : WeatherState) -> @ui_dsl.Node {
  let int_btn = fn(label : String, val : Float, tid : String) -> @ui_dsl.Node {
    glass_pill_button(
      label,
      fn() {
        (state.radar_intensity_override.get() - val).to_double().abs() < 0.05
      },
      fn() { state.radar_intensity_override.set(val) },
      test_id=tid,
    )
  }

  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Fill,
    gap=14.0,
    test_id="radar-view",
    children=[
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_dsl.column(gap=2.0, children=[
            @ui_dsl.text(
              "Rain Map",
              size=28.0,
              weight=@ui_protocol.FontWeight::Regular,
              color=@ui_protocol.Color::hex(0xFFFFFFU),
            ),
            @ui_dsl.text_dyn(
              fn() {
                let c = state.current_city()
                "\{c.name}, \{c.country} · \{c.lat_lon}"
              },
              size=12.0,
              color=@ui_protocol.Color::rgba(255, 255, 255, 0.76),
            ),
          ]),
          @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
            int_btn("Auto", -1.0, "radar-int-auto"),
            int_btn("Light", 0.30, "radar-int-light"),
            int_btn("Moderate", 0.64, "radar-int-mod"),
            int_btn("Heavy", 0.95, "radar-int-heavy"),
            glass_pill_button(
              "Back",
              fn() { false },
              fn() { state.view.set(WeatherView::Now) },
              test_id="radar-back-btn",
            ),
          ]),
        ],
      ),
      glass_card(
        state,
        panel_seed=601.0,
        radius_px=22.0,
        pad_v=14.0,
        pad_h=16.0,
        gap_px=12.0,
        flex_grow=1.0,
        children=[
          @ui_shader.shader_box(
            effect=rain_radar_effect(),
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(510.0),
            radius=16.0,
            render_scale=0.42,
            label="Expanded Regional Rain Radar",
            test_id="radar-large-box",
            params=fn(u) {
              let spd : Float = if state.radar_playing.get() &&
                state.animate_backdrop.get() {
                1.0
              } else {
                0.0
              }
              u.set_float(0, spd)
              u.set_float(1, effective_radar_intensity(state))
              u.set_float(2, state.current_city().radar_seed)
            },
          ),
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            align=@ui_protocol.Align::Center,
            justify=@ui_protocol.Justify::SpaceBetween,
            children=[
              @ui_dsl.row(gap=14.0, align=@ui_protocol.Align::Center, children=[
                radar_legend_pill("Light", @ui_protocol.Color::hex(0x5B8CFFU)),
                radar_legend_pill(
                  "Moderate",
                  @ui_protocol.Color::hex(0x986BFFU),
                ),
                radar_legend_pill("Heavy", @ui_protocol.Color::hex(0xE879F9U)),
                radar_legend_pill("Storm", @ui_protocol.Color::hex(0xFF75D1U)),
              ]),
              @ui_dsl.row(gap=12.0, align=@ui_protocol.Align::Center, children=[
                @ui_dsl.text(
                  "60 min forecast",
                  size=11.0,
                  color=@ui_protocol.Color::rgba(255, 255, 255, 0.72),
                ),
                build_nowcast_mini_bars(state, width_px=240.0, height_px=22.0),
              ]),
            ],
          ),
        ],
      ),
    ],
  )
}

///|
fn build_calendar_view(state : WeatherState) -> @ui_dsl.Node {
  let cells : Array[@ui_dsl.Node] = []
  for i in 0..<14 {
    let idx = i
    cells.push(
      glass_card(
        state,
        panel_seed=Float::from_int(idx * 53 + 19),
        radius_px=18.0,
        pad_v=12.0,
        pad_h=12.0,
        gap_px=8.0,
        height=@ui_protocol.Size::Px(220.0),
        test_id="calendar-day-\{idx}",
        children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            justify=@ui_protocol.Justify::SpaceBetween,
            align=@ui_protocol.Align::Center,
            children=[
              @ui_dsl.text_dyn(
                fn() {
                  let days = calendar_14_days(state.current_city())
                  if idx < days.length() {
                    days[idx].day
                  } else {
                    ""
                  }
                },
                size=14.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                color=@ui_protocol.Color::hex(0xFFFFFFU),
              ),
              @ui_dsl.text_dyn(
                fn() {
                  let days = calendar_14_days(state.current_city())
                  if idx < days.length() {
                    days[idx].date
                  } else {
                    ""
                  }
                },
                size=11.0,
                color=@ui_protocol.Color::rgba(255, 255, 255, 0.64),
              ),
            ],
          ),
          @ui_dsl.column(
            width=@ui_protocol.Size::Fill,
            flex_grow=1.0,
            align=@ui_protocol.Align::Center,
            justify=@ui_protocol.Justify::Center,
            gap=6.0,
            children=[
              reactive_weather_icon(36.0, fn() {
                let days = calendar_14_days(state.current_city())
                if idx < days.length() {
                  (days[idx].condition, false)
                } else {
                  (WeatherCondition::Clear, false)
                }
              }),
              @ui_dsl.text_dyn(
                fn() {
                  let days = calendar_14_days(state.current_city())
                  if idx < days.length() {
                    condition_short(days[idx].condition)
                  } else {
                    ""
                  }
                },
                size=12.0,
                color=@ui_protocol.Color::rgba(255, 255, 255, 0.84),
              ),
            ],
          ),
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            justify=@ui_protocol.Justify::SpaceBetween,
            align=@ui_protocol.Align::Center,
            children=[
              @ui_dsl.text_dyn(
                fn() {
                  let days = calendar_14_days(state.current_city())
                  if idx < days.length() {
                    format_temp(days[idx].high_c, state.use_fahrenheit.get())
                  } else {
                    ""
                  }
                },
                size=17.0,
                weight=@ui_protocol.FontWeight::Medium,
                color=@ui_protocol.Color::hex(0xFFFFFFU),
              ),
              @ui_dsl.text_dyn(
                fn() {
                  let days = calendar_14_days(state.current_city())
                  if idx < days.length() {
                    format_temp(days[idx].low_c, state.use_fahrenheit.get())
                  } else {
                    ""
                  }
                },
                size=14.0,
                color=@ui_protocol.Color::rgba(255, 255, 255, 0.62),
              ),
            ],
          ),
        ],
      ),
    )
  }

  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Fill,
    gap=14.0,
    test_id="calendar-view",
    children=[
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_dsl.text(
            "14-Day Forecast",
            size=28.0,
            weight=@ui_protocol.FontWeight::Regular,
            color=@ui_protocol.Color::hex(0xFFFFFFU),
          ),
          @ui_dsl.text_dyn(
            fn() {
              let c = state.current_city()
              "\{c.name}, \{c.country}"
            },
            size=14.0,
            color=@ui_protocol.Color::rgba(255, 255, 255, 0.78),
          ),
        ],
      ),
      @ui_dsl.grid(
        columns=[
          @ui_protocol.GridTrack::Fr(1.0),
          @ui_protocol.GridTrack::Fr(1.0),
          @ui_protocol.GridTrack::Fr(1.0),
          @ui_protocol.GridTrack::Fr(1.0),
          @ui_protocol.GridTrack::Fr(1.0),
          @ui_protocol.GridTrack::Fr(1.0),
          @ui_protocol.GridTrack::Fr(1.0),
        ],
        gap=10.0,
        row_gap=10.0,
        width=@ui_protocol.Size::Fill,
        test_id="calendar-grid",
        children=cells,
      ),
      glass_card(
        state,
        panel_seed=911.0,
        radius_px=20.0,
        pad_v=14.0,
        pad_h=20.0,
        children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            align=@ui_protocol.Align::Center,
            justify=@ui_protocol.Justify::SpaceBetween,
            children=[
              @ui_dsl.text_dyn(
                fn() {
                  let days = calendar_14_days(state.current_city())
                  let mut hi = -999
                  let mut lo = 999
                  for d in days {
                    if d.high_c > hi {
                      hi = d.high_c
                    }
                    if d.low_c < lo {
                      lo = d.low_c
                    }
                  }
                  let u = state.use_fahrenheit.get()
                  "14-Day Range · High \{format_temp(hi, u)} · Low \{format_temp(lo, u)}"
                },
                size=14.0,
                weight=@ui_protocol.FontWeight::Medium,
                color=@ui_protocol.Color::hex(0xFFFFFFU),
              ),
              @ui_widgets.badge(
                "Deterministic Offline Forecast",
                variant=@ui_widgets.BadgeVariant::Success,
              ),
            ],
          ),
        ],
      ),
    ],
  )
}

///|
fn build_charts_view(state : WeatherState) -> @ui_dsl.Node {
  let temp_canvas = @ui_svg.canvas(
    width=1040.0,
    height=208.0,
    animate=false,
    test_id="charts-temp-canvas",
    fn(cv, _t) {
      let vals = state.current_city().hourly_24
      let n = vals.length()
      if n < 2 {
        return false
      }
      let mut lo = vals[0]
      let mut hi = vals[0]
      for v in vals {
        if v < lo {
          lo = v
        }
        if v > hi {
          hi = v
        }
      }
      let lo_d = (lo - 1).to_double()
      let hi_d = (hi + 1).to_double()
      let span = if hi_d > lo_d { hi_d - lo_d } else { 1.0 }
      let pad_x = 24.0
      let pad_y = 22.0
      let plot_w = 1040.0 - pad_x * 2.0
      let plot_h = 208.0 - pad_y * 2.0

      for g in 0..<4 {
        let gy = pad_y + g.to_double() / 3.0 * plot_h
        let gp = @ui_svg.PathBuilder::new()
        gp.add_line(pad_x, gy, 1040.0 - pad_x, gy)
        cv.stroke_path(
          gp.build(),
          @ui_svg.StrokeStyle::solid(
            @ui_protocol.Color::rgba(255, 255, 255, 0.12),
            width=1.0,
          ),
        )
      }

      let pts : Array[(Double, Double)] = []
      for i in 0..<n {
        let x = pad_x + i.to_double() / (n - 1).to_double() * plot_w
        let norm = (vals[i].to_double() - lo_d) / span
        let y = pad_y + (1.0 - norm) * plot_h
        pts.push((x, y))
      }

      let area_pb = @ui_svg.PathBuilder::new()
      area_pb.move_to(pts[0].0, pts[0].1)
      for i in 1..<n {
        area_pb.line_to(pts[i].0, pts[i].1)
      }
      area_pb.line_to(pts[n - 1].0, 208.0 - pad_y)
      area_pb.line_to(pts[0].0, 208.0 - pad_y)
      area_pb.close()
      let area_grad = @ui_svg.VectorPaint::LinearGradient(
        x0=0.0,
        y0=pad_y,
        x1=0.0,
        y1=208.0 - pad_y,
        stops=[
          { offset: 0.0, color: @ui_protocol.Color::rgba(255, 214, 94, 0.42), },
          { offset: 1.0, color: @ui_protocol.Color::rgba(167, 139, 250, 0.04), },
        ],
      )
      cv.fill_path(area_pb.build(), area_grad)

      let line_pb = @ui_svg.PathBuilder::new()
      line_pb.move_to(pts[0].0, pts[0].1)
      for i in 1..<n {
        line_pb.line_to(pts[i].0, pts[i].1)
      }
      cv.stroke_path(
        line_pb.build(),
        @ui_svg.StrokeStyle::solid(
          @ui_protocol.Color::hex(0xFFD65EU),
          width=2.8,
          cap=@ui_svg.LineCap::Round,
          join=@ui_svg.LineJoin::Round,
        ),
      )

      for i in 0..<n {
        if i % 3 == 0 || i == n - 1 {
          cv.fill_circle(
            pts[i].0,
            pts[i].1,
            4.2,
            @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0xFFFFFFU)),
          )
        }
      }
      false
    },
  )

  let precip_canvas = @ui_svg.canvas(
    width=1040.0,
    height=180.0,
    animate=false,
    test_id="charts-precip-canvas",
    fn(cv, _t) {
      let vals = state.current_city().precip_24
      let n = vals.length()
      if n == 0 {
        return false
      }
      let pad_x = 24.0
      let pad_y = 14.0
      let plot_w = 1040.0 - pad_x * 2.0
      let plot_h = 180.0 - pad_y * 2.0
      for g in 0..<3 {
        let gy = pad_y + g.to_double() / 2.0 * plot_h
        let gp = @ui_svg.PathBuilder::new()
        gp.add_line(pad_x, gy, 1040.0 - pad_x, gy)
        cv.stroke_path(
          gp.build(),
          @ui_svg.StrokeStyle::solid(
            @ui_protocol.Color::rgba(255, 255, 255, 0.12),
            width=1.0,
          ),
        )
      }
      let slot_w = plot_w / n.to_double()
      let bar_w = slot_w - 8.0
      let grad = @ui_svg.VectorPaint::LinearGradient(
        x0=0.0,
        y0=pad_y,
        x1=0.0,
        y1=pad_y + plot_h,
        stops=[
          { offset: 0.0, color: @ui_protocol.Color::hex(0xE879F9U), },
          { offset: 1.0, color: @ui_protocol.Color::hex(0x6366F1U), },
        ],
      )
      for i in 0..<n {
        let pct = vals[i].to_double() / 100.0
        let h = if pct * plot_h < 6.0 { 6.0 } else { pct * plot_h }
        let x = pad_x + i.to_double() * slot_w + 4.0
        let y = pad_y + plot_h - h
        cv.fill_rounded_rect(x, y, bar_w, h, 4.0, grad)
      }
      false
    },
  )

  let hour_ticks = @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::symmetric(vertical=0.0, horizontal=20.0),
    justify=@ui_protocol.Justify::SpaceBetween,
    children=[
      @ui_dsl.text(
        "Now",
        size=11.0,
        color=@ui_protocol.Color::rgba(255, 255, 255, 0.72),
      ),
      @ui_dsl.text(
        "+4h",
        size=11.0,
        color=@ui_protocol.Color::rgba(255, 255, 255, 0.65),
      ),
      @ui_dsl.text(
        "+8h",
        size=11.0,
        color=@ui_protocol.Color::rgba(255, 255, 255, 0.65),
      ),
      @ui_dsl.text(
        "+12h",
        size=11.0,
        color=@ui_protocol.Color::rgba(255, 255, 255, 0.65),
      ),
      @ui_dsl.text(
        "+16h",
        size=11.0,
        color=@ui_protocol.Color::rgba(255, 255, 255, 0.65),
      ),
      @ui_dsl.text(
        "+20h",
        size=11.0,
        color=@ui_protocol.Color::rgba(255, 255, 255, 0.65),
      ),
      @ui_dsl.text(
        "+24h",
        size=11.0,
        color=@ui_protocol.Color::rgba(255, 255, 255, 0.72),
      ),
    ],
  )

  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Fill,
    gap=14.0,
    test_id="charts-view",
    children=[
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_dsl.text(
            "Next 24 Hours",
            size=28.0,
            weight=@ui_protocol.FontWeight::Regular,
            color=@ui_protocol.Color::hex(0xFFFFFFU),
          ),
          @ui_dsl.text_dyn(
            fn() {
              let c = state.current_city()
              let u = state.use_fahrenheit.get()
              "\{c.name} · H \{format_temp(c.high_c, u)} · L \{format_temp(c.low_c, u)}"
            },
            size=14.0,
            color=@ui_protocol.Color::rgba(255, 255, 255, 0.78),
          ),
        ],
      ),
      glass_card(
        state,
        panel_seed=211.0,
        radius_px=22.0,
        pad_v=14.0,
        pad_h=18.0,
        gap_px=8.0,
        children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            justify=@ui_protocol.Justify::SpaceBetween,
            align=@ui_protocol.Align::Center,
            children=[
              @ui_dsl.text(
                "Temperature (24h)",
                size=13.0,
                weight=@ui_protocol.FontWeight::Medium,
                color=@ui_protocol.Color::rgba(255, 255, 255, 0.85),
              ),
              @ui_dsl.text_dyn(
                fn() { if state.use_fahrenheit.get() { "°F" } else { "°C" } },
                size=12.0,
                color=@ui_protocol.Color::hex(0xFFD65EU),
              ),
            ],
          ),
          temp_canvas,
          hour_ticks,
        ],
      ),
      glass_card(
        state,
        panel_seed=431.0,
        radius_px=22.0,
        pad_v=14.0,
        pad_h=18.0,
        gap_px=8.0,
        flex_grow=1.0,
        children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            justify=@ui_protocol.Justify::SpaceBetween,
            align=@ui_protocol.Align::Center,
            children=[
              @ui_dsl.text(
                "Precipitation Chance (24h)",
                size=13.0,
                weight=@ui_protocol.FontWeight::Medium,
                color=@ui_protocol.Color::rgba(255, 255, 255, 0.85),
              ),
              @ui_dsl.text_dyn(
                fn() {
                  let vals = state.current_city().precip_24
                  let mut peak = 0
                  for v in vals {
                    if v > peak {
                      peak = v
                    }
                  }
                  "Peak \{peak}%"
                },
                size=12.0,
                color=@ui_protocol.Color::hex(0xE879F9U),
              ),
            ],
          ),
          precip_canvas,
        ],
      ),
    ],
  )
}

///|
fn build_settings_view(state : WeatherState) -> @ui_dsl.Node {
  let quality_pill = fn(
    label : String,
    q : @ui_protocol.EffectQuality,
    tid : String,
  ) -> @ui_dsl.Node {
    glass_pill_button(
      label,
      fn() { state.effect_quality.get() == q },
      fn() { state.effect_quality.set(q) },
      test_id=tid,
    )
  }

  let cond_specs : Array[(WeatherCondition, String, String)] = [
    (Clear, "Clear", "settings-cond-clear"),
    (Cloudy, "Cloudy", "settings-cond-cloudy"),
    (Rain, "Rain", "settings-cond-rain"),
    (Snow, "Snow", "settings-cond-snow"),
    (Storm, "Storm", "settings-cond-storm"),
  ]
  let cond_row : Array[@ui_dsl.Node] = []
  for item in cond_specs {
    let (c, lbl, tid) = item
    cond_row.push(
      glass_pill_button(
        lbl,
        fn() { state.condition.get() == c },
        fn() { state.condition.set(c) },
        test_id=tid,
      ),
    )
  }

  let phase_specs : Array[(DayPhase, String, String)] = [
    (Dawn, "Dawn", "settings-phase-dawn"),
    (Day, "Day", "settings-phase-day"),
    (Dusk, "Dusk", "settings-phase-dusk"),
    (Night, "Night", "settings-phase-night"),
  ]
  let phase_row : Array[@ui_dsl.Node] = []
  for item in phase_specs {
    let (p, lbl, tid) = item
    phase_row.push(
      glass_pill_button(
        lbl,
        fn() { state.phase.get() == p },
        fn() { state.phase.set(p) },
        test_id=tid,
      ),
    )
  }

  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Fill,
    gap=14.0,
    test_id="settings-view",
    children=[
      @ui_dsl.text(
        "Settings",
        size=28.0,
        weight=@ui_protocol.FontWeight::Regular,
        color=@ui_protocol.Color::hex(0xFFFFFFU),
      ),
      @ui_dsl.row(width=@ui_protocol.Size::Fill, flex_grow=1.0, gap=18.0, children=[
        @ui_dsl.column(
          style=@ui_dsl.Style::of([@ui_dsl.flex_grow(1.0), @ui_dsl.gap(14.0)]),
          children=[
            glass_card(
              state,
              panel_seed=101.0,
              radius_px=20.0,
              pad_v=16.0,
              pad_h=20.0,
              gap_px=10.0,
              children=[
                @ui_dsl.text(
                  "Units",
                  size=15.0,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  color=@ui_protocol.Color::hex(0xFFFFFFU),
                ),
                @ui_dsl.text(
                  "Choose temperature, wind speed, visibility, and pressure units.",
                  size=12.0,
                  color=@ui_protocol.Color::rgba(255, 255, 255, 0.72),
                ),
                @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
                  glass_pill_button(
                    "Metric (°C, km/h, hPa)",
                    fn() { !state.use_fahrenheit.get() },
                    fn() { state.use_fahrenheit.set(false) },
                    test_id="settings-unit-c",
                  ),
                  glass_pill_button(
                    "Imperial (°F, mph, inHg)",
                    fn() { state.use_fahrenheit.get() },
                    fn() { state.use_fahrenheit.set(true) },
                    test_id="settings-unit-f",
                  ),
                  @ui_widgets.button(
                    "Toggle °C / °F",
                    variant=@ui_widgets.ButtonVariant::Secondary,
                    test_id="unit-toggle-btn",
                    on_click=fn() {
                      state.use_fahrenheit.set(!state.use_fahrenheit.peek())
                    },
                  ),
                ]),
              ],
            ),
            glass_card(
              state,
              panel_seed=257.0,
              radius_px=20.0,
              pad_v=16.0,
              pad_h=20.0,
              gap_px=10.0,
              children=[
                @ui_dsl.text(
                  "GPU Shader & Glass Quality",
                  size=15.0,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  color=@ui_protocol.Color::hex(0xFFFFFFU),
                ),
                @ui_dsl.text_dyn(
                  fn() {
                    let q_name = match state.effect_quality.get() {
                      @ui_protocol.EffectQuality::Auto => "Auto"
                      @ui_protocol.EffectQuality::Full =>
                        "Full (Dual Kawase blur + refractive drops + frost)"
                      @ui_protocol.EffectQuality::Reduced =>
                        "Reduced (balanced GPU pass)"
                      @ui_protocol.EffectQuality::Minimal =>
                        "Minimal (battery-saving flat glass)"
                    }
                    "Active tier: \{q_name}"
                  },
                  size=12.0,
                  color=@ui_protocol.Color::rgba(255, 255, 255, 0.78),
                ),
                @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
                  quality_pill(
                    "Full",
                    @ui_protocol.EffectQuality::Full,
                    "settings-quality-full",
                  ),
                  quality_pill(
                    "Reduced",
                    @ui_protocol.EffectQuality::Reduced,
                    "settings-quality-reduced",
                  ),
                  quality_pill(
                    "Minimal",
                    @ui_protocol.EffectQuality::Minimal,
                    "settings-quality-minimal",
                  ),
                ]),
              ],
            ),
            glass_card(
              state,
              panel_seed=397.0,
              radius_px=20.0,
              pad_v=16.0,
              pad_h=20.0,
              gap_px=12.0,
              children=[
                @ui_dsl.text(
                  "Render-Thread Animation",
                  size=15.0,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  color=@ui_protocol.Color::hex(0xFFFFFFU),
                ),
                @ui_widgets.switch_toggle(
                  state.animate_backdrop,
                  label="Animate Precipitation, Lightning & Glass Droplets",
                  test_id="settings-animate-switch",
                ),
                @ui_widgets.switch_toggle(
                  state.radar_playing,
                  label="Animate Regional Rain Radar",
                  test_id="settings-radar-switch",
                ),
              ],
            ),
          ],
        ),
        @ui_dsl.column(
          style=@ui_dsl.Style::of([@ui_dsl.w(360.0), @ui_dsl.gap(14.0)]),
          children=[
            glass_card(
              state,
              panel_seed=577.0,
              radius_px=20.0,
              pad_v=16.0,
              pad_h=20.0,
              gap_px=12.0,
              children=[
                @ui_dsl.text(
                  "Atmosphere Preview",
                  size=15.0,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  color=@ui_protocol.Color::hex(0xFFFFFFU),
                ),
                @ui_dsl.text(
                  "Switch condition & time of day live on the native D3D11 shader pipeline.",
                  size=12.0,
                  color=@ui_protocol.Color::rgba(255, 255, 255, 0.72),
                ),
                @ui_dsl.row(
                  gap=6.0,
                  flex_wrap=@ui_protocol.FlexWrap::Wrap,
                  children=cond_row,
                ),
                @ui_dsl.row(gap=6.0, children=phase_row),
              ],
            ),
            glass_card(
              state,
              panel_seed=647.0,
              radius_px=20.0,
              pad_v=16.0,
              pad_h=20.0,
              gap_px=8.0,
              children=[
                @ui_dsl.text(
                  "Native GPU Pipeline",
                  size=15.0,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  color=@ui_protocol.Color::hex(0xFFFFFFU),
                ),
                @ui_widgets.divider(),
                @ui_dsl.text(
                  "100% pure MoonBit UI & SSA shader EDSL compiling to HLSL 5.0, GLSL 330, GLES 300, and MSL 2.1.",
                  size=12.0,
                  color=@ui_protocol.Color::rgba(255, 255, 255, 0.78),
                ),
                @ui_dsl.text(
                  "Real Dual Kawase blurred & sharp backdrop sampling with 0 reactive callbacks per frame.",
                  size=12.0,
                  color=@ui_protocol.Color::rgba(255, 255, 255, 0.68),
                ),
              ],
            ),
          ],
        ),
      ]),
    ],
  )
}

///|
/// Build the full Kaguya Weather application node tree.
/// - `state`: optional externally managed `WeatherState` (created automatically if omitted)
/// - `frameless`: renders a transparent `window_drag_region` with crisp Win11 caption controls
pub fn build_weather_app(
  state? : WeatherState,
  frameless~ : Bool = true,
) -> @ui_dsl.Node {
  let st = match state {
    Some(s) => s
    None => WeatherState::new()
  }
  let dark_theme = @ui_reactive.use_signal(@ui_dsl.ThemeTokens::dark())
  let (scene_tex, has_day_tex, has_night_tex) = scene_texture_binding(
    st.textures,
  )

  let _ = @ui_reactive.use_effect(fn() {
    let target = BlendedAtmosphere::from_weather(
      st.condition.get(),
      st.phase.get(),
    )
    if st.blended.peek() != target {
      st.transition_active = true
    }
  })

  @ui_dsl.provide_theme(dark_theme, fn() {
    let backdrop = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      top=0.0,
      right=0.0,
      bottom=0.0,
      left=0.0,
      z_index=1,
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      children=[
        @ui_shader.shader_box(
          effect=weather_scene_effect(),
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Fill,
          render_scale=0.35,
          textures=scene_tex,
          label="Alpine Sky, Mountain & Precipitation Backdrop",
          test_id="weather-scene-backdrop",
          params=fn(u) {
            let b = st.blended.get()
            let target = BlendedAtmosphere::from_weather(
              st.condition.get(),
              st.phase.get(),
            )
            let transitioning = b != target
            let spd : Float = if st.animate_backdrop.get() || transitioning {
              1.0
            } else {
              0.0
            }
            u.set_float(0, spd)
            u.set_float(1, b.rain)
            u.set_float(2, b.snow)
            u.set_vec3(3, b.top_r, b.top_g, b.top_b)
            u.set_vec3(6, b.horizon_r, b.horizon_g, b.horizon_b)
            u.set_vec3(9, b.accent_r, b.accent_g, b.accent_b)
            u.set_float(12, b.cloud)
            u.set_float(13, b.daylight)
            u.set_float(14, if has_day_tex { 1.0 } else { 0.0 })
            u.set_float(15, b.storm)
            u.set_float(16, if has_night_tex { 1.0 } else { 0.0 })
            u.set_float(17, b.sun_y)
          },
        ),
      ],
    )

    let main_content = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.flex_grow(1.0),
        @ui_dsl.h_fill(),
        @ui_dsl.pad_edge(
          @ui_protocol.Edge::only(top=58.0, right=22.0, bottom=20.0, left=8.0),
        ),
      ]),
      test_id="weather-main-content",
      children=[
        @ui_dsl.show(fn() { st.view.get() == WeatherView::Now }, fn() {
          build_now_view(st)
        }),
        @ui_dsl.show(fn() { st.view.get() == WeatherView::Radar }, fn() {
          build_radar_view(st)
        }),
        @ui_dsl.show(fn() { st.view.get() == WeatherView::Calendar }, fn() {
          build_calendar_view(st)
        }),
        @ui_dsl.show(fn() { st.view.get() == WeatherView::Charts }, fn() {
          build_charts_view(st)
        }),
        @ui_dsl.show(fn() { st.view.get() == WeatherView::Settings }, fn() {
          build_settings_view(st)
        }),
      ],
    )

    let foreground = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      top=0.0,
      right=0.0,
      bottom=0.0,
      left=0.0,
      z_index=10,
      width=@ui_protocol.Size::Fill,
      height=@ui_protocol.Size::Fill,
      children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Fill,
          children=[build_left_rail(st), main_content],
        ),
      ],
    )

    let topbar_layer = @ui_dsl.overlay(
      position=@ui_protocol.PositionMode::Absolute,
      top=0.0,
      right=0.0,
      left=0.0,
      z_index=25,
      width=@ui_protocol.Size::Fill,
      children=[build_top_bar(st, frameless)],
    )

    @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h_fill(),
        @ui_dsl.clip_overflow(enabled=true),
        @ui_dsl.bg(@ui_protocol.Color::hex(0x1B1240U)),
      ]),
      test_id="weather-root",
      children=[
        backdrop,
        foreground,
        topbar_layer,
        @ui_dsl.show(fn() { st.city_menu_open.get() }, fn() {
          build_city_popover(st)
        }),
        @ui_dsl.show(fn() { st.preview_popover_open.get() }, fn() {
          build_preview_popover(st)
        }),
      ],
    )
  })
}
