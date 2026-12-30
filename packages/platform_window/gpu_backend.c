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
#define KGY_GL_RGBA8                 0x8058
#define KGY_GL_CLAMP_TO_EDGE         0x812F
#define KGY_GL_R8                    0x8229
#define KGY_GL_TEXTURE0              0x84C0
#define KGY_GL_TEXTURE1              0x84C1
#define KGY_GL_ARRAY_BUFFER          0x8892
#define KGY_GL_STREAM_DRAW           0x88E0
#define KGY_GL_FRAGMENT_SHADER       0x8B30
#define KGY_GL_VERTEX_SHADER         0x8B31
#define KGY_GL_COMPILE_STATUS        0x8B81
#define KGY_GL_LINK_STATUS           0x8B82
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
  void (KGY_GLAPI *glDeleteShader)(KgyGLuint);
  KgyGLuint (KGY_GLAPI *glCreateProgram)(void);
  void (KGY_GLAPI *glAttachShader)(KgyGLuint, KgyGLuint);
  void (KGY_GLAPI *glLinkProgram)(KgyGLuint);
  void (KGY_GLAPI *glGetProgramiv)(KgyGLuint, KgyGLenum, KgyGLint *);
  void (KGY_GLAPI *glDeleteProgram)(KgyGLuint);
  void (KGY_GLAPI *glUseProgram)(KgyGLuint);
  KgyGLint (KGY_GLAPI *glGetUniformLocation)(KgyGLuint, const KgyGLchar *);
  void (KGY_GLAPI *glUniform2f)(KgyGLint, KgyGLfloat, KgyGLfloat);
  void (KGY_GLAPI *glUniform1i)(KgyGLint, KgyGLint);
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
  void (KGY_GLAPI *glDrawArraysInstanced)(KgyGLenum, KgyGLint, KgyGLsizei, KgyGLsizei);
  void (KGY_GLAPI *glFinish)(void);
  void (KGY_GLAPI *glReadPixels)(KgyGLint, KgyGLint, KgyGLsizei, KgyGLsizei, KgyGLenum, KgyGLenum, void *);
} KgyGlFns;

typedef struct {
  KgyGlFns fn;
  int is_gles;
  KgyGLuint program;
  KgyGLuint vao;
  KgyGLuint vbo;
  int32_t vbo_cap_bytes;
  KgyGLuint atlas_tex;
  int32_t atlas_w;
  int32_t atlas_h;
  KgyGLuint rgba_tex;
  int32_t rgba_w;
  int32_t rgba_h;
  KgyGLint u_viewport;
  KgyGLint u_atlas;
  KgyGLint u_rgba_atlas;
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

static const char *KGY_GLSL_VS_BODY =
  "layout(location = 0) in vec4 a_rect;\n"
  "layout(location = 1) in vec4 a_clip;\n"
  "layout(location = 2) in vec4 a_color;\n"
  "layout(location = 3) in vec4 a_uv;\n"
  "layout(location = 4) in vec4 a_params;\n"
  "uniform vec2 u_viewport;\n"
  "out vec4 v_rect;\n"
  "out vec4 v_clip;\n"
  "out vec4 v_color;\n"
  "out vec2 v_uv;\n"
  "out vec4 v_params;\n"
  "void main() {\n"
  "  vec2 c = vec2(0.0, 0.0);\n"
  "  int vid = gl_VertexID % 6;\n"
  "  if (vid == 1) c = vec2(1.0, 0.0);\n"
  "  else if (vid == 2 || vid == 4) c = vec2(1.0, 1.0);\n"
  "  else if (vid == 5) c = vec2(0.0, 1.0);\n"
  "  float kind = a_params.z;\n"
  "  vec2 pad = vec2(0.0, 0.0);\n"
  "  if (kind >= 2.5 && kind < 3.5) {\n"
  "    float sh_pad = ceil(3.0 * max(a_params.y, 0.0)) + 1.0;\n"
  "    pad = vec2(sh_pad, sh_pad);\n"
  "  } else if (kind < 1.5 && (kind >= 0.5 || a_params.x > 0.01)) {\n"
  "    pad = vec2(1.0, 1.0);\n"
  "  }\n"
  "  vec2 px = (a_rect.xy - pad) + c * (a_rect.zw + pad * 2.0);\n"
  "  vec2 vp = max(u_viewport, vec2(1.0, 1.0));\n"
  "  vec2 ndc = vec2((px.x / vp.x) * 2.0 - 1.0, 1.0 - (px.y / vp.y) * 2.0);\n"
  "  gl_Position = vec4(ndc, 0.0, 1.0);\n"
  "  v_rect = a_rect;\n"
  "  v_clip = a_clip;\n"
  "  v_color = a_color;\n"
  "  v_uv = mix(a_uv.xy, a_uv.zw, c);\n"
  "  v_params = a_params;\n"
  "}\n";

static const char *KGY_GLSL_FS_BODY =
  "uniform vec2 u_viewport;\n"
  "uniform sampler2D u_atlas;\n"
  "uniform sampler2D u_rgba_atlas;\n"
  "in vec4 v_rect;\n"
  "in vec4 v_clip;\n"
  "in vec4 v_color;\n"
  "in vec2 v_uv;\n"
  "in vec4 v_params;\n"
  "out vec4 frag_color;\n"
  "float kgy_erf(float x) {\n"
  "  float s = sign(x);\n"
  "  float a = abs(x);\n"
  "  float t = 1.0 + (0.278393 + (0.230389 + (0.000972 + 0.078108 * a) * a) * a) * a;\n"
  "  float t2 = t * t;\n"
  "  return s - s / (t2 * t2);\n"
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
  "  vec2 p = vec2(gl_FragCoord.x, u_viewport.y - gl_FragCoord.y);\n"
  "  if (p.x < v_clip.x || p.y < v_clip.y || p.x > v_clip.x + v_clip.z || p.y > v_clip.y + v_clip.w) {\n"
  "    discard;\n"
  "  }\n"
  "  float kind = v_params.z;\n"
  "  if (kind >= 3.5) {\n"
  "    float mask = 1.0;\n"
  "    if (v_params.x > 0.01) {\n"
  "      vec2 half_sz = v_rect.zw * 0.5;\n"
  "      vec2 center = v_rect.xy + half_sz;\n"
  "      float r = clamp(v_params.x, 0.0, min(half_sz.x, half_sz.y));\n"
  "      vec2 q = abs(p - center) - (half_sz - vec2(r));\n"
  "      float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;\n"
  "      mask = clamp(0.5 - d, 0.0, 1.0);\n"
  "    }\n"
  "    vec4 tex = texture(u_rgba_atlas, v_uv);\n"
  "    float scale = v_color.a * mask;\n"
  "    float out_a = tex.a * scale;\n"
  "    if (out_a <= 0.001) discard;\n"
  "    frag_color = vec4(tex.rgb * v_color.rgb * scale, out_a);\n"
  "    return;\n"
  "  }\n"
  "  float cov = 1.0;\n"
  "  if (kind >= 2.5) {\n"
  "    cov = kgy_box_shadow(p, v_rect, v_params.x, v_params.y);\n"
  "  } else if (kind >= 1.5) {\n"
  "    cov = texture(u_atlas, v_uv).r;\n"
  "  } else {\n"
  "    vec2 half_sz = v_rect.zw * 0.5;\n"
  "    vec2 center = v_rect.xy + half_sz;\n"
  "    float r = clamp(v_params.x, 0.0, min(half_sz.x, half_sz.y));\n"
  "    vec2 q = abs(p - center) - (half_sz - vec2(r));\n"
  "    float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;\n"
  "    if (kind < 0.5) {\n"
  "      cov = (r <= 0.01) ? 1.0 : clamp(0.5 - d, 0.0, 1.0);\n"
  "    } else {\n"
  "      float sw = v_params.y;\n"
  "      float outer = clamp(0.5 - d, 0.0, 1.0);\n"
  "      float inner = clamp(d + sw + 0.5, 0.0, 1.0);\n"
  "      cov = min(outer, inner);\n"
  "    }\n"
  "  }\n"
  "  float a = v_color.a * cov;\n"
  "  if (a <= 0.001) discard;\n"
  "  frag_color = vec4(v_color.rgb * a, a);\n"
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

  gl->fn.glGenVertexArrays(1, &gl->vao);
  gl->fn.glGenBuffers(1, &gl->vbo);
  gl->fn.glBindVertexArray(gl->vao);
  gl->fn.glBindBuffer(KGY_GL_ARRAY_BUFFER, gl->vbo);
  gl->vbo_cap_bytes = KGY_GPU_QUAD_STRIDE * 256;
  gl->fn.glBufferData(KGY_GL_ARRAY_BUFFER, gl->vbo_cap_bytes, NULL, KGY_GL_STREAM_DRAW);
  for (KgyGLuint loc = 0; loc < 5; loc++) {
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

static void kgy_gl_destroy_pipeline(KgyGlBackend *gl) {
  if (!gl) return;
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
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->rgba_tex);
  gl->fn.glPixelStorei(KGY_GL_UNPACK_ALIGNMENT, 1);
  gl->fn.glTexImage2D(KGY_GL_TEXTURE_2D, 0, KGY_GL_RGBA8, w, h, 0, KGY_GL_RGBA, KGY_GL_UNSIGNED_BYTE, zeros);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, 0);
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
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, gl->rgba_tex);
  gl->fn.glPixelStorei(KGY_GL_UNPACK_ALIGNMENT, 1);
  gl->fn.glTexSubImage2D(KGY_GL_TEXTURE_2D, 0, x, y, w, h, KGY_GL_RGBA, KGY_GL_UNSIGNED_BYTE, rgba);
  gl->fn.glBindTexture(KGY_GL_TEXTURE_2D, 0);
  return 1;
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
  int32_t damage_full
) {
  gl->fn.glViewport(0, 0, phys_w, phys_h);
  gl->fn.glDisable(KGY_GL_DEPTH_TEST);
  gl->fn.glDisable(KGY_GL_CULL_FACE);
  gl->fn.glEnable(KGY_GL_BLEND);
  /* Unified premultiplied alpha blending (ONE, ONE_MINUS_SRC_ALPHA) per ADR-007. */
  gl->fn.glBlendFuncSeparate(KGY_GL_ONE, KGY_GL_ONE_MINUS_SRC_ALPHA, KGY_GL_ONE, KGY_GL_ONE_MINUS_SRC_ALPHA);
  gl->fn.glClearColor(bg_r, bg_g, bg_b, bg_a);

  int use_partial = (!damage_full && damage_rects && damage_count > 0 && gl->fn.glScissor != NULL);

  if (quad_count > 0 && quad_bytes) {
    int32_t byte_len = quad_count * KGY_GPU_QUAD_STRIDE;
    gl->fn.glUseProgram(gl->program);
    gl->fn.glUniform2f(gl->u_viewport, (float)phys_w, (float)phys_h);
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
      /* Buffer orphaning avoids GPU/CPU sync stalls on rapid 120Hz updates. */
      gl->fn.glBufferData(KGY_GL_ARRAY_BUFFER, gl->vbo_cap_bytes, NULL, KGY_GL_STREAM_DRAW);
    }
    gl->fn.glBufferSubData(KGY_GL_ARRAY_BUFFER, 0, byte_len, quad_bytes);
  }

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
  int32_t quad_count
) {
  kgy_gl_draw_quads_damaged(gl, phys_w, phys_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, NULL, 0, 1);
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
  kgy_gl_draw_quads(gl, w, h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count);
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
  KGY_LOAD_WGL(glDeleteShader);
  KGY_LOAD_WGL(glCreateProgram);
  KGY_LOAD_WGL(glAttachShader);
  KGY_LOAD_WGL(glLinkProgram);
  KGY_LOAD_WGL(glGetProgramiv);
  KGY_LOAD_WGL(glDeleteProgram);
  KGY_LOAD_WGL(glUseProgram);
  KGY_LOAD_WGL(glGetUniformLocation);
  KGY_LOAD_WGL(glUniform2f);
  KGY_LOAD_WGL(glUniform1i);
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
  KGY_LOAD_WGL(glDrawArraysInstanced);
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
  KGY_LOAD_LGL(glDeleteShader);
  KGY_LOAD_LGL(glCreateProgram);
  KGY_LOAD_LGL(glAttachShader);
  KGY_LOAD_LGL(glLinkProgram);
  KGY_LOAD_LGL(glGetProgramiv);
  KGY_LOAD_LGL(glDeleteProgram);
  KGY_LOAD_LGL(glUseProgram);
  KGY_LOAD_LGL(glGetUniformLocation);
  KGY_LOAD_LGL(glUniform2f);
  KGY_LOAD_LGL(glUniform1i);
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
  KGY_LOAD_LGL(glDrawArraysInstanced);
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
    ok = kgy_d3d11_render((KgyD3D11Backend *)win->gpu.impl, target_w, target_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, drects, dcount, use_full, win->gpu.vsync);
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_WIN32_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (gl->wglMakeCurrent(gl->hdc, gl->hglrc)) {
      kgy_gl_draw_quads_damaged(gl, target_w, target_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, drects, dcount, use_full);
      ok = SwapBuffers(gl->hdc) ? 1 : 0;
    }
  }
#elif defined(__linux__)
  if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_GLX_OPENGL3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (g_kgy_glx.glXMakeCurrent(win->x_display, win->x_window, gl->glx_ctx)) {
      kgy_gl_draw_quads_damaged(gl, target_w, target_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, drects, dcount, use_full);
      g_kgy_glx.glXSwapBuffers(win->x_display, win->x_window);
      ok = 1;
    }
  } else if (win->gpu.backend == KGY_RENDER_BACKEND_LINUX_EGL_GLES3) {
    KgyGlBackend *gl = (KgyGlBackend *)win->gpu.impl;
    if (g_kgy_egl.eglMakeCurrent(gl->egl_display, gl->egl_surface, gl->egl_surface, gl->egl_ctx)) {
      kgy_gl_draw_quads_damaged(gl, target_w, target_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, drects, dcount, use_full);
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
