#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "moonbit.h"

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <wincred.h>

typedef BOOL (WINAPI *pfn_CredReadW)(LPCWSTR, DWORD, DWORD, PCREDENTIALW *);
typedef BOOL (WINAPI *pfn_CredWriteW)(PCREDENTIALW, DWORD);
typedef BOOL (WINAPI *pfn_CredDeleteW)(LPCWSTR, DWORD, DWORD);
typedef VOID (WINAPI *pfn_CredFree)(PVOID);

static wchar_t *kgy_to_wide(const char *s, int len) {
  int wlen = MultiByteToWideChar(CP_UTF8, 0, s, len, NULL, 0);
  if (wlen <= 0) return NULL;
  wchar_t *out = (wchar_t *)calloc((size_t)wlen + 1, sizeof(wchar_t));
  if (!out) return NULL;
  MultiByteToWideChar(CP_UTF8, 0, s, len, out, wlen);
  return out;
}
#else
#include <sys/stat.h>
#include <unistd.h>
#endif

static void kgy_ensure_parent_dir(const char *path) {
  char buf[1024];
  size_t n = strlen(path);
  if (n >= sizeof(buf)) return;
  memcpy(buf, path, n + 1);
  for (size_t i = 1; i < n; i++) {
    if (buf[i] == '/' || buf[i] == '\\') {
      char saved = buf[i];
      buf[i] = '\0';
#ifdef _WIN32
      CreateDirectoryA(buf, NULL);
#else
      mkdir(buf, 0700);
#endif
      buf[i] = saved;
    }
  }
}

MOONBIT_FFI_EXPORT moonbit_bytes_t kaguya_storage_prefs_path(moonbit_bytes_t app_name) {
  char name[128];
  int32_t n = (int32_t)Moonbit_array_length(app_name);
  if (n <= 0 || n >= (int32_t)sizeof(name)) {
    strcpy(name, "kaguya");
  } else {
    memcpy(name, app_name, (size_t)n);
    name[n] = '\0';
  }
  char out[1024];
#ifdef _WIN32
  const char *base = getenv("APPDATA");
  if (!base || !base[0]) base = ".";
  snprintf(out, sizeof(out), "%s\\%s\\prefs.json", base, name);
#elif defined(__APPLE__)
  const char *home = getenv("HOME");
  if (!home || !home[0]) home = ".";
  snprintf(out, sizeof(out), "%s/Library/Application Support/%s/prefs.json", home, name);
#else
  const char *xdg = getenv("XDG_CONFIG_HOME");
  if (xdg && xdg[0]) {
    snprintf(out, sizeof(out), "%s/%s/prefs.json", xdg, name);
  } else {
    const char *home = getenv("HOME");
    if (!home || !home[0]) home = ".";
    snprintf(out, sizeof(out), "%s/.config/%s/prefs.json", home, name);
  }
#endif
  size_t len = strlen(out);
  moonbit_bytes_t res = moonbit_make_bytes((int32_t)len, 0);
  memcpy(res, out, len);
  return res;
}

MOONBIT_FFI_EXPORT moonbit_bytes_t kaguya_storage_read_file(moonbit_bytes_t path_utf8) {
  int32_t plen = (int32_t)Moonbit_array_length(path_utf8);
  char *path = (char *)malloc((size_t)plen + 1);
  if (!path) return moonbit_make_bytes(0, 0);
  memcpy(path, path_utf8, (size_t)plen);
  path[plen] = '\0';
  FILE *f = fopen(path, "rb");
  free(path);
  if (!f) return moonbit_make_bytes(0, 0);
  fseek(f, 0, SEEK_END);
  long sz = ftell(f);
  if (sz <= 0) {
    fclose(f);
    return moonbit_make_bytes(0, 0);
  }
  fseek(f, 0, SEEK_SET);
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)sz, 0);
  size_t got = fread(out, 1, (size_t)sz, f);
  fclose(f);
  if ((long)got != sz) return moonbit_make_bytes(0, 0);
  return out;
}

MOONBIT_FFI_EXPORT int32_t kaguya_storage_atomic_write_file(
    moonbit_bytes_t path_utf8,
    moonbit_bytes_t content) {
  int32_t plen = (int32_t)Moonbit_array_length(path_utf8);
  int32_t clen = (int32_t)Moonbit_array_length(content);
  char *path = (char *)malloc((size_t)plen + 1);
  char *tmp = (char *)malloc((size_t)plen + 8);
  if (!path || !tmp) {
    free(path);
    free(tmp);
    return 0;
  }
  memcpy(path, path_utf8, (size_t)plen);
  path[plen] = '\0';
  snprintf(tmp, (size_t)plen + 8, "%s.tmp", path);
  kgy_ensure_parent_dir(path);

  FILE *f = fopen(tmp, "wb");
  if (!f) {
    free(path);
    free(tmp);
    return 0;
  }
  size_t wrote = clen > 0 ? fwrite(content, 1, (size_t)clen, f) : 0;
  int ok = (wrote == (size_t)clen) && (fflush(f) == 0);
  fclose(f);
  if (!ok) {
    remove(tmp);
    free(path);
    free(tmp);
    return 0;
  }
#ifdef _WIN32
  int moved = MoveFileExA(tmp, path, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH) ? 1 : 0;
#else
  int moved = (rename(tmp, path) == 0) ? 1 : 0;
#endif
  free(path);
  free(tmp);
  return moved;
}

MOONBIT_FFI_EXPORT int32_t kaguya_storage_secure_set(
    moonbit_bytes_t target_utf8,
    moonbit_bytes_t secret_utf8) {
#ifdef _WIN32
  HMODULE mod = LoadLibraryA("advapi32.dll");
  if (!mod) return 0;
  pfn_CredWriteW fnWrite = (pfn_CredWriteW)(void *)GetProcAddress(mod, "CredWriteW");
  if (!fnWrite) { FreeLibrary(mod); return 0; }
  wchar_t *wtarget = kgy_to_wide((const char *)target_utf8, (int)Moonbit_array_length(target_utf8));
  if (!wtarget) { FreeLibrary(mod); return 0; }
  CREDENTIALW cred;
  memset(&cred, 0, sizeof(cred));
  cred.Type = CRED_TYPE_GENERIC;
  cred.TargetName = wtarget;
  cred.CredentialBlobSize = (DWORD)Moonbit_array_length(secret_utf8);
  cred.CredentialBlob = (LPBYTE)secret_utf8;
  cred.Persist = CRED_PERSIST_LOCAL_MACHINE;
  BOOL ok = fnWrite(&cred, 0);
  free(wtarget);
  FreeLibrary(mod);
  return ok ? 1 : 0;
#else
  (void)target_utf8;
  (void)secret_utf8;
  return 0;
#endif
}

MOONBIT_FFI_EXPORT moonbit_bytes_t kaguya_storage_secure_get(moonbit_bytes_t target_utf8) {
#ifdef _WIN32
  HMODULE mod = LoadLibraryA("advapi32.dll");
  if (!mod) return moonbit_make_bytes(0, 0);
  pfn_CredReadW fnRead = (pfn_CredReadW)(void *)GetProcAddress(mod, "CredReadW");
  pfn_CredFree fnFree = (pfn_CredFree)(void *)GetProcAddress(mod, "CredFree");
  if (!fnRead || !fnFree) { FreeLibrary(mod); return moonbit_make_bytes(0, 0); }
  wchar_t *wtarget = kgy_to_wide((const char *)target_utf8, (int)Moonbit_array_length(target_utf8));
  if (!wtarget) { FreeLibrary(mod); return moonbit_make_bytes(0, 0); }
  PCREDENTIALW pcred = NULL;
  moonbit_bytes_t out = moonbit_make_bytes(0, 0);
  if (fnRead(wtarget, CRED_TYPE_GENERIC, 0, &pcred) && pcred) {
    out = moonbit_make_bytes((int32_t)pcred->CredentialBlobSize, 0);
    if (pcred->CredentialBlobSize > 0) {
      memcpy(out, pcred->CredentialBlob, pcred->CredentialBlobSize);
    }
    fnFree(pcred);
  }
  free(wtarget);
  FreeLibrary(mod);
  return out;
#else
  (void)target_utf8;
  return moonbit_make_bytes(0, 0);
#endif
}

MOONBIT_FFI_EXPORT int32_t kaguya_storage_secure_delete(moonbit_bytes_t target_utf8) {
#ifdef _WIN32
  HMODULE mod = LoadLibraryA("advapi32.dll");
  if (!mod) return 0;
  pfn_CredDeleteW fnDel = (pfn_CredDeleteW)(void *)GetProcAddress(mod, "CredDeleteW");
  if (!fnDel) { FreeLibrary(mod); return 0; }
  wchar_t *wtarget = kgy_to_wide((const char *)target_utf8, (int)Moonbit_array_length(target_utf8));
  if (!wtarget) { FreeLibrary(mod); return 0; }
  BOOL ok = fnDel(wtarget, CRED_TYPE_GENERIC, 0);
  free(wtarget);
  FreeLibrary(mod);
  return ok ? 1 : 0;
#else
  (void)target_utf8;
  return 0;
#endif
}
