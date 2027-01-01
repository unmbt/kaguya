///|
/// Software rasterizer implementations for Phase 16B–16D materials & visual effects
/// (2-stop linear/radial gradients, gradient borders, analytic inset shadows, SDF outer glow,
/// rotation, rounded clip masks, additive blend, local Dual-pass backdrop blur/frost/jelly,
/// and sub-buffer CRT glass post-processing).

///|
fn min_i32(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn max_i32(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn Framebuffer::blend_pixel_mode(
  self : Framebuffer,
  x : Int32,
  y : Int32,
  r : Int32,
  g : Int32,
  b : Int32,
  a_u8 : Int32,
  additive : Bool,
) -> Unit {
  if x < 0 || x >= self.width || y < 0 || y >= self.height || a_u8 <= 0 {
    return
  }
  let idx = (y * self.width + x) * 4
  if additive {
    let dr = self.pixels[idx].to_int()
    let dg = self.pixels[idx + 1].to_int()
    let db = self.pixels[idx + 2].to_int()
    let nr = clamp_i32(dr + (r * a_u8 + 127) / 255, 0, 255)
    let ng = clamp_i32(dg + (g * a_u8 + 127) / 255, 0, 255)
    let nb = clamp_i32(db + (b * a_u8 + 127) / 255, 0, 255)
    self.pixels[idx] = nr.to_byte()
    self.pixels[idx + 1] = ng.to_byte()
    self.pixels[idx + 2] = nb.to_byte()
    self.pixels[idx + 3] = b'\xFF'
  } else {
    self.blend_pixel_unchecked_u8(x, y, r, g, b, a_u8)
  }
}

///|
fn clip_mask_at(
  px : Float,
  py : Float,
  clip : Rect,
  clip_radius : Float,
) -> Float {
  if px < clip.x ||
    py < clip.y ||
    px > clip.x + clip.width ||
    py > clip.y + clip.height {
    return 0.0
  }
  if clip_radius <= (0.01 : Float) {
    return 1.0
  }
  let hw = clip.width * (0.5 : Float)
  let hh = clip.height * (0.5 : Float)
  let r = clamp_f32(clip_radius, 0.0, min_f32(hw, hh))
  let d = rounded_box_sdf(px, py, clip.x + hw, clip.y + hh, hw, hh, r)
  clamp_f32((0.5 : Float) - d, 0.0, 1.0)
}

///|
fn unrotate_point(
  px : Float,
  py : Float,
  cx : Float,
  cy : Float,
  angle : Float,
) -> (Float, Float) {
  let a = angle.to_double()
  if a <= 1.0e-5 && a >= -1.0e-5 {
    return (px, py)
  }
  let c = @math.cos(-a)
  let s = @math.sin(-a)
  let dx = (px - cx).to_double()
  let dy = (py - cy).to_double()
  (
    cx + Float::from_double(dx * c - dy * s),
    cy + Float::from_double(dx * s + dy * c),
  )
}

///|
fn lerp_color(
  a : @ui_protocol.Color,
  b : @ui_protocol.Color,
  t : Float,
) -> (Int32, Int32, Int32, Float) {
  let u = clamp_f32(t, 0.0, 1.0)
  let inv = (1.0 : Float) - u
  let r = (Float::from_int(a.r.to_int()) * inv +
  Float::from_int(b.r.to_int()) * u +
  (0.5 : Float)).to_int()
  let g = (Float::from_int(a.g.to_int()) * inv +
  Float::from_int(b.g.to_int()) * u +
  (0.5 : Float)).to_int()
  let bl = (Float::from_int(a.b.to_int()) * inv +
  Float::from_int(b.b.to_int()) * u +
  (0.5 : Float)).to_int()
  let al = (
      Float::from_int(a.a.to_int()) * inv + Float::from_int(b.a.to_int()) * u
    ) /
    (255.0 : Float)
  (clamp_i32(r, 0, 255), clamp_i32(g, 0, 255), clamp_i32(bl, 0, 255), al)
}

///|
fn rotated_bounds(rect : Rect, angle : Float) -> Rect {
  let a = angle.to_double()
  if a <= 1.0e-5 && a >= -1.0e-5 {
    return rect
  }
  let diag = (rect.width * rect.width + rect.height * rect.height).sqrt()
  let cx = rect.x + rect.width * (0.5 : Float)
  let cy = rect.y + rect.height * (0.5 : Float)
  let half = diag * (0.5 : Float) + (2.0 : Float)
  {
    x: cx - half,
    y: cy - half,
    width: half * (2.0 : Float),
    height: half * (2.0 : Float),
  }
}

///|
fn Framebuffer::fill_gradient_rect_ex(
  self : Framebuffer,
  rect : Rect,
  radius : Float,
  gradient : @ui_protocol.Gradient,
  opacity : Float,
  clip : Rect,
  rclip : Rect,
  clip_radius : Float,
  rot_cx : Float,
  rot_cy : Float,
  rot_angle : Float,
  additive : Bool,
) -> Unit {
  if rect.width <= (0.0 : Float) || rect.height <= (0.0 : Float) {
    return
  }
  let b = rotated_bounds(rect, rot_angle)
  let visible = intersect_rect(b, clip)
  if visible.width <= (0.0 : Float) || visible.height <= (0.0 : Float) {
    return
  }
  let x0 = clamp_i32(visible.x.to_int(), 0, self.width)
  let y0 = clamp_i32(visible.y.to_int(), 0, self.height)
  let x1 = clamp_i32(
    (visible.x + visible.width + (0.999 : Float)).to_int(),
    0,
    self.width,
  )
  let y1 = clamp_i32(
    (visible.y + visible.height + (0.999 : Float)).to_int(),
    0,
    self.height,
  )
  let hw = rect.width * (0.5 : Float)
  let hh = rect.height * (0.5 : Float)
  let cx = rect.x + hw
  let cy = rect.y + hh
  let r = clamp_f32(radius, 0.0, min_f32(hw, hh))
  let has_rclip = clip_radius > (0.01 : Float)
  let rot_a = rot_angle.to_double()
  let is_rotated = rot_a > 1.0e-5 || rot_a < -1.0e-5
  let rot_c = if is_rotated { @math.cos(-rot_a) } else { 1.0 }
  let rot_s = if is_rotated { @math.sin(-rot_a) } else { 0.0 }
  let (is_linear, grad_dx, grad_dy) = match gradient.kind {
    Linear(angle_deg~) => {
      let rad = angle_deg.to_double() * 0.017453292519943295
      (
        true,
        Float::from_double(@math.cos(rad)),
        Float::from_double(@math.sin(rad)),
      )
    }
    Radial => (false, (0.0 : Float), (0.0 : Float))
  }
  let inv_w = (1.0 : Float) / rect.width
  let inv_h = (1.0 : Float) / rect.height
  for y in y0..<y1 {
    let py = Float::from_int(y) + (0.5 : Float)
    for x in x0..<x1 {
      let px = Float::from_int(x) + (0.5 : Float)
      let cm = if has_rclip {
        clip_mask_at(px, py, rclip, clip_radius)
      } else {
        (1.0 : Float)
      }
      if cm <= (0.001 : Float) {
        continue
      }
      let (lx, ly) = if is_rotated {
        let dx = (px - rot_cx).to_double()
        let dy = (py - rot_cy).to_double()
        (
          rot_cx + Float::from_double(dx * rot_c - dy * rot_s),
          rot_cy + Float::from_double(dx * rot_s + dy * rot_c),
        )
      } else {
        (px, py)
      }
      let d = rounded_box_sdf(lx, ly, cx, cy, hw, hh, r)
      let cov = clamp_f32((0.5 : Float) - d, 0.0, 1.0) * cm
      if cov <= (0.001 : Float) {
        continue
      }
      let ux = (lx - rect.x) * inv_w
      let uy = (ly - rect.y) * inv_h
      let t = if is_linear {
        clamp_f32(
          (ux - (0.5 : Float)) * grad_dx +
          (uy - (0.5 : Float)) * grad_dy +
          (0.5 : Float),
          0.0,
          1.0,
        )
      } else {
        let rx = (ux - (0.5 : Float)) * (2.0 : Float)
        let ry = (uy - (0.5 : Float)) * (2.0 : Float)
        clamp_f32((rx * rx + ry * ry).sqrt(), 0.0, 1.0)
      }
      let (cr, cg, cb, ca) = lerp_color(
        gradient.start_color,
        gradient.end_color,
        t,
      )
      let a_u8 = (clamp_f32(ca * opacity * cov, 0.0, 1.0) * (255.0 : Float) +
      (0.5 : Float)).to_int()
      self.blend_pixel_mode(x, y, cr, cg, cb, a_u8, additive)
    }
  }
}

///|
fn Framebuffer::stroke_gradient_rect_ex(
  self : Framebuffer,
  rect : Rect,
  radius : Float,
  stroke_width : Float,
  gradient : @ui_protocol.Gradient,
  opacity : Float,
  clip : Rect,
  rclip : Rect,
  clip_radius : Float,
  rot_cx : Float,
  rot_cy : Float,
  rot_angle : Float,
  additive : Bool,
) -> Unit {
  if rect.width <= (0.0 : Float) ||
    rect.height <= (0.0 : Float) ||
    stroke_width <= (0.0 : Float) {
    return
  }
  let b = rotated_bounds(rect, rot_angle)
  let visible = intersect_rect(b, clip)
  if visible.width <= (0.0 : Float) || visible.height <= (0.0 : Float) {
    return
  }
  let x0 = clamp_i32(visible.x.to_int(), 0, self.width)
  let y0 = clamp_i32(visible.y.to_int(), 0, self.height)
  let x1 = clamp_i32(
    (visible.x + visible.width + (0.999 : Float)).to_int(),
    0,
    self.width,
  )
  let y1 = clamp_i32(
    (visible.y + visible.height + (0.999 : Float)).to_int(),
    0,
    self.height,
  )
  let hw = rect.width * (0.5 : Float)
  let hh = rect.height * (0.5 : Float)
  let cx = rect.x + hw
  let cy = rect.y + hh
  let r = clamp_f32(radius, 0.0, min_f32(hw, hh))
  let has_rclip = clip_radius > (0.01 : Float)
  let rot_a = rot_angle.to_double()
  let is_rotated = rot_a > 1.0e-5 || rot_a < -1.0e-5
  let rot_c = if is_rotated { @math.cos(-rot_a) } else { 1.0 }
  let rot_s = if is_rotated { @math.sin(-rot_a) } else { 0.0 }
  let (is_linear, grad_dx, grad_dy) = match gradient.kind {
    Linear(angle_deg~) => {
      let rad = angle_deg.to_double() * 0.017453292519943295
      (
        true,
        Float::from_double(@math.cos(rad)),
        Float::from_double(@math.sin(rad)),
      )
    }
    Radial => (false, (0.0 : Float), (0.0 : Float))
  }
  let inv_w = (1.0 : Float) / rect.width
  let inv_h = (1.0 : Float) / rect.height
  for y in y0..<y1 {
    let py = Float::from_int(y) + (0.5 : Float)
    for x in x0..<x1 {
      let px = Float::from_int(x) + (0.5 : Float)
      let cm = if has_rclip {
        clip_mask_at(px, py, rclip, clip_radius)
      } else {
        (1.0 : Float)
      }
      if cm <= (0.001 : Float) {
        continue
      }
      let (lx, ly) = if is_rotated {
        let dx = (px - rot_cx).to_double()
        let dy = (py - rot_cy).to_double()
        (
          rot_cx + Float::from_double(dx * rot_c - dy * rot_s),
          rot_cy + Float::from_double(dx * rot_s + dy * rot_c),
        )
      } else {
        (px, py)
      }
      let d = rounded_box_sdf(lx, ly, cx, cy, hw, hh, r)
      let outer = clamp_f32((0.5 : Float) - d, 0.0, 1.0)
      let inner = clamp_f32(d + stroke_width + (0.5 : Float), 0.0, 1.0)
      let cov = min_f32(outer, inner) * cm
      if cov <= (0.001 : Float) {
        continue
      }
      let ux = (lx - rect.x) * inv_w
      let uy = (ly - rect.y) * inv_h
      let t = if is_linear {
        clamp_f32(
          (ux - (0.5 : Float)) * grad_dx +
          (uy - (0.5 : Float)) * grad_dy +
          (0.5 : Float),
          0.0,
          1.0,
        )
      } else {
        let rx = (ux - (0.5 : Float)) * (2.0 : Float)
        let ry = (uy - (0.5 : Float)) * (2.0 : Float)
        clamp_f32((rx * rx + ry * ry).sqrt(), 0.0, 1.0)
      }
      let (cr, cg, cb, ca) = lerp_color(
        gradient.start_color,
        gradient.end_color,
        t,
      )
      let a_u8 = (clamp_f32(ca * opacity * cov, 0.0, 1.0) * (255.0 : Float) +
      (0.5 : Float)).to_int()
      self.blend_pixel_mode(x, y, cr, cg, cb, a_u8, additive)
    }
  }
}

///|
fn Framebuffer::draw_inset_shadow_ex(
  self : Framebuffer,
  rect : Rect,
  radius : Float,
  blur : Float,
  offset_x : Float,
  offset_y : Float,
  spread : Float,
  color : @ui_protocol.Color,
  opacity : Float,
  clip : Rect,
  rclip : Rect,
  clip_radius : Float,
  rot_cx : Float,
  rot_cy : Float,
  rot_angle : Float,
) -> Unit {
  if rect.width <= (0.0 : Float) || rect.height <= (0.0 : Float) {
    return
  }
  let eff_alpha = clamp_f32(
    opacity * (Float::from_int(color.a.to_int()) / (255.0 : Float)),
    0.0,
    1.0,
  )
  if eff_alpha <= (0.002 : Float) {
    return
  }
  let b = rotated_bounds(rect, rot_angle)
  let visible = intersect_rect(b, clip)
  if visible.width <= (0.0 : Float) || visible.height <= (0.0 : Float) {
    return
  }
  let x0 = clamp_i32(visible.x.to_int(), 0, self.width)
  let y0 = clamp_i32(visible.y.to_int(), 0, self.height)
  let x1 = clamp_i32(
    (visible.x + visible.width + (0.999 : Float)).to_int(),
    0,
    self.width,
  )
  let y1 = clamp_i32(
    (visible.y + visible.height + (0.999 : Float)).to_int(),
    0,
    self.height,
  )
  let hw = rect.width * (0.5 : Float)
  let hh = rect.height * (0.5 : Float)
  let cx = rect.x + hw
  let cy = rect.y + hh
  let r = clamp_f32(radius, 0.0, min_f32(hw, hh))
  let sigma = max_f32((0.0 : Float), blur * (0.5 : Float))
  let inner_rect : Rect = {
    x: rect.x + offset_x + spread,
    y: rect.y + offset_y + spread,
    width: max_f32((0.0 : Float), rect.width - spread * (2.0 : Float)),
    height: max_f32((0.0 : Float), rect.height - spread * (2.0 : Float)),
  }
  let inner_r = max_f32((0.0 : Float), r - spread)
  let cr = color.r.to_int()
  let cg = color.g.to_int()
  let cb = color.b.to_int()
  for y in y0..<y1 {
    let py = Float::from_int(y) + (0.5 : Float)
    for x in x0..<x1 {
      let px = Float::from_int(x) + (0.5 : Float)
      let cm = clip_mask_at(px, py, rclip, clip_radius)
      if cm <= (0.001 : Float) {
        continue
      }
      let (lx, ly) = unrotate_point(px, py, rot_cx, rot_cy, rot_angle)
      let d = rounded_box_sdf(lx, ly, cx, cy, hw, hh, r)
      let inside = clamp_f32((0.5 : Float) - d, 0.0, 1.0)
      if inside <= (0.001 : Float) {
        continue
      }
      let cov = (
          (1.0 : Float) -
          analytic_box_shadow_coverage(lx, ly, inner_rect, inner_r, sigma)
        ) *
        inside *
        cm
      let a_u8 = (clamp_f32(eff_alpha * cov, 0.0, 1.0) * (255.0 : Float) +
      (0.5 : Float)).to_int()
      if a_u8 > 0 {
        self.blend_pixel_unchecked_u8(x, y, cr, cg, cb, a_u8)
      }
    }
  }
}

///|
fn Framebuffer::draw_outer_glow_ex(
  self : Framebuffer,
  rect : Rect,
  radius : Float,
  glow_radius : Float,
  strength : Float,
  color : @ui_protocol.Color,
  opacity : Float,
  clip : Rect,
  rclip : Rect,
  clip_radius : Float,
  rot_cx : Float,
  rot_cy : Float,
  rot_angle : Float,
  additive : Bool,
) -> Unit {
  if rect.width <= (0.0 : Float) ||
    rect.height <= (0.0 : Float) ||
    glow_radius <= (0.01 : Float) ||
    strength <= (0.001 : Float) {
    return
  }
  let bleed = glow_radius * (2.5 : Float) + (2.0 : Float)
  let expanded : Rect = {
    x: rect.x - bleed,
    y: rect.y - bleed,
    width: rect.width + bleed * (2.0 : Float),
    height: rect.height + bleed * (2.0 : Float),
  }
  let b = rotated_bounds(expanded, rot_angle)
  let visible = intersect_rect(b, clip)
  if visible.width <= (0.0 : Float) || visible.height <= (0.0 : Float) {
    return
  }
  let x0 = clamp_i32(visible.x.to_int(), 0, self.width)
  let y0 = clamp_i32(visible.y.to_int(), 0, self.height)
  let x1 = clamp_i32(
    (visible.x + visible.width + (0.999 : Float)).to_int(),
    0,
    self.width,
  )
  let y1 = clamp_i32(
    (visible.y + visible.height + (0.999 : Float)).to_int(),
    0,
    self.height,
  )
  let hw = rect.width * (0.5 : Float)
  let hh = rect.height * (0.5 : Float)
  let cx = rect.x + hw
  let cy = rect.y + hh
  let r = clamp_f32(radius, 0.0, min_f32(hw, hh))
  let falloff = max_f32((1.0 : Float), glow_radius * (0.45 : Float))
  let base_a = clamp_f32(
    opacity * (Float::from_int(color.a.to_int()) / (255.0 : Float)),
    0.0,
    1.0,
  )
  let cr = color.r.to_int()
  let cg = color.g.to_int()
  let cb = color.b.to_int()
  for y in y0..<y1 {
    let py = Float::from_int(y) + (0.5 : Float)
    for x in x0..<x1 {
      let px = Float::from_int(x) + (0.5 : Float)
      let cm = clip_mask_at(px, py, rclip, clip_radius)
      if cm <= (0.001 : Float) {
        continue
      }
      let (lx, ly) = unrotate_point(px, py, rot_cx, rot_cy, rot_angle)
      let d = rounded_box_sdf(lx, ly, cx, cy, hw, hh, r)
      let outside = max_f32((0.0 : Float), d)
      let halo = Float::from_double(@math.exp(-(outside / falloff).to_double())) *
        strength *
        cm
      let a_u8 = (clamp_f32(base_a * halo, 0.0, 1.0) * (255.0 : Float) +
      (0.5 : Float)).to_int()
      if a_u8 > 0 {
        self.blend_pixel_mode(x, y, cr, cg, cb, a_u8, additive)
      }
    }
  }
}

///|
fn hash12_soft(x : Int32, y : Int32) -> Float {
  let mut h = (x.reinterpret_as_uint() * 374761393U) ^
    (y.reinterpret_as_uint() * 668265263U)
  h = (h ^ (h >> 13)) * 1274126177U
  h = h ^ (h >> 16)
  Float::from_int((h & 0xFFFFU).reinterpret_as_int()) / (65535.0 : Float)
}

///|
/// Local separable box-blur + backdrop glass compositor (`BackdropBlur`, `FrostGlass`, `JellyGlass`)
/// for deterministic Headless / CPU rendering respecting 3-tier `EffectQuality`.
fn Framebuffer::draw_backdrop_effect_ex(
  self : Framebuffer,
  rect : Rect,
  radius : Float,
  effect : @ui_protocol.VisualEffect,
  opacity : Float,
  clip : Rect,
  rclip : Rect,
  clip_radius : Float,
  quality_tier : Int32,
  scale : Float,
) -> Unit {
  if rect.width <= (0.0 : Float) || rect.height <= (0.0 : Float) {
    return
  }
  let (mode, blur_px, p1, p2, tint) : (
    Int32,
    Float,
    Float,
    Float,
    @ui_protocol.Color,
  ) = match effect {
    BackdropBlur(radius~, saturation~, tint~) =>
      (0, radius * scale, saturation, (0.0 : Float), tint)
    FrostGlass(strength~, blur~, rim_intensity~, tint~) =>
      (1, blur * scale, strength, rim_intensity, tint)
    JellyGlass(blur~, bevel~, depth~, tint~) =>
      (2, blur * scale, bevel * scale, depth * scale, tint)
    _ => return
  }
  let visible = intersect_rect(rect, clip)
  if visible.width <= (0.0 : Float) || visible.height <= (0.0 : Float) {
    return
  }
  let x0 = clamp_i32(visible.x.to_int(), 0, self.width)
  let y0 = clamp_i32(visible.y.to_int(), 0, self.height)
  let x1 = clamp_i32(
    (visible.x + visible.width + (0.999 : Float)).to_int(),
    0,
    self.width,
  )
  let y1 = clamp_i32(
    (visible.y + visible.height + (0.999 : Float)).to_int(),
    0,
    self.height,
  )
  let hw = rect.width * (0.5 : Float)
  let hh = rect.height * (0.5 : Float)
  let cx = rect.x + hw
  let cy = rect.y + hh
  let r = clamp_f32(radius, 0.0, min_f32(hw, hh))

  // Minimal quality tier skips offscreen blur completely: flat tinted translucent surface + 1px rim.
  if quality_tier >= 2 {
    let ta = clamp_f32(
      opacity * (Float::from_int(tint.a.to_int()) / (255.0 : Float)),
      0.0,
      1.0,
    )
    let tr = tint.r.to_int()
    let tg = tint.g.to_int()
    let tb = tint.b.to_int()
    for y in y0..<y1 {
      let py = Float::from_int(y) + (0.5 : Float)
      for x in x0..<x1 {
        let px = Float::from_int(x) + (0.5 : Float)
        let cm = clip_mask_at(px, py, rclip, clip_radius)
        if cm <= (0.001 : Float) {
          continue
        }
        let d = rounded_box_sdf(px, py, cx, cy, hw, hh, r)
        let cov = clamp_f32((0.5 : Float) - d, 0.0, 1.0) * cm
        if cov <= (0.001 : Float) {
          continue
        }
        let a_u8 = (clamp_f32(ta * cov, 0.0, 1.0) * (255.0 : Float) +
        (0.5 : Float)).to_int()
        self.blend_pixel_unchecked_u8(x, y, tr, tg, tb, a_u8)
      }
    }
    return
  }

  let eff_rad = {
    let raw = if quality_tier == 1 {
      (blur_px * (0.5 : Float)).to_int()
    } else {
      blur_px.to_int()
    }
    clamp_i32(raw, 1, 24)
  }
  let pad = eff_rad
  let sx0 = clamp_i32(x0 - pad, 0, self.width)
  let sy0 = clamp_i32(y0 - pad, 0, self.height)
  let sx1 = clamp_i32(x1 + pad, 0, self.width)
  let sy1 = clamp_i32(y1 + pad, 0, self.height)
  let sw = sx1 - sx0
  let sh = sy1 - sy0
  if sw <= 0 || sh <= 0 {
    return
  }
  let tmp_h = FixedArray::make(sw * sh * 3, (0.0 : Float))
  let blurred = FixedArray::make(sw * sh * 3, (0.0 : Float))
  // Horizontal box blur pass using sliding sum (O(1) per pixel)
  for ly in 0..<sh {
    let gy = sy0 + ly
    let mut sr : Float = 0.0
    let mut sg : Float = 0.0
    let mut sb : Float = 0.0
    let mut cnt = 0
    let init_hi = min_i32(sw - 1, eff_rad)
    for k in 0..<=init_hi {
      let idx = (gy * self.width + (sx0 + k)) * 4
      sr = sr + Float::from_int(self.pixels[idx].to_int())
      sg = sg + Float::from_int(self.pixels[idx + 1].to_int())
      sb = sb + Float::from_int(self.pixels[idx + 2].to_int())
      cnt = cnt + 1
    }
    for lx in 0..<sw {
      let inv = (1.0 : Float) / Float::from_int(max_i32(1, cnt))
      let o = (ly * sw + lx) * 3
      tmp_h[o] = sr * inv
      tmp_h[o + 1] = sg * inv
      tmp_h[o + 2] = sb * inv
      let add_x = lx + eff_rad + 1
      if add_x < sw {
        let idx = (gy * self.width + (sx0 + add_x)) * 4
        sr = sr + Float::from_int(self.pixels[idx].to_int())
        sg = sg + Float::from_int(self.pixels[idx + 1].to_int())
        sb = sb + Float::from_int(self.pixels[idx + 2].to_int())
        cnt = cnt + 1
      }
      let rem_x = lx - eff_rad
      if rem_x >= 0 {
        let idx = (gy * self.width + (sx0 + rem_x)) * 4
        sr = sr - Float::from_int(self.pixels[idx].to_int())
        sg = sg - Float::from_int(self.pixels[idx + 1].to_int())
        sb = sb - Float::from_int(self.pixels[idx + 2].to_int())
        cnt = cnt - 1
      }
    }
  }
  // Vertical box blur pass
  for lx in 0..<sw {
    let mut sr : Float = 0.0
    let mut sg : Float = 0.0
    let mut sb : Float = 0.0
    let mut cnt = 0
    let init_hi = min_i32(sh - 1, eff_rad)
    for k in 0..<=init_hi {
      let o = (k * sw + lx) * 3
      sr = sr + tmp_h[o]
      sg = sg + tmp_h[o + 1]
      sb = sb + tmp_h[o + 2]
      cnt = cnt + 1
    }
    for ly in 0..<sh {
      let inv = (1.0 : Float) / Float::from_int(max_i32(1, cnt))
      let o = (ly * sw + lx) * 3
      blurred[o] = sr * inv
      blurred[o + 1] = sg * inv
      blurred[o + 2] = sb * inv
      let add_y = ly + eff_rad + 1
      if add_y < sh {
        let ao = (add_y * sw + lx) * 3
        sr = sr + tmp_h[ao]
        sg = sg + tmp_h[ao + 1]
        sb = sb + tmp_h[ao + 2]
        cnt = cnt + 1
      }
      let rem_y = ly - eff_rad
      if rem_y >= 0 {
        let ro = (rem_y * sw + lx) * 3
        sr = sr - tmp_h[ro]
        sg = sg - tmp_h[ro + 1]
        sb = sb - tmp_h[ro + 2]
        cnt = cnt - 1
      }
    }
  }

  let tint_a = clamp_f32(
    Float::from_int(tint.a.to_int()) / (255.0 : Float),
    0.0,
    1.0,
  )
  let tint_r = Float::from_int(tint.r.to_int())
  let tint_g = Float::from_int(tint.g.to_int())
  let tint_b = Float::from_int(tint.b.to_int())
  for y in y0..<y1 {
    let py = Float::from_int(y) + (0.5 : Float)
    for x in x0..<x1 {
      let px = Float::from_int(x) + (0.5 : Float)
      let cm = clip_mask_at(px, py, rclip, clip_radius)
      if cm <= (0.001 : Float) {
        continue
      }
      let d = rounded_box_sdf(px, py, cx, cy, hw, hh, r)
      let cov = clamp_f32((0.5 : Float) - d, 0.0, 1.0) * cm * opacity
      if cov <= (0.001 : Float) {
        continue
      }
      let lx = x - sx0
      let ly = y - sy0
      let mut br : Float = 0.0
      let mut bg_ : Float = 0.0
      let mut bb : Float = 0.0
      if mode == 2 && quality_tier == 0 {
        // JellyGlass: bevel refraction + chromatic dispersion
        let bev = max_f32((1.0 : Float), p1)
        let edge = (1.0 : Float) - clamp_f32(-d / bev, 0.0, 1.0)
        let curve = edge * edge
        let gx = rounded_box_sdf(px + (1.0 : Float), py, cx, cy, hw, hh, r) - d
        let gy = rounded_box_sdf(px, py + (1.0 : Float), cx, cy, hw, hh, r) - d
        let glen = max_f32((0.0001 : Float), (gx * gx + gy * gy).sqrt())
        let nx = gx / glen
        let ny = gy / glen
        let sh_x = nx * p2 * curve
        let sh_y = ny * p2 * curve
        let rx = clamp_i32(
          (Float::from_int(lx) + sh_x * (1.12 : Float)).to_int(),
          0,
          sw - 1,
        )
        let ry = clamp_i32(
          (Float::from_int(ly) + sh_y * (1.12 : Float)).to_int(),
          0,
          sh - 1,
        )
        let gx_i = clamp_i32((Float::from_int(lx) + sh_x).to_int(), 0, sw - 1)
        let gy_i = clamp_i32((Float::from_int(ly) + sh_y).to_int(), 0, sh - 1)
        let bx_i = clamp_i32(
          (Float::from_int(lx) + sh_x * (0.88 : Float)).to_int(),
          0,
          sw - 1,
        )
        let by_i = clamp_i32(
          (Float::from_int(ly) + sh_y * (0.88 : Float)).to_int(),
          0,
          sh - 1,
        )
        br = blurred[(ry * sw + rx) * 3]
        bg_ = blurred[(gy_i * sw + gx_i) * 3 + 1]
        bb = blurred[(by_i * sw + bx_i) * 3 + 2]
      } else {
        let o = (ly * sw + lx) * 3
        br = blurred[o]
        bg_ = blurred[o + 1]
        bb = blurred[o + 2]
      }
      if mode == 0 && p1 != (1.0 : Float) {
        // BackdropBlur saturation adjustment
        let luma = br * (0.299 : Float) +
          bg_ * (0.587 : Float) +
          bb * (0.114 : Float)
        br = clamp_f32(luma + (br - luma) * p1, 0.0, 255.0)
        bg_ = clamp_f32(luma + (bg_ - luma) * p1, 0.0, 255.0)
        bb = clamp_f32(luma + (bb - luma) * p1, 0.0, 255.0)
      }
      // Premultiplied tint over blurred backdrop
      let inv_ta = (1.0 : Float) - tint_a
      let mut fr = br * inv_ta + tint_r * tint_a
      let mut fg = bg_ * inv_ta + tint_g * tint_a
      let mut fb_ = bb * inv_ta + tint_b * tint_a
      if mode == 1 {
        // FrostGlass crystalline grain + rim highlight
        if quality_tier == 0 {
          let grain = (hash12_soft(x, y) - (0.5 : Float)) * (16.0 : Float) * p1
          fr = fr + grain
          fg = fg + grain
          fb_ = fb_ + grain
        }
        let rim_dist = abs_f32(d + (0.8 : Float) * scale)
        let rim = clamp_f32(
            (1.0 : Float) -
            rim_dist / max_f32((0.8 : Float), (1.4 : Float) * scale),
            0.0,
            1.0,
          ) *
          p2 *
          (255.0 : Float)
        fr = fr + rim
        fg = fg + rim
        fb_ = fb_ + rim
      } else if mode == 2 {
        // JellyGlass subtle pastel rim highlight
        let rim_dist = abs_f32(d + (0.8 : Float) * scale)
        let rim = clamp_f32(
            (1.0 : Float) -
            rim_dist / max_f32((0.8 : Float), (1.5 : Float) * scale),
            0.0,
            1.0,
          ) *
          (68.0 : Float)
        fr = fr + rim * (0.95 : Float)
        fg = fg + rim * (0.85 : Float)
        fb_ = fb_ + rim
      }
      let out_r = clamp_i32((fr + (0.5 : Float)).to_int(), 0, 255)
      let out_g = clamp_i32((fg + (0.5 : Float)).to_int(), 0, 255)
      let out_b = clamp_i32((fb_ + (0.5 : Float)).to_int(), 0, 255)
      let a_u8 = (clamp_f32(cov, 0.0, 1.0) * (255.0 : Float) + (0.5 : Float)).to_int()
      self.blend_pixel_unchecked_u8(x, y, out_r, out_g, out_b, a_u8)
    }
  }
}

///|
/// Composite a captured offscreen content buffer back onto `self` with CRT barrel curvature,
/// scanlines, corner vignette, and subtle glass lamp highlight (aligned with `crt.slang`).
fn Framebuffer::composite_crt_content(
  self : Framebuffer,
  content : Framebuffer,
  rect : Rect,
  radius : Float,
  scanlines : Float,
  curvature : Float,
  vignette : Float,
  opacity : Float,
  clip : Rect,
  rclip : Rect,
  clip_radius : Float,
  quality_tier : Int32,
) -> Unit {
  if rect.width <= (0.0 : Float) || rect.height <= (0.0 : Float) {
    return
  }
  let visible = intersect_rect(rect, clip)
  if visible.width <= (0.0 : Float) || visible.height <= (0.0 : Float) {
    return
  }
  let x0 = clamp_i32(visible.x.to_int(), 0, self.width)
  let y0 = clamp_i32(visible.y.to_int(), 0, self.height)
  let x1 = clamp_i32(
    (visible.x + visible.width + (0.999 : Float)).to_int(),
    0,
    self.width,
  )
  let y1 = clamp_i32(
    (visible.y + visible.height + (0.999 : Float)).to_int(),
    0,
    self.height,
  )
  let hw = rect.width * (0.5 : Float)
  let hh = rect.height * (0.5 : Float)
  let cx = rect.x + hw
  let cy = rect.y + hh
  let r = clamp_f32(radius, 0.0, min_f32(hw, hh))
  let k = if quality_tier == 0 {
    (0.16 : Float) * curvature
  } else {
    (0.0 : Float)
  }
  let norm_k = (1.0 : Float) / ((1.0 : Float) + k * (0.25 : Float))
  let rows = max_f32((1.0 : Float), scanlines)
  let vis_lines = clamp_f32(
    rect.height / rows / (1.5 : Float) - (1.0 : Float),
    0.0,
    1.0,
  )
  for y in y0..<y1 {
    let py = Float::from_int(y) + (0.5 : Float)
    for x in x0..<x1 {
      let px = Float::from_int(x) + (0.5 : Float)
      let cm = clip_mask_at(px, py, rclip, clip_radius)
      if cm <= (0.001 : Float) {
        continue
      }
      let d = rounded_box_sdf(px, py, cx, cy, hw, hh, r)
      let cov = clamp_f32((0.5 : Float) - d, 0.0, 1.0) * cm * opacity
      if cov <= (0.001 : Float) {
        continue
      }
      let ux = (px - rect.x) / rect.width
      let uy = (py - rect.y) / rect.height
      if quality_tier >= 2 {
        let sx = clamp_i32(
          (ux * Float::from_int(content.width)).to_int(),
          0,
          content.width - 1,
        )
        let sy = clamp_i32(
          (uy * Float::from_int(content.height)).to_int(),
          0,
          content.height - 1,
        )
        let si = (sy * content.width + sx) * 4
        let sa = content.pixels[si + 3].to_int()
        let a_u8 = (Float::from_int(sa) * cov + (0.5 : Float)).to_int()
        self.blend_pixel_unchecked_u8(
          x,
          y,
          content.pixels[si].to_int(),
          content.pixels[si + 1].to_int(),
          content.pixels[si + 2].to_int(),
          clamp_i32(a_u8, 0, 255),
        )
        continue
      }
      let rx = ux - (0.5 : Float)
      let ry = uy - (0.5 : Float)
      let r2 = rx * rx + ry * ry
      let scale_bend = ((1.0 : Float) + k * r2) * norm_k
      let bx = rx * scale_bend + (0.5 : Float)
      let by = ry * scale_bend + (0.5 : Float)
      if bx < (0.0 : Float) ||
        bx > (1.0 : Float) ||
        by < (0.0 : Float) ||
        by > (1.0 : Float) {
        self.blend_pixel_unchecked_u8(
          x,
          y,
          0,
          0,
          0,
          (cov * (255.0 : Float)).to_int(),
        )
        continue
      }
      let sx = clamp_i32(
        (bx * Float::from_int(content.width)).to_int(),
        0,
        content.width - 1,
      )
      let sy = clamp_i32(
        (by * Float::from_int(content.height)).to_int(),
        0,
        content.height - 1,
      )
      let si = (sy * content.width + sx) * 4
      let mut cr = Float::from_int(content.pixels[si].to_int())
      let mut cg = Float::from_int(content.pixels[si + 1].to_int())
      let mut cb = Float::from_int(content.pixels[si + 2].to_int())
      // Scanlines
      let gap = (0.5 : Float) -
        (0.5 : Float) *
        Float::from_double(
          @math.cos(6.2831853 * by.to_double() * rows.to_double()),
        )
      let scan_mul = (1.0 : Float) +
        vignette *
        vis_lines *
        ((0.1 : Float) - (0.34 : Float) * ((1.0 : Float) - gap))
      // Corner vignette
      let vig_mul = max_f32(
        (0.0 : Float),
        (1.0 : Float) - vignette * (0.7 : Float) * r2,
      )
      let mul = scan_mul * vig_mul
      cr = cr * mul
      cg = cg * mul
      cb = cb * mul
      // Subtle top-left glass lamp reflection
      let lx = rx + (0.2 : Float)
      let ly = ry + (0.34 : Float)
      let lamp = Float::from_double(
          @math.exp(-((lx * lx + ly * ly) * (9.0 : Float)).to_double()),
        ) *
        (0.035 : Float) *
        vignette *
        (255.0 : Float)
      cr = clamp_f32(cr + lamp * (0.9 : Float), 0.0, 255.0)
      cg = clamp_f32(cg + lamp * (0.95 : Float), 0.0, 255.0)
      cb = clamp_f32(cb + lamp, 0.0, 255.0)
      let a_u8 = (clamp_f32(cov, 0.0, 1.0) * (255.0 : Float) + (0.5 : Float)).to_int()
      self.blend_pixel_unchecked_u8(
        x,
        y,
        (cr + (0.5 : Float)).to_int(),
        (cg + (0.5 : Float)).to_int(),
        (cb + (0.5 : Float)).to_int(),
        a_u8,
      )
    }
  }
}
