///|
/// Crisp SVG icon strings matching `skathi-draw/src/components/Icon.vue`.
fn wrap_stroke_svg(body : String, stroke_width~ : String = "1.8") -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-width=\"\{stroke_width}\" stroke-linecap=\"round\" stroke-linejoin=\"round\">\{body}</g></svg>"
}

///|
pub fn svg_undo() -> String {
  wrap_stroke_svg(
    "<path d=\"M9 14L4 9l5-5\"/><path d=\"M4 9h10.5a5.5 5.5 0 0 1 0 11H11\"/>",
  )
}

///|
pub fn svg_redo() -> String {
  wrap_stroke_svg(
    "<path d=\"M15 14l5-5-5-5\"/><path d=\"M20 9H9.5a5.5 5.5 0 0 0 0 11H13\"/>",
  )
}

///|
pub fn svg_export() -> String {
  wrap_stroke_svg(
    "<path d=\"M12 15V3\"/><path d=\"M7 8l5-5 5 5\"/><path d=\"M5 14v5.5A1.5 1.5 0 0 0 6.5 21h11a1.5 1.5 0 0 0 1.5-1.5V14\"/>",
  )
}

///|
pub fn svg_layers() -> String {
  wrap_stroke_svg(
    "<path d=\"M12 3l9 5-9 5-9-5 9-5Z\"/><path d=\"M3 12.5l9 5 9-5\"/><path d=\"M3 17l9 5 9-5\"/>",
  )
}

///|
pub fn svg_more() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><circle cx=\"5.5\" cy=\"12\" r=\"1.4\" fill=\"currentColor\"/><circle cx=\"12\" cy=\"12\" r=\"1.4\" fill=\"currentColor\"/><circle cx=\"18.5\" cy=\"12\" r=\"1.4\" fill=\"currentColor\"/></svg>"
}

///|
pub fn svg_lasso() -> String {
  wrap_stroke_svg(
    "<path d=\"M8.6 16.4C5.4 15.6 3 13.3 3 10.5 3 6.9 7 4 12 4s9 2.9 9 6.5-4 6.5-9 6.5c-.6 0-1.2 0-1.8-.1\"/><circle cx=\"9.4\" cy=\"16.6\" r=\"1.7\"/><path d=\"M9.4 18.4c-.3 1.5-1.5 2.6-3.1 2.6\"/>",
  )
}

///|
pub fn svg_shape_rect() -> String {
  wrap_stroke_svg(
    "<rect x=\"4.5\" y=\"5.5\" width=\"15\" height=\"13\" rx=\"1.8\"/>",
  )
}

///|
pub fn svg_shape_line() -> String {
  wrap_stroke_svg("<line x1=\"5\" y1=\"19\" x2=\"19\" y2=\"5\"/>")
}

///|
pub fn svg_shape_arrow() -> String {
  wrap_stroke_svg(
    "<line x1=\"5\" y1=\"19\" x2=\"19\" y2=\"5\"/><path d=\"M10 5h9v9\"/>",
  )
}

///|
pub fn svg_shape_ellipse() -> String {
  wrap_stroke_svg("<ellipse cx=\"12\" cy=\"12\" rx=\"8\" ry=\"6.5\"/>")
}

///|
pub fn svg_shape_for(shape : ShapeKind) -> String {
  match shape {
    Line => svg_shape_line()
    Arrow => svg_shape_arrow()
    Rect => svg_shape_rect()
    Ellipse => svg_shape_ellipse()
  }
}

///|
pub fn svg_eyedropper() -> String {
  wrap_stroke_svg(
    "<path d=\"M13.5 6.5l4 4\"/><path d=\"M15.8 4.2a2.5 2.5 0 0 1 3.5 0l.5.5a2.5 2.5 0 0 1 0 3.5L18 10l-4-4 1.8-1.8Z\"/><path d=\"M14.5 8.5L6.4 16.6a2 2 0 0 0-.5.9L5 20.5l3-.9a2 2 0 0 0 .9-.5L17 11\"/>",
  )
}

///|
pub fn svg_hand() -> String {
  wrap_stroke_svg(
    "<path d=\"M8 13V6.5a1.5 1.5 0 0 1 3 0V12\"/><path d=\"M11 11.5V5a1.5 1.5 0 0 1 3 0v6.5\"/><path d=\"M14 11.5V6.5a1.5 1.5 0 0 1 3 0V14c0 3.6-2.5 6.5-6 6.5-2.3 0-3.8-1-5-2.8l-2.1-3.3a1.4 1.4 0 0 1 2.3-1.6L8 14.5\"/>",
  )
}

///|
pub fn svg_mirror() -> String {
  wrap_stroke_svg(
    "<path d=\"M12 3v2.5M12 9v2.5M12 15v2.5M12 20.5v.5\"/><path d=\"M9 7L4 17h5V7Z\"/><path d=\"M15 7l5 10h-5V7Z\"/>",
  )
}

///|
pub fn svg_radial() -> String {
  wrap_stroke_svg(
    "<line x1=\"12\" y1=\"3\" x2=\"12\" y2=\"21\"/><line x1=\"4.2\" y1=\"7.5\" x2=\"19.8\" y2=\"16.5\"/><line x1=\"4.2\" y1=\"16.5\" x2=\"19.8\" y2=\"7.5\"/>",
  )
}

///|
pub fn svg_minus() -> String {
  wrap_stroke_svg("<line x1=\"5\" y1=\"12\" x2=\"19\" y2=\"12\"/>")
}

///|
pub fn svg_plus() -> String {
  wrap_stroke_svg(
    "<line x1=\"12\" y1=\"5\" x2=\"12\" y2=\"19\"/><line x1=\"5\" y1=\"12\" x2=\"19\" y2=\"12\"/>",
  )
}

///|
pub fn svg_map() -> String {
  wrap_stroke_svg(
    "<path d=\"M9 4.5L3.5 6.5v13l5.5-2 6 2 5.5-2v-13l-5.5 2-6-2Z\"/><line x1=\"9\" y1=\"4.5\" x2=\"9\" y2=\"17.5\"/><line x1=\"15\" y1=\"6.5\" x2=\"15\" y2=\"19.5\"/>",
  )
}

///|
pub fn svg_eye() -> String {
  wrap_stroke_svg(
    "<path d=\"M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12Z\"/><circle cx=\"12\" cy=\"12\" r=\"2.75\"/>",
  )
}

///|
pub fn svg_hidden() -> String {
  wrap_stroke_svg(
    "<line x1=\"3\" y1=\"3\" x2=\"21\" y2=\"21\"/><path d=\"M10.6 5.6A9.6 9.6 0 0 1 12 5.5c6 0 9.5 6.5 9.5 6.5a17 17 0 0 1-2.9 3.7\"/><path d=\"M6.6 6.6C4 8.3 2.5 12 2.5 12S6 18.5 12 18.5a9 9 0 0 0 4.4-1.1\"/>",
  )
}

///|
pub fn svg_trash() -> String {
  wrap_stroke_svg(
    "<line x1=\"4\" y1=\"7\" x2=\"20\" y2=\"7\"/><line x1=\"10\" y1=\"11\" x2=\"10\" y2=\"17\"/><line x1=\"14\" y1=\"11\" x2=\"14\" y2=\"17\"/><path d=\"M6 7l1 12.5A1.5 1.5 0 0 0 8.5 21h7a1.5 1.5 0 0 0 1.5-1.5L18 7\"/><path d=\"M9 7V4.5A1.5 1.5 0 0 1 10.5 3h3A1.5 1.5 0 0 1 15 4.5V7\"/>",
  )
}

///|
pub fn svg_copy() -> String {
  wrap_stroke_svg(
    "<rect x=\"9\" y=\"9\" width=\"12\" height=\"12\" rx=\"1.5\"/><path d=\"M15 9V4.5A1.5 1.5 0 0 0 13.5 3h-9A1.5 1.5 0 0 0 3 4.5v9A1.5 1.5 0 0 0 4.5 15H9\"/>",
  )
}

///|
pub fn svg_merge() -> String {
  wrap_stroke_svg(
    "<line x1=\"12\" y1=\"4\" x2=\"12\" y2=\"13.5\"/><path d=\"M8 10l4 4 4-4\"/><line x1=\"5\" y1=\"19\" x2=\"19\" y2=\"19\"/>",
  )
}

///|
pub fn svg_check() -> String {
  wrap_stroke_svg("<path d=\"M5 12.5l4.5 4.5L19 7.5\"/>")
}

///|
pub fn svg_flower() -> String {
  wrap_stroke_svg(
    "<line x1=\"12\" y1=\"21\" x2=\"12\" y2=\"14\"/><path d=\"M12 14c-3 0-5-2-5-5 2 0 3.5.7 4.3 2\"/><path d=\"M12 14c3 0 5-2 5-5-2 0-3.5.7-4.3 2\"/><path d=\"M12 3c2 1.5 2 5 0 7-2-2-2-5.5 0-7Z\"/>",
  )
}

///|
pub fn svg_keyboard() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"6\" width=\"18\" height=\"12\" rx=\"1.8\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\"/><circle cx=\"7\" cy=\"10\" r=\"0.9\" fill=\"currentColor\"/><circle cx=\"10.5\" cy=\"10\" r=\"0.9\" fill=\"currentColor\"/><circle cx=\"14\" cy=\"10\" r=\"0.9\" fill=\"currentColor\"/><circle cx=\"17.5\" cy=\"10\" r=\"0.9\" fill=\"currentColor\"/><line x1=\"8\" y1=\"14.2\" x2=\"16\" y2=\"14.2\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\"/></svg>"
}

///|
pub fn svg_paper_icon(paper : PaperStyle) -> String {
  match paper {
    Plain =>
      wrap_stroke_svg(
        "<rect x=\"5\" y=\"4\" width=\"14\" height=\"16\" rx=\"1.8\"/>",
      )
    Dots =>
      "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><circle cx=\"6.5\" cy=\"6.5\" r=\"1.3\" fill=\"currentColor\"/><circle cx=\"12\" cy=\"6.5\" r=\"1.3\" fill=\"currentColor\"/><circle cx=\"17.5\" cy=\"6.5\" r=\"1.3\" fill=\"currentColor\"/><circle cx=\"6.5\" cy=\"12\" r=\"1.3\" fill=\"currentColor\"/><circle cx=\"12\" cy=\"12\" r=\"1.3\" fill=\"currentColor\"/><circle cx=\"17.5\" cy=\"12\" r=\"1.3\" fill=\"currentColor\"/><circle cx=\"6.5\" cy=\"17.5\" r=\"1.3\" fill=\"currentColor\"/><circle cx=\"12\" cy=\"17.5\" r=\"1.3\" fill=\"currentColor\"/><circle cx=\"17.5\" cy=\"17.5\" r=\"1.3\" fill=\"currentColor\"/></svg>"
    Lines =>
      wrap_stroke_svg(
        "<line x1=\"5\" y1=\"7\" x2=\"19\" y2=\"7\"/><line x1=\"5\" y1=\"12\" x2=\"19\" y2=\"12\"/><line x1=\"5\" y1=\"17\" x2=\"19\" y2=\"17\"/>",
      )
    Squares =>
      wrap_stroke_svg(
        "<line x1=\"4\" y1=\"8.5\" x2=\"20\" y2=\"8.5\"/><line x1=\"4\" y1=\"15.5\" x2=\"20\" y2=\"15.5\"/><line x1=\"8.5\" y1=\"4\" x2=\"8.5\" y2=\"20\"/><line x1=\"15.5\" y1=\"4\" x2=\"15.5\" y2=\"20\"/>",
      )
  }
}

///|
pub fn svg_win_min() -> String {
  wrap_stroke_svg(
    "<line x1=\"6.5\" y1=\"12\" x2=\"17.5\" y2=\"12\"/>",
    stroke_width="1.7",
  )
}

///|
pub fn svg_win_max() -> String {
  wrap_stroke_svg(
    "<rect x=\"6.5\" y=\"6.5\" width=\"11\" height=\"11\" rx=\"1.2\"/>",
    stroke_width="1.7",
  )
}

///|
pub fn svg_win_close() -> String {
  wrap_stroke_svg(
    "<line x1=\"7.5\" y1=\"7.5\" x2=\"16.5\" y2=\"16.5\"/><line x1=\"16.5\" y1=\"7.5\" x2=\"7.5\" y2=\"16.5\"/>",
    stroke_width="1.7",
  )
}

///|
/// Band `(x, width)` in 28x72 coordinates for each dock instrument, matching `ToolGlyph.vue`.
fn tool_band_box(tool : DrawTool) -> (Double, Double) {
  match tool {
    Pen => (2.5, 23.0)
    Brush => (6.0, 16.0)
    Marker => (2.0, 24.0)
    Pencil => (3.0, 22.0)
    Eraser => (3.0, 22.0)
    Spray => (4.0, 20.0)
    Airbrush => (8.0, 12.0)
    Bucket => (3.0, 22.0)
    LassoFill => (10.0, 8.0)
    Smudge => (5.0, 18.0)
  }
}

///|
fn body_gradient(scale : Double) -> @ui_svg.VectorPaint {
  @ui_svg.VectorPaint::LinearGradient(
    x0=2.0 * scale,
    y0=0.0,
    x1=26.0 * scale,
    y1=0.0,
    stops=[
      { offset: 0.0, color: @ui_protocol.Color::hex(0xF6F6F8U), },
      { offset: 0.5, color: @ui_protocol.Color::hex(0xE4E4E7U), },
      { offset: 1.0, color: @ui_protocol.Color::hex(0xBDBDC2U), },
    ],
  )
}

///|
fn metal_gradient(scale : Double) -> @ui_svg.VectorPaint {
  @ui_svg.VectorPaint::LinearGradient(
    x0=2.0 * scale,
    y0=0.0,
    x1=26.0 * scale,
    y1=0.0,
    stops=[
      { offset: 0.0, color: @ui_protocol.Color::hex(0xDADADFU), },
      { offset: 0.45, color: @ui_protocol.Color::hex(0xC4C4CAU), },
      { offset: 1.0, color: @ui_protocol.Color::hex(0x9A9AA1U), },
    ],
  )
}

///|
fn scaled_path(d : String, scale : Double) -> @ui_svg.VectorPath {
  @ui_svg.parse_svg_path_d(d).transformed(@ui_svg.Affine2D::scale(scale, scale))
}

///|
fn stroke_style_s(
  color : @ui_protocol.Color,
  width : Double,
  scale : Double,
) -> @ui_svg.StrokeStyle {
  @ui_svg.StrokeStyle::solid(
    color,
    width=width * scale,
    cap=@ui_svg.LineCap::Round,
    join=@ui_svg.LineJoin::Round,
  )
}

///|
/// Render one of the 10 dock instrument illustrations at 2x resolution (`56x144` RGBA8)
/// replicating `ToolGlyph.vue` with cylindrical gradients, metallic ferrules, tip color, and band tint.
pub fn render_tool_glyph_rgba(
  tool : DrawTool,
  tip_color : @ui_protocol.Color,
  band_color : @ui_protocol.Color?,
) -> Bytes {
  let s = 2.0
  let w = 56
  let h = 144
  let vc = @ui_svg.VectorCanvas::new(w, h)
  let body = body_gradient(s)
  let metal = metal_gradient(s)
  let tip = @ui_svg.VectorPaint::Solid(tip_color)

  match tool {
    Pen => {
      vc.fill_path(scaled_path("M14 1 L19 17 H9 Z", s), tip)
      vc.stroke_path(
        scaled_path("M14 7 V14", s),
        stroke_style_s(@ui_protocol.Color::rgba(0, 0, 0, 0.25), 0.8, s),
      )
      vc.fill_circle(
        14.0 * s,
        14.2 * s,
        1.0 * s,
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::rgba(0, 0, 0, 0.25)),
      )
      vc.fill_path(scaled_path("M9 17 H19 L25.5 30 H2.5 Z", s), metal)
      vc.fill_rounded_rect(2.5 * s, 30.0 * s, 23.0 * s, 42.0 * s, 2.0 * s, body)
      vc.fill_rounded_rect(
        2.5 * s,
        30.0 * s,
        23.0 * s,
        1.6 * s,
        0.0,
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::rgba(0, 0, 0, 0.1)),
      )
    }
    Brush => {
      vc.fill_path(
        scaled_path(
          "M14 0.5 C18.6 6.5 20.2 13 19.6 21 H8.4 C7.8 13 9.4 6.5 14 0.5 Z", s,
        ),
        tip,
      )
      vc.stroke_path(
        scaled_path("M14 3 C12.6 8 12.2 14 12.6 21", s),
        stroke_style_s(@ui_protocol.Color::rgba(255, 255, 255, 0.22), 0.9, s),
      )
      vc.fill_rounded_rect(
        8.0 * s,
        21.0 * s,
        12.0 * s,
        11.0 * s,
        1.0 * s,
        metal,
      )
      vc.stroke_path(
        scaled_path("M8 24.5 H20 M8 27.5 H20", s),
        stroke_style_s(@ui_protocol.Color::rgba(0, 0, 0, 0.15), 0.8, s),
      )
      vc.fill_path(scaled_path("M7.4 32 H20.6 L25.5 72 H2.5 Z", s), body)
    }
    Marker => {
      vc.fill_path(scaled_path("M9 5.5 L19 1.5 V14 H9 Z", s), tip)
      vc.fill_path(scaled_path("M6.5 14 H21.5 L25.5 24 H2.5 Z", s), metal)
      vc.fill_rounded_rect(2.0 * s, 24.0 * s, 24.0 * s, 48.0 * s, 3.0 * s, body)
      vc.fill_rounded_rect(2.0 * s, 24.0 * s, 24.0 * s, 4.0 * s, 0.5 * s, tip)
    }
    Pencil => {
      vc.fill_path(
        scaled_path("M10.6 10 H17.4 L25 27 H3 Z", s),
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0xEAD7B4U)),
      )
      vc.fill_path(
        scaled_path("M10.6 10 H17.4 L20.3 16.5 H7.7 Z", s),
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0xDCC49BU)),
        opacity=0.5,
      )
      vc.fill_path(scaled_path("M14 0.8 L17.4 10 H10.6 Z", s), tip)
      vc.fill_path(
        scaled_path(
          "M3 27 Q6.7 24.4 10.3 27 Q14 24.4 17.7 27 Q21.3 24.4 25 27 V72 H3 Z", s,
        ),
        body,
      )
      vc.stroke_path(
        scaled_path("M10.3 27 V72 M17.7 27 V72", s),
        stroke_style_s(@ui_protocol.Color::rgba(0, 0, 0, 0.08), 0.9, s),
      )
    }
    Eraser => {
      vc.fill_path(
        scaled_path("M3 19 Q3 6 14 6 Q25 6 25 19 V24 H3 Z", s),
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0xDDB8BFU)),
      )
      vc.stroke_path(
        scaled_path("M7 12 Q9 9 13 8.6", s),
        stroke_style_s(@ui_protocol.Color::rgba(255, 255, 255, 0.34), 1.2, s),
      )
      vc.fill_rounded_rect(3.0 * s, 24.0 * s, 22.0 * s, 8.0 * s, 0.0, metal)
      vc.stroke_path(
        scaled_path("M3 27 H25 M3 29.5 H25", s),
        stroke_style_s(@ui_protocol.Color::rgba(0, 0, 0, 0.14), 0.8, s),
      )
      vc.fill_rounded_rect(3.0 * s, 32.0 * s, 22.0 * s, 40.0 * s, 0.0, body)
    }
    Spray => {
      vc.fill_rounded_rect(
        11.0 * s,
        1.0 * s,
        6.0 * s,
        5.0 * s,
        1.0 * s,
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0xE9E9ECU)),
      )
      vc.fill_circle(
        11.6 * s,
        3.4 * s,
        0.9 * s,
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::rgba(0, 0, 0, 0.35)),
      )
      vc.fill_path(scaled_path("M6 20 Q6 7 14 6.5 Q22 7 22 20 Z", s), tip)
      vc.stroke_path(
        scaled_path("M9.5 16 Q9.8 10.5 13.5 9.2", s),
        stroke_style_s(@ui_protocol.Color::rgba(255, 255, 255, 0.35), 1.1, s),
      )
      vc.fill_path(scaled_path("M5 20 H23 L24 26 H4 Z", s), metal)
      vc.fill_rounded_rect(4.0 * s, 26.0 * s, 20.0 * s, 46.0 * s, 2.0 * s, body)
      vc.fill_rounded_rect(
        4.0 * s,
        26.0 * s,
        20.0 * s,
        1.4 * s,
        0.0,
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::rgba(0, 0, 0, 0.1)),
      )
    }
    Airbrush => {
      vc.fill_path(
        scaled_path("M14 0.5 L15.4 9 H12.6 Z", s),
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0x9A9AA1U)),
      )
      vc.fill_path(scaled_path("M12.6 9 H15.4 L19 19 H9 Z", s), metal)
      vc.fill_path(
        scaled_path(
          "M17 13 Q17 10.4 21.5 10.4 Q26 10.4 26 13 L25 20 Q24.6 22 21.5 22 Q18.4 22 18 20 Z",
          s,
        ),
        metal,
      )
      let cup = @ui_svg.PathBuilder::new()
      cup.add_ellipse(21.5 * s, 12.0 * s, 3.6 * s, 1.4 * s)
      vc.fill_path(cup.build(), tip)
      vc.fill_rounded_rect(8.0 * s, 19.0 * s, 12.0 * s, 53.0 * s, 2.0 * s, body)
      vc.fill_rounded_rect(
        11.5 * s,
        23.0 * s,
        5.0 * s,
        3.5 * s,
        1.2 * s,
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0x8E8E95U)),
      )
    }
    Bucket => {
      vc.stroke_path(
        scaled_path("M4 25 Q4 3 14 3 Q24 3 24 25", s),
        stroke_style_s(@ui_protocol.Color::hex(0x8E8E95U), 1.4, s),
      )
      let rim = @ui_svg.PathBuilder::new()
      rim.add_ellipse(14.0 * s, 25.0 * s, 12.0 * s, 3.4 * s)
      vc.fill_path(rim.build(), metal)
      let fill_top = @ui_svg.PathBuilder::new()
      fill_top.add_ellipse(14.0 * s, 25.0 * s, 10.4 * s, 2.4 * s)
      vc.fill_path(fill_top.build(), tip)
      vc.fill_rounded_rect(2.0 * s, 25.0 * s, 24.0 * s, 47.0 * s, 1.5 * s, body)
      vc.fill_path(
        scaled_path("M5 26.5 V33 Q5 35 6.5 35 Q8 35 8 33 V27.4 Z", s),
        tip,
      )
      vc.stroke_path(
        scaled_path("M2 25 Q14 30.2 26 25", s),
        stroke_style_s(@ui_protocol.Color::rgba(0, 0, 0, 0.14), 0.8, s),
      )
    }
    LassoFill => {
      vc.fill_rounded_rect(2.5 * s, 3.0 * s, 23.0 * s, 13.0 * s, 4.0 * s, tip)
      vc.stroke_path(
        scaled_path("M6 6.5 H22", s),
        stroke_style_s(@ui_protocol.Color::rgba(255, 255, 255, 0.25), 1.2, s),
      )
      vc.stroke_path(
        scaled_path("M25.5 9.5 H27 V20 H14 V27", s),
        stroke_style_s(@ui_protocol.Color::hex(0x9A9AA1U), 1.6, s),
      )
      vc.fill_rounded_rect(10.0 * s, 27.0 * s, 8.0 * s, 45.0 * s, 2.5 * s, body)
    }
    Smudge => {
      vc.fill_path(
        scaled_path("M14 1 L24 26 H4 Z", s),
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0xE7E1D6U)),
      )
      vc.fill_path(
        scaled_path("M14 1 L18.2 11.5 H9.8 Z", s),
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0x8C8A90U)),
      )
      vc.fill_path(
        scaled_path("M9.8 11.5 H18.2 L19.6 15 H8.4 Z", s),
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0x8C8A90U)),
        opacity=0.45,
      )
      vc.stroke_path(
        scaled_path("M7.5 18.5 L20.5 15.5 M5.6 23.4 L22.8 19.4", s),
        stroke_style_s(@ui_protocol.Color::rgba(0, 0, 0, 0.1), 0.8, s),
      )
      vc.fill_rounded_rect(
        4.0 * s,
        26.0 * s,
        20.0 * s,
        46.0 * s,
        0.0,
        @ui_svg.VectorPaint::Solid(@ui_protocol.Color::hex(0xEDE8DEU)),
      )
      vc.stroke_path(
        scaled_path("M4 34 L24 30 M4 46 L24 42 M4 58 L24 54", s),
        stroke_style_s(@ui_protocol.Color::rgba(0, 0, 0, 0.08), 0.8, s),
      )
    }
  }

  // Optional active-tool color band across the body at y=40..46
  if band_color is Some(bc) {
    let (bx, bw) = tool_band_box(tool)
    vc.fill_rounded_rect(
      bx * s,
      40.0 * s,
      bw * s,
      6.0 * s,
      0.0,
      @ui_svg.VectorPaint::Solid(bc),
    )
    vc.stroke_path(
      scaled_path("M\{bx} 40 H\{bx + bw} M\{bx} 46 H\{bx + bw}", s),
      stroke_style_s(@ui_protocol.Color::rgba(0, 0, 0, 0.28), 0.7, s),
    )
  }

  vc.to_rgba_bytes()
}

///|
/// Render the crisp 56x56 (2x SSAA for 28x28) conic rainbow color wheel button,
/// matching `draw.png` (optional inner custom color disc + white selection ring).
pub fn render_color_wheel_rgba(
  custom_fill : @ui_protocol.Color?,
  selected : Bool,
) -> Bytes {
  let size = 56
  let out = FixedArray::make(size * size * 4, b'\x00')
  let half = size.to_double() * 0.5
  let outer_r = half - 1.0
  let pill_r = 16.0
  let inner_r = 13.0
  let two_pi = 6.283185307179586
  let stops : Array[(Double, Double, Double)] = [
    (255.0, 90.0, 82.0), // #FF5A52
    (255.0, 176.0, 32.0), // #FFB020
    (52.0, 195.0, 143.0), // #34C38F
    (59.0, 130.0, 246.0), // #3B82F6
    (160.0, 107.0, 255.0), // #A06BFF
    (255.0, 90.0, 82.0), // wrap
  ]
  for py in 0..<size {
    for px in 0..<size {
      let dx = px.to_double() + 0.5 - half
      let dy = py.to_double() + 0.5 - half
      let dist = (dx * dx + dy * dy).sqrt()
      let aa = clamp_d(outer_r + 0.6 - dist, 0.0, 1.0)
      if aa <= 0.001 {
        continue
      }
      // Conic gradient starting at top (-pi/2)
      let mut ang = @math.atan2(dy, dx) + 1.5707963267948966
      if ang < 0.0 {
        ang = ang + two_pi
      }
      let t = ang / two_pi * 5.0
      let seg = clamp_i32(t.to_int(), 0, 4)
      let frac = t - seg.to_double()
      let c0 = stops[seg]
      let c1 = stops[seg + 1]
      let mut r = c0.0 + (c1.0 - c0.0) * frac
      let mut g = c0.1 + (c1.1 - c0.1) * frac
      let mut b = c0.2 + (c1.2 - c0.2) * frac

      // Subtle outer ring highlight (or bright white ring when selected)
      if selected && dist > outer_r - 3.6 {
        let rw = clamp_d(dist - (outer_r - 3.8), 0.0, 1.0)
        r = r + (255.0 - r) * rw
        g = g + (255.0 - g) * rw
        b = b + (255.0 - b) * rw
      } else if dist > outer_r - 1.5 {
        r = r + (255.0 - r) * 0.22
        g = g + (255.0 - g) * 0.22
        b = b + (255.0 - b) * 0.22
      }

      // Optional center custom color disc with dark pill halo
      if custom_fill is Some(cf) {
        if dist < pill_r + 0.8 {
          let ring_t = clamp_d(pill_r + 0.5 - dist, 0.0, 1.0)
          r = r + (42.0 - r) * ring_t
          g = g + (42.0 - g) * ring_t
          b = b + (45.0 - b) * ring_t
        }
        if dist < inner_r + 0.8 {
          let fill_t = clamp_d(inner_r + 0.5 - dist, 0.0, 1.0)
          r = r + (cf.r.to_int().to_double() - r) * fill_t
          g = g + (cf.g.to_int().to_double() - g) * fill_t
          b = b + (cf.b.to_int().to_double() - b) * fill_t
        }
      }

      let off = (py * size + px) * 4
      out[off] = clamp_i32((r + 0.5).to_int(), 0, 255).to_byte()
      out[off + 1] = clamp_i32((g + 0.5).to_int(), 0, 255).to_byte()
      out[off + 2] = clamp_i32((b + 0.5).to_int(), 0, 255).to_byte()
      out[off + 3] = clamp_i32((aa * 255.0 + 0.5).to_int(), 0, 255).to_byte()
    }
  }
  Bytes::from_array(out)
}
