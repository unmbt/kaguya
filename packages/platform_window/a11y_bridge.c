#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#if !defined(_WIN32)
#include <dlfcn.h>
#endif
#include "moonbit.h"
#include "kaguya_window_internal.h"

/* ============================================================================
 * Runtime-loaded AccessKit C dynamic symbol table (zero forced link flags)
 * ========================================================================== */

typedef struct {
  int probed;
  int loaded;
  void *handle;
  void *(*node_new)(uint8_t role);
  void (*node_set_label)(void *node, const char *label);
  void (*node_set_value)(void *node, const char *value);
  void (*node_push_child)(void *node, uint64_t child_id);
  void *(*tree_new)(uint64_t root_id);
  void *(*tree_update_with_capacity_and_focus)(size_t cap, uint64_t focus_id);
  void (*tree_update_set_tree)(void *update, void *tree);
  void (*tree_update_push_node)(void *update, uint64_t id, void *node);
  void (*tree_update_free)(void *update);
} KgyAccessKitApi;

static KgyAccessKitApi g_kgy_accesskit = { 0 };

static void kgy_probe_accesskit_c(void) {
  if (g_kgy_accesskit.probed) return;
  g_kgy_accesskit.probed = 1;
#if defined(_WIN32)
  HMODULE h = LoadLibraryA("accesskit_c.dll");
  if (!h) return;
  g_kgy_accesskit.handle = (void *)h;
  *(void **)(&g_kgy_accesskit.node_new) = (void *)GetProcAddress(h, "accesskit_node_new");
  *(void **)(&g_kgy_accesskit.node_set_label) = (void *)GetProcAddress(h, "accesskit_node_set_label");
  *(void **)(&g_kgy_accesskit.node_set_value) = (void *)GetProcAddress(h, "accesskit_node_set_value");
  *(void **)(&g_kgy_accesskit.node_push_child) = (void *)GetProcAddress(h, "accesskit_node_push_child");
  *(void **)(&g_kgy_accesskit.tree_new) = (void *)GetProcAddress(h, "accesskit_tree_new");
  *(void **)(&g_kgy_accesskit.tree_update_with_capacity_and_focus) =
    (void *)GetProcAddress(h, "accesskit_tree_update_with_capacity_and_focus");
  *(void **)(&g_kgy_accesskit.tree_update_set_tree) =
    (void *)GetProcAddress(h, "accesskit_tree_update_set_tree");
  *(void **)(&g_kgy_accesskit.tree_update_push_node) =
    (void *)GetProcAddress(h, "accesskit_tree_update_push_node");
  *(void **)(&g_kgy_accesskit.tree_update_free) =
    (void *)GetProcAddress(h, "accesskit_tree_update_free");
  if (g_kgy_accesskit.node_new && g_kgy_accesskit.tree_new &&
      g_kgy_accesskit.tree_update_with_capacity_and_focus &&
      g_kgy_accesskit.tree_update_push_node) {
    g_kgy_accesskit.loaded = 1;
  } else {
    FreeLibrary(h);
    g_kgy_accesskit.handle = NULL;
  }
#elif defined(__linux__) || defined(__APPLE__)
#if defined(__APPLE__)
  const char *lib_name = "libaccesskit_c.dylib";
#else
  const char *lib_name = "libaccesskit_c.so";
#endif
  void *h = dlopen(lib_name, RTLD_LAZY | RTLD_LOCAL);
  if (!h) return;
  g_kgy_accesskit.handle = h;
  *(void **)(&g_kgy_accesskit.node_new) = dlsym(h, "accesskit_node_new");
  *(void **)(&g_kgy_accesskit.node_set_label) = dlsym(h, "accesskit_node_set_label");
  *(void **)(&g_kgy_accesskit.node_set_value) = dlsym(h, "accesskit_node_set_value");
  *(void **)(&g_kgy_accesskit.node_push_child) = dlsym(h, "accesskit_node_push_child");
  *(void **)(&g_kgy_accesskit.tree_new) = dlsym(h, "accesskit_tree_new");
  *(void **)(&g_kgy_accesskit.tree_update_with_capacity_and_focus) =
    dlsym(h, "accesskit_tree_update_with_capacity_and_focus");
  *(void **)(&g_kgy_accesskit.tree_update_set_tree) =
    dlsym(h, "accesskit_tree_update_set_tree");
  *(void **)(&g_kgy_accesskit.tree_update_push_node) =
    dlsym(h, "accesskit_tree_update_push_node");
  *(void **)(&g_kgy_accesskit.tree_update_free) =
    dlsym(h, "accesskit_tree_update_free");
  if (g_kgy_accesskit.node_new && g_kgy_accesskit.tree_new &&
      g_kgy_accesskit.tree_update_with_capacity_and_focus &&
      g_kgy_accesskit.tree_update_push_node) {
    g_kgy_accesskit.loaded = 1;
  } else {
    dlclose(h);
    g_kgy_accesskit.handle = NULL;
  }
#endif
}

/* ============================================================================
 * Thread-safe OS A11y action loopback queue (zero MoonBit heap touches!)
 * ========================================================================== */

static void kgy_a11y_lock_init(KgyA11yState *a11y) {
  if (!a11y || a11y->aq_lock_ready) return;
#if defined(_WIN32)
  InitializeCriticalSection(&a11y->aq_lock);
#else
  pthread_mutex_init(&a11y->aq_lock, NULL);
#endif
  a11y->aq_lock_ready = 1;
}

static void kgy_a11y_lock(KgyA11yState *a11y) {
  if (!a11y || !a11y->aq_lock_ready) return;
#if defined(_WIN32)
  EnterCriticalSection(&a11y->aq_lock);
#else
  pthread_mutex_lock(&a11y->aq_lock);
#endif
}

static void kgy_a11y_unlock(KgyA11yState *a11y) {
  if (!a11y || !a11y->aq_lock_ready) return;
#if defined(_WIN32)
  LeaveCriticalSection(&a11y->aq_lock);
#else
  pthread_mutex_unlock(&a11y->aq_lock);
#endif
}

static void kgy_a11y_lock_destroy(KgyA11yState *a11y) {
  if (!a11y || !a11y->aq_lock_ready) return;
  kgy_a11y_lock(a11y);
  for (int32_t i = 0; i < KGY_A11Y_ACTION_QUEUE_CAP; i++) {
    if (a11y->action_queue[i].value) {
      free(a11y->action_queue[i].value);
      a11y->action_queue[i].value = NULL;
      a11y->action_queue[i].value_len = 0;
    }
  }
  a11y->aq_head = 0;
  a11y->aq_tail = 0;
  a11y->aq_count = 0;
  kgy_a11y_unlock(a11y);
#if defined(_WIN32)
  DeleteCriticalSection(&a11y->aq_lock);
#else
  pthread_mutex_destroy(&a11y->aq_lock);
#endif
  a11y->aq_lock_ready = 0;
}

void kgy_a11y_enqueue_action(
  KgyNativeWindow *win,
  uint32_t node_id,
  int32_t action_kind,
  const char *value_utf8,
  int32_t value_len
) {
  if (!win || action_kind == KGY_A11Y_ACT_NONE) return;
  if (!win->a11y.initialized) kgy_a11y_init(win);
  kgy_a11y_lock(&win->a11y);
  if (win->a11y.aq_count < KGY_A11Y_ACTION_QUEUE_CAP) {
    KgyA11yQueuedAction *slot = &win->a11y.action_queue[win->a11y.aq_tail];
    if (slot->value) {
      free(slot->value);
      slot->value = NULL;
      slot->value_len = 0;
    }
    slot->node_id = node_id;
    slot->action_kind = action_kind;
    if (value_utf8 && value_len > 0) {
      char *cp = (char *)malloc((size_t)value_len + 1);
      if (cp) {
        memcpy(cp, value_utf8, (size_t)value_len);
        cp[value_len] = '\0';
        slot->value = cp;
        slot->value_len = value_len;
      }
    }
    win->a11y.aq_tail = (win->a11y.aq_tail + 1) % KGY_A11Y_ACTION_QUEUE_CAP;
    win->a11y.aq_count++;
  }
  kgy_a11y_unlock(&win->a11y);
  kgy_win_wake_internal(win);
}

static const KgyA11yNodeRecord *kgy_a11y_find_node(
  const KgyNativeWindow *win,
  uint32_t id
);

const KgyA11yNodeRecord *kgy_a11y_find_node_pub(
  const KgyNativeWindow *win,
  uint32_t id
) {
  return kgy_a11y_find_node(win, id);
}

#if defined(_WIN32)
#include <objbase.h>

/* Full UI Automation COM constants & interfaces (zero uiautomationcore.lib link dependency):
 * - IRawElementProviderSimple
 * - IRawElementProviderFragment
 * - IRawElementProviderFragmentRoot
 * - IInvokeProvider (10000)
 * - IValueProvider  (10002)
 */
#define KGY_UIA_ROOT_OBJECT_ID ((LPARAM)-25)
#define KGY_UIA_PROVIDER_SERVER_SIDE 0x00000002L
#define KGY_UIA_PATTERN_INVOKE 10000
#define KGY_UIA_PATTERN_VALUE 10002
#define KGY_UIA_PROP_CONTROL_TYPE 30003
#define KGY_UIA_PROP_NAME 30005
#define KGY_UIA_PROP_HAS_KEYBOARD_FOCUS 30008
#define KGY_UIA_PROP_IS_KEYBOARD_FOCUSABLE 30009
#define KGY_UIA_PROP_IS_ENABLED 30010
#define KGY_UIA_PROP_VALUE_VALUE 30045
#define KGY_UIA_EVT_FOCUS_CHANGED 20005

#define KGY_UIA_NAV_PARENT 0
#define KGY_UIA_NAV_NEXT_SIBLING 1
#define KGY_UIA_NAV_PREV_SIBLING 2
#define KGY_UIA_NAV_FIRST_CHILD 3
#define KGY_UIA_NAV_LAST_CHILD 4

static const GUID KGY_IID_IUnknown =
  { 0x00000000, 0x0000, 0x0000, { 0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x46 } };
static const GUID KGY_IID_IRawElementProviderSimple =
  { 0xD6DD68D1, 0x86FD, 0x4332, { 0x86, 0x66, 0x9A, 0xBE, 0xDE, 0xA2, 0xD2, 0x4C } };
static const GUID KGY_IID_IRawElementProviderFragment =
  { 0xF7063DA8, 0x8359, 0x439C, { 0x92, 0x97, 0xBB, 0xC5, 0x29, 0x9A, 0x7D, 0x87 } };
static const GUID KGY_IID_IRawElementProviderFragmentRoot =
  { 0x620CE2A5, 0xAB8F, 0x40A9, { 0x86, 0xCB, 0xDE, 0x3C, 0x75, 0x59, 0x9B, 0x58 } };
static const GUID KGY_IID_IInvokeProvider =
  { 0x54FCB24B, 0xE18E, 0x4699, { 0x8A, 0x25, 0xEA, 0x75, 0x0E, 0xA9, 0xF4, 0x94 } };
static const GUID KGY_IID_IValueProvider =
  { 0xC7935180, 0x6FB3, 0x4201, { 0xB1, 0x74, 0x7D, 0xF7, 0x3A, 0xDB, 0xD7, 0x48 } };

typedef struct {
  double left;
  double top;
  double width;
  double height;
} KgyUiaRect;

typedef BOOL(WINAPI *KgyUiaClientsAreListeningFn)(void);
typedef LRESULT(WINAPI *KgyUiaReturnRawElementProviderFn)(HWND, WPARAM, LPARAM, void *);
typedef HRESULT(WINAPI *KgyUiaHostProviderFromHwndFn)(HWND, void **);
typedef HRESULT(WINAPI *KgyUiaRaiseAutomationEventFn)(void *, int);
typedef BSTR(WINAPI *KgySysAllocStringFn)(const OLECHAR *);
typedef SAFEARRAY *(WINAPI *KgySafeArrayCreateVectorFn)(VARTYPE, LONG, ULONG);
typedef HRESULT(WINAPI *KgySafeArrayPutElementFn)(SAFEARRAY *, LONG *, void *);

static HMODULE g_kgy_uia_dll = NULL;
static HMODULE g_kgy_oleaut32_dll = NULL;
static KgyUiaClientsAreListeningFn g_kgy_uia_listening = NULL;
static KgyUiaReturnRawElementProviderFn g_kgy_uia_return_provider = NULL;
static KgyUiaHostProviderFromHwndFn g_kgy_uia_host_from_hwnd = NULL;
static KgyUiaRaiseAutomationEventFn g_kgy_uia_raise_event = NULL;
static KgySysAllocStringFn g_kgy_sys_alloc_string = NULL;
static KgySafeArrayCreateVectorFn g_kgy_sa_create_vec = NULL;
static KgySafeArrayPutElementFn g_kgy_sa_put_elem = NULL;
static int g_kgy_uia_probed = 0;

static void kgy_probe_win32_uia(void) {
  if (g_kgy_uia_probed) return;
  g_kgy_uia_probed = 1;
  kgy_probe_accesskit_c();
  g_kgy_oleaut32_dll = LoadLibraryA("oleaut32.dll");
  if (g_kgy_oleaut32_dll) {
    g_kgy_sys_alloc_string = (KgySysAllocStringFn)(void *)GetProcAddress(
      g_kgy_oleaut32_dll,
      "SysAllocString"
    );
    g_kgy_sa_create_vec = (KgySafeArrayCreateVectorFn)(void *)GetProcAddress(
      g_kgy_oleaut32_dll,
      "SafeArrayCreateVector"
    );
    g_kgy_sa_put_elem = (KgySafeArrayPutElementFn)(void *)GetProcAddress(
      g_kgy_oleaut32_dll,
      "SafeArrayPutElement"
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

/* Multi-interface COM object exposing Simple + Fragment + FragmentRoot + Invoke + Value. */
typedef struct KgyUiaProvider KgyUiaProvider;

typedef struct {
  HRESULT(STDMETHODCALLTYPE *QueryInterface)(void *, REFIID, void **);
  ULONG(STDMETHODCALLTYPE *AddRef)(void *);
  ULONG(STDMETHODCALLTYPE *Release)(void *);
  HRESULT(STDMETHODCALLTYPE *get_ProviderOptions)(void *, int *);
  HRESULT(STDMETHODCALLTYPE *GetPatternProvider)(void *, int, IUnknown **);
  HRESULT(STDMETHODCALLTYPE *GetPropertyValue)(void *, int, VARIANT *);
  HRESULT(STDMETHODCALLTYPE *get_HostRawElementProvider)(void *, void **);
} KgyUiaSimpleVtbl;

typedef struct {
  HRESULT(STDMETHODCALLTYPE *QueryInterface)(void *, REFIID, void **);
  ULONG(STDMETHODCALLTYPE *AddRef)(void *);
  ULONG(STDMETHODCALLTYPE *Release)(void *);
  HRESULT(STDMETHODCALLTYPE *Navigate)(void *, int, void **);
  HRESULT(STDMETHODCALLTYPE *GetRuntimeId)(void *, SAFEARRAY **);
  HRESULT(STDMETHODCALLTYPE *get_BoundingRectangle)(void *, KgyUiaRect *);
  HRESULT(STDMETHODCALLTYPE *GetEmbeddedFragmentRoots)(void *, SAFEARRAY **);
  HRESULT(STDMETHODCALLTYPE *SetFocus)(void *);
  HRESULT(STDMETHODCALLTYPE *get_FragmentRoot)(void *, void **);
} KgyUiaFragmentVtbl;

typedef struct {
  HRESULT(STDMETHODCALLTYPE *QueryInterface)(void *, REFIID, void **);
  ULONG(STDMETHODCALLTYPE *AddRef)(void *);
  ULONG(STDMETHODCALLTYPE *Release)(void *);
  HRESULT(STDMETHODCALLTYPE *ElementProviderFromPoint)(void *, double, double, void **);
  HRESULT(STDMETHODCALLTYPE *GetFocus)(void *, void **);
} KgyUiaFragmentRootVtbl;

typedef struct {
  HRESULT(STDMETHODCALLTYPE *QueryInterface)(void *, REFIID, void **);
  ULONG(STDMETHODCALLTYPE *AddRef)(void *);
  ULONG(STDMETHODCALLTYPE *Release)(void *);
  HRESULT(STDMETHODCALLTYPE *Invoke)(void *);
} KgyUiaInvokeVtbl;

typedef struct {
  HRESULT(STDMETHODCALLTYPE *QueryInterface)(void *, REFIID, void **);
  ULONG(STDMETHODCALLTYPE *AddRef)(void *);
  ULONG(STDMETHODCALLTYPE *Release)(void *);
  HRESULT(STDMETHODCALLTYPE *SetValue)(void *, LPCWSTR);
  HRESULT(STDMETHODCALLTYPE *get_Value)(void *, BSTR *);
  HRESULT(STDMETHODCALLTYPE *get_IsReadOnly)(void *, BOOL *);
} KgyUiaValueVtbl;

struct KgyUiaProvider {
  const KgyUiaSimpleVtbl *simple_vtbl;
  const KgyUiaFragmentVtbl *frag_vtbl;
  const KgyUiaFragmentRootVtbl *root_vtbl;
  const KgyUiaInvokeVtbl *invoke_vtbl;
  const KgyUiaValueVtbl *value_vtbl;
  LONG ref_count;
  KgyNativeWindow *win;
  uint32_t node_id; /* 0 means root window provider */
};

static KgyUiaProvider *kgy_uia_from_simple(void *p) { return (KgyUiaProvider *)p; }
static KgyUiaProvider *kgy_uia_from_frag(void *p) {
  return (KgyUiaProvider *)((uint8_t *)p - offsetof(KgyUiaProvider, frag_vtbl));
}
static KgyUiaProvider *kgy_uia_from_root(void *p) {
  return (KgyUiaProvider *)((uint8_t *)p - offsetof(KgyUiaProvider, root_vtbl));
}
static KgyUiaProvider *kgy_uia_from_invoke(void *p) {
  return (KgyUiaProvider *)((uint8_t *)p - offsetof(KgyUiaProvider, invoke_vtbl));
}
static KgyUiaProvider *kgy_uia_from_value(void *p) {
  return (KgyUiaProvider *)((uint8_t *)p - offsetof(KgyUiaProvider, value_vtbl));
}

static KgyUiaProvider *kgy_uia_provider_create_node(KgyNativeWindow *win, uint32_t node_id);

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

static uint32_t kgy_uia_effective_node_id(const KgyUiaProvider *self) {
  if (!self || !self->win) return 0U;
  return self->node_id != 0U ? self->node_id : self->win->a11y.root_node_id;
}

static int kgy_uia_is_root(const KgyUiaProvider *self) {
  if (!self || !self->win) return 1;
  return self->node_id == 0U || self->node_id == self->win->a11y.root_node_id;
}

static HRESULT kgy_uia_qi_impl(KgyUiaProvider *self, REFIID riid, void **ppv) {
  if (!ppv) return E_POINTER;
  *ppv = NULL;
  if (memcmp(riid, &KGY_IID_IUnknown, sizeof(GUID)) == 0 ||
      memcmp(riid, &KGY_IID_IRawElementProviderSimple, sizeof(GUID)) == 0) {
    *ppv = &self->simple_vtbl;
    InterlockedIncrement(&self->ref_count);
    return S_OK;
  }
  if (memcmp(riid, &KGY_IID_IRawElementProviderFragment, sizeof(GUID)) == 0) {
    *ppv = &self->frag_vtbl;
    InterlockedIncrement(&self->ref_count);
    return S_OK;
  }
  if (kgy_uia_is_root(self) &&
      memcmp(riid, &KGY_IID_IRawElementProviderFragmentRoot, sizeof(GUID)) == 0) {
    *ppv = &self->root_vtbl;
    InterlockedIncrement(&self->ref_count);
    return S_OK;
  }
  if (memcmp(riid, &KGY_IID_IInvokeProvider, sizeof(GUID)) == 0) {
    *ppv = &self->invoke_vtbl;
    InterlockedIncrement(&self->ref_count);
    return S_OK;
  }
  if (memcmp(riid, &KGY_IID_IValueProvider, sizeof(GUID)) == 0) {
    *ppv = &self->value_vtbl;
    InterlockedIncrement(&self->ref_count);
    return S_OK;
  }
  return E_NOINTERFACE;
}

static ULONG kgy_uia_addref_impl(KgyUiaProvider *self) {
  return (ULONG)InterlockedIncrement(&self->ref_count);
}

static ULONG kgy_uia_release_impl(KgyUiaProvider *self) {
  LONG r = InterlockedDecrement(&self->ref_count);
  if (r <= 0) {
    free(self);
    return 0;
  }
  return (ULONG)r;
}

/* Simple interface thunks */
static HRESULT STDMETHODCALLTYPE kgy_s_qi(void *p, REFIID r, void **o) { return kgy_uia_qi_impl(kgy_uia_from_simple(p), r, o); }
static ULONG STDMETHODCALLTYPE kgy_s_ar(void *p) { return kgy_uia_addref_impl(kgy_uia_from_simple(p)); }
static ULONG STDMETHODCALLTYPE kgy_s_rl(void *p) { return kgy_uia_release_impl(kgy_uia_from_simple(p)); }

static HRESULT STDMETHODCALLTYPE kgy_s_opts(void *p, int *opts) {
  (void)p;
  if (!opts) return E_POINTER;
  *opts = KGY_UIA_PROVIDER_SERVER_SIDE;
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_s_pattern(void *p, int pattern_id, IUnknown **out) {
  if (!out) return E_POINTER;
  *out = NULL;
  KgyUiaProvider *self = kgy_uia_from_simple(p);
  if (!self->win) return S_OK;
  const KgyA11yNodeRecord *n = kgy_a11y_find_node(self->win, kgy_uia_effective_node_id(self));
  if (!n) return S_OK;
  if (pattern_id == KGY_UIA_PATTERN_INVOKE &&
      (strcmp(n->role, "Button") == 0 || strcmp(n->role, "CheckBox") == 0 ||
       strcmp(n->role, "Switch") == 0 || strcmp(n->role, "Tab") == 0 ||
       strcmp(n->role, "MenuItem") == 0 || strcmp(n->role, "RadioButton") == 0)) {
    *out = (IUnknown *)&self->invoke_vtbl;
    kgy_uia_addref_impl(self);
  } else if (pattern_id == KGY_UIA_PATTERN_VALUE &&
      (strcmp(n->role, "TextInput") == 0 || strcmp(n->role, "MultilineTextInput") == 0 ||
       strcmp(n->role, "Slider") == 0 || strcmp(n->role, "ComboBox") == 0)) {
    *out = (IUnknown *)&self->value_vtbl;
    kgy_uia_addref_impl(self);
  }
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_s_prop(void *p, int prop_id, VARIANT *ret) {
  if (!ret) return E_POINTER;
  memset(ret, 0, sizeof(*ret));
  ret->vt = VT_EMPTY;
  KgyUiaProvider *self = kgy_uia_from_simple(p);
  KgyNativeWindow *win = self->win;
  if (!win) return S_OK;
  win->a11y.provider_queries++;
  uint32_t nid = kgy_uia_effective_node_id(self);
  const KgyA11yNodeRecord *node = kgy_a11y_find_node(win, nid);
  if (prop_id == KGY_UIA_PROP_NAME) {
    const char *label = (node && node->label[0]) ? node->label : "Kaguya Window";
    BSTR b = kgy_utf8_to_bstr(label);
    if (b) { ret->vt = VT_BSTR; ret->bstrVal = b; }
  } else if (prop_id == KGY_UIA_PROP_CONTROL_TYPE) {
    ret->vt = VT_I4;
    ret->lVal = node ? kgy_role_to_uia_control_type(node->role) : 50032;
  } else if (prop_id == KGY_UIA_PROP_IS_KEYBOARD_FOCUSABLE) {
    ret->vt = VT_BOOL;
    ret->boolVal = VARIANT_TRUE;
  } else if (prop_id == KGY_UIA_PROP_IS_ENABLED) {
    int disabled = node ? ((node->state_bits & 4U) != 0U) : 0;
    ret->vt = VT_BOOL;
    ret->boolVal = disabled ? VARIANT_FALSE : VARIANT_TRUE;
  } else if (prop_id == KGY_UIA_PROP_HAS_KEYBOARD_FOCUS) {
    ret->vt = VT_BOOL;
    ret->boolVal = (win->a11y.focus_node_id != 0U && win->a11y.focus_node_id == nid)
      ? VARIANT_TRUE : VARIANT_FALSE;
  } else if (prop_id == KGY_UIA_PROP_VALUE_VALUE && node && node->value[0]) {
    BSTR b = kgy_utf8_to_bstr(node->value);
    if (b) { ret->vt = VT_BSTR; ret->bstrVal = b; }
  }
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_s_host(void *p, void **out) {
  if (!out) return E_POINTER;
  *out = NULL;
  KgyUiaProvider *self = kgy_uia_from_simple(p);
  if (kgy_uia_is_root(self) && self->win && self->win->hwnd && g_kgy_uia_host_from_hwnd) {
    return g_kgy_uia_host_from_hwnd(self->win->hwnd, out);
  }
  return S_OK;
}

/* Fragment interface thunks */
static HRESULT STDMETHODCALLTYPE kgy_f_qi(void *p, REFIID r, void **o) { return kgy_uia_qi_impl(kgy_uia_from_frag(p), r, o); }
static ULONG STDMETHODCALLTYPE kgy_f_ar(void *p) { return kgy_uia_addref_impl(kgy_uia_from_frag(p)); }
static ULONG STDMETHODCALLTYPE kgy_f_rl(void *p) { return kgy_uia_release_impl(kgy_uia_from_frag(p)); }

static HRESULT STDMETHODCALLTYPE kgy_f_navigate(void *p, int dir, void **ret) {
  if (!ret) return E_POINTER;
  *ret = NULL;
  KgyUiaProvider *self = kgy_uia_from_frag(p);
  KgyNativeWindow *win = self->win;
  if (!win || !win->a11y.nodes) return S_OK;
  win->a11y.provider_queries++;
  uint32_t cur_id = kgy_uia_effective_node_id(self);
  const KgyA11yNodeRecord *cur = kgy_a11y_find_node(win, cur_id);
  if (!cur) return S_OK;
  uint32_t target_id = 0U;
  if (dir == KGY_UIA_NAV_PARENT) {
    if (!kgy_uia_is_root(self) && cur->parent_id != 0U) {
      target_id = cur->parent_id;
    }
  } else if (dir == KGY_UIA_NAV_FIRST_CHILD) {
    for (int32_t i = 0; i < win->a11y.node_count; i++) {
      if (win->a11y.nodes[i].parent_id == cur_id && win->a11y.nodes[i].id != cur_id) {
        target_id = win->a11y.nodes[i].id;
        break;
      }
    }
  } else if (dir == KGY_UIA_NAV_LAST_CHILD) {
    for (int32_t i = win->a11y.node_count - 1; i >= 0; i--) {
      if (win->a11y.nodes[i].parent_id == cur_id && win->a11y.nodes[i].id != cur_id) {
        target_id = win->a11y.nodes[i].id;
        break;
      }
    }
  } else if (dir == KGY_UIA_NAV_NEXT_SIBLING || dir == KGY_UIA_NAV_PREV_SIBLING) {
    if (!kgy_uia_is_root(self) && cur->parent_id != 0U) {
      int32_t my_idx = -1;
      for (int32_t i = 0; i < win->a11y.node_count; i++) {
        if (win->a11y.nodes[i].id == cur_id) { my_idx = i; break; }
      }
      if (my_idx >= 0) {
        if (dir == KGY_UIA_NAV_NEXT_SIBLING) {
          for (int32_t i = my_idx + 1; i < win->a11y.node_count; i++) {
            if (win->a11y.nodes[i].parent_id == cur->parent_id) {
              target_id = win->a11y.nodes[i].id;
              break;
            }
          }
        } else {
          for (int32_t i = my_idx - 1; i >= 0; i--) {
            if (win->a11y.nodes[i].parent_id == cur->parent_id) {
              target_id = win->a11y.nodes[i].id;
              break;
            }
          }
        }
      }
    }
  }
  if (target_id != 0U) {
    KgyUiaProvider *child = kgy_uia_provider_create_node(win, target_id);
    if (child) *ret = &child->frag_vtbl;
  }
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_f_runtime_id(void *p, SAFEARRAY **ret) {
  if (!ret) return E_POINTER;
  *ret = NULL;
  KgyUiaProvider *self = kgy_uia_from_frag(p);
  if (!g_kgy_sa_create_vec || !g_kgy_sa_put_elem) return S_OK;
  SAFEARRAY *sa = g_kgy_sa_create_vec(VT_I4, 0, 2);
  if (!sa) return E_OUTOFMEMORY;
  int32_t v0 = 42; /* UiaAppendRuntimeId */
  int32_t v1 = (int32_t)kgy_uia_effective_node_id(self);
  LONG i0 = 0, i1 = 1;
  g_kgy_sa_put_elem(sa, &i0, &v0);
  g_kgy_sa_put_elem(sa, &i1, &v1);
  *ret = sa;
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_f_bounds(void *p, KgyUiaRect *ret) {
  if (!ret) return E_POINTER;
  memset(ret, 0, sizeof(*ret));
  KgyUiaProvider *self = kgy_uia_from_frag(p);
  KgyNativeWindow *win = self->win;
  if (!win) return S_OK;
  const KgyA11yNodeRecord *n = kgy_a11y_find_node(win, kgy_uia_effective_node_id(self));
  if (!n) return S_OK;
  float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
  POINT pt;
  pt.x = (LONG)(n->x * sc);
  pt.y = (LONG)(n->y * sc);
  if (win->hwnd) ClientToScreen(win->hwnd, &pt);
  ret->left = (double)pt.x;
  ret->top = (double)pt.y;
  ret->width = (double)(n->width * sc);
  ret->height = (double)(n->height * sc);
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_f_embedded(void *p, SAFEARRAY **ret) {
  (void)p;
  if (!ret) return E_POINTER;
  *ret = NULL;
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_f_set_focus(void *p) {
  KgyUiaProvider *self = kgy_uia_from_frag(p);
  if (self->win) {
    kgy_a11y_enqueue_action(self->win, kgy_uia_effective_node_id(self), KGY_A11Y_ACT_FOCUS, NULL, 0);
  }
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_f_frag_root(void *p, void **ret) {
  if (!ret) return E_POINTER;
  *ret = NULL;
  KgyUiaProvider *self = kgy_uia_from_frag(p);
  if (self->win && self->win->a11y.platform_provider) {
    KgyUiaProvider *root = (KgyUiaProvider *)self->win->a11y.platform_provider;
    kgy_uia_addref_impl(root);
    *ret = &root->root_vtbl;
  }
  return S_OK;
}

/* FragmentRoot interface thunks */
static HRESULT STDMETHODCALLTYPE kgy_r_qi(void *p, REFIID r, void **o) { return kgy_uia_qi_impl(kgy_uia_from_root(p), r, o); }
static ULONG STDMETHODCALLTYPE kgy_r_ar(void *p) { return kgy_uia_addref_impl(kgy_uia_from_root(p)); }
static ULONG STDMETHODCALLTYPE kgy_r_rl(void *p) { return kgy_uia_release_impl(kgy_uia_from_root(p)); }

static HRESULT STDMETHODCALLTYPE kgy_r_from_point(void *p, double sx, double sy, void **ret) {
  if (!ret) return E_POINTER;
  *ret = NULL;
  KgyUiaProvider *self = kgy_uia_from_root(p);
  KgyNativeWindow *win = self->win;
  if (!win || !win->a11y.nodes) return S_OK;
  win->a11y.provider_queries++;
  POINT pt = { (LONG)sx, (LONG)sy };
  if (win->hwnd) ScreenToClient(win->hwnd, &pt);
  float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
  float lx = (float)pt.x / sc;
  float ly = (float)pt.y / sc;
  for (int32_t i = win->a11y.node_count - 1; i >= 0; i--) {
    const KgyA11yNodeRecord *n = &win->a11y.nodes[i];
    if (n->width > 0.0f && n->height > 0.0f &&
        lx >= n->x && lx <= n->x + n->width &&
        ly >= n->y && ly <= n->y + n->height) {
      KgyUiaProvider *hit = kgy_uia_provider_create_node(win, n->id);
      if (hit) *ret = &hit->frag_vtbl;
      return S_OK;
    }
  }
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_r_get_focus(void *p, void **ret) {
  if (!ret) return E_POINTER;
  *ret = NULL;
  KgyUiaProvider *self = kgy_uia_from_root(p);
  KgyNativeWindow *win = self->win;
  if (!win || win->a11y.focus_node_id == 0U) return S_OK;
  win->a11y.provider_queries++;
  KgyUiaProvider *foc = kgy_uia_provider_create_node(win, win->a11y.focus_node_id);
  if (foc) *ret = &foc->frag_vtbl;
  return S_OK;
}

/* InvokeProvider thunks */
static HRESULT STDMETHODCALLTYPE kgy_i_qi(void *p, REFIID r, void **o) { return kgy_uia_qi_impl(kgy_uia_from_invoke(p), r, o); }
static ULONG STDMETHODCALLTYPE kgy_i_ar(void *p) { return kgy_uia_addref_impl(kgy_uia_from_invoke(p)); }
static ULONG STDMETHODCALLTYPE kgy_i_rl(void *p) { return kgy_uia_release_impl(kgy_uia_from_invoke(p)); }

static HRESULT STDMETHODCALLTYPE kgy_i_invoke(void *p) {
  KgyUiaProvider *self = kgy_uia_from_invoke(p);
  if (self->win) {
    kgy_a11y_enqueue_action(self->win, kgy_uia_effective_node_id(self), KGY_A11Y_ACT_CLICK, NULL, 0);
  }
  return S_OK;
}

/* ValueProvider thunks */
static HRESULT STDMETHODCALLTYPE kgy_v_qi(void *p, REFIID r, void **o) { return kgy_uia_qi_impl(kgy_uia_from_value(p), r, o); }
static ULONG STDMETHODCALLTYPE kgy_v_ar(void *p) { return kgy_uia_addref_impl(kgy_uia_from_value(p)); }
static ULONG STDMETHODCALLTYPE kgy_v_rl(void *p) { return kgy_uia_release_impl(kgy_uia_from_value(p)); }

static HRESULT STDMETHODCALLTYPE kgy_v_set_value(void *p, LPCWSTR wval) {
  KgyUiaProvider *self = kgy_uia_from_value(p);
  if (!self->win) return S_OK;
  if (!wval) {
    kgy_a11y_enqueue_action(self->win, kgy_uia_effective_node_id(self), KGY_A11Y_ACT_SET_VALUE, "", 0);
    return S_OK;
  }
  int ulen = WideCharToMultiByte(CP_UTF8, 0, wval, -1, NULL, 0, NULL, NULL);
  if (ulen > 1) {
    char *ubuf = (char *)malloc((size_t)ulen);
    if (ubuf) {
      WideCharToMultiByte(CP_UTF8, 0, wval, -1, ubuf, ulen, NULL, NULL);
      kgy_a11y_enqueue_action(self->win, kgy_uia_effective_node_id(self), KGY_A11Y_ACT_SET_VALUE, ubuf, ulen - 1);
      free(ubuf);
    }
  } else {
    kgy_a11y_enqueue_action(self->win, kgy_uia_effective_node_id(self), KGY_A11Y_ACT_SET_VALUE, "", 0);
  }
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_v_get_value(void *p, BSTR *ret) {
  if (!ret) return E_POINTER;
  *ret = NULL;
  KgyUiaProvider *self = kgy_uia_from_value(p);
  if (!self->win) return S_OK;
  const KgyA11yNodeRecord *n = kgy_a11y_find_node(self->win, kgy_uia_effective_node_id(self));
  *ret = kgy_utf8_to_bstr(n ? n->value : "");
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_v_is_readonly(void *p, BOOL *ret) {
  if (!ret) return E_POINTER;
  KgyUiaProvider *self = kgy_uia_from_value(p);
  const KgyA11yNodeRecord *n = self->win
    ? kgy_a11y_find_node(self->win, kgy_uia_effective_node_id(self)) : NULL;
  /* A11Y_STATE_READONLY = 8, A11Y_STATE_DISABLED = 4 */
  *ret = (n && (n->state_bits & (4U | 8U)) != 0U) ? TRUE : FALSE;
  return S_OK;
}

static const KgyUiaSimpleVtbl g_kgy_uia_simple_vtbl = {
  kgy_s_qi, kgy_s_ar, kgy_s_rl, kgy_s_opts, kgy_s_pattern, kgy_s_prop, kgy_s_host
};
static const KgyUiaFragmentVtbl g_kgy_uia_frag_vtbl = {
  kgy_f_qi, kgy_f_ar, kgy_f_rl, kgy_f_navigate, kgy_f_runtime_id, kgy_f_bounds,
  kgy_f_embedded, kgy_f_set_focus, kgy_f_frag_root
};
static const KgyUiaFragmentRootVtbl g_kgy_uia_root_vtbl = {
  kgy_r_qi, kgy_r_ar, kgy_r_rl, kgy_r_from_point, kgy_r_get_focus
};
static const KgyUiaInvokeVtbl g_kgy_uia_invoke_vtbl = {
  kgy_i_qi, kgy_i_ar, kgy_i_rl, kgy_i_invoke
};
static const KgyUiaValueVtbl g_kgy_uia_value_vtbl = {
  kgy_v_qi, kgy_v_ar, kgy_v_rl, kgy_v_set_value, kgy_v_get_value, kgy_v_is_readonly
};

static KgyUiaProvider *kgy_uia_provider_create_node(KgyNativeWindow *win, uint32_t node_id) {
  KgyUiaProvider *p = (KgyUiaProvider *)calloc(1, sizeof(KgyUiaProvider));
  if (!p) return NULL;
  p->simple_vtbl = &g_kgy_uia_simple_vtbl;
  p->frag_vtbl = &g_kgy_uia_frag_vtbl;
  p->root_vtbl = &g_kgy_uia_root_vtbl;
  p->invoke_vtbl = &g_kgy_uia_invoke_vtbl;
  p->value_vtbl = &g_kgy_uia_value_vtbl;
  p->ref_count = 1;
  p->win = win;
  p->node_id = node_id;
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
    win->a11y.platform_provider = kgy_uia_provider_create_node(win, 0U);
  }
  if (!win->a11y.platform_provider) return 0;
  win->a11y.provider_queries++;
  *out_res = g_kgy_uia_return_provider(win->hwnd, wp, lp, win->a11y.platform_provider);
  return 1;
}

#elif defined(__linux__)
#include <dlfcn.h>

/* Runtime-loaded libdbus-1 AT-SPI bridge (zero -devel link dependency). */
typedef struct {
  int probed;
  int ok;
  void *lib;
  void *(*bus_get)(int type, void *err);
  void *(*connection_open)(const char *addr, void *err);
  void (*connection_unref)(void *conn);
  void (*connection_flush)(void *conn);
  int (*connection_read_write_dispatch)(void *conn, int timeout_ms);
  void *(*message_new_signal)(const char *path, const char *iface, const char *name);
  void (*message_unref)(void *msg);
  int (*connection_send)(void *conn, void *msg, uint32_t *serial);
} KgyDbusApi;

static KgyDbusApi g_kgy_dbus = { 0 };

static void kgy_probe_linux_a11y(void) {
  kgy_probe_accesskit_c();
  if (g_kgy_dbus.probed) return;
  g_kgy_dbus.probed = 1;
  void *lib = dlopen("libdbus-1.so.3", RTLD_LAZY | RTLD_LOCAL);
  if (!lib) lib = dlopen("libdbus-1.so", RTLD_LAZY | RTLD_LOCAL);
  if (!lib) return;
  g_kgy_dbus.lib = lib;
  *(void **)(&g_kgy_dbus.bus_get) = dlsym(lib, "dbus_bus_get");
  *(void **)(&g_kgy_dbus.connection_open) = dlsym(lib, "dbus_connection_open");
  *(void **)(&g_kgy_dbus.connection_unref) = dlsym(lib, "dbus_connection_unref");
  *(void **)(&g_kgy_dbus.connection_flush) = dlsym(lib, "dbus_connection_flush");
  *(void **)(&g_kgy_dbus.connection_read_write_dispatch) =
    dlsym(lib, "dbus_connection_read_write_dispatch");
  *(void **)(&g_kgy_dbus.message_new_signal) = dlsym(lib, "dbus_message_new_signal");
  *(void **)(&g_kgy_dbus.message_unref) = dlsym(lib, "dbus_message_unref");
  *(void **)(&g_kgy_dbus.connection_send) = dlsym(lib, "dbus_connection_send");
  if (g_kgy_dbus.connection_open && g_kgy_dbus.connection_unref &&
      g_kgy_dbus.message_new_signal && g_kgy_dbus.connection_send) {
    g_kgy_dbus.ok = 1;
  }
}

static int32_t kgy_linux_atspi_clients_active(void) {
  const char *bus = getenv("AT_SPI_BUS_ADDRESS");
  if (bus && bus[0] != '\0') return 1;
  const char *enabled = getenv("ACCESSIBILITY_ENABLED");
  if (enabled && strcmp(enabled, "1") == 0) return 1;
  return 0;
}

static void kgy_linux_atspi_connect_if_needed(KgyNativeWindow *win) {
  if (!win || win->headless || !g_kgy_dbus.ok || win->a11y.platform_provider) return;
  if (!kgy_linux_atspi_clients_active()) return;
  const char *bus = getenv("AT_SPI_BUS_ADDRESS");
  if (bus && bus[0] != '\0') {
    win->a11y.platform_provider = g_kgy_dbus.connection_open(bus, NULL);
  }
}

static void kgy_linux_atspi_emit_signal(KgyNativeWindow *win, const char *sig_name) {
  if (!win || !g_kgy_dbus.ok) return;
  kgy_linux_atspi_connect_if_needed(win);
  if (!win->a11y.platform_provider) return;
  void *msg = g_kgy_dbus.message_new_signal(
    "/org/a11y/atspi/accessible/root",
    "org.a11y.atspi.Event.Object",
    sig_name
  );
  if (msg) {
    g_kgy_dbus.connection_send(win->a11y.platform_provider, msg, NULL);
    if (g_kgy_dbus.connection_flush) {
      g_kgy_dbus.connection_flush(win->a11y.platform_provider);
    }
    g_kgy_dbus.message_unref(msg);
  }
}

#elif defined(__APPLE__)
#include <dlfcn.h>

static void kgy_probe_macos_a11y(void) {
  kgy_probe_accesskit_c();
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
  kgy_a11y_lock_init(&win->a11y);
  win->a11y.initialized = 1;
  win->a11y.provider_ready = 1;
  if (win->headless) {
    kgy_copy_cstr(win->a11y.backend_name, sizeof(win->a11y.backend_name), "headless-a11y");
    win->a11y.active_clients = 0;
    return;
  }
#if defined(_WIN32)
  kgy_probe_win32_uia();
  win->a11y.accesskit_c_loaded = g_kgy_accesskit.loaded;
  kgy_copy_cstr(
    win->a11y.backend_name,
    sizeof(win->a11y.backend_name),
    win->a11y.accesskit_c_loaded ? "win32-accesskit_c+uia-fragment" : "win32-uia-fragment"
  );
  win->a11y.active_clients = kgy_win32_uia_clients_active();
  win->a11y.platform_provider = kgy_uia_provider_create_node(win, 0U);
#elif defined(__linux__)
  kgy_probe_linux_a11y();
  win->a11y.accesskit_c_loaded = g_kgy_accesskit.loaded;
  kgy_copy_cstr(
    win->a11y.backend_name,
    sizeof(win->a11y.backend_name),
    win->a11y.accesskit_c_loaded
      ? "linux-accesskit_c+atspi"
      : (g_kgy_dbus.ok ? "linux-atspi-dbus" : "linux-atspi-provider")
  );
  win->a11y.active_clients = kgy_linux_atspi_clients_active();
  kgy_linux_atspi_connect_if_needed(win);
#elif defined(__APPLE__)
  kgy_probe_macos_a11y();
  win->a11y.accesskit_c_loaded = g_kgy_accesskit.loaded;
  kgy_copy_cstr(
    win->a11y.backend_name,
    sizeof(win->a11y.backend_name),
    win->a11y.accesskit_c_loaded ? "macos-accesskit_c+nsaccessibility" : "macos-nsaccessibility"
  );
  win->a11y.active_clients = kgy_macos_a11y_clients_active(win);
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
    kgy_uia_release_impl(p);
    win->a11y.platform_provider = NULL;
  }
#elif defined(__linux__)
  if (win->a11y.platform_provider && g_kgy_dbus.connection_unref) {
    g_kgy_dbus.connection_unref(win->a11y.platform_provider);
    win->a11y.platform_provider = NULL;
  }
#endif
  kgy_a11y_lock_destroy(&win->a11y);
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
        KgyUiaProvider *foc = focus_node_id > 0U
          ? kgy_uia_provider_create_node(win, focus_node_id)
          : NULL;
        if (foc) {
          g_kgy_uia_raise_event(&foc->simple_vtbl, KGY_UIA_EVT_FOCUS_CHANGED);
          kgy_uia_release_impl(foc);
        } else {
          g_kgy_uia_raise_event(win->a11y.platform_provider, KGY_UIA_EVT_FOCUS_CHANGED);
        }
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
  if (!win->headless) {
    win->a11y.active_clients = kgy_linux_atspi_clients_active();
    if (win->a11y.active_clients) {
      kgy_linux_atspi_emit_signal(win, focus_changed ? "StateChanged" : "ChildrenChanged");
    }
  }
#elif defined(__APPLE__)
  if (!win->headless) {
    win->a11y.active_clients = kgy_macos_a11y_clients_active(win);
    if (win->a11y.active_clients) {
      kgy_macos_a11y_notify_update(win, focus_changed);
    }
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
  (void)assertive;
  if (!win->headless && win->hwnd) {
    /* EVENT_OBJECT_LIVEREGIONCHANGED == 0x8019 */
    NotifyWinEvent(0x8019U, win->hwnd, OBJID_CLIENT, CHILDID_SELF);
  }
#elif defined(__APPLE__)
  if (!win->headless) {
    kgy_macos_a11y_announce(win, win->a11y.last_announcement, assertive);
  }
#elif defined(__linux__)
  (void)assertive;
  if (!win->headless && win->a11y.active_clients) {
    kgy_linux_atspi_emit_signal(win, "TextChanged");
  }
#else
  (void)assertive;
#endif
}

MOONBIT_FFI_EXPORT
void kaguya_win_a11y_inject_action(
  KgyNativeWindow *win,
  uint32_t node_id,
  int32_t action_kind,
  moonbit_bytes_t value_utf8
) {
  if (!win) return;
  int32_t len = (int32_t)Moonbit_array_length(value_utf8);
  const char *ptr = len > 0 ? (const char *)value_utf8 : NULL;
  kgy_a11y_enqueue_action(win, node_id, action_kind, ptr, len);
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_win_a11y_poll_action(KgyNativeWindow *win) {
  if (!win || !win->a11y.initialized) return moonbit_make_bytes(0, 0);
  uint32_t node_id = 0U;
  int32_t action_kind = KGY_A11Y_ACT_NONE;
  char *val = NULL;
  int32_t val_len = 0;

  kgy_a11y_lock(&win->a11y);
  if (win->a11y.aq_count > 0) {
    KgyA11yQueuedAction *slot = &win->a11y.action_queue[win->a11y.aq_head];
    node_id = slot->node_id;
    action_kind = slot->action_kind;
    val = slot->value;
    val_len = slot->value_len;
    slot->value = NULL;
    slot->value_len = 0;
    slot->node_id = 0U;
    slot->action_kind = KGY_A11Y_ACT_NONE;
    win->a11y.aq_head = (win->a11y.aq_head + 1) % KGY_A11Y_ACTION_QUEUE_CAP;
    win->a11y.aq_count--;
  }
  kgy_a11y_unlock(&win->a11y);

  if (action_kind == KGY_A11Y_ACT_NONE) {
    if (val) free(val);
    return moonbit_make_bytes(0, 0);
  }
  int32_t total = 8 + val_len;
  moonbit_bytes_t out = moonbit_make_bytes(total, 0);
  uint8_t *dst = (uint8_t *)out;
  dst[0] = (uint8_t)(node_id & 0xFFU);
  dst[1] = (uint8_t)((node_id >> 8) & 0xFFU);
  dst[2] = (uint8_t)((node_id >> 16) & 0xFFU);
  dst[3] = (uint8_t)((node_id >> 24) & 0xFFU);
  uint32_t ak = (uint32_t)action_kind;
  dst[4] = (uint8_t)(ak & 0xFFU);
  dst[5] = (uint8_t)((ak >> 8) & 0xFFU);
  dst[6] = (uint8_t)((ak >> 16) & 0xFFU);
  dst[7] = (uint8_t)((ak >> 24) & 0xFFU);
  if (val && val_len > 0) {
    memcpy(dst + 8, val, (size_t)val_len);
  }
  if (val) free(val);
  return out;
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
