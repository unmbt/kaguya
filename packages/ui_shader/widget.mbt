///|
/// Uniform parameter writer passed to the reactive `params` closure of `shader_box`.
/// Buffers writes into the fixed 32-float uniform array (`128B`) for single-frame batch flush.
struct EffectParamsWriter {
  slots : Array[Float]
}

///|
/// Create a new 32-slot parameter writer initialized from `initial`.
pub fn EffectParamsWriter::new(
  initial~ : Array[Float] = [],
) -> EffectParamsWriter {
  let slots = Array::make(@ui_protocol.EFFECT_PARAM_SLOTS, (0.0 : Float))
  let n = if initial.length() > @ui_protocol.EFFECT_PARAM_SLOTS {
    @ui_protocol.EFFECT_PARAM_SLOTS
  } else {
    initial.length()
  }
  for i in 0..<n {
    slots[i] = initial[i]
  }
  { slots, }
}

///|
/// Write a single scalar float uniform at `slot` (`0..31`).
pub fn EffectParamsWriter::set_float(
  self : EffectParamsWriter,
  slot : Int32,
  value : Float,
) -> Unit {
  if slot >= 0 && slot < @ui_protocol.EFFECT_PARAM_SLOTS {
    self.slots[slot] = value
  }
}

///|
/// Write a `vec2` pair into `(slot, slot + 1)`.
pub fn EffectParamsWriter::set_vec2(
  self : EffectParamsWriter,
  slot : Int32,
  x : Float,
  y : Float,
) -> Unit {
  self.set_float(slot, x)
  self.set_float(slot + 1, y)
}

///|
/// Write a `vec3` triple into `(slot, slot + 1, slot + 2)`.
pub fn EffectParamsWriter::set_vec3(
  self : EffectParamsWriter,
  slot : Int32,
  x : Float,
  y : Float,
  z : Float,
) -> Unit {
  self.set_float(slot, x)
  self.set_float(slot + 1, y)
  self.set_float(slot + 2, z)
}

///|
/// Write a `vec4` tuple into `(slot..slot + 3)`.
pub fn EffectParamsWriter::set_vec4(
  self : EffectParamsWriter,
  slot : Int32,
  x : Float,
  y : Float,
  z : Float,
  w : Float,
) -> Unit {
  self.set_float(slot, x)
  self.set_float(slot + 1, y)
  self.set_float(slot + 2, z)
  self.set_float(slot + 3, w)
}

///|
/// Write normalized RGB (`0..1`) from a protocol `Color` into `(slot..slot + 2)`.
pub fn EffectParamsWriter::set_rgb(
  self : EffectParamsWriter,
  slot : Int32,
  color : @ui_protocol.Color,
) -> Unit {
  self.set_float(slot, Float::from_int(color.r.to_int()) / (255.0 : Float))
  self.set_float(slot + 1, Float::from_int(color.g.to_int()) / (255.0 : Float))
  self.set_float(slot + 2, Float::from_int(color.b.to_int()) / (255.0 : Float))
}

///|
/// Write a contiguous array of floats starting at `slot_offset` (e.g. 24-bin FFT spectrum).
pub fn EffectParamsWriter::set_floats(
  self : EffectParamsWriter,
  slot_offset : Int32,
  values : Array[Float],
) -> Unit {
  for i in 0..<values.length() {
    self.set_float(slot_offset + i, values[i])
  }
}

///|
priv struct ActiveShaderInstance {
  node_id : @ui_protocol.NodeId
  test_id : String
  def : EffectDef
  radius : Float
  tex_ids : Array[UInt32]
  params : Array[Float]
  mut time_s : Float
  mut last_active : Bool
}

///|
fn hash_effect_texture(tex : EffectTexture) -> UInt32 {
  let mut h : UInt32 = 2166136261U
  h = (h ^ tex.width.reinterpret_as_uint()) * 16777619U
  h = (h ^ tex.height.reinterpret_as_uint()) * 16777619U
  h = (h ^ (if tex.repeat { 1U } else { 0U })) * 16777619U
  let len = tex.rgba.length()
  h = (h ^ len.reinterpret_as_uint()) * 16777619U
  let stride = if len > 256 { len / 256 } else { 1 }
  let mut i = 0
  while i < len {
    h = (h ^ tex.rgba[i].to_uint()) * 16777619U
    i = i + stride
  }
  if h == 0U {
    1U
  } else {
    h
  }
}

///|
fn ensure_gpu_effect_def_registered(def : EffectDef) -> Unit {
  if @engine_core.get_gpu_effect_def(def.id) is Some(_) {
    return
  }
  let hlsl_ps = compile_effect(def, EffectTarget::Hlsl50)
  let hlsl_update_ps = if def.update_ir is Some(_) {
    compile_effect(def, EffectTarget::Hlsl50, update_pass=true)
  } else {
    ""
  }
  let glsl_ps = compile_effect(def, EffectTarget::Glsl330)
  let glsl_update_ps = if def.update_ir is Some(_) {
    compile_effect(def, EffectTarget::Glsl330, update_pass=true)
  } else {
    ""
  }
  @engine_core.register_gpu_effect_def({
    effect_id: def.id,
    name: def.name,
    hlsl_ps,
    hlsl_update_ps,
    glsl_ps,
    glsl_update_ps,
    needs_backdrop: def.caps.needs_backdrop,
    needs_raw_backdrop: def.caps.needs_raw_backdrop,
    needs_content: def.caps.needs_content,
    needs_history: def.caps.needs_history,
    bleed_px: def.caps.bleed_px,
    texture_count: def.caps.texture_count,
  })
}

///|
fn sync_gpu_effect_node(inst : ActiveShaderInstance) -> Unit {
  @engine_core.set_gpu_effect_node(inst.node_id, {
    node_id: inst.node_id.value,
    effect_id: inst.def.id,
    params: inst.params.copy(),
    time_s: inst.time_s,
    radius: inst.radius,
    bleed_px: inst.def.caps.bleed_px,
    pointer_x: 0.0,
    pointer_y: 0.0,
    press: 0.0,
    release: 0.0,
    needs_backdrop: inst.def.caps.needs_backdrop ||
    inst.def.caps.needs_raw_backdrop,
    needs_raw_backdrop: inst.def.caps.needs_raw_backdrop,
    needs_history: inst.def.caps.needs_history,
    tex_ids: inst.tex_ids,
    active: inst.last_active,
  })
}

///|
let active_shaders : Map[UInt32, ActiveShaderInstance] = Map([])

///|
let hooks_registered : Ref[Bool] = Ref(false)

///|
fn clock_mode_label(clock : EffectClock) -> String {
  match clock {
    Static => "static"
    Continuous(speed_slot~) =>
      if speed_slot >= 0 {
        "continuous(slot=\{speed_slot})"
      } else {
        "continuous"
      }
    Window(trigger_slot~, duration_s~) =>
      "window(slot=\{trigger_slot}, dur=\{duration_s}s)"
  }
}

///|
fn is_clock_active(
  clock : EffectClock,
  params : Array[Float],
  time_s : Float,
) -> Bool {
  match clock {
    Static => false
    Continuous(speed_slot~) =>
      if speed_slot < 0 {
        true
      } else if speed_slot < params.length() {
        params[speed_slot] > (0.0001 : Float)
      } else {
        false
      }
    Window(trigger_slot~, duration_s~) =>
      if trigger_slot >= 0 && trigger_slot < params.length() {
        let trig = params[trigger_slot]
        let elapsed = time_s - trig
        trig > (-9999.0 : Float) &&
        elapsed >= (-0.001 : Float) &&
        elapsed < duration_s
      } else {
        false
      }
  }
}

///|
fn sync_window_clock_trigger(inst : ActiveShaderInstance) -> Unit {
  if inst.def.clock is EffectClock::Window(trigger_slot~, ..) {
    if trigger_slot >= 0 && trigger_slot < inst.params.length() {
      let trig = inst.params[trigger_slot]
      if trig > (-9999.0 : Float) && trig > inst.time_s {
        inst.time_s = trig
      }
    }
  }
}

///|
fn ensure_effect_hooks_registered() -> Unit {
  if hooks_registered.val {
    return
  }
  hooks_registered.val = true
  @engine_core.register_effect_hooks(
    fn() {
      let out : Array[@engine_core.ActiveEffectInfo] = []
      active_shaders.each(fn(_, inst) {
        out.push({
          node_id: inst.node_id.value,
          test_id: inst.test_id,
          name: inst.def.name,
          clock_mode: clock_mode_label(inst.def.clock),
          active: inst.last_active,
          params: inst.params.copy(),
        })
      })
      out
    },
    fn(target, slot, value) {
      if slot < 0 || slot >= @ui_protocol.EFFECT_PARAM_SLOTS {
        return false
      }
      let mut matched = false
      active_shaders.each(fn(_, inst) {
        if inst.test_id == target ||
          inst.def.name == target ||
          inst.node_id.value.to_string() == target {
          inst.params[slot] = value
          sync_window_clock_trigger(inst)
          sync_gpu_effect_node(inst)
          @engine_core.wake_custom_animator(inst.node_id)
          matched = true
        }
      })
      matched
    },
    fn(id, _effect_id, slot_offset, values) {
      if active_shaders.get(id.value) is Some(inst) {
        let base = slot_offset.to_int()
        for i in 0..<values.length() {
          let dst = base + i
          if dst >= 0 && dst < @ui_protocol.EFFECT_PARAM_SLOTS {
            inst.params[dst] = values[i]
          }
        }
        sync_window_clock_trigger(inst)
        sync_gpu_effect_node(inst)
        @engine_core.wake_custom_animator(id)
      }
    },
  )
}

///|
/// Return the number of currently mounted `shader_box` instances.
pub fn active_shader_count() -> Int32 {
  active_shaders.length()
}

///|
/// Declarative programmable 2D shader node (`@ui_shader.shader_box`) stepped strictly on the
/// 120Hz render thread with **0 JS/reactive callbacks per frame**, honoring `EffectClock`
/// on-demand sleep gating, ping-pong `HistoryBuffer`, and 3-tier `EffectQuality`.
pub fn shader_box(
  effect~ : EffectDef,
  style? : @ui_dsl.Style,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Px(120.0),
  height~ : @ui_protocol.Size = @ui_protocol.Size::Px(120.0),
  radius~ : Float = 0.0,
  render_scale~ : Float = 0.5,
  params? : (EffectParamsWriter) -> Unit,
  textures~ : Array[EffectTexture] = [],
  quality? : @ui_protocol.EffectQuality,
  label? : String,
  test_id? : String,
  children~ : Array[@ui_dsl.Node] = [],
) -> @ui_dsl.Node {
  ensure_effect_hooks_registered()
  let id = @ui_protocol.alloc_node_id()
  @ui_protocol.emit_create_node(id, @ui_protocol.NodeKind::Custom)
  let base_layout = match style {
    Some(s) => s.static_layout()
    None => @ui_protocol.LayoutStyle::empty()
  }
  let eff_w = match base_layout.width {
    Some(w) => w
    None => width
  }
  let eff_h = match base_layout.height {
    Some(h) => h
    None => height
  }
  @ui_protocol.emit_set_layout(id, {
    ..base_layout,
    width: Some(eff_w),
    height: Some(eff_h),
  })
  let base_visual = match style {
    Some(s) => s.static_visual()
    None => @ui_protocol.VisualStyle::empty()
  }
  let eff_radius = match base_visual.radius {
    Some(r) => r
    None => radius
  }
  let resolved_visual : @ui_protocol.VisualStyle = {
    ..base_visual,
    radius: if eff_radius > (0.0 : Float) {
      Some(eff_radius)
    } else {
      base_visual.radius
    },
  }
  if eff_radius > (0.0 : Float) ||
    base_visual.border_width is Some(_) ||
    base_visual.border_color is Some(_) ||
    base_visual.border_gradient is Some(_) ||
    base_visual.opacity is Some(_) ||
    base_visual.shadow is Some(_) ||
    base_visual.animate_layout is Some(_) ||
    base_visual.shared_id is Some(_) {
    @ui_protocol.emit_set_visual(id, resolved_visual)
  }
  let node = @ui_dsl.node_from_id(id)
  if style is Some(s) {
    @ui_dsl.apply_style_dynamics(node, s, resolved_visual)
  }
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

  ensure_gpu_effect_def_registered(effect)
  let tex_ids : Array[UInt32] = []
  let tex_n = if textures.length() > 4 { 4 } else { textures.length() }
  for i in 0..<tex_n {
    let tex = textures[i]
    let tid = hash_effect_texture(tex)
    if @engine_core.get_gpu_effect_texture(tid) is None {
      @engine_core.register_gpu_effect_texture({
        tex_id: tid,
        width: tex.width,
        height: tex.height,
        rgba: tex.rgba,
        repeat: tex.repeat,
      })
    }
    tex_ids.push(tid)
  }

  let param_buf = Array::make(@ui_protocol.EFFECT_PARAM_SLOTS, (0.0 : Float))
  // Initialize window trigger slot to -10000 so un-triggered Window effects start asleep!
  if effect.clock is EffectClock::Window(trigger_slot~, ..) {
    if trigger_slot >= 0 && trigger_slot < @ui_protocol.EFFECT_PARAM_SLOTS {
      param_buf[trigger_slot] = (-10000.0 : Float)
    }
  }
  let inst : ActiveShaderInstance = {
    node_id: id,
    test_id: test_id.unwrap_or(""),
    def: effect,
    radius: eff_radius,
    tex_ids,
    params: param_buf,
    time_s: 0.0,
    last_active: false,
  }
  active_shaders[id.value] = inst

  let dyn_image_id : UInt32 = 0x90000000U | (id.value & 0x7FFFFFFFU)
  let rev_counter : Ref[UInt32] = Ref(1U)
  let clamped_scale = if render_scale < (0.15 : Float) {
    (0.15 : Float)
  } else if render_scale > (1.0 : Float) {
    (1.0 : Float)
  } else {
    render_scale
  }
  let hist_ref : Ref[HistoryBuffer?] = Ref(
    if effect.caps.needs_history {
      Some(HistoryBuffer::new(32, 4))
    } else {
      None
    },
  )

  let resolve_dims = fn(
    pw : Int32,
    ph : Int32,
    q : @ui_protocol.EffectQuality,
  ) -> (Int32, Int32) {
    let (q_scale, max_dim) : (Float, Int32) = match q {
      Auto | Full => (clamped_scale, 96)
      Reduced => (clamped_scale * (0.65 : Float), 64)
      Minimal => (clamped_scale * (0.40 : Float), 32)
    }
    let rw_raw = (Float::from_int(pw) * q_scale + (0.5 : Float)).to_int()
    let rh_raw = (Float::from_int(ph) * q_scale + (0.5 : Float)).to_int()
    let rw = if rw_raw < 8 {
      8
    } else if rw_raw > max_dim {
      max_dim
    } else {
      rw_raw
    }
    let rh = if rh_raw < 8 {
      8
    } else if rh_raw > max_dim {
      max_dim
    } else {
      rh_raw
    }
    (rw, rh)
  }

  // Reactive uniform binding: runs ONLY when referenced Signals change, emitting a single
  // `SetEffectParams` protocol command per frame flush (0 JS callbacks during animation playback!).
  if params is Some(params_fn) {
    let _ = @ui_reactive.use_effect(fn() {
      let writer = EffectParamsWriter::new(initial=inst.params)
      params_fn(writer)
      let mut changed = false
      for i in 0..<@ui_protocol.EFFECT_PARAM_SLOTS {
        if inst.params[i] != writer.slots[i] {
          inst.params[i] = writer.slots[i]
          changed = true
        }
      }
      if changed {
        sync_window_clock_trigger(inst)
        sync_gpu_effect_node(inst)
        @ui_protocol.emit_set_effect_params(
          id,
          effect.id,
          0,
          inst.params.copy(),
        )
        @engine_core.wake_custom_animator(id)
      }
    })
  }

  inst.last_active = is_clock_active(effect.clock, inst.params, inst.time_s)
  sync_gpu_effect_node(inst)

  if !@engine_core.is_gpu_custom_effects_active() {
    let eff_q0 = quality.unwrap_or(@engine_core.global_effect_quality())
    let init_w = match eff_w {
      @ui_protocol.Size::Px(px) => (px + (0.5 : Float)).to_int()
      _ => 120
    }
    let init_h = match eff_h {
      @ui_protocol.Size::Px(px) => (px + (0.5 : Float)).to_int()
      _ => 120
    }
    let (rw0, rh0) = resolve_dims(init_w, init_h, eff_q0)
    let init_rgba = render_effect_rgba(
      effect,
      rw0,
      rh0,
      params=inst.params,
      time=inst.time_s,
      radius=eff_radius * clamped_scale,
      quality=eff_q0,
      history?=hist_ref.val,
      textures~,
    )
    @ui_protocol.emit_set_image(id, dyn_image_id, rw0, rh0, init_rgba)
  }

  @engine_core.register_custom_animator(id, fn(dt_ms, pw, ph) {
    let active_before = is_clock_active(effect.clock, inst.params, inst.time_s)
    if dt_ms > 0.0 && active_before {
      inst.time_s = inst.time_s + Float::from_double(dt_ms * 0.001)
    }
    let still_active = is_clock_active(effect.clock, inst.params, inst.time_s)
    inst.last_active = still_active
    sync_gpu_effect_node(inst)
    let rev = rev_counter.val
    rev_counter.val = rev + 1U
    if @engine_core.is_gpu_custom_effects_active() {
      return Some({
        image_id: dyn_image_id,
        revision: rev,
        width: 0,
        height: 0,
        rgba: Bytes::make(0, b'\x00'),
        still_active,
      })
    }
    let eff_q = quality.unwrap_or(@engine_core.global_effect_quality())
    let (rw, rh) = resolve_dims(pw, ph, eff_q)
    let rgba = render_effect_rgba(
      effect,
      rw,
      rh,
      params=inst.params,
      time=inst.time_s,
      radius=eff_radius * clamped_scale,
      quality=eff_q,
      history?=hist_ref.val,
      textures~,
    )
    Some({
      image_id: dyn_image_id,
      revision: rev,
      width: rw,
      height: rh,
      rgba,
      still_active,
    })
  })

  @ui_reactive.on_cleanup(fn() {
    @engine_core.unregister_custom_animator(id)
    @engine_core.remove_gpu_effect_node(id)
    active_shaders.remove(id.value)
  })
  for child in children {
    @ui_protocol.emit_insert_child(id, child.id())
  }
  node
}
