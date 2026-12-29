#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "moonbit.h"
#include "kaguya_window_internal.h"

#if defined(_WIN32)
#include <imm.h>
#if defined(_MSC_VER)
#pragma comment(lib, "user32.lib")
#pragma comment(lib, "gdi32.lib")
#pragma comment(lib, "imm32.lib")
#endif
#elif defined(__linux__)
#include <dlfcn.h>
#include <locale.h>
#include <poll.h>
#include <pthread.h>
#include <stdio.h>
#include <sys/eventfd.h>
#include <unistd.h>
#else
#include <poll.h>
#include <unistd.h>
#endif

static void kgy_event_clear(KgyQueuedEvent *ev) {
  if (ev->text) {
    free(ev->text);
    ev->text = NULL;
  }
  ev->text_len = 0;
  ev->kind = KGY_EVT_NONE;
}

void kgy_queue_push(
  KgyNativeWindow *win,
  int32_t kind,
  float a,
  float b,
  uint32_t code,
  int32_t modifiers,
  const char *utf8_text,
  int32_t text_len
) {
  if (!win) return;
  if (win->q_count >= KGY_EVT_QUEUE_CAP) {
    kgy_event_clear(&win->queue[win->q_head]);
    win->q_head = (win->q_head + 1) % KGY_EVT_QUEUE_CAP;
    win->q_count--;
  }
  KgyQueuedEvent *slot = &win->queue[win->q_tail];
  memset(slot, 0, sizeof(*slot));
  slot->kind = kind;
  slot->a = a;
  slot->b = b;
  slot->code = code;
  slot->modifiers = modifiers;
  if (utf8_text && text_len > 0) {
    char *copy = (char *)malloc((size_t)text_len + 1);
    if (copy) {
      memcpy(copy, utf8_text, (size_t)text_len);
      copy[text_len] = '\0';
      slot->text = copy;
      slot->text_len = text_len;
    }
  }
  win->q_tail = (win->q_tail + 1) % KGY_EVT_QUEUE_CAP;
  win->q_count++;
}

static void kgy_rgba_to_bgra_impl(
  const uint8_t *src,
  uint8_t *dst,
  int32_t pixel_count
) {
  for (int32_t i = 0; i < pixel_count; i++) {
    int32_t base = i * 4;
    dst[base + 0] = src[base + 2];
    dst[base + 1] = src[base + 1];
    dst[base + 2] = src[base + 0];
    dst[base + 3] = src[base + 3];
  }
}

#if defined(_WIN32)
typedef LONG(WINAPI *KgyRegOpenKeyExWFn)(HKEY, LPCWSTR, DWORD, REGSAM, PHKEY);
typedef LONG(WINAPI *KgyRegQueryValueExWFn)(HKEY, LPCWSTR, LPDWORD, LPDWORD, LPBYTE, LPDWORD);
typedef LONG(WINAPI *KgyRegCloseKeyFn)(HKEY);
typedef HRESULT(WINAPI *KgyDwmSetWindowAttributeFn)(HWND, DWORD, LPCVOID, DWORD);

static int32_t kgy_system_prefers_dark_theme(void) {
  HMODULE adv = LoadLibraryW(L"advapi32.dll");
  if (!adv) return 0;
  KgyRegOpenKeyExWFn p_open =
    (KgyRegOpenKeyExWFn)(void *)GetProcAddress(adv, "RegOpenKeyExW");
  KgyRegQueryValueExWFn p_query =
    (KgyRegQueryValueExWFn)(void *)GetProcAddress(adv, "RegQueryValueExW");
  KgyRegCloseKeyFn p_close =
    (KgyRegCloseKeyFn)(void *)GetProcAddress(adv, "RegCloseKey");
  int32_t is_dark = 0;
  if (p_open && p_query && p_close) {
    HKEY hkey = NULL;
    if (p_open(
          HKEY_CURRENT_USER,
          L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
          0,
          KEY_READ,
          &hkey) == ERROR_SUCCESS && hkey) {
      DWORD val = 1;
      DWORD type = 0;
      DWORD cb = sizeof(val);
      if (p_query(hkey, L"AppsUseLightTheme", NULL, &type, (LPBYTE)&val, &cb) ==
            ERROR_SUCCESS &&
          type == REG_DWORD) {
        is_dark = (val == 0) ? 1 : 0;
      }
      p_close(hkey);
    }
  }
  FreeLibrary(adv);
  return is_dark;
}
#elif defined(__linux__)
static int kgy_str_contains_ci(const char *hay, const char *needle) {
  if (!hay || !needle || !*needle) return 0;
  size_t nlen = strlen(needle);
  for (const char *p = hay; *p; p++) {
    size_t i = 0;
    while (i < nlen && p[i]) {
      char a = p[i];
      char b = needle[i];
      if (a >= 'A' && a <= 'Z') a = (char)(a - 'A' + 'a');
      if (b >= 'A' && b <= 'Z') b = (char)(b - 'A' + 'a');
      if (a != b) break;
      i++;
    }
    if (i == nlen) return 1;
  }
  return 0;
}

static int32_t kgy_check_gtk_settings_dark(const char *path) {
  FILE *fp = fopen(path, "r");
  if (!fp) return -1;
  char line[256];
  int32_t found = -1;
  while (fgets(line, sizeof(line), fp)) {
    if (kgy_str_contains_ci(line, "gtk-application-prefer-dark-theme")) {
      if (kgy_str_contains_ci(line, "=1") || kgy_str_contains_ci(line, "=true")) {
        found = 1;
      } else if (kgy_str_contains_ci(line, "=0") || kgy_str_contains_ci(line, "=false")) {
        found = 0;
      }
    } else if (kgy_str_contains_ci(line, "gtk-theme-name") &&
               kgy_str_contains_ci(line, "dark")) {
      found = 1;
    }
  }
  fclose(fp);
  return found;
}

static int32_t kgy_system_prefers_dark_theme(void) {
  const char *gtk_theme = getenv("GTK_THEME");
  if (gtk_theme && (kgy_str_contains_ci(gtk_theme, ":dark") ||
                    kgy_str_contains_ci(gtk_theme, "-dark"))) {
    return 1;
  }
  const char *home = getenv("HOME");
  if (home && *home) {
    char path[512];
    snprintf(path, sizeof(path), "%s/.config/gtk-4.0/settings.ini", home);
    int32_t g4 = kgy_check_gtk_settings_dark(path);
    if (g4 >= 0) return g4;
    snprintf(path, sizeof(path), "%s/.config/gtk-3.0/settings.ini", home);
    int32_t g3 = kgy_check_gtk_settings_dark(path);
    if (g3 >= 0) return g3;
    snprintf(path, sizeof(path), "%s/.config/kdeglobals", home);
    FILE *fp = fopen(path, "r");
    if (fp) {
      char line[256];
      int32_t dark = 0;
      while (fgets(line, sizeof(line), fp)) {
        if (kgy_str_contains_ci(line, "ColorScheme=") &&
            kgy_str_contains_ci(line, "dark")) {
          dark = 1;
        }
      }
      fclose(fp);
      if (dark) return 1;
    }
  }
  return 0;
}
#elif defined(__APPLE__)
static int32_t kgy_system_prefers_dark_theme(void) {
  return kgy_macos_system_prefers_dark_theme();
}
#else
static int32_t kgy_system_prefers_dark_theme(void) {
  return 0;
}
#endif

#if defined(_WIN32)
typedef BOOL(WINAPI *KgySetProcessDpiAwarenessContextFn)(HANDLE);
typedef UINT(WINAPI *KgyGetDpiForWindowFn)(HWND);
typedef BOOL(WINAPI *KgyAdjustWindowRectExForDpiFn)(LPRECT, DWORD, BOOL, DWORD, UINT);

static void kgy_enable_hidpi(void) {
  static int initialized = 0;
  if (initialized) return;
  initialized = 1;
  HMODULE user32 = GetModuleHandleW(L"user32.dll");
  if (user32) {
    KgySetProcessDpiAwarenessContextFn set_ctx =
      (KgySetProcessDpiAwarenessContextFn)(void *)GetProcAddress(
        user32,
        "SetProcessDpiAwarenessContext"
      );
    if (set_ctx) {
      /* DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 == (HANDLE)-4 */
      if (set_ctx((HANDLE)(intptr_t)-4)) {
        return;
      }
    }
  }
  SetProcessDPIAware();
}

static float kgy_query_window_scale(HWND hwnd) {
  HMODULE user32 = GetModuleHandleW(L"user32.dll");
  if (user32 && hwnd) {
    KgyGetDpiForWindowFn get_dpi =
      (KgyGetDpiForWindowFn)(void *)GetProcAddress(user32, "GetDpiForWindow");
    if (get_dpi) {
      UINT dpi = get_dpi(hwnd);
      if (dpi >= 48 && dpi <= 480) {
        return (float)dpi / 96.0f;
      }
    }
  }
  HDC dc = GetDC(hwnd);
  if (dc) {
    int dpi = GetDeviceCaps(dc, LOGPIXELSX);
    ReleaseDC(hwnd, dc);
    if (dpi >= 48 && dpi <= 480) {
      return (float)dpi / 96.0f;
    }
  }
  return 1.0f;
}

static int32_t kgy_win32_modifiers(void) {
  int32_t m = 0;
  if (GetKeyState(VK_SHIFT) & 0x8000) m |= 1;
  if (GetKeyState(VK_CONTROL) & 0x8000) m |= 2;
  if (GetKeyState(VK_MENU) & 0x8000) m |= 4;
  return m;
}

static void kgy_push_wide_text(KgyNativeWindow *win, int32_t kind, const wchar_t *wstr, int wlen) {
  if (!wstr || wlen <= 0) return;
  int utf8_len = WideCharToMultiByte(CP_UTF8, 0, wstr, wlen, NULL, 0, NULL, NULL);
  if (utf8_len <= 0) return;
  char *buf = (char *)malloc((size_t)utf8_len + 1);
  if (!buf) return;
  WideCharToMultiByte(CP_UTF8, 0, wstr, wlen, buf, utf8_len, NULL, NULL);
  buf[utf8_len] = '\0';
  kgy_queue_push(win, kind, 0.0f, 0.0f, 0, kgy_win32_modifiers(), buf, utf8_len);
  free(buf);
}

static LRESULT CALLBACK kgy_wnd_proc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
  KgyNativeWindow *win = (KgyNativeWindow *)GetWindowLongPtrW(hwnd, GWLP_USERDATA);
  switch (msg) {
    case WM_ERASEBKGND:
      if (win && (win->gpu.backend != KGY_RENDER_BACKEND_CPU ||
                  (win->bgra_buf && win->bgra_w > 0 && win->bgra_h > 0))) {
        return 1;
      }
      break;
    case WM_PAINT:
      if (win && win->gpu.backend != KGY_RENDER_BACKEND_CPU) {
        ValidateRect(hwnd, NULL);
        kgy_gpu_re_present(win);
        return 0;
      }
      if (win && win->bgra_buf && win->bgra_w > 0 && win->bgra_h > 0) {
        PAINTSTRUCT ps;
        HDC hdc = BeginPaint(hwnd, &ps);
        if (hdc) {
          BITMAPINFO bmi;
          memset(&bmi, 0, sizeof(bmi));
          bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
          bmi.bmiHeader.biWidth = win->bgra_w;
          bmi.bmiHeader.biHeight = -win->bgra_h;
          bmi.bmiHeader.biPlanes = 1;
          bmi.bmiHeader.biBitCount = 32;
          bmi.bmiHeader.biCompression = BI_RGB;
          StretchDIBits(
            hdc,
            0, 0, win->width, win->height,
            0, 0, win->bgra_w, win->bgra_h,
            win->bgra_buf,
            &bmi,
            DIB_RGB_COLORS,
            SRCCOPY
          );
          EndPaint(hwnd, &ps);
          return 0;
        }
      }
      break;
    case WM_CLOSE:
      if (win) {
        win->open = 0;
        kgy_queue_push(win, KGY_EVT_CLOSE, 0.0f, 0.0f, 0, 0, NULL, 0);
      }
      return 0;
    case WM_SIZE:
      if (win) {
        int32_t phys_w = (int32_t)LOWORD(lp);
        int32_t phys_h = (int32_t)HIWORD(lp);
        if (phys_w > 0 && phys_h > 0) {
          win->width = phys_w;
          win->height = phys_h;
          kgy_gpu_resize(win, phys_w, phys_h);
          float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
          float log_w = (float)phys_w / sc;
          float log_h = (float)phys_h / sc;
          kgy_queue_push(win, KGY_EVT_RESIZE, log_w, log_h, 0, 0, NULL, 0);
        }
      }
      return 0;
    case 0x02E0: /* WM_DPICHANGED */
      if (win) {
        UINT new_dpi = (UINT)LOWORD(wp);
        if (new_dpi >= 48 && new_dpi <= 480) {
          win->scale_factor = (float)new_dpi / 96.0f;
        }
        const RECT *suggested = (const RECT *)lp;
        if (suggested) {
          SetWindowPos(
            hwnd,
            NULL,
            suggested->left,
            suggested->top,
            suggested->right - suggested->left,
            suggested->bottom - suggested->top,
            SWP_NOZORDER | SWP_NOACTIVATE
          );
        }
      }
      return 0;
    case WM_LBUTTONDOWN:
      if (win) {
        SetCapture(hwnd);
        float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
        float x = (float)(short)LOWORD(lp) / sc;
        float y = (float)(short)HIWORD(lp) / sc;
        kgy_queue_push(win, KGY_EVT_PTR_DOWN, x, y, 0, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_LBUTTONUP:
      if (win) {
        if (GetCapture() == hwnd) {
          ReleaseCapture();
        }
        float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
        float x = (float)(short)LOWORD(lp) / sc;
        float y = (float)(short)HIWORD(lp) / sc;
        kgy_queue_push(win, KGY_EVT_PTR_UP, x, y, 0, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_MOUSEMOVE:
      if (win) {
        float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
        float x = (float)(short)LOWORD(lp) / sc;
        float y = (float)(short)HIWORD(lp) / sc;
        kgy_queue_push(win, KGY_EVT_PTR_MOVE, x, y, 0, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_MOUSEWHEEL:
      if (win) {
        short delta = GET_WHEEL_DELTA_WPARAM(wp);
        float dy = -((float)delta / 120.0f) * 36.0f;
        kgy_queue_push(win, KGY_EVT_SCROLL, 0.0f, dy, 0, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_KEYDOWN:
      if (win) {
        kgy_queue_push(win, KGY_EVT_KEY_DOWN, 0.0f, 0.0f, (uint32_t)wp, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_KEYUP:
      if (win) {
        kgy_queue_push(win, KGY_EVT_KEY_UP, 0.0f, 0.0f, (uint32_t)wp, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_CHAR:
      if (win && wp >= 0x20) {
        wchar_t ch = (wchar_t)wp;
        kgy_push_wide_text(win, KGY_EVT_TEXT_INPUT, &ch, 1);
      }
      return 0;
    case WM_IME_STARTCOMPOSITION:
      if (win) {
        HIMC himc = ImmGetContext(hwnd);
        if (himc) {
          float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
          COMPOSITIONFORM cf;
          memset(&cf, 0, sizeof(cf));
          cf.dwStyle = CFS_POINT;
          cf.ptCurrentPos.x = (LONG)(win->ime_x * sc);
          cf.ptCurrentPos.y = (LONG)((win->ime_y + win->ime_h) * sc);
          ImmSetCompositionWindow(himc, &cf);
          ImmReleaseContext(hwnd, himc);
        }
      }
      break;
    case WM_IME_COMPOSITION:
      if (win) {
        HIMC himc = ImmGetContext(hwnd);
        if (himc) {
          if (lp & GCS_COMPSTR) {
            LONG bytes = ImmGetCompositionStringW(himc, GCS_COMPSTR, NULL, 0);
            if (bytes > 0) {
              wchar_t *wbuf = (wchar_t *)malloc((size_t)bytes + sizeof(wchar_t));
              if (wbuf) {
                ImmGetCompositionStringW(himc, GCS_COMPSTR, wbuf, (DWORD)bytes);
                kgy_push_wide_text(win, KGY_EVT_IME_PREEDIT, wbuf, (int)(bytes / (LONG)sizeof(wchar_t)));
                free(wbuf);
              }
            }
          }
          if (lp & GCS_RESULTSTR) {
            LONG bytes = ImmGetCompositionStringW(himc, GCS_RESULTSTR, NULL, 0);
            if (bytes > 0) {
              wchar_t *wbuf = (wchar_t *)malloc((size_t)bytes + sizeof(wchar_t));
              if (wbuf) {
                ImmGetCompositionStringW(himc, GCS_RESULTSTR, wbuf, (DWORD)bytes);
                kgy_push_wide_text(win, KGY_EVT_IME_COMMIT, wbuf, (int)(bytes / (LONG)sizeof(wchar_t)));
                free(wbuf);
              }
            }
          }
          ImmReleaseContext(hwnd, himc);
        }
      }
      break;
    case WM_IME_ENDCOMPOSITION:
      if (win) {
        kgy_queue_push(win, KGY_EVT_IME_END, 0.0f, 0.0f, 0, 0, NULL, 0);
      }
      break;
    case WM_GETOBJECT:
      if (win) {
        LRESULT uia_res = 0;
        if (kgy_a11y_win32_handle_getobject(win, wp, lp, &uia_res)) {
          return uia_res;
        }
      }
      break;
    case WM_SETTINGCHANGE:
      if (win && lp != 0) {
        const wchar_t *area = (const wchar_t *)lp;
        if (wcscmp(area, L"ImmersiveColorSet") == 0) {
          uint32_t dark = (uint32_t)(kgy_system_prefers_dark_theme() ? 1 : 0);
          kgy_queue_push(win, KGY_EVT_THEME_CHANGED, 0.0f, 0.0f, dark, 0, NULL, 0);
        }
      }
      break;
    default:
      break;
  }
  return DefWindowProcW(hwnd, msg, wp, lp);
}
#elif defined(__linux__)
/*
 * Linux X11 + XIM + HiDPI dynamic backend (`libX11.so.6` via dlopen, zero -dev header requirement).
 */
typedef unsigned long KgyXID;
typedef unsigned long KgyAtom;
typedef unsigned long KgyTime;
typedef unsigned long KgyKeySym;
typedef int KgyBool;
typedef int KgyStatus;

#define KGY_X_NONE                 0L
#define KGY_X_CURRENT_TIME         0UL
#define KGY_X_ANY_PROPERTY_TYPE    0UL
#define KGY_XA_ATOM                4UL
#define KGY_XA_STRING              31UL
#define KGY_X_ZPIXMAP              2
#define KGY_X_PROP_MODE_REPLACE    0
#define KGY_X_KEY_PRESS            2
#define KGY_X_KEY_RELEASE          3
#define KGY_X_BUTTON_PRESS         4
#define KGY_X_BUTTON_RELEASE       5
#define KGY_X_MOTION_NOTIFY        6
#define KGY_X_EXPOSE               12
#define KGY_X_CONFIGURE_NOTIFY     22
#define KGY_X_SELECTION_CLEAR      29
#define KGY_X_SELECTION_REQUEST    30
#define KGY_X_SELECTION_NOTIFY     31
#define KGY_X_CLIENT_MESSAGE       33

#define KGY_X_KEY_PRESS_MASK       (1L << 0)
#define KGY_X_KEY_RELEASE_MASK     (1L << 1)
#define KGY_X_BUTTON_PRESS_MASK    (1L << 2)
#define KGY_X_BUTTON_RELEASE_MASK  (1L << 3)
#define KGY_X_POINTER_MOTION_MASK  (1L << 6)
#define KGY_X_EXPOSURE_MASK        (1L << 15)
#define KGY_X_STRUCTURE_MASK       (1L << 17)
#define KGY_X_FOCUS_CHANGE_MASK    (1L << 21)

#define KGY_X_LOOKUP_CHARS         2
#define KGY_X_LOOKUP_KEYSYM        3
#define KGY_X_LOOKUP_BOTH          4

#define KGY_XIM_PREEDIT_NOTHING    0x0008L
#define KGY_XIM_STATUS_NOTHING     0x0400L

typedef struct {
  int type;
  unsigned long serial;
  KgyBool send_event;
  void *display;
  KgyXID window;
  KgyXID root;
  KgyXID subwindow;
  KgyTime time;
  int x, y;
  int x_root, y_root;
  unsigned int state;
  unsigned int keycode;
  KgyBool same_screen;
} KgyXKeyEvent;

typedef struct {
  int type;
  unsigned long serial;
  KgyBool send_event;
  void *display;
  KgyXID window;
  KgyXID root;
  KgyXID subwindow;
  KgyTime time;
  int x, y;
  int x_root, y_root;
  unsigned int state;
  unsigned int button;
  KgyBool same_screen;
} KgyXButtonEvent;

typedef struct {
  int type;
  unsigned long serial;
  KgyBool send_event;
  void *display;
  KgyXID window;
  KgyXID root;
  KgyXID subwindow;
  KgyTime time;
  int x, y;
  int x_root, y_root;
  unsigned int state;
  char is_hint;
  KgyBool same_screen;
} KgyXMotionEvent;

typedef struct {
  int type;
  unsigned long serial;
  KgyBool send_event;
  void *display;
  KgyXID event;
  KgyXID window;
  int x, y;
  int width, height;
  int border_width;
  KgyXID above;
  KgyBool override_redirect;
} KgyXConfigureEvent;

typedef struct {
  int type;
  unsigned long serial;
  KgyBool send_event;
  void *display;
  KgyXID window;
  KgyAtom message_type;
  int format;
  union {
    char b[20];
    short s[10];
    long l[5];
  } data;
} KgyXClientMessageEvent;

typedef struct {
  int type;
  unsigned long serial;
  KgyBool send_event;
  void *display;
  KgyXID window;
  int x, y;
  int width, height;
  int count;
} KgyXExposeEvent;

typedef struct {
  int type;
  unsigned long serial;
  KgyBool send_event;
  void *display;
  KgyXID owner;
  KgyXID requestor;
  KgyAtom selection;
  KgyAtom target;
  KgyAtom property;
  KgyTime time;
} KgyXSelectionRequestEvent;

typedef struct {
  int type;
  unsigned long serial;
  KgyBool send_event;
  void *display;
  KgyXID requestor;
  KgyAtom selection;
  KgyAtom target;
  KgyAtom property;
  KgyTime time;
} KgyXSelectionEvent;

typedef struct {
  short x, y;
} KgyXPoint;

typedef union {
  int type;
  KgyXKeyEvent xkey;
  KgyXButtonEvent xbutton;
  KgyXMotionEvent xmotion;
  KgyXConfigureEvent xconfigure;
  KgyXClientMessageEvent xclient;
  KgyXExposeEvent xexpose;
  KgyXSelectionRequestEvent xselectionrequest;
  KgyXSelectionEvent xselection;
  long pad[24];
} KgyXEvent;

typedef struct KgyXImage_ {
  int width, height;
  int xoffset;
  int format;
  char *data;
  int byte_order;
  int bitmap_unit;
  int bitmap_bit_order;
  int bitmap_pad;
  int depth;
  int bytes_per_line;
  int bits_per_pixel;
  unsigned long red_mask;
  unsigned long green_mask;
  unsigned long blue_mask;
  char *obdata;
  struct {
    struct KgyXImage_ *(*create_image)(void *, void *, unsigned int, int, int, char *, unsigned int, unsigned int, int, int);
    int (*destroy_image)(struct KgyXImage_ *);
    unsigned long (*get_pixel)(struct KgyXImage_ *, int, int);
    int (*put_pixel)(struct KgyXImage_ *, int, int, unsigned long);
    struct KgyXImage_ *(*sub_image)(struct KgyXImage_ *, int, int, unsigned int, unsigned int);
    int (*add_pixel)(struct KgyXImage_ *, long);
  } f;
} KgyXImage;

typedef struct {
  unsigned long background_pixmap;
  unsigned long background_pixel;
  unsigned long border_pixmap;
  unsigned long border_pixel;
  int bit_gravity;
  int win_gravity;
  int backing_store;
  unsigned long backing_planes;
  unsigned long backing_pixel;
  KgyBool save_under;
  long event_mask;
  long do_not_propagate_mask;
  KgyBool override_redirect;
  unsigned long colormap;
  unsigned long cursor;
} KgyXSetWindowAttributes;

typedef struct {
  int tried;
  int ok;
  void *lib;
  void *(*XOpenDisplay)(const char *);
  int (*XCloseDisplay)(void *);
  int (*XDefaultScreen)(void *);
  KgyXID (*XRootWindow)(void *, int);
  void *(*XDefaultVisual)(void *, int);
  int (*XDefaultDepth)(void *, int);
  int (*XConnectionNumber)(void *);
  KgyXID (*XCreateSimpleWindow)(void *, KgyXID, int, int, unsigned int, unsigned int, unsigned int, unsigned long, unsigned long);
  KgyXID (*XCreateWindow)(void *, KgyXID, int, int, unsigned int, unsigned int, unsigned int, int, unsigned int, void *, unsigned long, KgyXSetWindowAttributes *);
  unsigned long (*XCreateColormap)(void *, KgyXID, void *, int);
  int (*XFreeColormap)(void *, unsigned long);
  int (*XDestroyWindow)(void *, KgyXID);
  int (*XMapWindow)(void *, KgyXID);
  int (*XSelectInput)(void *, KgyXID, long);
  int (*XStoreName)(void *, KgyXID, const char *);
  KgyAtom (*XInternAtom)(void *, const char *, KgyBool);
  KgyStatus (*XSetWMProtocols)(void *, KgyXID, KgyAtom *, int);
  int (*XChangeProperty)(void *, KgyXID, KgyAtom, KgyAtom, int, int, const unsigned char *, int);
  void *(*XCreateGC)(void *, KgyXID, unsigned long, void *);
  int (*XFreeGC)(void *, void *);
  KgyXImage *(*XCreateImage)(void *, void *, unsigned int, int, int, char *, unsigned int, unsigned int, int, int);
  int (*XPutImage)(void *, KgyXID, void *, KgyXImage *, int, int, int, int, unsigned int, unsigned int);
  int (*XPending)(void *);
  int (*XNextEvent)(void *, KgyXEvent *);
  int (*XFlush)(void *);
  KgyBool (*XFilterEvent)(KgyXEvent *, KgyXID);
  KgyKeySym (*XLookupKeysym)(KgyXKeyEvent *, int);
  void *(*XOpenIM)(void *, void *, char *, char *);
  KgyStatus (*XCloseIM)(void *);
  void *(*XCreateIC)(void *, ...);
  void (*XDestroyIC)(void *);
  void (*XSetICFocus)(void *);
  int (*Xutf8LookupString)(void *, KgyXKeyEvent *, char *, int, KgyKeySym *, KgyStatus *);
  char *(*XSetLocaleModifiers)(const char *);
  char *(*XResourceManagerString)(void *);
  /* Optional X11 Selection (CLIPBOARD) & XIM spotLocation symbols */
  int (*XSetSelectionOwner)(void *, KgyAtom, KgyXID, KgyTime);
  KgyXID (*XGetSelectionOwner)(void *, KgyAtom);
  int (*XConvertSelection)(void *, KgyAtom, KgyAtom, KgyAtom, KgyXID, KgyTime);
  int (*XGetWindowProperty)(void *, KgyXID, KgyAtom, long, long, KgyBool, KgyAtom, KgyAtom *, int *, unsigned long *, unsigned long *, unsigned char **);
  int (*XDeleteProperty)(void *, KgyXID, KgyAtom);
  KgyStatus (*XSendEvent)(void *, KgyXID, KgyBool, long, KgyXEvent *);
  int (*XFree)(void *);
  int (*XSync)(void *, KgyBool);
  void *(*XVaCreateNestedList)(int, ...);
  char *(*XSetICValues)(void *, ...);
} KgyX11Api;

static KgyX11Api g_kgy_x11;
static KgyNativeWindow *g_kgy_active_x11_win = NULL;

static void kgy_clip_store_fallback(const char *src, int32_t len);
static const char *kgy_clip_get_buf(int32_t *out_len);

static int kgy_load_x11(void) {
  if (g_kgy_x11.tried) return g_kgy_x11.ok;
  g_kgy_x11.tried = 1;
  void *lib = dlopen("libX11.so.6", RTLD_LAZY | RTLD_LOCAL);
  if (!lib) lib = dlopen("libX11.so", RTLD_LAZY | RTLD_LOCAL);
  if (!lib) return 0;
  g_kgy_x11.lib = lib;
  #define KGY_X11_SYM(name) \
    do { \
      *(void **)(&g_kgy_x11.name) = dlsym(lib, #name); \
      if (!g_kgy_x11.name) return 0; \
    } while (0)
  KGY_X11_SYM(XOpenDisplay);
  KGY_X11_SYM(XCloseDisplay);
  KGY_X11_SYM(XDefaultScreen);
  KGY_X11_SYM(XRootWindow);
  KGY_X11_SYM(XDefaultVisual);
  KGY_X11_SYM(XDefaultDepth);
  KGY_X11_SYM(XConnectionNumber);
  KGY_X11_SYM(XCreateSimpleWindow);
  KGY_X11_SYM(XCreateWindow);
  KGY_X11_SYM(XCreateColormap);
  KGY_X11_SYM(XFreeColormap);
  KGY_X11_SYM(XDestroyWindow);
  KGY_X11_SYM(XMapWindow);
  KGY_X11_SYM(XSelectInput);
  KGY_X11_SYM(XStoreName);
  KGY_X11_SYM(XInternAtom);
  KGY_X11_SYM(XSetWMProtocols);
  KGY_X11_SYM(XChangeProperty);
  KGY_X11_SYM(XCreateGC);
  KGY_X11_SYM(XFreeGC);
  KGY_X11_SYM(XCreateImage);
  KGY_X11_SYM(XPutImage);
  KGY_X11_SYM(XPending);
  KGY_X11_SYM(XNextEvent);
  KGY_X11_SYM(XFlush);
  KGY_X11_SYM(XFilterEvent);
  KGY_X11_SYM(XLookupKeysym);
  KGY_X11_SYM(XOpenIM);
  KGY_X11_SYM(XCloseIM);
  KGY_X11_SYM(XCreateIC);
  KGY_X11_SYM(XDestroyIC);
  KGY_X11_SYM(XSetICFocus);
  KGY_X11_SYM(Xutf8LookupString);
  KGY_X11_SYM(XSetLocaleModifiers);
  KGY_X11_SYM(XResourceManagerString);
  #undef KGY_X11_SYM
  #define KGY_X11_OPT(name) \
    do { *(void **)(&g_kgy_x11.name) = dlsym(lib, #name); } while (0)
  KGY_X11_OPT(XSetSelectionOwner);
  KGY_X11_OPT(XGetSelectionOwner);
  KGY_X11_OPT(XConvertSelection);
  KGY_X11_OPT(XGetWindowProperty);
  KGY_X11_OPT(XDeleteProperty);
  KGY_X11_OPT(XSendEvent);
  KGY_X11_OPT(XFree);
  KGY_X11_OPT(XSync);
  KGY_X11_OPT(XVaCreateNestedList);
  KGY_X11_OPT(XSetICValues);
  #undef KGY_X11_OPT
  g_kgy_x11.ok = 1;
  return 1;
}

static void kgy_x11_handle_selection_request(void *dpy, const KgyXSelectionRequestEvent *req) {
  if (!dpy || !req || !g_kgy_x11.XSendEvent) return;
  KgyXEvent reply;
  memset(&reply, 0, sizeof(reply));
  reply.xselection.type = KGY_X_SELECTION_NOTIFY;
  reply.xselection.display = dpy;
  reply.xselection.requestor = req->requestor;
  reply.xselection.selection = req->selection;
  reply.xselection.target = req->target;
  reply.xselection.time = req->time;
  reply.xselection.property = KGY_X_NONE;

  KgyAtom a_targets = g_kgy_x11.XInternAtom(dpy, "TARGETS", 0);
  KgyAtom a_utf8 = g_kgy_x11.XInternAtom(dpy, "UTF8_STRING", 0);
  KgyAtom a_text_plain = g_kgy_x11.XInternAtom(dpy, "text/plain;charset=utf-8", 0);
  KgyAtom prop = req->property != KGY_X_NONE ? req->property : req->target;

  if (req->target == a_targets) {
    KgyAtom supported[4];
    supported[0] = a_targets;
    supported[1] = a_utf8;
    supported[2] = a_text_plain;
    supported[3] = KGY_XA_STRING;
    g_kgy_x11.XChangeProperty(
      dpy, req->requestor, prop, KGY_XA_ATOM, 32, KGY_X_PROP_MODE_REPLACE,
      (const unsigned char *)supported, 4
    );
    reply.xselection.property = prop;
  } else if (req->target == a_utf8 || req->target == a_text_plain || req->target == KGY_XA_STRING) {
    int32_t blen = 0;
    const char *buf = kgy_clip_get_buf(&blen);
    g_kgy_x11.XChangeProperty(
      dpy, req->requestor, prop, req->target, 8, KGY_X_PROP_MODE_REPLACE,
      (const unsigned char *)(buf ? buf : ""), blen
    );
    reply.xselection.property = prop;
  }
  g_kgy_x11.XSendEvent(dpy, req->requestor, 0, 0L, &reply);
  g_kgy_x11.XFlush(dpy);
}

static float kgy_x11_query_scale(void *dpy) {
  const char *env_scale = getenv("GDK_SCALE");
  if (!env_scale || !env_scale[0]) env_scale = getenv("QT_SCALE_FACTOR");
  if (env_scale && env_scale[0]) {
    double v = strtod(env_scale, NULL);
    if (v >= 0.5 && v <= 4.0) return (float)v;
  }
  if (dpy && g_kgy_x11.XResourceManagerString) {
    const char *rms = g_kgy_x11.XResourceManagerString(dpy);
    if (rms) {
      const char *p = strstr(rms, "Xft.dpi:");
      if (p) {
        p += 8;
        while (*p == ' ' || *p == '\t') p++;
        double dpi = strtod(p, NULL);
        if (dpi >= 48.0 && dpi <= 480.0) {
          return (float)(dpi / 96.0);
        }
      }
    }
  }
  return 1.0f;
}

static int32_t kgy_x11_modifiers(unsigned int state) {
  int32_t m = 0;
  if (state & (1U << 0)) m |= 1; /* Shift */
  if (state & (1U << 2)) m |= 2; /* Ctrl */
  if (state & (1U << 3)) m |= 4; /* Alt */
  return m;
}

static uint32_t kgy_x11_keysym_to_vk(KgyKeySym ks) {
  switch (ks) {
    case 0xFF08: return 8U;   /* BackSpace */
    case 0xFF09: return 9U;   /* Tab */
    case 0xFF0D:
    case 0xFF8D: return 13U;  /* Return / KP_Enter */
    case 0xFF1B: return 27U;  /* Escape */
    case 0xFF50: return 36U;  /* Home */
    case 0xFF51: return 37U;  /* Left */
    case 0xFF52: return 38U;  /* Up */
    case 0xFF53: return 39U;  /* Right */
    case 0xFF54: return 40U;  /* Down */
    case 0xFF57: return 35U;  /* End */
    case 0xFFC9: return 123U; /* F12 */
    case 0xFFFF: return 46U;  /* Delete */
    default:
      if (ks >= 'a' && ks <= 'z') return (uint32_t)(ks - 'a' + 'A');
      if (ks >= 0x20 && ks <= 0x7E) return (uint32_t)ks;
      return (uint32_t)(ks & 0xFFFFU);
  }
}

static void kgy_x11_blit(KgyNativeWindow *win) {
  if (!win || !win->x_display || !win->x_window || !win->x_gc || !win->bgra_buf) return;
  if (win->bgra_w <= 0 || win->bgra_h <= 0) return;
  KgyXImage *img = g_kgy_x11.XCreateImage(
    win->x_display,
    win->x_visual,
    (unsigned int)win->x_depth,
    KGY_X_ZPIXMAP,
    0,
    (char *)win->bgra_buf,
    (unsigned int)win->bgra_w,
    (unsigned int)win->bgra_h,
    32,
    0
  );
  if (!img) return;
  g_kgy_x11.XPutImage(
    win->x_display,
    win->x_window,
    win->x_gc,
    img,
    0, 0,
    0, 0,
    (unsigned int)win->bgra_w,
    (unsigned int)win->bgra_h
  );
  /* Detach borrowed buffer pointer before destroying XImage wrapper. */
  img->data = NULL;
  if (img->f.destroy_image) {
    img->f.destroy_image(img);
  }
  g_kgy_x11.XFlush(win->x_display);
}

static void kgy_x11_pump_events(KgyNativeWindow *win) {
  if (!win || win->headless || !win->x_display || !g_kgy_x11.ok) return;
  float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
  while (g_kgy_x11.XPending(win->x_display) > 0) {
    KgyXEvent ev;
    memset(&ev, 0, sizeof(ev));
    g_kgy_x11.XNextEvent(win->x_display, &ev);
    if (g_kgy_x11.XFilterEvent(&ev, KGY_X_NONE)) {
      continue;
    }
    switch (ev.type) {
      case KGY_X_EXPOSE:
        if (ev.xexpose.count == 0) {
          if (win->gpu.backend != KGY_RENDER_BACKEND_CPU) {
            kgy_gpu_re_present(win);
          } else {
            kgy_x11_blit(win);
          }
        }
        break;
      case KGY_X_CONFIGURE_NOTIFY:
        if (ev.xconfigure.width > 0 && ev.xconfigure.height > 0 &&
            (ev.xconfigure.width != win->width || ev.xconfigure.height != win->height)) {
          win->width = ev.xconfigure.width;
          win->height = ev.xconfigure.height;
          kgy_gpu_resize(win, win->width, win->height);
          kgy_queue_push(
            win,
            KGY_EVT_RESIZE,
            (float)win->width / sc,
            (float)win->height / sc,
            0, 0, NULL, 0
          );
        }
        break;
      case KGY_X_SELECTION_REQUEST:
        kgy_x11_handle_selection_request(win->x_display, &ev.xselectionrequest);
        break;
      case KGY_X_CLIENT_MESSAGE:
        if ((KgyAtom)ev.xclient.data.l[0] == win->x_wm_delete) {
          win->open = 0;
          kgy_queue_push(win, KGY_EVT_CLOSE, 0.0f, 0.0f, 0, 0, NULL, 0);
        }
        break;
      case KGY_X_BUTTON_PRESS:
        if (ev.xbutton.button == 1) {
          kgy_queue_push(
            win,
            KGY_EVT_PTR_DOWN,
            (float)ev.xbutton.x / sc,
            (float)ev.xbutton.y / sc,
            0,
            kgy_x11_modifiers(ev.xbutton.state),
            NULL, 0
          );
        } else if (ev.xbutton.button == 4) {
          kgy_queue_push(win, KGY_EVT_SCROLL, 0.0f, -36.0f, 0, kgy_x11_modifiers(ev.xbutton.state), NULL, 0);
        } else if (ev.xbutton.button == 5) {
          kgy_queue_push(win, KGY_EVT_SCROLL, 0.0f, 36.0f, 0, kgy_x11_modifiers(ev.xbutton.state), NULL, 0);
        }
        break;
      case KGY_X_BUTTON_RELEASE:
        if (ev.xbutton.button == 1) {
          kgy_queue_push(
            win,
            KGY_EVT_PTR_UP,
            (float)ev.xbutton.x / sc,
            (float)ev.xbutton.y / sc,
            0,
            kgy_x11_modifiers(ev.xbutton.state),
            NULL, 0
          );
        }
        break;
      case KGY_X_MOTION_NOTIFY:
        kgy_queue_push(
          win,
          KGY_EVT_PTR_MOVE,
          (float)ev.xmotion.x / sc,
          (float)ev.xmotion.y / sc,
          0,
          kgy_x11_modifiers(ev.xmotion.state),
          NULL, 0
        );
        break;
      case KGY_X_KEY_PRESS: {
        int32_t mods = kgy_x11_modifiers(ev.xkey.state);
        KgyKeySym ks = 0;
        char utf8_buf[128];
        int utf8_len = 0;
        if (win->x_ic) {
          KgyStatus status = 0;
          utf8_len = g_kgy_x11.Xutf8LookupString(
            win->x_ic, &ev.xkey, utf8_buf, (int)sizeof(utf8_buf) - 1, &ks, &status
          );
          if (status != KGY_X_LOOKUP_CHARS && status != KGY_X_LOOKUP_BOTH) {
            utf8_len = 0;
          }
          if (status != KGY_X_LOOKUP_KEYSYM && status != KGY_X_LOOKUP_BOTH) {
            ks = g_kgy_x11.XLookupKeysym(&ev.xkey, 0);
          }
        } else {
          ks = g_kgy_x11.XLookupKeysym(&ev.xkey, 0);
          if (ks >= 0x20 && ks <= 0x7E) {
            utf8_buf[0] = (char)ks;
            utf8_len = 1;
          }
        }
        uint32_t vk = kgy_x11_keysym_to_vk(ks);
        kgy_queue_push(win, KGY_EVT_KEY_DOWN, 0.0f, 0.0f, vk, mods, NULL, 0);
        if (utf8_len > 0 && !(utf8_len == 1 && (unsigned char)utf8_buf[0] < 0x20) &&
            !(utf8_len == 1 && (unsigned char)utf8_buf[0] == 0x7F)) {
          kgy_queue_push(win, KGY_EVT_TEXT_INPUT, 0.0f, 0.0f, 0, mods, utf8_buf, utf8_len);
        }
        break;
      }
      case KGY_X_KEY_RELEASE: {
        KgyKeySym ks = g_kgy_x11.XLookupKeysym(&ev.xkey, 0);
        kgy_queue_push(
          win,
          KGY_EVT_KEY_UP,
          0.0f, 0.0f,
          kgy_x11_keysym_to_vk(ks),
          kgy_x11_modifiers(ev.xkey.state),
          NULL, 0
        );
        break;
      }
      default:
        break;
    }
  }
}
#endif

static void kgy_win_cleanup(KgyNativeWindow *win) {
  if (!win) return;
  kgy_a11y_shutdown(win);
  kgy_gpu_shutdown(win);
  for (int32_t i = 0; i < KGY_EVT_QUEUE_CAP; i++) {
    kgy_event_clear(&win->queue[i]);
  }
  win->q_head = 0;
  win->q_tail = 0;
  win->q_count = 0;
  if (win->bgra_buf) {
    free(win->bgra_buf);
    win->bgra_buf = NULL;
    win->bgra_cap = 0;
  }
#if defined(_WIN32)
  if (win->hwnd) {
    SetWindowLongPtrW(win->hwnd, GWLP_USERDATA, 0);
    DestroyWindow(win->hwnd);
    win->hwnd = NULL;
  }
  if (win->wake_event) {
    CloseHandle(win->wake_event);
    win->wake_event = NULL;
  }
#elif defined(__linux__)
  if (win->wake_fd >= 0) {
    close(win->wake_fd);
    win->wake_fd = -1;
  }
  if (win->x_display && g_kgy_x11.ok) {
    if (g_kgy_active_x11_win == win) {
      g_kgy_active_x11_win = NULL;
    }
    if (win->x_ic) {
      g_kgy_x11.XDestroyIC(win->x_ic);
      win->x_ic = NULL;
    }
    if (win->x_im) {
      g_kgy_x11.XCloseIM(win->x_im);
      win->x_im = NULL;
    }
    if (win->x_gc) {
      g_kgy_x11.XFreeGC(win->x_display, win->x_gc);
      win->x_gc = NULL;
    }
    if (win->x_window) {
      g_kgy_x11.XDestroyWindow(win->x_display, win->x_window);
      win->x_window = 0;
    }
    if (win->x_colormap) {
      g_kgy_x11.XFreeColormap(win->x_display, win->x_colormap);
      win->x_colormap = 0;
    }
    if (win->x_glx_visinfo) {
      kgy_linux_glx_free_visinfo(win->x_glx_visinfo);
      win->x_glx_visinfo = NULL;
    }
    win->x_glx_fbconfig = NULL;
    g_kgy_x11.XCloseDisplay(win->x_display);
    win->x_display = NULL;
  }
#elif defined(__APPLE__)
  kgy_macos_win_destroy(win);
  if (win->wake_pipe[0] >= 0) {
    close(win->wake_pipe[0]);
    win->wake_pipe[0] = -1;
  }
  if (win->wake_pipe[1] >= 0) {
    close(win->wake_pipe[1]);
    win->wake_pipe[1] = -1;
  }
#endif
  win->open = 0;
}

static void kgy_win_finalizer(void *ptr) {
  kgy_win_cleanup((KgyNativeWindow *)ptr);
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_win_backend_name(void) {
#if defined(_WIN32)
  const char *name = "win32-gdi-imm32";
#elif defined(__APPLE__)
  const char *name = "macos-cocoa-coretext";
#else
  const char *name = "linux-x11-freetype";
#endif
  int32_t len = (int32_t)strlen(name);
  moonbit_bytes_t out = moonbit_make_bytes(len, 0);
  memcpy(out, name, (size_t)len);
  return out;
}

MOONBIT_FFI_EXPORT
KgyNativeWindow *kaguya_win_create(
  moonbit_bytes_t title_utf8,
  int32_t width,
  int32_t height,
  int32_t headless,
  int32_t render_pref
) {
  KgyNativeWindow *win = (KgyNativeWindow *)moonbit_make_external_object(
    kgy_win_finalizer,
    sizeof(KgyNativeWindow)
  );
  memset(win, 0, sizeof(KgyNativeWindow));
  win->width = width > 0 ? width : 800;
  win->height = height > 0 ? height : 600;
  win->scale_factor = 1.0f;
  win->headless = headless ? 1 : 0;
  win->open = 1;
#if defined(_WIN32)
  win->wake_event = CreateEventW(NULL, FALSE, FALSE, NULL);
#elif defined(__linux__)
  win->wake_fd = eventfd(0, EFD_NONBLOCK | EFD_CLOEXEC);
#else
  win->wake_pipe[0] = -1;
  win->wake_pipe[1] = -1;
  (void)pipe(win->wake_pipe);
#endif

#if defined(_WIN32)
  if (!win->headless) {
    kgy_enable_hidpi();
    float initial_scale = kgy_query_window_scale(NULL);
    win->scale_factor = initial_scale;
    int32_t phys_w = (int32_t)((float)win->width * initial_scale + 0.5f);
    int32_t phys_h = (int32_t)((float)win->height * initial_scale + 0.5f);
    win->width = phys_w;
    win->height = phys_h;
    static int class_registered = 0;
    const wchar_t *cls_name = L"KaguyaNativeWindowClass";
    HINSTANCE hinst = GetModuleHandleW(NULL);
    if (!class_registered) {
      WNDCLASSEXW wc;
      memset(&wc, 0, sizeof(wc));
      wc.cbSize = sizeof(WNDCLASSEXW);
      wc.style = CS_OWNDC;
      wc.lpfnWndProc = kgy_wnd_proc;
      wc.hInstance = hinst;
      wc.hCursor = LoadCursorW(NULL, MAKEINTRESOURCEW(32512));
      wc.lpszClassName = cls_name;
      if (RegisterClassExW(&wc) || GetLastError() == ERROR_CLASS_ALREADY_EXISTS) {
        class_registered = 1;
      }
    }
    int32_t tlen = Moonbit_array_length(title_utf8);
    int wlen = MultiByteToWideChar(CP_UTF8, 0, (const char *)title_utf8, tlen, NULL, 0);
    wchar_t *wtitle = (wchar_t *)malloc(((size_t)(wlen > 0 ? wlen : 1) + 1) * sizeof(wchar_t));
    if (wtitle) {
      if (wlen > 0) {
        MultiByteToWideChar(CP_UTF8, 0, (const char *)title_utf8, tlen, wtitle, wlen);
        wtitle[wlen] = L'\0';
      } else {
        wtitle[0] = L'\0';
      }
    }
    RECT rc = { 0, 0, phys_w, phys_h };
    UINT init_dpi = (UINT)(initial_scale * 96.0f + 0.5f);
    HMODULE user32_mod = GetModuleHandleW(L"user32.dll");
    KgyAdjustWindowRectExForDpiFn adj_dpi = user32_mod
      ? (KgyAdjustWindowRectExForDpiFn)(void *)GetProcAddress(
          user32_mod,
          "AdjustWindowRectExForDpi"
        )
      : NULL;
    if (adj_dpi) {
      adj_dpi(&rc, WS_OVERLAPPEDWINDOW, FALSE, 0, init_dpi);
    } else {
      AdjustWindowRect(&rc, WS_OVERLAPPEDWINDOW, FALSE);
    }
    HWND hwnd = CreateWindowExW(
      0,
      cls_name,
      wtitle ? wtitle : L"Kaguya",
      WS_OVERLAPPEDWINDOW,
      CW_USEDEFAULT,
      CW_USEDEFAULT,
      rc.right - rc.left,
      rc.bottom - rc.top,
      NULL,
      NULL,
      hinst,
      NULL
    );
    if (wtitle) free(wtitle);
    if (hwnd) {
      win->scale_factor = kgy_query_window_scale(hwnd);
      RECT client_rc;
      if (GetClientRect(hwnd, &client_rc)) {
        win->width = client_rc.right - client_rc.left;
        win->height = client_rc.bottom - client_rc.top;
      }
      SetWindowLongPtrW(hwnd, GWLP_USERDATA, (LONG_PTR)win);
      ShowWindow(hwnd, SW_SHOW);
      UpdateWindow(hwnd);
      win->hwnd = hwnd;
    }
  }
#elif defined(__linux__)
  if (!win->headless && kgy_load_x11()) {
    setlocale(LC_CTYPE, "");
    g_kgy_x11.XSetLocaleModifiers("");
    void *dpy = g_kgy_x11.XOpenDisplay(NULL);
    if (dpy) {
      int screen = g_kgy_x11.XDefaultScreen(dpy);
      float sc = kgy_x11_query_scale(dpy);
      win->scale_factor = sc;
      int32_t phys_w = (int32_t)((float)win->width * sc + 0.5f);
      int32_t phys_h = (int32_t)((float)win->height * sc + 0.5f);
      win->width = phys_w;
      win->height = phys_h;
      KgyXID root = g_kgy_x11.XRootWindow(dpy, screen);
      void *chosen_vis = NULL;
      int chosen_depth = 0;
      void *chosen_fb = NULL;
      void *chosen_vi = NULL;
      unsigned long cmap = 0;
      int32_t resolved_pref = kgy_resolve_render_pref(render_pref, NULL, 0);
      KgyXID xwin = 0;
      if (kgy_linux_glx_choose_visual(dpy, screen, resolved_pref, &chosen_vis, &chosen_depth, &chosen_fb, &chosen_vi)) {
        cmap = g_kgy_x11.XCreateColormap(dpy, root, chosen_vis, 0 /* AllocNone */);
        KgyXSetWindowAttributes swa;
        memset(&swa, 0, sizeof(swa));
        swa.background_pixel = 0x00F8FAFCUL;
        swa.border_pixel = 0UL;
        swa.colormap = cmap;
        xwin = g_kgy_x11.XCreateWindow(
          dpy, root, 0, 0,
          (unsigned int)phys_w, (unsigned int)phys_h,
          0, chosen_depth, 1 /* InputOutput */, chosen_vis,
          (1L << 1) | (1L << 3) | (1L << 13), /* CWBackPixel | CWBorderPixel | CWColormap */
          &swa
        );
      }
      if (!xwin) {
        if (cmap) {
          g_kgy_x11.XFreeColormap(dpy, cmap);
          cmap = 0;
        }
        if (chosen_vi) {
          kgy_linux_glx_free_visinfo(chosen_vi);
          chosen_vi = NULL;
          chosen_fb = NULL;
        }
        chosen_vis = g_kgy_x11.XDefaultVisual(dpy, screen);
        chosen_depth = g_kgy_x11.XDefaultDepth(dpy, screen);
        xwin = g_kgy_x11.XCreateSimpleWindow(
          dpy, root, 0, 0,
          (unsigned int)phys_w, (unsigned int)phys_h,
          0, 0UL, 0x00F8FAFCUL
        );
      }
      if (xwin) {
        g_kgy_x11.XSelectInput(
          dpy, xwin,
          KGY_X_EXPOSURE_MASK | KGY_X_STRUCTURE_MASK |
          KGY_X_KEY_PRESS_MASK | KGY_X_KEY_RELEASE_MASK |
          KGY_X_BUTTON_PRESS_MASK | KGY_X_BUTTON_RELEASE_MASK |
          KGY_X_POINTER_MOTION_MASK | KGY_X_FOCUS_CHANGE_MASK
        );
        int32_t tlen = Moonbit_array_length(title_utf8);
        char *ctitle = (char *)malloc((size_t)(tlen > 0 ? tlen : 6) + 1);
        if (ctitle) {
          if (tlen > 0) {
            memcpy(ctitle, title_utf8, (size_t)tlen);
            ctitle[tlen] = '\0';
          } else {
            memcpy(ctitle, "Kaguya", 7);
            tlen = 6;
          }
          g_kgy_x11.XStoreName(dpy, xwin, ctitle);
          KgyAtom net_wm_name = g_kgy_x11.XInternAtom(dpy, "_NET_WM_NAME", 0);
          KgyAtom utf8_string = g_kgy_x11.XInternAtom(dpy, "UTF8_STRING", 0);
          if (net_wm_name && utf8_string) {
            g_kgy_x11.XChangeProperty(
              dpy, xwin, net_wm_name, utf8_string, 8, KGY_X_PROP_MODE_REPLACE,
              (const unsigned char *)ctitle, tlen
            );
          }
          free(ctitle);
        }
        KgyAtom wm_delete = g_kgy_x11.XInternAtom(dpy, "WM_DELETE_WINDOW", 0);
        if (wm_delete) {
          g_kgy_x11.XSetWMProtocols(dpy, xwin, &wm_delete, 1);
        }
        void *gc = g_kgy_x11.XCreateGC(dpy, xwin, 0UL, NULL);
        void *xim = g_kgy_x11.XOpenIM(dpy, NULL, NULL, NULL);
        void *xic = NULL;
        if (xim) {
          xic = g_kgy_x11.XCreateIC(
            xim,
            "inputStyle", (unsigned long)(KGY_XIM_PREEDIT_NOTHING | KGY_XIM_STATUS_NOTHING),
            "clientWindow", xwin,
            "focusWindow", xwin,
            (void *)NULL
          );
          if (xic) {
            g_kgy_x11.XSetICFocus(xic);
          }
        }
        g_kgy_x11.XMapWindow(dpy, xwin);
        g_kgy_x11.XFlush(dpy);
        win->x_display = dpy;
        win->x_window = xwin;
        win->x_gc = gc;
        win->x_wm_delete = wm_delete;
        win->x_im = xim;
        win->x_ic = xic;
        win->x_screen = screen;
        win->x_depth = chosen_depth;
        win->x_visual = chosen_vis;
        win->x_colormap = cmap;
        win->x_glx_fbconfig = chosen_fb;
        win->x_glx_visinfo = chosen_vi;
        g_kgy_active_x11_win = win;
      } else {
        if (cmap) g_kgy_x11.XFreeColormap(dpy, cmap);
        if (chosen_vi) kgy_linux_glx_free_visinfo(chosen_vi);
        g_kgy_x11.XCloseDisplay(dpy);
      }
    }
  }
#elif defined(__APPLE__)
  if (!win->headless) {
    int32_t tlen = (int32_t)Moonbit_array_length(title_utf8);
    (void)kgy_macos_win_create(win, (const char *)title_utf8, tlen);
  }
#else
  (void)title_utf8;
#endif
  kgy_gpu_init(win, render_pref);
  kgy_a11y_init(win);
  return win;
}

MOONBIT_FFI_EXPORT
float kaguya_win_scale_factor(KgyNativeWindow *win) {
  return (win && win->scale_factor > 0.0f) ? win->scale_factor : 1.0f;
}

MOONBIT_FFI_EXPORT
void kaguya_win_close(KgyNativeWindow *win) {
  kgy_win_cleanup(win);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_is_open(KgyNativeWindow *win) {
  return (win && win->open) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_present_rgba(
  KgyNativeWindow *win,
  uint8_t *rgba,
  int32_t width,
  int32_t height
) {
  if (!win || !win->open || !rgba || width <= 0 || height <= 0) {
    return 0;
  }
  int32_t needed = width * height * 4;
  int32_t src_len = Moonbit_array_length(rgba);
  if (src_len < needed) {
    return 0;
  }
  if (win->bgra_cap < needed) {
    uint8_t *next = (uint8_t *)realloc(win->bgra_buf, (size_t)needed);
    if (!next) return 0;
    win->bgra_buf = next;
    win->bgra_cap = needed;
  }
  double t0 = kgy_monotonic_ms();
  kgy_rgba_to_bgra_impl(rgba, win->bgra_buf, width * height);
  win->bgra_w = width;
  win->bgra_h = height;
  win->present_count++;

#if defined(_WIN32)
  if (!win->headless && win->hwnd) {
    HDC hdc = GetDC(win->hwnd);
    if (hdc) {
      BITMAPINFO bmi;
      memset(&bmi, 0, sizeof(bmi));
      bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
      bmi.bmiHeader.biWidth = width;
      bmi.bmiHeader.biHeight = -height; /* top-down DIB */
      bmi.bmiHeader.biPlanes = 1;
      bmi.bmiHeader.biBitCount = 32;
      bmi.bmiHeader.biCompression = BI_RGB;
      StretchDIBits(
        hdc,
        0, 0, win->width, win->height,
        0, 0, width, height,
        win->bgra_buf,
        &bmi,
        DIB_RGB_COLORS,
        SRCCOPY
      );
      ReleaseDC(win->hwnd, hdc);
    }
  }
#elif defined(__linux__)
  if (!win->headless && win->x_display && win->x_window) {
    kgy_x11_blit(win);
  }
#elif defined(__APPLE__)
  if (!win->headless && win->ns_view) {
    kgy_macos_win_present_cpu_bgra(win);
  }
#endif
  win->gpu.last_frame_ms = (float)(kgy_monotonic_ms() - t0);
  return 1;
}

static moonbit_bytes_t kgy_make_utf8_bytes(const char *s) {
  if (!s) return moonbit_make_bytes(0, 0);
  int32_t len = (int32_t)strlen(s);
  moonbit_bytes_t out = moonbit_make_bytes(len, 0);
  if (len > 0) memcpy(out, s, (size_t)len);
  return out;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_render_backend_id(KgyNativeWindow *win) {
  return win ? win->gpu.backend : KGY_RENDER_BACKEND_CPU;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_win_render_backend_name(KgyNativeWindow *win) {
  int32_t id = win ? win->gpu.backend : KGY_RENDER_BACKEND_CPU;
  return kgy_make_utf8_bytes(kgy_render_backend_id(id));
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_win_gpu_adapter_name(KgyNativeWindow *win) {
  return kgy_make_utf8_bytes(win ? win->gpu.adapter_name : "CPU Software Rasterizer");
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_win_fallback_reason(KgyNativeWindow *win) {
  return kgy_make_utf8_bytes(win ? win->gpu.fallback_reason : "");
}

MOONBIT_FFI_EXPORT
float kaguya_win_last_frame_ms(KgyNativeWindow *win) {
  return win ? win->gpu.last_frame_ms : 0.0f;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_last_quad_count(KgyNativeWindow *win) {
  return win ? win->gpu.last_quad_count : 0;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_gpu_atlas_reset(KgyNativeWindow *win, int32_t atlas_w, int32_t atlas_h) {
  return kgy_gpu_atlas_reset(win, atlas_w, atlas_h);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_gpu_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  moonbit_bytes_t alpha
) {
  int32_t len = Moonbit_array_length(alpha);
  return kgy_gpu_atlas_upload(win, x, y, w, h, (const uint8_t *)alpha, len);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_gpu_rgba_atlas_reset(KgyNativeWindow *win, int32_t atlas_w, int32_t atlas_h) {
  return kgy_gpu_rgba_atlas_reset(win, atlas_w, atlas_h);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_gpu_rgba_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  moonbit_bytes_t rgba
) {
  int32_t len = Moonbit_array_length(rgba);
  return kgy_gpu_rgba_atlas_upload(win, x, y, w, h, (const uint8_t *)rgba, len);
}

MOONBIT_FFI_EXPORT
void kaguya_win_gpu_set_damage_rects(
  KgyNativeWindow *win,
  moonbit_bytes_t rects_le,
  int32_t count,
  int32_t full_damage
) {
  if (!win) return;
  win->gpu.damage_full = full_damage ? 1 : 0;
  if (full_damage || count <= 0 || !rects_le) {
    win->gpu.damage_count = 0;
    return;
  }
  int32_t clamped = count > 8 ? 8 : count;
  int32_t blen = Moonbit_array_length(rects_le);
  if (blen < clamped * 16) {
    win->gpu.damage_full = 1;
    win->gpu.damage_count = 0;
    return;
  }
  const uint8_t *p = (const uint8_t *)rects_le;
  for (int32_t i = 0; i < clamped; i++) {
    for (int32_t k = 0; k < 4; k++) {
      int32_t off = i * 16 + k * 4;
      uint32_t u = (uint32_t)p[off] |
        ((uint32_t)p[off + 1] << 8) |
        ((uint32_t)p[off + 2] << 16) |
        ((uint32_t)p[off + 3] << 24);
      win->gpu.damage_rects[i][k] = (int32_t)u;
    }
  }
  win->gpu.damage_count = clamped;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_gpu_render_quads(
  KgyNativeWindow *win,
  int32_t phys_w,
  int32_t phys_h,
  float bg_r,
  float bg_g,
  float bg_b,
  float bg_a,
  uint8_t *quad_bytes,
  int32_t quad_count
) {
  if (!win || !win->open) return 0;
  int32_t buf_len = quad_bytes ? Moonbit_array_length(quad_bytes) : 0;
  if (quad_count > 0 && buf_len < quad_count * KGY_GPU_QUAD_STRIDE) {
    return 0;
  }
  return kgy_gpu_render_quads(win, phys_w, phys_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count);
}

MOONBIT_FFI_EXPORT
void kaguya_win_force_cpu_fallback(KgyNativeWindow *win, moonbit_bytes_t reason_utf8) {
  if (!win) return;
  int32_t len = Moonbit_array_length(reason_utf8);
  char buf[192];
  if (len <= 0) {
    kgy_gpu_fallback_to_cpu(win, "forced runtime fallback to CPU software rasterizer");
    return;
  }
  if (len >= (int32_t)sizeof(buf)) len = (int32_t)sizeof(buf) - 1;
  memcpy(buf, reason_utf8, (size_t)len);
  buf[len] = '\0';
  kgy_gpu_fallback_to_cpu(win, buf);
}

/*
 * Read back the active window surface (GPU swapchain via D3D11 Staging / OpenGL glReadPixels,
 * or CPU software BGRA buffer) as a tightly-packed Little-Endian packet:
 *   width:u32(4) | height:u32(4) | rgba_pixels(width * height * 4)
 */
MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_win_capture_rgba(KgyNativeWindow *win) {
  if (!win || !win->open) {
    return moonbit_make_bytes(0, 0);
  }
  uint8_t *rgba = NULL;
  int32_t w = 0;
  int32_t h = 0;
  if (!kgy_gpu_readback_rgba(win, &rgba, &w, &h) || !rgba || w <= 0 || h <= 0) {
    if (rgba) free(rgba);
    return moonbit_make_bytes(0, 0);
  }
  int32_t pixel_bytes = w * h * 4;
  moonbit_bytes_t out = moonbit_make_bytes(8 + pixel_bytes, 0);
  uint8_t *dst = (uint8_t *)out;
  dst[0] = (uint8_t)((uint32_t)w & 0xFFU);
  dst[1] = (uint8_t)(((uint32_t)w >> 8) & 0xFFU);
  dst[2] = (uint8_t)(((uint32_t)w >> 16) & 0xFFU);
  dst[3] = (uint8_t)(((uint32_t)w >> 24) & 0xFFU);
  dst[4] = (uint8_t)((uint32_t)h & 0xFFU);
  dst[5] = (uint8_t)(((uint32_t)h >> 8) & 0xFFU);
  dst[6] = (uint8_t)(((uint32_t)h >> 16) & 0xFFU);
  dst[7] = (uint8_t)(((uint32_t)h >> 24) & 0xFFU);
  memcpy(dst + 8, rgba, (size_t)pixel_bytes);
  free(rgba);
  return out;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_write_file(moonbit_bytes_t path_utf8, moonbit_bytes_t data) {
  int32_t plen = Moonbit_array_length(path_utf8);
  int32_t dlen = Moonbit_array_length(data);
  if (plen <= 0) return 0;
  char *cpath = (char *)malloc((size_t)plen + 1);
  if (!cpath) return 0;
  memcpy(cpath, path_utf8, (size_t)plen);
  cpath[plen] = '\0';
  FILE *f = fopen(cpath, "wb");
  free(cpath);
  if (!f) return 0;
  int32_t ok = 1;
  if (dlen > 0) {
    size_t written = fwrite(data, 1, (size_t)dlen, f);
    if ((int32_t)written != dlen) ok = 0;
  }
  fclose(f);
  return ok;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_win_read_file(moonbit_bytes_t path_utf8) {
  int32_t plen = Moonbit_array_length(path_utf8);
  if (plen <= 0) return moonbit_make_bytes(0, 0);
  char *cpath = (char *)malloc((size_t)plen + 1);
  if (!cpath) return moonbit_make_bytes(0, 0);
  memcpy(cpath, path_utf8, (size_t)plen);
  cpath[plen] = '\0';
  FILE *f = fopen(cpath, "rb");
  free(cpath);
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
  rewind(f);
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)sz, 0);
  size_t got = fread(out, 1, (size_t)sz, f);
  fclose(f);
  if ((long)got != sz) {
    return moonbit_make_bytes(0, 0);
  }
  return out;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_present_count(KgyNativeWindow *win) {
  return win ? win->present_count : 0;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_bgra_capacity(KgyNativeWindow *win) {
  return win ? win->bgra_cap : 0;
}

MOONBIT_FFI_EXPORT
void kaguya_win_set_ime_rect(
  KgyNativeWindow *win,
  float x,
  float y,
  float w,
  float h
) {
  if (!win) return;
  win->ime_x = x;
  win->ime_y = y;
  win->ime_w = w;
  win->ime_h = h;
#if defined(_WIN32)
  if (!win->headless && win->hwnd) {
    HIMC himc = ImmGetContext(win->hwnd);
    if (himc) {
      float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
      COMPOSITIONFORM cf;
      memset(&cf, 0, sizeof(cf));
      cf.dwStyle = CFS_POINT;
      cf.ptCurrentPos.x = (LONG)(x * sc);
      cf.ptCurrentPos.y = (LONG)((y + h) * sc);
      ImmSetCompositionWindow(himc, &cf);
      ImmReleaseContext(win->hwnd, himc);
    }
  }
#elif defined(__linux__)
  if (!win->headless && win->x_ic && g_kgy_x11.ok &&
      g_kgy_x11.XVaCreateNestedList && g_kgy_x11.XSetICValues && g_kgy_x11.XFree) {
    float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
    KgyXPoint spot;
    spot.x = (short)(x * sc);
    spot.y = (short)((y + h) * sc);
    void *preedit_attr = g_kgy_x11.XVaCreateNestedList(
      0, "spotLocation", &spot, (void *)NULL
    );
    if (preedit_attr) {
      (void)g_kgy_x11.XSetICValues(
        win->x_ic, "preeditAttributes", preedit_attr, (void *)NULL
      );
      g_kgy_x11.XFree(preedit_attr);
    }
  }
#endif
}

MOONBIT_FFI_EXPORT
void kaguya_win_inject_event(
  KgyNativeWindow *win,
  int32_t kind,
  float a,
  float b,
  uint32_t code,
  int32_t modifiers,
  moonbit_bytes_t text_utf8
) {
  if (!win) return;
  int32_t len = Moonbit_array_length(text_utf8);
  kgy_queue_push(
    win,
    kind,
    a,
    b,
    code,
    modifiers,
    len > 0 ? (const char *)text_utf8 : NULL,
    len
  );
}

static void write_u32_le_buf(uint8_t *dst, uint32_t v) {
  dst[0] = (uint8_t)(v & 0xFFU);
  dst[1] = (uint8_t)((v >> 8) & 0xFFU);
  dst[2] = (uint8_t)((v >> 16) & 0xFFU);
  dst[3] = (uint8_t)((v >> 24) & 0xFFU);
}

static void write_f32_le_buf(uint8_t *dst, float v) {
  uint32_t bits = 0;
  memcpy(&bits, &v, sizeof(bits));
  write_u32_le_buf(dst, bits);
}

/*
 * Poll one event as compact Little-Endian packet:
 *   kind(4) | a:f32(4) | b:f32(4) | code:u32(4) | modifiers:i32(4) | text_utf8(...)
 * Returns empty Bytes when queue is empty.
 */
MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_win_poll_event(KgyNativeWindow *win) {
  if (!win) {
    return moonbit_make_bytes(0, 0);
  }
#if defined(_WIN32)
  if (!win->headless && win->hwnd) {
    MSG msg;
    while (PeekMessageW(&msg, win->hwnd, 0, 0, PM_REMOVE)) {
      TranslateMessage(&msg);
      DispatchMessageW(&msg);
    }
  }
#elif defined(__linux__)
  if (!win->headless && win->x_display) {
    kgy_x11_pump_events(win);
  }
#elif defined(__APPLE__)
  if (!win->headless && win->ns_window) {
    kgy_macos_win_pump_events(win, 0);
  }
#endif
  if (win->q_count <= 0) {
    return moonbit_make_bytes(0, 0);
  }
  KgyQueuedEvent ev = win->queue[win->q_head];
  win->queue[win->q_head].text = NULL;
  win->queue[win->q_head].text_len = 0;
  win->queue[win->q_head].kind = KGY_EVT_NONE;
  win->q_head = (win->q_head + 1) % KGY_EVT_QUEUE_CAP;
  win->q_count--;

  int32_t total = 20 + ev.text_len;
  moonbit_bytes_t out = moonbit_make_bytes(total, 0);
  write_u32_le_buf((uint8_t *)out + 0, (uint32_t)ev.kind);
  write_f32_le_buf((uint8_t *)out + 4, ev.a);
  write_f32_le_buf((uint8_t *)out + 8, ev.b);
  write_u32_le_buf((uint8_t *)out + 12, ev.code);
  write_u32_le_buf((uint8_t *)out + 16, (uint32_t)ev.modifiers);
  if (ev.text && ev.text_len > 0) {
    memcpy((uint8_t *)out + 20, ev.text, (size_t)ev.text_len);
  }
  if (ev.text) {
    free(ev.text);
  }
  return out;
}

MOONBIT_FFI_EXPORT
void kaguya_win_wake(KgyNativeWindow *win) {
  if (!win || !win->open) return;
  win->wake_count++;
#if defined(_WIN32)
  if (win->wake_event) {
    SetEvent(win->wake_event);
  }
  if (win->hwnd) {
    PostMessageW(win->hwnd, WM_APP + 1, 0, 0);
  }
#elif defined(__linux__)
  if (win->wake_fd >= 0) {
    uint64_t one = 1;
    ssize_t ignored = write(win->wake_fd, &one, sizeof(one));
    (void)ignored;
  }
#elif defined(__APPLE__)
  kgy_macos_win_wake(win);
#else
  if (win->wake_pipe[1] >= 0) {
    uint8_t b = 1;
    ssize_t ignored = write(win->wake_pipe[1], &b, 1);
    (void)ignored;
  }
#endif
}

MOONBIT_FFI_EXPORT
int64_t kaguya_win_wake_os_handle(KgyNativeWindow *win) {
  if (!win) return 0;
#if defined(_WIN32)
  return (int64_t)(uintptr_t)win->wake_event;
#elif defined(__linux__)
  return (int64_t)(win->wake_fd >= 0 ? win->wake_fd : 0);
#else
  return (int64_t)(win->wake_pipe[1] >= 0 ? win->wake_pipe[1] : 0);
#endif
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_wake_count(KgyNativeWindow *win) {
  return win ? win->wake_count : 0;
}

MOONBIT_FFI_EXPORT
void kaguya_win_wait_events(KgyNativeWindow *win, int32_t timeout_ms) {
  if (!win || !win->open) return;
#if defined(_WIN32)
  DWORD wait_ms = timeout_ms < 0 ? INFINITE : (DWORD)timeout_ms;
  if (!win->headless && win->hwnd) {
    if (win->wake_event) {
      MsgWaitForMultipleObjects(1, &win->wake_event, FALSE, wait_ms, QS_ALLINPUT);
    } else {
      MsgWaitForMultipleObjects(0, NULL, FALSE, wait_ms, QS_ALLINPUT);
    }
  } else if (win->wake_event) {
    WaitForSingleObject(win->wake_event, wait_ms);
  }
#elif defined(__linux__)
  int poll_ms = timeout_ms < 0 ? -1 : (int)timeout_ms;
  struct pollfd pfds[2];
  nfds_t nfds = 0;
  int wake_idx = -1;
  if (!win->headless && win->x_display && g_kgy_x11.ok) {
    if (g_kgy_x11.XPending(win->x_display) > 0) return;
    pfds[nfds].fd = g_kgy_x11.XConnectionNumber(win->x_display);
    pfds[nfds].events = POLLIN;
    pfds[nfds].revents = 0;
    nfds++;
  }
  if (win->wake_fd >= 0) {
    wake_idx = (int)nfds;
    pfds[nfds].fd = win->wake_fd;
    pfds[nfds].events = POLLIN;
    pfds[nfds].revents = 0;
    nfds++;
  }
  if (nfds > 0) {
    (void)poll(pfds, nfds, poll_ms);
    if (wake_idx >= 0 && (pfds[wake_idx].revents & POLLIN)) {
      uint64_t val = 0;
      ssize_t ignored = read(win->wake_fd, &val, sizeof(val));
      (void)ignored;
    }
  }
#elif defined(__APPLE__)
  if (!win->headless && win->ns_window) {
    kgy_macos_win_pump_events(win, timeout_ms);
    if (win->wake_pipe[0] >= 0) {
      struct pollfd pfd;
      pfd.fd = win->wake_pipe[0];
      pfd.events = POLLIN;
      pfd.revents = 0;
      if (poll(&pfd, 1, 0) > 0 && (pfd.revents & POLLIN)) {
        uint8_t drain[16];
        ssize_t ignored = read(win->wake_pipe[0], drain, sizeof(drain));
        (void)ignored;
      }
    }
  } else if (win->wake_pipe[0] >= 0) {
    int poll_ms = timeout_ms < 0 ? -1 : (int)timeout_ms;
    struct pollfd pfd;
    pfd.fd = win->wake_pipe[0];
    pfd.events = POLLIN;
    pfd.revents = 0;
    if (poll(&pfd, 1, poll_ms) > 0 && (pfd.revents & POLLIN)) {
      uint8_t drain[16];
      ssize_t ignored = read(win->wake_pipe[0], drain, sizeof(drain));
      (void)ignored;
    }
  }
#else
  int poll_ms = timeout_ms < 0 ? -1 : (int)timeout_ms;
  if (win->wake_pipe[0] >= 0) {
    struct pollfd pfd;
    pfd.fd = win->wake_pipe[0];
    pfd.events = POLLIN;
    pfd.revents = 0;
    if (poll(&pfd, 1, poll_ms) > 0 && (pfd.revents & POLLIN)) {
      uint8_t drain[16];
      ssize_t ignored = read(win->wake_pipe[0], drain, sizeof(drain));
      (void)ignored;
    }
  }
#endif
}

#if defined(_WIN32)
typedef struct {
  int32_t px_height;
  int32_t weight;
  int32_t is_cjk;
  HFONT hfont;
} KgyFontCacheEntry;

#define KGY_FONT_CACHE_CAP 16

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

static HFONT kgy_get_cached_font(int32_t px_height, int32_t weight, int32_t is_cjk) {
  for (int32_t i = 0; i < KGY_FONT_CACHE_CAP; i++) {
    if (g_kgy_font_cache[i].hfont &&
        g_kgy_font_cache[i].px_height == px_height &&
        g_kgy_font_cache[i].weight == weight &&
        g_kgy_font_cache[i].is_cjk == is_cjk) {
      return g_kgy_font_cache[i].hfont;
    }
  }
  const wchar_t *face = is_cjk ? L"Microsoft YaHei UI" : L"Segoe UI";
  HFONT hfont = CreateFontW(
    -px_height,
    0, 0, 0,
    weight,
    FALSE, FALSE, FALSE,
    DEFAULT_CHARSET,
    OUT_TT_PRECIS,
    CLIP_DEFAULT_PRECIS,
    6, /* CLEARTYPE_NATURAL_QUALITY: smooth vector outlines, no jagged CJK bitmaps */
    DEFAULT_PITCH | FF_DONTCARE,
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
  g_kgy_font_cache[slot].is_cjk = is_cjk;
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
  int32_t family_kind; /* 0=Segoe UI, 1=Microsoft YaHei UI, 2=Segoe UI Emoji */
  void *fmt;
} KgyDWriteFmtEntry;

#define KGY_DWRITE_FMT_CAP 24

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
  const wchar_t *family = family_kind == 2
    ? L"Segoe UI Emoji"
    : (family_kind == 1 ? L"Microsoft YaHei UI" : L"Segoe UI");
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
  /* 6 slots: [0]=latin-reg, [1]=latin-bold, [2]=cjk-reg, [3]=cjk-bold, [4]=color-emoji, [5]=mono-emoji */
  KgyFTFaceRec *faces[6];
  int32_t face_px[6];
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
  for (int i = 0; i < 6; i++) {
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

static KgyFTFaceRec *kgy_linux_pick_face(uint32_t cp, int32_t weight, int32_t px_h, KgyFTUInt *out_gid) {
  int is_bold = weight >= 600 ? 1 : 0;
  int is_emoji = kgy_is_emoji_cp(cp);
  int is_cjk = cp >= 0x2E80U ? 1 : 0;
  int order[5];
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
  } else {
    order[0] = is_bold ? 1 : 0;
    order[1] = is_bold ? 0 : 1;
    order[2] = is_bold ? 3 : 2;
    order[3] = is_bold ? 2 : 3;
    order[4] = 4;
  }
  KgyFTFaceRec *fallback_face = NULL;
  int fallback_slot = -1;
  for (int i = 0; i < 5; i++) {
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
  write_u32_le_buf((uint8_t *)out + 0, (uint32_t)gw);
  write_u32_le_buf((uint8_t *)out + 4, (uint32_t)gh);
  write_u32_le_buf((uint8_t *)out + 8, (uint32_t)bx);
  write_u32_le_buf((uint8_t *)out + 12, (uint32_t)by);
  write_f32_le_buf((uint8_t *)out + 16, eff_adv);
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
  int32_t weight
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
        int32_t fam_kind = is_emoji ? 2 : (is_cjk ? 1 : 0);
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
        HFONT hfont = kgy_get_cached_font(px_h, weight, is_cjk);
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
    KgyFTFaceRec *face = kgy_linux_pick_face(cp, weight, px_h, &gid);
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
  return kgy_macos_measure_cluster_utf8((const char *)cluster_utf8, len, eff, weight);
#else
  (void)weight;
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
  int32_t weight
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
    int32_t fam_kind = is_emoji ? 2 : (is_cjk ? 1 : 0);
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
          for (int32_t y = 0; y < region_h; y++) {
            memset(g_kgy_text_bits + (size_t)y * (size_t)g_kgy_text_dib_w, 0, (size_t)region_w * sizeof(uint32_t));
          }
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
              for (int32_t y = 0; y < region_h; y++) {
                const uint32_t *row = g_kgy_text_bits + (size_t)y * (size_t)g_kgy_text_dib_w;
                for (int32_t x = 0; x < region_w; x++) {
                  uint32_t px = row[x];
                  uint32_t a = (px >> 24) & 0xFFU;
                  if (a > 0U || (px & 0x00FFFFFFU) != 0U) {
                    if (x < min_x) min_x = x;
                    if (x > max_x) max_x = x;
                    if (y < min_y) min_y = y;
                    if (y > max_y) max_y = y;
                    if (is_emoji) {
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
                write_u32_le_buf((uint8_t *)out + 0, 0U);
                write_u32_le_buf((uint8_t *)out + 4, 0U);
                write_u32_le_buf((uint8_t *)out + 8, 0U);
                write_u32_le_buf((uint8_t *)out + 12, 0U);
                write_f32_le_buf((uint8_t *)out + 16, advance);
                return out;
              }
              int32_t gw = max_x - min_x + 1;
              int32_t gh = max_y - min_y + 1;
              int32_t bx = min_x - pad_x;
              int32_t by = min_y - pad_y;
              if (is_emoji && has_color_pixel) {
                int32_t total = 20 + gw * gh * 4;
                moonbit_bytes_t out = moonbit_make_bytes(total, 0);
                write_u32_le_buf((uint8_t *)out + 0, (uint32_t)gw);
                write_u32_le_buf((uint8_t *)out + 4, (uint32_t)gh);
                write_u32_le_buf((uint8_t *)out + 8, (uint32_t)bx);
                write_u32_le_buf((uint8_t *)out + 12, (uint32_t)by);
                write_f32_le_buf((uint8_t *)out + 16, advance);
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
              write_u32_le_buf((uint8_t *)out + 0, (uint32_t)gw);
              write_u32_le_buf((uint8_t *)out + 4, (uint32_t)gh);
              write_u32_le_buf((uint8_t *)out + 8, (uint32_t)bx);
              write_u32_le_buf((uint8_t *)out + 12, (uint32_t)by);
              write_f32_le_buf((uint8_t *)out + 16, advance);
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
  HFONT hfont = kgy_get_cached_font(px_h, weight, is_cjk);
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
    write_u32_le_buf((uint8_t *)out + 0, 0U);
    write_u32_le_buf((uint8_t *)out + 4, 0U);
    write_u32_le_buf((uint8_t *)out + 8, 0U);
    write_u32_le_buf((uint8_t *)out + 12, 0U);
    write_f32_le_buf((uint8_t *)out + 16, advance);
    return out;
  }

  int32_t gw = max_x - min_x + 1;
  int32_t gh = max_y - min_y + 1;
  int32_t bx = min_x - pad_x;
  int32_t by = min_y - pad_y;
  int32_t total = 20 + gw * gh;
  moonbit_bytes_t out = moonbit_make_bytes(total, 0);
  write_u32_le_buf((uint8_t *)out + 0, (uint32_t)gw);
  write_u32_le_buf((uint8_t *)out + 4, (uint32_t)gh);
  write_u32_le_buf((uint8_t *)out + 8, (uint32_t)bx);
  write_u32_le_buf((uint8_t *)out + 12, (uint32_t)by);
  write_f32_le_buf((uint8_t *)out + 16, advance);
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
  KgyFTFaceRec *face = kgy_linux_pick_face(cp, weight, px_h, &gid);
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
    write_u32_le_buf((uint8_t *)out + 0, 0U);
    write_u32_le_buf((uint8_t *)out + 4, 0U);
    write_u32_le_buf((uint8_t *)out + 8, 0U);
    write_u32_le_buf((uint8_t *)out + 12, 0U);
    write_f32_le_buf((uint8_t *)out + 16, advance);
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
    write_u32_le_buf((uint8_t *)out + 0, (uint32_t)dst_w);
    write_u32_le_buf((uint8_t *)out + 4, (uint32_t)dst_h);
    write_u32_le_buf((uint8_t *)out + 8, (uint32_t)bx);
    write_u32_le_buf((uint8_t *)out + 12, (uint32_t)by);
    write_f32_le_buf((uint8_t *)out + 16, advance);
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
  write_u32_le_buf((uint8_t *)out + 0, (uint32_t)gw);
  write_u32_le_buf((uint8_t *)out + 4, (uint32_t)gh);
  write_u32_le_buf((uint8_t *)out + 8, (uint32_t)bx);
  write_u32_le_buf((uint8_t *)out + 12, (uint32_t)by);
  write_f32_le_buf((uint8_t *)out + 16, advance);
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
  uint8_t *pkt = kgy_macos_rasterize_glyph_utf8((const char *)cluster_utf8, len, eff, weight, &out_len);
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
  return moonbit_make_bytes(0, 0);
#endif
}

/* Dynamic clipboard buffer (backs X11 SelectionRequest responses and headless fallback, supports > 64 KiB). */
static char *g_kgy_clip_buf = NULL;
static int32_t g_kgy_clip_len = 0;
static int32_t g_kgy_clip_cap = 0;

#if defined(__linux__)
static const char *kgy_clip_get_buf(int32_t *out_len) {
  if (out_len) *out_len = g_kgy_clip_len;
  return g_kgy_clip_buf ? g_kgy_clip_buf : "";
}
#endif

static void kgy_clip_store_fallback(const char *src, int32_t len) {
  if (!src || len <= 0) {
    g_kgy_clip_len = 0;
    if (g_kgy_clip_buf) g_kgy_clip_buf[0] = '\0';
    return;
  }
  /* Cap at 16 MiB to avoid runaway memory growth on malicious pastes. */
  int32_t clamped = len > (16 * 1024 * 1024) ? (16 * 1024 * 1024) : len;
  if (clamped + 1 > g_kgy_clip_cap) {
    int32_t next_cap = g_kgy_clip_cap > 0 ? g_kgy_clip_cap * 2 : 4096;
    while (next_cap < clamped + 1) next_cap *= 2;
    char *nb = (char *)realloc(g_kgy_clip_buf, (size_t)next_cap);
    if (!nb) return;
    g_kgy_clip_buf = nb;
    g_kgy_clip_cap = next_cap;
  }
  memcpy(g_kgy_clip_buf, src, (size_t)clamped);
  g_kgy_clip_buf[clamped] = '\0';
  g_kgy_clip_len = clamped;
}

#if defined(__linux__)
static pthread_mutex_t g_kgy_clip_mu = PTHREAD_MUTEX_INITIALIZER;
static int g_kgy_clip_thread_started = 0;
static volatile int32_t g_kgy_clip_claim_req = 0;
static volatile int32_t g_kgy_clip_claim_ack = 0;

static void *kgy_x11_clip_owner_thread(void *unused) {
  (void)unused;
  void *dpy = g_kgy_x11.XOpenDisplay(NULL);
  if (!dpy) {
    g_kgy_clip_claim_ack = g_kgy_clip_claim_req;
    return NULL;
  }
  int scr = g_kgy_x11.XDefaultScreen(dpy);
  KgyXID root = g_kgy_x11.XRootWindow(dpy, scr);
  KgyXID win = g_kgy_x11.XCreateSimpleWindow(dpy, root, 0, 0, 1, 1, 0, 0, 0);
  KgyAtom a_clip = g_kgy_x11.XInternAtom(dpy, "CLIPBOARD", 0);
  int32_t last_ack = 0;
  for (;;) {
    int32_t req = __sync_fetch_and_add(&g_kgy_clip_claim_req, 0);
    if (req != last_ack) {
      g_kgy_x11.XSetSelectionOwner(dpy, a_clip, win, KGY_X_CURRENT_TIME);
      if (g_kgy_x11.XSync) {
        g_kgy_x11.XSync(dpy, 0);
      } else {
        g_kgy_x11.XFlush(dpy);
      }
      last_ack = req;
      __sync_lock_test_and_set(&g_kgy_clip_claim_ack, last_ack);
    }
    while (g_kgy_x11.XPending(dpy) > 0) {
      KgyXEvent ev;
      memset(&ev, 0, sizeof(ev));
      g_kgy_x11.XNextEvent(dpy, &ev);
      if (ev.type == KGY_X_SELECTION_REQUEST) {
        pthread_mutex_lock(&g_kgy_clip_mu);
        kgy_x11_handle_selection_request(dpy, &ev.xselectionrequest);
        pthread_mutex_unlock(&g_kgy_clip_mu);
      }
    }
    struct pollfd pfd;
    pfd.fd = g_kgy_x11.XConnectionNumber(dpy);
    pfd.events = POLLIN;
    pfd.revents = 0;
    (void)poll(&pfd, 1, 10);
  }
  return NULL;
}

static void kgy_x11_ensure_clip_owner_claimed(void) {
  if (!getenv("DISPLAY") || !kgy_load_x11() || !g_kgy_x11.XSetSelectionOwner) {
    return;
  }
  int32_t target = __sync_add_and_fetch(&g_kgy_clip_claim_req, 1);
  if (!g_kgy_clip_thread_started) {
    g_kgy_clip_thread_started = 1;
    pthread_t th;
    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
    if (pthread_create(&th, &attr, kgy_x11_clip_owner_thread, NULL) != 0) {
      g_kgy_clip_thread_started = 0;
      pthread_attr_destroy(&attr);
      return;
    }
    pthread_attr_destroy(&attr);
  }
  double deadline = kgy_monotonic_ms() + 150.0;
  while (__sync_fetch_and_add(&g_kgy_clip_claim_ack, 0) < target &&
         kgy_monotonic_ms() < deadline) {
    struct pollfd dummy;
    (void)poll(&dummy, 0, 2);
  }
}

static moonbit_bytes_t kgy_x11_read_clipboard_from_display(void *dpy, KgyXID xwin) {
  if (!dpy || !xwin || !g_kgy_x11.XGetSelectionOwner || !g_kgy_x11.XConvertSelection ||
      !g_kgy_x11.XGetWindowProperty || !g_kgy_x11.XDeleteProperty || !g_kgy_x11.XFree) {
    return moonbit_make_bytes(0, 0);
  }
  KgyAtom a_clip = g_kgy_x11.XInternAtom(dpy, "CLIPBOARD", 0);
  KgyAtom owner = g_kgy_x11.XGetSelectionOwner(dpy, a_clip);
  if (owner == KGY_X_NONE) {
    return moonbit_make_bytes(0, 0);
  }
  if (owner == xwin) {
    pthread_mutex_lock(&g_kgy_clip_mu);
    moonbit_bytes_t out = moonbit_make_bytes(g_kgy_clip_len, 0);
    if (g_kgy_clip_len > 0 && g_kgy_clip_buf) {
      memcpy((char *)out, g_kgy_clip_buf, (size_t)g_kgy_clip_len);
    }
    pthread_mutex_unlock(&g_kgy_clip_mu);
    return out;
  }
  KgyAtom a_utf8 = g_kgy_x11.XInternAtom(dpy, "UTF8_STRING", 0);
  KgyAtom a_prop = g_kgy_x11.XInternAtom(dpy, "KAGUYA_CLIPBOARD_DATA", 0);
  KgyAtom targets[2] = { a_utf8, KGY_XA_STRING };
  for (int attempt = 0; attempt < 2; attempt++) {
    g_kgy_x11.XDeleteProperty(dpy, xwin, a_prop);
    g_kgy_x11.XConvertSelection(dpy, a_clip, targets[attempt], a_prop, xwin, KGY_X_CURRENT_TIME);
    g_kgy_x11.XFlush(dpy);
    double deadline = kgy_monotonic_ms() + 250.0;
    int got_notify = 0;
    KgyAtom notify_prop = KGY_X_NONE;
    while (kgy_monotonic_ms() < deadline) {
      while (g_kgy_x11.XPending(dpy) > 0) {
        KgyXEvent ev;
        memset(&ev, 0, sizeof(ev));
        g_kgy_x11.XNextEvent(dpy, &ev);
        if (ev.type == KGY_X_SELECTION_NOTIFY && ev.xselection.selection == a_clip) {
          got_notify = 1;
          notify_prop = ev.xselection.property;
          break;
        } else if (ev.type == KGY_X_SELECTION_REQUEST) {
          pthread_mutex_lock(&g_kgy_clip_mu);
          kgy_x11_handle_selection_request(dpy, &ev.xselectionrequest);
          pthread_mutex_unlock(&g_kgy_clip_mu);
        }
      }
      if (got_notify) break;
      struct pollfd pfd;
      pfd.fd = g_kgy_x11.XConnectionNumber(dpy);
      pfd.events = POLLIN;
      pfd.revents = 0;
      (void)poll(&pfd, 1, 15);
    }
    if (got_notify && notify_prop != KGY_X_NONE) {
      KgyAtom actual_type = KGY_X_NONE;
      int actual_fmt = 0;
      unsigned long nitems = 0;
      unsigned long bytes_after = 0;
      unsigned char *data = NULL;
      int rc = g_kgy_x11.XGetWindowProperty(
        dpy, xwin, notify_prop, 0L, 4L * 1024L * 1024L, 1,
        KGY_X_ANY_PROPERTY_TYPE, &actual_type, &actual_fmt, &nitems, &bytes_after, &data
      );
      if (rc == 0 && data && actual_fmt == 8) {
        int32_t out_len = (int32_t)nitems;
        /* Some X11/XWayland owners include trailing NUL bytes in UTF8_STRING properties. */
        while (out_len > 0 && data[out_len - 1] == '\0') {
          out_len--;
        }
        moonbit_bytes_t out = moonbit_make_bytes(out_len, 0);
        if (out_len > 0) {
          memcpy((char *)out, data, (size_t)out_len);
        }
        g_kgy_x11.XFree(data);
        return out;
      }
      if (data) g_kgy_x11.XFree(data);
    }
  }
  return moonbit_make_bytes(0, 0);
}
#endif

MOONBIT_FFI_EXPORT int32_t kaguya_clipboard_set_utf8(moonbit_bytes_t utf8) {
  int32_t len = (int32_t)Moonbit_array_length(utf8);
#if defined(__linux__)
  pthread_mutex_lock(&g_kgy_clip_mu);
  kgy_clip_store_fallback((const char *)utf8, len);
  pthread_mutex_unlock(&g_kgy_clip_mu);
#else
  kgy_clip_store_fallback((const char *)utf8, len);
#endif
#if defined(_WIN32)
  if (OpenClipboard(NULL)) {
    EmptyClipboard();
    int wlen = len > 0
      ? MultiByteToWideChar(CP_UTF8, 0, (const char *)utf8, len, NULL, 0)
      : 0;
    HGLOBAL hmem = GlobalAlloc(GMEM_MOVEABLE, (size_t)(wlen + 1) * sizeof(wchar_t));
    if (hmem) {
      wchar_t *dst = (wchar_t *)GlobalLock(hmem);
      if (dst) {
        if (wlen > 0) {
          MultiByteToWideChar(CP_UTF8, 0, (const char *)utf8, len, dst, wlen);
        }
        dst[wlen] = L'\0';
        GlobalUnlock(hmem);
        if (!SetClipboardData(CF_UNICODETEXT, hmem)) {
          GlobalFree(hmem);
        }
      } else {
        GlobalFree(hmem);
      }
    }
    CloseClipboard();
    return 1;
  }
#elif defined(__linux__)
  if (g_kgy_active_x11_win && !g_kgy_active_x11_win->headless &&
      g_kgy_active_x11_win->x_display && g_kgy_active_x11_win->x_window &&
      g_kgy_x11.ok && g_kgy_x11.XSetSelectionOwner) {
    KgyAtom a_clip = g_kgy_x11.XInternAtom(g_kgy_active_x11_win->x_display, "CLIPBOARD", 0);
    g_kgy_x11.XSetSelectionOwner(
      g_kgy_active_x11_win->x_display,
      a_clip,
      g_kgy_active_x11_win->x_window,
      KGY_X_CURRENT_TIME
    );
    g_kgy_x11.XFlush(g_kgy_active_x11_win->x_display);
    return 1;
  } else {
    kgy_x11_ensure_clip_owner_claimed();
  }
#elif defined(__APPLE__)
  (void)kgy_macos_clipboard_set_utf8((const char *)utf8, len);
#endif
  return 1;
}

MOONBIT_FFI_EXPORT moonbit_bytes_t kaguya_clipboard_get_utf8(void) {
#if defined(_WIN32)
  if (OpenClipboard(NULL)) {
    HANDLE hdata = GetClipboardData(CF_UNICODETEXT);
    if (hdata) {
      const wchar_t *wstr = (const wchar_t *)GlobalLock(hdata);
      if (wstr) {
        int wlen = (int)wcslen(wstr);
        int utf8_len = wlen > 0
          ? WideCharToMultiByte(CP_UTF8, 0, wstr, wlen, NULL, 0, NULL, NULL)
          : 0;
        moonbit_bytes_t out = moonbit_make_bytes(utf8_len, 0);
        if (utf8_len > 0) {
          WideCharToMultiByte(CP_UTF8, 0, wstr, wlen, (char *)out, utf8_len, NULL, NULL);
        }
        GlobalUnlock(hdata);
        CloseClipboard();
        return out;
      }
    }
    CloseClipboard();
  }
#elif defined(__linux__)
  if (g_kgy_active_x11_win && !g_kgy_active_x11_win->headless &&
      g_kgy_active_x11_win->x_display && g_kgy_active_x11_win->x_window &&
      g_kgy_x11.ok) {
    moonbit_bytes_t xout = kgy_x11_read_clipboard_from_display(
      g_kgy_active_x11_win->x_display, g_kgy_active_x11_win->x_window
    );
    if (Moonbit_array_length(xout) > 0) return xout;
  } else if (getenv("DISPLAY") && kgy_load_x11()) {
    void *dpy = g_kgy_x11.XOpenDisplay(NULL);
    if (dpy) {
      int scr = g_kgy_x11.XDefaultScreen(dpy);
      KgyXID root = g_kgy_x11.XRootWindow(dpy, scr);
      KgyXID tmp = g_kgy_x11.XCreateSimpleWindow(dpy, root, 0, 0, 1, 1, 0, 0, 0);
      moonbit_bytes_t xout = tmp
        ? kgy_x11_read_clipboard_from_display(dpy, tmp)
        : moonbit_make_bytes(0, 0);
      if (tmp) g_kgy_x11.XDestroyWindow(dpy, tmp);
      g_kgy_x11.XCloseDisplay(dpy);
      if (Moonbit_array_length(xout) > 0) return xout;
    }
  }
#elif defined(__APPLE__)
  int32_t mac_len = 0;
  char *mac_str = kgy_macos_clipboard_get_utf8(&mac_len);
  if (mac_str) {
    moonbit_bytes_t mout = moonbit_make_bytes(mac_len, 0);
    if (mac_len > 0) memcpy((char *)mout, mac_str, (size_t)mac_len);
    free(mac_str);
    return mout;
  }
#endif
  moonbit_bytes_t out = moonbit_make_bytes(g_kgy_clip_len, 0);
  if (g_kgy_clip_len > 0 && g_kgy_clip_buf) {
    memcpy((char *)out, g_kgy_clip_buf, (size_t)g_kgy_clip_len);
  }
  return out;
}

MOONBIT_FFI_EXPORT int32_t kaguya_sys_prefers_dark_theme(void) {
  return kgy_system_prefers_dark_theme();
}

MOONBIT_FFI_EXPORT void kaguya_win_set_dark_titlebar(
  KgyNativeWindow *win,
  int32_t dark
) {
#if defined(_WIN32)
  if (!win || !win->hwnd) return;
  HMODULE dwm = LoadLibraryW(L"dwmapi.dll");
  if (!dwm) return;
  KgyDwmSetWindowAttributeFn p_set_attr =
    (KgyDwmSetWindowAttributeFn)(void *)GetProcAddress(
      dwm,
      "DwmSetWindowAttribute"
    );
  if (p_set_attr) {
    BOOL val = dark ? TRUE : FALSE;
    if (FAILED(p_set_attr(win->hwnd, 20, &val, sizeof(val)))) {
      /* Fallback for older Windows 10 1809/1903 builds */
      p_set_attr(win->hwnd, 19, &val, sizeof(val));
    }
  }
  FreeLibrary(dwm);
#elif defined(__APPLE__)
  kgy_macos_win_set_dark_titlebar(win, dark);
#else
  (void)win;
  (void)dark;
#endif
}

MOONBIT_FFI_EXPORT moonbit_bytes_t kaguya_metal_offscreen_render_rgba(
  int32_t w,
  int32_t h,
  float bg_r,
  float bg_g,
  float bg_b,
  float bg_a,
  int32_t r8_w,
  int32_t r8_h,
  moonbit_bytes_t r8_pixels,
  int32_t rgba_w,
  int32_t rgba_h,
  moonbit_bytes_t rgba_pixels,
  uint8_t *quad_bytes,
  int32_t quad_count
) {
#if defined(__APPLE__)
  if (w <= 0 || h <= 0) return moonbit_make_bytes(0, 0);
  int32_t r8_len = (int32_t)Moonbit_array_length(r8_pixels);
  int32_t rgba_len = (int32_t)Moonbit_array_length(rgba_pixels);
  int32_t qb_len = (int32_t)Moonbit_array_length(quad_bytes);
  if (quad_count > 0 && qb_len < quad_count * KGY_GPU_QUAD_STRIDE) {
    return moonbit_make_bytes(0, 0);
  }
  const uint8_t *r8_ptr = (r8_w > 0 && r8_h > 0 && r8_len >= r8_w * r8_h) ? (const uint8_t *)r8_pixels : NULL;
  const uint8_t *rgba_ptr = (rgba_w > 0 && rgba_h > 0 && rgba_len >= rgba_w * rgba_h * 4) ? (const uint8_t *)rgba_pixels : NULL;
  uint8_t *rgba_out = NULL;
  if (!kgy_macos_metal_offscreen_render_rgba(
        w, h, bg_r, bg_g, bg_b, bg_a,
        r8_w, r8_h, r8_ptr,
        rgba_w, rgba_h, rgba_ptr,
        quad_count > 0 ? quad_bytes : NULL, quad_count,
        &rgba_out) || !rgba_out) {
    return moonbit_make_bytes(0, 0);
  }
  int32_t byte_len = w * h * 4;
  moonbit_bytes_t out = moonbit_make_bytes(byte_len, 0);
  memcpy((uint8_t *)out, rgba_out, (size_t)byte_len);
  free(rgba_out);
  return out;
#else
  (void)w; (void)h; (void)bg_r; (void)bg_g; (void)bg_b; (void)bg_a;
  (void)r8_w; (void)r8_h; (void)r8_pixels;
  (void)rgba_w; (void)rgba_h; (void)rgba_pixels;
  (void)quad_bytes; (void)quad_count;
  return moonbit_make_bytes(0, 0);
#endif
}

MOONBIT_FFI_EXPORT uint64_t kaguya_process_resident_memory_bytes(void) {
#if defined(__APPLE__)
  return kgy_macos_resident_memory_bytes();
#else
  return 0ULL;
#endif
}
