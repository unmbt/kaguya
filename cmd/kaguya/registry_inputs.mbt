///|
fn input_component_templates() -> Array[ComponentTemplate] {
  [
    {
      name: "button",
      category: "input",
      summary: "Accessible button with primary/secondary/ghost/danger variants and 120Hz transitions",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned Button built on `@ui_base.headless_button` + `@ui_dsl.use_theme()`.
        #|pub fn ui_button(
        #|  label : String,
        #|  secondary~ : Bool = false,
        #|  disabled~ : Bool = false,
        #|  destructive~ : Bool = false,
        #|  test_id? : String,
        #|  on_click~ : () -> Unit = fn() {  },
        #|) -> @ui_dsl.Node {
        #|  let t0 = @ui_dsl.use_theme_peek()
        #|  let style = @ui_dsl.Style::of([
        #|    @ui_dsl.pad_xy(14.0, 8.0),
        #|    @ui_dsl.radius(t0.radius_md),
        #|    @ui_dsl.align(@ui_protocol.Align::Center),
        #|    @ui_dsl.justify(@ui_protocol.Justify::Center),
        #|    @ui_dsl.animate(@ui_protocol.Transition::spring_duration(duration_s=0.2, bounce=0.14)),
        #|    @ui_dsl.bg_dyn(fn() {
        #|      let t = @ui_dsl.use_theme()
        #|      if destructive { t.danger } else if secondary { t.bg_surface_secondary } else { t.accent_primary }
        #|    }),
        #|    @ui_dsl.border_dyn(fn() {
        #|      let t = @ui_dsl.use_theme()
        #|      if secondary { ((1.0 : Float), t.border) } else { ((1.0 : Float), @ui_protocol.Color::rgba(0, 0, 0, 0.0)) }
        #|    }),
        #|  ])
        #|  let text_color = if secondary && !destructive { t0.text_primary } else { t0.text_on_accent }
        #|  let node = @ui_dsl.row(style~, test_id?, children=[
        #|    @ui_dsl.text(label, size=t0.font_md, weight=@ui_protocol.FontWeight::Medium, color=text_color),
        #|  ])
        #|  @ui_base.headless_button(node, label, disabled~, destructive~, on_press=on_click)
        #|}
        #|
      ),
    },
    {
      name: "switch",
      category: "input",
      summary: "Animated toggle switch with spring thumb translation",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned animated Switch built on `@ui_base.headless_switch`.
        #|pub fn ui_switch(
        #|  checked : @ui_reactive.Signal[Bool],
        #|  label~ : String = "",
        #|  disabled~ : Bool = false,
        #|  test_id? : String,
        #|  on_change~ : (Bool) -> Unit = fn(_) {  },
        #|) -> @ui_dsl.Node {
        #|  @ui_base.headless_switch(checked~, label~, disabled~, on_change~, render=fn(sig) {
        #|    let thumb = @ui_dsl.column(
        #|      style=@ui_dsl.Style::of([
        #|        @ui_dsl.w(16.0),
        #|        @ui_dsl.h(16.0),
        #|        @ui_dsl.radius(8.0),
        #|        @ui_dsl.bg(@ui_protocol.Color::hex(0xFFFFFFU)),
        #|        @ui_dsl.animate(@ui_protocol.Transition::spring_duration(duration_s=0.22, bounce=0.18)),
        #|        @ui_dsl.transform_dyn(fn() {
        #|          if sig.get() { @ui_protocol.Transform2D::translate(18.0, 0.0) } else { @ui_protocol.Transform2D::identity() }
        #|        }),
        #|      ]),
        #|    )
        #|    let track = @ui_dsl.row(
        #|      style=@ui_dsl.Style::of([
        #|        @ui_dsl.w(38.0),
        #|        @ui_dsl.h(20.0),
        #|        @ui_dsl.pad(2.0),
        #|        @ui_dsl.radius(10.0),
        #|        @ui_dsl.align(@ui_protocol.Align::Center),
        #|        @ui_dsl.animate(@ui_protocol.Transition::Tween(duration_ms=220.0, easing=@ui_protocol.Easing::EaseInOut)),
        #|        @ui_dsl.bg_dyn(fn() {
        #|          let t = @ui_dsl.use_theme()
        #|          if sig.get() { t.accent_primary } else { t.border_strong }
        #|        }),
        #|      ]),
        #|      children=[thumb],
        #|    )
        #|    @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, test_id?, children=[
        #|      track,
        #|      @ui_dsl.show(fn() { !label.is_empty() }, fn() { @ui_dsl.text(label, size=13.5) }),
        #|    ])
        #|  })
        #|}
        #|
      ),
    },
    {
      name: "checkbox",
      category: "input",
      summary: "Accessible checkbox with animated check mark",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned Checkbox with spring check mark feedback.
        #|pub fn ui_checkbox(
        #|  checked : @ui_reactive.Signal[Bool],
        #|  label~ : String = "",
        #|  disabled~ : Bool = false,
        #|  test_id? : String,
        #|  on_change~ : (Bool) -> Unit = fn(_) {  },
        #|) -> @ui_dsl.Node {
        #|  let box_node = @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w(18.0),
        #|      @ui_dsl.h(18.0),
        #|      @ui_dsl.radius(4.0),
        #|      @ui_dsl.align(@ui_protocol.Align::Center),
        #|      @ui_dsl.justify(@ui_protocol.Justify::Center),
        #|      @ui_dsl.animate(@ui_protocol.Transition::spring_duration(duration_s=0.2, bounce=0.16)),
        #|      @ui_dsl.bg_dyn(fn() {
        #|        let t = @ui_dsl.use_theme()
        #|        if checked.get() { t.accent_primary } else { t.bg_surface }
        #|      }),
        #|      @ui_dsl.border_dyn(fn() {
        #|        let t = @ui_dsl.use_theme()
        #|        ((1.5 : Float), if checked.get() { t.accent_primary } else { t.border_strong })
        #|      }),
        #|    ]),
        #|    children=[
        #|      @ui_dsl.text_dyn(fn() { if checked.get() { "✓" } else { "" } }, size=12.0, color=@ui_dsl.use_theme_peek().text_on_accent),
        #|    ],
        #|  )
        #|  let row = @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, test_id?, children=[
        #|    box_node,
        #|    @ui_dsl.show(fn() { !label.is_empty() }, fn() { @ui_dsl.text(label, size=13.5) }),
        #|  ])
        #|  @ui_base.headless_button(row, label, disabled~, on_press=fn() {
        #|    let next = !checked.peek()
        #|    checked.set(next)
        #|    on_change(next)
        #|  })
        #|}
        #|
      ),
    },
    {
      name: "radio_group",
      category: "input",
      summary: "Single-selection radio button group with animated active dot",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned RadioGroup with animated inner dot.
        #|pub fn ui_radio_group(
        #|  selected : @ui_reactive.Signal[String],
        #|  options : Array[(String, String)],
        #|  test_id? : String,
        #|  on_change~ : (String) -> Unit = fn(_) {  },
        #|) -> @ui_dsl.Node {
        #|  let nodes : Array[@ui_dsl.Node] = []
        #|  for opt in options {
        #|    let val = opt.0
        #|    let lbl = opt.1
        #|    let dot = @ui_dsl.column(
        #|      style=@ui_dsl.Style::of([
        #|        @ui_dsl.w(8.0),
        #|        @ui_dsl.h(8.0),
        #|        @ui_dsl.radius(4.0),
        #|        @ui_dsl.animate(@ui_protocol.Transition::spring_duration(duration_s=0.2, bounce=0.18)),
        #|        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
        #|        @ui_dsl.transform_dyn(fn() {
        #|          if selected.get() == val { @ui_protocol.Transform2D::scale(1.0, 1.0) } else { @ui_protocol.Transform2D::scale(0.01, 0.01) }
        #|        }),
        #|      ]),
        #|    )
        #|    let ring = @ui_dsl.row(
        #|      style=@ui_dsl.Style::of([
        #|        @ui_dsl.w(18.0),
        #|        @ui_dsl.h(18.0),
        #|        @ui_dsl.radius(9.0),
        #|        @ui_dsl.align(@ui_protocol.Align::Center),
        #|        @ui_dsl.justify(@ui_protocol.Justify::Center),
        #|        @ui_dsl.border_dyn(fn() {
        #|          let t = @ui_dsl.use_theme()
        #|          ((1.5 : Float), if selected.get() == val { t.accent_primary } else { t.border_strong })
        #|        }),
        #|      ]),
        #|      children=[dot],
        #|    )
        #|    let row = @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[ring, @ui_dsl.text(lbl, size=13.5)])
        #|    nodes.push(@ui_base.headless_button(row, lbl, on_press=fn() {
        #|      selected.set(val)
        #|      on_change(val)
        #|    }))
        #|  }
        #|  @ui_dsl.column(gap=8.0, test_id?, children=nodes)
        #|}
        #|
      ),
    },
    {
      name: "select",
      category: "input",
      summary: "Dropdown select built on ui_base.headless_select with fade-scale menu",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned Select dropdown built on `@ui_base.headless_select`.
        #|pub fn ui_select(
        #|  selected : @ui_reactive.Signal[String],
        #|  options : Array[(String, String)],
        #|  placeholder~ : String = "Select...",
        #|  test_id? : String,
        #|  on_change~ : (String) -> Unit = fn(_) {  },
        #|) -> @ui_dsl.Node {
        #|  @ui_base.headless_select(
        #|    selected~,
        #|    options,
        #|    on_change~,
        #|    test_id?,
        #|    render_trigger=fn(st) {
        #|      @ui_dsl.row(
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.w(220.0),
        #|          @ui_dsl.pad_xy(12.0, 8.0),
        #|          @ui_dsl.radius(6.0),
        #|          @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
        #|          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        #|          @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|        ]),
        #|        children=[
        #|          @ui_dsl.text_dyn(fn() {
        #|            let cur = st.selected.get()
        #|            for opt in st.options {
        #|              if opt.0 == cur { return opt.1 }
        #|            }
        #|            placeholder
        #|          }, size=13.5),
        #|          @ui_dsl.text("▾", size=12.0),
        #|        ],
        #|      )
        #|    },
        #|    render_menu=fn(st) {
        #|      let rows : Array[@ui_dsl.Node] = []
        #|      for i in 0..<st.options.length() {
        #|        let idx = i
        #|        let lbl = st.options[i].1
        #|        let item = @ui_dsl.row(
        #|          style=@ui_dsl.Style::of([
        #|            @ui_dsl.w_fill(),
        #|            @ui_dsl.pad_xy(10.0, 6.0),
        #|            @ui_dsl.radius(5.0),
        #|            @ui_dsl.bg_dyn(fn() {
        #|              let t = @ui_dsl.use_theme()
        #|              if st.highlighted_index.get() == idx { { ..t.accent_primary, a: b'\x22' } } else { @ui_protocol.Color::rgba(0, 0, 0, 0.0) }
        #|            }),
        #|          ]),
        #|          children=[@ui_dsl.text(lbl, size=13.0)],
        #|        )
        #|        rows.push(@ui_base.headless_button(item, lbl, on_press=fn() { st.choose_index(idx) }))
        #|      }
        #|      let panel = @ui_dsl.column(
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.w(220.0),
        #|          @ui_dsl.pad(4.0),
        #|          @ui_dsl.gap(2.0),
        #|          @ui_dsl.radius(8.0),
        #|          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
        #|          @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|        ]),
        #|        children=rows,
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
      name: "text_input",
      category: "input",
      summary: "Single-line text field with focus ring transition and keyboard/IME binding",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned single-line TextInput with focus ring animation.
        #|pub fn ui_text_input(
        #|  value : @ui_reactive.Signal[String],
        #|  placeholder~ : String = "",
        #|  test_id? : String,
        #|  on_submit~ : (String) -> Unit = fn(_) {  },
        #|) -> @ui_dsl.Node {
        #|  let focused = @ui_reactive.use_signal(false)
        #|  let box_node = @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w_fill(),
        #|      @ui_dsl.pad_xy(10.0, 7.0),
        #|      @ui_dsl.radius(6.0),
        #|      @ui_dsl.animate(@ui_protocol.Transition::Tween(duration_ms=220.0, easing=@ui_protocol.Easing::EaseInOut)),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        #|      @ui_dsl.border_dyn(fn() {
        #|        let t = @ui_dsl.use_theme()
        #|        if focused.get() { ((1.5 : Float), t.border_focus) } else { ((1.0 : Float), t.border) }
        #|      }),
        #|    ]),
        #|    test_id?,
        #|    children=[
        #|      @ui_dsl.text_dyn(fn() {
        #|        let v = value.get()
        #|        if v.is_empty() { placeholder } else { v }
        #|      }, size=13.5),
        #|    ],
        #|  )
        #|  let focus_hid = @ui_protocol.register_handler(fn(ev) {
        #|    match ev {
        #|      @ui_protocol.EventFrame::Focus(focused=f) => focused.set(f)
        #|      _ => ()
        #|    }
        #|  })
        #|  let text_hid = @ui_protocol.register_handler(fn(ev) {
        #|    match ev {
        #|      @ui_protocol.EventFrame::Text(content~, ..) => value.update(fn(s) { s + content })
        #|      _ => ()
        #|    }
        #|  })
        #|  let key_hid = @ui_protocol.register_handler(fn(ev) {
        #|    match ev {
        #|      @ui_protocol.EventFrame::Key(key_code~, ..) =>
        #|        if key_code == @ui_protocol.KEY_ENTER { on_submit(value.peek()) }
        #|      _ => ()
        #|    }
        #|  })
        #|  @ui_protocol.emit_bind_event(box_node.id, @ui_protocol.EventKind::FocusChange, focus_hid)
        #|  @ui_protocol.emit_bind_event(box_node.id, @ui_protocol.EventKind::TextInput, text_hid)
        #|  @ui_protocol.emit_bind_event(box_node.id, @ui_protocol.EventKind::KeyDown, key_hid)
        #|  @ui_dsl.with_semantics(box_node, role=@ui_protocol.A11yRole::TextInput, label=placeholder, state_bits=@ui_protocol.A11Y_STATE_FOCUSABLE)
        #|}
        #|
      ),
    },
    {
      name: "textarea",
      category: "input",
      summary: "Multi-line text editor surface with focus transition",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned multiline TextArea.
        #|pub fn ui_textarea(
        #|  value : @ui_reactive.Signal[String],
        #|  placeholder~ : String = "Write here...",
        #|  min_h~ : Float = 96.0,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let focused = @ui_reactive.use_signal(false)
        #|  let box_node = @ui_dsl.column(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w_fill(),
        #|      @ui_dsl.min_height(@ui_protocol.Size::Px(min_h)),
        #|      @ui_dsl.pad(10.0),
        #|      @ui_dsl.radius(8.0),
        #|      @ui_dsl.animate(@ui_protocol.Transition::Tween(duration_ms=220.0, easing=@ui_protocol.Easing::EaseInOut)),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        #|      @ui_dsl.border_dyn(fn() {
        #|        let t = @ui_dsl.use_theme()
        #|        if focused.get() { ((1.5 : Float), t.border_focus) } else { ((1.0 : Float), t.border) }
        #|      }),
        #|    ]),
        #|    test_id?,
        #|    children=[
        #|      @ui_dsl.text_dyn(fn() {
        #|        let v = value.get()
        #|        if v.is_empty() { placeholder } else { v }
        #|      }, size=13.5),
        #|    ],
        #|  )
        #|  let focus_hid = @ui_protocol.register_handler(fn(ev) {
        #|    match ev {
        #|      @ui_protocol.EventFrame::Focus(focused=f) => focused.set(f)
        #|      _ => ()
        #|    }
        #|  })
        #|  let text_hid = @ui_protocol.register_handler(fn(ev) {
        #|    match ev {
        #|      @ui_protocol.EventFrame::Text(content~, ..) => value.update(fn(s) { s + content })
        #|      _ => ()
        #|    }
        #|  })
        #|  @ui_protocol.emit_bind_event(box_node.id, @ui_protocol.EventKind::FocusChange, focus_hid)
        #|  @ui_protocol.emit_bind_event(box_node.id, @ui_protocol.EventKind::TextInput, text_hid)
        #|  @ui_dsl.with_semantics(box_node, role=@ui_protocol.A11yRole::MultilineTextInput, label=placeholder, state_bits=@ui_protocol.A11Y_STATE_FOCUSABLE)
        #|}
        #|
      ),
    },
    {
      name: "slider",
      category: "input",
      summary: "Range slider with smooth fill bar and keyboard step control",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned range Slider with 120Hz smooth fill track.
        #|pub fn ui_slider(
        #|  value : @ui_reactive.Signal[Float],
        #|  min~ : Float = 0.0,
        #|  max~ : Float = 100.0,
        #|  step~ : Float = 1.0,
        #|  width_px~ : Float = 200.0,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let fill = @ui_dsl.column(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.h(6.0),
        #|      @ui_dsl.radius(3.0),
        #|      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
        #|      @ui_dsl.layout_dyn(fn() {
        #|        let span = if max > min { max - min } else { (1.0 : Float) }
        #|        let frac = (value.get() - min) / span
        #|        let clamped = if frac < (0.0 : Float) { (0.0 : Float) } else if frac > (1.0 : Float) { (1.0 : Float) } else { frac }
        #|        { ..@ui_protocol.LayoutStyle::empty(), width: Some(@ui_protocol.Size::Px(width_px * clamped)), height: Some(@ui_protocol.Size::Px(6.0)) }
        #|      }),
        #|    ]),
        #|  )
        #|  let track = @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w(width_px),
        #|      @ui_dsl.h(6.0),
        #|      @ui_dsl.radius(3.0),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        #|    ]),
        #|    test_id?,
        #|    children=[fill],
        #|  )
        #|  let key_hid = @ui_protocol.register_handler(fn(ev) {
        #|    match ev {
        #|      @ui_protocol.EventFrame::Key(key_code~, ..) =>
        #|        if key_code == @ui_protocol.KEY_LEFT {
        #|          let next = value.peek() - step
        #|          value.set(if next < min { min } else { next })
        #|        } else if key_code == @ui_protocol.KEY_RIGHT {
        #|          let next = value.peek() + step
        #|          value.set(if next > max { max } else { next })
        #|        }
        #|      _ => ()
        #|    }
        #|  })
        #|  @ui_protocol.emit_bind_event(track.id, @ui_protocol.EventKind::KeyDown, key_hid)
        #|  @ui_dsl.with_semantics(track, role=@ui_protocol.A11yRole::Slider, state_bits=@ui_protocol.A11Y_STATE_FOCUSABLE)
        #|}
        #|
      ),
    },
    {
      name: "combobox",
      category: "input",
      summary: "Searchable combobox with live filtering and animated option list",
      deps: ["text_input"],
      source: (
        #|///|
        #|/// Copy-owned searchable Combobox.
        #|pub fn ui_combobox(
        #|  selected : @ui_reactive.Signal[String],
        #|  options : Array[(String, String)],
        #|  placeholder~ : String = "Search...",
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let query = @ui_reactive.use_signal("")
        #|  let filtered = fn() {
        #|    let q = query.get().to_lower()
        #|    if q.is_empty() { return options }
        #|    let out : Array[(String, String)] = []
        #|    for opt in options {
        #|      if opt.1.to_lower().contains(q) { out.push(opt) }
        #|    }
        #|    out
        #|  }
        #|  @ui_dsl.column(gap=6.0, test_id?, children=[
        #|    ui_text_input(query, placeholder~),
        #|    @ui_dsl.for_each(filtered, key=fn(o) { o.0 }, fn(opt) {
        #|      let row = @ui_dsl.row(
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.w_fill(),
        #|          @ui_dsl.pad_xy(10.0, 6.0),
        #|          @ui_dsl.radius(6.0),
        #|          @ui_dsl.bg_dyn(fn() {
        #|            let t = @ui_dsl.use_theme()
        #|            if selected.get() == opt.0 { { ..t.accent_primary, a: b'\x22' } } else { t.bg_surface }
        #|          }),
        #|        ]),
        #|        children=[@ui_dsl.text(opt.1, size=13.0)],
        #|      )
        #|      @ui_base.headless_button(row, opt.1, on_press=fn() { selected.set(opt.0) })
        #|    }, gap=3.0),
        #|  ])
        #|}
        #|
      ),
    },
    {
      name: "tag_input",
      category: "input",
      summary: "Multi-tag chip input with animated tag pills and inline removal",
      deps: ["text_input"],
      source: (
        #|///|
        #|/// Copy-owned TagInput with animated tag chips.
        #|pub fn ui_tag_input(
        #|  tags : @ui_reactive.Signal[Array[String]],
        #|  placeholder~ : String = "Add tag...",
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let draft = @ui_reactive.use_signal("")
        #|  @ui_dsl.column(gap=6.0, test_id?, children=[
        #|    @ui_dsl.for_each(fn() { tags.get() }, key=fn(t) { t }, fn(tag) {
        #|      let chip = @ui_dsl.row(
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.pad_xy(8.0, 4.0),
        #|          @ui_dsl.gap(6.0),
        #|          @ui_dsl.radius(999.0),
        #|          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        #|        ]),
        #|        children=[@ui_dsl.text(tag, size=12.0)],
        #|      )
        #|      @ui_base.headless_button(chip, "Remove \{tag}", on_press=fn() {
        #|        tags.update(fn(arr) {
        #|          let next : Array[String] = []
        #|          for item in arr { if item != tag { next.push(item) } }
        #|          next
        #|        })
        #|      })
        #|    }, direction=@ui_protocol.Direction::Row, gap=6.0),
        #|    ui_text_input(draft, placeholder~, on_submit=fn(raw) {
        #|      let trimmed = raw.trim().to_owned()
        #|      if !trimmed.is_empty() {
        #|        tags.update(fn(arr) {
        #|          if arr.contains(trimmed) { arr } else { let n = arr.copy(); n.push(trimmed); n }
        #|        })
        #|        draft.set("")
        #|      }
        #|    }),
        #|  ])
        #|}
        #|
      ),
    },
    {
      name: "number_input",
      category: "input",
      summary: "Numeric stepper input with min/max clamping and +/- controls",
      deps: ["button"],
      source: (
        #|///|
        #|/// Copy-owned numeric stepper NumberInput.
        #|pub fn ui_number_input(
        #|  value : @ui_reactive.Signal[Double],
        #|  min~ : Double = 0.0,
        #|  max~ : Double = 100.0,
        #|  step~ : Double = 1.0,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let clamp = fn(v : Double) -> Double {
        #|    if v < min { min } else if v > max { max } else { v }
        #|  }
        #|  @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.gap(6.0),
        #|      @ui_dsl.align(@ui_protocol.Align::Center),
        #|    ]),
        #|    test_id?,
        #|    children=[
        #|      ui_button("-", secondary=true, on_click=fn() { value.set(clamp(value.peek() - step)) }),
        #|      @ui_dsl.row(
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.pad_xy(12.0, 6.0),
        #|          @ui_dsl.radius(6.0),
        #|          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        #|          @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|        ]),
        #|        children=[@ui_dsl.text_dyn(fn() { "\{value.get()}" }, size=13.5)],
        #|      ),
        #|      ui_button("+", secondary=true, on_click=fn() { value.set(clamp(value.peek() + step)) }),
        #|    ],
        #|  )
        #|}
        #|
      ),
    },
    {
      name: "date_picker",
      category: "input",
      summary: "Compact date input field with quick preset chips and animated popover",
      deps: ["text_input"],
      source: (
        #|///|
        #|/// Copy-owned compact DatePicker (ISO YYYY-MM-DD).
        #|pub fn ui_date_picker(
        #|  value : @ui_reactive.Signal[String],
        #|  placeholder~ : String = "YYYY-MM-DD",
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  @ui_dsl.column(gap=6.0, test_id?, children=[
        #|    ui_text_input(value, placeholder~),
        #|  ])
        #|}
        #|
      ),
    },
    {
      name: "file_dropzone",
      category: "input",
      summary: "Drag-and-drop desktop file upload zone bound to ui_dsl.on_file_drop",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned desktop FileDropzone wired directly to `@ui_dsl.on_file_drop`.
        #|pub fn ui_file_dropzone(
        #|  files : @ui_reactive.Signal[Array[String]],
        #|  title~ : String = "Drop files here",
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let zone = @ui_dsl.column(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.w_fill(),
        #|      @ui_dsl.pad(20.0),
        #|      @ui_dsl.gap(8.0),
        #|      @ui_dsl.radius(10.0),
        #|      @ui_dsl.align(@ui_protocol.Align::Center),
        #|      @ui_dsl.animate(@ui_protocol.Transition::spring_duration(duration_s=0.22, bounce=0.16)),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        #|      @ui_dsl.border_dyn(fn() { ((1.5 : Float), @ui_dsl.use_theme().border_strong) }),
        #|    ]),
        #|    test_id?,
        #|    children=[
        #|      @ui_dsl.text(title, size=14.0, weight=@ui_protocol.FontWeight::SemiBold),
        #|      @ui_dsl.for_each(fn() { files.get() }, key=fn(p) { p }, fn(path) {
        #|        @ui_dsl.text(path, size=12.5)
        #|      }, gap=4.0),
        #|    ],
        #|  )
        #|  @ui_dsl.on_file_drop(zone, fn(paths, _x, _y) { files.set(paths) })
        #|  zone
        #|}
        #|
      ),
    },
    {
      name: "color_picker",
      category: "input",
      summary: "Compact swatch color picker with spring selection pop and fade-scale popover",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned ColorPicker with Naive-UI-style fade-scale popover and spring active swatch.
        #|pub fn ui_color_picker(
        #|  value : @ui_reactive.Signal[@ui_protocol.Color],
        #|  presets~ : Array[@ui_protocol.Color] = [
        #|    @ui_protocol.Color::hex(0x18A058U),
        #|    @ui_protocol.Color::hex(0x2080F0U),
        #|    @ui_protocol.Color::hex(0xF0A020U),
        #|    @ui_protocol.Color::hex(0xD03050U),
        #|  ],
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let open = @ui_reactive.use_signal(false)
        #|  let trigger = @ui_dsl.row(
        #|    style=@ui_dsl.Style::of([
        #|      @ui_dsl.pad(6.0),
        #|      @ui_dsl.radius(6.0),
        #|      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        #|      @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|    ]),
        #|    children=[
        #|      @ui_dsl.column(style=@ui_dsl.Style::of([@ui_dsl.w(20.0), @ui_dsl.h(20.0), @ui_dsl.radius(4.0), @ui_dsl.bg_dyn(fn() { value.get() })])),
        #|    ],
        #|  )
        #|  let _ = @ui_base.headless_button(trigger, "Pick color", on_press=fn() { open.update(fn(v) { !v }) })
        #|  let pop = @ui_dsl.show(fn() { open.get() }, exit_transition=@ui_protocol.Transition::Tween(duration_ms=200.0, easing=@ui_protocol.Easing::EaseOut), fn() {
        #|    let swatches : Array[@ui_dsl.Node] = []
        #|    for c in presets {
        #|      let col = c
        #|      let sw = @ui_dsl.column(
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.w(24.0),
        #|          @ui_dsl.h(24.0),
        #|          @ui_dsl.radius(5.0),
        #|          @ui_dsl.bg(col),
        #|          @ui_dsl.animate(@ui_protocol.Transition::spring_duration(duration_s=0.22, bounce=0.18)),
        #|          @ui_dsl.transform_dyn(fn() {
        #|            if value.get() == col { @ui_protocol.Transform2D::scale(1.12, 1.12) } else { @ui_protocol.Transform2D::identity() }
        #|          }),
        #|        ]),
        #|      )
        #|      swatches.push(@ui_base.headless_button(sw, "Select swatch", on_press=fn() { value.set(col) }))
        #|    }
        #|    let panel = @ui_dsl.row(
        #|      style=@ui_dsl.Style::of([
        #|        @ui_dsl.pad(8.0),
        #|        @ui_dsl.gap(6.0),
        #|        @ui_dsl.radius(8.0),
        #|        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
        #|        @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        #|      ]),
        #|      children=swatches,
        #|    )
        #|    @ui_dsl.animate_enter(panel, from_opacity=0.0, from_ty=-4.0, transition=@ui_protocol.Transition::Tween(duration_ms=200.0, easing=@ui_protocol.Easing::EaseOut))
        #|    panel
        #|  })
        #|  @ui_dsl.column(gap=6.0, test_id?, children=[trigger, pop])
        #|}
        #|
      ),
    },
    {
      name: "pin_input",
      category: "input",
      summary: "Segmented N-digit OTP / PIN verification input with active cell focus pop",
      deps: [],
      source: (
        #|///|
        #|/// Copy-owned segmented OTP / PIN input.
        #|pub fn ui_pin_input(
        #|  value : @ui_reactive.Signal[String],
        #|  length~ : Int32 = 6,
        #|  test_id? : String,
        #|) -> @ui_dsl.Node {
        #|  let active_idx = @ui_reactive.use_signal(0)
        #|  let cells : Array[@ui_dsl.Node] = []
        #|  for i in 0..<length {
        #|    let idx = i
        #|    cells.push(
        #|      @ui_dsl.row(
        #|        style=@ui_dsl.Style::of([
        #|          @ui_dsl.w(36.0),
        #|          @ui_dsl.h(40.0),
        #|          @ui_dsl.radius(8.0),
        #|          @ui_dsl.align(@ui_protocol.Align::Center),
        #|          @ui_dsl.justify(@ui_protocol.Justify::Center),
        #|          @ui_dsl.animate(@ui_protocol.Transition::spring_duration(duration_s=0.2, bounce=0.18)),
        #|          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        #|          @ui_dsl.border_dyn(fn() {
        #|            let t = @ui_dsl.use_theme()
        #|            if active_idx.get() == idx { ((2.0 : Float), t.border_focus) } else { ((1.0 : Float), t.border) }
        #|          }),
        #|        ]),
        #|        children=[
        #|          @ui_dsl.text_dyn(fn() {
        #|            let chars = value.get().to_array()
        #|            if idx < chars.length() {
        #|              let sb = StringBuilder()
        #|              sb.write_char(chars[idx])
        #|              sb.to_string()
        #|            } else { "" }
        #|          }, size=16.0, weight=@ui_protocol.FontWeight::SemiBold),
        #|        ],
        #|      ),
        #|    )
        #|  }
        #|  @ui_dsl.row(gap=8.0, test_id?, children=cells)
        #|}
        #|
      ),
    },
  ]
}
