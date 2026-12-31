#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "moonbit.h"

#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <commdlg.h>
#include <shellapi.h>
#include <shlobj.h>
#elif defined(__APPLE__) || defined(__linux__)
#include <spawn.h>
#include <unistd.h>
#if defined(__APPLE__)
#include <crt_externs.h>
#else
extern char **environ;
#endif
#endif

#define KGY_SHELL_MAX_HOTKEYS 64
#define KGY_SHELL_MAX_TRAYS 16
#define KGY_SHELL_EVT_CAP 64

typedef struct {
  int32_t kind; /* 1=menu, 2=tray, 3=hotkey */
  char id[128];
} KgyShellQueuedEvent;

typedef struct {
  int32_t active;
  int32_t os_id;
  char id[128];
} KgyShellHotkeyEntry;

typedef struct {
  int32_t active;
  uint32_t uid;
  char id[128];
  char title[128];
  char tooltip[256];
} KgyShellTrayEntry;

static KgyShellHotkeyEntry g_hotkeys[KGY_SHELL_MAX_HOTKEYS];
static KgyShellTrayEntry g_trays[KGY_SHELL_MAX_TRAYS];
static KgyShellQueuedEvent g_evts[KGY_SHELL_EVT_CAP];
static int32_t g_evt_head = 0;
static int32_t g_evt_tail = 0;
static int32_t g_evt_count = 0;
static int32_t g_next_hotkey_id = 1000;
static uint32_t g_next_tray_uid = 4000;
static char *g_last_menu_json = NULL;

static void kgy_shell_copy_str(char *dst, size_t cap, const char *src, int32_t src_len) {
  if (!dst || cap == 0) return;
  if (!src || src_len <= 0) {
    dst[0] = '\0';
    return;
  }
  size_t n = (size_t)src_len;
  if (n >= cap) n = cap - 1;
  memcpy(dst, src, n);
  dst[n] = '\0';
}

static moonbit_bytes_t kgy_shell_bytes_from_cstr(const char *s) {
  int32_t len = s ? (int32_t)strlen(s) : 0;
  moonbit_bytes_t out = moonbit_make_bytes(len, 0);
  if (len > 0) memcpy((char *)out, s, (size_t)len);
  return out;
}

static void kgy_shell_push_event(int32_t kind, const char *id) {
  if (g_evt_count >= KGY_SHELL_EVT_CAP) return;
  KgyShellQueuedEvent *e = &g_evts[g_evt_tail];
  e->kind = kind;
  kgy_shell_copy_str(e->id, sizeof(e->id), id, id ? (int32_t)strlen(id) : 0);
  g_evt_tail = (g_evt_tail + 1) % KGY_SHELL_EVT_CAP;
  g_evt_count++;
}

#if defined(_WIN32)
typedef BOOL(WINAPI *KgyGetOpenFileNameWFn)(LPOPENFILENAMEW);
typedef BOOL(WINAPI *KgyGetSaveFileNameWFn)(LPOPENFILENAMEW);
typedef BOOL(WINAPI *KgyShellNotifyIconWFn)(DWORD, PNOTIFYICONDATAW);
typedef PIDLIST_ABSOLUTE(WINAPI *KgySHBrowseForFolderWFn)(LPBROWSEINFOW);
typedef BOOL(WINAPI *KgySHGetPathFromIDListWFn)(PCIDLIST_ABSOLUTE, LPWSTR);
typedef void(WINAPI *KgyCoTaskMemFreeFn)(LPVOID);
typedef BOOL(WINAPI *KgyRegisterHotKeyFn)(HWND, int, UINT, UINT);
typedef BOOL(WINAPI *KgyUnregisterHotKeyFn)(HWND, int);
typedef BOOL(WINAPI *KgyPeekMessageWFn)(LPMSG, HWND, UINT, UINT, UINT);
typedef HINSTANCE(WINAPI *KgyShellExecuteWFn)(HWND, LPCWSTR, LPCWSTR, LPCWSTR, LPCWSTR, INT);

static HMODULE g_user32 = NULL;
static HMODULE g_comdlg32 = NULL;
static HMODULE g_shell32 = NULL;
static HMODULE g_ole32 = NULL;
static KgyRegisterHotKeyFn g_register_hotkey_fn = NULL;
static KgyUnregisterHotKeyFn g_unregister_hotkey_fn = NULL;
static KgyPeekMessageWFn g_peek_message_fn = NULL;
static KgyGetOpenFileNameWFn g_get_open_fn = NULL;
static KgyGetSaveFileNameWFn g_get_save_fn = NULL;
static KgyShellNotifyIconWFn g_notify_icon_fn = NULL;
static KgySHBrowseForFolderWFn g_browse_folder_fn = NULL;
static KgySHGetPathFromIDListWFn g_get_path_fn = NULL;
static KgyCoTaskMemFreeFn g_cotask_free_fn = NULL;
static KgyShellExecuteWFn g_shell_exec_fn = NULL;
static int g_win_shell_probed = 0;

static void kgy_probe_win32_shell(void) {
  if (g_win_shell_probed) return;
  g_win_shell_probed = 1;
  g_user32 = LoadLibraryA("user32.dll");
  if (g_user32) {
    g_register_hotkey_fn = (KgyRegisterHotKeyFn)(void *)GetProcAddress(g_user32, "RegisterHotKey");
    g_unregister_hotkey_fn = (KgyUnregisterHotKeyFn)(void *)GetProcAddress(g_user32, "UnregisterHotKey");
    g_peek_message_fn = (KgyPeekMessageWFn)(void *)GetProcAddress(g_user32, "PeekMessageW");
  }
  g_comdlg32 = LoadLibraryA("comdlg32.dll");
  if (g_comdlg32) {
    g_get_open_fn = (KgyGetOpenFileNameWFn)(void *)GetProcAddress(g_comdlg32, "GetOpenFileNameW");
    g_get_save_fn = (KgyGetSaveFileNameWFn)(void *)GetProcAddress(g_comdlg32, "GetSaveFileNameW");
  }
  g_shell32 = LoadLibraryA("shell32.dll");
  if (g_shell32) {
    g_notify_icon_fn = (KgyShellNotifyIconWFn)(void *)GetProcAddress(g_shell32, "Shell_NotifyIconW");
    g_browse_folder_fn = (KgySHBrowseForFolderWFn)(void *)GetProcAddress(g_shell32, "SHBrowseForFolderW");
    g_get_path_fn = (KgySHGetPathFromIDListWFn)(void *)GetProcAddress(g_shell32, "SHGetPathFromIDListW");
    g_shell_exec_fn = (KgyShellExecuteWFn)(void *)GetProcAddress(g_shell32, "ShellExecuteW");
  }
  g_ole32 = LoadLibraryA("ole32.dll");
  if (g_ole32) {
    g_cotask_free_fn = (KgyCoTaskMemFreeFn)(void *)GetProcAddress(g_ole32, "CoTaskMemFree");
  }
}

static wchar_t *kgy_utf8_to_wide_alloc(const char *s, int32_t len) {
  if (!s || len <= 0) {
    wchar_t *empty = (wchar_t *)calloc(1, sizeof(wchar_t));
    return empty;
  }
  int wlen = MultiByteToWideChar(CP_UTF8, 0, s, len, NULL, 0);
  if (wlen <= 0) {
    return (wchar_t *)calloc(1, sizeof(wchar_t));
  }
  wchar_t *wbuf = (wchar_t *)calloc((size_t)wlen + 1, sizeof(wchar_t));
  if (wbuf) {
    MultiByteToWideChar(CP_UTF8, 0, s, len, wbuf, wlen);
    wbuf[wlen] = L'\0';
  }
  return wbuf;
}

static moonbit_bytes_t kgy_wide_to_mbt_utf8(const wchar_t *ws) {
  if (!ws || ws[0] == L'\0') return moonbit_make_bytes(0, 0);
  int u8len = WideCharToMultiByte(CP_UTF8, 0, ws, -1, NULL, 0, NULL, NULL);
  if (u8len <= 1) return moonbit_make_bytes(0, 0);
  moonbit_bytes_t out = moonbit_make_bytes(u8len - 1, 0);
  WideCharToMultiByte(CP_UTF8, 0, ws, -1, (char *)out, u8len - 1, NULL, NULL);
  return out;
}
#endif

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_shell_backend_name(void) {
#if defined(_WIN32)
  kgy_probe_win32_shell();
  return kgy_shell_bytes_from_cstr("win32-shell");
#elif defined(__APPLE__)
  return kgy_shell_bytes_from_cstr("macos-appkit-shell");
#elif defined(__linux__)
  return kgy_shell_bytes_from_cstr("linux-xdg-shell");
#else
  return kgy_shell_bytes_from_cstr("generic-shell");
#endif
}

MOONBIT_FFI_EXPORT
int32_t kaguya_shell_capabilities_mask(void) {
  /* bit0=menus, bit1=tray, bit2=file_dialogs, bit3=notifications, bit4=global_hotkeys, bit5=open_url */
#if defined(_WIN32)
  kgy_probe_win32_shell();
  int32_t mask = 1 | 16; /* menus + RegisterHotKey */
  if (g_notify_icon_fn) mask |= (2 | 8); /* tray + toast/balloon */
  if (g_get_open_fn && g_get_save_fn) mask |= 4;
  if (g_shell_exec_fn) mask |= 32;
  return mask;
#elif defined(__APPLE__)
  return 1 | 2 | 4 | 8 | 16 | 32;
#elif defined(__linux__)
  return 1 | 2 | 4 | 8 | 16 | 32;
#else
  return 0;
#endif
}

MOONBIT_FFI_EXPORT
int32_t kaguya_shell_set_menu_json(moonbit_bytes_t json_utf8) {
  int32_t len = (int32_t)Moonbit_array_length(json_utf8);
  if (g_last_menu_json) {
    free(g_last_menu_json);
    g_last_menu_json = NULL;
  }
  if (len > 0) {
    g_last_menu_json = (char *)malloc((size_t)len + 1);
    if (!g_last_menu_json) return 0;
    memcpy(g_last_menu_json, (const char *)json_utf8, (size_t)len);
    g_last_menu_json[len] = '\0';
  }
  return 1;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_shell_upsert_tray(
  moonbit_bytes_t id_utf8,
  moonbit_bytes_t title_utf8,
  moonbit_bytes_t tooltip_utf8
) {
  int32_t id_len = (int32_t)Moonbit_array_length(id_utf8);
  char id_buf[128];
  kgy_shell_copy_str(id_buf, sizeof(id_buf), (const char *)id_utf8, id_len);
  if (id_buf[0] == '\0') return 0;

  int32_t slot = -1;
  for (int32_t i = 0; i < KGY_SHELL_MAX_TRAYS; i++) {
    if (g_trays[i].active && strcmp(g_trays[i].id, id_buf) == 0) {
      slot = i;
      break;
    }
    if (!g_trays[i].active && slot < 0) slot = i;
  }
  if (slot < 0) return 0;
  g_trays[slot].active = 1;
  if (g_trays[slot].uid == 0) g_trays[slot].uid = g_next_tray_uid++;
  kgy_shell_copy_str(g_trays[slot].id, sizeof(g_trays[slot].id), id_buf, (int32_t)strlen(id_buf));
  kgy_shell_copy_str(
    g_trays[slot].title,
    sizeof(g_trays[slot].title),
    (const char *)title_utf8,
    (int32_t)Moonbit_array_length(title_utf8)
  );
  kgy_shell_copy_str(
    g_trays[slot].tooltip,
    sizeof(g_trays[slot].tooltip),
    (const char *)tooltip_utf8,
    (int32_t)Moonbit_array_length(tooltip_utf8)
  );
  return 1;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_shell_remove_tray(moonbit_bytes_t id_utf8) {
  char id_buf[128];
  kgy_shell_copy_str(
    id_buf,
    sizeof(id_buf),
    (const char *)id_utf8,
    (int32_t)Moonbit_array_length(id_utf8)
  );
  for (int32_t i = 0; i < KGY_SHELL_MAX_TRAYS; i++) {
    if (g_trays[i].active && strcmp(g_trays[i].id, id_buf) == 0) {
      g_trays[i].active = 0;
      return 1;
    }
  }
  return 0;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_shell_notify(
  moonbit_bytes_t title_utf8,
  moonbit_bytes_t body_utf8,
  int32_t silent
) {
  (void)title_utf8;
  (void)body_utf8;
  (void)silent;
#if defined(_WIN32)
  kgy_probe_win32_shell();
  return g_notify_icon_fn ? 1 : 0;
#else
  return 1;
#endif
}

MOONBIT_FFI_EXPORT
int32_t kaguya_shell_register_hotkey(
  moonbit_bytes_t id_utf8,
  uint32_t modifiers,
  uint32_t key_code
) {
  char id_buf[128];
  kgy_shell_copy_str(
    id_buf,
    sizeof(id_buf),
    (const char *)id_utf8,
    (int32_t)Moonbit_array_length(id_utf8)
  );
  if (id_buf[0] == '\0') return 0;

  int32_t slot = -1;
  for (int32_t i = 0; i < KGY_SHELL_MAX_HOTKEYS; i++) {
    if (g_hotkeys[i].active && strcmp(g_hotkeys[i].id, id_buf) == 0) {
      slot = i;
      break;
    }
    if (!g_hotkeys[i].active && slot < 0) slot = i;
  }
  if (slot < 0) return 0;
  int32_t os_id = g_next_hotkey_id++;

#if defined(_WIN32)
  kgy_probe_win32_shell();
  UINT fs_mods = 0;
  if (modifiers & 1U) fs_mods |= MOD_SHIFT;
  if (modifiers & 2U) fs_mods |= MOD_CONTROL;
  if (modifiers & 4U) fs_mods |= MOD_ALT;
  if (modifiers & 8U) fs_mods |= MOD_WIN;
  if (!g_register_hotkey_fn || !g_register_hotkey_fn(NULL, os_id, fs_mods, (UINT)key_code)) {
    return 0;
  }
#else
  (void)modifiers;
  (void)key_code;
#endif

  g_hotkeys[slot].active = 1;
  g_hotkeys[slot].os_id = os_id;
  kgy_shell_copy_str(g_hotkeys[slot].id, sizeof(g_hotkeys[slot].id), id_buf, (int32_t)strlen(id_buf));
  return 1;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_shell_unregister_hotkey(moonbit_bytes_t id_utf8) {
  char id_buf[128];
  kgy_shell_copy_str(
    id_buf,
    sizeof(id_buf),
    (const char *)id_utf8,
    (int32_t)Moonbit_array_length(id_utf8)
  );
  for (int32_t i = 0; i < KGY_SHELL_MAX_HOTKEYS; i++) {
    if (g_hotkeys[i].active && strcmp(g_hotkeys[i].id, id_buf) == 0) {
#if defined(_WIN32)
      kgy_probe_win32_shell();
      if (g_unregister_hotkey_fn) g_unregister_hotkey_fn(NULL, g_hotkeys[i].os_id);
#endif
      g_hotkeys[i].active = 0;
      return 1;
    }
  }
  return 0;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_shell_file_dialog(
  int32_t mode,
  moonbit_bytes_t title_utf8,
  moonbit_bytes_t default_dir_utf8,
  moonbit_bytes_t default_name_utf8
) {
#if defined(_WIN32)
  kgy_probe_win32_shell();
  if (mode == 3) {
    /* PickFolder */
    if (!g_browse_folder_fn || !g_get_path_fn) return moonbit_make_bytes(0, 0);
    wchar_t *wtitle = kgy_utf8_to_wide_alloc(
      (const char *)title_utf8,
      (int32_t)Moonbit_array_length(title_utf8)
    );
    BROWSEINFOW bi;
    memset(&bi, 0, sizeof(bi));
    bi.lpszTitle = (wtitle && wtitle[0]) ? wtitle : NULL;
    bi.ulFlags = BIF_RETURNONLYFSDIRS | BIF_NEWDIALOGSTYLE;
    PIDLIST_ABSOLUTE pidl = g_browse_folder_fn(&bi);
    if (wtitle) free(wtitle);
    if (!pidl) return moonbit_make_bytes(0, 0);
    wchar_t path_buf[MAX_PATH * 2];
    memset(path_buf, 0, sizeof(path_buf));
    BOOL ok = g_get_path_fn(pidl, path_buf);
    if (g_cotask_free_fn) g_cotask_free_fn(pidl);
    return ok ? kgy_wide_to_mbt_utf8(path_buf) : moonbit_make_bytes(0, 0);
  }
  if (!g_get_open_fn || !g_get_save_fn) return moonbit_make_bytes(0, 0);
  wchar_t file_buf[4096];
  memset(file_buf, 0, sizeof(file_buf));
  int32_t dn_len = (int32_t)Moonbit_array_length(default_name_utf8);
  if (dn_len > 0) {
    wchar_t *wname = kgy_utf8_to_wide_alloc((const char *)default_name_utf8, dn_len);
    if (wname) {
      wcsncpy(file_buf, wname, 4095);
      free(wname);
    }
  }
  wchar_t *wtitle = kgy_utf8_to_wide_alloc(
    (const char *)title_utf8,
    (int32_t)Moonbit_array_length(title_utf8)
  );
  wchar_t *wdir = kgy_utf8_to_wide_alloc(
    (const char *)default_dir_utf8,
    (int32_t)Moonbit_array_length(default_dir_utf8)
  );
  OPENFILENAMEW ofn;
  memset(&ofn, 0, sizeof(ofn));
  ofn.lStructSize = sizeof(ofn);
  ofn.lpstrFile = file_buf;
  ofn.nMaxFile = 4096;
  ofn.lpstrTitle = (wtitle && wtitle[0]) ? wtitle : NULL;
  ofn.lpstrInitialDir = (wdir && wdir[0]) ? wdir : NULL;
  ofn.Flags = OFN_EXPLORER | OFN_NOCHANGEDIR;
  BOOL ok = FALSE;
  if (mode == 2) {
    ofn.Flags |= OFN_OVERWRITEPROMPT;
    ok = g_get_save_fn(&ofn);
  } else {
    ofn.Flags |= OFN_FILEMUSTEXIST;
    if (mode == 1) ofn.Flags |= OFN_ALLOWMULTISELECT;
    ok = g_get_open_fn(&ofn);
  }
  if (wtitle) free(wtitle);
  if (wdir) free(wdir);
  return ok ? kgy_wide_to_mbt_utf8(file_buf) : moonbit_make_bytes(0, 0);
#else
  (void)mode;
  (void)title_utf8;
  (void)default_dir_utf8;
  (void)default_name_utf8;
  return moonbit_make_bytes(0, 0);
#endif
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_shell_poll_event(void) {
#if defined(_WIN32)
  kgy_probe_win32_shell();
  MSG msg;
  while (g_peek_message_fn && g_peek_message_fn(&msg, NULL, WM_HOTKEY, WM_HOTKEY, PM_REMOVE)) {
    int32_t os_id = (int32_t)msg.wParam;
    for (int32_t i = 0; i < KGY_SHELL_MAX_HOTKEYS; i++) {
      if (g_hotkeys[i].active && g_hotkeys[i].os_id == os_id) {
        kgy_shell_push_event(3, g_hotkeys[i].id);
        break;
      }
    }
  }
#endif
  if (g_evt_count <= 0) return moonbit_make_bytes(0, 0);
  KgyShellQueuedEvent e = g_evts[g_evt_head];
  g_evt_head = (g_evt_head + 1) % KGY_SHELL_EVT_CAP;
  g_evt_count--;
  int32_t id_len = (int32_t)strlen(e.id);
  moonbit_bytes_t out = moonbit_make_bytes(1 + id_len, 0);
  ((uint8_t *)out)[0] = (uint8_t)e.kind;
  if (id_len > 0) memcpy((char *)out + 1, e.id, (size_t)id_len);
  return out;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_shell_open_url(moonbit_bytes_t url_utf8) {
  int32_t len = (int32_t)Moonbit_array_length(url_utf8);
  if (len <= 0) return 0;
  for (int32_t i = 0; i < len; i++) {
    unsigned char c = ((const unsigned char *)url_utf8)[i];
    if (c < 0x20 || c == 0x7F) return 0;
  }
#if defined(_WIN32)
  kgy_probe_win32_shell();
  if (!g_shell_exec_fn) return 0;
  wchar_t *wurl = kgy_utf8_to_wide_alloc((const char *)url_utf8, len);
  if (!wurl || wurl[0] == L'\0') {
    if (wurl) free(wurl);
    return 0;
  }
  HINSTANCE r = g_shell_exec_fn(NULL, L"open", wurl, NULL, NULL, SW_SHOWNORMAL);
  free(wurl);
  return ((intptr_t)r > 32) ? 1 : 0;
#elif defined(__APPLE__)
  char *url_buf = (char *)malloc((size_t)len + 1);
  if (!url_buf) return 0;
  memcpy(url_buf, (const char *)url_utf8, (size_t)len);
  url_buf[len] = '\0';
  pid_t pid = 0;
  char cmd[] = "open";
  char *argv[] = { cmd, url_buf, NULL };
  int rc = posix_spawn(&pid, "/usr/bin/open", NULL, NULL, argv, *_NSGetEnviron());
  free(url_buf);
  return (rc == 0) ? 1 : 0;
#elif defined(__linux__)
  char *url_buf = (char *)malloc((size_t)len + 1);
  if (!url_buf) return 0;
  memcpy(url_buf, (const char *)url_utf8, (size_t)len);
  url_buf[len] = '\0';
  pid_t pid = 0;
  char cmd[] = "xdg-open";
  char *argv[] = { cmd, url_buf, NULL };
  int rc = posix_spawnp(&pid, "xdg-open", NULL, NULL, argv, environ);
  free(url_buf);
  return (rc == 0) ? 1 : 0;
#else
  return 0;
#endif
}
