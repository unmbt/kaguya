///|
/// Byte stride of one packed `GpuQuad` instance (5 x `vec4<f32>` = 80 bytes, 16-byte aligned):
///   offset  0..15: rect   (x, y, width, height) in physical pixels
///   offset 16..31: clip   (x, y, width, height) in physical pixels
///   offset 32..47: color  (r, g, b, a) in normalized 0.0..1.0
///   offset 48..63: uv     (u0, v0, u1, v1) normalized atlas coordinates
///   offset 64..79: params (radius, stroke_width, kind, reserved)
pub const GPU_QUAD_STRIDE_BYTES : Int32 = 80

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
/// Compiled GPU 2D frame payload produced from a `DisplayList`, ready for any GPU API
/// (Direct3D 11, OpenGL 3.3 Core, OpenGL ES 3.0, or future Metal/WebGPU).
pub(all) struct GpuFrameBatch {
  phys_width : Int32
  phys_height : Int32
  bg : @ui_protocol.Color
  quad_bytes : FixedArray[Byte]
  quad_count : Int32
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
}

///|
priv struct AtlasGlyphSlot {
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
/// Stateful backend-agnostic GPU 2D scene compiler & shelf-packed R8 glyph + RGBA8 image atlas planner.
/// Keeps persistent atlases and a geometrically-grown instance buffer so steady-state
/// 120Hz frames perform 0 atlas uploads and 0 instance buffer reallocations.
pub struct GpuSceneCompiler {
  atlas_width : Int32
  atlas_height : Int32
  rgba_atlas_width : Int32
  rgba_atlas_height : Int32
  priv mut shelf_x : Int32
  priv mut shelf_y : Int32
  priv mut shelf_row_h : Int32
  priv mut atlas_dirty_reset : Bool
  priv mut rgba_shelf_x : Int32
  priv mut rgba_shelf_y : Int32
  priv mut rgba_shelf_row_h : Int32
  priv mut rgba_atlas_dirty_reset : Bool
  priv mut last_raster_epoch : Int32
  priv entries : Map[String, AtlasGlyphSlot]
  priv rgba_entries : Map[String, AtlasImageSlot]
  priv mut quad_buf : FixedArray[Byte]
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
    shelf_x: 1,
    shelf_y: 1,
    shelf_row_h: 0,
    atlas_dirty_reset: true,
    rgba_shelf_x: 1,
    rgba_shelf_y: 1,
    rgba_shelf_row_h: 0,
    rgba_atlas_dirty_reset: true,
    last_raster_epoch: native_glyph_rasterizer_epoch(),
    entries: Map([]),
    rgba_entries: Map([]),
    quad_buf: FixedArray::make(GPU_QUAD_STRIDE_BYTES * 256, b'\x00'),
  }
}

///|
/// Clear the GPU glyph and RGBA image atlas caches and request fresh GPU texture resets on the next frame.
pub fn GpuSceneCompiler::reset_atlas(self : GpuSceneCompiler) -> Unit {
  self.entries.clear()
  self.shelf_x = 1
  self.shelf_y = 1
  self.shelf_row_h = 0
  self.atlas_dirty_reset = true
  self.rgba_entries.clear()
  self.rgba_shelf_x = 1
  self.rgba_shelf_y = 1
  self.rgba_shelf_row_h = 0
  self.rgba_atlas_dirty_reset = true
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
  for i in 0..<old_len {
    next[i] = self.quad_buf[i]
  }
  self.quad_buf = next
}

///|
fn GpuSceneCompiler::push_quad(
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
) -> Int32 {
  let cull_rect = if kind >= (2.5 : Float) && kind < (3.5 : Float) {
    let pad = Float::from_int(
      ((3.0 : Float) * max_f32((0.0 : Float), stroke_width) + (1.999 : Float)).to_int(),
    )
    {
      x: rect.x - pad,
      y: rect.y - pad,
      width: rect.width + pad * (2.0 : Float),
      height: rect.height + pad * (2.0 : Float),
    }
  } else {
    rect
  }
  let visible = intersect_rect(cull_rect, clip)
  if visible.width <= (0.0 : Float) || visible.height <= (0.0 : Float) {
    return index
  }
  let eff_alpha = clamp_f32(
    opacity * (Float::from_int(color.a.to_int()) / (255.0 : Float)),
    0.0,
    1.0,
  )
  if eff_alpha <= (0.001 : Float) {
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
  write_f32_le_fixed(self.quad_buf, base + 76, 0.0)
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
  let pad_h = gh + 1
  if self.shelf_x + pad_w > self.atlas_width {
    self.shelf_x = 1
    self.shelf_y = self.shelf_y + self.shelf_row_h + 1
    self.shelf_row_h = 0
  }
  if self.shelf_y + pad_h > self.atlas_height {
    // Atlas full: evict and start a fresh atlas page cleanly.
    self.entries.clear()
    uploads.clear()
    self.shelf_x = 1
    self.shelf_y = 1
    self.shelf_row_h = 0
    atlas_reset_flag.val = true
  }
  if pad_w > self.atlas_width - 1 || pad_h > self.atlas_height - 1 {
    return {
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
  let x = self.shelf_x
  let y = self.shelf_y
  self.shelf_x = self.shelf_x + pad_w
  if gh > self.shelf_row_h {
    self.shelf_row_h = gh
  }
  let aw_f = Float::from_int(self.atlas_width)
  let ah_f = Float::from_int(self.atlas_height)
  let slot : AtlasGlyphSlot = {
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
      out[off + 0] = ((rgba[off + 0].to_int() * a + 127) / 255).to_byte()
      out[off + 1] = ((rgba[off + 1].to_int() * a + 127) / 255).to_byte()
      out[off + 2] = ((rgba[off + 2].to_int() * a + 127) / 255).to_byte()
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
  let pad_h = img_h + 1
  if self.rgba_shelf_x + pad_w > self.rgba_atlas_width {
    self.rgba_shelf_x = 1
    self.rgba_shelf_y = self.rgba_shelf_y + self.rgba_shelf_row_h + 1
    self.rgba_shelf_row_h = 0
  }
  if self.rgba_shelf_y + pad_h > self.rgba_atlas_height {
    self.rgba_entries.clear()
    uploads.clear()
    self.rgba_shelf_x = 1
    self.rgba_shelf_y = 1
    self.rgba_shelf_row_h = 0
    atlas_reset_flag.val = true
  }
  if pad_w > self.rgba_atlas_width - 1 || pad_h > self.rgba_atlas_height - 1 {
    return {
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
  let x = self.rgba_shelf_x
  let y = self.rgba_shelf_y
  self.rgba_shelf_x = self.rgba_shelf_x + pad_w
  if img_h > self.rgba_shelf_row_h {
    self.rgba_shelf_row_h = img_h
  }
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
/// Compile a flat `DisplayList` into a packed GPU instanced quad batch and minimal
/// R8 glyph atlas delta uploads at physical HiDPI resolution.
pub fn GpuSceneCompiler::compile(
  self : GpuSceneCompiler,
  width : Int32,
  height : Int32,
  ops : Array[DisplayOp],
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
  scale_factor~ : Double = 1.0,
) -> GpuFrameBatch {
  let cur_epoch = native_glyph_rasterizer_epoch()
  if cur_epoch != self.last_raster_epoch {
    self.last_raster_epoch = cur_epoch
    self.reset_atlas()
  }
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
  let clip_stack : Array[Rect] = [root_clip]
  let uploads : Array[GpuAtlasUpload] = []
  let rgba_uploads : Array[GpuRgbaAtlasUpload] = []
  let mut quad_count = 0
  let has_native_raster = native_glyph_rasterizer.val is Some(_)

  for op in ops {
    let cur_clip = clip_stack[clip_stack.length() - 1]
    match op {
      FillRoundedRect(rect~, radius~, color~, opacity~) =>
        quad_count = self.push_quad(
          quad_count,
          scale_rect(rect, s),
          cur_clip,
          color,
          opacity,
          0.0,
          0.0,
          0.0,
          0.0,
          radius * s,
          0.0,
          GPU_QUAD_KIND_FILL_RECT,
        )
      StrokeRoundedRect(rect~, radius~, width~, color~, opacity~) =>
        if width > (0.0 : Float) {
          quad_count = self.push_quad(
            quad_count,
            scale_rect(rect, s),
            cur_clip,
            color,
            opacity,
            0.0,
            0.0,
            0.0,
            0.0,
            radius * s,
            width * s,
            GPU_QUAD_KIND_STROKE_RECT,
          )
        }
      BoxShadow(rect~, radius~, blur~, color~, opacity~) => {
        let sigma = max_f32((0.0 : Float), blur * (0.5 : Float) * s)
        quad_count = self.push_quad(
          quad_count,
          scale_rect(rect, s),
          cur_clip,
          color,
          opacity,
          0.0,
          0.0,
          0.0,
          0.0,
          radius * s,
          sigma,
          GPU_QUAD_KIND_BOX_SHADOW,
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
        let key = "I:\{image_id}:\{img_width}x\{img_height}"
        let slot = match self.rgba_entries.get(key) {
          Some(existing) =>
            if existing.revision != revision {
              let updated : AtlasImageSlot = { ..existing, revision, }
              self.rgba_entries[key] = updated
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
          None =>
            self.alloc_rgba_slot(
              key, revision, img_width, img_height, rgba, rgba_uploads, rgba_reset_flag,
            )
        }
        if slot.width > 0 && slot.height > 0 {
          quad_count = self.push_quad(
            quad_count,
            scale_rect(rect, s),
            cur_clip,
            @ui_protocol.Color::rgb(255, 255, 255),
            opacity,
            slot.u0,
            slot.v0,
            slot.u1,
            slot.v1,
            radius * s,
            0.0,
            GPU_QUAD_KIND_IMAGE_RGBA,
          )
        }
      }
      DrawText(x~, y~, content~, style~, opacity~, scale_x~, scale_y~) => {
        let effective_size = if style.font_size < (6.0 : Float) {
          (6.0 : Float)
        } else {
          style.font_size
        }
        let phys_size = effective_size * s
        let line_h = phys_size * (1.25 : Float)
        let bmp_scale = clamp_i32(
          (phys_size / (7.0 : Float) + (0.2 : Float)).to_int(),
          1,
          16,
        )
        let base_y_pad = ((line_h - Float::from_int(bmp_scale * 7)) *
        (0.5 : Float)).to_int()
        let shaped = shape_text(content, effective_size, weight=style.weight)
        let laid = break_shaped_lines(shaped, None, style.align)
        let sx = x * s
        let sy = y * s
        let is_scaled = scale_x != (1.0 : Float) || scale_y != (1.0 : Float)
        for line in laid.lines {
          let mut rel_x : Float = 0.0
          let mut cursor_x = sx + line.x_offset * s
          let line_y = sy + line.y_offset * s * scale_y
          for cluster in line.clusters {
            let mut slot_opt : AtlasGlyphSlot? = None
            if has_native_raster {
              let key = "N:" +
                make_shaping_key(cluster.text, phys_size, style.weight)
              match self.entries.get(key) {
                Some(existing) => slot_opt = Some(existing)
                None =>
                  if lookup_or_rasterize_glyph(
                      cluster.text,
                      phys_size,
                      style.weight,
                    )
                    is Some(glyph) {
                    slot_opt = Some(
                      self.alloc_atlas_slot(
                        key, glyph, uploads, atlas_reset_flag,
                      ),
                    )
                  }
              }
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
                  Some(existing) => slot_opt = Some(existing)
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
              quad_count = self.push_quad(
                quad_count,
                qrect,
                cur_clip,
                style.color,
                opacity,
                slot.u0,
                slot.v0,
                slot.u1,
                slot.v1,
                0.0,
                0.0,
                GPU_QUAD_KIND_GLYPH,
              )
            }
            rel_x = rel_x + cluster.advance
            cursor_x = cursor_x + cluster.advance * s
          }
        }
      }
      PushClip(rect~) =>
        clip_stack.push(intersect_rect(cur_clip, scale_rect(rect, s)))
      PopClip => if clip_stack.length() > 1 { let _ = clip_stack.pop() }
    }
  }

  {
    phys_width: phys_w,
    phys_height: phys_h,
    bg,
    quad_bytes: self.quad_buf,
    quad_count,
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
  }
}
