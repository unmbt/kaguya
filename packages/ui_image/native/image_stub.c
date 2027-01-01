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
#elif defined(__linux__)
#include <dlfcn.h>

typedef void *(*KgyPixbufLoaderNewFn)(void);
typedef int (*KgyPixbufLoaderWriteFn)(void *, const uint8_t *, size_t, void **);
typedef int (*KgyPixbufLoaderCloseFn)(void *, void **);
typedef void *(*KgyPixbufLoaderGetPixbufFn)(void *);
typedef int (*KgyPixbufGetIntFn)(const void *);
typedef const uint8_t *(*KgyPixbufGetPixelsFn)(const void *);
typedef void *(*KgyPixbufScaleSimpleFn)(const void *, int, int, int);
typedef void (*KgyGObjectUnrefFn)(void *);
typedef uint8_t *(*KgyWebpDecodeRgbaFn)(const uint8_t *, size_t, int *, int *);
typedef void (*KgyWebpFreeFn)(void *);

typedef struct {
  int tried;
  int ok;
  void *lib_gdk;
  void *lib_gobj;
  KgyPixbufLoaderNewFn loader_new;
  KgyPixbufLoaderWriteFn loader_write;
  KgyPixbufLoaderCloseFn loader_close;
  KgyPixbufLoaderGetPixbufFn loader_get_pixbuf;
  KgyPixbufGetIntFn get_width;
  KgyPixbufGetIntFn get_height;
  KgyPixbufGetIntFn get_n_channels;
  KgyPixbufGetIntFn get_rowstride;
  KgyPixbufGetIntFn get_bits_per_sample;
  KgyPixbufGetPixelsFn get_pixels;
  KgyPixbufScaleSimpleFn scale_simple;
  KgyGObjectUnrefFn g_object_unref;
} KgyLinuxGdkPixbufApi;

typedef struct {
  int tried;
  int ok;
  void *lib_webp;
  KgyWebpDecodeRgbaFn decode_rgba;
  KgyWebpFreeFn webp_free;
} KgyLinuxWebpApi;

static KgyLinuxGdkPixbufApi g_kgy_pixbuf;
static KgyLinuxWebpApi g_kgy_webp;

static int kgy_linux_load_pixbuf(void) {
  if (g_kgy_pixbuf.tried) return g_kgy_pixbuf.ok;
  g_kgy_pixbuf.tried = 1;
  void *lg = dlopen("libgdk_pixbuf-2.0.so.0", RTLD_LAZY | RTLD_LOCAL);
  if (!lg) lg = dlopen("libgdk_pixbuf-2.0.so", RTLD_LAZY | RTLD_LOCAL);
  void *lo = dlopen("libgobject-2.0.so.0", RTLD_LAZY | RTLD_LOCAL);
  if (!lo) lo = dlopen("libgobject-2.0.so", RTLD_LAZY | RTLD_LOCAL);
  if (!lg || !lo) return 0;
  g_kgy_pixbuf.lib_gdk = lg;
  g_kgy_pixbuf.lib_gobj = lo;
  *(void **)(&g_kgy_pixbuf.loader_new) = dlsym(lg, "gdk_pixbuf_loader_new");
  *(void **)(&g_kgy_pixbuf.loader_write) = dlsym(lg, "gdk_pixbuf_loader_write");
  *(void **)(&g_kgy_pixbuf.loader_close) = dlsym(lg, "gdk_pixbuf_loader_close");
  *(void **)(&g_kgy_pixbuf.loader_get_pixbuf) = dlsym(lg, "gdk_pixbuf_loader_get_pixbuf");
  *(void **)(&g_kgy_pixbuf.get_width) = dlsym(lg, "gdk_pixbuf_get_width");
  *(void **)(&g_kgy_pixbuf.get_height) = dlsym(lg, "gdk_pixbuf_get_height");
  *(void **)(&g_kgy_pixbuf.get_n_channels) = dlsym(lg, "gdk_pixbuf_get_n_channels");
  *(void **)(&g_kgy_pixbuf.get_rowstride) = dlsym(lg, "gdk_pixbuf_get_rowstride");
  *(void **)(&g_kgy_pixbuf.get_bits_per_sample) = dlsym(lg, "gdk_pixbuf_get_bits_per_sample");
  *(void **)(&g_kgy_pixbuf.get_pixels) = dlsym(lg, "gdk_pixbuf_get_pixels");
  *(void **)(&g_kgy_pixbuf.scale_simple) = dlsym(lg, "gdk_pixbuf_scale_simple");
  *(void **)(&g_kgy_pixbuf.g_object_unref) = dlsym(lo, "g_object_unref");
  if (!g_kgy_pixbuf.loader_new || !g_kgy_pixbuf.loader_write ||
      !g_kgy_pixbuf.loader_close || !g_kgy_pixbuf.loader_get_pixbuf ||
      !g_kgy_pixbuf.get_width || !g_kgy_pixbuf.get_height ||
      !g_kgy_pixbuf.get_n_channels || !g_kgy_pixbuf.get_rowstride ||
      !g_kgy_pixbuf.get_pixels || !g_kgy_pixbuf.g_object_unref) {
    return 0;
  }
  g_kgy_pixbuf.ok = 1;
  return 1;
}

static int kgy_linux_load_webp(void) {
  if (g_kgy_webp.tried) return g_kgy_webp.ok;
  g_kgy_webp.tried = 1;
  void *lw = dlopen("libwebp.so.7", RTLD_LAZY | RTLD_LOCAL);
  if (!lw) lw = dlopen("libwebp.so.6", RTLD_LAZY | RTLD_LOCAL);
  if (!lw) lw = dlopen("libwebp.so", RTLD_LAZY | RTLD_LOCAL);
  if (!lw) return 0;
  g_kgy_webp.lib_webp = lw;
  *(void **)(&g_kgy_webp.decode_rgba) = dlsym(lw, "WebPDecodeRGBA");
  *(void **)(&g_kgy_webp.webp_free) = dlsym(lw, "WebPFree");
  if (!g_kgy_webp.decode_rgba) return 0;
  g_kgy_webp.ok = 1;
  return 1;
}

static void kgy_compute_scaled_dims(
  int32_t src_w,
  int32_t src_h,
  int32_t max_w,
  int32_t max_h,
  int32_t *out_w,
  int32_t *out_h
) {
  int32_t dst_w = src_w;
  int32_t dst_h = src_h;
  if ((max_w > 0 && src_w > max_w) || (max_h > 0 && src_h > max_h)) {
    double sw = (max_w > 0) ? ((double)max_w / (double)src_w) : 1.0;
    double sh = (max_h > 0) ? ((double)max_h / (double)src_h) : 1.0;
    double s = (sw < sh) ? sw : sh;
    int32_t w = (int32_t)((double)src_w * s + 0.5);
    int32_t h = (int32_t)((double)src_h * s + 0.5);
    if (w < 1) w = 1;
    if (h < 1) h = 1;
    if (max_w > 0 && w > max_w) w = max_w;
    if (max_h > 0 && h > max_h) h = max_h;
    dst_w = w;
    dst_h = h;
  }
  *out_w = dst_w;
  *out_h = dst_h;
}

static moonbit_bytes_t kgy_pack_rgba_scaled(
  const uint8_t *src,
  int32_t src_w,
  int32_t src_h,
  int32_t src_stride,
  int32_t src_ch,
  int32_t dst_w,
  int32_t dst_h
) {
  uint64_t pixel_bytes = (uint64_t)dst_w * (uint64_t)dst_h * 4ULL;
  if (pixel_bytes == 0ULL || pixel_bytes > 256ULL * 1024ULL * 1024ULL) {
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes(8 + (int32_t)pixel_bytes, 0);
  if (!out) return moonbit_make_bytes(0, 0);
  out[0] = (uint8_t)(dst_w & 0xFF);
  out[1] = (uint8_t)((dst_w >> 8) & 0xFF);
  out[2] = (uint8_t)((dst_w >> 16) & 0xFF);
  out[3] = (uint8_t)((dst_w >> 24) & 0xFF);
  out[4] = (uint8_t)(dst_h & 0xFF);
  out[5] = (uint8_t)((dst_h >> 8) & 0xFF);
  out[6] = (uint8_t)((dst_h >> 16) & 0xFF);
  out[7] = (uint8_t)((dst_h >> 24) & 0xFF);
  uint8_t *dst = (uint8_t *)(out + 8);
  if (dst_w == src_w && dst_h == src_h) {
    for (int32_t y = 0; y < dst_h; y++) {
      const uint8_t *row = src + (size_t)y * (size_t)src_stride;
      uint8_t *drow = dst + (size_t)y * (size_t)dst_w * 4U;
      if (src_ch == 4) {
        memcpy(drow, row, (size_t)dst_w * 4U);
      } else {
        for (int32_t x = 0; x < dst_w; x++) {
          drow[x * 4 + 0] = row[x * src_ch + 0];
          drow[x * 4 + 1] = row[x * src_ch + 1];
          drow[x * 4 + 2] = row[x * src_ch + 2];
          drow[x * 4 + 3] = 255;
        }
      }
    }
  } else {
    for (int32_t y = 0; y < dst_h; y++) {
      double fy = ((double)y + 0.5) * (double)src_h / (double)dst_h - 0.5;
      int32_t y0 = (int32_t)fy;
      if (fy < 0.0) y0 = 0;
      if (y0 >= src_h) y0 = src_h - 1;
      int32_t y1 = (y0 + 1 < src_h) ? (y0 + 1) : y0;
      double wy = fy - (double)y0;
      if (wy < 0.0) wy = 0.0;
      if (wy > 1.0) wy = 1.0;
      const uint8_t *r0 = src + (size_t)y0 * (size_t)src_stride;
      const uint8_t *r1 = src + (size_t)y1 * (size_t)src_stride;
      uint8_t *drow = dst + (size_t)y * (size_t)dst_w * 4U;
      for (int32_t x = 0; x < dst_w; x++) {
        double fx = ((double)x + 0.5) * (double)src_w / (double)dst_w - 0.5;
        int32_t x0 = (int32_t)fx;
        if (fx < 0.0) x0 = 0;
        if (x0 >= src_w) x0 = src_w - 1;
        int32_t x1 = (x0 + 1 < src_w) ? (x0 + 1) : x0;
        double wx = fx - (double)x0;
        if (wx < 0.0) wx = 0.0;
        if (wx > 1.0) wx = 1.0;
        const uint8_t *p00 = r0 + (size_t)x0 * (size_t)src_ch;
        const uint8_t *p10 = r0 + (size_t)x1 * (size_t)src_ch;
        const uint8_t *p01 = r1 + (size_t)x0 * (size_t)src_ch;
        const uint8_t *p11 = r1 + (size_t)x1 * (size_t)src_ch;
        for (int c = 0; c < 4; c++) {
          double v00 = (c < src_ch) ? (double)p00[c] : 255.0;
          double v10 = (c < src_ch) ? (double)p10[c] : 255.0;
          double v01 = (c < src_ch) ? (double)p01[c] : 255.0;
          double v11 = (c < src_ch) ? (double)p11[c] : 255.0;
          double top = v00 + (v10 - v00) * wx;
          double bot = v01 + (v11 - v01) * wx;
          int iv = (int)(top + (bot - top) * wy + 0.5);
          if (iv < 0) iv = 0;
          if (iv > 255) iv = 255;
          drow[x * 4 + c] = (uint8_t)iv;
        }
      }
    }
  }
  return out;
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

  static IWICImagingFactory *g_kgy_wic_factory = NULL;
  static int g_kgy_wic_com_ready = 0;
  if (!g_kgy_wic_com_ready) {
    HRESULT hr_co = g_kgy_co_init(NULL, COINIT_APARTMENTTHREADED);
    if (FAILED(hr_co) && hr_co != RPC_E_CHANGED_MODE) {
      return moonbit_make_bytes(0, 0);
    }
    g_kgy_wic_com_ready = 1;
  }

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

  if (!g_kgy_wic_factory) {
    hr = g_kgy_co_create(
      &KGY_CLSID_WICImagingFactory,
      NULL,
      CLSCTX_INPROC_SERVER,
      &KGY_IID_IWICImagingFactory,
      (LPVOID *)&g_kgy_wic_factory
    );
    if (FAILED(hr) || !g_kgy_wic_factory) {
      g_kgy_wic_factory = NULL;
      goto cleanup;
    }
  }
  IWICImagingFactory *factory = g_kgy_wic_factory;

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
  return result ? result : moonbit_make_bytes(0, 0);
#elif defined(__linux__)
  int32_t encoded_len = Moonbit_array_length(encoded_b);
  if (encoded_len <= 0) {
    return moonbit_make_bytes(0, 0);
  }
  /* Fast path for WebP via libwebp when available (works even without webp-pixbuf-loader). */
  if (encoded_len >= 12 &&
      memcmp(encoded_b, "RIFF", 4) == 0 &&
      memcmp(encoded_b + 8, "WEBP", 4) == 0 &&
      kgy_linux_load_webp()) {
    int w = 0, h = 0;
    uint8_t *rgba = g_kgy_webp.decode_rgba((const uint8_t *)encoded_b, (size_t)encoded_len, &w, &h);
    if (rgba && w > 0 && h > 0) {
      int32_t dst_w = w, dst_h = h;
      kgy_compute_scaled_dims(w, h, max_w, max_h, &dst_w, &dst_h);
      moonbit_bytes_t out = kgy_pack_rgba_scaled(rgba, w, h, w * 4, 4, dst_w, dst_h);
      if (g_kgy_webp.webp_free) g_kgy_webp.webp_free(rgba);
      else free(rgba);
      return out;
    }
    if (rgba) {
      if (g_kgy_webp.webp_free) g_kgy_webp.webp_free(rgba);
      else free(rgba);
    }
  }
  if (kgy_linux_load_pixbuf()) {
    void *loader = g_kgy_pixbuf.loader_new();
    if (loader) {
      int w_ok = g_kgy_pixbuf.loader_write(loader, (const uint8_t *)encoded_b, (size_t)encoded_len, NULL);
      int c_ok = g_kgy_pixbuf.loader_close(loader, NULL);
      void *pb = (w_ok && c_ok) ? g_kgy_pixbuf.loader_get_pixbuf(loader) : NULL;
      if (pb) {
        int32_t src_w = g_kgy_pixbuf.get_width(pb);
        int32_t src_h = g_kgy_pixbuf.get_height(pb);
        int32_t nch = g_kgy_pixbuf.get_n_channels(pb);
        int32_t bps = g_kgy_pixbuf.get_bits_per_sample ? g_kgy_pixbuf.get_bits_per_sample(pb) : 8;
        if (src_w > 0 && src_h > 0 && (nch == 3 || nch == 4) && bps == 8) {
          int32_t dst_w = src_w, dst_h = src_h;
          kgy_compute_scaled_dims(src_w, src_h, max_w, max_h, &dst_w, &dst_h);
          void *scaled = NULL;
          void *use_pb = pb;
          if ((dst_w != src_w || dst_h != src_h) && g_kgy_pixbuf.scale_simple) {
            /* GDK_INTERP_BILINEAR = 2 */
            scaled = g_kgy_pixbuf.scale_simple(pb, dst_w, dst_h, 2);
            if (scaled) use_pb = scaled;
          }
          int32_t uw = g_kgy_pixbuf.get_width(use_pb);
          int32_t uh = g_kgy_pixbuf.get_height(use_pb);
          int32_t uch = g_kgy_pixbuf.get_n_channels(use_pb);
          int32_t ustride = g_kgy_pixbuf.get_rowstride(use_pb);
          const uint8_t *px = g_kgy_pixbuf.get_pixels(use_pb);
          moonbit_bytes_t out = px
            ? kgy_pack_rgba_scaled(px, uw, uh, ustride, uch, dst_w, dst_h)
            : moonbit_make_bytes(0, 0);
          if (scaled) g_kgy_pixbuf.g_object_unref(scaled);
          g_kgy_pixbuf.g_object_unref(loader);
          return out;
        }
      }
      g_kgy_pixbuf.g_object_unref(loader);
    }
  }
  return moonbit_make_bytes(0, 0);
#else
  (void)encoded_b;
  (void)max_w;
  (void)max_h;
  return moonbit_make_bytes(0, 0);
#endif
}
