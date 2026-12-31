///|
fn lab_color_alpha(c : @ui_protocol.Color, alpha : Byte) -> @ui_protocol.Color {
  { ..c, a: alpha, }
}

///|
fn lab_text_dyn(
  content : () -> String,
  size~ : Float = 13.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  color_fn~ : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  align~ : @ui_protocol.TextAlign = @ui_protocol.TextAlign::Left,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let init_color = @ui_reactive.untracked(fn() { color_fn(t0) })
  let node = @ui_dsl.text_dyn(
    content,
    size~,
    weight~,
    color=init_color,
    align~,
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  @ui_dsl.bind_text_style(node, fn() {
    let t = @ui_dsl.use_theme()
    { font_size: size, weight, color: color_fn(t), align, monospace: false, }
  })
  node
}

///|
fn lab_bind_clickable(
  node : @ui_dsl.Node,
  label : String,
  on_click : () -> Unit,
) -> @ui_dsl.Node {
  @ui_protocol.emit_set_semantics(node.id(), {
    ..@ui_protocol.A11yProps::empty(),
    role: Some(@ui_protocol.A11yRole::Button),
    label: Some(label),
    state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
  })
  let hid = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
        on_click()
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) if key_code == @ui_protocol.KEY_ENTER ||
        key_code == @ui_protocol.KEY_SPACE => on_click()
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(node.id(), @ui_protocol.EventKind::Click, hid)
  @ui_protocol.emit_bind_event(node.id(), @ui_protocol.EventKind::KeyDown, hid)
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
  node
}

///|
/// Dispatch an interactive Lab route (`"mcp-todo"` or `"creative-gpu"`) to its view node
/// and right-rail table-of-contents anchors.
pub fn render_lab(
  ctx : @core.StudioContext,
  slug : String,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  match slug {
    "creative-gpu" => render_creative_gpu_lab(ctx)
    _ => render_mcp_todo_lab(ctx)
  }
}
