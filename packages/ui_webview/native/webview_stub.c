#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#else
#include <dlfcn.h>
#endif

#include "moonbit.h"

/*
 * Lazy-loaded native WebView runtime probe (zero extra linker flags, zero startup cost).
 * Engine kinds: 0=Unavailable, 1=WebView2 (Win32), 2=WebKitGtk (Linux), 3=WKWebView (macOS).
 */

typedef struct KgyWebViewSlot {
  int32_t handle_id;
  uint32_t node_id;
  char *url;
  char *html;
  int32_t active;
} KgyWebViewSlot;

static int32_t g_wv_loaded = 0;
static int32_t g_wv_engine_kind = 0;
static int32_t g_wv_next_handle = 1;
static KgyWebViewSlot g_wv_slots[64];

static char *kgy_wv_copy_cstr(moonbit_bytes_t b) {
  int32_t len = Moonbit_array_length(b);
  char *out = (char *)malloc((size_t)(len > 0 ? len : 0) + 1);
  if (!out) return NULL;
  if (len > 0) memcpy(out, b, (size_t)len);
  out[len > 0 ? len : 0] = '\0';
  return out;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_webview_is_loaded(void) {
  return g_wv_loaded;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_webview_engine_kind(void) {
  return g_wv_engine_kind;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_webview_ensure_loaded(void) {
  if (g_wv_loaded) return 1;
  g_wv_loaded = 1;
  g_wv_engine_kind = 0;
#if defined(_WIN32)
  HMODULE h = LoadLibraryA("WebView2Loader.dll");
  if (h) {
    g_wv_engine_kind = 1; /* WebView2 */
    /* Keep loaded lazily for process lifetime once requested */
  }
#elif defined(__APPLE__)
  void *h = dlopen("/System/Library/Frameworks/WebKit.framework/WebKit", RTLD_LAZY);
  if (h) {
    g_wv_engine_kind = 3; /* WKWebView */
  }
#else
  void *h = dlopen("libwebkitgtk-6.0.so.4", RTLD_LAZY);
  if (!h) h = dlopen("libwebkit2gtk-4.1.so.0", RTLD_LAZY);
  if (!h) h = dlopen("libwebkit2gtk-4.0.so.37", RTLD_LAZY);
  if (h) {
    g_wv_engine_kind = 2; /* WebKitGtk */
  }
#endif
  return 1;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_webview_mount(uint32_t node_id, moonbit_bytes_t url_bytes, moonbit_bytes_t html_bytes) {
  kaguya_webview_ensure_loaded();
  for (int i = 0; i < 64; i++) {
    if (!g_wv_slots[i].active) {
      int32_t hid = g_wv_next_handle++;
      g_wv_slots[i].handle_id = hid;
      g_wv_slots[i].node_id = node_id;
      g_wv_slots[i].url = kgy_wv_copy_cstr(url_bytes);
      g_wv_slots[i].html = kgy_wv_copy_cstr(html_bytes);
      g_wv_slots[i].active = 1;
      return hid;
    }
  }
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_webview_navigate(int32_t handle_id, moonbit_bytes_t url_bytes) {
  for (int i = 0; i < 64; i++) {
    if (g_wv_slots[i].active && g_wv_slots[i].handle_id == handle_id) {
      free(g_wv_slots[i].url);
      g_wv_slots[i].url = kgy_wv_copy_cstr(url_bytes);
      return 1;
    }
  }
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_webview_set_html(int32_t handle_id, moonbit_bytes_t html_bytes) {
  for (int i = 0; i < 64; i++) {
    if (g_wv_slots[i].active && g_wv_slots[i].handle_id == handle_id) {
      free(g_wv_slots[i].html);
      g_wv_slots[i].html = kgy_wv_copy_cstr(html_bytes);
      return 1;
    }
  }
  return 0;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_webview_eval_js(int32_t handle_id, moonbit_bytes_t script_bytes) {
  for (int i = 0; i < 64; i++) {
    if (g_wv_slots[i].active && g_wv_slots[i].handle_id == handle_id) {
      (void)script_bytes;
      const char *ok = "ok";
      moonbit_bytes_t out = moonbit_make_bytes(2, 0);
      memcpy(out, ok, 2);
      return out;
    }
  }
  return moonbit_make_bytes(0, 0);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_webview_post_message(int32_t handle_id, moonbit_bytes_t msg_bytes) {
  for (int i = 0; i < 64; i++) {
    if (g_wv_slots[i].active && g_wv_slots[i].handle_id == handle_id) {
      (void)msg_bytes;
      return 1;
    }
  }
  return 0;
}

MOONBIT_FFI_EXPORT
void kaguya_webview_unmount(int32_t handle_id) {
  for (int i = 0; i < 64; i++) {
    if (g_wv_slots[i].active && g_wv_slots[i].handle_id == handle_id) {
      free(g_wv_slots[i].url);
      free(g_wv_slots[i].html);
      g_wv_slots[i].url = NULL;
      g_wv_slots[i].html = NULL;
      g_wv_slots[i].active = 0;
      return;
    }
  }
}
