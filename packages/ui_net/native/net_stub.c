#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "moonbit.h"

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <winhttp.h>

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

static wchar_t *kgy_utf8_to_wide(const char *s, int len) {
  int wlen = MultiByteToWideChar(CP_UTF8, 0, s, len, NULL, 0);
  if (wlen <= 0) return NULL;
  wchar_t *out = (wchar_t *)calloc((size_t)wlen + 1, sizeof(wchar_t));
  if (!out) return NULL;
  MultiByteToWideChar(CP_UTF8, 0, s, len, out, wlen);
  return out;
}
#endif

static moonbit_bytes_t kgy_make_resp_packet(int32_t status, const uint8_t *body, size_t body_len) {
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)(4 + body_len), 0);
  out[0] = (uint8_t)(status & 0xFF);
  out[1] = (uint8_t)((status >> 8) & 0xFF);
  out[2] = (uint8_t)((status >> 16) & 0xFF);
  out[3] = (uint8_t)((status >> 24) & 0xFF);
  if (body && body_len > 0) {
    memcpy(out + 4, body, body_len);
  }
  return out;
}

MOONBIT_FFI_EXPORT moonbit_bytes_t kaguya_net_http_request(
    moonbit_bytes_t method_utf8,
    moonbit_bytes_t url_utf8,
    moonbit_bytes_t headers_utf8,
    moonbit_bytes_t body,
    int32_t timeout_ms) {
  (void)headers_utf8;
  (void)timeout_ms;
#ifdef _WIN32
  HMODULE mod = LoadLibraryA("winhttp.dll");
  if (!mod) {
    const char *msg = "winhttp.dll unavailable";
    return kgy_make_resp_packet(-1, (const uint8_t *)msg, strlen(msg));
  }
  pfn_WinHttpOpen fnOpen = (pfn_WinHttpOpen)(void *)GetProcAddress(mod, "WinHttpOpen");
  pfn_WinHttpConnect fnConnect = (pfn_WinHttpConnect)(void *)GetProcAddress(mod, "WinHttpConnect");
  pfn_WinHttpOpenRequest fnOpenReq = (pfn_WinHttpOpenRequest)(void *)GetProcAddress(mod, "WinHttpOpenRequest");
  pfn_WinHttpSendRequest fnSend = (pfn_WinHttpSendRequest)(void *)GetProcAddress(mod, "WinHttpSendRequest");
  pfn_WinHttpReceiveResponse fnRecv = (pfn_WinHttpReceiveResponse)(void *)GetProcAddress(mod, "WinHttpReceiveResponse");
  pfn_WinHttpQueryHeaders fnQueryHdr = (pfn_WinHttpQueryHeaders)(void *)GetProcAddress(mod, "WinHttpQueryHeaders");
  pfn_WinHttpQueryDataAvailable fnAvail = (pfn_WinHttpQueryDataAvailable)(void *)GetProcAddress(mod, "WinHttpQueryDataAvailable");
  pfn_WinHttpReadData fnRead = (pfn_WinHttpReadData)(void *)GetProcAddress(mod, "WinHttpReadData");
  pfn_WinHttpCloseHandle fnClose = (pfn_WinHttpCloseHandle)(void *)GetProcAddress(mod, "WinHttpCloseHandle");
  pfn_WinHttpCrackUrl fnCrack = (pfn_WinHttpCrackUrl)(void *)GetProcAddress(mod, "WinHttpCrackUrl");
  pfn_WinHttpSetTimeouts fnTimeouts = (pfn_WinHttpSetTimeouts)(void *)GetProcAddress(mod, "WinHttpSetTimeouts");
  if (!fnOpen || !fnConnect || !fnOpenReq || !fnSend || !fnRecv || !fnQueryHdr ||
      !fnAvail || !fnRead || !fnClose || !fnCrack) {
    FreeLibrary(mod);
    const char *msg = "winhttp symbols missing";
    return kgy_make_resp_packet(-1, (const uint8_t *)msg, strlen(msg));
  }

  wchar_t *wmethod = kgy_utf8_to_wide((const char *)method_utf8, (int)Moonbit_array_length(method_utf8));
  wchar_t *wurl = kgy_utf8_to_wide((const char *)url_utf8, (int)Moonbit_array_length(url_utf8));
  if (!wmethod || !wurl) {
    free(wmethod);
    free(wurl);
    FreeLibrary(mod);
    const char *msg = "invalid utf8 url";
    return kgy_make_resp_packet(-1, (const uint8_t *)msg, strlen(msg));
  }

  URL_COMPONENTS uc;
  memset(&uc, 0, sizeof(uc));
  uc.dwStructSize = sizeof(uc);
  wchar_t host[256];
  wchar_t path[2048];
  uc.lpszHostName = host;
  uc.dwHostNameLength = 256;
  uc.lpszUrlPath = path;
  uc.dwUrlPathLength = 2048;

  if (!fnCrack(wurl, 0, 0, &uc)) {
    free(wmethod);
    free(wurl);
    FreeLibrary(mod);
    const char *msg = "invalid url";
    return kgy_make_resp_packet(-1, (const uint8_t *)msg, strlen(msg));
  }

  HINTERNET hSession = fnOpen(L"Kaguya/0.1", WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
  if (!hSession) {
    free(wmethod);
    free(wurl);
    FreeLibrary(mod);
    const char *msg = "WinHttpOpen failed";
    return kgy_make_resp_packet(-1, (const uint8_t *)msg, strlen(msg));
  }
  if (fnTimeouts && timeout_ms > 0) {
    fnTimeouts(hSession, timeout_ms, timeout_ms, timeout_ms, timeout_ms);
  }
  HINTERNET hConnect = fnConnect(hSession, host, uc.nPort, 0);
  DWORD flags = (uc.nScheme == INTERNET_SCHEME_HTTPS) ? WINHTTP_FLAG_SECURE : 0;
  HINTERNET hReq = hConnect ? fnOpenReq(hConnect, wmethod, path[0] ? path : L"/", NULL, WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES, flags) : NULL;

  int32_t body_len = (int32_t)Moonbit_array_length(body);
  BOOL ok = hReq && fnSend(hReq, WINHTTP_NO_ADDITIONAL_HEADERS, 0, body_len > 0 ? (LPVOID)body : WINHTTP_NO_REQUEST_DATA, (DWORD)body_len, (DWORD)body_len, 0) && fnRecv(hReq, NULL);

  int32_t status = -1;
  uint8_t *acc = NULL;
  size_t acc_len = 0;
  size_t acc_cap = 0;

  if (ok) {
    DWORD status_code = 0;
    DWORD sz = sizeof(status_code);
    if (fnQueryHdr(hReq, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, WINHTTP_HEADER_NAME_BY_INDEX, &status_code, &sz, WINHTTP_NO_HEADER_INDEX)) {
      status = (int32_t)status_code;
    }
    for (;;) {
      DWORD avail = 0;
      if (!fnAvail(hReq, &avail) || avail == 0) break;
      if (acc_len + avail > acc_cap) {
        size_t next_cap = (acc_cap == 0) ? 4096 : acc_cap * 2;
        while (next_cap < acc_len + avail) next_cap *= 2;
        uint8_t *next_buf = (uint8_t *)realloc(acc, next_cap);
        if (!next_buf) break;
        acc = next_buf;
        acc_cap = next_cap;
      }
      DWORD read = 0;
      if (!fnRead(hReq, acc + acc_len, avail, &read) || read == 0) break;
      acc_len += read;
    }
  }

  if (hReq) fnClose(hReq);
  if (hConnect) fnClose(hConnect);
  fnClose(hSession);
  free(wmethod);
  free(wurl);
  FreeLibrary(mod);

  if (status < 0) {
    free(acc);
    const char *msg = "WinHTTP request failed";
    return kgy_make_resp_packet(-1, (const uint8_t *)msg, strlen(msg));
  }
  moonbit_bytes_t res = kgy_make_resp_packet(status, acc, acc_len);
  free(acc);
  return res;
#else
  (void)method_utf8;
  (void)url_utf8;
  (void)body;
  const char *msg = "native HTTP transport requires platform runtime";
  return kgy_make_resp_packet(-2, (const uint8_t *)msg, strlen(msg));
#endif
}

MOONBIT_FFI_EXPORT int32_t kaguya_net_is_available(void) {
#ifdef _WIN32
  HMODULE mod = LoadLibraryA("winhttp.dll");
  if (!mod) return 0;
  FreeLibrary(mod);
  return 1;
#else
  return 0;
#endif
}
