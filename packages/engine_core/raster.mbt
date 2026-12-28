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
  DrawText(
    x~ : Float,
    y~ : Float,
    content~ : String,
    style~ : @ui_protocol.TextStyle,
    opacity~ : Float,
  )
  PushClip(rect~ : Rect)
  PopClip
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
  if effective_alpha <= (0.001 : Float) {
    return
  }
  let idx = (y * self.width + x) * 4
  if effective_alpha >= (0.999 : Float) {
    self.pixels[idx] = color.r
    self.pixels[idx + 1] = color.g
    self.pixels[idx + 2] = color.b
    self.pixels[idx + 3] = b'\xFF'
    return
  }
  let inv = (1.0 : Float) - effective_alpha
  let dr = Float::from_int(self.pixels[idx].to_int())
  let dg = Float::from_int(self.pixels[idx + 1].to_int())
  let db = Float::from_int(self.pixels[idx + 2].to_int())
  let sr = Float::from_int(color.r.to_int())
  let sg = Float::from_int(color.g.to_int())
  let sb = Float::from_int(color.b.to_int())
  let or_ = clamp_i32(
    (sr * effective_alpha + dr * inv + (0.5 : Float)).to_int(),
    0,
    255,
  )
  let og_ = clamp_i32(
    (sg * effective_alpha + dg * inv + (0.5 : Float)).to_int(),
    0,
    255,
  )
  let ob_ = clamp_i32(
    (sb * effective_alpha + db * inv + (0.5 : Float)).to_int(),
    0,
    255,
  )
  self.pixels[idx] = or_.to_byte()
  self.pixels[idx + 1] = og_.to_byte()
  self.pixels[idx + 2] = ob_.to_byte()
  self.pixels[idx + 3] = b'\xFF'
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
  if r <= (0.01 : Float) {
    for py in y0..<y1 {
      for px in x0..<x1 {
        self.blend_pixel(px, py, color, opacity)
      }
    }
    return
  }
  for py in y0..<y1 {
    let fy = Float::from_int(py) + (0.5 : Float)
    for px in x0..<x1 {
      let fx = Float::from_int(px) + (0.5 : Float)
      let d = rounded_box_sdf(fx, fy, cx, cy, half_w, half_h, r)
      if d < (0.5 : Float) {
        let cov = clamp_f32((0.5 : Float) - d, 0.0, 1.0)
        self.blend_pixel(px, py, color, opacity * cov)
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
  for py in y0..<y1 {
    let fy = Float::from_int(py) + (0.5 : Float)
    for px in x0..<x1 {
      let fx = Float::from_int(px) + (0.5 : Float)
      let d = rounded_box_sdf(fx, fy, cx, cy, half_w, half_h, r)
      if d <= (0.5 : Float) && d >= -stroke_w - (0.5 : Float) {
        let outer = clamp_f32((0.5 : Float) - d, 0.0, 1.0)
        let inner = clamp_f32(d + stroke_w + (0.5 : Float), 0.0, 1.0)
        self.blend_pixel(px, py, color, opacity * min_f32(outer, inner))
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
fn Framebuffer::draw_text(
  self : Framebuffer,
  x : Float,
  y : Float,
  content : String,
  style : @ui_protocol.TextStyle,
  opacity : Float,
  clip : Rect,
) -> Unit {
  let effective_size = if style.font_size < (6.0 : Float) {
    (6.0 : Float)
  } else {
    style.font_size
  }
  let char_w = effective_size * (0.6 : Float)
  let line_h = effective_size * (1.25 : Float)
  let scale = clamp_i32(
    (effective_size / (7.0 : Float) + (0.2 : Float)).to_int(),
    1,
    8,
  )
  let mut cursor_x = x
  let mut cursor_y = y + (line_h - Float::from_int(scale * 7)) * (0.5 : Float)
  for ch in content {
    if ch == '\n' {
      cursor_x = x
      cursor_y = cursor_y + line_h
      continue
    }
    let rows = glyph_5x7(ch)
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
    cursor_x = cursor_x + char_w
  }
}

///|
fn NodeArena::emit_display_slot(
  self : NodeArena,
  slot : Int32,
  ox : Float,
  oy : Float,
  parent_opacity : Float,
  ops : Array[DisplayOp],
) -> Unit {
  if slot < 0 || !self.alive[slot] {
    return
  }
  let rect = self.layout_rect[slot]
  let tr = self.transform[slot]
  let draw_rect : Rect = {
    x: rect.x + ox + tr.tx,
    y: rect.y + oy + tr.ty,
    width: rect.width,
    height: rect.height,
  }
  let visual = self.visual_style[slot]
  let local_opacity = match visual.opacity {
    Some(o) => clamp_f32(o, 0.0, 1.0)
    None => (1.0 : Float)
  }
  let opacity = parent_opacity * local_opacity
  let radius = match visual.radius {
    Some(r) => r
    None => (0.0 : Float)
  }
  if visual.bg_color is Some(bg) {
    ops.push(
      DisplayOp::FillRoundedRect(rect=draw_rect, radius~, color=bg, opacity~),
    )
  }
  match (visual.border_width, visual.border_color) {
    (Some(bw), Some(bc)) =>
      if bw > (0.0 : Float) {
        ops.push(
          DisplayOp::StrokeRoundedRect(
            rect=draw_rect,
            radius~,
            width=bw,
            color=bc,
            opacity~,
          ),
        )
      }
    _ => ()
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Text {
    ops.push(
      DisplayOp::DrawText(
        x=draw_rect.x,
        y=draw_rect.y,
        content=self.text_content[slot],
        style=self.text_style[slot],
        opacity~,
      ),
    )
  }
  let is_scroll = self.node_kind[slot] == @ui_protocol.NodeKind::Scroll
  if is_scroll {
    ops.push(DisplayOp::PushClip(rect=draw_rect))
  }
  let child_ox = ox + tr.tx - self.scroll_x[slot]
  let child_oy = oy + tr.ty - self.scroll_y[slot]
  let mut child = self.first_child[slot]
  while child != -1 {
    self.emit_display_slot(child, child_ox, child_oy, opacity, ops)
    child = self.next_sibling[child]
  }
  if is_scroll {
    ops.push(DisplayOp::PopClip)
  }
}

///|
/// Build a flat backend-agnostic `DisplayList` from the retained arena and optional `ErrorOverlay`.
pub fn NodeArena::build_display_list(
  self : NodeArena,
  viewport_width : Float,
  viewport_height : Float,
  overlay~ : ErrorOverlay? = None,
) -> Array[DisplayOp] {
  let ops : Array[DisplayOp] = []
  if self.root_slot != -1 {
    self.emit_display_slot(self.root_slot, 0.0, 0.0, 1.0, ops)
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
        },
        opacity=1.0,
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
        },
        opacity=1.0,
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
          },
          opacity=1.0,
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
          },
          opacity=1.0,
        ),
      )
    }
  }
  ops
}

///|
/// Rasterize a `DisplayList` into a software RGBA8 `Framebuffer`.
pub fn rasterize_display_list(
  width : Int32,
  height : Int32,
  ops : Array[DisplayOp],
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> Framebuffer {
  let fb = Framebuffer::new(width, height, bg~)
  let root_clip : Rect = {
    x: 0.0,
    y: 0.0,
    width: Float::from_int(fb.width),
    height: Float::from_int(fb.height),
  }
  let clip_stack : Array[Rect] = [root_clip]
  for op in ops {
    let cur_clip = clip_stack[clip_stack.length() - 1]
    match op {
      FillRoundedRect(rect~, radius~, color~, opacity~) =>
        fb.fill_rounded_rect(rect, radius, color, opacity, cur_clip)
      StrokeRoundedRect(rect~, radius~, width~, color~, opacity~) =>
        fb.stroke_rounded_rect(rect, radius, width, color, opacity, cur_clip)
      DrawText(x~, y~, content~, style~, opacity~) =>
        fb.draw_text(x, y, content, style, opacity, cur_clip)
      PushClip(rect~) => clip_stack.push(intersect_rect(cur_clip, rect))
      PopClip => if clip_stack.length() > 1 { let _ = clip_stack.pop() }
    }
  }
  fb
}
