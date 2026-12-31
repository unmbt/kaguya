///|
fn feedback_component_templates() -> Array[ComponentTemplate] {
  [
    {
      name: "dialog",
      category: "overlay",
      summary: "Modal dialog built on ui_base.headless_dialog with fade-in-scale-up animation",
      deps: ["button"],
      source: (
        #|///|
        #|/// Copy-owned Dialog built on `@ui_base.headless_dialog` with Naive UI scale-up animation.
        #|pub fn ui_dialog(
        #|  open : @ui_reactive.Signal[Bool],
        #|  title~ : String = "Dialog",
        #|  on_close~ : () -> Unit = fn() {  },
        #|  children~ : () -> Array[@ui_dsl.Node] = fn() { [] },
        #|) -> @ui_dsl.Node {
        #|  @ui_base.headless_dialog(open, title~, on_close~, render=fn(_trap, close) {
        #|    let panel = @ui_dsl.overlay(
        #|      style=@ui_dsl.Style::card(elevated=true),
        #|      position=@ui_protocol.PositionMode::Fixed,
        #|      z_index=500,
        #|      children=[
        #|        @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
        #|          @ui_dsl.text(title, size=17.0, weight=@ui_protocol.FontWeight::SemiBold),
        #|          ui_button("Close", secondary=true, on_click=close),
        #|        ]),
        #|        @ui_dsl.column(gap=8.0, children=children()),
        #|      ],
        #|    )
        #|    @ui_dsl.animate_enter(panel, from_opacity=0.0, from_ty=-8.0, transition=@ui_protocol.Transition::Tween(duration_ms=220.0, easing=@ui_protocol.Easing::EaseOut))
        #|    panel
        #|  })
        #|}
        #|
      ),
    },
    {
      name: "drawer",
      category: "overlay",
      summary: "Slide-over sheet panel with 120Hz spring slide-in and deferred exit",
      deps: ["button"],
      source: (
        #|///|
        #|/// Copy-owned slide-over Drawer with Naive UI slide-in transition.
        #|pub fn ui_drawer(
        #|  open : @ui_reactive.Signal[Bool],
        #|  title~ : String = "Panel",
        #|  width_px~ : Float = 360.0,
        #|  test_id? : String,
        #|  children~ : () -> Array[@ui_dsl.Node] = fn() { [] },
        #|) -> @ui_dsl.Node {
        #|  @ui_dsl.show(fn() { open.get() }, exit_transition=@ui_protocol.Transition::Tween(duration_ms=220.0, easing=@ui_protocol.Easing::EaseIn), fn() {
        #|    let sheet = @ui_dsl.overlay(
        #|      position=@ui_protocol.PositionMode::Fixed,
        #|      right=0.0,
        #|      top=0.0,
        #|      bottom=0.0,
        #|      width=@ui_protocol.Size::Px(width_px),
        #|      z_index=600,
        #|      style=@ui_dsl.Style::card(elevated=true),
        #|      test_id?,
        #|      children=[
        #|        @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
        #|          @ui_dsl.text(title, size=16.0, weight=@ui_protocol.FontWeight::SemiBold),
        #|          ui_button("Close", secondary=true, on_click=fn() { open.set(false) }),
        #|        ]),
        #|        @ui_dsl.column(gap=8.0, children=children()),
        #|      ],
        #|    )
        #|    @ui_dsl.animate_enter(sheet, from_opacity=0.0, from_tx=32.0, transition=@ui_protocol.Transition::Tween(duration_ms=300.0, easing=@ui_protocol.Easing::EaseOut))
        #|    sheet
        #|  })
        #|}
        #|
      ),
    },
    {
      name: "alert_dialog",
      category: "overlay",
      summary: "Destructive confirmation modal composing dialog + button",
      deps: ["button", "dialog"],
      source: (
        #|///|
        #|/// Copy-owned confirmation AlertDialog composing `ui_dialog` and `ui_button`.
        #|pub fn ui_alert_dialog(
        #|  open : @ui_reactive.Signal[Bool],
        #|  title~ : String,
        #|  description~ : String,
        #|  confirm_label~ : String = "Confirm",
        #|  cancel_label~ : String = "Cancel",
        #|  on_confirm~ : () -> Unit,
        #|) -> @ui_dsl.Node {
        #|  ui_dialog(open, title~, children=fn() {
        #|    [
        #|      @ui_dsl.text(description, size=13.5, color=@ui_dsl.use_theme_peek().text_secondary),
        #|      @ui_dsl.row(gap=8.0, justify=@ui_protocol.Justify::End, children=[
        #|        ui_button(cancel_label, secondary=true, on_click=fn() { open.set(false) }),
        #|        ui_button(confirm_label, destructive=true, on_click=fn() {
        #|          open.set(false)
        #|          on_confirm()
        #|        }),
        #|      ]),
        #|    ]
        #|  })
        #|}
        #|
      ),
    },
    {
      name: "popconfirm",
      category: "overlay",
      summary: "Inline confirmation popover with fade-in-scale-up animation",
      deps: ["button"],
      source: (
        #|///|
        #|/// Copy-owned inline Popconfirm built on `@ui_base.headless_popover`.
        #|pub fn ui_popconfirm(
        #|  trigger_label : String,
        #|  message : String,
        #|  on_confirm~ : () -> Unit,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  @ui_base.headless_popover(
        #|    test_id?,
        #|    render_trigger=fn(_open, toggle) { ui_button(trigger_label, secondary=true, on_click=toggle) },
        #|    render_content=fn(close) {
        #|      let panel = @ui_dsl.column(
        #|        style=@ui_dsl.Style::card(elevated=true),
        #|        children=[
        #|          @ui_dsl.text(message, size=13.0),
        #|          @ui_dsl.row(gap=6.0, justify=@ui_protocol.Justify::End, children=[
        #|            ui_button("Cancel", secondary=true, on_click=close),
        #|            ui_button("Confirm", destructive=true, on_click=fn() { close(); on_confirm() }),
        #|          ]),
        #|        ],
        #|      )
        #|      @ui_dsl.animate_enter(panel, from_opacity=0.0, from_ty=-4.0, transition=@ui_protocol.Transition::Tween(duration_ms=200.0, easing=@ui_protocol.Easing::EaseOut))
        #|      panel
        #|    },
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "command_palette",
      category: "overlay",
      summary: "Ctrl+K command palette with instant search and animated results",
      deps: ["dialog", "text_input"],
      source: (
        #|///|
        #|/// Copy-owned CommandPalette composing `ui_dialog` and `ui_text_input`.
        #|pub fn ui_command_palette(
        #|  open : @ui_reactive.Signal[Bool],
        #|  commands : Array[(String, String, () -> Unit)],
        #|  placeholder~ : String = "Type a command...",
        #|) -> @ui_dsl.Node {
        #|  let query = @ui_reactive.use_signal("")
        #|  let matches = fn() {
        #|    let q = query.get().to_lower()
        #|    if q.is_empty() { return commands }
        #|    let out : Array[(String, String, () -> Unit)] = []
        #|    for item in commands {
        #|      if item.1.to_lower().contains(q) { out.push(item) }
        #|    }
        #|    out
        #|  }
        #|  ui_dialog(open, title="Command Palette", children=fn() {
        #|    [
        #|      ui_text_input(query, placeholder~),
        #|      @ui_dsl.for_each(matches, key=fn(c) { c.0 }, fn(cmd) {
        #|        let row = @ui_dsl.row(
        #|          style=@ui_dsl.Style::of([
        #|            @ui_dsl.w_fill(),
        #|            @ui_dsl.pad_xy(10.0, 7.0),
        #|            @ui_dsl.radius(6.0),
        #|            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        #|          ]),
        #|          children=[@ui_dsl.text(cmd.1, size=13.5)],
        #|        )
        #|        @ui_base.headless_button(row, cmd.1, on_press=fn() {
        #|          open.set(false)
        #|          query.set("")
        #|          (cmd.2)()
        #|        })
        #|      }, gap=4.0),
        #|    ]
        #|  })
        #|}
        #|
      ),
    },
    {
      name: "toast",
      category: "feedback",
      summary: "Bottom-right notification toast stack with staggered slide-fade entry",
      deps: ["button"],
      source: (
        #|///|
        #|/// Copy-owned notification ToastStack with Naive UI slide-fade entrance.
        #|pub fn ui_toast_stack(
        #|  items : @ui_reactive.Signal[Array[(Int32, String)]],
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  @ui_dsl.overlay(
        #|    position=@ui_protocol.PositionMode::Fixed,
        #|    right=16.0,
        #|    bottom=16.0,
        #|    z_index=900,
        #|    test_id?,
        #|    children=[
        #|      @ui_dsl.for_each(
        #|        fn() { items.get() },
        #|        key=fn(it) { it.0 },
        #|        fn(it) {
        #|          let id = it.0
        #|          @ui_dsl.row(
        #|            style=@ui_dsl.Style::card(elevated=true),
        #|            children=[
        #|              @ui_dsl.text(it.1, size=13.5),
        #|              ui_button("×", secondary=true, on_click=fn() {
        #|                items.update(fn(arr) {
        #|                  let kept : Array[(Int32, String)] = []
        #|                  for x in arr { if x.0 != id { kept.push(x) } }
        #|                  kept
        #|                })
        #|              }),
        #|            ],
        #|          )
        #|        },
        #|        gap=8.0,
        #|        stagger_ms=30.0,
        #|        enter_ty=8.0,
        #|        enter_transition=@ui_protocol.Transition::Tween(duration_ms=260.0, easing=@ui_protocol.Easing::EaseOut),
        #|      ),
        #|    ],
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "tooltip",
      category: "overlay",
      summary: "Hover tooltip overlay with fade-in-scale-up transition",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned hover Tooltip with Naive UI fade-in-scale-up animation.
        #|pub fn ui_tooltip(
        #|  tip : String,
        #|  trigger : @ui_dsl.Node,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let visible = @ui_reactive.use_signal(false)
        #|  let show_hid = @ui_protocol.register_handler(fn(_) { visible.set(true) })
        #|  let hide_hid = @ui_protocol.register_handler(fn(_) { visible.set(false) })
        #|  @ui_protocol.emit_bind_event(trigger.id, @ui_protocol.EventKind::PointerMove, show_hid)
        #|  @ui_protocol.emit_bind_event(trigger.id, @ui_protocol.EventKind::Click, hide_hid)
        #|  @ui_dsl.column(position=@ui_protocol.PositionMode::Relative, test_id?, children=[
        #|    trigger,
        #|    @ui_dsl.show(fn() { visible.get() }, exit_transition=@ui_protocol.Transition::Tween(duration_ms=160.0, easing=@ui_protocol.Easing::EaseIn), fn() {
        #|      let bubble = @ui_dsl.overlay(
        #|        position=@ui_protocol.PositionMode::Absolute,
        #|        top=-30.0,
        #|        z_index=800,
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.pad_xy(8.0, 4.0),
        #|          @ui_dsl.radius(6.0),
        #|          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
        #|          @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|        ]),
        #|        children=[@ui_dsl.text(tip, size=11.5)],
        #|      )
        #|      @ui_dsl.animate_enter(bubble, from_opacity=0.0, from_ty=4.0, transition=@ui_protocol.Transition::Tween(duration_ms=180.0, easing=@ui_protocol.Easing::EaseOut))
        #|      bubble
        #|    }),
        #|  ])
        #|}
        #|
      ),
    },
    {
      name: "dropdown_menu",
      category: "overlay",
      summary: "Action dropdown menu built on ui_base.headless_popover with fade-scale entry",
      deps: ["button"],
      source: (
        #|///|
        #|/// Copy-owned DropdownMenu with Naive UI fade-in-scale-up popover.
        #|pub fn ui_dropdown_menu(
        #|  label : String,
        #|  items : Array[(String, () -> Unit)],
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  @ui_base.headless_popover(
        #|    test_id?,
        #|    render_trigger=fn(_open, toggle) { ui_button(label, secondary=true, on_click=toggle) },
        #|    render_content=fn(close) {
        #|      let rows : Array[@ui_dsl.Node] = []
        #|      for it in items {
        #|        let entry = it
        #|        let row = @ui_dsl.row(
        #|          style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.pad_xy(10.0, 6.0), @ui_dsl.radius(5.0)]),
        #|          children=[@ui_dsl.text(entry.0, size=13.0)],
        #|        )
        #|        rows.push(@ui_base.headless_button(row, entry.0, on_press=fn() { close(); (entry.1)() }))
        #|      }
        #|      let panel = @ui_dsl.column(style=@ui_dsl.Style::card(elevated=true), children=rows)
        #|      @ui_dsl.animate_enter(panel, from_opacity=0.0, from_ty=-4.0, transition=@ui_protocol.Transition::Tween(duration_ms=200.0, easing=@ui_protocol.Easing::EaseOut))
        #|      panel
        #|    },
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "context_menu",
      category: "overlay",
      summary: "Floating right-click context menu positioned at cursor coordinates",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned floating ContextMenu positioned at `(anchor_x, anchor_y)`.
        #|pub fn ui_context_menu(
        #|  open : @ui_reactive.Signal[Bool],
        #|  items : Array[(String, () -> Unit)],
        #|  anchor_x~ : Float = 0.0,
        #|  anchor_y~ : Float = 0.0,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  @ui_dsl.show(fn() { open.get() }, exit_transition=@ui_protocol.Transition::Tween(duration_ms=180.0, easing=@ui_protocol.Easing::EaseIn), fn() {
        #|    let rows : Array[@ui_dsl.Node] = []
        #|    for it in items {
        #|      let entry = it
        #|      let row = @ui_dsl.row(
        #|        style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.pad_xy(10.0, 6.0), @ui_dsl.radius(5.0)]),
        #|        children=[@ui_dsl.text(entry.0, size=13.0)],
        #|      )
        #|      rows.push(@ui_base.headless_button(row, entry.0, on_press=fn() { open.set(false); (entry.1)() }))
        #|    }
        #|    let panel = @ui_dsl.overlay(
        #|      position=@ui_protocol.PositionMode::Fixed,
        #|      left=anchor_x,
        #|      top=anchor_y,
        #|      z_index=750,
        #|      style=@ui_dsl.Style::card(elevated=true),
        #|      test_id?,
        #|      children=rows,
        #|    )
        #|    @ui_dsl.animate_enter(panel, from_opacity=0.0, from_ty=-4.0, transition=@ui_protocol.Transition::Tween(duration_ms=180.0, easing=@ui_protocol.Easing::EaseOut))
        #|    panel
        #|  })
        #|}
        #|
      ),
    },
    {
      name: "alert",
      category: "feedback",
      summary: "Closable inline alert banner with Naive UI fade-in-height-expand exit",
      deps: ["button"],
      source: (
        #|///|
        #|/// Copy-owned inline Alert banner with Naive UI fade-collapse dismissal.
        #|pub fn ui_alert(
        #|  title : String,
        #|  description~ : String = "",
        #|  closable~ : Bool = false,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let visible = @ui_reactive.use_signal(true)
        #|  @ui_dsl.show(fn() { visible.get() }, exit_transition=@ui_protocol.Transition::Tween(duration_ms=300.0, easing=@ui_protocol.Easing::EaseInOut), fn() {
        #|    let row_children : Array[@ui_dsl.Node] = [
        #|      @ui_dsl.column(gap=2.0, flex_grow=1.0, children=[
        #|        @ui_dsl.text(title, size=13.5, weight=@ui_protocol.FontWeight::SemiBold),
        #|        @ui_dsl.show(fn() { !description.is_empty() }, fn() {
        #|          @ui_dsl.text(description, size=12.5, color=@ui_dsl.use_theme_peek().text_secondary)
        #|        }),
        #|      ]),
        #|    ]
        #|    if closable {
        #|      row_children.push(ui_button("×", secondary=true, on_click=fn() { visible.set(false) }))
        #|    }
        #|    let banner = @ui_dsl.row(
        #|      style=@ui_dsl.Style::of([
        #|        @ui_dsl.w_fill(),
        #|        @ui_dsl.pad_xy(14.0, 10.0),
        #|        @ui_dsl.gap(10.0),
        #|        @ui_dsl.radius(8.0),
        #|        @ui_dsl.align(@ui_protocol.Align::Center),
        #|        @ui_dsl.bg_dyn(fn() { { ..@ui_dsl.use_theme().accent_primary, a: b'\x18' } }),
        #|        @ui_dsl.border_dyn(fn() { ((1.0 : Float), { ..@ui_dsl.use_theme().accent_primary, a: b'\x66' }) }),
        #|      ]),
        #|      test_id?,
        #|      children=row_children,
        #|    )
        #|    @ui_dsl.animate_enter(banner, from_opacity=0.0, from_ty=-4.0, transition=@ui_protocol.Transition::Tween(duration_ms=260.0, easing=@ui_protocol.Easing::EaseOut))
        #|    @ui_dsl.with_semantics(banner, role=@ui_protocol.A11yRole::Alert, label=title)
        #|  })
        #|}
        #|
      ),
    },
    {
      name: "spinner",
      category: "feedback",
      summary: "Render-thread 120Hz staggered loading spinner indicator",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned render-thread Spinner indicator (zero Signal timers).
        #|pub fn ui_spinner(label~ : String = "", test_id? : String) -> @ui_dsl.Node {
        #|  let dots : Array[@ui_dsl.Node] = []
        #|  for i in 0..<3 {
        #|    let dot = @ui_dsl.column(
        #|      style=@ui_dsl.Style::of([
        #|        @ui_dsl.w(6.0),
        #|        @ui_dsl.h(6.0),
        #|        @ui_dsl.radius(3.0),
        #|        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
        #|      ]),
        #|    )
        #|    @ui_dsl.animate_enter(dot, from_opacity=0.15, from_ty=-6.0, delay_ms=Float::from_int(i) * 90.0, transition=@ui_protocol.Transition::spring_duration(duration_s=0.22, bounce=0.18))
        #|    dots.push(dot)
        #|  }
        #|  let children : Array[@ui_dsl.Node] = [@ui_dsl.row(gap=4.0, align=@ui_protocol.Align::Center, children=dots)]
        #|  if !label.is_empty() {
        #|    children.push(@ui_dsl.text(label, size=13.0, color=@ui_dsl.use_theme_peek().text_secondary))
        #|  }
        #|  @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, test_id?, children~)
        #|}
        #|
      ),
    },
    {
      name: "result_view",
      category: "feedback",
      summary: "Operation outcome view (success/error/404) with spring emblem animation",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned ResultView outcome panel with spring emblem entrance.
        #|pub fn ui_result_view(
        #|  glyph : String,
        #|  title : String,
        #|  subtitle~ : String = "",
        #|  actions~ : Array[@ui_dsl.Node] = [],
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let emblem = @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w(56.0),
        #|      @ui_dsl.h(56.0),
        #|      @ui_dsl.radius(28.0),
        #|      @ui_dsl.align(@ui_protocol.Align::Center),
        #|      @ui_dsl.justify(@ui_protocol.Justify::Center),
        #|      @ui_dsl.bg_dyn(fn() { { ..@ui_dsl.use_theme().success, a: b'\x22' } }),
        #|    ]),
        #|    children=[@ui_dsl.text(glyph, size=22.0, weight=@ui_protocol.FontWeight::Bold)],
        #|  )
        #|  @ui_dsl.animate_enter(emblem, from_opacity=0.0, from_ty=-8.0, transition=@ui_protocol.Transition::spring_duration(duration_s=0.22, bounce=0.18))
        #|  @ui_dsl.column(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w_fill(),
        #|      @ui_dsl.pad(28.0),
        #|      @ui_dsl.gap(10.0),
        #|      @ui_dsl.radius(12.0),
        #|      @ui_dsl.align(@ui_protocol.Align::Center),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        #|      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|    ]),
        #|    test_id?,
        #|    children=[
        #|      emblem,
        #|      @ui_dsl.text(title, size=18.0, weight=@ui_protocol.FontWeight::Bold),
        #|      @ui_dsl.show(fn() { !subtitle.is_empty() }, fn() { @ui_dsl.text(subtitle, size=13.5, color=@ui_dsl.use_theme_peek().text_secondary) }),
        #|      @ui_dsl.row(gap=8.0, children=actions),
        #|    ],
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "breadcrumb",
      category: "navigation",
      summary: "Hierarchical breadcrumb trail with clickable segments",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned Breadcrumb navigation trail.
        #|pub fn ui_breadcrumb(
        #|  items : Array[(String, () -> Unit)],
        #|  separator~ : String = "/",
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let nodes : Array[@ui_dsl.Node] = []
        #|  for i in 0..<items.length() {
        #|    if i > 0 {
        #|      nodes.push(@ui_dsl.text(separator, size=12.0, color=@ui_dsl.use_theme_peek().text_muted))
        #|    }
        #|    let item = items[i]
        #|    let link = @ui_dsl.row(style=@ui_dsl.Style::of([@ui_dsl.pad_xy(4.0, 2.0), @ui_dsl.radius(4.0)]), children=[
        #|      @ui_dsl.text(item.0, size=13.0),
        #|    ])
        #|    nodes.push(@ui_base.headless_button(link, item.0, on_press=item.1))
        #|  }
        #|  @ui_dsl.row(gap=4.0, align=@ui_protocol.Align::Center, test_id?, children=nodes)
        #|}
        #|
      ),
    },
    {
      name: "pagination",
      category: "navigation",
      summary: "Page switcher with prev/next controls and reactive indicator",
      deps: ["button"],
      source: (
        #|///|
        #|/// Copy-owned Pagination bar.
        #|pub fn ui_pagination(
        #|  page : @ui_reactive.Signal[Int32],
        #|  total_pages : Int32,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  @ui_dsl.row(
        #|    gap=8.0,
        #|    align=@ui_protocol.Align::Center,
        #|    test_id?,
        #|    children=[
        #|      ui_button("Prev", secondary=true, on_click=fn() {
        #|        let p = page.peek()
        #|        if p > 1 { page.set(p - 1) }
        #|      }),
        #|      @ui_dsl.text_dyn(fn() { "Page \{page.get()} / \{total_pages}" }, size=13.0),
        #|      ui_button("Next", secondary=true, on_click=fn() {
        #|        let p = page.peek()
        #|        if p < total_pages { page.set(p + 1) }
        #|      }),
        #|    ],
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "segmented_control",
      category: "navigation",
      summary: "Pill-style segmented option switcher with smooth active highlight",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned SegmentedControl with smooth active pill transition.
        #|pub fn ui_segmented_control(
        #|  selected : @ui_reactive.Signal[String],
        #|  options : Array[(String, String)],
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let pills : Array[@ui_dsl.Node] = []
        #|  for opt in options {
        #|    let val = opt.0
        #|    let lbl = opt.1
        #|    let pill = @ui_dsl.row(
        #|      style=@ui_dsl.Style::of([
        #|        @ui_dsl.pad_xy(12.0, 6.0),
        #|        @ui_dsl.radius(6.0),
        #|        @ui_dsl.animate(@ui_protocol.Transition::spring_duration(duration_s=0.2, bounce=0.14)),
        #|        @ui_dsl.bg_dyn(fn() {
        #|          let t = @ui_dsl.use_theme()
        #|          if selected.get() == val { t.bg_surface_elevated } else { @ui_protocol.Color::rgba(0, 0, 0, 0.0) }
        #|        }),
        #|      ]),
        #|      children=[@ui_dsl.text(lbl, size=13.0)],
        #|    )
        #|    pills.push(@ui_base.headless_button(pill, lbl, on_press=fn() { selected.set(val) }))
        #|  }
        #|  @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.pad(3.0),
        #|      @ui_dsl.gap(3.0),
        #|      @ui_dsl.radius(8.0),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        #|    ]),
        #|    test_id?,
        #|    children=pills,
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "steps",
      category: "navigation",
      summary: "Multi-step wizard progress bar with icon-switch indicator animations",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned multi-step wizard Steps bar with Naive UI icon-switch transitions.
        #|pub fn ui_steps(
        #|  current : @ui_reactive.Signal[Int32],
        #|  titles : Array[String],
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let nodes : Array[@ui_dsl.Node] = []
        #|  for i in 0..<titles.length() {
        #|    let idx = i
        #|    let dot = @ui_dsl.row(
        #|      style=@ui_dsl.Style::of([
        #|        @ui_dsl.w(24.0),
        #|        @ui_dsl.h(24.0),
        #|        @ui_dsl.radius(12.0),
        #|        @ui_dsl.align(@ui_protocol.Align::Center),
        #|        @ui_dsl.justify(@ui_protocol.Justify::Center),
        #|        @ui_dsl.animate(@ui_protocol.Transition::Tween(duration_ms=240.0, easing=@ui_protocol.Easing::EaseInOut)),
        #|        @ui_dsl.bg_dyn(fn() {
        #|          let t = @ui_dsl.use_theme()
        #|          let cur = current.get()
        #|          if idx == cur { t.accent_primary } else if idx < cur { { ..t.success, a: b'\x26' } } else { t.bg_surface_secondary }
        #|        }),
        #|      ]),
        #|      children=[
        #|        @ui_dsl.text_dyn(fn() { if idx < current.get() { "✓" } else { "\{idx + 1}" } }, size=12.0),
        #|      ],
        #|    )
        #|    nodes.push(@ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[dot, @ui_dsl.text(titles[i], size=13.0)]))
        #|  }
        #|  @ui_dsl.row(gap=16.0, align=@ui_protocol.Align::Center, test_id?, children=nodes)
        #|}
        #|
      ),
    },
  ]
}
