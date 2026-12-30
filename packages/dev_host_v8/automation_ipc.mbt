///|
/// Metadata describing a single historical frame stored in `RewindBuffer`.
#derive(Eq, Debug)
pub(all) struct RewindFrameMeta {
  frame_index : Int32
  timestamp_ms : Double
  live_nodes : Int32
}

///|
priv struct RewindEntry {
  meta : RewindFrameMeta
  arena : @engine_core.NodeArena
}

///|
/// Bounded ring buffer of historical `NodeArena::clone_snapshot()` frames for Dev `rewind` debugging.
pub struct RewindBuffer {
  capacity : Int32
  priv entries : Array[RewindEntry]
}

///|
/// Construct a bounded rewind ring buffer (default capacity: 60 frames).
pub fn RewindBuffer::new(capacity~ : Int32 = 60) -> RewindBuffer {
  let cap = if capacity < 1 { 1 } else { capacity }
  { capacity: cap, entries: [], }
}

///|
/// Capture a snapshot of `app`'s current frame into the ring buffer, evicting the oldest entry if full.
pub fn RewindBuffer::record(
  self : RewindBuffer,
  app : @engine_core.HeadlessApp,
) -> Unit {
  if self.entries.length() >= self.capacity {
    let _ = self.entries.remove(0)
  }
  self.entries.push({
    meta: {
      frame_index: app.frame_count(),
      timestamp_ms: app.virtual_time_ms(),
      live_nodes: app.live_node_count(),
    },
    arena: app.arena().clone_snapshot(),
  })
}

///|
/// List metadata of all captured historical frames in chronological order.
pub fn RewindBuffer::list(self : RewindBuffer) -> Array[RewindFrameMeta] {
  self.entries.map(fn(e) { e.meta })
}

///|
/// Build the semantic accessibility tree for a captured historical frame.
pub fn RewindBuffer::tree_at(
  self : RewindBuffer,
  frame_index : Int32,
) -> @engine_core.A11yTreeSnapshot? {
  for e in self.entries {
    if e.meta.frame_index == frame_index {
      return Some(e.arena.build_a11y_tree())
    }
  }
  None
}

///|
/// Rasterize a captured historical frame into offscreen PNG bytes.
pub fn RewindBuffer::capture_png_at(
  self : RewindBuffer,
  frame_index : Int32,
  width : Int32,
  height : Int32,
  scale_factor~ : Double = 1.0,
) -> Bytes? {
  for e in self.entries {
    if e.meta.frame_index == frame_index {
      let w = if width > 0 { width } else { 800 }
      let h = if height > 0 { height } else { 600 }
      let tmp = @engine_core.HeadlessApp::new(width=w, height=h, scale_factor~)
      tmp.arena().restore_from(e.arena)
      return Some(tmp.capture_offscreen_png_bytes())
    }
  }
  None
}

///|
/// Latest HMR build/swap telemetry surfaced over the Dev IPC `hmr_status` / `hmr_wait` / `errors` methods.
#derive(Eq, Debug)
pub(all) struct DevHmrRecord {
  mut generation : Int32
  mut status : String
  mut body_changed_ids : Array[String]
  mut signature_changed_ids : Array[String]
  mut swapped : Int32
  mut build_exit_code : Int32
  mut compiler_diagnostics : String
  mut location : String
}

///|
/// Construct an initial clean `DevHmrRecord`.
pub fn DevHmrRecord::initial() -> DevHmrRecord {
  {
    generation: 0,
    status: "idle",
    body_changed_ids: [],
    signature_changed_ids: [],
    swapped: 0,
    build_exit_code: 0,
    compiler_diagnostics: "",
    location: "",
  }
}

///|
/// Dev-only online JSONL IPC server exposing Kaguya's unified `AutomationDispatcher`,
/// `HostStateStore` inspection, compiler diagnostics, HMR telemetry, and `RewindBuffer`.
/// Strictly isolated in `packages/dev_host_v8` (zero leakage into root Release builds).
pub struct DevAutomationServer {
  ipc : @local_ipc.IpcServer
  record : @local_ipc.InstanceRecord
  require_auth : Bool
  sessions : Map[String, @engine_core.AutomationSession]
  rewind : RewindBuffer
  hmr : DevHmrRecord
}

///|
/// Start a Dev-only JSONL IPC server and register the live instance under `.unmbt/kaguya/registry/`.
/// Generates CSPRNG tiered session tokens (`readonly_token` / `control_token`) persisted in the
/// user-private `0600` / DACL registry file when `require_auth` is enabled (default `true`).
pub fn DevAutomationServer::start(
  app_id~ : String = "kaguya_dev",
  instance_id~ : String = "",
  display_name~ : String = "",
  cwd~ : String = "",
  wake_os_handle~ : Int64 = 0L,
  rewind_capacity~ : Int32 = 60,
  require_auth~ : Bool = true,
) -> DevAutomationServer {
  let pid = @local_ipc.current_pid()
  let resolved_cwd = if cwd.length() > 0 {
    @local_ipc.normalize_path(cwd)
  } else {
    @local_ipc.current_cwd()
  }
  let endpoint = @local_ipc.build_endpoint(app_id, pid)
  let ipc = @local_ipc.IpcServer::start(endpoint, wake_os_handle~)
  let eff_instance_id = if instance_id.length() > 0 {
    instance_id
  } else {
    "\{app_id}-\{pid}"
  }
  let eff_display = if display_name.length() > 0 {
    display_name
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
  if !csprng_ok {
    ipc.stop()
  }
  let record : @local_ipc.InstanceRecord = {
    app_id,
    instance_id: eff_instance_id,
    display_name: eff_display,
    pid,
    cwd: resolved_cwd,
    mode: "dev",
    endpoint,
    started_at_ms: @local_ipc.now_epoch_ms(),
    readonly_token: tokens.readonly_token,
    control_token: tokens.control_token,
  }
  if csprng_ok && ipc.is_running() {
    let _ = @local_ipc.register_instance(record)
  }
  {
    ipc,
    record,
    require_auth,
    sessions: Map([]),
    rewind: RewindBuffer::new(capacity=rewind_capacity),
    hmr: DevHmrRecord::initial(),
  }
}

///|
/// Return the bound IPC endpoint path/pipe name.
pub fn DevAutomationServer::endpoint(self : DevAutomationServer) -> String {
  self.ipc.endpoint()
}

///|
/// Return the current instance registration record.
pub fn DevAutomationServer::instance_record(
  self : DevAutomationServer,
) -> @local_ipc.InstanceRecord {
  self.record
}

///|
/// Attach or update the OS wake handle signaled when requests arrive.
pub fn DevAutomationServer::set_wake_handle(
  self : DevAutomationServer,
  wake_os_handle : Int64,
) -> Unit {
  self.ipc.set_wake_handle(wake_os_handle)
}

///|
/// Record the current frame snapshot into the bounded `RewindBuffer`.
pub fn DevAutomationServer::record_frame(
  self : DevAutomationServer,
  app : @engine_core.HeadlessApp,
) -> Unit {
  self.rewind.record(app)
}

///|
/// Synchronize the Dev Inspector HUD's Live Signal panel and 60-frame `RewindBuffer`
/// scrubber state from the live `HostStateStore` and `RewindBuffer`.
pub fn DevAutomationServer::sync_inspector_hud(
  self : DevAutomationServer,
  app : @engine_core.HeadlessApp,
  state_store : HostStateStore,
) -> Unit {
  let snaps = state_store.snapshot_entries()
  let entries : Array[@engine_core.InspectorSignalEntry] = []
  let max_rows = if snaps.length() > 4 { 4 } else { snaps.length() }
  for i in 0..<max_rows {
    let s = snaps[i]
    entries.push({
      path: s.instance_path,
      key: s.slot_key,
      value_preview: s.decoded_value,
      source_loc: "epoch#\{s.last_epoch}",
      effects_ran: 0,
    })
  }
  app.set_inspector_signals(entries)
  let frames = self.rewind.list()
  let total = frames.length()
  let cur_idx = app.inspector_config().rewind.active_index
  let active = if total == 0 {
    -1
  } else if cur_idx < 0 || cur_idx >= total {
    total - 1
  } else {
    cur_idx
  }
  let frame_label = if active >= 0 && active < total {
    "f#\{frames[active].frame_index}"
  } else {
    ""
  }
  app.set_inspector_rewind({
    total_frames: total,
    active_index: active,
    frame_label,
  })
}

///|
/// Update HMR telemetry after a successful incremental build and hot swap.
pub fn DevAutomationServer::record_hmr_built(
  self : DevAutomationServer,
  generation : Int32,
  swapped : Int32,
  body_changed_ids : Array[String],
  signature_changed_ids : Array[String],
) -> Unit {
  self.hmr.generation = generation
  self.hmr.status = "ok"
  self.hmr.swapped = swapped
  self.hmr.body_changed_ids = body_changed_ids.copy()
  self.hmr.signature_changed_ids = signature_changed_ids.copy()
  self.hmr.build_exit_code = 0
  self.hmr.compiler_diagnostics = ""
  self.hmr.location = ""
}

///|
/// Update HMR telemetry after a failed MoonBit shadow compilation.
pub fn DevAutomationServer::record_hmr_failed(
  self : DevAutomationServer,
  exit_code : Int32,
  location : String,
  diagnostics : String,
) -> Unit {
  self.hmr.generation = self.hmr.generation + 1
  self.hmr.status = "build_failed"
  self.hmr.swapped = 0
  self.hmr.body_changed_ids = []
  self.hmr.signature_changed_ids = []
  self.hmr.build_exit_code = exit_code
  self.hmr.compiler_diagnostics = diagnostics
  self.hmr.location = location
}

///|
/// Stop the IPC server and unregister this instance from `.unmbt/kaguya/registry/`.
pub fn DevAutomationServer::stop(self : DevAutomationServer) -> Unit {
  self.ipc.stop()
  @local_ipc.unregister_instance(self.record.app_id, self.record.pid)
}

///|
fn DevAutomationServer::get_or_create_session(
  self : DevAutomationServer,
  session_id : String,
) -> @engine_core.AutomationSession {
  let sid = if session_id.length() > 0 { session_id } else { "default" }
  match self.sessions.get(sid) {
    Some(s) => s
    None => {
      let s = @engine_core.AutomationSession::new(
        instance_key="\{self.record.app_id}:\{self.record.pid}",
      )
      self.sessions[sid] = s
      s
    }
  }
}

///|
fn dev_j_str(m : Map[String, Json], key : String) -> String? {
  match m.get(key) {
    Some(Json::String(s)) => Some(s)
    _ => None
  }
}

///|
fn dev_j_num(m : Map[String, Json], key : String) -> Double? {
  match m.get(key) {
    Some(Json::Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
fn dev_j_bool(m : Map[String, Json], key : String) -> Bool? {
  match m.get(key) {
    Some(Json::True) => Some(true)
    Some(Json::False) => Some(false)
    _ => None
  }
}

///|
fn parse_ipc_target(val : Json?) -> @engine_core.AutomationTarget? {
  match val {
    Some(Json::String(s)) =>
      if s.has_prefix("@e") {
        Some(@engine_core.AutomationTarget::Ref(s))
      } else if s.has_prefix("key=") {
        Some(@engine_core.AutomationTarget::TestId(s[4:].to_owned()))
      } else {
        Some(@engine_core.AutomationTarget::TestId(s))
      }
    Some(Json::Number(n, ..)) =>
      Some(
        @engine_core.AutomationTarget::NodeId(
          @ui_protocol.NodeId::new(n.to_int().reinterpret_as_uint()),
        ),
      )
    Some(Json::Object(o)) =>
      if dev_j_str(o, "ref") is Some(r) {
        Some(@engine_core.AutomationTarget::Ref(r))
      } else if dev_j_str(o, "test_id") is Some(tid) {
        Some(@engine_core.AutomationTarget::TestId(tid))
      } else if dev_j_str(o, "testId") is Some(tid) {
        Some(@engine_core.AutomationTarget::TestId(tid))
      } else if dev_j_str(o, "label") is Some(lbl) {
        Some(@engine_core.AutomationTarget::Label(lbl))
      } else if dev_j_num(o, "node_id") is Some(nid) {
        Some(
          @engine_core.AutomationTarget::NodeId(
            @ui_protocol.NodeId::new(nid.to_int().reinterpret_as_uint()),
          ),
        )
      } else {
        None
      }
    _ => None
  }
}

///|
fn parse_ipc_action(params : Map[String, Json]) -> @engine_core.AutomationAct? {
  let name = match dev_j_str(params, "action") {
    Some(s) => s
    None => return None
  }
  match name {
    "press" | "click" => Some(@engine_core.AutomationAct::Press)
    "focus" => Some(@engine_core.AutomationAct::Focus)
    "blur" => Some(@engine_core.AutomationAct::Blur)
    "set_value" | "setValue" =>
      Some(
        @engine_core.AutomationAct::SetValue(
          value=dev_j_str(params, "value").unwrap_or(""),
        ),
      )
    "insert_text" | "insertText" =>
      Some(
        @engine_core.AutomationAct::InsertText(
          text=dev_j_str(params, "text").unwrap_or(
            dev_j_str(params, "value").unwrap_or(""),
          ),
        ),
      )
    "select_text" | "selectText" =>
      Some(
        @engine_core.AutomationAct::SelectText(
          anchor=dev_j_num(params, "anchor").unwrap_or(0.0).to_int(),
          focus=dev_j_num(params, "focus").unwrap_or(0.0).to_int(),
        ),
      )
    "scroll_into_view" | "scrollIntoView" =>
      Some(@engine_core.AutomationAct::ScrollIntoView)
    "scroll_up" | "scrollUp" => Some(@engine_core.AutomationAct::ScrollUp)
    "scroll_down" | "scrollDown" => Some(@engine_core.AutomationAct::ScrollDown)
    "scroll_to_index" | "scrollToIndex" =>
      Some(
        @engine_core.AutomationAct::ScrollToIndex(
          index=dev_j_num(params, "index").unwrap_or(0.0).to_int(),
        ),
      )
    "scroll_page" | "scrollPage" => {
      let dir = dev_j_str(params, "direction").unwrap_or("down")
      Some(@engine_core.AutomationAct::ScrollPage(down=dir != "up"))
    }
    "query_list" | "queryList" =>
      Some(
        @engine_core.AutomationAct::QueryList(
          query=dev_j_str(params, "query").unwrap_or(""),
        ),
      )
    "expand" => Some(@engine_core.AutomationAct::Expand)
    "collapse" => Some(@engine_core.AutomationAct::Collapse)
    _ => None
  }
}

///|
fn parse_ipc_input(params : Map[String, Json]) -> @engine_core.AutomationInput? {
  let kind = match dev_j_str(params, "kind") {
    Some(s) => s
    None => return None
  }
  let fx = Float::from_double(dev_j_num(params, "x").unwrap_or(0.0))
  let fy = Float::from_double(dev_j_num(params, "y").unwrap_or(0.0))
  match kind {
    "pointer_move" | "pointerMove" =>
      Some(@engine_core.AutomationInput::PointerMove(x=fx, y=fy))
    "pointer_down" | "pointerDown" =>
      Some(
        @engine_core.AutomationInput::PointerDown(
          x=fx,
          y=fy,
          button=dev_j_num(params, "button").unwrap_or(0.0).to_int().to_byte(),
        ),
      )
    "pointer_up" | "pointerUp" =>
      Some(
        @engine_core.AutomationInput::PointerUp(
          x=fx,
          y=fy,
          button=dev_j_num(params, "button").unwrap_or(0.0).to_int().to_byte(),
        ),
      )
    "click" => Some(@engine_core.AutomationInput::Click(x=fx, y=fy))
    "scroll" =>
      Some(
        @engine_core.AutomationInput::Scroll(
          x=fx,
          y=fy,
          dx=Float::from_double(dev_j_num(params, "dx").unwrap_or(0.0)),
          dy=Float::from_double(dev_j_num(params, "dy").unwrap_or(0.0)),
        ),
      )
    "key_down" | "keyDown" =>
      Some(
        @engine_core.AutomationInput::KeyDown(
          key_code=dev_j_num(params, "key_code")
            .unwrap_or(0.0)
            .to_int()
            .reinterpret_as_uint(),
          modifiers=dev_j_num(params, "modifiers")
            .unwrap_or(0.0)
            .to_int()
            .to_byte(),
          repeat=dev_j_bool(params, "repeat").unwrap_or(false),
        ),
      )
    "type_text" | "typeText" =>
      Some(
        @engine_core.AutomationInput::TypeText(
          content=dev_j_str(params, "text").unwrap_or(
            dev_j_str(params, "content").unwrap_or(""),
          ),
        ),
      )
    "ime_preedit" | "imePreedit" =>
      Some(
        @engine_core.AutomationInput::ImePreedit(
          preedit=dev_j_str(params, "preedit").unwrap_or(""),
          cursor_start=dev_j_num(params, "cursor_start").unwrap_or(0.0).to_int(),
          cursor_end=dev_j_num(params, "cursor_end").unwrap_or(0.0).to_int(),
        ),
      )
    "ime_commit" | "imeCommit" =>
      Some(
        @engine_core.AutomationInput::ImeCommit(
          content=dev_j_str(params, "text").unwrap_or(
            dev_j_str(params, "content").unwrap_or(""),
          ),
        ),
      )
    "ime_cancel" | "imeCancel" => Some(@engine_core.AutomationInput::ImeCancel)
    "focus_next" | "focusNext" => Some(@engine_core.AutomationInput::FocusNext)
    "focus_prev" | "focusPrev" => Some(@engine_core.AutomationInput::FocusPrev)
    _ => None
  }
}

///|
fn ok_response(id : Json, result : Json) -> String {
  let m : Map[String, Json] = Map([])
  m["id"] = id
  m["ok"] = Json::boolean(true)
  m["result"] = result
  Json::object(m).stringify()
}

///|
fn err_response(id : Json, code : String, message : String) -> String {
  let err : Map[String, Json] = Map([])
  err["code"] = Json::string(code)
  err["message"] = Json::string(message)
  let m : Map[String, Json] = Map([])
  m["id"] = id
  m["ok"] = Json::boolean(false)
  m["error"] = Json::object(err)
  Json::object(m).stringify()
}

///|
fn hmr_record_to_json(hmr : DevHmrRecord) -> Json {
  let m : Map[String, Json] = Map([])
  m["generation"] = Json::number(hmr.generation.to_double())
  m["status"] = Json::string(hmr.status)
  m["swapped"] = Json::number(hmr.swapped.to_double())
  m["body_changed_ids"] = Json::array(
    hmr.body_changed_ids.map(fn(s) { Json::string(s) }),
  )
  m["signature_changed_ids"] = Json::array(
    hmr.signature_changed_ids.map(fn(s) { Json::string(s) }),
  )
  m["build_exit_code"] = Json::number(hmr.build_exit_code.to_double())
  m["compiler_diagnostics"] = Json::string(hmr.compiler_diagnostics)
  m["location"] = Json::string(hmr.location)
  Json::object(m)
}

///|
fn required_scope_for_dev_method(
  method_name : String,
) -> @local_ipc.IpcTokenScope {
  match method_name {
    "ping"
    | "info"
    | "tree"
    | "snapshot"
    | "capture"
    | "stats"
    | "state"
    | "errors"
    | "hmr_status"
    | "hmr_wait"
    | "rewind"
    | "trace"
    | "inspector_export_style"
    | "dev_get_diagnostics"
    | "dev_audit_layout"
    | "dev_trace_reactivity"
    | "dev_capture_strip"
    | "dev_export_wbtest"
    | "dev_query_api"
    | "dev_matrix_audit"
    | "dev_diff_visual"
    | "effects_list"
    | "quality_get" => @local_ipc.IpcTokenScope::ReadOnly
    _ => @local_ipc.IpcTokenScope::Control
  }
}

///|
fn dev_extract_auth_token(root : Map[String, Json]) -> String {
  if dev_j_str(root, "_auth_token") is Some(s) && s.length() > 0 {
    return s
  }
  if dev_j_str(root, "auth_token") is Some(s) && s.length() > 0 {
    return s
  }
  if root.get("params") is Some(Json::Object(p)) {
    if dev_j_str(p, "_auth_token") is Some(s) && s.length() > 0 {
      return s
    }
    if dev_j_str(p, "auth_token") is Some(s) && s.length() > 0 {
      return s
    }
  }
  ""
}

///|
/// Handle a single JSONL request line synchronously on the main thread and return its JSONL response.
/// Set `check_auth=true` (automatic in `poll_and_handle`) to enforce CSPRNG tiered session tokens.
pub fn DevAutomationServer::handle_jsonl_line(
  self : DevAutomationServer,
  host : DevHostRuntime,
  line : String,
  renderer_info_json~ : String = "{}",
  on_reload~ : () -> Bool = fn() { false },
  check_auth~ : Bool = false,
) -> String {
  let parsed = @json.parse(line) catch {
    err => return err_response(Json::null(), "PARSE_ERROR", "\{err}")
  }
  let root = match parsed {
    Json::Object(o) => o
    _ =>
      return err_response(
        Json::null(),
        "INVALID_REQUEST",
        "request must be a JSON object",
      )
  }
  let req_id = root.get("id").unwrap_or(Json::null())
  let method_name = match dev_j_str(root, "method") {
    Some(m) => m
    None =>
      return err_response(req_id, "INVALID_REQUEST", "missing 'method' field")
  }
  if check_auth && self.require_auth {
    if !self.record.tokens().is_valid() {
      return err_response(
        req_id, "UNAUTHORIZED", "server session tokens unavailable",
      )
    }
    let scope = required_scope_for_dev_method(method_name)
    let presented = dev_extract_auth_token(root)
    if !@local_ipc.validate_session_token(
        presented,
        self.record.tokens(),
        required=scope,
      ) {
      return err_response(
        req_id, "UNAUTHORIZED", "invalid or missing IPC session token",
      )
    }
  }
  let params : Map[String, Json] = match root.get("params") {
    Some(Json::Object(p)) => p
    _ => Map([])
  }
  let app = host.app()
  let dispatcher = @engine_core.AutomationDispatcher::new(app)

  match method_name {
    "ping" | "info" => ok_response(req_id, self.record.to_json())
    "tree" => {
      let tree_json = @json.parse(dispatcher.tree().to_accesskit_json()) catch {
        _ => Json::string(dispatcher.tree().to_accesskit_json())
      }
      ok_response(req_id, tree_json)
    }
    "snapshot" => {
      let sid = dev_j_str(params, "session_id").unwrap_or("default")
      let interactive = dev_j_bool(params, "interactive").unwrap_or(true)
      let diff_mode = dev_j_bool(params, "diff").unwrap_or(false)
      let scope = dev_j_str(params, "scope")
      let max_depth = dev_j_num(params, "depth").map(fn(v) { v.to_int() })
      let sess = self.get_or_create_session(sid)
      let text = if diff_mode {
        sess.diff_with_current(dispatcher.tree(), interactive_only=interactive)
      } else {
        sess.snapshot(
          dispatcher.tree(),
          interactive_only=interactive,
          scope~,
          max_depth~,
        )
      }
      let res : Map[String, Json] = Map([])
      res["snapshot"] = Json::string(text)
      res["ref_count"] = Json::number(sess.ref_count().to_double())
      res["session_id"] = Json::string(sid)
      ok_response(req_id, Json::object(res))
    }
    "capture" => {
      let png = dispatcher.capture_png_bytes()
      let res : Map[String, Json] = Map([])
      res["bytes"] = Json::number(png.length().to_double())
      res["width"] = Json::number(app.viewport_width().to_double())
      res["height"] = Json::number(app.viewport_height().to_double())
      res["minimized"] = Json::boolean(app.is_minimized())
      if dev_j_str(params, "path") is Some(out_path) && out_path.length() > 0 {
        let rc = c_write_file_bytes(@utf8.encode(out_path), png)
        if rc != 0 {
          return err_response(
            req_id,
            "IO_ERROR",
            "failed to write PNG to '\{out_path}'",
          )
        }
        res["path"] = Json::string(out_path)
      }
      ok_response(req_id, Json::object(res))
    }
    "stats" => {
      let st = app.stats()
      let tc = app.text_cache_stats()
      let frame : Map[String, Json] = Map([])
      frame["visited_nodes"] = Json::number(st.visited_nodes.to_double())
      frame["skipped_subtrees"] = Json::number(st.skipped_subtrees.to_double())
      frame["nodes_laid_out"] = Json::number(st.nodes_laid_out.to_double())
      frame["texts_shaped"] = Json::number(st.texts_shaped.to_double())
      frame["texts_wrapped"] = Json::number(st.texts_wrapped.to_double())
      frame["active_animations"] = Json::number(
        st.active_animations.to_double(),
      )
      frame["total_applied_commands"] = Json::number(
        st.total_applied_commands.to_double(),
      )
      frame["idle_skipped"] = Json::boolean(st.idle_skipped)
      let text_cache : Map[String, Json] = Map([])
      text_cache["shaping_hits"] = Json::number(tc.shaping_hits.to_double())
      text_cache["shaping_misses"] = Json::number(tc.shaping_misses.to_double())
      text_cache["linebreak_hits"] = Json::number(tc.linebreak_hits.to_double())
      text_cache["linebreak_misses"] = Json::number(
        tc.linebreak_misses.to_double(),
      )
      let renderer_val = @json.parse(renderer_info_json) catch {
        _ => Json::empty_object()
      }
      let res : Map[String, Json] = Map([])
      res["frame"] = Json::object(frame)
      res["text_cache"] = Json::object(text_cache)
      res["renderer"] = renderer_val
      res["live_nodes"] = Json::number(app.live_node_count().to_double())
      res["virtual_time_ms"] = Json::number(app.virtual_time_ms())
      res["frame_count"] = Json::number(app.frame_count().to_double())
      res["recycles"] = Json::number(host.recycle_count().to_double())
      res["hmr_epoch"] = Json::number(host.hmr_epoch().to_double())
      ok_response(req_id, Json::object(res))
    }
    "act" => {
      let sid = dev_j_str(params, "session_id").unwrap_or("default")
      let sess = self.get_or_create_session(sid)
      let target = match parse_ipc_target(params.get("target")) {
        Some(t) => t
        None =>
          return err_response(req_id, "INVALID_PARAMS", "missing valid target")
      }
      let action = match parse_ipc_action(params) {
        Some(a) => a
        None =>
          return err_response(req_id, "INVALID_PARAMS", "missing valid action")
      }
      let confirm_token = dev_j_str(params, "confirm_token")
      let do_settle = dev_j_bool(params, "settle").unwrap_or(false)
      if do_settle {
        let interactive = dev_j_bool(params, "interactive").unwrap_or(true)
        let (act_res, receipt_opt) = dispatcher.act_and_settle(
          target,
          action,
          session=sess,
          confirm_token~,
          interactive_only=interactive,
        )
        if !act_res.ok {
          let err : Map[String, Json] = Map([])
          err["code"] = Json::string(act_res.code)
          err["message"] = Json::string(act_res.message)
          let hint = act_res.fix_hint()
          if hint.length() > 0 {
            err["fix_hint"] = Json::string(hint)
          }
          if act_res.confirm_token is Some(tok) {
            err["confirm_token"] = Json::string(tok)
          }
          let m : Map[String, Json] = Map([])
          m["id"] = req_id
          m["ok"] = Json::boolean(false)
          m["error"] = Json::object(err)
          return Json::object(m).stringify()
        }
        let res : Map[String, Json] = Map([])
        res["code"] = Json::string(act_res.code)
        res["message"] = Json::string(act_res.message)
        if act_res.target_id is Some(tid) {
          res["target_id"] = Json::number(tid.value.to_double())
        }
        if act_res.matched_indices.length() > 0 {
          res["matched_indices"] = Json::array(
            act_res.matched_indices.map(fn(i) { Json::number(i.to_double()) }),
          )
        }
        if receipt_opt is Some(receipt) {
          res["settled"] = Json::boolean(receipt.settled)
          res["frames"] = Json::number(receipt.frames.to_double())
          res["diff"] = Json::string(receipt.diff)
          res["pending_tasks"] = Json::number(receipt.pending_tasks.to_double())
          let live_arr : Array[Json] = []
          for pair in receipt.live_announcements {
            let (msg, assertive) = pair
            let lo : Map[String, Json] = Map([])
            lo["message"] = Json::string(msg)
            lo["assertive"] = Json::boolean(assertive)
            live_arr.push(Json::object(lo))
          }
          res["live_announcements"] = Json::array(live_arr)
        }
        ok_response(req_id, Json::object(res))
      } else {
        let act_res = dispatcher.act(
          target,
          action,
          session=Some(sess),
          confirm_token~,
        )
        if !act_res.ok {
          let err : Map[String, Json] = Map([])
          err["code"] = Json::string(act_res.code)
          err["message"] = Json::string(act_res.message)
          let hint = act_res.fix_hint()
          if hint.length() > 0 {
            err["fix_hint"] = Json::string(hint)
          }
          if act_res.confirm_token is Some(tok) {
            err["confirm_token"] = Json::string(tok)
          }
          let m : Map[String, Json] = Map([])
          m["id"] = req_id
          m["ok"] = Json::boolean(false)
          m["error"] = Json::object(err)
          return Json::object(m).stringify()
        }
        let res : Map[String, Json] = Map([])
        res["code"] = Json::string(act_res.code)
        res["message"] = Json::string(act_res.message)
        if act_res.target_id is Some(tid) {
          res["target_id"] = Json::number(tid.value.to_double())
        }
        if act_res.matched_indices.length() > 0 {
          res["matched_indices"] = Json::array(
            act_res.matched_indices.map(fn(i) { Json::number(i.to_double()) }),
          )
        }
        app.advance()
        ok_response(req_id, Json::object(res))
      }
    }
    "input" => {
      let ev = match parse_ipc_input(params) {
        Some(e) => e
        None =>
          return err_response(
            req_id, "INVALID_PARAMS", "missing valid input 'kind'",
          )
      }
      let in_res = dispatcher.input(ev)
      if !in_res.ok {
        return err_response(req_id, in_res.code, in_res.message)
      }
      let res : Map[String, Json] = Map([])
      res["code"] = Json::string(in_res.code)
      res["message"] = Json::string(in_res.message)
      if dev_j_bool(params, "settle").unwrap_or(false) {
        let sid = dev_j_str(params, "session_id").unwrap_or("default")
        let sess = self.get_or_create_session(sid)
        let idle = dispatcher.idle()
        let interactive = dev_j_bool(params, "interactive").unwrap_or(true)
        res["settled"] = Json::boolean(idle.settled)
        res["frames"] = Json::number(idle.frames.to_double())
        res["diff"] = Json::string(
          sess.diff_with_current(
            dispatcher.tree(),
            interactive_only=interactive,
          ),
        )
      } else {
        app.advance()
      }
      ok_response(req_id, Json::object(res))
    }
    "idle" => {
      let max_frames = dev_j_num(params, "max_frames").unwrap_or(240.0).to_int()
      let step_ms = dev_j_num(params, "step_ms").unwrap_or(8.333)
      let idle = dispatcher.idle(max_frames~, step_ms~)
      let res : Map[String, Json] = Map([])
      res["settled"] = Json::boolean(idle.settled)
      res["frames"] = Json::number(idle.frames.to_double())
      res["elapsed_ms"] = Json::number(idle.elapsed_ms)
      res["active_animations"] = Json::number(
        idle.active_animations.to_double(),
      )
      ok_response(req_id, Json::object(res))
    }
    "state" => {
      let prefix = dev_j_str(params, "component").unwrap_or(
        dev_j_str(params, "prefix").unwrap_or(""),
      )
      let entries = host.state_store().snapshot_entries(prefix~)
      let arr : Array[Json] = []
      for e in entries {
        let o : Map[String, Json] = Map([])
        o["instance_path"] = Json::string(e.instance_path)
        o["slot_key"] = Json::string(e.slot_key)
        o["type_tag"] = Json::string(e.type_tag)
        o["base_type"] = Json::string(e.base_type)
        o["value"] = Json::string(e.decoded_value)
        o["byte_len"] = Json::number(e.byte_len.to_double())
        o["last_epoch"] = Json::number(e.last_epoch.to_double())
        arr.push(Json::object(o))
      }
      let graph = @ui_reactive.snapshot_reactive_graph()
      let g_obj : Map[String, Json] = Map([])
      g_obj["nodes"] = Json::number(graph.nodes.length().to_double())
      g_obj["edges"] = Json::number(graph.edges.length().to_double())
      g_obj["summary"] = Json::string(graph.summary())
      let res : Map[String, Json] = Map([])
      res["epoch"] = Json::number(
        host.state_store().current_epoch().to_double(),
      )
      res["entries"] = Json::array(arr)
      res["warnings"] = Json::array(
        host.state_store().warnings().map(fn(w) { Json::string(w) }),
      )
      res["reactive_graph"] = Json::object(g_obj)
      ok_response(req_id, Json::object(res))
    }
    "errors" => {
      let res : Map[String, Json] = Map([])
      match app.error_overlay() {
        Some(ov) => {
          let o : Map[String, Json] = Map([])
          o["title"] = Json::string(ov.title)
          o["message"] = Json::string(ov.message)
          o["location"] = Json::string(ov.location)
          o["details"] = Json::string(ov.details)
          res["overlay"] = Json::object(o)
        }
        None => res["overlay"] = Json::null()
      }
      res["build_exit_code"] = Json::number(
        self.hmr.build_exit_code.to_double(),
      )
      res["compiler_diagnostics"] = Json::string(self.hmr.compiler_diagnostics)
      res["location"] = Json::string(self.hmr.location)
      res["has_error"] = Json::boolean(
        app.error_overlay() is Some(_) || self.hmr.build_exit_code != 0,
      )
      ok_response(req_id, Json::object(res))
    }
    "hmr_status" | "hmr_wait" =>
      ok_response(req_id, hmr_record_to_json(self.hmr))
    "hmr_reload" => {
      let reloaded = on_reload()
      let res : Map[String, Json] = Map([])
      res["reloaded"] = Json::boolean(reloaded)
      res["hmr"] = hmr_record_to_json(self.hmr)
      ok_response(req_id, Json::object(res))
    }
    "rewind" => {
      let op = dev_j_str(params, "op").unwrap_or("list")
      match op {
        "list" => {
          let frames = self.rewind
            .list()
            .map(fn(m) {
              let o : Map[String, Json] = Map([])
              o["frame_index"] = Json::number(m.frame_index.to_double())
              o["timestamp_ms"] = Json::number(m.timestamp_ms)
              o["live_nodes"] = Json::number(m.live_nodes.to_double())
              Json::object(o)
            })
          let res : Map[String, Json] = Map([])
          res["frames"] = Json::array(frames)
          ok_response(req_id, Json::object(res))
        }
        "tree" => {
          let frame_idx = dev_j_num(params, "frame").unwrap_or(-1.0).to_int()
          match self.rewind.tree_at(frame_idx) {
            Some(tree) => {
              let j = @json.parse(tree.to_accesskit_json()) catch {
                _ => Json::string(tree.to_accesskit_json())
              }
              ok_response(req_id, j)
            }
            None =>
              err_response(
                req_id,
                "NOT_FOUND",
                "frame \{frame_idx} not found in rewind buffer",
              )
          }
        }
        "capture" => {
          let frame_idx = dev_j_num(params, "frame").unwrap_or(-1.0).to_int()
          match
            self.rewind.capture_png_at(
              frame_idx,
              app.viewport_width(),
              app.viewport_height(),
              scale_factor=app.scale_factor(),
            ) {
            Some(png) => {
              let res : Map[String, Json] = Map([])
              res["frame_index"] = Json::number(frame_idx.to_double())
              res["bytes"] = Json::number(png.length().to_double())
              if dev_j_str(params, "path") is Some(out_path) &&
                out_path.length() > 0 {
                if c_write_file_bytes(@utf8.encode(out_path), png) != 0 {
                  return err_response(
                    req_id,
                    "IO_ERROR",
                    "failed to write rewind PNG to '\{out_path}'",
                  )
                }
                res["path"] = Json::string(out_path)
              }
              ok_response(req_id, Json::object(res))
            }
            None =>
              err_response(
                req_id,
                "NOT_FOUND",
                "frame \{frame_idx} not found in rewind buffer",
              )
          }
        }
        _ =>
          err_response(
            req_id, "INVALID_PARAMS", "rewind op must be 'list', 'tree', or 'capture'",
          )
      }
    }
    "inspector_tweak" => {
      let node_id = match dev_j_num(params, "node_id") {
        Some(n) if n > 0.0 => Some(@ui_protocol.NodeId::new(n.to_uint()))
        _ =>
          match dev_j_str(params, "test_id") {
            Some(tid) => app.arena().node_id_by_test_id(tid)
            None => app.inspector_config().selected_node
          }
      }
      let target_id = match node_id {
        Some(id) => id
        None =>
          return err_response(
            req_id, "NOT_FOUND", "missing node_id/test_id or selected inspector node",
          )
      }
      let gap : Float? = dev_j_num(params, "gap").map(Float::from_double)
      let padding : @ui_protocol.Edge? = dev_j_num(params, "padding").map(fn(
        v,
      ) {
        @ui_protocol.Edge::all(Float::from_double(v))
      })
      let radius : Float? = dev_j_num(params, "radius").map(Float::from_double)
      let border_width : Float? = dev_j_num(params, "border_width").map(
        Float::from_double,
      )
      let opacity : Float? = dev_j_num(params, "opacity").map(
        Float::from_double,
      )
      let ok = app.inspector_tweak_style(
        id=target_id,
        gap?,
        padding?,
        radius?,
        border_width?,
        opacity?,
      )
      if ok {
        app.advance(ms=0.0)
      }
      let res : Map[String, Json] = Map([])
      res["ok"] = Json::boolean(ok)
      res["node_id"] = Json::number(target_id.value.to_double())
      if app.inspector_export_style(id=target_id) is Some(snippet) {
        res["style_mbt"] = Json::string(snippet)
      }
      ok_response(req_id, Json::object(res))
    }
    "inspector_export_style" => {
      let node_id = match dev_j_num(params, "node_id") {
        Some(n) if n > 0.0 => Some(@ui_protocol.NodeId::new(n.to_uint()))
        _ =>
          match dev_j_str(params, "test_id") {
            Some(tid) => app.arena().node_id_by_test_id(tid)
            None => app.inspector_config().selected_node
          }
      }
      match node_id.bind(fn(id) { app.inspector_export_style(id~) }) {
        Some(snippet) => {
          let res : Map[String, Json] = Map([])
          res["style_mbt"] = Json::string(snippet)
          ok_response(req_id, Json::object(res))
        }
        None =>
          err_response(
            req_id, "NOT_FOUND", "no live node found for inspector style export",
          )
      }
    }
    "trace" => {
      let limit = dev_j_num(params, "limit").unwrap_or(20.0).to_int()
      let traces = app.causal_traces()
      let start = if limit > 0 && traces.length() > limit {
        traces.length() - limit
      } else {
        0
      }
      let arr : Array[Json] = []
      for i in start..<traces.length() {
        arr.push(traces[i].to_json())
      }
      let res : Map[String, Json] = Map([])
      res["trace_enabled"] = Json::boolean(host.config.trace_enabled)
      res["entries"] = Json::array(arr)
      ok_response(req_id, Json::object(res))
    }
    "dev_get_diagnostics" => {
      let res : Map[String, Json] = Map([])
      match app.error_overlay() {
        Some(ov) => {
          let o : Map[String, Json] = Map([])
          o["title"] = Json::string(ov.title)
          o["message"] = Json::string(ov.message)
          o["location"] = Json::string(ov.location)
          o["details"] = Json::string(ov.details)
          res["overlay"] = Json::object(o)
        }
        None => res["overlay"] = Json::null()
      }
      let rdiags = if dev_j_bool(params, "drain").unwrap_or(false) {
        @ui_reactive.take_diagnostics()
      } else {
        @ui_reactive.peek_diagnostics()
      }
      let diag_arr : Array[Json] = rdiags.map(fn(d) {
        Json::string(@ui_reactive.format_diagnostic(d))
      })
      let diag_structured : Array[Json] = rdiags.map(fn(d) {
        let o : Map[String, Json] = Map([])
        o["code"] = Json::string(@ui_reactive.diagnostic_code(d))
        o["message"] = Json::string(@ui_reactive.format_diagnostic(d))
        o["fix_hint"] = Json::string(@ui_reactive.diagnostic_fix_hint(d))
        Json::object(o)
      })
      res["build_exit_code"] = Json::number(
        self.hmr.build_exit_code.to_double(),
      )
      res["compiler_diagnostics"] = Json::string(self.hmr.compiler_diagnostics)
      res["location"] = Json::string(self.hmr.location)
      res["reactive_diagnostics"] = Json::array(diag_arr)
      res["reactive_diagnostics_structured"] = Json::array(diag_structured)
      res["hmr"] = hmr_record_to_json(self.hmr)
      res["has_error"] = Json::boolean(
        app.error_overlay() is Some(_) ||
        self.hmr.build_exit_code != 0 ||
        diag_arr.length() > 0,
      )
      ok_response(req_id, Json::object(res))
    }
    "dev_audit_layout" => {
      let issues = app.audit_layout()
      let res : Map[String, Json] = Map([])
      res["count"] = Json::number(issues.length().to_double())
      res["issues"] = Json::array(issues.map(fn(i) { i.to_json() }))
      ok_response(req_id, Json::object(res))
    }
    "dev_trace_reactivity" => {
      let limit = dev_j_num(params, "limit").unwrap_or(20.0).to_int()
      let traces = app.causal_traces()
      let start = if limit > 0 && traces.length() > limit {
        traces.length() - limit
      } else {
        0
      }
      let arr : Array[Json] = []
      for i in start..<traces.length() {
        arr.push(traces[i].to_json())
      }
      let rdiags = @ui_reactive.peek_diagnostics().map(fn(d) {
        Json::string(@ui_reactive.format_diagnostic(d))
      })
      let graph = @ui_reactive.snapshot_reactive_graph()
      let res : Map[String, Json] = Map([])
      res["trace_enabled"] = Json::boolean(host.config.trace_enabled)
      res["entries"] = Json::array(arr)
      res["reactive_diagnostics"] = Json::array(rdiags)
      res["graph_summary"] = Json::string(graph.summary())
      ok_response(req_id, Json::object(res))
    }
    "dev_capture_strip" => {
      let deltas : Array[Double] = []
      if params.get("deltas_ms") is Some(Json::Array(arr)) {
        for d in arr {
          if d is Json::Number(v, ..) {
            deltas.push(v)
          }
        }
      }
      if deltas.length() == 0 {
        deltas.push(0.0)
        deltas.push(32.0)
        deltas.push(64.0)
        deltas.push(128.0)
      }
      let gap = dev_j_num(params, "gap").unwrap_or(8.0).to_int()
      let png = dispatcher.render_keyframe_strip_png(deltas, gap~)
      let res : Map[String, Json] = Map([])
      res["bytes"] = Json::number(png.length().to_double())
      res["deltas_ms"] = Json::array(deltas.map(fn(v) { Json::number(v) }))
      if dev_j_str(params, "path") is Some(out_path) && out_path.length() > 0 {
        if c_write_file_bytes(@utf8.encode(out_path), png) != 0 {
          return err_response(
            req_id,
            "IO_ERROR",
            "failed to write strip PNG to '\{out_path}'",
          )
        }
        res["path"] = Json::string(out_path)
      }
      ok_response(req_id, Json::object(res))
    }
    "dev_export_wbtest" => {
      let sid = dev_j_str(params, "session_id").unwrap_or("default")
      let sess = self.get_or_create_session(sid)
      let test_name = dev_j_str(params, "test_name").unwrap_or(
        "recorded_dev_flow",
      )
      let mount_expr = dev_j_str(params, "mount_expr").unwrap_or("mount_app()")
      let src = sess.export_wbtest(
        dispatcher.tree(),
        test_name~,
        mount_expr~,
        width=app.viewport_width(),
        height=app.viewport_height(),
      )
      let res : Map[String, Json] = Map([])
      res["steps_count"] = Json::number(
        sess.recorded_steps().length().to_double(),
      )
      res["source"] = Json::string(src)
      ok_response(req_id, Json::object(res))
    }
    "dev_query_api" => {
      let query = dev_j_str(params, "query").unwrap_or("")
      let pkg_filter = dev_j_str(params, "package").unwrap_or("")
      let root_dir = dev_j_str(params, "workspace_root").unwrap_or(
        self.record.cwd,
      )
      let limit = dev_j_num(params, "limit").unwrap_or(30.0).to_int()
      let res = dev_handle_query_api(root_dir, query, pkg_filter, limit)
      ok_response(req_id, res)
    }
    "dev_vet_and_build" => {
      let target_path = dev_j_str(params, "path").unwrap_or("")
      let inline_source = dev_j_str(params, "source")
      let do_reload = dev_j_bool(params, "reload").unwrap_or(false)
      let diags : Array[@hmr_injector.VetDiagnostic] = []
      match inline_source {
        Some(src) => {
          let fname = if target_path.length() > 0 {
            target_path
          } else {
            "<inline>.mbt"
          }
          for d in @hmr_injector.vet_source(fname, src) {
            diags.push(d)
          }
        }
        None => {
          let eff_path = if target_path.length() > 0 {
            target_path
          } else {
            self.record.cwd
          }
          dev_collect_vet_diagnostics(eff_path, diags)
        }
      }
      let reloaded = if do_reload { on_reload() } else { false }
      let mut err_count = 0
      let mut warn_count = 0
      for d in diags {
        match d.severity {
          @hmr_injector.VetSeverity::Error => err_count = err_count + 1
          @hmr_injector.VetSeverity::Warning => warn_count = warn_count + 1
        }
      }
      let parsed_diags = @json.parse(
        @hmr_injector.vet_diagnostics_to_json(diags),
      ) catch {
        _ => Json::array([])
      }
      let res : Map[String, Json] = Map([])
      res["error_count"] = Json::number(err_count.to_double())
      res["warning_count"] = Json::number(warn_count.to_double())
      res["diagnostics"] = parsed_diags
      res["reloaded"] = Json::boolean(reloaded)
      res["hmr"] = hmr_record_to_json(self.hmr)
      ok_response(req_id, Json::object(res))
    }
    "dev_matrix_audit" => {
      let viewports : Array[(Int32, Int32)] = []
      if params.get("viewports") is Some(Json::Array(arr)) {
        for item in arr {
          if item is Json::Object(vo) {
            let w = dev_j_num(vo, "width").unwrap_or(800.0).to_int()
            let h = dev_j_num(vo, "height").unwrap_or(600.0).to_int()
            if w > 0 && h > 0 {
              viewports.push((w, h))
            }
          }
        }
      }
      if viewports.length() == 0 {
        viewports.push((800, 600))
        viewports.push((1280, 800))
        viewports.push((1440, 900))
      }
      let scales : Array[Double] = []
      if params.get("scales") is Some(Json::Array(arr)) {
        for item in arr {
          if item is Json::Number(s, ..) && s > 0.0 {
            scales.push(s)
          }
        }
      }
      if scales.length() == 0 {
        scales.push(1.0)
        scales.push(2.0)
      }
      let themes : Array[(String, @ui_protocol.Color)] = []
      if params.get("themes") is Some(Json::Array(arr)) {
        for item in arr {
          if item is Json::String(t) {
            if t == "dark" {
              themes.push(("dark", @ui_protocol.Color::hex(0x0F172AU)))
            } else {
              themes.push(("light", @ui_protocol.Color::hex(0xF8FAFCU)))
            }
          }
        }
      }
      if themes.length() == 0 {
        themes.push(("light", @ui_protocol.Color::hex(0xF8FAFCU)))
        themes.push(("dark", @ui_protocol.Color::hex(0x0F172AU)))
      }
      let snapshot = app.arena().clone_snapshot()
      let cells : Array[Json] = []
      let mut total_issues = 0
      for vp in viewports {
        let (vw, vh) = vp
        for scale in scales {
          for th in themes {
            let (theme_name, bg) = th
            let probe = @engine_core.HeadlessApp::new(
              width=vw,
              height=vh,
              scale_factor=scale,
            )
            probe.arena().restore_from(snapshot)
            probe.advance(ms=0.0)
            let issues = probe.audit_layout(default_bg=bg)
            total_issues = total_issues + issues.length()
            let cell : Map[String, Json] = Map([])
            cell["width"] = Json::number(vw.to_double())
            cell["height"] = Json::number(vh.to_double())
            cell["scale"] = Json::number(scale)
            cell["theme"] = Json::string(theme_name)
            cell["issue_count"] = Json::number(issues.length().to_double())
            cell["issues"] = Json::array(issues.map(fn(i) { i.to_json() }))
            cells.push(Json::object(cell))
          }
        }
      }
      let res : Map[String, Json] = Map([])
      res["total_cells"] = Json::number(cells.length().to_double())
      res["total_issues"] = Json::number(total_issues.to_double())
      res["cells"] = Json::array(cells)
      ok_response(req_id, Json::object(res))
    }
    "dev_diff_visual" => {
      let tolerance = dev_j_num(params, "tolerance").unwrap_or(2.0).to_int()
      let after_fb = dispatcher.capture_framebuffer()
      let w = app.viewport_width()
      let h = app.viewport_height()
      let scale = app.scale_factor()
      let baseline_idx_opt : Int32? = match
        dev_j_num(params, "baseline_frame") {
        Some(n) => Some(n.to_int())
        None => {
          let frames = self.rewind.list()
          if frames.length() >= 2 {
            Some(frames[frames.length() - 2].frame_index)
          } else if frames.length() == 1 {
            Some(frames[0].frame_index)
          } else {
            None
          }
        }
      }
      let (before_fb, used_frame) : (@engine_core.Framebuffer, Int32) = match
        baseline_idx_opt {
        Some(idx) => {
          let mut found : @engine_core.Framebuffer? = None
          for e in self.rewind.entries {
            if e.meta.frame_index == idx {
              let tmp = @engine_core.HeadlessApp::new(
                width=if w > 0 { w } else { 800 },
                height=if h > 0 { h } else { 600 },
                scale_factor=scale,
              )
              tmp.arena().restore_from(e.arena)
              found = Some(tmp.capture_offscreen_framebuffer())
              break
            }
          }
          match found {
            Some(fb) => (fb, idx)
            None => (after_fb, app.frame_count())
          }
        }
        None => (after_fb, app.frame_count())
      }
      let vdiff = @engine_core.diff_framebuffer_visual(
        before_fb,
        after_fb,
        tolerance~,
      )
      let res : Map[String, Json] = Map([])
      res["baseline_frame"] = Json::number(used_frame.to_double())
      res["current_frame"] = Json::number(app.frame_count().to_double())
      res["different_pixels"] = Json::number(vdiff.different_pixels.to_double())
      res["total_pixels"] = Json::number(vdiff.total_pixels.to_double())
      res["change_ratio"] = Json::number(vdiff.change_ratio)
      res["max_channel_delta"] = Json::number(
        vdiff.max_channel_delta.to_double(),
      )
      res["dimension_mismatch"] = Json::boolean(vdiff.dimension_mismatch)
      match vdiff.changed_bbox {
        Some(b) => {
          let bo : Map[String, Json] = Map([])
          bo["x"] = Json::number(b.x.to_double())
          bo["y"] = Json::number(b.y.to_double())
          bo["width"] = Json::number(b.width.to_double())
          bo["height"] = Json::number(b.height.to_double())
          res["changed_bbox"] = Json::object(bo)
        }
        None => res["changed_bbox"] = Json::null()
      }
      if dev_j_str(params, "path") is Some(out_path) && out_path.length() > 0 {
        let png = @engine_core.encode_png(vdiff.highlight)
        if c_write_file_bytes(@utf8.encode(out_path), png) != 0 {
          return err_response(
            req_id,
            "IO_ERROR",
            "failed to write visual diff PNG to '\{out_path}'",
          )
        }
        res["path"] = Json::string(out_path)
        res["highlight_png_bytes"] = Json::number(png.length().to_double())
      }
      ok_response(req_id, Json::object(res))
    }
    "dev_mcp" => {
      let payload = match dev_j_str(params, "jsonrpc_line") {
        Some(s) => s
        None =>
          match params.get("request") {
            Some(j) => j.stringify()
            None =>
              return err_response(
                req_id, "INVALID_PARAMS", "dev_mcp requires 'jsonrpc_line' or 'request'",
              )
          }
      }
      let resp_opt = self.handle_dev_mcp_jsonrpc(
        host,
        payload,
        renderer_info_json~,
        on_reload~,
      )
      let res : Map[String, Json] = Map([])
      res["response"] = match resp_opt {
        Some(r) => @json.parse(r) catch { _ => Json::string(r) }
        None => Json::null()
      }
      ok_response(req_id, Json::object(res))
    }
    "mcp" => {
      // Dev V8 Guest MCP bridge: forward JSON-RPC 2.0 to Guest `globalThis.__kaguya_mcp_dispatch`
      // when the app imported `@ui_mcp` in Dev mode, preserving Dev/Release symmetry.
      let payload = match dev_j_str(params, "jsonrpc_line") {
        Some(s) => s
        None =>
          match params.get("request") {
            Some(j) => j.stringify()
            None =>
              return err_response(
                req_id, "INVALID_PARAMS", "mcp requires 'jsonrpc_line' or 'request'",
              )
          }
      }
      let escaped = Json::string(payload).stringify()
      let expr = "typeof globalThis.__kaguya_mcp_dispatch === 'function' ? String(globalThis.__kaguya_mcp_dispatch(\{escaped})) : ''"
      let guest_resp = host.eval_guest_js(expr, filename="dev_mcp_bridge.js") catch {
        _ => ""
      }
      let res : Map[String, Json] = Map([])
      res["guest_has_mcp"] = Json::boolean(guest_resp.length() > 0)
      res["response"] = if guest_resp.length() > 0 {
        @json.parse(guest_resp) catch {
          _ => Json::string(guest_resp)
        }
      } else {
        Json::null()
      }
      ok_response(req_id, Json::object(res))
    }
    "effects_list" => {
      let list = @engine_core.list_active_effects()
      let arr : Array[Json] = []
      for item in list {
        let o : Map[String, Json] = Map([])
        o["node_id"] = Json::number(item.node_id.to_double())
        o["test_id"] = Json::string(item.test_id)
        o["name"] = Json::string(item.name)
        o["clock_mode"] = Json::string(item.clock_mode)
        o["active"] = Json::boolean(item.active)
        o["params"] = Json::array(
          item.params.map(fn(v) { Json::number(v.to_double()) }),
        )
        arr.push(Json::object(o))
      }
      let res : Map[String, Json] = Map([])
      res["count"] = Json::number(arr.length().to_double())
      res["effects"] = Json::array(arr)
      ok_response(req_id, Json::object(res))
    }
    "effects_set" => {
      let target = match dev_j_str(params, "target") {
        Some(t) if t.length() > 0 => t
        _ =>
          return err_response(
            req_id, "INVALID_PARAMS", "effects_set requires non-empty 'target'",
          )
      }
      let slot = match dev_j_num(params, "slot") {
        Some(n) => n.to_int()
        None =>
          return err_response(
            req_id, "INVALID_PARAMS", "effects_set requires numeric 'slot'",
          )
      }
      let value = match dev_j_num(params, "value") {
        Some(v) => Float::from_double(v)
        None =>
          return err_response(
            req_id, "INVALID_PARAMS", "effects_set requires numeric 'value'",
          )
      }
      let ok = @engine_core.set_active_effect_param(target, slot, value)
      if ok {
        app.advance(ms=0.0)
      }
      let res : Map[String, Json] = Map([])
      res["ok"] = Json::boolean(ok)
      res["target"] = Json::string(target)
      res["slot"] = Json::number(slot.to_double())
      res["value"] = Json::number(value.to_double())
      ok_response(req_id, Json::object(res))
    }
    "quality_get" => {
      let q_label = match app.effect_quality() {
        @ui_protocol.EffectQuality::Auto => "auto"
        @ui_protocol.EffectQuality::Full => "full"
        @ui_protocol.EffectQuality::Reduced => "reduced"
        @ui_protocol.EffectQuality::Minimal => "minimal"
      }
      let res : Map[String, Json] = Map([])
      res["quality"] = Json::string(q_label)
      res["tier"] = Json::number(app.resolved_effect_quality_tier().to_double())
      ok_response(req_id, Json::object(res))
    }
    "quality_set" => {
      let raw_tier = dev_j_str(params, "tier").unwrap_or(
        dev_j_str(params, "quality").unwrap_or("auto"),
      )
      let next_q = match raw_tier {
        "full" | "Full" | "0" => @ui_protocol.EffectQuality::Full
        "reduced" | "Reduced" | "1" => @ui_protocol.EffectQuality::Reduced
        "minimal" | "Minimal" | "2" => @ui_protocol.EffectQuality::Minimal
        _ => @ui_protocol.EffectQuality::Auto
      }
      app.set_effect_quality(next_q)
      app.advance(ms=0.0)
      let res : Map[String, Json] = Map([])
      res["quality"] = Json::string(raw_tier)
      res["tier"] = Json::number(app.resolved_effect_quality_tier().to_double())
      ok_response(req_id, Json::object(res))
    }
    _ =>
      err_response(req_id, "UNKNOWN_METHOD", "unknown method '\{method_name}'")
  }
}

///|
/// Drain all currently queued IPC requests synchronously on the main thread.
/// Returns the number of requests handled.
pub fn DevAutomationServer::poll_and_handle(
  self : DevAutomationServer,
  host : DevHostRuntime,
  renderer_info_json~ : String = "{}",
  on_reload~ : () -> Bool = fn() { false },
) -> Int32 {
  let mut count = 0
  while true {
    match self.ipc.poll_request() {
      None => break
      Some(req) => {
        let resp = self.handle_jsonl_line(
          host,
          req.line,
          renderer_info_json~,
          on_reload~,
          check_auth=true,
        )
        let _ = self.ipc.respond(req.req_id, resp)
        count = count + 1
      }
    }
  }
  count
}
