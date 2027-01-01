///|
/// Standard vertical page shell container (transitions are driven by `nested_outlet`).
pub fn page_animated_shell(
  children : Array[@ui_dsl.Node],
  test_id~ : String = "page-body",
) -> @ui_dsl.Node {
  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    gap=20.0,
    test_id?=opt_test_id(test_id),
    children~,
  )
}

///|
/// Standard top-of-page title header with optional accent badge, subtitle, and hairline divider.
pub fn page_header(
  title~ : String,
  subtitle~ : String,
  badge~ : String = "",
  test_id~ : String = "",
) -> @ui_dsl.Node {
  let title_row_children : Array[@ui_dsl.Node] = [
    @ui_widgets.selectable_text(
      title,
      size=26.0,
      weight=@ui_protocol.FontWeight::Bold,
      color_fn=fn(t) { t.text_primary },
    ),
  ]
  if !badge.is_empty() {
    title_row_children.push(
      @ui_widgets.badge(badge, variant=@ui_widgets.BadgeVariant::Accent),
    )
  }
  let header_children : Array[@ui_dsl.Node] = [
    @ui_dsl.row(
      width=@ui_protocol.Size::Fill,
      gap=10.0,
      cross_gap=6.0,
      align=@ui_protocol.Align::Center,
      flex_wrap=@ui_protocol.FlexWrap::Wrap,
      children=title_row_children,
    ),
  ]
  if !subtitle.is_empty() {
    header_children.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.shrinkable()]),
        children=[
          @ui_widgets.selectable_text(subtitle, size=14.0, color_fn=fn(t) {
            t.text_secondary
          }),
        ],
      ),
    )
  }
  header_children.push(@ui_widgets.divider())
  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    gap=8.0,
    test_id?=opt_test_id(test_id),
    children=header_children,
  )
}

///|
/// Documentation section heading (`H2`) with a subtle accent marker bar.
pub fn doc_h2(title : String) -> @ui_dsl.Node {
  let bar = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(3.0),
      @ui_dsl.h(18.0),
      @ui_dsl.radius(2.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
  )
  let heading_row = @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::only(top=6.0, bottom=2.0),
    align=@ui_protocol.Align::Center,
    gap=8.0,
    children=[
      bar,
      @ui_dsl.column(
        style=@ui_dsl.Style::of([@ui_dsl.flex_grow(1.0), @ui_dsl.shrinkable()]),
        children=[
          @ui_widgets.selectable_text(
            title,
            size=18.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_primary },
          ),
        ],
      ),
    ],
  )
  register_toc_anchor(title, heading_row)
  heading_row
}

///|
/// Documentation body paragraph block using semantic primary text contrast.
pub fn doc_p(body : String) -> @ui_dsl.Node {
  @ui_dsl.row(
    style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.shrinkable()]),
    children=[
      @ui_widgets.selectable_text(body, size=14.0, color_fn=fn(t) {
        t.text_primary
      }),
    ],
  )
}

///|
/// Semantic documentation callout banner (`Info` / `Success` / `Warning` / `Danger`)
/// with live reactive Light/Dark contrast compliance.
pub fn doc_callout(
  title~ : String,
  body~ : String,
  variant~ : @ui_widgets.AlertVariant = @ui_widgets.AlertVariant::Info,
) -> @ui_dsl.Node {
  let tone_color = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match variant {
      @ui_widgets.AlertVariant::Default => t.text_secondary
      @ui_widgets.AlertVariant::Info => t.accent_primary
      @ui_widgets.AlertVariant::Success => t.success
      @ui_widgets.AlertVariant::Warning => t.warning
      @ui_widgets.AlertVariant::Danger => t.danger
    }
  }
  let stripe = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(4.0),
      @ui_dsl.min_height(@ui_protocol.Size::Px(32.0)),
      @ui_dsl.radius(2.0),
      @ui_dsl.bg_dyn(fn() { tone_color(@ui_dsl.use_theme()) }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
  )
  let text_col = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.flex_grow(1.0),
      @ui_dsl.shrinkable(),
      @ui_dsl.gap(4.0),
    ]),
    children=[
      @ui_widgets.selectable_text(
        title,
        size=14.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color_fn=fn(t) { t.text_primary },
      ),
      @ui_widgets.selectable_text(body, size=13.0, color_fn=fn(t) {
        t.text_secondary
      }),
    ],
  )
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad_xy(14.0, 12.0),
      @ui_dsl.gap(12.0),
      @ui_dsl.align(@ui_protocol.Align::Stretch),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
      @ui_dsl.bg_dyn(fn() {
        color_alpha(tone_color(@ui_dsl.use_theme()), b'\x18')
      }),
      @ui_dsl.border_dyn(fn() {
        (1.0, color_alpha(tone_color(@ui_dsl.use_theme()), b'\x55'))
      }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[stripe, text_col],
  )
}

///|
/// Syntax-highlighted documentation code block with language title and one-click clipboard copy.
pub fn doc_code_block(
  ctx : @core.StudioContext,
  code : String,
  title~ : String = "MoonBit",
) -> @ui_dsl.Node {
  let lang = if title.contains("JSON") || title.contains("json") {
    @ui_editor.SyntaxLanguage::Json
  } else {
    @ui_editor.SyntaxLanguage::MoonBit
  }
  let state = @ui_editor.CodeEditorState::new(initial=code, language=lang)
  let code_h = estimate_code_height(code, min_h=84.0, max_h=280.0)

  let copy_lbl = themed_text_dyn(
    fn() { ctx.t("demo.copy") },
    size=12.0,
    weight=@ui_protocol.FontWeight::Medium,
    color_fn=fn(t) { t.text_secondary },
  )
  let copy_btn = bind_clickable(
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.pad_xy(8.0, 4.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
        @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
        @ui_dsl.animate(@ui_protocol.Transition::snappy()),
      ]),
      children=[copy_lbl],
    ),
    "Copy \{title} code",
    fn() {
      @ui_protocol.clipboard_set_text(code)
      let msg = @ui_reactive.untracked(fn() { ctx.t("demo.copied") })
      ctx.message(msg, variant=@ui_widgets.ToastVariant::Success)
    },
  )

  let header = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad_xy(12.0, 8.0),
      @ui_dsl.gap(8.0),
      @ui_dsl.cross_gap(6.0),
      @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[
      @ui_dsl.column(
        style=@ui_dsl.Style::of([@ui_dsl.flex_grow(1.0), @ui_dsl.shrinkable()]),
        children=[
          themed_text(
            title,
            size=12.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_secondary },
          ),
        ],
      ),
      copy_btn,
    ],
  )

  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.clip_overflow(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[
      header,
      @ui_widgets.divider(),
      @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        padding=@ui_protocol.Edge::all(10.0),
        children=[
          @ui_editor.code_editor(
            state,
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(code_h),
            show_line_numbers=true,
            read_only=true,
            label="\{title} code snippet",
          ),
        ],
      ),
    ],
  )
}

///|
/// Structured key-value list card for architecture specs, shortcuts, and metadata.
pub fn doc_kv_list(items : Array[(String, String)]) -> @ui_dsl.Node {
  let rows : Array[@ui_dsl.Node] = []
  for i in 0..<items.length() {
    if i > 0 {
      rows.push(
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.h(1.0),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
        ),
      )
    }
    let (k, v) = items[i]
    rows.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad_xy(14.0, 10.0),
          @ui_dsl.gap(12.0),
          @ui_dsl.align(@ui_protocol.Align::Start),
        ]),
        children=[
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.shrinkable(),
            ]),
            children=[
              @ui_widgets.selectable_text(
                k,
                size=13.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                color_fn=fn(t) { t.accent_primary },
              ),
            ],
          ),
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(2.5),
              @ui_dsl.shrinkable(),
            ]),
            children=[
              @ui_widgets.selectable_text(v, size=13.0, color_fn=fn(t) {
                t.text_primary
              }),
            ],
          ),
        ],
      ),
    )
  }
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.clip_overflow(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=rows,
  )
}
