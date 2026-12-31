///|
/// Engine-native responsive CSS Grid (`auto-fit`) container for `demo_card` items.
/// Automatically renders 2 side-by-side columns when available width fits `2 * min_col_width + gap`
/// and collapses smoothly to 1 full-width column on narrower viewports with 0 Signal mutations,
/// 0 component remounts, and 0 state loss.
pub fn demo_grid(
  cards : Array[@ui_dsl.Node],
  single_col~ : Bool = false,
  min_col_width~ : Float = 400.0,
  gap~ : Float = 16.0,
) -> @ui_dsl.Node {
  if single_col || cards.length() <= 1 {
    return @ui_dsl.column(width=@ui_protocol.Size::Fill, gap~, children=cards)
  }
  @ui_dsl.grid(
    auto_fit_min=min_col_width,
    gap~,
    row_gap=gap,
    width=@ui_protocol.Size::Fill,
    align=@ui_protocol.Align::Stretch,
    children=cards,
  )
}

///|
/// Naive UI-style API reference table (`Prop` / `Type` / `Default` / `Description`)
/// built with proportional flex tracks so columns never clip at `800px` or `1280px`.
pub fn api_table(
  ctx : @core.StudioContext,
  title~ : String,
  rows : Array[(String, String, String, String)],
) -> @ui_dsl.Node {
  let heading = themed_text(
    title,
    size=16.0,
    weight=@ui_protocol.FontWeight::SemiBold,
    color_fn=fn(t) { t.text_primary },
  )

  let header_row = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad_xy(12.0, 9.0),
      @ui_dsl.gap(10.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[
      @ui_dsl.row(
        style=@ui_dsl.Style::of([@ui_dsl.flex_grow(1.4), @ui_dsl.shrinkable()]),
        children=[
          themed_text_dyn(
            fn() { if ctx.is_zh() { "属性" } else { "Prop" } },
            size=12.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_secondary },
          ),
        ],
      ),
      @ui_dsl.row(
        style=@ui_dsl.Style::of([@ui_dsl.flex_grow(1.8), @ui_dsl.shrinkable()]),
        children=[
          themed_text_dyn(
            fn() { if ctx.is_zh() { "类型" } else { "Type" } },
            size=12.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_secondary },
          ),
        ],
      ),
      @ui_dsl.row(
        style=@ui_dsl.Style::of([@ui_dsl.flex_grow(1.0), @ui_dsl.shrinkable()]),
        children=[
          themed_text_dyn(
            fn() { if ctx.is_zh() { "默认值" } else { "Default" } },
            size=12.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_secondary },
          ),
        ],
      ),
      @ui_dsl.row(
        style=@ui_dsl.Style::of([@ui_dsl.flex_grow(2.6), @ui_dsl.shrinkable()]),
        children=[
          themed_text_dyn(
            fn() { if ctx.is_zh() { "说明" } else { "Description" } },
            size=12.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_secondary },
          ),
        ],
      ),
    ],
  )

  let table_children : Array[@ui_dsl.Node] = [header_row]
  for entry in rows {
    let (prop_name, prop_type, prop_default, prop_desc) = entry
    table_children.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(1.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
      ),
    )
    table_children.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad_xy(12.0, 9.0),
          @ui_dsl.gap(10.0),
          @ui_dsl.align(@ui_protocol.Align::Start),
        ]),
        children=[
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.4),
              @ui_dsl.shrinkable(),
            ]),
            children=[
              @ui_widgets.selectable_text(
                prop_name,
                size=12.5,
                weight=@ui_protocol.FontWeight::SemiBold,
                color_fn=fn(t) { t.accent_primary },
              ),
            ],
          ),
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.8),
              @ui_dsl.shrinkable(),
            ]),
            children=[
              @ui_widgets.selectable_text(prop_type, size=12.0, color_fn=fn(t) {
                t.text_secondary
              }),
            ],
          ),
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.shrinkable(),
            ]),
            children=[
              @ui_widgets.selectable_text(prop_default, size=12.0, color_fn=fn(
                t,
              ) {
                t.text_secondary
              }),
            ],
          ),
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(2.6),
              @ui_dsl.shrinkable(),
            ]),
            children=[
              @ui_widgets.selectable_text(prop_desc, size=12.5, color_fn=fn(t) {
                t.text_primary
              }),
            ],
          ),
        ],
      ),
    )
  }

  let table_card = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.clip_overflow(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=table_children,
  )

  let table_wrap = @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
    heading, table_card,
  ])
  register_toc_anchor(title, table_wrap)
  table_wrap
}
