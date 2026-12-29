#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "moonbit.h"

#define KGY_CTL_MAX_LINE (4 * 1024 * 1024)

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_ctl_stdin_read_line(void) {
  size_t cap = 256;
  size_t used = 1;
  unsigned char *buf = (unsigned char *)malloc(cap);
  if (!buf) return moonbit_make_bytes(0, 0);
  buf[0] = 1; /* non-EOF marker */
  int got_any = 0;
  for (;;) {
    int c = fgetc(stdin);
    if (c == EOF) {
      if (!got_any) {
        free(buf);
        return moonbit_make_bytes(0, 0);
      }
      break;
    }
    got_any = 1;
    if (c == '\n') break;
    if (c == '\r') continue;
    if (used + 1 >= cap) {
      if (cap >= KGY_CTL_MAX_LINE) break;
      cap *= 2;
      if (cap > KGY_CTL_MAX_LINE) cap = KGY_CTL_MAX_LINE;
      unsigned char *nb = (unsigned char *)realloc(buf, cap);
      if (!nb) break;
      buf = nb;
    }
    buf[used++] = (unsigned char)c;
  }
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)used, 0);
  memcpy(out, buf, used);
  free(buf);
  return out;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_ctl_stdout_write_line(moonbit_bytes_t line_bytes) {
  int32_t len = Moonbit_array_length(line_bytes);
  if (len > 0) {
    if ((int32_t)fwrite(line_bytes, 1, (size_t)len, stdout) != len) return 0;
  }
  if (fputc('\n', stdout) == EOF) return 0;
  fflush(stdout);
  return 1;
}
