///|
fn sidebar_nav_row(
  ctx : @core.StudioContext,
  item : @core.NavItem,
) -> @ui_dsl.Node {
  let is_active = fn() -> Bool { ctx.router.current() == item.route }
  let indicator = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(3.0),
      @ui_dsl.h(14.0),
      @ui_dsl.radius(2.0),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
      @ui_dsl.bg_dyn(fn() {
        if is_active() {
          @ui_dsl.use_theme().accent_primary
        } else {
          transparent()
        }
      }),
    ]),
  )
  let title_node = themed_text_dyn(
    fn() { item.title(ctx.is_zh()) },
    size=13.0,
    weight=@ui_protocol.FontWeight::Regular,
    overflow=@ui_protocol.TextOverflow::Ellipsis,
    color_fn=fn(t) {
      if is_active() {
        t.accent_primary
      } else {
        t.text_primary
      }
    },
    weight_fn=fn() {
      if is_active() {
        @ui_protocol.FontWeight::SemiBold
      } else {
        @ui_protocol.FontWeight::Regular
      }
    },
  )
  let title_wrap = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.shrinkable(),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.clip_overflow(),
    ]),
    children=[title_node],
  )
  let left_pair = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.gap(8.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.shrinkable(),
      @ui_dsl.clip_overflow(),
    ]),
    children=[indicator, title_wrap],
  )
  let row_children : Array[@ui_dsl.Node] = [left_pair]
  if !item.badge.is_empty() {
    let badge_lbl = themed_text(
      item.badge,
      size=10.5,
      weight=@ui_protocol.FontWeight::SemiBold,
      color_fn=fn(t) { t.accent_primary },
    )
    let badge_pill = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.pad_xy(6.0, 2.0),
        @ui_dsl.radius(999.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.bg_dyn(fn() {
          color_alpha(@ui_dsl.use_theme().accent_primary, b'\x22')
        }),
        @ui_dsl.animate(@ui_dsl.theme_transition()),
      ]),
      children=[badge_lbl],
    )
    row_children.push(badge_pill)
  }
  let row_node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad_xy(10.0, 8.0),
      @ui_dsl.gap(6.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if is_active() {
          color_alpha(t.accent_primary, b'\x22')
        } else {
          transparent()
        }
      }),
    ]),
    test_id="sidebar-item-" + item.slug,
    children=row_children,
  )
  bind_clickable(
    row_node,
    item.title_en,
    role=@ui_protocol.A11yRole::Link,
    selected=is_active,
    fn() { ctx.navigate(item.route) },
  )
}

///|
fn build_sidebar_groups(
  ctx : @core.StudioContext,
  groups : Array[@core.NavGroup],
) -> Array[@ui_dsl.Node] {
  let multi = groups.length() > 1
  let nodes : Array[@ui_dsl.Node] = []
  for group in groups {
    let g = group
    let header_txt = themed_text_dyn(
      fn() {
        let base = g.title(ctx.is_zh())
        if multi {
          "\{base} (\{g.items.length()})"
        } else {
          base
        }
      },
      size=12.0,
      weight=@ui_protocol.FontWeight::SemiBold,
      color_fn=fn(t) { t.text_secondary },
    )
    let group_header = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.pad_edge(
          @ui_protocol.Edge::only(top=8.0, right=10.0, bottom=4.0, left=10.0),
        ),
      ]),
      children=[header_txt],
    )
    let item_nodes : Array[@ui_dsl.Node] = [group_header]
    for item in g.items {
      item_nodes.push(sidebar_nav_row(ctx, item))
    }
    nodes.push(
      @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        gap=2.0,
        children=item_nodes,
      ),
    )
  }
  nodes
}

///|
priv struct TocAnchorEntry {
  id : Int32
  title : String
  rect_sig : @ui_reactive.ReadonlySignal[@ui_dsl.NodeRect]
}

///|
/// Coordinates right-side TOC anchor highlighting (scroll-spy) and smooth click-to-scroll
/// between `doc_layout_shell` and the active page's `doc-content-scroll` container.
struct TocScrollController {
  mut next_id : Int32
  mut scroll_node_id : @ui_protocol.NodeId?
  mut scroll_rect_sig : @ui_reactive.ReadonlySignal[@ui_dsl.NodeRect]?
  anchors : Array[TocAnchorEntry]
  selected_anchor : @ui_reactive.Signal[String]
  toc_sig : @ui_reactive.Signal[Array[(String, String)]]
  mut locked_anchor : String?
  mut locked_target_y : Float
  mut last_scroll_y : Float
}

///|
let toc_controller_context : @ui_reactive.Context[TocScrollController?] = @ui_reactive.create_context(
  None,
)

///|
/// Create a `TocScrollController` bound to a section's reactive `toc_sig`.
pub fn TocScrollController::new(
  toc_sig : @ui_reactive.Signal[Array[(String, String)]],
) -> TocScrollController {
  let init_items = toc_sig.peek()
  let first = if init_items.length() > 0 { init_items[0].0 } else { "" }
  {
    next_id: 1,
    scroll_node_id: None,
    scroll_rect_sig: None,
    anchors: [],
    selected_anchor: @ui_reactive.use_signal(first),
    toc_sig,
    locked_anchor: None,
    locked_target_y: 0.0,
    last_scroll_y: 0.0,
  }
}

///|
/// Provide `ctrl` to descendant page headings (`doc_h2`), `demo_card`, and `api_table`.
pub fn with_toc_controller(
  ctrl : TocScrollController,
  build : () -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  @ui_reactive.provide(toc_controller_context, Some(ctrl), build)
}

///|
/// Register a mounted section node (`doc_h2`, `demo_card`, or `api_table`) with the active
/// `TocScrollController` (if present) for automatic scroll-spy and click-to-scroll.
pub fn register_toc_anchor(title : String, node : @ui_dsl.Node) -> Unit {
  if @ui_reactive.use_context(toc_controller_context) is Some(ctrl) {
    let rect_sig = @ui_dsl.use_node_rect(node)
    let entry_id = ctrl.next_id
    ctrl.next_id = ctrl.next_id + 1
    ctrl.anchors.push({ id: entry_id, title, rect_sig, })
    @ui_reactive.on_cleanup(fn() {
      let mut found = -1
      for i in 0..<ctrl.anchors.length() {
        if ctrl.anchors[i].id == entry_id {
          found = i
          break
        }
      }
      if found >= 0 {
        let _ = ctrl.anchors.remove(found)
      }
    })
  }
}

///|
fn toc_norm_text(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    let cp = ch.to_int()
    if cp >= 65 && cp <= 90 {
      sb.write_char(Int32::unsafe_to_char(cp + 32))
    } else if ch != ' ' &&
      ch != '-' &&
      ch != '_' &&
      ch != '/' &&
      ch != ':' &&
      ch != '：' &&
      ch != '（' &&
      ch != '）' &&
      ch != '(' &&
      ch != ')' {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn TocScrollController::resolve_anchor_offsets(
  self : TocScrollController,
) -> Array[(String, Float)] {
  let toc_items = self.toc_sig.peek()
  let out : Array[(String, Float)] = []
  if toc_items.length() == 0 || self.anchors.length() == 0 {
    return out
  }
  let scroll_top : Float = match self.scroll_rect_sig {
    Some(sr) => sr.peek().y
    None => (0.0 : Float)
  }
  let sorted : Array[(String, Float)] = []
  for a in self.anchors {
    let r = a.rect_sig.peek()
    if r.height > (0.0 : Float) || r.y > (0.0 : Float) {
      let rel_y = r.y - scroll_top - (20.0 : Float)
      let clamped_y = if rel_y < (0.0 : Float) { (0.0 : Float) } else { rel_y }
      sorted.push((a.title, clamped_y))
    }
  }
  if sorted.length() == 0 {
    return out
  }
  for i in 1..<sorted.length() {
    let key = sorted[i]
    let mut j = i - 1
    while j >= 0 && sorted[j].1 > key.1 {
      sorted[j + 1] = sorted[j]
      j = j - 1
    }
    sorted[j + 1] = key
  }
  let used : Array[Bool] = Array::make(sorted.length(), false)
  let matched : Array[Int32] = Array::make(toc_items.length(), -1)
  for ti in 0..<toc_items.length() {
    let (aid, alabel) = toc_items[ti]
    let norm_l = toc_norm_text(alabel)
    let norm_id = toc_norm_text(aid)
    let mut best_idx = -1
    for ai in 0..<sorted.length() {
      if used[ai] {
        continue
      }
      let norm_t = toc_norm_text(sorted[ai].0)
      if norm_t == norm_l ||
        (
          norm_l.length() >= 2 &&
          (norm_t.contains(norm_l) || norm_l.contains(norm_t))
        ) ||
        (norm_id.length() >= 3 && norm_t.contains(norm_id)) {
        best_idx = ai
        break
      }
    }
    if best_idx >= 0 {
      matched[ti] = best_idx
      used[best_idx] = true
    }
  }
  let mut cursor = 0
  for ti in 0..<toc_items.length() {
    if matched[ti] < 0 {
      while cursor < sorted.length() && used[cursor] {
        cursor = cursor + 1
      }
      if cursor < sorted.length() {
        matched[ti] = cursor
        used[cursor] = true
        cursor = cursor + 1
      } else {
        matched[ti] = sorted.length() - 1
      }
    }
    let idx = matched[ti]
    out.push((toc_items[ti].0, sorted[idx].1))
  }
  out
}

///|
/// Update active TOC highlight from the content container's current `scroll_y`.
pub fn TocScrollController::on_scroll(
  self : TocScrollController,
  scroll_y : Float,
) -> Unit {
  let prev_y = self.last_scroll_y
  self.last_scroll_y = scroll_y
  if self.locked_anchor is Some(locked_id) {
    let prev_dist = prev_y - self.locked_target_y
    let cur_dist = scroll_y - self.locked_target_y
    let abs_prev = if prev_dist < (0.0 : Float) {
      -prev_dist
    } else {
      prev_dist
    }
    let abs_cur = if cur_dist < (0.0 : Float) { -cur_dist } else { cur_dist }
    if abs_cur < (12.0 : Float) {
      self.locked_anchor = None
      if self.selected_anchor.peek() != locked_id {
        self.selected_anchor.set(locked_id)
      }
      return
    }
    // If user manually scrolls away from target, release lock immediately.
    if abs_cur > abs_prev + (2.0 : Float) {
      self.locked_anchor = None
    } else {
      return
    }
  }
  let offsets = self.resolve_anchor_offsets()
  if offsets.length() == 0 {
    return
  }
  let threshold = scroll_y + (64.0 : Float)
  let mut best_id = offsets[0].0
  for entry in offsets {
    if entry.1 <= threshold {
      best_id = entry.0
    }
  }
  if self.selected_anchor.peek() != best_id {
    self.selected_anchor.set(best_id)
  }
}

///|
/// Smoothly scroll the bound content container to the section corresponding to `anchor_id`.
pub fn TocScrollController::scroll_to_anchor(
  self : TocScrollController,
  anchor_id : String,
) -> Unit {
  self.selected_anchor.set(anchor_id)
  let offsets = self.resolve_anchor_offsets()
  let mut target_y : Float? = None
  for entry in offsets {
    if entry.0 == anchor_id {
      target_y = Some(entry.1)
      break
    }
  }
  match (self.scroll_node_id, target_y) {
    (Some(sid), Some(ty)) => {
      self.locked_anchor = Some(anchor_id)
      self.locked_target_y = ty
      @ui_protocol.scroll_to(sid, 0.0, ty, smooth=true)
    }
    _ => ()
  }
}

///|
/// Bind a page's `doc-content-scroll` container to `ctrl` for scroll-spy and click-to-scroll.
pub fn bind_toc_scroll_container(
  ctrl : TocScrollController,
  scroll_node : @ui_dsl.Node,
) -> Unit {
  let rect_sig = @ui_dsl.use_node_rect(scroll_node)
  ctrl.scroll_node_id = Some(scroll_node.id())
  ctrl.scroll_rect_sig = Some(rect_sig)
  ctrl.locked_anchor = None
  ctrl.last_scroll_y = 0.0
  let scroll_hid = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Scroll(scroll_y~, ..) => ctrl.on_scroll(scroll_y)
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    scroll_node.id(),
    @ui_protocol.EventKind::Scroll,
    scroll_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(scroll_hid)
    if ctrl.scroll_node_id == Some(scroll_node.id()) {
      ctrl.scroll_node_id = None
      ctrl.scroll_rect_sig = None
    }
  })
}

///|
/// Persistent three-pane responsive documentation & showcase shell:
/// mounts the collapsible left navigation sidebar ONCE per top-level section while hosting
/// an animated inner content outlet and a reactively updated right anchor TOC.
pub fn doc_layout_shell(
  ctx : @core.StudioContext,
  groups : Array[@core.NavGroup],
  toc_sig : @ui_reactive.Signal[Array[(String, String)]],
  toc_ctrl? : TocScrollController,
  content : @ui_dsl.Node,
) -> @ui_dsl.Node {
  let bp = @ui_dsl.use_window_breakpoint(compact_max=780.0, medium_max=1140.0)
  let last_bp : Ref[@ui_dsl.Breakpoint?] = Ref(None)
  let _ = @ui_reactive.use_effect(fn() {
    let cur = bp.get()
    match last_bp.val {
      None => {
        last_bp.val = Some(cur)
        if cur == @ui_dsl.Breakpoint::Compact {
          ctx.sidebar_collapsed.set(true)
        }
      }
      Some(prev) =>
        if prev != cur {
          last_bp.val = Some(cur)
          if cur == @ui_dsl.Breakpoint::Compact {
            ctx.sidebar_collapsed.set(true)
          } else if prev == @ui_dsl.Breakpoint::Compact {
            ctx.sidebar_collapsed.set(false)
          }
        }
    }
  })
  let is_sidebar_open = fn() -> Bool { !ctx.sidebar_collapsed.get() }
  let init_sidebar_open = @ui_reactive.untracked(is_sidebar_open)

  // Left collapsible sidebar uses GPU-only translate + opacity (0 per-frame layout passes)
  let scroll_body = @ui_dsl.scroll_container(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.pad(12.0),
      @ui_dsl.gap(10.0),
    ]),
    test_id="doc-sidebar-scroll",
    children=build_sidebar_groups(ctx, groups),
  )
  let sidebar_tr = @ui_protocol.Transition::Tween(
    duration_ms=260.0,
    easing=@ui_protocol.Easing::EaseInOut,
  )
  let sidebar_pane = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(220.0),
      @ui_dsl.h_fill(),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    test_id="doc-sidebar",
    children=[scroll_body],
  )
  let first_sidebar_sync : Ref[Bool] = Ref(true)
  let _ = @ui_reactive.use_effect(fn() {
    let open = is_sidebar_open()
    let tx : Float = if open { 0.0 } else { -28.0 }
    let op : Float = if open { 1.0 } else { 0.0 }
    if first_sidebar_sync.val {
      first_sidebar_sync.val = false
      @ui_protocol.emit_set_transition(
        sidebar_pane.id(),
        0xFFFFU,
        @ui_protocol.Transition::Instant,
      )
    } else {
      @ui_protocol.emit_set_transition(sidebar_pane.id(), 0xFFFFU, sidebar_tr)
    }
    @ui_protocol.emit_set_transform(
      sidebar_pane.id(),
      @ui_protocol.Transform2D::translate(tx, 0.0),
    )
    @ui_protocol.emit_set_visual(sidebar_pane.id(), {
      ..@ui_protocol.VisualStyle::empty(),
      opacity: Some(op),
      pointer_events_none: Some(!open),
    })
    @ui_protocol.emit_set_transition(
      sidebar_pane.id(),
      0xFFFFU,
      @ui_dsl.theme_transition(),
    )
  })
  // Simultaneous smooth sidebar width animation (`220px <-> 0px`):
  // backed by VSync-paced GPU loop, single-line TextLayoutCache fast path, zero-alloc CJK
  // glyph cache, and off-screen scroll culling so sidebar + content resize smoothly together!
  let left_sidebar = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(if init_sidebar_open { 220.0 } else { 0.0 }),
      @ui_dsl.h_fill(),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.clip_overflow(),
      @ui_dsl.layout_dyn(fn() {
        {
          ..@ui_protocol.LayoutStyle::empty(),
          width: Some(
            @ui_protocol.Size::Px(if is_sidebar_open() { 220.0 } else { 0.0 }),
          ),
        }
      }),
      @ui_dsl.animate(sidebar_tr),
    ]),
    children=[sidebar_pane],
  )

  // Crisp pixel-centered SVG chevron (`<`) that smoothly rotates 180deg (`>`) on collapse
  let toggle_hovered = @ui_reactive.use_signal(false)
  let chevron_svg_markup = "<svg viewBox=\"0 0 24 24\"><path d=\"M15 18l-6-6 6-6\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2.4\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/></svg>"
  let chevron_svg = @ui_svg.svg_icon(chevron_svg_markup, size=14.0, color_fn=fn(
    t,
  ) {
    if toggle_hovered.get() {
      t.accent_primary
    } else {
      t.text_secondary
    }
  })
  let chevron_wrap = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(14.0),
      @ui_dsl.h(14.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.pointer_events_none(),
    ]),
    children=[chevron_svg],
  )
  let first_chevron_sync : Ref[Bool] = Ref(true)
  let _ = @ui_reactive.use_effect(fn() {
    let open = is_sidebar_open()
    let angle : Float = if open { 0.0 } else { 3.14159265 }
    if first_chevron_sync.val {
      first_chevron_sync.val = false
      @ui_protocol.emit_set_transition(
        chevron_wrap.id(),
        0xFFFFU,
        @ui_protocol.Transition::Instant,
      )
    } else {
      @ui_protocol.emit_set_transition(chevron_wrap.id(), 0xFFFFU, sidebar_tr)
    }
    @ui_protocol.emit_set_transform(chevron_wrap.id(), {
      tx: 0.0,
      ty: 0.0,
      sx: 1.0,
      sy: 1.0,
      rotation: angle,
    })
  })
  let toggle_btn_box = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(26.0),
      @ui_dsl.h(26.0),
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.left(-13.0),
      @ui_dsl.top(240.0),
      @ui_dsl.z_index(40),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.radius(999.0),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        (1.0, if toggle_hovered.get() { t.accent_primary } else { t.border })
      }),
      @ui_dsl.shadow(
        @ui_protocol.BoxShadow::new(
          offset_y=2.0,
          blur=10.0,
          color=@ui_protocol.Color::rgba(0, 0, 0, 0.22),
        ),
      ),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
    ]),
    test_id="sidebar-toggle-btn",
    children=[chevron_wrap],
  )
  let first_toggle_sync : Ref[Bool] = Ref(true)
  let _ = @ui_reactive.use_effect(fn() {
    let open = is_sidebar_open()
    let tx : Float = if open { 0.0 } else { 17.0 }
    if first_toggle_sync.val {
      first_toggle_sync.val = false
      @ui_protocol.emit_set_transition(
        toggle_btn_box.id(),
        0xFFFFU,
        @ui_protocol.Transition::Instant,
      )
    } else {
      @ui_protocol.emit_set_transition(toggle_btn_box.id(), 0xFFFFU, sidebar_tr)
    }
    @ui_protocol.emit_set_transform(
      toggle_btn_box.id(),
      @ui_protocol.Transform2D::translate(tx, 0.0),
    )
    @ui_protocol.emit_set_transition(
      toggle_btn_box.id(),
      0xFFFFU,
      @ui_protocol.Transition::snappy(),
    )
  })
  let toggle_enter_hid = @ui_protocol.register_handler(fn(_) {
    toggle_hovered.set(true)
  })
  let toggle_leave_hid = @ui_protocol.register_handler(fn(_) {
    toggle_hovered.set(false)
  })
  @ui_protocol.emit_bind_event(
    toggle_btn_box.id(),
    @ui_protocol.EventKind::PointerEnter,
    toggle_enter_hid,
  )
  @ui_protocol.emit_bind_event(
    toggle_btn_box.id(),
    @ui_protocol.EventKind::PointerLeave,
    toggle_leave_hid,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(toggle_enter_hid)
    @ui_protocol.unregister_handler(toggle_leave_hid)
  })
  let toggle_btn = bind_clickable(toggle_btn_box, "Toggle Sidebar", fn() {
    ctx.sidebar_collapsed.update(fn(c) { !c })
  })
  let seam_line = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(1.0),
      @ui_dsl.h_fill(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
  )
  let sidebar_seam = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(1.0),
      @ui_dsl.h_fill(),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.align(@ui_protocol.Align::Start),
    ]),
    children=[seam_line, toggle_btn],
  )

  // Center pane hosts `content` directly (e.g. a `nested_outlet` wrapping per-page scroll containers)
  let center_area = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.min_width(@ui_protocol.Size::Px(0.0)),
      @ui_dsl.min_height(@ui_protocol.Size::Px(0.0)),
      @ui_dsl.clip_overflow(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[content],
  )

  // Right anchor TOC (shown only in Expanded mode > 1140px when toc_sig is non-empty)
  let eff_ctrl = match toc_ctrl {
    Some(c) => c
    None => TocScrollController::new(toc_sig)
  }
  let selected_anchor = eff_ctrl.selected_anchor
  let _ = @ui_reactive.use_effect(fn() {
    let items = toc_sig.get()
    let first = if items.length() > 0 { items[0].0 } else { "" }
    eff_ctrl.locked_anchor = None
    selected_anchor.set(first)
  })

  let right_toc = @ui_dsl.show(
    fn() {
      toc_sig.get().length() > 0 && bp.get() == @ui_dsl.Breakpoint::Expanded
    },
    exit_transition=@ui_protocol.Transition::snappy(),
    fn() {
      let toc_heading = themed_text_dyn(
        fn() { ctx.t("toc.title") },
        size=12.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color_fn=fn(t) { t.text_secondary },
      )
      let toc_list = @ui_dsl.for_each(
        fn() { toc_sig.get() },
        key=fn(pair) { pair.0 + "|" + pair.1 },
        gap=6.0,
        fn(pair) {
          let anchor_id = pair.0
          let anchor_label = pair.1
          let is_sel = fn() -> Bool { selected_anchor.get() == anchor_id }
          let bar = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(2.0),
              @ui_dsl.h(14.0),
              @ui_dsl.radius(1.0),
              @ui_dsl.animate(@ui_protocol.Transition::snappy()),
              @ui_dsl.bg_dyn(fn() {
                let t = @ui_dsl.use_theme()
                if is_sel() {
                  t.accent_primary
                } else {
                  t.border_subtle
                }
              }),
            ]),
          )
          let lbl = themed_text_dyn(
            fn() { anchor_label },
            size=12.5,
            overflow=@ui_protocol.TextOverflow::Ellipsis,
            color_fn=fn(t) {
              if is_sel() {
                t.accent_primary
              } else {
                t.text_secondary
              }
            },
            weight_fn=fn() {
              if is_sel() {
                @ui_protocol.FontWeight::SemiBold
              } else {
                @ui_protocol.FontWeight::Regular
              }
            },
          )
          let lbl_wrap = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.shrinkable(),
              @ui_dsl.clip_overflow(),
            ]),
            children=[lbl],
          )
          bind_clickable(
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.gap(8.0),
                @ui_dsl.pad_xy(4.0, 5.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
              ]),
              test_id="toc-item-" + anchor_id,
              children=[bar, lbl_wrap],
            ),
            anchor_label,
            role=@ui_protocol.A11yRole::Link,
            selected=is_sel,
            fn() { eff_ctrl.scroll_to_anchor(anchor_id) },
          )
        },
      )
      @ui_protocol.emit_set_layout(toc_list.id(), {
        ..@ui_protocol.LayoutStyle::empty(),
        direction: Some(@ui_protocol.Direction::Column),
        gap: Some(6.0),
        width: Some(@ui_protocol.Size::Fill),
      })
      let toc_border = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(1.0),
          @ui_dsl.h_fill(),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
      )
      let toc_inner = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(179.0),
          @ui_dsl.h_fill(),
          @ui_dsl.gap(6.0),
          @ui_dsl.pad_edge(
            @ui_protocol.Edge::only(
              top=24.0,
              right=14.0,
              bottom=24.0,
              left=14.0,
            ),
          ),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        children=[toc_heading, toc_list],
      )
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(180.0),
          @ui_dsl.h_fill(),
          @ui_dsl.flex_shrink(0.0),
        ]),
        test_id="doc-toc",
        children=[toc_border, toc_inner],
      )
    },
  )

  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    test_id="doc-layout",
    children=[left_sidebar, sidebar_seam, center_area, right_toc],
  )
}

///|
/// Three-pane responsive documentation & showcase shell:
/// collapsible left navigation sidebar, scrollable center article viewport, and right anchor TOC.
pub fn doc_layout(
  ctx : @core.StudioContext,
  groups : Array[@core.NavGroup],
  toc_items : Array[(String, String)],
  content : () -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let toc_sig = @ui_reactive.use_signal(toc_items)
  let center_scroll = @ui_dsl.scroll_container(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.shrinkable(),
      @ui_dsl.pad(24.0),
    ]),
    test_id="doc-content-scroll",
    children=[content()],
  )
  doc_layout_shell(ctx, groups, toc_sig, center_scroll)
}
