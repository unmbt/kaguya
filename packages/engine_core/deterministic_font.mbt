///|
/// Deterministic cross-platform proportional TrueType-calibrated font metrics & anti-aliased
/// software glyph rasterizer for `HeadlessApp` and CI snapshots (100% pure MoonBit, `--target all`).
/// Eliminates OS-dependent DirectWrite / CoreText / FreeType metric drift and 5x7 blocky bitmap
/// width distortion so `audit_layout` clipping checks and PNG snapshots are bit-identical across
/// Windows, Linux, macOS, Wasm, and JS.

///|
/// Inter-calibrated proportional horizontal advance widths in 1000-UPM (units per em)
/// for printable ASCII (`0x20`..'~', 95 entries). Tabular digits (`0..9`) share uniform 580 UPM.
let deterministic_ascii_upm : FixedArray[Int32] = [
  278, // ' ' 0x20
   292, // '!' 0x21
   382, // '"' 0x22
   624, // '#' 0x23
   596, // '$' 0x24
   846, // '%' 0x25
   684, // '&' 0x26
   232, // '\'' 0x27
   354, // '(' 0x28
   354, // ')' 0x29
   472, // '*' 0x2A
   614, // '+' 0x2B
   276, // ',' 0x2C
   422, // '-' 0x2D
   276, // '.' 0x2E
   348, // '/' 0x2F
   580, // '0' 0x30
   580, // '1' 0x31
   580, // '2' 0x32
   580, // '3' 0x33
   580, // '4' 0x34
   580, // '5' 0x35
   580, // '6' 0x36
   580, // '7' 0x37
   580, // '8' 0x38
   580, // '9' 0x39
   278, // ':' 0x3A
   278, // ';' 0x3B
   614, // '<' 0x3C
   614, // '=' 0x3D
   614, // '>' 0x3E
   518, // '?' 0x3F
   918, // '@' 0x40
   668, // 'A' 0x41
   642, // 'B' 0x42
   714, // 'C' 0x43
   712, // 'D' 0x44
   602, // 'E' 0x45
   572, // 'F' 0x46
   742, // 'G' 0x47
   726, // 'H' 0x48
   274, // 'I' 0x49
   538, // 'J' 0x4A
   646, // 'K' 0x4B
   564, // 'L' 0x4C
   854, // 'M' 0x4D
   728, // 'N' 0x4E
   756, // 'O' 0x4F
   624, // 'P' 0x50
   756, // 'Q' 0x51
   642, // 'R' 0x52
   624, // 'S' 0x53
   616, // 'T' 0x54
   718, // 'U' 0x55
   668, // 'V' 0x56
   944, // 'W' 0x57
   654, // 'X' 0x58
   632, // 'Y' 0x59
   624, // 'Z' 0x5A
   348, // '[' 0x5B
   348, // '\\' 0x5C
   348, // ']' 0x5D
   560, // '^' 0x5E
   520, // '_' 0x5F
   330, // '`' 0x60
   548, // 'a' 0x61
   586, // 'b' 0x62
   532, // 'c' 0x63
   586, // 'd' 0x64
   554, // 'e' 0x65
   346, // 'f' 0x66
   582, // 'g' 0x67
   574, // 'h' 0x68
   252, // 'i' 0x69
   252, // 'j' 0x6A
   528, // 'k' 0x6B
   252, // 'l' 0x6C
   848, // 'm' 0x6D
   574, // 'n' 0x6E
   576, // 'o' 0x6F
   586, // 'p' 0x70
   586, // 'q' 0x71
   370, // 'r' 0x72
   514, // 's' 0x73
   366, // 't' 0x74
   574, // 'u' 0x75
   528, // 'v' 0x76
   774, // 'w' 0x77
   528, // 'x' 0x78
   528, // 'y' 0x79
   518, // 'z' 0x7A
   384, // '{' 0x7B
   284, // '|' 0x7C
   384, // '}' 0x7D
   614, // '~' 0x7E
]

///|
/// Return the deterministic TrueType-calibrated horizontal advance in 1000-UPM units for `ch`.
pub fn deterministic_ascii_advance_upm(ch : Char) -> Int32 {
  let cp = ch.to_int()
  if cp >= 0x20 && cp <= 0x7E {
    deterministic_ascii_upm[cp - 0x20]
  } else if cp == 0x09 {
    278 * 4
  } else if (cp >= 0x4E00 && cp <= 0x9FFF) ||
    (cp >= 0x3000 && cp <= 0x30FF) ||
    (cp >= 0xFF00 && cp <= 0xFFEF) {
    1000
  } else {
    580
  }
}

///|
fn weight_advance_scale(weight : @ui_protocol.FontWeight) -> Float {
  match weight {
    @ui_protocol.FontWeight::Bold => 1.05
    @ui_protocol.FontWeight::SemiBold => 1.03
    @ui_protocol.FontWeight::Medium => 1.015
    @ui_protocol.FontWeight::Regular => 1.0
  }
}

///|
/// Measure deterministic proportional advance width for a single grapheme cluster
/// using TrueType-calibrated 1000-UPM metrics.
pub fn measure_deterministic_cluster(
  cluster : String,
  font_size : Float,
  weight : @ui_protocol.FontWeight,
  monospace~ : Bool = false,
) -> Float {
  let effective = if font_size < (6.0 : Float) {
    (6.0 : Float)
  } else {
    font_size
  }
  let mut first_ch : Char? = None
  for ch in cluster {
    first_ch = Some(ch)
    break
  }
  match first_ch {
    None => 0.0
    Some(ch) => {
      let cp = ch.to_int()
      let upm = if monospace && cp >= 0x20 && cp <= 0x7E {
        (600.0 : Float)
      } else {
        Float::from_int(deterministic_ascii_advance_upm(ch))
      }
      effective * (upm / (1000.0 : Float)) * weight_advance_scale(weight)
    }
  }
}

///|
fn sample_bitmap_5x7(rows : FixedArray[Int32], fx : Float, fy : Float) -> Float {
  // Bilinear sample over the 5x7 canonical glyph shape to produce smooth anti-aliased
  // coverage values at arbitrary fractional font sizes and HiDPI scales.
  let gx = fx * (5.0 : Float) - (0.5 : Float)
  let gy = fy * (7.0 : Float) - (0.5 : Float)
  let x0 = gx.to_int()
  let y0 = gy.to_int()
  let x0f = Float::from_int(x0)
  let y0f = Float::from_int(y0)
  let tx = if gx < x0f {
    (0.0 : Float)
  } else if gx - x0f > (1.0 : Float) {
    (1.0 : Float)
  } else {
    gx - x0f
  }
  let ty = if gy < y0f {
    (0.0 : Float)
  } else if gy - y0f > (1.0 : Float) {
    (1.0 : Float)
  } else {
    gy - y0f
  }
  let bit_at = fn(ix : Int32, iy : Int32) -> Float {
    if ix < 0 || ix >= 5 || iy < 0 || iy >= 7 {
      return 0.0
    }
    if (rows[iy] & (1 << (4 - ix))) != 0 {
      1.0
    } else {
      0.0
    }
  }
  let c00 = bit_at(x0, y0)
  let c10 = bit_at(x0 + 1, y0)
  let c01 = bit_at(x0, y0 + 1)
  let c11 = bit_at(x0 + 1, y0 + 1)
  let top = c00 * ((1.0 : Float) - tx) + c10 * tx
  let bot = c01 * ((1.0 : Float) - tx) + c11 * tx
  top * ((1.0 : Float) - ty) + bot * ty
}

///|
/// Rasterize a single cluster using deterministic proportional TrueType-calibrated advances
/// and smooth bilinear anti-aliased 8-bit grayscale coverage (bit-identical across all OSes/targets).
pub fn rasterize_deterministic_glyph(
  cluster : String,
  font_size : Float,
  weight : @ui_protocol.FontWeight,
  monospace~ : Bool = false,
) -> RasterizedGlyph? {
  let adv = measure_deterministic_cluster(
    cluster,
    font_size,
    weight,
    monospace~,
  )
  let mut first_ch : Char? = None
  for ch in cluster {
    first_ch = Some(ch)
    break
  }
  let ch = match first_ch {
    Some(c) => c
    None => return None
  }
  if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
    return Some({
      width: 0,
      height: 0,
      bearing_x: 0,
      bearing_y: 0,
      advance: adv,
      alpha: Bytes::make(0, b'\x00'),
    })
  }
  let effective = if font_size < (6.0 : Float) {
    (6.0 : Float)
  } else {
    font_size
  }
  let gw = (adv * (0.86 : Float) + (0.5 : Float)).to_int()
  let w = if gw < 2 { 2 } else { gw }
  let gh = (effective * (0.78 : Float) + (0.5 : Float)).to_int()
  let h = if gh < 4 { 4 } else { gh }
  let rows = glyph_5x7(ch)
  let buf = FixedArray::make(w * h, b'\x00')
  let bold_boost : Float = match weight {
    @ui_protocol.FontWeight::Bold => 1.25
    @ui_protocol.FontWeight::SemiBold => 1.15
    @ui_protocol.FontWeight::Medium => 1.07
    @ui_protocol.FontWeight::Regular => 1.0
  }
  for py in 0..<h {
    let fy = (Float::from_int(py) + (0.5 : Float)) / Float::from_int(h)
    for px in 0..<w {
      let fx = (Float::from_int(px) + (0.5 : Float)) / Float::from_int(w)
      // 2x2 supersampled coverage for smooth anti-aliased edges.
      let dx = (0.25 : Float) / Float::from_int(w)
      let dy = (0.25 : Float) / Float::from_int(h)
      let cov = (
          sample_bitmap_5x7(rows, fx - dx, fy - dy) +
          sample_bitmap_5x7(rows, fx + dx, fy - dy) +
          sample_bitmap_5x7(rows, fx - dx, fy + dy) +
          sample_bitmap_5x7(rows, fx + dx, fy + dy)
        ) *
        (0.25 : Float) *
        bold_boost
      let clamped = if cov < (0.0 : Float) {
        (0.0 : Float)
      } else if cov > (1.0 : Float) {
        (1.0 : Float)
      } else {
        cov
      }
      let a = (clamped * (255.0 : Float) + (0.5 : Float)).to_int()
      buf[py * w + px] = (if a > 255 { 255 } else { a }).to_byte()
    }
  }
  let bx = ((adv - Float::from_int(w)) * (0.5 : Float)).to_int()
  let by = (effective * (0.14 : Float)).to_int()
  Some({
    width: w,
    height: h,
    bearing_x: if bx < 0 {
      0
    } else {
      bx
    },
    bearing_y: by,
    advance: adv,
    alpha: Bytes::from_array(buf),
  })
}

///|
/// Install the built-in deterministic proportional TrueType-calibrated headless font backend
/// so `HeadlessApp` layout, text wrapping, `audit_layout`, and PNG snapshots produce 100%
/// identical results across Windows, Linux, macOS, Wasm, and JS.
pub fn install_deterministic_headless_font() -> Unit {
  set_native_cluster_measurer_ex(
    Some(fn(cluster, font_size, weight, monospace) {
      measure_deterministic_cluster(cluster, font_size, weight, monospace~)
    }),
  )
  set_native_glyph_rasterizer_ex(
    Some(fn(cluster, font_size, weight, monospace) {
      rasterize_deterministic_glyph(cluster, font_size, weight, monospace~)
    }),
  )
}

///|
/// Clear the deterministic headless font hooks back to default engine settings.
pub fn uninstall_deterministic_headless_font() -> Unit {
  set_native_cluster_measurer(None)
  set_native_glyph_rasterizer(None)
}
