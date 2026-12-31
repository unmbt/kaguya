///|
fn str_to_cps(s : String) -> Array[Int32] {
  let cps : Array[Int32] = []
  for ch in s {
    cps.push(ch.to_int())
  }
  cps
}

///|
fn visual_string_for_line(s : String, base_dir? : Bool) -> String {
  let cps = str_to_cps(s)
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  let para = resolve_bidi_paragraph(cps, base_dir?)
  let l1_levels = bidi_apply_l1(para.levels, para.orig_classes, para.base_level)
  let order = bidi_l2_reorder_indices(l1_levels)
  let sb = StringBuilder()
  for idx in order {
    let ch = chars[idx]
    let out_ch = if l1_levels[idx] % 2 == 1 { bidi_mirror_char(ch) } else { ch }
    sb.write_char(out_ch)
  }
  sb.to_string()
}

///|
fn line_visual_text(line : TextLine) -> String {
  let sb = StringBuilder()
  for c in line.clusters {
    sb.write_string(c.text)
  }
  sb.to_string()
}

///|
test "bidi_class_of covers Unicode UAX #9 categories accurately" {
  // Strong LTR & RTL & Arabic
  assert_eq(bidi_class_of('A'.to_int()), BidiClass::L)
  assert_eq(bidi_class_of('z'.to_int()), BidiClass::L)
  assert_eq(bidi_class_of(0x4E2D), BidiClass::L) // '中'
  assert_eq(bidi_class_of(0x05D0), BidiClass::R) // Hebrew Alef 'א'
  assert_eq(bidi_class_of(0xFB1D), BidiClass::R) // Hebrew presentation
  assert_eq(bidi_class_of(0x0627), BidiClass::AL) // Arabic Alef 'ا'
  assert_eq(bidi_class_of(0x061C), BidiClass::AL) // ALM
  assert_eq(bidi_class_of(0x061B), BidiClass::AL) // Arabic semicolon '؛'
  assert_eq(bidi_class_of(0x061F), BidiClass::AL) // Arabic question mark '؟'
  assert_eq(bidi_class_of(0x060C), BidiClass::CS) // Arabic comma '،'
  assert_eq(bidi_class_of(0x0710), BidiClass::AL) // Syriac
  assert_eq(bidi_class_of(0x0780), BidiClass::AL) // Thaana
  assert_eq(bidi_class_of(0x07CA), BidiClass::R) // NKo

  // Digits & Weak types
  assert_eq(bidi_class_of('0'.to_int()), BidiClass::EN)
  assert_eq(bidi_class_of('9'.to_int()), BidiClass::EN)
  assert_eq(bidi_class_of(0x0660), BidiClass::AN) // Arabic-Indic digit 0
  assert_eq(bidi_class_of(0x0669), BidiClass::AN) // Arabic-Indic digit 9
  assert_eq(bidi_class_of(0x06F0), BidiClass::EN) // Extended Arabic-Indic digit 0
  assert_eq(bidi_class_of(0x06F9), BidiClass::EN) // Extended Arabic-Indic digit 9
  assert_eq(bidi_class_of('+'.to_int()), BidiClass::ES)
  assert_eq(bidi_class_of('-'.to_int()), BidiClass::ES)
  assert_eq(bidi_class_of('#'.to_int()), BidiClass::ET)
  assert_eq(bidi_class_of('$'.to_int()), BidiClass::ET)
  assert_eq(bidi_class_of('%'.to_int()), BidiClass::ET)
  assert_eq(bidi_class_of(0x20AC), BidiClass::ET) // €
  assert_eq(bidi_class_of(0x00A3), BidiClass::ET) // £
  assert_eq(bidi_class_of(0x00A5), BidiClass::ET) // ¥
  assert_eq(bidi_class_of(0x00B0), BidiClass::ET) // °
  assert_eq(bidi_class_of(0x00B1), BidiClass::ET) // ±
  assert_eq(bidi_class_of(','.to_int()), BidiClass::CS)
  assert_eq(bidi_class_of('.'.to_int()), BidiClass::CS)
  assert_eq(bidi_class_of(':'.to_int()), BidiClass::CS)
  assert_eq(bidi_class_of('/'.to_int()), BidiClass::CS)

  // Combining marks (NSM)
  assert_eq(bidi_class_of(0x0301), BidiClass::NSM)
  assert_eq(bidi_class_of(0x05B0), BidiClass::NSM) // Hebrew Sheva
  assert_eq(bidi_class_of(0x064E), BidiClass::NSM) // Arabic Fatha

  // Separators, Whitespace, Neutral
  assert_eq(bidi_class_of('\n'.to_int()), BidiClass::B)
  assert_eq(bidi_class_of('\r'.to_int()), BidiClass::B)
  assert_eq(bidi_class_of(0x0085), BidiClass::B)
  assert_eq(bidi_class_of(0x2029), BidiClass::B)
  assert_eq(bidi_class_of('\t'.to_int()), BidiClass::S)
  assert_eq(bidi_class_of(0x000B), BidiClass::S)
  assert_eq(bidi_class_of(0x001F), BidiClass::S)
  assert_eq(bidi_class_of(' '.to_int()), BidiClass::WS)
  assert_eq(bidi_class_of(0x2000), BidiClass::WS)
  assert_eq(bidi_class_of(0x3000), BidiClass::WS)
  assert_eq(bidi_class_of('('.to_int()), BidiClass::ON)
  assert_eq(bidi_class_of(')'.to_int()), BidiClass::ON)

  // Explicit controls & isolates
  assert_eq(bidi_class_of(0x200E), BidiClass::L) // LRM
  assert_eq(bidi_class_of(0x200F), BidiClass::R) // RLM
  assert_eq(bidi_class_of(0x202A), BidiClass::LRE)
  assert_eq(bidi_class_of(0x202B), BidiClass::RLE)
  assert_eq(bidi_class_of(0x202C), BidiClass::PDF)
  assert_eq(bidi_class_of(0x202D), BidiClass::LRO)
  assert_eq(bidi_class_of(0x202E), BidiClass::RLO)
  assert_eq(bidi_class_of(0x2066), BidiClass::LRI)
  assert_eq(bidi_class_of(0x2067), BidiClass::RLI)
  assert_eq(bidi_class_of(0x2068), BidiClass::FSI)
  assert_eq(bidi_class_of(0x2069), BidiClass::PDI)
}

///|
test "bidi pure LTR fast-path and mixed CJK + English stay level 0" {
  let ascii = shape_text("Hello Kaguya 2026!", 14.0)
  assert_eq(ascii.base_rtl, false)
  assert_eq(ascii.has_bidi, false)
  for c in ascii.clusters {
    assert_eq(c.bidi_level, 0)
    assert_eq(c.is_rtl, false)
  }

  let cjk_mix = shape_text("辉夜 Kaguya GUI 引擎 123", 14.0)
  assert_eq(cjk_mix.base_rtl, false)
  assert_eq(cjk_mix.has_bidi, false)
  for c in cjk_mix.clusters {
    assert_eq(c.bidi_level, 0)
    assert_eq(c.is_rtl, false)
  }
  let laid = break_shaped_lines(cjk_mix, None, @ui_protocol.TextAlign::Left)
  assert_eq(line_visual_text(laid.lines[0]), "辉夜 Kaguya GUI 引擎 123")
}

///|
test "bidi P2/P3 pure Hebrew and Arabic RTL paragraphs" {
  let heb = resolve_bidi_paragraph(str_to_cps("שלום"))
  assert_eq(heb.base_level, 1)
  assert_eq(heb.base_rtl, true)
  assert_eq(heb.levels, [1, 1, 1, 1])
  assert_eq(visual_string_for_line("שלום"), "םולש")

  let ara = resolve_bidi_paragraph(str_to_cps("مرحبا"))
  assert_eq(ara.base_level, 1)
  assert_eq(ara.base_rtl, true)
  assert_eq(ara.levels, [1, 1, 1, 1, 1])
  assert_eq(visual_string_for_line("مرحبا"), "ابحرم")

  // Leading neutrals/digits before first strong Hebrew still auto-detect RTL (P2).
  let leading_num = resolve_bidi_paragraph(str_to_cps("123 שלום"))
  assert_eq(leading_num.base_level, 1)
  assert_eq(leading_num.base_rtl, true)
}

///|
test "bidi W2/W7/I2 Arabic with embedded English and European numbers" {
  // Arabic base RTL + European digits: W2 turns EN -> AN after AL, I2 raises AN to level 2 (LTR).
  let s1 = "مرحبا 2026"
  let p1 = resolve_bidi_paragraph(str_to_cps(s1))
  assert_eq(p1.base_level, 1)
  // 'م','ر','ح','ب','ا',' ' -> level 1; '2','0','2','6' -> level 2 (stays LTR!)
  assert_eq(p1.levels, [1, 1, 1, 1, 1, 1, 2, 2, 2, 2])
  assert_eq(visual_string_for_line(s1), "2026 ابحرم")

  // Arabic + embedded English + European number: W7 turns EN after L into L (level 2).
  let s2 = "مرحبا MoonBit 42 عالم"
  let p2 = resolve_bidi_paragraph(str_to_cps(s2))
  assert_eq(p2.base_level, 1)
  // Visual: "عالم" reversed, then "MoonBit 42" stays LTR, then "مرحبا" reversed!
  assert_eq(visual_string_for_line(s2), "ملاع MoonBit 42 ابحرم")

  // Arabic-Indic digits (AN) inside Hebrew/Arabic stay LTR (level 2).
  let s3 = "عدد ١٢٣"
  assert_eq(visual_string_for_line(s3), "١٢٣ ددع")
}

///|
test "bidi W4/W5/W6 weak separators and currency in LTR and RTL" {
  // LTR numeric formats stay completely level 0.
  assert_eq(visual_string_for_line("1,234.56", base_dir=false), "1,234.56")
  assert_eq(visual_string_for_line("$100", base_dir=false), "$100")
  assert_eq(visual_string_for_line("-5", base_dir=false), "-5")

  // RTL (Hebrew, R) + formatted European numbers:
  // W4 keeps ',' and '.' inside EN -> level 2, so "1,234.56" reads left-to-right!
  assert_eq(visual_string_for_line("שלום 1,234.56"), "1,234.56 םולש")

  // W5 turns ET '$' and '%' adjacent to EN into EN -> level 2!
  assert_eq(visual_string_for_line("מחיר $100"), "$100 ריחמ")
  assert_eq(visual_string_for_line("שיעור 50%"), "50% רועיש")

  // W4: single '-' between ENs stays EN ("1-5" -> level 2).
  assert_eq(visual_string_for_line("שלום 1-5"), "1-5 םולש")

  // W6: leading '-' before EN (not between two ENs) becomes ON -> N1 resolves to R (level 1).
  let neg_rtl = resolve_bidi_paragraph(str_to_cps("שלום -5"))
  assert_eq(neg_rtl.levels[5], 1) // '-' at level 1
  assert_eq(neg_rtl.levels[6], 2) // '5' at level 2
  assert_eq(visual_string_for_line("שלום -5"), "5- םולש")
}

///|
test "bidi N0 paired brackets algorithm (BPA) and L4 mirroring" {
  assert_eq(bidi_mirror_char('('), ')')
  assert_eq(bidi_mirror_char(')'), '(')
  assert_eq(bidi_mirror_char('['), ']')
  assert_eq(bidi_mirror_char(']'), '[')
  assert_eq(bidi_mirror_char('{'), '}')
  assert_eq(bidi_mirror_char('}'), '{')
  assert_eq(bidi_mirror_char('<'), '>')
  assert_eq(bidi_mirror_char('>'), '<')
  assert_eq(bidi_mirror_char('\u{00AB}'), '\u{00BB}')
  assert_eq(bidi_mirror_char('\u{2039}'), '\u{203A}')
  assert_eq(bidi_mirror_char('A'), 'A')

  // Arabic + (English): N0c2 resolves '(' and ')' to embed_dir (R, level 1);
  // L2 puts ')' left of English and '(' right of English; L4 mirrors both -> "(English) ابحرم"!
  assert_eq(
    visual_string_for_line("مرحبا (English)"),
    "(English) ابحرم",
  )

  // Arabic + (عربي): N0b resolves '(' and ')' to embed_dir (R, level 1);
  // L2 reverses whole run; L4 mirrors '(' <-> ')' -> "(يبرع) ابحرم"!
  assert_eq(
    visual_string_for_line("مرحبا (عربي)"),
    "(يبرع) ابحرم",
  )

  // Arabic + English + (World): N0c1 sees preceding strong L (opp_dir), so '(' and ')'
  // resolve to L (level 2, even -> NOT mirrored!) -> "English (World) ابحرم"!
  assert_eq(
    visual_string_for_line("مرحبا English (World)"),
    "English (World) ابحرم",
  )

  // LTR paragraph with Hebrew inside brackets: "(שלום)" -> brackets stay level 0 (not mirrored),
  // Hebrew reverses inside: "(םולש)"!
  assert_eq(
    visual_string_for_line("Hello (שלום)", base_dir=false),
    "Hello (םולש)",
  )

  // CJK / fullwidth paired brackets in RTL context mirror cleanly too.
  assert_eq(
    visual_string_for_line("שלום 「אב」"),
    "「בא」 םולש",
  )
}

///|
test "bidi X1-X7 explicit overrides (RLO/LRO/PDF) and Unicode isolates (LRI/RLI/FSI/PDI)" {
  // RLO (U+202E) forces ASCII "abc" to RTL (level 1), PDF (U+202C) restores level 0.
  let rlo_str = "X\u{202E}abc\u{202C}Y"
  let rlo_p = resolve_bidi_paragraph(str_to_cps(rlo_str))
  assert_eq(rlo_p.base_level, 0)
  // 'X'(0), RLO(0), 'a'(1), 'b'(1), 'c'(1), PDF(1), 'Y'(0)
  assert_eq(rlo_p.levels[0], 0)
  assert_eq(rlo_p.levels[2], 1)
  assert_eq(rlo_p.levels[3], 1)
  assert_eq(rlo_p.levels[4], 1)
  assert_eq(rlo_p.levels[6], 0)
  // Reordering "abc" gives "cba" between X and Y!
  let rlo_shaped = shape_text(rlo_str, 14.0)
  assert_true(rlo_shaped.has_bidi)
  let rlo_laid = break_shaped_lines(
    rlo_shaped,
    None,
    @ui_protocol.TextAlign::Left,
  )
  let rlo_visible = StringBuilder()
  for c in rlo_laid.lines[0].clusters {
    let mut is_ctrl = false
    for ch in c.text {
      if is_bidi_control(ch.to_int()) {
        is_ctrl = true
      }
    }
    if !is_ctrl {
      rlo_visible.write_string(c.text)
    }
  }
  assert_eq(rlo_visible.to_string(), "XcbaY")

  // LRO (U+202D) inside RTL forces Hebrew "אבג" to render LTR (level 2)!
  let lro_str = "\u{202D}אבג\u{202C}"
  let lro_p = resolve_bidi_paragraph(str_to_cps(lro_str), base_dir=true)
  assert_eq(lro_p.levels[1], 2)
  assert_eq(lro_p.levels[2], 2)
  assert_eq(lro_p.levels[3], 2)

  // P2 MUST skip characters inside isolates (LRI/RLI/FSI..PDI) when picking paragraph base_dir!
  // Here LRI encloses Hebrew, followed by English "Hi" outside isolate -> base_level MUST be 0 (LTR)!
  let iso_p2 = resolve_bidi_paragraph(str_to_cps("\u{2066}שלום\u{2069} Hi"))
  assert_eq(iso_p2.base_level, 0)
  assert_eq(iso_p2.base_rtl, false)

  // FSI (U+2068) inspects first strong inside its own isolate:
  // Inside LTR paragraph, FSI with Hebrew gets odd level 1 (acts as RLI),
  // while FSI with Latin gets even level 2 (acts as LRI).
  let fsi_rtl = resolve_bidi_paragraph(
    str_to_cps("A \u{2068}אב\u{2069} B"),
    base_dir=false,
  )
  assert_eq(fsi_rtl.levels[3], 1) // 'א' inside FSI -> RLI level 1
  assert_eq(fsi_rtl.levels[4], 1) // 'ב' inside FSI -> RLI level 1

  let fsi_ltr = resolve_bidi_paragraph(
    str_to_cps("א \u{2068}XY\u{2069} ב"),
    base_dir=true,
  )
  assert_eq(fsi_ltr.levels[3], 2) // 'X' inside FSI -> LRI level 2
  assert_eq(fsi_ltr.levels[4], 2) // 'Y' inside FSI -> LRI level 2

  // Isolate prevents adjacent RTL word and number from colliding across isolate boundary:
  // Without isolate, "אבג 1" in LTR puts '1' next to 'אבג'; with RLI..PDI, the isolate is neutral in outer run.
  let rli_p = resolve_bidi_paragraph(
    str_to_cps("A \u{2067}אב\u{2069} 1"),
    base_dir=false,
  )
  // '1' sees 'A' (L) in the outer isolating run sequence -> W7 resolves '1' to L (level 0)!
  assert_eq(rli_p.levels[7], 0)
}

///|
test "bidi L1 multi-line trailing whitespace reset and shape_text/break_shaped_lines" {
  // Direct L1 unit test: LTR paragraph (base_level=0) with RTL word + trailing spaces at level 1.
  // L1 must reset the trailing spaces to base_level (0) so they remain at the visual right end!
  let line_levels : Array[Int32] = [0, 0, 1, 1, 1, 1, 1]
  let line_classes : Array[BidiClass] = [
    BidiClass::L,
    BidiClass::WS,
    BidiClass::R,
    BidiClass::R,
    BidiClass::R,
    BidiClass::WS,
    BidiClass::WS,
  ]
  let after_l1 = bidi_apply_l1(line_levels, line_classes, 0)
  assert_eq(after_l1, [0, 0, 1, 1, 1, 0, 0])
  let order = bidi_l2_reorder_indices(after_l1)
  // Indices 0,1 stay LTR; 2,3,4 reverse to 4,3,2; trailing spaces 5,6 stay at end!
  assert_eq(order, [0, 1, 4, 3, 2, 5, 6])

  // End-to-end shape_text + break_shaped_lines multi-line wrap test!
  // In "AB אבג דה" (LTR base), the space between "אבג" and "דה" is resolved to level 1 (N1: R WS R -> R).
  // When wrapped between "AB אבג " and "דה", L1 MUST reset the trailing space on line 1 back to level 0
  // so line 1 displays "AB גבא " (space at right end), NOT "AB  גבא"!
  let shaped = shape_text("AB אבג דה", 10.0)
  assert_eq(shaped.base_rtl, false)
  assert_true(shaped.has_bidi)
  // Before line-break, the space at index 6 between 'ג' and 'ד' has resolved level 1.
  assert_eq(shaped.clusters[6].bidi_level, 1)

  // Each char at 10.0px has fallback advance 6.0px -> "AB אבג " is 7 * 6.0 = 42.0px;
  // max_width = 45.0 wraps cleanly right before "דה".
  let laid = break_shaped_lines(
    shaped,
    Some((45.0 : Float)),
    @ui_protocol.TextAlign::Left,
  )
  assert_eq(laid.lines.length(), 2)
  assert_eq(line_visual_text(laid.lines[0]), "AB גבא ")
  assert_eq(line_visual_text(laid.lines[1]), "הד")
}

///|
test "bidi LaidOutText caret_rect and hit_test_index stay visually consistent" {
  // Pure RTL Hebrew "אבג" (logical 0='א', 1='ב', 2='ג'; visual left-to-right: 'ג', 'ב', 'א').
  let shaped = shape_text("אבג", 10.0)
  let laid = break_shaped_lines(shaped, None, @ui_protocol.TextAlign::Left)
  assert_eq(laid.lines.length(), 1)
  assert_eq(line_visual_text(laid.lines[0]), "גבא")

  let c0 = laid.caret_rect(0) // logical start -> RIGHT edge of 'א'
  let c1 = laid.caret_rect(1) // between 'א' and 'ב'
  let c2 = laid.caret_rect(2) // between 'ב' and 'ג'
  let c3 = laid.caret_rect(3) // logical end -> LEFT edge of 'ג'
  assert_true(c0.x > c1.x)
  assert_true(c1.x > c2.x)
  assert_true(c2.x > c3.x)

  // Clicking visual left edge hits logical end (3); visual right edge hits logical start (0).
  assert_eq(laid.hit_test_index(c3.x + (0.5 : Float), (2.0 : Float)), 3)
  assert_eq(laid.hit_test_index(c0.x - (0.5 : Float), (2.0 : Float)), 0)
  // Clicking near middle of 'ב' right half -> logical 1, left half -> logical 2.
  assert_eq(laid.hit_test_index(c1.x - (0.5 : Float), (2.0 : Float)), 1)
  assert_eq(laid.hit_test_index(c2.x + (0.5 : Float), (2.0 : Float)), 2)

  // Pure LTR regression check: caret moves strictly left-to-right and hit_test matches.
  let ltr = break_shaped_lines(
    shape_text("ABC", 10.0),
    None,
    @ui_protocol.TextAlign::Left,
  )
  let l0 = ltr.caret_rect(0)
  let l1 = ltr.caret_rect(1)
  let l2 = ltr.caret_rect(2)
  let l3 = ltr.caret_rect(3)
  assert_true(l0.x < l1.x)
  assert_true(l1.x < l2.x)
  assert_true(l2.x < l3.x)
  assert_eq(ltr.hit_test_index(l0.x + (0.5 : Float), (2.0 : Float)), 0)
  assert_eq(ltr.hit_test_index(l3.x - (0.5 : Float), (2.0 : Float)), 3)
}
