///|
test "fallback 5x7 bitmap scale never exceeds deterministic ASCII advance across UI font sizes" {
  let sizes : Array[Float] = [
    (6.0 : Float),
    (10.0 : Float),
    (12.0 : Float),
    (13.0 : Float),
    (14.0 : Float),
    (15.0 : Float),
    (16.0 : Float),
    (18.0 : Float),
    (20.0 : Float),
    (24.0 : Float),
    (32.0 : Float),
    (48.0 : Float),
  ]
  for phys in sizes {
    let scale = fallback_5x7_scale(phys)
    assert_true(scale >= 1)
    let glyph_w = Float::from_int(5 * scale)
    let ascii_adv = phys * (0.6 : Float)
    if phys >= (10.0 : Float) {
      assert_true(
        glyph_w + Float::from_int(scale) <= ascii_adv + (0.01 : Float),
      )
    }
  }
}
