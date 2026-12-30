#include "moonbit.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char *kaguya_img_cstr(moonbit_bytes_t b) {
  int32_t len = Moonbit_array_length(b);
  char *s = (char *)malloc((size_t)len + 1);
  if (!s) return NULL;
  if (len > 0) memcpy(s, b, (size_t)len);
  s[len] = '\0';
  return s;
}

moonbit_bytes_t kaguya_img_read_file(moonbit_bytes_t path_b) {
  char *path = kaguya_img_cstr(path_b);
  if (!path) return moonbit_make_bytes(0, 0);
  FILE *f = fopen(path, "rb");
  free(path);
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
  fseek(f, 0, SEEK_SET);
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)sz, 0);
  size_t got = fread(out, 1, (size_t)sz, f);
  fclose(f);
  if ((long)got != sz) {
    return moonbit_make_bytes(0, 0);
  }
  return out;
}

int32_t kaguya_img_write_file(moonbit_bytes_t path_b, moonbit_bytes_t data_b) {
  char *path = kaguya_img_cstr(path_b);
  if (!path) return 0;
  FILE *f = fopen(path, "wb");
  free(path);
  if (!f) return 0;
  int32_t len = Moonbit_array_length(data_b);
  size_t written = (len > 0) ? fwrite(data_b, 1, (size_t)len, f) : 0;
  fclose(f);
  return ((int32_t)written == len) ? 1 : 0;
}
