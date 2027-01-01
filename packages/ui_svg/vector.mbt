///|
/// 2D affine transformation matrix `[a c e; b d f; 0 0 1]` matching SVG/Canvas2D conventions.
#derive(Eq, Debug)
pub(all) struct Affine2D {
  a : Double
  b : Double
  c : Double
  d : Double
  e : Double
  f : Double
}

///|
/// Identity 2D affine transform.
pub fn Affine2D::identity() -> Affine2D {
  { a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: 0.0, f: 0.0, }
}

///|
/// Translation transform `(tx, ty)`.
pub fn Affine2D::translate(tx : Double, ty : Double) -> Affine2D {
  { a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: tx, f: ty, }
}

///|
/// Non-uniform scale transform `(sx, sy)`.
pub fn Affine2D::scale(sx : Double, sy : Double) -> Affine2D {
  { a: sx, b: 0.0, c: 0.0, d: sy, e: 0.0, f: 0.0, }
}

///|
/// Rotation transform in degrees around the origin.
pub fn Affine2D::rotate_deg(deg : Double) -> Affine2D {
  let rad = deg * 0.017453292519943295
  let cs = @math.cos(rad)
  let sn = @math.sin(rad)
  { a: cs, b: sn, c: -sn, d: cs, e: 0.0, f: 0.0, }
}

///|
/// Rotation transform in degrees around pivot `(cx, cy)`.
pub fn Affine2D::rotate_around(
  deg : Double,
  cx : Double,
  cy : Double,
) -> Affine2D {
  Affine2D::translate(cx, cy)
  .multiply(Affine2D::rotate_deg(deg))
  .multiply(Affine2D::translate(-cx, -cy))
}

///|
/// Horizontal skew transform in degrees.
pub fn Affine2D::skew_x(deg : Double) -> Affine2D {
  let rad = deg * 0.017453292519943295
  { a: 1.0, b: 0.0, c: @math.tan(rad), d: 1.0, e: 0.0, f: 0.0, }
}

///|
/// Vertical skew transform in degrees.
pub fn Affine2D::skew_y(deg : Double) -> Affine2D {
  let rad = deg * 0.017453292519943295
  { a: 1.0, b: @math.tan(rad), c: 0.0, d: 1.0, e: 0.0, f: 0.0, }
}

///|
/// Matrix composition `self * rhs` (applies `rhs` first, then `self`).
pub fn Affine2D::multiply(self : Affine2D, rhs : Affine2D) -> Affine2D {
  {
    a: self.a * rhs.a + self.c * rhs.b,
    b: self.b * rhs.a + self.d * rhs.b,
    c: self.a * rhs.c + self.c * rhs.d,
    d: self.b * rhs.c + self.d * rhs.d,
    e: self.a * rhs.e + self.c * rhs.f + self.e,
    f: self.b * rhs.e + self.d * rhs.f + self.f,
  }
}

///|
/// Transform point `(x, y)` through this affine matrix.
pub fn Affine2D::apply(
  self : Affine2D,
  x : Double,
  y : Double,
) -> (Double, Double) {
  (self.a * x + self.c * y + self.e, self.b * x + self.d * y + self.f)
}

///|
/// Average uniform linear scale factor of this matrix (used to scale stroke widths).
pub fn Affine2D::approx_scale(self : Affine2D) -> Double {
  let sx = (self.a * self.a + self.b * self.b).sqrt()
  let sy = (self.c * self.c + self.d * self.d).sqrt()
  0.5 * (sx + sy)
}

///|
/// Stroke line cap style.
#derive(Eq, Debug)
pub(all) enum LineCap {
  Butt
  Round
  Square
}

///|
/// Stroke line join style.
#derive(Eq, Debug)
pub(all) enum LineJoin {
  Miter
  Round
  Bevel
}

///|
/// Polygon fill winding rule.
#derive(Eq, Debug)
pub(all) enum FillRule {
  NonZero
  EvenOdd
}

///|
/// Gradient color stop (`offset` in `0.0..1.0`).
#derive(Eq, Debug)
pub(all) struct GradientStop {
  offset : Double
  color : @ui_protocol.Color
}

///|
/// Vector paint source: solid color, linear gradient, or radial gradient.
#derive(Eq, Debug)
pub(all) enum VectorPaint {
  Solid(@ui_protocol.Color)
  LinearGradient(
    x0~ : Double,
    y0~ : Double,
    x1~ : Double,
    y1~ : Double,
    stops~ : Array[GradientStop],
  )
  RadialGradient(
    cx~ : Double,
    cy~ : Double,
    r~ : Double,
    stops~ : Array[GradientStop],
  )
}

///|
/// Stroke rendering style shared by SVG, Lottie, and custom `canvas(...)`.
#derive(Eq, Debug)
pub(all) struct StrokeStyle {
  paint : VectorPaint
  width : Double
  cap : LineCap
  join : LineJoin
  opacity : Double
  dasharray : Array[Double]
  dashoffset : Double
}

///|
/// Construct a solid-color stroke style with sensible round-cap defaults.
pub fn StrokeStyle::solid(
  color : @ui_protocol.Color,
  width~ : Double = 2.0,
  cap~ : LineCap = LineCap::Round,
  join~ : LineJoin = LineJoin::Round,
  opacity~ : Double = 1.0,
  dasharray~ : Array[Double] = [],
  dashoffset~ : Double = 0.0,
) -> StrokeStyle {
  {
    paint: VectorPaint::Solid(color),
    width,
    cap,
    join,
    opacity,
    dasharray,
    dashoffset,
  }
}

///|
/// Flattened polyline subpath (with optional closure flag).
#derive(Eq, Debug)
pub(all) struct Subpath {
  points : Array[(Double, Double)]
  closed : Bool
}

///|
/// Retained 2D vector path composed of one or more flattened subpaths.
#derive(Eq, Debug)
pub struct VectorPath {
  subpaths : Array[Subpath]
}

///|
/// Construct an empty vector path.
pub fn VectorPath::new() -> VectorPath {
  { subpaths: [], }
}

///|
/// Return the underlying subpaths.
pub fn VectorPath::subpaths(self : VectorPath) -> Array[Subpath] {
  self.subpaths
}

///|
/// Compute total arc length across all subpaths.
pub fn VectorPath::total_length(self : VectorPath) -> Double {
  let mut acc = 0.0
  for sp in self.subpaths {
    acc = acc + subpath_length(sp)
  }
  acc
}

///|
/// Return a transformed copy of this vector path.
pub fn VectorPath::transformed(self : VectorPath, m : Affine2D) -> VectorPath {
  let out : Array[Subpath] = []
  for sp in self.subpaths {
    let pts : Array[(Double, Double)] = []
    for p in sp.points {
      pts.push(m.apply(p.0, p.1))
    }
    out.push({ points: pts, closed: sp.closed, })
  }
  { subpaths: out, }
}

///|
/// Mutable builder for constructing vector paths with curves, arcs, and basic primitives.
pub struct PathBuilder {
  subpaths : Array[Subpath]
  mut cur_pts : Array[(Double, Double)]
  mut has_cur : Bool
  mut cur_x : Double
  mut cur_y : Double
  mut start_x : Double
  mut start_y : Double
}

///|
/// Create an empty `PathBuilder`.
pub fn PathBuilder::new() -> PathBuilder {
  {
    subpaths: [],
    cur_pts: [],
    has_cur: false,
    cur_x: 0.0,
    cur_y: 0.0,
    start_x: 0.0,
    start_y: 0.0,
  }
}

///|
fn PathBuilder::flush_current(self : PathBuilder, closed : Bool) -> Unit {
  if self.has_cur && self.cur_pts.length() > 0 {
    self.subpaths.push({ points: self.cur_pts, closed, })
    self.cur_pts = []
    self.has_cur = false
  }
}

///|
/// Start a new subpath at `(x, y)`.
pub fn PathBuilder::move_to(self : PathBuilder, x : Double, y : Double) -> Unit {
  self.flush_current(false)
  self.cur_pts = [(x, y)]
  self.has_cur = true
  self.cur_x = x
  self.cur_y = y
  self.start_x = x
  self.start_y = y
}

///|
/// Append a straight line segment to `(x, y)`.
pub fn PathBuilder::line_to(self : PathBuilder, x : Double, y : Double) -> Unit {
  if !self.has_cur {
    self.move_to(x, y)
    return
  }
  let dx = x - self.cur_x
  let dy = y - self.cur_y
  if dx * dx + dy * dy > 1.0e-12 {
    self.cur_pts.push((x, y))
  }
  self.cur_x = x
  self.cur_y = y
}

///|
fn flatten_quad_rec(
  out : Array[(Double, Double)],
  x0 : Double,
  y0 : Double,
  cx : Double,
  cy : Double,
  x1 : Double,
  y1 : Double,
  tol_sq : Double,
  depth : Int32,
) -> Unit {
  let mx = 0.5 * (x0 + x1)
  let my = 0.5 * (y0 + y1)
  let dx = cx - mx
  let dy = cy - my
  if depth >= 8 || dx * dx + dy * dy <= tol_sq {
    out.push((x1, y1))
    return
  }
  let q0x = 0.5 * (x0 + cx)
  let q0y = 0.5 * (y0 + cy)
  let q1x = 0.5 * (cx + x1)
  let q1y = 0.5 * (cy + y1)
  let rx = 0.5 * (q0x + q1x)
  let ry = 0.5 * (q0y + q1y)
  flatten_quad_rec(out, x0, y0, q0x, q0y, rx, ry, tol_sq, depth + 1)
  flatten_quad_rec(out, rx, ry, q1x, q1y, x1, y1, tol_sq, depth + 1)
}

///|
/// Append a quadratic Bezier curve from the current point through `(cx, cy)` to `(x, y)`.
pub fn PathBuilder::quad_to(
  self : PathBuilder,
  cx : Double,
  cy : Double,
  x : Double,
  y : Double,
) -> Unit {
  if !self.has_cur {
    self.move_to(x, y)
    return
  }
  flatten_quad_rec(self.cur_pts, self.cur_x, self.cur_y, cx, cy, x, y, 0.04, 0)
  self.cur_x = x
  self.cur_y = y
}

///|
fn flatten_cubic_rec(
  out : Array[(Double, Double)],
  x0 : Double,
  y0 : Double,
  c1x : Double,
  c1y : Double,
  c2x : Double,
  c2y : Double,
  x1 : Double,
  y1 : Double,
  tol_sq : Double,
  depth : Int32,
) -> Unit {
  let d1x = 3.0 * c1x - 2.0 * x0 - x1
  let d1y = 3.0 * c1y - 2.0 * y0 - y1
  let d2x = 3.0 * c2x - x0 - 2.0 * x1
  let d2y = 3.0 * c2y - y0 - 2.0 * y1
  let err1 = d1x * d1x + d1y * d1y
  let err2 = d2x * d2x + d2y * d2y
  let max_err = if err1 > err2 { err1 } else { err2 }
  if depth >= 8 || max_err <= tol_sq * 16.0 {
    out.push((x1, y1))
    return
  }
  let m01x = 0.5 * (x0 + c1x)
  let m01y = 0.5 * (y0 + c1y)
  let m12x = 0.5 * (c1x + c2x)
  let m12y = 0.5 * (c1y + c2y)
  let m23x = 0.5 * (c2x + x1)
  let m23y = 0.5 * (c2y + y1)
  let m012x = 0.5 * (m01x + m12x)
  let m012y = 0.5 * (m01y + m12y)
  let m123x = 0.5 * (m12x + m23x)
  let m123y = 0.5 * (m12y + m23y)
  let midx = 0.5 * (m012x + m123x)
  let midy = 0.5 * (m012y + m123y)
  flatten_cubic_rec(
    out,
    x0,
    y0,
    m01x,
    m01y,
    m012x,
    m012y,
    midx,
    midy,
    tol_sq,
    depth + 1,
  )
  flatten_cubic_rec(
    out,
    midx,
    midy,
    m123x,
    m123y,
    m23x,
    m23y,
    x1,
    y1,
    tol_sq,
    depth + 1,
  )
}

///|
/// Append a cubic Bezier curve from the current point with control points `(c1x, c1y)`, `(c2x, c2y)` to `(x, y)`.
pub fn PathBuilder::cubic_to(
  self : PathBuilder,
  c1x : Double,
  c1y : Double,
  c2x : Double,
  c2y : Double,
  x : Double,
  y : Double,
) -> Unit {
  if !self.has_cur {
    self.move_to(x, y)
    return
  }
  flatten_cubic_rec(
    self.cur_pts,
    self.cur_x,
    self.cur_y,
    c1x,
    c1y,
    c2x,
    c2y,
    x,
    y,
    0.04,
    0,
  )
  self.cur_x = x
  self.cur_y = y
}

///|
fn vec_angle(ux : Double, uy : Double, vx : Double, vy : Double) -> Double {
  let dot = ux * vx + uy * vy
  let len = ((ux * ux + uy * uy) * (vx * vx + vy * vy)).sqrt()
  if len <= 1.0e-12 {
    return 0.0
  }
  let mut cos_a = dot / len
  if cos_a < -1.0 {
    cos_a = -1.0
  } else if cos_a > 1.0 {
    cos_a = 1.0
  }
  let ang = @math.acos(cos_a)
  if ux * vy - uy * vx < 0.0 {
    -ang
  } else {
    ang
  }
}

///|
/// Append an SVG elliptical arc (W3C SVG 1.1 Implementation Notes F.6.5).
pub fn PathBuilder::arc_to(
  self : PathBuilder,
  rx_in : Double,
  ry_in : Double,
  x_rot_deg : Double,
  large_arc : Bool,
  sweep : Bool,
  x2 : Double,
  y2 : Double,
) -> Unit {
  if !self.has_cur {
    self.move_to(x2, y2)
    return
  }
  let x1 = self.cur_x
  let y1 = self.cur_y
  if (x1 - x2).abs() < 1.0e-9 && (y1 - y2).abs() < 1.0e-9 {
    return
  }
  let mut rx = rx_in.abs()
  let mut ry = ry_in.abs()
  if rx < 1.0e-9 || ry < 1.0e-9 {
    self.line_to(x2, y2)
    return
  }
  let phi = x_rot_deg * 0.017453292519943295
  let cos_phi = @math.cos(phi)
  let sin_phi = @math.sin(phi)
  let dx2 = 0.5 * (x1 - x2)
  let dy2 = 0.5 * (y1 - y2)
  let x1p = cos_phi * dx2 + sin_phi * dy2
  let y1p = -sin_phi * dx2 + cos_phi * dy2
  let rx2 = rx * rx
  let ry2 = ry * ry
  let x1p2 = x1p * x1p
  let y1p2 = y1p * y1p
  let lam = x1p2 / rx2 + y1p2 / ry2
  if lam > 1.0 {
    let s = lam.sqrt()
    rx = rx * s
    ry = ry * s
  }
  let rx2_s = rx * rx
  let ry2_s = ry * ry
  let num = rx2_s * ry2_s - rx2_s * y1p2 - ry2_s * x1p2
  let den = rx2_s * y1p2 + ry2_s * x1p2
  let factor = if den <= 1.0e-12 {
    0.0
  } else {
    let q = num / den
    if q > 0.0 {
      q.sqrt()
    } else {
      0.0
    }
  }
  let sign = if large_arc == sweep { -1.0 } else { 1.0 }
  let cxp = sign * factor * (rx * y1p / ry)
  let cyp = sign * factor * -(ry * x1p / rx)
  let cx = cos_phi * cxp - sin_phi * cyp + 0.5 * (x1 + x2)
  let cy = sin_phi * cxp + cos_phi * cyp + 0.5 * (y1 + y2)
  let ux = (x1p - cxp) / rx
  let uy = (y1p - cyp) / ry
  let vx = (-x1p - cxp) / rx
  let vy = (-y1p - cyp) / ry
  let theta1 = vec_angle(1.0, 0.0, ux, uy)
  let mut dtheta = vec_angle(ux, uy, vx, vy)
  let two_pi = 6.283185307179586
  if !sweep && dtheta > 0.0 {
    dtheta = dtheta - two_pi
  } else if sweep && dtheta < 0.0 {
    dtheta = dtheta + two_pi
  }
  let max_r = if rx > ry { rx } else { ry }
  let raw_segs = (dtheta.abs() * max_r.sqrt() / 0.22).ceil().to_int()
  let segs = if raw_segs < 8 {
    8
  } else if raw_segs > 96 {
    96
  } else {
    raw_segs
  }
  for i in 1..<=segs {
    let t = theta1 + dtheta * (i.to_double() / segs.to_double())
    let ct = @math.cos(t)
    let st = @math.sin(t)
    let px = cx + cos_phi * rx * ct - sin_phi * ry * st
    let py = cy + sin_phi * rx * ct + cos_phi * ry * st
    self.cur_pts.push((px, py))
  }
  self.cur_x = x2
  self.cur_y = y2
}

///|
/// Close the current subpath back to its initial point.
pub fn PathBuilder::close(self : PathBuilder) -> Unit {
  if self.has_cur {
    self.flush_current(true)
    self.cur_x = self.start_x
    self.cur_y = self.start_y
  }
}

///|
/// Add a rectangle (optionally rounded by `(rx, ry)`).
pub fn PathBuilder::add_rect(
  self : PathBuilder,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  rx~ : Double = 0.0,
  ry~ : Double = 0.0,
) -> Unit {
  if w <= 0.0 || h <= 0.0 {
    return
  }
  let mut r_x = if rx < 0.0 { 0.0 } else { rx }
  let mut r_y = if ry < 0.0 { 0.0 } else { ry }
  if r_x == 0.0 && r_y > 0.0 {
    r_x = r_y
  } else if r_y == 0.0 && r_x > 0.0 {
    r_y = r_x
  }
  if r_x > w * 0.5 {
    r_x = w * 0.5
  }
  if r_y > h * 0.5 {
    r_y = h * 0.5
  }
  if r_x <= 1.0e-6 || r_y <= 1.0e-6 {
    self.move_to(x, y)
    self.line_to(x + w, y)
    self.line_to(x + w, y + h)
    self.line_to(x, y + h)
    self.close()
    return
  }
  self.move_to(x + r_x, y)
  self.line_to(x + w - r_x, y)
  self.arc_to(r_x, r_y, 0.0, false, true, x + w, y + r_y)
  self.line_to(x + w, y + h - r_y)
  self.arc_to(r_x, r_y, 0.0, false, true, x + w - r_x, y + h)
  self.line_to(x + r_x, y + h)
  self.arc_to(r_x, r_y, 0.0, false, true, x, y + h - r_y)
  self.line_to(x, y + r_y)
  self.arc_to(r_x, r_y, 0.0, false, true, x + r_x, y)
  self.close()
}

///|
/// Add a circle centered at `(cx, cy)` with radius `r`.
pub fn PathBuilder::add_circle(
  self : PathBuilder,
  cx : Double,
  cy : Double,
  r : Double,
) -> Unit {
  self.add_ellipse(cx, cy, r, r)
}

///|
/// Add an ellipse centered at `(cx, cy)` with radii `(rx, ry)`.
pub fn PathBuilder::add_ellipse(
  self : PathBuilder,
  cx : Double,
  cy : Double,
  rx : Double,
  ry : Double,
) -> Unit {
  if rx <= 0.0 || ry <= 0.0 {
    return
  }
  // Start at top (cx, cy - ry) clockwise — matches SVG / line-md circle stroke-dashoffset convention!
  let segs = 48
  let two_pi = 6.283185307179586
  self.move_to(cx, cy - ry)
  for i in 1..<segs {
    let ang = -1.5707963267948966 + two_pi * (i.to_double() / segs.to_double())
    self.line_to(cx + rx * @math.cos(ang), cy + ry * @math.sin(ang))
  }
  self.close()
}

///|
/// Add a single straight line segment `(x1, y1) -> (x2, y2)`.
pub fn PathBuilder::add_line(
  self : PathBuilder,
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
) -> Unit {
  self.move_to(x1, y1)
  self.line_to(x2, y2)
}

///|
/// Add a polyline or closed polygon from a point array.
pub fn PathBuilder::add_polyline(
  self : PathBuilder,
  pts : Array[(Double, Double)],
  closed~ : Bool = false,
) -> Unit {
  if pts.length() == 0 {
    return
  }
  self.move_to(pts[0].0, pts[0].1)
  for i in 1..<pts.length() {
    self.line_to(pts[i].0, pts[i].1)
  }
  if closed {
    self.close()
  }
}

///|
/// Finalize and return the immutable `VectorPath`.
pub fn PathBuilder::build(self : PathBuilder) -> VectorPath {
  self.flush_current(false)
  { subpaths: self.subpaths, }
}

///|
fn dist2d(ax : Double, ay : Double, bx : Double, by : Double) -> Double {
  let dx = bx - ax
  let dy = by - ay
  (dx * dx + dy * dy).sqrt()
}

///|
fn subpath_vertices(sp : Subpath) -> Array[(Double, Double)] {
  let n = sp.points.length()
  if n == 0 {
    return []
  }
  let pts = sp.points.copy()
  if sp.closed && n >= 2 {
    let first = pts[0]
    let last = pts[n - 1]
    if dist2d(first.0, first.1, last.0, last.1) > 1.0e-7 {
      pts.push(first)
    }
  }
  pts
}

///|
/// Compute arc length of a single flattened subpath.
pub fn subpath_length(sp : Subpath) -> Double {
  let pts = subpath_vertices(sp)
  let mut total = 0.0
  for i in 1..<pts.length() {
    total = total + dist2d(pts[i - 1].0, pts[i - 1].1, pts[i].0, pts[i].1)
  }
  total
}

///|
fn slice_polyline(
  pts : Array[(Double, Double)],
  cum : Array[Double],
  d0 : Double,
  d1 : Double,
) -> Subpath? {
  if d1 <= d0 + 1.0e-7 || pts.length() < 2 {
    return None
  }
  let out : Array[(Double, Double)] = []
  let seg_count = pts.length() - 1
  for i in 0..<seg_count {
    let s0 = cum[i]
    let s1 = cum[i + 1]
    if s1 <= d0 + 1.0e-9 {
      continue
    }
    if s0 >= d1 - 1.0e-9 {
      break
    }
    let seg_len = s1 - s0
    if seg_len <= 1.0e-9 {
      continue
    }
    let (ax, ay) = pts[i]
    let (bx, by) = pts[i + 1]
    let t0 = if d0 > s0 { (d0 - s0) / seg_len } else { 0.0 }
    let t1 = if d1 < s1 { (d1 - s0) / seg_len } else { 1.0 }
    let px0 = ax + (bx - ax) * t0
    let py0 = ay + (by - ay) * t0
    let px1 = ax + (bx - ax) * t1
    let py1 = ay + (by - ay) * t1
    if out.length() == 0 {
      out.push((px0, py0))
    } else {
      let last = out[out.length() - 1]
      if dist2d(last.0, last.1, px0, py0) > 1.0e-6 {
        out.push((px0, py0))
      }
    }
    out.push((px1, py1))
  }
  if out.length() >= 2 {
    Some({ points: out, closed: false, })
  } else {
    None
  }
}

///|
/// Apply SVG `stroke-dasharray` and `stroke-dashoffset` along a `VectorPath`.
pub fn dash_vector_path(
  path : VectorPath,
  dasharray : Array[Double],
  dashoffset : Double,
) -> VectorPath {
  if dasharray.length() == 0 {
    return path
  }
  // SVG spec: odd-length dasharray is duplicated to become even length.
  let pat : Array[Double] = []
  let mut pat_sum = 0.0
  for v in dasharray {
    let av = if v < 0.0 { 0.0 } else { v }
    pat.push(av)
    pat_sum = pat_sum + av
  }
  if pat.length() % 2 == 1 {
    for v in dasharray {
      let av = if v < 0.0 { 0.0 } else { v }
      pat.push(av)
      pat_sum = pat_sum + av
    }
  }
  if pat_sum <= 1.0e-6 {
    return path
  }
  let result : Array[Subpath] = []
  for sp in path.subpaths {
    let pts = subpath_vertices(sp)
    if pts.length() < 2 {
      continue
    }
    let cum : Array[Double] = [0.0]
    for i in 1..<pts.length() {
      let prev = cum[i - 1]
      cum.push(prev + dist2d(pts[i - 1].0, pts[i - 1].1, pts[i].0, pts[i].1))
    }
    let total_len = cum[cum.length() - 1]
    if total_len <= 1.0e-6 {
      continue
    }
    // Normalize dashoffset into [0, pat_sum)
    let mut off = dashoffset % pat_sum
    if off < 0.0 {
      off = off + pat_sum
    }
    let mut pos = -off
    let mut idx = 0
    let pat_n = pat.length()
    let mut safety = 0
    while pos < total_len && safety < 2048 {
      safety = safety + 1
      let seg_len = pat[idx % pat_n]
      let is_dash = idx % 2 == 0
      let next_pos = pos + seg_len
      if is_dash && next_pos > 0.0 && pos < total_len {
        let d0 = if pos < 0.0 { 0.0 } else { pos }
        let d1 = if next_pos > total_len { total_len } else { next_pos }
        if d1 > d0 + 1.0e-6 {
          if slice_polyline(pts, cum, d0, d1) is Some(sub) {
            result.push(sub)
          }
        }
      }
      pos = next_pos
      idx = idx + 1
    }
  }
  { subpaths: result, }
}

///|
/// Trim a `VectorPath` by normalized fractions `[start, end]` shifted by `offset`
/// (shared primitive for Lottie Trim Paths and procedural progress arcs).
pub fn trim_vector_path(
  path : VectorPath,
  start_frac : Double,
  end_frac : Double,
  offset_frac~ : Double = 0.0,
) -> VectorPath {
  let lo_raw = if start_frac < end_frac { start_frac } else { end_frac }
  let hi_raw = if start_frac < end_frac { end_frac } else { start_frac }
  let span = hi_raw - lo_raw
  if span <= 1.0e-6 {
    return VectorPath::new()
  }
  if span >= 0.9999 {
    return path
  }
  let mut s0 = (lo_raw + offset_frac) % 1.0
  if s0 < 0.0 {
    s0 = s0 + 1.0
  }
  let s1 = s0 + span
  let out : Array[Subpath] = []
  for sp in path.subpaths {
    let pts = subpath_vertices(sp)
    if pts.length() < 2 {
      continue
    }
    let cum : Array[Double] = [0.0]
    for i in 1..<pts.length() {
      cum.push(
        cum[i - 1] + dist2d(pts[i - 1].0, pts[i - 1].1, pts[i].0, pts[i].1),
      )
    }
    let total = cum[cum.length() - 1]
    if total <= 1.0e-6 {
      continue
    }
    if s1 <= 1.0 {
      if slice_polyline(pts, cum, s0 * total, s1 * total) is Some(sub) {
        out.push(sub)
      }
    } else {
      if slice_polyline(pts, cum, s0 * total, total) is Some(sub1) {
        out.push(sub1)
      }
      if slice_polyline(pts, cum, 0.0, (s1 - 1.0) * total) is Some(sub2) {
        out.push(sub2)
      }
    }
  }
  { subpaths: out, }
}

///|
/// Software anti-aliased RGBA8 2D vector canvas surface used by `ui_svg`, `ui_lottie`,
/// and declarative custom `canvas(...)` views.
pub struct VectorCanvas {
  width : Int32
  height : Int32
  pixels : FixedArray[Byte]
  priv mut cov_scratch : FixedArray[Double]
}

///|
/// Allocate a transparent RGBA8 `VectorCanvas`.
pub fn VectorCanvas::new(width : Int32, height : Int32) -> VectorCanvas {
  let w = if width < 1 { 1 } else { width }
  let h = if height < 1 { 1 } else { height }
  {
    width: w,
    height: h,
    pixels: FixedArray::make(w * h * 4, b'\x00'),
    cov_scratch: FixedArray::make(0, 0.0),
  }
}

///|
/// Return canvas pixel width.
pub fn VectorCanvas::width(self : VectorCanvas) -> Int32 {
  self.width
}

///|
/// Return canvas pixel height.
pub fn VectorCanvas::height(self : VectorCanvas) -> Int32 {
  self.height
}

///|
/// Clear the entire canvas to a solid RGBA color (default transparent).
pub fn VectorCanvas::clear(
  self : VectorCanvas,
  color~ : @ui_protocol.Color = @ui_protocol.Color::rgba(0, 0, 0, 0.0),
) -> Unit {
  let total = self.width * self.height * 4
  let mut i = 0
  while i < total {
    self.pixels[i] = color.r
    self.pixels[i + 1] = color.g
    self.pixels[i + 2] = color.b
    self.pixels[i + 3] = color.a
    i = i + 4
  }
}

///|
/// Export the tightly-packed straight-alpha RGBA8 pixel buffer as `Bytes`.
pub fn VectorCanvas::to_rgba_bytes(self : VectorCanvas) -> Bytes {
  Bytes::from_array(self.pixels)
}

///|
/// Sample the RGBA color at pixel `(x, y)`.
pub fn VectorCanvas::pixel_at(
  self : VectorCanvas,
  x : Int32,
  y : Int32,
) -> @ui_protocol.Color {
  if x < 0 || x >= self.width || y < 0 || y >= self.height {
    return { r: b'\x00', g: b'\x00', b: b'\x00', a: b'\x00', }
  }
  let off = (y * self.width + x) * 4
  {
    r: self.pixels[off],
    g: self.pixels[off + 1],
    b: self.pixels[off + 2],
    a: self.pixels[off + 3],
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
fn clamp_u8(v : Double) -> Byte {
  let iv = (v + 0.5).to_int()
  if iv <= 0 {
    b'\x00'
  } else if iv >= 255 {
    b'\xFF'
  } else {
    iv.to_byte()
  }
}

///|
fn eval_stops(stops : Array[GradientStop], t_in : Double) -> @ui_protocol.Color {
  let n = stops.length()
  if n == 0 {
    return @ui_protocol.Color::rgb(0, 0, 0)
  }
  if n == 1 {
    return stops[0].color
  }
  let t = clamp_d(t_in, 0.0, 1.0)
  if t <= stops[0].offset {
    return stops[0].color
  }
  for i in 1..<n {
    if t <= stops[i].offset {
      let a = stops[i - 1]
      let b = stops[i]
      let span = b.offset - a.offset
      let f = if span <= 1.0e-9 { 0.0 } else { (t - a.offset) / span }
      let inv = 1.0 - f
      return {
        r: clamp_u8(
          a.color.r.to_int().to_double() * inv +
          b.color.r.to_int().to_double() * f,
        ),
        g: clamp_u8(
          a.color.g.to_int().to_double() * inv +
          b.color.g.to_int().to_double() * f,
        ),
        b: clamp_u8(
          a.color.b.to_int().to_double() * inv +
          b.color.b.to_int().to_double() * f,
        ),
        a: clamp_u8(
          a.color.a.to_int().to_double() * inv +
          b.color.a.to_int().to_double() * f,
        ),
      }
    }
  }
  stops[n - 1].color
}

///|
fn sample_paint(
  paint : VectorPaint,
  px : Double,
  py : Double,
) -> @ui_protocol.Color {
  match paint {
    Solid(c) => c
    LinearGradient(x0~, y0~, x1~, y1~, stops~) => {
      let dx = x1 - x0
      let dy = y1 - y0
      let len_sq = dx * dx + dy * dy
      let t = if len_sq <= 1.0e-9 {
        0.0
      } else {
        ((px - x0) * dx + (py - y0) * dy) / len_sq
      }
      eval_stops(stops, t)
    }
    RadialGradient(cx~, cy~, r~, stops~) => {
      let t = if r <= 1.0e-9 { 1.0 } else { dist2d(px, py, cx, cy) / r }
      eval_stops(stops, t)
    }
  }
}

///|
fn div255_svg(x : Int32) -> Int32 {
  let t = x + 128
  (t + (t >> 8)) >> 8
}

///|
fn VectorCanvas::blend_pixel_u8_unchecked(
  self : VectorCanvas,
  off : Int32,
  sr : Int32,
  sg : Int32,
  sb : Int32,
  sa_u8 : Int32,
) -> Unit {
  if sa_u8 <= 0 {
    return
  }
  if sa_u8 >= 255 {
    self.pixels[off] = sr.to_byte()
    self.pixels[off + 1] = sg.to_byte()
    self.pixels[off + 2] = sb.to_byte()
    self.pixels[off + 3] = b'\xFF'
    return
  }
  let da_u8 = self.pixels[off + 3].to_int()
  if da_u8 == 0 {
    self.pixels[off] = sr.to_byte()
    self.pixels[off + 1] = sg.to_byte()
    self.pixels[off + 2] = sb.to_byte()
    self.pixels[off + 3] = sa_u8.to_byte()
    return
  }
  let inv_sa = 255 - sa_u8
  if da_u8 == 255 {
    self.pixels[off] = div255_svg(
      sr * sa_u8 + self.pixels[off].to_int() * inv_sa,
    ).to_byte()
    self.pixels[off + 1] = div255_svg(
      sg * sa_u8 + self.pixels[off + 1].to_int() * inv_sa,
    ).to_byte()
    self.pixels[off + 2] = div255_svg(
      sb * sa_u8 + self.pixels[off + 2].to_int() * inv_sa,
    ).to_byte()
    self.pixels[off + 3] = b'\xFF'
    return
  }
  // General semi-transparent over semi-transparent straight-alpha Porter-Duff source-over
  let sa = sa_u8.to_double() / 255.0
  let da = da_u8.to_double() / 255.0
  let k = da * (1.0 - sa)
  let out_a = sa + k
  if out_a <= 0.001 {
    return
  }
  let inv_out = 1.0 / out_a
  self.pixels[off] = clamp_u8(
    (sr.to_double() * sa + self.pixels[off].to_int().to_double() * k) * inv_out,
  )
  self.pixels[off + 1] = clamp_u8(
    (sg.to_double() * sa + self.pixels[off + 1].to_int().to_double() * k) *
    inv_out,
  )
  self.pixels[off + 2] = clamp_u8(
    (sb.to_double() * sa + self.pixels[off + 2].to_int().to_double() * k) *
    inv_out,
  )
  self.pixels[off + 3] = clamp_u8(out_a * 255.0)
}

///|
priv struct FillEdge {
  x0 : Double
  y0 : Double
  y1 : Double
  dx_dy : Double
  dir : Int32
}

///|
fn sort_crossings(xs : Array[(Double, Int32)]) -> Unit {
  let n = xs.length()
  for i in 1..<n {
    let key = xs[i]
    let mut j = i - 1
    while j >= 0 && xs[j].0 > key.0 {
      xs[j + 1] = xs[j]
      j = j - 1
    }
    xs[j + 1] = key
  }
}

///|
/// Fill a `VectorPath` with 4x vertical supersampling + exact analytical horizontal coverage.
pub fn VectorCanvas::fill_path(
  self : VectorCanvas,
  path : VectorPath,
  paint : VectorPaint,
  rule~ : FillRule = FillRule::NonZero,
  opacity~ : Double = 1.0,
) -> Unit {
  let eff_op = clamp_d(opacity, 0.0, 1.0)
  if eff_op <= 0.001 || path.subpaths.length() == 0 {
    return
  }
  let edges : Array[FillEdge] = []
  let mut min_y = self.height.to_double()
  let mut max_y = 0.0
  let mut min_x = self.width.to_double()
  let mut max_x = 0.0
  for sp in path.subpaths {
    let n = sp.points.length()
    if n < 3 {
      continue
    }
    for i in 0..<n {
      let a = sp.points[i]
      let b = sp.points[(i + 1) % n]
      if a.0 < min_x {
        min_x = a.0
      }
      if a.0 > max_x {
        max_x = a.0
      }
      if a.1 < min_y {
        min_y = a.1
      }
      if a.1 > max_y {
        max_y = a.1
      }
      let dy = b.1 - a.1
      if dy.abs() < 1.0e-9 {
        continue
      }
      if dy > 0.0 {
        edges.push({
          x0: a.0,
          y0: a.1,
          y1: b.1,
          dx_dy: (b.0 - a.0) / dy,
          dir: 1,
        })
      } else {
        edges.push({
          x0: b.0,
          y0: b.1,
          y1: a.1,
          dx_dy: (a.0 - b.0) / -dy,
          dir: -1,
        })
      }
    }
  }
  if edges.length() == 0 {
    return
  }
  let y0 = {
    let v = min_y.floor().to_int()
    if v < 0 {
      0
    } else {
      v
    }
  }
  let y1 = {
    let v = max_y.ceil().to_int()
    if v > self.height {
      self.height
    } else {
      v
    }
  }
  let x_lo = {
    let v = min_x.floor().to_int()
    if v < 0 {
      0
    } else {
      v
    }
  }
  let x_hi = {
    let v = max_x.ceil().to_int()
    if v > self.width {
      self.width
    } else {
      v
    }
  }
  if y0 >= y1 || x_lo >= x_hi {
    return
  }
  let span_w = x_hi - x_lo
  let row_cov = FixedArray::make(span_w, 0.0)
  let crossings : Array[(Double, Int32)] = []
  let sub_offsets : FixedArray[Double] = [0.125, 0.375, 0.625, 0.875]
  let is_solid = paint is Solid(_)
  let (solid_r, solid_g, solid_b, solid_a_scale) = match paint {
    Solid(c) =>
      (
        c.r.to_int(),
        c.g.to_int(),
        c.b.to_int(),
        c.a.to_int().to_double() * eff_op,
      )
    _ => (0, 0, 0, 0.0)
  }
  for py in y0..<y1 {
    for i in 0..<span_w {
      row_cov[i] = 0.0
    }
    for s in 0..<4 {
      let sy = py.to_double() + sub_offsets[s]
      crossings.clear()
      for e in edges {
        if sy >= e.y0 && sy < e.y1 {
          crossings.push((e.x0 + (sy - e.y0) * e.dx_dy, e.dir))
        }
      }
      if crossings.length() < 2 {
        continue
      }
      sort_crossings(crossings)
      let mut winding = 0
      let cn = crossings.length()
      for ci in 0..<(cn - 1) {
        winding = winding + crossings[ci].1
        let inside = match rule {
          NonZero => winding != 0
          EvenOdd => winding % 2 != 0
        }
        if !inside {
          continue
        }
        let seg_l = crossings[ci].0
        let seg_r = crossings[ci + 1].0
        if seg_r <= seg_l {
          continue
        }
        let p0 = {
          let v = seg_l.floor().to_int()
          if v < x_lo {
            x_lo
          } else {
            v
          }
        }
        let p1 = {
          let v = seg_r.ceil().to_int()
          if v > x_hi {
            x_hi
          } else {
            v
          }
        }
        for px in p0..<p1 {
          let pl = px.to_double()
          let pr = pl + 1.0
          let ov_l = if seg_l > pl { seg_l } else { pl }
          let ov_r = if seg_r < pr { seg_r } else { pr }
          if ov_r > ov_l {
            row_cov[px - x_lo] = row_cov[px - x_lo] + (ov_r - ov_l) * 0.25
          }
        }
      }
    }
    let row_base = py * self.width
    if is_solid {
      for i in 0..<span_w {
        let cov = row_cov[i]
        if cov > 0.002 {
          let sa_u8 = (clamp_d(cov, 0.0, 1.0) * solid_a_scale + 0.5).to_int()
          if sa_u8 > 0 {
            self.blend_pixel_u8_unchecked(
              (row_base + x_lo + i) * 4,
              solid_r,
              solid_g,
              solid_b,
              if sa_u8 > 255 {
                255
              } else {
                sa_u8
              },
            )
          }
        }
      }
    } else {
      let fy = py.to_double() + 0.5
      match paint {
        LinearGradient(x0=gx0, y0=gy0, x1=gx1, y1=gy1, stops~) => {
          let gdx = gx1 - gx0
          let gdy = gy1 - gy0
          let len_sq = gdx * gdx + gdy * gdy
          let inv_len_sq = if len_sq <= 1.0e-9 { 0.0 } else { 1.0 / len_sq }
          let dt_dx = gdx * inv_len_sq
          let t_row = ((x_lo.to_double() + 0.5 - gx0) * gdx + (fy - gy0) * gdy) *
            inv_len_sq
          if dt_dx.abs() <= 1.0e-9 {
            // Pure vertical gradient: evaluate color ONCE per row!
            let c = eval_stops(stops, t_row)
            let sr = c.r.to_int()
            let sg = c.g.to_int()
            let sb = c.b.to_int()
            let a_scale = c.a.to_int().to_double() * eff_op
            for i in 0..<span_w {
              let cov = row_cov[i]
              if cov > 0.002 {
                let sa_u8 = (clamp_d(cov, 0.0, 1.0) * a_scale + 0.5).to_int()
                if sa_u8 > 0 {
                  self.blend_pixel_u8_unchecked(
                    (row_base + x_lo + i) * 4,
                    sr,
                    sg,
                    sb,
                    if sa_u8 > 255 {
                      255
                    } else {
                      sa_u8
                    },
                  )
                }
              }
            }
          } else {
            for i in 0..<span_w {
              let cov = row_cov[i]
              if cov > 0.002 {
                let c = eval_stops(stops, t_row + i.to_double() * dt_dx)
                let sa_u8 = (clamp_d(cov, 0.0, 1.0) *
                c.a.to_int().to_double() *
                eff_op +
                0.5).to_int()
                if sa_u8 > 0 {
                  self.blend_pixel_u8_unchecked(
                    (row_base + x_lo + i) * 4,
                    c.r.to_int(),
                    c.g.to_int(),
                    c.b.to_int(),
                    if sa_u8 > 255 {
                      255
                    } else {
                      sa_u8
                    },
                  )
                }
              }
            }
          }
        }
        _ =>
          for i in 0..<span_w {
            let cov = row_cov[i]
            if cov > 0.002 {
              let px = x_lo + i
              let c = sample_paint(paint, px.to_double() + 0.5, fy)
              let sa_u8 = (clamp_d(cov, 0.0, 1.0) *
              c.a.to_int().to_double() *
              eff_op +
              0.5).to_int()
              if sa_u8 > 0 {
                self.blend_pixel_u8_unchecked(
                  (row_base + px) * 4,
                  c.r.to_int(),
                  c.g.to_int(),
                  c.b.to_int(),
                  if sa_u8 > 255 {
                    255
                  } else {
                    sa_u8
                  },
                )
              }
            }
          }
      }
    }
  }
}

///|
/// Stroke a `VectorPath` with analytical anti-aliased segment SDF coverage (round/square/butt caps,
/// zero alpha double-blending at joints, optional SVG `dasharray`/`dashoffset`).
pub fn VectorCanvas::stroke_path(
  self : VectorCanvas,
  path : VectorPath,
  style : StrokeStyle,
) -> Unit {
  let eff_op = clamp_d(style.opacity, 0.0, 1.0)
  if eff_op <= 0.001 || style.width <= 1.0e-5 || path.subpaths.length() == 0 {
    return
  }
  let dashed = if style.dasharray.length() > 0 {
    dash_vector_path(path, style.dasharray, style.dashoffset)
  } else {
    path
  }
  if dashed.subpaths.length() == 0 {
    return
  }
  let half_w = style.width * 0.5
  let max_d = half_w + 0.5
  let max_d_sq = max_d * max_d
  let pad = half_w + 1.5
  let cap_is_round = style.cap == LineCap::Round
  let cap_ext = match style.cap {
    LineCap::Square => half_w
    _ => 0.0
  }
  // Compute tight bounding box across all stroked segments to keep coverage mask small.
  let mut min_x = self.width.to_double()
  let mut min_y = self.height.to_double()
  let mut max_x = 0.0
  let mut max_y = 0.0
  let segs : Array[(Double, Double, Double, Double, Bool, Bool)] = []
  for sp in dashed.subpaths {
    let pts = subpath_vertices(sp)
    let n = pts.length()
    if n == 0 {
      continue
    }
    if n == 1 {
      let (px, py) = pts[0]
      if px - pad < min_x {
        min_x = px - pad
      }
      if px + pad > max_x {
        max_x = px + pad
      }
      if py - pad < min_y {
        min_y = py - pad
      }
      if py + pad > max_y {
        max_y = py + pad
      }
      segs.push((px, py, px, py, true, true))
      continue
    }
    for i in 0..<(n - 1) {
      let (ax, ay) = pts[i]
      let (bx, by) = pts[i + 1]
      let lx = if ax < bx { ax } else { bx }
      let rx = if ax > bx { ax } else { bx }
      let ty = if ay < by { ay } else { by }
      let by_ = if ay > by { ay } else { by }
      if lx - pad < min_x {
        min_x = lx - pad
      }
      if rx + pad > max_x {
        max_x = rx + pad
      }
      if ty - pad < min_y {
        min_y = ty - pad
      }
      if by_ + pad > max_y {
        max_y = by_ + pad
      }
      let cap_start = !sp.closed && i == 0
      let cap_end = !sp.closed && i == n - 2
      segs.push((ax, ay, bx, by, cap_start, cap_end))
    }
  }
  if segs.length() == 0 {
    return
  }
  let bx0 = {
    let v = min_x.floor().to_int()
    if v < 0 {
      0
    } else {
      v
    }
  }
  let by0 = {
    let v = min_y.floor().to_int()
    if v < 0 {
      0
    } else {
      v
    }
  }
  let bx1 = {
    let v = max_x.ceil().to_int()
    if v > self.width {
      self.width
    } else {
      v
    }
  }
  let by1 = {
    let v = max_y.ceil().to_int()
    if v > self.height {
      self.height
    } else {
      v
    }
  }
  if bx0 >= bx1 || by0 >= by1 {
    return
  }
  let bw = bx1 - bx0
  let bh = by1 - by0
  let needed = bw * bh
  if self.cov_scratch.length() < needed {
    let mut cap = if self.cov_scratch.length() > 0 {
      self.cov_scratch.length()
    } else {
      256
    }
    while cap < needed {
      cap = cap * 2
    }
    self.cov_scratch = FixedArray::make(cap, 0.0)
  } else {
    for i in 0..<needed {
      self.cov_scratch[i] = 0.0
    }
  }
  let cov_mask = self.cov_scratch
  for seg in segs {
    let (ax, ay, bx, by, cap_start, cap_end) = seg
    let sx0 = {
      let v = ((if ax < bx { ax } else { bx }) - pad).floor().to_int()
      if v < bx0 {
        bx0
      } else {
        v
      }
    }
    let sy0 = {
      let v = ((if ay < by { ay } else { by }) - pad).floor().to_int()
      if v < by0 {
        by0
      } else {
        v
      }
    }
    let sx1 = {
      let v = ((if ax > bx { ax } else { bx }) + pad).ceil().to_int()
      if v > bx1 {
        bx1
      } else {
        v
      }
    }
    let sy1 = {
      let v = ((if ay > by { ay } else { by }) + pad).ceil().to_int()
      if v > by1 {
        by1
      } else {
        v
      }
    }
    let dx = bx - ax
    let dy = by - ay
    let len_sq = dx * dx + dy * dy
    let seg_len = len_sq.sqrt()
    let inv_len = if seg_len > 1.0e-9 { 1.0 / seg_len } else { 0.0 }
    let ux = dx * inv_len
    let uy = dy * inv_len
    let round_start = cap_is_round || !cap_start
    let round_end = cap_is_round || !cap_end
    for py in sy0..<sy1 {
      let fy = py.to_double() + 0.5
      let ry = fy - ay
      let row_off = (py - by0) * bw
      for px in sx0..<sx1 {
        let fx = px.to_double() + 0.5
        let rx = fx - ax
        let dist = if seg_len <= 1.0e-7 {
          let d2 = rx * rx + ry * ry
          if d2 >= max_d_sq {
            continue
          }
          d2.sqrt() - half_w
        } else {
          let perp = (rx * -uy + ry * ux).abs()
          if perp >= max_d {
            continue
          }
          let proj = rx * ux + ry * uy
          if proj < 0.0 {
            if round_start {
              let d2 = proj * proj + perp * perp
              if d2 >= max_d_sq {
                continue
              }
              d2.sqrt() - half_w
            } else {
              let ox = -proj - cap_ext
              if ox >= 0.5 {
                continue
              }
              let oy = perp - half_w
              let out_x = if ox > 0.0 { ox } else { 0.0 }
              let out_y = if oy > 0.0 { oy } else { 0.0 }
              let inside = if ox > oy { ox } else { oy }
              (out_x * out_x + out_y * out_y).sqrt() +
              (if inside < 0.0 { inside } else { 0.0 })
            }
          } else if proj > seg_len {
            let e = proj - seg_len
            if round_end {
              let d2 = e * e + perp * perp
              if d2 >= max_d_sq {
                continue
              }
              d2.sqrt() - half_w
            } else {
              let ox = e - cap_ext
              if ox >= 0.5 {
                continue
              }
              let oy = perp - half_w
              let out_x = if ox > 0.0 { ox } else { 0.0 }
              let out_y = if oy > 0.0 { oy } else { 0.0 }
              let inside = if ox > oy { ox } else { oy }
              (out_x * out_x + out_y * out_y).sqrt() +
              (if inside < 0.0 { inside } else { 0.0 })
            }
          } else {
            perp - half_w
          }
        }
        let c = clamp_d(0.5 - dist, 0.0, 1.0)
        if c > 0.001 {
          let idx = row_off + (px - bx0)
          if c > cov_mask[idx] {
            cov_mask[idx] = c
          }
        }
      }
    }
  }
  match style.paint {
    Solid(col) => {
      let sr = col.r.to_int()
      let sg = col.g.to_int()
      let sb = col.b.to_int()
      let a_scale = col.a.to_int().to_double() * eff_op
      for py in by0..<by1 {
        let row_off = (py - by0) * bw
        let fb_row = py * self.width
        for px in bx0..<bx1 {
          let cov = cov_mask[row_off + (px - bx0)]
          if cov > 0.002 {
            let sa_u8 = (cov * a_scale + 0.5).to_int()
            if sa_u8 > 0 {
              self.blend_pixel_u8_unchecked(
                (fb_row + px) * 4,
                sr,
                sg,
                sb,
                if sa_u8 > 255 {
                  255
                } else {
                  sa_u8
                },
              )
            }
          }
        }
      }
    }
    _ =>
      for py in by0..<by1 {
        let fy = py.to_double() + 0.5
        let row_off = (py - by0) * bw
        let fb_row = py * self.width
        for px in bx0..<bx1 {
          let cov = cov_mask[row_off + (px - bx0)]
          if cov > 0.002 {
            let color = sample_paint(style.paint, px.to_double() + 0.5, fy)
            let sa_u8 = (cov * color.a.to_int().to_double() * eff_op + 0.5).to_int()
            if sa_u8 > 0 {
              self.blend_pixel_u8_unchecked(
                (fb_row + px) * 4,
                color.r.to_int(),
                color.g.to_int(),
                color.b.to_int(),
                if sa_u8 > 255 {
                  255
                } else {
                  sa_u8
                },
              )
            }
          }
        }
      }
  }
}

///|
/// Convenience helper: fill a circle on this canvas using direct analytical SDF anti-aliasing.
pub fn VectorCanvas::fill_circle(
  self : VectorCanvas,
  cx : Double,
  cy : Double,
  r : Double,
  paint : VectorPaint,
  opacity~ : Double = 1.0,
) -> Unit {
  let eff_op = clamp_d(opacity, 0.0, 1.0)
  if eff_op <= 0.001 || r <= 1.0e-5 {
    return
  }
  let x0 = {
    let v = (cx - r - 1.0).floor().to_int()
    if v < 0 {
      0
    } else {
      v
    }
  }
  let y0 = {
    let v = (cy - r - 1.0).floor().to_int()
    if v < 0 {
      0
    } else {
      v
    }
  }
  let x1 = {
    let v = (cx + r + 1.0).ceil().to_int()
    if v > self.width {
      self.width
    } else {
      v
    }
  }
  let y1 = {
    let v = (cy + r + 1.0).ceil().to_int()
    if v > self.height {
      self.height
    } else {
      v
    }
  }
  if x0 >= x1 || y0 >= y1 {
    return
  }
  let outer_r = r + 0.5
  let outer_r_sq = outer_r * outer_r
  let inner_r = if r > 0.5 { r - 0.5 } else { 0.0 }
  let inner_r_sq = inner_r * inner_r
  let is_solid = paint is Solid(_)
  let (sr0, sg0, sb0, sa_scale) = match paint {
    Solid(c) =>
      (
        c.r.to_int(),
        c.g.to_int(),
        c.b.to_int(),
        c.a.to_int().to_double() * eff_op,
      )
    _ => (0, 0, 0, 0.0)
  }
  let solid_full_a = (sa_scale + 0.5).to_int()
  for py in y0..<y1 {
    let fy = py.to_double() + 0.5
    let dy = fy - cy
    let dy2 = dy * dy
    if dy2 >= outer_r_sq {
      continue
    }
    let fb_row = py * self.width
    for px in x0..<x1 {
      let fx = px.to_double() + 0.5
      let dx = fx - cx
      let d2 = dx * dx + dy2
      if d2 >= outer_r_sq {
        continue
      }
      let cov = if d2 <= inner_r_sq {
        1.0
      } else {
        clamp_d(outer_r - d2.sqrt(), 0.0, 1.0)
      }
      if is_solid {
        let sa_u8 = if cov >= 0.999 {
          solid_full_a
        } else {
          (cov * sa_scale + 0.5).to_int()
        }
        if sa_u8 > 0 {
          self.blend_pixel_u8_unchecked(
            (fb_row + px) * 4,
            sr0,
            sg0,
            sb0,
            if sa_u8 > 255 {
              255
            } else {
              sa_u8
            },
          )
        }
      } else {
        let col = sample_paint(paint, fx, fy)
        let sa_u8 = (cov * col.a.to_int().to_double() * eff_op + 0.5).to_int()
        if sa_u8 > 0 {
          self.blend_pixel_u8_unchecked(
            (fb_row + px) * 4,
            col.r.to_int(),
            col.g.to_int(),
            col.b.to_int(),
            if sa_u8 > 255 {
              255
            } else {
              sa_u8
            },
          )
        }
      }
    }
  }
}

///|
/// Convenience helper: fill a rounded rectangle on this canvas using direct analytical 9-slice SDF.
pub fn VectorCanvas::fill_rounded_rect(
  self : VectorCanvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  radius : Double,
  paint : VectorPaint,
  opacity~ : Double = 1.0,
) -> Unit {
  let eff_op = clamp_d(opacity, 0.0, 1.0)
  if eff_op <= 0.001 || w <= 1.0e-5 || h <= 1.0e-5 {
    return
  }
  let x0 = {
    let v = x.floor().to_int()
    if v < 0 {
      0
    } else {
      v
    }
  }
  let y0 = {
    let v = y.floor().to_int()
    if v < 0 {
      0
    } else {
      v
    }
  }
  let x1 = {
    let v = (x + w).ceil().to_int()
    if v > self.width {
      self.width
    } else {
      v
    }
  }
  let y1 = {
    let v = (y + h).ceil().to_int()
    if v > self.height {
      self.height
    } else {
      v
    }
  }
  if x0 >= x1 || y0 >= y1 {
    return
  }
  let hw = w * 0.5
  let hh = h * 0.5
  let cx = x + hw
  let cy = y + hh
  let min_half = if hw < hh { hw } else { hh }
  let r = clamp_d(radius, 0.0, min_half)
  let edge_x0 = {
    let v = x.ceil().to_int()
    if v < x0 {
      x0
    } else if v > x1 {
      x1
    } else {
      v
    }
  }
  let edge_x1 = {
    let v = (x + w).floor().to_int()
    if v < edge_x0 {
      edge_x0
    } else if v > x1 {
      x1
    } else {
      v
    }
  }
  let edge_y0 = {
    let v = y.ceil().to_int()
    if v < y0 {
      y0
    } else if v > y1 {
      y1
    } else {
      v
    }
  }
  let edge_y1 = {
    let v = (y + h).floor().to_int()
    if v < edge_y0 {
      edge_y0
    } else if v > y1 {
      y1
    } else {
      v
    }
  }
  let in_x0 = {
    let v = (x + r - 0.5).ceil().to_int()
    if v < edge_x0 {
      edge_x0
    } else if v > edge_x1 {
      edge_x1
    } else {
      v
    }
  }
  let in_x1 = {
    let v = (x + w - r + 0.5).floor().to_int()
    if v < in_x0 {
      in_x0
    } else if v > edge_x1 {
      edge_x1
    } else {
      v
    }
  }
  let in_y0 = {
    let v = (y + r - 0.5).ceil().to_int()
    if v < edge_y0 {
      edge_y0
    } else if v > edge_y1 {
      edge_y1
    } else {
      v
    }
  }
  let in_y1 = {
    let v = (y + h - r + 0.5).floor().to_int()
    if v < in_y0 {
      in_y0
    } else if v > edge_y1 {
      edge_y1
    } else {
      v
    }
  }
  let is_solid = paint is Solid(_)
  let (sr0, sg0, sb0, sa_scale) = match paint {
    Solid(c) =>
      (
        c.r.to_int(),
        c.g.to_int(),
        c.b.to_int(),
        c.a.to_int().to_double() * eff_op,
      )
    _ => (0, 0, 0, 0.0)
  }
  let solid_full_a = {
    let v = (sa_scale + 0.5).to_int()
    if v > 255 {
      255
    } else {
      v
    }
  }
  for py in y0..<y1 {
    let fy = py.to_double() + 0.5
    let qy = (fy - cy).abs() - (hh - r)
    let oy = if qy > 0.0 { qy } else { 0.0 }
    let oy2 = oy * oy
    let fb_row = py * self.width
    let (span_x0, span_x1) = if py >= in_y0 && py < in_y1 {
      (edge_x0, edge_x1)
    } else if py >= edge_y0 && py < edge_y1 {
      (in_x0, in_x1)
    } else {
      (x1, x1)
    }
    // Left corner / AA pixels
    for px in x0..<span_x0 {
      let fx = px.to_double() + 0.5
      let qx = (fx - cx).abs() - (hw - r)
      let ox = if qx > 0.0 { qx } else { 0.0 }
      let m = if qx > qy { qx } else { qy }
      let d = (ox * ox + oy2).sqrt() + (if m < 0.0 { m } else { 0.0 }) - r
      if d < 0.5 {
        let cov = clamp_d(0.5 - d, 0.0, 1.0)
        if is_solid {
          let sa_u8 = (cov * sa_scale + 0.5).to_int()
          if sa_u8 > 0 {
            self.blend_pixel_u8_unchecked(
              (fb_row + px) * 4,
              sr0,
              sg0,
              sb0,
              if sa_u8 > 255 {
                255
              } else {
                sa_u8
              },
            )
          }
        } else {
          let col = sample_paint(paint, fx, fy)
          let sa_u8 = (cov * col.a.to_int().to_double() * eff_op + 0.5).to_int()
          if sa_u8 > 0 {
            self.blend_pixel_u8_unchecked(
              (fb_row + px) * 4,
              col.r.to_int(),
              col.g.to_int(),
              col.b.to_int(),
              if sa_u8 > 255 {
                255
              } else {
                sa_u8
              },
            )
          }
        }
      }
    }
    // Flat interior span (cov == 1.0, zero sqrt!)
    if span_x0 < span_x1 {
      if is_solid {
        if solid_full_a > 0 {
          for px in span_x0..<span_x1 {
            self.blend_pixel_u8_unchecked(
              (fb_row + px) * 4,
              sr0,
              sg0,
              sb0,
              solid_full_a,
            )
          }
        }
      } else {
        for px in span_x0..<span_x1 {
          let col = sample_paint(paint, px.to_double() + 0.5, fy)
          let sa_u8 = (col.a.to_int().to_double() * eff_op + 0.5).to_int()
          if sa_u8 > 0 {
            self.blend_pixel_u8_unchecked(
              (fb_row + px) * 4,
              col.r.to_int(),
              col.g.to_int(),
              col.b.to_int(),
              if sa_u8 > 255 {
                255
              } else {
                sa_u8
              },
            )
          }
        }
      }
    }
    // Right corner / AA pixels
    for px in span_x1..<x1 {
      let fx = px.to_double() + 0.5
      let qx = (fx - cx).abs() - (hw - r)
      let ox = if qx > 0.0 { qx } else { 0.0 }
      let m = if qx > qy { qx } else { qy }
      let d = (ox * ox + oy2).sqrt() + (if m < 0.0 { m } else { 0.0 }) - r
      if d < 0.5 {
        let cov = clamp_d(0.5 - d, 0.0, 1.0)
        if is_solid {
          let sa_u8 = (cov * sa_scale + 0.5).to_int()
          if sa_u8 > 0 {
            self.blend_pixel_u8_unchecked(
              (fb_row + px) * 4,
              sr0,
              sg0,
              sb0,
              if sa_u8 > 255 {
                255
              } else {
                sa_u8
              },
            )
          }
        } else {
          let col = sample_paint(paint, fx, fy)
          let sa_u8 = (cov * col.a.to_int().to_double() * eff_op + 0.5).to_int()
          if sa_u8 > 0 {
            self.blend_pixel_u8_unchecked(
              (fb_row + px) * 4,
              col.r.to_int(),
              col.g.to_int(),
              col.b.to_int(),
              if sa_u8 > 255 {
                255
              } else {
                sa_u8
              },
            )
          }
        }
      }
    }
  }
}
