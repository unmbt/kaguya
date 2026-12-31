///|
pub const DOC_W : Int32 = 1600

///|
pub const DOC_H : Int32 = 1200

///|
pub const VIEW_W : Int32 = 1280

///|
pub const VIEW_H : Int32 = 800

///|
pub const NAV_W : Int32 = 216

///|
pub const NAV_H : Int32 = 144

///|
const MAX_UNDO : Int32 = 24

///|
/// A single raster paint layer storing straight RGBA8 pixels in document coordinates
/// `[-DOC_W/2 .. DOC_W/2, -DOC_H/2 .. DOC_H/2]`.
pub struct PaintLayer {
  id : String
  name : String
  mut visible : Bool
  mut opacity : Double
  mut blend_mode : LayerBlendMode
  pixels : FixedArray[Byte]
  mut stroke_count : Int32
}

///|
pub fn PaintLayer::new(id : String, name : String) -> PaintLayer {
  {
    id,
    name,
    visible: true,
    opacity: 1.0,
    blend_mode: LayerBlendMode::Normal,
    pixels: FixedArray::make(DOC_W * DOC_H * 4, b'\x00'),
    stroke_count: 0,
  }
}

///|
fn PaintLayer::clone_layer(self : PaintLayer) -> PaintLayer {
  let len = self.pixels.length()
  let copy = FixedArray::make(len, b'\x00')
  for i in 0..<len {
    copy[i] = self.pixels[i]
  }
  {
    id: self.id,
    name: self.name,
    visible: self.visible,
    opacity: self.opacity,
    blend_mode: self.blend_mode,
    pixels: copy,
    stroke_count: self.stroke_count,
  }
}

///|
/// Compact undo/redo command: either a bounding-box pixel patch on one layer
/// (a few KB per stroke!) or a full layer-stack snapshot for structural ops.
priv enum UndoEntry {
  PixelPatch(
    layer_id~ : String,
    rx~ : Int32,
    ry~ : Int32,
    rw~ : Int32,
    rh~ : Int32,
    before~ : FixedArray[Byte],
    after~ : FixedArray[Byte],
    stroke_delta~ : Int32,
  )
  FullLayers(
    before_layers~ : Array[PaintLayer],
    before_active~ : String,
    after_layers~ : Array[PaintLayer],
    after_active~ : String,
  )
}

///|
/// Transient interactive preview geometry drawn on top of composited layers
/// (shape drag preview, lasso polygon path, lasso selection bounding box).
pub(all) enum OverlayPreview {
  None
  ShapeDrag(
    kind~ : ShapeKind,
    x0~ : Double,
    y0~ : Double,
    x1~ : Double,
    y1~ : Double,
    color~ : (Int32, Int32, Int32),
    size~ : Double,
  )
  LassoPath(points~ : Array[(Double, Double)], is_fill~ : Bool)
}

///|
/// Core multi-layer RGBA8 paint, camera, undo/redo, and viewport compositing engine.
pub struct DrawEngine {
  layers : Array[PaintLayer]
  mut active_layer_id : String
  mut next_layer_seq : Int32
  camera : Camera
  mut dark : Bool
  mut paper : PaperStyle
  mut symmetry : SymmetryMode
  mut sym_cx : Double
  mut sym_cy : Double
  view_w : Int32
  view_h : Int32
  bg_cache : FixedArray[Byte]
  view_buf : FixedArray[Byte]
  mut bg_dirty : Bool
  mut full_dirty : Bool
  priv undo_stack : Array[UndoEntry]
  priv redo_stack : Array[UndoEntry]
  mut stroke_before_copy : FixedArray[Byte]?
  mut stroke_layer_id : String
  mut stroke_dirty_x0 : Int32
  mut stroke_dirty_y0 : Int32
  mut stroke_dirty_x1 : Int32
  mut stroke_dirty_y1 : Int32
  mut has_stroke_dirty : Bool
  mut preview : OverlayPreview
  mut selection_bounds : (Double, Double, Double, Double)?
  mut prng_state : UInt32
  mut smudge_r : Double
  mut smudge_g : Double
  mut smudge_b : Double
  mut smudge_a : Double
  mut smudge_primed : Bool
  mut total_events : Int32
}

///|
pub fn DrawEngine::new(
  view_w~ : Int32 = VIEW_W,
  view_h~ : Int32 = VIEW_H,
  dark~ : Bool = true,
  paper~ : PaperStyle = PaperStyle::Dots,
) -> DrawEngine {
  let l1 = PaintLayer::new("layer-1", "Silhouette")
  let eng : DrawEngine = {
    layers: [l1],
    active_layer_id: "layer-1",
    next_layer_seq: 2,
    camera: Camera::new(zoom=0.61),
    dark,
    paper,
    symmetry: SymmetryMode::Off,
    sym_cx: 0.0,
    sym_cy: 0.0,
    view_w,
    view_h,
    bg_cache: FixedArray::make(view_w * view_h * 4, b'\x1C'),
    view_buf: FixedArray::make(view_w * view_h * 4, b'\x1C'),
    bg_dirty: true,
    full_dirty: true,
    undo_stack: [],
    redo_stack: [],
    stroke_before_copy: None,
    stroke_layer_id: "",
    stroke_dirty_x0: DOC_W,
    stroke_dirty_y0: DOC_H,
    stroke_dirty_x1: -1,
    stroke_dirty_y1: -1,
    has_stroke_dirty: false,
    preview: OverlayPreview::None,
    selection_bounds: None,
    prng_state: 0x9E3779B9U,
    smudge_r: 0.0,
    smudge_g: 0.0,
    smudge_b: 0.0,
    smudge_a: 0.0,
    smudge_primed: false,
    total_events: 0,
  }
  eng.rebuild_bg_cache()
  eng.composite_full()
  eng
}

///|
fn DrawEngine::next_rand(self : DrawEngine) -> Double {
  let mut x = self.prng_state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  self.prng_state = x
  (x & 0x00FFFFFFU).to_double() / 16777216.0
}

///|
pub fn DrawEngine::active_layer_index(self : DrawEngine) -> Int32 {
  for i in 0..<self.layers.length() {
    if self.layers[i].id == self.active_layer_id {
      return i
    }
  }
  if self.layers.length() > 0 {
    self.active_layer_id = self.layers[0].id
    0
  } else {
    -1
  }
}

///|
pub fn DrawEngine::active_layer(self : DrawEngine) -> PaintLayer? {
  let idx = self.active_layer_index()
  if idx >= 0 && idx < self.layers.length() {
    Some(self.layers[idx])
  } else {
    None
  }
}

///|
pub fn DrawEngine::layer_by_id(self : DrawEngine, id : String) -> PaintLayer? {
  for l in self.layers {
    if l.id == id {
      return Some(l)
    }
  }
  None
}

///|
pub fn DrawEngine::can_undo(self : DrawEngine) -> Bool {
  self.undo_stack.length() > 0
}

///|
pub fn DrawEngine::can_redo(self : DrawEngine) -> Bool {
  self.redo_stack.length() > 0
}

///|
fn DrawEngine::push_undo(self : DrawEngine, entry : UndoEntry) -> Unit {
  self.undo_stack.push(entry)
  self.redo_stack.clear()
  if self.undo_stack.length() > MAX_UNDO {
    let _ = self.undo_stack.remove(0)
  }
}

///|
fn copy_rect_pixels(
  src : FixedArray[Byte],
  rx : Int32,
  ry : Int32,
  rw : Int32,
  rh : Int32,
) -> FixedArray[Byte] {
  let out = FixedArray::make(rw * rh * 4, b'\x00')
  for row in 0..<rh {
    let src_row = ((ry + row) * DOC_W + rx) * 4
    let dst_row = row * rw * 4
    for col in 0..<(rw * 4) {
      out[dst_row + col] = src[src_row + col]
    }
  }
  out
}

///|
fn paste_rect_pixels(
  dst : FixedArray[Byte],
  rx : Int32,
  ry : Int32,
  rw : Int32,
  rh : Int32,
  patch : FixedArray[Byte],
) -> Unit {
  for row in 0..<rh {
    let dst_row = ((ry + row) * DOC_W + rx) * 4
    let src_row = row * rw * 4
    for col in 0..<(rw * 4) {
      dst[dst_row + col] = patch[src_row + col]
    }
  }
}

///|
/// Begin capturing a pixel-patch undo transaction on the active layer.
pub fn DrawEngine::begin_stroke_tx(self : DrawEngine) -> Unit {
  if self.active_layer() is Some(layer) {
    let len = layer.pixels.length()
    let snap = FixedArray::make(len, b'\x00')
    for i in 0..<len {
      snap[i] = layer.pixels[i]
    }
    self.stroke_before_copy = Some(snap)
    self.stroke_layer_id = layer.id
    self.stroke_dirty_x0 = DOC_W
    self.stroke_dirty_y0 = DOC_H
    self.stroke_dirty_x1 = -1
    self.stroke_dirty_y1 = -1
    self.has_stroke_dirty = false
    self.smudge_primed = false
  }
}

///|
fn DrawEngine::mark_doc_dirty(
  self : DrawEngine,
  x0 : Int32,
  y0 : Int32,
  x1 : Int32,
  y1 : Int32,
) -> Unit {
  let cx0 = clamp_i32(x0, 0, DOC_W - 1)
  let cy0 = clamp_i32(y0, 0, DOC_H - 1)
  let cx1 = clamp_i32(x1, 0, DOC_W - 1)
  let cy1 = clamp_i32(y1, 0, DOC_H - 1)
  if cx0 > cx1 || cy0 > cy1 {
    return
  }
  if cx0 < self.stroke_dirty_x0 {
    self.stroke_dirty_x0 = cx0
  }
  if cy0 < self.stroke_dirty_y0 {
    self.stroke_dirty_y0 = cy0
  }
  if cx1 > self.stroke_dirty_x1 {
    self.stroke_dirty_x1 = cx1
  }
  if cy1 > self.stroke_dirty_y1 {
    self.stroke_dirty_y1 = cy1
  }
  self.has_stroke_dirty = true
}

///|
/// Finish an active pixel-patch undo transaction and push a compact bbox patch onto `undo_stack`.
pub fn DrawEngine::commit_stroke_tx(self : DrawEngine) -> Bool {
  guard self.stroke_before_copy is Some(before_full) else { return false }
  self.stroke_before_copy = None
  if !self.has_stroke_dirty {
    return false
  }
  guard self.layer_by_id(self.stroke_layer_id) is Some(layer) else {
    return false
  }
  let rx = clamp_i32(self.stroke_dirty_x0, 0, DOC_W - 1)
  let ry = clamp_i32(self.stroke_dirty_y0, 0, DOC_H - 1)
  let rw = clamp_i32(self.stroke_dirty_x1 - rx + 1, 1, DOC_W - rx)
  let rh = clamp_i32(self.stroke_dirty_y1 - ry + 1, 1, DOC_H - ry)
  let before = copy_rect_pixels(before_full, rx, ry, rw, rh)
  let after = copy_rect_pixels(layer.pixels, rx, ry, rw, rh)
  layer.stroke_count = layer.stroke_count + 1
  self.total_events = self.total_events + 1
  self.push_undo(
    UndoEntry::PixelPatch(
      layer_id=layer.id,
      rx~,
      ry~,
      rw~,
      rh~,
      before~,
      after~,
      stroke_delta=1,
    ),
  )
  true
}

///|
fn DrawEngine::clone_all_layers(self : DrawEngine) -> Array[PaintLayer] {
  let out : Array[PaintLayer] = []
  for l in self.layers {
    out.push(l.clone_layer())
  }
  out
}

///|
fn DrawEngine::replace_layers_raw(
  self : DrawEngine,
  next_layers : Array[PaintLayer],
  next_active : String,
) -> Unit {
  self.layers.clear()
  for l in next_layers {
    self.layers.push(l.clone_layer())
  }
  self.active_layer_id = next_active
  let _ = self.active_layer_index()
  self.full_dirty = true
  self.composite_full()
}

///|
pub fn DrawEngine::undo(self : DrawEngine) -> Bool {
  if self.undo_stack.length() == 0 {
    return false
  }
  let entry = self.undo_stack.pop().unwrap()
  match entry {
    PixelPatch(layer_id~, rx~, ry~, rw~, rh~, before~, stroke_delta~, ..) =>
      if self.layer_by_id(layer_id) is Some(layer) {
        paste_rect_pixels(layer.pixels, rx, ry, rw, rh, before)
        layer.stroke_count = clamp_i32(
          layer.stroke_count - stroke_delta,
          0,
          100000,
        )
        self.composite_doc_rect(rx, ry, rx + rw, ry + rh)
      }
    FullLayers(before_layers~, before_active~, ..) =>
      self.replace_layers_raw(before_layers, before_active)
  }
  self.redo_stack.push(entry)
  true
}

///|
pub fn DrawEngine::redo(self : DrawEngine) -> Bool {
  if self.redo_stack.length() == 0 {
    return false
  }
  let entry = self.redo_stack.pop().unwrap()
  match entry {
    PixelPatch(layer_id~, rx~, ry~, rw~, rh~, after~, stroke_delta~, ..) =>
      if self.layer_by_id(layer_id) is Some(layer) {
        paste_rect_pixels(layer.pixels, rx, ry, rw, rh, after)
        layer.stroke_count = layer.stroke_count + stroke_delta
        self.composite_doc_rect(rx, ry, rx + rw, ry + rh)
      }
    FullLayers(after_layers~, after_active~, ..) =>
      self.replace_layers_raw(after_layers, after_active)
  }
  self.undo_stack.push(entry)
  true
}

///|
pub fn DrawEngine::add_layer(self : DrawEngine, name? : String) -> String {
  let before_layers = self.clone_all_layers()
  let before_active = self.active_layer_id
  let seq = self.next_layer_seq
  self.next_layer_seq = seq + 1
  let id = "layer-\{seq}"
  let label = match name {
    Some(n) => n
    None => "Layer \{seq}"
  }
  self.layers.push(PaintLayer::new(id, label))
  self.active_layer_id = id
  self.push_undo(
    UndoEntry::FullLayers(
      before_layers~,
      before_active~,
      after_layers=self.clone_all_layers(),
      after_active=id,
    ),
  )
  self.composite_full()
  id
}

///|
pub fn DrawEngine::duplicate_active_layer(self : DrawEngine) -> String? {
  let idx = self.active_layer_index()
  if idx < 0 {
    return None
  }
  let before_layers = self.clone_all_layers()
  let before_active = self.active_layer_id
  let src = self.layers[idx]
  let seq = self.next_layer_seq
  self.next_layer_seq = seq + 1
  let id = "layer-\{seq}"
  let copy = src.clone_layer()
  let dup : PaintLayer = {
    id,
    name: "\{src.name} copy",
    visible: copy.visible,
    opacity: copy.opacity,
    blend_mode: copy.blend_mode,
    pixels: copy.pixels,
    stroke_count: copy.stroke_count,
  }
  self.layers.insert(idx + 1, dup)
  self.active_layer_id = id
  self.push_undo(
    UndoEntry::FullLayers(
      before_layers~,
      before_active~,
      after_layers=self.clone_all_layers(),
      after_active=id,
    ),
  )
  self.composite_full()
  Some(id)
}

///|
pub fn DrawEngine::delete_active_layer(self : DrawEngine) -> Bool {
  if self.layers.length() <= 1 {
    return false
  }
  let idx = self.active_layer_index()
  if idx < 0 {
    return false
  }
  let before_layers = self.clone_all_layers()
  let before_active = self.active_layer_id
  let _ = self.layers.remove(idx)
  let next_idx = if idx > 0 { idx - 1 } else { 0 }
  self.active_layer_id = self.layers[next_idx].id
  self.push_undo(
    UndoEntry::FullLayers(
      before_layers~,
      before_active~,
      after_layers=self.clone_all_layers(),
      after_active=self.active_layer_id,
    ),
  )
  self.composite_full()
  true
}

///|
pub fn DrawEngine::merge_active_down(self : DrawEngine) -> Bool {
  let idx = self.active_layer_index()
  if idx < 1 {
    return false
  }
  let before_layers = self.clone_all_layers()
  let before_active = self.active_layer_id
  let upper = self.layers[idx]
  let lower = self.layers[idx - 1]
  if upper.visible && upper.opacity > 0.001 {
    let op = upper.opacity
    for i in 0..<(DOC_W * DOC_H) {
      let off = i * 4
      let ua = upper.pixels[off + 3].to_int().to_double() / 255.0 * op
      if ua <= 0.001 {
        continue
      }
      let ur = upper.pixels[off].to_int().to_double() / 255.0
      let ug = upper.pixels[off + 1].to_int().to_double() / 255.0
      let ub = upper.pixels[off + 2].to_int().to_double() / 255.0
      let lr = lower.pixels[off].to_int().to_double() / 255.0
      let lg = lower.pixels[off + 1].to_int().to_double() / 255.0
      let lb = lower.pixels[off + 2].to_int().to_double() / 255.0
      let la = lower.pixels[off + 3].to_int().to_double() / 255.0
      let (br, bg, bb) = if la > 0.001 {
        (
          apply_blend_ch(upper.blend_mode, ur, lr),
          apply_blend_ch(upper.blend_mode, ug, lg),
          apply_blend_ch(upper.blend_mode, ub, lb),
        )
      } else {
        (ur, ug, ub)
      }
      let out_a = ua + la * (1.0 - ua)
      if out_a > 0.0001 {
        let out_r = (br * ua + lr * la * (1.0 - ua)) / out_a
        let out_g = (bg * ua + lg * la * (1.0 - ua)) / out_a
        let out_b = (bb * ua + lb * la * (1.0 - ua)) / out_a
        lower.pixels[off] = clamp_i32((out_r * 255.0 + 0.5).to_int(), 0, 255).to_byte()
        lower.pixels[off + 1] = clamp_i32(
          (out_g * 255.0 + 0.5).to_int(),
          0,
          255,
        ).to_byte()
        lower.pixels[off + 2] = clamp_i32(
          (out_b * 255.0 + 0.5).to_int(),
          0,
          255,
        ).to_byte()
        lower.pixels[off + 3] = clamp_i32(
          (out_a * 255.0 + 0.5).to_int(),
          0,
          255,
        ).to_byte()
      }
    }
  }
  lower.stroke_count = lower.stroke_count + upper.stroke_count
  let _ = self.layers.remove(idx)
  self.active_layer_id = lower.id
  self.push_undo(
    UndoEntry::FullLayers(
      before_layers~,
      before_active~,
      after_layers=self.clone_all_layers(),
      after_active=lower.id,
    ),
  )
  self.composite_full()
  true
}

///|
pub fn DrawEngine::clear_active_layer(self : DrawEngine) -> Unit {
  if self.active_layer() is Some(layer) {
    self.begin_stroke_tx()
    for i in 0..<layer.pixels.length() {
      layer.pixels[i] = b'\x00'
    }
    self.mark_doc_dirty(0, 0, DOC_W - 1, DOC_H - 1)
    let _ = self.commit_stroke_tx()
    layer.stroke_count = 0
    self.composite_full()
  }
}

///|
pub fn DrawEngine::clear_all_layers(self : DrawEngine) -> Unit {
  let before_layers = self.clone_all_layers()
  let before_active = self.active_layer_id
  self.layers.clear()
  self.layers.push(PaintLayer::new("layer-1", "Layer 1"))
  self.active_layer_id = "layer-1"
  self.next_layer_seq = 2
  self.selection_bounds = None
  self.push_undo(
    UndoEntry::FullLayers(
      before_layers~,
      before_active~,
      after_layers=self.clone_all_layers(),
      after_active="layer-1",
    ),
  )
  self.composite_full()
}

///|
pub fn DrawEngine::toggle_layer_visibility(
  self : DrawEngine,
  id : String,
) -> Unit {
  if self.layer_by_id(id) is Some(l) {
    l.visible = !l.visible
    self.composite_full()
  }
}

///|
pub fn DrawEngine::set_layer_opacity(
  self : DrawEngine,
  id : String,
  opacity : Double,
) -> Unit {
  if self.layer_by_id(id) is Some(l) {
    l.opacity = clamp_d(opacity, 0.0, 1.0)
    self.composite_full()
  }
}

///|
pub fn DrawEngine::set_layer_blend_mode(
  self : DrawEngine,
  id : String,
  blend : LayerBlendMode,
) -> Unit {
  if self.layer_by_id(id) is Some(l) {
    l.blend_mode = blend
    self.composite_full()
  }
}

///|
fn world_to_doc_x(wx : Double) -> Double {
  wx + DOC_W.to_double() * 0.5
}

///|
fn world_to_doc_y(wy : Double) -> Double {
  wy + DOC_H.to_double() * 0.5
}

///|
fn apply_blend_ch(mode : LayerBlendMode, s : Double, d : Double) -> Double {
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
  }
}

///|
/// Spatial hash in `[0, 1)` for deterministic graphite pencil grain.
fn spatial_hash(x : Int32, y : Int32) -> Double {
  let mut h = (x * 374761393 + y * 668265263).reinterpret_as_uint()
  h = (h ^ (h >> 13)) * 1274126177U
  h = h ^ (h >> 16)
  (h & 0xFFFFU).to_double() / 65535.0
}

///|
/// Blend one pigment pixel `(sr, sg, sb)` with coverage `alpha` onto a straight-alpha layer buffer.
fn blend_pixel_over(
  pixels : FixedArray[Byte],
  off : Int32,
  sr : Double,
  sg : Double,
  sb : Double,
  sa : Double,
) -> Unit {
  if sa <= 0.001 {
    return
  }
  let da = pixels[off + 3].to_int().to_double() / 255.0
  if da <= 0.001 || sa >= 0.999 {
    pixels[off] = clamp_i32((sr * 255.0 + 0.5).to_int(), 0, 255).to_byte()
    pixels[off + 1] = clamp_i32((sg * 255.0 + 0.5).to_int(), 0, 255).to_byte()
    pixels[off + 2] = clamp_i32((sb * 255.0 + 0.5).to_int(), 0, 255).to_byte()
    pixels[off + 3] = clamp_i32((sa * 255.0 + 0.5).to_int(), 0, 255).to_byte()
    return
  }
  let dr = pixels[off].to_int().to_double() / 255.0
  let dg = pixels[off + 1].to_int().to_double() / 255.0
  let db = pixels[off + 2].to_int().to_double() / 255.0
  let out_a = sa + da * (1.0 - sa)
  if out_a > 0.0001 {
    let inv = 1.0 / out_a
    let or_ = (sr * sa + dr * da * (1.0 - sa)) * inv
    let og = (sg * sa + dg * da * (1.0 - sa)) * inv
    let ob = (sb * sa + db * da * (1.0 - sa)) * inv
    pixels[off] = clamp_i32((or_ * 255.0 + 0.5).to_int(), 0, 255).to_byte()
    pixels[off + 1] = clamp_i32((og * 255.0 + 0.5).to_int(), 0, 255).to_byte()
    pixels[off + 2] = clamp_i32((ob * 255.0 + 0.5).to_int(), 0, 255).to_byte()
    pixels[off + 3] = clamp_i32((out_a * 255.0 + 0.5).to_int(), 0, 255).to_byte()
  }
}

///|
/// Erase alpha on a layer pixel cleanly.
fn erase_pixel(
  pixels : FixedArray[Byte],
  off : Int32,
  strength : Double,
) -> Unit {
  if strength <= 0.001 {
    return
  }
  let da = pixels[off + 3].to_int().to_double() / 255.0
  if da <= 0.001 {
    return
  }
  let next_a = da * (1.0 - clamp_d(strength, 0.0, 1.0))
  pixels[off + 3] = clamp_i32((next_a * 255.0 + 0.5).to_int(), 0, 255).to_byte()
}

///|
/// Generate all symmetry-replicated world points for `(wx, wy)`.
pub fn DrawEngine::symmetry_points(
  self : DrawEngine,
  wx : Double,
  wy : Double,
) -> Array[(Double, Double)] {
  match self.symmetry {
    Off => [(wx, wy)]
    Mirror => [(wx, wy), (2.0 * self.sym_cx - wx, wy)]
    Radial(segments~, mirror_each~) => {
      let segs = clamp_i32(segments, 2, 12)
      let out : Array[(Double, Double)] = []
      let dx = wx - self.sym_cx
      let dy = wy - self.sym_cy
      let step = 6.283185307179586 / segs.to_double()
      for k in 0..<segs {
        let ang = step * k.to_double()
        let ca = @math.cos(ang)
        let sa = @math.sin(ang)
        let rx = self.sym_cx + dx * ca - dy * sa
        let ry = self.sym_cy + dx * sa + dy * ca
        out.push((rx, ry))
        if mirror_each {
          let mdx = -dx
          let mrx = self.sym_cx + mdx * ca - dy * sa
          let mry = self.sym_cy + mdx * sa + dy * ca
          out.push((mrx, mry))
        }
      }
      out
    }
  }
}

///|
/// Stamp a single dab on a specific layer in document coordinates `(dx, dy)`.
pub fn DrawEngine::stamp_dab_layer(
  self : DrawEngine,
  layer : PaintLayer,
  tool : DrawTool,
  dx : Double,
  dy : Double,
  rgb : (Int32, Int32, Int32),
  size : Double,
  opacity : Double,
  hardness : Double,
  density : Double,
  scatter : Double,
) -> (Int32, Int32, Int32, Int32) {
  let radius = clamp_d(size * 0.5, 0.5, 160.0)
  let sr = rgb.0.to_double() / 255.0
  let sg = rgb.1.to_double() / 255.0
  let sb = rgb.2.to_double() / 255.0

  match tool {
    Spray => {
      let count = clamp_i32(
        (8.0 + radius * 0.85 * clamp_d(density, 0.1, 1.0)).to_int(),
        4,
        80,
      )
      let x0 = clamp_i32((dx - radius - 2.0).to_int(), 0, DOC_W - 1)
      let y0 = clamp_i32((dy - radius - 2.0).to_int(), 0, DOC_H - 1)
      let x1 = clamp_i32((dx + radius + 2.0).to_int(), 0, DOC_W - 1)
      let y1 = clamp_i32((dy + radius + 2.0).to_int(), 0, DOC_H - 1)
      for _ in 0..<count {
        let ang = self.next_rand() * 6.283185307179586
        let dist = self.next_rand().sqrt() * radius
        let px = (dx + @math.cos(ang) * dist).to_int()
        let py = (dy + @math.sin(ang) * dist).to_int()
        let dot_r = if self.next_rand() < scatter * 0.45 { 1 } else { 0 }
        let a = clamp_d(opacity * (0.45 + 0.55 * self.next_rand()), 0.05, 1.0)
        for oy in -dot_r..<=dot_r {
          let yy = py + oy
          if yy < 0 || yy >= DOC_H {
            continue
          }
          for ox in -dot_r..<=dot_r {
            let xx = px + ox
            if xx < 0 || xx >= DOC_W {
              continue
            }
            blend_pixel_over(layer.pixels, (yy * DOC_W + xx) * 4, sr, sg, sb, a)
          }
        }
      }
      self.mark_doc_dirty(x0, y0, x1, y1)
      (x0, y0, x1, y1)
    }
    Smudge => {
      let x0 = clamp_i32((dx - radius - 1.0).to_int(), 0, DOC_W - 1)
      let y0 = clamp_i32((dy - radius - 1.0).to_int(), 0, DOC_H - 1)
      let x1 = clamp_i32((dx + radius + 1.0).to_int(), 0, DOC_W - 1)
      let y1 = clamp_i32((dy + radius + 1.0).to_int(), 0, DOC_H - 1)
      let cx = clamp_i32(dx.to_int(), 0, DOC_W - 1)
      let cy = clamp_i32(dy.to_int(), 0, DOC_H - 1)
      let coff = (cy * DOC_W + cx) * 4
      let cur_r = layer.pixels[coff].to_int().to_double() / 255.0
      let cur_g = layer.pixels[coff + 1].to_int().to_double() / 255.0
      let cur_b = layer.pixels[coff + 2].to_int().to_double() / 255.0
      let cur_a = layer.pixels[coff + 3].to_int().to_double() / 255.0
      if !self.smudge_primed {
        self.smudge_r = cur_r
        self.smudge_g = cur_g
        self.smudge_b = cur_b
        self.smudge_a = cur_a
        self.smudge_primed = true
      } else {
        let strength = clamp_d(opacity * 0.55, 0.05, 0.85)
        if self.smudge_a > 0.02 {
          for py in y0..<=y1 {
            let ddy = py.to_double() + 0.5 - dy
            for px in x0..<=x1 {
              let ddx = px.to_double() + 0.5 - dx
              let dist = (ddx * ddx + ddy * ddy).sqrt()
              if dist > radius {
                continue
              }
              let falloff = 1.0 - dist / radius
              let w = falloff * falloff * strength * self.smudge_a
              blend_pixel_over(
                layer.pixels,
                (py * DOC_W + px) * 4,
                self.smudge_r,
                self.smudge_g,
                self.smudge_b,
                w,
              )
            }
          }
        }
        // Blend pickup toward current pixel
        let pick = 0.25
        self.smudge_r = self.smudge_r * (1.0 - pick) + cur_r * pick
        self.smudge_g = self.smudge_g * (1.0 - pick) + cur_g * pick
        self.smudge_b = self.smudge_b * (1.0 - pick) + cur_b * pick
        self.smudge_a = self.smudge_a * (1.0 - pick) + cur_a * pick
      }
      self.mark_doc_dirty(x0, y0, x1, y1)
      (x0, y0, x1, y1)
    }
    Marker => {
      // Translucent 45-degree chisel tip
      let rx = radius * 1.15
      let ry = clamp_d(radius * 0.42, 1.2, 48.0)
      let pad = rx + 2.0
      let x0 = clamp_i32((dx - pad).to_int(), 0, DOC_W - 1)
      let y0 = clamp_i32((dy - pad).to_int(), 0, DOC_H - 1)
      let x1 = clamp_i32((dx + pad).to_int(), 0, DOC_W - 1)
      let y1 = clamp_i32((dy + pad).to_int(), 0, DOC_H - 1)
      let inv_s2 = 0.70710678
      let alpha_base = clamp_d(opacity * 0.24, 0.04, 0.55)
      for py in y0..<=y1 {
        let ddy = py.to_double() + 0.5 - dy
        for px in x0..<=x1 {
          let ddx = px.to_double() + 0.5 - dx
          let u = (ddx + ddy) * inv_s2
          let v = (-ddx + ddy) * inv_s2
          let ex = rx - u.abs()
          let ey = ry - v.abs()
          if ex <= -0.8 || ey <= -0.8 {
            continue
          }
          let cov = clamp_d(ex + 0.8, 0.0, 1.0) * clamp_d(ey + 0.8, 0.0, 1.0)
          blend_pixel_over(
            layer.pixels,
            (py * DOC_W + px) * 4,
            sr,
            sg,
            sb,
            cov * alpha_base,
          )
        }
      }
      self.mark_doc_dirty(x0, y0, x1, y1)
      (x0, y0, x1, y1)
    }
    _ => {
      let x0 = clamp_i32((dx - radius - 1.5).to_int(), 0, DOC_W - 1)
      let y0 = clamp_i32((dy - radius - 1.5).to_int(), 0, DOC_H - 1)
      let x1 = clamp_i32((dx + radius + 1.5).to_int(), 0, DOC_W - 1)
      let y1 = clamp_i32((dy + radius + 1.5).to_int(), 0, DOC_H - 1)
      let eff_hardness = match tool {
        Airbrush => clamp_d(hardness, 0.0, 0.92)
        Brush => clamp_d(hardness * 0.72, 0.2, 0.9)
        Pencil => 0.82
        _ => 0.92
      }
      let inner = radius * eff_hardness
      let span = if radius - inner > 0.75 { radius - inner } else { 0.75 }
      let flow = match tool {
        Airbrush => clamp_d(opacity * 0.22, 0.02, 0.65)
        Pencil => clamp_d(opacity * 0.88, 0.05, 1.0)
        _ => clamp_d(opacity, 0.05, 1.0)
      }
      for py in y0..<=y1 {
        let ddy = py.to_double() + 0.5 - dy
        for px in x0..<=x1 {
          let ddx = px.to_double() + 0.5 - dx
          let dist = (ddx * ddx + ddy * ddy).sqrt()
          if dist > radius + 0.75 {
            continue
          }
          let mut cov = if dist <= inner {
            1.0
          } else {
            let t = clamp_d((dist - inner) / span, 0.0, 1.0)
            // Smoothstep falloff
            1.0 - t * t * (3.0 - 2.0 * t)
          }
          if tool == DrawTool::Pencil {
            let grain = spatial_hash(px, py)
            if grain < 0.28 {
              continue
            }
            cov = cov * (0.45 + 0.55 * grain)
          }
          let off = (py * DOC_W + px) * 4
          if tool == DrawTool::Eraser {
            erase_pixel(layer.pixels, off, cov * flow)
          } else {
            blend_pixel_over(layer.pixels, off, sr, sg, sb, cov * flow)
          }
        }
      }
      self.mark_doc_dirty(x0, y0, x1, y1)
      (x0, y0, x1, y1)
    }
  }
}

///|
/// Draw a continuous stroke segment from `(wx0, wy0)` to `(wx1, wy1)` in world coords
/// on the active layer (applying symmetry automatically) and dirty-recomposite viewport!
pub fn DrawEngine::stroke_segment_world(
  self : DrawEngine,
  tool : DrawTool,
  wx0 : Double,
  wy0 : Double,
  wx1 : Double,
  wy1 : Double,
  rgb : (Int32, Int32, Int32),
  settings : ToolSettings,
) -> Unit {
  guard self.active_layer() is Some(layer) else { return }
  let pts0 = self.symmetry_points(wx0, wy0)
  let pts1 = self.symmetry_points(wx1, wy1)
  let spacing = match tool {
    Spray => clamp_d(settings.size * 0.35, 3.0, 18.0)
    Airbrush => clamp_d(settings.size * 0.2, 2.0, 16.0)
    Smudge => clamp_d(settings.size * 0.18, 1.5, 12.0)
    _ => clamp_d(settings.size * 0.22, 0.85, 8.0)
  }
  let mut dirty_x0 = DOC_W
  let mut dirty_y0 = DOC_H
  let mut dirty_x1 = -1
  let mut dirty_y1 = -1
  for k in 0..<pts0.length() {
    let a = pts0[k]
    let b = pts1[k]
    let dx0 = world_to_doc_x(a.0)
    let dy0 = world_to_doc_y(a.1)
    let dx1 = world_to_doc_x(b.0)
    let dy1 = world_to_doc_y(b.1)
    let dist = ((dx1 - dx0) * (dx1 - dx0) + (dy1 - dy0) * (dy1 - dy0)).sqrt()
    let steps = if dist < 0.001 {
      1
    } else {
      clamp_i32((dist / spacing).ceil().to_int(), 1, 240)
    }
    for s in 0..<=steps {
      let t = if steps == 0 { 0.0 } else { s.to_double() / steps.to_double() }
      let px = dx0 + (dx1 - dx0) * t
      let py = dy0 + (dy1 - dy0) * t
      let (bx0, by0, bx1, by1) = self.stamp_dab_layer(
        layer,
        tool,
        px,
        py,
        rgb,
        settings.size,
        settings.opacity,
        settings.hardness,
        settings.density,
        settings.scatter,
      )
      if bx0 < dirty_x0 {
        dirty_x0 = bx0
      }
      if by0 < dirty_y0 {
        dirty_y0 = by0
      }
      if bx1 > dirty_x1 {
        dirty_x1 = bx1
      }
      if by1 > dirty_y1 {
        dirty_y1 = by1
      }
    }
  }
  if dirty_x0 <= dirty_x1 && dirty_y0 <= dirty_y1 {
    self.composite_doc_rect(dirty_x0, dirty_y0, dirty_x1 + 1, dirty_y1 + 1)
  }
}

///|
/// Scanline polygon fill on a layer (used for `LassoFill` and initial silhouette artwork).
pub fn DrawEngine::fill_polygon_layer(
  self : DrawEngine,
  layer : PaintLayer,
  world_pts : Array[(Double, Double)],
  rgb : (Int32, Int32, Int32),
  opacity : Double,
) -> (Int32, Int32, Int32, Int32) {
  let n = world_pts.length()
  if n < 3 {
    return (0, 0, -1, -1)
  }
  let xs : Array[Double] = []
  let ys : Array[Double] = []
  let mut min_x = DOC_W.to_double()
  let mut min_y = DOC_H.to_double()
  let mut max_x = 0.0
  let mut max_y = 0.0
  for p in world_pts {
    let dx = world_to_doc_x(p.0)
    let dy = world_to_doc_y(p.1)
    xs.push(dx)
    ys.push(dy)
    if dx < min_x {
      min_x = dx
    }
    if dy < min_y {
      min_y = dy
    }
    if dx > max_x {
      max_x = dx
    }
    if dy > max_y {
      max_y = dy
    }
  }
  let y0 = clamp_i32(min_y.floor().to_int(), 0, DOC_H - 1)
  let y1 = clamp_i32(max_y.ceil().to_int(), 0, DOC_H - 1)
  let x_lo = clamp_i32(min_x.floor().to_int(), 0, DOC_W - 1)
  let x_hi = clamp_i32(max_x.ceil().to_int(), 0, DOC_W - 1)
  let sr = rgb.0.to_double() / 255.0
  let sg = rgb.1.to_double() / 255.0
  let sb = rgb.2.to_double() / 255.0
  let sa = clamp_d(opacity, 0.05, 1.0)
  let nodes : Array[Double] = []
  for py in y0..<=y1 {
    let sy = py.to_double() + 0.5
    nodes.clear()
    let mut j = n - 1
    for i in 0..<n {
      let yi = ys[i]
      let yj = ys[j]
      if (yi < sy && yj >= sy) || (yj < sy && yi >= sy) {
        let ix = xs[i] + (sy - yi) / (yj - yi) * (xs[j] - xs[i])
        nodes.push(ix)
      }
      j = i
    }
    nodes.sort()
    let mut k = 0
    while k + 1 < nodes.length() {
      let sx0 = clamp_i32(nodes[k].ceil().to_int(), 0, DOC_W - 1)
      let sx1 = clamp_i32(nodes[k + 1].floor().to_int(), 0, DOC_W - 1)
      for px in sx0..<=sx1 {
        blend_pixel_over(layer.pixels, (py * DOC_W + px) * 4, sr, sg, sb, sa)
      }
      k = k + 2
    }
  }
  self.mark_doc_dirty(x_lo, y0, x_hi, y1)
  (x_lo, y0, x_hi, y1)
}

///|
/// Fill a closed lasso polygon on the active layer (with symmetry) and recomposite.
pub fn DrawEngine::commit_lasso_fill(
  self : DrawEngine,
  world_pts : Array[(Double, Double)],
  rgb : (Int32, Int32, Int32),
  opacity : Double,
) -> Bool {
  if world_pts.length() < 3 {
    return false
  }
  guard self.active_layer() is Some(layer) else { return false }
  self.begin_stroke_tx()
  let mut rx0 = DOC_W
  let mut ry0 = DOC_H
  let mut rx1 = -1
  let mut ry1 = -1
  // Replicate polygon according to symmetry count
  let sample_syms = self.symmetry_points(world_pts[0].0, world_pts[0].1)
  for sym_idx in 0..<sample_syms.length() {
    let poly : Array[(Double, Double)] = []
    for pt in world_pts {
      let sp = self.symmetry_points(pt.0, pt.1)
      poly.push(sp[sym_idx])
    }
    let (bx0, by0, bx1, by1) = self.fill_polygon_layer(
      layer, poly, rgb, opacity,
    )
    if bx0 <= bx1 && by0 <= by1 {
      if bx0 < rx0 {
        rx0 = bx0
      }
      if by0 < ry0 {
        ry0 = by0
      }
      if bx1 > rx1 {
        rx1 = bx1
      }
      if by1 > ry1 {
        ry1 = by1
      }
    }
  }
  let committed = self.commit_stroke_tx()
  if rx0 <= rx1 && ry0 <= ry1 {
    self.composite_doc_rect(rx0, ry0, rx1 + 1, ry1 + 1)
  }
  committed
}

///|
/// Scanline BFS flood fill (`Bucket` tool) on the active layer at world `(wx, wy)`.
pub fn DrawEngine::flood_fill_world(
  self : DrawEngine,
  wx : Double,
  wy : Double,
  rgb : (Int32, Int32, Int32),
  opacity : Double,
  tolerance : Int32,
) -> Bool {
  guard self.active_layer() is Some(layer) else { return false }
  let sx = world_to_doc_x(wx).to_int()
  let sy = world_to_doc_y(wy).to_int()
  if sx < 0 || sx >= DOC_W || sy < 0 || sy >= DOC_H {
    return false
  }
  let start_off = (sy * DOC_W + sx) * 4
  let tr = layer.pixels[start_off].to_int()
  let tg = layer.pixels[start_off + 1].to_int()
  let tb = layer.pixels[start_off + 2].to_int()
  let ta = layer.pixels[start_off + 3].to_int()
  let target_a = clamp_i32((opacity * 255.0 + 0.5).to_int(), 1, 255)
  if (tr - rgb.0).abs() <= 2 &&
    (tg - rgb.1).abs() <= 2 &&
    (tb - rgb.2).abs() <= 2 &&
    (ta - target_a).abs() <= 2 {
    return false
  }
  self.begin_stroke_tx()
  let visited = FixedArray::make(DOC_W * DOC_H, false)
  let stack_x : Array[Int32] = [sx]
  let stack_y : Array[Int32] = [sy]
  let tol = clamp_i32(tolerance, 0, 255)
  let sr = rgb.0.to_double() / 255.0
  let sg = rgb.1.to_double() / 255.0
  let sb = rgb.2.to_double() / 255.0
  let sa = clamp_d(opacity, 0.05, 1.0)
  let matches = fn(x : Int32, y : Int32) -> Bool {
    let idx = y * DOC_W + x
    if visited[idx] {
      return false
    }
    let off = idx * 4
    let a = layer.pixels[off + 3].to_int()
    if ta < 8 {
      a <= tol + 8
    } else {
      (layer.pixels[off].to_int() - tr).abs() <= tol &&
      (layer.pixels[off + 1].to_int() - tg).abs() <= tol &&
      (layer.pixels[off + 2].to_int() - tb).abs() <= tol &&
      (a - ta).abs() <= tol
    }
  }
  let mut bx0 = sx
  let mut by0 = sy
  let mut bx1 = sx
  let mut by1 = sy
  while stack_x.length() > 0 {
    let cx = stack_x.pop().unwrap()
    let cy = stack_y.pop().unwrap()
    if !matches(cx, cy) {
      continue
    }
    let mut lx = cx
    while lx > 0 && matches(lx - 1, cy) {
      lx = lx - 1
    }
    let mut rx = cx
    while rx + 1 < DOC_W && matches(rx + 1, cy) {
      rx = rx + 1
    }
    if lx < bx0 {
      bx0 = lx
    }
    if rx > bx1 {
      bx1 = rx
    }
    if cy < by0 {
      by0 = cy
    }
    if cy > by1 {
      by1 = cy
    }
    let mut above_added = false
    let mut below_added = false
    for x in lx..<=rx {
      let idx = cy * DOC_W + x
      visited[idx] = true
      blend_pixel_over(layer.pixels, idx * 4, sr, sg, sb, sa)
      if cy > 0 {
        if matches(x, cy - 1) {
          if !above_added {
            stack_x.push(x)
            stack_y.push(cy - 1)
            above_added = true
          }
        } else {
          above_added = false
        }
      }
      if cy + 1 < DOC_H {
        if matches(x, cy + 1) {
          if !below_added {
            stack_x.push(x)
            stack_y.push(cy + 1)
            below_added = true
          }
        } else {
          below_added = false
        }
      }
    }
  }
  self.mark_doc_dirty(bx0, by0, bx1, by1)
  let committed = self.commit_stroke_tx()
  self.composite_doc_rect(bx0, by0, bx1 + 1, by1 + 1)
  committed
}

///|
/// Rasterize a geometric shape (`Line`, `Arrow`, `Rect`, `Ellipse`) onto the active layer.
pub fn DrawEngine::commit_shape_world(
  self : DrawEngine,
  kind : ShapeKind,
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
  tool : DrawTool,
  rgb : (Int32, Int32, Int32),
  settings : ToolSettings,
) -> Bool {
  self.begin_stroke_tx()
  match kind {
    Line => self.stroke_segment_world(tool, x0, y0, x1, y1, rgb, settings)
    Arrow => {
      self.stroke_segment_world(tool, x0, y0, x1, y1, rgb, settings)
      let ang = @math.atan2(y1 - y0, x1 - x0)
      let head = clamp_d(
        ((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0)).sqrt() * 0.22,
        14.0,
        42.0,
      )
      let a1 = ang + 2.65
      let a2 = ang - 2.65
      self.stroke_segment_world(
        tool,
        x1,
        y1,
        x1 + @math.cos(a1) * head,
        y1 + @math.sin(a1) * head,
        rgb,
        settings,
      )
      self.stroke_segment_world(
        tool,
        x1,
        y1,
        x1 + @math.cos(a2) * head,
        y1 + @math.sin(a2) * head,
        rgb,
        settings,
      )
    }
    Rect => {
      self.stroke_segment_world(tool, x0, y0, x1, y0, rgb, settings)
      self.stroke_segment_world(tool, x1, y0, x1, y1, rgb, settings)
      self.stroke_segment_world(tool, x1, y1, x0, y1, rgb, settings)
      self.stroke_segment_world(tool, x0, y1, x0, y0, rgb, settings)
    }
    Ellipse => {
      let cx = (x0 + x1) * 0.5
      let cy = (y0 + y1) * 0.5
      let rx = (x1 - x0).abs() * 0.5
      let ry = (y1 - y0).abs() * 0.5
      let segs = 48
      let mut prev_x = cx + rx
      let mut prev_y = cy
      for i in 1..<=segs {
        let ang = 6.283185307179586 * i.to_double() / segs.to_double()
        let nx = cx + @math.cos(ang) * rx
        let ny = cy + @math.sin(ang) * ry
        self.stroke_segment_world(tool, prev_x, prev_y, nx, ny, rgb, settings)
        prev_x = nx
        prev_y = ny
      }
    }
  }
  self.commit_stroke_tx()
}

///|
/// Sample the composited RGB color at viewport pixel `(sx, sy)` for the Eyedropper tool.
pub fn DrawEngine::pick_color_screen(
  self : DrawEngine,
  sx : Double,
  sy : Double,
) -> (Int32, Int32, Int32) {
  let px = clamp_i32(sx.to_int(), 0, self.view_w - 1)
  let py = clamp_i32(sy.to_int(), 0, self.view_h - 1)
  let off = (py * self.view_w + px) * 4
  (
    self.view_buf[off].to_int(),
    self.view_buf[off + 1].to_int(),
    self.view_buf[off + 2].to_int(),
  )
}

///|
/// Rebuild the cached viewport background (`Plain`, `Dots`, `Lines`, `Squares`)
/// matching `draw.png` (24px world dot spacing with subtle `#F2F2F4` at 16% on `#1C1C1E`).
pub fn DrawEngine::rebuild_bg_cache(self : DrawEngine) -> Unit {
  let (bg_r, bg_g, bg_b) : (Int32, Int32, Int32) = if self.dark {
    (28, 28, 30) // #1C1C1E
  } else {
    (247, 245, 240) // #F7F5F0
  }
  let (pat_r, pat_g, pat_b, pat_a) : (Double, Double, Double, Double) = if self.dark {
    (242.0, 242.0, 244.0, 0.16)
  } else {
    (28.0, 28.0, 30.0, 0.2)
  }
  let br = bg_r.to_byte()
  let bg = bg_g.to_byte()
  let bb = bg_b.to_byte()
  let total = self.view_w * self.view_h
  for i in 0..<total {
    let off = i * 4
    self.bg_cache[off] = br
    self.bg_cache[off + 1] = bg
    self.bg_cache[off + 2] = bb
    self.bg_cache[off + 3] = b'\xFF'
  }
  if self.paper == PaperStyle::Plain {
    self.bg_dirty = false
    return
  }

  let zoom = self.camera.zoom
  let mut step_world = 24.0
  // Keep screen spacing visually comfortable when zoomed far out/in
  while step_world * zoom < 10.0 {
    step_world = step_world * 2.0
  }
  while step_world * zoom > 96.0 {
    step_world = step_world * 0.5
  }
  let step_screen = step_world * zoom
  let vw = self.view_w.to_double()
  let vh = self.view_h.to_double()
  let origin_x = vw * 0.5 + self.camera.pan_x
  let origin_y = vh * 0.5 + self.camera.pan_y

  let blend_bg = fn(px : Int32, py : Int32, cov : Double) -> Unit {
    if px < 0 || px >= self.view_w || py < 0 || py >= self.view_h {
      return
    }
    let a = pat_a * cov
    if a <= 0.002 {
      return
    }
    let off = (py * self.view_w + px) * 4
    let r = bg_r.to_double() * (1.0 - a) + pat_r * a
    let g = bg_g.to_double() * (1.0 - a) + pat_g * a
    let b = bg_b.to_double() * (1.0 - a) + pat_b * a
    self.bg_cache[off] = clamp_i32((r + 0.5).to_int(), 0, 255).to_byte()
    self.bg_cache[off + 1] = clamp_i32((g + 0.5).to_int(), 0, 255).to_byte()
    self.bg_cache[off + 2] = clamp_i32((b + 0.5).to_int(), 0, 255).to_byte()
  }

  let start_kx = ((0.0 - origin_x) / step_screen).floor().to_int() - 1
  let end_kx = ((vw - origin_x) / step_screen).ceil().to_int() + 1
  let start_ky = ((0.0 - origin_y) / step_screen).floor().to_int() - 1
  let end_ky = ((vh - origin_y) / step_screen).ceil().to_int() + 1

  match self.paper {
    Plain => ()
    Dots => {
      // Crisp 1.1px-radius anti-aliased dots matching `draw.png`
      let dot_r = clamp_d(0.95 + zoom * 0.35, 0.85, 1.8)
      for ky in start_ky..<=end_ky {
        let sy = origin_y + ky.to_double() * step_screen
        let iy = sy.floor().to_int()
        for kx in start_kx..<=end_kx {
          let sx = origin_x + kx.to_double() * step_screen
          let ix = sx.floor().to_int()
          for oy in -1..<=2 {
            let py = iy + oy
            if py < 0 || py >= self.view_h {
              continue
            }
            let ddy = py.to_double() + 0.5 - sy
            for ox in -1..<=2 {
              let px = ix + ox
              if px < 0 || px >= self.view_w {
                continue
              }
              let ddx = px.to_double() + 0.5 - sx
              let dist = (ddx * ddx + ddy * ddy).sqrt()
              let cov = clamp_d(dot_r + 0.55 - dist, 0.0, 1.0)
              if cov > 0.01 {
                blend_bg(px, py, cov)
              }
            }
          }
        }
      }
    }
    Lines =>
      for ky in start_ky..<=end_ky {
        let py = (origin_y + ky.to_double() * step_screen + 0.5).to_int()
        if py >= 0 && py < self.view_h {
          for px in 0..<self.view_w {
            blend_bg(px, py, 0.65)
          }
        }
      }
    Squares => {
      for ky in start_ky..<=end_ky {
        let py = (origin_y + ky.to_double() * step_screen + 0.5).to_int()
        if py >= 0 && py < self.view_h {
          for px in 0..<self.view_w {
            blend_bg(px, py, 0.55)
          }
        }
      }
      for kx in start_kx..<=end_kx {
        let px = (origin_x + kx.to_double() * step_screen + 0.5).to_int()
        if px >= 0 && px < self.view_w {
          for py in 0..<self.view_h {
            blend_bg(px, py, 0.55)
          }
        }
      }
    }
  }
  self.bg_dirty = false
}

///|
/// Recomposite only the screen region affected by document rectangle `(dx0, dy0, dx1, dy1)`.
pub fn DrawEngine::composite_doc_rect(
  self : DrawEngine,
  dx0 : Int32,
  dy0 : Int32,
  dx1 : Int32,
  dy1 : Int32,
) -> Unit {
  if self.bg_dirty {
    self.rebuild_bg_cache()
  }
  let vw = self.view_w.to_double()
  let vh = self.view_h.to_double()
  let half_dw = DOC_W.to_double() * 0.5
  let half_dh = DOC_H.to_double() * 0.5
  let (sx0, sy0) = self.camera.world_to_screen(
    dx0.to_double() - half_dw,
    dy0.to_double() - half_dh,
    vw,
    vh,
  )
  let (sx1, sy1) = self.camera.world_to_screen(
    dx1.to_double() - half_dw,
    dy1.to_double() - half_dh,
    vw,
    vh,
  )
  self.composite_region(
    sx0.floor().to_int() - 2,
    sy0.floor().to_int() - 2,
    sx1.ceil().to_int() + 2,
    sy1.ceil().to_int() + 2,
  )
}

///|
/// Recomposite the entire viewport buffer (e.g. after camera pan/zoom, layer/theme change).
pub fn DrawEngine::composite_full(self : DrawEngine) -> Unit {
  if self.bg_dirty {
    self.rebuild_bg_cache()
  }
  self.composite_region(0, 0, self.view_w, self.view_h)
  self.full_dirty = false
}

///|
/// Fast dirty-rect viewport compositor with cached paper grid, multi-layer blend modes,
/// symmetry axes, and live preview overlays.
pub fn DrawEngine::composite_region(
  self : DrawEngine,
  raw_x0 : Int32,
  raw_y0 : Int32,
  raw_x1 : Int32,
  raw_y1 : Int32,
) -> Unit {
  let x0 = clamp_i32(raw_x0, 0, self.view_w)
  let y0 = clamp_i32(raw_y0, 0, self.view_h)
  let x1 = clamp_i32(raw_x1, 0, self.view_w)
  let y1 = clamp_i32(raw_y1, 0, self.view_h)
  if x0 >= x1 || y0 >= y1 {
    return
  }

  let vw = self.view_w.to_double()
  let vh = self.view_h.to_double()
  let inv_zoom = 1.0 / self.camera.zoom
  let half_vw = vw * 0.5 + self.camera.pan_x
  let half_vh = vh * 0.5 + self.camera.pan_y
  let half_dw = DOC_W.to_double() * 0.5
  let half_dh = DOC_H.to_double() * 0.5

  // Collect visible layers once
  let vis : Array[PaintLayer] = []
  for l in self.layers {
    if l.visible && l.opacity > 0.001 {
      vis.push(l)
    }
  }
  let vis_len = vis.length()

  for py in y0..<y1 {
    let wy = (py.to_double() + 0.5 - half_vh) * inv_zoom
    let dy = wy + half_dh
    let iy = dy.floor().to_int()
    let row_off = py * self.view_w
    let in_y = iy >= 0 && iy < DOC_H
    let doc_row = iy * DOC_W

    for px in x0..<x1 {
      let voff = (row_off + px) * 4
      let mut cr = self.bg_cache[voff].to_int().to_double() / 255.0
      let mut cg = self.bg_cache[voff + 1].to_int().to_double() / 255.0
      let mut cb = self.bg_cache[voff + 2].to_int().to_double() / 255.0

      if in_y && vis_len > 0 {
        let wx = (px.to_double() + 0.5 - half_vw) * inv_zoom
        let dx = wx + half_dw
        let ix = dx.floor().to_int()
        if ix >= 0 && ix < DOC_W {
          let loff = (doc_row + ix) * 4
          for li in 0..<vis_len {
            let layer = vis[li]
            let raw_a = layer.pixels[loff + 3].to_int()
            if raw_a == 0 {
              continue
            }
            let a = raw_a.to_double() / 255.0 * layer.opacity
            let sr = layer.pixels[loff].to_int().to_double() / 255.0
            let sg = layer.pixels[loff + 1].to_int().to_double() / 255.0
            let sb = layer.pixels[loff + 2].to_int().to_double() / 255.0
            let (br, bg, bb) = match layer.blend_mode {
              Normal => (sr, sg, sb)
              _ =>
                (
                  apply_blend_ch(layer.blend_mode, sr, cr),
                  apply_blend_ch(layer.blend_mode, sg, cg),
                  apply_blend_ch(layer.blend_mode, sb, cb),
                )
            }
            cr = cr * (1.0 - a) + br * a
            cg = cg * (1.0 - a) + bg * a
            cb = cb * (1.0 - a) + bb * a
          }
        }
      }

      self.view_buf[voff] = clamp_i32((cr * 255.0 + 0.5).to_int(), 0, 255).to_byte()
      self.view_buf[voff + 1] = clamp_i32((cg * 255.0 + 0.5).to_int(), 0, 255).to_byte()
      self.view_buf[voff + 2] = clamp_i32((cb * 255.0 + 0.5).to_int(), 0, 255).to_byte()
      self.view_buf[voff + 3] = b'\xFF'
    }
  }

  // Draw lightweight screen-space overlays (symmetry axes, selection box, drag preview)
  self.draw_screen_overlays()
}

///|
fn DrawEngine::plot_overlay_px(
  self : DrawEngine,
  px : Int32,
  py : Int32,
  r : Int32,
  g : Int32,
  b : Int32,
  a : Double,
) -> Unit {
  if px < 0 || px >= self.view_w || py < 0 || py >= self.view_h {
    return
  }
  let off = (py * self.view_w + px) * 4
  let inv = 1.0 - a
  let nr = self.view_buf[off].to_int().to_double() * inv + r.to_double() * a
  let ng = self.view_buf[off + 1].to_int().to_double() * inv + g.to_double() * a
  let nb = self.view_buf[off + 2].to_int().to_double() * inv + b.to_double() * a
  self.view_buf[off] = clamp_i32((nr + 0.5).to_int(), 0, 255).to_byte()
  self.view_buf[off + 1] = clamp_i32((ng + 0.5).to_int(), 0, 255).to_byte()
  self.view_buf[off + 2] = clamp_i32((nb + 0.5).to_int(), 0, 255).to_byte()
}

///|
fn DrawEngine::draw_overlay_line(
  self : DrawEngine,
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
  r : Int32,
  g : Int32,
  b : Int32,
  a : Double,
  dashed~ : Bool = false,
) -> Unit {
  let dist = ((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0)).sqrt()
  let steps = clamp_i32(dist.ceil().to_int(), 1, 2400)
  for i in 0..<=steps {
    if dashed && i / 6 % 2 == 1 {
      continue
    }
    let t = i.to_double() / steps.to_double()
    let px = (x0 + (x1 - x0) * t + 0.5).to_int()
    let py = (y0 + (y1 - y0) * t + 0.5).to_int()
    self.plot_overlay_px(px, py, r, g, b, a)
  }
}

///|
fn DrawEngine::draw_screen_overlays(self : DrawEngine) -> Unit {
  let vw = self.view_w.to_double()
  let vh = self.view_h.to_double()

  // 1. Symmetry axes in subtle accent blue (`#3B82F6`)
  match self.symmetry {
    Off => ()
    Mirror => {
      let (sx, _) = self.camera.world_to_screen(
        self.sym_cx,
        self.sym_cy,
        vw,
        vh,
      )
      self.draw_overlay_line(sx, 0.0, sx, vh, 59, 130, 246, 0.65, dashed=true)
    }
    Radial(segments~, ..) => {
      let (cx, cy) = self.camera.world_to_screen(
        self.sym_cx,
        self.sym_cy,
        vw,
        vh,
      )
      let segs = clamp_i32(segments, 2, 12)
      let step = 6.283185307179586 / segs.to_double()
      for k in 0..<segs {
        let ang = step * k.to_double() - 1.5707963267948966
        let ex = cx + @math.cos(ang) * 900.0
        let ey = cy + @math.sin(ang) * 900.0
        self.draw_overlay_line(cx, cy, ex, ey, 59, 130, 246, 0.55, dashed=true)
      }
    }
  }

  // 2. Selection bounding box
  if self.selection_bounds is Some((wx0, wy0, wx1, wy1)) {
    let (sx0, sy0) = self.camera.world_to_screen(wx0, wy0, vw, vh)
    let (sx1, sy1) = self.camera.world_to_screen(wx1, wy1, vw, vh)
    self.draw_overlay_line(sx0, sy0, sx1, sy0, 59, 130, 246, 0.9, dashed=true)
    self.draw_overlay_line(sx1, sy0, sx1, sy1, 59, 130, 246, 0.9, dashed=true)
    self.draw_overlay_line(sx1, sy1, sx0, sy1, 59, 130, 246, 0.9, dashed=true)
    self.draw_overlay_line(sx0, sy1, sx0, sy0, 59, 130, 246, 0.9, dashed=true)
  }

  // 3. Active shape or lasso preview
  match self.preview {
    None => ()
    ShapeDrag(kind~, x0~, y0~, x1~, y1~, color~, ..) => {
      let (sx0, sy0) = self.camera.world_to_screen(x0, y0, vw, vh)
      let (sx1, sy1) = self.camera.world_to_screen(x1, y1, vw, vh)
      match kind {
        Line | Arrow =>
          self.draw_overlay_line(
            sx0,
            sy0,
            sx1,
            sy1,
            color.0,
            color.1,
            color.2,
            0.85,
          )
        Rect => {
          self.draw_overlay_line(
            sx0,
            sy0,
            sx1,
            sy0,
            color.0,
            color.1,
            color.2,
            0.85,
          )
          self.draw_overlay_line(
            sx1,
            sy0,
            sx1,
            sy1,
            color.0,
            color.1,
            color.2,
            0.85,
          )
          self.draw_overlay_line(
            sx1,
            sy1,
            sx0,
            sy1,
            color.0,
            color.1,
            color.2,
            0.85,
          )
          self.draw_overlay_line(
            sx0,
            sy1,
            sx0,
            sy0,
            color.0,
            color.1,
            color.2,
            0.85,
          )
        }
        Ellipse => {
          let cx = (sx0 + sx1) * 0.5
          let cy = (sy0 + sy1) * 0.5
          let rx = (sx1 - sx0).abs() * 0.5
          let ry = (sy1 - sy0).abs() * 0.5
          let segs = 36
          let mut px = cx + rx
          let mut py = cy
          for i in 1..<=segs {
            let ang = 6.283185307179586 * i.to_double() / segs.to_double()
            let nx = cx + @math.cos(ang) * rx
            let ny = cy + @math.sin(ang) * ry
            self.draw_overlay_line(
              px,
              py,
              nx,
              ny,
              color.0,
              color.1,
              color.2,
              0.85,
            )
            px = nx
            py = ny
          }
        }
      }
    }
    LassoPath(points~, is_fill~) =>
      if points.length() >= 2 {
        let (r, g, b) = if is_fill { (160, 107, 255) } else { (59, 130, 246) }
        for i in 1..<points.length() {
          let (sx0, sy0) = self.camera.world_to_screen(
            points[i - 1].0,
            points[i - 1].1,
            vw,
            vh,
          )
          let (sx1, sy1) = self.camera.world_to_screen(
            points[i].0,
            points[i].1,
            vw,
            vh,
          )
          self.draw_overlay_line(sx0, sy0, sx1, sy1, r, g, b, 0.9, dashed=true)
        }
      }
  }
}

///|
/// Return viewport RGBA8 bytes for uploading to `streaming_surface`.
pub fn DrawEngine::viewport_rgba_bytes(self : DrawEngine) -> Bytes {
  Bytes::from_array(self.view_buf)
}

///|
/// Render a 216x144 Navigator minimap thumbnail of the full document + `#3B82F6` viewport rectangle.
pub fn DrawEngine::render_navigator_rgba(self : DrawEngine) -> Bytes {
  let out = FixedArray::make(NAV_W * NAV_H * 4, b'\x00')
  let (bg_r, bg_g, bg_b) : (Double, Double, Double) = if self.dark {
    (28.0 / 255.0, 28.0 / 255.0, 30.0 / 255.0)
  } else {
    (247.0 / 255.0, 245.0 / 255.0, 240.0 / 255.0)
  }
  let vis : Array[PaintLayer] = []
  for l in self.layers {
    if l.visible && l.opacity > 0.001 {
      vis.push(l)
    }
  }
  for ny in 0..<NAV_H {
    let dy = clamp_i32(ny * DOC_H / NAV_H, 0, DOC_H - 1)
    let doc_row = dy * DOC_W
    for nx in 0..<NAV_W {
      let dx = clamp_i32(nx * DOC_W / NAV_W, 0, DOC_W - 1)
      let loff = (doc_row + dx) * 4
      let mut cr = bg_r
      let mut cg = bg_g
      let mut cb = bg_b
      for layer in vis {
        let raw_a = layer.pixels[loff + 3].to_int()
        if raw_a == 0 {
          continue
        }
        let a = raw_a.to_double() / 255.0 * layer.opacity
        let sr = layer.pixels[loff].to_int().to_double() / 255.0
        let sg = layer.pixels[loff + 1].to_int().to_double() / 255.0
        let sb = layer.pixels[loff + 2].to_int().to_double() / 255.0
        cr = cr * (1.0 - a) + sr * a
        cg = cg * (1.0 - a) + sg * a
        cb = cb * (1.0 - a) + sb * a
      }
      let off = (ny * NAV_W + nx) * 4
      out[off] = clamp_i32((cr * 255.0 + 0.5).to_int(), 0, 255).to_byte()
      out[off + 1] = clamp_i32((cg * 255.0 + 0.5).to_int(), 0, 255).to_byte()
      out[off + 2] = clamp_i32((cb * 255.0 + 0.5).to_int(), 0, 255).to_byte()
      out[off + 3] = b'\xFF'
    }
  }
  // Draw `#3B82F6` viewport frame rectangle onto the minimap
  let vw = self.view_w.to_double()
  let vh = self.view_h.to_double()
  let (tl_x, tl_y) = self.camera.screen_to_world(0.0, 0.0, vw, vh)
  let (br_x, br_y) = self.camera.screen_to_world(vw, vh, vw, vh)
  let rx0 = clamp_i32(
    (world_to_doc_x(tl_x) * NAV_W.to_double() / DOC_W.to_double()).to_int(),
    1,
    NAV_W - 3,
  )
  let ry0 = clamp_i32(
    (world_to_doc_y(tl_y) * NAV_H.to_double() / DOC_H.to_double()).to_int(),
    1,
    NAV_H - 3,
  )
  let rx1 = clamp_i32(
    (world_to_doc_x(br_x) * NAV_W.to_double() / DOC_W.to_double()).to_int(),
    rx0 + 2,
    NAV_W - 2,
  )
  let ry1 = clamp_i32(
    (world_to_doc_y(br_y) * NAV_H.to_double() / DOC_H.to_double()).to_int(),
    ry0 + 2,
    NAV_H - 2,
  )
  let paint_blue = fn(px : Int32, py : Int32) -> Unit {
    if px >= 0 && px < NAV_W && py >= 0 && py < NAV_H {
      let off = (py * NAV_W + px) * 4
      out[off] = b'\x3B'
      out[off + 1] = b'\x82'
      out[off + 2] = b'\xF6'
      out[off + 3] = b'\xFF'
    }
  }
  for x in rx0..<=rx1 {
    paint_blue(x, ry0)
    paint_blue(x, ry0 + 1)
    paint_blue(x, ry1)
    paint_blue(x, ry1 - 1)
  }
  for y in ry0..<=ry1 {
    paint_blue(rx0, y)
    paint_blue(rx0 + 1, y)
    paint_blue(rx1, y)
    paint_blue(rx1 - 1, y)
  }
  Bytes::from_array(out)
}

///|
/// Encode the composited document artwork as a PNG byte buffer (with optional transparent background).
pub fn DrawEngine::export_png_bytes(
  self : DrawEngine,
  transparent~ : Bool = false,
) -> Bytes {
  let out = FixedArray::make(DOC_W * DOC_H * 4, b'\x00')
  let (bg_r, bg_g, bg_b) : (Double, Double, Double) = if self.dark {
    (28.0 / 255.0, 28.0 / 255.0, 30.0 / 255.0)
  } else {
    (247.0 / 255.0, 245.0 / 255.0, 240.0 / 255.0)
  }
  let vis : Array[PaintLayer] = []
  for l in self.layers {
    if l.visible && l.opacity > 0.001 {
      vis.push(l)
    }
  }
  for i in 0..<(DOC_W * DOC_H) {
    let off = i * 4
    let mut cr = if transparent { 0.0 } else { bg_r }
    let mut cg = if transparent { 0.0 } else { bg_g }
    let mut cb = if transparent { 0.0 } else { bg_b }
    let mut ca = if transparent { 0.0 } else { 1.0 }
    for layer in vis {
      let raw_a = layer.pixels[off + 3].to_int()
      if raw_a == 0 {
        continue
      }
      let sa = raw_a.to_double() / 255.0 * layer.opacity
      let sr = layer.pixels[off].to_int().to_double() / 255.0
      let sg = layer.pixels[off + 1].to_int().to_double() / 255.0
      let sb = layer.pixels[off + 2].to_int().to_double() / 255.0
      let (br, bg, bb) = if ca > 0.001 {
        (
          apply_blend_ch(layer.blend_mode, sr, cr),
          apply_blend_ch(layer.blend_mode, sg, cg),
          apply_blend_ch(layer.blend_mode, sb, cb),
        )
      } else {
        (sr, sg, sb)
      }
      let next_a = sa + ca * (1.0 - sa)
      if next_a > 0.0001 {
        cr = (br * sa + cr * ca * (1.0 - sa)) / next_a
        cg = (bg * sa + cg * ca * (1.0 - sa)) / next_a
        cb = (bb * sa + cb * ca * (1.0 - sa)) / next_a
        ca = next_a
      }
    }
    out[off] = clamp_i32((cr * 255.0 + 0.5).to_int(), 0, 255).to_byte()
    out[off + 1] = clamp_i32((cg * 255.0 + 0.5).to_int(), 0, 255).to_byte()
    out[off + 2] = clamp_i32((cb * 255.0 + 0.5).to_int(), 0, 255).to_byte()
    out[off + 3] = clamp_i32((ca * 255.0 + 0.5).to_int(), 0, 255).to_byte()
  }
  let fb = @engine_core.Framebuffer::from_rgba_pixels(DOC_W, DOC_H, out)
  @engine_core.encode_png(fb)
}
