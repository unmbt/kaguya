///|
/// Compute deterministic intrinsic dimensions `(width, height)` for a text string
/// using the Unicode/CJK/Emoji-aware text shaper.
pub fn measure_text_intrinsic(
  content : String,
  font_size : Float,
) -> (Float, Float) {
  let shaped = shape_text(content, font_size)
  (shaped.natural_width, shaped.natural_height)
}

///|
fn max_f32(a : Float, b : Float) -> Float {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn resolve_padding(style : @ui_protocol.LayoutStyle) -> @ui_protocol.Edge {
  match style.padding {
    Some(p) => p
    None => @ui_protocol.Edge::all(0.0)
  }
}

///|
fn resolve_margin(style : @ui_protocol.LayoutStyle) -> @ui_protocol.Edge {
  match style.margin {
    Some(m) => m
    None => @ui_protocol.Edge::all(0.0)
  }
}

///|
fn resolve_direction(
  style : @ui_protocol.LayoutStyle,
) -> @ui_protocol.Direction {
  match style.direction {
    Some(d) => d
    None => @ui_protocol.Direction::Column
  }
}

///|
fn resolve_display(
  style : @ui_protocol.LayoutStyle,
) -> @ui_protocol.DisplayMode {
  match style.display {
    Some(d) => d
    None => @ui_protocol.DisplayMode::Flex
  }
}

///|
fn resolve_flex_wrap(style : @ui_protocol.LayoutStyle) -> @ui_protocol.FlexWrap {
  match style.flex_wrap {
    Some(w) => w
    None => @ui_protocol.FlexWrap::NoWrap
  }
}

///|
fn resolve_gap(style : @ui_protocol.LayoutStyle) -> Float {
  match style.gap {
    Some(g) => if g > (0.0 : Float) { g } else { (0.0 : Float) }
    None => (0.0 : Float)
  }
}

///|
fn resolve_cross_gap(style : @ui_protocol.LayoutStyle) -> Float {
  match style.cross_gap {
    Some(g) => if g > (0.0 : Float) { g } else { (0.0 : Float) }
    None => resolve_gap(style)
  }
}

///|
fn resolve_align(style : @ui_protocol.LayoutStyle) -> @ui_protocol.Align {
  match style.align {
    Some(a) => a
    None => @ui_protocol.Align::Start
  }
}

///|
fn resolve_child_align(
  container_align : @ui_protocol.Align,
  child_style : @ui_protocol.LayoutStyle,
) -> @ui_protocol.Align {
  match child_style.align_self {
    Some(a) => a
    None => container_align
  }
}

///|
fn resolve_justify(style : @ui_protocol.LayoutStyle) -> @ui_protocol.Justify {
  match style.justify {
    Some(j) => j
    None => @ui_protocol.Justify::Start
  }
}

///|
fn resolve_flex_grow(style : @ui_protocol.LayoutStyle) -> Float {
  match style.flex_grow {
    Some(g) => if g > (0.0 : Float) { g } else { (0.0 : Float) }
    None => (0.0 : Float)
  }
}

///|
fn resolve_flex_shrink(style : @ui_protocol.LayoutStyle) -> Float {
  match style.flex_shrink {
    Some(s) => if s >= (0.0 : Float) { s } else { (0.0 : Float) }
    None => (0.0 : Float)
  }
}

///|
fn resolve_size_dim(
  spec : @ui_protocol.Size?,
  intrinsic : Float,
  available : Float,
  definite~ : Bool = true,
) -> Float {
  match spec {
    Some(@ui_protocol.Size::Px(px)) =>
      if px > (0.0 : Float) {
        px
      } else {
        (0.0 : Float)
      }
    Some(@ui_protocol.Size::Fill) =>
      if definite && available > (0.0 : Float) {
        available
      } else if available > (0.0 : Float) && intrinsic > available {
        available
      } else {
        intrinsic
      }
    Some(@ui_protocol.Size::Auto) | None => intrinsic
  }
}

///|
fn clamp_min_max(
  value : Float,
  min_spec : @ui_protocol.Size?,
  max_spec : @ui_protocol.Size?,
  available : Float,
  definite~ : Bool = true,
) -> Float {
  let mut out = value
  match max_spec {
    Some(@ui_protocol.Size::Px(mx)) =>
      if mx >= (0.0 : Float) && out > mx {
        out = mx
      }
    Some(@ui_protocol.Size::Fill) =>
      if available > (0.0 : Float) && out > available {
        out = available
      }
    _ => ()
  }
  match min_spec {
    Some(@ui_protocol.Size::Px(mn)) =>
      if mn > (0.0 : Float) && out < mn {
        out = mn
      }
    Some(@ui_protocol.Size::Fill) =>
      if definite && available > (0.0 : Float) && out < available {
        out = available
      }
    _ => ()
  }
  max_f32((0.0 : Float), out)
}

///|
fn resolve_span(spec : UInt16?, max_tracks : Int32) -> Int32 {
  let raw = match spec {
    Some(s) => s.to_int()
    None => 1
  }
  let at_least_one = if raw < 1 { 1 } else { raw }
  if max_tracks > 0 && at_least_one > max_tracks {
    max_tracks
  } else {
    at_least_one
  }
}

///|
/// Grid placement record for a child slot.
priv struct GridPlacement {
  slot : Int32
  col : Int32
  row : Int32
  col_span : Int32
  row_span : Int32
}

///|
/// Auto-place grid children into a 2D cell occupancy matrix supporting multi-column and multi-row spans.
fn NodeArena::place_grid_children(
  self : NodeArena,
  children : Array[Int32],
  col_count : Int32,
) -> (Array[GridPlacement], Int32) {
  let cols = if col_count < 1 { 1 } else { col_count }
  let occupied : Array[Array[Bool]] = []
  let ensure_row = fn(r : Int32) {
    while occupied.length() <= r {
      occupied.push(Array::make(cols, false))
    }
  }
  let placements : Array[GridPlacement] = []
  let mut max_row_used = 0
  let mut cursor_r = 0
  let mut cursor_c = 0

  for child in children {
    let cstyle = self.layout_style[child]
    let cspan = resolve_span(cstyle.grid_column_span, cols)
    let rspan = resolve_span(cstyle.grid_row_span, 0)

    let mut placed = false
    let mut r = cursor_r
    let mut c = cursor_c
    while !placed {
      if c + cspan > cols {
        r = r + 1
        c = 0
      }
      ensure_row(r + rspan - 1)
      let mut fits = true
      for dr in 0..<rspan {
        for dc in 0..<cspan {
          if occupied[r + dr][c + dc] {
            fits = false
            break
          }
        }
        if !fits {
          break
        }
      }
      if fits {
        for dr in 0..<rspan {
          for dc in 0..<cspan {
            occupied[r + dr][c + dc] = true
          }
        }
        placements.push({
          slot: child,
          col: c,
          row: r,
          col_span: cspan,
          row_span: rspan,
        })
        if r + rspan > max_row_used {
          max_row_used = r + rspan
        }
        cursor_r = r
        cursor_c = c + cspan
        if cursor_c >= cols {
          cursor_r = cursor_r + 1
          cursor_c = 0
        }
        placed = true
      } else {
        c = c + 1
        if c >= cols {
          r = r + 1
          c = 0
        }
      }
    }
  }
  (placements, max_row_used)
}

///|
/// Resolve effective Grid column track definitions, supporting responsive `grid_auto_fit_min`
/// (`repeat(auto-fit, minmax(min_px, 1fr))`) identically across `measure_slot` and `layout_grid_children`.
fn resolve_effective_grid_columns(
  style : @ui_protocol.LayoutStyle,
  avail_w : Float,
  col_gap : Float,
) -> Array[@ui_protocol.GridTrack] {
  match style.grid_auto_fit_min {
    Some(min_px) if min_px > (0.0 : Float) =>
      if avail_w > (0.0 : Float) {
        let denom = min_px + col_gap
        let cols = if denom > (0.0 : Float) {
          let raw = ((avail_w + col_gap + (0.001 : Float)) / denom).to_int()
          if raw < 1 {
            1
          } else {
            raw
          }
        } else {
          1
        }
        Array::make(cols, @ui_protocol.GridTrack::Fr(1.0))
      } else {
        match style.grid_columns {
          Some(cols) if cols.length() > 0 => cols
          _ => [@ui_protocol.GridTrack::Fr(1.0)]
        }
      }
    _ =>
      match style.grid_columns {
        Some(cols) if cols.length() > 0 => cols
        _ => [@ui_protocol.GridTrack::Fr(1.0)]
      }
  }
}

///|
/// Resolve a 1D array of `GridTrack` definitions into concrete pixel sizes.
fn resolve_grid_tracks(
  defs : Array[@ui_protocol.GridTrack],
  track_count : Int32,
  auto_sizes : Array[Float],
  available : Float,
  gap : Float,
) -> Array[Float] {
  let n = if track_count < 1 { 1 } else { track_count }
  let sizes = Array::make(n, (0.0 : Float))
  let mut fixed_sum : Float = 0.0
  let mut total_fr : Float = 0.0

  for i in 0..<n {
    let track = if i < defs.length() {
      defs[i]
    } else {
      @ui_protocol.GridTrack::Auto
    }
    match track {
      @ui_protocol.GridTrack::Px(px) => {
        let v = max_f32((0.0 : Float), px)
        sizes[i] = v
        fixed_sum = fixed_sum + v
      }
      @ui_protocol.GridTrack::Auto => {
        let v = if i < auto_sizes.length() {
          auto_sizes[i]
        } else {
          (0.0 : Float)
        }
        sizes[i] = v
        fixed_sum = fixed_sum + v
      }
      @ui_protocol.GridTrack::Fr(fr) => {
        let f = if fr > (0.0 : Float) { fr } else { (0.0 : Float) }
        total_fr = total_fr + f
      }
    }
  }

  let total_gaps = if n > 1 {
    gap * Float::from_int(n - 1)
  } else {
    (0.0 : Float)
  }
  let free_space = max_f32((0.0 : Float), available - fixed_sum - total_gaps)
  if total_fr > (0.0 : Float) {
    for i in 0..<n {
      let track = if i < defs.length() {
        defs[i]
      } else {
        @ui_protocol.GridTrack::Auto
      }
      if track is @ui_protocol.GridTrack::Fr(fr) {
        let f = if fr > (0.0 : Float) { fr } else { (0.0 : Float) }
        let auto_min = if i < auto_sizes.length() {
          auto_sizes[i]
        } else {
          (0.0 : Float)
        }
        let share = if available > (0.0 : Float) {
          free_space * (f / total_fr)
        } else {
          auto_min
        }
        sizes[i] = share
      }
    }
  }
  sizes
}

///|
fn is_out_of_flow_position(style : @ui_protocol.LayoutStyle) -> Bool {
  match style.position {
    Some(@ui_protocol.PositionMode::Absolute)
    | Some(@ui_protocol.PositionMode::Fixed) => true
    _ => false
  }
}

///|
fn is_display_none(style : @ui_protocol.LayoutStyle) -> Bool {
  style.display == Some(@ui_protocol.DisplayMode::None)
}

///|
/// Collect in-flow children of `slot`, transparently flattening `NodeKind::Group` nodes
/// (analogous to CSS `display: contents`) and skipping `Absolute`/`Fixed` overlays and `DisplayMode::None` subtrees.
fn NodeArena::collect_flow_children(
  self : NodeArena,
  slot : Int32,
  out : Array[Int32],
) -> Unit {
  let mut cur = self.first_child[slot]
  while cur != -1 {
    if self.alive[cur] && !is_display_none(self.layout_style[cur]) {
      if self.node_kind[cur] == @ui_protocol.NodeKind::Group {
        self.collect_flow_children(cur, out)
      } else if !is_out_of_flow_position(self.layout_style[cur]) {
        out.push(cur)
      }
    }
    cur = self.next_sibling[cur]
  }
}

///|
/// Collect out-of-flow (`Absolute` / `Fixed`) children of `slot`, flattening `Group` wrappers
/// and skipping `DisplayMode::None` subtrees.
fn NodeArena::collect_overlay_children(
  self : NodeArena,
  slot : Int32,
  out : Array[Int32],
) -> Unit {
  let mut cur = self.first_child[slot]
  while cur != -1 {
    if self.alive[cur] && !is_display_none(self.layout_style[cur]) {
      if self.node_kind[cur] == @ui_protocol.NodeKind::Group {
        self.collect_overlay_children(cur, out)
      } else if is_out_of_flow_position(self.layout_style[cur]) {
        out.push(cur)
      }
    }
    cur = self.next_sibling[cur]
  }
}

///|
/// Resolve and lay out out-of-flow (`Absolute` relative to parent box, `Fixed` relative to viewport) children.
fn NodeArena::layout_overlay_children(
  self : NodeArena,
  slot : Int32,
  parent_x : Float,
  parent_y : Float,
  parent_w : Float,
  parent_h : Float,
) -> Unit {
  let overlays : Array[Int32] = []
  self.collect_overlay_children(slot, overlays)
  if overlays.length() == 0 {
    return
  }
  for cslot in overlays {
    let cs = self.layout_style[cslot]
    let (ref_x, ref_y, ref_w, ref_h) = match cs.position {
      Some(@ui_protocol.PositionMode::Fixed) =>
        (
          (0.0 : Float),
          (0.0 : Float),
          self.last_viewport_w,
          self.last_viewport_h,
        )
      _ => (parent_x, parent_y, parent_w, parent_h)
    }
    let cm = resolve_margin(cs)
    let avail_w = max_f32((0.0 : Float), ref_w - cm.left - cm.right)
    let avail_h = max_f32((0.0 : Float), ref_h - cm.top - cm.bottom)
    let (eff_avail_w, overlay_w_mode) = match (cs.width, cs.left, cs.right) {
      (Some(@ui_protocol.Size::Px(_)), _, _) => (avail_w, 1)
      (Some(@ui_protocol.Size::Fill), _, _) =>
        (avail_w, if avail_w > (0.0 : Float) { 1 } else { 0 })
      (_, Some(l), Some(r)) =>
        (max_f32((0.0 : Float), ref_w - l - r - cm.left - cm.right), 2)
      _ => (avail_w, 0)
    }
    let (eff_avail_h, overlay_h_mode) = match (cs.height, cs.top, cs.bottom) {
      (Some(@ui_protocol.Size::Px(_)), _, _) => (avail_h, 1)
      (Some(@ui_protocol.Size::Fill), _, _) =>
        (avail_h, if avail_h > (0.0 : Float) { 1 } else { 0 })
      (_, Some(t), Some(b)) =>
        (max_f32((0.0 : Float), ref_h - t - b - cm.top - cm.bottom), 2)
      _ => (avail_h, 0)
    }
    let (mw, mh) = self.measure_slot_ex(
      cslot, eff_avail_w, eff_avail_h, overlay_w_mode, overlay_h_mode,
    )
    let raw_w = match (cs.width, cs.left, cs.right) {
      (Some(@ui_protocol.Size::Px(px)), _, _) => px
      (Some(@ui_protocol.Size::Fill), _, _) => avail_w
      (_, Some(l), Some(r)) =>
        max_f32((0.0 : Float), ref_w - l - r - cm.left - cm.right)
      _ => mw
    }
    let raw_h = match (cs.height, cs.top, cs.bottom) {
      (Some(@ui_protocol.Size::Px(px)), _, _) => px
      (Some(@ui_protocol.Size::Fill), _, _) => avail_h
      (_, Some(t), Some(b)) =>
        max_f32((0.0 : Float), ref_h - t - b - cm.top - cm.bottom)
      _ => mh
    }
    let final_w = clamp_min_max(raw_w, cs.min_width, cs.max_width, avail_w)
    let final_h = clamp_min_max(raw_h, cs.min_height, cs.max_height, avail_h)
    let cx = match (cs.left, cs.right) {
      (Some(l), _) => ref_x + l + cm.left
      (None, Some(r)) => ref_x + ref_w - r - cm.right - final_w
      (None, None) => ref_x + cm.left
    }
    let cy = match (cs.top, cs.bottom) {
      (Some(t), _) => ref_y + t + cm.top
      (None, Some(b)) => ref_y + ref_h - b - cm.bottom - final_h
      (None, None) => ref_y + cm.top
    }
    self.layout_slot(cslot, cx, cy, final_w, final_h)
  }
}

///|
/// Conservative relayout boundary eligibility check (`NODE_FLAG_TIGHT`):
/// only true when both width and height are explicitly fixed (`Size::Px(v)` with `v > 0`)
/// and the node is not a transparent `Group`.
fn NodeArena::is_tight_eligible(self : NodeArena, slot : Int32) -> Bool {
  if slot < 0 || !self.alive[slot] {
    return false
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Group {
    return false
  }
  let style = self.layout_style[slot]
  let fixed_w = match style.width {
    Some(@ui_protocol.Size::Px(w)) => w > (0.0 : Float)
    _ => false
  }
  let fixed_h = match style.height {
    Some(@ui_protocol.Size::Px(h)) => h > (0.0 : Float)
    _ => false
  }
  fixed_w && fixed_h
}

///|
fn grid_tracks_have_auto(
  defs : Array[@ui_protocol.GridTrack],
  count : Int32,
) -> Bool {
  if count > defs.length() {
    return true
  }
  for i in 0..<count {
    if defs[i] == @ui_protocol.GridTrack::Auto {
      return true
    }
  }
  false
}

///|
fn NodeArena::ensure_meas_cache(self : NodeArena, slot : Int32) -> Unit {
  if slot < self.meas_epoch.length() {
    return
  }
  let target = self.alive.length()
  while self.meas_epoch.length() < target {
    self.meas_epoch.push(-1)
    self.meas_aw.push(0.0)
    self.meas_ah.push(0.0)
    self.meas_flags.push(b'\x00')
    self.meas_w.push(0.0)
    self.meas_h.push(0.0)
  }
}

///|
/// Measure intrinsic `(width, height)` for a node subtree given optional available bounds,
/// with per-frame `layout_epoch` SoA memoization.
fn NodeArena::measure_slot(
  self : NodeArena,
  slot : Int32,
  avail_w : Float,
  avail_h : Float,
) -> (Float, Float) {
  self.measure_slot_ex(slot, avail_w, avail_h, 1, 1)
}

///|
/// Measure `(width, height)` for a node subtree with per-axis definiteness mode:
/// - `0` (Indefinite / shrink-to-fit): `Size::Fill` resolves to intrinsic content size.
/// - `1` (ParentDefinite): `Size::Fill` fills `avail`, while `Auto`/`None` measures children as `0`.
/// - `2` (SelfFixed): caller already fixed this node's size to `avail`, so children measure with `1`.
fn NodeArena::measure_slot_ex(
  self : NodeArena,
  slot : Int32,
  avail_w : Float,
  avail_h : Float,
  w_mode : Int32,
  h_mode : Int32,
) -> (Float, Float) {
  if slot < 0 || !self.alive[slot] {
    return ((0.0 : Float), (0.0 : Float))
  }
  self.ensure_meas_cache(slot)
  let flags = (w_mode | (h_mode << 2)).to_byte()
  if self.meas_epoch[slot] == self.layout_epoch &&
    self.meas_aw[slot] == avail_w &&
    self.meas_ah[slot] == avail_h &&
    self.meas_flags[slot] == flags {
    return (self.meas_w[slot], self.meas_h[slot])
  }
  let (rw, rh) = self.measure_slot_uncached(
    slot, avail_w, avail_h, w_mode, h_mode,
  )
  self.meas_epoch[slot] = self.layout_epoch
  self.meas_aw[slot] = avail_w
  self.meas_ah[slot] = avail_h
  self.meas_flags[slot] = flags
  self.meas_w[slot] = rw
  self.meas_h[slot] = rh
  (rw, rh)
}

///|
fn NodeArena::measure_slot_uncached(
  self : NodeArena,
  slot : Int32,
  avail_w : Float,
  avail_h : Float,
  w_mode : Int32,
  h_mode : Int32,
) -> (Float, Float) {
  let definite_w = w_mode >= 1
  let definite_h = h_mode >= 1
  let style = self.layout_style[slot]
  if is_display_none(style) {
    return ((0.0 : Float), (0.0 : Float))
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Text {
    let text_ov = self.visual_style[slot].text_overflow
    if text_ov == Some(@ui_protocol.TextOverflow::Clip) ||
      text_ov == Some(@ui_protocol.TextOverflow::Ellipsis) {
      let shaped = self.text_cache.get_or_shape(
        self.text_content[slot],
        self.text_style[slot],
      )
      let clamped_w = if avail_w > (0.0 : Float) &&
        shaped.natural_width > avail_w {
        avail_w
      } else {
        shaped.natural_width
      }
      let w = clamp_min_max(
        resolve_size_dim(style.width, clamped_w, avail_w, definite=definite_w),
        style.min_width,
        style.max_width,
        avail_w,
        definite=definite_w,
      )
      let h = clamp_min_max(
        resolve_size_dim(
          style.height,
          shaped.line_height,
          avail_h,
          definite=definite_h,
        ),
        style.min_height,
        style.max_height,
        avail_h,
        definite=definite_h,
      )
      return (w, h)
    }
    let wrap_limit : Float? = match style.width {
      Some(@ui_protocol.Size::Px(px)) if px > (0.0 : Float) => Some(px)
      _ =>
        match style.max_width {
          Some(@ui_protocol.Size::Px(mx)) if mx > (0.0 : Float) =>
            if avail_w > (0.0 : Float) && avail_w < mx {
              Some(avail_w)
            } else {
              Some(mx)
            }
          _ => if avail_w > (0.0 : Float) { Some(avail_w) } else { None }
        }
    }
    let laid = self.text_cache.get_or_layout(
      self.text_content[slot],
      self.text_style[slot],
      wrap_limit,
    )
    let w = clamp_min_max(
      resolve_size_dim(
        style.width,
        laid.total_width,
        avail_w,
        definite=definite_w,
      ),
      style.min_width,
      style.max_width,
      avail_w,
      definite=definite_w,
    )
    let h = clamp_min_max(
      resolve_size_dim(
        style.height,
        laid.total_height,
        avail_h,
        definite=definite_h,
      ),
      style.min_height,
      style.max_height,
      avail_h,
      definite=definite_h,
    )
    return (w, h)
  }
  if self.node_kind[slot] == @ui_protocol.NodeKind::Image ||
    self.node_kind[slot] == @ui_protocol.NodeKind::Custom {
    let (iw, ih) = match self.image_data.get(slot) {
      Some(img) =>
        (
          if img.width > 0 {
            Float::from_int(img.width)
          } else {
            (0.0 : Float)
          },
          if img.height > 0 {
            Float::from_int(img.height)
          } else {
            (0.0 : Float)
          },
        )
      None => ((0.0 : Float), (0.0 : Float))
    }
    let w = clamp_min_max(
      resolve_size_dim(style.width, iw, avail_w, definite=definite_w),
      style.min_width,
      style.max_width,
      avail_w,
      definite=definite_w,
    )
    let h = clamp_min_max(
      resolve_size_dim(style.height, ih, avail_h, definite=definite_h),
      style.min_height,
      style.max_height,
      avail_h,
      definite=definite_h,
    )
    return (w, h)
  }

  let pad = resolve_padding(style)
  let pad_h = pad.left + pad.right
  let pad_v = pad.top + pad.bottom
  let mut eff_avail_w = match style.width {
    Some(@ui_protocol.Size::Px(px)) if px >= (0.0 : Float) => px
    _ => avail_w
  }
  match style.max_width {
    Some(@ui_protocol.Size::Px(mx)) if mx >= (0.0 : Float) &&
      (eff_avail_w <= (0.0 : Float) || eff_avail_w > mx) => eff_avail_w = mx
    _ => ()
  }
  let mut eff_avail_h = match style.height {
    Some(@ui_protocol.Size::Px(px)) if px >= (0.0 : Float) => px
    _ => avail_h
  }
  match style.max_height {
    Some(@ui_protocol.Size::Px(mx)) if mx >= (0.0 : Float) &&
      (eff_avail_h <= (0.0 : Float) || eff_avail_h > mx) => eff_avail_h = mx
    _ => ()
  }
  let inner_avail_w = max_f32((0.0 : Float), eff_avail_w - pad_h)
  let inner_avail_h = max_f32((0.0 : Float), eff_avail_h - pad_v)

  // Fast O(1) short-circuit: when both width and height are fully determined by explicit Px or
  // Fill (with definite positive available space), intrinsic child measurement is unused and can be skipped.
  let fixed_w_only = match style.width {
    Some(@ui_protocol.Size::Px(_)) => true
    Some(@ui_protocol.Size::Fill) => definite_w && avail_w > (0.0 : Float)
    _ => false
  }
  let fixed_h_only = match style.height {
    Some(@ui_protocol.Size::Px(_)) => true
    Some(@ui_protocol.Size::Fill) => definite_h && avail_h > (0.0 : Float)
    _ => false
  }
  if fixed_w_only && fixed_h_only {
    return (
      clamp_min_max(
        resolve_size_dim(
          style.width,
          (0.0 : Float),
          avail_w,
          definite=definite_w,
        ),
        style.min_width,
        style.max_width,
        avail_w,
        definite=definite_w,
      ),
      clamp_min_max(
        resolve_size_dim(
          style.height,
          (0.0 : Float),
          avail_h,
          definite=definite_h,
        ),
        style.min_height,
        style.max_height,
        avail_h,
        definite=definite_h,
      ),
    )
  }

  let child_w_mode = if fixed_w_only || (w_mode == 2 && avail_w > (0.0 : Float)) {
    1
  } else {
    0
  }
  let child_h_mode = if fixed_h_only || (h_mode == 2 && avail_h > (0.0 : Float)) {
    1
  } else {
    0
  }

  if resolve_display(style) == @ui_protocol.DisplayMode::Grid {
    let children : Array[Int32] = []
    self.collect_flow_children(slot, children)
    let col_gap = resolve_gap(style)
    let row_gap = resolve_cross_gap(style)
    let grid_avail_w = match style.width {
      Some(@ui_protocol.Size::Px(px)) => max_f32((0.0 : Float), px - pad_h)
      _ => if definite_w { inner_avail_w } else { (0.0 : Float) }
    }
    let col_defs = resolve_effective_grid_columns(style, grid_avail_w, col_gap)
    let row_defs = match style.grid_rows {
      Some(rows) => rows
      None => []
    }
    let col_count = col_defs.length()
    let (placements, used_rows) = self.place_grid_children(children, col_count)
    let row_count = if used_rows > row_defs.length() {
      used_rows
    } else if row_defs.length() > 0 {
      row_defs.length()
    } else {
      1
    }
    let auto_col_w = Array::make(col_count, (0.0 : Float))
    let auto_row_h = Array::make(row_count, (0.0 : Float))
    let need_auto_col_pass = grid_avail_w <= (0.0 : Float) ||
      grid_tracks_have_auto(col_defs, col_count)
    if need_auto_col_pass {
      for p in placements {
        let cm = resolve_margin(self.layout_style[p.slot])
        let (cw, _) = self.measure_slot_ex(
          p.slot,
          grid_avail_w,
          inner_avail_h,
          0,
          child_h_mode,
        )
        let outer_w = cw + cm.left + cm.right
        if p.col_span == 1 && outer_w > auto_col_w[p.col] {
          auto_col_w[p.col] = outer_w
        }
      }
    }
    let col_sizes = resolve_grid_tracks(
      col_defs, col_count, auto_col_w, grid_avail_w, col_gap,
    )
    // Re-measure heights against resolved column widths so wrapped flex/text children
    // report exact Auto row heights (matching `layout_grid_children`).
    let grid_align = match style.align {
      Some(a) => a
      None => @ui_protocol.Align::Stretch
    }
    for p in placements {
      let cstyle = self.layout_style[p.slot]
      let cm = resolve_margin(cstyle)
      let eff_align = resolve_child_align(grid_align, cstyle)
      let mut span_w : Float = if p.col_span > 1 {
        col_gap * Float::from_int(p.col_span - 1)
      } else {
        (0.0 : Float)
      }
      for dc in 0..<p.col_span {
        span_w = span_w + col_sizes[p.col + dc]
      }
      let avail_cw = max_f32((0.0 : Float), span_w - cm.left - cm.right)
      let cell_w_mode = if eff_align == @ui_protocol.Align::Stretch {
        2
      } else {
        1
      }
      let (_, ch) = self.measure_slot_ex(
        p.slot,
        avail_cw,
        inner_avail_h,
        cell_w_mode,
        child_h_mode,
      )
      let outer_h = ch + cm.top + cm.bottom
      if p.row_span == 1 && outer_h > auto_row_h[p.row] {
        auto_row_h[p.row] = outer_h
      }
    }
    let row_sizes = resolve_grid_tracks(
      row_defs, row_count, auto_row_h, inner_avail_h, row_gap,
    )
    let mut sum_w : Float = if col_count > 1 {
      col_gap * Float::from_int(col_count - 1)
    } else {
      (0.0 : Float)
    }
    for w in col_sizes {
      sum_w = sum_w + w
    }
    let mut sum_h : Float = if row_count > 1 {
      row_gap * Float::from_int(row_count - 1)
    } else {
      (0.0 : Float)
    }
    for h in row_sizes {
      sum_h = sum_h + h
    }
    let final_w = clamp_min_max(
      resolve_size_dim(style.width, sum_w + pad_h, avail_w, definite=definite_w),
      style.min_width,
      style.max_width,
      avail_w,
      definite=definite_w,
    )
    let final_h = clamp_min_max(
      resolve_size_dim(
        style.height,
        sum_h + pad_v,
        avail_h,
        definite=definite_h,
      ),
      style.min_height,
      style.max_height,
      avail_h,
      definite=definite_h,
    )
    return (final_w, final_h)
  }

  let dir = resolve_direction(style)
  let gap = resolve_gap(style)
  let cross_gap = resolve_cross_gap(style)
  let wrap = resolve_flex_wrap(style)

  if wrap == @ui_protocol.FlexWrap::Wrap {
    let limit_main = match dir {
      @ui_protocol.Direction::Row => inner_avail_w
      @ui_protocol.Direction::Column => inner_avail_h
    }
    let mut line_main : Float = 0.0
    let mut line_cross : Float = 0.0
    let mut line_count_in_row = 0
    let mut max_main : Float = 0.0
    let mut total_cross : Float = 0.0
    let mut num_lines = 0

    let flow_children : Array[Int32] = []
    self.collect_flow_children(slot, flow_children)
    for child in flow_children {
      let cm = resolve_margin(self.layout_style[child])
      let (cw, ch) = self.measure_slot_ex(
        child, inner_avail_w, inner_avail_h, child_w_mode, child_h_mode,
      )
      let outer_w = cw + cm.left + cm.right
      let outer_h = ch + cm.top + cm.bottom
      let (im, ic) = match dir {
        @ui_protocol.Direction::Row => (outer_w, outer_h)
        @ui_protocol.Direction::Column => (outer_h, outer_w)
      }
      let next_main = if line_count_in_row == 0 {
        im
      } else {
        line_main + gap + im
      }
      if line_count_in_row > 0 &&
        limit_main > (0.0 : Float) &&
        next_main > limit_main + (0.01 : Float) {
        if line_main > max_main {
          max_main = line_main
        }
        if num_lines > 0 {
          total_cross = total_cross + cross_gap
        }
        total_cross = total_cross + line_cross
        num_lines = num_lines + 1
        line_main = im
        line_cross = ic
        line_count_in_row = 1
      } else {
        line_main = next_main
        if ic > line_cross {
          line_cross = ic
        }
        line_count_in_row = line_count_in_row + 1
      }
    }
    if line_count_in_row > 0 {
      if line_main > max_main {
        max_main = line_main
      }
      if num_lines > 0 {
        total_cross = total_cross + cross_gap
      }
      total_cross = total_cross + line_cross
    }
    let (content_w, content_h) = match dir {
      @ui_protocol.Direction::Row => (max_main + pad_h, total_cross + pad_v)
      @ui_protocol.Direction::Column => (total_cross + pad_h, max_main + pad_v)
    }
    return (
      clamp_min_max(
        resolve_size_dim(style.width, content_w, avail_w, definite=definite_w),
        style.min_width,
        style.max_width,
        avail_w,
        definite=definite_w,
      ),
      clamp_min_max(
        resolve_size_dim(style.height, content_h, avail_h, definite=definite_h),
        style.min_height,
        style.max_height,
        avail_h,
        definite=definite_h,
      ),
    )
  }

  let mut main_sum : Float = 0.0
  let mut cross_max : Float = 0.0
  let flow_children : Array[Int32] = []
  self.collect_flow_children(slot, flow_children)
  let count = flow_children.length()
  let child_outer_w : Array[Float] = Array(capacity=count)
  let child_grow : Array[Float] = Array(capacity=count)
  let child_shrink : Array[Float] = Array(capacity=count)
  let mut total_grow : Float = 0.0
  let mut total_shrink : Float = 0.0
  for child in flow_children {
    let cs = self.layout_style[child]
    let cm = resolve_margin(cs)
    let (cw, ch) = self.measure_slot_ex(
      child, inner_avail_w, inner_avail_h, child_w_mode, child_h_mode,
    )
    let outer_w = cw + cm.left + cm.right
    let outer_h = ch + cm.top + cm.bottom
    let fg = resolve_flex_grow(cs)
    let fs = resolve_flex_shrink(cs)
    child_outer_w.push(outer_w)
    child_grow.push(fg)
    child_shrink.push(fs)
    total_grow = total_grow + fg
    total_shrink = total_shrink + fs
    match dir {
      @ui_protocol.Direction::Column => {
        main_sum = main_sum + outer_h
        cross_max = max_f32(cross_max, outer_w)
      }
      @ui_protocol.Direction::Row => {
        main_sum = main_sum + outer_w
        cross_max = max_f32(cross_max, outer_h)
      }
    }
  }
  if count > 1 {
    main_sum = main_sum + gap * Float::from_int(count - 1)
  }
  // Second-pass cross-axis re-measurement for FlexRow when children share width via
  // flex_grow / flex_shrink so wrapped text & flex_wrap children report accurate height.
  if dir == @ui_protocol.Direction::Row &&
    count > 1 &&
    inner_avail_w > (0.0 : Float) &&
    (total_grow > (0.0 : Float) || main_sum > inner_avail_w + (0.5 : Float)) {
    let total_gaps = gap * Float::from_int(count - 1)
    let mut fixed_sum : Float = 0.0
    for i in 0..<count {
      if child_grow[i] <= (0.0 : Float) {
        fixed_sum = fixed_sum + child_outer_w[i]
      }
    }
    let avail_for_grow = max_f32(
      (0.0 : Float),
      inner_avail_w - total_gaps - fixed_sum,
    )
    let overflow = main_sum - inner_avail_w
    let mut refined_cross : Float = 0.0
    for i in 0..<count {
      let child = flow_children[i]
      let cs = self.layout_style[child]
      let cm = resolve_margin(cs)
      let target_outer_w = if total_grow > (0.0 : Float) &&
        child_grow[i] > (0.0 : Float) {
        avail_for_grow * (child_grow[i] / total_grow)
      } else if overflow > (0.5 : Float) &&
        total_shrink > (0.0 : Float) &&
        child_shrink[i] > (0.0 : Float) {
        max_f32(
          (0.0 : Float),
          child_outer_w[i] - overflow * (child_shrink[i] / total_shrink),
        )
      } else {
        child_outer_w[i]
      }
      let target_w = max_f32((0.0 : Float), target_outer_w - cm.left - cm.right)
      let (_, ch2) = if target_w > (0.0 : Float) &&
        target_w < inner_avail_w - (0.5 : Float) {
        self.measure_slot_ex(child, target_w, inner_avail_h, 2, child_h_mode)
      } else {
        self.measure_slot_ex(
          child, inner_avail_w, inner_avail_h, child_w_mode, child_h_mode,
        )
      }
      refined_cross = max_f32(refined_cross, ch2 + cm.top + cm.bottom)
    }
    cross_max = refined_cross
  }
  let (content_w, content_h) = match dir {
    @ui_protocol.Direction::Column => (cross_max + pad_h, main_sum + pad_v)
    @ui_protocol.Direction::Row => (main_sum + pad_h, cross_max + pad_v)
  }
  (
    clamp_min_max(
      resolve_size_dim(style.width, content_w, avail_w, definite=definite_w),
      style.min_width,
      style.max_width,
      avail_w,
      definite=definite_w,
    ),
    clamp_min_max(
      resolve_size_dim(style.height, content_h, avail_h, definite=definite_h),
      style.min_height,
      style.max_height,
      avail_h,
      definite=definite_h,
    ),
  )
}

///|
/// Lay out a 2D CSS Grid container's children inside `(content_x, content_y, content_w, content_h)`.
fn NodeArena::layout_grid_children(
  self : NodeArena,
  slot : Int32,
  content_x : Float,
  content_y : Float,
  content_w : Float,
  content_h : Float,
) -> Unit {
  let style = self.layout_style[slot]
  let children : Array[Int32] = []
  self.collect_flow_children(slot, children)
  if children.length() == 0 {
    return
  }

  let col_gap = resolve_gap(style)
  let row_gap = resolve_cross_gap(style)
  let col_defs = resolve_effective_grid_columns(style, content_w, col_gap)
  let row_defs = match style.grid_rows {
    Some(rows) => rows
    None => []
  }
  let col_count = col_defs.length()
  // Per CSS Grid / Taffy spec, Grid items stretch to fill their track area by default.
  let align = match style.align {
    Some(a) => a
    None => @ui_protocol.Align::Stretch
  }
  let justify = resolve_justify(style)

  let (placements, used_rows) = self.place_grid_children(children, col_count)
  let row_count = if used_rows > row_defs.length() {
    used_rows
  } else if row_defs.length() > 0 {
    row_defs.length()
  } else {
    1
  }

  let auto_col_w = Array::make(col_count, (0.0 : Float))
  let auto_row_h = Array::make(row_count, (0.0 : Float))
  let measured_w = Array::make(placements.length(), (0.0 : Float))
  let measured_h = Array::make(placements.length(), (0.0 : Float))
  let need_auto_col_pass = content_w <= (0.0 : Float) ||
    grid_tracks_have_auto(col_defs, col_count)

  // First pass: only needed when at least one column track is Auto (or content_w == 0).
  if need_auto_col_pass {
    for idx in 0..<placements.length() {
      let p = placements[idx]
      let cm = resolve_margin(self.layout_style[p.slot])
      let (cw, ch) = self.measure_slot_ex(p.slot, content_w, content_h, 0, 1)
      measured_w[idx] = cw
      measured_h[idx] = ch
      let outer_w = cw + cm.left + cm.right
      let outer_h = ch + cm.top + cm.bottom
      if p.col_span == 1 && outer_w > auto_col_w[p.col] {
        auto_col_w[p.col] = outer_w
      }
      if p.row_span == 1 && outer_h > auto_row_h[p.row] {
        auto_row_h[p.row] = outer_h
      }
    }
  }

  let col_sizes = resolve_grid_tracks(
    col_defs, col_count, auto_col_w, content_w, col_gap,
  )

  // Re-measure heights with resolved column cell widths so wrapped text gets exact Auto row heights.
  for idx in 0..<placements.length() {
    let p = placements[idx]
    let cstyle = self.layout_style[p.slot]
    let cm = resolve_margin(cstyle)
    let eff_align = resolve_child_align(align, cstyle)
    let mut span_w : Float = if p.col_span > 1 {
      col_gap * Float::from_int(p.col_span - 1)
    } else {
      (0.0 : Float)
    }
    for dc in 0..<p.col_span {
      span_w = span_w + col_sizes[p.col + dc]
    }
    let avail_cw = max_f32((0.0 : Float), span_w - cm.left - cm.right)
    let cell_w_mode = if eff_align == @ui_protocol.Align::Stretch {
      2
    } else {
      1
    }
    let (cw, ch) = self.measure_slot_ex(
      p.slot,
      avail_cw,
      content_h,
      cell_w_mode,
      1,
    )
    measured_w[idx] = cw
    measured_h[idx] = ch
    let outer_h = ch + cm.top + cm.bottom
    if p.row_span == 1 && outer_h > auto_row_h[p.row] {
      auto_row_h[p.row] = outer_h
    }
  }

  let row_sizes = resolve_grid_tracks(
    row_defs, row_count, auto_row_h, content_h, row_gap,
  )

  // Precompute track start offsets.
  let col_offsets = Array::make(col_count, (0.0 : Float))
  let mut cx : Float = 0.0
  for c in 0..<col_count {
    col_offsets[c] = cx
    cx = cx + col_sizes[c] + col_gap
  }
  let row_offsets = Array::make(row_count, (0.0 : Float))
  let mut cy : Float = 0.0
  for r in 0..<row_count {
    row_offsets[r] = cy
    cy = cy + row_sizes[r] + row_gap
  }

  // Place each child within its spanned cell area.
  for idx in 0..<placements.length() {
    let p = placements[idx]
    let cstyle = self.layout_style[p.slot]
    let cm = resolve_margin(cstyle)
    let eff_align = resolve_child_align(align, cstyle)

    let mut cell_w : Float = if p.col_span > 1 {
      col_gap * Float::from_int(p.col_span - 1)
    } else {
      (0.0 : Float)
    }
    for dc in 0..<p.col_span {
      cell_w = cell_w + col_sizes[p.col + dc]
    }
    let mut cell_h : Float = if p.row_span > 1 {
      row_gap * Float::from_int(p.row_span - 1)
    } else {
      (0.0 : Float)
    }
    for dr in 0..<p.row_span {
      cell_h = cell_h + row_sizes[p.row + dr]
    }

    let inner_cell_w = max_f32((0.0 : Float), cell_w - cm.left - cm.right)
    let inner_cell_h = max_f32((0.0 : Float), cell_h - cm.top - cm.bottom)

    let final_w = clamp_min_max(
      match cstyle.width {
        Some(@ui_protocol.Size::Px(px)) => px
        Some(@ui_protocol.Size::Fill) => inner_cell_w
        Some(@ui_protocol.Size::Auto) | None =>
          if eff_align == @ui_protocol.Align::Stretch {
            inner_cell_w
          } else {
            min_f32(measured_w[idx], inner_cell_w)
          }
      },
      cstyle.min_width,
      cstyle.max_width,
      inner_cell_w,
    )
    let final_h = clamp_min_max(
      match cstyle.height {
        Some(@ui_protocol.Size::Px(px)) => px
        Some(@ui_protocol.Size::Fill) => inner_cell_h
        Some(@ui_protocol.Size::Auto) | None =>
          if eff_align == @ui_protocol.Align::Stretch {
            inner_cell_h
          } else {
            measured_h[idx]
          }
      },
      cstyle.min_height,
      cstyle.max_height,
      inner_cell_h,
    )

    let x_extra = match justify {
      @ui_protocol.Justify::Center =>
        max_f32((0.0 : Float), (inner_cell_w - final_w) * (0.5 : Float))
      @ui_protocol.Justify::End =>
        max_f32((0.0 : Float), inner_cell_w - final_w)
      _ => (0.0 : Float)
    }
    let y_extra = match eff_align {
      @ui_protocol.Align::Center =>
        max_f32((0.0 : Float), (inner_cell_h - final_h) * (0.5 : Float))
      @ui_protocol.Align::End => max_f32((0.0 : Float), inner_cell_h - final_h)
      _ => (0.0 : Float)
    }

    let child_ext_fixed = !need_auto_col_pass &&
      final_w > (0.0 : Float) &&
      final_h > (0.0 : Float) &&
      cstyle.height is Some(@ui_protocol.Size::Px(_)) &&
      (
        cstyle.width is Some(@ui_protocol.Size::Px(_)) ||
        cstyle.width is Some(@ui_protocol.Size::Fill) ||
        eff_align == @ui_protocol.Align::Stretch
      )
    self.layout_slot_ex(
      p.slot,
      content_x + col_offsets[p.col] + cm.left + x_extra,
      content_y + row_offsets[p.row] + cm.top + y_extra,
      final_w,
      final_h,
      child_ext_fixed,
    )
  }
}

///|
/// Lay out a single flex line (slice `[start_idx, end_idx)`) with grow, shrink, align_self, margin, and justify.
fn NodeArena::layout_flex_line(
  self : NodeArena,
  dir : @ui_protocol.Direction,
  gap : Float,
  align : @ui_protocol.Align,
  justify : @ui_protocol.Justify,
  origin_x : Float,
  origin_y : Float,
  container_main : Float,
  line_cross_size : Float,
  children : Array[Int32],
  child_w : Array[Float],
  child_h : Array[Float],
  start_idx : Int32,
  end_idx : Int32,
) -> Unit {
  let n = end_idx - start_idx
  if n <= 0 {
    return
  }
  let total_gaps = if n > 1 {
    gap * Float::from_int(n - 1)
  } else {
    (0.0 : Float)
  }

  let child_grow : Array[Float] = []
  let child_shrink : Array[Float] = []
  let base_mains : Array[Float] = []
  let margin_mains : Array[Float] = []
  let mut total_grow : Float = 0.0
  let mut total_shrink_weight : Float = 0.0
  let mut base_main_sum : Float = 0.0

  for i in start_idx..<end_idx {
    let cslot = children[i]
    let cstyle = self.layout_style[cslot]
    let cm = resolve_margin(cstyle)
    let g = resolve_flex_grow(cstyle)
    let s = resolve_flex_shrink(cstyle)
    let is_main_fill = match dir {
      @ui_protocol.Direction::Column =>
        cstyle.height == Some(@ui_protocol.Size::Fill)
      @ui_protocol.Direction::Row =>
        cstyle.width == Some(@ui_protocol.Size::Fill)
    }
    let is_main_auto = match dir {
      @ui_protocol.Direction::Column =>
        cstyle.height is None || cstyle.height == Some(@ui_protocol.Size::Auto)
      @ui_protocol.Direction::Row =>
        cstyle.width is None || cstyle.width == Some(@ui_protocol.Size::Auto)
    }
    let zero_basis = is_main_fill || (g > (0.0 : Float) && is_main_auto)
    let eff_grow = if g > (0.0 : Float) {
      g
    } else if is_main_fill {
      (1.0 : Float)
    } else {
      (0.0 : Float)
    }
    let (m_base, m_margin) = match dir {
      @ui_protocol.Direction::Column =>
        (
          if zero_basis {
            (0.0 : Float)
          } else {
            child_h[i]
          },
          cm.top + cm.bottom,
        )
      @ui_protocol.Direction::Row =>
        (
          if zero_basis {
            (0.0 : Float)
          } else {
            child_w[i]
          },
          cm.left + cm.right,
        )
    }
    child_grow.push(eff_grow)
    child_shrink.push(s)
    base_mains.push(m_base)
    margin_mains.push(m_margin)
    total_grow = total_grow + eff_grow
    total_shrink_weight = total_shrink_weight +
      s * max_f32((1.0 : Float), m_base)
    base_main_sum = base_main_sum + m_base + m_margin
  }

  let free_main = container_main - base_main_sum - total_gaps
  let final_main : Array[Float] = []
  let final_cross : Array[Float] = []
  let mut occupied_main : Float = total_gaps

  for k in 0..<n {
    let i = start_idx + k
    let cslot = children[i]
    let cstyle = self.layout_style[cslot]
    let cm = resolve_margin(cstyle)
    let eff_align = resolve_child_align(align, cstyle)
    let mut m_size = base_mains[k]

    if free_main > (0.0 : Float) &&
      total_grow > (0.0 : Float) &&
      child_grow[k] > (0.0 : Float) {
      m_size = m_size + free_main * (child_grow[k] / total_grow)
    } else if free_main < (0.0 : Float) &&
      total_shrink_weight > (0.0 : Float) &&
      child_shrink[k] > (0.0 : Float) {
      let overflow = -free_main
      let weight = child_shrink[k] * max_f32((1.0 : Float), base_mains[k])
      m_size = max_f32(
        (0.0 : Float),
        m_size - overflow * (weight / total_shrink_weight),
      )
    }

    let (clamped_m, c_size) = match dir {
      @ui_protocol.Direction::Column => {
        let avail_cross = max_f32(
          (0.0 : Float),
          line_cross_size - cm.left - cm.right,
        )
        let cm_val = clamp_min_max(
          m_size,
          cstyle.min_height,
          cstyle.max_height,
          container_main,
        )
        let raw_cross = if eff_align == @ui_protocol.Align::Stretch &&
          (
            cstyle.width is None ||
            cstyle.width == Some(@ui_protocol.Size::Auto)
          ) {
          avail_cross
        } else {
          child_w[i]
        }
        let cc_val = clamp_min_max(
          raw_cross,
          cstyle.min_width,
          cstyle.max_width,
          avail_cross,
        )
        (cm_val, cc_val)
      }
      @ui_protocol.Direction::Row => {
        let avail_cross = max_f32(
          (0.0 : Float),
          line_cross_size - cm.top - cm.bottom,
        )
        let cm_val = clamp_min_max(
          m_size,
          cstyle.min_width,
          cstyle.max_width,
          container_main,
        )
        let raw_cross = if eff_align == @ui_protocol.Align::Stretch &&
          (
            cstyle.height is None ||
            cstyle.height == Some(@ui_protocol.Size::Auto)
          ) {
          avail_cross
        } else if (
            cstyle.height is None ||
            cstyle.height == Some(@ui_protocol.Size::Auto)
          ) &&
          cm_val > (0.0 : Float) &&
          cm_val < container_main - (0.5 : Float) &&
          (child_grow[k] > (0.0 : Float) || child_shrink[k] > (0.0 : Float)) {
          let (_, re_h) = self.measure_slot_ex(cslot, cm_val, avail_cross, 2, 1)
          re_h
        } else {
          child_h[i]
        }
        let cc_val = clamp_min_max(
          raw_cross,
          cstyle.min_height,
          cstyle.max_height,
          avail_cross,
        )
        (cm_val, cc_val)
      }
    }

    final_main.push(clamped_m)
    final_cross.push(c_size)
    occupied_main = occupied_main + clamped_m + margin_mains[k]
  }

  let leftover = max_f32((0.0 : Float), container_main - occupied_main)
  let (start_offset, extra_step) = match justify {
    @ui_protocol.Justify::Start => ((0.0 : Float), (0.0 : Float))
    @ui_protocol.Justify::Center => (leftover * (0.5 : Float), (0.0 : Float))
    @ui_protocol.Justify::End => (leftover, (0.0 : Float))
    @ui_protocol.Justify::SpaceBetween =>
      if n > 1 {
        ((0.0 : Float), leftover / Float::from_int(n - 1))
      } else {
        ((0.0 : Float), (0.0 : Float))
      }
    @ui_protocol.Justify::SpaceAround => {
      let step = leftover / Float::from_int(n)
      (step * (0.5 : Float), step)
    }
    @ui_protocol.Justify::SpaceEvenly => {
      let step = leftover / Float::from_int(n + 1)
      (step, step)
    }
  }

  let mut cursor = start_offset
  for k in 0..<n {
    let i = start_idx + k
    let cslot = children[i]
    let cstyle = self.layout_style[cslot]
    let cm = resolve_margin(cstyle)
    let eff_align = resolve_child_align(align, cstyle)
    let avail_cross = match dir {
      @ui_protocol.Direction::Column =>
        max_f32((0.0 : Float), line_cross_size - cm.left - cm.right)
      @ui_protocol.Direction::Row =>
        max_f32((0.0 : Float), line_cross_size - cm.top - cm.bottom)
    }
    let cross_offset = match eff_align {
      @ui_protocol.Align::Start | @ui_protocol.Align::Stretch => (0.0 : Float)
      @ui_protocol.Align::Center =>
        max_f32((0.0 : Float), (avail_cross - final_cross[k]) * (0.5 : Float))
      @ui_protocol.Align::End =>
        max_f32((0.0 : Float), avail_cross - final_cross[k])
    }
    match dir {
      @ui_protocol.Direction::Column => {
        if (self.node_flags[cslot] & NODE_FLAG_OFFSCREEN_DEFERRED) != 0U {
          self.layout_rect[cslot] = {
            x: origin_x + cm.left + cross_offset,
            y: origin_y + cursor + cm.top,
            width: final_cross[k],
            height: final_main[k],
          }
        } else {
          let ext_fixed = final_cross[k] > (0.0 : Float) &&
            final_main[k] > (0.0 : Float) &&
            cstyle.height is Some(@ui_protocol.Size::Px(_)) &&
            (
              cstyle.width is Some(@ui_protocol.Size::Px(_)) ||
              (
                line_cross_size > (0.0 : Float) &&
                (
                  cstyle.width is Some(@ui_protocol.Size::Fill) ||
                  (
                    (
                      cstyle.width is None ||
                      cstyle.width is Some(@ui_protocol.Size::Auto)
                    ) &&
                    eff_align == @ui_protocol.Align::Stretch
                  )
                )
              )
            )
          self.layout_slot_ex(
            cslot,
            origin_x + cm.left + cross_offset,
            origin_y + cursor + cm.top,
            final_cross[k],
            final_main[k],
            ext_fixed,
          )
        }
        cursor = cursor + cm.top + final_main[k] + cm.bottom + gap + extra_step
      }
      @ui_protocol.Direction::Row => {
        let ext_fixed = final_main[k] > (0.0 : Float) &&
          final_cross[k] > (0.0 : Float) &&
          (
            cstyle.width is Some(@ui_protocol.Size::Px(_)) ||
            (
              container_main > (0.0 : Float) &&
              cstyle.width is Some(@ui_protocol.Size::Fill)
            )
          ) &&
          cstyle.height is Some(@ui_protocol.Size::Px(_))
        self.layout_slot_ex(
          cslot,
          origin_x + cursor + cm.left,
          origin_y + cm.top + cross_offset,
          final_main[k],
          final_cross[k],
          ext_fixed,
        )
        cursor = cursor + cm.left + final_main[k] + cm.right + gap + extra_step
      }
    }
  }
}

///|
fn NodeArena::collect_in_flow_child_bounds(
  self : NodeArena,
  slot : Int32,
  max_r : Ref[Float],
  max_b : Ref[Float],
  found : Ref[Bool],
) -> Unit {
  let mut cur = self.first_child[slot]
  while cur != -1 {
    if self.alive[cur] &&
      !is_display_none(self.layout_style[cur]) &&
      !self.slot_a11y_hidden(cur) {
      if self.node_kind[cur] == @ui_protocol.NodeKind::Group {
        self.collect_in_flow_child_bounds(cur, max_r, max_b, found)
      } else if !is_out_of_flow_position(self.layout_style[cur]) {
        let cr = self.layout_rect[cur]
        let r_edge = cr.x + cr.width
        let b_edge = cr.y + cr.height
        if !found.val || r_edge > max_r.val {
          max_r.val = r_edge
        }
        if !found.val || b_edge > max_b.val {
          max_b.val = b_edge
        }
        found.val = true
      }
    }
    cur = self.next_sibling[cur]
  }
}

///|
fn NodeArena::compute_container_overflow(
  self : NodeArena,
  slot : Int32,
  x : Float,
  y : Float,
  width : Float,
  height : Float,
  pad : @ui_protocol.Edge,
) -> Unit {
  if self.node_kind[slot] == @ui_protocol.NodeKind::Scroll ||
    self.node_kind[slot] == @ui_protocol.NodeKind::Group ||
    width <= (1.0 : Float) ||
    height <= (1.0 : Float) {
    return
  }
  let max_r : Ref[Float] = Ref(x)
  let max_b : Ref[Float] = Ref(y)
  let found : Ref[Bool] = Ref(false)
  self.collect_in_flow_child_bounds(slot, max_r, max_b, found)
  if !found.val {
    return
  }
  let limit_r = if x + width - pad.right > x {
    x + width - pad.right
  } else {
    x + width
  }
  let limit_b = if y + height - pad.bottom > y {
    y + height - pad.bottom
  } else {
    y + height
  }
  self.overflow_right[slot] = max_f32((0.0 : Float), max_r.val - limit_r)
  self.overflow_bottom[slot] = max_f32((0.0 : Float), max_b.val - limit_b)
}

///|
/// Place `slot` at `(x, y)` with assigned `(width, height)` and lay out all descendants.
fn NodeArena::layout_slot(
  self : NodeArena,
  slot : Int32,
  x : Float,
  y : Float,
  width : Float,
  height : Float,
) -> Unit {
  self.layout_slot_ex(slot, x, y, width, height, false)
}

///|
fn NodeArena::layout_slot_ex(
  self : NodeArena,
  slot : Int32,
  x : Float,
  y : Float,
  width : Float,
  height : Float,
  size_externally_fixed : Bool,
) -> Unit {
  if slot < 0 || !self.alive[slot] {
    return
  }
  self.overflow_right[slot] = (0.0 : Float)
  self.overflow_bottom[slot] = (0.0 : Float)
  self.last_layout_count = self.last_layout_count + 1
  self.layout_rect[slot] = { x, y, width, height, }
  if (
      size_externally_fixed &&
      self.node_kind[slot] != @ui_protocol.NodeKind::Group &&
      width > (0.0 : Float) &&
      height > (0.0 : Float)
    ) ||
    self.is_tight_eligible(slot) {
    self.node_flags[slot] = self.node_flags[slot] | NODE_FLAG_TIGHT
  } else {
    self.node_flags[slot] = self.node_flags[slot] & NODE_FLAG_TIGHT.lnot()
  }
  if self.first_child[slot] == -1 {
    return
  }
  let style = self.layout_style[slot]
  if is_display_none(style) {
    self.layout_rect[slot] = {
      x,
      y,
      width: (0.0 : Float),
      height: (0.0 : Float),
    }
    return
  }
  let pad = resolve_padding(style)
  let fixed_sb_gutter : Float = if self.node_kind[slot] ==
    @ui_protocol.NodeKind::Scroll &&
    style.scrollbar_mode == Some(@ui_protocol.ScrollbarMode::Fixed) {
    (12.0 : Float)
  } else {
    (0.0 : Float)
  }
  let content_x = x + pad.left
  let content_y = y + pad.top
  let content_w = max_f32(
    (0.0 : Float),
    width - pad.left - pad.right - fixed_sb_gutter,
  )
  let content_h = max_f32((0.0 : Float), height - pad.top - pad.bottom)

  if resolve_display(style) == @ui_protocol.DisplayMode::Grid {
    self.layout_grid_children(slot, content_x, content_y, content_w, content_h)
    self.compute_container_overflow(slot, x, y, width, height, pad)
    self.layout_overlay_children(slot, x, y, width, height)
    return
  }

  let dir = resolve_direction(style)
  let gap = resolve_gap(style)
  let cross_gap = resolve_cross_gap(style)
  let align = resolve_align(style)
  let justify = resolve_justify(style)
  let wrap = resolve_flex_wrap(style)

  let is_scroll_cull = self.node_kind[slot] == @ui_protocol.NodeKind::Scroll &&
    dir == @ui_protocol.Direction::Column &&
    wrap == @ui_protocol.FlexWrap::NoWrap &&
    justify == @ui_protocol.Justify::Start &&
    height > (0.0 : Float)
  let scroll_vis_min : Float = Float::from_double(self.scroll_y[slot]) - height
  let scroll_vis_max : Float = Float::from_double(self.scroll_y[slot]) +
    height * (2.0 : Float)

  let children : Array[Int32] = []
  let child_w : Array[Float] = []
  let child_h : Array[Float] = []
  self.collect_flow_children(slot, children)
  let mut est_y : Float = 0.0
  for cur in children {
    let cstyle = self.layout_style[cur]
    let cm = resolve_margin(cstyle)
    let mut deferred_measure = false
    if is_scroll_cull {
      match cstyle.height {
        Some(@ui_protocol.Size::Px(fh)) => {
          let band_top = est_y + cm.top
          let band_bot = band_top + fh
          if band_bot < scroll_vis_min || band_top > scroll_vis_max {
            let cw = match cstyle.width {
              Some(@ui_protocol.Size::Px(fw)) => fw
              Some(@ui_protocol.Size::Fill) =>
                max_f32((0.0 : Float), content_w - cm.left - cm.right)
              _ => (0.0 : Float)
            }
            if cstyle.width is Some(@ui_protocol.Size::Px(_)) ||
              cstyle.width is Some(@ui_protocol.Size::Fill) {
              child_w.push(cw)
              child_h.push(fh)
              self.node_flags[cur] = self.node_flags[cur] |
                NODE_FLAG_OFFSCREEN_DEFERRED
              est_y = est_y + cm.top + fh + cm.bottom + gap
              deferred_measure = true
            }
          }
        }
        _ => ()
      }
    }
    if !deferred_measure {
      self.node_flags[cur] = self.node_flags[cur] &
        NODE_FLAG_OFFSCREEN_DEFERRED.lnot()
      let (mw, mh) = self.measure_slot(cur, content_w, content_h)
      child_w.push(mw)
      child_h.push(mh)
      est_y = est_y + cm.top + mh + cm.bottom + gap
    }
  }

  let n = children.length()
  if n == 0 {
    self.layout_overlay_children(slot, x, y, width, height)
    return
  }

  let container_main = match dir {
    @ui_protocol.Direction::Column => content_h
    @ui_protocol.Direction::Row => content_w
  }
  let container_cross = match dir {
    @ui_protocol.Direction::Column => content_w
    @ui_protocol.Direction::Row => content_h
  }

  if wrap == @ui_protocol.FlexWrap::NoWrap {
    self.layout_flex_line(
      dir, gap, align, justify, content_x, content_y, container_main, container_cross,
      children, child_w, child_h, 0, n,
    )
    self.compute_container_overflow(slot, x, y, width, height, pad)
    self.layout_overlay_children(slot, x, y, width, height)
    return
  }

  // Multi-line FlexWrap::Wrap partitioning.
  let lines : Array[(Int32, Int32, Float)] = []
  let mut line_start = 0
  let mut line_main : Float = 0.0
  let mut line_cross : Float = 0.0

  for i in 0..<n {
    let cm = resolve_margin(self.layout_style[children[i]])
    let (im, ic) = match dir {
      @ui_protocol.Direction::Row =>
        (child_w[i] + cm.left + cm.right, child_h[i] + cm.top + cm.bottom)
      @ui_protocol.Direction::Column =>
        (child_h[i] + cm.top + cm.bottom, child_w[i] + cm.left + cm.right)
    }
    let next_main = if i == line_start { im } else { line_main + gap + im }
    if i > line_start &&
      container_main > (0.0 : Float) &&
      next_main > container_main + (0.01 : Float) {
      lines.push((line_start, i, line_cross))
      line_start = i
      line_main = im
      line_cross = ic
    } else {
      line_main = next_main
      if ic > line_cross {
        line_cross = ic
      }
    }
  }
  if line_start < n {
    lines.push((line_start, n, line_cross))
  }

  let mut cross_cursor : Float = 0.0
  for line in lines {
    let (ls, le, lcross) = line
    let (ox, oy) = match dir {
      @ui_protocol.Direction::Row => (content_x, content_y + cross_cursor)
      @ui_protocol.Direction::Column => (content_x + cross_cursor, content_y)
    }
    self.layout_flex_line(
      dir, gap, align, justify, ox, oy, container_main, lcross, children, child_w,
      child_h, ls, le,
    )
    cross_cursor = cross_cursor + lcross + cross_gap
  }
  self.compute_container_overflow(slot, x, y, width, height, pad)
  self.layout_overlay_children(slot, x, y, width, height)
}

///|
fn NodeArena::snapshot_flip_rects(self : NodeArena) -> Map[Int32, Rect] {
  let out : Map[Int32, Rect] = Map([])
  if self.animate_layout_slots.length() == 0 {
    return out
  }
  self.animate_layout_slots.each(fn(slot, enabled) {
    if enabled && slot >= 0 && slot < self.alive.length() && self.alive[slot] {
      let r = self.layout_rect[slot]
      if r.width > (0.0 : Float) && r.height > (0.0 : Float) {
        out[slot] = r
      }
    }
  })
  out
}

///|
fn NodeArena::launch_flip_for_slot(
  self : NodeArena,
  slot : Int32,
  old_r : Rect,
  new_r : Rect,
  vx~ : Float = 0.0,
  vy~ : Float = 0.0,
) -> Unit {
  if new_r.width <= (0.01 : Float) || new_r.height <= (0.01 : Float) {
    return
  }
  let dx = old_r.x - new_r.x
  let dy = old_r.y - new_r.y
  let sx = old_r.width / new_r.width
  let sy = old_r.height / new_r.height
  let moved = abs_f32(dx) > (0.25 : Float) ||
    abs_f32(dy) > (0.25 : Float) ||
    abs_f32(sx - (1.0 : Float)) > (0.005 : Float) ||
    abs_f32(sy - (1.0 : Float)) > (0.005 : Float)
  if !moved {
    return
  }
  let cur = self.transform[slot]
  let start_tx = cur.tx + dx
  let start_ty = cur.ty + dy
  let cfg = match self.transition_cfg[slot] {
    @ui_protocol.Transition::Instant =>
      @ui_protocol.Transition::spring_duration(duration_s=0.32, bounce=0.14)
    other => other
  }
  let delay = self.transition_delay_ms[slot]
  let gen = self.generations[slot]
  self.transform[slot] = {
    tx: start_tx,
    ty: start_ty,
    sx,
    sy,
    rotation: cur.rotation,
  }
  let _ = self.animations.upsert_with_velocity(
    slot,
    gen,
    ANIM_PROP_TX,
    start_tx,
    0.0,
    cfg,
    initial_velocity=vx,
    delay_ms=delay,
  )
  let _ = self.animations.upsert_with_velocity(
    slot,
    gen,
    ANIM_PROP_TY,
    start_ty,
    0.0,
    cfg,
    initial_velocity=vy,
    delay_ms=delay,
  )
  if abs_f32(sx - (1.0 : Float)) > (0.005 : Float) {
    let _ = self.animations.upsert_with_velocity(
      slot,
      gen,
      ANIM_PROP_SX,
      sx,
      1.0,
      cfg,
      delay_ms=delay,
    )
  }
  if abs_f32(sy - (1.0 : Float)) > (0.005 : Float) {
    let _ = self.animations.upsert_with_velocity(
      slot,
      gen,
      ANIM_PROP_SY,
      sy,
      1.0,
      cfg,
      delay_ms=delay,
    )
  }
  self.mark_dirty(
    slot,
    DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT | DIRTY_ANIMATION,
  )
}

///|
fn NodeArena::apply_flip_animations(
  self : NodeArena,
  old_rects : Map[Int32, Rect],
) -> Unit {
  if old_rects.length() > 0 {
    old_rects.each(fn(slot, old_r) {
      if slot >= 0 && slot < self.alive.length() && self.alive[slot] {
        let new_r = self.layout_rect[slot]
        self.launch_flip_for_slot(slot, old_r, new_r)
      }
    })
  }
  if self.shared_ids.length() > 0 && self.shared_element_registry.length() > 0 {
    let consumed : Array[String] = []
    self.shared_ids.each(fn(slot, sid) {
      if slot >= 0 &&
        slot < self.alive.length() &&
        self.alive[slot] &&
        self.shared_element_registry.get(sid) is Some(rec) {
        let new_r = self.layout_rect[slot]
        if new_r.width > (0.0 : Float) && new_r.height > (0.0 : Float) {
          self.launch_flip_for_slot(slot, rec.rect, new_r, vx=rec.vx, vy=rec.vy)
          consumed.push(sid)
        }
      }
    })
    for sid in consumed {
      self.shared_element_registry.remove(sid)
    }
  }
  // Expire unconsumed shared element snapshots older than 1 layout epoch.
  if self.shared_element_registry.length() > 0 {
    let stale : Array[String] = []
    self.shared_element_registry.each(fn(sid, rec) {
      if self.layout_epoch - rec.epoch > 1 {
        stale.push(sid)
      }
    })
    for sid in stale {
      self.shared_element_registry.remove(sid)
    }
  }
}

///|
/// Run Flexbox / 2D Grid layout starting at `root_slot` within the given viewport bounds.
pub fn NodeArena::compute_layout(
  self : NodeArena,
  viewport_width : Float,
  viewport_height : Float,
) -> Unit {
  self.layout_epoch = self.layout_epoch + 1
  let old_flip_rects = self.snapshot_flip_rects()
  self.last_viewport_w = viewport_width
  self.last_viewport_h = viewport_height
  self.last_layout_count = 0
  for q in self.tight_dirty {
    if q >= 0 && q < self.node_flags.length() {
      self.node_flags[q] = self.node_flags[q] & NODE_FLAG_IN_TIGHT_QUEUE.lnot()
    }
  }
  self.tight_dirty.clear()
  if self.root_slot == -1 || !self.alive[self.root_slot] {
    return
  }
  let root = self.root_slot
  let rstyle = self.layout_style[root]
  let (mw, mh) = self.measure_slot(root, viewport_width, viewport_height)
  let root_w = clamp_min_max(
    match rstyle.width {
      Some(@ui_protocol.Size::Px(px)) => px
      Some(@ui_protocol.Size::Fill) => viewport_width
      Some(@ui_protocol.Size::Auto) | None => mw
    },
    rstyle.min_width,
    rstyle.max_width,
    viewport_width,
  )
  let root_h = clamp_min_max(
    match rstyle.height {
      Some(@ui_protocol.Size::Px(px)) => px
      Some(@ui_protocol.Size::Fill) => viewport_height
      Some(@ui_protocol.Size::Auto) | None => mh
    },
    rstyle.min_height,
    rstyle.max_height,
    viewport_height,
  )
  self.layout_slot(root, 0.0, 0.0, root_w, root_h)
  self.clamp_scroll_offsets_after_layout()
  self.apply_flip_animations(old_flip_rects)
}

///|
/// Re-lay out only the queued `NODE_FLAG_TIGHT` relayout boundaries in place without touching ancestors.
/// Returns the exact number of nodes laid out during this pass.
pub fn NodeArena::compute_tight_layouts(self : NodeArena) -> Int32 {
  self.last_layout_count = 0
  if self.tight_dirty.length() == 0 {
    return 0
  }
  self.layout_epoch = self.layout_epoch + 1
  let old_flip_rects = self.snapshot_flip_rects()
  let pending = self.tight_dirty.copy()
  self.tight_dirty.clear()
  for slot in pending {
    if slot >= 0 && slot < self.node_flags.length() {
      self.node_flags[slot] = self.node_flags[slot] &
        NODE_FLAG_IN_TIGHT_QUEUE.lnot()
      if self.alive[slot] {
        let r = self.layout_rect[slot]
        let keep_tight = (self.node_flags[slot] & NODE_FLAG_TIGHT) != 0U
        self.layout_slot_ex(slot, r.x, r.y, r.width, r.height, keep_tight)
      }
    }
  }
  self.clamp_scroll_offsets_after_layout()
  self.apply_flip_animations(old_flip_rects)
  self.last_layout_count
}
