///|
/// Opt-in policy for Tier 2 generic UI automation tools in Release applications.
/// Defaults strictly to `Off` per ADR-008 so Release apps expose only explicit Tier 1 business tools unless opted in.
#derive(Eq, Debug)
pub(all) enum UiToolMode {
  Off
  ReadOnly
  Full
}

///|
/// Connection strategy for `--mcp-stdio` thin proxy when no live GUI instance is running.
#derive(Eq, Debug)
pub(all) enum ProxyLaunchPolicy {
  ConnectExisting
  AutoLaunch
  Headless
}

///|
priv struct ToolDef {
  name : String
  description : String
  schema : Schema
  handler : (ToolArgs) -> ToolResult raise ToolError
}

///|
priv struct ResourceDef {
  uri : String
  name : String
  description : String
  mime_type : String
  reader : () -> String
}

///|
/// Pure MoonBit MCP Server contract supporting Tier 1 Signal-bound business Tools & Resources
/// (with `Effect`-driven `notifications/resources/updated`) and opt-in Tier 2 UI Tools.
/// Compiles cleanly across `native`, `js`, `wasm`, and `wasm-gc` with zero V8 dependency.
pub struct Server {
  name : String
  version : String
  mut instance_id : String
  mut display_name : String
  mut ui_tool_mode : UiToolMode
  priv tools : Array[ToolDef]
  priv tool_index : Map[String, Int32]
  priv resources : Array[ResourceDef]
  priv resource_index : Map[String, Int32]
  priv subscribed_uris : Map[String, Bool]
  priv session : @engine_core.AutomationSession
  mut on_metadata_change : (String, String) -> Unit
  mut on_notification : (String) -> Unit
}

///|
/// Create a new MCP `Server` with Tier 2 UI tools disabled by default (`UiToolMode::Off`).
pub fn Server::new(
  name~ : String = "kaguya-app",
  version~ : String = "0.1.0",
  instance_id~ : String = "",
  display_name~ : String = "",
) -> Server {
  let srv : Server = {
    name,
    version,
    instance_id,
    display_name,
    ui_tool_mode: UiToolMode::Off,
    tools: [],
    tool_index: Map([]),
    resources: [],
    resource_index: Map([]),
    subscribed_uris: Map([]),
    session: @engine_core.AutomationSession::new(instance_key=name),
    on_metadata_change: fn(_id, _disp) { () },
    on_notification: fn(_line) { () },
  }
  register_guest_mcp_bridge(srv)
  srv
}

///|
/// Return the configured MCP server/application name.
pub fn Server::name(self : Server) -> String {
  self.name
}

///|
/// Return the configured MCP server version.
pub fn Server::version(self : Server) -> String {
  self.version
}

///|
/// Return the active runtime `instance_id` (for multi-account / multi-window disambiguation).
pub fn Server::instance_id(self : Server) -> String {
  self.instance_id
}

///|
/// Return the active human-readable `display_name`.
pub fn Server::display_name(self : Server) -> String {
  self.display_name
}

///|
/// Return the current Tier 2 generic UI tool policy.
pub fn Server::ui_tool_mode(self : Server) -> UiToolMode {
  self.ui_tool_mode
}

///|
/// Update the runtime `instance_id` (e.g. after a user signs into an account in a multi-account app)
/// and immediately trigger metadata refresh in `.unmbt/kaguya/registry/`.
pub fn Server::set_instance_id(self : Server, instance_id : String) -> Unit {
  self.instance_id = instance_id
  (self.on_metadata_change)(self.instance_id, self.display_name)
}

///|
/// Update the runtime `display_name` (e.g. "WeChat (Work)") and refresh `.unmbt/kaguya/registry/`.
pub fn Server::set_display_name(self : Server, display_name : String) -> Unit {
  self.display_name = display_name
  (self.on_metadata_change)(self.instance_id, self.display_name)
}

///|
/// Install a host callback invoked whenever `set_instance_id` or `set_display_name` changes metadata.
pub fn Server::set_metadata_hook(
  self : Server,
  hook : (String, String) -> Unit,
) -> Unit {
  self.on_metadata_change = hook
}

///|
/// Install a host callback invoked to broadcast JSON-RPC 2.0 notifications (e.g. `notifications/resources/updated`).
pub fn Server::set_notification_hook(
  self : Server,
  hook : (String) -> Unit,
) -> Unit {
  self.on_notification = hook
}

///|
/// Explicitly configure Tier 2 generic UI automation tools (`Off`, `ReadOnly`, or `Full`).
pub fn Server::enable_ui_tools(
  self : Server,
  mode~ : UiToolMode = UiToolMode::ReadOnly,
) -> Unit {
  self.ui_tool_mode = mode
}

///|
/// Register a Tier 1 business semantic Tool executed synchronously on the GUI main thread.
pub fn Server::tool(
  self : Server,
  name : String,
  description~ : String = "",
  schema~ : Schema = obj([]),
  handler : (ToolArgs) -> ToolResult raise ToolError,
) -> Unit {
  let def : ToolDef = { name, description, schema, handler, }
  match self.tool_index.get(name) {
    Some(idx) => self.tools[idx] = def
    None => {
      self.tool_index[name] = self.tools.length()
      self.tools.push(def)
    }
  }
}

///|
/// Register a Tier 1 read-only MCP Resource backed by application state or `Signal[T]`.
pub fn Server::resource(
  self : Server,
  uri : String,
  name~ : String = "",
  description~ : String = "",
  mime_type~ : String = "application/json",
  reader : () -> String,
) -> Unit {
  let eff_name = if name.length() > 0 { name } else { uri }
  let def : ResourceDef = {
    uri,
    name: eff_name,
    description,
    mime_type,
    reader,
  }
  match self.resource_index.get(uri) {
    Some(idx) => self.resources[idx] = def
    None => {
      self.resource_index[uri] = self.resources.length()
      self.resources.push(def)
    }
  }
}

///|
/// Manually emit a JSON-RPC 2.0 `notifications/resources/updated` notification for `uri`.
pub fn Server::notify_resource_updated(self : Server, uri : String) -> Unit {
  let params : Map[String, Json] = Map([])
  params["uri"] = Json::string(uri)
  let msg : Map[String, Json] = Map([])
  msg["jsonrpc"] = Json::string("2.0")
  msg["method"] = Json::string("notifications/resources/updated")
  msg["params"] = Json::object(params)
  (self.on_notification)(Json::object(msg).stringify())
}

///|
/// Bind a reactive `Effect` to automatically broadcast `notifications/resources/updated`
/// whenever any `Signal` read by `track()` changes (enabling Human-in-the-loop bidirectional sync).
pub fn Server::watch_resource(
  self : Server,
  uri : String,
  track : () -> Unit,
) -> @ui_reactive.Effect {
  let initialized : Ref[Bool] = Ref(false)
  @ui_reactive.use_effect(fn() {
    track()
    if initialized.val {
      self.notify_resource_updated(uri)
    } else {
      initialized.val = true
    }
  })
}

///|
fn jsonrpc_ok(id : Json, result : Json) -> String {
  let m : Map[String, Json] = Map([])
  m["jsonrpc"] = Json::string("2.0")
  m["id"] = id
  m["result"] = result
  Json::object(m).stringify()
}

///|
fn jsonrpc_err(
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
fn tool_entry_json(
  name : String,
  description : String,
  schema : Schema,
) -> Json {
  let m : Map[String, Json] = Map([])
  m["name"] = Json::string(name)
  m["description"] = Json::string(description)
  m["inputSchema"] = schema.to_json()
  Json::object(m)
}

///|
fn tool_call_payload(res : ToolResult) -> Json {
  let item : Map[String, Json] = Map([])
  item["type"] = Json::string("text")
  item["text"] = Json::string(res.content_text)
  let m : Map[String, Json] = Map([])
  m["content"] = Json::array([Json::object(item)])
  if res.is_error {
    m["isError"] = Json::boolean(true)
  }
  Json::object(m)
}

///|
fn Server::list_tools_json(self : Server) -> Array[Json] {
  let out : Array[Json] = []
  for t in self.tools {
    out.push(tool_entry_json(t.name, t.description, t.schema))
  }
  match self.ui_tool_mode {
    UiToolMode::Off => ()
    UiToolMode::ReadOnly => {
      out.push(
        tool_entry_json(
          "ui_snapshot",
          "Inspect compact semantic UI tree (@eN refs) or full AccessKit JSON",
          obj([
            ("interactive", bool(description="Only interactive controls")),
            ("format", str(description="compact (default) or json")),
          ]),
        ),
      )
      out.push(
        tool_entry_json(
          "ui_screenshot",
          "Capture offscreen PNG screenshot metadata (with minimized fallback)",
          obj([]),
        ),
      )
    }
    UiToolMode::Full => {
      out.push(
        tool_entry_json(
          "ui_snapshot",
          "Inspect compact semantic UI tree (@eN refs) or full AccessKit JSON",
          obj([
            ("interactive", bool(description="Only interactive controls")),
            ("format", str(description="compact (default) or json")),
          ]),
        ),
      )
      out.push(
        tool_entry_json(
          "ui_screenshot",
          "Capture offscreen PNG screenshot metadata (with minimized fallback)",
          obj([]),
        ),
      )
      out.push(
        tool_entry_json(
          "ui_act",
          "Execute semantic UI action (press, focus, set_value, insert_text, scroll_into_view, expand, collapse)",
          obj([
            (
              "target",
              str(required=true, description="@eN ref or key=<test_id>"),
            ),
            ("action", str(required=true, description="Semantic action name")),
            ("value", str(description="Value for set_value/insert_text")),
            (
              "settle",
              bool(description="Wait for idle and return semantic diff"),
            ),
          ]),
        ),
      )
      out.push(
        tool_entry_json(
          "ui_input",
          "Inject raw pointer/keyboard/IME input through hit-testing",
          obj([
            (
              "kind",
              str(
                required=true,
                description="click, pointer_move, type_text, ime_commit, key_down, scroll",
              ),
            ),
            ("x", num()),
            ("y", num()),
            ("text", str()),
            ("key_code", int()),
          ]),
        ),
      )
      out.push(
        tool_entry_json(
          "ui_idle",
          "Wait until all active animations and dirty flags settle",
          obj([("max_frames", int())]),
        ),
      )
    }
  }
  out
}

///|
fn parse_mcp_target(raw : String) -> @engine_core.AutomationTarget {
  if raw.has_prefix("@e") {
    @engine_core.AutomationTarget::Ref(raw)
  } else if raw.has_prefix("key=") {
    @engine_core.AutomationTarget::TestId(raw[4:].to_owned())
  } else {
    @engine_core.AutomationTarget::TestId(raw)
  }
}

///|
fn Server::dispatch_ui_tool(
  self : Server,
  name : String,
  args : ToolArgs,
  app : @engine_core.HeadlessApp?,
) -> ToolResult? {
  let allowed = match (self.ui_tool_mode, name) {
    (UiToolMode::Off, _) => false
    (UiToolMode::ReadOnly, "ui_snapshot" | "ui_screenshot") => true
    (
      UiToolMode::Full,
      "ui_snapshot"
      | "ui_screenshot"
      | "ui_act"
      | "ui_input"
      | "ui_idle",
    ) => true
    _ => false
  }
  if !allowed {
    return None
  }
  let engine = match app {
    Some(a) => a
    None =>
      return Some(
        error_result(
          "Tier 2 UI tool '\{name}' requires an attached HeadlessApp engine",
        ),
      )
  }
  let dispatcher = @engine_core.AutomationDispatcher::new(engine)
  match name {
    "ui_snapshot" => {
      let format = args.opt_string("format").unwrap_or("compact")
      if format == "json" {
        Some(text(dispatcher.tree().to_accesskit_json()))
      } else {
        let interactive = args.opt_bool("interactive").unwrap_or(true)
        Some(
          text(
            self.session.snapshot(
              dispatcher.tree(),
              interactive_only=interactive,
            ),
          ),
        )
      }
    }
    "ui_screenshot" => {
      let png = dispatcher.capture_png_bytes()
      let m : Map[String, Json] = Map([])
      m["bytes"] = Json::number(png.length().to_double())
      m["width"] = Json::number(engine.viewport_width().to_double())
      m["height"] = Json::number(engine.viewport_height().to_double())
      m["minimized"] = Json::boolean(engine.is_minimized())
      Some(json_result(Json::object(m)))
    }
    "ui_act" => {
      let target_str = match args.opt_string("target") {
        Some(s) => s
        None => return Some(error_result("ui_act requires 'target'"))
      }
      let action_str = match args.opt_string("action") {
        Some(s) => s
        None => return Some(error_result("ui_act requires 'action'"))
      }
      let action = match action_str {
        "press" | "click" => @engine_core.AutomationAct::Press
        "focus" => @engine_core.AutomationAct::Focus
        "blur" => @engine_core.AutomationAct::Blur
        "set_value" | "setValue" =>
          @engine_core.AutomationAct::SetValue(
            value=args.opt_string("value").unwrap_or(""),
          )
        "insert_text" | "insertText" =>
          @engine_core.AutomationAct::InsertText(
            text=args
              .opt_string("text")
              .unwrap_or(args.opt_string("value").unwrap_or("")),
          )
        "scroll_into_view" | "scrollIntoView" =>
          @engine_core.AutomationAct::ScrollIntoView
        "scroll_up" => @engine_core.AutomationAct::ScrollUp
        "scroll_down" => @engine_core.AutomationAct::ScrollDown
        "expand" => @engine_core.AutomationAct::Expand
        "collapse" => @engine_core.AutomationAct::Collapse
        _ => return Some(error_result("unknown ui_act action '\{action_str}'"))
      }
      let res = dispatcher.act(
        parse_mcp_target(target_str),
        action,
        session=Some(self.session),
      )
      if !res.ok {
        return Some(error_result("\{res.code}: \{res.message}"))
      }
      if args.opt_bool("settle").unwrap_or(true) {
        let _ = dispatcher.idle()
        let diff = self.session.diff_with_current(
          dispatcher.tree(),
          interactive_only=true,
        )
        Some(text(diff))
      } else {
        engine.advance()
        Some(text("OK"))
      }
    }
    "ui_input" => {
      let kind = match args.opt_string("kind") {
        Some(k) => k
        None => return Some(error_result("ui_input requires 'kind'"))
      }
      let fx = Float::from_double(args.opt_double("x").unwrap_or(0.0))
      let fy = Float::from_double(args.opt_double("y").unwrap_or(0.0))
      let ev = match kind {
        "click" => @engine_core.AutomationInput::Click(x=fx, y=fy)
        "pointer_move" => @engine_core.AutomationInput::PointerMove(x=fx, y=fy)
        "type_text" =>
          @engine_core.AutomationInput::TypeText(
            content=args.opt_string("text").unwrap_or(""),
          )
        "ime_commit" =>
          @engine_core.AutomationInput::ImeCommit(
            content=args.opt_string("text").unwrap_or(""),
          )
        "key_down" =>
          @engine_core.AutomationInput::KeyDown(
            key_code=args.opt_int("key_code").unwrap_or(0).reinterpret_as_uint(),
            modifiers=b'\x00',
            repeat=false,
          )
        "scroll" =>
          @engine_core.AutomationInput::Scroll(
            x=fx,
            y=fy,
            dx=Float::from_double(args.opt_double("dx").unwrap_or(0.0)),
            dy=Float::from_double(args.opt_double("dy").unwrap_or(0.0)),
          )
        _ => return Some(error_result("unknown ui_input kind '\{kind}'"))
      }
      let res = dispatcher.input(ev)
      engine.advance()
      if res.ok {
        Some(text(res.message))
      } else {
        Some(error_result("\{res.code}: \{res.message}"))
      }
    }
    "ui_idle" => {
      let max_frames = args.opt_int("max_frames").unwrap_or(240)
      let res = dispatcher.idle(max_frames~)
      let m : Map[String, Json] = Map([])
      m["settled"] = Json::boolean(res.settled)
      m["frames"] = Json::number(res.frames.to_double())
      m["active_animations"] = Json::number(res.active_animations.to_double())
      Some(json_result(Json::object(m)))
    }
    _ => None
  }
}

///|
/// Handle a single JSON-RPC 2.0 MCP request/notification line synchronously on the main thread.
/// Returns `Some(response_json_line)` for requests, or `None` for notifications.
pub fn Server::handle_jsonrpc_line(
  self : Server,
  line : String,
  app~ : @engine_core.HeadlessApp? = None,
) -> String? {
  let parsed = @json.parse(line) catch {
    err => return Some(jsonrpc_err(Json::null(), -32700, "Parse error: \{err}"))
  }
  let root = match parsed {
    Json::Object(o) => o
    _ =>
      return Some(
        jsonrpc_err(Json::null(), -32600, "Invalid Request: expected object"),
      )
  }
  let has_id = root.contains("id")
  let req_id = root.get("id").unwrap_or(Json::null())
  let method_name = match root.get("method") {
    Some(Json::String(s)) => s
    _ =>
      return if has_id {
        Some(jsonrpc_err(req_id, -32600, "Invalid Request: missing method"))
      } else {
        None
      }
  }
  let params : Map[String, Json] = match root.get("params") {
    Some(Json::Object(p)) => p
    _ => Map([])
  }

  match method_name {
    "notifications/initialized" | "notifications/cancelled" => None
    "ping" => Some(jsonrpc_ok(req_id, Json::empty_object()))
    "initialize" => {
      let caps : Map[String, Json] = Map([])
      caps["tools"] = Json::empty_object()
      let res_caps : Map[String, Json] = Map([])
      res_caps["subscribe"] = Json::boolean(true)
      caps["resources"] = Json::object(res_caps)
      let info : Map[String, Json] = Map([])
      info["name"] = Json::string(self.name)
      info["version"] = Json::string(self.version)
      let result : Map[String, Json] = Map([])
      result["protocolVersion"] = Json::string("2024-11-05")
      result["capabilities"] = Json::object(caps)
      result["serverInfo"] = Json::object(info)
      Some(jsonrpc_ok(req_id, Json::object(result)))
    }
    "tools/list" => {
      let result : Map[String, Json] = Map([])
      result["tools"] = Json::array(self.list_tools_json())
      Some(jsonrpc_ok(req_id, Json::object(result)))
    }
    "tools/call" => {
      let tool_name = match params.get("name") {
        Some(Json::String(s)) => s
        _ =>
          return Some(
            jsonrpc_err(req_id, -32602, "tools/call missing 'name' string"),
          )
      }
      let arg_map : Map[String, Json] = match params.get("arguments") {
        Some(Json::Object(a)) => a
        _ => Map([])
      }
      let tool_args = ToolArgs::new(arg_map)
      match self.tool_index.get(tool_name) {
        Some(idx) => {
          let def = self.tools[idx]
          let res = (def.handler)(tool_args) catch {
            ToolError::InvalidArgument(message~) => error_result(message)
            ToolError::ExecutionFailed(message~) => error_result(message)
          }
          if app is Some(a) {
            a.advance()
          }
          Some(jsonrpc_ok(req_id, tool_call_payload(res)))
        }
        None =>
          match self.dispatch_ui_tool(tool_name, tool_args, app) {
            Some(res) => Some(jsonrpc_ok(req_id, tool_call_payload(res)))
            None =>
              Some(
                jsonrpc_err(
                  req_id,
                  -32601,
                  "Tool not found or disabled: '\{tool_name}'",
                ),
              )
          }
      }
    }
    "resources/list" => {
      let arr : Array[Json] = []
      for r in self.resources {
        let o : Map[String, Json] = Map([])
        o["uri"] = Json::string(r.uri)
        o["name"] = Json::string(r.name)
        o["description"] = Json::string(r.description)
        o["mimeType"] = Json::string(r.mime_type)
        arr.push(Json::object(o))
      }
      let result : Map[String, Json] = Map([])
      result["resources"] = Json::array(arr)
      Some(jsonrpc_ok(req_id, Json::object(result)))
    }
    "resources/read" => {
      let uri = match params.get("uri") {
        Some(Json::String(s)) => s
        _ =>
          return Some(
            jsonrpc_err(req_id, -32602, "resources/read missing 'uri'"),
          )
      }
      match self.resource_index.get(uri) {
        Some(idx) => {
          let def = self.resources[idx]
          let body = (def.reader)()
          let entry : Map[String, Json] = Map([])
          entry["uri"] = Json::string(def.uri)
          entry["mimeType"] = Json::string(def.mime_type)
          entry["text"] = Json::string(body)
          let result : Map[String, Json] = Map([])
          result["contents"] = Json::array([Json::object(entry)])
          Some(jsonrpc_ok(req_id, Json::object(result)))
        }
        None =>
          Some(jsonrpc_err(req_id, -32002, "Resource not found: '\{uri}'"))
      }
    }
    "resources/subscribe" => {
      if params.get("uri") is Some(Json::String(u)) {
        self.subscribed_uris[u] = true
      }
      Some(jsonrpc_ok(req_id, Json::empty_object()))
    }
    "resources/unsubscribe" => {
      if params.get("uri") is Some(Json::String(u)) {
        self.subscribed_uris.remove(u)
      }
      Some(jsonrpc_ok(req_id, Json::empty_object()))
    }
    _ =>
      if has_id {
        Some(jsonrpc_err(req_id, -32601, "Method not found: '\{method_name}'"))
      } else {
        None
      }
  }
}
