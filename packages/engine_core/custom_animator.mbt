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
/// Register a render-thread procedural frame producer for a `NodeKind::Custom` node.
/// The callback runs strictly inside `NodeArena::step_animations(dt_ms)` with 0 reactive/JS overhead.
pub fn register_custom_animator(
  id : @ui_protocol.NodeId,
  step : (Double, Int32, Int32) -> CustomFrameOutput?,
) -> Unit {
  custom_animators[id.value] = step
  custom_animator_pending[id.value] = true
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
}

///|
/// Clear all registered custom animators (typically used between isolated headless tests).
pub fn clear_custom_animators() -> Unit {
  custom_animators.clear()
  custom_animator_pending.clear()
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
      let active = self.custom_animator_active.get(slot) == Some(true)
      if pending || active {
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
      let effective_dt = if pending && !active { 0.0 } else { dt_ms }
      match step_fn(effective_dt, pw, ph) {
        Some(out) => {
          stepped = stepped + 1
          self.image_data[slot] = {
            image_id: out.image_id,
            revision: out.revision,
            width: out.width,
            height: out.height,
            rgba: out.rgba,
          }
          self.custom_animator_active[slot] = out.still_active
          let anim_flag = if out.still_active {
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
fn max_i32_custom(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}
