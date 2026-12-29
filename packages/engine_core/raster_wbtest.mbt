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

///|
test "deterministic headless font delivers TrueType-calibrated proportional advances and AA coverage" {
  install_deterministic_headless_font()
  let w_narrow = measure_deterministic_cluster(
    "i",
    16.0,
    @ui_protocol.FontWeight::Regular,
  )
  let w_mid = measure_deterministic_cluster(
    "a",
    16.0,
    @ui_protocol.FontWeight::Regular,
  )
  let w_wide = measure_deterministic_cluster(
    "W",
    16.0,
    @ui_protocol.FontWeight::Regular,
  )
  let w_bold = measure_deterministic_cluster(
    "W",
    16.0,
    @ui_protocol.FontWeight::Bold,
  )
  assert_true(w_narrow < w_mid && w_mid < w_wide)
  assert_true(w_bold > w_wide)

  // Rasterized glyph has anti-aliased grayscale coverage (both partial & solid alpha).
  let g = rasterize_deterministic_glyph(
    "A",
    18.0,
    @ui_protocol.FontWeight::Regular,
  )
  assert_true(g is Some(_))
  let glyph = g.unwrap()
  assert_true(glyph.width > 0 && glyph.height > 0)
  let mut has_partial_aa = false
  let mut has_ink = false
  for i in 0..<glyph.alpha.length() {
    let v = glyph.alpha[i].to_int()
    if v > 0 {
      has_ink = true
    }
    if v > 0 && v < 255 {
      has_partial_aa = true
    }
  }
  assert_true(has_ink)
  assert_true(has_partial_aa)

  // Fast ASCII measurement path picks up the installed deterministic proportional advances.
  let fast_ii = measure_ascii_width_fast("iiii", 16.0)
  let fast_ww = measure_ascii_width_fast("WWWW", 16.0)
  assert_true(fast_ii is Some(_) && fast_ww is Some(_))
  assert_true(fast_ii.unwrap() < fast_ww.unwrap())

  uninstall_deterministic_headless_font()
}
