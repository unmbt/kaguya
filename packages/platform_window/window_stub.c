#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#if defined(__SSE2__) || defined(_M_X64) || (defined(_M_IX86_FP) && _M_IX86_FP >= 2)
#include <emmintrin.h>
#endif
#include "moonbit.h"
#include "kaguya_window_internal.h"

#if defined(_WIN32)
#include <imm.h>
#include <shellapi.h>
#include <ole2.h>
#ifndef TME_NONCLIENT
#define TME_NONCLIENT 0x00000010
#endif
#ifndef WM_NCMOUSELEAVE
#define WM_NCMOUSELEAVE 0x02A2
#endif
#ifndef WM_MOUSELEAVE
#define WM_MOUSELEAVE 0x02A3
#endif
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
#include <sys/ipc.h>
#include <sys/shm.h>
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
  int32_t i = 0;
#if defined(__SSE2__) || defined(_M_X64) || (defined(_M_IX86_FP) && _M_IX86_FP >= 2)
  const __m128i mask_ga = _mm_set1_epi32((int)0xFF00FF00U);
  const __m128i mask_r  = _mm_set1_epi32(0x000000FF);
  const __m128i mask_b  = _mm_set1_epi32(0x00FF0000);
  for (; i + 4 <= pixel_count; i += 4) {
    __m128i v = _mm_loadu_si128((const __m128i *)(src + i * 4));
    __m128i ga = _mm_and_si128(v, mask_ga);
    __m128i r_to_b = _mm_slli_epi32(_mm_and_si128(v, mask_r), 16);
    __m128i b_to_r = _mm_srli_epi32(_mm_and_si128(v, mask_b), 16);
    __m128i out = _mm_or_si128(ga, _mm_or_si128(r_to_b, b_to_r));
    _mm_storeu_si128((__m128i *)(dst + i * 4), out);
  }
#endif
  for (; i < pixel_count; i++) {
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
typedef struct {
  int cxLeftWidth;
  int cxRightWidth;
  int cyTopHeight;
  int cyBottomHeight;
} KgyDwmMargins;
typedef HRESULT(WINAPI *KgyDwmExtendFrameIntoClientAreaFn)(HWND, const KgyDwmMargins *);

static uint32_t kgy_rgb_to_colorref(uint32_t rgb) {
  uint32_t r = (rgb >> 16) & 0xFFU;
  uint32_t g = (rgb >> 8) & 0xFFU;
  uint32_t b = rgb & 0xFFU;
  return (b << 16) | (g << 8) | r;
}

static KgyDwmSetWindowAttributeFn g_kgy_dwm_set_attr = NULL;
static KgyDwmExtendFrameIntoClientAreaFn g_kgy_dwm_extend = NULL;
static int g_kgy_dwm_loaded = 0;

static void kgy_win32_load_dwm(void) {
  if (g_kgy_dwm_loaded) return;
  g_kgy_dwm_loaded = 1;
  HMODULE dwm = LoadLibraryW(L"dwmapi.dll");
  if (!dwm) return;
  g_kgy_dwm_set_attr =
    (KgyDwmSetWindowAttributeFn)(void *)GetProcAddress(dwm, "DwmSetWindowAttribute");
  g_kgy_dwm_extend =
    (KgyDwmExtendFrameIntoClientAreaFn)(void *)GetProcAddress(dwm, "DwmExtendFrameIntoClientArea");
}

static KgyRegOpenKeyExWFn g_kgy_reg_open = NULL;
static KgyRegQueryValueExWFn g_kgy_reg_query = NULL;
static KgyRegCloseKeyFn g_kgy_reg_close = NULL;
static int g_kgy_advapi_loaded = 0;

static void kgy_win32_load_advapi(void) {
  if (g_kgy_advapi_loaded) return;
  g_kgy_advapi_loaded = 1;
  HMODULE adv = LoadLibraryW(L"advapi32.dll");
  if (!adv) return;
  g_kgy_reg_open =
    (KgyRegOpenKeyExWFn)(void *)GetProcAddress(adv, "RegOpenKeyExW");
  g_kgy_reg_query =
    (KgyRegQueryValueExWFn)(void *)GetProcAddress(adv, "RegQueryValueExW");
  g_kgy_reg_close =
    (KgyRegCloseKeyFn)(void *)GetProcAddress(adv, "RegCloseKey");
}

static uint32_t kgy_system_accent_color(void);
static int32_t kgy_system_color_prevalence(void);

static void kgy_win32_apply_dwm_frame_style(KgyNativeWindow *win) {
  if (!win || !win->hwnd) return;
  kgy_win32_load_dwm();
  KgyDwmSetWindowAttributeFn p_set_attr = g_kgy_dwm_set_attr;
  if (p_set_attr) {
    /* DWMWA_WINDOW_CORNER_PREFERENCE = 33 (1=DONOTROUND, 2=ROUND) */
    /* DWMWA_BORDER_COLOR = 34 (0xFFFFFFFF=DEFAULT, 0xFFFFFFFE=NONE, or COLORREF 0x00BBGGRR) */
    if (win->frame_style == 1) {
      DWORD corner = 1;
      DWORD border = 0xFFFFFFFEU;
      (void)p_set_attr(win->hwnd, 33, &corner, sizeof(corner));
      (void)p_set_attr(win->hwnd, 34, &border, sizeof(border));
    } else if (win->frame_style == 2) {
      DWORD corner = (win->frame_radius > 0.5f) ? 2U : 1U;
      uint32_t rgb = win->is_focused ? win->frame_focused_rgb : win->frame_unfocused_rgb;
      DWORD border = (DWORD)kgy_rgb_to_colorref(rgb);
      (void)p_set_attr(win->hwnd, 33, &corner, sizeof(corner));
      (void)p_set_attr(win->hwnd, 34, &border, sizeof(border));
    } else {
      if (win->title_bar_style != 0) {
        DWORD corner = 2;
        (void)p_set_attr(win->hwnd, 33, &corner, sizeof(corner));
      }
      DWORD border = 0xFFFFFFFFU;
      if (win->is_focused && kgy_system_color_prevalence() != 0) {
        border = (DWORD)kgy_rgb_to_colorref(kgy_system_accent_color());
      }
      (void)p_set_attr(win->hwnd, 34, &border, sizeof(border));
    }
  }
}

static void kgy_win32_apply_frameless_dwm(KgyNativeWindow *win) {
  if (!win || !win->hwnd) return;
  kgy_win32_load_dwm();
  KgyDwmSetWindowAttributeFn p_set_attr = g_kgy_dwm_set_attr;
  KgyDwmExtendFrameIntoClientAreaFn p_extend = g_kgy_dwm_extend;
  if (win->title_bar_style != 0 && p_extend) {
    /* 1px bottom margin preserves native DWM drop shadow and Win11 rounded corners on frameless windows. */
    KgyDwmMargins m = (win->window_backdrop != 0) ? (KgyDwmMargins){ -1, -1, -1, -1 } : (KgyDwmMargins){ 0, 0, 0, 1 };
    (void)p_extend(win->hwnd, &m);
  }
  if (p_set_attr) {
    /* DWMWA_SYSTEMBACKDROP_TYPE = 38: 1=None, 2=Mica, 3=Acrylic */
    DWORD sb = 1;
    if (win->window_backdrop == 1) sb = 2;
    else if (win->window_backdrop == 2) sb = 3;
    (void)p_set_attr(win->hwnd, 38, &sb, sizeof(sb));
  }
  kgy_win32_apply_dwm_frame_style(win);
}

static LRESULT kgy_win32_hit_test_frameless(KgyNativeWindow *win, HWND hwnd, LPARAM lp) {
  POINT pt;
  pt.x = (int)(short)LOWORD(lp);
  pt.y = (int)(short)HIWORD(lp);
  RECT wr;
  if (!GetWindowRect(hwnd, &wr)) return HTCLIENT;
  if (!IsZoomed(hwnd)) {
    int bx = GetSystemMetrics(SM_CXSIZEFRAME) + GetSystemMetrics(SM_CXPADDEDBORDER);
    int by = GetSystemMetrics(SM_CYSIZEFRAME) + GetSystemMetrics(SM_CXPADDEDBORDER);
    if (bx < 6) bx = 6;
    if (by < 6) by = 6;
    int on_left = pt.x >= wr.left && pt.x < wr.left + bx;
    int on_right = pt.x <= wr.right && pt.x > wr.right - bx;
    int on_top = pt.y >= wr.top && pt.y < wr.top + by;
    int on_bottom = pt.y <= wr.bottom && pt.y > wr.bottom - by;
    if (on_top && on_left) return HTTOPLEFT;
    if (on_top && on_right) return HTTOPRIGHT;
    if (on_bottom && on_left) return HTBOTTOMLEFT;
    if (on_bottom && on_right) return HTBOTTOMRIGHT;
    if (on_left) return HTLEFT;
    if (on_right) return HTRIGHT;
    if (on_top) return HTTOP;
    if (on_bottom) return HTBOTTOM;
  }
  POINT cpt = pt;
  ScreenToClient(hwnd, &cpt);
  float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
  float lx = (float)cpt.x / sc;
  float ly = (float)cpt.y / sc;
  for (int32_t i = 0; i < win->hit_region_count; i++) {
    const KgyHitRegion *r = &win->hit_regions[i];
    if (lx >= r->x && lx <= r->x + r->w && ly >= r->y && ly <= r->y + r->h) {
      if (r->kind == 4) return HTMAXBUTTON;
      if (r->kind == 1) return HTCAPTION;
      return HTCLIENT;
    }
  }
  return HTCLIENT;
}

static int32_t kgy_system_prefers_dark_theme(void) {
  kgy_win32_load_advapi();
  KgyRegOpenKeyExWFn p_open = g_kgy_reg_open;
  KgyRegQueryValueExWFn p_query = g_kgy_reg_query;
  KgyRegCloseKeyFn p_close = g_kgy_reg_close;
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
  return is_dark;
}

static uint32_t kgy_system_accent_color(void) {
  kgy_win32_load_advapi();
  KgyRegOpenKeyExWFn p_open = g_kgy_reg_open;
  KgyRegQueryValueExWFn p_query = g_kgy_reg_query;
  KgyRegCloseKeyFn p_close = g_kgy_reg_close;
  uint32_t rgb = 0x007C7CF8U;
  if (p_open && p_query && p_close) {
    HKEY hkey = NULL;
    if (p_open(
          HKEY_CURRENT_USER,
          L"Software\\Microsoft\\Windows\\DWM",
          0,
          KEY_READ,
          &hkey) == ERROR_SUCCESS && hkey) {
      DWORD val = 0;
      DWORD type = 0;
      DWORD cb = sizeof(val);
      if (p_query(hkey, L"AccentColor", NULL, &type, (LPBYTE)&val, &cb) ==
            ERROR_SUCCESS &&
          type == REG_DWORD) {
        /* AccentColor is 0xAABBGGRR -> convert to 0x00RRGGBB */
        uint32_t r = (uint32_t)(val & 0xFFU);
        uint32_t g = (uint32_t)((val >> 8) & 0xFFU);
        uint32_t b = (uint32_t)((val >> 16) & 0xFFU);
        rgb = (r << 16) | (g << 8) | b;
      } else {
        cb = sizeof(val);
        if (p_query(hkey, L"ColorizationColor", NULL, &type, (LPBYTE)&val, &cb) ==
              ERROR_SUCCESS &&
            type == REG_DWORD) {
          /* ColorizationColor is 0xAARRGGBB */
          rgb = (uint32_t)(val & 0x00FFFFFFU);
        }
      }
      p_close(hkey);
    }
  }
  return rgb;
}

static int32_t kgy_system_color_prevalence(void) {
  kgy_win32_load_advapi();
  KgyRegOpenKeyExWFn p_open = g_kgy_reg_open;
  KgyRegQueryValueExWFn p_query = g_kgy_reg_query;
  KgyRegCloseKeyFn p_close = g_kgy_reg_close;
  int32_t enabled = 0;
  if (p_open && p_query && p_close) {
    HKEY hkey = NULL;
    if (p_open(
          HKEY_CURRENT_USER,
          L"Software\\Microsoft\\Windows\\DWM",
          0,
          KEY_READ,
          &hkey) == ERROR_SUCCESS && hkey) {
      DWORD val = 0;
      DWORD type = 0;
      DWORD cb = sizeof(val);
      if (p_query(hkey, L"ColorPrevalence", NULL, &type, (LPBYTE)&val, &cb) ==
            ERROR_SUCCESS &&
          type == REG_DWORD) {
        enabled = (val != 0) ? 1 : 0;
      }
      p_close(hkey);
    }
  }
  return enabled;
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

static uint32_t kgy_system_accent_color(void) {
  static int cached = 0;
  static uint32_t cached_rgb = 0x007C7CF8U;
  if (cached) return cached_rgb;
  cached = 1;
  const char *home = getenv("HOME");
  if (home && *home) {
    char path[512];
    snprintf(path, sizeof(path), "%s/.config/kdeglobals", home);
    FILE *fp = fopen(path, "r");
    if (fp) {
      char line[256];
      uint32_t found = 0x007C7CF8U;
      while (fgets(line, sizeof(line), fp)) {
        const char *p = line;
        while (*p == ' ' || *p == '\t') p++;
        if (strncmp(p, "AccentColor=", 12) == 0) {
          int r = 0, g = 0, b = 0;
          if (sscanf(p + 12, "%d,%d,%d", &r, &g, &b) == 3) {
            if (r < 0) r = 0;
            else if (r > 255) r = 255;
            if (g < 0) g = 0;
            else if (g > 255) g = 255;
            if (b < 0) b = 0;
            else if (b > 255) b = 255;
            found = ((uint32_t)r << 16) | ((uint32_t)g << 8) | (uint32_t)b;
            break;
          }
        }
      }
      fclose(fp);
      cached_rgb = found;
      return found;
    }
  }
  return cached_rgb;
}
#elif defined(__APPLE__)
static int32_t kgy_system_prefers_dark_theme(void) {
  return kgy_macos_system_prefers_dark_theme();
}

static uint32_t kgy_system_accent_color(void) {
  return 0x007C7CF8U;
}
#else
static int32_t kgy_system_prefers_dark_theme(void) {
  return 0;
}

static uint32_t kgy_system_accent_color(void) {
  return 0x007C7CF8U;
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

static void kgy_win32_apply_ime_rect(KgyNativeWindow *win, HIMC himc) {
  if (!win || !himc) return;
  float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
  LONG cx = (LONG)(win->ime_x * sc);
  LONG cy = (LONG)(win->ime_y * sc);
  LONG cw = (LONG)((win->ime_w > 0.0f ? win->ime_w : 1.0f) * sc);
  LONG ch = (LONG)((win->ime_h > 0.0f ? win->ime_h : 20.0f) * sc);
  COMPOSITIONFORM cf;
  memset(&cf, 0, sizeof(cf));
  cf.dwStyle = CFS_POINT;
  cf.ptCurrentPos.x = cx;
  cf.ptCurrentPos.y = cy;
  ImmSetCompositionWindow(himc, &cf);
  CANDIDATEFORM cand;
  memset(&cand, 0, sizeof(cand));
  cand.dwIndex = 0;
  cand.dwStyle = CFS_EXCLUDE;
  cand.ptCurrentPos.x = cx;
  cand.ptCurrentPos.y = cy + ch;
  cand.rcArea.left = cx;
  cand.rcArea.top = cy;
  cand.rcArea.right = cx + cw;
  cand.rcArea.bottom = cy + ch + (LONG)(4.0f * sc);
  ImmSetCandidateWindow(himc, &cand);
}

/* ========================================================================= */
/* Win32 Native File Drag-and-Drop (OLE IDropTarget + WM_DROPFILES fallback) */
/* Dynamic ole32.dll / shell32.dll loading: zero extra linker flags required */
/* ========================================================================= */

typedef HRESULT(WINAPI *KgyOleInitializeFn)(LPVOID);
typedef void(WINAPI *KgyOleUninitializeFn)(void);
typedef HRESULT(WINAPI *KgyRegisterDragDropFn)(HWND, LPDROPTARGET);
typedef HRESULT(WINAPI *KgyRevokeDragDropFn)(HWND);
typedef void(WINAPI *KgyReleaseStgMediumFn)(LPSTGMEDIUM);
typedef void(WINAPI *KgyDragAcceptFilesFn)(HWND, BOOL);
typedef UINT(WINAPI *KgyDragQueryFileWFn)(HDROP, UINT, LPWSTR, UINT);
typedef BOOL(WINAPI *KgyDragQueryPointFn)(HDROP, LPPOINT);
typedef void(WINAPI *KgyDragFinishFn)(HDROP);
typedef BOOL(WINAPI *KgyChangeWindowMessageFilterExFn)(HWND, UINT, DWORD, PVOID);

typedef struct {
  int loaded;
  HMODULE ole32;
  HMODULE shell32;
  KgyOleInitializeFn OleInitialize;
  KgyOleUninitializeFn OleUninitialize;
  KgyRegisterDragDropFn RegisterDragDrop;
  KgyRevokeDragDropFn RevokeDragDrop;
  KgyReleaseStgMediumFn ReleaseStgMedium;
  KgyDragAcceptFilesFn DragAcceptFiles;
  KgyDragQueryFileWFn DragQueryFileW;
  KgyDragQueryPointFn DragQueryPoint;
  KgyDragFinishFn DragFinish;
} KgyWin32DndApi;

static KgyWin32DndApi g_kgy_dnd = { 0 };

static void kgy_win32_load_dnd_api(void) {
  if (g_kgy_dnd.loaded) return;
  g_kgy_dnd.loaded = 1;
  g_kgy_dnd.ole32 = LoadLibraryW(L"ole32.dll");
  if (g_kgy_dnd.ole32) {
    g_kgy_dnd.OleInitialize =
      (KgyOleInitializeFn)(void *)GetProcAddress(g_kgy_dnd.ole32, "OleInitialize");
    g_kgy_dnd.OleUninitialize =
      (KgyOleUninitializeFn)(void *)GetProcAddress(g_kgy_dnd.ole32, "OleUninitialize");
    g_kgy_dnd.RegisterDragDrop =
      (KgyRegisterDragDropFn)(void *)GetProcAddress(g_kgy_dnd.ole32, "RegisterDragDrop");
    g_kgy_dnd.RevokeDragDrop =
      (KgyRevokeDragDropFn)(void *)GetProcAddress(g_kgy_dnd.ole32, "RevokeDragDrop");
    g_kgy_dnd.ReleaseStgMedium =
      (KgyReleaseStgMediumFn)(void *)GetProcAddress(g_kgy_dnd.ole32, "ReleaseStgMedium");
  }
  g_kgy_dnd.shell32 = LoadLibraryW(L"shell32.dll");
  if (g_kgy_dnd.shell32) {
    g_kgy_dnd.DragAcceptFiles =
      (KgyDragAcceptFilesFn)(void *)GetProcAddress(g_kgy_dnd.shell32, "DragAcceptFiles");
    g_kgy_dnd.DragQueryFileW =
      (KgyDragQueryFileWFn)(void *)GetProcAddress(g_kgy_dnd.shell32, "DragQueryFileW");
    g_kgy_dnd.DragQueryPoint =
      (KgyDragQueryPointFn)(void *)GetProcAddress(g_kgy_dnd.shell32, "DragQueryPoint");
    g_kgy_dnd.DragFinish =
      (KgyDragFinishFn)(void *)GetProcAddress(g_kgy_dnd.shell32, "DragFinish");
  }
}

static char *kgy_win32_extract_hdrop_paths(
  HDROP hdrop,
  int32_t *out_len,
  uint32_t *out_count
) {
  if (out_len) *out_len = 0;
  if (out_count) *out_count = 0;
  kgy_win32_load_dnd_api();
  if (!hdrop || !g_kgy_dnd.DragQueryFileW) return NULL;
  UINT count = g_kgy_dnd.DragQueryFileW(hdrop, 0xFFFFFFFFU, NULL, 0);
  if (count == 0) return NULL;

  size_t cap = 256;
  size_t len = 0;
  char *joined = (char *)malloc(cap);
  if (!joined) return NULL;
  uint32_t added = 0;

  for (UINT i = 0; i < count; i++) {
    UINT wlen = g_kgy_dnd.DragQueryFileW(hdrop, i, NULL, 0);
    if (wlen == 0) continue;
    wchar_t *wbuf = (wchar_t *)malloc(((size_t)wlen + 1) * sizeof(wchar_t));
    if (!wbuf) continue;
    UINT got = g_kgy_dnd.DragQueryFileW(hdrop, i, wbuf, wlen + 1);
    if (got > 0) {
      int u8len = WideCharToMultiByte(CP_UTF8, 0, wbuf, (int)got, NULL, 0, NULL, NULL);
      if (u8len > 0) {
        size_t need = len + (added > 0 ? 1 : 0) + (size_t)u8len + 1;
        if (need > cap) {
          size_t next_cap = cap * 2;
          while (next_cap < need) next_cap *= 2;
          char *grown = (char *)realloc(joined, next_cap);
          if (!grown) {
            free(wbuf);
            free(joined);
            return NULL;
          }
          joined = grown;
          cap = next_cap;
        }
        if (added > 0) {
          joined[len++] = '\n';
        }
        WideCharToMultiByte(CP_UTF8, 0, wbuf, (int)got, joined + len, u8len, NULL, NULL);
        len += (size_t)u8len;
        joined[len] = '\0';
        added++;
      }
    }
    free(wbuf);
  }
  if (added == 0) {
    free(joined);
    return NULL;
  }
  if (out_len) *out_len = (int32_t)len;
  if (out_count) *out_count = added;
  return joined;
}

static const GUID KGY_IID_IUnknown_VAL = {
  0x00000000U, 0x0000U, 0x0000U,
  { 0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x46 }
};

static const GUID KGY_IID_IDropTarget_VAL = {
  0x00000122U, 0x0000U, 0x0000U,
  { 0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x46 }
};

typedef struct {
  IDropTarget iface;
  LONG ref_count;
  KgyNativeWindow *win;
  int accept_files;
} KgyWin32DropTarget;

static int kgy_win32_dataobj_has_hdrop(IDataObject *pDataObj) {
  if (!pDataObj || !pDataObj->lpVtbl || !pDataObj->lpVtbl->QueryGetData) {
    return 0;
  }
  FORMATETC fmt;
  memset(&fmt, 0, sizeof(fmt));
  fmt.cfFormat = CF_HDROP;
  fmt.ptd = NULL;
  fmt.dwAspect = DVASPECT_CONTENT;
  fmt.lindex = -1;
  fmt.tymed = TYMED_HGLOBAL;
  return pDataObj->lpVtbl->QueryGetData(pDataObj, &fmt) == S_OK ? 1 : 0;
}

static void kgy_win32_pointl_to_logical(
  KgyNativeWindow *win,
  POINTL pt,
  float *out_x,
  float *out_y
) {
  POINT cpt;
  cpt.x = pt.x;
  cpt.y = pt.y;
  if (win && win->hwnd) {
    ScreenToClient(win->hwnd, &cpt);
  }
  float sc = (win && win->scale_factor > 0.0f) ? win->scale_factor : 1.0f;
  *out_x = (float)cpt.x / sc;
  *out_y = (float)cpt.y / sc;
}

static HRESULT STDMETHODCALLTYPE kgy_dt_query_interface(
  IDropTarget *This,
  REFIID riid,
  void **ppvObject
) {
  if (!ppvObject) return E_POINTER;
  *ppvObject = NULL;
  if (!riid) return E_INVALIDARG;
  if (memcmp(riid, &KGY_IID_IUnknown_VAL, sizeof(GUID)) == 0 ||
      memcmp(riid, &KGY_IID_IDropTarget_VAL, sizeof(GUID)) == 0) {
    *ppvObject = This;
    This->lpVtbl->AddRef(This);
    return S_OK;
  }
  return E_NOINTERFACE;
}

static ULONG STDMETHODCALLTYPE kgy_dt_add_ref(IDropTarget *This) {
  KgyWin32DropTarget *dt = (KgyWin32DropTarget *)This;
  return (ULONG)InterlockedIncrement(&dt->ref_count);
}

static ULONG STDMETHODCALLTYPE kgy_dt_release(IDropTarget *This) {
  KgyWin32DropTarget *dt = (KgyWin32DropTarget *)This;
  LONG r = InterlockedDecrement(&dt->ref_count);
  if (r <= 0) {
    free(dt);
    return 0;
  }
  return (ULONG)r;
}

static HRESULT STDMETHODCALLTYPE kgy_dt_drag_enter(
  IDropTarget *This,
  IDataObject *pDataObj,
  DWORD grfKeyState,
  POINTL pt,
  DWORD *pdwEffect
) {
  (void)grfKeyState;
  KgyWin32DropTarget *dt = (KgyWin32DropTarget *)This;
  dt->accept_files = kgy_win32_dataobj_has_hdrop(pDataObj);
  if (pdwEffect) {
    *pdwEffect = dt->accept_files ? DROPEFFECT_COPY : DROPEFFECT_NONE;
  }
  if (dt->accept_files && dt->win && dt->win->hwnd) {
    float lx = 0.0f, ly = 0.0f;
    kgy_win32_pointl_to_logical(dt->win, pt, &lx, &ly);
    kgy_queue_push(dt->win, KGY_EVT_FILE_DRAG_OVER, lx, ly, 0, kgy_win32_modifiers(), NULL, 0);
    kgy_win_wake_internal(dt->win);
  }
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_dt_drag_over(
  IDropTarget *This,
  DWORD grfKeyState,
  POINTL pt,
  DWORD *pdwEffect
) {
  (void)grfKeyState;
  KgyWin32DropTarget *dt = (KgyWin32DropTarget *)This;
  if (pdwEffect) {
    *pdwEffect = dt->accept_files ? DROPEFFECT_COPY : DROPEFFECT_NONE;
  }
  if (dt->accept_files && dt->win && dt->win->hwnd) {
    float lx = 0.0f, ly = 0.0f;
    kgy_win32_pointl_to_logical(dt->win, pt, &lx, &ly);
    kgy_queue_push(dt->win, KGY_EVT_FILE_DRAG_OVER, lx, ly, 0, kgy_win32_modifiers(), NULL, 0);
    kgy_win_wake_internal(dt->win);
  }
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_dt_drag_leave(IDropTarget *This) {
  KgyWin32DropTarget *dt = (KgyWin32DropTarget *)This;
  dt->accept_files = 0;
  if (dt->win) {
    kgy_queue_push(dt->win, KGY_EVT_FILE_DRAG_LEAVE, 0.0f, 0.0f, 0, 0, NULL, 0);
    kgy_win_wake_internal(dt->win);
  }
  return S_OK;
}

static HRESULT STDMETHODCALLTYPE kgy_dt_drop(
  IDropTarget *This,
  IDataObject *pDataObj,
  DWORD grfKeyState,
  POINTL pt,
  DWORD *pdwEffect
) {
  (void)grfKeyState;
  KgyWin32DropTarget *dt = (KgyWin32DropTarget *)This;
  dt->accept_files = 0;
  if (!dt->win || !dt->win->hwnd || !pDataObj || !pDataObj->lpVtbl || !pDataObj->lpVtbl->GetData) {
    if (pdwEffect) *pdwEffect = DROPEFFECT_NONE;
    return S_OK;
  }
  FORMATETC fmt;
  memset(&fmt, 0, sizeof(fmt));
  fmt.cfFormat = CF_HDROP;
  fmt.ptd = NULL;
  fmt.dwAspect = DVASPECT_CONTENT;
  fmt.lindex = -1;
  fmt.tymed = TYMED_HGLOBAL;
  STGMEDIUM stg;
  memset(&stg, 0, sizeof(stg));
  HRESULT hr = pDataObj->lpVtbl->GetData(pDataObj, &fmt, &stg);
  if (SUCCEEDED(hr) && stg.tymed == TYMED_HGLOBAL && stg.hGlobal) {
    int32_t u8_len = 0;
    uint32_t count = 0;
    char *paths = kgy_win32_extract_hdrop_paths((HDROP)stg.hGlobal, &u8_len, &count);
    if (paths && u8_len > 0) {
      float lx = 0.0f, ly = 0.0f;
      kgy_win32_pointl_to_logical(dt->win, pt, &lx, &ly);
      kgy_queue_push(
        dt->win,
        KGY_EVT_FILE_DROP,
        lx,
        ly,
        count,
        kgy_win32_modifiers(),
        paths,
        u8_len
      );
      kgy_win_wake_internal(dt->win);
      free(paths);
      if (pdwEffect) *pdwEffect = DROPEFFECT_COPY;
    } else {
      if (paths) free(paths);
      if (pdwEffect) *pdwEffect = DROPEFFECT_NONE;
    }
    if (g_kgy_dnd.ReleaseStgMedium) {
      g_kgy_dnd.ReleaseStgMedium(&stg);
    } else if (stg.pUnkForRelease == NULL && stg.hGlobal) {
      GlobalFree(stg.hGlobal);
    }
  } else {
    if (pdwEffect) *pdwEffect = DROPEFFECT_NONE;
  }
  return S_OK;
}

static IDropTargetVtbl g_kgy_drop_target_vtbl = {
  kgy_dt_query_interface,
  kgy_dt_add_ref,
  kgy_dt_release,
  kgy_dt_drag_enter,
  kgy_dt_drag_over,
  kgy_dt_drag_leave,
  kgy_dt_drop
};

static void kgy_win32_register_drop(KgyNativeWindow *win) {
  if (!win || !win->hwnd) return;
  kgy_win32_load_dnd_api();
  /* Allow WM_DROPFILES / WM_COPYDATA across UIPI when elevated. */
  HMODULE user32 = GetModuleHandleW(L"user32.dll");
  if (user32) {
    KgyChangeWindowMessageFilterExFn p_filter =
      (KgyChangeWindowMessageFilterExFn)(void *)GetProcAddress(
        user32,
        "ChangeWindowMessageFilterEx"
      );
    if (p_filter) {
      (void)p_filter(win->hwnd, WM_DROPFILES, 1 /* MSGFLT_ALLOW */, NULL);
      (void)p_filter(win->hwnd, WM_COPYDATA, 1 /* MSGFLT_ALLOW */, NULL);
      (void)p_filter(win->hwnd, 0x0049 /* WM_COPYGLOBALDATA */, 1 /* MSGFLT_ALLOW */, NULL);
    }
  }
  int ole_registered = 0;
  if (g_kgy_dnd.OleInitialize && g_kgy_dnd.RegisterDragDrop) {
    HRESULT hr_ole = g_kgy_dnd.OleInitialize(NULL);
    if (SUCCEEDED(hr_ole)) {
      win->win32_ole_inited = 1;
      KgyWin32DropTarget *dt = (KgyWin32DropTarget *)calloc(1, sizeof(KgyWin32DropTarget));
      if (dt) {
        dt->iface.lpVtbl = &g_kgy_drop_target_vtbl;
        dt->ref_count = 1;
        dt->win = win;
        dt->accept_files = 0;
        HRESULT hr_reg = g_kgy_dnd.RegisterDragDrop(win->hwnd, &dt->iface);
        if (SUCCEEDED(hr_reg)) {
          win->win32_drop_target = dt;
          ole_registered = 1;
        } else {
          dt->iface.lpVtbl->Release(&dt->iface);
        }
      }
    }
  }
  if (!ole_registered && g_kgy_dnd.DragAcceptFiles) {
    g_kgy_dnd.DragAcceptFiles(win->hwnd, TRUE);
  }
}

static void kgy_win32_unregister_drop(KgyNativeWindow *win) {
  if (!win) return;
  if (win->win32_drop_target) {
    KgyWin32DropTarget *dt = (KgyWin32DropTarget *)win->win32_drop_target;
    dt->win = NULL;
    if (win->hwnd && g_kgy_dnd.RevokeDragDrop) {
      (void)g_kgy_dnd.RevokeDragDrop(win->hwnd);
    }
    dt->iface.lpVtbl->Release(&dt->iface);
    win->win32_drop_target = NULL;
  }
  if (win->win32_ole_inited) {
    if (g_kgy_dnd.OleUninitialize) {
      g_kgy_dnd.OleUninitialize();
    }
    win->win32_ole_inited = 0;
  }
}

static HCURSOR kgy_win32_cursor_for(KgyNativeWindow *win, int32_t icon) {
  if (!win) return NULL;
  int32_t idx = (icon < 0 || icon > 11) ? 0 : icon;
  if (win->win32_cursors[idx]) {
    return win->win32_cursors[idx];
  }
  WORD res_id = 32512; /* IDC_ARROW */
  switch (idx) {
    case 0:
    case 1:
      res_id = 32512; /* IDC_ARROW */
      break;
    case 2:
    case 4:
    case 5:
      res_id = 32649; /* IDC_HAND */
      break;
    case 3:
      res_id = 32513; /* IDC_IBEAM */
      break;
    case 6:
      res_id = 32648; /* IDC_NO */
      break;
    case 7:
      res_id = 32646; /* IDC_SIZEALL */
      break;
    case 8:
      res_id = 32515; /* IDC_CROSS */
      break;
    case 9:
      res_id = 32644; /* IDC_SIZEWE */
      break;
    case 10:
      res_id = 32645; /* IDC_SIZENS */
      break;
    case 11:
      res_id = 32514; /* IDC_WAIT */
      break;
    default:
      res_id = 32512;
      break;
  }
  HCURSOR hcur = LoadCursorW(NULL, MAKEINTRESOURCEW(res_id));
  if (!hcur && res_id != 32512) {
    hcur = LoadCursorW(NULL, MAKEINTRESOURCEW(32512));
  }
  win->win32_cursors[idx] = hcur;
  return hcur;
}

static LRESULT CALLBACK kgy_wnd_proc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
  KgyNativeWindow *win = (KgyNativeWindow *)GetWindowLongPtrW(hwnd, GWLP_USERDATA);
  switch (msg) {
    case WM_NCCALCSIZE:
      if (win && win->title_bar_style != 0 && wp == TRUE) {
        if (IsZoomed(hwnd)) {
          NCCALCSIZE_PARAMS *ncp = (NCCALCSIZE_PARAMS *)lp;
          if (ncp) {
            int fx = GetSystemMetrics(SM_CXSIZEFRAME) + GetSystemMetrics(SM_CXPADDEDBORDER);
            int fy = GetSystemMetrics(SM_CYSIZEFRAME) + GetSystemMetrics(SM_CXPADDEDBORDER);
            ncp->rgrc[0].left += fx;
            ncp->rgrc[0].top += fy;
            ncp->rgrc[0].right -= fx;
            ncp->rgrc[0].bottom -= fy;
          }
        }
        return 0;
      }
      break;
    case WM_NCHITTEST:
      if (win && win->title_bar_style != 0) {
        return kgy_win32_hit_test_frameless(win, hwnd, lp);
      }
      break;
    case WM_SETCURSOR:
      if (win && LOWORD(lp) == HTCLIENT) {
        HCURSOR hcur = kgy_win32_cursor_for(win, win->cursor_icon);
        if (hcur) {
          SetCursor(hcur);
          return TRUE;
        }
      }
      break;
    case WM_NCMOUSEMOVE:
      if (win && win->title_bar_style != 0) {
        POINT pt;
        pt.x = (int)(short)LOWORD(lp);
        pt.y = (int)(short)HIWORD(lp);
        ScreenToClient(hwnd, &pt);
        float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
        float x = (float)pt.x / sc;
        float y = (float)pt.y / sc;
        kgy_queue_push(win, KGY_EVT_PTR_MOVE, x, y, 0, kgy_win32_modifiers(), NULL, 0);
        TRACKMOUSEEVENT tme;
        memset(&tme, 0, sizeof(tme));
        tme.cbSize = sizeof(tme);
        tme.dwFlags = TME_LEAVE | TME_NONCLIENT;
        tme.hwndTrack = hwnd;
        TrackMouseEvent(&tme);
      }
      break;
    case WM_NCLBUTTONDOWN:
      if (win && win->title_bar_style != 0 && wp == HTMAXBUTTON) {
        POINT pt;
        pt.x = (int)(short)LOWORD(lp);
        pt.y = (int)(short)HIWORD(lp);
        ScreenToClient(hwnd, &pt);
        float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
        float x = (float)pt.x / sc;
        float y = (float)pt.y / sc;
        kgy_queue_push(win, KGY_EVT_PTR_DOWN, x, y, 0, kgy_win32_modifiers(), NULL, 0);
        return 0;
      }
      break;
    case WM_NCLBUTTONUP:
      if (win && win->title_bar_style != 0 && wp == HTMAXBUTTON) {
        POINT pt;
        pt.x = (int)(short)LOWORD(lp);
        pt.y = (int)(short)HIWORD(lp);
        ScreenToClient(hwnd, &pt);
        float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
        float x = (float)pt.x / sc;
        float y = (float)pt.y / sc;
        kgy_queue_push(win, KGY_EVT_PTR_UP, x, y, 0, kgy_win32_modifiers(), NULL, 0);
        return 0;
      }
      break;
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
          if (win->win32_dib && win->win32_mem_dc) {
            if (win->bgra_w == win->width && win->bgra_h == win->height) {
              BitBlt(hdc, 0, 0, win->width, win->height, win->win32_mem_dc, 0, 0, SRCCOPY);
            } else {
              SetStretchBltMode(hdc, COLORONCOLOR);
              StretchBlt(
                hdc,
                0, 0, win->width, win->height,
                win->win32_mem_dc,
                0, 0, win->bgra_w, win->bgra_h,
                SRCCOPY
              );
            }
          } else {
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
          }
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
    case WM_ACTIVATE:
      if (win) {
        int32_t focused = (LOWORD(wp) != WA_INACTIVE) ? 1 : 0;
        int32_t changed = (win->is_focused != focused);
        win->is_focused = focused;
        if (win->frame_style == 0 || win->frame_style == 2) {
          kgy_win32_apply_dwm_frame_style(win);
        }
        if (changed) {
          kgy_queue_push(win, KGY_EVT_FOCUS_CHANGED, 0.0f, 0.0f, (uint32_t)focused, 0, NULL, 0);
        }
      }
      break;
    case WM_SIZE:
      if (win) {
        win->is_maximized = (wp == SIZE_MAXIMIZED) ? 1 : 0;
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
    case WM_RBUTTONDOWN:
      if (win) {
        SetCapture(hwnd);
        float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
        float x = (float)(short)LOWORD(lp) / sc;
        float y = (float)(short)HIWORD(lp) / sc;
        kgy_queue_push(win, KGY_EVT_PTR_DOWN, x, y, 2, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_RBUTTONUP:
      if (win) {
        if (GetCapture() == hwnd) {
          ReleaseCapture();
        }
        float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
        float x = (float)(short)LOWORD(lp) / sc;
        float y = (float)(short)HIWORD(lp) / sc;
        kgy_queue_push(win, KGY_EVT_PTR_UP, x, y, 2, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_MBUTTONDOWN:
      if (win) {
        SetCapture(hwnd);
        float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
        float x = (float)(short)LOWORD(lp) / sc;
        float y = (float)(short)HIWORD(lp) / sc;
        kgy_queue_push(win, KGY_EVT_PTR_DOWN, x, y, 1, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_MBUTTONUP:
      if (win) {
        if (GetCapture() == hwnd) {
          ReleaseCapture();
        }
        float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
        float x = (float)(short)LOWORD(lp) / sc;
        float y = (float)(short)HIWORD(lp) / sc;
        kgy_queue_push(win, KGY_EVT_PTR_UP, x, y, 1, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_MOUSEMOVE:
      if (win) {
        float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
        float x = (float)(short)LOWORD(lp) / sc;
        float y = (float)(short)HIWORD(lp) / sc;
        kgy_queue_push(win, KGY_EVT_PTR_MOVE, x, y, 0, kgy_win32_modifiers(), NULL, 0);
        TRACKMOUSEEVENT tme;
        memset(&tme, 0, sizeof(tme));
        tme.cbSize = sizeof(tme);
        tme.dwFlags = TME_LEAVE;
        tme.hwndTrack = hwnd;
        TrackMouseEvent(&tme);
      }
      return 0;
    case WM_MOUSELEAVE:
    case WM_NCMOUSELEAVE:
      if (win) {
        POINT pt;
        if (GetCursorPos(&pt) && WindowFromPoint(pt) == hwnd) {
          POINT cpt = pt;
          ScreenToClient(hwnd, &cpt);
          RECT cr;
          if (GetClientRect(hwnd, &cr) &&
              cpt.x >= cr.left && cpt.x < cr.right &&
              cpt.y >= cr.top && cpt.y < cr.bottom) {
            float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
            kgy_queue_push(
              win,
              KGY_EVT_PTR_MOVE,
              (float)cpt.x / sc,
              (float)cpt.y / sc,
              0,
              kgy_win32_modifiers(),
              NULL,
              0
            );
            return 0;
          }
        }
        kgy_queue_push(win, KGY_EVT_PTR_MOVE, -100.0f, -100.0f, 0, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_MOUSEWHEEL:
      if (win) {
        short delta = GET_WHEEL_DELTA_WPARAM(wp);
        float dy = -((float)delta / 120.0f) * 96.0f;
        kgy_queue_push(win, KGY_EVT_SCROLL, 0.0f, dy, 0, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_MOUSEHWHEEL:
      if (win) {
        short delta = GET_WHEEL_DELTA_WPARAM(wp);
        float dx = ((float)delta / 120.0f) * 96.0f;
        kgy_queue_push(win, KGY_EVT_SCROLL, dx, 0.0f, 0, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_KEYDOWN:
      if (win && wp != VK_PROCESSKEY) {
        kgy_queue_push(win, KGY_EVT_KEY_DOWN, 0.0f, 0.0f, (uint32_t)wp, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_KEYUP:
      if (win && wp != VK_PROCESSKEY) {
        kgy_queue_push(win, KGY_EVT_KEY_UP, 0.0f, 0.0f, (uint32_t)wp, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_SYSKEYDOWN:
      if (wp == VK_F4 && (GetKeyState(VK_MENU) & 0x8000)) {
        break;
      }
      if (win) {
        kgy_queue_push(win, KGY_EVT_KEY_DOWN, 0.0f, 0.0f, (uint32_t)wp, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_SYSKEYUP:
      if (win) {
        kgy_queue_push(win, KGY_EVT_KEY_UP, 0.0f, 0.0f, (uint32_t)wp, kgy_win32_modifiers(), NULL, 0);
      }
      return 0;
    case WM_CHAR:
      if (win && wp >= 0x20) {
        wchar_t ch = (wchar_t)wp;
        if (ch >= 0xD800 && ch <= 0xDBFF) {
          win->win32_high_surrogate = (uint16_t)ch;
        } else if (ch >= 0xDC00 && ch <= 0xDFFF) {
          if (win->win32_high_surrogate != 0) {
            wchar_t pair[2];
            pair[0] = (wchar_t)win->win32_high_surrogate;
            pair[1] = ch;
            win->win32_high_surrogate = 0;
            kgy_push_wide_text(win, KGY_EVT_TEXT_INPUT, pair, 2);
          }
        } else {
          win->win32_high_surrogate = 0;
          kgy_push_wide_text(win, KGY_EVT_TEXT_INPUT, &ch, 1);
        }
      }
      return 0;
    case WM_IME_SETCONTEXT:
      /* Keep OS candidate list windows enabled, but hide the legacy IMM32 floating
       * composition box since Kaguya renders IME preedit inline at the caret. */
      lp &= ~(LPARAM)ISC_SHOWUICOMPOSITIONWINDOW;
      return DefWindowProcW(hwnd, msg, wp, lp);
    case WM_IME_STARTCOMPOSITION:
      if (win) {
        HIMC himc = ImmGetContext(hwnd);
        if (himc) {
          kgy_win32_apply_ime_rect(win, himc);
          ImmReleaseContext(hwnd, himc);
        }
      }
      return 0;
    case WM_IME_COMPOSITION:
      if (win) {
        if (lp == 0) {
          kgy_queue_push(win, KGY_EVT_IME_END, 0.0f, 0.0f, 0, 0, NULL, 0);
          return 0;
        }
        HIMC himc = ImmGetContext(hwnd);
        if (himc) {
          /* Commit result string BEFORE updating remaining composition preedit. */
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
          if (lp & GCS_COMPSTR) {
            LONG bytes = ImmGetCompositionStringW(himc, GCS_COMPSTR, NULL, 0);
            if (bytes > 0) {
              wchar_t *wbuf = (wchar_t *)malloc((size_t)bytes + sizeof(wchar_t));
              if (wbuf) {
                ImmGetCompositionStringW(himc, GCS_COMPSTR, wbuf, (DWORD)bytes);
                kgy_push_wide_text(win, KGY_EVT_IME_PREEDIT, wbuf, (int)(bytes / (LONG)sizeof(wchar_t)));
                free(wbuf);
              }
            } else {
              /* Preedit became empty (e.g. user backspaced all pinyin characters). */
              kgy_queue_push(win, KGY_EVT_IME_END, 0.0f, 0.0f, 0, 0, NULL, 0);
            }
          }
          kgy_win32_apply_ime_rect(win, himc);
          ImmReleaseContext(hwnd, himc);
        }
        /* Strip handled GCS_RESULT* and GCS_COMP* flags so DefWindowProcW does NOT
         * synthesize duplicate WM_IME_CHAR / WM_CHAR messages for committed text. */
        LPARAM rem = lp & ~(LPARAM)(
          GCS_RESULTSTR | GCS_RESULTCLAUSE | GCS_RESULTREADSTR | GCS_RESULTREADCLAUSE |
          GCS_COMPSTR | GCS_COMPATTR | GCS_COMPCLAUSE | GCS_COMPREADSTR | GCS_COMPREADATTR | GCS_COMPREADCLAUSE |
          GCS_CURSORPOS
        );
        if (rem == 0) {
          return 0;
        }
        return DefWindowProcW(hwnd, msg, wp, rem);
      }
      break;
    case WM_IME_ENDCOMPOSITION:
      if (win) {
        kgy_queue_push(win, KGY_EVT_IME_END, 0.0f, 0.0f, 0, 0, NULL, 0);
      }
      return 0;
    case WM_DROPFILES:
      if (win) {
        kgy_win32_load_dnd_api();
        HDROP hdrop = (HDROP)wp;
        POINT pt = { 0, 0 };
        if (g_kgy_dnd.DragQueryPoint) {
          (void)g_kgy_dnd.DragQueryPoint(hdrop, &pt);
        }
        float sc = win->scale_factor > 0.0f ? win->scale_factor : 1.0f;
        int32_t u8_len = 0;
        uint32_t count = 0;
        char *paths = kgy_win32_extract_hdrop_paths(hdrop, &u8_len, &count);
        if (paths && u8_len > 0) {
          kgy_queue_push(
            win,
            KGY_EVT_FILE_DROP,
            (float)pt.x / sc,
            (float)pt.y / sc,
            count,
            kgy_win32_modifiers(),
            paths,
            u8_len
          );
          kgy_win_wake_internal(win);
        }
        if (paths) free(paths);
        if (g_kgy_dnd.DragFinish) {
          g_kgy_dnd.DragFinish(hdrop);
        }
        return 0;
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
          if (win->frame_style == 0) {
            kgy_win32_apply_dwm_frame_style(win);
          }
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
#define KGY_X_FOCUS_IN             9
#define KGY_X_FOCUS_OUT            10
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
  int (*(*XSetErrorHandler)(int (*)(void *, void *)))(void *, void *);
  unsigned long (*XCreateFontCursor)(void *, unsigned int);
  int (*XDefineCursor)(void *, KgyXID, unsigned long);
  int (*XFreeCursor)(void *, unsigned long);
  KgyStatus (*XIconifyWindow)(void *, KgyXID, int);
  int (*XUngrabPointer)(void *, KgyTime);
  KgyBool (*XQueryPointer)(void *, KgyXID, KgyXID *, KgyXID *, int *, int *, int *, int *, unsigned int *);
} KgyX11Api;

typedef struct {
  unsigned long shmseg;
  int shmid;
  char *shmaddr;
  KgyBool readOnly;
} KgyXShmSegmentInfo;

typedef struct {
  int tried;
  int ok;
  void *lib;
  KgyBool (*XShmQueryExtension)(void *);
  KgyXImage *(*XShmCreateImage)(void *, void *, unsigned int, int, char *, KgyXShmSegmentInfo *, unsigned int, unsigned int);
  KgyStatus (*XShmAttach)(void *, KgyXShmSegmentInfo *);
  KgyStatus (*XShmDetach)(void *, KgyXShmSegmentInfo *);
  KgyBool (*XShmPutImage)(void *, KgyXID, void *, KgyXImage *, int, int, int, int, unsigned int, unsigned int, KgyBool);
} KgyXShmApi;

static KgyX11Api g_kgy_x11;
static KgyXShmApi g_kgy_xshm;
static volatile int g_kgy_xshm_error_flag = 0;
static KgyNativeWindow *g_kgy_active_x11_win = NULL;

static int kgy_xshm_error_handler(void *dpy, void *err) {
  (void)dpy;
  (void)err;
  g_kgy_xshm_error_flag = 1;
  return 0;
}

static int kgy_load_xshm(void) {
  if (g_kgy_xshm.tried) return g_kgy_xshm.ok;
  g_kgy_xshm.tried = 1;
  void *lib = dlopen("libXext.so.6", RTLD_LAZY | RTLD_LOCAL);
  if (!lib) lib = dlopen("libXext.so", RTLD_LAZY | RTLD_LOCAL);
  if (!lib) return 0;
  g_kgy_xshm.lib = lib;
  #define KGY_XSHM_SYM(name) \
    do { \
      *(void **)(&g_kgy_xshm.name) = dlsym(lib, #name); \
      if (!g_kgy_xshm.name) return 0; \
    } while (0)
  KGY_XSHM_SYM(XShmQueryExtension);
  KGY_XSHM_SYM(XShmCreateImage);
  KGY_XSHM_SYM(XShmAttach);
  KGY_XSHM_SYM(XShmDetach);
  KGY_XSHM_SYM(XShmPutImage);
  #undef KGY_XSHM_SYM
  g_kgy_xshm.ok = 1;
  return 1;
}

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
  KGY_X11_OPT(XSetErrorHandler);
  KGY_X11_OPT(XCreateFontCursor);
  KGY_X11_OPT(XDefineCursor);
  KGY_X11_OPT(XFreeCursor);
  KGY_X11_OPT(XIconifyWindow);
  KGY_X11_OPT(XUngrabPointer);
  KGY_X11_OPT(XQueryPointer);
  #undef KGY_X11_OPT
  g_kgy_x11.ok = 1;
  return 1;
}

static unsigned int kgy_x11_cursor_glyph(int32_t icon) {
  switch (icon) {
    case 2:
    case 4:
    case 5:
      return 60U;  /* XC_hand2 */
    case 3:
      return 152U; /* XC_xterm */
    case 6:
      return 0U;   /* XC_X_cursor */
    case 7:
      return 52U;  /* XC_fleur */
    case 8:
      return 34U;  /* XC_crosshair */
    case 9:
      return 108U; /* XC_sb_h_double_arrow */
    case 10:
      return 116U; /* XC_sb_v_double_arrow */
    case 11:
      return 150U; /* XC_watch */
    case 0:
    case 1:
    default:
      return 68U;  /* XC_left_ptr */
  }
}

static void kgy_x11_apply_cursor(KgyNativeWindow *win, int32_t icon) {
  if (!win || win->headless || !win->x_display || !win->x_window) return;
  if (!g_kgy_x11.ok || !g_kgy_x11.XCreateFontCursor || !g_kgy_x11.XDefineCursor) return;
  int32_t idx = (icon < 0 || icon > 11) ? 0 : icon;
  if (win->x_cursors[idx] == 0UL) {
    win->x_cursors[idx] = g_kgy_x11.XCreateFontCursor(
      win->x_display,
      kgy_x11_cursor_glyph(idx)
    );
  }
  if (win->x_cursors[idx] != 0UL) {
    g_kgy_x11.XDefineCursor(win->x_display, win->x_window, win->x_cursors[idx]);
    g_kgy_x11.XFlush(win->x_display);
  }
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
    case 0xFFE1:
    case 0xFFE2: return 16U;  /* Shift_L / Shift_R */
    case 0xFFE3:
    case 0xFFE4: return 17U;  /* Control_L / Control_R */
    case 0xFFE9:
    case 0xFFEA: return 18U;  /* Alt_L / Alt_R */
    case 0xFFFF: return 46U;  /* Delete */
    default:
      if (ks >= 'a' && ks <= 'z') return (uint32_t)(ks - 'a' + 'A');
      if (ks >= 0x20 && ks <= 0x7E) return (uint32_t)ks;
      return (uint32_t)(ks & 0xFFFFU);
  }
}

static void kgy_x11_destroy_shm(KgyNativeWindow *win) {
  if (!win) return;
  if (win->x_shm_attached && win->x_display && g_kgy_xshm.ok) {
    g_kgy_xshm.XShmDetach(win->x_display, (KgyXShmSegmentInfo *)win->x_shm_info);
    if (g_kgy_x11.XSync) g_kgy_x11.XSync(win->x_display, 0);
    win->x_shm_attached = 0;
  }
  if (win->x_shm_image) {
    KgyXImage *img = (KgyXImage *)win->x_shm_image;
    img->data = NULL;
    if (img->f.destroy_image) {
      img->f.destroy_image(img);
    }
    win->x_shm_image = NULL;
  }
  if (win->x_shm_addr && win->x_shm_addr != (void *)-1) {
    shmdt(win->x_shm_addr);
    win->x_shm_addr = NULL;
  }
  if (win->x_shm_id >= 0) {
    shmctl(win->x_shm_id, IPC_RMID, NULL);
    win->x_shm_id = -1;
  }
  win->x_shm_w = 0;
  win->x_shm_h = 0;
}

static int32_t kgy_x11_ensure_shm(KgyNativeWindow *win, int32_t width, int32_t height) {
  if (!win || win->headless || !win->x_display || !win->x_window) return 0;
  if (win->x_shm_attached && win->x_shm_image && win->x_shm_addr &&
      win->x_shm_w == width && win->x_shm_h == height) {
    win->bgra_buf = (uint8_t *)win->x_shm_addr;
    win->bgra_cap = width * height * 4;
    return 1;
  }
  if (!kgy_load_xshm() || !g_kgy_xshm.XShmQueryExtension(win->x_display)) {
    return 0;
  }
  int was_shm = (win->x_shm_addr != NULL && win->bgra_buf == (uint8_t *)win->x_shm_addr);
  if (was_shm) {
    win->bgra_buf = NULL;
    win->bgra_cap = 0;
  } else if (win->bgra_buf) {
    free(win->bgra_buf);
    win->bgra_buf = NULL;
    win->bgra_cap = 0;
  }
  kgy_x11_destroy_shm(win);

  KgyXShmSegmentInfo *info = (KgyXShmSegmentInfo *)win->x_shm_info;
  memset(info, 0, sizeof(*info));
  KgyXImage *img = g_kgy_xshm.XShmCreateImage(
    win->x_display,
    win->x_visual,
    (unsigned int)win->x_depth,
    KGY_X_ZPIXMAP,
    NULL,
    info,
    (unsigned int)width,
    (unsigned int)height
  );
  if (!img) return 0;
  if (img->bits_per_pixel != 32 || img->bytes_per_line != width * 4) {
    if (img->f.destroy_image) img->f.destroy_image(img);
    return 0;
  }
  size_t shm_bytes = (size_t)img->bytes_per_line * (size_t)img->height;
  int shmid = shmget(IPC_PRIVATE, shm_bytes, IPC_CREAT | 0600);
  if (shmid < 0) {
    if (img->f.destroy_image) img->f.destroy_image(img);
    return 0;
  }
  void *addr = shmat(shmid, NULL, 0);
  if (!addr || addr == (void *)-1) {
    shmctl(shmid, IPC_RMID, NULL);
    if (img->f.destroy_image) img->f.destroy_image(img);
    return 0;
  }
  info->shmid = shmid;
  info->shmaddr = (char *)addr;
  info->readOnly = 0;
  img->data = (char *)addr;

  g_kgy_xshm_error_flag = 0;
  int (*prev_handler)(void *, void *) = NULL;
  if (g_kgy_x11.XSetErrorHandler) {
    prev_handler = g_kgy_x11.XSetErrorHandler(kgy_xshm_error_handler);
  }
  KgyStatus ok = g_kgy_xshm.XShmAttach(win->x_display, info);
  if (g_kgy_x11.XSync) {
    g_kgy_x11.XSync(win->x_display, 0);
  }
  if (g_kgy_x11.XSetErrorHandler) {
    g_kgy_x11.XSetErrorHandler(prev_handler);
  }
  /* Mark SHM segment for kernel cleanup as soon as both client and X server detach. */
  shmctl(shmid, IPC_RMID, NULL);

  if (!ok || g_kgy_xshm_error_flag) {
    img->data = NULL;
    if (img->f.destroy_image) img->f.destroy_image(img);
    shmdt(addr);
    return 0;
  }

  win->x_shm_image = img;
  win->x_shm_addr = addr;
  win->x_shm_id = -1;
  win->x_shm_attached = 1;
  win->x_shm_w = width;
  win->x_shm_h = height;
  win->bgra_buf = (uint8_t *)addr;
  win->bgra_cap = width * height * 4;
  return 1;
}

static void kgy_x11_blit_region(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h
) {
  if (!win || !win->x_display || !win->x_window || !win->x_gc || !win->bgra_buf) return;
  if (win->bgra_w <= 0 || win->bgra_h <= 0 || w <= 0 || h <= 0) return;
  if (x < 0) { w += x; x = 0; }
  if (y < 0) { h += y; y = 0; }
  if (x + w > win->bgra_w) w = win->bgra_w - x;
  if (y + h > win->bgra_h) h = win->bgra_h - y;
  if (w <= 0 || h <= 0) return;

  if (win->x_shm_attached && win->x_shm_image && g_kgy_xshm.ok &&
      win->x_shm_w == win->bgra_w && win->x_shm_h == win->bgra_h) {
    g_kgy_xshm.XShmPutImage(
      win->x_display,
      win->x_window,
      win->x_gc,
      (KgyXImage *)win->x_shm_image,
      x, y,
      x, y,
      (unsigned int)w,
      (unsigned int)h,
      0
    );
    if (g_kgy_x11.XSync) {
      g_kgy_x11.XSync(win->x_display, 0);
    } else {
      g_kgy_x11.XFlush(win->x_display);
    }
    return;
  }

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
    x, y,
    x, y,
    (unsigned int)w,
    (unsigned int)h
  );
  /* Detach borrowed buffer pointer before destroying XImage wrapper. */
  img->data = NULL;
  if (img->f.destroy_image) {
    img->f.destroy_image(img);
  }
  g_kgy_x11.XFlush(win->x_display);
}

static void kgy_x11_blit(KgyNativeWindow *win) {
  if (!win) return;
  kgy_x11_blit_region(win, 0, 0, win->bgra_w, win->bgra_h);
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
      case KGY_X_SELECTION_NOTIFY:
        if (win->x_xdnd_selection != 0UL &&
            ev.xselection.selection == win->x_xdnd_selection &&
            ev.xselection.property != KGY_X_NONE &&
            g_kgy_x11.XGetWindowProperty && g_kgy_x11.XFree) {
          KgyAtom actual_type = 0;
          int actual_fmt = 0;
          unsigned long nitems = 0, bytes_after = 0;
          unsigned char *data = NULL;
          if (g_kgy_x11.XGetWindowProperty(
                win->x_display, win->x_window, ev.xselection.property,
                0L, 262144L, 1, KGY_X_ANY_PROPERTY_TYPE,
                &actual_type, &actual_fmt, &nitems, &bytes_after, &data
              ) == 0 && data && nitems > 0) {
            size_t raw_len = (size_t)nitems;
            char *out = (char *)malloc(raw_len + 1);
            if (out) {
              size_t oi = 0;
              uint32_t count = 0;
              size_t i = 0;
              while (i < raw_len) {
                while (i < raw_len && (data[i] == '\r' || data[i] == '\n')) i++;
                size_t line_start = i;
                while (i < raw_len && data[i] != '\r' && data[i] != '\n') i++;
                size_t line_len = i - line_start;
                if (line_len == 0 || data[line_start] == '#') continue;
                const char *s = (const char *)(data + line_start);
                if (line_len >= 7 && memcmp(s, "file://", 7) == 0) {
                  s += 7;
                  line_len -= 7;
                  /* Strip optional hostname before leading '/' (e.g. file://localhost/...) */
                  if (line_len > 0 && s[0] != '/') {
                    while (line_len > 0 && s[0] != '/') { s++; line_len--; }
                  }
                }
                if (line_len == 0) continue;
                if (count > 0) out[oi++] = '\n';
                for (size_t k = 0; k < line_len; k++) {
                  if (s[k] == '%' && k + 2 < line_len) {
                    char h1 = s[k + 1], h2 = s[k + 2];
                    int v1 = (h1 >= '0' && h1 <= '9') ? (h1 - '0') :
                             (h1 >= 'a' && h1 <= 'f') ? (h1 - 'a' + 10) :
                             (h1 >= 'A' && h1 <= 'F') ? (h1 - 'A' + 10) : -1;
                    int v2 = (h2 >= '0' && h2 <= '9') ? (h2 - '0') :
                             (h2 >= 'a' && h2 <= 'f') ? (h2 - 'a' + 10) :
                             (h2 >= 'A' && h2 <= 'F') ? (h2 - 'A' + 10) : -1;
                    if (v1 >= 0 && v2 >= 0) {
                      out[oi++] = (char)((v1 << 4) | v2);
                      k += 2;
                      continue;
                    }
                  }
                  out[oi++] = s[k];
                }
                count++;
              }
              out[oi] = '\0';
              if (count > 0 && oi > 0) {
                kgy_queue_push(
                  win,
                  KGY_EVT_FILE_DROP,
                  win->x_xdnd_x,
                  win->x_xdnd_y,
                  count,
                  0,
                  out,
                  (int32_t)oi
                );
              }
              free(out);
            }
            g_kgy_x11.XFree(data);
          }
          if (win->x_xdnd_source != 0UL && win->x_xdnd_finished != 0UL && g_kgy_x11.XSendEvent) {
            KgyXEvent fin;
            memset(&fin, 0, sizeof(fin));
            fin.xclient.type = KGY_X_CLIENT_MESSAGE;
            fin.xclient.display = win->x_display;
            fin.xclient.window = win->x_xdnd_source;
            fin.xclient.message_type = win->x_xdnd_finished;
            fin.xclient.format = 32;
            fin.xclient.data.l[0] = (long)win->x_window;
            fin.xclient.data.l[1] = 1L;
            fin.xclient.data.l[2] = (long)win->x_xdnd_action_copy;
            g_kgy_x11.XSendEvent(win->x_display, win->x_xdnd_source, 0, 0L, &fin);
            g_kgy_x11.XFlush(win->x_display);
          }
          win->x_xdnd_source = 0UL;
        }
        break;
      case KGY_X_CLIENT_MESSAGE:
        if ((KgyAtom)ev.xclient.data.l[0] == win->x_wm_delete) {
          win->open = 0;
          kgy_queue_push(win, KGY_EVT_CLOSE, 0.0f, 0.0f, 0, 0, NULL, 0);
        } else if (win->x_xdnd_enter != 0UL && ev.xclient.message_type == win->x_xdnd_enter) {
          win->x_xdnd_source = (unsigned long)ev.xclient.data.l[0];
          win->x_xdnd_version = (int32_t)((ev.xclient.data.l[1] >> 24) & 0xFFL);
        } else if (win->x_xdnd_position != 0UL && ev.xclient.message_type == win->x_xdnd_position) {
          win->x_xdnd_source = (unsigned long)ev.xclient.data.l[0];
          int wx = 0, wy = 0, rx = 0, ry = 0;
          unsigned int mask = 0;
          KgyXID r_ret = 0, c_ret = 0;
          if (g_kgy_x11.XQueryPointer &&
              g_kgy_x11.XQueryPointer(win->x_display, win->x_window, &r_ret, &c_ret, &rx, &ry, &wx, &wy, &mask)) {
            win->x_xdnd_x = (float)wx / sc;
            win->x_xdnd_y = (float)wy / sc;
          }
          kgy_queue_push(win, KGY_EVT_FILE_DRAG_OVER, win->x_xdnd_x, win->x_xdnd_y, 0, 0, NULL, 0);
          if (win->x_xdnd_source != 0UL && win->x_xdnd_status != 0UL && g_kgy_x11.XSendEvent) {
            KgyXEvent st;
            memset(&st, 0, sizeof(st));
            st.xclient.type = KGY_X_CLIENT_MESSAGE;
            st.xclient.display = win->x_display;
            st.xclient.window = win->x_xdnd_source;
            st.xclient.message_type = win->x_xdnd_status;
            st.xclient.format = 32;
            st.xclient.data.l[0] = (long)win->x_window;
            st.xclient.data.l[1] = 1L; /* accept drop */
            st.xclient.data.l[4] = (long)win->x_xdnd_action_copy;
            g_kgy_x11.XSendEvent(win->x_display, win->x_xdnd_source, 0, 0L, &st);
            g_kgy_x11.XFlush(win->x_display);
          }
        } else if (win->x_xdnd_leave != 0UL && ev.xclient.message_type == win->x_xdnd_leave) {
          win->x_xdnd_source = 0UL;
          kgy_queue_push(win, KGY_EVT_FILE_DRAG_LEAVE, 0.0f, 0.0f, 0, 0, NULL, 0);
        } else if (win->x_xdnd_drop != 0UL && ev.xclient.message_type == win->x_xdnd_drop) {
          win->x_xdnd_source = (unsigned long)ev.xclient.data.l[0];
          KgyTime ts = (win->x_xdnd_version >= 1) ? (KgyTime)ev.xclient.data.l[2] : KGY_X_CURRENT_TIME;
          if (g_kgy_x11.XConvertSelection && win->x_xdnd_selection && win->x_uri_list && win->x_xdnd_prop) {
            g_kgy_x11.XConvertSelection(
              win->x_display,
              win->x_xdnd_selection,
              win->x_uri_list,
              win->x_xdnd_prop,
              win->x_window,
              ts
            );
            g_kgy_x11.XFlush(win->x_display);
          }
        }
        break;
      case KGY_X_BUTTON_PRESS:
        if (ev.xbutton.button == 1 || ev.xbutton.button == 2 || ev.xbutton.button == 3) {
          uint32_t btn = ev.xbutton.button == 1 ? 0U : (ev.xbutton.button == 2 ? 1U : 2U);
          kgy_queue_push(
            win,
            KGY_EVT_PTR_DOWN,
            (float)ev.xbutton.x / sc,
            (float)ev.xbutton.y / sc,
            btn,
            kgy_x11_modifiers(ev.xbutton.state),
            NULL, 0
          );
        } else if (ev.xbutton.button == 4) {
          kgy_queue_push(win, KGY_EVT_SCROLL, 0.0f, -96.0f, 0, kgy_x11_modifiers(ev.xbutton.state), NULL, 0);
        } else if (ev.xbutton.button == 5) {
          kgy_queue_push(win, KGY_EVT_SCROLL, 0.0f, 96.0f, 0, kgy_x11_modifiers(ev.xbutton.state), NULL, 0);
        }
        break;
      case KGY_X_BUTTON_RELEASE:
        if (ev.xbutton.button == 1 || ev.xbutton.button == 2 || ev.xbutton.button == 3) {
          uint32_t btn = ev.xbutton.button == 1 ? 0U : (ev.xbutton.button == 2 ? 1U : 2U);
          kgy_queue_push(
            win,
            KGY_EVT_PTR_UP,
            (float)ev.xbutton.x / sc,
            (float)ev.xbutton.y / sc,
            btn,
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
      case KGY_X_FOCUS_IN:
        if (!win->is_focused) {
          win->is_focused = 1;
          kgy_queue_push(win, KGY_EVT_FOCUS_CHANGED, 0.0f, 0.0f, 1U, 0, NULL, 0);
        }
        break;
      case KGY_X_FOCUS_OUT:
        if (win->is_focused) {
          win->is_focused = 0;
          kgy_queue_push(win, KGY_EVT_FOCUS_CHANGED, 0.0f, 0.0f, 0U, 0, NULL, 0);
        }
        break;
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
  kgy_cpu_raster_destroy(win);
  for (int32_t i = 0; i < KGY_EVT_QUEUE_CAP; i++) {
    kgy_event_clear(&win->queue[i]);
  }
  win->q_head = 0;
  win->q_tail = 0;
  win->q_count = 0;
#if defined(_WIN32)
  if (win->win32_dib) {
    if (win->win32_mem_dc && win->win32_old_bmp) {
      SelectObject(win->win32_mem_dc, win->win32_old_bmp);
      win->win32_old_bmp = NULL;
    }
    DeleteObject(win->win32_dib);
    win->win32_dib = NULL;
    win->win32_dib_w = 0;
    win->win32_dib_h = 0;
    win->bgra_buf = NULL;
    win->bgra_cap = 0;
  }
  if (win->win32_mem_dc) {
    DeleteDC(win->win32_mem_dc);
    win->win32_mem_dc = NULL;
  }
#elif defined(__linux__)
  if (win->x_shm_attached || win->x_shm_image || win->x_shm_addr || win->x_shm_id >= 0) {
    if (win->x_shm_addr && win->bgra_buf == (uint8_t *)win->x_shm_addr) {
      win->bgra_buf = NULL;
      win->bgra_cap = 0;
    }
    kgy_x11_destroy_shm(win);
  }
#endif
  if (win->bgra_buf) {
    free(win->bgra_buf);
    win->bgra_buf = NULL;
    win->bgra_cap = 0;
  }
  if (win->hit_regions) {
    free(win->hit_regions);
    win->hit_regions = NULL;
    win->hit_region_count = 0;
    win->hit_region_cap = 0;
  }
#if defined(_WIN32)
  kgy_win32_unregister_drop(win);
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
    if (g_kgy_x11.XFreeCursor) {
      for (int32_t i = 0; i < 12; i++) {
        if (win->x_cursors[i] != 0UL) {
          g_kgy_x11.XFreeCursor(win->x_display, win->x_cursors[i]);
          win->x_cursors[i] = 0UL;
        }
      }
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
KgyNativeWindow *kaguya_win_create_ex(
  moonbit_bytes_t title_utf8,
  int32_t width,
  int32_t height,
  int32_t headless,
  int32_t render_pref,
  int32_t title_bar_style,
  int32_t transparent,
  int32_t window_backdrop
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
  win->title_bar_style = title_bar_style;
  win->transparent = transparent ? 1 : 0;
  win->window_backdrop = window_backdrop;
  win->is_focused = 1;
  win->frame_style = 0;
  win->frame_radius = 8.0f;
  win->frame_focused_rgb = 0x007C7CF8U;
  win->frame_unfocused_rgb = 0x004B4B52U;
  win->titlebar_inset_left = 0.0f;
  win->titlebar_height = (title_bar_style != 0) ? 38.0f : 0.0f;
  win->effect_quality = 0;
  win->open = 1;
#if defined(_WIN32)
  win->wake_event = CreateEventW(NULL, FALSE, FALSE, NULL);
#elif defined(__linux__)
  win->wake_fd = eventfd(0, EFD_NONBLOCK | EFD_CLOEXEC);
  win->x_shm_id = -1;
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
    const char *env_borderless = getenv("KAGUYA_WIN_BORDERLESS");
    int is_borderless = (env_borderless && (env_borderless[0] == '1' || env_borderless[0] == 't' || env_borderless[0] == 'T'));
    DWORD win_style = is_borderless ? WS_POPUP : WS_OVERLAPPEDWINDOW;
    const char *env_x = getenv("KAGUYA_WIN_X");
    const char *env_y = getenv("KAGUYA_WIN_Y");
    int pos_x = (env_x && env_x[0]) ? atoi(env_x) : CW_USEDEFAULT;
    int pos_y = (env_y && env_y[0]) ? atoi(env_y) : CW_USEDEFAULT;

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
      adj_dpi(&rc, win_style, FALSE, 0, init_dpi);
    } else {
      AdjustWindowRect(&rc, win_style, FALSE);
    }
    HWND hwnd = CreateWindowExW(
      0,
      cls_name,
      wtitle ? wtitle : L"Kaguya",
      win_style,
      pos_x,
      pos_y,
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
      SetWindowLongPtrW(hwnd, GWLP_USERDATA, (LONG_PTR)win);
      win->hwnd = hwnd;
      if (win->title_bar_style != 0 || win->window_backdrop != 0) {
        kgy_win32_apply_frameless_dwm(win);
        SetWindowPos(
          hwnd, NULL, 0, 0, 0, 0,
          SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER
        );
      }
      RECT client_rc;
      if (GetClientRect(hwnd, &client_rc)) {
        win->width = client_rc.right - client_rc.left;
        win->height = client_rc.bottom - client_rc.top;
      }
      ShowWindow(hwnd, SW_SHOW);
      UpdateWindow(hwnd);
      win->is_focused = (GetForegroundWindow() == hwnd) ? 1 : 0;
      kgy_win32_apply_dwm_frame_style(win);
      kgy_win32_register_drop(win);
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
        KgyAtom xdnd_aware = g_kgy_x11.XInternAtom(dpy, "XdndAware", 0);
        if (xdnd_aware) {
          KgyAtom xdnd_ver = 5UL;
          g_kgy_x11.XChangeProperty(
            dpy, xwin, xdnd_aware, KGY_XA_ATOM, 32, KGY_X_PROP_MODE_REPLACE,
            (const unsigned char *)&xdnd_ver, 1
          );
        }
        win->x_xdnd_aware = xdnd_aware;
        win->x_xdnd_enter = g_kgy_x11.XInternAtom(dpy, "XdndEnter", 0);
        win->x_xdnd_position = g_kgy_x11.XInternAtom(dpy, "XdndPosition", 0);
        win->x_xdnd_status = g_kgy_x11.XInternAtom(dpy, "XdndStatus", 0);
        win->x_xdnd_leave = g_kgy_x11.XInternAtom(dpy, "XdndLeave", 0);
        win->x_xdnd_drop = g_kgy_x11.XInternAtom(dpy, "XdndDrop", 0);
        win->x_xdnd_finished = g_kgy_x11.XInternAtom(dpy, "XdndFinished", 0);
        win->x_xdnd_selection = g_kgy_x11.XInternAtom(dpy, "XdndSelection", 0);
        win->x_xdnd_action_copy = g_kgy_x11.XInternAtom(dpy, "XdndActionCopy", 0);
        win->x_uri_list = g_kgy_x11.XInternAtom(dpy, "text/uri-list", 0);
        win->x_xdnd_prop = g_kgy_x11.XInternAtom(dpy, "KAGUYA_XDND_DATA", 0);
        if (win->title_bar_style != 0) {
          KgyAtom motif = g_kgy_x11.XInternAtom(dpy, "_MOTIF_WM_HINTS", 0);
          if (motif) {
            unsigned long hints[5] = { 2UL /* MWM_HINTS_DECORATIONS */, 0UL, 0UL, 0UL, 0UL };
            g_kgy_x11.XChangeProperty(
              dpy, xwin, motif, motif, 32, KGY_X_PROP_MODE_REPLACE,
              (const unsigned char *)hints, 5
            );
          }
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
KgyNativeWindow *kaguya_win_create(
  moonbit_bytes_t title_utf8,
  int32_t width,
  int32_t height,
  int32_t headless,
  int32_t render_pref
) {
  return kaguya_win_create_ex(title_utf8, width, height, headless, render_pref, 0, 0, 0);
}

MOONBIT_FFI_EXPORT
void kaguya_win_set_hit_regions(
  KgyNativeWindow *win,
  moonbit_bytes_t packed_bytes,
  int32_t count
) {
  if (!win) return;
  if (count <= 0) {
    win->hit_region_count = 0;
    return;
  }
  int32_t blen = (int32_t)Moonbit_array_length(packed_bytes);
  if (blen < count * 20) {
    count = blen / 20;
  }
  if (count <= 0) {
    win->hit_region_count = 0;
    return;
  }
  if (count > win->hit_region_cap) {
    KgyHitRegion *next = (KgyHitRegion *)realloc(
      win->hit_regions, (size_t)count * sizeof(KgyHitRegion)
    );
    if (!next) return;
    win->hit_regions = next;
    win->hit_region_cap = count;
  }
  const uint8_t *p = (const uint8_t *)packed_bytes;
  for (int32_t i = 0; i < count; i++) {
    const uint8_t *rec = p + (size_t)i * 20;
    float x = 0.0f, y = 0.0f, w = 0.0f, h = 0.0f;
    int32_t kind = 0;
    memcpy(&x, rec + 0, 4);
    memcpy(&y, rec + 4, 4);
    memcpy(&w, rec + 8, 4);
    memcpy(&h, rec + 12, 4);
    memcpy(&kind, rec + 16, 4);
    win->hit_regions[i].x = x;
    win->hit_regions[i].y = y;
    win->hit_regions[i].w = w;
    win->hit_regions[i].h = h;
    win->hit_regions[i].kind = kind;
  }
  win->hit_region_count = count;
}

MOONBIT_FFI_EXPORT
void kaguya_win_minimize(KgyNativeWindow *win) {
  if (!win || win->headless) return;
#if defined(_WIN32)
  if (win->hwnd) ShowWindow(win->hwnd, SW_MINIMIZE);
#elif defined(__APPLE__)
  kgy_macos_win_minimize(win);
#elif defined(__linux__)
  if (win->x_display && win->x_window && g_kgy_x11.ok && g_kgy_x11.XIconifyWindow) {
    g_kgy_x11.XIconifyWindow(win->x_display, win->x_window, win->x_screen);
    g_kgy_x11.XFlush(win->x_display);
  }
#else
  (void)win;
#endif
}

MOONBIT_FFI_EXPORT
void kaguya_win_toggle_maximize(KgyNativeWindow *win) {
  if (!win) return;
  if (win->headless) {
    win->is_maximized = win->is_maximized ? 0 : 1;
    return;
  }
#if defined(_WIN32)
  if (win->hwnd) {
    ShowWindow(win->hwnd, IsZoomed(win->hwnd) ? SW_RESTORE : SW_MAXIMIZE);
    win->is_maximized = IsZoomed(win->hwnd) ? 1 : 0;
  }
#elif defined(__APPLE__)
  kgy_macos_win_toggle_maximize(win);
#elif defined(__linux__)
  win->is_maximized = win->is_maximized ? 0 : 1;
  if (win->x_display && win->x_window && g_kgy_x11.ok && g_kgy_x11.XSendEvent) {
    KgyAtom wm_state = g_kgy_x11.XInternAtom(win->x_display, "_NET_WM_STATE", 0);
    KgyAtom max_vert = g_kgy_x11.XInternAtom(win->x_display, "_NET_WM_STATE_MAXIMIZED_VERT", 0);
    KgyAtom max_horz = g_kgy_x11.XInternAtom(win->x_display, "_NET_WM_STATE_MAXIMIZED_HORZ", 0);
    if (wm_state && max_vert && max_horz) {
      KgyXEvent ev;
      memset(&ev, 0, sizeof(ev));
      ev.xclient.type = KGY_X_CLIENT_MESSAGE;
      ev.xclient.display = win->x_display;
      ev.xclient.window = win->x_window;
      ev.xclient.message_type = wm_state;
      ev.xclient.format = 32;
      ev.xclient.data.l[0] = 2; /* _NET_WM_STATE_TOGGLE */
      ev.xclient.data.l[1] = (long)max_vert;
      ev.xclient.data.l[2] = (long)max_horz;
      ev.xclient.data.l[3] = 1; /* source indication: normal app */
      KgyXID root = g_kgy_x11.XRootWindow(win->x_display, win->x_screen);
      /* SubstructureRedirectMask (1<<20) | SubstructureNotifyMask (1<<19) */
      g_kgy_x11.XSendEvent(win->x_display, root, 0, (1L << 20) | (1L << 19), &ev);
      g_kgy_x11.XFlush(win->x_display);
    }
  }
#else
  win->is_maximized = win->is_maximized ? 0 : 1;
#endif
}

MOONBIT_FFI_EXPORT
void kaguya_win_start_drag(KgyNativeWindow *win) {
  if (!win || win->headless) return;
#if defined(_WIN32)
  if (win->hwnd) {
    ReleaseCapture();
    SendMessageW(win->hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
  }
#elif defined(__APPLE__)
  kgy_macos_win_start_drag(win);
#elif defined(__linux__)
  if (win->x_display && win->x_window && g_kgy_x11.ok &&
      g_kgy_x11.XSendEvent && g_kgy_x11.XQueryPointer) {
    KgyAtom moveresize = g_kgy_x11.XInternAtom(win->x_display, "_NET_WM_MOVERESIZE", 0);
    if (moveresize) {
      KgyXID root = g_kgy_x11.XRootWindow(win->x_display, win->x_screen);
      KgyXID ret_root = 0, ret_child = 0;
      int root_x = 0, root_y = 0, win_x = 0, win_y = 0;
      unsigned int mask = 0;
      if (g_kgy_x11.XQueryPointer(
            win->x_display, win->x_window,
            &ret_root, &ret_child,
            &root_x, &root_y, &win_x, &win_y, &mask)) {
        if (g_kgy_x11.XUngrabPointer) {
          g_kgy_x11.XUngrabPointer(win->x_display, 0UL /* CurrentTime */);
        }
        KgyXEvent ev;
        memset(&ev, 0, sizeof(ev));
        ev.xclient.type = KGY_X_CLIENT_MESSAGE;
        ev.xclient.display = win->x_display;
        ev.xclient.window = win->x_window;
        ev.xclient.message_type = moveresize;
        ev.xclient.format = 32;
        ev.xclient.data.l[0] = (long)root_x;
        ev.xclient.data.l[1] = (long)root_y;
        ev.xclient.data.l[2] = 8; /* _NET_WM_MOVERESIZE_MOVE */
        ev.xclient.data.l[3] = 1; /* Button1 */
        ev.xclient.data.l[4] = 1; /* source indication: normal app */
        g_kgy_x11.XSendEvent(win->x_display, root, 0, (1L << 20) | (1L << 19), &ev);
        g_kgy_x11.XFlush(win->x_display);
      }
    }
  }
#else
  (void)win;
#endif
}

MOONBIT_FFI_EXPORT
void kaguya_win_set_backdrop(KgyNativeWindow *win, int32_t backdrop) {
  if (!win) return;
  win->window_backdrop = backdrop;
#if defined(_WIN32)
  if (!win->headless && win->hwnd) {
    kgy_win32_apply_frameless_dwm(win);
  }
#endif
}

MOONBIT_FFI_EXPORT
void kaguya_win_set_frame_style(
  KgyNativeWindow *win,
  int32_t mode,
  float radius,
  uint32_t focused_rgb,
  uint32_t unfocused_rgb
) {
  if (!win) return;
  win->frame_style = (mode < 0 || mode > 2) ? 0 : mode;
  win->frame_radius = radius >= 0.0f ? radius : 0.0f;
  win->frame_focused_rgb = focused_rgb & 0x00FFFFFFU;
  win->frame_unfocused_rgb = unfocused_rgb & 0x00FFFFFFU;
#if defined(_WIN32)
  if (!win->headless && win->hwnd) {
    kgy_win32_apply_dwm_frame_style(win);
  }
#endif
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_is_focused(KgyNativeWindow *win) {
  return win ? win->is_focused : 0;
}

MOONBIT_FFI_EXPORT
void kaguya_win_set_effect_quality(KgyNativeWindow *win, int32_t quality) {
  if (!win) return;
  win->effect_quality = quality < 0 ? 0 : (quality > 2 ? 2 : quality);
}

MOONBIT_FFI_EXPORT
void kaguya_win_set_cursor(KgyNativeWindow *win, int32_t icon) {
  if (!win) return;
  int32_t clamped = icon;
  if (clamped < 0 || clamped > 11) clamped = 0;
  win->cursor_icon = clamped;
  if (win->headless) return;
#if defined(_WIN32)
  if (win->hwnd) {
    POINT pt;
    if (GetCursorPos(&pt) && WindowFromPoint(pt) == win->hwnd) {
      POINT cpt = pt;
      ScreenToClient(win->hwnd, &cpt);
      RECT cr;
      if (GetClientRect(win->hwnd, &cr) &&
          cpt.x >= cr.left && cpt.x < cr.right &&
          cpt.y >= cr.top && cpt.y < cr.bottom) {
        HCURSOR hcur = kgy_win32_cursor_for(win, clamped);
        if (hcur) {
          SetCursor(hcur);
        }
      }
    }
  }
#elif defined(__linux__)
  kgy_x11_apply_cursor(win, clamped);
#elif defined(__APPLE__)
  kgy_macos_set_cursor(win, clamped);
#endif
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_get_cursor(KgyNativeWindow *win) {
  return win ? win->cursor_icon : 0;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_is_maximized(KgyNativeWindow *win) {
  if (!win) return 0;
#if defined(_WIN32)
  if (!win->headless && win->hwnd) {
    win->is_maximized = IsZoomed(win->hwnd) ? 1 : 0;
  }
#endif
  return win->is_maximized;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_is_fullscreen(KgyNativeWindow *win) {
  return win ? win->is_fullscreen : 0;
}

MOONBIT_FFI_EXPORT
float kaguya_win_titlebar_inset_left(KgyNativeWindow *win) {
  return win ? win->titlebar_inset_left : 0.0f;
}

MOONBIT_FFI_EXPORT
float kaguya_win_titlebar_height(KgyNativeWindow *win) {
  return win ? win->titlebar_height : 0.0f;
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

int32_t kgy_win_ensure_bgra_buffer(KgyNativeWindow *win, int32_t width, int32_t height) {
  if (!win || width <= 0 || height <= 0) return 0;
  int32_t needed = width * height * 4;
#if defined(_WIN32)
  if (!win->headless && win->hwnd) {
    if (win->win32_dib && win->win32_mem_dc && win->bgra_buf &&
        win->win32_dib_w == width && win->win32_dib_h == height) {
      return 1;
    }
    if (win->win32_dib) {
      if (win->win32_mem_dc && win->win32_old_bmp) {
        SelectObject(win->win32_mem_dc, win->win32_old_bmp);
        win->win32_old_bmp = NULL;
      }
      DeleteObject(win->win32_dib);
      win->win32_dib = NULL;
      win->win32_dib_w = 0;
      win->win32_dib_h = 0;
      win->bgra_buf = NULL;
      win->bgra_cap = 0;
    } else if (win->bgra_buf) {
      free(win->bgra_buf);
      win->bgra_buf = NULL;
      win->bgra_cap = 0;
    }
    if (!win->win32_mem_dc) {
      win->win32_mem_dc = CreateCompatibleDC(NULL);
    }
    if (win->win32_mem_dc) {
      BITMAPINFO bmi;
      memset(&bmi, 0, sizeof(bmi));
      bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
      bmi.bmiHeader.biWidth = width;
      bmi.bmiHeader.biHeight = -height; /* top-down DIB */
      bmi.bmiHeader.biPlanes = 1;
      bmi.bmiHeader.biBitCount = 32;
      bmi.bmiHeader.biCompression = BI_RGB;
      void *bits = NULL;
      HBITMAP dib = CreateDIBSection(win->win32_mem_dc, &bmi, DIB_RGB_COLORS, &bits, NULL, 0);
      if (dib && bits) {
        win->win32_old_bmp = (HBITMAP)SelectObject(win->win32_mem_dc, dib);
        win->win32_dib = dib;
        win->win32_dib_w = width;
        win->win32_dib_h = height;
        win->bgra_buf = (uint8_t *)bits;
        win->bgra_cap = needed;
        return 1;
      }
      if (dib) DeleteObject(dib);
    }
  }
#elif defined(__linux__)
  if (!win->headless && win->x_display && win->x_window) {
    if (kgy_x11_ensure_shm(win, width, height)) {
      return 1;
    }
  }
#endif
  if (win->bgra_cap < needed || !win->bgra_buf) {
    uint8_t *next = (uint8_t *)realloc(win->bgra_buf, (size_t)needed);
    if (!next) return 0;
    win->bgra_buf = next;
    win->bgra_cap = needed;
  }
  return 1;
}

void kgy_win_present_bgra_region(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h
) {
  if (!win || win->headless || !win->bgra_buf || win->bgra_w <= 0 || win->bgra_h <= 0) return;
  if (w <= 0 || h <= 0) return;
#if defined(_WIN32)
  if (win->hwnd) {
    HDC hdc = GetDC(win->hwnd);
    if (hdc) {
      if (win->win32_dib && win->win32_mem_dc) {
        if (win->bgra_w == win->width && win->bgra_h == win->height) {
          BitBlt(hdc, x, y, w, h, win->win32_mem_dc, x, y, SRCCOPY);
        } else {
          SetStretchBltMode(hdc, COLORONCOLOR);
          StretchBlt(
            hdc,
            0, 0, win->width, win->height,
            win->win32_mem_dc,
            0, 0, win->bgra_w, win->bgra_h,
            SRCCOPY
          );
        }
      } else {
        BITMAPINFO bmi;
        memset(&bmi, 0, sizeof(bmi));
        bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
        bmi.bmiHeader.biWidth = win->bgra_w;
        bmi.bmiHeader.biHeight = -win->bgra_h; /* top-down DIB */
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
      }
      ReleaseDC(win->hwnd, hdc);
    }
  }
#elif defined(__linux__)
  if (win->x_display && win->x_window) {
    kgy_x11_blit_region(win, x, y, w, h);
  }
#elif defined(__APPLE__)
  (void)x;
  (void)y;
  (void)w;
  (void)h;
  if (win->ns_view) {
    kgy_macos_win_present_cpu_bgra(win);
  }
#else
  (void)x;
  (void)y;
  (void)w;
  (void)h;
#endif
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
  if (!kgy_win_ensure_bgra_buffer(win, width, height)) {
    return 0;
  }
  double t0 = kgy_monotonic_ms();
  kgy_rgba_to_bgra_impl(rgba, win->bgra_buf, width * height);
  kgy_cpu_raster_invalidate_frame(win);
  win->bgra_w = width;
  win->bgra_h = height;
  win->present_count++;
  kgy_win_present_bgra_region(win, 0, 0, width, height);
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
int32_t kaguya_win_gpu_streaming_upload(
  KgyNativeWindow *win,
  uint32_t surface_id,
  int32_t w,
  int32_t h,
  moonbit_bytes_t rgba
) {
  int32_t len = Moonbit_array_length(rgba);
  return kgy_gpu_streaming_upload(win, surface_id, w, h, (const uint8_t *)rgba, len);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_gpu_register_effect(
  KgyNativeWindow *win,
  uint32_t effect_id,
  moonbit_bytes_t hlsl_ps,
  moonbit_bytes_t hlsl_upd_ps
) {
  int32_t ps_len = hlsl_ps ? (int32_t)Moonbit_array_length(hlsl_ps) : 0;
  int32_t upd_len = hlsl_upd_ps ? (int32_t)Moonbit_array_length(hlsl_upd_ps) : 0;
  return kgy_gpu_register_effect(
    win,
    effect_id,
    ps_len > 0 ? (const char *)hlsl_ps : NULL,
    ps_len,
    upd_len > 0 ? (const char *)hlsl_upd_ps : NULL,
    upd_len
  );
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_gpu_upload_effect_texture(
  KgyNativeWindow *win,
  uint32_t tex_id,
  int32_t w,
  int32_t h,
  moonbit_bytes_t rgba,
  int32_t repeat
) {
  int32_t len = rgba ? (int32_t)Moonbit_array_length(rgba) : 0;
  return kgy_gpu_upload_effect_texture(win, tex_id, w, h, (const uint8_t *)rgba, len, repeat);
}

MOONBIT_FFI_EXPORT
void kaguya_win_gpu_clear_custom_draws(KgyNativeWindow *win) {
  kgy_gpu_clear_custom_draws(win);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_gpu_push_custom_draw(
  KgyNativeWindow *win,
  moonbit_bytes_t packed_cmd
) {
  if (!win || !packed_cmd) return 0;
  int32_t len = (int32_t)Moonbit_array_length(packed_cmd);
  if (len < 224) return 0;
  const uint8_t *p = (const uint8_t *)packed_cmd;
  KgyCustomEffectDrawCmd cmd;
  memset(&cmd, 0, sizeof(cmd));
  uint32_t flags = 0U;
  memcpy(&cmd.node_id, p + 0, 4);
  memcpy(&cmd.effect_id, p + 4, 4);
  memcpy(&cmd.x, p + 8, 4);
  memcpy(&cmd.y, p + 12, 4);
  memcpy(&cmd.width, p + 16, 4);
  memcpy(&cmd.height, p + 20, 4);
  memcpy(&cmd.clip_x, p + 24, 4);
  memcpy(&cmd.clip_y, p + 28, 4);
  memcpy(&cmd.clip_w, p + 32, 4);
  memcpy(&cmd.clip_h, p + 36, 4);
  memcpy(&cmd.radius, p + 40, 4);
  memcpy(&cmd.bleed, p + 44, 4);
  memcpy(&cmd.scale, p + 48, 4);
  memcpy(&cmd.time_s, p + 52, 4);
  memcpy(&cmd.pointer_x, p + 56, 4);
  memcpy(&cmd.pointer_y, p + 60, 4);
  memcpy(&cmd.press, p + 64, 4);
  memcpy(&cmd.release, p + 68, 4);
  memcpy(&cmd.blur_px, p + 72, 4);
  memcpy(&flags, p + 76, 4);
  cmd.needs_backdrop = (flags & 1U) ? 1 : 0;
  cmd.needs_history = (flags & 2U) ? 1 : 0;
  memcpy(cmd.tex_ids, p + 80, 16);
  memcpy(cmd.params, p + 96, 128);
  return kgy_gpu_push_custom_draw(win, &cmd);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_cpu_streaming_upload(
  KgyNativeWindow *win,
  uint32_t surface_id,
  int32_t w,
  int32_t h,
  moonbit_bytes_t rgba
) {
  int32_t len = Moonbit_array_length(rgba);
  return kgy_cpu_streaming_upload(win, surface_id, w, h, (const uint8_t *)rgba, len);
}

MOONBIT_FFI_EXPORT
uint64_t kaguya_win_device_generation(KgyNativeWindow *win) {
  if (!win) return 1ULL;
  if (win->gpu.device_generation == 0ULL) win->gpu.device_generation = 1ULL;
  return win->gpu.device_generation;
}

MOONBIT_FFI_EXPORT
uint64_t kaguya_win_shared_gpu_device(KgyNativeWindow *win) {
  return kgy_gpu_shared_device_handle(win);
}

MOONBIT_FFI_EXPORT
uint64_t kaguya_win_register_external_texture(
  KgyNativeWindow *win,
  uint64_t native_srv_or_tex,
  int32_t w,
  int32_t h
) {
  return kgy_gpu_register_external_texture(win, native_srv_or_tex, w, h);
}

MOONBIT_FFI_EXPORT
void kaguya_win_unregister_external_texture(KgyNativeWindow *win, uint64_t handle) {
  kgy_gpu_unregister_external_texture(win, handle);
}

MOONBIT_FFI_EXPORT
uint64_t kaguya_win_simulate_device_reset(KgyNativeWindow *win) {
  return kgy_gpu_simulate_device_reset(win);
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
int32_t kaguya_win_cpu_atlas_reset(KgyNativeWindow *win, int32_t atlas_w, int32_t atlas_h) {
  return kgy_cpu_atlas_reset(win, atlas_w, atlas_h);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_cpu_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  moonbit_bytes_t alpha
) {
  int32_t len = Moonbit_array_length(alpha);
  return kgy_cpu_atlas_upload(win, x, y, w, h, (const uint8_t *)alpha, len);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_cpu_rgba_atlas_reset(KgyNativeWindow *win, int32_t atlas_w, int32_t atlas_h) {
  return kgy_cpu_rgba_atlas_reset(win, atlas_w, atlas_h);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_cpu_rgba_atlas_upload(
  KgyNativeWindow *win,
  int32_t x,
  int32_t y,
  int32_t w,
  int32_t h,
  moonbit_bytes_t rgba
) {
  int32_t len = Moonbit_array_length(rgba);
  return kgy_cpu_rgba_atlas_upload(win, x, y, w, h, (const uint8_t *)rgba, len);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_win_cpu_render_quads(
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
  return kgy_cpu_render_quads(win, phys_w, phys_h, bg_r, bg_g, bg_b, bg_a, quad_bytes, quad_count);
}

MOONBIT_FFI_EXPORT
double kaguya_monotonic_ms(void) {
  return kgy_monotonic_ms();
}

MOONBIT_FFI_EXPORT
void kaguya_win_set_vsync(KgyNativeWindow *win, int32_t enabled) {
  kgy_gpu_set_vsync(win, enabled);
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
  if (win->ime_x == x && win->ime_y == y && win->ime_w == w && win->ime_h == h) {
    return;
  }
  win->ime_x = x;
  win->ime_y = y;
  win->ime_w = w;
  win->ime_h = h;
#if defined(_WIN32)
  if (!win->headless && win->hwnd) {
    HIMC himc = ImmGetContext(win->hwnd);
    if (himc) {
      kgy_win32_apply_ime_rect(win, himc);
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

void kgy_win_wake_internal(KgyNativeWindow *win) {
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
void kaguya_win_wake(KgyNativeWindow *win) {
  kgy_win_wake_internal(win);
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

MOONBIT_FFI_EXPORT uint32_t kaguya_sys_accent_color(void) {
  return kgy_system_accent_color();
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
#elif defined(_WIN32)
  typedef struct {
    DWORD cb;
    DWORD PageFaultCount;
    SIZE_T PeakWorkingSetSize;
    SIZE_T WorkingSetSize;
    SIZE_T QuotaPeakPagedPoolUsage;
    SIZE_T QuotaPagedPoolUsage;
    SIZE_T QuotaPeakNonPagedPoolUsage;
    SIZE_T QuotaNonPagedPoolUsage;
    SIZE_T PagefileUsage;
    SIZE_T PeakPagefileUsage;
  } KgyProcessMemoryCounters;
  typedef BOOL (WINAPI *KgyGetProcessMemoryInfoFn)(HANDLE, KgyProcessMemoryCounters *, DWORD);
  KgyGetProcessMemoryInfoFn pfn = NULL;
  HMODULE k32 = GetModuleHandleW(L"kernel32.dll");
  if (k32) {
    pfn = (KgyGetProcessMemoryInfoFn)(void *)GetProcAddress(k32, "K32GetProcessMemoryInfo");
  }
  HMODULE psapi = NULL;
  if (!pfn) {
    psapi = LoadLibraryW(L"psapi.dll");
    if (psapi) {
      pfn = (KgyGetProcessMemoryInfoFn)(void *)GetProcAddress(psapi, "GetProcessMemoryInfo");
    }
  }
  uint64_t rss = 0ULL;
  if (pfn) {
    KgyProcessMemoryCounters pmc;
    memset(&pmc, 0, sizeof(pmc));
    pmc.cb = (DWORD)sizeof(pmc);
    if (pfn(GetCurrentProcess(), &pmc, (DWORD)sizeof(pmc))) {
      rss = (uint64_t)pmc.WorkingSetSize;
    }
  }
  if (psapi) FreeLibrary(psapi);
  return rss;
#elif defined(__linux__)
  FILE *fp = fopen("/proc/self/statm", "r");
  if (!fp) return 0ULL;
  unsigned long size_pages = 0UL;
  unsigned long rss_pages = 0UL;
  int matched = fscanf(fp, "%lu %lu", &size_pages, &rss_pages);
  fclose(fp);
  if (matched == 2) {
    long page_sz = sysconf(_SC_PAGESIZE);
    if (page_sz > 0) {
      return (uint64_t)rss_pages * (uint64_t)page_sz;
    }
  }
  return 0ULL;
#else
  return 0ULL;
#endif
}

MOONBIT_FFI_EXPORT void kaguya_win_local_datetime(int32_t *out6) {
  if (!out6 || Moonbit_array_length(out6) < 6) return;
  time_t now = time(NULL);
  struct tm local_tm;
  memset(&local_tm, 0, sizeof(local_tm));
#if defined(_WIN32)
  if (localtime_s(&local_tm, &now) != 0) {
    out6[0] = 2026; out6[1] = 1; out6[2] = 1;
    out6[3] = 9; out6[4] = 0; out6[5] = 0;
    return;
  }
#else
  if (localtime_r(&now, &local_tm) == NULL) {
    out6[0] = 2026; out6[1] = 1; out6[2] = 1;
    out6[3] = 9; out6[4] = 0; out6[5] = 0;
    return;
  }
#endif
  out6[0] = (int32_t)(local_tm.tm_year + 1900);
  out6[1] = (int32_t)(local_tm.tm_mon + 1);
  out6[2] = (int32_t)(local_tm.tm_mday);
  out6[3] = (int32_t)(local_tm.tm_hour);
  out6[4] = (int32_t)(local_tm.tm_min);
  out6[5] = (int32_t)(local_tm.tm_sec);
}
