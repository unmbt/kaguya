///|
/// Flagship Preset 1: Flowing multi-band Northern Lights (`aurora`) backdrop shader.
/// - Uniform `slot 0`: animation speed multiplier (`0.0` sleeps immediately with 0 wakeups!)
/// - Uniform `slot 1`: energy / audio bass boost (`0.0..1.5`)
/// - Uniform `slot 2..4`: primary accent RGB (`0..1`), defaults to electric indigo/violet when 0
/// - Uniform `slot 5..7`: secondary accent RGB (`0..1`), defaults to vibrant coral/cyan when 0
pub fn aurora_effect() -> EffectDef {
  define_effect(
    "aurora",
    caps=EffectCaps::of(),
    clock=EffectClock::continuous(speed_slot=0),
    shade=fn(b) {
      let uv = b.let_v2(b.local_uv())
      let t = b.let_f(b.time().mul(b.param(0).max(b.f(0.25))))
      let energy = b.let_f(b.param(1).clamp(b.f(0.0), b.f(2.0)))
      let q = b.quality()

      // Flowing FBM curtains (detail adapts with quality tier)
      let drift1 = b.vec2(
        uv.x().mul(b.f(2.4)).add(t.mul(b.f(0.18))),
        uv.y().mul(b.f(1.8)).sub(t.mul(b.f(0.09))),
      )
      let n1 = b.let_f(b.fbm(drift1, octaves=3))
      let wave = b.let_f(
        uv.x().mul(b.f(4.2)).add(t.mul(b.f(0.55))).add(n1.mul(b.f(2.2))).sin(),
      )
      let band1 = b.let_f(
        b
        .f(1.0)
        .sub(uv.y().sub(b.f(0.38).add(wave.mul(b.f(0.16)))).abs().mul(b.f(3.2)))
        .clamp(b.f(0.0), b.f(1.0)),
      )
      let band2 = b.let_f(
        b
        .f(1.0)
        .sub(
          uv
          .y()
          .sub(
            b
            .f(0.66)
            .add(
              uv.x().mul(b.f(3.1)).sub(t.mul(b.f(0.42))).cos().mul(b.f(0.14)),
            ),
          )
          .abs()
          .mul(b.f(2.6)),
        )
        .clamp(b.f(0.0), b.f(1.0)),
      )
      let ribbon = b.let_f(
        band1.pow(b.f(1.6)).add(band2.pow(b.f(1.9)).mul(b.f(0.85))),
      )

      // Palette blending (custom RGB slots or lush deep-space aurora defaults)
      let has_c1 = b.param(2).add(b.param(3)).add(b.param(4))
      let c_primary = b.let_v3(
        b.vec3(
          has_c1.select(b.param(2), b.f(0.36)),
          has_c1.select(b.param(3), b.f(0.24)),
          has_c1.select(b.param(4), b.f(0.92)),
        ),
      )
      let has_c2 = b.param(5).add(b.param(6)).add(b.param(7))
      let c_secondary = b.let_v3(
        b.vec3(
          has_c2.select(b.param(5), b.f(0.96)),
          has_c2.select(b.param(6), b.f(0.34)),
          has_c2.select(b.param(7), b.f(0.58)),
        ),
      )
      let c_teal = b.v3(0.08, 0.82, 0.78)
      let base_bg = b.let_v3(
        b.v3(0.04, 0.05, 0.11).mix(b.v3(0.09, 0.07, 0.18), uv.y()),
      )
      let aurora_col = b.let_v3(
        b
        .oklch_mix(c_primary, c_secondary, uv.x())
        .mix(c_teal, n1.mul(b.f(0.45))),
      )
      let detail_scale = b.let_f(
        q.sub(b.f(1.5)).select(b.f(0.45), b.f(0.95).add(energy.mul(b.f(0.35)))),
      )
      let lit = b.let_v3(
        base_bg.add(aurora_col.scale(ribbon.mul(detail_scale))).clamp01(),
      )
      b.rgba(lit, b.f(1.0))
    },
  )
}

///|
/// Flagship Preset 2: Circular 24-bin FFT audio spectrum ring (`spectrum`) with ping-pong
/// `HistoryBuffer` smoothing/decay, analytical SDF glow (`bleed`), and `Window` clock gating.
/// - Uniform `slots 0..23`: 24 normalized FFT frequency magnitudes (`0.0..1.0`)
/// - Uniform `slot 24`: last activity / beat timestamp in seconds (`EffectClock::Window`)
/// - Uniform `slot 25..27`: glow color RGB (defaults to warm amber-orange `0xFB923C`)
pub fn spectrum_effect() -> EffectDef {
  define_effect(
    "spectrum",
    caps=EffectCaps::of(history=true, bleed=12.0),
    clock=EffectClock::window(trigger_slot=24, duration_s=1.5),
    update=fn(b) {
      let uv = b.let_v2(b.local_uv())
      let prev = b.let_v4(b.history_at(uv))
      let bin_idx = b.let_f(uv.x().mul(b.f(23.99)).floor())
      let target = b.let_f(b.param_at(bin_idx).clamp(b.f(0.0), b.f(1.0)))
      let decayed = b.let_f(prev.x().mul(b.f(0.86)).max(target))
      let peak = b.let_f(prev.y().mul(b.f(0.95)).max(decayed))
      b.vec4(decayed, peak, target, b.f(1.0))
    },
    shade=fn(b) {
      let p = b.let_v2(b.centered())
      let r = b.let_f(p.length())
      let angle = b.let_f(p.y().atan2(p.x()))
      let norm_a = b.let_f(
        angle.add(b.f(3.14159265)).div(b.f(6.2831853)).fract(),
      )
      let bin_f = b.let_f(norm_a.mul(b.f(24.0)).floor())
      let hist = b.let_v4(b.history_at(b.vec2(norm_a, b.f(0.5))))
      let raw_mag = b.let_f(b.param_at(bin_f).clamp(b.f(0.0), b.f(1.0)))
      let mag = b.let_f(raw_mag.max(hist.x()))
      let peak = b.let_f(hist.y())

      // Base ring + outward bar extrusion
      let inner_r = b.f(0.46)
      let bar_outer = b.let_f(inner_r.add(b.f(0.04)).add(mag.mul(b.f(0.38))))
      let bar_d = b.let_f(r.sub(bar_outer).max(inner_r.sub(r)))
      let seg_gap = b.let_f(
        norm_a.mul(b.f(24.0)).fract().sub(b.f(0.5)).abs().sub(b.f(0.36)),
      )
      let dist = b.let_f(bar_d.max(seg_gap.mul(b.f(0.08))))
      let core = b.let_f(b.f(1.0).sub(dist.smoothstep(b.f(-0.01), b.f(0.025))))
      let glow = b.let_f(b.glow_falloff(dist, b.f(0.10)).mul(b.f(0.72)))

      // Peak halo dot ring
      let peak_r = b.let_f(inner_r.add(b.f(0.06)).add(peak.mul(b.f(0.38))))
      let peak_dot = b.let_f(
        b.glow_falloff(r.sub(peak_r).abs(), b.f(0.018)).mul(b.f(0.65)),
      )

      // Color ramp from warm orange to magenta-cyan
      let has_c = b.param(25).add(b.param(26)).add(b.param(27))
      let c_base = b.let_v3(
        b.vec3(
          has_c.select(b.param(25), b.f(0.98)),
          has_c.select(b.param(26), b.f(0.52)),
          has_c.select(b.param(27), b.f(0.18)),
        ),
      )
      let c_hi = b.v3(0.98, 0.25, 0.62)
      let col = b.let_v3(
        b
        .oklch_mix(c_base, c_hi, mag)
        .scale(core.add(glow).add(peak_dot))
        .clamp01(),
      )
      let alpha = b.let_f(
        core.max(glow.mul(b.f(0.9))).max(peak_dot).clamp(b.f(0.0), b.f(1.0)),
      )
      b.rgba(col, alpha)
    },
  )
}

///|
/// Flagship Preset 3: Frosted condensation weather glass card (`weather_pane`).
/// Samples BOTH blurred `backdrop_at` and sharp `raw_backdrop_at` plus tiling `texture_at(0)`
/// frost/droplet masks and `bevel_normal(sd)` rim lighting, honoring 3-tier `EffectQuality`.
/// - Uniform `slot 0`: frost coverage (`0..1`)
/// - Uniform `slot 1`: rain droplet lens clarity (`0..1`)
/// - Uniform `slot 2`: rim highlight intensity (`0..1`)
pub fn weather_pane_effect() -> EffectDef {
  define_effect(
    "weather_pane",
    caps=EffectCaps::of(backdrop=true, raw_backdrop=true, textures=2),
    clock=EffectClock::static_clock(),
    shade=fn(b) {
      let uv = b.let_v2(b.local_uv())
      let frost = b.let_f(b.param(0).clamp(b.f(0.0), b.f(1.0)))
      let rain = b.let_f(b.param(1).clamp(b.f(0.0), b.f(1.0)))
      let rim_k = b.let_f(b.param(2).clamp(b.f(0.0), b.f(1.0)))
      let q = b.quality()

      let n_tex = b.let_v4(b.texture_at(0, uv.scale(b.f(3.0))))
      let drop_mask = b.let_f(
        b
        .texture_at(1, uv.scale(b.f(2.0)))
        .x()
        .smoothstep(b.f(0.55), b.f(0.82))
        .mul(rain),
      )
      let normal = b.let_v3(b.bevel_normal(b.sd(), b.f(16.0)))
      let refract_uv = b.let_v2(
        uv.add(b.vec2(normal.x(), normal.y()).scale(b.f(0.018))),
      )
      let blurred = b.let_v4(b.backdrop_at(refract_uv))
      let sharp = b.let_v4(b.raw_backdrop_at(refract_uv))
      let glass_rgb = b.let_v3(blurred.rgb().mix(sharp.rgb(), drop_mask))
      let grain = b.let_f(n_tex.x().sub(b.f(0.5)).mul(frost).mul(b.f(0.14)))
      let rim = b.let_f(
        normal.x().abs().add(normal.y().abs()).mul(rim_k).mul(b.f(0.55)),
      )
      let minimal = q.sub(b.f(1.5))
      let full_col = b.let_v3(
        glass_rgb
        .add(b.v3(0.08, 0.11, 0.18).scale(frost.mul(b.f(0.6))))
        .add(b.vec3(grain, grain, grain))
        .add(b.v3(0.92, 0.96, 1.0).scale(rim))
        .clamp01(),
      )
      let min_col = b.v3(0.14, 0.18, 0.28)
      let final_col = b.vec3(
        minimal.select(min_col.x(), full_col.x()),
        minimal.select(min_col.y(), full_col.y()),
        minimal.select(min_col.z(), full_col.z()),
      )
      b.rgba(final_col, b.f(0.92))
    },
  )
}

///|
/// Flagship Preset 4: SDF Synthesizer Rotary Knob (`knob`) with glowing value arc,
/// metallic cap, and pointer specular highlight.
/// - Uniform `slot 0`: normalized knob value (`0.0..1.0`)
/// - Uniform `slot 1`: last interaction timestamp (`EffectClock::Window`)
/// - Uniform `slot 2..4`: arc accent RGB (defaults to cyan `0x38BDF8`)
pub fn knob_effect() -> EffectDef {
  define_effect(
    "knob",
    caps=EffectCaps::of(bleed=6.0),
    clock=EffectClock::window(trigger_slot=1, duration_s=0.35),
    shade=fn(b) {
      let p = b.let_v2(b.centered())
      let val = b.let_f(b.param(0).clamp(b.f(0.0), b.f(1.0)))

      // Background track arc (270 deg sweep from 135 deg)
      let start_a = b.f(2.3561945)
      let full_sweep = b.f(4.712389)
      let track_d = b.let_f(
        b.sdf_arc(p, start_a, full_sweep, b.f(0.76), b.f(0.06)),
      )
      let val_d = b.let_f(
        b.sdf_arc(
          p,
          start_a,
          full_sweep.mul(val.max(b.f(0.02))),
          b.f(0.76),
          b.f(0.065),
        ),
      )
      // Central metallic dial cap
      let body_d = b.let_f(b.sdf_circle(p, b.f(0.56)))
      let body_mask = b.let_f(
        b.f(1.0).sub(body_d.smoothstep(b.f(-0.02), b.f(0.02))),
      )
      let cap_grad = b.let_f(
        b.f(0.5).sub(p.y().mul(b.f(0.35))).clamp(b.f(0.1), b.f(0.95)),
      )
      let cap_col = b.let_v3(
        b.v3(0.10, 0.12, 0.17).mix(b.v3(0.24, 0.28, 0.36), cap_grad),
      )

      // Indicator notch dot on the dial
      let theta = b.let_f(start_a.add(full_sweep.mul(val)))
      let dot_pos = b.vec2(
        theta.cos().mul(b.f(0.36)),
        theta.sin().mul(b.f(0.36)),
      )
      let dot_d = b.let_f(b.sdf_circle(p.sub(dot_pos), b.f(0.075)))
      let dot_mask = b.let_f(
        b.f(1.0).sub(dot_d.smoothstep(b.f(-0.015), b.f(0.02))),
      )

      let has_c = b.param(2).add(b.param(3)).add(b.param(4))
      let accent = b.let_v3(
        b.vec3(
          has_c.select(b.param(2), b.f(0.22)),
          has_c.select(b.param(3), b.f(0.74)),
          has_c.select(b.param(4), b.f(0.97)),
        ),
      )
      let track_m = b.let_f(
        b.f(1.0).sub(track_d.smoothstep(b.f(-0.015), b.f(0.02))),
      )
      let val_m = b.let_f(
        b.f(1.0).sub(val_d.smoothstep(b.f(-0.015), b.f(0.02))),
      )
      let val_glow = b.let_f(b.glow_falloff(val_d, b.f(0.08)).mul(b.f(0.55)))

      let rgb = b.let_v3(
        b
        .v3(0.05, 0.06, 0.09)
        .add(b.v3(0.18, 0.22, 0.30).scale(track_m))
        .add(cap_col.scale(body_mask))
        .add(accent.scale(val_m.add(val_glow).add(dot_mask)))
        .clamp01(),
      )
      let alpha = b.let_f(
        body_mask
        .max(track_m)
        .max(val_m)
        .max(val_glow)
        .clamp(b.f(0.0), b.f(1.0)),
      )
      b.rgba(rgb, alpha)
    },
  )
}

///|
/// Flagship Preset 5: Backlit Rubber Sequencer Step Pad (`pad`) with `bleed` glow,
/// beveled inner depression, and `EffectClock::Window(0.45s)` hit flash.
/// - Uniform `slot 0`: active/lit state (`0.0..1.0`)
/// - Uniform `slot 1`: last hit timestamp in seconds (`EffectClock::Window(duration_s=0.45)`)
/// - Uniform `slot 2..4`: LED pad color RGB (defaults to emerald/amber)
pub fn pad_effect() -> EffectDef {
  define_effect(
    "pad",
    caps=EffectCaps::of(bleed=8.0),
    clock=EffectClock::window(trigger_slot=1, duration_s=0.45),
    shade=fn(b) {
      let p = b.let_v2(b.centered())
      let active = b.let_f(b.param(0).clamp(b.f(0.0), b.f(1.0)))
      let age = b.let_f(b.time().sub(b.param(1)).max(b.f(0.0)))
      let flash = b.let_f(age.neg().mul(b.f(6.5)).exp())
      let lit_amt = b.let_f(
        active
        .mul(b.f(0.75))
        .add(flash.mul(b.f(0.55)))
        .clamp(b.f(0.0), b.f(1.25)),
      )

      let d = b.let_f(b.sdf_rounded_box(p, b.v2(0.78, 0.78), b.f(0.18)))
      let inside = b.let_f(b.f(1.0).sub(d.smoothstep(b.f(-0.02), b.f(0.02))))
      let bevel = b.let_f(d.neg().clamp(b.f(0.0), b.f(0.18)).div(b.f(0.18)))
      let center_glow = b.let_f(
        b.f(1.0).sub(p.length().mul(b.f(0.75))).clamp(b.f(0.0), b.f(1.0)),
      )
      let outer_g = b.let_f(
        b.glow_falloff(d, b.f(0.14)).mul(lit_amt).mul(b.f(0.65)),
      )

      let has_c = b.param(2).add(b.param(3)).add(b.param(4))
      let led_col = b.let_v3(
        b.vec3(
          has_c.select(b.param(2), b.f(0.98)),
          has_c.select(b.param(3), b.f(0.52)),
          has_c.select(b.param(4), b.f(0.22)),
        ),
      )
      let rubber = b.let_v3(
        b.v3(0.11, 0.13, 0.18).mix(b.v3(0.18, 0.21, 0.28), bevel),
      )
      let pad_col = b.let_v3(
        rubber
        .add(
          led_col.scale(lit_amt.mul(b.f(0.45).add(center_glow.mul(b.f(0.65))))),
        )
        .scale(inside)
        .add(led_col.scale(outer_g))
        .clamp01(),
      )
      let alpha = b.let_f(inside.max(outer_g).clamp(b.f(0.0), b.f(1.0)))
      b.rgba(pad_col, alpha)
    },
  )
}
