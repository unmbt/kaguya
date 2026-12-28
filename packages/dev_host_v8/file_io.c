#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#if defined(_WIN32)
#include <direct.h>
#else
#include <errno.h>
#include <limits.h>
#include <sys/wait.h>
#endif
#include "moonbit.h"

moonbit_bytes_t kaguya_read_file_bytes(moonbit_bytes_t path_bytes) {
  int32_t path_len = Moonbit_array_length(path_bytes);
  char *path = (char *)malloc((size_t)path_len + 1);
  if (!path) {
    return moonbit_make_bytes(0, 0);
  }
  memcpy(path, path_bytes, (size_t)path_len);
  path[path_len] = '\0';

  FILE *fp = fopen(path, "rb");
  free(path);
  if (!fp) {
    return moonbit_make_bytes(0, 0);
  }
  if (fseek(fp, 0, SEEK_END) != 0) {
    fclose(fp);
    return moonbit_make_bytes(0, 0);
  }
  long size = ftell(fp);
  if (size <= 0) {
    fclose(fp);
    return moonbit_make_bytes(0, 0);
  }
  if (fseek(fp, 0, SEEK_SET) != 0) {
    fclose(fp);
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)size, 0);
  size_t read_n = fread(out, 1, (size_t)size, fp);
  fclose(fp);
  if ((long)read_n != size) {
    return moonbit_make_bytes(0, 0);
  }
  return out;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_write_file_bytes(
  moonbit_bytes_t path_bytes,
  moonbit_bytes_t data_bytes
) {
  int32_t path_len = Moonbit_array_length(path_bytes);
  char *path = (char *)malloc((size_t)path_len + 1);
  if (!path) {
    return -1;
  }
  memcpy(path, path_bytes, (size_t)path_len);
  path[path_len] = '\0';

  FILE *fp = fopen(path, "wb");
  free(path);
  if (!fp) {
    return -2;
  }
  int32_t data_len = Moonbit_array_length(data_bytes);
  if (data_len > 0) {
    size_t written = fwrite(data_bytes, 1, (size_t)data_len, fp);
    if ((int32_t)written != data_len) {
      fclose(fp);
      return -3;
    }
  }
  fclose(fp);
  return 0;
}

MOONBIT_FFI_EXPORT
int64_t kaguya_file_mtime_ms(moonbit_bytes_t path_bytes) {
  int32_t path_len = Moonbit_array_length(path_bytes);
  if (path_len <= 0) return -1;
  char *path = (char *)malloc((size_t)path_len + 1);
  if (!path) return -1;
  memcpy(path, path_bytes, (size_t)path_len);
  path[path_len] = '\0';
#if defined(_WIN32)
  struct _stat64 st;
  int rc = _stat64(path, &st);
#else
  struct stat st;
  int rc = stat(path, &st);
#endif
  free(path);
  if (rc != 0) return -1;
  return (int64_t)st.st_mtime * 1000LL;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_run_shell_cmd(moonbit_bytes_t cmd_bytes) {
  int32_t cmd_len = Moonbit_array_length(cmd_bytes);
  if (cmd_len <= 0) return -1;
  char *cmd = (char *)malloc((size_t)cmd_len + 1);
  if (!cmd) return -1;
  memcpy(cmd, cmd_bytes, (size_t)cmd_len);
  cmd[cmd_len] = '\0';
  int rc = system(cmd);
  free(cmd);
  return (int32_t)rc;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_ensure_dir(moonbit_bytes_t path_bytes) {
  int32_t len = Moonbit_array_length(path_bytes);
  if (len <= 0) return 0;
  char *buf = (char *)malloc((size_t)len + 1);
  if (!buf) return 0;
  memcpy(buf, path_bytes, (size_t)len);
  buf[len] = '\0';
  for (int32_t i = 1; i <= len; i++) {
    if (buf[i] == '/' || buf[i] == '\\' || buf[i] == '\0') {
      char saved = buf[i];
      buf[i] = '\0';
      if (buf[0] != '\0' && !(i == 2 && buf[1] == ':')) {
#if defined(_WIN32)
        (void)_mkdir(buf);
#else
        (void)mkdir(buf, 0755);
#endif
      }
      buf[i] = saved;
    }
  }
#if defined(_WIN32)
  struct _stat64 st;
  int ok = (_stat64(buf, &st) == 0 && (st.st_mode & _S_IFDIR) != 0) ? 1 : 0;
#else
  struct stat st;
  int ok = (stat(buf, &st) == 0 && S_ISDIR(st.st_mode)) ? 1 : 0;
#endif
  free(buf);
  return ok;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_abs_path(moonbit_bytes_t path_bytes) {
  int32_t len = Moonbit_array_length(path_bytes);
  if (len <= 0) return moonbit_make_bytes(0, 0);
  char *in = (char *)malloc((size_t)len + 1);
  if (!in) return moonbit_make_bytes(0, 0);
  memcpy(in, path_bytes, (size_t)len);
  in[len] = '\0';
  char resolved[4096];
  char *res = NULL;
#if defined(_WIN32)
  res = _fullpath(resolved, in, sizeof(resolved));
#else
  res = realpath(in, resolved);
#endif
  free(in);
  if (!res) return moonbit_make_bytes(0, 0);
  int32_t out_len = (int32_t)strlen(resolved);
  /* Normalize backslashes to forward slashes so MoonBit/JSON strings never break. */
  for (int32_t i = 0; i < out_len; i++) {
    if (resolved[i] == '\\') resolved[i] = '/';
  }
  moonbit_bytes_t out = moonbit_make_bytes(out_len, 0);
  if (out_len > 0) memcpy(out, resolved, (size_t)out_len);
  return out;
}

/*
 * Run a shell command capturing combined stdout+stderr output:
 * Returns LE packet: [exit_code:i32(4)][utf8_output...]
 */
MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_run_shell_cmd_capture(moonbit_bytes_t cmd_bytes) {
  int32_t cmd_len = Moonbit_array_length(cmd_bytes);
  if (cmd_len <= 0) {
    moonbit_bytes_t err_out = moonbit_make_bytes(4, 0);
    err_out[0] = 0xFF; err_out[1] = 0xFF; err_out[2] = 0xFF; err_out[3] = 0xFF;
    return err_out;
  }
  const char *suffix = " 2>&1";
  size_t full_len = (size_t)cmd_len + strlen(suffix);
  char *cmd = (char *)malloc(full_len + 1);
  if (!cmd) {
    moonbit_bytes_t err_out = moonbit_make_bytes(4, 0);
    err_out[0] = 0xFF; err_out[1] = 0xFF; err_out[2] = 0xFF; err_out[3] = 0xFF;
    return err_out;
  }
  memcpy(cmd, cmd_bytes, (size_t)cmd_len);
  memcpy(cmd + cmd_len, suffix, strlen(suffix) + 1);

#if defined(_WIN32)
  FILE *pipe = _popen(cmd, "r");
#else
  FILE *pipe = popen(cmd, "r");
#endif
  free(cmd);
  if (!pipe) {
    moonbit_bytes_t err_out = moonbit_make_bytes(4, 0);
    err_out[0] = 0xFF; err_out[1] = 0xFF; err_out[2] = 0xFF; err_out[3] = 0xFF;
    return err_out;
  }

  size_t cap = 4096;
  size_t used = 0;
  char *buf = (char *)malloc(cap);
  if (buf) {
    char chunk[1024];
    size_t n = 0;
    while ((n = fread(chunk, 1, sizeof(chunk), pipe)) > 0) {
      if (used + n > cap) {
        size_t next_cap = cap * 2;
        while (next_cap < used + n) next_cap *= 2;
        if (next_cap > 256 * 1024) next_cap = 256 * 1024;
        if (used + n > next_cap) {
          n = next_cap > used ? (next_cap - used) : 0;
        }
        if (next_cap > cap) {
          char *nb = (char *)realloc(buf, next_cap);
          if (!nb) break;
          buf = nb;
          cap = next_cap;
        }
      }
      if (n > 0) {
        memcpy(buf + used, chunk, n);
        used += n;
      }
    }
  }

#if defined(_WIN32)
  int raw_rc = _pclose(pipe);
  int32_t exit_code = (int32_t)raw_rc;
#else
  int raw_rc = pclose(pipe);
  int32_t exit_code = WIFEXITED(raw_rc) ? (int32_t)WEXITSTATUS(raw_rc) : (int32_t)raw_rc;
#endif

  int32_t out_len = 4 + (int32_t)used;
  moonbit_bytes_t out = moonbit_make_bytes(out_len, 0);
  uint32_t u = (uint32_t)exit_code;
  out[0] = (uint8_t)(u & 0xFFU);
  out[1] = (uint8_t)((u >> 8) & 0xFFU);
  out[2] = (uint8_t)((u >> 16) & 0xFFU);
  out[3] = (uint8_t)((u >> 24) & 0xFFU);
  if (buf && used > 0) {
    memcpy((uint8_t *)out + 4, buf, used);
  }
  free(buf);
  return out;
}
