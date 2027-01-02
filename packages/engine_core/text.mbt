///|
/// A single shaped Unicode grapheme cluster with advance metrics and BiDi/break metadata.
#derive(Eq, Debug)
pub(all) struct ShapedCluster {
  text : String
  char_start : Int32
  char_end : Int32
  advance : Float
  is_whitespace : Bool
  is_cjk : Bool
  is_emoji : Bool
  is_rtl : Bool
  bidi_level : Int32
  mandatory_break : Bool
  allow_break_after : Bool
}

///|
/// Tier-1 cached shaping result independent of container width (reused across resizes).
#derive(Eq, Debug)
pub(all) struct ShapedParagraph {
  clusters : Array[ShapedCluster]
  line_height : Float
  base_rtl : Bool
  has_bidi : Bool
  natural_width : Float
  natural_height : Float
  total_chars : Int32
}

///|
/// A single visually ordered wrapped text line produced by Tier-2 line breaking.
#derive(Eq, Debug)
pub(all) struct TextLine {
  clusters : Array[ShapedCluster]
  logical_start : Int32
  logical_end : Int32
  x_offset : Float
  y_offset : Float
  width : Float
  height : Float
}

///|
/// Tier-2 cached line-broken paragraph ready for layout, hit-testing, caret placement, and painting.
#derive(Eq, Debug)
pub(all) struct LaidOutText {
  lines : Array[TextLine]
  total_width : Float
  total_height : Float
  line_height : Float
  base_rtl : Bool
}

///|
/// Active Input Method Editor (IME) composition state anchored to the focused node.
#derive(Eq, Debug)
pub(all) struct ImeComposition {
  node_id : @ui_protocol.NodeId
  preedit : String
  cursor_start : Int32
  cursor_end : Int32
  candidate_rect : Rect
}

///|
/// Diagnostic counters proving separation between Tier-1 Shaping Cache and Tier-2 Line-Break Cache.
#derive(Eq, Debug)
pub(all) struct TextCacheStats {
  shaping_hits : Int32
  shaping_misses : Int32
  linebreak_hits : Int32
  linebreak_misses : Int32
  shaping_entries : Int32
  linebreak_entries : Int32
}

///|
/// Anti-aliased 8-bit grayscale coverage bitmap (or straight RGBA8 color bitmap for color Emoji)
/// for a single rasterized grapheme cluster.
#derive(Eq, Debug)
pub(all) struct RasterizedGlyph {
  width : Int32
  height : Int32
  bearing_x : Int32
  bearing_y : Int32
  advance : Float
  alpha : Bytes
}

///|
/// Return `true` when this glyph carries a full-color straight RGBA8 bitmap (`4 * width * height` bytes,
/// e.g. color Emoji routed to the GPU `u_rgba_atlas` Primitive Kind `4`).
pub fn RasterizedGlyph::is_color(self : RasterizedGlyph) -> Bool {
  self.width > 0 &&
  self.height > 0 &&
  self.alpha.length() >= self.width * self.height * 4
}

///|
/// Cached 1-character printable ASCII strings (`0x20..0x7E`) for zero-allocation ASCII shaping.
let ascii_char_strings : FixedArray[String] = FixedArray::makei(95, fn(i) {
  (0x20 + i).unsafe_to_char().to_string()
})

///|
/// Per-`(font_size_bits, weight)` flat 95-entry printable ASCII advance cache (`< 0.0` = unmeasured).
let ascii_advance_tables : Map[UInt64, FixedArray[Float]] = Map([])

///|
fn ascii_table_key(
  effective_size : Float,
  weight : @ui_protocol.FontWeight,
  monospace : Bool,
) -> UInt64 {
  let sb = effective_size.reinterpret_as_uint().to_uint64()
  let wb = weight.to_u16().to_uint().to_uint64()
  let mb : UInt64 = if monospace { 1UL } else { 0UL }
  (sb << 17) | (wb << 1) | mb
}

///|
fn is_pure_printable_ascii(content : String) -> Bool {
  let len = content.length()
  for i in 0..<len {
    let cu = content[i].to_int()
    if cu < 0x20 || cu > 0x7E {
      return false
    }
  }
  true
}

///|
fn lookup_ascii_advance(
  table : FixedArray[Float],
  idx : Int32,
  effective_size : Float,
  weight : @ui_protocol.FontWeight,
  monospace : Bool,
  char_w : Float,
) -> Float {
  let cached = table[idx]
  if cached >= (0.0 : Float) {
    return cached
  }
  let ch_str = ascii_char_strings[idx]
  let adv = match native_cluster_measurer.val {
    Some(measurer) => measurer(ch_str, effective_size, weight, monospace)
    None => {
      let s = native_glyph_scale.val
      match
        lookup_or_rasterize_glyph(
          ch_str,
          effective_size * s,
          weight,
          monospace~,
        ) {
        Some(glyph) => glyph.advance / s
        None => char_w
      }
    }
  }
  table[idx] = adv
  adv
}

///|
fn get_or_create_ascii_table(
  effective_size : Float,
  weight : @ui_protocol.FontWeight,
  monospace : Bool,
) -> FixedArray[Float] {
  let k = ascii_table_key(effective_size, weight, monospace)
  match ascii_advance_tables.get(k) {
    Some(t) => t
    None => {
      if ascii_advance_tables.length() >= 64 {
        ascii_advance_tables.clear()
      }
      let t = FixedArray::make(95, (-1.0 : Float))
      ascii_advance_tables[k] = t
      t
    }
  }
}

///|
/// Zero-allocation width measurement fast path for pure printable ASCII strings (`0x20..0x7E`).
/// Returns `None` if `content` contains non-ASCII, newlines, tabs, or complex scripts.
pub fn measure_ascii_width_fast(
  content : String,
  font_size : Float,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  monospace~ : Bool = false,
) -> Float? {
  if !is_pure_printable_ascii(content) {
    return None
  }
  let effective_size = if font_size < (6.0 : Float) {
    (6.0 : Float)
  } else {
    font_size
  }
  let char_w = effective_size * (0.6 : Float)
  let table = get_or_create_ascii_table(effective_size, weight, monospace)
  let mut total : Float = 0.0
  let len = content.length()
  for i in 0..<len {
    let idx = content[i].to_int() - 0x20
    total = total +
      lookup_ascii_advance(
        table, idx, effective_size, weight, monospace, char_w,
      )
  }
  Some(total)
}

///|
/// Optional platform-native text cluster advance measurer (Core Text / DirectWrite / Pango+HarfBuzz).
/// When `None`, the deterministic cross-platform Unicode metrics are used (Headless & Wasm/JS).
let native_cluster_measurer : Ref[
  ((String, Float, @ui_protocol.FontWeight, Bool) -> Float)?,
] = Ref(None)

///|
/// Optional platform-native anti-aliased glyph rasterizer (Win32/DirectWrite, Core Text, FreeType).
let native_glyph_rasterizer : Ref[
  ((String, Float, @ui_protocol.FontWeight, Bool) -> RasterizedGlyph?)?,
] = Ref(None)

///|
/// Two-generation LRU glyph coverage cache keyed by `(font_size_bits, weight, cluster_text)`.
/// When `hot` reaches `MAX_GLYPH_CACHE_ENTRIES / 2`, `cold` is dropped and `hot` demotes to `cold`
/// in O(1), preventing full-cache clear frame spikes during large CJK scrolling.
let glyph_cache_hot : Ref[Map[ShapingKey, RasterizedGlyph]] = Ref(Map([]))

///|
let glyph_cache_cold : Ref[Map[ShapingKey, RasterizedGlyph]] = Ref(Map([]))

///|
let glyph_cache_rotation_count : Ref[Int32] = Ref(0)

///|
let glyph_rasterize_total : Ref[Int32] = Ref(0)

///|
/// Active display scale factor used when rasterizing native HiDPI glyphs (`1.0` in Headless).
let native_glyph_scale : Ref[Float] = Ref(1.0)

///|
const MAX_GLYPH_CACHE_ENTRIES : Int32 = 4096

///|
const GLYPH_CACHE_GEN_LIMIT : Int32 = MAX_GLYPH_CACHE_ENTRIES / 2

///|
fn rotate_glyph_cache_if_full() -> Unit {
  if glyph_cache_hot.val.length() >= GLYPH_CACHE_GEN_LIMIT {
    let old_cold = glyph_cache_cold.val
    old_cold.clear()
    glyph_cache_cold.val = glyph_cache_hot.val
    glyph_cache_hot.val = old_cold
    glyph_cache_rotation_count.val = glyph_cache_rotation_count.val + 1
  }
}

///|
/// Set the physical display scale factor used by native glyph rasterization and measurement.
pub fn set_native_glyph_scale(scale : Float) -> Unit {
  let clamped = if scale < (0.5 : Float) {
    (0.5 : Float)
  } else if scale > (4.0 : Float) {
    (4.0 : Float)
  } else {
    scale
  }
  if clamped != native_glyph_scale.val {
    native_glyph_scale.val = clamped
    ascii_advance_tables.clear()
  }
}

///|
/// Register or clear an optional platform-native glyph advance measurer.
pub fn set_native_cluster_measurer(
  measurer : ((String, Float, @ui_protocol.FontWeight) -> Float)?,
) -> Unit {
  native_cluster_measurer.val = match measurer {
    Some(f) => Some(fn(c, sz, w, _mono) { f(c, sz, w) })
    None => None
  }
  ascii_advance_tables.clear()
}

///|
/// Register or clear a font-family-aware (`monospace`) platform-native glyph advance measurer.
pub fn set_native_cluster_measurer_ex(
  measurer : ((String, Float, @ui_protocol.FontWeight, Bool) -> Float)?,
) -> Unit {
  native_cluster_measurer.val = measurer
  ascii_advance_tables.clear()
}

///|
/// Monotonic epoch incremented whenever the native glyph rasterizer changes,
/// allowing GPU glyph atlases to invalidate cached glyphs cleanly.
let native_glyph_epoch : Ref[Int32] = Ref(0)

///|
/// Return the current native glyph rasterizer epoch.
pub fn native_glyph_rasterizer_epoch() -> Int32 {
  native_glyph_epoch.val
}

///|
/// Register or clear an optional platform-native anti-aliased glyph rasterizer.
/// Automatically clears the glyph cache whenever the backend changes.
pub fn set_native_glyph_rasterizer(
  rasterizer : ((String, Float, @ui_protocol.FontWeight) -> RasterizedGlyph?)?,
) -> Unit {
  native_glyph_rasterizer.val = match rasterizer {
    Some(f) => Some(fn(c, sz, w, _mono) { f(c, sz, w) })
    None => None
  }
  glyph_cache_hot.val.clear()
  glyph_cache_cold.val.clear()
  ascii_advance_tables.clear()
  native_glyph_epoch.val = native_glyph_epoch.val + 1
}

///|
/// Register or clear a font-family-aware (`monospace`) platform-native anti-aliased glyph rasterizer.
/// Automatically clears the glyph cache whenever the backend changes.
pub fn set_native_glyph_rasterizer_ex(
  rasterizer : ((String, Float, @ui_protocol.FontWeight, Bool) -> RasterizedGlyph?)?,
) -> Unit {
  native_glyph_rasterizer.val = rasterizer
  glyph_cache_hot.val.clear()
  glyph_cache_cold.val.clear()
  ascii_advance_tables.clear()
  native_glyph_epoch.val = native_glyph_epoch.val + 1
}

///|
/// Clear all cached rasterized glyph bitmaps.
pub fn clear_glyph_cache() -> Unit {
  glyph_cache_hot.val.clear()
  glyph_cache_cold.val.clear()
  ascii_advance_tables.clear()
}

///|
/// Current number of cached rasterized glyphs across hot and cold generations.
pub fn glyph_cache_size() -> Int32 {
  glyph_cache_hot.val.length() + glyph_cache_cold.val.length()
}

///|
/// Number of two-generation LRU rotations performed since startup (0 full-cache wipe spikes).
pub fn glyph_cache_rotations() -> Int32 {
  glyph_cache_rotation_count.val
}

///|
/// Cumulative count of newly rasterized glyph cache misses since startup.
pub fn glyph_rasterize_count() -> Int32 {
  glyph_rasterize_total.val
}

///|
/// Look up or rasterize a grapheme cluster via the active native glyph rasterizer (two-gen LRU).
pub fn lookup_or_rasterize_glyph(
  cluster : String,
  font_size : Float,
  weight : @ui_protocol.FontWeight,
  monospace~ : Bool = false,
) -> RasterizedGlyph? {
  match native_glyph_rasterizer.val {
    None => None
    Some(rasterizer) => {
      let eff = if font_size < (6.0 : Float) {
        (6.0 : Float)
      } else {
        font_size
      }
      let key = make_shaping_key(cluster, eff, weight, monospace)
      if glyph_cache_hot.val.get(key) is Some(cached) {
        return Some(cached)
      }
      if glyph_cache_cold.val.get(key) is Some(cached) {
        glyph_cache_cold.val.remove(key)
        rotate_glyph_cache_if_full()
        glyph_cache_hot.val[key] = cached
        return Some(cached)
      }
      match rasterizer(cluster, eff, weight, monospace) {
        Some(glyph) => {
          glyph_rasterize_total.val = glyph_rasterize_total.val + 1
          rotate_glyph_cache_if_full()
          glyph_cache_hot.val[key] = glyph
          Some(glyph)
        }
        None => None
      }
    }
  }
}

///|
fn is_combining_mark(cp : Int32) -> Bool {
  (cp >= 0x0300 && cp <= 0x036F) ||
  (cp >= 0x1AB0 && cp <= 0x1AFF) ||
  (cp >= 0x1DC0 && cp <= 0x1DFF) ||
  (cp >= 0x20D0 && cp <= 0x20FF) ||
  (cp >= 0xFE20 && cp <= 0xFE2F) ||
  (cp >= 0x0591 && cp <= 0x05BD) ||
  (cp >= 0x064B && cp <= 0x065F) ||
  cp == 0xFE0E ||
  cp == 0xFE0F
}

///|
fn is_emoji_modifier(cp : Int32) -> Bool {
  cp >= 0x1F3FB && cp <= 0x1F3FF
}

///|
fn is_regional_indicator(cp : Int32) -> Bool {
  cp >= 0x1F1E6 && cp <= 0x1F1FF
}

///|
fn is_emoji_base(cp : Int32) -> Bool {
  (cp >= 0x1F300 && cp <= 0x1FAFF) ||
  (cp >= 0x2600 && cp <= 0x27BF) ||
  (cp >= 0x2300 && cp <= 0x23FF) ||
  is_regional_indicator(cp)
}

///|
fn is_cjk_wide(cp : Int32) -> Bool {
  (cp >= 0x1100 && cp <= 0x115F) ||
  (cp >= 0x2E80 && cp <= 0x303E) ||
  (cp >= 0x3041 && cp <= 0x33FF) ||
  (cp >= 0x3400 && cp <= 0x4DBF) ||
  (cp >= 0x4E00 && cp <= 0x9FFF) ||
  (cp >= 0xA000 && cp <= 0xA4CF) ||
  (cp >= 0xAC00 && cp <= 0xD7A3) ||
  (cp >= 0xF900 && cp <= 0xFAFF) ||
  (cp >= 0xFE30 && cp <= 0xFE6F) ||
  (cp >= 0xFF01 && cp <= 0xFF60) ||
  (cp >= 0xFFE0 && cp <= 0xFFE6) ||
  (cp >= 0x20000 && cp <= 0x2FFFD)
}

///|
/// Shape a UTF-16 MoonBit string into Unicode grapheme clusters with BiDi & advance metrics.
pub fn shape_text(
  content : String,
  font_size : Float,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  monospace~ : Bool = false,
) -> ShapedParagraph {
  let effective_size = if font_size < (6.0 : Float) {
    (6.0 : Float)
  } else {
    font_size
  }
  let char_w = effective_size * (0.6 : Float)
  let wide_w = effective_size * (1.0 : Float)
  let line_h = effective_size * (1.25 : Float)

  // Fast path: pure printable ASCII (0x20..0x7E) skips Char array, BiDi scan, and StringBuilder allocs.
  if is_pure_printable_ascii(content) {
    let len = content.length()
    let table = get_or_create_ascii_table(effective_size, weight, monospace)
    let clusters : Array[ShapedCluster] = Array(capacity=len)
    let mut total_w : Float = 0.0
    for i in 0..<len {
      let cu = content[i].to_int()
      let idx = cu - 0x20
      let adv = lookup_ascii_advance(
        table, idx, effective_size, weight, monospace, char_w,
      )
      let is_ws = cu == 0x20
      clusters.push({
        text: ascii_char_strings[idx],
        char_start: i,
        char_end: i + 1,
        advance: adv,
        is_whitespace: is_ws,
        is_cjk: false,
        is_emoji: false,
        is_rtl: false,
        bidi_level: 0,
        mandatory_break: false,
        allow_break_after: is_ws || cu == 0x2D,
      })
      total_w = total_w + adv
    }
    return {
      clusters,
      line_height: line_h,
      base_rtl: false,
      has_bidi: false,
      natural_width: total_w,
      natural_height: line_h,
      total_chars: len,
    }
  }

  let chars : Array[Char] = []
  let cps : Array[Int32] = []
  let mut needs_bidi = false
  for ch in content {
    let cp = ch.to_int()
    chars.push(ch)
    cps.push(cp)
    if !needs_bidi && class_needs_bidi(bidi_class_of(cp)) {
      needs_bidi = true
    }
  }
  let n = chars.length()

  // Resolve full UAX #9 BiDi paragraph levels once (zero-overhead fast path for pure LTR).
  let mut base_rtl = false
  let mut base_level = 0
  let mut has_bidi = false
  let bidi_levels : Array[Int32]? = if needs_bidi {
    let resolved = resolve_bidi_paragraph(cps)
    base_rtl = resolved.base_rtl
    base_level = resolved.base_level
    let mut saw_even = false
    let mut saw_odd = false
    let mut max_lvl = 0
    for lvl in resolved.levels {
      if lvl > max_lvl {
        max_lvl = lvl
      }
      if lvl % 2 == 1 {
        saw_odd = true
      } else {
        saw_even = true
      }
    }
    has_bidi = (saw_even && saw_odd) || (!base_rtl && max_lvl > 0)
    Some(resolved.levels)
  } else {
    None
  }

  let clusters : Array[ShapedCluster] = []
  let mut i = 0
  let mut cur_line_w : Float = 0.0
  let mut max_line_w : Float = 0.0
  let mut line_count = 1

  while i < n {
    let start = i
    let first_ch = chars[i]
    let cp = first_ch.to_int()

    if first_ch == '\n' {
      clusters.push({
        text: "\n",
        char_start: start,
        char_end: start + 1,
        advance: 0.0,
        is_whitespace: true,
        is_cjk: false,
        is_emoji: false,
        is_rtl: base_rtl,
        bidi_level: base_level,
        mandatory_break: true,
        allow_break_after: true,
      })
      if cur_line_w > max_line_w {
        max_line_w = cur_line_w
      }
      cur_line_w = 0.0
      line_count = line_count + 1
      i = i + 1
      continue
    }

    let sb = StringBuilder()
    sb.write_char(first_ch)
    i = i + 1

    let mut cluster_emoji = is_emoji_base(cp)
    // Pair regional indicator flags (two consecutive regional indicators).
    if is_regional_indicator(cp) &&
      i < n &&
      is_regional_indicator(chars[i].to_int()) {
      sb.write_char(chars[i])
      i = i + 1
      cluster_emoji = true
    }
    // Extend grapheme cluster across combining marks, variation selectors, skin tones, and ZWJ sequences.
    while i < n {
      let next_cp = chars[i].to_int()
      if is_combining_mark(next_cp) || is_emoji_modifier(next_cp) {
        if next_cp == 0xFE0F || is_emoji_modifier(next_cp) {
          cluster_emoji = true
        }
        sb.write_char(chars[i])
        i = i + 1
      } else if next_cp == 0x200D && i + 1 < n {
        // Zero-Width Joiner connects emoji sequences into a single grapheme cluster.
        cluster_emoji = true
        sb.write_char(chars[i])
        sb.write_char(chars[i + 1])
        i = i + 2
      } else {
        break
      }
    }

    let cluster_text = sb.to_string()
    let is_ws = first_ch == ' ' || first_ch == '\t' || first_ch == '\r'
    let is_cjk = is_cjk_wide(cp)
    let bidi_level = match bidi_levels {
      Some(lvls) => lvls[start]
      None => 0
    }
    let is_rtl = bidi_level % 2 == 1
    let advance = if first_ch == '\r' || is_bidi_control(cp) {
      (0.0 : Float)
    } else if first_ch == '\t' {
      char_w * (4.0 : Float)
    } else {
      match native_cluster_measurer.val {
        Some(measurer) =>
          measurer(cluster_text, effective_size, weight, monospace)
        None => {
          let s = native_glyph_scale.val
          match
            lookup_or_rasterize_glyph(
              cluster_text,
              effective_size * s,
              weight,
              monospace~,
            ) {
            Some(glyph) => glyph.advance / s
            None =>
              if is_cjk || cluster_emoji {
                wide_w
              } else if is_combining_mark(cp) {
                (0.0 : Float)
              } else {
                char_w
              }
          }
        }
      }
    }
    let allow_break = is_ws || is_cjk || cluster_emoji || first_ch == '-'
    clusters.push({
      text: cluster_text,
      char_start: start,
      char_end: i,
      advance,
      is_whitespace: is_ws,
      is_cjk,
      is_emoji: cluster_emoji,
      is_rtl,
      bidi_level,
      mandatory_break: false,
      allow_break_after: allow_break,
    })
    cur_line_w = cur_line_w + advance
  }

  if cur_line_w > max_line_w {
    max_line_w = cur_line_w
  }
  {
    clusters,
    line_height: line_h,
    base_rtl,
    has_bidi,
    natural_width: max_line_w,
    natural_height: Float::from_int(line_count) * line_h,
    total_chars: n,
  }
}

///|
/// Reorder a logical line of clusters into visual display order using UAX #9 rules L1, L2, and L4.
fn reorder_bidi_line(
  logical : Array[ShapedCluster],
  base_rtl : Bool,
) -> Array[ShapedCluster] {
  let n = logical.length()
  if n == 0 {
    return logical
  }
  let base_level = if base_rtl { 1 } else { 0 }
  let levels : Array[Int32] = Array(capacity=n)
  let orig_classes : Array[BidiClass] = Array(capacity=n)
  for c in logical {
    levels.push(c.bidi_level)
    let mut first_cp = 0
    for ch in c.text {
      first_cp = ch.to_int()
      break
    }
    orig_classes.push(bidi_class_of(first_cp))
  }

  // L1: Reset trailing whitespace / isolate / separator levels to paragraph embedding level.
  let line_levels = bidi_apply_l1(levels, orig_classes, base_level)
  // L2: Canonical multi-level reversal from max_level down to min_odd_level.
  let order = bidi_l2_reorder_indices(line_levels)

  // L4: Emit clusters in visual order, mirroring paired glyphs in odd-level (RTL) runs.
  let visual : Array[ShapedCluster] = Array(capacity=n)
  for idx in order {
    let c = logical[idx]
    let lvl = line_levels[idx]
    let rtl = lvl % 2 == 1
    let mut count = 0
    let mut first_ch = '\u{0}'
    for ch in c.text {
      if count == 0 {
        first_ch = ch
      }
      count = count + 1
      if count > 1 {
        break
      }
    }
    if rtl && count == 1 {
      let mirrored = bidi_mirror_char(first_ch)
      if mirrored != first_ch {
        visual.push({
          ..c,
          text: mirrored.to_string(),
          bidi_level: lvl,
          is_rtl: true,
        })
        continue
      }
    }
    if lvl != c.bidi_level || rtl != c.is_rtl {
      visual.push({ ..c, bidi_level: lvl, is_rtl: rtl, })
    } else {
      visual.push(c)
    }
  }
  visual
}

///|
/// Perform Tier-2 line breaking and alignment over an already-shaped `ShapedParagraph`.
/// Zero re-shaping occurs when `max_width` changes during window resize.
pub fn break_shaped_lines(
  shaped : ShapedParagraph,
  max_width : Float?,
  align : @ui_protocol.TextAlign,
) -> LaidOutText {
  let raw_lines : Array[(Array[ShapedCluster], Int32, Int32, Float)] = []
  let clusters = shaped.clusters
  let n = clusters.length()

  if n == 0 {
    raw_lines.push(([], 0, 0, (0.0 : Float)))
  } else {
    let mut cur : Array[ShapedCluster] = []
    let mut cur_w : Float = 0.0
    let mut line_start : Int32 = 0
    let mut last_break_idx : Int32 = -1
    let mut i = 0

    while i < n {
      let c = clusters[i]
      if c.mandatory_break {
        raw_lines.push((cur, line_start, c.char_start, cur_w))
        cur = []
        cur_w = 0.0
        line_start = c.char_end
        last_break_idx = -1
        i = i + 1
        continue
      }

      let exceeds = match max_width {
        Some(limit) =>
          limit > (0.0 : Float) &&
          cur.length() > 0 &&
          !c.is_whitespace &&
          cur_w + c.advance > limit + (0.01 : Float)
        None => false
      }

      if exceeds {
        if last_break_idx >= 0 {
          // Wrap cleanly after the last break opportunity inside `cur`.
          let split_pos = last_break_idx + 1
          let head : Array[ShapedCluster] = []
          let tail : Array[ShapedCluster] = []
          let mut head_w : Float = 0.0
          let mut tail_w : Float = 0.0
          for k in 0..<cur.length() {
            if k < split_pos {
              head.push(cur[k])
              head_w = head_w + cur[k].advance
            } else {
              tail.push(cur[k])
              tail_w = tail_w + cur[k].advance
            }
          }
          // Trim trailing whitespace advance from wrapped head line.
          let mut trimmed_w = head_w
          let mut end_idx = head.length() - 1
          while end_idx >= 0 && head[end_idx].is_whitespace {
            trimmed_w = trimmed_w - head[end_idx].advance
            end_idx = end_idx - 1
          }
          let head_end = if head.length() > 0 {
            head[head.length() - 1].char_end
          } else {
            line_start
          }
          raw_lines.push((head, line_start, head_end, trimmed_w))
          cur = tail
          cur_w = tail_w
          line_start = if tail.length() > 0 {
            tail[0].char_start
          } else {
            c.char_start
          }
          last_break_idx = -1
          for k in 0..<cur.length() {
            if cur[k].allow_break_after {
              last_break_idx = k
            }
          }
          // Now append current cluster `c` (unless leading space after wrap).
          if !(cur.length() == 0 && c.is_whitespace) {
            cur.push(c)
            cur_w = cur_w + c.advance
            if c.allow_break_after {
              last_break_idx = cur.length() - 1
            }
          }
        } else {
          // Emergency mid-word wrap when a single word exceeds `max_width`.
          let head_end = cur[cur.length() - 1].char_end
          raw_lines.push((cur, line_start, head_end, cur_w))
          cur = []
          cur_w = 0.0
          line_start = c.char_start
          last_break_idx = -1
          if !c.is_whitespace {
            cur.push(c)
            cur_w = c.advance
            if c.allow_break_after {
              last_break_idx = 0
            }
          }
        }
      } else {
        if cur.length() == 0 {
          line_start = c.char_start
        }
        cur.push(c)
        cur_w = cur_w + c.advance
        if c.allow_break_after {
          last_break_idx = cur.length() - 1
        }
      }
      i = i + 1
    }

    // Push trailing line (even if empty after trailing `\n`).
    let final_end = if cur.length() > 0 {
      cur[cur.length() - 1].char_end
    } else {
      shaped.total_chars
    }
    raw_lines.push((cur, line_start, final_end, cur_w))
  }

  let mut max_line_w : Float = 0.0
  for rl in raw_lines {
    if rl.3 > max_line_w {
      max_line_w = rl.3
    }
  }
  let align_box_w = match max_width {
    Some(limit) if limit > max_line_w => limit
    _ => max_line_w
  }

  let lines : Array[TextLine] = []
  let line_h = shaped.line_height
  for idx in 0..<raw_lines.length() {
    let (logical_clusters, l_start, l_end, lw) = raw_lines[idx]
    let visual = if shaped.has_bidi || shaped.base_rtl {
      reorder_bidi_line(logical_clusters, shaped.base_rtl)
    } else {
      logical_clusters
    }
    let x_offset = match align {
      @ui_protocol.TextAlign::Left =>
        if shaped.base_rtl {
          max_f32((0.0 : Float), align_box_w - lw)
        } else {
          (0.0 : Float)
        }
      @ui_protocol.TextAlign::Center =>
        max_f32((0.0 : Float), (align_box_w - lw) * (0.5 : Float))
      @ui_protocol.TextAlign::Right => max_f32((0.0 : Float), align_box_w - lw)
    }
    lines.push({
      clusters: visual,
      logical_start: l_start,
      logical_end: l_end,
      x_offset,
      y_offset: Float::from_int(idx) * line_h,
      width: lw,
      height: line_h,
    })
  }
  {
    lines,
    total_width: max_line_w,
    total_height: Float::from_int(lines.length()) * line_h,
    line_height: line_h,
    base_rtl: shaped.base_rtl,
  }
}

///|
/// Compute the local caret rectangle `(x, y, 2.0, line_height)` at logical `char_index`
/// (used for cursor rendering and OS IME candidate window anchoring).
pub fn LaidOutText::caret_rect(self : LaidOutText, char_index : Int32) -> Rect {
  if self.lines.length() == 0 {
    return { x: 0.0, y: 0.0, width: 2.0, height: self.line_height, }
  }
  let target = if char_index < 0 { 0 } else { char_index }
  for line in self.lines {
    if target >= line.logical_start && target <= line.logical_end {
      let mut x = line.x_offset
      // Pass 1: find the visual cluster covering `target` (`char_start <= target < char_end`).
      let mut trailing_match : Float? = None
      for c in line.clusters {
        if target == c.char_start {
          let cx = if c.is_rtl { x + c.advance } else { x }
          return { x: cx, y: line.y_offset, width: 2.0, height: line.height, }
        }
        if target > c.char_start && target < c.char_end {
          let cx = if c.is_rtl { x } else { x + c.advance }
          return { x: cx, y: line.y_offset, width: 2.0, height: line.height, }
        }
        if target == c.char_end {
          trailing_match = Some(if c.is_rtl { x } else { x + c.advance })
        }
        x = x + c.advance
      }
      match trailing_match {
        Some(cx) =>
          return { x: cx, y: line.y_offset, width: 2.0, height: line.height, }
        None => {
          let fallback_x = if self.base_rtl {
            if target <= line.logical_start {
              line.x_offset + line.width
            } else {
              line.x_offset
            }
          } else if target <= line.logical_start {
            line.x_offset
          } else {
            line.x_offset + line.width
          }
          return {
            x: fallback_x,
            y: line.y_offset,
            width: 2.0,
            height: line.height,
          }
        }
      }
    }
  }
  let last = self.lines[self.lines.length() - 1]
  {
    x: if self.base_rtl {
      last.x_offset
    } else {
      last.x_offset + last.width
    },
    y: last.y_offset,
    width: 2.0,
    height: last.height,
  }
}

///|
/// Hit-test a local point `(lx, ly)` against laid-out lines and return the nearest logical char index.
pub fn LaidOutText::hit_test_index(
  self : LaidOutText,
  lx : Float,
  ly : Float,
) -> Int32 {
  if self.lines.length() == 0 {
    return 0
  }
  let line_idx = if self.line_height <= (0.0 : Float) {
    0
  } else {
    clamp_i32((ly / self.line_height).to_int(), 0, self.lines.length() - 1)
  }
  let line = self.lines[line_idx]
  if line.clusters.length() == 0 {
    return line.logical_start
  }
  if lx < line.x_offset {
    let first = line.clusters[0]
    return if first.is_rtl { first.char_end } else { first.char_start }
  }
  let mut x = line.x_offset
  for c in line.clusters {
    let next_x = x + c.advance
    if lx < next_x {
      let mid = x + c.advance * (0.5 : Float)
      if c.is_rtl {
        return if lx < mid { c.char_end } else { c.char_start }
      } else {
        return if lx < mid { c.char_start } else { c.char_end }
      }
    }
    x = next_x
  }
  let last = line.clusters[line.clusters.length() - 1]
  if last.is_rtl {
    last.char_start
  } else {
    last.char_end
  }
}

///|
#derive(Eq, Hash)
priv struct ShapingKey {
  content : String
  fs_bits : UInt32
  weight_mono : UInt16
}

///|
#derive(Eq, Hash)
priv struct LineBreakKey {
  content : String
  fs_bits : UInt32
  weight_mono_align : UInt32
  width_q : Int32
}

///|
#derive(Eq, Hash)
priv struct EllipsisKey {
  content : String
  fs_bits : UInt32
  weight_mono : UInt16
  width_q : Int32
}

///|
fn make_shaping_key_string(
  content : String,
  font_size : Float,
  weight : @ui_protocol.FontWeight,
  monospace : Bool,
) -> String {
  let fs_bits = font_size.reinterpret_as_uint()
  let w_u16 = weight.to_u16().to_int()
  let m_i = if monospace { 1 } else { 0 }
  "\{fs_bits}:\{w_u16}:\{m_i}:\{content}"
}

///|
/// Two-tier text layout cache separating width-independent Shaping (Tier 1)
/// from width-dependent Line Breaking (Tier 2) and single-line Ellipsis truncation.
pub struct TextLayoutCache {
  priv shaping : Map[ShapingKey, ShapedParagraph]
  priv linebreaks : Map[LineBreakKey, LaidOutText]
  priv ellipsis : Map[EllipsisKey, String]
  max_entries : Int32
  mut shaping_hits : Int32
  mut shaping_misses : Int32
  mut linebreak_hits : Int32
  mut linebreak_misses : Int32
}

///|
/// Construct a fresh two-tier text layout cache.
pub fn TextLayoutCache::new(max_entries~ : Int32 = 4096) -> TextLayoutCache {
  {
    shaping: Map([]),
    linebreaks: Map([]),
    ellipsis: Map([]),
    max_entries,
    shaping_hits: 0,
    shaping_misses: 0,
    linebreak_hits: 0,
    linebreak_misses: 0,
  }
}

///|
fn make_shaping_key(
  content : String,
  font_size : Float,
  weight : @ui_protocol.FontWeight,
  monospace : Bool,
) -> ShapingKey {
  let fs_bits = font_size.reinterpret_as_uint()
  let w_u16 = weight.to_u16().to_int()
  let m_bit = if monospace { 0x8000 } else { 0 }
  { content, fs_bits, weight_mono: (w_u16 | m_bit).to_uint16(), }
}

///|
fn make_linebreak_key(
  content : String,
  font_size : Float,
  weight : @ui_protocol.FontWeight,
  monospace : Bool,
  max_width : Float?,
  align : @ui_protocol.TextAlign,
) -> LineBreakKey {
  let fs_bits = font_size.reinterpret_as_uint()
  let w_u16 = weight.to_u16().to_int()
  let m_bit = if monospace { 0x8000 } else { 0 }
  let a_b = align.to_byte().to_int()
  let weight_mono_align = ((a_b << 16) | w_u16 | m_bit).reinterpret_as_uint()
  let width_q = match max_width {
    Some(w) => (w * (4.0 : Float)).to_int()
    None => -1
  }
  { content, fs_bits, weight_mono_align, width_q, }
}

///|
/// Look up or compute the Tier-1 `ShapedParagraph`.
pub fn TextLayoutCache::get_or_shape(
  self : TextLayoutCache,
  content : String,
  style : @ui_protocol.TextStyle,
) -> ShapedParagraph {
  let key = make_shaping_key(
    content,
    style.font_size,
    style.weight,
    style.monospace,
  )
  match self.shaping.get(key) {
    Some(cached) => {
      self.shaping_hits = self.shaping_hits + 1
      cached
    }
    None => {
      if self.shaping.length() >= self.max_entries {
        self.shaping.clear()
      }
      self.shaping_misses = self.shaping_misses + 1
      let shaped = shape_text(
        content,
        style.font_size,
        weight=style.weight,
        monospace=style.monospace,
      )
      self.shaping[key] = shaped
      shaped
    }
  }
}

///|
/// Look up or compute Tier-2 `LaidOutText` (reusing Tier-1 Shaping across width changes).
pub fn TextLayoutCache::get_or_layout(
  self : TextLayoutCache,
  content : String,
  style : @ui_protocol.TextStyle,
  max_width : Float?,
) -> LaidOutText {
  let lkey = make_linebreak_key(
    content,
    style.font_size,
    style.weight,
    style.monospace,
    max_width,
    style.align,
  )
  match self.linebreaks.get(lkey) {
    Some(cached) => {
      self.linebreak_hits = self.linebreak_hits + 1
      cached
    }
    None => {
      let shaped = self.get_or_shape(content, style)
      // Single-line left-aligned fast path: when natural width already fits inside `max_width`,
      // line-breaking is identical to unconstrained `None` (eliminates ~85% of width-resize misses).
      let fits_unwrapped = match (max_width, style.align) {
        (Some(limit), @ui_protocol.TextAlign::Left) =>
          !shaped.base_rtl &&
          limit > (0.0 : Float) &&
          shaped.natural_width <= limit - (0.05 : Float)
        _ => false
      }
      if fits_unwrapped {
        let unwrapped_key : LineBreakKey = { ..lkey, width_q: -1, }
        match self.linebreaks.get(unwrapped_key) {
          Some(cached) => {
            self.linebreak_hits = self.linebreak_hits + 1
            // Also alias `lkey` so subsequent frames hit in 1 lookup without re-checking Tier 1.
            if self.linebreaks.length() < self.max_entries {
              self.linebreaks[lkey] = cached
            }
            return cached
          }
          None => {
            if self.linebreaks.length() >= self.max_entries {
              self.linebreaks.clear()
            }
            self.linebreak_misses = self.linebreak_misses + 1
            let laid = break_shaped_lines(shaped, None, style.align)
            self.linebreaks[unwrapped_key] = laid
            if self.linebreaks.length() < self.max_entries {
              self.linebreaks[lkey] = laid
            }
            return laid
          }
        }
      }
      if self.linebreaks.length() >= self.max_entries {
        self.linebreaks.clear()
      }
      self.linebreak_misses = self.linebreak_misses + 1
      let laid = break_shaped_lines(shaped, max_width, style.align)
      self.linebreaks[lkey] = laid
      laid
    }
  }
}

///|
/// Cached single-line ellipsis truncation reusing Tier-1 shaping across steady-state frames.
pub fn TextLayoutCache::get_or_truncate_ellipsis(
  self : TextLayoutCache,
  content : String,
  style : @ui_protocol.TextStyle,
  max_width : Float,
) -> String {
  if content.length() == 0 {
    return content
  }
  let fs_bits = style.font_size.reinterpret_as_uint()
  let w_u16 = style.weight.to_u16().to_int()
  let m_bit = if style.monospace { 0x8000 } else { 0 }
  let width_q = (max_width * (4.0 : Float)).to_int()
  let ekey : EllipsisKey = {
    content,
    fs_bits,
    weight_mono: (w_u16 | m_bit).to_uint16(),
    width_q,
  }
  if self.ellipsis.get(ekey) is Some(cached) {
    return cached
  }
  let shaped = self.get_or_shape(content, style)
  let mut has_newline = false
  for c in shaped.clusters {
    if c.mandatory_break {
      has_newline = true
      break
    }
  }
  let result = if !has_newline &&
    shaped.natural_width <= max_width + (0.5 : Float) {
    content
  } else if max_width <= (0.0 : Float) {
    "…"
  } else {
    let ellipsis = "…"
    let ellipsis_w = self.get_or_shape(ellipsis, style).natural_width
    let budget = max_width - ellipsis_w
    if budget <= (0.0 : Float) {
      ellipsis
    } else {
      let sb = StringBuilder(capacity=content.length())
      let mut acc_w : Float = 0.0
      for c in shaped.clusters {
        if c.mandatory_break {
          break
        }
        if acc_w + c.advance > budget + (0.01 : Float) {
          break
        }
        sb.write_string(c.text)
        acc_w = acc_w + c.advance
      }
      sb.write_string(ellipsis)
      sb.to_string()
    }
  }
  if self.ellipsis.length() >= self.max_entries {
    self.ellipsis.clear()
  }
  self.ellipsis[ekey] = result
  result
}

///|
/// Return hit/miss diagnostics for both text cache tiers.
pub fn TextLayoutCache::stats(self : TextLayoutCache) -> TextCacheStats {
  {
    shaping_hits: self.shaping_hits,
    shaping_misses: self.shaping_misses,
    linebreak_hits: self.linebreak_hits,
    linebreak_misses: self.linebreak_misses,
    shaping_entries: self.shaping.length(),
    linebreak_entries: self.linebreaks.length(),
  }
}

///|
/// Clear both cache tiers and reset counters.
pub fn TextLayoutCache::clear(self : TextLayoutCache) -> Unit {
  self.shaping.clear()
  self.linebreaks.clear()
  self.ellipsis.clear()
  self.shaping_hits = 0
  self.shaping_misses = 0
  self.linebreak_hits = 0
  self.linebreak_misses = 0
}

///|
/// Truncate `content` to fit within `max_width` logical pixels on a single line,
/// appending `"…"` when truncated while preserving Unicode grapheme cluster boundaries.
pub fn truncate_text_ellipsis(
  content : String,
  style : @ui_protocol.TextStyle,
  max_width : Float,
) -> String {
  if content.length() == 0 {
    return content
  }
  let shaped = shape_text(content, style.font_size, weight=style.weight)
  let mut has_newline = false
  for c in shaped.clusters {
    if c.mandatory_break {
      has_newline = true
      break
    }
  }
  if !has_newline && shaped.natural_width <= max_width + (0.5 : Float) {
    return content
  }
  if max_width <= (0.0 : Float) {
    return "…"
  }
  let ellipsis = "…"
  let ellipsis_w = shape_text(ellipsis, style.font_size, weight=style.weight).natural_width
  let budget = max_width - ellipsis_w
  if budget <= (0.0 : Float) {
    return ellipsis
  }
  let sb = StringBuilder(capacity=content.length())
  let mut acc_w : Float = 0.0
  for c in shaped.clusters {
    if c.mandatory_break {
      break
    }
    if acc_w + c.advance > budget + (0.01 : Float) {
      break
    }
    sb.write_string(c.text)
    acc_w = acc_w + c.advance
  }
  sb.write_string(ellipsis)
  sb.to_string()
}
