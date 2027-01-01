#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <direct.h>
#include <process.h>
#else
#include <errno.h>
#include <dirent.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/un.h>
#include <unistd.h>
#if defined(__linux__)
#include <sys/syscall.h>
#endif
#endif

#include "moonbit.h"

#define KGY_IPC_MAX_LINE (4 * 1024 * 1024)

/* ============================================================================
 * OS environment / filesystem / PID helpers for `.unmbt/kaguya/`
 * ========================================================================== */

/* Forward declaration for OS CSPRNG helper (defined below, strictly fail-closed). */
static int kgy_csprng_fill(unsigned char *buf, size_t count);

static char *kgy_copy_cstr(moonbit_bytes_t b) {
  int32_t len = Moonbit_array_length(b);
  if (len <= 0) return NULL;
  char *out = (char *)malloc((size_t)len + 1);
  if (!out) return NULL;
  memcpy(out, b, (size_t)len);
  out[len] = '\0';
  return out;
}

static moonbit_bytes_t kgy_make_bytes_from_buf(const void *src, size_t len) {
  if (!src || len == 0) return moonbit_make_bytes(0, 0);
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)len, 0);
  memcpy(out, src, len);
  return out;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_ipc_platform_kind(void) {
#if defined(_WIN32)
  return 1;
#elif defined(__APPLE__)
  return 3;
#else
  return 2;
#endif
}

MOONBIT_FFI_EXPORT
int32_t kaguya_ipc_getpid(void) {
#if defined(_WIN32)
  return (int32_t)GetCurrentProcessId();
#else
  return (int32_t)getpid();
#endif
}

MOONBIT_FFI_EXPORT
int32_t kaguya_ipc_is_pid_alive(int32_t pid) {
  if (pid <= 0) return 0;
#if defined(_WIN32)
  HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, (DWORD)pid);
  if (!h) {
    DWORD err = GetLastError();
    return (err == ERROR_ACCESS_DENIED) ? 1 : 0;
  }
  DWORD code = 0;
  int32_t alive = (GetExitCodeProcess(h, &code) && code == STILL_ACTIVE) ? 1 : 0;
  CloseHandle(h);
  return alive;
#else
  if (kill((pid_t)pid, 0) == 0) return 1;
  return (errno == EPERM) ? 1 : 0;
#endif
}

MOONBIT_FFI_EXPORT
int64_t kaguya_ipc_now_ms(void) {
#if defined(_WIN32)
  FILETIME ft;
  GetSystemTimeAsFileTime(&ft);
  ULARGE_INTEGER uli;
  uli.LowPart = ft.dwLowDateTime;
  uli.HighPart = ft.dwHighDateTime;
  /* Convert 100ns ticks since 1601 to ms since 1970 */
  const uint64_t EPOCH_DIFF = 116444736000000000ULL;
  if (uli.QuadPart < EPOCH_DIFF) return 0;
  return (int64_t)((uli.QuadPart - EPOCH_DIFF) / 10000ULL);
#else
  struct timeval tv;
  gettimeofday(&tv, NULL);
  return (int64_t)tv.tv_sec * 1000LL + (int64_t)(tv.tv_usec / 1000);
#endif
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_ipc_getcwd(void) {
  char buf[4096];
#if defined(_WIN32)
  if (!_getcwd(buf, (int)sizeof(buf))) return moonbit_make_bytes(0, 0);
#else
  if (!getcwd(buf, sizeof(buf))) return moonbit_make_bytes(0, 0);
#endif
  size_t len = strlen(buf);
  for (size_t i = 0; i < len; i++) {
    if (buf[i] == '\\') buf[i] = '/';
  }
  return kgy_make_bytes_from_buf(buf, len);
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_ipc_getenv(moonbit_bytes_t name_bytes) {
  char *name = kgy_copy_cstr(name_bytes);
  if (!name) return moonbit_make_bytes(0, 0);
  const char *val = getenv(name);
  free(name);
  if (!val || val[0] == '\0') return moonbit_make_bytes(0, 0);
  return kgy_make_bytes_from_buf(val, strlen(val));
}

MOONBIT_FFI_EXPORT
int32_t kaguya_ipc_ensure_dir_private(moonbit_bytes_t path_bytes) {
  char *buf = kgy_copy_cstr(path_bytes);
  if (!buf) return 0;
  size_t len = strlen(buf);
  for (size_t i = 1; i <= len; i++) {
    if (buf[i] == '/' || buf[i] == '\\' || buf[i] == '\0') {
      char saved = buf[i];
      buf[i] = '\0';
      if (buf[0] != '\0' && !(i == 2 && buf[1] == ':')) {
#if defined(_WIN32)
        (void)_mkdir(buf);
#else
        (void)mkdir(buf, 0700);
#endif
      }
      buf[i] = saved;
    }
  }
#if defined(_WIN32)
  struct _stat64 st;
  int32_t ok = (_stat64(buf, &st) == 0 && (st.st_mode & _S_IFDIR) != 0) ? 1 : 0;
#else
  struct stat st;
  /* Use lstat to reject symlink traversal; enforce ownership and 0700 mode. */
  int32_t ok = (lstat(buf, &st) == 0 && S_ISDIR(st.st_mode) && st.st_uid == geteuid()) ? 1 : 0;
  if (ok) {
    if (chmod(buf, 0700) != 0 || lstat(buf, &st) != 0 || !S_ISDIR(st.st_mode) ||
        st.st_uid != geteuid() || (st.st_mode & 0077) != 0) {
      ok = 0;
    }
  }
#endif
  free(buf);
  return ok;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_ipc_write_file_private(
  moonbit_bytes_t path_bytes,
  moonbit_bytes_t data_bytes
) {
  char *path = kgy_copy_cstr(path_bytes);
  if (!path) return 0;
  int32_t dlen = Moonbit_array_length(data_bytes);
#if defined(_WIN32)
  FILE *fp = fopen(path, "wb");
  free(path);
  if (!fp) return 0;
  int32_t ok = 1;
  if (dlen > 0 && (int32_t)fwrite(data_bytes, 1, (size_t)dlen, fp) != dlen) ok = 0;
  fclose(fp);
  return ok;
#else
  int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0600);
  if (fd >= 0) (void)fchmod(fd, 0600);
  free(path);
  if (fd < 0) return 0;
  int32_t ok = 1;
  int32_t off = 0;
  while (off < dlen) {
    ssize_t w = write(fd, (const uint8_t *)data_bytes + off, (size_t)(dlen - off));
    if (w <= 0) { ok = 0; break; }
    off += (int32_t)w;
  }
  close(fd);
  return ok;
#endif
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_ipc_read_file(moonbit_bytes_t path_bytes) {
  char *path = kgy_copy_cstr(path_bytes);
  if (!path) return moonbit_make_bytes(0, 0);
  FILE *fp = fopen(path, "rb");
  free(path);
  if (!fp) return moonbit_make_bytes(0, 0);
  if (fseek(fp, 0, SEEK_END) != 0) { fclose(fp); return moonbit_make_bytes(0, 0); }
  long sz = ftell(fp);
  if (sz <= 0 || sz > KGY_IPC_MAX_LINE) { fclose(fp); return moonbit_make_bytes(0, 0); }
  rewind(fp);
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)sz, 0);
  size_t got = fread(out, 1, (size_t)sz, fp);
  fclose(fp);
  if ((long)got != sz) return moonbit_make_bytes(0, 0);
  return out;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_ipc_remove_file(moonbit_bytes_t path_bytes) {
  char *path = kgy_copy_cstr(path_bytes);
  if (!path) return 0;
  int rc = remove(path);
  free(path);
  return rc == 0 ? 1 : 0;
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_ipc_list_dir(moonbit_bytes_t dir_bytes) {
  char *dir = kgy_copy_cstr(dir_bytes);
  if (!dir) return moonbit_make_bytes(0, 0);
  size_t cap = 1024;
  size_t used = 0;
  char *out = (char *)malloc(cap);
  if (!out) { free(dir); return moonbit_make_bytes(0, 0); }

#if defined(_WIN32)
  size_t dlen = strlen(dir);
  char *pat = (char *)malloc(dlen + 4);
  if (pat) {
    memcpy(pat, dir, dlen);
    pat[dlen] = '\\';
    pat[dlen + 1] = '*';
    pat[dlen + 2] = '\0';
    WIN32_FIND_DATAA fd;
    HANDLE h = FindFirstFileA(pat, &fd);
    if (h != INVALID_HANDLE_VALUE) {
      do {
        if (strcmp(fd.cFileName, ".") == 0 || strcmp(fd.cFileName, "..") == 0) continue;
        if ((fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0) continue;
        size_t nlen = strlen(fd.cFileName);
        if (used + nlen + 2 > cap) {
          cap = (used + nlen + 2) * 2;
          char *nb = (char *)realloc(out, cap);
          if (!nb) break;
          out = nb;
        }
        if (used > 0) out[used++] = '\n';
        memcpy(out + used, fd.cFileName, nlen);
        used += nlen;
      } while (FindNextFileA(h, &fd));
      FindClose(h);
    }
    free(pat);
  }
#else
  DIR *dp = opendir(dir);
  if (dp) {
    struct dirent *ent;
    while ((ent = readdir(dp)) != NULL) {
      if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) continue;
      size_t nlen = strlen(ent->d_name);
      if (used + nlen + 2 > cap) {
        cap = (used + nlen + 2) * 2;
        char *nb = (char *)realloc(out, cap);
        if (!nb) break;
        out = nb;
      }
      if (used > 0) out[used++] = '\n';
      memcpy(out + used, ent->d_name, nlen);
      used += nlen;
    }
    closedir(dp);
  }
#endif
  free(dir);
  moonbit_bytes_t res = kgy_make_bytes_from_buf(out, used);
  free(out);
  return res;
}

/* ============================================================================
 * Pure-C background IPC server (ZERO MoonBit heap touches from worker threads!)
 * ========================================================================== */

typedef struct KgyIpcReq {
  int32_t req_id;
  char *payload;
  int32_t payload_len;
  char *response;
  int32_t response_len;
  int32_t replied;
  int32_t polled;
  int32_t cancelled;
#if defined(_WIN32)
  HANDLE reply_event;
#else
  pthread_mutex_t mu;
  pthread_cond_t cv;
#endif
  struct KgyIpcReq *next;
} KgyIpcReq;

#define KGY_IPC_RBUF_SIZE 8192

typedef struct {
  char data[KGY_IPC_RBUF_SIZE];
  int32_t pos;
  int32_t len;
#if defined(_WIN32)
  HANDLE read_ev;
#endif
} KgyIpcReadBuf;

typedef struct KgyIpcClientNode {
  struct KgyIpcServer *srv;
#if defined(_WIN32)
  HANDLE pipe;
  CRITICAL_SECTION write_cs;
#else
  int fd;
  pthread_mutex_t write_mu;
#endif
  KgyIpcReadBuf rbuf;
  int32_t closed;
  struct KgyIpcClientNode *next;
} KgyIpcClientNode;

typedef struct KgyIpcServer {
  char *endpoint;
  int32_t stopping;
  int32_t next_req_id;
  int32_t active_workers;
  int64_t wake_os_handle;
  KgyIpcReq *q_head;
  KgyIpcReq *q_tail;
  KgyIpcReq *inflight_head;
  KgyIpcClientNode *clients_head;
#if defined(_WIN32)
  CRITICAL_SECTION cs;
  CONDITION_VARIABLE workers_cv;
  HANDLE stop_event;
  HANDLE ready_event;
  HANDLE accept_thread;
  PSECURITY_DESCRIPTOR sec_desc;
#else
  pthread_mutex_t mu;
  pthread_cond_t workers_cv;
  int listen_fd;
  int stop_pipe[2];
  pthread_t accept_thread;
  int thread_started;
#endif
} KgyIpcServer;

static void kgy_signal_wake_handle(int64_t wake_os_handle) {
  if (wake_os_handle == 0) return;
#if defined(_WIN32)
  SetEvent((HANDLE)(uintptr_t)wake_os_handle);
#else
  int fd = (int)wake_os_handle;
  uint64_t one = 1;
  ssize_t ignored = write(fd, &one, sizeof(one));
  (void)ignored;
#endif
}

static void kgy_req_destroy(KgyIpcReq *req) {
  if (!req) return;
#if defined(_WIN32)
  if (req->reply_event) CloseHandle(req->reply_event);
#else
  pthread_cond_destroy(&req->cv);
  pthread_mutex_destroy(&req->mu);
#endif
  free(req->payload);
  free(req->response);
  free(req);
}

#if defined(_WIN32)

typedef BOOL(WINAPI *PfnConvertStringSD)(LPCSTR, DWORD, PSECURITY_DESCRIPTOR *, PULONG);

static int kgy_win_pipe_write_all(HANDLE pipe, const char *data, int32_t len, HANDLE stop_ev) {
  int32_t off = 0;
  HANDLE ev = CreateEventW(NULL, TRUE, FALSE, NULL);
  if (!ev) return 0;
  while (off < len) {
    OVERLAPPED ov;
    memset(&ov, 0, sizeof(ov));
    ov.hEvent = ev;
    ResetEvent(ev);
    DWORD written = 0;
    BOOL ok = WriteFile(pipe, data + off, (DWORD)(len - off), &written, &ov);
    if (!ok) {
      DWORD err = GetLastError();
      if (err != ERROR_IO_PENDING) {
        CloseHandle(ev);
        return 0;
      }
      HANDLE handles[2] = { ev, stop_ev };
      DWORD count = stop_ev ? 2 : 1;
      DWORD wr = WaitForMultipleObjects(count, handles, FALSE, 5000);
      if (wr != WAIT_OBJECT_0) {
        CancelIoEx(pipe, &ov);
        CloseHandle(ev);
        return 0;
      }
      if (!GetOverlappedResult(pipe, &ov, &written, FALSE)) {
        CloseHandle(ev);
        return 0;
      }
    }
    if (written == 0) {
      CloseHandle(ev);
      return 0;
    }
    off += (int32_t)written;
  }
  CloseHandle(ev);
  return 1;
}

static int kgy_win_pipe_fill(HANDLE pipe, KgyIpcReadBuf *rb, HANDLE stop_ev, DWORD timeout_ms) {
  if (!rb->read_ev) {
    rb->read_ev = CreateEventW(NULL, TRUE, FALSE, NULL);
    if (!rb->read_ev) return -1;
  } else {
    ResetEvent(rb->read_ev);
  }
  OVERLAPPED ov;
  memset(&ov, 0, sizeof(ov));
  ov.hEvent = rb->read_ev;
  DWORD got = 0;
  BOOL ok = ReadFile(pipe, rb->data, KGY_IPC_RBUF_SIZE, &got, &ov);
  if (!ok) {
    DWORD err = GetLastError();
    if (err != ERROR_IO_PENDING) {
      return -1;
    }
    HANDLE handles[2] = { rb->read_ev, stop_ev };
    DWORD count = stop_ev ? 2 : 1;
    DWORD wr = WaitForMultipleObjects(count, handles, FALSE, timeout_ms);
    if (wr != WAIT_OBJECT_0) {
      CancelIoEx(pipe, &ov);
      return -1;
    }
    if (!GetOverlappedResult(pipe, &ov, &got, FALSE)) {
      return -1;
    }
  }
  if (got == 0) return -1;
  rb->pos = 0;
  rb->len = (int32_t)got;
  return (int)got;
}

static char *kgy_win_read_line(HANDLE pipe, KgyIpcReadBuf *rb, HANDLE stop_ev, DWORD timeout_ms, int32_t *out_len) {
  size_t cap = 256;
  size_t used = 0;
  char *buf = (char *)malloc(cap);
  if (!buf) return NULL;
  for (;;) {
    if (rb->pos >= rb->len) {
      int rc = kgy_win_pipe_fill(pipe, rb, stop_ev, timeout_ms);
      if (rc <= 0) {
        free(buf);
        return NULL;
      }
    }
    const char *src = rb->data + rb->pos;
    int32_t avail = rb->len - rb->pos;
    const char *nl = (const char *)memchr(src, '\n', (size_t)avail);
    int32_t chunk = nl ? (int32_t)(nl - src) : avail;
    rb->pos += chunk + (nl ? 1 : 0);
    int32_t copy_len = chunk;
    if (nl && copy_len > 0 && src[copy_len - 1] == '\r') {
      copy_len--;
    }
    if (copy_len > 0) {
      if (used + (size_t)copy_len + 2 > cap) {
        if (used + (size_t)copy_len >= KGY_IPC_MAX_LINE) {
          free(buf);
          return NULL;
        }
        while (cap < used + (size_t)copy_len + 2) {
          cap *= 2;
        }
        if (cap > KGY_IPC_MAX_LINE + 2) cap = KGY_IPC_MAX_LINE + 2;
        char *nb = (char *)realloc(buf, cap);
        if (!nb) { free(buf); return NULL; }
        buf = nb;
      }
      memcpy(buf + used, src, (size_t)copy_len);
      used += (size_t)copy_len;
    }
    if (nl) break;
  }
  if (used > 0 && buf[used - 1] == '\r') {
    used--;
  }
  buf[used] = '\0';
  *out_len = (int32_t)used;
  return buf;
}

static void kgy_server_detach_client_win(KgyIpcServer *srv, KgyIpcClientNode *node) {
  EnterCriticalSection(&srv->cs);
  KgyIpcClientNode **pp = &srv->clients_head;
  while (*pp) {
    if (*pp == node) {
      *pp = node->next;
      break;
    }
    pp = &(*pp)->next;
  }
  node->closed = 1;
  LeaveCriticalSection(&srv->cs);
}

static DWORD WINAPI kgy_win_client_worker(LPVOID arg) {
  KgyIpcClientNode *node = (KgyIpcClientNode *)arg;
  KgyIpcServer *srv = node->srv;

  while (!srv->stopping) {
    int32_t line_len = 0;
    char *line = kgy_win_read_line(node->pipe, &node->rbuf, srv->stop_event, INFINITE, &line_len);
    if (!line) break;
    if (line_len == 0) {
      free(line);
      continue;
    }

    KgyIpcReq *req = (KgyIpcReq *)calloc(1, sizeof(KgyIpcReq));
    if (!req) { free(line); break; }
    req->payload = line;
    req->payload_len = line_len;
    req->reply_event = CreateEventW(NULL, TRUE, FALSE, NULL);
    if (!req->reply_event) {
      kgy_req_destroy(req);
      break;
    }

    EnterCriticalSection(&srv->cs);
    if (srv->stopping) {
      LeaveCriticalSection(&srv->cs);
      kgy_req_destroy(req);
      break;
    }
    req->req_id = ++srv->next_req_id;
    if (srv->q_tail) {
      srv->q_tail->next = req;
      srv->q_tail = req;
    } else {
      srv->q_head = srv->q_tail = req;
    }
    int64_t wake_h = srv->wake_os_handle;
    LeaveCriticalSection(&srv->cs);

    kgy_signal_wake_handle(wake_h);

    HANDLE wait_handles[2] = { req->reply_event, srv->stop_event };
    DWORD wr = WaitForMultipleObjects(2, wait_handles, FALSE, 30000);

    EnterCriticalSection(&srv->cs);
    int32_t replied = req->replied;
    char *resp = req->response;
    int32_t resp_len = req->response_len;
    req->response = NULL;
    req->response_len = 0;
    if (!replied) {
      /* Remove from queue or inflight list if still present */
      req->cancelled = 1;
      KgyIpcReq **qp = &srv->q_head;
      KgyIpcReq *prev_q = NULL;
      while (*qp) {
        if (*qp == req) {
          *qp = req->next;
          if (srv->q_tail == req) srv->q_tail = prev_q;
          break;
        }
        prev_q = *qp;
        qp = &(*qp)->next;
      }
      KgyIpcReq **ip = &srv->inflight_head;
      while (*ip) {
        if (*ip == req) {
          *ip = req->next;
          break;
        }
        ip = &(*ip)->next;
      }
    }
    LeaveCriticalSection(&srv->cs);

    kgy_req_destroy(req);

    if (wr != WAIT_OBJECT_0 || !replied || !resp) {
      free(resp);
      break;
    }

    EnterCriticalSection(&node->write_cs);
    int ok1 = kgy_win_pipe_write_all(node->pipe, resp, resp_len, srv->stop_event);
    int ok2 = ok1 ? kgy_win_pipe_write_all(node->pipe, "\n", 1, srv->stop_event) : 0;
    LeaveCriticalSection(&node->write_cs);
    free(resp);
    if (!ok2) break;
  }

  kgy_server_detach_client_win(srv, node);
  FlushFileBuffers(node->pipe);
  DisconnectNamedPipe(node->pipe);
  CloseHandle(node->pipe);
  if (node->rbuf.read_ev) {
    CloseHandle(node->rbuf.read_ev);
    node->rbuf.read_ev = NULL;
  }
  DeleteCriticalSection(&node->write_cs);
  free(node);

  EnterCriticalSection(&srv->cs);
  srv->active_workers--;
  WakeAllConditionVariable(&srv->workers_cv);
  LeaveCriticalSection(&srv->cs);
  return 0;
}

static DWORD WINAPI kgy_win_accept_loop(LPVOID arg) {
  KgyIpcServer *srv = (KgyIpcServer *)arg;
  SECURITY_ATTRIBUTES sa;
  SECURITY_ATTRIBUTES *sa_ptr = NULL;
  if (srv->sec_desc) {
    memset(&sa, 0, sizeof(sa));
    sa.nLength = sizeof(sa);
    sa.lpSecurityDescriptor = srv->sec_desc;
    sa.bInheritHandle = FALSE;
    sa_ptr = &sa;
  }

  HANDLE conn_ev = CreateEventW(NULL, TRUE, FALSE, NULL);
  if (!conn_ev) return 0;

  while (!srv->stopping) {
    HANDLE pipe = CreateNamedPipeA(
      srv->endpoint,
      PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED,
      PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT | PIPE_REJECT_REMOTE_CLIENTS,
      PIPE_UNLIMITED_INSTANCES,
      65536,
      65536,
      0,
      sa_ptr
    );
    if (pipe == INVALID_HANDLE_VALUE) {
      Sleep(10);
      continue;
    }
    if (srv->ready_event) {
      SetEvent(srv->ready_event);
    }

    OVERLAPPED ov;
    memset(&ov, 0, sizeof(ov));
    ov.hEvent = conn_ev;
    ResetEvent(conn_ev);
    BOOL connected = ConnectNamedPipe(pipe, &ov);
    if (!connected) {
      DWORD err = GetLastError();
      if (err == ERROR_PIPE_CONNECTED) {
        connected = TRUE;
      } else if (err == ERROR_IO_PENDING) {
        HANDLE handles[2] = { conn_ev, srv->stop_event };
        DWORD wr = WaitForMultipleObjects(2, handles, FALSE, INFINITE);
        if (wr == WAIT_OBJECT_0) {
          DWORD dummy = 0;
          connected = GetOverlappedResult(pipe, &ov, &dummy, FALSE);
        } else {
          CancelIoEx(pipe, &ov);
          CloseHandle(pipe);
          break;
        }
      } else {
        CloseHandle(pipe);
        continue;
      }
    }

    if (!connected || srv->stopping) {
      CloseHandle(pipe);
      break;
    }

    KgyIpcClientNode *node = (KgyIpcClientNode *)calloc(1, sizeof(KgyIpcClientNode));
    if (!node) {
      CloseHandle(pipe);
      continue;
    }
    node->srv = srv;
    node->pipe = pipe;
    InitializeCriticalSection(&node->write_cs);

    EnterCriticalSection(&srv->cs);
    node->next = srv->clients_head;
    srv->clients_head = node;
    srv->active_workers++;
    LeaveCriticalSection(&srv->cs);

    HANDLE th = CreateThread(NULL, 0, kgy_win_client_worker, node, 0, NULL);
    if (th) {
      CloseHandle(th);
    } else {
      kgy_server_detach_client_win(srv, node);
      CloseHandle(pipe);
      DeleteCriticalSection(&node->write_cs);
      free(node);
      EnterCriticalSection(&srv->cs);
      srv->active_workers--;
      WakeAllConditionVariable(&srv->workers_cv);
      LeaveCriticalSection(&srv->cs);
    }
  }

  if (srv->ready_event) {
    SetEvent(srv->ready_event);
  }
  CloseHandle(conn_ev);
  return 0;
}

#else /* POSIX (Linux / macOS) */

static int kgy_posix_write_all(int fd, const char *data, int32_t len) {
  int32_t off = 0;
  while (off < len) {
    ssize_t w = write(fd, data + off, (size_t)(len - off));
    if (w < 0) {
      if (errno == EINTR) continue;
      return 0;
    }
    if (w == 0) return 0;
    off += (int32_t)w;
  }
  return 1;
}

static char *kgy_posix_read_line(int fd, KgyIpcReadBuf *rb, int stop_fd, int timeout_ms, int32_t *out_len) {
  size_t cap = 256;
  size_t used = 0;
  char *buf = (char *)malloc(cap);
  if (!buf) return NULL;
  for (;;) {
    if (rb->pos >= rb->len) {
      struct pollfd pfds[2];
      pfds[0].fd = fd;
      pfds[0].events = POLLIN;
      pfds[0].revents = 0;
      nfds_t nfds = 1;
      if (stop_fd >= 0) {
        pfds[1].fd = stop_fd;
        pfds[1].events = POLLIN;
        pfds[1].revents = 0;
        nfds = 2;
      }
      int pr = poll(pfds, nfds, timeout_ms);
      if (pr <= 0) {
        if (pr < 0 && errno == EINTR) continue;
        free(buf);
        return NULL;
      }
      if (nfds == 2 && (pfds[1].revents & POLLIN)) {
        free(buf);
        return NULL;
      }
      ssize_t r = read(fd, rb->data, KGY_IPC_RBUF_SIZE);
      if (r <= 0) {
        if (r < 0 && errno == EINTR) continue;
        free(buf);
        return NULL;
      }
      rb->pos = 0;
      rb->len = (int32_t)r;
    }
    const char *src = rb->data + rb->pos;
    int32_t avail = rb->len - rb->pos;
    const char *nl = (const char *)memchr(src, '\n', (size_t)avail);
    int32_t chunk = nl ? (int32_t)(nl - src) : avail;
    rb->pos += chunk + (nl ? 1 : 0);
    int32_t copy_len = chunk;
    if (nl && copy_len > 0 && src[copy_len - 1] == '\r') {
      copy_len--;
    }
    if (copy_len > 0) {
      if (used + (size_t)copy_len + 2 > cap) {
        if (used + (size_t)copy_len >= KGY_IPC_MAX_LINE) {
          free(buf);
          return NULL;
        }
        while (cap < used + (size_t)copy_len + 2) {
          cap *= 2;
        }
        if (cap > KGY_IPC_MAX_LINE + 2) cap = KGY_IPC_MAX_LINE + 2;
        char *nb = (char *)realloc(buf, cap);
        if (!nb) { free(buf); return NULL; }
        buf = nb;
      }
      memcpy(buf + used, src, (size_t)copy_len);
      used += (size_t)copy_len;
    }
    if (nl) break;
  }
  if (used > 0 && buf[used - 1] == '\r') {
    used--;
  }
  buf[used] = '\0';
  *out_len = (int32_t)used;
  return buf;
}

static void kgy_server_detach_client_posix(KgyIpcServer *srv, KgyIpcClientNode *node) {
  pthread_mutex_lock(&srv->mu);
  KgyIpcClientNode **pp = &srv->clients_head;
  while (*pp) {
    if (*pp == node) {
      *pp = node->next;
      break;
    }
    pp = &(*pp)->next;
  }
  node->closed = 1;
  pthread_mutex_unlock(&srv->mu);
}

static void *kgy_posix_client_worker(void *arg) {
  KgyIpcClientNode *node = (KgyIpcClientNode *)arg;
  KgyIpcServer *srv = node->srv;

  while (!srv->stopping) {
    int32_t line_len = 0;
    char *line = kgy_posix_read_line(node->fd, &node->rbuf, srv->stop_pipe[0], -1, &line_len);
    if (!line) break;
    if (line_len == 0) { free(line); continue; }

    KgyIpcReq *req = (KgyIpcReq *)calloc(1, sizeof(KgyIpcReq));
    if (!req) { free(line); break; }
    req->payload = line;
    req->payload_len = line_len;
    pthread_mutex_init(&req->mu, NULL);
    pthread_cond_init(&req->cv, NULL);

    pthread_mutex_lock(&srv->mu);
    if (srv->stopping) {
      pthread_mutex_unlock(&srv->mu);
      kgy_req_destroy(req);
      break;
    }
    req->req_id = ++srv->next_req_id;
    if (srv->q_tail) {
      srv->q_tail->next = req;
      srv->q_tail = req;
    } else {
      srv->q_head = srv->q_tail = req;
    }
    int64_t wake_h = srv->wake_os_handle;
    pthread_mutex_unlock(&srv->mu);

    kgy_signal_wake_handle(wake_h);

    pthread_mutex_lock(&req->mu);
    while (!req->replied && !srv->stopping) {
      struct timespec ts;
      struct timeval tv;
      gettimeofday(&tv, NULL);
      ts.tv_sec = tv.tv_sec + 30;
      ts.tv_nsec = tv.tv_usec * 1000;
      int rc = pthread_cond_timedwait(&req->cv, &req->mu, &ts);
      if (rc == ETIMEDOUT) break;
    }
    pthread_mutex_unlock(&req->mu);

    pthread_mutex_lock(&srv->mu);
    int32_t replied = req->replied;
    char *resp = req->response;
    int32_t resp_len = req->response_len;
    req->response = NULL;
    req->response_len = 0;
    if (!replied) {
      req->cancelled = 1;
      KgyIpcReq **qp = &srv->q_head;
      KgyIpcReq *prev_q = NULL;
      while (*qp) {
        if (*qp == req) {
          *qp = req->next;
          if (srv->q_tail == req) srv->q_tail = prev_q;
          break;
        }
        prev_q = *qp;
        qp = &(*qp)->next;
      }
      KgyIpcReq **ip = &srv->inflight_head;
      while (*ip) {
        if (*ip == req) {
          *ip = req->next;
          break;
        }
        ip = &(*ip)->next;
      }
    }
    pthread_mutex_unlock(&srv->mu);

    kgy_req_destroy(req);

    if (!replied || !resp) {
      free(resp);
      break;
    }

    pthread_mutex_lock(&node->write_mu);
    int ok1 = kgy_posix_write_all(node->fd, resp, resp_len);
    int ok2 = ok1 ? kgy_posix_write_all(node->fd, "\n", 1) : 0;
    pthread_mutex_unlock(&node->write_mu);
    free(resp);
    if (!ok2) break;
  }

  kgy_server_detach_client_posix(srv, node);
  close(node->fd);
  pthread_mutex_destroy(&node->write_mu);
  free(node);

  pthread_mutex_lock(&srv->mu);
  srv->active_workers--;
  pthread_cond_broadcast(&srv->workers_cv);
  pthread_mutex_unlock(&srv->mu);
  return NULL;
}

static void *kgy_posix_accept_loop(void *arg) {
  KgyIpcServer *srv = (KgyIpcServer *)arg;
  while (!srv->stopping) {
    struct pollfd pfds[2];
    pfds[0].fd = srv->listen_fd;
    pfds[0].events = POLLIN;
    pfds[0].revents = 0;
    pfds[1].fd = srv->stop_pipe[0];
    pfds[1].events = POLLIN;
    pfds[1].revents = 0;
    int pr = poll(pfds, 2, -1);
    if (pr < 0) {
      if (errno == EINTR) continue;
      break;
    }
    if (pfds[1].revents & POLLIN) break;
    if (!(pfds[0].revents & POLLIN)) continue;

    int cfd = accept(srv->listen_fd, NULL, NULL);
    if (cfd < 0) continue;

    KgyIpcClientNode *node = (KgyIpcClientNode *)calloc(1, sizeof(KgyIpcClientNode));
    if (!node) { close(cfd); continue; }
    node->srv = srv;
    node->fd = cfd;
    pthread_mutex_init(&node->write_mu, NULL);

    pthread_mutex_lock(&srv->mu);
    node->next = srv->clients_head;
    srv->clients_head = node;
    srv->active_workers++;
    pthread_mutex_unlock(&srv->mu);

    pthread_t th;
    if (pthread_create(&th, NULL, kgy_posix_client_worker, node) == 0) {
      pthread_detach(th);
    } else {
      kgy_server_detach_client_posix(srv, node);
      close(cfd);
      pthread_mutex_destroy(&node->write_mu);
      free(node);
      pthread_mutex_lock(&srv->mu);
      srv->active_workers--;
      pthread_cond_broadcast(&srv->workers_cv);
      pthread_mutex_unlock(&srv->mu);
    }
  }
  return NULL;
}

#endif

static void kgy_server_stop_internal(KgyIpcServer *srv) {
  if (!srv) return;
#if defined(_WIN32)
  EnterCriticalSection(&srv->cs);
  if (srv->stopping) {
    LeaveCriticalSection(&srv->cs);
    return;
  }
  srv->stopping = 1;
  SetEvent(srv->stop_event);
  /* Wake any queued or inflight requests */
  for (KgyIpcReq *r = srv->q_head; r; r = r->next) {
    if (r->reply_event) SetEvent(r->reply_event);
  }
  for (KgyIpcReq *r = srv->inflight_head; r; r = r->next) {
    if (r->reply_event) SetEvent(r->reply_event);
  }
  LeaveCriticalSection(&srv->cs);

  if (srv->accept_thread) {
    WaitForSingleObject(srv->accept_thread, 3000);
    CloseHandle(srv->accept_thread);
    srv->accept_thread = NULL;
  }

  EnterCriticalSection(&srv->cs);
  while (srv->active_workers > 0) {
    SleepConditionVariableCS(&srv->workers_cv, &srv->cs, 50);
  }
  LeaveCriticalSection(&srv->cs);
#else
  pthread_mutex_lock(&srv->mu);
  if (srv->stopping) {
    pthread_mutex_unlock(&srv->mu);
    return;
  }
  srv->stopping = 1;
  char b = 1;
  ssize_t ignored = write(srv->stop_pipe[1], &b, 1);
  (void)ignored;
  for (KgyIpcReq *r = srv->q_head; r; r = r->next) {
    pthread_mutex_lock(&r->mu);
    pthread_cond_signal(&r->cv);
    pthread_mutex_unlock(&r->mu);
  }
  for (KgyIpcReq *r = srv->inflight_head; r; r = r->next) {
    pthread_mutex_lock(&r->mu);
    pthread_cond_signal(&r->cv);
    pthread_mutex_unlock(&r->mu);
  }
  pthread_mutex_unlock(&srv->mu);

  if (srv->thread_started) {
    pthread_join(srv->accept_thread, NULL);
    srv->thread_started = 0;
  }
  pthread_mutex_lock(&srv->mu);
  while (srv->active_workers > 0) {
    pthread_cond_wait(&srv->workers_cv, &srv->mu);
  }
  pthread_mutex_unlock(&srv->mu);
  if (srv->listen_fd >= 0) {
    close(srv->listen_fd);
    srv->listen_fd = -1;
  }
  if (srv->endpoint) {
    (void)unlink(srv->endpoint);
  }
#endif
}

static void kgy_server_finalize(void *obj) {
  KgyIpcServer *srv = (KgyIpcServer *)obj;
  if (!srv) return;
  kgy_server_stop_internal(srv);
#if defined(_WIN32)
  if (srv->stop_event) CloseHandle(srv->stop_event);
  if (srv->ready_event) CloseHandle(srv->ready_event);
  if (srv->sec_desc) LocalFree(srv->sec_desc);
  DeleteCriticalSection(&srv->cs);
#else
  if (srv->stop_pipe[0] >= 0) close(srv->stop_pipe[0]);
  if (srv->stop_pipe[1] >= 0) close(srv->stop_pipe[1]);
  pthread_cond_destroy(&srv->workers_cv);
  pthread_mutex_destroy(&srv->mu);
#endif
  free(srv->endpoint);
  srv->endpoint = NULL;
}

MOONBIT_FFI_EXPORT
KgyIpcServer *kaguya_ipc_server_start(
  moonbit_bytes_t endpoint_bytes,
  int64_t wake_os_handle
) {
  KgyIpcServer *srv = (KgyIpcServer *)moonbit_make_external_object(
    kgy_server_finalize,
    sizeof(KgyIpcServer)
  );
  memset(srv, 0, sizeof(KgyIpcServer));
  srv->endpoint = kgy_copy_cstr(endpoint_bytes);
  srv->wake_os_handle = wake_os_handle;
  if (!srv->endpoint) {
    srv->stopping = 1;
    return srv;
  }

#if defined(_WIN32)
  InitializeCriticalSection(&srv->cs);
  InitializeConditionVariable(&srv->workers_cv);
  srv->stop_event = CreateEventW(NULL, TRUE, FALSE, NULL);
  srv->ready_event = CreateEventW(NULL, TRUE, FALSE, NULL);
  /* Best-effort current-user owner-only DACL via dynamic advapi32 lookup (no extra link lib). */
  HMODULE adv = LoadLibraryA("advapi32.dll");
  if (adv) {
    PfnConvertStringSD conv = (PfnConvertStringSD)GetProcAddress(
      adv,
      "ConvertStringSecurityDescriptorToSecurityDescriptorA"
    );
    if (conv) {
      (void)conv("D:(A;;GA;;;OW)(A;;GA;;;SY)", 1 /* SDDL_REVISION_1 */, &srv->sec_desc, NULL);
    }
    FreeLibrary(adv);
  }
  srv->accept_thread = CreateThread(NULL, 0, kgy_win_accept_loop, srv, 0, NULL);
  if (!srv->accept_thread) {
    srv->stopping = 1;
  } else if (srv->ready_event) {
    WaitForSingleObject(srv->ready_event, 2000);
  }
#else
  pthread_mutex_init(&srv->mu, NULL);
  pthread_cond_init(&srv->workers_cv, NULL);
  srv->listen_fd = -1;
  srv->stop_pipe[0] = -1;
  srv->stop_pipe[1] = -1;
  if (pipe(srv->stop_pipe) != 0) {
    srv->stopping = 1;
    return srv;
  }
  int fd = socket(AF_UNIX, SOCK_STREAM, 0);
  if (fd < 0) {
    srv->stopping = 1;
    return srv;
  }
  struct sockaddr_un addr;
  memset(&addr, 0, sizeof(addr));
  addr.sun_family = AF_UNIX;
  if (strlen(srv->endpoint) >= sizeof(addr.sun_path)) {
    close(fd);
    srv->stopping = 1;
    return srv;
  }
  /* Verify parent directory is a real directory owned by geteuid() with 0700 permissions (no symlink). */
  const char *slash = strrchr(srv->endpoint, '/');
  if (!slash || slash == srv->endpoint) {
    close(fd);
    srv->stopping = 1;
    return srv;
  }
  size_t parent_len = (size_t)(slash - srv->endpoint);
  char parent_dir[512];
  if (parent_len >= sizeof(parent_dir)) {
    close(fd);
    srv->stopping = 1;
    return srv;
  }
  memcpy(parent_dir, srv->endpoint, parent_len);
  parent_dir[parent_len] = '\0';
  struct stat pst;
  if (lstat(parent_dir, &pst) != 0 || !S_ISDIR(pst.st_mode) || pst.st_uid != geteuid()) {
    close(fd);
    srv->stopping = 1;
    return srv;
  }
  if ((pst.st_mode & 0077) != 0) {
    if (chmod(parent_dir, 0700) != 0 || lstat(parent_dir, &pst) != 0 ||
        !S_ISDIR(pst.st_mode) || pst.st_uid != geteuid() || (pst.st_mode & 0077) != 0) {
      close(fd);
      srv->stopping = 1;
      return srv;
    }
  }
  /* Reject binding over a directory or symlink at target endpoint. */
  struct stat est;
  if (lstat(srv->endpoint, &est) == 0) {
    if (S_ISDIR(est.st_mode) || S_ISLNK(est.st_mode)) {
      close(fd);
      srv->stopping = 1;
      return srv;
    }
  }

  /* Bind inside an atomic 0700 private staging subdirectory, chmod 0600, then rename() into place
   * so there is ZERO bind->chmod umask race window even under permissive host umask (e.g. 0022). */
  unsigned char rand_raw[4];
  if (!kgy_csprng_fill(rand_raw, sizeof(rand_raw))) {
    close(fd);
    srv->stopping = 1;
    return srv;
  }
  char stage_dir[540];
  char stage_sock[560];
  snprintf(
    stage_dir,
    sizeof(stage_dir),
    "%s/.kgy-%02x%02x%02x%02x",
    parent_dir,
    (unsigned)rand_raw[0],
    (unsigned)rand_raw[1],
    (unsigned)rand_raw[2],
    (unsigned)rand_raw[3]
  );
  snprintf(stage_sock, sizeof(stage_sock), "%s/s", stage_dir);

  int bound_via_stage = 0;
  if (strlen(stage_sock) < sizeof(addr.sun_path) && mkdir(stage_dir, 0700) == 0) {
    struct stat sst;
    if (lstat(stage_dir, &sst) == 0 && S_ISDIR(sst.st_mode) &&
        sst.st_uid == geteuid() && (sst.st_mode & 0077) == 0) {
      strncpy(addr.sun_path, stage_sock, sizeof(addr.sun_path) - 1);
      if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) == 0 &&
          chmod(stage_sock, 0600) == 0 &&
          listen(fd, 16) == 0) {
        (void)unlink(srv->endpoint);
        if (rename(stage_sock, srv->endpoint) == 0) {
          bound_via_stage = 1;
        } else {
          (void)unlink(stage_sock);
        }
      } else {
        (void)unlink(stage_sock);
      }
    }
    (void)rmdir(stage_dir);
  }
  if (!bound_via_stage) {
    /* Fallback only when stage_sock exceeds sun_path (macOS 104B limit); parent_dir is already verified 0700 + owned by geteuid(). */
    if (strlen(stage_sock) < sizeof(addr.sun_path)) {
      close(fd);
      srv->stopping = 1;
      return srv;
    }
    memset(&addr, 0, sizeof(addr));
    addr.sun_family = AF_UNIX;
    strncpy(addr.sun_path, srv->endpoint, sizeof(addr.sun_path) - 1);
    (void)unlink(srv->endpoint);
    if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0 ||
        chmod(srv->endpoint, 0600) != 0 ||
        listen(fd, 16) != 0) {
      close(fd);
      (void)unlink(srv->endpoint);
      srv->stopping = 1;
      return srv;
    }
  }
  srv->listen_fd = fd;
  if (pthread_create(&srv->accept_thread, NULL, kgy_posix_accept_loop, srv) == 0) {
    srv->thread_started = 1;
  } else {
    close(fd);
    srv->listen_fd = -1;
    (void)unlink(srv->endpoint);
    srv->stopping = 1;
  }
#endif
  return srv;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_ipc_server_is_running(KgyIpcServer *srv) {
  return (srv && !srv->stopping) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
void kaguya_ipc_server_set_wake_handle(KgyIpcServer *srv, int64_t wake_os_handle) {
  if (!srv) return;
#if defined(_WIN32)
  EnterCriticalSection(&srv->cs);
  srv->wake_os_handle = wake_os_handle;
  LeaveCriticalSection(&srv->cs);
#else
  pthread_mutex_lock(&srv->mu);
  srv->wake_os_handle = wake_os_handle;
  pthread_mutex_unlock(&srv->mu);
#endif
}

MOONBIT_FFI_EXPORT
void kaguya_ipc_server_stop(KgyIpcServer *srv) {
  kgy_server_stop_internal(srv);
}

/*
 * Main-thread non-blocking poll of next queued request.
 * Returns empty Bytes when queue is empty; otherwise returns LE packet:
 * [req_id:i32(4)][utf8_line_bytes...]
 */
MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_ipc_server_poll(KgyIpcServer *srv) {
  if (!srv) return moonbit_make_bytes(0, 0);
  KgyIpcReq *req = NULL;
#if defined(_WIN32)
  EnterCriticalSection(&srv->cs);
  if (srv->q_head) {
    req = srv->q_head;
    srv->q_head = req->next;
    if (!srv->q_head) srv->q_tail = NULL;
    req->polled = 1;
    req->next = srv->inflight_head;
    srv->inflight_head = req;
  }
  int32_t req_id = req ? req->req_id : 0;
  int32_t plen = req ? req->payload_len : 0;
  char *payload_copy = NULL;
  if (req && plen > 0) {
    payload_copy = (char *)malloc((size_t)plen);
    if (payload_copy) memcpy(payload_copy, req->payload, (size_t)plen);
  }
  LeaveCriticalSection(&srv->cs);
#else
  pthread_mutex_lock(&srv->mu);
  if (srv->q_head) {
    req = srv->q_head;
    srv->q_head = req->next;
    if (!srv->q_head) srv->q_tail = NULL;
    req->polled = 1;
    req->next = srv->inflight_head;
    srv->inflight_head = req;
  }
  int32_t req_id = req ? req->req_id : 0;
  int32_t plen = req ? req->payload_len : 0;
  char *payload_copy = NULL;
  if (req && plen > 0) {
    payload_copy = (char *)malloc((size_t)plen);
    if (payload_copy) memcpy(payload_copy, req->payload, (size_t)plen);
  }
  pthread_mutex_unlock(&srv->mu);
#endif
  if (!req) return moonbit_make_bytes(0, 0);
  moonbit_bytes_t out = moonbit_make_bytes(4 + plen, 0);
  uint32_t u = (uint32_t)req_id;
  out[0] = (uint8_t)(u & 0xFFU);
  out[1] = (uint8_t)((u >> 8) & 0xFFU);
  out[2] = (uint8_t)((u >> 16) & 0xFFU);
  out[3] = (uint8_t)((u >> 24) & 0xFFU);
  if (payload_copy && plen > 0) {
    memcpy((uint8_t *)out + 4, payload_copy, (size_t)plen);
  }
  free(payload_copy);
  return out;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_ipc_server_respond(
  KgyIpcServer *srv,
  int32_t req_id,
  moonbit_bytes_t resp_bytes
) {
  if (!srv || req_id <= 0) return 0;
  int32_t rlen = Moonbit_array_length(resp_bytes);
  char *rcopy = (char *)malloc((size_t)rlen + 1);
  if (!rcopy) return 0;
  if (rlen > 0) memcpy(rcopy, resp_bytes, (size_t)rlen);
  rcopy[rlen] = '\0';

  int32_t found = 0;
#if defined(_WIN32)
  EnterCriticalSection(&srv->cs);
  KgyIpcReq **pp = &srv->inflight_head;
  while (*pp) {
    if ((*pp)->req_id == req_id) {
      KgyIpcReq *req = *pp;
      *pp = req->next;
      req->next = NULL;
      req->response = rcopy;
      req->response_len = rlen;
      req->replied = 1;
      SetEvent(req->reply_event);
      found = 1;
      break;
    }
    pp = &(*pp)->next;
  }
  LeaveCriticalSection(&srv->cs);
#else
  pthread_mutex_lock(&srv->mu);
  KgyIpcReq **pp = &srv->inflight_head;
  while (*pp) {
    if ((*pp)->req_id == req_id) {
      KgyIpcReq *req = *pp;
      *pp = req->next;
      req->next = NULL;
      pthread_mutex_lock(&req->mu);
      req->response = rcopy;
      req->response_len = rlen;
      req->replied = 1;
      pthread_cond_signal(&req->cv);
      pthread_mutex_unlock(&req->mu);
      found = 1;
      break;
    }
    pp = &(*pp)->next;
  }
  pthread_mutex_unlock(&srv->mu);
#endif
  if (!found) free(rcopy);
  return found;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_ipc_server_broadcast(
  KgyIpcServer *srv,
  moonbit_bytes_t msg_bytes
) {
  if (!srv || srv->stopping) return 0;
  int32_t len = Moonbit_array_length(msg_bytes);
  if (len <= 0) return 0;
  char *copy = (char *)malloc((size_t)len);
  if (!copy) return 0;
  memcpy(copy, msg_bytes, (size_t)len);
  int32_t sent = 0;
#if defined(_WIN32)
  EnterCriticalSection(&srv->cs);
  for (KgyIpcClientNode *n = srv->clients_head; n; n = n->next) {
    if (n->closed) continue;
    EnterCriticalSection(&n->write_cs);
    int ok1 = kgy_win_pipe_write_all(n->pipe, copy, len, srv->stop_event);
    int ok2 = ok1 ? kgy_win_pipe_write_all(n->pipe, "\n", 1, srv->stop_event) : 0;
    LeaveCriticalSection(&n->write_cs);
    if (ok2) sent++;
  }
  LeaveCriticalSection(&srv->cs);
#else
  pthread_mutex_lock(&srv->mu);
  for (KgyIpcClientNode *n = srv->clients_head; n; n = n->next) {
    if (n->closed) continue;
    pthread_mutex_lock(&n->write_mu);
    int ok1 = kgy_posix_write_all(n->fd, copy, len);
    int ok2 = ok1 ? kgy_posix_write_all(n->fd, "\n", 1) : 0;
    pthread_mutex_unlock(&n->write_mu);
    if (ok2) sent++;
  }
  pthread_mutex_unlock(&srv->mu);
#endif
  free(copy);
  return sent;
}

/* ============================================================================
 * Cross-platform JSONL IPC Client
 * ========================================================================== */

typedef struct {
#if defined(_WIN32)
  HANDLE pipe;
#else
  int fd;
#endif
  KgyIpcReadBuf rbuf;
  int32_t open;
} KgyIpcClient;

static void kgy_client_finalize(void *obj) {
  KgyIpcClient *c = (KgyIpcClient *)obj;
  if (!c || !c->open) return;
#if defined(_WIN32)
  if (c->rbuf.read_ev) {
    CloseHandle(c->rbuf.read_ev);
    c->rbuf.read_ev = NULL;
  }
  if (c->pipe != INVALID_HANDLE_VALUE) {
    CloseHandle(c->pipe);
    c->pipe = INVALID_HANDLE_VALUE;
  }
#else
  if (c->fd >= 0) {
    close(c->fd);
    c->fd = -1;
  }
#endif
  c->open = 0;
}

MOONBIT_FFI_EXPORT
KgyIpcClient *kaguya_ipc_client_connect(
  moonbit_bytes_t endpoint_bytes,
  int32_t timeout_ms
) {
  KgyIpcClient *c = (KgyIpcClient *)moonbit_make_external_object(
    kgy_client_finalize,
    sizeof(KgyIpcClient)
  );
  memset(c, 0, sizeof(KgyIpcClient));
#if defined(_WIN32)
  c->pipe = INVALID_HANDLE_VALUE;
#else
  c->fd = -1;
#endif
  char *ep = kgy_copy_cstr(endpoint_bytes);
  if (!ep) return c;

  int32_t wait_ms = timeout_ms <= 0 ? 2000 : timeout_ms;
#if defined(_WIN32)
  DWORD start = GetTickCount();
  for (;;) {
    HANDLE h = CreateFileA(
      ep,
      GENERIC_READ | GENERIC_WRITE,
      0,
      NULL,
      OPEN_EXISTING,
      FILE_FLAG_OVERLAPPED,
      NULL
    );
    if (h != INVALID_HANDLE_VALUE) {
      c->pipe = h;
      c->open = 1;
      break;
    }
    DWORD err = GetLastError();
    DWORD elapsed = GetTickCount() - start;
    if (elapsed >= (DWORD)wait_ms) break;
    if (err == ERROR_PIPE_BUSY) {
      WaitNamedPipeA(ep, 100);
    } else {
      break;
    }
  }
#else
  int fd = socket(AF_UNIX, SOCK_STREAM, 0);
  if (fd >= 0) {
    struct sockaddr_un addr;
    memset(&addr, 0, sizeof(addr));
    addr.sun_family = AF_UNIX;
    if (strlen(ep) < sizeof(addr.sun_path)) {
      strncpy(addr.sun_path, ep, sizeof(addr.sun_path) - 1);
      if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) == 0) {
        c->fd = fd;
        c->open = 1;
      } else {
        close(fd);
      }
    } else {
      close(fd);
    }
  }
  (void)wait_ms;
#endif
  free(ep);
  return c;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_ipc_client_is_open(KgyIpcClient *c) {
  return (c && c->open) ? 1 : 0;
}

MOONBIT_FFI_EXPORT
void kaguya_ipc_client_close(KgyIpcClient *c) {
  kgy_client_finalize(c);
}

MOONBIT_FFI_EXPORT
int32_t kaguya_ipc_client_send_line(KgyIpcClient *c, moonbit_bytes_t line_bytes) {
  if (!c || !c->open) return 0;
  int32_t len = Moonbit_array_length(line_bytes);
#if defined(_WIN32)
  int ok1 = (len == 0) ? 1 : kgy_win_pipe_write_all(c->pipe, (const char *)line_bytes, len, NULL);
  int ok2 = ok1 ? kgy_win_pipe_write_all(c->pipe, "\n", 1, NULL) : 0;
  return ok2 ? 1 : 0;
#else
  int ok1 = (len == 0) ? 1 : kgy_posix_write_all(c->fd, (const char *)line_bytes, len);
  int ok2 = ok1 ? kgy_posix_write_all(c->fd, "\n", 1) : 0;
  return ok2 ? 1 : 0;
#endif
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_ipc_client_recv_line(KgyIpcClient *c, int32_t timeout_ms) {
  if (!c || !c->open) return moonbit_make_bytes(0, 0);
  int32_t t = timeout_ms <= 0 ? 5000 : timeout_ms;
  int32_t len = 0;
#if defined(_WIN32)
  char *line = kgy_win_read_line(c->pipe, &c->rbuf, NULL, (DWORD)t, &len);
#else
  char *line = kgy_posix_read_line(c->fd, &c->rbuf, -1, t, &len);
#endif
  if (!line) return moonbit_make_bytes(0, 0);
  moonbit_bytes_t out = kgy_make_bytes_from_buf(line, (size_t)len);
  free(line);
  return out;
}

/* ============================================================================
 * OS CSPRNG (zero extra link flags, strictly FAIL-CLOSED — zero PRNG fallback!)
 * - Windows: BCryptGenRandom(BCRYPT_USE_SYSTEM_PREFERRED_RNG) -> SystemFunction036
 * - macOS:   arc4random_buf
 * - Linux:   getrandom(2) syscall -> /dev/urandom strict full read
 * Returns 1 on full cryptographically secure fill, 0 on failure (zeros buffer).
 * ========================================================================== */

#if defined(_WIN32)
typedef long (WINAPI *PfnBCryptGenRandom)(void *, unsigned char *, unsigned long, unsigned long);
typedef unsigned char (WINAPI *PfnSystemFunction036)(void *, unsigned long);
#endif

static int kgy_csprng_fill(unsigned char *buf, size_t count) {
  if (!buf || count == 0) return 0;
#if defined(_WIN32)
  int ok = 0;
  HMODULE h_bcrypt = LoadLibraryA("bcrypt.dll");
  if (h_bcrypt) {
    PfnBCryptGenRandom fn_rng = (PfnBCryptGenRandom)GetProcAddress(h_bcrypt, "BCryptGenRandom");
    if (fn_rng && fn_rng(NULL, buf, (unsigned long)count, 0x00000002UL) == 0) {
      ok = 1;
    }
    FreeLibrary(h_bcrypt);
  }
  if (!ok) {
    HMODULE h_adv = LoadLibraryA("advapi32.dll");
    if (h_adv) {
      PfnSystemFunction036 fn_rtl = (PfnSystemFunction036)GetProcAddress(h_adv, "SystemFunction036");
      if (fn_rtl && fn_rtl(buf, (unsigned long)count) != 0) {
        ok = 1;
      }
      FreeLibrary(h_adv);
    }
  }
  if (!ok) {
    memset(buf, 0, count);
    return 0;
  }
  return 1;
#elif defined(__APPLE__)
  arc4random_buf(buf, count);
  return 1;
#else
  size_t off = 0;
#if defined(__linux__) && defined(SYS_getrandom)
  int use_urandom = 0;
  while (off < count) {
    ssize_t r = (ssize_t)syscall(SYS_getrandom, buf + off, count - off, 0);
    if (r > 0) {
      off += (size_t)r;
    } else if (r < 0 && errno == EINTR) {
      continue;
    } else if (r < 0 && errno == ENOSYS) {
      use_urandom = 1;
      break;
    } else {
      memset(buf, 0, count);
      return 0;
    }
  }
  if (off == count) return 1;
  if (!use_urandom) {
    memset(buf, 0, count);
    return 0;
  }
#endif
  int fd = open("/dev/urandom", O_RDONLY | O_CLOEXEC);
  if (fd < 0) {
    memset(buf, 0, count);
    return 0;
  }
  while (off < count) {
    ssize_t r = read(fd, buf + off, count - off);
    if (r > 0) {
      off += (size_t)r;
    } else if (r < 0 && errno == EINTR) {
      continue;
    } else {
      break;
    }
  }
  close(fd);
  if (off < count) {
    memset(buf, 0, count);
    return 0;
  }
  return 1;
#endif
}

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_ipc_random_bytes(int32_t count) {
  if (count <= 0) return moonbit_make_bytes(0, 0);
  if (count > 4096) count = 4096;
  moonbit_bytes_t out = moonbit_make_bytes(count, 0);
  unsigned char *buf = (unsigned char *)out;
  if (!kgy_csprng_fill(buf, (size_t)count)) {
    /* Fail-closed: return empty bytes instead of predictable pseudo-random fallback. */
    return moonbit_make_bytes(0, 0);
  }
  return out;
}
