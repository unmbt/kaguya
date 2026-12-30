///|
/// Validate static `EffectDef` constraints (non-empty name, param slots in `0..31`,
/// texture slots in `0..3`, bounded FBM octaves `1..6`, finite float literals).
pub fn EffectDef::validate(self : EffectDef) -> Result[Unit, String] {
  if self.name.length() == 0 {
    return Err("EffectDef name must be non-empty")
  }
  if self.caps.texture_count < 0 || self.caps.texture_count > 4 {
    return Err("EffectCaps.texture_count must be in 0..4")
  }
  match self.clock {
    Continuous(speed_slot~) =>
      if speed_slot >= @ui_protocol.EFFECT_PARAM_SLOTS {
        return Err("EffectClock.speed_slot out of range (0..31)")
      }
    Window(trigger_slot~, duration_s~) => {
      if trigger_slot < 0 || trigger_slot >= @ui_protocol.EFFECT_PARAM_SLOTS {
        return Err("EffectClock.trigger_slot out of range (0..31)")
      }
      if duration_s <= (0.0 : Float) {
        return Err("EffectClock.duration_s must be positive")
      }
    }
    Static => ()
  }
  if self.update_ir is Some(prog) {
    match validate_program(prog) {
      Err(msg) => return Err("update_ir: \{msg}")
      Ok(_) => ()
    }
  }
  match validate_program(self.shade_ir) {
    Err(msg) => Err("shade_ir: \{msg}")
    Ok(_) => Ok(())
  }
}

///|
fn is_finite_f32(v : Float) -> Bool {
  v == v && v > (-3.4e38 : Float) && v < (3.4e38 : Float)
}

///|
fn validate_program(prog : EffectProgram) -> Result[Unit, String] {
  for i in 0..<prog.bindings.length() {
    let (_, expr) = prog.bindings[i]
    match validate_expr(expr, i) {
      Err(msg) => return Err(msg)
      Ok(_) => ()
    }
  }
  validate_expr(prog.output, prog.bindings.length())
}

///|
fn validate_expr(expr : Expr, max_var : Int32) -> Result[Unit, String] {
  match expr {
    ConstF(v) =>
      if !is_finite_f32(v) {
        Err("non-finite float constant")
      } else {
        Ok(())
      }
    ConstV2(x, y) =>
      if !is_finite_f32(x) || !is_finite_f32(y) {
        Err("non-finite vec2 constant")
      } else {
        Ok(())
      }
    ConstV3(x, y, z) =>
      if !is_finite_f32(x) || !is_finite_f32(y) || !is_finite_f32(z) {
        Err("non-finite vec3 constant")
      } else {
        Ok(())
      }
    ConstV4(x, y, z, w) =>
      if !is_finite_f32(x) ||
        !is_finite_f32(y) ||
        !is_finite_f32(z) ||
        !is_finite_f32(w) {
        Err("non-finite vec4 constant")
      } else {
        Ok(())
      }
    Var(idx) =>
      if idx < 0 || idx >= max_var {
        Err("unbound SSA var v\{idx}")
      } else {
        Ok(())
      }
    Param(slot) =>
      if slot < 0 || slot >= @ui_protocol.EFFECT_PARAM_SLOTS {
        Err("param slot \{slot} out of range 0..31")
      } else {
        Ok(())
      }
    ParamDynamic(e) => validate_expr(e, max_var)
    SampleTexture(slot, uv) =>
      if slot < 0 || slot >= 4 {
        Err("texture slot \{slot} out of range 0..3")
      } else {
        validate_expr(uv, max_var)
      }
    Fbm(p, octaves) =>
      if octaves < 1 || octaves > 6 {
        Err("fbm octaves \{octaves} out of range 1..6")
      } else {
        validate_expr(p, max_var)
      }
    InPx
    | InLocal
    | InCentered
    | InSize
    | InScale
    | InSd
    | InTime
    | InPointer
    | InPress
    | InRelease
    | InQuality => Ok(())
    SwizzleX(a)
    | SwizzleY(a)
    | SwizzleZ(a)
    | SwizzleW(a)
    | SwizzleXY(a)
    | SwizzleXYZ(a)
    | Neg(a)
    | Floor(a)
    | Fract(a)
    | Abs(a)
    | Sin(a)
    | Cos(a)
    | Sqrt(a)
    | Exp(a)
    | Length(a)
    | Normalize(a)
    | Hash21(a)
    | ValueNoise(a)
    | SampleHistory(a)
    | SampleBackdrop(a)
    | SampleRawBackdrop(a)
    | SampleContent(a) => validate_expr(a, max_var)
    MakeV2(a, b)
    | Add(a, b)
    | Sub(a, b)
    | Mul(a, b)
    | Div(a, b)
    | Min(a, b)
    | Max(a, b)
    | Step(a, b)
    | Mod(a, b)
    | Atan2(a, b)
    | Pow(a, b)
    | Dot(a, b)
    | SdfCircle(a, b)
    | BevelNormal(a, b)
    | Over(a, b)
    | GlowFalloff(a, b) =>
      match validate_expr(a, max_var) {
        Err(m) => Err(m)
        Ok(_) => validate_expr(b, max_var)
      }
    MakeV3(a, b, c)
    | Clamp(a, b, c)
    | Mix(a, b, c)
    | Smoothstep(a, b, c)
    | Select(a, b, c)
    | SdfRoundedBox(a, b, c)
    | Smin(a, b, c)
    | OklchMix(a, b, c) =>
      match validate_expr(a, max_var) {
        Err(m) => Err(m)
        Ok(_) =>
          match validate_expr(b, max_var) {
            Err(m) => Err(m)
            Ok(_) => validate_expr(c, max_var)
          }
      }
    MakeV4(a, b, c, d) =>
      match validate_expr(a, max_var) {
        Err(m) => Err(m)
        Ok(_) =>
          match validate_expr(b, max_var) {
            Err(m) => Err(m)
            Ok(_) =>
              match validate_expr(c, max_var) {
                Err(m) => Err(m)
                Ok(_) => validate_expr(d, max_var)
              }
          }
      }
    SdfArc(a, b, c, d, e) | Palette(a, b, c, d, e) =>
      match validate_expr(a, max_var) {
        Err(m) => Err(m)
        Ok(_) =>
          match validate_expr(b, max_var) {
            Err(m) => Err(m)
            Ok(_) =>
              match validate_expr(c, max_var) {
                Err(m) => Err(m)
                Ok(_) =>
                  match validate_expr(d, max_var) {
                    Err(m) => Err(m)
                    Ok(_) => validate_expr(e, max_var)
                  }
              }
          }
      }
  }
}

///|
fn fmt_f32(v : Float) -> String {
  let clean = if is_finite_f32(v) { v } else { (0.0 : Float) }
  let s = clean.to_double().to_string()
  let mut has_dot_or_e = false
  for ch in s {
    if ch == '.' || ch == 'e' || ch == 'E' {
      has_dot_or_e = true
      break
    }
  }
  if has_dot_or_e {
    s
  } else {
    s + ".0"
  }
}

///|
fn type_name(ty : EffectValType, target : EffectTarget) -> String {
  match (ty, target) {
    (Float, _) => "float"
    (Vec2, Hlsl50 | Msl21) => "float2"
    (Vec3, Hlsl50 | Msl21) => "float3"
    (Vec4, Hlsl50 | Msl21) => "float4"
    (Vec2, Glsl330 | Gles300) => "vec2"
    (Vec3, Glsl330 | Gles300) => "vec3"
    (Vec4, Glsl330 | Gles300) => "vec4"
  }
}

///|
fn emit_expr(expr : Expr, target : EffectTarget) -> String {
  let v2 = type_name(Vec2, target)
  let v3 = type_name(Vec3, target)
  let v4 = type_name(Vec4, target)
  let is_hlsl = target == EffectTarget::Hlsl50
  let is_msl = target == EffectTarget::Msl21
  match expr {
    ConstF(x) => fmt_f32(x)
    ConstV2(x, y) => "\{v2}(\{fmt_f32(x)}, \{fmt_f32(y)})"
    ConstV3(x, y, z) => "\{v3}(\{fmt_f32(x)}, \{fmt_f32(y)}, \{fmt_f32(z)})"
    ConstV4(x, y, z, w) =>
      "\{v4}(\{fmt_f32(x)}, \{fmt_f32(y)}, \{fmt_f32(z)}, \{fmt_f32(w)})"
    Var(idx) => "v\{idx}"
    InPx => "in_px"
    InLocal => "in_local"
    InCentered => "in_centered"
    InSize => "in_size"
    InScale => "in_scale"
    InSd => "in_sd"
    InTime => "in_time"
    InPointer => "in_pointer"
    InPress => "in_press"
    InRelease => "in_release"
    InQuality => "in_quality"
    Param(slot) =>
      if is_msl {
        "kgy_param(u, \{slot})"
      } else {
        "kgy_param(\{slot})"
      }
    ParamDynamic(idx) => {
      let e = emit_expr(idx, target)
      if is_msl {
        "kgy_param(u, int(\{e}))"
      } else {
        "kgy_param(int(\{e}))"
      }
    }
    MakeV2(a, b) => "\{v2}(\{emit_expr(a, target)}, \{emit_expr(b, target)})"
    MakeV3(a, b, c) =>
      "\{v3}(\{emit_expr(a, target)}, \{emit_expr(b, target)}, \{emit_expr(c, target)})"
    MakeV4(a, b, c, d) =>
      "\{v4}(\{emit_expr(a, target)}, \{emit_expr(b, target)}, \{emit_expr(c, target)}, \{emit_expr(d, target)})"
    SwizzleX(a) => "(\{emit_expr(a, target)}).x"
    SwizzleY(a) => "(\{emit_expr(a, target)}).y"
    SwizzleZ(a) => "(\{emit_expr(a, target)}).z"
    SwizzleW(a) => "(\{emit_expr(a, target)}).w"
    SwizzleXY(a) => "(\{emit_expr(a, target)}).xy"
    SwizzleXYZ(a) => "(\{emit_expr(a, target)}).xyz"
    Neg(a) => "(-\{emit_expr(a, target)})"
    Add(a, b) => "(\{emit_expr(a, target)} + \{emit_expr(b, target)})"
    Sub(a, b) => "(\{emit_expr(a, target)} - \{emit_expr(b, target)})"
    Mul(a, b) => "(\{emit_expr(a, target)} * \{emit_expr(b, target)})"
    Div(a, b) => "(\{emit_expr(a, target)} / \{emit_expr(b, target)})"
    Min(a, b) => "min(\{emit_expr(a, target)}, \{emit_expr(b, target)})"
    Max(a, b) => "max(\{emit_expr(a, target)}, \{emit_expr(b, target)})"
    Clamp(x, lo, hi) =>
      "clamp(\{emit_expr(x, target)}, \{emit_expr(lo, target)}, \{emit_expr(hi, target)})"
    Mix(a, b, t) => {
      let fn_name = if is_hlsl { "lerp" } else { "mix" }
      "\{fn_name}(\{emit_expr(a, target)}, \{emit_expr(b, target)}, \{emit_expr(t, target)})"
    }
    Smoothstep(e0, e1, x) =>
      "smoothstep(\{emit_expr(e0, target)}, \{emit_expr(e1, target)}, \{emit_expr(x, target)})"
    Step(e, x) => "step(\{emit_expr(e, target)}, \{emit_expr(x, target)})"
    Floor(x) => "floor(\{emit_expr(x, target)})"
    Fract(x) => {
      let fn_name = if is_hlsl { "frac" } else { "fract" }
      "\{fn_name}(\{emit_expr(x, target)})"
    }
    Mod(a, b) => "kgy_mod(\{emit_expr(a, target)}, \{emit_expr(b, target)})"
    Abs(x) => "abs(\{emit_expr(x, target)})"
    Sin(x) => "sin(\{emit_expr(x, target)})"
    Cos(x) => "cos(\{emit_expr(x, target)})"
    Atan2(y, x) => {
      let fn_name = if is_hlsl || is_msl { "atan2" } else { "atan" }
      "\{fn_name}(\{emit_expr(y, target)}, \{emit_expr(x, target)})"
    }
    Sqrt(x) => "sqrt(max(\{emit_expr(x, target)}, 0.0))"
    Pow(a, b) =>
      "pow(max(\{emit_expr(a, target)}, 1e-6), \{emit_expr(b, target)})"
    Exp(x) => "exp(\{emit_expr(x, target)})"
    Dot(a, b) => "dot(\{emit_expr(a, target)}, \{emit_expr(b, target)})"
    Length(x) => "length(\{emit_expr(x, target)})"
    Normalize(x) => "normalize(\{emit_expr(x, target)})"
    Select(cond, a, b) =>
      "((\{emit_expr(cond, target)}) > 0.0 ? (\{emit_expr(a, target)}) : (\{emit_expr(b, target)}))"
    SdfCircle(p, r) =>
      "kgy_sdf_circle(\{emit_expr(p, target)}, \{emit_expr(r, target)})"
    SdfRoundedBox(p, b, r) =>
      "kgy_sdf_rounded_box(\{emit_expr(p, target)}, \{emit_expr(b, target)}, \{emit_expr(r, target)})"
    SdfArc(p, start_a, sweep_a, r, th) =>
      "kgy_sdf_arc(\{emit_expr(p, target)}, \{emit_expr(start_a, target)}, \{emit_expr(sweep_a, target)}, \{emit_expr(r, target)}, \{emit_expr(th, target)})"
    Smin(a, b, k) =>
      "kgy_smin(\{emit_expr(a, target)}, \{emit_expr(b, target)}, \{emit_expr(k, target)})"
    Hash21(p) => "kgy_hash21(\{emit_expr(p, target)})"
    ValueNoise(p) => "kgy_value_noise(\{emit_expr(p, target)})"
    Fbm(p, octaves) => "kgy_fbm(\{emit_expr(p, target)}, \{octaves})"
    OklchMix(c1, c2, t) =>
      "kgy_oklch_mix(\{emit_expr(c1, target)}, \{emit_expr(c2, target)}, \{emit_expr(t, target)})"
    Palette(t, a, b, c, d) =>
      "kgy_palette(\{emit_expr(t, target)}, \{emit_expr(a, target)}, \{emit_expr(b, target)}, \{emit_expr(c, target)}, \{emit_expr(d, target)})"
    BevelNormal(sd, bevel_px) =>
      "kgy_bevel_normal(\{emit_expr(sd, target)}, \{emit_expr(bevel_px, target)})"
    Over(fg, bg) =>
      "kgy_over(\{emit_expr(fg, target)}, \{emit_expr(bg, target)})"
    GlowFalloff(d, f) =>
      "kgy_glow_falloff(\{emit_expr(d, target)}, \{emit_expr(f, target)})"
    SampleHistory(uv) => emit_sample("u_history", uv, target, repeat=false)
    SampleBackdrop(uv) => emit_backdrop_sample("u_backdrop", uv, target)
    SampleRawBackdrop(uv) => emit_backdrop_sample("u_raw_backdrop", uv, target)
    SampleContent(uv) => emit_sample("u_content", uv, target, repeat=false)
    SampleTexture(slot, uv) =>
      emit_sample("u_tex\{slot}", uv, target, repeat=true)
  }
}

///|
fn emit_backdrop_sample(
  tex_name : String,
  uv : Expr,
  target : EffectTarget,
) -> String {
  let uv_s = emit_expr(uv, target)
  match target {
    Hlsl50 =>
      "\{tex_name}.Sample(u_samp, clamp(u_rect_vp.xy + (\{uv_s}) * u_rect_vp.zw, 0.001, 0.999))"
    Glsl330 | Gles300 =>
      "texture(\{tex_name}, kgy_gl_uv(clamp(u_rect_vp.xy + (\{uv_s}) * u_rect_vp.zw, 0.001, 0.999)))"
    Msl21 =>
      "\{tex_name}.sample(u_samp, clamp(u.u_rect_vp.xy + (\{uv_s}) * u.u_rect_vp.zw, 0.001f, 0.999f))"
  }
}

///|
fn emit_sample(
  tex_name : String,
  uv : Expr,
  target : EffectTarget,
  repeat~ : Bool,
) -> String {
  let uv_s = emit_expr(uv, target)
  match target {
    Hlsl50 => {
      let samp = if repeat { "u_samp_repeat" } else { "u_samp" }
      "\{tex_name}.Sample(\{samp}, \{uv_s})"
    }
    Glsl330 | Gles300 =>
      if repeat {
        "texture(\{tex_name}, \{uv_s})"
      } else {
        "texture(\{tex_name}, kgy_gl_uv(\{uv_s}))"
      }
    Msl21 => {
      let samp = if repeat { "u_samp_repeat" } else { "u_samp" }
      "\{tex_name}.sample(\{samp}, \{uv_s})"
    }
  }
}

///|
fn emit_program_body(
  sb : StringBuilder,
  prog : EffectProgram,
  target : EffectTarget,
  apply_rounded_clip~ : Bool = false,
) -> Unit {
  for i in 0..<prog.bindings.length() {
    let (ty, expr) = prog.bindings[i]
    sb.write_string("  \{type_name(ty, target)} v\{i} = ")
    sb.write_string(emit_expr(expr, target))
    sb.write_string(";\n")
  }
  if apply_rounded_clip {
    let v4 = type_name(Vec4, target)
    sb.write_string("  \{v4} kgy_res = ")
    sb.write_string(emit_expr(prog.output, target))
    sb.write_string(";\n")
    match target {
      Hlsl50 | Glsl330 | Gles300 =>
        sb.write_string(
          "  if (u_extra.z <= 0.01 && u_extra.y > 0.01) {\n    kgy_res.a *= clamp(0.5 - in_sd, 0.0, 1.0);\n  }\n",
        )
      Msl21 =>
        sb.write_string(
          "  if (u.u_extra.z <= 0.01f && u.u_extra.y > 0.01f) {\n    kgy_res.a *= clamp(0.5f - in_sd, 0.0f, 1.0f);\n  }\n",
        )
    }
    sb.write_string("  return kgy_res;\n")
  } else {
    sb.write_string("  return ")
    sb.write_string(emit_expr(prog.output, target))
    sb.write_string(";\n")
  }
}

///|
fn hlsl_preamble() -> String {
  let s =
    #|cbuffer KgyEffectCB : register(b0) {
    #|  float4 u_meta;     // (size_x, size_y, scale, time)
    #|  float4 u_pointer;  // (ptr_x, ptr_y, press, release)
    #|  float4 u_extra;    // (quality, radius, bleed, 0)
    #|  float4 u_rect_vp;  // (rect_x / vp_w, rect_y / vp_h, rect_w / vp_w, rect_h / vp_h)
    #|  float4 u_params[8];
    #|};
    #|Texture2D u_tex0 : register(t0);
    #|Texture2D u_tex1 : register(t1);
    #|Texture2D u_tex2 : register(t2);
    #|Texture2D u_tex3 : register(t3);
    #|Texture2D u_backdrop : register(t4);
    #|Texture2D u_raw_backdrop : register(t5);
    #|Texture2D u_content : register(t6);
    #|Texture2D u_history : register(t7);
    #|SamplerState u_samp : register(s0);
    #|SamplerState u_samp_repeat : register(s1);
    #|struct PSIn {
    #|  float4 pos : SV_Position;
    #|  float2 local_uv : TEXCOORD0;
    #|  float2 px_pos : TEXCOORD1;
    #|  float sd : TEXCOORD2;
    #|};
    #|float kgy_param(int i) {
    #|  int ci = clamp(i, 0, 31);
    #|  float4 v = u_params[ci >> 2];
    #|  int lane = ci & 3;
    #|  return lane == 0 ? v.x : (lane == 1 ? v.y : (lane == 2 ? v.z : v.w));
    #|}
    #|float kgy_mod(float x, float y) { float d = max(abs(y), 1e-6); return x - d * floor(x / d); }
    #|float kgy_sdf_circle(float2 p, float r) { return length(p) - r; }
    #|float kgy_sdf_rounded_box(float2 p, float2 b, float r) {
    #|  float2 q = abs(p) - b + float2(r, r);
    #|  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    #|}
    #|float kgy_sdf_arc(float2 p, float start_a, float sweep_a, float rad, float th) {
    #|  float half_sw = clamp(abs(sweep_a) * 0.5, 0.001, 3.14159265);
    #|  float mid_a = start_a + sweep_a * 0.5;
    #|  float c0 = cos(-mid_a), s0 = sin(-mid_a);
    #|  float2 rp = float2(p.x * c0 - p.y * s0, p.x * s0 + p.y * c0);
    #|  rp.y = abs(rp.y);
    #|  float2 sc = float2(cos(half_sw), sin(half_sw));
    #|  float k = (sc.y * rp.x > sc.x * rp.y) ? dot(rp, sc) : length(rp);
    #|  return sqrt(max(dot(rp, rp) + rad * rad - 2.0 * rad * k, 0.0)) - th;
    #|}
    #|float kgy_smin(float a, float b, float k) {
    #|  float h = clamp(0.5 + 0.5 * (b - a) / max(k, 1e-5), 0.0, 1.0);
    #|  return lerp(b, a, h) - k * h * (1.0 - h);
    #|}
    #|float kgy_hash21(float2 p) {
    #|  p = frac(p * float2(123.34, 456.21));
    #|  p += dot(p, p + 45.32);
    #|  return frac(p.x * p.y);
    #|}
    #|float kgy_value_noise(float2 p) {
    #|  float2 i = floor(p), f = frac(p);
    #|  float2 u = f * f * (3.0 - 2.0 * f);
    #|  float a = kgy_hash21(i);
    #|  float b = kgy_hash21(i + float2(1.0, 0.0));
    #|  float c = kgy_hash21(i + float2(0.0, 1.0));
    #|  float d = kgy_hash21(i + float2(1.0, 1.0));
    #|  return lerp(lerp(a, b, u.x), lerp(c, d, u.x), u.y);
    #|}
    #|float kgy_fbm(float2 p, int octaves) {
    #|  float acc = 0.0, amp = 0.5;
    #|  float2 q = p;
    #|  [unroll] for (int i = 0; i < 6; i++) {
    #|    if (i < octaves) { acc += amp * kgy_value_noise(q); q = q * 2.03 + float2(17.1, 31.7); amp *= 0.5; }
    #|  }
    #|  return acc;
    #|}
    #|float3 kgy_oklch_mix(float3 c1, float3 c2, float t) {
    #|  float u = clamp(t, 0.0, 1.0);
    #|  float3 a = pow(max(c1, 1e-5), 0.4545);
    #|  float3 b = pow(max(c2, 1e-5), 0.4545);
    #|  return pow(max(lerp(a, b, u), 0.0), 2.2);
    #|}
    #|float3 kgy_palette(float t, float3 a, float3 b, float3 c, float3 d) {
    #|  return clamp(a + b * cos(6.2831853 * (c * t + d)), 0.0, 1.0);
    #|}
    #|float3 kgy_bevel_normal(float sd, float bevel_px) {
    #|  float2 g = float2(ddx(sd), ddy(sd));
    #|  float gl = max(length(g), 1e-4);
    #|  float edge = clamp(1.0 - max(-sd, 0.0) / max(bevel_px, 1.0), 0.0, 1.0);
    #|  float2 nxy = (g / gl) * edge;
    #|  return normalize(float3(nxy, sqrt(max(1.0 - dot(nxy, nxy), 0.01))));
    #|}
    #|float4 kgy_over(float4 fg, float4 bg) { return fg + bg * (1.0 - fg.a); }
    #|float kgy_glow_falloff(float d, float f) { return exp(-max(d, 0.0) / max(f, 1e-4)); }
    #|
  s
}

///|
fn glsl_preamble(is_es : Bool) -> String {
  let header = if is_es {
    "#version 300 es\nprecision highp float;\n"
  } else {
    "#version 330 core\n"
  }
  let body =
    #|uniform vec4 u_meta;
    #|uniform vec4 u_pointer;
    #|uniform vec4 u_extra;
    #|uniform vec4 u_rect_vp;
    #|uniform float u_params[32];
    #|uniform sampler2D u_tex0;
    #|uniform sampler2D u_tex1;
    #|uniform sampler2D u_tex2;
    #|uniform sampler2D u_tex3;
    #|uniform sampler2D u_backdrop;
    #|uniform sampler2D u_raw_backdrop;
    #|uniform sampler2D u_content;
    #|uniform sampler2D u_history;
    #|in vec2 v_local_uv;
    #|in vec2 v_px_pos;
    #|in float v_sd;
    #|out vec4 frag_color;
    #|float kgy_param(int i) { return u_params[clamp(i, 0, 31)]; }
    #|vec2 kgy_gl_uv(vec2 uv) { return vec2(uv.x, 1.0 - uv.y); }
    #|float kgy_mod(float x, float y) { float d = max(abs(y), 1e-6); return x - d * floor(x / d); }
    #|float kgy_sdf_circle(vec2 p, float r) { return length(p) - r; }
    #|float kgy_sdf_rounded_box(vec2 p, vec2 b, float r) {
    #|  vec2 q = abs(p) - b + vec2(r);
    #|  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    #|}
    #|float kgy_sdf_arc(vec2 p, float start_a, float sweep_a, float rad, float th) {
    #|  float half_sw = clamp(abs(sweep_a) * 0.5, 0.001, 3.14159265);
    #|  float mid_a = start_a + sweep_a * 0.5;
    #|  float c0 = cos(-mid_a), s0 = sin(-mid_a);
    #|  vec2 rp = vec2(p.x * c0 - p.y * s0, p.x * s0 + p.y * c0);
    #|  rp.y = abs(rp.y);
    #|  vec2 sc = vec2(cos(half_sw), sin(half_sw));
    #|  float k = (sc.y * rp.x > sc.x * rp.y) ? dot(rp, sc) : length(rp);
    #|  return sqrt(max(dot(rp, rp) + rad * rad - 2.0 * rad * k, 0.0)) - th;
    #|}
    #|float kgy_smin(float a, float b, float k) {
    #|  float h = clamp(0.5 + 0.5 * (b - a) / max(k, 1e-5), 0.0, 1.0);
    #|  return mix(b, a, h) - k * h * (1.0 - h);
    #|}
    #|float kgy_hash21(vec2 p) {
    #|  p = fract(p * vec2(123.34, 456.21));
    #|  p += dot(p, p + 45.32);
    #|  return fract(p.x * p.y);
    #|}
    #|float kgy_value_noise(vec2 p) {
    #|  vec2 i = floor(p), f = fract(p);
    #|  vec2 u = f * f * (3.0 - 2.0 * f);
    #|  float a = kgy_hash21(i);
    #|  float b = kgy_hash21(i + vec2(1.0, 0.0));
    #|  float c = kgy_hash21(i + vec2(0.0, 1.0));
    #|  float d = kgy_hash21(i + vec2(1.0, 1.0));
    #|  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
    #|}
    #|float kgy_fbm(vec2 p, int octaves) {
    #|  float acc = 0.0, amp = 0.5;
    #|  vec2 q = p;
    #|  for (int i = 0; i < 6; i++) {
    #|    if (i < octaves) { acc += amp * kgy_value_noise(q); q = q * 2.03 + vec2(17.1, 31.7); amp *= 0.5; }
    #|  }
    #|  return acc;
    #|}
    #|vec3 kgy_oklch_mix(vec3 c1, vec3 c2, float t) {
    #|  float u = clamp(t, 0.0, 1.0);
    #|  vec3 a = pow(max(c1, vec3(1e-5)), vec3(0.4545));
    #|  vec3 b = pow(max(c2, vec3(1e-5)), vec3(0.4545));
    #|  return pow(max(mix(a, b, u), vec3(0.0)), vec3(2.2));
    #|}
    #|vec3 kgy_palette(float t, vec3 a, vec3 b, vec3 c, vec3 d) {
    #|  return clamp(a + b * cos(6.2831853 * (c * t + d)), 0.0, 1.0);
    #|}
    #|vec3 kgy_bevel_normal(float sd, float bevel_px) {
    #|  vec2 g = vec2(dFdx(sd), -dFdy(sd));
    #|  float gl = max(length(g), 1e-4);
    #|  float edge = clamp(1.0 - max(-sd, 0.0) / max(bevel_px, 1.0), 0.0, 1.0);
    #|  vec2 nxy = (g / gl) * edge;
    #|  return normalize(vec3(nxy, sqrt(max(1.0 - dot(nxy, nxy), 0.01))));
    #|}
    #|vec4 kgy_over(vec4 fg, vec4 bg) { return fg + bg * (1.0 - fg.a); }
    #|float kgy_glow_falloff(float d, float f) { return exp(-max(d, 0.0) / max(f, 1e-4)); }
    #|
  header + body
}

///|
fn msl_preamble() -> String {
  let s =
    #|#include <metal_stdlib>
    #|using namespace metal;
    #|struct KgyEffectUniforms {
    #|  float4 u_meta;
    #|  float4 u_pointer;
    #|  float4 u_extra;
    #|  float4 u_rect_vp;
    #|  float u_params[32];
    #|};
    #|struct KgyEffectIn {
    #|  float4 pos [[position]];
    #|  float2 local_uv;
    #|  float2 px_pos;
    #|  float sd;
    #|};
    #|inline float kgy_param(constant KgyEffectUniforms& u, int i) { return u.u_params[clamp(i, 0, 31)]; }
    #|inline float kgy_mod(float x, float y) { float d = max(abs(y), 1e-6f); return x - d * floor(x / d); }
    #|inline float kgy_sdf_circle(float2 p, float r) { return length(p) - r; }
    #|inline float kgy_sdf_rounded_box(float2 p, float2 b, float r) {
    #|  float2 q = abs(p) - b + float2(r);
    #|  return length(max(q, 0.0f)) + min(max(q.x, q.y), 0.0f) - r;
    #|}
    #|inline float kgy_sdf_arc(float2 p, float start_a, float sweep_a, float rad, float th) {
    #|  float half_sw = clamp(abs(sweep_a) * 0.5f, 0.001f, 3.14159265f);
    #|  float mid_a = start_a + sweep_a * 0.5f;
    #|  float c0 = cos(-mid_a), s0 = sin(-mid_a);
    #|  float2 rp = float2(p.x * c0 - p.y * s0, p.x * s0 + p.y * c0);
    #|  rp.y = abs(rp.y);
    #|  float2 sc = float2(cos(half_sw), sin(half_sw));
    #|  float k = (sc.y * rp.x > sc.x * rp.y) ? dot(rp, sc) : length(rp);
    #|  return sqrt(max(dot(rp, rp) + rad * rad - 2.0f * rad * k, 0.0f)) - th;
    #|}
    #|inline float kgy_smin(float a, float b, float k) {
    #|  float h = clamp(0.5f + 0.5f * (b - a) / max(k, 1e-5f), 0.0f, 1.0f);
    #|  return mix(b, a, h) - k * h * (1.0f - h);
    #|}
    #|inline float kgy_hash21(float2 p) {
    #|  p = fract(p * float2(123.34f, 456.21f));
    #|  p += dot(p, p + 45.32f);
    #|  return fract(p.x * p.y);
    #|}
    #|inline float kgy_value_noise(float2 p) {
    #|  float2 i = floor(p), f = fract(p);
    #|  float2 u = f * f * (3.0f - 2.0f * f);
    #|  float a = kgy_hash21(i);
    #|  float b = kgy_hash21(i + float2(1.0f, 0.0f));
    #|  float c = kgy_hash21(i + float2(0.0f, 1.0f));
    #|  float d = kgy_hash21(i + float2(1.0f, 1.0f));
    #|  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
    #|}
    #|inline float kgy_fbm(float2 p, int octaves) {
    #|  float acc = 0.0f, amp = 0.5f;
    #|  float2 q = p;
    #|  for (int i = 0; i < 6; i++) {
    #|    if (i < octaves) { acc += amp * kgy_value_noise(q); q = q * 2.03f + float2(17.1f, 31.7f); amp *= 0.5f; }
    #|  }
    #|  return acc;
    #|}
    #|inline float3 kgy_oklch_mix(float3 c1, float3 c2, float t) {
    #|  float u = clamp(t, 0.0f, 1.0f);
    #|  float3 a = pow(max(c1, float3(1e-5f)), float3(0.4545f));
    #|  float3 b = pow(max(c2, float3(1e-5f)), float3(0.4545f));
    #|  return pow(max(mix(a, b, u), float3(0.0f)), float3(2.2f));
    #|}
    #|inline float3 kgy_palette(float t, float3 a, float3 b, float3 c, float3 d) {
    #|  return clamp(a + b * cos(6.2831853f * (c * t + d)), 0.0f, 1.0f);
    #|}
    #|inline float3 kgy_bevel_normal(float sd, float bevel_px) {
    #|  float2 g = float2(dfdx(sd), dfdy(sd));
    #|  float gl = max(length(g), 1e-4f);
    #|  float edge = clamp(1.0f - max(-sd, 0.0f) / max(bevel_px, 1.0f), 0.0f, 1.0f);
    #|  float2 nxy = (g / gl) * edge;
    #|  return normalize(float3(nxy, sqrt(max(1.0f - dot(nxy, nxy), 0.01f))));
    #|}
    #|inline float4 kgy_over(float4 fg, float4 bg) { return fg + bg * (1.0f - fg.a); }
    #|inline float kgy_glow_falloff(float d, float f) { return exp(-max(d, 0.0f) / max(f, 1e-4f)); }
    #|
  s
}

///|
fn emit_input_prologue(sb : StringBuilder, target : EffectTarget) -> Unit {
  let code = match target {
    Hlsl50 => {
      let s =
        #|  float2 in_px = inp.px_pos;
        #|  float2 in_local = inp.local_uv;
        #|  float2 in_size = max(u_meta.xy, float2(1.0, 1.0));
        #|  float in_min_dim = max(min(in_size.x, in_size.y), 1.0);
        #|  float2 in_centered = (in_px - in_size * 0.5) / (in_min_dim * 0.5);
        #|  float in_scale = u_meta.z;
        #|  float2 kgy_hs = in_size * 0.5;
        #|  float kgy_r = clamp(u_extra.y, 0.0, min(kgy_hs.x, kgy_hs.y));
        #|  float in_sd = kgy_sdf_rounded_box(in_px - kgy_hs, kgy_hs, kgy_r);
        #|  float in_time = u_meta.w;
        #|  float2 in_pointer = u_pointer.xy;
        #|  float in_press = u_pointer.z;
        #|  float in_release = u_pointer.w;
        #|  float in_quality = u_extra.x;
        #|
      s
    }
    Glsl330 | Gles300 => {
      let s =
        #|  vec2 in_px = v_px_pos;
        #|  vec2 in_local = v_local_uv;
        #|  vec2 in_size = max(u_meta.xy, vec2(1.0, 1.0));
        #|  float in_min_dim = max(min(in_size.x, in_size.y), 1.0);
        #|  vec2 in_centered = (in_px - in_size * 0.5) / (in_min_dim * 0.5);
        #|  float in_scale = u_meta.z;
        #|  vec2 kgy_hs = in_size * 0.5;
        #|  float kgy_r = clamp(u_extra.y, 0.0, min(kgy_hs.x, kgy_hs.y));
        #|  float in_sd = kgy_sdf_rounded_box(in_px - kgy_hs, kgy_hs, kgy_r);
        #|  float in_time = u_meta.w;
        #|  vec2 in_pointer = u_pointer.xy;
        #|  float in_press = u_pointer.z;
        #|  float in_release = u_pointer.w;
        #|  float in_quality = u_extra.x;
        #|
      s
    }
    Msl21 => {
      let s =
        #|  float2 in_px = inp.px_pos;
        #|  float2 in_local = inp.local_uv;
        #|  float2 in_size = max(u.u_meta.xy, float2(1.0f, 1.0f));
        #|  float in_min_dim = max(min(in_size.x, in_size.y), 1.0f);
        #|  float2 in_centered = (in_px - in_size * 0.5f) / (in_min_dim * 0.5f);
        #|  float in_scale = u.u_meta.z;
        #|  float2 kgy_hs = in_size * 0.5f;
        #|  float kgy_r = clamp(u.u_extra.y, 0.0f, min(kgy_hs.x, kgy_hs.y));
        #|  float in_sd = kgy_sdf_rounded_box(in_px - kgy_hs, kgy_hs, kgy_r);
        #|  float in_time = u.u_meta.w;
        #|  float2 in_pointer = u.u_pointer.xy;
        #|  float in_press = u.u_pointer.z;
        #|  float in_release = u.u_pointer.w;
        #|  float in_quality = u.u_extra.x;
        #|
      s
    }
  }
  sb.write_string(code)
}

///|
/// Compile an `EffectDef` (shade pass, or optional ping-pong history `update` pass when `update_pass=true`)
/// to portable backend shader source (`HLSL 5.0`, `GLSL 330`, `GLES 300`, or `MSL 2.1`).
pub fn compile_effect(
  def : EffectDef,
  target : EffectTarget,
  update_pass~ : Bool = false,
) -> String {
  let prog = if update_pass {
    match def.update_ir {
      Some(u) => u
      None => def.shade_ir
    }
  } else {
    def.shade_ir
  }
  let sb = StringBuilder(capacity=4096)
  let apply_clip = !update_pass
  match target {
    Hlsl50 => {
      sb.write_string("// Kaguya ui_shader: \{def.name}\n")
      sb.write_string(hlsl_preamble())
      let fn_name = if update_pass { "ps_effect_update" } else { "ps_effect" }
      sb.write_string("float4 \{fn_name}(PSIn inp) : SV_Target {\n")
      emit_input_prologue(sb, target)
      emit_program_body(sb, prog, target, apply_rounded_clip=apply_clip)
      sb.write_string("}\n")
    }
    Glsl330 | Gles300 => {
      sb.write_string(glsl_preamble(target == EffectTarget::Gles300))
      sb.write_string("// Kaguya ui_shader: \{def.name}\n")
      sb.write_string("vec4 kgy_eval() {\n")
      emit_input_prologue(sb, target)
      emit_program_body(sb, prog, target, apply_rounded_clip=apply_clip)
      sb.write_string("}\nvoid main() { frag_color = kgy_eval(); }\n")
    }
    Msl21 => {
      sb.write_string("// Kaguya ui_shader: \{def.name}\n")
      sb.write_string(msl_preamble())
      let fn_name = if update_pass { "ps_effect_update" } else { "ps_effect" }
      sb.write_string(
        "fragment float4 \{fn_name}(KgyEffectIn inp [[stage_in]], constant KgyEffectUniforms& u [[buffer(0)]], texture2d<float> u_tex0 [[texture(0)]], texture2d<float> u_tex1 [[texture(1)]], texture2d<float> u_tex2 [[texture(2)]], texture2d<float> u_tex3 [[texture(3)]], texture2d<float> u_backdrop [[texture(4)]], texture2d<float> u_raw_backdrop [[texture(5)]], texture2d<float> u_content [[texture(6)]], texture2d<float> u_history [[texture(7)]], sampler u_samp [[sampler(0)]], sampler u_samp_repeat [[sampler(1)]]) {\n",
      )
      emit_input_prologue(sb, target)
      emit_program_body(sb, prog, target, apply_rounded_clip=apply_clip)
      sb.write_string("}\n")
    }
  }
  sb.to_string()
}
