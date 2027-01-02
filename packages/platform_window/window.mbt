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
/// Frameless / custom titlebar style for native desktop windows.
#derive(Eq, Debug)
pub(all) enum TitleBarStyle {
  /// Standard OS titlebar chrome.
  Native
  /// Full-bleed frameless window; application draws its own titlebar and caption buttons.
  Hidden
  /// Frameless full-size content view preserving macOS traffic lights on the left (`titlebar_inset_left`).
  HiddenInset
}

///|
fn TitleBarStyle::to_c_tag(self : TitleBarStyle) -> Int32 {
  match self {
    Native => 0
    Hidden => 1
    HiddenInset => 2
  }
}

///|
/// OS-native compositor window backdrop material (zero-shader lightweight option where supported).
#derive(Eq, Debug)
pub(all) enum WindowBackdrop {
  None
  Mica
  Acrylic
  Vibrancy
}

///|
fn WindowBackdrop::to_c_tag(self : WindowBackdrop) -> Int32 {
  match self {
    None => 0
    Mica => 1
    Acrylic => 2
    Vibrancy => 3
  }
}

///|
/// Frameless window outer corner and focus-aware border chrome style.
/// Enabled by default (`System`) for frameless windows to match Windows 11 rounded corners
/// (~8px) and focus-aware accent border; set `None` to opt out or `Custom(...)` to customize.
#derive(Eq, Debug)
pub(all) enum WindowFrameStyle {
  /// OS-native Win11 rounded corners (~8px) and system accent focus border (muted gray when unfocused).
  System
  /// Disable rounded corners and focus border (square borderless window).
  None
  /// Custom corner radius and explicit focused/unfocused border colors.
  Custom(
    radius~ : Float,
    focused_border~ : @ui_protocol.Color,
    unfocused_border~ : @ui_protocol.Color,
  )
}

///|
fn color_to_rgb24(c : @ui_protocol.Color) -> UInt32 {
  (c.r.to_uint() << 16) | (c.g.to_uint() << 8) | c.b.to_uint()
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
  /// Native vs frameless titlebar chrome (`Native` by default).
  title_bar_style : TitleBarStyle
  /// Whether the window surface allows transparent compositing (`false` by default).
  transparent : Bool
  /// Optional OS compositor backdrop material (`None` by default).
  window_backdrop : WindowBackdrop
  /// Outer corner rounding & focus-aware border style for frameless windows (`System` by default).
  window_frame : WindowFrameStyle
}

///|
/// Construct default window configuration (`800x600`, interactive, automatic GPU detection + CPU fallback).
pub fn WindowConfig::default(
  title~ : String = "Kaguya",
  width~ : Int32 = 800,
  height~ : Int32 = 600,
  headless~ : Bool = false,
  renderer~ : RenderBackendPreference = RenderBackendPreference::Auto,
  title_bar_style~ : TitleBarStyle = TitleBarStyle::Native,
  transparent~ : Bool = false,
  window_backdrop~ : WindowBackdrop = WindowBackdrop::None,
  window_frame~ : WindowFrameStyle = WindowFrameStyle::System,
) -> WindowConfig {
  {
    title,
    width,
    height,
    headless,
    renderer,
    title_bar_style,
    transparent,
    window_backdrop,
    window_frame,
  }
}

///|
/// Structured event emitted by the OS window shell.
#derive(Eq, Debug)
pub(all) enum WindowEvent {
  Close
  Resize(width~ : Int32, height~ : Int32)
  PointerDown(x~ : Float, y~ : Float, button~ : Byte, modifiers~ : Byte)
  PointerUp(x~ : Float, y~ : Float, button~ : Byte, modifiers~ : Byte)
  PointerMove(x~ : Float, y~ : Float, modifiers~ : Byte)
  Scroll(dx~ : Float, dy~ : Float, modifiers~ : Byte)
  KeyDown(key_code~ : UInt32, modifiers~ : Byte)
  KeyUp(key_code~ : UInt32, modifiers~ : Byte)
  TextInput(content~ : String)
  ImePreedit(preedit~ : String)
  ImeCommit(content~ : String)
  ImeEnd
  ThemeChanged(dark~ : Bool)
  FocusChanged(focused~ : Bool)
  FileDrop(paths~ : Array[String], x~ : Float, y~ : Float)
  FileDragOver(x~ : Float, y~ : Float)
  FileDragLeave
}

///|
extern "c" fn c_sys_prefers_dark_theme() -> Int32 = "kaguya_sys_prefers_dark_theme"

///|
extern "c" fn c_sys_accent_color() -> UInt32 = "kaguya_sys_accent_color"

///|
#borrow(win)
extern "c" fn c_win_is_focused(win : RawWindow) -> Int32 = "kaguya_win_is_focused"

///|
#borrow(win)
extern "c" fn c_win_set_frame_style(
  win : RawWindow,
  mode : Int32,
  radius : Float,
  focused_rgb : UInt32,
  unfocused_rgb : UInt32,
) -> Unit = "kaguya_win_set_frame_style"

///|
#borrow(win)
extern "c" fn c_win_set_dark_titlebar(win : RawWindow, dark : Int32) -> Unit = "kaguya_win_set_dark_titlebar"

///|
extern "c" fn c_backend_name() -> Bytes = "kaguya_win_backend_name"

///|
#borrow(title_utf8)
extern "c" fn c_win_create_ex(
  title_utf8 : Bytes,
  width : Int32,
  height : Int32,
  headless : Bool,
  render_pref : Int32,
  title_bar_style : Int32,
  transparent : Bool,
  window_backdrop : Int32,
) -> RawWindow = "kaguya_win_create_ex"

///|
#borrow(win, packed)
extern "c" fn c_win_set_hit_regions(
  win : RawWindow,
  packed : Bytes,
  count : Int32,
) -> Unit = "kaguya_win_set_hit_regions"

///|
#borrow(win)
extern "c" fn c_win_minimize(win : RawWindow) -> Unit = "kaguya_win_minimize"

///|
#borrow(win)
extern "c" fn c_win_toggle_maximize(win : RawWindow) -> Unit = "kaguya_win_toggle_maximize"

///|
#borrow(win)
extern "c" fn c_win_start_drag(win : RawWindow) -> Unit = "kaguya_win_start_drag"

///|
#borrow(win)
extern "c" fn c_win_set_backdrop(win : RawWindow, backdrop : Int32) -> Unit = "kaguya_win_set_backdrop"

///|
#borrow(win)
extern "c" fn c_win_set_effect_quality(
  win : RawWindow,
  quality : Int32,
) -> Unit = "kaguya_win_set_effect_quality"

///|
#borrow(win)
extern "c" fn c_win_set_cursor(win : RawWindow, icon : Int32) -> Unit = "kaguya_win_set_cursor"

///|
#borrow(win)
extern "c" fn c_win_get_cursor(win : RawWindow) -> Int32 = "kaguya_win_get_cursor"

///|
#borrow(app_name_utf8, log_dir_utf8)
extern "c" fn c_crash_install(
  app_name_utf8 : Bytes,
  log_dir_utf8 : Bytes,
  show_dialog : Int32,
) -> Unit = "kaguya_crash_install"

///|
#borrow(msg_utf8)
extern "c" fn c_crash_record_breadcrumb(msg_utf8 : Bytes) -> Unit = "kaguya_crash_record_breadcrumb"

///|
extern "c" fn c_crash_set_gui_dialog(enabled : Int32) -> Unit = "kaguya_crash_set_gui_dialog"

///|
extern "c" fn c_crash_log_dir() -> Bytes = "kaguya_crash_log_dir"

///|
extern "c" fn c_crash_is_installed() -> Int32 = "kaguya_crash_is_installed"

///|
extern "c" fn c_crash_dump_breadcrumbs() -> Bytes = "kaguya_crash_dump_breadcrumbs"

///|
#borrow(win)
extern "c" fn c_win_is_maximized(win : RawWindow) -> Int32 = "kaguya_win_is_maximized"

///|
#borrow(win)
extern "c" fn c_win_is_fullscreen(win : RawWindow) -> Int32 = "kaguya_win_is_fullscreen"

///|
#borrow(win)
extern "c" fn c_win_titlebar_inset_left(win : RawWindow) -> Float = "kaguya_win_titlebar_inset_left"

///|
#borrow(win)
extern "c" fn c_win_titlebar_height(win : RawWindow) -> Float = "kaguya_win_titlebar_height"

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
  monospace : Int32,
) -> Float = "kaguya_text_measure_cluster_native"

///|
#borrow(cluster_utf8)
extern "c" fn c_rasterize_glyph_native(
  cluster_utf8 : Bytes,
  font_size : Float,
  weight : Int32,
  monospace : Int32,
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
  monospace~ : Bool = false,
) -> Float {
  c_measure_cluster_native(
    @utf8.encode(cluster),
    font_size,
    weight.to_u16().to_int(),
    if monospace {
      1
    } else {
      0
    },
  )
}

///|
/// Rasterize a single grapheme cluster via the OS native font rasterizer into an
/// 8-bit anti-aliased grayscale coverage bitmap (`None` when unavailable on this host).
pub fn rasterize_glyph_native(
  cluster : String,
  font_size : Float,
  weight : @ui_protocol.FontWeight,
  monospace~ : Bool = false,
) -> @engine_core.RasterizedGlyph? {
  let raw = c_rasterize_glyph_native(
    @utf8.encode(cluster),
    font_size,
    weight.to_u16().to_int(),
    if monospace {
      1
    } else {
      0
    },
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
  @engine_core.set_native_cluster_measurer_ex(None)
  @engine_core.set_native_glyph_rasterizer_ex(
    Some(fn(cluster, font_size, weight, monospace) {
      rasterize_glyph_native(cluster, font_size, weight, monospace~)
    }),
  )
}

///|
/// Restore `@engine_core`'s built-in deterministic bitmap text renderer (for Headless tests).
pub fn clear_native_text_renderer() -> Unit {
  @engine_core.set_native_glyph_rasterizer_ex(None)
  @engine_core.set_native_cluster_measurer_ex(None)
  @engine_core.set_native_glyph_scale(1.0)
}

///|
/// Install the OS native text cluster measurer into `@engine_core`.
pub fn install_native_text_measurer() -> Unit {
  @engine_core.set_native_cluster_measurer_ex(
    Some(fn(cluster, font_size, weight, monospace) {
      measure_cluster_native(cluster, font_size, weight, monospace~)
    }),
  )
}

///|
/// Restore the deterministic cross-platform text measurer inside `@engine_core`.
pub fn clear_native_text_measurer() -> Unit {
  @engine_core.set_native_cluster_measurer_ex(None)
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
/// Install the cross-platform native crash collector (Windows SEH/MiniDump + POSIX signal handler)
/// with a zero-allocation breadcrumb ring buffer and optional GUI crash dialog.
pub fn install_crash_handler(
  app_name~ : String = "kaguya",
  log_dir~ : String = "",
  show_dialog~ : Bool = true,
) -> Unit {
  c_crash_install(
    @utf8.encode(app_name),
    @utf8.encode(log_dir),
    if show_dialog {
      1
    } else {
      0
    },
  )
}

///|
/// Append a diagnostic breadcrumb message into the lock-free crash handler ring buffer.
pub fn record_crash_breadcrumb(message : String) -> Unit {
  c_crash_record_breadcrumb(@utf8.encode(message))
}

///|
/// Enable or disable the native GUI crash dialog shown when a fatal crash occurs.
pub fn set_crash_gui_dialog(enabled : Bool) -> Unit {
  c_crash_set_gui_dialog(if enabled { 1 } else { 0 })
}

///|
/// Return the directory path where native crash reports and minidumps are written.
pub fn crash_log_dir() -> String {
  let raw = c_crash_log_dir()
  if raw.length() == 0 {
    ""
  } else {
    @utf8.decode_lossy(raw[:])
  }
}

///|
/// Return whether the native crash handler has been installed in this process.
pub fn is_crash_handler_installed() -> Bool {
  c_crash_is_installed() != 0
}

///|
/// Return all currently buffered crash breadcrumbs joined by newlines.
pub fn dump_crash_breadcrumbs() -> String {
  let raw = c_crash_dump_breadcrumbs()
  if raw.length() == 0 {
    ""
  } else {
    @utf8.decode_lossy(raw[:])
  }
}

///|
fn cursor_icon_from_int(v : Int32) -> @ui_protocol.CursorIcon {
  match v {
    0 => @ui_protocol.CursorIcon::Auto
    1 => @ui_protocol.CursorIcon::Default
    2 => @ui_protocol.CursorIcon::Pointer
    3 => @ui_protocol.CursorIcon::Text
    4 => @ui_protocol.CursorIcon::Grab
    5 => @ui_protocol.CursorIcon::Grabbing
    6 => @ui_protocol.CursorIcon::NotAllowed
    7 => @ui_protocol.CursorIcon::Move
    8 => @ui_protocol.CursorIcon::Crosshair
    9 => @ui_protocol.CursorIcon::EwResize
    10 => @ui_protocol.CursorIcon::NsResize
    11 => @ui_protocol.CursorIcon::Wait
    _ => @ui_protocol.CursorIcon::Default
  }
}

///|
/// Safe native OS window shell presenting `engine_core` scenes via hardware GPU 2D
/// (with automatic CPU software rasterizer fallback) and routing input/IME events.
pub struct NativeWindow {
  raw : RawWindow
  gpu_compiler : @engine_core.GpuSceneCompiler
  headless : Bool
  title_bar_style : TitleBarStyle
  mut window_frame : WindowFrameStyle
  mut last_pointer_x : Float
  mut last_pointer_y : Float
  mut last_cursor : @ui_protocol.CursorIcon
  mut last_hit_region_epoch : Int32
  mut vsync_enabled : Bool
  priv is_linux_backend : Bool
  priv mut last_damage_was_full : Bool
}

///|
/// Create a native window shell (interactive or headless test mode).
/// Automatically probes hardware GPU 2D APIs according to `config.renderer` and falls back
/// cleanly to the CPU software rasterizer when GPU acceleration is unavailable.
pub fn NativeWindow::create(
  config~ : WindowConfig = WindowConfig::default(),
) -> NativeWindow {
  let raw = c_win_create_ex(
    @utf8.encode(config.title),
    config.width,
    config.height,
    config.headless,
    config.renderer.to_c_tag(),
    config.title_bar_style.to_c_tag(),
    config.transparent,
    config.window_backdrop.to_c_tag(),
  )
  let bid = c_win_render_backend_id(raw)
  if bid == 1 || bid == 2 || bid == 3 || bid == 4 {
    @engine_core.set_gpu_custom_effects_active(true)
  }
  let win : NativeWindow = {
    raw,
    gpu_compiler: @engine_core.GpuSceneCompiler::new(),
    headless: config.headless,
    title_bar_style: config.title_bar_style,
    window_frame: config.window_frame,
    last_pointer_x: 0.0,
    last_pointer_y: 0.0,
    last_cursor: @ui_protocol.CursorIcon::Default,
    last_hit_region_epoch: -1,
    vsync_enabled: true,
    is_linux_backend: platform_backend_name().has_prefix("linux-"),
    last_damage_was_full: false,
  }
  win.set_window_frame(config.window_frame)
  win
}

///|
/// Update the active OS mouse cursor icon (deduplicated against the last applied icon).
pub fn NativeWindow::set_cursor(
  self : NativeWindow,
  icon : @ui_protocol.CursorIcon,
) -> Unit {
  let normalized = match icon {
    @ui_protocol.CursorIcon::Auto => @ui_protocol.CursorIcon::Default
    other => other
  }
  if self.last_cursor == normalized {
    return
  }
  self.last_cursor = normalized
  c_win_set_cursor(self.raw, normalized.to_int())
}

///|
/// Return the currently active OS mouse cursor icon reported by the native window shell.
pub fn NativeWindow::current_cursor(
  self : NativeWindow,
) -> @ui_protocol.CursorIcon {
  let raw_code = c_win_get_cursor(self.raw)
  if raw_code == 0 {
    @ui_protocol.CursorIcon::Default
  } else {
    cursor_icon_from_int(raw_code)
  }
}

///|
/// Update the frameless window corner rounding & focus-aware border chrome style.
pub fn NativeWindow::set_window_frame(
  self : NativeWindow,
  style : WindowFrameStyle,
) -> Unit {
  self.window_frame = style
  match style {
    WindowFrameStyle::System =>
      c_win_set_frame_style(self.raw, 0, 8.0, 0x007C7CF8U, 0x004B4B52U)
    WindowFrameStyle::None => c_win_set_frame_style(self.raw, 1, 0.0, 0U, 0U)
    WindowFrameStyle::Custom(radius~, focused_border~, unfocused_border~) =>
      c_win_set_frame_style(
        self.raw,
        2,
        radius,
        color_to_rgb24(focused_border),
        color_to_rgb24(unfocused_border),
      )
  }
}

///|
/// Return true when this native window currently holds OS focus/activation.
pub fn NativeWindow::is_focused(self : NativeWindow) -> Bool {
  c_win_is_focused(self.raw) != 0
}

///|
/// Minimize this native window.
pub fn NativeWindow::minimize(self : NativeWindow) -> Unit {
  c_win_minimize(self.raw)
}

///|
/// Toggle between maximized and restored states.
pub fn NativeWindow::toggle_maximize(self : NativeWindow) -> Unit {
  c_win_toggle_maximize(self.raw)
}

///|
/// Begin an OS-native interactive window drag (used by frameless drag regions).
pub fn NativeWindow::start_drag(self : NativeWindow) -> Unit {
  c_win_start_drag(self.raw)
}

///|
/// Update the OS compositor backdrop material (`None`, `Mica`, `Acrylic`, `Vibrancy`).
pub fn NativeWindow::set_window_backdrop(
  self : NativeWindow,
  backdrop : WindowBackdrop,
) -> Unit {
  c_win_set_backdrop(self.raw, backdrop.to_c_tag())
}

///|
/// Override the GPU/CPU visual effect quality tier (`Auto`, `Full`, `Reduced`, `Minimal`).
pub fn NativeWindow::set_effect_quality(
  self : NativeWindow,
  quality : @ui_protocol.EffectQuality,
) -> Unit {
  let tier = match quality {
    Auto | Full => 0
    Reduced => 1
    Minimal => 2
  }
  c_win_set_effect_quality(self.raw, tier)
}

///|
/// Query current OS window chrome metrics (titlebar safe-area insets and maximize/fullscreen flags).
pub fn NativeWindow::window_metrics(
  self : NativeWindow,
) -> @ui_protocol.WindowMetrics {
  {
    titlebar_inset_left: c_win_titlebar_inset_left(self.raw),
    titlebar_height: c_win_titlebar_height(self.raw),
    is_maximized: c_win_is_maximized(self.raw) != 0,
    is_fullscreen: c_win_is_fullscreen(self.raw) != 0,
  }
}

///|
/// Synchronize flattened frameless drag & caption control regions from `app` to the OS window shell
/// so Win32 `WM_NCHITTEST` (including Win11 Snap Layout `HTMAXBUTTON`) runs synchronously with zero GC callbacks.
pub fn NativeWindow::sync_window_hit_regions(
  self : NativeWindow,
  app : @engine_core.HeadlessApp,
) -> Unit {
  let regions = app.window_hit_regions()
  let n = regions.length()
  if n == 0 {
    c_win_set_hit_regions(self.raw, Bytes::make(0, b'\x00'), 0)
    return
  }
  let buf = FixedArray::make(n * 20, b'\x00')
  for i in 0..<n {
    let r = regions[i]
    let kind : Int32 = match r.control {
      Minimize => 3
      Maximize => 4
      Close => 5
      None =>
        match r.region {
          Drag => 1
          NoDrag => 2
          Inherit => 0
        }
    }
    let vals : Array[UInt32] = [
      r.rect.x.reinterpret_as_uint(),
      r.rect.y.reinterpret_as_uint(),
      r.rect.width.reinterpret_as_uint(),
      r.rect.height.reinterpret_as_uint(),
      kind.reinterpret_as_uint(),
    ]
    for k in 0..<5 {
      let u = vals[k]
      let off = i * 20 + k * 4
      buf[off] = (u & 0xFFU).to_byte()
      buf[off + 1] = ((u >> 8) & 0xFFU).to_byte()
      buf[off + 2] = ((u >> 16) & 0xFFU).to_byte()
      buf[off + 3] = ((u >> 24) & 0xFFU).to_byte()
    }
  }
  c_win_set_hit_regions(self.raw, Bytes::from_array(buf), n)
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
  let bid = c_win_render_backend_id(self.raw)
  if bid == 1 || bid == 2 || bid == 3 || bid == 4 {
    @engine_core.set_gpu_custom_effects_active(false)
  }
  record_crash_breadcrumb("renderer:cpu_fallback \{reason}")
  c_win_force_cpu_fallback(self.raw, @utf8.encode(reason))
  self.gpu_compiler.reset_atlas()
}

///|
let empty_damage_bytes : Bytes = Bytes::make(0, b'\x00')

///|
fn NativeWindow::sync_damage_rects(
  self : NativeWindow,
  batch : @engine_core.GpuFrameBatch,
) -> Unit {
  if batch.is_full_damage {
    if !self.last_damage_was_full {
      c_win_gpu_set_damage_rects(self.raw, empty_damage_bytes, 0, 1)
      self.last_damage_was_full = true
    }
  } else {
    self.last_damage_was_full = false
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
  let cur_hit_epoch = app.arena().hit_region_epoch()
  if cur_hit_epoch != self.last_hit_region_epoch {
    self.last_hit_region_epoch = cur_hit_epoch
    self.sync_window_hit_regions(app)
  }
  c_win_set_effect_quality(self.raw, app.resolved_effect_quality_tier())
  let ops = app.build_display_list()
  if !self.headless &&
    self.title_bar_style != TitleBarStyle::Native &&
    c_win_is_maximized(self.raw) == 0 &&
    self.window_frame != WindowFrameStyle::None &&
    self.is_linux_backend {
    let (frame_radius, frame_color) : (Float, @ui_protocol.Color) = match
      self.window_frame {
      WindowFrameStyle::System =>
        (
          (8.0 : Float),
          if self.is_focused() {
            system_accent_color()
          } else {
            @ui_protocol.Color::hex(0x4B4B52U)
          },
        )
      WindowFrameStyle::Custom(radius~, focused_border~, unfocused_border~) =>
        (
          radius,
          if self.is_focused() {
            focused_border
          } else {
            unfocused_border
          },
        )
      WindowFrameStyle::None =>
        ((0.0 : Float), @ui_protocol.Color::rgba(0, 0, 0, 0))
    }
    ops.push(
      @engine_core.DisplayOp::StrokeRoundedRect(
        rect={
          x: 0.0,
          y: 0.0,
          width: Float::from_int(app.viewport_width()),
          height: Float::from_int(app.viewport_height()),
        },
        radius=frame_radius,
        width=1.0,
        color=frame_color,
        opacity=1.0,
      ),
    )
  }
  if self.is_gpu_accelerated() {
    let batch = self.gpu_compiler.compile(
      app.viewport_width(),
      app.viewport_height(),
      ops,
      bg~,
      scale_factor=app.scale_factor(),
      buffer_age=0,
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
      for sup in batch.streaming_uploads {
        if !c_win_gpu_streaming_upload(
            self.raw,
            sup.surface_id,
            sup.width,
            sup.height,
            sup.rgba,
          ) {
          gpu_ok = false
          break
        }
      }
    }
    if gpu_ok {
      let bid = c_win_render_backend_id(self.raw)
      let use_glsl = bid == 2 || bid == 3 || bid == 4
      for def in batch.custom_effect_defs {
        let ps_src = if use_glsl { def.glsl_ps } else { def.hlsl_ps }
        let upd_src = if use_glsl {
          def.glsl_update_ps
        } else {
          def.hlsl_update_ps
        }
        let _ = c_win_gpu_register_effect(
          self.raw,
          def.effect_id,
          @utf8.encode(ps_src),
          @utf8.encode(upd_src),
        )
      }
      for tex in batch.custom_effect_textures {
        let _ = c_win_gpu_upload_effect_texture(
          self.raw,
          tex.tex_id,
          tex.width,
          tex.height,
          tex.rgba,
          if tex.repeat {
            1
          } else {
            0
          },
        )
      }
      c_win_gpu_clear_custom_draws(self.raw)
      for draw in batch.custom_effect_draws {
        let _ = c_win_gpu_push_custom_draw(
          self.raw,
          pack_custom_effect_draw(draw),
        )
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
    record_crash_breadcrumb("renderer:cpu_fallback runtime_gpu_error")
    @engine_core.set_gpu_custom_effects_active(false)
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
    for sup in cpu_batch.streaming_uploads {
      if !c_win_cpu_streaming_upload(
          self.raw,
          sup.surface_id,
          sup.width,
          sup.height,
          sup.rgba,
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
  let bid = c_win_render_backend_id(self.raw)
  if bid == 1 || bid == 2 || bid == 3 || bid == 4 {
    @engine_core.set_gpu_custom_effects_active(false)
  }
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
    let tree = match app.last_a11y_snapshot() {
      Some(snap) => snap
      None => app.a11y_tree()
    }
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
    PointerDown(x~, y~, button~, modifiers~) =>
      c_win_inject_event(
        self.raw,
        3,
        x,
        y,
        button.to_uint(),
        modifiers.to_int(),
        empty,
      )
    PointerUp(x~, y~, button~, modifiers~) =>
      c_win_inject_event(
        self.raw,
        4,
        x,
        y,
        button.to_uint(),
        modifiers.to_int(),
        empty,
      )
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
    FocusChanged(focused~) =>
      c_win_inject_event(
        self.raw,
        14,
        0.0,
        0.0,
        if focused {
          1U
        } else {
          0U
        },
        0,
        empty,
      )
    FileDrop(paths~, x~, y~) => {
      let sb = StringBuilder(capacity=64)
      for i in 0..<paths.length() {
        if i > 0 {
          sb.write_char('\n')
        }
        sb.write_string(paths[i])
      }
      c_win_inject_event(
        self.raw,
        15,
        x,
        y,
        paths.length().reinterpret_as_uint(),
        0,
        @utf8.encode(sb.to_string()),
      )
    }
    FileDragOver(x~, y~) => c_win_inject_event(self.raw, 16, x, y, 0U, 0, empty)
    FileDragLeave => c_win_inject_event(self.raw, 17, 0.0, 0.0, 0U, 0, empty)
  }
}

///|
fn split_dropped_paths(raw : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder(capacity=64)
  for ch in raw {
    if ch == '\n' {
      let s = sb.to_string()
      sb.reset()
      if s.length() > 0 {
        out.push(s)
      }
    } else if ch != '\r' {
      sb.write_char(ch)
    }
  }
  let tail = sb.to_string()
  if tail.length() > 0 {
    out.push(tail)
  }
  out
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
    3 =>
      Some(
        WindowEvent::PointerDown(
          x=a,
          y=b,
          button=code.to_byte(),
          modifiers=mods,
        ),
      )
    4 =>
      Some(
        WindowEvent::PointerUp(x=a, y=b, button=code.to_byte(), modifiers=mods),
      )
    5 => Some(WindowEvent::PointerMove(x=a, y=b, modifiers=mods))
    6 => Some(WindowEvent::Scroll(dx=a, dy=b, modifiers=mods))
    7 => Some(WindowEvent::KeyDown(key_code=code, modifiers=mods))
    8 => Some(WindowEvent::KeyUp(key_code=code, modifiers=mods))
    9 => Some(WindowEvent::TextInput(content=text))
    10 => Some(WindowEvent::ImePreedit(preedit=text))
    11 => Some(WindowEvent::ImeCommit(content=text))
    12 => Some(WindowEvent::ImeEnd)
    13 => Some(WindowEvent::ThemeChanged(dark=code != 0U))
    14 => Some(WindowEvent::FocusChanged(focused=code != 0U))
    15 => Some(WindowEvent::FileDrop(paths=split_dropped_paths(text), x=a, y=b))
    16 => Some(WindowEvent::FileDragOver(x=a, y=b))
    17 => Some(WindowEvent::FileDragLeave)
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
/// Query the host operating system's UI accent color (e.g. Windows DWM `AccentColor` /
/// `ColorizationColor`, Linux KDE `kdeglobals` `AccentColor`, or default `#7C7CF8`).
pub fn system_accent_color() -> @ui_protocol.Color {
  @ui_protocol.Color::hex(c_sys_accent_color())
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
  on_resize~ : (Int32, Int32) -> Unit = fn(_, _) {  },
  on_key~ : (UInt32, Byte, Bool) -> Bool = fn(_, _, _) { false },
) -> Unit {
  let resolve_bg = fn() -> @ui_protocol.Color {
    match bg_provider {
      Some(f) => f()
      None => bg
    }
  }
  app.set_scale_factor(self.scale_factor())
  app.advance(ms=0.0)
  let init_bg = resolve_bg()
  let _ = self.render_and_present(app, bg=init_bg)
  let mut last_presented_bg = init_bg
  let mut last_presented_focused = self.is_focused()
  let mut last_presented_has_overlay = app.error_overlay() is Some(_)
  let mut last_presented_inspector = app.inspector_config().enabled
  let mut last_presented_insp_hover = app.inspector_config().hovered_node
  let mut last_presented_insp_sel = app.inspector_config().selected_node
  @ui_reactive.set_ui_wake_hook(Some(fn() { self.wake() }))
  let mut pressed_window_control : @ui_protocol.WindowControl = @ui_protocol.WindowControl::None
  let mut last_tick_ms = c_monotonic_ms()
  let mut last_blink_ms = last_tick_ms
  let mut last_ambient_ms = last_tick_ms
  let mut was_animating = app.active_animation_count() > 0 ||
    @ui_protocol.has_active_frame_timers()
  let mut prev_a11y_active = c_win_a11y_active_clients(self.raw)
  if prev_a11y_active {
    let _ = self.sync_a11y(app)
  }
  while self.is_open() {
    let hidden_or_empty = app.is_minimized() ||
      app.viewport_width() <= 0 ||
      app.viewport_height() <= 0
    let has_timers = @ui_protocol.has_active_frame_timers()
    let has_ui_tasks = @ui_reactive.has_pending_ui_tasks()
    let has_ambient = !hidden_or_empty && app.has_active_ambient_animations()
    let animating_now = app.active_animation_count() > 0 ||
      has_ui_tasks ||
      has_ambient ||
      has_timers
    let has_caret_blink = !hidden_or_empty && app.has_focused_editable_text()
    let wait_ms = if hidden_or_empty {
      if has_ui_tasks {
        16
      } else if has_timers {
        50
      } else {
        idle_wait_ms
      }
    } else if animating_now {
      if self.is_gpu_accelerated() && self.vsync_enabled {
        // DXGI/OpenGL swapchain Present(1, 0) already paces frames cleanly to hardware VSync.
        // Never pass timeout=1..16 to Win32 MsgWaitForMultipleObjects (default 15.625ms kernel tick
        // granularity would double frame time to ~32ms / 30fps and make 120Hz marquee/spinner stutter!).
        0
      } else {
        4
      }
    } else if has_caret_blink {
      120
    } else {
      idle_wait_ms
    }
    if wait_ms != 0 {
      self.wait_events(timeout_ms=wait_ms)
    }
    let mut keep_running = true
    let mut had_event = @ui_reactive.drain_ui_tasks() > 0
    let blink_now_ms = c_monotonic_ms()
    let blink_dt = blink_now_ms - last_blink_ms
    last_blink_ms = blink_now_ms
    if !hidden_or_empty && app.step_caret_blink(blink_dt) {
      had_event = true
    }
    let ambient_dt = blink_now_ms - last_ambient_ms
    last_ambient_ms = blink_now_ms
    if !hidden_or_empty && app.has_active_ambient_animations() {
      let clamped_amb_dt = if ambient_dt < 1.0 {
        1.0
      } else if ambient_dt > 50.0 {
        50.0
      } else {
        ambient_dt
      }
      if app.step_ambient_animations(clamped_amb_dt) > 0 {
        had_event = true
      }
    }
    if on_external_tasks() {
      had_event = true
    }
    let cur_scale = self.scale_factor()
    if cur_scale != app.scale_factor() {
      app.set_scale_factor(cur_scale)
      had_event = true
    }
    let mut pending_move : (Float, Float, Byte)? = None
    let flush_pending_move = fn() {
      if pending_move is Some((mx, my, mmods)) {
        pending_move = None
        self.last_pointer_x = mx
        self.last_pointer_y = my
        if app.pointer_move(mx, my, modifiers=mmods) ||
          app.active_animation_count() > 0 {
          had_event = true
        }
        self.set_cursor(app.resolved_cursor())
        if app.inspector_config().enabled {
          had_event = true
          let _ = app.inspect_hover(mx, my)
        }
      }
    }
    while true {
      match self.poll_event() {
        None => break
        Some(WindowEvent::PointerMove(x~, y~, modifiers~)) =>
          // Coalesce consecutive PointerMove events into a single dispatch per frame.
          pending_move = Some((x, y, modifiers))
        Some(WindowEvent::Close) => {
          flush_pending_move()
          self.close()
          keep_running = false
        }
        Some(WindowEvent::Resize(width~, height~)) => {
          flush_pending_move()
          had_event = true
          app.resize(width, height)
          record_crash_breadcrumb("window:resize \{width}x\{height}")
          on_resize(width, height)
          self.set_cursor(
            app.cursor_at(self.last_pointer_x, self.last_pointer_y),
          )
        }
        Some(WindowEvent::PointerDown(x~, y~, button~, modifiers~)) => {
          flush_pending_move()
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
            let (wreg, wctrl) = app.window_hit_at(x, y)
            if button == b'\x00' && wctrl != @ui_protocol.WindowControl::None {
              pressed_window_control = wctrl
              let _ = app.pointer_down(x, y, button~, modifiers~)
            } else if button == b'\x00' &&
              wreg == @ui_protocol.WindowRegion::Drag {
              pressed_window_control = @ui_protocol.WindowControl::None
              self.start_drag()
            } else {
              pressed_window_control = @ui_protocol.WindowControl::None
              let captured = app.pointer_down(x, y, button~, modifiers~)
              if !captured && button == b'\x00' {
                let _ = app.click(x, y)
              }
            }
          }
          self.set_cursor(app.resolved_cursor())
        }
        Some(WindowEvent::PointerUp(x~, y~, button~, modifiers~)) => {
          flush_pending_move()
          self.last_pointer_x = x
          self.last_pointer_y = y
          if app.pointer_up(x, y, button~, modifiers~) || !app.is_idle() {
            had_event = true
          }
          if button == b'\x00' &&
            pressed_window_control != @ui_protocol.WindowControl::None {
            had_event = true
            let started = pressed_window_control
            pressed_window_control = @ui_protocol.WindowControl::None
            let (_, release_ctrl) = app.window_hit_at(x, y)
            if release_ctrl == started {
              let _ = app.click(x, y)
              match started {
                Minimize => self.minimize()
                Maximize => self.toggle_maximize()
                Close => {
                  self.close()
                  keep_running = false
                }
                None => ()
              }
            }
          }
          self.set_cursor(app.resolved_cursor())
        }
        Some(WindowEvent::Scroll(dx~, dy~, ..)) => {
          flush_pending_move()
          had_event = true
          let _ = app.smooth_scroll(
            self.last_pointer_x,
            self.last_pointer_y,
            dx,
            dy,
          )
          self.set_cursor(
            app.cursor_at(self.last_pointer_x, self.last_pointer_y),
          )
        }
        Some(WindowEvent::KeyDown(key_code~, modifiers~)) => {
          flush_pending_move()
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
          } else if on_key(key_code, modifiers, true) {
            ()
          } else {
            let _ = app.press_key(key_code, modifiers~)
          }
        }
        Some(WindowEvent::TextInput(content~)) => {
          flush_pending_move()
          had_event = true
          let _ = app.type_text(content)
        }
        Some(WindowEvent::ImePreedit(preedit~)) => {
          flush_pending_move()
          had_event = true
          if app.ime_preedit(preedit) is Some(comp) {
            self.set_ime_candidate_rect(comp.candidate_rect)
          }
        }
        Some(WindowEvent::ImeCommit(content~)) => {
          flush_pending_move()
          had_event = true
          let _ = app.ime_commit(content)
        }
        Some(WindowEvent::ImeEnd) => {
          flush_pending_move()
          had_event = true
          app.ime_cancel()
        }
        Some(WindowEvent::ThemeChanged(dark~)) => {
          flush_pending_move()
          had_event = true
          on_theme_change(dark)
        }
        Some(WindowEvent::FocusChanged(..)) => had_event = true
        Some(WindowEvent::FileDragOver(x~, y~)) =>
          // Coalesce OS drag-over coordinates and drive hover feedback on dropzones.
          pending_move = Some((x, y, b'\x00'))
        Some(WindowEvent::FileDragLeave) => {
          flush_pending_move()
          if app.pointer_leave_window() {
            had_event = true
          }
        }
        Some(WindowEvent::FileDrop(paths~, x~, y~)) => {
          flush_pending_move()
          self.last_pointer_x = x
          self.last_pointer_y = y
          let _ = app.drop_files_at(x, y, paths)
          had_event = true
        }
        Some(WindowEvent::KeyUp(key_code~, modifiers~)) =>
          if on_key(key_code, modifiers, false) {
            had_event = true
          } else if app.release_key(key_code, modifiers~) {
            had_event = true
          }
      }
    }
    flush_pending_move()
    if !keep_running {
      break
    }
    if self.drain_a11y_actions(app) {
      had_event = true
    }
    let now_ms = c_monotonic_ms()
    let has_timers_after = @ui_protocol.has_active_frame_timers()
    let hidden_after = app.is_minimized() ||
      app.viewport_width() <= 0 ||
      app.viewport_height() <= 0
    let a11y_active = c_win_a11y_active_clients(self.raw)
    let a11y_just_attached = a11y_active && !prev_a11y_active
    prev_a11y_active = a11y_active
    if had_event ||
      (!hidden_after && (app.active_animation_count() > 0 || has_timers_after)) {
      let dt = if was_animating {
        let raw_dt = now_ms - last_tick_ms
        if raw_dt < 1.0 {
          1.0
        } else if raw_dt > 50.0 {
          50.0
        } else {
          raw_dt
        }
      } else {
        8.333
      }
      last_tick_ms = now_ms
      app.advance(ms=dt)
      was_animating = !hidden_after &&
        (
          app.active_animation_count() > 0 ||
          @ui_protocol.has_active_frame_timers()
        )
      if app.focused_ime_anchor_rect() is Some(ime_rect) {
        self.set_ime_candidate_rect(ime_rect)
      }
      // Only pay full A11y tree diff/JSON serialization cost when an OS assistive client is connected.
      if a11y_active {
        let _ = self.sync_a11y(app)
      }
      if !hidden_after {
        let cur_bg = resolve_bg()
        let cur_focused = self.is_focused()
        let cur_has_overlay = app.error_overlay() is Some(_)
        let icfg = app.inspector_config()
        let visual_env_changed = cur_bg != last_presented_bg ||
          cur_focused != last_presented_focused ||
          cur_has_overlay != last_presented_has_overlay ||
          icfg.enabled != last_presented_inspector ||
          icfg.hovered_node != last_presented_insp_hover ||
          icfg.selected_node != last_presented_insp_sel
        if !app.stats().idle_skipped || visual_env_changed {
          let _ = self.render_and_present(app, bg=cur_bg)
          last_presented_bg = cur_bg
          last_presented_focused = cur_focused
          last_presented_has_overlay = cur_has_overlay
          last_presented_inspector = icfg.enabled
          last_presented_insp_hover = icfg.hovered_node
          last_presented_insp_sel = icfg.selected_node
        }
      }
    } else if hidden_after && has_timers_after {
      let raw_dt = now_ms - last_tick_ms
      let dt = if raw_dt < 1.0 {
        1.0
      } else if raw_dt > 50.0 {
        50.0
      } else {
        raw_dt
      }
      last_tick_ms = now_ms
      app.advance(ms=dt)
      was_animating = false
      if a11y_just_attached {
        let _ = self.sync_a11y(app)
      }
    } else {
      last_tick_ms = now_ms
      was_animating = false
      if a11y_just_attached {
        let _ = self.sync_a11y(app)
      }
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
      Some(WindowEvent::Resize(width~, height~)) => {
        app.resize(width, height)
        self.set_cursor(app.cursor_at(self.last_pointer_x, self.last_pointer_y))
      }
      Some(WindowEvent::PointerDown(x~, y~, button~, modifiers~)) => {
        self.last_pointer_x = x
        self.last_pointer_y = y
        if app.inspector_config().enabled &&
          (modifiers.to_int() & @ui_protocol.KEY_MOD_ALT.to_int()) != 0 {
          let _ = app.inspect_pick(x, y)
        } else {
          let captured = app.pointer_down(x, y, button~, modifiers~)
          if !captured && button == b'\x00' {
            let _ = app.click(x, y)
          }
        }
        self.set_cursor(app.resolved_cursor())
      }
      Some(WindowEvent::PointerUp(x~, y~, button~, modifiers~)) => {
        self.last_pointer_x = x
        self.last_pointer_y = y
        let _ = app.pointer_up(x, y, button~, modifiers~)
        self.set_cursor(app.resolved_cursor())
      }
      Some(WindowEvent::PointerMove(x~, y~, modifiers~)) => {
        self.last_pointer_x = x
        self.last_pointer_y = y
        let _ = app.pointer_move(x, y, modifiers~)
        self.set_cursor(app.resolved_cursor())
        if app.inspector_config().enabled {
          let _ = app.inspect_hover(x, y)
        }
      }
      Some(WindowEvent::Scroll(dx~, dy~, ..)) => {
        let _ = app.scroll(self.last_pointer_x, self.last_pointer_y, dx, dy)
        self.set_cursor(app.cursor_at(self.last_pointer_x, self.last_pointer_y))
      }
      Some(WindowEvent::KeyDown(key_code~, modifiers~)) =>
        if key_code == @ui_protocol.KEY_F12 {
          let _ = app.toggle_inspector()
        } else if handle_inspector_tweak_key(app, key_code, modifiers) {
          ()
        } else {
          let _ = app.press_key(key_code, modifiers~)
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
      Some(WindowEvent::KeyUp(key_code~, modifiers~)) => {
        let _ = app.release_key(key_code, modifiers~)
      }
      Some(WindowEvent::ThemeChanged(..)) => ()
      Some(WindowEvent::FocusChanged(..)) => ()
      Some(WindowEvent::FileDragOver(x~, y~)) => {
        self.last_pointer_x = x
        self.last_pointer_y = y
        let _ = app.pointer_move(x, y)
      }
      Some(WindowEvent::FileDragLeave) => {
        let _ = app.pointer_leave_window()
      }
      Some(WindowEvent::FileDrop(paths~, x~, y~)) => {
        self.last_pointer_x = x
        self.last_pointer_y = y
        let _ = app.drop_files_at(x, y, paths)
      }
    }
  }
  if !keep_running {
    return false
  }
  let _ = @ui_reactive.drain_ui_tasks()
  let _ = self.drain_a11y_actions(app)
  app.advance(ms=dt_ms)
  if app.focused_ime_anchor_rect() is Some(ime_rect) {
    self.set_ime_candidate_rect(ime_rect)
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
  title_bar_style~ : TitleBarStyle = TitleBarStyle::Native,
  transparent~ : Bool = false,
  window_backdrop~ : WindowBackdrop = WindowBackdrop::None,
  window_frame~ : WindowFrameStyle = WindowFrameStyle::System,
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
  on_key~ : (UInt32, Byte, Bool) -> Bool = fn(_, _, _) { false },
  on_close~ : () -> Unit = fn() { () },
) -> Unit {
  if !is_crash_handler_installed() {
    install_crash_handler(app_name=title, show_dialog=!headless)
  }
  install_native_text_renderer()
  install_native_clipboard()
  install_native_wall_clock()
  let engine = @engine_core.HeadlessApp::new(width~, height~)
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clear_batch_sink()
  @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
  let win = NativeWindow::create(
    config=WindowConfig::default(
      title~,
      width~,
      height~,
      headless~,
      renderer~,
      title_bar_style~,
      transparent~,
      window_backdrop~,
      window_frame~,
    ),
  )
  record_crash_breadcrumb(
    "window:created renderer=\{win.renderer_info().backend_name} \{width}x\{height}",
  )
  win.set_window_frame(window_frame)
  // OPT-01: Sync OS HiDPI scale factor BEFORE initial mount & advance so first frame
  // shapes/rasterizes once at true HiDPI instead of 1.0x followed by full cache flush.
  engine.set_scale_factor(win.scale_factor())
  let metrics_sig = @ui_reactive.use_signal(win.window_metrics())
  let viewport_sig = @ui_reactive.use_signal(
    (Float::from_int(width), Float::from_int(height)),
  )
  let (_, scope) = @ui_reactive.with_scope(fn() {
    @ui_dsl.provide_viewport_size(viewport_sig, fn() {
      @ui_dsl.provide_window_metrics(metrics_sig, app)
    })
  })
  engine.advance()
  on_ready(win, engine)
  win.run_loop(
    engine,
    bg~,
    bg_provider~,
    idle_wait_ms~,
    on_external_tasks=fn() {
      let m = win.window_metrics()
      if m != metrics_sig.peek() {
        metrics_sig.set(m)
      }
      let vp = (
        Float::from_int(engine.viewport_width()),
        Float::from_int(engine.viewport_height()),
      )
      if vp != viewport_sig.peek() {
        viewport_sig.set(vp)
      }
      on_external_tasks(win, engine)
    },
    on_theme_change~,
    on_resize=fn(_w, _h) {
      let vp = (
        Float::from_int(engine.viewport_width()),
        Float::from_int(engine.viewport_height()),
      )
      if vp != viewport_sig.peek() {
        viewport_sig.set(vp)
      }
    },
    on_key~,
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
  self.vsync_enabled = enabled
  c_win_set_vsync(self.raw, if enabled { 1 } else { 0 })
}

///|
/// Return current process resident set size (RSS) in bytes (`GetProcessMemoryInfo` on Windows,
/// `mach_task_basic_info` on macOS, `0` elsewhere).
pub fn process_resident_memory_bytes() -> UInt64 {
  c_process_resident_memory_bytes()
}

///|
#borrow(src, entry)
extern "c" fn c_gpu_validate_hlsl_ps(src : Bytes, entry : Bytes) -> Int32 = "kaguya_gpu_validate_hlsl_ps"

///|
extern "c" fn c_gpu_last_hlsl_error() -> Bytes = "kaguya_gpu_last_hlsl_error"

///|
#borrow(raw, rgba)
extern "c" fn c_win_gpu_streaming_upload(
  raw : RawWindow,
  surface_id : UInt32,
  w : Int32,
  h : Int32,
  rgba : Bytes,
) -> Bool = "kaguya_win_gpu_streaming_upload"

///|
#borrow(raw, hlsl_ps, hlsl_upd_ps)
extern "c" fn c_win_gpu_register_effect(
  raw : RawWindow,
  effect_id : UInt32,
  hlsl_ps : Bytes,
  hlsl_upd_ps : Bytes,
) -> Bool = "kaguya_win_gpu_register_effect"

///|
#borrow(raw, rgba)
extern "c" fn c_win_gpu_upload_effect_texture(
  raw : RawWindow,
  tex_id : UInt32,
  w : Int32,
  h : Int32,
  rgba : Bytes,
  repeat : Int32,
) -> Bool = "kaguya_win_gpu_upload_effect_texture"

///|
#borrow(raw)
extern "c" fn c_win_gpu_clear_custom_draws(raw : RawWindow) -> Unit = "kaguya_win_gpu_clear_custom_draws"

///|
#borrow(raw, packed_cmd)
extern "c" fn c_win_gpu_push_custom_draw(
  raw : RawWindow,
  packed_cmd : Bytes,
) -> Bool = "kaguya_win_gpu_push_custom_draw"

///|
fn write_u32_le_fixed(buf : FixedArray[Byte], off : Int32, v : UInt32) -> Unit {
  buf[off] = (v & 0xFFU).to_byte()
  buf[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  buf[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  buf[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn pack_custom_effect_draw(draw : @engine_core.GpuCustomEffectDraw) -> Bytes {
  let buf = FixedArray::make(224, b'\x00')
  write_u32_le_fixed(buf, 0, draw.node_id)
  write_u32_le_fixed(buf, 4, draw.effect_id)
  write_u32_le_fixed(buf, 8, draw.x.reinterpret_as_uint())
  write_u32_le_fixed(buf, 12, draw.y.reinterpret_as_uint())
  write_u32_le_fixed(buf, 16, draw.width.reinterpret_as_uint())
  write_u32_le_fixed(buf, 20, draw.height.reinterpret_as_uint())
  write_u32_le_fixed(buf, 24, draw.clip_x.reinterpret_as_uint())
  write_u32_le_fixed(buf, 28, draw.clip_y.reinterpret_as_uint())
  write_u32_le_fixed(buf, 32, draw.clip_w.reinterpret_as_uint())
  write_u32_le_fixed(buf, 36, draw.clip_h.reinterpret_as_uint())
  write_u32_le_fixed(buf, 40, draw.radius.reinterpret_as_uint())
  write_u32_le_fixed(buf, 44, draw.bleed.reinterpret_as_uint())
  write_u32_le_fixed(buf, 48, draw.scale.reinterpret_as_uint())
  write_u32_le_fixed(buf, 52, draw.time_s.reinterpret_as_uint())
  write_u32_le_fixed(buf, 56, draw.pointer_x.reinterpret_as_uint())
  write_u32_le_fixed(buf, 60, draw.pointer_y.reinterpret_as_uint())
  write_u32_le_fixed(buf, 64, draw.press.reinterpret_as_uint())
  write_u32_le_fixed(buf, 68, draw.release.reinterpret_as_uint())
  write_u32_le_fixed(buf, 72, draw.blur_px.reinterpret_as_uint())
  let mut flags : UInt32 = 0U
  if draw.needs_backdrop {
    flags = flags | 1U
  }
  if draw.needs_history {
    flags = flags | 2U
  }
  write_u32_le_fixed(buf, 76, flags)
  let tcount = if draw.tex_ids.length() > 4 { 4 } else { draw.tex_ids.length() }
  for i in 0..<tcount {
    write_u32_le_fixed(buf, 80 + i * 4, draw.tex_ids[i])
  }
  let pcount = if draw.params.length() > 32 { 32 } else { draw.params.length() }
  for i in 0..<pcount {
    write_u32_le_fixed(buf, 96 + i * 4, draw.params[i].reinterpret_as_uint())
  }
  Bytes::from_array(buf)
}

///|
#borrow(raw, rgba)
extern "c" fn c_win_cpu_streaming_upload(
  raw : RawWindow,
  surface_id : UInt32,
  w : Int32,
  h : Int32,
  rgba : Bytes,
) -> Bool = "kaguya_win_cpu_streaming_upload"

///|
#borrow(raw)
extern "c" fn c_win_device_generation(raw : RawWindow) -> UInt64 = "kaguya_win_device_generation"

///|
#borrow(raw)
extern "c" fn c_win_shared_gpu_device(raw : RawWindow) -> UInt64 = "kaguya_win_shared_gpu_device"

///|
#borrow(raw)
extern "c" fn c_win_register_external_texture(
  raw : RawWindow,
  native_ptr : UInt64,
  w : Int32,
  h : Int32,
) -> UInt64 = "kaguya_win_register_external_texture"

///|
#borrow(raw)
extern "c" fn c_win_unregister_external_texture(
  raw : RawWindow,
  handle : UInt64,
) -> Unit = "kaguya_win_unregister_external_texture"

///|
#borrow(raw)
extern "c" fn c_win_simulate_device_reset(raw : RawWindow) -> UInt64 = "kaguya_win_simulate_device_reset"

///|
/// Return the active GPU `device_generation` for this window (`>= 1UL`, monotonically incremented on device reset).
pub fn NativeWindow::device_generation(self : NativeWindow) -> UInt64 {
  c_win_device_generation(self.raw)
}

///|
/// Return the opaque native GPU device handle (`ID3D11Device*` on D3D11, `id<MTLDevice>` on Metal,
/// or GL backend context pointer) for zero-copy `SharedGpuDevice` interop.
pub fn NativeWindow::shared_gpu_device_handle(self : NativeWindow) -> UInt64 {
  c_win_shared_gpu_device(self.raw)
}

///|
/// Register a native GPU texture (`ID3D11ShaderResourceView*`, `GLuint`, or `id<MTLTexture>`)
/// bound to the current `device_generation`. Returns `(handle, generation)`.
pub fn NativeWindow::register_external_texture(
  self : NativeWindow,
  native_handle~ : UInt64,
  width~ : Int32,
  height~ : Int32,
) -> (UInt64, UInt64) {
  let gen = c_win_device_generation(self.raw)
  let h = c_win_register_external_texture(
    self.raw,
    native_handle,
    width,
    height,
  )
  (h, gen)
}

///|
/// Unregister a previously registered `ExternalGpuTexture` handle.
pub fn NativeWindow::unregister_external_texture(
  self : NativeWindow,
  handle : UInt64,
) -> Unit {
  c_win_unregister_external_texture(self.raw, handle)
}

///|
/// Simulate or notify a GPU device reset (`DXGI_ERROR_DEVICE_REMOVED` / TDR), incrementing
/// `device_generation`, invalidating stale external texture handles, and firing engine rebuild callbacks.
pub fn NativeWindow::simulate_device_reset(self : NativeWindow) -> UInt64 {
  let next_gen = c_win_simulate_device_reset(self.raw)
  @engine_core.set_device_generation(next_gen)
  next_gen
}

///|
/// Compile an HLSL 5.0 pixel shader (`ps_5_0`) using the runtime `d3dcompiler_47.dll` on Windows.
/// Returns `Ok(bytecode_bytes)` on success (`-1` when the Windows D3D compiler is unavailable on the host OS),
/// or `Err(compiler_diagnostics)` on syntax/type errors.
pub fn validate_hlsl_pixel_shader(
  source : String,
  entry_point~ : String = "ps_effect",
) -> Result[Int32, String] {
  let n = c_gpu_validate_hlsl_ps(
    @utf8.encode(source),
    @utf8.encode(entry_point),
  )
  if n > 0 || n == -1 {
    Ok(n)
  } else {
    let raw = c_gpu_last_hlsl_error()
    let msg = if raw.length() > 0 {
      @utf8.decode_lossy(raw[:])
    } else {
      "D3DCompile failed"
    }
    Err(msg)
  }
}

///|
/// Render an offscreen RGBA PNG with Windows 11-style frameless window chrome
/// (rounded corners + focus-aware 1px border), ideal for `--capture-png` CLI captures.
/// Pass `frame=WindowFrameStyle::None` for an unframed square image.
pub fn render_frameless_png_bytes(
  app : @engine_core.HeadlessApp,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0x0F172AU),
  frame~ : WindowFrameStyle = WindowFrameStyle::System,
  focused~ : Bool = true,
) -> Bytes {
  match frame {
    WindowFrameStyle::None => app.render_png_bytes(bg~)
    WindowFrameStyle::System => {
      let border_color = if focused {
        system_accent_color()
      } else {
        @ui_protocol.Color::hex(0x4B4B52U)
      }
      app.render_png_bytes(
        bg~,
        frame_radius=8.0,
        frame_border_color=border_color,
        frame_border_width=1.0,
      )
    }
    WindowFrameStyle::Custom(radius~, focused_border~, unfocused_border~) => {
      let border_color = if focused { focused_border } else { unfocused_border }
      app.render_png_bytes(
        bg~,
        frame_radius=radius,
        frame_border_color=border_color,
        frame_border_width=1.0,
      )
    }
  }
}

///|
#borrow(out6)
extern "c" fn c_win_local_datetime(out6 : FixedArray[Int32]) -> Unit = "kaguya_win_local_datetime"

///|
/// Install the OS native local wall-clock hook into `@ui_protocol` so `date_picker`
/// and other pure MoonBit calendar widgets read the real system date and time.
pub fn install_native_wall_clock() -> Unit {
  @ui_protocol.set_wall_clock_hook(
    Some(fn() {
      let buf = FixedArray::make(6, 0)
      c_win_local_datetime(buf)
      (buf[0], buf[1], buf[2], buf[3], buf[4], buf[5])
    }),
  )
}
