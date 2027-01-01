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
pub const ANIM_PROP_EFFECT_P0 : Byte = b'\x15'

///|
pub const ANIM_PROP_EFFECT_P1 : Byte = b'\x16'

///|
pub const ANIM_PROP_EFFECT_P2 : Byte = b'\x17'

///|
pub const ANIM_PROP_EFFECT_TINT_R : Byte = b'\x18'

///|
pub const ANIM_PROP_EFFECT_TINT_G : Byte = b'\x19'

///|
pub const ANIM_PROP_EFFECT_TINT_B : Byte = b'\x1A'

///|
pub const ANIM_PROP_EFFECT_TINT_A : Byte = b'\x1B'

///|
pub const ANIM_PROP_SHADOW_BLUR : Byte = b'\x1C'

///|
pub const ANIM_PROP_SHADOW_SPREAD : Byte = b'\x1D'

///|
pub const ANIM_PROP_SHADOW_R : Byte = b'\x1E'

///|
pub const ANIM_PROP_SHADOW_G : Byte = b'\x1F'

///|
pub const ANIM_PROP_SHADOW_B : Byte = b'\x20'

///|
pub const ANIM_PROP_SHADOW_A : Byte = b'\x21'

///|
pub const ANIM_PROP_MAX_HEIGHT : Byte = b'\x22'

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
pub const ANIM_BIT_EFFECT : UInt32 = 1U << 12

///|
pub const ANIM_BIT_SHADOW : UInt32 = 1U << 13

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
const CURVE_TWEEN_CUBIC_BEZIER : Byte = b'\x06'

///|
fn anim_track_key(slot : Int32, prop : Byte) -> UInt64 {
  (slot.reinterpret_as_uint().to_uint64() << 8) | prop.to_int().to_uint64()
}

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
  bezier_x1 : Array[Float]
  bezier_y1 : Array[Float]
  bezier_x2 : Array[Float]
  bezier_y2 : Array[Float]
  delay_remaining : Array[Float]
  active_indices : Array[Int32]
  free_list : Array[Int32]
  priv active_lookup : Map[UInt64, Int32]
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
    bezier_x1: [],
    bezier_y1: [],
    bezier_x2: [],
    bezier_y2: [],
    delay_remaining: [],
    active_indices: [],
    free_list: [],
    active_lookup: Map([]),
  }
}

///|
/// Deep-clone the animation track arena for atomic HMR transaction snapshots.
pub fn AnimationTrackArena::clone_snapshot(
  self : AnimationTrackArena,
) -> AnimationTrackArena {
  let lookup_copy : Map[UInt64, Int32] = Map([])
  self.active_lookup.each(fn(k, v) { lookup_copy[k] = v })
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
    bezier_x1: self.bezier_x1.copy(),
    bezier_y1: self.bezier_y1.copy(),
    bezier_x2: self.bezier_x2.copy(),
    bezier_y2: self.bezier_y2.copy(),
    delay_remaining: self.delay_remaining.copy(),
    active_indices: self.active_indices.copy(),
    free_list: self.free_list.copy(),
    active_lookup: lookup_copy,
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
  self.bezier_x1.clear()
  for v in snap.bezier_x1 {
    self.bezier_x1.push(v)
  }
  self.bezier_y1.clear()
  for v in snap.bezier_y1 {
    self.bezier_y1.push(v)
  }
  self.bezier_x2.clear()
  for v in snap.bezier_x2 {
    self.bezier_x2.push(v)
  }
  self.bezier_y2.clear()
  for v in snap.bezier_y2 {
    self.bezier_y2.push(v)
  }
  self.delay_remaining.clear()
  for v in snap.delay_remaining {
    self.delay_remaining.push(v)
  }
  self.active_indices.clear()
  for v in snap.active_indices {
    self.active_indices.push(v)
  }
  self.free_list.clear()
  for v in snap.free_list {
    self.free_list.push(v)
  }
  self.active_lookup.clear()
  snap.active_lookup.each(fn(k, v) { self.active_lookup[k] = v })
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
    CubicBezier(_, _, _, _) => CURVE_TWEEN_CUBIC_BEZIER
  }
}

///|
/// Evaluate a standard CSS `cubic-bezier(x1, y1, x2, y2)` easing curve at normalized time `t` in `[0, 1]`.
pub fn eval_cubic_bezier(
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  t : Double,
) -> Double {
  if t != t || t <= 0.0 {
    return 0.0
  }
  if t >= 1.0 {
    return 1.0
  }
  let x1 = if x1 != x1 || x1 < 0.0 { 0.0 } else if x1 > 1.0 { 1.0 } else { x1 }
  let x2 = if x2 != x2 || x2 < 0.0 { 0.0 } else if x2 > 1.0 { 1.0 } else { x2 }
  let cx = 3.0 * x1
  let bx = 3.0 * (x2 - x1) - cx
  let ax = 1.0 - cx - bx
  let cy = 3.0 * y1
  let by = 3.0 * (y2 - y1) - cy
  let ay = 1.0 - cy - by
  let sample_x = fn(u : Double) -> Double { ((ax * u + bx) * u + cx) * u }
  let sample_dx = fn(u : Double) -> Double {
    (3.0 * ax * u + 2.0 * bx) * u + cx
  }
  let sample_y = fn(u : Double) -> Double { ((ay * u + by) * u + cy) * u }
  // Fast Newton-Raphson solve for B_x(u) = t
  let mut u = t
  for _ in 0..<8 {
    let err = sample_x(u) - t
    if abs_f64(err) < 1.0e-6 {
      return sample_y(u)
    }
    let dx = sample_dx(u)
    if abs_f64(dx) < 1.0e-6 {
      break
    }
    u = u - err / dx
    if u < 0.0 || u > 1.0 {
      break
    }
  }
  // Guaranteed-convergent bisection fallback on [0, 1]
  let mut lo = 0.0
  let mut hi = 1.0
  u = t
  for _ in 0..<18 {
    let x = sample_x(u)
    if abs_f64(x - t) < 1.0e-6 {
      break
    }
    if x < t {
      lo = u
    } else {
      hi = u
    }
    u = 0.5 * (lo + hi)
  }
  sample_y(u)
}

///|
fn eval_tween_curve(
  kind : Byte,
  t : Double,
  bx1 : Double,
  by1 : Double,
  bx2 : Double,
  by2 : Double,
) -> Double {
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
    CURVE_TWEEN_CUBIC_BEZIER => eval_cubic_bezier(bx1, by1, bx2, by2, u)
    _ => u
  }
}

///|
/// Closed-form damped harmonic oscillator analytic spring solver (O(1) at any `dt_ms`,
/// preserving exact position and instantaneous velocity continuity across large virtual-clock jumps).
fn analytic_spring_step(
  x0 : Double,
  v0 : Double,
  target : Double,
  stiffness : Double,
  damping : Double,
  mass : Double,
  dt_ms : Double,
) -> (Double, Double) {
  let m = if mass < 0.01 { 0.01 } else { mass }
  let k = if stiffness < 0.001 { 0.001 } else { stiffness }
  let c = if damping < 0.0 { 0.0 } else { damping }
  let t = if dt_ms <= 0.0 { 0.0 } else { dt_ms * 0.001 }
  if t == 0.0 {
    return (x0, v0)
  }
  let y0 = x0 - target
  let omega0 = (k / m).sqrt()
  let zeta = c / (2.0 * (k * m).sqrt())
  if zeta < 1.0 - 1.0e-6 {
    // Underdamped oscillatory solution
    let omega_d = omega0 * (1.0 - zeta * zeta).sqrt()
    let decay = @math.exp(-zeta * omega0 * t)
    let a = y0
    let b = (v0 + zeta * omega0 * y0) / omega_d
    let cos_v = @math.cos(omega_d * t)
    let sin_v = @math.sin(omega_d * t)
    let y = decay * (a * cos_v + b * sin_v)
    let v = decay *
      (
        (b * omega_d - a * zeta * omega0) * cos_v -
        (a * omega_d + b * zeta * omega0) * sin_v
      )
    (target + y, v)
  } else if zeta <= 1.0 + 1.0e-6 {
    // Critically damped solution
    let decay = @math.exp(-omega0 * t)
    let a = y0
    let b = v0 + omega0 * y0
    let y = decay * (a + b * t)
    let v = decay * (b - omega0 * (a + b * t))
    (target + y, v)
  } else {
    // Overdamped exponential solution
    let s = omega0 * (zeta * zeta - 1.0).sqrt()
    let r1 = -zeta * omega0 + s
    let r2 = -zeta * omega0 - s
    let c1 = (v0 - r2 * y0) / (r1 - r2)
    let c2 = y0 - c1
    let e1 = @math.exp(r1 * t)
    let e2 = @math.exp(r2 * t)
    let y = c1 * e1 + c2 * e2
    let v = c1 * r1 * e1 + c2 * r2 * e2
    (target + y, v)
  }
}

///|
fn AnimationTrackArena::deactivate_active_pos(
  self : AnimationTrackArena,
  active_pos : Int32,
) -> Unit {
  let last_pos = self.active_indices.length() - 1
  let freed_track = self.active_indices[active_pos]
  let freed_key = anim_track_key(
    self.node_slot[freed_track],
    self.prop_tag[freed_track],
  )
  self.active_lookup.remove(freed_key)
  if active_pos != last_pos {
    let moved_track = self.active_indices[last_pos]
    self.active_indices[active_pos] = moved_track
    let moved_key = anim_track_key(
      self.node_slot[moved_track],
      self.prop_tag[moved_track],
    )
    self.active_lookup[moved_key] = active_pos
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
  self.upsert_with_velocity(
    slot,
    gen,
    prop,
    current_val,
    target_val,
    cfg,
    initial_velocity=0.0,
    delay_ms=0.0,
  )
}

///|
/// Cancel and deactivate any running animation track for `(slot, gen, prop)`.
pub fn AnimationTrackArena::cancel_prop(
  self : AnimationTrackArena,
  slot : Int32,
  gen : UInt32,
  prop : Byte,
) -> Unit {
  let key = anim_track_key(slot, prop)
  if self.active_lookup.get(key) is Some(pos) {
    let tid = self.active_indices[pos]
    if self.node_gen[tid] == gen {
      self.deactivate_active_pos(pos)
    }
  }
}

///|
/// Create or smoothly retarget an animation track with optional explicit `initial_velocity`
/// (Gesture Velocity Handoff in units/sec) and optional stagger `delay_ms` (zero allocation on reuse).
pub fn AnimationTrackArena::upsert_with_velocity(
  self : AnimationTrackArena,
  slot : Int32,
  gen : UInt32,
  prop : Byte,
  current_val : Float,
  target_val : Float,
  cfg : @ui_protocol.Transition,
  initial_velocity~ : Float = 0.0,
  delay_ms~ : Float = 0.0,
) -> Bool {
  if cfg == @ui_protocol.Transition::Instant {
    return false
  }
  let eff_delay = if delay_ms > (0.0 : Float) {
    delay_ms
  } else {
    (0.0 : Float)
  }
  let key = anim_track_key(slot, prop)
  // O(1) lookup whether an active track already exists for (slot, prop) to retarget in place.
  if self.active_lookup.get(key) is Some(pos) {
    let tid = self.active_indices[pos]
    if self.node_gen[tid] == gen {
      match cfg {
        Spring(stiffness~, damping~, mass~) => {
          // Preserve current position AND instantaneous velocity (unless an explicit gesture velocity is injected).
          self.curve_kind[tid] = CURVE_SPRING
          self.target[tid] = target_val
          self.param_a[tid] = stiffness
          self.param_b[tid] = damping
          self.param_c[tid] = mass
          if abs_f32(initial_velocity) > (0.0001 : Float) {
            self.velocity[tid] = initial_velocity
          }
          self.delay_remaining[tid] = eff_delay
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
          match easing {
            CubicBezier(x1, y1, x2, y2) => {
              self.bezier_x1[tid] = x1
              self.bezier_y1[tid] = y1
              self.bezier_x2[tid] = x2
              self.bezier_y2[tid] = y2
            }
            _ => ()
          }
          self.delay_remaining[tid] = eff_delay
        }
        Instant => ()
      }
      return true
    } else {
      self.deactivate_active_pos(pos)
    }
  }
  if abs_f32(current_val - target_val) < (0.0001 : Float) &&
    abs_f32(initial_velocity) < (0.0001 : Float) {
    return false
  }
  let (curve, pa, pb, pc, init_v, bx1, by1, bx2, by2) = match cfg {
    Spring(stiffness~, damping~, mass~) =>
      (
        CURVE_SPRING,
        stiffness,
        damping,
        mass,
        initial_velocity,
        (0.0 : Float),
        (0.0 : Float),
        (1.0 : Float),
        (1.0 : Float),
      )
    Tween(duration_ms~, easing~) => {
      let (x1, y1, x2, y2) : (Float, Float, Float, Float) = match easing {
        CubicBezier(x1, y1, x2, y2) => (x1, y1, x2, y2)
        _ => (0.0, 0.0, 1.0, 1.0)
      }
      (
        easing_to_curve_byte(easing),
        (0.0 : Float),
        if duration_ms < (1.0 : Float) {
          (1.0 : Float)
        } else {
          duration_ms
        },
        current_val,
        (0.0 : Float),
        x1,
        y1,
        x2,
        y2,
      )
    }
    Instant => return false
  }
  let tid = match self.free_list.pop() {
    Some(reused) => {
      self.node_slot[reused] = slot
      self.node_gen[reused] = gen
      self.prop_tag[reused] = prop
      self.curve_kind[reused] = curve
      self.current[reused] = current_val
      self.velocity[reused] = init_v
      self.target[reused] = target_val
      self.param_a[reused] = pa
      self.param_b[reused] = pb
      self.param_c[reused] = pc
      self.bezier_x1[reused] = bx1
      self.bezier_y1[reused] = by1
      self.bezier_x2[reused] = bx2
      self.bezier_y2[reused] = by2
      self.delay_remaining[reused] = eff_delay
      reused
    }
    None => {
      let next = self.node_slot.length()
      self.node_slot.push(slot)
      self.node_gen.push(gen)
      self.prop_tag.push(prop)
      self.curve_kind.push(curve)
      self.current.push(current_val)
      self.velocity.push(init_v)
      self.target.push(target_val)
      self.param_a.push(pa)
      self.param_b.push(pb)
      self.param_c.push(pc)
      self.bezier_x1.push(bx1)
      self.bezier_y1.push(by1)
      self.bezier_x2.push(bx2)
      self.bezier_y2.push(by2)
      self.delay_remaining.push(eff_delay)
      next
    }
  }
  let active_pos = self.active_indices.length()
  self.active_indices.push(tid)
  self.active_lookup[key] = active_pos
  true
}

///|
/// Return the current instantaneous velocity of an active track for diagnostics/testing.
pub fn AnimationTrackArena::track_velocity(
  self : AnimationTrackArena,
  slot : Int32,
  prop : Byte,
) -> Float? {
  let key = anim_track_key(slot, prop)
  if self.active_lookup.get(key) is Some(pos) {
    let tid = self.active_indices[pos]
    return Some(self.velocity[tid])
  }
  None
}

///|
fn AnimationTrackArena::active_target_for(
  self : AnimationTrackArena,
  slot : Int32,
  gen : UInt32,
  prop : Byte,
) -> Float? {
  let key = anim_track_key(slot, prop)
  if self.active_lookup.get(key) is Some(pos) {
    let tid = self.active_indices[pos]
    if self.node_gen[tid] == gen {
      return Some(self.target[tid])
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
    ANIM_PROP_MAX_HEIGHT => {
      let clamped = if value < (0.0 : Float) { (0.0 : Float) } else { value }
      let ls = self.layout_style[slot]
      self.layout_style[slot] = {
        ..ls,
        max_height: Some(@ui_protocol.Size::Px(clamped)),
      }
      self.node_flags[slot] = self.node_flags[slot] & NODE_FLAG_TIGHT.lnot()
      self.mark_dirty(
        slot,
        DIRTY_LAYOUT | DIRTY_HIT_TEST | DIRTY_PAINT | anim_flag,
      )
    }
    ANIM_PROP_EFFECT_P0
    | ANIM_PROP_EFFECT_P1
    | ANIM_PROP_EFFECT_P2
    | ANIM_PROP_EFFECT_TINT_R
    | ANIM_PROP_EFFECT_TINT_G
    | ANIM_PROP_EFFECT_TINT_B
    | ANIM_PROP_EFFECT_TINT_A => {
      let vs = self.visual_style[slot]
      if vs.effect is Some(eff) {
        let clamped_pos = if value < (0.0 : Float) {
          (0.0 : Float)
        } else {
          value
        }
        let upd_color = fn(c : @ui_protocol.Color) -> @ui_protocol.Color {
          match prop {
            ANIM_PROP_EFFECT_TINT_R => { ..c, r: clamp_byte_f32(value), }
            ANIM_PROP_EFFECT_TINT_G => { ..c, g: clamp_byte_f32(value), }
            ANIM_PROP_EFFECT_TINT_B => { ..c, b: clamp_byte_f32(value), }
            ANIM_PROP_EFFECT_TINT_A => { ..c, a: clamp_byte_f32(value), }
            _ => c
          }
        }
        let next_eff : @ui_protocol.VisualEffect = match eff {
          BackdropBlur(radius~, saturation~, tint~) =>
            match prop {
              ANIM_PROP_EFFECT_P0 =>
                BackdropBlur(radius=clamped_pos, saturation~, tint~)
              ANIM_PROP_EFFECT_P1 =>
                BackdropBlur(radius~, saturation=clamped_pos, tint~)
              _ => BackdropBlur(radius~, saturation~, tint=upd_color(tint))
            }
          FrostGlass(strength~, blur~, rim_intensity~, tint~) =>
            match prop {
              ANIM_PROP_EFFECT_P0 =>
                FrostGlass(strength=clamped_pos, blur~, rim_intensity~, tint~)
              ANIM_PROP_EFFECT_P1 =>
                FrostGlass(strength~, blur=clamped_pos, rim_intensity~, tint~)
              ANIM_PROP_EFFECT_P2 =>
                FrostGlass(strength~, blur~, rim_intensity=clamped_pos, tint~)
              _ =>
                FrostGlass(
                  strength~,
                  blur~,
                  rim_intensity~,
                  tint=upd_color(tint),
                )
            }
          JellyGlass(blur~, bevel~, depth~, tint~) =>
            match prop {
              ANIM_PROP_EFFECT_P0 =>
                JellyGlass(blur=clamped_pos, bevel~, depth~, tint~)
              ANIM_PROP_EFFECT_P1 =>
                JellyGlass(blur~, bevel=clamped_pos, depth~, tint~)
              ANIM_PROP_EFFECT_P2 =>
                JellyGlass(blur~, bevel~, depth=clamped_pos, tint~)
              _ => JellyGlass(blur~, bevel~, depth~, tint=upd_color(tint))
            }
          OuterGlow(color~, radius~, strength~) =>
            match prop {
              ANIM_PROP_EFFECT_P0 =>
                OuterGlow(color~, radius=clamped_pos, strength~)
              ANIM_PROP_EFFECT_P1 =>
                OuterGlow(color~, radius~, strength=clamped_pos)
              _ => OuterGlow(color=upd_color(color), radius~, strength~)
            }
          CrtGlass(scanlines~, curvature~, vignette~) =>
            match prop {
              ANIM_PROP_EFFECT_P0 =>
                CrtGlass(scanlines=clamped_pos, curvature~, vignette~)
              ANIM_PROP_EFFECT_P1 =>
                CrtGlass(scanlines~, curvature=clamped_pos, vignette~)
              ANIM_PROP_EFFECT_P2 =>
                CrtGlass(scanlines~, curvature~, vignette=clamped_pos)
              _ => eff
            }
          None => eff
        }
        self.visual_style[slot] = { ..vs, effect: Some(next_eff), }
        self.mark_dirty(slot, DIRTY_PAINT | anim_flag)
      }
    }
    ANIM_PROP_SHADOW_BLUR
    | ANIM_PROP_SHADOW_SPREAD
    | ANIM_PROP_SHADOW_R
    | ANIM_PROP_SHADOW_G
    | ANIM_PROP_SHADOW_B
    | ANIM_PROP_SHADOW_A => {
      let vs = self.visual_style[slot]
      let base = match vs.shadow {
        Some(sh) => sh
        None =>
          @ui_protocol.BoxShadow::new(
            offset_x=0.0,
            offset_y=0.0,
            blur=0.0,
            spread=0.0,
            color=@ui_protocol.Color::rgba(0, 0, 0, 0.0),
          )
      }
      let clamped_pos = if value < (0.0 : Float) {
        (0.0 : Float)
      } else {
        value
      }
      let next_sh : @ui_protocol.BoxShadow = match prop {
        ANIM_PROP_SHADOW_BLUR => { ..base, blur: clamped_pos, }
        ANIM_PROP_SHADOW_SPREAD => { ..base, spread: clamped_pos, }
        ANIM_PROP_SHADOW_R =>
          { ..base, color: { ..base.color, r: clamp_byte_f32(value), }, }
        ANIM_PROP_SHADOW_G =>
          { ..base, color: { ..base.color, g: clamp_byte_f32(value), }, }
        ANIM_PROP_SHADOW_B =>
          { ..base, color: { ..base.color, b: clamp_byte_f32(value), }, }
        _ => { ..base, color: { ..base.color, a: clamp_byte_f32(value), }, }
      }
      self.visual_style[slot] = { ..vs, shadow: Some(next_sh), }
      self.mark_dirty(slot, DIRTY_PAINT | anim_flag)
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
    // Stagger / delayed start countdown (zero extra allocations).
    let rem_delay = tracks.delay_remaining[tid].to_double()
    let mut eff_dt = if dt_ms < 0.0 { 0.0 } else { dt_ms }
    if rem_delay > 0.0 {
      if eff_dt <= rem_delay {
        tracks.delay_remaining[tid] = Float::from_double(rem_delay - eff_dt)
        self.mark_dirty(slot, DIRTY_ANIMATION)
        i = i + 1
        continue
      } else {
        tracks.delay_remaining[tid] = 0.0
        eff_dt = eff_dt - rem_delay
      }
    }
    let target = tracks.target[tid].to_double()
    let mut settled = false
    let mut next_val = tracks.target[tid]
    if curve == CURVE_SPRING {
      let (nx, nv) = analytic_spring_step(
        tracks.current[tid].to_double(),
        tracks.velocity[tid].to_double(),
        target,
        tracks.param_a[tid].to_double(),
        tracks.param_b[tid].to_double(),
        tracks.param_c[tid].to_double(),
        eff_dt,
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
      let elapsed = tracks.param_a[tid].to_double() + eff_dt
      let duration = tracks.param_b[tid].to_double()
      let start = tracks.param_c[tid].to_double()
      if elapsed >= duration {
        tracks.current[tid] = tracks.target[tid]
        next_val = tracks.target[tid]
        settled = true
      } else {
        tracks.param_a[tid] = Float::from_double(elapsed)
        let eased = eval_tween_curve(
          curve,
          elapsed / duration,
          tracks.bezier_x1[tid].to_double(),
          tracks.bezier_y1[tid].to_double(),
          tracks.bezier_x2[tid].to_double(),
          tracks.bezier_y2[tid].to_double(),
        )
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
  stepped + self.step_custom_animators(dt_ms) + self.step_smooth_scroll(dt_ms)
}

///|
/// Return the number of currently active animation tracks on this arena.
pub fn NodeArena::active_animation_count(self : NodeArena) -> Int32 {
  let mut fading_scrollbars = 0
  self.scrollbar_alpha.each(fn(slot, _) {
    if slot != self.hovered_scrollbar_slot &&
      slot != self.dragging_scrollbar_slot {
      fading_scrollbars = fading_scrollbars + 1
    }
  })
  self.animations.active_count() +
  self.active_custom_animator_count() +
  self.smooth_scroll_targets.length() +
  fading_scrollbars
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
