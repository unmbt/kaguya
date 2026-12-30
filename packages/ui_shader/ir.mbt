///|
/// Resource capability flags declared on a custom shader `EffectDef`.
/// Backends allocate offscreen targets only for capabilities explicitly requested.
#derive(Eq, Debug)
pub(all) struct EffectCaps {
  needs_backdrop : Bool
  needs_raw_backdrop : Bool
  needs_content : Bool
  needs_history : Bool
  bleed_px : Float
  texture_count : Int32
}

///|
/// Construct an `EffectCaps` descriptor with zero-cost defaults.
pub fn EffectCaps::of(
  backdrop~ : Bool = false,
  raw_backdrop~ : Bool = false,
  content~ : Bool = false,
  history~ : Bool = false,
  bleed~ : Float = 0.0,
  textures~ : Int32 = 0,
) -> EffectCaps {
  let clamped_tex = if textures < 0 {
    0
  } else if textures > 4 {
    4
  } else {
    textures
  }
  {
    needs_backdrop: backdrop,
    needs_raw_backdrop: raw_backdrop,
    needs_content: content,
    needs_history: history,
    bleed_px: if bleed > (0.0 : Float) {
      bleed
    } else {
      (0.0 : Float)
    },
    texture_count: clamped_tex,
  }
}

///|
/// Mandatory on-demand animation clock policy preventing idle 120Hz wakeups.
#derive(Eq, Debug)
pub(all) enum EffectClock {
  /// Redraws strictly on layout or uniform parameter changes (0 background wakeups).
  Static
  /// Render-thread advances `time` automatically while `speed_slot < 0` or `params[speed_slot] > 0.0`.
  Continuous(speed_slot~ : Int32)
  /// Render-thread advances `time` only while `time - params[trigger_slot] < duration_s`, then sleeps.
  Window(trigger_slot~ : Int32, duration_s~ : Float)
}

///|
/// Static effect clock (zero timer wakeups).
pub fn EffectClock::static_clock() -> EffectClock {
  Static
}

///|
/// Continuous render-thread animation clock optionally gated by `params[speed_slot] > 0`.
pub fn EffectClock::continuous(speed_slot~ : Int32 = -1) -> EffectClock {
  Continuous(speed_slot~)
}

///|
/// Finite active animation window triggered when `params[trigger_slot]` is updated.
pub fn EffectClock::window(
  trigger_slot~ : Int32,
  duration_s~ : Float = 0.45,
) -> EffectClock {
  Window(
    trigger_slot~,
    duration_s=if duration_s > (0.01 : Float) {
      duration_s
    } else {
      (0.01 : Float)
    },
  )
}

///|
/// Supported GPU shader compilation targets for `compile_effect`.
#derive(Eq, Debug)
pub(all) enum EffectTarget {
  Hlsl50
  Glsl330
  Gles300
  Msl21
}

///|
/// RGBA8 texture resource bindable to texture slots `0..3` (supports tiling noise/frost maps).
#derive(Eq, Debug)
pub(all) struct EffectTexture {
  width : Int32
  height : Int32
  rgba : Bytes
  repeat : Bool
}

///|
/// Create a tiling procedural value-noise RGBA8 texture (`size x size`) for frost/grain shaders.
pub fn EffectTexture::noise_tile(
  size~ : Int32 = 32,
  seed~ : UInt32 = 1337U,
) -> EffectTexture {
  let s = if size < 4 { 4 } else if size > 256 { 256 } else { size }
  let pixels = FixedArray::make(s * s * 4, b'\x00')
  let mut state = if seed == 0U { 1U } else { seed }
  for i in 0..<(s * s) {
    state = state ^ (state << 13)
    state = state ^ (state >> 17)
    state = state ^ (state << 5)
    let v = (state & 0xFFU).reinterpret_as_int().to_byte()
    let v2 = ((state >> 8) & 0xFFU).reinterpret_as_int().to_byte()
    let v3 = ((state >> 16) & 0xFFU).reinterpret_as_int().to_byte()
    let off = i * 4
    pixels[off] = v
    pixels[off + 1] = v2
    pixels[off + 2] = v3
    pixels[off + 3] = b'\xFF'
  }
  { width: s, height: s, rgba: Bytes::from_array(pixels), repeat: true, }
}

///|
/// Value types inside the restricted typed `EffectIR`.
#derive(Eq, Debug)
pub(all) enum EffectValType {
  Float
  Vec2
  Vec3
  Vec4
}

///|
/// Restricted pure fragment shader expression AST (no unbounded loops, no pointers, 100% portable).
#derive(Eq, Debug)
pub(all) enum Expr {
  ConstF(Float)
  ConstV2(Float, Float)
  ConstV3(Float, Float, Float)
  ConstV4(Float, Float, Float, Float)
  Var(Int32)
  InPx
  InLocal
  InCentered
  InSize
  InScale
  InSd
  InTime
  InPointer
  InPress
  InRelease
  InQuality
  Param(Int32)
  ParamDynamic(Expr)
  MakeV2(Expr, Expr)
  MakeV3(Expr, Expr, Expr)
  MakeV4(Expr, Expr, Expr, Expr)
  SwizzleX(Expr)
  SwizzleY(Expr)
  SwizzleZ(Expr)
  SwizzleW(Expr)
  SwizzleXY(Expr)
  SwizzleXYZ(Expr)
  Neg(Expr)
  Add(Expr, Expr)
  Sub(Expr, Expr)
  Mul(Expr, Expr)
  Div(Expr, Expr)
  Min(Expr, Expr)
  Max(Expr, Expr)
  Clamp(Expr, Expr, Expr)
  Mix(Expr, Expr, Expr)
  Smoothstep(Expr, Expr, Expr)
  Step(Expr, Expr)
  Floor(Expr)
  Fract(Expr)
  Mod(Expr, Expr)
  Abs(Expr)
  Sin(Expr)
  Cos(Expr)
  Atan2(Expr, Expr)
  Sqrt(Expr)
  Pow(Expr, Expr)
  Exp(Expr)
  Dot(Expr, Expr)
  Length(Expr)
  Normalize(Expr)
  Select(Expr, Expr, Expr)
  SdfCircle(Expr, Expr)
  SdfRoundedBox(Expr, Expr, Expr)
  SdfArc(Expr, Expr, Expr, Expr, Expr)
  Smin(Expr, Expr, Expr)
  Hash21(Expr)
  ValueNoise(Expr)
  Fbm(Expr, Int32)
  OklchMix(Expr, Expr, Expr)
  Palette(Expr, Expr, Expr, Expr, Expr)
  BevelNormal(Expr, Expr)
  Over(Expr, Expr)
  GlowFalloff(Expr, Expr)
  SampleHistory(Expr)
  SampleBackdrop(Expr)
  SampleRawBackdrop(Expr)
  SampleContent(Expr)
  SampleTexture(Int32, Expr)
}

///|
/// Strongly typed scalar float expression handle for the `ShaderBuilder` EDSL.
#derive(Eq, Debug)
pub struct FExpr {
  raw : Expr
}

///|
/// Strongly typed `vec2` expression handle for the `ShaderBuilder` EDSL.
#derive(Eq, Debug)
pub struct V2Expr {
  raw : Expr
}

///|
/// Strongly typed `vec3` expression handle for the `ShaderBuilder` EDSL.
#derive(Eq, Debug)
pub struct V3Expr {
  raw : Expr
}

///|
/// Strongly typed `vec4` expression handle for the `ShaderBuilder` EDSL.
#derive(Eq, Debug)
pub struct V4Expr {
  raw : Expr
}

///|
/// SSA fragment shader program composed of immutable local bindings and a final `vec4` RGBA output.
#derive(Eq, Debug)
pub(all) struct EffectProgram {
  bindings : Array[(EffectValType, Expr)]
  output : Expr
}

///|
/// Complete declarative 2D fragment shader effect definition (with optional ping-pong history update pass).
#derive(Eq, Debug)
pub(all) struct EffectDef {
  name : String
  id : UInt32
  caps : EffectCaps
  clock : EffectClock
  update_ir : EffectProgram?
  shade_ir : EffectProgram
}

///|
fn hash_effect_name(name : String) -> UInt32 {
  let mut h : UInt32 = 2166136261U
  for ch in name {
    h = (h ^ ch.to_int().reinterpret_as_uint()) * 16777619U
  }
  if h == 0U {
    1U
  } else {
    h
  }
}

///|
/// Ergonomic SSA builder for constructing type-checked `EffectProgram` IR without AST tree blowup.
struct ShaderBuilder {
  bindings : Array[(EffectValType, Expr)]
}

///|
/// Create an empty `ShaderBuilder`.
pub fn ShaderBuilder::new() -> ShaderBuilder {
  { bindings: [], }
}

///|
/// Bind a named SSA scalar `float` variable.
pub fn ShaderBuilder::let_f(self : ShaderBuilder, v : FExpr) -> FExpr {
  let idx = self.bindings.length()
  self.bindings.push((EffectValType::Float, v.raw))
  { raw: Expr::Var(idx), }
}

///|
/// Bind a named SSA `vec2` variable.
pub fn ShaderBuilder::let_v2(self : ShaderBuilder, v : V2Expr) -> V2Expr {
  let idx = self.bindings.length()
  self.bindings.push((EffectValType::Vec2, v.raw))
  { raw: Expr::Var(idx), }
}

///|
/// Bind a named SSA `vec3` variable.
pub fn ShaderBuilder::let_v3(self : ShaderBuilder, v : V3Expr) -> V3Expr {
  let idx = self.bindings.length()
  self.bindings.push((EffectValType::Vec3, v.raw))
  { raw: Expr::Var(idx), }
}

///|
/// Bind a named SSA `vec4` variable.
pub fn ShaderBuilder::let_v4(self : ShaderBuilder, v : V4Expr) -> V4Expr {
  let idx = self.bindings.length()
  self.bindings.push((EffectValType::Vec4, v.raw))
  { raw: Expr::Var(idx), }
}

///|
/// Scalar float constant.
pub fn ShaderBuilder::f(self : ShaderBuilder, v : Float) -> FExpr {
  let _ = self
  { raw: Expr::ConstF(v), }
}

///|
/// Constant `vec2`.
pub fn ShaderBuilder::v2(self : ShaderBuilder, x : Float, y : Float) -> V2Expr {
  let _ = self
  { raw: Expr::ConstV2(x, y), }
}

///|
/// Constant `vec3`.
pub fn ShaderBuilder::v3(
  self : ShaderBuilder,
  x : Float,
  y : Float,
  z : Float,
) -> V3Expr {
  let _ = self
  { raw: Expr::ConstV3(x, y, z), }
}

///|
/// Constant `vec4`.
pub fn ShaderBuilder::v4(
  self : ShaderBuilder,
  x : Float,
  y : Float,
  z : Float,
  w : Float,
) -> V4Expr {
  let _ = self
  { raw: Expr::ConstV4(x, y, z, w), }
}

///|
/// Construct `vec2(x, y)`.
pub fn ShaderBuilder::vec2(
  self : ShaderBuilder,
  x : FExpr,
  y : FExpr,
) -> V2Expr {
  let _ = self
  { raw: Expr::MakeV2(x.raw, y.raw), }
}

///|
/// Construct `vec3(x, y, z)`.
pub fn ShaderBuilder::vec3(
  self : ShaderBuilder,
  x : FExpr,
  y : FExpr,
  z : FExpr,
) -> V3Expr {
  let _ = self
  { raw: Expr::MakeV3(x.raw, y.raw, z.raw), }
}

///|
/// Construct `vec4(x, y, z, w)`.
pub fn ShaderBuilder::vec4(
  self : ShaderBuilder,
  x : FExpr,
  y : FExpr,
  z : FExpr,
  w : FExpr,
) -> V4Expr {
  let _ = self
  { raw: Expr::MakeV4(x.raw, y.raw, z.raw, w.raw), }
}

///|
/// Construct `vec4(rgb, a)`.
pub fn ShaderBuilder::rgba(
  self : ShaderBuilder,
  rgb : V3Expr,
  a : FExpr,
) -> V4Expr {
  let _ = self
  {
    raw: Expr::MakeV4(
      Expr::SwizzleX(rgb.raw),
      Expr::SwizzleY(rgb.raw),
      Expr::SwizzleZ(rgb.raw),
      a.raw,
    ),
  }
}

///|
/// Built-in physical pixel position `(x, y)` inside the effect quad.
pub fn ShaderBuilder::px(self : ShaderBuilder) -> V2Expr {
  let _ = self
  { raw: Expr::InPx, }
}

///|
/// Built-in normalized local UV `(0..1, 0..1)`.
pub fn ShaderBuilder::local_uv(self : ShaderBuilder) -> V2Expr {
  let _ = self
  { raw: Expr::InLocal, }
}

///|
/// Built-in aspect-preserving centered coordinates (short axis `-1..1`).
pub fn ShaderBuilder::centered(self : ShaderBuilder) -> V2Expr {
  let _ = self
  { raw: Expr::InCentered, }
}

///|
/// Built-in element dimensions `(width_px, height_px)`.
pub fn ShaderBuilder::size(self : ShaderBuilder) -> V2Expr {
  let _ = self
  { raw: Expr::InSize, }
}

///|
/// Built-in HiDPI scale factor.
pub fn ShaderBuilder::scale(self : ShaderBuilder) -> FExpr {
  let _ = self
  { raw: Expr::InScale, }
}

///|
/// Built-in host-precomputed exact signed distance to the element's rounded rectangle (`< 0` inside).
pub fn ShaderBuilder::sd(self : ShaderBuilder) -> FExpr {
  let _ = self
  { raw: Expr::InSd, }
}

///|
/// Built-in render-thread animation clock in seconds (0 V8/JS callbacks).
pub fn ShaderBuilder::time(self : ShaderBuilder) -> FExpr {
  let _ = self
  { raw: Expr::InTime, }
}

///|
/// Built-in normalized pointer coordinates `(0..1, 0..1)`.
pub fn ShaderBuilder::pointer(self : ShaderBuilder) -> V2Expr {
  let _ = self
  { raw: Expr::InPointer, }
}

///|
/// Built-in pointer press intensity (`0..1`).
pub fn ShaderBuilder::press(self : ShaderBuilder) -> FExpr {
  let _ = self
  { raw: Expr::InPress, }
}

///|
/// Built-in seconds elapsed since last pointer release.
pub fn ShaderBuilder::release(self : ShaderBuilder) -> FExpr {
  let _ = self
  { raw: Expr::InRelease, }
}

///|
/// Built-in effect quality tier (`0.0 = Full`, `1.0 = Reduced`, `2.0 = Minimal`).
pub fn ShaderBuilder::quality(self : ShaderBuilder) -> FExpr {
  let _ = self
  { raw: Expr::InQuality, }
}

///|
/// Read constant float uniform slot `0..31`.
pub fn ShaderBuilder::param(self : ShaderBuilder, slot : Int32) -> FExpr {
  let _ = self
  { raw: Expr::Param(slot), }
}

///|
/// Read float uniform slot dynamically by index expression (clamped to `0..31`).
pub fn ShaderBuilder::param_at(self : ShaderBuilder, idx : FExpr) -> FExpr {
  let _ = self
  { raw: Expr::ParamDynamic(idx.raw), }
}

///|
/// Read a `vec3` RGB color packed across consecutive uniform slots `(slot, slot+1, slot+2)`.
pub fn ShaderBuilder::param_rgb(self : ShaderBuilder, slot : Int32) -> V3Expr {
  self.vec3(self.param(slot), self.param(slot + 1), self.param(slot + 2))
}

///|
/// Read a `vec4` RGBA color packed across consecutive uniform slots `(slot..slot+3)`.
pub fn ShaderBuilder::param_rgba(self : ShaderBuilder, slot : Int32) -> V4Expr {
  self.vec4(
    self.param(slot),
    self.param(slot + 1),
    self.param(slot + 2),
    self.param(slot + 3),
  )
}

///|
/// Scalar operations on `FExpr`.
pub fn FExpr::add(self : FExpr, rhs : FExpr) -> FExpr {
  { raw: Expr::Add(self.raw, rhs.raw), }
}

///|
pub fn FExpr::sub(self : FExpr, rhs : FExpr) -> FExpr {
  { raw: Expr::Sub(self.raw, rhs.raw), }
}

///|
pub fn FExpr::mul(self : FExpr, rhs : FExpr) -> FExpr {
  { raw: Expr::Mul(self.raw, rhs.raw), }
}

///|
pub fn FExpr::div(self : FExpr, rhs : FExpr) -> FExpr {
  { raw: Expr::Div(self.raw, rhs.raw), }
}

///|
pub fn FExpr::neg(self : FExpr) -> FExpr {
  { raw: Expr::Neg(self.raw), }
}

///|
pub fn FExpr::abs(self : FExpr) -> FExpr {
  { raw: Expr::Abs(self.raw), }
}

///|
pub fn FExpr::min(self : FExpr, rhs : FExpr) -> FExpr {
  { raw: Expr::Min(self.raw, rhs.raw), }
}

///|
pub fn FExpr::max(self : FExpr, rhs : FExpr) -> FExpr {
  { raw: Expr::Max(self.raw, rhs.raw), }
}

///|
pub fn FExpr::clamp(self : FExpr, lo : FExpr, hi : FExpr) -> FExpr {
  { raw: Expr::Clamp(self.raw, lo.raw, hi.raw), }
}

///|
pub fn FExpr::mix(self : FExpr, b : FExpr, t : FExpr) -> FExpr {
  { raw: Expr::Mix(self.raw, b.raw, t.raw), }
}

///|
pub fn FExpr::smoothstep(self : FExpr, edge0 : FExpr, edge1 : FExpr) -> FExpr {
  { raw: Expr::Smoothstep(edge0.raw, edge1.raw, self.raw), }
}

///|
pub fn FExpr::step(self : FExpr, edge : FExpr) -> FExpr {
  { raw: Expr::Step(edge.raw, self.raw), }
}

///|
pub fn FExpr::floor(self : FExpr) -> FExpr {
  { raw: Expr::Floor(self.raw), }
}

///|
pub fn FExpr::fract(self : FExpr) -> FExpr {
  { raw: Expr::Fract(self.raw), }
}

///|
pub fn FExpr::mod_(self : FExpr, rhs : FExpr) -> FExpr {
  { raw: Expr::Mod(self.raw, rhs.raw), }
}

///|
pub fn FExpr::sin(self : FExpr) -> FExpr {
  { raw: Expr::Sin(self.raw), }
}

///|
pub fn FExpr::cos(self : FExpr) -> FExpr {
  { raw: Expr::Cos(self.raw), }
}

///|
pub fn FExpr::atan2(self : FExpr, x : FExpr) -> FExpr {
  { raw: Expr::Atan2(self.raw, x.raw), }
}

///|
pub fn FExpr::sqrt(self : FExpr) -> FExpr {
  { raw: Expr::Sqrt(self.raw), }
}

///|
pub fn FExpr::pow(self : FExpr, exp_v : FExpr) -> FExpr {
  { raw: Expr::Pow(self.raw, exp_v.raw), }
}

///|
pub fn FExpr::exp(self : FExpr) -> FExpr {
  { raw: Expr::Exp(self.raw), }
}

///|
/// Branchless select: returns `if_pos` when `self > 0.0`, else `if_neg`.
pub fn FExpr::select(self : FExpr, if_pos : FExpr, if_neg : FExpr) -> FExpr {
  { raw: Expr::Select(self.raw, if_pos.raw, if_neg.raw), }
}

///|
/// Operations on `V2Expr`.
pub fn V2Expr::x(self : V2Expr) -> FExpr {
  { raw: Expr::SwizzleX(self.raw), }
}

///|
pub fn V2Expr::y(self : V2Expr) -> FExpr {
  { raw: Expr::SwizzleY(self.raw), }
}

///|
pub fn V2Expr::add(self : V2Expr, rhs : V2Expr) -> V2Expr {
  { raw: Expr::Add(self.raw, rhs.raw), }
}

///|
pub fn V2Expr::sub(self : V2Expr, rhs : V2Expr) -> V2Expr {
  { raw: Expr::Sub(self.raw, rhs.raw), }
}

///|
pub fn V2Expr::mul(self : V2Expr, rhs : V2Expr) -> V2Expr {
  { raw: Expr::Mul(self.raw, rhs.raw), }
}

///|
pub fn V2Expr::scale(self : V2Expr, s : FExpr) -> V2Expr {
  { raw: Expr::Mul(self.raw, Expr::MakeV2(s.raw, s.raw)), }
}

///|
pub fn V2Expr::dot(self : V2Expr, rhs : V2Expr) -> FExpr {
  { raw: Expr::Dot(self.raw, rhs.raw), }
}

///|
pub fn V2Expr::length(self : V2Expr) -> FExpr {
  { raw: Expr::Length(self.raw), }
}

///|
pub fn V2Expr::normalize(self : V2Expr) -> V2Expr {
  { raw: Expr::Normalize(self.raw), }
}

///|
/// Operations on `V3Expr`.
pub fn V3Expr::x(self : V3Expr) -> FExpr {
  { raw: Expr::SwizzleX(self.raw), }
}

///|
pub fn V3Expr::y(self : V3Expr) -> FExpr {
  { raw: Expr::SwizzleY(self.raw), }
}

///|
pub fn V3Expr::z(self : V3Expr) -> FExpr {
  { raw: Expr::SwizzleZ(self.raw), }
}

///|
pub fn V3Expr::add(self : V3Expr, rhs : V3Expr) -> V3Expr {
  { raw: Expr::Add(self.raw, rhs.raw), }
}

///|
pub fn V3Expr::sub(self : V3Expr, rhs : V3Expr) -> V3Expr {
  { raw: Expr::Sub(self.raw, rhs.raw), }
}

///|
pub fn V3Expr::mul(self : V3Expr, rhs : V3Expr) -> V3Expr {
  { raw: Expr::Mul(self.raw, rhs.raw), }
}

///|
pub fn V3Expr::scale(self : V3Expr, s : FExpr) -> V3Expr {
  { raw: Expr::Mul(self.raw, Expr::MakeV3(s.raw, s.raw, s.raw)), }
}

///|
pub fn V3Expr::mix(self : V3Expr, rhs : V3Expr, t : FExpr) -> V3Expr {
  { raw: Expr::Mix(self.raw, rhs.raw, t.raw), }
}

///|
pub fn V3Expr::clamp01(self : V3Expr) -> V3Expr {
  {
    raw: Expr::Clamp(
      self.raw,
      Expr::ConstV3(0.0, 0.0, 0.0),
      Expr::ConstV3(1.0, 1.0, 1.0),
    ),
  }
}

///|
/// Operations on `V4Expr`.
pub fn V4Expr::x(self : V4Expr) -> FExpr {
  { raw: Expr::SwizzleX(self.raw), }
}

///|
pub fn V4Expr::y(self : V4Expr) -> FExpr {
  { raw: Expr::SwizzleY(self.raw), }
}

///|
pub fn V4Expr::z(self : V4Expr) -> FExpr {
  { raw: Expr::SwizzleZ(self.raw), }
}

///|
pub fn V4Expr::w(self : V4Expr) -> FExpr {
  { raw: Expr::SwizzleW(self.raw), }
}

///|
pub fn V4Expr::rgb(self : V4Expr) -> V3Expr {
  { raw: Expr::SwizzleXYZ(self.raw), }
}

///|
pub fn V4Expr::mix(self : V4Expr, rhs : V4Expr, t : FExpr) -> V4Expr {
  { raw: Expr::Mix(self.raw, rhs.raw, t.raw), }
}

///|
/// Stdlib Preamble: Circle SDF (`length(p) - r`).
pub fn ShaderBuilder::sdf_circle(
  self : ShaderBuilder,
  p : V2Expr,
  r : FExpr,
) -> FExpr {
  let _ = self
  { raw: Expr::SdfCircle(p.raw, r.raw), }
}

///|
/// Stdlib Preamble: Rounded rectangle SDF.
pub fn ShaderBuilder::sdf_rounded_box(
  self : ShaderBuilder,
  p : V2Expr,
  half_size : V2Expr,
  radius : FExpr,
) -> FExpr {
  let _ = self
  { raw: Expr::SdfRoundedBox(p.raw, half_size.raw, radius.raw), }
}

///|
/// Stdlib Preamble: Circular arc SDF (`start_angle`, `sweep_angle` in radians).
pub fn ShaderBuilder::sdf_arc(
  self : ShaderBuilder,
  p : V2Expr,
  start_angle : FExpr,
  sweep_angle : FExpr,
  radius : FExpr,
  thickness : FExpr,
) -> FExpr {
  let _ = self
  {
    raw: Expr::SdfArc(
      p.raw,
      start_angle.raw,
      sweep_angle.raw,
      radius.raw,
      thickness.raw,
    ),
  }
}

///|
/// Stdlib Preamble: Polynomial smooth minimum (`k > 0`).
pub fn ShaderBuilder::smin(
  self : ShaderBuilder,
  a : FExpr,
  b : FExpr,
  k : FExpr,
) -> FExpr {
  let _ = self
  { raw: Expr::Smin(a.raw, b.raw, k.raw), }
}

///|
/// Stdlib Preamble: Deterministic 2D-to-1D hash in `[0, 1)`.
pub fn ShaderBuilder::hash21(self : ShaderBuilder, p : V2Expr) -> FExpr {
  let _ = self
  { raw: Expr::Hash21(p.raw), }
}

///|
/// Stdlib Preamble: Smooth 2D value noise in `[0, 1]`.
pub fn ShaderBuilder::value_noise(self : ShaderBuilder, p : V2Expr) -> FExpr {
  let _ = self
  { raw: Expr::ValueNoise(p.raw), }
}

///|
/// Stdlib Preamble: Fractal Brownian Motion (`octaves` clamped to `1..6`).
pub fn ShaderBuilder::fbm(
  self : ShaderBuilder,
  p : V2Expr,
  octaves~ : Int32 = 4,
) -> FExpr {
  let _ = self
  let oct = if octaves < 1 { 1 } else if octaves > 6 { 6 } else { octaves }
  { raw: Expr::Fbm(p.raw, oct), }
}

///|
/// Stdlib Preamble: Perceptually smooth Oklab/Oklch-like RGB mix.
pub fn ShaderBuilder::oklch_mix(
  self : ShaderBuilder,
  c1 : V3Expr,
  c2 : V3Expr,
  t : FExpr,
) -> V3Expr {
  let _ = self
  { raw: Expr::OklchMix(c1.raw, c2.raw, t.raw), }
}

///|
/// Stdlib Preamble: Cosine IQ color palette `a + b * cos(2*pi*(c*t + d))`.
pub fn ShaderBuilder::palette(
  self : ShaderBuilder,
  t : FExpr,
  a : V3Expr,
  b : V3Expr,
  c : V3Expr,
  d : V3Expr,
) -> V3Expr {
  let _ = self
  { raw: Expr::Palette(t.raw, a.raw, b.raw, c.raw, d.raw), }
}

///|
/// Stdlib Preamble: Bevel surface normal derived from signed distance `sd`.
pub fn ShaderBuilder::bevel_normal(
  self : ShaderBuilder,
  sd : FExpr,
  bevel_px : FExpr,
) -> V3Expr {
  let _ = self
  { raw: Expr::BevelNormal(sd.raw, bevel_px.raw), }
}

///|
/// Stdlib Preamble: Porter-Duff premultiplied `fg over bg` composite.
pub fn ShaderBuilder::over(
  self : ShaderBuilder,
  fg : V4Expr,
  bg : V4Expr,
) -> V4Expr {
  let _ = self
  { raw: Expr::Over(fg.raw, bg.raw), }
}

///|
/// Stdlib Preamble: Analytical exponential SDF glow falloff `exp(-max(d, 0) / falloff)`.
pub fn ShaderBuilder::glow_falloff(
  self : ShaderBuilder,
  dist : FExpr,
  falloff : FExpr,
) -> FExpr {
  let _ = self
  { raw: Expr::GlowFalloff(dist.raw, falloff.raw), }
}

///|
/// Sample previous frame ping-pong history buffer at normalized `uv`.
pub fn ShaderBuilder::history_at(self : ShaderBuilder, uv : V2Expr) -> V4Expr {
  let _ = self
  { raw: Expr::SampleHistory(uv.raw), }
}

///|
/// Sample blurred backdrop at normalized `uv`.
pub fn ShaderBuilder::backdrop_at(self : ShaderBuilder, uv : V2Expr) -> V4Expr {
  let _ = self
  { raw: Expr::SampleBackdrop(uv.raw), }
}

///|
/// Sample sharp (unblurred) backdrop at normalized `uv`.
pub fn ShaderBuilder::raw_backdrop_at(
  self : ShaderBuilder,
  uv : V2Expr,
) -> V4Expr {
  let _ = self
  { raw: Expr::SampleRawBackdrop(uv.raw), }
}

///|
/// Sample captured element content at normalized `uv`.
pub fn ShaderBuilder::content_at(self : ShaderBuilder, uv : V2Expr) -> V4Expr {
  let _ = self
  { raw: Expr::SampleContent(uv.raw), }
}

///|
/// Sample bound auxiliary texture slot `0..3` at normalized `uv`.
pub fn ShaderBuilder::texture_at(
  self : ShaderBuilder,
  slot : Int32,
  uv : V2Expr,
) -> V4Expr {
  let _ = self
  { raw: Expr::SampleTexture(slot, uv.raw), }
}

///|
/// Build a complete `EffectDef` using the typed `ShaderBuilder` EDSL.
pub fn define_effect(
  name : String,
  caps~ : EffectCaps = EffectCaps::of(),
  clock~ : EffectClock = EffectClock::static_clock(),
  update? : (ShaderBuilder) -> V4Expr,
  shade~ : (ShaderBuilder) -> V4Expr,
) -> EffectDef {
  let update_ir : EffectProgram? = match update {
    Some(u_fn) => {
      let ub = ShaderBuilder::new()
      let out = u_fn(ub)
      Some({ bindings: ub.bindings, output: out.raw, })
    }
    None => None
  }
  let sb = ShaderBuilder::new()
  let shade_out = shade(sb)
  {
    name,
    id: hash_effect_name(name),
    caps,
    clock,
    update_ir,
    shade_ir: { bindings: sb.bindings, output: shade_out.raw, },
  }
}
