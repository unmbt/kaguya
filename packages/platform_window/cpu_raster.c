/*
 * Kaguya Multithreaded Tile CPU Rasterizer (`cpu_raster.c`)
 *
 * Consumes the exact same 80-byte `GpuQuad` batch, R8 glyph atlas, RGBA8 image atlas,
 * and damage rects produced by `engine_core.GpuSceneCompiler` for the hardware GPU backends.
 *
 * Threading & GC safety (AGENTS.md):
 * - Worker threads run purely in C and NEVER touch MoonBit heap objects or MoonBit runtime APIs.
 * - The main thread decodes `quad_bytes` into C-owned structs before dispatching tiles.
 * - Each 64x64 tile is rasterized exclusively by one worker thread into disjoint pixels of
 *   `win->bgra_buf` (Win32 DIBSection / Linux X11 MIT-SHM / macOS or headless BGRA buffer).
 */

#include "kaguya_window_internal.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#include <intrin.h>
#else
#include <unistd.h>
#endif

#if defined(__SSE2__) || defined(_M_X64) || (defined(_M_IX86_FP) && _M_IX86_FP >= 2)
#include <emmintrin.h>
#define KGY_CPU_HAS_SSE2 1
#else
#define KGY_CPU_HAS_SSE2 0
#endif

#define KGY_TILE_SIZE 64
#define KGY_MAX_POOL_WORKERS 15

/* ========================================================================= */
/* Portable Math & Exact Fixed-Point Blending                                */
/* ========================================================================= */

static inline int32_t kgy_clamp_i32(int32_t v, int32_t lo, int32_t hi) {
  return v < lo ? lo : (v > hi ? hi : v);
}

static inline float kgy_clamp_f32(float v, float lo, float hi) {
  return v < lo ? lo : (v > hi ? hi : v);
}

static inline float kgy_min_f32(float a, float b) {
  return a < b ? a : b;
}

static inline float kgy_max_f32(float a, float b) {
  return a > b ? a : b;
}

static inline int32_t kgy_floor_f32(float v) {
  int32_t i = (int32_t)v;
  return ((float)i > v) ? (i - 1) : i;
}

static inline int32_t kgy_ceil_f32(float v) {
  int32_t i = (int32_t)v;
  return ((float)i < v) ? (i + 1) : i;
}

/* Exact rounded division by 255 for 0 <= x <= 65025: (x + 127) / 255 */
static inline uint32_t kgy_div255_round(uint32_t x) {
  uint32_t t = x + 128U;
  return (t + (t >> 8)) >> 8;
}

static inline uint32_t kgy_pack_bgra(uint8_t r, uint8_t g, uint8_t b, uint8_t a) {
  return (uint32_t)b | ((uint32_t)g << 8) | ((uint32_t)r << 16) | ((uint32_t)a << 24);
}

static inline void kgy_blend_pixel_bgra_u8(
  uint8_t *dst,
  uint32_t sr,
  uint32_t sg,
  uint32_t sb,
  uint32_t a
) {
  if (a == 0U) return;
  if (a >= 255U) {
    dst[0] = (uint8_t)sb;
    dst[1] = (uint8_t)sg;
    dst[2] = (uint8_t)sr;
    dst[3] = 255U;
    return;
  }
  uint32_t inv = 255U - a;
  dst[0] = (uint8_t)kgy_div255_round(sb * a + (uint32_t)dst[0] * inv);
  dst[1] = (uint8_t)kgy_div255_round(sg * a + (uint32_t)dst[1] * inv);
  dst[2] = (uint8_t)kgy_div255_round(sr * a + (uint32_t)dst[2] * inv);
  dst[3] = 255U;
}

static inline void kgy_fill_span_opaque_bgra(uint32_t *dst, int32_t count, uint32_t bgra) {
  int32_t i = 0;
#if KGY_CPU_HAS_SSE2
  if (count >= 4) {
    __m128i v = _mm_set1_epi32((int)bgra);
    for (; i + 4 <= count; i += 4) {
      _mm_storeu_si128((__m128i *)(dst + i), v);
    }
  }
#endif
  for (; i < count; i++) {
    dst[i] = bgra;
  }
}

static inline void kgy_fill_span_alpha_bgra(
  uint32_t *dst,
  int32_t count,
  uint32_t sr,
  uint32_t sg,
  uint32_t sb,
  uint32_t a
) {
  if (count <= 0 || a == 0U) return;
  if (a >= 255U) {
    kgy_fill_span_opaque_bgra(dst, count, kgy_pack_bgra((uint8_t)sr, (uint8_t)sg, (uint8_t)sb, 255U));
    return;
  }
  uint32_t inv = 255U - a;
  int32_t i = 0;
#if KGY_CPU_HAS_SSE2
  if (count >= 4) {
    const __m128i zero = _mm_setzero_si128();
    const __m128i c128 = _mm_set1_epi16(128);
    const __m128i inv_v = _mm_set1_epi16((short)inv);
    /* Lane order in BGRA pixel: [B, G, R, A] */
    const __m128i src_a = _mm_set_epi16(
      (short)(255U * a), (short)(sr * a), (short)(sg * a), (short)(sb * a),
      (short)(255U * a), (short)(sr * a), (short)(sg * a), (short)(sb * a)
    );
    const __m128i alpha_ff = _mm_set1_epi32((int)0xFF000000U);
    for (; i + 4 <= count; i += 4) {
      __m128i dpx = _mm_loadu_si128((const __m128i *)(dst + i));
      __m128i lo = _mm_unpacklo_epi8(dpx, zero);
      __m128i hi = _mm_unpackhi_epi8(dpx, zero);

      __m128i t_lo = _mm_add_epi16(_mm_add_epi16(src_a, _mm_mullo_epi16(lo, inv_v)), c128);
      __m128i o_lo = _mm_srli_epi16(_mm_add_epi16(t_lo, _mm_srli_epi16(t_lo, 8)), 8);

      __m128i t_hi = _mm_add_epi16(_mm_add_epi16(src_a, _mm_mullo_epi16(hi, inv_v)), c128);
      __m128i o_hi = _mm_srli_epi16(_mm_add_epi16(t_hi, _mm_srli_epi16(t_hi, 8)), 8);

      __m128i packed = _mm_or_si128(_mm_packus_epi16(o_lo, o_hi), alpha_ff);
      _mm_storeu_si128((__m128i *)(dst + i), packed);
    }
  }
#endif
  uint32_t sb_a = sb * a;
  uint32_t sg_a = sg * a;
  uint32_t sr_a = sr * a;
  uint8_t *p = (uint8_t *)(dst + i);
  for (; i < count; i++, p += 4) {
    p[0] = (uint8_t)kgy_div255_round(sb_a + (uint32_t)p[0] * inv);
    p[1] = (uint8_t)kgy_div255_round(sg_a + (uint32_t)p[1] * inv);
    p[2] = (uint8_t)kgy_div255_round(sr_a + (uint32_t)p[2] * inv);
    p[3] = 255U;
  }
}

static inline float kgy_rounded_box_sdf(
  float px,
  float py,
  float cx,
  float cy,
  float half_w,
  float half_h,
  float r
) {
  float qx = fabsf(px - cx) - (half_w - r);
  float qy = fabsf(py - cy) - (half_h - r);
  float ox = qx > 0.0f ? qx : 0.0f;
  float oy = qy > 0.0f ? qy : 0.0f;
  float outside = sqrtf(ox * ox + oy * oy);
  float m = qx > qy ? qx : qy;
  float inside = m < 0.0f ? m : 0.0f;
  return outside + inside - r;
}

static inline float kgy_erf_approx(float x) {
  float s = x < 0.0f ? -1.0f : 1.0f;
  float a = fabsf(x);
  float t = 1.0f + (0.278393f + (0.230389f + (0.000972f + 0.078108f * a) * a) * a) * a;
  float t2 = t * t;
  return s - s / (t2 * t2);
}

/* ========================================================================= */
/* Decoded Quad & Persistent CPU Rasterizer State                            */
/* ========================================================================= */

static inline void kgy_blend_pixel_bgra_mode(
  uint8_t *dst,
  uint32_t sr,
  uint32_t sg,
  uint32_t sb,
  uint32_t a,
  uint8_t additive
) {
  if (a == 0U) return;
  if (additive) {
    uint32_t nb = (uint32_t)dst[0] + kgy_div255_round(sb * a);
    uint32_t ng = (uint32_t)dst[1] + kgy_div255_round(sg * a);
    uint32_t nr = (uint32_t)dst[2] + kgy_div255_round(sr * a);
    dst[0] = (uint8_t)(nb > 255U ? 255U : nb);
    dst[1] = (uint8_t)(ng > 255U ? 255U : ng);
    dst[2] = (uint8_t)(nr > 255U ? 255U : nr);
    dst[3] = 255U;
    return;
  }
  kgy_blend_pixel_bgra_u8(dst, sr, sg, sb, a);
}

static inline float kgy_clip_mask_cpu(
  float px,
  float py,
  float clx,
  float cly,
  float clw,
  float clh,
  float clip_r
) {
  if (clip_r <= 0.01f) return 1.0f;
  float hw = clw * 0.5f;
  float hh = clh * 0.5f;
  float r = kgy_clamp_f32(clip_r, 0.0f, kgy_min_f32(hw, hh));
  float d = kgy_rounded_box_sdf(px, py, clx + hw, cly + hh, hw, hh, r);
  return kgy_clamp_f32(0.5f - d, 0.0f, 1.0f);
}

static inline float kgy_hash12_cpu(int32_t x, int32_t y) {
  uint32_t h = ((uint32_t)x * 374761393U) ^ ((uint32_t)y * 668265263U);
  h = (h ^ (h >> 13)) * 1274126177U;
  h = h ^ (h >> 16);
  return (float)(h & 0xFFFFU) / 65535.0f;
}

typedef struct {
  /* Integer clipped pixel bounding box [x0, x1) x [y0, y1) */
  int32_t x0, y0, x1, y1;
  /* Exact flat interior bounds where FillRect has cov == 1.0 (for occlusion culling) */
  int32_t flat_x0, flat_y0, flat_x1, flat_y1;
  /* Geometry */
  float rx, ry, rw, rh;
  float clx, cly, clw, clh;
  float cx, cy, half_w, half_h;
  float u0, v0, u1, v1;
  float radius;
  float param1; /* stroke_width for kind=1, sigma for kind=3/5, glow_rad for kind=6 */
  float eff_alpha;
  float eff_alpha_255;
  float color_r, color_g, color_b;
  float aux0, aux1, aux2, aux3;
  float rot_rad, rot_cos, rot_sin;
  float clip_radius;
  uint8_t r8, g8, b8, a8;
  uint8_t kind; /* 0=fill, 1=stroke, 2=glyph, 3=shadow, 4=image_rgba, 5=inset, 6=glow */
  uint8_t fast_1to1;
  uint8_t opaque_flat_cover;
  uint8_t flags; /* bit0=additive, bit1=rounded_clip, bit2=rotated, bit3=gradient */
  /* Cached 1:1 atlas coordinates for fast glyphs / images */
  int32_t atlas_x, atlas_y, atlas_w_px, atlas_h_px;
  int32_t rx_i, ry_i;
} KgyCpuQuad;

typedef struct {
  uint8_t *bgra_buf;
  int32_t phys_w;
  int32_t phys_h;
  uint32_t bg_bgra;
  int32_t clear_bg;
  const KgyCpuQuad *quads;
  const int32_t *band_offsets;
  const int32_t *band_quads;
  const uint64_t *band_xmasks;
  const uint8_t *r8_atlas;
  int32_t r8_w;
  int32_t r8_h;
  const uint8_t *rgba_atlas;
  int32_t rgba_w;
  int32_t rgba_h;
  int32_t tiles_x;
  int32_t tiles_y;
  const int32_t *dirty_tiles;
  int32_t dirty_count;
  volatile long next_tile;
} KgyCpuRenderJob;

struct KgyCpuRasterState {
  uint8_t *r8_atlas;
  int32_t r8_w;
  int32_t r8_h;
  uint8_t *rgba_atlas;
  int32_t rgba_w;
  int32_t rgba_h;

  struct {
    uint32_t id;
    int32_t w;
    int32_t h;
    uint8_t *rgba;
  } streams[KGY_MAX_STREAM_SURFACES];

  uint8_t *content_buf;
  int32_t content_buf_cap;

  KgyCpuQuad *quads;
  int32_t quads_cap;

  int32_t *band_counts;
  int32_t *band_offsets;
  int32_t bands_cap;

  int32_t *band_quads;
  uint64_t *band_xmasks;
  int32_t band_quads_cap;

  float *backdrop_tmp;
  float *backdrop_blr;
  int32_t backdrop_buf_cap;

  uint8_t *tile_dirty;
  int32_t *dirty_tiles;
  int32_t tiles_cap;

  int32_t last_w;
  int32_t last_h;
  int32_t has_valid_frame;
};

/* ========================================================================= */
/* Global Reusable OS Worker Thread Pool                                     */
/* ========================================================================= */

static inline int32_t kgy_atomic_inc_tile(volatile long *p) {
#if defined(_WIN32)
  return (int32_t)InterlockedExchangeAdd(p, 1);
#else
  return (int32_t)__sync_fetch_and_add(p, 1);
#endif
}

static void kgy_rasterize_tile(const KgyCpuRenderJob *job, int32_t tile_id);

static void kgy_worker_drain_job(KgyCpuRenderJob *job) {
  for (;;) {
    int32_t idx = kgy_atomic_inc_tile(&job->next_tile);
    if (idx >= job->dirty_count) break;
    kgy_rasterize_tile(job, job->dirty_tiles[idx]);
  }
}

typedef struct {
  int initialized;
  int num_workers; /* excluding main thread */
  int total_threads;
  KgyCpuRenderJob *active_job;
  uint64_t generation;
  int active_workers;
#if defined(_WIN32)
  CRITICAL_SECTION mu;
  CONDITION_VARIABLE cv_start;
  CONDITION_VARIABLE cv_done;
  CRITICAL_SECTION dispatch_mu;
  HANDLE threads[KGY_MAX_POOL_WORKERS];
#else
  pthread_mutex_t mu;
  pthread_cond_t cv_start;
  pthread_cond_t cv_done;
  pthread_mutex_t dispatch_mu;
  pthread_t threads[KGY_MAX_POOL_WORKERS];
#endif
} KgyCpuThreadPool;

static KgyCpuThreadPool g_kgy_pool;

static int kgy_detect_thread_count(void) {
  const char *env = getenv("KAGUYA_CPU_THREADS");
  if (env && env[0]) {
    int n = atoi(env);
    if (n >= 1 && n <= KGY_MAX_POOL_WORKERS + 1) return n;
  }
  int cores = 1;
#if defined(_WIN32)
  SYSTEM_INFO si;
  GetSystemInfo(&si);
  cores = (int)si.dwNumberOfProcessors;
#else
  long n = sysconf(_SC_NPROCESSORS_ONLN);
  cores = n > 0 ? (int)n : 1;
#endif
  if (cores < 1) cores = 1;
  if (cores > KGY_MAX_POOL_WORKERS + 1) cores = KGY_MAX_POOL_WORKERS + 1;
  return cores;
}

#if defined(_WIN32)
static DWORD WINAPI kgy_pool_worker_main(LPVOID arg) {
  (void)arg;
  uint64_t seen_gen = 0;
  for (;;) {
    EnterCriticalSection(&g_kgy_pool.mu);
    while (g_kgy_pool.generation == seen_gen) {
      SleepConditionVariableCS(&g_kgy_pool.cv_start, &g_kgy_pool.mu, INFINITE);
    }
    seen_gen = g_kgy_pool.generation;
    KgyCpuRenderJob *job = g_kgy_pool.active_job;
    LeaveCriticalSection(&g_kgy_pool.mu);

    if (job) {
      kgy_worker_drain_job(job);
    }

    EnterCriticalSection(&g_kgy_pool.mu);
    g_kgy_pool.active_workers--;
    if (g_kgy_pool.active_workers == 0) {
      WakeConditionVariable(&g_kgy_pool.cv_done);
    }
    LeaveCriticalSection(&g_kgy_pool.mu);
  }
  return 0;
}

static INIT_ONCE g_kgy_pool_once = INIT_ONCE_STATIC_INIT;

static BOOL CALLBACK kgy_pool_init_once(PINIT_ONCE once, PVOID param, PVOID *ctx) {
  (void)once;
  (void)param;
  (void)ctx;
  InitializeCriticalSection(&g_kgy_pool.mu);
  InitializeCriticalSection(&g_kgy_pool.dispatch_mu);
  InitializeConditionVariable(&g_kgy_pool.cv_start);
  InitializeConditionVariable(&g_kgy_pool.cv_done);
  g_kgy_pool.total_threads = kgy_detect_thread_count();
  g_kgy_pool.num_workers = g_kgy_pool.total_threads > 1 ? g_kgy_pool.total_threads - 1 : 0;
  int started = 0;
  for (int i = 0; i < g_kgy_pool.num_workers; i++) {
    HANDLE h = CreateThread(NULL, 0, kgy_pool_worker_main, NULL, 0, NULL);
    if (h) {
      g_kgy_pool.threads[started++] = h;
    }
  }
  g_kgy_pool.num_workers = started;
  g_kgy_pool.total_threads = started + 1;
  g_kgy_pool.initialized = 1;
  return TRUE;
}

static void kgy_pool_dispatch(KgyCpuRenderJob *job) {
  InitOnceExecuteOnce(&g_kgy_pool_once, kgy_pool_init_once, NULL, NULL);
  if (g_kgy_pool.num_workers <= 0 || job->dirty_count <= 2) {
    kgy_worker_drain_job(job);
    return;
  }
  EnterCriticalSection(&g_kgy_pool.dispatch_mu);
  EnterCriticalSection(&g_kgy_pool.mu);
  g_kgy_pool.active_job = job;
  g_kgy_pool.active_workers = g_kgy_pool.num_workers;
  g_kgy_pool.generation++;
  WakeAllConditionVariable(&g_kgy_pool.cv_start);
  LeaveCriticalSection(&g_kgy_pool.mu);

  /* Main thread participates as worker 0 */
  kgy_worker_drain_job(job);

  EnterCriticalSection(&g_kgy_pool.mu);
  while (g_kgy_pool.active_workers > 0) {
    SleepConditionVariableCS(&g_kgy_pool.cv_done, &g_kgy_pool.mu, INFINITE);
  }
  g_kgy_pool.active_job = NULL;
  LeaveCriticalSection(&g_kgy_pool.mu);
  LeaveCriticalSection(&g_kgy_pool.dispatch_mu);
}
#else
static void *kgy_pool_worker_main(void *arg) {
  (void)arg;
  uint64_t seen_gen = 0;
  for (;;) {
    pthread_mutex_lock(&g_kgy_pool.mu);
    while (g_kgy_pool.generation == seen_gen) {
      pthread_cond_wait(&g_kgy_pool.cv_start, &g_kgy_pool.mu);
    }
    seen_gen = g_kgy_pool.generation;
    KgyCpuRenderJob *job = g_kgy_pool.active_job;
    pthread_mutex_unlock(&g_kgy_pool.mu);

    if (job) {
      kgy_worker_drain_job(job);
    }

    pthread_mutex_lock(&g_kgy_pool.mu);
    g_kgy_pool.active_workers--;
    if (g_kgy_pool.active_workers == 0) {
      pthread_cond_signal(&g_kgy_pool.cv_done);
    }
    pthread_mutex_unlock(&g_kgy_pool.mu);
  }
  return NULL;
}

static pthread_once_t g_kgy_pool_once = PTHREAD_ONCE_INIT;

static void kgy_pool_init_once(void) {
  pthread_mutex_init(&g_kgy_pool.mu, NULL);
  pthread_mutex_init(&g_kgy_pool.dispatch_mu, NULL);
  pthread_cond_init(&g_kgy_pool.cv_start, NULL);
  pthread_cond_init(&g_kgy_pool.cv_done, NULL);
  g_kgy_pool.total_threads = kgy_detect_thread_count();
  g_kgy_pool.num_workers = g_kgy_pool.total_threads > 1 ? g_kgy_pool.total_threads - 1 : 0;
  int started = 0;
  for (int i = 0; i < g_kgy_pool.num_workers; i++) {
    if (pthread_create(&g_kgy_pool.threads[started], NULL, kgy_pool_worker_main, NULL) == 0) {
      pthread_detach(g_kgy_pool.threads[started]);
      started++;
    }
  }
  g_kgy_pool.num_workers = started;
  g_kgy_pool.total_threads = started + 1;
  g_kgy_pool.initialized = 1;
}

static void kgy_pool_dispatch(KgyCpuRenderJob *job) {
  pthread_once(&g_kgy_pool_once, kgy_pool_init_once);
  if (g_kgy_pool.num_workers <= 0 || job->dirty_count <= 2) {
    kgy_worker_drain_job(job);
    return;
  }
  pthread_mutex_lock(&g_kgy_pool.dispatch_mu);
  pthread_mutex_lock(&g_kgy_pool.mu);
  g_kgy_pool.active_job = job;
  g_kgy_pool.active_workers = g_kgy_pool.num_workers;
  g_kgy_pool.generation++;
  pthread_cond_broadcast(&g_kgy_pool.cv_start);
  pthread_mutex_unlock(&g_kgy_pool.mu);

  /* Main thread participates as worker 0 */
  kgy_worker_drain_job(job);

  pthread_mutex_lock(&g_kgy_pool.mu);
  while (g_kgy_pool.active_workers > 0) {
    pthread_cond_wait(&g_kgy_pool.cv_done, &g_kgy_pool.mu);
  }
  g_kgy_pool.active_job = NULL;
  pthread_mutex_unlock(&g_kgy_pool.mu);
  pthread_mutex_unlock(&g_kgy_pool.dispatch_mu);
}
#endif

/* ========================================================================= */
/* Per-Quad Tile Rasterizers (Exact Match to GPU Shader & engine_core)       */
/* ========================================================================= */

static void kgy_draw_fill_rect_tile(
  uint32_t *fb,
  int32_t stride,
  const KgyCpuQuad *q,
  int32_t x0,
  int32_t y0,
  int32_t x1,
  int32_t y1
) {
  uint32_t sr = q->r8;
  uint32_t sg = q->g8;
  uint32_t sb = q->b8;
  uint32_t base_a = q->a8;
  if (base_a == 0U) return;

  if (q->radius <= 0.01f) {
    for (int32_t py = y0; py < y1; py++) {
      kgy_fill_span_alpha_bgra(fb + py * stride + x0, x1 - x0, sr, sg, sb, base_a);
    }
    return;
  }

  float r = q->radius;
  int32_t edge_x0 = kgy_clamp_i32(kgy_ceil_f32(q->rx), x0, x1);
  int32_t edge_x1 = kgy_clamp_i32(kgy_floor_f32(q->rx + q->rw), edge_x0, x1);
  int32_t edge_y0 = kgy_clamp_i32(kgy_ceil_f32(q->ry), y0, y1);
  int32_t edge_y1 = kgy_clamp_i32(kgy_floor_f32(q->ry + q->rh), edge_y0, y1);
  int32_t in_x0 = kgy_clamp_i32(kgy_ceil_f32(q->rx + r - 0.5f), edge_x0, edge_x1);
  int32_t in_x1 = kgy_clamp_i32(kgy_floor_f32(q->rx + q->rw - r + 0.5f), in_x0, edge_x1);
  int32_t in_y0 = kgy_clamp_i32(kgy_ceil_f32(q->ry + r - 0.5f), edge_y0, edge_y1);
  int32_t in_y1 = kgy_clamp_i32(kgy_floor_f32(q->ry + q->rh - r + 0.5f), in_y0, edge_y1);

  float cx = q->cx, cy = q->cy, hw = q->half_w, hh = q->half_h;
  float ea255 = q->eff_alpha_255;

  for (int32_t py = y0; py < y1; py++) {
    float fy = (float)py + 0.5f;
    int32_t span_x0, span_x1;
    if (py >= in_y0 && py < in_y1) {
      span_x0 = edge_x0;
      span_x1 = edge_x1;
    } else if (py >= edge_y0 && py < edge_y1) {
      span_x0 = in_x0;
      span_x1 = in_x1;
    } else {
      span_x0 = x1;
      span_x1 = x1;
    }
    uint32_t *row = fb + py * stride;
    for (int32_t px = x0; px < span_x0; px++) {
      float d = kgy_rounded_box_sdf((float)px + 0.5f, fy, cx, cy, hw, hh, r);
      if (d < 0.5f) {
        float cov = kgy_clamp_f32(0.5f - d, 0.0f, 1.0f);
        uint32_t a = (uint32_t)(ea255 * cov + 0.5f);
        if (a > 0U) {
          kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, a);
        }
      }
    }
    if (span_x0 < span_x1) {
      kgy_fill_span_alpha_bgra(row + span_x0, span_x1 - span_x0, sr, sg, sb, base_a);
    }
    for (int32_t px = span_x1; px < x1; px++) {
      float d = kgy_rounded_box_sdf((float)px + 0.5f, fy, cx, cy, hw, hh, r);
      if (d < 0.5f) {
        float cov = kgy_clamp_f32(0.5f - d, 0.0f, 1.0f);
        uint32_t a = (uint32_t)(ea255 * cov + 0.5f);
        if (a > 0U) {
          kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, a);
        }
      }
    }
  }
}

static void kgy_draw_stroke_rect_tile(
  uint32_t *fb,
  int32_t stride,
  const KgyCpuQuad *q,
  int32_t x0,
  int32_t y0,
  int32_t x1,
  int32_t y1
) {
  float sw = q->param1;
  if (sw <= 0.0f || q->eff_alpha_255 < 0.5f) return;
  uint32_t sr = q->r8, sg = q->g8, sb = q->b8;
  float r = q->radius;
  float cx = q->cx, cy = q->cy, hw = q->half_w, hh = q->half_h;
  float ea255 = q->eff_alpha_255;

  float hole_margin = kgy_max_f32(r, sw + 1.0f);
  int32_t hole_y0 = kgy_clamp_i32(kgy_ceil_f32(q->ry + hole_margin - 0.5f), y0, y1);
  int32_t hole_y1 = kgy_clamp_i32(kgy_floor_f32(q->ry + q->rh - hole_margin + 0.5f), hole_y0, y1);
  int32_t hole_x0 = kgy_clamp_i32(kgy_ceil_f32(q->rx + sw + 0.5f), x0, x1);
  int32_t hole_x1 = kgy_clamp_i32(kgy_floor_f32(q->rx + q->rw - sw - 0.5f), hole_x0, x1);

  for (int32_t py = y0; py < y1; py++) {
    float fy = (float)py + 0.5f;
    int32_t skip_x0 = (py >= hole_y0 && py < hole_y1) ? hole_x0 : x1;
    int32_t skip_x1 = (py >= hole_y0 && py < hole_y1) ? hole_x1 : x1;
    uint32_t *row = fb + py * stride;
    for (int32_t px = x0; px < skip_x0; px++) {
      float d = kgy_rounded_box_sdf((float)px + 0.5f, fy, cx, cy, hw, hh, r);
      if (d <= 0.5f && d >= -sw - 0.5f) {
        float outer = kgy_clamp_f32(0.5f - d, 0.0f, 1.0f);
        float inner = kgy_clamp_f32(d + sw + 0.5f, 0.0f, 1.0f);
        uint32_t a = (uint32_t)(ea255 * kgy_min_f32(outer, inner) + 0.5f);
        if (a > 0U) {
          kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, a);
        }
      }
    }
    for (int32_t px = skip_x1; px < x1; px++) {
      float d = kgy_rounded_box_sdf((float)px + 0.5f, fy, cx, cy, hw, hh, r);
      if (d <= 0.5f && d >= -sw - 0.5f) {
        float outer = kgy_clamp_f32(0.5f - d, 0.0f, 1.0f);
        float inner = kgy_clamp_f32(d + sw + 0.5f, 0.0f, 1.0f);
        uint32_t a = (uint32_t)(ea255 * kgy_min_f32(outer, inner) + 0.5f);
        if (a > 0U) {
          kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, a);
        }
      }
    }
  }
}

static void kgy_draw_box_shadow_tile(
  uint32_t *fb,
  int32_t stride,
  const KgyCpuQuad *q,
  int32_t x0,
  int32_t y0,
  int32_t x1,
  int32_t y1
) {
  float ea255 = q->eff_alpha_255;
  if (ea255 < 0.5f) return;
  uint32_t sr = q->r8, sg = q->g8, sb = q->b8;
  float hw = q->half_w, hh = q->half_h;
  if (hw <= 0.0f || hh <= 0.0f) return;
  float cx = q->cx, cy = q->cy;
  float r = q->radius;
  float sigma = q->param1;

  if (sigma <= 0.05f) {
    for (int32_t py = y0; py < y1; py++) {
      float fy = (float)py + 0.5f;
      uint32_t *row = fb + py * stride;
      for (int32_t px = x0; px < x1; px++) {
        float d = kgy_rounded_box_sdf((float)px + 0.5f, fy, cx, cy, hw, hh, r);
        float cov = kgy_clamp_f32(0.5f - d, 0.0f, 1.0f);
        if (cov > 0.001f) {
          uint32_t a = (uint32_t)(ea255 * cov + 0.5f);
          if (a > 0U) kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, a);
        }
      }
    }
    return;
  }

  float inv_s = 1.0f / (1.41421356f * sigma);
  float flat_margin = 3.5f * sigma;
  float flat_half_x = hw - flat_margin;
  int32_t flat_x0 = flat_half_x > 0.0f ? kgy_clamp_i32(kgy_ceil_f32(cx - flat_half_x - 0.5f), x0, x1) : x1;
  int32_t flat_x1 = flat_half_x > 0.0f ? kgy_clamp_i32(kgy_floor_f32(cx + flat_half_x + 0.5f), flat_x0, x1) : flat_x0;
  float flat_half_y = hh - r - flat_margin;
  int32_t flat_y0 = flat_half_y > 0.0f ? kgy_clamp_i32(kgy_ceil_f32(cy - flat_half_y - 0.5f), y0, y1) : y1;
  int32_t flat_y1 = flat_half_y > 0.0f ? kgy_clamp_i32(kgy_floor_f32(cy + flat_half_y + 0.5f), flat_y0, y1) : flat_y0;

  /* Fast early-out: entire tile lies in the constant cov == 1.0 shadow interior -> 0 erf, 0 sqrt! */
  if (flat_x0 == x0 && flat_x1 == x1 && flat_y0 == y0 && flat_y1 == y1) {
    uint32_t a_full = (uint32_t)kgy_clamp_i32((int32_t)(ea255 + 0.5f), 0, 255);
    int32_t bw_full = x1 - x0;
    for (int32_t py = y0; py < y1; py++) {
      kgy_fill_span_alpha_bgra(fb + py * stride + x0, bw_full, sr, sg, sb, a_full);
    }
    return;
  }

  int32_t bw = x1 - x0;
  /* Tile width is at most KGY_TILE_SIZE (64); only compute sx_flat outside the flat interior! */
  float sx_flat[KGY_TILE_SIZE];
  for (int32_t px = x0; px < flat_x0; px++) {
    float rel_x = (float)px + 0.5f - cx;
    sx_flat[px - x0] = 0.5f * (kgy_erf_approx((rel_x + hw) * inv_s) - kgy_erf_approx((rel_x - hw) * inv_s));
  }
  for (int32_t px = flat_x1; px < x1; px++) {
    float rel_x = (float)px + 0.5f - cx;
    sx_flat[px - x0] = 0.5f * (kgy_erf_approx((rel_x + hw) * inv_s) - kgy_erf_approx((rel_x - hw) * inv_s));
  }

  if (r <= 0.01f) {
    for (int32_t py = y0; py < y1; py++) {
      float sy;
      if (py >= flat_y0 && py < flat_y1) {
        sy = 1.0f;
      } else {
        float rel_y = (float)py + 0.5f - cy;
        sy = 0.5f * (kgy_erf_approx((rel_y + hh) * inv_s) - kgy_erf_approx((rel_y - hh) * inv_s));
      }
      if (sy <= 0.001f) continue;
      float row_scale = ea255 * sy;
      uint32_t *row = fb + py * stride;
      for (int32_t px = x0; px < flat_x0; px++) {
        float cov = sx_flat[px - x0];
        if (cov > 0.001f) {
          int32_t a = kgy_clamp_i32((int32_t)(row_scale * cov + 0.5f), 0, 255);
          if (a > 0) kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, (uint32_t)a);
        }
      }
      if (flat_x0 < flat_x1) {
        int32_t a_mid = kgy_clamp_i32((int32_t)(row_scale + 0.5f), 0, 255);
        kgy_fill_span_alpha_bgra(row + flat_x0, flat_x1 - flat_x0, sr, sg, sb, (uint32_t)a_mid);
      }
      for (int32_t px = flat_x1; px < x1; px++) {
        float cov = sx_flat[px - x0];
        if (cov > 0.001f) {
          int32_t a = kgy_clamp_i32((int32_t)(row_scale * cov + 0.5f), 0, 255);
          if (a > 0) kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, (uint32_t)a);
        }
      }
    }
    return;
  }

  float span = 3.0f * sigma;
  uint32_t a_full_u32 = (uint32_t)kgy_clamp_i32((int32_t)(ea255 + 0.5f), 0, 255);

  for (int32_t py = y0; py < y1; py++) {
    uint32_t *row = fb + py * stride;
    /* Vertical flat middle band: all 4 slices are uncurved and w_sum == 1.0 -> 0 row erf, 0 sqrt! */
    if (py >= flat_y0 && py < flat_y1) {
      for (int32_t px = x0; px < flat_x0; px++) {
        float cov = sx_flat[px - x0];
        if (cov > 0.001f) {
          int32_t a = kgy_clamp_i32((int32_t)(ea255 * cov + 0.5f), 0, 255);
          if (a > 0) kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, (uint32_t)a);
        }
      }
      if (flat_x0 < flat_x1) {
        kgy_fill_span_alpha_bgra(row + flat_x0, flat_x1 - flat_x0, sr, sg, sb, a_full_u32);
      }
      for (int32_t px = flat_x1; px < x1; px++) {
        float cov = sx_flat[px - x0];
        if (cov > 0.001f) {
          int32_t a = kgy_clamp_i32((int32_t)(ea255 * cov + 0.5f), 0, 255);
          if (a > 0) kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, (uint32_t)a);
        }
      }
      continue;
    }

    float rel_y = (float)py + 0.5f - cy;
    float low = kgy_max_f32(-hh, rel_y - span);
    float high = kgy_min_f32(hh, rel_y + span);
    if (high <= low) continue;

    float step = (high - low) * 0.25f;
    float ya = low;
    float erf_prev = kgy_erf_approx((ya - rel_y) * inv_s);
    float wk[4], ck[4];
    int all_flat = 1;
    float c_min = hw;
    for (int k = 0; k < 4; k++) {
      float yb = ya + step;
      float erf_next = kgy_erf_approx((yb - rel_y) * inv_s);
      wk[k] = 0.5f * (erf_next - erf_prev);
      float ym = 0.5f * (ya + yb);
      float delta = kgy_min_f32(hh - r - fabsf(ym), 0.0f);
      if (delta < 0.0f) {
        all_flat = 0;
        float rad_sq = r * r - delta * delta;
        ck[k] = hw - r + (rad_sq > 0.0f ? sqrtf(rad_sq) : 0.0f);
      } else {
        ck[k] = hw;
      }
      if (ck[k] < c_min) c_min = ck[k];
      ya = yb;
      erf_prev = erf_next;
    }

    float w_sum = wk[0] + wk[1] + wk[2] + wk[3];
    if (w_sum <= 0.001f) continue;

    if (all_flat) {
      float row_scale = ea255 * w_sum;
      for (int32_t px = x0; px < flat_x0; px++) {
        float cov = sx_flat[px - x0];
        if (cov > 0.001f) {
          int32_t a = kgy_clamp_i32((int32_t)(row_scale * cov + 0.5f), 0, 255);
          if (a > 0) kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, (uint32_t)a);
        }
      }
      if (flat_x0 < flat_x1) {
        int32_t a_mid = kgy_clamp_i32((int32_t)(row_scale + 0.5f), 0, 255);
        kgy_fill_span_alpha_bgra(row + flat_x0, flat_x1 - flat_x0, sr, sg, sb, (uint32_t)a_mid);
      }
      for (int32_t px = flat_x1; px < x1; px++) {
        float cov = sx_flat[px - x0];
        if (cov > 0.001f) {
          int32_t a = kgy_clamp_i32((int32_t)(row_scale * cov + 0.5f), 0, 255);
          if (a > 0) kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, (uint32_t)a);
        }
      }
    } else {
      float mid_half = c_min - flat_margin;
      int32_t mx0 = mid_half > 0.0f ? kgy_clamp_i32(kgy_ceil_f32(cx - mid_half - 0.5f), x0, x1) : x1;
      int32_t mx1 = mid_half > 0.0f ? kgy_clamp_i32(kgy_floor_f32(cx + mid_half + 0.5f), mx0, x1) : mx0;
      for (int32_t px = x0; px < mx0; px++) {
        float rel_x = (float)px + 0.5f - cx;
        float acc = 0.5f * (
          wk[0] * (kgy_erf_approx((rel_x + ck[0]) * inv_s) - kgy_erf_approx((rel_x - ck[0]) * inv_s)) +
          wk[1] * (kgy_erf_approx((rel_x + ck[1]) * inv_s) - kgy_erf_approx((rel_x - ck[1]) * inv_s)) +
          wk[2] * (kgy_erf_approx((rel_x + ck[2]) * inv_s) - kgy_erf_approx((rel_x - ck[2]) * inv_s)) +
          wk[3] * (kgy_erf_approx((rel_x + ck[3]) * inv_s) - kgy_erf_approx((rel_x - ck[3]) * inv_s))
        );
        float cov = kgy_clamp_f32(acc, 0.0f, 1.0f);
        if (cov > 0.001f) {
          int32_t a = kgy_clamp_i32((int32_t)(ea255 * cov + 0.5f), 0, 255);
          if (a > 0) kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, (uint32_t)a);
        }
      }
      if (mx0 < mx1) {
        int32_t a_mid = kgy_clamp_i32((int32_t)(ea255 * kgy_clamp_f32(w_sum, 0.0f, 1.0f) + 0.5f), 0, 255);
        kgy_fill_span_alpha_bgra(row + mx0, mx1 - mx0, sr, sg, sb, (uint32_t)a_mid);
      }
      for (int32_t px = mx1; px < x1; px++) {
        float rel_x = (float)px + 0.5f - cx;
        float acc = 0.5f * (
          wk[0] * (kgy_erf_approx((rel_x + ck[0]) * inv_s) - kgy_erf_approx((rel_x - ck[0]) * inv_s)) +
          wk[1] * (kgy_erf_approx((rel_x + ck[1]) * inv_s) - kgy_erf_approx((rel_x - ck[1]) * inv_s)) +
          wk[2] * (kgy_erf_approx((rel_x + ck[2]) * inv_s) - kgy_erf_approx((rel_x - ck[2]) * inv_s)) +
          wk[3] * (kgy_erf_approx((rel_x + ck[3]) * inv_s) - kgy_erf_approx((rel_x - ck[3]) * inv_s))
        );
        float cov = kgy_clamp_f32(acc, 0.0f, 1.0f);
        if (cov > 0.001f) {
          int32_t a = kgy_clamp_i32((int32_t)(ea255 * cov + 0.5f), 0, 255);
          if (a > 0) kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, (uint32_t)a);
        }
      }
    }
  }
}

static void kgy_draw_glyph_tile(
  uint32_t *fb,
  int32_t stride,
  const KgyCpuRenderJob *job,
  const KgyCpuQuad *q,
  int32_t x0,
  int32_t y0,
  int32_t x1,
  int32_t y1
) {
  if (!job->r8_atlas || job->r8_w <= 0 || job->r8_h <= 0) return;
  uint32_t sr = q->r8, sg = q->g8, sb = q->b8;
  uint32_t base_a = q->a8;
  if (base_a == 0U) return;

  if (q->fast_1to1) {
    int32_t aw = job->r8_w;
    int32_t ah = job->r8_h;
    int32_t ax_off = q->atlas_x - q->rx_i;
    int32_t ay_off = q->atlas_y - q->ry_i;
    int32_t vx0 = x0;
    int32_t vx1 = x1;
    if (vx0 + ax_off < 0) vx0 = -ax_off;
    if (vx1 + ax_off > aw) vx1 = aw - ax_off;
    if (vx0 >= vx1) return;
#if KGY_CPU_HAS_SSE2
    const __m128i zero = _mm_setzero_si128();
    const __m128i c128 = _mm_set1_epi16(128);
    const __m128i c255 = _mm_set1_epi16(255);
    const __m128i src_col = _mm_set_epi16(
      255, (short)sr, (short)sg, (short)sb,
      255, (short)sr, (short)sg, (short)sb
    );
    const __m128i alpha_ff = _mm_set1_epi32((int)0xFF000000U);
#endif
    for (int32_t py = y0; py < y1; py++) {
      int32_t sy = py + ay_off;
      if (sy < 0 || sy >= ah) continue;
      const uint8_t *arow = job->r8_atlas + sy * aw + ax_off;
      uint32_t *row = fb + py * stride;
      int32_t px = vx0;
#if KGY_CPU_HAS_SSE2
      if (base_a == 255U) {
        for (; px + 4 <= vx1; px += 4) {
          uint32_t cov4 = 0U;
          memcpy(&cov4, arow + px, 4);
          if (cov4 == 0U) continue;
          uint32_t c0 = cov4 & 0xFFU;
          uint32_t c1 = (cov4 >> 8) & 0xFFU;
          uint32_t c2 = (cov4 >> 16) & 0xFFU;
          uint32_t c3 = (cov4 >> 24) & 0xFFU;
          __m128i dpx = _mm_loadu_si128((const __m128i *)(row + px));
          __m128i d_lo = _mm_unpacklo_epi8(dpx, zero);
          __m128i d_hi = _mm_unpackhi_epi8(dpx, zero);
          __m128i a_lo = _mm_set_epi16(
            (short)c1, (short)c1, (short)c1, (short)c1,
            (short)c0, (short)c0, (short)c0, (short)c0
          );
          __m128i a_hi = _mm_set_epi16(
            (short)c3, (short)c3, (short)c3, (short)c3,
            (short)c2, (short)c2, (short)c2, (short)c2
          );
          __m128i inv_lo = _mm_sub_epi16(c255, a_lo);
          __m128i inv_hi = _mm_sub_epi16(c255, a_hi);
          __m128i t_lo = _mm_add_epi16(
            _mm_add_epi16(_mm_mullo_epi16(src_col, a_lo), _mm_mullo_epi16(d_lo, inv_lo)),
            c128
          );
          __m128i o_lo = _mm_srli_epi16(_mm_add_epi16(t_lo, _mm_srli_epi16(t_lo, 8)), 8);
          __m128i t_hi = _mm_add_epi16(
            _mm_add_epi16(_mm_mullo_epi16(src_col, a_hi), _mm_mullo_epi16(d_hi, inv_hi)),
            c128
          );
          __m128i o_hi = _mm_srli_epi16(_mm_add_epi16(t_hi, _mm_srli_epi16(t_hi, 8)), 8);
          __m128i packed = _mm_or_si128(_mm_packus_epi16(o_lo, o_hi), alpha_ff);
          _mm_storeu_si128((__m128i *)(row + px), packed);
        }
      }
#endif
      for (; px < vx1; px++) {
        uint32_t cov_u8 = arow[px];
        if (cov_u8 == 0U) continue;
        uint32_t a = (base_a == 255U) ? cov_u8 : kgy_div255_round(base_a * cov_u8);
        if (a > 0U) {
          kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, a);
        }
      }
    }
    return;
  }

  /* Scaled glyph: bilinear sample from R8 atlas */
  float aw_f = (float)job->r8_w;
  float ah_f = (float)job->r8_h;
  float inv_rw = q->rw > 0.0f ? (1.0f / q->rw) : 0.0f;
  float inv_rh = q->rh > 0.0f ? (1.0f / q->rh) : 0.0f;
  float du = q->u1 - q->u0;
  float dv = q->v1 - q->v0;
  int32_t max_ax = job->r8_w - 1;
  int32_t max_ay = job->r8_h - 1;
  int32_t aw = job->r8_w;
  float ea_over_255 = q->eff_alpha;

  for (int32_t py = y0; py < y1; py++) {
    float tv = ((float)py + 0.5f - q->ry) * inv_rh;
    float sy = (q->v0 + tv * dv) * ah_f - 0.5f;
    int32_t ty0 = kgy_floor_f32(sy);
    float fy = sy - (float)ty0;
    int32_t cy0 = kgy_clamp_i32(ty0, 0, max_ay);
    int32_t cy1 = kgy_clamp_i32(ty0 + 1, 0, max_ay);
    const uint8_t *r0 = job->r8_atlas + cy0 * aw;
    const uint8_t *r1 = job->r8_atlas + cy1 * aw;
    uint32_t *row = fb + py * stride;
    for (int32_t px = x0; px < x1; px++) {
      float tu = ((float)px + 0.5f - q->rx) * inv_rw;
      float sx = (q->u0 + tu * du) * aw_f - 0.5f;
      int32_t tx0 = kgy_floor_f32(sx);
      float fx = sx - (float)tx0;
      int32_t cx0 = kgy_clamp_i32(tx0, 0, max_ax);
      int32_t cx1 = kgy_clamp_i32(tx0 + 1, 0, max_ax);
      float a00 = (float)r0[cx0];
      float a10 = (float)r0[cx1];
      float a01 = (float)r1[cx0];
      float a11 = (float)r1[cx1];
      float cov255 = (a00 * (1.0f - fx) + a10 * fx) * (1.0f - fy) +
                     (a01 * (1.0f - fx) + a11 * fx) * fy;
      uint32_t a = (uint32_t)kgy_clamp_i32((int32_t)(cov255 * ea_over_255 + 0.5f), 0, 255);
      if (a > 0U) {
        kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), sr, sg, sb, a);
      }
    }
  }
}

static void kgy_draw_image_rgba_tile(
  uint32_t *fb,
  int32_t stride,
  const KgyCpuRenderJob *job,
  const KgyCpuQuad *q,
  int32_t x0,
  int32_t y0,
  int32_t x1,
  int32_t y1
) {
  if (!job->rgba_atlas || job->rgba_w <= 0 || job->rgba_h <= 0) return;
  uint32_t base_a = q->a8;
  if (base_a == 0U) return;

  /* Fast 1:1 unrounded white-tinted premultiplied RGBA8 path */
  if (q->fast_1to1) {
    int32_t aw = job->rgba_w;
    int32_t ah = job->rgba_h;
    int32_t ax_off = q->atlas_x - q->rx_i;
    int32_t ay_off = q->atlas_y - q->ry_i;
    int32_t vx0 = x0;
    int32_t vx1 = x1;
    if (vx0 + ax_off < 0) vx0 = -ax_off;
    if (vx1 + ax_off > aw) vx1 = aw - ax_off;
    if (vx0 >= vx1) return;
#if KGY_CPU_HAS_SSE2
    const __m128i zero = _mm_setzero_si128();
    const __m128i c128 = _mm_set1_epi16(128);
    const __m128i c255 = _mm_set1_epi16(255);
    const __m128i mask_ga = _mm_set1_epi32((int)0xFF00FF00U);
    const __m128i mask_r  = _mm_set1_epi32(0x000000FF);
    const __m128i mask_b  = _mm_set1_epi32(0x00FF0000);
    const __m128i alpha_ff = _mm_set1_epi32((int)0xFF000000U);
#endif
    for (int32_t py = y0; py < y1; py++) {
      int32_t sy = py + ay_off;
      if (sy < 0 || sy >= ah) continue;
      const uint8_t *srow = job->rgba_atlas + (sy * aw + ax_off) * 4;
      uint8_t *drow = (uint8_t *)(fb + py * stride);
      int32_t px = vx0;
#if KGY_CPU_HAS_SSE2
      if (base_a == 255U) {
        for (; px + 4 <= vx1; px += 4) {
          __m128i srgba = _mm_loadu_si128((const __m128i *)(srow + px * 4));
          /* RGBA -> BGRA */
          __m128i sbgra = _mm_or_si128(
            _mm_and_si128(srgba, mask_ga),
            _mm_or_si128(
              _mm_slli_epi32(_mm_and_si128(srgba, mask_r), 16),
              _mm_srli_epi32(_mm_and_si128(srgba, mask_b), 16)
            )
          );
          __m128i dpx = _mm_loadu_si128((const __m128i *)(drow + px * 4));
          __m128i s_lo = _mm_unpacklo_epi8(sbgra, zero);
          __m128i s_hi = _mm_unpackhi_epi8(sbgra, zero);
          __m128i a_lo = _mm_shufflehi_epi16(_mm_shufflelo_epi16(s_lo, _MM_SHUFFLE(3, 3, 3, 3)), _MM_SHUFFLE(3, 3, 3, 3));
          __m128i a_hi = _mm_shufflehi_epi16(_mm_shufflelo_epi16(s_hi, _MM_SHUFFLE(3, 3, 3, 3)), _MM_SHUFFLE(3, 3, 3, 3));
          __m128i inv_lo = _mm_sub_epi16(c255, a_lo);
          __m128i inv_hi = _mm_sub_epi16(c255, a_hi);
          __m128i d_lo = _mm_unpacklo_epi8(dpx, zero);
          __m128i d_hi = _mm_unpackhi_epi8(dpx, zero);
          __m128i td_lo = _mm_add_epi16(_mm_mullo_epi16(d_lo, inv_lo), c128);
          __m128i sd_lo = _mm_srli_epi16(_mm_add_epi16(td_lo, _mm_srli_epi16(td_lo, 8)), 8);
          __m128i td_hi = _mm_add_epi16(_mm_mullo_epi16(d_hi, inv_hi), c128);
          __m128i sd_hi = _mm_srli_epi16(_mm_add_epi16(td_hi, _mm_srli_epi16(td_hi, 8)), 8);
          __m128i sd_packed = _mm_packus_epi16(sd_lo, sd_hi);
          __m128i out = _mm_or_si128(_mm_adds_epu8(sbgra, sd_packed), alpha_ff);
          _mm_storeu_si128((__m128i *)(drow + px * 4), out);
        }
      }
#endif
      for (; px < vx1; px++) {
        const uint8_t *sp = srow + px * 4;
        uint32_t pa = sp[3];
        if (pa == 0U) continue;
        uint8_t *dp = drow + px * 4;
        if (base_a == 255U) {
          if (pa == 255U) {
            dp[0] = sp[2];
            dp[1] = sp[1];
            dp[2] = sp[0];
            dp[3] = 255U;
          } else {
            uint32_t inv = 255U - pa;
            uint32_t ob = (uint32_t)sp[2] + kgy_div255_round((uint32_t)dp[0] * inv);
            uint32_t og = (uint32_t)sp[1] + kgy_div255_round((uint32_t)dp[1] * inv);
            uint32_t or_ = (uint32_t)sp[0] + kgy_div255_round((uint32_t)dp[2] * inv);
            dp[0] = (uint8_t)(ob > 255U ? 255U : ob);
            dp[1] = (uint8_t)(og > 255U ? 255U : og);
            dp[2] = (uint8_t)(or_ > 255U ? 255U : or_);
            dp[3] = 255U;
          }
        } else {
          uint32_t a = kgy_div255_round(pa * base_a);
          if (a == 0U) continue;
          uint32_t inv = 255U - a;
          uint32_t pb = kgy_div255_round((uint32_t)sp[2] * base_a);
          uint32_t pg = kgy_div255_round((uint32_t)sp[1] * base_a);
          uint32_t pr = kgy_div255_round((uint32_t)sp[0] * base_a);
          uint32_t ob = pb + kgy_div255_round((uint32_t)dp[0] * inv);
          uint32_t og = pg + kgy_div255_round((uint32_t)dp[1] * inv);
          uint32_t or_ = pr + kgy_div255_round((uint32_t)dp[2] * inv);
          dp[0] = (uint8_t)(ob > 255U ? 255U : ob);
          dp[1] = (uint8_t)(og > 255U ? 255U : og);
          dp[2] = (uint8_t)(or_ > 255U ? 255U : or_);
          dp[3] = 255U;
        }
      }
    }
    return;
  }

  /* Fast 16.16 fixed-point bilinear path for white-tinted images (SVG/Lottie/Emoji at 1.5x/2x HiDPI).
     Handles optional rounded-rect corners with 9-slice interior skipping so 98%+ pixels run zero sqrt! */
  int white_tint = (q->r8 == 255U && q->g8 == 255U && q->b8 == 255U);
  float aw_f = (float)job->rgba_w;
  float ah_f = (float)job->rgba_h;
  float inv_rw = q->rw > 0.0f ? (1.0f / q->rw) : 0.0f;
  float inv_rh = q->rh > 0.0f ? (1.0f / q->rh) : 0.0f;
  float du = q->u1 - q->u0;
  float dv = q->v1 - q->v0;
  int32_t max_ax = job->rgba_w - 1;
  int32_t max_ay = job->rgba_h - 1;
  int32_t aw = job->rgba_w;
  int has_radius = q->radius > 0.01f;
  float r = q->radius;
  float cx = q->cx, cy = q->cy, hw = q->half_w, hh = q->half_h;

  if (white_tint) {
    float sx_start_f = (q->u0 + ((float)x0 + 0.5f - q->rx) * inv_rw * du) * aw_f - 0.5f;
    float dsx_f = inv_rw * du * aw_f;
    int32_t sx_start_fp = (int32_t)(sx_start_f * 65536.0f);
    int32_t dsx_fp = (int32_t)(dsx_f * 65536.0f);

    int32_t edge_x0 = x0, edge_x1 = x1, edge_y0 = y0, edge_y1 = y1;
    int32_t in_x0 = x0, in_x1 = x1, in_y0 = y0, in_y1 = y1;
    if (has_radius) {
      edge_x0 = kgy_clamp_i32(kgy_ceil_f32(q->rx), x0, x1);
      edge_x1 = kgy_clamp_i32(kgy_floor_f32(q->rx + q->rw), edge_x0, x1);
      edge_y0 = kgy_clamp_i32(kgy_ceil_f32(q->ry), y0, y1);
      edge_y1 = kgy_clamp_i32(kgy_floor_f32(q->ry + q->rh), edge_y0, y1);
      in_x0 = kgy_clamp_i32(kgy_ceil_f32(q->rx + r - 0.5f), edge_x0, edge_x1);
      in_x1 = kgy_clamp_i32(kgy_floor_f32(q->rx + q->rw - r + 0.5f), in_x0, edge_x1);
      in_y0 = kgy_clamp_i32(kgy_ceil_f32(q->ry + r - 0.5f), edge_y0, edge_y1);
      in_y1 = kgy_clamp_i32(kgy_floor_f32(q->ry + q->rh - r + 0.5f), in_y0, edge_y1);
    }

    for (int32_t py = y0; py < y1; py++) {
      float fy_px = (float)py + 0.5f;
      float sy_f = (q->v0 + (fy_px - q->ry) * inv_rh * dv) * ah_f - 0.5f;
      int32_t ty0 = kgy_floor_f32(sy_f);
      uint32_t fy_w = (uint32_t)kgy_clamp_i32((int32_t)((sy_f - (float)ty0) * 256.0f + 0.5f), 0, 256);
      uint32_t ify_w = 256U - fy_w;
      int32_t cy0 = kgy_clamp_i32(ty0, 0, max_ay);
      int32_t cy1 = kgy_clamp_i32(ty0 + 1, 0, max_ay);
      const uint8_t *r0 = job->rgba_atlas + cy0 * aw * 4;
      const uint8_t *r1 = job->rgba_atlas + cy1 * aw * 4;
      uint8_t *drow = (uint8_t *)(fb + py * stride);

      int32_t flat_s0 = x0, flat_s1 = x1;
      if (has_radius) {
        if (py >= in_y0 && py < in_y1) {
          flat_s0 = edge_x0;
          flat_s1 = edge_x1;
        } else if (py >= edge_y0 && py < edge_y1) {
          flat_s0 = in_x0;
          flat_s1 = in_x1;
        } else {
          flat_s0 = x1;
          flat_s1 = x1;
        }
      }

      int32_t sx_fp = sx_start_fp;
      for (int32_t px = x0; px < x1; px++, sx_fp += dsx_fp) {
        uint32_t eff_a = base_a;
        if (has_radius && (px < flat_s0 || px >= flat_s1)) {
          float d = kgy_rounded_box_sdf((float)px + 0.5f, fy_px, cx, cy, hw, hh, r);
          float mask = kgy_clamp_f32(0.5f - d, 0.0f, 1.0f);
          if (mask <= 0.001f) continue;
          eff_a = (uint32_t)(q->eff_alpha_255 * mask + 0.5f);
          if (eff_a == 0U) continue;
        }
        int32_t tx0 = sx_fp >> 16;
        uint32_t fx_w = (uint32_t)((sx_fp >> 8) & 0xFF);
        int32_t cx0 = kgy_clamp_i32(tx0, 0, max_ax);
        int32_t cx1 = kgy_clamp_i32(tx0 + 1, 0, max_ax);
        const uint8_t *p00 = r0 + cx0 * 4;
        const uint8_t *p10 = r0 + cx1 * 4;
        const uint8_t *p01 = r1 + cx0 * 4;
        const uint8_t *p11 = r1 + cx1 * 4;
        if ((p00[3] | p10[3] | p01[3] | p11[3]) == 0U) continue;

        uint32_t ifx_w = 256U - fx_w;
        uint32_t w00 = ifx_w * ify_w;
        uint32_t w10 = fx_w * ify_w;
        uint32_t w01 = ifx_w * fy_w;
        uint32_t w11 = fx_w * fy_w;

        uint32_t pa = (p00[3] * w00 + p10[3] * w10 + p01[3] * w01 + p11[3] * w11 + 32768U) >> 16;
        if (pa == 0U) continue;
        uint32_t pr = (p00[0] * w00 + p10[0] * w10 + p01[0] * w01 + p11[0] * w11 + 32768U) >> 16;
        uint32_t pg = (p00[1] * w00 + p10[1] * w10 + p01[1] * w01 + p11[1] * w11 + 32768U) >> 16;
        uint32_t pb = (p00[2] * w00 + p10[2] * w10 + p01[2] * w01 + p11[2] * w11 + 32768U) >> 16;

        uint8_t *dp = drow + px * 4;
        if (eff_a >= 255U) {
          if (pa >= 255U) {
            dp[0] = (uint8_t)pb;
            dp[1] = (uint8_t)pg;
            dp[2] = (uint8_t)pr;
            dp[3] = 255U;
          } else {
            uint32_t inv = 255U - pa;
            uint32_t ob = pb + kgy_div255_round((uint32_t)dp[0] * inv);
            uint32_t og = pg + kgy_div255_round((uint32_t)dp[1] * inv);
            uint32_t or_ = pr + kgy_div255_round((uint32_t)dp[2] * inv);
            dp[0] = (uint8_t)(ob > 255U ? 255U : ob);
            dp[1] = (uint8_t)(og > 255U ? 255U : og);
            dp[2] = (uint8_t)(or_ > 255U ? 255U : or_);
            dp[3] = 255U;
          }
        } else {
          uint32_t a = kgy_div255_round(pa * eff_a);
          if (a == 0U) continue;
          uint32_t inv = 255U - a;
          uint32_t ob = kgy_div255_round(pb * eff_a) + kgy_div255_round((uint32_t)dp[0] * inv);
          uint32_t og = kgy_div255_round(pg * eff_a) + kgy_div255_round((uint32_t)dp[1] * inv);
          uint32_t or_ = kgy_div255_round(pr * eff_a) + kgy_div255_round((uint32_t)dp[2] * inv);
          dp[0] = (uint8_t)(ob > 255U ? 255U : ob);
          dp[1] = (uint8_t)(og > 255U ? 255U : og);
          dp[2] = (uint8_t)(or_ > 255U ? 255U : or_);
          dp[3] = 255U;
        }
      }
    }
    return;
  }

  /* General bilinear + optional rounded mask + tint path (exact match to HLSL/GLSL) */
  float cr = q->color_r, cg = q->color_g, cb = q->color_b, ca = q->eff_alpha;

  for (int32_t py = y0; py < y1; py++) {
    float fy_px = (float)py + 0.5f;
    float tv = (fy_px - q->ry) * inv_rh;
    float sy = (q->v0 + tv * dv) * ah_f - 0.5f;
    int32_t ty0 = kgy_floor_f32(sy);
    float fy = sy - (float)ty0;
    int32_t cy0 = kgy_clamp_i32(ty0, 0, max_ay);
    int32_t cy1 = kgy_clamp_i32(ty0 + 1, 0, max_ay);
    const uint8_t *r0 = job->rgba_atlas + cy0 * aw * 4;
    const uint8_t *r1 = job->rgba_atlas + cy1 * aw * 4;
    uint8_t *drow = (uint8_t *)(fb + py * stride);

    for (int32_t px = x0; px < x1; px++) {
      float fx_px = (float)px + 0.5f;
      float mask = 1.0f;
      if (has_radius) {
        float d = kgy_rounded_box_sdf(fx_px, fy_px, cx, cy, hw, hh, r);
        mask = kgy_clamp_f32(0.5f - d, 0.0f, 1.0f);
        if (mask <= 0.001f) continue;
      }
      float tu = (fx_px - q->rx) * inv_rw;
      float sx = (q->u0 + tu * du) * aw_f - 0.5f;
      int32_t tx0 = kgy_floor_f32(sx);
      float fx = sx - (float)tx0;
      int32_t cx0 = kgy_clamp_i32(tx0, 0, max_ax);
      int32_t cx1 = kgy_clamp_i32(tx0 + 1, 0, max_ax);
      const uint8_t *p00 = r0 + cx0 * 4;
      const uint8_t *p10 = r0 + cx1 * 4;
      const uint8_t *p01 = r1 + cx0 * 4;
      const uint8_t *p11 = r1 + cx1 * 4;
      float w00 = (1.0f - fx) * (1.0f - fy);
      float w10 = fx * (1.0f - fy);
      float w01 = (1.0f - fx) * fy;
      float w11 = fx * fy;
      float scale = ca * mask;
      float pa = ((float)p00[3] * w00 + (float)p10[3] * w10 + (float)p01[3] * w01 + (float)p11[3] * w11) * scale;
      if (pa <= 0.25f) continue;
      float pr = ((float)p00[0] * w00 + (float)p10[0] * w10 + (float)p01[0] * w01 + (float)p11[0] * w11) * cr * scale;
      float pg = ((float)p00[1] * w00 + (float)p10[1] * w10 + (float)p01[1] * w01 + (float)p11[1] * w11) * cg * scale;
      float pb = ((float)p00[2] * w00 + (float)p10[2] * w10 + (float)p01[2] * w01 + (float)p11[2] * w11) * cb * scale;
      float inv = 1.0f - kgy_clamp_f32(pa * (1.0f / 255.0f), 0.0f, 1.0f);
      uint8_t *dp = drow + px * 4;
      dp[0] = (uint8_t)kgy_clamp_i32((int32_t)(pb + (float)dp[0] * inv + 0.5f), 0, 255);
      dp[1] = (uint8_t)kgy_clamp_i32((int32_t)(pg + (float)dp[1] * inv + 0.5f), 0, 255);
      dp[2] = (uint8_t)kgy_clamp_i32((int32_t)(pr + (float)dp[2] * inv + 0.5f), 0, 255);
      dp[3] = 255U;
    }
  }
}

static void kgy_draw_ex_shape_tile(
  uint32_t *fb,
  int32_t stride,
  const KgyCpuQuad *q,
  int32_t x0,
  int32_t y0,
  int32_t x1,
  int32_t y1
) {
  int is_stroke = (q->kind == 1);
  int has_grad = (q->flags & 8) != 0;
  int grad_type = has_grad ? (int)(q->v1 + 0.5f) : 0;
  float gdx = (grad_type == 1) ? cosf(q->u1) : 0.0f;
  float gdy = (grad_type == 1) ? sinf(q->u1) : 0.0f;
  uint8_t additive = (q->flags & 1) ? 1 : 0;
  int has_rot = (q->flags & 4) != 0;
  int has_rc = (q->flags & 2) != 0;
  float inv_rw = q->rw > 0.0f ? (1.0f / q->rw) : 0.0f;
  float inv_rh = q->rh > 0.0f ? (1.0f / q->rh) : 0.0f;
  for (int32_t py = y0; py < y1; py++) {
    float fy = (float)py + 0.5f;
    uint32_t *row = fb + py * stride;
    for (int32_t px = x0; px < x1; px++) {
      float fx = (float)px + 0.5f;
      float cm = has_rc ? kgy_clip_mask_cpu(fx, fy, q->clx, q->cly, q->clw, q->clh, q->clip_radius) : 1.0f;
      if (cm <= 0.001f) continue;
      float lx = fx, ly = fy;
      if (has_rot) {
        float dx = fx - q->cx;
        float dy = fy - q->cy;
        lx = q->cx + dx * q->rot_cos + dy * q->rot_sin;
        ly = q->cy - dx * q->rot_sin + dy * q->rot_cos;
      }
      float d = kgy_rounded_box_sdf(lx, ly, q->cx, q->cy, q->half_w, q->half_h, q->radius);
      float cov = 0.0f;
      if (is_stroke) {
        float outer = kgy_clamp_f32(0.5f - d, 0.0f, 1.0f);
        float inner = kgy_clamp_f32(d + q->param1 + 0.5f, 0.0f, 1.0f);
        cov = kgy_min_f32(outer, inner) * cm;
      } else {
        cov = kgy_clamp_f32(0.5f - d, 0.0f, 1.0f) * cm;
      }
      if (cov <= 0.001f) continue;
      float cr = q->color_r, cg = q->color_g, cb = q->color_b, ca = q->eff_alpha;
      if (grad_type > 0) {
        float ux = (lx - q->rx) * inv_rw;
        float uy = (ly - q->ry) * inv_rh;
        float t = 0.0f;
        if (grad_type == 1) {
          t = kgy_clamp_f32((ux - 0.5f) * gdx + (uy - 0.5f) * gdy + 0.5f, 0.0f, 1.0f);
        } else {
          float gx = (ux - 0.5f) * 2.0f;
          float gy = (uy - 0.5f) * 2.0f;
          t = kgy_clamp_f32(sqrtf(gx * gx + gy * gy), 0.0f, 1.0f);
        }
        float inv_t = 1.0f - t;
        cr = cr * inv_t + q->aux0 * t;
        cg = cg * inv_t + q->aux1 * t;
        cb = cb * inv_t + q->aux2 * t;
        ca = ca * inv_t + q->aux3 * t;
      }
      uint32_t a = (uint32_t)kgy_clamp_i32((int32_t)(ca * cov * 255.0f + 0.5f), 0, 255);
      if (a > 0U) {
        kgy_blend_pixel_bgra_mode(
          (uint8_t *)(row + px),
          (uint32_t)kgy_clamp_i32((int32_t)(cr * 255.0f + 0.5f), 0, 255),
          (uint32_t)kgy_clamp_i32((int32_t)(cg * 255.0f + 0.5f), 0, 255),
          (uint32_t)kgy_clamp_i32((int32_t)(cb * 255.0f + 0.5f), 0, 255),
          a,
          additive
        );
      }
    }
  }
}

static float kgy_box_shadow_eval_cpu(float px, float py, float rx, float ry, float rw, float rh, float radius, float sigma) {
  float hw = rw * 0.5f, hh = rh * 0.5f;
  if (hw <= 0.0f || hh <= 0.0f) return 0.0f;
  float cx = rx + hw, cy = ry + hh;
  float r = kgy_clamp_f32(radius, 0.0f, kgy_min_f32(hw, hh));
  if (sigma <= 0.05f) {
    return kgy_clamp_f32(0.5f - kgy_rounded_box_sdf(px, py, cx, cy, hw, hh, r), 0.0f, 1.0f);
  }
  float rel_x = px - cx, rel_y = py - cy;
  float inv_s = 1.0f / (1.41421356f * sigma);
  if (r <= 0.01f) {
    float sx = 0.5f * (kgy_erf_approx((rel_x + hw) * inv_s) - kgy_erf_approx((rel_x - hw) * inv_s));
    float sy = 0.5f * (kgy_erf_approx((rel_y + hh) * inv_s) - kgy_erf_approx((rel_y - hh) * inv_s));
    return kgy_clamp_f32(sx * sy, 0.0f, 1.0f);
  }
  float span = 3.0f * sigma;
  float low = kgy_max_f32(-hh, rel_y - span);
  float high = kgy_min_f32(hh, rel_y + span);
  if (high <= low) return 0.0f;
  float step_y = (high - low) * 0.25f;
  float acc = 0.0f, ya = low;
  float erf_prev = kgy_erf_approx((ya - rel_y) * inv_s);
  for (int i = 0; i < 4; i++) {
    float yb = ya + step_y;
    float erf_next = kgy_erf_approx((yb - rel_y) * inv_s);
    float w = 0.5f * (erf_next - erf_prev);
    float ym = 0.5f * (ya + yb);
    float delta = kgy_min_f32(hh - r - fabsf(ym), 0.0f);
    float curved = hw - r + sqrtf(kgy_max_f32(0.0f, r * r - delta * delta));
    float sx = 0.5f * (kgy_erf_approx((rel_x + curved) * inv_s) - kgy_erf_approx((rel_x - curved) * inv_s));
    acc += sx * w;
    ya = yb;
    erf_prev = erf_next;
  }
  return kgy_clamp_f32(acc, 0.0f, 1.0f);
}

static void kgy_draw_inset_shadow_tile(
  uint32_t *fb,
  int32_t stride,
  const KgyCpuQuad *q,
  int32_t x0,
  int32_t y0,
  int32_t x1,
  int32_t y1
) {
  int has_rot = (q->flags & 4) != 0;
  int has_rc = (q->flags & 2) != 0;
  float ox = q->u1, oy = q->v1, spread = q->aux0;
  float irx = q->rx + ox + spread, iry = q->ry + oy + spread;
  float irw = kgy_max_f32(0.0f, q->rw - spread * 2.0f);
  float irh = kgy_max_f32(0.0f, q->rh - spread * 2.0f);
  float ir = kgy_max_f32(0.0f, q->radius - spread);
  for (int32_t py = y0; py < y1; py++) {
    float fy = (float)py + 0.5f;
    uint32_t *row = fb + py * stride;
    for (int32_t px = x0; px < x1; px++) {
      float fx = (float)px + 0.5f;
      float cm = has_rc ? kgy_clip_mask_cpu(fx, fy, q->clx, q->cly, q->clw, q->clh, q->clip_radius) : 1.0f;
      if (cm <= 0.001f) continue;
      float lx = fx, ly = fy;
      if (has_rot) {
        float dx = fx - q->cx, dy = fy - q->cy;
        lx = q->cx + dx * q->rot_cos + dy * q->rot_sin;
        ly = q->cy - dx * q->rot_sin + dy * q->rot_cos;
      }
      float d = kgy_rounded_box_sdf(lx, ly, q->cx, q->cy, q->half_w, q->half_h, q->radius);
      float inside = kgy_clamp_f32(0.5f - d, 0.0f, 1.0f);
      if (inside <= 0.001f) continue;
      float cov = (1.0f - kgy_box_shadow_eval_cpu(lx, ly, irx, iry, irw, irh, ir, q->param1)) * inside * cm;
      uint32_t a = (uint32_t)kgy_clamp_i32((int32_t)(q->eff_alpha_255 * cov + 0.5f), 0, 255);
      if (a > 0U) kgy_blend_pixel_bgra_u8((uint8_t *)(row + px), q->r8, q->g8, q->b8, a);
    }
  }
}

static void kgy_draw_outer_glow_tile(
  uint32_t *fb,
  int32_t stride,
  const KgyCpuQuad *q,
  int32_t x0,
  int32_t y0,
  int32_t x1,
  int32_t y1
) {
  int has_rot = (q->flags & 4) != 0;
  int has_rc = (q->flags & 2) != 0;
  uint8_t additive = (q->flags & 1) ? 1 : 0;
  float strength = q->u1;
  float falloff = kgy_max_f32(1.0f, q->param1 * 0.45f);
  for (int32_t py = y0; py < y1; py++) {
    float fy = (float)py + 0.5f;
    uint32_t *row = fb + py * stride;
    for (int32_t px = x0; px < x1; px++) {
      float fx = (float)px + 0.5f;
      float cm = has_rc ? kgy_clip_mask_cpu(fx, fy, q->clx, q->cly, q->clw, q->clh, q->clip_radius) : 1.0f;
      if (cm <= 0.001f) continue;
      float lx = fx, ly = fy;
      if (has_rot) {
        float dx = fx - q->cx, dy = fy - q->cy;
        lx = q->cx + dx * q->rot_cos + dy * q->rot_sin;
        ly = q->cy - dx * q->rot_sin + dy * q->rot_cos;
      }
      float d = kgy_rounded_box_sdf(lx, ly, q->cx, q->cy, q->half_w, q->half_h, q->radius);
      float outside = kgy_max_f32(0.0f, d);
      float halo = expf(-outside / falloff) * strength * cm;
      uint32_t a = (uint32_t)kgy_clamp_i32((int32_t)(q->eff_alpha_255 * halo + 0.5f), 0, 255);
      if (a > 0U) kgy_blend_pixel_bgra_mode((uint8_t *)(row + px), q->r8, q->g8, q->b8, a, additive);
    }
  }
}

static void kgy_rasterize_tile(const KgyCpuRenderJob *job, int32_t tile_id) {
  int32_t tx = tile_id % job->tiles_x;
  int32_t ty = tile_id / job->tiles_x;
  int32_t tx0 = tx * KGY_TILE_SIZE;
  int32_t ty0 = ty * KGY_TILE_SIZE;
  int32_t tx1 = tx0 + KGY_TILE_SIZE;
  int32_t ty1 = ty0 + KGY_TILE_SIZE;
  if (tx1 > job->phys_w) tx1 = job->phys_w;
  if (ty1 > job->phys_h) ty1 = job->phys_h;

  uint32_t *fb = (uint32_t *)job->bgra_buf;
  int32_t stride = job->phys_w;
  int32_t b_start = job->band_offsets[ty];
  int32_t b_end = job->band_offsets[ty + 1];

  /* Opaque occlusion culling: find the topmost opaque flat FillRect covering this entire tile. */
  int32_t start_idx = b_start;
  int32_t do_clear = job->clear_bg;
  uint32_t clear_bgra = job->bg_bgra;
  for (int32_t bi = b_end - 1; bi >= b_start; bi--) {
    const KgyCpuQuad *q = &job->quads[job->band_quads[bi]];
    if (q->opaque_flat_cover &&
        q->flat_x0 <= tx0 && q->flat_x1 >= tx1 &&
        q->flat_y0 <= ty0 && q->flat_y1 >= ty1) {
      clear_bgra = kgy_pack_bgra(q->r8, q->g8, q->b8, 255U);
      start_idx = bi + 1;
      do_clear = 1;
      break;
    }
  }

  /* Clear tile with background or topmost occluding opaque fill color */
  if (do_clear) {
    int32_t tw = tx1 - tx0;
    for (int32_t py = ty0; py < ty1; py++) {
      kgy_fill_span_opaque_bgra(fb + py * stride + tx0, tw, clear_bgra);
    }
  }

  const uint64_t *xmasks = job->band_xmasks;
  const uint64_t tile_bit = (tx < 64) ? (1ULL << tx) : ~0ULL;
  for (int32_t bi = start_idx; bi < b_end; bi++) {
    if (xmasks && (xmasks[bi] & tile_bit) == 0ULL) {
      continue;
    }
    const KgyCpuQuad *q = &job->quads[job->band_quads[bi]];
    if (q->x1 <= tx0 || q->x0 >= tx1 || q->y1 <= ty0 || q->y0 >= ty1) {
      continue;
    }
    int32_t qx0 = q->x0 > tx0 ? q->x0 : tx0;
    int32_t qy0 = q->y0 > ty0 ? q->y0 : ty0;
    int32_t qx1 = q->x1 < tx1 ? q->x1 : tx1;
    int32_t qy1 = q->y1 < ty1 ? q->y1 : ty1;
    if (qx0 >= qx1 || qy0 >= qy1) continue;

    switch (q->kind) {
      case 0:
        if (q->flags != 0) kgy_draw_ex_shape_tile(fb, stride, q, qx0, qy0, qx1, qy1);
        else kgy_draw_fill_rect_tile(fb, stride, q, qx0, qy0, qx1, qy1);
        break;
      case 1:
        if (q->flags != 0) kgy_draw_ex_shape_tile(fb, stride, q, qx0, qy0, qx1, qy1);
        else kgy_draw_stroke_rect_tile(fb, stride, q, qx0, qy0, qx1, qy1);
        break;
      case 2:
        kgy_draw_glyph_tile(fb, stride, job, q, qx0, qy0, qx1, qy1);
        break;
      case 3:
        kgy_draw_box_shadow_tile(fb, stride, q, qx0, qy0, qx1, qy1);
        break;
      case 4:
        kgy_draw_image_rgba_tile(fb, stride, job, q, qx0, qy0, qx1, qy1);
        break;
      case 5:
        kgy_draw_inset_shadow_tile(fb, stride, q, qx0, qy0, qx1, qy1);
        break;
      case 6:
        kgy_draw_outer_glow_tile(fb, stride, q, qx0, qy0, qx1, qy1);
        break;
      default:
        break;
    }
  }
}

/* ========================================================================= */
/* Lifecycle, Atlas Management, and Frame Entry Point                        */
/* ========================================================================= */

static KgyCpuRasterState *kgy_cpu_ensure_state(KgyNativeWindow *win) {
  if (!win) return NULL;
  if (!win->cpu_rast) {
    win->cpu_rast = (KgyCpuRasterState *)calloc(1, sizeof(KgyCpuRasterState));
  }
  return win->cpu_rast;
}

void kgy_cpu_raster_destroy(KgyNativeWindow *win) {
  if (!win || !win->cpu_rast) return;
  KgyCpuRasterState *c = win->cpu_rast;
  if (c->r8_atlas) free(c->r8_atlas);
  if (c->rgba_atlas) free(c->rgba_atlas);
  for (int32_t s = 0; s < KGY_MAX_STREAM_SURFACES; s++) {
    if (c->streams[s].rgba) free(c->streams[s].rgba);
  }
  if (c->content_buf) free(c->content_buf);
  if (c->quads) free(c->quads);
  if (c->band_counts) free(c->band_counts);
  if (c->band_offsets) free(c->band_offsets);
  if (c->band_quads) free(c->band_quads);
  if (c->band_xmasks) free(c->band_xmasks);
  if (c->backdrop_tmp) free(c->backdrop_tmp);
  if (c->backdrop_blr) free(c->backdrop_blr);
  if (c->tile_dirty) free(c->tile_dirty);
  if (c->dirty_tiles) free(c->dirty_tiles);
  free(c);
  win->cpu_rast = NULL;
}

void kgy_cpu_raster_invalidate_frame(KgyNativeWindow *win) {
  if (win && win->cpu_rast) {
    win->cpu_rast->has_valid_frame = 0;
  }
}

int32_t kgy_cpu_streaming_upload(
  KgyNativeWindow *win,
  uint32_t surface_id,
  int32_t w,
  int32_t h,
  const uint8_t *rgba,
  int32_t rgba_len
) {
  KgyCpuRasterState *c = kgy_cpu_ensure_state(win);
  if (!c || surface_id == 0U || w <= 0 || h <= 0 || !rgba || rgba_len < w * h * 4) return 0;
  int32_t slot = -1;
  for (int32_t i = 0; i < KGY_MAX_STREAM_SURFACES; i++) {
    if (c->streams[i].id == surface_id) { slot = i; break; }
  }
  if (slot < 0) {
    for (int32_t i = 0; i < KGY_MAX_STREAM_SURFACES; i++) {
      if (c->streams[i].id == 0U) { slot = i; break; }
    }
  }
  if (slot < 0) return 0;
  size_t bytes = (size_t)w * (size_t)h * 4;
  if (!c->streams[slot].rgba || c->streams[slot].w != w || c->streams[slot].h != h) {
    uint8_t *nb = (uint8_t *)realloc(c->streams[slot].rgba, bytes);
    if (!nb) return 0;
    c->streams[slot].rgba = nb;
    c->streams[slot].w = w;
    c->streams[slot].h = h;
    c->streams[slot].id = surface_id;
  }
  memcpy(c->streams[slot].rgba, rgba, bytes);
  return 1;
}

int32_t kgy_cpu_atlas_reset(KgyNativeWindow *win, int32_t atlas_w, int32_t atlas_h) {
  KgyCpuRasterState *c = kgy_cpu_ensure_state(win);
  if (!c || atlas_w <= 0 || atlas_h <= 0) return 0;
  size_t bytes = (size_t)atlas_w * (size_t)atlas_h;
  if (c->r8_atlas) {
    free(c->r8_atlas);
    c->r8_atlas = NULL;
  }
  c->r8_atlas = (uint8_t *)calloc(bytes, 1);
  if (!c->r8_atlas) {
    c->r8_w = 0;
    c->r8_h = 0;
    return 0;
  }
  c->r8_w = atlas_w;
  c->r8_h = atlas_h;
  win->gpu.atlas_w = atlas_w;
  win->gpu.atlas_h = atlas_h;
  return 1;
}

int32_t kgy_cpu_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *alpha,
  int32_t alpha_len
) {
  KgyCpuRasterState *c = kgy_cpu_ensure_state(win);
  if (!c || !c->r8_atlas || !alpha || w <= 0 || h <= 0) return 0;
  if (alpha_len < w * h) return 0;
  if (x < 0 || y < 0 || x + w > c->r8_w || y + h > c->r8_h) return 0;
  for (int32_t row = 0; row < h; row++) {
    memcpy(c->r8_atlas + (size_t)(y + row) * (size_t)c->r8_w + (size_t)x,
           alpha + (size_t)row * (size_t)w,
           (size_t)w);
  }
  return 1;
}

int32_t kgy_cpu_rgba_atlas_reset(KgyNativeWindow *win, int32_t atlas_w, int32_t atlas_h) {
  KgyCpuRasterState *c = kgy_cpu_ensure_state(win);
  if (!c || atlas_w <= 0 || atlas_h <= 0) return 0;
  size_t bytes = (size_t)atlas_w * (size_t)atlas_h * 4;
  if (c->rgba_atlas) {
    free(c->rgba_atlas);
    c->rgba_atlas = NULL;
  }
  c->rgba_atlas = (uint8_t *)calloc(bytes, 1);
  if (!c->rgba_atlas) {
    c->rgba_w = 0;
    c->rgba_h = 0;
    return 0;
  }
  c->rgba_w = atlas_w;
  c->rgba_h = atlas_h;
  win->gpu.rgba_atlas_w = atlas_w;
  win->gpu.rgba_atlas_h = atlas_h;
  return 1;
}

int32_t kgy_cpu_rgba_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *rgba,
  int32_t rgba_len
) {
  KgyCpuRasterState *c = kgy_cpu_ensure_state(win);
  if (!c || !c->rgba_atlas || !rgba || w <= 0 || h <= 0) return 0;
  if (rgba_len < w * h * 4) return 0;
  if (x < 0 || y < 0 || x + w > c->rgba_w || y + h > c->rgba_h) return 0;
  size_t row_bytes = (size_t)w * 4;
  for (int32_t row = 0; row < h; row++) {
    memcpy(c->rgba_atlas + ((size_t)(y + row) * (size_t)c->rgba_w + (size_t)x) * 4,
           rgba + (size_t)row * row_bytes,
           row_bytes);
  }
  return 1;
}

static inline float kgy_read_f32_le(const uint8_t *p) {
  uint32_t u = (uint32_t)p[0] |
               ((uint32_t)p[1] << 8) |
               ((uint32_t)p[2] << 16) |
               ((uint32_t)p[3] << 24);
  float f = 0.0f;
  memcpy(&f, &u, sizeof(f));
  return f;
}

static int32_t kgy_cpu_dispatch_normal_run(
  KgyCpuRasterState *c,
  uint8_t *target_buf,
  int32_t phys_w,
  int32_t phys_h,
  uint32_t bg_bgra,
  int32_t clear_bg,
  int32_t tiles_x,
  int32_t tiles_y,
  int32_t dirty_count,
  const uint8_t *quad_bytes,
  int32_t run_start,
  int32_t run_end
) {
  memset(c->band_counts, 0, (size_t)tiles_y * sizeof(int32_t));
  int32_t vis_count = 0;
  int32_t total_band_refs = 0;

  for (int32_t i = run_start; i < run_end; i++) {
    const uint8_t *p = quad_bytes + (size_t)i * KGY_GPU_QUAD_STRIDE;
    float rx = kgy_read_f32_le(p + 0);
    float ry = kgy_read_f32_le(p + 4);
    float rw = kgy_read_f32_le(p + 8);
    float rh = kgy_read_f32_le(p + 12);
    if (rw <= 0.0f || rh <= 0.0f) continue;

    float clx = kgy_read_f32_le(p + 16);
    float cly = kgy_read_f32_le(p + 20);
    float clw = kgy_read_f32_le(p + 24);
    float clh = kgy_read_f32_le(p + 28);
    if (clw <= 0.0f || clh <= 0.0f) continue;

    float cr = kgy_clamp_f32(kgy_read_f32_le(p + 32), 0.0f, 1.0f);
    float cg = kgy_clamp_f32(kgy_read_f32_le(p + 36), 0.0f, 1.0f);
    float cb = kgy_clamp_f32(kgy_read_f32_le(p + 40), 0.0f, 1.0f);
    float ca = kgy_clamp_f32(kgy_read_f32_le(p + 44), 0.0f, 1.0f);
    float ea255 = ca * 255.0f;

    float u0 = kgy_read_f32_le(p + 48);
    float v0 = kgy_read_f32_le(p + 52);
    float u1 = kgy_read_f32_le(p + 56);
    float v1 = kgy_read_f32_le(p + 60);
    float radius = kgy_read_f32_le(p + 64);
    float param1 = kgy_read_f32_le(p + 68);
    float kind_f = kgy_read_f32_le(p + 72);
    int32_t raw_flags = (int32_t)(kgy_read_f32_le(p + 76) + 0.5f);
    float aux0 = kgy_read_f32_le(p + 80);
    float aux1 = kgy_read_f32_le(p + 84);
    float aux2 = kgy_read_f32_le(p + 88);
    float aux3 = kgy_read_f32_le(p + 92);

    if (kind_f >= 6.5f) {
      continue;
    }

    uint8_t kind = 0;
    if (kind_f >= 5.5f) kind = 6;
    else if (kind_f >= 4.5f) kind = 5;
    else if (kind_f >= 3.5f) kind = 4;
    else if (kind_f >= 2.5f) kind = 3;
    else if (kind_f >= 1.5f) kind = 2;
    else if (kind_f >= 0.5f) kind = 1;

    if (kind <= 1 && v1 > 0.5f) {
      /* Allow gradient quad whose start alpha is 0 if end alpha is visible */
    } else if (ea255 < 0.5f) {
      continue;
    }

    uint8_t qflags = (uint8_t)(raw_flags & 7);
    if (kind <= 1 && v1 > 0.5f) qflags |= 8;
    float rot_rad = (kind == 2 || kind == 4) ? aux0 : u0;
    float clip_r = (kind == 2 || kind == 4) ? aux1 : v0;

    float bx0 = rx, by0 = ry, bx1 = rx + rw, by1 = ry + rh;
    if (kind == 3) {
      float sigma = kgy_max_f32(0.0f, param1);
      float pad = (float)(int32_t)(3.0f * sigma + 1.999f);
      bx0 -= pad;
      by0 -= pad;
      bx1 += pad;
      by1 += pad;
    } else if (kind == 6) {
      float pad = kgy_max_f32(0.0f, v1) + 2.0f;
      bx0 -= pad;
      by0 -= pad;
      bx1 += pad;
      by1 += pad;
    }
    if ((qflags & 4) != 0) {
      float rpad = (rw + rh) * 0.5f + 2.0f;
      bx0 -= rpad;
      by0 -= rpad;
      bx1 += rpad;
      by1 += rpad;
    }

    /* Intersect with clip rect */
    float ix0 = kgy_max_f32(bx0, clx);
    float iy0 = kgy_max_f32(by0, cly);
    float ix1 = kgy_min_f32(bx1, clx + clw);
    float iy1 = kgy_min_f32(by1, cly + clh);
    if (ix1 <= ix0 || iy1 <= iy0) continue;

    int32_t x0 = kgy_clamp_i32((int32_t)ix0, 0, phys_w);
    int32_t y0 = kgy_clamp_i32((int32_t)iy0, 0, phys_h);
    int32_t x1 = kgy_clamp_i32((int32_t)(ix1 + 0.999f), 0, phys_w);
    int32_t y1 = kgy_clamp_i32((int32_t)(iy1 + 0.999f), 0, phys_h);
    if (x0 >= x1 || y0 >= y1) continue;

    /* Tighten clip bounds to exact pixel-center clip test (p.x >= clx && p.x <= clx + clw) */
    int32_t c_x0 = kgy_clamp_i32(kgy_ceil_f32(clx - 0.5f), 0, phys_w);
    int32_t c_y0 = kgy_clamp_i32(kgy_ceil_f32(cly - 0.5f), 0, phys_h);
    int32_t c_x1 = kgy_clamp_i32(kgy_floor_f32(clx + clw + 0.5f), 0, phys_w);
    int32_t c_y1 = kgy_clamp_i32(kgy_floor_f32(cly + clh + 0.5f), 0, phys_h);
    if (x0 < c_x0) x0 = c_x0;
    if (y0 < c_y0) y0 = c_y0;
    if (x1 > c_x1) x1 = c_x1;
    if (y1 > c_y1) y1 = c_y1;
    if (x0 >= x1 || y0 >= y1) continue;

    KgyCpuQuad *q = &c->quads[vis_count++];
    q->x0 = x0;
    q->y0 = y0;
    q->x1 = x1;
    q->y1 = y1;
    q->rx = rx;
    q->ry = ry;
    q->rw = rw;
    q->rh = rh;
    q->clx = clx;
    q->cly = cly;
    q->clw = clw;
    q->clh = clh;
    q->half_w = rw * 0.5f;
    q->half_h = rh * 0.5f;
    q->cx = rx + q->half_w;
    q->cy = ry + q->half_h;
    q->u0 = u0;
    q->v0 = v0;
    q->u1 = u1;
    q->v1 = v1;
    q->radius = kgy_clamp_f32(radius, 0.0f, kgy_min_f32(q->half_w, q->half_h));
    q->param1 = param1;
    q->eff_alpha = ca;
    q->eff_alpha_255 = ea255;
    q->color_r = cr;
    q->color_g = cg;
    q->color_b = cb;
    q->aux0 = aux0;
    q->aux1 = aux1;
    q->aux2 = aux2;
    q->aux3 = aux3;
    q->rot_rad = rot_rad;
    q->rot_cos = (qflags & 4) ? cosf(rot_rad) : 1.0f;
    q->rot_sin = (qflags & 4) ? sinf(rot_rad) : 0.0f;
    q->clip_radius = clip_r;
    q->r8 = (uint8_t)kgy_clamp_i32((int32_t)(cr * 255.0f + 0.5f), 0, 255);
    q->g8 = (uint8_t)kgy_clamp_i32((int32_t)(cg * 255.0f + 0.5f), 0, 255);
    q->b8 = (uint8_t)kgy_clamp_i32((int32_t)(cb * 255.0f + 0.5f), 0, 255);
    q->a8 = (uint8_t)kgy_clamp_i32((int32_t)(ea255 + 0.5f), 0, 255);
    q->kind = kind;
    q->fast_1to1 = 0;
    q->opaque_flat_cover = 0;
    q->flags = qflags;
    q->flat_x0 = 0;
    q->flat_y0 = 0;
    q->flat_x1 = 0;
    q->flat_y1 = 0;

    if (kind == 0 && q->flags == 0 && q->a8 == 255U) {
      if (q->radius <= 0.01f) {
        q->flat_x0 = x0;
        q->flat_y0 = y0;
        q->flat_x1 = x1;
        q->flat_y1 = y1;
        q->opaque_flat_cover = 1;
      } else {
        int32_t fx0 = kgy_clamp_i32(kgy_ceil_f32(rx + q->radius - 0.5f), x0, x1);
        int32_t fx1 = kgy_clamp_i32(kgy_floor_f32(rx + rw - q->radius + 0.5f), fx0, x1);
        int32_t fy0 = kgy_clamp_i32(kgy_ceil_f32(ry + q->radius - 0.5f), y0, y1);
        int32_t fy1 = kgy_clamp_i32(kgy_floor_f32(ry + rh - q->radius + 0.5f), fy0, y1);
        if (fx1 - fx0 >= KGY_TILE_SIZE && fy1 - fy0 >= KGY_TILE_SIZE) {
          q->flat_x0 = fx0;
          q->flat_y0 = fy0;
          q->flat_x1 = fx1;
          q->flat_y1 = fy1;
          q->opaque_flat_cover = 1;
        }
      }
    } else if (kind == 2 && c->r8_w > 0 && c->r8_h > 0) {
      int32_t ax = (int32_t)(u0 * (float)c->r8_w + 0.5f);
      int32_t ay = (int32_t)(v0 * (float)c->r8_h + 0.5f);
      int32_t gw = (int32_t)((u1 - u0) * (float)c->r8_w + 0.5f);
      int32_t gh = (int32_t)((v1 - v0) * (float)c->r8_h + 0.5f);
      int32_t rx_i = kgy_floor_f32(rx + 0.5f);
      int32_t ry_i = kgy_floor_f32(ry + 0.5f);
      if (fabsf(rw - (float)gw) < 0.01f && fabsf(rh - (float)gh) < 0.01f &&
          fabsf(rx - (float)rx_i) < 0.01f && fabsf(ry - (float)ry_i) < 0.01f) {
        q->fast_1to1 = 1;
        q->atlas_x = ax;
        q->atlas_y = ay;
        q->atlas_w_px = gw;
        q->atlas_h_px = gh;
        q->rx_i = rx_i;
        q->ry_i = ry_i;
      }
    } else if (kind == 4 && c->rgba_w > 0 && c->rgba_h > 0) {
      if (q->radius <= 0.01f && q->r8 == 255U && q->g8 == 255U && q->b8 == 255U) {
        int32_t ax = kgy_floor_f32(u0 * (float)c->rgba_w);
        int32_t ay = kgy_floor_f32(v0 * (float)c->rgba_h);
        int32_t iw = kgy_floor_f32(u1 * (float)c->rgba_w + 0.5f) - ax;
        int32_t ih = kgy_floor_f32(v1 * (float)c->rgba_h + 0.5f) - ay;
        int32_t rx_i = kgy_floor_f32(rx + 0.5f);
        int32_t ry_i = kgy_floor_f32(ry + 0.5f);
        if (iw > 0 && ih > 0 &&
            fabsf(rw - (float)iw) < 0.01f && fabsf(rh - (float)ih) < 0.01f &&
            fabsf(rx - (float)rx_i) < 0.01f && fabsf(ry - (float)ry_i) < 0.01f) {
          q->fast_1to1 = 1;
          q->atlas_x = ax;
          q->atlas_y = ay;
          q->atlas_w_px = iw;
          q->atlas_h_px = ih;
          q->rx_i = rx_i;
          q->ry_i = ry_i;
        }
      }
    }

    int32_t by_lo = y0 / KGY_TILE_SIZE;
    int32_t by_hi = (y1 - 1) / KGY_TILE_SIZE;
    for (int32_t by = by_lo; by <= by_hi; by++) {
      c->band_counts[by]++;
    }
    total_band_refs += (by_hi - by_lo + 1);
  }

  if (vis_count == 0 && !clear_bg) {
    return 1;
  }

  if (total_band_refs > c->band_quads_cap) {
    int32_t next_cap = c->band_quads_cap > 0 ? c->band_quads_cap * 2 : 1024;
    while (next_cap < total_band_refs) next_cap *= 2;
    int32_t *nbq = (int32_t *)realloc(c->band_quads, (size_t)next_cap * sizeof(int32_t));
    uint64_t *nbm = (uint64_t *)realloc(c->band_xmasks, (size_t)next_cap * sizeof(uint64_t));
    if (!nbq || !nbm) {
      if (nbq) c->band_quads = nbq;
      if (nbm) c->band_xmasks = nbm;
      return 0;
    }
    c->band_quads = nbq;
    c->band_xmasks = nbm;
    c->band_quads_cap = next_cap;
  }

  int32_t acc = 0;
  for (int32_t by = 0; by < tiles_y; by++) {
    c->band_offsets[by] = acc;
    acc += c->band_counts[by];
    c->band_counts[by] = c->band_offsets[by]; /* reuse as write cursor */
  }
  c->band_offsets[tiles_y] = acc;

  int use_xmasks = (tiles_x <= 64);
  for (int32_t qi = 0; qi < vis_count; qi++) {
    int32_t by_lo = c->quads[qi].y0 / KGY_TILE_SIZE;
    int32_t by_hi = (c->quads[qi].y1 - 1) / KGY_TILE_SIZE;
    uint64_t xm = ~0ULL;
    if (use_xmasks) {
      int32_t tx_lo = c->quads[qi].x0 / KGY_TILE_SIZE;
      int32_t tx_hi = (c->quads[qi].x1 - 1) / KGY_TILE_SIZE;
      if (tx_lo < 0) tx_lo = 0;
      if (tx_hi > 63) tx_hi = 63;
      uint64_t hi_mask = (tx_hi == 63) ? ~0ULL : ((1ULL << (tx_hi + 1)) - 1ULL);
      xm = hi_mask & ~((1ULL << tx_lo) - 1ULL);
    }
    for (int32_t by = by_lo; by <= by_hi; by++) {
      int32_t slot = c->band_counts[by]++;
      c->band_quads[slot] = qi;
      if (use_xmasks) {
        c->band_xmasks[slot] = xm;
      }
    }
  }

  KgyCpuRenderJob job;
  job.bgra_buf = target_buf;
  job.phys_w = phys_w;
  job.phys_h = phys_h;
  job.bg_bgra = bg_bgra;
  job.clear_bg = clear_bg;
  job.quads = c->quads;
  job.band_offsets = c->band_offsets;
  job.band_quads = c->band_quads;
  job.band_xmasks = use_xmasks ? c->band_xmasks : NULL;
  job.r8_atlas = c->r8_atlas;
  job.r8_w = c->r8_w;
  job.r8_h = c->r8_h;
  job.rgba_atlas = c->rgba_atlas;
  job.rgba_w = c->rgba_w;
  job.rgba_h = c->rgba_h;
  job.tiles_x = tiles_x;
  job.tiles_y = tiles_y;
  job.dirty_tiles = c->dirty_tiles;
  job.dirty_count = dirty_count;
  job.next_tile = 0;

  kgy_pool_dispatch(&job);
  return 1;
}

static void kgy_cpu_draw_streaming_surface(
  const KgyCpuRasterState *c,
  uint8_t *dst_buf,
  int32_t phys_w,
  int32_t phys_h,
  const uint8_t *p
) {
  float rx = kgy_read_f32_le(p + 0), ry = kgy_read_f32_le(p + 4);
  float rw = kgy_read_f32_le(p + 8), rh = kgy_read_f32_le(p + 12);
  float clx = kgy_read_f32_le(p + 16), cly = kgy_read_f32_le(p + 20);
  float clw = kgy_read_f32_le(p + 24), clh = kgy_read_f32_le(p + 28);
  float op = kgy_clamp_f32(kgy_read_f32_le(p + 44), 0.0f, 1.0f);
  float radius = kgy_read_f32_le(p + 64);
  float filter_tag = kgy_read_f32_le(p + 68);
  float clip_r = kgy_read_f32_le(p + 84);
  uint32_t sid = 0U;
  memcpy(&sid, p + 88, 4);
  const uint8_t *sbuf = NULL;
  int32_t sw = 0, sh = 0;
  for (int32_t s = 0; s < KGY_MAX_STREAM_SURFACES; s++) {
    if (c->streams[s].id == sid && c->streams[s].rgba) {
      sbuf = c->streams[s].rgba; sw = c->streams[s].w; sh = c->streams[s].h;
      break;
    }
  }
  if (!sbuf || sw <= 0 || sh <= 0 || rw <= 0.0f || rh <= 0.0f || op <= 0.001f) {
    return;
  }
  int32_t x0 = kgy_clamp_i32((int32_t)kgy_max_f32(rx, clx), 0, phys_w);
  int32_t y0 = kgy_clamp_i32((int32_t)kgy_max_f32(ry, cly), 0, phys_h);
  int32_t x1 = kgy_clamp_i32((int32_t)(kgy_min_f32(rx + rw, clx + clw) + 0.999f), 0, phys_w);
  int32_t y1 = kgy_clamp_i32((int32_t)(kgy_min_f32(ry + rh, cly + clh) + 0.999f), 0, phys_h);
  if (x0 >= x1 || y0 >= y1) return;

  float hw = rw * 0.5f, hh = rh * 0.5f, cx = rx + hw, cy = ry + hh;
  float rr = kgy_clamp_f32(radius, 0.0f, kgy_min_f32(hw, hh));
  int is_nearest = filter_tag > 0.5f;
  float inv_rw = 1.0f / rw;
  float inv_rh = 1.0f / rh;
  int32_t max_sx = sw - 1;
  int32_t max_sy = sh - 1;

  for (int32_t py = y0; py < y1; py++) {
    float fy = (float)py + 0.5f;
    float v = kgy_clamp_f32((fy - ry) * inv_rh, 0.0f, 1.0f);
    int32_t sy_near = kgy_clamp_i32((int32_t)(v * (float)sh), 0, max_sy);
    float sy_lin = v * (float)sh - 0.5f;
    int32_t ty0 = kgy_floor_f32(sy_lin);
    uint32_t fy_w = (uint32_t)kgy_clamp_i32((int32_t)((sy_lin - (float)ty0) * 256.0f + 0.5f), 0, 256);
    uint32_t ify_w = 256U - fy_w;
    int32_t cy0 = kgy_clamp_i32(ty0, 0, max_sy);
    int32_t cy1 = kgy_clamp_i32(ty0 + 1, 0, max_sy);
    const uint8_t *row0 = sbuf + (size_t)cy0 * (size_t)sw * 4;
    const uint8_t *row1 = sbuf + (size_t)cy1 * (size_t)sw * 4;
    const uint8_t *row_near = sbuf + (size_t)sy_near * (size_t)sw * 4;
    uint8_t *drow = dst_buf + (size_t)py * (size_t)phys_w * 4;

    for (int32_t px = x0; px < x1; px++) {
      float fx = (float)px + 0.5f;
      float cov = kgy_clip_mask_cpu(fx, fy, clx, cly, clw, clh, clip_r) * op;
      if (rr > 0.01f) {
        cov *= kgy_clamp_f32(0.5f - kgy_rounded_box_sdf(fx, fy, cx, cy, hw, hh, rr), 0.0f, 1.0f);
      }
      if (cov <= 0.001f) continue;

      uint32_t pr, pg, pb, pa;
      float u = kgy_clamp_f32((fx - rx) * inv_rw, 0.0f, 1.0f);
      if (is_nearest) {
        int32_t sx = kgy_clamp_i32((int32_t)(u * (float)sw), 0, max_sx);
        const uint8_t *sp = row_near + (size_t)sx * 4;
        pr = sp[0]; pg = sp[1]; pb = sp[2]; pa = sp[3];
      } else {
        float sx_lin = u * (float)sw - 0.5f;
        int32_t tx0 = kgy_floor_f32(sx_lin);
        uint32_t fx_w = (uint32_t)kgy_clamp_i32((int32_t)((sx_lin - (float)tx0) * 256.0f + 0.5f), 0, 256);
        uint32_t ifx_w = 256U - fx_w;
        int32_t cx0 = kgy_clamp_i32(tx0, 0, max_sx);
        int32_t cx1 = kgy_clamp_i32(tx0 + 1, 0, max_sx);
        const uint8_t *p00 = row0 + (size_t)cx0 * 4;
        const uint8_t *p10 = row0 + (size_t)cx1 * 4;
        const uint8_t *p01 = row1 + (size_t)cx0 * 4;
        const uint8_t *p11 = row1 + (size_t)cx1 * 4;
        uint32_t w00 = ifx_w * ify_w;
        uint32_t w10 = fx_w * ify_w;
        uint32_t w01 = ifx_w * fy_w;
        uint32_t w11 = fx_w * fy_w;
        pa = (p00[3] * w00 + p10[3] * w10 + p01[3] * w01 + p11[3] * w11 + 32768U) >> 16;
        if (pa == 0U) continue;
        pr = (p00[0] * w00 + p10[0] * w10 + p01[0] * w01 + p11[0] * w11 + 32768U) >> 16;
        pg = (p00[1] * w00 + p10[1] * w10 + p01[1] * w01 + p11[1] * w11 + 32768U) >> 16;
        pb = (p00[2] * w00 + p10[2] * w10 + p01[2] * w01 + p11[2] * w11 + 32768U) >> 16;
      }
      if (pa == 0U) continue;
      uint8_t *dp = drow + (size_t)px * 4;
      uint32_t eff_a = (uint32_t)kgy_clamp_i32((int32_t)(cov * 255.0f + 0.5f), 0, 255);
      if (eff_a >= 255U) {
        if (pa >= 255U) {
          dp[0] = (uint8_t)pb;
          dp[1] = (uint8_t)pg;
          dp[2] = (uint8_t)pr;
          dp[3] = 255U;
        } else {
          uint32_t inv = 255U - pa;
          uint32_t ob = pb + kgy_div255_round((uint32_t)dp[0] * inv);
          uint32_t og = pg + kgy_div255_round((uint32_t)dp[1] * inv);
          uint32_t or_ = pr + kgy_div255_round((uint32_t)dp[2] * inv);
          dp[0] = (uint8_t)(ob > 255U ? 255U : ob);
          dp[1] = (uint8_t)(og > 255U ? 255U : og);
          dp[2] = (uint8_t)(or_ > 255U ? 255U : or_);
          dp[3] = 255U;
        }
      } else {
        uint32_t a = kgy_div255_round(pa * eff_a);
        if (a == 0U) continue;
        uint32_t inv = 255U - a;
        uint32_t ob = kgy_div255_round(pb * eff_a) + kgy_div255_round((uint32_t)dp[0] * inv);
        uint32_t og = kgy_div255_round(pg * eff_a) + kgy_div255_round((uint32_t)dp[1] * inv);
        uint32_t or_ = kgy_div255_round(pr * eff_a) + kgy_div255_round((uint32_t)dp[2] * inv);
        dp[0] = (uint8_t)(ob > 255U ? 255U : ob);
        dp[1] = (uint8_t)(og > 255U ? 255U : og);
        dp[2] = (uint8_t)(or_ > 255U ? 255U : or_);
        dp[3] = 255U;
      }
    }
  }
}

static void kgy_cpu_draw_backdrop_effect(
  const KgyNativeWindow *win,
  uint8_t *dst_buf,
  int32_t phys_w,
  int32_t phys_h,
  const uint8_t *p
) {
  float rx = kgy_read_f32_le(p + 0), ry = kgy_read_f32_le(p + 4);
  float rw = kgy_read_f32_le(p + 8), rh = kgy_read_f32_le(p + 12);
  float clx = kgy_read_f32_le(p + 16), cly = kgy_read_f32_le(p + 20);
  float clw = kgy_read_f32_le(p + 24), clh = kgy_read_f32_le(p + 28);
  float tr = kgy_read_f32_le(p + 32) * 255.0f;
  float tg = kgy_read_f32_le(p + 36) * 255.0f;
  float tb = kgy_read_f32_le(p + 40) * 255.0f;
  float ta = kgy_read_f32_le(p + 44);
  int mode = (int)(kgy_read_f32_le(p + 48) + 0.5f);
  float p1 = kgy_read_f32_le(p + 52);
  float p2 = kgy_read_f32_le(p + 56);
  float clip_r = kgy_read_f32_le(p + 60);
  float radius = kgy_read_f32_le(p + 64);
  float blur_px = kgy_read_f32_le(p + 68);
  float scale = kgy_read_f32_le(p + 80);
  float op = kgy_read_f32_le(p + 84);
  if (scale < 0.5f) scale = 1.0f;
  if (op <= 0.001f) op = 1.0f;
  float ix0 = kgy_max_f32(rx, clx), iy0 = kgy_max_f32(ry, cly);
  float ix1 = kgy_min_f32(rx + rw, clx + clw), iy1 = kgy_min_f32(ry + rh, cly + clh);
  int32_t x0 = kgy_clamp_i32((int32_t)ix0, 0, phys_w);
  int32_t y0 = kgy_clamp_i32((int32_t)iy0, 0, phys_h);
  int32_t x1 = kgy_clamp_i32((int32_t)(ix1 + 0.999f), 0, phys_w);
  int32_t y1 = kgy_clamp_i32((int32_t)(iy1 + 0.999f), 0, phys_h);
  if (x0 >= x1 || y0 >= y1) return;
  float hw = rw * 0.5f, hh = rh * 0.5f, cx = rx + hw, cy = ry + hh;
  float r = kgy_clamp_f32(radius, 0.0f, kgy_min_f32(hw, hh));
  int qual = win->effect_quality;
  if (qual >= 2) {
    uint32_t a8 = (uint32_t)kgy_clamp_i32((int32_t)(ta * 255.0f + 0.5f), 0, 255);
    for (int32_t py = y0; py < y1; py++) {
      float fy = (float)py + 0.5f;
      for (int32_t px = x0; px < x1; px++) {
        float fx = (float)px + 0.5f;
        float cm = kgy_clip_mask_cpu(fx, fy, clx, cly, clw, clh, clip_r);
        float d = kgy_rounded_box_sdf(fx, fy, cx, cy, hw, hh, r);
        float cov = kgy_clamp_f32(0.5f - d, 0.0f, 1.0f) * cm;
        if (cov > 0.001f) {
          uint32_t pa = (uint32_t)(a8 * cov + 0.5f);
          kgy_blend_pixel_bgra_u8(dst_buf + ((size_t)py * (size_t)phys_w + (size_t)px) * 4, (uint32_t)tr, (uint32_t)tg, (uint32_t)tb, pa);
        }
      }
    }
    return;
  }
  int32_t rad = kgy_clamp_i32((int32_t)(qual == 1 ? blur_px * 0.5f : blur_px), 1, 24);
  int32_t sx0 = kgy_clamp_i32(x0 - rad, 0, phys_w);
  int32_t sy0 = kgy_clamp_i32(y0 - rad, 0, phys_h);
  int32_t sx1 = kgy_clamp_i32(x1 + rad, 0, phys_w);
  int32_t sy1 = kgy_clamp_i32(y1 + rad, 0, phys_h);
  int32_t sw = sx1 - sx0, sh = sy1 - sy0;
  if (sw <= 0 || sh <= 0) return;
  int32_t needed_floats = sw * sh * 3;
  float *tmp = NULL;
  float *blr = NULL;
  int own_tmp = 0;
  KgyCpuRasterState *c_state = win ? win->cpu_rast : NULL;
  if (c_state) {
    if (needed_floats > c_state->backdrop_buf_cap) {
      int32_t next_cap = c_state->backdrop_buf_cap > 0 ? c_state->backdrop_buf_cap * 2 : 65536;
      while (next_cap < needed_floats) next_cap *= 2;
      float *nt = (float *)realloc(c_state->backdrop_tmp, (size_t)next_cap * sizeof(float));
      float *nb = (float *)realloc(c_state->backdrop_blr, (size_t)next_cap * sizeof(float));
      if (!nt || !nb) {
        if (nt) c_state->backdrop_tmp = nt;
        if (nb) c_state->backdrop_blr = nb;
        return;
      }
      c_state->backdrop_tmp = nt;
      c_state->backdrop_blr = nb;
      c_state->backdrop_buf_cap = next_cap;
    }
    tmp = c_state->backdrop_tmp;
    blr = c_state->backdrop_blr;
  } else {
    tmp = (float *)malloc((size_t)needed_floats * sizeof(float));
    blr = (float *)malloc((size_t)needed_floats * sizeof(float));
    own_tmp = 1;
    if (!tmp || !blr) { free(tmp); free(blr); return; }
  }
  for (int32_t ly = 0; ly < sh; ly++) {
    int32_t gy = sy0 + ly;
    float sr = 0.0f, sg = 0.0f, sb = 0.0f;
    int32_t cnt = 0;
    int32_t hi = rad < sw - 1 ? rad : sw - 1;
    for (int32_t k = 0; k <= hi; k++) {
      const uint8_t *sp = dst_buf + ((size_t)gy * (size_t)phys_w + (size_t)(sx0 + k)) * 4;
      sb += (float)sp[0]; sg += (float)sp[1]; sr += (float)sp[2]; cnt++;
    }
    for (int32_t lx = 0; lx < sw; lx++) {
      float inv = 1.0f / (float)(cnt > 0 ? cnt : 1);
      float *o = tmp + ((size_t)ly * (size_t)sw + (size_t)lx) * 3;
      o[0] = sr * inv; o[1] = sg * inv; o[2] = sb * inv;
      if (lx + rad + 1 < sw) {
        const uint8_t *sp = dst_buf + ((size_t)gy * (size_t)phys_w + (size_t)(sx0 + lx + rad + 1)) * 4;
        sb += (float)sp[0]; sg += (float)sp[1]; sr += (float)sp[2]; cnt++;
      }
      if (lx - rad >= 0) {
        const uint8_t *sp = dst_buf + ((size_t)gy * (size_t)phys_w + (size_t)(sx0 + lx - rad)) * 4;
        sb -= (float)sp[0]; sg -= (float)sp[1]; sr -= (float)sp[2]; cnt--;
      }
    }
  }
  for (int32_t lx = 0; lx < sw; lx++) {
    float sr = 0.0f, sg = 0.0f, sb = 0.0f;
    int32_t cnt = 0;
    int32_t hi = rad < sh - 1 ? rad : sh - 1;
    for (int32_t k = 0; k <= hi; k++) {
      const float *s0 = tmp + ((size_t)k * (size_t)sw + (size_t)lx) * 3;
      sr += s0[0]; sg += s0[1]; sb += s0[2]; cnt++;
    }
    for (int32_t ly = 0; ly < sh; ly++) {
      float inv = 1.0f / (float)(cnt > 0 ? cnt : 1);
      float *o = blr + ((size_t)ly * (size_t)sw + (size_t)lx) * 3;
      o[0] = sr * inv; o[1] = sg * inv; o[2] = sb * inv;
      if (ly + rad + 1 < sh) {
        const float *s0 = tmp + ((size_t)(ly + rad + 1) * (size_t)sw + (size_t)lx) * 3;
        sr += s0[0]; sg += s0[1]; sb += s0[2]; cnt++;
      }
      if (ly - rad >= 0) {
        const float *s0 = tmp + ((size_t)(ly - rad) * (size_t)sw + (size_t)lx) * 3;
        sr -= s0[0]; sg -= s0[1]; sb -= s0[2]; cnt--;
      }
    }
  }
  float tint_a = kgy_clamp_f32(ta / kgy_max_f32(op, 0.001f), 0.0f, 1.0f);
  float inv_ta = 1.0f - tint_a;
  for (int32_t py = y0; py < y1; py++) {
    float fy = (float)py + 0.5f;
    int32_t ly = py - sy0;
    for (int32_t px = x0; px < x1; px++) {
      float fx = (float)px + 0.5f;
      float cm = kgy_clip_mask_cpu(fx, fy, clx, cly, clw, clh, clip_r);
      float d = kgy_rounded_box_sdf(fx, fy, cx, cy, hw, hh, r);
      float cov = kgy_clamp_f32(0.5f - d, 0.0f, 1.0f) * cm * op;
      if (cov <= 0.001f) continue;
      int32_t lx = px - sx0;
      const float *b0 = blr + ((size_t)ly * (size_t)sw + (size_t)lx) * 3;
      float br = b0[0], bg_ = b0[1], bb = b0[2];
      if (mode == 0 && fabsf(p1 - 1.0f) > 0.001f) {
        float luma = br * 0.299f + bg_ * 0.587f + bb * 0.114f;
        br = kgy_clamp_f32(luma + (br - luma) * p1, 0.0f, 255.0f);
        bg_ = kgy_clamp_f32(luma + (bg_ - luma) * p1, 0.0f, 255.0f);
        bb = kgy_clamp_f32(luma + (bb - luma) * p1, 0.0f, 255.0f);
      }
      float fr = br * inv_ta + tr * tint_a;
      float fg = bg_ * inv_ta + tg * tint_a;
      float fb_ = bb * inv_ta + tb * tint_a;
      if (mode == 1) {
        if (qual == 0) {
          float gr = (kgy_hash12_cpu(px, py) - 0.5f) * 16.0f * p1;
          fr += gr; fg += gr; fb_ += gr;
        }
        float rim = kgy_clamp_f32(1.0f - fabsf(d + 0.8f * scale) / kgy_max_f32(0.8f, 1.4f * scale), 0.0f, 1.0f) * p2 * 255.0f;
        fr += rim; fg += rim; fb_ += rim;
      } else if (mode == 2) {
        float rim = kgy_clamp_f32(1.0f - fabsf(d + 0.8f * scale) / kgy_max_f32(0.8f, 1.5f * scale), 0.0f, 1.0f) * 68.0f;
        fr += rim * 0.95f; fg += rim * 0.85f; fb_ += rim;
      }
      uint32_t out_r = (uint32_t)kgy_clamp_i32((int32_t)(fr + 0.5f), 0, 255);
      uint32_t out_g = (uint32_t)kgy_clamp_i32((int32_t)(fg + 0.5f), 0, 255);
      uint32_t out_b = (uint32_t)kgy_clamp_i32((int32_t)(fb_ + 0.5f), 0, 255);
      uint32_t a8 = (uint32_t)kgy_clamp_i32((int32_t)(cov * 255.0f + 0.5f), 0, 255);
      kgy_blend_pixel_bgra_u8(dst_buf + ((size_t)py * (size_t)phys_w + (size_t)px) * 4, out_r, out_g, out_b, a8);
    }
  }
  if (own_tmp) {
    free(tmp);
    free(blr);
  }
}

static void kgy_cpu_composite_crt_content(
  const KgyNativeWindow *win,
  uint8_t *dst_buf,
  const uint8_t *content_buf,
  int32_t phys_w,
  int32_t phys_h,
  const uint8_t *p
) {
  float rx = kgy_read_f32_le(p + 0), ry = kgy_read_f32_le(p + 4);
  float rw = kgy_read_f32_le(p + 8), rh = kgy_read_f32_le(p + 12);
  float clx = kgy_read_f32_le(p + 16), cly = kgy_read_f32_le(p + 20);
  float clw = kgy_read_f32_le(p + 24), clh = kgy_read_f32_le(p + 28);
  float op = kgy_clamp_f32(kgy_read_f32_le(p + 44), 0.0f, 1.0f);
  float scanlines = kgy_read_f32_le(p + 48);
  float curvature = kgy_read_f32_le(p + 52);
  float vignette = kgy_read_f32_le(p + 56);
  float clip_r = kgy_read_f32_le(p + 60);
  float radius = kgy_read_f32_le(p + 64);
  if (rw <= 0.0f || rh <= 0.0f || op <= 0.001f) return;

  float ix0 = kgy_max_f32(rx, clx), iy0 = kgy_max_f32(ry, cly);
  float ix1 = kgy_min_f32(rx + rw, clx + clw), iy1 = kgy_min_f32(ry + rh, cly + clh);
  int32_t x0 = kgy_clamp_i32((int32_t)ix0, 0, phys_w);
  int32_t y0 = kgy_clamp_i32((int32_t)iy0, 0, phys_h);
  int32_t x1 = kgy_clamp_i32((int32_t)(ix1 + 0.999f), 0, phys_w);
  int32_t y1 = kgy_clamp_i32((int32_t)(iy1 + 0.999f), 0, phys_h);
  if (x0 >= x1 || y0 >= y1) return;

  float hw = rw * 0.5f, hh = rh * 0.5f, cx = rx + hw, cy = ry + hh;
  float rr = kgy_clamp_f32(radius, 0.0f, kgy_min_f32(hw, hh));
  int qual = win->effect_quality;
  float k = (qual == 0) ? (0.16f * curvature) : 0.0f;
  float norm_k = 1.0f / (1.0f + k * 0.25f);
  float rows = kgy_max_f32(1.0f, scanlines);
  float vis_lines = kgy_clamp_f32(rh / rows / 1.5f - 1.0f, 0.0f, 1.0f);
  float inv_rw = 1.0f / rw;
  float inv_rh = 1.0f / rh;

  for (int32_t py = y0; py < y1; py++) {
    float fy = (float)py + 0.5f;
    float uy = (fy - ry) * inv_rh;
    float ry_c = uy - 0.5f;
    for (int32_t px = x0; px < x1; px++) {
      float fx = (float)px + 0.5f;
      float cm = kgy_clip_mask_cpu(fx, fy, clx, cly, clw, clh, clip_r);
      if (cm <= 0.001f) continue;
      float d = kgy_rounded_box_sdf(fx, fy, cx, cy, hw, hh, rr);
      float cov = kgy_clamp_f32(0.5f - d, 0.0f, 1.0f) * cm * op;
      if (cov <= 0.001f) continue;

      uint8_t *dp = dst_buf + ((size_t)py * (size_t)phys_w + (size_t)px) * 4;
      float ux = (fx - rx) * inv_rw;
      if (qual >= 2) {
        int32_t sx = kgy_clamp_i32((int32_t)(rx + ux * rw), 0, phys_w - 1);
        int32_t sy = kgy_clamp_i32((int32_t)(ry + uy * rh), 0, phys_h - 1);
        const uint8_t *sp = content_buf + ((size_t)sy * (size_t)phys_w + (size_t)sx) * 4;
        uint32_t a8 = (uint32_t)kgy_clamp_i32((int32_t)((float)sp[3] * cov + 0.5f), 0, 255);
        kgy_blend_pixel_bgra_u8(dp, sp[2], sp[1], sp[0], a8);
        continue;
      }

      float rx_c = ux - 0.5f;
      float r2 = rx_c * rx_c + ry_c * ry_c;
      float scale_bend = (1.0f + k * r2) * norm_k;
      float bx = rx_c * scale_bend + 0.5f;
      float by = ry_c * scale_bend + 0.5f;
      if (bx < 0.0f || bx > 1.0f || by < 0.0f || by > 1.0f) {
        uint32_t a8 = (uint32_t)kgy_clamp_i32((int32_t)(cov * 255.0f + 0.5f), 0, 255);
        kgy_blend_pixel_bgra_u8(dp, 0U, 0U, 0U, a8);
        continue;
      }
      int32_t sx = kgy_clamp_i32((int32_t)(rx + bx * rw), 0, phys_w - 1);
      int32_t sy = kgy_clamp_i32((int32_t)(ry + by * rh), 0, phys_h - 1);
      const uint8_t *sp = content_buf + ((size_t)sy * (size_t)phys_w + (size_t)sx) * 4;
      float cr = (float)sp[2];
      float cg = (float)sp[1];
      float cb = (float)sp[0];
      float gap = 0.5f - 0.5f * cosf(6.2831853f * by * rows);
      float scan_mul = 1.0f + vignette * vis_lines * (0.1f - 0.34f * (1.0f - gap));
      float vig_mul = kgy_max_f32(0.0f, 1.0f - vignette * 0.7f * r2);
      float mul = scan_mul * vig_mul;
      cr *= mul;
      cg *= mul;
      cb *= mul;
      float lx = rx_c + 0.2f;
      float ly = ry_c + 0.34f;
      float lamp = expf(-((lx * lx + ly * ly) * 9.0f)) * 0.035f * vignette * 255.0f;
      cr = kgy_clamp_f32(cr + lamp * 0.9f, 0.0f, 255.0f);
      cg = kgy_clamp_f32(cg + lamp * 0.95f, 0.0f, 255.0f);
      cb = kgy_clamp_f32(cb + lamp, 0.0f, 255.0f);
      uint32_t a8 = (uint32_t)kgy_clamp_i32((int32_t)(cov * 255.0f + 0.5f), 0, 255);
      kgy_blend_pixel_bgra_u8(dp, (uint32_t)(cr + 0.5f), (uint32_t)(cg + 0.5f), (uint32_t)(cb + 0.5f), a8);
    }
  }
}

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
) {
  (void)bg_a;
  if (!win || !win->open || phys_w <= 0 || phys_h <= 0) return 0;
  KgyCpuRasterState *c = kgy_cpu_ensure_state(win);
  if (!c) return 0;

  double t0 = kgy_monotonic_ms();

  int32_t resized = (!c->has_valid_frame || c->last_w != phys_w || c->last_h != phys_h ||
                     win->bgra_w != phys_w || win->bgra_h != phys_h);
  if (!kgy_win_ensure_bgra_buffer(win, phys_w, phys_h)) {
    return 0;
  }

  /* Scan once to see if any special quads (BackdropEffect, CrtGlass, StreamingSurface, etc.) exist. */
  int32_t has_special = 0;
  if (quad_count > 0 && quad_bytes) {
    for (int32_t i = 0; i < quad_count; i++) {
      float kf = kgy_read_f32_le(quad_bytes + (size_t)i * KGY_GPU_QUAD_STRIDE + 72);
      if (kf >= 6.5f) {
        has_special = 1;
        break;
      }
    }
  }

  /* Ensure quad scratch capacity */
  if (quad_count > c->quads_cap) {
    int32_t next_cap = c->quads_cap > 0 ? c->quads_cap * 2 : 256;
    while (next_cap < quad_count) next_cap *= 2;
    KgyCpuQuad *nq = (KgyCpuQuad *)realloc(c->quads, (size_t)next_cap * sizeof(KgyCpuQuad));
    if (!nq) return 0;
    c->quads = nq;
    c->quads_cap = next_cap;
  }

  int32_t tiles_x = (phys_w + KGY_TILE_SIZE - 1) / KGY_TILE_SIZE;
  int32_t tiles_y = (phys_h + KGY_TILE_SIZE - 1) / KGY_TILE_SIZE;
  int32_t total_tiles = tiles_x * tiles_y;

  if (tiles_y + 1 > c->bands_cap) {
    int32_t next_b = tiles_y + 16;
    int32_t *nc = (int32_t *)realloc(c->band_counts, (size_t)next_b * sizeof(int32_t));
    int32_t *no = (int32_t *)realloc(c->band_offsets, (size_t)next_b * sizeof(int32_t));
    if (!nc || !no) {
      if (nc) c->band_counts = nc;
      if (no) c->band_offsets = no;
      return 0;
    }
    c->band_counts = nc;
    c->band_offsets = no;
    c->bands_cap = next_b;
  }

  if (total_tiles > c->tiles_cap) {
    uint8_t *nd = (uint8_t *)realloc(c->tile_dirty, (size_t)total_tiles);
    int32_t *nl = (int32_t *)realloc(c->dirty_tiles, (size_t)total_tiles * sizeof(int32_t));
    if (!nd || !nl) {
      if (nd) c->tile_dirty = nd;
      if (nl) c->dirty_tiles = nl;
      return 0;
    }
    c->tile_dirty = nd;
    c->dirty_tiles = nl;
    c->tiles_cap = total_tiles;
  }

  /* Determine dirty tiles */
  int32_t use_full = (resized || has_special || win->gpu.damage_full || win->gpu.damage_count <= 0) ? 1 : 0;
  int32_t dirty_count = 0;
  int32_t dpx0 = 0, dpy0 = 0, dpx1 = phys_w, dpy1 = phys_h;
  if (use_full) {
    for (int32_t i = 0; i < total_tiles; i++) {
      c->dirty_tiles[i] = i;
    }
    dirty_count = total_tiles;
  } else {
    memset(c->tile_dirty, 0, (size_t)total_tiles);
    dpx0 = phys_w;
    dpy0 = phys_h;
    dpx1 = 0;
    dpy1 = 0;
    for (int32_t i = 0; i < win->gpu.damage_count; i++) {
      int32_t rx = win->gpu.damage_rects[i][0];
      int32_t ry = win->gpu.damage_rects[i][1];
      int32_t rw = win->gpu.damage_rects[i][2];
      int32_t rh = win->gpu.damage_rects[i][3];
      if (rw <= 0 || rh <= 0) continue;
      int32_t x0 = kgy_clamp_i32(rx, 0, phys_w);
      int32_t y0 = kgy_clamp_i32(ry, 0, phys_h);
      int32_t x1 = kgy_clamp_i32(rx + rw, 0, phys_w);
      int32_t y1 = kgy_clamp_i32(ry + rh, 0, phys_h);
      if (x0 >= x1 || y0 >= y1) continue;
      int32_t tx0 = x0 / KGY_TILE_SIZE;
      int32_t ty0 = y0 / KGY_TILE_SIZE;
      int32_t tx1 = (x1 - 1) / KGY_TILE_SIZE;
      int32_t ty1 = (y1 - 1) / KGY_TILE_SIZE;
      for (int32_t ty = ty0; ty <= ty1; ty++) {
        int32_t row_off = ty * tiles_x;
        for (int32_t tx = tx0; tx <= tx1; tx++) {
          c->tile_dirty[row_off + tx] = 1;
        }
      }
    }
    for (int32_t ty = 0; ty < tiles_y; ty++) {
      int32_t row_off = ty * tiles_x;
      for (int32_t tx = 0; tx < tiles_x; tx++) {
        int32_t tid = row_off + tx;
        if (c->tile_dirty[tid]) {
          c->dirty_tiles[dirty_count++] = tid;
          int32_t px0 = tx * KGY_TILE_SIZE;
          int32_t py0 = ty * KGY_TILE_SIZE;
          int32_t px1 = px0 + KGY_TILE_SIZE;
          int32_t py1 = py0 + KGY_TILE_SIZE;
          if (px1 > phys_w) px1 = phys_w;
          if (py1 > phys_h) py1 = phys_h;
          if (px0 < dpx0) dpx0 = px0;
          if (py0 < dpy0) dpy0 = py0;
          if (px1 > dpx1) dpx1 = px1;
          if (py1 > dpy1) dpy1 = py1;
        }
      }
    }
  }

  if (dirty_count > 0) {
    uint8_t br8 = (uint8_t)kgy_clamp_i32((int32_t)(kgy_clamp_f32(bg_r, 0.0f, 1.0f) * 255.0f + 0.5f), 0, 255);
    uint8_t bg8 = (uint8_t)kgy_clamp_i32((int32_t)(kgy_clamp_f32(bg_g, 0.0f, 1.0f) * 255.0f + 0.5f), 0, 255);
    uint8_t bb8 = (uint8_t)kgy_clamp_i32((int32_t)(kgy_clamp_f32(bg_b, 0.0f, 1.0f) * 255.0f + 0.5f), 0, 255);
    uint32_t bg_bgra = kgy_pack_bgra(br8, bg8, bb8, 255U);

    if (!has_special) {
      if (!kgy_cpu_dispatch_normal_run(
            c, win->bgra_buf, phys_w, phys_h, bg_bgra, 1,
            tiles_x, tiles_y, dirty_count, quad_bytes, 0, quad_count)) {
        return 0;
      }
    } else {
      /* Painter's-order multi-run dispatch preserving exact Z-order across Kind 0..6, 7, 8, 9, 10. */
      kgy_fill_span_opaque_bgra((uint32_t *)win->bgra_buf, phys_w * phys_h, bg_bgra);
      uint8_t *active_buf = win->bgra_buf;
      int32_t in_content_capture = 0;
      int32_t qi = 0;
      while (qi < quad_count) {
        const uint8_t *p = quad_bytes + (size_t)qi * KGY_GPU_QUAD_STRIDE;
        float kind_f = kgy_read_f32_le(p + 72);
        if (kind_f < 6.5f) {
          int32_t run_end = qi + 1;
          while (run_end < quad_count) {
            float nk = kgy_read_f32_le(quad_bytes + (size_t)run_end * KGY_GPU_QUAD_STRIDE + 72);
            if (nk >= 6.5f) break;
            run_end++;
          }
          if (!kgy_cpu_dispatch_normal_run(
                c, active_buf, phys_w, phys_h, bg_bgra, 0,
                tiles_x, tiles_y, dirty_count, quad_bytes, qi, run_end)) {
            return 0;
          }
          qi = run_end;
        } else if (kind_f >= 9.5f && kind_f < 10.5f) {
          kgy_cpu_draw_streaming_surface(c, active_buf, phys_w, phys_h, p);
          qi++;
        } else if (kind_f >= 6.5f && kind_f < 7.5f) {
          kgy_cpu_draw_backdrop_effect(win, active_buf, phys_w, phys_h, p);
          qi++;
        } else if (kind_f >= 7.5f && kind_f < 8.5f) {
          int32_t need_bytes = phys_w * phys_h * 4;
          if (need_bytes > c->content_buf_cap) {
            uint8_t *nb = (uint8_t *)realloc(c->content_buf, (size_t)need_bytes);
            if (nb) {
              c->content_buf = nb;
              c->content_buf_cap = need_bytes;
            }
          }
          if (c->content_buf && c->content_buf_cap >= need_bytes) {
            memset(c->content_buf, 0, (size_t)need_bytes);
            active_buf = c->content_buf;
            in_content_capture = 1;
          }
          qi++;
        } else if (kind_f >= 8.5f && kind_f < 9.5f) {
          if (in_content_capture && c->content_buf) {
            active_buf = win->bgra_buf;
            in_content_capture = 0;
            kgy_cpu_composite_crt_content(win, win->bgra_buf, c->content_buf, phys_w, phys_h, p);
          }
          qi++;
        } else {
          qi++;
        }
      }
    }
  }

  c->last_w = phys_w;
  c->last_h = phys_h;
  c->has_valid_frame = 1;
  win->bgra_w = phys_w;
  win->bgra_h = phys_h;
  win->present_count++;
  win->gpu.last_quad_count = quad_count;

  if (dirty_count > 0 && dpx1 > dpx0 && dpy1 > dpy0) {
    kgy_win_present_bgra_region(win, dpx0, dpy0, dpx1 - dpx0, dpy1 - dpy0);
  }

  win->gpu.last_frame_ms = (float)(kgy_monotonic_ms() - t0);
  return 1;
}
