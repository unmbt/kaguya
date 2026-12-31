///|
/// All 10 painting/inking instruments displayed in the bottom dock.
#derive(Eq, Hash, Debug)
pub(all) enum DrawTool {
  Pen
  Brush
  Marker
  Pencil
  Eraser
  Spray
  Airbrush
  Bucket
  LassoFill
  Smudge
}

///|
/// Active interaction mode on the infinite canvas.
#derive(Eq, Hash, Debug)
pub(all) enum DrawMode {
  Tool(DrawTool)
  Select
  Shape
  Eyedropper
  Hand
}

///|
/// Geometric shape presets available under the Shapes rail tool (`U`).
#derive(Eq, Hash, Debug)
pub(all) enum ShapeKind {
  Line
  Arrow
  Rect
  Ellipse
}

///|
/// Paper background grid/pattern modes (`G` cycles).
#derive(Eq, Hash, Debug)
pub(all) enum PaperStyle {
  Plain
  Dots
  Lines
  Squares
}

///|
/// Layer compositing blend modes.
#derive(Eq, Hash, Debug)
pub(all) enum LayerBlendMode {
  Normal
  Multiply
  Screen
  Overlay
}

///|
/// Active symmetry guide & stroke replication mode (`Y` toggles).
#derive(Eq, Debug)
pub(all) enum SymmetryMode {
  Off
  Mirror
  Radial(segments~ : Int32, mirror_each~ : Bool)
}

///|
/// Floating popover panels anchored to the chrome.
#derive(Eq, Hash, Debug)
pub(all) enum PopoverKind {
  None
  Layers
  Brush
  Color
  Symmetry
  Shape
  More
  Recording
  Export
  Shortcuts
}

///|
/// Per-tool configurable brush parameters.
#derive(Eq, Debug)
pub(all) struct ToolSettings {
  mut size : Double
  mut opacity : Double
  mut hardness : Double
  mut streamline : Double
  mut density : Double
  mut scatter : Double
  mut tolerance : Int32
}

///|
/// Metadata for each of the 10 paint tools.
pub(all) struct ToolSpec {
  tool : DrawTool
  id : String
  name : String
  shortcut : String
  min_size : Double
  max_size : Double
  default_size : Double
  default_opacity : Double
  default_hardness : Double
  default_streamline : Double
  default_density : Double
  default_scatter : Double
}

///|
/// Ordered list of all 10 dock instruments matching `draw.png`.
pub fn all_draw_tools() -> Array[DrawTool] {
  [
    DrawTool::Pen,
    DrawTool::Brush,
    DrawTool::Marker,
    DrawTool::Pencil,
    DrawTool::Eraser,
    DrawTool::Spray,
    DrawTool::Airbrush,
    DrawTool::Bucket,
    DrawTool::LassoFill,
    DrawTool::Smudge,
  ]
}

///|
/// Ordered list of all 4 shape kinds.
pub fn all_shapes() -> Array[ShapeKind] {
  [ShapeKind::Line, ShapeKind::Arrow, ShapeKind::Rect, ShapeKind::Ellipse]
}

///|
/// Ordered list of all 4 paper styles.
pub fn all_papers() -> Array[PaperStyle] {
  [PaperStyle::Plain, PaperStyle::Dots, PaperStyle::Lines, PaperStyle::Squares]
}

///|
/// Ordered list of all 4 supported layer blend modes.
pub fn all_blend_modes() -> Array[LayerBlendMode] {
  [
    LayerBlendMode::Normal,
    LayerBlendMode::Multiply,
    LayerBlendMode::Screen,
    LayerBlendMode::Overlay,
  ]
}

///|
/// The 6 primary palette swatches in the 3x2 grid of the bottom dock.
/// `"ink"` resolves dynamically to `#F2F2F4` on dark paper and `#1C1C1E` on light paper.
pub fn primary_swatches() -> Array[(String, String)] {
  [
    ("ink", "Ink"),
    ("#3B82F6", "Blue"),
    ("#FF5A52", "Red"),
    ("#34C38F", "Green"),
    ("#FFB020", "Amber"),
    ("#A06BFF", "Violet"),
  ]
}

///|
/// Curated HSV color grid shown inside `ColorPopover`.
pub fn popover_color_grid() -> Array[String] {
  [
    "#F2F2F4", "#C8C6D0", "#8E8D96", "#4A4A52", "#2B2B30", "#1C1C1E", "#FF5A52",
    "#FF8A65", "#FFB020", "#FFE066", "#34C38F", "#2DD4BF", "#38BDF8", "#3B82F6",
    "#6366F1", "#A06BFF", "#D946EF", "#F472B6", "#E8DFF0", "#C4B5FD", "#7C6BA0",
    "#F2C6B0", "#D97757", "#50745E",
  ]
}

///|
/// Look up the static spec for a `DrawTool`.
pub fn tool_spec(tool : DrawTool) -> ToolSpec {
  match tool {
    Pen =>
      {
        tool,
        id: "pen",
        name: "Pen",
        shortcut: "P",
        min_size: 0.8,
        max_size: 24.0,
        default_size: 3.2,
        default_opacity: 1.0,
        default_hardness: 0.92,
        default_streamline: 0.0,
        default_density: 0.55,
        default_scatter: 0.65,
      }
    Brush =>
      {
        tool,
        id: "brush",
        name: "Brush",
        shortcut: "B",
        min_size: 2.0,
        max_size: 90.0,
        default_size: 16.0,
        default_opacity: 1.0,
        default_hardness: 0.68,
        default_streamline: 0.15,
        default_density: 0.55,
        default_scatter: 0.65,
      }
    Marker =>
      {
        tool,
        id: "marker",
        name: "Marker",
        shortcut: "M",
        min_size: 4.0,
        max_size: 64.0,
        default_size: 16.0,
        default_opacity: 1.0,
        default_hardness: 0.85,
        default_streamline: 0.3,
        default_density: 0.55,
        default_scatter: 0.65,
      }
    Pencil =>
      {
        tool,
        id: "pencil",
        name: "Pencil",
        shortcut: "N",
        min_size: 1.0,
        max_size: 18.0,
        default_size: 3.4,
        default_opacity: 0.92,
        default_hardness: 0.8,
        default_streamline: 0.0,
        default_density: 0.55,
        default_scatter: 0.65,
      }
    Eraser =>
      {
        tool,
        id: "eraser",
        name: "Eraser",
        shortcut: "E",
        min_size: 4.0,
        max_size: 140.0,
        default_size: 24.0,
        default_opacity: 1.0,
        default_hardness: 0.88,
        default_streamline: 0.0,
        default_density: 0.55,
        default_scatter: 0.65,
      }
    Spray =>
      {
        tool,
        id: "spray",
        name: "Spray",
        shortcut: "S",
        min_size: 2.0,
        max_size: 100.0,
        default_size: 24.0,
        default_opacity: 1.0,
        default_hardness: 0.85,
        default_streamline: 0.0,
        default_density: 0.55,
        default_scatter: 0.65,
      }
    Airbrush =>
      {
        tool,
        id: "airbrush",
        name: "Airbrush",
        shortcut: "A",
        min_size: 3.0,
        max_size: 180.0,
        default_size: 56.0,
        default_opacity: 0.75,
        default_hardness: 0.25,
        default_streamline: 0.0,
        default_density: 0.55,
        default_scatter: 0.65,
      }
    Bucket =>
      {
        tool,
        id: "bucket",
        name: "Paint bucket",
        shortcut: "K",
        min_size: 1.0,
        max_size: 1.0,
        default_size: 1.0,
        default_opacity: 1.0,
        default_hardness: 1.0,
        default_streamline: 0.0,
        default_density: 0.55,
        default_scatter: 0.65,
      }
    LassoFill =>
      {
        tool,
        id: "lasso-fill",
        name: "Lasso fill",
        shortcut: "F",
        min_size: 1.0,
        max_size: 1.0,
        default_size: 1.0,
        default_opacity: 1.0,
        default_hardness: 1.0,
        default_streamline: 0.0,
        default_density: 0.55,
        default_scatter: 0.65,
      }
    Smudge =>
      {
        tool,
        id: "smudge",
        name: "Smudge",
        shortcut: "D",
        min_size: 3.0,
        max_size: 100.0,
        default_size: 26.0,
        default_opacity: 0.8,
        default_hardness: 0.5,
        default_streamline: 0.0,
        default_density: 0.55,
        default_scatter: 0.65,
      }
  }
}

///|
pub fn default_tool_settings(tool : DrawTool) -> ToolSettings {
  let s = tool_spec(tool)
  {
    size: s.default_size,
    opacity: s.default_opacity,
    hardness: s.default_hardness,
    streamline: s.default_streamline,
    density: s.default_density,
    scatter: s.default_scatter,
    tolerance: 24,
  }
}

///|
pub fn is_ink_tool(tool : DrawTool) -> Bool {
  match tool {
    Pen | Brush | Marker | Pencil => true
    _ => false
  }
}

///|
pub fn shape_name(s : ShapeKind) -> String {
  match s {
    Line => "Line"
    Arrow => "Arrow"
    Rect => "Rectangle"
    Ellipse => "Ellipse"
  }
}

///|
pub fn shape_id(s : ShapeKind) -> String {
  match s {
    Line => "line"
    Arrow => "arrow"
    Rect => "rect"
    Ellipse => "ellipse"
  }
}

///|
pub fn paper_name(p : PaperStyle) -> String {
  match p {
    Plain => "Plain"
    Dots => "Dots"
    Lines => "Lines"
    Squares => "Squares"
  }
}

///|
pub fn paper_id(p : PaperStyle) -> String {
  match p {
    Plain => "plain"
    Dots => "dots"
    Lines => "lines"
    Squares => "squares"
  }
}

///|
pub fn blend_mode_name(b : LayerBlendMode) -> String {
  match b {
    Normal => "Normal"
    Multiply => "Multiply"
    Screen => "Screen"
    Overlay => "Overlay"
  }
}

///|
pub fn next_blend_mode(b : LayerBlendMode) -> LayerBlendMode {
  match b {
    Normal => Multiply
    Multiply => Screen
    Screen => Overlay
    Overlay => Normal
  }
}

///|
pub fn next_shape_kind(s : ShapeKind) -> ShapeKind {
  match s {
    Line => Arrow
    Arrow => Rect
    Rect => Ellipse
    Ellipse => Line
  }
}

///|
pub fn next_paper_style(p : PaperStyle) -> PaperStyle {
  match p {
    Plain => Dots
    Dots => Lines
    Lines => Squares
    Squares => Plain
  }
}

///|
pub fn clamp_d(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
pub fn clamp_i32(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn hex_nibble(ch : Char) -> Int32 {
  if ch >= '0' && ch <= '9' {
    ch.to_int() - '0'.to_int()
  } else if ch >= 'a' && ch <= 'f' {
    10 + (ch.to_int() - 'a'.to_int())
  } else if ch >= 'A' && ch <= 'F' {
    10 + (ch.to_int() - 'A'.to_int())
  } else {
    0
  }
}

///|
/// Parse `#RRGGBB` into `(r, g, b)` integers in `0..255`.
pub fn parse_hex_rgb(hex : String) -> (Int32, Int32, Int32) {
  let chars = hex.to_array()
  if chars.length() < 7 || chars[0] != '#' {
    return (242, 242, 244)
  }
  let r = (hex_nibble(chars[1]) << 4) | hex_nibble(chars[2])
  let g = (hex_nibble(chars[3]) << 4) | hex_nibble(chars[4])
  let b = (hex_nibble(chars[5]) << 4) | hex_nibble(chars[6])
  (r, g, b)
}

///|
fn to_hex_digit(n : Int32) -> Char {
  let v = n & 15
  if v < 10 {
    ('0'.to_int() + v).unsafe_to_char()
  } else {
    ('A'.to_int() + (v - 10)).unsafe_to_char()
  }
}

///|
/// Format `(r, g, b)` as `#RRGGBB`.
pub fn format_hex_rgb(r : Int32, g : Int32, b : Int32) -> String {
  let cr = clamp_i32(r, 0, 255)
  let cg = clamp_i32(g, 0, 255)
  let cb = clamp_i32(b, 0, 255)
  let buf = StringBuilder()
  buf.write_char('#')
  buf.write_char(to_hex_digit(cr >> 4))
  buf.write_char(to_hex_digit(cr))
  buf.write_char(to_hex_digit(cg >> 4))
  buf.write_char(to_hex_digit(cg))
  buf.write_char(to_hex_digit(cb >> 4))
  buf.write_char(to_hex_digit(cb))
  buf.to_string()
}

///|
/// Resolve `"ink"` or `#RRGGBB` to a concrete `#RRGGBB` hex string for dark/light paper.
pub fn resolve_color_hex(color_key : String, dark : Bool) -> String {
  if color_key == "ink" {
    if dark {
      "#F2F2F4"
    } else {
      "#1C1C1E"
    }
  } else {
    color_key
  }
}

///|
/// Resolve `"ink"` or `#RRGGBB` to `@ui_protocol.Color`.
pub fn resolve_ui_color(color_key : String, dark : Bool) -> @ui_protocol.Color {
  let hex = resolve_color_hex(color_key, dark)
  let (r, g, b) = parse_hex_rgb(hex)
  @ui_protocol.Color::rgb(r, g, b)
}

///|
/// Convert HSV (`h` in 0..360, `s` in 0..1, `v` in 0..1) to `(r, g, b)` in `0..255`.
pub fn hsv_to_rgb(h : Double, s : Double, v : Double) -> (Int32, Int32, Int32) {
  let hh = (h % 360.0 + 360.0) % 360.0
  let c = v * s
  let sector = hh / 60.0
  let x = c * (1.0 - (sector % 2.0 - 1.0).abs())
  let m = v - c
  let (r1, g1, b1) = if sector < 1.0 {
    (c, x, 0.0)
  } else if sector < 2.0 {
    (x, c, 0.0)
  } else if sector < 3.0 {
    (0.0, c, x)
  } else if sector < 4.0 {
    (0.0, x, c)
  } else if sector < 5.0 {
    (x, 0.0, c)
  } else {
    (c, 0.0, x)
  }
  (
    clamp_i32(((r1 + m) * 255.0 + 0.5).to_int(), 0, 255),
    clamp_i32(((g1 + m) * 255.0 + 0.5).to_int(), 0, 255),
    clamp_i32(((b1 + m) * 255.0 + 0.5).to_int(), 0, 255),
  )
}

///|
/// Format brush size caption cleanly (`3.2` below 10, rounded integer at >= 10).
pub fn format_brush_size(size : Double) -> String {
  if size < 10.0 {
    let tenths = (size * 10.0 + 0.5).to_int()
    let whole = tenths / 10
    let frac = tenths % 10
    "\{whole}.\{frac}"
  } else {
    let rounded = (size + 0.5).to_int()
    "\{rounded}"
  }
}

///|
/// Format recording duration seconds as `M:SS`.
pub fn format_record_time(total_secs : Int32) -> String {
  let s = if total_secs < 0 { 0 } else { total_secs }
  let mins = s / 60
  let rem = s % 60
  let pad = if rem < 10 { "0" } else { "" }
  "\{mins}:\{pad}\{rem}"
}

///|
/// Check whether a color string belongs to the 6 primary swatches.
pub fn is_primary_swatch(c : String) -> Bool {
  c == "ink" ||
  c == "#3B82F6" ||
  c == "#FF5A52" ||
  c == "#34C38F" ||
  c == "#FFB020" ||
  c == "#A06BFF"
}

///|
/// Infinite 2D affine camera mapping between viewport screen pixels and world coordinates.
/// World `(0, 0)` maps to viewport center `(view_w / 2 + pan_x, view_h / 2 + pan_y)`.
pub struct Camera {
  mut pan_x : Double
  mut pan_y : Double
  mut zoom : Double
}

///|
pub fn Camera::new(zoom~ : Double = 0.61) -> Camera {
  { pan_x: 0.0, pan_y: 0.0, zoom: clamp_d(zoom, 0.05, 16.0), }
}

///|
pub fn Camera::screen_to_world(
  self : Camera,
  sx : Double,
  sy : Double,
  view_w : Double,
  view_h : Double,
) -> (Double, Double) {
  let wx = (sx - view_w * 0.5 - self.pan_x) / self.zoom
  let wy = (sy - view_h * 0.5 - self.pan_y) / self.zoom
  (wx, wy)
}

///|
pub fn Camera::world_to_screen(
  self : Camera,
  wx : Double,
  wy : Double,
  view_w : Double,
  view_h : Double,
) -> (Double, Double) {
  let sx = wx * self.zoom + view_w * 0.5 + self.pan_x
  let sy = wy * self.zoom + view_h * 0.5 + self.pan_y
  (sx, sy)
}

///|
/// Zoom smoothly around screen anchor `(anchor_x, anchor_y)`, keeping that world point fixed.
pub fn Camera::zoom_at(
  self : Camera,
  factor : Double,
  anchor_x : Double,
  anchor_y : Double,
  view_w : Double,
  view_h : Double,
) -> Unit {
  let old_zoom = self.zoom
  let next_zoom = clamp_d(old_zoom * factor, 0.05, 16.0)
  if (next_zoom - old_zoom).abs() < 0.0001 {
    return
  }
  let (wx, wy) = self.screen_to_world(anchor_x, anchor_y, view_w, view_h)
  self.zoom = next_zoom
  self.pan_x = anchor_x - view_w * 0.5 - wx * next_zoom
  self.pan_y = anchor_y - view_h * 0.5 - wy * next_zoom
}

///|
pub fn Camera::zoom_percent(self : Camera) -> Int32 {
  (self.zoom * 100.0 + 0.5).to_int()
}
