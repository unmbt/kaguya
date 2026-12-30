///|
/// Shared synchronized thunderstorm lightning schedule (pure function of render-thread `time` and
/// `storm` intensity) so both the full-bleed sky/mountain backdrop and every frosted glass pane
/// flash on the exact same frames.
/// Returns `(flash_intensity, strike_x_01, strike_seed, strike_age)`.
fn eval_lightning(
  b : @ui_shader.ShaderBuilder,
  t : @ui_shader.FExpr,
  storm : @ui_shader.FExpr,
) -> (@ui_shader.FExpr, @ui_shader.FExpr, @ui_shader.FExpr, @ui_shader.FExpr) {
  let period = b.f(3.6)
  let t_off = b.let_f(t.add(b.f(0.18)))
  let cell = b.let_f(t_off.div(period).floor())
  let h_start = b.let_f(b.hash21(b.vec2(cell, b.f(1.7))))
  // Strike 0 fires immediately near t=0 so storm previews & captures show a crisp live bolt.
  let is_first_cell = b.let_f(b.f(0.5).sub(cell))
  let start = b.let_f(
    is_first_cell.select(b.f(0.05), b.f(0.35).add(h_start.mul(b.f(1.8)))),
  )
  let age = b.let_f(t_off.sub(cell.mul(period)).sub(start))
  let first_pulse = b.let_f(
    age.max(b.f(0.0)).mul(b.f(-5.5)).exp().mul(age.step(b.f(0.0))),
  )
  let age2 = b.let_f(age.sub(b.f(0.16)))
  let second_pulse = b.let_f(
    age2
    .max(b.f(0.0))
    .mul(b.f(-4.8))
    .exp()
    .mul(b.f(0.88))
    .mul(age2.step(b.f(0.0))),
  )
  let storm_k = b.let_f(storm.smoothstep(b.f(0.03), b.f(0.75)))
  let flash = b.let_f(first_pulse.max(second_pulse).mul(storm_k))
  let h_x = b.let_f(b.hash21(b.vec2(cell, b.f(3.3))))
  let strike_x = b.let_f(
    is_first_cell.select(b.f(0.34), b.f(0.18).add(h_x.mul(b.f(0.62)))),
  )
  (flash, strike_x, cell, age)
}

///|
/// Evaluate a single layer of crisp 1:1 physical-pixel slanted rain streaks (Skathi `precip.slang`).
fn eval_rain_layer(
  b : @ui_shader.ShaderBuilder,
  px : @ui_shader.V2Expr,
  t : @ui_shader.FExpr,
  scale : @ui_shader.FExpr,
  rain : @ui_shader.FExpr,
  depth_f : Float,
  seed_f : Float,
) -> @ui_shader.FExpr {
  let depth = b.f(depth_f)
  let cell = b.let_f(b.f(10.0 + 14.0 * depth_f).mul(scale))
  let streak_len = b.let_f(b.f(18.0 + 52.0 * depth_f).mul(scale))
  let fall = b.let_f(b.f(760.0 + 980.0 * depth_f).mul(scale))
  // Slight wind slant matching weather1.png (~5 degrees)
  let slant = b.f(0.08 + 0.03 * depth_f)
  let qx = b.let_f(px.x().sub(px.y().mul(slant)))
  let qy = b.let_f(px.y().add(px.x().mul(slant)))
  let col = b.let_f(qx.div(cell).floor())
  let hc = b.let_f(b.hash21(b.vec2(col, b.f(3.0 + seed_f))))
  let y = b.let_f(
    qy
    .sub(t.mul(fall).mul(b.f(0.84).add(hc.mul(b.f(0.32)))))
    .add(hc.mul(b.f(977.0))),
  )
  let period = b.let_f(
    streak_len.mul(
      b.f(2.8).add(b.hash21(b.vec2(col, b.f(9.0 + seed_f))).mul(b.f(3.8))),
    ),
  )
  let row = b.let_f(y.div(period).floor())
  let local_y = b.let_f(y.sub(row.mul(period)))
  let h_pres = b.let_f(b.hash21(b.vec2(col, row.add(b.f(31.0 + seed_f)))))
  let present = b.let_f(
    rain
    .mul(b.f(0.58 + 0.24 * depth_f))
    .sub(h_pres)
    .smoothstep(b.f(0.0), b.f(0.14)),
  )
  let jitter = b.let_f(
    b.hash21(b.vec2(col, row.add(b.f(5.0 + seed_f)))).sub(b.f(0.5)),
  )
  let centre = b.let_f(col.add(b.f(0.5)).add(jitter.mul(b.f(0.58))).mul(cell))
  let width = b.let_f(b.f(0.50 + 0.85 * depth_f).mul(scale))
  let across = b.let_f(
    b
    .f(1.0)
    .sub(
      qx
      .sub(centre)
      .abs()
      .smoothstep(width.mul(b.f(0.35)), width.add(b.f(0.65).mul(scale))),
    ),
  )
  let head = b.let_f(
    local_y
    .smoothstep(b.f(0.0), streak_len.mul(b.f(0.24)))
    .mul(
      b.f(1.0).sub(local_y.smoothstep(streak_len.mul(b.f(0.54)), streak_len)),
    ),
  )
  let rain_fade = b.let_f(rain.smoothstep(b.f(0.0), b.f(0.22)))
  let alpha_w = b.f(0.18).add(depth.mul(b.f(0.32)))
  b.let_f(across.mul(head).mul(present).mul(alpha_w).mul(rain_fade))
}

///|
/// Evaluate a single depth layer of crisp physical-pixel drifting circular snowflakes (`precip.slang`).
fn eval_snow_layer(
  b : @ui_shader.ShaderBuilder,
  px : @ui_shader.V2Expr,
  t : @ui_shader.FExpr,
  scale : @ui_shader.FExpr,
  snow : @ui_shader.FExpr,
  depth_f : Float,
  seed_f : Float,
) -> @ui_shader.FExpr {
  let cell = b.let_f(b.f(32.0 + 48.0 * depth_f).mul(scale))
  let fall = b.let_f(b.f(24.0 + 46.0 * depth_f).mul(scale))
  let wind = b.f(0.22)
  let q = b.let_v2(
    b.vec2(
      px.x().sub(t.mul(wind).mul(fall).mul(b.f(1.25))),
      px.y().sub(t.mul(fall)),
    ),
  )
  let cell_id = b.let_v2(
    b.vec2(q.x().div(cell).floor(), q.y().div(cell).floor()),
  )
  let id_seed = b.let_v2(cell_id.add(b.v2(seed_f, seed_f * (0.7 : Float))))
  let jx = b.let_f(b.hash21(id_seed))
  let jy = b.let_f(b.hash21(id_seed.add(b.v2(17.3, 9.1))))
  let sway = b.let_f(
    t
    .mul(b.f(0.65).add(jy.mul(b.f(0.85))))
    .add(jx.mul(b.f(6.2831853)))
    .sin()
    .mul(cell)
    .mul(b.f(0.22)),
  )
  let spot = b.let_v2(
    b.vec2(
      cell_id.x().add(b.f(0.20)).add(jx.mul(b.f(0.60))).mul(cell).add(sway),
      cell_id.y().add(b.f(0.20)).add(jy.mul(b.f(0.60))).mul(cell),
    ),
  )
  let rad = b.let_f(b.f(1.0 + 2.1 * depth_f).add(jy.mul(b.f(1.25))).mul(scale))
  let soft = b.let_f(b.f(0.55 + 2.0 * depth_f * depth_f).mul(scale))
  let dist = b.let_f(q.sub(spot).length())
  let flake = b.let_f(
    b.f(1.0).sub(dist.smoothstep(rad.sub(soft).max(b.f(0.0)), rad.add(soft))),
  )
  let h_pres = b.let_f(b.hash21(id_seed.add(b.v2(5.2, 13.7))))
  let present = b.let_f(
    snow
    .mul(b.f(0.54 + 0.36 * ((1.0 : Float) - depth_f)))
    .sub(h_pres)
    .smoothstep(b.f(0.0), b.f(0.14)),
  )
  let snow_fade = b.let_f(snow.smoothstep(b.f(0.0), b.f(0.22)))
  let bright = b.f(0.58 + 0.36 * ((1.0 : Float) - depth_f * (0.55 : Float)))
  b.let_f(flake.mul(present).mul(bright).mul(snow_fade))
}

///|
/// Full-bleed atmospheric alpine sky, painted landscape plates (with graceful procedural mountain
/// fallback when `slot 14 < 0.5`), jagged branching storm lightning, and crisp 1:1 physical-pixel
/// rain streaks / drifting circular snowflakes compiled natively to HLSL 5.0 / GLSL / MSL.
///
/// Texture bindings:
/// - `u_tex0`: painted day sky (`sky-day.jpg`)
/// - `u_tex1`: painted day alpine landscape with transparent sky (`land-day.webp`)
/// - `u_tex2`: painted night/dusk sky (`sky-night.jpg`)
/// - `u_tex3`: painted night/dusk alpine landscape (`land-night.webp`)
///
/// Uniform slots (all atmospheric & precipitation weights are continuous for smooth 2s cross-fades):
/// - `slot 0`: animation speed (`0.0` sleeps immediately at 0Hz, `1.0` active)
/// - `slot 1`: `rain_amount` (`0.0..1.0`) — smoothly fades slanted 3-layer rain streaks & rain sheet
/// - `slot 2`: `snow_amount` (`0.0..1.0`) — smoothly fades 4-layer drifting circular snowflakes & peak snow whitening
/// - `slot 3..5`: fallback sky top RGB (`0..1`)
/// - `slot 6..8`: fallback sky horizon RGB (`0..1`)
/// - `slot 9..11`: accent / celestial glow RGB (`0..1`)
/// - `slot 12`: cloud cover (`0..1`)
/// - `slot 13`: daylight (`-1.0` night .. `0.0` dawn/dusk .. `1.0` day)
/// - `slot 14`: `1.0` when `u_tex0`/`u_tex1` real plates are bound, `0.0` for procedural fallback
/// - `slot 15`: `storm_amount` (`0.0..1.0`) — smoothly fades storm darkening, lightning bolt & mountain rim flash
/// - `slot 16`: `1.0` when `u_tex2`/`u_tex3` night/dusk plates are bound, `0.0` otherwise
/// - `slot 17`: optional `sun_y` vertical sun glow position (`0.08..0.60`, defaults to `0.20` when `<= 0.0`)
pub fn weather_scene_effect() -> @ui_shader.EffectDef {
  @ui_shader.define_effect(
    "weather_scene",
    caps=@ui_shader.EffectCaps::of(textures=4),
    clock=@ui_shader.EffectClock::continuous(speed_slot=0),
    shade=fn(b) {
      let uv = b.let_v2(b.local_uv())
      let px = b.let_v2(b.px())
      let size = b.let_v2(b.size())
      let scale = b.let_f(b.scale().max(b.f(0.5)))
      let speed = b.let_f(b.param(0).clamp(b.f(0.0), b.f(4.0)))
      let t = b.let_f(b.time().mul(speed.max(b.f(0.0))))
      let rain_amt = b.let_f(b.param(1).clamp(b.f(0.0), b.f(1.0)))
      let snow_amt = b.let_f(b.param(2).clamp(b.f(0.0), b.f(1.0)))
      let cover = b.let_f(b.param(12).clamp(b.f(0.05), b.f(1.0)))
      let daylight = b.let_f(b.param(13).clamp(b.f(-1.0), b.f(1.0)))
      let has_day_tex = b.let_f(b.param(14).step(b.f(0.5)))
      let storm_amt = b.let_f(b.param(15).clamp(b.f(0.0), b.f(1.0)))
      let has_night_tex = b.let_f(b.param(16).step(b.f(0.5)))
      let sun_y = b.let_f(
        b.param(17).select(b.param(17).clamp(b.f(0.08), b.f(0.60)), b.f(0.20)),
      )

      let aspect = b.let_f(size.x().div(size.y().max(b.f(1.0))))
      let p = b.let_v2(b.vec2(uv.x().mul(aspect), uv.y()))

      // Cover-crop UV for 1586x992 Skathi alpine plates, clamped to avoid repeat wrap artifacts
      let plate_aspect = b.f(1.59879)
      let narrow = b.let_f(plate_aspect.sub(aspect))
      let p_u = b.let_f(
        narrow
        .select(
          b.f(0.5).add(uv.x().sub(b.f(0.5)).mul(aspect).div(plate_aspect)),
          uv.x(),
        )
        .clamp(b.f(0.002), b.f(0.998)),
      )
      let p_v = b.let_f(
        narrow
        .select(
          uv.y(),
          b.f(0.8).add(uv.y().sub(b.f(0.8)).mul(plate_aspect).div(aspect)),
        )
        .clamp(b.f(0.002), b.f(0.998)),
      )
      let p_uv = b.let_v2(b.vec2(p_u, p_v))

      // Continuous atmospheric regime scalars (smoothly cross-faded across Dawn/Day/Dusk/Night)
      let t_day = b.let_f(daylight.smoothstep(b.f(0.05), b.f(0.70)))
      let t_night = b.let_f(
        b.f(1.0).sub(daylight.smoothstep(b.f(-0.55), b.f(-0.05))),
      )
      let twilight = b.let_f(
        b.f(1.0).sub(t_day).sub(t_night).clamp(b.f(0.0), b.f(1.0)),
      )
      let overcast = b.let_f(cover.smoothstep(b.f(0.35), b.f(1.0)))

      // Fallback sky colors from params 3..11 (with twilight defaults if unset)
      let has_top = b.let_f(b.param(3).add(b.param(4)).add(b.param(5)))
      let sky_top = b.let_v3(
        b.vec3(
          has_top.select(b.param(3), b.f(0.30)),
          has_top.select(b.param(4), b.f(0.36)),
          has_top.select(b.param(5), b.f(0.78)),
        ),
      )
      let has_hor = b.let_f(b.param(6).add(b.param(7)).add(b.param(8)))
      let sky_hor = b.let_v3(
        b.vec3(
          has_hor.select(b.param(6), b.f(0.84)),
          has_hor.select(b.param(7), b.f(0.80)),
          has_hor.select(b.param(8), b.f(0.96)),
        ),
      )
      let has_acc = b.let_f(b.param(9).add(b.param(10)).add(b.param(11)))
      let accent = b.let_v3(
        b.vec3(
          has_acc.select(b.param(9), b.f(1.0)),
          has_acc.select(b.param(10), b.f(0.94)),
          has_acc.select(b.param(11), b.f(0.84)),
        ),
      )

      // 1. Base procedural sky gradient + real painted sky plates (u_tex0 / u_tex2)
      let sky_mid = b.let_v3(sky_top.mix(sky_hor, b.f(0.48)))
      let gy = b.let_f(uv.y().div(b.f(0.68)).clamp(b.f(0.0), b.f(1.0)))
      let proc_sky = b.let_v3(
        sky_top
        .mix(sky_mid, gy.smoothstep(b.f(0.0), b.f(0.55)))
        .mix(sky_hor, gy.smoothstep(b.f(0.42), b.f(1.0))),
      )
      let sky_day_s = b.let_v4(b.texture_at(0, p_uv))
      let sky_night_s = b.let_v4(b.texture_at(2, p_uv))
      let night_blend = b.let_f(
        t_night.max(storm_amt.mul(b.f(0.42))).mul(has_night_tex),
      )
      let plate_sky = b.let_v3(
        sky_day_s.rgb().mix(sky_night_s.rgb(), night_blend),
      )
      let sky0 = b.let_v3(proc_sky.mix(plate_sky, has_day_tex))

      // Skathi atmospheric weather grading on sky
      let sky_luma = b.let_f(
        sky0
        .x()
        .mul(b.f(0.299))
        .add(sky0.y().mul(b.f(0.587)))
        .add(sky0.z().mul(b.f(0.114))),
      )
      let sky_grey = b.let_v3(
        b.vec3(
          sky_luma.mul(b.f(0.82)),
          sky_luma.mul(b.f(0.80)),
          sky_luma.mul(b.f(0.98)),
        ),
      )
      let dusk_tint = b.let_v3(
        b
        .v3(0.28, 0.22, 0.48)
        .mix(b.v3(0.98, 0.62, 0.56), uv.y().smoothstep(b.f(0.12), b.f(0.58))),
      )
      let sky_tw = b.let_v3(sky0.mix(dusk_tint, twilight.mul(b.f(0.42))))
      let sky_ov = b.let_v3(
        sky_tw
        .mix(sky_grey, overcast.mul(b.f(0.55)))
        .scale(
          b
          .f(1.0)
          .sub(overcast.mul(b.f(0.18)))
          .sub(storm_amt.mul(b.f(0.48)))
          .max(b.f(0.18)),
        ),
      )
      // Wintry powdery periwinkle-lavender sky tint during Snow (matching weather2.png)
      let snow_sky_col = b.let_v3(
        b
        .v3(0.76, 0.78, 0.90)
        .scale(
          b
          .f(0.52)
          .add(t_day.mul(b.f(0.48)))
          .mul(b.f(1.0).sub(t_night.mul(b.f(0.65)))),
        ),
      )
      let sky_graded = b.let_v3(
        sky_ov.mix(snow_sky_col, snow_amt.mul(b.f(0.42))),
      )

      // Subtle sun glow on clear days & stars on clear nights
      let sun_pos = b.let_v2(b.vec2(b.f(0.74).mul(aspect), sun_y))
      let sun_dist = b.let_f(p.sub(sun_pos).length())
      let clear_vis = b.let_f(
        b
        .f(1.0)
        .sub(overcast.mul(b.f(0.85)))
        .mul(b.f(1.0).sub(storm_amt.mul(b.f(0.85)))),
      )
      let sun_glow = b.let_f(
        sun_dist
        .mul(b.f(-3.4))
        .exp()
        .mul(b.f(0.32))
        .add(sun_dist.mul(b.f(-11.0)).exp().mul(b.f(0.20)))
        .mul(t_day.max(twilight.mul(b.f(0.7))))
        .mul(clear_vis),
      )
      let star_cell = b.let_v2(
        b.vec2(
          px.x().div(b.f(7.0).mul(scale)).floor(),
          px.y().div(b.f(7.0).mul(scale)).floor(),
        ),
      )
      let star_h = b.let_f(b.hash21(star_cell))
      let star_on = b.let_f(star_h.step(b.f(0.988)))
      let star_tw = b.let_f(
        t
        .mul(b.f(1.5).add(star_h.mul(b.f(2.2))))
        .add(star_h.mul(b.f(41.0)))
        .sin()
        .mul(b.f(0.42))
        .add(b.f(0.58)),
      )
      let star_amt = b.let_f(
        star_on
        .mul(star_tw)
        .mul(t_night)
        .mul(clear_vis)
        .mul(b.f(1.0).sub(uv.y().smoothstep(b.f(0.10), b.f(0.42)))),
      )
      let sky_cel = b.let_v3(
        sky_graded
        .add(accent.scale(sun_glow))
        .add(b.v3(0.92, 0.90, 1.0).scale(star_amt.mul(b.f(0.85))))
        .clamp01(),
      )

      // 2. Synchronized Storm Lightning Bolt & Violet Sky Flash (weather1.png!)
      let (bolt_flash, bolt_x01, bolt_seed, bolt_age) = eval_lightning(
        b, t, storm_amt,
      )
      let bolt_x = b.let_f(bolt_x01.mul(aspect))
      let bolt_len = b.let_f(
        b.f(0.38).add(b.hash21(b.vec2(bolt_seed, b.f(2.0))).mul(b.f(0.10))),
      )
      let along = b.let_f(
        p.y().sub(b.f(0.04)).div(bolt_len).clamp(b.f(0.0), b.f(1.0)),
      )
      let jag1 = b.let_f(
        b
        .value_noise(b.vec2(p.y().mul(b.f(14.0)), bolt_seed.mul(b.f(13.7))))
        .sub(b.f(0.5))
        .mul(b.f(0.095)),
      )
      let jag2 = b.let_f(
        b
        .value_noise(
          b.vec2(p.y().mul(b.f(46.0)), bolt_seed.add(b.f(4.0)).mul(b.f(13.7))),
        )
        .sub(b.f(0.5))
        .mul(b.f(0.026)),
      )
      let lane = b.let_f(
        p
        .x()
        .sub(bolt_x)
        .sub(jag1)
        .sub(jag2)
        .sub(along.sub(b.f(0.5)).mul(b.f(0.055)))
        .abs(),
      )
      let in_bolt = b.let_f(
        p
        .y()
        .smoothstep(b.f(0.02), b.f(0.08))
        .mul(
          b
          .f(1.0)
          .sub(
            p.y().smoothstep(b.f(0.05).add(bolt_len), b.f(0.11).add(bolt_len)),
          ),
        ),
      )
      // Forked side branch descending right-downward like weather1.png
      let branch_y = b.let_f(b.f(0.05).add(bolt_len.mul(b.f(0.42))))
      let branch_jag = b.let_f(
        b
        .value_noise(
          b.vec2(p.y().mul(b.f(28.0)), bolt_seed.add(b.f(9.0)).mul(b.f(13.7))),
        )
        .sub(b.f(0.5))
        .mul(b.f(0.032)),
      )
      let branch_lane = b.let_f(
        p
        .x()
        .sub(bolt_x)
        .sub(p.y().sub(branch_y).mul(b.f(0.62)))
        .sub(branch_jag)
        .abs(),
      )
      let in_branch = b.let_f(
        p
        .y()
        .smoothstep(branch_y.sub(b.f(0.01)), branch_y.add(b.f(0.025)))
        .mul(
          b
          .f(1.0)
          .sub(
            p
            .y()
            .smoothstep(
              branch_y.add(bolt_len.mul(b.f(0.24))),
              branch_y.add(bolt_len.mul(b.f(0.44))),
            ),
          ),
        ),
      )
      let bolt_vis = b.let_f(
        b
        .f(0.55)
        .sub(bolt_age)
        .step(b.f(0.0))
        .mul(bolt_age.step(b.f(0.0)))
        .mul(bolt_flash.mul(b.f(2.6)).clamp(b.f(0.0), b.f(1.0))),
      )
      let bolt_core = b.let_f(
        lane
        .mul(b.f(-520.0))
        .exp()
        .mul(in_bolt)
        .max(branch_lane.mul(b.f(-680.0)).exp().mul(in_branch).mul(b.f(0.62))),
      )
      let bolt_halo = b.let_f(
        lane
        .mul(b.f(-46.0))
        .exp()
        .mul(in_bolt)
        .max(branch_lane.mul(b.f(-68.0)).exp().mul(in_branch).mul(b.f(0.52))),
      )
      let bolt_near_x = b.let_f(p.x().sub(bolt_x).abs().mul(b.f(-2.4)).exp())
      let sky_with_bolt = b.let_v3(
        sky_cel
        .add(
          b
          .v3(0.64, 0.56, 0.96)
          .scale(bolt_flash.mul(b.f(0.24).add(bolt_near_x.mul(b.f(0.32))))),
        )
        .add(
          b.v3(0.84, 0.78, 1.0).scale(bolt_halo.mul(bolt_vis).mul(b.f(0.68))),
        )
        .mix(
          b.v3(0.99, 0.97, 1.0),
          bolt_core.mul(bolt_vis).clamp(b.f(0.0), b.f(1.0)),
        )
        .clamp01(),
      )

      // 3. Alpine Mountain Landscape (real u_tex1 / u_tex3 plates + procedural fallback)
      let land_day_s = b.let_v4(b.texture_at(1, p_uv))
      let land_night_s = b.let_v4(b.texture_at(3, p_uv))
      let land_night_w = b.let_f(
        t_night.max(storm_amt.mul(b.f(0.35))).mul(has_night_tex),
      )
      let plate_land_rgb = b.let_v3(
        land_day_s.rgb().mix(land_night_s.rgb(), land_night_w),
      )
      let plate_land_a = b.let_f(
        land_day_s.w().mix(land_night_s.w(), land_night_w),
      )

      // Crisp procedural alpine fallback when textures are absent (Headless/CI)
      let r_far_n = b.let_f(
        b.fbm(b.vec2(uv.x().mul(b.f(3.2)).add(b.f(1.1)), b.f(0.6)), octaves=3),
      )
      let r_far_y = b.let_f(
        b
        .f(0.46)
        .sub(r_far_n.mul(b.f(0.18)))
        .add(uv.x().sub(b.f(0.36)).abs().mul(b.f(0.12))),
      )
      let proc_far_m = b.let_f(
        uv.y().smoothstep(r_far_y.sub(b.f(0.005)), r_far_y.add(b.f(0.005))),
      )
      let r_near_n = b.let_f(
        b.fbm(b.vec2(uv.x().mul(b.f(5.0)).add(b.f(4.3)), b.f(1.8)), octaves=3),
      )
      let r_near_y = b.let_f(b.f(0.66).sub(r_near_n.mul(b.f(0.14))))
      let proc_near_m = b.let_f(
        uv.y().smoothstep(r_near_y.sub(b.f(0.005)), r_near_y.add(b.f(0.005))),
      )
      let proc_land_rgb = b.let_v3(
        b
        .v3(0.44, 0.43, 0.62)
        .mix(b.v3(0.24, 0.22, 0.36), proc_near_m)
        .scale(b.f(0.45).add(t_day.mul(b.f(0.55)))),
      )
      let proc_land_a = b.let_f(proc_far_m.max(proc_near_m))

      let raw_land_rgb = b.let_v3(
        proc_land_rgb.mix(plate_land_rgb, has_day_tex),
      )
      let land_a = b.let_f(proc_land_a.mix(plate_land_a, has_day_tex))

      // Grade mountains exactly like Skathi's land.slang
      let land_luma = b.let_f(
        raw_land_rgb
        .x()
        .mul(b.f(0.299))
        .add(raw_land_rgb.y().mul(b.f(0.587)))
        .add(raw_land_rgb.z().mul(b.f(0.114))),
      )
      let far_fade = b.let_f(
        b.f(1.0).sub(uv.y().smoothstep(b.f(0.30), b.f(0.85))),
      )
      let land_grey = b.let_v3(
        b.vec3(
          land_luma.mul(b.f(0.84)),
          land_luma.mul(b.f(0.82)),
          land_luma.mul(b.f(0.98)),
        ),
      )
      let land_ov = b.let_v3(
        raw_land_rgb
        .mix(
          land_grey,
          overcast
          .mul(b.f(0.50))
          .add(storm_amt.mul(b.f(0.28)))
          .clamp(b.f(0.0), b.f(0.9)),
        )
        .scale(
          b
          .f(1.0)
          .sub(overcast.mul(b.f(0.16)))
          .sub(storm_amt.mul(b.f(0.46)))
          .max(b.f(0.20)),
        ),
      )
      // Snow whitening across alpine ridges & slopes (weather2.png!)
      let snow_drift = b.let_f(
        b
        .fbm(b.vec2(p.x().mul(b.f(8.0)), p.y().mul(b.f(12.0))), octaves=2)
        .sub(b.f(0.5)),
      )
      let settled = b.let_f(
        land_luma
        .sub(b.f(0.20))
        .mul(b.f(2.2))
        .add(snow_drift.mul(b.f(0.75)))
        .add(far_fade.mul(b.f(0.35)))
        .clamp(b.f(0.0), b.f(1.0)),
      )
      let snow_land_col = b.let_v3(
        b.v3(0.92, 0.93, 1.0).mix(b.v3(0.38, 0.40, 0.56), t_night),
      )
      let land_snowed = b.let_v3(
        land_ov.mix(
          snow_land_col,
          snow_amt.mul(b.f(0.28).add(settled.mul(b.f(0.60)))),
        ),
      )
      // Lightning mountain rim glow + subtle dark bottom anchor
      let land_lit = b.let_v3(
        land_snowed
        .add(
          b
          .v3(0.74, 0.70, 1.0)
          .scale(
            bolt_flash
            .mul(b.f(0.14).add(bolt_near_x.mul(b.f(0.36))))
            .mul(b.f(0.42).add(far_fade.mul(b.f(0.58)))),
          ),
        )
        .mix(
          b.v3(0.09, 0.07, 0.18),
          uv.y().smoothstep(b.f(0.82), b.f(1.06)).mul(b.f(0.34)),
        )
        .clamp01(),
      )
      let scene_base = b.let_v3(sky_with_bolt.mix(land_lit, land_a))

      // 4. Crisp 1:1 Physical-Pixel GPU Precipitation (3 rain layers / 4 snow layers)
      let q = b.let_f(b.quality())
      let detail_k = b.let_f(q.sub(b.f(1.5)).select(b.f(0.35), b.f(1.0)))

      let r0 = eval_rain_layer(b, px, t, scale, rain_amt, 0.0, 0.0)
      let r1 = eval_rain_layer(b, px, t, scale, rain_amt, 0.5, 19.0)
      let r2 = eval_rain_layer(b, px, t, scale, rain_amt, 1.0, 41.0)
      let rain_mask = b.let_f(
        r0
        .max(r1)
        .max(r2)
        .mul(b.f(1.0).add(bolt_flash.mul(b.f(1.4))))
        .mul(detail_k)
        .clamp(b.f(0.0), b.f(0.92)),
      )
      let rain_sheet = b.let_f(
        rain_amt
        .mul(rain_amt)
        .mul(b.f(0.09))
        .mul(uv.y().smoothstep(b.f(0.10), b.f(1.0))),
      )

      let s0 = eval_snow_layer(b, px, t, scale, snow_amt, 0.0, 11.0)
      let s1 = eval_snow_layer(b, px, t, scale, snow_amt, 0.33, 37.0)
      let s2 = eval_snow_layer(b, px, t, scale, snow_amt, 0.67, 67.0)
      let s3 = eval_snow_layer(b, px, t, scale, snow_amt, 1.0, 103.0)
      let snow_mask = b.let_f(
        s0.max(s1).max(s2).max(s3).mul(detail_k).clamp(b.f(0.0), b.f(0.96)),
      )

      let rain_rgb = b.let_v3(
        b
        .v3(0.82, 0.80, 0.98)
        .mix(b.v3(0.98, 0.97, 1.0), bolt_flash.clamp(b.f(0.0), b.f(1.0))),
      )
      let final_rgb = b.let_v3(
        scene_base
        .mix(
          rain_rgb,
          rain_mask
          .add(rain_sheet.mul(b.f(1.0).sub(rain_mask)))
          .clamp(b.f(0.0), b.f(0.94)),
        )
        .mix(b.v3(0.99, 0.99, 1.0), snow_mask)
        .clamp01(),
      )
      b.rgba(final_rgb, b.f(1.0))
    },
  )
}

///|
/// Droplet lens lighting matching Skathi `pane.slang` (`glint * 0.88 + caustic * 0.34 - rim * 0.34`).
fn eval_drop_lighting(
  b : @ui_shader.ShaderBuilder,
  d : @ui_shader.V2Expr,
  r : @ui_shader.FExpr,
) -> @ui_shader.FExpr {
  let rim = b.let_f(
    r
    .smoothstep(b.f(0.50), b.f(0.95))
    .mul(
      b
      .f(0.60)
      .add(d.y().neg().add(b.f(0.30)).clamp(b.f(0.0), b.f(1.0)).mul(b.f(0.40))),
    ),
  )
  let g_off = b.let_v2(d.sub(b.v2(-0.35, -0.42)))
  let glint = b.let_f(g_off.dot(g_off).mul(b.f(-22.0)).exp())
  let c_off = b.let_v2(d.sub(b.v2(0.08, 0.50)))
  let caustic = b.let_f(
    c_off
    .dot(c_off)
    .mul(b.f(-7.0))
    .exp()
    .mul(b.f(1.0).sub(r.smoothstep(b.f(0.75), b.f(1.0)))),
  )
  b.let_f(
    glint.mul(b.f(0.88)).add(caustic.mul(b.f(0.34))).sub(rim.mul(b.f(0.34))),
  )
}

///|
/// Single layer of glossy beaded raindrops sitting on the glass pane (`pane.slang` `bead()`).
/// Returns `(bend_x, bend_y, mask, glint)`.
fn eval_bead_layer(
  b : @ui_shader.ShaderBuilder,
  w : @ui_shader.V2Expr,
  t : @ui_shader.FExpr,
  scale : @ui_shader.FExpr,
  cell_px : Float,
  seed_f : Float,
  amount : @ui_shader.FExpr,
) -> (@ui_shader.FExpr, @ui_shader.FExpr, @ui_shader.FExpr, @ui_shader.FExpr) {
  let cell = b.let_f(b.f(cell_px).mul(scale))
  let id = b.let_v2(b.vec2(w.x().div(cell).floor(), w.y().div(cell).floor()))
  let id_s = b.let_v2(id.add(b.v2(seed_f, seed_f * (0.63 : Float))))
  let hx = b.let_f(b.hash21(id_s))
  let hy = b.let_f(b.hash21(id_s.add(b.v2(19.7, 7.3))))
  let h3 = b.let_f(b.hash21(id_s.add(b.v2(9.1, 23.4))))
  let centre = b.let_v2(
    b.vec2(
      id.x().add(b.f(0.28)).add(hx.mul(b.f(0.44))).mul(cell),
      id.y().add(b.f(0.28)).add(hy.mul(b.f(0.44))).mul(cell),
    ),
  )
  let phase = b.let_f(
    t.mul(b.f(0.05).add(h3.mul(b.f(0.05)))).add(hx.mul(b.f(7.0))).fract(),
  )
  let life = b.let_f(
    phase
    .smoothstep(b.f(0.0), b.f(0.02))
    .mul(b.f(1.0).sub(phase.smoothstep(b.f(0.58), b.f(1.0)))),
  )
  let h_pres = b.let_f(b.hash21(id_s.add(b.v2(3.3, 11.7))))
  let present = b.let_f(
    amount
    .sub(h_pres)
    .smoothstep(b.f(0.0), b.f(0.14))
    .mul(amount.smoothstep(b.f(0.0), b.f(0.18))),
  )
  let radius = b.let_f(
    b
    .f(0.9)
    .add(b.f(0.32 * cell_px).mul(h3).mul(h3))
    .mul(scale)
    .mul(b.f(0.62).add(life.mul(b.f(0.38)))),
  )
  let d = b.let_v2(
    b.vec2(
      w.x().sub(centre.x()).div(radius.max(b.f(0.5))),
      w.y().sub(centre.y()).div(radius.max(b.f(0.5))),
    ),
  )
  let r = b.let_f(d.length())
  let mask = b.let_f(
    b.f(1.0).sub(r.smoothstep(b.f(0.78), b.f(1.0))).mul(life).mul(present),
  )
  let bend_k = b.let_f(radius.mul(b.f(2.6)).add(b.f(5.0).mul(scale)))
  let bend_x = b.let_f(d.x().neg().mul(bend_k))
  let bend_y = b.let_f(d.y().neg().mul(bend_k))
  let lit = eval_drop_lighting(b, d, r)
  (bend_x, bend_y, mask, b.let_f(lit.mul(mask)))
}

///|
/// Real GPU Frosted, Raindrop-Refracting & Snow-Capped Glass Card Shader (`weather_glass_pane`)
/// faithfully replicating Skathi's `pane.slang` on Kaguya's Kind 12 D3D11 pipeline.
///
/// Samples BOTH:
/// - `u_backdrop`: Dual Kawase blurred backdrop behind the card
/// - `u_raw_backdrop`: sharp backdrop refracted through every beaded & running raindrop lens
/// - `u_tex0`: real tiling crystalline frost mask (`frost.jpg`)
/// - `u_tex1`: real tiling condensation normal map (`glass-normal.png`)
///
/// Uniform slots:
/// - `slot 0`: `rain_amount` (`0..1`) — smoothly beads & slides refractive raindrops on the glass
/// - `slot 1`: `snow_amount` (`0..1`) — smoothly grows/melts crystalline edge frost & top snow cap
/// - `slot 2`: `storm_amount` (`0..1`) — smoothly fades storm lightning rim flash
/// - `slot 3`: `daylight` (`-1.0` night .. `0.0` dawn/dusk .. `1.0` day)
/// - `slot 4`: `live` animation speed (`0.0` sleeps at 0Hz, `1.0` animates drops/sparkles/transitions)
/// - `slot 5`: per-panel spatial seed offset so every card has unique droplets & frost crystals
/// - `slot 6`: glass tint density (`0..1`, default `0.16`)
/// - `slot 7`: `1.0` when real `frost.jpg` & `glass-normal.png` are bound, `0.0` procedural fallback
pub fn weather_glass_pane_effect() -> @ui_shader.EffectDef {
  @ui_shader.define_effect(
    "weather_glass_pane",
    caps=@ui_shader.EffectCaps::of(backdrop=true, raw_backdrop=true, textures=2),
    clock=@ui_shader.EffectClock::continuous(speed_slot=4),
    shade=fn(b) {
      let uv = b.let_v2(b.local_uv())
      let px = b.let_v2(b.px())
      let size = b.let_v2(b.size())
      let scale = b.let_f(b.scale().max(b.f(0.5)))
      let sd = b.let_f(b.sd())
      let q_tier = b.let_f(b.quality())

      let rain = b.let_f(b.param(0).clamp(b.f(0.0), b.f(1.0)))
      let snow = b.let_f(b.param(1).clamp(b.f(0.0), b.f(1.0)))
      let storm = b.let_f(b.param(2).clamp(b.f(0.0), b.f(1.0)))
      let daylight = b.let_f(b.param(3).clamp(b.f(-1.0), b.f(1.0)))
      let live = b.let_f(b.param(4).clamp(b.f(0.0), b.f(2.0)))
      let panel_seed = b.let_f(b.param(5))
      let tint_k = b.let_f(
        b.param(6).select(b.param(6).clamp(b.f(0.0), b.f(0.6)), b.f(0.16)),
      )
      let has_tex = b.let_f(b.param(7).step(b.f(0.5)))
      let t_night = b.let_f(
        b.f(1.0).sub(daylight.smoothstep(b.f(-0.55), b.f(-0.05))),
      )
      let t = b.let_f(b.time().mul(live.max(b.f(0.0))))

      // Panel-offset pixel coordinates so every glass card gets unique droplets & crystals
      let w = b.let_v2(
        b.vec2(px.x().add(panel_seed), px.y().add(panel_seed.mul(b.f(0.73)))),
      )

      // 1. Rounded-bevel edge refraction into Dual Kawase blurred backdrop
      let bev_n3 = b.let_v3(b.bevel_normal(sd, b.f(16.0).mul(scale)))
      let nxy = b.let_v2(b.vec2(bev_n3.x(), bev_n3.y()))
      let bevel = b.let_f(
        b
        .f(1.0)
        .sub(sd.neg().div(b.f(16.0).mul(scale)).clamp(b.f(0.0), b.f(1.0))),
      )
      let bev_px = b.let_f(bevel.mul(bevel).mul(b.f(10.0)).mul(scale))
      let frosted_uv = b.let_v2(
        b.vec2(
          uv.x().add(nxy.x().mul(bev_px).div(size.x().max(b.f(1.0)))),
          uv.y().add(nxy.y().mul(bev_px).div(size.y().max(b.f(1.0)))),
        ),
      )
      let frosted = b.let_v4(b.backdrop_at(frosted_uv))

      // 2. Glossy Beaded & Running Raindrops (weather1.png!)
      let (bx1, by1, bm1, bg1) = eval_bead_layer(
        b,
        w,
        t,
        scale,
        26.0,
        0.0,
        rain.mul(b.f(0.62)),
      )
      let (bx2, by2, bm2, bg2) = eval_bead_layer(
        b,
        w,
        t.mul(b.f(1.3)),
        scale,
        12.0,
        41.0,
        rain.mul(b.f(0.48)),
      )
      let inv_bm1 = b.let_f(b.f(1.0).sub(bm1))
      let bend_x0 = b.let_f(bx1.mul(bm1).add(bx2.mul(bm2).mul(inv_bm1)))
      let bend_y0 = b.let_f(by1.mul(bm1).add(by2.mul(bm2).mul(inv_bm1)))
      let wet0 = b.let_f(bm1.max(bm2))
      let glint0 = b.let_f(bg1.add(bg2.mul(inv_bm1)))

      // Running raindrop column + wiped clear trail behind it (`pane.slang` lines 88-114)
      let col_w = b.let_f(b.f(40.0).mul(scale))
      let col = b.let_f(w.x().div(col_w).floor())
      let hc = b.let_f(b.hash21(b.vec2(col, b.f(77.0))))
      let runs = b.let_f(
        rain
        .mul(b.f(0.75))
        .sub(hc)
        .smoothstep(b.f(0.0), b.f(0.14))
        .mul(rain.smoothstep(b.f(0.0), b.f(0.18))),
      )
      let track_h = b.let_f(b.f(960.0).mul(scale))
      let prog = b.let_f(
        t
        .mul(b.f(0.05).add(b.hash21(b.vec2(col, b.f(5.0))).mul(b.f(0.07))))
        .add(hc.mul(b.f(13.0)))
        .fract(),
      )
      let stutter = b.let_f(
        prog.add(
          prog.mul(b.f(37.0)).add(hc.mul(b.f(20.0))).sin().mul(b.f(0.015)),
        ),
      )
      let run_y = b.let_f(stutter.mul(track_h).sub(b.f(110.0).mul(scale)))
      let sway = b.let_f(
        w
        .y()
        .mul(b.f(0.021))
        .div(scale)
        .add(hc.mul(b.f(30.0)))
        .sin()
        .mul(b.f(5.0))
        .mul(scale),
      )
      let run_x = b.let_f(
        col
        .add(b.f(0.30))
        .add(b.hash21(b.vec2(col, b.f(2.0))).mul(b.f(0.40)))
        .mul(col_w)
        .add(sway),
      )
      let rx = b.let_f(
        b.f(4.0).add(b.hash21(b.vec2(col, b.f(8.0))).mul(b.f(3.0))).mul(scale),
      )
      let rd = b.let_v2(
        b.vec2(
          w.x().sub(run_x).div(rx.max(b.f(0.5))),
          w.y().sub(run_y).mul(b.f(0.75)).div(rx.max(b.f(0.5))),
        ),
      )
      let rr = b.let_f(rd.length())
      let runner = b.let_f(
        b.f(1.0).sub(rr.smoothstep(b.f(0.78), b.f(1.0))).mul(runs),
      )
      let behind = b.let_f(run_y.sub(w.y()))
      let trail = b.let_f(
        runs
        .mul(behind.step(b.f(0.0)))
        .mul(b.f(1.0).sub(behind.smoothstep(b.f(0.0), b.f(220.0).mul(scale))))
        .mul(
          b
          .f(1.0)
          .sub(
            w
            .x()
            .sub(run_x)
            .abs()
            .smoothstep(rx.mul(b.f(0.35)), rx.mul(b.f(0.85))),
          ),
        ),
      )
      let wipe = b.let_f(trail.mul(b.f(0.78)))
      let run_bend_k = b.let_f(rx.mul(b.f(2.6)).add(b.f(5.0).mul(scale)))
      let bend_x = b.let_f(bend_x0.mix(rd.x().neg().mul(run_bend_k), runner))
      let bend_y = b.let_f(bend_y0.mix(rd.y().neg().mul(run_bend_k), runner))
      let wet = b.let_f(wet0.max(runner))
      let run_lit = eval_drop_lighting(b, rd, rr)
      let glint = b.let_f(glint0.mix(run_lit, runner))

      // Refract sharp backdrop through water lenses + clear trail
      let sharp_uv = b.let_v2(
        b.vec2(
          uv.x().add(bend_x.div(size.x().max(b.f(1.0)))),
          uv.y().add(bend_y.div(size.y().max(b.f(1.0)))),
        ),
      )
      let clear_bg = b.let_v4(b.raw_backdrop_at(sharp_uv))
      let raw_here = b.let_v4(b.raw_backdrop_at(uv))
      let glass0 = b.let_v3(
        frosted
        .rgb()
        .mix(raw_here.rgb().scale(b.f(0.94)), wipe.mul(b.f(1.0).sub(wet)))
        .mix(clear_bg.rgb().scale(b.f(1.08)), wet),
      )

      // Subtle translucent glass body tint (adapts smoothly across Day/Dusk/Night & Snow)
      let base_body = b.let_v3(
        b
        .v3(0.14, 0.11, 0.26)
        .mix(b.v3(0.08, 0.06, 0.18), t_night.mul(b.f(0.55))),
      )
      let snow_body = b.let_v3(
        b
        .v3(0.68, 0.70, 0.84)
        .mix(b.v3(0.36, 0.38, 0.56), t_night.mul(b.f(0.65))),
      )
      let body_tint = b.let_v3(base_body.mix(snow_body, snow.mul(b.f(0.45))))
      let glass_tinted = b.let_v3(
        glass0.mix(body_tint, tint_k.mul(b.f(1.0).sub(wet.mul(b.f(0.65))))),
      )

      // Condensation micro-mist normal map (`u_tex1`: glass-normal.png)
      let cond_uv = b.let_v2(
        b.vec2(
          w.x().div(b.f(560.0).mul(scale)),
          w.y().div(b.f(560.0).mul(scale)),
        ),
      )
      let cond_tex = b.let_v4(b.texture_at(1, cond_uv))
      let slope_x = b.let_f(
        cond_tex.x().sub(b.f(0.5)).mul(b.f(2.0)).mul(has_tex),
      )
      let slope_y = b.let_f(
        cond_tex.y().sub(b.f(0.5)).mul(b.f(2.0)).mul(has_tex),
      )
      let tilt = b.let_f(slope_x.mul(b.f(-0.6)).add(slope_y.mul(b.f(-0.8))))
      let mist = b.let_f(
        rain
        .mul(b.f(1.5))
        .add(snow.mul(b.f(0.5)))
        .clamp(b.f(0.0), b.f(1.0))
        .mul(b.f(1.0).sub(wet))
        .mul(b.f(1.0).sub(wipe)),
      )
      let fine_mist = b.let_f(
        tilt
        .mul(b.f(0.09))
        .add(
          tilt
          .mul(b.f(2.4))
          .clamp(b.f(0.0), b.f(1.0))
          .pow(b.f(3.0))
          .mul(b.f(0.28)),
        )
        .mul(mist),
      )
      let glass_wet = b.let_v3(
        glass_tinted
        .add(
          b.vec3(
            glint.mul(b.f(0.64)).add(fine_mist),
            glint.mul(b.f(0.64)).add(fine_mist),
            glint.mul(b.f(0.68)).add(fine_mist),
          ),
        )
        .clamp01(),
      )

      // 3. Creeping Crystalline Edge Frost + Top Snow Drift Cap (weather2.png!)
      let q_px = b.let_v2(b.vec2(w.x().div(scale), w.y().div(scale)))
      let crystals = b.let_f(
        b
        .fbm(q_px.scale(b.f(0.055)), octaves=2)
        .mul(b.f(0.68))
        .add(
          b
          .fbm(q_px.scale(b.f(0.21)).add(b.v2(4.0, 4.0)), octaves=2)
          .mul(b.f(0.32)),
        ),
      )
      let frost_uv = b.let_v2(
        b.vec2(q_px.x().div(b.f(520.0)), q_px.y().div(b.f(520.0))),
      )
      let frost_tex_r = b.let_f(b.texture_at(0, frost_uv).x())
      let pattern = b.let_f(crystals.mix(frost_tex_r, has_tex))
      let inward = b.let_f(sd.neg().div(scale).max(b.f(0.0)))
      let reach = b.let_f(
        b
        .f(16.0)
        .add(crystals.mul(b.f(60.0)))
        .add(pattern.mul(b.f(34.0)))
        .mul(snow),
      )
      let edge_f = b.let_f(
        b
        .f(1.0)
        .sub(inward.smoothstep(reach.mul(b.f(0.28)), reach.max(b.f(0.5)))),
      )
      let frost_amt = b.let_f(
        edge_f
        .mul(b.f(0.38).add(pattern.mul(b.f(0.92))))
        .add(edge_f.mul(edge_f).mul(b.f(0.26)))
        .clamp(b.f(0.0), b.f(1.0))
        .mul(snow),
      )
      let frost_target = b.let_v3(
        b
        .v3(0.92, 0.94, 1.0)
        .mix(b.v3(0.52, 0.55, 0.74), t_night.mul(b.f(0.60))),
      )
      let frost_col = b.let_v3(
        glass_wet.mix(frost_target, b.f(0.42).add(pattern.mul(b.f(0.42)))),
      )
      let glass_frost0 = b.let_v3(glass_wet.mix(frost_col, frost_amt))

      // Twinkling ice crystal glints inside frosted border
      let sp_cell = b.let_v2(
        b.vec2(q_px.x().div(b.f(3.0)).floor(), q_px.y().div(b.f(3.0)).floor()),
      )
      let sp_h = b.let_f(b.hash21(sp_cell))
      let sp_phase = b.let_f(
        t
        .mul(b.f(2.8))
        .add(b.hash21(sp_cell.add(b.v2(2.0, 5.0))).mul(b.f(30.0)))
        .sin()
        .mul(b.f(0.5))
        .add(b.f(0.5)),
      )
      let sparkle = b.let_f(
        sp_h.step(b.f(0.94)).mul(frost_amt).mul(sp_phase).mul(b.f(0.38)),
      )

      // Thick drifted white snow cap along the top edge of every card (`pane.slang` lines 140-147)
      let cap_h = b.let_f(
        snow
        .mul(
          b
          .f(4.5)
          .add(
            b
            .fbm(b.vec2(q_px.x().mul(b.f(0.032)), b.f(1.0)), octaves=2)
            .mul(b.f(7.5)),
          )
          .add(
            b
            .value_noise(b.vec2(q_px.x().mul(b.f(0.28)), b.f(2.0)))
            .mul(b.f(2.2)),
          ),
        )
        .mul(scale),
      )
      let cap_mask = b.let_f(
        b
        .f(1.0)
        .sub(
          px
          .y()
          .smoothstep(
            cap_h.sub(b.f(1.3).mul(scale)).max(b.f(0.0)),
            cap_h.add(b.f(0.5).mul(scale)),
          ),
        )
        .mul(snow.smoothstep(b.f(0.05), b.f(0.30))),
      )
      let cap_shade = b.let_f(
        b
        .f(0.84)
        .add(
          b
          .f(1.0)
          .sub(px.y().div(cap_h.max(b.f(1.0))))
          .clamp(b.f(0.0), b.f(1.0))
          .mul(b.f(0.16)),
        ),
      )
      let under_shadow = b.let_f(
        b
        .f(1.0)
        .sub(px.y().smoothstep(cap_h, cap_h.add(b.f(5.5).mul(scale))))
        .mul(b.f(1.0).sub(cap_mask)),
      )
      let cap_rgb = b.let_v3(
        b
        .v3(0.97, 0.98, 1.0)
        .mix(b.v3(0.56, 0.58, 0.76), t_night.mul(b.f(0.55))),
      )
      let glass_snowed = b.let_v3(
        glass_frost0
        .add(b.vec3(sparkle, sparkle, sparkle))
        .scale(b.f(1.0).sub(under_shadow.mul(b.f(0.18)).mul(snow)))
        .mix(cap_rgb.scale(cap_shade), cap_mask),
      )

      // 4. Crisp Luminous Bevel Rim + Synchronized Storm Lightning Highlight
      let (bolt_flash, bolt_x01, _, _) = eval_lightning(b, t, storm)
      let rim_line = b.let_f(
        b
        .f(1.0)
        .add(sd.div(b.f(1.8).mul(scale)))
        .clamp(b.f(0.0), b.f(1.0))
        .pow(b.f(2.0)),
      )
      let facing = b.let_f(
        nxy
        .x()
        .mul(b.f(-0.55))
        .add(nxy.y().mul(b.f(-0.83)))
        .clamp(b.f(0.0), b.f(1.0)),
      )
      let near_bolt = b.let_f(uv.x().sub(bolt_x01).abs().mul(b.f(-3.0)).exp())
      let rim_light = b.let_f(
        rim_line
        .mul(b.f(0.14).add(facing.mul(b.f(0.32))))
        .add(bolt_flash.mul(b.f(0.09).add(near_bolt.mul(b.f(0.18)))))
        .add(bolt_flash.mul(rim_line).mul(b.f(0.85))),
      )
      let full_rgb = b.let_v3(
        glass_snowed.add(b.v3(0.90, 0.88, 1.0).scale(rim_light)).clamp01(),
      )

      // EffectQuality::Minimal graceful fast flat-tinted fallback
      let minimal_flag = b.let_f(q_tier.sub(b.f(1.5)))
      let min_col = b.let_v3(
        b
        .v3(0.17, 0.14, 0.30)
        .mix(b.v3(0.72, 0.75, 0.88), snow.mul(b.f(0.55)))
        .add(b.v3(0.85, 0.85, 1.0).scale(rim_line.mul(b.f(0.28))))
        .clamp01(),
      )
      let out_rgb = b.vec3(
        minimal_flag.select(min_col.x(), full_rgb.x()),
        minimal_flag.select(min_col.y(), full_rgb.y()),
        minimal_flag.select(min_col.z(), full_rgb.z()),
      )
      b.rgba(out_rgb, b.f(0.97))
    },
  )
}

///|
/// Deep violet-indigo European/regional night-map & glowing magenta-purple precipitation radar
/// shader (matching `weather1.png`, `weather2.png`, and Skathi's `nightmap.slang` + `radar.slang`).
///
/// Uniform slots:
/// - `slot 0`: advection speed (`0.0` pauses at 0Hz, `1.0` active)
/// - `slot 1`: precipitation intensity (`0..1`)
/// - `slot 2`: regional map seed offset per city
pub fn rain_radar_effect() -> @ui_shader.EffectDef {
  @ui_shader.define_effect(
    "rain_radar",
    caps=@ui_shader.EffectCaps::of(),
    clock=@ui_shader.EffectClock::continuous(speed_slot=0),
    shade=fn(b) {
      let p = b.let_v2(b.centered())
      let uv = b.let_v2(b.local_uv())
      let speed = b.let_f(b.param(0).clamp(b.f(0.0), b.f(4.0)))
      let t = b.let_f(b.time().mul(speed.max(b.f(0.0))))
      let intensity = b.let_f(b.param(1).clamp(b.f(0.10), b.f(1.0)))
      let seed = b.let_f(b.param(2))

      // 1. Midnight violet-indigo night map (`#110c2a` ocean, `#241a4c` landmass, `#b0a2ff` contours)
      let r = b.let_f(p.length())
      let ocean = b.let_v3(
        b
        .v3(0.075, 0.055, 0.185)
        .mix(b.v3(0.048, 0.036, 0.130), r.clamp(b.f(0.0), b.f(1.0))),
      )
      let land_p = b.let_v2(
        b.vec2(
          p.x().mul(b.f(1.65)).add(seed.mul(b.f(1.3))).add(b.f(0.42)),
          p.y().mul(b.f(1.65)).sub(seed.mul(b.f(0.7))).sub(b.f(0.18)),
        ),
      )
      let land_n = b.let_f(b.fbm(land_p, octaves=3))
      let land_mask = b.let_f(land_n.smoothstep(b.f(0.44), b.f(0.50)))
      let coast = b.let_f(
        b
        .f(1.0)
        .sub(land_n.sub(b.f(0.47)).abs().smoothstep(b.f(0.003), b.f(0.018))),
      )
      // Fine regional road/border web inside landmasses
      let road_n = b.let_f(
        b.value_noise(
          b.vec2(
            land_p.x().mul(b.f(5.2)).add(b.f(3.1)),
            land_p.y().mul(b.f(5.2)).sub(b.f(2.4)),
          ),
        ),
      )
      let road_line = b.let_f(
        b
        .f(1.0)
        .sub(road_n.sub(b.f(0.50)).abs().smoothstep(b.f(0.005), b.f(0.025)))
        .mul(land_mask)
        .mul(b.f(0.24)),
      )
      // Subtle cartographic graticule lines
      let gx = b.let_f(
        uv
        .x()
        .mul(b.f(6.0))
        .fract()
        .sub(b.f(0.5))
        .abs()
        .smoothstep(b.f(0.48), b.f(0.50)),
      )
      let gy = b.let_f(
        uv
        .y()
        .mul(b.f(4.0))
        .fract()
        .sub(b.f(0.5))
        .abs()
        .smoothstep(b.f(0.48), b.f(0.50)),
      )
      let map_base = b.let_v3(
        ocean
        .mix(b.v3(0.16, 0.115, 0.34), land_mask.mul(b.f(0.88)))
        .add(b.v3(0.62, 0.56, 0.96).scale(coast.mul(b.f(0.32)).add(road_line)))
        .add(b.v3(0.48, 0.44, 0.80).scale(gx.max(gy).mul(b.f(0.07))))
        .clamp01(),
      )

      // 2. Glowing Blue -> Violet -> Magenta-Pink Precipitation Cells (`radar.slang`)
      let rain_p = b.let_v2(
        b.vec2(
          p.x().mul(b.f(2.2)).add(t.mul(b.f(0.12))).add(seed.mul(b.f(2.9))),
          p.y().mul(b.f(2.2)).sub(t.mul(b.f(0.06))).add(seed.mul(b.f(1.7))),
        ),
      )
      let n_lo = b.let_f(b.fbm(rain_p, octaves=3))
      let n_hi = b.let_f(
        b.fbm(
          b.vec2(
            rain_p.x().mul(b.f(2.7)).add(b.f(5.0)),
            rain_p.y().mul(b.f(2.7)).sub(b.f(2.1)),
          ),
          octaves=2,
        ),
      )
      let raw_cell = b.let_f(n_lo.mul(b.f(0.75)).add(n_hi.mul(b.f(0.25))))
      let thresh = b.let_f(b.f(0.64).mix(b.f(0.42), intensity))
      let rain_s = b.let_f(
        raw_cell
        .smoothstep(thresh, thresh.add(b.f(0.26)))
        .mul(b.f(0.45).add(intensity.mul(b.f(0.65))))
        .clamp(b.f(0.0), b.f(1.0)),
      )
      // Skathi color ramp: electric blue (#5c85ff) -> violet (#996bff) -> bright pink (#ff75d1)
      let c_blue = b.v3(0.36, 0.52, 1.0)
      let c_violet = b.v3(0.62, 0.42, 1.0)
      let c_pink = b.v3(1.0, 0.46, 0.84)
      let cell_col = b.let_v3(
        c_blue
        .mix(c_violet, rain_s.smoothstep(b.f(0.20), b.f(0.55)))
        .mix(c_pink, rain_s.smoothstep(b.f(0.58), b.f(0.92))),
      )
      let cell_glow = b.let_f(
        raw_cell
        .smoothstep(thresh.sub(b.f(0.10)), thresh.add(b.f(0.12)))
        .mul(b.f(0.30)),
      )
      let with_rain = b.let_v3(
        map_base
        .add(c_violet.scale(cell_glow.mul(intensity)))
        .mix(cell_col, rain_s.smoothstep(b.f(0.02), b.f(0.24)).mul(b.f(0.86)))
        .clamp01(),
      )

      // 3. Pulsing Blue User Location Dot with Crisp White Ring (exact weather1.png / weather2.png)
      let pulse_r = b.let_f(
        t.mul(b.f(0.42)).fract().mul(b.f(0.18)).add(b.f(0.06)),
      )
      let pulse_halo = b.let_f(
        b
        .f(1.0)
        .sub(r.smoothstep(pulse_r.sub(b.f(0.05)), pulse_r.add(b.f(0.03))))
        .mul(b.f(1.0).sub(pulse_r.div(b.f(0.26))).clamp(b.f(0.0), b.f(1.0)))
        .mul(b.f(0.42)),
      )
      let soft_glow = b.let_f(r.mul(b.f(-9.0)).exp().mul(b.f(0.40)))
      let ring_outer = b.let_f(
        b.f(1.0).sub(r.smoothstep(b.f(0.060), b.f(0.080))),
      )
      let dot_inner = b.let_f(
        b.f(1.0).sub(r.smoothstep(b.f(0.038), b.f(0.054))),
      )
      let final_col = b.let_v3(
        with_rain
        .add(b.v3(0.46, 0.66, 1.0).scale(pulse_halo.add(soft_glow)))
        .mix(b.v3(1.0, 1.0, 1.0), ring_outer)
        .mix(b.v3(0.36, 0.55, 1.0), dot_inner)
        .clamp01(),
      )
      b.rgba(final_col, b.f(1.0))
    },
  )
}
