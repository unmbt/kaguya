///|
/// Active fluid simulation scene preset.
#derive(Eq, Debug)
pub(all) enum SceneId {
  Water
  Slime
  Lava
}

///|
pub fn SceneId::label(self : SceneId) -> String {
  match self {
    Water => "Water"
    Slime => "Slime"
    Lava => "Lava"
  }
}

///|
pub fn SceneId::key(self : SceneId) -> String {
  match self {
    Water => "water"
    Slime => "slime"
    Lava => "lava"
  }
}

///|
pub fn SceneId::from_string(s : String) -> SceneId {
  match s {
    "slime" | "Slime" => Slime
    "lava" | "Lava" => Lava
    _ => Water
  }
}

///|
/// Interactive viewport tool selected in the left floating rail.
#derive(Eq, Debug)
pub(all) enum ToolKind {
  Orbit
  Stir
  Pull
  Pour
  Drain
  Obstacle
}

///|
pub fn ToolKind::label(self : ToolKind) -> String {
  match self {
    Orbit => "Orbit"
    Stir => "Stir"
    Pull => "Pull"
    Pour => "Pour"
    Drain => "Drain"
    Obstacle => "Drop obstacle"
  }
}

///|
pub fn ToolKind::shortcut(self : ToolKind) -> String {
  match self {
    Orbit => "1"
    Stir => "2"
    Pull => "3"
    Pour => "4"
    Drain => "5"
    Obstacle => "6"
  }
}

///|
pub fn ToolKind::key(self : ToolKind) -> String {
  match self {
    Orbit => "orbit"
    Stir => "stir"
    Pull => "pull"
    Pour => "pour"
    Drain => "drain"
    Obstacle => "obstacle"
  }
}

///|
/// Live Frame Debugger render target visualization mode.
#derive(Eq, Debug)
pub(all) enum DebugView {
  Final
  FluidDepth
  SurfaceNormals
  FoamMask
  TerrainAlbedo
  ShadowsAO
}

///|
pub fn all_debug_views() -> Array[DebugView] {
  [Final, FluidDepth, SurfaceNormals, FoamMask, TerrainAlbedo, ShadowsAO]
}

///|
pub fn DebugView::label(self : DebugView) -> String {
  match self {
    Final => "Final image"
    FluidDepth => "Fluid depth"
    SurfaceNormals => "Surface normals"
    FoamMask => "Foam & spray"
    TerrainAlbedo => "Terrain albedo"
    ShadowsAO => "Shadows & AO"
  }
}

///|
pub fn DebugView::kind_tag(self : DebugView) -> String {
  match self {
    Final => "HDR"
    FluidDepth => "depth"
    SurfaceNormals => "normals"
    FoamMask => "mask"
    TerrainAlbedo => "colour"
    ShadowsAO => "data"
  }
}

///|
pub fn DebugView::key(self : DebugView) -> String {
  match self {
    Final => "final"
    FluidDepth => "depth"
    SurfaceNormals => "normals"
    FoamMask => "foam"
    TerrainAlbedo => "albedo"
    ShadowsAO => "shadow"
  }
}

///|
pub fn DebugView::from_string(s : String) -> DebugView {
  match s {
    "depth" | "Fluid depth" => FluidDepth
    "normals" | "Surface normals" => SurfaceNormals
    "foam" | "Foam & spray" => FoamMask
    "albedo" | "Terrain albedo" => TerrainAlbedo
    "shadow" | "shadows" | "Shadows & AO" => ShadowsAO
    _ => Final
  }
}

///|
/// Render quality tier controlling live raymarch surface resolution.
#derive(Eq, Debug)
pub(all) enum QualityLevel {
  Low
  Medium
  High
  Ultra
}

///|
pub fn QualityLevel::label(self : QualityLevel) -> String {
  match self {
    Low => "low"
    Medium => "medium"
    High => "high"
    Ultra => "ultra"
  }
}

///|
pub fn QualityLevel::dimensions(self : QualityLevel) -> (Int32, Int32) {
  match self {
    Low => (280, 175)
    Medium => (360, 225)
    High => (448, 280)
    Ultra => (640, 400)
  }
}

///|
/// Active Settings sidebar tab.
#derive(Eq, Debug)
pub(all) enum SettingsTab {
  Fluid
  Surface
  Post
}

///|
pub fn SettingsTab::label(self : SettingsTab) -> String {
  match self {
    Fluid => "Fluid"
    Surface => "Surface"
    Post => "Post"
  }
}

///|
/// Open floating popover menu.
#derive(Eq, Debug)
pub(all) enum PopoverKind {
  None
  Debugger
  Shortcuts
  Timings
}

///|
/// User-dropped spherical wet boulder sitting inside the fluid cove.
#derive(Eq, Debug)
pub(all) struct Obstacle {
  x : Float
  y : Float
  z : Float
  radius : Float
}

///|
/// Orbitable 3D perspective camera state.
pub struct CameraState {
  mut yaw : Float
  mut pitch : Float
  mut dist : Float
  mut target_x : Float
  mut target_y : Float
  mut target_z : Float
}

///|
pub fn CameraState::for_scene(scene : SceneId) -> CameraState {
  match scene {
    Water =>
      {
        yaw: (0.04 : Float),
        pitch: (0.86 : Float),
        dist: (3.08 : Float),
        target_x: (0.06 : Float),
        target_y: (0.08 : Float),
        target_z: (0.05 : Float),
      }
    Slime =>
      {
        yaw: (-0.12 : Float),
        pitch: (0.82 : Float),
        dist: (2.98 : Float),
        target_x: (0.0 : Float),
        target_y: (0.06 : Float),
        target_z: (0.04 : Float),
      }
    Lava =>
      {
        yaw: (0.14 : Float),
        pitch: (0.80 : Float),
        dist: (3.12 : Float),
        target_x: (0.02 : Float),
        target_y: (0.04 : Float),
        target_z: (0.02 : Float),
      }
  }
}

///|
/// Per-stage frame timing readout displayed in the Frame Debugger and Timings popover.
#derive(Eq, Debug)
pub(all) struct StageTiming {
  name : String
  ms : Float
}

///|
/// Prebaked high-detail terrain & shadow map for fast interactive 3D raymarching.
pub struct BakedTerrain {
  width : Int32
  height : Int32
  h : FixedArray[Float]
  nx : FixedArray[Float]
  ny : FixedArray[Float]
  nz : FixedArray[Float]
  albedo_r : FixedArray[Float]
  albedo_g : FixedArray[Float]
  albedo_b : FixedArray[Float]
  shadow : FixedArray[Float]
  ao : FixedArray[Float]
  kind : FixedArray[Byte] // 0=seabed, 1=sand, 2=rock, 3=wet_rock, 4=foliage
  wetness : FixedArray[Float]
  roughness : FixedArray[Float]
}

///|
/// Full reactive and simulation state for Kaguya FluidSim.
pub struct FluidSimState {
  surface_id : UInt32
  scene : @ui_reactive.Signal[SceneId]
  tool : @ui_reactive.Signal[ToolKind]
  paused : @ui_reactive.Signal[Bool]
  debug_view : @ui_reactive.Signal[DebugView]
  hdr : @ui_reactive.Signal[Bool]
  quality : @ui_reactive.Signal[QualityLevel]
  panel_open : @ui_reactive.Signal[Bool]
  settings_tab : @ui_reactive.Signal[SettingsTab]
  popover : @ui_reactive.Signal[PopoverKind]
  // Simulation & look controls
  time_scale : @ui_reactive.Signal[Float]
  gravity : @ui_reactive.Signal[Float]
  viscosity : @ui_reactive.Signal[Float]
  tool_radius : @ui_reactive.Signal[Float]
  tool_strength : @ui_reactive.Signal[Float]
  emitter_on : @ui_reactive.Signal[Bool]
  waves_on : @ui_reactive.Signal[Bool]
  foam_amount : @ui_reactive.Signal[Float]
  caustics_amount : @ui_reactive.Signal[Float]
  refraction_amount : @ui_reactive.Signal[Float]
  exposure : @ui_reactive.Signal[Float]
  bloom_amount : @ui_reactive.Signal[Float]
  sun_shadows : @ui_reactive.Signal[Bool]
  // Telemetry signals
  fps : @ui_reactive.Signal[Float]
  frame_ms : @ui_reactive.Signal[Float]
  sim_ms : @ui_reactive.Signal[Float]
  active_cells : @ui_reactive.Signal[Int32]
  obstacle_count : @ui_reactive.Signal[Int32]
  stage_timings : @ui_reactive.Signal[Array[StageTiming]]
  frame_rev : @ui_reactive.Signal[Int32]
  // Non-reactive high-frequency simulation & render state
  sim_w : Int32
  sim_h : Int32
  fluid_depth : FixedArray[Float]
  fluid_vel_x : FixedArray[Float]
  fluid_vel_z : FixedArray[Float]
  fluid_foam : FixedArray[Float]
  fluid_temp : FixedArray[Float]
  fluid_bed : FixedArray[Float]
  scratch_a : FixedArray[Float]
  scratch_b : FixedArray[Float]
  scratch_c : FixedArray[Float]
  obstacles : Array[Obstacle]
  camera : CameraState
  mut terrain : BakedTerrain
  bake_w : Int32
  bake_h : Int32
  mut render_w : Int32
  mut render_h : Int32
  fixed_render_size : Bool
  mut pixel_buf : FixedArray[Byte]
  mut sim_time : Float
  mut wave_phase : Float
  mut pointer_down : Bool
  mut pointer_button : Byte
  mut pointer_x : Float
  mut pointer_y : Float
  mut last_drag_x : Float
  mut last_drag_y : Float
  mut viewport_w : Float
  mut viewport_h : Float
  mut dirty_render : Bool
  mut step_budget : Int32
}

///|
pub fn clamp_f(v : Float, lo : Float, hi : Float) -> Float {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
pub fn lerp_f(a : Float, b : Float, t : Float) -> Float {
  a + (b - a) * t
}

///|
pub fn smoothstep_f(edge0 : Float, edge1 : Float, x : Float) -> Float {
  let d = edge1 - edge0
  if d == (0.0 : Float) {
    return if x < edge0 { (0.0 : Float) } else { (1.0 : Float) }
  }
  let t = clamp_f((x - edge0) / d, (0.0 : Float), (1.0 : Float))
  t * t * ((3.0 : Float) - (2.0 : Float) * t)
}

///|
pub fn format_fixed_1(v : Float) -> String {
  let scaled = (v * (10.0 : Float) + (0.5 : Float)).to_int()
  let whole = scaled / 10
  let frac = if scaled % 10 < 0 { -(scaled % 10) } else { scaled % 10 }
  "\{whole}.\{frac}"
}

///|
pub fn format_fixed_2(v : Float) -> String {
  let scaled = (v * (100.0 : Float) + (0.5 : Float)).to_int()
  let whole = scaled / 100
  let rem = if scaled % 100 < 0 { -(scaled % 100) } else { scaled % 100 }
  if rem < 10 {
    "\{whole}.0\{rem}"
  } else {
    "\{whole}.\{rem}"
  }
}

///|
pub fn format_count(n : Int32) -> String {
  if n >= 1000000 {
    let f = Float::from_int(n) / (1000000.0 : Float)
    "\{format_fixed_1(f)}M"
  } else if n >= 10000 {
    "\{(n + 500) / 1000}k"
  } else if n >= 1000 {
    let f = Float::from_int(n) / (1000.0 : Float)
    "\{format_fixed_1(f)}k"
  } else {
    "\{n}"
  }
}

///|
/// Create a new initialized FluidSimState with prebaked terrain and initial wave state.
pub fn FluidSimState::new(
  initial_scene~ : SceneId = SceneId::Water,
  initial_quality~ : QualityLevel = QualityLevel::High,
  initial_panel_open~ : Bool = false,
  initial_popover~ : PopoverKind = PopoverKind::None,
  initial_debug_view~ : DebugView = DebugView::Final,
  render_w~ : Int32 = 0,
  render_h~ : Int32 = 0,
  bake_w~ : Int32 = 240,
  bake_h~ : Int32 = 180,
) -> FluidSimState {
  let (q_w, q_h) = initial_quality.dimensions()
  let eff_rw = if render_w > 0 { render_w } else { q_w }
  let eff_rh = if render_h > 0 { render_h } else { q_h }
  let fixed_size = render_w > 0 && render_h > 0
  let sim_w : Int32 = 64
  let sim_h : Int32 = 48
  let sim_n = sim_w * sim_h
  let surface_id = @engine_core.alloc_streaming_surface_id()
  let terrain = bake_scene_terrain(initial_scene, bake_w, bake_h)
  let init_visc : Float = match initial_scene {
    Water => 0.14
    Slime => 0.62
    Lava => 0.78
  }
  let init_foam : Float = match initial_scene {
    Water => 1.25
    Slime => 0.65
    Lava => 0.90
  }
  let state : FluidSimState = {
    surface_id,
    scene: @ui_reactive.use_signal(initial_scene),
    tool: @ui_reactive.use_signal(ToolKind::Orbit),
    paused: @ui_reactive.use_signal(false),
    debug_view: @ui_reactive.use_signal(initial_debug_view),
    hdr: @ui_reactive.use_signal(false),
    quality: @ui_reactive.use_signal(initial_quality),
    panel_open: @ui_reactive.use_signal(initial_panel_open),
    settings_tab: @ui_reactive.use_signal(SettingsTab::Fluid),
    popover: @ui_reactive.use_signal(initial_popover),
    time_scale: @ui_reactive.use_signal((1.0 : Float)),
    gravity: @ui_reactive.use_signal((9.81 : Float)),
    viscosity: @ui_reactive.use_signal(init_visc),
    tool_radius: @ui_reactive.use_signal((0.45 : Float)),
    tool_strength: @ui_reactive.use_signal((1.0 : Float)),
    emitter_on: @ui_reactive.use_signal(true),
    waves_on: @ui_reactive.use_signal(true),
    foam_amount: @ui_reactive.use_signal(init_foam),
    caustics_amount: @ui_reactive.use_signal((1.35 : Float)),
    refraction_amount: @ui_reactive.use_signal((1.0 : Float)),
    exposure: @ui_reactive.use_signal((1.08 : Float)),
    bloom_amount: @ui_reactive.use_signal((0.55 : Float)),
    sun_shadows: @ui_reactive.use_signal(true),
    fps: @ui_reactive.use_signal((92.0 : Float)),
    frame_ms: @ui_reactive.use_signal((10.2 : Float)),
    sim_ms: @ui_reactive.use_signal((2.15 : Float)),
    active_cells: @ui_reactive.use_signal(3072),
    obstacle_count: @ui_reactive.use_signal(0),
    stage_timings: @ui_reactive.use_signal([
      { name: "Shallow-water solver", ms: (1.42 : Float), },
      { name: "Foam & spray advection", ms: (0.73 : Float), },
      { name: "3D heightfield raymarch", ms: (4.85 : Float), },
      { name: "Refraction & caustics", ms: (1.92 : Float), },
      { name: "Foam lace & shadows", ms: (0.84 : Float), },
      { name: "ACES / HDR composite", ms: (0.44 : Float), },
    ]),
    frame_rev: @ui_reactive.use_signal(0),
    sim_w,
    sim_h,
    fluid_depth: FixedArray::make(sim_n, (0.0 : Float)),
    fluid_vel_x: FixedArray::make(sim_n, (0.0 : Float)),
    fluid_vel_z: FixedArray::make(sim_n, (0.0 : Float)),
    fluid_foam: FixedArray::make(sim_n, (0.0 : Float)),
    fluid_temp: FixedArray::make(sim_n, (0.0 : Float)),
    fluid_bed: FixedArray::make(sim_n, (0.0 : Float)),
    scratch_a: FixedArray::make(sim_n, (0.0 : Float)),
    scratch_b: FixedArray::make(sim_n, (0.0 : Float)),
    scratch_c: FixedArray::make(sim_n, (0.0 : Float)),
    obstacles: [],
    camera: CameraState::for_scene(initial_scene),
    terrain,
    bake_w,
    bake_h,
    render_w: eff_rw,
    render_h: eff_rh,
    fixed_render_size: fixed_size,
    pixel_buf: FixedArray::make(eff_rw * eff_rh * 4, b'\x00'),
    sim_time: (0.0 : Float),
    wave_phase: (0.0 : Float),
    pointer_down: false,
    pointer_button: b'\x00',
    pointer_x: (0.0 : Float),
    pointer_y: (0.0 : Float),
    last_drag_x: (0.0 : Float),
    last_drag_y: (0.0 : Float),
    viewport_w: (1280.0 : Float),
    viewport_h: (800.0 : Float),
    dirty_render: true,
    step_budget: 0,
  }
  state.seed_fluid_for_scene(initial_scene)
  // Run a brief warm-up of 14 simulation steps so natural surging foam and waves are immediately alive
  for _ in 0..<14 {
    state.step_simulation((0.024 : Float))
  }
  state.render_frame()
  state
}

///|
pub fn FluidSimState::set_scene(
  self : FluidSimState,
  next : SceneId,
  keep_camera~ : Bool = false,
) -> Unit {
  self.scene.set(next)
  self.obstacles.clear()
  self.obstacle_count.set(0)
  self.emitter_on.set(true)
  self.waves_on.set(true)
  match next {
    Water => {
      self.viscosity.set((0.14 : Float))
      self.foam_amount.set((1.25 : Float))
      self.caustics_amount.set((1.35 : Float))
    }
    Slime => {
      self.viscosity.set((0.62 : Float))
      self.foam_amount.set((0.65 : Float))
      self.caustics_amount.set((0.70 : Float))
    }
    Lava => {
      self.viscosity.set((0.78 : Float))
      self.foam_amount.set((0.90 : Float))
      self.caustics_amount.set((0.40 : Float))
    }
  }
  if !keep_camera {
    let cam = CameraState::for_scene(next)
    self.camera.yaw = cam.yaw
    self.camera.pitch = cam.pitch
    self.camera.dist = cam.dist
    self.camera.target_x = cam.target_x
    self.camera.target_y = cam.target_y
    self.camera.target_z = cam.target_z
  }
  self.terrain = bake_scene_terrain(next, self.bake_w, self.bake_h)
  self.seed_fluid_for_scene(next)
  for _ in 0..<14 {
    self.step_simulation((0.024 : Float))
  }
  self.dirty_render = true
  self.render_frame()
}

///|
pub fn FluidSimState::reset_scene(self : FluidSimState) -> Unit {
  self.set_scene(self.scene.peek(), keep_camera=false)
}

///|
pub fn FluidSimState::set_tool(self : FluidSimState, next : ToolKind) -> Unit {
  self.tool.set(next)
}

///|
pub fn FluidSimState::toggle_pause(self : FluidSimState) -> Unit {
  self.paused.update(fn(p) { !p })
}

///|
pub fn FluidSimState::step_once(self : FluidSimState) -> Unit {
  self.paused.set(true)
  self.step_simulation((0.022 : Float))
  self.dirty_render = true
  self.render_frame()
}

///|
pub fn FluidSimState::toggle_hdr(self : FluidSimState) -> Unit {
  self.hdr.update(fn(v) { !v })
  self.dirty_render = true
  self.render_frame()
}

///|
pub fn FluidSimState::set_debug_view(
  self : FluidSimState,
  view : DebugView,
) -> Unit {
  self.debug_view.set(view)
  self.dirty_render = true
  self.render_frame()
}

///|
pub fn FluidSimState::cycle_debug_view(
  self : FluidSimState,
  delta : Int32,
) -> Unit {
  let views = all_debug_views()
  let cur = self.debug_view.peek()
  let mut idx = 0
  for i in 0..<views.length() {
    if views[i] == cur {
      idx = i
      break
    }
  }
  let n = views.length()
  let next_idx = ((idx + delta) % n + n) % n
  self.set_debug_view(views[next_idx])
}

///|
pub fn FluidSimState::set_quality(
  self : FluidSimState,
  q : QualityLevel,
) -> Unit {
  self.quality.set(q)
  if !self.fixed_render_size {
    let (rw, rh) = q.dimensions()
    if rw != self.render_w || rh != self.render_h {
      self.render_w = rw
      self.render_h = rh
      self.pixel_buf = FixedArray::make(rw * rh * 4, b'\x00')
    }
  }
  self.dirty_render = true
  self.render_frame()
}

///|
pub fn FluidSimState::toggle_panel(self : FluidSimState) -> Unit {
  self.panel_open.update(fn(v) { !v })
}

///|
pub fn FluidSimState::toggle_popover(
  self : FluidSimState,
  target : PopoverKind,
) -> Unit {
  self.popover.update(fn(cur) {
    if cur == target {
      PopoverKind::None
    } else {
      target
    }
  })
}

///|
pub fn FluidSimState::close_popovers(self : FluidSimState) -> Unit {
  if self.popover.peek() != PopoverKind::None {
    self.popover.set(PopoverKind::None)
  }
}

///|
pub fn FluidSimState::clear_obstacles(self : FluidSimState) -> Unit {
  self.obstacles.clear()
  self.obstacle_count.set(0)
  self.dirty_render = true
  self.render_frame()
}

///|
pub fn FluidSimState::orbit_camera(
  self : FluidSimState,
  dx : Float,
  dy : Float,
) -> Unit {
  self.camera.yaw = self.camera.yaw - dx * (0.0065 : Float)
  self.camera.pitch = clamp_f(
    self.camera.pitch + dy * (0.0055 : Float),
    (0.32 : Float),
    (1.38 : Float),
  )
  self.dirty_render = true
  self.render_frame()
}

///|
pub fn FluidSimState::pan_camera(
  self : FluidSimState,
  dx : Float,
  dy : Float,
) -> Unit {
  let cy = Float::from_double(@math.cos(self.camera.yaw.to_double()))
  let sy = Float::from_double(@math.sin(self.camera.yaw.to_double()))
  let scale = self.camera.dist * (0.0014 : Float)
  self.camera.target_x = clamp_f(
    self.camera.target_x - (dx * cy + dy * sy) * scale,
    (-0.75 : Float),
    (0.75 : Float),
  )
  self.camera.target_z = clamp_f(
    self.camera.target_z - (-dx * sy + dy * cy) * scale,
    (-0.65 : Float),
    (0.65 : Float),
  )
  self.dirty_render = true
  self.render_frame()
}

///|
pub fn FluidSimState::zoom_camera(
  self : FluidSimState,
  delta_y : Float,
) -> Unit {
  let step = if delta_y > (0.0 : Float) {
    (1.09 : Float)
  } else if delta_y < (0.0 : Float) {
    (0.917 : Float)
  } else {
    (1.0 : Float)
  }
  self.camera.dist = clamp_f(
    self.camera.dist * step,
    (1.65 : Float),
    (5.20 : Float),
  )
  self.dirty_render = true
  self.render_frame()
}

///|
pub fn FluidSimState::adjust_tool_radius(
  self : FluidSimState,
  factor : Float,
) -> Unit {
  self.tool_radius.update(fn(r) {
    clamp_f(r * factor, (0.12 : Float), (1.40 : Float))
  })
}

///|
/// Advance one live animation frame (called from on_external_tasks or tests).
pub fn FluidSimState::tick(self : FluidSimState, dt_s : Float) -> Bool {
  let is_paused = self.paused.peek()
  let mut stepped = false
  if !is_paused {
    let scaled_dt = clamp_f(dt_s, (0.004 : Float), (0.045 : Float)) *
      self.time_scale.peek()
    if self.pointer_down && self.pointer_button == b'\x00' {
      let t = self.tool.peek()
      if t != ToolKind::Orbit && t != ToolKind::Obstacle {
        self.apply_tool_at_screen(self.pointer_x, self.pointer_y, scaled_dt)
      }
    }
    self.step_simulation(scaled_dt)
    stepped = true
  } else if self.step_budget > 0 {
    self.step_budget = self.step_budget - 1
    self.step_simulation((0.022 : Float))
    stepped = true
  }
  if stepped || self.dirty_render {
    self.dirty_render = false
    self.render_frame()
    if dt_s > (0.001 : Float) {
      let raw_fps = clamp_f(
        (1.0 : Float) / dt_s,
        (12.0 : Float),
        (240.0 : Float),
      )
      let smoothed = lerp_f(self.fps.peek(), raw_fps, (0.18 : Float))
      self.fps.set(smoothed)
      self.frame_ms.set((1000.0 : Float) / smoothed)
    }
    true
  } else {
    false
  }
}

///|
/// Handle global keyboard shortcuts (`1..6`, `Ctrl+1..3`, `Space`, `S`, `R`, `Tab`, `F`, `H`, `?`, `[`, `]`, `Esc`).
pub fn FluidSimState::handle_key(
  self : FluidSimState,
  key_code : UInt32,
  modifiers : Byte,
  is_down : Bool,
) -> Bool {
  if !is_down {
    return false
  }
  let ctrl = (modifiers.to_int() & @ui_protocol.KEY_MOD_CTRL.to_int()) != 0
  let shift = (modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()) != 0
  let alt = (modifiers.to_int() & @ui_protocol.KEY_MOD_ALT.to_int()) != 0
  if ctrl {
    if key_code == 49U {
      self.set_scene(SceneId::Water)
      return true
    } else if key_code == 50U {
      self.set_scene(SceneId::Slime)
      return true
    } else if key_code == 51U {
      self.set_scene(SceneId::Lava)
      return true
    }
    return false
  }
  if alt {
    return false
  }
  if key_code == 49U {
    self.set_tool(ToolKind::Orbit)
    return true
  } else if key_code == 50U {
    self.set_tool(ToolKind::Stir)
    return true
  } else if key_code == 51U {
    self.set_tool(ToolKind::Pull)
    return true
  } else if key_code == 52U {
    self.set_tool(ToolKind::Pour)
    return true
  } else if key_code == 53U {
    self.set_tool(ToolKind::Drain)
    return true
  } else if key_code == 54U {
    self.set_tool(ToolKind::Obstacle)
    return true
  } else if key_code == @ui_protocol.KEY_SPACE {
    self.toggle_pause()
    return true
  } else if key_code == 83U || key_code == 115U {
    self.step_once()
    return true
  } else if key_code == 82U || key_code == 114U {
    self.reset_scene()
    return true
  } else if key_code == @ui_protocol.KEY_TAB {
    self.toggle_panel()
    return true
  } else if key_code == 70U || key_code == 102U {
    self.cycle_debug_view(if shift { -1 } else { 1 })
    return true
  } else if key_code == 72U || key_code == 104U {
    self.toggle_hdr()
    return true
  } else if key_code == 91U || key_code == 0xDBU {
    self.adjust_tool_radius((0.869 : Float))
    return true
  } else if key_code == 93U || key_code == 0xDDU {
    self.adjust_tool_radius((1.15 : Float))
    return true
  } else if key_code == 63U || ((key_code == 47U || key_code == 0xBFU) && shift) {
    self.toggle_popover(PopoverKind::Shortcuts)
    return true
  } else if key_code == @ui_protocol.KEY_ESCAPE {
    self.close_popovers()
    return true
  }
  false
}
