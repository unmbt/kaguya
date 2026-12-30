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
  ID3D11Device *device;
  ID3D11DeviceContext *ctx;
  IDXGISwapChain *swapchain;
  ID3D11RenderTargetView *rtv;
  ID3D11VertexShader *vs;
  ID3D11PixelShader *ps;
  ID3D11InputLayout *layout;
  ID3D11Buffer *cb_viewport;
  ID3D11Buffer *instance_vb;
  int32_t instance_vb_cap;
  ID3D11BlendState *blend_state;
  ID3D11RasterizerState *rast_state;
  ID3D11SamplerState *sampler;
  ID3D11SamplerState *rgba_sampler;
  ID3D11Texture2D *atlas_tex;
  ID3D11ShaderResourceView *atlas_srv;
  int32_t atlas_w;
  int32_t atlas_h;
  ID3D11Texture2D *rgba_tex;
  ID3D11ShaderResourceView *rgba_srv;
  int32_t rgba_w;
  int32_t rgba_h;
  int32_t swap_w;
  int32_t swap_h;
  int32_t flip_model;
  int32_t allow_tearing;
  UINT swapchain_flags;
};

static const char *KGY_HLSL_SRC =
  "cbuffer ViewportCB : register(b0) {\n"
  "  float4 u_viewport;\n"
  "};\n"
  "struct VSIn {\n"
  "  float4 rect   : TEXCOORD0;\n"
  "  float4 clip   : TEXCOORD1;\n"
  "  float4 color  : TEXCOORD2;\n"
  "  float4 uv     : TEXCOORD3;\n"
  "  float4 params : TEXCOORD4;\n"
  "  uint   vid    : SV_VertexID;\n"
  "};\n"
  "struct PSIn {\n"
  "  float4 pos    : SV_POSITION;\n"
  "  float4 rect   : TEXCOORD0;\n"
  "  float4 clip   : TEXCOORD1;\n"
  "  float4 color  : TEXCOORD2;\n"
  "  float2 uv     : TEXCOORD3;\n"
  "  float4 params : TEXCOORD4;\n"
  "};\n"
  "PSIn vs_main(VSIn inp) {\n"
  "  static const float2 corners[6] = {\n"
  "    float2(0.0, 0.0), float2(1.0, 0.0), float2(1.0, 1.0),\n"
  "    float2(0.0, 0.0), float2(1.0, 1.0), float2(0.0, 1.0)\n"
  "  };\n"
  "  float2 c = corners[inp.vid % 6];\n"
  "  float kind = inp.params.z;\n"
  "  float2 pad = float2(0.0, 0.0);\n"
  "  if (kind >= 2.5 && kind < 3.5) {\n"
  "    float sh_pad = ceil(3.0 * max(inp.params.y, 0.0)) + 1.0;\n"
  "    pad = float2(sh_pad, sh_pad);\n"
  "  } else if (kind < 1.5 && (kind >= 0.5 || inp.params.x > 0.01)) {\n"
  "    pad = float2(1.0, 1.0);\n"
  "  }\n"
  "  float2 px = (inp.rect.xy - pad) + c * (inp.rect.zw + pad * 2.0);\n"
  "  float2 vp = max(u_viewport.xy, float2(1.0, 1.0));\n"
  "  float2 ndc = float2((px.x / vp.x) * 2.0 - 1.0, 1.0 - (px.y / vp.y) * 2.0);\n"
  "  PSIn o;\n"
  "  o.pos = float4(ndc, 0.0, 1.0);\n"
  "  o.rect = inp.rect;\n"
  "  o.clip = inp.clip;\n"
  "  o.color = inp.color;\n"
  "  o.uv = lerp(inp.uv.xy, inp.uv.zw, c);\n"
  "  o.params = inp.params;\n"
  "  return o;\n"
  "}\n"
  "Texture2D<float>  u_atlas      : register(t0);\n"
  "Texture2D<float4> u_rgba_atlas : register(t1);\n"
  "SamplerState u_sampler      : register(s0);\n"
  "SamplerState u_rgba_sampler : register(s1);\n"
  "float kgy_erf(float x) {\n"
  "  float s = sign(x);\n"
  "  float a = abs(x);\n"
  "  float t = 1.0 + (0.278393 + (0.230389 + (0.000972 + 0.078108 * a) * a) * a) * a;\n"
  "  float t2 = t * t;\n"
  "  return s - s / (t2 * t2);\n"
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
  "  if (kind >= 3.5) {\n"
  "    float mask = 1.0;\n"
  "    if (inp.params.x > 0.01) {\n"
  "      float2 half_sz = inp.rect.zw * 0.5;\n"
  "      float2 center = inp.rect.xy + half_sz;\n"
  "      float r = clamp(inp.params.x, 0.0, min(half_sz.x, half_sz.y));\n"
  "      float2 q = abs(p - center) - (half_sz - float2(r, r));\n"
  "      float d = length(max(q, float2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;\n"
  "      mask = clamp(0.5 - d, 0.0, 1.0);\n"
  "    }\n"
  "    float4 tex = u_rgba_atlas.Sample(u_rgba_sampler, inp.uv);\n"
  "    float scale = inp.color.a * mask;\n"
  "    float out_a = tex.a * scale;\n"
  "    if (out_a <= 0.001) discard;\n"
  "    return float4(tex.rgb * inp.color.rgb * scale, out_a);\n"
  "  }\n"
  "  float cov = 1.0;\n"
  "  if (kind >= 2.5) {\n"
  "    cov = kgy_box_shadow(p, inp.rect, inp.params.x, inp.params.y);\n"
  "  } else if (kind >= 1.5) {\n"
  "    cov = u_atlas.Sample(u_sampler, inp.uv);\n"
  "  } else {\n"
  "    float2 half_sz = inp.rect.zw * 0.5;\n"
  "    float2 center = inp.rect.xy + half_sz;\n"
  "    float r = clamp(inp.params.x, 0.0, min(half_sz.x, half_sz.y));\n"
  "    float2 q = abs(p - center) - (half_sz - float2(r, r));\n"
  "    float d = length(max(q, float2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;\n"
  "    if (kind < 0.5) {\n"
  "      cov = (r <= 0.01) ? 1.0 : clamp(0.5 - d, 0.0, 1.0);\n"
  "    } else {\n"
  "      float sw = inp.params.y;\n"
  "      float outer = clamp(0.5 - d, 0.0, 1.0);\n"
  "      float inner = clamp(d + sw + 0.5, 0.0, 1.0);\n"
  "      cov = min(outer, inner);\n"
  "    }\n"
  "  }\n"
  "  float a = inp.color.a * cov;\n"
  "  if (a <= 0.001) discard;\n"
  "  return float4(inp.color.rgb * a, a);\n"
  "}\n";

void kgy_d3d11_destroy(KgyD3D11Backend *d) {
  if (!d) return;
  if (d->ctx) {
    ID3D11DeviceContext_ClearState(d->ctx);
    ID3D11DeviceContext_Flush(d->ctx);
  }
  if (d->rgba_srv) ID3D11ShaderResourceView_Release(d->rgba_srv);
  if (d->rgba_tex) ID3D11Texture2D_Release(d->rgba_tex);
  if (d->atlas_srv) ID3D11ShaderResourceView_Release(d->atlas_srv);
  if (d->atlas_tex) ID3D11Texture2D_Release(d->atlas_tex);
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
  if (!d || !d->device || w <= 0 || h <= 0) return 0;
  if (d->atlas_srv) {
    ID3D11ShaderResourceView_Release(d->atlas_srv);
    d->atlas_srv = NULL;
  }
  if (d->atlas_tex) {
    ID3D11Texture2D_Release(d->atlas_tex);
    d->atlas_tex = NULL;
  }
  uint8_t *zeros = (uint8_t *)calloc((size_t)w * (size_t)h, 1);
  if (!zeros) return 0;
  D3D11_TEXTURE2D_DESC td;
  memset(&td, 0, sizeof(td));
  td.Width = (UINT)w;
  td.Height = (UINT)h;
  td.MipLevels = 1;
  td.ArraySize = 1;
  td.Format = DXGI_FORMAT_R8_UNORM;
  td.SampleDesc.Count = 1;
  td.Usage = D3D11_USAGE_DEFAULT;
  td.BindFlags = D3D11_BIND_SHADER_RESOURCE;
  D3D11_SUBRESOURCE_DATA init_data;
  memset(&init_data, 0, sizeof(init_data));
  init_data.pSysMem = zeros;
  init_data.SysMemPitch = (UINT)w;
  HRESULT hr = ID3D11Device_CreateTexture2D(d->device, &td, &init_data, &d->atlas_tex);
  free(zeros);
  if (FAILED(hr) || !d->atlas_tex) return 0;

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
  if (!d || !d->device || w <= 0 || h <= 0) return 0;
  if (d->rgba_srv) {
    ID3D11ShaderResourceView_Release(d->rgba_srv);
    d->rgba_srv = NULL;
  }
  if (d->rgba_tex) {
    ID3D11Texture2D_Release(d->rgba_tex);
    d->rgba_tex = NULL;
  }
  uint8_t *zeros = (uint8_t *)calloc((size_t)w * (size_t)h * 4, 1);
  if (!zeros) return 0;
  D3D11_TEXTURE2D_DESC td;
  memset(&td, 0, sizeof(td));
  td.Width = (UINT)w;
  td.Height = (UINT)h;
  td.MipLevels = 1;
  td.ArraySize = 1;
  td.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
  td.SampleDesc.Count = 1;
  td.Usage = D3D11_USAGE_DEFAULT;
  td.BindFlags = D3D11_BIND_SHADER_RESOURCE;
  D3D11_SUBRESOURCE_DATA init_data;
  memset(&init_data, 0, sizeof(init_data));
  init_data.pSysMem = zeros;
  init_data.SysMemPitch = (UINT)(w * 4);
  HRESULT hr = ID3D11Device_CreateTexture2D(d->device, &td, &init_data, &d->rgba_tex);
  free(zeros);
  if (FAILED(hr) || !d->rgba_tex) return 0;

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

  D3D11_INPUT_ELEMENT_DESC elems[5] = {
    { "TEXCOORD", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 0,  D3D11_INPUT_PER_INSTANCE_DATA, 1 },
    { "TEXCOORD", 1, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 16, D3D11_INPUT_PER_INSTANCE_DATA, 1 },
    { "TEXCOORD", 2, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 32, D3D11_INPUT_PER_INSTANCE_DATA, 1 },
    { "TEXCOORD", 3, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 48, D3D11_INPUT_PER_INSTANCE_DATA, 1 },
    { "TEXCOORD", 4, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 64, D3D11_INPUT_PER_INSTANCE_DATA, 1 },
  };
  hr = ID3D11Device_CreateInputLayout(
    d->device,
    elems,
    5,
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
  int32_t damage_full
) {
  if (!d || !d->ctx || !d->swapchain) return 0;
  if (!kgy_d3d11_resize(d, phys_w, phys_h)) return 0;

  D3D11_VIEWPORT vp;
  vp.TopLeftX = 0.0f;
  vp.TopLeftY = 0.0f;
  vp.Width = (float)phys_w;
  vp.Height = (float)phys_h;
  vp.MinDepth = 0.0f;
  vp.MaxDepth = 1.0f;
  ID3D11DeviceContext_RSSetViewports(d->ctx, 1, &vp);
  ID3D11DeviceContext_OMSetRenderTargets(d->ctx, 1, &d->rtv, NULL);

  int use_partial = (!damage_full && damage_rects && damage_count > 0 && bg_a >= 0.999f);
  int32_t extra_bg = use_partial ? 1 : 0;
  int32_t total_quads = (quad_count > 0 && quad_bytes) ? (quad_count + extra_bg) : extra_bg;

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
    if (FAILED(ID3D11DeviceContext_Map(d->ctx, (ID3D11Resource *)d->cb_viewport, 0, D3D11_MAP_WRITE_DISCARD, 0, &mapped))) {
      return 0;
    }
    float vp_data[4] = { (float)phys_w, (float)phys_h, 0.0f, 0.0f };
    memcpy(mapped.pData, vp_data, sizeof(vp_data));
    ID3D11DeviceContext_Unmap(d->ctx, (ID3D11Resource *)d->cb_viewport, 0);

    if (FAILED(ID3D11DeviceContext_Map(d->ctx, (ID3D11Resource *)d->instance_vb, 0, D3D11_MAP_WRITE_DISCARD, 0, &mapped))) {
      return 0;
    }
    uint8_t *dst_vb = (uint8_t *)mapped.pData;
    if (use_partial) {
      /* Prepend 1 full-viewport opaque bg quad; premultiplied (ONE, 1-srcA=0) acts as scissor-clipped clear. */
      float bg_quad[20] = {
        0.0f, 0.0f, (float)phys_w, (float)phys_h,
        0.0f, 0.0f, (float)phys_w, (float)phys_h,
        bg_r, bg_g, bg_b, 1.0f,
        0.0f, 0.0f, 0.0f, 0.0f,
        0.0f, 0.0f, 0.0f, 0.0f
      };
      memcpy(dst_vb, bg_quad, KGY_GPU_QUAD_STRIDE);
      dst_vb += KGY_GPU_QUAD_STRIDE;
    }
    if (quad_count > 0 && quad_bytes) {
      memcpy(dst_vb, quad_bytes, (size_t)(quad_count * KGY_GPU_QUAD_STRIDE));
    }
    ID3D11DeviceContext_Unmap(d->ctx, (ID3D11Resource *)d->instance_vb, 0);

    UINT stride = (UINT)KGY_GPU_QUAD_STRIDE;
    UINT offset = 0;
    float blend_factor[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
    ID3D11DeviceContext_IASetInputLayout(d->ctx, d->layout);
    ID3D11DeviceContext_IASetVertexBuffers(d->ctx, 0, 1, &d->instance_vb, &stride, &offset);
    ID3D11DeviceContext_IASetPrimitiveTopology(d->ctx, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    ID3D11DeviceContext_VSSetShader(d->ctx, d->vs, NULL, 0);
    ID3D11DeviceContext_VSSetConstantBuffers(d->ctx, 0, 1, &d->cb_viewport);
    ID3D11ShaderResourceView *srvs[2] = { d->atlas_srv, d->rgba_srv };
    ID3D11SamplerState *samps[2] = { d->sampler, d->rgba_sampler };
    ID3D11DeviceContext_PSSetShader(d->ctx, d->ps, NULL, 0);
    ID3D11DeviceContext_PSSetShaderResources(d->ctx, 0, 2, srvs);
    ID3D11DeviceContext_PSSetSamplers(d->ctx, 0, 2, samps);
    ID3D11DeviceContext_OMSetBlendState(d->ctx, d->blend_state, blend_factor, 0xFFFFFFFFU);
    ID3D11DeviceContext_RSSetState(d->ctx, d->rast_state);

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
      D3D11_RECT full_sc = { 0, 0, phys_w, phys_h };
      ID3D11DeviceContext_RSSetScissorRects(d->ctx, 1, &full_sc);
      ID3D11DeviceContext_DrawInstanced(d->ctx, 6, (UINT)total_quads, 0, 0);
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
  int32_t quad_count
) {
  return kgy_d3d11_draw_pass_damaged(d, phys_w, phys_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, NULL, 0, 1);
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
  int32_t vsync
) {
  /* Under FLIP_DISCARD, DXGI may discard backbuffer contents after Present, so always render full frame
     in a single instanced draw pass for 100% artifact-free output and zero multi-scissor overhead. */
  int32_t eff_full = d->flip_model ? 1 : damage_full;
  if (!kgy_d3d11_draw_pass_damaged(d, phys_w, phys_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, damage_rects, damage_count, eff_full)) {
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
  uint8_t **out_rgba
) {
  if (!d || !d->device || !d->ctx || !d->swapchain || !out_rgba || phys_w <= 0 || phys_h <= 0) {
    return 0;
  }
  if (!kgy_d3d11_draw_pass(d, phys_w, phys_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count)) {
    return 0;
  }
  ID3D11Texture2D *backbuf = NULL;
  if (FAILED(IDXGISwapChain_GetBuffer(d->swapchain, 0, &KGY_IID_ID3D11Texture2D, (void **)&backbuf)) || !backbuf) {
    return 0;
  }
  D3D11_TEXTURE2D_DESC desc;
  ID3D11Texture2D_GetDesc(backbuf, &desc);
  desc.Usage = D3D11_USAGE_STAGING;
  desc.BindFlags = 0;
  desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
  desc.MiscFlags = 0;
  ID3D11Texture2D *staging = NULL;
  HRESULT hr = ID3D11Device_CreateTexture2D(d->device, &desc, NULL, &staging);
  if (FAILED(hr) || !staging) {
    ID3D11Texture2D_Release(backbuf);
    return 0;
  }
  ID3D11DeviceContext_CopyResource(d->ctx, (ID3D11Resource *)staging, (ID3D11Resource *)backbuf);
  ID3D11Texture2D_Release(backbuf);

  D3D11_MAPPED_SUBRESOURCE mapped;
  hr = ID3D11DeviceContext_Map(d->ctx, (ID3D11Resource *)staging, 0, D3D11_MAP_READ, 0, &mapped);
  if (FAILED(hr)) {
    ID3D11Texture2D_Release(staging);
    return 0;
  }
  int32_t w = (int32_t)desc.Width;
  int32_t h = (int32_t)desc.Height;
  size_t row_bytes = (size_t)w * 4;
  uint8_t *rgba = (uint8_t *)malloc(row_bytes * (size_t)h);
  if (!rgba) {
    ID3D11DeviceContext_Unmap(d->ctx, (ID3D11Resource *)staging, 0);
    ID3D11Texture2D_Release(staging);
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
  ID3D11Texture2D_Release(staging);
  *out_rgba = rgba;
  return 1;
}

#else
typedef int kgy_d3d11_iso_c_placeholder;
#endif /* _WIN32 */
