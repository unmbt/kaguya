#include "kaguya_window_internal.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#define COBJMACROS
#include <d3d11.h>
#include <dxgi.h>
#include <dxgi1_2.h>
#include <dxgi1_5.h>
#include <d3dcompiler.h>


static const GUID KGY_IID_IDXGIDevice = {
  0x54ec77fa, 0x1377, 0x44e6, { 0x8c, 0x32, 0x88, 0xfd, 0x5f, 0x44, 0xc8, 0x4c }
};

static const GUID KGY_IID_IDXGIFactory2 = {
  0x50c83a1c, 0xe072, 0x4c48, { 0x87, 0xb0, 0x36, 0x30, 0xfa, 0x36, 0xa6, 0xd0 }
};

static const GUID KGY_IID_IDXGIFactory5 = {
  0x7632e1f5, 0xee65, 0x4dca, { 0x87, 0xfd, 0x84, 0xcd, 0x75, 0xf8, 0x83, 0x8d }
};

static const GUID KGY_IID_IDXGISwapChain = {
  0x310d36a0, 0xd2e7, 0x4c0a, { 0xaa, 0x04, 0x6a, 0x9d, 0x23, 0xb8, 0x88, 0x6a }
};

static const GUID KGY_IID_ID3D11Texture2D = {
  0x6f15aaf2, 0xd208, 0x4e89, { 0x9a, 0xb4, 0x48, 0x95, 0x35, 0xd3, 0x4f, 0x9c }
};

typedef HRESULT (WINAPI *KgyD3D11CreateDeviceFn)(
  IDXGIAdapter *,
  D3D_DRIVER_TYPE,
  HMODULE,
  UINT,
  const D3D_FEATURE_LEVEL *,
  UINT,
  UINT,
  ID3D11Device **,
  D3D_FEATURE_LEVEL *,
  ID3D11DeviceContext **
);

typedef HRESULT (WINAPI *KgyD3D11CreateDeviceAndSwapChainFn)(
  IDXGIAdapter *,
  D3D_DRIVER_TYPE,
  HMODULE,
  UINT,
  const D3D_FEATURE_LEVEL *,
  UINT,
  UINT,
  const DXGI_SWAP_CHAIN_DESC *,
  IDXGISwapChain **,
  ID3D11Device **,
  D3D_FEATURE_LEVEL *,
  ID3D11DeviceContext **
);

typedef HRESULT (WINAPI *KgyD3DCompileFn)(
  LPCVOID,
  SIZE_T,
  LPCSTR,
  const D3D_SHADER_MACRO *,
  ID3DInclude *,
  LPCSTR,
  LPCSTR,
  UINT,
  UINT,
  ID3DBlob **,
  ID3DBlob **
);

struct KgyD3D11Backend {
  HMODULE d3d11_mod;
  HMODULE compiler_mod;
  KgyD3DCompileFn compile_fn;
  ID3D11Device *device;
  ID3D11DeviceContext *ctx;
  IDXGISwapChain *swapchain;
  ID3D11RenderTargetView *rtv;
  ID3D11VertexShader *vs;
  ID3D11PixelShader *ps;
  ID3D11InputLayout *layout;
  ID3D11Buffer *cb_viewport;
  int32_t last_cb_vp_w;
  int32_t last_cb_vp_h;
  int32_t last_cb_vp_q;
  ID3D11Buffer *instance_vb;
  int32_t instance_vb_cap;
  ID3D11BlendState *blend_state;
  ID3D11BlendState *blend_additive;
  ID3D11RasterizerState *rast_state;
  ID3D11SamplerState *sampler;
  ID3D11SamplerState *rgba_sampler;
  ID3D11SamplerState *point_sampler;
  ID3D11SamplerState *repeat_sampler;
  ID3D11BlendState *blend_straight;
  ID3D11VertexShader *effect_vs;
  ID3D11Buffer *cb_effect;
  ID3D11Buffer *cb_effect_quad;
  ID3D11Texture2D *fallback_tex;
  ID3D11ShaderResourceView *fallback_tex_srv;
  ID3D11Texture2D *atlas_tex;
  ID3D11ShaderResourceView *atlas_srv;
  int32_t atlas_w;
  int32_t atlas_h;
  ID3D11Texture2D *rgba_tex;
  ID3D11ShaderResourceView *rgba_srv;
  int32_t rgba_w;
  int32_t rgba_h;
  /* Lazy offscreen multi-pass targets (0 VRAM allocated when no backdrop/CRT effects used) */
  ID3D11VertexShader *kawase_vs;
  ID3D11PixelShader *kawase_down_ps;
  ID3D11PixelShader *kawase_up_ps;
  ID3D11Buffer *cb_kawase;
  ID3D11Texture2D *raw_tex;
  ID3D11ShaderResourceView *raw_srv;
  ID3D11Texture2D *kawase_a_tex;
  ID3D11ShaderResourceView *kawase_a_srv;
  ID3D11RenderTargetView *kawase_a_rtv;
  ID3D11Texture2D *kawase_b_tex;
  ID3D11ShaderResourceView *kawase_b_srv;
  ID3D11RenderTargetView *kawase_b_rtv;
  ID3D11Texture2D *content_tex;
  ID3D11ShaderResourceView *content_srv;
  ID3D11RenderTargetView *content_rtv;
  ID3D11Texture2D *staging_tex;
  int32_t staging_w;
  int32_t staging_h;
  DXGI_FORMAT staging_fmt;
  int32_t off_w;
  int32_t off_h;
  int32_t swap_w;
  int32_t swap_h;
  int32_t flip_model;
  int32_t allow_tearing;
  UINT swapchain_flags;
  /* Independent dynamic StreamingSurface pool (bypasses shared u_rgba_atlas) */
  struct {
    uint32_t id;
    int32_t w;
    int32_t h;
    ID3D11Texture2D *tex;
    ID3D11ShaderResourceView *srv;
  } streams[KGY_MAX_STREAM_SURFACES];
  uint64_t device_generation;
  KgyExternalTexEntry ext_textures[KGY_MAX_EXT_TEXTURES];
  /* Native GPU custom fragment shader pipeline (Kind 12: DrawCustomEffect) */
  struct {
    uint32_t effect_id;
    ID3D11PixelShader *ps;
    ID3D11PixelShader *update_ps;
  } custom_effects[KGY_MAX_CUSTOM_EFFECTS];
  struct {
    uint32_t tex_id;
    int32_t w;
    int32_t h;
    int32_t repeat;
    ID3D11Texture2D *tex;
    ID3D11ShaderResourceView *srv;
  } custom_textures[KGY_MAX_CUSTOM_TEXTURES];
  struct {
    uint32_t node_id;
    int32_t front_idx;
    ID3D11Texture2D *tex[2];
    ID3D11ShaderResourceView *srv[2];
    ID3D11RenderTargetView *rtv[2];
  } history_slots[KGY_MAX_HISTORY_SLOTS];
  KgyCustomEffectDrawCmd custom_draws[KGY_MAX_CUSTOM_DRAWS];
  int32_t custom_draw_count;
};

typedef struct {
  float meta[4];     /* (size_x, size_y, scale, time_s) */
  float pointer[4];  /* (ptr_x, ptr_y, press, release) */
  float extra[4];    /* (quality, radius, bleed, 0) */
  float rect_vp[4];  /* (rect_x / vp_w, rect_y / vp_h, rect_w / vp_w, rect_h / vp_h) */
  float params[32];  /* 8 x float4 */
} KgyEffectCBData;

typedef struct {
  float quad_rect[4]; /* (x, y, w, h) */
  float vp_size[4];   /* (vp_w, vp_h, bleed, 0) */
} KgyEffectQuadCBData;

static const char *KGY_EFFECT_VS_HLSL_SRC =
  "cbuffer KgyEffectCB : register(b0) {\n"
  "  float4 u_meta;\n"
  "  float4 u_pointer;\n"
  "  float4 u_extra;\n"
  "  float4 u_rect_vp;\n"
  "  float4 u_params[8];\n"
  "};\n"
  "cbuffer KgyEffectQuadCB : register(b1) {\n"
  "  float4 u_quad_rect;\n"
  "  float4 u_vp_size;\n"
  "};\n"
  "struct PSIn {\n"
  "  float4 pos : SV_Position;\n"
  "  float2 local_uv : TEXCOORD0;\n"
  "  float2 px_pos : TEXCOORD1;\n"
  "  float sd : TEXCOORD2;\n"
  "};\n"
  "PSIn vs_effect(uint vid : SV_VertexID) {\n"
  "  static const float2 corners[6] = {\n"
  "    float2(0.0, 0.0), float2(1.0, 0.0), float2(1.0, 1.0),\n"
  "    float2(0.0, 0.0), float2(1.0, 1.0), float2(0.0, 1.0)\n"
  "  };\n"
  "  float2 c = corners[vid % 6];\n"
  "  float bleed = max(u_vp_size.z, 0.0);\n"
  "  float2 qsz = max(u_quad_rect.zw, float2(1.0, 1.0));\n"
  "  float2 local_px = float2(-bleed, -bleed) + c * (qsz + float2(bleed * 2.0, bleed * 2.0));\n"
  "  float2 screen_px = u_quad_rect.xy + local_px;\n"
  "  float2 vp = max(u_vp_size.xy, float2(1.0, 1.0));\n"
  "  float2 ndc = float2((screen_px.x / vp.x) * 2.0 - 1.0, 1.0 - (screen_px.y / vp.y) * 2.0);\n"
  "  PSIn o;\n"
  "  o.pos = float4(ndc, 0.0, 1.0);\n"
  "  o.local_uv = local_px / qsz;\n"
  "  o.px_pos = local_px;\n"
  "  o.sd = 0.0;\n"
  "  return o;\n"
  "}\n";

static const char *KGY_KAWASE_HLSL_SRC =
  "cbuffer KawaseCB : register(b0) {\n"
  "  float4 u_step;\n" /* xy = inv_tex_size, z = offset, w = unused */
  "};\n"
  "struct KVSOut {\n"
  "  float4 pos : SV_POSITION;\n"
  "  float2 uv  : TEXCOORD0;\n"
  "};\n"
  "KVSOut vs_kawase(uint vid : SV_VertexID) {\n"
  "  float2 p = float2((vid == 1) ? 3.0 : -1.0, (vid == 2) ? -3.0 : 1.0);\n"
  "  KVSOut o;\n"
  "  o.pos = float4(p, 0.0, 1.0);\n"
  "  o.uv = float2((p.x + 1.0) * 0.5, (1.0 - p.y) * 0.5);\n"
  "  return o;\n"
  "}\n"
  "Texture2D<float4> u_src : register(t0);\n"
  "SamplerState u_smp : register(s0);\n"
  "float4 ps_kawase_down(KVSOut inp) : SV_TARGET {\n"
  "  float2 hp = u_step.xy * u_step.z;\n"
  "  float4 sum = u_src.Sample(u_smp, inp.uv) * 4.0;\n"
  "  sum += u_src.Sample(u_smp, inp.uv + float2(-hp.x, -hp.y));\n"
  "  sum += u_src.Sample(u_smp, inp.uv + float2( hp.x, -hp.y));\n"
  "  sum += u_src.Sample(u_smp, inp.uv + float2(-hp.x,  hp.y));\n"
  "  sum += u_src.Sample(u_smp, inp.uv + float2( hp.x,  hp.y));\n"
  "  return sum * 0.125;\n"
  "}\n"
  "float4 ps_kawase_up(KVSOut inp) : SV_TARGET {\n"
  "  float2 hp = u_step.xy * u_step.z;\n"
  "  float4 sum = u_src.Sample(u_smp, inp.uv + float2(-hp.x * 2.0, 0.0));\n"
  "  sum += u_src.Sample(u_smp, inp.uv + float2(-hp.x,  hp.y)) * 2.0;\n"
  "  sum += u_src.Sample(u_smp, inp.uv + float2(0.0,  hp.y * 2.0));\n"
  "  sum += u_src.Sample(u_smp, inp.uv + float2( hp.x,  hp.y)) * 2.0;\n"
  "  sum += u_src.Sample(u_smp, inp.uv + float2( hp.x * 2.0, 0.0));\n"
  "  sum += u_src.Sample(u_smp, inp.uv + float2( hp.x, -hp.y)) * 2.0;\n"
  "  sum += u_src.Sample(u_smp, inp.uv + float2(0.0, -hp.y * 2.0));\n"
  "  sum += u_src.Sample(u_smp, inp.uv + float2(-hp.x, -hp.y)) * 2.0;\n"
  "  return sum / 12.0;\n"
  "}\n";

static const char *KGY_HLSL_SRC =
  "cbuffer ViewportCB : register(b0) {\n"
  "  float4 u_viewport;\n" /* xy = phys_w/h, z = quality (0=Full,1=Reduced,2=Minimal) */
  "};\n"
  "struct VSIn {\n"
  "  float4 rect   : TEXCOORD0;\n"
  "  float4 clip   : TEXCOORD1;\n"
  "  float4 color  : TEXCOORD2;\n"
  "  float4 uv     : TEXCOORD3;\n"
  "  float4 params : TEXCOORD4;\n"
  "  float4 aux    : TEXCOORD5;\n"
  "  uint   vid    : SV_VertexID;\n"
  "};\n"
  "struct PSIn {\n"
  "  float4 pos    : SV_POSITION;\n"
  "  float4 rect   : TEXCOORD0;\n"
  "  float4 clip   : TEXCOORD1;\n"
  "  float4 color  : TEXCOORD2;\n"
  "  float4 uv     : TEXCOORD3;\n"
  "  float4 params : TEXCOORD4;\n"
  "  float4 aux    : TEXCOORD5;\n"
  "  float2 texuv  : TEXCOORD6;\n"
  "};\n"
  "PSIn vs_main(VSIn inp) {\n"
  "  static const float2 corners[6] = {\n"
  "    float2(0.0, 0.0), float2(1.0, 0.0), float2(1.0, 1.0),\n"
  "    float2(0.0, 0.0), float2(1.0, 1.0), float2(0.0, 1.0)\n"
  "  };\n"
  "  float2 c = corners[inp.vid % 6];\n"
  "  float kind = inp.params.z;\n"
  "  int flags = (int)(inp.params.w + 0.5);\n"
  "  float pad = 0.0;\n"
  "  if (kind >= 2.5 && kind < 3.5) {\n"
  "    pad = ceil(3.0 * max(inp.params.y, 0.0)) + 1.0;\n"
  "  } else if (kind >= 5.5 && kind < 6.5) {\n"
  "    pad = max(inp.uv.w, 0.0) + 2.0;\n"
  "  } else if (kind < 1.5 && (kind >= 0.5 || inp.params.x > 0.01)) {\n"
  "    pad = 1.0;\n"
  "  }\n"
  "  if ((flags & 4) != 0) {\n"
  "    pad += (inp.rect.z + inp.rect.w) * 0.5 + 2.0;\n"
  "  }\n"
  "  float2 px = (inp.rect.xy - float2(pad, pad)) + c * (inp.rect.zw + float2(pad * 2.0, pad * 2.0));\n"
  "  float2 vp = max(u_viewport.xy, float2(1.0, 1.0));\n"
  "  float2 ndc = float2((px.x / vp.x) * 2.0 - 1.0, 1.0 - (px.y / vp.y) * 2.0);\n"
  "  PSIn o;\n"
  "  o.pos = float4(ndc, 0.0, 1.0);\n"
  "  o.rect = inp.rect;\n"
  "  o.clip = inp.clip;\n"
  "  o.color = inp.color;\n"
  "  o.uv = inp.uv;\n"
  "  o.params = inp.params;\n"
  "  o.aux = inp.aux;\n"
  "  o.texuv = lerp(inp.uv.xy, inp.uv.zw, c);\n"
  "  return o;\n"
  "}\n"
  "Texture2D<float>  u_atlas         : register(t0);\n"
  "Texture2D<float4> u_rgba_atlas    : register(t1);\n"
  "Texture2D<float4> u_backdrop_raw  : register(t2);\n"
  "Texture2D<float4> u_backdrop_blur : register(t3);\n"
  "Texture2D<float4> u_content_tex   : register(t4);\n"
  "SamplerState u_sampler      : register(s0);\n"
  "SamplerState u_rgba_sampler : register(s1);\n"
  "float kgy_erf(float x) {\n"
  "  float s = sign(x);\n"
  "  float a = abs(x);\n"
  "  float t = 1.0 + (0.278393 + (0.230389 + (0.000972 + 0.078108 * a) * a) * a) * a;\n"
  "  float t2 = t * t;\n"
  "  return s - s / (t2 * t2);\n"
  "}\n"
  "float kgy_rbox_sdf(float2 p, float4 rect, float radius) {\n"
  "  float2 hs = rect.zw * 0.5;\n"
  "  float2 center = rect.xy + hs;\n"
  "  float r = clamp(radius, 0.0, min(hs.x, hs.y));\n"
  "  float2 q = abs(p - center) - (hs - float2(r, r));\n"
  "  return length(max(q, float2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;\n"
  "}\n"
  "float kgy_hash12(float2 p) {\n"
  "  float3 p3 = frac(float3(p.xyx) * 0.1031);\n"
  "  p3 += dot(p3, p3.yzx + 33.33);\n"
  "  return frac((p3.x + p3.y) * p3.z);\n"
  "}\n"
  "float kgy_box_shadow(float2 p, float4 rect, float radius, float sigma) {\n"
  "  float2 half_sz = rect.zw * 0.5;\n"
  "  if (half_sz.x <= 0.0 || half_sz.y <= 0.0) return 0.0;\n"
  "  float2 center = rect.xy + half_sz;\n"
  "  float r = clamp(radius, 0.0, min(half_sz.x, half_sz.y));\n"
  "  if (sigma <= 0.05) {\n"
  "    float2 q = abs(p - center) - (half_sz - float2(r, r));\n"
  "    float d = length(max(q, float2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;\n"
  "    return clamp(0.5 - d, 0.0, 1.0);\n"
  "  }\n"
  "  float2 rel = p - center;\n"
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
  "  [unroll]\n"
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
  "float4 ps_main(PSIn inp) : SV_TARGET {\n"
  "  float2 p = inp.pos.xy;\n"
  "  if (p.x < inp.clip.x || p.y < inp.clip.y || p.x > inp.clip.x + inp.clip.z || p.y > inp.clip.y + inp.clip.w) {\n"
  "    discard;\n"
  "  }\n"
  "  float kind = inp.params.z;\n"
  "  int flags = (int)(inp.params.w + 0.5);\n"
  "  float cm = 1.0;\n"
  "  if ((flags & 2) != 0) {\n"
  "    float cr = (kind >= 1.5 && kind < 2.5) || (kind >= 3.5 && kind < 4.5) || (kind >= 9.5) ? inp.aux.y : ((kind >= 6.5) ? inp.uv.w : inp.uv.y);\n"
  "    if (cr > 0.01) {\n"
  "      cm = clamp(0.5 - kgy_rbox_sdf(p, inp.clip, cr), 0.0, 1.0);\n"
  "      if (cm <= 0.001) discard;\n"
  "    }\n"
  "  }\n"
  "  float2 lp = p;\n"
  "  if ((flags & 4) != 0) {\n"
  "    float ang = (kind >= 1.5 && kind < 2.5) || (kind >= 3.5 && kind < 4.5) || (kind >= 9.5) ? inp.aux.x : inp.uv.x;\n"
  "    float2 ctr = inp.rect.xy + inp.rect.zw * 0.5;\n"
  "    float2 d = p - ctr;\n"
  "    float cs = cos(ang); float sn = sin(ang);\n"
  "    lp = ctr + float2(d.x * cs + d.y * sn, -d.x * sn + d.y * cs);\n"
  "  }\n"
  "  float2 vp = max(u_viewport.xy, float2(1.0, 1.0));\n"
  "  float qual = u_viewport.z;\n"
  "  if (kind >= 8.5 && kind < 9.5) {\n" /* Kind 9: CRT Glass Content Post-Process */
  "    float d = kgy_rbox_sdf(lp, inp.rect, inp.params.x);\n"
  "    float cov = clamp(0.5 - d, 0.0, 1.0) * cm * inp.color.a;\n"
  "    if (cov <= 0.001) discard;\n"
  "    float2 loc = (lp - inp.rect.xy) / max(inp.rect.zw, float2(1.0, 1.0));\n"
  "    if (qual >= 1.5) {\n"
  "      float2 suv = (inp.rect.xy + loc * inp.rect.zw) / vp;\n"
  "      float4 ctex = u_content_tex.Sample(u_rgba_sampler, suv);\n"
  "      return float4(ctex.rgb * cov, ctex.a * cov);\n"
  "    }\n"
  "    float2 cc = loc - float2(0.5, 0.5);\n"
  "    float k = (qual < 0.5) ? (0.16 * inp.uv.y) : 0.0;\n"
  "    float r2 = dot(cc, cc);\n"
  "    float2 bent = cc * (1.0 + k * r2) / (1.0 + k * 0.25) + float2(0.5, 0.5);\n"
  "    if (bent.x < 0.0 || bent.x > 1.0 || bent.y < 0.0 || bent.y > 1.0) {\n"
  "      return float4(0.0, 0.0, 0.0, cov);\n"
  "    }\n"
  "    float2 suv = (inp.rect.xy + bent * inp.rect.zw) / vp;\n"
  "    float3 rgb = u_content_tex.Sample(u_rgba_sampler, suv).rgb;\n"
  "    float rows = max(1.0, inp.uv.x);\n"
  "    float vis = saturate(inp.rect.w / rows / 1.5 - 1.0);\n"
  "    float gap = 0.5 - 0.5 * cos(6.2831853 * bent.y * rows);\n"
  "    float vig = inp.uv.z;\n"
  "    rgb *= 1.0 + vig * vis * (0.1 - 0.34 * (1.0 - gap));\n"
  "    rgb *= max(0.0, 1.0 - vig * 0.7 * r2);\n"
  "    float2 lamp = cc - float2(-0.2, -0.34);\n"
  "    rgb += float3(0.9, 0.95, 1.0) * exp(-dot(lamp, lamp) * 9.0) * 0.035 * vig;\n"
  "    return float4(rgb * cov, cov);\n"
  "  }\n"
  "  if (kind >= 6.5 && kind < 7.5) {\n" /* Kind 7: BackdropBlur / FrostGlass / JellyGlass */
  "    float d = kgy_rbox_sdf(lp, inp.rect, inp.params.x);\n"
  "    float op = max(inp.aux.y, 0.001);\n"
  "    float cov = clamp(0.5 - d, 0.0, 1.0) * cm * op;\n"
  "    if (cov <= 0.001) discard;\n"
  "    float ta = saturate(inp.color.a / op);\n"
  "    if (qual >= 1.5) {\n"
  "      float a_min = ta * cov;\n"
  "      return float4(inp.color.rgb * a_min, a_min);\n"
  "    }\n"
  "    float mode = inp.uv.x;\n"
  "    float p1 = inp.uv.y;\n"
  "    float p2 = inp.uv.z;\n"
  "    float sc = max(inp.aux.x, 0.5);\n"
  "    float2 suv = p / vp;\n"
  "    float3 bg_rgb = u_backdrop_blur.Sample(u_rgba_sampler, suv).rgb;\n"
  "    if (mode > 1.5 && qual < 0.5) {\n" /* JellyGlass chromatic bevel refraction */
  "      float2 grad = float2(ddx(d), ddy(d));\n"
  "      float2 nrm = grad / max(length(grad), 0.0001);\n"
  "      float edge = 1.0 - saturate(-d / max(p1, 1.0));\n"
  "      float2 shift = (nrm * p2 * edge * edge) / vp;\n"
  "      bg_rgb.r = u_backdrop_blur.Sample(u_rgba_sampler, clamp(suv + shift * 1.12, 0.001, 0.999)).r;\n"
  "      bg_rgb.g = u_backdrop_blur.Sample(u_rgba_sampler, clamp(suv + shift, 0.001, 0.999)).g;\n"
  "      bg_rgb.b = u_backdrop_blur.Sample(u_rgba_sampler, clamp(suv + shift * 0.88, 0.001, 0.999)).b;\n"
  "    } else if (mode < 0.5 && abs(p1 - 1.0) > 0.001) {\n" /* BackdropBlur saturation */
  "      float luma = dot(bg_rgb, float3(0.299, 0.587, 0.114));\n"
  "      bg_rgb = saturate(lerp(float3(luma, luma, luma), bg_rgb, p1));\n"
  "    }\n"
  "    float3 col = bg_rgb * (1.0 - ta) + inp.color.rgb * ta;\n"
  "    if (mode > 0.5 && mode < 1.5) {\n" /* FrostGlass grain + rim */
  "      if (qual < 0.5) col += (kgy_hash12(p) - 0.5) * (0.06 * p1);\n"
  "      float rim = exp(-pow((d + 0.8 * sc) / max(0.7 * sc, 0.5), 2.0)) * p2;\n"
  "      col += float3(rim, rim, rim);\n"
  "    } else if (mode > 1.5) {\n" /* JellyGlass pastel rainbow rim */
  "      float rim = exp(-pow((d + 0.8 * sc) / max(0.7 * sc, 0.5), 2.0)) * 0.28;\n"
  "      float2 loc = (lp - inp.rect.xy) / max(inp.rect.zw, float2(1.0, 1.0));\n"
  "      float t = dot(loc, float2(0.7, 0.45));\n"
  "      float3 rainbow = float3(0.86, 0.78, 0.92) + float3(0.14, 0.14, 0.10) * cos(6.28318 * (t + float3(0.0, 0.33, 0.67)));\n"
  "      col += rainbow * rim;\n"
  "    }\n"
  "    col = saturate(col);\n"
  "    return float4(col * cov, cov);\n"
  "  }\n"
  "  if (kind >= 5.5 && kind < 6.5) {\n" /* Kind 6: OuterGlow */
  "    float d = kgy_rbox_sdf(lp, inp.rect, inp.params.x);\n"
  "    float falloff = max(1.0, inp.params.y * 0.45);\n"
  "    float halo = exp(-max(d, 0.0) / falloff) * inp.uv.z * cm;\n"
  "    float a = saturate(inp.color.a * halo);\n"
  "    if (a <= 0.001) discard;\n"
  "    return float4(inp.color.rgb * a, a);\n"
  "  }\n"
  "  if (kind >= 4.5 && kind < 5.5) {\n" /* Kind 5: InsetShadow */
  "    float d = kgy_rbox_sdf(lp, inp.rect, inp.params.x);\n"
  "    float inside = clamp(0.5 - d, 0.0, 1.0);\n"
  "    if (inside <= 0.001) discard;\n"
  "    float sp = inp.aux.x;\n"
  "    float4 ir = float4(inp.rect.x + inp.uv.z + sp, inp.rect.y + inp.uv.w + sp, max(0.0, inp.rect.z - sp * 2.0), max(0.0, inp.rect.w - sp * 2.0));\n"
  "    float cov = (1.0 - kgy_box_shadow(lp, ir, max(0.0, inp.params.x - sp), inp.params.y)) * inside * cm;\n"
  "    float a = inp.color.a * cov;\n"
  "    if (a <= 0.001) discard;\n"
  "    return float4(inp.color.rgb * a, a);\n"
  "  }\n"
  "  if ((kind >= 3.5 && kind < 4.5) || kind >= 9.5) {\n" /* Kind 4: ImageRGBA, Kind 10: StreamingSurface, Kind 11: ExternalGpuTexture */
  "    float mask = cm;\n"
  "    if (inp.params.x > 0.01) {\n"
  "      mask *= clamp(0.5 - kgy_rbox_sdf(lp, inp.rect, inp.params.x), 0.0, 1.0);\n"
  "    }\n"
  "    float2 tuv = inp.texuv;\n"
  "    if ((flags & 4) != 0) {\n"
  "      float2 loc = (lp - inp.rect.xy) / max(inp.rect.zw, float2(1.0, 1.0));\n"
  "      if (loc.x < 0.0 || loc.x > 1.0 || loc.y < 0.0 || loc.y > 1.0) discard;\n"
  "      tuv = lerp(inp.uv.xy, inp.uv.zw, loc);\n"
  "    }\n"
  "    float4 tex = u_rgba_atlas.Sample(u_rgba_sampler, tuv);\n"
  "    float scale = inp.color.a * mask;\n"
  "    float out_a = tex.a * scale;\n"
  "    if (out_a <= 0.001) discard;\n"
  "    return float4(tex.rgb * inp.color.rgb * scale, out_a);\n"
  "  }\n"
  "  float cov = 1.0;\n"
  "  float4 use_col = inp.color;\n"
  "  if (kind >= 2.5) {\n" /* Kind 3: BoxShadow */
  "    cov = kgy_box_shadow(lp, inp.rect, inp.params.x, inp.params.y) * cm;\n"
  "  } else if (kind >= 1.5) {\n" /* Kind 2: Glyph */
  "    float2 tuv = inp.texuv;\n"
  "    if ((flags & 4) != 0) {\n"
  "      float2 loc = (lp - inp.rect.xy) / max(inp.rect.zw, float2(1.0, 1.0));\n"
  "      if (loc.x < 0.0 || loc.x > 1.0 || loc.y < 0.0 || loc.y > 1.0) discard;\n"
  "      tuv = lerp(inp.uv.xy, inp.uv.zw, loc);\n"
  "    }\n"
  "    cov = u_atlas.Sample(u_sampler, tuv) * cm;\n"
  "  } else {\n" /* Kind 0/1: Fill / Stroke (solid or 2-stop linear/radial gradient) */
  "    float d = kgy_rbox_sdf(lp, inp.rect, inp.params.x);\n"
  "    if (kind < 0.5) {\n"
  "      cov = ((inp.params.x <= 0.01 && (flags & 4) == 0) ? 1.0 : clamp(0.5 - d, 0.0, 1.0)) * cm;\n"
  "    } else {\n"
  "      float sw = inp.params.y;\n"
  "      float outer = clamp(0.5 - d, 0.0, 1.0);\n"
  "      float inner = clamp(d + sw + 0.5, 0.0, 1.0);\n"
  "      cov = min(outer, inner) * cm;\n"
  "    }\n"
  "    if (inp.uv.w > 0.5) {\n"
  "      float2 loc = (lp - inp.rect.xy) / max(inp.rect.zw, float2(1.0, 1.0));\n"
  "      float t = 0.0;\n"
  "      if (inp.uv.w < 1.5) {\n"
  "        float2 gdir = float2(cos(inp.uv.z), sin(inp.uv.z));\n"
  "        t = saturate(dot(loc - float2(0.5, 0.5), gdir) + 0.5);\n"
  "      } else {\n"
  "        t = saturate(length((loc - float2(0.5, 0.5)) * 2.0));\n"
  "      }\n"
  "      use_col = lerp(inp.color, inp.aux, t);\n"
  "    }\n"
  "  }\n"
  "  float a = use_col.a * cov;\n"
  "  if (a <= 0.001) discard;\n"
  "  return float4(use_col.rgb * a, a);\n"
  "}\n";

static void kgy_d3d11_release_offscreen(KgyD3D11Backend *d) {
  if (!d) return;
  if (d->content_rtv) { ID3D11RenderTargetView_Release(d->content_rtv); d->content_rtv = NULL; }
  if (d->content_srv) { ID3D11ShaderResourceView_Release(d->content_srv); d->content_srv = NULL; }
  if (d->content_tex) { ID3D11Texture2D_Release(d->content_tex); d->content_tex = NULL; }
  if (d->kawase_b_rtv) { ID3D11RenderTargetView_Release(d->kawase_b_rtv); d->kawase_b_rtv = NULL; }
  if (d->kawase_b_srv) { ID3D11ShaderResourceView_Release(d->kawase_b_srv); d->kawase_b_srv = NULL; }
  if (d->kawase_b_tex) { ID3D11Texture2D_Release(d->kawase_b_tex); d->kawase_b_tex = NULL; }
  if (d->kawase_a_rtv) { ID3D11RenderTargetView_Release(d->kawase_a_rtv); d->kawase_a_rtv = NULL; }
  if (d->kawase_a_srv) { ID3D11ShaderResourceView_Release(d->kawase_a_srv); d->kawase_a_srv = NULL; }
  if (d->kawase_a_tex) { ID3D11Texture2D_Release(d->kawase_a_tex); d->kawase_a_tex = NULL; }
  if (d->raw_srv) { ID3D11ShaderResourceView_Release(d->raw_srv); d->raw_srv = NULL; }
  if (d->raw_tex) { ID3D11Texture2D_Release(d->raw_tex); d->raw_tex = NULL; }
  if (d->staging_tex) { ID3D11Texture2D_Release(d->staging_tex); d->staging_tex = NULL; }
  d->staging_w = 0;
  d->staging_h = 0;
  d->off_w = 0;
  d->off_h = 0;
}

static int kgy_d3d11_create_rt_tex(
  KgyD3D11Backend *d,
  int32_t w,
  int32_t h,
  int need_rtv,
  ID3D11Texture2D **out_tex,
  ID3D11ShaderResourceView **out_srv,
  ID3D11RenderTargetView **out_rtv
) {
  D3D11_TEXTURE2D_DESC td;
  memset(&td, 0, sizeof(td));
  td.Width = (UINT)(w > 0 ? w : 1);
  td.Height = (UINT)(h > 0 ? h : 1);
  td.MipLevels = 1;
  td.ArraySize = 1;
  td.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
  td.SampleDesc.Count = 1;
  td.Usage = D3D11_USAGE_DEFAULT;
  td.BindFlags = D3D11_BIND_SHADER_RESOURCE | (need_rtv ? D3D11_BIND_RENDER_TARGET : 0U);
  if (FAILED(ID3D11Device_CreateTexture2D(d->device, &td, NULL, out_tex)) || !*out_tex) return 0;
  if (FAILED(ID3D11Device_CreateShaderResourceView(d->device, (ID3D11Resource *)*out_tex, NULL, out_srv)) || !*out_srv) return 0;
  if (need_rtv && out_rtv) {
    if (FAILED(ID3D11Device_CreateRenderTargetView(d->device, (ID3D11Resource *)*out_tex, NULL, out_rtv)) || !*out_rtv) return 0;
  }
  return 1;
}

static int kgy_d3d11_ensure_offscreen(KgyD3D11Backend *d, int32_t w, int32_t h) {
  if (d->off_w == w && d->off_h == h && d->raw_srv && d->kawase_a_rtv && d->kawase_b_rtv && d->content_rtv) {
    return 1;
  }
  kgy_d3d11_release_offscreen(d);
  int32_t hw = w > 1 ? (w / 2) : 1;
  int32_t hh = h > 1 ? (h / 2) : 1;
  int32_t qw = hw > 1 ? (hw / 2) : 1;
  int32_t qh = hh > 1 ? (hh / 2) : 1;
  if (!kgy_d3d11_create_rt_tex(d, w, h, 0, &d->raw_tex, &d->raw_srv, NULL) ||
      !kgy_d3d11_create_rt_tex(d, hw, hh, 1, &d->kawase_a_tex, &d->kawase_a_srv, &d->kawase_a_rtv) ||
      !kgy_d3d11_create_rt_tex(d, qw, qh, 1, &d->kawase_b_tex, &d->kawase_b_srv, &d->kawase_b_rtv) ||
      !kgy_d3d11_create_rt_tex(d, w, h, 1, &d->content_tex, &d->content_srv, &d->content_rtv)) {
    kgy_d3d11_release_offscreen(d);
    return 0;
  }
  d->off_w = w;
  d->off_h = h;
  return 1;
}

void kgy_d3d11_destroy(KgyD3D11Backend *d) {
  if (!d) return;
  if (d->ctx) {
    ID3D11DeviceContext_ClearState(d->ctx);
    ID3D11DeviceContext_Flush(d->ctx);
  }
  kgy_d3d11_release_offscreen(d);
  if (d->cb_kawase) ID3D11Buffer_Release(d->cb_kawase);
  if (d->kawase_up_ps) ID3D11PixelShader_Release(d->kawase_up_ps);
  if (d->kawase_down_ps) ID3D11PixelShader_Release(d->kawase_down_ps);
  if (d->kawase_vs) ID3D11VertexShader_Release(d->kawase_vs);
  if (d->blend_additive) ID3D11BlendState_Release(d->blend_additive);
  for (int32_t s = 0; s < KGY_MAX_STREAM_SURFACES; s++) {
    if (d->streams[s].srv) ID3D11ShaderResourceView_Release(d->streams[s].srv);
    if (d->streams[s].tex) ID3D11Texture2D_Release(d->streams[s].tex);
  }
  for (int32_t e = 0; e < KGY_MAX_CUSTOM_EFFECTS; e++) {
    if (d->custom_effects[e].ps) ID3D11PixelShader_Release(d->custom_effects[e].ps);
    if (d->custom_effects[e].update_ps) ID3D11PixelShader_Release(d->custom_effects[e].update_ps);
  }
  for (int32_t t = 0; t < KGY_MAX_CUSTOM_TEXTURES; t++) {
    if (d->custom_textures[t].srv) ID3D11ShaderResourceView_Release(d->custom_textures[t].srv);
    if (d->custom_textures[t].tex) ID3D11Texture2D_Release(d->custom_textures[t].tex);
  }
  for (int32_t h = 0; h < KGY_MAX_HISTORY_SLOTS; h++) {
    for (int b = 0; b < 2; b++) {
      if (d->history_slots[h].rtv[b]) ID3D11RenderTargetView_Release(d->history_slots[h].rtv[b]);
      if (d->history_slots[h].srv[b]) ID3D11ShaderResourceView_Release(d->history_slots[h].srv[b]);
      if (d->history_slots[h].tex[b]) ID3D11Texture2D_Release(d->history_slots[h].tex[b]);
    }
  }
  if (d->fallback_tex_srv) ID3D11ShaderResourceView_Release(d->fallback_tex_srv);
  if (d->fallback_tex) ID3D11Texture2D_Release(d->fallback_tex);
  if (d->cb_effect_quad) ID3D11Buffer_Release(d->cb_effect_quad);
  if (d->cb_effect) ID3D11Buffer_Release(d->cb_effect);
  if (d->effect_vs) ID3D11VertexShader_Release(d->effect_vs);
  if (d->blend_straight) ID3D11BlendState_Release(d->blend_straight);
  if (d->repeat_sampler) ID3D11SamplerState_Release(d->repeat_sampler);
  if (d->rgba_srv) ID3D11ShaderResourceView_Release(d->rgba_srv);
  if (d->rgba_tex) ID3D11Texture2D_Release(d->rgba_tex);
  if (d->atlas_srv) ID3D11ShaderResourceView_Release(d->atlas_srv);
  if (d->atlas_tex) ID3D11Texture2D_Release(d->atlas_tex);
  if (d->point_sampler) ID3D11SamplerState_Release(d->point_sampler);
  if (d->rgba_sampler) ID3D11SamplerState_Release(d->rgba_sampler);
  if (d->sampler) ID3D11SamplerState_Release(d->sampler);
  if (d->rast_state) ID3D11RasterizerState_Release(d->rast_state);
  if (d->blend_state) ID3D11BlendState_Release(d->blend_state);
  if (d->instance_vb) ID3D11Buffer_Release(d->instance_vb);
  if (d->cb_viewport) ID3D11Buffer_Release(d->cb_viewport);
  if (d->layout) ID3D11InputLayout_Release(d->layout);
  if (d->ps) ID3D11PixelShader_Release(d->ps);
  if (d->vs) ID3D11VertexShader_Release(d->vs);
  if (d->rtv) ID3D11RenderTargetView_Release(d->rtv);
  if (d->swapchain) IDXGISwapChain_Release(d->swapchain);
  if (d->ctx) ID3D11DeviceContext_Release(d->ctx);
  if (d->device) ID3D11Device_Release(d->device);
  if (d->compiler_mod) FreeLibrary(d->compiler_mod);
  if (d->d3d11_mod) FreeLibrary(d->d3d11_mod);
  free(d);
}

static int kgy_d3d11_create_rtv(KgyD3D11Backend *d) {
  if (d->rtv) {
    ID3D11RenderTargetView_Release(d->rtv);
    d->rtv = NULL;
  }
  ID3D11Texture2D *backbuf = NULL;
  HRESULT hr = IDXGISwapChain_GetBuffer(d->swapchain, 0, &KGY_IID_ID3D11Texture2D, (void **)&backbuf);
  if (FAILED(hr) || !backbuf) return 0;
  hr = ID3D11Device_CreateRenderTargetView(d->device, (ID3D11Resource *)backbuf, NULL, &d->rtv);
  ID3D11Texture2D_Release(backbuf);
  return SUCCEEDED(hr) && d->rtv != NULL;
}

int32_t kgy_d3d11_atlas_reset(KgyD3D11Backend *d, int32_t w, int32_t h) {
  if (!d || !d->device || !d->ctx || w <= 0 || h <= 0) return 0;
  if (d->atlas_srv) {
    ID3D11ShaderResourceView_Release(d->atlas_srv);
    d->atlas_srv = NULL;
  }
  if (d->atlas_tex) {
    ID3D11Texture2D_Release(d->atlas_tex);
    d->atlas_tex = NULL;
  }
  D3D11_TEXTURE2D_DESC td;
  memset(&td, 0, sizeof(td));
  td.Width = (UINT)w;
  td.Height = (UINT)h;
  td.MipLevels = 1;
  td.ArraySize = 1;
  td.Format = DXGI_FORMAT_R8_UNORM;
  td.SampleDesc.Count = 1;
  td.Usage = D3D11_USAGE_DEFAULT;
  td.BindFlags = D3D11_BIND_SHADER_RESOURCE | D3D11_BIND_RENDER_TARGET;
  HRESULT hr = ID3D11Device_CreateTexture2D(d->device, &td, NULL, &d->atlas_tex);
  if (FAILED(hr) || !d->atlas_tex) return 0;

  ID3D11RenderTargetView *clear_rtv = NULL;
  if (SUCCEEDED(ID3D11Device_CreateRenderTargetView(d->device, (ID3D11Resource *)d->atlas_tex, NULL, &clear_rtv)) && clear_rtv) {
    float zero_col[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
    ID3D11DeviceContext_ClearRenderTargetView(d->ctx, clear_rtv, zero_col);
    ID3D11RenderTargetView_Release(clear_rtv);
  }

  D3D11_SHADER_RESOURCE_VIEW_DESC srvd;
  memset(&srvd, 0, sizeof(srvd));
  srvd.Format = DXGI_FORMAT_R8_UNORM;
  srvd.ViewDimension = D3D11_SRV_DIMENSION_TEXTURE2D;
  srvd.Texture2D.MipLevels = 1;
  hr = ID3D11Device_CreateShaderResourceView(d->device, (ID3D11Resource *)d->atlas_tex, &srvd, &d->atlas_srv);
  if (FAILED(hr) || !d->atlas_srv) return 0;
  d->atlas_w = w;
  d->atlas_h = h;
  return 1;
}

int32_t kgy_d3d11_atlas_upload(
  KgyD3D11Backend *d,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *alpha
) {
  if (!d || !d->ctx || !d->atlas_tex || !alpha || w <= 0 || h <= 0) return 0;
  if (x < 0 || y < 0 || x + w > d->atlas_w || y + h > d->atlas_h) return 0;
  D3D11_BOX box;
  box.left = (UINT)x;
  box.top = (UINT)y;
  box.front = 0;
  box.right = (UINT)(x + w);
  box.bottom = (UINT)(y + h);
  box.back = 1;
  ID3D11DeviceContext_UpdateSubresource(d->ctx, (ID3D11Resource *)d->atlas_tex, 0, &box, alpha, (UINT)w, 0);
  return 1;
}

int32_t kgy_d3d11_rgba_atlas_reset(KgyD3D11Backend *d, int32_t w, int32_t h) {
  if (!d || !d->device || !d->ctx || w <= 0 || h <= 0) return 0;
  if (d->rgba_srv) {
    ID3D11ShaderResourceView_Release(d->rgba_srv);
    d->rgba_srv = NULL;
  }
  if (d->rgba_tex) {
    ID3D11Texture2D_Release(d->rgba_tex);
    d->rgba_tex = NULL;
  }
  D3D11_TEXTURE2D_DESC td;
  memset(&td, 0, sizeof(td));
  td.Width = (UINT)w;
  td.Height = (UINT)h;
  td.MipLevels = 1;
  td.ArraySize = 1;
  td.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
  td.SampleDesc.Count = 1;
  td.Usage = D3D11_USAGE_DEFAULT;
  td.BindFlags = D3D11_BIND_SHADER_RESOURCE | D3D11_BIND_RENDER_TARGET;
  HRESULT hr = ID3D11Device_CreateTexture2D(d->device, &td, NULL, &d->rgba_tex);
  if (FAILED(hr) || !d->rgba_tex) return 0;

  ID3D11RenderTargetView *clear_rtv = NULL;
  if (SUCCEEDED(ID3D11Device_CreateRenderTargetView(d->device, (ID3D11Resource *)d->rgba_tex, NULL, &clear_rtv)) && clear_rtv) {
    float zero_col[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
    ID3D11DeviceContext_ClearRenderTargetView(d->ctx, clear_rtv, zero_col);
    ID3D11RenderTargetView_Release(clear_rtv);
  }

  D3D11_SHADER_RESOURCE_VIEW_DESC srvd;
  memset(&srvd, 0, sizeof(srvd));
  srvd.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
  srvd.ViewDimension = D3D11_SRV_DIMENSION_TEXTURE2D;
  srvd.Texture2D.MipLevels = 1;
  hr = ID3D11Device_CreateShaderResourceView(d->device, (ID3D11Resource *)d->rgba_tex, &srvd, &d->rgba_srv);
  if (FAILED(hr) || !d->rgba_srv) return 0;
  d->rgba_w = w;
  d->rgba_h = h;
  return 1;
}

int32_t kgy_d3d11_rgba_atlas_upload(
  KgyD3D11Backend *d,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *rgba
) {
  if (!d || !d->ctx || !d->rgba_tex || !rgba || w <= 0 || h <= 0) return 0;
  if (x < 0 || y < 0 || x + w > d->rgba_w || y + h > d->rgba_h) return 0;
  D3D11_BOX box;
  box.left = (UINT)x;
  box.top = (UINT)y;
  box.front = 0;
  box.right = (UINT)(x + w);
  box.bottom = (UINT)(y + h);
  box.back = 1;
  ID3D11DeviceContext_UpdateSubresource(d->ctx, (ID3D11Resource *)d->rgba_tex, 0, &box, rgba, (UINT)(w * 4), 0);
  return 1;
}

int kgy_d3d11_try_init(KgyNativeWindow *win, char *err_out, size_t err_cap) {
  if (!win || !win->hwnd) {
    kgy_copy_str(err_out, err_cap, "no Win32 HWND");
    return 0;
  }
  HMODULE d3d11_mod = LoadLibraryW(L"d3d11.dll");
  if (!d3d11_mod) {
    kgy_copy_str(err_out, err_cap, "d3d11.dll unavailable");
    return 0;
  }
  KgyD3D11CreateDeviceFn create_dev_fn =
    (KgyD3D11CreateDeviceFn)(void *)GetProcAddress(d3d11_mod, "D3D11CreateDevice");
  KgyD3D11CreateDeviceAndSwapChainFn create_fn =
    (KgyD3D11CreateDeviceAndSwapChainFn)(void *)GetProcAddress(d3d11_mod, "D3D11CreateDeviceAndSwapChain");
  if (!create_fn) {
    FreeLibrary(d3d11_mod);
    kgy_copy_str(err_out, err_cap, "D3D11CreateDeviceAndSwapChain missing");
    return 0;
  }
  HMODULE comp_mod = LoadLibraryW(L"d3dcompiler_47.dll");
  if (!comp_mod) comp_mod = LoadLibraryW(L"d3dcompiler_43.dll");
  if (!comp_mod) {
    FreeLibrary(d3d11_mod);
    kgy_copy_str(err_out, err_cap, "d3dcompiler_47.dll unavailable");
    return 0;
  }
  KgyD3DCompileFn compile_fn = (KgyD3DCompileFn)(void *)GetProcAddress(comp_mod, "D3DCompile");
  if (!compile_fn) {
    FreeLibrary(comp_mod);
    FreeLibrary(d3d11_mod);
    kgy_copy_str(err_out, err_cap, "D3DCompile missing");
    return 0;
  }

  KgyD3D11Backend *d = (KgyD3D11Backend *)calloc(1, sizeof(KgyD3D11Backend));
  if (!d) {
    FreeLibrary(comp_mod);
    FreeLibrary(d3d11_mod);
    kgy_copy_str(err_out, err_cap, "out of memory");
    return 0;
  }
  d->d3d11_mod = d3d11_mod;
  d->compiler_mod = comp_mod;
  d->compile_fn = compile_fn;

  int32_t w = win->width > 0 ? win->width : 1;
  int32_t h = win->height > 0 ? win->height : 1;

  static const D3D_FEATURE_LEVEL levels[3] = {
    D3D_FEATURE_LEVEL_11_0,
    D3D_FEATURE_LEVEL_10_1,
    D3D_FEATURE_LEVEL_10_0
  };
  D3D_FEATURE_LEVEL chosen = D3D_FEATURE_LEVEL_10_0;
  HRESULT hr = E_FAIL;

  /* Prefer modern DXGI 1.2+ Flip-Model swapchain (DXGI_SWAP_EFFECT_FLIP_DISCARD, triple buffered,
     with DXGI_SWAP_CHAIN_FLAG_ALLOW_TEARING when supported) for zero-copy DWM presentation
     and high-FPS / low-jitter 4K performance. Fall back cleanly to legacy DISCARD on older OS. */
  if (create_dev_fn) {
    hr = create_dev_fn(
      NULL,
      D3D_DRIVER_TYPE_HARDWARE,
      NULL,
      0,
      levels,
      3,
      D3D11_SDK_VERSION,
      &d->device,
      &chosen,
      &d->ctx
    );
    if (SUCCEEDED(hr) && d->device && d->ctx) {
      IDXGIDevice *dxgi_dev0 = NULL;
      if (SUCCEEDED(ID3D11Device_QueryInterface(d->device, &KGY_IID_IDXGIDevice, (void **)&dxgi_dev0)) && dxgi_dev0) {
        IDXGIAdapter *adapter0 = NULL;
        if (SUCCEEDED(IDXGIDevice_GetAdapter(dxgi_dev0, &adapter0)) && adapter0) {
          IDXGIFactory2 *factory2 = NULL;
          if (SUCCEEDED(IDXGIAdapter_GetParent(adapter0, &KGY_IID_IDXGIFactory2, (void **)&factory2)) && factory2) {
            IDXGIFactory5 *factory5 = NULL;
            BOOL tearing_supported = FALSE;
            if (SUCCEEDED(IDXGIFactory2_QueryInterface(factory2, &KGY_IID_IDXGIFactory5, (void **)&factory5)) && factory5) {
              if (SUCCEEDED(IDXGIFactory5_CheckFeatureSupport(factory5, DXGI_FEATURE_PRESENT_ALLOW_TEARING, &tearing_supported, sizeof(tearing_supported))) && tearing_supported) {
                d->allow_tearing = 1;
              }
              IDXGIFactory5_Release(factory5);
            }
            DXGI_SWAP_CHAIN_DESC1 scd1;
            memset(&scd1, 0, sizeof(scd1));
            scd1.Width = (UINT)w;
            scd1.Height = (UINT)h;
            scd1.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
            scd1.SampleDesc.Count = 1;
            scd1.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
            scd1.BufferCount = 3;
            scd1.Scaling = DXGI_SCALING_STRETCH;
            scd1.SwapEffect = DXGI_SWAP_EFFECT_FLIP_DISCARD;
            scd1.AlphaMode = DXGI_ALPHA_MODE_IGNORE;
            scd1.Flags = d->allow_tearing ? DXGI_SWAP_CHAIN_FLAG_ALLOW_TEARING : 0U;

            IDXGISwapChain1 *sc1 = NULL;
            HRESULT hr_sc = IDXGIFactory2_CreateSwapChainForHwnd(factory2, (IUnknown *)d->device, win->hwnd, &scd1, NULL, NULL, &sc1);
            if (FAILED(hr_sc) && d->allow_tearing) {
              d->allow_tearing = 0;
              scd1.Flags = 0U;
              hr_sc = IDXGIFactory2_CreateSwapChainForHwnd(factory2, (IUnknown *)d->device, win->hwnd, &scd1, NULL, NULL, &sc1);
            }
            if (SUCCEEDED(hr_sc) && sc1) {
              IDXGIFactory2_MakeWindowAssociation(factory2, win->hwnd, DXGI_MWA_NO_ALT_ENTER);
              if (SUCCEEDED(IDXGISwapChain1_QueryInterface(sc1, &KGY_IID_IDXGISwapChain, (void **)&d->swapchain)) && d->swapchain) {
                d->flip_model = 1;
                d->swapchain_flags = scd1.Flags;
              }
              IDXGISwapChain1_Release(sc1);
            }
            IDXGIFactory2_Release(factory2);
          }
          IDXGIAdapter_Release(adapter0);
        }
        IDXGIDevice_Release(dxgi_dev0);
      }
      if (!d->swapchain) {
        ID3D11DeviceContext_Release(d->ctx);
        ID3D11Device_Release(d->device);
        d->ctx = NULL;
        d->device = NULL;
        d->allow_tearing = 0;
        d->flip_model = 0;
        d->swapchain_flags = 0U;
      }
    }
  }

  if (!d->swapchain) {
    DXGI_SWAP_CHAIN_DESC scd;
    memset(&scd, 0, sizeof(scd));
    scd.BufferCount = 2;
    scd.BufferDesc.Width = (UINT)w;
    scd.BufferDesc.Height = (UINT)h;
    scd.BufferDesc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    scd.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
    scd.OutputWindow = win->hwnd;
    scd.SampleDesc.Count = 1;
    scd.Windowed = TRUE;
    scd.SwapEffect = DXGI_SWAP_EFFECT_DISCARD;
    hr = create_fn(
      NULL,
      D3D_DRIVER_TYPE_HARDWARE,
      NULL,
      0,
      levels,
      3,
      D3D11_SDK_VERSION,
      &scd,
      &d->swapchain,
      &d->device,
      &chosen,
      &d->ctx
    );
  }
  if (FAILED(hr) || !d->device || !d->ctx || !d->swapchain) {
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 hardware device creation failed");
    return 0;
  }

  /* Query GPU adapter name and reject software WARP unless explicitly allowed. */
  char adapter_utf8[192] = "Direct3D 11 Hardware GPU";
  IDXGIDevice *dxgi_dev = NULL;
  if (SUCCEEDED(ID3D11Device_QueryInterface(d->device, &KGY_IID_IDXGIDevice, (void **)&dxgi_dev)) && dxgi_dev) {
    IDXGIAdapter *adapter = NULL;
    if (SUCCEEDED(IDXGIDevice_GetAdapter(dxgi_dev, &adapter)) && adapter) {
      DXGI_ADAPTER_DESC adesc;
      memset(&adesc, 0, sizeof(adesc));
      if (SUCCEEDED(IDXGIAdapter_GetDesc(adapter, &adesc))) {
        int n = WideCharToMultiByte(CP_UTF8, 0, adesc.Description, -1, adapter_utf8, (int)sizeof(adapter_utf8), NULL, NULL);
        if (n <= 0) kgy_copy_str(adapter_utf8, sizeof(adapter_utf8), "Direct3D 11 Hardware GPU");
      }
      IDXGIAdapter_Release(adapter);
    }
    IDXGIDevice_Release(dxgi_dev);
  }
  if (!kgy_allow_software_gpu() && kgy_is_software_gl_renderer(adapter_utf8)) {
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 resolved only to Microsoft Basic Render Driver");
    return 0;
  }

  d->swap_w = w;
  d->swap_h = h;
  if (!kgy_d3d11_create_rtv(d)) {
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 render target view failed");
    return 0;
  }

  ID3DBlob *vs_blob = NULL;
  ID3DBlob *ps_blob = NULL;
  ID3DBlob *err_blob = NULL;
  hr = compile_fn(KGY_HLSL_SRC, strlen(KGY_HLSL_SRC), "kaguya_2d.hlsl", NULL, NULL, "vs_main", "vs_4_0", 0, 0, &vs_blob, &err_blob);
  if (err_blob) { ID3D10Blob_Release(err_blob); err_blob = NULL; }
  if (FAILED(hr) || !vs_blob) {
    if (vs_blob) ID3D10Blob_Release(vs_blob);
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 vertex shader compilation failed");
    return 0;
  }
  hr = compile_fn(KGY_HLSL_SRC, strlen(KGY_HLSL_SRC), "kaguya_2d.hlsl", NULL, NULL, "ps_main", "ps_4_0", 0, 0, &ps_blob, &err_blob);
  if (err_blob) { ID3D10Blob_Release(err_blob); err_blob = NULL; }
  if (FAILED(hr) || !ps_blob) {
    ID3D10Blob_Release(vs_blob);
    if (ps_blob) ID3D10Blob_Release(ps_blob);
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 pixel shader compilation failed");
    return 0;
  }

  hr = ID3D11Device_CreateVertexShader(
    d->device,
    ID3D10Blob_GetBufferPointer(vs_blob),
    ID3D10Blob_GetBufferSize(vs_blob),
    NULL,
    &d->vs
  );
  HRESULT hr_ps = ID3D11Device_CreatePixelShader(
    d->device,
    ID3D10Blob_GetBufferPointer(ps_blob),
    ID3D10Blob_GetBufferSize(ps_blob),
    NULL,
    &d->ps
  );
  ID3D10Blob_Release(ps_blob);
  if (FAILED(hr) || FAILED(hr_ps)) {
    ID3D10Blob_Release(vs_blob);
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 shader object creation failed");
    return 0;
  }

  D3D11_INPUT_ELEMENT_DESC elems[6] = {
    { "TEXCOORD", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 0,  D3D11_INPUT_PER_INSTANCE_DATA, 1 },
    { "TEXCOORD", 1, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 16, D3D11_INPUT_PER_INSTANCE_DATA, 1 },
    { "TEXCOORD", 2, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 32, D3D11_INPUT_PER_INSTANCE_DATA, 1 },
    { "TEXCOORD", 3, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 48, D3D11_INPUT_PER_INSTANCE_DATA, 1 },
    { "TEXCOORD", 4, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 64, D3D11_INPUT_PER_INSTANCE_DATA, 1 },
    { "TEXCOORD", 5, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 80, D3D11_INPUT_PER_INSTANCE_DATA, 1 },
  };
  hr = ID3D11Device_CreateInputLayout(
    d->device,
    elems,
    6,
    ID3D10Blob_GetBufferPointer(vs_blob),
    ID3D10Blob_GetBufferSize(vs_blob),
    &d->layout
  );
  ID3D10Blob_Release(vs_blob);
  if (FAILED(hr) || !d->layout) {
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 input layout creation failed");
    return 0;
  }

  /* Compile Dual Kawase Blur shaders (used lazily only when BackdropBlur/Frost/Jelly present). */
  ID3DBlob *kvs_blob = NULL, *kdown_blob = NULL, *kup_blob = NULL;
  if (SUCCEEDED(compile_fn(KGY_KAWASE_HLSL_SRC, strlen(KGY_KAWASE_HLSL_SRC), "kaguya_kawase.hlsl", NULL, NULL, "vs_kawase", "vs_4_0", 0, 0, &kvs_blob, &err_blob))) {
    if (err_blob) { ID3D10Blob_Release(err_blob); err_blob = NULL; }
    (void)ID3D11Device_CreateVertexShader(d->device, ID3D10Blob_GetBufferPointer(kvs_blob), ID3D10Blob_GetBufferSize(kvs_blob), NULL, &d->kawase_vs);
    ID3D10Blob_Release(kvs_blob);
  } else if (err_blob) { ID3D10Blob_Release(err_blob); err_blob = NULL; }
  if (SUCCEEDED(compile_fn(KGY_KAWASE_HLSL_SRC, strlen(KGY_KAWASE_HLSL_SRC), "kaguya_kawase.hlsl", NULL, NULL, "ps_kawase_down", "ps_4_0", 0, 0, &kdown_blob, &err_blob))) {
    if (err_blob) { ID3D10Blob_Release(err_blob); err_blob = NULL; }
    (void)ID3D11Device_CreatePixelShader(d->device, ID3D10Blob_GetBufferPointer(kdown_blob), ID3D10Blob_GetBufferSize(kdown_blob), NULL, &d->kawase_down_ps);
    ID3D10Blob_Release(kdown_blob);
  } else if (err_blob) { ID3D10Blob_Release(err_blob); err_blob = NULL; }
  if (SUCCEEDED(compile_fn(KGY_KAWASE_HLSL_SRC, strlen(KGY_KAWASE_HLSL_SRC), "kaguya_kawase.hlsl", NULL, NULL, "ps_kawase_up", "ps_4_0", 0, 0, &kup_blob, &err_blob))) {
    if (err_blob) { ID3D10Blob_Release(err_blob); err_blob = NULL; }
    (void)ID3D11Device_CreatePixelShader(d->device, ID3D10Blob_GetBufferPointer(kup_blob), ID3D10Blob_GetBufferSize(kup_blob), NULL, &d->kawase_up_ps);
    ID3D10Blob_Release(kup_blob);
  } else if (err_blob) { ID3D10Blob_Release(err_blob); err_blob = NULL; }

  D3D11_BUFFER_DESC cbd;
  memset(&cbd, 0, sizeof(cbd));
  cbd.ByteWidth = 16;
  cbd.Usage = D3D11_USAGE_DYNAMIC;
  cbd.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
  cbd.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
  if (FAILED(ID3D11Device_CreateBuffer(d->device, &cbd, NULL, &d->cb_viewport))) {
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 constant buffer failed");
    return 0;
  }
  (void)ID3D11Device_CreateBuffer(d->device, &cbd, NULL, &d->cb_kawase);

  d->instance_vb_cap = KGY_GPU_QUAD_STRIDE * 256;
  D3D11_BUFFER_DESC vbd;
  memset(&vbd, 0, sizeof(vbd));
  vbd.ByteWidth = (UINT)d->instance_vb_cap;
  vbd.Usage = D3D11_USAGE_DYNAMIC;
  vbd.BindFlags = D3D11_BIND_VERTEX_BUFFER;
  vbd.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
  if (FAILED(ID3D11Device_CreateBuffer(d->device, &vbd, NULL, &d->instance_vb))) {
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 instance buffer failed");
    return 0;
  }

  D3D11_BLEND_DESC bd;
  memset(&bd, 0, sizeof(bd));
  /* Unified premultiplied alpha blending (ONE, INV_SRC_ALPHA) per ADR-007. */
  bd.RenderTarget[0].BlendEnable = TRUE;
  bd.RenderTarget[0].SrcBlend = D3D11_BLEND_ONE;
  bd.RenderTarget[0].DestBlend = D3D11_BLEND_INV_SRC_ALPHA;
  bd.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
  bd.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ONE;
  bd.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
  bd.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
  bd.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
  if (FAILED(ID3D11Device_CreateBlendState(d->device, &bd, &d->blend_state))) {
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 blend state failed");
    return 0;
  }
  D3D11_BLEND_DESC bda = bd;
  bda.RenderTarget[0].DestBlend = D3D11_BLEND_ONE;
  bda.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_ONE;
  (void)ID3D11Device_CreateBlendState(d->device, &bda, &d->blend_additive);

  D3D11_RASTERIZER_DESC rd;
  memset(&rd, 0, sizeof(rd));
  rd.FillMode = D3D11_FILL_SOLID;
  rd.CullMode = D3D11_CULL_NONE;
  rd.DepthClipEnable = TRUE;
  rd.ScissorEnable = TRUE;
  if (FAILED(ID3D11Device_CreateRasterizerState(d->device, &rd, &d->rast_state))) {
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 rasterizer state failed");
    return 0;
  }

  D3D11_SAMPLER_DESC sd;
  memset(&sd, 0, sizeof(sd));
  sd.Filter = D3D11_FILTER_MIN_MAG_MIP_LINEAR;
  sd.AddressU = D3D11_TEXTURE_ADDRESS_CLAMP;
  sd.AddressV = D3D11_TEXTURE_ADDRESS_CLAMP;
  sd.AddressW = D3D11_TEXTURE_ADDRESS_CLAMP;
  sd.ComparisonFunc = D3D11_COMPARISON_NEVER;
  sd.MaxLOD = D3D11_FLOAT32_MAX;
  if (FAILED(ID3D11Device_CreateSamplerState(d->device, &sd, &d->sampler))) {
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 sampler state failed");
    return 0;
  }

  D3D11_SAMPLER_DESC lsd;
  memset(&lsd, 0, sizeof(lsd));
  lsd.Filter = D3D11_FILTER_MIN_MAG_MIP_LINEAR;
  lsd.AddressU = D3D11_TEXTURE_ADDRESS_CLAMP;
  lsd.AddressV = D3D11_TEXTURE_ADDRESS_CLAMP;
  lsd.AddressW = D3D11_TEXTURE_ADDRESS_CLAMP;
  lsd.ComparisonFunc = D3D11_COMPARISON_NEVER;
  lsd.MaxLOD = D3D11_FLOAT32_MAX;
  if (FAILED(ID3D11Device_CreateSamplerState(d->device, &lsd, &d->rgba_sampler))) {
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 RGBA linear sampler state failed");
    return 0;
  }
  D3D11_SAMPLER_DESC psd = lsd;
  psd.Filter = D3D11_FILTER_MIN_MAG_MIP_POINT;
  (void)ID3D11Device_CreateSamplerState(d->device, &psd, &d->point_sampler);

  /* Custom fragment shader pipeline resources (Kind 12: DrawCustomEffect) */
  {
    ID3DBlob *evs_blob = NULL;
    if (SUCCEEDED(compile_fn(KGY_EFFECT_VS_HLSL_SRC, strlen(KGY_EFFECT_VS_HLSL_SRC), "kaguya_effect_vs.hlsl", NULL, NULL, "vs_effect", "vs_4_0", 0, 0, &evs_blob, &err_blob))) {
      if (err_blob) { ID3D10Blob_Release(err_blob); err_blob = NULL; }
      (void)ID3D11Device_CreateVertexShader(d->device, ID3D10Blob_GetBufferPointer(evs_blob), ID3D10Blob_GetBufferSize(evs_blob), NULL, &d->effect_vs);
      ID3D10Blob_Release(evs_blob);
    } else if (err_blob) { ID3D10Blob_Release(err_blob); err_blob = NULL; }

    D3D11_BUFFER_DESC ecbd;
    memset(&ecbd, 0, sizeof(ecbd));
    ecbd.ByteWidth = (UINT)sizeof(KgyEffectCBData); /* 192 bytes */
    ecbd.Usage = D3D11_USAGE_DYNAMIC;
    ecbd.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
    ecbd.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
    (void)ID3D11Device_CreateBuffer(d->device, &ecbd, NULL, &d->cb_effect);

    D3D11_BUFFER_DESC qcbd = ecbd;
    qcbd.ByteWidth = (UINT)sizeof(KgyEffectQuadCBData); /* 32 bytes */
    (void)ID3D11Device_CreateBuffer(d->device, &qcbd, NULL, &d->cb_effect_quad);

    D3D11_SAMPLER_DESC rsd = lsd;
    rsd.AddressU = D3D11_TEXTURE_ADDRESS_WRAP;
    rsd.AddressV = D3D11_TEXTURE_ADDRESS_WRAP;
    rsd.AddressW = D3D11_TEXTURE_ADDRESS_WRAP;
    (void)ID3D11Device_CreateSamplerState(d->device, &rsd, &d->repeat_sampler);

    D3D11_BLEND_DESC bds;
    memset(&bds, 0, sizeof(bds));
    bds.RenderTarget[0].BlendEnable = TRUE;
    bds.RenderTarget[0].SrcBlend = D3D11_BLEND_SRC_ALPHA;
    bds.RenderTarget[0].DestBlend = D3D11_BLEND_INV_SRC_ALPHA;
    bds.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
    bds.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ONE;
    bds.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
    bds.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
    bds.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
    (void)ID3D11Device_CreateBlendState(d->device, &bds, &d->blend_straight);

    uint8_t neutral_px[4] = { 128, 128, 128, 255 };
    D3D11_TEXTURE2D_DESC ftd;
    memset(&ftd, 0, sizeof(ftd));
    ftd.Width = 1;
    ftd.Height = 1;
    ftd.MipLevels = 1;
    ftd.ArraySize = 1;
    ftd.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    ftd.SampleDesc.Count = 1;
    ftd.Usage = D3D11_USAGE_IMMUTABLE;
    ftd.BindFlags = D3D11_BIND_SHADER_RESOURCE;
    D3D11_SUBRESOURCE_DATA finit;
    memset(&finit, 0, sizeof(finit));
    finit.pSysMem = neutral_px;
    finit.SysMemPitch = 4;
    if (SUCCEEDED(ID3D11Device_CreateTexture2D(d->device, &ftd, &finit, &d->fallback_tex)) && d->fallback_tex) {
      (void)ID3D11Device_CreateShaderResourceView(d->device, (ID3D11Resource *)d->fallback_tex, NULL, &d->fallback_tex_srv);
    }
  }
  d->device_generation = 1ULL;

  if (!kgy_d3d11_atlas_reset(d, 1, 1)) {
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 initial glyph atlas failed");
    return 0;
  }
  if (!kgy_d3d11_rgba_atlas_reset(d, 1, 1)) {
    kgy_d3d11_destroy(d);
    kgy_copy_str(err_out, err_cap, "D3D11 initial RGBA atlas failed");
    return 0;
  }

  win->gpu.impl = d;
  win->gpu.backend = KGY_RENDER_BACKEND_WIN32_D3D11;
  win->gpu.swap_w = w;
  win->gpu.swap_h = h;
  win->gpu.atlas_w = 1;
  win->gpu.atlas_h = 1;
  win->gpu.rgba_atlas_w = 1;
  win->gpu.rgba_atlas_h = 1;
  kgy_copy_str(win->gpu.adapter_name, sizeof(win->gpu.adapter_name), adapter_utf8);
  win->gpu.fallback_reason[0] = '\0';
  return 1;
}

int kgy_d3d11_resize(KgyD3D11Backend *d, int32_t w, int32_t h) {
  if (!d || !d->swapchain || w <= 0 || h <= 0) return 0;
  if (d->swap_w == w && d->swap_h == h && d->rtv) return 1;
  ID3D11DeviceContext_OMSetRenderTargets(d->ctx, 0, NULL, NULL);
  kgy_d3d11_release_offscreen(d);
  if (d->rtv) {
    ID3D11RenderTargetView_Release(d->rtv);
    d->rtv = NULL;
  }
  HRESULT hr = IDXGISwapChain_ResizeBuffers(d->swapchain, 0, (UINT)w, (UINT)h, DXGI_FORMAT_UNKNOWN, d->swapchain_flags);
  if (FAILED(hr)) return 0;
  d->swap_w = w;
  d->swap_h = h;
  return kgy_d3d11_create_rtv(d);
}

static void kgy_d3d11_kawase_pass(
  KgyD3D11Backend *d,
  ID3D11ShaderResourceView *src_srv,
  ID3D11RenderTargetView *dst_rtv,
  ID3D11PixelShader *ps,
  int32_t dst_w,
  int32_t dst_h,
  float inv_src_w,
  float inv_src_h,
  float offset,
  const D3D11_RECT *scissor_opt
) {
  ID3D11ShaderResourceView *null_srvs[5] = { NULL, NULL, NULL, NULL, NULL };
  ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 5, null_srvs);
  ID3D11DeviceContext_OMSetRenderTargets(d->ctx, 1, &dst_rtv, NULL);
  D3D11_VIEWPORT kvp = { 0.0f, 0.0f, (float)dst_w, (float)dst_h, 0.0f, 1.0f };
  D3D11_RECT ksc = scissor_opt ? *scissor_opt : (D3D11_RECT){ 0, 0, dst_w, dst_h };
  if (ksc.left < 0) ksc.left = 0;
  if (ksc.top < 0) ksc.top = 0;
  if (ksc.right > dst_w) ksc.right = dst_w;
  if (ksc.bottom > dst_h) ksc.bottom = dst_h;
  if (ksc.right <= ksc.left || ksc.bottom <= ksc.top) return;
  ID3D11DeviceContext_RSSetViewports(d->ctx, 1, &kvp);
  ID3D11DeviceContext_RSSetScissorRects(d->ctx, 1, &ksc);
  D3D11_MAPPED_SUBRESOURCE mapped;
  if (SUCCEEDED(ID3D11DeviceContext_Map(d->ctx, (ID3D11Resource *)d->cb_kawase, 0, D3D11_MAP_WRITE_DISCARD, 0, &mapped))) {
    float step_data[4] = { inv_src_w, inv_src_h, offset, 0.0f };
    memcpy(mapped.pData, step_data, sizeof(step_data));
    ID3D11DeviceContext_Unmap(d->ctx, (ID3D11Resource *)d->cb_kawase, 0);
  }
  ID3D11DeviceContext_IASetInputLayout(d->ctx, NULL);
  ID3D11DeviceContext_VSSetShader(d->ctx, d->kawase_vs, NULL, 0);
  ID3D11DeviceContext_PSSetShader(d->ctx, ps, NULL, 0);
  ID3D11DeviceContext_PSSetConstantBuffers(d->ctx, 0, 1, &d->cb_kawase);
  ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 1, &src_srv);
  ID3D11DeviceContext_PSSetSamplers(d->ctx, 0, 1, &d->rgba_sampler);
  ID3D11DeviceContext_OMSetBlendState(d->ctx, NULL, NULL, 0xFFFFFFFFU);
  ID3D11DeviceContext_Draw(d->ctx, 3, 0);
  ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 5, null_srvs);
}

static void kgy_d3d11_capture_and_blur_rect(
  KgyD3D11Backend *d,
  int32_t phys_w,
  int32_t phys_h,
  float blur_px,
  int32_t quality,
  const D3D11_RECT *roi_opt
) {
  if (quality >= 2 || !d->kawase_vs || !d->kawase_down_ps || !d->kawase_up_ps || !d->cb_kawase) return;
  if (!kgy_d3d11_ensure_offscreen(d, phys_w, phys_h)) return;
  ID3D11ShaderResourceView *null_srvs[5] = { NULL, NULL, NULL, NULL, NULL };
  ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 5, null_srvs);

  float off1 = blur_px * 0.22f;
  if (off1 < 1.0f) off1 = 1.0f;
  if (off1 > 6.0f) off1 = 6.0f;
  int two_level = (quality == 0 && blur_px > 5.0f);
  float off2 = blur_px * 0.28f;
  if (off2 < 1.5f) off2 = 1.5f;
  if (off2 > 8.0f) off2 = 8.0f;

  int32_t bx0 = 0, by0 = 0, bx1 = phys_w, by1 = phys_h;
  if (roi_opt) {
    /* Pad ROI by full causal sample cone radius (refraction + dual-level Kawase), 4px aligned. */
    int32_t pad = (int32_t)(24.0f + off1 * 2.0f + (two_level ? (off2 * 10.0f) : 0.0f) + 8.0f);
    bx0 = ((roi_opt->left - pad) & ~3);
    by0 = ((roi_opt->top - pad) & ~3);
    bx1 = ((roi_opt->right + pad + 3) & ~3);
    by1 = ((roi_opt->bottom + pad + 3) & ~3);
    if (bx0 < 0) bx0 = 0;
    if (by0 < 0) by0 = 0;
    if (bx1 > phys_w) bx1 = phys_w;
    if (by1 > phys_h) by1 = phys_h;
    if (bx1 <= bx0 || by1 <= by0) return;
  }

  ID3D11Texture2D *backbuf = NULL;
  if (SUCCEEDED(IDXGISwapChain_GetBuffer(d->swapchain, 0, &KGY_IID_ID3D11Texture2D, (void **)&backbuf)) && backbuf) {
    if (bx0 == 0 && by0 == 0 && bx1 == phys_w && by1 == phys_h) {
      ID3D11DeviceContext_CopyResource(d->ctx, (ID3D11Resource *)d->raw_tex, (ID3D11Resource *)backbuf);
    } else {
      D3D11_BOX sbox;
      sbox.left = (UINT)bx0;
      sbox.top = (UINT)by0;
      sbox.front = 0;
      sbox.right = (UINT)bx1;
      sbox.bottom = (UINT)by1;
      sbox.back = 1;
      ID3D11DeviceContext_CopySubresourceRegion(
        d->ctx,
        (ID3D11Resource *)d->raw_tex,
        0,
        (UINT)bx0,
        (UINT)by0,
        0,
        (ID3D11Resource *)backbuf,
        0,
        &sbox
      );
    }
    ID3D11Texture2D_Release(backbuf);
  }
  int32_t hw = phys_w > 1 ? (phys_w / 2) : 1;
  int32_t hh = phys_h > 1 ? (phys_h / 2) : 1;
  int32_t qw = hw > 1 ? (hw / 2) : 1;
  int32_t qh = hh > 1 ? (hh / 2) : 1;
  D3D11_RECT half_sc = { bx0 / 2, by0 / 2, (bx1 + 1) / 2, (by1 + 1) / 2 };
  D3D11_RECT qtr_sc = { bx0 / 4, by0 / 4, (bx1 + 3) / 4, (by1 + 3) / 4 };
  /* Downsample 1: full -> half */
  kgy_d3d11_kawase_pass(d, d->raw_srv, d->kawase_a_rtv, d->kawase_down_ps, hw, hh, 1.0f / (float)phys_w, 1.0f / (float)phys_h, off1, &half_sc);
  if (two_level) {
    /* Downsample 2: half -> quarter, then Upsample: quarter -> half */
    kgy_d3d11_kawase_pass(d, d->kawase_a_srv, d->kawase_b_rtv, d->kawase_down_ps, qw, qh, 1.0f / (float)hw, 1.0f / (float)hh, off2, &qtr_sc);
    kgy_d3d11_kawase_pass(d, d->kawase_b_srv, d->kawase_a_rtv, d->kawase_up_ps, hw, hh, 1.0f / (float)qw, 1.0f / (float)qh, off2, &half_sc);
  }
}

static void kgy_d3d11_capture_and_blur(
  KgyD3D11Backend *d,
  int32_t phys_w,
  int32_t phys_h,
  float blur_px,
  int32_t quality
) {
  kgy_d3d11_capture_and_blur_rect(d, phys_w, phys_h, blur_px, quality, NULL);
}

static void kgy_d3d11_bind_main_pipeline(
  KgyD3D11Backend *d,
  ID3D11RenderTargetView *rtv,
  int32_t phys_w,
  int32_t phys_h,
  int additive,
  int bind_effects
) {
  UINT stride = (UINT)KGY_GPU_QUAD_STRIDE;
  UINT offset = 0;
  float blend_factor[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
  D3D11_VIEWPORT vp = { 0.0f, 0.0f, (float)phys_w, (float)phys_h, 0.0f, 1.0f };
  D3D11_RECT full_sc = { 0, 0, phys_w, phys_h };
  ID3D11DeviceContext_OMSetRenderTargets(d->ctx, 1, &rtv, NULL);
  ID3D11DeviceContext_RSSetViewports(d->ctx, 1, &vp);
  ID3D11DeviceContext_RSSetScissorRects(d->ctx, 1, &full_sc);
  ID3D11DeviceContext_IASetInputLayout(d->ctx, d->layout);
  ID3D11DeviceContext_IASetVertexBuffers(d->ctx, 0, 1, &d->instance_vb, &stride, &offset);
  ID3D11DeviceContext_IASetPrimitiveTopology(d->ctx, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
  ID3D11DeviceContext_VSSetShader(d->ctx, d->vs, NULL, 0);
  ID3D11DeviceContext_VSSetConstantBuffers(d->ctx, 0, 1, &d->cb_viewport);
  ID3D11DeviceContext_PSSetShader(d->ctx, d->ps, NULL, 0);
  ID3D11DeviceContext_PSSetConstantBuffers(d->ctx, 0, 1, &d->cb_viewport);
  ID3D11ShaderResourceView *srvs[5] = {
    d->atlas_srv,
    d->rgba_srv,
    bind_effects ? d->raw_srv : NULL,
    bind_effects ? d->kawase_a_srv : NULL,
    bind_effects ? d->content_srv : NULL
  };
  ID3D11SamplerState *samps[2] = { d->sampler, d->rgba_sampler };
  ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 5, srvs);
  ID3D11DeviceContext_PSSetSamplers(d->ctx, 0, 2, samps);
  ID3D11BlendState *bs = (additive && d->blend_additive) ? d->blend_additive : d->blend_state;
  ID3D11DeviceContext_OMSetBlendState(d->ctx, bs, blend_factor, 0xFFFFFFFFU);
  ID3D11DeviceContext_RSSetState(d->ctx, d->rast_state);
}

static int32_t kgy_d3d11_ensure_history_slot(KgyD3D11Backend *d, uint32_t node_id) {
  if (!d || !d->device || !d->ctx || node_id == 0U) return -1;
  int32_t slot = -1;
  for (int32_t i = 0; i < KGY_MAX_HISTORY_SLOTS; i++) {
    if (d->history_slots[i].node_id == node_id) { slot = i; break; }
  }
  if (slot < 0) {
    for (int32_t i = 0; i < KGY_MAX_HISTORY_SLOTS; i++) {
      if (d->history_slots[i].node_id == 0U) { slot = i; break; }
    }
  }
  if (slot < 0) return -1;
  if (d->history_slots[slot].tex[0] && d->history_slots[slot].tex[1]) {
    return slot;
  }
  D3D11_TEXTURE2D_DESC td;
  memset(&td, 0, sizeof(td));
  td.Width = 128;
  td.Height = 4;
  td.MipLevels = 1;
  td.ArraySize = 1;
  td.Format = DXGI_FORMAT_R16G16B16A16_FLOAT;
  td.SampleDesc.Count = 1;
  td.Usage = D3D11_USAGE_DEFAULT;
  td.BindFlags = D3D11_BIND_SHADER_RESOURCE | D3D11_BIND_RENDER_TARGET;
  float zero_col[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
  for (int b = 0; b < 2; b++) {
    if (FAILED(ID3D11Device_CreateTexture2D(d->device, &td, NULL, &d->history_slots[slot].tex[b])) || !d->history_slots[slot].tex[b]) {
      return -1;
    }
    if (FAILED(ID3D11Device_CreateShaderResourceView(d->device, (ID3D11Resource *)d->history_slots[slot].tex[b], NULL, &d->history_slots[slot].srv[b])) || !d->history_slots[slot].srv[b]) {
      return -1;
    }
    if (FAILED(ID3D11Device_CreateRenderTargetView(d->device, (ID3D11Resource *)d->history_slots[slot].tex[b], NULL, &d->history_slots[slot].rtv[b])) || !d->history_slots[slot].rtv[b]) {
      return -1;
    }
    ID3D11DeviceContext_ClearRenderTargetView(d->ctx, d->history_slots[slot].rtv[b], zero_col);
  }
  d->history_slots[slot].node_id = node_id;
  d->history_slots[slot].front_idx = 0;
  return slot;
}

static void kgy_d3d11_upload_effect_cbs(
  KgyD3D11Backend *d,
  const KgyEffectCBData *cb,
  const KgyEffectQuadCBData *qcb
) {
  D3D11_MAPPED_SUBRESOURCE mapped;
  if (SUCCEEDED(ID3D11DeviceContext_Map(d->ctx, (ID3D11Resource *)d->cb_effect, 0, D3D11_MAP_WRITE_DISCARD, 0, &mapped))) {
    memcpy(mapped.pData, cb, sizeof(*cb));
    ID3D11DeviceContext_Unmap(d->ctx, (ID3D11Resource *)d->cb_effect, 0);
  }
  if (SUCCEEDED(ID3D11DeviceContext_Map(d->ctx, (ID3D11Resource *)d->cb_effect_quad, 0, D3D11_MAP_WRITE_DISCARD, 0, &mapped))) {
    memcpy(mapped.pData, qcb, sizeof(*qcb));
    ID3D11DeviceContext_Unmap(d->ctx, (ID3D11Resource *)d->cb_effect_quad, 0);
  }
}

static int32_t kgy_d3d11_draw_pass_damaged(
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
  int32_t effect_quality
) {
  if (!d || !d->ctx || !d->swapchain) return 0;
  if (!kgy_d3d11_resize(d, phys_w, phys_h)) return 0;

  /* Scan once to detect whether multi-pass offscreen effects or additive blending are needed. */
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

  int use_partial = (!has_special && !damage_full && damage_rects && damage_count > 0 && bg_a >= 0.999f);
  int32_t extra_bg = use_partial ? 1 : 0;
  int32_t total_quads = (quad_count > 0 && quad_bytes) ? (quad_count + extra_bg) : extra_bg;

  ID3D11ShaderResourceView *null_srvs[5] = { NULL, NULL, NULL, NULL, NULL };
  ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 5, null_srvs);
  ID3D11DeviceContext_OMSetRenderTargets(d->ctx, 1, &d->rtv, NULL);

  if (!use_partial) {
    float clear_col[4] = { bg_r, bg_g, bg_b, bg_a };
    ID3D11DeviceContext_ClearRenderTargetView(d->ctx, d->rtv, clear_col);
  }

  if (total_quads > 0) {
    int32_t byte_len = total_quads * KGY_GPU_QUAD_STRIDE;
    if (byte_len > d->instance_vb_cap) {
      int32_t new_cap = d->instance_vb_cap > 0 ? d->instance_vb_cap : (KGY_GPU_QUAD_STRIDE * 256);
      while (new_cap < byte_len) new_cap *= 2;
      ID3D11Buffer *next_vb = NULL;
      D3D11_BUFFER_DESC vbd;
      memset(&vbd, 0, sizeof(vbd));
      vbd.ByteWidth = (UINT)new_cap;
      vbd.Usage = D3D11_USAGE_DYNAMIC;
      vbd.BindFlags = D3D11_BIND_VERTEX_BUFFER;
      vbd.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
      if (FAILED(ID3D11Device_CreateBuffer(d->device, &vbd, NULL, &next_vb)) || !next_vb) {
        return 0;
      }
      if (d->instance_vb) ID3D11Buffer_Release(d->instance_vb);
      d->instance_vb = next_vb;
      d->instance_vb_cap = new_cap;
    }

    D3D11_MAPPED_SUBRESOURCE mapped;
    if (d->last_cb_vp_w != phys_w || d->last_cb_vp_h != phys_h || d->last_cb_vp_q != effect_quality) {
      if (FAILED(ID3D11DeviceContext_Map(d->ctx, (ID3D11Resource *)d->cb_viewport, 0, D3D11_MAP_WRITE_DISCARD, 0, &mapped))) {
        return 0;
      }
      float vp_data[4] = { (float)phys_w, (float)phys_h, (float)effect_quality, 0.0f };
      memcpy(mapped.pData, vp_data, sizeof(vp_data));
      ID3D11DeviceContext_Unmap(d->ctx, (ID3D11Resource *)d->cb_viewport, 0);
      d->last_cb_vp_w = phys_w;
      d->last_cb_vp_h = phys_h;
      d->last_cb_vp_q = effect_quality;
    }

    if (FAILED(ID3D11DeviceContext_Map(d->ctx, (ID3D11Resource *)d->instance_vb, 0, D3D11_MAP_WRITE_DISCARD, 0, &mapped))) {
      return 0;
    }
    uint8_t *dst_vb = (uint8_t *)mapped.pData;
    if (use_partial) {
      float bg_quad[24];
      memset(bg_quad, 0, sizeof(bg_quad));
      bg_quad[2] = (float)phys_w; bg_quad[3] = (float)phys_h;
      bg_quad[6] = (float)phys_w; bg_quad[7] = (float)phys_h;
      bg_quad[8] = bg_r; bg_quad[9] = bg_g; bg_quad[10] = bg_b; bg_quad[11] = 1.0f;
      memcpy(dst_vb, bg_quad, KGY_GPU_QUAD_STRIDE);
      dst_vb += KGY_GPU_QUAD_STRIDE;
    }
    if (quad_count > 0 && quad_bytes) {
      memcpy(dst_vb, quad_bytes, (size_t)(quad_count * KGY_GPU_QUAD_STRIDE));
    }
    ID3D11DeviceContext_Unmap(d->ctx, (ID3D11Resource *)d->instance_vb, 0);

    if (!has_special) {
      /* Zero-overhead single-pass fast path (identical throughput to 80B baseline). */
      kgy_d3d11_bind_main_pipeline(d, d->rtv, phys_w, phys_h, 0, 0);
      if (use_partial) {
        for (int32_t i = 0; i < damage_count; i++) {
          D3D11_RECT sc;
          sc.left = damage_rects[i][0];
          sc.top = damage_rects[i][1];
          sc.right = damage_rects[i][0] + damage_rects[i][2];
          sc.bottom = damage_rects[i][1] + damage_rects[i][3];
          if (sc.right <= sc.left || sc.bottom <= sc.top) continue;
          ID3D11DeviceContext_RSSetScissorRects(d->ctx, 1, &sc);
          ID3D11DeviceContext_DrawInstanced(d->ctx, 6, (UINT)total_quads, 0, 0);
        }
      } else {
        ID3D11DeviceContext_DrawInstanced(d->ctx, 6, (UINT)total_quads, 0, 0);
      }
    } else {
      /* Multi-pass walk: splits runs at BackdropEffect, Begin/EndContentCapture, and blend transitions. */
      ID3D11RenderTargetView *cur_rtv = d->rtv;
      int32_t i = 0;
      while (i < quad_count) {
        const uint8_t *qp = quad_bytes + (size_t)i * KGY_GPU_QUAD_STRIDE;
        float k = 0.0f, fl = 0.0f, blur_px = 0.0f;
        memcpy(&blur_px, qp + 68, 4);
        memcpy(&k, qp + 72, 4);
        memcpy(&fl, qp + 76, 4);
        if (k >= 6.5f && k < 7.5f) {
          /* BackdropEffect: localized capture of main RT -> Dual Kawase blur -> draw effect quad */
          float qx = 0.0f, qy = 0.0f, qw = 0.0f, qh = 0.0f;
          float cx = 0.0f, cy = 0.0f, cw = 0.0f, ch = 0.0f;
          memcpy(&qx, qp + 0, 4); memcpy(&qy, qp + 4, 4);
          memcpy(&qw, qp + 8, 4); memcpy(&qh, qp + 12, 4);
          memcpy(&cx, qp + 16, 4); memcpy(&cy, qp + 20, 4);
          memcpy(&cw, qp + 24, 4); memcpy(&ch, qp + 28, 4);
          float rx0 = qx > cx ? qx : cx;
          float ry0 = qy > cy ? qy : cy;
          float rx1 = (qx + qw) < (cx + cw) ? (qx + qw) : (cx + cw);
          float ry1 = (qy + qh) < (cy + ch) ? (qy + qh) : (cy + ch);
          D3D11_RECT roi = { (LONG)rx0, (LONG)ry0, (LONG)(rx1 + 0.999f), (LONG)(ry1 + 0.999f) };
          kgy_d3d11_capture_and_blur_rect(d, phys_w, phys_h, blur_px, effect_quality, &roi);
          kgy_d3d11_bind_main_pipeline(d, cur_rtv, phys_w, phys_h, 0, 1);
          ID3D11DeviceContext_DrawInstanced(d->ctx, 6, 1, 0, (UINT)i);
          ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 5, null_srvs);
          i++;
        } else if (k >= 7.5f && k < 8.5f) {
          /* BeginContentCapture: redirect child rendering into persistent offscreen content_tex */
          if (kgy_d3d11_ensure_offscreen(d, phys_w, phys_h)) {
            float zero_col[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
            ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 5, null_srvs);
            ID3D11DeviceContext_ClearRenderTargetView(d->ctx, d->content_rtv, zero_col);
            cur_rtv = d->content_rtv;
          }
          i++;
        } else if (k >= 8.5f && k < 9.5f) {
          /* EndContentCapture (CRT Glass): switch back to main RT and composite content_tex */
          cur_rtv = d->rtv;
          kgy_d3d11_bind_main_pipeline(d, cur_rtv, phys_w, phys_h, 0, 1);
          ID3D11DeviceContext_DrawInstanced(d->ctx, 6, 1, 0, (UINT)i);
          ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 5, null_srvs);
          i++;
        } else if (k >= 9.5f && k < 10.5f) {
          /* Kind 10: Independent StreamingSurface (D3D11_USAGE_DYNAMIC texture + Nearest/Linear sampler) */
          uint32_t sid = 0U;
          float filter_tag = 0.0f;
          memcpy(&sid, qp + 88, 4);
          memcpy(&filter_tag, qp + 68, 4);
          ID3D11ShaderResourceView *ssrv = NULL;
          for (int32_t s = 0; s < KGY_MAX_STREAM_SURFACES; s++) {
            if (d->streams[s].id == sid && d->streams[s].srv) {
              ssrv = d->streams[s].srv;
              break;
            }
          }
          if (ssrv) {
            kgy_d3d11_bind_main_pipeline(d, cur_rtv, phys_w, phys_h, 0, 0);
            ID3D11DeviceContext_PSSetShaderResources(d->ctx, 1, 1, &ssrv);
            ID3D11SamplerState *use_s = (filter_tag > 0.5f && d->point_sampler) ? d->point_sampler : d->rgba_sampler;
            ID3D11DeviceContext_PSSetSamplers(d->ctx, 1, 1, &use_s);
            ID3D11DeviceContext_DrawInstanced(d->ctx, 6, 1, 0, (UINT)i);
            ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 5, null_srvs);
          }
          i++;
        } else if (k >= 10.5f && k < 11.5f) {
          /* Kind 11: Zero-copy ExternalGpuTexture validated strictly against device_generation */
          uint32_t h_lo = 0U, h_hi = 0U;
          memcpy(&h_lo, qp + 88, 4);
          memcpy(&h_hi, qp + 92, 4);
          uint64_t h = (uint64_t)h_lo | ((uint64_t)h_hi << 32);
          ID3D11ShaderResourceView *esrv = NULL;
          for (int32_t e = 0; e < KGY_MAX_EXT_TEXTURES; e++) {
            if (d->ext_textures[e].in_use &&
                d->ext_textures[e].handle == h &&
                d->ext_textures[e].generation == d->device_generation &&
                d->ext_textures[e].native_ptr != 0ULL) {
              esrv = (ID3D11ShaderResourceView *)(uintptr_t)d->ext_textures[e].native_ptr;
              break;
            }
          }
          if (esrv) {
            kgy_d3d11_bind_main_pipeline(d, cur_rtv, phys_w, phys_h, 0, 0);
            ID3D11DeviceContext_PSSetShaderResources(d->ctx, 1, 1, &esrv);
            ID3D11DeviceContext_DrawInstanced(d->ctx, 6, 1, 0, (UINT)i);
            ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 5, null_srvs);
          }
          i++;
        } else if (k >= 11.5f) {
          /* Kind 12: Native GPU Custom Fragment Shader (DrawCustomEffect) */
          uint32_t draw_idx = 0U;
          memcpy(&draw_idx, qp + 88, 4);
          if ((int32_t)draw_idx >= 0 &&
              (int32_t)draw_idx < d->custom_draw_count &&
              d->effect_vs && d->cb_effect && d->cb_effect_quad) {
            const KgyCustomEffectDrawCmd *cmd = &d->custom_draws[draw_idx];
            ID3D11PixelShader *eff_ps = NULL;
            ID3D11PixelShader *eff_upd_ps = NULL;
            for (int32_t e = 0; e < KGY_MAX_CUSTOM_EFFECTS; e++) {
              if (d->custom_effects[e].effect_id == cmd->effect_id && d->custom_effects[e].ps) {
                eff_ps = d->custom_effects[e].ps;
                eff_upd_ps = d->custom_effects[e].update_ps;
                break;
              }
            }
            if (eff_ps) {
              ID3D11ShaderResourceView *null8[8] = { NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL };
              ID3D11SamplerState *esamps[2] = {
                d->rgba_sampler,
                d->repeat_sampler ? d->repeat_sampler : d->rgba_sampler
              };
              ID3D11Buffer *vs_cbs[2] = { d->cb_effect, d->cb_effect_quad };

              if (cmd->needs_backdrop) {
                ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 8, null8);
                kgy_d3d11_capture_and_blur(
                  d,
                  phys_w,
                  phys_h,
                  cmd->blur_px > 0.5f ? cmd->blur_px : 18.0f,
                  effect_quality
                );
              }

              ID3D11ShaderResourceView *hist_srv = NULL;
              if (cmd->needs_history && eff_upd_ps) {
                int32_t hidx = kgy_d3d11_ensure_history_slot(d, cmd->node_id);
                if (hidx >= 0) {
                  int32_t front = d->history_slots[hidx].front_idx & 1;
                  int32_t back = front ^ 1;
                  KgyEffectCBData hcb;
                  memset(&hcb, 0, sizeof(hcb));
                  hcb.meta[0] = 128.0f;
                  hcb.meta[1] = 4.0f;
                  hcb.meta[2] = 1.0f;
                  hcb.meta[3] = cmd->time_s;
                  hcb.pointer[0] = cmd->pointer_x;
                  hcb.pointer[1] = cmd->pointer_y;
                  hcb.pointer[2] = cmd->press;
                  hcb.pointer[3] = cmd->release;
                  hcb.extra[0] = (float)effect_quality;
                  hcb.rect_vp[0] = 0.0f;
                  hcb.rect_vp[1] = 0.0f;
                  hcb.rect_vp[2] = 1.0f;
                  hcb.rect_vp[3] = 1.0f;
                  memcpy(hcb.params, cmd->params, sizeof(hcb.params));

                  KgyEffectQuadCBData hqcb;
                  hqcb.quad_rect[0] = 0.0f;
                  hqcb.quad_rect[1] = 0.0f;
                  hqcb.quad_rect[2] = 128.0f;
                  hqcb.quad_rect[3] = 4.0f;
                  hqcb.vp_size[0] = 128.0f;
                  hqcb.vp_size[1] = 4.0f;
                  hqcb.vp_size[2] = 0.0f;
                  hqcb.vp_size[3] = 0.0f;
                  kgy_d3d11_upload_effect_cbs(d, &hcb, &hqcb);

                  ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 8, null8);
                  ID3D11RenderTargetView *hrtv = d->history_slots[hidx].rtv[back];
                  ID3D11DeviceContext_OMSetRenderTargets(d->ctx, 1, &hrtv, NULL);
                  D3D11_VIEWPORT hvp = { 0.0f, 0.0f, 128.0f, 4.0f, 0.0f, 1.0f };
                  D3D11_RECT hsc = { 0, 0, 128, 4 };
                  ID3D11DeviceContext_RSSetViewports(d->ctx, 1, &hvp);
                  ID3D11DeviceContext_RSSetScissorRects(d->ctx, 1, &hsc);
                  ID3D11DeviceContext_RSSetState(d->ctx, d->rast_state);
                  ID3D11DeviceContext_IASetInputLayout(d->ctx, NULL);
                  ID3D11DeviceContext_IASetPrimitiveTopology(d->ctx, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
                  ID3D11DeviceContext_VSSetShader(d->ctx, d->effect_vs, NULL, 0);
                  ID3D11DeviceContext_VSSetConstantBuffers(d->ctx, 0, 2, vs_cbs);
                  ID3D11DeviceContext_PSSetShader(d->ctx, eff_upd_ps, NULL, 0);
                  ID3D11DeviceContext_PSSetConstantBuffers(d->ctx, 0, 1, &d->cb_effect);
                  ID3D11ShaderResourceView *hsrvs[8] = {
                    d->fallback_tex_srv, d->fallback_tex_srv, d->fallback_tex_srv, d->fallback_tex_srv,
                    d->fallback_tex_srv, d->fallback_tex_srv, d->fallback_tex_srv,
                    d->history_slots[hidx].srv[front]
                  };
                  ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 8, hsrvs);
                  ID3D11DeviceContext_PSSetSamplers(d->ctx, 0, 2, esamps);
                  ID3D11DeviceContext_OMSetBlendState(d->ctx, NULL, NULL, 0xFFFFFFFFU);
                  ID3D11DeviceContext_Draw(d->ctx, 6, 0);
                  ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 8, null8);
                  ID3D11DeviceContext_OMSetRenderTargets(d->ctx, 1, &cur_rtv, NULL);
                  d->history_slots[hidx].front_idx = back;
                  hist_srv = d->history_slots[hidx].srv[back];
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
                KgyEffectCBData ecb;
                memset(&ecb, 0, sizeof(ecb));
                ecb.meta[0] = cmd->width > 1.0f ? cmd->width : 1.0f;
                ecb.meta[1] = cmd->height > 1.0f ? cmd->height : 1.0f;
                ecb.meta[2] = cmd->scale > 0.0f ? cmd->scale : 1.0f;
                ecb.meta[3] = cmd->time_s;
                ecb.pointer[0] = cmd->pointer_x;
                ecb.pointer[1] = cmd->pointer_y;
                ecb.pointer[2] = cmd->press;
                ecb.pointer[3] = cmd->release;
                ecb.extra[0] = (float)effect_quality;
                ecb.extra[1] = cmd->radius;
                ecb.extra[2] = cmd->bleed;
                ecb.extra[3] = 0.0f;
                ecb.rect_vp[0] = cmd->x * inv_vpw;
                ecb.rect_vp[1] = cmd->y * inv_vph;
                ecb.rect_vp[2] = cmd->width * inv_vpw;
                ecb.rect_vp[3] = cmd->height * inv_vph;
                memcpy(ecb.params, cmd->params, sizeof(ecb.params));

                KgyEffectQuadCBData eqcb;
                eqcb.quad_rect[0] = cmd->x;
                eqcb.quad_rect[1] = cmd->y;
                eqcb.quad_rect[2] = cmd->width;
                eqcb.quad_rect[3] = cmd->height;
                eqcb.vp_size[0] = (float)phys_w;
                eqcb.vp_size[1] = (float)phys_h;
                eqcb.vp_size[2] = cmd->bleed;
                eqcb.vp_size[3] = 0.0f;
                kgy_d3d11_upload_effect_cbs(d, &ecb, &eqcb);

                ID3D11ShaderResourceView *esrvs[8] = {
                  d->fallback_tex_srv,
                  d->fallback_tex_srv,
                  d->fallback_tex_srv,
                  d->fallback_tex_srv,
                  d->kawase_a_srv ? d->kawase_a_srv : d->fallback_tex_srv,
                  d->raw_srv ? d->raw_srv : d->fallback_tex_srv,
                  d->content_srv ? d->content_srv : d->fallback_tex_srv,
                  hist_srv ? hist_srv : d->fallback_tex_srv
                };
                for (int t = 0; t < 4; t++) {
                  uint32_t tid = cmd->tex_ids[t];
                  if (tid != 0U) {
                    for (int32_t ti = 0; ti < KGY_MAX_CUSTOM_TEXTURES; ti++) {
                      if (d->custom_textures[ti].tex_id == tid && d->custom_textures[ti].srv) {
                        esrvs[t] = d->custom_textures[ti].srv;
                        break;
                      }
                    }
                  }
                }

                float blend_factor[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
                D3D11_VIEWPORT evp = { 0.0f, 0.0f, (float)phys_w, (float)phys_h, 0.0f, 1.0f };
                D3D11_RECT esc = { sx0, sy0, sx1, sy1 };
                ID3D11DeviceContext_OMSetRenderTargets(d->ctx, 1, &cur_rtv, NULL);
                ID3D11DeviceContext_RSSetViewports(d->ctx, 1, &evp);
                ID3D11DeviceContext_RSSetScissorRects(d->ctx, 1, &esc);
                ID3D11DeviceContext_RSSetState(d->ctx, d->rast_state);
                ID3D11DeviceContext_IASetInputLayout(d->ctx, NULL);
                ID3D11DeviceContext_IASetPrimitiveTopology(d->ctx, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
                ID3D11DeviceContext_VSSetShader(d->ctx, d->effect_vs, NULL, 0);
                ID3D11DeviceContext_VSSetConstantBuffers(d->ctx, 0, 2, vs_cbs);
                ID3D11DeviceContext_PSSetShader(d->ctx, eff_ps, NULL, 0);
                ID3D11DeviceContext_PSSetConstantBuffers(d->ctx, 0, 1, &d->cb_effect);
                ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 8, esrvs);
                ID3D11DeviceContext_PSSetSamplers(d->ctx, 0, 2, esamps);
                ID3D11DeviceContext_OMSetBlendState(
                  d->ctx,
                  d->blend_straight ? d->blend_straight : d->blend_state,
                  blend_factor,
                  0xFFFFFFFFU
                );
                ID3D11DeviceContext_Draw(d->ctx, 6, 0);
                ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 8, null8);
              }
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
            int nadd = (((int)(nfl + 0.5f)) & 1) != 0;
            if (nk >= 6.5f || nadd != add) break;
            i++;
          }
          kgy_d3d11_bind_main_pipeline(d, cur_rtv, phys_w, phys_h, add, 0);
          ID3D11DeviceContext_DrawInstanced(d->ctx, 6, (UINT)(i - run_start), 0, (UINT)run_start);
        }
      }
      ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 5, null_srvs);
    }
  }
  return 1;
}

static int32_t kgy_d3d11_draw_pass(
  KgyD3D11Backend *d,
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
  return kgy_d3d11_draw_pass_damaged(d, phys_w, phys_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, NULL, 0, 1, effect_quality);
}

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
) {
  /* Under FLIP_DISCARD, DXGI may discard backbuffer contents after Present, so always render full frame
     in a single instanced draw pass for 100% artifact-free output and zero multi-scissor overhead. */
  int32_t eff_full = d->flip_model ? 1 : damage_full;
  if (!kgy_d3d11_draw_pass_damaged(d, phys_w, phys_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, damage_rects, damage_count, eff_full, effect_quality)) {
    return 0;
  }
  UINT sync_interval = vsync ? 1U : 0U;
  UINT present_flags = (!vsync && d->flip_model && d->allow_tearing) ? DXGI_PRESENT_ALLOW_TEARING : 0U;
  HRESULT hr = IDXGISwapChain_Present(d->swapchain, sync_interval, present_flags);
  if (FAILED(hr) && (sync_interval != 0U || present_flags != 0U)) {
    hr = IDXGISwapChain_Present(d->swapchain, 0, 0);
  }
  if (FAILED(hr)) return 0;
  return 1;
}

int32_t kgy_d3d11_readback_rgba(
  KgyD3D11Backend *d,
  int32_t phys_w,
  int32_t phys_h,
  float bg_r,
  float bg_g,
  float bg_b,
  float bg_a,
  const uint8_t *quad_bytes,
  int32_t quad_count,
  int32_t effect_quality,
  uint8_t **out_rgba
) {
  if (!d || !d->device || !d->ctx || !d->swapchain || !out_rgba || phys_w <= 0 || phys_h <= 0) {
    return 0;
  }
  if (!kgy_d3d11_draw_pass(d, phys_w, phys_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, effect_quality)) {
    return 0;
  }
  ID3D11Texture2D *backbuf = NULL;
  if (FAILED(IDXGISwapChain_GetBuffer(d->swapchain, 0, &KGY_IID_ID3D11Texture2D, (void **)&backbuf)) || !backbuf) {
    return 0;
  }
  D3D11_TEXTURE2D_DESC desc;
  ID3D11Texture2D_GetDesc(backbuf, &desc);
  int32_t w = (int32_t)desc.Width;
  int32_t h = (int32_t)desc.Height;
  if (!d->staging_tex || d->staging_w != w || d->staging_h != h || d->staging_fmt != desc.Format) {
    if (d->staging_tex) {
      ID3D11Texture2D_Release(d->staging_tex);
      d->staging_tex = NULL;
    }
    D3D11_TEXTURE2D_DESC sdesc = desc;
    sdesc.Usage = D3D11_USAGE_STAGING;
    sdesc.BindFlags = 0;
    sdesc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    sdesc.MiscFlags = 0;
    HRESULT chr = ID3D11Device_CreateTexture2D(d->device, &sdesc, NULL, &d->staging_tex);
    if (FAILED(chr) || !d->staging_tex) {
      ID3D11Texture2D_Release(backbuf);
      return 0;
    }
    d->staging_w = w;
    d->staging_h = h;
    d->staging_fmt = desc.Format;
  }
  ID3D11Texture2D *staging = d->staging_tex;
  ID3D11DeviceContext_CopyResource(d->ctx, (ID3D11Resource *)staging, (ID3D11Resource *)backbuf);
  ID3D11Texture2D_Release(backbuf);

  D3D11_MAPPED_SUBRESOURCE mapped;
  HRESULT hr = ID3D11DeviceContext_Map(d->ctx, (ID3D11Resource *)staging, 0, D3D11_MAP_READ, 0, &mapped);
  if (FAILED(hr)) {
    return 0;
  }
  size_t row_bytes = (size_t)w * 4;
  uint8_t *rgba = (uint8_t *)malloc(row_bytes * (size_t)h);
  if (!rgba) {
    ID3D11DeviceContext_Unmap(d->ctx, (ID3D11Resource *)staging, 0);
    return 0;
  }
  for (int32_t y = 0; y < h; y++) {
    const uint8_t *src = (const uint8_t *)mapped.pData + (size_t)y * (size_t)mapped.RowPitch;
    uint8_t *dst = rgba + (size_t)y * row_bytes;
    memcpy(dst, src, row_bytes);
    for (int32_t x = 0; x < w; x++) {
      dst[x * 4 + 3] = 255;
    }
  }
  ID3D11DeviceContext_Unmap(d->ctx, (ID3D11Resource *)staging, 0);
  *out_rgba = rgba;
  return 1;
}

int32_t kgy_d3d11_streaming_upload(
  KgyD3D11Backend *d,
  uint32_t surface_id,
  int32_t w,
  int32_t h,
  const uint8_t *rgba
) {
  if (!d || !d->device || !d->ctx || surface_id == 0U || w <= 0 || h <= 0 || !rgba) return 0;
  int32_t slot = -1;
  for (int32_t i = 0; i < KGY_MAX_STREAM_SURFACES; i++) {
    if (d->streams[i].id == surface_id) { slot = i; break; }
  }
  if (slot < 0) {
    for (int32_t i = 0; i < KGY_MAX_STREAM_SURFACES; i++) {
      if (d->streams[i].id == 0U) { slot = i; break; }
    }
  }
  if (slot < 0) return 0;
  if (!d->streams[slot].tex || d->streams[slot].w != w || d->streams[slot].h != h) {
    if (d->streams[slot].srv) { ID3D11ShaderResourceView_Release(d->streams[slot].srv); d->streams[slot].srv = NULL; }
    if (d->streams[slot].tex) { ID3D11Texture2D_Release(d->streams[slot].tex); d->streams[slot].tex = NULL; }
    D3D11_TEXTURE2D_DESC td;
    memset(&td, 0, sizeof(td));
    td.Width = (UINT)w;
    td.Height = (UINT)h;
    td.MipLevels = 1;
    td.ArraySize = 1;
    td.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    td.SampleDesc.Count = 1;
    td.Usage = D3D11_USAGE_DYNAMIC;
    td.BindFlags = D3D11_BIND_SHADER_RESOURCE;
    td.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
    if (FAILED(ID3D11Device_CreateTexture2D(d->device, &td, NULL, &d->streams[slot].tex)) || !d->streams[slot].tex) {
      return 0;
    }
    if (FAILED(ID3D11Device_CreateShaderResourceView(d->device, (ID3D11Resource *)d->streams[slot].tex, NULL, &d->streams[slot].srv)) || !d->streams[slot].srv) {
      ID3D11Texture2D_Release(d->streams[slot].tex);
      d->streams[slot].tex = NULL;
      return 0;
    }
    d->streams[slot].id = surface_id;
    d->streams[slot].w = w;
    d->streams[slot].h = h;
  }
  D3D11_MAPPED_SUBRESOURCE mapped;
  if (FAILED(ID3D11DeviceContext_Map(d->ctx, (ID3D11Resource *)d->streams[slot].tex, 0, D3D11_MAP_WRITE_DISCARD, 0, &mapped))) {
    return 0;
  }
  size_t row_bytes = (size_t)w * 4;
  for (int32_t y = 0; y < h; y++) {
    memcpy((uint8_t *)mapped.pData + (size_t)y * (size_t)mapped.RowPitch, rgba + (size_t)y * row_bytes, row_bytes);
  }
  ID3D11DeviceContext_Unmap(d->ctx, (ID3D11Resource *)d->streams[slot].tex, 0);
  return 1;
}

uint64_t kgy_d3d11_device_ptr(KgyD3D11Backend *d) {
  if (!d || !d->device) return 0ULL;
  return (uint64_t)(uintptr_t)d->device;
}

void kgy_d3d11_sync_ext_table(
  KgyD3D11Backend *d,
  uint64_t device_gen,
  const KgyExternalTexEntry *entries,
  int32_t count
) {
  if (!d) return;
  d->device_generation = device_gen;
  int32_t n = count < KGY_MAX_EXT_TEXTURES ? count : KGY_MAX_EXT_TEXTURES;
  for (int32_t i = 0; i < n; i++) {
    d->ext_textures[i] = entries[i];
  }
}

int32_t kgy_d3d11_register_effect(
  KgyD3D11Backend *d,
  uint32_t effect_id,
  const char *hlsl_ps,
  int32_t hlsl_ps_len,
  const char *hlsl_upd_ps,
  int32_t hlsl_upd_len
) {
  if (!d || !d->device || !d->compile_fn || effect_id == 0U || !hlsl_ps || hlsl_ps_len <= 0) {
    return 0;
  }
  int32_t slot = -1;
  for (int32_t i = 0; i < KGY_MAX_CUSTOM_EFFECTS; i++) {
    if (d->custom_effects[i].effect_id == effect_id) { slot = i; break; }
  }
  if (slot < 0) {
    for (int32_t i = 0; i < KGY_MAX_CUSTOM_EFFECTS; i++) {
      if (d->custom_effects[i].effect_id == 0U) { slot = i; break; }
    }
  }
  if (slot < 0) return 0;

  ID3DBlob *ps_blob = NULL;
  ID3DBlob *err_blob = NULL;
  HRESULT hr = d->compile_fn(
    hlsl_ps,
    (SIZE_T)hlsl_ps_len,
    "kaguya_custom_effect.hlsl",
    NULL,
    NULL,
    "ps_effect",
    "ps_5_0",
    D3DCOMPILE_OPTIMIZATION_LEVEL3,
    0,
    &ps_blob,
    &err_blob
  );
  if (err_blob) { ID3D10Blob_Release(err_blob); err_blob = NULL; }
  if (FAILED(hr) || !ps_blob) {
    if (ps_blob) ID3D10Blob_Release(ps_blob);
    return 0;
  }
  ID3D11PixelShader *new_ps = NULL;
  hr = ID3D11Device_CreatePixelShader(
    d->device,
    ID3D10Blob_GetBufferPointer(ps_blob),
    ID3D10Blob_GetBufferSize(ps_blob),
    NULL,
    &new_ps
  );
  ID3D10Blob_Release(ps_blob);
  if (FAILED(hr) || !new_ps) return 0;

  ID3D11PixelShader *new_upd_ps = NULL;
  if (hlsl_upd_ps && hlsl_upd_len > 0) {
    ID3DBlob *upd_blob = NULL;
    hr = d->compile_fn(
      hlsl_upd_ps,
      (SIZE_T)hlsl_upd_len,
      "kaguya_custom_effect_upd.hlsl",
      NULL,
      NULL,
      "ps_effect_update",
      "ps_5_0",
      D3DCOMPILE_OPTIMIZATION_LEVEL3,
      0,
      &upd_blob,
      &err_blob
    );
    if (err_blob) { ID3D10Blob_Release(err_blob); err_blob = NULL; }
    if (SUCCEEDED(hr) && upd_blob) {
      (void)ID3D11Device_CreatePixelShader(
        d->device,
        ID3D10Blob_GetBufferPointer(upd_blob),
        ID3D10Blob_GetBufferSize(upd_blob),
        NULL,
        &new_upd_ps
      );
      ID3D10Blob_Release(upd_blob);
    } else if (upd_blob) {
      ID3D10Blob_Release(upd_blob);
    }
  }

  if (d->custom_effects[slot].ps) ID3D11PixelShader_Release(d->custom_effects[slot].ps);
  if (d->custom_effects[slot].update_ps) ID3D11PixelShader_Release(d->custom_effects[slot].update_ps);
  d->custom_effects[slot].effect_id = effect_id;
  d->custom_effects[slot].ps = new_ps;
  d->custom_effects[slot].update_ps = new_upd_ps;
  return 1;
}

int32_t kgy_d3d11_upload_effect_texture(
  KgyD3D11Backend *d,
  uint32_t tex_id,
  int32_t w,
  int32_t h,
  const uint8_t *rgba,
  int32_t repeat
) {
  if (!d || !d->device || tex_id == 0U || w <= 0 || h <= 0 || !rgba) return 0;
  int32_t slot = -1;
  for (int32_t i = 0; i < KGY_MAX_CUSTOM_TEXTURES; i++) {
    if (d->custom_textures[i].tex_id == tex_id) { slot = i; break; }
  }
  if (slot < 0) {
    for (int32_t i = 0; i < KGY_MAX_CUSTOM_TEXTURES; i++) {
      if (d->custom_textures[i].tex_id == 0U) { slot = i; break; }
    }
  }
  if (slot < 0) return 0;

  D3D11_TEXTURE2D_DESC td;
  memset(&td, 0, sizeof(td));
  td.Width = (UINT)w;
  td.Height = (UINT)h;
  td.MipLevels = 1;
  td.ArraySize = 1;
  td.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
  td.SampleDesc.Count = 1;
  td.Usage = D3D11_USAGE_IMMUTABLE;
  td.BindFlags = D3D11_BIND_SHADER_RESOURCE;
  D3D11_SUBRESOURCE_DATA init_data;
  memset(&init_data, 0, sizeof(init_data));
  init_data.pSysMem = rgba;
  init_data.SysMemPitch = (UINT)(w * 4);

  ID3D11Texture2D *new_tex = NULL;
  ID3D11ShaderResourceView *new_srv = NULL;
  if (FAILED(ID3D11Device_CreateTexture2D(d->device, &td, &init_data, &new_tex)) || !new_tex) {
    return 0;
  }
  if (FAILED(ID3D11Device_CreateShaderResourceView(d->device, (ID3D11Resource *)new_tex, NULL, &new_srv)) || !new_srv) {
    ID3D11Texture2D_Release(new_tex);
    return 0;
  }
  if (d->custom_textures[slot].srv) ID3D11ShaderResourceView_Release(d->custom_textures[slot].srv);
  if (d->custom_textures[slot].tex) ID3D11Texture2D_Release(d->custom_textures[slot].tex);
  d->custom_textures[slot].tex_id = tex_id;
  d->custom_textures[slot].w = w;
  d->custom_textures[slot].h = h;
  d->custom_textures[slot].repeat = repeat ? 1 : 0;
  d->custom_textures[slot].tex = new_tex;
  d->custom_textures[slot].srv = new_srv;
  return 1;
}

void kgy_d3d11_begin_custom_draws(KgyD3D11Backend *d) {
  if (!d) return;
  d->custom_draw_count = 0;
}

int32_t kgy_d3d11_push_custom_draw(KgyD3D11Backend *d, const KgyCustomEffectDrawCmd *cmd) {
  if (!d || !cmd || d->custom_draw_count >= KGY_MAX_CUSTOM_DRAWS) return 0;
  d->custom_draws[d->custom_draw_count++] = *cmd;
  return 1;
}

#include <moonbit.h>

static char g_kgy_last_hlsl_err[1024] = {0};

int32_t kaguya_gpu_validate_hlsl_ps(
  moonbit_bytes_t src_bytes,
  moonbit_bytes_t entry_bytes
) {
  g_kgy_last_hlsl_err[0] = '\0';
  int32_t src_len = (int32_t)Moonbit_array_length(src_bytes);
  int32_t entry_len = (int32_t)Moonbit_array_length(entry_bytes);
  if (src_len <= 0 || entry_len <= 0) {
    snprintf(g_kgy_last_hlsl_err, sizeof(g_kgy_last_hlsl_err), "empty HLSL source or entry point");
    return 0;
  }
  HMODULE mod = LoadLibraryA("d3dcompiler_47.dll");
  if (!mod) mod = LoadLibraryA("d3dcompiler_46.dll");
  if (!mod) {
    snprintf(g_kgy_last_hlsl_err, sizeof(g_kgy_last_hlsl_err), "d3dcompiler DLL unavailable");
    return -1;
  }
  KgyD3DCompileFn compile_fn = (KgyD3DCompileFn)GetProcAddress(mod, "D3DCompile");
  if (!compile_fn) {
    FreeLibrary(mod);
    snprintf(g_kgy_last_hlsl_err, sizeof(g_kgy_last_hlsl_err), "D3DCompile symbol missing");
    return -1;
  }
  char entry_buf[128];
  int32_t copy_n = entry_len < 127 ? entry_len : 127;
  memcpy(entry_buf, entry_bytes, (size_t)copy_n);
  entry_buf[copy_n] = '\0';
  ID3DBlob *code = NULL;
  ID3DBlob *err = NULL;
  HRESULT hr = compile_fn(
    (const char *)src_bytes,
    (size_t)src_len,
    "kaguya_ui_shader.hlsl",
    NULL,
    NULL,
    entry_buf,
    "ps_5_0",
    D3DCOMPILE_OPTIMIZATION_LEVEL3,
    0,
    &code,
    &err
  );
  int32_t out_len = 0;
  if (SUCCEEDED(hr) && code) {
    out_len = (int32_t)ID3D10Blob_GetBufferSize(code);
    ID3D10Blob_Release(code);
  } else if (err) {
    const char *msg = (const char *)ID3D10Blob_GetBufferPointer(err);
    size_t elen = ID3D10Blob_GetBufferSize(err);
    if (msg && elen > 0) {
      size_t n = elen < sizeof(g_kgy_last_hlsl_err) - 1 ? elen : sizeof(g_kgy_last_hlsl_err) - 1;
      memcpy(g_kgy_last_hlsl_err, msg, n);
      g_kgy_last_hlsl_err[n] = '\0';
    }
  }
  if (err) ID3D10Blob_Release(err);
  FreeLibrary(mod);
  return out_len;
}

moonbit_bytes_t kaguya_gpu_last_hlsl_error(void) {
  size_t len = strlen(g_kgy_last_hlsl_err);
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)len, 0);
  if (len > 0) memcpy(out, g_kgy_last_hlsl_err, len);
  return out;
}

#else
#include <moonbit.h>
#include <stdint.h>

int32_t kaguya_gpu_validate_hlsl_ps(
  moonbit_bytes_t src_bytes,
  moonbit_bytes_t entry_bytes
) {
  (void)src_bytes;
  (void)entry_bytes;
  return -1;
}

moonbit_bytes_t kaguya_gpu_last_hlsl_error(void) {
  return moonbit_make_bytes(0, 0);
}
#endif /* _WIN32 */
