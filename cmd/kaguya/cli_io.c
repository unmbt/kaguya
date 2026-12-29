#include <moonbit.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <windows.h>
#include <direct.h>
#include <sys/stat.h>
#else
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

static char *kgy_cli_cstr(moonbit_bytes_t b) {
  int32_t len = Moonbit_array_length(b);
  char *s = (char *)malloc((size_t)len + 1);
  if (!s) return NULL;
  if (len > 0) memcpy(s, b, (size_t)len);
  s[len] = '\0';
  return s;
}

MOONBIT_FFI_EXPORT moonbit_bytes_t kaguya_cli_read_file(moonbit_bytes_t path_b) {
  char *path = kgy_cli_cstr(path_b);
  if (!path) return moonbit_make_bytes(0, 0);
  FILE *f = fopen(path, "rb");
  free(path);
  if (!f) return moonbit_make_bytes(0, 0);
  if (fseek(f, 0, SEEK_END) != 0) {
    fclose(f);
    return moonbit_make_bytes(0, 0);
  }
  long sz = ftell(f);
  if (sz < 0) sz = 0;
  rewind(f);
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)sz, 0);
  if (sz > 0) {
    size_t n = fread(out, 1, (size_t)sz, f);
    if ((long)n < sz) {
      moonbit_bytes_t shrunk = moonbit_make_bytes((int32_t)n, 0);
      if (n > 0) memcpy(shrunk, out, n);
      moonbit_decref(out);
      out = shrunk;
    }
  }
  fclose(f);
  return out;
}

MOONBIT_FFI_EXPORT int32_t kaguya_cli_write_file(moonbit_bytes_t path_b, moonbit_bytes_t data_b) {
  char *path = kgy_cli_cstr(path_b);
  if (!path) return 0;
  FILE *f = fopen(path, "wb");
  free(path);
  if (!f) return 0;
  int32_t len = Moonbit_array_length(data_b);
  size_t wrote = len > 0 ? fwrite(data_b, 1, (size_t)len, f) : 0;
  fclose(f);
  return (int32_t)wrote == len ? 1 : 0;
}

MOONBIT_FFI_EXPORT int32_t kaguya_cli_mkdir_p(moonbit_bytes_t path_b) {
  char *path = kgy_cli_cstr(path_b);
  if (!path) return 0;
  size_t len = strlen(path);
  char *tmp = (char *)malloc(len + 1);
  if (!tmp) {
    free(path);
    return 0;
  }
  memcpy(tmp, path, len + 1);
  free(path);
  for (size_t i = 1; i < len; i++) {
    if (tmp[i] == '/' || tmp[i] == '\\') {
      if (i == 2 && tmp[1] == ':') continue;
      char saved = tmp[i];
      tmp[i] = '\0';
#ifdef _WIN32
      _mkdir(tmp);
#else
      mkdir(tmp, 0755);
#endif
      tmp[i] = saved;
    }
  }
#ifdef _WIN32
  _mkdir(tmp);
#else
  mkdir(tmp, 0755);
#endif
  free(tmp);
  return 1;
}

MOONBIT_FFI_EXPORT int32_t kaguya_cli_path_kind(moonbit_bytes_t path_b) {
  /* 0 = missing, 1 = file, 2 = directory */
  char *path = kgy_cli_cstr(path_b);
  if (!path) return 0;
  struct stat st;
  int rc = stat(path, &st);
  free(path);
  if (rc != 0) return 0;
#ifdef _WIN32
  return (st.st_mode & _S_IFDIR) ? 2 : 1;
#else
  return S_ISDIR(st.st_mode) ? 2 : 1;
#endif
}

MOONBIT_FFI_EXPORT moonbit_bytes_t kaguya_cli_list_dir(moonbit_bytes_t path_b) {
  char *path = kgy_cli_cstr(path_b);
  if (!path) return moonbit_make_bytes(0, 0);
  size_t cap = 4096;
  size_t used = 0;
  char *buf = (char *)malloc(cap);
  if (!buf) {
    free(path);
    return moonbit_make_bytes(0, 0);
  }
#ifdef _WIN32
  size_t plen = strlen(path);
  char *pattern = (char *)malloc(plen + 4);
  if (pattern) {
    snprintf(pattern, plen + 4, "%s\\*", path);
    WIN32_FIND_DATAA ffd;
    HANDLE h = FindFirstFileA(pattern, &ffd);
    free(pattern);
    if (h != INVALID_HANDLE_VALUE) {
      do {
        const char *name = ffd.cFileName;
        if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) continue;
        size_t nlen = strlen(name);
        if (used + nlen + 2 >= cap) {
          cap = (used + nlen + 2) * 2;
          char *nb = (char *)realloc(buf, cap);
          if (!nb) break;
          buf = nb;
        }
        memcpy(buf + used, name, nlen);
        used += nlen;
        buf[used++] = '\n';
      } while (FindNextFileA(h, &ffd));
      FindClose(h);
    }
  }
#else
  DIR *d = opendir(path);
  if (d) {
    struct dirent *ent;
    while ((ent = readdir(d)) != NULL) {
      const char *name = ent->d_name;
      if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) continue;
      size_t nlen = strlen(name);
      if (used + nlen + 2 >= cap) {
        cap = (used + nlen + 2) * 2;
        char *nb = (char *)realloc(buf, cap);
        if (!nb) break;
        buf = nb;
      }
      memcpy(buf + used, name, nlen);
      used += nlen;
      buf[used++] = '\n';
    }
    closedir(d);
  }
#endif
  free(path);
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)used, 0);
  if (used > 0) memcpy(out, buf, used);
  free(buf);
  return out;
}

MOONBIT_FFI_EXPORT int32_t kaguya_cli_exec(moonbit_bytes_t cmd_b) {
  char *cmd = kgy_cli_cstr(cmd_b);
  if (!cmd) return -1;
  int rc = system(cmd);
  free(cmd);
  return (int32_t)rc;
}
