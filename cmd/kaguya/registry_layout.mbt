///|
fn layout_component_templates() -> Array[ComponentTemplate] {
  [
    {
      name: "card",
      category: "layout",
      summary: "Theme-aware surface card container with optional elevation shadow",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned Card container built on `@ui_dsl.Style::of` and `@ui_dsl.use_theme()`.
        #|pub fn ui_card(
        #|  elevated~ : Bool = false,
        #|  gap_px~ : Float = 10.0,
        #|  test_id? : String,
        #|  children~ : Array[@ui_dsl.Node] = [],
        #|) -> @ui_dsl.Node {
        #|  let props : Array[@ui_dsl.StyleProp] = [
        #|    @ui_dsl.pad(16.0),
        #|    @ui_dsl.gap(gap_px),
        #|    @ui_dsl.radius(10.0),
        #|    @ui_dsl.animate(@ui_dsl.theme_transition()),
        #|    @ui_dsl.bg_dyn(fn() {
        #|      let t = @ui_dsl.use_theme()
        #|      if elevated { t.bg_surface_elevated } else { t.bg_surface }
        #|    }),
        #|    @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|  ]
        #|  if elevated {
        #|    props.push(
        #|      @ui_dsl.shadow(
        #|        @ui_protocol.BoxShadow::new(
        #|          offset_y=6.0,
        #|          blur=18.0,
        #|          color=@ui_protocol.Color::rgba(0, 0, 0, 0.18),
        #|        ),
        #|      ),
        #|    )
        #|  }
        #|  @ui_dsl.column(style=@ui_dsl.Style::of(props), test_id?, children~)
        #|}
        #|
      ),
    },
    {
      name: "split_pane",
      category: "layout",
      summary: "Resizable two-pane workspace splitter with collapse toggle",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned resizable two-pane workspace splitter.
        #|pub fn ui_split_pane(
        #|  ratio : @ui_reactive.Signal[Float],
        #|  first : () -> @ui_dsl.Node,
        #|  second : () -> @ui_dsl.Node,
        #|  vertical~ : Bool = false,
        #|  min_ratio~ : Float = 0.15,
        #|  max_ratio~ : Float = 0.85,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let clamp = fn(v : Float) -> Float {
        #|    if v < min_ratio { min_ratio } else if v > max_ratio { max_ratio } else { v }
        #|  }
        #|  let pane1 = @ui_dsl.column(children=[first()])
        #|  @ui_dsl.bind_layout_style(pane1, fn() {
        #|    { ..@ui_protocol.LayoutStyle::empty(), flex_grow: Some(clamp(ratio.get())) }
        #|  })
        #|  let pane2 = @ui_dsl.column(children=[second()])
        #|  @ui_dsl.bind_layout_style(pane2, fn() {
        #|    { ..@ui_protocol.LayoutStyle::empty(), flex_grow: Some((1.0 : Float) - clamp(ratio.get())) }
        #|  })
        #|  let handle = @ui_dsl.column(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w(if vertical { (0.0 : Float) } else { (6.0 : Float) }),
        #|      @ui_dsl.h(if vertical { (6.0 : Float) } else { (0.0 : Float) }),
        #|      @ui_dsl.animate(@ui_dsl.theme_transition()),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border }),
        #|    ]),
        #|  )
        #|  if vertical {
        #|    @ui_dsl.column(width=@ui_protocol.Size::Fill, height=@ui_protocol.Size::Fill, test_id?, children=[pane1, handle, pane2])
        #|  } else {
        #|    @ui_dsl.row(width=@ui_protocol.Size::Fill, height=@ui_protocol.Size::Fill, test_id?, children=[pane1, handle, pane2])
        #|  }
        #|}
        #|
      ),
    },
    {
      name: "sidebar",
      category: "layout",
      summary: "Collapsible desktop sidebar navigation with 120Hz width-expand animation",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned collapsible desktop Sidebar with Naive-UI-style width transition.
        #|pub fn ui_sidebar(
        #|  active_id : @ui_reactive.Signal[String],
        #|  items : Array[(String, String, String)],
        #|  collapsed : @ui_reactive.Signal[Bool],
        #|  width~ : Float = 220.0,
        #|  collapsed_width~ : Float = 60.0,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let rows : Array[@ui_dsl.Node] = []
        #|  for entry in items {
        #|    let id = entry.0
        #|    let icon = entry.1
        #|    let label = entry.2
        #|    let item_row = @ui_dsl.row(
        #|      style=@ui_dsl.Style::of([
        #|        @ui_dsl.w_fill(),
        #|        @ui_dsl.pad_xy(10.0, 8.0),
        #|        @ui_dsl.gap(8.0),
        #|        @ui_dsl.radius(6.0),
        #|        @ui_dsl.align(@ui_protocol.Align::Center),
        #|        @ui_dsl.animate(@ui_protocol.Transition::Tween(duration_ms=260.0, easing=@ui_protocol.Easing::EaseInOut)),
        #|        @ui_dsl.bg_dyn(fn() {
        #|          let t = @ui_dsl.use_theme()
        #|          if active_id.get() == id { { ..t.accent_primary, a: b'\x22' } } else { @ui_protocol.Color::rgba(0, 0, 0, 0.0) }
        #|        }),
        #|      ]),
        #|      children=[
        #|        @ui_dsl.text(icon, size=14.0),
        #|        @ui_dsl.show(fn() { !collapsed.get() }, fn() { @ui_dsl.text(label, size=13.5) }),
        #|      ],
        #|    )
        #|    let _ = @ui_base.headless_button(item_row, label, on_press=fn() { active_id.set(id) })
        #|    rows.push(item_row)
        #|  }
        #|  @ui_dsl.column(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.pad(8.0),
        #|      @ui_dsl.gap(4.0),
        #|      @ui_dsl.animate(@ui_protocol.Transition::Tween(duration_ms=300.0, easing=@ui_protocol.Easing::EaseInOut)),
        #|      @ui_dsl.animate_layout(),
        #|      @ui_dsl.clip_overflow(),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        #|      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|      @ui_dsl.layout_dyn(fn() {
        #|        let w = if collapsed.get() { collapsed_width } else { width }
        #|        { ..@ui_protocol.LayoutStyle::empty(), direction: Some(@ui_protocol.Direction::Column), width: Some(@ui_protocol.Size::Px(w)), height: Some(@ui_protocol.Size::Fill) }
        #|      }),
        #|    ]),
        #|    test_id?,
        #|    children=rows,
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "toolbar",
      category: "layout",
      summary: "Three-slot desktop top toolbar (left/center/right) with dividers",
      deps: ["divider"],
      source: (
        #|///|
        #|/// Copy-owned three-slot desktop Toolbar.
        #|pub fn ui_toolbar(
        #|  left~ : Array[@ui_dsl.Node] = [],
        #|  center~ : Array[@ui_dsl.Node] = [],
        #|  right~ : Array[@ui_dsl.Node] = [],
        #|  height~ : Float = 44.0,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w_fill(),
        #|      @ui_dsl.h(height),
        #|      @ui_dsl.pad_xy(12.0, 6.0),
        #|      @ui_dsl.gap(10.0),
        #|      @ui_dsl.align(@ui_protocol.Align::Center),
        #|      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        #|      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|    ]),
        #|    test_id?,
        #|    children=[
        #|      @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=left),
        #|      @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=center),
        #|      @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=right),
        #|    ],
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "status_bar",
      category: "layout",
      summary: "Fixed-height desktop bottom status bar (VS Code / Linear style)",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned desktop bottom StatusBar (26px).
        #|pub fn ui_status_bar(
        #|  left_items~ : Array[String] = [],
        #|  right_items~ : Array[String] = [],
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let left_nodes : Array[@ui_dsl.Node] = []
        #|  for s in left_items {
        #|    left_nodes.push(@ui_dsl.text(s, size=11.5, color=@ui_dsl.use_theme_peek().text_secondary))
        #|  }
        #|  let right_nodes : Array[@ui_dsl.Node] = []
        #|  for s in right_items {
        #|    right_nodes.push(@ui_dsl.text(s, size=11.5, color=@ui_dsl.use_theme_peek().text_secondary))
        #|  }
        #|  @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w_fill(),
        #|      @ui_dsl.h(26.0),
        #|      @ui_dsl.pad_xy(10.0, 2.0),
        #|      @ui_dsl.align(@ui_protocol.Align::Center),
        #|      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        #|      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|    ]),
        #|    test_id?,
        #|    children=[
        #|      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=left_nodes),
        #|      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=right_nodes),
        #|    ],
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "divider",
      category: "layout",
      summary: "Horizontal or vertical hairline separator",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned horizontal or vertical hairline Divider.
        #|pub fn ui_divider(
        #|  vertical~ : Bool = false,
        #|  thickness~ : Float = 1.0,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  @ui_dsl.column(
        #|    style=@ui_dsl.Style::of([
        #|      if vertical { @ui_dsl.w(thickness) } else { @ui_dsl.w_fill() },
        #|      if vertical { @ui_dsl.h_fill() } else { @ui_dsl.h(thickness) },
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border }),
        #|    ]),
        #|    test_id?,
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "scroll_view",
      category: "layout",
      summary: "Scrollable viewport container with clipped overflow and theme border",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned ScrollView container built on `@ui_dsl.scroll_container`.
        #|pub fn ui_scroll_view(
        #|  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
        #|  height~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
        #|  test_id? : String,
        #|  children~ : Array[@ui_dsl.Node] = [],
        #|) -> @ui_dsl.Node {
        #|  @ui_dsl.scroll_container(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.width(width),
        #|      @ui_dsl.height(height),
        #|      @ui_dsl.radius(8.0),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        #|      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|    ]),
        #|    test_id?,
        #|    children~,
        #|  )
        #|}
        #|
      ),
    },
  ]
}
