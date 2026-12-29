///|
/// SVG paint value parsed from `fill` / `stroke` attributes.
#derive(Eq, Debug)
pub(all) enum SvgPaint {
  None
  CurrentColor
  Color(@ui_protocol.Color)
}

///|
/// SMIL animation kind (`<animate>`, `<animateTransform>`, `<set>`).
#derive(Eq, Debug)
pub(all) enum SmilKind {
  Animate(attr~ : String)
  AnimateTransform(kind~ : String, additive_sum~ : Bool)
  Set(attr~ : String)
}

///|
/// Parsed SMIL keyframe animation attached to an SVG element (`line-md` compatible).
#derive(Eq, Debug)
pub(all) struct SmilAnimation {
  kind : SmilKind
  values : Array[String]
  begin_ms : Double
  dur_ms : Double
  freeze : Bool
  repeat_indefinite : Bool
  repeat_count : Double
  key_splines : Array[(Double, Double, Double, Double)]
}

///|
/// Vector geometry primitive inside an `SvgNode`.
#derive(Eq, Debug)
pub(all) enum SvgShape {
  Group
  Path(d~ : String)
  Circle(cx~ : Double, cy~ : Double, r~ : Double)
  Ellipse(cx~ : Double, cy~ : Double, rx~ : Double, ry~ : Double)
  Rect(
    x~ : Double,
    y~ : Double,
    w~ : Double,
    h~ : Double,
    rx~ : Double,
    ry~ : Double,
  )
  Line(x1~ : Double, y1~ : Double, x2~ : Double, y2~ : Double)
  Polyline(points~ : Array[(Double, Double)], closed~ : Bool)
}

///|
/// Parsed SVG DOM node retaining presentation attributes, transform, children, and SMIL timelines.
#derive(Eq, Debug)
pub(all) struct SvgNode {
  shape : SvgShape
  fill : SvgPaint?
  stroke : SvgPaint?
  stroke_width : Double?
  stroke_linecap : LineCap?
  stroke_linejoin : LineJoin?
  fill_rule : FillRule?
  opacity : Double?
  fill_opacity : Double?
  stroke_opacity : Double?
  stroke_dasharray : Array[Double]?
  stroke_dashoffset : Double?
  transform : Affine2D
  animations : Array[SmilAnimation]
  children : Array[SvgNode]
}

///|
/// Parsed SVG document ready for deterministic static or animated RGBA8 rasterization.
#derive(Eq, Debug)
pub struct SvgDocument {
  view_x : Double
  view_y : Double
  view_w : Double
  view_h : Double
  root : SvgNode
  animated : Bool
  indefinite : Bool
  duration_ms : Double
}

///|
/// Return whether this SVG contains any SMIL animations (`<animate>`, `<animateTransform>`, `<set>`).
pub fn SvgDocument::is_animated(self : SvgDocument) -> Bool {
  self.animated
}

///|
/// Return whether any SMIL animation repeats indefinitely (`repeatCount="indefinite"`).
pub fn SvgDocument::is_indefinite(self : SvgDocument) -> Bool {
  self.indefinite
}

///|
/// Finite total timeline duration in milliseconds (`0.0` for static SVGs).
pub fn SvgDocument::duration_ms(self : SvgDocument) -> Double {
  self.duration_ms
}

///|
/// ViewBox dimensions `(x, y, width, height)`.
pub fn SvgDocument::view_box(
  self : SvgDocument,
) -> (Double, Double, Double, Double) {
  (self.view_x, self.view_y, self.view_w, self.view_h)
}

///|
fn is_ws(ch : Char) -> Bool {
  ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r'
}

///|
fn is_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn to_lower_ascii(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    if ch >= 'A' && ch <= 'Z' {
      let lower = (ch.to_int() + 32).unsafe_to_char()
      buf.write_char(lower)
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
fn trim_ascii(s : String) -> String {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  let mut lo = 0
  let mut hi = chars.length()
  while lo < hi && is_ws(chars[lo]) {
    lo = lo + 1
  }
  while hi > lo && is_ws(chars[hi - 1]) {
    hi = hi - 1
  }
  let buf = StringBuilder()
  for i in lo..<hi {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
fn split_by_char(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder()
  for ch in s {
    if ch == sep {
      out.push(cur.to_string())
      cur.reset()
    } else {
      cur.write_char(ch)
    }
  }
  out.push(cur.to_string())
  out
}

///|
fn parse_double_opt(raw : String) -> Double? {
  let s = trim_ascii(raw)
  if s.length() == 0 {
    return None
  }
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  let (v, next_i, ok) = scan_number(chars, 0)
  if ok && next_i > 0 {
    Some(v)
  } else {
    None
  }
}

///|
fn scan_number(chars : Array[Char], start : Int32) -> (Double, Int32, Bool) {
  let n = chars.length()
  let mut i = start
  while i < n && (is_ws(chars[i]) || chars[i] == ',') {
    i = i + 1
  }
  if i >= n {
    return (0.0, i, false)
  }
  let mut sign = 1.0
  if chars[i] == '-' {
    sign = -1.0
    i = i + 1
  } else if chars[i] == '+' {
    i = i + 1
  }
  let mut int_part = 0.0
  let mut has_digits = false
  while i < n && is_digit(chars[i]) {
    has_digits = true
    int_part = int_part * 10.0 + (chars[i].to_int() - 48).to_double()
    i = i + 1
  }
  let mut frac_part = 0.0
  let mut frac_scale = 0.1
  if i < n && chars[i] == '.' {
    i = i + 1
    while i < n && is_digit(chars[i]) {
      has_digits = true
      frac_part = frac_part + (chars[i].to_int() - 48).to_double() * frac_scale
      frac_scale = frac_scale * 0.1
      i = i + 1
    }
  }
  if !has_digits {
    return (0.0, start, false)
  }
  let mut val = sign * (int_part + frac_part)
  if i < n && (chars[i] == 'e' || chars[i] == 'E') {
    let saved = i
    i = i + 1
    let mut exp_sign = 1
    if i < n && chars[i] == '-' {
      exp_sign = -1
      i = i + 1
    } else if i < n && chars[i] == '+' {
      i = i + 1
    }
    let mut exp_val = 0
    let mut has_exp = false
    while i < n && is_digit(chars[i]) {
      has_exp = true
      exp_val = exp_val * 10 + (chars[i].to_int() - 48)
      i = i + 1
    }
    if has_exp {
      let mut pow10 = 1.0
      let mut k = 0
      while k < exp_val && k < 30 {
        pow10 = pow10 * 10.0
        k = k + 1
      }
      if exp_sign < 0 {
        val = val / pow10
      } else {
        val = val * pow10
      }
    } else {
      i = saved
    }
  }
  (val, i, true)
}

///|
fn parse_number_list(s : String) -> Array[Double] {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  let out : Array[Double] = []
  let mut i = 0
  let n = chars.length()
  while i < n {
    let (v, next_i, ok) = scan_number(chars, i)
    if !ok {
      break
    }
    out.push(v)
    i = next_i
  }
  out
}

///|
fn parse_svg_time_ms(raw : String) -> Double {
  let s = to_lower_ascii(trim_ascii(raw))
  if s.length() == 0 {
    return 0.0
  }
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  let (v, next_i, ok) = scan_number(chars, 0)
  if !ok {
    return 0.0
  }
  let rest = StringBuilder()
  for k in next_i..<chars.length() {
    if !is_ws(chars[k]) {
      rest.write_char(chars[k])
    }
  }
  let unit = rest.to_string()
  if unit == "ms" {
    v
  } else if unit == "min" {
    v * 60000.0
  } else {
    // Default SVG time unit is seconds (`s` or bare).
    v * 1000.0
  }
}

///|
fn hex_nibble(ch : Char) -> Int32? {
  if ch >= '0' && ch <= '9' {
    Some(ch.to_int() - 48)
  } else if ch >= 'a' && ch <= 'f' {
    Some(ch.to_int() - 87)
  } else if ch >= 'A' && ch <= 'F' {
    Some(ch.to_int() - 55)
  } else {
    None
  }
}

///|
/// Parse an SVG color/paint attribute (`none`, `currentColor`, `#rgb`, `#rrggbb`, `#rrggbbaa`,
/// `rgb(...)`, `rgba(...)`, or common CSS named colors).
pub fn parse_svg_paint(raw : String) -> SvgPaint? {
  let s = to_lower_ascii(trim_ascii(raw))
  if s.length() == 0 {
    return None
  }
  if s == "none" {
    return Some(SvgPaint::None)
  }
  if s == "transparent" {
    return Some(SvgPaint::Color(@ui_protocol.Color::rgba(0, 0, 0, 0.0)))
  }
  if s == "currentcolor" {
    return Some(SvgPaint::CurrentColor)
  }
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  if chars[0] == '#' {
    let hex_len = chars.length() - 1
    if hex_len == 3 {
      match (hex_nibble(chars[1]), hex_nibble(chars[2]), hex_nibble(chars[3])) {
        (Some(r), Some(g), Some(b)) =>
          return Some(
            SvgPaint::Color(@ui_protocol.Color::rgb(r * 17, g * 17, b * 17)),
          )
        _ => return None
      }
    } else if hex_len == 6 || hex_len == 8 {
      let vals : Array[Int32] = []
      for k in 1..<=hex_len {
        match hex_nibble(chars[k]) {
          Some(n) => vals.push(n)
          None => return None
        }
      }
      let r = vals[0] * 16 + vals[1]
      let g = vals[2] * 16 + vals[3]
      let b = vals[4] * 16 + vals[5]
      if hex_len == 8 {
        let a = vals[6] * 16 + vals[7]
        return Some(
          SvgPaint::Color(
            @ui_protocol.Color::rgba(r, g, b, a.to_double() / 255.0),
          ),
        )
      }
      return Some(SvgPaint::Color(@ui_protocol.Color::rgb(r, g, b)))
    }
    return None
  }
  if s.has_prefix("rgb(") || s.has_prefix("rgba(") {
    let nums = parse_number_list(
      if s.has_prefix("rgba(") {
        slice_chars(chars, 5, chars.length())
      } else {
        slice_chars(chars, 4, chars.length())
      },
    )
    if nums.length() >= 3 {
      let r = nums[0].to_int()
      let g = nums[1].to_int()
      let b = nums[2].to_int()
      let a = if nums.length() >= 4 { nums[3] } else { 1.0 }
      return Some(SvgPaint::Color(@ui_protocol.Color::rgba(r, g, b, a)))
    }
    return None
  }
  match s {
    "black" => Some(SvgPaint::Color(@ui_protocol.Color::hex(0x000000U)))
    "white" => Some(SvgPaint::Color(@ui_protocol.Color::hex(0xFFFFFFU)))
    "red" => Some(SvgPaint::Color(@ui_protocol.Color::hex(0xEF4444U)))
    "green" => Some(SvgPaint::Color(@ui_protocol.Color::hex(0x22C55EU)))
    "blue" => Some(SvgPaint::Color(@ui_protocol.Color::hex(0x3B82F6U)))
    "yellow" => Some(SvgPaint::Color(@ui_protocol.Color::hex(0xEAB308U)))
    "orange" => Some(SvgPaint::Color(@ui_protocol.Color::hex(0xF97316U)))
    "purple" => Some(SvgPaint::Color(@ui_protocol.Color::hex(0xA855F7U)))
    "pink" => Some(SvgPaint::Color(@ui_protocol.Color::hex(0xEC4899U)))
    "cyan" => Some(SvgPaint::Color(@ui_protocol.Color::hex(0x06B6D4U)))
    "gray" | "grey" => Some(SvgPaint::Color(@ui_protocol.Color::hex(0x64748BU)))
    _ => None
  }
}

///|
fn slice_chars(chars : Array[Char], start : Int32, end : Int32) -> String {
  let buf = StringBuilder()
  let hi = if end > chars.length() { chars.length() } else { end }
  let lo = if start < 0 { 0 } else { start }
  for i in lo..<hi {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
/// Parse an SVG `transform` attribute (`translate`, `scale`, `rotate`, `skewX`, `skewY`, `matrix`).
pub fn parse_svg_transform(raw : String) -> Affine2D {
  let chars : Array[Char] = []
  for ch in raw {
    chars.push(ch)
  }
  let n = chars.length()
  let mut i = 0
  let mut mat = Affine2D::identity()
  while i < n {
    while i < n && (is_ws(chars[i]) || chars[i] == ',') {
      i = i + 1
    }
    if i >= n {
      break
    }
    let name_start = i
    while i < n && chars[i] != '(' && !is_ws(chars[i]) {
      i = i + 1
    }
    let fn_name = to_lower_ascii(slice_chars(chars, name_start, i))
    while i < n && chars[i] != '(' {
      i = i + 1
    }
    if i >= n {
      break
    }
    i = i + 1 // skip '('
    let arg_start = i
    while i < n && chars[i] != ')' {
      i = i + 1
    }
    let arg_str = slice_chars(chars, arg_start, i)
    if i < n && chars[i] == ')' {
      i = i + 1
    }
    let nums = parse_number_list(arg_str)
    let step = match fn_name {
      "translate" =>
        if nums.length() >= 2 {
          Affine2D::translate(nums[0], nums[1])
        } else if nums.length() == 1 {
          Affine2D::translate(nums[0], 0.0)
        } else {
          Affine2D::identity()
        }
      "scale" =>
        if nums.length() >= 2 {
          Affine2D::scale(nums[0], nums[1])
        } else if nums.length() == 1 {
          Affine2D::scale(nums[0], nums[0])
        } else {
          Affine2D::identity()
        }
      "rotate" =>
        if nums.length() >= 3 {
          Affine2D::rotate_around(nums[0], nums[1], nums[2])
        } else if nums.length() == 1 {
          Affine2D::rotate_deg(nums[0])
        } else {
          Affine2D::identity()
        }
      "skewx" =>
        if nums.length() >= 1 {
          Affine2D::skew_x(nums[0])
        } else {
          Affine2D::identity()
        }
      "skewy" =>
        if nums.length() >= 1 {
          Affine2D::skew_y(nums[0])
        } else {
          Affine2D::identity()
        }
      "matrix" =>
        if nums.length() >= 6 {
          {
            a: nums[0],
            b: nums[1],
            c: nums[2],
            d: nums[3],
            e: nums[4],
            f: nums[5],
          }
        } else {
          Affine2D::identity()
        }
      _ => Affine2D::identity()
    }
    mat = mat.multiply(step)
  }
  mat
}

///|
fn is_path_cmd(ch : Char) -> Bool {
  match ch {
    'M'
    | 'm'
    | 'L'
    | 'l'
    | 'H'
    | 'h'
    | 'V'
    | 'v'
    | 'C'
    | 'c'
    | 'S'
    | 's'
    | 'Q'
    | 'q'
    | 'T'
    | 't'
    | 'A'
    | 'a'
    | 'Z'
    | 'z' => true
    _ => false
  }
}

///|
fn scan_arc_flag(chars : Array[Char], start : Int32) -> (Bool, Int32, Bool) {
  let n = chars.length()
  let mut i = start
  while i < n && (is_ws(chars[i]) || chars[i] == ',') {
    i = i + 1
  }
  if i >= n {
    return (false, i, false)
  }
  if chars[i] == '0' {
    (false, i + 1, true)
  } else if chars[i] == '1' {
    (true, i + 1, true)
  } else {
    (false, start, false)
  }
}

///|
/// Parse an SVG `<path d="...">` command stream (supporting all 20 absolute/relative commands,
/// implicit repeats, omitted separators, and compact Iconify arc flags like `a2 2 0 012 2`).
pub fn parse_svg_path_d(d : String) -> VectorPath {
  let chars : Array[Char] = []
  for ch in d {
    chars.push(ch)
  }
  let n = chars.length()
  let pb = PathBuilder::new()
  let mut i = 0
  let mut cmd : Char = ' '
  let mut cx = 0.0
  let mut cy = 0.0
  let mut sx = 0.0
  let mut sy = 0.0
  let mut last_cp_x = 0.0
  let mut last_cp_y = 0.0
  let mut last_cmd : Char = ' '

  while i < n {
    while i < n && (is_ws(chars[i]) || chars[i] == ',') {
      i = i + 1
    }
    if i >= n {
      break
    }
    if is_path_cmd(chars[i]) {
      cmd = chars[i]
      i = i + 1
    } else if cmd == ' ' {
      break
    }
    match cmd {
      'Z' | 'z' => {
        pb.close()
        cx = sx
        cy = sy
        last_cmd = cmd
        cmd = ' '
      }
      'M' | 'm' => {
        let (x0, i1, ok1) = scan_number(chars, i)
        let (y0, i2, ok2) = scan_number(chars, i1)
        if !ok1 || !ok2 {
          break
        }
        i = i2
        let nx = if cmd == 'm' { cx + x0 } else { x0 }
        let ny = if cmd == 'm' { cy + y0 } else { y0 }
        pb.move_to(nx, ny)
        cx = nx
        cy = ny
        sx = nx
        sy = ny
        last_cmd = cmd
        // Subsequent coordinate pairs after M/m are treated as implicit L/l.
        cmd = if cmd == 'm' { 'l' } else { 'L' }
      }
      'L' | 'l' => {
        let (x0, i1, ok1) = scan_number(chars, i)
        let (y0, i2, ok2) = scan_number(chars, i1)
        if !ok1 || !ok2 {
          break
        }
        i = i2
        let nx = if cmd == 'l' { cx + x0 } else { x0 }
        let ny = if cmd == 'l' { cy + y0 } else { y0 }
        pb.line_to(nx, ny)
        cx = nx
        cy = ny
        last_cmd = cmd
      }
      'H' | 'h' => {
        let (x0, i1, ok1) = scan_number(chars, i)
        if !ok1 {
          break
        }
        i = i1
        let nx = if cmd == 'h' { cx + x0 } else { x0 }
        pb.line_to(nx, cy)
        cx = nx
        last_cmd = cmd
      }
      'V' | 'v' => {
        let (y0, i1, ok1) = scan_number(chars, i)
        if !ok1 {
          break
        }
        i = i1
        let ny = if cmd == 'v' { cy + y0 } else { y0 }
        pb.line_to(cx, ny)
        cy = ny
        last_cmd = cmd
      }
      'C' | 'c' => {
        let (x1, i1, ok1) = scan_number(chars, i)
        let (y1, i2, ok2) = scan_number(chars, i1)
        let (x2, i3, ok3) = scan_number(chars, i2)
        let (y2, i4, ok4) = scan_number(chars, i3)
        let (x, i5, ok5) = scan_number(chars, i4)
        let (y, i6, ok6) = scan_number(chars, i5)
        if !ok1 || !ok2 || !ok3 || !ok4 || !ok5 || !ok6 {
          break
        }
        i = i6
        let rel = cmd == 'c'
        let c1x = if rel { cx + x1 } else { x1 }
        let c1y = if rel { cy + y1 } else { y1 }
        let c2x = if rel { cx + x2 } else { x2 }
        let c2y = if rel { cy + y2 } else { y2 }
        let nx = if rel { cx + x } else { x }
        let ny = if rel { cy + y } else { y }
        pb.cubic_to(c1x, c1y, c2x, c2y, nx, ny)
        last_cp_x = c2x
        last_cp_y = c2y
        cx = nx
        cy = ny
        last_cmd = cmd
      }
      'S' | 's' => {
        let (x2, i1, ok1) = scan_number(chars, i)
        let (y2, i2, ok2) = scan_number(chars, i1)
        let (x, i3, ok3) = scan_number(chars, i2)
        let (y, i4, ok4) = scan_number(chars, i3)
        if !ok1 || !ok2 || !ok3 || !ok4 {
          break
        }
        i = i4
        let rel = cmd == 's'
        let (c1x, c1y) = if last_cmd == 'C' ||
          last_cmd == 'c' ||
          last_cmd == 'S' ||
          last_cmd == 's' {
          (2.0 * cx - last_cp_x, 2.0 * cy - last_cp_y)
        } else {
          (cx, cy)
        }
        let c2x = if rel { cx + x2 } else { x2 }
        let c2y = if rel { cy + y2 } else { y2 }
        let nx = if rel { cx + x } else { x }
        let ny = if rel { cy + y } else { y }
        pb.cubic_to(c1x, c1y, c2x, c2y, nx, ny)
        last_cp_x = c2x
        last_cp_y = c2y
        cx = nx
        cy = ny
        last_cmd = cmd
      }
      'Q' | 'q' => {
        let (x1, i1, ok1) = scan_number(chars, i)
        let (y1, i2, ok2) = scan_number(chars, i1)
        let (x, i3, ok3) = scan_number(chars, i2)
        let (y, i4, ok4) = scan_number(chars, i3)
        if !ok1 || !ok2 || !ok3 || !ok4 {
          break
        }
        i = i4
        let rel = cmd == 'q'
        let qx = if rel { cx + x1 } else { x1 }
        let qy = if rel { cy + y1 } else { y1 }
        let nx = if rel { cx + x } else { x }
        let ny = if rel { cy + y } else { y }
        pb.quad_to(qx, qy, nx, ny)
        last_cp_x = qx
        last_cp_y = qy
        cx = nx
        cy = ny
        last_cmd = cmd
      }
      'T' | 't' => {
        let (x, i1, ok1) = scan_number(chars, i)
        let (y, i2, ok2) = scan_number(chars, i1)
        if !ok1 || !ok2 {
          break
        }
        i = i2
        let rel = cmd == 't'
        let (qx, qy) = if last_cmd == 'Q' ||
          last_cmd == 'q' ||
          last_cmd == 'T' ||
          last_cmd == 't' {
          (2.0 * cx - last_cp_x, 2.0 * cy - last_cp_y)
        } else {
          (cx, cy)
        }
        let nx = if rel { cx + x } else { x }
        let ny = if rel { cy + y } else { y }
        pb.quad_to(qx, qy, nx, ny)
        last_cp_x = qx
        last_cp_y = qy
        cx = nx
        cy = ny
        last_cmd = cmd
      }
      'A' | 'a' => {
        let (rx, i1, ok1) = scan_number(chars, i)
        let (ry, i2, ok2) = scan_number(chars, i1)
        let (rot, i3, ok3) = scan_number(chars, i2)
        let (large, i4, ok4) = scan_arc_flag(chars, i3)
        let (sweep, i5, ok5) = scan_arc_flag(chars, i4)
        let (x, i6, ok6) = scan_number(chars, i5)
        let (y, i7, ok7) = scan_number(chars, i6)
        if !ok1 || !ok2 || !ok3 || !ok4 || !ok5 || !ok6 || !ok7 {
          break
        }
        i = i7
        let rel = cmd == 'a'
        let nx = if rel { cx + x } else { x }
        let ny = if rel { cy + y } else { y }
        pb.arc_to(rx, ry, rot, large, sweep, nx, ny)
        cx = nx
        cy = ny
        last_cmd = cmd
      }
      _ => break
    }
  }
  pb.build()
}

///|
priv struct XmlElement {
  tag : String
  attrs : Map[String, String]
  children : Array[XmlElement]
}

///|
fn parse_xml_elements(src : String) -> Array[XmlElement] {
  let chars : Array[Char] = []
  for ch in src {
    chars.push(ch)
  }
  let n = chars.length()
  let mut i = 0
  let stack : Array[XmlElement] = []
  let roots : Array[XmlElement] = []
  while i < n {
    while i < n && chars[i] != '<' {
      i = i + 1
    }
    if i >= n {
      break
    }
    i = i + 1 // skip '<'
    if i >= n {
      break
    }
    // Comment `<!-- ... -->` or XML declaration `<? ... ?>` or `<!DOCTYPE ...>`
    if chars[i] == '!' {
      if i + 2 < n && chars[i + 1] == '-' && chars[i + 2] == '-' {
        i = i + 3
        while i + 2 < n &&
              !(chars[i] == '-' && chars[i + 1] == '-' && chars[i + 2] == '>') {
          i = i + 1
        }
        i = i + 3
      } else {
        while i < n && chars[i] != '>' {
          i = i + 1
        }
        i = i + 1
      }
      continue
    }
    if chars[i] == '?' {
      while i < n && chars[i] != '>' {
        i = i + 1
      }
      i = i + 1
      continue
    }
    // Closing tag `</tag>`
    if chars[i] == '/' {
      while i < n && chars[i] != '>' {
        i = i + 1
      }
      if i < n {
        i = i + 1
      }
      if stack.length() > 0 {
        let finished = stack.pop().unwrap()
        if stack.length() > 0 {
          stack[stack.length() - 1].children.push(finished)
        } else {
          roots.push(finished)
        }
      }
      continue
    }
    // Opening tag name
    let tag_start = i
    while i < n && !is_ws(chars[i]) && chars[i] != '/' && chars[i] != '>' {
      i = i + 1
    }
    let tag = to_lower_ascii(slice_chars(chars, tag_start, i))
    let attrs : Map[String, String] = Map([])
    let mut self_closing = false
    while i < n {
      while i < n && is_ws(chars[i]) {
        i = i + 1
      }
      if i >= n {
        break
      }
      if chars[i] == '/' {
        self_closing = true
        i = i + 1
        if i < n && chars[i] == '>' {
          i = i + 1
        }
        break
      }
      if chars[i] == '>' {
        i = i + 1
        break
      }
      let k_start = i
      while i < n &&
            !is_ws(chars[i]) &&
            chars[i] != '=' &&
            chars[i] != '/' &&
            chars[i] != '>' {
        i = i + 1
      }
      let key = to_lower_ascii(slice_chars(chars, k_start, i))
      while i < n && is_ws(chars[i]) {
        i = i + 1
      }
      let mut val = ""
      if i < n && chars[i] == '=' {
        i = i + 1
        while i < n && is_ws(chars[i]) {
          i = i + 1
        }
        if i < n && (chars[i] == '"' || chars[i] == '\'') {
          let quote = chars[i]
          i = i + 1
          let v_start = i
          while i < n && chars[i] != quote {
            i = i + 1
          }
          val = slice_chars(chars, v_start, i)
          if i < n && chars[i] == quote {
            i = i + 1
          }
        } else {
          let v_start = i
          while i < n && !is_ws(chars[i]) && chars[i] != '>' && chars[i] != '/' {
            i = i + 1
          }
          val = slice_chars(chars, v_start, i)
        }
      }
      if key.length() > 0 {
        attrs[key] = val
      }
    }
    let elem : XmlElement = { tag, attrs, children: [], }
    if self_closing {
      if stack.length() > 0 {
        stack[stack.length() - 1].children.push(elem)
      } else {
        roots.push(elem)
      }
    } else {
      stack.push(elem)
    }
  }
  while stack.length() > 0 {
    let finished = stack.pop().unwrap()
    if stack.length() > 0 {
      stack[stack.length() - 1].children.push(finished)
    } else {
      roots.push(finished)
    }
  }
  roots
}

///|
fn parse_key_splines(raw : String) -> Array[(Double, Double, Double, Double)] {
  let out : Array[(Double, Double, Double, Double)] = []
  for part in split_by_char(raw, ';') {
    let nums = parse_number_list(part)
    if nums.length() >= 4 {
      out.push((nums[0], nums[1], nums[2], nums[3]))
    }
  }
  out
}

///|
fn parse_smil_element(el : XmlElement) -> SmilAnimation? {
  let attr_name = match el.attrs.get("attributename") {
    Some(s) => to_lower_ascii(trim_ascii(s))
    None => ""
  }
  let kind : SmilKind = match el.tag {
    "animate" => SmilKind::Animate(attr=attr_name)
    "animatetransform" => {
      let tk = match el.attrs.get("type") {
        Some(s) => to_lower_ascii(trim_ascii(s))
        None => "translate"
      }
      let add_sum = match el.attrs.get("additive") {
        Some(s) => to_lower_ascii(trim_ascii(s)) == "sum"
        None => false
      }
      SmilKind::AnimateTransform(kind=tk, additive_sum=add_sum)
    }
    "set" => SmilKind::Set(attr=attr_name)
    _ => return None
  }
  let values : Array[String] = []
  match el.attrs.get("values") {
    Some(vs) =>
      for part in split_by_char(vs, ';') {
        let p = trim_ascii(part)
        if p.length() > 0 {
          values.push(p)
        }
      }
    None => {
      if el.attrs.get("from") is Some(f) {
        values.push(trim_ascii(f))
      }
      if el.attrs.get("to") is Some(t) {
        values.push(trim_ascii(t))
      }
    }
  }
  let begin_ms = match el.attrs.get("begin") {
    Some(s) => parse_svg_time_ms(s)
    None => 0.0
  }
  let dur_ms = match el.attrs.get("dur") {
    Some(s) => parse_svg_time_ms(s)
    None => 0.0
  }
  let freeze = match el.attrs.get("fill") {
    Some(s) => to_lower_ascii(trim_ascii(s)) == "freeze"
    None => false
  }
  let (repeat_indefinite, repeat_count) = match el.attrs.get("repeatcount") {
    Some(s) => {
      let lo = to_lower_ascii(trim_ascii(s))
      if lo == "indefinite" {
        (true, 0.0)
      } else {
        match parse_double_opt(lo) {
          Some(c) if c > 0.0 => (false, c)
          _ => (false, 1.0)
        }
      }
    }
    None => (false, 1.0)
  }
  let key_splines = match el.attrs.get("keysplines") {
    Some(ks) => parse_key_splines(ks)
    None => []
  }
  Some({
    kind,
    values,
    begin_ms,
    dur_ms,
    freeze,
    repeat_indefinite,
    repeat_count,
    key_splines,
  })
}

///|
fn parse_inline_style(raw : String, out : Map[String, String]) -> Unit {
  for decl in split_by_char(raw, ';') {
    let parts = split_by_char(decl, ':')
    if parts.length() >= 2 {
      let k = to_lower_ascii(trim_ascii(parts[0]))
      let v = trim_ascii(parts[1])
      if k.length() > 0 && v.length() > 0 {
        out[k] = v
      }
    }
  }
}

///|
fn parse_points_attr(raw : String) -> Array[(Double, Double)] {
  let nums = parse_number_list(raw)
  let pts : Array[(Double, Double)] = []
  let mut i = 0
  while i + 1 < nums.length() {
    pts.push((nums[i], nums[i + 1]))
    i = i + 2
  }
  pts
}

///|
fn convert_xml_node(el : XmlElement) -> SvgNode? {
  let merged_attrs : Map[String, String] = Map([])
  el.attrs.each(fn(k, v) { merged_attrs[k] = v })
  if el.attrs.get("style") is Some(st) {
    parse_inline_style(st, merged_attrs)
  }
  let attr_num = fn(name : String, def : Double) -> Double {
    match merged_attrs.get(name) {
      Some(v) =>
        match parse_double_opt(v) {
          Some(n) => n
          None => def
        }
      None => def
    }
  }
  let shape : SvgShape = match el.tag {
    "svg" | "g" => SvgShape::Group
    "path" =>
      SvgShape::Path(
        d=match merged_attrs.get("d") {
          Some(s) => s
          None => ""
        },
      )
    "circle" =>
      SvgShape::Circle(
        cx=attr_num("cx", 0.0),
        cy=attr_num("cy", 0.0),
        r=attr_num("r", 0.0),
      )
    "ellipse" =>
      SvgShape::Ellipse(
        cx=attr_num("cx", 0.0),
        cy=attr_num("cy", 0.0),
        rx=attr_num("rx", 0.0),
        ry=attr_num("ry", 0.0),
      )
    "rect" =>
      SvgShape::Rect(
        x=attr_num("x", 0.0),
        y=attr_num("y", 0.0),
        w=attr_num("width", 0.0),
        h=attr_num("height", 0.0),
        rx=attr_num("rx", 0.0),
        ry=attr_num("ry", 0.0),
      )
    "line" =>
      SvgShape::Line(
        x1=attr_num("x1", 0.0),
        y1=attr_num("y1", 0.0),
        x2=attr_num("x2", 0.0),
        y2=attr_num("y2", 0.0),
      )
    "polyline" =>
      SvgShape::Polyline(
        points=match merged_attrs.get("points") {
          Some(s) => parse_points_attr(s)
          None => []
        },
        closed=false,
      )
    "polygon" =>
      SvgShape::Polyline(
        points=match merged_attrs.get("points") {
          Some(s) => parse_points_attr(s)
          None => []
        },
        closed=true,
      )
    _ => return None
  }
  let fill = match merged_attrs.get("fill") {
    Some(s) => parse_svg_paint(s)
    None => None
  }
  let stroke = match merged_attrs.get("stroke") {
    Some(s) => parse_svg_paint(s)
    None => None
  }
  let stroke_width = match merged_attrs.get("stroke-width") {
    Some(s) => parse_double_opt(s)
    None => None
  }
  let stroke_linecap : LineCap? = match merged_attrs.get("stroke-linecap") {
    Some(s) =>
      match to_lower_ascii(trim_ascii(s)) {
        "round" => Some(LineCap::Round)
        "square" => Some(LineCap::Square)
        "butt" => Some(LineCap::Butt)
        _ => None
      }
    None => None
  }
  let stroke_linejoin : LineJoin? = match merged_attrs.get("stroke-linejoin") {
    Some(s) =>
      match to_lower_ascii(trim_ascii(s)) {
        "round" => Some(LineJoin::Round)
        "bevel" => Some(LineJoin::Bevel)
        "miter" => Some(LineJoin::Miter)
        _ => None
      }
    None => None
  }
  let fill_rule : FillRule? = match merged_attrs.get("fill-rule") {
    Some(s) =>
      match to_lower_ascii(trim_ascii(s)) {
        "evenodd" => Some(FillRule::EvenOdd)
        "nonzero" => Some(FillRule::NonZero)
        _ => None
      }
    None => None
  }
  let opacity = match merged_attrs.get("opacity") {
    Some(s) => parse_double_opt(s)
    None => None
  }
  let fill_opacity = match merged_attrs.get("fill-opacity") {
    Some(s) => parse_double_opt(s)
    None => None
  }
  let stroke_opacity = match merged_attrs.get("stroke-opacity") {
    Some(s) => parse_double_opt(s)
    None => None
  }
  let stroke_dasharray = match merged_attrs.get("stroke-dasharray") {
    Some(s) => {
      let lo = to_lower_ascii(trim_ascii(s))
      if lo == "none" {
        Some([])
      } else {
        Some(parse_number_list(s))
      }
    }
    None => None
  }
  let stroke_dashoffset = match merged_attrs.get("stroke-dashoffset") {
    Some(s) => parse_double_opt(s)
    None => None
  }
  let transform = match merged_attrs.get("transform") {
    Some(s) => parse_svg_transform(s)
    None => Affine2D::identity()
  }
  let animations : Array[SmilAnimation] = []
  let children : Array[SvgNode] = []
  for ch in el.children {
    if ch.tag == "animate" || ch.tag == "animatetransform" || ch.tag == "set" {
      if parse_smil_element(ch) is Some(anim) {
        animations.push(anim)
      }
    } else if ch.tag != "defs" && ch.tag != "title" && ch.tag != "desc" {
      if convert_xml_node(ch) is Some(child_node) {
        children.push(child_node)
      }
    }
  }
  Some({
    shape,
    fill,
    stroke,
    stroke_width,
    stroke_linecap,
    stroke_linejoin,
    fill_rule,
    opacity,
    fill_opacity,
    stroke_opacity,
    stroke_dasharray,
    stroke_dashoffset,
    transform,
    animations,
    children,
  })
}

///|
fn collect_timeline_info(
  node : SvgNode,
  has_anim : Ref[Bool],
  indef : Ref[Bool],
  max_end : Ref[Double],
) -> Unit {
  for a in node.animations {
    has_anim.val = true
    if a.repeat_indefinite {
      indef.val = true
      let cycle_end = a.begin_ms + a.dur_ms
      if cycle_end > max_end.val {
        max_end.val = cycle_end
      }
    } else {
      let end_t = a.begin_ms + a.dur_ms * a.repeat_count
      if end_t > max_end.val {
        max_end.val = end_t
      }
    }
  }
  for ch in node.children {
    collect_timeline_info(ch, has_anim, indef, max_end)
  }
}

///|
/// Parse an SVG markup string (Iconify / `line-md` compatible) into a reusable `SvgDocument`.
pub fn SvgDocument::parse(markup : String) -> SvgDocument {
  let roots = parse_xml_elements(markup)
  let mut svg_el : XmlElement? = None
  for r in roots {
    if r.tag == "svg" {
      svg_el = Some(r)
      break
    }
  }
  let el = match svg_el {
    Some(e) => e
    None =>
      if roots.length() > 0 {
        { tag: "svg", attrs: Map([]), children: roots, }
      } else {
        { tag: "svg", attrs: Map([]), children: [], }
      }
  }
  let mut vx = 0.0
  let mut vy = 0.0
  let mut vw = 24.0
  let mut vh = 24.0
  if el.attrs.get("viewbox") is Some(vb) {
    let nums = parse_number_list(vb)
    if nums.length() >= 4 && nums[2] > 0.0 && nums[3] > 0.0 {
      vx = nums[0]
      vy = nums[1]
      vw = nums[2]
      vh = nums[3]
    }
  } else {
    if el.attrs.get("width") is Some(ws) {
      if parse_double_opt(ws) is Some(w) && w > 0.0 {
        vw = w
      }
    }
    if el.attrs.get("height") is Some(hs) {
      if parse_double_opt(hs) is Some(h) && h > 0.0 {
        vh = h
      }
    }
  }
  let root = match convert_xml_node(el) {
    Some(n) => n
    None =>
      {
        shape: SvgShape::Group,
        fill: None,
        stroke: None,
        stroke_width: None,
        stroke_linecap: None,
        stroke_linejoin: None,
        fill_rule: None,
        opacity: None,
        fill_opacity: None,
        stroke_opacity: None,
        stroke_dasharray: None,
        stroke_dashoffset: None,
        transform: Affine2D::identity(),
        animations: [],
        children: [],
      }
  }
  let has_anim = Ref(false)
  let indef = Ref(false)
  let max_end = Ref(0.0)
  collect_timeline_info(root, has_anim, indef, max_end)
  {
    view_x: vx,
    view_y: vy,
    view_w: vw,
    view_h: vh,
    root,
    animated: has_anim.val,
    indefinite: indef.val,
    duration_ms: max_end.val,
  }
}

///|
/// Evaluate a 1D cubic Bezier easing curve `(x1, y1, x2, y2)` at `x` via Newton/bisection.
pub fn eval_cubic_bezier(
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  x : Double,
) -> Double {
  if x <= 0.0 {
    return 0.0
  }
  if x >= 1.0 {
    return 1.0
  }
  let sample_x = fn(t : Double) -> Double {
    let inv = 1.0 - t
    3.0 * inv * inv * t * x1 + 3.0 * inv * t * t * x2 + t * t * t
  }
  let sample_y = fn(t : Double) -> Double {
    let inv = 1.0 - t
    3.0 * inv * inv * t * y1 + 3.0 * inv * t * t * y2 + t * t * t
  }
  let mut lo = 0.0
  let mut hi = 1.0
  let mut t = x
  for _ in 0..<10 {
    let est = sample_x(t)
    if (est - x).abs() < 1.0e-5 {
      break
    }
    if est < x {
      lo = t
    } else {
      hi = t
    }
    t = 0.5 * (lo + hi)
  }
  sample_y(t)
}

///|
fn sample_smil_progress(anim : SmilAnimation, time_ms : Double) -> Double? {
  if time_ms < anim.begin_ms {
    return None
  }
  let local_t = time_ms - anim.begin_ms
  if anim.dur_ms <= 1.0e-6 {
    if anim.freeze || local_t == 0.0 {
      return Some(1.0)
    }
    return None
  }
  if anim.repeat_indefinite {
    return Some(local_t % anim.dur_ms / anim.dur_ms)
  }
  let total_dur = anim.dur_ms * anim.repeat_count
  if local_t >= total_dur {
    if anim.freeze {
      return Some(1.0)
    }
    return None
  }
  Some(local_t % anim.dur_ms / anim.dur_ms)
}

///|
fn eval_smil_numbers(anim : SmilAnimation, prog : Double) -> Array[Double] {
  let n = anim.values.length()
  if n == 0 {
    return []
  }
  if n == 1 {
    return parse_number_list(anim.values[0])
  }
  let seg_count = n - 1
  let scaled = clamp_d(prog, 0.0, 1.0) * seg_count.to_double()
  let seg_idx = {
    let k = scaled.floor().to_int()
    if k >= seg_count {
      seg_count - 1
    } else if k < 0 {
      0
    } else {
      k
    }
  }
  let raw_f = clamp_d(scaled - seg_idx.to_double(), 0.0, 1.0)
  let f = if seg_idx < anim.key_splines.length() {
    let (x1, y1, x2, y2) = anim.key_splines[seg_idx]
    eval_cubic_bezier(x1, y1, x2, y2, raw_f)
  } else {
    raw_f
  }
  let a = parse_number_list(anim.values[seg_idx])
  let b = parse_number_list(anim.values[seg_idx + 1])
  let m = if a.length() < b.length() { a.length() } else { b.length() }
  let out : Array[Double] = []
  for i in 0..<m {
    out.push(a[i] + (b[i] - a[i]) * f)
  }
  out
}

///|
priv struct InheritedSvgStyle {
  fill : SvgPaint
  stroke : SvgPaint
  stroke_width : Double
  stroke_linecap : LineCap
  stroke_linejoin : LineJoin
  fill_rule : FillRule
  opacity : Double
  fill_opacity : Double
  stroke_opacity : Double
  stroke_dasharray : Array[Double]
  stroke_dashoffset : Double
}

///|
fn resolve_svg_paint(
  paint : SvgPaint,
  current_color : @ui_protocol.Color,
) -> @ui_protocol.Color? {
  match paint {
    SvgPaint::None => None
    SvgPaint::CurrentColor => Some(current_color)
    SvgPaint::Color(c) => Some(c)
  }
}

///|
fn render_svg_node(
  node : SvgNode,
  parent_mat : Affine2D,
  parent_style : InheritedSvgStyle,
  time_ms : Double,
  current_color : @ui_protocol.Color,
  canvas : VectorCanvas,
) -> Unit {
  let mut fill = match node.fill {
    Some(p) => p
    None => parent_style.fill
  }
  let mut stroke = match node.stroke {
    Some(p) => p
    None => parent_style.stroke
  }
  let mut stroke_width = match node.stroke_width {
    Some(w) => w
    None => parent_style.stroke_width
  }
  let stroke_linecap = match node.stroke_linecap {
    Some(c) => c
    None => parent_style.stroke_linecap
  }
  let stroke_linejoin = match node.stroke_linejoin {
    Some(j) => j
    None => parent_style.stroke_linejoin
  }
  let fill_rule = match node.fill_rule {
    Some(r) => r
    None => parent_style.fill_rule
  }
  let mut local_opacity = match node.opacity {
    Some(o) => o
    None => 1.0
  }
  let mut fill_opacity = match node.fill_opacity {
    Some(o) => o
    None => parent_style.fill_opacity
  }
  let mut stroke_opacity = match node.stroke_opacity {
    Some(o) => o
    None => parent_style.stroke_opacity
  }
  let mut stroke_dasharray = match node.stroke_dasharray {
    Some(da) => da
    None => parent_style.stroke_dasharray
  }
  let mut stroke_dashoffset = match node.stroke_dashoffset {
    Some(off) => off
    None => parent_style.stroke_dashoffset
  }
  let mut local_mat = node.transform
  let mut override_r : Double? = None
  let mut override_d : String? = None

  // Apply active SMIL animations in document order.
  for anim in node.animations {
    match sample_smil_progress(anim, time_ms) {
      None => ()
      Some(prog) =>
        match anim.kind {
          SmilKind::Set(attr~) =>
            if anim.values.length() > 0 {
              let v = anim.values[anim.values.length() - 1]
              match attr {
                "opacity" =>
                  if parse_double_opt(v) is Some(x) {
                    local_opacity = x
                  }
                "fill-opacity" =>
                  if parse_double_opt(v) is Some(x) {
                    fill_opacity = x
                  }
                "stroke-opacity" =>
                  if parse_double_opt(v) is Some(x) {
                    stroke_opacity = x
                  }
                "stroke-dashoffset" =>
                  if parse_double_opt(v) is Some(x) {
                    stroke_dashoffset = x
                  }
                "fill" => if parse_svg_paint(v) is Some(p) { fill = p }
                "stroke" => if parse_svg_paint(v) is Some(p) { stroke = p }
                _ => ()
              }
            }
          SmilKind::Animate(attr~) =>
            if attr == "d" {
              if anim.values.length() >= 2 {
                override_d = Some(
                  if prog >= 0.5 {
                    anim.values[anim.values.length() - 1]
                  } else {
                    anim.values[0]
                  },
                )
              }
            } else if attr == "stroke-dasharray" {
              let nums = eval_smil_numbers(anim, prog)
              stroke_dasharray = nums
            } else {
              let nums = eval_smil_numbers(anim, prog)
              if nums.length() >= 1 {
                let v = nums[0]
                match attr {
                  "stroke-dashoffset" => stroke_dashoffset = v
                  "stroke-width" => stroke_width = v
                  "opacity" => local_opacity = v
                  "fill-opacity" => fill_opacity = v
                  "stroke-opacity" => stroke_opacity = v
                  "r" => override_r = Some(v)
                  _ => ()
                }
              }
            }
          SmilKind::AnimateTransform(kind~, additive_sum~) => {
            let nums = eval_smil_numbers(anim, prog)
            let anim_mat = match kind {
              "rotate" =>
                if nums.length() >= 3 {
                  Affine2D::rotate_around(nums[0], nums[1], nums[2])
                } else if nums.length() >= 1 {
                  Affine2D::rotate_deg(nums[0])
                } else {
                  Affine2D::identity()
                }
              "translate" =>
                if nums.length() >= 2 {
                  Affine2D::translate(nums[0], nums[1])
                } else if nums.length() >= 1 {
                  Affine2D::translate(nums[0], 0.0)
                } else {
                  Affine2D::identity()
                }
              "scale" =>
                if nums.length() >= 2 {
                  Affine2D::scale(nums[0], nums[1])
                } else if nums.length() >= 1 {
                  Affine2D::scale(nums[0], nums[0])
                } else {
                  Affine2D::identity()
                }
              _ => Affine2D::identity()
            }
            if additive_sum {
              local_mat = local_mat.multiply(anim_mat)
            } else {
              local_mat = anim_mat
            }
          }
        }
    }
  }

  let eff_opacity = clamp_d(parent_style.opacity * local_opacity, 0.0, 1.0)
  if eff_opacity <= 0.001 {
    return
  }
  let cur_mat = parent_mat.multiply(local_mat)
  let next_style : InheritedSvgStyle = {
    fill,
    stroke,
    stroke_width,
    stroke_linecap,
    stroke_linejoin,
    fill_rule,
    opacity: eff_opacity,
    fill_opacity,
    stroke_opacity,
    stroke_dasharray,
    stroke_dashoffset,
  }

  let shape_path : VectorPath? = match node.shape {
    SvgShape::Group => None
    SvgShape::Path(d~) => {
      let src_d = match override_d {
        Some(od) => od
        None => d
      }
      Some(parse_svg_path_d(src_d))
    }
    SvgShape::Circle(cx~, cy~, r~) => {
      let rr = match override_r {
        Some(or_) => or_
        None => r
      }
      let pb = PathBuilder::new()
      pb.add_circle(cx, cy, rr)
      Some(pb.build())
    }
    SvgShape::Ellipse(cx~, cy~, rx~, ry~) => {
      let pb = PathBuilder::new()
      pb.add_ellipse(cx, cy, rx, ry)
      Some(pb.build())
    }
    SvgShape::Rect(x~, y~, w~, h~, rx~, ry~) => {
      let pb = PathBuilder::new()
      pb.add_rect(x, y, w, h, rx~, ry~)
      Some(pb.build())
    }
    SvgShape::Line(x1~, y1~, x2~, y2~) => {
      let pb = PathBuilder::new()
      pb.add_line(x1, y1, x2, y2)
      Some(pb.build())
    }
    SvgShape::Polyline(points~, closed~) => {
      let pb = PathBuilder::new()
      pb.add_polyline(points, closed~)
      Some(pb.build())
    }
  }

  if shape_path is Some(raw_path) {
    let world_path = raw_path.transformed(cur_mat)
    if resolve_svg_paint(fill, current_color) is Some(fc) {
      let f_op = eff_opacity * clamp_d(fill_opacity, 0.0, 1.0)
      if f_op > 0.001 {
        canvas.fill_path(
          world_path,
          VectorPaint::Solid(fc),
          rule=fill_rule,
          opacity=f_op,
        )
      }
    }
    if resolve_svg_paint(stroke, current_color) is Some(sc) &&
      stroke_width > 0.0 {
      let s_op = eff_opacity * clamp_d(stroke_opacity, 0.0, 1.0)
      if s_op > 0.001 {
        let scale = cur_mat.approx_scale()
        // Apply dasharray/dashoffset in local SVG viewBox units before matrix scale so
        // line-md `stroke-dasharray="64"` values match viewBox coordinates accurately!
        let stroked_world = if stroke_dasharray.length() > 0 {
          dash_vector_path(raw_path, stroke_dasharray, stroke_dashoffset).transformed(
            cur_mat,
          )
        } else {
          world_path
        }
        canvas.stroke_path(stroked_world, {
          paint: VectorPaint::Solid(sc),
          width: stroke_width * scale,
          cap: stroke_linecap,
          join: stroke_linejoin,
          opacity: s_op,
          dasharray: [],
          dashoffset: 0.0,
        })
      }
    }
  }

  for ch in node.children {
    render_svg_node(ch, cur_mat, next_style, time_ms, current_color, canvas)
  }
}

///|
/// Rasterize this `SvgDocument` at deterministic timeline timestamp `time_ms` into a `VectorCanvas`.
pub fn SvgDocument::render_to_canvas(
  self : SvgDocument,
  canvas : VectorCanvas,
  time_ms~ : Double = 0.0,
  current_color~ : @ui_protocol.Color = @ui_protocol.Color::hex(0x0F172AU),
) -> Unit {
  canvas.clear()
  let cw = canvas.width().to_double()
  let ch = canvas.height().to_double()
  let sx = cw / self.view_w
  let sy = ch / self.view_h
  let scale = if sx < sy { sx } else { sy }
  let pad_x = (cw - self.view_w * scale) * 0.5
  let pad_y = (ch - self.view_h * scale) * 0.5
  let view_mat = Affine2D::translate(pad_x, pad_y)
    .multiply(Affine2D::scale(scale, scale))
    .multiply(Affine2D::translate(-self.view_x, -self.view_y))
  let default_style : InheritedSvgStyle = {
    fill: SvgPaint::CurrentColor,
    stroke: SvgPaint::None,
    stroke_width: 1.0,
    stroke_linecap: LineCap::Butt,
    stroke_linejoin: LineJoin::Miter,
    fill_rule: FillRule::NonZero,
    opacity: 1.0,
    fill_opacity: 1.0,
    stroke_opacity: 1.0,
    stroke_dasharray: [],
    stroke_dashoffset: 0.0,
  }
  render_svg_node(
    self.root,
    view_mat,
    default_style,
    time_ms,
    current_color,
    canvas,
  )
}

///|
/// Rasterize this `SvgDocument` at `time_ms` directly to straight-alpha RGBA8 `Bytes`.
pub fn SvgDocument::render_rgba(
  self : SvgDocument,
  width : Int32,
  height : Int32,
  time_ms~ : Double = 0.0,
  current_color~ : @ui_protocol.Color = @ui_protocol.Color::hex(0x0F172AU),
) -> Bytes {
  let canvas = VectorCanvas::new(width, height)
  self.render_to_canvas(canvas, time_ms~, current_color~)
  canvas.to_rgba_bytes()
}
