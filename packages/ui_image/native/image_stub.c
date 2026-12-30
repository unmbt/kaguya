#include "moonbit.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef COBJMACROS
#define COBJMACROS
#endif
#include <windows.h>
#include <objbase.h>
#include <wincodec.h>

static const GUID KGY_CLSID_WICImagingFactory = {
  0xcacaf262U, 0x9370U, 0x4615U, { 0xa1, 0x3b, 0x9f, 0x55, 0x39, 0xda, 0x4c, 0x0a }
};

static const GUID KGY_IID_IWICImagingFactory = {
  0xec5ec8a9U, 0xc395U, 0x4314U, { 0x9c, 0x77, 0x54, 0xd7, 0xa9, 0x35, 0xff, 0x70 }
};

static const GUID KGY_GUID_WICPixelFormat32bppRGBA = {
  0xf5c7ad2dU, 0x6a8dU, 0x43ddU, { 0xa7, 0xa8, 0xa2, 0x99, 0x35, 0x26, 0x1a, 0xe9 }
};

typedef HRESULT (WINAPI *KgyCoInitializeExFn)(LPVOID, DWORD);
typedef HRESULT (WINAPI *KgyCoCreateInstanceFn)(
  REFCLSID,
  LPUNKNOWN,
  DWORD,
  REFIID,
  LPVOID *
);
typedef void (WINAPI *KgyCoUninitializeFn)(void);

static HMODULE g_kgy_ole32 = NULL;
static KgyCoInitializeExFn g_kgy_co_init = NULL;
static KgyCoCreateInstanceFn g_kgy_co_create = NULL;
static KgyCoUninitializeFn g_kgy_co_uninit = NULL;

static int kaguya_img_load_ole32(void) {
  if (g_kgy_co_init && g_kgy_co_create) return 1;
  if (!g_kgy_ole32) {
    g_kgy_ole32 = LoadLibraryA("ole32.dll");
    if (!g_kgy_ole32) return 0;
  }
  g_kgy_co_init =
    (KgyCoInitializeExFn)(void *)GetProcAddress(g_kgy_ole32, "CoInitializeEx");
  g_kgy_co_create =
    (KgyCoCreateInstanceFn)(void *)GetProcAddress(g_kgy_ole32, "CoCreateInstance");
  g_kgy_co_uninit =
    (KgyCoUninitializeFn)(void *)GetProcAddress(g_kgy_ole32, "CoUninitialize");
  return (g_kgy_co_init && g_kgy_co_create) ? 1 : 0;
}
#endif

static char *kaguya_img_cstr(moonbit_bytes_t b) {
  int32_t len = Moonbit_array_length(b);
  char *s = (char *)malloc((size_t)len + 1);
  if (!s) return NULL;
  if (len > 0) memcpy(s, b, (size_t)len);
  s[len] = '\0';
  return s;
}

moonbit_bytes_t kaguya_img_read_file(moonbit_bytes_t path_b) {
  char *path = kaguya_img_cstr(path_b);
  if (!path) return moonbit_make_bytes(0, 0);
  FILE *f = fopen(path, "rb");
  free(path);
  if (!f) return moonbit_make_bytes(0, 0);
  if (fseek(f, 0, SEEK_END) != 0) {
    fclose(f);
    return moonbit_make_bytes(0, 0);
  }
  long sz = ftell(f);
  if (sz <= 0 || sz > 64 * 1024 * 1024) {
    fclose(f);
    return moonbit_make_bytes(0, 0);
  }
  fseek(f, 0, SEEK_SET);
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)sz, 0);
  size_t got = fread(out, 1, (size_t)sz, f);
  fclose(f);
  if ((long)got != sz) {
    return moonbit_make_bytes(0, 0);
  }
  return out;
}

int32_t kaguya_img_write_file(moonbit_bytes_t path_b, moonbit_bytes_t data_b) {
  char *path = kaguya_img_cstr(path_b);
  if (!path) return 0;
  FILE *f = fopen(path, "wb");
  free(path);
  if (!f) return 0;
  int32_t len = Moonbit_array_length(data_b);
  size_t written = (len > 0) ? fwrite(data_b, 1, (size_t)len, f) : 0;
  fclose(f);
  return ((int32_t)written == len) ? 1 : 0;
}

/*
 * Native OS image decoder (Windows Imaging Component: JPEG/PNG/WebP/GIF/BMP/TIFF).
 * Output payload: 8-byte little-endian header (width: int32, height: int32)
 * followed by width * height * 4 straight RGBA8 bytes.
 * Returns 0-length bytes on failure or unsupported platforms.
 */
moonbit_bytes_t kaguya_img_decode_native(
  moonbit_bytes_t encoded_b,
  int32_t max_w,
  int32_t max_h
) {
#if defined(_WIN32)
  int32_t encoded_len = Moonbit_array_length(encoded_b);
  if (encoded_len <= 0) {
    return moonbit_make_bytes(0, 0);
  }
  if (!kaguya_img_load_ole32()) {
    return moonbit_make_bytes(0, 0);
  }

  HRESULT hr_co = g_kgy_co_init(NULL, COINIT_APARTMENTTHREADED);
  int co_inited = (hr_co == S_OK || hr_co == S_FALSE) ? 1 : 0;
  if (FAILED(hr_co) && hr_co != RPC_E_CHANGED_MODE) {
    return moonbit_make_bytes(0, 0);
  }

  IWICImagingFactory *factory = NULL;
  IWICStream *stream = NULL;
  IWICBitmapDecoder *decoder = NULL;
  IWICBitmapFrameDecode *frame = NULL;
  IWICBitmapScaler *scaler = NULL;
  IWICFormatConverter *converter = NULL;
  IWICBitmapSource *source = NULL;
  moonbit_bytes_t result = NULL;
  moonbit_bytes_t out = NULL;
  UINT src_w = 0;
  UINT src_h = 0;
  UINT dst_w = 0;
  UINT dst_h = 0;
  UINT stride = 0;
  UINT buf_size = 0;
  uint64_t pixel_bytes = 0;
  int32_t out_len = 0;
  HRESULT hr = S_OK;

  hr = g_kgy_co_create(
    &KGY_CLSID_WICImagingFactory,
    NULL,
    CLSCTX_INPROC_SERVER,
    &KGY_IID_IWICImagingFactory,
    (LPVOID *)&factory
  );
  if (FAILED(hr) || !factory) goto cleanup;

  hr = IWICImagingFactory_CreateStream(factory, &stream);
  if (FAILED(hr) || !stream) goto cleanup;

  hr = IWICStream_InitializeFromMemory(
    stream,
    (WICInProcPointer)encoded_b,
    (DWORD)encoded_len
  );
  if (FAILED(hr)) goto cleanup;

  hr = IWICImagingFactory_CreateDecoderFromStream(
    factory,
    (IStream *)stream,
    NULL,
    WICDecodeMetadataCacheOnLoad,
    &decoder
  );
  if (FAILED(hr) || !decoder) goto cleanup;

  hr = IWICBitmapDecoder_GetFrame(decoder, 0, &frame);
  if (FAILED(hr) || !frame) goto cleanup;

  hr = IWICBitmapFrameDecode_GetSize(frame, &src_w, &src_h);
  if (FAILED(hr) || src_w == 0 || src_h == 0) goto cleanup;

  dst_w = src_w;
  dst_h = src_h;
  if ((max_w > 0 && src_w > (UINT)max_w) || (max_h > 0 && src_h > (UINT)max_h)) {
    double scale_w = (max_w > 0) ? ((double)max_w / (double)src_w) : 1.0;
    double scale_h = (max_h > 0) ? ((double)max_h / (double)src_h) : 1.0;
    double scale = (scale_w < scale_h) ? scale_w : scale_h;
    UINT scaled_w = (UINT)((double)src_w * scale + 0.5);
    UINT scaled_h = (UINT)((double)src_h * scale + 0.5);
    if (scaled_w < 1U) scaled_w = 1U;
    if (scaled_h < 1U) scaled_h = 1U;
    if (max_w > 0 && scaled_w > (UINT)max_w) scaled_w = (UINT)max_w;
    if (max_h > 0 && scaled_h > (UINT)max_h) scaled_h = (UINT)max_h;
    dst_w = scaled_w;
    dst_h = scaled_h;
  }

  pixel_bytes = (uint64_t)dst_w * (uint64_t)dst_h * 4ULL;
  if (pixel_bytes == 0ULL || pixel_bytes > 256ULL * 1024ULL * 1024ULL) {
    goto cleanup;
  }

  source = (IWICBitmapSource *)frame;
  if (dst_w != src_w || dst_h != src_h) {
    hr = IWICImagingFactory_CreateBitmapScaler(factory, &scaler);
    if (FAILED(hr) || !scaler) goto cleanup;
    hr = IWICBitmapScaler_Initialize(
      scaler,
      (IWICBitmapSource *)frame,
      dst_w,
      dst_h,
      WICBitmapInterpolationModeFant
    );
    if (FAILED(hr)) goto cleanup;
    source = (IWICBitmapSource *)scaler;
  }

  hr = IWICImagingFactory_CreateFormatConverter(factory, &converter);
  if (FAILED(hr) || !converter) goto cleanup;

  hr = IWICFormatConverter_Initialize(
    converter,
    source,
    &KGY_GUID_WICPixelFormat32bppRGBA,
    WICBitmapDitherTypeNone,
    NULL,
    0.0,
    WICBitmapPaletteTypeCustom
  );
  if (FAILED(hr)) goto cleanup;

  stride = dst_w * 4U;
  buf_size = (UINT)pixel_bytes;
  out_len = 8 + (int32_t)buf_size;
  out = moonbit_make_bytes(out_len, 0);
  if (!out) goto cleanup;

  out[0] = (uint8_t)(dst_w & 0xFFU);
  out[1] = (uint8_t)((dst_w >> 8) & 0xFFU);
  out[2] = (uint8_t)((dst_w >> 16) & 0xFFU);
  out[3] = (uint8_t)((dst_w >> 24) & 0xFFU);
  out[4] = (uint8_t)(dst_h & 0xFFU);
  out[5] = (uint8_t)((dst_h >> 8) & 0xFFU);
  out[6] = (uint8_t)((dst_h >> 16) & 0xFFU);
  out[7] = (uint8_t)((dst_h >> 24) & 0xFFU);

  hr = IWICFormatConverter_CopyPixels(
    converter,
    NULL,
    stride,
    buf_size,
    (BYTE *)(out + 8)
  );
  if (FAILED(hr)) {
    moonbit_decref(out);
    out = NULL;
    goto cleanup;
  }
  result = out;

cleanup:
  if (converter) IWICFormatConverter_Release(converter);
  if (scaler) IWICBitmapScaler_Release(scaler);
  if (frame) IWICBitmapFrameDecode_Release(frame);
  if (decoder) IWICBitmapDecoder_Release(decoder);
  if (stream) IWICStream_Release(stream);
  if (factory) IWICImagingFactory_Release(factory);
  if (co_inited && g_kgy_co_uninit) {
    g_kgy_co_uninit();
  }
  return result ? result : moonbit_make_bytes(0, 0);
#else
  (void)encoded_b;
  (void)max_w;
  (void)max_h;
  return moonbit_make_bytes(0, 0);
#endif
}
