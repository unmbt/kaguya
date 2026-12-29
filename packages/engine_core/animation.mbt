///|
/// Animatable property tag identifiers stored in `AnimationTrackArena`.
pub const ANIM_PROP_TX : Byte = b'\x00'

///|
pub const ANIM_PROP_TY : Byte = b'\x01'

///|
pub const ANIM_PROP_SX : Byte = b'\x02'

///|
pub const ANIM_PROP_SY : Byte = b'\x03'

///|
pub const ANIM_PROP_ROTATION : Byte = b'\x04'

///|
pub const ANIM_PROP_OPACITY : Byte = b'\x05'

///|
pub const ANIM_PROP_RADIUS : Byte = b'\x06'

///|
pub const ANIM_PROP_BG_R : Byte = b'\x07'

///|
pub const ANIM_PROP_BG_G : Byte = b'\x08'

///|
pub const ANIM_PROP_BG_B : Byte = b'\x09'

///|
pub const ANIM_PROP_BG_A : Byte = b'\x0A'

///|
pub const ANIM_PROP_BORDER_R : Byte = b'\x0B'

///|
pub const ANIM_PROP_BORDER_G : Byte = b'\x0C'

///|
pub const ANIM_PROP_BORDER_B : Byte = b'\x0D'

///|
pub const ANIM_PROP_BORDER_A : Byte = b'\x0E'

///|
pub const ANIM_PROP_TEXT_R : Byte = b'\x0F'

///|
pub const ANIM_PROP_TEXT_G : Byte = b'\x10'

///|
pub const ANIM_PROP_TEXT_B : Byte = b'\x11'

///|
pub const ANIM_PROP_TEXT_A : Byte = b'\x12'

///|
pub const ANIM_PROP_WIDTH : Byte = b'\x13'

///|
pub const ANIM_PROP_HEIGHT : Byte = b'\x14'

///|
/// Bitmask bits matching `SetTransition(id, prop_bits, transition)`.
pub const ANIM_BIT_TX : UInt32 = 1U << 0

///|
pub const ANIM_BIT_TY : UInt32 = 1U << 1

///|
pub const ANIM_BIT_SX : UInt32 = 1U << 2

///|
pub const ANIM_BIT_SY : UInt32 = 1U << 3

///|
pub const ANIM_BIT_ROTATION : UInt32 = 1U << 4

///|
pub const ANIM_BIT_OPACITY : UInt32 = 1U << 5

///|
pub const ANIM_BIT_RADIUS : UInt32 = 1U << 6

///|
pub const ANIM_BIT_BG_COLOR : UInt32 = 1U << 7

///|
pub const ANIM_BIT_BORDER_COLOR : UInt32 = 1U << 8

///|
pub const ANIM_BIT_TEXT_COLOR : UInt32 = 1U << 9

///|
pub const ANIM_BIT_WIDTH : UInt32 = 1U << 10

///|
pub const ANIM_BIT_HEIGHT : UInt32 = 1U << 11

///|
/// Default bitmask enabling transitions across all supported transform and visual properties.
pub const ANIM_BIT_ALL : UInt32 = 0xFFFFU

///|
const CURVE_SPRING : Byte = b'\x01'

///|
const CURVE_TWEEN_LINEAR : Byte = b'\x02'

///|
const CURVE_TWEEN_EASE_IN : Byte = b'\x03'

///|
const CURVE_TWEEN_EASE_OUT : Byte = b'\x04'

///|
const CURVE_TWEEN_EASE_IN_OUT : Byte = b'\x05'

///|
/// Structure-of-Arrays (SoA) retained animation track arena running completely inside `engine_core`.
/// Reuses settled/reaped track slots via `free_list` for steady-state zero allocation.
pub struct AnimationTrackArena {
  node_slot : Array[Int32]
  node_gen : Array[UInt32]
  prop_tag : Array[Byte]
  curve_kind : Array[Byte]
  current : Array[Float]
  velocity : Array[Float]
  target : Array[Float]
  param_a : Array[Float]
  param_b : Array[Float]
  param_c : Array[Float]
  active_indices : Array[Int32]
  free_list : Array[Int32]
}

///|
/// Construct an empty SoA animation track arena.
pub fn AnimationTrackArena::new() -> AnimationTrackArena {
  {
    node_slot: [],
    node_gen: [],
    prop_tag: [],
    curve_kind: [],
    current: [],
    velocity: [],
    target: [],
    param_a: [],
    param_b: [],
    param_c: [],
    active_indices: [],
    free_list: [],
  }
}

///|
/// Deep-clone the animation track arena for atomic HMR transaction snapshots.
pub fn AnimationTrackArena::clone_snapshot(
  self : AnimationTrackArena,
) -> AnimationTrackArena {
  {
    node_slot: self.node_slot.copy(),
    node_gen: self.node_gen.copy(),
    prop_tag: self.prop_tag.copy(),
    curve_kind: self.curve_kind.copy(),
    current: self.current.copy(),
    velocity: self.velocity.copy(),
    target: self.target.copy(),
    param_a: self.param_a.copy(),
    param_b: self.param_b.copy(),
    param_c: self.param_c.copy(),
    active_indices: self.active_indices.copy(),
    free_list: self.free_list.copy(),
  }
}

///|
/// Overwrite this track arena in place from a previously captured snapshot.
pub fn AnimationTrackArena::restore_from(
  self : AnimationTrackArena,
  snap : AnimationTrackArena,
) -> Unit {
  self.node_slot.clear()
  for v in snap.node_slot {
    self.node_slot.push(v)
  }
  self.node_gen.clear()
  for v in snap.node_gen {
    self.node_gen.push(v)
  }
  self.prop_tag.clear()
  for v in snap.prop_tag {
    self.prop_tag.push(v)
  }
  self.curve_kind.clear()
  for v in snap.curve_kind {
    self.curve_kind.push(v)
  }
  self.current.clear()
  for v in snap.current {
    self.current.push(v)
  }
  self.velocity.clear()
  for v in snap.velocity {
    self.velocity.push(v)
  }
  self.target.clear()
  for v in snap.target {
    self.target.push(v)
  }
  self.param_a.clear()
  for v in snap.param_a {
    self.param_a.push(v)
  }
  self.param_b.clear()
  for v in snap.param_b {
    self.param_b.push(v)
  }
  self.param_c.clear()
  for v in snap.param_c {
    self.param_c.push(v)
  }
  self.active_indices.clear()
  for v in snap.active_indices {
    self.active_indices.push(v)
  }
  self.free_list.clear()
  for v in snap.free_list {
    self.free_list.push(v)
  }
}

///|
/// Number of currently active (non-settled) animation tracks.
pub fn AnimationTrackArena::active_count(self : AnimationTrackArena) -> Int32 {
  self.active_indices.length()
}

///|
/// Total allocated track slots (including reusable `free_list` slots).
pub fn AnimationTrackArena::slot_capacity(self : AnimationTrackArena) -> Int32 {
  self.node_slot.length()
}

///|
fn abs_f64(v : Double) -> Double {
  if v < 0.0 {
    -v
  } else {
    v
  }
}

///|
fn clamp_byte_f32(v : Float) -> Byte {
  let rounded = (v + (0.5 : Float)).to_int()
  if rounded <= 0 {
    b'\x00'
  } else if rounded >= 255 {
    b'\xFF'
  } else {
    rounded.to_byte()
  }
}

///|
fn easing_to_curve_byte(easing : @ui_protocol.Easing) -> Byte {
  match easing {
    Linear => CURVE_TWEEN_LINEAR
    EaseIn => CURVE_TWEEN_EASE_IN
    EaseOut => CURVE_TWEEN_EASE_OUT
    EaseInOut => CURVE_TWEEN_EASE_IN_OUT
  }
}

///|
fn eval_tween_curve(kind : Byte, t : Double) -> Double {
  let u = if t <= 0.0 { 0.0 } else if t >= 1.0 { 1.0 } else { t }
  match kind {
    CURVE_TWEEN_LINEAR => u
    CURVE_TWEEN_EASE_IN => u * u * u
    CURVE_TWEEN_EASE_OUT => {
      let inv = 1.0 - u
      1.0 - inv * inv * inv
    }
    CURVE_TWEEN_EASE_IN_OUT =>
      if u < 0.5 {
        4.0 * u * u * u
      } else {
        let f = -2.0 * u + 2.0
        1.0 - f * f * f * 0.5
      }
    _ => u
  }
}

///|
/// 4th-order Runge-Kutta spring integrator with sub-stepping for unconditional stability.
fn rk4_spring_step(
  x0 : Double,
  v0 : Double,
  target : Double,
  stiffness : Double,
  damping : Double,
  mass : Double,
  dt_ms : Double,
) -> (Double, Double) {
  let m = if mass < 0.01 { 0.01 } else { mass }
  let total_s = if dt_ms <= 0.0 { 0.0 } else { dt_ms * 0.001 }
  if total_s == 0.0 {
    return (x0, v0)
  }
  let max_step = 0.004 // 250 Hz internal sub-step ceiling
  let mut steps = (total_s / max_step).to_int()
  if steps < 1 {
    steps = 1
  }
  let h = total_s / steps.to_double()
  let mut x = x0
  let mut v = v0
  for _ in 0..<steps {
    let a1 = (-stiffness * (x - target) - damping * v) / m
    let x2 = x + 0.5 * h * v
    let v2 = v + 0.5 * h * a1
    let a2 = (-stiffness * (x2 - target) - damping * v2) / m
    let x3 = x + 0.5 * h * v2
    let v3 = v + 0.5 * h * a2
    let a3 = (-stiffness * (x3 - target) - damping * v3) / m
    let x4 = x + h * v3
    let v4 = v + h * a3
    let a4 = (-stiffness * (x4 - target) - damping * v4) / m
    x = x + h / 6.0 * (v + 2.0 * v2 + 2.0 * v3 + v4)
    v = v + h / 6.0 * (a1 + 2.0 * a2 + 2.0 * a3 + a4)
  }
  (x, v)
}

///|
fn AnimationTrackArena::deactivate_active_pos(
  self : AnimationTrackArena,
  active_pos : Int32,
) -> Unit {
  let last_pos = self.active_indices.length() - 1
  let freed_track = self.active_indices[active_pos]
  if active_pos != last_pos {
    self.active_indices[active_pos] = self.active_indices[last_pos]
  }
  let _ = self.active_indices.pop()
  self.node_slot[freed_track] = -1
  self.free_list.push(freed_track)
}

///|
/// Reap all active animation tracks attached to `node_slot` (on `REMOVE_NODE` or `REPLACE_SUBTREE`).
pub fn AnimationTrackArena::reap_node(
  self : AnimationTrackArena,
  target_slot : Int32,
) -> Unit {
  let mut i = 0
  while i < self.active_indices.length() {
    let tid = self.active_indices[i]
    if self.node_slot[tid] == target_slot {
      self.deactivate_active_pos(i)
    } else {
      i = i + 1
    }
  }
}

///|
/// Create or smoothly retarget an animation track (preserving in-flight spring velocity).
pub fn AnimationTrackArena::upsert(
  self : AnimationTrackArena,
  slot : Int32,
  gen : UInt32,
  prop : Byte,
  current_val : Float,
  target_val : Float,
  cfg : @ui_protocol.Transition,
) -> Bool {
  if cfg == @ui_protocol.Transition::Instant {
    return false
  }
  // Check whether an active track already exists for (slot, prop) to retarget in place.
  for tid in self.active_indices {
    if self.node_slot[tid] == slot &&
      self.node_gen[tid] == gen &&
      self.prop_tag[tid] == prop {
      match cfg {
        Spring(stiffness~, damping~, mass~) => {
          // Preserve current position AND instantaneous velocity for seamless physical interruption!
          self.curve_kind[tid] = CURVE_SPRING
          self.target[tid] = target_val
          self.param_a[tid] = stiffness
          self.param_b[tid] = damping
          self.param_c[tid] = mass
        }
        Tween(duration_ms~, easing~) => {
          self.curve_kind[tid] = easing_to_curve_byte(easing)
          self.target[tid] = target_val
          self.velocity[tid] = 0.0
          self.param_a[tid] = 0.0
          self.param_b[tid] = if duration_ms < (1.0 : Float) {
            (1.0 : Float)
          } else {
            duration_ms
          }
          self.param_c[tid] = self.current[tid]
        }
        Instant => ()
      }
      return true
    }
  }
  if abs_f32(current_val - target_val) < (0.0001 : Float) {
    return false
  }
  let (curve, pa, pb, pc) = match cfg {
    Spring(stiffness~, damping~, mass~) =>
      (CURVE_SPRING, stiffness, damping, mass)
    Tween(duration_ms~, easing~) =>
      (
        easing_to_curve_byte(easing),
        (0.0 : Float),
        if duration_ms < (1.0 : Float) {
          (1.0 : Float)
        } else {
          duration_ms
        },
        current_val,
      )
    Instant => return false
  }
  let tid = match self.free_list.pop() {
    Some(reused) => {
      self.node_slot[reused] = slot
      self.node_gen[reused] = gen
      self.prop_tag[reused] = prop
      self.curve_kind[reused] = curve
      self.current[reused] = current_val
      self.velocity[reused] = 0.0
      self.target[reused] = target_val
      self.param_a[reused] = pa
      self.param_b[reused] = pb
      self.param_c[reused] = pc
      reused
    }
    None => {
      let next = self.node_slot.length()
      self.node_slot.push(slot)
      self.node_gen.push(gen)
      self.prop_tag.push(prop)
      self.curve_kind.push(curve)
      self.current.push(current_val)
      self.velocity.push(0.0)
      self.target.push(target_val)
      self.param_a.push(pa)
      self.param_b.push(pb)
      self.param_c.push(pc)
      next
    }
  }
  self.active_indices.push(tid)
  true
}

///|
/// Return the current instantaneous velocity of an active track for diagnostics/testing.
pub fn AnimationTrackArena::track_velocity(
  self : AnimationTrackArena,
  slot : Int32,
  prop : Byte,
) -> Float? {
  for tid in self.active_indices {
    if self.node_slot[tid] == slot && self.prop_tag[tid] == prop {
      return Some(self.velocity[tid])
    }
  }
  None
}

///|
fn NodeArena::apply_animated_value(
  self : NodeArena,
  slot : Int32,
  prop : Byte,
  value : Float,
  still_active : Bool,
) -> Unit {
  let anim_flag = if still_active { DIRTY_ANIMATION } else { DIRTY_NONE }
  match prop {
    ANIM_PROP_TX => {
      let tr = self.transform[slot]
      self.transform[slot] = { ..tr, tx: value, }
      self.mark_dirty(
        slot,
        DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT | anim_flag,
      )
    }
    ANIM_PROP_TY => {
      let tr = self.transform[slot]
      self.transform[slot] = { ..tr, ty: value, }
      self.mark_dirty(
        slot,
        DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT | anim_flag,
      )
    }
    ANIM_PROP_SX => {
      let tr = self.transform[slot]
      self.transform[slot] = { ..tr, sx: value, }
      self.mark_dirty(
        slot,
        DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT | anim_flag,
      )
    }
    ANIM_PROP_SY => {
      let tr = self.transform[slot]
      self.transform[slot] = { ..tr, sy: value, }
      self.mark_dirty(
        slot,
        DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT | anim_flag,
      )
    }
    ANIM_PROP_ROTATION => {
      let tr = self.transform[slot]
      self.transform[slot] = { ..tr, rotation: value, }
      self.mark_dirty(
        slot,
        DIRTY_TRANSFORM | DIRTY_HIT_TEST | DIRTY_PAINT | anim_flag,
      )
    }
    ANIM_PROP_OPACITY => {
      let clamped = if value < (0.0 : Float) {
        (0.0 : Float)
      } else if value > (1.0 : Float) {
        (1.0 : Float)
      } else {
        value
      }
      let vs = self.visual_style[slot]
      self.visual_style[slot] = { ..vs, opacity: Some(clamped), }
      self.mark_dirty(slot, DIRTY_PAINT | anim_flag)
    }
    ANIM_PROP_RADIUS => {
      let clamped = if value < (0.0 : Float) { (0.0 : Float) } else { value }
      let vs = self.visual_style[slot]
      self.visual_style[slot] = { ..vs, radius: Some(clamped), }
      self.mark_dirty(slot, DIRTY_PAINT | anim_flag)
    }
    ANIM_PROP_BG_R | ANIM_PROP_BG_G | ANIM_PROP_BG_B | ANIM_PROP_BG_A => {
      let vs = self.visual_style[slot]
      let base = match vs.bg_color {
        Some(c) => c
        None => { r: b'\x00', g: b'\x00', b: b'\x00', a: b'\xFF', }
      }
      let next_c : @ui_protocol.Color = match prop {
        ANIM_PROP_BG_R => { ..base, r: clamp_byte_f32(value), }
        ANIM_PROP_BG_G => { ..base, g: clamp_byte_f32(value), }
        ANIM_PROP_BG_B => { ..base, b: clamp_byte_f32(value), }
        _ => { ..base, a: clamp_byte_f32(value), }
      }
      self.visual_style[slot] = { ..vs, bg_color: Some(next_c), }
      self.mark_dirty(slot, DIRTY_PAINT | anim_flag)
    }
    ANIM_PROP_BORDER_R
    | ANIM_PROP_BORDER_G
    | ANIM_PROP_BORDER_B
    | ANIM_PROP_BORDER_A => {
      let vs = self.visual_style[slot]
      let base = match vs.border_color {
        Some(c) => c
        None => { r: b'\x00', g: b'\x00', b: b'\x00', a: b'\xFF', }
      }
      let next_c : @ui_protocol.Color = match prop {
        ANIM_PROP_BORDER_R => { ..base, r: clamp_byte_f32(value), }
        ANIM_PROP_BORDER_G => { ..base, g: clamp_byte_f32(value), }
        ANIM_PROP_BORDER_B => { ..base, b: clamp_byte_f32(value), }
        _ => { ..base, a: clamp_byte_f32(value), }
      }
      self.visual_style[slot] = { ..vs, border_color: Some(next_c), }
      self.mark_dirty(slot, DIRTY_PAINT | anim_flag)
    }
    ANIM_PROP_TEXT_R | ANIM_PROP_TEXT_G | ANIM_PROP_TEXT_B | ANIM_PROP_TEXT_A => {
      let ts = self.text_style[slot]
      let base = ts.color
      let next_c : @ui_protocol.Color = match prop {
        ANIM_PROP_TEXT_R => { ..base, r: clamp_byte_f32(value), }
        ANIM_PROP_TEXT_G => { ..base, g: clamp_byte_f32(value), }
        ANIM_PROP_TEXT_B => { ..base, b: clamp_byte_f32(value), }
        _ => { ..base, a: clamp_byte_f32(value), }
      }
      self.text_style[slot] = { ..ts, color: next_c, }
      // Text color interpolation is strictly paint-only (0 layout, 0 re-shaping).
      self.mark_dirty(slot, DIRTY_PAINT | anim_flag)
    }
    ANIM_PROP_WIDTH => {
      let clamped = if value < (0.0 : Float) { (0.0 : Float) } else { value }
      let ls = self.layout_style[slot]
      self.layout_style[slot] = {
        ..ls,
        width: Some(@ui_protocol.Size::Px(clamped)),
      }
      self.node_flags[slot] = self.node_flags[slot] & NODE_FLAG_TIGHT.lnot()
      self.mark_dirty(
        slot,
        DIRTY_LAYOUT | DIRTY_HIT_TEST | DIRTY_PAINT | anim_flag,
      )
    }
    ANIM_PROP_HEIGHT => {
      let clamped = if value < (0.0 : Float) { (0.0 : Float) } else { value }
      let ls = self.layout_style[slot]
      self.layout_style[slot] = {
        ..ls,
        height: Some(@ui_protocol.Size::Px(clamped)),
      }
      self.node_flags[slot] = self.node_flags[slot] & NODE_FLAG_TIGHT.lnot()
      self.mark_dirty(
        slot,
        DIRTY_LAYOUT | DIRTY_HIT_TEST | DIRTY_PAINT | anim_flag,
      )
    }
    _ => ()
  }
}

///|
fn rest_tolerance(prop : Byte) -> (Double, Double) {
  match prop {
    ANIM_PROP_OPACITY | ANIM_PROP_SX | ANIM_PROP_SY | ANIM_PROP_ROTATION =>
      (0.001, 0.005)
    _ => (0.01, 0.05)
  }
}

///|
/// Advance all active render-thread animation tracks by `dt_ms` without ever invoking JS/Signal callbacks.
/// Returns the number of tracks stepped during this frame (`0` when idle).
pub fn NodeArena::step_animations(self : NodeArena, dt_ms : Double) -> Int32 {
  let tracks = self.animations
  let mut stepped = 0
  let mut i = 0
  while i < tracks.active_indices.length() {
    let tid = tracks.active_indices[i]
    let slot = tracks.node_slot[tid]
    let gen = tracks.node_gen[tid]
    if slot < 0 ||
      slot >= self.alive.length() ||
      !self.alive[slot] ||
      self.generations[slot] != gen {
      tracks.deactivate_active_pos(i)
      continue
    }
    stepped = stepped + 1
    let prop = tracks.prop_tag[tid]
    let curve = tracks.curve_kind[tid]
    let target = tracks.target[tid].to_double()
    let mut settled = false
    let mut next_val = tracks.target[tid]
    if curve == CURVE_SPRING {
      let (nx, nv) = rk4_spring_step(
        tracks.current[tid].to_double(),
        tracks.velocity[tid].to_double(),
        target,
        tracks.param_a[tid].to_double(),
        tracks.param_b[tid].to_double(),
        tracks.param_c[tid].to_double(),
        dt_ms,
      )
      let (pos_eps, vel_eps) = rest_tolerance(prop)
      if abs_f64(nx - target) < pos_eps && abs_f64(nv) < vel_eps {
        tracks.current[tid] = tracks.target[tid]
        tracks.velocity[tid] = 0.0
        next_val = tracks.target[tid]
        settled = true
      } else {
        next_val = Float::from_double(nx)
        tracks.current[tid] = next_val
        tracks.velocity[tid] = Float::from_double(nv)
      }
    } else {
      let elapsed = tracks.param_a[tid].to_double() +
        (if dt_ms < 0.0 { 0.0 } else { dt_ms })
      let duration = tracks.param_b[tid].to_double()
      let start = tracks.param_c[tid].to_double()
      if elapsed >= duration {
        tracks.current[tid] = tracks.target[tid]
        next_val = tracks.target[tid]
        settled = true
      } else {
        tracks.param_a[tid] = Float::from_double(elapsed)
        let eased = eval_tween_curve(curve, elapsed / duration)
        next_val = Float::from_double(start + (target - start) * eased)
        tracks.current[tid] = next_val
      }
    }
    self.apply_animated_value(slot, prop, next_val, !settled)
    if settled {
      tracks.deactivate_active_pos(i)
    } else {
      i = i + 1
    }
  }
  stepped + self.step_custom_animators(dt_ms)
}

///|
/// Return the number of currently active animation tracks on this arena.
pub fn NodeArena::active_animation_count(self : NodeArena) -> Int32 {
  self.animations.active_count() + self.active_custom_animator_count()
}

///|
/// Return the total allocated SoA track capacity (verifies steady-state zero growth).
pub fn NodeArena::animation_track_capacity(self : NodeArena) -> Int32 {
  self.animations.slot_capacity()
}

///|
/// Read the current interpolated `Transform2D` of a node.
pub fn NodeArena::transform_of(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> @ui_protocol.Transform2D? {
  self.slot_of(id).map(fn(s) { self.transform[s] })
}

///|
/// Read the current interpolated `VisualStyle` of a node.
pub fn NodeArena::visual_style_of(
  self : NodeArena,
  id : @ui_protocol.NodeId,
) -> @ui_protocol.VisualStyle? {
  self.slot_of(id).map(fn(s) { self.visual_style[s] })
}

///|
/// Read the current spring velocity for a node's animated property, if active.
pub fn NodeArena::animation_velocity_of(
  self : NodeArena,
  id : @ui_protocol.NodeId,
  prop : Byte,
) -> Float? {
  match self.slot_of(id) {
    Some(slot) => self.animations.track_velocity(slot, prop)
    None => None
  }
}
