///|
/// Categories of automated layout and visual defects detected by `dev_audit_layout`.
#derive(Eq, Debug)
pub(all) enum LayoutAuditIssueKind {
  TextClipped
  ZeroSizeCollapse
  OverlayOcclusion
  LowContrast
  ContainerOverflow
}

///|
/// Canonical string identifier for a `LayoutAuditIssueKind`.
pub fn LayoutAuditIssueKind::name(self : LayoutAuditIssueKind) -> String {
  match self {
    TextClipped => "text_clipped"
    ZeroSizeCollapse => "zero_size_collapse"
    OverlayOcclusion => "overlay_occlusion"
    LowContrast => "low_contrast"
    ContainerOverflow => "container_overflow"
  }
}

///|
/// Structured layout/accessibility audit finding emitted by `NodeArena::audit_layout`.
#derive(Eq, Debug)
pub(all) struct LayoutAuditIssue {
  kind : LayoutAuditIssueKind
  severity : String
  node_id : @ui_protocol.NodeId
  test_id : String
  component_id : String
  instance_path : String
  message : String
  fix_hint : String
  bounds : Rect
  contrast_ratio : Double?
}

///|
/// Serialize a `LayoutAuditIssue` to structured JSON for `dev_audit_layout` / MCP tools.
pub fn LayoutAuditIssue::to_json(self : LayoutAuditIssue) -> Json {
  let m : Map[String, Json] = Map([])
  m["kind"] = Json::string(self.kind.name())
  m["severity"] = Json::string(self.severity)
  m["node_id"] = Json::number(self.node_id.value.to_double())
  if self.test_id.length() > 0 {
    m["test_id"] = Json::string(self.test_id)
  }
  if self.component_id.length() > 0 {
    m["component_id"] = Json::string(self.component_id)
  }
  if self.instance_path.length() > 0 {
    m["instance_path"] = Json::string(self.instance_path)
  }
  m["message"] = Json::string(self.message)
  if self.fix_hint.length() > 0 {
    m["fix_hint"] = Json::string(self.fix_hint)
  }
  let b : Map[String, Json] = Map([])
  b["x"] = Json::number(self.bounds.x.to_double())
  b["y"] = Json::number(self.bounds.y.to_double())
  b["width"] = Json::number(self.bounds.width.to_double())
  b["height"] = Json::number(self.bounds.height.to_double())
  m["bounds"] = Json::object(b)
  if self.contrast_ratio is Some(cr) {
    m["contrast_ratio"] = Json::number(cr)
  }
  Json::object(m)
}

///|
fn srgb_channel_linear(byte_val : Byte) -> Double {
  let c = byte_val.to_int().to_double() / 255.0
  if c <= 0.03928 {
    c / 12.92
  } else {
    let base = (c + 0.055) / 1.055
    // Fast accurate approximation of pow(base, 2.4): base^2 * sqrt(base) ~ base^2.5;
    // use exact exp/ln via math.pow.
    @math.pow(base, 2.4)
  }
}

///|
/// Compute WCAG 2.1 relative luminance in `[0.0, 1.0]` for an RGB color.
pub fn wcag_relative_luminance(c : @ui_protocol.Color) -> Double {
  0.2126 * srgb_channel_linear(c.r) +
  0.7152 * srgb_channel_linear(c.g) +
  0.0722 * srgb_channel_linear(c.b)
}

///|
fn blend_over_opaque(
  fg : @ui_protocol.Color,
  bg : @ui_protocol.Color,
  extra_opacity : Double,
) -> @ui_protocol.Color {
  let a = fg.a.to_int().to_double() / 255.0 * extra_opacity
  let clamped = if a < 0.0 { 0.0 } else if a > 1.0 { 1.0 } else { a }
  let inv = 1.0 - clamped
  let r = (fg.r.to_int().to_double() * clamped +
  bg.r.to_int().to_double() * inv +
  0.5).to_int()
  let g = (fg.g.to_int().to_double() * clamped +
  bg.g.to_int().to_double() * inv +
  0.5).to_int()
  let b = (fg.b.to_int().to_double() * clamped +
  bg.b.to_int().to_double() * inv +
  0.5).to_int()
  @ui_protocol.Color::rgb(r, g, b)
}

///|
/// Compute WCAG 2.1 contrast ratio (`1.0`..`21.0`) between foreground and background colors.
pub fn wcag_contrast_ratio(
  fg : @ui_protocol.Color,
  bg : @ui_protocol.Color,
) -> Double {
  let l1 = wcag_relative_luminance(fg)
  let l2 = wcag_relative_luminance(bg)
  let hi = if l1 >= l2 { l1 } else { l2 }
  let lo = if l1 >= l2 { l2 } else { l1 }
  (hi + 0.05) / (lo + 0.05)
}

///|
fn NodeArena::nearest_component_meta(
  self : NodeArena,
  slot : Int32,
) -> (String, String) {
  let mut cur = slot
  while cur != -1 && self.alive[cur] {
    let cid = self.component_id[cur]
    let ip = self.instance_path[cur]
    if cid.length() > 0 || ip.length() > 0 {
      return (cid, ip)
    }
    cur = self.parent[cur]
  }
  ("", "")
}

///|
fn NodeArena::effective_bg_for_slot(
  self : NodeArena,
  slot : Int32,
  default_bg : @ui_protocol.Color,
) -> @ui_protocol.Color {
  let chain : Array[Int32] = []
  let mut cur = slot
  while cur != -1 && self.alive[cur] {
    chain.push(cur)
    cur = self.parent[cur]
  }
  let mut acc = default_bg
  let mut i = chain.length() - 1
  while i >= 0 {
    let s = chain[i]
    let op = self.visual_style[s].opacity
      .map(fn(v) { v.to_double() })
      .unwrap_or(1.0)
    if self.visual_style[s].bg_color is Some(bg) {
      acc = blend_over_opaque(bg, acc, op)
    }
    i = i - 1
  }
  acc
}

///|
fn NodeArena::effective_z_index(self : NodeArena, slot : Int32) -> Int32 {
  let mut cur = slot
  while cur != -1 && self.alive[cur] {
    if self.layout_style[cur].z_index is Some(z) && z != 0 {
      return z
    }
    cur = self.parent[cur]
  }
  0
}

///|
fn NodeArena::is_ancestor_of(
  self : NodeArena,
  maybe_anc : Int32,
  slot : Int32,
) -> Bool {
  let mut cur = slot
  while cur != -1 && self.alive[cur] {
    if cur == maybe_anc {
      return true
    }
    cur = self.parent[cur]
  }
  false
}

///|
fn rect_intersection_area(a : Rect, b : Rect) -> Double {
  let x0 = max_f32(a.x, b.x)
  let y0 = max_f32(a.y, b.y)
  let x1 = min_f32(a.x + a.width, b.x + b.width)
  let y1 = min_f32(a.y + a.height, b.y + b.height)
  if x1 <= x0 || y1 <= y0 {
    0.0
  } else {
    (x1 - x0).to_double() * (y1 - y0).to_double()
  }
}

///|
priv struct PaintBoxEntry {
  slot : Int32
  z_index : Int32
  order : Int32
  rect : Rect
}

///|
fn NodeArena::is_slot_interactive_for_audit(
  self : NodeArena,
  slot : Int32,
) -> Bool {
  if self.event_handlers[slot].length() > 0 {
    return true
  }
  if self.a11y_props.get(slot) is Some(p) {
    if p.role is Some(r) {
      match r {
        @ui_protocol.A11yRole::Button
        | @ui_protocol.A11yRole::TextInput
        | @ui_protocol.A11yRole::MultilineTextInput
        | @ui_protocol.A11yRole::CheckBox
        | @ui_protocol.A11yRole::Switch
        | @ui_protocol.A11yRole::RadioButton
        | @ui_protocol.A11yRole::Slider
        | @ui_protocol.A11yRole::Tab
        | @ui_protocol.A11yRole::ComboBox
        | @ui_protocol.A11yRole::MenuItem
        | @ui_protocol.A11yRole::Link => return true
        _ => ()
      }
    }
    if p.state_bits is Some(b) && (b & @ui_protocol.A11Y_STATE_FOCUSABLE) != 0U {
      return true
    }
  }
  false
}

///|
/// Scan the retained `NodeArena` for 5 classes of layout and visual defects:
/// 1. `TextClipped` — text overflows its own or an explicit-size ancestor's bounds;
/// 2. `ZeroSizeCollapse` — visible content/interactive node collapsed to `width <= 0` or `height <= 0`;
/// 3. `OverlayOcclusion` — an interactive control is covered by a higher-layer/later-painted non-ancestor overlay;
/// 4. `LowContrast` — text foreground/background fails WCAG 2.1 AA contrast (`4.5:1` normal / `3.0:1` large text);
/// 5. `ContainerOverflow` — in-flow children spill past a non-scrollable container's right or bottom edge.
pub fn NodeArena::audit_layout(
  self : NodeArena,
  default_bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> Array[LayoutAuditIssue] {
  let issues : Array[LayoutAuditIssue] = []
  if self.root_slot == -1 || !self.alive[self.root_slot] {
    return issues
  }

  let paint_boxes : Array[PaintBoxEntry] = []
  let interactive_entries : Array[PaintBoxEntry] = []
  let mut paint_seq = 0

  fn walk(slot : Int32, inherited_hidden : Bool) -> Unit {
    if slot < 0 || !self.alive[slot] {
      return
    }
    let hidden = inherited_hidden || self.slot_a11y_hidden(slot)
    if hidden {
      return
    }
    let kind = self.node_kind[slot]
    let nid = @ui_protocol.NodeId::new(self.slot_to_id[slot])
    let screen = self.slot_screen_rect(slot)
    let (comp_id, inst_path) = self.nearest_component_meta(slot)
    let tid = self.test_id[slot]
    let z = self.effective_z_index(slot)
    let vstyle = self.visual_style[slot]
    let opacity = vstyle.opacity.map(fn(v) { v.to_double() }).unwrap_or(1.0)
    let is_occluder = kind != @ui_protocol.NodeKind::Group &&
      opacity >= 0.4 &&
      (match vstyle.bg_color {
        Some(bg) => bg.a.to_int() >= 128
        None => false
      }) &&
      screen.width > (0.0 : Float) &&
      screen.height > (0.0 : Float)

    let entry : PaintBoxEntry = {
      slot,
      z_index: z,
      order: paint_seq,
      rect: screen,
    }
    paint_seq = paint_seq + 1
    if is_occluder {
      paint_boxes.push(entry)
    }
    if self.is_slot_interactive_for_audit(slot) &&
      screen.width > (0.0 : Float) &&
      screen.height > (0.0 : Float) {
      interactive_entries.push(entry)
    }

    // 1. ZeroSizeCollapse check (skip transparent Group and intentionally empty spacers)
    if kind != @ui_protocol.NodeKind::Group && slot != self.root_slot {
      let has_meaningful_content = (
          kind == @ui_protocol.NodeKind::Text &&
          self.text_content[slot].length() > 0
        ) ||
        kind == @ui_protocol.NodeKind::Image ||
        self.first_child[slot] != -1 ||
        self.is_slot_interactive_for_audit(slot) ||
        tid.length() > 0
      if has_meaningful_content &&
        (screen.width <= (0.0 : Float) || screen.height <= (0.0 : Float)) {
        let key_note = if tid.length() > 0 { " (key=\{tid})" } else { "" }
        issues.push({
          kind: LayoutAuditIssueKind::ZeroSizeCollapse,
          severity: "error",
          node_id: nid,
          test_id: tid,
          component_id: comp_id,
          instance_path: inst_path,
          message: "Node #\{nid.value} collapsed to \{screen.width}x\{screen.height}px",
          fix_hint: "Node #\{nid.value}\{key_note} collapsed to \{screen.width}x\{screen.height}px; add explicit min_width/min_height, flex_grow(1.0), or w_fill()/h_fill() on it or its parent container.",
          bounds: screen,
          contrast_ratio: None,
        })
      }
    }

    // 1b. ContainerOverflow check (skip Scroll, Group, TextInput/MultilineTextInput,
    // decorative clipped pointer-transparent masks like half-stars/watermarks, and collapsed boxes <= 1px)
    let is_decorative_clip_mask = vstyle.clip_overflow == Some(true) &&
      vstyle.pointer_events_none == Some(true)
    if kind != @ui_protocol.NodeKind::Scroll &&
      kind != @ui_protocol.NodeKind::Group &&
      !is_decorative_clip_mask &&
      screen.width > (1.0 : Float) &&
      screen.height > (1.0 : Float) {
      let mut is_text_input_role = false
      let mut check_anc = slot
      let mut hops = 0
      while check_anc != -1 && self.alive[check_anc] && hops < 3 {
        match self.a11y_props.get(check_anc) {
          Some(p) =>
            match p.role {
              Some(
                @ui_protocol.A11yRole::TextInput
                | @ui_protocol.A11yRole::MultilineTextInput,
              ) => {
                is_text_input_role = true
                break
              }
              _ => ()
            }
          None => ()
        }
        check_anc = self.parent[check_anc]
        hops = hops + 1
      }
      if !is_text_input_role {
        let ov_r = self.overflow_right[slot]
        let ov_b = self.overflow_bottom[slot]
        if ov_r > (1.5 : Float) || ov_b > (1.5 : Float) {
          let key_note = if tid.length() > 0 { " (key=\{tid})" } else { "" }
          issues.push({
            kind: LayoutAuditIssueKind::ContainerOverflow,
            severity: "warning",
            node_id: nid,
            test_id: tid,
            component_id: comp_id,
            instance_path: inst_path,
            message: "Container #\{nid.value} overflows by +\{ov_r}px right / +\{ov_b}px bottom",
            fix_hint: "Container #\{nid.value}\{key_note} overflows its bounds (+\{ov_r}px right, +\{ov_b}px bottom); use @ui_dsl.wrap(...), @ui_dsl.grid(auto_fit_min=...), TextOverflow::Ellipsis, or wrap inside scroll_container.",
            bounds: screen,
            contrast_ratio: None,
          })
        }
      }
    }

    // 2. TextClipped & LowContrast checks for Text nodes
    if kind == @ui_protocol.NodeKind::Text &&
      self.text_content[slot].length() > 0 {
      let content = self.text_content[slot]
      let tstyle = self.text_style[slot]
      let shaped = shape_text(
        content,
        tstyle.font_size,
        weight=tstyle.weight,
        monospace=tstyle.monospace,
      )
      let intentional_truncation = vstyle.text_overflow ==
        Some(@ui_protocol.TextOverflow::Ellipsis) ||
        vstyle.text_overflow == Some(@ui_protocol.TextOverflow::Clip)
      // Check against own rect (when non-zero) and nearest fixed/constrained non-scroll ancestor
      let mut clipped = false
      let mut clip_reason = ""
      if !intentional_truncation &&
        screen.width > (0.0 : Float) &&
        screen.height > (0.0 : Float) {
        let wrapped = self.text_cache.get_or_layout(
          content,
          tstyle,
          Some(screen.width),
        )
        if wrapped.total_width > screen.width + (2.0 : Float) ||
          wrapped.total_height > screen.height + (2.0 : Float) {
          clipped = true
          clip_reason = "text '\{content}' needs \{wrapped.total_width}x\{wrapped.total_height}px but box is \{screen.width}x\{screen.height}px"
        }
      }
      if !intentional_truncation && !clipped {
        let mut anc = self.parent[slot]
        while anc != -1 && self.alive[anc] {
          if self.node_kind[anc] == @ui_protocol.NodeKind::Scroll {
            break
          }
          if self.node_kind[anc] != @ui_protocol.NodeKind::Group {
            let lstyle = self.layout_style[anc]
            let fixed_w = lstyle.width is Some(@ui_protocol.Size::Px(_)) ||
              lstyle.max_width is Some(@ui_protocol.Size::Px(_))
            let fixed_h = lstyle.height is Some(@ui_protocol.Size::Px(_)) ||
              lstyle.max_height is Some(@ui_protocol.Size::Px(_))
            if fixed_w || fixed_h {
              let bm = self.box_model_for_slot(anc)
              let cbox = bm.content
              if fixed_w &&
                shaped.natural_width > cbox.width + (2.0 : Float) &&
                screen.x + screen.width > cbox.x + cbox.width + (2.0 : Float) {
                clipped = true
                clip_reason = "text '\{content}' overflows fixed ancestor #\{self.slot_to_id[anc]} width (\{cbox.width}px)"
                break
              }
              if fixed_h &&
                screen.y + screen.height > cbox.y + cbox.height + (2.0 : Float) {
                clipped = true
                clip_reason = "text '\{content}' overflows fixed ancestor #\{self.slot_to_id[anc]} height (\{cbox.height}px)"
                break
              }
            }
          }
          anc = self.parent[anc]
        }
      }
      if clipped {
        let key_note = if tid.length() > 0 { " (key=\{tid})" } else { "" }
        issues.push({
          kind: LayoutAuditIssueKind::TextClipped,
          severity: "warning",
          node_id: nid,
          test_id: tid,
          component_id: comp_id,
          instance_path: inst_path,
          message: clip_reason,
          fix_hint: "Node #\{nid.value}\{key_note} has clipped text (shaped natural width \{shaped.natural_width}px); replace fixed w(...)/h(...) on its container with min_width(...), w_fill(), flex_grow(1.0), or wrap inside scroll_container.",
          bounds: screen,
          contrast_ratio: None,
        })
      }

      // WCAG AA contrast check
      let eff_bg = self.effective_bg_for_slot(slot, default_bg)
      let eff_fg = blend_over_opaque(tstyle.color, eff_bg, opacity)
      let ratio = wcag_contrast_ratio(eff_fg, eff_bg)
      let min_ratio = if tstyle.font_size >= (18.0 : Float) { 3.0 } else { 4.5 }
      if ratio < min_ratio {
        let key_note = if tid.length() > 0 { " (key=\{tid})" } else { "" }
        issues.push({
          kind: LayoutAuditIssueKind::LowContrast,
          severity: "warning",
          node_id: nid,
          test_id: tid,
          component_id: comp_id,
          instance_path: inst_path,
          message: "text '\{content}' contrast ratio \{ratio} is below WCAG AA minimum \{min_ratio}",
          fix_hint: "Node #\{nid.value}\{key_note} has contrast \{ratio} (< \{min_ratio} WCAG AA); use ThemeTokens semantic pairs such as use_theme().text_primary on bg_surface or text_on_accent on accent_primary.",
          bounds: screen,
          contrast_ratio: Some(ratio),
        })
      }
    }

    let mut c = self.first_child[slot]
    while c != -1 {
      walk(c, hidden)
      c = self.next_sibling[c]
    }
  }

  walk(self.root_slot, false)

  // 3. OverlayOcclusion check: detect interactive controls covered by higher-z or later-painted non-ancestor boxes
  for target in interactive_entries {
    let cx = target.rect.x + target.rect.width * (0.5 : Float)
    let cy = target.rect.y + target.rect.height * (0.5 : Float)
    let target_area = target.rect.width.to_double() *
      target.rect.height.to_double()
    for cover in paint_boxes {
      if cover.slot == target.slot {
        continue
      }
      let paints_above = cover.z_index > target.z_index ||
        (cover.z_index == target.z_index && cover.order > target.order)
      if !paints_above {
        continue
      }
      if self.is_ancestor_of(cover.slot, target.slot) ||
        self.is_ancestor_of(target.slot, cover.slot) {
        continue
      }
      let center_covered = cover.rect.contains(cx, cy)
      let overlap = rect_intersection_area(target.rect, cover.rect)
      if center_covered || (target_area > 0.0 && overlap / target_area >= 0.5) {
        let nid = @ui_protocol.NodeId::new(self.slot_to_id[target.slot])
        let cover_id = self.slot_to_id[cover.slot]
        let (comp_id, inst_path) = self.nearest_component_meta(target.slot)
        let key_note = if self.test_id[target.slot].length() > 0 {
          " (key=\{self.test_id[target.slot]})"
        } else {
          ""
        }
        issues.push({
          kind: LayoutAuditIssueKind::OverlayOcclusion,
          severity: "warning",
          node_id: nid,
          test_id: self.test_id[target.slot],
          component_id: comp_id,
          instance_path: inst_path,
          message: "interactive node #\{nid.value} is occluded by node #\{cover_id} (z=\{cover.z_index})",
          fix_hint: "Interactive node #\{nid.value}\{key_note} is covered by node #\{cover_id} (z=\{cover.z_index}); raise its z_index, adjust sibling flow layout, or dismiss/reposition the covering overlay.",
          bounds: target.rect,
          contrast_ratio: None,
        })
        break
      }
    }
  }

  issues
}
