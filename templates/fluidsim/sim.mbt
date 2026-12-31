///|
pub const WORLD_HALF_X : Float = 2.75

///|
pub const WORLD_HALF_Z : Float = 2.10

///|
pub fn world_to_sim_u(wx : Float) -> Float {
  (wx + WORLD_HALF_X) / (WORLD_HALF_X * (2.0 : Float))
}

///|
pub fn world_to_sim_v(wz : Float) -> Float {
  (wz + WORLD_HALF_Z) / (WORLD_HALF_Z * (2.0 : Float))
}

///|
pub fn sim_cell_world_x(gx : Int32, sim_w : Int32) -> Float {
  let u = (Float::from_int(gx) + (0.5 : Float)) / Float::from_int(sim_w)
  (u * (2.0 : Float) - (1.0 : Float)) * WORLD_HALF_X
}

///|
pub fn sim_cell_world_z(gz : Int32, sim_h : Int32) -> Float {
  let v = (Float::from_int(gz) + (0.5 : Float)) / Float::from_int(sim_h)
  (v * (2.0 : Float) - (1.0 : Float)) * WORLD_HALF_Z
}

///|
pub fn scene_water_level(scene : SceneId) -> Float {
  match scene {
    Water => (0.11 : Float)
    Slime => (0.13 : Float)
    Lava => (0.10 : Float)
  }
}

///|
/// Initialize the 64x48 shallow-water heightfield, velocity, foam, and temperature for a scene.
pub fn FluidSimState::seed_fluid_for_scene(
  self : FluidSimState,
  scene : SceneId,
) -> Unit {
  let w = self.sim_w
  let h = self.sim_h
  let sea = scene_water_level(scene)
  self.sim_time = (0.0 : Float)
  self.wave_phase = (0.0 : Float)
  let mut active = 0
  for gz in 0..<h {
    let wz = sim_cell_world_z(gz, h)
    for gx in 0..<w {
      let wx = sim_cell_world_x(gx, w)
      let idx = gz * w + gx
      let bed = sample_terrain_height(self.terrain, wx, wz)
      self.fluid_bed[idx] = bed
      let base_depth = sea - bed
      if base_depth > (0.004 : Float) {
        let swell = Float::from_double(
            @math.sin((wx * (2.8 : Float) - wz * (2.1 : Float)).to_double()),
          ) *
          (0.024 : Float)
        let d = clamp_f(base_depth + swell, (0.0 : Float), (1.45 : Float))
        self.fluid_depth[idx] = d
        match scene {
          Water => {
            self.fluid_vel_x[idx] = (0.34 : Float) *
              smoothstep_f((0.02 : Float), (0.35 : Float), d)
            self.fluid_vel_z[idx] = (-0.18 : Float) *
              smoothstep_f((0.02 : Float), (0.35 : Float), d)
            // Seed dramatic swirling whitewater crashing around the wet boulder (-0.02, 0.24) and curved shoreline
            let bdx = wx + (0.02 : Float)
            let bdz = wz - (0.24 : Float)
            let bdist = (bdx * bdx + bdz * bdz).sqrt()
            let boulder_foam = smoothstep_f(
                (0.82 : Float),
                (0.18 : Float),
                bdist,
              ) *
              (1.05 : Float)
            // Secondary surf plume curling toward upper-left of boulder
            let pdx = wx + (0.42 : Float)
            let pdz = wz - (0.08 : Float)
            let pdist = (pdx * pdx * (0.7 : Float) + pdz * pdz * (1.5 : Float)).sqrt()
            let plume_foam = smoothstep_f((0.68 : Float), (0.12 : Float), pdist) *
              (0.85 : Float)
            let shore_foam = smoothstep_f((0.36 : Float), (0.02 : Float), d) *
              smoothstep_f((-0.55 : Float), (0.05 : Float), wz) *
              (0.95 : Float)
            self.fluid_foam[idx] = clamp_f(
              boulder_foam + plume_foam + shore_foam,
              (0.0 : Float),
              (1.0 : Float),
            )
            self.fluid_temp[idx] = (0.2 : Float)
          }
          Slime => {
            self.fluid_vel_x[idx] = (0.10 : Float)
            self.fluid_vel_z[idx] = (-0.06 : Float)
            let rim = smoothstep_f((0.30 : Float), (0.02 : Float), d) *
              (0.75 : Float)
            self.fluid_foam[idx] = rim
            self.fluid_temp[idx] = (0.5 : Float)
          }
          Lava => {
            self.fluid_vel_x[idx] = (0.14 : Float)
            self.fluid_vel_z[idx] = (0.12 : Float)
            self.fluid_foam[idx] = (0.0 : Float)
            let heat = smoothstep_f((0.02 : Float), (0.42 : Float), d) *
              (0.82 : Float) +
              (0.18 : Float)
            self.fluid_temp[idx] = clamp_f(heat, (0.15 : Float), (1.0 : Float))
          }
        }
        active = active + 1
      } else {
        self.fluid_depth[idx] = (0.0 : Float)
        self.fluid_vel_x[idx] = (0.0 : Float)
        self.fluid_vel_z[idx] = (0.0 : Float)
        self.fluid_foam[idx] = (0.0 : Float)
        self.fluid_temp[idx] = (0.0 : Float)
      }
    }
  }
  self.active_cells.set(active)
}

///|
/// Bilinear sample of a 64x48 simulation field at world coordinates `(wx, wz)`.
pub fn sample_sim_field(
  field : FixedArray[Float],
  sim_w : Int32,
  sim_h : Int32,
  wx : Float,
  wz : Float,
) -> Float {
  let u = clamp_f(world_to_sim_u(wx), (0.0 : Float), (0.999 : Float))
  let v = clamp_f(world_to_sim_v(wz), (0.0 : Float), (0.999 : Float))
  let fx = u * Float::from_int(sim_w - 1)
  let fz = v * Float::from_int(sim_h - 1)
  let x0 = fx.to_int()
  let z0 = fz.to_int()
  let x1 = if x0 + 1 < sim_w { x0 + 1 } else { sim_w - 1 }
  let z1 = if z0 + 1 < sim_h { z0 + 1 } else { sim_h - 1 }
  let tx = fx - Float::from_int(x0)
  let tz = fz - Float::from_int(z0)
  let r0 = z0 * sim_w
  let r1 = z1 * sim_w
  let v00 = field[r0 + x0]
  let v10 = field[r0 + x1]
  let v01 = field[r1 + x0]
  let v11 = field[r1 + x1]
  let a = v00 + (v10 - v00) * tx
  let b = v01 + (v11 - v01) * tx
  a + (b - a) * tz
}

///|
/// Sample clean physical fluid surface elevation `eta(wx, wz)` (never climbs dry cliffs!).
pub fn FluidSimState::sample_water_surface_y(
  self : FluidSimState,
  wx : Float,
  wz : Float,
  sea : Float,
) -> Float {
  let u = clamp_f(world_to_sim_u(wx), (0.0 : Float), (0.999 : Float))
  let v = clamp_f(world_to_sim_v(wz), (0.0 : Float), (0.999 : Float))
  let fx = u * Float::from_int(self.sim_w - 1)
  let fz = v * Float::from_int(self.sim_h - 1)
  let x0 = fx.to_int()
  let z0 = fz.to_int()
  let x1 = if x0 + 1 < self.sim_w { x0 + 1 } else { self.sim_w - 1 }
  let z1 = if z0 + 1 < self.sim_h { z0 + 1 } else { self.sim_h - 1 }
  let tx = fx - Float::from_int(x0)
  let tz = fz - Float::from_int(z0)
  let r0 = z0 * self.sim_w
  let r1 = z1 * self.sim_w

  let cell_eta = fn(idx : Int32) -> Float {
    let d = self.fluid_depth[idx]
    if d > (0.015 : Float) {
      let raw = self.fluid_bed[idx] + d
      let w = smoothstep_f((0.015 : Float), (0.14 : Float), d)
      lerp_f(sea, clamp_f(raw, sea - (0.07 : Float), sea + (0.07 : Float)), w)
    } else {
      sea - (0.005 : Float)
    }
  }
  let e00 = cell_eta(r0 + x0)
  let e10 = cell_eta(r0 + x1)
  let e01 = cell_eta(r1 + x0)
  let e11 = cell_eta(r1 + x1)
  let a = e00 + (e10 - e00) * tx
  let b = e01 + (e11 - e01) * tx
  a + (b - a) * tz
}

///|
/// Advance the 2.5D shallow-water heightfield, velocity, foam, and temperature simulation by `dt`.
pub fn FluidSimState::step_simulation(
  self : FluidSimState,
  dt_in : Float,
) -> Unit {
  let w = self.sim_w
  let h = self.sim_h
  let n = w * h
  let scene = self.scene.peek()
  let dt = clamp_f(dt_in, (0.004 : Float), (0.035 : Float))
  self.sim_time = self.sim_time + dt
  self.wave_phase = self.wave_phase + dt * (2.65 : Float)

  let g = self.gravity.peek() * (0.12 : Float)
  let visc = clamp_f(self.viscosity.peek(), (0.0 : Float), (2.0 : Float))
  let damping = clamp_f(
    (1.0 : Float) - dt * ((0.52 : Float) + visc * (2.1 : Float)),
    (0.76 : Float),
    (0.992 : Float),
  )
  let substeps = 2
  let sub_dt = dt / Float::from_int(substeps)
  let inv_dx : Float = Float::from_int(w) / (WORLD_HALF_X * (2.0 : Float))
  let inv_dz : Float = Float::from_int(h) / (WORLD_HALF_Z * (2.0 : Float))
  let sea = scene_water_level(scene)
  let waves_on = self.waves_on.peek()
  let emitter_on = self.emitter_on.peek()

  for _ in 0..<substeps {
    // 1. Wave paddle & emitter injection
    if waves_on {
      let ph = self.wave_phase
      let surge = Float::from_double(@math.sin(ph.to_double())) *
        (0.042 : Float) +
        Float::from_double(
          @math.sin((ph * (1.73 : Float) + (0.8 : Float)).to_double()),
        ) *
        (0.020 : Float)
      for gz in 16..<(h - 2) {
        let idx = gz * w + 2
        let bed = self.fluid_bed[idx]
        if sea - bed > (0.04 : Float) {
          let target_d = clamp_f(
            sea - bed + surge,
            (0.02 : Float),
            (1.45 : Float),
          )
          self.fluid_depth[idx] = lerp_f(
            self.fluid_depth[idx],
            target_d,
            (0.28 : Float),
          )
          self.fluid_vel_x[idx] = lerp_f(
            self.fluid_vel_x[idx],
            (0.42 : Float) + surge * (4.5 : Float),
            (0.22 : Float),
          )
          self.fluid_vel_z[idx] = lerp_f(
            self.fluid_vel_z[idx],
            (-0.18 : Float),
            (0.18 : Float),
          )
        }
      }
    }

    if emitter_on {
      let (ex, ez, rate) : (Int32, Int32, Float) = match scene {
        Water => (14, 29, (0.14 : Float))
        Slime => (18, 16, (0.18 : Float))
        Lava => (16, 12, (0.20 : Float))
      }
      for dz in -2..<=2 {
        for dx in -2..<=2 {
          let gx = ex + dx
          let gz = ez + dz
          if gx >= 1 && gx < w - 1 && gz >= 1 && gz < h - 1 {
            let r2 = Float::from_int(dx * dx + dz * dz)
            if r2 <= (5.0 : Float) {
              let k = ((1.0 : Float) - r2 * (0.18 : Float)) * rate * sub_dt
              let idx = gz * w + gx
              self.fluid_depth[idx] = clamp_f(
                self.fluid_depth[idx] + k,
                (0.0 : Float),
                (1.45 : Float),
              )
              if scene == SceneId::Lava {
                self.fluid_temp[idx] = clamp_f(
                  self.fluid_temp[idx] + k * (4.0 : Float),
                  (0.0 : Float),
                  (1.0 : Float),
                )
                self.fluid_vel_x[idx] = self.fluid_vel_x[idx] +
                  k * (1.2 : Float)
                self.fluid_vel_z[idx] = self.fluid_vel_z[idx] +
                  k * (1.6 : Float)
              } else if scene == SceneId::Water {
                self.fluid_vel_x[idx] = self.fluid_vel_x[idx] +
                  k * (2.6 : Float)
                self.fluid_vel_z[idx] = self.fluid_vel_z[idx] -
                  k * (1.1 : Float)
              }
            }
          }
        }
      }
    }

    // 2. Pressure gradient -> velocity update
    for gz in 1..<(h - 1) {
      let row = gz * w
      for gx in 1..<(w - 1) {
        let idx = row + gx
        let d = self.fluid_depth[idx]
        if d <= (0.002 : Float) {
          self.fluid_vel_x[idx] = (0.0 : Float)
          self.fluid_vel_z[idx] = (0.0 : Float)
          continue
        }
        let h_l = self.fluid_bed[idx - 1] + self.fluid_depth[idx - 1]
        let h_r = self.fluid_bed[idx + 1] + self.fluid_depth[idx + 1]
        let h_u = self.fluid_bed[idx - w] + self.fluid_depth[idx - w]
        let h_d = self.fluid_bed[idx + w] + self.fluid_depth[idx + w]
        let dhdx = (h_r - h_l) * (0.5 : Float) * inv_dx
        let dhdz = (h_d - h_u) * (0.5 : Float) * inv_dz
        let mut vx = (self.fluid_vel_x[idx] - g * dhdx * sub_dt) * damping
        let mut vz = (self.fluid_vel_z[idx] - g * dhdz * sub_dt) * damping
        vx = clamp_f(vx, (-1.8 : Float), (1.8 : Float))
        vz = clamp_f(vz, (-1.8 : Float), (1.8 : Float))
        self.scratch_a[idx] = vx
        self.scratch_b[idx] = vz
      }
    }

    // 3. Deflect velocity around user-dropped spherical obstacles
    if self.obstacles.length() > 0 {
      for obs in self.obstacles {
        let orad = obs.radius + (0.08 : Float)
        let orad2 = orad * orad
        for gz in 1..<(h - 1) {
          let wz = sim_cell_world_z(gz, h)
          let dz = wz - obs.z
          if dz * dz > orad2 {
            continue
          }
          let row = gz * w
          for gx in 1..<(w - 1) {
            let wx = sim_cell_world_x(gx, w)
            let dx = wx - obs.x
            let r2 = dx * dx + dz * dz
            if r2 < orad2 && r2 > (0.0001 : Float) {
              let idx = row + gx
              let dist = r2.sqrt()
              let nx = dx / dist
              let nz = dz / dist
              let vn = self.scratch_a[idx] * nx + self.scratch_b[idx] * nz
              if vn < (0.0 : Float) {
                self.scratch_a[idx] = self.scratch_a[idx] -
                  vn * nx * (1.45 : Float)
                self.scratch_b[idx] = self.scratch_b[idx] -
                  vn * nz * (1.45 : Float)
                self.fluid_foam[idx] = clamp_f(
                  self.fluid_foam[idx] + -vn * (0.45 : Float),
                  (0.0 : Float),
                  (1.0 : Float),
                )
              }
            }
          }
        }
      }
    }

    for i in 0..<n {
      self.fluid_vel_x[i] = self.scratch_a[i]
      self.fluid_vel_z[i] = self.scratch_b[i]
    }

    // 4. Continuity equation (height update) + gentle viscosity diffusion
    let diff = clamp_f(
      (0.035 : Float) + visc * (0.09 : Float),
      (0.02 : Float),
      (0.20 : Float),
    )
    for gz in 1..<(h - 1) {
      let row = gz * w
      for gx in 1..<(w - 1) {
        let idx = row + gx
        let d = self.fluid_depth[idx]
        let fl = self.fluid_depth[idx - 1] * self.fluid_vel_x[idx - 1]
        let fr = self.fluid_depth[idx + 1] * self.fluid_vel_x[idx + 1]
        let fu = self.fluid_depth[idx - w] * self.fluid_vel_z[idx - w]
        let fd = self.fluid_depth[idx + w] * self.fluid_vel_z[idx + w]
        let div = (fr - fl) * (0.5 : Float) * inv_dx +
          (fd - fu) * (0.5 : Float) * inv_dz
        let avg_d = (
            self.fluid_depth[idx - 1] +
            self.fluid_depth[idx + 1] +
            self.fluid_depth[idx - w] +
            self.fluid_depth[idx + w]
          ) *
          (0.25 : Float)
        let mut nd = d - div * sub_dt + (avg_d - d) * diff
        let eq = sea - self.fluid_bed[idx]
        if eq > (0.015 : Float) {
          nd = lerp_f(nd, eq, sub_dt * (0.18 : Float))
        }
        self.scratch_c[idx] = clamp_f(nd, (0.0 : Float), (1.45 : Float))
      }
    }
    for i in 0..<n {
      self.fluid_depth[i] = self.scratch_c[i]
    }
  }

  // 5. Advect & generate dynamic whitewater foam / lava crust temperature
  let foam_decay = clamp_f(
    (1.0 : Float) - dt * (0.36 : Float),
    (0.86 : Float),
    (0.995 : Float),
  )
  let mut active_cnt = 0
  for gz in 1..<(h - 1) {
    let wz = sim_cell_world_z(gz, h)
    let row = gz * w
    for gx in 1..<(w - 1) {
      let idx = row + gx
      let d = self.fluid_depth[idx]
      if d <= (0.008 : Float) {
        self.scratch_a[idx] = self.fluid_foam[idx] * (0.88 : Float)
        self.scratch_b[idx] = self.fluid_temp[idx] * (0.94 : Float)
        continue
      }
      active_cnt = active_cnt + 1
      let wx = sim_cell_world_x(gx, w)
      let vx = self.fluid_vel_x[idx]
      let vz = self.fluid_vel_z[idx]
      let speed = (vx * vx + vz * vz).sqrt()
      let prev_wx = wx - vx * dt * (1.2 : Float)
      let prev_wz = wz - vz * dt * (1.2 : Float)
      let adv_foam = sample_sim_field(self.fluid_foam, w, h, prev_wx, prev_wz)
      let adv_temp = sample_sim_field(self.fluid_temp, w, h, prev_wx, prev_wz)

      match scene {
        Water => {
          let bdx = wx + (0.02 : Float)
          let bdz = wz - (0.24 : Float)
          let bdist = (bdx * bdx + bdz * bdz).sqrt()
          let boulder_wake = smoothstep_f((0.80 : Float), (0.16 : Float), bdist) *
            ((0.44 : Float) + speed * (0.95 : Float))
          let pdx = wx + (0.42 : Float)
          let pdz = wz - (0.08 : Float)
          let pdist = (pdx * pdx * (0.7 : Float) + pdz * pdz * (1.5 : Float)).sqrt()
          let plume_wake = smoothstep_f((0.68 : Float), (0.12 : Float), pdist) *
            (0.32 : Float)
          let shallow_break = smoothstep_f((0.36 : Float), (0.02 : Float), d) *
            smoothstep_f((-0.55 : Float), (0.05 : Float), wz) *
            ((0.38 : Float) + speed * (1.15 : Float))
          let shear_foam = smoothstep_f((0.20 : Float), (0.76 : Float), speed) *
            (0.45 : Float)
          let gen = (boulder_wake + plume_wake + shallow_break + shear_foam) *
            dt *
            (1.65 : Float)
          self.scratch_a[idx] = clamp_f(
            adv_foam * foam_decay + gen,
            (0.0 : Float),
            (1.0 : Float),
          )
          self.scratch_b[idx] = (0.2 : Float)
        }
        Slime => {
          let bubbles = (
              smoothstep_f((0.24 : Float), (0.02 : Float), d) * (0.30 : Float) +
              speed * (0.6 : Float)
            ) *
            dt *
            (1.2 : Float)
          self.scratch_a[idx] = clamp_f(
            adv_foam * (0.97 : Float) + bubbles,
            (0.0 : Float),
            (1.0 : Float),
          )
          self.scratch_b[idx] = (0.5 : Float)
        }
        Lava => {
          let core_heat = smoothstep_f((0.04 : Float), (0.42 : Float), d) *
            (0.85 : Float) +
            speed * (0.45 : Float)
          let next_temp = lerp_f(adv_temp, core_heat, dt * (0.65 : Float))
          self.scratch_b[idx] = clamp_f(
            next_temp,
            (0.12 : Float),
            (1.0 : Float),
          )
          self.scratch_a[idx] = clamp_f(
            smoothstep_f((0.45 : Float), (0.95 : Float), next_temp),
            (0.0 : Float),
            (1.0 : Float),
          )
        }
      }
    }
  }
  for i in 0..<n {
    self.fluid_foam[i] = self.scratch_a[i]
    self.fluid_temp[i] = self.scratch_b[i]
  }
  self.active_cells.set(active_cnt)

  let res_scale = Float::from_int(self.render_w * self.render_h) /
    (125440.0 : Float)
  let sim_t = (1.65 : Float) +
    Float::from_int(self.obstacles.length()) * (0.12 : Float)
  self.sim_ms.set(sim_t)
  self.stage_timings.set([
    { name: "Shallow-water solver", ms: sim_t * (0.64 : Float), },
    { name: "Foam & spray advection", ms: sim_t * (0.36 : Float), },
    { name: "3D heightfield raymarch", ms: (4.40 : Float) * res_scale, },
    { name: "Refraction & caustics", ms: (1.85 : Float) * res_scale, },
    { name: "Foam lace & shadows", ms: (0.95 : Float) * res_scale, },
    { name: "ACES / HDR composite", ms: (0.45 : Float) * res_scale, },
  ])
}

///|
/// Apply the active interactive fluid tool (`Stir`, `Pull`, `Pour`, `Drain`, `Obstacle`) at world `(wx, wz)`.
pub fn FluidSimState::apply_tool_at_world(
  self : FluidSimState,
  wx : Float,
  wz : Float,
  dt : Float,
) -> Unit {
  let tool = self.tool.peek()
  let radius = self.tool_radius.peek()
  let strength = self.tool_strength.peek()
  match tool {
    Orbit => ()
    Obstacle => {
      if self.obstacles.length() >= 16 {
        let _ = self.obstacles.remove(0)
      }
      let bed = sample_terrain_height(self.terrain, wx, wz)
      let obs_r = clamp_f(
        radius * (0.42 : Float),
        (0.12 : Float),
        (0.32 : Float),
      )
      let obs_y = bed + obs_r * (0.55 : Float)
      self.obstacles.push({ x: wx, y: obs_y, z: wz, radius: obs_r, })
      self.obstacle_count.set(self.obstacles.length())
      let w = self.sim_w
      let h = self.sim_h
      let splash_r = obs_r * (2.6 : Float)
      for gz in 1..<(h - 1) {
        let cz = sim_cell_world_z(gz, h)
        let dz = cz - wz
        if dz * dz > splash_r * splash_r {
          continue
        }
        let row = gz * w
        for gx in 1..<(w - 1) {
          let cx = sim_cell_world_x(gx, w)
          let dx = cx - wx
          let d2 = dx * dx + dz * dz
          if d2 < splash_r * splash_r && d2 > (0.0001 : Float) {
            let idx = row + gx
            let dist = d2.sqrt()
            let falloff = (1.0 : Float) - dist / splash_r
            self.fluid_vel_x[idx] = self.fluid_vel_x[idx] +
              dx / dist * falloff * (1.2 : Float)
            self.fluid_vel_z[idx] = self.fluid_vel_z[idx] +
              dz / dist * falloff * (1.2 : Float)
            self.fluid_foam[idx] = clamp_f(
              self.fluid_foam[idx] + falloff * (0.85 : Float),
              (0.0 : Float),
              (1.0 : Float),
            )
          }
        }
      }
      self.dirty_render = true
      self.render_frame()
    }
    Stir | Pull | Pour | Drain => {
      let w = self.sim_w
      let h = self.sim_h
      let r2_max = radius * radius
      let eff_dt = clamp_f(dt, (0.012 : Float), (0.04 : Float))
      for gz in 1..<(h - 1) {
        let cz = sim_cell_world_z(gz, h)
        let dz = cz - wz
        if dz * dz > r2_max {
          continue
        }
        let row = gz * w
        for gx in 1..<(w - 1) {
          let cx = sim_cell_world_x(gx, w)
          let dx = cx - wx
          let d2 = dx * dx + dz * dz
          if d2 >= r2_max {
            continue
          }
          let idx = row + gx
          let dist = d2.sqrt()
          let falloff = (1.0 : Float) - dist / radius
          let wgt = falloff * falloff * strength
          match tool {
            Stir => {
              let inv_d = (1.0 : Float) / (dist + (0.06 : Float))
              self.fluid_vel_x[idx] = self.fluid_vel_x[idx] -
                dz * inv_d * wgt * eff_dt * (16.0 : Float)
              self.fluid_vel_z[idx] = self.fluid_vel_z[idx] +
                dx * inv_d * wgt * eff_dt * (16.0 : Float)
              self.fluid_foam[idx] = clamp_f(
                self.fluid_foam[idx] + wgt * eff_dt * (5.2 : Float),
                (0.0 : Float),
                (1.0 : Float),
              )
              self.fluid_temp[idx] = clamp_f(
                self.fluid_temp[idx] + wgt * eff_dt * (2.0 : Float),
                (0.0 : Float),
                (1.0 : Float),
              )
            }
            Pull => {
              let inv_d = (1.0 : Float) / (dist + (0.08 : Float))
              self.fluid_vel_x[idx] = self.fluid_vel_x[idx] -
                dx * inv_d * wgt * eff_dt * (14.0 : Float)
              self.fluid_vel_z[idx] = self.fluid_vel_z[idx] -
                dz * inv_d * wgt * eff_dt * (14.0 : Float)
              self.fluid_depth[idx] = clamp_f(
                self.fluid_depth[idx] + wgt * eff_dt * (0.45 : Float),
                (0.0 : Float),
                (1.45 : Float),
              )
              self.fluid_foam[idx] = clamp_f(
                self.fluid_foam[idx] + wgt * eff_dt * (1.8 : Float),
                (0.0 : Float),
                (1.0 : Float),
              )
            }
            Pour => {
              self.fluid_depth[idx] = clamp_f(
                self.fluid_depth[idx] + wgt * eff_dt * (3.6 : Float),
                (0.0 : Float),
                (1.45 : Float),
              )
              self.fluid_foam[idx] = clamp_f(
                self.fluid_foam[idx] + wgt * eff_dt * (4.4 : Float),
                (0.0 : Float),
                (1.0 : Float),
              )
              self.fluid_temp[idx] = clamp_f(
                self.fluid_temp[idx] + wgt * eff_dt * (3.5 : Float),
                (0.0 : Float),
                (1.0 : Float),
              )
            }
            Drain => {
              self.fluid_depth[idx] = clamp_f(
                self.fluid_depth[idx] - wgt * eff_dt * (3.4 : Float),
                (0.0 : Float),
                (1.45 : Float),
              )
              let inv_d = (1.0 : Float) / (dist + (0.08 : Float))
              self.fluid_vel_x[idx] = self.fluid_vel_x[idx] -
                (dx + dz * (0.7 : Float)) *
                inv_d *
                wgt *
                eff_dt *
                (12.0 : Float)
              self.fluid_vel_z[idx] = self.fluid_vel_z[idx] -
                (dz - dx * (0.7 : Float)) *
                inv_d *
                wgt *
                eff_dt *
                (12.0 : Float)
            }
            _ => ()
          }
        }
      }
      self.dirty_render = true
    }
  }
}

///|
/// Cast a camera ray at screen `(sx, sy)` and apply the active tool at the 3D hit point.
pub fn FluidSimState::apply_tool_at_screen(
  self : FluidSimState,
  sx : Float,
  sy : Float,
  dt : Float,
) -> Unit {
  if self.viewport_w <= (1.0 : Float) || self.viewport_h <= (1.0 : Float) {
    return
  }
  let u = clamp_f(sx / self.viewport_w, (0.0 : Float), (1.0 : Float))
  let v = clamp_f(sy / self.viewport_h, (0.0 : Float), (1.0 : Float))
  match self.raycast_world(u, v) {
    Some((wx, wz)) => self.apply_tool_at_world(wx, wz, dt)
    None => ()
  }
}
