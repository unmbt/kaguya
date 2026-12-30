///|
extern "c" fn c_ctl_stdin_read_line() -> Bytes = "kaguya_ctl_stdin_read_line"

///|
#borrow(line)
extern "c" fn c_ctl_stdout_write_line(line : Bytes) -> Int32 = "kaguya_ctl_stdout_write_line"

///|
priv struct CtlOpts {
  mut pid : Int32?
  mut instance_id : String?
  mut endpoint : String?
  mut app_id : String?
  mut session : String
  mut raw_json : Bool
  positional : Array[String]
  flags : Map[String, String]
  bool_flags : Map[String, Bool]
}

///|
fn parse_int_opt(s : String) -> Int32? {
  let mut acc = 0
  let mut neg = false
  let mut has_digit = false
  let mut idx = 0
  for ch in s {
    if idx == 0 && ch == '-' {
      neg = true
      idx = idx + 1
      continue
    }
    let code = ch.to_int()
    if code >= 48 && code <= 57 {
      has_digit = true
      acc = acc * 10 + (code - 48)
    } else {
      return None
    }
    idx = idx + 1
  }
  if !has_digit {
    None
  } else if neg {
    Some(-acc)
  } else {
    Some(acc)
  }
}

///|
fn parse_double_opt(s : String) -> Double? {
  let mut int_p = 0.0
  let mut frac_p = 0.0
  let mut scale = 0.1
  let mut in_frac = false
  let mut neg = false
  let mut has_digit = false
  let mut idx = 0
  for ch in s {
    if idx == 0 && ch == '-' {
      neg = true
      idx = idx + 1
      continue
    }
    if ch == '.' && !in_frac {
      in_frac = true
      idx = idx + 1
      continue
    }
    let code = ch.to_int()
    if code >= 48 && code <= 57 {
      has_digit = true
      let d = (code - 48).to_double()
      if in_frac {
        frac_p = frac_p + d * scale
        scale = scale * 0.1
      } else {
        int_p = int_p * 10.0 + d
      }
    } else {
      return None
    }
    idx = idx + 1
  }
  if !has_digit {
    None
  } else {
    let v = int_p + frac_p
    Some(if neg { -v } else { v })
  }
}

///|
fn parse_ctl_args(args : Array[String]) -> CtlOpts {
  let opts : CtlOpts = {
    pid: None,
    instance_id: None,
    endpoint: None,
    app_id: None,
    session: "default",
    raw_json: false,
    positional: [],
    flags: Map([]),
    bool_flags: Map([]),
  }
  let env_inst = @local_ipc.env_var("KAGUYA_INSTANCE")
  if env_inst.length() > 0 {
    opts.instance_id = Some(env_inst)
  }
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    if arg == "--pid" && i + 1 < args.length() {
      opts.pid = parse_int_opt(args[i + 1])
      i = i + 2
    } else if arg == "--instance" && i + 1 < args.length() {
      opts.instance_id = Some(args[i + 1])
      i = i + 2
    } else if arg == "--endpoint" && i + 1 < args.length() {
      opts.endpoint = Some(args[i + 1])
      i = i + 2
    } else if arg == "--app-id" && i + 1 < args.length() {
      opts.app_id = Some(args[i + 1])
      i = i + 2
    } else if arg == "--session" && i + 1 < args.length() {
      opts.session = args[i + 1]
      i = i + 2
    } else if arg == "--json" {
      opts.raw_json = true
      i = i + 1
    } else if arg == "--settle" ||
      arg == "--ime" ||
      arg == "-i" ||
      arg == "--interactive" ||
      arg == "--all" ||
      arg == "--reload" {
      opts.bool_flags[arg] = true
      i = i + 1
    } else if (
        arg == "--component" ||
        arg == "--prefix" ||
        arg == "--value" ||
        arg == "--text" ||
        arg == "--x" ||
        arg == "--y" ||
        arg == "--dx" ||
        arg == "--dy" ||
        arg == "--key" ||
        arg == "--max-frames" ||
        arg == "--timeout-ms" ||
        arg == "--confirm-token" ||
        arg == "--index" ||
        arg == "--direction" ||
        arg == "--query" ||
        arg == "--deltas" ||
        arg == "--name" ||
        arg == "--mount" ||
        arg == "--limit" ||
        arg == "--scope" ||
        arg == "--depth"
      ) &&
      i + 1 < args.length() {
      opts.flags[arg] = args[i + 1]
      i = i + 2
    } else {
      opts.positional.push(arg)
      i = i + 1
    }
  }
  opts
}

///|
fn session_binding_name(session : String) -> String {
  "ctl_binding_\{session}"
}

///|
fn save_session_target(
  session : String,
  rec : @local_ipc.InstanceRecord,
) -> Bool {
  @local_ipc.write_session_file(
    session_binding_name(session),
    rec.to_json_string(),
  )
}

///|
fn load_session_target(session : String) -> @local_ipc.InstanceRecord? {
  match @local_ipc.read_session_file(session_binding_name(session)) {
    Some(raw) =>
      match @local_ipc.InstanceRecord::from_json_string(raw) {
        Some(rec) =>
          if @local_ipc.is_pid_alive(rec.pid) {
            Some(rec)
          } else {
            None
          }
        None => None
      }
    None => None
  }
}

///|
fn resolve_target_instance(
  opts : CtlOpts,
) -> Result[@local_ipc.InstanceRecord, String] {
  let has_explicit = opts.pid is Some(_) ||
    opts.endpoint is Some(_) ||
    opts.instance_id is Some(_)
  if !has_explicit {
    if load_session_target(opts.session) is Some(bound) {
      return Ok(bound)
    }
  }
  let selector : @local_ipc.InstanceSelector = {
    pid: opts.pid,
    endpoint: opts.endpoint,
    instance_id: opts.instance_id,
    cwd: Some(@local_ipc.current_cwd()),
    app_id: opts.app_id,
  }
  match @local_ipc.resolve_live_instance(selector) {
    Resolved(rec) => Ok(rec)
    NotFound(message~) => Err(message)
    Ambiguous(candidates~, message~) => {
      let sb = StringBuilder()
      sb.write_string("\{message}\n")
      for c in candidates {
        sb.write_string(
          "  pid=\{c.pid} instance=\{c.instance_id} mode=\{c.mode} display=\"\{c.display_name}\" cwd=\{c.cwd}\n",
        )
      }
      sb.write_string(
        "Hint: run `kaguya_ctl use <instance_id|pid>` or pass `--pid` / `--instance`.",
      )
      Err(sb.to_string())
    }
  }
}

///|
fn send_rpc(
  endpoint : String,
  method_name : String,
  params : Map[String, Json],
  auth_token~ : String = "",
) -> Result[Json, String] {
  let client = match @local_ipc.IpcClient::connect(endpoint, timeout_ms=2000) {
    Some(c) => c
    None => return Err("failed to connect to IPC endpoint '\{endpoint}'")
  }
  let req : Map[String, Json] = Map([])
  req["id"] = Json::number(1.0)
  req["method"] = Json::string(method_name)
  req["params"] = Json::object(params)
  if auth_token.length() > 0 {
    req["_auth_token"] = Json::string(auth_token)
  }
  let raw_resp = client.request(Json::object(req).stringify(), timeout_ms=10000)
  client.close()
  match raw_resp {
    None => Err("no response from endpoint '\{endpoint}'")
    Some(line) => {
      let parsed = @json.parse(line) catch {
        err => return Err("invalid JSON response: \{err}")
      }
      match parsed {
        Json::Object(o) =>
          match o.get("ok") {
            Some(Json::True) => Ok(o.get("result").unwrap_or(Json::null()))
            _ => {
              let msg = match o.get("error") {
                Some(Json::Object(eo)) => {
                  let code = match eo.get("code") {
                    Some(Json::String(s)) => s
                    _ => "ERROR"
                  }
                  let m = match eo.get("message") {
                    Some(Json::String(s)) => s
                    _ => "unknown error"
                  }
                  "\{code}: \{m}"
                }
                _ => line
              }
              Err(msg)
            }
          }
        _ => Err("unexpected non-object response")
      }
    }
  }
}

///|
fn print_skill_doc() -> Unit {
  let doc =
    #|# Kaguya Agent Skill (`kaguya_ctl` & Dev MCP v0.2)
    #|
    #|Build, audit, and operate `unmbt/kaguya` MoonBit GUI applications with zero-drift semantics:
    #|monotonic `@eN` references (tombstoned on unmount), 2-space hierarchy indentation, `[redacted]`
    #|secret fields, two-phase destructive confirmation, CSPRNG tiered IPC session tokens, and
    #|unified Dev MCP / `kaguya_ctl` automation.
    #|
    #|## Architecture Rules (Non-Negotiable)
    #|1. **Run-once Components**: Component functions run once on mount. NEVER read `sig.get()` bare at the top level of a component; wrap dynamic UI in `text_dyn(fn() { ... })`, `show(fn() { ... }, ...)`, `for_each(...)`, or `Style::of([bg_dyn(...)])`.
    #|2. **Dual-Target Isolation**: Pure packages (`ui_reactive`, `ui_protocol`, `ui_dsl`, `ui_widgets`, `engine_core`, `ui_svg`, `ui_lottie`, `ui_mcp`, `platform_shell`, `ui_webview`) must pass `moon check --deny-warn --target all` with zero Native FFI or V8 imports.
    #|3. **Release Zero Bloat**: Never import `dev_host_v8` or `unmbt/v8` into Release targets. Optional packages (`ui_mcp`, `ui_svg`, `ui_lottie`, `platform_shell`, `ui_webview`) link at `0B` delta when unused.
    #|4. **Native Optional Params & `Style::of`**: Pass `bg=color`, `test_id="id"`, `style=Style::of([...])` directly (never wrap in `Some(...)`).
    #|5. **Render-Thread Animations**: Drive transitions via `animate=Transition::spring_duration(...)` / `theme_transition()`; never animate by calling `sig.set` on a timer.
    #|6. **Headless-First Verification**: Verify logic and layout deterministically via `HeadlessApp` + `AutomationDispatcher` before visual PNG checks.
    #|
    #|## Build Loop (Coding Agent Workflow)
    #|1. Discover & bind live `kaguya_dev` instance (never guesses across >= 2 instances):
    #|   `kaguya_ctl list`
    #|   `kaguya_ctl use <instance_id|pid>`
    #|2. Inspect compact semantic tree (`@eN [role] "label" key=<test_id>`), with optional subtree pruning:
    #|   `kaguya_ctl snapshot -i`
    #|   `kaguya_ctl snapshot --scope @e3 --depth 2`
    #|3. Act with automatic Post-Settle receipt (diff + Live Region announcements + `pending_tasks`):
    #|   `kaguya_ctl fill @e1 "测试中文" --ime --settle`
    #|   `kaguya_ctl press @e2 --settle`
    #|   `kaguya_ctl act @e3 scroll_to_index --index 5000 --settle`
    #|4. Static lint & runtime diagnostics (`KGY001..KGY004`, `UntrackedRead`, `DisposedDepended`):
    #|   `kaguya vet`
    #|   `kaguya_ctl diagnostics`
    #|   `kaguya_ctl errors`
    #|   `kaguya_ctl hmr-wait`
    #|5. Audit layout & WCAG contrast automatically (text clipping, 0px collapse, overlay occlusion, contrast + `fix_hint`):
    #|   `kaguya_ctl audit`
    #|6. Trace causal frame commits (`file.mbt:line -> effects -> layout/glyphs`) and Signal state:
    #|   `kaguya_ctl trace --limit 10`
    #|   `kaguya_ctl state --component TodoApp`
    #|7. Capture PNGs, animation keyframe strips, or export a deterministic `*_wbtest.mbt`:
    #|   `kaguya_ctl screenshot check.png`
    #|   `kaguya_ctl strip anim.png --deltas 0,32,64,128`
    #|   `kaguya_ctl export-wbtest --name todo_flow --mount "todo_app()"`
    #|8. Connect any MCP coding client directly to the 13-tool Dev MCP Server over stdio:
    #|   `kaguya_ctl mcp-stdio`
    #|   Tools: dev_query_api, dev_vet_and_build, dev_get_diagnostics, dev_audit_layout, dev_matrix_audit, dev_diff_visual, dev_trace_reactivity, dev_capture_strip, dev_export_wbtest, dev_snapshot, dev_act, dev_state, dev_hmr_status.
    #|
    #|## Safety & Operate Loop Rules
    #|- `@eN` refs are monotonic and bound to `(NodeId, Generation)`; unmounted refs enter tombstones and return `STALE_REF`.
    #|- Sensitive fields (`text_input(secret=true)`) always emit `value="[redacted]"` across snapshots and A11y bridges.
    #|- Destructive buttons (`button(..., destructive=true)`) and destructive Tier 1 MCP tools return `CONFIRM_REQUIRED` with a short-lived one-time `confirm_token`; never bypass user confirmation.
    #|- Local IPC enforces CSPRNG tiered session tokens (`readonly_token` / `control_token`) stored in user-private `0600`/DACL registry files.
  println(doc)
}

///|
fn parse_deltas_csv(csv : String) -> Array[Double] {
  let out : Array[Double] = []
  let sb = StringBuilder()
  for ch in csv {
    if ch == ',' {
      if parse_double_opt(sb.to_string()) is Some(v) {
        out.push(v)
      }
      sb.reset()
    } else if ch != ' ' {
      sb.write_char(ch)
    }
  }
  if parse_double_opt(sb.to_string()) is Some(v) {
    out.push(v)
  }
  out
}

///|
fn main {
  let opts = parse_ctl_args(@env.args())
  if opts.positional.length() == 0 {
    println(
      "Usage: kaguya_ctl <list|use|snapshot|press|fill|act|input|idle|state|errors|diagnostics|audit|trace|hmr-wait|stats|tree|screenshot|strip|export-wbtest|rewind|mcp-stdio|skill> [options]",
    )
    return
  }
  let cmd = opts.positional[0]
  if cmd == "skill" {
    print_skill_doc()
    return
  }
  if cmd == "list" {
    let live = @local_ipc.list_live_instances(app_id=opts.app_id)
    if opts.raw_json {
      println(Json::array(live.map(fn(r) { r.to_json() })).stringify(indent=2))
      return
    }
    if live.length() == 0 {
      println("(no live Kaguya instances found)")
      return
    }
    for r in live {
      println(
        "pid=\{r.pid}  instance=\{r.instance_id}  mode=\{r.mode}  app=\{r.app_id}  display=\"\{r.display_name}\"  cwd=\{r.cwd}  endpoint=\{r.endpoint}",
      )
    }
    return
  }
  if cmd == "use" {
    if opts.positional.length() < 2 {
      println("ERROR: usage: kaguya_ctl use <instance_id|pid>")
      abort("missing use target")
    }
    let arg = opts.positional[1]
    let sel : @local_ipc.InstanceSelector = match parse_int_opt(arg) {
      Some(p) => { ..@local_ipc.InstanceSelector::empty(), pid: Some(p), }
      None =>
        { ..@local_ipc.InstanceSelector::empty(), instance_id: Some(arg), }
    }
    match @local_ipc.resolve_live_instance(sel) {
      Resolved(rec) => {
        let _ = save_session_target(opts.session, rec)
        println(
          "Bound session '\{opts.session}' -> pid=\{rec.pid} instance=\{rec.instance_id} (\{rec.endpoint})",
        )
      }
      NotFound(message~) => {
        println("ERROR: \{message}")
        abort("target not found")
      }
      Ambiguous(message~, ..) => {
        println("ERROR: \{message}")
        abort("ambiguous target")
      }
    }
    return
  }

  let target = match resolve_target_instance(opts) {
    Ok(r) => r
    Err(msg) => {
      println("ERROR: \{msg}")
      abort("instance resolution failed")
    }
  }
  let ep = target.endpoint
  let auth_tok = if target.control_token.length() > 0 {
    target.control_token
  } else {
    target.readonly_token
  }
  let rpc = fn(
    method_name : String,
    params : Map[String, Json],
  ) -> Result[Json, String] {
    send_rpc(ep, method_name, params, auth_token=auth_tok)
  }

  match cmd {
    "mcp-stdio" => {
      // Thin stdio JSON-RPC 2.0 proxy exposing the unified Dev MCP Server on `kaguya_dev`.
      while true {
        let raw = c_ctl_stdin_read_line()
        if raw.length() == 0 {
          break
        }
        let line = @utf8.decode(raw[1:]) catch { _ => continue }
        if line.length() == 0 {
          continue
        }
        let p : Map[String, Json] = Map([])
        p["jsonrpc_line"] = Json::string(line)
        match rpc("dev_mcp", p) {
          Ok(Json::Object(res_o)) =>
            if res_o.get("response") is Some(resp) && !(resp is Json::Null) {
              let _ = c_ctl_stdout_write_line(@utf8.encode(resp.stringify()))
            }
          Ok(_) => ()
          Err(msg) => {
            let e : Map[String, Json] = Map([])
            e["code"] = Json::number(-32004.0)
            e["message"] = Json::string(msg)
            let m : Map[String, Json] = Map([])
            m["jsonrpc"] = Json::string("2.0")
            m["id"] = Json::null()
            m["error"] = Json::object(e)
            let _ = c_ctl_stdout_write_line(
              @utf8.encode(Json::object(m).stringify()),
            )
          }
        }
      }
      return
    }
    "diagnostics" =>
      match rpc("dev_get_diagnostics", Map([])) {
        Ok(res) => println(res.stringify(indent=2))
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("diagnostics failed")
        }
      }
    "audit" =>
      match rpc("dev_audit_layout", Map([])) {
        Ok(res) => println(res.stringify(indent=2))
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("audit failed")
        }
      }
    "trace" => {
      let params : Map[String, Json] = Map([])
      if opts.flags.get("--limit") is Some(s) && parse_double_opt(s) is Some(n) {
        params["limit"] = Json::number(n)
      }
      match rpc("dev_trace_reactivity", params) {
        Ok(res) => println(res.stringify(indent=2))
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("trace failed")
        }
      }
    }
    "strip" => {
      if opts.positional.length() < 2 {
        println(
          "ERROR: usage: kaguya_ctl strip <out.png> [--deltas 0,32,64,128]",
        )
        abort("missing strip output path")
      }
      let params : Map[String, Json] = Map([])
      params["path"] = Json::string(opts.positional[1])
      if opts.flags.get("--deltas") is Some(csv) {
        let ds = parse_deltas_csv(csv)
        if ds.length() > 0 {
          params["deltas_ms"] = Json::array(ds.map(fn(v) { Json::number(v) }))
        }
      }
      match rpc("dev_capture_strip", params) {
        Ok(res) => println(res.stringify(indent=2))
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("strip failed")
        }
      }
    }
    "export-wbtest" => {
      let params : Map[String, Json] = Map([])
      params["session_id"] = Json::string(opts.session)
      if opts.flags.get("--name") is Some(n) {
        params["test_name"] = Json::string(n)
      }
      if opts.flags.get("--mount") is Some(m) {
        params["mount_expr"] = Json::string(m)
      }
      match rpc("dev_export_wbtest", params) {
        Ok(res) =>
          if opts.raw_json {
            println(res.stringify(indent=2))
          } else {
            match res {
              Json::Object(o) =>
                if o.get("source") is Some(Json::String(src)) {
                  println(src)
                } else {
                  println(res.stringify(indent=2))
                }
              _ => println(res.stringify(indent=2))
            }
          }
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("export-wbtest failed")
        }
      }
    }
    "snapshot" => {
      let params : Map[String, Json] = Map([])
      params["session_id"] = Json::string(opts.session)
      let interactive = !opts.bool_flags.contains("--all")
      params["interactive"] = Json::boolean(interactive)
      if opts.flags.get("--scope") is Some(sc) {
        params["scope"] = Json::string(sc)
      }
      if opts.flags.get("--depth") is Some(ds) &&
        parse_double_opt(ds) is Some(d) {
        params["depth"] = Json::number(d)
      }
      match rpc("snapshot", params) {
        Ok(res) =>
          if opts.raw_json {
            println(res.stringify(indent=2))
          } else {
            match res {
              Json::Object(o) =>
                match o.get("snapshot") {
                  Some(Json::String(s)) => println(s)
                  _ => println(res.stringify())
                }
              _ => println(res.stringify())
            }
          }
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("snapshot failed")
        }
      }
    }
    "press" => {
      if opts.positional.length() < 2 {
        println("ERROR: usage: kaguya_ctl press <@eN|key=...> [--settle]")
        abort("missing press target")
      }
      let params : Map[String, Json] = Map([])
      params["session_id"] = Json::string(opts.session)
      params["target"] = Json::string(opts.positional[1])
      params["action"] = Json::string("press")
      params["settle"] = Json::boolean(opts.bool_flags.contains("--settle"))
      if opts.flags.get("--confirm-token") is Some(tok) {
        params["confirm_token"] = Json::string(tok)
      }
      match rpc("act", params) {
        Ok(res) =>
          if opts.raw_json {
            println(res.stringify(indent=2))
          } else {
            match res {
              Json::Object(o) =>
                match o.get("diff") {
                  Some(Json::String(d)) => println(d)
                  _ => println("OK")
                }
              _ => println("OK")
            }
          }
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("press failed")
        }
      }
    }
    "fill" => {
      if opts.positional.length() < 3 {
        println(
          "ERROR: usage: kaguya_ctl fill <@eN|key=...> <text> [--ime] [--settle]",
        )
        abort("missing fill arguments")
      }
      let elem = opts.positional[1]
      let text = opts.positional[2]
      let settle = opts.bool_flags.contains("--settle")
      let use_ime = opts.bool_flags.contains("--ime")
      if use_ime {
        let fp : Map[String, Json] = Map([])
        fp["session_id"] = Json::string(opts.session)
        fp["target"] = Json::string(elem)
        fp["action"] = Json::string("focus")
        if rpc("act", fp) is Err(msg) {
          println("ERROR: \{msg}")
          abort("fill focus failed")
        }
        let pp : Map[String, Json] = Map([])
        pp["kind"] = Json::string("ime_preedit")
        pp["preedit"] = Json::string(text)
        let _ = rpc("input", pp)
        let cp : Map[String, Json] = Map([])
        cp["session_id"] = Json::string(opts.session)
        cp["kind"] = Json::string("ime_commit")
        cp["text"] = Json::string(text)
        cp["settle"] = Json::boolean(settle)
        match rpc("input", cp) {
          Ok(res) =>
            if opts.raw_json {
              println(res.stringify(indent=2))
            } else {
              match res {
                Json::Object(o) =>
                  match o.get("diff") {
                    Some(Json::String(d)) => println(d)
                    _ => println("OK")
                  }
                _ => println("OK")
              }
            }
          Err(msg) => {
            println("ERROR: \{msg}")
            abort("fill ime_commit failed")
          }
        }
      } else {
        let params : Map[String, Json] = Map([])
        params["session_id"] = Json::string(opts.session)
        params["target"] = Json::string(elem)
        params["action"] = Json::string("set_value")
        params["value"] = Json::string(text)
        params["settle"] = Json::boolean(settle)
        match rpc("act", params) {
          Ok(res) =>
            if opts.raw_json {
              println(res.stringify(indent=2))
            } else {
              match res {
                Json::Object(o) =>
                  match o.get("diff") {
                    Some(Json::String(d)) => println(d)
                    _ => println("OK")
                  }
                _ => println("OK")
              }
            }
          Err(msg) => {
            println("ERROR: \{msg}")
            abort("fill failed")
          }
        }
      }
    }
    "act" => {
      if opts.positional.length() < 3 {
        println(
          "ERROR: usage: kaguya_ctl act <target> <action> [--value V] [--text T] [--settle]",
        )
        abort("missing act args")
      }
      let params : Map[String, Json] = Map([])
      params["session_id"] = Json::string(opts.session)
      params["target"] = Json::string(opts.positional[1])
      params["action"] = Json::string(opts.positional[2])
      if opts.flags.get("--value") is Some(v) {
        params["value"] = Json::string(v)
      }
      if opts.flags.get("--text") is Some(t) {
        params["text"] = Json::string(t)
      }
      if opts.flags.get("--index") is Some(s) && parse_double_opt(s) is Some(v) {
        params["index"] = Json::number(v)
      }
      if opts.flags.get("--direction") is Some(d) {
        params["direction"] = Json::string(d)
      }
      if opts.flags.get("--query") is Some(q) {
        params["query"] = Json::string(q)
      }
      if opts.flags.get("--confirm-token") is Some(tok) {
        params["confirm_token"] = Json::string(tok)
      }
      params["settle"] = Json::boolean(opts.bool_flags.contains("--settle"))
      match rpc("act", params) {
        Ok(res) => println(res.stringify(indent=2))
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("act failed")
        }
      }
    }
    "input" => {
      if opts.positional.length() < 2 {
        println(
          "ERROR: usage: kaguya_ctl input <kind> [--x N --y N --text T --key N --settle]",
        )
        abort("missing input kind")
      }
      let params : Map[String, Json] = Map([])
      params["session_id"] = Json::string(opts.session)
      params["kind"] = Json::string(opts.positional[1])
      if opts.flags.get("--x") is Some(s) && parse_double_opt(s) is Some(v) {
        params["x"] = Json::number(v)
      }
      if opts.flags.get("--y") is Some(s) && parse_double_opt(s) is Some(v) {
        params["y"] = Json::number(v)
      }
      if opts.flags.get("--dx") is Some(s) && parse_double_opt(s) is Some(v) {
        params["dx"] = Json::number(v)
      }
      if opts.flags.get("--dy") is Some(s) && parse_double_opt(s) is Some(v) {
        params["dy"] = Json::number(v)
      }
      if opts.flags.get("--key") is Some(s) && parse_double_opt(s) is Some(v) {
        params["key_code"] = Json::number(v)
      }
      if opts.flags.get("--text") is Some(t) {
        params["text"] = Json::string(t)
      }
      params["settle"] = Json::boolean(opts.bool_flags.contains("--settle"))
      match rpc("input", params) {
        Ok(res) => println(res.stringify(indent=2))
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("input failed")
        }
      }
    }
    "idle" => {
      let params : Map[String, Json] = Map([])
      if opts.flags.get("--max-frames") is Some(s) &&
        parse_double_opt(s) is Some(v) {
        params["max_frames"] = Json::number(v)
      }
      match rpc("idle", params) {
        Ok(res) => println(res.stringify(indent=2))
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("idle failed")
        }
      }
    }
    "state" => {
      let params : Map[String, Json] = Map([])
      if opts.flags.get("--component") is Some(c) {
        params["component"] = Json::string(c)
      } else if opts.flags.get("--prefix") is Some(p) {
        params["prefix"] = Json::string(p)
      }
      match rpc("state", params) {
        Ok(res) =>
          if opts.raw_json {
            println(res.stringify(indent=2))
          } else {
            match res {
              Json::Object(o) => {
                if o.get("entries") is Some(Json::Array(arr)) {
                  if arr.length() == 0 {
                    println("(no persisted HostStateStore entries)")
                  }
                  for item in arr {
                    if item is Json::Object(e) {
                      let ip = match e.get("instance_path") {
                        Some(Json::String(s)) => s
                        _ => ""
                      }
                      let sk = match e.get("slot_key") {
                        Some(Json::String(s)) => s
                        _ => ""
                      }
                      let bt = match e.get("base_type") {
                        Some(Json::String(s)) => s
                        _ => ""
                      }
                      let val = match e.get("value") {
                        Some(Json::String(s)) => s
                        _ => ""
                      }
                      println("\{ip}::\{sk} (\{bt}) = \{val}")
                    }
                  }
                }
                if o.get("reactive_graph") is Some(Json::Object(g)) &&
                  g.get("summary") is Some(Json::String(s)) {
                  println("reactive_graph: \{s}")
                }
              }
              _ => println(res.stringify())
            }
          }
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("state failed")
        }
      }
    }
    "errors" =>
      match rpc("errors", Map([])) {
        Ok(res) =>
          if opts.raw_json {
            println(res.stringify(indent=2))
          } else {
            match res {
              Json::Object(o) =>
                if o.get("has_error") is Some(Json::True) {
                  println(res.stringify(indent=2))
                } else {
                  println("No errors.")
                }
              _ => println(res.stringify())
            }
          }
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("errors failed")
        }
      }
    "hmr-wait" | "hmr_wait" => {
      let rpc_name = if opts.bool_flags.contains("--reload") {
        "hmr_reload"
      } else {
        "hmr_wait"
      }
      match rpc(rpc_name, Map([])) {
        Ok(res) => println(res.stringify(indent=2))
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("hmr-wait failed")
        }
      }
    }
    "stats" | "tree" =>
      match rpc(cmd, Map([])) {
        Ok(res) => println(res.stringify(indent=2))
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("\{cmd} failed")
        }
      }
    "screenshot" => {
      if opts.positional.length() < 2 {
        println("ERROR: usage: kaguya_ctl screenshot <out.png>")
        abort("missing screenshot path")
      }
      let params : Map[String, Json] = Map([])
      params["path"] = Json::string(opts.positional[1])
      match rpc("capture", params) {
        Ok(res) => println(res.stringify(indent=2))
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("screenshot failed")
        }
      }
    }
    "rewind" => {
      let op = if opts.positional.length() >= 2 {
        opts.positional[1]
      } else {
        "list"
      }
      let params : Map[String, Json] = Map([])
      params["op"] = Json::string(op)
      if opts.positional.length() >= 3 &&
        parse_double_opt(opts.positional[2]) is Some(f) {
        params["frame"] = Json::number(f)
      }
      if opts.positional.length() >= 4 {
        params["path"] = Json::string(opts.positional[3])
      }
      match rpc("rewind", params) {
        Ok(res) => println(res.stringify(indent=2))
        Err(msg) => {
          println("ERROR: \{msg}")
          abort("rewind failed")
        }
      }
    }
    "effects" => {
      let sub = if opts.positional.length() >= 2 {
        opts.positional[1]
      } else {
        "list"
      }
      match sub {
        "list" =>
          match rpc("effects_list", Map([])) {
            Ok(res) => println(res.stringify(indent=2))
            Err(msg) => {
              println("ERROR: \{msg}")
              abort("effects list failed")
            }
          }
        "set" => {
          if opts.positional.length() < 5 {
            println(
              "ERROR: usage: kaguya_ctl effects set <target> <slot> <value>",
            )
            abort("missing effects set args")
          }
          let params : Map[String, Json] = Map([])
          params["target"] = Json::string(opts.positional[2])
          match parse_double_opt(opts.positional[3]) {
            Some(s) => params["slot"] = Json::number(s)
            None => {
              println("ERROR: invalid slot '\{opts.positional[3]}'")
              abort("invalid slot")
            }
          }
          match parse_double_opt(opts.positional[4]) {
            Some(v) => params["value"] = Json::number(v)
            None => {
              println("ERROR: invalid value '\{opts.positional[4]}'")
              abort("invalid value")
            }
          }
          match rpc("effects_set", params) {
            Ok(res) => println(res.stringify(indent=2))
            Err(msg) => {
              println("ERROR: \{msg}")
              abort("effects set failed")
            }
          }
        }
        _ => {
          println("ERROR: usage: kaguya_ctl effects <list|set ...>")
          abort("unknown effects subcommand")
        }
      }
    }
    "quality" =>
      if opts.positional.length() >= 2 {
        let params : Map[String, Json] = Map([])
        params["tier"] = Json::string(opts.positional[1])
        match rpc("quality_set", params) {
          Ok(res) => println(res.stringify(indent=2))
          Err(msg) => {
            println("ERROR: \{msg}")
            abort("quality set failed")
          }
        }
      } else {
        match rpc("quality_get", Map([])) {
          Ok(res) => println(res.stringify(indent=2))
          Err(msg) => {
            println("ERROR: \{msg}")
            abort("quality get failed")
          }
        }
      }
    _ => {
      println("ERROR: unknown command '\{cmd}'")
      abort("unknown command")
    }
  }
}
