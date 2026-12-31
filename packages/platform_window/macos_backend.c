/*
 * Kaguya macOS Native Backend (CoreText + Metal Uber-Quad + Cocoa NSWindow)
 *
 * Pure C + dynamic dlopen/objc_msgSend implementation:
 * - Zero Xcode / Swift / .xcodeproj dependencies
 * - Zero OS-specific cc-link-flags required in moon.pkg (works on Windows/Linux/macOS)
 * - Strict arm64 & x86_64 objc_msgSend ABI typed casts
 * - NSAutoreleasePool (objc_autoreleasePoolPush/Pop) guards on every frame & text call
 */

#include "kaguya_window_internal.h"

#if !defined(__APPLE__)
typedef int kgy_macos_backend_non_apple_unit;
#else

#include <ctype.h>
#include <dlfcn.h>
#include <math.h>
#include <poll.h>
#include <pthread.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <mach/mach.h>

/* ========================================================================= */
/* Minimal Pure-C Objective-C / CoreFoundation / CoreGraphics / Metal Types  */
/* ========================================================================= */

typedef void *KgyObjcId;
typedef void *KgyObjcClass;
typedef void *KgyObjcSel;
typedef void *KgyObjcProtocol;
typedef void *KgyObjcIvar;
typedef signed char KgyObjcBool;

typedef struct {
  double x;
  double y;
} KgyMacPoint;

typedef struct {
  double width;
  double height;
} KgyMacSize;

typedef struct {
  KgyMacPoint origin;
  KgyMacSize size;
} KgyMacRect;

typedef struct {
  uintptr_t location;
  uintptr_t length;
} KgyNSRange;

typedef struct {
  intptr_t location;
  intptr_t length;
} KgyCFRange;

typedef struct {
  uintptr_t x;
  uintptr_t y;
  uintptr_t z;
} KgyMTLOrigin;

typedef struct {
  uintptr_t width;
  uintptr_t height;
  uintptr_t depth;
} KgyMTLSize;

typedef struct {
  KgyMTLOrigin origin;
  KgyMTLSize size;
} KgyMTLRegion;

typedef struct {
  double originX;
  double originY;
  double width;
  double height;
  double znear;
  double zfar;
} KgyMTLViewport;

typedef struct {
  uintptr_t x;
  uintptr_t y;
  uintptr_t width;
  uintptr_t height;
} KgyMTLScissorRect;

typedef struct {
  double red;
  double green;
  double blue;
  double alpha;
} KgyMTLClearColor;

#define KGY_NS_NOT_FOUND (~(uintptr_t)0)

/* ========================================================================= */
/* Dynamic Symbol Tables (libobjc, CoreFoundation, CoreGraphics, CoreText,   */
/* AppKit, QuartzCore, Metal)                                                */
/* ========================================================================= */

typedef struct {
  int loaded;
  int ok;
  void *lib;
  KgyObjcClass (*getClass)(const char *);
  KgyObjcSel (*selRegisterName)(const char *);
  void (*msgSend)(void);
  void (*msgSendStret)(void);
  KgyObjcClass (*allocateClassPair)(KgyObjcClass, const char *, size_t);
  void (*registerClassPair)(KgyObjcClass);
  KgyObjcBool (*classAddMethod)(KgyObjcClass, KgyObjcSel, void *, const char *);
  KgyObjcBool (*classAddIvar)(KgyObjcClass, const char *, size_t, uint8_t, const char *);
  KgyObjcBool (*classAddProtocol)(KgyObjcClass, KgyObjcProtocol);
  KgyObjcProtocol (*getProtocol)(const char *);
  KgyObjcIvar (*classGetInstanceVariable)(KgyObjcClass, const char *);
  ptrdiff_t (*ivarGetOffset)(KgyObjcIvar);
  KgyObjcClass (*objectGetClass)(KgyObjcId);
  void *(*autoreleasePoolPush)(void);
  void (*autoreleasePoolPop)(void *);
} KgyObjcApi;

static KgyObjcApi g_objc;

static int kgy_mac_load_objc(void) {
  if (g_objc.loaded) return g_objc.ok;
  g_objc.loaded = 1;
  g_objc.lib = dlopen("/usr/lib/libobjc.A.dylib", RTLD_LAZY | RTLD_GLOBAL);
  if (!g_objc.lib) g_objc.lib = dlopen(NULL, RTLD_LAZY);
  if (!g_objc.lib) return 0;

  *(void **)(&g_objc.getClass) = dlsym(g_objc.lib, "objc_getClass");
  *(void **)(&g_objc.selRegisterName) = dlsym(g_objc.lib, "sel_registerName");
  *(void **)(&g_objc.msgSend) = dlsym(g_objc.lib, "objc_msgSend");
  *(void **)(&g_objc.msgSendStret) = dlsym(g_objc.lib, "objc_msgSend_stret");
  *(void **)(&g_objc.allocateClassPair) = dlsym(g_objc.lib, "objc_allocateClassPair");
  *(void **)(&g_objc.registerClassPair) = dlsym(g_objc.lib, "objc_registerClassPair");
  *(void **)(&g_objc.classAddMethod) = dlsym(g_objc.lib, "class_addMethod");
  *(void **)(&g_objc.classAddIvar) = dlsym(g_objc.lib, "class_addIvar");
  *(void **)(&g_objc.classAddProtocol) = dlsym(g_objc.lib, "class_addProtocol");
  *(void **)(&g_objc.getProtocol) = dlsym(g_objc.lib, "objc_getProtocol");
  *(void **)(&g_objc.classGetInstanceVariable) = dlsym(g_objc.lib, "class_getInstanceVariable");
  *(void **)(&g_objc.ivarGetOffset) = dlsym(g_objc.lib, "ivar_getOffset");
  *(void **)(&g_objc.objectGetClass) = dlsym(g_objc.lib, "object_getClass");
  *(void **)(&g_objc.autoreleasePoolPush) = dlsym(g_objc.lib, "objc_autoreleasePoolPush");
  *(void **)(&g_objc.autoreleasePoolPop) = dlsym(g_objc.lib, "objc_autoreleasePoolPop");

  g_objc.ok = (g_objc.getClass && g_objc.selRegisterName && g_objc.msgSend &&
               g_objc.autoreleasePoolPush && g_objc.autoreleasePoolPop) ? 1 : 0;
  return g_objc.ok;
}

static inline void *kgy_mac_pool_push(void) {
  return (g_objc.ok && g_objc.autoreleasePoolPush) ? g_objc.autoreleasePoolPush() : NULL;
}

static inline void kgy_mac_pool_pop(void *pool) {
  if (pool && g_objc.ok && g_objc.autoreleasePoolPop) {
    g_objc.autoreleasePoolPop(pool);
  }
}

static inline KgyObjcClass kgy_cls(const char *name) {
  return g_objc.getClass ? g_objc.getClass(name) : NULL;
}

static inline KgyObjcSel kgy_sel(const char *name) {
  return g_objc.selRegisterName ? g_objc.selRegisterName(name) : NULL;
}

/* Strictly typed arm64/x86_64 objc_msgSend wrappers (never variadic!). */
static inline KgyObjcId kgy_msg_id0(KgyObjcId obj, KgyObjcSel sel) {
  return ((KgyObjcId (*)(KgyObjcId, KgyObjcSel))g_objc.msgSend)(obj, sel);
}

static inline KgyObjcId kgy_msg_id1_id(KgyObjcId obj, KgyObjcSel sel, KgyObjcId a) {
  return ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, KgyObjcId))g_objc.msgSend)(obj, sel, a);
}

static inline KgyObjcId kgy_msg_id1_cstr(KgyObjcId obj, KgyObjcSel sel, const char *a) {
  return ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, const char *))g_objc.msgSend)(obj, sel, a);
}

static inline KgyObjcId kgy_msg_id1_u64(KgyObjcId obj, KgyObjcSel sel, uintptr_t a) {
  return ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, uintptr_t))g_objc.msgSend)(obj, sel, a);
}

static inline KgyObjcId kgy_msg_id1_f64(KgyObjcId obj, KgyObjcSel sel, double a) {
  return ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, double))g_objc.msgSend)(obj, sel, a);
}

static inline void kgy_msg_void0(KgyObjcId obj, KgyObjcSel sel) {
  ((void (*)(KgyObjcId, KgyObjcSel))g_objc.msgSend)(obj, sel);
}

static inline void kgy_msg_void1_id(KgyObjcId obj, KgyObjcSel sel, KgyObjcId a) {
  ((void (*)(KgyObjcId, KgyObjcSel, KgyObjcId))g_objc.msgSend)(obj, sel, a);
}

static inline void kgy_msg_void1_bool(KgyObjcId obj, KgyObjcSel sel, KgyObjcBool a) {
  ((void (*)(KgyObjcId, KgyObjcSel, KgyObjcBool))g_objc.msgSend)(obj, sel, a);
}

static inline void kgy_msg_void1_u64(KgyObjcId obj, KgyObjcSel sel, uintptr_t a) {
  ((void (*)(KgyObjcId, KgyObjcSel, uintptr_t))g_objc.msgSend)(obj, sel, a);
}

static inline void kgy_msg_void1_f64(KgyObjcId obj, KgyObjcSel sel, double a) {
  ((void (*)(KgyObjcId, KgyObjcSel, double))g_objc.msgSend)(obj, sel, a);
}

static inline void kgy_msg_void1_size(KgyObjcId obj, KgyObjcSel sel, KgyMacSize a) {
  ((void (*)(KgyObjcId, KgyObjcSel, KgyMacSize))g_objc.msgSend)(obj, sel, a);
}

static inline KgyObjcBool kgy_msg_bool0(KgyObjcId obj, KgyObjcSel sel) {
  return ((KgyObjcBool (*)(KgyObjcId, KgyObjcSel))g_objc.msgSend)(obj, sel);
}

static inline KgyObjcBool kgy_msg_bool1_id(KgyObjcId obj, KgyObjcSel sel, KgyObjcId a) {
  return ((KgyObjcBool (*)(KgyObjcId, KgyObjcSel, KgyObjcId))g_objc.msgSend)(obj, sel, a);
}

static inline KgyObjcBool kgy_msg_bool1_i64(KgyObjcId obj, KgyObjcSel sel, intptr_t a) {
  return ((KgyObjcBool (*)(KgyObjcId, KgyObjcSel, intptr_t))g_objc.msgSend)(obj, sel, a);
}

static inline KgyObjcBool kgy_msg_bool2_id(KgyObjcId obj, KgyObjcSel sel, KgyObjcId a, KgyObjcId b) {
  return ((KgyObjcBool (*)(KgyObjcId, KgyObjcSel, KgyObjcId, KgyObjcId))g_objc.msgSend)(obj, sel, a, b);
}

static inline uintptr_t kgy_msg_u64_0(KgyObjcId obj, KgyObjcSel sel) {
  return ((uintptr_t (*)(KgyObjcId, KgyObjcSel))g_objc.msgSend)(obj, sel);
}

static inline uint16_t kgy_msg_u16_0(KgyObjcId obj, KgyObjcSel sel) {
  return ((uint16_t (*)(KgyObjcId, KgyObjcSel))g_objc.msgSend)(obj, sel);
}

static inline double kgy_msg_f64_0(KgyObjcId obj, KgyObjcSel sel) {
  return ((double (*)(KgyObjcId, KgyObjcSel))g_objc.msgSend)(obj, sel);
}

static inline const char *kgy_msg_cstr0(KgyObjcId obj, KgyObjcSel sel) {
  return ((const char *(*)(KgyObjcId, KgyObjcSel))g_objc.msgSend)(obj, sel);
}

static inline KgyMacPoint kgy_msg_point0(KgyObjcId obj, KgyObjcSel sel) {
  return ((KgyMacPoint (*)(KgyObjcId, KgyObjcSel))g_objc.msgSend)(obj, sel);
}

static inline KgyMacPoint kgy_msg_point_pt_id(KgyObjcId obj, KgyObjcSel sel, KgyMacPoint pt, KgyObjcId v) {
  return ((KgyMacPoint (*)(KgyObjcId, KgyObjcSel, KgyMacPoint, KgyObjcId))g_objc.msgSend)(obj, sel, pt, v);
}

static inline KgyMacRect kgy_msg_rect0(KgyObjcId obj, KgyObjcSel sel) {
#if defined(__x86_64__)
  KgyMacRect r;
  memset(&r, 0, sizeof(r));
  if (g_objc.msgSendStret) {
    ((void (*)(KgyMacRect *, KgyObjcId, KgyObjcSel))g_objc.msgSendStret)(&r, obj, sel);
  }
  return r;
#else
  return ((KgyMacRect (*)(KgyObjcId, KgyObjcSel))g_objc.msgSend)(obj, sel);
#endif
}

static inline KgyMacRect kgy_msg_rect1_rect(KgyObjcId obj, KgyObjcSel sel, KgyMacRect a) {
#if defined(__x86_64__)
  KgyMacRect r;
  memset(&r, 0, sizeof(r));
  if (g_objc.msgSendStret) {
    ((void (*)(KgyMacRect *, KgyObjcId, KgyObjcSel, KgyMacRect))g_objc.msgSendStret)(&r, obj, sel, a);
  }
  return r;
#else
  return ((KgyMacRect (*)(KgyObjcId, KgyObjcSel, KgyMacRect))g_objc.msgSend)(obj, sel, a);
#endif
}

static inline KgyMacRect kgy_msg_rect1_rect_id(KgyObjcId obj, KgyObjcSel sel, KgyMacRect a, KgyObjcId b) {
#if defined(__x86_64__)
  KgyMacRect r;
  memset(&r, 0, sizeof(r));
  if (g_objc.msgSendStret) {
    ((void (*)(KgyMacRect *, KgyObjcId, KgyObjcSel, KgyMacRect, KgyObjcId))g_objc.msgSendStret)(&r, obj, sel, a, b);
  }
  return r;
#else
  return ((KgyMacRect (*)(KgyObjcId, KgyObjcSel, KgyMacRect, KgyObjcId))g_objc.msgSend)(obj, sel, a, b);
#endif
}

static KgyObjcId kgy_nsstring_from_utf8(const char *utf8, int32_t len) {
  KgyObjcClass cls = kgy_cls("NSString");
  if (!cls) return NULL;
  if (!utf8 || len <= 0) {
    return kgy_msg_id1_cstr((KgyObjcId)cls, kgy_sel("stringWithUTF8String:"), "");
  }
  KgyObjcId obj = kgy_msg_id0((KgyObjcId)cls, kgy_sel("alloc"));
  if (!obj) return NULL;
  /* initWithBytes:length:encoding: (NSUTF8StringEncoding = 4) */
  KgyObjcId s = ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, const void *, uintptr_t, uintptr_t))g_objc.msgSend)(
    obj, kgy_sel("initWithBytes:length:encoding:"), utf8, (uintptr_t)len, (uintptr_t)4
  );
  if (!s) return NULL;
  return kgy_msg_id0(s, kgy_sel("autorelease"));
}

static void kgy_mac_copy_str(char *dst, size_t cap, const char *src) {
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

/* ========================================================================= */
/* Process Resident Memory (mach_task_basic_info) for AutoreleasePool Tests  */
/* ========================================================================= */

uint64_t kgy_macos_resident_memory_bytes(void) {
  struct mach_task_basic_info info;
  mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
  memset(&info, 0, sizeof(info));
  kern_return_t kr = task_info(
    mach_task_self(),
    MACH_TASK_BASIC_INFO,
    (task_info_t)&info,
    &count
  );
  if (kr != KERN_SUCCESS) return 0ULL;
  return (uint64_t)info.resident_size;
}

/* ========================================================================= */
/* CoreFoundation / CoreGraphics / CoreText Text Shaping & Color Emoji       */
/* ========================================================================= */

typedef struct {
  int loaded;
  int ok;
  void *cf_lib;
  void *cg_lib;
  void *ct_lib;
  void (*CFRelease)(const void *);
  const void *(*CFStringCreateWithBytes)(const void *, const uint8_t *, intptr_t, uint32_t, uint8_t);
  intptr_t (*CFStringGetLength)(const void *);
  const void *(*CFDictionaryCreate)(const void *, const void **, const void **, intptr_t, const void *, const void *);
  const void *(*CFAttributedStringCreate)(const void *, const void *, const void *);
  const void *cf_key_cbs;
  const void *cf_val_cbs;
  const void *cf_bool_true;
  const void *ct_font_attr_key;
  const void *ct_fg_from_ctx_key;
  const void *(*CTFontCreateUIFontForLanguage)(uint32_t, double, const void *);
  const void *(*CTFontCreateWithName)(const void *, double, const void *);
  const void *(*CTFontCreateCopyWithSymbolicTraits)(const void *, double, const void *, uint32_t, uint32_t);
  const void *(*CTFontCreateForString)(const void *, const void *, KgyCFRange);
  uint32_t (*CTFontGetSymbolicTraits)(const void *);
  const void *(*CTLineCreateWithAttributedString)(const void *);
  double (*CTLineGetTypographicBounds)(const void *, double *, double *, double *);
  void (*CTLineDraw)(const void *, void *);
  void *(*CGColorSpaceCreateDeviceRGB)(void);
  void *(*CGColorSpaceCreateDeviceGray)(void);
  void (*CGColorSpaceRelease)(void *);
  void *(*CGBitmapContextCreate)(void *, size_t, size_t, size_t, size_t, void *, uint32_t);
  void (*CGContextRelease)(void *);
  void (*CGContextSetShouldAntialias)(void *, uint8_t);
  void (*CGContextSetAllowsFontSmoothing)(void *, uint8_t);
  void (*CGContextSetShouldSubpixelPositioning)(void *, uint8_t);
  void (*CGContextSetGrayFillColor)(void *, double, double);
  void (*CGContextSetTextPosition)(void *, double, double);
  void *(*CGDataProviderCreateWithData)(void *, const void *, size_t, void *);
  void (*CGDataProviderRelease)(void *);
  void *(*CGImageCreate)(
    size_t, size_t, size_t, size_t, size_t, void *, uint32_t, void *,
    const double *, uint8_t, int
  );
  void (*CGImageRelease)(void *);
} KgyCoreTextApi;

typedef struct {
  int32_t size_x2;
  int32_t weight_bucket;
  int32_t monospace;
  const void *font;
} KgyCtFontCacheEntry;

static KgyCoreTextApi g_ct;
static KgyCtFontCacheEntry g_ct_fonts[64];
static int32_t g_ct_font_count = 0;

static int kgy_mac_load_coretext(void) {
  if (g_ct.loaded) return g_ct.ok;
  g_ct.loaded = 1;
  (void)kgy_mac_load_objc();
  /*
   * Preload Foundation + AppKit and initialize NSFont BEFORE CoreText creates any CTFont.
   * Otherwise CoreText caches unbridged __NSCFType instances before UIFoundation registers
   * the CTFont <-> NSFont toll-free bridge, causing NSWindow creation to throw
   * NSInvalidArgumentException (-[__NSCFType initWithTypefaceInfo:key:renderingMode:]).
   */
  (void)dlopen("/System/Library/Frameworks/Foundation.framework/Foundation", RTLD_LAZY | RTLD_GLOBAL);
  (void)dlopen("/System/Library/Frameworks/AppKit.framework/AppKit", RTLD_LAZY | RTLD_GLOBAL);
  if (g_objc.ok) {
    void *pool = kgy_mac_pool_push();
    KgyObjcClass ns_font_cls = kgy_cls("NSFont");
    if (ns_font_cls) {
      (void)kgy_msg_id0((KgyObjcId)ns_font_cls, kgy_sel("class"));
    }
    kgy_mac_pool_pop(pool);
  }
  g_ct.cf_lib = dlopen("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation", RTLD_LAZY | RTLD_GLOBAL);
  g_ct.cg_lib = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY | RTLD_GLOBAL);
  g_ct.ct_lib = dlopen("/System/Library/Frameworks/CoreText.framework/CoreText", RTLD_LAZY | RTLD_GLOBAL);
  if (!g_ct.cf_lib || !g_ct.cg_lib || !g_ct.ct_lib) return 0;

  *(void **)(&g_ct.CFRelease) = dlsym(g_ct.cf_lib, "CFRelease");
  *(void **)(&g_ct.CFStringCreateWithBytes) = dlsym(g_ct.cf_lib, "CFStringCreateWithBytes");
  *(void **)(&g_ct.CFStringGetLength) = dlsym(g_ct.cf_lib, "CFStringGetLength");
  *(void **)(&g_ct.CFDictionaryCreate) = dlsym(g_ct.cf_lib, "CFDictionaryCreate");
  *(void **)(&g_ct.CFAttributedStringCreate) = dlsym(g_ct.cf_lib, "CFAttributedStringCreate");
  g_ct.cf_key_cbs = dlsym(g_ct.cf_lib, "kCFTypeDictionaryKeyCallBacks");
  g_ct.cf_val_cbs = dlsym(g_ct.cf_lib, "kCFTypeDictionaryValueCallBacks");
  const void **bool_true_ptr = (const void **)dlsym(g_ct.cf_lib, "kCFBooleanTrue");
  g_ct.cf_bool_true = bool_true_ptr ? *bool_true_ptr : NULL;

  const void **font_attr_ptr = (const void **)dlsym(g_ct.ct_lib, "kCTFontAttributeName");
  g_ct.ct_font_attr_key = font_attr_ptr ? *font_attr_ptr : NULL;
  const void **fg_ctx_ptr = (const void **)dlsym(g_ct.ct_lib, "kCTForegroundColorFromContextAttributeName");
  g_ct.ct_fg_from_ctx_key = fg_ctx_ptr ? *fg_ctx_ptr : NULL;
  *(void **)(&g_ct.CTFontCreateUIFontForLanguage) = dlsym(g_ct.ct_lib, "CTFontCreateUIFontForLanguage");
  *(void **)(&g_ct.CTFontCreateWithName) = dlsym(g_ct.ct_lib, "CTFontCreateWithName");
  *(void **)(&g_ct.CTFontCreateCopyWithSymbolicTraits) = dlsym(g_ct.ct_lib, "CTFontCreateCopyWithSymbolicTraits");
  *(void **)(&g_ct.CTFontCreateForString) = dlsym(g_ct.ct_lib, "CTFontCreateForString");
  *(void **)(&g_ct.CTFontGetSymbolicTraits) = dlsym(g_ct.ct_lib, "CTFontGetSymbolicTraits");
  *(void **)(&g_ct.CTLineCreateWithAttributedString) = dlsym(g_ct.ct_lib, "CTLineCreateWithAttributedString");
  *(void **)(&g_ct.CTLineGetTypographicBounds) = dlsym(g_ct.ct_lib, "CTLineGetTypographicBounds");
  *(void **)(&g_ct.CTLineDraw) = dlsym(g_ct.ct_lib, "CTLineDraw");

  *(void **)(&g_ct.CGColorSpaceCreateDeviceRGB) = dlsym(g_ct.cg_lib, "CGColorSpaceCreateDeviceRGB");
  *(void **)(&g_ct.CGColorSpaceCreateDeviceGray) = dlsym(g_ct.cg_lib, "CGColorSpaceCreateDeviceGray");
  *(void **)(&g_ct.CGColorSpaceRelease) = dlsym(g_ct.cg_lib, "CGColorSpaceRelease");
  *(void **)(&g_ct.CGBitmapContextCreate) = dlsym(g_ct.cg_lib, "CGBitmapContextCreate");
  *(void **)(&g_ct.CGContextRelease) = dlsym(g_ct.cg_lib, "CGContextRelease");
  *(void **)(&g_ct.CGContextSetShouldAntialias) = dlsym(g_ct.cg_lib, "CGContextSetShouldAntialias");
  *(void **)(&g_ct.CGContextSetAllowsFontSmoothing) = dlsym(g_ct.cg_lib, "CGContextSetAllowsFontSmoothing");
  *(void **)(&g_ct.CGContextSetShouldSubpixelPositioning) = dlsym(g_ct.cg_lib, "CGContextSetShouldSubpixelPositioning");
  *(void **)(&g_ct.CGContextSetGrayFillColor) = dlsym(g_ct.cg_lib, "CGContextSetGrayFillColor");
  *(void **)(&g_ct.CGContextSetTextPosition) = dlsym(g_ct.cg_lib, "CGContextSetTextPosition");
  *(void **)(&g_ct.CGDataProviderCreateWithData) = dlsym(g_ct.cg_lib, "CGDataProviderCreateWithData");
  *(void **)(&g_ct.CGDataProviderRelease) = dlsym(g_ct.cg_lib, "CGDataProviderRelease");
  *(void **)(&g_ct.CGImageCreate) = dlsym(g_ct.cg_lib, "CGImageCreate");
  *(void **)(&g_ct.CGImageRelease) = dlsym(g_ct.cg_lib, "CGImageRelease");

  g_ct.ok = (g_ct.CFRelease && g_ct.CFStringCreateWithBytes && g_ct.CFStringGetLength &&
             g_ct.CFDictionaryCreate && g_ct.CFAttributedStringCreate && g_ct.ct_font_attr_key &&
             g_ct.CTFontCreateUIFontForLanguage && g_ct.CTLineCreateWithAttributedString &&
             g_ct.CTLineGetTypographicBounds && g_ct.CTLineDraw &&
             g_ct.CGColorSpaceCreateDeviceRGB && g_ct.CGColorSpaceCreateDeviceGray &&
             g_ct.CGBitmapContextCreate && g_ct.CGContextRelease) ? 1 : 0;
  return g_ct.ok;
}

static const void *kgy_ct_get_base_font(float font_size, int32_t weight, int32_t monospace) {
  float eff = font_size < 6.0f ? 6.0f : font_size;
  int32_t size_x2 = (int32_t)(eff * 2.0f + 0.5f);
  int32_t wb = weight >= 600 ? 700 : 400;
  int32_t mono = monospace ? 1 : 0;
  for (int32_t i = 0; i < g_ct_font_count; i++) {
    if (g_ct_fonts[i].size_x2 == size_x2 &&
        g_ct_fonts[i].weight_bucket == wb &&
        g_ct_fonts[i].monospace == mono) {
      return g_ct_fonts[i].font;
    }
  }
  const void *base = NULL;
  if (mono && g_ct.CTFontCreateWithName && g_ct.CFStringCreateWithBytes) {
    const void *name_cf = g_ct.CFStringCreateWithBytes(
      NULL, (const uint8_t *)"Menlo", 5, 0x08000100U /* UTF8 */, 0
    );
    if (name_cf) {
      base = g_ct.CTFontCreateWithName(name_cf, (double)eff, NULL);
      g_ct.CFRelease(name_cf);
    }
  }
  if (!base) {
    base = g_ct.CTFontCreateUIFontForLanguage(2U /* kCTFontUIFontSystem */, (double)eff, NULL);
  }
  if (!base) return NULL;
  if (wb >= 700 && g_ct.CTFontCreateCopyWithSymbolicTraits) {
    const void *bold = g_ct.CTFontCreateCopyWithSymbolicTraits(
      base, (double)eff, NULL, 2U /* kCTFontBoldTrait */, 2U
    );
    if (bold) {
      g_ct.CFRelease(base);
      base = bold;
    }
  }
  if (g_ct_font_count < 64) {
    g_ct_fonts[g_ct_font_count].size_x2 = size_x2;
    g_ct_fonts[g_ct_font_count].weight_bucket = wb;
    g_ct_fonts[g_ct_font_count].monospace = mono;
    g_ct_fonts[g_ct_font_count].font = base;
    g_ct_font_count++;
  }
  return base;
}

static uint32_t kgy_mac_utf8_first_cp(const uint8_t *s, int32_t len) {
  if (!s || len <= 0) return 0;
  uint8_t b0 = s[0];
  if (b0 < 0x80) return (uint32_t)b0;
  if ((b0 & 0xE0) == 0xC0 && len >= 2) {
    return ((uint32_t)(b0 & 0x1F) << 6) | (uint32_t)(s[1] & 0x3F);
  }
  if ((b0 & 0xF0) == 0xE0 && len >= 3) {
    return ((uint32_t)(b0 & 0x0F) << 12) | ((uint32_t)(s[1] & 0x3F) << 6) | (uint32_t)(s[2] & 0x3F);
  }
  if ((b0 & 0xF8) == 0xF0 && len >= 4) {
    return ((uint32_t)(b0 & 0x07) << 18) | ((uint32_t)(s[1] & 0x3F) << 12) |
           ((uint32_t)(s[2] & 0x3F) << 6) | (uint32_t)(s[3] & 0x3F);
  }
  return (uint32_t)b0;
}

static int kgy_mac_is_emoji_cp(uint32_t cp) {
  if (cp >= 0x1F000U && cp <= 0x1FAFFU) return 1;
  if (cp >= 0x2600U && cp <= 0x27BFU) return 1;
  if (cp == 0x231AU || cp == 0x231BU || cp == 0x23E9U || cp == 0x23F0U) return 1;
  return 0;
}

static void kgy_mac_write_u32_le(uint8_t *dst, uint32_t v) {
  dst[0] = (uint8_t)(v & 0xFFU);
  dst[1] = (uint8_t)((v >> 8) & 0xFFU);
  dst[2] = (uint8_t)((v >> 16) & 0xFFU);
  dst[3] = (uint8_t)((v >> 24) & 0xFFU);
}

static void kgy_mac_write_f32_le(uint8_t *dst, float v) {
  uint32_t bits = 0;
  memcpy(&bits, &v, sizeof(bits));
  kgy_mac_write_u32_le(dst, bits);
}

float kgy_macos_measure_cluster_utf8(
  const char *utf8,
  int32_t len,
  float font_size,
  int32_t weight,
  int32_t monospace
) {
  if (!utf8 || len <= 0) return 0.0f;
  float eff = font_size < 6.0f ? 6.0f : font_size;
  if (!kgy_mac_load_coretext()) {
    uint8_t lead = (uint8_t)utf8[0];
    return lead >= 0xE0 ? eff * 1.0f : eff * 0.6f;
  }
  void *pool = kgy_mac_pool_push();
  float result = 0.0f;
  const void *base_font = kgy_ct_get_base_font(eff, weight, monospace);
  const void *cf_str = g_ct.CFStringCreateWithBytes(
    NULL, (const uint8_t *)utf8, (intptr_t)len, 0x08000100U /* UTF8 */, 0
  );
  if (base_font && cf_str) {
    intptr_t cf_len = g_ct.CFStringGetLength(cf_str);
    const void *run_font = NULL;
    if (cf_len > 0 && g_ct.CTFontCreateForString) {
      KgyCFRange rng = { 0, cf_len };
      run_font = g_ct.CTFontCreateForString(base_font, cf_str, rng);
    }
    const void *use_font = run_font ? run_font : base_font;
    const void *keys[1] = { g_ct.ct_font_attr_key };
    const void *vals[1] = { use_font };
    const void *attrs = g_ct.CFDictionaryCreate(
      NULL, keys, vals, 1, g_ct.cf_key_cbs, g_ct.cf_val_cbs
    );
    if (attrs) {
      const void *astr = g_ct.CFAttributedStringCreate(NULL, cf_str, attrs);
      if (astr) {
        const void *line = g_ct.CTLineCreateWithAttributedString(astr);
        if (line) {
          double asc = 0.0, desc = 0.0, lead = 0.0;
          double adv = g_ct.CTLineGetTypographicBounds(line, &asc, &desc, &lead);
          if (adv > 0.0) result = (float)adv;
          g_ct.CFRelease(line);
        }
        g_ct.CFRelease(astr);
      }
      g_ct.CFRelease(attrs);
    }
    if (run_font) g_ct.CFRelease(run_font);
  }
  if (cf_str) g_ct.CFRelease(cf_str);
  kgy_mac_pool_pop(pool);
  if (result <= 0.0f) {
    uint8_t lead = (uint8_t)utf8[0];
    result = lead >= 0xE0 ? eff * 1.0f : eff * 0.6f;
  }
  return result;
}

uint8_t *kgy_macos_rasterize_glyph_utf8(
  const char *utf8,
  int32_t len,
  float font_size,
  int32_t weight,
  int32_t monospace,
  int32_t *out_len
) {
  if (out_len) *out_len = 0;
  if (!utf8 || len <= 0 || !kgy_mac_load_coretext()) return NULL;
  float eff = font_size < 6.0f ? 6.0f : font_size;
  int32_t line_h = (int32_t)(eff * 1.25f);
  if (line_h < (int32_t)eff + 2) line_h = (int32_t)eff + 2;

  void *pool = kgy_mac_pool_push();
  uint8_t *packet = NULL;
  const void *base_font = kgy_ct_get_base_font(eff, weight, monospace);
  const void *cf_str = g_ct.CFStringCreateWithBytes(
    NULL, (const uint8_t *)utf8, (intptr_t)len, 0x08000100U, 0
  );
  if (!base_font || !cf_str) {
    if (cf_str) g_ct.CFRelease(cf_str);
    kgy_mac_pool_pop(pool);
    return NULL;
  }

  intptr_t cf_len = g_ct.CFStringGetLength(cf_str);
  const void *run_font = NULL;
  if (cf_len > 0 && g_ct.CTFontCreateForString) {
    KgyCFRange rng = { 0, cf_len };
    run_font = g_ct.CTFontCreateForString(base_font, cf_str, rng);
  }
  const void *use_font = run_font ? run_font : base_font;
  uint32_t traits = g_ct.CTFontGetSymbolicTraits ? g_ct.CTFontGetSymbolicTraits(use_font) : 0U;
  uint32_t cp = kgy_mac_utf8_first_cp((const uint8_t *)utf8, len);
  int is_color = ((traits & (1U << 13)) != 0U) || kgy_mac_is_emoji_cp(cp);

  const void *keys[2] = { g_ct.ct_font_attr_key, g_ct.ct_fg_from_ctx_key };
  const void *vals[2] = { use_font, g_ct.cf_bool_true };
  intptr_t attr_count = (!is_color && g_ct.ct_fg_from_ctx_key && g_ct.cf_bool_true) ? 2 : 1;
  const void *attrs = g_ct.CFDictionaryCreate(
    NULL, keys, vals, attr_count, g_ct.cf_key_cbs, g_ct.cf_val_cbs
  );
  const void *astr = attrs ? g_ct.CFAttributedStringCreate(NULL, cf_str, attrs) : NULL;
  const void *line = astr ? g_ct.CTLineCreateWithAttributedString(astr) : NULL;
  if (line) {
    double asc = 0.0, desc = 0.0, lead = 0.0;
    double adv_d = g_ct.CTLineGetTypographicBounds(line, &asc, &desc, &lead);
    float advance = adv_d > 0.0 ? (float)adv_d : (eff * 0.6f);
    int32_t pad = 6;
    int32_t cw = (int32_t)ceil(adv_d > (double)eff ? adv_d : (double)eff) + pad * 2 + 8;
    int32_t ch = (int32_t)ceil(asc + desc > (double)eff * 1.4 ? (asc + desc) : (double)eff * 1.4) + pad * 2 + 8;
    if (cw < 16) cw = 16;
    if (ch < 16) ch = 16;
    if (cw > 512) cw = 512;
    if (ch > 512) ch = 512;

    double baseline_from_bottom = floor(desc + (double)pad + 2.0);
    if (baseline_from_bottom < 2.0) baseline_from_bottom = 2.0;
    int32_t baseline_top = ch - (int32_t)baseline_from_bottom;

    if (is_color) {
      size_t buf_sz = (size_t)cw * (size_t)ch * 4;
      uint8_t *rgba = (uint8_t *)calloc(1, buf_sz);
      void *cs = g_ct.CGColorSpaceCreateDeviceRGB();
      if (rgba && cs) {
        uint32_t flags = 1U /* kCGImageAlphaPremultipliedLast */ | (4U << 12) /* kCGBitmapByteOrder32Big */;
        void *ctx = g_ct.CGBitmapContextCreate(rgba, (size_t)cw, (size_t)ch, 8, (size_t)cw * 4, cs, flags);
        if (ctx) {
          if (g_ct.CGContextSetShouldAntialias) g_ct.CGContextSetShouldAntialias(ctx, 1);
          if (g_ct.CGContextSetTextPosition) g_ct.CGContextSetTextPosition(ctx, (double)pad, baseline_from_bottom);
          g_ct.CTLineDraw(line, ctx);
          g_ct.CGContextRelease(ctx);

          int32_t min_x = cw, min_y = ch, max_x = -1, max_y = -1;
          for (int32_t y = 0; y < ch; y++) {
            for (int32_t x = 0; x < cw; x++) {
              if (rgba[((size_t)y * (size_t)cw + (size_t)x) * 4 + 3] > 0) {
                if (x < min_x) min_x = x;
                if (y < min_y) min_y = y;
                if (x > max_x) max_x = x;
                if (y > max_y) max_y = y;
              }
            }
          }
          if (max_x >= min_x && max_y >= min_y) {
            int32_t gw = max_x - min_x + 1;
            int32_t gh = max_y - min_y + 1;
            int32_t total = 20 + gw * gh * 4;
            packet = (uint8_t *)malloc((size_t)total);
            if (packet) {
              int32_t bx = min_x - pad;
              int32_t by = (line_h - gh) / 2;
              kgy_mac_write_u32_le(packet + 0, (uint32_t)gw);
              kgy_mac_write_u32_le(packet + 4, (uint32_t)gh);
              kgy_mac_write_u32_le(packet + 8, (uint32_t)bx);
              kgy_mac_write_u32_le(packet + 12, (uint32_t)by);
              kgy_mac_write_f32_le(packet + 16, advance);
              uint8_t *dst = packet + 20;
              for (int32_t dy = 0; dy < gh; dy++) {
                for (int32_t dx = 0; dx < gw; dx++) {
                  size_t soff = ((size_t)(min_y + dy) * (size_t)cw + (size_t)(min_x + dx)) * 4;
                  size_t doff = ((size_t)dy * (size_t)gw + (size_t)dx) * 4;
                  uint32_t pr = rgba[soff + 0];
                  uint32_t pg = rgba[soff + 1];
                  uint32_t pb = rgba[soff + 2];
                  uint32_t a = rgba[soff + 3];
                  if (a == 0U) {
                    dst[doff + 0] = 0; dst[doff + 1] = 0; dst[doff + 2] = 0; dst[doff + 3] = 0;
                  } else if (a == 255U) {
                    dst[doff + 0] = (uint8_t)pr;
                    dst[doff + 1] = (uint8_t)pg;
                    dst[doff + 2] = (uint8_t)pb;
                    dst[doff + 3] = 255;
                  } else {
                    uint32_t ur = (pr * 255U + (a >> 1)) / a;
                    uint32_t ug = (pg * 255U + (a >> 1)) / a;
                    uint32_t ub = (pb * 255U + (a >> 1)) / a;
                    dst[doff + 0] = (uint8_t)(ur > 255U ? 255U : ur);
                    dst[doff + 1] = (uint8_t)(ug > 255U ? 255U : ug);
                    dst[doff + 2] = (uint8_t)(ub > 255U ? 255U : ub);
                    dst[doff + 3] = (uint8_t)a;
                  }
                }
              }
              if (out_len) *out_len = total;
            }
          }
        }
      }
      if (cs) g_ct.CGColorSpaceRelease(cs);
      free(rgba);
    } else {
      size_t buf_sz = (size_t)cw * (size_t)ch;
      uint8_t *gray = (uint8_t *)calloc(1, buf_sz);
      void *cs = g_ct.CGColorSpaceCreateDeviceGray();
      if (gray && cs) {
        void *ctx = g_ct.CGBitmapContextCreate(gray, (size_t)cw, (size_t)ch, 8, (size_t)cw, cs, 0U /* kCGImageAlphaNone */);
        if (ctx) {
          if (g_ct.CGContextSetShouldAntialias) g_ct.CGContextSetShouldAntialias(ctx, 1);
          if (g_ct.CGContextSetAllowsFontSmoothing) g_ct.CGContextSetAllowsFontSmoothing(ctx, 0);
          if (g_ct.CGContextSetShouldSubpixelPositioning) g_ct.CGContextSetShouldSubpixelPositioning(ctx, 1);
          if (g_ct.CGContextSetGrayFillColor) g_ct.CGContextSetGrayFillColor(ctx, 1.0, 1.0);
          if (g_ct.CGContextSetTextPosition) g_ct.CGContextSetTextPosition(ctx, (double)pad, baseline_from_bottom);
          g_ct.CTLineDraw(line, ctx);
          g_ct.CGContextRelease(ctx);

          int32_t min_x = cw, min_y = ch, max_x = -1, max_y = -1;
          for (int32_t y = 0; y < ch; y++) {
            for (int32_t x = 0; x < cw; x++) {
              if (gray[(size_t)y * (size_t)cw + (size_t)x] > 0) {
                if (x < min_x) min_x = x;
                if (y < min_y) min_y = y;
                if (x > max_x) max_x = x;
                if (y > max_y) max_y = y;
              }
            }
          }
          if (max_x >= min_x && max_y >= min_y) {
            int32_t gw = max_x - min_x + 1;
            int32_t gh = max_y - min_y + 1;
            int32_t total = 20 + gw * gh;
            packet = (uint8_t *)malloc((size_t)total);
            if (packet) {
              int32_t baseline_in_line = (line_h + (int32_t)(eff * 0.72f)) / 2;
              int32_t bx = min_x - pad;
              int32_t by = baseline_in_line - (baseline_top - min_y);
              kgy_mac_write_u32_le(packet + 0, (uint32_t)gw);
              kgy_mac_write_u32_le(packet + 4, (uint32_t)gh);
              kgy_mac_write_u32_le(packet + 8, (uint32_t)bx);
              kgy_mac_write_u32_le(packet + 12, (uint32_t)by);
              kgy_mac_write_f32_le(packet + 16, advance);
              uint8_t *dst = packet + 20;
              for (int32_t dy = 0; dy < gh; dy++) {
                memcpy(
                  dst + (size_t)dy * (size_t)gw,
                  gray + (size_t)(min_y + dy) * (size_t)cw + (size_t)min_x,
                  (size_t)gw
                );
              }
              if (out_len) *out_len = total;
            }
          } else {
            /* Whitespace glyph: empty bitmap with valid advance. */
            packet = (uint8_t *)malloc(20);
            if (packet) {
              kgy_mac_write_u32_le(packet + 0, 0U);
              kgy_mac_write_u32_le(packet + 4, 0U);
              kgy_mac_write_u32_le(packet + 8, 0U);
              kgy_mac_write_u32_le(packet + 12, 0U);
              kgy_mac_write_f32_le(packet + 16, advance);
              if (out_len) *out_len = 20;
            }
          }
        }
      }
      if (cs) g_ct.CGColorSpaceRelease(cs);
      free(gray);
    }
    g_ct.CFRelease(line);
  }
  if (astr) g_ct.CFRelease(astr);
  if (attrs) g_ct.CFRelease(attrs);
  if (run_font) g_ct.CFRelease(run_font);
  g_ct.CFRelease(cf_str);
  kgy_mac_pool_pop(pool);
  return packet;
}

/* ========================================================================= */
/* Metal 2D Uber-Quad GPU Backend (1:1 Translation of D3D11 HLSL -> MSL)     */
/* ========================================================================= */

typedef struct {
  int loaded;
  int ok;
  void *metal_lib;
  void *quartz_lib;
  KgyObjcId (*MTLCreateSystemDefaultDevice)(void);
} KgyMetalApi;

static KgyMetalApi g_mtl;

static int kgy_mac_load_metal(void) {
  if (g_mtl.loaded) return g_mtl.ok;
  g_mtl.loaded = 1;
  if (!kgy_mac_load_objc()) return 0;
  (void)dlopen("/System/Library/Frameworks/Foundation.framework/Foundation", RTLD_LAZY | RTLD_GLOBAL);
  g_mtl.quartz_lib = dlopen("/System/Library/Frameworks/QuartzCore.framework/QuartzCore", RTLD_LAZY | RTLD_GLOBAL);
  g_mtl.metal_lib = dlopen("/System/Library/Frameworks/Metal.framework/Metal", RTLD_LAZY | RTLD_GLOBAL);
  if (!g_mtl.metal_lib) return 0;
  *(void **)(&g_mtl.MTLCreateSystemDefaultDevice) = dlsym(g_mtl.metal_lib, "MTLCreateSystemDefaultDevice");
  g_mtl.ok = (g_mtl.MTLCreateSystemDefaultDevice != NULL) ? 1 : 0;
  return g_mtl.ok;
}

/* Exact 1:1 MSL port of 96B KGY_HLSL_SRC (10 primitive kinds + gradients/inset/glow/rotation/clip/backdrop/CRT). */
static const char *KGY_MSL_SRC =
  "#include <metal_stdlib>\n"
  "using namespace metal;\n"
  "struct KgyQuad {\n"
  "  float4 rect;\n"
  "  float4 clip;\n"
  "  float4 color;\n"
  "  float4 uv;\n"
  "  float4 params;\n"
  "  float4 aux;\n"
  "};\n"
  "struct PSIn {\n"
  "  float4 pos [[position]];\n"
  "  float4 rect;\n"
  "  float4 clip;\n"
  "  float4 color;\n"
  "  float4 uv;\n"
  "  float4 params;\n"
  "  float4 aux;\n"
  "  float2 texuv;\n"
  "};\n"
  "vertex PSIn vs_main(\n"
  "  uint vid [[vertex_id]],\n"
  "  uint iid [[instance_id]],\n"
  "  device const KgyQuad *quads [[buffer(0)]],\n"
  "  constant float4 &u_viewport [[buffer(1)]]\n"
  ") {\n"
  "  constexpr float2 corners[6] = {\n"
  "    float2(0.0, 0.0), float2(1.0, 0.0), float2(1.0, 1.0),\n"
  "    float2(0.0, 0.0), float2(1.0, 1.0), float2(0.0, 1.0)\n"
  "  };\n"
  "  KgyQuad inp = quads[iid];\n"
  "  float2 c = corners[vid % 6];\n"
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
  "  float2 px = (inp.rect.xy - float2(pad)) + c * (inp.rect.zw + float2(pad * 2.0));\n"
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
  "  o.texuv = mix(inp.uv.xy, inp.uv.zw, c);\n"
  "  return o;\n"
  "}\n"
  "static float kgy_erf(float x) {\n"
  "  float s = sign(x);\n"
  "  float a = abs(x);\n"
  "  float t = 1.0 + (0.278393 + (0.230389 + (0.000972 + 0.078108 * a) * a) * a) * a;\n"
  "  float t2 = t * t;\n"
  "  return s - s / (t2 * t2);\n"
  "}\n"
  "static float kgy_rbox_sdf(float2 p, float4 rect, float radius) {\n"
  "  float2 hs = rect.zw * 0.5;\n"
  "  float2 center = rect.xy + hs;\n"
  "  float r = clamp(radius, 0.0, min(hs.x, hs.y));\n"
  "  float2 q = abs(p - center) - (hs - float2(r, r));\n"
  "  return length(max(q, float2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - r;\n"
  "}\n"
  "static float kgy_box_shadow(float2 p, float4 rect, float radius, float sigma) {\n"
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
  "fragment float4 ps_main(\n"
  "  PSIn inp [[stage_in]],\n"
  "  texture2d<float> u_atlas [[texture(0)]],\n"
  "  texture2d<float> u_rgba_atlas [[texture(1)]],\n"
  "  sampler u_sampler [[sampler(0)]],\n"
  "  sampler u_rgba_sampler [[sampler(1)]]\n"
  ") {\n"
  "  float2 p = inp.pos.xy;\n"
  "  if (p.x < inp.clip.x || p.y < inp.clip.y || p.x > inp.clip.x + inp.clip.z || p.y > inp.clip.y + inp.clip.w) {\n"
  "    discard_fragment();\n"
  "  }\n"
  "  float kind = inp.params.z;\n"
  "  int flags = (int)(inp.params.w + 0.5);\n"
  "  float cm = 1.0;\n"
  "  if ((flags & 2) != 0) {\n"
  "    float cr = (kind >= 1.5 && kind < 2.5) || (kind >= 3.5 && kind < 4.5) || (kind >= 9.5) ? inp.aux.y : ((kind >= 6.5) ? inp.uv.w : inp.uv.y);\n"
  "    if (cr > 0.01) {\n"
  "      cm = clamp(0.5 - kgy_rbox_sdf(p, inp.clip, cr), 0.0, 1.0);\n"
  "      if (cm <= 0.001) discard_fragment();\n"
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
  "  if (kind >= 6.5) {\n"
  "    float d = kgy_rbox_sdf(lp, inp.rect, inp.params.x);\n"
  "    float cov = clamp(0.5 - d, 0.0, 1.0) * cm;\n"
  "    float a = inp.color.a * cov;\n"
  "    if (a <= 0.001) discard_fragment();\n"
  "    return float4(inp.color.rgb * a, a);\n"
  "  }\n"
  "  if (kind >= 5.5 && kind < 6.5) {\n"
  "    float d = kgy_rbox_sdf(lp, inp.rect, inp.params.x);\n"
  "    float falloff = max(1.0, inp.params.y * 0.45);\n"
  "    float halo = exp(-max(d, 0.0) / falloff) * inp.uv.z * cm;\n"
  "    float a = clamp(inp.color.a * halo, 0.0, 1.0);\n"
  "    if (a <= 0.001) discard_fragment();\n"
  "    return float4(inp.color.rgb * a, a);\n"
  "  }\n"
  "  if (kind >= 4.5 && kind < 5.5) {\n"
  "    float d = kgy_rbox_sdf(lp, inp.rect, inp.params.x);\n"
  "    float inside = clamp(0.5 - d, 0.0, 1.0);\n"
  "    if (inside <= 0.001) discard_fragment();\n"
  "    float sp = inp.aux.x;\n"
  "    float4 ir = float4(inp.rect.x + inp.uv.z + sp, inp.rect.y + inp.uv.w + sp, max(0.0, inp.rect.z - sp * 2.0), max(0.0, inp.rect.w - sp * 2.0));\n"
  "    float cov = (1.0 - kgy_box_shadow(lp, ir, max(0.0, inp.params.x - sp), inp.params.y)) * inside * cm;\n"
  "    float a = inp.color.a * cov;\n"
  "    if (a <= 0.001) discard_fragment();\n"
  "    return float4(inp.color.rgb * a, a);\n"
  "  }\n"
  "  if ((kind >= 3.5 && kind < 4.5) || kind >= 9.5) {\n"
  "    float mask = cm;\n"
  "    if (inp.params.x > 0.01) {\n"
  "      mask *= clamp(0.5 - kgy_rbox_sdf(lp, inp.rect, inp.params.x), 0.0, 1.0);\n"
  "    }\n"
  "    float4 tex = u_rgba_atlas.sample(u_rgba_sampler, inp.texuv);\n"
  "    float scale = inp.color.a * mask;\n"
  "    float out_a = tex.a * scale;\n"
  "    if (out_a <= 0.001) discard_fragment();\n"
  "    return float4(tex.rgb * inp.color.rgb * scale, out_a);\n"
  "  }\n"
  "  float cov = 1.0;\n"
  "  float4 use_col = inp.color;\n"
  "  if (kind >= 2.5) {\n"
  "    cov = kgy_box_shadow(lp, inp.rect, inp.params.x, inp.params.y) * cm;\n"
  "  } else if (kind >= 1.5) {\n"
  "    cov = u_atlas.sample(u_sampler, inp.texuv).r * cm;\n"
  "  } else {\n"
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
  "        t = clamp(dot(loc - float2(0.5, 0.5), gdir) + 0.5, 0.0, 1.0);\n"
  "      } else {\n"
  "        t = clamp(length((loc - float2(0.5, 0.5)) * 2.0), 0.0, 1.0);\n"
  "      }\n"
  "      use_col = mix(inp.color, inp.aux, t);\n"
  "    }\n"
  "  }\n"
  "  float a = use_col.a * cov;\n"
  "  if (a <= 0.001) discard_fragment();\n"
  "  return float4(use_col.rgb * a, a);\n"
  "}\n";

typedef struct {
  KgyObjcId device;
  KgyObjcId queue;
  KgyObjcId pso;
  KgyObjcId sampler;
  KgyObjcId quad_buf;
  int32_t quad_buf_cap;
  KgyObjcId r8_tex;
  int32_t r8_w;
  int32_t r8_h;
  KgyObjcId rgba_tex;
  int32_t rgba_w;
  int32_t rgba_h;
  KgyObjcId offscreen_tex;
  int32_t off_w;
  int32_t off_h;
  KgyObjcId metal_layer; /* non-owning if attached to win->ca_metal_layer */
  char adapter_name[192];
} KgyMetalBackend;

static void kgy_mtl_release(KgyObjcId *slot) {
  if (slot && *slot) {
    kgy_msg_void0(*slot, kgy_sel("release"));
    *slot = NULL;
  }
}

static KgyObjcId kgy_mtl_create_tex(KgyObjcId device, uintptr_t fmt, int32_t w, int32_t h, uintptr_t usage) {
  KgyObjcClass td_cls = kgy_cls("MTLTextureDescriptor");
  if (!td_cls || !device || w <= 0 || h <= 0) return NULL;
  KgyObjcId td = ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, uintptr_t, uintptr_t, uintptr_t, KgyObjcBool))g_objc.msgSend)(
    (KgyObjcId)td_cls,
    kgy_sel("texture2DDescriptorWithPixelFormat:width:height:mipmapped:"),
    fmt, (uintptr_t)w, (uintptr_t)h, (KgyObjcBool)0
  );
  if (!td) return NULL;
  kgy_msg_void1_u64(td, kgy_sel("setUsage:"), usage);
  kgy_msg_void1_u64(td, kgy_sel("setStorageMode:"), 0 /* MTLStorageModeShared */);
  return kgy_msg_id1_id(device, kgy_sel("newTextureWithDescriptor:"), td);
}

static void kgy_mtl_replace_region(
  KgyObjcId tex,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const void *bytes,
  uintptr_t bytes_per_row
) {
  if (!tex || !bytes || w <= 0 || h <= 0) return;
  KgyMTLRegion region;
  region.origin.x = (uintptr_t)x;
  region.origin.y = (uintptr_t)y;
  region.origin.z = 0;
  region.size.width = (uintptr_t)w;
  region.size.height = (uintptr_t)h;
  region.size.depth = 1;
  ((void (*)(KgyObjcId, KgyObjcSel, KgyMTLRegion, uintptr_t, const void *, uintptr_t))g_objc.msgSend)(
    tex,
    kgy_sel("replaceRegion:mipmapLevel:withBytes:bytesPerRow:"),
    region, (uintptr_t)0, bytes, bytes_per_row
  );
}

static void kgy_mtl_get_bytes(
  KgyObjcId tex,
  void *dst,
  uintptr_t bytes_per_row,
  int32_t w,
  int32_t h
) {
  if (!tex || !dst || w <= 0 || h <= 0) return;
  KgyMTLRegion region;
  region.origin.x = 0;
  region.origin.y = 0;
  region.origin.z = 0;
  region.size.width = (uintptr_t)w;
  region.size.height = (uintptr_t)h;
  region.size.depth = 1;
  ((void (*)(KgyObjcId, KgyObjcSel, void *, uintptr_t, KgyMTLRegion, uintptr_t))g_objc.msgSend)(
    tex,
    kgy_sel("getBytes:bytesPerRow:fromRegion:mipmapLevel:"),
    dst, bytes_per_row, region, (uintptr_t)0
  );
}

static void kgy_mtl_backend_free(KgyMetalBackend *m) {
  if (!m) return;
  void *pool = kgy_mac_pool_push();
  kgy_mtl_release(&m->offscreen_tex);
  kgy_mtl_release(&m->rgba_tex);
  kgy_mtl_release(&m->r8_tex);
  kgy_mtl_release(&m->quad_buf);
  kgy_mtl_release(&m->sampler);
  kgy_mtl_release(&m->pso);
  kgy_mtl_release(&m->queue);
  kgy_mtl_release(&m->device);
  kgy_mac_pool_pop(pool);
  free(m);
}

static int32_t kgy_mtl_backend_atlas_reset(KgyMetalBackend *m, int32_t w, int32_t h) {
  if (!m || !m->device || w <= 0 || h <= 0) return 0;
  void *pool = kgy_mac_pool_push();
  kgy_mtl_release(&m->r8_tex);
  KgyObjcId tex = kgy_mtl_create_tex(m->device, 10 /* MTLPixelFormatR8Unorm */, w, h, 1 /* ShaderRead */);
  if (tex) {
    uint8_t *zeros = (uint8_t *)calloc((size_t)w * (size_t)h, 1);
    if (zeros) {
      kgy_mtl_replace_region(tex, 0, 0, w, h, zeros, (uintptr_t)w);
      free(zeros);
    }
    m->r8_tex = tex;
    m->r8_w = w;
    m->r8_h = h;
  }
  kgy_mac_pool_pop(pool);
  return m->r8_tex != NULL ? 1 : 0;
}

static int32_t kgy_mtl_backend_rgba_atlas_reset(KgyMetalBackend *m, int32_t w, int32_t h) {
  if (!m || !m->device || w <= 0 || h <= 0) return 0;
  void *pool = kgy_mac_pool_push();
  kgy_mtl_release(&m->rgba_tex);
  KgyObjcId tex = kgy_mtl_create_tex(m->device, 70 /* MTLPixelFormatRGBA8Unorm */, w, h, 1 /* ShaderRead */);
  if (tex) {
    uint8_t *zeros = (uint8_t *)calloc((size_t)w * (size_t)h * 4, 1);
    if (zeros) {
      kgy_mtl_replace_region(tex, 0, 0, w, h, zeros, (uintptr_t)(w * 4));
      free(zeros);
    }
    m->rgba_tex = tex;
    m->rgba_w = w;
    m->rgba_h = h;
  }
  kgy_mac_pool_pop(pool);
  return m->rgba_tex != NULL ? 1 : 0;
}

static KgyMetalBackend *kgy_mtl_backend_create(char *err_out, size_t err_cap) {
  if (!kgy_mac_load_metal()) {
    kgy_mac_copy_str(err_out, err_cap, "Metal.framework unavailable");
    return NULL;
  }
  void *pool = kgy_mac_pool_push();
  KgyObjcId device = g_mtl.MTLCreateSystemDefaultDevice();
  if (!device) {
    kgy_mac_pool_pop(pool);
    kgy_mac_copy_str(err_out, err_cap, "MTLCreateSystemDefaultDevice returned nil");
    return NULL;
  }

  KgyMetalBackend *m = (KgyMetalBackend *)calloc(1, sizeof(KgyMetalBackend));
  if (!m) {
    kgy_msg_void0(device, kgy_sel("release"));
    kgy_mac_pool_pop(pool);
    kgy_mac_copy_str(err_out, err_cap, "out of memory");
    return NULL;
  }
  m->device = device;
  KgyObjcId name_ns = kgy_msg_id0(device, kgy_sel("name"));
  const char *name_c = name_ns ? kgy_msg_cstr0(name_ns, kgy_sel("UTF8String")) : NULL;
  kgy_mac_copy_str(m->adapter_name, sizeof(m->adapter_name), name_c ? name_c : "Apple Metal GPU");

  m->queue = kgy_msg_id0(device, kgy_sel("newCommandQueue"));
  if (!m->queue) {
    kgy_mac_pool_pop(pool);
    kgy_mtl_backend_free(m);
    kgy_mac_copy_str(err_out, err_cap, "Metal newCommandQueue failed");
    return NULL;
  }

  KgyObjcId src_ns = kgy_nsstring_from_utf8(KGY_MSL_SRC, (int32_t)strlen(KGY_MSL_SRC));
  KgyObjcId ns_err = NULL;
  KgyObjcId lib = ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, KgyObjcId, KgyObjcId, KgyObjcId *))g_objc.msgSend)(
    device, kgy_sel("newLibraryWithSource:options:error:"), src_ns, NULL, &ns_err
  );
  if (!lib) {
    kgy_mac_pool_pop(pool);
    kgy_mtl_backend_free(m);
    kgy_mac_copy_str(err_out, err_cap, "Metal MSL shader compilation failed");
    return NULL;
  }
  KgyObjcId vs_fn = kgy_msg_id1_id(lib, kgy_sel("newFunctionWithName:"), kgy_nsstring_from_utf8("vs_main", 7));
  KgyObjcId fs_fn = kgy_msg_id1_id(lib, kgy_sel("newFunctionWithName:"), kgy_nsstring_from_utf8("ps_main", 7));
  kgy_msg_void0(lib, kgy_sel("release"));
  if (!vs_fn || !fs_fn) {
    if (vs_fn) kgy_msg_void0(vs_fn, kgy_sel("release"));
    if (fs_fn) kgy_msg_void0(fs_fn, kgy_sel("release"));
    kgy_mac_pool_pop(pool);
    kgy_mtl_backend_free(m);
    kgy_mac_copy_str(err_out, err_cap, "Metal vs_main/ps_main entry missing");
    return NULL;
  }

  KgyObjcId rpd_cls = (KgyObjcId)kgy_cls("MTLRenderPipelineDescriptor");
  KgyObjcId rpd = kgy_msg_id0(kgy_msg_id0(rpd_cls, kgy_sel("alloc")), kgy_sel("init"));
  kgy_msg_void1_id(rpd, kgy_sel("setVertexFunction:"), vs_fn);
  kgy_msg_void1_id(rpd, kgy_sel("setFragmentFunction:"), fs_fn);
  KgyObjcId ca_arr = kgy_msg_id0(rpd, kgy_sel("colorAttachments"));
  KgyObjcId ca0 = kgy_msg_id1_u64(ca_arr, kgy_sel("objectAtIndexedSubscript:"), 0);
  kgy_msg_void1_u64(ca0, kgy_sel("setPixelFormat:"), 80 /* MTLPixelFormatBGRA8Unorm */);
  kgy_msg_void1_bool(ca0, kgy_sel("setBlendingEnabled:"), 1);
  kgy_msg_void1_u64(ca0, kgy_sel("setSourceRGBBlendFactor:"), 1 /* One */);
  kgy_msg_void1_u64(ca0, kgy_sel("setDestinationRGBBlendFactor:"), 5 /* OneMinusSourceAlpha */);
  kgy_msg_void1_u64(ca0, kgy_sel("setRgbBlendOperation:"), 0 /* Add */);
  kgy_msg_void1_u64(ca0, kgy_sel("setSourceAlphaBlendFactor:"), 1 /* One */);
  kgy_msg_void1_u64(ca0, kgy_sel("setDestinationAlphaBlendFactor:"), 5 /* OneMinusSourceAlpha */);
  kgy_msg_void1_u64(ca0, kgy_sel("setAlphaBlendOperation:"), 0 /* Add */);

  ns_err = NULL;
  m->pso = ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, KgyObjcId, KgyObjcId *))g_objc.msgSend)(
    device, kgy_sel("newRenderPipelineStateWithDescriptor:error:"), rpd, &ns_err
  );
  kgy_msg_void0(rpd, kgy_sel("release"));
  kgy_msg_void0(vs_fn, kgy_sel("release"));
  kgy_msg_void0(fs_fn, kgy_sel("release"));
  if (!m->pso) {
    kgy_mac_pool_pop(pool);
    kgy_mtl_backend_free(m);
    kgy_mac_copy_str(err_out, err_cap, "Metal render pipeline state creation failed");
    return NULL;
  }

  KgyObjcId sd_cls = (KgyObjcId)kgy_cls("MTLSamplerDescriptor");
  KgyObjcId sd = kgy_msg_id0(kgy_msg_id0(sd_cls, kgy_sel("alloc")), kgy_sel("init"));
  kgy_msg_void1_u64(sd, kgy_sel("setMinFilter:"), 1 /* Linear */);
  kgy_msg_void1_u64(sd, kgy_sel("setMagFilter:"), 1 /* Linear */);
  kgy_msg_void1_u64(sd, kgy_sel("setSAddressMode:"), 0 /* ClampToEdge */);
  kgy_msg_void1_u64(sd, kgy_sel("setTAddressMode:"), 0 /* ClampToEdge */);
  m->sampler = kgy_msg_id1_id(device, kgy_sel("newSamplerStateWithDescriptor:"), sd);
  kgy_msg_void0(sd, kgy_sel("release"));

  m->quad_buf_cap = KGY_GPU_QUAD_STRIDE * 256;
  m->quad_buf = ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, uintptr_t, uintptr_t))g_objc.msgSend)(
    device, kgy_sel("newBufferWithLength:options:"), (uintptr_t)m->quad_buf_cap, (uintptr_t)0 /* Shared */
  );
  (void)kgy_mtl_backend_atlas_reset(m, 1, 1);
  (void)kgy_mtl_backend_rgba_atlas_reset(m, 1, 1);
  kgy_mac_pool_pop(pool);

  if (!m->sampler || !m->quad_buf || !m->r8_tex || !m->rgba_tex) {
    kgy_mtl_backend_free(m);
    kgy_mac_copy_str(err_out, err_cap, "Metal buffer/texture initialization failed");
    return NULL;
  }
  return m;
}

static int32_t kgy_mtl_encode_and_draw(
  KgyMetalBackend *m,
  KgyObjcId target_tex,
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
  int32_t full_damage,
  KgyObjcId present_drawable,
  int wait_completed
) {
  if (!m || !target_tex || target_w <= 0 || target_h <= 0) return 0;
  int use_partial = (!full_damage && damage_rects && damage_count > 0 && present_drawable == NULL);
  int32_t extra_bg = use_partial ? 1 : 0;
  int32_t draw_count = (quad_count > 0 ? quad_count : 0) + extra_bg;
  int32_t needed = draw_count * KGY_GPU_QUAD_STRIDE;
  if (needed < KGY_GPU_QUAD_STRIDE) needed = KGY_GPU_QUAD_STRIDE;
  if (needed > m->quad_buf_cap) {
    int32_t next_cap = m->quad_buf_cap > 0 ? m->quad_buf_cap * 2 : KGY_GPU_QUAD_STRIDE * 256;
    while (next_cap < needed) next_cap *= 2;
    kgy_mtl_release(&m->quad_buf);
    m->quad_buf = ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, uintptr_t, uintptr_t))g_objc.msgSend)(
      m->device, kgy_sel("newBufferWithLength:options:"), (uintptr_t)next_cap, (uintptr_t)0
    );
    if (!m->quad_buf) {
      m->quad_buf_cap = 0;
      return 0;
    }
    m->quad_buf_cap = next_cap;
  }

  uint8_t *dst_ptr = (uint8_t *)kgy_msg_id0(m->quad_buf, kgy_sel("contents"));
  if (!dst_ptr) return 0;
  if (use_partial) {
    float bg_quad[24];
    memset(bg_quad, 0, sizeof(bg_quad));
    bg_quad[2] = (float)target_w; bg_quad[3] = (float)target_h;
    bg_quad[6] = (float)target_w; bg_quad[7] = (float)target_h;
    bg_quad[8] = bg_r; bg_quad[9] = bg_g; bg_quad[10] = bg_b; bg_quad[11] = 1.0f;
    memcpy(dst_ptr, bg_quad, KGY_GPU_QUAD_STRIDE);
    if (quad_count > 0 && quad_bytes) {
      memcpy(dst_ptr + KGY_GPU_QUAD_STRIDE, quad_bytes, (size_t)quad_count * KGY_GPU_QUAD_STRIDE);
    }
  } else if (quad_count > 0 && quad_bytes) {
    memcpy(dst_ptr, quad_bytes, (size_t)quad_count * KGY_GPU_QUAD_STRIDE);
  }

  KgyObjcId cmd_buf = kgy_msg_id0(m->queue, kgy_sel("commandBuffer"));
  if (!cmd_buf) return 0;
  KgyObjcId rpd_cls = (KgyObjcId)kgy_cls("MTLRenderPassDescriptor");
  KgyObjcId rpd = kgy_msg_id0(rpd_cls, kgy_sel("renderPassDescriptor"));
  if (!rpd) return 0;
  KgyObjcId ca_arr = kgy_msg_id0(rpd, kgy_sel("colorAttachments"));
  KgyObjcId ca0 = kgy_msg_id1_u64(ca_arr, kgy_sel("objectAtIndexedSubscript:"), 0);
  kgy_msg_void1_id(ca0, kgy_sel("setTexture:"), target_tex);
  kgy_msg_void1_u64(ca0, kgy_sel("setLoadAction:"), use_partial ? 1 /* Load */ : 2 /* Clear */);
  kgy_msg_void1_u64(ca0, kgy_sel("setStoreAction:"), 1 /* Store */);
  KgyMTLClearColor cc = { (double)bg_r, (double)bg_g, (double)bg_b, (double)bg_a };
  ((void (*)(KgyObjcId, KgyObjcSel, KgyMTLClearColor))g_objc.msgSend)(ca0, kgy_sel("setClearColor:"), cc);

  KgyObjcId enc = kgy_msg_id1_id(cmd_buf, kgy_sel("renderCommandEncoderWithDescriptor:"), rpd);
  if (!enc) return 0;
  kgy_msg_void1_id(enc, kgy_sel("setRenderPipelineState:"), m->pso);
  KgyMTLViewport vp = { 0.0, 0.0, (double)target_w, (double)target_h, 0.0, 1.0 };
  ((void (*)(KgyObjcId, KgyObjcSel, KgyMTLViewport))g_objc.msgSend)(enc, kgy_sel("setViewport:"), vp);
  float vp_f4[4] = { (float)target_w, (float)target_h, 0.0f, 0.0f };
  ((void (*)(KgyObjcId, KgyObjcSel, KgyObjcId, uintptr_t, uintptr_t))g_objc.msgSend)(
    enc, kgy_sel("setVertexBuffer:offset:atIndex:"), m->quad_buf, 0, 0
  );
  ((void (*)(KgyObjcId, KgyObjcSel, const void *, uintptr_t, uintptr_t))g_objc.msgSend)(
    enc, kgy_sel("setVertexBytes:length:atIndex:"), vp_f4, sizeof(vp_f4), 1
  );
  ((void (*)(KgyObjcId, KgyObjcSel, KgyObjcId, uintptr_t))g_objc.msgSend)(
    enc, kgy_sel("setFragmentTexture:atIndex:"), m->r8_tex, 0
  );
  ((void (*)(KgyObjcId, KgyObjcSel, KgyObjcId, uintptr_t))g_objc.msgSend)(
    enc, kgy_sel("setFragmentTexture:atIndex:"), m->rgba_tex, 1
  );
  ((void (*)(KgyObjcId, KgyObjcSel, KgyObjcId, uintptr_t))g_objc.msgSend)(
    enc, kgy_sel("setFragmentSamplerState:atIndex:"), m->sampler, 0
  );
  ((void (*)(KgyObjcId, KgyObjcSel, KgyObjcId, uintptr_t))g_objc.msgSend)(
    enc, kgy_sel("setFragmentSamplerState:atIndex:"), m->sampler, 1
  );

  if (draw_count > 0) {
    if (use_partial) {
      int32_t max_r = damage_count > 8 ? 8 : damage_count;
      for (int32_t i = 0; i < max_r; i++) {
        int32_t rx = damage_rects[i][0];
        int32_t ry = damage_rects[i][1];
        int32_t rw = damage_rects[i][2];
        int32_t rh = damage_rects[i][3];
        if (rx < 0) { rw += rx; rx = 0; }
        if (ry < 0) { rh += ry; ry = 0; }
        if (rx + rw > target_w) rw = target_w - rx;
        if (ry + rh > target_h) rh = target_h - ry;
        if (rw <= 0 || rh <= 0) continue;
        KgyMTLScissorRect sr = { (uintptr_t)rx, (uintptr_t)ry, (uintptr_t)rw, (uintptr_t)rh };
        ((void (*)(KgyObjcId, KgyObjcSel, KgyMTLScissorRect))g_objc.msgSend)(enc, kgy_sel("setScissorRect:"), sr);
        ((void (*)(KgyObjcId, KgyObjcSel, uintptr_t, uintptr_t, uintptr_t, uintptr_t))g_objc.msgSend)(
          enc, kgy_sel("drawPrimitives:vertexStart:vertexCount:instanceCount:"),
          3 /* Triangle */, 0, 6, (uintptr_t)draw_count
        );
      }
    } else {
      KgyMTLScissorRect sr = { 0, 0, (uintptr_t)target_w, (uintptr_t)target_h };
      ((void (*)(KgyObjcId, KgyObjcSel, KgyMTLScissorRect))g_objc.msgSend)(enc, kgy_sel("setScissorRect:"), sr);
      ((void (*)(KgyObjcId, KgyObjcSel, uintptr_t, uintptr_t, uintptr_t, uintptr_t))g_objc.msgSend)(
        enc, kgy_sel("drawPrimitives:vertexStart:vertexCount:instanceCount:"),
        3 /* Triangle */, 0, 6, (uintptr_t)draw_count
      );
    }
  }

  kgy_msg_void0(enc, kgy_sel("endEncoding"));
  if (present_drawable) {
    kgy_msg_void1_id(cmd_buf, kgy_sel("presentDrawable:"), present_drawable);
  }
  kgy_msg_void0(cmd_buf, kgy_sel("commit"));
  if (wait_completed) {
    kgy_msg_void0(cmd_buf, kgy_sel("waitUntilCompleted"));
  }
  return 1;
}

int kgy_macos_metal_try_init(KgyNativeWindow *win, char *err_out, size_t err_cap) {
  if (!win || !win->ns_view) {
    kgy_mac_copy_str(err_out, err_cap, "no Cocoa NSView");
    return 0;
  }
  KgyMetalBackend *m = kgy_mtl_backend_create(err_out, err_cap);
  if (!m) return 0;

  void *pool = kgy_mac_pool_push();
  KgyObjcClass layer_cls = kgy_cls("CAMetalLayer");
  if (!layer_cls) {
    kgy_mac_pool_pop(pool);
    kgy_mtl_backend_free(m);
    kgy_mac_copy_str(err_out, err_cap, "CAMetalLayer class unavailable");
    return 0;
  }
  KgyObjcId layer = kgy_msg_id0((KgyObjcId)layer_cls, kgy_sel("layer"));
  if (!layer) {
    kgy_mac_pool_pop(pool);
    kgy_mtl_backend_free(m);
    kgy_mac_copy_str(err_out, err_cap, "CAMetalLayer creation failed");
    return 0;
  }
  kgy_msg_void1_id(layer, kgy_sel("setDevice:"), m->device);
  kgy_msg_void1_u64(layer, kgy_sel("setPixelFormat:"), 80 /* BGRA8Unorm */);
  kgy_msg_void1_bool(layer, kgy_sel("setFramebufferOnly:"), 0);
  kgy_msg_void1_f64(layer, kgy_sel("setContentsScale:"), (double)(win->scale_factor > 0.0f ? win->scale_factor : 1.0f));
  KgyMacSize dsz = { (double)(win->width > 0 ? win->width : 1), (double)(win->height > 0 ? win->height : 1) };
  kgy_msg_void1_size(layer, kgy_sel("setDrawableSize:"), dsz);
  kgy_msg_void1_id(win->ns_view, kgy_sel("setLayer:"), layer);
  kgy_msg_void1_bool(win->ns_view, kgy_sel("setWantsLayer:"), 1);
  win->ca_metal_layer = kgy_msg_id0(layer, kgy_sel("retain"));
  m->metal_layer = win->ca_metal_layer;
  kgy_mac_pool_pop(pool);

  win->gpu.impl = m;
  win->gpu.backend = KGY_RENDER_BACKEND_MACOS_METAL;
  win->gpu.swap_w = win->width;
  win->gpu.swap_h = win->height;
  win->gpu.atlas_w = 1;
  win->gpu.atlas_h = 1;
  win->gpu.rgba_atlas_w = 1;
  win->gpu.rgba_atlas_h = 1;
  kgy_mac_copy_str(win->gpu.adapter_name, sizeof(win->gpu.adapter_name), m->adapter_name);
  win->gpu.fallback_reason[0] = '\0';
  return 1;
}

void kgy_macos_metal_destroy(KgyNativeWindow *win) {
  if (!win) return;
  if (win->gpu.impl) {
    kgy_mtl_backend_free((KgyMetalBackend *)win->gpu.impl);
    win->gpu.impl = NULL;
  }
  if (win->ca_metal_layer) {
    void *pool = kgy_mac_pool_push();
    kgy_mtl_release(&win->ca_metal_layer);
    kgy_mac_pool_pop(pool);
  }
}

void kgy_macos_metal_resize(KgyNativeWindow *win, int32_t phys_w, int32_t phys_h) {
  if (!win || !win->ca_metal_layer || phys_w <= 0 || phys_h <= 0) return;
  void *pool = kgy_mac_pool_push();
  KgyMacSize dsz = { (double)phys_w, (double)phys_h };
  kgy_msg_void1_size(win->ca_metal_layer, kgy_sel("setDrawableSize:"), dsz);
  if (win->scale_factor > 0.0f) {
    kgy_msg_void1_f64(win->ca_metal_layer, kgy_sel("setContentsScale:"), (double)win->scale_factor);
  }
  kgy_mac_pool_pop(pool);
}

int32_t kgy_macos_metal_atlas_reset(KgyNativeWindow *win, int32_t w, int32_t h) {
  if (!win || !win->gpu.impl) return 0;
  return kgy_mtl_backend_atlas_reset((KgyMetalBackend *)win->gpu.impl, w, h);
}

int32_t kgy_macos_metal_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *alpha
) {
  if (!win || !win->gpu.impl || !alpha) return 0;
  KgyMetalBackend *m = (KgyMetalBackend *)win->gpu.impl;
  if (!m->r8_tex || x < 0 || y < 0 || x + w > m->r8_w || y + h > m->r8_h) return 0;
  void *pool = kgy_mac_pool_push();
  kgy_mtl_replace_region(m->r8_tex, x, y, w, h, alpha, (uintptr_t)w);
  kgy_mac_pool_pop(pool);
  return 1;
}

int32_t kgy_macos_metal_rgba_atlas_reset(KgyNativeWindow *win, int32_t w, int32_t h) {
  if (!win || !win->gpu.impl) return 0;
  return kgy_mtl_backend_rgba_atlas_reset((KgyMetalBackend *)win->gpu.impl, w, h);
}

int32_t kgy_macos_metal_rgba_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  const uint8_t *rgba
) {
  if (!win || !win->gpu.impl || !rgba) return 0;
  KgyMetalBackend *m = (KgyMetalBackend *)win->gpu.impl;
  if (!m->rgba_tex || x < 0 || y < 0 || x + w > m->rgba_w || y + h > m->rgba_h) return 0;
  void *pool = kgy_mac_pool_push();
  kgy_mtl_replace_region(m->rgba_tex, x, y, w, h, rgba, (uintptr_t)(w * 4));
  kgy_mac_pool_pop(pool);
  return 1;
}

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
) {
  if (!win || !win->gpu.impl || !win->ca_metal_layer) return 0;
  KgyMetalBackend *m = (KgyMetalBackend *)win->gpu.impl;
  void *pool = kgy_mac_pool_push();
  KgyMacSize dsz = { (double)target_w, (double)target_h };
  kgy_msg_void1_size(win->ca_metal_layer, kgy_sel("setDrawableSize:"), dsz);
  KgyObjcId drawable = kgy_msg_id0(win->ca_metal_layer, kgy_sel("nextDrawable"));
  if (!drawable) {
    kgy_mac_pool_pop(pool);
    return 1; /* Window occluded/minimized: skip frame without CPU fallback */
  }
  KgyObjcId tex = kgy_msg_id0(drawable, kgy_sel("texture"));
  int32_t ok = kgy_mtl_encode_and_draw(
    m, tex, target_w, target_h, bg_r, bg_g, bg_b, bg_a,
    quad_bytes, quad_count, damage_rects, damage_count, full_damage, drawable, 0
  );
  kgy_mac_pool_pop(pool);
  return ok;
}

static int32_t kgy_mtl_readback_into_rgba(
  KgyMetalBackend *m,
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
  if (!m || !out_rgba || w <= 0 || h <= 0) return 0;
  *out_rgba = NULL;
  void *pool = kgy_mac_pool_push();
  if (!m->offscreen_tex || m->off_w != w || m->off_h != h) {
    kgy_mtl_release(&m->offscreen_tex);
    m->offscreen_tex = kgy_mtl_create_tex(
      m->device, 80 /* BGRA8Unorm */, w, h, 5 /* ShaderRead | RenderTarget */
    );
    m->off_w = m->offscreen_tex ? w : 0;
    m->off_h = m->offscreen_tex ? h : 0;
  }
  if (!m->offscreen_tex) {
    kgy_mac_pool_pop(pool);
    return 0;
  }
  int32_t ok = kgy_mtl_encode_and_draw(
    m, m->offscreen_tex, w, h, bg_r, bg_g, bg_b, bg_a,
    quad_bytes, quad_count, NULL, 0, 1, NULL, 1
  );
  if (!ok) {
    kgy_mac_pool_pop(pool);
    return 0;
  }
  size_t byte_len = (size_t)w * (size_t)h * 4;
  uint8_t *buf = (uint8_t *)malloc(byte_len);
  if (!buf) {
    kgy_mac_pool_pop(pool);
    return 0;
  }
  kgy_mtl_get_bytes(m->offscreen_tex, buf, (uintptr_t)(w * 4), w, h);
  /* Convert BGRA8Unorm -> RGBA8 (matching raster.mbt and D3D11/OpenGL readback). */
  int32_t px_count = w * h;
  for (int32_t i = 0; i < px_count; i++) {
    uint8_t b = buf[i * 4 + 0];
    uint8_t r = buf[i * 4 + 2];
    buf[i * 4 + 0] = r;
    buf[i * 4 + 2] = b;
  }
  *out_rgba = buf;
  kgy_mac_pool_pop(pool);
  return 1;
}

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
) {
  if (!win || !win->gpu.impl) return 0;
  return kgy_mtl_readback_into_rgba(
    (KgyMetalBackend *)win->gpu.impl, w, h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, out_rgba
  );
}

/* Singleton headless offscreen Metal device for CI GPU-vs-CPU parity & 600-frame RSS tests. */
static KgyMetalBackend *g_kgy_offscreen_metal = NULL;
static int g_kgy_offscreen_metal_probed = 0;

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
) {
  if (!out_rgba || w <= 0 || h <= 0) return 0;
  *out_rgba = NULL;
  if (!g_kgy_offscreen_metal_probed) {
    g_kgy_offscreen_metal_probed = 1;
    char err[128] = "";
    g_kgy_offscreen_metal = kgy_mtl_backend_create(err, sizeof(err));
  }
  KgyMetalBackend *m = g_kgy_offscreen_metal;
  if (!m) return 0;

  void *pool = kgy_mac_pool_push();
  if (r8_w > 0 && r8_h > 0 && r8_pixels) {
    if (m->r8_w != r8_w || m->r8_h != r8_h) {
      (void)kgy_mtl_backend_atlas_reset(m, r8_w, r8_h);
    }
    if (m->r8_tex) {
      kgy_mtl_replace_region(m->r8_tex, 0, 0, r8_w, r8_h, r8_pixels, (uintptr_t)r8_w);
    }
  }
  if (rgba_w > 0 && rgba_h > 0 && rgba_pixels) {
    if (m->rgba_w != rgba_w || m->rgba_h != rgba_h) {
      (void)kgy_mtl_backend_rgba_atlas_reset(m, rgba_w, rgba_h);
    }
    if (m->rgba_tex) {
      kgy_mtl_replace_region(m->rgba_tex, 0, 0, rgba_w, rgba_h, rgba_pixels, (uintptr_t)(rgba_w * 4));
    }
  }
  int32_t ok = kgy_mtl_readback_into_rgba(
    m, w, h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count, out_rgba
  );
  kgy_mac_pool_pop(pool);
  return ok;
}

/* ========================================================================= */
/* Cocoa NSWindow + NSApplication + NSTextInputClient + NSPasteboard + Theme */
/* ========================================================================= */

typedef struct {
  int loaded;
  int ok;
  void *appkit_lib;
  void *foundation_lib;
  int classes_registered;
  KgyObjcClass view_cls;
  KgyObjcClass delegate_cls;
  KgyObjcClass a11y_elem_cls;
  void (*a11y_post_notification)(KgyObjcId element, KgyObjcId notification);
  void (*a11y_post_notification_user_info)(KgyObjcId element, KgyObjcId notification, KgyObjcId user_info);
} KgyCocoaApi;

static KgyCocoaApi g_cocoa;

static KgyNativeWindow *kgy_mac_get_win_ivar(KgyObjcId self) {
  if (!self || !g_objc.objectGetClass || !g_objc.classGetInstanceVariable || !g_objc.ivarGetOffset) {
    return NULL;
  }
  KgyObjcClass cls = g_objc.objectGetClass(self);
  KgyObjcIvar ivar = g_objc.classGetInstanceVariable(cls, "_kgyWin");
  if (!ivar) return NULL;
  ptrdiff_t off = g_objc.ivarGetOffset(ivar);
  KgyNativeWindow *win = NULL;
  memcpy(&win, (const uint8_t *)self + off, sizeof(win));
  return win;
}

static void kgy_mac_set_win_ivar(KgyObjcId self, KgyNativeWindow *win) {
  if (!self || !g_objc.objectGetClass || !g_objc.classGetInstanceVariable || !g_objc.ivarGetOffset) {
    return;
  }
  KgyObjcClass cls = g_objc.objectGetClass(self);
  KgyObjcIvar ivar = g_objc.classGetInstanceVariable(cls, "_kgyWin");
  if (!ivar) return;
  ptrdiff_t off = g_objc.ivarGetOffset(ivar);
  memcpy((uint8_t *)self + off, &win, sizeof(win));
}

static int32_t kgy_mac_mods_from_event(KgyObjcId ev) {
  uintptr_t flags = ev ? kgy_msg_u64_0(ev, kgy_sel("modifierFlags")) : 0;
  int32_t mods = 0;
  if (flags & (1ULL << 17)) mods |= 1; /* Shift */
  if (flags & (1ULL << 18)) mods |= 2; /* Control */
  if (flags & (1ULL << 19)) mods |= 4; /* Option/Alt */
  if (flags & (1ULL << 20)) mods |= 8; /* Command/Meta */
  return mods;
}

static uint32_t kgy_mac_map_keycode(uint16_t kc) {
  switch (kc) {
    case 51: return 8U;   /* Backspace */
    case 48: return 9U;   /* Tab */
    case 36: return 13U;  /* Return */
    case 76: return 13U;  /* Numpad Enter */
    case 53: return 27U;  /* Escape */
    case 49: return 32U;  /* Space */
    case 119: return 35U; /* End */
    case 115: return 36U; /* Home */
    case 123: return 37U; /* Left */
    case 126: return 38U; /* Up */
    case 124: return 39U; /* Right */
    case 125: return 40U; /* Down */
    case 117: return 46U; /* Forward Delete */
    case 0: return 65U;   /* A */
    case 8: return 67U;   /* C */
    case 9: return 86U;   /* V */
    case 7: return 88U;   /* X */
    case 16: return 89U;  /* Y */
    case 6: return 90U;   /* Z */
    case 111: return 123U;/* F12 */
    default: return (uint32_t)kc;
  }
}

static KgyObjcBool kgy_mac_yes(KgyObjcId self, KgyObjcSel cmd) {
  (void)self; (void)cmd;
  return 1;
}

static KgyObjcBool kgy_mac_win_should_close(KgyObjcId self, KgyObjcSel cmd, KgyObjcId sender) {
  (void)cmd; (void)sender;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (win) {
    win->open = 0;
    kgy_queue_push(win, KGY_EVT_CLOSE, 0.0f, 0.0f, 0U, 0, NULL, 0);
  }
  return 1;
}

static void kgy_mac_win_did_resize(KgyObjcId self, KgyObjcSel cmd, KgyObjcId notif) {
  (void)cmd; (void)notif;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (!win || !win->ns_window || !win->ns_view) return;
  double scale = kgy_msg_f64_0(win->ns_window, kgy_sel("backingScaleFactor"));
  if (scale <= 0.0) scale = 1.0;
  win->scale_factor = (float)scale;
  KgyMacRect bounds = kgy_msg_rect0(win->ns_view, kgy_sel("bounds"));
  int32_t logical_w = (int32_t)(bounds.size.width + 0.5);
  int32_t logical_h = (int32_t)(bounds.size.height + 0.5);
  int32_t phys_w = (int32_t)(bounds.size.width * scale + 0.5);
  int32_t phys_h = (int32_t)(bounds.size.height * scale + 0.5);
  if (phys_w < 0) phys_w = 0;
  if (phys_h < 0) phys_h = 0;
  win->width = phys_w;
  win->height = phys_h;
  if (phys_w > 0 && phys_h > 0) {
    kgy_gpu_resize(win, phys_w, phys_h);
  }
  kgy_queue_push(win, KGY_EVT_RESIZE, (float)logical_w, (float)logical_h, 0U, 0, NULL, 0);
}

static void kgy_mac_push_mouse_btn(KgyObjcId self, KgyObjcId ev, int32_t kind, uint32_t btn) {
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (!win || !ev) return;
  KgyMacPoint loc_win = kgy_msg_point0(ev, kgy_sel("locationInWindow"));
  KgyMacPoint pt = kgy_msg_point_pt_id(self, kgy_sel("convertPoint:fromView:"), loc_win, NULL);
  int32_t mods = kgy_mac_mods_from_event(ev);
  kgy_queue_push(win, kind, (float)pt.x, (float)pt.y, btn, mods, NULL, 0);
}

static void kgy_mac_mouse_down(KgyObjcId self, KgyObjcSel cmd, KgyObjcId ev) {
  (void)cmd;
  kgy_mac_push_mouse_btn(self, ev, KGY_EVT_PTR_DOWN, 0U);
}

static void kgy_mac_mouse_up(KgyObjcId self, KgyObjcSel cmd, KgyObjcId ev) {
  (void)cmd;
  kgy_mac_push_mouse_btn(self, ev, KGY_EVT_PTR_UP, 0U);
}

static void kgy_mac_right_mouse_down(KgyObjcId self, KgyObjcSel cmd, KgyObjcId ev) {
  (void)cmd;
  kgy_mac_push_mouse_btn(self, ev, KGY_EVT_PTR_DOWN, 2U);
}

static void kgy_mac_right_mouse_up(KgyObjcId self, KgyObjcSel cmd, KgyObjcId ev) {
  (void)cmd;
  kgy_mac_push_mouse_btn(self, ev, KGY_EVT_PTR_UP, 2U);
}

static void kgy_mac_mouse_moved(KgyObjcId self, KgyObjcSel cmd, KgyObjcId ev) {
  (void)cmd;
  kgy_mac_push_mouse_btn(self, ev, KGY_EVT_PTR_MOVE, 0U);
}

static void kgy_mac_scroll_wheel(KgyObjcId self, KgyObjcSel cmd, KgyObjcId ev) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (!win || !ev) return;
  double dx = kgy_msg_f64_0(ev, kgy_sel("scrollingDeltaX"));
  double dy = kgy_msg_f64_0(ev, kgy_sel("scrollingDeltaY"));
  KgyObjcBool precise = kgy_msg_bool0(ev, kgy_sel("hasPreciseScrollingDeltas"));
  if (!precise) {
    dx *= 24.0;
    dy *= 24.0;
  }
  int32_t mods = kgy_mac_mods_from_event(ev);
  kgy_queue_push(win, KGY_EVT_SCROLL, (float)(-dx), (float)(-dy), 0U, mods, NULL, 0);
}

static void kgy_mac_key_down(KgyObjcId self, KgyObjcSel cmd, KgyObjcId ev) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (!win || !ev) return;
  uint16_t raw_kc = kgy_msg_u16_0(ev, kgy_sel("keyCode"));
  uint32_t code = kgy_mac_map_keycode(raw_kc);
  int32_t mods = kgy_mac_mods_from_event(ev);
  kgy_queue_push(win, KGY_EVT_KEY_DOWN, 0.0f, 0.0f, code, mods, NULL, 0);
  /* Route through Cocoa NSTextInputClient for IME & dead-key text composition. */
  if (!(mods & (2 | 8))) {
    KgyObjcClass arr_cls = kgy_cls("NSArray");
    if (arr_cls) {
      KgyObjcId arr = kgy_msg_id1_id((KgyObjcId)arr_cls, kgy_sel("arrayWithObject:"), ev);
      if (arr) {
        kgy_msg_void1_id(self, kgy_sel("interpretKeyEvents:"), arr);
      }
    }
  }
}

static void kgy_mac_key_up(KgyObjcId self, KgyObjcSel cmd, KgyObjcId ev) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (!win || !ev) return;
  uint16_t raw_kc = kgy_msg_u16_0(ev, kgy_sel("keyCode"));
  uint32_t code = kgy_mac_map_keycode(raw_kc);
  int32_t mods = kgy_mac_mods_from_event(ev);
  kgy_queue_push(win, KGY_EVT_KEY_UP, 0.0f, 0.0f, code, mods, NULL, 0);
}

static const char *kgy_mac_extract_nsstring_utf8(KgyObjcId obj) {
  if (!obj) return NULL;
  KgyObjcClass attr_cls = kgy_cls("NSAttributedString");
  if (attr_cls && kgy_msg_bool1_id(obj, kgy_sel("isKindOfClass:"), (KgyObjcId)attr_cls)) {
    obj = kgy_msg_id0(obj, kgy_sel("string"));
  }
  if (!obj) return NULL;
  return kgy_msg_cstr0(obj, kgy_sel("UTF8String"));
}

static void kgy_mac_insert_text(KgyObjcId self, KgyObjcSel cmd, KgyObjcId str, KgyNSRange repl) {
  (void)cmd; (void)repl;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (!win) return;
  const char *utf8 = kgy_mac_extract_nsstring_utf8(str);
  int was_marked = win->has_marked_text;
  win->has_marked_text = 0;
  if (utf8 && utf8[0] != '\0') {
    int32_t len = (int32_t)strlen(utf8);
    /* Ignore single ASCII control characters (Enter/Tab/Esc handled by KeyDown). */
    if (len == 1 && (uint8_t)utf8[0] < 0x20U) return;
    kgy_queue_push(win, was_marked ? KGY_EVT_IME_COMMIT : KGY_EVT_TEXT_INPUT, 0.0f, 0.0f, 0U, 0, utf8, len);
  } else if (was_marked) {
    kgy_queue_push(win, KGY_EVT_IME_END, 0.0f, 0.0f, 0U, 0, NULL, 0);
  }
}

static void kgy_mac_set_marked_text(
  KgyObjcId self, KgyObjcSel cmd, KgyObjcId str, KgyNSRange sel_range, KgyNSRange repl_range
) {
  (void)cmd; (void)sel_range; (void)repl_range;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (!win) return;
  const char *utf8 = kgy_mac_extract_nsstring_utf8(str);
  if (utf8 && utf8[0] != '\0') {
    win->has_marked_text = 1;
    kgy_queue_push(win, KGY_EVT_IME_PREEDIT, 0.0f, 0.0f, 0U, 0, utf8, (int32_t)strlen(utf8));
  } else {
    win->has_marked_text = 0;
    kgy_queue_push(win, KGY_EVT_IME_END, 0.0f, 0.0f, 0U, 0, NULL, 0);
  }
}

static void kgy_mac_unmark_text(KgyObjcId self, KgyObjcSel cmd) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (win && win->has_marked_text) {
    win->has_marked_text = 0;
    kgy_queue_push(win, KGY_EVT_IME_END, 0.0f, 0.0f, 0U, 0, NULL, 0);
  }
}

static KgyObjcBool kgy_mac_has_marked_text(KgyObjcId self, KgyObjcSel cmd) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  return (win && win->has_marked_text) ? 1 : 0;
}

static KgyNSRange kgy_mac_empty_range(KgyObjcId self, KgyObjcSel cmd) {
  (void)self; (void)cmd;
  KgyNSRange r = { KGY_NS_NOT_FOUND, 0 };
  return r;
}

static KgyObjcId kgy_mac_valid_attrs(KgyObjcId self, KgyObjcSel cmd) {
  (void)self; (void)cmd;
  KgyObjcClass cls = kgy_cls("NSArray");
  return cls ? kgy_msg_id0((KgyObjcId)cls, kgy_sel("array")) : NULL;
}

static KgyObjcId kgy_mac_attr_substr(KgyObjcId self, KgyObjcSel cmd, KgyNSRange r, KgyNSRange *actual) {
  (void)self; (void)cmd; (void)r;
  if (actual) { actual->location = KGY_NS_NOT_FOUND; actual->length = 0; }
  return NULL;
}

static uintptr_t kgy_mac_char_index_for_point(KgyObjcId self, KgyObjcSel cmd, KgyMacPoint pt) {
  (void)self; (void)cmd; (void)pt;
  return KGY_NS_NOT_FOUND;
}

static KgyMacRect kgy_mac_first_rect_for_range(KgyObjcId self, KgyObjcSel cmd, KgyNSRange r, KgyNSRange *actual) {
  (void)cmd; (void)r;
  if (actual) { actual->location = KGY_NS_NOT_FOUND; actual->length = 0; }
  KgyMacRect out = { { 0.0, 0.0 }, { 1.0, 20.0 } };
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (!win || !win->ns_window) return out;
  KgyMacRect vr = {
    { (double)win->ime_x, (double)win->ime_y },
    { (double)(win->ime_w > 1.0f ? win->ime_w : 1.0f), (double)(win->ime_h > 1.0f ? win->ime_h : 20.0f) }
  };
  KgyMacRect wr = kgy_msg_rect1_rect_id(self, kgy_sel("convertRect:toView:"), vr, NULL);
  return kgy_msg_rect1_rect(win->ns_window, kgy_sel("convertRectToScreen:"), wr);
}

static void kgy_mac_do_cmd_by_sel(KgyObjcId self, KgyObjcSel cmd, KgyObjcSel selector) {
  (void)self; (void)cmd; (void)selector;
}

static void kgy_mac_view_appearance_changed(KgyObjcId self, KgyObjcSel cmd) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (!win) return;
  int32_t dark = kgy_macos_system_prefers_dark_theme();
  kgy_queue_push(win, KGY_EVT_THEME_CHANGED, 0.0f, 0.0f, dark ? 1U : 0U, 0, NULL, 0);
}

/* ========================================================================= */
/* macOS Cocoa NSDraggingDestination File Drag-and-Drop                      */
/* ========================================================================= */

static int kgy_mac_drag_has_file_urls(KgyObjcId sender) {
  if (!sender) return 0;
  KgyObjcId pb = kgy_msg_id0(sender, kgy_sel("draggingPasteboard"));
  if (!pb) return 0;
  KgyObjcId items = kgy_msg_id0(pb, kgy_sel("pasteboardItems"));
  if (!items) return 0;
  uintptr_t count = kgy_msg_u64_0(items, kgy_sel("count"));
  KgyObjcId file_type = kgy_nsstring_from_utf8("public.file-url", 15);
  if (!file_type) return 0;
  for (uintptr_t i = 0; i < count; i++) {
    KgyObjcId item = kgy_msg_id1_u64(items, kgy_sel("objectAtIndex:"), i);
    if (item && kgy_msg_id1_id(item, kgy_sel("stringForType:"), file_type)) {
      return 1;
    }
  }
  return 0;
}

static KgyMacPoint kgy_mac_drag_location_in_view(KgyObjcId view, KgyObjcId sender) {
  KgyMacPoint pt = { 0.0, 0.0 };
  if (!view || !sender) return pt;
  KgyMacPoint loc_win = kgy_msg_point0(sender, kgy_sel("draggingLocation"));
  return kgy_msg_point_pt_id(view, kgy_sel("convertPoint:fromView:"), loc_win, NULL);
}

static uintptr_t kgy_mac_dragging_entered(KgyObjcId self, KgyObjcSel cmd, KgyObjcId sender) {
  (void)cmd;
  if (!kgy_mac_drag_has_file_urls(sender)) return 0; /* NSDragOperationNone */
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (win) {
    KgyMacPoint pt = kgy_mac_drag_location_in_view(self, sender);
    kgy_queue_push(win, KGY_EVT_FILE_DRAG_OVER, (float)pt.x, (float)pt.y, 0U, 0, NULL, 0);
  }
  return 1; /* NSDragOperationCopy */
}

static uintptr_t kgy_mac_dragging_updated(KgyObjcId self, KgyObjcSel cmd, KgyObjcId sender) {
  (void)cmd;
  if (!kgy_mac_drag_has_file_urls(sender)) return 0;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (win) {
    KgyMacPoint pt = kgy_mac_drag_location_in_view(self, sender);
    kgy_queue_push(win, KGY_EVT_FILE_DRAG_OVER, (float)pt.x, (float)pt.y, 0U, 0, NULL, 0);
  }
  return 1; /* NSDragOperationCopy */
}

static void kgy_mac_dragging_exited(KgyObjcId self, KgyObjcSel cmd, KgyObjcId sender) {
  (void)cmd; (void)sender;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (win) {
    kgy_queue_push(win, KGY_EVT_FILE_DRAG_LEAVE, 0.0f, 0.0f, 0U, 0, NULL, 0);
  }
}

static KgyObjcBool kgy_mac_perform_drag_operation(KgyObjcId self, KgyObjcSel cmd, KgyObjcId sender) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (!win || !sender) return 0;
  KgyObjcId pb = kgy_msg_id0(sender, kgy_sel("draggingPasteboard"));
  KgyObjcId items = pb ? kgy_msg_id0(pb, kgy_sel("pasteboardItems")) : NULL;
  KgyObjcClass url_cls = kgy_cls("NSURL");
  KgyObjcId file_type = kgy_nsstring_from_utf8("public.file-url", 15);
  if (!items || !url_cls || !file_type) return 0;

  uintptr_t count = kgy_msg_u64_0(items, kgy_sel("count"));
  size_t cap = 256;
  size_t len = 0;
  char *joined = (char *)malloc(cap);
  if (!joined) return 0;
  uint32_t added = 0;

  for (uintptr_t i = 0; i < count; i++) {
    KgyObjcId item = kgy_msg_id1_u64(items, kgy_sel("objectAtIndex:"), i);
    KgyObjcId url_str = item ? kgy_msg_id1_id(item, kgy_sel("stringForType:"), file_type) : NULL;
    KgyObjcId url = url_str ? kgy_msg_id1_id((KgyObjcId)url_cls, kgy_sel("URLWithString:"), url_str) : NULL;
    KgyObjcId path_ns = url ? kgy_msg_id0(url, kgy_sel("path")) : NULL;
    const char *path_c = path_ns ? kgy_msg_cstr0(path_ns, kgy_sel("UTF8String")) : NULL;
    if (path_c && path_c[0] != '\0') {
      size_t plen = strlen(path_c);
      size_t need = len + (added > 0 ? 1 : 0) + plen + 1;
      if (need > cap) {
        size_t next_cap = cap * 2;
        while (next_cap < need) next_cap *= 2;
        char *grown = (char *)realloc(joined, next_cap);
        if (!grown) {
          free(joined);
          return 0;
        }
        joined = grown;
        cap = next_cap;
      }
      if (added > 0) joined[len++] = '\n';
      memcpy(joined + len, path_c, plen);
      len += plen;
      joined[len] = '\0';
      added++;
    }
  }
  if (added > 0 && len > 0) {
    KgyMacPoint pt = kgy_mac_drag_location_in_view(self, sender);
    kgy_queue_push(win, KGY_EVT_FILE_DROP, (float)pt.x, (float)pt.y, added, 0, joined, (int32_t)len);
    free(joined);
    return 1;
  }
  free(joined);
  return 0;
}

/* ========================================================================= */
/* macOS Native NSAccessibilityElement Bridge (pure C objc_msgSend)          */
/* ========================================================================= */

static uint32_t kgy_mac_get_node_id_ivar(KgyObjcId self) {
  if (!self || !g_objc.objectGetClass || !g_objc.classGetInstanceVariable || !g_objc.ivarGetOffset) {
    return 0U;
  }
  KgyObjcClass cls = g_objc.objectGetClass(self);
  KgyObjcIvar ivar = g_objc.classGetInstanceVariable(cls, "_kgyNodeId");
  if (!ivar) return 0U;
  ptrdiff_t off = g_objc.ivarGetOffset(ivar);
  uint32_t id = 0U;
  memcpy(&id, (const uint8_t *)self + off, sizeof(id));
  return id;
}

static void kgy_mac_set_node_id_ivar(KgyObjcId self, uint32_t node_id) {
  if (!self || !g_objc.objectGetClass || !g_objc.classGetInstanceVariable || !g_objc.ivarGetOffset) {
    return;
  }
  KgyObjcClass cls = g_objc.objectGetClass(self);
  KgyObjcIvar ivar = g_objc.classGetInstanceVariable(cls, "_kgyNodeId");
  if (!ivar) return;
  ptrdiff_t off = g_objc.ivarGetOffset(ivar);
  memcpy((uint8_t *)self + off, &node_id, sizeof(node_id));
}

static const char *kgy_role_to_ns_ax_role(const char *role) {
  if (!role) return "AXGroup";
  if (strcmp(role, "Button") == 0) return "AXButton";
  if (strcmp(role, "CheckBox") == 0 || strcmp(role, "Switch") == 0) return "AXCheckBox";
  if (strcmp(role, "RadioButton") == 0) return "AXRadioButton";
  if (strcmp(role, "RadioGroup") == 0) return "AXRadioGroup";
  if (strcmp(role, "TextInput") == 0) return "AXTextField";
  if (strcmp(role, "MultilineTextInput") == 0) return "AXTextArea";
  if (strcmp(role, "Label") == 0 || strcmp(role, "Heading") == 0) return "AXStaticText";
  if (strcmp(role, "Slider") == 0) return "AXSlider";
  if (strcmp(role, "ProgressBar") == 0) return "AXProgressIndicator";
  if (strcmp(role, "List") == 0) return "AXList";
  if (strcmp(role, "ListItem") == 0) return "AXRow";
  if (strcmp(role, "TabList") == 0) return "AXTabGroup";
  if (strcmp(role, "Tab") == 0) return "AXRadioButton";
  if (strcmp(role, "ComboBox") == 0) return "AXPopUpButton";
  if (strcmp(role, "Menu") == 0) return "AXMenu";
  if (strcmp(role, "MenuItem") == 0) return "AXMenuItem";
  if (strcmp(role, "ScrollView") == 0) return "AXScrollArea";
  if (strcmp(role, "Dialog") == 0) return "AXSheet";
  return "AXGroup";
}

static KgyObjcId kgy_mac_a11y_create_elem(KgyNativeWindow *win, uint32_t node_id) {
  if (!win || node_id == 0U || !g_cocoa.a11y_elem_cls) return NULL;
  KgyObjcId el = kgy_msg_id0(kgy_msg_id0((KgyObjcId)g_cocoa.a11y_elem_cls, kgy_sel("alloc")), kgy_sel("init"));
  if (!el) return NULL;
  kgy_mac_set_win_ivar(el, win);
  kgy_mac_set_node_id_ivar(el, node_id);
  return kgy_msg_id0(el, kgy_sel("autorelease"));
}

static KgyObjcId kgy_mac_ax_role(KgyObjcId self, KgyObjcSel cmd) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  uint32_t nid = kgy_mac_get_node_id_ivar(self);
  const KgyA11yNodeRecord *n = kgy_a11y_find_node_pub(win, nid);
  const char *r = kgy_role_to_ns_ax_role(n ? n->role : NULL);
  return kgy_nsstring_from_utf8(r, (int32_t)strlen(r));
}

static KgyObjcId kgy_mac_ax_label(KgyObjcId self, KgyObjcSel cmd) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  uint32_t nid = kgy_mac_get_node_id_ivar(self);
  if (win) win->a11y.provider_queries++;
  const KgyA11yNodeRecord *n = kgy_a11y_find_node_pub(win, nid);
  if (!n || !n->label[0]) return kgy_nsstring_from_utf8("", 0);
  return kgy_nsstring_from_utf8(n->label, (int32_t)strlen(n->label));
}

static KgyObjcId kgy_mac_ax_value(KgyObjcId self, KgyObjcSel cmd) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  uint32_t nid = kgy_mac_get_node_id_ivar(self);
  const KgyA11yNodeRecord *n = kgy_a11y_find_node_pub(win, nid);
  if (!n || !n->value[0]) return NULL;
  return kgy_nsstring_from_utf8(n->value, (int32_t)strlen(n->value));
}

static void kgy_mac_ax_set_value(KgyObjcId self, KgyObjcSel cmd, KgyObjcId val) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  uint32_t nid = kgy_mac_get_node_id_ivar(self);
  if (!win || nid == 0U) return;
  const char *utf8 = kgy_mac_extract_nsstring_utf8(val);
  if (utf8) {
    kgy_a11y_enqueue_action(win, nid, KGY_A11Y_ACT_SET_VALUE, utf8, (int32_t)strlen(utf8));
  } else {
    kgy_a11y_enqueue_action(win, nid, KGY_A11Y_ACT_SET_VALUE, "", 0);
  }
}

static KgyMacRect kgy_mac_ax_frame(KgyObjcId self, KgyObjcSel cmd) {
  (void)cmd;
  KgyMacRect out = { { 0.0, 0.0 }, { 0.0, 0.0 } };
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  uint32_t nid = kgy_mac_get_node_id_ivar(self);
  if (!win || !win->ns_view || !win->ns_window) return out;
  const KgyA11yNodeRecord *n = kgy_a11y_find_node_pub(win, nid);
  if (!n) return out;
  KgyMacRect vr = { { (double)n->x, (double)n->y }, { (double)n->width, (double)n->height } };
  KgyMacRect wr = kgy_msg_rect1_rect_id((KgyObjcId)win->ns_view, kgy_sel("convertRect:toView:"), vr, NULL);
  return kgy_msg_rect1_rect((KgyObjcId)win->ns_window, kgy_sel("convertRectToScreen:"), wr);
}

static KgyObjcId kgy_mac_ax_parent(KgyObjcId self, KgyObjcSel cmd) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  uint32_t nid = kgy_mac_get_node_id_ivar(self);
  const KgyA11yNodeRecord *n = kgy_a11y_find_node_pub(win, nid);
  if (!win || !n) return NULL;
  if (n->parent_id == 0U || n->parent_id == win->a11y.root_node_id) {
    return (KgyObjcId)win->ns_view;
  }
  return kgy_mac_a11y_create_elem(win, n->parent_id);
}

static KgyObjcId kgy_mac_ax_children(KgyObjcId self, KgyObjcSel cmd) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  uint32_t nid = kgy_mac_get_node_id_ivar(self);
  KgyObjcClass marr_cls = kgy_cls("NSMutableArray");
  if (!marr_cls) return NULL;
  KgyObjcId arr = kgy_msg_id0((KgyObjcId)marr_cls, kgy_sel("array"));
  if (!win || !arr || !win->a11y.nodes) return arr;
  for (int32_t i = 0; i < win->a11y.node_count; i++) {
    if (win->a11y.nodes[i].parent_id == nid && win->a11y.nodes[i].id != nid) {
      KgyObjcId ch = kgy_mac_a11y_create_elem(win, win->a11y.nodes[i].id);
      if (ch) kgy_msg_void1_id(arr, kgy_sel("addObject:"), ch);
    }
  }
  return arr;
}

static KgyObjcBool kgy_mac_ax_is_focused(KgyObjcId self, KgyObjcSel cmd) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  uint32_t nid = kgy_mac_get_node_id_ivar(self);
  return (win && nid != 0U && win->a11y.focus_node_id == nid) ? 1 : 0;
}

static void kgy_mac_ax_set_focused(KgyObjcId self, KgyObjcSel cmd, KgyObjcBool flag) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  uint32_t nid = kgy_mac_get_node_id_ivar(self);
  if (win && nid != 0U && flag) {
    kgy_a11y_enqueue_action(win, nid, KGY_A11Y_ACT_FOCUS, NULL, 0);
  }
}

static KgyObjcBool kgy_mac_ax_perform_press(KgyObjcId self, KgyObjcSel cmd) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  uint32_t nid = kgy_mac_get_node_id_ivar(self);
  if (!win || nid == 0U) return 0;
  kgy_a11y_enqueue_action(win, nid, KGY_A11Y_ACT_CLICK, NULL, 0);
  return 1;
}

static KgyObjcId kgy_mac_view_ax_children(KgyObjcId self, KgyObjcSel cmd) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  KgyObjcClass marr_cls = kgy_cls("NSMutableArray");
  if (!marr_cls) return NULL;
  KgyObjcId arr = kgy_msg_id0((KgyObjcId)marr_cls, kgy_sel("array"));
  if (!win || !arr || !win->a11y.nodes) return arr;
  win->a11y.provider_queries++;
  win->a11y.active_clients = 1;
  uint32_t rid = win->a11y.root_node_id;
  for (int32_t i = 0; i < win->a11y.node_count; i++) {
    if (win->a11y.nodes[i].parent_id == rid && win->a11y.nodes[i].id != rid) {
      KgyObjcId ch = kgy_mac_a11y_create_elem(win, win->a11y.nodes[i].id);
      if (ch) kgy_msg_void1_id(arr, kgy_sel("addObject:"), ch);
    }
  }
  return arr;
}

static KgyObjcId kgy_mac_view_ax_focused(KgyObjcId self, KgyObjcSel cmd) {
  (void)cmd;
  KgyNativeWindow *win = kgy_mac_get_win_ivar(self);
  if (!win || win->a11y.focus_node_id == 0U) return self;
  win->a11y.provider_queries++;
  win->a11y.active_clients = 1;
  KgyObjcId el = kgy_mac_a11y_create_elem(win, win->a11y.focus_node_id);
  return el ? el : self;
}

int32_t kgy_macos_a11y_clients_active(KgyNativeWindow *win) {
  if (win && win->a11y.provider_queries > 0) return 1;
  if (!kgy_mac_load_cocoa()) return 0;
  void *pool = kgy_mac_pool_push();
  int32_t active = 0;
  KgyObjcClass ws_cls = kgy_cls("NSWorkspace");
  if (ws_cls) {
    KgyObjcId ws = kgy_msg_id0((KgyObjcId)ws_cls, kgy_sel("sharedWorkspace"));
    if (ws && kgy_msg_bool1_id(ws, kgy_sel("respondsToSelector:"), (KgyObjcId)kgy_sel("isVoiceOverEnabled"))) {
      if (kgy_msg_bool0(ws, kgy_sel("isVoiceOverEnabled"))) active = 1;
    }
  }
  kgy_mac_pool_pop(pool);
  return active;
}

void kgy_macos_a11y_notify_update(KgyNativeWindow *win, int32_t focus_changed) {
  if (!win || win->headless || !win->ns_view || !g_cocoa.ok || !g_cocoa.a11y_post_notification) return;
  void *pool = kgy_mac_pool_push();
  if (focus_changed) {
    KgyObjcId target = win->a11y.focus_node_id != 0U
      ? kgy_mac_a11y_create_elem(win, win->a11y.focus_node_id)
      : (KgyObjcId)win->ns_view;
    KgyObjcId notif = kgy_nsstring_from_utf8("AXFocusedUIElementChanged", 25);
    if (target && notif) g_cocoa.a11y_post_notification(target, notif);
  } else {
    KgyObjcId notif = kgy_nsstring_from_utf8("AXLayoutChanged", 15);
    if (notif) g_cocoa.a11y_post_notification((KgyObjcId)win->ns_view, notif);
  }
  kgy_mac_pool_pop(pool);
}

void kgy_macos_a11y_announce(KgyNativeWindow *win, const char *msg_utf8, int32_t assertive) {
  if (!win || win->headless || !win->ns_window || !msg_utf8 || !msg_utf8[0]) return;
  if (!g_cocoa.ok || !g_cocoa.a11y_post_notification_user_info) return;
  void *pool = kgy_mac_pool_push();
  KgyObjcClass dict_cls = kgy_cls("NSMutableDictionary");
  KgyObjcClass num_cls = kgy_cls("NSNumber");
  if (dict_cls && num_cls) {
    KgyObjcId info = kgy_msg_id0((KgyObjcId)dict_cls, kgy_sel("dictionary"));
    KgyObjcId msg = kgy_nsstring_from_utf8(msg_utf8, (int32_t)strlen(msg_utf8));
    KgyObjcId k_ann = kgy_nsstring_from_utf8("AXAnnouncementKey", 17);
    KgyObjcId k_pri = kgy_nsstring_from_utf8("AXPriorityKey", 13);
    /* NSAccessibilityPriorityHigh=90, Medium=50 */
    KgyObjcId pri = ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, intptr_t))g_objc.msgSend)(
      (KgyObjcId)num_cls, kgy_sel("numberWithInteger:"), assertive ? 90 : 50
    );
    if (info && msg && k_ann) {
      ((void (*)(KgyObjcId, KgyObjcSel, KgyObjcId, KgyObjcId))g_objc.msgSend)(
        info, kgy_sel("setObject:forKey:"), msg, k_ann
      );
    }
    if (info && pri && k_pri) {
      ((void (*)(KgyObjcId, KgyObjcSel, KgyObjcId, KgyObjcId))g_objc.msgSend)(
        info, kgy_sel("setObject:forKey:"), pri, k_pri
      );
    }
    KgyObjcId notif = kgy_nsstring_from_utf8("AXAnnouncementRequested", 23);
    if (notif && info) {
      g_cocoa.a11y_post_notification_user_info((KgyObjcId)win->ns_window, notif, info);
    }
  }
  kgy_mac_pool_pop(pool);
}

static int kgy_mac_load_cocoa(void) {
  if (g_cocoa.loaded) return g_cocoa.ok;
  g_cocoa.loaded = 1;
  if (!kgy_mac_load_objc()) return 0;
  g_cocoa.foundation_lib = dlopen("/System/Library/Frameworks/Foundation.framework/Foundation", RTLD_LAZY | RTLD_GLOBAL);
  g_cocoa.appkit_lib = dlopen("/System/Library/Frameworks/AppKit.framework/AppKit", RTLD_LAZY | RTLD_GLOBAL);
  if (!g_cocoa.foundation_lib || !g_cocoa.appkit_lib) return 0;
  *(void **)(&g_cocoa.a11y_post_notification) = dlsym(g_cocoa.appkit_lib, "NSAccessibilityPostNotification");
  *(void **)(&g_cocoa.a11y_post_notification_user_info) = dlsym(g_cocoa.appkit_lib, "NSAccessibilityPostNotificationWithUserInfo");

  if (!g_cocoa.classes_registered && g_objc.allocateClassPair && g_objc.classAddMethod &&
      g_objc.classAddIvar && g_objc.registerClassPair) {
    KgyObjcClass existing_view = kgy_cls("KgyContentView");
    if (existing_view) {
      g_cocoa.view_cls = existing_view;
    } else {
      KgyObjcClass ns_view = kgy_cls("NSView");
      if (ns_view) {
        KgyObjcClass vc = g_objc.allocateClassPair(ns_view, "KgyContentView", 0);
        if (vc) {
          g_objc.classAddIvar(vc, "_kgyWin", sizeof(void *), 3, "^v");
          g_objc.classAddMethod(vc, kgy_sel("isFlipped"), (void *)kgy_mac_yes, "c@:");
          g_objc.classAddMethod(vc, kgy_sel("acceptsFirstResponder"), (void *)kgy_mac_yes, "c@:");
          g_objc.classAddMethod(vc, kgy_sel("wantsUpdateLayer"), (void *)kgy_mac_yes, "c@:");
          g_objc.classAddMethod(vc, kgy_sel("mouseDown:"), (void *)kgy_mac_mouse_down, "v@:@");
          g_objc.classAddMethod(vc, kgy_sel("mouseUp:"), (void *)kgy_mac_mouse_up, "v@:@");
          g_objc.classAddMethod(vc, kgy_sel("rightMouseDown:"), (void *)kgy_mac_right_mouse_down, "v@:@");
          g_objc.classAddMethod(vc, kgy_sel("rightMouseUp:"), (void *)kgy_mac_right_mouse_up, "v@:@");
          g_objc.classAddMethod(vc, kgy_sel("mouseMoved:"), (void *)kgy_mac_mouse_moved, "v@:@");
          g_objc.classAddMethod(vc, kgy_sel("mouseDragged:"), (void *)kgy_mac_mouse_moved, "v@:@");
          g_objc.classAddMethod(vc, kgy_sel("scrollWheel:"), (void *)kgy_mac_scroll_wheel, "v@:@");
          g_objc.classAddMethod(vc, kgy_sel("keyDown:"), (void *)kgy_mac_key_down, "v@:@");
          g_objc.classAddMethod(vc, kgy_sel("keyUp:"), (void *)kgy_mac_key_up, "v@:@");
          g_objc.classAddMethod(vc, kgy_sel("viewDidChangeEffectiveAppearance"), (void *)kgy_mac_view_appearance_changed, "v@:");
          /* NSDraggingDestination methods for native file drag-and-drop */
          g_objc.classAddMethod(vc, kgy_sel("draggingEntered:"), (void *)kgy_mac_dragging_entered, "Q@:@");
          g_objc.classAddMethod(vc, kgy_sel("draggingUpdated:"), (void *)kgy_mac_dragging_updated, "Q@:@");
          g_objc.classAddMethod(vc, kgy_sel("draggingExited:"), (void *)kgy_mac_dragging_exited, "v@:@");
          g_objc.classAddMethod(vc, kgy_sel("performDragOperation:"), (void *)kgy_mac_perform_drag_operation, "c@:@");
          /* NSTextInputClient methods for full CJK IME support */
          g_objc.classAddMethod(vc, kgy_sel("insertText:replacementRange:"), (void *)kgy_mac_insert_text, "v@:@{_NSRange=QQ}");
          g_objc.classAddMethod(vc, kgy_sel("setMarkedText:selectedRange:replacementRange:"), (void *)kgy_mac_set_marked_text, "v@:@{_NSRange=QQ}{_NSRange=QQ}");
          g_objc.classAddMethod(vc, kgy_sel("unmarkText"), (void *)kgy_mac_unmark_text, "v@:");
          g_objc.classAddMethod(vc, kgy_sel("hasMarkedText"), (void *)kgy_mac_has_marked_text, "c@:");
          g_objc.classAddMethod(vc, kgy_sel("markedRange"), (void *)kgy_mac_empty_range, "{_NSRange=QQ}@:");
          g_objc.classAddMethod(vc, kgy_sel("selectedRange"), (void *)kgy_mac_empty_range, "{_NSRange=QQ}@:");
          g_objc.classAddMethod(vc, kgy_sel("validAttributesForMarkedText"), (void *)kgy_mac_valid_attrs, "@@:");
          g_objc.classAddMethod(vc, kgy_sel("attributedSubstringForProposedRange:actualRange:"), (void *)kgy_mac_attr_substr, "@@:{_NSRange=QQ}^{_NSRange=QQ}");
          g_objc.classAddMethod(vc, kgy_sel("firstRectForCharacterRange:actualRange:"), (void *)kgy_mac_first_rect_for_range, "{CGRect={CGPoint=dd}{CGSize=dd}}@:{_NSRange=QQ}^{_NSRange=QQ}");
          g_objc.classAddMethod(vc, kgy_sel("characterIndexForPoint:"), (void *)kgy_mac_char_index_for_point, "Q@:{CGPoint=dd}");
          g_objc.classAddMethod(vc, kgy_sel("doCommandBySelector:"), (void *)kgy_mac_do_cmd_by_sel, "v@::");
          /* NSAccessibility view subtree hooks */
          g_objc.classAddMethod(vc, kgy_sel("accessibilityChildren"), (void *)kgy_mac_view_ax_children, "@@:");
          g_objc.classAddMethod(vc, kgy_sel("accessibilityFocusedUIElement"), (void *)kgy_mac_view_ax_focused, "@@:");
          if (g_objc.getProtocol && g_objc.classAddProtocol) {
            KgyObjcProtocol proto = g_objc.getProtocol("NSTextInputClient");
            if (proto) g_objc.classAddProtocol(vc, proto);
          }
          g_objc.registerClassPair(vc);
          g_cocoa.view_cls = vc;
        }
      }
    }

    KgyObjcClass existing_del = kgy_cls("KgyWindowDelegate");
    if (existing_del) {
      g_cocoa.delegate_cls = existing_del;
    } else {
      KgyObjcClass ns_obj = kgy_cls("NSObject");
      if (ns_obj) {
        KgyObjcClass dc = g_objc.allocateClassPair(ns_obj, "KgyWindowDelegate", 0);
        if (dc) {
          g_objc.classAddIvar(dc, "_kgyWin", sizeof(void *), 3, "^v");
          g_objc.classAddMethod(dc, kgy_sel("windowShouldClose:"), (void *)kgy_mac_win_should_close, "c@:@");
          g_objc.classAddMethod(dc, kgy_sel("windowDidResize:"), (void *)kgy_mac_win_did_resize, "v@:@");
          g_objc.registerClassPair(dc);
          g_cocoa.delegate_cls = dc;
        }
      }
    }

    KgyObjcClass existing_ax = kgy_cls("KgyA11yElement");
    if (existing_ax) {
      g_cocoa.a11y_elem_cls = existing_ax;
    } else {
      KgyObjcClass ns_ax = kgy_cls("NSAccessibilityElement");
      if (ns_ax) {
        KgyObjcClass ac = g_objc.allocateClassPair(ns_ax, "KgyA11yElement", 0);
        if (ac) {
          g_objc.classAddIvar(ac, "_kgyWin", sizeof(void *), 3, "^v");
          g_objc.classAddIvar(ac, "_kgyNodeId", sizeof(uint32_t), 2, "I");
          g_objc.classAddMethod(ac, kgy_sel("isAccessibilityElement"), (void *)kgy_mac_yes, "c@:");
          g_objc.classAddMethod(ac, kgy_sel("accessibilityRole"), (void *)kgy_mac_ax_role, "@@:");
          g_objc.classAddMethod(ac, kgy_sel("accessibilityLabel"), (void *)kgy_mac_ax_label, "@@:");
          g_objc.classAddMethod(ac, kgy_sel("accessibilityTitle"), (void *)kgy_mac_ax_label, "@@:");
          g_objc.classAddMethod(ac, kgy_sel("accessibilityValue"), (void *)kgy_mac_ax_value, "@@:");
          g_objc.classAddMethod(ac, kgy_sel("setAccessibilityValue:"), (void *)kgy_mac_ax_set_value, "v@:@");
          g_objc.classAddMethod(ac, kgy_sel("accessibilityFrame"), (void *)kgy_mac_ax_frame, "{CGRect={CGPoint=dd}{CGSize=dd}}@:");
          g_objc.classAddMethod(ac, kgy_sel("accessibilityParent"), (void *)kgy_mac_ax_parent, "@@:");
          g_objc.classAddMethod(ac, kgy_sel("accessibilityChildren"), (void *)kgy_mac_ax_children, "@@:");
          g_objc.classAddMethod(ac, kgy_sel("isAccessibilityFocused"), (void *)kgy_mac_ax_is_focused, "c@:");
          g_objc.classAddMethod(ac, kgy_sel("setAccessibilityFocused:"), (void *)kgy_mac_ax_set_focused, "v@:c");
          g_objc.classAddMethod(ac, kgy_sel("accessibilityPerformPress"), (void *)kgy_mac_ax_perform_press, "c@:");
          g_objc.registerClassPair(ac);
          g_cocoa.a11y_elem_cls = ac;
        }
      }
    }
    g_cocoa.classes_registered = 1;
  }

  g_cocoa.ok = (kgy_cls("NSApplication") && kgy_cls("NSWindow") && g_cocoa.view_cls && g_cocoa.delegate_cls) ? 1 : 0;
  return g_cocoa.ok;
}

int kgy_macos_win_create(KgyNativeWindow *win, const char *title_utf8, int32_t title_len) {
  if (!win || !kgy_mac_load_cocoa()) return 0;
  void *pool = kgy_mac_pool_push();

  KgyObjcId ns_app = kgy_msg_id0((KgyObjcId)kgy_cls("NSApplication"), kgy_sel("sharedApplication"));
  if (!ns_app) {
    kgy_mac_pool_pop(pool);
    return 0;
  }
  static int g_kgy_mac_app_launched = 0;
  if (!g_kgy_mac_app_launched) {
    g_kgy_mac_app_launched = 1;
    (void)kgy_msg_bool1_i64(ns_app, kgy_sel("setActivationPolicy:"), 0 /* Regular */);
    kgy_msg_void0(ns_app, kgy_sel("finishLaunching"));
  }

  KgyMacRect frame = { { 100.0, 100.0 }, { (double)win->width, (double)win->height } };
  KgyObjcId w_alloc = kgy_msg_id0((KgyObjcId)kgy_cls("NSWindow"), kgy_sel("alloc"));
  /* styleMask = Titled(1) | Closable(2) | Miniaturizable(4) | Resizable(8) = 15; FullSizeContentView = 1 << 15 */
  uintptr_t mask = (uintptr_t)15;
  if (win->title_bar_style != 0) {
    mask |= ((uintptr_t)1 << 15);
  }
  KgyObjcId ns_win = ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, KgyMacRect, uintptr_t, uintptr_t, KgyObjcBool))g_objc.msgSend)(
    w_alloc,
    kgy_sel("initWithContentRect:styleMask:backing:defer:"),
    frame, mask, (uintptr_t)2, (KgyObjcBool)0
  );
  if (!ns_win) {
    kgy_mac_pool_pop(pool);
    return 0;
  }
  if (win->title_bar_style != 0) {
    kgy_msg_void1_bool(ns_win, kgy_sel("setTitlebarAppearsTransparent:"), 1);
    ((void (*)(KgyObjcId, KgyObjcSel, intptr_t))g_objc.msgSend)(
      ns_win, kgy_sel("setTitleVisibility:"), (intptr_t)1 /* NSWindowTitleHidden */
    );
    if (win->title_bar_style == 2 /* HiddenInset */) {
      win->titlebar_inset_left = 78.0f;
      win->titlebar_height = 38.0f;
    } else {
      win->titlebar_inset_left = 0.0f;
      win->titlebar_height = 38.0f;
      for (intptr_t b = 0; b < 3; b++) {
        KgyObjcId btn = ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, uintptr_t))g_objc.msgSend)(
          ns_win, kgy_sel("standardWindowButton:"), (uintptr_t)b
        );
        if (btn) kgy_msg_void1_bool(btn, kgy_sel("setHidden:"), 1);
      }
    }
  }
  if (win->transparent) {
    kgy_msg_void1_bool(ns_win, kgy_sel("setOpaque:"), 0);
  }

  KgyObjcId title_ns = kgy_nsstring_from_utf8(title_utf8 ? title_utf8 : "Kaguya", title_len > 0 ? title_len : 6);
  if (title_ns) kgy_msg_void1_id(ns_win, kgy_sel("setTitle:"), title_ns);

  KgyMacRect vframe = { { 0.0, 0.0 }, { (double)win->width, (double)win->height } };
  KgyObjcId view = ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, KgyMacRect))g_objc.msgSend)(
    kgy_msg_id0((KgyObjcId)g_cocoa.view_cls, kgy_sel("alloc")),
    kgy_sel("initWithFrame:"),
    vframe
  );
  KgyObjcId del = kgy_msg_id0(kgy_msg_id0((KgyObjcId)g_cocoa.delegate_cls, kgy_sel("alloc")), kgy_sel("init"));
  if (!view || !del) {
    if (view) kgy_msg_void0(view, kgy_sel("release"));
    if (del) kgy_msg_void0(del, kgy_sel("release"));
    kgy_msg_void0(ns_win, kgy_sel("close"));
    kgy_msg_void0(ns_win, kgy_sel("release"));
    kgy_mac_pool_pop(pool);
    return 0;
  }

  kgy_mac_set_win_ivar(view, win);
  kgy_mac_set_win_ivar(del, win);
  kgy_msg_void1_bool(view, kgy_sel("setWantsLayer:"), 1);
  KgyObjcClass arr_cls = kgy_cls("NSArray");
  KgyObjcId file_url_type = kgy_nsstring_from_utf8("public.file-url", 15);
  if (arr_cls && file_url_type) {
    KgyObjcId drag_types = kgy_msg_id1_id((KgyObjcId)arr_cls, kgy_sel("arrayWithObject:"), file_url_type);
    if (drag_types) {
      kgy_msg_void1_id(view, kgy_sel("registerForDraggedTypes:"), drag_types);
    }
  }
  kgy_msg_void1_id(ns_win, kgy_sel("setContentView:"), view);
  kgy_msg_void1_id(ns_win, kgy_sel("setDelegate:"), del);
  kgy_msg_void1_bool(ns_win, kgy_sel("setAcceptsMouseMovedEvents:"), 1);
  kgy_msg_void1_bool(ns_win, kgy_sel("setReleasedWhenClosed:"), 0);
  (void)kgy_msg_bool1_id(ns_win, kgy_sel("makeFirstResponder:"), view);
  kgy_msg_void1_id(ns_win, kgy_sel("makeKeyAndOrderFront:"), NULL);

  double scale = kgy_msg_f64_0(ns_win, kgy_sel("backingScaleFactor"));
  if (scale <= 0.0) scale = 1.0;
  win->scale_factor = (float)scale;
  win->width = (int32_t)((double)win->width * scale + 0.5);
  win->height = (int32_t)((double)win->height * scale + 0.5);
  win->ns_window = ns_win;
  win->ns_view = view;
  win->ns_delegate = del;

  kgy_mac_pool_pop(pool);
  return 1;
}

void kgy_macos_win_destroy(KgyNativeWindow *win) {
  if (!win) return;
  if (!g_objc.ok) return;
  void *pool = kgy_mac_pool_push();
  if (win->ns_view) {
    kgy_mac_set_win_ivar(win->ns_view, NULL);
  }
  if (win->ns_delegate) {
    kgy_mac_set_win_ivar(win->ns_delegate, NULL);
  }
  if (win->ns_window) {
    kgy_msg_void1_id(win->ns_window, kgy_sel("setDelegate:"), NULL);
    kgy_msg_void0(win->ns_window, kgy_sel("close"));
    kgy_mtl_release(&win->ns_window);
  }
  kgy_mtl_release(&win->ns_view);
  kgy_mtl_release(&win->ns_delegate);
  kgy_mac_pool_pop(pool);
}

void kgy_macos_win_pump_events(KgyNativeWindow *win, int32_t timeout_ms) {
  if (!win || !win->ns_window || !g_cocoa.ok) return;
  void *pool = kgy_mac_pool_push();
  KgyObjcId ns_app = kgy_msg_id0((KgyObjcId)kgy_cls("NSApplication"), kgy_sel("sharedApplication"));
  KgyObjcClass date_cls = kgy_cls("NSDate");
  KgyObjcId mode = kgy_nsstring_from_utf8("kCFRunLoopDefaultMode", 21);
  if (ns_app && date_cls && mode) {
    KgyObjcId until_date = NULL;
    if (timeout_ms == 0) {
      until_date = kgy_msg_id0((KgyObjcId)date_cls, kgy_sel("distantPast"));
    } else if (timeout_ms < 0) {
      until_date = kgy_msg_id0((KgyObjcId)date_cls, kgy_sel("distantFuture"));
    } else {
      until_date = kgy_msg_id1_f64((KgyObjcId)date_cls, kgy_sel("dateWithTimeIntervalSinceNow:"), (double)timeout_ms / 1000.0);
    }
    KgyObjcId ev = ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, uintptr_t, KgyObjcId, KgyObjcId, KgyObjcBool))g_objc.msgSend)(
      ns_app,
      kgy_sel("nextEventMatchingMask:untilDate:inMode:dequeue:"),
      ~(uintptr_t)0, until_date, mode, (KgyObjcBool)1
    );
    while (ev) {
      kgy_msg_void1_id(ns_app, kgy_sel("sendEvent:"), ev);
      KgyObjcId past = kgy_msg_id0((KgyObjcId)date_cls, kgy_sel("distantPast"));
      ev = ((KgyObjcId (*)(KgyObjcId, KgyObjcSel, uintptr_t, KgyObjcId, KgyObjcId, KgyObjcBool))g_objc.msgSend)(
        ns_app,
        kgy_sel("nextEventMatchingMask:untilDate:inMode:dequeue:"),
        ~(uintptr_t)0, past, mode, (KgyObjcBool)1
      );
    }
    kgy_msg_void0(ns_app, kgy_sel("updateWindows"));
  }
  kgy_mac_pool_pop(pool);
}

void kgy_macos_win_wake(KgyNativeWindow *win) {
  if (!win) return;
  if (win->wake_pipe[1] >= 0) {
    uint8_t b = 1;
    ssize_t ignored = write(win->wake_pipe[1], &b, 1);
    (void)ignored;
  }
  if (!win->headless && win->ns_window && g_cocoa.ok) {
    void *pool = kgy_mac_pool_push();
    KgyObjcId ns_app = kgy_msg_id0((KgyObjcId)kgy_cls("NSApplication"), kgy_sel("sharedApplication"));
    KgyObjcClass ev_cls = kgy_cls("NSEvent");
    if (ns_app && ev_cls) {
      KgyMacPoint zero = { 0.0, 0.0 };
      /* NSEventTypeApplicationDefined = 15 */
      KgyObjcId ev = ((KgyObjcId (*)(
        KgyObjcId, KgyObjcSel, uintptr_t, KgyMacPoint, uintptr_t, double, intptr_t, KgyObjcId, short, intptr_t, intptr_t
      ))g_objc.msgSend)(
        (KgyObjcId)ev_cls,
        kgy_sel("otherEventWithType:location:modifierFlags:timestamp:windowNumber:context:subtype:data1:data2:"),
        (uintptr_t)15, zero, 0, 0.0, 0, NULL, 0, 0, 0
      );
      if (ev) {
        ((void (*)(KgyObjcId, KgyObjcSel, KgyObjcId, KgyObjcBool))g_objc.msgSend)(
          ns_app, kgy_sel("postEvent:atStart:"), ev, (KgyObjcBool)0
        );
      }
    }
    kgy_mac_pool_pop(pool);
  }
}

void kgy_macos_win_present_cpu_bgra(KgyNativeWindow *win) {
  if (!win || win->headless || !win->ns_view || !win->bgra_buf || win->bgra_w <= 0 || win->bgra_h <= 0) {
    return;
  }
  if (!kgy_mac_load_coretext() || !g_ct.CGDataProviderCreateWithData || !g_ct.CGImageCreate) return;
  void *pool = kgy_mac_pool_push();
  KgyObjcId layer = kgy_msg_id0(win->ns_view, kgy_sel("layer"));
  if (layer) {
    void *cs = g_ct.CGColorSpaceCreateDeviceRGB();
    void *dp = g_ct.CGDataProviderCreateWithData(
      NULL, win->bgra_buf, (size_t)win->bgra_w * (size_t)win->bgra_h * 4, NULL
    );
    if (cs && dp) {
      /* BGRA8 little-endian = kCGBitmapByteOrder32Little(2<<12) | kCGImageAlphaNoneSkipFirst(6) */
      uint32_t bm = (2U << 12) | 6U;
      void *img = g_ct.CGImageCreate(
        (size_t)win->bgra_w, (size_t)win->bgra_h, 8, 32, (size_t)win->bgra_w * 4,
        cs, bm, dp, NULL, 0, 0
      );
      if (img) {
        kgy_msg_void1_id(layer, kgy_sel("setContents:"), img);
        g_ct.CGImageRelease(img);
      }
    }
    if (dp) g_ct.CGDataProviderRelease(dp);
    if (cs) g_ct.CGColorSpaceRelease(cs);
  }
  kgy_mac_pool_pop(pool);
}

int32_t kgy_macos_system_prefers_dark_theme(void) {
  if (!kgy_mac_load_objc()) return 0;
  (void)dlopen("/System/Library/Frameworks/Foundation.framework/Foundation", RTLD_LAZY | RTLD_GLOBAL);
  void *pool = kgy_mac_pool_push();
  int32_t is_dark = 0;
  KgyObjcClass ud_cls = kgy_cls("NSUserDefaults");
  if (ud_cls) {
    KgyObjcId ud = kgy_msg_id0((KgyObjcId)ud_cls, kgy_sel("standardUserDefaults"));
    KgyObjcId key = kgy_nsstring_from_utf8("AppleInterfaceStyle", 19);
    KgyObjcId val = (ud && key) ? kgy_msg_id1_id(ud, kgy_sel("stringForKey:"), key) : NULL;
    const char *cstr = val ? kgy_msg_cstr0(val, kgy_sel("UTF8String")) : NULL;
    if (cstr && strcmp(cstr, "Dark") == 0) is_dark = 1;
  }
  kgy_mac_pool_pop(pool);
  return is_dark;
}

void kgy_macos_win_set_dark_titlebar(KgyNativeWindow *win, int32_t dark) {
  if (!win || !win->ns_window || !kgy_mac_load_cocoa()) return;
  void *pool = kgy_mac_pool_push();
  KgyObjcClass app_cls = kgy_cls("NSAppearance");
  if (app_cls) {
    const char *aname = dark ? "NSAppearanceNameDarkAqua" : "NSAppearanceNameAqua";
    KgyObjcId name_ns = kgy_nsstring_from_utf8(aname, (int32_t)strlen(aname));
    KgyObjcId appearance = name_ns ? kgy_msg_id1_id((KgyObjcId)app_cls, kgy_sel("appearanceNamed:"), name_ns) : NULL;
    if (appearance) {
      kgy_msg_void1_id(win->ns_window, kgy_sel("setAppearance:"), appearance);
    }
  }
  kgy_mac_pool_pop(pool);
}

int32_t kgy_macos_clipboard_set_utf8(const char *utf8, int32_t len) {
  if (!kgy_mac_load_cocoa()) return 0;
  void *pool = kgy_mac_pool_push();
  int32_t ok = 0;
  KgyObjcClass pb_cls = kgy_cls("NSPasteboard");
  if (pb_cls) {
    KgyObjcId pb = kgy_msg_id0((KgyObjcId)pb_cls, kgy_sel("generalPasteboard"));
    KgyObjcId str = kgy_nsstring_from_utf8(utf8 ? utf8 : "", len > 0 ? len : 0);
    KgyObjcId type_str = kgy_nsstring_from_utf8("public.utf8-plain-text", 22);
    if (pb && str && type_str) {
      (void)kgy_msg_u64_0(pb, kgy_sel("clearContents"));
      ok = kgy_msg_bool2_id(pb, kgy_sel("setString:forType:"), str, type_str) ? 1 : 0;
    }
  }
  kgy_mac_pool_pop(pool);
  return ok;
}

char *kgy_macos_clipboard_get_utf8(int32_t *out_len) {
  if (out_len) *out_len = 0;
  if (!kgy_mac_load_cocoa()) return NULL;
  void *pool = kgy_mac_pool_push();
  char *copy = NULL;
  KgyObjcClass pb_cls = kgy_cls("NSPasteboard");
  if (pb_cls) {
    KgyObjcId pb = kgy_msg_id0((KgyObjcId)pb_cls, kgy_sel("generalPasteboard"));
    KgyObjcId type_str = kgy_nsstring_from_utf8("public.utf8-plain-text", 22);
    KgyObjcId str = (pb && type_str) ? kgy_msg_id1_id(pb, kgy_sel("stringForType:"), type_str) : NULL;
    const char *cstr = str ? kgy_msg_cstr0(str, kgy_sel("UTF8String")) : NULL;
    if (cstr) {
      int32_t n = (int32_t)strlen(cstr);
      copy = (char *)malloc((size_t)n + 1);
      if (copy) {
        if (n > 0) memcpy(copy, cstr, (size_t)n);
        copy[n] = '\0';
        if (out_len) *out_len = n;
      }
    }
  }
  kgy_mac_pool_pop(pool);
  return copy;
}

void kgy_macos_win_minimize(KgyNativeWindow *win) {
  if (!win || !win->ns_window || !kgy_mac_load_cocoa()) return;
  void *pool = kgy_mac_pool_push();
  kgy_msg_void1_id(win->ns_window, kgy_sel("miniaturize:"), NULL);
  kgy_mac_pool_pop(pool);
}

void kgy_macos_win_toggle_maximize(KgyNativeWindow *win) {
  if (!win || !win->ns_window || !kgy_mac_load_cocoa()) return;
  void *pool = kgy_mac_pool_push();
  kgy_msg_void1_id(win->ns_window, kgy_sel("zoom:"), NULL);
  win->is_maximized = win->is_maximized ? 0 : 1;
  kgy_mac_pool_pop(pool);
}

void kgy_macos_win_start_drag(KgyNativeWindow *win) {
  if (!win || !win->ns_window || !kgy_mac_load_cocoa()) return;
  void *pool = kgy_mac_pool_push();
  KgyObjcId ns_app = kgy_msg_id0((KgyObjcId)kgy_cls("NSApplication"), kgy_sel("sharedApplication"));
  KgyObjcId evt = ns_app ? kgy_msg_id0(ns_app, kgy_sel("currentEvent")) : NULL;
  if (evt) {
    kgy_msg_void1_id(win->ns_window, kgy_sel("performWindowDragWithEvent:"), evt);
  }
  kgy_mac_pool_pop(pool);
}

void kgy_macos_set_cursor(KgyNativeWindow *win, int32_t icon) {
  if (!win || win->headless || !win->ns_window || !kgy_mac_load_cocoa()) return;
  void *pool = kgy_mac_pool_push();
  KgyObjcClass cur_cls = kgy_cls("NSCursor");
  if (cur_cls) {
    const char *sel_name = "arrowCursor";
    switch (icon) {
      case 2:
        sel_name = "pointingHandCursor";
        break;
      case 3:
        sel_name = "IBeamCursor";
        break;
      case 4:
        sel_name = "openHandCursor";
        break;
      case 5:
        sel_name = "closedHandCursor";
        break;
      case 6:
        sel_name = "operationNotAllowedCursor";
        break;
      case 7:
        sel_name = "openHandCursor";
        break;
      case 8:
        sel_name = "crosshairCursor";
        break;
      case 9:
        sel_name = "resizeLeftRightCursor";
        break;
      case 10:
        sel_name = "resizeUpDownCursor";
        break;
      case 11:
        sel_name = "arrowCursor";
        break;
      case 0:
      case 1:
      default:
        sel_name = "arrowCursor";
        break;
    }
    KgyObjcSel sel = kgy_sel(sel_name);
    KgyObjcId cur = NULL;
    if (sel && kgy_msg_bool1_id((KgyObjcId)cur_cls, kgy_sel("respondsToSelector:"), (KgyObjcId)sel)) {
      cur = kgy_msg_id0((KgyObjcId)cur_cls, sel);
    }
    if (!cur) {
      cur = kgy_msg_id0((KgyObjcId)cur_cls, kgy_sel("arrowCursor"));
    }
    if (cur) {
      kgy_msg_void0(cur, kgy_sel("set"));
    }
  }
  kgy_mac_pool_pop(pool);
}

#endif /* __APPLE__ */
