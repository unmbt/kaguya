///|
type RawIpcServer

///|
type RawIpcClient

///|
extern "c" fn c_platform_kind() -> Int32 = "kaguya_ipc_platform_kind"

///|
extern "c" fn c_getpid() -> Int32 = "kaguya_ipc_getpid"

///|
extern "c" fn c_is_pid_alive(pid : Int32) -> Int32 = "kaguya_ipc_is_pid_alive"

///|
extern "c" fn c_now_ms() -> Int64 = "kaguya_ipc_now_ms"

///|
extern "c" fn c_random_bytes(count : Int32) -> Bytes = "kaguya_ipc_random_bytes"

///|
extern "c" fn c_getcwd() -> Bytes = "kaguya_ipc_getcwd"

///|
#borrow(name)
extern "c" fn c_getenv(name : Bytes) -> Bytes = "kaguya_ipc_getenv"

///|
#borrow(path)
extern "c" fn c_ensure_dir_private(path : Bytes) -> Int32 = "kaguya_ipc_ensure_dir_private"

///|
#borrow(path, data)
extern "c" fn c_write_file_private(path : Bytes, data : Bytes) -> Int32 = "kaguya_ipc_write_file_private"

///|
#borrow(path)
extern "c" fn c_read_file(path : Bytes) -> Bytes = "kaguya_ipc_read_file"

///|
#borrow(path)
extern "c" fn c_remove_file(path : Bytes) -> Int32 = "kaguya_ipc_remove_file"

///|
#borrow(dir)
extern "c" fn c_list_dir(dir : Bytes) -> Bytes = "kaguya_ipc_list_dir"

///|
#borrow(endpoint)
extern "c" fn c_server_start(
  endpoint : Bytes,
  wake_os_handle : Int64,
) -> RawIpcServer = "kaguya_ipc_server_start"

///|
#borrow(srv)
extern "c" fn c_server_is_running(srv : RawIpcServer) -> Int32 = "kaguya_ipc_server_is_running"

///|
#borrow(srv)
extern "c" fn c_server_set_wake_handle(
  srv : RawIpcServer,
  wake_os_handle : Int64,
) -> Unit = "kaguya_ipc_server_set_wake_handle"

///|
#borrow(srv)
extern "c" fn c_server_stop(srv : RawIpcServer) -> Unit = "kaguya_ipc_server_stop"

///|
#borrow(srv)
extern "c" fn c_server_poll(srv : RawIpcServer) -> Bytes = "kaguya_ipc_server_poll"

///|
#borrow(srv, resp)
extern "c" fn c_server_respond(
  srv : RawIpcServer,
  req_id : Int32,
  resp : Bytes,
) -> Int32 = "kaguya_ipc_server_respond"

///|
#borrow(srv, msg)
extern "c" fn c_server_broadcast(srv : RawIpcServer, msg : Bytes) -> Int32 = "kaguya_ipc_server_broadcast"

///|
#borrow(endpoint)
extern "c" fn c_client_connect(
  endpoint : Bytes,
  timeout_ms : Int32,
) -> RawIpcClient = "kaguya_ipc_client_connect"

///|
#borrow(c)
extern "c" fn c_client_is_open(c : RawIpcClient) -> Int32 = "kaguya_ipc_client_is_open"

///|
#borrow(c)
extern "c" fn c_client_close(c : RawIpcClient) -> Unit = "kaguya_ipc_client_close"

///|
#borrow(c, line)
extern "c" fn c_client_send_line(c : RawIpcClient, line : Bytes) -> Int32 = "kaguya_ipc_client_send_line"

///|
#borrow(c)
extern "c" fn c_client_recv_line(c : RawIpcClient, timeout_ms : Int32) -> Bytes = "kaguya_ipc_client_recv_line"

///|
fn decode_utf8_or_empty(b : Bytes) -> String {
  if b.length() == 0 {
    return ""
  }
  @utf8.decode(b[:]) catch {
    _ => ""
  }
}

///|
/// Detect the current host OS platform.
pub fn current_platform() -> PlatformKind {
  match c_platform_kind() {
    1 => PlatformKind::Windows
    3 => PlatformKind::MacOS
    _ => PlatformKind::Linux
  }
}

///|
/// Return the current process ID.
pub fn current_pid() -> Int32 {
  c_getpid()
}

///|
/// Probe whether OS process `pid` is currently alive.
pub fn is_pid_alive(pid : Int32) -> Bool {
  c_is_pid_alive(pid) != 0
}

///|
/// Return the current wall-clock Unix epoch timestamp in milliseconds.
pub fn now_epoch_ms() -> Int64 {
  c_now_ms()
}

///|
/// Generate a cryptographically secure random hex session token using the OS CSPRNG
/// (`BCryptGenRandom` on Windows, `arc4random_buf` on macOS, `getrandom(2)` / `/dev/urandom` on Linux).
/// Strictly fail-closed: returns `""` if the OS CSPRNG fails to supply the full requested byte count.
pub fn generate_session_token(num_bytes~ : Int32 = 32) -> String {
  let n = if num_bytes < 16 {
    16
  } else if num_bytes > 64 {
    64
  } else {
    num_bytes
  }
  let raw = c_random_bytes(n)
  if raw.length() != n {
    return ""
  }
  encode_hex_lower(raw)
}

///|
/// Generate an independent pair of 256-bit CSPRNG tiered session tokens (`readonly_token`, `control_token`),
/// returning `None` if the OS CSPRNG fails (strictly fail-closed).
pub fn generate_session_tokens_checked() -> IpcSessionTokens? {
  let tokens : IpcSessionTokens = {
    readonly_token: generate_session_token(num_bytes=32),
    control_token: generate_session_token(num_bytes=32),
  }
  if tokens.is_valid() {
    Some(tokens)
  } else {
    None
  }
}

///|
/// Generate an independent pair of 256-bit CSPRNG tiered session tokens (`readonly_token`, `control_token`).
/// Returns empty tokens if the OS CSPRNG fails; callers requiring auth MUST check `tokens.is_valid()`.
pub fn generate_session_tokens() -> IpcSessionTokens {
  match generate_session_tokens_checked() {
    Some(t) => t
    None => IpcSessionTokens::empty()
  }
}

///|
/// Return the current working directory with normalized forward slashes.
pub fn current_cwd() -> String {
  decode_utf8_or_empty(c_getcwd())
}

///|
/// Read an OS environment variable (returns empty string if unset).
pub fn env_var(name : String) -> String {
  decode_utf8_or_empty(c_getenv(@utf8.encode(name)))
}

///|
/// Return the current OS username (used to hash-scope Windows Named Pipes per user).
pub fn current_username() -> String {
  let u = env_var("USERNAME")
  if u.length() > 0 {
    return u
  }
  let u2 = env_var("USER")
  if u2.length() > 0 {
    return u2
  }
  "user"
}

///|
/// Return the active host `.unmbt/kaguya` namespace root directory.
pub fn namespace_root_dir() -> String {
  let override_dir = env_var("KAGUYA_RUNTIME_DIR")
  if override_dir.length() > 0 {
    return normalize_path(override_dir)
  }
  let plat = current_platform()
  let home = {
    let h = env_var("HOME")
    if h.length() > 0 {
      h
    } else {
      env_var("USERPROFILE")
    }
  }
  compute_namespace_root(
    plat,
    local_appdata=env_var("LOCALAPPDATA"),
    xdg_runtime_dir=env_var("XDG_RUNTIME_DIR"),
    home~,
    tmpdir=env_var("TMPDIR"),
  )
}

///|
/// Return the `.unmbt/kaguya/registry` directory path.
pub fn registry_dir() -> String {
  "\{namespace_root_dir()}/registry"
}

///|
/// Return the `.unmbt/kaguya/sessions` directory path.
pub fn sessions_dir() -> String {
  "\{namespace_root_dir()}/sessions"
}

///|
/// Return the platform-appropriate local IPC endpoint for `(app_id, pid)`.
pub fn build_endpoint(app_id : String, pid : Int32) -> String {
  let plat = current_platform()
  let sock_dir = compute_socket_dir(
    plat,
    namespace_root_dir(),
    tmpdir=env_var("TMPDIR"),
  )
  if plat != PlatformKind::Windows {
    let _ = c_ensure_dir_private(@utf8.encode(sock_dir))
  }
  build_endpoint_for(
    plat,
    app_id,
    pid,
    username=current_username(),
    socket_dir=sock_dir,
  )
}

///|
fn registry_file_path(app_id : String, pid : Int32) -> String {
  "\{registry_dir()}/\{sanitize_id(app_id)}-\{pid}.json"
}

///|
/// Persist or refresh an `InstanceRecord` under `.unmbt/kaguya/registry/`.
pub fn register_instance(rec : InstanceRecord) -> Bool {
  let dir = registry_dir()
  if c_ensure_dir_private(@utf8.encode(dir)) == 0 {
    return false
  }
  let path = registry_file_path(rec.app_id, rec.pid)
  c_write_file_private(@utf8.encode(path), @utf8.encode(rec.to_json_string())) !=
  0
}

///|
/// Remove an instance's metadata file from `.unmbt/kaguya/registry/`.
pub fn unregister_instance(app_id : String, pid : Int32) -> Unit {
  let _ = c_remove_file(@utf8.encode(registry_file_path(app_id, pid)))
}

///|
/// Enumerate all live instances registered in `.unmbt/kaguya/registry/`,
/// automatically probing PID liveness and cleaning up stale entries from dead processes.
pub fn list_live_instances(app_id~ : String? = None) -> Array[InstanceRecord] {
  let dir = registry_dir()
  let raw_list = decode_utf8_or_empty(c_list_dir(@utf8.encode(dir)))
  let out : Array[InstanceRecord] = []
  if raw_list.length() == 0 {
    return out
  }
  let sb = StringBuilder()
  let names : Array[String] = []
  for ch in raw_list {
    if ch == '\n' {
      let s = sb.to_string()
      if s.length() > 0 {
        names.push(s)
      }
      sb.reset()
    } else {
      sb.write_char(ch)
    }
  }
  let tail = sb.to_string()
  if tail.length() > 0 {
    names.push(tail)
  }
  for name in names {
    if !name.has_suffix(".json") {
      continue
    }
    let full_path = "\{dir}/\{name}"
    let content = decode_utf8_or_empty(c_read_file(@utf8.encode(full_path)))
    match InstanceRecord::from_json_string(content) {
      Some(rec) =>
        if is_pid_alive(rec.pid) {
          let keep = match app_id {
            Some(aid) => aid.length() == 0 || rec.app_id == aid
            None => true
          }
          if keep {
            out.push(rec)
          }
        } else {
          // Auto-reclaim dead process metadata.
          let _ = c_remove_file(@utf8.encode(full_path))
        }
      None => {
        let _ = c_remove_file(@utf8.encode(full_path))
      }
    }
  }
  out
}

///|
/// Resolve a target live instance using `.unmbt/kaguya/registry/` and ADR-008 priority rules.
pub fn resolve_live_instance(selector : InstanceSelector) -> InstanceResolution {
  let live = list_live_instances(app_id=selector.app_id)
  let ci = current_platform() == PlatformKind::Windows
  resolve_instance(live, selector, case_insensitive_paths=ci)
}

///|
/// Persist a session payload file under `.unmbt/kaguya/sessions/<name>.json`.
pub fn write_session_file(session_name : String, content : String) -> Bool {
  let dir = sessions_dir()
  if c_ensure_dir_private(@utf8.encode(dir)) == 0 {
    return false
  }
  let path = "\{dir}/\{sanitize_id(session_name)}.json"
  c_write_file_private(@utf8.encode(path), @utf8.encode(content)) != 0
}

///|
/// Read a persisted session payload file from `.unmbt/kaguya/sessions/<name>.json`.
pub fn read_session_file(session_name : String) -> String? {
  let path = "\{sessions_dir()}/\{sanitize_id(session_name)}.json"
  let content = decode_utf8_or_empty(c_read_file(@utf8.encode(path)))
  if content.length() == 0 {
    None
  } else {
    Some(content)
  }
}

///|
/// Inbound JSONL request polled synchronously on the main thread from the pure-C I/O queue.
#derive(Eq, Debug)
pub(all) struct IpcRequest {
  req_id : Int32
  line : String
}

///|
/// Cross-platform local JSONL IPC server (Windows Named Pipe / POSIX UDS)
/// preserving MoonBit GC single-thread safety: background C threads only queue raw bytes.
pub struct IpcServer {
  raw : RawIpcServer
  endpoint : String
}

///|
/// Start listening on `endpoint` with an optional OS wake handle (`0L` if unused).
pub fn IpcServer::start(
  endpoint : String,
  wake_os_handle~ : Int64 = 0L,
) -> IpcServer {
  let raw = c_server_start(@utf8.encode(endpoint), wake_os_handle)
  { raw, endpoint, }
}

///|
/// Return the bound endpoint string.
pub fn IpcServer::endpoint(self : IpcServer) -> String {
  self.endpoint
}

///|
/// Return true while the background accept loop is actively running.
pub fn IpcServer::is_running(self : IpcServer) -> Bool {
  c_server_is_running(self.raw) != 0
}

///|
/// Attach or update the OS wake handle signaled whenever a new request enters the queue.
pub fn IpcServer::set_wake_handle(
  self : IpcServer,
  wake_os_handle : Int64,
) -> Unit {
  c_server_set_wake_handle(self.raw, wake_os_handle)
}

///|
/// Non-blocking main-thread poll of the next queued JSONL request.
pub fn IpcServer::poll_request(self : IpcServer) -> IpcRequest? {
  let pkt = c_server_poll(self.raw)
  if pkt.length() < 4 {
    return None
  }
  let u = pkt[0].to_uint() |
    (pkt[1].to_uint() << 8) |
    (pkt[2].to_uint() << 16) |
    (pkt[3].to_uint() << 24)
  let req_id = u.reinterpret_as_int()
  let line = if pkt.length() > 4 {
    @utf8.decode(pkt[4:]) catch {
      _ => ""
    }
  } else {
    ""
  }
  Some({ req_id, line, })
}

///|
/// Send the JSONL response line for `req_id` back to the waiting client thread.
pub fn IpcServer::respond(
  self : IpcServer,
  req_id : Int32,
  response_line : String,
) -> Bool {
  c_server_respond(self.raw, req_id, @utf8.encode(response_line)) != 0
}

///|
/// Broadcast a JSONL notification line to all connected clients (e.g. `notifications/resources/updated`).
pub fn IpcServer::broadcast(
  self : IpcServer,
  notification_line : String,
) -> Int32 {
  c_server_broadcast(self.raw, @utf8.encode(notification_line))
}

///|
/// Stop the accept loop, join worker threads cleanly, and remove POSIX socket files.
pub fn IpcServer::stop(self : IpcServer) -> Unit {
  c_server_stop(self.raw)
}

///|
/// Cross-platform local JSONL IPC client.
pub struct IpcClient {
  raw : RawIpcClient
}

///|
/// Connect to an active local IPC endpoint (Windows Named Pipe or POSIX UDS).
pub fn IpcClient::connect(
  endpoint : String,
  timeout_ms~ : Int32 = 2000,
) -> IpcClient? {
  let raw = c_client_connect(@utf8.encode(endpoint), timeout_ms)
  if c_client_is_open(raw) == 0 {
    return None
  }
  Some({ raw, })
}

///|
/// Send a single JSONL line (newline appended automatically).
pub fn IpcClient::send_line(self : IpcClient, line : String) -> Bool {
  c_client_send_line(self.raw, @utf8.encode(line)) != 0
}

///|
/// Read a single JSONL response line with timeout.
pub fn IpcClient::recv_line(
  self : IpcClient,
  timeout_ms~ : Int32 = 5000,
) -> String? {
  let raw = c_client_recv_line(self.raw, timeout_ms)
  if raw.length() == 0 {
    return None
  }
  let text = @utf8.decode(raw[:]) catch { _ => return None }
  Some(text)
}

///|
/// Send one JSONL request line and wait for the corresponding response line.
pub fn IpcClient::request(
  self : IpcClient,
  line : String,
  timeout_ms~ : Int32 = 5000,
) -> String? {
  if !self.send_line(line) {
    return None
  }
  self.recv_line(timeout_ms~)
}

///|
/// Close the client transport handle.
pub fn IpcClient::close(self : IpcClient) -> Unit {
  c_client_close(self.raw)
}
