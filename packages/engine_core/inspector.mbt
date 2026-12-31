///|
/// Computed CSS-style box model geometry for an inspected retained node.
#derive(Eq, Debug)
pub(all) struct BoxModelMetrics {
  content : Rect
  padding_box : Rect
  border_box : Rect
  margin_box : Rect
  padding : @ui_protocol.Edge
  margin : @ui_protocol.Edge
  border_width : Float
}

///|
/// Rich inspection snapshot of a single retained node for Kaguya Dev Inspector.
#derive(Eq, Debug)
pub(all) struct InspectedNodeInfo {
  node_id : @ui_protocol.NodeId
  slot : Int32
  kind : @ui_protocol.NodeKind
  test_id : String
  component_id : String
  instance_path : String
  box_model : BoxModelMetrics
  is_tight_boundary : Bool
  inter_state : Byte
  last_dirty_bits : UInt32
  dirty_heat : Int32
  child_count : Int32
  text_preview : String
}

///|
/// Single entry in the per-frame dirty invalidation heatmap.
#derive(Eq, Debug)
pub(all) struct DirtyHeatmapEntry {
  node_id : @ui_protocol.NodeId
  heat : Int32
  dirty_bits : UInt32
  rect : Rect
}

///|
/// Live signal & causal trace row shown in the Dev Inspector HUD panel.
#derive(Eq, Debug)
pub(all) struct InspectorSignalEntry {
  path : String
  key : String
  value_preview : String
  source_loc : String
  effects_ran : Int32
}

///|
/// 60-frame `RewindBuffer` scrubber state rendered inside the Dev Inspector HUD.
#derive(Eq, Debug)
pub(all) struct RewindScrubberState {
  total_frames : Int32
  active_index : Int32
  frame_label : String
}

///|
/// Empty default rewind scrubber state (hidden when `total_frames == 0`).
pub fn RewindScrubberState::empty() -> RewindScrubberState {
  { total_frames: 0, active_index: -1, frame_label: "", }
}

///|
/// Runtime configuration for the built-in Kaguya Dev Inspector overlay.
#derive(Eq, Debug)
pub(all) struct InspectorConfig {
  enabled : Bool
  show_box_model : Bool
  show_dirty_heatmap : Bool
  show_hud : Bool
  show_causal_panel : Bool
  show_overflow_indicators : Bool
  selected_node : @ui_protocol.NodeId?
  hovered_node : @ui_protocol.NodeId?
  reactive_summary : String
  signal_entries : Array[InspectorSignalEntry]
  rewind : RewindScrubberState
}

///|
/// Default disabled Dev Inspector configuration (zero visual overhead).
pub fn InspectorConfig::default() -> InspectorConfig {
  {
    enabled: false,
    show_box_model: true,
    show_dirty_heatmap: true,
    show_hud: true,
    show_causal_panel: true,
    show_overflow_indicators: true,
    selected_node: None,
    hovered_node: None,
    reactive_summary: "",
    signal_entries: [],
    rewind: RewindScrubberState::empty(),
  }
}

///|
/// Convenience constructor for an active Dev Inspector configuration.
pub fn InspectorConfig::active(
  show_box_model~ : Bool = true,
  show_dirty_heatmap~ : Bool = true,
  show_hud~ : Bool = true,
  show_causal_panel~ : Bool = true,
  show_overflow_indicators~ : Bool = true,
  selected_node~ : @ui_protocol.NodeId? = None,
  hovered_node~ : @ui_protocol.NodeId? = None,
  reactive_summary~ : String = "",
  signal_entries~ : Array[InspectorSignalEntry] = [],
  rewind~ : RewindScrubberState = RewindScrubberState::empty(),
) -> InspectorConfig {
  {
    enabled: true,
    show_box_model,
    show_dirty_heatmap,
    show_hud,
    show_causal_panel,
    show_overflow_indicators,
    selected_node,
    hovered_node,
    reactive_summary,
    signal_entries,
    rewind,
  }
}

///|
/// Format a `DIRTY_*` bitmask into a human-readable pipe-delimited label.
pub fn format_dirty_mask(mask : UInt32) -> String {
  if mask == DIRTY_NONE {
    return "CLEAN"
  }
  let parts : Array[String] = []
  if (mask & DIRTY_LAYOUT) != DIRTY_NONE {
    parts.push("LAYOUT")
  }
  if (mask & DIRTY_TEXT) != DIRTY_NONE {
    parts.push("TEXT")
  }
  if (mask & DIRTY_TEXT_WRAP) != DIRTY_NONE {
    parts.push("WRAP")
  }
  if (mask & DIRTY_PAINT) != DIRTY_NONE {
    parts.push("PAINT")
  }
  if (mask & DIRTY_TRANSFORM) != DIRTY_NONE {
    parts.push("XFORM")
  }
  if (mask & DIRTY_SCROLL) != DIRTY_NONE {
    parts.push("SCROLL")
  }
  if (mask & DIRTY_ANIMATION) != DIRTY_NONE {
    parts.push("ANIM")
  }
  if (mask & DIRTY_HIT_TEST) != DIRTY_NONE {
    parts.push("HIT")
  }
  let sb = StringBuilder(capacity=48)
  for i in 0..<parts.length() {
    if i > 0 {
      sb.write_char('|')
    }
    sb.write_string(parts[i])
  }
  sb.to_string()
}

///|
fn NodeArena::slot_screen_rect(self : NodeArena, slot : Int32) -> Rect {
  let r = self.layout_rect[slot]
  let mut ox : Float = self.transform[slot].tx
  let mut oy : Float = self.transform[slot].ty
  if self.layout_style[slot].position != Some(@ui_protocol.PositionMode::Fixed) {
    let mut cur = self.parent[slot]
    while cur != -1 && self.alive[cur] {
      ox = ox + self.transform[cur].tx - Float::from_double(self.scroll_x[cur])
      oy = oy + self.transform[cur].ty - Float::from_double(self.scroll_y[cur])
      if self.layout_style[cur].position ==
        Some(@ui_protocol.PositionMode::Fixed) {
        break
      }
      cur = self.parent[cur]
    }
  }
  { x: r.x + ox, y: r.y + oy, width: r.width, height: r.height, }
}

///|
fn NodeArena::box_model_for_slot(
  self : NodeArena,
  slot : Int32,
) -> BoxModelMetrics {
  let border_box = self.slot_screen_rect(slot)
  let lstyle = self.layout_style[slot]
  let vstyle = self.visual_style[slot]
  let padding = match lstyle.padding {
    Some(p) => p
    None => @ui_protocol.Edge::all(0.0)
  }
  let margin = match lstyle.margin {
    Some(m) => m
    None => @ui_protocol.Edge::all(0.0)
  }
  let bw = match vstyle.border_width {
    Some(w) => if w > (0.0 : Float) { w } else { (0.0 : Float) }
    None => (0.0 : Float)
  }
  let pad_x = border_box.x + bw
  let pad_y = border_box.y + bw
  let pad_w = max_f32((0.0 : Float), border_box.width - bw * (2.0 : Float))
  let pad_h = max_f32((0.0 : Float), border_box.height - bw * (2.0 : Float))
  let padding_box : Rect = { x: pad_x, y: pad_y, width: pad_w, height: pad_h, }
  let content_x = pad_x + padding.left
  let content_y = pad_y + padding.top
  let content_w = max_f32((0.0 : Float), pad_w - padding.left - padding.right)
  let content_h = max_f32((0.0 : Float), pad_h - padding.top - padding.bottom)
  let content : Rect = {
    x: content_x,
    y: content_y,
    width: content_w,
    height: content_h,
  }
  let margin_box : Rect = {
    x: border_box.x - margin.left,
    y: border_box.y - margin.top,
    width: border_box.width + margin.left + margin.right,
    height: border_box.height + margin.top + margin.bottom,
  }
  {
    content,
    padding_box,
    border_box,
    margin_box,
    padding,
    margin,
    border_width: bw,
  }
}

///|
/// Compute the box model geometry (`margin` / `border` / `padding` / `content`) for `id`.
pub fn NodeArena::box_model_of(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> BoxModelMetrics? {
  self.slot_of(id).map(fn(slot) { self.box_model_for_slot(slot) })
}

///|
fn NodeArena::inspect_slot(self : NodeArena, slot : Int32) -> InspectedNodeInfo {
  let mut child_count = 0
  let mut c = self.first_child[slot]
  while c != -1 {
    child_count = child_count + 1
    c = self.next_sibling[c]
  }
  let raw_text = self.text_content[slot]
  let text_preview = if raw_text.length() > 32 {
    raw_text[:32].to_owned() + "..."
  } else {
    raw_text
  }
  {
    node_id: @ui_protocol.NodeId::new(self.slot_to_id[slot]),
    slot,
    kind: self.node_kind[slot],
    test_id: self.test_id[slot],
    component_id: self.component_id[slot],
    instance_path: self.instance_path[slot],
    box_model: self.box_model_for_slot(slot),
    is_tight_boundary: (self.node_flags[slot] & NODE_FLAG_TIGHT) != 0U,
    inter_state: self.inter_state[slot],
    last_dirty_bits: self.last_dirty_bits[slot],
    dirty_heat: self.dirty_heat[slot],
    child_count,
    text_preview,
  }
}

///|
/// Read the current retained `LayoutStyle` of `id`, if alive.
pub fn NodeArena::layout_style_of(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> @ui_protocol.LayoutStyle? {
  self.slot_of(id).map(fn(slot) { self.layout_style[slot] })
}

///|
/// Live-tweak layout/visual style properties on a retained node directly from the Dev Inspector
/// without rebuilding the component tree. Returns `true` when `id` is live and updated.
pub fn NodeArena::tweak_node_style(
  self : NodeArena,
  id : @ui_protocol.NodeId,
  gap? : Float,
  padding? : @ui_protocol.Edge,
  radius? : Float,
  bg_color? : @ui_protocol.Color,
  border_width? : Float,
  border_color? : @ui_protocol.Color,
  opacity? : Float,
) -> Bool {
  let slot = match self.slot_of(id) {
    Some(s) => s
    None => return false
  }
  let mut layout_changed = false
  let mut paint_changed = false
  let mut lstyle = self.layout_style[slot]
  if gap is Some(g) {
    let clamped = if g < (0.0 : Float) { (0.0 : Float) } else { g }
    lstyle = { ..lstyle, gap: Some(clamped), }
    layout_changed = true
  }
  if padding is Some(p) {
    lstyle = { ..lstyle, padding: Some(p), }
    layout_changed = true
  }
  if layout_changed {
    self.layout_style[slot] = lstyle
    self.mark_dirty(slot, DIRTY_LAYOUT | DIRTY_PAINT | DIRTY_HIT_TEST)
  }
  let mut vstyle = self.visual_style[slot]
  if radius is Some(r) {
    let clamped = if r < (0.0 : Float) { (0.0 : Float) } else { r }
    vstyle = { ..vstyle, radius: Some(clamped), }
    paint_changed = true
  }
  if bg_color is Some(c) {
    vstyle = { ..vstyle, bg_color: Some(c), }
    paint_changed = true
  }
  if border_width is Some(bw) {
    let clamped = if bw < (0.0 : Float) { (0.0 : Float) } else { bw }
    vstyle = { ..vstyle, border_width: Some(clamped), }
    paint_changed = true
  }
  if border_color is Some(bc) {
    vstyle = { ..vstyle, border_color: Some(bc), }
    paint_changed = true
  }
  if opacity is Some(op) {
    let clamped = clamp_f32(op, 0.0, 1.0)
    vstyle = { ..vstyle, opacity: Some(clamped), }
    paint_changed = true
  }
  if paint_changed {
    self.visual_style[slot] = vstyle
    self.mark_dirty(slot, DIRTY_PAINT)
  }
  layout_changed || paint_changed
}

///|
fn format_f32_mbt(v : Float) -> String {
  let scaled = (v.to_double() * 10.0 +
  (if v >= (0.0 : Float) { 0.5 } else { -0.5 })).to_int()
  let whole = scaled / 10
  let frac = (scaled % 10).abs()
  "\{whole}.\{frac}"
}

///|
fn format_color_mbt(c : @ui_protocol.Color) -> String {
  let digits = "0123456789ABCDEF"
  let d_chars : Array[Char] = []
  for ch in digits {
    d_chars.push(ch)
  }
  let hex2 = fn(b : Byte) -> String {
    let v = b.to_int()
    let sb = StringBuilder()
    sb.write_char(d_chars[(v >> 4) & 0xF])
    sb.write_char(d_chars[v & 0xF])
    sb.to_string()
  }
  if c.a == b'\xFF' {
    "@ui_protocol.Color::hex(0x\{hex2(c.r)}\{hex2(c.g)}\{hex2(c.b)}U)"
  } else {
    let alpha = c.a.to_int().to_double() / 255.0
    let a_str = format_f32_mbt(Float::from_double(alpha))
    "@ui_protocol.Color::rgba(\{c.r.to_int()}, \{c.g.to_int()}, \{c.b.to_int()}, \{a_str})"
  }
}

///|
/// Export the inspected node's current retained layout and visual properties as a copy-pasteable
/// MoonBit `@ui_dsl.Style::of([...])` snippet (reflecting any live Inspector tweaks).
pub fn NodeArena::export_node_style_mbt(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> String? {
  let slot = match self.slot_of(id) {
    Some(s) => s
    None => return None
  }
  let lstyle = self.layout_style[slot]
  let vstyle = self.visual_style[slot]
  let entries : Array[String] = []
  if lstyle.gap is Some(g) && g > (0.0 : Float) {
    entries.push("@ui_dsl.gap(\{format_f32_mbt(g)})")
  }
  if lstyle.padding is Some(p) {
    if p.top > (0.0 : Float) ||
      p.right > (0.0 : Float) ||
      p.bottom > (0.0 : Float) ||
      p.left > (0.0 : Float) {
      if p.top == p.right && p.top == p.bottom && p.top == p.left {
        entries.push("@ui_dsl.pad(\{format_f32_mbt(p.top)})")
      } else if p.top == p.bottom && p.left == p.right {
        entries.push(
          "@ui_dsl.pad_xy(\{format_f32_mbt(p.left)}, \{format_f32_mbt(p.top)})",
        )
      } else {
        entries.push(
          "@ui_dsl.pad_edge(@ui_protocol.Edge::only(top=\{format_f32_mbt(p.top)}, right=\{format_f32_mbt(p.right)}, bottom=\{format_f32_mbt(p.bottom)}, left=\{format_f32_mbt(p.left)}))",
        )
      }
    }
  }
  if lstyle.width is Some(w) {
    match w {
      @ui_protocol.Size::Px(px) =>
        entries.push("@ui_dsl.w(\{format_f32_mbt(px)})")
      @ui_protocol.Size::Fill => entries.push("@ui_dsl.w_fill()")
      _ => ()
    }
  }
  if lstyle.height is Some(h) {
    match h {
      @ui_protocol.Size::Px(px) =>
        entries.push("@ui_dsl.h(\{format_f32_mbt(px)})")
      @ui_protocol.Size::Fill => entries.push("@ui_dsl.h_fill()")
      _ => ()
    }
  }
  if vstyle.bg_color is Some(bg) {
    entries.push("@ui_dsl.bg(\{format_color_mbt(bg)})")
  }
  if vstyle.radius is Some(r) && r > (0.0 : Float) {
    entries.push("@ui_dsl.radius(\{format_f32_mbt(r)})")
  }
  match (vstyle.border_width, vstyle.border_color) {
    (Some(bw), Some(bc)) if bw > (0.0 : Float) =>
      entries.push(
        "@ui_dsl.border(\{format_f32_mbt(bw)}, \{format_color_mbt(bc)})",
      )
    (Some(bw), None) if bw > (0.0 : Float) =>
      entries.push("@ui_dsl.border_width(\{format_f32_mbt(bw)})")
    (None, Some(bc)) =>
      entries.push("@ui_dsl.border_color(\{format_color_mbt(bc)})")
    _ => ()
  }
  if vstyle.opacity is Some(op) && op < (0.999 : Float) {
    entries.push("@ui_dsl.opacity(\{format_f32_mbt(op)})")
  }
  if entries.length() == 0 {
    return Some("@ui_dsl.Style::empty()")
  }
  let sb = StringBuilder()
  sb.write_string("@ui_dsl.Style::of([\n")
  for e in entries {
    sb.write_string("  ")
    sb.write_string(e)
    sb.write_string(",\n")
  }
  sb.write_string("])")
  Some(sb.to_string())
}

///|
/// Inspect a retained node by protocol `NodeId`.
pub fn NodeArena::inspect_node(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> InspectedNodeInfo? {
  self.slot_of(id).map(fn(slot) { self.inspect_slot(slot) })
}

///|
/// Pick and inspect the topmost visible retained node covering viewport point `(x, y)`.
pub fn NodeArena::inspect_pick(
  self : NodeArena,
  x : Float,
  y : Float,
) -> InspectedNodeInfo? {
  self.hit_test_top_slot(x, y).map(fn(slot) { self.inspect_slot(slot) })
}

///|
/// Return all currently hot (recently dirtied) retained nodes for dirty-bit heatmap visualization.
pub fn NodeArena::dirty_heatmap_entries(
  self : NodeArena,
) -> Array[DirtyHeatmapEntry] {
  let out : Array[DirtyHeatmapEntry] = []
  for slot in 0..<self.alive.length() {
    if !self.alive[slot] {
      continue
    }
    let heat = self.dirty_heat[slot]
    if heat <= 0 || self.node_kind[slot] == @ui_protocol.NodeKind::Group {
      continue
    }
    out.push({
      node_id: @ui_protocol.NodeId::new(self.slot_to_id[slot]),
      heat,
      dirty_bits: self.last_dirty_bits[slot],
      rect: self.slot_screen_rect(slot),
    })
  }
  out
}

///|
fn NodeArena::emit_inspector_overlay(
  self : NodeArena,
  viewport_width : Float,
  viewport_height : Float,
  cfg : InspectorConfig,
  stats : FrameStats,
  ops : Array[DisplayOp],
) -> Unit {
  if !cfg.enabled {
    return
  }
  // 1. Dirty-bit invalidation heatmap across recently modified nodes.
  if cfg.show_dirty_heatmap {
    let entries = self.dirty_heatmap_entries()
    for entry in entries {
      if entry.rect.width <= (0.0 : Float) || entry.rect.height <= (0.0 : Float) {
        continue
      }
      let intensity = clamp_f32(
        Float::from_int(entry.heat) / (12.0 : Float),
        0.1,
        1.0,
      )
      let is_layout = (entry.dirty_bits & (DIRTY_LAYOUT | DIRTY_TEXT)) !=
        DIRTY_NONE
      let tint = if is_layout {
        @ui_protocol.Color::rgba(239, 68, 68, 0.24 * intensity.to_double())
      } else {
        @ui_protocol.Color::rgba(245, 158, 11, 0.22 * intensity.to_double())
      }
      let border = if is_layout {
        @ui_protocol.Color::rgba(239, 68, 68, 0.85 * intensity.to_double())
      } else {
        @ui_protocol.Color::rgba(245, 158, 11, 0.85 * intensity.to_double())
      }
      ops.push(
        DisplayOp::FillRoundedRect(
          rect=entry.rect,
          radius=2.0,
          color=tint,
          opacity=1.0,
        ),
      )
      ops.push(
        DisplayOp::StrokeRoundedRect(
          rect=entry.rect,
          radius=2.0,
          width=1.0,
          color=border,
          opacity=1.0,
        ),
      )
    }
  }

  // 2. Subtle hover highlight outline.
  if cfg.show_box_model && cfg.hovered_node is Some(hid) {
    if cfg.selected_node != Some(hid) {
      if self.slot_of(hid) is Some(slot) {
        let r = self.slot_screen_rect(slot)
        if r.width > (0.0 : Float) && r.height > (0.0 : Float) {
          ops.push(
            DisplayOp::StrokeRoundedRect(
              rect=r,
              radius=2.0,
              width=1.5,
              color=@ui_protocol.Color::rgba(14, 165, 233, 0.85),
              opacity=1.0,
            ),
          )
        }
      }
    }
  }

  // 3. Selected node 4-layer box model overlay (margin -> border -> padding -> content).
  let selected_info : InspectedNodeInfo? = match cfg.selected_node {
    Some(sid) => self.inspect_node(sid)
    None => None
  }
  if cfg.show_box_model && selected_info is Some(info) {
    let bm = info.box_model
    if bm.margin.top > (0.0 : Float) ||
      bm.margin.right > (0.0 : Float) ||
      bm.margin.bottom > (0.0 : Float) ||
      bm.margin.left > (0.0 : Float) {
      ops.push(
        DisplayOp::FillRoundedRect(
          rect=bm.margin_box,
          radius=0.0,
          color=@ui_protocol.Color::rgba(249, 115, 22, 0.22),
          opacity=1.0,
        ),
      )
    }
    if bm.border_width > (0.0 : Float) {
      ops.push(
        DisplayOp::FillRoundedRect(
          rect=bm.border_box,
          radius=0.0,
          color=@ui_protocol.Color::rgba(234, 179, 8, 0.26),
          opacity=1.0,
        ),
      )
    }
    if bm.padding.top > (0.0 : Float) ||
      bm.padding.right > (0.0 : Float) ||
      bm.padding.bottom > (0.0 : Float) ||
      bm.padding.left > (0.0 : Float) {
      ops.push(
        DisplayOp::FillRoundedRect(
          rect=bm.padding_box,
          radius=0.0,
          color=@ui_protocol.Color::rgba(34, 197, 94, 0.24),
          opacity=1.0,
        ),
      )
    }
    ops.push(
      DisplayOp::FillRoundedRect(
        rect=bm.content,
        radius=0.0,
        color=@ui_protocol.Color::rgba(59, 130, 246, 0.28),
        opacity=1.0,
      ),
    )
    ops.push(
      DisplayOp::StrokeRoundedRect(
        rect=bm.border_box,
        radius=0.0,
        width=1.5,
        color=@ui_protocol.Color::hex(0x2563EBU),
        opacity=1.0,
      ),
    )
  }

  // 3b. Flutter-style Dev Overflow Hazard Stripes (amber-yellow & charcoal 8px bars + pill badge).
  if cfg.show_overflow_indicators {
    let yellow = @ui_protocol.Color::hex(0xFACC15U)
    let charcoal = @ui_protocol.Color::hex(0x18181BU)
    let badge_bg = @ui_protocol.Color::rgba(24, 24, 27, 0.92)
    let badge_style : @ui_protocol.TextStyle = {
      font_size: 9.5,
      weight: @ui_protocol.FontWeight::Bold,
      color: yellow,
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
    let strip_size : Float = 8.0
    for slot in 0..<self.alive.length() {
      if !self.alive[slot] {
        continue
      }
      let kind = self.node_kind[slot]
      if kind == @ui_protocol.NodeKind::Scroll ||
        kind == @ui_protocol.NodeKind::Group {
        continue
      }
      let ov_r = self.overflow_right[slot]
      let ov_b = self.overflow_bottom[slot]
      if ov_r <= (1.5 : Float) && ov_b <= (1.5 : Float) {
        continue
      }
      // Skip hidden slots (including ancestors) and TextInput/MultilineTextInput roles.
      let mut is_hidden = false
      let mut anc = slot
      while anc != -1 && self.alive[anc] {
        if self.slot_a11y_hidden(anc) ||
          self.layout_style[anc].display == Some(@ui_protocol.DisplayMode::None) {
          is_hidden = true
          break
        }
        anc = self.parent[anc]
      }
      if is_hidden {
        continue
      }
      let is_text_input = match self.a11y_props.get(slot) {
        Some(p) =>
          match p.role {
            Some(
              @ui_protocol.A11yRole::TextInput
              | @ui_protocol.A11yRole::MultilineTextInput,
            ) => true
            _ => false
          }
        None => false
      }
      if is_text_input {
        continue
      }
      let r = self.slot_screen_rect(slot)
      if r.width <= (1.0 : Float) || r.height <= (1.0 : Float) {
        continue
      }
      if ov_r > (1.5 : Float) {
        let sw = min_f32(strip_size, r.width)
        let sx = r.x + r.width - sw
        let mut sy = r.y
        let end_y = r.y + r.height
        let mut seg_idx = 0
        while sy < end_y {
          let sh = min_f32(strip_size, end_y - sy)
          let col = if seg_idx % 2 == 0 { yellow } else { charcoal }
          ops.push(
            DisplayOp::FillRoundedRect(
              rect={ x: sx, y: sy, width: sw, height: sh, },
              radius=0.0,
              color=col,
              opacity=1.0,
            ),
          )
          sy = sy + strip_size
          seg_idx = seg_idx + 1
        }
        let px = (ov_r + (0.5 : Float)).to_int()
        let label = "OVERFLOW +\{px}px"
        let pill_w = Float::from_int(label.length()) * (6.2 : Float) +
          (10.0 : Float)
        let pill_h : Float = 16.0
        let pill_x = max_f32(
          (2.0 : Float),
          min_f32(
            sx - pill_w - (4.0 : Float),
            viewport_width - pill_w - (2.0 : Float),
          ),
        )
        let pill_y = max_f32(
          (2.0 : Float),
          min_f32(
            r.y + (r.height - pill_h) * (0.5 : Float),
            viewport_height - pill_h - (2.0 : Float),
          ),
        )
        let pill_rect : Rect = {
          x: pill_x,
          y: pill_y,
          width: pill_w,
          height: pill_h,
        }
        ops.push(
          DisplayOp::FillRoundedRect(
            rect=pill_rect,
            radius=4.0,
            color=badge_bg,
            opacity=1.0,
          ),
        )
        ops.push(
          DisplayOp::StrokeRoundedRect(
            rect=pill_rect,
            radius=4.0,
            width=1.0,
            color=yellow,
            opacity=1.0,
          ),
        )
        ops.push(
          DisplayOp::DrawText(
            x=pill_x + (5.0 : Float),
            y=pill_y + (2.0 : Float),
            content=label,
            style=badge_style,
            opacity=1.0,
            scale_x=1.0,
            scale_y=1.0,
            max_width=None,
          ),
        )
      }
      if ov_b > (1.5 : Float) {
        let sh = min_f32(strip_size, r.height)
        let sy = r.y + r.height - sh
        let mut sx = r.x
        let end_x = r.x + r.width
        let mut seg_idx = 0
        while sx < end_x {
          let sw = min_f32(strip_size, end_x - sx)
          let col = if seg_idx % 2 == 0 { yellow } else { charcoal }
          ops.push(
            DisplayOp::FillRoundedRect(
              rect={ x: sx, y: sy, width: sw, height: sh, },
              radius=0.0,
              color=col,
              opacity=1.0,
            ),
          )
          sx = sx + strip_size
          seg_idx = seg_idx + 1
        }
        let px = (ov_b + (0.5 : Float)).to_int()
        let label = "OVERFLOW +\{px}px"
        let pill_w = Float::from_int(label.length()) * (6.2 : Float) +
          (10.0 : Float)
        let pill_h : Float = 16.0
        let pill_x = max_f32(
          (2.0 : Float),
          min_f32(
            r.x + (r.width - pill_w) * (0.5 : Float),
            viewport_width - pill_w - (2.0 : Float),
          ),
        )
        let pill_y = max_f32(
          (2.0 : Float),
          min_f32(
            sy - pill_h - (4.0 : Float),
            viewport_height - pill_h - (2.0 : Float),
          ),
        )
        let pill_rect : Rect = {
          x: pill_x,
          y: pill_y,
          width: pill_w,
          height: pill_h,
        }
        ops.push(
          DisplayOp::FillRoundedRect(
            rect=pill_rect,
            radius=4.0,
            color=badge_bg,
            opacity=1.0,
          ),
        )
        ops.push(
          DisplayOp::StrokeRoundedRect(
            rect=pill_rect,
            radius=4.0,
            width=1.0,
            color=yellow,
            opacity=1.0,
          ),
        )
        ops.push(
          DisplayOp::DrawText(
            x=pill_x + (5.0 : Float),
            y=pill_y + (2.0 : Float),
            content=label,
            style=badge_style,
            opacity=1.0,
            scale_x=1.0,
            scale_y=1.0,
            max_width=None,
          ),
        )
      }
    }
  }

  // 4. Interactive Dev Inspector HUD (box model, causal signals, 60-frame Rewind scrubber).
  if cfg.show_hud {
    self.emit_inspector_hud(
      viewport_width, viewport_height, cfg, stats, selected_info, ops,
    )
  }
}

///|
fn inspector_hud_layout(
  viewport_width : Float,
  viewport_height : Float,
  cfg : InspectorConfig,
) -> (Rect, Array[(InspectorSignalEntry, Rect)], Rect?) {
  let hud_w = min_f32(
    (360.0 : Float),
    max_f32((200.0 : Float), viewport_width - (16.0 : Float)),
  )
  let base_h : Float = if cfg.reactive_summary.length() > 0 {
    112.0
  } else {
    94.0
  }
  let shown_signals = if cfg.show_causal_panel {
    let n = cfg.signal_entries.length()
    if n > 4 {
      4
    } else {
      n
    }
  } else {
    0
  }
  let sig_block_h : Float = if shown_signals > 0 {
    (18.0 : Float) + Float::from_int(shown_signals) * (18.0 : Float)
  } else {
    0.0
  }
  let rewind_h : Float = if cfg.rewind.total_frames > 0 { 36.0 } else { 0.0 }
  let hud_h = base_h + sig_block_h + rewind_h
  let hud_x = max_f32((8.0 : Float), viewport_width - hud_w - (8.0 : Float))
  let hud_y = max_f32((8.0 : Float), viewport_height - hud_h - (8.0 : Float))
  let hud_rect : Rect = { x: hud_x, y: hud_y, width: hud_w, height: hud_h, }

  let sig_rects : Array[(InspectorSignalEntry, Rect)] = []
  let mut cursor_y = hud_y + base_h
  if shown_signals > 0 {
    cursor_y = cursor_y + (16.0 : Float)
    for i in 0..<shown_signals {
      let entry = cfg.signal_entries[i]
      sig_rects.push(
        (
          entry,
          {
            x: hud_x + (10.0 : Float),
            y: cursor_y,
            width: hud_w - (20.0 : Float),
            height: 16.0,
          },
        ),
      )
      cursor_y = cursor_y + (18.0 : Float)
    }
  }
  let rewind_bar : Rect? = if cfg.rewind.total_frames > 0 {
    Some({
      x: hud_x + (10.0 : Float),
      y: hud_y + hud_h - (18.0 : Float),
      width: hud_w - (20.0 : Float),
      height: 10.0,
    })
  } else {
    None
  }
  (hud_rect, sig_rects, rewind_bar)
}

///|
fn point_in_rect(x : Float, y : Float, r : Rect) -> Bool {
  x >= r.x && x <= r.x + r.width && y >= r.y && y <= r.y + r.height
}

///|
/// Hit-test the Dev Inspector HUD `RewindBuffer` scrubber bar at `(x, y)`, returning
/// the selected historical frame index in `[0, total_frames - 1]` if hit.
pub fn inspector_hit_test_rewind_bar(
  viewport_width : Float,
  viewport_height : Float,
  cfg : InspectorConfig,
  x : Float,
  y : Float,
) -> Int32? {
  if !cfg.enabled || !cfg.show_hud || cfg.rewind.total_frames <= 0 {
    return None
  }
  let (_, _, rewind_bar) = inspector_hud_layout(
    viewport_width, viewport_height, cfg,
  )
  match rewind_bar {
    Some(bar) => {
      // Allow comfortable vertical hit tolerance around the 10px scrubber track.
      let hit_box : Rect = {
        x: bar.x,
        y: bar.y - (6.0 : Float),
        width: bar.width,
        height: bar.height + (12.0 : Float),
      }
      if !point_in_rect(x, y, hit_box) || bar.width <= (0.0 : Float) {
        return None
      }
      let ratio = (x - bar.x) / bar.width
      let clamped = if ratio < (0.0 : Float) {
        (0.0 : Float)
      } else if ratio > (1.0 : Float) {
        (1.0 : Float)
      } else {
        ratio
      }
      let max_idx = cfg.rewind.total_frames - 1
      let idx = (clamped * Float::from_int(max_idx) + (0.5 : Float)).to_int()
      Some(if idx < 0 { 0 } else if idx > max_idx { max_idx } else { idx })
    }
    None => None
  }
}

///|
/// Hit-test a live signal row in the Dev Inspector HUD causal panel at `(x, y)`.
pub fn inspector_hit_test_signal_row(
  viewport_width : Float,
  viewport_height : Float,
  cfg : InspectorConfig,
  x : Float,
  y : Float,
) -> InspectorSignalEntry? {
  if !cfg.enabled || !cfg.show_hud || !cfg.show_causal_panel {
    return None
  }
  let (_, sig_rects, _) = inspector_hud_layout(
    viewport_width, viewport_height, cfg,
  )
  for pair in sig_rects {
    let (entry, r) = pair
    if point_in_rect(x, y, r) {
      return Some(entry)
    }
  }
  None
}

///|
fn NodeArena::emit_inspector_hud(
  self : NodeArena,
  viewport_width : Float,
  viewport_height : Float,
  cfg : InspectorConfig,
  stats : FrameStats,
  selected_info : InspectedNodeInfo?,
  ops : Array[DisplayOp],
) -> Unit {
  let (hud_rect, sig_rects, rewind_bar) = inspector_hud_layout(
    viewport_width, viewport_height, cfg,
  )
  let hud_x = hud_rect.x
  let hud_y = hud_rect.y
  ops.push(
    DisplayOp::FillRoundedRect(
      rect=hud_rect,
      radius=8.0,
      color=@ui_protocol.Color::rgba(15, 23, 42, 0.92),
      opacity=1.0,
    ),
  )
  ops.push(
    DisplayOp::StrokeRoundedRect(
      rect=hud_rect,
      radius=8.0,
      width=1.0,
      color=@ui_protocol.Color::hex(0x38BDF8U),
      opacity=1.0,
    ),
  )
  let title_style : @ui_protocol.TextStyle = {
    font_size: 11.0,
    weight: @ui_protocol.FontWeight::Bold,
    color: @ui_protocol.Color::hex(0x38BDF8U),
    align: @ui_protocol.TextAlign::Left,
    monospace: true,
  }
  let line_style : @ui_protocol.TextStyle = {
    font_size: 10.0,
    weight: @ui_protocol.FontWeight::Regular,
    color: @ui_protocol.Color::hex(0xE2E8F0U),
    align: @ui_protocol.TextAlign::Left,
    monospace: true,
  }
  let muted_style : @ui_protocol.TextStyle = {
    font_size: 9.5,
    weight: @ui_protocol.FontWeight::Regular,
    color: @ui_protocol.Color::hex(0x94A3B8U),
    align: @ui_protocol.TextAlign::Left,
    monospace: true,
  }
  ops.push(
    DisplayOp::DrawText(
      x=hud_x + (10.0 : Float),
      y=hud_y + (8.0 : Float),
      content="KAGUYA DEV INSPECTOR (F12 / Ctrl+Shift+I)",
      style=title_style,
      opacity=1.0,
      scale_x=1.0,
      scale_y=1.0,
      max_width=None,
    ),
  )
  let node_line = match selected_info {
    Some(info) => {
      let tid = if info.test_id.length() > 0 { " @\{info.test_id}" } else { "" }
      let tight = if info.is_tight_boundary { " [TIGHT]" } else { "" }
      "\{kind_label(info.kind)}#\{info.node_id.value}\{tid}\{tight}"
    }
    None => "Nodes: \{self.live_count} (Alt+Click to pick)"
  }
  ops.push(
    DisplayOp::DrawText(
      x=hud_x + (10.0 : Float),
      y=hud_y + (28.0 : Float),
      content=node_line,
      style=line_style,
      opacity=1.0,
      scale_x=1.0,
      scale_y=1.0,
      max_width=None,
    ),
  )
  let box_line = match selected_info {
    Some(info) => {
      let r = info.box_model.border_box
      let dmask = format_dirty_mask(info.last_dirty_bits)
      "Box: \{r.x.to_int()},\{r.y.to_int()} \{r.width.to_int()}x\{r.height.to_int()} | Dirty: \{dmask}"
    }
    None =>
      "Frame: laid=\{stats.nodes_laid_out} vis=\{stats.visited_nodes} skip=\{stats.skipped_subtrees}"
  }
  ops.push(
    DisplayOp::DrawText(
      x=hud_x + (10.0 : Float),
      y=hud_y + (48.0 : Float),
      content=box_line,
      style=line_style,
      opacity=1.0,
      scale_x=1.0,
      scale_y=1.0,
      max_width=None,
    ),
  )
  let stats_line = "Frame: laid=\{stats.nodes_laid_out} vis=\{stats.visited_nodes} anim=\{stats.active_animations}"
  ops.push(
    DisplayOp::DrawText(
      x=hud_x + (10.0 : Float),
      y=hud_y + (68.0 : Float),
      content=stats_line,
      style=line_style,
      opacity=1.0,
      scale_x=1.0,
      scale_y=1.0,
      max_width=None,
    ),
  )
  if cfg.reactive_summary.length() > 0 {
    ops.push(
      DisplayOp::DrawText(
        x=hud_x + (10.0 : Float),
        y=hud_y + (88.0 : Float),
        content=cfg.reactive_summary,
        style=line_style,
        opacity=1.0,
        scale_x=1.0,
        scale_y=1.0,
        max_width=None,
      ),
    )
  }
  // Live Signal & Causal Graph panel rows.
  if sig_rects.length() > 0 {
    let (_, first_r) = sig_rects[0]
    ops.push(
      DisplayOp::DrawText(
        x=hud_x + (10.0 : Float),
        y=first_r.y - (14.0 : Float),
        content="SIGNALS & CAUSAL GRAPH",
        style=title_style,
        opacity=1.0,
        scale_x=1.0,
        scale_y=1.0,
        max_width=None,
      ),
    )
    for pair in sig_rects {
      let (entry, r) = pair
      ops.push(
        DisplayOp::FillRoundedRect(
          rect=r,
          radius=3.0,
          color=@ui_protocol.Color::rgba(30, 41, 59, 0.85),
          opacity=1.0,
        ),
      )
      let loc = if entry.source_loc.length() > 0 {
        " @\{entry.source_loc}"
      } else {
        ""
      }
      let txt = "\{entry.key}=\{entry.value_preview}\{loc} -> \{entry.effects_ran}eff"
      ops.push(
        DisplayOp::DrawText(
          x=r.x + (4.0 : Float),
          y=r.y + (2.0 : Float),
          content=txt,
          style=muted_style,
          opacity=1.0,
          scale_x=1.0,
          scale_y=1.0,
          max_width=None,
        ),
      )
    }
  }
  // 60-frame RewindBuffer time-travel scrubber bar.
  if rewind_bar is Some(bar) {
    let total = cfg.rewind.total_frames
    let cur = if cfg.rewind.active_index < 0 {
      total - 1
    } else if cfg.rewind.active_index >= total {
      total - 1
    } else {
      cfg.rewind.active_index
    }
    let lbl = if cfg.rewind.frame_label.length() > 0 {
      "Rewind \{cur + 1}/\{total} (\{cfg.rewind.frame_label})"
    } else {
      "Rewind \{cur + 1}/\{total}"
    }
    ops.push(
      DisplayOp::DrawText(
        x=bar.x,
        y=bar.y - (14.0 : Float),
        content=lbl,
        style=muted_style,
        opacity=1.0,
        scale_x=1.0,
        scale_y=1.0,
        max_width=None,
      ),
    )
    ops.push(
      DisplayOp::FillRoundedRect(
        rect=bar,
        radius=4.0,
        color=@ui_protocol.Color::hex(0x334155U),
        opacity=1.0,
      ),
    )
    let frac : Float = if total <= 1 {
      1.0
    } else {
      Float::from_int(cur) / Float::from_int(total - 1)
    }
    let fill_w = max_f32((6.0 : Float), bar.width * frac)
    ops.push(
      DisplayOp::FillRoundedRect(
        rect={ x: bar.x, y: bar.y, width: fill_w, height: bar.height, },
        radius=4.0,
        color=@ui_protocol.Color::hex(0x38BDF8U),
        opacity=1.0,
      ),
    )
  }
}
