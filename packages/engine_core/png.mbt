///|
/// Compute IEEE 802.3 CRC-32 checksum used by PNG chunks.
fn crc32_chunk(chunk_type : FixedArray[Byte], data : Bytes) -> UInt32 {
  let mut crc : UInt32 = 0xFFFF_FFFFU
  for b in chunk_type {
    crc = crc ^ b.to_uint()
    for _ in 0..<8 {
      if (crc & 1U) != 0U {
        crc = (crc >> 1) ^ 0xEDB8_8320U
      } else {
        crc = crc >> 1
      }
    }
  }
  for i in 0..<data.length() {
    crc = crc ^ data[i].to_uint()
    for _ in 0..<8 {
      if (crc & 1U) != 0U {
        crc = (crc >> 1) ^ 0xEDB8_8320U
      } else {
        crc = crc >> 1
      }
    }
  }
  crc ^ 0xFFFF_FFFFU
}

///|
fn write_u32_be(buf : Buffer, v : UInt32) -> Unit {
  buf.write_byte(((v >> 24) & 0xFFU).reinterpret_as_int().to_byte())
  buf.write_byte(((v >> 16) & 0xFFU).reinterpret_as_int().to_byte())
  buf.write_byte(((v >> 8) & 0xFFU).reinterpret_as_int().to_byte())
  buf.write_byte((v & 0xFFU).reinterpret_as_int().to_byte())
}

///|
fn write_png_chunk(
  out : Buffer,
  chunk_type : FixedArray[Byte],
  data : Bytes,
) -> Unit {
  write_u32_be(out, data.length().reinterpret_as_uint())
  for b in chunk_type {
    out.write_byte(b)
  }
  out.write_bytesview(data[:])
  write_u32_be(out, crc32_chunk(chunk_type, data))
}

///|
/// Wrap raw scanline bytes in a valid zlib stream using uncompressed DEFLATE stored blocks.
fn zlib_store(raw : Bytes) -> Bytes {
  let len = raw.length()
  let out = Buffer(capacity=len + 64)
  // Zlib header: CMF=0x78 (deflate, 32K window), FLG=0x01 (check bits valid).
  out.write_byte(b'\x78')
  out.write_byte(b'\x01')

  // Uncompressed DEFLATE blocks (max 65535 bytes per block).
  let max_block = 65535
  let mut offset = 0
  let mut s1 : UInt32 = 1U
  let mut s2 : UInt32 = 0U
  if len == 0 {
    out.write_byte(b'\x01')
    out.write_byte(b'\x00')
    out.write_byte(b'\x00')
    out.write_byte(b'\xFF')
    out.write_byte(b'\xFF')
  } else {
    while offset < len {
      let remaining = len - offset
      let block_len = if remaining > max_block { max_block } else { remaining }
      let is_final = offset + block_len >= len
      out.write_byte(if is_final { b'\x01' } else { b'\x00' })
      // LEN (little-endian u16)
      out.write_byte((block_len & 0xFF).to_byte())
      out.write_byte(((block_len >> 8) & 0xFF).to_byte())
      // NLEN (~LEN, little-endian u16)
      let nlen = block_len ^ 0xFFFF
      out.write_byte((nlen & 0xFF).to_byte())
      out.write_byte(((nlen >> 8) & 0xFF).to_byte())
      for i in 0..<block_len {
        let b = raw[offset + i]
        out.write_byte(b)
        s1 = (s1 + b.to_uint()) % 65521U
        s2 = (s2 + s1) % 65521U
      }
      offset = offset + block_len
    }
  }
  let adler32 = (s2 << 16) | s1
  write_u32_be(out, adler32)
  out.to_bytes()
}

///|
/// Encode a software RGBA8 `Framebuffer` into a deterministic, spec-compliant PNG byte buffer.
pub fn encode_png(fb : Framebuffer) -> Bytes {
  let row_bytes = fb.width * 4
  let scanline_buf = Buffer(capacity=fb.height * (row_bytes + 1))
  for y in 0..<fb.height {
    // Filter type 0 (None)
    scanline_buf.write_byte(b'\x00')
    let row_start = y * row_bytes
    for i in 0..<row_bytes {
      scanline_buf.write_byte(fb.pixels[row_start + i])
    }
  }
  let idat_payload = zlib_store(scanline_buf.to_bytes())

  let png = Buffer(capacity=idat_payload.length() + 128)
  // 8-byte PNG file signature
  png.write_byte(b'\x89')
  png.write_byte(b'\x50')
  png.write_byte(b'\x4E')
  png.write_byte(b'\x47')
  png.write_byte(b'\x0D')
  png.write_byte(b'\x0A')
  png.write_byte(b'\x1A')
  png.write_byte(b'\x0A')

  // IHDR chunk (13 bytes)
  let ihdr = Buffer(capacity=13)
  write_u32_be(ihdr, fb.width.reinterpret_as_uint())
  write_u32_be(ihdr, fb.height.reinterpret_as_uint())
  ihdr.write_byte(b'\x08') // Bit depth: 8
  ihdr.write_byte(b'\x06') // Color type: 6 (Truecolor with alpha / RGBA)
  ihdr.write_byte(b'\x00') // Compression: 0 (Deflate)
  ihdr.write_byte(b'\x00') // Filter: 0 (Adaptive)
  ihdr.write_byte(b'\x00') // Interlace: 0 (None)
  write_png_chunk(png, [b'I', b'H', b'D', b'R'], ihdr.to_bytes())

  // IDAT chunk
  write_png_chunk(png, [b'I', b'D', b'A', b'T'], idat_payload)

  // IEND chunk
  write_png_chunk(png, [b'I', b'E', b'N', b'D'], Bytes::make(0, b'\x00'))
  png.to_bytes()
}

///|
/// Encode a tightly-packed RGBA8 pixel buffer (`4 * width * height` bytes) into a
/// deterministic, spec-compliant PNG byte buffer.
pub fn encode_png_rgba(width : Int32, height : Int32, rgba : Bytes) -> Bytes {
  let w = if width < 1 { 1 } else { width }
  let h = if height < 1 { 1 } else { height }
  let expected = w * h * 4
  let pixels = FixedArray::make(expected, b'\x00')
  let n = if rgba.length() < expected { rgba.length() } else { expected }
  for i in 0..<n {
    pixels[i] = rgba[i]
  }
  encode_png(Framebuffer::from_rgba_pixels(w, h, pixels))
}
