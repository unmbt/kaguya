///|
/// Per-pixel input record passed to the pure MoonBit `EffectIR` software interpreter.
#derive(Eq, Debug)
pub(all) struct EffectPixelInput {
  px_x : Float
  px_y : Float
  width : Float
  height : Float
  scale : Float
  sd : Float
  time : Float
  pointer_x : Float
  pointer_y : Float
  press : Float
  release : Float
  quality : Float
}

///|
/// Ping-pong floating-point RGBA history buffer for `EffectCaps.needs_history` shaders
/// (e.g. audio spectrum decay trails and peak indicators).
pub struct HistoryBuffer {
  width : Int32
  height : Int32
  mut front : FixedArray[Float]
  mut back : FixedArray[Float]
}

///|
/// Create a zeroed ping-pong `HistoryBuffer` of `(width x height)` RGBA float pixels.
pub fn HistoryBuffer::new(width : Int32, height : Int32) -> HistoryBuffer {
  let w = if width < 1 { 1 } else { width }
  let h = if height < 1 { 1 } else { height }
  let n = w * h * 4
  {
    width: w,
    height: h,
    front: FixedArray::make(n, (0.0 : Float)),
    back: FixedArray::make(n, (0.0 : Float)),
  }
}

///|
/// Swap front (read) and back (write) history planes after an update pass.
pub fn HistoryBuffer::swap(self : HistoryBuffer) -> Unit {
  let tmp = self.front
  self.front = self.back
  self.back = tmp
}

///|
priv struct Val {
  x : Double
  y : Double
  z : Double
  w : Double
}

///|
fn val_f(x : Double) -> Val {
  let c = sanitize_f64(x)
  { x: c, y: c, z: c, w: c, }
}

///|
fn val_v2(x : Double, y : Double) -> Val {
  { x: sanitize_f64(x), y: sanitize_f64(y), z: 0.0, w: 0.0, }
}

///|
fn val_v3(x : Double, y : Double, z : Double) -> Val {
  { x: sanitize_f64(x), y: sanitize_f64(y), z: sanitize_f64(z), w: 0.0, }
}

///|
fn val_v4(x : Double, y : Double, z : Double, w : Double) -> Val {
  {
    x: sanitize_f64(x),
    y: sanitize_f64(y),
    z: sanitize_f64(z),
    w: sanitize_f64(w),
  }
}

///|
fn sanitize_f64(v : Double) -> Double {
  if v != v || v > 1.0e12 || v < -1.0e12 {
    0.0
  } else {
    v
  }
}

///|
fn clamp_d(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn floor_d(v : Double) -> Double {
  v.floor()
}

///|
fn fract_d(v : Double) -> Double {
  v - v.floor()
}

///|
fn mod_d(x : Double, y : Double) -> Double {
  let d = if y < 0.0 { -y } else { y }
  let safe_d = if d < 1.0e-6 { 1.0e-6 } else { d }
  x - safe_d * (x / safe_d).floor()
}

///|
fn smoothstep_d(e0 : Double, e1 : Double, x : Double) -> Double {
  let denom = e1 - e0
  if denom.abs() < 1.0e-6 {
    if x >= e1 {
      1.0
    } else {
      0.0
    }
  } else {
    let t = clamp_d((x - e0) / denom, 0.0, 1.0)
    t * t * (3.0 - 2.0 * t)
  }
}

///|
fn sw_hash21(px : Double, py : Double) -> Double {
  let mut x = fract_d(px * 123.34)
  let mut y = fract_d(py * 456.21)
  let d = x * (x + 45.32) + y * (y + 45.32)
  x = x + d
  y = y + d
  fract_d(x * y)
}

///|
fn sw_value_noise(px : Double, py : Double) -> Double {
  let ix = floor_d(px)
  let iy = floor_d(py)
  let fx = px - ix
  let fy = py - iy
  let ux = fx * fx * (3.0 - 2.0 * fx)
  let uy = fy * fy * (3.0 - 2.0 * fy)
  let a = sw_hash21(ix, iy)
  let b = sw_hash21(ix + 1.0, iy)
  let c = sw_hash21(ix, iy + 1.0)
  let d = sw_hash21(ix + 1.0, iy + 1.0)
  let m0 = a + (b - a) * ux
  let m1 = c + (d - c) * ux
  m0 + (m1 - m0) * uy
}

///|
fn sw_fbm(px : Double, py : Double, octaves : Int32) -> Double {
  let mut acc = 0.0
  let mut amp = 0.5
  let mut qx = px
  let mut qy = py
  let n = if octaves < 1 { 1 } else if octaves > 6 { 6 } else { octaves }
  for _ in 0..<n {
    acc = acc + amp * sw_value_noise(qx, qy)
    qx = qx * 2.03 + 17.1
    qy = qy * 2.03 + 31.7
    amp = amp * 0.5
  }
  acc
}

///|
fn sw_sdf_rounded_box(
  px : Double,
  py : Double,
  bx : Double,
  by : Double,
  r : Double,
) -> Double {
  let qx = px.abs() - bx + r
  let qy = py.abs() - by + r
  let mx = if qx > 0.0 { qx } else { 0.0 }
  let my = if qy > 0.0 { qy } else { 0.0 }
  let inside = if qx > qy { qx } else { qy }
  (mx * mx + my * my).sqrt() + (if inside < 0.0 { inside } else { 0.0 }) - r
}

///|
fn sw_sdf_arc(
  px : Double,
  py : Double,
  start_a : Double,
  sweep_a : Double,
  rad : Double,
  th : Double,
) -> Double {
  let half_sw = clamp_d(sweep_a.abs() * 0.5, 0.001, 3.14159265)
  let mid_a = start_a + sweep_a * 0.5
  let c0 = @math.cos(-mid_a)
  let s0 = @math.sin(-mid_a)
  let rx = px * c0 - py * s0
  let ry = (px * s0 + py * c0).abs()
  let scx = @math.cos(half_sw)
  let scy = @math.sin(half_sw)
  let rr = rx * rx + ry * ry
  let k = if scy * rx > scx * ry { rx * scx + ry * scy } else { rr.sqrt() }
  let inner = rr + rad * rad - 2.0 * rad * k
  (if inner > 0.0 { inner } else { 0.0 }).sqrt() - th
}

///|
fn sample_history_val(hist : HistoryBuffer?, u : Double, v : Double) -> Val {
  match hist {
    None => val_v4(0.0, 0.0, 0.0, 0.0)
    Some(h) => {
      let cu = clamp_d(u, 0.0, 1.0)
      let cv = clamp_d(v, 0.0, 1.0)
      let ix = (cu * (h.width - 1).to_double() + 0.5).to_int()
      let iy = (cv * (h.height - 1).to_double() + 0.5).to_int()
      let cx = if ix < 0 { 0 } else if ix >= h.width { h.width - 1 } else { ix }
      let cy = if iy < 0 {
        0
      } else if iy >= h.height {
        h.height - 1
      } else {
        iy
      }
      let off = (cy * h.width + cx) * 4
      val_v4(
        h.front[off].to_double(),
        h.front[off + 1].to_double(),
        h.front[off + 2].to_double(),
        h.front[off + 3].to_double(),
      )
    }
  }
}

///|
fn sample_texture_val(tex : EffectTexture?, u : Double, v : Double) -> Val {
  match tex {
    None => val_v4(0.5, 0.5, 0.5, 1.0)
    Some(t) => {
      if t.width <= 0 ||
        t.height <= 0 ||
        t.rgba.length() < t.width * t.height * 4 {
        return val_v4(0.5, 0.5, 0.5, 1.0)
      }
      let su = if t.repeat { fract_d(u) } else { clamp_d(u, 0.0, 1.0) }
      let sv = if t.repeat { fract_d(v) } else { clamp_d(v, 0.0, 1.0) }
      let ix = (su * (t.width - 1).to_double() + 0.5).to_int()
      let iy = (sv * (t.height - 1).to_double() + 0.5).to_int()
      let cx = if ix < 0 { 0 } else if ix >= t.width { t.width - 1 } else { ix }
      let cy = if iy < 0 {
        0
      } else if iy >= t.height {
        t.height - 1
      } else {
        iy
      }
      let off = (cy * t.width + cx) * 4
      val_v4(
        t.rgba[off].to_int().to_double() / 255.0,
        t.rgba[off + 1].to_int().to_double() / 255.0,
        t.rgba[off + 2].to_int().to_double() / 255.0,
        t.rgba[off + 3].to_int().to_double() / 255.0,
      )
    }
  }
}

///|
priv struct EvalCtx {
  input : EffectPixelInput
  params : Array[Float]
  vars : Array[Val]
  history : HistoryBuffer?
  backdrop : EffectTexture?
  raw_backdrop : EffectTexture?
  content : EffectTexture?
  textures : Array[EffectTexture]
}

///|
fn EvalCtx::read_param(self : EvalCtx, slot : Int32) -> Double {
  let clamped = if slot < 0 {
    0
  } else if slot >= @ui_protocol.EFFECT_PARAM_SLOTS {
    @ui_protocol.EFFECT_PARAM_SLOTS - 1
  } else {
    slot
  }
  if clamped < self.params.length() {
    sanitize_f64(self.params[clamped].to_double())
  } else {
    0.0
  }
}

///|
fn eval_expr(ctx : EvalCtx, expr : Expr) -> Val {
  match expr {
    ConstF(x) => val_f(x.to_double())
    ConstV2(x, y) => val_v2(x.to_double(), y.to_double())
    ConstV3(x, y, z) => val_v3(x.to_double(), y.to_double(), z.to_double())
    ConstV4(x, y, z, w) =>
      val_v4(x.to_double(), y.to_double(), z.to_double(), w.to_double())
    Var(idx) =>
      if idx >= 0 && idx < ctx.vars.length() {
        ctx.vars[idx]
      } else {
        val_f(0.0)
      }
    InPx => val_v2(ctx.input.px_x.to_double(), ctx.input.px_y.to_double())
    InLocal => {
      let w = if ctx.input.width > (1.0 : Float) {
        ctx.input.width.to_double()
      } else {
        1.0
      }
      let h = if ctx.input.height > (1.0 : Float) {
        ctx.input.height.to_double()
      } else {
        1.0
      }
      val_v2(ctx.input.px_x.to_double() / w, ctx.input.px_y.to_double() / h)
    }
    InCentered => {
      let w = if ctx.input.width > (1.0 : Float) {
        ctx.input.width.to_double()
      } else {
        1.0
      }
      let h = if ctx.input.height > (1.0 : Float) {
        ctx.input.height.to_double()
      } else {
        1.0
      }
      let min_d = if w < h { w } else { h }
      let half = min_d * 0.5
      val_v2(
        (ctx.input.px_x.to_double() - w * 0.5) / half,
        (ctx.input.px_y.to_double() - h * 0.5) / half,
      )
    }
    InSize => val_v2(ctx.input.width.to_double(), ctx.input.height.to_double())
    InScale => val_f(ctx.input.scale.to_double())
    InSd => val_f(ctx.input.sd.to_double())
    InTime => val_f(ctx.input.time.to_double())
    InPointer =>
      val_v2(ctx.input.pointer_x.to_double(), ctx.input.pointer_y.to_double())
    InPress => val_f(ctx.input.press.to_double())
    InRelease => val_f(ctx.input.release.to_double())
    InQuality => val_f(ctx.input.quality.to_double())
    Param(slot) => val_f(ctx.read_param(slot))
    ParamDynamic(idx_e) => {
      let idx = eval_expr(ctx, idx_e).x.to_int()
      val_f(ctx.read_param(idx))
    }
    MakeV2(a, b) => val_v2(eval_expr(ctx, a).x, eval_expr(ctx, b).x)
    MakeV3(a, b, c) =>
      val_v3(eval_expr(ctx, a).x, eval_expr(ctx, b).x, eval_expr(ctx, c).x)
    MakeV4(a, b, c, d) =>
      val_v4(
        eval_expr(ctx, a).x,
        eval_expr(ctx, b).x,
        eval_expr(ctx, c).x,
        eval_expr(ctx, d).x,
      )
    SwizzleX(a) => val_f(eval_expr(ctx, a).x)
    SwizzleY(a) => val_f(eval_expr(ctx, a).y)
    SwizzleZ(a) => val_f(eval_expr(ctx, a).z)
    SwizzleW(a) => val_f(eval_expr(ctx, a).w)
    SwizzleXY(a) => {
      let v = eval_expr(ctx, a)
      val_v2(v.x, v.y)
    }
    SwizzleXYZ(a) => {
      let v = eval_expr(ctx, a)
      val_v3(v.x, v.y, v.z)
    }
    Neg(a) => {
      let v = eval_expr(ctx, a)
      val_v4(-v.x, -v.y, -v.z, -v.w)
    }
    Add(a, b) => {
      let u = eval_expr(ctx, a)
      let v = eval_expr(ctx, b)
      val_v4(u.x + v.x, u.y + v.y, u.z + v.z, u.w + v.w)
    }
    Sub(a, b) => {
      let u = eval_expr(ctx, a)
      let v = eval_expr(ctx, b)
      val_v4(u.x - v.x, u.y - v.y, u.z - v.z, u.w - v.w)
    }
    Mul(a, b) => {
      let u = eval_expr(ctx, a)
      let v = eval_expr(ctx, b)
      val_v4(u.x * v.x, u.y * v.y, u.z * v.z, u.w * v.w)
    }
    Div(a, b) => {
      let u = eval_expr(ctx, a)
      let v = eval_expr(ctx, b)
      let safe = fn(d : Double) -> Double {
        if d.abs() < 1.0e-6 {
          if d < 0.0 {
            -1.0e-6
          } else {
            1.0e-6
          }
        } else {
          d
        }
      }
      val_v4(u.x / safe(v.x), u.y / safe(v.y), u.z / safe(v.z), u.w / safe(v.w))
    }
    Min(a, b) => {
      let u = eval_expr(ctx, a)
      let v = eval_expr(ctx, b)
      val_v4(
        if u.x < v.x {
          u.x
        } else {
          v.x
        },
        if u.y < v.y {
          u.y
        } else {
          v.y
        },
        if u.z < v.z {
          u.z
        } else {
          v.z
        },
        if u.w < v.w {
          u.w
        } else {
          v.w
        },
      )
    }
    Max(a, b) => {
      let u = eval_expr(ctx, a)
      let v = eval_expr(ctx, b)
      val_v4(
        if u.x > v.x {
          u.x
        } else {
          v.x
        },
        if u.y > v.y {
          u.y
        } else {
          v.y
        },
        if u.z > v.z {
          u.z
        } else {
          v.z
        },
        if u.w > v.w {
          u.w
        } else {
          v.w
        },
      )
    }
    Clamp(x, lo, hi) => {
      let u = eval_expr(ctx, x)
      let l = eval_expr(ctx, lo)
      let h = eval_expr(ctx, hi)
      val_v4(
        clamp_d(u.x, l.x, h.x),
        clamp_d(u.y, l.y, h.y),
        clamp_d(u.z, l.z, h.z),
        clamp_d(u.w, l.w, h.w),
      )
    }
    Mix(a, b, t) => {
      let u = eval_expr(ctx, a)
      let v = eval_expr(ctx, b)
      let f = eval_expr(ctx, t)
      val_v4(
        u.x + (v.x - u.x) * f.x,
        u.y + (v.y - u.y) * f.y,
        u.z + (v.z - u.z) * f.z,
        u.w + (v.w - u.w) * f.w,
      )
    }
    Smoothstep(e0, e1, x) => {
      let a = eval_expr(ctx, e0).x
      let b = eval_expr(ctx, e1).x
      let v = eval_expr(ctx, x).x
      val_f(smoothstep_d(a, b, v))
    }
    Step(e, x) => {
      let edge = eval_expr(ctx, e).x
      let v = eval_expr(ctx, x).x
      val_f(if v < edge { 0.0 } else { 1.0 })
    }
    Floor(a) => {
      let v = eval_expr(ctx, a)
      val_v4(floor_d(v.x), floor_d(v.y), floor_d(v.z), floor_d(v.w))
    }
    Fract(a) => {
      let v = eval_expr(ctx, a)
      val_v4(fract_d(v.x), fract_d(v.y), fract_d(v.z), fract_d(v.w))
    }
    Mod(a, b) => {
      let u = eval_expr(ctx, a)
      let v = eval_expr(ctx, b)
      val_v4(mod_d(u.x, v.x), mod_d(u.y, v.y), mod_d(u.z, v.z), mod_d(u.w, v.w))
    }
    Abs(a) => {
      let v = eval_expr(ctx, a)
      val_v4(v.x.abs(), v.y.abs(), v.z.abs(), v.w.abs())
    }
    Sin(a) => {
      let v = eval_expr(ctx, a)
      val_v4(@math.sin(v.x), @math.sin(v.y), @math.sin(v.z), @math.sin(v.w))
    }
    Cos(a) => {
      let v = eval_expr(ctx, a)
      val_v4(@math.cos(v.x), @math.cos(v.y), @math.cos(v.z), @math.cos(v.w))
    }
    Atan2(y, x) => {
      let vy = eval_expr(ctx, y).x
      let vx = eval_expr(ctx, x).x
      val_f(@math.atan2(vy, vx))
    }
    Sqrt(a) => {
      let v = eval_expr(ctx, a)
      val_v4(
        (if v.x > 0.0 { v.x } else { 0.0 }).sqrt(),
        (if v.y > 0.0 { v.y } else { 0.0 }).sqrt(),
        (if v.z > 0.0 { v.z } else { 0.0 }).sqrt(),
        (if v.w > 0.0 { v.w } else { 0.0 }).sqrt(),
      )
    }
    Pow(a, b) => {
      let u = eval_expr(ctx, a)
      let v = eval_expr(ctx, b)
      let p = fn(base : Double, ex : Double) -> Double {
        let sb = if base < 1.0e-6 { 1.0e-6 } else { base }
        @math.pow(sb, ex)
      }
      val_v4(p(u.x, v.x), p(u.y, v.y), p(u.z, v.z), p(u.w, v.w))
    }
    Exp(a) => {
      let v = eval_expr(ctx, a)
      val_v4(
        @math.exp(clamp_d(v.x, -40.0, 20.0)),
        @math.exp(clamp_d(v.y, -40.0, 20.0)),
        @math.exp(clamp_d(v.z, -40.0, 20.0)),
        @math.exp(clamp_d(v.w, -40.0, 20.0)),
      )
    }
    Dot(a, b) => {
      let u = eval_expr(ctx, a)
      let v = eval_expr(ctx, b)
      val_f(u.x * v.x + u.y * v.y + u.z * v.z + u.w * v.w)
    }
    Length(a) => {
      let v = eval_expr(ctx, a)
      val_f((v.x * v.x + v.y * v.y + v.z * v.z + v.w * v.w).sqrt())
    }
    Normalize(a) => {
      let v = eval_expr(ctx, a)
      let len = (v.x * v.x + v.y * v.y + v.z * v.z + v.w * v.w).sqrt()
      if len < 1.0e-6 {
        val_v4(0.0, 0.0, 0.0, 0.0)
      } else {
        val_v4(v.x / len, v.y / len, v.z / len, v.w / len)
      }
    }
    Select(cond, a, b) =>
      if eval_expr(ctx, cond).x > 0.0 {
        eval_expr(ctx, a)
      } else {
        eval_expr(ctx, b)
      }
    SdfCircle(p, r) => {
      let vp = eval_expr(ctx, p)
      let vr = eval_expr(ctx, r).x
      val_f((vp.x * vp.x + vp.y * vp.y).sqrt() - vr)
    }
    SdfRoundedBox(p, b, r) => {
      let vp = eval_expr(ctx, p)
      let vb = eval_expr(ctx, b)
      let vr = eval_expr(ctx, r).x
      val_f(sw_sdf_rounded_box(vp.x, vp.y, vb.x, vb.y, vr))
    }
    SdfArc(p, start_a, sweep_a, rad, th) => {
      let vp = eval_expr(ctx, p)
      val_f(
        sw_sdf_arc(
          vp.x,
          vp.y,
          eval_expr(ctx, start_a).x,
          eval_expr(ctx, sweep_a).x,
          eval_expr(ctx, rad).x,
          eval_expr(ctx, th).x,
        ),
      )
    }
    Smin(a, b, k) => {
      let va = eval_expr(ctx, a).x
      let vb = eval_expr(ctx, b).x
      let vk = eval_expr(ctx, k).x
      let sk = if vk < 1.0e-5 { 1.0e-5 } else { vk }
      let h = clamp_d(0.5 + 0.5 * (vb - va) / sk, 0.0, 1.0)
      val_f(vb + (va - vb) * h - sk * h * (1.0 - h))
    }
    Hash21(p) => {
      let vp = eval_expr(ctx, p)
      val_f(sw_hash21(vp.x, vp.y))
    }
    ValueNoise(p) => {
      let vp = eval_expr(ctx, p)
      val_f(sw_value_noise(vp.x, vp.y))
    }
    Fbm(p, octaves) => {
      let vp = eval_expr(ctx, p)
      val_f(sw_fbm(vp.x, vp.y, octaves))
    }
    OklchMix(c1, c2, t) => {
      let a = eval_expr(ctx, c1)
      let b = eval_expr(ctx, c2)
      let u = clamp_d(eval_expr(ctx, t).x, 0.0, 1.0)
      let mix_ch = fn(x0 : Double, x1 : Double) -> Double {
        let p0 = @math.pow(if x0 < 1.0e-5 { 1.0e-5 } else { x0 }, 0.4545)
        let p1 = @math.pow(if x1 < 1.0e-5 { 1.0e-5 } else { x1 }, 0.4545)
        let m = p0 + (p1 - p0) * u
        @math.pow(if m > 0.0 { m } else { 0.0 }, 2.2)
      }
      val_v3(mix_ch(a.x, b.x), mix_ch(a.y, b.y), mix_ch(a.z, b.z))
    }
    Palette(t, a, b, c, d) => {
      let vt = eval_expr(ctx, t).x
      let va = eval_expr(ctx, a)
      let vb = eval_expr(ctx, b)
      let vc = eval_expr(ctx, c)
      let vd = eval_expr(ctx, d)
      let two_pi = 6.283185307179586
      val_v3(
        clamp_d(va.x + vb.x * @math.cos(two_pi * (vc.x * vt + vd.x)), 0.0, 1.0),
        clamp_d(va.y + vb.y * @math.cos(two_pi * (vc.y * vt + vd.y)), 0.0, 1.0),
        clamp_d(va.z + vb.z * @math.cos(two_pi * (vc.z * vt + vd.z)), 0.0, 1.0),
      )
    }
    BevelNormal(sd_e, bevel_e) => {
      let sd = eval_expr(ctx, sd_e).x
      let bevel = eval_expr(ctx, bevel_e).x
      let bpx = if bevel < 1.0 { 1.0 } else { bevel }
      let edge = clamp_d(
        1.0 - (if -sd > 0.0 { -sd } else { 0.0 }) / bpx,
        0.0,
        1.0,
      )
      let w = if ctx.input.width > (1.0 : Float) {
        ctx.input.width.to_double()
      } else {
        1.0
      }
      let h = if ctx.input.height > (1.0 : Float) {
        ctx.input.height.to_double()
      } else {
        1.0
      }
      let dx = ctx.input.px_x.to_double() - w * 0.5
      let dy = ctx.input.px_y.to_double() - h * 0.5
      let len = (dx * dx + dy * dy).sqrt()
      let (nx, ny) = if len > 1.0e-4 {
        (dx / len * edge, dy / len * edge)
      } else {
        (0.0, 0.0)
      }
      let nz_sq = 1.0 - nx * nx - ny * ny
      let nz = (if nz_sq > 0.01 { nz_sq } else { 0.01 }).sqrt()
      val_v3(nx, ny, nz)
    }
    Over(fg_e, bg_e) => {
      let fg = eval_expr(ctx, fg_e)
      let bg = eval_expr(ctx, bg_e)
      let inv = 1.0 - clamp_d(fg.w, 0.0, 1.0)
      val_v4(
        fg.x + bg.x * inv,
        fg.y + bg.y * inv,
        fg.z + bg.z * inv,
        fg.w + bg.w * inv,
      )
    }
    GlowFalloff(d_e, f_e) => {
      let d = eval_expr(ctx, d_e).x
      let f = eval_expr(ctx, f_e).x
      let pos_d = if d > 0.0 { d } else { 0.0 }
      let sf = if f < 1.0e-4 { 1.0e-4 } else { f }
      val_f(@math.exp(-pos_d / sf))
    }
    SampleHistory(uv_e) => {
      let uv = eval_expr(ctx, uv_e)
      sample_history_val(ctx.history, uv.x, uv.y)
    }
    SampleBackdrop(uv_e) => {
      let uv = eval_expr(ctx, uv_e)
      sample_texture_val(ctx.backdrop, uv.x, uv.y)
    }
    SampleRawBackdrop(uv_e) => {
      let uv = eval_expr(ctx, uv_e)
      sample_texture_val(ctx.raw_backdrop, uv.x, uv.y)
    }
    SampleContent(uv_e) => {
      let uv = eval_expr(ctx, uv_e)
      sample_texture_val(ctx.content, uv.x, uv.y)
    }
    SampleTexture(slot, uv_e) => {
      let uv = eval_expr(ctx, uv_e)
      let tex = if slot >= 0 && slot < ctx.textures.length() {
        Some(ctx.textures[slot])
      } else {
        None
      }
      sample_texture_val(tex, uv.x, uv.y)
    }
  }
}

///|
fn eval_program_rgba(
  prog : EffectProgram,
  input : EffectPixelInput,
  params : Array[Float],
  history : HistoryBuffer?,
  backdrop : EffectTexture?,
  raw_backdrop : EffectTexture?,
  content : EffectTexture?,
  textures : Array[EffectTexture],
) -> (Float, Float, Float, Float) {
  let vars : Array[Val] = Array::make(prog.bindings.length(), val_f(0.0))
  let ctx : EvalCtx = {
    input,
    params,
    vars,
    history,
    backdrop,
    raw_backdrop,
    content,
    textures,
  }
  for i in 0..<prog.bindings.length() {
    let (_, expr) = prog.bindings[i]
    vars[i] = eval_expr(ctx, expr)
  }
  let out = eval_expr(ctx, prog.output)
  (
    Float::from_double(clamp_d(out.x, 0.0, 1.0)),
    Float::from_double(clamp_d(out.y, 0.0, 1.0)),
    Float::from_double(clamp_d(out.z, 0.0, 1.0)),
    Float::from_double(clamp_d(out.w, 0.0, 1.0)),
  )
}

///|
/// Deterministically evaluate a single pixel of `def` in pure MoonBit (zero GPU required, guaranteed finite).
pub fn eval_effect_pixel(
  def : EffectDef,
  input : EffectPixelInput,
  params~ : Array[Float] = [],
  history? : HistoryBuffer,
  backdrop? : EffectTexture,
  raw_backdrop? : EffectTexture,
  content? : EffectTexture,
  textures~ : Array[EffectTexture] = [],
  update_pass~ : Bool = false,
) -> (Float, Float, Float, Float) {
  let prog = if update_pass {
    match def.update_ir {
      Some(u) => u
      None => def.shade_ir
    }
  } else {
    def.shade_ir
  }
  eval_program_rgba(
    prog, input, params, history, backdrop, raw_backdrop, content, textures,
  )
}

///|
fn f32_to_u8(v : Float) -> Byte {
  let scaled = (v * (255.0 : Float) + (0.5 : Float)).to_int()
  if scaled <= 0 {
    b'\x00'
  } else if scaled >= 255 {
    b'\xFF'
  } else {
    scaled.to_byte()
  }
}

///|
/// Render an `EffectDef` into an RGBA8 pixel buffer (width x height) using the pure MoonBit `EffectIR`
/// software interpreter, executing the optional ping-pong `update_ir` pass before `shade_ir`.
pub fn render_effect_rgba(
  def : EffectDef,
  width : Int32,
  height : Int32,
  params~ : Array[Float] = [],
  time~ : Float = 0.0,
  radius~ : Float = 0.0,
  scale~ : Float = 1.0,
  pointer_x~ : Float = 0.5,
  pointer_y~ : Float = 0.5,
  press~ : Float = 0.0,
  release~ : Float = 10.0,
  quality~ : @ui_protocol.EffectQuality = @ui_protocol.EffectQuality::Full,
  history? : HistoryBuffer,
  backdrop? : EffectTexture,
  raw_backdrop? : EffectTexture,
  content? : EffectTexture,
  textures~ : Array[EffectTexture] = [],
) -> Bytes {
  let w = if width < 1 { 1 } else { width }
  let h = if height < 1 { 1 } else { height }
  let q_f : Float = match quality {
    Auto | Full => 0.0
    Reduced => 1.0
    Minimal => 2.0
  }
  let wf = Float::from_int(w)
  let hf = Float::from_int(h)
  let hx = wf.to_double() * 0.5
  let hy = hf.to_double() * 0.5
  let eff_r = radius.to_double()

  // 1) Optional ping-pong history update pass
  if def.caps.needs_history && def.update_ir is Some(u_prog) {
    if history is Some(hb) {
      let hwf = Float::from_int(hb.width)
      let hhf = Float::from_int(hb.height)
      let hhx = hwf.to_double() * 0.5
      let hhy = hhf.to_double() * 0.5
      for y in 0..<hb.height {
        let py = Float::from_int(y) + (0.5 : Float)
        for x in 0..<hb.width {
          let px = Float::from_int(x) + (0.5 : Float)
          let sd = Float::from_double(
            sw_sdf_rounded_box(
              px.to_double() - hhx,
              py.to_double() - hhy,
              hhx,
              hhy,
              eff_r,
            ),
          )
          let inp : EffectPixelInput = {
            px_x: px,
            px_y: py,
            width: hwf,
            height: hhf,
            scale,
            sd,
            time,
            pointer_x,
            pointer_y,
            press,
            release,
            quality: q_f,
          }
          let (r, g, b, a) = eval_program_rgba(
            u_prog, inp, params, history, backdrop, raw_backdrop, content, textures,
          )
          let off = (y * hb.width + x) * 4
          hb.back[off] = r
          hb.back[off + 1] = g
          hb.back[off + 2] = b
          hb.back[off + 3] = a
        }
      }
      hb.swap()
    }
  }

  // 2) Main pixel shade pass
  let out = FixedArray::make(w * h * 4, b'\x00')
  for y in 0..<h {
    let py = Float::from_int(y) + (0.5 : Float)
    for x in 0..<w {
      let px = Float::from_int(x) + (0.5 : Float)
      let sd = Float::from_double(
        sw_sdf_rounded_box(
          px.to_double() - hx,
          py.to_double() - hy,
          hx,
          hy,
          eff_r,
        ),
      )
      let inp : EffectPixelInput = {
        px_x: px,
        px_y: py,
        width: wf,
        height: hf,
        scale,
        sd,
        time,
        pointer_x,
        pointer_y,
        press,
        release,
        quality: q_f,
      }
      let (r, g, b, a) = eval_program_rgba(
        def.shade_ir,
        inp,
        params,
        history,
        backdrop,
        raw_backdrop,
        content,
        textures,
      )
      let off = (y * w + x) * 4
      out[off] = f32_to_u8(r)
      out[off + 1] = f32_to_u8(g)
      out[off + 2] = f32_to_u8(b)
      out[off + 3] = f32_to_u8(a)
    }
  }
  Bytes::from_array(out)
}
