///|
/// Convert a premultiplied `(rgb, a)` vec4 to straight-alpha RGBA for Kaguya's
/// `SRC_ALPHA / INV_SRC_ALPHA` GPU & CPU compositor without darkening translucent halos.
fn premul_to_straight(
  b : @ui_shader.ShaderBuilder,
  premul_rgb : @ui_shader.V3Expr,
  premul_a : @ui_shader.FExpr,
) -> @ui_shader.V4Expr {
  let out_a = b.let_f(premul_a.clamp(b.f(0.0), b.f(1.0)))
  let inv_a = b.let_f(b.f(1.0).div(out_a.max(b.f(0.001))))
  let out_rgb = b.let_v3(premul_rgb.scale(inv_a).clamp01())
  b.rgba(out_rgb, out_a)
}

///|
/// Helper for `sk16_knob_effect`: exact signed distance to a circular arc along
/// the 270-degree dial scale (`from = 0.0` at bottom-left, clockwise over top to `to_val`).
fn knob_arc_dist(
  b : @ui_shader.ShaderBuilder,
  v : @ui_shader.V2Expr,
  r : @ui_shader.FExpr,
  t : @ui_shader.FExpr,
  radius : @ui_shader.FExpr,
  to_val : @ui_shader.FExpr,
) -> @ui_shader.FExpr {
  // Start point at 0.75 * PI (bottom-left): cos = -0.70710678, sin = +0.70710678
  let p_start = b.let_v2(
    b.vec2(radius.mul(b.f(-0.70710678)), radius.mul(b.f(0.70710678))),
  )
  let end_a = b.let_f(b.f(2.3561945).add(to_val.mul(b.f(4.712389))))
  let p_end = b.let_v2(b.vec2(end_a.cos().mul(radius), end_a.sin().mul(radius)))
  let d_ring = b.let_f(r.sub(radius).abs())
  let d_caps = b.let_f(v.sub(p_start).length().min(v.sub(p_end).length()))
  b.let_f(to_val.sub(t).add(b.f(0.0001)).select(d_ring, d_caps))
}

///|
/// Custom Hardware Shader 1: Brushed dark anodized aluminum chassis deck (`metal_plate`).
/// Faithfully ports Skathi's `plate.slang` with horizontal brushed aluminum grain,
/// overhead studio key-light sheen, subtle vignette, and a warm kick-drum pulse driven
/// cleanly by `EffectClock::Window(trigger_slot=0, duration_s=0.35)`.
/// - Uniform `slot 0`: last kick timestamp in seconds
/// - Uniform `slot 1..3`: pulse tint RGB (defaults to warm coral `#FF6B5C` when 0)
pub fn metal_plate_effect() -> @ui_shader.EffectDef {
  @ui_shader.define_effect(
    "metal_plate",
    caps=@ui_shader.EffectCaps::of(),
    clock=@ui_shader.EffectClock::window(trigger_slot=0, duration_s=0.35),
    shade=fn(b) {
      let uv = b.let_v2(b.local_uv())
      let px = b.let_v2(b.px())
      let inv_scale = b.let_f(b.f(1.0).div(b.scale().max(b.f(0.5))))
      let q = b.let_f(b.quality())
      let is_minimal = b.let_f(q.sub(b.f(1.5)))

      // Dark warm anodized aluminum base vertical gradient
      let base_metal = b.let_v3(
        b.v3(0.105, 0.095, 0.088).mix(b.v3(0.060, 0.055, 0.052), uv.y()),
      )

      // Horizontal brushed grain stretched 100x along X
      let grain_uv = b.let_v2(
        b.vec2(
          px.x().mul(b.f(0.012)).mul(inv_scale),
          px.y().mul(b.f(1.30)).mul(inv_scale),
        ),
      )
      let grain = b.let_f(b.value_noise(grain_uv))
      let grain_k = b.let_f(
        is_minimal.select(b.f(1.0), b.f(0.92).add(grain.mul(b.f(0.16)))),
      )
      let brushed = b.let_v3(base_metal.scale(grain_k))

      // Overhead studio key-light sheen across upper chassis
      let dy = b.let_f(uv.y().sub(b.f(0.08)).mul(b.f(5.0)))
      let sheen_band = b.let_f(dy.mul(dy).neg().exp())
      let sheen_wave = b.let_f(
        b.f(0.60).add(uv.x().mul(b.f(3.10)).sin().mul(b.f(0.40))),
      )
      let sheen_k = b.let_f(
        is_minimal.select(b.f(0.0), sheen_band.mul(sheen_wave).mul(b.f(0.035))),
      )
      let lit_metal = b.let_v3(
        brushed.add(b.v3(1.0, 0.97, 0.93).scale(sheen_k)),
      )

      // Kick-drum warm upper panel lift
      let age = b.let_f(b.time().sub(b.param(0)).max(b.f(0.0)))
      let pulse = b.let_f(age.neg().mul(b.f(12.0)).exp())
      let has_c = b.let_f(b.param(1).add(b.param(2)).add(b.param(3)))
      let tint = b.let_v3(
        b.vec3(
          has_c.select(b.param(1), b.f(1.0)),
          has_c.select(b.param(2), b.f(0.42)),
          has_c.select(b.param(3), b.f(0.36)),
        ),
      )
      let pulsed = b.let_v3(
        lit_metal.add(
          tint.scale(pulse.mul(b.f(0.042)).mul(b.f(1.0).sub(uv.y()))),
        ),
      )

      // Studio perimeter vignette
      let vc = b.let_v2(b.vec2(uv.x().sub(b.f(0.5)), uv.y().sub(b.f(0.5))))
      let vig = b.let_f(
        b.f(1.0).sub(vc.dot(vc).mul(b.f(0.55))).clamp(b.f(0.45), b.f(1.0)),
      )
      b.rgba(pulsed.scale(vig).clamp01(), b.f(1.0))
    },
  )
}

///|
/// Custom Hardware Shader 2: 16-band amber slatted LCD spectrum analyzer (`sk16_meter`).
/// Faithfully ports Skathi's `meter.slang`: 16 vertical columns of crisp horizontal amber
/// LED slats with golden-white peaks, upward/sideways phosphor bloom, kick-triggered floor
/// flash, and subtle CRT phosphor micro-grain at Full quality.
/// - Uniform `slots 0..15`: 16 normalized frequency band levels (`0.0..1.0`, bass -> treble)
/// - Uniform `slot 16`: last kick timestamp (`EffectClock::Window(trigger_slot=16, duration_s=0.5)`)
/// - Uniform `slot 17..19`: accent RGB (defaults to SK-16 amber `#FFB45C` when 0)
pub fn sk16_meter_effect() -> @ui_shader.EffectDef {
  @ui_shader.define_effect(
    "sk16_meter",
    caps=@ui_shader.EffectCaps::of(),
    clock=@ui_shader.EffectClock::window(trigger_slot=16, duration_s=0.5),
    shade=fn(b) {
      let uv = b.let_v2(b.local_uv())
      let px = b.let_v2(b.px())
      let q = b.let_f(b.quality())
      let is_full = b.let_f(b.f(0.5).sub(q))
      let is_minimal = b.let_f(q.sub(b.f(1.5)))

      let x = b.let_f(uv.x().mul(b.f(16.0)))
      let band = b.let_f(x.floor().clamp(b.f(0.0), b.f(15.0)))
      let height = b.let_f(b.param_at(band).clamp(b.f(0.0), b.f(1.0)))
      let up = b.let_f(b.f(1.0).sub(uv.y()).clamp(b.f(0.0), b.f(1.0)))

      // Accent RGB (defaults to warm amber #FFB45C)
      let has_c = b.let_f(b.param(17).add(b.param(18)).add(b.param(19)))
      let accent = b.let_v3(
        b.vec3(
          has_c.select(b.param(17), b.f(1.0)),
          has_c.select(b.param(18), b.f(0.706)),
          has_c.select(b.param(19), b.f(0.361)),
        ),
      )

      // Middle 70% of each column, segmented into 14 crisp horizontal amber LED slats
      let across = b.let_f(x.fract().sub(b.f(0.5)).abs())
      let in_col = b.let_f(b.f(0.35).sub(across).select(b.f(1.0), b.f(0.0)))
      let in_h = b.let_f(height.sub(up).select(b.f(1.0), b.f(0.0)))
      let rung = b.let_f(
        b.f(0.72).sub(up.mul(b.f(14.0)).fract()).select(b.f(1.0), b.f(0.0)),
      )
      let body = b.let_f(in_col.mul(in_h).mul(rung))

      // Subtle dim unlit LCD ladder matrix behind the bars for authentic hardware depth
      let unlit_slat = b.let_f(in_col.mul(rung).mul(b.f(0.045)))
      let unlit_layer = b.let_v4(
        b.rgba(accent.scale(unlit_slat.mul(b.f(0.55))), unlit_slat),
      )

      // Golden-white peak warmth towards top of active slats
      let hot_t = b.let_f(
        up.mul(b.f(1.2)).sub(b.f(0.6)).clamp(b.f(0.0), b.f(1.0)),
      )
      let hot = b.let_v3(accent.mix(b.v3(1.0, 0.96, 0.88), hot_t))
      let bar_layer = b.let_v4(b.rgba(hot.scale(body), body))

      // Sideways + upward phosphor bloom + kick-triggered floor flash
      let spill = b.let_f(
        up
        .sub(height)
        .max(b.f(0.0))
        .neg()
        .mul(b.f(9.0))
        .exp()
        .mul(across.sub(b.f(0.35)).max(b.f(0.0)).neg().mul(b.f(14.0)).exp())
        .mul(height)
        .mul(b.f(0.45)),
      )
      let raw_age = b.let_f(b.time().sub(b.param(16)))
      let in_flash = b.let_f(
        raw_age
        .add(b.f(0.001))
        .select(b.f(0.5).sub(raw_age).select(b.f(1.0), b.f(0.0)), b.f(0.0)),
      )
      let flash = b.let_f(
        in_flash
        .mul(raw_age.max(b.f(0.0)).neg().mul(b.f(9.0)).exp())
        .mul(up.neg().mul(b.f(5.0)).exp())
        .mul(b.f(0.48)),
      )
      let glow = b.let_f(is_minimal.select(b.f(0.0), spill.add(flash)))
      let glow_layer = b.let_v4(
        b.rgba(
          accent.scale(glow),
          glow.mul(b.f(0.80)).clamp(b.f(0.0), b.f(1.0)),
        ),
      )

      // Composite crisp bars over bloom over faint unlit slat grid
      let bg_glow = b.let_v4(b.over(glow_layer, unlit_layer))
      let comp = b.let_v4(b.over(bar_layer, bg_glow))

      // Subtle animated phosphor grain at Full quality
      let grain_v = b.let_f(
        b
        .value_noise(
          b.vec2(
            px.x().mul(b.f(0.9)).add(b.time().mul(b.f(30.0))),
            px.y().mul(b.f(0.9)).add(b.time().mul(b.f(30.0))),
          ),
        )
        .sub(b.f(0.5)),
      )
      let grain_scale = b.let_f(
        is_full.select(b.f(1.0).add(grain_v.mul(b.f(0.16))), b.f(1.0)),
      )
      premul_to_straight(b, comp.rgb().scale(grain_scale), comp.w())
    },
  )
}

///|
/// Custom Hardware Shader 3: Ticked studio rotary dial (`sk16_knob`).
/// Faithfully ports Skathi's `knob.slang`: 31 radial outer scale ticks (lit up to value,
/// dim past it), glowing 270-degree value arc with soft bloom halo, brushed dark metallic
/// dome dial with top-left rim catchlight, and crisp radial pointer notch.
/// - Uniform `slot 0`: normalized value (`0.0..1.0`)
/// - Uniform `slot 1`: last touched timestamp (`EffectClock::Window(trigger_slot=1, duration_s=0.6)`)
/// - Uniform `slot 2..4`: arc accent RGB (defaults to amber `#FFB45C` when 0)
pub fn sk16_knob_effect() -> @ui_shader.EffectDef {
  @ui_shader.define_effect(
    "sk16_knob",
    caps=@ui_shader.EffectCaps::of(bleed=6.0),
    clock=@ui_shader.EffectClock::window(trigger_slot=1, duration_s=0.6),
    shade=fn(b) {
      let sz = b.let_v2(b.size())
      let v = b.let_v2(b.px().sub(sz.scale(b.f(0.5))))
      let rad_r = b.let_f(sz.x().min(sz.y()).mul(b.f(0.5)).max(b.f(1.0)))
      let r = b.let_f(v.length())
      let px = b.let_f(b.scale().max(b.f(0.8)))
      let q = b.let_f(b.quality())
      let is_full = b.let_f(b.f(0.5).sub(q))
      let is_minimal = b.let_f(q.sub(b.f(1.5)))

      let val = b.let_f(b.param(0).clamp(b.f(0.0), b.f(1.0)))
      let has_c = b.let_f(b.param(2).add(b.param(3)).add(b.param(4)))
      let accent = b.let_v3(
        b.vec3(
          has_c.select(b.param(2), b.f(1.0)),
          has_c.select(b.param(3), b.f(0.706)),
          has_c.select(b.param(4), b.f(0.361)),
        ),
      )

      // Angle normalized along the 270-degree scale (0 at bottom-left, 1 at bottom-right)
      let a_raw = b.let_f(v.y().atan2(v.x()).sub(b.f(2.3561945)))
      let a = b.let_f(a_raw.neg().select(a_raw.add(b.f(6.2831853)), a_raw))
      let t = b.let_f(a.div(b.f(4.712389)))

      // 1) Outer ring of 31 radial ticks (lit up to value, dim past it)
      let in_sweep = b.let_f(b.f(1.0167).sub(t).select(b.f(1.0), b.f(0.0)))
      let slot = b.let_f(t.mul(b.f(30.0)))
      let nearest = b.let_f(slot.add(b.f(0.5)).floor())
      let across = b.let_f(
        slot.sub(nearest).abs().div(b.f(30.0)).mul(b.f(4.712389)).mul(r),
      )
      let in_ring_lo = b.let_f(
        r.smoothstep(rad_r.mul(b.f(0.86)).sub(px), rad_r.mul(b.f(0.86))),
      )
      let in_ring_hi = b.let_f(
        b
        .f(1.0)
        .sub(r.smoothstep(rad_r.mul(b.f(0.97)), rad_r.mul(b.f(0.97)).add(px))),
      )
      let tick_w = b.let_f(
        b.f(1.0).sub(across.smoothstep(px.mul(b.f(0.30)), px.mul(b.f(0.95)))),
      )
      let tick = b.let_f(tick_w.mul(in_ring_lo).mul(in_ring_hi).mul(in_sweep))
      let lit_tick = b.let_f(
        val
        .add(b.f(0.001))
        .sub(nearest.div(b.f(30.0)))
        .select(b.f(0.75), b.f(0.18)),
      )
      let tick_a = b.let_f(tick.mul(lit_tick))
      let col0 = b.let_v4(b.rgba(b.v3(1.0, 1.0, 1.0).scale(tick_a), tick_a))

      // 2) Dark recessed arc track + glowing value arc
      let arc_r = b.let_f(rad_r.mul(b.f(0.72)))
      let thick = b.let_f(rad_r.mul(b.f(0.046)))
      let d_track = b.let_f(
        knob_arc_dist(b, v, r, t, arc_r, b.f(1.0)).sub(thick),
      )
      let track_m = b.let_f(
        b.f(0.5).sub(d_track.div(px)).clamp(b.f(0.0), b.f(1.0)),
      )
      let track_layer = b.let_v4(
        b.rgba(
          b.v3(1.0, 1.0, 1.0).scale(track_m.mul(b.f(0.075))),
          track_m.mul(b.f(0.50)),
        ),
      )
      let col1 = b.let_v4(b.over(track_layer, col0))

      let has_val = b.let_f(val.sub(b.f(0.001)).select(b.f(1.0), b.f(0.0)))
      let d_val = b.let_f(
        knob_arc_dist(b, v, r, t, arc_r, val.max(b.f(0.001))).sub(thick),
      )
      let age = b.let_f(b.time().sub(b.param(1)).max(b.f(0.0)))
      let flare = b.let_f(age.neg().mul(b.f(6.0)).exp())
      let hot = b.let_v3(
        b
        .v3(0.95, 0.95, 0.95)
        .mix(
          accent,
          b.f(0.52).add(flare.mul(b.f(0.42))).clamp(b.f(0.0), b.f(1.0)),
        ),
      )
      let bloom_raw = b.let_f(
        d_val
        .max(b.f(0.0))
        .neg()
        .div(rad_r.mul(b.f(0.09)).max(b.f(1.0)))
        .exp()
        .mul(b.f(0.24).add(flare.mul(b.f(0.50))))
        .mul(has_val),
      )
      let bloom = b.let_f(is_minimal.select(b.f(0.0), bloom_raw))
      let col1_b = b.let_v4(
        b.rgba(
          col1.rgb().add(accent.scale(bloom)),
          col1.w().add(bloom.mul(b.f(0.60))).clamp(b.f(0.0), b.f(1.0)),
        ),
      )
      let arc_body = b.let_f(
        b.f(0.5).sub(d_val.div(px)).clamp(b.f(0.0), b.f(1.0)).mul(has_val),
      )
      let arc_layer = b.let_v4(b.rgba(hot.scale(arc_body), arc_body))
      let col2 = b.let_v4(b.over(arc_layer, col1_b))

      // 3) Dark metallic dome dial body with top-left specular rim
      let dial = b.let_f(rad_r.mul(b.f(0.56)))
      let disc = b.let_f(
        b.f(0.5).sub(r.sub(dial).div(px)).clamp(b.f(0.0), b.f(1.0)),
      )
      let n = b.let_v2(v.scale(b.f(1.0).div(dial.max(b.f(1.0)))))
      let dome = b.let_f(
        b
        .f(0.5)
        .sub(n.dot(b.v2(0.5025, 0.8646)).mul(b.f(0.5)))
        .clamp(b.f(0.0), b.f(1.0)),
      )
      let face0 = b.let_v3(
        b.v3(0.045, 0.045, 0.050).mix(b.v3(0.150, 0.150, 0.165), dome.mul(dome)),
      )
      let rim = b.let_f(
        r
        .smoothstep(dial.sub(px.mul(b.f(3.0))), dial.sub(px.mul(b.f(0.5))))
        .mul(b.f(0.10).add(dome.mul(b.f(0.45)))),
      )
      let face = b.let_v3(face0.add(b.v3(1.0, 1.0, 1.0).scale(rim)))
      let dial_layer = b.let_v4(b.rgba(face.scale(disc), disc))
      let col3 = b.let_v4(b.over(dial_layer, col2))

      // 4) Crisp radial pointer indicator notch near dial rim
      let ptr_a = b.let_f(b.f(2.3561945).add(val.mul(b.f(4.712389))))
      let dir = b.let_v2(b.vec2(ptr_a.cos(), ptr_a.sin()))
      let reach = b.let_f(
        v.dot(dir).clamp(rad_r.mul(b.f(0.36)), rad_r.mul(b.f(0.50))),
      )
      let mark_d = b.let_f(
        v.sub(dir.scale(reach)).length().sub(rad_r.mul(b.f(0.024))),
      )
      let mark = b.let_f(b.f(0.5).sub(mark_d.div(px)).clamp(b.f(0.0), b.f(1.0)))
      let mark_layer = b.let_v4(
        b.rgba(b.v3(0.96, 0.96, 0.96).scale(mark), mark),
      )
      let col4 = b.let_v4(b.over(mark_layer, col3))

      // 5) Subtle soft glass highlight over dome at Full quality
      let light = b.let_v2(
        b.vec2(
          b.pointer().x().sub(b.f(0.5)).mul(sz.x()),
          b.pointer().y().sub(b.f(0.5)).mul(sz.y()),
        ),
      )
      let lv = b.let_v2(v.sub(light.scale(b.f(0.35))))
      let gloss_raw = b.let_f(
        lv
        .dot(lv)
        .neg()
        .div(dial.mul(dial).mul(b.f(0.5)).max(b.f(1.0)))
        .exp()
        .mul(b.f(0.10))
        .mul(disc),
      )
      let gloss = b.let_f(is_full.select(gloss_raw, b.f(0.0)))
      let final_rgb = b.let_v3(col4.rgb().add(b.v3(1.0, 1.0, 1.0).scale(gloss)))
      premul_to_straight(b, final_rgb, col4.w())
    },
  )
}

///|
/// Custom Hardware Shader 4: Backlit matte rubber sequencer pad (`sk16_pad`).
/// Faithfully ports Skathi's `pad.slang`: recessed matte rubber cap with subtle 1px top/bottom
/// bevel, warm diffused subsurface backlit lamp (no harsh neon whiteout), crisp bright white
/// inner playhead ring, hit-triggered flare, and soft colored spill onto the dark panel.
/// - Uniform `slot 0`: lamp intensity (`0.0..1.0`: `0.0` off, `0.50` normal, `1.0` accent)
/// - Uniform `slot 1`: playhead active flag (`0.0` or `1.0` for bright white inner ring)
/// - Uniform `slot 2`: last hit timestamp (`EffectClock::Window(trigger_slot=2, duration_s=0.45)`)
/// - Uniform `slot 3..5`: lamp tint RGB (defaults to amber `#FFB45C` when 0)
/// - Uniform `slot 6`: spill falloff in px (defaults to `10.0` when `<= 0.5`)
pub fn sk16_pad_effect() -> @ui_shader.EffectDef {
  @ui_shader.define_effect(
    "sk16_pad",
    caps=@ui_shader.EffectCaps::of(bleed=10.0),
    clock=@ui_shader.EffectClock::window(trigger_slot=2, duration_s=0.45),
    shade=fn(b) {
      let px = b.let_f(b.scale().max(b.f(0.8)))
      let sd = b.let_f(b.sd())
      let uv = b.let_v2(b.local_uv())
      let q = b.let_f(b.quality())
      let is_minimal = b.let_f(q.sub(b.f(1.5)))

      let inside = b.let_f(b.f(0.5).sub(sd.div(px)).clamp(b.f(0.0), b.f(1.0)))
      let depth = b.let_f(sd.neg().max(b.f(0.0)))

      let lamp = b.let_f(b.param(0).clamp(b.f(0.0), b.f(1.0)))
      let playing = b.let_f(b.param(1).clamp(b.f(0.0), b.f(1.0)))
      let age = b.let_f(b.time().sub(b.param(2)).max(b.f(0.0)))
      let flare = b.let_f(age.neg().mul(b.f(9.0)).exp())
      let glow = b.let_f(
        lamp.mul(b.f(0.75).add(flare.mul(b.f(0.60)))).clamp(b.f(0.0), b.f(1.0)),
      )

      let has_c = b.let_f(b.param(3).add(b.param(4)).add(b.param(5)))
      let tint = b.let_v3(
        b.vec3(
          has_c.select(b.param(3), b.f(1.0)),
          has_c.select(b.param(4), b.f(0.706)),
          has_c.select(b.param(5), b.f(0.361)),
        ),
      )

      // Dark matte rubber cap with subtle top highlight & bottom shadow bevel
      let tilt = b.let_f(uv.y().clamp(b.f(0.0), b.f(1.0)))
      let key_base = b.let_v3(
        b.v3(0.16, 0.15, 0.14).mix(b.v3(0.08, 0.075, 0.07), tilt),
      )
      let edge = b.let_f(
        b.f(1.0).sub(depth.smoothstep(b.f(0.0), px.mul(b.f(2.5)))),
      )
      let edge_k = b.let_f(b.f(0.16).mix(b.f(-0.04), tilt).mul(edge))
      let key = b.let_v3(key_base.add(b.vec3(edge_k, edge_k, edge_k)))

      // Warm diffused subsurface lamp brightest in the center
      let cx = b.let_f(uv.x().sub(b.f(0.5)).mul(b.f(2.0)))
      let cy = b.let_f(uv.y().sub(b.f(0.5)).mul(b.f(2.0)))
      let core = b.let_f(
        b
        .f(1.0)
        .sub(cx.mul(cx).add(cy.mul(cy)).mul(b.f(0.45)))
        .clamp(b.f(0.0), b.f(1.0)),
      )
      let lit = b.let_v3(
        tint.mix(
          b.v3(1.0, 1.0, 1.0),
          core
          .mul(b.f(0.18).add(flare.mul(b.f(0.50))))
          .clamp(b.f(0.0), b.f(1.0)),
        ),
      )
      let face0 = b.let_v3(
        key.mix(lit.scale(b.f(0.68).add(core.mul(b.f(0.42)))), glow),
      )

      // Subtle upper-third cap glass reflection (skipped at Minimal)
      let band = b.let_f(
        b
        .f(1.0)
        .sub(tilt.smoothstep(b.f(0.10), b.f(0.42)))
        .mul(depth.smoothstep(b.f(0.0), px.mul(b.f(3.0)))),
      )
      let glass_k = b.let_f(
        is_minimal.select(
          b.f(0.0),
          band.mul(b.f(0.035).add(glow.mul(b.f(0.10)))),
        ),
      )
      let face1 = b.let_v3(face0.add(b.vec3(glass_k, glass_k, glass_k)))

      // Crisp bright white playhead ring just inside the pad edge
      let ring = b.let_f(
        b
        .f(1.0)
        .sub(depth.smoothstep(px.mul(b.f(1.5)), px.mul(b.f(3.0))))
        .mul(playing),
      )
      let face2 = b.let_v3(face1.mix(b.v3(1.0, 1.0, 1.0), ring.mul(b.f(0.85))))

      // Soft colored backlight spill onto the surrounding dark panel
      let spill_px = b.let_f(
        b.param(6).sub(b.f(0.5)).select(b.param(6), b.f(10.0)),
      )
      let outside = b.let_f(sd.max(b.f(0.0)))
      let halo_raw = b.let_f(
        outside
        .neg()
        .div(spill_px.mul(b.f(0.42)).max(b.f(1.0)))
        .exp()
        .mul(b.f(1.0).sub(inside))
        .mul(glow)
        .mul(b.f(0.30).add(flare.mul(b.f(0.50)))),
      )
      let halo = b.let_f(is_minimal.select(b.f(0.0), halo_raw))

      let premul_rgb = b.let_v3(face2.scale(inside).add(tint.scale(halo)))
      let premul_a = b.let_f(
        inside.add(halo.mul(b.f(0.70))).clamp(b.f(0.0), b.f(1.0)),
      )
      premul_to_straight(b, premul_rgb, premul_a)
    },
  )
}
