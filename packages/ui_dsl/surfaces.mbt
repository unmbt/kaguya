///|
/// Declarative high-frequency `StreamingSurface` viewport node that bypasses shared `u_rgba_atlas`
/// (ideal for retro emulators like 320x200 Doom with `FilterMode::Nearest`, video players, and
/// live frame streams). Composes directly with `crt_glass(...)` or any `VisualEffect` in `style`.
pub fn streaming_surface(
  surface_id~ : UInt32,
  source_width~ : Int32,
  source_height~ : Int32,
  filter~ : @ui_protocol.FilterMode = @ui_protocol.FilterMode::Linear,
  style? : Style,
  width? : @ui_protocol.Size,
  height? : @ui_protocol.Size,
  radius? : Float,
  effect? : @ui_protocol.VisualEffect,
  label? : String,
  test_id? : String,
  children~ : Array[Node] = [],
) -> Node {
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Custom)
  let base_layout = match style {
    Some(s) => s.static_layout()
    None => @ui_protocol.LayoutStyle::empty()
  }
  let eff_w = opt_override(width, base_layout.width).unwrap_or(
    @ui_protocol.Size::Px(Float::from_int(source_width)),
  )
  let eff_h = opt_override(height, base_layout.height).unwrap_or(
    @ui_protocol.Size::Px(Float::from_int(source_height)),
  )
  @ui_protocol.emit_set_layout(id, {
    ..base_layout,
    width: Some(eff_w),
    height: Some(eff_h),
  })
  let base_visual = match style {
    Some(s) => s.static_visual()
    None => @ui_protocol.VisualStyle::empty()
  }
  let eff_visual : @ui_protocol.VisualStyle = {
    ..base_visual,
    radius: opt_override(radius, base_visual.radius),
    effect: opt_override(effect, base_visual.effect),
  }
  if has_any_visual(eff_visual) {
    @ui_protocol.emit_set_visual(id, eff_visual)
  }
  @ui_protocol.emit_set_streaming_surface(
    id,
    surface_id,
    source_width,
    source_height,
    filter~,
  )
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(id, tid)
  }
  if label is Some(lbl) {
    @ui_protocol.emit_set_semantics(id, {
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Image),
      label: Some(lbl),
    })
  }
  let node : Node = { id, }
  if style is Some(s) {
    apply_style_dynamics(node, s, eff_visual)
  }
  for child in children {
    attach_child_to_parent(id, child.id)
  }
  node
}

///|
/// Declarative zero-copy `ExternalGpuTexture` viewport node (for 3D engines, GPU Compute
/// simulations, or MSAA paint canvases mounted directly into Kaguya's Z-index UI tree).
/// Automatically validated against the host GPU `device_generation` before every draw.
pub fn external_gpu_viewport(
  handle~ : UInt64,
  generation~ : UInt64,
  source_width~ : Int32,
  source_height~ : Int32,
  opacity~ : Float = 1.0,
  style? : Style,
  width? : @ui_protocol.Size,
  height? : @ui_protocol.Size,
  radius? : Float,
  label? : String,
  test_id? : String,
  children~ : Array[Node] = [],
) -> Node {
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Custom)
  let base_layout = match style {
    Some(s) => s.static_layout()
    None => @ui_protocol.LayoutStyle::empty()
  }
  let eff_w = opt_override(width, base_layout.width).unwrap_or(
    @ui_protocol.Size::Px(Float::from_int(source_width)),
  )
  let eff_h = opt_override(height, base_layout.height).unwrap_or(
    @ui_protocol.Size::Px(Float::from_int(source_height)),
  )
  @ui_protocol.emit_set_layout(id, {
    ..base_layout,
    width: Some(eff_w),
    height: Some(eff_h),
  })
  let base_visual = match style {
    Some(s) => s.static_visual()
    None => @ui_protocol.VisualStyle::empty()
  }
  let eff_visual : @ui_protocol.VisualStyle = {
    ..base_visual,
    radius: opt_override(radius, base_visual.radius),
  }
  if has_any_visual(eff_visual) {
    @ui_protocol.emit_set_visual(id, eff_visual)
  }
  @ui_protocol.emit_set_external_texture(
    id,
    handle,
    generation,
    source_width,
    source_height,
    opacity~,
  )
  if test_id is Some(tid) {
    @ui_protocol.emit_set_test_id(id, tid)
  }
  if label is Some(lbl) {
    @ui_protocol.emit_set_semantics(id, {
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Image),
      label: Some(lbl),
    })
  }
  let node : Node = { id, }
  if style is Some(s) {
    apply_style_dynamics(node, s, eff_visual)
  }
  for child in children {
    attach_child_to_parent(id, child.id)
  }
  node
}
