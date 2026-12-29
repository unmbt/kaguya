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
  undoable : Bool
  impact : String
  handler : (ToolArgs) -> ToolResult raise ToolError
  undo_summary : ((ToolArgs) -> String)?
  undo_apply : ((ToolArgs) -> (ToolResult, () -> Unit) raise ToolError)?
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
  mut access_level : McpAccessLevel
  priv tools : Array[ToolDef]
  priv tool_index : Map[String, Int32]
  priv resources : Array[ResourceDef]
  priv resource_index : Map[String, Int32]
  priv prompts : Array[PromptDef]
  priv prompt_index : Map[String, Int32]
  priv subscribed_uris : Map[String, Bool]
  priv pending_confirmations : Map[String, PendingToolConfirmation]
  mut next_confirm_seq : Int32
  priv journal : AgentActionJournal
  priv activity : Array[McpActivityEntry]
  mut next_activity_seq : Int32
  priv governance_rev : @ui_reactive.Signal[Int32]
  priv session : @engine_core.AutomationSession
  mut on_metadata_change : (String, String) -> Unit
  mut on_notification : (String) -> Unit
  mut on_foreground : () -> Unit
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
    access_level: McpAccessLevel::Control,
    tools: [],
    tool_index: Map([]),
    resources: [],
    resource_index: Map([]),
    prompts: [],
    prompt_index: Map([]),
    subscribed_uris: Map([]),
    pending_confirmations: Map([]),
    next_confirm_seq: 1,
    journal: AgentActionJournal::new(),
    activity: [],
    next_activity_seq: 1,
    governance_rev: @ui_reactive.use_signal(0),
    session: @engine_core.AutomationSession::new(instance_key=name),
    on_metadata_change: fn(_id, _disp) { () },
    on_notification: fn(_line) { () },
    on_foreground: fn() { () },
  }
  register_guest_mcp_bridge(srv)
  srv
}

///|
fn Server::bump_governance_rev(self : Server) -> Unit {
  self.governance_rev.update(fn(v) { v + 1 })
}

///|
/// Reactive revision counter incremented whenever MCP access level, activity log,
/// pending confirmations, or undo journal changes (drives `agent_settings_panel`).
pub fn Server::governance_revision(self : Server) -> Int32 {
  self.governance_rev.get()
}

///|
/// Return the current runtime governance access level (`Paused`, `ReadOnly`, or `Control`).
pub fn Server::access_level(self : Server) -> McpAccessLevel {
  self.access_level
}

///|
/// Update the runtime governance access level (immediately enforced on subsequent MCP requests).
pub fn Server::set_access_level(self : Server, level : McpAccessLevel) -> Unit {
  self.access_level = level
  self.bump_governance_rev()
}

///|
/// Access this server's `AgentActionJournal` for Source-Filtered Undo and batch inspection.
pub fn Server::journal(self : Server) -> AgentActionJournal {
  self.journal
}

///|
/// Return recent external AI activity records (newest last).
pub fn Server::activity_log(self : Server) -> Array[McpActivityEntry] {
  self.activity.copy()
}

///|
fn Server::record_activity(
  self : Server,
  actor_session_id : String,
  kind : String,
  target : String,
  summary : String,
  is_error~ : Bool = false,
) -> Unit {
  let seq = self.next_activity_seq
  self.next_activity_seq = seq + 1
  if self.activity.length() >= 128 {
    let _ = self.activity.remove(0)
  }
  self.activity.push({
    seq,
    actor_session_id: normalize_actor_session(actor_session_id),
    kind,
    target,
    summary,
    is_error,
  })
  self.bump_governance_rev()
}

///|
/// Install a host hook invoked when `show_app` or a `CONFIRM_REQUIRED` card needs foreground attention.
pub fn Server::set_foreground_hook(self : Server, hook : () -> Unit) -> Unit {
  self.on_foreground = hook
}

///|
/// Request the host GUI window to surface to the foreground (used by `--background` mode).
pub fn Server::request_foreground(self : Server) -> Unit {
  (self.on_foreground)()
}

///|
/// Return all currently pending destructive tool confirmation challenges.
pub fn Server::pending_confirmations_list(
  self : Server,
) -> Array[PendingToolConfirmation] {
  let out : Array[PendingToolConfirmation] = []
  self.pending_confirmations.each(fn(_k, v) { out.push(v) })
  out
}

///|
/// Reject and remove a pending two-phase confirmation challenge by token.
pub fn Server::reject_confirmation(self : Server, token : String) -> Bool {
  if self.pending_confirmations.contains(token) {
    self.pending_confirmations.remove(token)
    self.bump_governance_rev()
    true
  } else {
    false
  }
}

///|
/// Undo a specific journal entry by ID and refresh reactive governance subscribers.
pub fn Server::undo_journal_entry(
  self : Server,
  entry_id : Int32,
) -> Result[AgentJournalEntry, String] {
  let res = self.journal.undo_entry(entry_id)
  if res is Ok(e) {
    self.record_activity(
      e.actor_session_id,
      "undo",
      e.tool_name,
      "Undid #\{e.id}: \{e.summary}",
    )
  }
  res
}

///|
/// Source-Filtered Undo of the latest transaction (single mutation or full batch) for `actor_session_id`.
pub fn Server::undo_last_for_session(
  self : Server,
  actor_session_id~ : String = "",
) -> Result[Array[AgentJournalEntry], String] {
  let res = self.journal.undo_last(actor_session_id~)
  if res is Ok(list) {
    let sid = if actor_session_id.length() > 0 {
      actor_session_id
    } else if list.length() > 0 {
      list[0].actor_session_id
    } else {
      "default"
    }
    self.record_activity(
      sid,
      "undo",
      "mcp_undo_last",
      "Undid \{list.length()} mutation(s)",
    )
  }
  res
}

///|
/// Generate a ready-to-paste MCP client configuration snippet for Claude Desktop, Claude Code,
/// Cursor, VS Code, or Gemini CLI using the single-binary `myapp mcp` shorthand.
pub fn Server::export_client_config(
  self : Server,
  client : McpClientKind,
  binary_path : String,
) -> String {
  let cmd = if binary_path.length() > 0 { binary_path } else { self.name }
  let server_entry : Map[String, Json] = Map([])
  server_entry["command"] = Json::string(cmd)
  server_entry["args"] = Json::array([Json::string("mcp")])
  let servers_map : Map[String, Json] = Map([])
  servers_map[self.name] = Json::object(server_entry)
  let root : Map[String, Json] = Map([])
  match client {
    VsCode => root["servers"] = Json::object(servers_map)
    ClaudeDesktop | ClaudeCode | Cursor | GeminiCli =>
      root["mcpServers"] = Json::object(servers_map)
  }
  Json::object(root).stringify(indent=2)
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
    undoable: false,
    impact: if impact.length() > 0 {
      impact
    } else {
      "Irreversible business action '\{name}'"
    },
    handler,
    undo_summary: None,
    undo_apply: None,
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
/// Register a Tier 1 reversible/undoable business Tool whose mutations are automatically
/// journaled into `AgentActionJournal` with per-`actor_session_id` Source-Filtered Undo.
pub fn Server::undoable_tool(
  self : Server,
  name : String,
  description~ : String = "",
  schema~ : Schema = obj([]),
  summary : (ToolArgs) -> String,
  apply : (ToolArgs) -> (ToolResult, () -> Unit) raise ToolError,
) -> Unit {
  let def : ToolDef = {
    name,
    description,
    schema,
    destructive: false,
    undoable: true,
    impact: "",
    handler: fn(_a) { error_result("undoable handler dispatched internally") },
    undo_summary: Some(summary),
    undo_apply: Some(apply),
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
/// Register a standard MCP workflow Prompt exposed via `prompts/list` and `prompts/get`.
pub fn Server::prompt(
  self : Server,
  name : String,
  description~ : String = "",
  arguments~ : Array[PromptArg] = [],
  handler : (Map[String, String]) -> Array[PromptMessage] raise ToolError,
) -> Unit {
  let def : PromptDef = {
    name,
    description,
    arguments: arguments.copy(),
    handler,
  }
  match self.prompt_index.get(name) {
    Some(idx) => self.prompts[idx] = def
    None => {
      self.prompt_index[name] = self.prompts.length()
      self.prompts.push(def)
    }
  }
}

///|
/// Unregister a previously registered MCP Prompt and broadcast `notifications/prompts/list_changed`.
pub fn Server::unregister_prompt(self : Server, name : String) -> Bool {
  match self.prompt_index.get(name) {
    None => false
    Some(idx) => {
      let _ = self.prompts.remove(idx)
      self.prompt_index.clear()
      for i in 0..<self.prompts.length() {
        self.prompt_index[self.prompts[i].name] = i
      }
      self.notify_prompts_list_changed()
      true
    }
  }
}

///|
/// Broadcast a JSON-RPC 2.0 `notifications/prompts/list_changed` notification.
pub fn Server::notify_prompts_list_changed(self : Server) -> Unit {
  let msg : Map[String, Json] = Map([])
  msg["jsonrpc"] = Json::string("2.0")
  msg["method"] = Json::string("notifications/prompts/list_changed")
  (self.on_notification)(Json::object(msg).stringify())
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
      self.bump_governance_rev()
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
/// Register a component-scoped reversible/undoable MCP Tool bound to the current `ReactiveScope`:
/// executes without blocking modal prompts, records its inverse undo closure into
/// `AgentActionJournal` tagged by `actor_session_id`, and auto-unregisters on unmount.
pub fn use_mcp_undoable_tool(
  name : String,
  server? : Server,
  scope_prefix~ : String = "",
  description~ : String = "",
  schema~ : Schema = obj([]),
  summary : (ToolArgs) -> String,
  apply : (ToolArgs) -> (ToolResult, () -> Unit) raise ToolError,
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
      srv.undoable_tool(eff_name, description~, schema~, summary, apply)
      srv.notify_tools_list_changed()
      @ui_reactive.on_cleanup(fn() { let _ = srv.unregister_tool(eff_name) })
      eff_name
    }
  }
}

///|
/// Register a component-scoped MCP workflow Prompt bound to the current `ReactiveScope`:
/// broadcasts `notifications/prompts/list_changed` on mount and auto-unregisters on unmount.
pub fn use_mcp_prompt(
  name : String,
  server? : Server,
  description~ : String = "",
  arguments~ : Array[PromptArg] = [],
  handler : (Map[String, String]) -> Array[PromptMessage] raise ToolError,
) -> String {
  let target_srv = match server {
    Some(s) => Some(s)
    None => use_mcp_server()
  }
  match target_srv {
    None => name
    Some(srv) => {
      srv.prompt(name, description~, arguments~, handler)
      srv.notify_prompts_list_changed()
      @ui_reactive.on_cleanup(fn() { let _ = srv.unregister_prompt(name) })
      name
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
  undoable~ : Bool = false,
) -> Json {
  let m : Map[String, Json] = Map([])
  m["name"] = Json::string(name)
  m["description"] = Json::string(description)
  m["inputSchema"] = schema.to_json()
  if destructive || undoable {
    let ann : Map[String, Json] = Map([])
    if destructive {
      ann["destructiveHint"] = Json::boolean(true)
      ann["requiresConfirmation"] = Json::boolean(true)
    }
    if undoable {
      ann["undoableHint"] = Json::boolean(true)
    }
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
fn Server::has_undoable_tools(self : Server) -> Bool {
  for t in self.tools {
    if t.undoable {
      return true
    }
  }
  self.journal.active_count() > 0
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
        undoable=t.undoable,
      ),
    )
  }
  if self.has_undoable_tools() {
    out.push(
      tool_entry_json(
        "mcp_begin_batch",
        "Begin a session-isolated transaction batch for subsequent undoable mutations",
        obj([
          ("actor_session_id", str(description="Agent session identifier")),
          ("label", str(description="Optional human-readable batch label")),
        ]),
      ),
    )
    out.push(
      tool_entry_json(
        "mcp_preview_batch",
        "Preview staged/active undoable mutations recorded in the current batch",
        obj([("actor_session_id", str(description="Agent session identifier"))]),
      ),
    )
    out.push(
      tool_entry_json(
        "mcp_commit_batch",
        "Finalize the active batch transaction so it can be rolled back atomically via Source-Filtered Undo",
        obj([("actor_session_id", str(description="Agent session identifier"))]),
      ),
    )
    out.push(
      tool_entry_json(
        "mcp_undo_last",
        "Roll back the latest undoable mutation or full batch authored by actor_session_id",
        obj([
          (
            "actor_session_id",
            str(
              description="Optional agent session filter for Source-Filtered Undo",
            ),
          ),
        ]),
      ),
    )
  }
  match self.ui_tool_mode {
    UiToolMode::Off => ()
    UiToolMode::ReadOnly => {
      out.push(
        tool_entry_json(
          "ui_snapshot",
          "Inspect compact semantic UI tree (@eN refs) or full AccessKit JSON, optionally pruned by scope/depth",
          obj([
            ("interactive", bool(description="Only interactive controls")),
            ("format", str(description="compact (default) or json")),
            (
              "scope",
              str(description="Optional subtree root (@eN or key=<test_id>)"),
            ),
            ("depth", int(description="Optional maximum emitted depth")),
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
          "Inspect compact semantic UI tree (@eN refs) or full AccessKit JSON, optionally pruned by scope/depth",
          obj([
            ("interactive", bool(description="Only interactive controls")),
            ("format", str(description="compact (default) or json")),
            (
              "scope",
              str(description="Optional subtree root (@eN or key=<test_id>)"),
            ),
            ("depth", int(description="Optional maximum emitted depth")),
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
        let scope = args.opt_string("scope")
        let max_depth = args.opt_int("depth")
        Some(
          text(
            self.session.snapshot(
              dispatcher.tree(),
              interactive_only=interactive,
              scope~,
              max_depth~,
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

  // Enforce runtime Governance access level (`Paused` / `ReadOnly` / `Control`).
  match self.access_level {
    McpAccessLevel::Paused =>
      if method_name != "ping" &&
        method_name != "initialize" &&
        method_name != "notifications/initialized" &&
        method_name != "notifications/cancelled" {
        return if has_id {
          Some(
            jsonrpc_err(
              req_id, -32006, "PAUSED: external AI access is currently paused by the user",
            ),
          )
        } else {
          None
        }
      }
    McpAccessLevel::ReadOnly =>
      if method_name == "tools/call" {
        let tname = match params.get("name") {
          Some(Json::String(s)) => s
          _ => ""
        }
        let allowed_ro = tname == "ui_snapshot" ||
          tname == "ui_screenshot" ||
          tname == "mcp_preview_batch"
        if !allowed_ro {
          return Some(
            jsonrpc_err(
              req_id,
              -32005,
              "READ_ONLY: tool '\{tname}' requires Control access mode",
            ),
          )
        }
      }
    McpAccessLevel::Control => ()
  }

  let actor_session_id = match params.get("actor_session_id") {
    Some(Json::String(s)) if s.length() > 0 => s
    _ =>
      match params.get("arguments") {
        Some(Json::Object(a)) =>
          match a.get("actor_session_id") {
            Some(Json::String(s)) if s.length() > 0 => s
            _ => "default"
          }
        _ => "default"
      }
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
      let prompt_caps : Map[String, Json] = Map([])
      prompt_caps["listChanged"] = Json::boolean(true)
      caps["prompts"] = Json::object(prompt_caps)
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
      // Built-in batch / Source-Filtered Undo journal tools
      match tool_name {
        "mcp_begin_batch" => {
          let label = tool_args.opt_string("label").unwrap_or("")
          let bid = self.journal.begin_batch(actor_session_id~, label~)
          self.record_activity(
            actor_session_id,
            "batch",
            "mcp_begin_batch",
            "Started batch \{bid}",
          )
          let out : Map[String, Json] = Map([])
          out["batch_id"] = Json::string(bid)
          out["actor_session_id"] = Json::string(
            normalize_actor_session(actor_session_id),
          )
          return Some(
            jsonrpc_ok(
              req_id,
              tool_call_payload(json_result(Json::object(out))),
            ),
          )
        }
        "mcp_preview_batch" => {
          let items = self.journal.preview_batch(actor_session_id~)
          let out : Map[String, Json] = Map([])
          out["actor_session_id"] = Json::string(
            normalize_actor_session(actor_session_id),
          )
          if self.journal.active_batch_id(actor_session_id~) is Some(bid) {
            out["batch_id"] = Json::string(bid)
          }
          out["count"] = Json::number(items.length().to_double())
          out["entries"] = Json::array(items.map(fn(e) { e.to_json() }))
          return Some(
            jsonrpc_ok(
              req_id,
              tool_call_payload(json_result(Json::object(out))),
            ),
          )
        }
        "mcp_commit_batch" => {
          let (bid, count) = self.journal.commit_batch(actor_session_id~)
          self.record_activity(
            actor_session_id,
            "batch",
            "mcp_commit_batch",
            "Committed \{bid} (\{count} item(s))",
          )
          let out : Map[String, Json] = Map([])
          out["batch_id"] = Json::string(bid)
          out["committed"] = Json::number(count.to_double())
          return Some(
            jsonrpc_ok(
              req_id,
              tool_call_payload(json_result(Json::object(out))),
            ),
          )
        }
        "mcp_undo_last" => {
          let filter_sid = tool_args
            .opt_string("actor_session_id")
            .unwrap_or("")
          match self.undo_last_for_session(actor_session_id=filter_sid) {
            Ok(undone) => {
              if app is Some(a) {
                a.advance()
              }
              let out : Map[String, Json] = Map([])
              out["undone_count"] = Json::number(undone.length().to_double())
              out["entries"] = Json::array(undone.map(fn(e) { e.to_json() }))
              return Some(
                jsonrpc_ok(
                  req_id,
                  tool_call_payload(json_result(Json::object(out))),
                ),
              )
            }
            Err(msg) =>
              return Some(
                jsonrpc_ok(req_id, tool_call_payload(error_result(msg))),
              )
          }
        }
        _ => ()
      }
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
              self.record_activity(
                actor_session_id,
                "confirm",
                def.name,
                "Awaiting approval (\{tok}): \{def.impact}",
              )
              self.request_foreground()
              let payload : Map[String, Json] = Map([])
              payload["code"] = Json::string("CONFIRM_REQUIRED")
              payload["tool"] = Json::string(def.name)
              payload["impact"] = Json::string(def.impact)
              payload["confirm_token"] = Json::string(tok)
              payload["message"] = Json::string(
                "Destructive tool '\{def.name}' requires two-phase confirmation; re-invoke with arguments.confirm_token='\{tok}' after approval",
              )
              payload["fix_hint"] = Json::string(
                "Ask the user to approve '\{def.name}', then re-invoke with arguments.confirm_token='\{tok}'.",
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
          let res = if def.undoable && def.undo_apply is Some(apply_fn) {
            let sum_text = match def.undo_summary {
              Some(sf) => sf(tool_args)
              None => def.name
            }
            let applied : Result[(ToolResult, () -> Unit), String] = Ok(
              apply_fn(tool_args),
            ) catch {
              ToolError::InvalidArgument(message~) => Err(message)
              ToolError::ExecutionFailed(message~) => Err(message)
            }
            match applied {
              Ok((tool_res, undo_fn)) => {
                if !tool_res.is_error {
                  let _ = self.journal.record(
                    actor_session_id~,
                    tool_name=def.name,
                    summary=sum_text,
                    undo_fn,
                  )
                }
                self.record_activity(
                  actor_session_id,
                  "undoable_tool",
                  def.name,
                  sum_text,
                  is_error=tool_res.is_error,
                )
                tool_res
              }
              Err(msg) => {
                self.record_activity(
                  actor_session_id,
                  "undoable_tool",
                  def.name,
                  msg,
                  is_error=true,
                )
                error_result(msg)
              }
            }
          } else {
            let r = (def.handler)(tool_args) catch {
              ToolError::InvalidArgument(message~) => error_result(message)
              ToolError::ExecutionFailed(message~) => error_result(message)
            }
            self.record_activity(
              actor_session_id,
              "tool",
              def.name,
              r.content_text,
              is_error=r.is_error,
            )
            r
          }
          if app is Some(a) {
            a.advance()
          }
          Some(jsonrpc_ok(req_id, tool_call_payload(res)))
        }
        None =>
          match self.dispatch_ui_tool(tool_name, tool_args, app) {
            Some(res) => {
              self.record_activity(
                actor_session_id,
                "ui_tool",
                tool_name,
                if res.is_error {
                  res.content_text
                } else {
                  "ok"
                },
                is_error=res.is_error,
              )
              Some(jsonrpc_ok(req_id, tool_call_payload(res)))
            }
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
    "prompts/list" => {
      let arr : Array[Json] = []
      for p in self.prompts {
        let o : Map[String, Json] = Map([])
        o["name"] = Json::string(p.name)
        if p.description.length() > 0 {
          o["description"] = Json::string(p.description)
        }
        if p.arguments.length() > 0 {
          o["arguments"] = Json::array(
            p.arguments.map(fn(a) {
              let am : Map[String, Json] = Map([])
              am["name"] = Json::string(a.name)
              if a.description.length() > 0 {
                am["description"] = Json::string(a.description)
              }
              am["required"] = Json::boolean(a.required)
              Json::object(am)
            }),
          )
        }
        arr.push(Json::object(o))
      }
      let result : Map[String, Json] = Map([])
      result["prompts"] = Json::array(arr)
      Some(jsonrpc_ok(req_id, Json::object(result)))
    }
    "prompts/get" => {
      let prompt_name = match params.get("name") {
        Some(Json::String(s)) => s
        _ =>
          return Some(
            jsonrpc_err(req_id, -32602, "prompts/get missing 'name' string"),
          )
      }
      match self.prompt_index.get(prompt_name) {
        None =>
          Some(
            jsonrpc_err(req_id, -32602, "Prompt not found: '\{prompt_name}'"),
          )
        Some(idx) => {
          let def = self.prompts[idx]
          let arg_vals : Map[String, String] = Map([])
          if params.get("arguments") is Some(Json::Object(am)) {
            am.each(fn(k, v) {
              match v {
                Json::String(s) => arg_vals[k] = s
                _ => arg_vals[k] = v.stringify()
              }
            })
          }
          for req_arg in def.arguments {
            if req_arg.required && !arg_vals.contains(req_arg.name) {
              return Some(
                jsonrpc_err(
                  req_id,
                  -32602,
                  "Prompt '\{prompt_name}' missing required argument '\{req_arg.name}'",
                ),
              )
            }
          }
          let msgs_res : Result[Array[PromptMessage], String] = Ok(
            (def.handler)(arg_vals),
          ) catch {
            ToolError::InvalidArgument(message~) => Err(message)
            ToolError::ExecutionFailed(message~) => Err(message)
          }
          match msgs_res {
            Err(msg) => Some(jsonrpc_err(req_id, -32602, msg))
            Ok(msgs) => {
              self.record_activity(
                actor_session_id,
                "prompt",
                prompt_name,
                "Rendered \{msgs.length()} message(s)",
              )
              let msg_arr : Array[Json] = msgs.map(fn(m) {
                let c : Map[String, Json] = Map([])
                c["type"] = Json::string("text")
                c["text"] = Json::string(m.content)
                let mo : Map[String, Json] = Map([])
                mo["role"] = Json::string(m.role)
                mo["content"] = Json::object(c)
                Json::object(mo)
              })
              let result : Map[String, Json] = Map([])
              if def.description.length() > 0 {
                result["description"] = Json::string(def.description)
              }
              result["messages"] = Json::array(msg_arr)
              Some(jsonrpc_ok(req_id, Json::object(result)))
            }
          }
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
