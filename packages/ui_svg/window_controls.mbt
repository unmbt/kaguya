///|
/// Crisp Windows 11 thin-stroke minimize caption icon (12x12 viewBox, 1px horizontal bar).
pub fn icon_win_minimize() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 12 12\"><path fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.1\" stroke-linecap=\"round\" d=\"M 1 6 H 11\"/></svg>"
}

///|
/// Crisp Windows 11 thin-stroke maximize caption icon (12x12 viewBox, 1px square).
pub fn icon_win_maximize() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 12 12\"><path fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.1\" stroke-linejoin=\"miter\" d=\"M 1.5 1.5 H 10.5 V 10.5 H 1.5 Z\"/></svg>"
}

///|
/// Crisp Windows 11 thin-stroke restore caption icon (12x12 viewBox, overlapping dual squares).
pub fn icon_win_restore() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 12 12\"><g fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.1\" stroke-linecap=\"square\" stroke-linejoin=\"miter\"><path d=\"M 1.5 3.5 H 8.5 V 10.5 H 1.5 Z\"/><path d=\"M 3.5 3.5 V 1.5 H 10.5 V 8.5 H 8.5\"/></g></svg>"
}

///|
/// Crisp Windows 11 thin-stroke close caption icon (12x12 viewBox, 1px diagonal X).
pub fn icon_win_close() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 12 12\"><path fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.15\" stroke-linecap=\"round\" d=\"M 1.8 1.8 L 10.2 10.2 M 10.2 1.8 L 1.8 10.2\"/></svg>"
}

///|
/// Borderless Windows 11 style caption control strip (Minimize, Maximize, Close)
/// with 1px-stroke SVG glyphs, transparent resting background, native `WindowControl`
/// hit-testing (for Snap Layouts), and test IDs `\{test_id_prefix}-min`,
/// `\{test_id_prefix}-max`, and `\{test_id_prefix}-close`.
pub fn win11_window_controls(
  color~ : @ui_protocol.Color = @ui_protocol.Color::rgba(255, 255, 255, 0.78),
  width~ : Float = 42.0,
  height~ : Float = 32.0,
  test_id_prefix~ : String = "win",
) -> @ui_dsl.Node {
  let btn_style = @ui_dsl.Style::of([@ui_dsl.radius(4.0), @ui_dsl.clear_bg()])
  @ui_dsl.row(gap=0.0, align=@ui_protocol.Align::Center, children=[
    @ui_dsl.window_control_button(
      @ui_protocol.WindowControl::Minimize,
      "-",
      icon=svg_icon(icon_win_minimize(), size=11.0, color~, follow_theme=false),
      width~,
      height~,
      style=btn_style,
      test_id="\{test_id_prefix}-min",
    ),
    @ui_dsl.window_control_button(
      @ui_protocol.WindowControl::Maximize,
      "[]",
      icon=svg_icon(icon_win_maximize(), size=11.0, color~, follow_theme=false),
      width~,
      height~,
      style=btn_style,
      test_id="\{test_id_prefix}-max",
    ),
    @ui_dsl.window_control_button(
      @ui_protocol.WindowControl::Close,
      "X",
      icon=svg_icon(icon_win_close(), size=11.0, color~, follow_theme=false),
      width~,
      height~,
      style=btn_style,
      test_id="\{test_id_prefix}-close",
    ),
  ])
}
