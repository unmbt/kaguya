///|
fn art_pill(
  w_px : Float,
  h_px : Float,
  color : @ui_protocol.Color,
  opacity_val~ : Float = 0.92,
) -> @ui_dsl.Node {
  @ui_dsl.row(
    width=@ui_protocol.Size::Px(w_px),
    height=@ui_protocol.Size::Px(h_px),
    radius=h_px / (2.0 : Float),
    bg=color,
    opacity=opacity_val,
  )
}

///|
fn art_dot(
  d_px : Float,
  color : @ui_protocol.Color,
  opacity_val~ : Float = 0.88,
) -> @ui_dsl.Node {
  @ui_dsl.row(
    width=@ui_protocol.Size::Px(d_px),
    height=@ui_protocol.Size::Px(d_px),
    radius=d_px / (2.0 : Float),
    bg=color,
    opacity=opacity_val,
  )
}

///|
fn art_spacer(w_px : Float) -> @ui_dsl.Node {
  @ui_dsl.row(
    width=@ui_protocol.Size::Px(w_px),
    height=@ui_protocol.Size::Px(1.0),
  )
}

///|
/// Naive UI-inspired geometric pill cluster flanking the left edge of the Home hero banner.
/// Springs smoothly in from the left on mount via 120Hz render-thread physics.
pub fn left_hero_art() -> @ui_dsl.Node {
  let emerald = @ui_protocol.Color::hex(0x63E2B7U)
  let amber = @ui_protocol.Color::hex(0xF2C97DU)
  let sky = @ui_protocol.Color::hex(0x70C0E8U)
  let coral = @ui_protocol.Color::hex(0xE88080U)
  let violet = @ui_protocol.Color::hex(0xA78BFAU)

  let node = @ui_dsl.column(
    width=@ui_protocol.Size::Px(180.0),
    gap=14.0,
    align=@ui_protocol.Align::Start,
    justify=@ui_protocol.Justify::Center,
    test_id="home-hero-art-left",
    children=[
      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
        art_pill(110.0, 18.0, emerald, opacity_val=0.92),
        art_dot(14.0, amber, opacity_val=0.86),
      ]),
      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
        art_spacer(22.0),
        art_pill(88.0, 16.0, sky, opacity_val=0.86),
        art_dot(10.0, emerald, opacity_val=0.72),
      ]),
      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
        art_pill(134.0, 20.0, violet, opacity_val=0.88),
        art_dot(12.0, coral, opacity_val=0.85),
      ]),
      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
        art_spacer(14.0),
        art_pill(94.0, 16.0, amber, opacity_val=0.90),
        art_pill(38.0, 16.0, emerald, opacity_val=0.70),
      ]),
      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
        art_pill(74.0, 16.0, coral, opacity_val=0.84),
        art_dot(14.0, sky, opacity_val=0.88),
        art_dot(8.0, violet, opacity_val=0.70),
      ]),
      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
        art_spacer(28.0),
        art_pill(104.0, 14.0, emerald, opacity_val=0.58),
        art_dot(10.0, amber, opacity_val=0.75),
      ]),
    ],
  )
  @ui_dsl.animate_enter(
    node,
    from_opacity=0.0,
    from_tx=-44.0,
    delay_ms=160.0,
    transition=@ui_protocol.Transition::spring_duration(
      duration_s=0.72,
      bounce=0.18,
    ),
  )
  node
}

///|
/// Naive UI-inspired geometric pill cluster flanking the right edge of the Home hero banner.
/// Springs smoothly in from the right on mount via 120Hz render-thread physics.
pub fn right_hero_art() -> @ui_dsl.Node {
  let emerald = @ui_protocol.Color::hex(0x63E2B7U)
  let amber = @ui_protocol.Color::hex(0xF2C97DU)
  let sky = @ui_protocol.Color::hex(0x70C0E8U)
  let coral = @ui_protocol.Color::hex(0xE88080U)
  let violet = @ui_protocol.Color::hex(0xA78BFAU)

  let node = @ui_dsl.column(
    width=@ui_protocol.Size::Px(180.0),
    gap=14.0,
    align=@ui_protocol.Align::End,
    justify=@ui_protocol.Justify::Center,
    test_id="home-hero-art-right",
    children=[
      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
        art_dot(12.0, violet, opacity_val=0.84),
        art_pill(102.0, 18.0, sky, opacity_val=0.90),
      ]),
      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
        art_dot(10.0, coral, opacity_val=0.80),
        art_pill(92.0, 16.0, emerald, opacity_val=0.88),
        art_spacer(18.0),
      ]),
      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
        art_dot(14.0, amber, opacity_val=0.90),
        art_pill(130.0, 20.0, coral, opacity_val=0.85),
      ]),
      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
        art_pill(38.0, 16.0, sky, opacity_val=0.72),
        art_pill(96.0, 16.0, violet, opacity_val=0.88),
        art_spacer(12.0),
      ]),
      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
        art_dot(8.0, emerald, opacity_val=0.74),
        art_dot(14.0, coral, opacity_val=0.82),
        art_pill(78.0, 16.0, amber, opacity_val=0.88),
      ]),
      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
        art_dot(10.0, sky, opacity_val=0.76),
        art_pill(106.0, 14.0, emerald, opacity_val=0.58),
        art_spacer(24.0),
      ]),
    ],
  )
  @ui_dsl.animate_enter(
    node,
    from_opacity=0.0,
    from_tx=44.0,
    delay_ms=160.0,
    transition=@ui_protocol.Transition::spring_duration(
      duration_s=0.72,
      bounce=0.18,
    ),
  )
  node
}
