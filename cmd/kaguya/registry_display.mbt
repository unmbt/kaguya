///|
fn display_component_templates() -> Array[ComponentTemplate] {
  [
    {
      name: "badge",
      category: "display",
      summary: "Compact pill badge with theme semantic accent tint",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned pill Badge.
        #|pub fn ui_badge(
        #|  text : String,
        #|  accent~ : Bool = false,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.pad_xy(8.0, 2.0),
        #|      @ui_dsl.radius(999.0),
        #|      @ui_dsl.align(@ui_protocol.Align::Center),
        #|      @ui_dsl.bg_dyn(fn() {
        #|        let t = @ui_dsl.use_theme()
        #|        if accent { { ..t.accent_primary, a: b'\x26' } } else { t.bg_surface_secondary }
        #|      }),
        #|    ]),
        #|    test_id?,
        #|    children=[@ui_dsl.text(text, size=11.5, weight=@ui_protocol.FontWeight::SemiBold)],
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "kbd",
      category: "display",
      summary: "Desktop keyboard shortcut keycap badge group (e.g. Ctrl + K)",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned desktop keyboard shortcut badge group.
        #|pub fn ui_kbd(keys : Array[String], test_id? : String) -> @ui_dsl.Node {
        #|  let nodes : Array[@ui_dsl.Node] = []
        #|  for i in 0..<keys.length() {
        #|    if i > 0 {
        #|      nodes.push(@ui_dsl.text("+", size=11.0, color=@ui_dsl.use_theme_peek().text_muted))
        #|    }
        #|    nodes.push(
        #|      @ui_dsl.row(
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.pad_xy(6.0, 2.0),
        #|          @ui_dsl.radius(5.0),
        #|          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
        #|          @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border_strong) }),
        #|        ]),
        #|        children=[@ui_dsl.text(keys[i], size=11.5, weight=@ui_protocol.FontWeight::Medium)],
        #|      ),
        #|    )
        #|  }
        #|  @ui_dsl.row(gap=4.0, align=@ui_protocol.Align::Center, test_id?, children=nodes)
        #|}
        #|
      ),
    },
    {
      name: "avatar",
      category: "display",
      summary: "Circular initials or RGBA image avatar with optional online status dot",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned Avatar with initials fallback and optional online dot.
        #|pub fn ui_avatar(
        #|  initials : String,
        #|  size~ : Float = 36.0,
        #|  online~ : Bool = false,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let children : Array[@ui_dsl.Node] = [
        #|    @ui_dsl.text(initials, size=13.0, weight=@ui_protocol.FontWeight::SemiBold, color=@ui_dsl.use_theme_peek().text_on_accent),
        #|  ]
        #|  if online {
        #|    children.push(
        #|      @ui_dsl.overlay(
        #|        position=@ui_protocol.PositionMode::Absolute,
        #|        right=0.0,
        #|        bottom=0.0,
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.w(10.0),
        #|          @ui_dsl.h(10.0),
        #|          @ui_dsl.radius(5.0),
        #|          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().success }),
        #|        ]),
        #|      ),
        #|    )
        #|  }
        #|  @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.position(@ui_protocol.PositionMode::Relative),
        #|      @ui_dsl.w(size),
        #|      @ui_dsl.h(size),
        #|      @ui_dsl.radius(size / 2.0),
        #|      @ui_dsl.align(@ui_protocol.Align::Center),
        #|      @ui_dsl.justify(@ui_protocol.Justify::Center),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
        #|    ]),
        #|    test_id?,
        #|    children~,
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "empty_state",
      category: "display",
      summary: "Centered empty state placeholder card with Naive UI fade-down entry",
      deps: ["button"],
      source: (
        #|///|
        #|/// Copy-owned EmptyState card with fade-down entrance animation.
        #|pub fn ui_empty_state(
        #|  title : String,
        #|  description~ : String = "",
        #|  action_label? : String,
        #|  on_action~ : () -> Unit = fn() {  },
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let children : Array[@ui_dsl.Node] = [
        #|    @ui_dsl.text(title, size=15.0, weight=@ui_protocol.FontWeight::SemiBold),
        #|    @ui_dsl.show(fn() { !description.is_empty() }, fn() {
        #|      @ui_dsl.text(description, size=13.0, color=@ui_dsl.use_theme_peek().text_secondary)
        #|    }),
        #|  ]
        #|  if action_label is Some(lbl) {
        #|    children.push(ui_button(lbl, on_click=on_action))
        #|  }
        #|  let node = @ui_dsl.column(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w_fill(),
        #|      @ui_dsl.pad(28.0),
        #|      @ui_dsl.gap(10.0),
        #|      @ui_dsl.radius(10.0),
        #|      @ui_dsl.align(@ui_protocol.Align::Center),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        #|      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|    ]),
        #|    test_id?,
        #|    children~,
        #|  )
        #|  @ui_dsl.animate_enter(node, from_opacity=0.0, from_ty=6.0, transition=@ui_protocol.Transition::Tween(duration_ms=260.0, easing=@ui_protocol.Easing::EaseOut))
        #|  node
        #|}
        #|
      ),
    },
    {
      name: "stat_card",
      category: "display",
      summary: "KPI metric card with fine-grained dynamic text_dyn value and trend pill",
      deps: ["badge"],
      source: (
        #|///|
        #|/// Copy-owned KPI StatCard with fine-grained reactive value binding.
        #|pub fn ui_stat_card(
        #|  title : String,
        #|  value : () -> String,
        #|  trend? : String,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let header : Array[@ui_dsl.Node] = [
        #|    @ui_dsl.text(title, size=12.5, color=@ui_dsl.use_theme_peek().text_secondary),
        #|  ]
        #|  if trend is Some(tr) {
        #|    header.push(ui_badge(tr, accent=true))
        #|  }
        #|  @ui_dsl.column(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.pad(16.0),
        #|      @ui_dsl.gap(8.0),
        #|      @ui_dsl.radius(10.0),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        #|      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|    ]),
        #|    test_id?,
        #|    children=[
        #|      @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=header),
        #|      @ui_dsl.text_dyn(value, size=24.0, weight=@ui_protocol.FontWeight::Bold),
        #|    ],
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "descriptions",
      category: "display",
      summary: "Multi-column key-value inspector panel built on ui_dsl.grid",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned key-value Descriptions inspector panel.
        #|pub fn ui_descriptions(
        #|  items : Array[(String, String)],
        #|  columns~ : Int32 = 2,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let tracks : Array[@ui_protocol.GridTrack] = []
        #|  for _ in 0..<columns { tracks.push(@ui_protocol.GridTrack::Fr(1.0)) }
        #|  let cells : Array[@ui_dsl.Node] = []
        #|  for entry in items {
        #|    cells.push(
        #|      @ui_dsl.column(
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.pad_xy(12.0, 8.0),
        #|          @ui_dsl.gap(2.0),
        #|          @ui_dsl.radius(6.0),
        #|          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        #|        ]),
        #|        children=[
        #|          @ui_dsl.text(entry.0, size=11.5, color=@ui_dsl.use_theme_peek().text_muted),
        #|          @ui_dsl.text(entry.1, size=13.5),
        #|        ],
        #|      ),
        #|    )
        #|  }
        #|  @ui_dsl.grid(columns=tracks, gap=8.0, row_gap=8.0, width=@ui_protocol.Size::Fill, test_id?, children=cells)
        #|}
        #|
      ),
    },
    {
      name: "timeline",
      category: "display",
      summary: "Vertical event timeline with staggered Naive UI fade-down entrance",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned vertical Timeline with staggered fade-down entrance.
        #|pub fn ui_timeline(
        #|  items : Array[(String, String, String)],
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let rows : Array[@ui_dsl.Node] = []
        #|  for i in 0..<items.length() {
        #|    let item = items[i]
        #|    let row = @ui_dsl.row(
        #|      gap=12.0,
        #|      children=[
        #|        @ui_dsl.column(
        #|          style=@ui_dsl.Style::of([
        #|            @ui_dsl.w(10.0),
        #|            @ui_dsl.h(10.0),
        #|            @ui_dsl.radius(5.0),
        #|            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
        #|          ]),
        #|        ),
        #|        @ui_dsl.column(gap=2.0, children=[
        #|          @ui_dsl.text(item.0, size=13.5, weight=@ui_protocol.FontWeight::SemiBold),
        #|          @ui_dsl.text(item.1, size=12.5, color=@ui_dsl.use_theme_peek().text_secondary),
        #|          @ui_dsl.text(item.2, size=11.0, color=@ui_dsl.use_theme_peek().text_muted),
        #|        ]),
        #|      ],
        #|    )
        #|    @ui_dsl.animate_enter(row, from_opacity=0.0, from_ty=5.0, delay_ms=Float::from_int(i) * 35.0, transition=@ui_protocol.Transition::Tween(duration_ms=260.0, easing=@ui_protocol.Easing::EaseOut))
        #|    rows.push(row)
        #|  }
        #|  @ui_dsl.column(gap=10.0, test_id?, children=rows)
        #|}
        #|
      ),
    },
    {
      name: "tree_view",
      category: "display",
      summary: "Tree explorer built on ui_base.headless_tree with 90deg rotating chevrons",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned TreeView built on `@ui_base.headless_tree` with Naive UI chevron rotation.
        #|pub fn ui_tree_view(
        #|  items : Array[@ui_base.HeadlessTreeItem],
        #|  selected? : @ui_reactive.Signal[String],
        #|  expanded? : @ui_reactive.Signal[Array[String]],
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  @ui_base.headless_tree(
        #|    items,
        #|    selected?,
        #|    expanded?,
        #|    test_id?,
        #|    render_item=fn(item, is_sel, is_exp) {
        #|      let chev = @ui_dsl.row(
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.w(16.0),
        #|          @ui_dsl.animate(@ui_protocol.Transition::Tween(duration_ms=220.0, easing=@ui_protocol.Easing::EaseInOut)),
        #|          @ui_dsl.transform_dyn(fn() {
        #|            { ..@ui_protocol.Transform2D::identity(), rotation: if is_exp() { (1.5707963 : Float) } else { (0.0 : Float) } }
        #|          }),
        #|        ]),
        #|        children=[@ui_dsl.text(if item.has_children { "▸" } else { " " }, size=12.0)],
        #|      )
        #|      @ui_dsl.row(
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.w_fill(),
        #|          @ui_dsl.pad_edge(@ui_protocol.Edge::only(top=5.0, right=8.0, bottom=5.0, left=8.0 + Float::from_int(item.depth) * 16.0)),
        #|          @ui_dsl.gap(6.0),
        #|          @ui_dsl.radius(6.0),
        #|          @ui_dsl.bg_dyn(fn() {
        #|            let t = @ui_dsl.use_theme()
        #|            if is_sel() { { ..t.accent_primary, a: b'\x22' } } else { @ui_protocol.Color::rgba(0, 0, 0, 0.0) }
        #|          }),
        #|        ]),
        #|        children=[chev, @ui_dsl.text(item.label, size=13.0)],
        #|      )
        #|    },
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "skeleton",
      category: "display",
      summary: "Loading placeholder block with subtle fade-in transition",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned Skeleton placeholder block.
        #|pub fn ui_skeleton(
        #|  width~ : @ui_protocol.Size = @ui_protocol.Size::Px(180.0),
        #|  height~ : @ui_protocol.Size = @ui_protocol.Size::Px(16.0),
        #|  radius_px~ : Float = 6.0,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let node = @ui_dsl.column(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.width(width),
        #|      @ui_dsl.height(height),
        #|      @ui_dsl.radius(radius_px),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        #|    ]),
        #|    test_id?,
        #|  )
        #|  @ui_dsl.animate_enter(node, from_opacity=0.25, transition=@ui_protocol.Transition::Tween(duration_ms=300.0, easing=@ui_protocol.Easing::EaseInOut))
        #|  node
        #|}
        #|
      ),
    },
    {
      name: "accordion",
      category: "display",
      summary: "Collapsible disclosure panel with rotating chevron and height-expand animation",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned collapsible Accordion with Naive UI height-expand exit & chevron rotation.
        #|pub fn ui_accordion(
        #|  open : @ui_reactive.Signal[Bool],
        #|  title : String,
        #|  test_id? : String,
        #|  children~ : () -> Array[@ui_dsl.Node] = fn() { [] },
        #|) -> @ui_dsl.Node {
        #|  let chev = @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.animate(@ui_protocol.Transition::Tween(duration_ms=240.0, easing=@ui_protocol.Easing::EaseInOut)),
        #|      @ui_dsl.transform_dyn(fn() {
        #|        { ..@ui_protocol.Transform2D::identity(), rotation: if open.get() { (1.5707963 : Float) } else { (0.0 : Float) } }
        #|      }),
        #|    ]),
        #|    children=[@ui_dsl.text("▸", size=12.0)],
        #|  )
        #|  let header = @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w_fill(),
        #|      @ui_dsl.pad_xy(12.0, 10.0),
        #|      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        #|      @ui_dsl.align(@ui_protocol.Align::Center),
        #|    ]),
        #|    children=[@ui_dsl.text(title, size=14.0, weight=@ui_protocol.FontWeight::SemiBold), chev],
        #|  )
        #|  let _ = @ui_base.headless_button(header, title, on_press=fn() { open.update(fn(v) { !v }) })
        #|  @ui_dsl.column(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w_fill(),
        #|      @ui_dsl.radius(8.0),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        #|      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|    ]),
        #|    test_id?,
        #|    children=[
        #|      header,
        #|      @ui_dsl.show(fn() { open.get() }, exit_transition=@ui_protocol.Transition::Tween(duration_ms=260.0, easing=@ui_protocol.Easing::EaseInOut), fn() {
        #|        let body = @ui_dsl.column(style=@ui_dsl.Style::of([@ui_dsl.pad(12.0), @ui_dsl.gap(6.0)]), children=children())
        #|        @ui_dsl.animate_enter(body, from_opacity=0.0, from_ty=-4.0, transition=@ui_protocol.Transition::Tween(duration_ms=260.0, easing=@ui_protocol.Easing::EaseOut))
        #|        body
        #|      }),
        #|    ],
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "tabs",
      category: "navigation",
      summary: "Accessible tab bar built on ui_base.headless_tabs with animated active tab",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned Tabs built on `@ui_base.headless_tabs`.
        #|pub fn ui_tabs(
        #|  active : @ui_reactive.Signal[String],
        #|  specs : Array[@ui_base.HeadlessTabSpec],
        #|  render_panel~ : (String) -> @ui_dsl.Node,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  @ui_base.headless_tabs(
        #|    active~,
        #|    specs,
        #|    test_id?,
        #|    render_tab=fn(spec, is_sel) {
        #|      @ui_dsl.row(
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.pad_xy(12.0, 7.0),
        #|          @ui_dsl.radius(6.0),
        #|          @ui_dsl.animate(@ui_protocol.Transition::Tween(duration_ms=240.0, easing=@ui_protocol.Easing::EaseInOut)),
        #|          @ui_dsl.bg_dyn(fn() {
        #|            let t = @ui_dsl.use_theme()
        #|            if is_sel() { { ..t.accent_primary, a: b'\x22' } } else { @ui_protocol.Color::rgba(0, 0, 0, 0.0) }
        #|          }),
        #|        ]),
        #|        children=[@ui_dsl.text(spec.label, size=13.5)],
        #|      )
        #|    },
        #|    render_panel~,
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "progress",
      category: "display",
      summary: "Smooth 120Hz animated linear progress bar",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned animated linear Progress bar.
        #|pub fn ui_progress(
        #|  value : () -> Float,
        #|  max~ : Float = 100.0,
        #|  width_px~ : Float = 240.0,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let fill = @ui_dsl.column(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.h(8.0),
        #|      @ui_dsl.radius(4.0),
        #|      @ui_dsl.animate(@ui_protocol.Transition::Tween(duration_ms=280.0, easing=@ui_protocol.Easing::EaseOut)),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
        #|      @ui_dsl.layout_dyn(fn() {
        #|        let frac = if max > (0.0 : Float) { value() / max } else { (0.0 : Float) }
        #|        let c = if frac < (0.0 : Float) { (0.0 : Float) } else if frac > (1.0 : Float) { (1.0 : Float) } else { frac }
        #|        { ..@ui_protocol.LayoutStyle::empty(), width: Some(@ui_protocol.Size::Px(width_px * c)), height: Some(@ui_protocol.Size::Px(8.0)) }
        #|      }),
        #|    ]),
        #|  )
        #|  @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w(width_px),
        #|      @ui_dsl.h(8.0),
        #|      @ui_dsl.radius(4.0),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        #|    ]),
        #|    test_id?,
        #|    children=[fill],
        #|  )
        #|}
        #|
      ),
    },
  ]
}
