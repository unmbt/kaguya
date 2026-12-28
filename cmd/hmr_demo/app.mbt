///|
/// @component
pub fn header_banner(subtitle : String) -> @ui_dsl.Node {
  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    gap=4.0,
    padding=@ui_protocol.Edge::all(16.0),
    bg=Some(@ui_protocol.Color::hex(0xEEF2FFU)),
    radius=12.0,
    border_width=Some(1.0),
    border_color=Some(@ui_protocol.Color::hex(0xC7D2FEU)),
    test_id=Some("hmr-header"),
    children=[
      @ui_dsl.text(
        "Kaguya V8 Live HMR 实时热重载",
        size=20.0,
        weight=@ui_protocol.FontWeight::Bold,
        color=@ui_protocol.Color::hex(0x3730A3U),
        test_id=Some("hmr-header-title"),
      ),
      @ui_dsl.text(
        subtitle,
        size=13.0,
        color=@ui_protocol.Color::hex(0x475569U),
        test_id=Some("hmr-header-sub"),
      ),
    ],
  )
}

///|
/// @component
pub fn counter_card() -> @ui_dsl.Node {
  let count = @ui_reactive.use_signal(0)
  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    gap=12.0,
    padding=@ui_protocol.Edge::all(16.0),
    bg=Some(@ui_protocol.Color::hex(0xFFFFFFU)),
    radius=12.0,
    border_width=Some(1.0),
    border_color=Some(@ui_protocol.Color::hex(0xCBD5E1U)),
    test_id=Some("hmr-counter-card"),
    children=[
      @ui_dsl.text_dyn(
        fn() { "当前计数 Count: \{count.get()}" },
        size=18.0,
        weight=@ui_protocol.FontWeight::Bold,
        color=@ui_protocol.Color::hex(0x0F172AU),
        test_id=Some("hmr-counter-value"),
      ),
      @ui_dsl.row(gap=10.0, children=[
        @ui_widgets.button(
          "+1 增加",
          variant=@ui_widgets.ButtonVariant::Primary,
          test_id=Some("hmr-btn-inc"),
          on_click=fn() { count.set(count.peek() + 1) },
        ),
        @ui_widgets.button(
          "-1 减少",
          variant=@ui_widgets.ButtonVariant::Secondary,
          test_id=Some("hmr-btn-dec"),
          on_click=fn() { count.set(count.peek() - 1) },
        ),
        @ui_widgets.button(
          "重置",
          variant=@ui_widgets.ButtonVariant::Danger,
          test_id=Some("hmr-btn-reset"),
          on_click=fn() { count.set(0) },
        ),
      ]),
    ],
  )
}

///|
/// @component
pub fn status_footer() -> @ui_dsl.Node {
  @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::symmetric(horizontal=14.0, vertical=10.0),
    bg=Some(@ui_protocol.Color::hex(0xF1F5F9U)),
    radius=10.0,
    test_id=Some("hmr-footer"),
    children=[
      @ui_dsl.text(
        "编辑 cmd/hmr_demo/app.mbt 并保存，即可无感局部热更新且保留计数状态",
        size=12.0,
        color=@ui_protocol.Color::hex(0x64748BU),
        test_id=Some("hmr-footer-text"),
      ),
    ],
  )
}

///|
/// @component
pub fn hmr_demo_app() -> @ui_dsl.Node {
  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::all(20.0),
    gap=14.0,
    bg=Some(@ui_protocol.Color::hex(0xF8FAFCU)),
    test_id=Some("hmr-root"),
    children=[
      header_banner(
        "V8 15.9 JIT + GPU 2D · 保存 .mbt 自动注入并局部热换",
      ),
      counter_card(),
      status_footer(),
    ],
  )
}
