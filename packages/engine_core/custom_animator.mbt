///|
/// Procedural RGBA8 frame produced by a render-thread custom animator
/// (used by optional `ui_svg`, `ui_lottie`, and `canvas` packages while keeping
/// zero binary overhead when those packages are not imported).
#derive(Eq, Debug)
pub(all) struct CustomFrameOutput {
  image_id : UInt32
  revision : UInt32
  width : Int32
  height : Int32
  rgba : Bytes
  still_active : Bool
}

///|
let custom_animators : Map[UInt32, (Double, Int32, Int32) -> CustomFrameOutput?] = Map([],
)

///|
let custom_animator_pending : Map[UInt32, Bool] = Map([])

///|
let custom_animator_ambient : Map[UInt32, Bool] = Map([])

///|
/// Register a render-thread procedural frame producer for a `NodeKind::Custom` node.
/// The callback runs strictly inside `NodeArena::step_animations(dt_ms)` with 0 reactive/JS overhead.
pub fn register_custom_animator(
  id : @ui_protocol.NodeId,
  step : (Double, Int32, Int32) -> CustomFrameOutput?,
) -> Unit {
  custom_animators[id.value] = step
  custom_animator_pending[id.value] = true
  custom_animator_ambient.remove(id.value)
}

///|
/// Register a continuous ambient render-thread procedural frame producer for a `NodeKind::Custom` node.
/// Renders its initial frame deterministically on the first `advance()`, then steps continuously
/// via `step_ambient_animations(dt_ms)` in interactive windows WITHOUT blocking `HeadlessApp::is_idle()` or `settle()`.
pub fn register_ambient_animator(
  id : @ui_protocol.NodeId,
  step : (Double, Int32, Int32) -> CustomFrameOutput?,
) -> Unit {
  custom_animators[id.value] = step
  custom_animator_pending[id.value] = true
  custom_animator_ambient[id.value] = true
}

///|
/// Mark a registered custom animator as needing at least one immediate re-render tick
/// (for example when a reactive theme color, playback toggle, or replay trigger changes).
pub fn wake_custom_animator(id : @ui_protocol.NodeId) -> Unit {
  if custom_animators.contains(id.value) {
    custom_animator_pending[id.value] = true
  }
}

///|
/// Unregister a previously registered custom animator.
pub fn unregister_custom_animator(id : @ui_protocol.NodeId) -> Unit {
  custom_animators.remove(id.value)
  custom_animator_pending.remove(id.value)
  custom_animator_ambient.remove(id.value)
}

///|
/// Clear all registered custom animators (typically used between isolated headless tests).
pub fn clear_custom_animators() -> Unit {
  custom_animators.clear()
  custom_animator_pending.clear()
  custom_animator_ambient.clear()
  gpu_effect_nodes.clear()
}

///|
/// Number of currently registered custom animators across all nodes.
pub fn custom_animator_count() -> Int32 {
  custom_animators.length()
}

///|
fn resolve_custom_target_dims(
  arena : NodeArena,
  slot : Int32,
) -> (Int32, Int32) {
  let rect = arena.layout_rect[slot]
  let mut w = (rect.width + (0.5 : Float)).to_int()
  let mut h = (rect.height + (0.5 : Float)).to_int()
  if w <= 0 {
    match arena.layout_style[slot].width {
      Some(@ui_protocol.Size::Px(px)) => w = (px + (0.5 : Float)).to_int()
      _ => ()
    }
  }
  if h <= 0 {
    match arena.layout_style[slot].height {
      Some(@ui_protocol.Size::Px(px)) => h = (px + (0.5 : Float)).to_int()
      _ => ()
    }
  }
  if (w <= 0 || h <= 0) && arena.image_data.get(slot) is Some(img) {
    if w <= 0 {
      w = img.width
    }
    if h <= 0 {
      h = img.height
    }
  }
  (if w < 1 { 24 } else { w }, if h < 1 { 24 } else { h })
}

///|
fn NodeArena::active_custom_animator_count(self : NodeArena) -> Int32 {
  if custom_animators.length() == 0 {
    return 0
  }
  let mut count = 0
  custom_animators.each(fn(raw_id, _) {
    if self.id_to_slot.get(raw_id) is Some(slot) && self.alive[slot] {
      let pending = custom_animator_pending.get(raw_id) == Some(true)
      let is_ambient = custom_animator_ambient.get(raw_id) == Some(true)
      let active = self.custom_animator_active.get(slot) == Some(true)
      if pending || (!is_ambient && active) {
        count = count + 1
      }
    }
  })
  count
}

///|
fn NodeArena::step_custom_animators(self : NodeArena, dt_ms : Double) -> Int32 {
  if custom_animators.length() == 0 {
    return 0
  }
  let mut stepped = 0
  let scale = native_glyph_scale.val
  custom_animators.each(fn(raw_id, step_fn) {
    if self.id_to_slot.get(raw_id) is Some(slot) && self.alive[slot] {
      let pending = custom_animator_pending.get(raw_id) == Some(true)
      let is_ambient = custom_animator_ambient.get(raw_id) == Some(true)
      let active = self.custom_animator_active.get(slot) == Some(true)
      if !pending && (is_ambient || !active) {
        return
      }
      custom_animator_pending[raw_id] = false
      let (lw, lh) = resolve_custom_target_dims(self, slot)
      let pw = max_i32_custom(
        1,
        (Float::from_int(lw) * scale + (0.5 : Float)).to_int(),
      )
      let ph = max_i32_custom(
        1,
        (Float::from_int(lh) * scale + (0.5 : Float)).to_int(),
      )
      let effective_dt = if pending && !active { 0.0 } else { dt_ms }
      match step_fn(effective_dt, pw, ph) {
        Some(out) => {
          stepped = stepped + 1
          if out.width > 0 && out.height > 0 {
            self.image_data[slot] = {
              image_id: out.image_id,
              revision: out.revision,
              width: out.width,
              height: out.height,
              rgba: out.rgba,
            }
          }
          self.custom_animator_active[slot] = out.still_active
          let anim_flag = if !is_ambient && out.still_active {
            DIRTY_ANIMATION
          } else {
            DIRTY_NONE
          }
          self.mark_dirty(slot, DIRTY_PAINT | anim_flag)
        }
        None => self.custom_animator_active[slot] = false
      }
    }
  })
  stepped
}

///|
fn NodeArena::has_active_ambient_custom_animators(self : NodeArena) -> Bool {
  if custom_animator_ambient.length() == 0 {
    return false
  }
  let mut found = false
  custom_animator_ambient.each(fn(raw_id, is_amb) {
    if !found && is_amb {
      if self.id_to_slot.get(raw_id) is Some(slot) &&
        self.alive[slot] &&
        !self.is_slot_effectively_hidden(slot) &&
        (
          custom_animator_pending.get(raw_id) == Some(true) ||
          self.custom_animator_active.get(slot) == Some(true)
        ) {
        found = true
      }
    }
  })
  found
}

///|
fn NodeArena::step_ambient_custom_animators(
  self : NodeArena,
  dt_ms : Double,
) -> Int32 {
  if custom_animator_ambient.length() == 0 {
    return 0
  }
  let mut stepped = 0
  let scale = native_glyph_scale.val
  custom_animator_ambient.each(fn(raw_id, is_amb) {
    if !is_amb {
      return
    }
    if custom_animators.get(raw_id) is Some(step_fn) &&
      self.id_to_slot.get(raw_id) is Some(slot) &&
      self.alive[slot] &&
      !self.is_slot_effectively_hidden(slot) {
      let pending = custom_animator_pending.get(raw_id) == Some(true)
      let active = self.custom_animator_active.get(slot) == Some(true)
      if !pending && !active {
        return
      }
      custom_animator_pending[raw_id] = false
      let (lw, lh) = resolve_custom_target_dims(self, slot)
      let pw = max_i32_custom(
        1,
        (Float::from_int(lw) * scale + (0.5 : Float)).to_int(),
      )
      let ph = max_i32_custom(
        1,
        (Float::from_int(lh) * scale + (0.5 : Float)).to_int(),
      )
      match step_fn(dt_ms, pw, ph) {
        Some(out) => {
          stepped = stepped + 1
          if out.width > 0 && out.height > 0 {
            self.image_data[slot] = {
              image_id: out.image_id,
              revision: out.revision,
              width: out.width,
              height: out.height,
              rgba: out.rgba,
            }
          }
          self.custom_animator_active[slot] = out.still_active
          self.mark_dirty(slot, DIRTY_PAINT)
        }
        None => self.custom_animator_active[slot] = false
      }
    }
  })
  stepped
}

///|
fn max_i32_custom(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
/// Diagnostic snapshot of a mounted custom shader effect node (surfaced to `kaguya_ctl effects`
/// and Dev MCP without coupling `engine_core` to optional `packages/ui_shader`).
#derive(Eq, Debug)
pub(all) struct ActiveEffectInfo {
  node_id : UInt32
  test_id : String
  name : String
  clock_mode : String
  active : Bool
  params : Array[Float]
}

///|
let effect_list_hook : Ref[(() -> Array[ActiveEffectInfo])?] = Ref(None)

///|
let effect_set_param_hook : Ref[((String, Int32, Float) -> Bool)?] = Ref(None)

///|
let effect_apply_params_hook : Ref[
  ((@ui_protocol.NodeId, UInt32, UInt16, Array[Float]) -> Unit)?,
] = Ref(None)

///|
let effect_quality_global : Ref[@ui_protocol.EffectQuality] = Ref(
  @ui_protocol.EffectQuality::Auto,
)

///|
/// Register optional shader-effect inspection & parameter routing hooks (installed lazily by `packages/ui_shader`).
pub fn register_effect_hooks(
  list_effects : () -> Array[ActiveEffectInfo],
  set_param : (String, Int32, Float) -> Bool,
  apply_params : (@ui_protocol.NodeId, UInt32, UInt16, Array[Float]) -> Unit,
) -> Unit {
  effect_list_hook.val = Some(list_effects)
  effect_set_param_hook.val = Some(set_param)
  effect_apply_params_hook.val = Some(apply_params)
}

///|
/// Clear registered shader-effect hooks (used between isolated tests).
pub fn clear_effect_hooks() -> Unit {
  effect_list_hook.val = None
  effect_set_param_hook.val = None
  effect_apply_params_hook.val = None
}

///|
/// Query active shader effect instances registered by optional `packages/ui_shader` (empty when unused).
pub fn list_active_effects() -> Array[ActiveEffectInfo] {
  match effect_list_hook.val {
    Some(f) => f()
    None => []
  }
}

///|
/// Override a single float32 uniform slot on an active shader effect by `test_id`, effect name, or node id string.
pub fn set_active_effect_param(
  target : String,
  slot : Int32,
  value : Float,
) -> Bool {
  match effect_set_param_hook.val {
    Some(f) => f(target, slot, value)
    None => false
  }
}

///|
/// Read the global resolved effect quality preference (synced by `HeadlessApp::set_effect_quality`).
pub fn global_effect_quality() -> @ui_protocol.EffectQuality {
  effect_quality_global.val
}

///|
/// Update the global effect quality preference observed by custom render-thread shader animators.
pub fn set_global_effect_quality(quality : @ui_protocol.EffectQuality) -> Unit {
  effect_quality_global.val = quality
}

///|
fn notify_effect_params_updated(
  id : @ui_protocol.NodeId,
  effect_id : UInt32,
  slot_offset : UInt16,
  values : Array[Float],
) -> Unit {
  if effect_apply_params_hook.val is Some(f) {
    f(id, effect_id, slot_offset, values)
  }
}

///|
/// Backend-agnostic compiled GPU fragment shader definition (populated lazily by `packages/ui_shader`
/// without introducing any dependency from `engine_core` or `platform_window` on `ui_shader`).
#derive(Eq, Debug)
pub(all) struct GpuCustomEffectDef {
  effect_id : UInt32
  name : String
  hlsl_ps : String
  hlsl_update_ps : String
  glsl_ps : String
  glsl_update_ps : String
  needs_backdrop : Bool
  needs_raw_backdrop : Bool
  needs_content : Bool
  needs_history : Bool
  bleed_px : Float
  texture_count : Int32
}

///|
/// External RGBA8 texture resource bound to custom shader slots `u_tex0..3`.
#derive(Eq, Debug)
pub(all) struct GpuCustomEffectTexture {
  tex_id : UInt32
  width : Int32
  height : Int32
  rgba : Bytes
  repeat : Bool
}

///|
/// Per-node live uniform and capability state for a GPU-accelerated `DrawCustomEffect` node.
#derive(Eq, Debug)
pub(all) struct GpuCustomEffectNodeState {
  node_id : UInt32
  effect_id : UInt32
  params : Array[Float]
  time_s : Float
  radius : Float
  bleed_px : Float
  pointer_x : Float
  pointer_y : Float
  press : Float
  release : Float
  needs_backdrop : Bool
  needs_raw_backdrop : Bool
  needs_history : Bool
  tex_ids : Array[UInt32]
  active : Bool
}

///|
let gpu_custom_effects_active : Ref[Bool] = Ref(false)

///|
let gpu_effect_defs : Map[UInt32, GpuCustomEffectDef] = Map([])

///|
let gpu_effect_textures : Map[UInt32, GpuCustomEffectTexture] = Map([])

///|
let gpu_effect_nodes : Map[UInt32, GpuCustomEffectNodeState] = Map([])

///|
/// Enable or disable native GPU custom fragment shader execution (defaults to `false` so
/// `HeadlessApp` tests and CPU fallback remain 100% deterministic).
pub fn set_gpu_custom_effects_active(active : Bool) -> Unit {
  gpu_custom_effects_active.val = active
}

///|
/// Return whether native GPU custom fragment shader execution is currently active.
pub fn is_gpu_custom_effects_active() -> Bool {
  gpu_custom_effects_active.val
}

///|
/// Register a compiled GPU custom effect definition keyed by `def.effect_id`.
pub fn register_gpu_effect_def(def : GpuCustomEffectDef) -> Unit {
  gpu_effect_defs[def.effect_id] = def
}

///|
/// Look up a registered GPU custom effect definition by `effect_id`.
pub fn get_gpu_effect_def(effect_id : UInt32) -> GpuCustomEffectDef? {
  gpu_effect_defs.get(effect_id)
}

///|
/// Return all currently registered GPU custom effect definitions.
pub fn all_gpu_effect_defs() -> Array[GpuCustomEffectDef] {
  let out : Array[GpuCustomEffectDef] = []
  gpu_effect_defs.each(fn(_, def) { out.push(def) })
  out
}

///|
/// Register a custom effect RGBA8 texture resource keyed by `tex.tex_id`.
pub fn register_gpu_effect_texture(tex : GpuCustomEffectTexture) -> Unit {
  gpu_effect_textures[tex.tex_id] = tex
}

///|
/// Look up a registered custom effect RGBA8 texture by `tex_id`.
pub fn get_gpu_effect_texture(tex_id : UInt32) -> GpuCustomEffectTexture? {
  gpu_effect_textures.get(tex_id)
}

///|
/// Return all currently registered custom effect RGBA8 textures.
pub fn all_gpu_effect_textures() -> Array[GpuCustomEffectTexture] {
  let out : Array[GpuCustomEffectTexture] = []
  gpu_effect_textures.each(fn(_, tex) { out.push(tex) })
  out
}

///|
/// Store or update live GPU custom effect state for `node_id`.
pub fn set_gpu_effect_node(
  node_id : @ui_protocol.NodeId,
  state : GpuCustomEffectNodeState,
) -> Unit {
  gpu_effect_nodes[node_id.value] = state
}

///|
/// Look up live GPU custom effect state for `node_id`.
pub fn get_gpu_effect_node(
  node_id : @ui_protocol.NodeId,
) -> GpuCustomEffectNodeState? {
  gpu_effect_nodes.get(node_id.value)
}

///|
/// Remove live GPU custom effect state when a node unmounts.
pub fn remove_gpu_effect_node(node_id : @ui_protocol.NodeId) -> Unit {
  gpu_effect_nodes.remove(node_id.value)
}
