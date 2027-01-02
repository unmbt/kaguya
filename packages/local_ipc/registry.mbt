///|
/// Platform classification for `.unmbt/kaguya/` runtime namespace & transport selection.
#derive(Eq, Debug)
pub(all) enum PlatformKind {
  Windows
  Linux
  MacOS
}

///|
/// Privilege scope for local IPC tiered session tokens (ADR-012).
#derive(Eq, Debug)
pub(all) enum IpcTokenScope {
  ReadOnly
  Control
}

///|
/// Pair of CSPRNG tiered session tokens persisted in the user-private `0600`/DACL registry.
#derive(Eq, Debug)
pub(all) struct IpcSessionTokens {
  readonly_token : String
  control_token : String
}

///|
/// Empty (unauthenticated) token pair.
pub fn IpcSessionTokens::empty() -> IpcSessionTokens {
  { readonly_token: "", control_token: "", }
}

///|
/// Return `true` iff both `readonly_token` and `control_token` are present, at least 128 bits
/// (32 hex chars), and distinct from each other (fail-closed guard against CSPRNG failure).
pub fn IpcSessionTokens::is_valid(self : IpcSessionTokens) -> Bool {
  self.readonly_token.length() >= 32 &&
  self.control_token.length() >= 32 &&
  !constant_time_eq(self.readonly_token, self.control_token)
}

///|
/// Constant-time string comparison preventing timing leaks during token verification.
pub fn constant_time_eq(a : String, b : String) -> Bool {
  let ba = @utf8.encode(a)
  let bb = @utf8.encode(b)
  if ba.length() != bb.length() {
    return false
  }
  let mut diff = 0
  for i in 0..<ba.length() {
    diff = diff | (ba[i].to_int() ^ bb[i].to_int())
  }
  diff == 0
}

///|
/// Validate a presented IPC session token against the server's tiered tokens.
/// - `ReadOnly` scope accepts either `readonly_token` or `control_token`;
/// - `Control` scope accepts ONLY `control_token`;
/// - If the server configured no tokens (both empty), returns `true`.
pub fn validate_session_token(
  presented : String,
  tokens : IpcSessionTokens,
  required~ : IpcTokenScope = IpcTokenScope::ReadOnly,
) -> Bool {
  if tokens.readonly_token.length() == 0 && tokens.control_token.length() == 0 {
    return true
  }
  if presented.length() == 0 {
    return false
  }
  match required {
    IpcTokenScope::ReadOnly =>
      (
        tokens.readonly_token.length() > 0 &&
        constant_time_eq(presented, tokens.readonly_token)
      ) ||
      (
        tokens.control_token.length() > 0 &&
        constant_time_eq(presented, tokens.control_token)
      )
    IpcTokenScope::Control =>
      tokens.control_token.length() > 0 &&
      constant_time_eq(presented, tokens.control_token)
  }
}

///|
/// Encode raw random bytes into lowercase hexadecimal characters.
pub fn encode_hex_lower(bytes : Bytes) -> String {
  let hex = "0123456789abcdef"
  let sb = StringBuilder(capacity=bytes.length() * 2)
  for b in bytes {
    let v = b.to_int()
    sb.write_char(hex[(v >> 4) & 0xF].to_int().unsafe_to_char())
    sb.write_char(hex[v & 0xF].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Live instance metadata persisted in `.unmbt/kaguya/registry/<app_id>-<pid>.json`.
#derive(Eq, Debug)
pub(all) struct InstanceRecord {
  app_id : String
  instance_id : String
  display_name : String
  pid : Int32
  cwd : String
  mode : String
  endpoint : String
  started_at_ms : Int64
  readonly_token : String
  control_token : String
}

///|
/// Selector criteria used to deterministically route `kaguya ctl` or `--mcp-stdio`
/// without ever guessing across multiple live instances.
#derive(Eq, Debug)
pub(all) struct InstanceSelector {
  pid : Int32?
  endpoint : String?
  instance_id : String?
  cwd : String?
  app_id : String?
}

///|
/// Construct an empty `InstanceSelector`.
pub fn InstanceSelector::empty() -> InstanceSelector {
  { pid: None, endpoint: None, instance_id: None, cwd: None, app_id: None, }
}

///|
/// Outcome of deterministic multi-instance resolution.
#derive(Eq, Debug)
pub(all) enum InstanceResolution {
  Resolved(InstanceRecord)
  NotFound(message~ : String)
  Ambiguous(candidates~ : Array[InstanceRecord], message~ : String)
}

///|
/// Sanitize an identifier (such as `app_id` or `session_id`) for safe use in filenames and pipe names.
pub fn sanitize_id(raw : String) -> String {
  let sb = StringBuilder(capacity=raw.length())
  for ch in raw {
    let code = ch.to_int()
    let is_alnum = (code >= 48 && code <= 57) ||
      (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122)
    if is_alnum || ch == '-' || ch == '_' || ch == '.' {
      sb.write_char(ch)
    } else {
      sb.write_char('_')
    }
  }
  let res = sb.to_string()
  if res.length() == 0 {
    "kaguya"
  } else {
    res
  }
}

///|
/// Deterministic FNV-1a 32-bit hex hash (8 lowercase hex digits) used to scope Windows Named Pipes per user.
pub fn fnv1a_hex8(s : String) -> String {
  let bytes = @utf8.encode(s)
  let mut h : UInt32 = 2166136261U
  for b in bytes {
    h = (h ^ b.to_uint()) * 16777619U
  }
  let hex = "0123456789abcdef"
  let sb = StringBuilder(capacity=8)
  for shift in [28, 24, 20, 16, 12, 8, 4, 0] {
    let nibble = ((h >> shift) & 0xFU).reinterpret_as_int()
    sb.write_char(hex[nibble].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Normalize a filesystem path for cross-platform `cwd` comparison.
pub fn normalize_path(
  path : String,
  case_insensitive~ : Bool = false,
) -> String {
  let sb = StringBuilder(capacity=path.length())
  for ch in path {
    let c = if ch == '\\' { '/' } else { ch }
    if case_insensitive {
      let code = c.to_int()
      if code >= 65 && code <= 90 {
        sb.write_char((code + 32).unsafe_to_char())
      } else {
        sb.write_char(c)
      }
    } else {
      sb.write_char(c)
    }
  }
  let mut s = sb.to_string()
  while s.length() > 1 && s.has_suffix("/") {
    s = s[:s.length() - 1].to_owned()
  }
  s
}

///|
/// Compute the user-private `.unmbt/kaguya` metadata root directory for the given platform & environment.
pub fn compute_namespace_root(
  platform : PlatformKind,
  local_appdata~ : String = "",
  xdg_runtime_dir~ : String = "",
  home~ : String = "",
  tmpdir~ : String = "",
) -> String {
  match platform {
    Windows =>
      if local_appdata.length() > 0 {
        "\{normalize_path(local_appdata)}/.unmbt/kaguya"
      } else if home.length() > 0 {
        "\{normalize_path(home)}/.unmbt/kaguya"
      } else {
        ".unmbt/kaguya"
      }
    Linux =>
      if xdg_runtime_dir.length() > 0 {
        "\{normalize_path(xdg_runtime_dir)}/.unmbt/kaguya"
      } else if home.length() > 0 {
        "\{normalize_path(home)}/.local/state/.unmbt/kaguya"
      } else if tmpdir.length() > 0 {
        "\{normalize_path(tmpdir)}/.unmbt/kaguya"
      } else {
        "/tmp/.unmbt/kaguya"
      }
    MacOS =>
      if home.length() > 0 {
        "\{normalize_path(home)}/Library/Application Support/.unmbt/kaguya"
      } else if tmpdir.length() > 0 {
        "\{normalize_path(tmpdir)}/.unmbt/kaguya"
      } else {
        "/tmp/.unmbt/kaguya"
      }
  }
}

///|
/// Compute the short socket directory for POSIX UDS endpoints (respecting macOS 104-byte `sun_path`).
pub fn compute_socket_dir(
  platform : PlatformKind,
  namespace_root : String,
  tmpdir~ : String = "",
) -> String {
  match platform {
    MacOS => {
      let base = if tmpdir.length() > 0 {
        normalize_path(tmpdir)
      } else {
        "/tmp"
      }
      "\{base}/.unmbt/kaguya/instances"
    }
    _ => "\{namespace_root}/instances"
  }
}

///|
/// Build the deterministic per-`(app_id, pid)` local IPC endpoint for the target platform.
pub fn build_endpoint_for(
  platform : PlatformKind,
  app_id : String,
  pid : Int32,
  username~ : String = "user",
  socket_dir~ : String = "/tmp/.unmbt/kaguya/instances",
) -> String {
  let clean_app = sanitize_id(app_id)
  match platform {
    Windows => {
      let uhash = fnv1a_hex8(username)
      "\\\\.\\pipe\\unmbt-kaguya-\{uhash}-\{clean_app}-\{pid}"
    }
    Linux | MacOS => "\{socket_dir}/\{clean_app}-\{pid}.sock"
  }
}

///|
/// Serialize an `InstanceRecord` to a compact JSON object string.
pub fn InstanceRecord::to_json_string(self : InstanceRecord) -> String {
  self.to_json().stringify()
}

///|
/// Convert an `InstanceRecord` to a sanitized `Json` object safe for external LLM / MCP
/// responses, omitting secret `readonly_token` and `control_token` credentials.
pub fn InstanceRecord::to_public_json(self : InstanceRecord) -> Json {
  let m : Map[String, Json] = Map([])
  m["app_id"] = Json::string(self.app_id)
  m["instance_id"] = Json::string(self.instance_id)
  m["display_name"] = Json::string(self.display_name)
  m["pid"] = Json::number(self.pid.to_double())
  m["cwd"] = Json::string(self.cwd)
  m["mode"] = Json::string(self.mode)
  m["endpoint"] = Json::string(self.endpoint)
  m["started_at_ms"] = Json::number(self.started_at_ms.to_double())
  Json::object(m)
}

///|
/// Convert an `InstanceRecord` to a `Json` object (including session tokens for private registry persistence).
pub fn InstanceRecord::to_json(self : InstanceRecord) -> Json {
  let m : Map[String, Json] = Map([])
  m["app_id"] = Json::string(self.app_id)
  m["instance_id"] = Json::string(self.instance_id)
  m["display_name"] = Json::string(self.display_name)
  m["pid"] = Json::number(self.pid.to_double())
  m["cwd"] = Json::string(self.cwd)
  m["mode"] = Json::string(self.mode)
  m["endpoint"] = Json::string(self.endpoint)
  m["started_at_ms"] = Json::number(self.started_at_ms.to_double())
  if self.readonly_token.length() > 0 {
    m["readonly_token"] = Json::string(self.readonly_token)
  }
  if self.control_token.length() > 0 {
    m["control_token"] = Json::string(self.control_token)
  }
  Json::object(m)
}

///|
/// Extract the `IpcSessionTokens` pair from this `InstanceRecord`.
pub fn InstanceRecord::tokens(self : InstanceRecord) -> IpcSessionTokens {
  { readonly_token: self.readonly_token, control_token: self.control_token, }
}

///|
fn j_str(m : Map[String, Json], key : String) -> String {
  match m.get(key) {
    Some(Json::String(s)) => s
    _ => ""
  }
}

///|
fn j_num(m : Map[String, Json], key : String) -> Double {
  match m.get(key) {
    Some(Json::Number(n, ..)) => n
    _ => 0.0
  }
}

///|
/// Parse an `InstanceRecord` from a JSON string.
pub fn InstanceRecord::from_json_string(raw : String) -> InstanceRecord? {
  let parsed = @json.parse(raw) catch { _ => return None }
  match parsed {
    Json::Object(m) => {
      let pid = j_num(m, "pid").to_int()
      let endpoint = j_str(m, "endpoint")
      if pid <= 0 || endpoint.length() == 0 {
        return None
      }
      Some({
        app_id: j_str(m, "app_id"),
        instance_id: j_str(m, "instance_id"),
        display_name: j_str(m, "display_name"),
        pid,
        cwd: j_str(m, "cwd"),
        mode: j_str(m, "mode"),
        endpoint,
        started_at_ms: j_num(m, "started_at_ms").to_int64(),
        readonly_token: j_str(m, "readonly_token"),
        control_token: j_str(m, "control_token"),
      })
    }
    _ => None
  }
}

///|
/// Deterministic multi-instance resolution following ADR-008 priority:
/// 1. Explicit `--endpoint`
/// 2. Explicit `--pid`
/// 3. Explicit `--instance` (`instance_id` or unique `display_name`)
/// 4. Dev-mode `cwd` match
/// 5. Single live instance auto-connect
/// 6. Multiple (`>= 2`) live instances -> NEVER guess; return `Ambiguous(candidates)`.
pub fn resolve_instance(
  instances : Array[InstanceRecord],
  selector : InstanceSelector,
  case_insensitive_paths~ : Bool = false,
) -> InstanceResolution {
  // Optional app_id pre-filter (applied unless explicit endpoint or pid overrides).
  let pool : Array[InstanceRecord] = match selector.app_id {
    Some(aid) =>
      if aid.length() > 0 {
        instances.filter(fn(r) { r.app_id == aid })
      } else {
        instances.copy()
      }
    None => instances.copy()
  }

  // 1. Explicit endpoint
  if selector.endpoint is Some(ep) && ep.length() > 0 {
    for r in instances {
      if r.endpoint == ep {
        return InstanceResolution::Resolved(r)
      }
    }
    return InstanceResolution::Resolved({
      app_id: selector.app_id.unwrap_or("direct"),
      instance_id: "",
      display_name: ep,
      pid: 0,
      cwd: "",
      mode: "direct",
      endpoint: ep,
      started_at_ms: 0L,
      readonly_token: "",
      control_token: "",
    })
  }

  // 2. Explicit PID
  if selector.pid is Some(target_pid) {
    for r in instances {
      if r.pid == target_pid {
        return InstanceResolution::Resolved(r)
      }
    }
    return InstanceResolution::NotFound(
      message="no live Kaguya instance found with pid=\{target_pid}",
    )
  }

  // 3. Explicit instance_id (or display_name)
  if selector.instance_id is Some(target_id) && target_id.length() > 0 {
    let exact = pool.filter(fn(r) { r.instance_id == target_id })
    if exact.length() == 1 {
      return InstanceResolution::Resolved(exact[0])
    } else if exact.length() > 1 {
      return InstanceResolution::Ambiguous(
        candidates=exact,
        message="AMBIGUOUS_INSTANCE: multiple live instances share instance_id='\{target_id}'; disambiguate with --pid",
      )
    }
    let by_name = pool.filter(fn(r) { r.display_name == target_id })
    if by_name.length() == 1 {
      return InstanceResolution::Resolved(by_name[0])
    } else if by_name.length() > 1 {
      return InstanceResolution::Ambiguous(
        candidates=by_name,
        message="AMBIGUOUS_INSTANCE: multiple live instances share display_name='\{target_id}'; disambiguate with --pid",
      )
    }
    return InstanceResolution::NotFound(
      message="no live Kaguya instance matching instance='\{target_id}'",
    )
  }

  if pool.length() == 0 {
    return InstanceResolution::NotFound(
      message="no live Kaguya instances found in .unmbt/kaguya/registry",
    )
  }

  // 4. Dev-mode cwd auto-match
  if selector.cwd is Some(cur_cwd) && cur_cwd.length() > 0 {
    let norm_cur = normalize_path(
      cur_cwd,
      case_insensitive=case_insensitive_paths,
    )
    let matched = pool.filter(fn(r) {
      r.mode == "dev" &&
      r.cwd.length() > 0 &&
      normalize_path(r.cwd, case_insensitive=case_insensitive_paths) == norm_cur
    })
    if matched.length() == 1 {
      return InstanceResolution::Resolved(matched[0])
    } else if matched.length() > 1 {
      return InstanceResolution::Ambiguous(
        candidates=matched,
        message="AMBIGUOUS_INSTANCE: multiple dev instances running in cwd='\{cur_cwd}'; specify --pid or --instance",
      )
    }
  }

  // 5. Single live instance auto-connect
  if pool.length() == 1 {
    return InstanceResolution::Resolved(pool[0])
  }

  // 6. Never guess when >= 2 live instances exist
  InstanceResolution::Ambiguous(
    candidates=pool,
    message="AMBIGUOUS_INSTANCE: \{pool.length()} live instances running; select one via --instance, --pid, or kaguya_select_instance",
  )
}
