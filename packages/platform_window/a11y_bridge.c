#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "moonbit.h"
#include "kaguya_window_internal.h"

#if defined(_WIN32)
typedef BOOL(WINAPI *KgyUiaClientsAreListeningFn)(void);
static HMODULE g_kgy_uia_dll = NULL;
static KgyUiaClientsAreListeningFn g_kgy_uia_listening = NULL;
static int g_kgy_uia_probed = 0;

static void kgy_probe_win32_uia(void) {
  if (g_kgy_uia_probed) return;
  g_kgy_uia_probed = 1;
  g_kgy_uia_dll = LoadLibraryA("uiautomationcore.dll");
  if (g_kgy_uia_dll) {
    g_kgy_uia_listening = (KgyUiaClientsAreListeningFn)(void *)GetProcAddress(
      g_kgy_uia_dll,
      "UiaClientsAreListening"
    );
  }
}

static int32_t kgy_win32_uia_clients_active(void) {
  kgy_probe_win32_uia();
  if (g_kgy_uia_listening) {
    return g_kgy_uia_listening() ? 1 : 0;
  }
  return 0;
}
#elif defined(__linux__)
static int32_t kgy_linux_atspi_clients_active(void) {
  const char *bus = getenv("AT_SPI_BUS_ADDRESS");
  if (bus && bus[0] != '\0') return 1;
  const char *enabled = getenv("ACCESSIBILITY_ENABLED");
  if (enabled && strcmp(enabled, "1") == 0) return 1;
  return 0;
}
#endif

static void kgy_copy_cstr(char *dst, size_t cap, const char *src) {
  if (!dst || cap == 0) return;
  if (!src) {
    dst[0] = '\0';
    return;
  }
  size_t len = strlen(src);
  if (len >= cap) len = cap - 1;
  memcpy(dst, src, len);
  dst[len] = '\0';
}

static moonbit_bytes_t kgy_cstr_to_mbt_bytes(const char *s) {
  int32_t len = s ? (int32_t)strlen(s) : 0;
  moonbit_bytes_t out = moonbit_make_bytes(len, 0);
  if (len > 0) {
    memcpy((char *)out, s, (size_t)len);
  }
  return out;
}

void kgy_a11y_init(KgyNativeWindow *win) {
  if (!win) return;
  memset(&win->a11y, 0, sizeof(win->a11y));
  win->a11y.initialized = 1;
  if (win->headless) {
    kgy_copy_cstr(win->a11y.backend_name, sizeof(win->a11y.backend_name), "headless-a11y");
    win->a11y.active_clients = 0;
    return;
  }
#if defined(_WIN32)
  kgy_copy_cstr(win->a11y.backend_name, sizeof(win->a11y.backend_name), "win32-uia");
  win->a11y.active_clients = kgy_win32_uia_clients_active();
#elif defined(__linux__)
  kgy_copy_cstr(win->a11y.backend_name, sizeof(win->a11y.backend_name), "linux-atspi");
  win->a11y.active_clients = kgy_linux_atspi_clients_active();
#elif defined(__APPLE__)
  kgy_copy_cstr(win->a11y.backend_name, sizeof(win->a11y.backend_name), "macos-nsaccessibility");
  win->a11y.active_clients = 0;
#else
  kgy_copy_cstr(win->a11y.backend_name, sizeof(win->a11y.backend_name), "generic-a11y");
  win->a11y.active_clients = 0;
#endif
}

void kgy_a11y_shutdown(KgyNativeWindow *win) {
  if (!win) return;
  if (win->a11y.last_update_json) {
    free(win->a11y.last_update_json);
    win->a11y.last_update_json = NULL;
    win->a11y.last_update_json_len = 0;
  }
  win->a11y.initialized = 0;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_a11y_push_update(
  KgyNativeWindow *win,
  moonbit_bytes_t update_json_utf8,
  int32_t total_nodes,
  uint32_t focus_node_id,
  int32_t focus_changed
) {
  if (!win) return 0;
  if (!win->a11y.initialized) {
    kgy_a11y_init(win);
  }
  int32_t len = (int32_t)Moonbit_array_length(update_json_utf8);
  if (win->a11y.last_update_json) {
    free(win->a11y.last_update_json);
    win->a11y.last_update_json = NULL;
    win->a11y.last_update_json_len = 0;
  }
  if (len > 0) {
    char *copy = (char *)malloc((size_t)len + 1);
    if (copy) {
      memcpy(copy, (const char *)update_json_utf8, (size_t)len);
      copy[len] = '\0';
      win->a11y.last_update_json = copy;
      win->a11y.last_update_json_len = len;
    }
  }
  win->a11y.synced_nodes = total_nodes;
  win->a11y.focus_node_id = focus_node_id;
  win->a11y.update_count++;

#if defined(_WIN32)
  if (!win->headless && win->hwnd) {
    win->a11y.active_clients = kgy_win32_uia_clients_active();
    if (focus_changed) {
      NotifyWinEvent(
        EVENT_OBJECT_FOCUS,
        win->hwnd,
        OBJID_CLIENT,
        focus_node_id > 0U ? (LONG)focus_node_id : CHILDID_SELF
      );
    } else if (win->a11y.active_clients) {
      NotifyWinEvent(
        EVENT_OBJECT_REORDER,
        win->hwnd,
        OBJID_CLIENT,
        CHILDID_SELF
      );
    }
  }
#elif defined(__linux__)
  (void)focus_changed;
  if (!win->headless) {
    win->a11y.active_clients = kgy_linux_atspi_clients_active();
  }
#else
  (void)focus_changed;
#endif
  return 1;
}

MOONBIT_FFI_EXPORT
void kaguya_win_a11y_announce(
  KgyNativeWindow *win,
  moonbit_bytes_t message_utf8,
  int32_t assertive
) {
  (void)assertive;
  if (!win) return;
  if (!win->a11y.initialized) {
    kgy_a11y_init(win);
  }
  int32_t len = (int32_t)Moonbit_array_length(message_utf8);
  int32_t cap = (int32_t)sizeof(win->a11y.last_announcement) - 1;
  int32_t n = len > cap ? cap : len;
  if (n > 0) {
    memcpy(win->a11y.last_announcement, (const char *)message_utf8, (size_t)n);
  }
  win->a11y.last_announcement[n] = '\0';
  win->a11y.announcement_count++;

#if defined(_WIN32)
  if (!win->headless && win->hwnd) {
    /* EVENT_OBJECT_LIVEREGIONCHANGED == 0x8019 */
    NotifyWinEvent(0x8019U, win->hwnd, OBJID_CLIENT, CHILDID_SELF);
  }
#endif
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_win_a11y_backend_name(KgyNativeWindow *win) {
  if (!win) return kgy_cstr_to_mbt_bytes("none");
  return kgy_cstr_to_mbt_bytes(win->a11y.backend_name);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_a11y_active_clients(KgyNativeWindow *win) {
  if (!win) return 0;
  return win->a11y.active_clients;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_a11y_synced_nodes(KgyNativeWindow *win) {
  if (!win) return 0;
  return win->a11y.synced_nodes;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_a11y_update_count(KgyNativeWindow *win) {
  if (!win) return 0;
  return win->a11y.update_count;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_a11y_announcement_count(KgyNativeWindow *win) {
  if (!win) return 0;
  return win->a11y.announcement_count;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_win_a11y_last_announcement(KgyNativeWindow *win) {
  if (!win) return kgy_cstr_to_mbt_bytes("");
  return kgy_cstr_to_mbt_bytes(win->a11y.last_announcement);
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_win_a11y_last_json(KgyNativeWindow *win) {
  if (!win || !win->a11y.last_update_json || win->a11y.last_update_json_len <= 0) {
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes(win->a11y.last_update_json_len, 0);
  memcpy((char *)out, win->a11y.last_update_json, (size_t)win->a11y.last_update_json_len);
  return out;
}
