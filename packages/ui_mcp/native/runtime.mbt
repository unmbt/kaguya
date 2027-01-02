///|
extern "c" fn c_stdin_read_line() -> Bytes = "kaguya_mcp_stdin_read_line"

///|
#borrow(line)
extern "c" fn c_stdout_write_line(line : Bytes) -> Int32 = "kaguya_mcp_stdout_write_line"

///|
#borrow(line)
extern "c" fn c_stderr_write_line(line : Bytes) -> Unit = "kaguya_mcp_stderr_write_line"

///|
#borrow(exe)
extern "c" fn c_spawn_detached(exe : Bytes) -> Int32 = "kaguya_mcp_spawn_detached"

///|
#borrow(exe, arg)
extern "c" fn c_spawn_detached_arg(exe : Bytes, arg : Bytes) -> Int32 = "kaguya_mcp_spawn_detached_arg"

///|
extern "c" fn c_sleep_ms(ms : Int32) -> Unit = "kaguya_mcp_sleep_ms"

///|
/// Native GUI-side MCP IPC host binding a `@ui_mcp.Server` to a per-`(app_id, pid)` local IPC
/// endpoint under `.unmbt/kaguya/registry/` with dynamic metadata updates, CSPRNG tiered
/// session token handshake enforcement, and resource/tool list change broadcasts.
pub struct McpWindowHost {
  server : @ui_mcp.Server
  ipc : @local_ipc.IpcServer
  mut record : @local_ipc.InstanceRecord
  require_auth : Bool
}

///|
/// Start listening on the local restricted IPC endpoint for `server` and register in `.unmbt/kaguya/registry/`.
pub fn McpWindowHost::start(
  server : @ui_mcp.Server,
  mode~ : String = "release",
  wake_os_handle~ : Int64 = 0L,
  require_auth~ : Bool = true,
) -> McpWindowHost {
  let pid = @local_ipc.current_pid()
  let app_id = server.name()
  let endpoint = @local_ipc.build_endpoint(app_id, pid)
  let inst_id = if server.instance_id().length() > 0 {
    server.instance_id()
  } else {
    "\{app_id}-\{pid}"
  }
  let disp = if server.display_name().length() > 0 {
    server.display_name()
  } else {
    "\{app_id} (pid \{pid})"
  }
  let (tokens, csprng_ok) = if require_auth {
    match @local_ipc.generate_session_tokens_checked() {
      Some(t) => (t, true)
      None => (@local_ipc.IpcSessionTokens::empty(), false)
    }
  } else {
    (@local_ipc.IpcSessionTokens::empty(), true)
  }
  // Fail-closed: never bind/listen or register an IPC endpoint if auth is required and OS CSPRNG failed.
  let ipc = @local_ipc.IpcServer::start(
    if csprng_ok {
      endpoint
    } else {
      ""
    },
    wake_os_handle~,
  )
  let record : @local_ipc.InstanceRecord = {
    app_id,
    instance_id: inst_id,
    display_name: disp,
    pid,
    cwd: @local_ipc.current_cwd(),
    mode,
    endpoint,
    started_at_ms: @local_ipc.now_epoch_ms(),
    readonly_token: tokens.readonly_token,
    control_token: tokens.control_token,
  }
  if csprng_ok && ipc.is_running() {
    let _ = @local_ipc.register_instance(record)
  }
  let host : McpWindowHost = { server, ipc, record, require_auth, }
  // Dynamically refresh `.unmbt/kaguya/registry/` when the app updates account/profile identity at runtime!
  server.set_metadata_hook(fn(new_id, new_disp) {
    let eff_id = if new_id.length() > 0 {
      new_id
    } else {
      "\{host.record.app_id}-\{host.record.pid}"
    }
    let eff_disp = if new_disp.length() > 0 {
      new_disp
    } else {
      host.record.display_name
    }
    host.record = {
      ..host.record,
      instance_id: eff_id,
      display_name: eff_disp,
    }
    let _ = @local_ipc.register_instance(host.record)
  })
  // Broadcast `notifications/resources/updated` over IPC to all connected `--mcp-stdio` proxies!
  server.set_notification_hook(fn(line) { let _ = host.ipc.broadcast(line) })
  host
}

///|
/// Return the bound local IPC endpoint string.
pub fn McpWindowHost::endpoint(self : McpWindowHost) -> String {
  self.ipc.endpoint()
}

///|
/// Return the current live instance metadata record.
pub fn McpWindowHost::instance_record(
  self : McpWindowHost,
) -> @local_ipc.InstanceRecord {
  self.record
}

///|
/// Attach a `NativeWindow` wake handle so incoming IPC requests immediately unblock `wait_events`.
pub fn McpWindowHost::attach_window(
  self : McpWindowHost,
  win : @platform_window.NativeWindow,
) -> Unit {
  self.ipc.set_wake_handle(win.wake_os_handle())
}

///|
fn required_scope_for_mcp_line(
  root : Map[String, Json],
) -> @local_ipc.IpcTokenScope {
  let method_name = match root.get("method") {
    Some(Json::String(s)) => s
    _ => ""
  }
  match method_name {
    "ping"
    | "initialize"
    | "tools/list"
    | "resources/list"
    | "resources/read"
    | "resources/subscribe"
    | "resources/unsubscribe"
    | "prompts/list"
    | "prompts/get"
    | "notifications/initialized"
    | "notifications/cancelled" => @local_ipc.IpcTokenScope::ReadOnly
    "tools/call" =>
      match root.get("params") {
        Some(Json::Object(p)) =>
          match p.get("name") {
            Some(
              Json::String(
                "ui_snapshot"
                | "ui_screenshot"
                | "mcp_preview_batch",
              ),
            ) => @local_ipc.IpcTokenScope::ReadOnly
            _ => @local_ipc.IpcTokenScope::Control
          }
        _ => @local_ipc.IpcTokenScope::Control
      }
    _ => @local_ipc.IpcTokenScope::Control
  }
}

///|
fn extract_auth_token(root : Map[String, Json]) -> String {
  if root.get("_auth_token") is Some(Json::String(s)) && s.length() > 0 {
    return s
  }
  if root.get("auth_token") is Some(Json::String(s)) && s.length() > 0 {
    return s
  }
  if root.get("params") is Some(Json::Object(p)) {
    if p.get("_auth_token") is Some(Json::String(s)) && s.length() > 0 {
      return s
    }
    if p.get("auth_token") is Some(Json::String(s)) && s.length() > 0 {
      return s
    }
  }
  ""
}

///|
fn McpWindowHost::check_object_auth(
  self : McpWindowHost,
  root : Map[String, Json],
) -> String? {
  let req_id = root.get("id").unwrap_or(Json::null())
  let scope = required_scope_for_mcp_line(root)
  let presented = extract_auth_token(root)
  if @local_ipc.validate_session_token(
      presented,
      self.record.tokens(),
      required=scope,
    ) {
    None
  } else {
    Some(
      proxy_jsonrpc_err(
        req_id, -32005, "UNAUTHORIZED: invalid or missing IPC session token",
      ),
    )
  }
}

///|
/// Validate the IPC session token on an inbound JSON-RPC line against this host's tiered tokens.
/// Strictly FAIL-CLOSED when `self.require_auth` is enabled:
/// - Rejects malformed JSON with `-32700 PARSE_ERROR` before reaching downstream handlers;
/// - Validates every element of JSON-RPC batch arrays (`Json::Array`), rejecting empty/non-object/unauthorized items;
/// - Rejects non-object top-level JSON values with `-32600 INVALID_REQUEST`.
/// Returns `None` if authorized, or `Some(jsonrpc_error_response)` if rejected.
pub fn McpWindowHost::check_request_auth(
  self : McpWindowHost,
  line : String,
) -> String? {
  if !self.require_auth {
    return None
  }
  if !self.record.tokens().is_valid() {
    return Some(
      proxy_jsonrpc_err(
        Json::null(),
        -32005,
        "UNAUTHORIZED: server session tokens unavailable",
      ),
    )
  }
  let parsed = @json.parse(line) catch {
    _ =>
      return Some(
        proxy_jsonrpc_err(
          Json::null(),
          -32700,
          "PARSE_ERROR: malformed JSON before auth",
        ),
      )
  }
  match parsed {
    Json::Object(root) => self.check_object_auth(root)
    Json::Array(items) => {
      if items.length() == 0 {
        return Some(
          proxy_jsonrpc_err(
            Json::null(),
            -32600,
            "INVALID_REQUEST: empty JSON-RPC batch",
          ),
        )
      }
      for item in items {
        match item {
          Json::Object(root) =>
            if self.check_object_auth(root) is Some(err_resp) {
              return Some(err_resp)
            }
          _ =>
            return Some(
              proxy_jsonrpc_err(
                Json::null(),
                -32005,
                "UNAUTHORIZED: non-object entry in JSON-RPC batch",
              ),
            )
        }
      }
      None
    }
    _ =>
      Some(
        proxy_jsonrpc_err(
          Json::null(),
          -32600,
          "INVALID_REQUEST: top-level JSON-RPC payload must be an object",
        ),
      )
  }
}

///|
/// Drain all queued JSON-RPC requests synchronously on the GUI main thread (MoonBit GC safe!).
/// Enforces CSPRNG tiered session token validation before invoking `@ui_mcp.Server`.
/// Returns the number of requests handled.
pub fn McpWindowHost::poll_and_handle(
  self : McpWindowHost,
  app : @engine_core.HeadlessApp,
) -> Int32 {
  let mut count = 0
  while true {
    match self.ipc.poll_request() {
      None => break
      Some(req) => {
        match self.check_request_auth(req.line) {
          Some(unauth_resp) => {
            let _ = self.ipc.respond(req.req_id, unauth_resp)
          }
          None =>
            match self.server.handle_jsonrpc_line(req.line, app=Some(app)) {
              Some(resp) => {
                let _ = self.ipc.respond(req.req_id, resp)
              }
              None => {
                let _ = self.ipc.respond(req.req_id, "")
              }
            }
        }
        count = count + 1
      }
    }
  }
  count
}

///|
/// Stop the background IPC server and unregister this process from `.unmbt/kaguya/registry/`.
pub fn McpWindowHost::stop(self : McpWindowHost) -> Unit {
  self.ipc.stop()
  @local_ipc.unregister_instance(self.record.app_id, self.record.pid)
}

///|
/// High-level Release entry point mounting a declarative app in a native window with optional
/// `@ui_mcp.Server` attached via event-driven cross-thread `wake()` and local IPC.
pub fn run_window_with_mcp(
  server~ : @ui_mcp.Server,
  app~ : () -> @ui_dsl.Node,
  title~ : String = "Kaguya",
  width~ : Int32 = 800,
  height~ : Int32 = 600,
  headless~ : Bool = false,
  renderer~ : @platform_window.RenderBackendPreference = @platform_window.RenderBackendPreference::Auto,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
  idle_wait_ms~ : Int32 = -1,
  on_ready~ : (
    @platform_window.NativeWindow,
    @engine_core.HeadlessApp,
    McpWindowHost,
  ) -> Unit = fn(_w, _e, _h) { () },
) -> Unit {
  let mcp_host = McpWindowHost::start(server)
  @platform_window.run_window(
    app~,
    title~,
    width~,
    height~,
    headless~,
    renderer~,
    bg~,
    idle_wait_ms~,
    on_ready=fn(win, engine) {
      mcp_host.attach_window(win)
      on_ready(win, engine, mcp_host)
    },
    on_external_tasks=fn(_win, engine) { mcp_host.poll_and_handle(engine) > 0 },
    on_close=fn() { mcp_host.stop() },
  )
}

///|
fn parse_i32_opt(s : String) -> Int32? {
  let mut acc = 0
  let mut has_digit = false
  for ch in s {
    let code = ch.to_int()
    if code >= 48 && code <= 57 {
      has_digit = true
      acc = acc * 10 + (code - 48)
    } else {
      return None
    }
  }
  if has_digit {
    Some(acc)
  } else {
    None
  }
}

///|
fn proxy_jsonrpc_ok(id : Json, result : Json) -> String {
  let m : Map[String, Json] = Map([])
  m["jsonrpc"] = Json::string("2.0")
  m["id"] = id
  m["result"] = result
  Json::object(m).stringify()
}

///|
fn proxy_jsonrpc_err(
  id : Json,
  code : Int32,
  message : String,
  data~ : Json? = None,
) -> String {
  let e : Map[String, Json] = Map([])
  e["code"] = Json::number(code.to_double())
  e["message"] = Json::string(message)
  if data is Some(d) {
    e["data"] = d
  }
  let m : Map[String, Json] = Map([])
  m["jsonrpc"] = Json::string("2.0")
  m["id"] = id
  m["error"] = Json::object(e)
  Json::object(m).stringify()
}

///|
fn meta_tools_json() -> Array[Json] {
  let list_schema = @ui_mcp.obj([]).to_json()
  let select_schema = @ui_mcp.obj([
    (
      "instance_id",
      @ui_mcp.str(description="Target instance_id or display_name"),
    ),
    ("pid", @ui_mcp.int(description="Target OS process ID")),
  ]).to_json()
  let t1 : Map[String, Json] = Map([])
  t1["name"] = Json::string("kaguya_list_instances")
  t1["description"] = Json::string(
    "List all currently running instances of this Kaguya desktop application",
  )
  t1["inputSchema"] = list_schema
  let t2 : Map[String, Json] = Map([])
  t2["name"] = Json::string("kaguya_select_instance")
  t2["description"] = Json::string(
    "Bind this MCP session to a specific running instance by instance_id or pid",
  )
  t2["inputSchema"] = select_schema
  [Json::object(t1), Json::object(t2)]
}

///|
/// Thin `--mcp-stdio` proxy router handling multi-instance discovery, deterministic
/// `AMBIGUOUS_INSTANCE` disambiguation (`kaguya_list_instances` / `kaguya_select_instance`),
/// and JSON-RPC 2.0 forwarding over local IPC without ever spawning duplicate windows.
pub struct McpProxyRouter {
  app_id : String
  version : String
  selector : @local_ipc.InstanceSelector
  mut active_record : @local_ipc.InstanceRecord?
  mut client : @local_ipc.IpcClient?
  mut on_notification : (String) -> Unit
  priv list_instances_fn : () -> Array[@local_ipc.InstanceRecord]
}

///|
/// Create a new `McpProxyRouter` targeting `app_id` with optional explicit `--instance`/`--pid`/`--endpoint`.
pub fn McpProxyRouter::new(
  app_id~ : String,
  version~ : String = "0.1.0",
  selector~ : @local_ipc.InstanceSelector = @local_ipc.InstanceSelector::empty(),
  list_instances~ : (() -> Array[@local_ipc.InstanceRecord])? = None,
) -> McpProxyRouter {
  let eff_sel : @local_ipc.InstanceSelector = {
    ..selector,
    app_id: match selector.app_id {
      Some(a) => Some(a)
      None => Some(app_id)
    },
  }
  let lister = match list_instances {
    Some(f) => f
    None => fn() { @local_ipc.list_live_instances(app_id=eff_sel.app_id) }
  }
  {
    app_id,
    version,
    selector: eff_sel,
    active_record: None,
    client: None,
    on_notification: fn(_) { () },
    list_instances_fn: lister,
  }
}

///|
/// Install a callback invoked whenever an upstream JSON-RPC 2.0 notification
/// (e.g. `notifications/resources/updated`) arrives over IPC while waiting for a response.
pub fn McpProxyRouter::set_notification_hook(
  self : McpProxyRouter,
  hook : (String) -> Unit,
) -> Unit {
  self.on_notification = hook
}

///|
/// Return the currently selected upstream `InstanceRecord`, if connected.
pub fn McpProxyRouter::selected_instance(
  self : McpProxyRouter,
) -> @local_ipc.InstanceRecord? {
  self.active_record
}

///|
/// Close only this proxy's upstream IPC client handle (never kills the running GUI instance).
pub fn McpProxyRouter::close(self : McpProxyRouter) -> Unit {
  if self.client is Some(c) {
    c.close()
    self.client = None
  }
}

///|
fn McpProxyRouter::connect_to_record(
  self : McpProxyRouter,
  rec : @local_ipc.InstanceRecord,
) -> Result[@local_ipc.IpcClient, String] {
  if self.active_record is Some(cur) && cur.endpoint == rec.endpoint {
    if self.client is Some(c) {
      return Ok(c)
    }
  }
  self.close()
  match @local_ipc.IpcClient::connect(rec.endpoint, timeout_ms=2000) {
    Some(c) => {
      self.active_record = Some(rec)
      self.client = Some(c)
      Ok(c)
    }
    None => Err("failed to connect to live GUI instance at '\{rec.endpoint}'")
  }
}

///|
fn McpProxyRouter::resolve_upstream(
  self : McpProxyRouter,
) -> @local_ipc.InstanceResolution {
  if self.active_record is Some(cur) {
    if cur.pid <= 0 || @local_ipc.is_pid_alive(cur.pid) {
      return @local_ipc.InstanceResolution::Resolved(cur)
    }
    // Bound instance exited; reset and re-resolve.
    self.close()
    self.active_record = None
  }
  let live = (self.list_instances_fn)()
  let ci = @local_ipc.current_platform() == @local_ipc.PlatformKind::Windows
  @local_ipc.resolve_instance(live, self.selector, case_insensitive_paths=ci)
}

///|
fn is_jsonrpc_notification_line(line : String) -> Bool {
  let parsed = @json.parse(line) catch { _ => return false }
  match parsed {
    Json::Object(o) => !o.contains("id") && o.contains("method")
    _ => false
  }
}

///|
fn response_matches_request_id(line : String, expected_id : Json) -> Bool {
  let parsed = @json.parse(line) catch { _ => return true }
  match parsed {
    Json::Object(o) =>
      match o.get("id") {
        Some(resp_id) => resp_id == expected_id || resp_id == Json::null()
        None => false
      }
    _ => true
  }
}

///|
fn McpProxyRouter::recv_matching_response(
  self : McpProxyRouter,
  client : @local_ipc.IpcClient,
  expected_id : Json,
  timeout_ms~ : Int32 = 10000,
) -> String? {
  let deadline = @local_ipc.now_epoch_ms() + timeout_ms.to_int64()
  while true {
    let remaining_i64 = deadline - @local_ipc.now_epoch_ms()
    if remaining_i64 <= 0L {
      return None
    }
    let rem_ms = if remaining_i64 > 2147483647L {
      2147483647
    } else {
      remaining_i64.to_int()
    }
    match client.recv_line(timeout_ms=rem_ms) {
      None => return None
      Some(incoming) =>
        if is_jsonrpc_notification_line(incoming) {
          (self.on_notification)(incoming)
          continue
        } else if response_matches_request_id(incoming, expected_id) {
          return Some(incoming)
        } else {
          // Discard any stale out-of-band response whose id does not match this request.
          continue
        }
    }
  }
  None
}

///|
fn McpProxyRouter::forward_and_recv_response(
  self : McpProxyRouter,
  client : @local_ipc.IpcClient,
  forwarded : String,
  expected_id : Json,
  timeout_ms~ : Int32 = 10000,
) -> String? {
  if !client.send_line(forwarded) {
    return None
  }
  self.recv_matching_response(client, expected_id, timeout_ms~)
}

///|
/// Process one JSON-RPC 2.0 line in the thin proxy, handling multi-instance meta-tools locally
/// and forwarding business/UI requests to the bound live GUI instance over IPC.
pub fn McpProxyRouter::handle_jsonrpc_line(
  self : McpProxyRouter,
  line : String,
) -> String? {
  let parsed = @json.parse(line) catch {
    err =>
      return Some(
        proxy_jsonrpc_err(Json::null(), -32700, "Parse error: \{err}"),
      )
  }
  let root = match parsed {
    Json::Object(o) => o
    _ => return Some(proxy_jsonrpc_err(Json::null(), -32600, "Invalid Request"))
  }
  let has_id = root.contains("id")
  let req_id = root.get("id").unwrap_or(Json::null())
  let method_name = match root.get("method") {
    Some(Json::String(s)) => s
    _ =>
      return if has_id {
        Some(proxy_jsonrpc_err(req_id, -32600, "Missing method"))
      } else {
        None
      }
  }
  let params : Map[String, Json] = match root.get("params") {
    Some(Json::Object(p)) => p
    _ => Map([])
  }

  match method_name {
    "notifications/initialized" | "notifications/cancelled" => return None
    "ping" => return Some(proxy_jsonrpc_ok(req_id, Json::empty_object()))
    "initialize" => {
      let caps : Map[String, Json] = Map([])
      let tool_caps : Map[String, Json] = Map([])
      tool_caps["listChanged"] = Json::boolean(true)
      caps["tools"] = Json::object(tool_caps)
      let res_caps : Map[String, Json] = Map([])
      res_caps["subscribe"] = Json::boolean(true)
      res_caps["listChanged"] = Json::boolean(true)
      caps["resources"] = Json::object(res_caps)
      let prompt_caps : Map[String, Json] = Map([])
      prompt_caps["listChanged"] = Json::boolean(true)
      caps["prompts"] = Json::object(prompt_caps)
      let info : Map[String, Json] = Map([])
      info["name"] = Json::string(self.app_id)
      info["version"] = Json::string(self.version)
      let res : Map[String, Json] = Map([])
      res["protocolVersion"] = Json::string("2024-11-05")
      res["capabilities"] = Json::object(caps)
      res["serverInfo"] = Json::object(info)
      return Some(proxy_jsonrpc_ok(req_id, Json::object(res)))
    }
    "tools/call" => {
      let tool_name = match params.get("name") {
        Some(Json::String(s)) => s
        _ => ""
      }
      let args : Map[String, Json] = match params.get("arguments") {
        Some(Json::Object(a)) => a
        _ => Map([])
      }
      if tool_name == "kaguya_list_instances" {
        let live = (self.list_instances_fn)()
        let payload = Json::array(live.map(fn(r) { r.to_public_json() })).stringify()
        let item : Map[String, Json] = Map([])
        item["type"] = Json::string("text")
        item["text"] = Json::string(payload)
        let res : Map[String, Json] = Map([])
        res["content"] = Json::array([Json::object(item)])
        return Some(proxy_jsonrpc_ok(req_id, Json::object(res)))
      }
      if tool_name == "kaguya_select_instance" {
        let target_pid : Int32? = match args.get("pid") {
          Some(Json::Number(n, ..)) => Some(n.to_int())
          _ => None
        }
        let target_id : String? = match args.get("instance_id") {
          Some(Json::String(s)) => Some(s)
          _ => None
        }
        let sel : @local_ipc.InstanceSelector = {
          pid: target_pid,
          endpoint: None,
          instance_id: target_id,
          cwd: None,
          app_id: Some(self.app_id),
        }
        let live = (self.list_instances_fn)()
        let ci = @local_ipc.current_platform() ==
          @local_ipc.PlatformKind::Windows
        match
          @local_ipc.resolve_instance(live, sel, case_insensitive_paths=ci) {
          Resolved(rec) =>
            match self.connect_to_record(rec) {
              Ok(_) => {
                let item : Map[String, Json] = Map([])
                item["type"] = Json::string("text")
                item["text"] = Json::string(
                  "Selected instance '\{rec.instance_id}' (pid=\{rec.pid}, display=\"\{rec.display_name}\")",
                )
                let res : Map[String, Json] = Map([])
                res["content"] = Json::array([Json::object(item)])
                return Some(proxy_jsonrpc_ok(req_id, Json::object(res)))
              }
              Err(msg) => return Some(proxy_jsonrpc_err(req_id, -32003, msg))
            }
          NotFound(message~) =>
            return Some(proxy_jsonrpc_err(req_id, -32002, message))
          Ambiguous(candidates~, message~) => {
            let d : Map[String, Json] = Map([])
            d["code"] = Json::string("AMBIGUOUS_INSTANCE")
            d["candidates"] = Json::array(
              candidates.map(fn(c) { c.to_public_json() }),
            )
            return Some(
              proxy_jsonrpc_err(
                req_id,
                -32001,
                message,
                data=Some(Json::object(d)),
              ),
            )
          }
        }
      }
    }
    _ => ()
  }

  // Per JSON-RPC 2.0, client notifications without `id` expect no response.
  if !has_id {
    return None
  }

  // Resolve target GUI instance deterministically (NEVER guess across >= 2 instances!).
  match self.resolve_upstream() {
    NotFound(message~) =>
      if method_name == "tools/list" {
        let res : Map[String, Json] = Map([])
        res["tools"] = Json::array(meta_tools_json())
        Some(proxy_jsonrpc_ok(req_id, Json::object(res)))
      } else {
        Some(proxy_jsonrpc_err(req_id, -32002, message))
      }
    Ambiguous(candidates~, message~) =>
      if method_name == "tools/list" {
        let res : Map[String, Json] = Map([])
        res["tools"] = Json::array(meta_tools_json())
        Some(proxy_jsonrpc_ok(req_id, Json::object(res)))
      } else {
        let d : Map[String, Json] = Map([])
        d["code"] = Json::string("AMBIGUOUS_INSTANCE")
        d["candidates"] = Json::array(
          candidates.map(fn(c) { c.to_public_json() }),
        )
        Some(
          proxy_jsonrpc_err(req_id, -32001, message, data=Some(Json::object(d))),
        )
      }
    Resolved(rec) =>
      match self.connect_to_record(rec) {
        Err(msg) => Some(proxy_jsonrpc_err(req_id, -32003, msg))
        Ok(client) => {
          let forwarded = if rec.control_token.length() > 0 {
            let with_auth : Map[String, Json] = Map([])
            root.each(fn(k, v) { with_auth[k] = v })
            with_auth["_auth_token"] = Json::string(rec.control_token)
            Json::object(with_auth).stringify()
          } else {
            line
          }
          match
            self.forward_and_recv_response(
              client,
              forwarded,
              req_id,
              timeout_ms=10000,
            ) {
            None => {
              self.close()
              Some(
                proxy_jsonrpc_err(
                  req_id, -32004, "upstream GUI instance closed connection",
                ),
              )
            }
            Some(resp_line) =>
              if method_name == "tools/list" {
                // Append multi-instance selector meta-tools alongside upstream tools when multiple instances exist.
                let live = (self.list_instances_fn)()
                if live.length() > 1 {
                  let parsed_resp = @json.parse(resp_line) catch {
                    _ => return Some(resp_line)
                  }
                  match parsed_resp {
                    Json::Object(ro) =>
                      if ro.get("result") is Some(Json::Object(res_o)) &&
                        res_o.get("tools") is Some(Json::Array(arr)) {
                        let merged = arr.copy()
                        for mt in meta_tools_json() {
                          merged.push(mt)
                        }
                        res_o["tools"] = Json::array(merged)
                        return Some(Json::object(ro).stringify())
                      } else {
                        Some(resp_line)
                      }
                    _ => Some(resp_line)
                  }
                } else {
                  Some(resp_line)
                }
              } else {
                Some(resp_line)
              }
          }
        }
      }
  }
}

///|
/// Read a single pending pushed notification from the connected upstream GUI instance, if any.
pub fn McpProxyRouter::try_recv_notification(
  self : McpProxyRouter,
  timeout_ms~ : Int32 = 50,
) -> String? {
  match self.client {
    Some(c) => c.recv_line(timeout_ms~)
    None => None
  }
}

///|
/// Parsed CLI launch mode for single-binary Kaguya Release applications (`handle_cli_or_run`).
#derive(Eq, Debug)
pub(all) enum CliLaunchMode {
  /// Standard interactive desktop GUI window.
  Gui
  /// Silent background/tray-ready startup (`--background`): registers IPC & waits without stealing focus
  /// until `show_app` or a `CONFIRM_REQUIRED` approval requests foreground presentation.
  Background
  /// Single-binary MCP stdio server / proxy (`myapp mcp` or `myapp --mcp-stdio`).
  McpStdio
}

///|
/// Inspect CLI arguments to determine whether the binary should start as `Gui`, `Background`, or `McpStdio`.
pub fn parse_cli_launch_mode(argv : Array[String]) -> CliLaunchMode {
  if argv.length() >= 2 && argv[1] == "mcp" {
    return CliLaunchMode::McpStdio
  }
  let mut background = false
  for i in 1..<argv.length() {
    let a = argv[i]
    if a == "--mcp-stdio" {
      return CliLaunchMode::McpStdio
    } else if a == "--background" {
      background = true
    }
  }
  if background {
    CliLaunchMode::Background
  } else {
    CliLaunchMode::Gui
  }
}

///|
/// Single-binary dual-role entry hook for Release applications:
/// - Supports both `my_app mcp [...]` subcommand shorthand and legacy `my_app --mcp-stdio [...]`.
/// - When launched normally (without `mcp` / `--mcp-stdio`), returns `false` immediately so GUI startup proceeds.
/// - When launched in MCP stdio mode, takes over as a thin zero-window, zero-GPU JSON-RPC 2.0
///   `stdio` proxy (supporting `ConnectExisting`, `AutoLaunch`, or `--headless` local `HeadlessApp`),
///   then returns `true` so `main` exits cleanly without creating a GUI window.
pub fn maybe_run_stdio_proxy(
  server : @ui_mcp.Server,
  args~ : Array[String]? = None,
  policy~ : @ui_mcp.ProxyLaunchPolicy = @ui_mcp.ProxyLaunchPolicy::ConnectExisting,
  background_auto_launch~ : Bool = false,
  headless_app~ : (() -> @ui_dsl.Node)? = None,
  headless_width~ : Int32 = 800,
  headless_height~ : Int32 = 600,
) -> Bool {
  let argv = match args {
    Some(a) => a
    None => @env.args()
  }
  let mut is_mcp_stdio = false
  let mut force_headless = policy == @ui_mcp.ProxyLaunchPolicy::Headless
  let mut auto_launch = policy == @ui_mcp.ProxyLaunchPolicy::AutoLaunch
  let mut spawn_bg = background_auto_launch
  let mut sel_pid : Int32? = None
  let mut sel_instance : String? = None
  let mut sel_endpoint : String? = None

  let env_inst = @local_ipc.env_var("KAGUYA_INSTANCE")
  if env_inst.length() > 0 {
    sel_instance = Some(env_inst)
  }

  let mut i = 1
  if argv.length() >= 2 && argv[1] == "mcp" {
    is_mcp_stdio = true
    i = 2
  }
  while i < argv.length() {
    let a = argv[i]
    if a == "--mcp-stdio" {
      is_mcp_stdio = true
      i = i + 1
    } else if a == "--headless" {
      force_headless = true
      i = i + 1
    } else if a == "--auto-launch" {
      auto_launch = true
      i = i + 1
    } else if a == "--background" {
      spawn_bg = true
      i = i + 1
    } else if a == "--pid" && i + 1 < argv.length() {
      sel_pid = parse_i32_opt(argv[i + 1])
      i = i + 2
    } else if a == "--instance" && i + 1 < argv.length() {
      sel_instance = Some(argv[i + 1])
      i = i + 2
    } else if a == "--endpoint" && i + 1 < argv.length() {
      sel_endpoint = Some(argv[i + 1])
      i = i + 2
    } else {
      i = i + 1
    }
  }
  if !is_mcp_stdio {
    return false
  }

  // Strategy 3: `--mcp-stdio --headless` runs an in-process `HeadlessApp` with zero GUI window.
  if force_headless {
    let engine = @engine_core.HeadlessApp::new(
      width=headless_width,
      height=headless_height,
    )
    let mut scope_opt : @ui_reactive.ReactiveScope? = None
    if headless_app is Some(root_fn) {
      @ui_protocol.reset_bridge()
      @ui_dsl.reset_dsl_mounts()
      @ui_protocol.clear_batch_sink()
      @ui_protocol.set_direct_sink(fn(cmd) { engine.apply_command(cmd) })
      let (_, scope) = @ui_reactive.with_scope(root_fn)
      engine.advance()
      scope_opt = Some(scope)
    }
    server.set_notification_hook(fn(line) {
      let _ = c_stdout_write_line(@utf8.encode(line))
    })
    while true {
      let raw = c_stdin_read_line()
      if raw.length() == 0 {
        break
      }
      let line = @utf8.decode(raw[1:]) catch { _ => continue }
      if line.length() == 0 {
        continue
      }
      if server.handle_jsonrpc_line(line, app=Some(engine)) is Some(resp) {
        let _ = c_stdout_write_line(@utf8.encode(resp))
      }
    }
    if scope_opt is Some(s) {
      s.dispose()
    }
    @ui_protocol.clear_direct_sink()
    return true
  }

  // Strategy 2: Optional auto-launch if no live instance of this app is running yet.
  if auto_launch &&
    @local_ipc.list_live_instances(app_id=Some(server.name())).length() == 0 &&
    argv.length() > 0 {
    let launch_note = if spawn_bg {
      "[kaguya-mcp] no live instance found; auto-launching in --background mode..."
    } else {
      "[kaguya-mcp] no live instance found; auto-launching GUI..."
    }
    c_stderr_write_line(@utf8.encode(launch_note))
    let spawned = if spawn_bg {
      c_spawn_detached_arg(@utf8.encode(argv[0]), @utf8.encode("--background"))
    } else {
      c_spawn_detached(@utf8.encode(argv[0]))
    }
    if spawned != 0 {
      for _ in 0..<40 {
        c_sleep_ms(100)
        if @local_ipc.list_live_instances(app_id=Some(server.name())).length() >
          0 {
          break
        }
      }
    }
  }

  // Strategy 1: Thin stdio proxy forwarding JSON-RPC 2.0 to live GUI instance(s) over local IPC.
  let selector : @local_ipc.InstanceSelector = {
    pid: sel_pid,
    endpoint: sel_endpoint,
    instance_id: sel_instance,
    cwd: None,
    app_id: Some(server.name()),
  }
  let router = McpProxyRouter::new(
    app_id=server.name(),
    version=server.version(),
    selector~,
  )
  router.set_notification_hook(fn(notif) {
    let _ = c_stdout_write_line(@utf8.encode(notif))
  })
  while true {
    let raw = c_stdin_read_line()
    if raw.length() == 0 {
      break
    }
    let line = @utf8.decode(raw[1:]) catch { _ => continue }
    if line.length() == 0 {
      continue
    }
    if router.handle_jsonrpc_line(line) is Some(resp) {
      let _ = c_stdout_write_line(@utf8.encode(resp))
    }
  }
  router.close()
  true
}

///|
/// Unified one-line Release CLI + GUI bootstrap for AI-operable Kaguya desktop apps:
/// - `myapp mcp` (or `myapp --mcp-stdio`) runs as a zero-window MCP stdio proxy (auto-launching in
///   `--background` mode by default when `policy=AutoLaunch` and `background_auto_launch=true`).
/// - `myapp --background` starts in silent hidden/headless-ready mode without stealing desktop focus;
///   registers a built-in `show_app` tool and automatically surfaces on `show_app` or `CONFIRM_REQUIRED`.
/// - `myapp` (normal launch) opens the native GUI window wired to `McpWindowHost`.
pub fn handle_cli_or_run(
  server~ : @ui_mcp.Server,
  app~ : () -> @ui_dsl.Node,
  title~ : String = "Kaguya",
  width~ : Int32 = 800,
  height~ : Int32 = 600,
  args~ : Array[String]? = None,
  policy~ : @ui_mcp.ProxyLaunchPolicy = @ui_mcp.ProxyLaunchPolicy::AutoLaunch,
  background_auto_launch~ : Bool = true,
  renderer~ : @platform_window.RenderBackendPreference = @platform_window.RenderBackendPreference::Auto,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
  idle_wait_ms~ : Int32 = -1,
  on_foreground~ : () -> Unit = fn() { () },
  on_ready~ : (
    @platform_window.NativeWindow,
    @engine_core.HeadlessApp,
    McpWindowHost,
  ) -> Unit = fn(_w, _e, _h) { () },
) -> Unit {
  if maybe_run_stdio_proxy(
      server,
      args~,
      policy~,
      background_auto_launch~,
      headless_app=Some(app),
      headless_width=width,
      headless_height=height,
    ) {
    return
  }
  let argv = match args {
    Some(a) => a
    None => @env.args()
  }
  let is_bg = parse_cli_launch_mode(argv) == CliLaunchMode::Background
  let fg_requested : Ref[Bool] = Ref(!is_bg)
  server.set_foreground_hook(fn() {
    fg_requested.val = true
    on_foreground()
  })
  if !server.has_tool("show_app") {
    server.tool(
      "show_app",
      description="Bring the application window to the foreground (exits silent --background mode)",
      schema=@ui_mcp.obj([]),
      fn(_args) {
        server.request_foreground()
        @ui_mcp.text("foreground_requested")
      },
    )
  }
  run_window_with_mcp(
    server~,
    app~,
    title~,
    width~,
    height~,
    headless=is_bg,
    renderer~,
    bg~,
    idle_wait_ms~,
    on_ready=fn(win, engine, host) {
      if is_bg {
        engine.resize(0, 0)
      }
      on_ready(win, engine, host)
    },
  )
}
