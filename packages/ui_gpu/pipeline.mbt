///|
/// Compute shader dispatch descriptor for GPU Compute passes (`packages/ui_gpu`, `0B` when unused).
#derive(Eq, Debug)
pub(all) struct ComputePassDesc {
  label : String
  wgsl_source : String
  entry_point : String
  workgroup_x : Int32
  workgroup_y : Int32
  workgroup_z : Int32
}

///|
/// Multisampled render pass descriptor (`sample_count` = 1 or 4 for 4x MSAA paint/3D targets).
#derive(Eq, Debug)
pub(all) struct RenderPassDesc {
  label : String
  width : Int32
  height : Int32
  sample_count : Int32
  depth_format : String
}

///|
/// Generation-tracked GPU device context wrapping `engine_core`'s `device_generation` protocol.
/// Automatically invokes `on_rebuild` whenever the host GPU device resets (`DXGI_ERROR_DEVICE_REMOVED`),
/// ensuring external texture handles are rebuilt cleanly with zero dangling dereferences.
pub struct SharedGpuContext {
  mut bound_generation : UInt64
  mut rebuild_count : Int32
  mut listener_id : UInt32
  mut active_handle : UInt64
  mut disposed : Bool
}

///|
let next_gpu_ctx_handle : Ref[UInt64] = Ref(0x1000UL)

///|
fn alloc_gpu_handle() -> UInt64 {
  let h = next_gpu_ctx_handle.val
  next_gpu_ctx_handle.val = h + 1UL
  h
}

///|
/// Create a `SharedGpuContext` bound to the current `device_generation`, automatically
/// firing `on_rebuild(new_handle, new_generation)` on GPU device reset.
pub fn SharedGpuContext::new(
  on_rebuild~ : (UInt64, UInt64) -> Unit = fn(_, _) { () },
) -> SharedGpuContext {
  let gen = @engine_core.current_device_generation()
  let handle = alloc_gpu_handle()
  let ctx : SharedGpuContext = {
    bound_generation: gen,
    rebuild_count: 0,
    listener_id: 0U,
    active_handle: handle,
    disposed: false,
  }
  let lid = @engine_core.register_device_reset_listener(fn(next_gen) {
    if !ctx.disposed {
      let prev_h = ctx.active_handle
      @engine_core.unregister_external_texture_software(prev_h)
      let fresh_h = alloc_gpu_handle()
      ctx.bound_generation = next_gen
      ctx.active_handle = fresh_h
      ctx.rebuild_count = ctx.rebuild_count + 1
      on_rebuild(fresh_h, next_gen)
    }
  })
  ctx.listener_id = lid
  ctx
}

///|
/// Return the currently valid `(handle, device_generation)` pair for this GPU context.
pub fn SharedGpuContext::texture_binding(
  self : SharedGpuContext,
) -> (UInt64, UInt64) {
  (self.active_handle, self.bound_generation)
}

///|
/// Number of automatic GPU resource rebuilds performed after device-loss events.
pub fn SharedGpuContext::rebuild_count(self : SharedGpuContext) -> Int32 {
  self.rebuild_count
}

///|
/// Publish RGBA8 software-fallback pixels for this context's live `(handle, generation)`.
pub fn SharedGpuContext::publish_rgba(
  self : SharedGpuContext,
  width : Int32,
  height : Int32,
  rgba : Bytes,
) -> Unit {
  if !self.disposed {
    @engine_core.register_external_texture_software(
      self.active_handle,
      self.bound_generation,
      width,
      height,
      rgba,
    )
  }
}

///|
/// Release this GPU context and unregister its device-reset listener.
pub fn SharedGpuContext::dispose(self : SharedGpuContext) -> Unit {
  if !self.disposed {
    self.disposed = true
    @engine_core.unregister_device_reset_listener(self.listener_id)
    @engine_core.unregister_external_texture_software(self.active_handle)
  }
}

///|
/// Render a deterministic retro 320x200 Doom-inspired raycaster corridor frame (for testing
/// `StreamingSurface` + `FilterMode::Nearest` + `crt_glass` RISC-V / emulator workbenches).
pub fn render_retro_raycaster_rgba(
  width~ : Int32 = 320,
  height~ : Int32 = 200,
  time_s~ : Double = 0.0,
) -> Bytes {
  let w = if width < 16 { 16 } else { width }
  let h = if height < 16 { 16 } else { height }
  let out = FixedArray::make(w * h * 4, b'\xFF')
  let hud_h = h / 6
  let view_h = h - hud_h
  let half_vh = view_h.to_double() * 0.5
  let cam_bob = @math.sin(time_s * 3.5) * 4.0
  let cam_yaw = @math.sin(time_s * 0.7) * 0.35

  // Simple 8x8 dungeon corridor map (1=brick wall, 2=tech panel, 3=lava pillar)
  let map : FixedArray[Int32] = [
    1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 2, 1, 1, 0, 3, 0, 0, 0, 0, 1, 1, 0,
    0, 0, 0, 2, 0, 1, 1, 0, 0, 0, 0, 0, 0, 1, 1, 2, 0, 3, 0, 0, 0, 1, 1, 0, 0, 0,
    0, 0, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1,
  ]
  let pos_x = 3.5 + @math.sin(time_s * 0.6) * 0.5
  let pos_y = 4.2 + @math.cos(time_s * 0.5) * 0.4
  let dir_x = @math.sin(cam_yaw)
  let dir_y = -@math.cos(cam_yaw)
  let plane_x = @math.cos(cam_yaw) * 0.66
  let plane_y = @math.sin(cam_yaw) * 0.66

  for x in 0..<w {
    let cam_x = 2.0 * x.to_double() / w.to_double() - 1.0
    let ray_dx = dir_x + plane_x * cam_x
    let ray_dy = dir_y + plane_y * cam_x
    let mut map_x = pos_x.floor().to_int()
    let mut map_y = pos_y.floor().to_int()
    let ddx = if ray_dx.abs() < 1.0e-6 { 1.0e6 } else { (1.0 / ray_dx).abs() }
    let ddy = if ray_dy.abs() < 1.0e-6 { 1.0e6 } else { (1.0 / ray_dy).abs() }
    let (step_x, side_dx0) = if ray_dx < 0.0 {
      (-1, (pos_x - map_x.to_double()) * ddx)
    } else {
      (1, (map_x.to_double() + 1.0 - pos_x) * ddx)
    }
    let mut side_dx = side_dx0
    let (step_y, side_dy0) = if ray_dy < 0.0 {
      (-1, (pos_y - map_y.to_double()) * ddy)
    } else {
      (1, (map_y.to_double() + 1.0 - pos_y) * ddy)
    }
    let mut side_dy = side_dy0
    let mut hit = 0
    let mut side = 0
    for _ in 0..<24 {
      if side_dx < side_dy {
        side_dx = side_dx + ddx
        map_x = map_x + step_x
        side = 0
      } else {
        side_dy = side_dy + ddy
        map_y = map_y + step_y
        side = 1
      }
      if map_x < 0 || map_x >= 8 || map_y < 0 || map_y >= 8 {
        hit = 1
        break
      }
      let cell = map[map_y * 8 + map_x]
      if cell > 0 {
        hit = cell
        break
      }
    }
    let raw_dist = if side == 0 { side_dx - ddx } else { side_dy - ddy }
    let dist = if raw_dist < 0.15 { 0.15 } else { raw_dist }
    let line_h = (view_h.to_double() / dist).to_int()
    let center_y = (half_vh + cam_bob).to_int()
    let draw_s = {
      let v = center_y - line_h / 2
      if v < 0 {
        0
      } else {
        v
      }
    }
    let draw_e = {
      let v = center_y + line_h / 2
      if v >= view_h {
        view_h - 1
      } else {
        v
      }
    }
    let shade = 1.0 / (1.0 + dist * 0.28) * (if side == 1 { 0.72 } else { 1.0 })
    let wall_u = if side == 0 {
      pos_y + dist * ray_dy
    } else {
      pos_x + dist * ray_dx
    }
    let tex_u = ((wall_u - wall_u.floor()) * 16.0).to_int() & 15

    for y in 0..<view_h {
      let off = (y * w + x) * 4
      if y < draw_s {
        // Dark sci-fi ceiling with distance fog
        let t = (half_vh - y.to_double()) / half_vh
        out[off] = (14.0 + t * 18.0).to_int().to_byte()
        out[off + 1] = (18.0 + t * 24.0).to_int().to_byte()
        out[off + 2] = (30.0 + t * 38.0).to_int().to_byte()
      } else if y > draw_e {
        // Metallic grated floor
        let t = (y.to_double() - half_vh) / half_vh
        let grid = if ((x / 6 + y / 4) & 1) == 0 { 1.0 } else { 0.85 }
        out[off] = (24.0 + t * 44.0 * grid).to_int().to_byte()
        out[off + 1] = (26.0 + t * 40.0 * grid).to_int().to_byte()
        out[off + 2] = (32.0 + t * 46.0 * grid).to_int().to_byte()
      } else {
        let tex_v = if line_h > 0 {
          ((y - (center_y - line_h / 2)) * 16 / line_h) & 15
        } else {
          0
        }
        let mortar = tex_v == 0 || (tex_u == 0 && (tex_v & 4) == 0)
        let (br, bg, bb) = match hit {
          2 =>
            if tex_v >= 6 && tex_v <= 9 && tex_u >= 4 && tex_u <= 11 {
              (48.0, 235.0, 180.0) // glowing terminal screen
            } else {
              (74.0, 92.0, 118.0)
            }
          3 =>
            if (tex_u + tex_v) % 3 == 0 {
              (248.0, 112.0, 48.0) // glowing lava core
            } else {
              (150.0, 46.0, 38.0)
            }
          _ => if mortar { (58.0, 48.0, 52.0) } else { (142.0, 108.0, 96.0) }
        }
        out[off] = (br * shade).to_int().to_byte()
        out[off + 1] = (bg * shade).to_int().to_byte()
        out[off + 2] = (bb * shade).to_int().to_byte()
      }
      out[off + 3] = b'\xFF'
    }

    // Bottom retro status bar HUD
    for y in view_h..<h {
      let off = (y * w + x) * 4
      let is_border = y == view_h || y == view_h + 1
      let is_bar = y > view_h + 8 && y < h - 8 && x > 14 && x < w / 3
      if is_border {
        out[off] = b'\x64'
        out[off + 1] = b'\x74'
        out[off + 2] = b'\x8B'
      } else if is_bar {
        out[off] = b'\x10'
        out[off + 1] = b'\xB9'
        out[off + 2] = b'\x81'
      } else {
        out[off] = b'\x1E'
        out[off + 1] = b'\x24'
        out[off + 2] = b'\x30'
      }
      out[off + 3] = b'\xFF'
    }
  }
  Bytes::from_array(out)
}
