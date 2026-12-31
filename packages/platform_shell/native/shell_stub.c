#ifndef _CRT_SECURE_NO_WARNINGS
#define _CRT_SECURE_NO_WARNINGS
#endif
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include "moonbit.h"

#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <wchar.h>
#include <windows.h>
#include <commdlg.h>
#include <shellapi.h>
#include <shlobj.h>
#elif defined(__APPLE__) || defined(__linux__)
#include <errno.h>
#include <fcntl.h>
#include <spawn.h>
#include <sys/wait.h>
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
#define KGY_SHELL_MAX_READ_BYTES (64 * 1024 * 1024)
#define KGY_SHELL_WIN32_MULTI_BUF_CHARS 32768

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

static moonbit_bytes_t kgy_join_win32_multi_select(const wchar_t *buf, size_t max_chars) {
  size_t dir_len = 0;
  while (dir_len < max_chars && buf[dir_len] != L'\0') dir_len++;
  if (dir_len == 0) return moonbit_make_bytes(0, 0);

  /* Single file selected: only one NUL-terminated string followed by L'\0' */
  if (dir_len + 1 >= max_chars || buf[dir_len + 1] == L'\0') {
    return kgy_wide_to_mbt_utf8(buf);
  }

  /* Multiple files selected: dir\0name1\0name2\0\0 */
  int dir_u8_len = WideCharToMultiByte(CP_UTF8, 0, buf, (int)dir_len, NULL, 0, NULL, NULL);
  if (dir_u8_len <= 0) return moonbit_make_bytes(0, 0);
  char *dir_u8 = (char *)malloc((size_t)dir_u8_len);
  if (!dir_u8) return moonbit_make_bytes(0, 0);
  WideCharToMultiByte(CP_UTF8, 0, buf, (int)dir_len, dir_u8, dir_u8_len, NULL, NULL);
  int need_sep = (dir_u8[dir_u8_len - 1] != '\\' && dir_u8[dir_u8_len - 1] != '/') ? 1 : 0;

  /* Pass 1: measure total UTF-8 length */
  size_t total_len = 0;
  size_t count = 0;
  size_t pos = dir_len + 1;
  while (pos < max_chars && buf[pos] != L'\0') {
    size_t name_len = 0;
    while (pos + name_len < max_chars && buf[pos + name_len] != L'\0') name_len++;
    if (name_len > 0) {
      int name_u8_len = WideCharToMultiByte(
        CP_UTF8, 0, buf + pos, (int)name_len, NULL, 0, NULL, NULL
      );
      if (name_u8_len > 0) {
        if (count > 0) total_len += 1;
        total_len += (size_t)dir_u8_len + (size_t)need_sep + (size_t)name_u8_len;
        count++;
      }
    }
    pos += name_len + 1;
  }

  if (count == 0 || total_len > (size_t)0x7FFFFFFF) {
    free(dir_u8);
    return moonbit_make_bytes(0, 0);
  }

  /* Pass 2: encode joined UTF-8 paths separated by '\n' */
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)total_len, 0);
  char *dst = (char *)out;
  size_t offset = 0;
  size_t written_count = 0;
  pos = dir_len + 1;
  while (pos < max_chars && buf[pos] != L'\0') {
    size_t name_len = 0;
    while (pos + name_len < max_chars && buf[pos + name_len] != L'\0') name_len++;
    if (name_len > 0) {
      int name_u8_len = WideCharToMultiByte(
        CP_UTF8, 0, buf + pos, (int)name_len, NULL, 0, NULL, NULL
      );
      if (name_u8_len > 0) {
        if (written_count > 0) dst[offset++] = '\n';
        memcpy(dst + offset, dir_u8, (size_t)dir_u8_len);
        offset += (size_t)dir_u8_len;
        if (need_sep) dst[offset++] = '\\';
        WideCharToMultiByte(
          CP_UTF8, 0, buf + pos, (int)name_len, dst + offset, name_u8_len, NULL, NULL
        );
        offset += (size_t)name_u8_len;
        written_count++;
      }
    }
    pos += name_len + 1;
  }
  free(dir_u8);
  return out;
}
#elif defined(__APPLE__) || defined(__linux__)
static char *kgy_mbt_bytes_to_cstr(moonbit_bytes_t b) {
  int32_t len = (int32_t)Moonbit_array_length(b);
  if (len <= 0) {
    return (char *)calloc(1, 1);
  }
  char *s = (char *)malloc((size_t)len + 1);
  if (!s) return NULL;
  memcpy(s, (const char *)b, (size_t)len);
  s[len] = '\0';
  return s;
}

static int kgy_spawn_capture_stdout(
  const char *prog,
  char *const argv[],
  char **out_buf,
  size_t *out_len,
  int *exit_code
) {
  *out_buf = NULL;
  *out_len = 0;
  if (exit_code) *exit_code = -1;

  int pipefd[2];
  if (pipe(pipefd) != 0) return -1;

  posix_spawn_file_actions_t actions;
  if (posix_spawn_file_actions_init(&actions) != 0) {
    close(pipefd[0]);
    close(pipefd[1]);
    return -1;
  }
  posix_spawn_file_actions_addclose(&actions, pipefd[0]);
  posix_spawn_file_actions_adddup2(&actions, pipefd[1], STDOUT_FILENO);
  posix_spawn_file_actions_addclose(&actions, pipefd[1]);
  posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0);

  pid_t pid = 0;
#if defined(__APPLE__)
  char **envp = *_NSGetEnviron();
#else
  char **envp = environ;
#endif
  int rc = posix_spawnp(&pid, prog, &actions, NULL, argv, envp);
  posix_spawn_file_actions_destroy(&actions);
  close(pipefd[1]);
  if (rc != 0) {
    close(pipefd[0]);
    return -1;
  }

  size_t cap = 4096;
  size_t len = 0;
  char *buf = (char *)malloc(cap);
  if (!buf) {
    close(pipefd[0]);
    int st = 0;
    while (waitpid(pid, &st, 0) < 0 && errno == EINTR) {}
    return -1;
  }
  const size_t kMaxOut = 1024 * 1024;
  for (;;) {
    if (len + 1 >= cap) {
      if (cap >= kMaxOut) break;
      size_t new_cap = cap * 2;
      if (new_cap > kMaxOut) new_cap = kMaxOut;
      char *nb = (char *)realloc(buf, new_cap);
      if (!nb) break;
      buf = nb;
      cap = new_cap;
    }
    ssize_t n = read(pipefd[0], buf + len, cap - len - 1);
    if (n > 0) {
      len += (size_t)n;
    } else if (n < 0 && errno == EINTR) {
      continue;
    } else {
      break;
    }
  }
  close(pipefd[0]);

  int status = 0;
  while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
  if (exit_code) {
    if (WIFEXITED(status)) *exit_code = WEXITSTATUS(status);
    else *exit_code = -1;
  }
  buf[len] = '\0';
  *out_buf = buf;
  *out_len = len;
  return 0;
}
#endif

static int kgy_path_has_embedded_nul(moonbit_bytes_t path_utf8, int32_t len) {
  if (len <= 0) return 1;
  return memchr((const void *)path_utf8, '\0', (size_t)len) != NULL;
}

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
  const DWORD max_file_chars = KGY_SHELL_WIN32_MULTI_BUF_CHARS;
  wchar_t *file_buf = (wchar_t *)calloc((size_t)max_file_chars, sizeof(wchar_t));
  if (!file_buf) return moonbit_make_bytes(0, 0);
  int32_t dn_len = (int32_t)Moonbit_array_length(default_name_utf8);
  if (dn_len > 0) {
    wchar_t *wname = kgy_utf8_to_wide_alloc((const char *)default_name_utf8, dn_len);
    if (wname) {
      size_t wn_len = wcslen(wname);
      if (wn_len >= (size_t)max_file_chars) wn_len = (size_t)max_file_chars - 1;
      memcpy(file_buf, wname, wn_len * sizeof(wchar_t));
      file_buf[wn_len] = L'\0';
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
  ofn.nMaxFile = max_file_chars;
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
  moonbit_bytes_t result = NULL;
  if (ok) {
    if (mode == 1) {
      result = kgy_join_win32_multi_select(file_buf, (size_t)max_file_chars);
    } else {
      result = kgy_wide_to_mbt_utf8(file_buf);
    }
  }
  free(file_buf);
  return result ? result : moonbit_make_bytes(0, 0);
#elif defined(__linux__)
  char *title_s = kgy_mbt_bytes_to_cstr(title_utf8);
  char *dir_s = kgy_mbt_bytes_to_cstr(default_dir_utf8);
  char *name_s = kgy_mbt_bytes_to_cstr(default_name_utf8);
  if (!title_s || !dir_s || !name_s) {
    free(title_s);
    free(dir_s);
    free(name_s);
    return moonbit_make_bytes(0, 0);
  }

  char *combined_path = NULL;
  if (dir_s[0] != '\0' && name_s[0] != '\0') {
    size_t dl = strlen(dir_s);
    size_t nl = strlen(name_s);
    int need_slash = (dir_s[dl - 1] != '/') ? 1 : 0;
    combined_path = (char *)malloc(dl + (size_t)need_slash + nl + 1);
    if (combined_path) {
      memcpy(combined_path, dir_s, dl);
      if (need_slash) combined_path[dl] = '/';
      memcpy(combined_path + dl + need_slash, name_s, nl + 1);
    }
  } else if (dir_s[0] != '\0') {
    size_t dl = strlen(dir_s);
    int need_slash = (dir_s[dl - 1] != '/') ? 1 : 0;
    combined_path = (char *)malloc(dl + (size_t)need_slash + 1);
    if (combined_path) {
      memcpy(combined_path, dir_s, dl);
      if (need_slash) combined_path[dl] = '/';
      combined_path[dl + need_slash] = '\0';
    }
  } else if (name_s[0] != '\0') {
    size_t nl = strlen(name_s);
    combined_path = (char *)malloc(nl + 1);
    if (combined_path) memcpy(combined_path, name_s, nl + 1);
  }

  char *title_arg = NULL;
  if (title_s[0] != '\0') {
    size_t tl = strlen(title_s);
    title_arg = (char *)malloc(8 + tl + 1);
    if (title_arg) {
      memcpy(title_arg, "--title=", 8);
      memcpy(title_arg + 8, title_s, tl + 1);
    }
  }
  char *file_arg = NULL;
  if (combined_path && combined_path[0] != '\0') {
    size_t fl = strlen(combined_path);
    file_arg = (char *)malloc(11 + fl + 1);
    if (file_arg) {
      memcpy(file_arg, "--filename=", 11);
      memcpy(file_arg + 11, combined_path, fl + 1);
    }
  }

  char prog_zenity[] = "zenity";
  char arg_fs[] = "--file-selection";
  char arg_mult[] = "--multiple";
  char arg_sep[] = "--separator=\n";
  char arg_save[] = "--save";
  char arg_confirm[] = "--confirm-overwrite";
  char arg_dir[] = "--directory";

  char *zargv[10];
  int zc = 0;
  zargv[zc++] = prog_zenity;
  zargv[zc++] = arg_fs;
  if (mode == 1) {
    zargv[zc++] = arg_mult;
    zargv[zc++] = arg_sep;
  } else if (mode == 2) {
    zargv[zc++] = arg_save;
    zargv[zc++] = arg_confirm;
  } else if (mode == 3) {
    zargv[zc++] = arg_dir;
  }
  if (title_arg) zargv[zc++] = title_arg;
  if (file_arg) zargv[zc++] = file_arg;
  zargv[zc] = NULL;

  char *out_buf = NULL;
  size_t out_len = 0;
  int exit_code = -1;
  int rc = kgy_spawn_capture_stdout("zenity", zargv, &out_buf, &out_len, &exit_code);
  moonbit_bytes_t result = NULL;

  if (rc == 0 && exit_code != 127) {
    if (exit_code == 0 && out_len > 0 && out_len <= (size_t)0x7FFFFFFF) {
      result = moonbit_make_bytes((int32_t)out_len, 0);
      memcpy((char *)result, out_buf, out_len);
    }
  } else {
    /* Fallback to kdialog when zenity is unavailable */
    free(out_buf);
    out_buf = NULL;
    out_len = 0;
    exit_code = -1;

    char prog_kdialog[] = "kdialog";
    char arg_ktitle[] = "--title";
    char arg_kopen[] = "--getopenfilename";
    char arg_kmult[] = "--multiple";
    char arg_ksep[] = "--separate-output";
    char arg_ksave[] = "--getsavefilename";
    char arg_kdir[] = "--getexistingdirectory";
    char arg_dot[] = ".";
    char *start_path = (combined_path && combined_path[0] != '\0') ? combined_path : arg_dot;

    char *kargv[10];
    int kc = 0;
    kargv[kc++] = prog_kdialog;
    if (title_s[0] != '\0') {
      kargv[kc++] = arg_ktitle;
      kargv[kc++] = title_s;
    }
    if (mode == 1) {
      kargv[kc++] = arg_kopen;
      kargv[kc++] = arg_kmult;
      kargv[kc++] = arg_ksep;
      kargv[kc++] = start_path;
    } else if (mode == 2) {
      kargv[kc++] = arg_ksave;
      kargv[kc++] = start_path;
    } else if (mode == 3) {
      kargv[kc++] = arg_kdir;
      kargv[kc++] = start_path;
    } else {
      kargv[kc++] = arg_kopen;
      kargv[kc++] = start_path;
    }
    kargv[kc] = NULL;

    rc = kgy_spawn_capture_stdout("kdialog", kargv, &out_buf, &out_len, &exit_code);
    if (rc == 0 && exit_code == 0 && out_len > 0 && out_len <= (size_t)0x7FFFFFFF) {
      result = moonbit_make_bytes((int32_t)out_len, 0);
      memcpy((char *)result, out_buf, out_len);
    }
  }

  free(out_buf);
  free(file_arg);
  free(title_arg);
  free(combined_path);
  free(title_s);
  free(dir_s);
  free(name_s);
  return result ? result : moonbit_make_bytes(0, 0);
#elif defined(__APPLE__)
  char *title_s = kgy_mbt_bytes_to_cstr(title_utf8);
  char *dir_s = kgy_mbt_bytes_to_cstr(default_dir_utf8);
  char *name_s = kgy_mbt_bytes_to_cstr(default_name_utf8);
  if (!title_s || !dir_s || !name_s) {
    free(title_s);
    free(dir_s);
    free(name_s);
    return moonbit_make_bytes(0, 0);
  }

  const char *script = NULL;
  if (mode == 1) {
    script =
      "on run argv\n"
      "  set dlgTitle to item 1 of argv\n"
      "  set defDir to item 2 of argv\n"
      "  if dlgTitle is not \"\" and defDir is not \"\" then\n"
      "    set fs to choose file with prompt dlgTitle default location (POSIX file defDir) with multiple selections allowed\n"
      "  else if dlgTitle is not \"\" then\n"
      "    set fs to choose file with prompt dlgTitle with multiple selections allowed\n"
      "  else if defDir is not \"\" then\n"
      "    set fs to choose file default location (POSIX file defDir) with multiple selections allowed\n"
      "  else\n"
      "    set fs to choose file with multiple selections allowed\n"
      "  end if\n"
      "  set outList to {}\n"
      "  repeat with f in fs\n"
      "    set end of outList to POSIX path of f\n"
      "  end repeat\n"
      "  set AppleScript's text item delimiters to linefeed\n"
      "  return outList as text\n"
      "end run";
  } else if (mode == 2) {
    script =
      "on run argv\n"
      "  set dlgTitle to item 1 of argv\n"
      "  set defDir to item 2 of argv\n"
      "  set defName to item 3 of argv\n"
      "  if defDir is not \"\" then\n"
      "    if defName is not \"\" then\n"
      "      set f to choose file name with prompt dlgTitle default name defName default location (POSIX file defDir)\n"
      "    else\n"
      "      set f to choose file name with prompt dlgTitle default location (POSIX file defDir)\n"
      "    end if\n"
      "  else\n"
      "    if defName is not \"\" then\n"
      "      set f to choose file name with prompt dlgTitle default name defName\n"
      "    else\n"
      "      set f to choose file name with prompt dlgTitle\n"
      "    end if\n"
      "  end if\n"
      "  return POSIX path of f\n"
      "end run";
  } else if (mode == 3) {
    script =
      "on run argv\n"
      "  set dlgTitle to item 1 of argv\n"
      "  set defDir to item 2 of argv\n"
      "  if dlgTitle is not \"\" and defDir is not \"\" then\n"
      "    set f to choose folder with prompt dlgTitle default location (POSIX file defDir)\n"
      "  else if dlgTitle is not \"\" then\n"
      "    set f to choose folder with prompt dlgTitle\n"
      "  else if defDir is not \"\" then\n"
      "    set f to choose folder default location (POSIX file defDir)\n"
      "  else\n"
      "    set f to choose folder\n"
      "  end if\n"
      "  return POSIX path of f\n"
      "end run";
  } else {
    script =
      "on run argv\n"
      "  set dlgTitle to item 1 of argv\n"
      "  set defDir to item 2 of argv\n"
      "  if dlgTitle is not \"\" and defDir is not \"\" then\n"
      "    set f to choose file with prompt dlgTitle default location (POSIX file defDir)\n"
      "  else if dlgTitle is not \"\" then\n"
      "    set f to choose file with prompt dlgTitle\n"
      "  else if defDir is not \"\" then\n"
      "    set f to choose file default location (POSIX file defDir)\n"
      "  else\n"
      "    set f to choose file\n"
      "  end if\n"
      "  return POSIX path of f\n"
      "end run";
  }

  char prog_osa[] = "osascript";
  char arg_e[] = "-e";
  char arg_dd[] = "--";
  char *argv[] = { prog_osa, arg_e, (char *)script, arg_dd, title_s, dir_s, name_s, NULL };
  char *out_buf = NULL;
  size_t out_len = 0;
  int exit_code = -1;
  int rc = kgy_spawn_capture_stdout("osascript", argv, &out_buf, &out_len, &exit_code);
  moonbit_bytes_t result = NULL;
  if (rc == 0 && exit_code == 0 && out_len > 0 && out_len <= (size_t)0x7FFFFFFF) {
    result = moonbit_make_bytes((int32_t)out_len, 0);
    memcpy((char *)result, out_buf, out_len);
  }
  free(out_buf);
  free(title_s);
  free(dir_s);
  free(name_s);
  return result ? result : moonbit_make_bytes(0, 0);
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

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_shell_read_file_bytes(moonbit_bytes_t path_utf8) {
  int32_t len = (int32_t)Moonbit_array_length(path_utf8);
  if (kgy_path_has_embedded_nul(path_utf8, len)) {
    return moonbit_make_bytes(0, 0);
  }

  FILE *fp = NULL;
#if defined(_WIN32)
  wchar_t *wpath = kgy_utf8_to_wide_alloc((const char *)path_utf8, len);
  if (!wpath || wpath[0] == L'\0') {
    if (wpath) free(wpath);
    return moonbit_make_bytes(0, 0);
  }
  fp = _wfopen(wpath, L"rb");
  free(wpath);
  if (!fp) return moonbit_make_bytes(0, 0);
  struct __stat64 st;
  if (_fstat64(_fileno(fp), &st) != 0 || (st.st_mode & _S_IFREG) == 0) {
    fclose(fp);
    return moonbit_make_bytes(0, 0);
  }
  int64_t fsize64 = (int64_t)st.st_size;
#else
  char *cpath = (char *)malloc((size_t)len + 1);
  if (!cpath) return moonbit_make_bytes(0, 0);
  memcpy(cpath, (const char *)path_utf8, (size_t)len);
  cpath[len] = '\0';
  fp = fopen(cpath, "rb");
  free(cpath);
  if (!fp) return moonbit_make_bytes(0, 0);
  struct stat st;
  if (fstat(fileno(fp), &st) != 0 || !S_ISREG(st.st_mode)) {
    fclose(fp);
    return moonbit_make_bytes(0, 0);
  }
  int64_t fsize64 = (int64_t)st.st_size;
#endif

  if (fsize64 < 0 || fsize64 > (int64_t)KGY_SHELL_MAX_READ_BYTES) {
    fclose(fp);
    return moonbit_make_bytes(0, 0);
  }
  int32_t fsize = (int32_t)fsize64;
  moonbit_bytes_t out = moonbit_make_bytes(1 + fsize, 0);
  ((uint8_t *)out)[0] = 1;
  if (fsize == 0) {
    fclose(fp);
    return out;
  }

  size_t got = 0;
  while (got < (size_t)fsize) {
    size_t n = fread((uint8_t *)out + 1 + got, 1, (size_t)fsize - got, fp);
    if (n == 0) break;
    got += n;
  }
  int err = ferror(fp);
  fclose(fp);
  if (err) {
    moonbit_decref(out);
    return moonbit_make_bytes(0, 0);
  }
  if (got != (size_t)fsize) {
    moonbit_bytes_t shrunk = moonbit_make_bytes(1 + (int32_t)got, 0);
    ((uint8_t *)shrunk)[0] = 1;
    if (got > 0) memcpy((uint8_t *)shrunk + 1, (const uint8_t *)out + 1, got);
    moonbit_decref(out);
    return shrunk;
  }
  return out;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_shell_write_file_bytes(
  moonbit_bytes_t path_utf8,
  moonbit_bytes_t data
) {
  int32_t path_len = (int32_t)Moonbit_array_length(path_utf8);
  if (kgy_path_has_embedded_nul(path_utf8, path_len)) {
    return 0;
  }
  int32_t data_len = (int32_t)Moonbit_array_length(data);
  if (data_len < 0) return 0;

  FILE *fp = NULL;
#if defined(_WIN32)
  wchar_t *wpath = kgy_utf8_to_wide_alloc((const char *)path_utf8, path_len);
  if (!wpath || wpath[0] == L'\0') {
    if (wpath) free(wpath);
    return 0;
  }
  fp = _wfopen(wpath, L"wb");
  free(wpath);
#else
  char *cpath = (char *)malloc((size_t)path_len + 1);
  if (!cpath) return 0;
  memcpy(cpath, (const char *)path_utf8, (size_t)path_len);
  cpath[path_len] = '\0';
  fp = fopen(cpath, "wb");
  free(cpath);
#endif
  if (!fp) return 0;

  size_t written = 0;
  while (written < (size_t)data_len) {
    size_t n = fwrite((const uint8_t *)data + written, 1, (size_t)data_len - written, fp);
    if (n == 0) break;
    written += n;
  }
  int err = ferror(fp);
  int close_rc = fclose(fp);
  return (!err && close_rc == 0 && written == (size_t)data_len) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
int64_t kaguya_shell_file_size(moonbit_bytes_t path_utf8) {
  int32_t len = (int32_t)Moonbit_array_length(path_utf8);
  if (kgy_path_has_embedded_nul(path_utf8, len)) {
    return -1;
  }

#if defined(_WIN32)
  wchar_t *wpath = kgy_utf8_to_wide_alloc((const char *)path_utf8, len);
  if (!wpath || wpath[0] == L'\0') {
    if (wpath) free(wpath);
    return -1;
  }
  struct __stat64 st;
  int rc = _wstat64(wpath, &st);
  free(wpath);
  if (rc != 0 || (st.st_mode & _S_IFREG) == 0) return -1;
  return (int64_t)st.st_size;
#else
  char *cpath = (char *)malloc((size_t)len + 1);
  if (!cpath) return -1;
  memcpy(cpath, (const char *)path_utf8, (size_t)len);
  cpath[len] = '\0';
  struct stat st;
  int rc = stat(cpath, &st);
  free(cpath);
  if (rc != 0 || !S_ISREG(st.st_mode)) return -1;
  return (int64_t)st.st_size;
#endif
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_shell_temp_dir(void) {
#if defined(_WIN32)
  wchar_t buf[MAX_PATH * 2];
  DWORD n = GetTempPathW((DWORD)(MAX_PATH * 2), buf);
  if (n == 0 || n >= (DWORD)(MAX_PATH * 2)) return kgy_shell_bytes_from_cstr(".");
  return kgy_wide_to_mbt_utf8(buf);
#else
  const char *td = getenv("TMPDIR");
  if (!td || td[0] == '\0') td = "/tmp";
  return kgy_shell_bytes_from_cstr(td);
#endif
}

MOONBIT_FFI_EXPORT
int32_t kaguya_shell_remove_file(moonbit_bytes_t path_utf8) {
  int32_t len = (int32_t)Moonbit_array_length(path_utf8);
  if (kgy_path_has_embedded_nul(path_utf8, len)) {
    return 0;
  }
#if defined(_WIN32)
  wchar_t *wpath = kgy_utf8_to_wide_alloc((const char *)path_utf8, len);
  if (!wpath || wpath[0] == L'\0') {
    if (wpath) free(wpath);
    return 0;
  }
  int rc = _wremove(wpath);
  free(wpath);
  return (rc == 0) ? 1 : 0;
#else
  char *cpath = (char *)malloc((size_t)len + 1);
  if (!cpath) return 0;
  memcpy(cpath, (const char *)path_utf8, (size_t)len);
  cpath[len] = '\0';
  int rc = remove(cpath);
  free(cpath);
  return (rc == 0) ? 1 : 0;
#endif
}
