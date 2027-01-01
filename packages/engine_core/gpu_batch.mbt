///|
/// Byte stride of one packed `GpuQuad` instance (6 x `vec4<f32>` = 96 bytes, 16-byte aligned):
///   offset  0..15: rect   (x, y, width, height) in physical pixels
///   offset 16..31: clip   (x, y, width, height) in physical pixels
///   offset 32..47: color  (r, g, b, a) primary/start color in normalized 0.0..1.0
///   offset 48..63: uv     atlas UV (kinds 2,4) or (rot_rad, clip_r, param2, param3)
///   offset 64..79: params (radius, stroke_or_blur, kind, flags)
///   offset 80..95: aux    gradient end color (kinds 0,1) or (rot_rad, clip_r, 0, 0) (kinds 2,4)
pub const GPU_QUAD_STRIDE_BYTES : Int32 = 96

///|
pub const GPU_QUAD_KIND_FILL_RECT : Float = 0.0

///|
pub const GPU_QUAD_KIND_STROKE_RECT : Float = 1.0

///|
pub const GPU_QUAD_KIND_GLYPH : Float = 2.0

///|
pub const GPU_QUAD_KIND_BOX_SHADOW : Float = 3.0

///|
pub const GPU_QUAD_KIND_IMAGE_RGBA : Float = 4.0

///|
pub const GPU_QUAD_KIND_INSET_SHADOW : Float = 5.0

///|
pub const GPU_QUAD_KIND_OUTER_GLOW : Float = 6.0

///|
pub const GPU_QUAD_KIND_BACKDROP_EFFECT : Float = 7.0

///|
pub const GPU_QUAD_KIND_BEGIN_CONTENT : Float = 8.0

///|
pub const GPU_QUAD_KIND_END_CONTENT : Float = 9.0

///|
pub const GPU_QUAD_KIND_STREAMING_SURFACE : Float = 10.0

///|
pub const GPU_QUAD_KIND_EXTERNAL_TEXTURE : Float = 11.0

///|
pub const GPU_QUAD_KIND_CUSTOM_EFFECT : Float = 12.0

///|
pub const GPU_QUAD_FLAG_ADDITIVE : Float = 1.0

///|
pub const GPU_QUAD_FLAG_ROUNDED_CLIP : Float = 2.0

///|
pub const GPU_QUAD_FLAG_ROTATED : Float = 4.0

///|
/// Rectangular 8-bit grayscale glyph bitmap delta to upload into the R8 GPU Glyph Atlas texture.
#derive(Eq, Debug)
pub(all) struct GpuAtlasUpload {
  x : Int32
  y : Int32
  width : Int32
  height : Int32
  alpha : Bytes
}

///|
/// Rectangular premultiplied RGBA8 image tile delta to upload into the RGBA8 GPU Image Atlas texture.
#derive(Eq, Debug)
pub(all) struct GpuRgbaAtlasUpload {
  x : Int32
  y : Int32
  width : Int32
  height : Int32
  rgba : Bytes
}

///|
/// Independent high-frequency dynamic texture upload for a `StreamingSurface` (never enters `u_rgba_atlas`).
#derive(Eq, Debug)
pub(all) struct GpuStreamingUpload {
  surface_id : UInt32
  revision : UInt32
  width : Int32
  height : Int32
  rgba : Bytes
}

///|
/// Maximum disjoint scissor damage rectangles emitted per GPU frame.
pub const MAX_DAMAGE_RECTS : Int32 = 8

///|
/// Number of historical frames tracked in the swapchain damage `Ages` ring buffer.
pub const DAMAGE_HISTORY_AGES : Int32 = 4

///|
/// Integer physical-pixel scissor damage rectangle for partial GPU swapchain redraw.
#derive(Eq, Debug)
pub(all) struct DamageRect {
  x : Int32
  y : Int32
  width : Int32
  height : Int32
}

///|
/// Per-instance GPU draw descriptor for a `DisplayOp::DrawCustomEffect` (`Kind 12`) shader pass.
#derive(Eq, Debug)
pub(all) struct GpuCustomEffectDraw {
  node_id : UInt32
  effect_id : UInt32
  x : Float
  y : Float
  width : Float
  height : Float
  clip_x : Float
  clip_y : Float
  clip_w : Float
  clip_h : Float
  radius : Float
  bleed : Float
  scale : Float
  time_s : Float
  pointer_x : Float
  pointer_y : Float
  press : Float
  release : Float
  blur_px : Float
  needs_backdrop : Bool
  needs_history : Bool
  params : Array[Float]
  tex_ids : Array[UInt32]
}

///|
/// Compiled GPU 2D frame payload produced from a `DisplayList`, ready for any GPU API
/// (Direct3D 11, OpenGL 3.3 Core, OpenGL ES 3.0, or future Metal/WebGPU).
pub(all) struct GpuFrameBatch {
  phys_width : Int32
  phys_height : Int32
  bg : @ui_protocol.Color
  quad_bytes : FixedArray[Byte]
  quad_count : Int32
  damage_rects : Array[DamageRect]
  is_full_damage : Bool
  has_offscreen_passes : Bool
  atlas_width : Int32
  atlas_height : Int32
  atlas_reset : Bool
  atlas_uploads : Array[GpuAtlasUpload]
  atlas_glyph_count : Int32
  rgba_atlas_width : Int32
  rgba_atlas_height : Int32
  rgba_atlas_reset : Bool
  rgba_atlas_uploads : Array[GpuRgbaAtlasUpload]
  rgba_atlas_image_count : Int32
  streaming_uploads : Array[GpuStreamingUpload]
  skipped_stale_external_textures : Int32
  custom_effect_defs : Array[GpuCustomEffectDef]
  custom_effect_textures : Array[GpuCustomEffectTexture]
  custom_effect_draws : Array[GpuCustomEffectDraw]
}

///|
priv struct AtlasShelf {
  y : Int32
  height : Int32
  mut cursor_x : Int32
  mut last_used_frame : UInt64
  keys : Array[String]
}

///|
priv struct AtlasGlyphSlot {
  shelf_idx : Int32
  width : Int32
  height : Int32
  bearing_x : Int32
  bearing_y : Int32
  u0 : Float
  v0 : Float
  u1 : Float
  v1 : Float
}

///|
priv struct AtlasImageSlot {
  shelf_idx : Int32
  x : Int32
  y : Int32
  width : Int32
  height : Int32
  revision : UInt32
  u0 : Float
  v0 : Float
  u1 : Float
  v1 : Float
}

///|
/// Stateful backend-agnostic GPU 2D scene compiler & shelf-packed LRU R8 glyph + RGBA8 image atlas planner.
/// Keeps persistent atlases and a geometrically-grown instance buffer so steady-state
/// 120Hz frames perform 0 atlas uploads and 0 instance buffer reallocations, and evicts only the
/// coldest shelf on overflow instead of full-page clears.
pub struct GpuSceneCompiler {
  atlas_width : Int32
  atlas_height : Int32
  rgba_atlas_width : Int32
  rgba_atlas_height : Int32
  priv mut frame_seq : UInt64
  priv mut next_shelf_y : Int32
  priv shelves : Array[AtlasShelf]
  priv mut atlas_dirty_reset : Bool
  priv mut next_rgba_shelf_y : Int32
  priv rgba_shelves : Array[AtlasShelf]
  priv mut rgba_atlas_dirty_reset : Bool
  priv mut shelf_evictions : Int32
  priv mut rgba_shelf_evictions : Int32
  priv mut full_atlas_resets : Int32
  priv mut last_raster_epoch : Int32
  priv entries : Map[String, AtlasGlyphSlot]
  priv rgba_entries : Map[String, AtlasImageSlot]
  priv image_entries : Map[UInt64, AtlasImageSlot]
  priv streaming_revisions : Map[UInt32, UInt32]
  priv uploaded_effect_ids : Map[UInt32, Bool]
  priv uploaded_effect_tex_ids : Map[UInt32, Bool]
  priv text_cache : TextLayoutCache
  priv ascii_glyph_cache : Map[UInt64, FixedArray[AtlasGlyphSlot?]]
  priv unicode_glyph_cache : Map[UInt64, AtlasGlyphSlot]
  priv mut has_color_glyphs : Bool
  priv mut quad_buf : FixedArray[Byte]
  priv mut prev_quad_buf : FixedArray[Byte]
  priv mut prev_quad_count : Int32
  priv mut prev_phys_w : Int32
  priv mut prev_phys_h : Int32
  priv mut prev_bg : @ui_protocol.Color
  priv mut has_prev_frame : Bool
  priv damage_history : Array[Array[DamageRect]]
  priv mut damage_cursor : Int32
}

///|
/// Create a new GPU 2D scene compiler with an R8 glyph atlas and an RGBA8 image atlas.
pub fn GpuSceneCompiler::new(
  atlas_width~ : Int32 = 1024,
  atlas_height~ : Int32 = 1024,
  rgba_atlas_width~ : Int32 = 1024,
  rgba_atlas_height~ : Int32 = 1024,
) -> GpuSceneCompiler {
  let aw = if atlas_width < 256 { 256 } else { atlas_width }
  let ah = if atlas_height < 256 { 256 } else { atlas_height }
  let rw = if rgba_atlas_width < 256 { 256 } else { rgba_atlas_width }
  let rh = if rgba_atlas_height < 256 { 256 } else { rgba_atlas_height }
  {
    atlas_width: aw,
    atlas_height: ah,
    rgba_atlas_width: rw,
    rgba_atlas_height: rh,
    frame_seq: 0UL,
    next_shelf_y: 1,
    shelves: [],
    atlas_dirty_reset: true,
    next_rgba_shelf_y: 1,
    rgba_shelves: [],
    rgba_atlas_dirty_reset: true,
    shelf_evictions: 0,
    rgba_shelf_evictions: 0,
    full_atlas_resets: 0,
    last_raster_epoch: native_glyph_rasterizer_epoch(),
    entries: Map([]),
    rgba_entries: Map([]),
    image_entries: Map([]),
    streaming_revisions: Map([]),
    uploaded_effect_ids: Map([]),
    uploaded_effect_tex_ids: Map([]),
    text_cache: TextLayoutCache::new(max_entries=4096),
    ascii_glyph_cache: Map([]),
    unicode_glyph_cache: Map([]),
    has_color_glyphs: false,
    quad_buf: FixedArray::make(GPU_QUAD_STRIDE_BYTES * 256, b'\x00'),
    prev_quad_buf: FixedArray::make(0, b'\x00'),
    prev_quad_count: 0,
    prev_phys_w: 0,
    prev_phys_h: 0,
    prev_bg: @ui_protocol.Color::rgba(0, 0, 0, 0.0),
    has_prev_frame: false,
    damage_history: [[], [], [], []],
    damage_cursor: 0,
  }
}

///|
/// Clear the GPU glyph and RGBA image atlas caches and request fresh GPU texture resets on the next frame.
pub fn GpuSceneCompiler::reset_atlas(self : GpuSceneCompiler) -> Unit {
  self.entries.clear()
  self.shelves.clear()
  self.next_shelf_y = 1
  self.atlas_dirty_reset = true
  self.rgba_entries.clear()
  self.image_entries.clear()
  self.rgba_shelves.clear()
  self.next_rgba_shelf_y = 1
  self.rgba_atlas_dirty_reset = true
  self.streaming_revisions.clear()
  self.text_cache.clear()
  self.ascii_glyph_cache.clear()
  self.unicode_glyph_cache.clear()
  self.uploaded_effect_ids.clear()
  self.uploaded_effect_tex_ids.clear()
  self.has_color_glyphs = false
  self.has_prev_frame = false
}

///|
/// Number of per-shelf LRU evictions performed on the R8 glyph atlas (avoiding full-page resets).
pub fn GpuSceneCompiler::glyph_shelf_evictions(
  self : GpuSceneCompiler,
) -> Int32 {
  self.shelf_evictions
}

///|
/// Number of per-shelf LRU evictions performed on the RGBA8 atlas.
pub fn GpuSceneCompiler::rgba_shelf_evictions(self : GpuSceneCompiler) -> Int32 {
  self.rgba_shelf_evictions
}

///|
/// Number of emergency full-atlas resets triggered when no prior-frame shelf could be reclaimed.
pub fn GpuSceneCompiler::full_atlas_resets(self : GpuSceneCompiler) -> Int32 {
  self.full_atlas_resets
}

///|
/// Current number of cached glyph slots packed in the GPU glyph atlas.
pub fn GpuSceneCompiler::atlas_glyph_count(self : GpuSceneCompiler) -> Int32 {
  self.entries.length()
}

///|
/// Current number of cached RGBA8 image tiles packed in the GPU image atlas.
pub fn GpuSceneCompiler::rgba_atlas_image_count(
  self : GpuSceneCompiler,
) -> Int32 {
  self.rgba_entries.length()
}

///|
/// Current byte capacity of the reusable packed quad instance buffer.
pub fn GpuSceneCompiler::quad_buffer_capacity(self : GpuSceneCompiler) -> Int32 {
  self.quad_buf.length()
}

///|
fn write_f32_le_fixed(buf : FixedArray[Byte], off : Int32, v : Float) -> Unit {
  let bits = v.reinterpret_as_uint()
  buf[off] = (bits & 0xFFU).to_byte()
  buf[off + 1] = ((bits >> 8) & 0xFFU).to_byte()
  buf[off + 2] = ((bits >> 16) & 0xFFU).to_byte()
  buf[off + 3] = ((bits >> 24) & 0xFFU).to_byte()
}

///|
fn GpuSceneCompiler::ensure_quad_capacity(
  self : GpuSceneCompiler,
  quad_count : Int32,
) -> Unit {
  let needed = quad_count * GPU_QUAD_STRIDE_BYTES
  if self.quad_buf.length() >= needed {
    return
  }
  let mut new_cap = if self.quad_buf.length() > 0 {
    self.quad_buf.length()
  } else {
    GPU_QUAD_STRIDE_BYTES * 256
  }
  while new_cap < needed {
    new_cap = new_cap * 2
  }
  let next = FixedArray::make(new_cap, b'\x00')
  let old_len = self.quad_buf.length()
  if old_len > 0 {
    self.quad_buf.blit_to(next, len=old_len)
  }
  self.quad_buf = next
}

///|
fn GpuSceneCompiler::push_quad_ex(
  self : GpuSceneCompiler,
  index : Int32,
  rect : Rect,
  clip : Rect,
  color : @ui_protocol.Color,
  opacity : Float,
  u0 : Float,
  v0 : Float,
  u1 : Float,
  v1 : Float,
  radius : Float,
  stroke_width : Float,
  kind : Float,
  flags : Float,
  aux0 : Float,
  aux1 : Float,
  aux2 : Float,
  aux3 : Float,
  allow_zero_alpha : Bool,
) -> Int32 {
  let is_control = kind >= (7.5 : Float)
  if !is_control {
    let mut pad : Float = 0.0
    if kind >= (2.5 : Float) && kind < (3.5 : Float) {
      pad = Float::from_int(
        ((3.0 : Float) * max_f32((0.0 : Float), stroke_width) + (1.999 : Float)).to_int(),
      )
    } else if kind >= (5.5 : Float) && kind < (6.5 : Float) {
      pad = max_f32((0.0 : Float), v1) + (2.0 : Float)
    }
    let rot_pad : Float = if (flags.to_int() & 4) != 0 {
      (rect.width + rect.height) * (0.5 : Float) + (2.0 : Float)
    } else {
      0.0
    }
    let total_pad = pad + rot_pad
    let cull_rect : Rect = if total_pad > (0.0 : Float) {
      {
        x: rect.x - total_pad,
        y: rect.y - total_pad,
        width: rect.width + total_pad * (2.0 : Float),
        height: rect.height + total_pad * (2.0 : Float),
      }
    } else {
      rect
    }
    let visible = intersect_rect(cull_rect, clip)
    if visible.width <= (0.0 : Float) || visible.height <= (0.0 : Float) {
      return index
    }
  }
  let eff_alpha = clamp_f32(
    opacity * (Float::from_int(color.a.to_int()) / (255.0 : Float)),
    0.0,
    1.0,
  )
  if !allow_zero_alpha && !is_control && eff_alpha <= (0.001 : Float) {
    return index
  }
  let next_count = index + 1
  self.ensure_quad_capacity(next_count)
  let base = index * GPU_QUAD_STRIDE_BYTES
  // a_rect
  write_f32_le_fixed(self.quad_buf, base + 0, rect.x)
  write_f32_le_fixed(self.quad_buf, base + 4, rect.y)
  write_f32_le_fixed(self.quad_buf, base + 8, rect.width)
  write_f32_le_fixed(self.quad_buf, base + 12, rect.height)
  // a_clip
  write_f32_le_fixed(self.quad_buf, base + 16, clip.x)
  write_f32_le_fixed(self.quad_buf, base + 20, clip.y)
  write_f32_le_fixed(self.quad_buf, base + 24, clip.width)
  write_f32_le_fixed(self.quad_buf, base + 28, clip.height)
  // a_color
  write_f32_le_fixed(
    self.quad_buf,
    base + 32,
    Float::from_int(color.r.to_int()) / (255.0 : Float),
  )
  write_f32_le_fixed(
    self.quad_buf,
    base + 36,
    Float::from_int(color.g.to_int()) / (255.0 : Float),
  )
  write_f32_le_fixed(
    self.quad_buf,
    base + 40,
    Float::from_int(color.b.to_int()) / (255.0 : Float),
  )
  write_f32_le_fixed(self.quad_buf, base + 44, eff_alpha)
  // a_uv
  write_f32_le_fixed(self.quad_buf, base + 48, u0)
  write_f32_le_fixed(self.quad_buf, base + 52, v0)
  write_f32_le_fixed(self.quad_buf, base + 56, u1)
  write_f32_le_fixed(self.quad_buf, base + 60, v1)
  // a_params
  write_f32_le_fixed(self.quad_buf, base + 64, radius)
  write_f32_le_fixed(self.quad_buf, base + 68, stroke_width)
  write_f32_le_fixed(self.quad_buf, base + 72, kind)
  write_f32_le_fixed(self.quad_buf, base + 76, flags)
  // a_aux
  write_f32_le_fixed(self.quad_buf, base + 80, aux0)
  write_f32_le_fixed(self.quad_buf, base + 84, aux1)
  write_f32_le_fixed(self.quad_buf, base + 88, aux2)
  write_f32_le_fixed(self.quad_buf, base + 92, aux3)
  next_count
}

///|
fn rasterize_fallback_5x7_glyph(
  ch : Char,
  scale : Int32,
  base_y_pad : Int32,
) -> RasterizedGlyph {
  let gw = 5 * scale
  let gh = 7 * scale
  let rows = glyph_5x7(ch)
  let buf = FixedArray::make(gw * gh, b'\x00')
  for row in 0..<7 {
    let bits = rows[row]
    if bits == 0 {
      continue
    }
    for col in 0..<5 {
      if ((bits >> (4 - col)) & 1) != 0 {
        for sy in 0..<scale {
          let py = row * scale + sy
          let row_off = py * gw
          for sx in 0..<scale {
            let px = col * scale + sx
            buf[row_off + px] = b'\xFF'
          }
        }
      }
    }
  }
  {
    width: gw,
    height: gh,
    bearing_x: 0,
    bearing_y: base_y_pad,
    advance: Float::from_int(gw + scale),
    alpha: Bytes::from_array(buf),
  }
}

///|
fn quantize_shelf_height(h : Int32) -> Int32 {
  if h <= 16 {
    16
  } else if h <= 24 {
    24
  } else if h <= 32 {
    32
  } else if h <= 48 {
    48
  } else if h <= 64 {
    64
  } else {
    (h + 15) / 16 * 16
  }
}

///|
fn GpuSceneCompiler::alloc_atlas_slot(
  self : GpuSceneCompiler,
  key : String,
  glyph : RasterizedGlyph,
  uploads : Array[GpuAtlasUpload],
  atlas_reset_flag : Ref[Bool],
) -> AtlasGlyphSlot {
  let gw = glyph.width
  let gh = glyph.height
  if gw <= 0 || gh <= 0 || glyph.alpha.length() < gw * gh {
    let empty : AtlasGlyphSlot = {
      shelf_idx: -1,
      width: 0,
      height: 0,
      bearing_x: glyph.bearing_x,
      bearing_y: glyph.bearing_y,
      u0: 0.0,
      v0: 0.0,
      u1: 0.0,
      v1: 0.0,
    }
    self.entries[key] = empty
    return empty
  }
  // 1px gutter prevents edge texel bleed across neighboring glyphs.
  let pad_w = gw + 1
  let shelf_h = quantize_shelf_height(gh)
  let pad_h = shelf_h + 1
  if pad_w > self.atlas_width - 1 || pad_h > self.atlas_height - 1 {
    return {
      shelf_idx: -1,
      width: 0,
      height: 0,
      bearing_x: glyph.bearing_x,
      bearing_y: glyph.bearing_y,
      u0: 0.0,
      v0: 0.0,
      u1: 0.0,
      v1: 0.0,
    }
  }
  // 1) Best-fit existing shelf with free horizontal space.
  let mut chosen_idx = -1
  let mut best_waste = 1_000_000
  for i in 0..<self.shelves.length() {
    let sh = self.shelves[i]
    if sh.height >= gh && sh.cursor_x + pad_w <= self.atlas_width {
      let waste = sh.height - gh
      if waste <= 24 && waste < best_waste {
        best_waste = waste
        chosen_idx = i
      }
    }
  }
  // 2) Allocate a new shelf if vertical space remains.
  if chosen_idx < 0 && self.next_shelf_y + pad_h <= self.atlas_height {
    let sh : AtlasShelf = {
      y: self.next_shelf_y,
      height: shelf_h,
      cursor_x: 1,
      last_used_frame: self.frame_seq,
      keys: [],
    }
    chosen_idx = self.shelves.length()
    self.shelves.push(sh)
    self.next_shelf_y = self.next_shelf_y + pad_h
  }
  // 3) Shelf LRU eviction: reclaim the coldest prior-frame shelf tall enough for `gh`.
  if chosen_idx < 0 {
    let mut victim_idx = -1
    let mut oldest_frame : UInt64 = self.frame_seq
    for i in 0..<self.shelves.length() {
      let sh = self.shelves[i]
      if sh.height >= gh && sh.last_used_frame < oldest_frame {
        oldest_frame = sh.last_used_frame
        victim_idx = i
      }
    }
    if victim_idx >= 0 {
      let victim = self.shelves[victim_idx]
      for old_k in victim.keys {
        self.entries.remove(old_k)
      }
      self.ascii_glyph_cache.clear()
      self.unicode_glyph_cache.clear()
      victim.keys.clear()
      victim.cursor_x = 1
      victim.last_used_frame = self.frame_seq
      self.shelf_evictions = self.shelf_evictions + 1
      chosen_idx = victim_idx
    } else {
      // Extreme fallback: every shelf was touched in the current frame -> reset page.
      self.entries.clear()
      self.ascii_glyph_cache.clear()
      self.unicode_glyph_cache.clear()
      self.shelves.clear()
      uploads.clear()
      self.next_shelf_y = 1
      self.full_atlas_resets = self.full_atlas_resets + 1
      atlas_reset_flag.val = true
      let sh : AtlasShelf = {
        y: self.next_shelf_y,
        height: shelf_h,
        cursor_x: 1,
        last_used_frame: self.frame_seq,
        keys: [],
      }
      chosen_idx = 0
      self.shelves.push(sh)
      self.next_shelf_y = self.next_shelf_y + pad_h
    }
  }
  let shelf = self.shelves[chosen_idx]
  let x = shelf.cursor_x
  let y = shelf.y
  shelf.cursor_x = shelf.cursor_x + pad_w
  shelf.last_used_frame = self.frame_seq
  shelf.keys.push(key)
  let aw_f = Float::from_int(self.atlas_width)
  let ah_f = Float::from_int(self.atlas_height)
  let slot : AtlasGlyphSlot = {
    shelf_idx: chosen_idx,
    width: gw,
    height: gh,
    bearing_x: glyph.bearing_x,
    bearing_y: glyph.bearing_y,
    u0: Float::from_int(x) / aw_f,
    v0: Float::from_int(y) / ah_f,
    u1: Float::from_int(x + gw) / aw_f,
    v1: Float::from_int(y + gh) / ah_f,
  }
  self.entries[key] = slot
  uploads.push({ x, y, width: gw, height: gh, alpha: glyph.alpha, })
  slot
}

///|
fn premultiply_rgba_bytes(width : Int32, height : Int32, rgba : Bytes) -> Bytes {
  let pixel_count = width * height
  let out = FixedArray::make(pixel_count * 4, b'\x00')
  for i in 0..<pixel_count {
    let off = i * 4
    let a = rgba[off + 3].to_int()
    if a == 255 {
      out[off + 0] = rgba[off + 0]
      out[off + 1] = rgba[off + 1]
      out[off + 2] = rgba[off + 2]
      out[off + 3] = b'\xFF'
    } else if a > 0 {
      out[off + 0] = div255_round(rgba[off + 0].to_int() * a).to_byte()
      out[off + 1] = div255_round(rgba[off + 1].to_int() * a).to_byte()
      out[off + 2] = div255_round(rgba[off + 2].to_int() * a).to_byte()
      out[off + 3] = a.to_byte()
    }
  }
  Bytes::from_array(out)
}

///|
fn GpuSceneCompiler::alloc_rgba_slot(
  self : GpuSceneCompiler,
  key : String,
  revision : UInt32,
  img_w : Int32,
  img_h : Int32,
  rgba : Bytes,
  uploads : Array[GpuRgbaAtlasUpload],
  atlas_reset_flag : Ref[Bool],
) -> AtlasImageSlot {
  if img_w <= 0 || img_h <= 0 || rgba.length() < img_w * img_h * 4 {
    return {
      shelf_idx: -1,
      x: 0,
      y: 0,
      width: 0,
      height: 0,
      revision: 0U,
      u0: 0.0,
      v0: 0.0,
      u1: 0.0,
      v1: 0.0,
    }
  }
  if self.rgba_atlas_dirty_reset {
    self.rgba_atlas_dirty_reset = false
    atlas_reset_flag.val = true
  }
  let pad_w = img_w + 1
  let shelf_h = quantize_shelf_height(img_h)
  let pad_h = shelf_h + 1
  if pad_w > self.rgba_atlas_width - 1 || pad_h > self.rgba_atlas_height - 1 {
    return {
      shelf_idx: -1,
      x: 0,
      y: 0,
      width: 0,
      height: 0,
      revision: 0U,
      u0: 0.0,
      v0: 0.0,
      u1: 0.0,
      v1: 0.0,
    }
  }
  // 1) Best-fit existing RGBA shelf.
  let mut chosen_idx = -1
  let mut best_waste = 1_000_000
  for i in 0..<self.rgba_shelves.length() {
    let sh = self.rgba_shelves[i]
    if sh.height >= img_h && sh.cursor_x + pad_w <= self.rgba_atlas_width {
      let waste = sh.height - img_h
      if waste <= 32 && waste < best_waste {
        best_waste = waste
        chosen_idx = i
      }
    }
  }
  // 2) Allocate new shelf if space permits.
  if chosen_idx < 0 && self.next_rgba_shelf_y + pad_h <= self.rgba_atlas_height {
    let sh : AtlasShelf = {
      y: self.next_rgba_shelf_y,
      height: shelf_h,
      cursor_x: 1,
      last_used_frame: self.frame_seq,
      keys: [],
    }
    chosen_idx = self.rgba_shelves.length()
    self.rgba_shelves.push(sh)
    self.next_rgba_shelf_y = self.next_rgba_shelf_y + pad_h
  }
  // 3) Evict coldest prior-frame RGBA shelf tall enough for `img_h`.
  if chosen_idx < 0 {
    let mut victim_idx = -1
    let mut oldest_frame : UInt64 = self.frame_seq
    for i in 0..<self.rgba_shelves.length() {
      let sh = self.rgba_shelves[i]
      if sh.height >= img_h && sh.last_used_frame < oldest_frame {
        oldest_frame = sh.last_used_frame
        victim_idx = i
      }
    }
    if victim_idx >= 0 {
      let victim = self.rgba_shelves[victim_idx]
      for old_k in victim.keys {
        self.rgba_entries.remove(old_k)
      }
      self.image_entries.clear()
      victim.keys.clear()
      victim.cursor_x = 1
      victim.last_used_frame = self.frame_seq
      self.rgba_shelf_evictions = self.rgba_shelf_evictions + 1
      chosen_idx = victim_idx
    } else {
      self.rgba_entries.clear()
      self.image_entries.clear()
      self.rgba_shelves.clear()
      uploads.clear()
      self.next_rgba_shelf_y = 1
      atlas_reset_flag.val = true
      let sh : AtlasShelf = {
        y: self.next_rgba_shelf_y,
        height: shelf_h,
        cursor_x: 1,
        last_used_frame: self.frame_seq,
        keys: [],
      }
      chosen_idx = 0
      self.rgba_shelves.push(sh)
      self.next_rgba_shelf_y = self.next_rgba_shelf_y + pad_h
    }
  }
  let shelf = self.rgba_shelves[chosen_idx]
  let x = shelf.cursor_x
  let y = shelf.y
  shelf.cursor_x = shelf.cursor_x + pad_w
  shelf.last_used_frame = self.frame_seq
  shelf.keys.push(key)
  let aw_f = Float::from_int(self.rgba_atlas_width)
  let ah_f = Float::from_int(self.rgba_atlas_height)
  // Half-texel inset avoids bilinear bleed into the 1px transparent gutter.
  let u0 = (Float::from_int(x) + (0.5 : Float)) / aw_f
  let v0 = (Float::from_int(y) + (0.5 : Float)) / ah_f
  let u1 = if img_w > 1 {
    (Float::from_int(x + img_w) - (0.5 : Float)) / aw_f
  } else {
    u0
  }
  let v1 = if img_h > 1 {
    (Float::from_int(y + img_h) - (0.5 : Float)) / ah_f
  } else {
    v0
  }
  let slot : AtlasImageSlot = {
    shelf_idx: chosen_idx,
    x,
    y,
    width: img_w,
    height: img_h,
    revision,
    u0,
    v0,
    u1,
    v1,
  }
  self.rgba_entries[key] = slot
  let premul = premultiply_rgba_bytes(img_w, img_h, rgba)
  uploads.push({ x, y, width: img_w, height: img_h, rgba: premul, })
  slot
}

///|
fn read_f32_le_fixed(buf : FixedArray[Byte], off : Int32) -> Float {
  let b0 = buf[off].to_uint()
  let b1 = buf[off + 1].to_uint()
  let b2 = buf[off + 2].to_uint()
  let b3 = buf[off + 3].to_uint()
  Float::reinterpret_from_uint(b0 | (b1 << 8) | (b2 << 16) | (b3 << 24))
}

///|
fn quad_equals_bytes(
  a : FixedArray[Byte],
  off_a : Int32,
  b : FixedArray[Byte],
  off_b : Int32,
) -> Bool {
  for i in 0..<GPU_QUAD_STRIDE_BYTES {
    if a[off_a + i] != b[off_b + i] {
      return false
    }
  }
  true
}

///|
fn extract_quad_damage_rect(
  buf : FixedArray[Byte],
  off : Int32,
  phys_w : Int32,
  phys_h : Int32,
) -> DamageRect? {
  let rx = read_f32_le_fixed(buf, off + 0)
  let ry = read_f32_le_fixed(buf, off + 4)
  let rw = read_f32_le_fixed(buf, off + 8)
  let rh = read_f32_le_fixed(buf, off + 12)
  let cx = read_f32_le_fixed(buf, off + 16)
  let cy = read_f32_le_fixed(buf, off + 20)
  let cw = read_f32_le_fixed(buf, off + 24)
  let ch = read_f32_le_fixed(buf, off + 28)
  let stroke = read_f32_le_fixed(buf, off + 68)
  let kind = read_f32_le_fixed(buf, off + 72)
  let flags = read_f32_le_fixed(buf, off + 76).to_int()
  let mut pad : Float = if kind >= (2.5 : Float) && kind < (3.5 : Float) {
    Float::from_int(
      ((3.0 : Float) * max_f32((0.0 : Float), stroke) + (2.0 : Float)).to_int(),
    )
  } else if kind >= (5.5 : Float) && kind < (6.5 : Float) {
    let bleed = read_f32_le_fixed(buf, off + 60)
    max_f32((0.0 : Float), bleed) + (2.0 : Float)
  } else {
    (2.0 : Float)
  }
  if (flags & 4) != 0 {
    pad = pad + (rw + rh) * (0.5 : Float)
  }
  let x0_f = max_f32(rx - pad, cx)
  let y0_f = max_f32(ry - pad, cy)
  let x1_f = min_f32(rx + rw + pad, cx + cw)
  let y1_f = min_f32(ry + rh + pad, cy + ch)
  let x0 = clamp_i32(x0_f.to_int(), 0, phys_w)
  let y0 = clamp_i32(y0_f.to_int(), 0, phys_h)
  let x1 = clamp_i32((x1_f + (0.999 : Float)).to_int(), 0, phys_w)
  let y1 = clamp_i32((y1_f + (0.999 : Float)).to_int(), 0, phys_h)
  if x1 <= x0 || y1 <= y0 {
    None
  } else {
    Some({ x: x0, y: y0, width: x1 - x0, height: y1 - y0, })
  }
}

///|
fn rects_overlap_or_touch(a : DamageRect, b : DamageRect) -> Bool {
  a.x <= b.x + b.width &&
  b.x <= a.x + a.width &&
  a.y <= b.y + b.height &&
  b.y <= a.y + a.height
}

///|
fn union_damage_rect(a : DamageRect, b : DamageRect) -> DamageRect {
  let x0 = if a.x < b.x { a.x } else { b.x }
  let y0 = if a.y < b.y { a.y } else { b.y }
  let ax1 = a.x + a.width
  let bx1 = b.x + b.width
  let x1 = if ax1 > bx1 { ax1 } else { bx1 }
  let ay1 = a.y + a.height
  let by1 = b.y + b.height
  let y1 = if ay1 > by1 { ay1 } else { by1 }
  { x: x0, y: y0, width: x1 - x0, height: y1 - y0, }
}

///|
/// Merge overlapping/adjacent damage rects into at most `max_rects` disjoint scissor boxes.
/// Bounds worst-case runtime to O(N) when many disjoint rects change (e.g. scrolling, modal drag,
/// or animated layout shifts) by collapsing directly to a tight union bounding box.
fn coalesce_damage_rects(
  raw : Array[DamageRect],
  max_rects : Int32,
) -> Array[DamageRect] {
  if raw.length() > 48 {
    let mut has_any = false
    let mut acc : DamageRect = { x: 0, y: 0, width: 0, height: 0, }
    for r in raw {
      if r.width <= 0 || r.height <= 0 {
        continue
      }
      if !has_any {
        acc = r
        has_any = true
      } else {
        acc = union_damage_rect(acc, r)
      }
    }
    return if has_any { [acc] } else { [] }
  }
  let out : Array[DamageRect] = []
  for r in raw {
    if r.width <= 0 || r.height <= 0 {
      continue
    }
    let mut cur = r
    let mut merged = true
    while merged {
      merged = false
      let mut i = 0
      while i < out.length() {
        if rects_overlap_or_touch(cur, out[i]) {
          cur = union_damage_rect(cur, out[i])
          let _ = out.remove(i)
          merged = true
        } else {
          i = i + 1
        }
      }
    }
    out.push(cur)
  }
  if out.length() > 32 {
    let mut acc = out[0]
    for i in 1..<out.length() {
      acc = union_damage_rect(acc, out[i])
    }
    return [acc]
  }
  while out.length() > max_rects {
    // Greedily merge the pair causing the smallest bounding-box area increase.
    let mut best_i = 0
    let mut best_j = 1
    let mut best_cost : Int64 = 0x7FFF_FFFF_FFFF_FFFFL
    for i in 0..<out.length() {
      let ai = out[i].width.to_int64() * out[i].height.to_int64()
      for j in (i + 1)..<out.length() {
        let aj = out[j].width.to_int64() * out[j].height.to_int64()
        let u = union_damage_rect(out[i], out[j])
        let au = u.width.to_int64() * u.height.to_int64()
        let cost = au - (ai + aj)
        if cost < best_cost {
          best_cost = cost
          best_i = i
          best_j = j
        }
      }
    }
    let merged_rect = union_damage_rect(out[best_i], out[best_j])
    let _ = out.remove(best_j)
    out[best_i] = merged_rect
  }
  out
}

///|
fn GpuSceneCompiler::compute_swapchain_damage(
  self : GpuSceneCompiler,
  phys_w : Int32,
  phys_h : Int32,
  bg : @ui_protocol.Color,
  quad_count : Int32,
  atlas_reset : Bool,
  rgba_atlas_reset : Bool,
  buffer_age : Int32,
) -> (Array[DamageRect], Bool) {
  let full_rect : DamageRect = { x: 0, y: 0, width: phys_w, height: phys_h, }
  if buffer_age <= 0 {
    self.has_prev_frame = false
    return ([full_rect], true)
  }
  let force_full = !self.has_prev_frame ||
    atlas_reset ||
    rgba_atlas_reset ||
    phys_w != self.prev_phys_w ||
    phys_h != self.prev_phys_h ||
    bg != self.prev_bg
  let this_frame : Array[DamageRect] = if force_full {
    [full_rect]
  } else {
    let raw : Array[DamageRect] = []
    let min_n = if quad_count < self.prev_quad_count {
      quad_count
    } else {
      self.prev_quad_count
    }
    for i in 0..<min_n {
      let off = i * GPU_QUAD_STRIDE_BYTES
      if !quad_equals_bytes(self.quad_buf, off, self.prev_quad_buf, off) {
        if extract_quad_damage_rect(self.prev_quad_buf, off, phys_w, phys_h)
          is Some(r0) {
          raw.push(r0)
        }
        if extract_quad_damage_rect(self.quad_buf, off, phys_w, phys_h)
          is Some(r1) {
          raw.push(r1)
        }
      }
    }
    for i in min_n..<self.prev_quad_count {
      let off = i * GPU_QUAD_STRIDE_BYTES
      if extract_quad_damage_rect(self.prev_quad_buf, off, phys_w, phys_h)
        is Some(r0) {
        raw.push(r0)
      }
    }
    for i in min_n..<quad_count {
      let off = i * GPU_QUAD_STRIDE_BYTES
      if extract_quad_damage_rect(self.quad_buf, off, phys_w, phys_h)
        is Some(r1) {
        raw.push(r1)
      }
    }
    coalesce_damage_rects(raw, MAX_DAMAGE_RECTS)
  }

  // Record this frame's damage in the 4-frame ring buffer.
  let slot = self.damage_cursor % DAMAGE_HISTORY_AGES
  self.damage_history[slot] = this_frame
  self.damage_cursor = self.damage_cursor + 1

  // Save current quad bytes as next frame's baseline.
  let byte_len = quad_count * GPU_QUAD_STRIDE_BYTES
  if byte_len > self.prev_quad_buf.length() {
    let mut new_cap = if self.prev_quad_buf.length() > 0 {
      self.prev_quad_buf.length()
    } else {
      GPU_QUAD_STRIDE_BYTES * 256
    }
    while new_cap < byte_len {
      new_cap = new_cap * 2
    }
    self.prev_quad_buf = FixedArray::make(new_cap, b'\x00')
  }
  if byte_len > 0 {
    self.quad_buf.blit_to(self.prev_quad_buf, len=byte_len)
  }
  self.prev_quad_count = quad_count
  self.prev_phys_w = phys_w
  self.prev_phys_h = phys_h
  self.prev_bg = bg
  self.has_prev_frame = true

  if force_full {
    return ([full_rect], true)
  }
  let ages = clamp_i32(buffer_age, 1, DAMAGE_HISTORY_AGES)
  let available = if self.damage_cursor < ages {
    self.damage_cursor
  } else {
    ages
  }
  let combined : Array[DamageRect] = []
  for k in 0..<available {
    let hist_idx = (self.damage_cursor - 1 - k + DAMAGE_HISTORY_AGES * 4) %
      DAMAGE_HISTORY_AGES
    for r in self.damage_history[hist_idx] {
      combined.push(r)
    }
  }
  let merged = coalesce_damage_rects(combined, MAX_DAMAGE_RECTS)
  let total_area = phys_w.to_int64() * phys_h.to_int64()
  let mut dmg_area : Int64 = 0L
  for r in merged {
    dmg_area = dmg_area + r.width.to_int64() * r.height.to_int64()
  }
  if total_area > 0L && dmg_area * 4L >= total_area * 3L {
    ([full_rect], true)
  } else {
    (merged, false)
  }
}

///|
fn rect_inside_rect(inner : Rect, outer : Rect) -> Bool {
  let eps : Float = 0.01
  inner.x >= outer.x - eps &&
  inner.y >= outer.y - eps &&
  inner.x + inner.width <= outer.x + outer.width + eps &&
  inner.y + inner.height <= outer.y + outer.height + eps
}

///|
fn rect_overlaps_rect(a : Rect, b : Rect) -> Bool {
  a.x < b.x + b.width &&
  a.x + a.width > b.x &&
  a.y < b.y + b.height &&
  a.y + a.height > b.y
}

///|
fn rect_touches_rounded_corners(
  r : Rect,
  round_rect : Rect,
  round_r : Float,
) -> Bool {
  if r.width <= (0.0 : Float) ||
    r.height <= (0.0 : Float) ||
    round_r <= (0.01 : Float) {
    return false
  }
  let cr = clamp_f32(
    round_r,
    0.0,
    min_f32(round_rect.width, round_rect.height) * (0.5 : Float),
  )
  let x0 = round_rect.x
  let y0 = round_rect.y
  let x1 = round_rect.x + round_rect.width - cr
  let y1 = round_rect.y + round_rect.height - cr
  rect_overlaps_rect(r, { x: x0, y: y0, width: cr, height: cr, }) ||
  rect_overlaps_rect(r, { x: x1, y: y0, width: cr, height: cr, }) ||
  rect_overlaps_rect(r, { x: x0, y: y1, width: cr, height: cr, }) ||
  rect_overlaps_rect(r, { x: x1, y: y1, width: cr, height: cr, })
}

///|
fn resolve_gpu_clip(
  qrect : Rect,
  scissor : Rect,
  round_rect : Rect,
  round_r : Float,
  can_clamp_rect : Bool,
  base_flags_no_round : Float,
) -> (Rect, Rect, Float, Float) {
  if round_r <= (0.01 : Float) {
    return (qrect, scissor, 0.0, base_flags_no_round)
  }
  if scissor == round_rect {
    return (
      qrect,
      round_rect,
      round_r,
      base_flags_no_round + GPU_QUAD_FLAG_ROUNDED_CLIP,
    )
  }
  let clamped = intersect_rect(qrect, scissor)
  if clamped.width <= (0.0 : Float) || clamped.height <= (0.0 : Float) {
    return (qrect, scissor, 0.0, base_flags_no_round)
  }
  if rect_inside_rect(qrect, scissor) {
    return (
      qrect,
      round_rect,
      round_r,
      base_flags_no_round + GPU_QUAD_FLAG_ROUNDED_CLIP,
    )
  }
  if can_clamp_rect {
    return (
      clamped,
      round_rect,
      round_r,
      base_flags_no_round + GPU_QUAD_FLAG_ROUNDED_CLIP,
    )
  }
  if !rect_touches_rounded_corners(clamped, round_rect, round_r) {
    return (qrect, scissor, 0.0, base_flags_no_round)
  }
  if scissor.width >= round_r * (2.0 : Float) &&
    scissor.height >= round_r * (2.0 : Float) {
    (qrect, scissor, round_r, base_flags_no_round + GPU_QUAD_FLAG_ROUNDED_CLIP)
  } else {
    (qrect, scissor, 0.0, base_flags_no_round)
  }
}

///|
fn clamp_uv_quad_to_scissor(
  qrect : Rect,
  scissor : Rect,
  u0 : Float,
  v0 : Float,
  u1 : Float,
  v1 : Float,
) -> (Rect, Float, Float, Float, Float) {
  let c = intersect_rect(qrect, scissor)
  if c.width <= (0.0 : Float) ||
    c.height <= (0.0 : Float) ||
    qrect.width <= (0.0 : Float) ||
    qrect.height <= (0.0 : Float) {
    return (c, u0, v0, u1, v1)
  }
  let tx0 = (c.x - qrect.x) / qrect.width
  let tx1 = (c.x + c.width - qrect.x) / qrect.width
  let ty0 = (c.y - qrect.y) / qrect.height
  let ty1 = (c.y + c.height - qrect.y) / qrect.height
  let nu0 = u0 + (u1 - u0) * tx0
  let nu1 = u0 + (u1 - u0) * tx1
  let nv0 = v0 + (v1 - v0) * ty0
  let nv1 = v0 + (v1 - v0) * ty1
  (c, nu0, nv0, nu1, nv1)
}

///|
/// Compile a flat `DisplayList` into a packed GPU instanced quad batch, swapchain damage
/// scissor rectangles (4-frame `Ages` history, max 8 disjoint rects), and minimal
/// R8 glyph / RGBA8 atlas delta uploads at physical HiDPI resolution.
pub fn GpuSceneCompiler::compile(
  self : GpuSceneCompiler,
  width : Int32,
  height : Int32,
  ops : Array[DisplayOp],
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
  scale_factor~ : Double = 1.0,
  buffer_age~ : Int32 = 3,
) -> GpuFrameBatch {
  let cur_epoch = native_glyph_rasterizer_epoch()
  if cur_epoch != self.last_raster_epoch {
    self.last_raster_epoch = cur_epoch
    self.reset_atlas()
  }
  self.frame_seq = self.frame_seq + 1UL
  let atlas_reset_flag : Ref[Bool] = Ref(self.atlas_dirty_reset)
  self.atlas_dirty_reset = false
  let rgba_reset_flag : Ref[Bool] = Ref(false)

  let s_d = if scale_factor < 0.5 {
    0.5
  } else if scale_factor > 4.0 {
    4.0
  } else {
    scale_factor
  }
  let s = Float::from_double(s_d)
  let phys_w = {
    let v = (width.to_double() * s_d + 0.5).to_int()
    if v < 1 {
      1
    } else {
      v
    }
  }
  let phys_h = {
    let v = (height.to_double() * s_d + 0.5).to_int()
    if v < 1 {
      1
    } else {
      v
    }
  }
  let root_clip : Rect = {
    x: 0.0,
    y: 0.0,
    width: Float::from_int(phys_w),
    height: Float::from_int(phys_h),
  }
  let clip_stack : Array[(Rect, Rect, Float)] = [(root_clip, root_clip, 0.0)]
  let rot_stack : Array[Float] = [0.0]
  let blend_stack : Array[@ui_protocol.BlendMode] = [
    @ui_protocol.BlendMode::Normal,
  ]
  let content_stack : Array[(Rect, Float, @ui_protocol.VisualEffect, Float)] = []
  let uploads : Array[GpuAtlasUpload] = []
  let rgba_uploads : Array[GpuRgbaAtlasUpload] = []
  let streaming_uploads : Array[GpuStreamingUpload] = []
  let custom_effect_defs : Array[GpuCustomEffectDef] = []
  let custom_effect_textures : Array[GpuCustomEffectTexture] = []
  let custom_effect_draws : Array[GpuCustomEffectDraw] = []
  let mut skipped_stale_external = 0
  let mut quad_count = 0
  let mut has_offscreen_passes = false
  let has_native_raster = native_glyph_rasterizer.val is Some(_)

  for op in ops {
    let (cur_clip, cur_rclip, cur_clip_r) = clip_stack[clip_stack.length() - 1]
    let cur_rot = rot_stack[rot_stack.length() - 1]
    let is_rotated = cur_rot > (0.0001 : Float) || cur_rot < (-0.0001 : Float)
    let cur_add = blend_stack[blend_stack.length() - 1] ==
      @ui_protocol.BlendMode::Additive
    let mut base_flags_no_round : Float = 0.0
    if cur_add {
      base_flags_no_round = base_flags_no_round + GPU_QUAD_FLAG_ADDITIVE
    }
    if is_rotated {
      base_flags_no_round = base_flags_no_round + GPU_QUAD_FLAG_ROTATED
    }
    match op {
      FillRoundedRect(rect~, radius~, color~, opacity~) => {
        let sr = scale_rect(rect, s)
        let pr = radius * s
        let (qr, eff_clip, eff_cr, eff_flags) = resolve_gpu_clip(
          sr,
          cur_clip,
          cur_rclip,
          cur_clip_r,
          pr <= (0.01 : Float) && !is_rotated,
          base_flags_no_round,
        )
        quad_count = self.push_quad_ex(
          quad_count,
          qr,
          eff_clip,
          color,
          opacity,
          cur_rot,
          eff_cr,
          0.0,
          0.0,
          pr,
          0.0,
          GPU_QUAD_KIND_FILL_RECT,
          eff_flags,
          0.0,
          0.0,
          0.0,
          0.0,
          false,
        )
      }
      FillGradientRect(rect~, radius~, gradient~, opacity~) => {
        let (gtype, gang) : (Float, Float) = match gradient.kind {
          Linear(angle_deg~) =>
            (
              1.0,
              Float::from_double(angle_deg.to_double() * 0.017453292519943295),
            )
          Radial => (2.0, 0.0)
        }
        let end_a = clamp_f32(
          opacity *
          (Float::from_int(gradient.end_color.a.to_int()) / (255.0 : Float)),
          0.0,
          1.0,
        )
        let sr = scale_rect(rect, s)
        let (qr, eff_clip, eff_cr, eff_flags) = resolve_gpu_clip(
          sr, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
        )
        quad_count = self.push_quad_ex(
          quad_count,
          qr,
          eff_clip,
          gradient.start_color,
          opacity,
          cur_rot,
          eff_cr,
          gang,
          gtype,
          radius * s,
          0.0,
          GPU_QUAD_KIND_FILL_RECT,
          eff_flags,
          Float::from_int(gradient.end_color.r.to_int()) / (255.0 : Float),
          Float::from_int(gradient.end_color.g.to_int()) / (255.0 : Float),
          Float::from_int(gradient.end_color.b.to_int()) / (255.0 : Float),
          end_a,
          end_a > (0.001 : Float),
        )
      }
      StrokeRoundedRect(rect~, radius~, width~, color~, opacity~) =>
        if width > (0.0 : Float) {
          let sr = scale_rect(rect, s)
          let (qr, eff_clip, eff_cr, eff_flags) = resolve_gpu_clip(
            sr, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
          )
          quad_count = self.push_quad_ex(
            quad_count,
            qr,
            eff_clip,
            color,
            opacity,
            cur_rot,
            eff_cr,
            0.0,
            0.0,
            radius * s,
            width * s,
            GPU_QUAD_KIND_STROKE_RECT,
            eff_flags,
            0.0,
            0.0,
            0.0,
            0.0,
            false,
          )
        }
      StrokeGradientRect(rect~, radius~, width~, gradient~, opacity~) =>
        if width > (0.0 : Float) {
          let (gtype, gang) : (Float, Float) = match gradient.kind {
            Linear(angle_deg~) =>
              (
                1.0,
                Float::from_double(angle_deg.to_double() * 0.017453292519943295),
              )
            Radial => (2.0, 0.0)
          }
          let end_a = clamp_f32(
            opacity *
            (Float::from_int(gradient.end_color.a.to_int()) / (255.0 : Float)),
            0.0,
            1.0,
          )
          let sr = scale_rect(rect, s)
          let (qr, eff_clip, eff_cr, eff_flags) = resolve_gpu_clip(
            sr, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
          )
          quad_count = self.push_quad_ex(
            quad_count,
            qr,
            eff_clip,
            gradient.start_color,
            opacity,
            cur_rot,
            eff_cr,
            gang,
            gtype,
            radius * s,
            width * s,
            GPU_QUAD_KIND_STROKE_RECT,
            eff_flags,
            Float::from_int(gradient.end_color.r.to_int()) / (255.0 : Float),
            Float::from_int(gradient.end_color.g.to_int()) / (255.0 : Float),
            Float::from_int(gradient.end_color.b.to_int()) / (255.0 : Float),
            end_a,
            end_a > (0.001 : Float),
          )
        }
      BoxShadow(rect~, radius~, blur~, color~, opacity~) => {
        let sigma = max_f32((0.0 : Float), blur * (0.5 : Float) * s)
        let sr = scale_rect(rect, s)
        let (qr, eff_clip, eff_cr, eff_flags) = resolve_gpu_clip(
          sr, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
        )
        quad_count = self.push_quad_ex(
          quad_count,
          qr,
          eff_clip,
          color,
          opacity,
          cur_rot,
          eff_cr,
          0.0,
          0.0,
          radius * s,
          sigma,
          GPU_QUAD_KIND_BOX_SHADOW,
          eff_flags,
          0.0,
          0.0,
          0.0,
          0.0,
          false,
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
        let sigma = max_f32((0.0 : Float), blur * (0.5 : Float) * s)
        let sr = scale_rect(rect, s)
        let (qr, eff_clip, eff_cr, eff_flags) = resolve_gpu_clip(
          sr, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
        )
        quad_count = self.push_quad_ex(
          quad_count,
          qr,
          eff_clip,
          color,
          opacity,
          cur_rot,
          eff_cr,
          offset_x * s,
          offset_y * s,
          radius * s,
          sigma,
          GPU_QUAD_KIND_INSET_SHADOW,
          eff_flags,
          spread * s,
          0.0,
          0.0,
          0.0,
          false,
        )
      }
      OuterGlow(rect~, radius~, glow_radius~, strength~, color~, opacity~) => {
        let gr = max_f32((0.0 : Float), glow_radius * s)
        let bleed = gr * (2.5 : Float) + (2.0 : Float)
        let sr = scale_rect(rect, s)
        let (qr, eff_clip, eff_cr, eff_flags) = resolve_gpu_clip(
          sr, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
        )
        quad_count = self.push_quad_ex(
          quad_count,
          qr,
          eff_clip,
          color,
          opacity,
          cur_rot,
          eff_cr,
          strength,
          bleed,
          radius * s,
          gr,
          GPU_QUAD_KIND_OUTER_GLOW,
          eff_flags,
          0.0,
          0.0,
          0.0,
          0.0,
          false,
        )
      }
      BackdropEffect(rect~, radius~, effect~, opacity~) => {
        let (mode, blur_px, p1, p2, tint) : (
          Float,
          Float,
          Float,
          Float,
          @ui_protocol.Color,
        ) = match effect {
          BackdropBlur(radius=br, saturation~, tint~) =>
            (0.0, br * s, saturation, 0.0, tint)
          FrostGlass(strength~, blur=br, rim_intensity~, tint~) =>
            (1.0, br * s, strength, rim_intensity, tint)
          JellyGlass(blur=br, bevel~, depth~, tint~) =>
            (2.0, br * s, bevel * s, depth * s, tint)
          _ => (-1.0, 0.0, 0.0, 0.0, @ui_protocol.Color::rgba(0, 0, 0, 0.0))
        }
        if mode >= (0.0 : Float) {
          has_offscreen_passes = true
          let sr = scale_rect(rect, s)
          let (qr, eff_clip, eff_cr, eff_flags) = resolve_gpu_clip(
            sr, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
          )
          quad_count = self.push_quad_ex(
            quad_count,
            qr,
            eff_clip,
            tint,
            opacity,
            mode,
            p1,
            p2,
            eff_cr,
            radius * s,
            blur_px,
            GPU_QUAD_KIND_BACKDROP_EFFECT,
            eff_flags,
            s,
            opacity,
            0.0,
            0.0,
            true,
          )
        }
      }
      BeginContentCapture(rect~, radius~, effect~, opacity~) => {
        let sr = scale_rect(rect, s)
        has_offscreen_passes = true
        content_stack.push((sr, radius * s, effect, opacity))
        quad_count = self.push_quad_ex(
          quad_count,
          sr,
          cur_clip,
          @ui_protocol.Color::rgb(255, 255, 255),
          opacity,
          0.0,
          0.0,
          0.0,
          0.0,
          radius * s,
          0.0,
          GPU_QUAD_KIND_BEGIN_CONTENT,
          0.0,
          0.0,
          0.0,
          0.0,
          0.0,
          true,
        )
      }
      EndContentCapture =>
        if content_stack.pop() is Some((sr, cr, eff, op_)) {
          let (scanlines, curvature, vignette) : (Float, Float, Float) = match
            eff {
            CrtGlass(scanlines~, curvature~, vignette~) =>
              (scanlines, curvature, vignette)
            _ => (200.0, 0.6, 0.65)
          }
          let (qr, eff_clip, eff_cr, eff_flags) = resolve_gpu_clip(
            sr, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
          )
          quad_count = self.push_quad_ex(
            quad_count,
            qr,
            eff_clip,
            @ui_protocol.Color::rgb(255, 255, 255),
            op_,
            scanlines,
            curvature,
            vignette,
            eff_cr,
            cr,
            0.0,
            GPU_QUAD_KIND_END_CONTENT,
            eff_flags,
            s,
            0.0,
            0.0,
            0.0,
            true,
          )
        }
      DrawImageRgba(
        rect~,
        radius~,
        image_id~,
        revision~,
        img_width~,
        img_height~,
        rgba~,
        opacity~,
      ) => {
        let img_key : UInt64 = (image_id.to_uint64() << 32) |
          ((img_width.reinterpret_as_uint().to_uint64() & 0xFFFFUL) << 16) |
          (img_height.reinterpret_as_uint().to_uint64() & 0xFFFFUL)
        let slot = match self.image_entries.get(img_key) {
          Some(existing) => {
            if existing.shelf_idx >= 0 &&
              existing.shelf_idx < self.rgba_shelves.length() {
              self.rgba_shelves[existing.shelf_idx].last_used_frame = self.frame_seq
            }
            if existing.revision != revision {
              let updated : AtlasImageSlot = { ..existing, revision, }
              self.image_entries[img_key] = updated
              let premul = premultiply_rgba_bytes(img_width, img_height, rgba)
              rgba_uploads.push({
                x: existing.x,
                y: existing.y,
                width: img_width,
                height: img_height,
                rgba: premul,
              })
              updated
            } else {
              existing
            }
          }
          None => {
            let key = "I:\{image_id}:\{img_width}x\{img_height}"
            let allocated = match self.rgba_entries.get(key) {
              Some(existing) => {
                if existing.shelf_idx >= 0 &&
                  existing.shelf_idx < self.rgba_shelves.length() {
                  self.rgba_shelves[existing.shelf_idx].last_used_frame = self.frame_seq
                }
                if existing.revision != revision {
                  let updated : AtlasImageSlot = { ..existing, revision, }
                  self.rgba_entries[key] = updated
                  let premul = premultiply_rgba_bytes(
                    img_width, img_height, rgba,
                  )
                  rgba_uploads.push({
                    x: existing.x,
                    y: existing.y,
                    width: img_width,
                    height: img_height,
                    rgba: premul,
                  })
                  updated
                } else {
                  existing
                }
              }
              None =>
                self.alloc_rgba_slot(
                  key, revision, img_width, img_height, rgba, rgba_uploads, rgba_reset_flag,
                )
            }
            if allocated.width > 0 && allocated.height > 0 {
              self.image_entries[img_key] = allocated
            }
            allocated
          }
        }
        if slot.width > 0 && slot.height > 0 {
          let sr = scale_rect(rect, s)
          let (qr, eff_clip, eff_cr, eff_flags) = resolve_gpu_clip(
            sr, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
          )
          quad_count = self.push_quad_ex(
            quad_count,
            qr,
            eff_clip,
            @ui_protocol.Color::rgb(255, 255, 255),
            opacity,
            slot.u0,
            slot.v0,
            slot.u1,
            slot.v1,
            radius * s,
            0.0,
            GPU_QUAD_KIND_IMAGE_RGBA,
            eff_flags,
            cur_rot,
            eff_cr,
            0.0,
            0.0,
            false,
          )
        }
      }
      DrawStreamingSurface(
        rect~,
        radius~,
        surface_id~,
        revision~,
        img_width~,
        img_height~,
        filter~,
        rgba~,
        opacity~,
      ) => {
        if self.streaming_revisions.get(surface_id) != Some(revision) {
          self.streaming_revisions[surface_id] = revision
          let premul = premultiply_rgba_bytes(img_width, img_height, rgba)
          streaming_uploads.push({
            surface_id,
            revision,
            width: img_width,
            height: img_height,
            rgba: premul,
          })
        }
        has_offscreen_passes = true
        let filter_tag : Float = match filter {
          @ui_protocol.FilterMode::Nearest => 1.0
          @ui_protocol.FilterMode::Linear => 0.0
        }
        let sr = scale_rect(rect, s)
        let (qr, eff_clip, eff_cr, eff_flags) = resolve_gpu_clip(
          sr, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
        )
        quad_count = self.push_quad_ex(
          quad_count,
          qr,
          eff_clip,
          @ui_protocol.Color::rgb(255, 255, 255),
          opacity,
          0.0,
          0.0,
          1.0,
          1.0,
          radius * s,
          filter_tag,
          GPU_QUAD_KIND_STREAMING_SURFACE,
          eff_flags,
          cur_rot,
          eff_cr,
          Float::reinterpret_from_uint(surface_id),
          0.0,
          true,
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
        if is_external_texture_generation_valid(generation) {
          has_offscreen_passes = true
          let h_lo = (handle & 0xFFFFFFFFUL).to_uint()
          let h_hi = ((handle >> 32) & 0xFFFFFFFFUL).to_uint()
          let sr = scale_rect(rect, s)
          let (qr, eff_clip, eff_cr, eff_flags) = resolve_gpu_clip(
            sr, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
          )
          quad_count = self.push_quad_ex(
            quad_count,
            qr,
            eff_clip,
            @ui_protocol.Color::rgb(255, 255, 255),
            opacity,
            0.0,
            0.0,
            1.0,
            1.0,
            radius * s,
            0.0,
            GPU_QUAD_KIND_EXTERNAL_TEXTURE,
            eff_flags,
            cur_rot,
            eff_cr,
            Float::reinterpret_from_uint(h_lo),
            Float::reinterpret_from_uint(h_hi),
            true,
          )
        } else {
          skipped_stale_external = skipped_stale_external + 1
        }
      DrawCustomEffect(
        node_id~,
        effect_id~,
        x~,
        y~,
        width~,
        height~,
        radius~,
        bleed~,
        opacity~,
        needs_backdrop~,
        needs_history~,
      ) => {
        let sr = scale_rect({ x, y, width, height, }, s)
        let phys_bleed = max_f32((0.0 : Float), bleed * s)
        let cull_rect : Rect = if phys_bleed > (0.0 : Float) {
          {
            x: sr.x - phys_bleed,
            y: sr.y - phys_bleed,
            width: sr.width + phys_bleed * (2.0 : Float),
            height: sr.height + phys_bleed * (2.0 : Float),
          }
        } else {
          sr
        }
        let vis = intersect_rect(cull_rect, cur_clip)
        if vis.width > (0.0 : Float) && vis.height > (0.0 : Float) {
          if self.uploaded_effect_ids.get(effect_id) != Some(true) {
            if get_gpu_effect_def(effect_id) is Some(def) {
              self.uploaded_effect_ids[effect_id] = true
              custom_effect_defs.push(def)
            }
          }
          let (
            eff_params,
            eff_time_s,
            eff_ptr_x,
            eff_ptr_y,
            eff_press,
            eff_release,
            eff_tex_ids,
          ) = match get_gpu_effect_node(@ui_protocol.NodeId::new(node_id)) {
            Some(st) =>
              (
                st.params,
                st.time_s,
                st.pointer_x,
                st.pointer_y,
                st.press,
                st.release,
                st.tex_ids,
              )
            None =>
              (
                [],
                (0.0 : Float),
                (0.0 : Float),
                (0.0 : Float),
                (0.0 : Float),
                (0.0 : Float),
                [],
              )
          }
          for tid in eff_tex_ids {
            if tid != 0U && self.uploaded_effect_tex_ids.get(tid) != Some(true) {
              if get_gpu_effect_texture(tid) is Some(tex) {
                self.uploaded_effect_tex_ids[tid] = true
                custom_effect_textures.push(tex)
              }
            }
          }
          let draw_idx = custom_effect_draws.length()
          custom_effect_draws.push({
            node_id,
            effect_id,
            x: sr.x,
            y: sr.y,
            width: sr.width,
            height: sr.height,
            clip_x: cur_clip.x,
            clip_y: cur_clip.y,
            clip_w: cur_clip.width,
            clip_h: cur_clip.height,
            radius: radius * s,
            bleed: phys_bleed,
            scale: s,
            time_s: eff_time_s,
            pointer_x: eff_ptr_x,
            pointer_y: eff_ptr_y,
            press: eff_press,
            release: eff_release,
            blur_px: (18.0 : Float) * s,
            needs_backdrop,
            needs_history,
            params: eff_params,
            tex_ids: eff_tex_ids,
          })
          has_offscreen_passes = true
          let (qr, eff_clip, eff_cr, eff_flags) = resolve_gpu_clip(
            sr, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
          )
          quad_count = self.push_quad_ex(
            quad_count,
            qr,
            eff_clip,
            @ui_protocol.Color::rgb(255, 255, 255),
            opacity,
            0.0,
            0.0,
            1.0,
            1.0,
            radius * s,
            phys_bleed,
            GPU_QUAD_KIND_CUSTOM_EFFECT,
            eff_flags,
            cur_rot,
            eff_cr,
            Float::reinterpret_from_uint(draw_idx.reinterpret_as_uint()),
            0.0,
            true,
          )
        }
      }
      DrawText(
        x~,
        y~,
        content~,
        style~,
        opacity~,
        scale_x~,
        scale_y~,
        max_width~,
      ) => {
        let effective_size = if style.font_size < (6.0 : Float) {
          (6.0 : Float)
        } else {
          style.font_size
        }
        let phys_size = effective_size * s
        let line_h = phys_size * (1.25 : Float)
        let bmp_scale = fallback_5x7_scale(phys_size)
        let base_y_pad = ((line_h - Float::from_int(bmp_scale * 7)) *
        (0.5 : Float)).to_int()
        let eff_style : @ui_protocol.TextStyle = if effective_size ==
          style.font_size {
          style
        } else {
          { ..style, font_size: effective_size, }
        }
        let sx = x * s
        let sy = y * s
        let unrotated = cur_rot <= (0.0001 : Float) &&
          cur_rot >= (-0.0001 : Float)
        // Viewport clip culling: skip off-screen unrotated text completely before get_or_layout & quad emission!
        if unrotated &&
          sy > cur_clip.y + cur_clip.height + phys_size * (2.0 : Float) {
          continue
        }
        let laid = self.text_cache.get_or_layout(content, eff_style, max_width)
        let total_text_h = laid.total_height * s * scale_y
        if unrotated && sy + total_text_h < cur_clip.y - phys_size {
          continue
        }
        let ascii_table : FixedArray[AtlasGlyphSlot?]? = if has_native_raster {
          let ak = ascii_table_key(phys_size, style.weight, style.monospace)
          match self.ascii_glyph_cache.get(ak) {
            Some(t) => Some(t)
            None => {
              if self.ascii_glyph_cache.length() >= 64 {
                self.ascii_glyph_cache.clear()
              }
              let t : FixedArray[AtlasGlyphSlot?] = FixedArray::make(95, None)
              self.ascii_glyph_cache[ak] = t
              Some(t)
            }
          }
        } else {
          None
        }
        let is_scaled = scale_x != (1.0 : Float) || scale_y != (1.0 : Float)
        for line in laid.lines {
          let mut rel_x : Float = 0.0
          let mut cursor_x = sx + line.x_offset * s
          let line_y = sy + line.y_offset * s * scale_y
          if unrotated &&
            (
              line_y > cur_clip.y + cur_clip.height ||
              line_y + line_h * scale_y < cur_clip.y
            ) {
            continue
          }
          for cluster in line.clusters {
            let mut slot_opt : AtlasGlyphSlot? = None
            let mut color_slot_opt : (AtlasImageSlot, Int32, Int32)? = None
            if has_native_raster {
              // Zero-allocation ASCII + single-codepoint Unicode/CJK fast lookup (0 String allocs/frame)
              let mut ascii_idx = -1
              let mut uni_key : UInt64 = 0UL
              if cluster.text.length() == 1 {
                let cu = cluster.text[0].to_int()
                if ascii_table is Some(atab) && cu >= 0x20 && cu <= 0x7E {
                  ascii_idx = cu - 0x20
                  if atab[ascii_idx] is Some(cached_slot) {
                    if cached_slot.shelf_idx >= 0 &&
                      cached_slot.shelf_idx < self.shelves.length() {
                      self.shelves[cached_slot.shelf_idx].last_used_frame = self.frame_seq
                    }
                    slot_opt = Some(cached_slot)
                  }
                } else if cu >= 0x80 && (cu < 0xD800 || cu > 0xDFFF) {
                  let sz_raw = (phys_size * (10.0 : Float) + (0.5 : Float)).to_int()
                  let sz_q = (if sz_raw < 0 {
                    0
                  } else if sz_raw > 0x1FFFFF {
                    0x1FFFFF
                  } else {
                    sz_raw
                  }).to_uint64()
                  let w_q = style.weight.to_u16().to_int().to_uint64() & 0x3FFUL
                  let m_q : UInt64 = if style.monospace {
                    1UL << 10
                  } else {
                    0UL
                  }
                  uni_key = (cu.to_uint64() << 32) | (sz_q << 11) | m_q | w_q
                  if self.unicode_glyph_cache.get(uni_key) is Some(cached_slot) {
                    if cached_slot.shelf_idx >= 0 &&
                      cached_slot.shelf_idx < self.shelves.length() {
                      self.shelves[cached_slot.shelf_idx].last_used_frame = self.frame_seq
                    }
                    slot_opt = Some(cached_slot)
                  }
                }
              }
              if slot_opt is None {
                let base_key = make_shaping_key_string(
                  cluster.text,
                  phys_size,
                  style.weight,
                  style.monospace,
                )
                let key = "N:" + base_key
                if self.has_color_glyphs &&
                  self.rgba_entries.get("E:" + base_key) is Some(c_slot) {
                  if c_slot.shelf_idx >= 0 &&
                    c_slot.shelf_idx < self.rgba_shelves.length() {
                    self.rgba_shelves[c_slot.shelf_idx].last_used_frame = self.frame_seq
                  }
                  if lookup_or_rasterize_glyph(
                      cluster.text,
                      phys_size,
                      style.weight,
                      monospace=style.monospace,
                    )
                    is Some(glyph) {
                    color_slot_opt = Some(
                      (c_slot, glyph.bearing_x, glyph.bearing_y),
                    )
                  }
                } else {
                  match self.entries.get(key) {
                    Some(existing) => {
                      if existing.shelf_idx >= 0 &&
                        existing.shelf_idx < self.shelves.length() {
                        self.shelves[existing.shelf_idx].last_used_frame = self.frame_seq
                      }
                      if ascii_idx >= 0 && ascii_table is Some(atab) {
                        atab[ascii_idx] = Some(existing)
                      } else if uni_key != 0UL {
                        self.unicode_glyph_cache[uni_key] = existing
                      }
                      slot_opt = Some(existing)
                    }
                    None =>
                      if lookup_or_rasterize_glyph(
                          cluster.text,
                          phys_size,
                          style.weight,
                          monospace=style.monospace,
                        )
                        is Some(glyph) {
                        if glyph.is_color() {
                          self.has_color_glyphs = true
                          let c_slot = self.alloc_rgba_slot(
                            "E:" + base_key,
                            1U,
                            glyph.width,
                            glyph.height,
                            glyph.alpha,
                            rgba_uploads,
                            rgba_reset_flag,
                          )
                          color_slot_opt = Some(
                            (c_slot, glyph.bearing_x, glyph.bearing_y),
                          )
                        } else {
                          let alloc_slot = self.alloc_atlas_slot(
                            key, glyph, uploads, atlas_reset_flag,
                          )
                          if ascii_idx >= 0 && ascii_table is Some(atab) {
                            atab[ascii_idx] = Some(alloc_slot)
                          } else if uni_key != 0UL {
                            self.unicode_glyph_cache[uni_key] = alloc_slot
                          }
                          slot_opt = Some(alloc_slot)
                        }
                      }
                  }
                }
              }
            }
            if color_slot_opt is Some((c_slot, c_bx, c_by)) &&
              c_slot.width > 0 &&
              c_slot.height > 0 {
              let qrect : Rect = if is_scaled {
                {
                  x: sx +
                  (line.x_offset + rel_x) * s * scale_x +
                  Float::from_int(c_bx) * scale_x,
                  y: line_y + Float::from_int(c_by) * scale_y,
                  width: Float::from_int(c_slot.width) * scale_x,
                  height: Float::from_int(c_slot.height) * scale_y,
                }
              } else {
                {
                  x: Float::from_int((cursor_x + (0.5 : Float)).to_int() + c_bx),
                  y: Float::from_int((line_y + (0.5 : Float)).to_int() + c_by),
                  width: Float::from_int(c_slot.width),
                  height: Float::from_int(c_slot.height),
                }
              }
              let (qr, gu0, gv0, gu1, gv1, eff_clip, eff_cr, eff_flags) = if !is_rotated &&
                cur_clip_r > (0.01 : Float) &&
                cur_clip != cur_rclip &&
                !rect_inside_rect(qrect, cur_clip) {
                let (cq, nu0, nv0, nu1, nv1) = clamp_uv_quad_to_scissor(
                  qrect,
                  cur_clip,
                  c_slot.u0,
                  c_slot.v0,
                  c_slot.u1,
                  c_slot.v1,
                )
                (
                  cq,
                  nu0,
                  nv0,
                  nu1,
                  nv1,
                  cur_rclip,
                  cur_clip_r,
                  base_flags_no_round + GPU_QUAD_FLAG_ROUNDED_CLIP,
                )
              } else {
                let (rq, ec, ecr, ef) = resolve_gpu_clip(
                  qrect, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
                )
                (rq, c_slot.u0, c_slot.v0, c_slot.u1, c_slot.v1, ec, ecr, ef)
              }
              if qr.width > (0.0 : Float) && qr.height > (0.0 : Float) {
                quad_count = self.push_quad_ex(
                  quad_count,
                  qr,
                  eff_clip,
                  @ui_protocol.Color::rgb(255, 255, 255),
                  opacity,
                  gu0,
                  gv0,
                  gu1,
                  gv1,
                  0.0,
                  0.0,
                  GPU_QUAD_KIND_IMAGE_RGBA,
                  eff_flags,
                  cur_rot,
                  eff_cr,
                  0.0,
                  0.0,
                  false,
                )
              }
              rel_x = rel_x + cluster.advance
              cursor_x = cursor_x + cluster.advance * s
              continue
            }
            if slot_opt is None {
              let mut first_ch : Char = ' '
              for ch in cluster.text {
                first_ch = ch
                break
              }
              if first_ch != ' ' {
                let key = "B:\{bmp_scale}:\{first_ch.to_int()}"
                match self.entries.get(key) {
                  Some(existing) => {
                    if existing.shelf_idx >= 0 &&
                      existing.shelf_idx < self.shelves.length() {
                      self.shelves[existing.shelf_idx].last_used_frame = self.frame_seq
                    }
                    slot_opt = Some(existing)
                  }
                  None => {
                    let g = rasterize_fallback_5x7_glyph(
                      first_ch, bmp_scale, base_y_pad,
                    )
                    slot_opt = Some(
                      self.alloc_atlas_slot(key, g, uploads, atlas_reset_flag),
                    )
                  }
                }
              }
            }
            if slot_opt is Some(slot) && slot.width > 0 && slot.height > 0 {
              let qrect : Rect = if is_scaled {
                {
                  x: sx +
                  (line.x_offset + rel_x) * s * scale_x +
                  Float::from_int(slot.bearing_x) * scale_x,
                  y: line_y + Float::from_int(slot.bearing_y) * scale_y,
                  width: Float::from_int(slot.width) * scale_x,
                  height: Float::from_int(slot.height) * scale_y,
                }
              } else {
                {
                  x: Float::from_int(
                    (cursor_x + (0.5 : Float)).to_int() + slot.bearing_x,
                  ),
                  y: Float::from_int(
                    (line_y + (0.5 : Float)).to_int() + slot.bearing_y,
                  ),
                  width: Float::from_int(slot.width),
                  height: Float::from_int(slot.height),
                }
              }
              let (qr, gu0, gv0, gu1, gv1, eff_clip, eff_cr, eff_flags) = if !is_rotated &&
                cur_clip_r > (0.01 : Float) &&
                cur_clip != cur_rclip &&
                !rect_inside_rect(qrect, cur_clip) {
                let (cq, nu0, nv0, nu1, nv1) = clamp_uv_quad_to_scissor(
                  qrect,
                  cur_clip,
                  slot.u0,
                  slot.v0,
                  slot.u1,
                  slot.v1,
                )
                (
                  cq,
                  nu0,
                  nv0,
                  nu1,
                  nv1,
                  cur_rclip,
                  cur_clip_r,
                  base_flags_no_round + GPU_QUAD_FLAG_ROUNDED_CLIP,
                )
              } else {
                let (rq, ec, ecr, ef) = resolve_gpu_clip(
                  qrect, cur_clip, cur_rclip, cur_clip_r, false, base_flags_no_round,
                )
                (rq, slot.u0, slot.v0, slot.u1, slot.v1, ec, ecr, ef)
              }
              if qr.width > (0.0 : Float) && qr.height > (0.0 : Float) {
                quad_count = self.push_quad_ex(
                  quad_count,
                  qr,
                  eff_clip,
                  style.color,
                  opacity,
                  gu0,
                  gv0,
                  gu1,
                  gv1,
                  0.0,
                  0.0,
                  GPU_QUAD_KIND_GLYPH,
                  eff_flags,
                  cur_rot,
                  eff_cr,
                  0.0,
                  0.0,
                  false,
                )
              }
            }
            rel_x = rel_x + cluster.advance
            cursor_x = cursor_x + cluster.advance * s
          }
        }
      }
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
      PushRotation(cx=_, cy=_, angle~) => rot_stack.push(cur_rot + angle)
      PopRotation => if rot_stack.length() > 1 { let _ = rot_stack.pop() }
      PushBlendMode(mode~) => blend_stack.push(mode)
      PopBlendMode => if blend_stack.length() > 1 { let _ = blend_stack.pop() }
    }
  }

  let (raw_damage_rects, raw_is_full_damage) = self.compute_swapchain_damage(
    phys_w,
    phys_h,
    bg,
    quad_count,
    atlas_reset_flag.val,
    rgba_reset_flag.val,
    buffer_age,
  )
  let (damage_rects, is_full_damage) = if has_offscreen_passes {
    let full_dr : DamageRect = { x: 0, y: 0, width: phys_w, height: phys_h, }
    ([full_dr], true)
  } else {
    (raw_damage_rects, raw_is_full_damage)
  }

  {
    phys_width: phys_w,
    phys_height: phys_h,
    bg,
    quad_bytes: self.quad_buf,
    quad_count,
    damage_rects,
    is_full_damage,
    has_offscreen_passes,
    atlas_width: self.atlas_width,
    atlas_height: self.atlas_height,
    atlas_reset: atlas_reset_flag.val,
    atlas_uploads: uploads,
    atlas_glyph_count: self.entries.length(),
    rgba_atlas_width: self.rgba_atlas_width,
    rgba_atlas_height: self.rgba_atlas_height,
    rgba_atlas_reset: rgba_reset_flag.val,
    rgba_atlas_uploads: rgba_uploads,
    rgba_atlas_image_count: self.rgba_entries.length(),
    streaming_uploads,
    skipped_stale_external_textures: skipped_stale_external,
    custom_effect_defs,
    custom_effect_textures,
    custom_effect_draws,
  }
}
