#ifndef KAGUYA_WINDOW_INTERNAL_H
#define KAGUYA_WINDOW_INTERNAL_H

#include <stdint.h>
#include <stddef.h>
#include <string.h>

#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#else
#include <pthread.h>
#endif

#define KGY_EVT_NONE        0
#define KGY_EVT_CLOSE       1
#define KGY_EVT_RESIZE      2
#define KGY_EVT_PTR_DOWN    3
#define KGY_EVT_PTR_UP      4
#define KGY_EVT_PTR_MOVE    5
#define KGY_EVT_SCROLL      6
#define KGY_EVT_KEY_DOWN    7
#define KGY_EVT_KEY_UP      8
#define KGY_EVT_TEXT_INPUT  9
#define KGY_EVT_IME_PREEDIT 10
#define KGY_EVT_IME_COMMIT  11
#define KGY_EVT_IME_END       12
#define KGY_EVT_THEME_CHANGED 13
#define KGY_EVT_FOCUS_CHANGED 14
#define KGY_EVT_FILE_DROP       15
#define KGY_EVT_FILE_DRAG_OVER  16
#define KGY_EVT_FILE_DRAG_LEAVE 17

#define KGY_EVT_QUEUE_CAP 128

#define KGY_RENDER_PREF_AUTO   0
#define KGY_RENDER_PREF_GPU    1
#define KGY_RENDER_PREF_D3D11  2
#define KGY_RENDER_PREF_OPENGL 3
#define KGY_RENDER_PREF_CPU    4
#define KGY_RENDER_PREF_METAL  5

#define KGY_RENDER_BACKEND_CPU               0
#define KGY_RENDER_BACKEND_WIN32_D3D11       1
#define KGY_RENDER_BACKEND_WIN32_OPENGL3     2
#define KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3 3
#define KGY_RENDER_BACKEND_LINUX_EGL_GLES3   4
#define KGY_RENDER_BACKEND_MACOS_METAL       5

#define KGY_GPU_QUAD_STRIDE 96

typedef struct {
  int32_t kind;
  float a;
  float b;
  uint32_t code;
  int32_t modifiers;
  char *text;
  int32_t text_len;
} KgyQueuedEvent;

#define KGY_MAX_STREAM_SURFACES  32
#define KGY_MAX_EXT_TEXTURES     32
#define KGY_MAX_CUSTOM_EFFECTS   64
#define KGY_MAX_CUSTOM_TEXTURES  64
#define KGY_MAX_HISTORY_SLOTS    32
#define KGY_MAX_CUSTOM_DRAWS     256

typedef struct {
  uint32_t node_id;
  uint32_t effect_id;
  float x;
  float y;
  float width;
  float height;
  float clip_x;
  float clip_y;
  float clip_w;
  float clip_h;
  float radius;
  float bleed;
  float scale;
  float time_s;
  float pointer_x;
  float pointer_y;
  float press;
  float release;
  float blur_px;
  int32_t needs_backdrop;
  int32_t needs_history;
  float params[32];
  uint32_t tex_ids[4];
} KgyCustomEffectDrawCmd;

typedef struct {
  uint64_t handle;
  uint64_t generation;
  uint64_t native_ptr;
  int32_t width;
  int32_t height;
  int32_t in_use;
} KgyExternalTexEntry;

typedef struct {
  int32_t backend;
  int32_t pref;
  char adapter_name[192];
  char fallback_reason[192];
  float last_frame_ms;
  int32_t last_quad_count;
  int32_t atlas_w;
  int32_t atlas_h;
  int32_t rgba_atlas_w;
  int32_t rgba_atlas_h;
  int32_t swap_w;
  int32_t swap_h;
  uint8_t *last_quads;
  int32_t last_quads_cap;
  int32_t last_quads_count;
  int32_t last_phys_w;
  int32_t last_phys_h;
  float last_bg[4];
  int32_t damage_rects[8][4];
  int32_t damage_count;
  int32_t damage_full;
  int32_t vsync;
  uint64_t device_generation;
  uint64_t next_ext_handle;
  KgyExternalTexEntry ext_textures[KGY_MAX_EXT_TEXTURES];
  void *impl;
} KgyGpuState;

typedef struct {
  uint32_t id;
  uint32_t parent_id;
  float x;
  float y;
  float width;
  float height;
  uint32_t state_bits;
  int32_t first_child;
  int32_t last_child;
  int32_t next_sibling;
  int32_t prev_sibling;
  char role[32];
  char label[256];
  char value[256];
} KgyA11yNodeRecord;

#define KGY_A11Y_ACT_NONE             0
#define KGY_A11Y_ACT_CLICK            1
#define KGY_A11Y_ACT_FOCUS            2
#define KGY_A11Y_ACT_SET_VALUE        3
#define KGY_A11Y_ACT_SCROLL_INTO_VIEW 4
#define KGY_A11Y_ACT_EXPAND           5
#define KGY_A11Y_ACT_COLLAPSE         6

#define KGY_A11Y_ACTION_QUEUE_CAP 64

typedef struct {
  uint32_t node_id;
  int32_t action_kind;
  char *value;
  int32_t value_len;
} KgyA11yQueuedAction;

typedef struct {
  int32_t initialized;
  int32_t active_clients;
  int32_t accesskit_c_loaded;
  int32_t provider_ready;
  int32_t provider_queries;
  char backend_name[64];
  int32_t synced_nodes;
  int32_t update_count;
  int32_t announcement_count;
  uint32_t root_node_id;
  uint32_t focus_node_id;
  uint32_t last_notified_focus_id;
  uint64_t last_reorder_ms;
  KgyA11yNodeRecord *nodes;
  int32_t node_count;
  int32_t node_cap;
  uint32_t *id_hash_keys;
  int32_t *id_hash_vals;
  int32_t id_hash_cap;
  char *last_update_json;
  int32_t last_update_json_len;
  char last_announcement[512];
  void *platform_provider;
  void *shared_state;
  void *accesskit_adapter;
  KgyA11yQueuedAction action_queue[KGY_A11Y_ACTION_QUEUE_CAP];
  int32_t aq_head;
  int32_t aq_tail;
  int32_t aq_count;
  int32_t aq_lock_ready;
  int32_t nodes_lock_ready;
#if defined(_WIN32)
  CRITICAL_SECTION aq_lock;
  CRITICAL_SECTION nodes_lock;
#else
  pthread_mutex_t aq_lock;
  pthread_mutex_t nodes_lock;
#endif
} KgyA11yState;

typedef struct {
  float x;
  float y;
  float w;
  float h;
  int32_t kind; /* 1=Drag, 2=NoDrag, 3=Minimize, 4=Maximize, 5=Close */
} KgyHitRegion;

typedef struct KgyCpuRasterState KgyCpuRasterState;

typedef struct {
  int32_t open;
  int32_t headless;
  int32_t width;
  int32_t height;
  float scale_factor;
  int32_t title_bar_style; /* 0=Native, 1=Hidden, 2=HiddenInset */
  int32_t transparent;
  int32_t window_backdrop; /* 0=None, 1=Mica, 2=Acrylic, 3=Vibrancy */
  int32_t is_maximized;
  int32_t is_fullscreen;
  int32_t is_focused;
  int32_t frame_style; /* 0=System, 1=None, 2=Custom */
  float frame_radius;
  uint32_t frame_focused_rgb;
  uint32_t frame_unfocused_rgb;
  float titlebar_inset_left;
  float titlebar_height;
  int32_t effect_quality; /* 0=Full, 1=Reduced, 2=Minimal */
  KgyHitRegion *hit_regions;
  int32_t hit_region_count;
  int32_t hit_region_cap;
  uint8_t *bgra_buf;
  int32_t bgra_cap;
  int32_t bgra_w;
  int32_t bgra_h;
  int32_t present_count;
  float ime_x;
  float ime_y;
  float ime_w;
  float ime_h;
  KgyQueuedEvent queue[KGY_EVT_QUEUE_CAP];
  int32_t q_head;
  int32_t q_tail;
  int32_t q_count;
  KgyGpuState gpu;
  KgyA11yState a11y;
  KgyCpuRasterState *cpu_rast;
  int32_t wake_count;
  int32_t cursor_icon; /* 0=Auto/Default, 1=Default, 2=Pointer, 3=Text, 4=Grab, 5=Grabbing, 6=NotAllowed, 7=Move, 8=Crosshair, 9=EwResize, 10=NsResize, 11=Wait */
#if defined(_WIN32)
  HWND hwnd;
  HANDLE wake_event;
  HDC win32_mem_dc;
  HBITMAP win32_dib;
  HBITMAP win32_old_bmp;
  int32_t win32_dib_w;
  int32_t win32_dib_h;
  HCURSOR win32_cursors[12];
  void *win32_drop_target;
  int32_t win32_ole_inited;
  uint16_t win32_high_surrogate;
#elif defined(__linux__)
  void *x_display;
  unsigned long x_window;
  void *x_gc;
  unsigned long x_wm_delete;
  unsigned long x_xdnd_aware;
  unsigned long x_xdnd_enter;
  unsigned long x_xdnd_position;
  unsigned long x_xdnd_status;
  unsigned long x_xdnd_leave;
  unsigned long x_xdnd_drop;
  unsigned long x_xdnd_finished;
  unsigned long x_xdnd_selection;
  unsigned long x_xdnd_action_copy;
  unsigned long x_uri_list;
  unsigned long x_xdnd_prop;
  unsigned long x_xdnd_source;
  int32_t x_xdnd_version;
  float x_xdnd_x;
  float x_xdnd_y;
  void *x_im;
  void *x_ic;
  int x_screen;
  int x_depth;
  void *x_visual;
  unsigned long x_colormap;
  void *x_glx_fbconfig;
  void *x_glx_visinfo;
  void *x_shm_image;
  void *x_shm_addr;
  int x_shm_id;
  int x_shm_attached;
  int32_t x_shm_w;
  int32_t x_shm_h;
  unsigned char x_shm_info[64];
  int wake_fd;
  unsigned long x_cursors[12];
#elif defined(__APPLE__)
  void *ns_window;
  void *ns_view;
  void *ns_delegate;
  void *ca_metal_layer;
  int32_t has_marked_text;
  int wake_pipe[2];
#else
  int wake_pipe[2];
#endif
} KgyNativeWindow;

double kgy_monotonic_ms(void);
void kgy_copy_str(char *dst, size_t cap, const char *src);
#if defined(_WIN32) || defined(__linux__)
int kgy_allow_software_gpu(void);
int kgy_is_software_gl_renderer(const char *renderer);
#endif

static inline void kgy_write_u32_le_buf(uint8_t *dst, uint32_t v) {
  dst[0] = (uint8_t)(v & 0xFFU);
  dst[1] = (uint8_t)((v >> 8) & 0xFFU);
  dst[2] = (uint8_t)((v >> 16) & 0xFFU);
  dst[3] = (uint8_t)((v >> 24) & 0xFFU);
}

static inline void kgy_write_f32_le_buf(uint8_t *dst, float v) {
  uint32_t bits = 0U;
  memcpy(&bits, &v, sizeof(bits));
  kgy_write_u32_le_buf(dst, bits);
}

#if defined(_WIN32)
typedef struct KgyD3D11Backend KgyD3D11Backend;
int kgy_d3d11_try_init(KgyNativeWindow *win, char *err_out, size_t err_cap);
void kgy_d3d11_destroy(KgyD3D11Backend *d);
int kgy_d3d11_resize(KgyD3D11Backend *d, int32_t w, int32_t h);
int32_t kgy_d3d11_atlas_reset(KgyD3D11Backend *d, int32_t w, int32_t h);
int32_t kgy_d3d11_atlas_upload(KgyD3D11Backend *d, int32_t x, int32_t y, int32_t w, int32_t h, const uint8_t *alpha);
int32_t kgy_d3d11_rgba_atlas_reset(KgyD3D11Backend *d, int32_t w, int32_t h);
int32_t kgy_d3d11_rgba_atlas_upload(KgyD3D11Backend *d, int32_t x, int32_t y, int32_t w, int32_t h, const uint8_t *rgba);
int32_t kgy_d3d11_streaming_upload(KgyD3D11Backend *d, uint32_t surface_id, int32_t w, int32_t h, const uint8_t *rgba);
int32_t kgy_d3d11_register_effect(
  KgyD3D11Backend *d,
  uint32_t effect_id,
  const char *hlsl_ps,
  int32_t hlsl_ps_len,
  const char *hlsl_upd_ps,
  int32_t hlsl_upd_len
);
int32_t kgy_d3d11_upload_effect_texture(
  KgyD3D11Backend *d,
  uint32_t tex_id,
  int32_t w,
  int32_t h,
  const uint8_t *rgba,
  int32_t repeat
);
void kgy_d3d11_begin_custom_draws(KgyD3D11Backend *d);
int32_t kgy_d3d11_push_custom_draw(KgyD3D11Backend *d, const KgyCustomEffectDrawCmd *cmd);
uint64_t kgy_d3d11_device_ptr(KgyD3D11Backend *d);
void kgy_d3d11_sync_ext_table(KgyD3D11Backend *d, uint64_t device_gen, const KgyExternalTexEntry *entries, int32_t count);
int32_t kgy_d3d11_render(
  KgyD3D11Backend *d,
  int32_t phys_w,
  int32_t phys_h,
  float bg_r,
  float bg_g,
  float bg_b,
  float bg_a,
  const uint8_t *quad_bytes,
  int32_t quad_count,
  const int32_t (*damage_rects)[4],
  int32_t damage_count,
  int32_t damage_full,
  int32_t vsync,
  int32_t effect_quality
);
int32_t kgy_d3d11_readback_rgba(
  KgyD3D11Backend *d,
  int32_t w,
  int32_t h,
  float bg_r,
  float bg_g,
  float bg_b,
  float bg_a,
  const uint8_t *quad_bytes,
  int32_t quad_count,
  int32_t effect_quality,
  uint8_t **out_rgba
);
#endif
void kgy_queue_push(
  KgyNativeWindow *win,
  int32_t kind,
  float a,
  float b,
  uint32_t code,
  int32_t modifiers,
  const char *utf8_text,
  int32_t text_len
);
int32_t kgy_resolve_render_pref(int32_t requested_pref, char *reason_out, size_t reason_cap);
const char *kgy_render_backend_id(int32_t backend);

void kgy_gpu_init(KgyNativeWindow *win, int32_t requested_pref);
void kgy_gpu_set_vsync(KgyNativeWindow *win, int32_t enabled);
void kgy_gpu_shutdown(KgyNativeWindow *win);
void kgy_a11y_init(KgyNativeWindow *win);
void kgy_a11y_shutdown(KgyNativeWindow *win);
const KgyA11yNodeRecord *kgy_a11y_find_node_pub(const KgyNativeWindow *win, uint32_t id);
void kgy_a11y_enqueue_action(
  KgyNativeWindow *win,
  uint32_t node_id,
  int32_t action_kind,
  const char *value_utf8,
  int32_t value_len
);
void kgy_win_wake_internal(KgyNativeWindow *win);

/* Cross-platform crash collector helpers (crash_handler.c) */
void kgy_crash_install_internal(const char *app_name_utf8, const char *log_dir_utf8, int32_t show_dialog);
void kgy_crash_record_breadcrumb_cstr(const char *msg_utf8);
void kgy_crash_set_gui_dialog_internal(int32_t enabled);
int32_t kgy_crash_is_installed_internal(void);
#if defined(_WIN32)
int kgy_a11y_win32_handle_getobject(
  KgyNativeWindow *win,
  WPARAM wp,
  LPARAM lp,
  LRESULT *out_res
);
#endif
#if defined(__APPLE__)
int32_t kgy_macos_a11y_clients_active(KgyNativeWindow *win);
void kgy_macos_a11y_notify_update(KgyNativeWindow *win, int32_t focus_changed);
void kgy_macos_a11y_announce(KgyNativeWindow *win, const char *msg_utf8, int32_t assertive);
void kgy_macos_win_minimize(KgyNativeWindow *win);
void kgy_macos_win_toggle_maximize(KgyNativeWindow *win);
void kgy_macos_win_start_drag(KgyNativeWindow *win);
void kgy_macos_set_cursor(KgyNativeWindow *win, int32_t icon);
#endif
void kgy_gpu_resize(KgyNativeWindow *win, int32_t phys_w, int32_t phys_h);
int32_t kgy_gpu_atlas_reset(KgyNativeWindow *win, int32_t atlas_w, int32_t atlas_h);
int32_t kgy_gpu_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *alpha,
  int32_t alpha_len
);
int32_t kgy_gpu_rgba_atlas_reset(KgyNativeWindow *win, int32_t atlas_w, int32_t atlas_h);
int32_t kgy_gpu_rgba_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *rgba,
  int32_t rgba_len
);
int32_t kgy_gpu_streaming_upload(
  KgyNativeWindow *win,
  uint32_t surface_id,
  int32_t w,
  int32_t h,
  const uint8_t *rgba,
  int32_t rgba_len
);
int32_t kgy_gpu_register_effect(
  KgyNativeWindow *win,
  uint32_t effect_id,
  const char *hlsl_ps,
  int32_t hlsl_ps_len,
  const char *hlsl_upd_ps,
  int32_t hlsl_upd_len
);
int32_t kgy_gpu_upload_effect_texture(
  KgyNativeWindow *win,
  uint32_t tex_id,
  int32_t w,
  int32_t h,
  const uint8_t *rgba,
  int32_t rgba_len,
  int32_t repeat
);
void kgy_gpu_clear_custom_draws(KgyNativeWindow *win);
int32_t kgy_gpu_push_custom_draw(KgyNativeWindow *win, const KgyCustomEffectDrawCmd *cmd);
int32_t kgy_cpu_streaming_upload(
  KgyNativeWindow *win,
  uint32_t surface_id,
  int32_t w,
  int32_t h,
  const uint8_t *rgba,
  int32_t rgba_len
);
uint64_t kgy_gpu_shared_device_handle(KgyNativeWindow *win);
uint64_t kgy_gpu_register_external_texture(
  KgyNativeWindow *win,
  uint64_t native_srv_or_tex,
  int32_t w,
  int32_t h
);
void kgy_gpu_unregister_external_texture(KgyNativeWindow *win, uint64_t handle);
uint64_t kgy_gpu_simulate_device_reset(KgyNativeWindow *win);
int32_t kgy_gpu_render_quads(
  KgyNativeWindow *win,
  int32_t phys_w,
  int32_t phys_h,
  float bg_r,
  float bg_g,
  float bg_b,
  float bg_a,
  const uint8_t *quad_bytes,
  int32_t quad_count
);
void kgy_gpu_re_present(KgyNativeWindow *win);
void kgy_gpu_fallback_to_cpu(KgyNativeWindow *win, const char *reason);
int32_t kgy_gpu_readback_rgba(
  KgyNativeWindow *win,
  uint8_t **out_rgba,
  int32_t *out_w,
  int32_t *out_h
);

int32_t kgy_win_ensure_bgra_buffer(KgyNativeWindow *win, int32_t width, int32_t height);
void kgy_win_present_bgra_region(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h
);

void kgy_cpu_raster_destroy(KgyNativeWindow *win);
void kgy_cpu_raster_invalidate_frame(KgyNativeWindow *win);
int32_t kgy_cpu_atlas_reset(KgyNativeWindow *win, int32_t atlas_w, int32_t atlas_h);
int32_t kgy_cpu_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *alpha,
  int32_t alpha_len
);
int32_t kgy_cpu_rgba_atlas_reset(KgyNativeWindow *win, int32_t atlas_w, int32_t atlas_h);
int32_t kgy_cpu_rgba_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *rgba,
  int32_t rgba_len
);
int32_t kgy_cpu_render_quads(
  KgyNativeWindow *win,
  int32_t phys_w,
  int32_t phys_h,
  float bg_r,
  float bg_g,
  float bg_b,
  float bg_a,
  const uint8_t *quad_bytes,
  int32_t quad_count
);

#if defined(__linux__)
int kgy_linux_glx_choose_visual(
  void *x_display,
  int screen,
  int32_t resolved_pref,
  void **out_visual,
  int *out_depth,
  void **out_fbconfig,
  void **out_visinfo
);
void kgy_linux_glx_free_visinfo(void *visinfo);
#endif

#if defined(__APPLE__)
int kgy_macos_win_create(KgyNativeWindow *win, const char *title_utf8, int32_t title_len);
void kgy_macos_win_destroy(KgyNativeWindow *win);
void kgy_macos_win_pump_events(KgyNativeWindow *win, int32_t timeout_ms);
void kgy_macos_win_wake(KgyNativeWindow *win);
void kgy_macos_win_present_cpu_bgra(KgyNativeWindow *win);
void kgy_macos_win_set_dark_titlebar(KgyNativeWindow *win, int32_t dark);
int32_t kgy_macos_system_prefers_dark_theme(void);
int32_t kgy_macos_clipboard_set_utf8(const char *utf8, int32_t len);
char *kgy_macos_clipboard_get_utf8(int32_t *out_len);
float kgy_macos_measure_cluster_utf8(
  const char *utf8,
  int32_t len,
  float font_size,
  int32_t weight,
  int32_t monospace
);
uint8_t *kgy_macos_rasterize_glyph_utf8(
  const char *utf8,
  int32_t len,
  float font_size,
  int32_t weight,
  int32_t monospace,
  int32_t *out_len
);
int kgy_macos_metal_try_init(KgyNativeWindow *win, char *err_out, size_t err_cap);
void kgy_macos_metal_destroy(KgyNativeWindow *win);
void kgy_macos_metal_resize(KgyNativeWindow *win, int32_t phys_w, int32_t phys_h);
int32_t kgy_macos_metal_atlas_reset(KgyNativeWindow *win, int32_t w, int32_t h);
int32_t kgy_macos_metal_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *alpha
);
int32_t kgy_macos_metal_rgba_atlas_reset(KgyNativeWindow *win, int32_t w, int32_t h);
int32_t kgy_macos_metal_rgba_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *rgba
);
int32_t kgy_macos_metal_render(
  KgyNativeWindow *win,
  int32_t target_w,
  int32_t target_h,
  float bg_r,
  float bg_g,
  float bg_b,
  float bg_a,
  const uint8_t *quad_bytes,
  int32_t quad_count,
  const int32_t (*damage_rects)[4],
  int32_t damage_count,
  int32_t full_damage
);
int32_t kgy_macos_metal_readback_rgba(
  KgyNativeWindow *win,
  int32_t w,
  int32_t h,
  float bg_r,
  float bg_g,
  float bg_b,
  float bg_a,
  const uint8_t *quad_bytes,
  int32_t quad_count,
  uint8_t **out_rgba
);
int32_t kgy_macos_metal_offscreen_render_rgba(
  int32_t w,
  int32_t h,
  float bg_r,
  float bg_g,
  float bg_b,
  float bg_a,
  int32_t r8_w,
  int32_t r8_h,
  const uint8_t *r8_pixels,
  int32_t rgba_w,
  int32_t rgba_h,
  const uint8_t *rgba_pixels,
  const uint8_t *quad_bytes,
  int32_t quad_count,
  uint8_t **out_rgba
);
uint64_t kgy_macos_resident_memory_bytes(void);
#endif

#endif
