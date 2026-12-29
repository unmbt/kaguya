#ifndef KAGUYA_WINDOW_INTERNAL_H
#define KAGUYA_WINDOW_INTERNAL_H

#include <stdint.h>
#include <stddef.h>

#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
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

#define KGY_EVT_QUEUE_CAP 128

#define KGY_RENDER_PREF_AUTO   0
#define KGY_RENDER_PREF_GPU    1
#define KGY_RENDER_PREF_D3D11  2
#define KGY_RENDER_PREF_OPENGL 3
#define KGY_RENDER_PREF_CPU    4

#define KGY_RENDER_BACKEND_CPU               0
#define KGY_RENDER_BACKEND_WIN32_D3D11       1
#define KGY_RENDER_BACKEND_WIN32_OPENGL3     2
#define KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3 3
#define KGY_RENDER_BACKEND_LINUX_EGL_GLES3   4

#define KGY_GPU_QUAD_STRIDE 80

typedef struct {
  int32_t kind;
  float a;
  float b;
  uint32_t code;
  int32_t modifiers;
  char *text;
  int32_t text_len;
} KgyQueuedEvent;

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
  void *impl;
} KgyGpuState;

typedef struct {
  int32_t initialized;
  int32_t active_clients;
  char backend_name[64];
  int32_t synced_nodes;
  int32_t update_count;
  int32_t announcement_count;
  uint32_t focus_node_id;
  char *last_update_json;
  int32_t last_update_json_len;
  char last_announcement[512];
} KgyA11yState;

typedef struct {
  int32_t open;
  int32_t headless;
  int32_t width;
  int32_t height;
  float scale_factor;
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
  int32_t wake_count;
#if defined(_WIN32)
  HWND hwnd;
  HANDLE wake_event;
#elif defined(__linux__)
  void *x_display;
  unsigned long x_window;
  void *x_gc;
  unsigned long x_wm_delete;
  void *x_im;
  void *x_ic;
  int x_screen;
  int x_depth;
  void *x_visual;
  unsigned long x_colormap;
  void *x_glx_fbconfig;
  void *x_glx_visinfo;
  int wake_fd;
#else
  int wake_pipe[2];
#endif
} KgyNativeWindow;

double kgy_monotonic_ms(void);
int32_t kgy_resolve_render_pref(int32_t requested_pref, char *reason_out, size_t reason_cap);
const char *kgy_render_backend_id(int32_t backend);

void kgy_gpu_init(KgyNativeWindow *win, int32_t requested_pref);
void kgy_gpu_shutdown(KgyNativeWindow *win);
void kgy_a11y_init(KgyNativeWindow *win);
void kgy_a11y_shutdown(KgyNativeWindow *win);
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

#endif
