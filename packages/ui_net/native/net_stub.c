#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "moonbit.h"

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <process.h>
#include <winhttp.h>

#ifndef WINHTTP_OPTION_REDIRECT_POLICY
#define WINHTTP_OPTION_REDIRECT_POLICY 88
#endif
#ifndef WINHTTP_OPTION_REDIRECT_POLICY_ALWAYS
#define WINHTTP_OPTION_REDIRECT_POLICY_ALWAYS 2
#endif
#ifndef ERROR_WINHTTP_TIMEOUT
#define ERROR_WINHTTP_TIMEOUT 12002
#endif
#else
#include <dlfcn.h>
#include <pthread.h>
#include <unistd.h>
#endif

#define KGY_NET_WORKERS 4
#define KGY_NET_MAX_BODY (64 * 1024 * 1024)

/* ============================================================================
 * Pure-C request & completion structs (NEVER touch MoonBit heap on workers!)
 * ========================================================================== */

typedef struct KgyNetReq {
  int32_t req_id;
  char *method;
  char *url;
  char *headers;
  uint8_t *body;
  size_t body_len;
  int32_t timeout_ms;
  int32_t cancelled;
  struct KgyNetReq *next;
} KgyNetReq;

typedef struct KgyNetCompletion {
  int32_t req_id;
  int32_t status;
  uint8_t *body;
  size_t body_len;
  struct KgyNetCompletion *next;
} KgyNetCompletion;

typedef struct KgyNetPool {
#ifdef _WIN32
  CRITICAL_SECTION cs;
  CONDITION_VARIABLE cv;
#else
  pthread_mutex_t mu;
  pthread_cond_t cv;
#endif
  int32_t workers_started;
  int64_t wake_os_handle;
  KgyNetReq *req_head;
  KgyNetReq *req_tail;
  KgyNetCompletion *done_head;
  KgyNetCompletion *done_tail;
  KgyNetReq *inflight[KGY_NET_WORKERS];
} KgyNetPool;

static KgyNetPool g_net_pool;

#ifdef _WIN32
static INIT_ONCE g_pool_init_once = INIT_ONCE_STATIC_INIT;

static BOOL CALLBACK kgy_pool_init_cb(PINIT_ONCE once, PVOID param, PVOID *ctx) {
  (void)once;
  (void)param;
  (void)ctx;
  memset(&g_net_pool, 0, sizeof(g_net_pool));
  InitializeCriticalSection(&g_net_pool.cs);
  InitializeConditionVariable(&g_net_pool.cv);
  return TRUE;
}

static void kgy_pool_ensure_init(void) {
  InitOnceExecuteOnce(&g_pool_init_once, kgy_pool_init_cb, NULL, NULL);
}

static void kgy_pool_lock(void) {
  kgy_pool_ensure_init();
  EnterCriticalSection(&g_net_pool.cs);
}

static void kgy_pool_unlock(void) {
  LeaveCriticalSection(&g_net_pool.cs);
}
#else
static pthread_once_t g_pool_init_once = PTHREAD_ONCE_INIT;

static void kgy_pool_init_cb(void) {
  memset(&g_net_pool, 0, sizeof(g_net_pool));
  pthread_mutex_init(&g_net_pool.mu, NULL);
  pthread_cond_init(&g_net_pool.cv, NULL);
}

static void kgy_pool_ensure_init(void) {
  pthread_once(&g_pool_init_once, kgy_pool_init_cb);
}

static void kgy_pool_lock(void) {
  kgy_pool_ensure_init();
  pthread_mutex_lock(&g_net_pool.mu);
}

static void kgy_pool_unlock(void) {
  pthread_mutex_unlock(&g_net_pool.mu);
}
#endif

static void kgy_net_signal_wake(int64_t wake_os_handle) {
  if (wake_os_handle == 0) return;
#ifdef _WIN32
  SetEvent((HANDLE)(uintptr_t)wake_os_handle);
#else
  int fd = (int)wake_os_handle;
  uint64_t one = 1;
  ssize_t ignored = write(fd, &one, sizeof(one));
  (void)ignored;
#endif
}

static void kgy_net_req_free(KgyNetReq *req) {
  if (!req) return;
  free(req->method);
  free(req->url);
  free(req->headers);
  free(req->body);
  free(req);
}

static void kgy_net_completion_free(KgyNetCompletion *c) {
  if (!c) return;
  free(c->body);
  free(c);
}

static char *kgy_copy_moonbit_cstr(moonbit_bytes_t b) {
  int32_t len = (int32_t)Moonbit_array_length(b);
  if (len < 0) len = 0;
  char *out = (char *)malloc((size_t)len + 1);
  if (!out) return NULL;
  if (len > 0) memcpy(out, b, (size_t)len);
  out[len] = '\0';
  return out;
}

static uint8_t *kgy_dup_cstr_bytes(const char *msg, size_t *out_len) {
  size_t len = msg ? strlen(msg) : 0;
  uint8_t *buf = (uint8_t *)malloc(len > 0 ? len : 1);
  if (!buf) {
    *out_len = 0;
    return NULL;
  }
  if (len > 0) memcpy(buf, msg, len);
  *out_len = len;
  return buf;
}

/* ============================================================================
 * Platform HTTP execution backends (Pure C heap, safe on worker threads)
 * ========================================================================== */

#ifdef _WIN32

typedef HINTERNET (WINAPI *pfn_WinHttpOpen)(LPCWSTR, DWORD, LPCWSTR, LPCWSTR, DWORD);
typedef HINTERNET (WINAPI *pfn_WinHttpConnect)(HINTERNET, LPCWSTR, INTERNET_PORT, DWORD);
typedef HINTERNET (WINAPI *pfn_WinHttpOpenRequest)(HINTERNET, LPCWSTR, LPCWSTR, LPCWSTR, LPCWSTR, LPCWSTR *, DWORD);
typedef BOOL (WINAPI *pfn_WinHttpSendRequest)(HINTERNET, LPCWSTR, DWORD, LPVOID, DWORD, DWORD, DWORD_PTR);
typedef BOOL (WINAPI *pfn_WinHttpReceiveResponse)(HINTERNET, LPVOID);
typedef BOOL (WINAPI *pfn_WinHttpQueryHeaders)(HINTERNET, DWORD, LPCWSTR, LPVOID, LPDWORD, LPDWORD);
typedef BOOL (WINAPI *pfn_WinHttpQueryDataAvailable)(HINTERNET, LPDWORD);
typedef BOOL (WINAPI *pfn_WinHttpReadData)(HINTERNET, LPVOID, DWORD, LPDWORD);
typedef BOOL (WINAPI *pfn_WinHttpCloseHandle)(HINTERNET);
typedef BOOL (WINAPI *pfn_WinHttpCrackUrl)(LPCWSTR, DWORD, DWORD, LPURL_COMPONENTS);
typedef BOOL (WINAPI *pfn_WinHttpSetTimeouts)(HINTERNET, int, int, int, int);
typedef BOOL (WINAPI *pfn_WinHttpSetOption)(HINTERNET, DWORD, LPVOID, DWORD);

typedef struct KgyWinHttpApi {
  int loaded;
  HMODULE mod;
  pfn_WinHttpOpen fnOpen;
  pfn_WinHttpConnect fnConnect;
  pfn_WinHttpOpenRequest fnOpenReq;
  pfn_WinHttpSendRequest fnSend;
  pfn_WinHttpReceiveResponse fnRecv;
  pfn_WinHttpQueryHeaders fnQueryHdr;
  pfn_WinHttpQueryDataAvailable fnAvail;
  pfn_WinHttpReadData fnRead;
  pfn_WinHttpCloseHandle fnClose;
  pfn_WinHttpCrackUrl fnCrack;
  pfn_WinHttpSetTimeouts fnTimeouts;
  pfn_WinHttpSetOption fnSetOption;
} KgyWinHttpApi;

static KgyWinHttpApi g_winhttp;
static INIT_ONCE g_winhttp_once = INIT_ONCE_STATIC_INIT;

static BOOL CALLBACK kgy_winhttp_init_cb(PINIT_ONCE once, PVOID param, PVOID *ctx) {
  (void)once;
  (void)param;
  (void)ctx;
  memset(&g_winhttp, 0, sizeof(g_winhttp));
  HMODULE mod = LoadLibraryA("winhttp.dll");
  if (!mod) return TRUE;
  g_winhttp.mod = mod;
  g_winhttp.fnOpen = (pfn_WinHttpOpen)(void *)GetProcAddress(mod, "WinHttpOpen");
  g_winhttp.fnConnect = (pfn_WinHttpConnect)(void *)GetProcAddress(mod, "WinHttpConnect");
  g_winhttp.fnOpenReq = (pfn_WinHttpOpenRequest)(void *)GetProcAddress(mod, "WinHttpOpenRequest");
  g_winhttp.fnSend = (pfn_WinHttpSendRequest)(void *)GetProcAddress(mod, "WinHttpSendRequest");
  g_winhttp.fnRecv = (pfn_WinHttpReceiveResponse)(void *)GetProcAddress(mod, "WinHttpReceiveResponse");
  g_winhttp.fnQueryHdr = (pfn_WinHttpQueryHeaders)(void *)GetProcAddress(mod, "WinHttpQueryHeaders");
  g_winhttp.fnAvail = (pfn_WinHttpQueryDataAvailable)(void *)GetProcAddress(mod, "WinHttpQueryDataAvailable");
  g_winhttp.fnRead = (pfn_WinHttpReadData)(void *)GetProcAddress(mod, "WinHttpReadData");
  g_winhttp.fnClose = (pfn_WinHttpCloseHandle)(void *)GetProcAddress(mod, "WinHttpCloseHandle");
  g_winhttp.fnCrack = (pfn_WinHttpCrackUrl)(void *)GetProcAddress(mod, "WinHttpCrackUrl");
  g_winhttp.fnTimeouts = (pfn_WinHttpSetTimeouts)(void *)GetProcAddress(mod, "WinHttpSetTimeouts");
  g_winhttp.fnSetOption = (pfn_WinHttpSetOption)(void *)GetProcAddress(mod, "WinHttpSetOption");
  if (g_winhttp.fnOpen && g_winhttp.fnConnect && g_winhttp.fnOpenReq &&
      g_winhttp.fnSend && g_winhttp.fnRecv && g_winhttp.fnQueryHdr &&
      g_winhttp.fnAvail && g_winhttp.fnRead && g_winhttp.fnClose &&
      g_winhttp.fnCrack) {
    g_winhttp.loaded = 1;
  }
  return TRUE;
}

static KgyWinHttpApi *kgy_get_winhttp(void) {
  InitOnceExecuteOnce(&g_winhttp_once, kgy_winhttp_init_cb, NULL, NULL);
  return &g_winhttp;
}

static wchar_t *kgy_cstr_to_wide(const char *s) {
  if (!s) return NULL;
  int len = (int)strlen(s);
  if (len <= 0) {
    wchar_t *empty = (wchar_t *)calloc(1, sizeof(wchar_t));
    return empty;
  }
  int wlen = MultiByteToWideChar(CP_UTF8, 0, s, len, NULL, 0);
  if (wlen <= 0) return NULL;
  wchar_t *out = (wchar_t *)calloc((size_t)wlen + 1, sizeof(wchar_t));
  if (!out) return NULL;
  MultiByteToWideChar(CP_UTF8, 0, s, len, out, wlen);
  return out;
}

static void kgy_execute_http(
    const KgyNetReq *req,
    int32_t *out_status,
    uint8_t **out_body,
    size_t *out_body_len) {
  KgyWinHttpApi *api = kgy_get_winhttp();
  if (!api->loaded) {
    *out_status = -2;
    *out_body = kgy_dup_cstr_bytes("winhttp.dll unavailable", out_body_len);
    return;
  }

  wchar_t *wmethod = kgy_cstr_to_wide(req->method && req->method[0] ? req->method : "GET");
  wchar_t *wurl = kgy_cstr_to_wide(req->url ? req->url : "");
  wchar_t *wheaders = (req->headers && req->headers[0]) ? kgy_cstr_to_wide(req->headers) : NULL;
  if (!wmethod || !wurl || !wurl[0]) {
    free(wmethod);
    free(wurl);
    free(wheaders);
    *out_status = -1;
    *out_body = kgy_dup_cstr_bytes("invalid utf8 url", out_body_len);
    return;
  }

  URL_COMPONENTS uc;
  memset(&uc, 0, sizeof(uc));
  uc.dwStructSize = sizeof(uc);
  wchar_t host[512];
  wchar_t path[4096];
  wchar_t extra[4096];
  host[0] = L'\0';
  path[0] = L'\0';
  extra[0] = L'\0';
  uc.lpszHostName = host;
  uc.dwHostNameLength = 512;
  uc.lpszUrlPath = path;
  uc.dwUrlPathLength = 4096;
  uc.lpszExtraInfo = extra;
  uc.dwExtraInfoLength = 4096;

  if (!api->fnCrack(wurl, 0, 0, &uc) || host[0] == L'\0') {
    free(wmethod);
    free(wurl);
    free(wheaders);
    *out_status = -1;
    *out_body = kgy_dup_cstr_bytes("invalid url", out_body_len);
    return;
  }

  size_t path_len = uc.dwUrlPathLength;
  size_t extra_len = uc.dwExtraInfoLength;
  size_t full_cap = (path_len > 0 ? path_len : 1) + extra_len + 1;
  wchar_t *full_path = (wchar_t *)malloc(full_cap * sizeof(wchar_t));
  if (!full_path) {
    free(wmethod);
    free(wurl);
    free(wheaders);
    *out_status = -1;
    *out_body = kgy_dup_cstr_bytes("out of memory", out_body_len);
    return;
  }
  size_t pos = 0;
  if (path_len > 0) {
    memcpy(full_path, path, path_len * sizeof(wchar_t));
    pos = path_len;
  } else {
    full_path[0] = L'/';
    pos = 1;
  }
  if (extra_len > 0) {
    memcpy(full_path + pos, extra, extra_len * sizeof(wchar_t));
    pos += extra_len;
  }
  full_path[pos] = L'\0';

  HINTERNET hSession = api->fnOpen(
    L"Kaguya/0.1",
    WINHTTP_ACCESS_TYPE_DEFAULT_PROXY,
    WINHTTP_NO_PROXY_NAME,
    WINHTTP_NO_PROXY_BYPASS,
    0
  );
  if (!hSession) {
    free(full_path);
    free(wmethod);
    free(wurl);
    free(wheaders);
    *out_status = -1;
    *out_body = kgy_dup_cstr_bytes("WinHttpOpen failed", out_body_len);
    return;
  }

  if (api->fnTimeouts && req->timeout_ms > 0) {
    int t = (int)req->timeout_ms;
    api->fnTimeouts(hSession, t, t, t, t);
  }

  HINTERNET hConnect = api->fnConnect(hSession, host, uc.nPort, 0);
  DWORD flags = (uc.nScheme == INTERNET_SCHEME_HTTPS) ? WINHTTP_FLAG_SECURE : 0;
  HINTERNET hReq = hConnect
    ? api->fnOpenReq(
        hConnect,
        wmethod,
        full_path,
        NULL,
        WINHTTP_NO_REFERER,
        WINHTTP_DEFAULT_ACCEPT_TYPES,
        flags
      )
    : NULL;

  if (hReq && api->fnSetOption) {
    DWORD redirect_policy = WINHTTP_OPTION_REDIRECT_POLICY_ALWAYS;
    api->fnSetOption(
      hReq,
      WINHTTP_OPTION_REDIRECT_POLICY,
      &redirect_policy,
      sizeof(redirect_policy)
    );
  }

  LPCWSTR hdr_ptr = (wheaders && wheaders[0]) ? wheaders : WINHTTP_NO_ADDITIONAL_HEADERS;
  DWORD hdr_len = (wheaders && wheaders[0]) ? (DWORD)-1L : 0;
  LPVOID body_ptr = (req->body && req->body_len > 0) ? (LPVOID)req->body : WINHTTP_NO_REQUEST_DATA;
  DWORD body_len = (DWORD)req->body_len;

  BOOL ok = hReq &&
    api->fnSend(hReq, hdr_ptr, hdr_len, body_ptr, body_len, body_len, 0) &&
    api->fnRecv(hReq, NULL);
  DWORD last_err = ok ? 0 : GetLastError();

  int32_t status = -1;
  uint8_t *acc = NULL;
  size_t acc_len = 0;
  size_t acc_cap = 0;

  if (ok) {
    DWORD status_code = 0;
    DWORD sz = sizeof(status_code);
    if (api->fnQueryHdr(
          hReq,
          WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
          WINHTTP_HEADER_NAME_BY_INDEX,
          &status_code,
          &sz,
          WINHTTP_NO_HEADER_INDEX
        )) {
      status = (int32_t)status_code;
    }
    for (;;) {
      DWORD avail = 0;
      if (!api->fnAvail(hReq, &avail) || avail == 0) break;
      if (acc_len + avail > KGY_NET_MAX_BODY) {
        status = -1;
        break;
      }
      if (acc_len + avail > acc_cap) {
        size_t next_cap = (acc_cap == 0) ? 4096 : acc_cap * 2;
        while (next_cap < acc_len + avail) next_cap *= 2;
        uint8_t *next_buf = (uint8_t *)realloc(acc, next_cap);
        if (!next_buf) {
          status = -1;
          break;
        }
        acc = next_buf;
        acc_cap = next_cap;
      }
      DWORD got = 0;
      if (!api->fnRead(hReq, acc + acc_len, avail, &got) || got == 0) break;
      acc_len += got;
    }
  }

  if (hReq) api->fnClose(hReq);
  if (hConnect) api->fnClose(hConnect);
  api->fnClose(hSession);
  free(full_path);
  free(wmethod);
  free(wurl);
  free(wheaders);

  if (status < 0) {
    free(acc);
    if (last_err == ERROR_WINHTTP_TIMEOUT) {
      *out_status = -3;
      *out_body = kgy_dup_cstr_bytes("HTTP request timed out", out_body_len);
    } else {
      *out_status = -1;
      *out_body = kgy_dup_cstr_bytes("WinHTTP request failed", out_body_len);
    }
    return;
  }

  *out_status = status;
  *out_body = acc;
  *out_body_len = acc_len;
}

#else /* POSIX: Linux / macOS runtime dlopen(libcurl) */

typedef void CURL;
typedef int CURLcode;
struct curl_slist;

#define KGY_CURLE_OK 0
#define KGY_CURLE_OPERATION_TIMEDOUT 28
#define KGY_CURLOPT_WRITEDATA 10001
#define KGY_CURLOPT_URL 10002
#define KGY_CURLOPT_POSTFIELDS 10015
#define KGY_CURLOPT_USERAGENT 10018
#define KGY_CURLOPT_HTTPHEADER 10023
#define KGY_CURLOPT_CUSTOMREQUEST 10036
#define KGY_CURLOPT_FOLLOWLOCATION 52
#define KGY_CURLOPT_POSTFIELDSIZE 60
#define KGY_CURLOPT_MAXREDIRS 68
#define KGY_CURLOPT_NOSIGNAL 99
#define KGY_CURLOPT_TIMEOUT_MS 155
#define KGY_CURLOPT_WRITEFUNCTION 20011
#define KGY_CURLINFO_RESPONSE_CODE 0x200002

typedef CURLcode (*pfn_curl_global_init)(long);
typedef CURL *(*pfn_curl_easy_init)(void);
typedef CURLcode (*pfn_curl_easy_setopt)(CURL *, int, ...);
typedef CURLcode (*pfn_curl_easy_perform)(CURL *);
typedef CURLcode (*pfn_curl_easy_getinfo)(CURL *, int, ...);
typedef void (*pfn_curl_easy_cleanup)(CURL *);
typedef const char *(*pfn_curl_easy_strerror)(CURLcode);
typedef struct curl_slist *(*pfn_curl_slist_append)(struct curl_slist *, const char *);
typedef void (*pfn_curl_slist_free_all)(struct curl_slist *);

typedef struct KgyCurlApi {
  int loaded;
  void *handle;
  pfn_curl_global_init fnGlobalInit;
  pfn_curl_easy_init fnEasyInit;
  pfn_curl_easy_setopt fnSetopt;
  pfn_curl_easy_perform fnPerform;
  pfn_curl_easy_getinfo fnGetinfo;
  pfn_curl_easy_cleanup fnCleanup;
  pfn_curl_easy_strerror fnStrerror;
  pfn_curl_slist_append fnSlistAppend;
  pfn_curl_slist_free_all fnSlistFree;
} KgyCurlApi;

static KgyCurlApi g_curl;
static pthread_once_t g_curl_once = PTHREAD_ONCE_INIT;

static void kgy_curl_init_cb(void) {
  memset(&g_curl, 0, sizeof(g_curl));
  void *h = NULL;
#ifdef __APPLE__
  h = dlopen("libcurl.dylib", RTLD_LAZY);
  if (!h) h = dlopen("/usr/lib/libcurl.dylib", RTLD_LAZY);
#else
  h = dlopen("libcurl.so.4", RTLD_LAZY);
  if (!h) h = dlopen("libcurl.so", RTLD_LAZY);
#endif
  if (!h) return;
  g_curl.handle = h;
  g_curl.fnGlobalInit = (pfn_curl_global_init)dlsym(h, "curl_global_init");
  g_curl.fnEasyInit = (pfn_curl_easy_init)dlsym(h, "curl_easy_init");
  g_curl.fnSetopt = (pfn_curl_easy_setopt)dlsym(h, "curl_easy_setopt");
  g_curl.fnPerform = (pfn_curl_easy_perform)dlsym(h, "curl_easy_perform");
  g_curl.fnGetinfo = (pfn_curl_easy_getinfo)dlsym(h, "curl_easy_getinfo");
  g_curl.fnCleanup = (pfn_curl_easy_cleanup)dlsym(h, "curl_easy_cleanup");
  g_curl.fnStrerror = (pfn_curl_easy_strerror)dlsym(h, "curl_easy_strerror");
  g_curl.fnSlistAppend = (pfn_curl_slist_append)dlsym(h, "curl_slist_append");
  g_curl.fnSlistFree = (pfn_curl_slist_free_all)dlsym(h, "curl_slist_free_all");
  if (g_curl.fnEasyInit && g_curl.fnSetopt && g_curl.fnPerform &&
      g_curl.fnGetinfo && g_curl.fnCleanup) {
    if (g_curl.fnGlobalInit) {
      g_curl.fnGlobalInit(3L); /* CURL_GLOBAL_DEFAULT */
    }
    g_curl.loaded = 1;
  }
}

static KgyCurlApi *kgy_get_curl(void) {
  pthread_once(&g_curl_once, kgy_curl_init_cb);
  return &g_curl;
}

typedef struct KgyCurlBuf {
  uint8_t *data;
  size_t len;
  size_t cap;
  int overflow;
} KgyCurlBuf;

static size_t kgy_curl_write_cb(void *ptr, size_t size, size_t nmemb, void *userdata) {
  KgyCurlBuf *buf = (KgyCurlBuf *)userdata;
  size_t total = size * nmemb;
  if (total == 0) return 0;
  if (buf->len + total > KGY_NET_MAX_BODY) {
    buf->overflow = 1;
    return 0;
  }
  if (buf->len + total > buf->cap) {
    size_t next_cap = (buf->cap == 0) ? 4096 : buf->cap * 2;
    while (next_cap < buf->len + total) next_cap *= 2;
    uint8_t *next = (uint8_t *)realloc(buf->data, next_cap);
    if (!next) {
      buf->overflow = 1;
      return 0;
    }
    buf->data = next;
    buf->cap = next_cap;
  }
  memcpy(buf->data + buf->len, ptr, total);
  buf->len += total;
  return total;
}

static void kgy_execute_http(
    const KgyNetReq *req,
    int32_t *out_status,
    uint8_t **out_body,
    size_t *out_body_len) {
  KgyCurlApi *api = kgy_get_curl();
  if (!api->loaded) {
    *out_status = -2;
    *out_body = kgy_dup_cstr_bytes("libcurl unavailable", out_body_len);
    return;
  }

  CURL *curl = api->fnEasyInit();
  if (!curl) {
    *out_status = -1;
    *out_body = kgy_dup_cstr_bytes("curl_easy_init failed", out_body_len);
    return;
  }

  KgyCurlBuf acc;
  memset(&acc, 0, sizeof(acc));

  api->fnSetopt(curl, KGY_CURLOPT_URL, req->url ? req->url : "");
  api->fnSetopt(curl, KGY_CURLOPT_USERAGENT, "Kaguya/0.1");
  api->fnSetopt(curl, KGY_CURLOPT_FOLLOWLOCATION, 1L);
  api->fnSetopt(curl, KGY_CURLOPT_MAXREDIRS, 10L);
  api->fnSetopt(curl, KGY_CURLOPT_NOSIGNAL, 1L);
  api->fnSetopt(curl, KGY_CURLOPT_WRITEFUNCTION, kgy_curl_write_cb);
  api->fnSetopt(curl, KGY_CURLOPT_WRITEDATA, &acc);
  if (req->timeout_ms > 0) {
    api->fnSetopt(curl, KGY_CURLOPT_TIMEOUT_MS, (long)req->timeout_ms);
  }
  if (req->method && req->method[0] && strcmp(req->method, "GET") != 0) {
    api->fnSetopt(curl, KGY_CURLOPT_CUSTOMREQUEST, req->method);
  }
  if (req->body && req->body_len > 0) {
    api->fnSetopt(curl, KGY_CURLOPT_POSTFIELDS, (const char *)req->body);
    api->fnSetopt(curl, KGY_CURLOPT_POSTFIELDSIZE, (long)req->body_len);
  }

  struct curl_slist *hdr_list = NULL;
  if (req->headers && req->headers[0] && api->fnSlistAppend) {
    const char *p = req->headers;
    while (*p) {
      const char *eol = p;
      while (*eol && *eol != '\r' && *eol != '\n') eol++;
      size_t line_len = (size_t)(eol - p);
      if (line_len > 0) {
        char *line = (char *)malloc(line_len + 1);
        if (line) {
          memcpy(line, p, line_len);
          line[line_len] = '\0';
          hdr_list = api->fnSlistAppend(hdr_list, line);
          free(line);
        }
      }
      p = eol;
      while (*p == '\r' || *p == '\n') p++;
    }
    if (hdr_list) {
      api->fnSetopt(curl, KGY_CURLOPT_HTTPHEADER, hdr_list);
    }
  }

  CURLcode rc = api->fnPerform(curl);
  long resp_code = 0;
  if (rc == KGY_CURLE_OK && !acc.overflow) {
    api->fnGetinfo(curl, KGY_CURLINFO_RESPONSE_CODE, &resp_code);
  }

  if (hdr_list && api->fnSlistFree) {
    api->fnSlistFree(hdr_list);
  }
  api->fnCleanup(curl);

  if (rc != KGY_CURLE_OK || acc.overflow) {
    free(acc.data);
    if (rc == KGY_CURLE_OPERATION_TIMEDOUT) {
      *out_status = -3;
      *out_body = kgy_dup_cstr_bytes("HTTP request timed out", out_body_len);
    } else {
      const char *err = api->fnStrerror ? api->fnStrerror(rc) : "libcurl request failed";
      *out_status = -1;
      *out_body = kgy_dup_cstr_bytes(err, out_body_len);
    }
    return;
  }

  *out_status = (int32_t)resp_code;
  *out_body = acc.data;
  *out_body_len = acc.len;
}

#endif

/* ============================================================================
 * Bounded C Worker Thread Pool (4 workers, lazy-started)
 * ========================================================================== */

static void kgy_worker_loop(int worker_idx) {
  for (;;) {
    kgy_pool_lock();
    while (!g_net_pool.req_head) {
#ifdef _WIN32
      SleepConditionVariableCS(&g_net_pool.cv, &g_net_pool.cs, INFINITE);
#else
      pthread_cond_wait(&g_net_pool.cv, &g_net_pool.mu);
#endif
    }
    KgyNetReq *req = g_net_pool.req_head;
    g_net_pool.req_head = req->next;
    if (!g_net_pool.req_head) {
      g_net_pool.req_tail = NULL;
    }
    req->next = NULL;

    if (req->cancelled) {
      kgy_pool_unlock();
      kgy_net_req_free(req);
      continue;
    }
    g_net_pool.inflight[worker_idx] = req;
    kgy_pool_unlock();

    int32_t status = -1;
    uint8_t *body = NULL;
    size_t body_len = 0;
    kgy_execute_http(req, &status, &body, &body_len);

    kgy_pool_lock();
    g_net_pool.inflight[worker_idx] = NULL;
    int32_t was_cancelled = req->cancelled;
    int32_t req_id = req->req_id;
    int64_t wake_h = g_net_pool.wake_os_handle;
    if (!was_cancelled) {
      KgyNetCompletion *comp = (KgyNetCompletion *)calloc(1, sizeof(KgyNetCompletion));
      if (comp) {
        comp->req_id = req_id;
        comp->status = status;
        comp->body = body;
        comp->body_len = body_len;
        if (g_net_pool.done_tail) {
          g_net_pool.done_tail->next = comp;
          g_net_pool.done_tail = comp;
        } else {
          g_net_pool.done_head = g_net_pool.done_tail = comp;
        }
        body = NULL;
      }
    }
    kgy_pool_unlock();

    free(body);
    kgy_net_req_free(req);

    if (!was_cancelled) {
      kgy_net_signal_wake(wake_h);
    }
  }
}

#ifdef _WIN32
static unsigned __stdcall kgy_win_worker_entry(void *arg) {
  int idx = (int)(intptr_t)arg;
  kgy_worker_loop(idx);
  return 0;
}
#else
static void *kgy_posix_worker_entry(void *arg) {
  int idx = (int)(intptr_t)arg;
  kgy_worker_loop(idx);
  return NULL;
}
#endif

static int kgy_pool_ensure_workers_locked(void) {
  if (g_net_pool.workers_started) return 1;
  int started = 0;
  for (int i = 0; i < KGY_NET_WORKERS; i++) {
#ifdef _WIN32
    uintptr_t th = _beginthreadex(
      NULL,
      0,
      kgy_win_worker_entry,
      (void *)(intptr_t)i,
      0,
      NULL
    );
    if (th != 0) {
      CloseHandle((HANDLE)th);
      started++;
    }
#else
    pthread_t th;
    if (pthread_create(&th, NULL, kgy_posix_worker_entry, (void *)(intptr_t)i) == 0) {
      pthread_detach(th);
      started++;
    }
#endif
  }
  if (started > 0) {
    g_net_pool.workers_started = 1;
    return 1;
  }
  return 0;
}

/* ============================================================================
 * MoonBit FFI exports (MAIN THREAD ONLY for MoonBit heap allocations!)
 * ========================================================================== */

MOONBIT_FFI_EXPORT void kaguya_net_set_wake_handle(int64_t wake_os_handle) {
  kgy_pool_lock();
  g_net_pool.wake_os_handle = wake_os_handle;
  kgy_pool_unlock();
}

MOONBIT_FFI_EXPORT int32_t kaguya_net_http_start(
    int32_t req_id,
    moonbit_bytes_t method_utf8,
    moonbit_bytes_t url_utf8,
    moonbit_bytes_t headers_utf8,
    moonbit_bytes_t body_bytes,
    int32_t timeout_ms) {
  KgyNetReq *req = (KgyNetReq *)calloc(1, sizeof(KgyNetReq));
  if (!req) return 0;

  req->req_id = req_id;
  req->method = kgy_copy_moonbit_cstr(method_utf8);
  req->url = kgy_copy_moonbit_cstr(url_utf8);
  req->headers = kgy_copy_moonbit_cstr(headers_utf8);
  req->timeout_ms = timeout_ms;

  int32_t blen = (int32_t)Moonbit_array_length(body_bytes);
  if (blen > 0) {
    req->body = (uint8_t *)malloc((size_t)blen);
    if (!req->body) {
      kgy_net_req_free(req);
      return 0;
    }
    memcpy(req->body, body_bytes, (size_t)blen);
    req->body_len = (size_t)blen;
  }

  if (!req->method || !req->url || !req->headers) {
    kgy_net_req_free(req);
    return 0;
  }

  kgy_pool_lock();
  if (!kgy_pool_ensure_workers_locked()) {
    kgy_pool_unlock();
    kgy_net_req_free(req);
    return 0;
  }
  if (g_net_pool.req_tail) {
    g_net_pool.req_tail->next = req;
    g_net_pool.req_tail = req;
  } else {
    g_net_pool.req_head = g_net_pool.req_tail = req;
  }
#ifdef _WIN32
  WakeConditionVariable(&g_net_pool.cv);
#else
  pthread_cond_signal(&g_net_pool.cv);
#endif
  kgy_pool_unlock();
  return 1;
}

MOONBIT_FFI_EXPORT void kaguya_net_http_cancel(int32_t req_id) {
  kgy_pool_lock();
  for (KgyNetReq *p = g_net_pool.req_head; p; p = p->next) {
    if (p->req_id == req_id) {
      p->cancelled = 1;
    }
  }
  for (int i = 0; i < KGY_NET_WORKERS; i++) {
    if (g_net_pool.inflight[i] && g_net_pool.inflight[i]->req_id == req_id) {
      g_net_pool.inflight[i]->cancelled = 1;
    }
  }
  KgyNetCompletion **pp = &g_net_pool.done_head;
  KgyNetCompletion *prev = NULL;
  while (*pp) {
    if ((*pp)->req_id == req_id) {
      KgyNetCompletion *dead = *pp;
      *pp = dead->next;
      if (g_net_pool.done_tail == dead) {
        g_net_pool.done_tail = prev;
      }
      kgy_net_completion_free(dead);
    } else {
      prev = *pp;
      pp = &(*pp)->next;
    }
  }
  kgy_pool_unlock();
}

MOONBIT_FFI_EXPORT moonbit_bytes_t kaguya_net_poll_completion(void) {
  kgy_pool_lock();
  KgyNetCompletion *comp = g_net_pool.done_head;
  if (comp) {
    g_net_pool.done_head = comp->next;
    if (!g_net_pool.done_head) {
      g_net_pool.done_tail = NULL;
    }
  }
  kgy_pool_unlock();

  if (!comp) {
    return moonbit_make_bytes(0, 0);
  }

  size_t total = 8 + comp->body_len;
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)total, 0);
  out[0] = (uint8_t)(comp->req_id & 0xFF);
  out[1] = (uint8_t)((comp->req_id >> 8) & 0xFF);
  out[2] = (uint8_t)((comp->req_id >> 16) & 0xFF);
  out[3] = (uint8_t)((comp->req_id >> 24) & 0xFF);
  out[4] = (uint8_t)(comp->status & 0xFF);
  out[5] = (uint8_t)((comp->status >> 8) & 0xFF);
  out[6] = (uint8_t)((comp->status >> 16) & 0xFF);
  out[7] = (uint8_t)((comp->status >> 24) & 0xFF);
  if (comp->body && comp->body_len > 0) {
    memcpy(out + 8, comp->body, comp->body_len);
  }
  kgy_net_completion_free(comp);
  return out;
}

MOONBIT_FFI_EXPORT int32_t kaguya_net_is_available(void) {
#ifdef _WIN32
  return kgy_get_winhttp()->loaded ? 1 : 0;
#else
  return kgy_get_curl()->loaded ? 1 : 0;
#endif
}
