///|
/// Infinite 2D affine camera (`pan_x`, `pan_y`, `zoom`) for professional paint & node-graph viewports.
#derive(Eq, Debug)
pub(all) struct InfiniteCamera2D {
  mut pan_x : Float
  mut pan_y : Float
  mut zoom : Float
}

///|
/// Create a default camera centered at `(0, 0)` with `1.0x` zoom.
pub fn InfiniteCamera2D::default() -> InfiniteCamera2D {
  { pan_x: 0.0, pan_y: 0.0, zoom: 1.0, }
}

///|
/// Convert viewport screen coordinates `(sx, sy)` into infinite world canvas coordinates.
pub fn InfiniteCamera2D::screen_to_world(
  self : InfiniteCamera2D,
  sx : Float,
  sy : Float,
) -> (Float, Float) {
  let z = if self.zoom < (0.05 : Float) { (0.05 : Float) } else { self.zoom }
  ((sx - self.pan_x) / z, (sy - self.pan_y) / z)
}

///|
/// Convert world canvas coordinates `(wx, wy)` into viewport screen coordinates.
pub fn InfiniteCamera2D::world_to_screen(
  self : InfiniteCamera2D,
  wx : Float,
  wy : Float,
) -> (Float, Float) {
  (wx * self.zoom + self.pan_x, wy * self.zoom + self.pan_y)
}

///|
/// Zoom camera around anchor screen point `(anchor_x, anchor_y)` while keeping the anchor fixed in world space.
pub fn InfiniteCamera2D::zoom_at(
  self : InfiniteCamera2D,
  factor : Float,
  anchor_x : Float,
  anchor_y : Float,
) -> Unit {
  let (wx, wy) = self.screen_to_world(anchor_x, anchor_y)
  let next_z = self.zoom * factor
  let clamped = if next_z < (0.1 : Float) {
    (0.1 : Float)
  } else if next_z > (16.0 : Float) {
    (16.0 : Float)
  } else {
    next_z
  }
  self.zoom = clamped
  self.pan_x = anchor_x - wx * clamped
  self.pan_y = anchor_y - wy * clamped
}

///|
/// Multi-layer compositing blend modes for `MultiLayerCanvas`.
#derive(Eq, Debug)
pub(all) enum LayerBlendMode {
  Normal
  Multiply
  Screen
  Overlay
  Additive
}

///|
/// Pressure-sensitive stylus/pointer sample (`pressure` in `0.0..1.0`).
#derive(Eq, Debug)
pub(all) struct StrokePoint {
  x : Float
  y : Float
  pressure : Float
}

///|
/// Persistent offscreen paint layer (`width x height` RGBA8 buffer).
pub(all) struct PaintLayer {
  name : String
  width : Int32
  height : Int32
  mut opacity : Float
  mut visible : Bool
  mut blend_mode : LayerBlendMode
  pixels : FixedArray[Byte]
}

///|
/// Create a transparent `PaintLayer`.
pub fn PaintLayer::new(
  name : String,
  width : Int32,
  height : Int32,
  blend_mode~ : LayerBlendMode = LayerBlendMode::Normal,
  opacity~ : Float = 1.0,
) -> PaintLayer {
  let w = if width < 1 { 1 } else { width }
  let h = if height < 1 { 1 } else { height }
  {
    name,
    width: w,
    height: h,
    opacity,
    visible: true,
    blend_mode,
    pixels: FixedArray::make(w * h * 4, b'\x00'),
  }
}

///|
/// Multi-layer infinite-camera 2D paint engine outputting directly into an independent
/// `StreamingSurface` (bypassing `u_rgba_atlas` with zero atlas evictions).
pub struct MultiLayerCanvas {
  width : Int32
  height : Int32
  surface_id : UInt32
  bg_color : @ui_protocol.Color
  camera : InfiniteCamera2D
  layers : Array[PaintLayer]
  mut revision : UInt32
}

///|
/// Create a new `MultiLayerCanvas` backed by an independent `StreamingSurface`.
pub fn MultiLayerCanvas::new(
  width~ : Int32 = 320,
  height~ : Int32 = 220,
  bg_color~ : @ui_protocol.Color = @ui_protocol.Color::hex(0x0F172AU),
) -> MultiLayerCanvas {
  let w = if width < 16 { 16 } else { width }
  let h = if height < 16 { 16 } else { height }
  let sid = @engine_core.alloc_streaming_surface_id()
  let base_layer = PaintLayer::new("Layer 1", w, h)
  {
    width: w,
    height: h,
    surface_id: sid,
    bg_color,
    camera: InfiniteCamera2D::default(),
    layers: [base_layer],
    revision: 0U,
  }
}

///|
/// Add a new transparent layer and return its layer index.
pub fn MultiLayerCanvas::add_layer(
  self : MultiLayerCanvas,
  name : String,
  blend_mode~ : LayerBlendMode = LayerBlendMode::Normal,
  opacity~ : Float = 1.0,
) -> Int32 {
  let idx = self.layers.length()
  self.layers.push(
    PaintLayer::new(name, self.width, self.height, blend_mode~, opacity~),
  )
  idx
}

///|
/// Clear a layer to fully transparent.
pub fn MultiLayerCanvas::clear_layer(
  self : MultiLayerCanvas,
  layer_idx : Int32,
) -> Unit {
  if layer_idx >= 0 && layer_idx < self.layers.length() {
    let px = self.layers[layer_idx].pixels
    for i in 0..<px.length() {
      px[i] = b'\x00'
    }
  }
}

///|
fn clamp_i32_gpu(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn clamp_f64_gpu(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn blend_channel(mode : LayerBlendMode, s : Double, d : Double) -> Double {
  match mode {
    Normal => s
    Multiply => s * d
    Screen => 1.0 - (1.0 - s) * (1.0 - d)
    Overlay =>
      if d < 0.5 {
        2.0 * s * d
      } else {
        1.0 - 2.0 * (1.0 - s) * (1.0 - d)
      }
    Additive => clamp_f64_gpu(s + d, 0.0, 1.0)
  }
}

///|
/// Draw an anti-aliased, pressure-sensitive capsule brush stroke segment onto `layer_idx`.
pub fn MultiLayerCanvas::stroke_segment(
  self : MultiLayerCanvas,
  layer_idx : Int32,
  p0 : StrokePoint,
  p1 : StrokePoint,
  color~ : @ui_protocol.Color,
  base_radius~ : Float = 6.0,
  hardness~ : Float = 0.72,
) -> Unit {
  if layer_idx < 0 || layer_idx >= self.layers.length() {
    return
  }
  let layer = self.layers[layer_idx]
  let x0 = p0.x.to_double()
  let y0 = p0.y.to_double()
  let x1 = p1.x.to_double()
  let y1 = p1.y.to_double()
  let r0 = base_radius.to_double() *
    clamp_f64_gpu(p0.pressure.to_double(), 0.15, 1.5)
  let r1 = base_radius.to_double() *
    clamp_f64_gpu(p1.pressure.to_double(), 0.15, 1.5)
  let max_r = (if r0 > r1 { r0 } else { r1 }) + 2.0
  let min_x = clamp_i32_gpu(
    ((if x0 < x1 { x0 } else { x1 }) - max_r).floor().to_int(),
    0,
    layer.width - 1,
  )
  let max_x = clamp_i32_gpu(
    ((if x0 > x1 { x0 } else { x1 }) + max_r).ceil().to_int(),
    0,
    layer.width - 1,
  )
  let min_y = clamp_i32_gpu(
    ((if y0 < y1 { y0 } else { y1 }) - max_r).floor().to_int(),
    0,
    layer.height - 1,
  )
  let max_y = clamp_i32_gpu(
    ((if y0 > y1 { y0 } else { y1 }) + max_r).ceil().to_int(),
    0,
    layer.height - 1,
  )
  let dx = x1 - x0
  let dy = y1 - y0
  let len_sq = dx * dx + dy * dy
  let sr = color.r.to_int().to_double() / 255.0
  let sg = color.g.to_int().to_double() / 255.0
  let sb = color.b.to_int().to_double() / 255.0
  let sa_base = color.a.to_int().to_double() / 255.0
  let hard = clamp_f64_gpu(hardness.to_double(), 0.05, 0.98)

  for py in min_y..<=max_y {
    let fy = py.to_double() + 0.5
    for px in min_x..<=max_x {
      let fx = px.to_double() + 0.5
      let t = if len_sq > 1.0e-5 {
        clamp_f64_gpu(((fx - x0) * dx + (fy - y0) * dy) / len_sq, 0.0, 1.0)
      } else {
        0.0
      }
      let cx = x0 + dx * t
      let cy = y0 + dy * t
      let rad = r0 + (r1 - r0) * t
      let dist = ((fx - cx) * (fx - cx) + (fy - cy) * (fy - cy)).sqrt()
      if dist >= rad + 1.0 {
        continue
      }
      let inner = rad * hard
      let cov = if dist <= inner {
        1.0
      } else {
        let edge = (rad + 1.0 - inner).abs()
        let u = clamp_f64_gpu(
          (rad + 1.0 - dist) / (if edge < 0.5 { 0.5 } else { edge }),
          0.0,
          1.0,
        )
        u * u * (3.0 - 2.0 * u)
      }
      let a = sa_base * cov
      if a <= 0.002 {
        continue
      }
      let off = (py * layer.width + px) * 4
      let dr = layer.pixels[off].to_int().to_double() / 255.0
      let dg = layer.pixels[off + 1].to_int().to_double() / 255.0
      let db = layer.pixels[off + 2].to_int().to_double() / 255.0
      let da = layer.pixels[off + 3].to_int().to_double() / 255.0
      let out_a = a + da * (1.0 - a)
      if out_a > 1.0e-5 {
        let or_ = (sr * a + dr * da * (1.0 - a)) / out_a
        let og_ = (sg * a + dg * da * (1.0 - a)) / out_a
        let ob_ = (sb * a + db * da * (1.0 - a)) / out_a
        layer.pixels[off] = (clamp_f64_gpu(or_, 0.0, 1.0) * 255.0 + 0.5)
          .to_int()
          .to_byte()
        layer.pixels[off + 1] = (clamp_f64_gpu(og_, 0.0, 1.0) * 255.0 + 0.5)
          .to_int()
          .to_byte()
        layer.pixels[off + 2] = (clamp_f64_gpu(ob_, 0.0, 1.0) * 255.0 + 0.5)
          .to_int()
          .to_byte()
        layer.pixels[off + 3] = (clamp_f64_gpu(out_a, 0.0, 1.0) * 255.0 + 0.5)
          .to_int()
          .to_byte()
      }
    }
  }
}

///|
/// Draw a pressure-sensitive polyline across consecutive `StrokePoint` samples on `layer_idx`.
pub fn MultiLayerCanvas::stroke_polyline(
  self : MultiLayerCanvas,
  layer_idx : Int32,
  points : Array[StrokePoint],
  color~ : @ui_protocol.Color,
  base_radius~ : Float = 6.0,
  hardness~ : Float = 0.72,
) -> Unit {
  if points.length() == 1 {
    self.stroke_segment(
      layer_idx,
      points[0],
      points[0],
      color~,
      base_radius~,
      hardness~,
    )
    return
  }
  for i in 1..<points.length() {
    self.stroke_segment(
      layer_idx,
      points[i - 1],
      points[i],
      color~,
      base_radius~,
      hardness~,
    )
  }
}

///|
/// Composite all visible layers (honoring `LayerBlendMode`, layer opacity, and `InfiniteCamera2D`)
/// into a packed RGBA8 frame.
pub fn MultiLayerCanvas::composite_rgba(self : MultiLayerCanvas) -> Bytes {
  let w = self.width
  let h = self.height
  let out = FixedArray::make(w * h * 4, b'\xFF')
  let bg_r = self.bg_color.r.to_int().to_double() / 255.0
  let bg_g = self.bg_color.g.to_int().to_double() / 255.0
  let bg_b = self.bg_color.b.to_int().to_double() / 255.0

  // Subtle checkerboard/dot grid background showing infinite camera pan/zoom
  for py in 0..<h {
    for px in 0..<w {
      let (wx, wy) = self.camera.screen_to_world(
        Float::from_int(px),
        Float::from_int(py),
      )
      let gx = (wx.to_double() / 20.0).floor().to_int()
      let gy = (wy.to_double() / 20.0).floor().to_int()
      let dot = (wx.to_double() - gx.to_double() * 20.0).abs() < 1.2 &&
        (wy.to_double() - gy.to_double() * 20.0).abs() < 1.2
      let mut cr = if dot { bg_r + 0.09 } else { bg_r }
      let mut cg = if dot { bg_g + 0.11 } else { bg_g }
      let mut cb = if dot { bg_b + 0.14 } else { bg_b }

      let ix = wx.to_int()
      let iy = wy.to_int()
      if ix >= 0 && ix < w && iy >= 0 && iy < h {
        let loff = (iy * w + ix) * 4
        for layer in self.layers {
          if !layer.visible || layer.opacity <= (0.001 : Float) {
            continue
          }
          let la_raw = layer.pixels[loff + 3].to_int().to_double() / 255.0
          if la_raw <= 0.001 {
            continue
          }
          let a = la_raw * clamp_f64_gpu(layer.opacity.to_double(), 0.0, 1.0)
          let sr = layer.pixels[loff].to_int().to_double() / 255.0
          let sg = layer.pixels[loff + 1].to_int().to_double() / 255.0
          let sb = layer.pixels[loff + 2].to_int().to_double() / 255.0
          let br = blend_channel(layer.blend_mode, sr, cr)
          let bg = blend_channel(layer.blend_mode, sg, cg)
          let bb = blend_channel(layer.blend_mode, sb, cb)
          cr = cr * (1.0 - a) + br * a
          cg = cg * (1.0 - a) + bg * a
          cb = cb * (1.0 - a) + bb * a
        }
      }
      let off = (py * w + px) * 4
      out[off] = (clamp_f64_gpu(cr, 0.0, 1.0) * 255.0 + 0.5).to_int().to_byte()
      out[off + 1] = (clamp_f64_gpu(cg, 0.0, 1.0) * 255.0 + 0.5)
        .to_int()
        .to_byte()
      out[off + 2] = (clamp_f64_gpu(cb, 0.0, 1.0) * 255.0 + 0.5)
        .to_int()
        .to_byte()
      out[off + 3] = b'\xFF'
    }
  }
  Bytes::from_array(out)
}

///|
/// Composite and publish the latest canvas frame directly to its independent `StreamingSurface`.
pub fn MultiLayerCanvas::publish(self : MultiLayerCanvas) -> UInt32 {
  let rgba = self.composite_rgba()
  let rev = @engine_core.update_streaming_surface(
    self.surface_id,
    self.width,
    self.height,
    rgba,
  )
  self.revision = rev
  rev
}

///|
/// Declarative multi-layer infinite paint viewport backed by an independent `StreamingSurface`.
pub fn gpu_paint_canvas(
  canvas~ : MultiLayerCanvas,
  width? : @ui_protocol.Size,
  height? : @ui_protocol.Size,
  radius~ : Float = 12.0,
  style? : @ui_dsl.Style,
  label? : String,
  test_id? : String,
  children~ : Array[@ui_dsl.Node] = [],
) -> @ui_dsl.Node {
  let _ = canvas.publish()
  @ui_dsl.streaming_surface(
    surface_id=canvas.surface_id,
    source_width=canvas.width,
    source_height=canvas.height,
    filter=@ui_protocol.FilterMode::Linear,
    style?,
    width?,
    height?,
    radius~,
    label?,
    test_id?,
    children~,
  )
}
