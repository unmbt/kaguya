///|
/// Crisp 24x24 stroke icons ported directly from `skathi-fluidsim/src/components/Icon.vue`.
fn wrap_stroke_svg(body : String, stroke_width~ : String = "1.8") -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-width=\"\{stroke_width}\" stroke-linecap=\"round\" stroke-linejoin=\"round\">\{body}</g></svg>"
}

///|
pub fn svg_play() -> String {
  wrap_stroke_svg(
    "<path d=\"M7 5.5v13a1 1 0 0 0 1.5.9l10.4-6.5a1 1 0 0 0 0-1.8L8.5 4.6A1 1 0 0 0 7 5.5Z\"/>",
  )
}

///|
pub fn svg_pause() -> String {
  wrap_stroke_svg("<path d=\"M8 5v14M16 5v14\"/>")
}

///|
pub fn svg_step() -> String {
  wrap_stroke_svg(
    "<path d=\"M6 5.5v13a1 1 0 0 0 1.5.9l8.4-6.5a1 1 0 0 0 0-1.8L7.5 4.6A1 1 0 0 0 6 5.5ZM19 5v14\"/>",
  )
}

///|
pub fn svg_reset() -> String {
  wrap_stroke_svg("<path d=\"M4 4.5v5h5M5 14.5a7.5 7.5 0 1 0 1.8-7.7L4 9.5\"/>")
}

///|
pub fn svg_orbit() -> String {
  wrap_stroke_svg(
    "<circle cx=\"12\" cy=\"12\" r=\"2\"/><path d=\"M21 12c0 2.2-4 4-9 4s-9-1.8-9-4 4-4 9-4\"/><path d=\"M15.5 5.5L18 8l-2.5 2.5\"/>",
  )
}

///|
pub fn svg_stir() -> String {
  wrap_stroke_svg(
    "<circle cx=\"12\" cy=\"12\" r=\"2\"/><path d=\"M12 4a8 8 0 0 1 8 8\"/><path d=\"M20 12l-2.5-1.5M20 12l1.5-2.5\"/><path d=\"M12 20a8 8 0 0 1-8-8\"/><path d=\"M4 12l2.5 1.5M4 12l-1.5 2.5\"/>",
  )
}

///|
pub fn svg_pull() -> String {
  wrap_stroke_svg(
    "<path d=\"M6 4v7a6 6 0 0 0 12 0V4h-4v7a2 2 0 0 1-4 0V4H6Z\"/><path d=\"M6 8h4M14 8h4\"/>",
  )
}

///|
pub fn svg_pour() -> String {
  wrap_stroke_svg(
    "<path d=\"M5 4h9l-1 4H6L5 4Z\"/><path d=\"M6 8l1.5 4h4L13 8\"/><path d=\"M9.5 12v2.4\"/><circle cx=\"9.5\" cy=\"17.2\" r=\"0.7\" fill=\"currentColor\"/><circle cx=\"9.5\" cy=\"20.2\" r=\"0.7\" fill=\"currentColor\"/><path d=\"M14 4l4-1v3\"/>",
  )
}

///|
pub fn svg_drain() -> String {
  wrap_stroke_svg(
    "<ellipse cx=\"12\" cy=\"8\" rx=\"8\" ry=\"3.5\"/><path d=\"M12 11.5V20M8.5 16.5L12 20l3.5-3.5\"/>",
  )
}

///|
pub fn svg_obstacle() -> String {
  wrap_stroke_svg(
    "<circle cx=\"12\" cy=\"14\" r=\"7\"/><path d=\"M12 3v2M5 5l1.4 1.4M19 5l-1.4 1.4\"/>",
  )
}

///|
pub fn svg_trash() -> String {
  wrap_stroke_svg(
    "<path d=\"M4 7h16M10 11v6M14 11v6\"/><path d=\"M6 7l1 12.5A1.5 1.5 0 0 0 8.5 21h7a1.5 1.5 0 0 0 1.5-1.5L18 7\"/><path d=\"M9 7V4.5A1.5 1.5 0 0 1 10.5 3h3A1.5 1.5 0 0 1 15 4.5V7\"/>",
  )
}

///|
pub fn svg_layers() -> String {
  wrap_stroke_svg(
    "<path d=\"M12 3l9 5-9 5-9-5 9-5Z\"/><path d=\"M3 12.5l9 5 9-5\"/><path d=\"M3 17l9 5 9-5\"/>",
  )
}

///|
pub fn svg_down() -> String {
  wrap_stroke_svg("<path d=\"M6 9l6 6 6-6\"/>", stroke_width="2.0")
}

///|
pub fn svg_sliders() -> String {
  wrap_stroke_svg(
    "<path d=\"M4 7h9M17 7h3M4 17h3M11 17h9\"/><circle cx=\"15\" cy=\"7\" r=\"2\"/><circle cx=\"9\" cy=\"17\" r=\"2\"/>",
  )
}

///|
pub fn svg_keyboard() -> String {
  wrap_stroke_svg(
    "<rect x=\"3\" y=\"6\" width=\"18\" height=\"12\" rx=\"1.8\"/><circle cx=\"7\" cy=\"10\" r=\"0.7\" fill=\"currentColor\"/><circle cx=\"10.5\" cy=\"10\" r=\"0.7\" fill=\"currentColor\"/><circle cx=\"14\" cy=\"10\" r=\"0.7\" fill=\"currentColor\"/><circle cx=\"17.5\" cy=\"10\" r=\"0.7\" fill=\"currentColor\"/><path d=\"M8 14h8\"/>",
  )
}

///|
pub fn svg_check() -> String {
  wrap_stroke_svg("<path d=\"M5 12.5l4.5 4.5L19 7.5\"/>", stroke_width="2.0")
}

///|
pub fn svg_tool(tool : ToolKind) -> String {
  match tool {
    Orbit => svg_orbit()
    Stir => svg_stir()
    Pull => svg_pull()
    Pour => svg_pour()
    Drain => svg_drain()
    Obstacle => svg_obstacle()
  }
}
