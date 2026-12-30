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
