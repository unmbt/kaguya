///|
/// Reusable geometric byte buffer for Little-Endian wire encoding with in-place header patching.
priv struct ByteBuf {
  mut data : FixedArray[Byte]
  mut len : Int32
}

///|
fn ByteBuf::new(capacity~ : Int32 = 1024) -> ByteBuf {
  let cap = if capacity < 64 { 64 } else { capacity }
  { data: FixedArray::make(cap, b'\x00'), len: 0, }
}

///|
fn ByteBuf::ensure(self : ByteBuf, extra : Int32) -> Unit {
  let needed = self.len + extra
  if needed <= self.data.length() {
    return
  }
  let mut next_cap = self.data.length() * 2
  while next_cap < needed {
    next_cap = next_cap * 2
  }
  let next = FixedArray::make(next_cap, b'\x00')
  self.data.blit_to(next, len=self.len)
  self.data = next
}

///|
fn ByteBuf::length(self : ByteBuf) -> Int32 {
  self.len
}

///|
fn ByteBuf::reset(self : ByteBuf) -> Unit {
  self.len = 0
}

///|
fn ByteBuf::write_byte(self : ByteBuf, b : Byte) -> Unit {
  self.ensure(1)
  self.data[self.len] = b
  self.len = self.len + 1
}

///|
fn ByteBuf::write_bytesview(self : ByteBuf, view : BytesView) -> Unit {
  let n = view.length()
  if n <= 0 {
    return
  }
  self.ensure(n)
  let off = self.len
  for i in 0..<n {
    self.data[off + i] = view[i]
  }
  self.len = off + n
}

///|
fn ByteBuf::to_bytes(self : ByteBuf) -> Bytes {
  let out = FixedArray::make(self.len, b'\x00')
  if self.len > 0 {
    self.data.blit_to(out, len=self.len)
  }
  Bytes::from_array(out)
}

///|
/// Stateful Little-Endian binary command batch encoder.
pub struct CommandWriter {
  mut flags : Byte
  mut cmd_count : UInt32
  priv buf : ByteBuf
}

///|
/// Create a new command writer pre-initialized with an 8-byte header slot.
pub fn CommandWriter::new(
  capacity~ : Int32 = 1024,
  flags~ : Byte = b'\x00',
) -> CommandWriter {
  let buf = ByteBuf::new(capacity~)
  write_placeholder_header(buf)
  { flags, cmd_count: 0U, buf, }
}

///|
fn write_placeholder_header(buf : ByteBuf) -> Unit {
  buf.ensure(8)
  for i in 0..<8 {
    buf.data[i] = b'\x00'
  }
  buf.len = 8
}

///|
/// Reset writer buffer for reuse across frames.
pub fn CommandWriter::reset(
  self : CommandWriter,
  flags~ : Byte = b'\x00',
) -> Unit {
  self.buf.reset()
  write_placeholder_header(self.buf)
  self.flags = flags
  self.cmd_count = 0U
}

///|
/// Set batch-level flags (e.g. transaction commit/rollback).
pub fn CommandWriter::set_flags(self : CommandWriter, flags : Byte) -> Unit {
  self.flags = flags
}

///|
/// Number of commands currently buffered.
pub fn CommandWriter::command_count(self : CommandWriter) -> UInt32 {
  self.cmd_count
}

///|
/// Current serialized byte length including the 8-byte header.
pub fn CommandWriter::byte_len(self : CommandWriter) -> Int32 {
  self.buf.length()
}

///|
fn write_u16_le(buf : ByteBuf, v : UInt16) -> Unit {
  let raw = v.to_int()
  buf.ensure(2)
  let off = buf.len
  buf.data[off] = (raw & 0xFF).to_byte()
  buf.data[off + 1] = ((raw >> 8) & 0xFF).to_byte()
  buf.len = off + 2
}

///|
fn write_u32_le(buf : ByteBuf, v : UInt32) -> Unit {
  buf.ensure(4)
  let off = buf.len
  buf.data[off] = (v & 0xFFU).reinterpret_as_int().to_byte()
  buf.data[off + 1] = ((v >> 8) & 0xFFU).reinterpret_as_int().to_byte()
  buf.data[off + 2] = ((v >> 16) & 0xFFU).reinterpret_as_int().to_byte()
  buf.data[off + 3] = ((v >> 24) & 0xFFU).reinterpret_as_int().to_byte()
  buf.len = off + 4
}

///|
fn write_u64_le(buf : ByteBuf, v : UInt64) -> Unit {
  write_u32_le(buf, (v & 0xFFFFFFFFUL).to_uint())
  write_u32_le(buf, ((v >> 32) & 0xFFFFFFFFUL).to_uint())
}

///|
fn write_i32_le(buf : ByteBuf, v : Int32) -> Unit {
  write_u32_le(buf, v.reinterpret_as_uint())
}

///|
fn write_f32_le(buf : ByteBuf, v : Float) -> Unit {
  write_u32_le(buf, v.reinterpret_as_uint())
}

///|
fn write_utf8_u32(buf : ByteBuf, s : String) -> Unit {
  let encoded = @utf8.encode(s)
  let n = encoded.length()
  write_u32_le(buf, n.reinterpret_as_uint())
  if n > 0 {
    buf.ensure(n)
    buf.data.blit_from_bytes(buf.len, encoded, 0, n)
    buf.len = buf.len + n
  }
}

///|
fn write_utf8_u16(buf : ByteBuf, s : String) -> Unit {
  let encoded = @utf8.encode(s)
  let len = if encoded.length() > 65535 { 65535 } else { encoded.length() }
  write_u16_le(buf, len.to_uint16())
  if len > 0 {
    buf.ensure(len)
    buf.data.blit_from_bytes(buf.len, encoded, 0, len)
    buf.len = buf.len + len
  }
}

///|
fn write_size(buf : ByteBuf, size : Size) -> Unit {
  match size {
    Auto => {
      buf.write_byte(b'\x00')
      write_f32_le(buf, 0.0)
    }
    Fill => {
      buf.write_byte(b'\x01')
      write_f32_le(buf, 0.0)
    }
    Px(v) => {
      buf.write_byte(b'\x02')
      write_f32_le(buf, v)
    }
  }
}

///|
fn write_grid_tracks(buf : ByteBuf, tracks : Array[GridTrack]) -> Unit {
  let count = if tracks.length() > 65535 { 65535 } else { tracks.length() }
  write_u16_le(buf, count.to_uint16())
  for i in 0..<count {
    match tracks[i] {
      Auto => {
        buf.write_byte(b'\x00')
        write_f32_le(buf, 0.0)
      }
      Px(v) => {
        buf.write_byte(b'\x01')
        write_f32_le(buf, v)
      }
      Fr(v) => {
        buf.write_byte(b'\x02')
        write_f32_le(buf, v)
      }
    }
  }
}

///|
fn CommandWriter::write_cmd_prefix(
  self : CommandWriter,
  opcode : Opcode,
  sub_flags : Byte,
  target_id : NodeId,
) -> Unit {
  self.buf.write_byte(opcode.to_byte())
  self.buf.write_byte(sub_flags)
  write_u32_le(self.buf, target_id.value)
  self.cmd_count = self.cmd_count + 1U
}

///|
/// Append a single `Command` to the batch buffer.
pub fn CommandWriter::write_command(
  self : CommandWriter,
  cmd : Command,
) -> Unit {
  match cmd {
    CreateNode(id~, kind~, flags~, component_slot_id~) => {
      self.write_cmd_prefix(Opcode::CreateNode, b'\x00', id)
      self.buf.write_byte(kind.to_byte())
      self.buf.write_byte(flags)
      write_u32_le(self.buf, component_slot_id)
    }
    RemoveNode(id~) => self.write_cmd_prefix(Opcode::RemoveNode, b'\x00', id)
    InsertChild(parent~, child~, index~) => {
      self.write_cmd_prefix(Opcode::InsertChild, b'\x00', parent)
      write_u32_le(self.buf, child.value)
      write_i32_le(self.buf, index)
    }
    ReplaceSubtree(parent~, old_root~, new_root~) => {
      self.write_cmd_prefix(Opcode::ReplaceSubtree, b'\x00', parent)
      write_u32_le(self.buf, old_root.value)
      write_u32_le(self.buf, new_root.value)
    }
    SetLayoutStyle(id~, style~) => {
      self.write_cmd_prefix(Opcode::SetLayoutStyle, b'\x00', id)
      let mut mask = 0U
      if style.direction is Some(_) {
        mask = mask | LAYOUT_MASK_DIRECTION
      }
      if style.gap is Some(_) {
        mask = mask | LAYOUT_MASK_GAP
      }
      if style.padding is Some(_) {
        mask = mask | LAYOUT_MASK_PADDING
      }
      if style.align is Some(_) {
        mask = mask | LAYOUT_MASK_ALIGN
      }
      if style.justify is Some(_) {
        mask = mask | LAYOUT_MASK_JUSTIFY
      }
      if style.width is Some(_) {
        mask = mask | LAYOUT_MASK_WIDTH
      }
      if style.height is Some(_) {
        mask = mask | LAYOUT_MASK_HEIGHT
      }
      if style.flex_grow is Some(_) {
        mask = mask | LAYOUT_MASK_FLEX_GROW
      }
      if style.display is Some(_) {
        mask = mask | LAYOUT_MASK_DISPLAY
      }
      if style.flex_wrap is Some(_) {
        mask = mask | LAYOUT_MASK_FLEX_WRAP
      }
      if style.flex_shrink is Some(_) {
        mask = mask | LAYOUT_MASK_FLEX_SHRINK
      }
      if style.cross_gap is Some(_) {
        mask = mask | LAYOUT_MASK_CROSS_GAP
      }
      if style.margin is Some(_) {
        mask = mask | LAYOUT_MASK_MARGIN
      }
      if style.align_self is Some(_) {
        mask = mask | LAYOUT_MASK_ALIGN_SELF
      }
      if style.min_width is Some(_) {
        mask = mask | LAYOUT_MASK_MIN_WIDTH
      }
      if style.max_width is Some(_) {
        mask = mask | LAYOUT_MASK_MAX_WIDTH
      }
      if style.min_height is Some(_) {
        mask = mask | LAYOUT_MASK_MIN_HEIGHT
      }
      if style.max_height is Some(_) {
        mask = mask | LAYOUT_MASK_MAX_HEIGHT
      }
      if style.grid_columns is Some(_) {
        mask = mask | LAYOUT_MASK_GRID_COLUMNS
      }
      if style.grid_rows is Some(_) {
        mask = mask | LAYOUT_MASK_GRID_ROWS
      }
      if style.grid_column_span is Some(_) || style.grid_row_span is Some(_) {
        mask = mask | LAYOUT_MASK_GRID_SPAN
      }
      if style.position is Some(_) {
        mask = mask | LAYOUT_MASK_POSITION
      }
      if style.top is Some(_) ||
        style.right is Some(_) ||
        style.bottom is Some(_) ||
        style.left is Some(_) {
        mask = mask | LAYOUT_MASK_INSET
      }
      if style.z_index is Some(_) {
        mask = mask | LAYOUT_MASK_Z_INDEX
      }
      if style.grid_auto_fit_min is Some(_) {
        mask = mask | LAYOUT_MASK_GRID_AUTO_FIT
      }
      if style.scrollbar_mode is Some(_) {
        mask = mask | LAYOUT_MASK_SCROLLBAR_MODE
      }
      write_u32_le(self.buf, mask)
      if style.direction is Some(dir) {
        self.buf.write_byte(dir.to_byte())
      }
      if style.gap is Some(gap) {
        write_f32_le(self.buf, gap)
      }
      if style.padding is Some(pad) {
        write_f32_le(self.buf, pad.top)
        write_f32_le(self.buf, pad.right)
        write_f32_le(self.buf, pad.bottom)
        write_f32_le(self.buf, pad.left)
      }
      if style.align is Some(align) {
        self.buf.write_byte(align.to_byte())
      }
      if style.justify is Some(justify) {
        self.buf.write_byte(justify.to_byte())
      }
      if style.width is Some(width) {
        write_size(self.buf, width)
      }
      if style.height is Some(height) {
        write_size(self.buf, height)
      }
      if style.flex_grow is Some(grow) {
        write_f32_le(self.buf, grow)
      }
      if style.display is Some(display) {
        self.buf.write_byte(display.to_byte())
      }
      if style.flex_wrap is Some(wrap) {
        self.buf.write_byte(wrap.to_byte())
      }
      if style.flex_shrink is Some(shrink) {
        write_f32_le(self.buf, shrink)
      }
      if style.cross_gap is Some(cg) {
        write_f32_le(self.buf, cg)
      }
      if style.margin is Some(m) {
        write_f32_le(self.buf, m.top)
        write_f32_le(self.buf, m.right)
        write_f32_le(self.buf, m.bottom)
        write_f32_le(self.buf, m.left)
      }
      if style.align_self is Some(aself) {
        self.buf.write_byte(aself.to_byte())
      }
      if style.min_width is Some(mw) {
        write_size(self.buf, mw)
      }
      if style.max_width is Some(mw) {
        write_size(self.buf, mw)
      }
      if style.min_height is Some(mh) {
        write_size(self.buf, mh)
      }
      if style.max_height is Some(mh) {
        write_size(self.buf, mh)
      }
      if style.grid_columns is Some(cols) {
        write_grid_tracks(self.buf, cols)
      }
      if style.grid_rows is Some(rows) {
        write_grid_tracks(self.buf, rows)
      }
      if style.grid_column_span is Some(_) || style.grid_row_span is Some(_) {
        let cs = match style.grid_column_span {
          Some(v) => v
          None => (0 : UInt16)
        }
        let rs = match style.grid_row_span {
          Some(v) => v
          None => (0 : UInt16)
        }
        write_u16_le(self.buf, cs)
        write_u16_le(self.buf, rs)
      }
      if style.position is Some(pos) {
        self.buf.write_byte(pos.to_byte())
      }
      if style.top is Some(_) ||
        style.right is Some(_) ||
        style.bottom is Some(_) ||
        style.left is Some(_) {
        let mut inset_bits = 0
        if style.top is Some(_) {
          inset_bits = inset_bits | 1
        }
        if style.right is Some(_) {
          inset_bits = inset_bits | 2
        }
        if style.bottom is Some(_) {
          inset_bits = inset_bits | 4
        }
        if style.left is Some(_) {
          inset_bits = inset_bits | 8
        }
        self.buf.write_byte(inset_bits.to_byte())
        if style.top is Some(v) {
          write_f32_le(self.buf, v)
        }
        if style.right is Some(v) {
          write_f32_le(self.buf, v)
        }
        if style.bottom is Some(v) {
          write_f32_le(self.buf, v)
        }
        if style.left is Some(v) {
          write_f32_le(self.buf, v)
        }
      }
      if style.z_index is Some(z) {
        write_i32_le(self.buf, z)
      }
      if style.grid_auto_fit_min is Some(min_px) {
        write_f32_le(self.buf, min_px)
      }
      if style.scrollbar_mode is Some(sm) {
        self.buf.write_byte(sm.to_byte())
      }
    }
    SetVisualStyle(id~, style~) => {
      self.write_cmd_prefix(Opcode::SetVisualStyle, b'\x00', id)
      let mut mask = 0U
      if style.bg_color is Some(_) {
        mask = mask | VISUAL_MASK_BG_COLOR
      }
      if style.radius is Some(_) {
        mask = mask | VISUAL_MASK_RADIUS
      }
      if style.opacity is Some(_) {
        mask = mask | VISUAL_MASK_OPACITY
      }
      if style.border_width is Some(_) {
        mask = mask | VISUAL_MASK_BORDER_WIDTH
      }
      if style.border_color is Some(_) {
        mask = mask | VISUAL_MASK_BORDER_COLOR
      }
      if style.shadow is Some(_) {
        mask = mask | VISUAL_MASK_SHADOW
      }
      if style.bg_gradient is Some(_) {
        mask = mask | VISUAL_MASK_BG_GRADIENT
      }
      if style.border_gradient is Some(_) {
        mask = mask | VISUAL_MASK_BORDER_GRADIENT
      }
      if style.inset_shadow is Some(_) {
        mask = mask | VISUAL_MASK_INSET_SHADOW
      }
      if style.blend_mode is Some(_) {
        mask = mask | VISUAL_MASK_BLEND_MODE
      }
      if style.clip_overflow is Some(_) {
        mask = mask | VISUAL_MASK_CLIP_OVERFLOW
      }
      if style.effect is Some(_) {
        mask = mask | VISUAL_MASK_EFFECT
      }
      if style.window_region is Some(_) {
        mask = mask | VISUAL_MASK_WINDOW_REGION
      }
      if style.window_control is Some(_) {
        mask = mask | VISUAL_MASK_WINDOW_CONTROL
      }
      if style.animate_layout is Some(_) {
        mask = mask | VISUAL_MASK_ANIMATE_LAYOUT
      }
      if style.shared_id is Some(_) {
        mask = mask | VISUAL_MASK_SHARED_ID
      }
      if style.transition_delay_ms is Some(_) {
        mask = mask | VISUAL_MASK_TRANSITION_DELAY
      }
      if style.cursor is Some(_) {
        mask = mask | VISUAL_MASK_CURSOR
      }
      if style.text_overflow is Some(_) {
        mask = mask | VISUAL_MASK_TEXT_OVERFLOW
      }
      if style.pointer_events_none is Some(_) {
        mask = mask | VISUAL_MASK_POINTER_EVENTS
      }
      if style.shimmer is Some(_) {
        mask = mask | VISUAL_MASK_SHIMMER
      }
      write_u32_le(self.buf, mask)
      if style.bg_color is Some(c) {
        write_u32_le(self.buf, c.to_rgba_u32())
      }
      if style.radius is Some(r) {
        write_f32_le(self.buf, r)
      }
      if style.opacity is Some(op) {
        write_f32_le(self.buf, op)
      }
      if style.border_width is Some(bw) {
        write_f32_le(self.buf, bw)
      }
      if style.border_color is Some(bc) {
        write_u32_le(self.buf, bc.to_rgba_u32())
      }
      if style.shadow is Some(sh) {
        write_f32_le(self.buf, sh.offset_x)
        write_f32_le(self.buf, sh.offset_y)
        write_f32_le(self.buf, sh.blur)
        write_f32_le(self.buf, sh.spread)
        write_u32_le(self.buf, sh.color.to_rgba_u32())
      }
      if style.bg_gradient is Some(g) {
        match g.kind {
          Linear(angle_deg~) => {
            self.buf.write_byte(b'\x00')
            write_f32_le(self.buf, angle_deg)
          }
          Radial => {
            self.buf.write_byte(b'\x01')
            write_f32_le(self.buf, 0.0)
          }
        }
        write_u32_le(self.buf, g.start_color.to_rgba_u32())
        write_u32_le(self.buf, g.end_color.to_rgba_u32())
      }
      if style.border_gradient is Some(g) {
        match g.kind {
          Linear(angle_deg~) => {
            self.buf.write_byte(b'\x00')
            write_f32_le(self.buf, angle_deg)
          }
          Radial => {
            self.buf.write_byte(b'\x01')
            write_f32_le(self.buf, 0.0)
          }
        }
        write_u32_le(self.buf, g.start_color.to_rgba_u32())
        write_u32_le(self.buf, g.end_color.to_rgba_u32())
      }
      if style.inset_shadow is Some(sh) {
        write_f32_le(self.buf, sh.offset_x)
        write_f32_le(self.buf, sh.offset_y)
        write_f32_le(self.buf, sh.blur)
        write_f32_le(self.buf, sh.spread)
        write_u32_le(self.buf, sh.color.to_rgba_u32())
      }
      if style.blend_mode is Some(bm) {
        self.buf.write_byte(bm.to_byte())
      }
      if style.clip_overflow is Some(co) {
        self.buf.write_byte(if co { b'\x01' } else { b'\x00' })
      }
      if style.effect is Some(eff) {
        match eff {
          None => self.buf.write_byte(b'\x00')
          BackdropBlur(radius~, saturation~, tint~) => {
            self.buf.write_byte(b'\x01')
            write_f32_le(self.buf, radius)
            write_f32_le(self.buf, saturation)
            write_u32_le(self.buf, tint.to_rgba_u32())
          }
          FrostGlass(strength~, blur~, rim_intensity~, tint~) => {
            self.buf.write_byte(b'\x02')
            write_f32_le(self.buf, strength)
            write_f32_le(self.buf, blur)
            write_f32_le(self.buf, rim_intensity)
            write_u32_le(self.buf, tint.to_rgba_u32())
          }
          JellyGlass(blur~, bevel~, depth~, tint~) => {
            self.buf.write_byte(b'\x03')
            write_f32_le(self.buf, blur)
            write_f32_le(self.buf, bevel)
            write_f32_le(self.buf, depth)
            write_u32_le(self.buf, tint.to_rgba_u32())
          }
          OuterGlow(color~, radius~, strength~) => {
            self.buf.write_byte(b'\x04')
            write_u32_le(self.buf, color.to_rgba_u32())
            write_f32_le(self.buf, radius)
            write_f32_le(self.buf, strength)
          }
          CrtGlass(scanlines~, curvature~, vignette~) => {
            self.buf.write_byte(b'\x05')
            write_f32_le(self.buf, scanlines)
            write_f32_le(self.buf, curvature)
            write_f32_le(self.buf, vignette)
          }
        }
      }
      if style.window_region is Some(wr) {
        self.buf.write_byte(wr.to_byte())
      }
      if style.window_control is Some(wc) {
        self.buf.write_byte(wc.to_byte())
      }
      if style.animate_layout is Some(al) {
        self.buf.write_byte(if al { b'\x01' } else { b'\x00' })
      }
      if style.shared_id is Some(sid) {
        write_utf8_u16(self.buf, sid)
      }
      if style.transition_delay_ms is Some(d) {
        write_f32_le(self.buf, d)
      }
      if style.cursor is Some(cur) {
        self.buf.write_byte(cur.to_byte())
      }
      if style.text_overflow is Some(ov) {
        self.buf.write_byte(ov.to_byte())
      }
      if style.pointer_events_none is Some(pe) {
        self.buf.write_byte(if pe { b'\x01' } else { b'\x00' })
      }
      if style.shimmer is Some(sh) {
        self.buf.write_byte(if sh { b'\x01' } else { b'\x00' })
      }
    }
    SetTransform(id~, transform~) => {
      self.write_cmd_prefix(Opcode::SetTransform, b'\x00', id)
      write_f32_le(self.buf, transform.tx)
      write_f32_le(self.buf, transform.ty)
      write_f32_le(self.buf, transform.sx)
      write_f32_le(self.buf, transform.sy)
      write_f32_le(self.buf, transform.rotation)
    }
    SetTransition(id~, prop_bits~, transition~) => {
      self.write_cmd_prefix(Opcode::SetTransition, b'\x00', id)
      write_u32_le(self.buf, prop_bits)
      match transition {
        Instant => {
          self.buf.write_byte(b'\x00')
          write_f32_le(self.buf, 0.0)
          write_f32_le(self.buf, 0.0)
          write_f32_le(self.buf, 0.0)
        }
        Spring(stiffness~, damping~, mass~) => {
          self.buf.write_byte(b'\x01')
          write_f32_le(self.buf, stiffness)
          write_f32_le(self.buf, damping)
          write_f32_le(self.buf, mass)
        }
        Tween(duration_ms~, easing~) =>
          match easing {
            CubicBezier(x1, y1, x2, y2) => {
              self.buf.write_byte(b'\x03')
              write_f32_le(self.buf, duration_ms)
              write_f32_le(self.buf, x1)
              write_f32_le(self.buf, y1)
              write_f32_le(self.buf, x2)
              write_f32_le(self.buf, y2)
            }
            _ => {
              self.buf.write_byte(b'\x02')
              write_f32_le(self.buf, duration_ms)
              write_f32_le(self.buf, Float::from_int(easing.to_byte().to_int()))
              write_f32_le(self.buf, 0.0)
            }
          }
      }
    }
    SetTransformWithVelocity(id~, transform~, vx~, vy~, delay_ms~) => {
      self.write_cmd_prefix(Opcode::SetTransformWithVelocity, b'\x00', id)
      write_f32_le(self.buf, transform.tx)
      write_f32_le(self.buf, transform.ty)
      write_f32_le(self.buf, transform.sx)
      write_f32_le(self.buf, transform.sy)
      write_f32_le(self.buf, transform.rotation)
      write_f32_le(self.buf, vx)
      write_f32_le(self.buf, vy)
      write_f32_le(self.buf, delay_ms)
    }
    SetText(id~, content~) => {
      self.write_cmd_prefix(Opcode::SetText, b'\x00', id)
      write_utf8_u32(self.buf, content)
    }
    SetTextStyle(id~, style~) => {
      let sub_flags : Byte = if style.monospace { b'\x01' } else { b'\x00' }
      self.write_cmd_prefix(Opcode::SetTextStyle, sub_flags, id)
      write_f32_le(self.buf, style.font_size)
      write_u16_le(self.buf, style.weight.to_u16())
      write_u32_le(self.buf, style.color.to_rgba_u32())
      self.buf.write_byte(style.align.to_byte())
    }
    SetImage(id~, image_id~, width~, height~, rgba~) => {
      self.write_cmd_prefix(Opcode::SetImage, b'\x00', id)
      write_u32_le(self.buf, image_id)
      write_i32_le(self.buf, width)
      write_i32_le(self.buf, height)
      write_u32_le(self.buf, rgba.length().reinterpret_as_uint())
      self.buf.write_bytesview(rgba[:])
    }
    SetTextSelection(id~, caret~, sel_start~, sel_end~) => {
      self.write_cmd_prefix(Opcode::SetTextSelection, b'\x00', id)
      write_i32_le(self.buf, caret)
      write_i32_le(self.buf, sel_start)
      write_i32_le(self.buf, sel_end)
    }
    SetSemantics(id~, props~) => {
      self.write_cmd_prefix(Opcode::SetSemantics, b'\x00', id)
      let mut mask = 0U
      if props.role is Some(_) {
        mask = mask | A11Y_MASK_ROLE
      }
      if props.label is Some(_) {
        mask = mask | A11Y_MASK_LABEL
      }
      if props.value is Some(_) {
        mask = mask | A11Y_MASK_VALUE
      }
      if props.description is Some(_) {
        mask = mask | A11Y_MASK_DESCRIPTION
      }
      if props.state_bits is Some(_) {
        mask = mask | A11Y_MASK_STATE
      }
      write_u32_le(self.buf, mask)
      if props.role is Some(role) {
        self.buf.write_byte(role.to_byte())
      }
      if props.label is Some(label) {
        write_utf8_u32(self.buf, label)
      }
      if props.value is Some(value) {
        write_utf8_u32(self.buf, value)
      }
      if props.description is Some(desc) {
        write_utf8_u32(self.buf, desc)
      }
      if props.state_bits is Some(bits) {
        write_u32_le(self.buf, bits)
      }
    }
    SetEffectParams(id~, effect_id~, slot_offset~, values~) => {
      self.write_cmd_prefix(Opcode::SetEffectParams, b'\x00', id)
      write_u32_le(self.buf, effect_id)
      write_u16_le(self.buf, slot_offset)
      let count = if values.length() > EFFECT_PARAM_SLOTS {
        EFFECT_PARAM_SLOTS
      } else {
        values.length()
      }
      write_u16_le(self.buf, count.to_uint16())
      for i in 0..<count {
        write_f32_le(self.buf, values[i])
      }
    }
    SetStreamingSurface(id~, surface_id~, width~, height~, filter~) => {
      self.write_cmd_prefix(Opcode::SetStreamingSurface, b'\x00', id)
      write_u32_le(self.buf, surface_id)
      write_i32_le(self.buf, width)
      write_i32_le(self.buf, height)
      self.buf.write_byte(filter.to_byte())
    }
    SetExternalTexture(id~, handle~, generation~, width~, height~, opacity~) => {
      self.write_cmd_prefix(Opcode::SetExternalTexture, b'\x00', id)
      write_u64_le(self.buf, handle)
      write_u64_le(self.buf, generation)
      write_i32_le(self.buf, width)
      write_i32_le(self.buf, height)
      write_f32_le(self.buf, opacity)
    }
    BindEvent(id~, kind~, handler_id~) => {
      self.write_cmd_prefix(Opcode::BindEvent, b'\x00', id)
      self.buf.write_byte(kind.to_byte())
      write_u32_le(self.buf, handler_id.value)
    }
    MarkComponentBoundary(id~, component_id~, instance_path~) => {
      self.write_cmd_prefix(Opcode::MarkComponentBoundary, b'\x00', id)
      write_utf8_u16(self.buf, component_id)
      write_utf8_u16(self.buf, instance_path)
    }
    SetTestId(id~, test_id~) => {
      self.write_cmd_prefix(Opcode::SetTestId, b'\x00', id)
      write_utf8_u16(self.buf, test_id)
    }
    BeginTx(tx_id~) => {
      self.write_cmd_prefix(Opcode::BeginTx, b'\x00', NodeId::invalid())
      write_u32_le(self.buf, tx_id)
    }
    CommitTx(tx_id~) => {
      self.write_cmd_prefix(Opcode::CommitTx, b'\x00', NodeId::invalid())
      write_u32_le(self.buf, tx_id)
    }
  }
}

///|
/// Finalize the batch header and produce an immutable `Bytes` frame.
pub fn CommandWriter::finish(self : CommandWriter) -> Bytes {
  let magic = PROTOCOL_MAGIC.to_int()
  self.buf.data[0] = (magic & 0xFF).to_byte()
  self.buf.data[1] = ((magic >> 8) & 0xFF).to_byte()
  self.buf.data[2] = PROTOCOL_VERSION
  self.buf.data[3] = self.flags
  self.buf.data[4] = (self.cmd_count & 0xFFU).reinterpret_as_int().to_byte()
  self.buf.data[5] = ((self.cmd_count >> 8) & 0xFFU)
    .reinterpret_as_int()
    .to_byte()
  self.buf.data[6] = ((self.cmd_count >> 16) & 0xFFU)
    .reinterpret_as_int()
    .to_byte()
  self.buf.data[7] = ((self.cmd_count >> 24) & 0xFFU)
    .reinterpret_as_int()
    .to_byte()
  self.buf.to_bytes()
}

///|
/// Bounds-checked Little-Endian cursor for decoding wire bytes.
priv struct ByteReader {
  data : Bytes
  mut cursor : Int32
}

///|
fn ByteReader::new(data : Bytes) -> ByteReader {
  { data, cursor: 0, }
}

///|
fn ByteReader::remaining(self : ByteReader) -> Int32 {
  self.data.length() - self.cursor
}

///|
fn ByteReader::ensure(
  self : ByteReader,
  needed : Int32,
) -> Unit raise ProtocolError {
  let rem = self.remaining()
  if needed < 0 || rem < needed {
    raise ProtocolError::UnexpectedEof(needed~, remaining=rem)
  }
}

///|
fn ByteReader::read_u8(self : ByteReader) -> Byte raise ProtocolError {
  self.ensure(1)
  let b = self.data[self.cursor]
  self.cursor = self.cursor + 1
  b
}

///|
fn ByteReader::read_u16_le(self : ByteReader) -> UInt16 raise ProtocolError {
  self.ensure(2)
  let b0 = self.data[self.cursor].to_int()
  let b1 = self.data[self.cursor + 1].to_int()
  self.cursor = self.cursor + 2
  (b0 | (b1 << 8)).to_uint16()
}

///|
fn ByteReader::read_u32_le(self : ByteReader) -> UInt32 raise ProtocolError {
  self.ensure(4)
  let b0 = self.data[self.cursor].to_uint()
  let b1 = self.data[self.cursor + 1].to_uint()
  let b2 = self.data[self.cursor + 2].to_uint()
  let b3 = self.data[self.cursor + 3].to_uint()
  self.cursor = self.cursor + 4
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn ByteReader::read_i32_le(self : ByteReader) -> Int32 raise ProtocolError {
  self.read_u32_le().reinterpret_as_int()
}

///|
fn ByteReader::read_f32_le(self : ByteReader) -> Float raise ProtocolError {
  Float::reinterpret_from_uint(self.read_u32_le())
}

///|
fn ByteReader::read_utf8_bytes(
  self : ByteReader,
  len : Int32,
) -> String raise ProtocolError {
  self.ensure(len)
  let slice = self.data[self.cursor:self.cursor + len]
  self.cursor = self.cursor + len
  @utf8.decode(slice) catch {
    _ => raise ProtocolError::InvalidUtf8
  }
}

///|
fn ByteReader::read_utf8_u32(self : ByteReader) -> String raise ProtocolError {
  let raw_len = self.read_u32_le()
  if raw_len > 0x7FFF_FFFFU {
    raise ProtocolError::UnexpectedEof(
      needed=0x7FFF_FFFF,
      remaining=self.remaining(),
    )
  }
  self.read_utf8_bytes(raw_len.reinterpret_as_int())
}

///|
fn ByteReader::read_utf8_u16(self : ByteReader) -> String raise ProtocolError {
  let len = self.read_u16_le().to_int()
  self.read_utf8_bytes(len)
}

///|
fn ByteReader::read_size(self : ByteReader) -> Size raise ProtocolError {
  let tag = self.read_u8()
  let val = self.read_f32_le()
  match tag {
    b'\x00' => Auto
    b'\x01' => Fill
    b'\x02' => Px(val)
    _ => raise ProtocolError::InvalidEnumTag(kind="Size", tag=tag.to_int())
  }
}

///|
fn ByteReader::read_grid_tracks(
  self : ByteReader,
) -> Array[GridTrack] raise ProtocolError {
  let count = self.read_u16_le().to_int()
  let tracks : Array[GridTrack] = []
  for _ in 0..<count {
    let tag = self.read_u8()
    let val = self.read_f32_le()
    let track = match tag {
      b'\x00' => GridTrack::Auto
      b'\x01' => GridTrack::Px(val)
      b'\x02' => GridTrack::Fr(val)
      _ =>
        raise ProtocolError::InvalidEnumTag(kind="GridTrack", tag=tag.to_int())
    }
    tracks.push(track)
  }
  tracks
}

///|
/// Decode a complete binary command batch with full framing & bounds checks.
pub fn decode_batch(
  data : Bytes,
) -> (BatchHeader, Array[Command]) raise ProtocolError {
  let reader = ByteReader::new(data)
  let magic = reader.read_u16_le()
  if magic != PROTOCOL_MAGIC {
    raise ProtocolError::InvalidMagic(actual=magic)
  }
  let version = reader.read_u8()
  if version != PROTOCOL_VERSION {
    raise ProtocolError::UnsupportedVersion(version=version.to_int())
  }
  let flags = reader.read_u8()
  let cmd_count = reader.read_u32_le()
  let header : BatchHeader = { magic, version, flags, cmd_count, }
  let cmds : Array[Command] = []
  let mut decoded_count = 0U
  while reader.remaining() > 0 {
    let opcode = Opcode::from_byte(reader.read_u8())
    let sub_flags = reader.read_u8()
    let target_id = NodeId::new(reader.read_u32_le())
    let cmd = match opcode {
      CreateNode => {
        let kind = NodeKind::from_byte(reader.read_u8())
        let node_flags = reader.read_u8()
        let component_slot_id = reader.read_u32_le()
        Command::CreateNode(
          id=target_id,
          kind~,
          flags=node_flags,
          component_slot_id~,
        )
      }
      RemoveNode => Command::RemoveNode(id=target_id)
      InsertChild => {
        let child = NodeId::new(reader.read_u32_le())
        let index = reader.read_i32_le()
        Command::InsertChild(parent=target_id, child~, index~)
      }
      ReplaceSubtree => {
        let old_root = NodeId::new(reader.read_u32_le())
        let new_root = NodeId::new(reader.read_u32_le())
        Command::ReplaceSubtree(parent=target_id, old_root~, new_root~)
      }
      SetLayoutStyle => {
        let mask = reader.read_u32_le()
        let direction = if (mask & LAYOUT_MASK_DIRECTION) != 0U {
          Some(Direction::from_byte(reader.read_u8()))
        } else {
          None
        }
        let gap = if (mask & LAYOUT_MASK_GAP) != 0U {
          Some(reader.read_f32_le())
        } else {
          None
        }
        let padding = if (mask & LAYOUT_MASK_PADDING) != 0U {
          let top = reader.read_f32_le()
          let right = reader.read_f32_le()
          let bottom = reader.read_f32_le()
          let left = reader.read_f32_le()
          Some({ top, right, bottom, left, })
        } else {
          None
        }
        let align = if (mask & LAYOUT_MASK_ALIGN) != 0U {
          Some(Align::from_byte(reader.read_u8()))
        } else {
          None
        }
        let justify = if (mask & LAYOUT_MASK_JUSTIFY) != 0U {
          Some(Justify::from_byte(reader.read_u8()))
        } else {
          None
        }
        let width = if (mask & LAYOUT_MASK_WIDTH) != 0U {
          Some(reader.read_size())
        } else {
          None
        }
        let height = if (mask & LAYOUT_MASK_HEIGHT) != 0U {
          Some(reader.read_size())
        } else {
          None
        }
        let flex_grow = if (mask & LAYOUT_MASK_FLEX_GROW) != 0U {
          Some(reader.read_f32_le())
        } else {
          None
        }
        let display = if (mask & LAYOUT_MASK_DISPLAY) != 0U {
          Some(DisplayMode::from_byte(reader.read_u8()))
        } else {
          None
        }
        let flex_wrap = if (mask & LAYOUT_MASK_FLEX_WRAP) != 0U {
          Some(FlexWrap::from_byte(reader.read_u8()))
        } else {
          None
        }
        let flex_shrink = if (mask & LAYOUT_MASK_FLEX_SHRINK) != 0U {
          Some(reader.read_f32_le())
        } else {
          None
        }
        let cross_gap = if (mask & LAYOUT_MASK_CROSS_GAP) != 0U {
          Some(reader.read_f32_le())
        } else {
          None
        }
        let margin = if (mask & LAYOUT_MASK_MARGIN) != 0U {
          let top = reader.read_f32_le()
          let right = reader.read_f32_le()
          let bottom = reader.read_f32_le()
          let left = reader.read_f32_le()
          Some({ top, right, bottom, left, })
        } else {
          None
        }
        let align_self = if (mask & LAYOUT_MASK_ALIGN_SELF) != 0U {
          Some(Align::from_byte(reader.read_u8()))
        } else {
          None
        }
        let min_width = if (mask & LAYOUT_MASK_MIN_WIDTH) != 0U {
          Some(reader.read_size())
        } else {
          None
        }
        let max_width = if (mask & LAYOUT_MASK_MAX_WIDTH) != 0U {
          Some(reader.read_size())
        } else {
          None
        }
        let min_height = if (mask & LAYOUT_MASK_MIN_HEIGHT) != 0U {
          Some(reader.read_size())
        } else {
          None
        }
        let max_height = if (mask & LAYOUT_MASK_MAX_HEIGHT) != 0U {
          Some(reader.read_size())
        } else {
          None
        }
        let grid_columns = if (mask & LAYOUT_MASK_GRID_COLUMNS) != 0U {
          Some(reader.read_grid_tracks())
        } else {
          None
        }
        let grid_rows = if (mask & LAYOUT_MASK_GRID_ROWS) != 0U {
          Some(reader.read_grid_tracks())
        } else {
          None
        }
        let (grid_column_span, grid_row_span) = if (
            mask & LAYOUT_MASK_GRID_SPAN
          ) !=
          0U {
          let cs = reader.read_u16_le()
          let rs = reader.read_u16_le()
          (
            if cs > (0 : UInt16) {
              Some(cs)
            } else {
              None
            },
            if rs > (0 : UInt16) {
              Some(rs)
            } else {
              None
            },
          )
        } else {
          (None, None)
        }
        let position = if (mask & LAYOUT_MASK_POSITION) != 0U {
          Some(PositionMode::from_byte(reader.read_u8()))
        } else {
          None
        }
        let (top, right, bottom, left) = if (mask & LAYOUT_MASK_INSET) != 0U {
          let bits = reader.read_u8().to_int()
          let t = if (bits & 1) != 0 {
            Some(reader.read_f32_le())
          } else {
            None
          }
          let r = if (bits & 2) != 0 {
            Some(reader.read_f32_le())
          } else {
            None
          }
          let b = if (bits & 4) != 0 {
            Some(reader.read_f32_le())
          } else {
            None
          }
          let l = if (bits & 8) != 0 {
            Some(reader.read_f32_le())
          } else {
            None
          }
          (t, r, b, l)
        } else {
          (None, None, None, None)
        }
        let z_index = if (mask & LAYOUT_MASK_Z_INDEX) != 0U {
          Some(reader.read_i32_le())
        } else {
          None
        }
        let grid_auto_fit_min = if (mask & LAYOUT_MASK_GRID_AUTO_FIT) != 0U {
          Some(reader.read_f32_le())
        } else {
          None
        }
        let scrollbar_mode = if (mask & LAYOUT_MASK_SCROLLBAR_MODE) != 0U {
          Some(ScrollbarMode::from_byte(reader.read_u8()))
        } else {
          None
        }
        Command::SetLayoutStyle(id=target_id, style={
          direction,
          gap,
          padding,
          align,
          justify,
          width,
          height,
          flex_grow,
          display,
          flex_wrap,
          flex_shrink,
          cross_gap,
          margin,
          align_self,
          min_width,
          max_width,
          min_height,
          max_height,
          grid_columns,
          grid_rows,
          grid_column_span,
          grid_row_span,
          position,
          top,
          right,
          bottom,
          left,
          z_index,
          grid_auto_fit_min,
          scrollbar_mode,
        })
      }
      SetVisualStyle => {
        let mask = reader.read_u32_le()
        let bg_color = if (mask & VISUAL_MASK_BG_COLOR) != 0U {
          Some(Color::from_rgba_u32(reader.read_u32_le()))
        } else {
          None
        }
        let radius = if (mask & VISUAL_MASK_RADIUS) != 0U {
          Some(reader.read_f32_le())
        } else {
          None
        }
        let opacity = if (mask & VISUAL_MASK_OPACITY) != 0U {
          Some(reader.read_f32_le())
        } else {
          None
        }
        let border_width = if (mask & VISUAL_MASK_BORDER_WIDTH) != 0U {
          Some(reader.read_f32_le())
        } else {
          None
        }
        let border_color = if (mask & VISUAL_MASK_BORDER_COLOR) != 0U {
          Some(Color::from_rgba_u32(reader.read_u32_le()))
        } else {
          None
        }
        let shadow : BoxShadow? = if (mask & VISUAL_MASK_SHADOW) != 0U {
          let offset_x = reader.read_f32_le()
          let offset_y = reader.read_f32_le()
          let blur = reader.read_f32_le()
          let spread = reader.read_f32_le()
          let color = Color::from_rgba_u32(reader.read_u32_le())
          Some({ offset_x, offset_y, blur, spread, color, })
        } else {
          None
        }
        let bg_gradient : Gradient? = if (mask & VISUAL_MASK_BG_GRADIENT) != 0U {
          let gtag = reader.read_u8()
          let angle = reader.read_f32_le()
          let start_color = Color::from_rgba_u32(reader.read_u32_le())
          let end_color = Color::from_rgba_u32(reader.read_u32_le())
          let kind = match gtag {
            b'\x00' => GradientKind::Linear(angle_deg=angle)
            b'\x01' => GradientKind::Radial
            _ =>
              raise ProtocolError::InvalidEnumTag(
                kind="GradientKind",
                tag=gtag.to_int(),
              )
          }
          Some({ kind, start_color, end_color, })
        } else {
          None
        }
        let border_gradient : Gradient? = if (
            mask & VISUAL_MASK_BORDER_GRADIENT
          ) !=
          0U {
          let gtag = reader.read_u8()
          let angle = reader.read_f32_le()
          let start_color = Color::from_rgba_u32(reader.read_u32_le())
          let end_color = Color::from_rgba_u32(reader.read_u32_le())
          let kind = match gtag {
            b'\x00' => GradientKind::Linear(angle_deg=angle)
            b'\x01' => GradientKind::Radial
            _ =>
              raise ProtocolError::InvalidEnumTag(
                kind="GradientKind",
                tag=gtag.to_int(),
              )
          }
          Some({ kind, start_color, end_color, })
        } else {
          None
        }
        let inset_shadow : BoxShadow? = if (mask & VISUAL_MASK_INSET_SHADOW) !=
          0U {
          let offset_x = reader.read_f32_le()
          let offset_y = reader.read_f32_le()
          let blur = reader.read_f32_le()
          let spread = reader.read_f32_le()
          let color = Color::from_rgba_u32(reader.read_u32_le())
          Some({ offset_x, offset_y, blur, spread, color, })
        } else {
          None
        }
        let blend_mode = if (mask & VISUAL_MASK_BLEND_MODE) != 0U {
          Some(BlendMode::from_byte(reader.read_u8()))
        } else {
          None
        }
        let clip_overflow = if (mask & VISUAL_MASK_CLIP_OVERFLOW) != 0U {
          Some(reader.read_u8() != b'\x00')
        } else {
          None
        }
        let effect : VisualEffect? = if (mask & VISUAL_MASK_EFFECT) != 0U {
          let etag = reader.read_u8()
          match etag {
            b'\x00' => Some(VisualEffect::None)
            b'\x01' => {
              let radius = reader.read_f32_le()
              let saturation = reader.read_f32_le()
              let tint = Color::from_rgba_u32(reader.read_u32_le())
              Some(VisualEffect::BackdropBlur(radius~, saturation~, tint~))
            }
            b'\x02' => {
              let strength = reader.read_f32_le()
              let blur = reader.read_f32_le()
              let rim_intensity = reader.read_f32_le()
              let tint = Color::from_rgba_u32(reader.read_u32_le())
              Some(
                VisualEffect::FrostGlass(
                  strength~,
                  blur~,
                  rim_intensity~,
                  tint~,
                ),
              )
            }
            b'\x03' => {
              let blur = reader.read_f32_le()
              let bevel = reader.read_f32_le()
              let depth = reader.read_f32_le()
              let tint = Color::from_rgba_u32(reader.read_u32_le())
              Some(VisualEffect::JellyGlass(blur~, bevel~, depth~, tint~))
            }
            b'\x04' => {
              let color = Color::from_rgba_u32(reader.read_u32_le())
              let radius = reader.read_f32_le()
              let strength = reader.read_f32_le()
              Some(VisualEffect::OuterGlow(color~, radius~, strength~))
            }
            b'\x05' => {
              let scanlines = reader.read_f32_le()
              let curvature = reader.read_f32_le()
              let vignette = reader.read_f32_le()
              Some(VisualEffect::CrtGlass(scanlines~, curvature~, vignette~))
            }
            _ =>
              raise ProtocolError::InvalidEnumTag(
                kind="VisualEffect",
                tag=etag.to_int(),
              )
          }
        } else {
          None
        }
        let window_region = if (mask & VISUAL_MASK_WINDOW_REGION) != 0U {
          Some(WindowRegion::from_byte(reader.read_u8()))
        } else {
          None
        }
        let window_control = if (mask & VISUAL_MASK_WINDOW_CONTROL) != 0U {
          Some(WindowControl::from_byte(reader.read_u8()))
        } else {
          None
        }
        let animate_layout = if (mask & VISUAL_MASK_ANIMATE_LAYOUT) != 0U {
          Some(reader.read_u8() != b'\x00')
        } else {
          None
        }
        let shared_id = if (mask & VISUAL_MASK_SHARED_ID) != 0U {
          Some(reader.read_utf8_u16())
        } else {
          None
        }
        let transition_delay_ms = if (mask & VISUAL_MASK_TRANSITION_DELAY) != 0U {
          Some(reader.read_f32_le())
        } else {
          None
        }
        let cursor = if (mask & VISUAL_MASK_CURSOR) != 0U {
          Some(CursorIcon::from_byte(reader.read_u8()))
        } else {
          None
        }
        let text_overflow = if (mask & VISUAL_MASK_TEXT_OVERFLOW) != 0U {
          Some(TextOverflow::from_byte(reader.read_u8()))
        } else {
          None
        }
        let pointer_events_none = if (mask & VISUAL_MASK_POINTER_EVENTS) != 0U {
          Some(reader.read_u8() != b'\x00')
        } else {
          None
        }
        let shimmer = if (mask & VISUAL_MASK_SHIMMER) != 0U {
          Some(reader.read_u8() != b'\x00')
        } else {
          None
        }
        Command::SetVisualStyle(id=target_id, style={
          bg_color,
          radius,
          opacity,
          border_width,
          border_color,
          shadow,
          bg_gradient,
          border_gradient,
          inset_shadow,
          blend_mode,
          clip_overflow,
          effect,
          window_region,
          window_control,
          animate_layout,
          shared_id,
          transition_delay_ms,
          cursor,
          text_overflow,
          pointer_events_none,
          shimmer,
        })
      }
      SetTransform => {
        let tx = reader.read_f32_le()
        let ty = reader.read_f32_le()
        let sx = reader.read_f32_le()
        let sy = reader.read_f32_le()
        let rotation = reader.read_f32_le()
        Command::SetTransform(id=target_id, transform={
          tx,
          ty,
          sx,
          sy,
          rotation,
        })
      }
      SetTransition => {
        let prop_bits = reader.read_u32_le()
        let curve_kind = reader.read_u8()
        let p1 = reader.read_f32_le()
        let p2 = reader.read_f32_le()
        let p3 = reader.read_f32_le()
        let transition = match curve_kind {
          b'\x00' => Transition::Instant
          b'\x01' => Transition::Spring(stiffness=p1, damping=p2, mass=p3)
          b'\x02' =>
            Transition::Tween(
              duration_ms=p1,
              easing=Easing::from_byte(p2.to_int().to_byte()),
            )
          b'\x03' => {
            let x2 = reader.read_f32_le()
            let y2 = reader.read_f32_le()
            Transition::Tween(
              duration_ms=p1,
              easing=Easing::CubicBezier(p2, p3, x2, y2),
            )
          }
          _ =>
            raise ProtocolError::InvalidEnumTag(
              kind="Transition",
              tag=curve_kind.to_int(),
            )
        }
        Command::SetTransition(id=target_id, prop_bits~, transition~)
      }
      SetTransformWithVelocity => {
        let tx = reader.read_f32_le()
        let ty = reader.read_f32_le()
        let sx = reader.read_f32_le()
        let sy = reader.read_f32_le()
        let rotation = reader.read_f32_le()
        let vx = reader.read_f32_le()
        let vy = reader.read_f32_le()
        let delay_ms = reader.read_f32_le()
        Command::SetTransformWithVelocity(
          id=target_id,
          transform={ tx, ty, sx, sy, rotation, },
          vx~,
          vy~,
          delay_ms~,
        )
      }
      SetText => {
        let content = reader.read_utf8_u32()
        Command::SetText(id=target_id, content~)
      }
      SetTextStyle => {
        let font_size = reader.read_f32_le()
        let weight = FontWeight::from_u16(reader.read_u16_le())
        let color = Color::from_rgba_u32(reader.read_u32_le())
        let align = TextAlign::from_byte(reader.read_u8())
        let monospace = (sub_flags.to_int() & 1) != 0
        Command::SetTextStyle(id=target_id, style={
          font_size,
          weight,
          color,
          align,
          monospace,
        })
      }
      SetImage => {
        let image_id = reader.read_u32_le()
        let width = reader.read_i32_le()
        let height = reader.read_i32_le()
        let raw_len = reader.read_u32_le()
        if raw_len > 0x7FFF_FFFFU {
          raise ProtocolError::UnexpectedEof(
            needed=0x7FFF_FFFF,
            remaining=reader.remaining(),
          )
        }
        let byte_len = raw_len.reinterpret_as_int()
        reader.ensure(byte_len)
        let rgba = reader.data[reader.cursor:reader.cursor + byte_len].to_owned()
        reader.cursor = reader.cursor + byte_len
        Command::SetImage(id=target_id, image_id~, width~, height~, rgba~)
      }
      SetTextSelection => {
        let caret = reader.read_i32_le()
        let sel_start = reader.read_i32_le()
        let sel_end = reader.read_i32_le()
        Command::SetTextSelection(id=target_id, caret~, sel_start~, sel_end~)
      }
      SetSemantics => {
        let mask = reader.read_u32_le()
        let role = if (mask & A11Y_MASK_ROLE) != 0U {
          Some(A11yRole::from_byte(reader.read_u8()))
        } else {
          None
        }
        let label = if (mask & A11Y_MASK_LABEL) != 0U {
          Some(reader.read_utf8_u32())
        } else {
          None
        }
        let value = if (mask & A11Y_MASK_VALUE) != 0U {
          Some(reader.read_utf8_u32())
        } else {
          None
        }
        let description = if (mask & A11Y_MASK_DESCRIPTION) != 0U {
          Some(reader.read_utf8_u32())
        } else {
          None
        }
        let state_bits = if (mask & A11Y_MASK_STATE) != 0U {
          Some(reader.read_u32_le())
        } else {
          None
        }
        Command::SetSemantics(id=target_id, props={
          role,
          label,
          value,
          description,
          state_bits,
        })
      }
      SetEffectParams => {
        let effect_id = reader.read_u32_le()
        let slot_offset = reader.read_u16_le()
        let count = reader.read_u16_le().to_int()
        let values : Array[Float] = []
        for _ in 0..<count {
          values.push(reader.read_f32_le())
        }
        Command::SetEffectParams(
          id=target_id,
          effect_id~,
          slot_offset~,
          values~,
        )
      }
      SetStreamingSurface => {
        let surface_id = reader.read_u32_le()
        let width = reader.read_i32_le()
        let height = reader.read_i32_le()
        let filter = FilterMode::from_byte(reader.read_u8())
        Command::SetStreamingSurface(
          id=target_id,
          surface_id~,
          width~,
          height~,
          filter~,
        )
      }
      SetExternalTexture => {
        let lo = reader.read_u32_le().to_uint64()
        let hi = reader.read_u32_le().to_uint64()
        let handle = lo | (hi << 32)
        let glo = reader.read_u32_le().to_uint64()
        let ghi = reader.read_u32_le().to_uint64()
        let generation = glo | (ghi << 32)
        let width = reader.read_i32_le()
        let height = reader.read_i32_le()
        let opacity = reader.read_f32_le()
        Command::SetExternalTexture(
          id=target_id,
          handle~,
          generation~,
          width~,
          height~,
          opacity~,
        )
      }
      BindEvent => {
        let kind = EventKind::from_byte(reader.read_u8())
        let handler_id = HandlerId::new(reader.read_u32_le())
        Command::BindEvent(id=target_id, kind~, handler_id~)
      }
      MarkComponentBoundary => {
        let component_id = reader.read_utf8_u16()
        let instance_path = reader.read_utf8_u16()
        Command::MarkComponentBoundary(
          id=target_id,
          component_id~,
          instance_path~,
        )
      }
      SetTestId => {
        let test_id = reader.read_utf8_u16()
        Command::SetTestId(id=target_id, test_id~)
      }
      BeginTx => Command::BeginTx(tx_id=reader.read_u32_le())
      CommitTx => Command::CommitTx(tx_id=reader.read_u32_le())
    }
    cmds.push(cmd)
    decoded_count = decoded_count + 1U
  }
  if decoded_count != cmd_count {
    raise ProtocolError::CountMismatch(expected=cmd_count, actual=decoded_count)
  }
  (header, cmds)
}

///|
/// Encode a Host-to-Guest event frame into compact Little-Endian bytes.
pub fn encode_event(event : EventFrame) -> Bytes {
  let buf = ByteBuf::new(capacity=64)
  match event {
    Pointer(kind~, x~, y~, local_x~, local_y~, button~, modifiers~) => {
      buf.write_byte(kind.to_byte())
      write_f32_le(buf, x)
      write_f32_le(buf, y)
      write_f32_le(buf, local_x)
      write_f32_le(buf, local_y)
      buf.write_byte(button)
      buf.write_byte(modifiers)
    }
    Scroll(dx~, dy~, scroll_x~, scroll_y~) => {
      buf.write_byte(EventKind::Scroll.to_byte())
      write_f32_le(buf, dx)
      write_f32_le(buf, dy)
      write_f32_le(buf, scroll_x)
      write_f32_le(buf, scroll_y)
    }
    Key(kind~, key_code~, modifiers~, repeat~) => {
      buf.write_byte(kind.to_byte())
      write_u32_le(buf, key_code)
      buf.write_byte(modifiers)
      buf.write_byte(if repeat { b'\x01' } else { b'\x00' })
    }
    Text(kind~, content~) => {
      buf.write_byte(kind.to_byte())
      write_utf8_u32(buf, content)
    }
    Focus(focused~) => {
      buf.write_byte(EventKind::FocusChange.to_byte())
      buf.write_byte(if focused { b'\x01' } else { b'\x00' })
    }
    WindowResize(width~, height~, scale_factor~) => {
      buf.write_byte(EventKind::WindowResize.to_byte())
      write_f32_le(buf, width)
      write_f32_le(buf, height)
      write_f32_le(buf, scale_factor)
    }
    LayoutChanged(x~, y~, width~, height~) => {
      buf.write_byte(EventKind::LayoutChanged.to_byte())
      write_f32_le(buf, x)
      write_f32_le(buf, y)
      write_f32_le(buf, width)
      write_f32_le(buf, height)
    }
    FileDrop(paths~, x~, y~) => {
      buf.write_byte(EventKind::FileDrop.to_byte())
      write_f32_le(buf, x)
      write_f32_le(buf, y)
      write_u32_le(buf, paths.length().reinterpret_as_uint())
      for p in paths {
        write_utf8_u32(buf, p)
      }
    }
  }
  buf.to_bytes()
}

///|
/// Decode a Host-to-Guest binary event frame.
pub fn decode_event(data : Bytes) -> EventFrame raise ProtocolError {
  let reader = ByteReader::new(data)
  let kind = EventKind::from_byte(reader.read_u8())
  match kind {
    PointerDown
    | PointerUp
    | PointerMove
    | PointerEnter
    | PointerLeave
    | Click => {
      let x = reader.read_f32_le()
      let y = reader.read_f32_le()
      let local_x = reader.read_f32_le()
      let local_y = reader.read_f32_le()
      let button = reader.read_u8()
      let modifiers = reader.read_u8()
      EventFrame::Pointer(
        kind~,
        x~,
        y~,
        local_x~,
        local_y~,
        button~,
        modifiers~,
      )
    }
    Scroll => {
      let dx = reader.read_f32_le()
      let dy = reader.read_f32_le()
      let scroll_x = reader.read_f32_le()
      let scroll_y = reader.read_f32_le()
      EventFrame::Scroll(dx~, dy~, scroll_x~, scroll_y~)
    }
    KeyDown | KeyUp => {
      let key_code = reader.read_u32_le()
      let modifiers = reader.read_u8()
      let repeat = reader.read_u8() != b'\x00'
      EventFrame::Key(kind~, key_code~, modifiers~, repeat~)
    }
    TextInput | ImeCommit => {
      let content = reader.read_utf8_u32()
      EventFrame::Text(kind~, content~)
    }
    FocusChange => {
      let focused = reader.read_u8() != b'\x00'
      EventFrame::Focus(focused~)
    }
    WindowResize => {
      let width = reader.read_f32_le()
      let height = reader.read_f32_le()
      let scale_factor = reader.read_f32_le()
      EventFrame::WindowResize(width~, height~, scale_factor~)
    }
    LayoutChanged => {
      let x = reader.read_f32_le()
      let y = reader.read_f32_le()
      let width = reader.read_f32_le()
      let height = reader.read_f32_le()
      EventFrame::LayoutChanged(x~, y~, width~, height~)
    }
    FileDrop => {
      let x = reader.read_f32_le()
      let y = reader.read_f32_le()
      let count = reader.read_u32_le().reinterpret_as_int()
      let paths : Array[String] = []
      for _ in 0..<count {
        paths.push(reader.read_utf8_u32())
      }
      EventFrame::FileDrop(paths~, x~, y~)
    }
  }
}
