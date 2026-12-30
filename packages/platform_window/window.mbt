///|
/// Opaque GC-managed handle to the OS native window and reusable BGRA presentation buffer.
type RawWindow

///|
/// Preferred rendering backend strategy when creating a native window.
#derive(Eq, Debug)
pub(all) enum RenderBackendPreference {
  /// Automatically probe the best hardware GPU 2D API for the host OS
  /// (Windows: Direct3D 11 -> OpenGL 3.3 Core -> CPU; Linux: GLX OpenGL 3.3 Core -> EGL GLES 3.0 -> CPU;
  /// macOS: Metal -> CPU) and seamlessly fall back to CPU software rasterization when unavailable.
  Auto
  /// Request GPU acceleration using the OS probe chain, falling back to CPU if unavailable.
  GpuOnlyOrFallback
  /// Prefer Direct3D 11 on Windows (falls back to CPU when unavailable).
  GpuD3D11
  /// Prefer OpenGL 3.3 Core / OpenGL ES 3.0 (WGL on Windows, GLX/EGL on Linux; falls back to CPU).
  GpuOpenGL
  /// Force the deterministic CPU software rasterizer (Win32 GDI / Linux X11 XPutImage / macOS CoreGraphics).
  CpuSoftware
  /// Prefer Apple Metal on macOS (falls back to CPU when unavailable).
  GpuMetal
}

///|
/// Convert `RenderBackendPreference` into its C FFI tag.
fn RenderBackendPreference::to_c_tag(self : RenderBackendPreference) -> Int32 {
  match self {
    Auto => 0
    GpuOnlyOrFallback => 1
    GpuD3D11 => 2
    GpuOpenGL => 3
    CpuSoftware => 4
    GpuMetal => 5
  }
}

///|
/// Active rendering backend chosen after runtime GPU capability probing and fallback.
#derive(Eq, Debug)
pub(all) enum ActiveRenderBackend {
  Win32D3D11
  Win32OpenGL3
  LinuxGlxOpenGL3
  LinuxEglGles3
  MacosMetal
  CpuSoftware
}

///|
fn active_backend_from_c_id(id : Int32) -> ActiveRenderBackend {
  match id {
    1 => Win32D3D11
    2 => Win32OpenGL3
    3 => LinuxGlxOpenGL3
    4 => LinuxEglGles3
    5 => MacosMetal
    _ => CpuSoftware
  }
}

///|
/// Runtime diagnostics describing the active GPU/CPU renderer, adapter, atlas, and frame timing.
#derive(Eq, Debug)
pub(all) struct RendererInfo {
  backend : ActiveRenderBackend
  backend_name : String
  gpu_adapter : String
  is_gpu_accelerated : Bool
  fallback_reason : String
  atlas_width : Int32
  atlas_height : Int32
  atlas_glyph_count : Int32
  last_quad_count : Int32
  last_frame_ms : Float
}

///|
/// Runtime diagnostics describing the active OS accessibility bridge state.
#derive(Eq, Debug)
pub(all) struct A11yBridgeInfo {
  backend_name : String
  active_clients : Bool
  accesskit_c_available : Bool
  provider_ready : Bool
  provider_queries : Int32
  synced_nodes : Int32
  update_count : Int32
  announcement_count : Int32
  last_announcement : String
}

///|
/// Configuration for creating a cross-platform native interactive window shell.
#derive(Eq, Debug)
pub(all) struct WindowConfig {
  title : String
  width : Int32
  height : Int32
  /// When true, skips creating an OS display surface while preserving full event/present/IME plumbing
  /// for deterministic headless CI verification.
  headless : Bool
  /// Preferred GPU/CPU rendering strategy (defaults to `Auto` with automatic CPU fallback).
  renderer : RenderBackendPreference
}

///|
/// Construct default window configuration (`800x600`, interactive, automatic GPU detection + CPU fallback).
pub fn WindowConfig::default(
  title~ : String = "Kaguya",
  width~ : Int32 = 800,
  height~ : Int32 = 600,
  headless~ : Bool = false,
  renderer~ : RenderBackendPreference = RenderBackendPreference::Auto,
) -> WindowConfig {
  { title, width, height, headless, renderer, }
}

///|
/// Structured event emitted by the OS window shell.
#derive(Eq, Debug)
pub(all) enum WindowEvent {
  Close
  Resize(width~ : Int32, height~ : Int32)
  PointerDown(x~ : Float, y~ : Float, modifiers~ : Byte)
  PointerUp(x~ : Float, y~ : Float, modifiers~ : Byte)
  PointerMove(x~ : Float, y~ : Float, modifiers~ : Byte)
  Scroll(dx~ : Float, dy~ : Float, modifiers~ : Byte)
  KeyDown(key_code~ : UInt32, modifiers~ : Byte)
  KeyUp(key_code~ : UInt32, modifiers~ : Byte)
  TextInput(content~ : String)
  ImePreedit(preedit~ : String)
  ImeCommit(content~ : String)
  ImeEnd
  ThemeChanged(dark~ : Bool)
}

///|
extern "c" fn c_sys_prefers_dark_theme() -> Int32 = "kaguya_sys_prefers_dark_theme"

///|
#borrow(win)
extern "c" fn c_win_set_dark_titlebar(win : RawWindow, dark : Int32) -> Unit = "kaguya_win_set_dark_titlebar"

///|
extern "c" fn c_backend_name() -> Bytes = "kaguya_win_backend_name"

///|
#borrow(title_utf8)
extern "c" fn c_win_create(
  title_utf8 : Bytes,
  width : Int32,
  height : Int32,
  headless : Bool,
  render_pref : Int32,
) -> RawWindow = "kaguya_win_create"

///|
#borrow(win)
extern "c" fn c_win_render_backend_id(win : RawWindow) -> Int32 = "kaguya_win_render_backend_id"

///|
#borrow(win)
extern "c" fn c_win_render_backend_name(win : RawWindow) -> Bytes = "kaguya_win_render_backend_name"

///|
#borrow(win)
extern "c" fn c_win_gpu_adapter_name(win : RawWindow) -> Bytes = "kaguya_win_gpu_adapter_name"

///|
#borrow(win)
extern "c" fn c_win_fallback_reason(win : RawWindow) -> Bytes = "kaguya_win_fallback_reason"

///|
#borrow(win)
extern "c" fn c_win_last_frame_ms(win : RawWindow) -> Float = "kaguya_win_last_frame_ms"

///|
#borrow(win)
extern "c" fn c_win_last_quad_count(win : RawWindow) -> Int32 = "kaguya_win_last_quad_count"

///|
#borrow(win)
extern "c" fn c_win_gpu_atlas_reset(
  win : RawWindow,
  atlas_w : Int32,
  atlas_h : Int32,
) -> Bool = "kaguya_win_gpu_atlas_reset"

///|
#borrow(win, alpha)
extern "c" fn c_win_gpu_atlas_upload(
  win : RawWindow,
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
  alpha : Bytes,
) -> Bool = "kaguya_win_gpu_atlas_upload"

///|
#borrow(win)
extern "c" fn c_win_gpu_rgba_atlas_reset(
  win : RawWindow,
  atlas_w : Int32,
  atlas_h : Int32,
) -> Bool = "kaguya_win_gpu_rgba_atlas_reset"

///|
#borrow(win, rgba)
extern "c" fn c_win_gpu_rgba_atlas_upload(
  win : RawWindow,
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
  rgba : Bytes,
) -> Bool = "kaguya_win_gpu_rgba_atlas_upload"

///|
#borrow(win, rects_le)
extern "c" fn c_win_gpu_set_damage_rects(
  win : RawWindow,
  rects_le : Bytes,
  count : Int32,
  full_damage : Int32,
) -> Unit = "kaguya_win_gpu_set_damage_rects"

///|
#borrow(win, quad_bytes)
extern "c" fn c_win_gpu_render_quads(
  win : RawWindow,
  phys_w : Int32,
  phys_h : Int32,
  bg_r : Float,
  bg_g : Float,
  bg_b : Float,
  bg_a : Float,
  quad_bytes : FixedArray[Byte],
  quad_count : Int32,
) -> Bool = "kaguya_win_gpu_render_quads"

///|
#borrow(win)
extern "c" fn c_win_cpu_atlas_reset(
  win : RawWindow,
  atlas_w : Int32,
  atlas_h : Int32,
) -> Bool = "kaguya_win_cpu_atlas_reset"

///|
#borrow(win, alpha)
extern "c" fn c_win_cpu_atlas_upload(
  win : RawWindow,
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
  alpha : Bytes,
) -> Bool = "kaguya_win_cpu_atlas_upload"

///|
#borrow(win)
extern "c" fn c_win_cpu_rgba_atlas_reset(
  win : RawWindow,
  atlas_w : Int32,
  atlas_h : Int32,
) -> Bool = "kaguya_win_cpu_rgba_atlas_reset"

///|
#borrow(win, rgba)
extern "c" fn c_win_cpu_rgba_atlas_upload(
  win : RawWindow,
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
  rgba : Bytes,
) -> Bool = "kaguya_win_cpu_rgba_atlas_upload"

///|
#borrow(win, quad_bytes)
extern "c" fn c_win_cpu_render_quads(
  win : RawWindow,
  phys_w : Int32,
  phys_h : Int32,
  bg_r : Float,
  bg_g : Float,
  bg_b : Float,
  bg_a : Float,
  quad_bytes : FixedArray[Byte],
  quad_count : Int32,
) -> Bool = "kaguya_win_cpu_render_quads"

///|
#borrow(win, reason_utf8)
extern "c" fn c_win_force_cpu_fallback(
  win : RawWindow,
  reason_utf8 : Bytes,
) -> Unit = "kaguya_win_force_cpu_fallback"

///|
#borrow(win)
extern "c" fn c_win_capture_rgba(win : RawWindow) -> Bytes = "kaguya_win_capture_rgba"

///|
#borrow(path_utf8, data)
extern "c" fn c_win_write_file(path_utf8 : Bytes, data : Bytes) -> Bool = "kaguya_win_write_file"

///|
#borrow(r8_pixels, rgba_pixels, quad_bytes)
extern "c" fn c_metal_offscreen_render_rgba(
  w : Int32,
  h : Int32,
  bg_r : Float,
  bg_g : Float,
  bg_b : Float,
  bg_a : Float,
  r8_w : Int32,
  r8_h : Int32,
  r8_pixels : Bytes,
  rgba_w : Int32,
  rgba_h : Int32,
  rgba_pixels : Bytes,
  quad_bytes : FixedArray[Byte],
  quad_count : Int32,
) -> Bytes = "kaguya_metal_offscreen_render_rgba"

///|
extern "c" fn c_process_resident_memory_bytes() -> UInt64 = "kaguya_process_resident_memory_bytes"

///|
extern "c" fn c_monotonic_ms() -> Double = "kaguya_monotonic_ms"

///|
#borrow(win)
extern "c" fn c_win_set_vsync(win : RawWindow, enabled : Int32) -> Unit = "kaguya_win_set_vsync"

///|
#borrow(path_utf8)
extern "c" fn c_win_read_file(path_utf8 : Bytes) -> Bytes = "kaguya_win_read_file"

///|
#borrow(win)
extern "c" fn c_win_close(win : RawWindow) -> Unit = "kaguya_win_close"

///|
#borrow(win)
extern "c" fn c_win_is_open(win : RawWindow) -> Bool = "kaguya_win_is_open"

///|
#borrow(win)
extern "c" fn c_win_scale_factor(win : RawWindow) -> Float = "kaguya_win_scale_factor"

///|
#borrow(win, rgba)
extern "c" fn c_win_present_rgba(
  win : RawWindow,
  rgba : FixedArray[Byte],
  width : Int32,
  height : Int32,
) -> Bool = "kaguya_win_present_rgba"

///|
#borrow(win)
extern "c" fn c_win_present_count(win : RawWindow) -> Int32 = "kaguya_win_present_count"

///|
#borrow(win)
extern "c" fn c_win_bgra_capacity(win : RawWindow) -> Int32 = "kaguya_win_bgra_capacity"

///|
#borrow(win)
extern "c" fn c_win_set_ime_rect(
  win : RawWindow,
  x : Float,
  y : Float,
  w : Float,
  h : Float,
) -> Unit = "kaguya_win_set_ime_rect"

///|
#borrow(win, text_utf8)
extern "c" fn c_win_inject_event(
  win : RawWindow,
  kind : Int32,
  a : Float,
  b : Float,
  code : UInt32,
  modifiers : Int32,
  text_utf8 : Bytes,
) -> Unit = "kaguya_win_inject_event"

///|
#borrow(win)
extern "c" fn c_win_poll_event(win : RawWindow) -> Bytes = "kaguya_win_poll_event"

///|
#borrow(win)
extern "c" fn c_win_wait_events(win : RawWindow, timeout_ms : Int32) -> Unit = "kaguya_win_wait_events"

///|
#borrow(win)
extern "c" fn c_win_wake(win : RawWindow) -> Unit = "kaguya_win_wake"

///|
#borrow(win)
extern "c" fn c_win_wake_os_handle(win : RawWindow) -> Int64 = "kaguya_win_wake_os_handle"

///|
#borrow(win)
extern "c" fn c_win_wake_count(win : RawWindow) -> Int32 = "kaguya_win_wake_count"

///|
#borrow(cluster_utf8)
extern "c" fn c_measure_cluster_native(
  cluster_utf8 : Bytes,
  font_size : Float,
  weight : Int32,
) -> Float = "kaguya_text_measure_cluster_native"

///|
#borrow(cluster_utf8)
extern "c" fn c_rasterize_glyph_native(
  cluster_utf8 : Bytes,
  font_size : Float,
  weight : Int32,
) -> Bytes = "kaguya_text_rasterize_glyph_native"

///|
#borrow(utf8)
extern "c" fn c_clipboard_set_utf8(utf8 : Bytes) -> Bool = "kaguya_clipboard_set_utf8"

///|
extern "c" fn c_clipboard_get_utf8() -> Bytes = "kaguya_clipboard_get_utf8"

///|
#borrow(win, packed_nodes)
extern "c" fn c_win_a11y_sync_nodes(
  win : RawWindow,
  packed_nodes : Bytes,
  node_count : Int32,
  root_node_id : UInt32,
  focus_node_id : UInt32,
) -> Int32 = "kaguya_win_a11y_sync_nodes"

///|
#borrow(win, json_utf8)
extern "c" fn c_win_a11y_push_update(
  win : RawWindow,
  json_utf8 : Bytes,
  total_nodes : Int32,
  focus_node_id : UInt32,
  focus_changed : Bool,
) -> Bool = "kaguya_win_a11y_push_update"

///|
#borrow(win, msg_utf8)
extern "c" fn c_win_a11y_announce(
  win : RawWindow,
  msg_utf8 : Bytes,
  assertive : Bool,
) -> Unit = "kaguya_win_a11y_announce"

///|
#borrow(win, value_utf8)
extern "c" fn c_win_a11y_inject_action(
  win : RawWindow,
  node_id : UInt32,
  action_kind : Int32,
  value_utf8 : Bytes,
) -> Unit = "kaguya_win_a11y_inject_action"

///|
#borrow(win)
extern "c" fn c_win_a11y_poll_action(win : RawWindow) -> Bytes = "kaguya_win_a11y_poll_action"

///|
#borrow(win)
extern "c" fn c_win_a11y_backend_name(win : RawWindow) -> Bytes = "kaguya_win_a11y_backend_name"

///|
#borrow(win)
extern "c" fn c_win_a11y_active_clients(win : RawWindow) -> Bool = "kaguya_win_a11y_active_clients"

///|
#borrow(win)
extern "c" fn c_win_a11y_accesskit_available(win : RawWindow) -> Bool = "kaguya_win_a11y_accesskit_available"

///|
#borrow(win)
extern "c" fn c_win_a11y_provider_ready(win : RawWindow) -> Bool = "kaguya_win_a11y_provider_ready"

///|
#borrow(win)
extern "c" fn c_win_a11y_provider_queries(win : RawWindow) -> Int32 = "kaguya_win_a11y_provider_queries"

///|
#borrow(win)
extern "c" fn c_win_a11y_focused_summary(win : RawWindow) -> Bytes = "kaguya_win_a11y_focused_summary"

///|
#borrow(win)
extern "c" fn c_win_a11y_hit_test(
  win : RawWindow,
  x : Float,
  y : Float,
) -> UInt32 = "kaguya_win_a11y_hit_test"

///|
#borrow(win)
extern "c" fn c_win_a11y_synced_nodes(win : RawWindow) -> Int32 = "kaguya_win_a11y_synced_nodes"

///|
#borrow(win)
extern "c" fn c_win_a11y_update_count(win : RawWindow) -> Int32 = "kaguya_win_a11y_update_count"

///|
#borrow(win)
extern "c" fn c_win_a11y_announcement_count(win : RawWindow) -> Int32 = "kaguya_win_a11y_announcement_count"

///|
#borrow(win)
extern "c" fn c_win_a11y_last_announcement(win : RawWindow) -> Bytes = "kaguya_win_a11y_last_announcement"

///|
#borrow(win)
extern "c" fn c_win_a11y_last_json(win : RawWindow) -> Bytes = "kaguya_win_a11y_last_json"

///|
/// Return the active native OS window & text/IME backend identifier
/// (`"win32-gdi-imm32"`, `"macos-cocoa-coretext"`, or `"linux-x11-freetype"`).
pub fn platform_backend_name() -> String {
  @utf8.decode_lossy(c_backend_name()[:])
}

///|
/// Measure a single grapheme cluster advance width via the active OS native text backend.
pub fn measure_cluster_native(
  cluster : String,
  font_size : Float,
  weight : @ui_protocol.FontWeight,
) -> Float {
  c_measure_cluster_native(
    @utf8.encode(cluster),
    font_size,
    weight.to_u16().to_int(),
  )
}

///|
/// Rasterize a single grapheme cluster via the OS native font rasterizer into an
/// 8-bit anti-aliased grayscale coverage bitmap (`None` when unavailable on this host).
pub fn rasterize_glyph_native(
  cluster : String,
  font_size : Float,
  weight : @ui_protocol.FontWeight,
) -> @engine_core.RasterizedGlyph? {
  let raw = c_rasterize_glyph_native(
    @utf8.encode(cluster),
    font_size,
    weight.to_u16().to_int(),
  )
  if raw.length() < 20 {
    return None
  }
  let width = read_u32_le_bytes(raw, 0).reinterpret_as_int()
  let height = read_u32_le_bytes(raw, 4).reinterpret_as_int()
  let bearing_x = read_u32_le_bytes(raw, 8).reinterpret_as_int()
  let bearing_y = read_u32_le_bytes(raw, 12).reinterpret_as_int()
  let advance = read_f32_le_bytes(raw, 16)
  if width < 0 || height < 0 {
    return None
  }
  let pixel_count = width * height
  let expected_gray = 20 + pixel_count
  let expected_rgba = 20 + pixel_count * 4
  let payload_len = if pixel_count > 0 && raw.length() >= expected_rgba {
    pixel_count * 4
  } else if raw.length() >= expected_gray {
    pixel_count
  } else {
    return None
  }
  let alpha = if payload_len > 0 {
    raw[20:20 + payload_len].to_owned()
  } else {
    Bytes::make(0, b'\x00')
  }
  Some({ width, height, bearing_x, bearing_y, advance, alpha, })
}

///|
/// Install the OS native anti-aliased glyph rasterizer (with unified glyph-cache advances)
/// into `@engine_core` for crisp vector Chinese/English rendering in desktop windows.
pub fn install_native_text_renderer() -> Unit {
  @engine_core.set_native_cluster_measurer(None)
  @engine_core.set_native_glyph_rasterizer(
    Some(fn(cluster, font_size, weight) {
      rasterize_glyph_native(cluster, font_size, weight)
    }),
  )
}

///|
/// Restore `@engine_core`'s built-in deterministic bitmap text renderer (for Headless tests).
pub fn clear_native_text_renderer() -> Unit {
  @engine_core.set_native_glyph_rasterizer(None)
  @engine_core.set_native_cluster_measurer(None)
  @engine_core.set_native_glyph_scale(1.0)
}

///|
/// Install the OS native text cluster measurer into `@engine_core`.
pub fn install_native_text_measurer() -> Unit {
  @engine_core.set_native_cluster_measurer(
    Some(fn(cluster, font_size, weight) {
      measure_cluster_native(cluster, font_size, weight)
    }),
  )
}

///|
/// Restore the deterministic cross-platform text measurer inside `@engine_core`.
pub fn clear_native_text_measurer() -> Unit {
  @engine_core.set_native_cluster_measurer(None)
}

///|
/// Read plain UTF-8 text from the OS native clipboard (falls back to static buffer when headless).
pub fn clipboard_get_native() -> String {
  let raw = c_clipboard_get_utf8()
  if raw.length() == 0 {
    ""
  } else {
    @utf8.decode_lossy(raw[:])
  }
}

///|
/// Write plain UTF-8 text to the OS native clipboard.
pub fn clipboard_set_native(text : String) -> Unit {
  let _ = c_clipboard_set_utf8(@utf8.encode(text))
}

///|
/// Connect `@ui_protocol`'s clipboard hooks to the OS native clipboard backend.
pub fn install_native_clipboard() -> Unit {
  @ui_protocol.set_clipboard_backend(fn() { clipboard_get_native() }, fn(text) {
    clipboard_set_native(text)
  })
}

///|
/// Disconnect the OS native clipboard backend (restoring deterministic in-memory clipboard).
pub fn clear_native_clipboard() -> Unit {
  @ui_protocol.clear_clipboard_backend()
}

///|
/// Safe native OS window shell presenting `engine_core` scenes via hardware GPU 2D
/// (with automatic CPU software rasterizer fallback) and routing input/IME events.
pub struct NativeWindow {
  raw : RawWindow
  gpu_compiler : @engine_core.GpuSceneCompiler
  mut last_pointer_x : Float
  mut last_pointer_y : Float
}

///|
/// Create a native window shell (interactive or headless test mode).
/// Automatically probes hardware GPU 2D APIs according to `config.renderer` and falls back
/// cleanly to the CPU software rasterizer when GPU acceleration is unavailable.
pub fn NativeWindow::create(
  config~ : WindowConfig = WindowConfig::default(),
) -> NativeWindow {
  let raw = c_win_create(
    @utf8.encode(config.title),
    config.width,
    config.height,
    config.headless,
    config.renderer.to_c_tag(),
  )
  {
    raw,
    gpu_compiler: @engine_core.GpuSceneCompiler::new(),
    last_pointer_x: 0.0,
    last_pointer_y: 0.0,
  }
}

///|
/// Return whether this window is currently rendering via a hardware GPU 2D backend.
pub fn NativeWindow::is_gpu_accelerated(self : NativeWindow) -> Bool {
  c_win_render_backend_id(self.raw) != 0
}

///|
/// Query detailed runtime diagnostics for the active GPU/CPU renderer and glyph atlas.
pub fn NativeWindow::renderer_info(self : NativeWindow) -> RendererInfo {
  let id = c_win_render_backend_id(self.raw)
  let backend = active_backend_from_c_id(id)
  let backend_name = @utf8.decode_lossy(c_win_render_backend_name(self.raw)[:])
  let gpu_adapter = @utf8.decode_lossy(c_win_gpu_adapter_name(self.raw)[:])
  let fallback_reason = @utf8.decode_lossy(c_win_fallback_reason(self.raw)[:])
  {
    backend,
    backend_name,
    gpu_adapter,
    is_gpu_accelerated: id != 0,
    fallback_reason,
    atlas_width: self.gpu_compiler.atlas_width,
    atlas_height: self.gpu_compiler.atlas_height,
    atlas_glyph_count: self.gpu_compiler.atlas_glyph_count(),
    last_quad_count: c_win_last_quad_count(self.raw),
    last_frame_ms: c_win_last_frame_ms(self.raw),
  }
}

///|
/// Force an active GPU window to tear down its GPU context and switch immediately to
/// the CPU software rasterizer fallback (also used to verify mid-flight fallback).
pub fn NativeWindow::force_cpu_fallback(
  self : NativeWindow,
  reason~ : String = "manually switched to CPU software rasterizer",
) -> Unit {
  c_win_force_cpu_fallback(self.raw, @utf8.encode(reason))
  self.gpu_compiler.reset_atlas()
}

///|
fn NativeWindow::sync_damage_rects(
  self : NativeWindow,
  batch : @engine_core.GpuFrameBatch,
) -> Unit {
  if batch.is_full_damage {
    c_win_gpu_set_damage_rects(self.raw, Bytes::make(0, b'\x00'), 0, 1)
  } else {
    let dcount = if batch.damage_rects.length() > 8 {
      8
    } else {
      batch.damage_rects.length()
    }
    let dbytes = FixedArray::make(dcount * 16, b'\x00')
    for i in 0..<dcount {
      let r = batch.damage_rects[i]
      let vals = [r.x, r.y, r.width, r.height]
      for k in 0..<4 {
        let u = vals[k].reinterpret_as_uint()
        let off = i * 16 + k * 4
        dbytes[off] = (u & 0xFFU).to_byte()
        dbytes[off + 1] = ((u >> 8) & 0xFFU).to_byte()
        dbytes[off + 2] = ((u >> 16) & 0xFFU).to_byte()
        dbytes[off + 3] = ((u >> 24) & 0xFFU).to_byte()
      }
    }
    c_win_gpu_set_damage_rects(self.raw, Bytes::from_array(dbytes), dcount, 0)
  }
}

///|
/// Render and present `app`'s current frame using the active backend:
/// - In GPU 2D mode: compiles the flat `DisplayList` into instanced SDF/glyph quads, uploads
///   only newly seen glyphs to the R8 GPU Glyph Atlas, and draws in a single instanced call.
/// - In CPU fallback mode (or if GPU rendering fails mid-flight): compiles the same flat
///   `GpuFrameBatch` (with `buffer_age=1` dirty-tile tracking) and dispatches it to the
///   multithreaded C tile CPU rasterizer (`cpu_raster.c`), falling back to `app.render_framebuffer`
///   if native rasterization ever fails.
pub fn NativeWindow::render_and_present(
  self : NativeWindow,
  app : @engine_core.HeadlessApp,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> Bool {
  if !self.is_open() {
    return false
  }
  if app.is_minimized() ||
    app.viewport_width() <= 0 ||
    app.viewport_height() <= 0 {
    return true
  }
  let ops = app.build_display_list()
  if self.is_gpu_accelerated() {
    let batch = self.gpu_compiler.compile(
      app.viewport_width(),
      app.viewport_height(),
      ops,
      bg~,
      scale_factor=app.scale_factor(),
    )
    let mut gpu_ok = true
    if batch.atlas_reset {
      gpu_ok = c_win_gpu_atlas_reset(
        self.raw,
        batch.atlas_width,
        batch.atlas_height,
      )
    }
    if gpu_ok {
      for up in batch.atlas_uploads {
        if !c_win_gpu_atlas_upload(
            self.raw,
            up.x,
            up.y,
            up.width,
            up.height,
            up.alpha,
          ) {
          gpu_ok = false
          break
        }
      }
    }
    if gpu_ok && batch.rgba_atlas_reset {
      gpu_ok = c_win_gpu_rgba_atlas_reset(
        self.raw,
        batch.rgba_atlas_width,
        batch.rgba_atlas_height,
      )
    }
    if gpu_ok {
      for up in batch.rgba_atlas_uploads {
        if !c_win_gpu_rgba_atlas_upload(
            self.raw,
            up.x,
            up.y,
            up.width,
            up.height,
            up.rgba,
          ) {
          gpu_ok = false
          break
        }
      }
    }
    if gpu_ok {
      self.sync_damage_rects(batch)
      let bg_r = Float::from_int(batch.bg.r.to_int()) / (255.0 : Float)
      let bg_g = Float::from_int(batch.bg.g.to_int()) / (255.0 : Float)
      let bg_b = Float::from_int(batch.bg.b.to_int()) / (255.0 : Float)
      let bg_a = Float::from_int(batch.bg.a.to_int()) / (255.0 : Float)
      if c_win_gpu_render_quads(
          self.raw,
          batch.phys_width,
          batch.phys_height,
          bg_r,
          bg_g,
          bg_b,
          bg_a,
          batch.quad_bytes,
          batch.quad_count,
        ) {
        return true
      }
    }
    // GPU path failed at runtime (e.g. device lost / surface error): reset atlas and
    // immediately complete this frame on the CPU software rasterizer with zero blank frames.
    self.gpu_compiler.reset_atlas()
  }
  let cpu_batch = self.gpu_compiler.compile(
    app.viewport_width(),
    app.viewport_height(),
    ops,
    bg~,
    scale_factor=app.scale_factor(),
    buffer_age=1,
  )
  let mut cpu_ok = true
  if cpu_batch.atlas_reset {
    cpu_ok = c_win_cpu_atlas_reset(
      self.raw,
      cpu_batch.atlas_width,
      cpu_batch.atlas_height,
    )
  }
  if cpu_ok {
    for up in cpu_batch.atlas_uploads {
      if !c_win_cpu_atlas_upload(
          self.raw,
          up.x,
          up.y,
          up.width,
          up.height,
          up.alpha,
        ) {
        cpu_ok = false
        break
      }
    }
  }
  if cpu_ok && cpu_batch.rgba_atlas_reset {
    cpu_ok = c_win_cpu_rgba_atlas_reset(
      self.raw,
      cpu_batch.rgba_atlas_width,
      cpu_batch.rgba_atlas_height,
    )
  }
  if cpu_ok {
    for up in cpu_batch.rgba_atlas_uploads {
      if !c_win_cpu_rgba_atlas_upload(
          self.raw,
          up.x,
          up.y,
          up.width,
          up.height,
          up.rgba,
        ) {
        cpu_ok = false
        break
      }
    }
  }
  if cpu_ok {
    self.sync_damage_rects(cpu_batch)
    let bg_r = Float::from_int(cpu_batch.bg.r.to_int()) / (255.0 : Float)
    let bg_g = Float::from_int(cpu_batch.bg.g.to_int()) / (255.0 : Float)
    let bg_b = Float::from_int(cpu_batch.bg.b.to_int()) / (255.0 : Float)
    let bg_a = Float::from_int(cpu_batch.bg.a.to_int()) / (255.0 : Float)
    if c_win_cpu_render_quads(
        self.raw,
        cpu_batch.phys_width,
        cpu_batch.phys_height,
        bg_r,
        bg_g,
        bg_b,
        bg_a,
        cpu_batch.quad_bytes,
        cpu_batch.quad_count,
      ) {
      return true
    }
  }
  self.present_framebuffer(app.render_framebuffer(bg~))
}

///|
/// Explicitly close the OS window and release its native resources immediately.
pub fn NativeWindow::close(self : NativeWindow) -> Unit {
  c_win_close(self.raw)
}

///|
/// Return true while the native window remains open.
pub fn NativeWindow::is_open(self : NativeWindow) -> Bool {
  c_win_is_open(self.raw)
}

///|
/// Return the active display HiDPI scale factor for this window (e.g. `1.0`, `1.25`, `1.5`, `2.0`).
pub fn NativeWindow::scale_factor(self : NativeWindow) -> Double {
  c_win_scale_factor(self.raw).to_double()
}

///|
/// Present an `engine_core.Framebuffer` directly into the native window surface (reusing BGRA buffer).
pub fn NativeWindow::present_framebuffer(
  self : NativeWindow,
  fb : @engine_core.Framebuffer,
) -> Bool {
  c_win_present_rgba(self.raw, fb.raw_pixels(), fb.width(), fb.height())
}

///|
/// Read back the active window surface as an RGBA8 `Framebuffer` directly from the framework:
/// - In GPU 2D mode: reads back from the live GPU pipeline (D3D11 Staging Texture / OpenGL `glReadPixels`).
/// - In CPU fallback mode: reads back the last presented software RGBA surface.
/// Ideal for automated GPU-vs-CPU pixel-parity tests and AI Agent visual inspection.
pub fn NativeWindow::capture_framebuffer(
  self : NativeWindow,
) -> @engine_core.Framebuffer? {
  let raw = c_win_capture_rgba(self.raw)
  if raw.length() < 8 {
    return None
  }
  let width = read_u32_le_bytes(raw, 0).reinterpret_as_int()
  let height = read_u32_le_bytes(raw, 4).reinterpret_as_int()
  let pixel_len = width * height * 4
  if width <= 0 || height <= 0 || raw.length() < 8 + pixel_len {
    return None
  }
  let pixels = FixedArray::make(pixel_len, b'\x00')
  for i in 0..<pixel_len {
    pixels[i] = raw[8 + i]
  }
  Some(@engine_core.Framebuffer::from_rgba_pixels(width, height, pixels))
}

///|
/// Read back the active window surface (GPU or CPU) and encode it directly to standard PNG bytes.
pub fn NativeWindow::capture_png_bytes(self : NativeWindow) -> Bytes? {
  match self.capture_framebuffer() {
    Some(fb) => Some(@engine_core.encode_png(fb))
    None => None
  }
}

///|
/// Write raw PNG (or binary) bytes directly to `path` on disk.
pub fn write_png_file(path : String, png_bytes : Bytes) -> Bool {
  c_win_write_file(@utf8.encode(path), png_bytes)
}

///|
/// Read raw bytes from `path` on disk (returns empty `Bytes` if missing/unreadable).
pub fn read_file_bytes(path : String) -> Bytes {
  c_win_read_file(@utf8.encode(path))
}

///|
/// Read a UTF-8 text file from `path` on disk (returns `None` when empty or invalid UTF-8).
pub fn read_utf8_file(path : String) -> String? {
  let bytes = read_file_bytes(path)
  if bytes.length() == 0 {
    return None
  }
  let decoded = @utf8.decode(bytes) catch { _ => return None }
  Some(decoded)
}

///|
/// Total number of frames successfully presented through this window.
pub fn NativeWindow::present_count(self : NativeWindow) -> Int32 {
  c_win_present_count(self.raw)
}

///|
/// Current allocated capacity in bytes of the reusable native BGRA presentation buffer.
pub fn NativeWindow::bgra_capacity(self : NativeWindow) -> Int32 {
  c_win_bgra_capacity(self.raw)
}

///|
/// Inform the OS IME subsystem of the focused caret rectangle for candidate popup anchoring.
pub fn NativeWindow::set_ime_candidate_rect(
  self : NativeWindow,
  rect : @engine_core.Rect,
) -> Unit {
  c_win_set_ime_rect(self.raw, rect.x, rect.y, rect.width, rect.height)
}

///|
fn push_u32_le(buf : Array[Byte], v : UInt32) -> Unit {
  buf.push((v & 0xFFU).to_byte())
  buf.push(((v >> 8) & 0xFFU).to_byte())
  buf.push(((v >> 16) & 0xFFU).to_byte())
  buf.push(((v >> 24) & 0xFFU).to_byte())
}

///|
fn push_u16_le(buf : Array[Byte], v : Int32) -> Unit {
  let clamped = if v < 0 { 0 } else if v > 65535 { 65535 } else { v }
  buf.push((clamped & 0xFF).to_byte())
  buf.push(((clamped >> 8) & 0xFF).to_byte())
}

///|
fn pack_a11y_nodes_binary(tree : @engine_core.A11yTreeSnapshot) -> Bytes {
  let parent_map : Map[UInt32, UInt32] = Map([])
  for n in tree.nodes {
    for cid in n.children {
      parent_map[cid.value] = n.id.value
    }
  }
  let buf : Array[Byte] = Array(capacity=tree.nodes.length() * 64)
  for n in tree.nodes {
    let pid = parent_map.get(n.id.value).unwrap_or(0U)
    let role_bytes = @utf8.encode(@engine_core.a11y_role_name(n.role))
    let label_bytes = @utf8.encode(n.label)
    let is_secret = (n.state_bits & @ui_protocol.A11Y_STATE_SECRET) != 0U
    let safe_value = if is_secret && n.value.length() > 0 {
      "[redacted]"
    } else {
      n.value
    }
    let value_bytes = @utf8.encode(safe_value)
    push_u32_le(buf, n.id.value)
    push_u32_le(buf, pid)
    push_u32_le(buf, n.bounds.x.reinterpret_as_uint())
    push_u32_le(buf, n.bounds.y.reinterpret_as_uint())
    push_u32_le(buf, n.bounds.width.reinterpret_as_uint())
    push_u32_le(buf, n.bounds.height.reinterpret_as_uint())
    push_u32_le(buf, n.state_bits)
    push_u16_le(buf, role_bytes.length())
    push_u16_le(buf, label_bytes.length())
    push_u16_le(buf, value_bytes.length())
    for i in 0..<role_bytes.length() {
      buf.push(role_bytes[i])
    }
    for i in 0..<label_bytes.length() {
      buf.push(label_bytes[i])
    }
    for i in 0..<value_bytes.length() {
      buf.push(value_bytes[i])
    }
  }
  Bytes::from_array(buf)
}

///|
/// Push an incremental accessibility semantic tree delta from `app` to the OS native
/// accessibility provider bridge (Windows UIA COM / optional `accesskit_c` / Linux AT-SPI /
/// macOS NSAccessibility / Headless mirror) and trigger any pending live-region announcements.
pub fn NativeWindow::sync_a11y(
  self : NativeWindow,
  app : @engine_core.HeadlessApp,
) -> @engine_core.A11yTreeUpdate {
  let update = app.a11y_flush_update()
  if !update.is_empty() {
    let tree = app.a11y_tree()
    let focus_id = match update.focus_id {
      Some(fid) => fid.value
      None => 0U
    }
    let packed = pack_a11y_nodes_binary(tree)
    let _ = c_win_a11y_sync_nodes(
      self.raw,
      packed,
      tree.nodes.length(),
      tree.root_id.value,
      focus_id,
    )
    let total_nodes = tree.nodes.length()
    let json_bytes = @utf8.encode(update.to_accesskit_json())
    let _ = c_win_a11y_push_update(
      self.raw,
      json_bytes,
      total_nodes,
      focus_id,
      update.focus_changed,
    )
    for entry in update.live_announcements {
      let (msg, assertive) = entry
      self.a11y_announce(msg, assertive~)
    }
  }
  update
}

///|
/// Query runtime diagnostics for the window's native accessibility provider bridge.
pub fn NativeWindow::a11y_info(self : NativeWindow) -> A11yBridgeInfo {
  {
    backend_name: @utf8.decode_lossy(c_win_a11y_backend_name(self.raw)[:]),
    active_clients: c_win_a11y_active_clients(self.raw),
    accesskit_c_available: c_win_a11y_accesskit_available(self.raw),
    provider_ready: c_win_a11y_provider_ready(self.raw),
    provider_queries: c_win_a11y_provider_queries(self.raw),
    synced_nodes: c_win_a11y_synced_nodes(self.raw),
    update_count: c_win_a11y_update_count(self.raw),
    announcement_count: c_win_a11y_announcement_count(self.raw),
    last_announcement: @utf8.decode_lossy(
      c_win_a11y_last_announcement(self.raw)[:],
    ),
  }
}

///|
/// Query the native C accessibility provider mirror for the currently focused node's
/// formatted screen-reader summary (`#<id> [<role>] "<label>" value="<value>"`).
pub fn NativeWindow::a11y_focused_provider_summary(
  self : NativeWindow,
) -> String {
  @utf8.decode_lossy(c_win_a11y_focused_summary(self.raw)[:])
}

///|
/// Hit-test the native C accessibility provider mirror at logical point `(x, y)`
/// and return the matching `NodeId` (or `None`).
pub fn NativeWindow::a11y_hit_test_provider(
  self : NativeWindow,
  x : Float,
  y : Float,
) -> @ui_protocol.NodeId? {
  let id = c_win_a11y_hit_test(self.raw, x, y)
  if id == 0U {
    None
  } else {
    Some(@ui_protocol.NodeId::new(id))
  }
}

///|
/// Emit an explicit screen reader live-region announcement through the native A11y bridge.
pub fn NativeWindow::a11y_announce(
  self : NativeWindow,
  message : String,
  assertive~ : Bool = false,
) -> Unit {
  c_win_a11y_announce(self.raw, @utf8.encode(message), assertive)
}

///|
/// Return the latest AccessKit-compatible incremental update JSON synced to the native A11y bridge.
pub fn NativeWindow::a11y_last_json(self : NativeWindow) -> String {
  let raw = c_win_a11y_last_json(self.raw)
  if raw.length() == 0 {
    ""
  } else {
    @utf8.decode_lossy(raw[:])
  }
}

///|
/// Enqueue an OS assistive-technology `A11yAction` through the thread-safe native C loopback queue
/// and trigger `wake()` so the GUI main thread drains and dispatches it safely.
pub fn NativeWindow::inject_a11y_action(
  self : NativeWindow,
  node_id : @ui_protocol.NodeId,
  action : @ui_protocol.A11yAction,
) -> Unit {
  let (kind, payload) = match action {
    @ui_protocol.A11yAction::Click => (1, "")
    @ui_protocol.A11yAction::Focus => (2, "")
    @ui_protocol.A11yAction::SetValue(value~) => (3, value)
    @ui_protocol.A11yAction::ScrollIntoView => (4, "")
    @ui_protocol.A11yAction::Expand => (5, "")
    @ui_protocol.A11yAction::Collapse => (6, "")
    _ => (0, "")
  }
  if kind != 0 {
    c_win_a11y_inject_action(
      self.raw,
      node_id.value,
      kind,
      @utf8.encode(payload),
    )
  }
}

///|
/// Poll one pending OS assistive-technology action from the thread-safe C loopback queue.
pub fn NativeWindow::poll_a11y_action(
  self : NativeWindow,
) -> (@ui_protocol.NodeId, @ui_protocol.A11yAction)? {
  let raw = c_win_a11y_poll_action(self.raw)
  if raw.length() < 8 {
    return None
  }
  let nid = @ui_protocol.NodeId::new(read_u32_le_bytes(raw, 0))
  let kind = read_u32_le_bytes(raw, 4).reinterpret_as_int()
  let text = if raw.length() > 8 { @utf8.decode_lossy(raw[8:]) } else { "" }
  match kind {
    1 => Some((nid, @ui_protocol.A11yAction::Click))
    2 => Some((nid, @ui_protocol.A11yAction::Focus))
    3 => Some((nid, @ui_protocol.A11yAction::SetValue(value=text)))
    4 => Some((nid, @ui_protocol.A11yAction::ScrollIntoView))
    5 => Some((nid, @ui_protocol.A11yAction::Expand))
    6 => Some((nid, @ui_protocol.A11yAction::Collapse))
    _ => None
  }
}

///|
fn NativeWindow::drain_a11y_actions(
  self : NativeWindow,
  app : @engine_core.HeadlessApp,
) -> Bool {
  let mut any = false
  while true {
    match self.poll_a11y_action() {
      None => break
      Some((nid, act)) => {
        let _ = app.dispatch_a11y_action(nid, act)
        any = true
      }
    }
  }
  any
}

///|
/// Inject a synthetic `WindowEvent` into the native window event queue (useful for deterministic tests).
pub fn NativeWindow::inject_event(
  self : NativeWindow,
  event : WindowEvent,
) -> Unit {
  let empty = Bytes::make(0, b'\x00')
  match event {
    Close => c_win_inject_event(self.raw, 1, 0.0, 0.0, 0U, 0, empty)
    Resize(width~, height~) =>
      c_win_inject_event(
        self.raw,
        2,
        Float::from_int(width),
        Float::from_int(height),
        0U,
        0,
        empty,
      )
    PointerDown(x~, y~, modifiers~) =>
      c_win_inject_event(self.raw, 3, x, y, 0U, modifiers.to_int(), empty)
    PointerUp(x~, y~, modifiers~) =>
      c_win_inject_event(self.raw, 4, x, y, 0U, modifiers.to_int(), empty)
    PointerMove(x~, y~, modifiers~) =>
      c_win_inject_event(self.raw, 5, x, y, 0U, modifiers.to_int(), empty)
    Scroll(dx~, dy~, modifiers~) =>
      c_win_inject_event(self.raw, 6, dx, dy, 0U, modifiers.to_int(), empty)
    KeyDown(key_code~, modifiers~) =>
      c_win_inject_event(
        self.raw,
        7,
        0.0,
        0.0,
        key_code,
        modifiers.to_int(),
        empty,
      )
    KeyUp(key_code~, modifiers~) =>
      c_win_inject_event(
        self.raw,
        8,
        0.0,
        0.0,
        key_code,
        modifiers.to_int(),
        empty,
      )
    TextInput(content~) =>
      c_win_inject_event(self.raw, 9, 0.0, 0.0, 0U, 0, @utf8.encode(content))
    ImePreedit(preedit~) =>
      c_win_inject_event(self.raw, 10, 0.0, 0.0, 0U, 0, @utf8.encode(preedit))
    ImeCommit(content~) =>
      c_win_inject_event(self.raw, 11, 0.0, 0.0, 0U, 0, @utf8.encode(content))
    ImeEnd => c_win_inject_event(self.raw, 12, 0.0, 0.0, 0U, 0, empty)
    ThemeChanged(dark~) =>
      c_win_inject_event(
        self.raw,
        13,
        0.0,
        0.0,
        if dark {
          1U
        } else {
          0U
        },
        0,
        empty,
      )
  }
}

///|
fn read_u32_le_bytes(b : Bytes, off : Int32) -> UInt32 {
  b[off].to_uint() |
  (b[off + 1].to_uint() << 8) |
  (b[off + 2].to_uint() << 16) |
  (b[off + 3].to_uint() << 24)
}

///|
fn read_f32_le_bytes(b : Bytes, off : Int32) -> Float {
  Float::reinterpret_from_uint(read_u32_le_bytes(b, off))
}

///|
/// Poll a single queued OS `WindowEvent`, returning `None` when the queue is drained.
pub fn NativeWindow::poll_event(self : NativeWindow) -> WindowEvent? {
  let raw = c_win_poll_event(self.raw)
  if raw.length() < 20 {
    return None
  }
  let kind = read_u32_le_bytes(raw, 0).reinterpret_as_int()
  let a = read_f32_le_bytes(raw, 4)
  let b = read_f32_le_bytes(raw, 8)
  let code = read_u32_le_bytes(raw, 12)
  let mods = read_u32_le_bytes(raw, 16).reinterpret_as_int().to_byte()
  let text = if raw.length() > 20 { @utf8.decode_lossy(raw[20:]) } else { "" }
  match kind {
    1 => Some(WindowEvent::Close)
    2 => Some(WindowEvent::Resize(width=a.to_int(), height=b.to_int()))
    3 => Some(WindowEvent::PointerDown(x=a, y=b, modifiers=mods))
    4 => Some(WindowEvent::PointerUp(x=a, y=b, modifiers=mods))
    5 => Some(WindowEvent::PointerMove(x=a, y=b, modifiers=mods))
    6 => Some(WindowEvent::Scroll(dx=a, dy=b, modifiers=mods))
    7 => Some(WindowEvent::KeyDown(key_code=code, modifiers=mods))
    8 => Some(WindowEvent::KeyUp(key_code=code, modifiers=mods))
    9 => Some(WindowEvent::TextInput(content=text))
    10 => Some(WindowEvent::ImePreedit(preedit=text))
    11 => Some(WindowEvent::ImeCommit(content=text))
    12 => Some(WindowEvent::ImeEnd)
    13 => Some(WindowEvent::ThemeChanged(dark=code != 0U))
    _ => None
  }
}

///|
/// Query the host operating system's current Dark/Light UI preference.
/// - Windows: reads `HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize\AppsUseLightTheme`.
/// - Linux: inspects `GTK_THEME`, `~/.config/gtk-4.0/settings.ini`, `gtk-3.0/settings.ini`, and `kdeglobals`.
/// Returns `true` when the OS prefers dark mode, `false` for light mode.
pub fn system_prefers_dark_theme() -> Bool {
  c_sys_prefers_dark_theme() != 0
}

///|
/// Synchronize the native OS window title bar appearance (e.g. Win32 DWM immersive dark mode)
/// with the application's active dark/light theme.
pub fn NativeWindow::set_dark_titlebar(
  self : NativeWindow,
  dark : Bool,
) -> Unit {
  c_win_set_dark_titlebar(self.raw, if dark { 1 } else { 0 })
}

///|
/// Sleep efficiently until an OS window message or cross-thread `wake()` arrives,
/// or until `timeout_ms` elapses (0% idle CPU).
pub fn NativeWindow::wait_events(
  self : NativeWindow,
  timeout_ms~ : Int32 = 16,
) -> Unit {
  c_win_wait_events(self.raw, timeout_ms)
}

///|
/// Cross-thread safe wake primitive (Win32 `SetEvent`/`PostMessage`, Linux `eventfd`, macOS self-pipe)
/// that immediately unblocks `wait_events` so background C I/O threads can schedule main-thread drain
/// without ever touching MoonBit heap objects.
pub fn NativeWindow::wake(self : NativeWindow) -> Unit {
  c_win_wake(self.raw)
}

///|
/// Return the underlying OS wake handle (`HANDLE` on Windows, `eventfd` on Linux, pipe fd on macOS)
/// suitable for passing to pure-C background I/O threads (e.g. `local_ipc::IpcServer`).
pub fn NativeWindow::wake_os_handle(self : NativeWindow) -> Int64 {
  c_win_wake_os_handle(self.raw)
}

///|
/// Return total number of explicit `wake()` signals dispatched on this window.
pub fn NativeWindow::wake_count(self : NativeWindow) -> Int32 {
  c_win_wake_count(self.raw)
}

///|
/// Handle Dev Inspector live style tweak shortcuts (`Alt+[`/`]`: radius, `Alt+-`/`=`: padding,
/// `Alt+,`/`.`: gap, `Alt+C`: copy MoonBit `Style::of([...])` snippet to clipboard).
fn handle_inspector_tweak_key(
  app : @engine_core.HeadlessApp,
  key_code : UInt32,
  modifiers : Byte,
) -> Bool {
  let cfg = app.inspector_config()
  if !cfg.enabled {
    return false
  }
  if (modifiers.to_int() & @ui_protocol.KEY_MOD_ALT.to_int()) == 0 {
    return false
  }
  let sid = match cfg.selected_node {
    Some(id) => id
    None => return false
  }
  let lstyle = app
    .arena()
    .layout_style_of(sid)
    .unwrap_or(@ui_protocol.LayoutStyle::empty())
  let vstyle = app
    .arena()
    .visual_style_of(sid)
    .unwrap_or(@ui_protocol.VisualStyle::empty())
  // Key codes: '[' = 91/0xDB, ']' = 93/0xDD, '-' = 45/0xBD, '=' = 61/0xBB, ',' = 44/0xBC, '.' = 46/0xBE, 'C' = 67
  if key_code == 93U || key_code == 0xDDU {
    let cur = vstyle.radius.unwrap_or(0.0)
    let _ = app.inspector_tweak_style(id=sid, radius=cur + (2.0 : Float))
    true
  } else if key_code == 91U || key_code == 0xDBU {
    let cur = vstyle.radius.unwrap_or(0.0)
    let _ = app.inspector_tweak_style(id=sid, radius=cur - (2.0 : Float))
    true
  } else if key_code == 61U || key_code == 0xBBU {
    let p = lstyle.padding.unwrap_or(@ui_protocol.Edge::all(0.0))
    let _ = app.inspector_tweak_style(
      id=sid,
      padding=@ui_protocol.Edge::all(p.top + (2.0 : Float)),
    )
    true
  } else if key_code == 45U || key_code == 0xBDU {
    let p = lstyle.padding.unwrap_or(@ui_protocol.Edge::all(0.0))
    let next = if p.top > (2.0 : Float) {
      p.top - (2.0 : Float)
    } else {
      (0.0 : Float)
    }
    let _ = app.inspector_tweak_style(
      id=sid,
      padding=@ui_protocol.Edge::all(next),
    )
    true
  } else if key_code == 46U || key_code == 0xBEU {
    let cur = lstyle.gap.unwrap_or(0.0)
    let _ = app.inspector_tweak_style(id=sid, gap=cur + (2.0 : Float))
    true
  } else if key_code == 44U || key_code == 0xBCU {
    let cur = lstyle.gap.unwrap_or(0.0)
    let _ = app.inspector_tweak_style(id=sid, gap=cur - (2.0 : Float))
    true
  } else if key_code == @ui_protocol.KEY_C {
    if app.inspector_export_style(id=sid) is Some(snippet) {
      clipboard_set_native(snippet)
      println("[kaguya inspector] copied Style::of snippet:\n\{snippet}")
    }
    true
  } else {
    false
  }
}

///|
/// Run an event-driven interactive desktop loop until the user closes the window.
/// Wakes immediately on OS input or cross-thread `wake()` signals (0% idle CPU),
/// executes optional `on_external_tasks` synchronously on the main thread,
/// and paces active animations at ~120Hz.
pub fn NativeWindow::run_loop(
  self : NativeWindow,
  app : @engine_core.HeadlessApp,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
  bg_provider~ : (() -> @ui_protocol.Color)? = None,
  idle_wait_ms~ : Int32 = -1,
  on_external_tasks~ : () -> Bool = fn() { false },
  on_theme_change~ : (Bool) -> Unit = fn(_) {  },
) -> Unit {
  let resolve_bg = fn() -> @ui_protocol.Color {
    match bg_provider {
      Some(f) => f()
      None => bg
    }
  }
  app.set_scale_factor(self.scale_factor())
  app.advance(ms=0.0)
  let _ = self.render_and_present(app, bg=resolve_bg())
  @ui_reactive.set_ui_wake_hook(Some(fn() { self.wake() }))
  while self.is_open() {
    let wait_ms = if app.active_animation_count() > 0 ||
      @ui_reactive.has_pending_ui_tasks() {
      8
    } else {
      idle_wait_ms
    }
    self.wait_events(timeout_ms=wait_ms)
    let mut keep_running = true
    let mut had_event = @ui_reactive.drain_ui_tasks() > 0
    if on_external_tasks() {
      had_event = true
    }
    let cur_scale = self.scale_factor()
    if cur_scale != app.scale_factor() {
      app.set_scale_factor(cur_scale)
      had_event = true
    }
    while true {
      match self.poll_event() {
        None => break
        Some(WindowEvent::Close) => {
          self.close()
          keep_running = false
        }
        Some(WindowEvent::Resize(width~, height~)) => {
          had_event = true
          app.resize(width, height)
        }
        Some(WindowEvent::PointerDown(x~, y~, modifiers~)) => {
          had_event = true
          self.last_pointer_x = x
          self.last_pointer_y = y
          if app.error_overlay() is Some(err) {
            if app.hit_test_error_overlay(x, y) is Some(act) {
              if act == @engine_core.ErrorOverlayAction::CopyAiContext {
                clipboard_set_native(err.format_ai_context())
              }
            }
          } else if app.inspector_config().enabled &&
            app.inspector_hit_test_rewind(x, y) is Some(_) {
            ()
          } else if app.inspector_config().enabled &&
            (modifiers.to_int() & @ui_protocol.KEY_MOD_ALT.to_int()) != 0 {
            let _ = app.inspect_pick(x, y)
          } else {
            let captured = app.pointer_down(x, y)
            if !captured {
              let _ = app.click(x, y)
            }
          }
        }
        Some(WindowEvent::PointerUp(x~, y~, ..)) => {
          self.last_pointer_x = x
          self.last_pointer_y = y
          if app.pointer_up(x, y) {
            had_event = true
          }
        }
        Some(WindowEvent::PointerMove(x~, y~, ..)) => {
          self.last_pointer_x = x
          self.last_pointer_y = y
          if app.pointer_move(x, y) {
            had_event = true
          }
          if app.inspector_config().enabled {
            had_event = true
            let _ = app.inspect_hover(x, y)
          }
        }
        Some(WindowEvent::Scroll(dx~, dy~, ..)) => {
          had_event = true
          let _ = app.scroll(self.last_pointer_x, self.last_pointer_y, dx, dy)
        }
        Some(WindowEvent::KeyDown(key_code~, modifiers~)) => {
          had_event = true
          let mods_i = modifiers.to_int()
          let is_inspector_shortcut = key_code == @ui_protocol.KEY_F12 ||
            (
              key_code == 73U &&
              (mods_i & @ui_protocol.KEY_MOD_SHIFT.to_int()) != 0 &&
              (
                (mods_i & @ui_protocol.KEY_MOD_CTRL.to_int()) != 0 ||
                (mods_i & @ui_protocol.KEY_MOD_META.to_int()) != 0
              )
            )
          if app.error_overlay() is Some(err) &&
            app.handle_error_overlay_key(key_code) is Some(act) {
            if act == @engine_core.ErrorOverlayAction::CopyAiContext {
              clipboard_set_native(err.format_ai_context())
            }
          } else if is_inspector_shortcut {
            let _ = app.toggle_inspector()
          } else if handle_inspector_tweak_key(app, key_code, modifiers) {
            ()
          } else {
            let handled = app.press_key(key_code, modifiers~)
            if !handled && key_code == @ui_protocol.KEY_TAB {
              if (modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()) != 0 {
                let _ = app.focus_prev()
              } else {
                let _ = app.focus_next()
              }
            }
          }
        }
        Some(WindowEvent::TextInput(content~)) => {
          had_event = true
          let _ = app.type_text(content)
        }
        Some(WindowEvent::ImePreedit(preedit~)) => {
          had_event = true
          if app.ime_preedit(preedit) is Some(comp) {
            self.set_ime_candidate_rect(comp.candidate_rect)
          }
        }
        Some(WindowEvent::ImeCommit(content~)) => {
          had_event = true
          let _ = app.ime_commit(content)
        }
        Some(WindowEvent::ImeEnd) => {
          had_event = true
          app.ime_cancel()
        }
        Some(WindowEvent::ThemeChanged(dark~)) => {
          had_event = true
          on_theme_change(dark)
        }
        Some(WindowEvent::KeyUp(..)) => ()
      }
    }
    if !keep_running {
      break
    }
    if self.drain_a11y_actions(app) {
      had_event = true
    }
    if had_event || app.active_animation_count() > 0 {
      let dt = if app.active_animation_count() > 0 { 8.333 } else { 16.666 }
      app.advance(ms=dt)
      if app.ime_composition() is Some(comp) {
        self.set_ime_candidate_rect(comp.candidate_rect)
      }
      let _ = self.sync_a11y(app)
      let _ = self.render_and_present(app, bg=resolve_bg())
    }
  }
  @ui_reactive.set_ui_wake_hook(None)
}

///|
/// Drain all pending native OS events into `app`, sync OS IME candidate box placement,
/// step the frame clock, and render/present the frame (GPU 2D with automatic CPU fallback).
/// Returns `false` once the window has been closed.
pub fn NativeWindow::pump_frame(
  self : NativeWindow,
  app : @engine_core.HeadlessApp,
  dt_ms~ : Double = 16.666,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> Bool {
  if !self.is_open() {
    return false
  }
  let mut keep_running = true
  while true {
    match self.poll_event() {
      None => break
      Some(WindowEvent::Close) => {
        self.close()
        keep_running = false
      }
      Some(WindowEvent::Resize(width~, height~)) => app.resize(width, height)
      Some(WindowEvent::PointerDown(x~, y~, modifiers~)) => {
        self.last_pointer_x = x
        self.last_pointer_y = y
        if app.inspector_config().enabled &&
          (modifiers.to_int() & @ui_protocol.KEY_MOD_ALT.to_int()) != 0 {
          let _ = app.inspect_pick(x, y)
        } else {
          let captured = app.pointer_down(x, y)
          if !captured {
            let _ = app.click(x, y)
          }
        }
      }
      Some(WindowEvent::PointerUp(x~, y~, ..)) => {
        self.last_pointer_x = x
        self.last_pointer_y = y
        let _ = app.pointer_up(x, y)
      }
      Some(WindowEvent::PointerMove(x~, y~, ..)) => {
        self.last_pointer_x = x
        self.last_pointer_y = y
        let _ = app.pointer_move(x, y)
        if app.inspector_config().enabled {
          let _ = app.inspect_hover(x, y)
        }
      }
      Some(WindowEvent::Scroll(dx~, dy~, ..)) => {
        let _ = app.scroll(self.last_pointer_x, self.last_pointer_y, dx, dy)
      }
      Some(WindowEvent::KeyDown(key_code~, modifiers~)) =>
        if key_code == @ui_protocol.KEY_F12 {
          let _ = app.toggle_inspector()
        } else if handle_inspector_tweak_key(app, key_code, modifiers) {
          ()
        } else {
          let handled = app.press_key(key_code, modifiers~)
          if !handled && key_code == @ui_protocol.KEY_TAB {
            if (modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()) != 0 {
              let _ = app.focus_prev()
            } else {
              let _ = app.focus_next()
            }
          }
        }
      Some(WindowEvent::TextInput(content~)) => {
        let _ = app.type_text(content)
      }
      Some(WindowEvent::ImePreedit(preedit~)) =>
        if app.ime_preedit(preedit) is Some(comp) {
          self.set_ime_candidate_rect(comp.candidate_rect)
        }
      Some(WindowEvent::ImeCommit(content~)) => {
        let _ = app.ime_commit(content)
      }
      Some(WindowEvent::ImeEnd) => app.ime_cancel()
      Some(WindowEvent::ThemeChanged(..)) | Some(WindowEvent::KeyUp(..)) => ()
    }
  }
  if !keep_running {
    return false
  }
  let _ = @ui_reactive.drain_ui_tasks()
  let _ = self.drain_a11y_actions(app)
  app.advance(ms=dt_ms)
  if app.ime_composition() is Some(comp) {
    self.set_ime_candidate_rect(comp.candidate_rect)
  }
  let _ = self.sync_a11y(app)
  let _ = self.render_and_present(app, bg~)
  true
}

///|
/// High-level native desktop window entry point unifying `HeadlessApp` creation, declarative
/// direct mounting, native text & clipboard hooks, event-driven `wake()` loop, and external task drain.
pub fn run_window(
  app~ : () -> @ui_dsl.Node,
  title~ : String = "Kaguya",
  width~ : Int32 = 800,
  height~ : Int32 = 600,
  headless~ : Bool = false,
  renderer~ : RenderBackendPreference = RenderBackendPreference::Auto,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
  bg_provider~ : (() -> @ui_protocol.Color)? = None,
  idle_wait_ms~ : Int32 = -1,
  on_ready~ : (NativeWindow, @engine_core.HeadlessApp) -> Unit = fn(_w, _a) {
    ()
  },
  on_external_tasks~ : (NativeWindow, @engine_core.HeadlessApp) -> Bool = fn(
    _w,
    _a,
  ) {
    false
  },
  on_theme_change~ : (Bool) -> Unit = fn(_) {  },
  on_close~ : () -> Unit = fn() { () },
) -> Unit {
  install_native_text_renderer()
  install_native_clipboard()
  let engine = @engine_core.HeadlessApp::new(width~, height~)
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clear_batch_sink()
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
  let (_, scope) = @ui_reactive.with_scope(app)
  engine.advance()
  let win = NativeWindow::create(
    config=WindowConfig::default(title~, width~, height~, headless~, renderer~),
  )
  on_ready(win, engine)
  win.run_loop(
    engine,
    bg~,
    bg_provider~,
    idle_wait_ms~,
    on_external_tasks=fn() { on_external_tasks(win, engine) },
    on_theme_change~,
  )
  on_close()
  win.close()
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  clear_native_clipboard()
  clear_native_text_renderer()
}

///|
/// Render a compiled `@engine_core.GpuFrameBatch` directly through an offscreen Metal
/// `BGRA8Unorm` texture (no `NSWindow` required) and read back an RGBA8 `Framebuffer`.
/// Returns `None` on non-macOS hosts or when Metal hardware is unavailable.
pub fn metal_offscreen_render_batch(
  batch : @engine_core.GpuFrameBatch,
) -> @engine_core.Framebuffer? {
  if batch.phys_width <= 0 || batch.phys_height <= 0 {
    return None
  }
  let r8_w = if batch.atlas_width > 0 { batch.atlas_width } else { 1 }
  let r8_h = if batch.atlas_height > 0 { batch.atlas_height } else { 1 }
  let r8_buf = FixedArray::make(r8_w * r8_h, b'\x00')
  for up in batch.atlas_uploads {
    for dy in 0..<up.height {
      for dx in 0..<up.width {
        let sx = up.x + dx
        let sy = up.y + dy
        if sx >= 0 && sx < r8_w && sy >= 0 && sy < r8_h {
          let src_i = dy * up.width + dx
          if src_i < up.alpha.length() {
            r8_buf[sy * r8_w + sx] = up.alpha[src_i]
          }
        }
      }
    }
  }
  let rgba_w = if batch.rgba_atlas_width > 0 {
    batch.rgba_atlas_width
  } else {
    1
  }
  let rgba_h = if batch.rgba_atlas_height > 0 {
    batch.rgba_atlas_height
  } else {
    1
  }
  let rgba_buf = FixedArray::make(rgba_w * rgba_h * 4, b'\x00')
  for up in batch.rgba_atlas_uploads {
    for dy in 0..<up.height {
      for dx in 0..<up.width {
        let sx = up.x + dx
        let sy = up.y + dy
        if sx >= 0 && sx < rgba_w && sy >= 0 && sy < rgba_h {
          let src_off = (dy * up.width + dx) * 4
          let dst_off = (sy * rgba_w + sx) * 4
          if src_off + 3 < up.rgba.length() {
            rgba_buf[dst_off + 0] = up.rgba[src_off + 0]
            rgba_buf[dst_off + 1] = up.rgba[src_off + 1]
            rgba_buf[dst_off + 2] = up.rgba[src_off + 2]
            rgba_buf[dst_off + 3] = up.rgba[src_off + 3]
          }
        }
      }
    }
  }
  let bg_r = Float::from_int(batch.bg.r.to_int()) / (255.0 : Float)
  let bg_g = Float::from_int(batch.bg.g.to_int()) / (255.0 : Float)
  let bg_b = Float::from_int(batch.bg.b.to_int()) / (255.0 : Float)
  let bg_a = Float::from_int(batch.bg.a.to_int()) / (255.0 : Float)
  let out = c_metal_offscreen_render_rgba(
    batch.phys_width,
    batch.phys_height,
    bg_r,
    bg_g,
    bg_b,
    bg_a,
    r8_w,
    r8_h,
    Bytes::from_array(r8_buf),
    rgba_w,
    rgba_h,
    Bytes::from_array(rgba_buf),
    batch.quad_bytes,
    batch.quad_count,
  )
  let expected = batch.phys_width * batch.phys_height * 4
  if out.length() < expected {
    return None
  }
  let pixels = FixedArray::make(expected, b'\x00')
  for i in 0..<expected {
    pixels[i] = out[i]
  }
  Some(
    @engine_core.Framebuffer::from_rgba_pixels(
      batch.phys_width,
      batch.phys_height,
      pixels,
    ),
  )
}

///|
/// Return a high-resolution monotonic timestamp in milliseconds (`QueryPerformanceCounter` on Windows,
/// `CLOCK_MONOTONIC` on Linux/macOS), suitable for frame-time benchmarking and pacing.
pub fn monotonic_ms() -> Double {
  c_monotonic_ms()
}

///|
/// Enable or disable vertical synchronization (VSync) on the window's GPU presentation backend
/// (defaults to enabled; disable for uncapped throughput benchmarking).
pub fn NativeWindow::set_vsync(self : NativeWindow, enabled : Bool) -> Unit {
  c_win_set_vsync(self.raw, if enabled { 1 } else { 0 })
}

///|
/// Return current process resident set size (RSS) in bytes (`GetProcessMemoryInfo` on Windows,
/// `mach_task_basic_info` on macOS, `0` elsewhere).
pub fn process_resident_memory_bytes() -> UInt64 {
  c_process_resident_memory_bytes()
}
