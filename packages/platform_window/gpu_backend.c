#include "kaguya_window_internal.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

#if defined(_WIN32)
#define COBJMACROS
#include <d3d11.h>
#include <dxgi.h>
#include <d3dcompiler.h>
#define KGY_GLAPI APIENTRY
#elif defined(__linux__)
#include <dlfcn.h>
#include <time.h>
#define KGY_GLAPI
#elif defined(__APPLE__)
#include <time.h>
#define KGY_GLAPI
#else
#define KGY_GLAPI
#endif

/* ========================================================================= */
/* Common Helpers: Time, Env Parsing, Software Adapter Filtering             */
/* ========================================================================= */

double kgy_monotonic_ms(void) {
#if defined(_WIN32)
  static LARGE_INTEGER freq;
  static int freq_init = 0;
  if (!freq_init) {
    QueryPerformanceFrequency(&freq);
    freq_init = 1;
  }
  LARGE_INTEGER now;
  QueryPerformanceCounter(&now);
  return freq.QuadPart > 0
    ? ((double)now.QuadPart * 1000.0) / (double)freq.QuadPart
    : 0.0;
#elif defined(__linux__) || defined(__APPLE__)
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) == 0) {
    return (double)ts.tv_sec * 1000.0 + (double)ts.tv_nsec / 1000000.0;
  }
  return 0.0;
#else
  return 0.0;
#endif
}

void kgy_copy_str(char *dst, size_t cap, const char *src) {
  if (!dst || cap == 0) return;
  if (!src) {
    dst[0] = '\0';
    return;
  }
  size_t n = strlen(src);
  if (n >= cap) n = cap - 1;
  memcpy(dst, src, n);
  dst[n] = '\0';
}

static int kgy_str_contains_ci(const char *haystack, const char *needle) {
  if (!haystack || !needle || !needle[0]) return 0;
  size_t nlen = strlen(needle);
  for (const char *p = haystack; *p; p++) {
    size_t i = 0;
    while (i < nlen && p[i] && tolower((unsigned char)p[i]) == tolower((unsigned char)needle[i])) {
      i++;
    }
    if (i == nlen) return 1;
  }
  return 0;
}

#if defined(_WIN32) || defined(__linux__)
int kgy_allow_software_gpu(void) {
  const char *v = getenv("KAGUYA_GPU_ALLOW_SOFTWARE");
  return (v && (v[0] == '1' || v[0] == 't' || v[0] == 'T' || v[0] == 'y' || v[0] == 'Y')) ? 1 : 0;
}

int kgy_is_software_gl_renderer(const char *renderer) {
  if (!renderer || !renderer[0]) return 1;
  if (kgy_str_contains_ci(renderer, "gdi generic")) return 1;
  if (kgy_str_contains_ci(renderer, "llvmpipe")) return 1;
  if (kgy_str_contains_ci(renderer, "softpipe")) return 1;
  if (kgy_str_contains_ci(renderer, "swrast")) return 1;
  if (kgy_str_contains_ci(renderer, "microsoft basic render")) return 1;
  return 0;
}
#endif

int32_t kgy_resolve_render_pref(int32_t requested_pref, char *reason_out, size_t reason_cap) {
  if (reason_out && reason_cap > 0) reason_out[0] = '\0';
  if (requested_pref != KGY_RENDER_PREF_AUTO) {
    if (requested_pref == KGY_RENDER_PREF_CPU) {
      kgy_copy_str(reason_out, reason_cap, "explicitly configured to CpuSoftware");
    }
    return requested_pref;
  }
  const char *env = getenv("KAGUYA_RENDERER");
  if (!env || !env[0]) return KGY_RENDER_PREF_AUTO;
  if (kgy_str_contains_ci(env, "cpu") || kgy_str_contains_ci(env, "soft")) {
    kgy_copy_str(reason_out, reason_cap, "forced by KAGUYA_RENDERER=cpu");
    return KGY_RENDER_PREF_CPU;
  }
  if (kgy_str_contains_ci(env, "d3d11") || kgy_str_contains_ci(env, "dx11")) {
    return KGY_RENDER_PREF_D3D11;
  }
  if (kgy_str_contains_ci(env, "opengl") || kgy_str_contains_ci(env, "gl") || kgy_str_contains_ci(env, "egl")) {
    return KGY_RENDER_PREF_OPENGL;
  }
  if (kgy_str_contains_ci(env, "metal") || kgy_str_contains_ci(env, "mtl")) {
    return KGY_RENDER_PREF_METAL;
  }
  if (kgy_str_contains_ci(env, "gpu")) {
    return KGY_RENDER_PREF_GPU;
  }
  return KGY_RENDER_PREF_AUTO;
}

const char *kgy_render_backend_id(int32_t backend) {
  switch (backend) {
    case KGY_RENDER_BACKEND_WIN32_D3D11: return "win32-d3d11";
    case KGY_RENDER_BACKEND_WIN32_OPENGL3: return "win32-opengl3";
    case KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3: return "linux-glx-opengl3";
    case KGY_RENDER_BACKEND_LINUX_EGL_GLES3: return "linux-egl-gles3";
    case KGY_RENDER_BACKEND_MACOS_METAL: return "macos-metal";
    default: return "cpu-software";
  }
}

/* ========================================================================= */
/* Shared OpenGL 3.3 Core / OpenGL ES 3.0 Instanced 2D Renderer              */
/* ========================================================================= */

#if defined(_WIN32) || defined(__linux__)

typedef unsigned int KgyGLenum;
typedef unsigned char KgyGLboolean;
typedef unsigned int KgyGLbitfield;
typedef int KgyGLint;
typedef int KgyGLsizei;
typedef unsigned int KgyGLuint;
typedef float KgyGLfloat;
typedef char KgyGLchar;
typedef ptrdiff_t KgyGLsizeiptr;
typedef ptrdiff_t KgyGLintptr;

#define KGY_GL_FALSE                 0
#define KGY_GL_TRUE                  1
#define KGY_GL_TRIANGLES             0x0004
#define KGY_GL_ONE                   1
#define KGY_GL_SRC_ALPHA             0x0302
#define KGY_GL_ONE_MINUS_SRC_ALPHA   0x0303
#define KGY_GL_CULL_FACE             0x0B44
#define KGY_GL_DEPTH_TEST            0x0B71
#define KGY_GL_BLEND                 0x0BE2
#define KGY_GL_SCISSOR_TEST          0x0C11
#define KGY_GL_UNPACK_ALIGNMENT      0x0CF5
#define KGY_GL_PACK_ALIGNMENT        0x0D05
#define KGY_GL_TEXTURE_2D            0x0DE1
#define KGY_GL_UNSIGNED_BYTE         0x1401
#define KGY_GL_FLOAT                 0x1406
#define KGY_GL_RED                   0x1903
#define KGY_GL_RGBA                  0x1908
#define KGY_GL_VENDOR                0x1F00
#define KGY_GL_RENDERER              0x1F01
#define KGY_GL_VERSION               0x1F02
#define KGY_GL_NEAREST               0x2600
#define KGY_GL_LINEAR                0x2601
#define KGY_GL_TEXTURE_MAG_FILTER    0x2800
#define KGY_GL_TEXTURE_MIN_FILTER    0x2801
#define KGY_GL_TEXTURE_WRAP_S        0x2802
#define KGY_GL_TEXTURE_WRAP_T        0x2803
#define KGY_GL_REPEAT                0x2901
#define KGY_GL_RGBA8                 0x8058
#define KGY_GL_CLAMP_TO_EDGE         0x812F
#define KGY_GL_R8                    0x8229
#define KGY_GL_TEXTURE0              0x84C0
#define KGY_GL_TEXTURE1              0x84C1
#define KGY_GL_TEXTURE2              0x84C2
#define KGY_GL_TEXTURE3              0x84C3
#define KGY_GL_TEXTURE4              0x84C4
#define KGY_GL_TEXTURE5              0x84C5
#define KGY_GL_TEXTURE6              0x84C6
#define KGY_GL_TEXTURE7              0x84C7
#define KGY_GL_RGBA16F               0x881A
#define KGY_GL_ARRAY_BUFFER          0x8892
#define KGY_GL_STREAM_DRAW           0x88E0
#define KGY_GL_FRAGMENT_SHADER       0x8B30
#define KGY_GL_VERTEX_SHADER         0x8B31
#define KGY_GL_COMPILE_STATUS        0x8B81
#define KGY_GL_LINK_STATUS           0x8B82
#define KGY_GL_FRAMEBUFFER           0x8D40
#define KGY_GL_COLOR_ATTACHMENT0     0x8CE0
#define KGY_GL_COLOR_BUFFER_BIT      0x00004000

typedef struct {
  const unsigned char *(KGY_GLAPI *glGetString)(KgyGLenum);
  KgyGLenum (KGY_GLAPI *glGetError)(void);
  void (KGY_GLAPI *glViewport)(KgyGLint, KgyGLint, KgyGLsizei, KgyGLsizei);
  void (KGY_GLAPI *glScissor)(KgyGLint, KgyGLint, KgyGLsizei, KgyGLsizei);
  void (KGY_GLAPI *glClearColor)(KgyGLfloat, KgyGLfloat, KgyGLfloat, KgyGLfloat);
  void (KGY_GLAPI *glClear)(KgyGLbitfield);
  void (KGY_GLAPI *glEnable)(KgyGLenum);
  void (KGY_GLAPI *glDisable)(KgyGLenum);
  void (KGY_GLAPI *glBlendFuncSeparate)(KgyGLenum, KgyGLenum, KgyGLenum, KgyGLenum);
  void (KGY_GLAPI *glPixelStorei)(KgyGLenum, KgyGLint);
  void (KGY_GLAPI *glGenTextures)(KgyGLsizei, KgyGLuint *);
  void (KGY_GLAPI *glDeleteTextures)(KgyGLsizei, const KgyGLuint *);
  void (KGY_GLAPI *glActiveTexture)(KgyGLenum);
  void (KGY_GLAPI *glBindTexture)(KgyGLenum, KgyGLuint);
  void (KGY_GLAPI *glTexParameteri)(KgyGLenum, KgyGLenum, KgyGLint);
  void (KGY_GLAPI *glTexImage2D)(KgyGLenum, KgyGLint, KgyGLint, KgyGLsizei, KgyGLsizei, KgyGLint, KgyGLenum, KgyGLenum, const void *);
  void (KGY_GLAPI *glTexSubImage2D)(KgyGLenum, KgyGLint, KgyGLint, KgyGLint, KgyGLsizei, KgyGLsizei, KgyGLenum, KgyGLenum, const void *);
  KgyGLuint (KGY_GLAPI *glCreateShader)(KgyGLenum);
  void (KGY_GLAPI *glShaderSource)(KgyGLuint, KgyGLsizei, const KgyGLchar *const *, const KgyGLint *);
  void (KGY_GLAPI *glCompileShader)(KgyGLuint);
  void (KGY_GLAPI *glGetShaderiv)(KgyGLuint, KgyGLenum, KgyGLint *);
  void (KGY_GLAPI *glGetShaderInfoLog)(KgyGLuint, KgyGLsizei, KgyGLsizei *, KgyGLchar *);
  void (KGY_GLAPI *glDeleteShader)(KgyGLuint);
  KgyGLuint (KGY_GLAPI *glCreateProgram)(void);
  void (KGY_GLAPI *glAttachShader)(KgyGLuint, KgyGLuint);
  void (KGY_GLAPI *glLinkProgram)(KgyGLuint);
  void (KGY_GLAPI *glGetProgramiv)(KgyGLuint, KgyGLenum, KgyGLint *);
  void (KGY_GLAPI *glGetProgramInfoLog)(KgyGLuint, KgyGLsizei, KgyGLsizei *, KgyGLchar *);
  void (KGY_GLAPI *glDeleteProgram)(KgyGLuint);
  void (KGY_GLAPI *glUseProgram)(KgyGLuint);
  KgyGLint (KGY_GLAPI *glGetUniformLocation)(KgyGLuint, const KgyGLchar *);
  void (KGY_GLAPI *glUniform2f)(KgyGLint, KgyGLfloat, KgyGLfloat);
  void (KGY_GLAPI *glUniform4f)(KgyGLint, KgyGLfloat, KgyGLfloat, KgyGLfloat, KgyGLfloat);
  void (KGY_GLAPI *glUniform1i)(KgyGLint, KgyGLint);
  void (KGY_GLAPI *glUniform1fv)(KgyGLint, KgyGLsizei, const KgyGLfloat *);
  void (KGY_GLAPI *glGenVertexArrays)(KgyGLsizei, KgyGLuint *);
  void (KGY_GLAPI *glDeleteVertexArrays)(KgyGLsizei, const KgyGLuint *);
  void (KGY_GLAPI *glBindVertexArray)(KgyGLuint);
  void (KGY_GLAPI *glGenBuffers)(KgyGLsizei, KgyGLuint *);
  void (KGY_GLAPI *glDeleteBuffers)(KgyGLsizei, const KgyGLuint *);
  void (KGY_GLAPI *glBindBuffer)(KgyGLenum, KgyGLuint);
  void (KGY_GLAPI *glBufferData)(KgyGLenum, KgyGLsizeiptr, const void *, KgyGLenum);
  void (KGY_GLAPI *glBufferSubData)(KgyGLenum, KgyGLintptr, KgyGLsizeiptr, const void *);
  void (KGY_GLAPI *glEnableVertexAttribArray)(KgyGLuint);
  void (KGY_GLAPI *glVertexAttribPointer)(KgyGLuint, KgyGLint, KgyGLenum, KgyGLboolean, KgyGLsizei, const void *);
  void (KGY_GLAPI *glVertexAttribDivisor)(KgyGLuint, KgyGLuint);
  void (KGY_GLAPI *glDrawArrays)(KgyGLenum, KgyGLint, KgyGLsizei);
  void (KGY_GLAPI *glDrawArraysInstanced)(KgyGLenum, KgyGLint, KgyGLsizei, KgyGLsizei);
  void (KGY_GLAPI *glCopyTexSubImage2D)(KgyGLenum, KgyGLint, KgyGLint, KgyGLint, KgyGLint, KgyGLint, KgyGLsizei, KgyGLsizei);
  void (KGY_GLAPI *glGenFramebuffers)(KgyGLsizei, KgyGLuint *);
  void (KGY_GLAPI *glDeleteFramebuffers)(KgyGLsizei, const KgyGLuint *);
  void (KGY_GLAPI *glBindFramebuffer)(KgyGLenum, KgyGLuint);
  void (KGY_GLAPI *glFramebufferTexture2D)(KgyGLenum, KgyGLenum, KgyGLenum, KgyGLuint, KgyGLint);
  void (KGY_GLAPI *glFinish)(void);
  void (KGY_GLAPI *glReadPixels)(KgyGLint, KgyGLint, KgyGLsizei, KgyGLsizei, KgyGLenum, KgyGLenum, void *);
} KgyGlFns;

typedef struct {
  KgyGLint u_quad_rect;
  KgyGLint u_vp_size;
  KgyGLint u_meta;
  KgyGLint u_pointer;
  KgyGLint u_extra;
  KgyGLint u_rect_vp;
  KgyGLint u_params;
  KgyGLint u_tex[4];
  KgyGLint u_backdrop;
  KgyGLint u_raw_backdrop;
  KgyGLint u_content;
  KgyGLint u_history;
} KgyGlEffectLocs;

typedef struct {
  KgyGlFns fn;
  int is_gles;
  KgyGLuint program;
  KgyGLuint kawase_down_prog;
  KgyGLuint kawase_up_prog;
  KgyGLuint effect_vs;
  KgyGLuint fallback_tex;
  KgyGLuint vao;
  KgyGLuint empty_vao;
  KgyGLuint vbo;
  int32_t vbo_cap_bytes;
  KgyGLuint atlas_tex;
  int32_t atlas_w;
  int32_t atlas_h;
  KgyGLuint rgba_tex;
  int32_t rgba_w;
  int32_t rgba_h;
  struct {
    uint32_t id;
    int32_t w;
    int32_t h;
    KgyGLuint tex;
  } streams[KGY_MAX_STREAM_SURFACES];
  struct {
    uint32_t effect_id;
    KgyGLuint prog;
    KgyGLuint update_prog;
    KgyGlEffectLocs loc;
    KgyGlEffectLocs upd_loc;
  } custom_effects[KGY_MAX_CUSTOM_EFFECTS];
  struct {
    uint32_t tex_id;
    int32_t w;
    int32_t h;
    int32_t repeat;
    KgyGLuint tex;
  } custom_textures[KGY_MAX_CUSTOM_TEXTURES];
  struct {
    uint32_t node_id;
    int32_t front_idx;
    KgyGLuint tex[2];
    KgyGLuint fbo[2];
  } history_slots[KGY_MAX_HISTORY_SLOTS];
  KgyCustomEffectDrawCmd custom_draws[KGY_MAX_CUSTOM_DRAWS];
  int32_t custom_draw_count;
  uint64_t device_generation;
  KgyExternalTexEntry ext_textures[KGY_MAX_EXT_TEXTURES];
  KgyGLuint raw_tex;
  KgyGLuint kawase_a_tex;
  KgyGLuint kawase_b_tex;
  KgyGLuint content_tex;
  KgyGLuint fbo_a;
  KgyGLuint fbo_b;
  KgyGLuint fbo_content;
  int32_t off_w;
  int32_t off_h;
  KgyGLint u_viewport;
  KgyGLint u_atlas;
  KgyGLint u_rgba_atlas;
  KgyGLint u_backdrop_raw;
  KgyGLint u_backdrop_blur;
  KgyGLint u_content_tex;
  KgyGLint u_kdown_step;
  KgyGLint u_kdown_src;
  KgyGLint u_kup_step;
  KgyGLint u_kup_src;
#if defined(_WIN32)
  HMODULE gl_mod;
  HDC hdc;
  HGLRC hglrc;
  BOOL (WINAPI *wglMakeCurrent)(HDC, HGLRC);
  BOOL (WINAPI *wglDeleteContext)(HGLRC);
  BOOL (WINAPI *wglSwapIntervalEXT)(int);
#elif defined(__linux__)
  int is_egl;
  /* GLX handles */
  void *glx_ctx;
  /* EGL handles */
  void *egl_display;
  void *egl_surface;
  void *egl_ctx;
#endif
} KgyGlBackend;

static const char *KGY_GLSL_KAWASE_VS =
  "out vec2 v_uv;\n"
  "void main() {\n"
  "  vec2 p = vec2((gl_VertexID == 1) ? 3.0 : -1.0, (gl_VertexID == 2) ? 3.0 : -1.0);\n"
  "  gl_Position = vec4(p, 0.0, 1.0);\n"
  "  v_uv = (p + vec2(1.0)) * 0.5;\n"
  "}\n";

static const char *KGY_GLSL_EFFECT_VS_BODY =
  "uniform vec4 u_quad_rect;\n"
  "uniform vec4 u_vp_size;\n"
  "out vec2 v_local_uv;\n"
  "out vec2 v_px_pos;\n"
  "out float v_sd;\n"
  "void main() {\n"
  "  vec2 c = vec2(0.0, 0.0);\n"
  "  int vid = gl_VertexID % 6;\n"
  "  if (vid == 1) c = vec2(1.0, 0.0);\n"
  "  else if (vid == 2 || vid == 4) c = vec2(1.0, 1.0);\n"
  "  else if (vid == 5) c = vec2(0.0, 1.0);\n"
  "  float bleed = max(u_vp_size.z, 0.0);\n"
  "  vec2 qsz = max(u_quad_rect.zw, vec2(1.0, 1.0));\n"
  "  vec2 local_px = vec2(-bleed, -bleed) + c * (qsz + vec2(bleed * 2.0, bleed * 2.0));\n"
  "  vec2 screen_px = u_quad_rect.xy + local_px;\n"
  "  vec2 vp = max(u_vp_size.xy, vec2(1.0, 1.0));\n"
  "  vec2 ndc = vec2((screen_px.x / vp.x) * 2.0 - 1.0, 1.0 - (screen_px.y / vp.y) * 2.0);\n"
  "  gl_Position = vec4(ndc, 0.0, 1.0);\n"
  "  v_local_uv = local_px / qsz;\n"
  "  v_px_pos = local_px;\n"
  "  v_sd = 0.0;\n"
  "}\n";

static const char *KGY_GLSL_KAWASE_DOWN_FS =
  "uniform vec4 u_step;\n"
  "uniform sampler2D u_src;\n"
  "in vec2 v_uv;\n"
  "out vec4 frag_color;\n"
  "void main() {\n"
  "  vec2 hp = u_step.xy * u_step.z;\n"
  "  vec4 sum = texture(u_src, v_uv) * 4.0;\n"
  "  sum += texture(u_src, v_uv + vec2(-hp.x, -hp.y));\n"
  "  sum += texture(u_src, v_uv + vec2( hp.x, -hp.y));\n"
  "  sum += texture(u_src, v_uv + vec2(-hp.x,  hp.y));\n"
  "  sum += texture(u_src, v_uv + vec2( hp.x,  hp.y));\n"
  "  frag_color = sum * 0.125;\n"
  "}\n";

static const char *KGY_GLSL_KAWASE_UP_FS =
  "uniform vec4 u_step;\n"
  "uniform sampler2D u_src;\n"
  "in vec2 v_uv;\n"
  "out vec4 frag_color;\n"
  "void main() {\n"
  "  vec2 hp = u_step.xy * u_step.z;\n"
  "  vec4 sum = texture(u_src, v_uv + vec2(-hp.x * 2.0, 0.0));\n"
  "  sum += texture(u_src, v_uv + vec2(-hp.x,  hp.y)) * 2.0;\n"
  "  sum += texture(u_src, v_uv + vec2(0.0,  hp.y * 2.0));\n"
  "  sum += texture(u_src, v_uv + vec2( hp.x,  hp.y)) * 2.0;\n"
  "  sum += texture(u_src, v_uv + vec2( hp.x * 2.0, 0.0));\n"
  "  sum += texture(u_src, v_uv + vec2( hp.x, -hp.y)) * 2.0;\n"
  "  sum += texture(u_src, v_uv + vec2(0.0, -hp.y * 2.0));\n"
  "  sum += texture(u_src, v_uv + vec2(-hp.x, -hp.y)) * 2.0;\n"
  "  frag_color = sum / 12.0;\n"
  "}\n";

static const char *KGY_GLSL_VS_BODY =
  "layout(location = 0) in vec4 a_rect;\n"
  "layout(location = 1) in vec4 a_clip;\n"
  "layout(location = 2) in vec4 a_color;\n"
  "layout(location = 3) in vec4 a_uv;\n"
  "layout(location = 4) in vec4 a_params;\n"
  "layout(location = 5) in vec4 a_aux;\n"
  "uniform vec4 u_viewport;\n"
  "out vec4 v_rect;\n"
  "out vec4 v_clip;\n"
  "out vec4 v_color;\n"
  "out vec4 v_uv;\n"
  "out vec4 v_params;\n"
  "out vec4 v_aux;\n"
  "out vec2 v_texuv;\n"
  "void main() {\n"
  "  vec2 c = vec2(0.0, 0.0);\n"
  "  int vid = gl_VertexID % 6;\n"
  "  if (vid == 1) c = vec2(1.0, 0.0);\n"
  "  else if (vid == 2 || vid == 4) c = vec2(1.0, 1.0);\n"
  "  else if (vid == 5) c = vec2(0.0, 1.0);\n"
  "  float kind = a_params.z;\n"
  "  int flags = int(a_params.w + 0.5);\n"
  "  float pad = 0.0;\n"
  "  if (kind >= 2.5 && kind < 3.5) {\n"
  "    pad = ceil(3.0 * max(a_params.y, 0.0)) + 1.0;\n"
  "  } else if (kind >= 5.5 && kind < 6.5) {\n"
  "    pad = max(a_uv.w, 0.0) + 2.0;\n"
  "  } else if (kind < 1.5 && (kind >= 0.5 || a_params.x > 0.01)) {\n"
  "    pad = 1.0;\n"
  "  }\n"
  "  if ((flags & 4) != 0) {\n"
  "    pad += (a_rect.z + a_rect.w) * 0.5 + 2.0;\n"
  "  }\n"
  "  vec2 px = (a_rect.xy - vec2(pad)) + c * (a_rect.zw + vec2(pad * 2.0));\n"
  "  vec2 vp = max(u_viewport.xy, vec2(1.0, 1.0));\n"
  "  vec2 ndc = vec2((px.x / vp.x) * 2.0 - 1.0, 1.0 - (px.y / vp.y) * 2.0);\n"
  "  gl_Position = vec4(ndc, 0.0, 1.0);\n"
  "  v_rect = a_rect;\n"
  "  v_clip = a_clip;\n"
  "  v_color = a_color;\n"
  "  v_uv = a_uv;\n"
  "  v_params = a_params;\n"
  "  v_aux = a_aux;\n"
  "  v_texuv = mix(a_uv.xy, a_uv.zw, c);\n"
  "}\n";

static const char *KGY_GLSL_FS_BODY =
  "uniform vec4 u_viewport;\n"
  "uniform sampler2D u_atlas;\n"
  "uniform sampler2D u_rgba_atlas;\n"
  "uniform sampler2D u_backdrop_raw;\n"
  "uniform sampler2D u_backdrop_blur;\n"
  "uniform sampler2D u_content_tex;\n"
  "in vec4 v_rect;\n"
  "in vec4 v_clip;\n"
  "in vec4 v_color;\n"
  "in vec4 v_uv;\n"
  "in vec4 v_params;\n"
  "in vec4 v_aux;\n"
  "in vec2 v_texuv;\n"
  "out vec4 frag_color;\n"
  "float kgy_erf(float x) {\n"
  "  float s = sign(x);\n"
  "  float a = abs(x);\n"
  "  float t = 1.0 + (0.278393 + (0.230389 + (0.000972 + 0.078108 * a) * a) * a) * a;\n"
  "  float t2 = t * t;\n"
  "  return s - s / (t2 * t2);\n"
  "}\n"
  "float kgy_rbox_sdf(vec2 p, vec4 rect, float radius) {\n"
  "  vec2 hs = rect.zw * 0.5;\n"
  "  vec2 center = rect.xy + hs;\n"
  "  float r = clamp(radius, 0.0, min(hs.x, hs.y));\n"
  "  vec2 q = abs(p - center) - (hs - vec2(r));\n"
  "  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;\n"
  "}\n"
  "float kgy_hash12(vec2 p) {\n"
  "  vec3 p3 = fract(vec3(p.xyx) * 0.1031);\n"
  "  p3 += dot(p3, p3.yzx + 33.33);\n"
  "  return fract((p3.x + p3.y) * p3.z);\n"
  "}\n"
  "float kgy_box_shadow(vec2 p, vec4 rect, float radius, float sigma) {\n"
  "  vec2 half_sz = rect.zw * 0.5;\n"
  "  if (half_sz.x <= 0.0 || half_sz.y <= 0.0) return 0.0;\n"
  "  vec2 center = rect.xy + half_sz;\n"
  "  float r = clamp(radius, 0.0, min(half_sz.x, half_sz.y));\n"
  "  if (sigma <= 0.05) {\n"
  "    vec2 q = abs(p - center) - (half_sz - vec2(r));\n"
  "    float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;\n"
  "    return clamp(0.5 - d, 0.0, 1.0);\n"
  "  }\n"
  "  vec2 rel = p - center;\n"
  "  float inv_s = 1.0 / (1.41421356 * sigma);\n"
  "  if (r <= 0.01) {\n"
  "    float sx = 0.5 * (kgy_erf((rel.x + half_sz.x) * inv_s) - kgy_erf((rel.x - half_sz.x) * inv_s));\n"
  "    float sy = 0.5 * (kgy_erf((rel.y + half_sz.y) * inv_s) - kgy_erf((rel.y - half_sz.y) * inv_s));\n"
  "    return clamp(sx * sy, 0.0, 1.0);\n"
  "  }\n"
  "  float span = 3.0 * sigma;\n"
  "  float low = max(-half_sz.y, rel.y - span);\n"
  "  float high = min(half_sz.y, rel.y + span);\n"
  "  if (high <= low) return 0.0;\n"
  "  float step_y = (high - low) * 0.25;\n"
  "  float acc = 0.0;\n"
  "  float ya = low;\n"
  "  float erf_prev = kgy_erf((ya - rel.y) * inv_s);\n"
  "  for (int i = 0; i < 4; i++) {\n"
  "    float yb = ya + step_y;\n"
  "    float erf_next = kgy_erf((yb - rel.y) * inv_s);\n"
  "    float w = 0.5 * (erf_next - erf_prev);\n"
  "    float ym = 0.5 * (ya + yb);\n"
  "    float delta = min(half_sz.y - r - abs(ym), 0.0);\n"
  "    float curved = half_sz.x - r + sqrt(max(0.0, r * r - delta * delta));\n"
  "    float sx = 0.5 * (kgy_erf((rel.x + curved) * inv_s) - kgy_erf((rel.x - curved) * inv_s));\n"
  "    acc += sx * w;\n"
  "    ya = yb;\n"
  "    erf_prev = erf_next;\n"
  "  }\n"
  "  return clamp(acc, 0.0, 1.0);\n"
  "}\n"
  "void main() {\n"
  "  vec2 vp = max(u_viewport.xy, vec2(1.0, 1.0));\n"
  "  vec2 p = vec2(gl_FragCoord.x, vp.y - gl_FragCoord.y);\n"
  "  if (p.x < v_clip.x || p.y < v_clip.y || p.x > v_clip.x + v_clip.z || p.y > v_clip.y + v_clip.w) {\n"
  "    discard;\n"
  "  }\n"
  "  float kind = v_params.z;\n"
  "  int flags = int(v_params.w + 0.5);\n"
  "  float cm = 1.0;\n"
  "  if ((flags & 2) != 0) {\n"
  "    float cr = (kind >= 1.5 && kind < 2.5) || (kind >= 3.5 && kind < 4.5) || (kind >= 9.5) ? v_aux.y : ((kind >= 6.5) ? v_uv.w : v_uv.y);\n"
  "    if (cr > 0.01) {\n"
  "      cm = clamp(0.5 - kgy_rbox_sdf(p, v_clip, cr), 0.0, 1.0);\n"
  "      if (cm <= 0.001) discard;\n"
  "    }\n"
  "  }\n"
  "  vec2 lp = p;\n"
  "  if ((flags & 4) != 0) {\n"
  "    float ang = (kind >= 1.5 && kind < 2.5) || (kind >= 3.5 && kind < 4.5) || (kind >= 9.5) ? v_aux.x : v_uv.x;\n"
  "    vec2 ctr = v_rect.xy + v_rect.zw * 0.5;\n"
  "    vec2 d = p - ctr;\n"
  "    float cs = cos(ang); float sn = sin(ang);\n"
  "    lp = ctr + vec2(d.x * cs + d.y * sn, -d.x * sn + d.y * cs);\n"
  "  }\n"
  "  float qual = u_viewport.z;\n"
  "  if (kind >= 8.5 && kind < 9.5) {\n"
  "    float d = kgy_rbox_sdf(lp, v_rect, v_params.x);\n"
  "    float cov = clamp(0.5 - d, 0.0, 1.0) * cm * v_color.a;\n"
  "    if (cov <= 0.001) discard;\n"
  "    vec2 loc = (lp - v_rect.xy) / max(v_rect.zw, vec2(1.0));\n"
  "    if (qual >= 1.5) {\n"
  "      vec2 sp = v_rect.xy + loc * v_rect.zw;\n"
  "      vec4 ctex = texture(u_content_tex, vec2(sp.x / vp.x, 1.0 - sp.y / vp.y));\n"
  "      frag_color = vec4(ctex.rgb * cov, ctex.a * cov);\n"
  "      return;\n"
  "    }\n"
  "    vec2 cc = loc - vec2(0.5);\n"
  "    float k = (qual < 0.5) ? (0.16 * v_uv.y) : 0.0;\n"
  "    float r2 = dot(cc, cc);\n"
  "    vec2 bent = cc * (1.0 + k * r2) / (1.0 + k * 0.25) + vec2(0.5);\n"
  "    if (bent.x < 0.0 || bent.x > 1.0 || bent.y < 0.0 || bent.y > 1.0) {\n"
  "      frag_color = vec4(0.0, 0.0, 0.0, cov);\n"
  "      return;\n"
  "    }\n"
  "    vec2 sp = v_rect.xy + bent * v_rect.zw;\n"
  "    vec3 rgb = texture(u_content_tex, vec2(sp.x / vp.x, 1.0 - sp.y / vp.y)).rgb;\n"
  "    float rows = max(1.0, v_uv.x);\n"
  "    float vis = clamp(v_rect.w / rows / 1.5 - 1.0, 0.0, 1.0);\n"
  "    float gap = 0.5 - 0.5 * cos(6.2831853 * bent.y * rows);\n"
  "    float vig = v_uv.z;\n"
  "    rgb *= 1.0 + vig * vis * (0.1 - 0.34 * (1.0 - gap));\n"
  "    rgb *= max(0.0, 1.0 - vig * 0.7 * r2);\n"
  "    vec2 lamp = cc - vec2(-0.2, -0.34);\n"
  "    rgb += vec3(0.9, 0.95, 1.0) * exp(-dot(lamp, lamp) * 9.0) * 0.035 * vig;\n"
  "    frag_color = vec4(rgb * cov, cov);\n"
  "    return;\n"
  "  }\n"
  "  if (kind >= 6.5 && kind < 7.5) {\n"
  "    float d = kgy_rbox_sdf(lp, v_rect, v_params.x);\n"
  "    float op = max(v_aux.y, 0.001);\n"
  "    float cov = clamp(0.5 - d, 0.0, 1.0) * cm * op;\n"
  "    if (cov <= 0.001) discard;\n"
  "    float ta = clamp(v_color.a / op, 0.0, 1.0);\n"
  "    if (qual >= 1.5) {\n"
  "      float a_min = ta * cov;\n"
  "      frag_color = vec4(v_color.rgb * a_min, a_min);\n"
  "      return;\n"
  "    }\n"
  "    float mode = v_uv.x; float p1 = v_uv.y; float p2 = v_uv.z;\n"
  "    float sc = max(v_aux.x, 0.5);\n"
  "    vec2 suv = vec2(p.x / vp.x, 1.0 - p.y / vp.y);\n"
  "    vec3 bg_rgb = texture(u_backdrop_blur, suv).rgb;\n"
  "    if (mode > 1.5 && qual < 0.5) {\n"
  "      vec2 grad = vec2(dFdx(d), -dFdy(d));\n"
  "      vec2 nrm = grad / max(length(grad), 0.0001);\n"
  "      float edge = 1.0 - clamp(-d / max(p1, 1.0), 0.0, 1.0);\n"
  "      vec2 shift = vec2(nrm.x, -nrm.y) * (p2 * edge * edge) / vp;\n"
  "      bg_rgb.r = texture(u_backdrop_blur, clamp(suv + shift * 1.12, 0.001, 0.999)).r;\n"
  "      bg_rgb.g = texture(u_backdrop_blur, clamp(suv + shift, 0.001, 0.999)).g;\n"
  "      bg_rgb.b = texture(u_backdrop_blur, clamp(suv + shift * 0.88, 0.001, 0.999)).b;\n"
  "    } else if (mode < 0.5 && abs(p1 - 1.0) > 0.001) {\n"
  "      float luma = dot(bg_rgb, vec3(0.299, 0.587, 0.114));\n"
  "      bg_rgb = clamp(mix(vec3(luma), bg_rgb, p1), 0.0, 1.0);\n"
  "    }\n"
  "    vec3 col = bg_rgb * (1.0 - ta) + v_color.rgb * ta;\n"
  "    if (mode > 0.5 && mode < 1.5) {\n"
  "      if (qual < 0.5) col += (kgy_hash12(p) - 0.5) * (0.06 * p1);\n"
  "      float rim = exp(-pow((d + 0.8 * sc) / max(0.7 * sc, 0.5), 2.0)) * p2;\n"
  "      col += vec3(rim);\n"
  "    } else if (mode > 1.5) {\n"
  "      float rim = exp(-pow((d + 0.8 * sc) / max(0.7 * sc, 0.5), 2.0)) * 0.28;\n"
  "      vec2 loc = (lp - v_rect.xy) / max(v_rect.zw, vec2(1.0));\n"
  "      float t = dot(loc, vec2(0.7, 0.45));\n"
  "      vec3 rainbow = vec3(0.86, 0.78, 0.92) + vec3(0.14, 0.14, 0.10) * cos(6.28318 * (t + vec3(0.0, 0.33, 0.67)));\n"
  "      col += rainbow * rim;\n"
  "    }\n"
  "    col = clamp(col, 0.0, 1.0);\n"
  "    frag_color = vec4(col * cov, cov);\n"
  "    return;\n"
  "  }\n"
  "  if (kind >= 5.5 && kind < 6.5) {\n"
  "    float d = kgy_rbox_sdf(lp, v_rect, v_params.x);\n"
  "    float falloff = max(1.0, v_params.y * 0.45);\n"
  "    float halo = exp(-max(d, 0.0) / falloff) * v_uv.z * cm;\n"
  "    float a = clamp(v_color.a * halo, 0.0, 1.0);\n"
  "    if (a <= 0.001) discard;\n"
  "    frag_color = vec4(v_color.rgb * a, a);\n"
  "    return;\n"
  "  }\n"
  "  if (kind >= 4.5 && kind < 5.5) {\n"
  "    float d = kgy_rbox_sdf(lp, v_rect, v_params.x);\n"
  "    float inside = clamp(0.5 - d, 0.0, 1.0);\n"
  "    if (inside <= 0.001) discard;\n"
  "    float sp = v_aux.x;\n"
  "    vec4 ir = vec4(v_rect.x + v_uv.z + sp, v_rect.y + v_uv.w + sp, max(0.0, v_rect.z - sp * 2.0), max(0.0, v_rect.w - sp * 2.0));\n"
  "    float cov = (1.0 - kgy_box_shadow(lp, ir, max(0.0, v_params.x - sp), v_params.y)) * inside * cm;\n"
  "    float a = v_color.a * cov;\n"
  "    if (a <= 0.001) discard;\n"
  "    frag_color = vec4(v_color.rgb * a, a);\n"
  "    return;\n"
  "  }\n"
  "  if ((kind >= 3.5 && kind < 4.5) || kind >= 9.5) {\n"
  "    float mask = cm;\n"
  "    if (v_params.x > 0.01) {\n"
  "      mask *= clamp(0.5 - kgy_rbox_sdf(lp, v_rect, v_params.x), 0.0, 1.0);\n"
  "    }\n"
  "    vec2 tuv = v_texuv;\n"
  "    if ((flags & 4) != 0) {\n"
  "      vec2 loc = (lp - v_rect.xy) / max(v_rect.zw, vec2(1.0));\n"
  "      if (loc.x < 0.0 || loc.x > 1.0 || loc.y < 0.0 || loc.y > 1.0) discard;\n"
  "      tuv = mix(v_uv.xy, v_uv.zw, loc);\n"
  "    }\n"
  "    vec4 tex = texture(u_rgba_atlas, tuv);\n"
  "    float scale = v_color.a * mask;\n"
  "    float out_a = tex.a * scale;\n"
  "    if (out_a <= 0.001) discard;\n"
  "    frag_color = vec4(tex.rgb * v_color.rgb * scale, out_a);\n"
  "    return;\n"
  "  }\n"
  "  float cov = 1.0;\n"
  "  vec4 use_col = v_color;\n"
  "  if (kind >= 2.5) {\n"
  "    cov = kgy_box_shadow(lp, v_rect, v_params.x, v_params.y) * cm;\n"
  "  } else if (kind >= 1.5) {\n"
  "    vec2 tuv = v_texuv;\n"
  "    if ((flags & 4) != 0) {\n"
  "      vec2 loc = (lp - v_rect.xy) / max(v_rect.zw, vec2(1.0));\n"
  "      if (loc.x < 0.0 || loc.x > 1.0 || loc.y < 0.0 || loc.y > 1.0) discard;\n"
  "      tuv = mix(v_uv.xy, v_uv.zw, loc);\n"
  "    }\n"
  "    cov = texture(u_atlas, tuv).r * cm;\n"
  "  } else {\n"
  "    float d = kgy_rbox_sdf(lp, v_rect, v_params.x);\n"
  "    if (kind < 0.5) {\n"
  "      cov = ((v_params.x <= 0.01 && (flags & 4) == 0) ? 1.0 : clamp(0.5 - d, 0.0, 1.0)) * cm;\n"
  "    } else {\n"
  "      float sw = v_params.y;\n"
  "      float outer = clamp(0.5 - d, 0.0, 1.0);\n"
  "      float inner = clamp(d + sw + 0.5, 0.0, 1.0);\n"
  "      cov = min(outer, inner) * cm;\n"
  "    }\n"
  "    if (v_uv.w > 0.5) {\n"
  "      vec2 loc = (lp - v_rect.xy) / max(v_rect.zw, vec2(1.0));\n"
  "      float t = 0.0;\n"
  "      if (v_uv.w < 1.5) {\n"
  "        vec2 gdir = vec2(cos(v_uv.z), sin(v_uv.z));\n"
  "        t = clamp(dot(loc - vec2(0.5), gdir) + 0.5, 0.0, 1.0);\n"
  "      } else {\n"
  "        t = clamp(length((loc - vec2(0.5)) * 2.0), 0.0, 1.0);\n"
  "      }\n"
  "      use_col = mix(v_color, v_aux, t);\n"
  "    }\n"
  "  }\n"
  "  float a = use_col.a * cov;\n"
  "  if (a <= 0.001) discard;\n"
  "  frag_color = vec4(use_col.rgb * a, a);\n"
  "}\n";

static KgyGLuint kgy_gl_compile_shader(KgyGlFns *fn, KgyGLenum type, const char *header, const char *body) {
  KgyGLuint sh = fn->glCreateShader(type);
  if (!sh) return 0;
  const KgyGLchar *srcs[2] = { header, body };
  fn->glShaderSource(sh, 2, srcs, NULL);
  fn->glCompileShader(sh);
  KgyGLint ok = 0;
  fn->glGetShaderiv(sh, KGY_GL_COMPILE_STATUS, &ok);
  if (!ok) {
    fn->glDeleteShader(sh);
    return 0;
  }
  return sh;
}

static int kgy_gl_init_pipeline(KgyGlBackend *gl) {
  const char *hdr = gl->is_gles
    ? "#version 300 es\nprecision highp float;\n"
    : "#version 330 core\n";
  KgyGLuint vs = kgy_gl_compile_shader(&gl->fn, KGY_GL_VERTEX_SHADER, hdr, KGY_GLSL_VS_BODY);
  if (!vs) return 0;
  KgyGLuint fs = kgy_gl_compile_shader(&gl->fn, KGY_GL_FRAGMENT_SHADER, hdr, KGY_GLSL_FS_BODY);
  if (!fs) {
    gl->fn.glDeleteShader(vs);
    return 0;
  }
  KgyGLuint prog = gl->fn.glCreateProgram();
  if (!prog) {
    gl->fn.glDeleteShader(vs);
    gl->fn.glDeleteShader(fs);
    return 0;
  }
  gl->fn.glAttachShader(prog, vs);
  gl->fn.glAttachShader(prog, fs);
  gl->fn.glLinkProgram(prog);
  gl->fn.glDeleteShader(vs);
  gl->fn.glDeleteShader(fs);
  KgyGLint linked = 0;
  gl->fn.glGetProgramiv(prog, KGY_GL_LINK_STATUS, &linked);
  if (!linked) {
    gl->fn.glDeleteProgram(prog);
    return 0;
  }
  gl->program = prog;
  gl->u_viewport = gl->fn.glGetUniformLocation(prog, "u_viewport");
  gl->u_atlas = gl->fn.glGetUniformLocation(prog, "u_atlas");
  gl->u_rgba_atlas = gl->fn.glGetUniformLocation(prog, "u_rgba_atlas");
  gl->u_backdrop_raw = gl->fn.glGetUniformLocation(prog, "u_backdrop_raw");
  gl->u_backdrop_blur = gl->fn.glGetUniformLocation(prog, "u_backdrop_blur");
  gl->u_content_tex = gl->fn.glGetUniformLocation(prog, "u_content_tex");

  /* Optional Dual Kawase blur programs */
  KgyGLuint kvs = kgy_gl_compile_shader(&gl->fn, KGY_GL_VERTEX_SHADER, hdr, KGY_GLSL_KAWASE_VS);
  KgyGLuint kdfs = kgy_gl_compile_shader(&gl->fn, KGY_GL_FRAGMENT_SHADER, hdr, KGY_GLSL_KAWASE_DOWN_FS);
  KgyGLuint kufs = kgy_gl_compile_shader(&gl->fn, KGY_GL_FRAGMENT_SHADER, hdr, KGY_GLSL_KAWASE_UP_FS);
  if (kvs && kdfs) {
    KgyGLuint kp = gl->fn.glCreateProgram();
    gl->fn.glAttachShader(kp, kvs);
    gl->fn.glAttachShader(kp, kdfs);
    gl->fn.glLinkProgram(kp);
    KgyGLint ok = 0; gl->fn.glGetProgramiv(kp, KGY_GL_LINK_STATUS, &ok);
    if (ok) {
      gl->kawase_down_prog = kp;
      gl->u_kdown_step = gl->fn.glGetUniformLocation(kp, "u_step");
      gl->u_kdown_src = gl->fn.glGetUniformLocation(kp, "u_src");
    } else gl->fn.glDeleteProgram(kp);
  }
  if (kvs && kufs) {
    KgyGLuint kp = gl->fn.glCreateProgram();
    gl->fn.glAttachShader(kp, kvs);
    gl->fn.glAttachShader(kp, kufs);
    gl->fn.glLinkProgram(kp);
    KgyGLint ok = 0; gl->fn.glGetProgramiv(kp, KGY_GL_LINK_STATUS, &ok);
    if (ok) {
      gl->kawase_up_prog = kp;
      gl->u_kup_step = gl->fn.glGetUniformLocation(kp, "u_step");
      gl->u_kup_src = gl->fn.glGetUniformLocation(kp, "u_src");
    } else gl->fn.glDeleteProgram(kp);
  }
  if (kvs) gl->fn.glDeleteShader(kvs);
  if (kdfs) gl->fn.glDeleteShader(kdfs);
  if (kufs) gl->fn.glDeleteShader(kufs);

  gl->effect_vs = kgy_gl_compile_shader(&gl->fn, KGY_GL_VERTEX_SHADER, hdr, KGY_GLSL_EFFECT_VS_BODY);

  gl->fn.glGenTextures(1, &gl->fallback_tex);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->fallback_tex);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MIN_FILTER, KGY_GL_LINEAR);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MAG_FILTER, KGY_GL_LINEAR);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_S, KGY_GL_CLAMP_TO_EDGE);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_T, KGY_GL_CLAMP_TO_EDGE);
  gl->fn.glPixelStorei(KGY_GL_UNPACK_ALIGNMENT, 1);
  uint8_t neutral_rgba[4] = { 128, 128, 128, 255 };
  gl->fn.glTexImage2D(KGY_GL_TEXTURE_2D, 0, KGY_GL_RGBA8, 1, 1, 0, KGY_GL_RGBA, KGY_GL_UNSIGNED_BYTE, neutral_rgba);

  gl->fn.glGenVertexArrays(1, &gl->empty_vao);
  gl->fn.glGenVertexArrays(1, &gl->vao);
  gl->fn.glGenBuffers(1, &gl->vbo);
  gl->fn.glBindVertexArray(gl->vao);
  gl->fn.glBindBuffer(KGY_GL_ARRAY_BUFFER, gl->vbo);
  gl->vbo_cap_bytes = KGY_GPU_QUAD_STRIDE * 256;
  gl->fn.glBufferData(KGY_GL_ARRAY_BUFFER, gl->vbo_cap_bytes, NULL, KGY_GL_STREAM_DRAW);
  for (KgyGLuint loc = 0; loc < 6; loc++) {
    gl->fn.glEnableVertexAttribArray(loc);
    gl->fn.glVertexAttribPointer(
      loc,
      4,
      KGY_GL_FLOAT,
      KGY_GL_FALSE,
      KGY_GPU_QUAD_STRIDE,
      (const void *)(uintptr_t)(loc * 16U)
    );
    gl->fn.glVertexAttribDivisor(loc, 1);
  }
  gl->fn.glBindVertexArray(0);
  gl->fn.glBindBuffer(KGY_GL_ARRAY_BUFFER, 0);

  gl->fn.glGenTextures(1, &gl->atlas_tex);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->atlas_tex);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MIN_FILTER, KGY_GL_LINEAR);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MAG_FILTER, KGY_GL_LINEAR);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_S, KGY_GL_CLAMP_TO_EDGE);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_T, KGY_GL_CLAMP_TO_EDGE);
  gl->fn.glPixelStorei(KGY_GL_UNPACK_ALIGNMENT, 1);
  uint8_t zero = 0;
  gl->fn.glTexImage2D(KGY_GL_TEXTURE_2D, 0, KGY_GL_R8, 1, 1, 0, KGY_GL_RED, KGY_GL_UNSIGNED_BYTE, &zero);
  gl->atlas_w = 1;
  gl->atlas_h = 1;

  gl->fn.glGenTextures(1, &gl->rgba_tex);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->rgba_tex);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MIN_FILTER, KGY_GL_LINEAR);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MAG_FILTER, KGY_GL_LINEAR);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_S, KGY_GL_CLAMP_TO_EDGE);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_T, KGY_GL_CLAMP_TO_EDGE);
  gl->fn.glPixelStorei(KGY_GL_UNPACK_ALIGNMENT, 1);
  uint8_t zero_rgba[4] = { 0, 0, 0, 0 };
  gl->fn.glTexImage2D(KGY_GL_TEXTURE_2D, 0, KGY_GL_RGBA8, 1, 1, 0, KGY_GL_RGBA, KGY_GL_UNSIGNED_BYTE, zero_rgba);
  gl->rgba_w = 1;
  gl->rgba_h = 1;
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, 0);
  return 1;
}

static void kgy_gl_release_offscreen(KgyGlBackend *gl) {
  if (!gl) return;
  if (gl->fn.glDeleteFramebuffers) {
    if (gl->fbo_a) { gl->fn.glDeleteFramebuffers(1, &gl->fbo_a); gl->fbo_a = 0; }
    if (gl->fbo_b) { gl->fn.glDeleteFramebuffers(1, &gl->fbo_b); gl->fbo_b = 0; }
    if (gl->fbo_content) { gl->fn.glDeleteFramebuffers(1, &gl->fbo_content); gl->fbo_content = 0; }
  }
  if (gl->fn.glDeleteTextures) {
    if (gl->raw_tex) { gl->fn.glDeleteTextures(1, &gl->raw_tex); gl->raw_tex = 0; }
    if (gl->kawase_a_tex) { gl->fn.glDeleteTextures(1, &gl->kawase_a_tex); gl->kawase_a_tex = 0; }
    if (gl->kawase_b_tex) { gl->fn.glDeleteTextures(1, &gl->kawase_b_tex); gl->kawase_b_tex = 0; }
    if (gl->content_tex) { gl->fn.glDeleteTextures(1, &gl->content_tex); gl->content_tex = 0; }
  }
  gl->off_w = 0;
  gl->off_h = 0;
}

static void kgy_gl_alloc_rgba_tex(KgyGlBackend *gl, KgyGLuint *tex, int32_t w, int32_t h) {
  gl->fn.glGenTextures(1, tex);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, *tex);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MIN_FILTER, KGY_GL_LINEAR);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MAG_FILTER, KGY_GL_LINEAR);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_S, KGY_GL_CLAMP_TO_EDGE);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_T, KGY_GL_CLAMP_TO_EDGE);
  gl->fn.glTexImage2D(KGY_GL_TEXTURE_2D, 0, KGY_GL_RGBA8, w > 0 ? w : 1, h > 0 ? h : 1, 0, KGY_GL_RGBA, KGY_GL_UNSIGNED_BYTE, NULL);
}

static int kgy_gl_ensure_offscreen(KgyGlBackend *gl, int32_t w, int32_t h) {
  if (!gl->fn.glGenFramebuffers || !gl->fn.glBindFramebuffer || !gl->fn.glFramebufferTexture2D || !gl->fn.glCopyTexSubImage2D) {
    return 0;
  }
  if (gl->off_w == w && gl->off_h == h && gl->raw_tex && gl->fbo_a && gl->fbo_b && gl->fbo_content) {
    return 1;
  }
  kgy_gl_release_offscreen(gl);
  int32_t hw = w > 1 ? (w / 2) : 1;
  int32_t hh = h > 1 ? (h / 2) : 1;
  int32_t qw = hw > 1 ? (hw / 2) : 1;
  int32_t qh = hh > 1 ? (hh / 2) : 1;
  kgy_gl_alloc_rgba_tex(gl, &gl->raw_tex, w, h);
  kgy_gl_alloc_rgba_tex(gl, &gl->kawase_a_tex, hw, hh);
  kgy_gl_alloc_rgba_tex(gl, &gl->kawase_b_tex, qw, qh);
  kgy_gl_alloc_rgba_tex(gl, &gl->content_tex, w, h);
  gl->fn.glGenFramebuffers(1, &gl->fbo_a);
  gl->fn.glBindFramebuffer(KGY_GL_FRAMEBUFFER, gl->fbo_a);
  gl->fn.glFramebufferTexture2D(KGY_GL_FRAMEBUFFER, KGY_GL_COLOR_ATTACHMENT0, KGY_GL_TEXTURE_2D, gl->kawase_a_tex, 0);
  gl->fn.glGenFramebuffers(1, &gl->fbo_b);
  gl->fn.glBindFramebuffer(KGY_GL_FRAMEBUFFER, gl->fbo_b);
  gl->fn.glFramebufferTexture2D(KGY_GL_FRAMEBUFFER, KGY_GL_COLOR_ATTACHMENT0, KGY_GL_TEXTURE_2D, gl->kawase_b_tex, 0);
  gl->fn.glGenFramebuffers(1, &gl->fbo_content);
  gl->fn.glBindFramebuffer(KGY_GL_FRAMEBUFFER, gl->fbo_content);
  gl->fn.glFramebufferTexture2D(KGY_GL_FRAMEBUFFER, KGY_GL_COLOR_ATTACHMENT0, KGY_GL_TEXTURE_2D, gl->content_tex, 0);
  gl->fn.glBindFramebuffer(KGY_GL_FRAMEBUFFER, 0);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, 0);
  gl->off_w = w;
  gl->off_h = h;
  return 1;
}

static void kgy_gl_destroy_pipeline(KgyGlBackend *gl) {
  if (!gl) return;
  kgy_gl_release_offscreen(gl);
  for (int32_t i = 0; i < KGY_MAX_CUSTOM_EFFECTS; i++) {
    if (gl->custom_effects[i].prog && gl->fn.glDeleteProgram) {
      gl->fn.glDeleteProgram(gl->custom_effects[i].prog);
      gl->custom_effects[i].prog = 0;
    }
    if (gl->custom_effects[i].update_prog && gl->fn.glDeleteProgram) {
      gl->fn.glDeleteProgram(gl->custom_effects[i].update_prog);
      gl->custom_effects[i].update_prog = 0;
    }
    gl->custom_effects[i].effect_id = 0U;
  }
  for (int32_t i = 0; i < KGY_MAX_CUSTOM_TEXTURES; i++) {
    if (gl->custom_textures[i].tex && gl->fn.glDeleteTextures) {
      gl->fn.glDeleteTextures(1, &gl->custom_textures[i].tex);
      gl->custom_textures[i].tex = 0;
    }
    gl->custom_textures[i].tex_id = 0U;
  }
  for (int32_t i = 0; i < KGY_MAX_HISTORY_SLOTS; i++) {
    for (int b = 0; b < 2; b++) {
      if (gl->history_slots[i].fbo[b] && gl->fn.glDeleteFramebuffers) {
        gl->fn.glDeleteFramebuffers(1, &gl->history_slots[i].fbo[b]);
        gl->history_slots[i].fbo[b] = 0;
      }
      if (gl->history_slots[i].tex[b] && gl->fn.glDeleteTextures) {
        gl->fn.glDeleteTextures(1, &gl->history_slots[i].tex[b]);
        gl->history_slots[i].tex[b] = 0;
      }
    }
    gl->history_slots[i].node_id = 0U;
  }
  for (int32_t i = 0; i < KGY_MAX_STREAM_SURFACES; i++) {
    if (gl->streams[i].tex && gl->fn.glDeleteTextures) {
      gl->fn.glDeleteTextures(1, &gl->streams[i].tex);
      gl->streams[i].tex = 0;
    }
    gl->streams[i].id = 0U;
  }
  if (gl->effect_vs && gl->fn.glDeleteShader) { gl->fn.glDeleteShader(gl->effect_vs); gl->effect_vs = 0; }
  if (gl->fallback_tex && gl->fn.glDeleteTextures) { gl->fn.glDeleteTextures(1, &gl->fallback_tex); gl->fallback_tex = 0; }
  if (gl->kawase_down_prog && gl->fn.glDeleteProgram) { gl->fn.glDeleteProgram(gl->kawase_down_prog); gl->kawase_down_prog = 0; }
  if (gl->kawase_up_prog && gl->fn.glDeleteProgram) { gl->fn.glDeleteProgram(gl->kawase_up_prog); gl->kawase_up_prog = 0; }
  if (gl->empty_vao && gl->fn.glDeleteVertexArrays) { gl->fn.glDeleteVertexArrays(1, &gl->empty_vao); gl->empty_vao = 0; }
  if (gl->rgba_tex && gl->fn.glDeleteTextures) {
    gl->fn.glDeleteTextures(1, &gl->rgba_tex);
    gl->rgba_tex = 0;
  }
  if (gl->atlas_tex && gl->fn.glDeleteTextures) {
    gl->fn.glDeleteTextures(1, &gl->atlas_tex);
    gl->atlas_tex = 0;
  }
  if (gl->vbo && gl->fn.glDeleteBuffers) {
    gl->fn.glDeleteBuffers(1, &gl->vbo);
    gl->vbo = 0;
  }
  if (gl->vao && gl->fn.glDeleteVertexArrays) {
    gl->fn.glDeleteVertexArrays(1, &gl->vao);
    gl->vao = 0;
  }
  if (gl->program && gl->fn.glDeleteProgram) {
    gl->fn.glDeleteProgram(gl->program);
    gl->program = 0;
  }
}

static int32_t kgy_gl_atlas_reset(KgyGlBackend *gl, int32_t w, int32_t h) {
  if (!gl || !gl->atlas_tex || w <= 0 || h <= 0) return 0;
  uint8_t *zeros = (uint8_t *)calloc((size_t)w * (size_t)h, 1);
  if (!zeros) return 0;
  gl->fn.glActiveTexture(KGY_GL_TEXTURE0);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->atlas_tex);
  gl->fn.glPixelStorei(KGY_GL_UNPACK_ALIGNMENT, 1);
  gl->fn.glTexImage2D(KGY_GL_TEXTURE_2D, 0, KGY_GL_R8, w, h, 0, KGY_GL_RED, KGY_GL_UNSIGNED_BYTE, zeros);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, 0);
  free(zeros);
  gl->atlas_w = w;
  gl->atlas_h = h;
  return 1;
}

static int32_t kgy_gl_atlas_upload(
  KgyGlBackend *gl,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *alpha
) {
  if (!gl || !gl->atlas_tex || !alpha || w <= 0 || h <= 0) return 0;
  if (x < 0 || y < 0 || x + w > gl->atlas_w || y + h > gl->atlas_h) return 0;
  gl->fn.glActiveTexture(KGY_GL_TEXTURE0);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->atlas_tex);
  gl->fn.glPixelStorei(KGY_GL_UNPACK_ALIGNMENT, 1);
  gl->fn.glTexSubImage2D(KGY_GL_TEXTURE_2D, 0, x, y, w, h, KGY_GL_RED, KGY_GL_UNSIGNED_BYTE, alpha);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, 0);
  return 1;
}

static int32_t kgy_gl_rgba_atlas_reset(KgyGlBackend *gl, int32_t w, int32_t h) {
  if (!gl || !gl->rgba_tex || w <= 0 || h <= 0) return 0;
  uint8_t *zeros = (uint8_t *)calloc((size_t)w * (size_t)h * 4, 1);
  if (!zeros) return 0;
  gl->fn.glActiveTexture(KGY_GL_TEXTURE1);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->rgba_tex);
  gl->fn.glPixelStorei(KGY_GL_UNPACK_ALIGNMENT, 1);
  gl->fn.glTexImage2D(KGY_GL_TEXTURE_2D, 0, KGY_GL_RGBA8, w, h, 0, KGY_GL_RGBA, KGY_GL_UNSIGNED_BYTE, zeros);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, 0);
  gl->fn.glActiveTexture(KGY_GL_TEXTURE0);
  free(zeros);
  gl->rgba_w = w;
  gl->rgba_h = h;
  return 1;
}

static int32_t kgy_gl_rgba_atlas_upload(
  KgyGlBackend *gl,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *rgba
) {
  if (!gl || !gl->rgba_tex || !rgba || w <= 0 || h <= 0) return 0;
  if (x < 0 || y < 0 || x + w > gl->rgba_w || y + h > gl->rgba_h) return 0;
  gl->fn.glActiveTexture(KGY_GL_TEXTURE1);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->rgba_tex);
  gl->fn.glPixelStorei(KGY_GL_UNPACK_ALIGNMENT, 1);
  gl->fn.glTexSubImage2D(KGY_GL_TEXTURE_2D, 0, x, y, w, h, KGY_GL_RGBA, KGY_GL_UNSIGNED_BYTE, rgba);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, 0);
  gl->fn.glActiveTexture(KGY_GL_TEXTURE0);
  return 1;
}

static void kgy_gl_set_instance_base(KgyGlBackend *gl, int32_t base_instance) {
  size_t base_off = (size_t)base_instance * (size_t)KGY_GPU_QUAD_STRIDE;
  for (KgyGLuint loc = 0; loc < 6; loc++) {
    gl->fn.glVertexAttribPointer(
      loc,
      4,
      KGY_GL_FLOAT,
      KGY_GL_FALSE,
      KGY_GPU_QUAD_STRIDE,
      (const void *)(uintptr_t)(base_off + (size_t)loc * 16U)
    );
  }
}

static void kgy_gl_kawase_pass(
  KgyGlBackend *gl,
  KgyGLuint src_tex,
  KgyGLuint dst_fbo,
  KgyGLuint prog,
  KgyGLint u_step,
  KgyGLint u_src,
  int32_t dst_w,
  int32_t dst_h,
  float inv_w,
  float inv_h,
  float offset
) {
  if (!prog || !gl->fn.glDrawArrays || !gl->fn.glUniform4f) return;
  gl->fn.glBindFramebuffer(KGY_GL_FRAMEBUFFER, dst_fbo);
  gl->fn.glViewport(0, 0, dst_w, dst_h);
  gl->fn.glDisable(KGY_GL_BLEND);
  gl->fn.glUseProgram(prog);
  gl->fn.glUniform4f(u_step, inv_w, inv_h, offset, 0.0f);
  gl->fn.glActiveTexture(KGY_GL_TEXTURE0);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, src_tex);
  gl->fn.glUniform1i(u_src, 0);
  gl->fn.glBindVertexArray(gl->empty_vao);
  gl->fn.glDrawArrays(KGY_GL_TRIANGLES, 0, 3);
}

static void kgy_gl_restore_main_state(
  KgyGlBackend *gl,
  KgyGLuint cur_fbo,
  int32_t phys_w,
  int32_t phys_h,
  int32_t effect_quality
) {
  if (gl->fn.glBindFramebuffer) {
    gl->fn.glBindFramebuffer(KGY_GL_FRAMEBUFFER, cur_fbo);
  }
  gl->fn.glViewport(0, 0, phys_w, phys_h);
  gl->fn.glDisable(KGY_GL_SCISSOR_TEST);
  gl->fn.glEnable(KGY_GL_BLEND);
  gl->fn.glBlendFuncSeparate(KGY_GL_ONE, KGY_GL_ONE_MINUS_SRC_ALPHA, KGY_GL_ONE, KGY_GL_ONE_MINUS_SRC_ALPHA);
  gl->fn.glUseProgram(gl->program);
  if (gl->fn.glUniform4f) {
    gl->fn.glUniform4f(gl->u_viewport, (float)phys_w, (float)phys_h, (float)effect_quality, 0.0f);
  }
  gl->fn.glActiveTexture(KGY_GL_TEXTURE0);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->atlas_tex);
  gl->fn.glUniform1i(gl->u_atlas, 0);
  gl->fn.glActiveTexture(KGY_GL_TEXTURE1);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->rgba_tex);
  gl->fn.glUniform1i(gl->u_rgba_atlas, 1);
  if (gl->raw_tex) {
    gl->fn.glActiveTexture(KGY_GL_TEXTURE2);
    gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->raw_tex);
    gl->fn.glUniform1i(gl->u_backdrop_raw, 2);
  }
  if (gl->kawase_a_tex) {
    gl->fn.glActiveTexture(KGY_GL_TEXTURE3);
    gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->kawase_a_tex);
    gl->fn.glUniform1i(gl->u_backdrop_blur, 3);
  }
  if (gl->content_tex) {
    gl->fn.glActiveTexture(KGY_GL_TEXTURE4);
    /* Avoid GL framebuffer feedback loop when rendering into fbo_content (which attaches content_tex). */
    gl->fn.glBindTexture(
      KGY_GL_TEXTURE_2D,
      (cur_fbo != 0 && cur_fbo == gl->fbo_content) ? gl->fallback_tex : gl->content_tex
    );
    gl->fn.glUniform1i(gl->u_content_tex, 4);
  }
  gl->fn.glActiveTexture(KGY_GL_TEXTURE0);
  gl->fn.glBindVertexArray(gl->vao);
  gl->fn.glBindBuffer(KGY_GL_ARRAY_BUFFER, gl->vbo);
}

static void kgy_gl_capture_and_blur(
  KgyGlBackend *gl,
  KgyGLuint cur_fbo,
  int32_t phys_w,
  int32_t phys_h,
  float blur_px,
  int32_t effect_quality
) {
  if (effect_quality >= 2 || !kgy_gl_ensure_offscreen(gl, phys_w, phys_h)) return;
  gl->fn.glBindFramebuffer(KGY_GL_FRAMEBUFFER, cur_fbo);
  gl->fn.glDisable(KGY_GL_SCISSOR_TEST);
  gl->fn.glActiveTexture(KGY_GL_TEXTURE2);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->raw_tex);
  gl->fn.glCopyTexSubImage2D(KGY_GL_TEXTURE_2D, 0, 0, 0, 0, 0, phys_w, phys_h);
  int32_t hw = phys_w > 1 ? (phys_w / 2) : 1;
  int32_t hh = phys_h > 1 ? (phys_h / 2) : 1;
  int32_t qw = hw > 1 ? (hw / 2) : 1;
  int32_t qh = hh > 1 ? (hh / 2) : 1;
  float off1 = blur_px * 0.22f; if (off1 < 1.0f) off1 = 1.0f; if (off1 > 6.0f) off1 = 6.0f;
  kgy_gl_kawase_pass(gl, gl->raw_tex, gl->fbo_a, gl->kawase_down_prog, gl->u_kdown_step, gl->u_kdown_src, hw, hh, 1.0f / (float)phys_w, 1.0f / (float)phys_h, off1);
  if (effect_quality == 0 && blur_px > 5.0f) {
    float off2 = blur_px * 0.28f; if (off2 < 1.5f) off2 = 1.5f; if (off2 > 8.0f) off2 = 8.0f;
    kgy_gl_kawase_pass(gl, gl->kawase_a_tex, gl->fbo_b, gl->kawase_down_prog, gl->u_kdown_step, gl->u_kdown_src, qw, qh, 1.0f / (float)hw, 1.0f / (float)hh, off2);
    kgy_gl_kawase_pass(gl, gl->kawase_b_tex, gl->fbo_a, gl->kawase_up_prog, gl->u_kup_step, gl->u_kup_src, hw, hh, 1.0f / (float)qw, 1.0f / (float)qh, off2);
  }
}

static void kgy_gl_query_effect_locs(KgyGlBackend *gl, KgyGLuint prog, KgyGlEffectLocs *loc) {
  loc->u_quad_rect = gl->fn.glGetUniformLocation(prog, "u_quad_rect");
  loc->u_vp_size = gl->fn.glGetUniformLocation(prog, "u_vp_size");
  loc->u_meta = gl->fn.glGetUniformLocation(prog, "u_meta");
  loc->u_pointer = gl->fn.glGetUniformLocation(prog, "u_pointer");
  loc->u_extra = gl->fn.glGetUniformLocation(prog, "u_extra");
  loc->u_rect_vp = gl->fn.glGetUniformLocation(prog, "u_rect_vp");
  loc->u_params = gl->fn.glGetUniformLocation(prog, "u_params");
  loc->u_tex[0] = gl->fn.glGetUniformLocation(prog, "u_tex0");
  loc->u_tex[1] = gl->fn.glGetUniformLocation(prog, "u_tex1");
  loc->u_tex[2] = gl->fn.glGetUniformLocation(prog, "u_tex2");
  loc->u_tex[3] = gl->fn.glGetUniformLocation(prog, "u_tex3");
  loc->u_backdrop = gl->fn.glGetUniformLocation(prog, "u_backdrop");
  loc->u_raw_backdrop = gl->fn.glGetUniformLocation(prog, "u_raw_backdrop");
  loc->u_content = gl->fn.glGetUniformLocation(prog, "u_content");
  loc->u_history = gl->fn.glGetUniformLocation(prog, "u_history");
}

static KgyGLuint kgy_gl_compile_custom_fs_prog(KgyGlBackend *gl, const char *src, int32_t src_len) {
  if (!gl || !gl->effect_vs || !src || src_len <= 0) return 0;
  char *buf = NULL;
  const KgyGLchar *use_src = src;
  KgyGLint use_len = (KgyGLint)src_len;
  if (gl->is_gles && src_len >= 17 && memcmp(src, "#version 330 core", 17) == 0) {
    const char *es_hdr = "#version 300 es\nprecision highp float;";
    size_t es_len = strlen(es_hdr);
    size_t tail_len = (size_t)(src_len - 17);
    buf = (char *)malloc(es_len + tail_len + 1);
    if (!buf) return 0;
    memcpy(buf, es_hdr, es_len);
    memcpy(buf + es_len, src + 17, tail_len);
    buf[es_len + tail_len] = '\0';
    use_src = buf;
    use_len = (KgyGLint)(es_len + tail_len);
  }
  KgyGLuint fs = gl->fn.glCreateShader(KGY_GL_FRAGMENT_SHADER);
  if (!fs) {
    free(buf);
    return 0;
  }
  gl->fn.glShaderSource(fs, 1, &use_src, &use_len);
  gl->fn.glCompileShader(fs);
  free(buf);
  KgyGLint ok = 0;
  gl->fn.glGetShaderiv(fs, KGY_GL_COMPILE_STATUS, &ok);
  if (!ok) {
    if (gl->fn.glGetShaderInfoLog) {
      char log[512];
      KgyGLsizei log_len = 0;
      gl->fn.glGetShaderInfoLog(fs, (KgyGLsizei)(sizeof(log) - 1), &log_len, log);
      log[log_len > 0 ? log_len : 0] = '\0';
      fprintf(stderr, "[kaguya gl] custom fragment shader compile failed: %s\n", log);
    }
    gl->fn.glDeleteShader(fs);
    return 0;
  }
  KgyGLuint prog = gl->fn.glCreateProgram();
  if (!prog) {
    gl->fn.glDeleteShader(fs);
    return 0;
  }
  gl->fn.glAttachShader(prog, gl->effect_vs);
  gl->fn.glAttachShader(prog, fs);
  gl->fn.glLinkProgram(prog);
  gl->fn.glDeleteShader(fs);
  KgyGLint linked = 0;
  gl->fn.glGetProgramiv(prog, KGY_GL_LINK_STATUS, &linked);
  if (!linked) {
    if (gl->fn.glGetProgramInfoLog) {
      char log[512];
      KgyGLsizei log_len = 0;
      gl->fn.glGetProgramInfoLog(prog, (KgyGLsizei)(sizeof(log) - 1), &log_len, log);
      log[log_len > 0 ? log_len : 0] = '\0';
      fprintf(stderr, "[kaguya gl] custom shader program link failed: %s\n", log);
    }
    gl->fn.glDeleteProgram(prog);
    return 0;
  }
  return prog;
}

static int32_t kgy_gl_register_effect(
  KgyGlBackend *gl,
  uint32_t effect_id,
  const char *glsl_ps,
  int32_t glsl_ps_len,
  const char *glsl_upd_ps,
  int32_t glsl_upd_len
) {
  if (!gl || !gl->effect_vs || effect_id == 0U || !glsl_ps || glsl_ps_len <= 0) return 0;
  int32_t slot = -1;
  for (int32_t i = 0; i < KGY_MAX_CUSTOM_EFFECTS; i++) {
    if (gl->custom_effects[i].effect_id == effect_id) { slot = i; break; }
  }
  if (slot < 0) {
    for (int32_t i = 0; i < KGY_MAX_CUSTOM_EFFECTS; i++) {
      if (gl->custom_effects[i].effect_id == 0U) { slot = i; break; }
    }
  }
  if (slot < 0) return 0;

  KgyGLuint new_prog = kgy_gl_compile_custom_fs_prog(gl, glsl_ps, glsl_ps_len);
  if (!new_prog) return 0;
  KgyGLuint new_upd = 0;
  if (glsl_upd_ps && glsl_upd_len > 0) {
    new_upd = kgy_gl_compile_custom_fs_prog(gl, glsl_upd_ps, glsl_upd_len);
  }
  if (gl->custom_effects[slot].prog) gl->fn.glDeleteProgram(gl->custom_effects[slot].prog);
  if (gl->custom_effects[slot].update_prog) gl->fn.glDeleteProgram(gl->custom_effects[slot].update_prog);
  gl->custom_effects[slot].effect_id = effect_id;
  gl->custom_effects[slot].prog = new_prog;
  gl->custom_effects[slot].update_prog = new_upd;
  kgy_gl_query_effect_locs(gl, new_prog, &gl->custom_effects[slot].loc);
  if (new_upd) {
    kgy_gl_query_effect_locs(gl, new_upd, &gl->custom_effects[slot].upd_loc);
  }
  return 1;
}

static int32_t kgy_gl_upload_effect_texture(
  KgyGlBackend *gl,
  uint32_t tex_id,
  int32_t w,
  int32_t h,
  const uint8_t *rgba,
  int32_t repeat
) {
  if (!gl || tex_id == 0U || w <= 0 || h <= 0 || !rgba) return 0;
  int32_t slot = -1;
  for (int32_t i = 0; i < KGY_MAX_CUSTOM_TEXTURES; i++) {
    if (gl->custom_textures[i].tex_id == tex_id) { slot = i; break; }
  }
  if (slot < 0) {
    for (int32_t i = 0; i < KGY_MAX_CUSTOM_TEXTURES; i++) {
      if (gl->custom_textures[i].tex_id == 0U) { slot = i; break; }
    }
  }
  if (slot < 0) return 0;
  if (!gl->custom_textures[slot].tex) {
    gl->fn.glGenTextures(1, &gl->custom_textures[slot].tex);
  }
  if (!gl->custom_textures[slot].tex) return 0;
  KgyGLint wrap = repeat ? KGY_GL_REPEAT : KGY_GL_CLAMP_TO_EDGE;
  gl->fn.glActiveTexture(KGY_GL_TEXTURE0);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->custom_textures[slot].tex);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MIN_FILTER, KGY_GL_LINEAR);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MAG_FILTER, KGY_GL_LINEAR);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_S, wrap);
  gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_T, wrap);
  gl->fn.glPixelStorei(KGY_GL_UNPACK_ALIGNMENT, 1);
  gl->fn.glTexImage2D(KGY_GL_TEXTURE_2D, 0, KGY_GL_RGBA8, w, h, 0, KGY_GL_RGBA, KGY_GL_UNSIGNED_BYTE, rgba);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->atlas_tex);
  gl->custom_textures[slot].tex_id = tex_id;
  gl->custom_textures[slot].w = w;
  gl->custom_textures[slot].h = h;
  gl->custom_textures[slot].repeat = repeat ? 1 : 0;
  return 1;
}

static int32_t kgy_gl_ensure_history_slot(KgyGlBackend *gl, uint32_t node_id) {
  if (!gl || node_id == 0U || !gl->fn.glGenFramebuffers || !gl->fn.glBindFramebuffer || !gl->fn.glFramebufferTexture2D) {
    return -1;
  }
  int32_t slot = -1;
  for (int32_t i = 0; i < KGY_MAX_HISTORY_SLOTS; i++) {
    if (gl->history_slots[i].node_id == node_id) { slot = i; break; }
  }
  if (slot < 0) {
    for (int32_t i = 0; i < KGY_MAX_HISTORY_SLOTS; i++) {
      if (gl->history_slots[i].node_id == 0U) { slot = i; break; }
    }
  }
  if (slot < 0) return -1;
  if (gl->history_slots[slot].tex[0] && gl->history_slots[slot].tex[1] &&
      gl->history_slots[slot].fbo[0] && gl->history_slots[slot].fbo[1]) {
    return slot;
  }
  for (int b = 0; b < 2; b++) {
    gl->fn.glGenTextures(1, &gl->history_slots[slot].tex[b]);
    gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->history_slots[slot].tex[b]);
    gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MIN_FILTER, KGY_GL_LINEAR);
    gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MAG_FILTER, KGY_GL_LINEAR);
    gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_S, KGY_GL_CLAMP_TO_EDGE);
    gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_T, KGY_GL_CLAMP_TO_EDGE);
    gl->fn.glTexImage2D(KGY_GL_TEXTURE_2D, 0, KGY_GL_RGBA16F, 128, 4, 0, KGY_GL_RGBA, KGY_GL_FLOAT, NULL);
    gl->fn.glGenFramebuffers(1, &gl->history_slots[slot].fbo[b]);
    gl->fn.glBindFramebuffer(KGY_GL_FRAMEBUFFER, gl->history_slots[slot].fbo[b]);
    gl->fn.glFramebufferTexture2D(KGY_GL_FRAMEBUFFER, KGY_GL_COLOR_ATTACHMENT0, KGY_GL_TEXTURE_2D, gl->history_slots[slot].tex[b], 0);
    gl->fn.glViewport(0, 0, 128, 4);
    gl->fn.glDisable(KGY_GL_SCISSOR_TEST);
    gl->fn.glClearColor(0.0f, 0.0f, 0.0f, 0.0f);
    gl->fn.glClear(KGY_GL_COLOR_BUFFER_BIT);
  }
  gl->fn.glBindFramebuffer(KGY_GL_FRAMEBUFFER, 0);
  gl->history_slots[slot].node_id = node_id;
  gl->history_slots[slot].front_idx = 0;
  return slot;
}

static void kgy_gl_bind_effect_uniforms(
  KgyGlBackend *gl,
  const KgyGlEffectLocs *loc,
  float qx, float qy, float qw, float qh,
  float vp_w, float vp_h, float bleed,
  float meta_w, float meta_h, float scale, float time_s,
  float ptr_x, float ptr_y, float press, float release,
  float qual, float radius,
  float rvp_x, float rvp_y, float rvp_w, float rvp_h,
  const float params[32],
  const KgyGLuint tex_units[8]
) {
  if (loc->u_quad_rect >= 0) gl->fn.glUniform4f(loc->u_quad_rect, qx, qy, qw, qh);
  if (loc->u_vp_size >= 0) gl->fn.glUniform4f(loc->u_vp_size, vp_w, vp_h, bleed, 0.0f);
  if (loc->u_meta >= 0) gl->fn.glUniform4f(loc->u_meta, meta_w, meta_h, scale, time_s);
  if (loc->u_pointer >= 0) gl->fn.glUniform4f(loc->u_pointer, ptr_x, ptr_y, press, release);
  if (loc->u_extra >= 0) gl->fn.glUniform4f(loc->u_extra, qual, radius, bleed, 0.0f);
  if (loc->u_rect_vp >= 0) gl->fn.glUniform4f(loc->u_rect_vp, rvp_x, rvp_y, rvp_w, rvp_h);
  if (loc->u_params >= 0 && gl->fn.glUniform1fv) gl->fn.glUniform1fv(loc->u_params, 32, params);
  for (int t = 0; t < 4; t++) {
    gl->fn.glActiveTexture(KGY_GL_TEXTURE0 + (KgyGLenum)t);
    gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, tex_units[t] ? tex_units[t] : gl->fallback_tex);
    if (loc->u_tex[t] >= 0) gl->fn.glUniform1i(loc->u_tex[t], t);
  }
  gl->fn.glActiveTexture(KGY_GL_TEXTURE4);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, tex_units[4] ? tex_units[4] : gl->fallback_tex);
  if (loc->u_backdrop >= 0) gl->fn.glUniform1i(loc->u_backdrop, 4);
  gl->fn.glActiveTexture(KGY_GL_TEXTURE5);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, tex_units[5] ? tex_units[5] : gl->fallback_tex);
  if (loc->u_raw_backdrop >= 0) gl->fn.glUniform1i(loc->u_raw_backdrop, 5);
  gl->fn.glActiveTexture(KGY_GL_TEXTURE6);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, tex_units[6] ? tex_units[6] : gl->fallback_tex);
  if (loc->u_content >= 0) gl->fn.glUniform1i(loc->u_content, 6);
  gl->fn.glActiveTexture(KGY_GL_TEXTURE7);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, tex_units[7] ? tex_units[7] : gl->fallback_tex);
  if (loc->u_history >= 0) gl->fn.glUniform1i(loc->u_history, 7);
}

static void kgy_gl_draw_quads_damaged(
  KgyGlBackend *gl,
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
  int32_t effect_quality
) {
  int has_special = 0;
  if (quad_count > 0 && quad_bytes) {
    for (int32_t i = 0; i < quad_count; i++) {
      const uint8_t *qp = quad_bytes + (size_t)i * KGY_GPU_QUAD_STRIDE;
      float k = 0.0f, fl = 0.0f;
      memcpy(&k, qp + 72, 4);
      memcpy(&fl, qp + 76, 4);
      if (k >= 6.5f || (((int)(fl + 0.5f)) & 1) != 0) {
        has_special = 1;
        break;
      }
    }
  }

  gl->fn.glViewport(0, 0, phys_w, phys_h);
  gl->fn.glDisable(KGY_GL_DEPTH_TEST);
  gl->fn.glDisable(KGY_GL_CULL_FACE);
  gl->fn.glEnable(KGY_GL_BLEND);
  /* Unified premultiplied alpha blending (ONE, ONE_MINUS_SRC_ALPHA) per ADR-007. */
  gl->fn.glBlendFuncSeparate(KGY_GL_ONE, KGY_GL_ONE_MINUS_SRC_ALPHA, KGY_GL_ONE, KGY_GL_ONE_MINUS_SRC_ALPHA);
  gl->fn.glClearColor(bg_r, bg_g, bg_b, bg_a);

  int use_partial = (!has_special && !damage_full && damage_rects && damage_count > 0 && gl->fn.glScissor != NULL);

  if (quad_count > 0 && quad_bytes) {
    int32_t byte_len = quad_count * KGY_GPU_QUAD_STRIDE;
    gl->fn.glUseProgram(gl->program);
    if (gl->fn.glUniform4f) {
      gl->fn.glUniform4f(gl->u_viewport, (float)phys_w, (float)phys_h, (float)effect_quality, 0.0f);
    }
    gl->fn.glActiveTexture(KGY_GL_TEXTURE0);
    gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->atlas_tex);
    gl->fn.glUniform1i(gl->u_atlas, 0);
    gl->fn.glActiveTexture(KGY_GL_TEXTURE1);
    gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->rgba_tex);
    gl->fn.glUniform1i(gl->u_rgba_atlas, 1);

    gl->fn.glBindVertexArray(gl->vao);
    gl->fn.glBindBuffer(KGY_GL_ARRAY_BUFFER, gl->vbo);
    if (byte_len > gl->vbo_cap_bytes) {
      int32_t new_cap = gl->vbo_cap_bytes > 0 ? gl->vbo_cap_bytes : (KGY_GPU_QUAD_STRIDE * 256);
      while (new_cap < byte_len) new_cap *= 2;
      gl->fn.glBufferData(KGY_GL_ARRAY_BUFFER, new_cap, NULL, KGY_GL_STREAM_DRAW);
      gl->vbo_cap_bytes = new_cap;
    } else {
      gl->fn.glBufferData(KGY_GL_ARRAY_BUFFER, gl->vbo_cap_bytes, NULL, KGY_GL_STREAM_DRAW);
    }
    gl->fn.glBufferSubData(KGY_GL_ARRAY_BUFFER, 0, byte_len, quad_bytes);
    kgy_gl_set_instance_base(gl, 0);
  }

  if (!has_special) {
    if (use_partial) {
      gl->fn.glEnable(KGY_GL_SCISSOR_TEST);
      for (int32_t i = 0; i < damage_count; i++) {
        int32_t dx = damage_rects[i][0];
        int32_t dy = damage_rects[i][1];
        int32_t dw = damage_rects[i][2];
        int32_t dh = damage_rects[i][3];
        if (dw <= 0 || dh <= 0) continue;
        int32_t gl_y = phys_h - (dy + dh);
        if (gl_y < 0) gl_y = 0;
        gl->fn.glScissor(dx, gl_y, dw, dh);
        gl->fn.glClear(KGY_GL_COLOR_BUFFER_BIT);
        if (quad_count > 0 && quad_bytes) {
          gl->fn.glDrawArraysInstanced(KGY_GL_TRIANGLES, 0, 6, quad_count);
        }
      }
      gl->fn.glDisable(KGY_GL_SCISSOR_TEST);
    } else {
      gl->fn.glDisable(KGY_GL_SCISSOR_TEST);
      gl->fn.glClear(KGY_GL_COLOR_BUFFER_BIT);
      if (quad_count > 0 && quad_bytes) {
        gl->fn.glDrawArraysInstanced(KGY_GL_TRIANGLES, 0, 6, quad_count);
      }
    }
  } else {
    gl->fn.glDisable(KGY_GL_SCISSOR_TEST);
    gl->fn.glClear(KGY_GL_COLOR_BUFFER_BIT);
    KgyGLuint cur_fbo = 0;
    int32_t i = 0;
    while (i < quad_count) {
      const uint8_t *qp = quad_bytes + (size_t)i * KGY_GPU_QUAD_STRIDE;
      float k = 0.0f, fl = 0.0f, blur_px = 0.0f;
      memcpy(&blur_px, qp + 68, 4);
      memcpy(&k, qp + 72, 4);
      memcpy(&fl, qp + 76, 4);
      if (k >= 6.5f && k < 7.5f) {
        kgy_gl_capture_and_blur(gl, cur_fbo, phys_w, phys_h, blur_px, effect_quality);
        kgy_gl_restore_main_state(gl, cur_fbo, phys_w, phys_h, effect_quality);
        kgy_gl_set_instance_base(gl, i);
        gl->fn.glDrawArraysInstanced(KGY_GL_TRIANGLES, 0, 6, 1);
        i++;
      } else if (k >= 7.5f && k < 8.5f) {
        if (kgy_gl_ensure_offscreen(gl, phys_w, phys_h)) {
          cur_fbo = gl->fbo_content;
          gl->fn.glBindFramebuffer(KGY_GL_FRAMEBUFFER, cur_fbo);
          gl->fn.glViewport(0, 0, phys_w, phys_h);
          gl->fn.glDisable(KGY_GL_SCISSOR_TEST);
          gl->fn.glClearColor(0.0f, 0.0f, 0.0f, 0.0f);
          gl->fn.glClear(KGY_GL_COLOR_BUFFER_BIT);
          /* Re-bind main program, VAO/VBO, and TEXTURE0/TEXTURE1 after ensure_offscreen. */
          kgy_gl_restore_main_state(gl, cur_fbo, phys_w, phys_h, effect_quality);
        }
        i++;
      } else if (k >= 8.5f && k < 9.5f) {
        cur_fbo = 0;
        kgy_gl_restore_main_state(gl, cur_fbo, phys_w, phys_h, effect_quality);
        kgy_gl_set_instance_base(gl, i);
        gl->fn.glDrawArraysInstanced(KGY_GL_TRIANGLES, 0, 6, 1);
        i++;
      } else if (k >= 9.5f && k < 10.5f) {
        uint32_t sid = 0U;
        float filter_tag = 0.0f;
        memcpy(&sid, qp + 88, 4);
        memcpy(&filter_tag, qp + 68, 4);
        KgyGLuint stex = 0U;
        for (int32_t s = 0; s < KGY_MAX_STREAM_SURFACES; s++) {
          if (gl->streams[s].id == sid && gl->streams[s].tex) { stex = gl->streams[s].tex; break; }
        }
        if (stex) {
          gl->fn.glViewport(0, 0, phys_w, phys_h);
          gl->fn.glDisable(KGY_GL_SCISSOR_TEST);
          gl->fn.glEnable(KGY_GL_BLEND);
          gl->fn.glBlendFuncSeparate(KGY_GL_ONE, KGY_GL_ONE_MINUS_SRC_ALPHA, KGY_GL_ONE, KGY_GL_ONE_MINUS_SRC_ALPHA);
          gl->fn.glUseProgram(gl->program);
          gl->fn.glActiveTexture(KGY_GL_TEXTURE1);
          gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, stex);
          gl->fn.glUniform1i(gl->u_rgba_atlas, 1);
          KgyGLint flt = filter_tag > 0.5f ? KGY_GL_NEAREST : KGY_GL_LINEAR;
          gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MIN_FILTER, flt);
          gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MAG_FILTER, flt);
          gl->fn.glBindVertexArray(gl->vao);
          gl->fn.glBindBuffer(KGY_GL_ARRAY_BUFFER, gl->vbo);
          kgy_gl_set_instance_base(gl, i);
          gl->fn.glDrawArraysInstanced(KGY_GL_TRIANGLES, 0, 6, 1);
          gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->rgba_tex);
          gl->fn.glActiveTexture(KGY_GL_TEXTURE0);
        }
        i++;
      } else if (k >= 10.5f && k < 11.5f) {
        uint32_t h_lo = 0U, h_hi = 0U;
        memcpy(&h_lo, qp + 88, 4);
        memcpy(&h_hi, qp + 92, 4);
        uint64_t h = (uint64_t)h_lo | ((uint64_t)h_hi << 32);
        KgyGLuint etex = 0U;
        for (int32_t e = 0; e < KGY_MAX_EXT_TEXTURES; e++) {
          if (gl->ext_textures[e].in_use &&
              gl->ext_textures[e].handle == h &&
              gl->ext_textures[e].generation == gl->device_generation &&
              gl->ext_textures[e].native_ptr != 0ULL) {
            etex = (KgyGLuint)(gl->ext_textures[e].native_ptr & 0xFFFFFFFFULL);
            break;
          }
        }
        if (etex) {
          gl->fn.glViewport(0, 0, phys_w, phys_h);
          gl->fn.glDisable(KGY_GL_SCISSOR_TEST);
          gl->fn.glEnable(KGY_GL_BLEND);
          gl->fn.glBlendFuncSeparate(KGY_GL_ONE, KGY_GL_ONE_MINUS_SRC_ALPHA, KGY_GL_ONE, KGY_GL_ONE_MINUS_SRC_ALPHA);
          gl->fn.glUseProgram(gl->program);
          gl->fn.glActiveTexture(KGY_GL_TEXTURE1);
          gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, etex);
          gl->fn.glUniform1i(gl->u_rgba_atlas, 1);
          gl->fn.glBindVertexArray(gl->vao);
          gl->fn.glBindBuffer(KGY_GL_ARRAY_BUFFER, gl->vbo);
          kgy_gl_set_instance_base(gl, i);
          gl->fn.glDrawArraysInstanced(KGY_GL_TRIANGLES, 0, 6, 1);
          gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->rgba_tex);
          gl->fn.glActiveTexture(KGY_GL_TEXTURE0);
        }
        i++;
      } else if (k >= 11.5f) {
        /* Kind 12: Native OpenGL Custom Fragment Shader (DrawCustomEffect) */
        uint32_t draw_idx = 0U;
        memcpy(&draw_idx, qp + 88, 4);
        if ((int32_t)draw_idx >= 0 && (int32_t)draw_idx < gl->custom_draw_count) {
          const KgyCustomEffectDrawCmd *cmd = &gl->custom_draws[draw_idx];
          int32_t eslot = -1;
          for (int32_t e = 0; e < KGY_MAX_CUSTOM_EFFECTS; e++) {
            if (gl->custom_effects[e].effect_id == cmd->effect_id && gl->custom_effects[e].prog) {
              eslot = e;
              break;
            }
          }
          if (eslot >= 0) {
            if (cmd->needs_backdrop) {
              kgy_gl_capture_and_blur(
                gl, cur_fbo, phys_w, phys_h,
                cmd->blur_px > 0.5f ? cmd->blur_px : 18.0f,
                effect_quality
              );
            }
            KgyGLuint hist_tex = gl->fallback_tex;
            if (cmd->needs_history && gl->custom_effects[eslot].update_prog) {
              int32_t hidx = kgy_gl_ensure_history_slot(gl, cmd->node_id);
              if (hidx >= 0) {
                int32_t front = gl->history_slots[hidx].front_idx & 1;
                int32_t back = front ^ 1;
                KgyGLuint htex[8] = {
                  gl->fallback_tex, gl->fallback_tex, gl->fallback_tex, gl->fallback_tex,
                  gl->fallback_tex, gl->fallback_tex, gl->fallback_tex,
                  gl->history_slots[hidx].tex[front]
                };
                gl->fn.glBindFramebuffer(KGY_GL_FRAMEBUFFER, gl->history_slots[hidx].fbo[back]);
                gl->fn.glViewport(0, 0, 128, 4);
                gl->fn.glDisable(KGY_GL_SCISSOR_TEST);
                gl->fn.glDisable(KGY_GL_BLEND);
                gl->fn.glUseProgram(gl->custom_effects[eslot].update_prog);
                kgy_gl_bind_effect_uniforms(
                  gl, &gl->custom_effects[eslot].upd_loc,
                  0.0f, 0.0f, 128.0f, 4.0f,
                  128.0f, 4.0f, 0.0f,
                  128.0f, 4.0f, 1.0f, cmd->time_s,
                  cmd->pointer_x, cmd->pointer_y, cmd->press, cmd->release,
                  (float)effect_quality, 0.0f,
                  0.0f, 0.0f, 1.0f, 1.0f,
                  cmd->params, htex
                );
                gl->fn.glBindVertexArray(gl->empty_vao);
                gl->fn.glDrawArrays(KGY_GL_TRIANGLES, 0, 6);
                gl->history_slots[hidx].front_idx = back;
                hist_tex = gl->history_slots[hidx].tex[back];
              }
            }
            float b_pad = cmd->bleed > 0.0f ? (cmd->bleed + 1.0f) : 0.0f;
            int32_t sx0 = (int32_t)(cmd->clip_x - b_pad);
            int32_t sy0 = (int32_t)(cmd->clip_y - b_pad);
            int32_t sx1 = (int32_t)(cmd->clip_x + cmd->clip_w + b_pad + 0.999f);
            int32_t sy1 = (int32_t)(cmd->clip_y + cmd->clip_h + b_pad + 0.999f);
            if (sx0 < 0) sx0 = 0;
            if (sy0 < 0) sy0 = 0;
            if (sx1 > phys_w) sx1 = phys_w;
            if (sy1 > phys_h) sy1 = phys_h;
            if (sx1 > sx0 && sy1 > sy0) {
              float inv_vpw = phys_w > 0 ? (1.0f / (float)phys_w) : 1.0f;
              float inv_vph = phys_h > 0 ? (1.0f / (float)phys_h) : 1.0f;
              KgyGLuint etex[8] = {
                gl->fallback_tex, gl->fallback_tex, gl->fallback_tex, gl->fallback_tex,
                gl->kawase_a_tex ? gl->kawase_a_tex : gl->fallback_tex,
                gl->raw_tex ? gl->raw_tex : gl->fallback_tex,
                gl->content_tex ? gl->content_tex : gl->fallback_tex,
                hist_tex ? hist_tex : gl->fallback_tex
              };
              for (int t = 0; t < 4; t++) {
                uint32_t tid = cmd->tex_ids[t];
                if (tid != 0U) {
                  for (int32_t ti = 0; ti < KGY_MAX_CUSTOM_TEXTURES; ti++) {
                    if (gl->custom_textures[ti].tex_id == tid && gl->custom_textures[ti].tex) {
                      etex[t] = gl->custom_textures[ti].tex;
                      break;
                    }
                  }
                }
              }
              if (gl->fn.glBindFramebuffer) {
                gl->fn.glBindFramebuffer(KGY_GL_FRAMEBUFFER, cur_fbo);
              }
              gl->fn.glViewport(0, 0, phys_w, phys_h);
              int32_t gl_sy = phys_h - sy1;
              if (gl_sy < 0) gl_sy = 0;
              gl->fn.glEnable(KGY_GL_SCISSOR_TEST);
              gl->fn.glScissor(sx0, gl_sy, sx1 - sx0, sy1 - sy0);
              gl->fn.glEnable(KGY_GL_BLEND);
              gl->fn.glBlendFuncSeparate(KGY_GL_SRC_ALPHA, KGY_GL_ONE_MINUS_SRC_ALPHA, KGY_GL_ONE, KGY_GL_ONE_MINUS_SRC_ALPHA);
              gl->fn.glUseProgram(gl->custom_effects[eslot].prog);
              kgy_gl_bind_effect_uniforms(
                gl, &gl->custom_effects[eslot].loc,
                cmd->x, cmd->y, cmd->width, cmd->height,
                (float)phys_w, (float)phys_h, cmd->bleed,
                cmd->width > 1.0f ? cmd->width : 1.0f,
                cmd->height > 1.0f ? cmd->height : 1.0f,
                cmd->scale > 0.0f ? cmd->scale : 1.0f,
                cmd->time_s,
                cmd->pointer_x, cmd->pointer_y, cmd->press, cmd->release,
                (float)effect_quality, cmd->radius,
                cmd->x * inv_vpw, cmd->y * inv_vph, cmd->width * inv_vpw, cmd->height * inv_vph,
                cmd->params, etex
              );
              gl->fn.glBindVertexArray(gl->empty_vao);
              gl->fn.glDrawArrays(KGY_GL_TRIANGLES, 0, 6);
            }
            kgy_gl_restore_main_state(gl, cur_fbo, phys_w, phys_h, effect_quality);
          }
        }
        i++;
      } else {
        int add = (((int)(fl + 0.5f)) & 1) != 0;
        int32_t run_start = i;
        i++;
        while (i < quad_count) {
          const uint8_t *np = quad_bytes + (size_t)i * KGY_GPU_QUAD_STRIDE;
          float nk = 0.0f, nfl = 0.0f;
          memcpy(&nk, np + 72, 4);
          memcpy(&nfl, np + 76, 4);
          if (nk >= 6.5f || ((((int)(nfl + 0.5f)) & 1) != 0) != add) break;
          i++;
        }
        gl->fn.glEnable(KGY_GL_BLEND);
        if (add) gl->fn.glBlendFuncSeparate(KGY_GL_ONE, KGY_GL_ONE, KGY_GL_ONE, KGY_GL_ONE);
        else gl->fn.glBlendFuncSeparate(KGY_GL_ONE, KGY_GL_ONE_MINUS_SRC_ALPHA, KGY_GL_ONE, KGY_GL_ONE_MINUS_SRC_ALPHA);
        gl->fn.glUseProgram(gl->program);
        gl->fn.glBindVertexArray(gl->vao);
        gl->fn.glBindBuffer(KGY_GL_ARRAY_BUFFER, gl->vbo);
        kgy_gl_set_instance_base(gl, run_start);
        gl->fn.glDrawArraysInstanced(KGY_GL_TRIANGLES, 0, 6, i - run_start);
      }
    }
    if (gl->fn.glBindFramebuffer) gl->fn.glBindFramebuffer(KGY_GL_FRAMEBUFFER, 0);
    kgy_gl_set_instance_base(gl, 0);
  }

  if (quad_count > 0 && quad_bytes) {
    gl->fn.glBindVertexArray(0);
    gl->fn.glBindBuffer(KGY_GL_ARRAY_BUFFER, 0);
    gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, 0);
  }
}

static void kgy_gl_draw_quads(
  KgyGlBackend *gl,
  int32_t phys_w,
  int32_t phys_h,
  float bg_r,
  float bg_g,
  float bg_b,
  float bg_a,
  const uint8_t *quad_bytes,
  int32_t quad_count,
  int32_t effect_quality
) {
  kgy_gl_draw_quads_damaged(gl, phys_w, phys_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, NULL, 0, 1, effect_quality);
}

static int32_t kgy_gl_readback_rgba(
  KgyGlBackend *gl,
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
) {
  if (!gl || !out_rgba || w <= 0 || h <= 0) return 0;
  size_t total = (size_t)w * (size_t)h * 4;
  uint8_t *raw = (uint8_t *)malloc(total);
  uint8_t *flipped = (uint8_t *)malloc(total);
  if (!raw || !flipped) {
    free(raw);
    free(flipped);
    return 0;
  }
  kgy_gl_draw_quads(gl, w, h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, effect_quality);
  gl->fn.glFinish();
  gl->fn.glPixelStorei(KGY_GL_PACK_ALIGNMENT, 1);
  gl->fn.glReadPixels(0, 0, w, h, KGY_GL_RGBA, KGY_GL_UNSIGNED_BYTE, raw);
  size_t row_bytes = (size_t)w * 4;
  for (int32_t y = 0; y < h; y++) {
    const uint8_t *src = raw + (size_t)(h - 1 - y) * row_bytes;
    uint8_t *dst = flipped + (size_t)y * row_bytes;
    memcpy(dst, src, row_bytes);
    for (int32_t x = 0; x < w; x++) {
      dst[x * 4 + 3] = 255;
    }
  }
  free(raw);
  *out_rgba = flipped;
  return 1;
}

#endif /* _WIN32 || __linux__ */

/* ========================================================================= */
/* Windows Backends: Direct3D 11 (Primary) + WGL OpenGL 3.3 Core (Secondary) */
/* ========================================================================= */

#if defined(_WIN32)

/* ---- Windows OpenGL 3.3 Core (WGL) Secondary GPU Backend ---- */

typedef HGLRC (WINAPI *KgyWglCreateContextFn)(HDC);
typedef BOOL (WINAPI *KgyWglMakeCurrentFn)(HDC, HGLRC);
typedef BOOL (WINAPI *KgyWglDeleteContextFn)(HGLRC);
typedef PROC (WINAPI *KgyWglGetProcAddressFn)(LPCSTR);
typedef HGLRC (WINAPI *KgyWglCreateContextAttribsARBFn)(HDC, HGLRC, const int *);

static void *kgy_wgl_load_sym(HMODULE mod, KgyWglGetProcAddressFn wgl_get, const char *name) {
  void *p = wgl_get ? (void *)wgl_get(name) : NULL;
  if (!p || p == (void *)0x1 || p == (void *)0x2 || p == (void *)0x3 || p == (void *)-1) {
    p = (void *)GetProcAddress(mod, name);
  }
  return p;
}

static void kgy_win32_gl_destroy(KgyGlBackend *gl, HWND hwnd) {
  if (!gl) return;
  if (gl->hdc && gl->hglrc && gl->wglMakeCurrent) {
    gl->wglMakeCurrent(gl->hdc, gl->hglrc);
    kgy_gl_destroy_pipeline(gl);
    gl->wglMakeCurrent(NULL, NULL);
  }
  if (gl->hglrc && gl->wglDeleteContext) {
    gl->wglDeleteContext(gl->hglrc);
    gl->hglrc = NULL;
  }
  if (gl->hdc && hwnd) {
    ReleaseDC(hwnd, gl->hdc);
    gl->hdc = NULL;
  }
  if (gl->gl_mod) {
    FreeLibrary(gl->gl_mod);
    gl->gl_mod = NULL;
  }
  free(gl);
}

static int kgy_win32_gl_try_init(KgyNativeWindow *win, char *err_out, size_t err_cap) {
  if (!win || !win->hwnd) {
    kgy_copy_str(err_out, err_cap, "no Win32 HWND");
    return 0;
  }
  HMODULE gl_mod = LoadLibraryW(L"opengl32.dll");
  if (!gl_mod) {
    kgy_copy_str(err_out, err_cap, "opengl32.dll unavailable");
    return 0;
  }
  KgyWglCreateContextFn wgl_create = (KgyWglCreateContextFn)(void *)GetProcAddress(gl_mod, "wglCreateContext");
  KgyWglMakeCurrentFn wgl_make = (KgyWglMakeCurrentFn)(void *)GetProcAddress(gl_mod, "wglMakeCurrent");
  KgyWglDeleteContextFn wgl_del = (KgyWglDeleteContextFn)(void *)GetProcAddress(gl_mod, "wglDeleteContext");
  KgyWglGetProcAddressFn wgl_get = (KgyWglGetProcAddressFn)(void *)GetProcAddress(gl_mod, "wglGetProcAddress");
  if (!wgl_create || !wgl_make || !wgl_del || !wgl_get) {
    FreeLibrary(gl_mod);
    kgy_copy_str(err_out, err_cap, "WGL entrypoints missing");
    return 0;
  }

  HDC hdc = GetDC(win->hwnd);
  if (!hdc) {
    FreeLibrary(gl_mod);
    kgy_copy_str(err_out, err_cap, "GetDC failed");
    return 0;
  }

  PIXELFORMATDESCRIPTOR pfd;
  memset(&pfd, 0, sizeof(pfd));
  pfd.nSize = sizeof(pfd);
  pfd.nVersion = 1;
  pfd.dwFlags = PFD_DRAW_TO_WINDOW | PFD_SUPPORT_OPENGL | PFD_DOUBLEBUFFER;
  pfd.iPixelType = PFD_TYPE_RGBA;
  pfd.cColorBits = 32;
  pfd.cAlphaBits = 8;
  pfd.iLayerType = PFD_MAIN_PLANE;

  int pf = GetPixelFormat(hdc);
  if (pf == 0) {
    pf = ChoosePixelFormat(hdc, &pfd);
    if (pf == 0 || !SetPixelFormat(hdc, pf, &pfd)) {
      ReleaseDC(win->hwnd, hdc);
      FreeLibrary(gl_mod);
      kgy_copy_str(err_out, err_cap, "WGL SetPixelFormat failed");
      return 0;
    }
  }

  HGLRC temp_ctx = wgl_create(hdc);
  if (!temp_ctx || !wgl_make(hdc, temp_ctx)) {
    if (temp_ctx) wgl_del(temp_ctx);
    ReleaseDC(win->hwnd, hdc);
    FreeLibrary(gl_mod);
    kgy_copy_str(err_out, err_cap, "WGL context creation failed");
    return 0;
  }

  HGLRC final_ctx = temp_ctx;
  KgyWglCreateContextAttribsARBFn create_arb =
    (KgyWglCreateContextAttribsARBFn)(void *)wgl_get("wglCreateContextAttribsARB");
  if (create_arb) {
    static const int attribs[] = {
      0x2091, 3, /* WGL_CONTEXT_MAJOR_VERSION_ARB */
      0x2092, 3, /* WGL_CONTEXT_MINOR_VERSION_ARB */
      0x9126, 1, /* WGL_CONTEXT_PROFILE_MASK_ARB = CORE */
      0
    };
    HGLRC core_ctx = create_arb(hdc, NULL, attribs);
    if (core_ctx) {
      wgl_make(hdc, core_ctx);
      wgl_del(temp_ctx);
      final_ctx = core_ctx;
    }
  }

  KgyGlBackend *gl = (KgyGlBackend *)calloc(1, sizeof(KgyGlBackend));
  if (!gl) {
    wgl_make(NULL, NULL);
    wgl_del(final_ctx);
    ReleaseDC(win->hwnd, hdc);
    FreeLibrary(gl_mod);
    kgy_copy_str(err_out, err_cap, "out of memory");
    return 0;
  }
  gl->gl_mod = gl_mod;
  gl->hdc = hdc;
  gl->hglrc = final_ctx;
  gl->wglMakeCurrent = wgl_make;
  gl->wglDeleteContext = wgl_del;
  gl->wglSwapIntervalEXT = (BOOL (WINAPI *)(int))(void *)wgl_get("wglSwapIntervalEXT");
  gl->is_gles = 0;

  #define KGY_LOAD_WGL(name) \
    do { \
      *(void **)(&gl->fn.name) = kgy_wgl_load_sym(gl_mod, wgl_get, #name); \
      if (!gl->fn.name) { \
        kgy_win32_gl_destroy(gl, win->hwnd); \
        kgy_copy_str(err_out, err_cap, "OpenGL 3.3 symbol missing: " #name); \
        return 0; \
      } \
    } while (0)

  KGY_LOAD_WGL(glGetString);
  KGY_LOAD_WGL(glGetError);
  KGY_LOAD_WGL(glViewport);
  KGY_LOAD_WGL(glScissor);
  KGY_LOAD_WGL(glClearColor);
  KGY_LOAD_WGL(glClear);
  KGY_LOAD_WGL(glEnable);
  KGY_LOAD_WGL(glDisable);
  KGY_LOAD_WGL(glBlendFuncSeparate);
  KGY_LOAD_WGL(glPixelStorei);
  KGY_LOAD_WGL(glGenTextures);
  KGY_LOAD_WGL(glDeleteTextures);
  KGY_LOAD_WGL(glActiveTexture);
  KGY_LOAD_WGL(glBindTexture);
  KGY_LOAD_WGL(glTexParameteri);
  KGY_LOAD_WGL(glTexImage2D);
  KGY_LOAD_WGL(glTexSubImage2D);
  KGY_LOAD_WGL(glCreateShader);
  KGY_LOAD_WGL(glShaderSource);
  KGY_LOAD_WGL(glCompileShader);
  KGY_LOAD_WGL(glGetShaderiv);
  *(void **)(&gl->fn.glGetShaderInfoLog) = kgy_wgl_load_sym(gl_mod, wgl_get, "glGetShaderInfoLog");
  KGY_LOAD_WGL(glDeleteShader);
  KGY_LOAD_WGL(glCreateProgram);
  KGY_LOAD_WGL(glAttachShader);
  KGY_LOAD_WGL(glLinkProgram);
  KGY_LOAD_WGL(glGetProgramiv);
  *(void **)(&gl->fn.glGetProgramInfoLog) = kgy_wgl_load_sym(gl_mod, wgl_get, "glGetProgramInfoLog");
  KGY_LOAD_WGL(glDeleteProgram);
  KGY_LOAD_WGL(glUseProgram);
  KGY_LOAD_WGL(glGetUniformLocation);
  KGY_LOAD_WGL(glUniform2f);
  KGY_LOAD_WGL(glUniform4f);
  KGY_LOAD_WGL(glUniform1i);
  KGY_LOAD_WGL(glUniform1fv);
  KGY_LOAD_WGL(glGenVertexArrays);
  KGY_LOAD_WGL(glDeleteVertexArrays);
  KGY_LOAD_WGL(glBindVertexArray);
  KGY_LOAD_WGL(glGenBuffers);
  KGY_LOAD_WGL(glDeleteBuffers);
  KGY_LOAD_WGL(glBindBuffer);
  KGY_LOAD_WGL(glBufferData);
  KGY_LOAD_WGL(glBufferSubData);
  KGY_LOAD_WGL(glEnableVertexAttribArray);
  KGY_LOAD_WGL(glVertexAttribPointer);
  KGY_LOAD_WGL(glVertexAttribDivisor);
  KGY_LOAD_WGL(glDrawArrays);
  KGY_LOAD_WGL(glDrawArraysInstanced);
  KGY_LOAD_WGL(glCopyTexSubImage2D);
  *(void **)(&gl->fn.glGenFramebuffers) = kgy_wgl_load_sym(gl_mod, wgl_get, "glGenFramebuffers");
  *(void **)(&gl->fn.glDeleteFramebuffers) = kgy_wgl_load_sym(gl_mod, wgl_get, "glDeleteFramebuffers");
  *(void **)(&gl->fn.glBindFramebuffer) = kgy_wgl_load_sym(gl_mod, wgl_get, "glBindFramebuffer");
  *(void **)(&gl->fn.glFramebufferTexture2D) = kgy_wgl_load_sym(gl_mod, wgl_get, "glFramebufferTexture2D");
  KGY_LOAD_WGL(glFinish);
  KGY_LOAD_WGL(glReadPixels);
  #undef KGY_LOAD_WGL

  const char *renderer = (const char *)gl->fn.glGetString(KGY_GL_RENDERER);
  if (!kgy_allow_software_gpu() && kgy_is_software_gl_renderer(renderer)) {
    kgy_win32_gl_destroy(gl, win->hwnd);
    kgy_copy_str(err_out, err_cap, "WGL OpenGL resolved to software renderer");
    return 0;
  }

  if (!kgy_gl_init_pipeline(gl)) {
    kgy_win32_gl_destroy(gl, win->hwnd);
    kgy_copy_str(err_out, err_cap, "OpenGL 3.3 shader pipeline init failed");
    return 0;
  }
  if (gl->wglSwapIntervalEXT) {
    gl->wglSwapIntervalEXT(win->gpu.vsync ? 1 : 0);
  }

  win->gpu.impl = gl;
  win->gpu.backend = KGY_RENDER_BACKEND_WIN32_OPENGL3;
  win->gpu.swap_w = win->width;
  win->gpu.swap_h = win->height;
  win->gpu.atlas_w = 1;
  win->gpu.atlas_h = 1;
  kgy_copy_str(win->gpu.adapter_name, sizeof(win->gpu.adapter_name), renderer ? renderer : "OpenGL 3.3 GPU");
  win->gpu.fallback_reason[0] = '\0';
  return 1;
}

#endif /* _WIN32 */

/* ========================================================================= */
/* Linux Backends: GLX OpenGL 3.3 Core (Primary) + EGL GLES 3.0 (Secondary)  */
/* ========================================================================= */

#if defined(__linux__)

typedef struct {
  void *visual;
  unsigned long visualid;
  int screen;
  int depth;
  int c_class;
  unsigned long red_mask;
  unsigned long green_mask;
  unsigned long blue_mask;
  int colormap_size;
  int bits_per_rgb;
} KgyXVisualInfo;

typedef struct {
  int tried;
  int ok;
  void *lib_glx;
  void *lib_gl;
  void *lib_x11;
  int (*XFree)(void *);
  void **(*glXChooseFBConfig)(void *, int, const int *, int *);
  KgyXVisualInfo *(*glXGetVisualFromFBConfig)(void *, void *);
  void *(*glXCreateNewContext)(void *, void *, int, void *, int);
  void (*glXDestroyContext)(void *, void *);
  int (*glXMakeCurrent)(void *, unsigned long, void *);
  void (*glXSwapBuffers)(void *, unsigned long);
  void *(*glXGetProcAddressARB)(const unsigned char *);
  void *(*glXCreateContextAttribsARB)(void *, void *, void *, int, const int *);
  void (*glXSwapIntervalEXT)(void *, unsigned long, int);
  int (*glXSwapIntervalMESA)(unsigned int);
} KgyGlxApi;

static KgyGlxApi g_kgy_glx;

static int kgy_load_glx(void) {
  if (g_kgy_glx.tried) return g_kgy_glx.ok;
  g_kgy_glx.tried = 1;
  void *lib_x11 = dlopen("libX11.so.6", RTLD_LAZY | RTLD_LOCAL);
  if (!lib_x11) lib_x11 = dlopen("libX11.so", RTLD_LAZY | RTLD_LOCAL);
  if (!lib_x11) return 0;
  g_kgy_glx.lib_x11 = lib_x11;
  *(void **)(&g_kgy_glx.XFree) = dlsym(lib_x11, "XFree");
  if (!g_kgy_glx.XFree) return 0;

  void *lib_glx = dlopen("libGLX.so.0", RTLD_LAZY | RTLD_LOCAL);
  void *lib_gl = dlopen("libGL.so.1", RTLD_LAZY | RTLD_LOCAL);
  if (!lib_gl) lib_gl = dlopen("libGL.so", RTLD_LAZY | RTLD_LOCAL);
  if (!lib_glx) lib_glx = lib_gl;
  if (!lib_glx || !lib_gl) return 0;
  g_kgy_glx.lib_glx = lib_glx;
  g_kgy_glx.lib_gl = lib_gl;

  #define KGY_GLX_SYM(name) \
    do { \
      *(void **)(&g_kgy_glx.name) = dlsym(lib_glx, #name); \
      if (!g_kgy_glx.name) *(void **)(&g_kgy_glx.name) = dlsym(lib_gl, #name); \
      if (!g_kgy_glx.name) return 0; \
    } while (0)

  KGY_GLX_SYM(glXChooseFBConfig);
  KGY_GLX_SYM(glXGetVisualFromFBConfig);
  KGY_GLX_SYM(glXCreateNewContext);
  KGY_GLX_SYM(glXDestroyContext);
  KGY_GLX_SYM(glXMakeCurrent);
  KGY_GLX_SYM(glXSwapBuffers);
  #undef KGY_GLX_SYM

  *(void **)(&g_kgy_glx.glXGetProcAddressARB) = dlsym(lib_glx, "glXGetProcAddressARB");
  if (!g_kgy_glx.glXGetProcAddressARB) {
    *(void **)(&g_kgy_glx.glXGetProcAddressARB) = dlsym(lib_gl, "glXGetProcAddressARB");
  }
  if (!g_kgy_glx.glXGetProcAddressARB) {
    *(void **)(&g_kgy_glx.glXGetProcAddressARB) = dlsym(lib_glx, "glXGetProcAddress");
  }
  if (!g_kgy_glx.glXGetProcAddressARB) return 0;

  *(void **)(&g_kgy_glx.glXCreateContextAttribsARB) =
    g_kgy_glx.glXGetProcAddressARB((const unsigned char *)"glXCreateContextAttribsARB");
  *(void **)(&g_kgy_glx.glXSwapIntervalEXT) =
    g_kgy_glx.glXGetProcAddressARB((const unsigned char *)"glXSwapIntervalEXT");
  *(void **)(&g_kgy_glx.glXSwapIntervalMESA) =
    g_kgy_glx.glXGetProcAddressARB((const unsigned char *)"glXSwapIntervalMESA");
  g_kgy_glx.ok = 1;
  return 1;
}

int kgy_linux_glx_choose_visual(
  void *x_display,
  int screen,
  int32_t resolved_pref,
  void **out_visual,
  int *out_depth,
  void **out_fbconfig,
  void **out_visinfo
) {
  if (resolved_pref == KGY_RENDER_PREF_CPU) return 0;
  if (!x_display || !kgy_load_glx()) return 0;
  static const int fb_attribs[] = {
    0x8012, 1,      /* GLX_X_RENDERABLE = True */
    0x8010, 1,      /* GLX_DRAWABLE_TYPE = GLX_WINDOW_BIT */
    0x8011, 1,      /* GLX_RENDER_TYPE = GLX_RGBA_BIT */
    0x22,   0x8002, /* GLX_X_VISUAL_TYPE = GLX_TRUE_COLOR */
    8,      8,      /* GLX_RED_SIZE */
    9,      8,      /* GLX_GREEN_SIZE */
    10,     8,      /* GLX_BLUE_SIZE */
    5,      1,      /* GLX_DOUBLEBUFFER = True */
    0
  };
  int count = 0;
  void **configs = g_kgy_glx.glXChooseFBConfig(x_display, screen, fb_attribs, &count);
  if (!configs || count <= 0) {
    if (configs) g_kgy_glx.XFree(configs);
    return 0;
  }
  void *chosen_cfg = NULL;
  KgyXVisualInfo *chosen_vi = NULL;
  for (int i = 0; i < count; i++) {
    KgyXVisualInfo *vi = g_kgy_glx.glXGetVisualFromFBConfig(x_display, configs[i]);
    if (vi) {
      if (vi->depth == 24 || vi->depth == 32) {
        if (chosen_vi) g_kgy_glx.XFree(chosen_vi);
        chosen_cfg = configs[i];
        chosen_vi = vi;
        if (vi->depth == 24) break; /* Prefer standard 24-bit opaque TrueColor visual */
      } else {
        g_kgy_glx.XFree(vi);
      }
    }
  }
  g_kgy_glx.XFree(configs);
  if (!chosen_cfg || !chosen_vi) return 0;
  if (out_visual) *out_visual = chosen_vi->visual;
  if (out_depth) *out_depth = chosen_vi->depth;
  if (out_fbconfig) *out_fbconfig = chosen_cfg;
  if (out_visinfo) *out_visinfo = chosen_vi;
  return 1;
}

void kgy_linux_glx_free_visinfo(void *visinfo) {
  if (visinfo && g_kgy_glx.XFree) {
    g_kgy_glx.XFree(visinfo);
  }
}

/* ---- Linux EGL + OpenGL ES 3.0 Secondary GPU Backend ---- */

typedef struct {
  int tried;
  int ok;
  void *lib_egl;
  void *lib_gles;
  void *(*eglGetDisplay)(void *);
  unsigned int (*eglInitialize)(void *, int *, int *);
  unsigned int (*eglTerminate)(void *);
  unsigned int (*eglBindAPI)(unsigned int);
  unsigned int (*eglChooseConfig)(void *, const int *, void **, int, int *);
  void *(*eglCreateWindowSurface)(void *, void *, unsigned long, const int *);
  unsigned int (*eglDestroySurface)(void *, void *);
  void *(*eglCreateContext)(void *, void *, void *, const int *);
  unsigned int (*eglDestroyContext)(void *, void *);
  unsigned int (*eglMakeCurrent)(void *, void *, void *, void *);
  unsigned int (*eglSwapBuffers)(void *, void *);
  unsigned int (*eglSwapInterval)(void *, int);
  void *(*eglGetProcAddress)(const char *);
} KgyEglApi;

static KgyEglApi g_kgy_egl;

static int kgy_load_egl(void) {
  if (g_kgy_egl.tried) return g_kgy_egl.ok;
  g_kgy_egl.tried = 1;
  void *lib_egl = dlopen("libEGL.so.1", RTLD_LAZY | RTLD_LOCAL);
  if (!lib_egl) lib_egl = dlopen("libEGL.so", RTLD_LAZY | RTLD_LOCAL);
  void *lib_gles = dlopen("libGLESv2.so.2", RTLD_LAZY | RTLD_LOCAL);
  if (!lib_gles) lib_gles = dlopen("libGLESv2.so", RTLD_LAZY | RTLD_LOCAL);
  if (!lib_egl || !lib_gles) return 0;
  g_kgy_egl.lib_egl = lib_egl;
  g_kgy_egl.lib_gles = lib_gles;

  #define KGY_EGL_SYM(name) \
    do { \
      *(void **)(&g_kgy_egl.name) = dlsym(lib_egl, #name); \
      if (!g_kgy_egl.name) return 0; \
    } while (0)

  KGY_EGL_SYM(eglGetDisplay);
  KGY_EGL_SYM(eglInitialize);
  KGY_EGL_SYM(eglTerminate);
  KGY_EGL_SYM(eglBindAPI);
  KGY_EGL_SYM(eglChooseConfig);
  KGY_EGL_SYM(eglCreateWindowSurface);
  KGY_EGL_SYM(eglDestroySurface);
  KGY_EGL_SYM(eglCreateContext);
  KGY_EGL_SYM(eglDestroyContext);
  KGY_EGL_SYM(eglMakeCurrent);
  KGY_EGL_SYM(eglSwapBuffers);
  KGY_EGL_SYM(eglGetProcAddress);
  #undef KGY_EGL_SYM
  *(void **)(&g_kgy_egl.eglSwapInterval) = dlsym(lib_egl, "eglSwapInterval");
  g_kgy_egl.ok = 1;
  return 1;
}

static void *kgy_linux_gl_sym(int is_egl, const char *name) {
  void *p = NULL;
  if (is_egl) {
    if (g_kgy_egl.lib_gles) p = dlsym(g_kgy_egl.lib_gles, name);
    if (!p && g_kgy_egl.eglGetProcAddress) p = g_kgy_egl.eglGetProcAddress(name);
  } else {
    if (g_kgy_glx.glXGetProcAddressARB) {
      p = g_kgy_glx.glXGetProcAddressARB((const unsigned char *)name);
    }
    if (!p && g_kgy_glx.lib_gl) p = dlsym(g_kgy_glx.lib_gl, name);
  }
  return p;
}

static int kgy_linux_load_gl_fns(KgyGlBackend *gl, int is_egl, char *err_out, size_t err_cap) {
  #define KGY_LOAD_LGL(name) \
    do { \
      *(void **)(&gl->fn.name) = kgy_linux_gl_sym(is_egl, #name); \
      if (!gl->fn.name) { \
        kgy_copy_str(err_out, err_cap, "GL symbol missing: " #name); \
        return 0; \
      } \
    } while (0)

  KGY_LOAD_LGL(glGetString);
  KGY_LOAD_LGL(glGetError);
  KGY_LOAD_LGL(glViewport);
  KGY_LOAD_LGL(glScissor);
  KGY_LOAD_LGL(glClearColor);
  KGY_LOAD_LGL(glClear);
  KGY_LOAD_LGL(glEnable);
  KGY_LOAD_LGL(glDisable);
  KGY_LOAD_LGL(glBlendFuncSeparate);
  KGY_LOAD_LGL(glPixelStorei);
  KGY_LOAD_LGL(glGenTextures);
  KGY_LOAD_LGL(glDeleteTextures);
  KGY_LOAD_LGL(glActiveTexture);
  KGY_LOAD_LGL(glBindTexture);
  KGY_LOAD_LGL(glTexParameteri);
  KGY_LOAD_LGL(glTexImage2D);
  KGY_LOAD_LGL(glTexSubImage2D);
  KGY_LOAD_LGL(glCreateShader);
  KGY_LOAD_LGL(glShaderSource);
  KGY_LOAD_LGL(glCompileShader);
  KGY_LOAD_LGL(glGetShaderiv);
  *(void **)(&gl->fn.glGetShaderInfoLog) = kgy_linux_gl_sym(is_egl, "glGetShaderInfoLog");
  KGY_LOAD_LGL(glDeleteShader);
  KGY_LOAD_LGL(glCreateProgram);
  KGY_LOAD_LGL(glAttachShader);
  KGY_LOAD_LGL(glLinkProgram);
  KGY_LOAD_LGL(glGetProgramiv);
  *(void **)(&gl->fn.glGetProgramInfoLog) = kgy_linux_gl_sym(is_egl, "glGetProgramInfoLog");
  KGY_LOAD_LGL(glDeleteProgram);
  KGY_LOAD_LGL(glUseProgram);
  KGY_LOAD_LGL(glGetUniformLocation);
  KGY_LOAD_LGL(glUniform2f);
  KGY_LOAD_LGL(glUniform4f);
  KGY_LOAD_LGL(glUniform1i);
  KGY_LOAD_LGL(glUniform1fv);
  KGY_LOAD_LGL(glGenVertexArrays);
  KGY_LOAD_LGL(glDeleteVertexArrays);
  KGY_LOAD_LGL(glBindVertexArray);
  KGY_LOAD_LGL(glGenBuffers);
  KGY_LOAD_LGL(glDeleteBuffers);
  KGY_LOAD_LGL(glBindBuffer);
  KGY_LOAD_LGL(glBufferData);
  KGY_LOAD_LGL(glBufferSubData);
  KGY_LOAD_LGL(glEnableVertexAttribArray);
  KGY_LOAD_LGL(glVertexAttribPointer);
  KGY_LOAD_LGL(glVertexAttribDivisor);
  KGY_LOAD_LGL(glDrawArrays);
  KGY_LOAD_LGL(glDrawArraysInstanced);
  KGY_LOAD_LGL(glCopyTexSubImage2D);
  *(void **)(&gl->fn.glGenFramebuffers) = kgy_linux_gl_sym(is_egl, "glGenFramebuffers");
  *(void **)(&gl->fn.glDeleteFramebuffers) = kgy_linux_gl_sym(is_egl, "glDeleteFramebuffers");
  *(void **)(&gl->fn.glBindFramebuffer) = kgy_linux_gl_sym(is_egl, "glBindFramebuffer");
  *(void **)(&gl->fn.glFramebufferTexture2D) = kgy_linux_gl_sym(is_egl, "glFramebufferTexture2D");
  KGY_LOAD_LGL(glFinish);
  KGY_LOAD_LGL(glReadPixels);
  #undef KGY_LOAD_LGL
  return 1;
}

static void kgy_linux_gl_destroy(KgyGlBackend *gl, KgyNativeWindow *win) {
  if (!gl) return;
  if (gl->is_egl) {
    if (gl->egl_display && gl->egl_ctx && gl->egl_surface) {
      g_kgy_egl.eglMakeCurrent(gl->egl_display, gl->egl_surface, gl->egl_surface, gl->egl_ctx);
      kgy_gl_destroy_pipeline(gl);
      g_kgy_egl.eglMakeCurrent(gl->egl_display, NULL, NULL, NULL);
    }
    if (gl->egl_display && gl->egl_ctx) {
      g_kgy_egl.eglDestroyContext(gl->egl_display, gl->egl_ctx);
    }
    if (gl->egl_display && gl->egl_surface) {
      g_kgy_egl.eglDestroySurface(gl->egl_display, gl->egl_surface);
    }
    if (gl->egl_display) {
      g_kgy_egl.eglTerminate(gl->egl_display);
    }
  } else {
    if (win && win->x_display && gl->glx_ctx && g_kgy_glx.ok) {
      if (win->x_window) {
        g_kgy_glx.glXMakeCurrent(win->x_display, win->x_window, gl->glx_ctx);
        kgy_gl_destroy_pipeline(gl);
      }
      g_kgy_glx.glXMakeCurrent(win->x_display, 0UL, NULL);
      g_kgy_glx.glXDestroyContext(win->x_display, gl->glx_ctx);
    }
  }
  free(gl);
}

static int kgy_linux_glx_try_init(KgyNativeWindow *win, char *err_out, size_t err_cap) {
  if (!win || !win->x_display || !win->x_window || !win->x_glx_fbconfig) {
    kgy_copy_str(err_out, err_cap, "GLX FBConfig or X11 window unavailable");
    return 0;
  }
  if (!kgy_load_glx()) {
    kgy_copy_str(err_out, err_cap, "libGLX.so.0 / libGL.so.1 unavailable");
    return 0;
  }
  void *ctx = NULL;
  if (g_kgy_glx.glXCreateContextAttribsARB) {
    static const int ctx_attribs[] = {
      0x2091, 3, /* GLX_CONTEXT_MAJOR_VERSION_ARB */
      0x2092, 3, /* GLX_CONTEXT_MINOR_VERSION_ARB */
      0x9126, 1, /* GLX_CONTEXT_PROFILE_MASK_ARB = CORE */
      0
    };
    ctx = g_kgy_glx.glXCreateContextAttribsARB(win->x_display, win->x_glx_fbconfig, NULL, 1, ctx_attribs);
  }
  if (!ctx) {
    ctx = g_kgy_glx.glXCreateNewContext(win->x_display, win->x_glx_fbconfig, 0x8014, NULL, 1);
  }
  if (!ctx) {
    kgy_copy_str(err_out, err_cap, "glXCreateContext failed");
    return 0;
  }
  if (!g_kgy_glx.glXMakeCurrent(win->x_display, win->x_window, ctx)) {
    g_kgy_glx.glXDestroyContext(win->x_display, ctx);
    kgy_copy_str(err_out, err_cap, "glXMakeCurrent failed");
    return 0;
  }

  KgyGlBackend *gl = (KgyGlBackend *)calloc(1, sizeof(KgyGlBackend));
  if (!gl) {
    g_kgy_glx.glXMakeCurrent(win->x_display, 0UL, NULL);
    g_kgy_glx.glXDestroyContext(win->x_display, ctx);
    kgy_copy_str(err_out, err_cap, "out of memory");
    return 0;
  }
  gl->is_egl = 0;
  gl->is_gles = 0;
  gl->glx_ctx = ctx;
  if (!kgy_linux_load_gl_fns(gl, 0, err_out, err_cap)) {
    kgy_linux_gl_destroy(gl, win);
    return 0;
  }

  const char *renderer = (const char *)gl->fn.glGetString(KGY_GL_RENDERER);
  if (!kgy_allow_software_gpu() && kgy_is_software_gl_renderer(renderer)) {
    kgy_linux_gl_destroy(gl, win);
    kgy_copy_str(err_out, err_cap, "GLX OpenGL resolved to software renderer (llvmpipe/softpipe)");
    return 0;
  }

  if (!kgy_gl_init_pipeline(gl)) {
    kgy_linux_gl_destroy(gl, win);
    kgy_copy_str(err_out, err_cap, "GLX OpenGL 3.3 shader compilation failed");
    return 0;
  }
  if (g_kgy_glx.glXSwapIntervalEXT) {
    g_kgy_glx.glXSwapIntervalEXT(win->x_display, win->x_window, win->gpu.vsync ? 1 : 0);
  } else if (g_kgy_glx.glXSwapIntervalMESA) {
    g_kgy_glx.glXSwapIntervalMESA(win->gpu.vsync ? 1U : 0U);
  }

  win->gpu.impl = gl;
  win->gpu.backend = KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3;
  win->gpu.swap_w = win->width;
  win->gpu.swap_h = win->height;
  win->gpu.atlas_w = 1;
  win->gpu.atlas_h = 1;
  kgy_copy_str(win->gpu.adapter_name, sizeof(win->gpu.adapter_name), renderer ? renderer : "OpenGL 3.3 GPU");
  win->gpu.fallback_reason[0] = '\0';
  return 1;
}

static int kgy_linux_egl_try_init(KgyNativeWindow *win, char *err_out, size_t err_cap) {
  if (!win || !win->x_display || !win->x_window) {
    kgy_copy_str(err_out, err_cap, "X11 display/window unavailable");
    return 0;
  }
  if (!kgy_load_egl()) {
    kgy_copy_str(err_out, err_cap, "libEGL.so.1 / libGLESv2.so.2 unavailable");
    return 0;
  }
  void *dpy = g_kgy_egl.eglGetDisplay(win->x_display);
  if (!dpy) {
    kgy_copy_str(err_out, err_cap, "eglGetDisplay failed");
    return 0;
  }
  int major = 0, minor = 0;
  if (!g_kgy_egl.eglInitialize(dpy, &major, &minor)) {
    kgy_copy_str(err_out, err_cap, "eglInitialize failed");
    return 0;
  }
  if (!g_kgy_egl.eglBindAPI(0x30A0)) { /* EGL_OPENGL_ES_API */
    g_kgy_egl.eglTerminate(dpy);
    kgy_copy_str(err_out, err_cap, "eglBindAPI(GLES) failed");
    return 0;
  }
  static const int cfg_attribs[] = {
    0x3033, 0x0004, /* EGL_SURFACE_TYPE = EGL_WINDOW_BIT */
    0x3040, 0x0040, /* EGL_RENDERABLE_TYPE = EGL_OPENGL_ES3_BIT */
    0x3024, 8,      /* EGL_RED_SIZE */
    0x3023, 8,      /* EGL_GREEN_SIZE */
    0x3022, 8,      /* EGL_BLUE_SIZE */
    0x3038          /* EGL_NONE */
  };
  void *cfg = NULL;
  int num_cfg = 0;
  if (!g_kgy_egl.eglChooseConfig(dpy, cfg_attribs, &cfg, 1, &num_cfg) || num_cfg <= 0 || !cfg) {
    g_kgy_egl.eglTerminate(dpy);
    kgy_copy_str(err_out, err_cap, "eglChooseConfig(GLES3) failed");
    return 0;
  }
  void *surf = g_kgy_egl.eglCreateWindowSurface(dpy, cfg, win->x_window, NULL);
  if (!surf) {
    g_kgy_egl.eglTerminate(dpy);
    kgy_copy_str(err_out, err_cap, "eglCreateWindowSurface failed");
    return 0;
  }
  static const int ctx_attribs[] = {
    0x3098, 3, /* EGL_CONTEXT_CLIENT_VERSION = 3 */
    0x3038     /* EGL_NONE */
  };
  void *ctx = g_kgy_egl.eglCreateContext(dpy, cfg, NULL, ctx_attribs);
  if (!ctx) {
    g_kgy_egl.eglDestroySurface(dpy, surf);
    g_kgy_egl.eglTerminate(dpy);
    kgy_copy_str(err_out, err_cap, "eglCreateContext(GLES3) failed");
    return 0;
  }
  if (!g_kgy_egl.eglMakeCurrent(dpy, surf, surf, ctx)) {
    g_kgy_egl.eglDestroyContext(dpy, ctx);
    g_kgy_egl.eglDestroySurface(dpy, surf);
    g_kgy_egl.eglTerminate(dpy);
    kgy_copy_str(err_out, err_cap, "eglMakeCurrent failed");
    return 0;
  }

  KgyGlBackend *gl = (KgyGlBackend *)calloc(1, sizeof(KgyGlBackend));
  if (!gl) {
    g_kgy_egl.eglMakeCurrent(dpy, NULL, NULL, NULL);
    g_kgy_egl.eglDestroyContext(dpy, ctx);
    g_kgy_egl.eglDestroySurface(dpy, surf);
    g_kgy_egl.eglTerminate(dpy);
    kgy_copy_str(err_out, err_cap, "out of memory");
    return 0;
  }
  gl->is_egl = 1;
  gl->is_gles = 1;
  gl->egl_display = dpy;
  gl->egl_surface = surf;
  gl->egl_ctx = ctx;

  if (!kgy_linux_load_gl_fns(gl, 1, err_out, err_cap)) {
    kgy_linux_gl_destroy(gl, win);
    return 0;
  }

  const char *renderer = (const char *)gl->fn.glGetString(KGY_GL_RENDERER);
  if (!kgy_allow_software_gpu() && kgy_is_software_gl_renderer(renderer)) {
    kgy_linux_gl_destroy(gl, win);
    kgy_copy_str(err_out, err_cap, "EGL GLES3 resolved to software renderer");
    return 0;
  }

  if (!kgy_gl_init_pipeline(gl)) {
    kgy_linux_gl_destroy(gl, win);
    kgy_copy_str(err_out, err_cap, "EGL GLES3 shader compilation failed");
    return 0;
  }
  if (g_kgy_egl.eglSwapInterval) {
    g_kgy_egl.eglSwapInterval(gl->egl_display, win->gpu.vsync ? 1 : 0);
  }

  win->gpu.impl = gl;
  win->gpu.backend = KGY_RENDER_BACKEND_LINUX_EGL_GLES3;
  win->gpu.swap_w = win->width;
  win->gpu.swap_h = win->height;
  win->gpu.atlas_w = 1;
  win->gpu.atlas_h = 1;
  kgy_copy_str(win->gpu.adapter_name, sizeof(win->gpu.adapter_name), renderer ? renderer : "OpenGL ES 3.0 GPU");
  win->gpu.fallback_reason[0] = '\0';
  return 1;
}

#endif /* __linux__ */

/* ========================================================================= */
/* Public Unified GPU Lifecycle & Automatic Fallback Dispatch                */
/* ========================================================================= */

static void kgy_set_cpu_fallback_state(KgyNativeWindow *win, const char *reason) {
  win->gpu.backend = KGY_RENDER_BACKEND_CPU;
  win->gpu.impl = NULL;
  kgy_copy_str(win->gpu.adapter_name, sizeof(win->gpu.adapter_name), "CPU Software Rasterizer");
  kgy_copy_str(win->gpu.fallback_reason, sizeof(win->gpu.fallback_reason), reason ? reason : "CPU fallback");
}

void kgy_gpu_init(KgyNativeWindow *win, int32_t requested_pref) {
  if (!win) return;
  memset(&win->gpu, 0, sizeof(win->gpu));
  win->gpu.device_generation = 1ULL;
  win->gpu.next_ext_handle = 1ULL;
  win->gpu.vsync = 1;
  const char *vsync_env = getenv("KAGUYA_VSYNC");
  if (vsync_env && (vsync_env[0] == '0' || vsync_env[0] == 'f' || vsync_env[0] == 'F' ||
                    kgy_str_contains_ci(vsync_env, "off"))) {
    win->gpu.vsync = 0;
  }
  char pref_reason[192] = "";
  int32_t pref = kgy_resolve_render_pref(requested_pref, pref_reason, sizeof(pref_reason));
  win->gpu.pref = pref;

  if (win->headless) {
    kgy_set_cpu_fallback_state(win, "headless mode uses deterministic CPU software rasterizer");
    return;
  }
  if (pref == KGY_RENDER_PREF_CPU) {
    kgy_set_cpu_fallback_state(win, pref_reason[0] ? pref_reason : "CpuSoftware preference selected");
    return;
  }

#if defined(_WIN32)
  char err1[128] = "";
  char err2[128] = "";
  if (pref == KGY_RENDER_PREF_AUTO || pref == KGY_RENDER_PREF_GPU || pref == KGY_RENDER_PREF_D3D11) {
    if (kgy_d3d11_try_init(win, err1, sizeof(err1))) {
      return;
    }
    if (pref == KGY_RENDER_PREF_D3D11) {
      char combined[192];
      snprintf(combined, sizeof(combined), "D3D11 unavailable (%s); fell back to CPU", err1);
      kgy_set_cpu_fallback_state(win, combined);
      return;
    }
  }
  if (pref == KGY_RENDER_PREF_AUTO || pref == KGY_RENDER_PREF_GPU || pref == KGY_RENDER_PREF_OPENGL) {
    if (kgy_win32_gl_try_init(win, err2, sizeof(err2))) {
      return;
    }
  }
  char combined[192];
  if (err1[0] && err2[0]) {
    snprintf(combined, sizeof(combined), "D3D11 (%s) & OpenGL (%s) unavailable; fell back to CPU", err1, err2);
  } else if (err2[0]) {
    snprintf(combined, sizeof(combined), "OpenGL unavailable (%s); fell back to CPU", err2);
  } else {
    snprintf(combined, sizeof(combined), "no hardware GPU API available; fell back to CPU");
  }
  kgy_set_cpu_fallback_state(win, combined);
#elif defined(__linux__)
  if (!win->x_display || !win->x_window) {
    kgy_set_cpu_fallback_state(win, "no X11 display surface; fell back to CPU");
    return;
  }
  char err1[128] = "";
  char err2[128] = "";
  const char *env = getenv("KAGUYA_RENDERER");
  int prefer_egl_first = (env && kgy_str_contains_ci(env, "egl"));
  if (!prefer_egl_first) {
    if (kgy_linux_glx_try_init(win, err1, sizeof(err1))) {
      return;
    }
    if (kgy_linux_egl_try_init(win, err2, sizeof(err2))) {
      return;
    }
  } else {
    if (kgy_linux_egl_try_init(win, err2, sizeof(err2))) {
      return;
    }
    if (kgy_linux_glx_try_init(win, err1, sizeof(err1))) {
      return;
    }
  }
  char combined[320];
  snprintf(combined, sizeof(combined), "GLX (%s) & EGL (%s) unavailable; fell back to CPU", err1, err2);
  kgy_set_cpu_fallback_state(win, combined);
#elif defined(__APPLE__)
  char err1[128] = "";
  if (pref == KGY_RENDER_PREF_AUTO || pref == KGY_RENDER_PREF_GPU || pref == KGY_RENDER_PREF_METAL) {
    if (kgy_macos_metal_try_init(win, err1, sizeof(err1))) {
      return;
    }
  }
  char combined[192];
  snprintf(
    combined,
    sizeof(combined),
    "Metal unavailable (%s); fell back to CPU",
    err1[0] ? err1 : "unsupported preference"
  );
  kgy_set_cpu_fallback_state(win, combined);
#else
  kgy_set_cpu_fallback_state(win, "GPU backend not implemented on this OS; using CPU");
#endif
}

void kgy_gpu_set_vsync(KgyNativeWindow *win, int32_t enabled) {
  if (!win) return;
  win->gpu.vsync = enabled ? 1 : 0;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3 && win->gpu.impl) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (gl->wglMakeCurrent && gl->wglSwapIntervalEXT && gl->wglMakeCurrent(gl->hdc, gl->hglrc)) {
      gl->wglSwapIntervalEXT(win->gpu.vsync);
    }
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3 && win->gpu.impl && win->x_display && win->x_window) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (g_kgy_glx.glXMakeCurrent && g_kgy_glx.glXMakeCurrent(win->x_display, win->x_window, gl->glx_ctx)) {
      if (g_kgy_glx.glXSwapIntervalEXT) {
        g_kgy_glx.glXSwapIntervalEXT(win->x_display, win->x_window, win->gpu.vsync);
      } else if (g_kgy_glx.glXSwapIntervalMESA) {
        g_kgy_glx.glXSwapIntervalMESA((unsigned int)win->gpu.vsync);
      }
    }
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3 && win->gpu.impl) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (g_kgy_egl.eglMakeCurrent && g_kgy_egl.eglSwapInterval &&
        g_kgy_egl.eglMakeCurrent(gl->egl_display, gl->egl_surface, gl->egl_surface, gl->egl_ctx)) {
      g_kgy_egl.eglSwapInterval(gl->egl_display, win->gpu.vsync);
    }
  }
#endif
}

void kgy_gpu_shutdown(KgyNativeWindow *win) {
  if (!win) return;
  if (win->gpu.last_quads) {
    free(win->gpu.last_quads);
    win->gpu.last_quads = NULL;
    win->gpu.last_quads_cap = 0;
    win->gpu.last_quads_count = 0;
  }
  if (!win->gpu.impl) {
    win->gpu.backend = KGY_RENDER_BACKEND_CPU;
    return;
  }
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    kgy_d3d11_destroy((KgyD3D11Backend *)win->gpu.impl);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    kgy_win32_gl_destroy((KgyGlBackend *)win->gpu.impl, win->hwnd);
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3 ||
      win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    kgy_linux_gl_destroy((KgyGlBackend *)win->gpu.impl, win);
  }
#elif defined(__APPLE__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_MACOS_METAL) {
    kgy_macos_metal_destroy(win);
  }
#endif
  win->gpu.impl = NULL;
  win->gpu.backend = KGY_RENDER_BACKEND_CPU;
}

void kgy_gpu_fallback_to_cpu(KgyNativeWindow *win, const char *reason) {
  if (!win) return;
  kgy_gpu_shutdown(win);
  kgy_set_cpu_fallback_state(win, reason);
}

void kgy_gpu_resize(KgyNativeWindow *win, int32_t phys_w, int32_t phys_h) {
  if (!win || !win->gpu.impl || phys_w <= 0 || phys_h <= 0) return;
  win->gpu.swap_w = phys_w;
  win->gpu.swap_h = phys_h;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    if (!kgy_d3d11_resize((KgyD3D11Backend *)win->gpu.impl, phys_w, phys_h)) {
      kgy_gpu_fallback_to_cpu(win, "D3D11 swapchain resize failed; fell back to CPU");
    }
  }
#elif defined(__APPLE__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_MACOS_METAL) {
    kgy_macos_metal_resize(win, phys_w, phys_h);
  }
#endif
}

int32_t kgy_gpu_atlas_reset(KgyNativeWindow *win, int32_t atlas_w, int32_t atlas_h) {
  if (!win || !win->gpu.impl || win->gpu.backend == KGY_RENDER_BACKEND_CPU) return 0;
  int32_t ok = 0;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    ok = kgy_d3d11_atlas_reset((KgyD3D11Backend *)win->gpu.impl, atlas_w, atlas_h);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    gl->wglMakeCurrent(gl->hdc, gl->hglrc);
    ok = kgy_gl_atlas_reset(gl, atlas_w, atlas_h);
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    g_kgy_glx.glXMakeCurrent(win->x_display, win->x_window, gl->glx_ctx);
    ok = kgy_gl_atlas_reset(gl, atlas_w, atlas_h);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    g_kgy_egl.eglMakeCurrent(gl->egl_display, gl->egl_surface, gl->egl_surface, gl->egl_ctx);
    ok = kgy_gl_atlas_reset(gl, atlas_w, atlas_h);
  }
#elif defined(__APPLE__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_MACOS_METAL) {
    ok = kgy_macos_metal_atlas_reset(win, atlas_w, atlas_h);
  }
#endif
  if (ok) {
    win->gpu.atlas_w = atlas_w;
    win->gpu.atlas_h = atlas_h;
  } else {
    kgy_gpu_fallback_to_cpu(win, "GPU glyph atlas allocation failed; fell back to CPU");
  }
  return ok;
}

int32_t kgy_gpu_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *alpha,
  int32_t alpha_len
) {
  if (!win || !win->gpu.impl || win->gpu.backend == KGY_RENDER_BACKEND_CPU) return 0;
  if (!alpha || w <= 0 || h <= 0 || alpha_len < w * h) return 0;
  int32_t ok = 0;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    ok = kgy_d3d11_atlas_upload((KgyD3D11Backend *)win->gpu.impl, x, y, w, h, alpha);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    gl->wglMakeCurrent(gl->hdc, gl->hglrc);
    ok = kgy_gl_atlas_upload(gl, x, y, w, h, alpha);
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    g_kgy_glx.glXMakeCurrent(win->x_display, win->x_window, gl->glx_ctx);
    ok = kgy_gl_atlas_upload(gl, x, y, w, h, alpha);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    g_kgy_egl.eglMakeCurrent(gl->egl_display, gl->egl_surface, gl->egl_surface, gl->egl_ctx);
    ok = kgy_gl_atlas_upload(gl, x, y, w, h, alpha);
  }
#elif defined(__APPLE__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_MACOS_METAL) {
    ok = kgy_macos_metal_atlas_upload(win, x, y, w, h, alpha);
  }
#endif
  if (!ok) {
    kgy_gpu_fallback_to_cpu(win, "GPU glyph atlas upload failed; fell back to CPU");
  }
  return ok;
}

int32_t kgy_gpu_rgba_atlas_reset(KgyNativeWindow *win, int32_t atlas_w, int32_t atlas_h) {
  if (!win || !win->gpu.impl || win->gpu.backend == KGY_RENDER_BACKEND_CPU) return 0;
  int32_t ok = 0;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    ok = kgy_d3d11_rgba_atlas_reset((KgyD3D11Backend *)win->gpu.impl, atlas_w, atlas_h);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    gl->wglMakeCurrent(gl->hdc, gl->hglrc);
    ok = kgy_gl_rgba_atlas_reset(gl, atlas_w, atlas_h);
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    g_kgy_glx.glXMakeCurrent(win->x_display, win->x_window, gl->glx_ctx);
    ok = kgy_gl_rgba_atlas_reset(gl, atlas_w, atlas_h);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    g_kgy_egl.eglMakeCurrent(gl->egl_display, gl->egl_surface, gl->egl_surface, gl->egl_ctx);
    ok = kgy_gl_rgba_atlas_reset(gl, atlas_w, atlas_h);
  }
#elif defined(__APPLE__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_MACOS_METAL) {
    ok = kgy_macos_metal_rgba_atlas_reset(win, atlas_w, atlas_h);
  }
#endif
  if (ok) {
    win->gpu.rgba_atlas_w = atlas_w;
    win->gpu.rgba_atlas_h = atlas_h;
  } else {
    kgy_gpu_fallback_to_cpu(win, "GPU RGBA atlas allocation failed; fell back to CPU");
  }
  return ok;
}

int32_t kgy_gpu_rgba_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *rgba,
  int32_t rgba_len
) {
  if (!win || !win->gpu.impl || win->gpu.backend == KGY_RENDER_BACKEND_CPU) return 0;
  if (!rgba || w <= 0 || h <= 0 || rgba_len < w * h * 4) return 0;
  int32_t ok = 0;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    ok = kgy_d3d11_rgba_atlas_upload((KgyD3D11Backend *)win->gpu.impl, x, y, w, h, rgba);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    gl->wglMakeCurrent(gl->hdc, gl->hglrc);
    ok = kgy_gl_rgba_atlas_upload(gl, x, y, w, h, rgba);
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    g_kgy_glx.glXMakeCurrent(win->x_display, win->x_window, gl->glx_ctx);
    ok = kgy_gl_rgba_atlas_upload(gl, x, y, w, h, rgba);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    g_kgy_egl.eglMakeCurrent(gl->egl_display, gl->egl_surface, gl->egl_surface, gl->egl_ctx);
    ok = kgy_gl_rgba_atlas_upload(gl, x, y, w, h, rgba);
  }
#elif defined(__APPLE__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_MACOS_METAL) {
    ok = kgy_macos_metal_rgba_atlas_upload(win, x, y, w, h, rgba);
  }
#endif
  if (!ok) {
    kgy_gpu_fallback_to_cpu(win, "GPU RGBA atlas upload failed; fell back to CPU");
  }
  return ok;
}

#if defined(_WIN32) || defined(__linux__)
static int32_t kgy_gl_streaming_upload(
  KgyGlBackend *gl,
  uint32_t surface_id,
  int32_t w,
  int32_t h,
  const uint8_t *rgba
) {
  if (!gl || surface_id == 0U || w <= 0 || h <= 0 || !rgba) return 0;
  int32_t slot = -1;
  for (int32_t i = 0; i < KGY_MAX_STREAM_SURFACES; i++) {
    if (gl->streams[i].id == surface_id) { slot = i; break; }
  }
  if (slot < 0) {
    for (int32_t i = 0; i < KGY_MAX_STREAM_SURFACES; i++) {
      if (gl->streams[i].id == 0U) { slot = i; break; }
    }
  }
  if (slot < 0) return 0;
  if (!gl->streams[slot].tex) {
    gl->fn.glGenTextures(1, &gl->streams[slot].tex);
  }
  if (!gl->streams[slot].tex) return 0;
  gl->fn.glActiveTexture(KGY_GL_TEXTURE1);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->streams[slot].tex);
  gl->fn.glPixelStorei(KGY_GL_UNPACK_ALIGNMENT, 4);
  if (gl->streams[slot].w != w || gl->streams[slot].h != h || gl->streams[slot].id != surface_id) {
    gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MIN_FILTER, KGY_GL_LINEAR);
    gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_MAG_FILTER, KGY_GL_LINEAR);
    gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_S, KGY_GL_CLAMP_TO_EDGE);
    gl->fn.glTexParameteri(KGY_GL_TEXTURE_2D, KGY_GL_TEXTURE_WRAP_T, KGY_GL_CLAMP_TO_EDGE);
    gl->fn.glTexImage2D(KGY_GL_TEXTURE_2D, 0, KGY_GL_RGBA8, w, h, 0, KGY_GL_RGBA, KGY_GL_UNSIGNED_BYTE, rgba);
    gl->streams[slot].id = surface_id;
    gl->streams[slot].w = w;
    gl->streams[slot].h = h;
  } else {
    gl->fn.glTexSubImage2D(KGY_GL_TEXTURE_2D, 0, 0, 0, w, h, KGY_GL_RGBA, KGY_GL_UNSIGNED_BYTE, rgba);
  }
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->rgba_tex);
  gl->fn.glActiveTexture(KGY_GL_TEXTURE0);
  return 1;
}
#endif

static void kgy_gpu_sync_ext_entries(KgyNativeWindow *win) {
  if (!win || !win->gpu.impl) return;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    kgy_d3d11_sync_ext_table((KgyD3D11Backend *)win->gpu.impl, win->gpu.device_generation, win->gpu.ext_textures, KGY_MAX_EXT_TEXTURES);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    gl->device_generation = win->gpu.device_generation;
    memcpy(gl->ext_textures, win->gpu.ext_textures, sizeof(gl->ext_textures));
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3 ||
      win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    gl->device_generation = win->gpu.device_generation;
    memcpy(gl->ext_textures, win->gpu.ext_textures, sizeof(gl->ext_textures));
  }
#endif
}

int32_t kgy_gpu_streaming_upload(
  KgyNativeWindow *win,
  uint32_t surface_id,
  int32_t w,
  int32_t h,
  const uint8_t *rgba,
  int32_t rgba_len
) {
  if (!win || !win->gpu.impl || win->gpu.backend == KGY_RENDER_BACKEND_CPU) return 0;
  if (!rgba || w <= 0 || h <= 0 || rgba_len < w * h * 4) return 0;
  int32_t ok = 0;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    ok = kgy_d3d11_streaming_upload((KgyD3D11Backend *)win->gpu.impl, surface_id, w, h, rgba);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    gl->wglMakeCurrent(gl->hdc, gl->hglrc);
    ok = kgy_gl_streaming_upload(gl, surface_id, w, h, rgba);
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    g_kgy_glx.glXMakeCurrent(win->x_display, win->x_window, gl->glx_ctx);
    ok = kgy_gl_streaming_upload(gl, surface_id, w, h, rgba);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    g_kgy_egl.eglMakeCurrent(gl->egl_display, gl->egl_surface, gl->egl_surface, gl->egl_ctx);
    ok = kgy_gl_streaming_upload(gl, surface_id, w, h, rgba);
  }
#endif
  return ok;
}

int32_t kgy_gpu_register_effect(
  KgyNativeWindow *win,
  uint32_t effect_id,
  const char *hlsl_ps,
  int32_t hlsl_ps_len,
  const char *hlsl_upd_ps,
  int32_t hlsl_upd_len
) {
  if (!win || !win->gpu.impl) return 0;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    return kgy_d3d11_register_effect(
      (KgyD3D11Backend *)win->gpu.impl,
      effect_id,
      hlsl_ps,
      hlsl_ps_len,
      hlsl_upd_ps,
      hlsl_upd_len
    );
  }
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (gl->wglMakeCurrent(gl->hdc, gl->hglrc)) {
      return kgy_gl_register_effect(gl, effect_id, hlsl_ps, hlsl_ps_len, hlsl_upd_ps, hlsl_upd_len);
    }
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (g_kgy_glx.glXMakeCurrent(win->x_display, win->x_window, gl->glx_ctx)) {
      return kgy_gl_register_effect(gl, effect_id, hlsl_ps, hlsl_ps_len, hlsl_upd_ps, hlsl_upd_len);
    }
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (g_kgy_egl.eglMakeCurrent(gl->egl_display, gl->egl_surface, gl->egl_surface, gl->egl_ctx)) {
      return kgy_gl_register_effect(gl, effect_id, hlsl_ps, hlsl_ps_len, hlsl_upd_ps, hlsl_upd_len);
    }
  }
#else
  (void)effect_id; (void)hlsl_ps; (void)hlsl_ps_len;
  (void)hlsl_upd_ps; (void)hlsl_upd_len;
#endif
  return 0;
}

int32_t kgy_gpu_upload_effect_texture(
  KgyNativeWindow *win,
  uint32_t tex_id,
  int32_t w,
  int32_t h,
  const uint8_t *rgba,
  int32_t rgba_len,
  int32_t repeat
) {
  if (!win || !win->gpu.impl || !rgba || w <= 0 || h <= 0 || rgba_len < w * h * 4) return 0;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    return kgy_d3d11_upload_effect_texture(
      (KgyD3D11Backend *)win->gpu.impl,
      tex_id,
      w,
      h,
      rgba,
      repeat
    );
  }
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (gl->wglMakeCurrent(gl->hdc, gl->hglrc)) {
      return kgy_gl_upload_effect_texture(gl, tex_id, w, h, rgba, repeat);
    }
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (g_kgy_glx.glXMakeCurrent(win->x_display, win->x_window, gl->glx_ctx)) {
      return kgy_gl_upload_effect_texture(gl, tex_id, w, h, rgba, repeat);
    }
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (g_kgy_egl.eglMakeCurrent(gl->egl_display, gl->egl_surface, gl->egl_surface, gl->egl_ctx)) {
      return kgy_gl_upload_effect_texture(gl, tex_id, w, h, rgba, repeat);
    }
  }
#else
  (void)tex_id; (void)w; (void)h; (void)rgba; (void)rgba_len; (void)repeat;
#endif
  return 0;
}

void kgy_gpu_clear_custom_draws(KgyNativeWindow *win) {
  if (!win || !win->gpu.impl) return;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    kgy_d3d11_begin_custom_draws((KgyD3D11Backend *)win->gpu.impl);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    ((KgyGlBackend *)win->gpu.impl)->custom_draw_count = 0;
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3 ||
      win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    ((KgyGlBackend *)win->gpu.impl)->custom_draw_count = 0;
  }
#endif
}

int32_t kgy_gpu_push_custom_draw(KgyNativeWindow *win, const KgyCustomEffectDrawCmd *cmd) {
  if (!win || !win->gpu.impl || !cmd) return 0;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    return kgy_d3d11_push_custom_draw((KgyD3D11Backend *)win->gpu.impl, cmd);
  }
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (gl->custom_draw_count >= KGY_MAX_CUSTOM_DRAWS) return 0;
    gl->custom_draws[gl->custom_draw_count++] = *cmd;
    return 1;
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3 ||
      win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (gl->custom_draw_count >= KGY_MAX_CUSTOM_DRAWS) return 0;
    gl->custom_draws[gl->custom_draw_count++] = *cmd;
    return 1;
  }
#endif
  return 0;
}

uint64_t kgy_gpu_shared_device_handle(KgyNativeWindow *win) {
  if (!win || !win->gpu.impl) return 0ULL;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    return kgy_d3d11_device_ptr((KgyD3D11Backend *)win->gpu.impl);
  }
#endif
  return (uint64_t)(uintptr_t)win->gpu.impl;
}

uint64_t kgy_gpu_register_external_texture(
  KgyNativeWindow *win,
  uint64_t native_srv_or_tex,
  int32_t w,
  int32_t h
) {
  if (!win || w <= 0 || h <= 0) return 0ULL;
  if (win->gpu.device_generation == 0ULL) win->gpu.device_generation = 1ULL;
  if (win->gpu.next_ext_handle == 0ULL) win->gpu.next_ext_handle = 1ULL;
  int32_t slot = -1;
  for (int32_t i = 0; i < KGY_MAX_EXT_TEXTURES; i++) {
    if (!win->gpu.ext_textures[i].in_use) { slot = i; break; }
  }
  if (slot < 0) return 0ULL;
  uint64_t handle = win->gpu.next_ext_handle++;
  win->gpu.ext_textures[slot].handle = handle;
  win->gpu.ext_textures[slot].generation = win->gpu.device_generation;
  win->gpu.ext_textures[slot].native_ptr = native_srv_or_tex;
  win->gpu.ext_textures[slot].width = w;
  win->gpu.ext_textures[slot].height = h;
  win->gpu.ext_textures[slot].in_use = 1;
  kgy_gpu_sync_ext_entries(win);
  return handle;
}

void kgy_gpu_unregister_external_texture(KgyNativeWindow *win, uint64_t handle) {
  if (!win || handle == 0ULL) return;
  for (int32_t i = 0; i < KGY_MAX_EXT_TEXTURES; i++) {
    if (win->gpu.ext_textures[i].in_use && win->gpu.ext_textures[i].handle == handle) {
      win->gpu.ext_textures[i].in_use = 0;
      win->gpu.ext_textures[i].native_ptr = 0ULL;
    }
  }
  kgy_gpu_sync_ext_entries(win);
}

uint64_t kgy_gpu_simulate_device_reset(KgyNativeWindow *win) {
  if (!win) return 1ULL;
  if (win->gpu.device_generation == 0ULL) win->gpu.device_generation = 1ULL;
  win->gpu.device_generation++;
  kgy_gpu_sync_ext_entries(win);
  return win->gpu.device_generation;
}

static int32_t kgy_gpu_render_impl(
  KgyNativeWindow *win,
  int32_t phys_w,
  int32_t phys_h,
  float bg_r,
  float bg_g,
  float bg_b,
  float bg_a,
  const uint8_t *quad_bytes,
  int32_t quad_count,
  int count_frame
) {
  if (!win || !win->gpu.impl || win->gpu.backend == KGY_RENDER_BACKEND_CPU) return 0;
  /* Guard minimized/collapsed 0x0 windows cleanly without triggering CPU fallback (ADR-007). */
  if (!win->headless && (win->width <= 0 || win->height <= 0)) return 1;
  int32_t target_w = (!win->headless && win->width > 0) ? win->width : phys_w;
  int32_t target_h = (!win->headless && win->height > 0) ? win->height : phys_h;
  if (target_w <= 0 || target_h <= 0) return 1;
  double t0 = kgy_monotonic_ms();
  int32_t ok = 0;
  int32_t use_full = (count_frame == 0) ? 1 : (win->gpu.damage_count <= 0 ? 1 : win->gpu.damage_full);
  const int32_t (*drects)[4] = use_full ? NULL : (const int32_t (*)[4])win->gpu.damage_rects;
  int32_t dcount = use_full ? 0 : win->gpu.damage_count;
#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    ok = kgy_d3d11_render((KgyD3D11Backend *)win->gpu.impl, target_w, target_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, drects, dcount, use_full, win->gpu.vsync, win->effect_quality);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (gl->wglMakeCurrent(gl->hdc, gl->hglrc)) {
      kgy_gl_draw_quads_damaged(gl, target_w, target_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, drects, dcount, use_full, win->effect_quality);
      ok = SwapBuffers(gl->hdc) ? 1 : 0;
    }
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (g_kgy_glx.glXMakeCurrent(win->x_display, win->x_window, gl->glx_ctx)) {
      kgy_gl_draw_quads_damaged(gl, target_w, target_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, drects, dcount, use_full, win->effect_quality);
      g_kgy_glx.glXSwapBuffers(win->x_display, win->x_window);
      ok = 1;
    }
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (g_kgy_egl.eglMakeCurrent(gl->egl_display, gl->egl_surface, gl->egl_surface, gl->egl_ctx)) {
      kgy_gl_draw_quads_damaged(gl, target_w, target_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, drects, dcount, use_full, win->effect_quality);
      ok = g_kgy_egl.eglSwapBuffers(gl->egl_display, gl->egl_surface) ? 1 : 0;
    }
  }
#elif defined(__APPLE__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_MACOS_METAL) {
    ok = kgy_macos_metal_render(
      win, target_w, target_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, drects, dcount, use_full
    );
  }
#endif
  double dt = kgy_monotonic_ms() - t0;
  if (ok) {
    if (count_frame) {
      win->gpu.last_frame_ms = (float)dt;
      win->gpu.last_quad_count = quad_count;
      win->present_count++;
    }
  } else {
    kgy_gpu_fallback_to_cpu(win, "runtime GPU present failed; fell back to CPU");
  }
  return ok;
}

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
) {
  if (!win || !win->gpu.impl || win->gpu.backend == KGY_RENDER_BACKEND_CPU) return 0;
  /* Cache last batch so WM_PAINT / X11 Expose can repaint immediately without flicker. */
  int32_t byte_len = quad_count > 0 ? quad_count * KGY_GPU_QUAD_STRIDE : 0;
  if (byte_len > 0 && quad_bytes) {
    if (byte_len > win->gpu.last_quads_cap) {
      uint8_t *next = (uint8_t *)realloc(win->gpu.last_quads, (size_t)byte_len);
      if (next) {
        win->gpu.last_quads = next;
        win->gpu.last_quads_cap = byte_len;
      }
    }
    if (win->gpu.last_quads && win->gpu.last_quads_cap >= byte_len) {
      memcpy(win->gpu.last_quads, quad_bytes, (size_t)byte_len);
      win->gpu.last_quads_count = quad_count;
    }
  } else {
    win->gpu.last_quads_count = 0;
  }
  win->gpu.last_phys_w = phys_w;
  win->gpu.last_phys_h = phys_h;
  win->gpu.last_bg[0] = bg_r;
  win->gpu.last_bg[1] = bg_g;
  win->gpu.last_bg[2] = bg_b;
  win->gpu.last_bg[3] = bg_a;
  return kgy_gpu_render_impl(win, phys_w, phys_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, 1);
}

void kgy_gpu_re_present(KgyNativeWindow *win) {
  if (!win || !win->gpu.impl || win->gpu.backend == KGY_RENDER_BACKEND_CPU) return;
  if (win->gpu.last_phys_w <= 0 || win->gpu.last_phys_h <= 0) return;
  (void)kgy_gpu_render_impl(
    win,
    win->width > 0 ? win->width : win->gpu.last_phys_w,
    win->height > 0 ? win->height : win->gpu.last_phys_h,
    win->gpu.last_bg[0],
    win->gpu.last_bg[1],
    win->gpu.last_bg[2],
    win->gpu.last_bg[3],
    win->gpu.last_quads,
    win->gpu.last_quads_count,
    0
  );
}

int32_t kgy_gpu_readback_rgba(
  KgyNativeWindow *win,
  uint8_t **out_rgba,
  int32_t *out_w,
  int32_t *out_h
) {
  if (!win || !out_rgba || !out_w || !out_h) return 0;
  *out_rgba = NULL;
  *out_w = 0;
  *out_h = 0;

  if (win->gpu.backend == KGY_RENDER_BACKEND_CPU || !win->gpu.impl) {
    if (!win->bgra_buf || win->bgra_w <= 0 || win->bgra_h <= 0) return 0;
    int32_t count = win->bgra_w * win->bgra_h;
    uint8_t *rgba = (uint8_t *)malloc((size_t)count * 4);
    if (!rgba) return 0;
    for (int32_t i = 0; i < count; i++) {
      int32_t base = i * 4;
      rgba[base + 0] = win->bgra_buf[base + 2];
      rgba[base + 1] = win->bgra_buf[base + 1];
      rgba[base + 2] = win->bgra_buf[base + 0];
      rgba[base + 3] = 255;
    }
    *out_rgba = rgba;
    *out_w = win->bgra_w;
    *out_h = win->bgra_h;
    return 1;
  }

  int32_t w = (!win->headless && win->width > 0) ? win->width : win->gpu.last_phys_w;
  int32_t h = (!win->headless && win->height > 0) ? win->height : win->gpu.last_phys_h;
  if (w <= 0 || h <= 0) return 0;

#if defined(_WIN32)
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_D3D11) {
    if (kgy_d3d11_readback_rgba(
          (KgyD3D11Backend *)win->gpu.impl,
          w, h,
          win->gpu.last_bg[0], win->gpu.last_bg[1], win->gpu.last_bg[2], win->gpu.last_bg[3],
          win->gpu.last_quads, win->gpu.last_quads_count,
          win->effect_quality,
          out_rgba)) {
      *out_w = w;
      *out_h = h;
      return 1;
    }
    return 0;
  }
  if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (gl->wglMakeCurrent(gl->hdc, gl->hglrc) &&
        kgy_gl_readback_rgba(
          gl, w, h,
          win->gpu.last_bg[0], win->gpu.last_bg[1], win->gpu.last_bg[2], win->gpu.last_bg[3],
          win->gpu.last_quads, win->gpu.last_quads_count,
          win->effect_quality,
          out_rgba)) {
      *out_w = w;
      *out_h = h;
      return 1;
    }
    return 0;
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (g_kgy_glx.glXMakeCurrent(win->x_display, win->x_window, gl->glx_ctx) &&
        kgy_gl_readback_rgba(
          gl, w, h,
          win->gpu.last_bg[0], win->gpu.last_bg[1], win->gpu.last_bg[2], win->gpu.last_bg[3],
          win->gpu.last_quads, win->gpu.last_quads_count,
          win->effect_quality,
          out_rgba)) {
      *out_w = w;
      *out_h = h;
      return 1;
    }
    return 0;
  }
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (g_kgy_egl.eglMakeCurrent(gl->egl_display, gl->egl_surface, gl->egl_surface, gl->egl_ctx) &&
        kgy_gl_readback_rgba(
          gl, w, h,
          win->gpu.last_bg[0], win->gpu.last_bg[1], win->gpu.last_bg[2], win->gpu.last_bg[3],
          win->gpu.last_quads, win->gpu.last_quads_count,
          win->effect_quality,
          out_rgba)) {
      *out_w = w;
      *out_h = h;
      return 1;
    }
    return 0;
  }
#elif defined(__APPLE__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_MACOS_METAL) {
    if (kgy_macos_metal_readback_rgba(
          win, w, h,
          win->gpu.last_bg[0], win->gpu.last_bg[1], win->gpu.last_bg[2], win->gpu.last_bg[3],
          win->gpu.last_quads, win->gpu.last_quads_count,
          out_rgba)) {
      *out_w = w;
      *out_h = h;
      return 1;
    }
    return 0;
  }
#endif
  return 0;
}
