///|
fn section_badge_label(section : String, is_zh : Bool) -> String {
  if section == "docs" {
    if is_zh {
      "文档"
    } else {
      "Docs"
    }
  } else if section == "components" {
    if is_zh {
      "组件"
    } else {
      "Components"
    }
  } else if section == "labs" {
    if is_zh {
      "实验室"
    } else {
      "Labs"
    }
  } else if is_zh {
    "首页"
  } else {
    "Home"
  }
}

///|
/// Global Ctrl+K quick search modal indexing all documentation pages, components, and labs.
pub fn search_modal(ctx : @core.StudioContext) -> @ui_dsl.Node {
  let query = @ui_reactive.use_signal("")
  let filtered = @ui_reactive.use_memo(fn() {
    @core.search_nav_items(query.get())
  })
  let modal_title = @ui_reactive.untracked(fn() {
    if ctx.is_zh_peek() {
      "快速搜索 (Ctrl+K)"
    } else {
      "Quick Search (Ctrl+K)"
    }
  })
  let input_placeholder = @ui_reactive.untracked(fn() {
    ctx.t("search.placeholder")
  })

  let pick_item = fn(item : @core.NavItem) {
    ctx.navigate(item.route)
    ctx.search_open.set(false)
    query.set("")
  }

  @ui_widgets.modal(
    ctx.search_open,
    title=modal_title,
    width=560.0,
    test_id="studio-search-modal",
    on_close=fn() { query.set("") },
    children=fn() {
      let input = @ui_widgets.text_input(
        query,
        placeholder=input_placeholder,
        width=@ui_protocol.Size::Fill,
        test_id="studio-search-input",
        on_submit=fn(_) {
          let hits = @ui_reactive.untracked(fn() { filtered.peek() })
          if hits.length() > 0 {
            pick_item(hits[0])
          }
        },
      )

      let empty_view = @ui_dsl.show(fn() { filtered.get().length() == 0 }, fn() {
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad_xy(12.0, 24.0),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
          ]),
          children=[
            themed_text_dyn(fn() { ctx.t("search.empty") }, size=13.0, color_fn=fn(
              t,
            ) {
              t.text_secondary
            }),
          ],
        )
      })

      let result_list = @ui_dsl.for_each(
        fn() { filtered.get() },
        key=fn(item) { item.route.to_path() },
        fn(item) {
          let sec = item.route.section()
          let sec_pill = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.pad_xy(8.0, 3.0),
              @ui_dsl.radius(999.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.bg_dyn(fn() {
                color_alpha(@ui_dsl.use_theme().accent_primary, b'\x22')
              }),
              @ui_dsl.animate(@ui_dsl.theme_transition()),
            ]),
            children=[
              themed_text_dyn(
                fn() { section_badge_label(sec, ctx.is_zh()) },
                size=11.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                color_fn=fn(t) { t.accent_primary },
              ),
            ],
          )
          let text_col = @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.shrinkable(),
              @ui_dsl.gap(2.0),
            ]),
            children=[
              themed_text_dyn(
                fn() { item.title(ctx.is_zh()) },
                size=13.5,
                weight=@ui_protocol.FontWeight::SemiBold,
                color_fn=fn(t) { t.text_primary },
              ),
              themed_text_dyn(fn() { item.subtitle(ctx.is_zh()) }, size=12.0, color_fn=fn(
                t,
              ) {
                t.text_secondary
              }),
            ],
          )
          let row_node = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad_xy(12.0, 10.0),
              @ui_dsl.gap(10.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
              @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
              @ui_dsl.border_dyn(fn() {
                (1.0, @ui_dsl.use_theme().border_subtle)
              }),
              @ui_dsl.animate(@ui_protocol.Transition::snappy()),
            ]),
            test_id="search-result-\{sec}-\{item.slug}",
            children=[sec_pill, text_col],
          )
          bind_clickable(row_node, item.title_en, fn() { pick_item(item) })
        },
        gap=6.0,
      )

      let results_viewport = @ui_dsl.scroll_container(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(320.0),
          @ui_dsl.gap(6.0),
        ]),
        test_id="studio-search-results",
        children=[empty_view, result_list],
      )

      [input, results_viewport]
    },
  )
}
