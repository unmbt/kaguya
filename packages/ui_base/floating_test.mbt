///|
test "ui_base: compute_floating_position flips near bottom edge and shifts near right edge" {
  let anchor : @ui_dsl.NodeRect = {
    x: 720.0,
    y: 560.0,
    width: 100.0,
    height: 32.0,
  }
  let pos = @ui_base.compute_floating_position(
    anchor~,
    floating_width=200.0,
    floating_height=120.0,
    viewport_width=800.0,
    viewport_height=600.0,
    placement=@ui_base.FloatingPlacement::BottomStart,
    offset=6.0,
    padding=8.0,
  )
  assert_true(pos.flipped)
  assert_eq(pos.placement, @ui_base.FloatingPlacement::TopStart)
  // TopStart y = 560 - 120 - 6 = 434
  assert_eq(pos.y, 434.0)
  // Shifted left so right edge stays inside 800 - 8 = 792 -> x = 592
  assert_true(pos.shifted)
  assert_eq(pos.x, 592.0)
}

///|
test "ui_base: compute_floating_position keeps placement when within viewport" {
  let anchor : @ui_dsl.NodeRect = {
    x: 100.0,
    y: 100.0,
    width: 80.0,
    height: 30.0,
  }
  let pos = @ui_base.compute_floating_position(
    anchor~,
    floating_width=150.0,
    floating_height=80.0,
    viewport_width=1280.0,
    viewport_height=720.0,
    placement=@ui_base.FloatingPlacement::BottomStart,
    offset=4.0,
  )
  assert_true(!pos.flipped)
  assert_true(!pos.shifted)
  assert_eq(pos.placement, @ui_base.FloatingPlacement::BottomStart)
  assert_eq(pos.x, 100.0)
  assert_eq(pos.y, 134.0)
}

///|
test "ui_base: compute_floating_arrow centers over trigger and overlap covers trigger" {
  // Anchor centered at x = 350, width = 100 -> anchor_cx = 400
  let anchor : @ui_dsl.NodeRect = {
    x: 350.0,
    y: 200.0,
    width: 100.0,
    height: 34.0,
  }
  let pos = @ui_base.compute_floating_position(
    anchor~,
    floating_width=240.0,
    floating_height=48.0,
    viewport_width=1280.0,
    viewport_height=720.0,
    placement=@ui_base.FloatingPlacement::Top,
    offset=10.0,
  )
  // Popover x = 350 + (100 - 240)/2 = 280; arrow center should be at 400 - 280 = 120 -> ax = 120 - 4.25 = 115.75
  let (ax, _) = @ui_base.compute_floating_arrow(
    pos.placement,
    anchor,
    pos.x,
    pos.y,
    240.0,
    48.0,
    arrow_size=8.5,
    edge_padding=10.0,
  )
  assert_true(ax > 114.0 && ax < 117.0)

  // Left-shifted popover near left viewport edge: arrow still points to trigger center!
  let left_anchor : @ui_dsl.NodeRect = {
    x: 40.0,
    y: 200.0,
    width: 80.0,
    height: 34.0,
  }
  let pos_shifted = @ui_base.compute_floating_position(
    anchor=left_anchor,
    floating_width=240.0,
    floating_height=48.0,
    viewport_width=1280.0,
    viewport_height=720.0,
    placement=@ui_base.FloatingPlacement::Top,
    offset=10.0,
  )
  assert_true(pos_shifted.shifted)
  assert_eq(pos_shifted.x, 8.0)
  // anchor_cx = 80; relative to pos.x = 8 -> 72 -> ax = 72 - 4.25 = 67.75
  let (ax_s, _) = @ui_base.compute_floating_arrow(
    pos_shifted.placement,
    left_anchor,
    pos_shifted.x,
    pos_shifted.y,
    240.0,
    48.0,
    arrow_size=8.5,
    edge_padding=10.0,
  )
  assert_true(ax_s > 66.0 && ax_s < 69.0)

  // Overlap mode aligns directly over anchor without flipping
  let pos_ov = @ui_base.compute_floating_position(
    anchor~,
    floating_width=200.0,
    floating_height=60.0,
    viewport_width=1280.0,
    viewport_height=720.0,
    placement=@ui_base.FloatingPlacement::TopStart,
    overlap=true,
  )
  assert_eq(pos_ov.x, 350.0)
  assert_eq(pos_ov.y, 200.0)
}
