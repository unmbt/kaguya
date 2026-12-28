#include <stdio.h>
#include <stdlib.h>
#include <string.h>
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
