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
  destructive : Bool
  impact : String
  handler : (ToolArgs) -> ToolResult raise ToolError
}

///|
/// Pending one-time confirmation challenge for a `destructive=true` Tier 1 business tool.
#derive(Eq, Debug)
pub(all) struct PendingToolConfirmation {
  token : String
  tool_name : String
  impact : String
  mut approved : Bool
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
  priv pending_confirmations : Map[String, PendingToolConfirmation]
  mut next_confirm_seq : Int32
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
    pending_confirmations: Map([]),
    next_confirm_seq: 1,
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
/// Pass `destructive=true` to enforce two-phase confirmation (`CONFIRM_REQUIRED` + one-time `confirm_token`).
pub fn Server::tool(
  self : Server,
  name : String,
  description~ : String = "",
  schema~ : Schema = obj([]),
  destructive~ : Bool = false,
  impact~ : String = "",
  handler : (ToolArgs) -> ToolResult raise ToolError,
) -> Unit {
  let def : ToolDef = {
    name,
    description,
    schema,
    destructive,
    impact: if impact.length() > 0 {
      impact
    } else {
      "Irreversible business action '\{name}'"
    },
    handler,
  }
  match self.tool_index.get(name) {
    Some(idx) => self.tools[idx] = def
    None => {
      self.tool_index[name] = self.tools.length()
      self.tools.push(def)
    }
  }
}

///|
/// Return `true` if a Tier 1 tool named `name` is currently registered.
pub fn Server::has_tool(self : Server, name : String) -> Bool {
  self.tool_index.contains(name)
}

///|
/// Unregister a previously registered Tier 1 tool and broadcast `notifications/tools/list_changed`.
pub fn Server::unregister_tool(self : Server, name : String) -> Bool {
  match self.tool_index.get(name) {
    None => false
    Some(idx) => {
      let _ = self.tools.remove(idx)
      self.tool_index.clear()
      for i in 0..<self.tools.length() {
        self.tool_index[self.tools[i].name] = i
      }
      self.notify_tools_list_changed()
      true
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
/// Unregister a previously registered MCP Resource and broadcast `notifications/resources/list_changed`.
pub fn Server::unregister_resource(self : Server, uri : String) -> Bool {
  match self.resource_index.get(uri) {
    None => false
    Some(idx) => {
      let _ = self.resources.remove(idx)
      self.resource_index.clear()
      for i in 0..<self.resources.length() {
        self.resource_index[self.resources[i].uri] = i
      }
      self.subscribed_uris.remove(uri)
      self.notify_resources_list_changed()
      true
    }
  }
}

///|
/// Broadcast a JSON-RPC 2.0 `notifications/tools/list_changed` notification.
pub fn Server::notify_tools_list_changed(self : Server) -> Unit {
  let msg : Map[String, Json] = Map([])
  msg["jsonrpc"] = Json::string("2.0")
  msg["method"] = Json::string("notifications/tools/list_changed")
  (self.on_notification)(Json::object(msg).stringify())
}

///|
/// Broadcast a JSON-RPC 2.0 `notifications/resources/list_changed` notification.
pub fn Server::notify_resources_list_changed(self : Server) -> Unit {
  let msg : Map[String, Json] = Map([])
  msg["jsonrpc"] = Json::string("2.0")
  msg["method"] = Json::string("notifications/resources/list_changed")
  (self.on_notification)(Json::object(msg).stringify())
}

///|
/// Mark a pending two-phase destructive confirmation token as approved (HITL UI confirmation).
pub fn Server::approve_confirmation(self : Server, token : String) -> Bool {
  match self.pending_confirmations.get(token) {
    Some(p) => {
      p.approved = true
      true
    }
    None => self.session.approve_confirmation(token)
  }
}

///|
/// Inspect a pending Tier 1 tool confirmation entry by token.
pub fn Server::pending_confirmation(
  self : Server,
  token : String,
) -> PendingToolConfirmation? {
  self.pending_confirmations.get(token)
}

///|
let mcp_server_ctx : @ui_reactive.Context[Server?] = @ui_reactive.create_context(
  None,
)

///|
/// Provide `server` in the reactive context tree so descendant components can call
/// `use_mcp_tool` / `use_mcp_resource` without prop-drilling.
pub fn[R] provide_mcp_server(server : Server, f : () -> R) -> R {
  @ui_reactive.provide(mcp_server_ctx, Some(server), f)
}

///|
/// Retrieve the active `@ui_mcp.Server` from the enclosing reactive context, if any.
pub fn use_mcp_server() -> Server? {
  @ui_reactive.use_context(mcp_server_ctx)
}

///|
/// Register a component-scoped Tier 1 MCP tool bound to the current `ReactiveScope`:
/// automatically broadcasts `notifications/tools/list_changed` on mount and unregisters
/// the tool cleanly via `@ui_reactive.on_cleanup` when the route, drawer, or modal unmounts.
/// Uses `scope_prefix` (or numeric suffix on collision) to disambiguate multi-window/multi-component mounts.
pub fn use_mcp_tool(
  name : String,
  server? : Server,
  scope_prefix~ : String = "",
  description~ : String = "",
  schema~ : Schema = obj([]),
  destructive~ : Bool = false,
  impact~ : String = "",
  handler : (ToolArgs) -> ToolResult raise ToolError,
) -> String {
  let target_srv = match server {
    Some(s) => Some(s)
    None => use_mcp_server()
  }
  let base_name = if scope_prefix.length() > 0 {
    "\{scope_prefix}_\{name}"
  } else {
    name
  }
  match target_srv {
    None => base_name
    Some(srv) => {
      let mut eff_name = base_name
      if srv.has_tool(eff_name) {
        let mut suffix = 2
        while srv.has_tool("\{base_name}_\{suffix}") {
          suffix = suffix + 1
        }
        eff_name = "\{base_name}_\{suffix}"
      }
      srv.tool(eff_name, description~, schema~, destructive~, impact~, handler)
      srv.notify_tools_list_changed()
      @ui_reactive.on_cleanup(fn() { let _ = srv.unregister_tool(eff_name) })
      eff_name
    }
  }
}

///|
/// Register a component-scoped MCP Resource bound to the current `ReactiveScope`:
/// broadcasts `notifications/resources/list_changed` on mount and auto-unregisters on unmount.
pub fn use_mcp_resource(
  uri : String,
  server? : Server,
  name~ : String = "",
  description~ : String = "",
  mime_type~ : String = "application/json",
  reader : () -> String,
) -> String {
  let target_srv = match server {
    Some(s) => Some(s)
    None => use_mcp_server()
  }
  match target_srv {
    None => uri
    Some(srv) => {
      srv.resource(uri, name~, description~, mime_type~, reader)
      srv.notify_resources_list_changed()
      @ui_reactive.on_cleanup(fn() { let _ = srv.unregister_resource(uri) })
      uri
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
  destructive~ : Bool = false,
) -> Json {
  let m : Map[String, Json] = Map([])
  m["name"] = Json::string(name)
  m["description"] = Json::string(description)
  m["inputSchema"] = schema.to_json()
  if destructive {
    let ann : Map[String, Json] = Map([])
    ann["destructiveHint"] = Json::boolean(true)
    ann["requiresConfirmation"] = Json::boolean(true)
    m["annotations"] = Json::object(ann)
  }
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
    out.push(
      tool_entry_json(
        t.name,
        t.description,
        t.schema,
        destructive=t.destructive,
      ),
    )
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
          "Execute semantic UI action (press, focus, set_value, insert_text, scroll_into_view, scroll_to_index, scroll_page, query_list, expand, collapse)",
          obj([
            (
              "target",
              str(required=true, description="@eN ref or key=<test_id>"),
            ),
            ("action", str(required=true, description="Semantic action name")),
            ("value", str(description="Value for set_value/insert_text")),
            ("index", int(description="Row index for scroll_to_index")),
            (
              "direction",
              str(description="down (default) or up for scroll_page"),
            ),
            (
              "query",
              str(description="Search query for virtual_list query_list"),
            ),
            (
              "confirm_token",
              str(
                description="One-time confirmation token for destructive controls",
              ),
            ),
            (
              "settle",
              bool(
                description="Wait for idle and return semantic diff, live announcements, and pending_tasks",
              ),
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
        "scroll_to_index" | "scrollToIndex" =>
          @engine_core.AutomationAct::ScrollToIndex(
            index=args.opt_int("index").unwrap_or(0),
          )
        "scroll_page" | "scrollPage" => {
          let dir = args.opt_string("direction").unwrap_or("down")
          @engine_core.AutomationAct::ScrollPage(down=dir != "up")
        }
        "query_list" | "queryList" =>
          @engine_core.AutomationAct::QueryList(
            query=args.opt_string("query").unwrap_or(""),
          )
        "expand" => @engine_core.AutomationAct::Expand
        "collapse" => @engine_core.AutomationAct::Collapse
        _ => return Some(error_result("unknown ui_act action '\{action_str}'"))
      }
      let confirm_token = args.opt_string("confirm_token")
      if args.opt_bool("settle").unwrap_or(true) {
        let (res, receipt_opt) = dispatcher.act_and_settle(
          parse_mcp_target(target_str),
          action,
          session=self.session,
          confirm_token~,
          interactive_only=true,
        )
        if !res.ok {
          if res.confirm_token is Some(tok) {
            let err_obj : Map[String, Json] = Map([])
            err_obj["code"] = Json::string(res.code)
            err_obj["message"] = Json::string(res.message)
            err_obj["confirm_token"] = Json::string(tok)
            return Some({
              content_text: Json::object(err_obj).stringify(),
              is_error: true,
            })
          }
          return Some(error_result("\{res.code}: \{res.message}"))
        }
        match receipt_opt {
          Some(receipt) => {
            let live_arr : Array[Json] = []
            for pair in receipt.live_announcements {
              let (msg, assertive) = pair
              let lo : Map[String, Json] = Map([])
              lo["message"] = Json::string(msg)
              lo["assertive"] = Json::boolean(assertive)
              live_arr.push(Json::object(lo))
            }
            let out : Map[String, Json] = Map([])
            out["settled"] = Json::boolean(receipt.settled)
            out["frames"] = Json::number(receipt.frames.to_double())
            out["diff"] = Json::string(receipt.diff)
            out["live_announcements"] = Json::array(live_arr)
            out["pending_tasks"] = Json::number(
              receipt.pending_tasks.to_double(),
            )
            if res.matched_indices.length() > 0 {
              out["matched_indices"] = Json::array(
                res.matched_indices.map(fn(i) { Json::number(i.to_double()) }),
              )
            }
            Some(json_result(Json::object(out)))
          }
          None => Some(text("OK"))
        }
      } else {
        let res = dispatcher.act(
          parse_mcp_target(target_str),
          action,
          session=Some(self.session),
          confirm_token~,
        )
        if !res.ok {
          if res.confirm_token is Some(tok) {
            let err_obj : Map[String, Json] = Map([])
            err_obj["code"] = Json::string(res.code)
            err_obj["message"] = Json::string(res.message)
            err_obj["confirm_token"] = Json::string(tok)
            return Some({
              content_text: Json::object(err_obj).stringify(),
              is_error: true,
            })
          }
          return Some(error_result("\{res.code}: \{res.message}"))
        }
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
      let tool_caps : Map[String, Json] = Map([])
      tool_caps["listChanged"] = Json::boolean(true)
      caps["tools"] = Json::object(tool_caps)
      let res_caps : Map[String, Json] = Map([])
      res_caps["subscribe"] = Json::boolean(true)
      res_caps["listChanged"] = Json::boolean(true)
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
          if def.destructive {
            let presented = tool_args.opt_string("confirm_token").unwrap_or("")
            let mut confirmed = false
            if presented.length() > 0 &&
              self.pending_confirmations.get(presented) is Some(entry) &&
              entry.tool_name == def.name {
              self.pending_confirmations.remove(presented)
              confirmed = true
            }
            if !confirmed {
              let seq = self.next_confirm_seq
              self.next_confirm_seq = seq + 1
              let tok = "kgy-mcp-confirm-\{def.name}-\{seq}"
              self.pending_confirmations[tok] = {
                token: tok,
                tool_name: def.name,
                impact: def.impact,
                approved: false,
              }
              let payload : Map[String, Json] = Map([])
              payload["code"] = Json::string("CONFIRM_REQUIRED")
              payload["tool"] = Json::string(def.name)
              payload["impact"] = Json::string(def.impact)
              payload["confirm_token"] = Json::string(tok)
              payload["message"] = Json::string(
                "Destructive tool '\{def.name}' requires two-phase confirmation; re-invoke with arguments.confirm_token='\{tok}' after approval",
              )
              return Some(
                jsonrpc_ok(
                  req_id,
                  tool_call_payload({
                    content_text: Json::object(payload).stringify(),
                    is_error: true,
                  }),
                ),
              )
            }
          }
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
