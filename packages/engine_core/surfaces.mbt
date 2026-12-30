///|
/// Retained binding metadata stored sparsely on nodes displaying an independent `StreamingSurface`.
#derive(Eq, Debug)
pub(all) struct StreamingSurfaceBinding {
  surface_id : UInt32
  width : Int32
  height : Int32
  filter : @ui_protocol.FilterMode
}

///|
/// Retained binding metadata stored sparsely on nodes hosting a zero-copy `ExternalGpuTexture`.
#derive(Eq, Debug)
pub(all) struct ExternalTextureBinding {
  handle : UInt64
  generation : UInt64
  width : Int32
  height : Int32
  opacity : Float
}

///|
/// Independent high-frequency dynamic RGBA8 frame stored outside shared `u_rgba_atlas`
/// (supports arbitrary resolutions like 320x200 Doom or 1920x1080 video with 0 atlas evictions).
#derive(Eq, Debug)
pub(all) struct StreamingSurfaceFrame {
  surface_id : UInt32
  revision : UInt32
  width : Int32
  height : Int32
  rgba : Bytes
}

///|
/// Optional software/headless fallback frame for an `ExternalGpuTexture` handle,
/// tagged with the `device_generation` active at creation time.
#derive(Eq, Debug)
pub(all) struct ExternalTextureRecord {
  handle : UInt64
  generation : UInt64
  width : Int32
  height : Int32
  rgba : Bytes
}

///|
let next_streaming_surface_id : Ref[UInt32] = Ref(1U)

///|
let streaming_surface_pool : Map[UInt32, StreamingSurfaceFrame] = Map([])

///|
let active_device_generation : Ref[UInt64] = Ref(1UL)

///|
let device_reset_listeners : Map[UInt32, (UInt64) -> Unit] = Map([])

///|
let next_device_listener_id : Ref[UInt32] = Ref(1U)

///|
let external_texture_software_pool : Map[UInt64, ExternalTextureRecord] = Map([])

///|
/// Allocate a fresh unique `SurfaceId` for an independent `StreamingSurface`.
pub fn alloc_streaming_surface_id() -> UInt32 {
  let id = next_streaming_surface_id.val
  next_streaming_surface_id.val = id + 1U
  id
}

///|
/// Publish a new RGBA8 frame into the independent `StreamingSurface` pool (bypasses `V8Buffer`
/// and shared `u_rgba_atlas`). Returns the new monotonic frame revision.
pub fn update_streaming_surface(
  surface_id : UInt32,
  width : Int32,
  height : Int32,
  rgba : Bytes,
) -> UInt32 {
  let prev_rev = match streaming_surface_pool.get(surface_id) {
    Some(existing) => existing.revision
    None => 0U
  }
  let next_rev = prev_rev + 1U
  streaming_surface_pool[surface_id] = {
    surface_id,
    revision: next_rev,
    width,
    height,
    rgba,
  }
  next_rev
}

///|
/// Query the latest published frame for `surface_id`, if any.
pub fn get_streaming_surface(surface_id : UInt32) -> StreamingSurfaceFrame? {
  streaming_surface_pool.get(surface_id)
}

///|
/// Release a `StreamingSurface` frame entry from the pool.
pub fn unregister_streaming_surface(surface_id : UInt32) -> Unit {
  streaming_surface_pool.remove(surface_id)
}

///|
/// Clear all `StreamingSurface` entries (typically between isolated tests).
pub fn clear_streaming_surfaces() -> Unit {
  streaming_surface_pool.clear()
}

///|
/// Number of currently allocated `StreamingSurface` entries.
pub fn streaming_surface_count() -> Int32 {
  streaming_surface_pool.length()
}

///|
/// Return the active GPU `device_generation` counter (starts at `1UL`; increments on device reset/TDR).
pub fn current_device_generation() -> UInt64 {
  active_device_generation.val
}

///|
/// Synchronize the engine's `device_generation` with the platform GPU backend.
/// Fires registered rebuild listeners whenever `generation` advances.
pub fn set_device_generation(generation : UInt64) -> Unit {
  let next_g = if generation < 1UL { 1UL } else { generation }
  if next_g != active_device_generation.val {
    active_device_generation.val = next_g
    // Prune stale software fallback textures from older generations
    let stale : Array[UInt64] = []
    external_texture_software_pool.each(fn(h, rec) {
      if rec.generation != next_g {
        stale.push(h)
      }
    })
    for h in stale {
      external_texture_software_pool.remove(h)
    }
    let callbacks : Array[(UInt64) -> Unit] = []
    device_reset_listeners.each(fn(_, cb) { callbacks.push(cb) })
    for cb in callbacks {
      cb(next_g)
    }
  }
}

///|
/// Advance the GPU `device_generation` counter (simulating or reporting a `DXGI_ERROR_DEVICE_REMOVED`
/// / `DEVICE_RESET` event), invalidating stale external texture handles and invoking rebuild listeners.
pub fn advance_device_generation() -> UInt64 {
  let next_g = active_device_generation.val + 1UL
  set_device_generation(next_g)
  next_g
}

///|
/// Register a callback invoked whenever `device_generation` advances so external GPU modules
/// (such as `packages/ui_gpu`) can recreate their `ExternalGpuTexture` resources safely.
pub fn register_device_reset_listener(cb : (UInt64) -> Unit) -> UInt32 {
  let id = next_device_listener_id.val
  next_device_listener_id.val = id + 1U
  device_reset_listeners[id] = cb
  id
}

///|
/// Unregister a previously registered device reset listener.
pub fn unregister_device_reset_listener(id : UInt32) -> Unit {
  device_reset_listeners.remove(id)
}

///|
/// Return true when an `ExternalGpuTexture`'s `generation` matches the live GPU device generation.
pub fn is_external_texture_generation_valid(generation : UInt64) -> Bool {
  generation > 0UL && generation == active_device_generation.val
}

///|
/// Register software/headless fallback RGBA8 pixels for an `ExternalGpuTexture` handle.
/// Strictly validated against `current_device_generation()` during rendering.
pub fn register_external_texture_software(
  handle : UInt64,
  generation : UInt64,
  width : Int32,
  height : Int32,
  rgba : Bytes,
) -> Unit {
  external_texture_software_pool[handle] = {
    handle,
    generation,
    width,
    height,
    rgba,
  }
}

///|
/// Remove a software fallback entry for an external texture handle.
pub fn unregister_external_texture_software(handle : UInt64) -> Unit {
  external_texture_software_pool.remove(handle)
}

///|
/// Look up software fallback pixels for `(handle, generation)` ONLY if `generation` is still live.
pub fn get_valid_external_texture_software(
  handle : UInt64,
  generation : UInt64,
) -> ExternalTextureRecord? {
  if !is_external_texture_generation_valid(generation) {
    return None
  }
  match external_texture_software_pool.get(handle) {
    Some(rec) if rec.generation == active_device_generation.val => Some(rec)
    _ => None
  }
}

///|
/// Clear external texture software fallbacks and device reset listeners (isolated test cleanup).
pub fn clear_external_textures() -> Unit {
  external_texture_software_pool.clear()
  device_reset_listeners.clear()
}
