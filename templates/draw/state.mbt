///|
/// Active pointer drag gesture on the infinite canvas.
priv enum DragGesture {
  Idle
  Drawing(tool~ : DrawTool, last_wx~ : Double, last_wy~ : Double)
  Panning(
    last_sx~ : Double,
    last_sy~ : Double,
    orig_pan_x~ : Double,
    orig_pan_y~ : Double,
  )
  Shaping(kind~ : ShapeKind, start_wx~ : Double, start_wy~ : Double)
  Lassoing(is_fill~ : Bool, points~ : Array[(Double, Double)])
}

///|
/// Reactive application state bridging `DrawEngine` (multi-layer RGBA8 canvas + camera)
/// with the declarative Kaguya UI tree.
pub struct DrawState {
  engine : DrawEngine
  surface_id : UInt32
  nav_surface_id : UInt32
  settings : Map[DrawTool, ToolSettings]
  mode : @ui_reactive.Signal[DrawMode]
  last_tool : @ui_reactive.Signal[DrawTool]
  ink_tool : @ui_reactive.Signal[DrawTool]
  color : @ui_reactive.Signal[String]
  recents : @ui_reactive.Signal[Array[String]]
  shape : @ui_reactive.Signal[ShapeKind]
  dark : @ui_reactive.Signal[Bool]
  paper : @ui_reactive.Signal[PaperStyle]
  symmetry : @ui_reactive.Signal[SymmetryMode]
  mut last_symmetry : SymmetryMode
  open_popover : @ui_reactive.Signal[PopoverKind]
  navigator_open : @ui_reactive.Signal[Bool]
  recording : @ui_reactive.Signal[Bool]
  recording_secs : @ui_reactive.Signal[Int32]
  recording_events : @ui_reactive.Signal[Int32]
  export_transparent : @ui_reactive.Signal[Bool]
  zoom_pct : @ui_reactive.Signal[Int32]
  can_undo : @ui_reactive.Signal[Bool]
  can_redo : @ui_reactive.Signal[Bool]
  active_layer_id : @ui_reactive.Signal[String]
  layers_rev : @ui_reactive.Signal[Int32]
  brush_size : @ui_reactive.Signal[Double]
  brush_opacity : @ui_reactive.Signal[Double]
  brush_hardness : @ui_reactive.Signal[Double]
  notice : @ui_reactive.Signal[String]
  selected_count : @ui_reactive.Signal[Int32]
  render_rev : @ui_reactive.Signal[Int32]
  nav_rev : @ui_reactive.Signal[Int32]
  mut space_held : Bool
  mut alt_held : Bool
  priv mut gesture : DragGesture
  mut last_pointer_x : Double
  mut last_pointer_y : Double
  mut on_export_png : ((Bytes, String) -> Bool)?
  mut rec_accum_ms : Double
}

///|
pub fn DrawState::new(
  blank~ : Bool = false,
  initial_popover~ : PopoverKind = PopoverKind::None,
  initial_navigator~ : Bool = false,
) -> DrawState {
  let eng = DrawEngine::new(
    view_w=VIEW_W,
    view_h=VIEW_H,
    dark=true,
    paper=PaperStyle::Dots,
  )
  if !blank {
    seed_reference_artwork(eng)
  }
  let settings : Map[DrawTool, ToolSettings] = Map([])
  for t in all_draw_tools() {
    settings[t] = default_tool_settings(t)
  }
  let sid = @engine_core.alloc_streaming_surface_id()
  let nsid = @engine_core.alloc_streaming_surface_id()
  let pen_s = settings.get(DrawTool::Pen).unwrap()
  let st : DrawState = {
    engine: eng,
    surface_id: sid,
    nav_surface_id: nsid,
    settings,
    mode: @ui_reactive.use_signal(DrawMode::Tool(DrawTool::Pen)),
    last_tool: @ui_reactive.use_signal(DrawTool::Pen),
    ink_tool: @ui_reactive.use_signal(DrawTool::Pen),
    color: @ui_reactive.use_signal("ink"),
    recents: @ui_reactive.use_signal(["#E8DCF0", "#7C6BA0", "#F2C6B0"]),
    shape: @ui_reactive.use_signal(ShapeKind::Rect),
    dark: @ui_reactive.use_signal(true),
    paper: @ui_reactive.use_signal(PaperStyle::Dots),
    symmetry: @ui_reactive.use_signal(SymmetryMode::Off),
    last_symmetry: SymmetryMode::Mirror,
    open_popover: @ui_reactive.use_signal(initial_popover),
    navigator_open: @ui_reactive.use_signal(initial_navigator),
    recording: @ui_reactive.use_signal(false),
    recording_secs: @ui_reactive.use_signal(0),
    recording_events: @ui_reactive.use_signal(0),
    export_transparent: @ui_reactive.use_signal(false),
    zoom_pct: @ui_reactive.use_signal(eng.camera.zoom_percent()),
    can_undo: @ui_reactive.use_signal(eng.can_undo()),
    can_redo: @ui_reactive.use_signal(eng.can_redo()),
    active_layer_id: @ui_reactive.use_signal(eng.active_layer_id),
    layers_rev: @ui_reactive.use_signal(1),
    brush_size: @ui_reactive.use_signal(pen_s.size),
    brush_opacity: @ui_reactive.use_signal(pen_s.opacity),
    brush_hardness: @ui_reactive.use_signal(pen_s.hardness),
    notice: @ui_reactive.use_signal(""),
    selected_count: @ui_reactive.use_signal(0),
    render_rev: @ui_reactive.use_signal(1),
    nav_rev: @ui_reactive.use_signal(1),
    space_held: false,
    alt_held: false,
    gesture: DragGesture::Idle,
    last_pointer_x: VIEW_W.to_double() * 0.5,
    last_pointer_y: VIEW_H.to_double() * 0.5,
    on_export_png: None,
    rec_accum_ms: 0.0,
  }
  st.sync_surface()
  st.sync_navigator_surface()
  st
}

///|
/// Register a host callback invoked when the user triggers Export PNG.
pub fn DrawState::set_export_handler(
  self : DrawState,
  handler : (Bytes, String) -> Bool,
) -> Unit {
  self.on_export_png = Some(handler)
}

///|
/// Publish the latest viewport framebuffer into the `StreamingSurface` pool.
pub fn DrawState::sync_surface(self : DrawState) -> Unit {
  let rgba = self.engine.viewport_rgba_bytes()
  let _ = @engine_core.update_streaming_surface(
    self.surface_id,
    self.engine.view_w,
    self.engine.view_h,
    rgba,
  )
}

///|
/// Publish the latest 216x144 Navigator minimap thumbnail into its `StreamingSurface`.
pub fn DrawState::sync_navigator_surface(self : DrawState) -> Unit {
  let rgba = self.engine.render_navigator_rgba()
  let _ = @engine_core.update_streaming_surface(
    self.nav_surface_id,
    NAV_W,
    NAV_H,
    rgba,
  )
}

///|
fn DrawState::bump_render(
  self : DrawState,
  refresh_nav~ : Bool = false,
) -> Unit {
  self.sync_surface()
  self.render_rev.update(fn(v) { v + 1 })
  if refresh_nav && self.navigator_open.peek() {
    self.sync_navigator_surface()
    self.nav_rev.update(fn(v) { v + 1 })
  }
}

///|
fn DrawState::sync_history_signals(self : DrawState) -> Unit {
  self.can_undo.set(self.engine.can_undo())
  self.can_redo.set(self.engine.can_redo())
  self.active_layer_id.set(self.engine.active_layer_id)
  self.layers_rev.update(fn(v) { v + 1 })
  if self.recording.peek() {
    self.recording_events.set(self.engine.total_events)
  }
}

///|
pub fn DrawState::active_brush_tool_peek(self : DrawState) -> DrawTool {
  match self.mode.peek() {
    Tool(t) => t
    Shape => self.ink_tool.peek()
    _ => self.last_tool.peek()
  }
}

///|
pub fn DrawState::active_brush_tool(self : DrawState) -> DrawTool {
  match self.mode.get() {
    Tool(t) => t
    Shape => self.ink_tool.get()
    _ => self.last_tool.get()
  }
}

///|
pub fn DrawState::settings_for(
  self : DrawState,
  tool : DrawTool,
) -> ToolSettings {
  match self.settings.get(tool) {
    Some(s) => s
    None => {
      let d = default_tool_settings(tool)
      self.settings[tool] = d
      d
    }
  }
}

///|
fn DrawState::sync_brush_signals(self : DrawState) -> Unit {
  let t = self.active_brush_tool_peek()
  let s = self.settings_for(t)
  self.brush_size.set(s.size)
  self.brush_opacity.set(s.opacity)
  self.brush_hardness.set(s.hardness)
}

///|
pub fn DrawState::notify(self : DrawState, msg : String) -> Unit {
  self.notice.set(msg)
}

///|
pub fn DrawState::clear_notice(self : DrawState) -> Unit {
  self.notice.set("")
}

///|
pub fn DrawState::set_mode(self : DrawState, next : DrawMode) -> Unit {
  if next == DrawMode::Shape && self.mode.peek() == DrawMode::Shape {
    self.shape.set(next_shape_kind(self.shape.peek()))
    return
  }
  self.mode.set(next)
  match next {
    Tool(t) => {
      self.last_tool.set(t)
      if is_ink_tool(t) {
        self.ink_tool.set(t)
      }
    }
    _ => ()
  }
  let cur_pop = self.open_popover.peek()
  if cur_pop == PopoverKind::Shape || cur_pop == PopoverKind::Brush {
    self.open_popover.set(PopoverKind::None)
  }
  self.sync_brush_signals()
}

///|
pub fn DrawState::select_tool(self : DrawState, tool : DrawTool) -> Unit {
  self.set_mode(DrawMode::Tool(tool))
}

///|
pub fn DrawState::select_shape(self : DrawState, kind : ShapeKind) -> Unit {
  self.shape.set(kind)
  self.mode.set(DrawMode::Shape)
  self.sync_brush_signals()
}

///|
pub fn DrawState::select_color(self : DrawState, c : String) -> Unit {
  self.color.set(c)
  if !is_primary_swatch(c) {
    let prev = self.recents.peek()
    let next : Array[String] = [c]
    for item in prev {
      if item != c && next.length() < 12 {
        next.push(item)
      }
    }
    self.recents.set(next)
  }
  match self.mode.peek() {
    Tool(DrawTool::Eraser) | Eyedropper =>
      self.set_mode(DrawMode::Tool(self.ink_tool.peek()))
    _ => ()
  }
}

///|
pub fn DrawState::current_rgb_peek(self : DrawState) -> (Int32, Int32, Int32) {
  let hex = resolve_color_hex(self.color.peek(), self.dark.peek())
  parse_hex_rgb(hex)
}

///|
pub fn DrawState::set_brush_size(self : DrawState, size : Double) -> Unit {
  let t = self.active_brush_tool_peek()
  let spec = tool_spec(t)
  let s = self.settings_for(t)
  s.size = clamp_d(size, spec.min_size, spec.max_size)
  self.brush_size.set(s.size)
}

///|
pub fn DrawState::step_brush_size(self : DrawState, factor : Double) -> Unit {
  let t = self.active_brush_tool_peek()
  let s = self.settings_for(t)
  self.set_brush_size(s.size * factor)
}

///|
pub fn DrawState::set_brush_opacity(self : DrawState, opacity : Double) -> Unit {
  let t = self.active_brush_tool_peek()
  let s = self.settings_for(t)
  s.opacity = clamp_d(opacity, 0.05, 1.0)
  self.brush_opacity.set(s.opacity)
}

///|
pub fn DrawState::set_brush_hardness(
  self : DrawState,
  hardness : Double,
) -> Unit {
  let t = self.active_brush_tool_peek()
  let s = self.settings_for(t)
  s.hardness = clamp_d(hardness, 0.0, 1.0)
  self.brush_hardness.set(s.hardness)
}

///|
pub fn DrawState::reset_brush_settings(self : DrawState) -> Unit {
  let t = self.active_brush_tool_peek()
  self.settings[t] = default_tool_settings(t)
  self.sync_brush_signals()
}

///|
pub fn DrawState::toggle_popover(self : DrawState, kind : PopoverKind) -> Unit {
  if self.open_popover.peek() == kind {
    self.open_popover.set(PopoverKind::None)
  } else {
    self.open_popover.set(kind)
  }
}

///|
pub fn DrawState::close_popover(self : DrawState) -> Unit {
  if self.open_popover.peek() != PopoverKind::None {
    self.open_popover.set(PopoverKind::None)
  }
}

///|
pub fn DrawState::toggle_navigator(self : DrawState) -> Unit {
  let next = !self.navigator_open.peek()
  self.navigator_open.set(next)
  if next {
    self.sync_navigator_surface()
    self.nav_rev.update(fn(v) { v + 1 })
  }
}

///|
pub fn DrawState::set_dark(self : DrawState, dark : Bool) -> Unit {
  if self.dark.peek() == dark {
    return
  }
  self.dark.set(dark)
  self.engine.dark = dark
  self.engine.bg_dirty = true
  self.engine.composite_full()
  self.bump_render(refresh_nav=true)
}

///|
pub fn DrawState::toggle_dark(self : DrawState) -> Unit {
  self.set_dark(!self.dark.peek())
}

///|
pub fn DrawState::set_paper(self : DrawState, paper : PaperStyle) -> Unit {
  self.paper.set(paper)
  self.engine.paper = paper
  self.engine.bg_dirty = true
  self.engine.composite_full()
  self.bump_render(refresh_nav=true)
}

///|
pub fn DrawState::cycle_paper(self : DrawState) -> Unit {
  self.set_paper(next_paper_style(self.paper.peek()))
}

///|
pub fn DrawState::set_symmetry(self : DrawState, sym : SymmetryMode) -> Unit {
  if sym != SymmetryMode::Off {
    self.last_symmetry = sym
  }
  self.symmetry.set(sym)
  self.engine.symmetry = sym
  self.engine.composite_full()
  self.bump_render()
}

///|
pub fn DrawState::toggle_symmetry(self : DrawState) -> Unit {
  if self.symmetry.peek() == SymmetryMode::Off {
    self.set_symmetry(self.last_symmetry)
  } else {
    self.set_symmetry(SymmetryMode::Off)
  }
}

///|
pub fn DrawState::center_symmetry_on_view(self : DrawState) -> Unit {
  let (wx, wy) = self.engine.camera.screen_to_world(
    self.engine.view_w.to_double() * 0.5,
    self.engine.view_h.to_double() * 0.5,
    self.engine.view_w.to_double(),
    self.engine.view_h.to_double(),
  )
  self.engine.sym_cx = wx
  self.engine.sym_cy = wy
  self.engine.composite_full()
  self.bump_render()
}

///|
pub fn DrawState::zoom_at(
  self : DrawState,
  factor : Double,
  sx : Double,
  sy : Double,
) -> Unit {
  self.engine.camera.zoom_at(
    factor,
    sx,
    sy,
    self.engine.view_w.to_double(),
    self.engine.view_h.to_double(),
  )
  self.zoom_pct.set(self.engine.camera.zoom_percent())
  self.engine.bg_dirty = true
  self.engine.composite_full()
  self.bump_render(refresh_nav=true)
}

///|
pub fn DrawState::zoom_in(self : DrawState) -> Unit {
  self.zoom_at(
    1.25,
    self.engine.view_w.to_double() * 0.5,
    self.engine.view_h.to_double() * 0.5,
  )
}

///|
pub fn DrawState::zoom_out(self : DrawState) -> Unit {
  self.zoom_at(
    0.8,
    self.engine.view_w.to_double() * 0.5,
    self.engine.view_h.to_double() * 0.5,
  )
}

///|
pub fn DrawState::zoom_reset_100(self : DrawState) -> Unit {
  self.engine.camera.zoom = 1.0
  self.engine.camera.pan_x = 0.0
  self.engine.camera.pan_y = 0.0
  self.zoom_pct.set(100)
  self.engine.bg_dirty = true
  self.engine.composite_full()
  self.bump_render(refresh_nav=true)
}

///|
pub fn DrawState::center_camera_on_world(
  self : DrawState,
  wx : Double,
  wy : Double,
) -> Unit {
  self.engine.camera.pan_x = -wx * self.engine.camera.zoom
  self.engine.camera.pan_y = -wy * self.engine.camera.zoom
  self.engine.bg_dirty = true
  self.engine.composite_full()
  self.bump_render(refresh_nav=true)
}

///|
pub fn DrawState::undo(self : DrawState) -> Unit {
  if self.engine.undo() {
    self.sync_history_signals()
    self.bump_render(refresh_nav=true)
  }
}

///|
pub fn DrawState::redo(self : DrawState) -> Unit {
  if self.engine.redo() {
    self.sync_history_signals()
    self.bump_render(refresh_nav=true)
  }
}

///|
pub fn DrawState::add_layer(self : DrawState) -> Unit {
  let _ = self.engine.add_layer()
  self.sync_history_signals()
  self.bump_render(refresh_nav=true)
}

///|
pub fn DrawState::duplicate_active_layer(self : DrawState) -> Unit {
  let _ = self.engine.duplicate_active_layer()
  self.sync_history_signals()
  self.bump_render(refresh_nav=true)
}

///|
pub fn DrawState::delete_active_layer(self : DrawState) -> Unit {
  if self.engine.delete_active_layer() {
    self.sync_history_signals()
    self.bump_render(refresh_nav=true)
  }
}

///|
pub fn DrawState::merge_active_down(self : DrawState) -> Unit {
  if self.engine.merge_active_down() {
    self.sync_history_signals()
    self.bump_render(refresh_nav=true)
  }
}

///|
pub fn DrawState::clear_active_layer(self : DrawState) -> Unit {
  self.engine.clear_active_layer()
  self.sync_history_signals()
  self.bump_render(refresh_nav=true)
}

///|
pub fn DrawState::select_layer(self : DrawState, id : String) -> Unit {
  self.engine.active_layer_id = id
  self.active_layer_id.set(id)
  self.layers_rev.update(fn(v) { v + 1 })
}

///|
pub fn DrawState::toggle_layer_visibility(
  self : DrawState,
  id : String,
) -> Unit {
  self.engine.toggle_layer_visibility(id)
  self.layers_rev.update(fn(v) { v + 1 })
  self.bump_render(refresh_nav=true)
}

///|
pub fn DrawState::set_layer_opacity(
  self : DrawState,
  id : String,
  opacity : Double,
) -> Unit {
  self.engine.set_layer_opacity(id, opacity)
  self.layers_rev.update(fn(v) { v + 1 })
  self.bump_render(refresh_nav=true)
}

///|
pub fn DrawState::set_layer_blend_mode(
  self : DrawState,
  id : String,
  blend : LayerBlendMode,
) -> Unit {
  self.engine.set_layer_blend_mode(id, blend)
  self.layers_rev.update(fn(v) { v + 1 })
  self.bump_render(refresh_nav=true)
}

///|
pub fn DrawState::load_poppy_study(self : DrawState) -> Unit {
  seed_poppy_study(self.engine)
  self.zoom_pct.set(self.engine.camera.zoom_percent())
  self.open_popover.set(PopoverKind::None)
  self.sync_history_signals()
  self.bump_render(refresh_nav=true)
  self.notify("Loaded Poppy Study (3 layers)")
}

///|
pub fn DrawState::clear_canvas(self : DrawState) -> Unit {
  self.engine.clear_all_layers()
  self.selected_count.set(0)
  self.open_popover.set(PopoverKind::None)
  self.sync_history_signals()
  self.bump_render(refresh_nav=true)
  self.notify("Canvas cleared")
}

///|
pub fn DrawState::toggle_recording(self : DrawState) -> Unit {
  let next = !self.recording.peek()
  self.recording.set(next)
  if next {
    self.recording_secs.set(0)
    self.rec_accum_ms = 0.0
    self.recording_events.set(self.engine.total_events)
    self.notify("Recording session started")
  } else {
    self.notify(
      "Recording saved (\{format_record_time(self.recording_secs.peek())})",
    )
  }
}

///|
/// Advance live recording clock by `dt_ms` milliseconds.
pub fn DrawState::tick(self : DrawState, dt_ms : Double) -> Bool {
  if !self.recording.peek() {
    return false
  }
  self.rec_accum_ms = self.rec_accum_ms + dt_ms
  if self.rec_accum_ms >= 1000.0 {
    let whole = (self.rec_accum_ms / 1000.0).to_int()
    self.rec_accum_ms = self.rec_accum_ms - whole.to_double() * 1000.0
    self.recording_secs.update(fn(s) { s + whole })
    return true
  }
  false
}

///|
/// Export the composited drawing to PNG bytes and invoke any registered host writer.
pub fn DrawState::trigger_export_png(self : DrawState) -> Bytes {
  let png = self.engine.export_png_bytes(
    transparent=self.export_transparent.peek(),
  )
  let filename = "kaguya_draw_export.png"
  let saved = match self.on_export_png {
    Some(cb) => cb(png, filename)
    None => true
  }
  self.open_popover.set(PopoverKind::None)
  if saved {
    self.notify("Exported \{filename} (\{png.length()} bytes)")
  } else {
    self.notify("Export failed")
  }
  png
}

///|
fn DrawState::effective_mode_peek(self : DrawState) -> DrawMode {
  if self.space_held {
    DrawMode::Hand
  } else if self.alt_held {
    DrawMode::Eyedropper
  } else {
    self.mode.peek()
  }
}

///|
/// Handle `PointerDown` on the infinite canvas viewport.
pub fn DrawState::on_canvas_pointer_down(
  self : DrawState,
  sx : Float,
  sy : Float,
  button : Byte,
  modifiers : Byte,
) -> Unit {
  let x = sx.to_double()
  let y = sy.to_double()
  self.last_pointer_x = x
  self.last_pointer_y = y
  if self.open_popover.peek() != PopoverKind::None {
    self.open_popover.set(PopoverKind::None)
  }
  if self.notice.peek().length() > 0 {
    self.notice.set("")
  }
  let vw = self.engine.view_w.to_double()
  let vh = self.engine.view_h.to_double()
  let (wx, wy) = self.engine.camera.screen_to_world(x, y, vw, vh)

  // Middle (1) or Right (2) drag pans camera smoothly
  if button == b'\x01' || button == b'\x02' {
    self.gesture = DragGesture::Panning(
      last_sx=x,
      last_sy=y,
      orig_pan_x=self.engine.camera.pan_x,
      orig_pan_y=self.engine.camera.pan_y,
    )
    return
  }

  let alt_mod = (modifiers.to_int() & @ui_protocol.KEY_MOD_ALT.to_int()) != 0
  let eff = if alt_mod {
    DrawMode::Eyedropper
  } else {
    self.effective_mode_peek()
  }

  match eff {
    Hand =>
      self.gesture = DragGesture::Panning(
        last_sx=x,
        last_sy=y,
        orig_pan_x=self.engine.camera.pan_x,
        orig_pan_y=self.engine.camera.pan_y,
      )
    Eyedropper => {
      let (r, g, b) = self.engine.pick_color_screen(x, y)
      let picked = format_hex_rgb(r, g, b)
      self.select_color(picked)
      self.notify("Picked \{picked}")
      self.gesture = DragGesture::Idle
    }
    Select => {
      let pts : Array[(Double, Double)] = [(wx, wy)]
      self.engine.preview = OverlayPreview::LassoPath(points=pts, is_fill=false)
      self.gesture = DragGesture::Lassoing(is_fill=false, points=pts)
      self.engine.composite_full()
      self.bump_render()
    }
    Shape => {
      let kind = self.shape.peek()
      let rgb = self.current_rgb_peek()
      let s = self.settings_for(self.ink_tool.peek())
      self.engine.preview = OverlayPreview::ShapeDrag(
        kind~,
        x0=wx,
        y0=wy,
        x1=wx,
        y1=wy,
        color=rgb,
        size=s.size,
      )
      self.gesture = DragGesture::Shaping(kind~, start_wx=wx, start_wy=wy)
      self.engine.composite_full()
      self.bump_render()
    }
    Tool(DrawTool::Bucket) => {
      let rgb = self.current_rgb_peek()
      let s = self.settings_for(DrawTool::Bucket)
      if self.engine.flood_fill_world(wx, wy, rgb, s.opacity, s.tolerance) {
        self.sync_history_signals()
        self.bump_render(refresh_nav=true)
      }
      self.gesture = DragGesture::Idle
    }
    Tool(DrawTool::LassoFill) => {
      let pts : Array[(Double, Double)] = [(wx, wy)]
      self.engine.preview = OverlayPreview::LassoPath(points=pts, is_fill=true)
      self.gesture = DragGesture::Lassoing(is_fill=true, points=pts)
      self.engine.composite_full()
      self.bump_render()
    }
    Tool(tool) => {
      self.engine.begin_stroke_tx()
      let rgb = self.current_rgb_peek()
      let s = self.settings_for(tool)
      self.engine.stroke_segment_world(tool, wx, wy, wx, wy, rgb, s)
      self.gesture = DragGesture::Drawing(tool~, last_wx=wx, last_wy=wy)
      self.bump_render()
    }
  }
}

///|
/// Handle `PointerMove` on the infinite canvas viewport.
pub fn DrawState::on_canvas_pointer_move(
  self : DrawState,
  sx : Float,
  sy : Float,
) -> Unit {
  let x = sx.to_double()
  let y = sy.to_double()
  self.last_pointer_x = x
  self.last_pointer_y = y
  let vw = self.engine.view_w.to_double()
  let vh = self.engine.view_h.to_double()
  let (wx, wy) = self.engine.camera.screen_to_world(x, y, vw, vh)

  match self.gesture {
    Idle => ()
    Panning(last_sx~, last_sy~, orig_pan_x~, orig_pan_y~) => {
      self.engine.camera.pan_x = orig_pan_x + (x - last_sx)
      self.engine.camera.pan_y = orig_pan_y + (y - last_sy)
      self.engine.bg_dirty = true
      self.engine.composite_full()
      self.bump_render(refresh_nav=true)
    }
    Drawing(tool~, last_wx~, last_wy~) => {
      let rgb = self.current_rgb_peek()
      let s = self.settings_for(tool)
      let smooth = clamp_d(s.streamline * 0.55, 0.0, 0.55)
      let tx = last_wx + (wx - last_wx) * (1.0 - smooth)
      let ty = last_wy + (wy - last_wy) * (1.0 - smooth)
      self.engine.stroke_segment_world(tool, last_wx, last_wy, tx, ty, rgb, s)
      self.gesture = DragGesture::Drawing(tool~, last_wx=tx, last_wy=ty)
      self.bump_render()
    }
    Shaping(kind~, start_wx~, start_wy~) => {
      let rgb = self.current_rgb_peek()
      let s = self.settings_for(self.ink_tool.peek())
      self.engine.preview = OverlayPreview::ShapeDrag(
        kind~,
        x0=start_wx,
        y0=start_wy,
        x1=wx,
        y1=wy,
        color=rgb,
        size=s.size,
      )
      self.engine.composite_full()
      self.bump_render()
    }
    Lassoing(is_fill~, points~) => {
      let last = points[points.length() - 1]
      let d2 = (wx - last.0) * (wx - last.0) + (wy - last.1) * (wy - last.1)
      if d2 >= 9.0 {
        points.push((wx, wy))
        self.engine.preview = OverlayPreview::LassoPath(points~, is_fill~)
        self.engine.composite_full()
        self.bump_render()
      }
    }
  }
}

///|
/// Handle `PointerUp` on the infinite canvas viewport.
pub fn DrawState::on_canvas_pointer_up(
  self : DrawState,
  sx : Float,
  sy : Float,
) -> Unit {
  let x = sx.to_double()
  let y = sy.to_double()
  self.last_pointer_x = x
  self.last_pointer_y = y
  let vw = self.engine.view_w.to_double()
  let vh = self.engine.view_h.to_double()
  let (wx, wy) = self.engine.camera.screen_to_world(x, y, vw, vh)

  match self.gesture {
    Idle => ()
    Panning(..) => self.gesture = DragGesture::Idle
    Drawing(..) => {
      let _ = self.engine.commit_stroke_tx()
      self.gesture = DragGesture::Idle
      self.sync_history_signals()
      self.bump_render(refresh_nav=true)
    }
    Shaping(kind~, start_wx~, start_wy~) => {
      self.engine.preview = OverlayPreview::None
      let ink = self.ink_tool.peek()
      let rgb = self.current_rgb_peek()
      let s = self.settings_for(ink)
      let _ = self.engine.commit_shape_world(
        kind, start_wx, start_wy, wx, wy, ink, rgb, s,
      )
      self.gesture = DragGesture::Idle
      self.sync_history_signals()
      self.engine.composite_full()
      self.bump_render(refresh_nav=true)
    }
    Lassoing(is_fill~, points~) => {
      self.engine.preview = OverlayPreview::None
      if is_fill {
        let rgb = self.current_rgb_peek()
        let s = self.settings_for(DrawTool::LassoFill)
        let _ = self.engine.commit_lasso_fill(points, rgb, s.opacity)
        self.sync_history_signals()
      } else if points.length() >= 3 {
        let mut min_x = points[0].0
        let mut min_y = points[0].1
        let mut max_x = points[0].0
        let mut max_y = points[0].1
        for p in points {
          if p.0 < min_x {
            min_x = p.0
          }
          if p.1 < min_y {
            min_y = p.1
          }
          if p.0 > max_x {
            max_x = p.0
          }
          if p.1 > max_y {
            max_y = p.1
          }
        }
        self.engine.selection_bounds = Some((min_x, min_y, max_x, max_y))
        self.selected_count.set(1)
      }
      self.gesture = DragGesture::Idle
      self.engine.composite_full()
      self.bump_render(refresh_nav=true)
    }
  }
}

///|
/// Handle mouse wheel `Scroll` on the canvas to zoom smoothly around cursor position.
pub fn DrawState::on_canvas_scroll(
  self : DrawState,
  _dx : Float,
  dy : Float,
) -> Unit {
  if dy == (0.0 : Float) {
    return
  }
  let (ax, ay) = match @ui_protocol.last_pointer_pos() {
    Some((px, py)) => (px.to_double(), py.to_double())
    None => (self.last_pointer_x, self.last_pointer_y)
  }
  // Negative dy (wheel up) zooms in, positive dy (wheel down) zooms out
  let raw = @math.pow(1.0018, -dy.to_double())
  let factor = clamp_d(raw, 0.72, 1.38)
  self.zoom_at(factor, ax, ay)
}

///|
/// Handle keyboard shortcuts from `run_window(on_key=...)` or headless tests.
pub fn DrawState::handle_key(
  self : DrawState,
  key_code : UInt32,
  modifiers : Byte,
  is_down : Bool,
) -> Bool {
  // Space hold-pan
  if key_code == @ui_protocol.KEY_SPACE {
    self.space_held = is_down
    return true
  }
  // Alt hold-eyedropper (Win32 VK_MENU = 18)
  if key_code == 18U {
    self.alt_held = is_down
    return true
  }
  if !is_down {
    return false
  }
  let mods = modifiers.to_int()
  let ctrl = (mods & @ui_protocol.KEY_MOD_CTRL.to_int()) != 0 ||
    (mods & @ui_protocol.KEY_MOD_META.to_int()) != 0
  let shift = (mods & @ui_protocol.KEY_MOD_SHIFT.to_int()) != 0

  if ctrl {
    if key_code == @ui_protocol.KEY_Z {
      if shift {
        self.redo()
      } else {
        self.undo()
      }
      return true
    } else if key_code == @ui_protocol.KEY_Y {
      self.redo()
      return true
    } else if key_code == 48U {
      self.zoom_reset_100()
      return true
    } else if key_code == 187U || key_code == 61U {
      self.zoom_in()
      return true
    } else if key_code == 189U || key_code == 45U {
      self.zoom_out()
      return true
    }
    return false
  }

  if key_code == @ui_protocol.KEY_ESCAPE {
    if self.open_popover.peek() != PopoverKind::None {
      self.open_popover.set(PopoverKind::None)
    } else if self.engine.selection_bounds is Some(_) {
      self.engine.selection_bounds = None
      self.selected_count.set(0)
      self.engine.composite_full()
      self.bump_render()
    }
    return true
  }

  // Shift+N toggles Navigator minimap
  if shift && key_code == 78U {
    self.toggle_navigator()
    return true
  }

  // Bracket keys [ / ] step brush size
  if key_code == 219U || key_code == 91U {
    self.step_brush_size(1.0 / 1.15)
    return true
  }
  if key_code == 221U || key_code == 93U {
    self.step_brush_size(1.15)
    return true
  }

  // 0 resets zoom to 100%
  if key_code == 48U {
    self.zoom_reset_100()
    return true
  }

  match key_code {
    80U => {
      self.select_tool(DrawTool::Pen)
      true
    }
    66U => {
      self.select_tool(DrawTool::Brush)
      true
    }
    77U => {
      self.select_tool(DrawTool::Marker)
      true
    }
    78U => {
      self.select_tool(DrawTool::Pencil)
      true
    }
    69U => {
      self.select_tool(DrawTool::Eraser)
      true
    }
    83U => {
      self.select_tool(DrawTool::Spray)
      true
    }
    65U => {
      self.select_tool(DrawTool::Airbrush)
      true
    }
    75U => {
      self.select_tool(DrawTool::Bucket)
      true
    }
    70U => {
      self.select_tool(DrawTool::LassoFill)
      true
    }
    68U => {
      self.select_tool(DrawTool::Smudge)
      true
    }
    76U => {
      self.set_mode(DrawMode::Select)
      true
    }
    85U => {
      self.set_mode(DrawMode::Shape)
      true
    }
    73U => {
      self.set_mode(DrawMode::Eyedropper)
      true
    }
    72U => {
      self.set_mode(DrawMode::Hand)
      true
    }
    89U => {
      self.toggle_symmetry()
      true
    }
    71U => {
      self.cycle_paper()
      true
    }
    _ => false
  }
}
