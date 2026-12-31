/*
 * Kaguya Cross-Platform Crash Collector & Breadcrumb Ring Buffer
 *
 * Design invariants:
 * - Zero forced link flags: dbghelp.dll is loaded dynamically via LoadLibraryA
 *   ONLY inside the crash handler when a fatal crash actually occurs.
 * - Zero startup cost & zero malloc in breadcrumb recording (static 32x160 ring).
 * - Windows: SetUnhandledExceptionFilter + SIGABRT, dynamic dbghelp.dll symbol
 *   resolution & MiniDumpWriteDump, crash log file + stderr + optional MessageBoxW.
 * - POSIX (Linux/macOS): sigaltstack + sigaction(SA_SIGINFO | SA_ONSTACK) for
 *   SIGSEGV/SIGABRT/SIGBUS/SIGFPE/SIGILL with async-signal-safe open/write/close
 *   and backtrace_symbols_fd when available.
 */

#if defined(__linux__) && !defined(_GNU_SOURCE)
#define _GNU_SOURCE
#endif

#include <signal.h>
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
#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>
#if defined(__APPLE__) || (defined(__linux__) && defined(__GLIBC__))
#include <execinfo.h>
#define KGY_HAVE_EXECINFO 1
#else
#define KGY_HAVE_EXECINFO 0
#endif
#endif

#include "moonbit.h"
#include "kaguya_window_internal.h"

/* ============================================================================
 * Static state (zero heap allocations during crash handling)
 * ========================================================================== */

#define KGY_BREADCRUMB_CAP      32
#define KGY_BREADCRUMB_LINE_CAP 160
#define KGY_CRASH_PATH_CAP      512
#define KGY_CRASH_MAX_FRAMES    48

static char g_kgy_breadcrumbs[KGY_BREADCRUMB_CAP][KGY_BREADCRUMB_LINE_CAP];
static char g_kgy_app_name[128] = "kaguya";
static char g_kgy_log_dir[KGY_CRASH_PATH_CAP] = "";
static volatile int32_t g_kgy_crash_installed = 0;
static volatile int32_t g_kgy_show_dialog = 0;

#if defined(_WIN32)
static volatile LONG g_kgy_bc_seq = 0;
static volatile LONG g_kgy_in_crash = 0;
#else
static volatile uint32_t g_kgy_bc_seq = 0;
static volatile sig_atomic_t g_kgy_in_crash = 0;
static unsigned char g_kgy_alt_stack[65536];
#endif

static void kgy_crash_copy_cstr(char *dst, size_t cap, const char *src) {
  if (!dst || cap == 0) return;
  if (!src) {
    dst[0] = '\0';
    return;
  }
  size_t len = strlen(src);
  if (len >= cap) len = cap - 1;
  memcpy(dst, src, len);
  dst[len] = '\0';
}

static moonbit_bytes_t kgy_crash_cstr_to_mbt_bytes(const char *s) {
  int32_t len = s ? (int32_t)strlen(s) : 0;
  moonbit_bytes_t out = moonbit_make_bytes(len, 0);
  if (len > 0) {
    memcpy((char *)out, s, (size_t)len);
  }
  return out;
}

static void kgy_crash_mkdirs(const char *dir_path) {
  if (!dir_path || !dir_path[0]) return;
  char tmp[KGY_CRASH_PATH_CAP];
  kgy_crash_copy_cstr(tmp, sizeof(tmp), dir_path);
  size_t len = strlen(tmp);
  if (len == 0) return;

  /* Trim trailing separators (except root like "/" or "C:\"). */
  while (len > 1 && (tmp[len - 1] == '/' || tmp[len - 1] == '\\')) {
    if (len == 3 && tmp[1] == ':') break;
    tmp[--len] = '\0';
  }

  for (size_t i = 1; i < len; i++) {
    if (tmp[i] == '/' || tmp[i] == '\\') {
      /* Skip Windows drive prefix like "C:\" */
      if (i == 2 && tmp[1] == ':') continue;
      char saved = tmp[i];
      tmp[i] = '\0';
#if defined(_WIN32)
      CreateDirectoryA(tmp, NULL);
#else
      mkdir(tmp, 0755);
#endif
      tmp[i] = saved;
    }
  }
#if defined(_WIN32)
  CreateDirectoryA(tmp, NULL);
#else
  mkdir(tmp, 0755);
#endif
}

static void kgy_crash_resolve_default_dir(char *out, size_t cap) {
#if defined(_WIN32)
  char base[KGY_CRASH_PATH_CAP];
  DWORD n = GetEnvironmentVariableA("LOCALAPPDATA", base, (DWORD)sizeof(base));
  if (n > 0 && n < sizeof(base)) {
    snprintf(out, cap, "%s\\kaguya\\crashes", base);
  } else {
    DWORD tn = GetTempPathA((DWORD)sizeof(base), base);
    if (tn > 0 && tn < sizeof(base)) {
      while (tn > 1 && (base[tn - 1] == '\\' || base[tn - 1] == '/')) {
        base[--tn] = '\0';
      }
      snprintf(out, cap, "%s\\kaguya\\crashes", base);
    } else {
      kgy_crash_copy_cstr(out, cap, "kaguya-crashes");
    }
  }
#else
  kgy_crash_copy_cstr(out, cap, "/tmp/kaguya-crashes");
#endif
}

/* ============================================================================
 * Breadcrumb Ring Buffer (zero malloc, lock-free slot index)
 * ========================================================================== */

static void kgy_crash_record_breadcrumb_len(const char *msg, int32_t len) {
  if (!msg || len <= 0) return;

  uint32_t seq = 0U;
#if defined(_WIN32)
  seq = (uint32_t)(InterlockedIncrement(&g_kgy_bc_seq) - 1);
  SYSTEMTIME st;
  GetLocalTime(&st);
  char ts[32];
  int ts_len = snprintf(
    ts,
    sizeof(ts),
    "[%02u:%02u:%02u.%03u] ",
    (unsigned)st.wHour,
    (unsigned)st.wMinute,
    (unsigned)st.wSecond,
    (unsigned)st.wMilliseconds
  );
#else
  seq = __sync_fetch_and_add(&g_kgy_bc_seq, 1U);
  struct timespec ts_now;
  memset(&ts_now, 0, sizeof(ts_now));
  clock_gettime(CLOCK_REALTIME, &ts_now);
  struct tm tm_now;
  memset(&tm_now, 0, sizeof(tm_now));
  localtime_r(&ts_now.tv_sec, &tm_now);
  char ts[32];
  int ts_len = snprintf(
    ts,
    sizeof(ts),
    "[%02d:%02d:%02d.%03ld] ",
    tm_now.tm_hour,
    tm_now.tm_min,
    tm_now.tm_sec,
    (long)(ts_now.tv_nsec / 1000000L)
  );
#endif

  if (ts_len < 0) ts_len = 0;
  if (ts_len >= KGY_BREADCRUMB_LINE_CAP - 1) ts_len = KGY_BREADCRUMB_LINE_CAP - 2;

  char *dst = g_kgy_breadcrumbs[seq % KGY_BREADCRUMB_CAP];
  int32_t pos = 0;
  if (ts_len > 0) {
    memcpy(dst, ts, (size_t)ts_len);
    pos = ts_len;
  }
  int32_t max_msg = (KGY_BREADCRUMB_LINE_CAP - 1) - pos;
  int32_t n = len < max_msg ? len : max_msg;
  for (int32_t i = 0; i < n; i++) {
    char c = msg[i];
    if (c == '\r' || c == '\n' || c == '\0') c = ' ';
    dst[pos++] = c;
  }
  dst[pos] = '\0';
}

void kgy_crash_record_breadcrumb_cstr(const char *msg_utf8) {
  if (!msg_utf8 || !msg_utf8[0]) return;
  kgy_crash_record_breadcrumb_len(msg_utf8, (int32_t)strlen(msg_utf8));
}

/* ============================================================================
 * Windows Crash Handler (dynamic dbghelp.dll only on crash)
 * ========================================================================== */

#if defined(_WIN32)

#define KGY_SYMOPT_UNDNAME          0x00000002UL
#define KGY_SYMOPT_DEFERRED_LOADS   0x00000004UL
#define KGY_SYMOPT_LOAD_LINES       0x00000010UL

typedef struct {
  ULONG   SizeOfStruct;
  ULONG   TypeIndex;
  ULONG64 Reserved[2];
  ULONG   Index;
  ULONG   Size;
  ULONG64 ModBase;
  ULONG   Flags;
  ULONG64 Value;
  ULONG64 Address;
  ULONG   Register;
  ULONG   Scope;
  ULONG   Tag;
  ULONG   NameLen;
  ULONG   MaxNameLen;
  CHAR    Name[1];
} KgySymbolInfo;

typedef struct {
  DWORD   SizeOfStruct;
  PVOID   Key;
  DWORD   LineNumber;
  PCHAR   FileName;
  DWORD64 Address;
} KgyImagehlpLine64;

#pragma pack(push, 4)
typedef struct {
  DWORD ThreadId;
  PEXCEPTION_POINTERS ExceptionPointers;
  BOOL ClientPointers;
} KgyMinidumpExceptionInfo;
#pragma pack(pop)

typedef DWORD(WINAPI *KgySymSetOptionsFn)(DWORD);
typedef BOOL(WINAPI *KgySymInitializeFn)(HANDLE, PCSTR, BOOL);
typedef BOOL(WINAPI *KgySymFromAddrFn)(HANDLE, DWORD64, PDWORD64, KgySymbolInfo *);
typedef BOOL(WINAPI *KgySymGetLineFromAddr64Fn)(HANDLE, DWORD64, PDWORD, KgyImagehlpLine64 *);
typedef BOOL(WINAPI *KgySymCleanupFn)(HANDLE);
typedef BOOL(WINAPI *KgyMiniDumpWriteDumpFn)(
  HANDLE,
  DWORD,
  HANDLE,
  DWORD,
  KgyMinidumpExceptionInfo *,
  void *,
  void *
);
typedef USHORT(WINAPI *KgyRtlCaptureStackBackTraceFn)(ULONG, ULONG, PVOID *, PULONG);

typedef struct {
  char buf[16384];
  size_t len;
} KgyReportBuf;

static void kgy_rb_append(KgyReportBuf *rb, const char *s) {
  if (!rb || !s) return;
  size_t n = strlen(s);
  size_t avail = (sizeof(rb->buf) - 1) - rb->len;
  if (n > avail) n = avail;
  if (n > 0) {
    memcpy(rb->buf + rb->len, s, n);
    rb->len += n;
    rb->buf[rb->len] = '\0';
  }
}

static const char *kgy_win32_exception_name(DWORD code) {
  switch (code) {
    case EXCEPTION_ACCESS_VIOLATION:         return "EXCEPTION_ACCESS_VIOLATION";
    case EXCEPTION_STACK_OVERFLOW:           return "EXCEPTION_STACK_OVERFLOW";
    case EXCEPTION_INT_DIVIDE_BY_ZERO:       return "EXCEPTION_INT_DIVIDE_BY_ZERO";
    case EXCEPTION_INT_OVERFLOW:             return "EXCEPTION_INT_OVERFLOW";
    case EXCEPTION_FLT_DIVIDE_BY_ZERO:       return "EXCEPTION_FLT_DIVIDE_BY_ZERO";
    case EXCEPTION_FLT_INVALID_OPERATION:    return "EXCEPTION_FLT_INVALID_OPERATION";
    case EXCEPTION_ILLEGAL_INSTRUCTION:      return "EXCEPTION_ILLEGAL_INSTRUCTION";
    case EXCEPTION_PRIV_INSTRUCTION:         return "EXCEPTION_PRIV_INSTRUCTION";
    case EXCEPTION_IN_PAGE_ERROR:            return "EXCEPTION_IN_PAGE_ERROR";
    case EXCEPTION_ARRAY_BOUNDS_EXCEEDED:    return "EXCEPTION_ARRAY_BOUNDS_EXCEEDED";
    case EXCEPTION_DATATYPE_MISALIGNMENT:    return "EXCEPTION_DATATYPE_MISALIGNMENT";
    case EXCEPTION_NONCONTINUABLE_EXCEPTION: return "EXCEPTION_NONCONTINUABLE_EXCEPTION";
    case EXCEPTION_GUARD_PAGE:               return "EXCEPTION_GUARD_PAGE";
    case 0xC0000374UL:                       return "STATUS_HEAP_CORRUPTION";
    case 0xC0000409UL:                       return "STATUS_STACK_BUFFER_OVERRUN";
    case 0x40000015UL:                       return "STATUS_FATAL_APP_EXIT";
    default:                                 return "UNKNOWN_EXCEPTION";
  }
}

static const char *kgy_win32_basename(const char *path) {
  if (!path) return "<unknown>";
  const char *p = path;
  const char *last = path;
  while (*p) {
    if (*p == '\\' || *p == '/') last = p + 1;
    p++;
  }
  return last[0] ? last : path;
}

static int kgy_win32_resolve_module(
  const void *addr,
  char *mod_out,
  size_t mod_cap,
  uintptr_t *offset_out
) {
  if (mod_out && mod_cap > 0) mod_out[0] = '\0';
  if (offset_out) *offset_out = 0;
  if (!addr) return 0;
  HMODULE hmod = NULL;
  if (!GetModuleHandleExA(
        GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
        (LPCSTR)addr,
        &hmod) || !hmod) {
    return 0;
  }
  char full_path[MAX_PATH];
  full_path[0] = '\0';
  if (GetModuleFileNameA(hmod, full_path, (DWORD)sizeof(full_path)) > 0) {
    kgy_crash_copy_cstr(mod_out, mod_cap, kgy_win32_basename(full_path));
  } else {
    kgy_crash_copy_cstr(mod_out, mod_cap, "<module>");
  }
  if (offset_out) {
    *offset_out = (uintptr_t)addr - (uintptr_t)hmod;
  }
  return 1;
}

static void kgy_win32_write_file_all(HANDLE h, const char *data, size_t len) {
  if (!h || h == INVALID_HANDLE_VALUE || !data || len == 0) return;
  size_t off = 0;
  while (off < len) {
    DWORD chunk = (len - off) > 65536 ? 65536 : (DWORD)(len - off);
    DWORD written = 0;
    if (!WriteFile(h, data + off, chunk, &written, NULL) || written == 0) break;
    off += (size_t)written;
  }
}

static void kgy_win32_emit_crash_report(
  EXCEPTION_POINTERS *ep,
  DWORD exc_code,
  const char *exc_name_override,
  const void *fault_addr
) {
  static KgyReportBuf rb;
  rb.len = 0;
  rb.buf[0] = '\0';

  SYSTEMTIME st;
  GetLocalTime(&st);
  DWORD pid = GetCurrentProcessId();
  DWORD tid = GetCurrentThreadId();
  const char *exc_name = exc_name_override ? exc_name_override : kgy_win32_exception_name(exc_code);

  char fault_mod[128];
  uintptr_t fault_off = 0;
  int have_mod = kgy_win32_resolve_module(fault_addr, fault_mod, sizeof(fault_mod), &fault_off);
  if (!have_mod) {
    kgy_crash_copy_cstr(fault_mod, sizeof(fault_mod), "<unknown>");
  }

  char line[512];
  kgy_rb_append(&rb, "=== Kaguya Crash Report ===\n");
  snprintf(
    line, sizeof(line),
    "App:       %s\n"
    "Timestamp: %04u-%02u-%02u %02u:%02u:%02u.%03u\n"
    "Process:   pid=%lu tid=%lu\n"
    "Exception: %s (0x%08lX)\n"
    "Address:   0x%p (%s+0x%llX)\n",
    g_kgy_app_name[0] ? g_kgy_app_name : "kaguya",
    (unsigned)st.wYear, (unsigned)st.wMonth, (unsigned)st.wDay,
    (unsigned)st.wHour, (unsigned)st.wMinute, (unsigned)st.wSecond, (unsigned)st.wMilliseconds,
    (unsigned long)pid, (unsigned long)tid,
    exc_name, (unsigned long)exc_code,
    fault_addr, fault_mod, (unsigned long long)fault_off
  );
  kgy_rb_append(&rb, line);

  if (ep && ep->ExceptionRecord &&
      exc_code == EXCEPTION_ACCESS_VIOLATION &&
      ep->ExceptionRecord->NumberParameters >= 2) {
    ULONG_PTR rw = ep->ExceptionRecord->ExceptionInformation[0];
    ULONG_PTR target = ep->ExceptionRecord->ExceptionInformation[1];
    const char *op = (rw == 0) ? "reading" : (rw == 1 ? "writing" : "executing");
    snprintf(
      line, sizeof(line),
      "Detail:    Access violation %s address 0x%llX\n",
      op,
      (unsigned long long)target
    );
    kgy_rb_append(&rb, line);
  }

  /* Dynamically load dbghelp.dll ONLY here during crash handling. */
  HMODULE dbghelp = LoadLibraryA("dbghelp.dll");
  KgySymSetOptionsFn p_sym_set_opts = NULL;
  KgySymInitializeFn p_sym_init = NULL;
  KgySymFromAddrFn p_sym_from_addr = NULL;
  KgySymGetLineFromAddr64Fn p_sym_get_line = NULL;
  KgySymCleanupFn p_sym_cleanup = NULL;
  KgyMiniDumpWriteDumpFn p_minidump = NULL;
  int sym_ready = 0;
  HANDLE hproc = GetCurrentProcess();

  if (dbghelp) {
    p_sym_set_opts = (KgySymSetOptionsFn)(void *)GetProcAddress(dbghelp, "SymSetOptions");
    p_sym_init = (KgySymInitializeFn)(void *)GetProcAddress(dbghelp, "SymInitialize");
    p_sym_from_addr = (KgySymFromAddrFn)(void *)GetProcAddress(dbghelp, "SymFromAddr");
    p_sym_get_line = (KgySymGetLineFromAddr64Fn)(void *)GetProcAddress(dbghelp, "SymGetLineFromAddr64");
    p_sym_cleanup = (KgySymCleanupFn)(void *)GetProcAddress(dbghelp, "SymCleanup");
    p_minidump = (KgyMiniDumpWriteDumpFn)(void *)GetProcAddress(dbghelp, "MiniDumpWriteDump");
    if (p_sym_set_opts) {
      p_sym_set_opts(KGY_SYMOPT_UNDNAME | KGY_SYMOPT_DEFERRED_LOADS | KGY_SYMOPT_LOAD_LINES);
    }
    if (p_sym_init && p_sym_init(hproc, NULL, TRUE)) {
      sym_ready = 1;
    }
  }

  /* Stack backtrace via RtlCaptureStackBackTrace (kernel32.dll). */
  kgy_rb_append(&rb, "\n--- Stack Trace ---\n");
  void *frames[KGY_CRASH_MAX_FRAMES];
  USHORT frame_count = 0;
  HMODULE k32 = GetModuleHandleA("kernel32.dll");
  if (k32) {
    KgyRtlCaptureStackBackTraceFn p_capture =
      (KgyRtlCaptureStackBackTraceFn)(void *)GetProcAddress(k32, "RtlCaptureStackBackTrace");
    if (p_capture) {
      frame_count = p_capture(0, KGY_CRASH_MAX_FRAMES, frames, NULL);
    }
  }

  if (frame_count == 0) {
    kgy_rb_append(&rb, "  <stack trace unavailable>\n");
  } else {
    unsigned char sym_storage[sizeof(KgySymbolInfo) + 256];
    for (USHORT i = 0; i < frame_count; i++) {
      DWORD64 addr = (DWORD64)(uintptr_t)frames[i];
      char mod_name[128];
      uintptr_t mod_off = 0;
      if (!kgy_win32_resolve_module(frames[i], mod_name, sizeof(mod_name), &mod_off)) {
        kgy_crash_copy_cstr(mod_name, sizeof(mod_name), "<unknown>");
      }

      int resolved_sym = 0;
      if (sym_ready && p_sym_from_addr) {
        memset(sym_storage, 0, sizeof(sym_storage));
        KgySymbolInfo *sym = (KgySymbolInfo *)sym_storage;
        sym->SizeOfStruct = (ULONG)sizeof(KgySymbolInfo);
        sym->MaxNameLen = 255;
        DWORD64 disp = 0;
        if (p_sym_from_addr(hproc, addr, &disp, sym)) {
          resolved_sym = 1;
          KgyImagehlpLine64 src_line;
          memset(&src_line, 0, sizeof(src_line));
          src_line.SizeOfStruct = (DWORD)sizeof(KgyImagehlpLine64);
          DWORD line_disp = 0;
          if (p_sym_get_line && p_sym_get_line(hproc, addr, &line_disp, &src_line) && src_line.FileName) {
            snprintf(
              line, sizeof(line),
              "  #%02u  0x%016llX  %s!%s+0x%llX  (%s:%lu)\n",
              (unsigned)i,
              (unsigned long long)addr,
              mod_name,
              sym->Name,
              (unsigned long long)disp,
              kgy_win32_basename(src_line.FileName),
              (unsigned long)src_line.LineNumber
            );
          } else {
            snprintf(
              line, sizeof(line),
              "  #%02u  0x%016llX  %s!%s+0x%llX\n",
              (unsigned)i,
              (unsigned long long)addr,
              mod_name,
              sym->Name,
              (unsigned long long)disp
            );
          }
          kgy_rb_append(&rb, line);
        }
      }
      if (!resolved_sym) {
        snprintf(
          line, sizeof(line),
          "  #%02u  0x%016llX  %s+0x%llX\n",
          (unsigned)i,
          (unsigned long long)addr,
          mod_name,
          (unsigned long long)mod_off
        );
        kgy_rb_append(&rb, line);
      }
    }
  }

  /* Recent breadcrumbs */
  kgy_rb_append(&rb, "\n--- Recent Breadcrumbs ---\n");
  uint32_t total_bc = (uint32_t)g_kgy_bc_seq;
  if (total_bc == 0U) {
    kgy_rb_append(&rb, "  <none>\n");
  } else {
    uint32_t start = total_bc > KGY_BREADCRUMB_CAP ? (total_bc - KGY_BREADCRUMB_CAP) : 0U;
    for (uint32_t idx = start; idx < total_bc; idx++) {
      const char *entry = g_kgy_breadcrumbs[idx % KGY_BREADCRUMB_CAP];
      if (entry[0]) {
        kgy_rb_append(&rb, "  ");
        kgy_rb_append(&rb, entry);
        kgy_rb_append(&rb, "\n");
      }
    }
  }

  /* Prepare log file path & optional minidump path */
  char dir_buf[KGY_CRASH_PATH_CAP];
  if (g_kgy_log_dir[0]) {
    kgy_crash_copy_cstr(dir_buf, sizeof(dir_buf), g_kgy_log_dir);
  } else {
    kgy_crash_resolve_default_dir(dir_buf, sizeof(dir_buf));
  }
  kgy_crash_mkdirs(dir_buf);

  char log_path[KGY_CRASH_PATH_CAP];
  snprintf(
    log_path,
    sizeof(log_path),
    "%s\\crash-%04u%02u%02u-%02u%02u%02u-pid%lu.log",
    dir_buf,
    (unsigned)st.wYear, (unsigned)st.wMonth, (unsigned)st.wDay,
    (unsigned)st.wHour, (unsigned)st.wMinute, (unsigned)st.wSecond,
    (unsigned long)pid
  );

  /* Optional MiniDump */
  if (ep && p_minidump) {
    char dmp_path[KGY_CRASH_PATH_CAP];
    snprintf(
      dmp_path,
      sizeof(dmp_path),
      "%s\\crash-%04u%02u%02u-%02u%02u%02u-pid%lu.dmp",
      dir_buf,
      (unsigned)st.wYear, (unsigned)st.wMonth, (unsigned)st.wDay,
      (unsigned)st.wHour, (unsigned)st.wMinute, (unsigned)st.wSecond,
      (unsigned long)pid
    );
    HANDLE hdmp = CreateFileA(
      dmp_path,
      GENERIC_WRITE,
      FILE_SHARE_READ,
      NULL,
      CREATE_ALWAYS,
      FILE_ATTRIBUTE_NORMAL,
      NULL
    );
    if (hdmp != INVALID_HANDLE_VALUE) {
      KgyMinidumpExceptionInfo mei;
      mei.ThreadId = tid;
      mei.ExceptionPointers = ep;
      mei.ClientPointers = FALSE;
      BOOL ok = p_minidump(hproc, pid, hdmp, 0UL /* MiniDumpNormal */, &mei, NULL, NULL);
      CloseHandle(hdmp);
      if (ok) {
        snprintf(line, sizeof(line), "\nMiniDump:  %s\n", dmp_path);
        kgy_rb_append(&rb, line);
      }
    }
  }

  snprintf(line, sizeof(line), "CrashLog:  %s\n", log_path);
  kgy_rb_append(&rb, line);

  /* Flush to crash log file */
  HANDLE hlog = CreateFileA(
    log_path,
    GENERIC_WRITE,
    FILE_SHARE_READ,
    NULL,
    CREATE_ALWAYS,
    FILE_ATTRIBUTE_NORMAL,
    NULL
  );
  if (hlog != INVALID_HANDLE_VALUE) {
    kgy_win32_write_file_all(hlog, rb.buf, rb.len);
    FlushFileBuffers(hlog);
    CloseHandle(hlog);
  }

  /* Flush to stderr */
  HANDLE hstderr = GetStdHandle(STD_ERROR_HANDLE);
  if (hstderr && hstderr != INVALID_HANDLE_VALUE) {
    kgy_win32_write_file_all(hstderr, rb.buf, rb.len);
  } else {
    fwrite(rb.buf, 1, rb.len, stderr);
    fflush(stderr);
  }

  if (sym_ready && p_sym_cleanup) {
    p_sym_cleanup(hproc);
  }

  /* Optional native GUI crash dialog (disabled in headless mode) */
  if (g_kgy_show_dialog) {
    char msg_utf8[1024];
    snprintf(
      msg_utf8,
      sizeof(msg_utf8),
      "%s encountered a fatal error and had to close.\n\n"
      "Exception: %s (0x%08lX)\n"
      "Module: %s+0x%llX\n\n"
      "Crash report saved to:\n%s",
      g_kgy_app_name[0] ? g_kgy_app_name : "Kaguya",
      exc_name,
      (unsigned long)exc_code,
      fault_mod,
      (unsigned long long)fault_off,
      log_path
    );
    wchar_t wmsg[1024];
    int wlen = MultiByteToWideChar(CP_UTF8, 0, msg_utf8, -1, wmsg, (int)(sizeof(wmsg) / sizeof(wmsg[0])));
    if (wlen > 0) {
      MessageBoxW(NULL, wmsg, L"Kaguya Crash Report", MB_OK | MB_ICONERROR | MB_SETFOREGROUND);
    }
  }
}

static LONG WINAPI kgy_win32_unhandled_exception_filter(EXCEPTION_POINTERS *ep) {
  if (InterlockedExchange(&g_kgy_in_crash, 1) != 0) {
    return EXCEPTION_EXECUTE_HANDLER;
  }
  DWORD code = (ep && ep->ExceptionRecord) ? ep->ExceptionRecord->ExceptionCode : 0UL;
  const void *addr = (ep && ep->ExceptionRecord) ? ep->ExceptionRecord->ExceptionAddress : NULL;
  kgy_win32_emit_crash_report(ep, code, NULL, addr);
  return EXCEPTION_EXECUTE_HANDLER;
}

static void kgy_win32_sigabrt_handler(int sig) {
  (void)sig;
  if (InterlockedExchange(&g_kgy_in_crash, 1) != 0) {
    _exit(3);
  }
  kgy_win32_emit_crash_report(NULL, 0x40000015UL, "SIGABRT", NULL);
  _exit(3);
}

#else /* POSIX (Linux / macOS) */

static void kgy_posix_write_str(int fd, const char *s) {
  if (fd < 0 || !s) return;
  size_t len = 0;
  while (s[len] != '\0') len++;
  size_t off = 0;
  while (off < len) {
    ssize_t w = write(fd, s + off, len - off);
    if (w <= 0) break;
    off += (size_t)w;
  }
}

static void kgy_posix_write_u64(int fd, uint64_t v) {
  char buf[32];
  int pos = (int)sizeof(buf) - 1;
  buf[pos] = '\0';
  if (v == 0ULL) {
    buf[--pos] = '0';
  } else {
    while (v > 0ULL && pos > 0) {
      buf[--pos] = (char)('0' + (v % 10ULL));
      v /= 10ULL;
    }
  }
  kgy_posix_write_str(fd, &buf[pos]);
}

static void kgy_posix_write_hex(int fd, uintptr_t v) {
  static const char hex[] = "0123456789ABCDEF";
  char buf[2 + sizeof(uintptr_t) * 2 + 1];
  buf[0] = '0';
  buf[1] = 'x';
  int digits = (int)(sizeof(uintptr_t) * 2);
  for (int i = 0; i < digits; i++) {
    int shift = (digits - 1 - i) * 4;
    buf[2 + i] = hex[(v >> shift) & 0xFU];
  }
  buf[2 + digits] = '\0';
  kgy_posix_write_str(fd, buf);
}

static const char *kgy_posix_signal_name(int sig) {
  switch (sig) {
    case SIGSEGV: return "SIGSEGV";
    case SIGABRT: return "SIGABRT";
    case SIGBUS:  return "SIGBUS";
    case SIGFPE:  return "SIGFPE";
    case SIGILL:  return "SIGILL";
    default:      return "SIGNAL";
  }
}

static void kgy_posix_write_report_to_fd(
  int fd,
  int sig,
  const void *fault_addr,
  void *const *frames,
  int frame_count
) {
  if (fd < 0) return;
  kgy_posix_write_str(fd, "=== Kaguya Crash Report ===\nApp:     ");
  kgy_posix_write_str(fd, g_kgy_app_name[0] ? g_kgy_app_name : "kaguya");
  kgy_posix_write_str(fd, "\nPID:     ");
  kgy_posix_write_u64(fd, (uint64_t)getpid());
  kgy_posix_write_str(fd, "\nSignal:  ");
  kgy_posix_write_str(fd, kgy_posix_signal_name(sig));
  kgy_posix_write_str(fd, " (");
  kgy_posix_write_u64(fd, (uint64_t)(sig > 0 ? sig : 0));
  kgy_posix_write_str(fd, ")\nAddress: ");
  kgy_posix_write_hex(fd, (uintptr_t)fault_addr);
  kgy_posix_write_str(fd, "\n\n--- Recent Breadcrumbs ---\n");

  uint32_t total_bc = g_kgy_bc_seq;
  if (total_bc == 0U) {
    kgy_posix_write_str(fd, "  <none>\n");
  } else {
    uint32_t start = total_bc > KGY_BREADCRUMB_CAP ? (total_bc - KGY_BREADCRUMB_CAP) : 0U;
    for (uint32_t idx = start; idx < total_bc; idx++) {
      const char *entry = g_kgy_breadcrumbs[idx % KGY_BREADCRUMB_CAP];
      if (entry[0]) {
        kgy_posix_write_str(fd, "  ");
        kgy_posix_write_str(fd, entry);
        kgy_posix_write_str(fd, "\n");
      }
    }
  }

  kgy_posix_write_str(fd, "\n--- Stack Trace ---\n");
#if KGY_HAVE_EXECINFO
  if (frames && frame_count > 0) {
    backtrace_symbols_fd((void *const *)frames, frame_count, fd);
  } else {
    kgy_posix_write_str(fd, "  <stack trace unavailable>\n");
  }
#else
  (void)frames;
  (void)frame_count;
  kgy_posix_write_str(fd, "  <execinfo unavailable>\n");
#endif
}

static void kgy_posix_signal_handler(int sig, siginfo_t *info, void *uctx) {
  (void)uctx;
  if (g_kgy_in_crash) {
    _exit(128 + sig);
  }
  g_kgy_in_crash = 1;

  const void *fault_addr = info ? info->si_addr : NULL;
  void *frames[KGY_CRASH_MAX_FRAMES];
  int frame_count = 0;
#if KGY_HAVE_EXECINFO
  frame_count = backtrace(frames, KGY_CRASH_MAX_FRAMES);
#endif

  /* Build "<log_dir>/crash-pid<pid>.log" using async-signal-safe primitives only. */
  char path[KGY_CRASH_PATH_CAP];
  size_t pos = 0;
  const char *dir = g_kgy_log_dir[0] ? g_kgy_log_dir : "/tmp/kaguya-crashes";
  while (dir[pos] && pos < sizeof(path) - 64) {
    path[pos] = dir[pos];
    pos++;
  }
  const char *prefix = "/crash-pid";
  for (size_t i = 0; prefix[i] && pos < sizeof(path) - 32; i++) {
    path[pos++] = prefix[i];
  }
  uint64_t pid_val = (uint64_t)getpid();
  char pid_digits[24];
  int p = (int)sizeof(pid_digits);
  if (pid_val == 0ULL) {
    pid_digits[--p] = '0';
  } else {
    while (pid_val > 0ULL && p > 0) {
      pid_digits[--p] = (char)('0' + (pid_val % 10ULL));
      pid_val /= 10ULL;
    }
  }
  while (p < (int)sizeof(pid_digits) && pos < sizeof(path) - 8) {
    path[pos++] = pid_digits[p++];
  }
  const char *ext = ".log";
  for (size_t i = 0; ext[i] && pos < sizeof(path) - 1; i++) {
    path[pos++] = ext[i];
  }
  path[pos] = '\0';

  int log_fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
  if (log_fd >= 0) {
    kgy_posix_write_report_to_fd(log_fd, sig, fault_addr, frames, frame_count);
    close(log_fd);
  }
  kgy_posix_write_report_to_fd(STDERR_FILENO, sig, fault_addr, frames, frame_count);
  if (log_fd >= 0) {
    kgy_posix_write_str(STDERR_FILENO, "CrashLog: ");
    kgy_posix_write_str(STDERR_FILENO, path);
    kgy_posix_write_str(STDERR_FILENO, "\n");
  }

  /* Re-raise with default handler so exit status / core dump semantics are preserved. */
  signal(sig, SIG_DFL);
  raise(sig);
  _exit(128 + sig);
}

#endif

/* ============================================================================
 * Internal C Helpers & MoonBit FFI Exports
 * ========================================================================== */

void kgy_crash_install_internal(
  const char *app_name_utf8,
  const char *log_dir_utf8,
  int32_t show_dialog
) {
  if (app_name_utf8 && app_name_utf8[0]) {
    kgy_crash_copy_cstr(g_kgy_app_name, sizeof(g_kgy_app_name), app_name_utf8);
  } else if (!g_kgy_app_name[0]) {
    kgy_crash_copy_cstr(g_kgy_app_name, sizeof(g_kgy_app_name), "kaguya");
  }

  if (log_dir_utf8 && log_dir_utf8[0]) {
    kgy_crash_copy_cstr(g_kgy_log_dir, sizeof(g_kgy_log_dir), log_dir_utf8);
  } else {
    kgy_crash_resolve_default_dir(g_kgy_log_dir, sizeof(g_kgy_log_dir));
  }
  kgy_crash_mkdirs(g_kgy_log_dir);
  g_kgy_show_dialog = show_dialog ? 1 : 0;

  if (g_kgy_crash_installed) {
    return;
  }

#if defined(_WIN32)
  SetUnhandledExceptionFilter(kgy_win32_unhandled_exception_filter);
  signal(SIGABRT, kgy_win32_sigabrt_handler);
#else
  stack_t ss;
  memset(&ss, 0, sizeof(ss));
  ss.ss_sp = g_kgy_alt_stack;
  ss.ss_size = sizeof(g_kgy_alt_stack);
  ss.ss_flags = 0;
  (void)sigaltstack(&ss, NULL);

  struct sigaction sa;
  memset(&sa, 0, sizeof(sa));
  sa.sa_sigaction = kgy_posix_signal_handler;
  sigemptyset(&sa.sa_mask);
  sa.sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESETHAND;

  const int sigs[] = { SIGSEGV, SIGABRT, SIGBUS, SIGFPE, SIGILL };
  for (size_t i = 0; i < sizeof(sigs) / sizeof(sigs[0]); i++) {
    (void)sigaction(sigs[i], &sa, NULL);
  }
#endif
  g_kgy_crash_installed = 1;
}

void kgy_crash_set_gui_dialog_internal(int32_t enabled) {
  g_kgy_show_dialog = enabled ? 1 : 0;
}

int32_t kgy_crash_is_installed_internal(void) {
  return g_kgy_crash_installed ? 1 : 0;
}

MOONBIT_FFI_EXPORT
void kaguya_crash_record_breadcrumb(moonbit_bytes_t msg_utf8) {
  if (!msg_utf8) return;
  int32_t len = (int32_t)Moonbit_array_length(msg_utf8);
  if (len <= 0) return;
  kgy_crash_record_breadcrumb_len((const char *)msg_utf8, len);
}

MOONBIT_FFI_EXPORT
void kaguya_crash_install(
  moonbit_bytes_t app_name_utf8,
  moonbit_bytes_t log_dir_utf8,
  int32_t show_dialog
) {
  char app_buf[128];
  char dir_buf[KGY_CRASH_PATH_CAP];
  app_buf[0] = '\0';
  dir_buf[0] = '\0';

  if (app_name_utf8) {
    int32_t n = (int32_t)Moonbit_array_length(app_name_utf8);
    if (n > 0) {
      if ((size_t)n >= sizeof(app_buf)) n = (int32_t)(sizeof(app_buf) - 1);
      memcpy(app_buf, (const char *)app_name_utf8, (size_t)n);
      app_buf[n] = '\0';
    }
  }
  if (log_dir_utf8) {
    int32_t n = (int32_t)Moonbit_array_length(log_dir_utf8);
    if (n > 0) {
      if ((size_t)n >= sizeof(dir_buf)) n = (int32_t)(sizeof(dir_buf) - 1);
      memcpy(dir_buf, (const char *)log_dir_utf8, (size_t)n);
      dir_buf[n] = '\0';
    }
  }

  kgy_crash_install_internal(app_buf, dir_buf, show_dialog);
}

MOONBIT_FFI_EXPORT
void kaguya_crash_set_gui_dialog(int32_t enabled) {
  kgy_crash_set_gui_dialog_internal(enabled);
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_crash_log_dir(void) {
  if (!g_kgy_log_dir[0]) {
    char def_dir[KGY_CRASH_PATH_CAP];
    kgy_crash_resolve_default_dir(def_dir, sizeof(def_dir));
    return kgy_crash_cstr_to_mbt_bytes(def_dir);
  }
  return kgy_crash_cstr_to_mbt_bytes(g_kgy_log_dir);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_crash_is_installed(void) {
  return kgy_crash_is_installed_internal();
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_crash_dump_breadcrumbs(void) {
  uint32_t total = (uint32_t)g_kgy_bc_seq;
  if (total == 0U) {
    return moonbit_make_bytes(0, 0);
  }
  char out_buf[KGY_BREADCRUMB_CAP * (KGY_BREADCRUMB_LINE_CAP + 2)];
  size_t pos = 0;
  uint32_t start = total > KGY_BREADCRUMB_CAP ? (total - KGY_BREADCRUMB_CAP) : 0U;
  for (uint32_t idx = start; idx < total; idx++) {
    const char *entry = g_kgy_breadcrumbs[idx % KGY_BREADCRUMB_CAP];
    if (!entry[0]) continue;
    size_t len = strlen(entry);
    if (pos + len + 2 > sizeof(out_buf)) break;
    if (pos > 0) {
      out_buf[pos++] = '\n';
    }
    memcpy(out_buf + pos, entry, len);
    pos += len;
  }
  out_buf[pos] = '\0';
  moonbit_bytes_t res = moonbit_make_bytes((int32_t)pos, 0);
  if (pos > 0) {
    memcpy((char *)res, out_buf, pos);
  }
  return res;
}
