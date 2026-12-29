#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#if defined(_WIN32)
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <direct.h>
#else
#include <errno.h>
#include <dirent.h>
#include <fcntl.h>
#include <limits.h>
#include <pthread.h>
#include <unistd.h>
#include <poll.h>
#include <sys/wait.h>
#if defined(__linux__)
#include <sys/inotify.h>
#elif defined(__APPLE__)
#include <sys/event.h>
#endif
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

MOONBIT_FFI_EXPORT
moonbit_bytes_t kaguya_list_dir_entries(moonbit_bytes_t dir_bytes) {
  int32_t dlen = Moonbit_array_length(dir_bytes);
  if (dlen <= 0) return moonbit_make_bytes(0, 0);
  char *dir = (char *)malloc((size_t)dlen + 1);
  if (!dir) return moonbit_make_bytes(0, 0);
  memcpy(dir, dir_bytes, (size_t)dlen);
  dir[dlen] = '\0';

  size_t cap = 1024;
  size_t used = 0;
  char *out = (char *)malloc(cap);
  if (!out) { free(dir); return moonbit_make_bytes(0, 0); }

#if defined(_WIN32)
  char *pat = (char *)malloc((size_t)dlen + 4);
  if (pat) {
    memcpy(pat, dir, (size_t)dlen);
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
  moonbit_bytes_t res = moonbit_make_bytes((int32_t)used, 0);
  if (used > 0) memcpy(res, out, used);
  free(out);
  return res;
}

/*
 * OS-native background file watcher (ReadDirectoryChangesW on Windows, inotify on Linux, kqueue on macOS)
 * that signals the host window's OS wake handle (SetEvent / eventfd / self-pipe) with zero polling CPU.
 */
typedef struct {
  char dir_path[4096];
  int64_t wake_handle;
  volatile int32_t stop_flag;
  volatile int32_t changed_flag;
#if defined(_WIN32)
  HANDLE thread;
  HANDLE dir_handle;
  HANDLE stop_event;
#else
  pthread_t thread;
  int inotify_fd;
  int stop_pipe[2];
  int started;
#endif
} KgyFileWatcher;

#if defined(_WIN32) || defined(__linux__) || defined(__APPLE__)
static void kgy_watcher_signal_wake(int64_t wake_handle) {
  if (wake_handle == 0) return;
#if defined(_WIN32)
  SetEvent((HANDLE)(uintptr_t)wake_handle);
#elif defined(__linux__)
  if (wake_handle >= 0) {
    uint64_t one = 1;
    ssize_t ignored = write((int)wake_handle, &one, sizeof(one));
    (void)ignored;
  }
#elif defined(__APPLE__)
  if (wake_handle >= 0) {
    uint8_t b = 1;
    ssize_t ignored = write((int)wake_handle, &b, 1);
    (void)ignored;
  }
#endif
}
#endif

#if defined(_WIN32)
static DWORD WINAPI kgy_watcher_win_thread(LPVOID param) {
  KgyFileWatcher *w = (KgyFileWatcher *)param;
  int wlen = MultiByteToWideChar(CP_UTF8, 0, w->dir_path, -1, NULL, 0);
  if (wlen <= 0) return 0;
  wchar_t *wdir = (wchar_t *)malloc((size_t)wlen * sizeof(wchar_t));
  if (!wdir) return 0;
  MultiByteToWideChar(CP_UTF8, 0, w->dir_path, -1, wdir, wlen);
  HANDLE hdir = CreateFileW(
    wdir,
    FILE_LIST_DIRECTORY,
    FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
    NULL,
    OPEN_EXISTING,
    FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OVERLAPPED,
    NULL
  );
  free(wdir);
  if (hdir == INVALID_HANDLE_VALUE) return 0;
  w->dir_handle = hdir;

  OVERLAPPED ov;
  memset(&ov, 0, sizeof(ov));
  ov.hEvent = CreateEventW(NULL, TRUE, FALSE, NULL);
  uint8_t buf[4096];
  HANDLE waits[2] = { ov.hEvent, w->stop_event };

  while (!w->stop_flag) {
    ResetEvent(ov.hEvent);
    DWORD bytes = 0;
    BOOL ok = ReadDirectoryChangesW(
      hdir,
      buf,
      sizeof(buf),
      FALSE,
      FILE_NOTIFY_CHANGE_LAST_WRITE | FILE_NOTIFY_CHANGE_FILE_NAME | FILE_NOTIFY_CHANGE_SIZE,
      &bytes,
      &ov,
      NULL
    );
    if (!ok) break;
    DWORD wr = WaitForMultipleObjects(2, waits, FALSE, INFINITE);
    if (wr == WAIT_OBJECT_0) {
      DWORD transferred = 0;
      if (GetOverlappedResult(hdir, &ov, &transferred, FALSE) && transferred > 0) {
        InterlockedExchange(&w->changed_flag, 1);
        kgy_watcher_signal_wake(w->wake_handle);
      }
    } else {
      CancelIo(hdir);
      break;
    }
  }
  CloseHandle(ov.hEvent);
  CloseHandle(hdir);
  w->dir_handle = NULL;
  return 0;
}
#elif defined(__linux__)
static void *kgy_watcher_linux_thread(void *param) {
  KgyFileWatcher *w = (KgyFileWatcher *)param;
  int ifd = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
  if (ifd < 0) return NULL;
  w->inotify_fd = ifd;
  int wd = inotify_add_watch(
    ifd, w->dir_path, IN_CLOSE_WRITE | IN_MODIFY | IN_MOVED_TO | IN_CREATE
  );
  if (wd < 0) {
    close(ifd);
    w->inotify_fd = -1;
    return NULL;
  }
  struct pollfd pfds[2];
  pfds[0].fd = ifd;
  pfds[0].events = POLLIN;
  pfds[1].fd = w->stop_pipe[0];
  pfds[1].events = POLLIN;
  uint8_t buf[4096];
  while (!w->stop_flag) {
    pfds[0].revents = 0;
    pfds[1].revents = 0;
    int pr = poll(pfds, 2, -1);
    if (pr <= 0) continue;
    if (pfds[1].revents & POLLIN) break;
    if (pfds[0].revents & POLLIN) {
      ssize_t n = read(ifd, buf, sizeof(buf));
      if (n > 0) {
        __sync_lock_test_and_set(&w->changed_flag, 1);
        kgy_watcher_signal_wake(w->wake_handle);
      }
    }
  }
  inotify_rm_watch(ifd, wd);
  close(ifd);
  w->inotify_fd = -1;
  return NULL;
}
#elif defined(__APPLE__)
static void *kgy_watcher_macos_thread(void *param) {
  KgyFileWatcher *w = (KgyFileWatcher *)param;
  int dir_fd = open(w->dir_path, O_EVTONLY);
  if (dir_fd < 0) return NULL;
  int kq = kqueue();
  if (kq < 0) {
    close(dir_fd);
    return NULL;
  }
  w->inotify_fd = kq;
  struct kevent changes[2];
  EV_SET(
    &changes[0],
    (uintptr_t)dir_fd,
    EVFILT_VNODE,
    EV_ADD | EV_CLEAR,
    NOTE_WRITE | NOTE_RENAME | NOTE_ATTRIB | NOTE_EXTEND | NOTE_DELETE,
    0,
    NULL
  );
  EV_SET(
    &changes[1],
    (uintptr_t)w->stop_pipe[0],
    EVFILT_READ,
    EV_ADD | EV_CLEAR,
    0,
    0,
    NULL
  );
  if (kevent(kq, changes, 2, NULL, 0, NULL) < 0) {
    close(kq);
    close(dir_fd);
    w->inotify_fd = -1;
    return NULL;
  }
  struct kevent events[2];
  while (!w->stop_flag) {
    int nev = kevent(kq, NULL, 0, events, 2, NULL);
    if (nev <= 0) {
      if (nev < 0 && errno == EINTR) continue;
      break;
    }
    int should_stop = 0;
    for (int i = 0; i < nev; i++) {
      if ((int)events[i].ident == w->stop_pipe[0]) {
        should_stop = 1;
      } else if (events[i].filter == EVFILT_VNODE) {
        __sync_lock_test_and_set(&w->changed_flag, 1);
        kgy_watcher_signal_wake(w->wake_handle);
      }
    }
    if (should_stop) break;
  }
  close(kq);
  close(dir_fd);
  w->inotify_fd = -1;
  return NULL;
}
#endif

static void kgy_extract_parent_dir(const char *path, char *out_dir, size_t cap) {
  size_t len = strlen(path);
  if (len >= cap) len = cap - 1;
  memcpy(out_dir, path, len);
  out_dir[len] = '\0';
  for (int i = (int)len - 1; i >= 0; i--) {
    if (out_dir[i] == '/' || out_dir[i] == '\\') {
      if (i == 0) {
        out_dir[1] = '\0';
      } else if (i == 2 && out_dir[1] == ':') {
        out_dir[3] = '\0';
      } else {
        out_dir[i] = '\0';
      }
      return;
    }
  }
  out_dir[0] = '.';
  out_dir[1] = '\0';
}

MOONBIT_FFI_EXPORT
int64_t kaguya_watcher_start(moonbit_bytes_t path_bytes, int64_t wake_handle) {
  int32_t plen = Moonbit_array_length(path_bytes);
  if (plen <= 0) return 0;
  KgyFileWatcher *w = (KgyFileWatcher *)calloc(1, sizeof(KgyFileWatcher));
  if (!w) return 0;
  char *raw = (char *)malloc((size_t)plen + 1);
  if (!raw) {
    free(w);
    return 0;
  }
  memcpy(raw, path_bytes, (size_t)plen);
  raw[plen] = '\0';
  kgy_extract_parent_dir(raw, w->dir_path, sizeof(w->dir_path));
  free(raw);
  w->wake_handle = wake_handle;
#if defined(_WIN32)
  w->stop_event = CreateEventW(NULL, TRUE, FALSE, NULL);
  w->thread = CreateThread(NULL, 0, kgy_watcher_win_thread, w, 0, NULL);
  if (!w->thread) {
    if (w->stop_event) CloseHandle(w->stop_event);
    free(w);
    return 0;
  }
#elif defined(__linux__) || defined(__APPLE__)
  w->inotify_fd = -1;
  w->stop_pipe[0] = -1;
  w->stop_pipe[1] = -1;
  if (pipe(w->stop_pipe) != 0) {
    free(w);
    return 0;
  }
#if defined(__linux__)
  if (pthread_create(&w->thread, NULL, kgy_watcher_linux_thread, w) != 0) {
#else
  if (pthread_create(&w->thread, NULL, kgy_watcher_macos_thread, w) != 0) {
#endif
    close(w->stop_pipe[0]);
    close(w->stop_pipe[1]);
    free(w);
    return 0;
  }
  w->started = 1;
#else
  free(w);
  return 0;
#endif
  return (int64_t)(uintptr_t)w;
}

MOONBIT_FFI_EXPORT
int32_t kaguya_watcher_take_changed(int64_t handle) {
  if (handle == 0) return 0;
  KgyFileWatcher *w = (KgyFileWatcher *)(uintptr_t)handle;
#if defined(_WIN32)
  return (int32_t)InterlockedExchange(&w->changed_flag, 0);
#elif defined(__linux__) || defined(__APPLE__)
  return (int32_t)__sync_lock_test_and_set(&w->changed_flag, 0);
#else
  int32_t prev = w->changed_flag;
  w->changed_flag = 0;
  return prev;
#endif
}

MOONBIT_FFI_EXPORT
void kaguya_watcher_stop(int64_t handle) {
  if (handle == 0) return;
  KgyFileWatcher *w = (KgyFileWatcher *)(uintptr_t)handle;
  w->stop_flag = 1;
#if defined(_WIN32)
  if (w->stop_event) SetEvent(w->stop_event);
  if (w->thread) {
    WaitForSingleObject(w->thread, 1000);
    CloseHandle(w->thread);
  }
  if (w->stop_event) CloseHandle(w->stop_event);
#elif defined(__linux__) || defined(__APPLE__)
  if (w->stop_pipe[1] >= 0) {
    uint8_t b = 1;
    ssize_t ignored = write(w->stop_pipe[1], &b, 1);
    (void)ignored;
  }
  if (w->started) {
    pthread_join(w->thread, NULL);
  }
  if (w->stop_pipe[0] >= 0) close(w->stop_pipe[0]);
  if (w->stop_pipe[1] >= 0) close(w->stop_pipe[1]);
#endif
  free(w);
}
