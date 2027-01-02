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
/// Dispatch the 27 dedicated single-component showcase pages across
/// Data Display (14), Navigation & Shell (5), and Feedback & Overlays (8),
/// plus 9 legacy slug aliases for backward compatibility.
pub fn render_display_nav_feedback_component(
  ctx : @core.StudioContext,
  slug : String,
) -> (@ui_dsl.Node, Array[(String, String)])? {
  match slug {
    // Data Display (18)
    "stat-card" => Some(page_stat_card(ctx))
    "descriptions" => Some(page_descriptions(ctx))
    "image-preview" => Some(page_image_preview(ctx))
    "watermark" => Some(page_watermark(ctx))
    "timeline" => Some(page_timeline(ctx))
    "tree" => Some(page_tree(ctx))
    "virtual-list" => Some(page_virtual_list(ctx))
    "virtual-table" => Some(page_virtual_table(ctx))
    "sortable-list" => Some(page_sortable_list(ctx))
    "markdown" => Some(page_markdown(ctx))
    "genui" => Some(page_genui(ctx))
    "webview" => Some(page_webview(ctx))
    "code-editor" => Some(page_code_editor(ctx))
    "progress" => Some(page_progress(ctx))
    "skeleton" => Some(page_skeleton(ctx))
    "empty" => Some(page_empty(ctx))
    "result" => Some(page_result(ctx))
    "headless-primitives" => Some(page_headless_primitives(ctx))
    // Navigation & Shell (9)
    "tabs" => Some(page_tabs(ctx))
    "breadcrumb" => Some(page_breadcrumb(ctx))
    "pagination" => Some(page_pagination(ctx))
    "steps" => Some(page_steps(ctx))
    "scroll-view" => Some(page_scroll_view(ctx))
    "back-top" => Some(page_back_top(ctx))
    "split-pane" => Some(page_split_pane(ctx))
    "app-shell" => Some(page_app_shell(ctx))
    "command-palette" => Some(page_command_palette(ctx))
    // Feedback & Overlays (12)
    "modal" => Some(page_modal(ctx))
    "drawer" => Some(page_drawer(ctx))
    "toast" => Some(page_toast(ctx))
    "loading-bar" => Some(page_loading_bar(ctx))
    "spin" => Some(page_spin(ctx))
    "alert" => Some(page_alert(ctx))
    "popover" => Some(page_popover(ctx))
    "popselect" => Some(page_popselect(ctx))
    "popconfirm" => Some(page_popconfirm(ctx))
    "tooltip" => Some(page_tooltip(ctx))
    "dropdown" => Some(page_dropdown(ctx))
    "menu" => Some(page_menu(ctx))
    "resource-boundary" => Some(page_resource_boundary(ctx))
    // Legacy slug aliases (9)
    "stat-descriptions" => Some(page_stat_card(ctx))
    "timeline-tree" => Some(page_tree(ctx))
    "virtual-list-table" => Some(page_virtual_table(ctx))
    "markdown-editor" => Some(page_code_editor(ctx))
    "feedback-states" => Some(page_progress(ctx))
    "tabs-steps" => Some(page_tabs(ctx))
    "modal-drawer" => Some(page_modal(ctx))
    "toast-alert" => Some(page_toast(ctx))
    "menus-tooltip" => Some(page_menu(ctx))
    _ => None
  }
}
