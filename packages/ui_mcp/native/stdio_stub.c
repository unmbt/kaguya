#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#else
#include <unistd.h>
#endif

#include "moonbit.h"

#define KGY_MCP_MAX_STDIO_LINE (4 * 1024 * 1024)

/*
 * Read one newline-delimited JSON-RPC line from stdin (zero stdout pollution).
 * Returns:
 *   empty Bytes on EOF
 *   [0x01][utf8_line...] on line read (so blank lines are distinguishable from EOF)
 */
MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_mcp_stdin_read_line(void) {
  size_t cap = 256;
  size_t used = 0;
  char *buf = (char *)malloc(cap);
  if (!buf) return moonbit_make_bytes(0, 0);
  int ch = 0;
  int got_any = 0;
  while ((ch = fgetc(stdin)) != EOF) {
    got_any = 1;
    if (ch == '\n') break;
    if (ch == '\r') continue;
    if (used + 2 > cap) {
      if (cap >= KGY_MCP_MAX_STDIO_LINE) break;
      cap *= 2;
      if (cap > KGY_MCP_MAX_STDIO_LINE) cap = KGY_MCP_MAX_STDIO_LINE;
      char *nb = (char *)realloc(buf, cap);
      if (!nb) { free(buf); return moonbit_make_bytes(0, 0); }
      buf = nb;
    }
    buf[used++] = (char)ch;
  }
  if (!got_any && used == 0) {
    free(buf);
    return moonbit_make_bytes(0, 0);
  }
  moonbit_bytes_t out = moonbit_make_bytes(1 + (int32_t)used, 0);
  out[0] = 1;
  if (used > 0) memcpy((uint8_t *)out + 1, buf, used);
  free(buf);
  return out;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_mcp_stdout_write_line(moonbit_bytes_t line_bytes) {
  int32_t len = Moonbit_array_length(line_bytes);
  if (len > 0) {
    if ((int32_t)fwrite(line_bytes, 1, (size_t)len, stdout) != len) return 0;
  }
  if (fputc('\n', stdout) == EOF) return 0;
  fflush(stdout);
  return 1;
}

MOONBIT_FFI_EXPORT
void kaguya_mcp_stderr_write_line(moonbit_bytes_t line_bytes) {
  int32_t len = Moonbit_array_length(line_bytes);
  if (len > 0) {
    (void)fwrite(line_bytes, 1, (size_t)len, stderr);
  }
  (void)fputc('\n', stderr);
  fflush(stderr);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_mcp_spawn_detached(moonbit_bytes_t exe_bytes) {
  int32_t len = Moonbit_array_length(exe_bytes);
  if (len <= 0) return 0;
  char *exe = (char *)malloc((size_t)len + 1);
  if (!exe) return 0;
  memcpy(exe, exe_bytes, (size_t)len);
  exe[len] = '\0';
#if defined(_WIN32)
  STARTUPINFOA si;
  PROCESS_INFORMATION pi;
  memset(&si, 0, sizeof(si));
  memset(&pi, 0, sizeof(pi));
  si.cb = sizeof(si);
  BOOL ok = CreateProcessA(
    exe,
    NULL,
    NULL,
    NULL,
    FALSE,
    DETACHED_PROCESS | CREATE_NEW_PROCESS_GROUP,
    NULL,
    NULL,
    &si,
    &pi
  );
  free(exe);
  if (!ok) return 0;
  CloseHandle(pi.hThread);
  CloseHandle(pi.hProcess);
  return 1;
#else
  pid_t pid = fork();
  if (pid < 0) {
    free(exe);
    return 0;
  }
  if (pid == 0) {
    (void)setsid();
    char *argv[2] = { exe, NULL };
    execv(exe, argv);
    _exit(127);
  }
  free(exe);
  return 1;
#endif
}

MOONBIT_FFI_EXPORT
int32_t kaguya_mcp_spawn_detached_arg(
  moonbit_bytes_t exe_bytes,
  moonbit_bytes_t arg_bytes
) {
  int32_t exe_len = Moonbit_array_length(exe_bytes);
  int32_t arg_len = Moonbit_array_length(arg_bytes);
  if (exe_len <= 0) return 0;
  if (arg_len <= 0) return kaguya_mcp_spawn_detached(exe_bytes);
  char *exe = (char *)malloc((size_t)exe_len + 1);
  char *arg = (char *)malloc((size_t)arg_len + 1);
  if (!exe || !arg) {
    free(exe);
    free(arg);
    return 0;
  }
  memcpy(exe, exe_bytes, (size_t)exe_len);
  exe[exe_len] = '\0';
  memcpy(arg, arg_bytes, (size_t)arg_len);
  arg[arg_len] = '\0';
#if defined(_WIN32)
  size_t cmd_len = (size_t)exe_len + (size_t)arg_len + 5;
  char *cmdline = (char *)malloc(cmd_len);
  if (!cmdline) {
    free(exe);
    free(arg);
    return 0;
  }
  snprintf(cmdline, cmd_len, "\"%s\" %s", exe, arg);
  STARTUPINFOA si;
  PROCESS_INFORMATION pi;
  memset(&si, 0, sizeof(si));
  memset(&pi, 0, sizeof(pi));
  si.cb = sizeof(si);
  BOOL ok = CreateProcessA(
    exe,
    cmdline,
    NULL,
    NULL,
    FALSE,
    DETACHED_PROCESS | CREATE_NEW_PROCESS_GROUP,
    NULL,
    NULL,
    &si,
    &pi
  );
  free(cmdline);
  free(exe);
  free(arg);
  if (!ok) return 0;
  CloseHandle(pi.hThread);
  CloseHandle(pi.hProcess);
  return 1;
#else
  pid_t pid = fork();
  if (pid < 0) {
    free(exe);
    free(arg);
    return 0;
  }
  if (pid == 0) {
    (void)setsid();
    char *argv[3] = { exe, arg, NULL };
    execv(exe, argv);
    _exit(127);
  }
  free(exe);
  free(arg);
  return 1;
#endif
}

MOONBIT_FFI_EXPORT
void kaguya_mcp_sleep_ms(int32_t ms) {
  if (ms <= 0) return;
#if defined(_WIN32)
  Sleep((DWORD)ms);
#else
  usleep((useconds_t)ms * 1000);
#endif
}
