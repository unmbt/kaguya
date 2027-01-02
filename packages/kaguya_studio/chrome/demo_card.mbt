///|
/// Naive UI-inspired interactive component demo card with live preview,
/// one-click code copy, and 120Hz expandable MoonBit syntax-highlighted source footer.
pub fn demo_card(
  ctx : @core.StudioContext,
  title~ : String,
  description~ : String = "",
  code~ : String,
  test_id~ : String = "",
  preview : () -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let show_code = @ui_reactive.use_signal(false)
  let copy_tid = if !test_id.is_empty() {
    Some("\{test_id}-copy")
  } else {
    None
  }
  let toggle_tid = if !test_id.is_empty() {
    Some("\{test_id}-toggle-code")
  } else {
    None
  }

  let title_node = themed_text(
    title,
    size=15.0,
    weight=@ui_protocol.FontWeight::Bold,
    color_fn=fn(t) { t.text_primary },
  )

  let copy_txt = themed_text_dyn(
    fn() { if ctx.is_zh() { "复制" } else { "Copy" } },
    size=12.0,
    weight=@ui_protocol.FontWeight::Medium,
    color_fn=fn(t) { t.text_secondary },
  )
  let copy_btn = bind_clickable(
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.pad_xy(8.0, 4.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
        @ui_dsl.animate(@ui_protocol.Transition::snappy()),
      ]),
      test_id?=copy_tid,
      children=[copy_txt],
    ),
    "Copy code for \{title}",
    fn() {
      @ui_protocol.clipboard_set_text(code)
      let msg = @ui_reactive.untracked(fn() { ctx.t("demo.copied") })
      ctx.message("\{msg}: \{title}", variant=@ui_widgets.ToastVariant::Success)
    },
  )

  let toggle_txt = themed_text_dyn(
    fn() { "</>" },
    size=12.0,
    weight=@ui_protocol.FontWeight::SemiBold,
    color_fn=fn(t) {
      if show_code.get() {
        t.accent_primary
      } else {
        t.text_secondary
      }
    },
  )
  let toggle_btn = bind_clickable(
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.pad_xy(8.0, 4.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if show_code.get() {
            color_alpha(t.accent_primary, b'\x22')
          } else {
            t.bg_surface_secondary
          }
        }),
        @ui_dsl.border_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if show_code.get() {
            (1.0, t.accent_primary)
          } else {
            (1.0, t.border_subtle)
          }
        }),
        @ui_dsl.animate(@ui_protocol.Transition::snappy()),
      ]),
      test_id?=toggle_tid,
      children=[toggle_txt],
    ),
    "Toggle code for \{title}",
    selected=fn() { show_code.get() },
    fn() { show_code.update(fn(v) { !v }) },
  )

  let header_row = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.gap(8.0),
      @ui_dsl.cross_gap(6.0),
      @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
    ]),
    children=[
      @ui_dsl.column(
        style=@ui_dsl.Style::of([@ui_dsl.flex_grow(1.0), @ui_dsl.shrinkable()]),
        children=[title_node],
      ),
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.gap(6.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.flex_shrink(0.0),
        ]),
        children=[copy_btn, toggle_btn],
      ),
    ],
  )

  let header_children : Array[@ui_dsl.Node] = [header_row]
  if !description.is_empty() {
    header_children.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.shrinkable()]),
        children=[
          @ui_widgets.selectable_text(description, size=13.0, color_fn=fn(t) {
            t.text_secondary
          }),
        ],
      ),
    )
  }

  let header_section = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.gap(6.0),
      @ui_dsl.pad_edge(
        @ui_protocol.Edge::only(top=14.0, right=16.0, bottom=8.0, left=16.0),
      ),
    ]),
    children=header_children,
  )

  let preview_section = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.gap(10.0),
      @ui_dsl.pad_edge(
        @ui_protocol.Edge::only(top=6.0, right=16.0, bottom=16.0, left=16.0),
      ),
    ]),
    children=[preview()],
  )

  let code_footer = @ui_dsl.show(
    fn() { show_code.get() },
    exit_transition=@ui_protocol.Transition::snappy(),
    fn() {
      let state = @ui_editor.CodeEditorState::new(
        initial=code,
        language=@ui_editor.SyntaxLanguage::MoonBit,
      )
      let code_h = estimate_code_height(code, min_h=90.0, max_h=260.0)
      let code_tid = if !test_id.is_empty() {
        Some("\{test_id}-code")
      } else {
        None
      }
      let footer_box = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        children=[
          @ui_widgets.divider(),
          @ui_dsl.column(
            width=@ui_protocol.Size::Fill,
            padding=@ui_protocol.Edge::all(12.0),
            children=[
              @ui_editor.code_editor(
                state,
                width=@ui_protocol.Size::Fill,
                height=@ui_protocol.Size::Px(code_h),
                show_line_numbers=true,
                read_only=true,
                label="\{title} MoonBit source",
                test_id?=code_tid,
              ),
            ],
          ),
        ],
      )
      @ui_dsl.animate_enter(
        footer_box,
        from_opacity=0.0,
        from_ty=-6.0,
        transition=@ui_protocol.Transition::snappy(),
      )
      footer_box
    },
  )

  let card_node = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    test_id?=opt_test_id(test_id),
    children=[header_section, preview_section, code_footer],
  )
  register_toc_anchor(title, card_node)
  card_node
}

///|
/// Interactive Props Playground card with live prop toggles, instant component preview,
/// reactive generated MoonBit snippet, and one-click code copy.
pub fn props_playground(
  ctx : @core.StudioContext,
  title~ : String,
  description~ : String = "",
  test_id~ : String = "",
  code_fn~ : () -> String,
  controls~ : () -> @ui_dsl.Node,
  preview~ : () -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  let show_code = @ui_reactive.use_signal(true)
  let copy_tid = if !test_id.is_empty() {
    Some("\{test_id}-copy")
  } else {
    None
  }
  let toggle_tid = if !test_id.is_empty() {
    Some("\{test_id}-toggle-code")
  } else {
    None
  }
  let code_tid = if !test_id.is_empty() {
    Some("\{test_id}-code")
  } else {
    None
  }

  let title_row = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.gap(8.0),
      @ui_dsl.cross_gap(6.0),
      @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
    ]),
    children=[
      @ui_dsl.row(
        gap=8.0,
        align=@ui_protocol.Align::Center,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          @ui_widgets.badge(
            "Playground",
            variant=@ui_widgets.BadgeVariant::Accent,
          ),
          themed_text(title, size=15.0, weight=@ui_protocol.FontWeight::Bold, color_fn=fn(
            t,
          ) {
            t.text_primary
          }),
        ],
      ),
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.gap(6.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.flex_shrink(0.0),
        ]),
        children=[
          bind_clickable(
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.pad_xy(8.0, 4.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::Center),
                @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
                @ui_dsl.border_dyn(fn() {
                  (1.0, @ui_dsl.use_theme().border_subtle)
                }),
                @ui_dsl.animate(@ui_protocol.Transition::snappy()),
              ]),
              test_id?=copy_tid,
              children=[
                themed_text_dyn(
                  fn() {
                    if ctx.is_zh() {
                      "复制代码"
                    } else {
                      "Copy Snippet"
                    }
                  },
                  size=12.0,
                  weight=@ui_protocol.FontWeight::Medium,
                  color_fn=fn(t) { t.text_secondary },
                ),
              ],
            ),
            "Copy generated code for \{title}",
            fn() {
              let snippet = @ui_reactive.untracked(code_fn)
              @ui_protocol.clipboard_set_text(snippet)
              let msg = @ui_reactive.untracked(fn() { ctx.t("demo.copied") })
              ctx.message(
                "\{msg}: \{title}",
                variant=@ui_widgets.ToastVariant::Success,
              )
            },
          ),
          bind_clickable(
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.pad_xy(8.0, 4.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::Center),
                @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
                @ui_dsl.bg_dyn(fn() {
                  let t = @ui_dsl.use_theme()
                  if show_code.get() {
                    color_alpha(t.accent_primary, b'\x22')
                  } else {
                    t.bg_surface_secondary
                  }
                }),
                @ui_dsl.border_dyn(fn() {
                  let t = @ui_dsl.use_theme()
                  if show_code.get() {
                    (1.0, t.accent_primary)
                  } else {
                    (1.0, t.border_subtle)
                  }
                }),
                @ui_dsl.animate(@ui_protocol.Transition::snappy()),
              ]),
              test_id?=toggle_tid,
              children=[
                themed_text_dyn(
                  fn() { "</>" },
                  size=12.0,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  color_fn=fn(t) {
                    if show_code.get() {
                      t.accent_primary
                    } else {
                      t.text_secondary
                    }
                  },
                ),
              ],
            ),
            "Toggle generated code for \{title}",
            selected=fn() { show_code.get() },
            fn() { show_code.update(fn(v) { !v }) },
          ),
        ],
      ),
    ],
  )

  let header_children : Array[@ui_dsl.Node] = [title_row]
  if !description.is_empty() {
    header_children.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.shrinkable()]),
        children=[
          @ui_widgets.selectable_text(description, size=13.0, color_fn=fn(t) {
            t.text_secondary
          }),
        ],
      ),
    )
  }

  let controls_panel = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.gap(10.0),
      @ui_dsl.pad(12.0),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[controls()],
  )

  let preview_canvas = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.min_height(@ui_protocol.Size::Px(88.0)),
      @ui_dsl.pad(16.0),
      @ui_dsl.gap(10.0),
      @ui_dsl.align(@ui_protocol.Align::Start),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[preview()],
  )

  let code_footer = @ui_dsl.show(fn() { show_code.get() }, fn() {
    let code_node = @ui_dsl.text_dyn(
      code_fn,
      size=12.5,
      monospace=true,
      color=@ui_dsl.use_theme_peek().text_primary,
      animate=@ui_dsl.theme_transition(),
      test_id?=code_tid,
    )
    @ui_dsl.bind_text_style(code_node, fn() {
      {
        font_size: 12.5,
        weight: @ui_protocol.FontWeight::Regular,
        color: @ui_dsl.use_theme().text_primary,
        align: @ui_protocol.TextAlign::Left,
        monospace: true,
      }
    })
    @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        @ui_dsl.animate(@ui_dsl.theme_transition()),
      ]),
      children=[
        @ui_widgets.divider(),
        @ui_dsl.column(
          width=@ui_protocol.Size::Fill,
          padding=@ui_protocol.Edge::all(12.0),
          children=[code_node],
        ),
      ],
    )
  })

  let card_node = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() {
        (1.0, color_alpha(@ui_dsl.use_theme().accent_primary, b'\x55'))
      }),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    test_id?=opt_test_id(test_id),
    children=[
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.gap(6.0),
          @ui_dsl.pad_edge(
            @ui_protocol.Edge::only(top=14.0, right=16.0, bottom=8.0, left=16.0),
          ),
        ]),
        children=header_children,
      ),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.gap(12.0),
          @ui_dsl.pad_edge(
            @ui_protocol.Edge::only(top=6.0, right=16.0, bottom=16.0, left=16.0),
          ),
        ]),
        children=[controls_panel, preview_canvas],
      ),
      code_footer,
    ],
  )
  register_toc_anchor(title, card_node)
  card_node
}
