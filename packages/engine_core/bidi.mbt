///|
/// Unicode Bidirectional Algorithm (UAX #9) character classes.
#derive(Eq, Debug)
pub(all) enum BidiClass {
  // Strong types
  L
  R
  AL
  // Weak types
  EN
  ES
  ET
  AN
  CS
  NSM
  BN
  // Neutral / Separator types
  B
  S
  WS
  ON
  // Explicit Embeddings and Overrides
  LRE
  LRO
  RLE
  RLO
  PDF
  // Explicit Isolates
  LRI
  RLI
  FSI
  PDI
}

///|
/// Resolved UAX #9 BiDi metadata for a paragraph of Unicode scalar values.
#derive(Eq, Debug)
pub(all) struct BidiParagraph {
  base_level : Int32
  base_rtl : Bool
  levels : Array[Int32]
  orig_classes : Array[BidiClass]
}

///|
priv enum OverrideStatus {
  Neutral
  LeftToRight
  RightToLeft
}

///|
priv struct DirectionalStatus {
  level : Int32
  override_status : OverrideStatus
  isolate_status : Bool
}

///|
priv struct LevelRun {
  indices : Array[Int32]
  level : Int32
}

///|
const BIDI_MAX_DEPTH : Int32 = 125

///|
const BIDI_MAX_BRACKET_STACK : Int32 = 63

///|
/// Return `true` when `cls` is an explicit isolate initiator (`LRI`, `RLI`, or `FSI`).
fn is_isolate_initiator(cls : BidiClass) -> Bool {
  cls is (BidiClass::LRI | BidiClass::RLI | BidiClass::FSI)
}

///|
/// Return `true` when `cls` is removed by UAX #9 rule X9 (`RLE`, `LRE`, `RLO`, `LRO`, `PDF`, `BN`).
fn is_x9_removed(cls : BidiClass) -> Bool {
  cls
  is (BidiClass::RLE
  | BidiClass::LRE
  | BidiClass::RLO
  | BidiClass::LRO
  | BidiClass::PDF
  | BidiClass::BN)
}

///|
/// Return `true` when `cls` is a neutral or isolate formatting type for N1/N2.
fn is_neutral_or_isolate(cls : BidiClass) -> Bool {
  cls
  is (BidiClass::B
  | BidiClass::S
  | BidiClass::WS
  | BidiClass::ON
  | BidiClass::FSI
  | BidiClass::LRI
  | BidiClass::RLI
  | BidiClass::PDI)
}

///|
/// Return `true` when `cls` is resettable by UAX #9 rule L1 (including retained X9 format chars).
fn is_l1_resettable(cls : BidiClass) -> Bool {
  cls
  is (BidiClass::WS
  | BidiClass::FSI
  | BidiClass::LRI
  | BidiClass::RLI
  | BidiClass::PDI
  | BidiClass::BN
  | BidiClass::LRE
  | BidiClass::RLE
  | BidiClass::LRO
  | BidiClass::RLO
  | BidiClass::PDF)
}

///|
/// Return `true` when `cp` is an invisible Unicode BiDi formatting control character.
pub fn is_bidi_control(cp : Int32) -> Bool {
  cp == 0x061C ||
  cp == 0x200E ||
  cp == 0x200F ||
  (cp >= 0x202A && cp <= 0x202E) ||
  (cp >= 0x2066 && cp <= 0x2069)
}

///|
/// Return `true` when `cls` requires running the full UAX #9 BiDi resolver (non-pure-LTR).
fn class_needs_bidi(cls : BidiClass) -> Bool {
  cls
  is (BidiClass::R
  | BidiClass::AL
  | BidiClass::AN
  | BidiClass::LRE
  | BidiClass::RLE
  | BidiClass::LRO
  | BidiClass::RLO
  | BidiClass::PDF
  | BidiClass::LRI
  | BidiClass::RLI
  | BidiClass::FSI
  | BidiClass::PDI)
}

///|
/// Classify a Unicode scalar value `cp` into its UAX #9 `BidiClass`.
pub fn bidi_class_of(cp : Int32) -> BidiClass {
  // Fast path: ASCII (U+0000..U+007F)
  if cp <= 0x7F {
    if (cp >= 0x41 && cp <= 0x5A) || (cp >= 0x61 && cp <= 0x7A) {
      return BidiClass::L
    }
    if cp >= 0x30 && cp <= 0x39 {
      return BidiClass::EN
    }
    if cp == 0x20 || cp == 0x0C {
      return BidiClass::WS
    }
    if cp == 0x2B || cp == 0x2D {
      return BidiClass::ES
    }
    if cp == 0x23 || cp == 0x24 || cp == 0x25 {
      return BidiClass::ET
    }
    if cp == 0x2C || cp == 0x2E || cp == 0x2F || cp == 0x3A {
      return BidiClass::CS
    }
    if cp == 0x0A || cp == 0x0D || (cp >= 0x1C && cp <= 0x1E) {
      return BidiClass::B
    }
    if cp == 0x09 || cp == 0x0B || cp == 0x1F {
      return BidiClass::S
    }
    if cp < 0x20 || cp == 0x7F {
      return BidiClass::BN
    }
    return BidiClass::ON
  }

  // Latin-1 Supplement (U+0080..U+00FF)
  if cp <= 0xFF {
    if cp == 0x85 {
      return BidiClass::B
    }
    if cp <= 0x9F || cp == 0xAD {
      return BidiClass::BN
    }
    if cp == 0xA0 {
      return BidiClass::CS
    }
    if (cp >= 0xA2 && cp <= 0xA5) || cp == 0xB0 || cp == 0xB1 {
      return BidiClass::ET
    }
    if cp == 0xB2 || cp == 0xB3 || cp == 0xB9 {
      return BidiClass::EN
    }
    if cp == 0xAA ||
      cp == 0xB5 ||
      cp == 0xBA ||
      (cp >= 0xC0 && cp <= 0xD6) ||
      (cp >= 0xD8 && cp <= 0xF6) ||
      cp >= 0xF8 {
      return BidiClass::L
    }
    return BidiClass::ON
  }

  // Explicit directional formatting & isolate controls, general punctuation, whitespace (U+2000..U+20CF)
  if cp >= 0x2000 && cp <= 0x20CF {
    if cp <= 0x200A {
      return BidiClass::WS
    }
    if cp <= 0x200D {
      return BidiClass::BN
    }
    if cp == 0x200E {
      return BidiClass::L
    }
    if cp == 0x200F {
      return BidiClass::R
    }
    if cp == 0x2028 {
      return BidiClass::WS
    }
    if cp == 0x2029 {
      return BidiClass::B
    }
    if cp == 0x202A {
      return BidiClass::LRE
    }
    if cp == 0x202B {
      return BidiClass::RLE
    }
    if cp == 0x202C {
      return BidiClass::PDF
    }
    if cp == 0x202D {
      return BidiClass::LRO
    }
    if cp == 0x202E {
      return BidiClass::RLO
    }
    if cp == 0x202F || cp == 0x2044 {
      return BidiClass::CS
    }
    if cp >= 0x2030 && cp <= 0x2034 {
      return BidiClass::ET
    }
    if cp == 0x205F {
      return BidiClass::WS
    }
    if cp >= 0x2060 && cp <= 0x2064 {
      return BidiClass::BN
    }
    if cp == 0x2066 {
      return BidiClass::LRI
    }
    if cp == 0x2067 {
      return BidiClass::RLI
    }
    if cp == 0x2068 {
      return BidiClass::FSI
    }
    if cp == 0x2069 {
      return BidiClass::PDI
    }
    if cp >= 0x206A && cp <= 0x206F {
      return BidiClass::BN
    }
    if cp == 0x2070 ||
      (cp >= 0x2074 && cp <= 0x2079) ||
      (cp >= 0x2080 && cp <= 0x2089) {
      return BidiClass::EN
    }
    if cp == 0x207A || cp == 0x207B || cp == 0x208A || cp == 0x208B {
      return BidiClass::ES
    }
    if cp >= 0x20A0 && cp <= 0x20CF {
      return BidiClass::ET
    }
    if cp == 0x2071 || cp == 0x207F || (cp >= 0x2090 && cp <= 0x209C) {
      return BidiClass::L
    }
    return BidiClass::ON
  }

  // Combining marks (Latin, Greek, Cyrillic, General, Variation Selectors)
  if (cp >= 0x0300 && cp <= 0x036F) ||
    (cp >= 0x0483 && cp <= 0x0489) ||
    (cp >= 0x1AB0 && cp <= 0x1AFF) ||
    (cp >= 0x1DC0 && cp <= 0x1DFF) ||
    (cp >= 0x20D0 && cp <= 0x20FF) ||
    (cp >= 0xFE00 && cp <= 0xFE0F) ||
    (cp >= 0xFE20 && cp <= 0xFE2F) ||
    (cp >= 0xE0100 && cp <= 0xE01EF) {
    return BidiClass::NSM
  }

  // Hebrew block (U+0590..U+05FF)
  if cp >= 0x0590 && cp <= 0x05FF {
    if (cp >= 0x0591 && cp <= 0x05BD) ||
      cp == 0x05BF ||
      cp == 0x05C1 ||
      cp == 0x05C2 ||
      cp == 0x05C4 ||
      cp == 0x05C5 ||
      cp == 0x05C7 {
      return BidiClass::NSM
    }
    return BidiClass::R
  }

  // Arabic block (U+0600..U+06FF)
  if cp >= 0x0600 && cp <= 0x06FF {
    if cp <= 0x0605 || cp == 0x066B || cp == 0x066C || cp == 0x06DD {
      return BidiClass::AN
    }
    if cp == 0x0606 ||
      cp == 0x0607 ||
      cp == 0x060E ||
      cp == 0x060F ||
      cp == 0x06DE ||
      cp == 0x06E9 {
      return BidiClass::ON
    }
    if cp == 0x0609 || cp == 0x060A || cp == 0x066A {
      return BidiClass::ET
    }
    if cp == 0x060C {
      return BidiClass::CS
    }
    if (cp >= 0x0610 && cp <= 0x061A) ||
      (cp >= 0x064B && cp <= 0x065F) ||
      cp == 0x0670 ||
      (cp >= 0x06D6 && cp <= 0x06DC) ||
      (cp >= 0x06DF && cp <= 0x06E4) ||
      cp == 0x06E7 ||
      cp == 0x06E8 ||
      (cp >= 0x06EA && cp <= 0x06ED) {
      return BidiClass::NSM
    }
    if cp >= 0x0660 && cp <= 0x0669 {
      return BidiClass::AN
    }
    if cp >= 0x06F0 && cp <= 0x06F9 {
      return BidiClass::EN
    }
    return BidiClass::AL
  }

  // Syriac (U+0700..U+074F)
  if cp >= 0x0700 && cp <= 0x074F {
    if cp == 0x0711 || (cp >= 0x0730 && cp <= 0x074A) {
      return BidiClass::NSM
    }
    return BidiClass::AL
  }

  // Arabic Supplement (U+0750..U+077F)
  if cp >= 0x0750 && cp <= 0x077F {
    return BidiClass::AL
  }

  // Thaana (U+0780..U+07BF)
  if cp >= 0x0780 && cp <= 0x07BF {
    if cp >= 0x07A6 && cp <= 0x07B0 {
      return BidiClass::NSM
    }
    return BidiClass::AL
  }

  // NKo (U+07C0..U+07FF)
  if cp >= 0x07C0 && cp <= 0x07FF {
    if (cp >= 0x07EB && cp <= 0x07F3) || cp == 0x07FD {
      return BidiClass::NSM
    }
    if cp >= 0x07F6 && cp <= 0x07F9 {
      return BidiClass::ON
    }
    return BidiClass::R
  }

  // Samaritan & Mandaic (U+0800..U+085F)
  if cp >= 0x0800 && cp <= 0x085F {
    if (cp >= 0x0816 && cp <= 0x0819) ||
      (cp >= 0x081B && cp <= 0x0823) ||
      (cp >= 0x0825 && cp <= 0x0827) ||
      (cp >= 0x0829 && cp <= 0x082D) ||
      (cp >= 0x0859 && cp <= 0x085B) {
      return BidiClass::NSM
    }
    return BidiClass::R
  }

  // Syriac Supplement & Arabic Extended-B / Extended-A (U+0860..U+08FF)
  if cp >= 0x0860 && cp <= 0x08FF {
    if cp == 0x0890 || cp == 0x0891 || cp == 0x08E2 {
      return BidiClass::AN
    }
    if (cp >= 0x0898 && cp <= 0x089F) ||
      (cp >= 0x08CA && cp <= 0x08E1) ||
      (cp >= 0x08E3 && cp <= 0x08FF) {
      return BidiClass::NSM
    }
    return BidiClass::AL
  }

  // Hebrew & Arabic Presentation Forms (U+FB1D..U+FDFF, U+FE70..U+FEFF)
  if cp >= 0xFB1D && cp <= 0xFB4F {
    if cp == 0xFB1E {
      return BidiClass::NSM
    }
    if cp == 0xFB29 {
      return BidiClass::ES
    }
    return BidiClass::R
  }
  if cp >= 0xFB50 && cp <= 0xFDFF {
    if cp == 0xFD3E || cp == 0xFD3F || cp == 0xFDCF || cp == 0xFDDF {
      return BidiClass::ON
    }
    return BidiClass::AL
  }
  if cp == 0xFEFF {
    return BidiClass::BN
  }
  if cp >= 0xFE70 && cp <= 0xFEFE {
    return BidiClass::AL
  }

  // Whitespace outside U+2000..U+20CF
  if cp == 0x1680 || cp == 0x3000 {
    return BidiClass::WS
  }

  // Math, Arrows, Technical, Geometric, Dingbats, Brackets (U+2190..U+2BFF)
  if cp >= 0x2190 && cp <= 0x2BFF {
    if cp == 0x2212 {
      return BidiClass::ES
    }
    if cp == 0x2213 {
      return BidiClass::ET
    }
    return BidiClass::ON
  }

  // CJK Symbols & Punctuation (U+3001..U+303F)
  if cp >= 0x3001 && cp <= 0x303F {
    if cp >= 0x302A && cp <= 0x302D {
      return BidiClass::NSM
    }
    if (cp >= 0x3005 && cp <= 0x3007) ||
      (cp >= 0x3021 && cp <= 0x3029) ||
      (cp >= 0x3031 && cp <= 0x3035) ||
      (cp >= 0x3038 && cp <= 0x303C) {
      return BidiClass::L
    }
    return BidiClass::ON
  }
  if cp == 0x3099 || cp == 0x309A {
    return BidiClass::NSM
  }

  // Halfwidth & Fullwidth Forms (U+FF01..U+FFEF)
  if cp >= 0xFF01 && cp <= 0xFFEF {
    if cp >= 0xFF10 && cp <= 0xFF19 {
      return BidiClass::EN
    }
    if cp == 0xFF03 ||
      cp == 0xFF04 ||
      cp == 0xFF05 ||
      cp == 0xFFE0 ||
      cp == 0xFFE1 ||
      cp == 0xFFE5 ||
      cp == 0xFFE6 {
      return BidiClass::ET
    }
    if cp == 0xFF0B || cp == 0xFF0D {
      return BidiClass::ES
    }
    if cp == 0xFF0C || cp == 0xFF0E || cp == 0xFF0F || cp == 0xFF1A {
      return BidiClass::CS
    }
    if (cp >= 0xFF21 && cp <= 0xFF3A) ||
      (cp >= 0xFF41 && cp <= 0xFF5A) ||
      (cp >= 0xFF66 && cp <= 0xFFDC) {
      return BidiClass::L
    }
    return BidiClass::ON
  }

  // Ancient RTL scripts & Arabic Mathematical Alphabetic Symbols
  if cp >= 0x10800 && cp <= 0x10FFF {
    if cp >= 0x10E60 && cp <= 0x10E7E {
      return BidiClass::AN
    }
    if (cp >= 0x10D00 && cp <= 0x10D3F) || (cp >= 0x10E80 && cp <= 0x10FFF) {
      return BidiClass::AL
    }
    return BidiClass::R
  }
  if cp >= 0x1E800 && cp <= 0x1EFFF {
    if cp >= 0x1EC70 && cp <= 0x1EEFF {
      return BidiClass::AL
    }
    return BidiClass::R
  }

  // Emoji & Pictographs (Regional Indicators are strong L; other symbols are ON)
  if cp >= 0x1F000 && cp <= 0x1FAFF {
    if cp >= 0x1F1E6 && cp <= 0x1F1FF {
      return BidiClass::L
    }
    return BidiClass::ON
  }

  // Default: strong LTR scripts (Latin Extended, Greek, Cyrillic, CJK, Kana, Hangul, etc.)
  BidiClass::L
}

///|
/// Return the least odd integer strictly greater than `level`.
fn least_greater_odd(level : Int32) -> Int32 {
  if level % 2 == 0 {
    level + 1
  } else {
    level + 2
  }
}

///|
/// Return the least even integer strictly greater than `level`.
fn least_greater_even(level : Int32) -> Int32 {
  if level % 2 == 0 {
    level + 2
  } else {
    level + 1
  }
}

///|
/// UAX #9 rules P2 & P3: determine embedding level (`0` = LTR, `1` = RTL) for `classes[start..<end]`
/// by finding the first strong `L`, `R`, or `AL` outside nested isolate scopes.
fn determine_strong_level(
  classes : Array[BidiClass],
  start : Int32,
  end : Int32,
) -> Int32 {
  let mut isolate_depth = 0
  for i in start..<end {
    match classes[i] {
      BidiClass::LRI | BidiClass::RLI | BidiClass::FSI =>
        isolate_depth = isolate_depth + 1
      BidiClass::PDI =>
        if isolate_depth > 0 {
          isolate_depth = isolate_depth - 1
        }
      BidiClass::L => if isolate_depth == 0 { return 0 }
      BidiClass::R | BidiClass::AL => if isolate_depth == 0 { return 1 }
      _ => ()
    }
  }
  0
}

///|
/// Determine whether an `FSI` at `fsi_idx` behaves as `RLI` (`true`) or `LRI` (`false`) per rule X5c.
fn determine_fsi_rtl(
  classes : Array[BidiClass],
  fsi_idx : Int32,
  seg_end : Int32,
) -> Bool {
  let mut depth = 0
  let mut match_end = seg_end
  for i in (fsi_idx + 1)..<seg_end {
    match classes[i] {
      BidiClass::LRI | BidiClass::RLI | BidiClass::FSI => depth = depth + 1
      BidiClass::PDI =>
        if depth == 0 {
          match_end = i
          break
        } else {
          depth = depth - 1
        }
      _ => ()
    }
  }
  determine_strong_level(classes, fsi_idx + 1, match_end) == 1
}

///|
/// Canonicalize paired bracket codepoints for UAX #9 BD16 (U+2329/U+232A -> U+3008/U+3009).
fn canonical_bracket_cp(cp : Int32) -> Int32 {
  if cp == 0x2329 {
    0x3008
  } else if cp == 0x232A {
    0x3009
  } else {
    cp
  }
}

///|
/// If `cp` is a canonical opening bracket (Bidi_Paired_Bracket_Type=o), return `Some(closing_cp)`.
fn paired_bracket_close_of(cp : Int32) -> Int32? {
  match canonical_bracket_cp(cp) {
    0x0028 => Some(0x0029) // ( )
    0x005B => Some(0x005D) // [ ]
    0x007B => Some(0x007D) // { }
    0x0F3A => Some(0x0F3B) // ༺ ༻
    0x0F3C => Some(0x0F3D) // ༼ ༽
    0x169B => Some(0x169C) // ᚛ ᚜
    0x2045 => Some(0x2046) // ⁅ ⁆
    0x207D => Some(0x207E) // ⁽ ⁾
    0x208D => Some(0x208E) // ₍ ₎
    0x27E8 => Some(0x27E9) // ⟨ ⟩
    0x27EA => Some(0x27EB) // ⟪ ⟫
    0x2983 => Some(0x2984) // ⦃ ⦄
    0x2985 => Some(0x2986) // ⦅ ⦆
    0x3008 => Some(0x3009) // 〈 〉
    0x300A => Some(0x300B) // 《 》
    0x300C => Some(0x300D) // 「 」
    0x300E => Some(0x300F) // 『 』
    0x3010 => Some(0x3011) // 【 】
    0x3014 => Some(0x3015) // 〔 〕
    0x3016 => Some(0x3017) // 〖 〗
    0x3018 => Some(0x3019) // 〘 〙
    0x301A => Some(0x301B) // 〚 〛
    0xFF08 => Some(0xFF09) // （ ）
    0xFF3B => Some(0xFF3D) // ［ ］
    0xFF5B => Some(0xFF5D) // ｛ ｝
    0xFF5F => Some(0xFF60) // ｟ ｠
    0xFF62 => Some(0xFF63) // ｢ ｣
    _ => None
  }
}

///|
/// Return `true` when `cp` is a canonical closing bracket (Bidi_Paired_Bracket_Type=c).
fn is_paired_bracket_close(cp : Int32) -> Bool {
  match canonical_bracket_cp(cp) {
    0x0029
    | 0x005D
    | 0x007D
    | 0x0F3B
    | 0x0F3D
    | 0x169C
    | 0x2046
    | 0x207E
    | 0x208E
    | 0x27E9
    | 0x27EB
    | 0x2984
    | 0x2986
    | 0x3009
    | 0x300B
    | 0x300D
    | 0x300F
    | 0x3011
    | 0x3015
    | 0x3017
    | 0x3019
    | 0x301B
    | 0xFF09
    | 0xFF3D
    | 0xFF5D
    | 0xFF60
    | 0xFF63 => true
    _ => false
  }
}

///|
/// UAX #9 rule L4: return the mirrored glyph counterpart of `ch` for odd-level (RTL) runs.
pub fn bidi_mirror_char(ch : Char) -> Char {
  match ch.to_int() {
    0x0028 => ')' // ( -> )
    0x0029 => '(' // ) -> (
    0x003C => '>' // < -> >
    0x003E => '<' // > -> <
    0x005B => ']' // [ -> ]
    0x005D => '[' // ] -> [
    0x007B => '}' // { -> }
    0x007D => '{' // } -> {
    0x00AB => '\u{00BB}' // « -> »
    0x00BB => '\u{00AB}' // » -> «
    0x2039 => '\u{203A}' // ‹ -> ›
    0x203A => '\u{2039}' // › -> ‹
    0x2045 => '\u{2046}' // ⁅ -> ⁆
    0x2046 => '\u{2045}' // ⁆ -> ⁅
    0x207D => '\u{207E}' // ⁽ -> ⁾
    0x207E => '\u{207D}' // ⁾ -> ⁽
    0x208D => '\u{208E}' // ₍ -> ₎
    0x208E => '\u{208D}' // ₎ -> ₍
    0x2264 => '\u{2265}' // ≤ -> ≥
    0x2265 => '\u{2264}' // ≥ -> ≤
    0x2282 => '\u{2283}' // ⊂ -> ⊃
    0x2283 => '\u{2282}' // ⊃ -> ⊂
    0x2286 => '\u{2287}' // ⊆ -> ⊇
    0x2287 => '\u{2286}' // ⊇ -> ⊆
    0x2329 => '\u{232A}' // 〈 -> 〉
    0x232A => '\u{2329}' // 〉 -> 〈
    0x27E8 => '\u{27E9}' // ⟨ -> ⟩
    0x27E9 => '\u{27E8}' // ⟩ -> ⟨
    0x27EA => '\u{27EB}' // ⟪ -> ⟫
    0x27EB => '\u{27EA}' // ⟫ -> ⟪
    0x3008 => '\u{3009}' // 〈 -> 〉
    0x3009 => '\u{3008}' // 〉 -> 〈
    0x300A => '\u{300B}' // 《 -> 》
    0x300B => '\u{300A}' // 》 -> 《
    0x300C => '\u{300D}' // 「 -> 」
    0x300D => '\u{300C}' // 」 -> 「
    0x300E => '\u{300F}' // 『 -> 』
    0x300F => '\u{300E}' // 』 -> 『
    0x3010 => '\u{3011}' // 【 -> 】
    0x3011 => '\u{3010}' // 】 -> 【
    0x3014 => '\u{3015}' // 〔 -> 〕
    0x3015 => '\u{3014}' // 〕 -> 〔
    0xFF08 => '\u{FF09}' // （ -> ）
    0xFF09 => '\u{FF08}' // ） -> （
    0xFF3B => '\u{FF3D}' // ［ -> ］
    0xFF3D => '\u{FF3B}' // ］ -> ［
    0xFF5B => '\u{FF5D}' // ｛ -> ｝
    0xFF5D => '\u{FF5B}' // ｝ -> ｛
    _ => ch
  }
}

///|
/// Map a character type to its strong direction for N0 (`EN`/`AN` count as `R`).
fn n0_strong_type(cls : BidiClass) -> BidiClass? {
  match cls {
    BidiClass::L => Some(BidiClass::L)
    BidiClass::R | BidiClass::EN | BidiClass::AN => Some(BidiClass::R)
    _ => None
  }
}

///|
/// Apply UAX #9 rules W1–W7, N0 (BPA), N1–N2, and I1–I2 to one isolating run sequence.
fn resolve_isolating_run_sequence(
  cps : Array[Int32],
  orig_classes : Array[BidiClass],
  types : Array[BidiClass],
  levels : Array[Int32],
  seq : Array[Int32],
  seq_level : Int32,
  sos : BidiClass,
  eos : BidiClass,
) -> Unit {
  let m = seq.length()
  if m == 0 {
    return
  }

  // W1: Resolve NSM to previous type (or sos at start; ON after isolate initiator / PDI).
  for k in 0..<m {
    let idx = seq[k]
    if types[idx] == BidiClass::NSM {
      if k == 0 {
        types[idx] = sos
      } else {
        let prev_idx = seq[k - 1]
        let prev_t = types[prev_idx]
        if is_isolate_initiator(prev_t) || prev_t == BidiClass::PDI {
          types[idx] = BidiClass::ON
        } else {
          types[idx] = prev_t
        }
      }
    }
  }

  // W2: Change EN to AN if the previous strong type (L, R, AL, or sos) is AL.
  let mut last_strong = sos
  for k in 0..<m {
    let idx = seq[k]
    match types[idx] {
      BidiClass::L | BidiClass::R | BidiClass::AL => last_strong = types[idx]
      BidiClass::EN =>
        if last_strong == BidiClass::AL {
          types[idx] = BidiClass::AN
        }
      _ => ()
    }
  }

  // W3: Change all AL to R.
  for k in 0..<m {
    let idx = seq[k]
    if types[idx] == BidiClass::AL {
      types[idx] = BidiClass::R
    }
  }

  // W4: Single ES between ENs -> EN; single CS between matching ENs or ANs -> EN/AN.
  if m >= 3 {
    for k in 1..<(m - 1) {
      let idx = seq[k]
      let prev_t = types[seq[k - 1]]
      let next_t = types[seq[k + 1]]
      match types[idx] {
        BidiClass::ES =>
          if prev_t == BidiClass::EN && next_t == BidiClass::EN {
            types[idx] = BidiClass::EN
          }
        BidiClass::CS =>
          if prev_t == BidiClass::EN && next_t == BidiClass::EN {
            types[idx] = BidiClass::EN
          } else if prev_t == BidiClass::AN && next_t == BidiClass::AN {
            types[idx] = BidiClass::AN
          }
        _ => ()
      }
    }
  }

  // W5: Sequence of ETs adjacent to EN -> EN.
  let mut k = 0
  while k < m {
    if types[seq[k]] == BidiClass::ET {
      let s = k
      while k < m && types[seq[k]] == BidiClass::ET {
        k = k + 1
      }
      let prev_en = s > 0 && types[seq[s - 1]] == BidiClass::EN
      let next_en = k < m && types[seq[k]] == BidiClass::EN
      if prev_en || next_en {
        for j in s..<k {
          types[seq[j]] = BidiClass::EN
        }
      }
    } else {
      k = k + 1
    }
  }

  // W6: Remaining ES, ET, CS -> ON.
  for i in 0..<m {
    let idx = seq[i]
    if types[idx] is (BidiClass::ES | BidiClass::ET | BidiClass::CS) {
      types[idx] = BidiClass::ON
    }
  }

  // W7: Change EN to L if previous strong type (L, R, or sos) is L.
  last_strong = sos
  for i in 0..<m {
    let idx = seq[i]
    match types[idx] {
      BidiClass::L | BidiClass::R => last_strong = types[idx]
      BidiClass::EN =>
        if last_strong == BidiClass::L {
          types[idx] = BidiClass::L
        }
      _ => ()
    }
  }

  let embed_dir = if seq_level % 2 == 1 { BidiClass::R } else { BidiClass::L }
  let opp_dir = if embed_dir == BidiClass::R {
    BidiClass::L
  } else {
    BidiClass::R
  }

  // N0: Unicode Bidirectional Paired Brackets Algorithm (BD16 + N0).
  let bracket_stack : Array[(Int32, Int32)] = []
  let pairs : Array[(Int32, Int32)] = []
  let mut overflowed = false
  for i in 0..<m {
    let idx = seq[i]
    if types[idx] != BidiClass::ON {
      continue
    }
    let cp = canonical_bracket_cp(cps[idx])
    match paired_bracket_close_of(cp) {
      Some(close_cp) => {
        if bracket_stack.length() >= BIDI_MAX_BRACKET_STACK {
          overflowed = true
          break
        }
        bracket_stack.push((i, close_cp))
      }
      None =>
        if is_paired_bracket_close(cp) {
          let mut s = bracket_stack.length() - 1
          while s >= 0 {
            if bracket_stack[s].1 == cp {
              pairs.push((bracket_stack[s].0, i))
              while bracket_stack.length() > s {
                ignore(bracket_stack.pop())
              }
              break
            }
            s = s - 1
          }
        }
    }
  }
  if !overflowed && pairs.length() > 0 {
    // Sort pairs in ascending order of opening bracket position (insertion sort).
    for i in 1..<pairs.length() {
      let cur = pairs[i]
      let mut j = i - 1
      while j >= 0 && pairs[j].0 > cur.0 {
        pairs[j + 1] = pairs[j]
        j = j - 1
      }
      pairs[j + 1] = cur
    }
    for pair in pairs {
      let (open_k, close_k) = pair
      let mut found_embed = false
      let mut found_opp = false
      for inner in (open_k + 1)..<close_k {
        match n0_strong_type(types[seq[inner]]) {
          Some(st) =>
            if st == embed_dir {
              found_embed = true
              break
            } else {
              found_opp = true
            }
          None => ()
        }
      }
      let resolved : BidiClass? = if found_embed {
        Some(embed_dir)
      } else if found_opp {
        let mut ctx = sos
        let mut back = open_k - 1
        while back >= 0 {
          match n0_strong_type(types[seq[back]]) {
            Some(st) => {
              ctx = st
              break
            }
            None => back = back - 1
          }
        }
        if ctx == opp_dir {
          Some(opp_dir)
        } else {
          Some(embed_dir)
        }
      } else {
        None
      }
      if resolved is Some(rdir) {
        types[seq[open_k]] = rdir
        let mut j = open_k + 1
        while j < m && orig_classes[seq[j]] == BidiClass::NSM {
          types[seq[j]] = rdir
          j = j + 1
        }
        types[seq[close_k]] = rdir
        let mut j2 = close_k + 1
        while j2 < m && orig_classes[seq[j2]] == BidiClass::NSM {
          types[seq[j2]] = rdir
          j2 = j2 + 1
        }
      }
    }
  }

  // N1 & N2: Resolve neutral and isolate formatting types.
  let mut ni = 0
  while ni < m {
    if is_neutral_or_isolate(types[seq[ni]]) {
      let s = ni
      while ni < m && is_neutral_or_isolate(types[seq[ni]]) {
        ni = ni + 1
      }
      let before = if s == 0 {
        sos
      } else if types[seq[s - 1]] == BidiClass::L {
        BidiClass::L
      } else {
        BidiClass::R
      }
      let after = if ni == m {
        eos
      } else if types[seq[ni]] == BidiClass::L {
        BidiClass::L
      } else {
        BidiClass::R
      }
      let target = if before == after { before } else { embed_dir }
      for j in s..<ni {
        types[seq[j]] = target
      }
    } else {
      ni = ni + 1
    }
  }

  // I1 & I2: Resolve implicit embedding levels.
  for i in 0..<m {
    let idx = seq[i]
    let lvl = levels[idx]
    let t = types[idx]
    if lvl % 2 == 0 {
      if t == BidiClass::R {
        levels[idx] = lvl + 1
      } else if t == BidiClass::AN || t == BidiClass::EN {
        levels[idx] = lvl + 2
      }
    } else if t == BidiClass::L || t == BidiClass::AN || t == BidiClass::EN {
      levels[idx] = lvl + 1
    }
  }
}

///|
/// Build X10 level runs and isolating run sequences for paragraph segment `[seg_start, seg_end)`,
/// then run W1–W7, N0–N2, and I1–I2 on each sequence.
fn resolve_segment_runs(
  cps : Array[Int32],
  orig_classes : Array[BidiClass],
  types : Array[BidiClass],
  levels : Array[Int32],
  removed : Array[Bool],
  seg_start : Int32,
  seg_end : Int32,
  base_level : Int32,
) -> Unit {
  if seg_start >= seg_end {
    return
  }

  // Build level runs (BD7) from non-removed characters in [seg_start, seg_end).
  let runs : Array[LevelRun] = []
  let pos_to_run : Map[Int32, Int32] = Map([])
  let non_removed : Array[Int32] = []

  for i in seg_start..<seg_end {
    if removed[i] || orig_classes[i] == BidiClass::B {
      continue
    }
    non_removed.push(i)
    let lvl = levels[i]
    if runs.length() > 0 && runs[runs.length() - 1].level == lvl {
      let r_idx = runs.length() - 1
      runs[r_idx].indices.push(i)
      pos_to_run[i] = r_idx
    } else {
      let r_idx = runs.length()
      runs.push({ indices: [i], level: lvl, })
      pos_to_run[i] = r_idx
    }
  }

  if runs.length() == 0 {
    return
  }

  // Match each isolate initiator with its corresponding PDI (BD9).
  let iso_stack : Array[Int32] = []
  let matching_pdi : Map[Int32, Int32] = Map([])
  let matching_init : Map[Int32, Int32] = Map([])
  for pos in non_removed {
    let cls = orig_classes[pos]
    if is_isolate_initiator(cls) {
      iso_stack.push(pos)
    } else if cls == BidiClass::PDI && iso_stack.length() > 0 {
      match iso_stack.pop() {
        Some(open_pos) => {
          matching_pdi[open_pos] = pos
          matching_init[pos] = open_pos
        }
        None => ()
      }
    }
  }

  // Construct isolating run sequences (BD13) and compute sos/eos (X10).
  let visited : Array[Bool] = Array::make(runs.length(), false)
  for r in 0..<runs.length() {
    if visited[r] {
      continue
    }
    let first_pos = runs[r].indices[0]
    let starts_with_linked_pdi = if orig_classes[first_pos] == BidiClass::PDI {
      match matching_init.get(first_pos) {
        Some(open_pos) =>
          match pos_to_run.get(open_pos) {
            Some(open_run) => open_run != r
            None => false
          }
        None => false
      }
    } else {
      false
    }
    if starts_with_linked_pdi {
      continue
    }

    let seq_runs : Array[Int32] = []
    let mut cur_r = r
    while !visited[cur_r] {
      visited[cur_r] = true
      seq_runs.push(cur_r)
      let cur_indices = runs[cur_r].indices
      let last_pos = cur_indices[cur_indices.length() - 1]
      if is_isolate_initiator(orig_classes[last_pos]) {
        match matching_pdi.get(last_pos) {
          Some(pdi_pos) =>
            match pos_to_run.get(pdi_pos) {
              Some(next_r) if next_r != cur_r &&
                runs[next_r].indices[0] == pdi_pos => cur_r = next_r
              _ => break
            }
          None => break
        }
      } else {
        break
      }
    }

    let seq_indices : Array[Int32] = []
    for sr in seq_runs {
      for idx in runs[sr].indices {
        seq_indices.push(idx)
      }
    }
    let seq_level = runs[seq_runs[0]].level

    // sos: compare seq_level with immediately preceding level run (or base_level).
    let first_r = seq_runs[0]
    let prev_level = if first_r > 0 {
      runs[first_r - 1].level
    } else {
      base_level
    }
    let sos_lvl = if seq_level > prev_level { seq_level } else { prev_level }
    let sos = if sos_lvl % 2 == 1 { BidiClass::R } else { BidiClass::L }

    // eos: if sequence ends with an unmatched isolate initiator, compare with base_level;
    // otherwise compare with the immediately following level run (or base_level).
    let last_r = seq_runs[seq_runs.length() - 1]
    let last_run_indices = runs[last_r].indices
    let last_pos = last_run_indices[last_run_indices.length() - 1]
    let ends_with_unmatched_iso = is_isolate_initiator(orig_classes[last_pos]) &&
      matching_pdi.get(last_pos) is None
    let next_level = if ends_with_unmatched_iso || last_r + 1 >= runs.length() {
      base_level
    } else {
      runs[last_r + 1].level
    }
    let eos_lvl = if seq_level > next_level { seq_level } else { next_level }
    let eos = if eos_lvl % 2 == 1 { BidiClass::R } else { BidiClass::L }

    resolve_isolating_run_sequence(
      cps, orig_classes, types, levels, seq_indices, seq_level, sos, eos,
    )
  }
}

///|
/// Resolve a Unicode paragraph through UAX #9 (P2/P3, X1–X10, W1–W7, N0–N2, I1–I2).
/// Pass `base_dir=true` to force RTL or `base_dir=false` to force LTR; omit for P2/P3 auto-detection.
pub fn resolve_bidi_paragraph(
  cps : Array[Int32],
  base_dir? : Bool,
) -> BidiParagraph {
  let n = cps.length()
  let orig_classes : Array[BidiClass] = Array(capacity=n)
  let mut needs_bidi = false
  for i in 0..<n {
    let cls = bidi_class_of(cps[i])
    orig_classes.push(cls)
    if class_needs_bidi(cls) {
      needs_bidi = true
    }
  }

  let base_level : Int32 = match base_dir {
    Some(true) => 1
    Some(false) => 0
    None =>
      if !needs_bidi {
        0
      } else {
        determine_strong_level(orig_classes, 0, n)
      }
  }

  // Zero-overhead fast path for pure LTR paragraphs with no RTL/AN/explicit controls.
  if !needs_bidi && base_level == 0 {
    return {
      base_level: 0,
      base_rtl: false,
      levels: Array::make(n, 0),
      orig_classes,
    }
  }

  let types : Array[BidiClass] = Array(capacity=n)
  for i in 0..<n {
    types.push(orig_classes[i])
  }
  let levels : Array[Int32] = Array::make(n, base_level)
  let removed : Array[Bool] = Array::make(n, false)

  // X1–X8: Explicit levels and directions.
  let stack : Array[DirectionalStatus] = [
    {
      level: base_level,
      override_status: OverrideStatus::Neutral,
      isolate_status: false,
    },
  ]
  let mut overflow_isolate_count = 0
  let mut overflow_embedding_count = 0
  let mut valid_isolate_count = 0
  let mut seg_start = 0

  for i in 0..<n {
    let cls = orig_classes[i]
    let top = stack[stack.length() - 1]
    match cls {
      BidiClass::RLE => {
        removed[i] = true
        levels[i] = top.level
        let next_lvl = least_greater_odd(top.level)
        if next_lvl <= BIDI_MAX_DEPTH &&
          overflow_isolate_count == 0 &&
          overflow_embedding_count == 0 {
          stack.push({
            level: next_lvl,
            override_status: OverrideStatus::Neutral,
            isolate_status: false,
          })
        } else if overflow_isolate_count == 0 {
          overflow_embedding_count = overflow_embedding_count + 1
        }
      }
      BidiClass::LRE => {
        removed[i] = true
        levels[i] = top.level
        let next_lvl = least_greater_even(top.level)
        if next_lvl <= BIDI_MAX_DEPTH &&
          overflow_isolate_count == 0 &&
          overflow_embedding_count == 0 {
          stack.push({
            level: next_lvl,
            override_status: OverrideStatus::Neutral,
            isolate_status: false,
          })
        } else if overflow_isolate_count == 0 {
          overflow_embedding_count = overflow_embedding_count + 1
        }
      }
      BidiClass::RLO => {
        removed[i] = true
        levels[i] = top.level
        let next_lvl = least_greater_odd(top.level)
        if next_lvl <= BIDI_MAX_DEPTH &&
          overflow_isolate_count == 0 &&
          overflow_embedding_count == 0 {
          stack.push({
            level: next_lvl,
            override_status: OverrideStatus::RightToLeft,
            isolate_status: false,
          })
        } else if overflow_isolate_count == 0 {
          overflow_embedding_count = overflow_embedding_count + 1
        }
      }
      BidiClass::LRO => {
        removed[i] = true
        levels[i] = top.level
        let next_lvl = least_greater_even(top.level)
        if next_lvl <= BIDI_MAX_DEPTH &&
          overflow_isolate_count == 0 &&
          overflow_embedding_count == 0 {
          stack.push({
            level: next_lvl,
            override_status: OverrideStatus::LeftToRight,
            isolate_status: false,
          })
        } else if overflow_isolate_count == 0 {
          overflow_embedding_count = overflow_embedding_count + 1
        }
      }
      BidiClass::RLI | BidiClass::LRI | BidiClass::FSI => {
        levels[i] = top.level
        match top.override_status {
          OverrideStatus::LeftToRight => types[i] = BidiClass::L
          OverrideStatus::RightToLeft => types[i] = BidiClass::R
          OverrideStatus::Neutral => ()
        }
        let is_rtl_iso = match cls {
          BidiClass::RLI => true
          BidiClass::LRI => false
          _ => {
            // Find end of current paragraph segment (next B or n).
            let mut seg_end = n
            for j in (i + 1)..<n {
              if orig_classes[j] == BidiClass::B {
                seg_end = j
                break
              }
            }
            determine_fsi_rtl(orig_classes, i, seg_end)
          }
        }
        let next_lvl = if is_rtl_iso {
          least_greater_odd(top.level)
        } else {
          least_greater_even(top.level)
        }
        if next_lvl <= BIDI_MAX_DEPTH &&
          overflow_isolate_count == 0 &&
          overflow_embedding_count == 0 {
          valid_isolate_count = valid_isolate_count + 1
          stack.push({
            level: next_lvl,
            override_status: OverrideStatus::Neutral,
            isolate_status: true,
          })
        } else {
          overflow_isolate_count = overflow_isolate_count + 1
        }
      }
      BidiClass::PDI => {
        if overflow_isolate_count > 0 {
          overflow_isolate_count = overflow_isolate_count - 1
        } else if valid_isolate_count > 0 {
          overflow_embedding_count = 0
          while stack.length() > 1 && !stack[stack.length() - 1].isolate_status {
            ignore(stack.pop())
          }
          if stack.length() > 1 {
            ignore(stack.pop())
          }
          valid_isolate_count = valid_isolate_count - 1
        }
        let new_top = stack[stack.length() - 1]
        levels[i] = new_top.level
        match new_top.override_status {
          OverrideStatus::LeftToRight => types[i] = BidiClass::L
          OverrideStatus::RightToLeft => types[i] = BidiClass::R
          OverrideStatus::Neutral => ()
        }
      }
      BidiClass::PDF => {
        removed[i] = true
        levels[i] = top.level
        if overflow_isolate_count > 0 {
          ()
        } else if overflow_embedding_count > 0 {
          overflow_embedding_count = overflow_embedding_count - 1
        } else if !top.isolate_status && stack.length() >= 2 {
          ignore(stack.pop())
        }
      }
      BidiClass::BN => {
        removed[i] = true
        levels[i] = top.level
      }
      BidiClass::B => {
        // X8: terminate all explicit embeddings, overrides, and isolates at paragraph separator.
        resolve_segment_runs(
          cps, orig_classes, types, levels, removed, seg_start, i, base_level,
        )
        levels[i] = base_level
        while stack.length() > 1 {
          ignore(stack.pop())
        }
        overflow_isolate_count = 0
        overflow_embedding_count = 0
        valid_isolate_count = 0
        seg_start = i + 1
      }
      _ => {
        // X6: regular characters inherit stack top level and active override.
        levels[i] = top.level
        match top.override_status {
          OverrideStatus::LeftToRight => types[i] = BidiClass::L
          OverrideStatus::RightToLeft => types[i] = BidiClass::R
          OverrideStatus::Neutral => ()
        }
      }
    }
  }

  // Resolve the trailing (or sole) paragraph segment.
  resolve_segment_runs(
    cps, orig_classes, types, levels, removed, seg_start, n, base_level,
  )

  // UAX #9 §5.2: Assign retained X9-removed format characters the preceding resolved level
  // (or base_level at paragraph start / after B) so they never create spurious reversals.
  let mut prev_resolved = base_level
  for i in 0..<n {
    if orig_classes[i] == BidiClass::B {
      levels[i] = base_level
      prev_resolved = base_level
    } else if removed[i] || is_x9_removed(orig_classes[i]) {
      levels[i] = prev_resolved
    } else {
      prev_resolved = levels[i]
    }
  }

  { base_level, base_rtl: base_level % 2 == 1, levels, orig_classes, }
}

///|
/// UAX #9 rule L1: reset embedding levels of segment/paragraph separators and trailing
/// whitespace / isolate formatting sequences on a single wrapped line to `base_level`.
pub fn bidi_apply_l1(
  levels : Array[Int32],
  orig_classes : Array[BidiClass],
  base_level : Int32,
) -> Array[Int32] {
  let n = levels.length()
  let res : Array[Int32] = Array(capacity=n)
  for i in 0..<n {
    res.push(levels[i])
  }
  for i in 0..<n {
    if orig_classes[i] is (BidiClass::B | BidiClass::S) {
      res[i] = base_level
      let mut j = i - 1
      while j >= 0 && is_l1_resettable(orig_classes[j]) {
        res[j] = base_level
        j = j - 1
      }
    }
  }
  let mut j = n - 1
  while j >= 0 && is_l1_resettable(orig_classes[j]) {
    res[j] = base_level
    j = j - 1
  }
  res
}

///|
/// UAX #9 rule L2: reverse contiguous sequences from `max_level` down to `min_odd_level`,
/// returning the visual-order array of logical indices `[0..<levels.length()]`.
pub fn bidi_l2_reorder_indices(levels : Array[Int32]) -> Array[Int32] {
  let n = levels.length()
  let order : Array[Int32] = Array(capacity=n)
  let mut max_level = 0
  let mut min_odd_level = BIDI_MAX_DEPTH + 2
  for i in 0..<n {
    order.push(i)
    let lvl = levels[i]
    if lvl > max_level {
      max_level = lvl
    }
    if lvl % 2 == 1 && lvl < min_odd_level {
      min_odd_level = lvl
    }
  }
  if min_odd_level > max_level {
    return order
  }

  let mut lvl = max_level
  while lvl >= min_odd_level {
    let mut i = 0
    while i < n {
      if levels[order[i]] >= lvl {
        let start = i
        while i < n && levels[order[i]] >= lvl {
          i = i + 1
        }
        let mut lo = start
        let mut hi = i - 1
        while lo < hi {
          let tmp = order[lo]
          order[lo] = order[hi]
          order[hi] = tmp
          lo = lo + 1
          hi = hi - 1
        }
      } else {
        i = i + 1
      }
    }
    lvl = lvl - 1
  }
  order
}

///|
/// Apply UAX #9 rules L1 and L2 to a single line and return the visual-order logical index mapping.
pub fn bidi_reorder_line_indices(
  levels : Array[Int32],
  orig_classes : Array[BidiClass],
  base_level : Int32,
) -> Array[Int32] {
  let l1_levels = bidi_apply_l1(levels, orig_classes, base_level)
  bidi_l2_reorder_indices(l1_levels)
}
