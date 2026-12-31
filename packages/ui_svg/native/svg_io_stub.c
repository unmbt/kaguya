#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "moonbit.h"

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#else
#include <sys/stat.h>
#include <unistd.h>
#endif

#define KGY_SVG_MAX_FILE_BYTES (16 * 1024 * 1024)

#ifdef _WIN32
static wchar_t *kgy_svg_utf8_to_wide(const char *s, int len) {
  if (!s || len <= 0) return NULL;
  int wlen = MultiByteToWideChar(CP_UTF8, 0, s, len, NULL, 0);
  if (wlen <= 0) return NULL;
  wchar_t *out = (wchar_t *)calloc((size_t)wlen + 1, sizeof(wchar_t));
  if (!out) return NULL;
  MultiByteToWideChar(CP_UTF8, 0, s, len, out, wlen);
  return out;
}
#endif

static void kgy_ensure_parent_dir(const char *path) {
  size_t n = strlen(path);
  if (n == 0 || n >= 4096) return;
  char *buf = (char *)malloc(n + 1);
  if (!buf) return;
  memcpy(buf, path, n + 1);
  for (size_t i = 1; i < n; i++) {
    if (buf[i] == '/' || buf[i] == '\\') {
      if (i == 2 && buf[1] == ':') continue;
      char saved = buf[i];
      buf[i] = '\0';
#ifdef _WIN32
      wchar_t *wdir = kgy_svg_utf8_to_wide(buf, (int)i);
      if (wdir) {
        CreateDirectoryW(wdir, NULL);
        free(wdir);
      }
#else
      mkdir(buf, 0700);
#endif
      buf[i] = saved;
    }
  }
  free(buf);
}

static char *kgy_svg_copy_cstr(moonbit_bytes_t b) {
  int32_t len = (int32_t)Moonbit_array_length(b);
  if (len <= 0) return NULL;
  char *out = (char *)malloc((size_t)len + 1);
  if (!out) return NULL;
  memcpy(out, b, (size_t)len);
  out[len] = '\0';
  return out;
}

MOONBIT_FFI_EXPORT moonbit_bytes_t kaguya_svg_read_file(moonbit_bytes_t path_utf8) {
  char *path = kgy_svg_copy_cstr(path_utf8);
  if (!path) return moonbit_make_bytes(0, 0);
#ifdef _WIN32
  wchar_t *wpath = kgy_svg_utf8_to_wide(path, (int)strlen(path));
  free(path);
  if (!wpath) return moonbit_make_bytes(0, 0);
  FILE *f = _wfopen(wpath, L"rb");
  free(wpath);
#else
  FILE *f = fopen(path, "rb");
  free(path);
#endif
  if (!f) return moonbit_make_bytes(0, 0);
  if (fseek(f, 0, SEEK_END) != 0) {
    fclose(f);
    return moonbit_make_bytes(0, 0);
  }
  long sz = ftell(f);
  if (sz <= 0 || sz > KGY_SVG_MAX_FILE_BYTES) {
    fclose(f);
    return moonbit_make_bytes(0, 0);
  }
  if (fseek(f, 0, SEEK_SET) != 0) {
    fclose(f);
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)sz, 0);
  size_t got = fread(out, 1, (size_t)sz, f);
  fclose(f);
  if ((long)got != sz) {
    return moonbit_make_bytes(0, 0);
  }
  return out;
}

MOONBIT_FFI_EXPORT int32_t kaguya_svg_atomic_write_file(
    moonbit_bytes_t path_utf8,
    moonbit_bytes_t content) {
  char *path = kgy_svg_copy_cstr(path_utf8);
  if (!path) return 0;
  size_t plen = strlen(path);
  char *tmp = (char *)malloc(plen + 8);
  if (!tmp) {
    free(path);
    return 0;
  }
  snprintf(tmp, plen + 8, "%s.tmp", path);
  kgy_ensure_parent_dir(path);

  int32_t clen = (int32_t)Moonbit_array_length(content);
#ifdef _WIN32
  wchar_t *wpath = kgy_svg_utf8_to_wide(path, (int)plen);
  wchar_t *wtmp = kgy_svg_utf8_to_wide(tmp, (int)strlen(tmp));
  free(path);
  free(tmp);
  if (!wpath || !wtmp) {
    free(wpath);
    free(wtmp);
    return 0;
  }
  FILE *f = _wfopen(wtmp, L"wb");
  if (!f) {
    free(wpath);
    free(wtmp);
    return 0;
  }
  size_t wrote = clen > 0 ? fwrite(content, 1, (size_t)clen, f) : 0;
  int ok = (wrote == (size_t)clen) && (fflush(f) == 0);
  fclose(f);
  if (!ok) {
    _wremove(wtmp);
    free(wpath);
    free(wtmp);
    return 0;
  }
  int moved = MoveFileExW(wtmp, wpath, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH) ? 1 : 0;
  if (!moved) {
    _wremove(wtmp);
  }
  free(wpath);
  free(wtmp);
  return moved;
#else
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
  int moved = (rename(tmp, path) == 0) ? 1 : 0;
  if (!moved) {
    remove(tmp);
  }
  free(path);
  free(tmp);
  return moved;
#endif
}

MOONBIT_FFI_EXPORT int32_t kaguya_svg_remove_file(moonbit_bytes_t path_utf8) {
  char *path = kgy_svg_copy_cstr(path_utf8);
  if (!path) return 0;
#ifdef _WIN32
  wchar_t *wpath = kgy_svg_utf8_to_wide(path, (int)strlen(path));
  free(path);
  if (!wpath) return 0;
  int ok = (_wremove(wpath) == 0) ? 1 : 0;
  free(wpath);
  return ok;
#else
  int ok = (remove(path) == 0) ? 1 : 0;
  free(path);
  return ok;
#endif
}
