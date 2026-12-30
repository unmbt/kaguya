///|
/// Full-bleed atmospheric aurora curtain + crisp twinkling 1px starfield & 4-point
/// sparkles backdrop shader modeled directly on `skathi-player/shaders/aurora.slang`.
///
/// Uniform layout:
/// - `slot 0`: animation speed gate (`1.0` playing, `0.0` paused -> 0 idle GPU/CPU wakeups)
/// - `slot 1`: mood intensity (`0.0` hushed/paused .. `1.0` vibrant/playing)
/// - `slots 2..4`: primary track palette RGB (`first`)
/// - `slots 5..7`: secondary track palette RGB (`second`)
pub fn player_aurora_effect() -> @ui_shader.EffectDef {
  @ui_shader.define_effect(
    "player_aurora",
    caps=@ui_shader.EffectCaps::of(),
    clock=@ui_shader.EffectClock::continuous(speed_slot=0),
    shade=fn(b) {
      let p = b.let_v2(b.centered())
      let px = b.let_v2(b.px())
      let sc = b.let_f(b.scale().max(b.f(1.0)))
      let time = b.let_f(b.time())
      let t = b.let_f(time.mul(b.f(0.055)))
      let mood = b.let_f(b.param(1).clamp(b.f(0.0), b.f(1.0)))
      let show = b.let_f(b.f(0.42).add(mood.mul(b.f(0.58))))

      // Track palette colors with warm ember-orange defaults matching `Demons...`
      let has_c1 = b.let_f(b.param(2).add(b.param(3)).add(b.param(4)))
      let first = b.let_v3(
        b.vec3(
          has_c1.select(b.param(2), b.f(1.0)),
          has_c1.select(b.param(3), b.f(0.32)),
          has_c1.select(b.param(4), b.f(0.16)),
        ),
      )
      let has_c2 = b.let_f(b.param(5).add(b.param(6)).add(b.param(7)))
      let second = b.let_v3(
        b.vec3(
          has_c2.select(b.param(5), b.f(0.68)),
          has_c2.select(b.param(6), b.f(0.14)),
          has_c2.select(b.param(7), b.f(0.18)),
        ),
      )

      // Moody dark night sky base gradient (`#17161e` to subtle warm-violet depth)
      let sky_t = b.let_f(p.y().smoothstep(b.f(-1.2), b.f(1.4)))
      let mut rgb = b.let_v3(
        b.v3(0.090, 0.086, 0.118).mix(b.v3(0.135, 0.105, 0.180), sky_t),
      )

      // 3 layered flowing aurora curtains (faithfully matching `aurora.slang`)
      let lilac = b.v3(0.788, 0.655, 0.961)
      let add_curtain = fn(
        cur_rgb : @ui_shader.V3Expr,
        fi : Float,
        lilac_mix : Float,
      ) -> @ui_shader.V3Expr {
        let x = b.let_f(
          p
          .x()
          .mul(b.f((0.9 : Float) + (0.25 : Float) * fi))
          .add(b.f(fi * (2.3 : Float))),
        )
        let fbm_uv = b.let_v2(
          b.vec2(
            x.mul(b.f(0.9)).add(t.mul(b.f(2.0))),
            b.f(fi * (4.1 : Float)).add(t.mul(b.f(0.7))),
          ),
        )
        let n_fbm = b.let_f(b.fbm(fbm_uv, octaves=3))
        let wave = b.let_f(
          x
          .mul(b.f(1.7))
          .add(t.mul(b.f((5.0 : Float) + (1.5 : Float) * fi)))
          .sin(),
        )
        let edge = b.let_f(
          b
          .f((-0.50 : Float) + (0.32 : Float) * fi)
          .add(wave.mul(b.f(0.16)))
          .add(n_fbm.sub(b.f(0.5)).mul(b.f(0.30))),
        )
        let above = b.let_f(edge.sub(p.y()))
        let above_pos = b.let_f(
          above.max(b.f(0.0)).neg().mul(b.f((2.4 : Float) + fi)).exp(),
        )
        let above_neg = b.let_f(above.min(b.f(0.0)).mul(b.f(26.0)).exp())
        let curtain = b.let_f(above.select(above_pos, above_neg))

        let ray_uv = b.let_v2(
          b.vec2(
            x
            .mul(b.f(22.0))
            .add(t.mul(b.f(2.0)).add(b.f(fi)).sin().mul(b.f(9.0))),
            b.f(fi * (7.0 : Float)).add(t.mul(b.f(1.5))),
          ),
        )
        let rays = b.let_f(b.f(0.55).add(b.value_noise(ray_uv).mul(b.f(0.45))))
        let tint_t = b.let_f(
          b
          .f(0.5)
          .add(
            x
            .mul(b.f(0.8))
            .add(t.mul(b.f(3.0)))
            .add(b.f(fi * (2.1 : Float)))
            .sin()
            .mul(b.f(0.5)),
          )
          .clamp(b.f(0.0), b.f(1.0)),
        )
        let raw_tint = b.let_v3(first.mix(second, tint_t))
        let tint = if lilac_mix > (0.0 : Float) {
          b.let_v3(raw_tint.mix(lilac, b.f(lilac_mix)))
        } else {
          raw_tint
        }
        let weight = b.let_f(
          curtain
          .mul(rays)
          .mul(b.f((0.42 : Float) - (0.08 : Float) * fi))
          .mul(show),
        )
        b.let_v3(cur_rgb.add(tint.scale(weight)))
      }
      rgb = add_curtain(rgb, 0.0, 0.0)
      rgb = add_curtain(rgb, 1.0, 0.32)
      rgb = add_curtain(rgb, 2.0, 0.0)

      // Soft warm atmospheric glows low in the sky so the bottom never looks flat
      let g1 = b.let_v2(
        p.sub(
          b.vec2(b.f(-0.9).add(t.mul(b.f(1.3)).sin().mul(b.f(0.2))), b.f(0.95)),
        ),
      )
      let g2 = b.let_v2(
        p.sub(
          b.vec2(b.f(1.0).add(t.mul(b.f(1.1)).cos().mul(b.f(0.15))), b.f(0.75)),
        ),
      )
      let g1_w = b.let_f(
        g1.dot(g1).neg().mul(b.f(1.6)).exp().mul(b.f(0.17)).mul(show),
      )
      let g2_w = b.let_f(
        g2.dot(g2).neg().mul(b.f(1.8)).exp().mul(b.f(0.14)).mul(show),
      )
      rgb = b.let_v3(rgb.add(first.scale(g1_w)).add(second.scale(g2_w)))

      // Crisp twinkling 1px starfield (`Hash21` lattice cells)
      let lattice = b.let_f(b.f(11.0).mul(sc))
      let cell = b.let_v2(
        b.vec2(px.x().div(lattice).floor(), px.y().div(lattice).floor()),
      )
      let h_star = b.let_f(b.hash21(cell))
      let h_sx = b.let_f(b.hash21(cell.add(b.v2(11.3, 4.7))))
      let h_sy = b.let_f(b.hash21(cell.add(b.v2(27.1, 19.3))))
      let spot = b.let_v2(
        b.vec2(
          cell.x().add(b.f(0.2)).add(h_sx.mul(b.f(0.6))).mul(lattice),
          cell.y().add(b.f(0.2)).add(h_sy.mul(b.f(0.6))).mul(lattice),
        ),
      )
      let star_sz = b.let_f(
        b.f(0.45).add(b.hash21(cell.add(b.v2(5.0, 5.0))).mul(b.f(0.75))).mul(sc),
      )
      let tw_freq = b.let_f(
        b.f(1.0).add(b.hash21(cell.add(b.v2(7.0, 7.0))).mul(b.f(2.5))),
      )
      let tw_phase = b.let_f(b.hash21(cell.add(b.v2(3.0, 3.0))).mul(b.f(40.0)))
      let twinkle = b.let_f(
        b.f(0.45).add(time.mul(tw_freq).add(tw_phase).sin().mul(b.f(0.55))),
      )
      let d_star = b.let_f(px.sub(spot).length().sub(star_sz))
      let aa_half = b.let_f(b.f(0.65).mul(sc))
      let aa_star = b.let_f(
        b.f(1.0).sub(d_star.smoothstep(aa_half.neg(), aa_half)),
      )
      let star_mask = b.let_f(h_star.step(b.f(0.968)).mul(aa_star).mul(twinkle))
      let star_col = b.let_v3(
        b
        .v3(1.0, 0.95, 0.98)
        .mix(b.v3(0.984, 0.878, 0.627), b.hash21(cell.add(b.v2(2.0, 2.0)))),
      )
      rgb = b.let_v3(rgb.add(star_col.scale(star_mask.mul(b.f(0.85)))))

      // Larger sparse four-point twinkle sparkles (`aurora.slang` bokeh glints)
      let big = b.let_f(b.f(74.0).mul(sc))
      let bcell = b.let_v2(
        b.vec2(px.x().div(big).floor(), px.y().div(big).floor()),
      )
      let bhx = b.let_f(b.hash21(bcell.add(b.v2(31.0, 13.0))))
      let bhy = b.let_f(b.hash21(bcell.add(b.v2(47.0, 29.0))))
      let bspot = b.let_v2(
        b.vec2(
          bcell.x().add(b.f(0.25)).add(bhx.mul(b.f(0.5))).mul(big),
          bcell.y().add(b.f(0.25)).add(bhy.mul(b.f(0.5))).mul(big),
        ),
      )
      let bd = b.let_v2(px.sub(bspot))
      let sp_sz = b.let_f(b.f(8.5).mul(sc))
      let ax = b.let_f(bd.x().abs().div(sp_sz))
      let ay = b.let_f(bd.y().abs().div(sp_sz))
      let cross_h = b.let_f(
        ax.neg().mul(b.f(7.0)).exp().mul(ay.neg().mul(b.f(0.9)).exp()),
      )
      let cross_v = b.let_f(
        ay.neg().mul(b.f(7.0)).exp().mul(ax.neg().mul(b.f(0.9)).exp()),
      )
      let sp_fall = b.let_f(b.vec2(ax, ay).length().neg().mul(b.f(0.8)).exp())
      let sp_val = b.let_f(cross_h.add(cross_v).mul(sp_fall))
      let b_freq = b.let_f(
        b.f(0.6).add(b.hash21(bcell.add(b.v2(4.0, 4.0))).mul(b.f(0.8))),
      )
      let b_phase = b.let_f(
        b.hash21(bcell.add(b.v2(8.0, 8.0))).mul(b.f(6.2831853)),
      )
      let blink = b.let_f(
        time
        .mul(b_freq)
        .add(b_phase)
        .sin()
        .clamp(b.f(0.0), b.f(1.0))
        .pow(b.f(5.0)),
      )
      let glint = b.let_f(
        b
        .hash21(bcell.add(b.v2(17.0, 17.0)))
        .step(b.f(0.84))
        .mul(sp_val)
        .mul(blink),
      )
      let glint_col = b.let_v3(
        b
        .v3(0.984, 0.878, 0.627)
        .mix(b.v3(0.969, 0.659, 0.816), b.hash21(bcell.add(b.v2(9.0, 9.0)))),
      )
      let glint_boost = b.let_f(b.f(0.55).add(mood.mul(b.f(0.45))))
      rgb = b.let_v3(rgb.add(glint_col.scale(glint.mul(glint_boost))))

      // Subtle atmospheric edge vignette
      let vig = b.let_f(
        b.f(1.0).sub(p.dot(p).mul(b.f(0.08)).clamp(b.f(0.0), b.f(0.28))),
      )
      let final_rgb = b.let_v3(rgb.scale(vig).clamp01())
      b.rgba(final_rgb, b.f(1.0))
    },
  )
}

///|
/// Mirrored 56-bar radial flame audio spectrum with Catmull-Rom interpolation across
/// 24 FFT bins, ping-pong GPU history smoothing + falling peak-cap physics, floating
/// glowing dotted peak-cap ring, and kick shockwave ring (`skathi-player/shaders/spectrum.slang`).
///
/// Uniform layout:
/// - `slots 0..23`: 24 normalized FFT frequency magnitudes (`0.0..1.0`, bass first)
/// - `slot 24`: `fed` activity timestamp (drives `EffectClock::Window(1.8s)` auto-sleep)
/// - `slots 25..27`: track accent RGB (`0..1`)
/// - `slot 28`: accent `heat` (`0..1`, how strongly track accent takes over the candy gradient)
/// - `slot 29`: `kick` timestamp in seconds (triggers expanding bass shockwave ring)
pub fn player_spectrum_effect() -> @ui_shader.EffectDef {
  @ui_shader.define_effect(
    "player_spectrum",
    caps=@ui_shader.EffectCaps::of(history=true, bleed=24.0),
    clock=@ui_shader.EffectClock::window(trigger_slot=24, duration_s=1.8),
    update=fn(b) {
      let uv = b.let_v2(b.local_uv())
      let prev = b.let_v4(b.history_at(uv))
      let bin_idx = b.let_f(
        uv.x().mul(b.f(24.0)).floor().clamp(b.f(0.0), b.f(23.0)),
      )
      let level = b.let_f(b.param_at(bin_idx).clamp(b.f(0.0), b.f(1.0)))

      // Fast attack, silky decay (`spectrum.slang` update physics)
      let rising_lvl = b.let_f(level.sub(prev.x()))
      let eased = b.let_f(
        rising_lvl.select(
          prev.x().mix(level, b.f(0.70)),
          level.max(prev.x().mul(b.f(0.90)).sub(b.f(0.004))),
        ),
      )

      // Gravity peak-cap hold & fall state: (r=eased, g=peak, b=hold, a=fall)
      let prev_peak = prev.y()
      let hold_dec = b.let_f(prev.z().sub(b.f(0.041667)))
      let is_falling = b.let_f(b.f(0.0).sub(hold_dec))
      let next_fall_down = b.let_f(
        is_falling.select(prev.w().add(b.f(0.0012)), prev.w()),
      )
      let next_peak_down = b.let_f(
        is_falling.select(eased.max(prev_peak.sub(next_fall_down)), prev_peak),
      )
      let hit_peak = b.let_f(eased.sub(prev_peak).add(b.f(0.0001)))
      let peak = b.let_f(hit_peak.select(eased, next_peak_down))
      let hold = b.let_f(hit_peak.select(b.f(1.0), hold_dec.max(b.f(0.0))))
      let fall = b.let_f(hit_peak.select(b.f(0.0), next_fall_down))
      b.vec4(eased, peak, hold, fall)
    },
    shade=fn(b) {
      let pi = b.f(3.14159265)
      let size = b.let_v2(b.size())
      let centre = b.let_v2(size.scale(b.f(0.5)))
      let v = b.let_v2(b.px().sub(centre))
      let r = b.let_f(v.length())
      let min_dim = b.let_f(size.x().min(size.y()).max(b.f(1.0)))
      let unit = b.let_f(min_dim.div(b.f(420.0)))
      let side = b.let_f(v.x().select(b.f(1.0), b.f(-1.0)))

      // Mirror angle: u = 0 at top (bass), u = 1 at bottom (treble), symmetric left/right
      let safe_vy = b.let_f(
        v.y().abs().sub(b.f(0.0001)).select(v.y(), b.f(0.0001)),
      )
      let u = b.let_f(
        b
        .f(1.0)
        .sub(v.x().atan2(safe_vy).abs().div(pi))
        .clamp(b.f(0.0), b.f(1.0)),
      )

      // Track accent & heat blending over the candy palette
      let has_c = b.let_f(b.param(25).add(b.param(26)).add(b.param(27)))
      let accent = b.let_v3(
        b.vec3(
          has_c.select(b.param(25), b.f(1.0)),
          has_c.select(b.param(26), b.f(0.42)),
          has_c.select(b.param(27), b.f(0.21)),
        ),
      )
      let heat = b.let_f(b.param(28).clamp(b.f(0.0), b.f(1.0)))
      let white = b.v3(1.0, 1.0, 1.0)
      let pink = b.v3(0.969, 0.659, 0.816)
      let lilac = b.v3(0.788, 0.655, 0.961)
      let sky_blue = b.v3(0.624, 0.804, 0.961)
      let yellow = b.v3(0.984, 0.878, 0.627)

      let tint_at = fn(tu : @ui_shader.FExpr) -> @ui_shader.V3Expr {
        let s = b.let_f(tu.clamp(b.f(0.0), b.f(1.0)).mul(b.f(3.0)))
        let c01 = pink.mix(lilac, s.clamp(b.f(0.0), b.f(1.0)))
        let c12 = lilac.mix(sky_blue, s.sub(b.f(1.0)).clamp(b.f(0.0), b.f(1.0)))
        let c23 = sky_blue.mix(
          yellow,
          s.sub(b.f(2.0)).clamp(b.f(0.0), b.f(1.0)),
        )
        let candy = b.let_v3(
          c01.mix(c12, s.step(b.f(1.0))).mix(c23, s.step(b.f(2.0))),
        )
        b.let_v3(candy.mix(accent, heat))
      }

      // Sample smoothed (level, peak) from 24-band ping-pong history texture
      let state_of = fn(idx : @ui_shader.FExpr) -> @ui_shader.V2Expr {
        let ci = idx.clamp(b.f(0.0), b.f(23.0))
        let hu = ci.add(b.f(0.5)).div(b.f(24.0))
        let h = b.history_at(b.vec2(hu, b.f(0.5)))
        b.vec2(h.x(), h.y())
      }

      // Smooth Catmull-Rom curve across the 24 FFT bands
      let sample_at = fn(su : @ui_shader.FExpr) -> @ui_shader.V2Expr {
        let x = b.let_f(su.mul(b.f(24.0)).sub(b.f(0.5)))
        let i = b.let_f(x.floor())
        let ft = b.let_f(x.sub(i))
        let ft2 = b.let_f(ft.mul(ft))
        let ft3 = b.let_f(ft2.mul(ft))
        let p0 = b.let_v2(state_of(i.sub(b.f(1.0))))
        let p1 = b.let_v2(state_of(i))
        let p2 = b.let_v2(state_of(i.add(b.f(1.0))))
        let p3 = b.let_v2(state_of(i.add(b.f(2.0))))
        let eval_ch = fn(
          c0 : @ui_shader.FExpr,
          c1 : @ui_shader.FExpr,
          c2 : @ui_shader.FExpr,
          c3 : @ui_shader.FExpr,
        ) -> @ui_shader.FExpr {
          let ca = c1.mul(b.f(2.0))
          let cb = c2.sub(c0)
          let cc = c0
            .mul(b.f(2.0))
            .sub(c1.mul(b.f(5.0)))
            .add(c2.mul(b.f(4.0)))
            .sub(c3)
          let cd = c0.neg().add(c1.mul(b.f(3.0))).sub(c2.mul(b.f(3.0))).add(c3)
          ca
          .add(cb.mul(ft))
          .add(cc.mul(ft2))
          .add(cd.mul(ft3))
          .mul(b.f(0.5))
          .clamp(b.f(0.0), b.f(1.0))
        }
        b.let_v2(
          b.vec2(
            eval_ch(p0.x(), p1.x(), p2.x(), p3.x()),
            eval_ch(p0.y(), p1.y(), p2.y(), p3.y()),
          ),
        )
      }

      // Bass energy across first 3 bands drives ring breathing & inner halo
      let b0 = b.history_at(b.vec2(b.f(0.0208333), b.f(0.5))).x()
      let b1 = b.history_at(b.vec2(b.f(0.0625), b.f(0.5))).x()
      let b2 = b.history_at(b.vec2(b.f(0.1041667), b.f(0.5))).x()
      let bass = b.let_f(b0.add(b1).add(b2).div(b.f(3.0)))

      let inner = b.let_f(b.f(114.0).mul(unit))
      let reach = b.let_f(b.f(76.0).mul(unit))
      let base = b.let_f(inner.add(b.f(4.5).add(bass.mul(b.f(5.5))).mul(unit)))
      let slot_w = b.let_f(pi.mul(base).div(b.f(56.0)))
      let bar_w = b.let_f(slot_w.mul(b.f(0.30)))
      let aa_w = b.let_f(b.f(0.65).mul(unit))
      let tint0 = b.let_v3(tint_at(b.f(0.0)))

      // Layer 1: Warm bass-breathing inner halo glow
      let outside = b.let_f(r.sub(inner))
      let halo = b.let_f(
        outside
        .smoothstep(b.f(-16.0).mul(unit), b.f(0.0))
        .mul(outside.max(b.f(0.0)).neg().div(b.f(38.0).mul(unit)).exp())
        .mul(b.f(0.06).add(bass.mul(bass).mul(b.f(0.46)))),
      )
      let mut col = b.let_v4(
        b.rgba(tint0.mix(white, b.f(0.15)).scale(halo), halo),
      )

      // Layer 2: Smooth filled flame body & outer bloom under the 56 bars
      let here = b.let_v2(sample_at(u))
      let edge = b.let_f(base.add(here.x().mul(reach)))
      let in_flame = b.let_f(
        b
        .f(1.0)
        .sub(
          r.smoothstep(
            edge.sub(b.f(1.5).mul(unit)),
            edge.add(b.f(1.5).mul(unit)),
          ),
        )
        .mul(r.step(base.sub(b.f(2.0).mul(unit)))),
      )
      let depth = b.let_f(
        r.sub(base).div(edge.sub(base).max(b.f(1.0))).clamp(b.f(0.0), b.f(1.0)),
      )
      let tint_u = b.let_v3(tint_at(u))
      let fill = b.let_f(
        in_flame
        .mul(b.f(0.10).add(depth.mul(depth).mul(b.f(0.30))))
        .mul(here.x().smoothstep(b.f(0.02), b.f(0.12))),
      )
      let bloom = b.let_f(
        r
        .sub(edge)
        .max(b.f(0.0))
        .neg()
        .div(b.f(15.0).mul(unit))
        .exp()
        .mul(r.step(base))
        .mul(here.x())
        .mul(b.f(0.55)),
      )
      let flame_col = b.let_v3(
        tint_u.mix(white, b.f(0.20)).scale(fill.add(bloom)),
      )
      col = b.let_v4(
        b.rgba(
          col.rgb().add(flame_col),
          col.w().add(fill).add(bloom.mul(b.f(0.80))),
        ),
      )

      // Layer 3: 56 razor-sharp thin mirrored radial bars + floating dotted peak caps
      let bi = b.let_f(u.mul(b.f(56.0)).floor())
      let draw_bar = fn(
        cur_col : @ui_shader.V4Expr,
        offset : Float,
      ) -> @ui_shader.V4Expr {
        let j = b.let_f(bi.add(b.f(offset)))
        let valid = b.let_f(
          j.step(b.f(0.0)).mul(b.f(55.5).sub(j).step(b.f(0.0))),
        )
        let jc = b.let_f(j.clamp(b.f(0.0), b.f(55.0)))
        let bu = b.let_f(jc.add(b.f(0.5)).div(b.f(56.0)))
        let ang = b.let_f(side.mul(b.f(1.0).sub(bu)).mul(pi))
        let dir = b.let_v2(b.vec2(ang.sin(), ang.cos()))
        let s = b.let_v2(sample_at(bu))
        let bt = b.let_v3(tint_at(bu))

        let along = b.let_f(v.dot(dir).sub(base))
        let across = b.let_f(v.x().mul(dir.y()).sub(v.y().mul(dir.x())))
        let bar_len = b.let_f(
          bar_w.mul(b.f(2.0)).add(unit).add(s.x().mul(reach)),
        )
        let seg = b.let_f(along.clamp(bar_w, bar_len.sub(bar_w).max(bar_w)))
        let d_bar = b.let_f(b.vec2(across, along.sub(seg)).length().sub(bar_w))

        let tip = b.let_f(
          along.div(bar_len.max(b.f(1.0))).clamp(b.f(0.0), b.f(1.0)),
        )
        let tip3 = b.let_f(tip.mul(tip).mul(tip))
        let bar_rgb = b.let_v3(
          bt.mix(white, b.f(0.05).add(tip3.mul(s.x()).mul(b.f(0.58)))),
        )
        let bar_glow = b.let_f(
          d_bar
          .max(b.f(0.0))
          .neg()
          .div(b.f(5.0).mul(unit))
          .exp()
          .mul(b.f(0.08).add(s.x().mul(b.f(0.60))))
          .mul(valid),
        )
        let with_glow = b.let_v4(
          b.rgba(
            cur_col.rgb().add(bt.scale(bar_glow)),
            cur_col.w().add(bar_glow.mul(b.f(0.70))),
          ),
        )
        let body = b.let_f(
          b.f(1.0).sub(d_bar.smoothstep(aa_w.neg(), aa_w)).mul(valid),
        )
        let with_bar = b.let_v4(
          b.over(b.rgba(bar_rgb.scale(body), body), with_glow),
        )

        // Crisp floating dotted peak cap hovering outside the bar tip
        let cap_at = b.let_f(
          bar_w
          .mul(b.f(2.0))
          .add(unit)
          .add(s.y().mul(reach))
          .add(b.f(6.5).mul(unit)),
        )
        let dc = b.let_f(
          b.vec2(across, along.sub(cap_at)).length().sub(bar_w.mul(b.f(0.86))),
        )
        let cap_vis = b.let_f(s.y().smoothstep(b.f(0.04), b.f(0.12)).mul(valid))
        let cap_glow = b.let_f(
          dc
          .max(b.f(0.0))
          .neg()
          .div(b.f(3.2).mul(unit))
          .exp()
          .mul(b.f(0.42))
          .mul(cap_vis),
        )
        let cap_body = b.let_f(
          b.f(1.0).sub(dc.smoothstep(aa_w.neg(), aa_w)).mul(cap_vis),
        )
        let cap_tint = b.let_v3(bt.mix(white, b.f(0.52)))
        let with_cap_glow = b.let_v4(
          b.rgba(
            with_bar.rgb().add(cap_tint.scale(cap_glow)),
            with_bar.w().add(cap_glow.mul(b.f(0.65))),
          ),
        )
        b.let_v4(
          b.over(b.rgba(cap_tint.scale(cap_body), cap_body), with_cap_glow),
        )
      }
      col = draw_bar(col, -1.0)
      col = draw_bar(col, 0.0)
      col = draw_bar(col, 1.0)

      // Layer 4: Expanding kick shockwave ring
      let age = b.let_f(b.time().sub(b.param(29)))
      let wave_active = b.let_f(
        age.step(b.f(0.0)).mul(b.f(1.2).sub(age).step(b.f(0.0))),
      )
      let wp = b.let_f(age.div(b.f(1.2)).clamp(b.f(0.0), b.f(1.0)))
      let inv_wp = b.let_f(b.f(1.0).sub(wp))
      let wave_r = b.let_f(
        inner.add(
          b.f(1.0).sub(inv_wp.mul(inv_wp)).mul(reach.add(b.f(24.0).mul(unit))),
        ),
      )
      let wave_w = b.let_f(b.f(1.5).add(wp.mul(b.f(5.0))).mul(unit))
      let w_diff = b.let_f(r.sub(wave_r).div(wave_w.max(b.f(0.5))))
      let ring = b.let_f(
        w_diff.mul(w_diff).neg().exp().mul(inv_wp).mul(inv_wp).mul(wave_active),
      )
      let wave_col = b.let_v3(tint0.mix(white, b.f(0.50)).scale(ring))
      col = b.let_v4(b.rgba(col.rgb().add(wave_col), col.w().add(ring)))

      // Convert internal premultiplied accumulator to straight alpha RGBA for D3D11/CPU blend
      let out_a = b.let_f(col.w().clamp(b.f(0.0), b.f(1.0)))
      let inv_a = b.let_f(b.f(1.0).div(out_a.max(b.f(0.001))))
      let out_rgb = b.let_v3(col.rgb().scale(inv_a).clamp01())
      b.rgba(out_rgb, out_a)
    },
  )
}

///|
fn hearts_hash_f(a : Double, b : Double) -> Double {
  let mut px = a * 0.1031
  px = px - px.floor()
  let mut py = b * 0.1030
  py = py - py.floor()
  let mut pz = a * 0.0973
  pz = pz - pz.floor()
  let d = px * (py + 33.33) + py * (pz + 33.33) + pz * (px + 33.33)
  let r = (px + d + (py + d)) * (pz + d)
  r - r.floor()
}

///|
fn hearts_candy_rgb(h : Double) -> (Float, Float, Float) {
  if h < 0.3 {
    (0.969, 0.659, 0.816) // candy pink `#F7A8D0`
  } else if h < 0.55 {
    (0.788, 0.655, 0.961) // lilac `#C9A7F5`
  } else if h < 0.8 {
    (0.624, 0.804, 0.961) // sky blue `#9FCDF5`
  } else {
    (0.984, 0.878, 0.627) // butter gold `#FBE0A0`
  }
}

///|
/// Full-window candy hearts particle burst shader triggered when liking a track,
/// modeled directly on `skathi-player/shaders/hearts.slang`.
///
/// Uses `EffectClock::window(trigger_slot=2, duration_s=2.6)` so the overlay costs
/// 0% idle GPU/CPU wakeups when no burst is active.
///
/// Uniform layout:
/// - `slot 0`: burst origin X in logical px from left edge (default `263.0`)
/// - `slot 1`: burst origin Y in logical px from bottom edge (default `38.0`)
/// - `slot 2`: `born` trigger timestamp (set monotonically on each like)
pub fn player_hearts_effect() -> @ui_shader.EffectDef {
  @ui_shader.define_effect(
    "player_hearts",
    caps=@ui_shader.EffectCaps::of(),
    clock=@ui_shader.EffectClock::window(trigger_slot=2, duration_s=2.6),
    shade=fn(b) {
      let px = b.let_v2(b.px())
      let sz = b.let_v2(b.size())
      let sc = b.let_f(b.scale().max(b.f(1.0)))
      let age = b.let_f(b.time().sub(b.param(2)))
      let age_valid = b.let_f(
        age.step(b.f(0.0)).mul(b.f(2.6).sub(age).step(b.f(0.0))),
      )
      let ox_raw = b.let_f(b.param(0))
      let oy_raw = b.let_f(b.param(1))
      let from_x = b.let_f(
        ox_raw.select(ox_raw.mul(sc), sz.x().mul(b.f(0.212))),
      )
      let from_y = b.let_f(
        oy_raw.select(sz.y().sub(oy_raw.mul(sc)), sz.y().sub(b.f(38.0).mul(sc))),
      )
      let aa_half = b.let_f(b.f(0.65).mul(sc))
      let glow_denom = b.let_f(b.f(5.0).mul(sc))
      let white = b.v3(1.0, 1.0, 1.0)

      let mut acc_rgb = b.let_v3(b.v3(0.0, 0.0, 0.0))
      let mut acc_a = b.let_f(b.f(0.0))

      for i in 0..<16 {
        let fi = i.to_double()
        let hx = hearts_hash_f(fi + 1.0, 7.3)
        let hy = hearts_hash_f(fi + 13.7, 19.1)
        let kx = hearts_hash_f(fi + 3.1, 1.9)
        let ky = hearts_hash_f(fi + 29.3, 11.7)
        let delay = Float::from_double(hy * 0.35)
        let spread = Float::from_double((hx - 0.5) * 2.0)
        let rise = Float::from_double(60.0 + 200.0 * ky)
        let sway_phase = Float::from_double(kx * 6.2831853)
        let base_sz = Float::from_double(12.0 + 12.0 * kx)
        let (tr, tg, tb) = hearts_candy_rgb(kx * 0.6 + hx * 0.4)
        let tint = b.v3(tr, tg, tb)

        let life = b.let_f(
          age.sub(b.f(delay)).div(b.f(2.2)).clamp(b.f(0.0), b.f(1.0)),
        )
        let alive = b.let_f(
          life
          .step(b.f(0.001))
          .mul(b.f(1.0).sub(life.step(b.f(0.999))))
          .mul(age_valid),
        )
        let at_x = b.let_f(
          from_x
          .add(b.f(spread * (150.0 : Float)).mul(sc).mul(life.sqrt()))
          .add(
            life.mul(b.f(9.0)).add(b.f(sway_phase)).sin().mul(b.f(12.0)).mul(sc),
          ),
        )
        let at_y = b.let_f(from_y.sub(b.f(rise).mul(sc).mul(life)))
        let h_sz = b.let_f(
          b.f(base_sz).mul(sc).mul(life.smoothstep(b.f(0.0), b.f(0.15))),
        )
        let inv_sz = b.let_f(b.f(1.0).div(h_sz.max(b.f(0.001))))
        let lx = b.let_f(px.x().sub(at_x).mul(inv_sz))
        let ly = b.let_f(px.y().sub(at_y).mul(inv_sz))

        // Gentle sway rotation (`sk_rotate(p, spread * 0.4 * life)`)
        let ang = b.let_f(b.f(spread * (0.4 : Float)).mul(life))
        let ca = b.let_f(ang.cos())
        let sa = b.let_f(ang.sin())
        let rx = b.let_f(lx.mul(ca).sub(ly.mul(sa)))
        let ry = b.let_f(lx.mul(sa).add(ly.mul(ca)))

        // Inigo Quilez heart SDF on (|rx|, 0.55 - ry)
        let qx = b.let_f(rx.abs())
        let qy = b.let_f(b.f(0.55).sub(ry))
        let sum_q = b.let_f(qx.add(qy))
        let d_lobe = b.let_f(
          b
          .vec2(qx.sub(b.f(0.25)), qy.sub(b.f(0.75)))
          .length()
          .sub(b.f(0.35355339)),
        )
        let ax = qx
        let ay = b.let_f(qy.sub(b.f(1.0)))
        let aa_sq = b.let_f(ax.mul(ax).add(ay.mul(ay)))
        let half_s = b.let_f(sum_q.max(b.f(0.0)).mul(b.f(0.5)))
        let bx = b.let_f(qx.sub(half_s))
        let by = b.let_f(qy.sub(half_s))
        let bb_sq = b.let_f(bx.mul(bx).add(by.mul(by)))
        let sgn = b.let_f(qx.sub(qy).select(b.f(1.0), b.f(-1.0)))
        let d_point = b.let_f(aa_sq.min(bb_sq).sqrt().mul(sgn))
        let d = b.let_f(sum_q.sub(b.f(1.0)).select(d_lobe, d_point).mul(h_sz))

        let fade = b.let_f(
          b.f(1.0).sub(life.smoothstep(b.f(0.6), b.f(1.0))).mul(alive),
        )
        let body = b.let_f(
          b.f(1.0).sub(d.smoothstep(aa_half.neg(), aa_half)).mul(fade),
        )
        let glow = b.let_f(
          d.max(b.f(0.0)).neg().div(glow_denom).exp().mul(b.f(0.35)).mul(fade),
        )
        let shine_d = b.let_f(
          b.vec2(rx.add(b.f(0.28)), ry.add(b.f(0.12))).length(),
        )
        let shine = b.let_f(
          b.f(1.0).sub(shine_d.smoothstep(b.f(0.0), b.f(0.35))),
        )
        let a = b.let_f(body.max(glow))
        let h_rgb = b.let_v3(tint.mix(white, shine.mul(b.f(0.6)).mul(body)))
        acc_rgb = b.let_v3(acc_rgb.mix(h_rgb, a))
        acc_a = b.let_f(acc_a.max(a))
      }

      b.rgba(acc_rgb.clamp01(), acc_a.clamp(b.f(0.0), b.f(1.0)))
    },
  )
}
