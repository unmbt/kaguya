///|
fn zh_en(ctx : @core.StudioContext, zh : String, en : String) -> String {
  if ctx.is_zh_peek() {
    zh
  } else {
    en
  }
}

///|
fn themed_text(
  content : String,
  size~ : Float = 13.5,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  muted~ : Bool = false,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.text(
    content,
    size~,
    weight~,
    color=if muted { t0.text_secondary } else { t0.text_primary },
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  @ui_dsl.bind_text_style(node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: size,
      weight,
      color: if muted {
        t.text_secondary
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  node
}

///|
fn themed_text_dyn(
  content : () -> String,
  size~ : Float = 13.5,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  muted~ : Bool = false,
  accent~ : Bool = false,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let init_color = if accent {
    t0.accent_primary
  } else if muted {
    t0.text_secondary
  } else {
    t0.text_primary
  }
  let node = @ui_dsl.text_dyn(
    content,
    size~,
    weight~,
    color=init_color,
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  @ui_dsl.bind_text_style(node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: size,
      weight,
      color: if accent {
        t.accent_primary
      } else if muted {
        t.text_secondary
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  node
}

///|
fn readout_pill(content : () -> String, test_id? : String) -> @ui_dsl.Node {
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.shrinkable(),
      @ui_dsl.pad_xy(12.0, 8.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[
      themed_text_dyn(
        content,
        size=12.5,
        weight=@ui_protocol.FontWeight::Medium,
        accent=true,
        test_id?,
      ),
    ],
  )
}

///|
/// Dispatch the 11 Naive UI-style component showcase pages across
/// Data Display (5), Navigation & Shell (3), and Feedback & Overlays (3).
pub fn render_display_nav_feedback_component(
  ctx : @core.StudioContext,
  slug : String,
) -> (@ui_dsl.Node, Array[(String, String)])? {
  match slug {
    "stat-descriptions" => Some(page_stat_descriptions(ctx))
    "timeline-tree" => Some(page_timeline_tree(ctx))
    "virtual-list-table" => Some(page_virtual_list_table(ctx))
    "markdown-editor" => Some(page_markdown_editor(ctx))
    "feedback-states" => Some(page_feedback_states(ctx))
    "tabs-steps" => Some(page_tabs_steps(ctx))
    "app-shell" => Some(page_app_shell(ctx))
    "command-palette" => Some(page_command_palette(ctx))
    "modal-drawer" => Some(page_modal_drawer(ctx))
    "toast-alert" => Some(page_toast_alert(ctx))
    "menus-tooltip" => Some(page_menus_tooltip(ctx))
    _ => None
  }
}
