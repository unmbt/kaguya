#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "moonbit.h"
#include "kaguya_window_internal.h"

#if defined(_WIN32)
#if defined(_MSC_VER)
#pragma comment(lib, "gdi32.lib")
#endif
#elif defined(__linux__)
#include <dlfcn.h>
#endif

#if defined(_WIN32)
typedef struct {
  int32_t px_height;
  int32_t weight;
  int32_t family_kind; /* 0=Segoe UI, 1=Microsoft YaHei UI, 3=Monospace */
  HFONT hfont;
} KgyFontCacheEntry;

#define KGY_FONT_CACHE_CAP 24

static HDC g_kgy_text_dc = NULL;
static HBITMAP g_kgy_text_bmp = NULL;
static uint32_t *g_kgy_text_bits = NULL;
static int32_t g_kgy_text_dib_w = 0;
static int32_t g_kgy_text_dib_h = 0;
static KgyFontCacheEntry g_kgy_font_cache[KGY_FONT_CACHE_CAP];
static int32_t g_kgy_font_cache_next = 0;

static int kgy_ensure_text_surface(int32_t min_w, int32_t min_h) {
  if (!g_kgy_text_dc) {
    g_kgy_text_dc = CreateCompatibleDC(NULL);
    if (!g_kgy_text_dc) return 0;
    SetBkMode(g_kgy_text_dc, TRANSPARENT);
    SetTextColor(g_kgy_text_dc, RGB(255, 255, 255));
  }
  int32_t target_w = min_w < 64 ? 64 : min_w;
  int32_t target_h = min_h < 64 ? 64 : min_h;
  if (g_kgy_text_bmp && g_kgy_text_dib_w >= target_w && g_kgy_text_dib_h >= target_h) {
    return 1;
  }
  if (g_kgy_text_bmp) {
    DeleteObject(g_kgy_text_bmp);
    g_kgy_text_bmp = NULL;
    g_kgy_text_bits = NULL;
    g_kgy_text_dib_w = 0;
    g_kgy_text_dib_h = 0;
  }
  BITMAPINFO bmi;
  memset(&bmi, 0, sizeof(bmi));
  bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bmi.bmiHeader.biWidth = target_w;
  bmi.bmiHeader.biHeight = -target_h;
  bmi.bmiHeader.biPlanes = 1;
  bmi.bmiHeader.biBitCount = 32;
  bmi.bmiHeader.biCompression = BI_RGB;
  void *bits = NULL;
  HBITMAP bmp = CreateDIBSection(g_kgy_text_dc, &bmi, DIB_RGB_COLORS, &bits, NULL, 0);
  if (!bmp || !bits) {
    if (bmp) DeleteObject(bmp);
    return 0;
  }
  SelectObject(g_kgy_text_dc, bmp);
  g_kgy_text_bmp = bmp;
  g_kgy_text_bits = (uint32_t *)bits;
  g_kgy_text_dib_w = target_w;
  g_kgy_text_dib_h = target_h;
  return 1;
}

static const wchar_t *kgy_win_mono_face_name(void) {
  static int probed = 0;
  static const wchar_t *chosen = L"Consolas";
  if (!probed) {
    probed = 1;
    HDC dc = CreateCompatibleDC(NULL);
    if (dc) {
      HFONT hf = CreateFontW(
        -16, 0, 0, 0, 400, FALSE, FALSE, FALSE,
        DEFAULT_CHARSET, OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS,
        DEFAULT_QUALITY, FIXED_PITCH | FF_MODERN, L"Cascadia Mono"
      );
      if (hf) {
        HGDIOBJ old = SelectObject(dc, hf);
        wchar_t actual[64];
        memset(actual, 0, sizeof(actual));
        if (GetTextFaceW(dc, 64, actual) > 0 && wcscmp(actual, L"Cascadia Mono") == 0) {
          chosen = L"Cascadia Mono";
        }
        SelectObject(dc, old);
        DeleteObject(hf);
      }
      DeleteDC(dc);
    }
  }
  return chosen;
}

static HFONT kgy_get_cached_font(int32_t px_height, int32_t weight, int32_t family_kind) {
  for (int32_t i = 0; i < KGY_FONT_CACHE_CAP; i++) {
    if (g_kgy_font_cache[i].hfont &&
        g_kgy_font_cache[i].px_height == px_height &&
        g_kgy_font_cache[i].weight == weight &&
        g_kgy_font_cache[i].family_kind == family_kind) {
      return g_kgy_font_cache[i].hfont;
    }
  }
  const wchar_t *face = family_kind == 3
    ? kgy_win_mono_face_name()
    : (family_kind == 1 ? L"Microsoft YaHei UI" : L"Segoe UI");
  DWORD pitch_fam = family_kind == 3 ? (FIXED_PITCH | FF_MODERN) : (DEFAULT_PITCH | FF_DONTCARE);
  HFONT hfont = CreateFontW(
    -px_height,
    0, 0, 0,
    weight,
    FALSE, FALSE, FALSE,
    DEFAULT_CHARSET,
    OUT_TT_PRECIS,
    CLIP_DEFAULT_PRECIS,
    6, /* CLEARTYPE_NATURAL_QUALITY: smooth vector outlines, no jagged CJK bitmaps */
    pitch_fam,
    face
  );
  if (!hfont) return NULL;
  int32_t slot = g_kgy_font_cache_next % KGY_FONT_CACHE_CAP;
  g_kgy_font_cache_next++;
  if (g_kgy_font_cache[slot].hfont) {
    DeleteObject(g_kgy_font_cache[slot].hfont);
  }
  g_kgy_font_cache[slot].px_height = px_height;
  g_kgy_font_cache[slot].weight = weight;
  g_kgy_font_cache[slot].family_kind = family_kind;
  g_kgy_font_cache[slot].hfont = hfont;
  return hfont;
}

/*
 * Dynamic DirectWrite + Direct2D text shaping & color Emoji rasterizer (zero extra link libs).
 * Loaded lazily from dwrite.dll + d2d1.dll; falls back to GDI automatically if unavailable.
 */
typedef struct {
  float left;
  float top;
  float width;
  float widthIncludingTrailingWhitespace;
  float height;
  float layoutWidth;
  float layoutHeight;
  uint32_t maxBidiReorderingDepth;
  uint32_t lineCount;
} KgyDWriteTextMetrics;

typedef struct {
  uint32_t length;
  uint32_t trailingWhitespaceLength;
  uint32_t newlineLength;
  float height;
  float baseline;
  int32_t isTrimmed;
} KgyDWriteLineMetrics;

typedef struct {
  float r, g, b, a;
} KgyD2DColorF;

typedef struct {
  float x, y;
} KgyD2DPoint2F;

typedef struct {
  uint32_t format;
  uint32_t alphaMode;
} KgyD2DPixelFormat;

typedef struct {
  uint32_t type;
  KgyD2DPixelFormat pixelFormat;
  float dpiX;
  float dpiY;
  uint32_t usage;
  uint32_t minLevel;
} KgyD2DRenderTargetProps;

typedef struct {
  void **vtbl;
} KgyComObj;

typedef HRESULT (WINAPI *KgyDWriteCreateFactoryFn)(int32_t, const GUID *, void **);
typedef HRESULT (WINAPI *KgyD2D1CreateFactoryFn)(int32_t, const GUID *, const void *, void **);

typedef struct {
  int32_t px_height_tenths;
  int32_t weight;
  int32_t family_kind; /* 0=Segoe UI, 1=Microsoft YaHei UI, 2=Segoe UI Emoji, 3=Monospace */
  void *fmt;
} KgyDWriteFmtEntry;

#define KGY_DWRITE_FMT_CAP 32

typedef struct {
  int tried;
  int ok;
  HMODULE dwrite_mod;
  HMODULE d2d1_mod;
  void *dw_factory;
  void *d2d_factory;
  void *dc_rt;
  void *white_brush;
  KgyDWriteFmtEntry fmts[KGY_DWRITE_FMT_CAP];
  int32_t fmt_next;
} KgyWinDWriteState;

static KgyWinDWriteState g_kgy_dw;

static void kgy_com_release(void *p) {
  if (!p) return;
  KgyComObj *o = (KgyComObj *)p;
  typedef ULONG (STDMETHODCALLTYPE *ReleaseFn)(void *);
  ((ReleaseFn)o->vtbl[2])(p);
}

static int kgy_win_dwrite_init(void) {
  if (g_kgy_dw.tried) return g_kgy_dw.ok;
  g_kgy_dw.tried = 1;
  g_kgy_dw.dwrite_mod = LoadLibraryW(L"dwrite.dll");
  g_kgy_dw.d2d1_mod = LoadLibraryW(L"d2d1.dll");
  if (!g_kgy_dw.dwrite_mod || !g_kgy_dw.d2d1_mod) return 0;

  KgyDWriteCreateFactoryFn p_dw_create =
    (KgyDWriteCreateFactoryFn)(void *)GetProcAddress(g_kgy_dw.dwrite_mod, "DWriteCreateFactory");
  KgyD2D1CreateFactoryFn p_d2d_create =
    (KgyD2D1CreateFactoryFn)(void *)GetProcAddress(g_kgy_dw.d2d1_mod, "D2D1CreateFactory");
  if (!p_dw_create || !p_d2d_create) return 0;

  /* IID_IDWriteFactory = {b859ee5a-d838-4b5b-a2e8-1adc7d93db48} */
  static const GUID kIidDWriteFactory = {
    0xb859ee5aU, 0xd838U, 0x4b5bU, { 0xa2, 0xe8, 0x1a, 0xdc, 0x7d, 0x93, 0xdb, 0x48 }
  };
  /* IID_ID2D1Factory = {06152247-6f50-465a-9245-118bfd3b6007} */
  static const GUID kIidD2D1Factory = {
    0x06152247U, 0x6f50U, 0x465aU, { 0x92, 0x45, 0x11, 0x8b, 0xfd, 0x3b, 0x60, 0x07 }
  };

  if (FAILED(p_dw_create(0 /* DWRITE_FACTORY_TYPE_SHARED */, &kIidDWriteFactory, &g_kgy_dw.dw_factory)) || !g_kgy_dw.dw_factory) {
    return 0;
  }
  if (FAILED(p_d2d_create(0 /* D2D1_FACTORY_TYPE_SINGLE_THREADED */, &kIidD2D1Factory, NULL, &g_kgy_dw.d2d_factory)) || !g_kgy_dw.d2d_factory) {
    return 0;
  }

  KgyD2DRenderTargetProps props;
  memset(&props, 0, sizeof(props));
  props.type = 1; /* D2D1_RENDER_TARGET_TYPE_SOFTWARE */
  props.pixelFormat.format = 87; /* DXGI_FORMAT_B8G8R8A8_UNORM */
  props.pixelFormat.alphaMode = 1; /* D2D1_ALPHA_MODE_PREMULTIPLIED */
  props.dpiX = 96.0f;
  props.dpiY = 96.0f;
  typedef HRESULT (STDMETHODCALLTYPE *CreateDCRTFn)(void *, const KgyD2DRenderTargetProps *, void **);
  KgyComObj *d2d_f = (KgyComObj *)g_kgy_dw.d2d_factory;
  if (FAILED(((CreateDCRTFn)d2d_f->vtbl[16])(g_kgy_dw.d2d_factory, &props, &g_kgy_dw.dc_rt)) || !g_kgy_dw.dc_rt) {
    return 0;
  }

  KgyComObj *rt = (KgyComObj *)g_kgy_dw.dc_rt;
  typedef void (STDMETHODCALLTYPE *SetTextAAModeFn)(void *, uint32_t);
  ((SetTextAAModeFn)rt->vtbl[34])(g_kgy_dw.dc_rt, 2U /* D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE */);

  KgyD2DColorF white = { 1.0f, 1.0f, 1.0f, 1.0f };
  typedef HRESULT (STDMETHODCALLTYPE *CreateBrushFn)(void *, const KgyD2DColorF *, const void *, void **);
  if (FAILED(((CreateBrushFn)rt->vtbl[8])(g_kgy_dw.dc_rt, &white, NULL, &g_kgy_dw.white_brush)) || !g_kgy_dw.white_brush) {
    return 0;
  }
  g_kgy_dw.ok = 1;
  return 1;
}

static void *kgy_win_dwrite_get_format(float font_size, int32_t weight, int32_t family_kind) {
  int32_t key_sz = (int32_t)(font_size * 10.0f + 0.5f);
  for (int32_t i = 0; i < KGY_DWRITE_FMT_CAP; i++) {
    if (g_kgy_dw.fmts[i].fmt &&
        g_kgy_dw.fmts[i].px_height_tenths == key_sz &&
        g_kgy_dw.fmts[i].weight == weight &&
        g_kgy_dw.fmts[i].family_kind == family_kind) {
      return g_kgy_dw.fmts[i].fmt;
    }
  }
  const wchar_t *family = family_kind == 3
    ? kgy_win_mono_face_name()
    : (family_kind == 2
        ? L"Segoe UI Emoji"
        : (family_kind == 1 ? L"Microsoft YaHei UI" : L"Segoe UI"));
  void *fmt = NULL;
  typedef HRESULT (STDMETHODCALLTYPE *CreateTextFormatFn)(
    void *, const wchar_t *, void *, int32_t, int32_t, int32_t, float, const wchar_t *, void **
  );
  KgyComObj *dwf = (KgyComObj *)g_kgy_dw.dw_factory;
  HRESULT hr = ((CreateTextFormatFn)dwf->vtbl[15])(
    g_kgy_dw.dw_factory, family, NULL, weight, 0 /* NORMAL */, 5 /* NORMAL */, font_size, L"en-us", &fmt
  );
  if (FAILED(hr) || !fmt) return NULL;
  typedef HRESULT (STDMETHODCALLTYPE *SetWordWrappingFn)(void *, int32_t);
  ((SetWordWrappingFn)((KgyComObj *)fmt)->vtbl[5])(fmt, 1 /* DWRITE_WORD_WRAPPING_NO_WRAP */);
  int32_t slot = g_kgy_dw.fmt_next % KGY_DWRITE_FMT_CAP;
  g_kgy_dw.fmt_next++;
  if (g_kgy_dw.fmts[slot].fmt) kgy_com_release(g_kgy_dw.fmts[slot].fmt);
  g_kgy_dw.fmts[slot].px_height_tenths = key_sz;
  g_kgy_dw.fmts[slot].weight = weight;
  g_kgy_dw.fmts[slot].family_kind = family_kind;
  g_kgy_dw.fmts[slot].fmt = fmt;
  return fmt;
}

static int kgy_is_emoji_utf16(const wchar_t *wbuf, int wlen) {
  for (int i = 0; i < wlen; i++) {
    uint32_t cp = (uint32_t)wbuf[i];
    if (cp >= 0xD800U && cp <= 0xDBFFU && i + 1 < wlen) {
      uint32_t lo = (uint32_t)wbuf[i + 1];
      if (lo >= 0xDC00U && lo <= 0xDFFFU) {
        cp = 0x10000U + ((cp - 0xD800U) << 10) + (lo - 0xDC00U);
        i++;
      }
    }
    if ((cp >= 0x1F300U && cp <= 0x1FAFFU) ||
        (cp >= 0x2600U && cp <= 0x27BFU) ||
        (cp >= 0x1F1E6U && cp <= 0x1F1FFU) ||
        cp == 0xFE0FU || cp == 0x200DU) {
      return 1;
    }
  }
  return 0;
}
#elif defined(__linux__)
/*
 * Linux Fontconfig + FreeType2 anti-aliased vector glyph rasterizer (dlopen, zero -dev headers).
 * Automatically resolves Latin (Noto Sans / DejaVu Sans) & CJK (Noto Sans CJK SC) Regular/Bold
 * including TrueType collections (.ttc) and named Variable Font instances, with atexit cleanup.
 */
typedef signed long   KgyFTLong;
typedef unsigned long KgyFTULong;
typedef signed long   KgyFTFixed;
typedef signed long   KgyFTPos;
typedef int           KgyFTError;
typedef unsigned int  KgyFTUInt;
typedef signed int    KgyFTInt;
typedef signed short  KgyFTShort;
typedef unsigned short KgyFTUShort;
typedef int           KgyFTInt32;

#define KGY_FT_LOAD_RENDER        (1 << 2)
#define KGY_FT_LOAD_COLOR         (1 << 20)
#define KGY_FT_LOAD_TARGET_NORMAL 0
#define KGY_FT_PIXEL_MODE_MONO    1
#define KGY_FT_PIXEL_MODE_GRAY    2
#define KGY_FT_PIXEL_MODE_BGRA    7

/* HarfBuzz opaque ABI types (dlopen libharfbuzz.so.0, zero -dev headers). */
typedef struct {
  uint32_t codepoint;
  uint32_t mask;
  uint32_t cluster;
  uint32_t var1;
  uint32_t var2;
} KgyHbGlyphInfo;

typedef struct {
  int32_t x_advance;
  int32_t y_advance;
  int32_t x_offset;
  int32_t y_offset;
  uint32_t var;
} KgyHbGlyphPos;

/* Minimal Cairo ABI types for Linux COLRv1 vector color Emoji rasterization (dlopen libcairo.so.2). */
typedef struct {
  unsigned long index;
  double x;
  double y;
} KgyCairoGlyph;

typedef struct {
  KgyFTPos x;
  KgyFTPos y;
} KgyFTVector;

typedef struct {
  KgyFTPos xMin, yMin;
  KgyFTPos xMax, yMax;
} KgyFTBBox;

typedef struct {
  KgyFTPos width;
  KgyFTPos height;
  KgyFTPos horiBearingX;
  KgyFTPos horiBearingY;
  KgyFTPos horiAdvance;
  KgyFTPos vertBearingX;
  KgyFTPos vertBearingY;
  KgyFTPos vertAdvance;
} KgyFTGlyphMetrics;

typedef struct {
  unsigned int   rows;
  unsigned int   width;
  int            pitch;
  unsigned char *buffer;
  unsigned short num_grays;
  unsigned char  pixel_mode;
  unsigned char  palette_mode;
  void          *palette;
} KgyFTBitmap;

typedef struct {
  void *data;
  void (*finalizer)(void *);
} KgyFTGeneric;

typedef struct KgyFTGlyphSlotRec_ {
  void               *library;
  void               *face;
  void               *next;
  KgyFTUInt           glyph_index;
  KgyFTGeneric        generic;
  KgyFTGlyphMetrics   metrics;
  KgyFTFixed          linearHoriAdvance;
  KgyFTFixed          linearVertAdvance;
  KgyFTVector         advance;
  unsigned int        format;
  KgyFTBitmap         bitmap;
  KgyFTInt            bitmap_left;
  KgyFTInt            bitmap_top;
} KgyFTGlyphSlotRec;

typedef struct KgyFTFaceRec_ {
  KgyFTLong          num_faces;
  KgyFTLong          face_index;
  KgyFTLong          face_flags;
  KgyFTLong          style_flags;
  KgyFTLong          num_glyphs;
  char              *family_name;
  char              *style_name;
  KgyFTInt           num_fixed_sizes;
  void              *available_sizes;
  KgyFTInt           num_charmaps;
  void             **charmaps;
  KgyFTGeneric       generic;
  KgyFTBBox          bbox;
  KgyFTUShort        units_per_EM;
  KgyFTShort         ascender;
  KgyFTShort         descender;
  KgyFTShort         height;
  KgyFTShort         max_advance_width;
  KgyFTShort         max_advance_height;
  KgyFTShort         underline_position;
  KgyFTShort         underline_thickness;
  KgyFTGlyphSlotRec *glyph;
} KgyFTFaceRec;

typedef struct {
  int tried;
  int ok;
  int hb_ok;
  int cairo_ok;
  void *ft_so;
  void *fc_so;
  void *hb_so;
  void *cairo_so;
  void *ft_lib;
  /* 8 slots: [0]=latin-reg, [1]=latin-bold, [2]=cjk-reg, [3]=cjk-bold, [4]=color-emoji, [5]=mono-emoji, [6]=mono-reg, [7]=mono-bold */
  KgyFTFaceRec *faces[8];
  int32_t face_px[8];
  KgyFTError (*FT_Init_FreeType)(void **);
  KgyFTError (*FT_Done_FreeType)(void *);
  KgyFTError (*FT_New_Face)(void *, const char *, KgyFTLong, KgyFTFaceRec **);
  KgyFTError (*FT_Done_Face)(KgyFTFaceRec *);
  KgyFTError (*FT_Set_Pixel_Sizes)(KgyFTFaceRec *, KgyFTUInt, KgyFTUInt);
  KgyFTError (*FT_Select_Size)(KgyFTFaceRec *, KgyFTInt);
  KgyFTUInt  (*FT_Get_Char_Index)(KgyFTFaceRec *, KgyFTULong);
  KgyFTError (*FT_Load_Glyph)(KgyFTFaceRec *, KgyFTUInt, KgyFTInt32);
  int   (*FcInit)(void);
  void  (*FcFini)(void);
  void *(*FcNameParse)(const unsigned char *);
  int   (*FcConfigSubstitute)(void *, void *, int);
  void  (*FcDefaultSubstitute)(void *);
  void *(*FcFontMatch)(void *, void *, int *);
  int   (*FcPatternGetString)(const void *, const char *, int, unsigned char **);
  int   (*FcPatternGetInteger)(const void *, const char *, int, int *);
  void  (*FcPatternDestroy)(void *);
  /* Optional HarfBuzz OpenType shaping */
  void *(*hb_ft_font_create_referenced)(KgyFTFaceRec *);
  void *(*hb_ft_font_create)(KgyFTFaceRec *, void *);
  void  (*hb_font_destroy)(void *);
  void *(*hb_buffer_create)(void);
  void  (*hb_buffer_destroy)(void *);
  void  (*hb_buffer_add_utf8)(void *, const char *, int, unsigned int, int);
  void  (*hb_buffer_guess_segment_properties)(void *);
  void  (*hb_shape)(void *, void *, const void *, unsigned int);
  KgyHbGlyphInfo *(*hb_buffer_get_glyph_infos)(void *, unsigned int *);
  KgyHbGlyphPos  *(*hb_buffer_get_glyph_positions)(void *, unsigned int *);
  /* Optional Cairo COLRv1 color Emoji rasterization */
  void *(*cairo_image_surface_create)(int, int, int);
  void  (*cairo_surface_destroy)(void *);
  void  (*cairo_surface_flush)(void *);
  unsigned char *(*cairo_image_surface_get_data)(void *);
  int   (*cairo_image_surface_get_stride)(void *);
  void *(*cairo_create)(void *);
  void  (*cairo_destroy)(void *);
  void *(*cairo_ft_font_face_create_for_ft_face)(KgyFTFaceRec *, int);
  void  (*cairo_set_font_face)(void *, void *);
  void  (*cairo_font_face_destroy)(void *);
  void  (*cairo_set_font_size)(void *, double);
  void  (*cairo_show_glyphs)(void *, const KgyCairoGlyph *, int);
} KgyLinuxTextState;

static KgyLinuxTextState g_kgy_linux_text;

static void kgy_linux_text_shutdown(void) {
  if (!g_kgy_linux_text.ok) return;
  for (int i = 0; i < 8; i++) {
    if (g_kgy_linux_text.faces[i] && g_kgy_linux_text.FT_Done_Face) {
      g_kgy_linux_text.FT_Done_Face(g_kgy_linux_text.faces[i]);
      g_kgy_linux_text.faces[i] = NULL;
    }
  }
  if (g_kgy_linux_text.ft_lib && g_kgy_linux_text.FT_Done_FreeType) {
    g_kgy_linux_text.FT_Done_FreeType(g_kgy_linux_text.ft_lib);
    g_kgy_linux_text.ft_lib = NULL;
  }
  if (g_kgy_linux_text.FcFini) {
    g_kgy_linux_text.FcFini();
  }
  g_kgy_linux_text.ok = 0;
}

static KgyFTFaceRec *kgy_linux_open_fc_face(const char *query) {
  void *pat = g_kgy_linux_text.FcNameParse((const unsigned char *)query);
  if (!pat) return NULL;
  g_kgy_linux_text.FcConfigSubstitute(NULL, pat, 0);
  g_kgy_linux_text.FcDefaultSubstitute(pat);
  int res = 0;
  void *match = g_kgy_linux_text.FcFontMatch(NULL, pat, &res);
  g_kgy_linux_text.FcPatternDestroy(pat);
  if (!match) return NULL;
  unsigned char *file = NULL;
  int idx = 0;
  KgyFTFaceRec *face = NULL;
  if (g_kgy_linux_text.FcPatternGetString(match, "file", 0, &file) == 0 && file) {
    (void)g_kgy_linux_text.FcPatternGetInteger(match, "index", 0, &idx);
    if (g_kgy_linux_text.FT_New_Face(g_kgy_linux_text.ft_lib, (const char *)file, (KgyFTLong)idx, &face) != 0) {
      face = NULL;
    }
  }
  g_kgy_linux_text.FcPatternDestroy(match);
  return face;
}

static int kgy_linux_text_init(void) {
  if (g_kgy_linux_text.tried) return g_kgy_linux_text.ok;
  g_kgy_linux_text.tried = 1;
  void *ft = dlopen("libfreetype.so.6", RTLD_LAZY | RTLD_LOCAL);
  if (!ft) ft = dlopen("libfreetype.so", RTLD_LAZY | RTLD_LOCAL);
  void *fc = dlopen("libfontconfig.so.1", RTLD_LAZY | RTLD_LOCAL);
  if (!fc) fc = dlopen("libfontconfig.so", RTLD_LAZY | RTLD_LOCAL);
  if (!ft || !fc) return 0;
  g_kgy_linux_text.ft_so = ft;
  g_kgy_linux_text.fc_so = fc;

  #define KGY_FT_SYM(name) \
    do { *(void **)(&g_kgy_linux_text.name) = dlsym(ft, #name); if (!g_kgy_linux_text.name) return 0; } while (0)
  #define KGY_FC_SYM(name) \
    do { *(void **)(&g_kgy_linux_text.name) = dlsym(fc, #name); if (!g_kgy_linux_text.name) return 0; } while (0)

  KGY_FT_SYM(FT_Init_FreeType);
  KGY_FT_SYM(FT_Done_FreeType);
  KGY_FT_SYM(FT_New_Face);
  KGY_FT_SYM(FT_Done_Face);
  KGY_FT_SYM(FT_Set_Pixel_Sizes);
  *(void **)(&g_kgy_linux_text.FT_Select_Size) = dlsym(ft, "FT_Select_Size");
  KGY_FT_SYM(FT_Get_Char_Index);
  KGY_FT_SYM(FT_Load_Glyph);

  KGY_FC_SYM(FcInit);
  KGY_FC_SYM(FcFini);
  KGY_FC_SYM(FcNameParse);
  KGY_FC_SYM(FcConfigSubstitute);
  KGY_FC_SYM(FcDefaultSubstitute);
  KGY_FC_SYM(FcFontMatch);
  KGY_FC_SYM(FcPatternGetString);
  KGY_FC_SYM(FcPatternGetInteger);
  KGY_FC_SYM(FcPatternDestroy);

  #undef KGY_FT_SYM
  #undef KGY_FC_SYM

  /* Optional HarfBuzz dlopen for ligatures, kerning, and complex cluster shaping. */
  void *hb = dlopen("libharfbuzz.so.0", RTLD_LAZY | RTLD_LOCAL);
  if (!hb) hb = dlopen("libharfbuzz.so", RTLD_LAZY | RTLD_LOCAL);
  if (hb) {
    g_kgy_linux_text.hb_so = hb;
    *(void **)(&g_kgy_linux_text.hb_ft_font_create_referenced) = dlsym(hb, "hb_ft_font_create_referenced");
    *(void **)(&g_kgy_linux_text.hb_ft_font_create) = dlsym(hb, "hb_ft_font_create");
    *(void **)(&g_kgy_linux_text.hb_font_destroy) = dlsym(hb, "hb_font_destroy");
    *(void **)(&g_kgy_linux_text.hb_buffer_create) = dlsym(hb, "hb_buffer_create");
    *(void **)(&g_kgy_linux_text.hb_buffer_destroy) = dlsym(hb, "hb_buffer_destroy");
    *(void **)(&g_kgy_linux_text.hb_buffer_add_utf8) = dlsym(hb, "hb_buffer_add_utf8");
    *(void **)(&g_kgy_linux_text.hb_buffer_guess_segment_properties) = dlsym(hb, "hb_buffer_guess_segment_properties");
    *(void **)(&g_kgy_linux_text.hb_shape) = dlsym(hb, "hb_shape");
    *(void **)(&g_kgy_linux_text.hb_buffer_get_glyph_infos) = dlsym(hb, "hb_buffer_get_glyph_infos");
    *(void **)(&g_kgy_linux_text.hb_buffer_get_glyph_positions) = dlsym(hb, "hb_buffer_get_glyph_positions");
    if ((g_kgy_linux_text.hb_ft_font_create_referenced || g_kgy_linux_text.hb_ft_font_create) &&
        g_kgy_linux_text.hb_font_destroy && g_kgy_linux_text.hb_buffer_create &&
        g_kgy_linux_text.hb_buffer_destroy && g_kgy_linux_text.hb_buffer_add_utf8 &&
        g_kgy_linux_text.hb_buffer_guess_segment_properties && g_kgy_linux_text.hb_shape &&
        g_kgy_linux_text.hb_buffer_get_glyph_infos && g_kgy_linux_text.hb_buffer_get_glyph_positions) {
      g_kgy_linux_text.hb_ok = 1;
    }
  }

  /* Optional Cairo dlopen for COLRv1 vector color Emoji rendering. */
  void *cairo = dlopen("libcairo.so.2", RTLD_LAZY | RTLD_LOCAL);
  if (!cairo) cairo = dlopen("libcairo.so", RTLD_LAZY | RTLD_LOCAL);
  if (cairo) {
    g_kgy_linux_text.cairo_so = cairo;
    #define KGY_CAIRO_OPT(name) *(void **)(&g_kgy_linux_text.name) = dlsym(cairo, #name)
    KGY_CAIRO_OPT(cairo_image_surface_create);
    KGY_CAIRO_OPT(cairo_surface_destroy);
    KGY_CAIRO_OPT(cairo_surface_flush);
    KGY_CAIRO_OPT(cairo_image_surface_get_data);
    KGY_CAIRO_OPT(cairo_image_surface_get_stride);
    KGY_CAIRO_OPT(cairo_create);
    KGY_CAIRO_OPT(cairo_destroy);
    KGY_CAIRO_OPT(cairo_ft_font_face_create_for_ft_face);
    KGY_CAIRO_OPT(cairo_set_font_face);
    KGY_CAIRO_OPT(cairo_font_face_destroy);
    KGY_CAIRO_OPT(cairo_set_font_size);
    KGY_CAIRO_OPT(cairo_show_glyphs);
    #undef KGY_CAIRO_OPT
    if (g_kgy_linux_text.cairo_image_surface_create &&
        g_kgy_linux_text.cairo_surface_destroy &&
        g_kgy_linux_text.cairo_surface_flush &&
        g_kgy_linux_text.cairo_image_surface_get_data &&
        g_kgy_linux_text.cairo_image_surface_get_stride &&
        g_kgy_linux_text.cairo_create &&
        g_kgy_linux_text.cairo_destroy &&
        g_kgy_linux_text.cairo_ft_font_face_create_for_ft_face &&
        g_kgy_linux_text.cairo_set_font_face &&
        g_kgy_linux_text.cairo_font_face_destroy &&
        g_kgy_linux_text.cairo_set_font_size &&
        g_kgy_linux_text.cairo_show_glyphs) {
      g_kgy_linux_text.cairo_ok = 1;
    }
  }

  if (g_kgy_linux_text.FT_Init_FreeType(&g_kgy_linux_text.ft_lib) != 0) {
    return 0;
  }
  if (!g_kgy_linux_text.FcInit()) {
    g_kgy_linux_text.FT_Done_FreeType(g_kgy_linux_text.ft_lib);
    g_kgy_linux_text.ft_lib = NULL;
    return 0;
  }
  g_kgy_linux_text.faces[0] = kgy_linux_open_fc_face("sans-serif:lang=en:weight=regular");
  g_kgy_linux_text.faces[1] = kgy_linux_open_fc_face("sans-serif:lang=en:weight=bold");
  g_kgy_linux_text.faces[2] = kgy_linux_open_fc_face("sans-serif:lang=zh-cn:weight=regular");
  g_kgy_linux_text.faces[3] = kgy_linux_open_fc_face("sans-serif:lang=zh-cn:weight=bold");
  g_kgy_linux_text.faces[4] = kgy_linux_open_fc_face("emoji");
  g_kgy_linux_text.faces[5] = kgy_linux_open_fc_face("Noto Emoji:color=false");
  g_kgy_linux_text.faces[6] = kgy_linux_open_fc_face("monospace:lang=en:weight=regular");
  g_kgy_linux_text.faces[7] = kgy_linux_open_fc_face("monospace:lang=en:weight=bold");
  if (!g_kgy_linux_text.faces[6]) {
    g_kgy_linux_text.faces[6] = kgy_linux_open_fc_face("monospace");
  }
  if (!g_kgy_linux_text.faces[0] && !g_kgy_linux_text.faces[2]) {
    g_kgy_linux_text.faces[0] = kgy_linux_open_fc_face("sans-serif");
  }
  if (!g_kgy_linux_text.faces[0] && !g_kgy_linux_text.faces[2]) {
    g_kgy_linux_text.FT_Done_FreeType(g_kgy_linux_text.ft_lib);
    g_kgy_linux_text.ft_lib = NULL;
    g_kgy_linux_text.FcFini();
    return 0;
  }
  g_kgy_linux_text.ok = 1;
  atexit(kgy_linux_text_shutdown);
  return 1;
}

static uint32_t kgy_utf8_first_cp(const uint8_t *s, int32_t len) {
  if (!s || len <= 0) return 0;
  uint8_t b0 = s[0];
  if (b0 < 0x80) return (uint32_t)b0;
  if ((b0 & 0xE0) == 0xC0 && len >= 2) {
    return (((uint32_t)(b0 & 0x1F)) << 6) | (uint32_t)(s[1] & 0x3F);
  }
  if ((b0 & 0xF0) == 0xE0 && len >= 3) {
    return (((uint32_t)(b0 & 0x0F)) << 12) |
           (((uint32_t)(s[1] & 0x3F)) << 6) |
           (uint32_t)(s[2] & 0x3F);
  }
  if ((b0 & 0xF8) == 0xF0 && len >= 4) {
    return (((uint32_t)(b0 & 0x07)) << 18) |
           (((uint32_t)(s[1] & 0x3F)) << 12) |
           (((uint32_t)(s[2] & 0x3F)) << 6) |
           (uint32_t)(s[3] & 0x3F);
  }
  return (uint32_t)b0;
}

static int kgy_is_emoji_cp(uint32_t cp) {
  return (cp >= 0x1F300U && cp <= 0x1FAFFU) ||
         (cp >= 0x2600U && cp <= 0x27BFU) ||
         (cp >= 0x1F1E6U && cp <= 0x1F1FFU);
}

static void kgy_linux_set_face_px(KgyFTFaceRec *face, int slot, int32_t px_h) {
  if (g_kgy_linux_text.face_px[slot] == px_h) return;
  if (g_kgy_linux_text.FT_Set_Pixel_Sizes(face, 0, (KgyFTUInt)px_h) != 0) {
    if (face->num_fixed_sizes > 0 && g_kgy_linux_text.FT_Select_Size) {
      (void)g_kgy_linux_text.FT_Select_Size(face, 0);
    }
  }
  g_kgy_linux_text.face_px[slot] = px_h;
}

static KgyFTFaceRec *kgy_linux_pick_face(uint32_t cp, int32_t weight, int32_t monospace, int32_t px_h, KgyFTUInt *out_gid) {
  int is_bold = weight >= 600 ? 1 : 0;
  int is_emoji = kgy_is_emoji_cp(cp);
  int is_cjk = cp >= 0x2E80U ? 1 : 0;
  int order[7];
  int order_len = 5;
  if (is_emoji) {
    order[0] = 4;
    order[1] = is_bold ? 1 : 0;
    order[2] = is_bold ? 0 : 1;
    order[3] = is_bold ? 3 : 2;
    order[4] = is_bold ? 2 : 3;
  } else if (is_cjk) {
    order[0] = is_bold ? 3 : 2;
    order[1] = is_bold ? 2 : 3;
    order[2] = is_bold ? 1 : 0;
    order[3] = is_bold ? 0 : 1;
    order[4] = 4;
  } else if (monospace) {
    order[0] = is_bold ? 7 : 6;
    order[1] = is_bold ? 6 : 7;
    order[2] = is_bold ? 1 : 0;
    order[3] = is_bold ? 0 : 1;
    order[4] = is_bold ? 3 : 2;
    order[5] = is_bold ? 2 : 3;
    order[6] = 4;
    order_len = 7;
  } else {
    order[0] = is_bold ? 1 : 0;
    order[1] = is_bold ? 0 : 1;
    order[2] = is_bold ? 3 : 2;
    order[3] = is_bold ? 2 : 3;
    order[4] = 4;
  }
  KgyFTFaceRec *fallback_face = NULL;
  int fallback_slot = -1;
  for (int i = 0; i < order_len; i++) {
    int slot = order[i];
    KgyFTFaceRec *f = g_kgy_linux_text.faces[slot];
    if (!f) continue;
    if (!fallback_face) {
      fallback_face = f;
      fallback_slot = slot;
    }
    KgyFTUInt gid = g_kgy_linux_text.FT_Get_Char_Index(f, (KgyFTULong)cp);
    if (gid != 0) {
      kgy_linux_set_face_px(f, slot, px_h);
      *out_gid = gid;
      return f;
    }
  }
  if (fallback_face && fallback_slot >= 0) {
    kgy_linux_set_face_px(fallback_face, fallback_slot, px_h);
    *out_gid = 0;
    return fallback_face;
  }
  return NULL;
}

static moonbit_bytes_t kgy_linux_cairo_rasterize_color_glyph(
  KgyFTFaceRec *face,
  KgyFTUInt gid,
  float eff,
  int32_t line_h,
  float advance
) {
  if (!g_kgy_linux_text.cairo_ok || !face || gid == 0) {
    return moonbit_make_bytes(0, 0);
  }
  int32_t pad = 6;
  int32_t surf_w = (int32_t)(eff * 1.6f + 0.5f) + pad * 2;
  int32_t surf_h = line_h + pad * 2;
  if (surf_w < 32) surf_w = 32;
  if (surf_h < 32) surf_h = 32;
  void *surf = g_kgy_linux_text.cairo_image_surface_create(0 /* ARGB32 */, (int)surf_w, (int)surf_h);
  if (!surf) return moonbit_make_bytes(0, 0);
  void *cr = g_kgy_linux_text.cairo_create(surf);
  void *cfont = g_kgy_linux_text.cairo_ft_font_face_create_for_ft_face(face, 0);
  if (!cr || !cfont) {
    if (cfont) g_kgy_linux_text.cairo_font_face_destroy(cfont);
    if (cr) g_kgy_linux_text.cairo_destroy(cr);
    g_kgy_linux_text.cairo_surface_destroy(surf);
    return moonbit_make_bytes(0, 0);
  }
  g_kgy_linux_text.cairo_set_font_face(cr, cfont);
  g_kgy_linux_text.cairo_set_font_size(cr, (double)eff);
  double baseline = (double)pad + ((double)line_h + (double)eff * 0.72) * 0.5;
  KgyCairoGlyph cg;
  cg.index = (unsigned long)gid;
  cg.x = (double)pad;
  cg.y = baseline;
  g_kgy_linux_text.cairo_show_glyphs(cr, &cg, 1);
  g_kgy_linux_text.cairo_surface_flush(surf);
  const unsigned char *data = g_kgy_linux_text.cairo_image_surface_get_data(surf);
  int stride = g_kgy_linux_text.cairo_image_surface_get_stride(surf);

  int32_t min_x = surf_w, min_y = surf_h, max_x = -1, max_y = -1;
  if (data && stride >= surf_w * 4) {
    for (int32_t y = 0; y < surf_h; y++) {
      const uint32_t *row = (const uint32_t *)(data + (size_t)y * (size_t)stride);
      for (int32_t x = 0; x < surf_w; x++) {
        if (((row[x] >> 24) & 0xFFU) > 0U) {
          if (x < min_x) min_x = x;
          if (x > max_x) max_x = x;
          if (y < min_y) min_y = y;
          if (y > max_y) max_y = y;
        }
      }
    }
  }
  if (max_x < min_x || max_y < min_y) {
    g_kgy_linux_text.cairo_font_face_destroy(cfont);
    g_kgy_linux_text.cairo_destroy(cr);
    g_kgy_linux_text.cairo_surface_destroy(surf);
    return moonbit_make_bytes(0, 0);
  }
  int32_t gw = max_x - min_x + 1;
  int32_t gh = max_y - min_y + 1;
  int32_t bx = min_x - pad;
  int32_t by = min_y - pad;
  float eff_adv = advance < (float)gw ? (float)gw + 1.0f : advance;
  int32_t total = 20 + gw * gh * 4;
  moonbit_bytes_t out = moonbit_make_bytes(total, 0);
  kgy_write_u32_le_buf((uint8_t *)out + 0, (uint32_t)gw);
  kgy_write_u32_le_buf((uint8_t *)out + 4, (uint32_t)gh);
  kgy_write_u32_le_buf((uint8_t *)out + 8, (uint32_t)bx);
  kgy_write_u32_le_buf((uint8_t *)out + 12, (uint32_t)by);
  kgy_write_f32_le_buf((uint8_t *)out + 16, eff_adv);
  uint8_t *dst = (uint8_t *)out + 20;
  for (int32_t row = 0; row < gh; row++) {
    const uint32_t *src_row = (const uint32_t *)(data + (size_t)(min_y + row) * (size_t)stride);
    for (int32_t col = 0; col < gw; col++) {
      uint32_t px = src_row[min_x + col];
      uint32_t a = (px >> 24) & 0xFFU;
      uint32_t pr = (px >> 16) & 0xFFU;
      uint32_t pg = (px >> 8) & 0xFFU;
      uint32_t pb = px & 0xFFU;
      size_t off = (size_t)(row * gw + col) * 4;
      if (a == 0U) {
        dst[off + 0] = 0; dst[off + 1] = 0; dst[off + 2] = 0; dst[off + 3] = 0;
      } else if (a == 255U) {
        dst[off + 0] = (uint8_t)pr;
        dst[off + 1] = (uint8_t)pg;
        dst[off + 2] = (uint8_t)pb;
        dst[off + 3] = 255;
      } else {
        uint32_t ur = (pr * 255U + (a >> 1)) / a;
        uint32_t ug = (pg * 255U + (a >> 1)) / a;
        uint32_t ub = (pb * 255U + (a >> 1)) / a;
        dst[off + 0] = (uint8_t)(ur > 255U ? 255U : ur);
        dst[off + 1] = (uint8_t)(ug > 255U ? 255U : ug);
        dst[off + 2] = (uint8_t)(ub > 255U ? 255U : ub);
        dst[off + 3] = (uint8_t)a;
      }
    }
  }
  g_kgy_linux_text.cairo_font_face_destroy(cfont);
  g_kgy_linux_text.cairo_destroy(cr);
  g_kgy_linux_text.cairo_surface_destroy(surf);
  return out;
}

static int kgy_linux_hb_shape_cluster(
  KgyFTFaceRec *face,
  const char *utf8,
  int32_t len,
  KgyFTUInt *out_primary_gid,
  float *out_advance
) {
  if (!g_kgy_linux_text.hb_ok || !face || !utf8 || len <= 0) return 0;
  void *hb_font = g_kgy_linux_text.hb_ft_font_create_referenced
    ? g_kgy_linux_text.hb_ft_font_create_referenced(face)
    : g_kgy_linux_text.hb_ft_font_create(face, NULL);
  if (!hb_font) return 0;
  void *hb_buf = g_kgy_linux_text.hb_buffer_create();
  if (!hb_buf) {
    g_kgy_linux_text.hb_font_destroy(hb_font);
    return 0;
  }
  g_kgy_linux_text.hb_buffer_add_utf8(hb_buf, utf8, (int)len, 0U, (int)len);
  g_kgy_linux_text.hb_buffer_guess_segment_properties(hb_buf);
  g_kgy_linux_text.hb_shape(hb_font, hb_buf, NULL, 0U);
  unsigned int gcount = 0;
  KgyHbGlyphInfo *infos = g_kgy_linux_text.hb_buffer_get_glyph_infos(hb_buf, &gcount);
  KgyHbGlyphPos *poses = g_kgy_linux_text.hb_buffer_get_glyph_positions(hb_buf, &gcount);
  int ok = 0;
  if (gcount > 0 && infos && poses) {
    float total_adv = 0.0f;
    for (unsigned int i = 0; i < gcount; i++) {
      total_adv += (float)poses[i].x_advance / 64.0f;
    }
    if (out_primary_gid) *out_primary_gid = (KgyFTUInt)infos[0].codepoint;
    if (out_advance && total_adv > 0.0f) *out_advance = total_adv;
    ok = 1;
  }
  g_kgy_linux_text.hb_buffer_destroy(hb_buf);
  g_kgy_linux_text.hb_font_destroy(hb_font);
  return ok;
}
#endif

/*
 * Native OS cluster advance measurement hook:
 * - Windows: DirectWrite (dynamic dwrite.dll) with automatic GDI32 fallback
 * - Linux: HarfBuzz + FreeType2 + Fontconfig (dlopen)
 */
MOONBIT_FFI_EXPORT
float kaguya_text_measure_cluster_native(
  moonbit_bytes_t cluster_utf8,
  float font_size,
  int32_t weight,
  int32_t monospace
) {
  int32_t len = Moonbit_array_length(cluster_utf8);
  if (len <= 0) return 0.0f;
  float eff = font_size < 6.0f ? 6.0f : font_size;
#if defined(_WIN32)
  int wlen = MultiByteToWideChar(CP_UTF8, 0, (const char *)cluster_utf8, len, NULL, 0);
  if (wlen > 0) {
    wchar_t stack_buf[32];
    wchar_t *wbuf = wlen < 32 ? stack_buf : (wchar_t *)malloc((size_t)wlen * sizeof(wchar_t));
    if (wbuf) {
      MultiByteToWideChar(CP_UTF8, 0, (const char *)cluster_utf8, len, wbuf, wlen);
      int32_t is_emoji = kgy_is_emoji_utf16(wbuf, wlen);
      int32_t is_cjk = (!is_emoji && (wlen > 1 || wbuf[0] >= 0x2E80)) ? 1 : 0;
      if (kgy_win_dwrite_init()) {
        int32_t fam_kind = is_emoji ? 2 : (is_cjk ? 1 : (monospace ? 3 : 0));
        void *fmt = kgy_win_dwrite_get_format(eff, weight, fam_kind);
        if (fmt) {
          void *layout = NULL;
          typedef HRESULT (STDMETHODCALLTYPE *CreateLayoutFn)(
            void *, const wchar_t *, uint32_t, void *, float, float, void **
          );
          HRESULT hr = ((CreateLayoutFn)((KgyComObj *)g_kgy_dw.dw_factory)->vtbl[18])(
            g_kgy_dw.dw_factory, wbuf, (uint32_t)wlen, fmt, 4096.0f, 4096.0f, &layout
          );
          if (SUCCEEDED(hr) && layout) {
            KgyDWriteTextMetrics tm;
            memset(&tm, 0, sizeof(tm));
            typedef HRESULT (STDMETHODCALLTYPE *GetMetricsFn)(void *, KgyDWriteTextMetrics *);
            HRESULT mhr = ((GetMetricsFn)((KgyComObj *)layout)->vtbl[60])(layout, &tm);
            kgy_com_release(layout);
            if (SUCCEEDED(mhr) && tm.widthIncludingTrailingWhitespace > 0.0f) {
              if (wbuf != stack_buf) free(wbuf);
              return tm.widthIncludingTrailingWhitespace;
            }
          }
        }
      }
      int32_t px_h = (int32_t)(eff + 0.5f);
      if (kgy_ensure_text_surface(64, 64)) {
        int32_t gdi_fam = is_cjk ? 1 : (monospace ? 3 : 0);
        HFONT hfont = kgy_get_cached_font(px_h, weight, gdi_fam);
        if (hfont) {
          SelectObject(g_kgy_text_dc, hfont);
          SIZE sz;
          memset(&sz, 0, sizeof(sz));
          BOOL ok = GetTextExtentPoint32W(g_kgy_text_dc, wbuf, wlen, &sz);
          if (wbuf != stack_buf) free(wbuf);
          if (ok && sz.cx > 0) {
            return (float)sz.cx;
          }
          return eff * ((is_cjk || is_emoji) ? 1.0f : 0.6f);
        }
      }
      if (wbuf != stack_buf) free(wbuf);
    }
  }
#elif defined(__linux__)
  if (kgy_linux_text_init()) {
    uint32_t cp = kgy_utf8_first_cp((const uint8_t *)cluster_utf8, len);
    int32_t px_h = (int32_t)(eff + 0.5f);
    KgyFTUInt gid = 0;
    KgyFTFaceRec *face = kgy_linux_pick_face(cp, weight, monospace, px_h, &gid);
    if (face) {
      float hb_adv = 0.0f;
      if (kgy_linux_hb_shape_cluster(face, (const char *)cluster_utf8, len, &gid, &hb_adv) && hb_adv > 0.0f) {
        return hb_adv;
      }
      if (g_kgy_linux_text.FT_Load_Glyph(face, gid, KGY_FT_LOAD_COLOR | KGY_FT_LOAD_TARGET_NORMAL) == 0 && face->glyph) {
        float adv = (float)face->glyph->advance.x / 64.0f;
        if (adv > 0.0f) return adv;
      }
    }
  }
#elif defined(__APPLE__)
  return kgy_macos_measure_cluster_utf8((const char *)cluster_utf8, len, eff, weight, monospace);
#else
  (void)weight;
  (void)monospace;
#endif
  /* Cross-platform fallback metric when no OS font server is available. */
  uint8_t lead = ((const uint8_t *)cluster_utf8)[0];
  return lead >= 0xE0 ? eff * 1.0f : eff * 0.6f;
}

/*
 * Native OS anti-aliased glyph rasterizer (grayscale R8 OR full-color straight RGBA8 for color Emoji):
 * Returns packed Little-Endian packet:
 *   width:i32(4) | height:i32(4) | bearing_x:i32(4) | bearing_y:i32(4) | advance:f32(4)
 *   followed by alpha[w*h] (grayscale) OR rgba[w*h*4] (color Emoji).
 */
MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_text_rasterize_glyph_native(
  moonbit_bytes_t cluster_utf8,
  float font_size,
  int32_t weight,
  int32_t monospace
) {
  int32_t len = Moonbit_array_length(cluster_utf8);
  if (len <= 0) return moonbit_make_bytes(0, 0);
  float eff = font_size < 6.0f ? 6.0f : font_size;
#if defined(_WIN32)
  int wlen = MultiByteToWideChar(CP_UTF8, 0, (const char *)cluster_utf8, len, NULL, 0);
  if (wlen <= 0) return moonbit_make_bytes(0, 0);
  wchar_t stack_buf[32];
  wchar_t *wbuf = wlen < 32 ? stack_buf : (wchar_t *)malloc((size_t)wlen * sizeof(wchar_t));
  if (!wbuf) return moonbit_make_bytes(0, 0);
  MultiByteToWideChar(CP_UTF8, 0, (const char *)cluster_utf8, len, wbuf, wlen);

  int32_t px_h = (int32_t)(eff + 0.5f);
  int32_t line_h = (int32_t)(eff * 1.25f + 0.5f);
  int32_t is_emoji = kgy_is_emoji_utf16(wbuf, wlen);
  int32_t is_cjk = (!is_emoji && (wlen > 1 || wbuf[0] >= 0x2E80)) ? 1 : 0;
  int32_t pad_x = 8;
  int32_t pad_y = 8;

  /* Primary Windows path: DirectWrite + Direct2D (crisp grayscale AA + true COLR/CPAL color Emoji). */
  if (kgy_win_dwrite_init()) {
    int32_t fam_kind = is_emoji ? 2 : (is_cjk ? 1 : (monospace ? 3 : 0));
    void *fmt = kgy_win_dwrite_get_format(eff, weight, fam_kind);
    if (fmt) {
      void *layout = NULL;
      typedef HRESULT (STDMETHODCALLTYPE *CreateLayoutFn)(
        void *, const wchar_t *, uint32_t, void *, float, float, void **
      );
      HRESULT hr = ((CreateLayoutFn)((KgyComObj *)g_kgy_dw.dw_factory)->vtbl[18])(
        g_kgy_dw.dw_factory, wbuf, (uint32_t)wlen, fmt, 4096.0f, 4096.0f, &layout
      );
      if (SUCCEEDED(hr) && layout) {
        KgyDWriteTextMetrics tm;
        memset(&tm, 0, sizeof(tm));
        typedef HRESULT (STDMETHODCALLTYPE *GetMetricsFn)(void *, KgyDWriteTextMetrics *);
        (void)((GetMetricsFn)((KgyComObj *)layout)->vtbl[60])(layout, &tm);
        KgyDWriteLineMetrics lm;
        memset(&lm, 0, sizeof(lm));
        uint32_t lm_count = 0;
        typedef HRESULT (STDMETHODCALLTYPE *GetLineMetricsFn)(void *, KgyDWriteLineMetrics *, uint32_t, uint32_t *);
        (void)((GetLineMetricsFn)((KgyComObj *)layout)->vtbl[59])(layout, &lm, 1, &lm_count);
        float advance = tm.widthIncludingTrailingWhitespace > 0.0f
          ? tm.widthIncludingTrailingWhitespace
          : eff * ((is_cjk || is_emoji) ? 1.0f : 0.6f);
        int32_t region_w = (int32_t)(advance + 0.5f) + pad_x * 2 + 16;
        int32_t region_h = line_h + pad_y * 2 + 16;
        if (kgy_ensure_text_surface(region_w, region_h)) {
          if (region_w > g_kgy_text_dib_w) region_w = g_kgy_text_dib_w;
          if (region_h > g_kgy_text_dib_h) region_h = g_kgy_text_dib_h;
          RECT rc = { 0, 0, region_w, region_h };
          KgyComObj *rt = (KgyComObj *)g_kgy_dw.dc_rt;
          typedef HRESULT (STDMETHODCALLTYPE *BindDCFn)(void *, HDC, const RECT *);
          if (SUCCEEDED(((BindDCFn)rt->vtbl[57])(g_kgy_dw.dc_rt, g_kgy_text_dc, &rc))) {
            typedef void (STDMETHODCALLTYPE *BeginDrawFn)(void *);
            typedef void (STDMETHODCALLTYPE *ClearFn)(void *, const KgyD2DColorF *);
            typedef void (STDMETHODCALLTYPE *DrawTextLayoutFn)(void *, KgyD2DPoint2F, void *, void *, uint32_t);
            typedef HRESULT (STDMETHODCALLTYPE *EndDrawFn)(void *, uint64_t *, uint64_t *);
            KgyD2DColorF zero = { 0.0f, 0.0f, 0.0f, 0.0f };
            float baseline_in_line = ((float)line_h + eff * 0.72f) * 0.5f;
            float dw_baseline = lm.baseline > 0.0f ? lm.baseline : eff * 0.85f;
            KgyD2DPoint2F origin = { (float)pad_x, (float)pad_y + baseline_in_line - dw_baseline };
            ((BeginDrawFn)rt->vtbl[48])(g_kgy_dw.dc_rt);
            ((ClearFn)rt->vtbl[47])(g_kgy_dw.dc_rt, &zero);
            uint32_t draw_opts = is_emoji ? 4U /* D2D1_DRAW_TEXT_OPTIONS_ENABLE_COLOR_FONT */ : 0U;
            ((DrawTextLayoutFn)rt->vtbl[28])(g_kgy_dw.dc_rt, origin, layout, g_kgy_dw.white_brush, draw_opts);
            HRESULT end_hr = ((EndDrawFn)rt->vtbl[49])(g_kgy_dw.dc_rt, NULL, NULL);
            kgy_com_release(layout);
            if (SUCCEEDED(end_hr)) {
              if (wbuf != stack_buf) free(wbuf);
              int32_t min_x = region_w, min_y = region_h, max_x = -1, max_y = -1;
              int has_color_pixel = 0;
              if (!is_emoji) {
                for (int32_t y = 0; y < region_h; y++) {
                  const uint32_t *row = g_kgy_text_bits + (size_t)y * (size_t)g_kgy_text_dib_w;
                  int32_t x = 0;
                  int32_t row_first = -1;
                  while (x + 2 <= region_w) {
                    uint64_t pair = 0ULL;
                    memcpy(&pair, row + x, 8);
                    if (pair != 0ULL) {
                      row_first = (row[x] != 0U) ? x : (x + 1);
                      break;
                    }
                    x += 2;
                  }
                  if (row_first < 0) {
                    for (; x < region_w; x++) {
                      if (row[x] != 0U) { row_first = x; break; }
                    }
                  }
                  if (row_first < 0) continue;
                  int32_t row_last = row_first;
                  for (int32_t rx = region_w - 1; rx > row_first; rx--) {
                    if (row[rx] != 0U) { row_last = rx; break; }
                  }
                  if (row_first < min_x) min_x = row_first;
                  if (row_last > max_x) max_x = row_last;
                  if (y < min_y) min_y = y;
                  max_y = y;
                }
              } else {
                for (int32_t y = 0; y < region_h; y++) {
                  const uint32_t *row = g_kgy_text_bits + (size_t)y * (size_t)g_kgy_text_dib_w;
                  for (int32_t x = 0; x < region_w; x++) {
                    uint32_t px = row[x];
                    if (px != 0U) {
                      if (x < min_x) min_x = x;
                      if (x > max_x) max_x = x;
                      if (y < min_y) min_y = y;
                      if (y > max_y) max_y = y;
                      uint32_t r = (px >> 16) & 0xFFU;
                      uint32_t g = (px >> 8) & 0xFFU;
                      uint32_t b = px & 0xFFU;
                      if (r != g || g != b) has_color_pixel = 1;
                    }
                  }
                }
              }
              if (max_x < min_x || max_y < min_y) {
                moonbit_bytes_t out = moonbit_make_bytes(20, 0);
                kgy_write_u32_le_buf((uint8_t *)out + 0, 0U);
                kgy_write_u32_le_buf((uint8_t *)out + 4, 0U);
                kgy_write_u32_le_buf((uint8_t *)out + 8, 0U);
                kgy_write_u32_le_buf((uint8_t *)out + 12, 0U);
                kgy_write_f32_le_buf((uint8_t *)out + 16, advance);
                return out;
              }
              int32_t gw = max_x - min_x + 1;
              int32_t gh = max_y - min_y + 1;
              int32_t bx = min_x - pad_x;
              int32_t by = min_y - pad_y;
              if (is_emoji && has_color_pixel) {
                int32_t total = 20 + gw * gh * 4;
                moonbit_bytes_t out = moonbit_make_bytes(total, 0);
                kgy_write_u32_le_buf((uint8_t *)out + 0, (uint32_t)gw);
                kgy_write_u32_le_buf((uint8_t *)out + 4, (uint32_t)gh);
                kgy_write_u32_le_buf((uint8_t *)out + 8, (uint32_t)bx);
                kgy_write_u32_le_buf((uint8_t *)out + 12, (uint32_t)by);
                kgy_write_f32_le_buf((uint8_t *)out + 16, advance);
                uint8_t *dst = (uint8_t *)out + 20;
                for (int32_t row = 0; row < gh; row++) {
                  const uint32_t *src_row = g_kgy_text_bits + (size_t)(min_y + row) * (size_t)g_kgy_text_dib_w;
                  for (int32_t col = 0; col < gw; col++) {
                    uint32_t px = src_row[min_x + col];
                    uint32_t a = (px >> 24) & 0xFFU;
                    uint32_t pr = (px >> 16) & 0xFFU;
                    uint32_t pg = (px >> 8) & 0xFFU;
                    uint32_t pb = px & 0xFFU;
                    size_t off = (size_t)(row * gw + col) * 4;
                    if (a == 0U) {
                      dst[off + 0] = 0; dst[off + 1] = 0; dst[off + 2] = 0; dst[off + 3] = 0;
                    } else if (a == 255U) {
                      dst[off + 0] = (uint8_t)pr;
                      dst[off + 1] = (uint8_t)pg;
                      dst[off + 2] = (uint8_t)pb;
                      dst[off + 3] = 255;
                    } else {
                      /* Un-premultiply D2D premultiplied BGRA -> straight RGBA8. */
                      uint32_t ur = (pr * 255U + (a >> 1)) / a;
                      uint32_t ug = (pg * 255U + (a >> 1)) / a;
                      uint32_t ub = (pb * 255U + (a >> 1)) / a;
                      dst[off + 0] = (uint8_t)(ur > 255U ? 255U : ur);
                      dst[off + 1] = (uint8_t)(ug > 255U ? 255U : ug);
                      dst[off + 2] = (uint8_t)(ub > 255U ? 255U : ub);
                      dst[off + 3] = (uint8_t)a;
                    }
                  }
                }
                return out;
              }
              int32_t total = 20 + gw * gh;
              moonbit_bytes_t out = moonbit_make_bytes(total, 0);
              kgy_write_u32_le_buf((uint8_t *)out + 0, (uint32_t)gw);
              kgy_write_u32_le_buf((uint8_t *)out + 4, (uint32_t)gh);
              kgy_write_u32_le_buf((uint8_t *)out + 8, (uint32_t)bx);
              kgy_write_u32_le_buf((uint8_t *)out + 12, (uint32_t)by);
              kgy_write_f32_le_buf((uint8_t *)out + 16, advance);
              uint8_t *alpha_dst = (uint8_t *)out + 20;
              for (int32_t row = 0; row < gh; row++) {
                const uint32_t *src_row = g_kgy_text_bits + (size_t)(min_y + row) * (size_t)g_kgy_text_dib_w;
                for (int32_t col = 0; col < gw; col++) {
                  uint32_t px = src_row[min_x + col];
                  uint32_t a = (px >> 24) & 0xFFU;
                  alpha_dst[row * gw + col] = (uint8_t)a;
                }
              }
              return out;
            }
          } else {
            kgy_com_release(layout);
          }
        } else {
          kgy_com_release(layout);
        }
      }
    }
  }

  /* GDI fallback when DirectWrite/Direct2D is unavailable. */
  if (!kgy_ensure_text_surface(px_h * 3 + 32, line_h + 32)) {
    if (wbuf != stack_buf) free(wbuf);
    return moonbit_make_bytes(0, 0);
  }
  int32_t gdi_fam = is_cjk ? 1 : (monospace ? 3 : 0);
  HFONT hfont = kgy_get_cached_font(px_h, weight, gdi_fam);
  if (!hfont) {
    if (wbuf != stack_buf) free(wbuf);
    return moonbit_make_bytes(0, 0);
  }
  SelectObject(g_kgy_text_dc, hfont);
  SIZE sz;
  memset(&sz, 0, sizeof(sz));
  GetTextExtentPoint32W(g_kgy_text_dc, wbuf, wlen, &sz);
  float advance = sz.cx > 0 ? (float)sz.cx : eff * (is_cjk ? 1.0f : 0.6f);

  TEXTMETRICW tm;
  memset(&tm, 0, sizeof(tm));
  GetTextMetricsW(g_kgy_text_dc, &tm);

  int32_t region_w = sz.cx + pad_x * 2 + 8;
  int32_t region_h = line_h + pad_y * 2 + 8;
  if (!kgy_ensure_text_surface(region_w, region_h)) {
    if (wbuf != stack_buf) free(wbuf);
    return moonbit_make_bytes(0, 0);
  }
  SelectObject(g_kgy_text_dc, hfont);
  if (region_w > g_kgy_text_dib_w) region_w = g_kgy_text_dib_w;
  if (region_h > g_kgy_text_dib_h) region_h = g_kgy_text_dib_h;

  for (int32_t y = 0; y < region_h; y++) {
    memset(g_kgy_text_bits + (size_t)y * (size_t)g_kgy_text_dib_w, 0, (size_t)region_w * sizeof(uint32_t));
  }

  /* Align both Latin (Segoe UI) and CJK (Microsoft YaHei UI) to a shared visual baseline inside line_h. */
  int32_t baseline_in_line = (line_h + (int32_t)(eff * 0.72f)) / 2;
  int32_t draw_y = pad_y + baseline_in_line - (int32_t)tm.tmAscent;
  ExtTextOutW(g_kgy_text_dc, pad_x, draw_y, 0, NULL, wbuf, (UINT)wlen, NULL);
  GdiFlush();
  if (wbuf != stack_buf) free(wbuf);

  int32_t min_x = region_w;
  int32_t min_y = region_h;
  int32_t max_x = -1;
  int32_t max_y = -1;
  for (int32_t y = 0; y < region_h; y++) {
    const uint32_t *row = g_kgy_text_bits + (size_t)y * (size_t)g_kgy_text_dib_w;
    for (int32_t x = 0; x < region_w; x++) {
      uint32_t px = row[x];
      if ((px & 0x00FFFFFFU) != 0U) {
        if (x < min_x) min_x = x;
        if (x > max_x) max_x = x;
        if (y < min_y) min_y = y;
        if (y > max_y) max_y = y;
      }
    }
  }

  if (max_x < min_x || max_y < min_y) {
    /* Whitespace or invisible glyph: 0x0 bitmap with exact advance. */
    moonbit_bytes_t out = moonbit_make_bytes(20, 0);
    kgy_write_u32_le_buf((uint8_t *)out + 0, 0U);
    kgy_write_u32_le_buf((uint8_t *)out + 4, 0U);
    kgy_write_u32_le_buf((uint8_t *)out + 8, 0U);
    kgy_write_u32_le_buf((uint8_t *)out + 12, 0U);
    kgy_write_f32_le_buf((uint8_t *)out + 16, advance);
    return out;
  }

  int32_t gw = max_x - min_x + 1;
  int32_t gh = max_y - min_y + 1;
  int32_t bx = min_x - pad_x;
  int32_t by = min_y - pad_y;
  int32_t total = 20 + gw * gh;
  moonbit_bytes_t out = moonbit_make_bytes(total, 0);
  kgy_write_u32_le_buf((uint8_t *)out + 0, (uint32_t)gw);
  kgy_write_u32_le_buf((uint8_t *)out + 4, (uint32_t)gh);
  kgy_write_u32_le_buf((uint8_t *)out + 8, (uint32_t)bx);
  kgy_write_u32_le_buf((uint8_t *)out + 12, (uint32_t)by);
  kgy_write_f32_le_buf((uint8_t *)out + 16, advance);
  uint8_t *alpha_dst = (uint8_t *)out + 20;
  for (int32_t row = 0; row < gh; row++) {
    const uint32_t *src_row = g_kgy_text_bits + (size_t)(min_y + row) * (size_t)g_kgy_text_dib_w;
    for (int32_t col = 0; col < gw; col++) {
      uint32_t px = src_row[min_x + col];
      uint32_t r = (px >> 16) & 0xFFU;
      uint32_t g = (px >> 8) & 0xFFU;
      uint32_t b = px & 0xFFU;
      /* Perceptual luminance of ClearType 3x subpixels for crisp, fringe-free grayscale AA. */
      uint32_t lum = (r * 77U + g * 150U + b * 29U + 128U) >> 8;
      alpha_dst[row * gw + col] = (uint8_t)(lum > 255U ? 255U : lum);
    }
  }
  return out;
#elif defined(__linux__)
  if (!kgy_linux_text_init()) {
    return moonbit_make_bytes(0, 0);
  }
  uint32_t cp = kgy_utf8_first_cp((const uint8_t *)cluster_utf8, len);
  int32_t px_h = (int32_t)(eff + 0.5f);
  int32_t line_h = (int32_t)(eff * 1.25f + 0.5f);
  KgyFTUInt gid = 0;
  KgyFTFaceRec *face = kgy_linux_pick_face(cp, weight, monospace, px_h, &gid);
  if (!face) {
    return moonbit_make_bytes(0, 0);
  }
  float hb_adv = 0.0f;
  (void)kgy_linux_hb_shape_cluster(face, (const char *)cluster_utf8, len, &gid, &hb_adv);
  if (g_kgy_linux_text.FT_Load_Glyph(face, gid, KGY_FT_LOAD_COLOR | KGY_FT_LOAD_RENDER | KGY_FT_LOAD_TARGET_NORMAL) != 0 || !face->glyph) {
    if (g_kgy_linux_text.FT_Load_Glyph(face, gid, KGY_FT_LOAD_RENDER | KGY_FT_LOAD_TARGET_NORMAL) != 0 || !face->glyph) {
      return moonbit_make_bytes(0, 0);
    }
  }
  KgyFTGlyphSlotRec *slot = face->glyph;
  float advance = hb_adv > 0.0f ? hb_adv : ((float)slot->advance.x / 64.0f);
  if (advance <= 0.0f) {
    advance = (cp >= 0x2E80U || kgy_is_emoji_cp(cp)) ? eff : eff * 0.6f;
  }
  int32_t gw = (int32_t)slot->bitmap.width;
  int32_t gh = (int32_t)slot->bitmap.rows;
  /* COLRv1 vector color Emoji fonts (e.g. Fedora Noto-COLRv1.ttf) leave slot->bitmap empty in FreeType:
     render via Cairo ARGB32 (full color) or fall back to monochrome outline emoji face[5]. */
  if ((gw <= 0 || gh <= 0 || !slot->bitmap.buffer) && kgy_is_emoji_cp(cp)) {
    moonbit_bytes_t colr = kgy_linux_cairo_rasterize_color_glyph(face, gid, eff, line_h, advance);
    if (Moonbit_array_length(colr) > 20) {
      return colr;
    }
    KgyFTFaceRec *mono = g_kgy_linux_text.faces[5];
    if (mono) {
      KgyFTUInt mgid = g_kgy_linux_text.FT_Get_Char_Index(mono, (KgyFTULong)cp);
      if (mgid != 0) {
        kgy_linux_set_face_px(mono, 5, px_h);
        if (g_kgy_linux_text.FT_Load_Glyph(mono, mgid, KGY_FT_LOAD_RENDER | KGY_FT_LOAD_TARGET_NORMAL) == 0 && mono->glyph) {
          slot = mono->glyph;
          gw = (int32_t)slot->bitmap.width;
          gh = (int32_t)slot->bitmap.rows;
        }
      }
    }
  }
  if (gw <= 0 || gh <= 0 || !slot->bitmap.buffer) {
    moonbit_bytes_t out = moonbit_make_bytes(20, 0);
    kgy_write_u32_le_buf((uint8_t *)out + 0, 0U);
    kgy_write_u32_le_buf((uint8_t *)out + 4, 0U);
    kgy_write_u32_le_buf((uint8_t *)out + 8, 0U);
    kgy_write_u32_le_buf((uint8_t *)out + 12, 0U);
    kgy_write_f32_le_buf((uint8_t *)out + 16, advance);
    return out;
  }
  /* Color Emoji (FT_PIXEL_MODE_BGRA): un-premultiply and scale bitmap strikes cleanly to target px_h. */
  if (slot->bitmap.pixel_mode == KGY_FT_PIXEL_MODE_BGRA) {
    int32_t dst_h = gh > px_h + 2 ? px_h : gh;
    int32_t dst_w = gh > px_h + 2 ? (int32_t)((float)gw * ((float)dst_h / (float)gh) + 0.5f) : gw;
    if (dst_w < 1) dst_w = 1;
    if (dst_h < 1) dst_h = 1;
    if (advance < (float)dst_w) advance = (float)dst_w + 1.0f;
    int32_t bx = 0;
    int32_t by = (line_h - dst_h) / 2;
    int32_t total = 20 + dst_w * dst_h * 4;
    moonbit_bytes_t out = moonbit_make_bytes(total, 0);
    kgy_write_u32_le_buf((uint8_t *)out + 0, (uint32_t)dst_w);
    kgy_write_u32_le_buf((uint8_t *)out + 4, (uint32_t)dst_h);
    kgy_write_u32_le_buf((uint8_t *)out + 8, (uint32_t)bx);
    kgy_write_u32_le_buf((uint8_t *)out + 12, (uint32_t)by);
    kgy_write_f32_le_buf((uint8_t *)out + 16, advance);
    uint8_t *dst = (uint8_t *)out + 20;
    int pitch = slot->bitmap.pitch;
    for (int32_t dy = 0; dy < dst_h; dy++) {
      int32_t sy = (dy * gh) / dst_h;
      const uint8_t *src_row = pitch >= 0
        ? (const uint8_t *)slot->bitmap.buffer + (size_t)sy * (size_t)pitch
        : (const uint8_t *)slot->bitmap.buffer + (size_t)(gh - 1 - sy) * (size_t)(-pitch);
      for (int32_t dx = 0; dx < dst_w; dx++) {
        int32_t sx = (dx * gw) / dst_w;
        uint32_t pb = src_row[sx * 4 + 0];
        uint32_t pg = src_row[sx * 4 + 1];
        uint32_t pr = src_row[sx * 4 + 2];
        uint32_t a  = src_row[sx * 4 + 3];
        size_t off = (size_t)(dy * dst_w + dx) * 4;
        if (a == 0U) {
          dst[off + 0] = 0; dst[off + 1] = 0; dst[off + 2] = 0; dst[off + 3] = 0;
        } else if (a == 255U) {
          dst[off + 0] = (uint8_t)pr;
          dst[off + 1] = (uint8_t)pg;
          dst[off + 2] = (uint8_t)pb;
          dst[off + 3] = 255;
        } else {
          uint32_t ur = (pr * 255U + (a >> 1)) / a;
          uint32_t ug = (pg * 255U + (a >> 1)) / a;
          uint32_t ub = (pb * 255U + (a >> 1)) / a;
          dst[off + 0] = (uint8_t)(ur > 255U ? 255U : ur);
          dst[off + 1] = (uint8_t)(ug > 255U ? 255U : ug);
          dst[off + 2] = (uint8_t)(ub > 255U ? 255U : ub);
          dst[off + 3] = (uint8_t)a;
        }
      }
    }
    return out;
  }
  /* Match Windows shared visual baseline inside line_h so CJK & Latin align cleanly. */
  int32_t baseline_in_line = (line_h + (int32_t)(eff * 0.72f)) / 2;
  int32_t bx = (int32_t)slot->bitmap_left;
  int32_t by = baseline_in_line - (int32_t)slot->bitmap_top;
  int32_t total = 20 + gw * gh;
  moonbit_bytes_t out = moonbit_make_bytes(total, 0);
  kgy_write_u32_le_buf((uint8_t *)out + 0, (uint32_t)gw);
  kgy_write_u32_le_buf((uint8_t *)out + 4, (uint32_t)gh);
  kgy_write_u32_le_buf((uint8_t *)out + 8, (uint32_t)bx);
  kgy_write_u32_le_buf((uint8_t *)out + 12, (uint32_t)by);
  kgy_write_f32_le_buf((uint8_t *)out + 16, advance);
  uint8_t *alpha_dst = (uint8_t *)out + 20;
  int pitch = slot->bitmap.pitch;
  for (int32_t row = 0; row < gh; row++) {
    const uint8_t *src_row = pitch >= 0
      ? (const uint8_t *)slot->bitmap.buffer + (size_t)row * (size_t)pitch
      : (const uint8_t *)slot->bitmap.buffer + (size_t)(gh - 1 - row) * (size_t)(-pitch);
    if (slot->bitmap.pixel_mode == KGY_FT_PIXEL_MODE_MONO) {
      for (int32_t col = 0; col < gw; col++) {
        uint8_t byte = src_row[col >> 3];
        alpha_dst[row * gw + col] = (byte & (0x80U >> (col & 7))) ? 255U : 0U;
      }
    } else {
      memcpy(alpha_dst + (size_t)row * (size_t)gw, src_row, (size_t)gw);
    }
  }
  return out;
#elif defined(__APPLE__)
  int32_t out_len = 0;
  uint8_t *pkt = kgy_macos_rasterize_glyph_utf8((const char *)cluster_utf8, len, eff, weight, monospace, &out_len);
  if (!pkt || out_len <= 0) {
    if (pkt) free(pkt);
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes(out_len, 0);
  memcpy((uint8_t *)out, pkt, (size_t)out_len);
  free(pkt);
  return out;
#else
  (void)eff;
  (void)weight;
  (void)monospace;
  return moonbit_make_bytes(0, 0);
#endif
}
