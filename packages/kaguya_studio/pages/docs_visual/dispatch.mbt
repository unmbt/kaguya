///|
fn vdoc_color_alpha(c : @ui_protocol.Color, alpha : Byte) -> @ui_protocol.Color {
  { ..c, a: alpha, }
}

///|
fn vdoc_text(
  content : String,
  size~ : Float = 13.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  align~ : @ui_protocol.TextAlign = @ui_protocol.TextAlign::Left,
  color_fn~ : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let init_color = @ui_reactive.untracked(fn() { color_fn(t0) })
  let node = @ui_dsl.text(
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
fn vdoc_text_dyn(
  content : () -> String,
  size~ : Float = 13.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  align~ : @ui_protocol.TextAlign = @ui_protocol.TextAlign::Left,
  color_fn~ : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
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
fn vdoc_hex_nibble(n : Int32) -> Char {
  let v = n & 0xF
  if v < 10 {
    Int32::unsafe_to_char('0'.to_int() + v)
  } else {
    Int32::unsafe_to_char('A'.to_int() + (v - 10))
  }
}

///|
fn vdoc_hex_rgb(c : @ui_protocol.Color) -> String {
  let r = c.r.to_int()
  let g = c.g.to_int()
  let b = c.b.to_int()
  let sb = StringBuilder()
  sb.write_char('#')
  sb.write_char(vdoc_hex_nibble(r >> 4))
  sb.write_char(vdoc_hex_nibble(r))
  sb.write_char(vdoc_hex_nibble(g >> 4))
  sb.write_char(vdoc_hex_nibble(g))
  sb.write_char(vdoc_hex_nibble(b >> 4))
  sb.write_char(vdoc_hex_nibble(b))
  sb.to_string()
}

///|
fn vdoc_format_1dp(v : Float) -> String {
  let neg = v < (0.0 : Float)
  let abs_v = if neg { -v } else { v }
  let scaled = (abs_v * (10.0 : Float) + (0.5 : Float)).to_int()
  let whole = scaled / 10
  let frac = scaled % 10
  if neg {
    "-\{whole}.\{frac}"
  } else {
    "\{whole}.\{frac}"
  }
}

///|
fn vdoc_format_2dp(v : Float) -> String {
  let neg = v < (0.0 : Float)
  let abs_v = if neg { -v } else { v }
  let scaled = (abs_v * (100.0 : Float) + (0.5 : Float)).to_int()
  let whole = scaled / 100
  let frac = scaled % 100
  let frac_str = if frac < 10 { "0\{frac}" } else { "\{frac}" }
  if neg {
    "-\{whole}.\{frac_str}"
  } else {
    "\{whole}.\{frac_str}"
  }
}

///|
fn vdoc_bilingual_page(
  ctx : @core.StudioContext,
  render_body : (@core.StudioContext, Bool) -> @ui_dsl.Node,
) -> @ui_dsl.Node {
  @ui_dsl.show(
    fn() { ctx.is_zh() },
    fallback=fn() { render_body(ctx, false) },
    fn() { render_body(ctx, true) },
  )
}

///|
/// Dispatch visual, graphics, shader, media, and ecosystem documentation pages by route slug.
/// Returns `Some((page_node, toc_items))` for the 6 visual/ecosystem doc slugs, or `None` otherwise.
pub fn render_visual_doc(
  ctx : @core.StudioContext,
  slug : String,
) -> (@ui_dsl.Node, Array[(String, String)])? {
  match slug {
    "animation" => Some(render_animation_doc(ctx))
    "shader-gpu" => Some(render_shader_gpu_doc(ctx))
    "theme-fx" => Some(render_theme_fx_doc(ctx))
    "vector-media" => Some(render_vector_media_doc(ctx))
    "i18n-net-query" => Some(render_i18n_net_query_doc(ctx))
    "platform-mcp" => Some(render_platform_mcp_doc(ctx))
    _ => None
  }
}
