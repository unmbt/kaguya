///|
/// Surface shading preset for `FluidSim3D` particles (water, lava, or neon plasma).
#derive(Eq, Debug)
pub(all) enum FluidMaterial {
  Water
  Lava
  Plasma
}

///|
/// Single 3D fluid particle state integrated on the compute/render step.
#derive(Eq, Debug)
pub(all) struct FluidParticle {
  mut x : Double
  mut y : Double
  mut z : Double
  mut vx : Double
  mut vy : Double
  mut vz : Double
}

///|
/// Deterministic 3D particle fluid simulation viewport inspired by `skathi-fluidsim`,
/// backed by `SharedGpuContext` (`ExternalGpuTexture` with `device_generation` recovery)
/// and an optional `StreamingSurface` zero-atlas-pressure output.
pub struct FluidSim3D {
  width : Int32
  height : Int32
  particles : Array[FluidParticle]
  mut material : FluidMaterial
  mut yaw : Double
  mut time_s : Double
  gpu_ctx : SharedGpuContext
  surface_id : UInt32
}

///|
/// Create a `FluidSim3D` instance initialized with a structured 3D dam-break particle block.
pub fn FluidSim3D::new(
  width~ : Int32 = 280,
  height~ : Int32 = 180,
  particle_count~ : Int32 = 240,
  material~ : FluidMaterial = FluidMaterial::Water,
) -> FluidSim3D {
  let w = if width < 32 { 32 } else { width }
  let h = if height < 32 { 32 } else { height }
  let n = if particle_count < 16 {
    16
  } else if particle_count > 2000 {
    2000
  } else {
    particle_count
  }
  let particles : Array[FluidParticle] = []
  let mut seed = 0x5A17C321U
  for i in 0..<n {
    seed = seed ^ (seed << 13)
    seed = seed ^ (seed >> 17)
    seed = seed ^ (seed << 5)
    let r0 = (seed & 0xFFFFU).to_double() / 65535.0
    let r1 = ((seed >> 16) & 0xFFFFU).to_double() / 65535.0
    let layer = (i % 6).to_double() / 5.0
    let px = -0.65 + r0 * 1.30
    let py = -0.55 + r1 * 0.95
    let pz = -0.45 + layer * 0.90
    particles.push({
      x: px,
      y: py,
      z: pz,
      vx: (r0 - 0.5) * 0.9,
      vy: 0.25 + r1 * 0.35,
      vz: (r1 - 0.5) * 0.6,
    })
  }
  let gpu_ctx = SharedGpuContext::new()
  let sid = @engine_core.alloc_streaming_surface_id()
  {
    width: w,
    height: h,
    particles,
    material,
    yaw: 0.35,
    time_s: 0.0,
    gpu_ctx,
    surface_id: sid,
  }
}

///|
/// Switch the fluid shader preset (`Water`, `Lava`, or `Plasma`).
pub fn FluidSim3D::set_material(
  self : FluidSim3D,
  material : FluidMaterial,
) -> Unit {
  self.material = material
}

///|
/// Return the compute shader WGSL descriptor describing the GPU Compute particle integration pass.
pub fn FluidSim3D::compute_pass_desc(self : FluidSim3D) -> ComputePassDesc {
  let wg = (self.particles.length() + 63) / 64
  let wgsl =
    #|struct Particle { pos: vec4<f32>, vel: vec4<f32> };
    #|@group(0) @binding(0) var<storage, read_write> particles: array<Particle>;
    #|@compute @workgroup_size(64)
    #|fn cs_step(@builtin(global_invocation_id) gid: vec3<u32>) {
    #|  let idx = gid.x;
    #|  if (idx >= arrayLength(&particles)) { return; }
    #|  var p = particles[idx];
    #|  p.vel.y -= 9.8 * 0.016;
    #|  p.pos += p.vel * 0.016;
    #|  particles[idx] = p;
    #|}
  {
    label: "kaguya_fluid3d_compute",
    wgsl_source: wgsl,
    entry_point: "cs_step",
    workgroup_x: if wg < 1 {
      1
    } else {
      wg
    },
    workgroup_y: 1,
    workgroup_z: 1,
  }
}

///|
/// Apply a localized 3D vortex / splash impulse around normalized `(nx, ny)` in `-1..1`.
pub fn FluidSim3D::apply_impulse(
  self : FluidSim3D,
  nx : Double,
  ny : Double,
  strength~ : Double = 2.4,
) -> Unit {
  for p in self.particles {
    let dx = p.x - nx
    let dy = p.y - ny
    let d2 = dx * dx + dy * dy + 0.08
    let f = strength / (1.0 + d2 * 6.0)
    p.vx = p.vx + dx * f
    p.vy = p.vy + dy * f + f * 0.65
  }
}

///|
/// Advance 3D fluid particle physics deterministically by `dt_s` seconds.
pub fn FluidSim3D::step(self : FluidSim3D, dt_s : Double) -> Unit {
  let dt = if dt_s <= 0.0 { 0.0 } else if dt_s > 0.033 { 0.033 } else { dt_s }
  self.time_s = self.time_s + dt
  self.yaw = self.yaw + dt * 0.35
  let swirl_x = @math.sin(self.time_s * 1.4) * 1.35
  let swirl_z = @math.cos(self.time_s * 1.1) * 0.95

  for p in self.particles {
    // Gravity + gentle tank slosh wave force
    p.vx = (p.vx + swirl_x * dt) * 0.992
    p.vy = (p.vy - 2.6 * dt) * 0.992
    p.vz = (p.vz + swirl_z * dt) * 0.992
    p.x = p.x + p.vx * dt
    p.y = p.y + p.vy * dt
    p.z = p.z + p.vz * dt

    // Container wall collisions with soft restitution
    if p.x < -0.92 {
      p.x = -0.92
      p.vx = p.vx.abs() * 0.68
    } else if p.x > 0.92 {
      p.x = 0.92
      p.vx = -p.vx.abs() * 0.68
    }
    if p.y < -0.68 {
      p.y = -0.68
      p.vy = p.vy.abs() * 0.62 + 0.08
    } else if p.y > 0.78 {
      p.y = 0.78
      p.vy = -p.vy.abs() * 0.65
    }
    if p.z < -0.68 {
      p.z = -0.68
      p.vz = p.vz.abs() * 0.68
    } else if p.z > 0.68 {
      p.z = 0.68
      p.vz = -p.vz.abs() * 0.68
    }
  }
}

///|
/// Render the 3D fluid volume into an RGBA8 buffer with perspective projection,
/// z-buffer depth shading, Fresnel rim highlights, and glossy specular droplets.
pub fn FluidSim3D::render_rgba(self : FluidSim3D) -> Bytes {
  let w = self.width
  let h = self.height
  let out = FixedArray::make(w * h * 4, b'\xFF')
  let zbuf = FixedArray::make(w * h, 1.0e9)

  // Deep volumetric tank gradient background
  for py in 0..<h {
    let v = py.to_double() / h.to_double()
    let br = (8.0 + v * 12.0).to_int().to_byte()
    let bg = (12.0 + v * 18.0).to_int().to_byte()
    let bb = (24.0 + v * 28.0).to_int().to_byte()
    for px in 0..<w {
      let off = (py * w + px) * 4
      out[off] = br
      out[off + 1] = bg
      out[off + 2] = bb
      out[off + 3] = b'\xFF'
    }
  }

  let cy = @math.cos(self.yaw)
  let sy = @math.sin(self.yaw)
  let wf = w.to_double()
  let hf = h.to_double()
  let focal = (if wf < hf { wf } else { hf }) * 0.92
  let (base_r, base_g, base_b, hi_r, hi_g, hi_b) = match self.material {
    Water => (14.0, 145.0, 238.0, 195.0, 245.0, 255.0)
    Lava => (235.0, 68.0, 22.0, 255.0, 230.0, 110.0)
    Plasma => (168.0, 58.0, 246.0, 108.0, 248.0, 236.0)
  }

  for p in self.particles {
    let rx = p.x * cy - p.z * sy
    let rz = p.x * sy + p.z * cy + 2.45
    if rz <= 0.3 {
      continue
    }
    let inv_z = focal / rz
    let sx = wf * 0.5 + rx * inv_z
    let sy_px = hf * 0.52 - p.y * inv_z
    let rad_f = clamp_f64_gpu(0.085 * inv_z, 2.5, 11.0)
    let rad_i = rad_f.ceil().to_int()
    let x0 = clamp_i32_gpu(sx.to_int() - rad_i, 0, w - 1)
    let x1 = clamp_i32_gpu(sx.to_int() + rad_i, 0, w - 1)
    let y0 = clamp_i32_gpu(sy_px.to_int() - rad_i, 0, h - 1)
    let y1 = clamp_i32_gpu(sy_px.to_int() + rad_i, 0, h - 1)
    let depth_fade = clamp_f64_gpu(1.35 - (rz - 1.5) * 0.32, 0.38, 1.15)
    for py in y0..<=y1 {
      let dy = (py.to_double() + 0.5 - sy_px) / rad_f
      for px in x0..<=x1 {
        let dx = (px.to_double() + 0.5 - sx) / rad_f
        let r2 = dx * dx + dy * dy
        if r2 >= 1.0 {
          continue
        }
        let nz = (1.0 - r2).sqrt()
        let pdepth = rz - nz * 0.08
        let idx = py * w + px
        if pdepth > zbuf[idx] {
          continue
        }
        zbuf[idx] = pdepth
        // Blinn-Phong specular + Fresnel rim shading on each glossy fluid sphere
        let ndotl = clamp_f64_gpu(-dx * 0.45 - dy * 0.55 + nz * 0.72, 0.15, 1.0)
        let hx = -0.32
        let hy = -0.42
        let hz = 0.85
        let ndoth = clamp_f64_gpu(dx * hx + dy * hy + nz * hz, 0.0, 1.0)
        let spec = ndoth * ndoth * ndoth * ndoth * ndoth * ndoth
        let rim = (1.0 - nz) * (1.0 - nz) * 0.35
        let fr = clamp_f64_gpu(
          base_r * ndotl * depth_fade + hi_r * (spec * 0.85 + rim),
          0.0,
          255.0,
        )
        let fg = clamp_f64_gpu(
          base_g * ndotl * depth_fade + hi_g * (spec * 0.85 + rim),
          0.0,
          255.0,
        )
        let fb = clamp_f64_gpu(
          base_b * ndotl * depth_fade + hi_b * (spec * 0.85 + rim),
          0.0,
          255.0,
        )
        let off = idx * 4
        out[off] = fr.to_int().to_byte()
        out[off + 1] = fg.to_int().to_byte()
        out[off + 2] = fb.to_int().to_byte()
        out[off + 3] = b'\xFF'
      }
    }
  }
  Bytes::from_array(out)
}

///|
/// Render and publish the current 3D fluid frame to both `ExternalGpuTexture` (with `device_generation`
/// validation) and `StreamingSurface`.
pub fn FluidSim3D::publish(self : FluidSim3D) -> UInt32 {
  let rgba = self.render_rgba()
  self.gpu_ctx.publish_rgba(self.width, self.height, rgba)
  @engine_core.update_streaming_surface(
    self.surface_id,
    self.width,
    self.height,
    rgba,
  )
}

///|
/// Declarative 3D fluid simulation viewport (`@ui_gpu.fluid_viewport`) mounted directly via
/// `ExternalGpuTexture` (`device_generation`-guarded) with optional floating glass HUD overlays (`children`).
pub fn fluid_viewport(
  sim~ : FluidSim3D,
  width? : @ui_protocol.Size,
  height? : @ui_protocol.Size,
  radius~ : Float = 14.0,
  style? : @ui_dsl.Style,
  label? : String,
  test_id? : String,
  children~ : Array[@ui_dsl.Node] = [],
) -> @ui_dsl.Node {
  let _ = sim.publish()
  let (handle, gen) = sim.gpu_ctx.texture_binding()
  @ui_dsl.external_gpu_viewport(
    handle~,
    generation=gen,
    source_width=sim.width,
    source_height=sim.height,
    style?,
    width?,
    height?,
    radius~,
    label?,
    test_id?,
    children~,
  )
}
