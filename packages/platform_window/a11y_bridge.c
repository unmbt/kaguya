#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "moonbit.h"
#include "kaguya_window_internal.h"

#if defined(_WIN32)
#include <objbase.h>

/* Minimal UI Automation COM constants & interfaces (zero uiautomationcore.lib link dependency). */
#define KGY_UIA_ROOT_OBJECT_ID ((LPARAM)-25)
#define KGY_UIA_PROVIDER_SERVER_SIDE 0x00000002L
#define KGY_UIA_PROP_CONTROL_TYPE 30003
#define KGY_UIA_PROP_NAME 30005
#define KGY_UIA_PROP_HAS_KEYBOARD_FOCUS 30008
#define KGY_UIA_PROP_IS_KEYBOARD_FOCUSABLE 30009
#define KGY_UIA_PROP_VALUE_VALUE 30045
#define KGY_UIA_EVT_FOCUS_CHANGED 20005

static const GUID KGY_IID_IUnknown =
  { 0x00000000, 0x0000, 0x0000, { 0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x46 } };
static const GUID KGY_IID_IRawElementProviderSimple =
  { 0xD6DD68D1, 0x86FD, 0x4332, { 0x86, 0x66, 0x9A, 0xBE, 0xDE, 0xA2, 0xD2, 0x4C } };

typedef BOOL(WINAPI *KgyUiaClientsAreListeningFn)(void);
typedef LRESULT(WINAPI *KgyUiaReturnRawElementProviderFn)(HWND, WPARAM, LPARAM, void *);
typedef HRESULT(WINAPI *KgyUiaHostProviderFromHwndFn)(HWND, void **);
typedef HRESULT(WINAPI *KgyUiaRaiseAutomationEventFn)(void *, int);
typedef BSTR(WINAPI *KgySysAllocStringFn)(const OLECHAR *);

static HMODULE g_kgy_uia_dll = NULL;
static HMODULE g_kgy_oleaut32_dll = NULL;
static HMODULE g_kgy_accesskit_dll = NULL;
static KgyUiaClientsAreListeningFn g_kgy_uia_listening = NULL;
static KgyUiaReturnRawElementProviderFn g_kgy_uia_return_provider = NULL;
static KgyUiaHostProviderFromHwndFn g_kgy_uia_host_from_hwnd = NULL;
static KgyUiaRaiseAutomationEventFn g_kgy_uia_raise_event = NULL;
static KgySysAllocStringFn g_kgy_sys_alloc_string = NULL;
static int g_kgy_uia_probed = 0;

static void kgy_probe_win32_uia(void) {
  if (g_kgy_uia_probed) return;
  g_kgy_uia_probed = 1;
  g_kgy_accesskit_dll = LoadLibraryA("accesskit_c.dll");
  g_kgy_oleaut32_dll = LoadLibraryA("oleaut32.dll");
  if (g_kgy_oleaut32_dll) {
    g_kgy_sys_alloc_string = (KgySysAllocStringFn)(void *)GetProcAddress(
      g_kgy_oleaut32_dll,
      "SysAllocString"
    );
  }
  g_kgy_uia_dll = LoadLibraryA("uiautomationcore.dll");
  if (g_kgy_uia_dll) {
    g_kgy_uia_listening = (KgyUiaClientsAreListeningFn)(void *)GetProcAddress(
      g_kgy_uia_dll,
      "UiaClientsAreListening"
    );
    g_kgy_uia_return_provider = (KgyUiaReturnRawElementProviderFn)(void *)GetProcAddress(
      g_kgy_uia_dll,
      "UiaReturnRawElementProvider"
    );
    g_kgy_uia_host_from_hwnd = (KgyUiaHostProviderFromHwndFn)(void *)GetProcAddress(
      g_kgy_uia_dll,
      "UiaHostProviderFromHwnd"
    );
    g_kgy_uia_raise_event = (KgyUiaRaiseAutomationEventFn)(void *)GetProcAddress(
      g_kgy_uia_dll,
      "UiaRaiseAutomationEvent"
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

static const KgyA11yNodeRecord *kgy_a11y_find_node(
  const KgyNativeWindow *win,
  uint32_t id
);

static int32_t kgy_role_to_uia_control_type(const char *role) {
  if (!role) return 50032; /* Window */
  if (strcmp(role, "Button") == 0) return 50000;
  if (strcmp(role, "CheckBox") == 0 || strcmp(role, "Switch") == 0) return 50002;
  if (strcmp(role, "ComboBox") == 0) return 50003;
  if (strcmp(role, "TextInput") == 0 || strcmp(role, "MultilineTextInput") == 0) return 50004;
  if (strcmp(role, "List") == 0) return 50008;
  if (strcmp(role, "ListItem") == 0) return 50007;
  if (strcmp(role, "Menu") == 0) return 50009;
  if (strcmp(role, "MenuItem") == 0) return 50011;
  if (strcmp(role, "ProgressBar") == 0) return 50012;
  if (strcmp(role, "RadioButton") == 0) return 50013;
  if (strcmp(role, "Slider") == 0) return 50015;
  if (strcmp(role, "Tab") == 0) return 50018;
  if (strcmp(role, "TabList") == 0) return 50019;
  if (strcmp(role, "Label") == 0 || strcmp(role, "Heading") == 0) return 50020;
  if (strcmp(role, "Group") == 0 || strcmp(role, "RadioGroup") == 0) return 50026;
  return 50032; /* Window */
}

typedef struct KgyUiaProviderVtbl KgyUiaProviderVtbl;
typedef struct {
  const KgyUiaProviderVtbl *lpVtbl;
  LONG ref_count;
  KgyNativeWindow *win;
} KgyUiaProvider;

struct KgyUiaProviderVtbl {
  HRESULT(STDMETHODCALLTYPE *QueryInterface)(KgyUiaProvider *, REFIID, void **);
  ULONG(STDMETHODCALLTYPE *AddRef)(KgyUiaProvider *);
  ULONG(STDMETHODCALLTYPE *Release)(KgyUiaProvider *);
  HRESULT(STDMETHODCALLTYPE *get_ProviderOptions)(KgyUiaProvider *, int *);
  HRESULT(STDMETHODCALLTYPE *GetPatternProvider)(KgyUiaProvider *, int, IUnknown **);
  HRESULT(STDMETHODCALLTYPE *GetPropertyValue)(KgyUiaProvider *, int, VARIANT *);
  HRESULT(STDMETHODCALLTYPE *get_HostRawElementProvider)(KgyUiaProvider *, void **);
};

static BSTR kgy_utf8_to_bstr(const char *s) {
  if (!g_kgy_sys_alloc_string) return NULL;
  if (!s || !s[0]) return g_kgy_sys_alloc_string(L"");
  int wlen = MultiByteToWideChar(CP_UTF8, 0, s, -1, NULL, 0);
  if (wlen <= 0) return g_kgy_sys_alloc_string(L"");
  wchar_t *wbuf = (wchar_t *)calloc((size_t)wlen, sizeof(wchar_t));
  if (!wbuf) return NULL;
  MultiByteToWideChar(CP_UTF8, 0, s, -1, wbuf, wlen);
  BSTR b = g_kgy_sys_alloc_string(wbuf);
  free(wbuf);
  return b;
}

static HRESULT STDMETHODCALLTYPE kgy_uia_qi(KgyUiaProvider *self, REFIID riid, void **ppv) {
  if (!ppv) return E_POINTER;
  *ppv = NULL;
  if (memcmp(riid, &KGY_IID_IUnknown, sizeof(GUID)) == 0 ||
      memcmp(riid, &KGY_IID_IRawElementProviderSimple, sizeof(GUID)) == 0) {
    *ppv = self;
    InterlockedIncrement(&self->ref_count);
    return S_OK;
  }
  return E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE kgy_uia_addref(KgyUiaProvider *self) {
  return (ULONG)InterlockedIncrement(&self->ref_count);
}

static ULONG STDMETHODCALLTYPE kgy_uia_release(KgyUiaProvider *self) {
  LONG r = InterlockedDecrement(&self->ref_count);
  if (r <= 0) {
    free(self);
    return 0;
  }
  return (ULONG)r;
}

static HRESULT STDMETHODCALLTYPE kgy_uia_provider_opts(KgyUiaProvider *self, int *opts) {
  (void)self;
  if (!opts) return E_POINTER;
  *opts = KGY_UIA_PROVIDER_SERVER_SIDE;
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_uia_get_pattern(
  KgyUiaProvider *self,
  int pattern_id,
  IUnknown **out
) {
  (void)self;
  (void)pattern_id;
  if (!out) return E_POINTER;
  *out = NULL;
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_uia_get_prop(
  KgyUiaProvider *self,
  int prop_id,
  VARIANT *ret
) {
  if (!ret) return E_POINTER;
  memset(ret, 0, sizeof(*ret));
  ret->vt = VT_EMPTY;
  KgyNativeWindow *win = self->win;
  if (!win) return S_OK;
  win->a11y.provider_queries++;
  const KgyA11yNodeRecord *active = kgy_a11y_find_node(win, win->a11y.focus_node_id);
  if (!active) active = kgy_a11y_find_node(win, win->a11y.root_node_id);
  if (prop_id == KGY_UIA_PROP_NAME) {
    const char *label = (active && active->label[0]) ? active->label : "Kaguya Window";
    BSTR b = kgy_utf8_to_bstr(label);
    if (b) {
      ret->vt = VT_BSTR;
      ret->bstrVal = b;
    }
  } else if (prop_id == KGY_UIA_PROP_CONTROL_TYPE) {
    ret->vt = VT_I4;
    ret->lVal = active ? kgy_role_to_uia_control_type(active->role) : 50032;
  } else if (prop_id == KGY_UIA_PROP_IS_KEYBOARD_FOCUSABLE) {
    ret->vt = VT_BOOL;
    ret->boolVal = VARIANT_TRUE;
  } else if (prop_id == KGY_UIA_PROP_HAS_KEYBOARD_FOCUS) {
    ret->vt = VT_BOOL;
    ret->boolVal = (win->a11y.focus_node_id != 0U) ? VARIANT_TRUE : VARIANT_FALSE;
  } else if (prop_id == KGY_UIA_PROP_VALUE_VALUE && active && active->value[0]) {
    BSTR b = kgy_utf8_to_bstr(active->value);
    if (b) {
      ret->vt = VT_BSTR;
      ret->bstrVal = b;
    }
  }
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_uia_get_host(KgyUiaProvider *self, void **out) {
  if (!out) return E_POINTER;
  *out = NULL;
  if (self->win && self->win->hwnd && g_kgy_uia_host_from_hwnd) {
    return g_kgy_uia_host_from_hwnd(self->win->hwnd, out);
  }
  return S_OK;
}

static const KgyUiaProviderVtbl g_kgy_uia_vtbl = {
  kgy_uia_qi,
  kgy_uia_addref,
  kgy_uia_release,
  kgy_uia_provider_opts,
  kgy_uia_get_pattern,
  kgy_uia_get_prop,
  kgy_uia_get_host
};

static KgyUiaProvider *kgy_uia_provider_create(KgyNativeWindow *win) {
  KgyUiaProvider *p = (KgyUiaProvider *)calloc(1, sizeof(KgyUiaProvider));
  if (!p) return NULL;
  p->lpVtbl = &g_kgy_uia_vtbl;
  p->ref_count = 1;
  p->win = win;
  return p;
}

int kgy_a11y_win32_handle_getobject(
  KgyNativeWindow *win,
  WPARAM wp,
  LPARAM lp,
  LRESULT *out_res
) {
  if (!win || !out_res) return 0;
  if (lp != KGY_UIA_ROOT_OBJECT_ID) return 0;
  kgy_probe_win32_uia();
  if (!g_kgy_uia_return_provider || !win->hwnd) return 0;
  if (!win->a11y.platform_provider) {
    win->a11y.platform_provider = kgy_uia_provider_create(win);
  }
  if (!win->a11y.platform_provider) return 0;
  win->a11y.provider_queries++;
  *out_res = g_kgy_uia_return_provider(win->hwnd, wp, lp, win->a11y.platform_provider);
  return 1;
}
#elif defined(__linux__)
#include <dlfcn.h>
static int g_kgy_linux_a11y_probed = 0;
static int32_t g_kgy_linux_accesskit = 0;

static void kgy_probe_linux_a11y(void) {
  if (g_kgy_linux_a11y_probed) return;
  g_kgy_linux_a11y_probed = 1;
  void *ak = dlopen("libaccesskit_c.so", RTLD_LAZY | RTLD_LOCAL);
  if (ak) {
    g_kgy_linux_accesskit = 1;
    dlclose(ak);
  }
}

static int32_t kgy_linux_atspi_clients_active(void) {
  const char *bus = getenv("AT_SPI_BUS_ADDRESS");
  if (bus && bus[0] != '\0') return 1;
  const char *enabled = getenv("ACCESSIBILITY_ENABLED");
  if (enabled && strcmp(enabled, "1") == 0) return 1;
  return 0;
}
#elif defined(__APPLE__)
#include <dlfcn.h>
static int g_kgy_macos_a11y_probed = 0;
static int32_t g_kgy_macos_accesskit = 0;

static void kgy_probe_macos_a11y(void) {
  if (g_kgy_macos_a11y_probed) return;
  g_kgy_macos_a11y_probed = 1;
  void *ak = dlopen("libaccesskit_c.dylib", RTLD_LAZY | RTLD_LOCAL);
  if (ak) {
    g_kgy_macos_accesskit = 1;
    dlclose(ak);
  }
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

static void kgy_copy_bytes_str(char *dst, size_t cap, const uint8_t *src, size_t len) {
  if (!dst || cap == 0) return;
  if (!src || len == 0) {
    dst[0] = '\0';
    return;
  }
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

static const KgyA11yNodeRecord *kgy_a11y_find_node(
  const KgyNativeWindow *win,
  uint32_t id
) {
  if (!win || id == 0U || !win->a11y.nodes) return NULL;
  for (int32_t i = 0; i < win->a11y.node_count; i++) {
    if (win->a11y.nodes[i].id == id) {
      return &win->a11y.nodes[i];
    }
  }
  return NULL;
}

static uint32_t kgy_read_u32_le(const uint8_t *p) {
  return (uint32_t)p[0] |
    ((uint32_t)p[1] << 8) |
    ((uint32_t)p[2] << 16) |
    ((uint32_t)p[3] << 24);
}

static uint16_t kgy_read_u16_le(const uint8_t *p) {
  return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
}

static float kgy_read_f32_le(const uint8_t *p) {
  uint32_t u = kgy_read_u32_le(p);
  float f = 0.0f;
  memcpy(&f, &u, sizeof(float));
  return f;
}

void kgy_a11y_init(KgyNativeWindow *win) {
  if (!win) return;
  memset(&win->a11y, 0, sizeof(win->a11y));
  win->a11y.initialized = 1;
  win->a11y.provider_ready = 1;
  if (win->headless) {
    kgy_copy_cstr(win->a11y.backend_name, sizeof(win->a11y.backend_name), "headless-a11y");
    win->a11y.active_clients = 0;
    return;
  }
#if defined(_WIN32)
  kgy_probe_win32_uia();
  win->a11y.accesskit_c_loaded = g_kgy_accesskit_dll ? 1 : 0;
  kgy_copy_cstr(
    win->a11y.backend_name,
    sizeof(win->a11y.backend_name),
    win->a11y.accesskit_c_loaded ? "win32-accesskit_c+uia" : "win32-uia-provider"
  );
  win->a11y.active_clients = kgy_win32_uia_clients_active();
  win->a11y.platform_provider = kgy_uia_provider_create(win);
#elif defined(__linux__)
  kgy_probe_linux_a11y();
  win->a11y.accesskit_c_loaded = g_kgy_linux_accesskit;
  kgy_copy_cstr(
    win->a11y.backend_name,
    sizeof(win->a11y.backend_name),
    win->a11y.accesskit_c_loaded ? "linux-accesskit_c+atspi" : "linux-atspi-provider"
  );
  win->a11y.active_clients = kgy_linux_atspi_clients_active();
#elif defined(__APPLE__)
  kgy_probe_macos_a11y();
  win->a11y.accesskit_c_loaded = g_kgy_macos_accesskit;
  kgy_copy_cstr(
    win->a11y.backend_name,
    sizeof(win->a11y.backend_name),
    win->a11y.accesskit_c_loaded ? "macos-accesskit_c+nsaccessibility" : "macos-nsaccessibility-provider"
  );
  win->a11y.active_clients = 0;
#else
  kgy_copy_cstr(win->a11y.backend_name, sizeof(win->a11y.backend_name), "generic-a11y-provider");
  win->a11y.active_clients = 0;
#endif
}

void kgy_a11y_shutdown(KgyNativeWindow *win) {
  if (!win) return;
#if defined(_WIN32)
  if (win->a11y.platform_provider) {
    KgyUiaProvider *p = (KgyUiaProvider *)win->a11y.platform_provider;
    p->win = NULL;
    p->lpVtbl->Release(p);
    win->a11y.platform_provider = NULL;
  }
#endif
  if (win->a11y.nodes) {
    free(win->a11y.nodes);
    win->a11y.nodes = NULL;
    win->a11y.node_count = 0;
    win->a11y.node_cap = 0;
  }
  if (win->a11y.last_update_json) {
    free(win->a11y.last_update_json);
    win->a11y.last_update_json = NULL;
    win->a11y.last_update_json_len = 0;
  }
  win->a11y.initialized = 0;
  win->a11y.provider_ready = 0;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_a11y_sync_nodes(
  KgyNativeWindow *win,
  moonbit_bytes_t packed_nodes,
  int32_t node_count,
  uint32_t root_node_id,
  uint32_t focus_node_id
) {
  if (!win) return 0;
  if (!win->a11y.initialized) kgy_a11y_init(win);
  if (node_count < 0) node_count = 0;
  if (node_count > win->a11y.node_cap) {
    int32_t next_cap = node_count < 32 ? 32 : node_count;
    KgyA11yNodeRecord *arr = (KgyA11yNodeRecord *)realloc(
      win->a11y.nodes,
      (size_t)next_cap * sizeof(KgyA11yNodeRecord)
    );
    if (!arr) return 0;
    win->a11y.nodes = arr;
    win->a11y.node_cap = next_cap;
  }
  const uint8_t *buf = (const uint8_t *)packed_nodes;
  int32_t buf_len = (int32_t)Moonbit_array_length(packed_nodes);
  int32_t off = 0;
  int32_t parsed = 0;
  while (parsed < node_count && off + 34 <= buf_len) {
    KgyA11yNodeRecord *rec = &win->a11y.nodes[parsed];
    memset(rec, 0, sizeof(*rec));
    rec->id = kgy_read_u32_le(buf + off); off += 4;
    rec->parent_id = kgy_read_u32_le(buf + off); off += 4;
    rec->x = kgy_read_f32_le(buf + off); off += 4;
    rec->y = kgy_read_f32_le(buf + off); off += 4;
    rec->width = kgy_read_f32_le(buf + off); off += 4;
    rec->height = kgy_read_f32_le(buf + off); off += 4;
    rec->state_bits = kgy_read_u32_le(buf + off); off += 4;
    uint16_t role_len = kgy_read_u16_le(buf + off); off += 2;
    uint16_t label_len = kgy_read_u16_le(buf + off); off += 2;
    uint16_t value_len = kgy_read_u16_le(buf + off); off += 2;
    if (off + (int32_t)role_len + (int32_t)label_len + (int32_t)value_len > buf_len) {
      break;
    }
    kgy_copy_bytes_str(rec->role, sizeof(rec->role), buf + off, role_len);
    off += (int32_t)role_len;
    kgy_copy_bytes_str(rec->label, sizeof(rec->label), buf + off, label_len);
    off += (int32_t)label_len;
    kgy_copy_bytes_str(rec->value, sizeof(rec->value), buf + off, value_len);
    off += (int32_t)value_len;
    parsed++;
  }
  win->a11y.node_count = parsed;
  win->a11y.root_node_id = root_node_id;
  win->a11y.focus_node_id = focus_node_id;
  win->a11y.synced_nodes = parsed;
  return parsed;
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
      if (win->a11y.platform_provider && g_kgy_uia_raise_event && win->a11y.active_clients) {
        g_kgy_uia_raise_event(win->a11y.platform_provider, KGY_UIA_EVT_FOCUS_CHANGED);
      }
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
int32_t kaguya_win_a11y_accesskit_available(KgyNativeWindow *win) {
  if (!win) return 0;
  return win->a11y.accesskit_c_loaded;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_a11y_provider_ready(KgyNativeWindow *win) {
  if (!win) return 0;
  return win->a11y.provider_ready;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_a11y_provider_queries(KgyNativeWindow *win) {
  if (!win) return 0;
  return win->a11y.provider_queries;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_win_a11y_focused_summary(KgyNativeWindow *win) {
  if (!win) return kgy_cstr_to_mbt_bytes("");
  win->a11y.provider_queries++;
  const KgyA11yNodeRecord *n = kgy_a11y_find_node(win, win->a11y.focus_node_id);
  if (!n) return kgy_cstr_to_mbt_bytes("");
  char buf[640];
  snprintf(
    buf,
    sizeof(buf),
    "#%u [%s] \"%s\" value=\"%s\"",
    (unsigned)n->id,
    n->role,
    n->label,
    n->value
  );
  return kgy_cstr_to_mbt_bytes(buf);
}

MOONBIT_FFI_EXPORT
uint32_t kaguya_win_a11y_hit_test(KgyNativeWindow *win, float x, float y) {
  if (!win || !win->a11y.nodes) return 0U;
  win->a11y.provider_queries++;
  /* Reverse traversal hits deepest/topmost matching node first. */
  for (int32_t i = win->a11y.node_count - 1; i >= 0; i--) {
    const KgyA11yNodeRecord *n = &win->a11y.nodes[i];
    if (n->width > 0.0f && n->height > 0.0f &&
        x >= n->x && x <= n->x + n->width &&
        y >= n->y && y <= n->y + n->height) {
      return n->id;
    }
  }
  return 0U;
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
