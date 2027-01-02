///|
/// Diagnostic overlay displayed above the retained UI when a dev reload or runtime error occurs.
#derive(Eq, Debug)
pub(all) struct ErrorOverlay {
  title : String
  message : String
  location : String
  details : String
}

///|
/// Interactive action buttons rendered in the bottom bar of `ErrorOverlay`.
#derive(Eq, Debug)
pub(all) enum ErrorOverlayAction {
  CopyAiContext
  RewindHealthyFrame
  Dismiss
}

///|
/// Format an `ErrorOverlay` into a compact, paste-ready context block for AI coding agents.
pub fn ErrorOverlay::format_ai_context(self : ErrorOverlay) -> String {
  let sb = StringBuilder(capacity=256)
  sb.write_string("## Kaguya Dev Error\n")
  sb.write_string("- Title: \{self.title}\n")
  if self.location.length() > 0 {
    sb.write_string("- Location: \{self.location}\n")
  }
  sb.write_string("- Message: \{self.message}\n")
  if self.details.length() > 0 {
    sb.write_string("- Details:\n```\n\{self.details}\n```\n")
  }
  sb.to_string()
}

///|
/// Compute deterministic viewport hit-test rectangles for the 3 interactive `ErrorOverlay`
/// action bar buttons (`Copy AI Context`, `Rewind Healthy Frame`, `Dismiss`).
pub fn error_overlay_action_rects(
  viewport_width : Float,
  viewport_height : Float,
) -> Array[(ErrorOverlayAction, Rect)] {
  let margin : Float = 24.0
  let card_w = max_f32((120.0 : Float), viewport_width - margin * (2.0 : Float))
  let card_h = max_f32(
    (120.0 : Float),
    viewport_height - margin * (2.0 : Float),
  )
  let btn_h : Float = 30.0
  let btn_y = margin + card_h - btn_h - (14.0 : Float)
  let gap : Float = 10.0
  let avail = max_f32(
    (90.0 : Float),
    card_w - (32.0 : Float) - gap * (2.0 : Float),
  )
  let w_copy = min_f32((170.0 : Float), avail * (0.38 : Float))
  let w_rewind = min_f32((185.0 : Float), avail * (0.40 : Float))
  let w_dismiss = min_f32((110.0 : Float), avail - w_copy - w_rewind)
  let x0 = margin + (16.0 : Float)
  let x1 = x0 + w_copy + gap
  let x2 = x1 + w_rewind + gap
  [
    (
      ErrorOverlayAction::CopyAiContext,
      { x: x0, y: btn_y, width: w_copy, height: btn_h, },
    ),
    (
      ErrorOverlayAction::RewindHealthyFrame,
      { x: x1, y: btn_y, width: w_rewind, height: btn_h, },
    ),
    (
      ErrorOverlayAction::Dismiss,
      {
        x: x2,
        y: btn_y,
        width: max_f32((48.0 : Float), w_dismiss),
        height: btn_h,
      },
    ),
  ]
}

///|
/// Flat backend-agnostic 2D paint command emitted from the retained arena.
#derive(Eq, Debug)
pub(all) enum DisplayOp {
  FillRoundedRect(
    rect~ : Rect,
    radius~ : Float,
    color~ : @ui_protocol.Color,
    opacity~ : Float,
  )
  StrokeRoundedRect(
    rect~ : Rect,
    radius~ : Float,
    width~ : Float,
    color~ : @ui_protocol.Color,
    opacity~ : Float,
  )
  BoxShadow(
    rect~ : Rect,
    radius~ : Float,
    blur~ : Float,
    color~ : @ui_protocol.Color,
    opacity~ : Float,
  )
  DrawImageRgba(
    rect~ : Rect,
    radius~ : Float,
    image_id~ : UInt32,
    revision~ : UInt32,
    img_width~ : Int32,
    img_height~ : Int32,
    rgba~ : Bytes,
    opacity~ : Float,
  )
  DrawStreamingSurface(
    rect~ : Rect,
    radius~ : Float,
    surface_id~ : UInt32,
    revision~ : UInt32,
    img_width~ : Int32,
    img_height~ : Int32,
    filter~ : @ui_protocol.FilterMode,
    rgba~ : Bytes,
    opacity~ : Float,
  )
  DrawExternalTexture(
    rect~ : Rect,
    radius~ : Float,
    handle~ : UInt64,
    generation~ : UInt64,
    width~ : Int32,
    height~ : Int32,
    opacity~ : Float,
  )
  DrawCustomEffect(
    node_id~ : UInt32,
    effect_id~ : UInt32,
    x~ : Float,
    y~ : Float,
    width~ : Float,
    height~ : Float,
    radius~ : Float,
    bleed~ : Float,
    opacity~ : Float,
    needs_backdrop~ : Bool,
    needs_history~ : Bool,
  )
  DrawText(
    x~ : Float,
    y~ : Float,
    content~ : String,
    style~ : @ui_protocol.TextStyle,
    opacity~ : Float,
    scale_x~ : Float,
    scale_y~ : Float,
    max_width~ : Float?,
  )
  PushClip(rect~ : Rect)
  PushRoundedClip(rect~ : Rect, radius~ : Float)
  PopClip
  FillGradientRect(
    rect~ : Rect,
    radius~ : Float,
    gradient~ : @ui_protocol.Gradient,
    opacity~ : Float,
  )
  StrokeGradientRect(
    rect~ : Rect,
    radius~ : Float,
    width~ : Float,
    gradient~ : @ui_protocol.Gradient,
    opacity~ : Float,
  )
  InsetShadow(
    rect~ : Rect,
    radius~ : Float,
    blur~ : Float,
    offset_x~ : Float,
    offset_y~ : Float,
    spread~ : Float,
    color~ : @ui_protocol.Color,
    opacity~ : Float,
  )
  OuterGlow(
    rect~ : Rect,
    radius~ : Float,
    glow_radius~ : Float,
    strength~ : Float,
    color~ : @ui_protocol.Color,
    opacity~ : Float,
  )
  BackdropEffect(
    rect~ : Rect,
    radius~ : Float,
    effect~ : @ui_protocol.VisualEffect,
    opacity~ : Float,
  )
  BeginContentCapture(
    rect~ : Rect,
    radius~ : Float,
    effect~ : @ui_protocol.VisualEffect,
    opacity~ : Float,
  )
  EndContentCapture
  PushRotation(cx~ : Float, cy~ : Float, angle~ : Float)
  PopRotation
  PushBlendMode(mode~ : @ui_protocol.BlendMode)
  PopBlendMode
}

///|
/// Software RGBA8 offscreen framebuffer (`4 * width * height` bytes).
pub struct Framebuffer {
  width : Int32
  height : Int32
  pixels : FixedArray[Byte]
}

///|
/// Allocate an RGBA8 framebuffer cleared to `bg`.
pub fn Framebuffer::new(
  width : Int32,
  height : Int32,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> Framebuffer {
  let w = if width < 1 { 1 } else { width }
  let h = if height < 1 { 1 } else { height }
  let total = w * h * 4
  let pixels = FixedArray::make(total, b'\x00')
  let mut idx = 0
  while idx < total {
    pixels[idx] = bg.r
    pixels[idx + 1] = bg.g
    pixels[idx + 2] = bg.b
    pixels[idx + 3] = bg.a
    idx = idx + 4
  }
  { width: w, height: h, pixels, }
}

///|
/// Construct a `Framebuffer` directly from an existing tightly-packed RGBA8 pixel array
/// (`4 * width * height` bytes), used e.g. for GPU swapchain readback and visual diffing.
pub fn Framebuffer::from_rgba_pixels(
  width : Int32,
  height : Int32,
  pixels : FixedArray[Byte],
) -> Framebuffer {
  let w = if width < 1 { 1 } else { width }
  let h = if height < 1 { 1 } else { height }
  let expected = w * h * 4
  if pixels.length() >= expected {
    { width: w, height: h, pixels, }
  } else {
    Framebuffer::new(w, h)
  }
}

///|
/// Return framebuffer width in pixels.
pub fn Framebuffer::width(self : Framebuffer) -> Int32 {
  self.width
}

///|
/// Return framebuffer height in pixels.
pub fn Framebuffer::height(self : Framebuffer) -> Int32 {
  self.height
}

///|
/// Borrow the underlying tightly-packed RGBA8 pixel buffer (`4 * width * height` bytes).
pub fn Framebuffer::raw_pixels(self : Framebuffer) -> FixedArray[Byte] {
  self.pixels
}

///|
/// Read the RGBA color at pixel coordinate `(x, y)`.
pub fn Framebuffer::pixel_at(
  self : Framebuffer,
  x : Int32,
  y : Int32,
) -> @ui_protocol.Color {
  if x < 0 || x >= self.width || y < 0 || y >= self.height {
    return { r: b'\x00', g: b'\x00', b: b'\x00', a: b'\x00', }
  }
  let idx = (y * self.width + x) * 4
  {
    r: self.pixels[idx],
    g: self.pixels[idx + 1],
    b: self.pixels[idx + 2],
    a: self.pixels[idx + 3],
  }
}

///|
/// Pixel-level visual comparison summary between two framebuffers.
#derive(Eq, Debug)
pub(all) struct PixelDiffResult {
  different_pixels : Int32
  total_pixels : Int32
  max_channel_delta : Int32
  dimension_mismatch : Bool
}

///|
/// Compare two RGBA framebuffers with an optional per-channel tolerance (`0` = exact).
pub fn diff_framebuffer(
  a : Framebuffer,
  b : Framebuffer,
  tolerance~ : Int32 = 0,
) -> PixelDiffResult {
  if a.width != b.width || a.height != b.height {
    let total = a.width * a.height
    return {
      different_pixels: total,
      total_pixels: total,
      max_channel_delta: 255,
      dimension_mismatch: true,
    }
  }
  let total = a.width * a.height
  let mut diff_count = 0
  let mut max_delta = 0
  for i in 0..<total {
    let base = i * 4
    let mut pixel_diff = false
    for c in 0..<4 {
      let va = a.pixels[base + c].to_int()
      let vb = b.pixels[base + c].to_int()
      let d = if va >= vb { va - vb } else { vb - va }
      if d > max_delta {
        max_delta = d
      }
      if d > tolerance {
        pixel_diff = true
      }
    }
    if pixel_diff {
      diff_count = diff_count + 1
    }
  }
  {
    different_pixels: diff_count,
    total_pixels: total,
    max_channel_delta: max_delta,
    dimension_mismatch: false,
  }
}

///|
/// Rich visual diff result including changed pixel ratio, tight changed bounding box,
/// and a highlighted diff overlay framebuffer (for `dev_diff_visual`).
pub struct VisualDiffResult {
  different_pixels : Int32
  total_pixels : Int32
  change_ratio : Double
  max_channel_delta : Int32
  dimension_mismatch : Bool
  changed_bbox : Rect?
  highlight : Framebuffer
}

///|
/// Compare two RGBA framebuffers and compute the changed bounding box, pixel ratio,
/// and a highlighted diff visualization framebuffer (unchanged pixels dimmed, changed pixels tinted magenta/red).
pub fn diff_framebuffer_visual(
  before : Framebuffer,
  after : Framebuffer,
  tolerance~ : Int32 = 2,
) -> VisualDiffResult {
  let out_w = if after.width > 0 { after.width } else { 1 }
  let out_h = if after.height > 0 { after.height } else { 1 }
  let highlight = Framebuffer::new(
    out_w,
    out_h,
    bg=@ui_protocol.Color::rgb(0, 0, 0),
  )
  if before.width != after.width || before.height != after.height {
    let total = out_w * out_h
    for i in 0..<total {
      let base = i * 4
      highlight.pixels[base] = (239).to_byte()
      highlight.pixels[base + 1] = (68).to_byte()
      highlight.pixels[base + 2] = (68).to_byte()
      highlight.pixels[base + 3] = (255).to_byte()
    }
    return {
      different_pixels: total,
      total_pixels: total,
      change_ratio: 1.0,
      max_channel_delta: 255,
      dimension_mismatch: true,
      changed_bbox: Some({
        x: 0.0,
        y: 0.0,
        width: Float::from_int(out_w),
        height: Float::from_int(out_h),
      }),
      highlight,
    }
  }
  let total = after.width * after.height
  let mut diff_count = 0
  let mut max_delta = 0
  let mut min_x = after.width
  let mut min_y = after.height
  let mut max_x = -1
  let mut max_y = -1
  for y in 0..<after.height {
    for x in 0..<after.width {
      let base = (y * after.width + x) * 4
      let mut pixel_diff = false
      for c in 0..<4 {
        let va = before.pixels[base + c].to_int()
        let vb = after.pixels[base + c].to_int()
        let d = if va >= vb { va - vb } else { vb - va }
        if d > max_delta {
          max_delta = d
        }
        if d > tolerance {
          pixel_diff = true
        }
      }
      if pixel_diff {
        diff_count = diff_count + 1
        if x < min_x {
          min_x = x
        }
        if y < min_y {
          min_y = y
        }
        if x > max_x {
          max_x = x
        }
        if y > max_y {
          max_y = y
        }
        // Highlight changed pixel with vivid magenta blend over after pixel
        let r = (after.pixels[base].to_int() + 255) / 2
        let g = after.pixels[base + 1].to_int() / 4
        let b = (after.pixels[base + 2].to_int() + 180) / 2
        highlight.pixels[base] = r.to_byte()
        highlight.pixels[base + 1] = g.to_byte()
        highlight.pixels[base + 2] = b.to_byte()
        highlight.pixels[base + 3] = (255).to_byte()
      } else {
        // Dim unchanged background for clear visual diff inspection
        highlight.pixels[base] = (after.pixels[base].to_int() / 3).to_byte()
        highlight.pixels[base + 1] = (after.pixels[base + 1].to_int() / 3).to_byte()
        highlight.pixels[base + 2] = (after.pixels[base + 2].to_int() / 3).to_byte()
        highlight.pixels[base + 3] = (255).to_byte()
      }
    }
  }
  let bbox : Rect? = if diff_count > 0 && max_x >= min_x && max_y >= min_y {
    Some({
      x: Float::from_int(min_x),
      y: Float::from_int(min_y),
      width: Float::from_int(max_x - min_x + 1),
      height: Float::from_int(max_y - min_y + 1),
    })
  } else {
    None
  }
  let ratio = if total > 0 {
    diff_count.to_double() / total.to_double()
  } else {
    0.0
  }
  {
    different_pixels: diff_count,
    total_pixels: total,
    change_ratio: ratio,
    max_channel_delta: max_delta,
    dimension_mismatch: false,
    changed_bbox: bbox,
    highlight,
  }
}

///|
fn clamp_i32(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn clamp_f32(v : Float, lo : Float, hi : Float) -> Float {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn abs_f32(v : Float) -> Float {
  if v < (0.0 : Float) {
    -v
  } else {
    v
  }
}

///|
fn min_f32(a : Float, b : Float) -> Float {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn intersect_rect(a : Rect, b : Rect) -> Rect {
  let x1 = if a.x > b.x { a.x } else { b.x }
  let y1 = if a.y > b.y { a.y } else { b.y }
  let x2 = min_f32(a.x + a.width, b.x + b.width)
  let y2 = min_f32(a.y + a.height, b.y + b.height)
  let w = if x2 > x1 { x2 - x1 } else { (0.0 : Float) }
  let h = if y2 > y1 { y2 - y1 } else { (0.0 : Float) }
  { x: x1, y: y1, width: w, height: h, }
}

///|
/// Exact rounded division by 255 for `0 <= x <= 65025` (`(x + 127) / 255`).
fn div255_round(x : Int32) -> Int32 {
  let t = x + 128
  (t + (t >> 8)) >> 8
}

///|
fn floor_f32_to_i32(v : Float) -> Int32 {
  let i = v.to_int()
  if Float::from_int(i) > v {
    i - 1
  } else {
    i
  }
}

///|
fn ceil_f32_to_i32(v : Float) -> Int32 {
  let i = v.to_int()
  if Float::from_int(i) < v {
    i + 1
  } else {
    i
  }
}

///|
fn Framebuffer::fill_span_opaque(
  self : Framebuffer,
  y : Int32,
  x0 : Int32,
  x1 : Int32,
  r : Byte,
  g : Byte,
  b : Byte,
) -> Unit {
  if x0 >= x1 {
    return
  }
  let mut idx = (y * self.width + x0) * 4
  let end = (y * self.width + x1) * 4
  while idx < end {
    self.pixels[idx] = r
    self.pixels[idx + 1] = g
    self.pixels[idx + 2] = b
    self.pixels[idx + 3] = b'\xFF'
    idx = idx + 4
  }
}

///|
fn Framebuffer::fill_span_alpha(
  self : Framebuffer,
  y : Int32,
  x0 : Int32,
  x1 : Int32,
  sr : Int32,
  sg : Int32,
  sb : Int32,
  a_u8 : Int32,
) -> Unit {
  if x0 >= x1 || a_u8 <= 0 {
    return
  }
  if a_u8 >= 255 {
    self.fill_span_opaque(y, x0, x1, sr.to_byte(), sg.to_byte(), sb.to_byte())
    return
  }
  let inv = 255 - a_u8
  let sr_a = sr * a_u8
  let sg_a = sg * a_u8
  let sb_a = sb * a_u8
  let mut idx = (y * self.width + x0) * 4
  let end = (y * self.width + x1) * 4
  while idx < end {
    self.pixels[idx] = div255_round(sr_a + self.pixels[idx].to_int() * inv).to_byte()
    self.pixels[idx + 1] = div255_round(
      sg_a + self.pixels[idx + 1].to_int() * inv,
    ).to_byte()
    self.pixels[idx + 2] = div255_round(
      sb_a + self.pixels[idx + 2].to_int() * inv,
    ).to_byte()
    self.pixels[idx + 3] = b'\xFF'
    idx = idx + 4
  }
}

///|
fn Framebuffer::blend_pixel_unchecked_u8(
  self : Framebuffer,
  x : Int32,
  y : Int32,
  sr : Int32,
  sg : Int32,
  sb : Int32,
  a_u8 : Int32,
) -> Unit {
  if a_u8 <= 0 {
    return
  }
  let idx = (y * self.width + x) * 4
  if a_u8 >= 255 {
    self.pixels[idx] = sr.to_byte()
    self.pixels[idx + 1] = sg.to_byte()
    self.pixels[idx + 2] = sb.to_byte()
    self.pixels[idx + 3] = b'\xFF'
    return
  }
  let inv = 255 - a_u8
  self.pixels[idx] = div255_round(sr * a_u8 + self.pixels[idx].to_int() * inv).to_byte()
  self.pixels[idx + 1] = div255_round(
    sg * a_u8 + self.pixels[idx + 1].to_int() * inv,
  ).to_byte()
  self.pixels[idx + 2] = div255_round(
    sb * a_u8 + self.pixels[idx + 2].to_int() * inv,
  ).to_byte()
  self.pixels[idx + 3] = b'\xFF'
}

///|
fn Framebuffer::blend_pixel(
  self : Framebuffer,
  x : Int32,
  y : Int32,
  color : @ui_protocol.Color,
  alpha : Float,
) -> Unit {
  if x < 0 || x >= self.width || y < 0 || y >= self.height {
    return
  }
  let effective_alpha = clamp_f32(
    alpha * (Float::from_int(color.a.to_int()) / (255.0 : Float)),
    0.0,
    1.0,
  )
  let a_u8 = (effective_alpha * (255.0 : Float) + (0.5 : Float)).to_int()
  if a_u8 <= 0 {
    return
  }
  self.blend_pixel_unchecked_u8(
    x,
    y,
    color.r.to_int(),
    color.g.to_int(),
    color.b.to_int(),
    a_u8,
  )
}

///|
/// Blend a premultiplied floating-point RGBA pixel (`pr, pg, pb, pa` in `0.0..1.0`)
/// using Porter-Duff `source-over` (`ONE, ONE_MINUS_SRC_ALPHA`).
fn Framebuffer::blend_premul_pixel(
  self : Framebuffer,
  x : Int32,
  y : Int32,
  pr : Float,
  pg : Float,
  pb : Float,
  pa : Float,
) -> Unit {
  if x < 0 || x >= self.width || y < 0 || y >= self.height {
    return
  }
  let a = clamp_f32(pa, 0.0, 1.0)
  if a <= (0.001 : Float) {
    return
  }
  let idx = (y * self.width + x) * 4
  let inv = (1.0 : Float) - a
  let dr = Float::from_int(self.pixels[idx].to_int()) / (255.0 : Float)
  let dg = Float::from_int(self.pixels[idx + 1].to_int()) / (255.0 : Float)
  let db = Float::from_int(self.pixels[idx + 2].to_int()) / (255.0 : Float)
  let or_ = clamp_i32(
    ((pr + dr * inv) * (255.0 : Float) + (0.5 : Float)).to_int(),
    0,
    255,
  )
  let og_ = clamp_i32(
    ((pg + dg * inv) * (255.0 : Float) + (0.5 : Float)).to_int(),
    0,
    255,
  )
  let ob_ = clamp_i32(
    ((pb + db * inv) * (255.0 : Float) + (0.5 : Float)).to_int(),
    0,
    255,
  )
  self.pixels[idx] = or_.to_byte()
  self.pixels[idx + 1] = og_.to_byte()
  self.pixels[idx + 2] = ob_.to_byte()
  self.pixels[idx + 3] = b'\xFF'
}

///|
/// Fast Abramowitz & Stegun 7.1.27 rational approximation to the Gaussian error function `erf(x)`
/// (max error `< 5e-4`, identical to the GPU GLSL/HLSL Uber-Quad shadow shader).
pub fn erf_approx(x : Float) -> Float {
  let s : Float = if x < (0.0 : Float) { -1.0 } else { 1.0 }
  let a = abs_f32(x)
  let t : Float = (1.0 : Float) +
    (
      (0.278393 : Float) +
      ((0.230389 : Float) + ((0.000972 : Float) + (0.078108 : Float) * a) * a) *
      a
    ) *
    a
  let t2 = t * t
  s - s / (t2 * t2)
}

///|
/// Analytic single-pass Gaussian outer box shadow coverage (`0.0..1.0`) for a rounded box.
/// Uses exact separable 2D `erf` for sharp corners and exact `erf`-weighted 4-slice
/// Evan Wallace integration for rounded corners (matching GPU GLSL/HLSL shaders).
pub fn analytic_box_shadow_coverage(
  px : Float,
  py : Float,
  rect : Rect,
  radius : Float,
  sigma : Float,
) -> Float {
  let half_w = rect.width * (0.5 : Float)
  let half_h = rect.height * (0.5 : Float)
  if half_w <= (0.0 : Float) || half_h <= (0.0 : Float) {
    return 0.0
  }
  let cx = rect.x + half_w
  let cy = rect.y + half_h
  let r = clamp_f32(radius, 0.0, min_f32(half_w, half_h))
  if sigma <= (0.05 : Float) {
    let d = rounded_box_sdf(px, py, cx, cy, half_w, half_h, r)
    return clamp_f32((0.5 : Float) - d, 0.0, 1.0)
  }
  let rel_x = px - cx
  let rel_y = py - cy
  let inv_s = (1.0 : Float) / ((1.41421356 : Float) * sigma)
  if r <= (0.01 : Float) {
    let sx = (0.5 : Float) *
      (
        erf_approx((rel_x + half_w) * inv_s) -
        erf_approx((rel_x - half_w) * inv_s)
      )
    let sy = (0.5 : Float) *
      (
        erf_approx((rel_y + half_h) * inv_s) -
        erf_approx((rel_y - half_h) * inv_s)
      )
    return clamp_f32(sx * sy, 0.0, 1.0)
  }
  let span = (3.0 : Float) * sigma
  let low = max_f32(-half_h, rel_y - span)
  let high = min_f32(half_h, rel_y + span)
  if high <= low {
    return 0.0
  }
  let step = (high - low) * (0.25 : Float)
  let mut acc : Float = 0.0
  let mut ya = low
  let mut erf_prev = erf_approx((ya - rel_y) * inv_s)
  for _ in 0..<4 {
    let yb = ya + step
    let erf_next = erf_approx((yb - rel_y) * inv_s)
    let w = (0.5 : Float) * (erf_next - erf_prev)
    let ym = (0.5 : Float) * (ya + yb)
    let delta = min_f32(half_h - r - abs_f32(ym), (0.0 : Float))
    let rad_sq = r * r - delta * delta
    let curved = half_w -
      r +
      (if rad_sq > (0.0 : Float) { rad_sq.sqrt() } else { (0.0 : Float) })
    let sx = (0.5 : Float) *
      (
        erf_approx((rel_x + curved) * inv_s) -
        erf_approx((rel_x - curved) * inv_s)
      )
    acc = acc + sx * w
    ya = yb
    erf_prev = erf_next
  }
  clamp_f32(acc, 0.0, 1.0)
}

///|
fn Framebuffer::draw_box_shadow(
  self : Framebuffer,
  rect : Rect,
  radius : Float,
  blur : Float,
  color : @ui_protocol.Color,
  opacity : Float,
  clip : Rect,
) -> Unit {
  if rect.width <= (0.0 : Float) || rect.height <= (0.0 : Float) {
    return
  }
  let eff_alpha = clamp_f32(
    opacity * (Float::from_int(color.a.to_int()) / (255.0 : Float)),
    0.0,
    1.0,
  )
  let eff_alpha_255 = eff_alpha * (255.0 : Float)
  if eff_alpha_255 < (0.5 : Float) {
    return
  }
  let sigma = max_f32((0.0 : Float), blur * (0.5 : Float))
  let pad = Float::from_int(((3.0 : Float) * sigma + (1.999 : Float)).to_int())
  let expanded : Rect = {
    x: rect.x - pad,
    y: rect.y - pad,
    width: rect.width + pad * (2.0 : Float),
    height: rect.height + pad * (2.0 : Float),
  }
  let bounds = intersect_rect(expanded, clip)
  if bounds.width <= (0.0 : Float) || bounds.height <= (0.0 : Float) {
    return
  }
  let x0 = clamp_i32(bounds.x.to_int(), 0, self.width)
  let y0 = clamp_i32(bounds.y.to_int(), 0, self.height)
  let x1 = clamp_i32(
    (bounds.x + bounds.width + (0.999 : Float)).to_int(),
    0,
    self.width,
  )
  let y1 = clamp_i32(
    (bounds.y + bounds.height + (0.999 : Float)).to_int(),
    0,
    self.height,
  )
  if x0 >= x1 || y0 >= y1 {
    return
  }
  let half_w = rect.width * (0.5 : Float)
  let half_h = rect.height * (0.5 : Float)
  let cx = rect.x + half_w
  let cy = rect.y + half_h
  let r = clamp_f32(radius, 0.0, min_f32(half_w, half_h))
  let sr = color.r.to_int()
  let sg = color.g.to_int()
  let sb = color.b.to_int()
  if sigma <= (0.05 : Float) {
    for py in y0..<y1 {
      let fy = Float::from_int(py) + (0.5 : Float)
      for px in x0..<x1 {
        let fx = Float::from_int(px) + (0.5 : Float)
        let d = rounded_box_sdf(fx, fy, cx, cy, half_w, half_h, r)
        let cov = clamp_f32((0.5 : Float) - d, 0.0, 1.0)
        if cov > (0.001 : Float) {
          let a_u8 = (eff_alpha_255 * cov + (0.5 : Float)).to_int()
          self.blend_pixel_unchecked_u8(px, py, sr, sg, sb, a_u8)
        }
      }
    }
    return
  }
  let inv_s = (1.0 : Float) / ((1.41421356 : Float) * sigma)
  let bw = x1 - x0
  // Precompute flat-box horizontal error function sx_flat[px - x0] once.
  let sx_flat = FixedArray::make(bw, (0.0 : Float))
  for i in 0..<bw {
    let rel_x = Float::from_int(x0 + i) + (0.5 : Float) - cx
    sx_flat[i] = (0.5 : Float) *
      (
        erf_approx((rel_x + half_w) * inv_s) -
        erf_approx((rel_x - half_w) * inv_s)
      )
  }
  if r <= (0.01 : Float) {
    for py in y0..<y1 {
      let rel_y = Float::from_int(py) + (0.5 : Float) - cy
      let sy = (0.5 : Float) *
        (
          erf_approx((rel_y + half_h) * inv_s) -
          erf_approx((rel_y - half_h) * inv_s)
        )
      if sy <= (0.001 : Float) {
        continue
      }
      let row_scale = eff_alpha_255 * sy
      for i in 0..<bw {
        let cov = sx_flat[i]
        if cov > (0.001 : Float) {
          let a_u8 = clamp_i32(
            (row_scale * cov + (0.5 : Float)).to_int(),
            0,
            255,
          )
          self.blend_pixel_unchecked_u8(x0 + i, py, sr, sg, sb, a_u8)
        }
      }
    }
    return
  }
  let span = (3.0 : Float) * sigma
  let flat_margin = (3.5 : Float) * sigma
  let flat_half_x = half_w - flat_margin
  let flat_x0 = if flat_half_x > (0.0 : Float) {
    clamp_i32(ceil_f32_to_i32(cx - flat_half_x - (0.5 : Float)), x0, x1)
  } else {
    x1
  }
  let flat_x1 = if flat_half_x > (0.0 : Float) {
    clamp_i32(floor_f32_to_i32(cx + flat_half_x + (0.5 : Float)), flat_x0, x1)
  } else {
    flat_x0
  }
  for py in y0..<y1 {
    let rel_y = Float::from_int(py) + (0.5 : Float) - cy
    let low = max_f32(-half_h, rel_y - span)
    let high = min_f32(half_h, rel_y + span)
    if high <= low {
      continue
    }
    let step = (high - low) * (0.25 : Float)
    let mut ya = low
    let mut erf_prev = erf_approx((ya - rel_y) * inv_s)
    // Hoist the 4 vertical slice weights and curved half-widths out of the px loop!
    let mut w0 : Float = 0.0
    let mut w1 : Float = 0.0
    let mut w2 : Float = 0.0
    let mut w3 : Float = 0.0
    let mut c0 : Float = half_w
    let mut c1 : Float = half_w
    let mut c2 : Float = half_w
    let mut c3 : Float = half_w
    let mut all_flat = true
    let mut c_min : Float = half_w
    for k in 0..<4 {
      let yb = ya + step
      let erf_next = erf_approx((yb - rel_y) * inv_s)
      let wk = (0.5 : Float) * (erf_next - erf_prev)
      let ym = (0.5 : Float) * (ya + yb)
      let delta = min_f32(half_h - r - abs_f32(ym), (0.0 : Float))
      let ck = if delta < (0.0 : Float) {
        all_flat = false
        let rad_sq = r * r - delta * delta
        half_w -
        r +
        (if rad_sq > (0.0 : Float) { rad_sq.sqrt() } else { (0.0 : Float) })
      } else {
        half_w
      }
      if ck < c_min {
        c_min = ck
      }
      if k == 0 {
        w0 = wk
        c0 = ck
      } else if k == 1 {
        w1 = wk
        c1 = ck
      } else if k == 2 {
        w2 = wk
        c2 = ck
      } else {
        w3 = wk
        c3 = ck
      }
      ya = yb
      erf_prev = erf_next
    }
    let w_sum = w0 + w1 + w2 + w3
    if w_sum <= (0.001 : Float) {
      continue
    }
    if all_flat {
      let row_scale = eff_alpha_255 * w_sum
      // Left wing before flat interior
      for px in x0..<flat_x0 {
        let cov = sx_flat[px - x0]
        if cov > (0.001 : Float) {
          let a_u8 = clamp_i32(
            (row_scale * cov + (0.5 : Float)).to_int(),
            0,
            255,
          )
          self.blend_pixel_unchecked_u8(px, py, sr, sg, sb, a_u8)
        }
      }
      // Constant flat interior span (zero erf, zero sqrt!)
      if flat_x0 < flat_x1 {
        let a_mid = clamp_i32((row_scale + (0.5 : Float)).to_int(), 0, 255)
        self.fill_span_alpha(py, flat_x0, flat_x1, sr, sg, sb, a_mid)
      }
      // Right wing after flat interior
      for px in flat_x1..<x1 {
        let cov = sx_flat[px - x0]
        if cov > (0.001 : Float) {
          let a_u8 = clamp_i32(
            (row_scale * cov + (0.5 : Float)).to_int(),
            0,
            255,
          )
          self.blend_pixel_unchecked_u8(px, py, sr, sg, sb, a_u8)
        }
      }
    } else {
      let mid_half = c_min - flat_margin
      let mx0 = if mid_half > (0.0 : Float) {
        clamp_i32(ceil_f32_to_i32(cx - mid_half - (0.5 : Float)), x0, x1)
      } else {
        x1
      }
      let mx1 = if mid_half > (0.0 : Float) {
        clamp_i32(floor_f32_to_i32(cx + mid_half + (0.5 : Float)), mx0, x1)
      } else {
        mx0
      }
      // Left rounded corner wing
      for px in x0..<mx0 {
        let rel_x = Float::from_int(px) + (0.5 : Float) - cx
        let acc = (0.5 : Float) *
          (
            w0 *
            (
              erf_approx((rel_x + c0) * inv_s) -
              erf_approx((rel_x - c0) * inv_s)
            ) +
            w1 *
            (
              erf_approx((rel_x + c1) * inv_s) -
              erf_approx((rel_x - c1) * inv_s)
            ) +
            w2 *
            (
              erf_approx((rel_x + c2) * inv_s) -
              erf_approx((rel_x - c2) * inv_s)
            ) +
            w3 *
            (
              erf_approx((rel_x + c3) * inv_s) -
              erf_approx((rel_x - c3) * inv_s)
            )
          )
        let cov = clamp_f32(acc, 0.0, 1.0)
        if cov > (0.001 : Float) {
          let a_u8 = clamp_i32(
            (eff_alpha_255 * cov + (0.5 : Float)).to_int(),
            0,
            255,
          )
          self.blend_pixel_unchecked_u8(px, py, sr, sg, sb, a_u8)
        }
      }
      // Flat top/bottom edge middle span (zero erf!)
      if mx0 < mx1 {
        let a_mid = clamp_i32(
          (eff_alpha_255 * clamp_f32(w_sum, 0.0, 1.0) + (0.5 : Float)).to_int(),
          0,
          255,
        )
        self.fill_span_alpha(py, mx0, mx1, sr, sg, sb, a_mid)
      }
      // Right rounded corner wing
      for px in mx1..<x1 {
        let rel_x = Float::from_int(px) + (0.5 : Float) - cx
        let acc = (0.5 : Float) *
          (
            w0 *
            (
              erf_approx((rel_x + c0) * inv_s) -
              erf_approx((rel_x - c0) * inv_s)
            ) +
            w1 *
            (
              erf_approx((rel_x + c1) * inv_s) -
              erf_approx((rel_x - c1) * inv_s)
            ) +
            w2 *
            (
              erf_approx((rel_x + c2) * inv_s) -
              erf_approx((rel_x - c2) * inv_s)
            ) +
            w3 *
            (
              erf_approx((rel_x + c3) * inv_s) -
              erf_approx((rel_x - c3) * inv_s)
            )
          )
        let cov = clamp_f32(acc, 0.0, 1.0)
        if cov > (0.001 : Float) {
          let a_u8 = clamp_i32(
            (eff_alpha_255 * cov + (0.5 : Float)).to_int(),
            0,
            255,
          )
          self.blend_pixel_unchecked_u8(px, py, sr, sg, sb, a_u8)
        }
      }
    }
  }
}

///|
fn sample_rgba_premul(
  rgba : Bytes,
  img_w : Int32,
  img_h : Int32,
  tx : Int32,
  ty : Int32,
) -> (Float, Float, Float, Float) {
  let cx = clamp_i32(tx, 0, img_w - 1)
  let cy = clamp_i32(ty, 0, img_h - 1)
  let off = (cy * img_w + cx) * 4
  let inv255 : Float = (1.0 : Float) / (255.0 : Float)
  let a = Float::from_int(rgba[off + 3].to_int()) * inv255
  let r = Float::from_int(rgba[off + 0].to_int()) * inv255 * a
  let g = Float::from_int(rgba[off + 1].to_int()) * inv255 * a
  let b = Float::from_int(rgba[off + 2].to_int()) * inv255 * a
  (r, g, b, a)
}

///|
fn Framebuffer::draw_image_rgba(
  self : Framebuffer,
  rect : Rect,
  radius : Float,
  img_w : Int32,
  img_h : Int32,
  rgba : Bytes,
  opacity : Float,
  clip : Rect,
) -> Unit {
  self.draw_image_rgba_filtered(
    rect,
    radius,
    img_w,
    img_h,
    rgba,
    opacity,
    clip,
    nearest=false,
  )
}

///|
fn Framebuffer::draw_image_rgba_filtered(
  self : Framebuffer,
  rect : Rect,
  radius : Float,
  img_w : Int32,
  img_h : Int32,
  rgba : Bytes,
  opacity : Float,
  clip : Rect,
  nearest~ : Bool = false,
) -> Unit {
  if rect.width <= (0.0 : Float) ||
    rect.height <= (0.0 : Float) ||
    img_w <= 0 ||
    img_h <= 0 ||
    rgba.length() < img_w * img_h * 4 {
    return
  }
  let bounds = intersect_rect(rect, clip)
  if bounds.width <= (0.0 : Float) || bounds.height <= (0.0 : Float) {
    return
  }
  let x0 = clamp_i32(bounds.x.to_int(), 0, self.width)
  let y0 = clamp_i32(bounds.y.to_int(), 0, self.height)
  let x1 = clamp_i32(
    (bounds.x + bounds.width + (0.999 : Float)).to_int(),
    0,
    self.width,
  )
  let y1 = clamp_i32(
    (bounds.y + bounds.height + (0.999 : Float)).to_int(),
    0,
    self.height,
  )
  let half_w = rect.width * (0.5 : Float)
  let half_h = rect.height * (0.5 : Float)
  let cx = rect.x + half_w
  let cy = rect.y + half_h
  let r = clamp_f32(radius, 0.0, min_f32(half_w, half_h))
  if nearest {
    let op_clamped = clamp_f32(opacity, 0.0, 1.0)
    if op_clamped <= (0.001 : Float) {
      return
    }
    let iw_f = Float::from_int(img_w)
    let ih_f = Float::from_int(img_h)
    for py in y0..<y1 {
      let fy = Float::from_int(py) + (0.5 : Float)
      let v = clamp_f32((fy - rect.y) / rect.height, 0.0, 0.99999)
      let sy = clamp_i32((v * ih_f).to_int(), 0, img_h - 1)
      let src_row = sy * img_w * 4
      for px in x0..<x1 {
        let fx = Float::from_int(px) + (0.5 : Float)
        let cov = if r > (0.01 : Float) {
          let d = rounded_box_sdf(fx, fy, cx, cy, half_w, half_h, r)
          clamp_f32((0.5 : Float) - d, 0.0, 1.0)
        } else {
          (1.0 : Float)
        }
        if cov <= (0.001 : Float) {
          continue
        }
        let u = clamp_f32((fx - rect.x) / rect.width, 0.0, 0.99999)
        let sx = clamp_i32((u * iw_f).to_int(), 0, img_w - 1)
        let soff = src_row + sx * 4
        let sa = rgba[soff + 3].to_int()
        if sa <= 0 {
          continue
        }
        let col : @ui_protocol.Color = {
          r: rgba[soff],
          g: rgba[soff + 1],
          b: rgba[soff + 2],
          a: rgba[soff + 3],
        }
        self.blend_pixel(px, py, col, op_clamped * cov)
      }
    }
    return
  }
  // Fast 1:1 integer-aligned path (no 4-tap bilinear overhead for SVG/Lottie/Emoji at native size).
  let rx_i = floor_f32_to_i32(rect.x + (0.5 : Float))
  let ry_i = floor_f32_to_i32(rect.y + (0.5 : Float))
  if r <= (0.01 : Float) &&
    abs_f32(rect.width - Float::from_int(img_w)) < (0.01 : Float) &&
    abs_f32(rect.height - Float::from_int(img_h)) < (0.01 : Float) &&
    abs_f32(rect.x - Float::from_int(rx_i)) < (0.01 : Float) &&
    abs_f32(rect.y - Float::from_int(ry_i)) < (0.01 : Float) {
    let op_u8 = clamp_i32(
      (clamp_f32(opacity, 0.0, 1.0) * (255.0 : Float) + (0.5 : Float)).to_int(),
      0,
      255,
    )
    if op_u8 <= 0 {
      return
    }
    for py in y0..<y1 {
      let sy = clamp_i32(py - ry_i, 0, img_h - 1)
      let src_row = sy * img_w * 4
      let dst_row = py * self.width * 4
      for px in x0..<x1 {
        let sx = clamp_i32(px - rx_i, 0, img_w - 1)
        let soff = src_row + sx * 4
        let sa = rgba[soff + 3].to_int()
        if sa == 0 {
          continue
        }
        let a = if op_u8 == 255 { sa } else { div255_round(sa * op_u8) }
        if a <= 0 {
          continue
        }
        let doff = dst_row + px * 4
        if a >= 255 {
          self.pixels[doff] = rgba[soff]
          self.pixels[doff + 1] = rgba[soff + 1]
          self.pixels[doff + 2] = rgba[soff + 2]
          self.pixels[doff + 3] = b'\xFF'
        } else {
          let inv = 255 - a
          self.pixels[doff] = div255_round(
            rgba[soff].to_int() * a + self.pixels[doff].to_int() * inv,
          ).to_byte()
          self.pixels[doff + 1] = div255_round(
            rgba[soff + 1].to_int() * a + self.pixels[doff + 1].to_int() * inv,
          ).to_byte()
          self.pixels[doff + 2] = div255_round(
            rgba[soff + 2].to_int() * a + self.pixels[doff + 2].to_int() * inv,
          ).to_byte()
          self.pixels[doff + 3] = b'\xFF'
        }
      }
    }
    return
  }
  let iw_f = Float::from_int(img_w)
  let ih_f = Float::from_int(img_h)
  for py in y0..<y1 {
    let fy = Float::from_int(py) + (0.5 : Float)
    let v = (fy - rect.y) / rect.height
    let sy = v * ih_f - (0.5 : Float)
    let ty0 = sy.to_double().floor().to_int()
    let fy_w = sy - Float::from_int(ty0)
    let ty1 = ty0 + 1
    for px in x0..<x1 {
      let fx = Float::from_int(px) + (0.5 : Float)
      let mask : Float = if r <= (0.01 : Float) {
        1.0
      } else {
        let d = rounded_box_sdf(fx, fy, cx, cy, half_w, half_h, r)
        clamp_f32((0.5 : Float) - d, 0.0, 1.0)
      }
      if mask <= (0.001 : Float) {
        continue
      }
      let u = (fx - rect.x) / rect.width
      let sx = u * iw_f - (0.5 : Float)
      let tx0 = sx.to_double().floor().to_int()
      let fx_w = sx - Float::from_int(tx0)
      let tx1 = tx0 + 1
      let (r00, g00, b00, a00) = sample_rgba_premul(
        rgba, img_w, img_h, tx0, ty0,
      )
      let (r10, g10, b10, a10) = sample_rgba_premul(
        rgba, img_w, img_h, tx1, ty0,
      )
      let (r01, g01, b01, a01) = sample_rgba_premul(
        rgba, img_w, img_h, tx0, ty1,
      )
      let (r11, g11, b11, a11) = sample_rgba_premul(
        rgba, img_w, img_h, tx1, ty1,
      )
      let w00 = ((1.0 : Float) - fx_w) * ((1.0 : Float) - fy_w)
      let w10 = fx_w * ((1.0 : Float) - fy_w)
      let w01 = ((1.0 : Float) - fx_w) * fy_w
      let w11 = fx_w * fy_w
      let scale = opacity * mask
      let pr = (r00 * w00 + r10 * w10 + r01 * w01 + r11 * w11) * scale
      let pg = (g00 * w00 + g10 * w10 + g01 * w01 + g11 * w11) * scale
      let pb = (b00 * w00 + b10 * w10 + b01 * w01 + b11 * w11) * scale
      let pa = (a00 * w00 + a10 * w10 + a01 * w01 + a11 * w11) * scale
      self.blend_premul_pixel(px, py, pr, pg, pb, pa)
    }
  }
}

///|
/// Signed distance from point `(px, py)` to a rounded box centered at `(cx, cy)`.
fn rounded_box_sdf(
  px : Float,
  py : Float,
  cx : Float,
  cy : Float,
  half_w : Float,
  half_h : Float,
  radius : Float,
) -> Float {
  let qx = abs_f32(px - cx) - (half_w - radius)
  let qy = abs_f32(py - cy) - (half_h - radius)
  let ox = if qx > (0.0 : Float) { qx } else { (0.0 : Float) }
  let oy = if qy > (0.0 : Float) { qy } else { (0.0 : Float) }
  let outside = (ox * ox + oy * oy).sqrt()
  let inside = min_f32(if qx > qy { qx } else { qy }, (0.0 : Float))
  outside + inside - radius
}

///|
fn Framebuffer::fill_rounded_rect(
  self : Framebuffer,
  rect : Rect,
  radius : Float,
  color : @ui_protocol.Color,
  opacity : Float,
  clip : Rect,
) -> Unit {
  let bounds = intersect_rect(rect, clip)
  if bounds.width <= (0.0 : Float) || bounds.height <= (0.0 : Float) {
    return
  }
  let eff_alpha = clamp_f32(
    opacity * (Float::from_int(color.a.to_int()) / (255.0 : Float)),
    0.0,
    1.0,
  )
  let eff_alpha_255 = eff_alpha * (255.0 : Float)
  let base_a = (eff_alpha_255 + (0.5 : Float)).to_int()
  if base_a <= 0 {
    return
  }
  let x0 = clamp_i32(bounds.x.to_int(), 0, self.width)
  let y0 = clamp_i32(bounds.y.to_int(), 0, self.height)
  let x1 = clamp_i32(
    (bounds.x + bounds.width + (0.999 : Float)).to_int(),
    0,
    self.width,
  )
  let y1 = clamp_i32(
    (bounds.y + bounds.height + (0.999 : Float)).to_int(),
    0,
    self.height,
  )
  if x0 >= x1 || y0 >= y1 {
    return
  }
  let sr = color.r.to_int()
  let sg = color.g.to_int()
  let sb = color.b.to_int()
  let half_w = rect.width * (0.5 : Float)
  let half_h = rect.height * (0.5 : Float)
  let cx = rect.x + half_w
  let cy = rect.y + half_h
  let r = clamp_f32(radius, 0.0, min_f32(half_w, half_h))
  if r <= (0.01 : Float) {
    for py in y0..<y1 {
      self.fill_span_alpha(py, x0, x1, sr, sg, sb, base_a)
    }
    return
  }
  // Exact 9-slice decomposition: interior flat spans skip SDF & sqrt completely!
  let edge_x0 = clamp_i32(ceil_f32_to_i32(rect.x), x0, x1)
  let edge_x1 = clamp_i32(floor_f32_to_i32(rect.x + rect.width), edge_x0, x1)
  let edge_y0 = clamp_i32(ceil_f32_to_i32(rect.y), y0, y1)
  let edge_y1 = clamp_i32(floor_f32_to_i32(rect.y + rect.height), edge_y0, y1)
  let in_x0 = clamp_i32(
    ceil_f32_to_i32(rect.x + r - (0.5 : Float)),
    edge_x0,
    edge_x1,
  )
  let in_x1 = clamp_i32(
    floor_f32_to_i32(rect.x + rect.width - r + (0.5 : Float)),
    in_x0,
    edge_x1,
  )
  let in_y0 = clamp_i32(
    ceil_f32_to_i32(rect.y + r - (0.5 : Float)),
    edge_y0,
    edge_y1,
  )
  let in_y1 = clamp_i32(
    floor_f32_to_i32(rect.y + rect.height - r + (0.5 : Float)),
    in_y0,
    edge_y1,
  )
  for py in y0..<y1 {
    let fy = Float::from_int(py) + (0.5 : Float)
    let span_x0 = if py >= in_y0 && py < in_y1 {
      edge_x0
    } else if py >= edge_y0 && py < edge_y1 {
      in_x0
    } else {
      x1
    }
    let span_x1 = if py >= in_y0 && py < in_y1 {
      edge_x1
    } else if py >= edge_y0 && py < edge_y1 {
      in_x1
    } else {
      x1
    }
    // Left corner / AA pixels
    for px in x0..<span_x0 {
      let fx = Float::from_int(px) + (0.5 : Float)
      let d = rounded_box_sdf(fx, fy, cx, cy, half_w, half_h, r)
      if d < (0.5 : Float) {
        let cov = clamp_f32((0.5 : Float) - d, 0.0, 1.0)
        let a_u8 = (eff_alpha_255 * cov + (0.5 : Float)).to_int()
        self.blend_pixel_unchecked_u8(px, py, sr, sg, sb, a_u8)
      }
    }
    // Flat interior span (cov == 1.0, zero SDF/sqrt)
    if span_x0 < span_x1 {
      self.fill_span_alpha(py, span_x0, span_x1, sr, sg, sb, base_a)
    }
    // Right corner / AA pixels
    for px in span_x1..<x1 {
      let fx = Float::from_int(px) + (0.5 : Float)
      let d = rounded_box_sdf(fx, fy, cx, cy, half_w, half_h, r)
      if d < (0.5 : Float) {
        let cov = clamp_f32((0.5 : Float) - d, 0.0, 1.0)
        let a_u8 = (eff_alpha_255 * cov + (0.5 : Float)).to_int()
        self.blend_pixel_unchecked_u8(px, py, sr, sg, sb, a_u8)
      }
    }
  }
}

///|
fn Framebuffer::stroke_rounded_rect(
  self : Framebuffer,
  rect : Rect,
  radius : Float,
  stroke_w : Float,
  color : @ui_protocol.Color,
  opacity : Float,
  clip : Rect,
) -> Unit {
  if stroke_w <= (0.0 : Float) {
    return
  }
  let bounds = intersect_rect(rect, clip)
  if bounds.width <= (0.0 : Float) || bounds.height <= (0.0 : Float) {
    return
  }
  let eff_alpha = clamp_f32(
    opacity * (Float::from_int(color.a.to_int()) / (255.0 : Float)),
    0.0,
    1.0,
  )
  let eff_alpha_255 = eff_alpha * (255.0 : Float)
  if eff_alpha_255 < (0.5 : Float) {
    return
  }
  let x0 = clamp_i32(bounds.x.to_int(), 0, self.width)
  let y0 = clamp_i32(bounds.y.to_int(), 0, self.height)
  let x1 = clamp_i32(
    (bounds.x + bounds.width + (0.999 : Float)).to_int(),
    0,
    self.width,
  )
  let y1 = clamp_i32(
    (bounds.y + bounds.height + (0.999 : Float)).to_int(),
    0,
    self.height,
  )
  if x0 >= x1 || y0 >= y1 {
    return
  }
  let sr = color.r.to_int()
  let sg = color.g.to_int()
  let sb = color.b.to_int()
  let half_w = rect.width * (0.5 : Float)
  let half_h = rect.height * (0.5 : Float)
  let cx = rect.x + half_w
  let cy = rect.y + half_h
  let r = clamp_f32(radius, 0.0, min_f32(half_w, half_h))
  // Hollow interior where d < -stroke_w - 0.5 -> cov == 0 (skip completely!)
  let hole_margin = max_f32(r, stroke_w + (1.0 : Float))
  let hole_y0 = clamp_i32(
    ceil_f32_to_i32(rect.y + hole_margin - (0.5 : Float)),
    y0,
    y1,
  )
  let hole_y1 = clamp_i32(
    floor_f32_to_i32(rect.y + rect.height - hole_margin + (0.5 : Float)),
    hole_y0,
    y1,
  )
  let hole_x0 = clamp_i32(
    ceil_f32_to_i32(rect.x + stroke_w + (0.5 : Float)),
    x0,
    x1,
  )
  let hole_x1 = clamp_i32(
    floor_f32_to_i32(rect.x + rect.width - stroke_w - (0.5 : Float)),
    hole_x0,
    x1,
  )
  for py in y0..<y1 {
    let fy = Float::from_int(py) + (0.5 : Float)
    let skip_x0 = if py >= hole_y0 && py < hole_y1 { hole_x0 } else { x1 }
    let skip_x1 = if py >= hole_y0 && py < hole_y1 { hole_x1 } else { x1 }
    for px in x0..<skip_x0 {
      let fx = Float::from_int(px) + (0.5 : Float)
      let d = rounded_box_sdf(fx, fy, cx, cy, half_w, half_h, r)
      if d <= (0.5 : Float) && d >= -stroke_w - (0.5 : Float) {
        let outer = clamp_f32((0.5 : Float) - d, 0.0, 1.0)
        let inner = clamp_f32(d + stroke_w + (0.5 : Float), 0.0, 1.0)
        let a_u8 = (eff_alpha_255 * min_f32(outer, inner) + (0.5 : Float)).to_int()
        self.blend_pixel_unchecked_u8(px, py, sr, sg, sb, a_u8)
      }
    }
    for px in skip_x1..<x1 {
      let fx = Float::from_int(px) + (0.5 : Float)
      let d = rounded_box_sdf(fx, fy, cx, cy, half_w, half_h, r)
      if d <= (0.5 : Float) && d >= -stroke_w - (0.5 : Float) {
        let outer = clamp_f32((0.5 : Float) - d, 0.0, 1.0)
        let inner = clamp_f32(d + stroke_w + (0.5 : Float), 0.0, 1.0)
        let a_u8 = (eff_alpha_255 * min_f32(outer, inner) + (0.5 : Float)).to_int()
        self.blend_pixel_unchecked_u8(px, py, sr, sg, sb, a_u8)
      }
    }
  }
}

///|
/// Compact 5x7 monochrome bitmap glyph lookup (7 rows, 5 LSB bits per row, MSB on left).
fn glyph_5x7(ch : Char) -> FixedArray[Int32] {
  match ch {
    ' ' => [0, 0, 0, 0, 0, 0, 0]
    '!' => [4, 4, 4, 4, 4, 0, 4]
    '"' => [10, 10, 0, 0, 0, 0, 0]
    '#' => [10, 31, 10, 10, 31, 10, 0]
    '$' => [4, 15, 20, 14, 5, 30, 4]
    '%' => [25, 26, 4, 4, 11, 19, 0]
    '&' => [12, 18, 20, 8, 21, 18, 13]
    '\'' => [4, 4, 0, 0, 0, 0, 0]
    '(' => [2, 4, 8, 8, 8, 4, 2]
    ')' => [8, 4, 2, 2, 2, 4, 8]
    '*' => [0, 4, 21, 14, 21, 4, 0]
    '+' => [0, 4, 4, 31, 4, 4, 0]
    ',' => [0, 0, 0, 0, 4, 4, 8]
    '-' => [0, 0, 0, 31, 0, 0, 0]
    '.' => [0, 0, 0, 0, 0, 12, 12]
    '/' => [1, 2, 2, 4, 8, 8, 16]
    '0' => [14, 17, 19, 21, 25, 17, 14]
    '1' => [4, 12, 4, 4, 4, 4, 14]
    '2' => [14, 17, 1, 6, 8, 16, 31]
    '3' => [30, 1, 1, 14, 1, 1, 30]
    '4' => [2, 6, 10, 18, 31, 2, 2]
    '5' => [31, 16, 30, 1, 1, 17, 14]
    '6' => [6, 8, 16, 30, 17, 17, 14]
    '7' => [31, 1, 2, 4, 8, 8, 8]
    '8' => [14, 17, 17, 14, 17, 17, 14]
    '9' => [14, 17, 17, 15, 1, 2, 12]
    ':' => [0, 12, 12, 0, 12, 12, 0]
    ';' => [0, 4, 4, 0, 4, 4, 8]
    '<' => [2, 4, 8, 16, 8, 4, 2]
    '=' => [0, 0, 31, 0, 31, 0, 0]
    '>' => [8, 4, 2, 1, 2, 4, 8]
    '?' => [14, 17, 1, 6, 4, 0, 4]
    '@' => [14, 17, 23, 21, 23, 16, 14]
    'A' => [14, 17, 17, 31, 17, 17, 17]
    'B' => [30, 17, 17, 30, 17, 17, 30]
    'C' => [14, 17, 16, 16, 16, 17, 14]
    'D' => [30, 17, 17, 17, 17, 17, 30]
    'E' => [31, 16, 16, 30, 16, 16, 31]
    'F' => [31, 16, 16, 30, 16, 16, 16]
    'G' => [14, 17, 16, 23, 17, 17, 15]
    'H' => [17, 17, 17, 31, 17, 17, 17]
    'I' => [14, 4, 4, 4, 4, 4, 14]
    'J' => [7, 2, 2, 2, 18, 18, 12]
    'K' => [17, 18, 20, 24, 20, 18, 17]
    'L' => [16, 16, 16, 16, 16, 16, 31]
    'M' => [17, 27, 21, 21, 17, 17, 17]
    'N' => [17, 25, 21, 19, 17, 17, 17]
    'O' => [14, 17, 17, 17, 17, 17, 14]
    'P' => [30, 17, 17, 30, 16, 16, 16]
    'Q' => [14, 17, 17, 17, 21, 18, 13]
    'R' => [30, 17, 17, 30, 20, 18, 17]
    'S' => [15, 16, 16, 14, 1, 1, 30]
    'T' => [31, 4, 4, 4, 4, 4, 4]
    'U' => [17, 17, 17, 17, 17, 17, 14]
    'V' => [17, 17, 17, 17, 17, 10, 4]
    'W' => [17, 17, 17, 21, 21, 27, 17]
    'X' => [17, 17, 10, 4, 10, 17, 17]
    'Y' => [17, 17, 10, 4, 4, 4, 4]
    'Z' => [31, 1, 2, 4, 8, 16, 31]
    '[' => [14, 8, 8, 8, 8, 8, 14]
    '\\' => [16, 8, 8, 4, 2, 2, 1]
    ']' => [14, 2, 2, 2, 2, 2, 14]
    '^' => [4, 10, 17, 0, 0, 0, 0]
    '_' => [0, 0, 0, 0, 0, 0, 31]
    '`' => [8, 4, 0, 0, 0, 0, 0]
    'a' => [0, 0, 14, 1, 15, 17, 15]
    'b' => [16, 16, 30, 17, 17, 17, 30]
    'c' => [0, 0, 14, 17, 16, 17, 14]
    'd' => [1, 1, 15, 17, 17, 17, 15]
    'e' => [0, 0, 14, 17, 31, 16, 14]
    'f' => [6, 8, 28, 8, 8, 8, 8]
    'g' => [0, 0, 15, 17, 15, 1, 14]
    'h' => [16, 16, 30, 17, 17, 17, 17]
    'i' => [4, 0, 12, 4, 4, 4, 14]
    'j' => [2, 0, 6, 2, 2, 18, 12]
    'k' => [16, 16, 18, 20, 24, 20, 18]
    'l' => [12, 4, 4, 4, 4, 4, 14]
    'm' => [0, 0, 26, 21, 21, 21, 17]
    'n' => [0, 0, 30, 17, 17, 17, 17]
    'o' => [0, 0, 14, 17, 17, 17, 14]
    'p' => [0, 0, 30, 17, 30, 16, 16]
    'q' => [0, 0, 15, 17, 15, 1, 1]
    'r' => [0, 0, 22, 24, 16, 16, 16]
    's' => [0, 0, 15, 16, 14, 1, 30]
    't' => [8, 8, 28, 8, 8, 9, 6]
    'u' => [0, 0, 17, 17, 17, 19, 13]
    'v' => [0, 0, 17, 17, 17, 10, 4]
    'w' => [0, 0, 17, 17, 21, 21, 10]
    'x' => [0, 0, 17, 10, 4, 10, 17]
    'y' => [0, 0, 17, 17, 15, 1, 14]
    'z' => [0, 0, 31, 2, 4, 8, 31]
    '{' => [6, 8, 8, 24, 8, 8, 6]
    '|' => [4, 4, 4, 4, 4, 4, 4]
    '}' => [12, 2, 2, 3, 2, 2, 12]
    '~' => [0, 0, 10, 21, 0, 0, 0]
    _ => [31, 17, 17, 17, 17, 17, 31]
  }
}

///|
fn Framebuffer::draw_glyph_alpha_scaled(
  self : Framebuffer,
  gx0 : Float,
  gy0 : Float,
  dst_w : Float,
  dst_h : Float,
  gw : Int32,
  gh : Int32,
  alpha : Bytes,
  color : @ui_protocol.Color,
  opacity : Float,
  clip : Rect,
) -> Unit {
  if dst_w <= (0.0 : Float) ||
    dst_h <= (0.0 : Float) ||
    gw <= 0 ||
    gh <= 0 ||
    alpha.length() < gw * gh {
    return
  }
  let rect : Rect = { x: gx0, y: gy0, width: dst_w, height: dst_h, }
  let bounds = intersect_rect(rect, clip)
  if bounds.width <= (0.0 : Float) || bounds.height <= (0.0 : Float) {
    return
  }
  let x0 = clamp_i32(bounds.x.to_int(), 0, self.width)
  let y0 = clamp_i32(bounds.y.to_int(), 0, self.height)
  let x1 = clamp_i32(
    (bounds.x + bounds.width + (0.999 : Float)).to_int(),
    0,
    self.width,
  )
  let y1 = clamp_i32(
    (bounds.y + bounds.height + (0.999 : Float)).to_int(),
    0,
    self.height,
  )
  let gw_f = Float::from_int(gw)
  let gh_f = Float::from_int(gh)
  let inv255 : Float = (1.0 : Float) / (255.0 : Float)
  let sample_a = fn(tx : Int32, ty : Int32) -> Float {
    if tx < 0 || tx >= gw || ty < 0 || ty >= gh {
      (0.0 : Float)
    } else {
      Float::from_int(alpha[ty * gw + tx].to_int()) * inv255
    }
  }
  for py in y0..<y1 {
    let fy = Float::from_int(py) + (0.5 : Float)
    let v = (fy - gy0) / dst_h
    let sy = v * gh_f - (0.5 : Float)
    let ty0 = sy.to_double().floor().to_int()
    let fy_w = sy - Float::from_int(ty0)
    let ty1 = ty0 + 1
    for px in x0..<x1 {
      let fx = Float::from_int(px) + (0.5 : Float)
      let u = (fx - gx0) / dst_w
      let sx = u * gw_f - (0.5 : Float)
      let tx0 = sx.to_double().floor().to_int()
      let fx_w = sx - Float::from_int(tx0)
      let tx1 = tx0 + 1
      let a00 = sample_a(tx0, ty0)
      let a10 = sample_a(tx1, ty0)
      let a01 = sample_a(tx0, ty1)
      let a11 = sample_a(tx1, ty1)
      let cov = a00 * ((1.0 : Float) - fx_w) * ((1.0 : Float) - fy_w) +
        a10 * fx_w * ((1.0 : Float) - fy_w) +
        a01 * ((1.0 : Float) - fx_w) * fy_w +
        a11 * fx_w * fy_w
      if cov > (0.002 : Float) {
        self.blend_pixel(px, py, color, opacity * cov)
      }
    }
  }
}

///|
/// Compute the integer pixel scale for the built-in 5x7 fallback bitmap font so that
/// every glyph (`5 * scale` px wide + `scale` px inter-character gap) fits cleanly
/// inside the deterministic ASCII advance (`phys_size * 0.6`) without horizontal overlap.
fn fallback_5x7_scale(phys_size : Float) -> Int32 {
  clamp_i32((phys_size / (10.0 : Float)).to_int(), 1, 16)
}

///|
fn Framebuffer::draw_text(
  self : Framebuffer,
  x : Float,
  y : Float,
  content : String,
  style : @ui_protocol.TextStyle,
  opacity : Float,
  scale_x : Float,
  scale_y : Float,
  max_width : Float?,
  clip : Rect,
  dpi_scale : Float,
) -> Unit {
  let effective_size = if style.font_size < (6.0 : Float) {
    (6.0 : Float)
  } else {
    style.font_size
  }
  let phys_size = effective_size * dpi_scale
  let line_h = phys_size * (1.25 : Float)
  let scale = fallback_5x7_scale(phys_size)
  let shaped = shape_text(
    content,
    effective_size,
    weight=style.weight,
    monospace=style.monospace,
  )
  let laid = break_shaped_lines(shaped, max_width, style.align)
  let has_native_raster = native_glyph_rasterizer.val is Some(_)
  let base_y_pad = (line_h - Float::from_int(scale * 7)) * (0.5 : Float)
  let is_scaled = scale_x != (1.0 : Float) || scale_y != (1.0 : Float)
  for line in laid.lines {
    let mut rel_x : Float = 0.0
    let mut cursor_x = x + line.x_offset * dpi_scale
    let line_y = y + line.y_offset * dpi_scale * scale_y
    let cursor_y = line_y + base_y_pad * scale_y
    for cluster in line.clusters {
      if has_native_raster {
        if lookup_or_rasterize_glyph(
            cluster.text,
            phys_size,
            style.weight,
            monospace=style.monospace,
          )
          is Some(glyph) {
          let gw = glyph.width
          let gh = glyph.height
          let alpha = glyph.alpha
          if glyph.is_color() {
            let gx0 = if is_scaled {
              (x +
              (line.x_offset + rel_x) * dpi_scale * scale_x +
              Float::from_int(glyph.bearing_x) * scale_x).to_int()
            } else {
              (cursor_x + (0.5 : Float)).to_int() + glyph.bearing_x
            }
            let gy0 = if is_scaled {
              (line_y + Float::from_int(glyph.bearing_y) * scale_y).to_int()
            } else {
              (line_y + (0.5 : Float)).to_int() + glyph.bearing_y
            }
            for row in 0..<gh {
              let py = gy0 + row
              if py < 0 || py >= self.height {
                continue
              }
              let fy = Float::from_int(py)
              if fy < clip.y || fy > clip.y + clip.height {
                continue
              }
              let row_off = row * gw * 4
              for col in 0..<gw {
                let po = row_off + col * 4
                let ca = alpha[po + 3].to_int()
                if ca == 0 {
                  continue
                }
                let px = gx0 + col
                if px < 0 || px >= self.width {
                  continue
                }
                let fx = Float::from_int(px)
                if fx >= clip.x && fx <= clip.x + clip.width {
                  let c : @ui_protocol.Color = {
                    r: alpha[po + 0],
                    g: alpha[po + 1],
                    b: alpha[po + 2],
                    a: alpha[po + 3],
                  }
                  self.blend_pixel(px, py, c, opacity)
                }
              }
            }
          } else if gw > 0 && gh > 0 && alpha.length() >= gw * gh {
            if is_scaled {
              let gx0 = x +
                (line.x_offset + rel_x) * dpi_scale * scale_x +
                Float::from_int(glyph.bearing_x) * scale_x
              let gy0 = line_y + Float::from_int(glyph.bearing_y) * scale_y
              self.draw_glyph_alpha_scaled(
                gx0,
                gy0,
                Float::from_int(gw) * scale_x,
                Float::from_int(gh) * scale_y,
                gw,
                gh,
                alpha,
                style.color,
                opacity,
                clip,
              )
            } else {
              let gx0 = (cursor_x + (0.5 : Float)).to_int() + glyph.bearing_x
              let gy0 = (line_y + (0.5 : Float)).to_int() + glyph.bearing_y
              for row in 0..<gh {
                let py = gy0 + row
                if py < 0 || py >= self.height {
                  continue
                }
                let fy = Float::from_int(py)
                if fy < clip.y || fy > clip.y + clip.height {
                  continue
                }
                let row_off = row * gw
                for col in 0..<gw {
                  let cov_u8 = alpha[row_off + col].to_int()
                  if cov_u8 == 0 {
                    continue
                  }
                  let px = gx0 + col
                  if px < 0 || px >= self.width {
                    continue
                  }
                  let fx = Float::from_int(px)
                  if fx >= clip.x && fx <= clip.x + clip.width {
                    let cov = Float::from_int(cov_u8) / (255.0 : Float)
                    self.blend_pixel(px, py, style.color, opacity * cov)
                  }
                }
              }
            }
          }
          rel_x = rel_x + cluster.advance
          cursor_x = cursor_x + cluster.advance * dpi_scale
          continue
        }
      }
      let mut first_ch : Char = ' '
      for ch in cluster.text {
        first_ch = ch
        break
      }
      if is_scaled {
        if first_ch != ' ' {
          let g = rasterize_fallback_5x7_glyph(
            first_ch,
            scale,
            base_y_pad.to_int(),
          )
          let gx0 = x + (line.x_offset + rel_x) * dpi_scale * scale_x
          let gy0 = line_y + Float::from_int(g.bearing_y) * scale_y
          self.draw_glyph_alpha_scaled(
            gx0,
            gy0,
            Float::from_int(g.width) * scale_x,
            Float::from_int(g.height) * scale_y,
            g.width,
            g.height,
            g.alpha,
            style.color,
            opacity,
            clip,
          )
        }
      } else {
        let rows = glyph_5x7(first_ch)
        let gx0 = cursor_x.to_int()
        let gy0 = cursor_y.to_int()
        for row in 0..<7 {
          let bits = rows[row]
          if bits == 0 {
            continue
          }
          for col in 0..<5 {
            if ((bits >> (4 - col)) & 1) != 0 {
              for sy in 0..<scale {
                for sx in 0..<scale {
                  let px = gx0 + col * scale + sx
                  let py = gy0 + row * scale + sy
                  let fx = Float::from_int(px)
                  let fy = Float::from_int(py)
                  if clip.contains(fx, fy) {
                    self.blend_pixel(px, py, style.color, opacity)
                  }
                }
              }
            }
          }
        }
      }
      rel_x = rel_x + cluster.advance
      cursor_x = cursor_x + cluster.advance * dpi_scale
    }
  }
}

///|
priv struct DeferredOverlay {
  slot : Int32
  z_index : Int32
  order : Int32
  ox : Float
  oy : Float
  opacity : Float
  sx : Float
  sy : Float
  px : Float
  py : Float
  clip_rect : Rect?
}

///|
fn sort_deferred_overlays(items : Array[DeferredOverlay]) -> Unit {
  let n = items.length()
  for i in 1..<n {
    let key = items[i]
    let mut j = i - 1
    while j >= 0 &&
          (
            items[j].z_index > key.z_index ||
            (items[j].z_index == key.z_index && items[j].order > key.order)
          ) {
      items[j + 1] = items[j]
      j = j - 1
    }
    items[j + 1] = key
  }
}

///|
fn apply_parent_scale_rect(
  rect : Rect,
  sx : Float,
  sy : Float,
  px : Float,
  py : Float,
) -> Rect {
  if sx == (1.0 : Float) && sy == (1.0 : Float) {
    rect
  } else {
    {
      x: px + (rect.x - px) * sx,
      y: py + (rect.y - py) * sy,
      width: rect.width * sx,
      height: rect.height * sy,
    }
  }
}

///|
fn NodeArena::slot_has_out_of_flow_descendant(
  self : NodeArena,
  slot : Int32,
) -> Bool {
  let mut c = self.first_child[slot]
  while c != -1 {
    if self.alive[c] {
      let pos = self.layout_style[c].position
      if pos == Some(@ui_protocol.PositionMode::Fixed) ||
        pos == Some(@ui_protocol.PositionMode::Absolute) {
        return true
      }
      if self.slot_has_out_of_flow_descendant(c) {
        return true
      }
    }
    c = self.next_sibling[c]
  }
  false
}

///|
fn NodeArena::slot_visual_rect_and_clip(
  self : NodeArena,
  slot : Int32,
) -> (Rect, Rect?, Float, Float, Float) {
  let chain : Array[Int32] = []
  let mut cur = slot
  let mut depth = 0
  while cur >= 0 && cur < self.alive.length() && self.alive[cur] && depth < 256 {
    chain.push(cur)
    if self.layout_style[cur].position == Some(@ui_protocol.PositionMode::Fixed) {
      break
    }
    cur = self.parent[cur]
    depth = depth + 1
  }
  let mut ox : Float = 0.0
  let mut oy : Float = 0.0
  let mut psx : Float = 1.0
  let mut psy : Float = 1.0
  let mut px : Float = 0.0
  let mut py : Float = 0.0
  let mut clip_rect : Rect? = None
  let mut total_rot : Float = 0.0
  let mut rot_cx : Float = 0.0
  let mut rot_cy : Float = 0.0
  let mut draw_rect = Rect::zero()
  let mut idx = chain.length() - 1
  while idx >= 0 {
    let s = chain[idx]
    if self.node_kind[s] != @ui_protocol.NodeKind::Group {
      let lstyle = self.layout_style[s]
      let vstyle = self.visual_style[s]
      let is_fixed = lstyle.position == Some(@ui_protocol.PositionMode::Fixed)
      let base_ox = if is_fixed { (0.0 : Float) } else { ox }
      let base_oy = if is_fixed { (0.0 : Float) } else { oy }
      let cur_psx = if is_fixed { (1.0 : Float) } else { psx }
      let cur_psy = if is_fixed { (1.0 : Float) } else { psy }
      let cur_px = if is_fixed { (0.0 : Float) } else { px }
      let cur_py = if is_fixed { (0.0 : Float) } else { py }
      if is_fixed {
        clip_rect = None
        total_rot = 0.0
      }
      let rect = self.layout_rect[s]
      let tr = self.transform[s]
      let raw_rect : Rect = {
        x: rect.x + base_ox + tr.tx,
        y: rect.y + base_oy + tr.ty,
        width: rect.width,
        height: rect.height,
      }
      let parent_scaled = apply_parent_scale_rect(
        raw_rect, cur_psx, cur_psy, cur_px, cur_py,
      )
      let local_sx = if tr.sx < (0.001 : Float) {
        (0.001 : Float)
      } else {
        tr.sx
      }
      let local_sy = if tr.sy < (0.001 : Float) {
        (0.001 : Float)
      } else {
        tr.sy
      }
      let has_local_scale = local_sx != (1.0 : Float) ||
        local_sy != (1.0 : Float)
      let self_cx = parent_scaled.x + parent_scaled.width * (0.5 : Float)
      let self_cy = parent_scaled.y + parent_scaled.height * (0.5 : Float)
      draw_rect = if has_local_scale {
        let sw = parent_scaled.width * local_sx
        let sh = parent_scaled.height * local_sy
        {
          x: self_cx - sw * (0.5 : Float),
          y: self_cy - sh * (0.5 : Float),
          width: sw,
          height: sh,
        }
      } else {
        parent_scaled
      }
      if tr.rotation > (0.0001 : Float) || tr.rotation < (-0.0001 : Float) {
        total_rot = total_rot + tr.rotation
        rot_cx = self_cx
        rot_cy = self_cy
      }
      if idx > 0 {
        let do_clip = self.node_kind[s] == @ui_protocol.NodeKind::Scroll ||
          vstyle.clip_overflow == Some(true)
        if do_clip {
          clip_rect = match clip_rect {
            Some(prev_cr) => Some(intersect_rect(prev_cr, draw_rect))
            None => Some(draw_rect)
          }
        }
        ox = base_ox + tr.tx - Float::from_double(self.scroll_x[s])
        oy = base_oy + tr.ty - Float::from_double(self.scroll_y[s])
        psx = cur_psx * local_sx
        psy = cur_psy * local_sy
        px = if has_local_scale { self_cx } else { cur_px }
        py = if has_local_scale { self_cy } else { cur_py }
      }
    }
    idx = idx - 1
  }
  (draw_rect, clip_rect, rot_cx, rot_cy, total_rot)
}

///|
fn NodeArena::emit_display_slot(
  self : NodeArena,
  slot : Int32,
  ox : Float,
  oy : Float,
  parent_opacity : Float,
  parent_sx : Float,
  parent_sy : Float,
  pivot_x : Float,
  pivot_y : Float,
  defer_z : Bool,
  active_clip : Rect?,
  ops : Array[DisplayOp],
  overlays : Array[DeferredOverlay],
) -> Unit {
  if slot < 0 || !self.alive[slot] {
    return
  }
  if self.layout_style[slot].display == Some(@ui_protocol.DisplayMode::None) {
    return
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Group {
    let mut child = self.first_child[slot]
    while child != -1 {
      self.emit_display_slot(
        child, ox, oy, parent_opacity, parent_sx, parent_sy, pivot_x, pivot_y, defer_z,
        active_clip, ops, overlays,
      )
      child = self.next_sibling[child]
    }
    return
  }
  let lstyle = self.layout_style[slot]
  let is_fixed = lstyle.position == Some(@ui_protocol.PositionMode::Fixed)
  let base_ox = if is_fixed { (0.0 : Float) } else { ox }
  let base_oy = if is_fixed { (0.0 : Float) } else { oy }
  let cur_psx = if is_fixed { (1.0 : Float) } else { parent_sx }
  let cur_psy = if is_fixed { (1.0 : Float) } else { parent_sy }
  let cur_px = if is_fixed { (0.0 : Float) } else { pivot_x }
  let cur_py = if is_fixed { (0.0 : Float) } else { pivot_y }
  let cur_clip : Rect? = if is_fixed { None } else { active_clip }
  if defer_z {
    if lstyle.z_index is Some(z) && z > 0 {
      let overlay_clip : Rect? = if is_out_of_flow_position(lstyle) {
        None
      } else {
        cur_clip
      }
      overlays.push({
        slot,
        z_index: z,
        order: overlays.length(),
        ox: base_ox,
        oy: base_oy,
        opacity: parent_opacity,
        sx: cur_psx,
        sy: cur_psy,
        px: cur_px,
        py: cur_py,
        clip_rect: overlay_clip,
      })
      return
    }
  }
  let visual = self.visual_style[slot]
  let local_opacity = match visual.opacity {
    Some(o) => clamp_f32(o, 0.0, 1.0)
    None => (1.0 : Float)
  }
  let opacity = parent_opacity * local_opacity
  if opacity <= (0.002 : Float) {
    return
  }
  let rect = self.layout_rect[slot]
  let tr = self.transform[slot]
  let raw_rect : Rect = {
    x: rect.x + base_ox + tr.tx,
    y: rect.y + base_oy + tr.ty,
    width: rect.width,
    height: rect.height,
  }
  let parent_scaled = apply_parent_scale_rect(
    raw_rect, cur_psx, cur_psy, cur_px, cur_py,
  )
  let local_sx = if tr.sx < (0.001 : Float) { (0.001 : Float) } else { tr.sx }
  let local_sy = if tr.sy < (0.001 : Float) { (0.001 : Float) } else { tr.sy }
  let has_local_scale = local_sx != (1.0 : Float) || local_sy != (1.0 : Float)
  let self_cx = parent_scaled.x + parent_scaled.width * (0.5 : Float)
  let self_cy = parent_scaled.y + parent_scaled.height * (0.5 : Float)
  let draw_rect : Rect = if has_local_scale {
    let sw = parent_scaled.width * local_sx
    let sh = parent_scaled.height * local_sy
    {
      x: self_cx - sw * (0.5 : Float),
      y: self_cy - sh * (0.5 : Float),
      width: sw,
      height: sh,
    }
  } else {
    parent_scaled
  }
  let eff_sx = cur_psx * local_sx
  let eff_sy = cur_psy * local_sy
  let eff_scale_min = min_f32(eff_sx, eff_sy)
  let next_px = if has_local_scale { self_cx } else { cur_px }
  let next_py = if has_local_scale { self_cy } else { cur_py }
  let radius = match visual.radius {
    Some(r) => r * eff_scale_min
    None => (0.0 : Float)
  }
  let has_additive = visual.blend_mode == Some(@ui_protocol.BlendMode::Additive)
  if has_additive {
    ops.push(DisplayOp::PushBlendMode(mode=@ui_protocol.BlendMode::Additive))
  }
  let rot_val = tr.rotation
  let has_rot = rot_val > (0.0001 : Float) || rot_val < (-0.0001 : Float)
  if has_rot {
    ops.push(DisplayOp::PushRotation(cx=self_cx, cy=self_cy, angle=rot_val))
  }
  let has_crt = match visual.effect {
    Some(@ui_protocol.VisualEffect::CrtGlass(..)) => true
    _ => false
  }
  if has_crt && visual.effect is Some(crt_eff) {
    ops.push(
      DisplayOp::BeginContentCapture(
        rect=draw_rect,
        radius~,
        effect=crt_eff,
        opacity~,
      ),
    )
  }
  if visual.effect is Some(eff) {
    match eff {
      OuterGlow(color~, radius=gr, strength~) =>
        ops.push(
          DisplayOp::OuterGlow(
            rect=draw_rect,
            radius~,
            glow_radius=max_f32((0.0 : Float), gr * eff_scale_min),
            strength~,
            color~,
            opacity~,
          ),
        )
      BackdropBlur(..) | FrostGlass(..) | JellyGlass(..) =>
        ops.push(
          DisplayOp::BackdropEffect(
            rect=draw_rect,
            radius~,
            effect=eff,
            opacity~,
          ),
        )
      _ => ()
    }
  }
  if visual.shadow is Some(sh) && sh.color.a > b'\x00' {
    let sh_spread = sh.spread * eff_scale_min
    let sw = max_f32((0.0 : Float), draw_rect.width + sh_spread * (2.0 : Float))
    let sh_h = max_f32(
      (0.0 : Float),
      draw_rect.height + sh_spread * (2.0 : Float),
    )
    if sw > (0.0 : Float) && sh_h > (0.0 : Float) {
      let sh_rect : Rect = {
        x: draw_rect.x + sh.offset_x * eff_sx - sh_spread,
        y: draw_rect.y + sh.offset_y * eff_sy - sh_spread,
        width: sw,
        height: sh_h,
      }
      let sh_radius = max_f32((0.0 : Float), radius + sh_spread)
      ops.push(
        DisplayOp::BoxShadow(
          rect=sh_rect,
          radius=sh_radius,
          blur=max_f32((0.0 : Float), sh.blur * eff_scale_min),
          color=sh.color,
          opacity~,
        ),
      )
    }
  }
  if visual.bg_gradient is Some(grad) {
    ops.push(
      DisplayOp::FillGradientRect(
        rect=draw_rect,
        radius~,
        gradient=grad,
        opacity~,
      ),
    )
  } else if visual.bg_color is Some(bg) {
    ops.push(
      DisplayOp::FillRoundedRect(rect=draw_rect, radius~, color=bg, opacity~),
    )
  }
  if visual.shimmer == Some(true) &&
    draw_rect.width > (1.0 : Float) &&
    draw_rect.height > (1.0 : Float) {
    let cycle = 1600.0
    let elapsed = self.ambient_anim_elapsed_ms
    let phase = Float::from_double(
      (elapsed - (elapsed / cycle).floor() * cycle) / cycle,
    )
    let band_w = max_f32(draw_rect.width * (0.48 : Float), (48.0 : Float))
    let band_half = band_w * (0.5 : Float)
    let band_x = draw_rect.x - band_w + (draw_rect.width + band_w) * phase
    let is_light_bg = match visual.bg_color {
      Some(bg) => {
        let luma = bg.r.to_int() * 299 +
          bg.g.to_int() * 587 +
          bg.b.to_int() * 114
        luma >= 140000
      }
      None => false
    }
    let peak_color = if is_light_bg {
      @ui_protocol.Color::rgba(255, 255, 255, 0.55)
    } else {
      @ui_protocol.Color::rgba(255, 255, 255, 0.12)
    }
    let edge_color = @ui_protocol.Color::rgba(255, 255, 255, 0.0)
    if radius > (0.01 : Float) {
      ops.push(DisplayOp::PushRoundedClip(rect=draw_rect, radius~))
    } else {
      ops.push(DisplayOp::PushClip(rect=draw_rect))
    }
    ops.push(
      DisplayOp::FillGradientRect(
        rect={
          x: band_x,
          y: draw_rect.y,
          width: band_half,
          height: draw_rect.height,
        },
        radius=0.0,
        gradient=@ui_protocol.Gradient::linear(
          edge_color,
          peak_color,
          angle_deg=0.0,
        ),
        opacity~,
      ),
    )
    ops.push(
      DisplayOp::FillGradientRect(
        rect={
          x: band_x + band_half,
          y: draw_rect.y,
          width: band_half,
          height: draw_rect.height,
        },
        radius=0.0,
        gradient=@ui_protocol.Gradient::linear(
          peak_color,
          edge_color,
          angle_deg=0.0,
        ),
        opacity~,
      ),
    )
    ops.push(DisplayOp::PopClip)
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Image ||
    self.node_kind[slot] == @ui_protocol.NodeKind::Custom {
    let raw_nid = self.slot_to_id[slot]
    if self.node_kind[slot] == @ui_protocol.NodeKind::Custom &&
      is_gpu_custom_effects_active() &&
      get_gpu_effect_node(@ui_protocol.NodeId::new(raw_nid)) is Some(eff) {
      let eff_rad = if radius > (0.0 : Float) {
        radius
      } else {
        eff.radius * eff_scale_min
      }
      ops.push(
        DisplayOp::DrawCustomEffect(
          node_id=eff.node_id,
          effect_id=eff.effect_id,
          x=draw_rect.x,
          y=draw_rect.y,
          width=draw_rect.width,
          height=draw_rect.height,
          radius=eff_rad,
          bleed=eff.bleed_px * eff_scale_min,
          opacity~,
          needs_backdrop=eff.needs_backdrop || eff.needs_raw_backdrop,
          needs_history=eff.needs_history,
        ),
      )
    } else if self.external_textures.get(slot) is Some(ext) &&
      ext.handle != 0UL &&
      ext.width > 0 &&
      ext.height > 0 {
      ops.push(
        DisplayOp::DrawExternalTexture(
          rect=draw_rect,
          radius~,
          handle=ext.handle,
          generation=ext.generation,
          width=ext.width,
          height=ext.height,
          opacity=opacity * ext.opacity,
        ),
      )
    } else if self.streaming_surfaces.get(slot) is Some(surf) {
      match get_streaming_surface(surf.surface_id) {
        Some(frame) if frame.width > 0 &&
          frame.height > 0 &&
          frame.rgba.length() >= frame.width * frame.height * 4 =>
          ops.push(
            DisplayOp::DrawStreamingSurface(
              rect=draw_rect,
              radius~,
              surface_id=surf.surface_id,
              revision=frame.revision,
              img_width=frame.width,
              img_height=frame.height,
              filter=surf.filter,
              rgba=frame.rgba,
              opacity~,
            ),
          )
        _ => ()
      }
    } else if self.image_data.get(slot) is Some(img) &&
      img.width > 0 &&
      img.height > 0 &&
      img.rgba.length() >= img.width * img.height * 4 {
      ops.push(
        DisplayOp::DrawImageRgba(
          rect=draw_rect,
          radius~,
          image_id=img.image_id,
          revision=img.revision,
          img_width=img.width,
          img_height=img.height,
          rgba=img.rgba,
          opacity~,
        ),
      )
    }
  }
  if visual.inset_shadow is Some(ish) && ish.color.a > b'\x00' {
    ops.push(
      DisplayOp::InsetShadow(
        rect=draw_rect,
        radius~,
        blur=max_f32((0.0 : Float), ish.blur * eff_scale_min),
        offset_x=ish.offset_x * eff_sx,
        offset_y=ish.offset_y * eff_sy,
        spread=ish.spread * eff_scale_min,
        color=ish.color,
        opacity~,
      ),
    )
  }
  let is_scroll = self.node_kind[slot] == @ui_protocol.NodeKind::Scroll
  let do_clip = is_scroll || visual.clip_overflow == Some(true)
  let border_stroke_w : Float = match
    (visual.border_width, visual.border_gradient, visual.border_color) {
    (Some(bw), Some(_), _) if bw > (0.0 : Float) => bw * eff_scale_min
    (Some(bw), None, Some(_)) if bw > (0.0 : Float) => bw * eff_scale_min
    _ => (0.0 : Float)
  }
  let defer_border_after_clip = do_clip && border_stroke_w > (0.0 : Float)
  if !defer_border_after_clip {
    match (visual.border_width, visual.border_gradient, visual.border_color) {
      (Some(bw), Some(bg_grad), _) =>
        if bw > (0.0 : Float) {
          ops.push(
            DisplayOp::StrokeGradientRect(
              rect=draw_rect,
              radius~,
              width=bw * eff_scale_min,
              gradient=bg_grad,
              opacity~,
            ),
          )
        }
      (Some(bw), None, Some(bc)) =>
        if bw > (0.0 : Float) {
          ops.push(
            DisplayOp::StrokeRoundedRect(
              rect=draw_rect,
              radius~,
              width=bw * eff_scale_min,
              color=bc,
              opacity~,
            ),
          )
        }
      _ => ()
    }
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Text {
    let is_editable = (self.node_flags[slot] & NODE_FLAG_EDITABLE_TEXT) != 0U
    let is_read_only = (
        self.slot_a11y_state_bits(slot) & @ui_protocol.A11Y_STATE_READ_ONLY
      ) !=
      0U ||
      (
        self.focused_slot >= 0 &&
        self.focused_slot < self.alive.length() &&
        self.alive[self.focused_slot] &&
        (
          self.slot_a11y_state_bits(self.focused_slot) &
          @ui_protocol.A11Y_STATE_READ_ONLY
        ) !=
        0U
      )
    let focused = is_editable &&
      !is_read_only &&
      self.is_slot_focus_active(slot)
    let raw_s = self.selection_start[slot]
    let raw_e = self.selection_end[slot]
    let active_ime : (ImeComposition, Int32)? = match self.ime_composition {
      Some(comp) =>
        if comp.preedit.length() > 0 {
          match self.slot_of(comp.node_id) {
            Some(owner_slot) =>
              if self.find_ime_text_slot(owner_slot) == slot {
                Some((comp, owner_slot))
              } else {
                None
              }
            None => None
          }
        } else {
          None
        }
      None => None
    }
    let has_sel = is_editable && raw_s != raw_e && active_ime is None
    let wrap_w : Float? = if rect.width > (0.0 : Float) {
      Some(rect.width)
    } else {
      None
    }
    let text_ov = visual.text_overflow
    let is_ellipsis = text_ov == Some(@ui_protocol.TextOverflow::Ellipsis)
    let is_clip = text_ov == Some(@ui_protocol.TextOverflow::Clip)
    let mut render_text_style = self.text_style[slot]
    let mut ime_preedit_lo : Int32 = -1
    let mut ime_preedit_hi : Int32 = -1
    let mut ime_caret_idx : Int32 = self.caret_pos[slot]
    let display_content = match active_ime {
      Some((comp, owner_slot)) => {
        let (merged, pre_lo, pre_hi, caret_idx, is_ph) = self.splice_ime_preedit(
          owner_slot,
          slot,
          comp.preedit,
          comp.cursor_end,
        )
        ime_preedit_lo = pre_lo
        ime_preedit_hi = pre_hi
        ime_caret_idx = caret_idx
        if is_ph {
          let pc = render_text_style.color
          let lum = pc.r.to_int() * 299 +
            pc.g.to_int() * 587 +
            pc.b.to_int() * 114
          let crisp_col = if lum >= 110000 {
            @ui_protocol.Color::rgba(241, 245, 249, 0.92)
          } else {
            @ui_protocol.Color::rgba(31, 41, 55, 0.92)
          }
          render_text_style = { ..render_text_style, color: crisp_col, }
        }
        merged
      }
      None =>
        if is_ellipsis && rect.width > (0.0 : Float) {
          self.text_cache.get_or_truncate_ellipsis(
            self.text_content[slot],
            render_text_style,
            rect.width,
          )
        } else {
          self.text_content[slot]
        }
    }
    let text_max_w : Float? = if is_ellipsis || is_clip { None } else { wrap_w }
    let clip_text = (is_ellipsis || is_clip) &&
      draw_rect.width > (0.0 : Float) &&
      draw_rect.height > (0.0 : Float)
    let laid_opt : LaidOutText? = if has_sel || focused || active_ime is Some(_) {
      Some(
        self.text_cache.get_or_layout(
          display_content, render_text_style, text_max_w,
        ),
      )
    } else {
      None
    }
    if clip_text {
      ops.push(DisplayOp::PushClip(rect=draw_rect))
    }
    if has_sel && laid_opt is Some(laid) {
      let sel_lo = if raw_s < raw_e { raw_s } else { raw_e }
      let sel_hi = if raw_s > raw_e { raw_s } else { raw_e }
      let sel_color = @ui_protocol.Color::rgba(79, 70, 229, 0.28)
      for line in laid.lines {
        if sel_hi <= line.logical_start || sel_lo > line.logical_end {
          continue
        }
        let line_lo = if sel_lo > line.logical_start {
          sel_lo
        } else {
          line.logical_start
        }
        let line_hi = if sel_hi < line.logical_end {
          sel_hi
        } else {
          line.logical_end
        }
        let mut x0 = line.x_offset
        let mut x1 = line.x_offset
        let mut cursor_x = line.x_offset
        let mut found_x0 = line_lo <= line.logical_start
        let mut found_x1 = false
        for cl in line.clusters {
          if !found_x0 && cl.char_start >= line_lo {
            x0 = cursor_x
            found_x0 = true
          }
          let next_x = cursor_x + cl.advance
          if cl.char_end <= line_hi {
            x1 = next_x
            found_x1 = true
          } else if cl.char_start < line_hi {
            x1 = next_x
            found_x1 = true
          }
          cursor_x = next_x
        }
        if !found_x0 {
          x0 = cursor_x
        }
        if !found_x1 {
          x1 = if sel_hi > line.logical_end {
            cursor_x + (6.0 : Float)
          } else {
            x0
          }
        }
        let seg_w = x1 - x0
        if seg_w > (0.0 : Float) {
          ops.push(
            DisplayOp::FillRoundedRect(
              rect={
                x: draw_rect.x + x0 * eff_sx,
                y: draw_rect.y + line.y_offset * eff_sy,
                width: seg_w * eff_sx,
                height: line.height * eff_sy,
              },
              radius=(2.0 : Float) * eff_scale_min,
              color=sel_color,
              opacity~,
            ),
          )
        }
      }
    }
    ops.push(
      DisplayOp::DrawText(
        x=draw_rect.x,
        y=draw_rect.y,
        content=display_content,
        style=render_text_style,
        opacity~,
        scale_x=eff_sx,
        scale_y=eff_sy,
        max_width=text_max_w,
      ),
    )
    if active_ime is Some(_) &&
      ime_preedit_hi > ime_preedit_lo &&
      laid_opt is Some(laid) {
      let uc = render_text_style.color
      let underline_col : @ui_protocol.Color = {
        r: uc.r,
        g: uc.g,
        b: uc.b,
        a: b'\x8C',
      }
      for line in laid.lines {
        if ime_preedit_hi <= line.logical_start ||
          ime_preedit_lo > line.logical_end {
          continue
        }
        let line_lo = if ime_preedit_lo > line.logical_start {
          ime_preedit_lo
        } else {
          line.logical_start
        }
        let line_hi = if ime_preedit_hi < line.logical_end {
          ime_preedit_hi
        } else {
          line.logical_end
        }
        let mut x0 = line.x_offset
        let mut x1 = line.x_offset
        let mut cursor_x = line.x_offset
        let mut found_x0 = line_lo <= line.logical_start
        let mut found_x1 = false
        for cl in line.clusters {
          if !found_x0 && cl.char_start >= line_lo {
            x0 = cursor_x
            found_x0 = true
          }
          let next_x = cursor_x + cl.advance
          if cl.char_end <= line_hi {
            x1 = next_x
            found_x1 = true
          } else if cl.char_start < line_hi {
            x1 = next_x
            found_x1 = true
          }
          cursor_x = next_x
        }
        if !found_x0 {
          x0 = cursor_x
        }
        if !found_x1 {
          x1 = cursor_x
        }
        let seg_w = x1 - x0
        if seg_w > (0.0 : Float) {
          ops.push(
            DisplayOp::FillRoundedRect(
              rect={
                x: draw_rect.x + x0 * eff_sx,
                y: draw_rect.y +
                (line.y_offset + line.height - (1.5 : Float)) * eff_sy,
                width: seg_w * eff_sx,
                height: max_f32((1.0 : Float), (1.0 : Float) * eff_sy),
              },
              radius=0.0,
              color=underline_col,
              opacity~,
            ),
          )
        }
      }
    }
    if clip_text {
      ops.push(DisplayOp::PopClip)
    }
    if focused &&
      (self.is_caret_blink_visible() || active_ime is Some(_)) &&
      laid_opt is Some(laid) {
      let c_rect = laid.caret_rect(ime_caret_idx)
      let caret_rel_x = c_rect.x * eff_sx
      if !clip_text ||
        (
          caret_rel_x >= (-1.0 : Float) &&
          caret_rel_x <= draw_rect.width + (1.5 : Float) * eff_sx
        ) {
        let tc = render_text_style.color
        let caret_color : @ui_protocol.Color = {
          r: tc.r,
          g: tc.g,
          b: tc.b,
          a: b'\xFF',
        }
        ops.push(
          DisplayOp::FillRoundedRect(
            rect={
              x: draw_rect.x + caret_rel_x,
              y: draw_rect.y + c_rect.y * eff_sy,
              width: (1.0 : Float) * eff_sx,
              height: c_rect.height * eff_sy,
            },
            radius=0.0,
            color=caret_color,
            opacity~,
          ),
        )
      }
    }
  }
  let child_clip_rect : Rect = if defer_border_after_clip {
    let inset = min_f32(
      border_stroke_w * (0.5 : Float),
      min_f32(draw_rect.width, draw_rect.height) * (0.5 : Float),
    )
    {
      x: draw_rect.x + inset,
      y: draw_rect.y + inset,
      width: max_f32((0.0 : Float), draw_rect.width - inset * (2.0 : Float)),
      height: max_f32((0.0 : Float), draw_rect.height - inset * (2.0 : Float)),
    }
  } else {
    draw_rect
  }
  let child_clip_radius : Float = if defer_border_after_clip {
    let inset = min_f32(
      border_stroke_w * (0.5 : Float),
      min_f32(draw_rect.width, draw_rect.height) * (0.5 : Float),
    )
    max_f32((0.0 : Float), radius - inset)
  } else {
    radius
  }
  let child_clip : Rect? = if do_clip {
    match cur_clip {
      Some(prev_cr) => Some(intersect_rect(prev_cr, child_clip_rect))
      None => Some(child_clip_rect)
    }
  } else {
    cur_clip
  }
  if do_clip {
    if child_clip_radius > (0.01 : Float) {
      ops.push(
        DisplayOp::PushRoundedClip(
          rect=child_clip_rect,
          radius=child_clip_radius,
        ),
      )
    } else {
      ops.push(DisplayOp::PushClip(rect=child_clip_rect))
    }
  }
  let child_ox = base_ox + tr.tx - Float::from_double(self.scroll_x[slot])
  let child_oy = base_oy + tr.ty - Float::from_double(self.scroll_y[slot])
  let mut child = self.first_child[slot]
  while child != -1 {
    self.emit_display_slot(
      child, child_ox, child_oy, opacity, eff_sx, eff_sy, next_px, next_py, true,
      child_clip, ops, overlays,
    )
    child = self.next_sibling[child]
  }
  if do_clip {
    ops.push(DisplayOp::PopClip)
  }
  if is_scroll {
    let sb_mode = self.layout_style[slot].scrollbar_mode.unwrap_or(
      @ui_protocol.ScrollbarMode::Overlay,
    )
    if sb_mode != @ui_protocol.ScrollbarMode::Hidden {
      let is_sb_hot = slot == self.hovered_scrollbar_slot ||
        slot == self.dragging_scrollbar_slot
      let is_sb_drag = slot == self.dragging_scrollbar_slot
      let is_fixed_sb = sb_mode == @ui_protocol.ScrollbarMode::Fixed
      let sb_alpha = if is_fixed_sb || is_sb_hot {
        (1.0 : Float)
      } else {
        match self.scrollbar_alpha.get(slot) {
          Some(a) => a
          None => (0.0 : Float)
        }
      }
      if sb_alpha > (0.01 : Float) {
        let (_, content_h) = self.scroll_content_size_slot(slot)
        let vp_h = rect.height.to_double()
        if content_h > vp_h + 1.0 &&
          vp_h > 24.0 &&
          draw_rect.width > (14.0 : Float) {
          let max_y = content_h - vp_h
          let ratio = vp_h / content_h
          let track_pad : Float = 4.0
          let track_h = draw_rect.height - track_pad * (2.0 : Float)
          let raw_thumb_h = Float::from_double(track_h.to_double() * ratio)
          let thumb_h = if raw_thumb_h < (28.0 : Float) {
            (28.0 : Float)
          } else if raw_thumb_h > track_h {
            track_h
          } else {
            raw_thumb_h
          }
          let progress = if max_y > 0.0 {
            let p = self.scroll_y[slot] / max_y
            if p < 0.0 {
              0.0
            } else if p > 1.0 {
              1.0
            } else {
              p
            }
          } else {
            0.0
          }
          let thumb_y = draw_rect.y +
            track_pad +
            Float::from_double((track_h - thumb_h).to_double() * progress)
          if is_fixed_sb {
            let gutter_w : Float = 12.0
            let gutter_x = draw_rect.x + draw_rect.width - gutter_w
            ops.push(
              DisplayOp::FillRoundedRect(
                rect={
                  x: gutter_x,
                  y: draw_rect.y,
                  width: gutter_w,
                  height: draw_rect.height,
                },
                radius=0.0,
                color=@ui_protocol.Color::rgba(148, 163, 184, 0.09),
                opacity~,
              ),
            )
            let thumb_w : Float = if is_sb_hot { 8.0 } else { 7.0 }
            let thumb_x = gutter_x + (gutter_w - thumb_w) * (0.5 : Float)
            let thumb_col = if is_sb_drag {
              @ui_protocol.Color::rgba(148, 163, 184, 0.85)
            } else if is_sb_hot {
              @ui_protocol.Color::rgba(148, 163, 184, 0.70)
            } else {
              @ui_protocol.Color::rgba(148, 163, 184, 0.45)
            }
            ops.push(
              DisplayOp::FillRoundedRect(
                rect={
                  x: thumb_x,
                  y: thumb_y,
                  width: thumb_w,
                  height: thumb_h,
                },
                radius=thumb_w * (0.5 : Float),
                color=thumb_col,
                opacity~,
              ),
            )
          } else {
            if is_sb_hot {
              let track_w : Float = 10.0
              ops.push(
                DisplayOp::FillRoundedRect(
                  rect={
                    x: draw_rect.x + draw_rect.width - track_w - (2.0 : Float),
                    y: draw_rect.y + track_pad,
                    width: track_w,
                    height: track_h,
                  },
                  radius=5.0,
                  color=@ui_protocol.Color::rgba(148, 163, 184, 0.14),
                  opacity=opacity * sb_alpha,
                ),
              )
            }
            let thumb_w : Float = if is_sb_hot { 7.5 } else { 5.5 }
            let right_inset : Float = if is_sb_hot { 3.25 } else { 3.0 }
            let thumb_col = if is_sb_drag {
              @ui_protocol.Color::rgba(148, 163, 184, 0.88)
            } else if is_sb_hot {
              @ui_protocol.Color::rgba(148, 163, 184, 0.74)
            } else {
              @ui_protocol.Color::rgba(148, 163, 184, 0.55)
            }
            ops.push(
              DisplayOp::FillRoundedRect(
                rect={
                  x: draw_rect.x + draw_rect.width - thumb_w - right_inset,
                  y: thumb_y,
                  width: thumb_w,
                  height: thumb_h,
                },
                radius=thumb_w * (0.5 : Float),
                color=thumb_col,
                opacity=opacity * sb_alpha,
              ),
            )
          }
        }
      }
    }
  }
  if defer_border_after_clip {
    match (visual.border_width, visual.border_gradient, visual.border_color) {
      (Some(bw), Some(bg_grad), _) =>
        if bw > (0.0 : Float) {
          ops.push(
            DisplayOp::StrokeGradientRect(
              rect=draw_rect,
              radius~,
              width=bw * eff_scale_min,
              gradient=bg_grad,
              opacity~,
            ),
          )
        }
      (Some(bw), None, Some(bc)) =>
        if bw > (0.0 : Float) {
          ops.push(
            DisplayOp::StrokeRoundedRect(
              rect=draw_rect,
              radius~,
              width=bw * eff_scale_min,
              color=bc,
              opacity~,
            ),
          )
        }
      _ => ()
    }
  }
  if has_crt {
    ops.push(DisplayOp::EndContentCapture)
  }
  if has_rot {
    ops.push(DisplayOp::PopRotation)
  }
  if has_additive {
    ops.push(DisplayOp::PopBlendMode)
  }
}

///|
/// Build a flat backend-agnostic `DisplayList` from the retained arena, optional Dev Inspector,
/// and optional `ErrorOverlay`.
pub fn NodeArena::build_display_list(
  self : NodeArena,
  viewport_width : Float,
  viewport_height : Float,
  overlay~ : ErrorOverlay? = None,
  inspector~ : InspectorConfig? = None,
  stats~ : FrameStats = FrameStats::empty(),
) -> Array[DisplayOp] {
  let init_cap = if self.live_count > 16 { self.live_count * 2 } else { 32 }
  let ops : Array[DisplayOp] = Array(capacity=init_cap)
  let overlays : Array[DeferredOverlay] = []
  if self.root_slot != -1 {
    self.emit_display_slot(
      self.root_slot,
      0.0,
      0.0,
      1.0,
      1.0,
      1.0,
      0.0,
      0.0,
      true,
      None,
      ops,
      overlays,
    )
  }
  while overlays.length() > 0 {
    let batch = overlays.copy()
    overlays.clear()
    sort_deferred_overlays(batch)
    for item in batch {
      match item.clip_rect {
        Some(cr) => {
          if cr.width <= (0.0 : Float) || cr.height <= (0.0 : Float) {
            continue
          }
          let rect = self.layout_rect[item.slot]
          let tr = self.transform[item.slot]
          let raw_rect : Rect = {
            x: rect.x + item.ox + tr.tx,
            y: rect.y + item.oy + tr.ty,
            width: rect.width,
            height: rect.height,
          }
          let parent_scaled = apply_parent_scale_rect(
            raw_rect,
            item.sx,
            item.sy,
            item.px,
            item.py,
          )
          let local_sx = if tr.sx < (0.001 : Float) {
            (0.001 : Float)
          } else {
            tr.sx
          }
          let local_sy = if tr.sy < (0.001 : Float) {
            (0.001 : Float)
          } else {
            tr.sy
          }
          let item_draw_rect : Rect = if local_sx != (1.0 : Float) ||
            local_sy != (1.0 : Float) {
            let cx = parent_scaled.x + parent_scaled.width * (0.5 : Float)
            let cy = parent_scaled.y + parent_scaled.height * (0.5 : Float)
            let sw = parent_scaled.width * local_sx
            let sh = parent_scaled.height * local_sy
            {
              x: cx - sw * (0.5 : Float),
              y: cy - sh * (0.5 : Float),
              width: sw,
              height: sh,
            }
          } else {
            parent_scaled
          }
          let vis = intersect_rect(item_draw_rect, cr)
          if item_draw_rect.width > (0.0 : Float) &&
            item_draw_rect.height > (0.0 : Float) &&
            (vis.width <= (0.0 : Float) || vis.height <= (0.0 : Float)) &&
            self.visual_style[item.slot].shadow is None &&
            !self.slot_has_out_of_flow_descendant(item.slot) {
            continue
          }
          ops.push(DisplayOp::PushClip(rect=cr))
          self.emit_display_slot(
            item.slot,
            item.ox,
            item.oy,
            item.opacity,
            item.sx,
            item.sy,
            item.px,
            item.py,
            false,
            Some(cr),
            ops,
            overlays,
          )
          ops.push(DisplayOp::PopClip)
        }
        None =>
          self.emit_display_slot(
            item.slot,
            item.ox,
            item.oy,
            item.opacity,
            item.sx,
            item.sy,
            item.px,
            item.py,
            false,
            None,
            ops,
            overlays,
          )
      }
    }
  }
  // Keyboard `:focus-visible` ring (only shown after Tab/Shift+Tab navigation, cleared on pointer down/click).
  if self.keyboard_focus_visible {
    let fslot = self.focused_slot
    if fslot >= 0 &&
      fslot < self.alive.length() &&
      self.alive[fslot] &&
      self.slot_rendered_opacity(fslot) > (0.05 : Float) {
      let role = self.resolve_slot_a11y_role(fslot, fslot == self.root_slot)
      let suppress_ring = role == @ui_protocol.A11yRole::TextInput ||
        role == @ui_protocol.A11yRole::MultilineTextInput ||
        role == @ui_protocol.A11yRole::Dialog ||
        role == @ui_protocol.A11yRole::Alert ||
        role == @ui_protocol.A11yRole::Window
      if !suppress_ring {
        let (r, anc_clip, rot_cx, rot_cy, total_rot) = self.slot_visual_rect_and_clip(
          fslot,
        )
        let vp_rect : Rect = {
          x: 0.0,
          y: 0.0,
          width: viewport_width,
          height: viewport_height,
        }
        let eff_clip = match anc_clip {
          Some(cr) => intersect_rect(cr, vp_rect)
          None => vp_rect
        }
        let vis = intersect_rect(r, eff_clip)
        let in_viewport = r.width > (0.0 : Float) &&
          r.height > (0.0 : Float) &&
          vis.width > (0.0 : Float) &&
          vis.height > (0.0 : Float)
        if in_viewport {
          let node_r = match self.visual_style[fslot].radius {
            Some(rv) if rv >= (0.0 : Float) => rv
            _ => (4.0 : Float)
          }
          let ring_r = min_f32(node_r + (2.0 : Float), (999.0 : Float))
          let padded : Rect = {
            x: r.x - (2.0 : Float),
            y: r.y - (2.0 : Float),
            width: r.width + (4.0 : Float),
            height: r.height + (4.0 : Float),
          }
          let has_clip = anc_clip is Some(_)
          let has_rot = total_rot > (0.0001 : Float) ||
            total_rot < (-0.0001 : Float)
          if has_clip {
            ops.push(DisplayOp::PushClip(rect=eff_clip))
          }
          if has_rot {
            ops.push(
              DisplayOp::PushRotation(cx=rot_cx, cy=rot_cy, angle=total_rot),
            )
          }
          ops.push(
            DisplayOp::StrokeRoundedRect(
              rect=padded,
              radius=ring_r,
              width=2.0,
              color=@ui_protocol.Color::rgba(99, 102, 241, 0.85),
              opacity=1.0,
            ),
          )
          if has_rot {
            ops.push(DisplayOp::PopRotation)
          }
          if has_clip {
            ops.push(DisplayOp::PopClip)
          }
        }
      }
    }
  }
  if inspector is Some(cfg) && cfg.enabled {
    self.emit_inspector_overlay(
      viewport_width, viewport_height, cfg, stats, ops,
    )
  }
  if overlay is Some(err) {
    // Semi-transparent dark scrim covering the viewport.
    let full : Rect = {
      x: 0.0,
      y: 0.0,
      width: viewport_width,
      height: viewport_height,
    }
    ops.push(
      DisplayOp::FillRoundedRect(
        rect=full,
        radius=0.0,
        color=@ui_protocol.Color::rgba(15, 23, 42, 0.78),
        opacity=1.0,
      ),
    )
    let margin : Float = 24.0
    let card_w = max_f32(
      (120.0 : Float),
      viewport_width - margin * (2.0 : Float),
    )
    let card_h = max_f32(
      (120.0 : Float),
      viewport_height - margin * (2.0 : Float),
    )
    let card : Rect = { x: margin, y: margin, width: card_w, height: card_h, }
    ops.push(
      DisplayOp::FillRoundedRect(
        rect=card,
        radius=12.0,
        color=@ui_protocol.Color::hex(0x1E1B2EU),
        opacity=1.0,
      ),
    )
    ops.push(
      DisplayOp::StrokeRoundedRect(
        rect=card,
        radius=12.0,
        width=2.0,
        color=@ui_protocol.Color::hex(0xEF4444U),
        opacity=1.0,
      ),
    )
    let header_rect : Rect = {
      x: margin,
      y: margin,
      width: card_w,
      height: 44.0,
    }
    ops.push(
      DisplayOp::FillRoundedRect(
        rect=header_rect,
        radius=10.0,
        color=@ui_protocol.Color::hex(0xB91C1CU),
        opacity=1.0,
      ),
    )
    ops.push(
      DisplayOp::DrawText(
        x=margin + (16.0 : Float),
        y=margin + (12.0 : Float),
        content=err.title,
        style={
          font_size: 16.0,
          weight: @ui_protocol.FontWeight::Bold,
          color: @ui_protocol.Color::hex(0xFFFFFFU),
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        },
        opacity=1.0,
        scale_x=1.0,
        scale_y=1.0,
        max_width=None,
      ),
    )
    ops.push(
      DisplayOp::DrawText(
        x=margin + (16.0 : Float),
        y=margin + (60.0 : Float),
        content=err.message,
        style={
          font_size: 14.0,
          weight: @ui_protocol.FontWeight::Medium,
          color: @ui_protocol.Color::hex(0xFCA5A5U),
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        },
        opacity=1.0,
        scale_x=1.0,
        scale_y=1.0,
        max_width=None,
      ),
    )
    if err.location.length() > 0 {
      ops.push(
        DisplayOp::DrawText(
          x=margin + (16.0 : Float),
          y=margin + (88.0 : Float),
          content=err.location,
          style={
            font_size: 12.0,
            weight: @ui_protocol.FontWeight::Regular,
            color: @ui_protocol.Color::hex(0xCBD5E1U),
            align: @ui_protocol.TextAlign::Left,
            monospace: true,
          },
          opacity=1.0,
          scale_x=1.0,
          scale_y=1.0,
          max_width=None,
        ),
      )
    }
    if err.details.length() > 0 {
      ops.push(
        DisplayOp::DrawText(
          x=margin + (16.0 : Float),
          y=margin + (116.0 : Float),
          content=err.details,
          style={
            font_size: 11.0,
            weight: @ui_protocol.FontWeight::Regular,
            color: @ui_protocol.Color::hex(0x94A3B8U),
            align: @ui_protocol.TextAlign::Left,
            monospace: true,
          },
          opacity=1.0,
          scale_x=1.0,
          scale_y=1.0,
          max_width=None,
        ),
      )
    }
    // Interactive Error Overlay action bar (`Copy AI Context`, `Rewind Healthy Frame`, `Dismiss`).
    for entry in error_overlay_action_rects(viewport_width, viewport_height) {
      let (action, rect) = entry
      let (bg_col, label) = match action {
        ErrorOverlayAction::CopyAiContext =>
          (@ui_protocol.Color::hex(0x4F46E5U), "Copy AI Context (C)")
        ErrorOverlayAction::RewindHealthyFrame =>
          (@ui_protocol.Color::hex(0x0F766EU), "Rewind Healthy (R)")
        ErrorOverlayAction::Dismiss =>
          (@ui_protocol.Color::hex(0x334155U), "Dismiss (Esc)")
      }
      ops.push(
        DisplayOp::FillRoundedRect(rect~, radius=6.0, color=bg_col, opacity=1.0),
      )
      ops.push(
        DisplayOp::DrawText(
          x=rect.x + (10.0 : Float),
          y=rect.y + (8.0 : Float),
          content=label,
          style={
            font_size: 11.0,
            weight: @ui_protocol.FontWeight::SemiBold,
            color: @ui_protocol.Color::hex(0xFFFFFFU),
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          },
          opacity=1.0,
          scale_x=1.0,
          scale_y=1.0,
          max_width=None,
        ),
      )
    }
  }
  // Two-phase destructive action confirmation highlight ring (ADR-012)
  let cslot = self.confirmation_highlight_slot
  if cslot >= 0 && cslot < self.alive.length() && self.alive[cslot] {
    let r = self.slot_screen_rect(cslot)
    let padded : Rect = {
      x: r.x - (3.0 : Float),
      y: r.y - (3.0 : Float),
      width: r.width + (6.0 : Float),
      height: r.height + (6.0 : Float),
    }
    ops.push(
      DisplayOp::FillRoundedRect(
        rect=padded,
        radius=6.0,
        color=@ui_protocol.Color::rgba(239, 68, 68, 0.16),
        opacity=1.0,
      ),
    )
    ops.push(
      DisplayOp::StrokeRoundedRect(
        rect=padded,
        radius=6.0,
        width=2.5,
        color=@ui_protocol.Color::hex(0xEF4444U),
        opacity=1.0,
      ),
    )
  }
  ops
}

///|
/// Convert a logical DIP rectangle to physical pixels using HiDPI Two-Edge Pixel Snapping
/// (`x0 = floor(x * s + 0.5)`, `x1 = floor((x + w) * s + 0.5)`), eliminating subpixel seams
/// and overlaps between adjacent sibling containers at fractional DPI scales (1.25x / 1.5x).
pub fn snap_rect_to_physical(r : Rect, s : Float) -> Rect {
  let sd = s.to_double()
  let x0 = Float::from_double((r.x.to_double() * sd + 0.5).floor())
  let y0 = Float::from_double((r.y.to_double() * sd + 0.5).floor())
  let x1 = Float::from_double(
    ((r.x.to_double() + r.width.to_double()) * sd + 0.5).floor(),
  )
  let y1 = Float::from_double(
    ((r.y.to_double() + r.height.to_double()) * sd + 0.5).floor(),
  )
  let w = if x1 > x0 { x1 - x0 } else { (0.0 : Float) }
  let h = if y1 > y0 { y1 - y0 } else { (0.0 : Float) }
  { x: x0, y: y0, width: w, height: h, }
}

///|
fn scale_rect(r : Rect, s : Float) -> Rect {
  snap_rect_to_physical(r, s)
}

///|
/// Rasterize a `DisplayList` into a software RGBA8 `Framebuffer` at physical DPI resolution.
pub fn rasterize_display_list(
  width : Int32,
  height : Int32,
  ops : Array[DisplayOp],
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
  scale_factor~ : Double = 1.0,
  effect_quality~ : @ui_protocol.EffectQuality = @ui_protocol.EffectQuality::Auto,
) -> Framebuffer {
  let s_d = if scale_factor < 0.5 {
    0.5
  } else if scale_factor > 4.0 {
    4.0
  } else {
    scale_factor
  }
  let s = Float::from_double(s_d)
  let phys_w = (width.to_double() * s_d + 0.5).to_int()
  let phys_h = (height.to_double() * s_d + 0.5).to_int()
  let quality_tier = match effect_quality {
    Auto | Full => 0
    Reduced => 1
    Minimal => 2
  }
  let fb = Framebuffer::new(phys_w, phys_h, bg~)
  let root_clip : Rect = {
    x: 0.0,
    y: 0.0,
    width: Float::from_int(fb.width),
    height: Float::from_int(fb.height),
  }
  let clip_stack : Array[(Rect, Rect, Float)] = [(root_clip, root_clip, 0.0)]
  let rot_stack : Array[(Float, Float, Float)] = [(0.0, 0.0, 0.0)]
  let blend_stack : Array[@ui_protocol.BlendMode] = [
    @ui_protocol.BlendMode::Normal,
  ]
  let content_stack : Array[
    (Framebuffer, Rect, Float, @ui_protocol.VisualEffect, Float),
  ] = []
  let mut active_fb = fb
  let mut content_ox : Float = 0.0
  let mut content_oy : Float = 0.0
  for op in ops {
    let (cur_clip, cur_rclip, cur_clip_r) = clip_stack[clip_stack.length() - 1]
    let (rot_cx, rot_cy, rot_ang) = rot_stack[rot_stack.length() - 1]
    let cur_add = blend_stack[blend_stack.length() - 1] ==
      @ui_protocol.BlendMode::Additive
    let adj_clip : Rect = {
      x: cur_clip.x - content_ox,
      y: cur_clip.y - content_oy,
      width: cur_clip.width,
      height: cur_clip.height,
    }
    let adj_rclip : Rect = {
      x: cur_rclip.x - content_ox,
      y: cur_rclip.y - content_oy,
      width: cur_rclip.width,
      height: cur_rclip.height,
    }
    match op {
      FillRoundedRect(rect~, radius~, color~, opacity~) => {
        let sr = scale_rect(rect, s)
        let dr : Rect = {
          x: sr.x - content_ox,
          y: sr.y - content_oy,
          width: sr.width,
          height: sr.height,
        }
        let has_extra = cur_add ||
          cur_clip_r > (0.01 : Float) ||
          rot_ang > (0.0001 : Float) ||
          rot_ang < (-0.0001 : Float)
        if has_extra {
          active_fb.fill_gradient_rect_ex(
            dr,
            radius * s,
            @ui_protocol.Gradient::linear(color, color),
            opacity,
            adj_clip,
            adj_rclip,
            cur_clip_r,
            rot_cx - content_ox,
            rot_cy - content_oy,
            rot_ang,
            cur_add,
          )
        } else {
          active_fb.fill_rounded_rect(dr, radius * s, color, opacity, adj_clip)
        }
      }
      FillGradientRect(rect~, radius~, gradient~, opacity~) => {
        let sr = scale_rect(rect, s)
        let dr : Rect = {
          x: sr.x - content_ox,
          y: sr.y - content_oy,
          width: sr.width,
          height: sr.height,
        }
        active_fb.fill_gradient_rect_ex(
          dr,
          radius * s,
          gradient,
          opacity,
          adj_clip,
          adj_rclip,
          cur_clip_r,
          rot_cx - content_ox,
          rot_cy - content_oy,
          rot_ang,
          cur_add,
        )
      }
      StrokeRoundedRect(rect~, radius~, width~, color~, opacity~) => {
        let sr = scale_rect(rect, s)
        let dr : Rect = {
          x: sr.x - content_ox,
          y: sr.y - content_oy,
          width: sr.width,
          height: sr.height,
        }
        let has_extra = cur_add ||
          cur_clip_r > (0.01 : Float) ||
          rot_ang > (0.0001 : Float) ||
          rot_ang < (-0.0001 : Float)
        if has_extra {
          active_fb.stroke_gradient_rect_ex(
            dr,
            radius * s,
            width * s,
            @ui_protocol.Gradient::linear(color, color),
            opacity,
            adj_clip,
            adj_rclip,
            cur_clip_r,
            rot_cx - content_ox,
            rot_cy - content_oy,
            rot_ang,
            cur_add,
          )
        } else {
          active_fb.stroke_rounded_rect(
            dr,
            radius * s,
            width * s,
            color,
            opacity,
            adj_clip,
          )
        }
      }
      StrokeGradientRect(rect~, radius~, width~, gradient~, opacity~) => {
        let sr = scale_rect(rect, s)
        let dr : Rect = {
          x: sr.x - content_ox,
          y: sr.y - content_oy,
          width: sr.width,
          height: sr.height,
        }
        active_fb.stroke_gradient_rect_ex(
          dr,
          radius * s,
          width * s,
          gradient,
          opacity,
          adj_clip,
          adj_rclip,
          cur_clip_r,
          rot_cx - content_ox,
          rot_cy - content_oy,
          rot_ang,
          cur_add,
        )
      }
      BoxShadow(rect~, radius~, blur~, color~, opacity~) => {
        let sr = scale_rect(rect, s)
        let dr : Rect = {
          x: sr.x - content_ox,
          y: sr.y - content_oy,
          width: sr.width,
          height: sr.height,
        }
        active_fb.draw_box_shadow(
          dr,
          radius * s,
          blur * s,
          color,
          opacity,
          adj_clip,
        )
      }
      InsetShadow(
        rect~,
        radius~,
        blur~,
        offset_x~,
        offset_y~,
        spread~,
        color~,
        opacity~,
      ) => {
        let sr = scale_rect(rect, s)
        let dr : Rect = {
          x: sr.x - content_ox,
          y: sr.y - content_oy,
          width: sr.width,
          height: sr.height,
        }
        active_fb.draw_inset_shadow_ex(
          dr,
          radius * s,
          blur * s,
          offset_x * s,
          offset_y * s,
          spread * s,
          color,
          opacity,
          adj_clip,
          adj_rclip,
          cur_clip_r,
          rot_cx - content_ox,
          rot_cy - content_oy,
          rot_ang,
        )
      }
      OuterGlow(rect~, radius~, glow_radius~, strength~, color~, opacity~) => {
        let sr = scale_rect(rect, s)
        let dr : Rect = {
          x: sr.x - content_ox,
          y: sr.y - content_oy,
          width: sr.width,
          height: sr.height,
        }
        active_fb.draw_outer_glow_ex(
          dr,
          radius * s,
          glow_radius * s,
          strength,
          color,
          opacity,
          adj_clip,
          adj_rclip,
          cur_clip_r,
          rot_cx - content_ox,
          rot_cy - content_oy,
          rot_ang,
          cur_add,
        )
      }
      BackdropEffect(rect~, radius~, effect~, opacity~) => {
        let sr = scale_rect(rect, s)
        let dr : Rect = {
          x: sr.x - content_ox,
          y: sr.y - content_oy,
          width: sr.width,
          height: sr.height,
        }
        active_fb.draw_backdrop_effect_ex(
          dr,
          radius * s,
          effect,
          opacity,
          adj_clip,
          adj_rclip,
          cur_clip_r,
          quality_tier,
          s,
        )
      }
      BeginContentCapture(rect~, radius~, effect~, opacity~) => {
        let sr = scale_rect(rect, s)
        let cw = max_i32(1, (sr.width + (0.5 : Float)).to_int())
        let ch = max_i32(1, (sr.height + (0.5 : Float)).to_int())
        let sub = Framebuffer::new(
          cw,
          ch,
          bg=@ui_protocol.Color::rgba(0, 0, 0, 0.0),
        )
        content_stack.push((active_fb, sr, radius * s, effect, opacity))
        active_fb = sub
        content_ox = sr.x
        content_oy = sr.y
      }
      EndContentCapture =>
        if content_stack.pop() is Some((parent_fb, sr, cr, eff, op_)) {
          let captured = active_fb
          active_fb = parent_fb
          content_ox = 0.0
          content_oy = 0.0
          match eff {
            CrtGlass(scanlines~, curvature~, vignette~) =>
              active_fb.composite_crt_content(
                captured, sr, cr, scanlines, curvature, vignette, op_, cur_clip,
                cur_rclip, cur_clip_r, quality_tier,
              )
            _ => ()
          }
        }
      DrawImageRgba(
        rect~,
        radius~,
        image_id=_,
        revision=_,
        img_width~,
        img_height~,
        rgba~,
        opacity~,
      ) => {
        let sr = scale_rect(rect, s)
        let dr : Rect = {
          x: sr.x - content_ox,
          y: sr.y - content_oy,
          width: sr.width,
          height: sr.height,
        }
        active_fb.draw_image_rgba(
          dr,
          radius * s,
          img_width,
          img_height,
          rgba,
          opacity,
          adj_clip,
        )
      }
      DrawStreamingSurface(
        rect~,
        radius~,
        surface_id=_,
        revision=_,
        img_width~,
        img_height~,
        filter~,
        rgba~,
        opacity~,
      ) => {
        let sr = scale_rect(rect, s)
        let dr : Rect = {
          x: sr.x - content_ox,
          y: sr.y - content_oy,
          width: sr.width,
          height: sr.height,
        }
        active_fb.draw_image_rgba_filtered(
          dr,
          radius * s,
          img_width,
          img_height,
          rgba,
          opacity,
          adj_clip,
          nearest=filter == @ui_protocol.FilterMode::Nearest,
        )
      }
      DrawExternalTexture(
        rect~,
        radius~,
        handle~,
        generation~,
        width=_,
        height=_,
        opacity~,
      ) =>
        if get_valid_external_texture_software(handle, generation) is Some(rec) {
          let sr = scale_rect(rect, s)
          let dr : Rect = {
            x: sr.x - content_ox,
            y: sr.y - content_oy,
            width: sr.width,
            height: sr.height,
          }
          active_fb.draw_image_rgba(
            dr,
            radius * s,
            rec.width,
            rec.height,
            rec.rgba,
            opacity,
            adj_clip,
          )
        }
      DrawCustomEffect(..) => ()
      DrawText(
        x~,
        y~,
        content~,
        style~,
        opacity~,
        scale_x~,
        scale_y~,
        max_width~,
      ) =>
        active_fb.draw_text(
          x * s - content_ox,
          y * s - content_oy,
          content,
          style,
          opacity,
          scale_x,
          scale_y,
          max_width,
          adj_clip,
          s,
        )
      PushClip(rect~) =>
        clip_stack.push(
          (intersect_rect(cur_clip, scale_rect(rect, s)), cur_rclip, cur_clip_r),
        )
      PushRoundedClip(rect~, radius~) => {
        let sr = scale_rect(rect, s)
        let nr = radius * s
        let next_scissor = intersect_rect(cur_clip, sr)
        if nr > (0.01 : Float) {
          if cur_clip_r > (0.01 : Float) && sr == cur_rclip && cur_clip_r > nr {
            clip_stack.push((next_scissor, cur_rclip, cur_clip_r))
          } else {
            clip_stack.push((next_scissor, sr, nr))
          }
        } else {
          clip_stack.push((next_scissor, cur_rclip, cur_clip_r))
        }
      }
      PopClip => if clip_stack.length() > 1 { let _ = clip_stack.pop() }
      PushRotation(cx~, cy~, angle~) =>
        rot_stack.push((cx * s, cy * s, rot_ang + angle))
      PopRotation => if rot_stack.length() > 1 { let _ = rot_stack.pop() }
      PushBlendMode(mode~) => blend_stack.push(mode)
      PopBlendMode => if blend_stack.length() > 1 { let _ = blend_stack.pop() }
    }
  }
  fb
}

///|
/// Apply Windows 11-style frameless window chrome to a tightly-packed RGBA8 pixel buffer:
/// - Smoothly anti-aliases outer rounded corners (`radius`) to transparent alpha (`0`),
/// - Blends a crisp anti-aliased `border_width` rounded border (`border_color`) along the inside edge.
/// Returns `rgba` unchanged when both `radius <= 0.0` and `border_width <= 0.0`.
pub fn apply_window_frame_rgba(
  rgba : Bytes,
  width : Int32,
  height : Int32,
  radius~ : Float = 8.0,
  border_color~ : @ui_protocol.Color = @ui_protocol.Color::hex(0x7C7CF8U),
  border_width~ : Float = 1.0,
) -> Bytes {
  if width <= 0 || height <= 0 {
    return rgba
  }
  let total = width * height * 4
  if rgba.length() < total {
    return rgba
  }
  let wf = Float::from_int(width)
  let hf = Float::from_int(height)
  let max_r = min_f32(wf, hf) * (0.5 : Float)
  let r = if radius > (0.0 : Float) {
    min_f32(radius, max_r)
  } else {
    (0.0 : Float)
  }
  let bw = if border_width > (0.0 : Float) {
    border_width
  } else {
    (0.0 : Float)
  }
  if r <= (0.0 : Float) && bw <= (0.0 : Float) {
    return rgba
  }
  let out = FixedArray::make(total, b'\x00')
  let hw = wf * (0.5 : Float)
  let hh = hf * (0.5 : Float)
  let cx = hw
  let cy = hh
  let br = Float::from_int(border_color.r.to_int())
  let bg = Float::from_int(border_color.g.to_int())
  let bb = Float::from_int(border_color.b.to_int())
  let ba_base = Float::from_int(border_color.a.to_int()) / (255.0 : Float)
  let inner_margin = (r + bw + (2.0 : Float)).to_int()
  let y_fast_lo = inner_margin
  let y_fast_hi = height - inner_margin
  let x_fast_lo = inner_margin
  let x_fast_hi = width - inner_margin
  let half : Float = 0.5
  let one : Float = 1.0
  let zero : Float = 0.0
  let eps : Float = 0.001
  let f255 : Float = 255.0
  for y in 0..<height {
    let fy = Float::from_int(y) + half
    let y_interior = y >= y_fast_lo && y < y_fast_hi
    let row_off = y * width * 4
    for x in 0..<width {
      let idx = row_off + x * 4
      if y_interior && x >= x_fast_lo && x < x_fast_hi {
        out[idx] = rgba[idx]
        out[idx + 1] = rgba[idx + 1]
        out[idx + 2] = rgba[idx + 2]
        out[idx + 3] = rgba[idx + 3]
        continue
      }
      let fx = Float::from_int(x) + half
      let d = rounded_box_sdf(fx, fy, cx, cy, hw, hh, r)
      let outer_cov = clamp_f32(half - d, zero, one)
      if outer_cov <= eps {
        continue
      }
      let sr = Float::from_int(rgba[idx].to_int())
      let sg = Float::from_int(rgba[idx + 1].to_int())
      let sb = Float::from_int(rgba[idx + 2].to_int())
      let sa = Float::from_int(rgba[idx + 3].to_int())
      if bw > eps && ba_base > eps && d >= -bw - half {
        let inner_cov = clamp_f32(d + bw + half, zero, one)
        let b_alpha = ba_base * inner_cov
        let inv = one - b_alpha
        let rr = sr * inv + br * b_alpha
        let rg = sg * inv + bg * b_alpha
        let rb = sb * inv + bb * b_alpha
        let eff_sa = sa + (f255 - sa) * b_alpha
        let ra = eff_sa * outer_cov
        out[idx] = clamp_byte_f32(rr)
        out[idx + 1] = clamp_byte_f32(rg)
        out[idx + 2] = clamp_byte_f32(rb)
        out[idx + 3] = clamp_byte_f32(ra)
      } else {
        out[idx] = rgba[idx]
        out[idx + 1] = rgba[idx + 1]
        out[idx + 2] = rgba[idx + 2]
        out[idx + 3] = clamp_byte_f32(sa * outer_cov)
      }
    }
  }
  Bytes::from_array(out)
}
