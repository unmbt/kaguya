///|
/// Target selector for semantic automation actions (`AutomationDispatcher::act`).
#derive(Eq, Debug)
pub(all) enum AutomationTarget {
  NodeId(@ui_protocol.NodeId)
  TestId(String)
  Label(String)
  Ref(String)
}

///|
/// High-level semantic action layer (MyGo `act` paradigm) routed through the retained arena.
#derive(Eq, Debug)
pub(all) enum AutomationAct {
  Press
  Focus
  Blur
  SetValue(value~ : String)
  InsertText(text~ : String)
  SelectText(anchor~ : Int32, focus~ : Int32)
  ScrollIntoView
  ScrollUp
  ScrollDown
  ScrollToIndex(index~ : Int32)
  ScrollPage(down~ : Bool)
  QueryList(query~ : String)
  Expand
  Collapse
}

///|
/// Low-level raw input layer (MyGo `input` paradigm) sharing the exact OS hit-testing & dispatch path.
#derive(Eq, Debug)
pub(all) enum AutomationInput {
  PointerMove(x~ : Float, y~ : Float)
  PointerDown(x~ : Float, y~ : Float, button~ : Byte)
  PointerUp(x~ : Float, y~ : Float, button~ : Byte)
  Click(x~ : Float, y~ : Float)
  Scroll(x~ : Float, y~ : Float, dx~ : Float, dy~ : Float)
  KeyDown(key_code~ : UInt32, modifiers~ : Byte, repeat~ : Bool)
  TypeText(content~ : String)
  ImePreedit(preedit~ : String, cursor_start~ : Int32, cursor_end~ : Int32)
  ImeCommit(content~ : String)
  ImeCancel
  FocusNext
  FocusPrev
}

///|
/// Structured outcome returned by `AutomationDispatcher::act` and `AutomationDispatcher::input`.
#derive(Eq, Debug)
pub(all) struct AutomationActionResult {
  ok : Bool
  code : String
  message : String
  target_id : @ui_protocol.NodeId?
  confirm_token : String?
  matched_indices : Array[Int32]
}

///|
/// Return an LLM-friendly self-healing `fix_hint` for failed or confirmation-gated automation results.
pub fn AutomationActionResult::fix_hint(
  self : AutomationActionResult,
) -> String {
  if self.ok {
    return ""
  }
  match self.code {
    "STALE_REF" =>
      "Run snapshot again to obtain fresh monotonic @eN refs, or address the control by stable key=<test_id>."
    "NOT_FOUND" =>
      "Inspect the current UI tree with snapshot (or snapshot --all) to verify the control is mounted and its test_id/label matches."
    "CONFIRM_REQUIRED" =>
      match self.confirm_token {
        Some(tok) =>
          "Ask the user to approve this destructive action, then re-invoke with confirm_token='\{tok}'."
        None =>
          "Ask the user to approve this destructive action and supply the returned confirm_token."
      }
    "ACTION_REJECTED" =>
      "Verify the target control is enabled, not read-only, and supports the requested action (e.g. set_value only applies to editable inputs)."
    "NO_SESSION" =>
      "Pass an active AutomationSession (or use key=<test_id> instead of @eN) so short references can be resolved."
    _ =>
      "Check the error message and inspect the current snapshot/diagnostics before retrying."
  }
}

///|
/// Registry of external native/hybrid snapshot providers (e.g. `platform_shell` modal file dialogs,
/// system tray menus, or `ui_webview` states) surfaced at the top of `AutomationSession::snapshot`
/// so external AI agents never hit blind spots outside the retained `NodeArena`.
let external_snapshot_providers : Map[String, () -> Array[String]] = Map([])

///|
/// Register a named external snapshot provider emitting lines such as
/// `@modal [file_dialog] mode=open filters=[...] status=WAITING_FOR_USER_FILE_PICK`.
pub fn register_external_snapshot_provider(
  key : String,
  provider : () -> Array[String],
) -> Unit {
  external_snapshot_providers[key] = provider
}

///|
/// Remove a previously registered external snapshot provider.
pub fn unregister_external_snapshot_provider(key : String) -> Unit {
  external_snapshot_providers.remove(key)
}

///|
/// Collect all currently active external snapshot lines from registered providers.
pub fn collect_external_snapshot_lines() -> Array[String] {
  let out : Array[String] = []
  external_snapshot_providers.each(fn(_k, provider) {
    for line in provider() {
      if line.length() > 0 {
        out.push(line)
      }
    }
  })
  out
}

///|
/// Post-Settle receipt returned by `act_and_settle` / `ui_act(..., settle=true)` (ADR-012):
/// bundles the compact semantic diff, Live Region announcements emitted during settle,
/// and pending async task count so agents never fall back to blind `sleep` polling.
#derive(Eq, Debug)
pub(all) struct AutomationSettleReceipt {
  settled : Bool
  frames : Int32
  elapsed_ms : Double
  diff : String
  live_announcements : Array[(String, Bool)]
  pending_tasks : Int32
}

///|
/// Short-lived one-time confirmation challenge for destructive UI controls (`destructive=true`).
#derive(Eq, Debug)
pub(all) struct PendingConfirmation {
  token : String
  node_id : @ui_protocol.NodeId
  generation : UInt32
  label : String
  impact : String
  expires_at_ms : Double
  mut approved : Bool
}

///|
/// Single exploratory step recorded by `AutomationSession` for `dev_export_wbtest`.
#derive(Eq, Debug)
pub(all) struct RecordedAutomationStep {
  op : String
  target : String
  action : String
  value : String
  x : Double
  y : Double
}

///|
/// Structured outcome returned by `AutomationDispatcher::idle`.
#derive(Eq, Debug)
pub(all) struct AutomationIdleResult {
  settled : Bool
  frames : Int32
  elapsed_ms : Double
  active_animations : Int32
}

///|
/// Session-level short-reference binding (`@e1`, `@e2`, ...) validated against
/// `NodeArena` generational `NodeId` and `test_id` to prevent stale reference reuse.
#derive(Eq, Debug)
pub(all) struct AutomationRefEntry {
  ref_id : String
  node_id : @ui_protocol.NodeId
  generation : UInt32
  test_id : String
  role : String
  label : String
}

///|
/// Single normalized line in a compact agent-oriented semantic snapshot.
#derive(Eq, Debug)
pub(all) struct CompactSnapshotLine {
  ref_id : String
  node_id : UInt32
  generation : UInt32
  test_id : String
  signature : String
  rendered : String
}

///|
/// Per-session short-reference table and previous snapshot buffer for low-token `@eN`
/// addressing and incremental `+ / - / / / =` semantic diffs.
/// Live nodes retain a monotonic `@eN` across the session; unmounted refs enter `tombstones`
/// and are never recycled, preventing accidental mis-clicks when widgets shift.
pub struct AutomationSession {
  mut instance_key : String
  mut next_ref_seq : Int32
  mut next_confirm_seq : Int32
  refs : Map[String, AutomationRefEntry]
  node_to_ref : Map[(UInt32, UInt32), String]
  tombstones : Map[String, Bool]
  pending_confirmations : Map[String, PendingConfirmation]
  recorded_steps : Array[RecordedAutomationStep]
  mut last_lines : Array[CompactSnapshotLine]
}

///|
/// Create a new empty automation session optionally bound to `instance_key` (e.g. `app_id:pid`).
pub fn AutomationSession::new(instance_key~ : String = "") -> AutomationSession {
  {
    instance_key,
    next_ref_seq: 1,
    next_confirm_seq: 1,
    refs: Map([]),
    node_to_ref: Map([]),
    tombstones: Map([]),
    pending_confirmations: Map([]),
    recorded_steps: [],
    last_lines: [],
  }
}

///|
/// Return the instance key associated with this session.
pub fn AutomationSession::instance_key(self : AutomationSession) -> String {
  self.instance_key
}

///|
/// Rebind the session to `instance_key`. If the key changed (e.g., process restarted or target switched),
/// all existing `@eN` references are invalidated immediately to avoid stale cross-instance actions.
pub fn AutomationSession::bind_instance(
  self : AutomationSession,
  instance_key : String,
) -> Bool {
  if self.instance_key == instance_key {
    return false
  }
  self.instance_key = instance_key
  self.next_ref_seq = 1
  self.next_confirm_seq = 1
  self.refs.clear()
  self.node_to_ref.clear()
  self.tombstones.clear()
  self.pending_confirmations.clear()
  self.recorded_steps.clear()
  self.last_lines = []
  true
}

///|
/// Mark a pending two-phase destructive confirmation token as approved (Human-in-the-Loop).
pub fn AutomationSession::approve_confirmation(
  self : AutomationSession,
  token : String,
) -> Bool {
  match self.pending_confirmations.get(token) {
    Some(p) => {
      p.approved = true
      true
    }
    None => false
  }
}

///|
/// Inspect a pending two-phase destructive confirmation entry by token.
pub fn AutomationSession::pending_confirmation(
  self : AutomationSession,
  token : String,
) -> PendingConfirmation? {
  self.pending_confirmations.get(token)
}

///|
/// Return the list of recorded exploratory automation steps in this session.
pub fn AutomationSession::recorded_steps(
  self : AutomationSession,
) -> Array[RecordedAutomationStep] {
  self.recorded_steps.copy()
}

///|
/// Clear recorded exploratory automation steps.
pub fn AutomationSession::clear_recorded_steps(
  self : AutomationSession,
) -> Unit {
  self.recorded_steps.clear()
}

///|
/// Record a single automation step for later export via `export_wbtest`.
pub fn AutomationSession::record_step(
  self : AutomationSession,
  step : RecordedAutomationStep,
) -> Unit {
  if self.recorded_steps.length() >= 256 {
    let _ = self.recorded_steps.remove(0)
  }
  self.recorded_steps.push(step)
}

///|
/// Export recorded exploratory session steps and final semantic snapshot assertions
/// as a standard MoonBit `*_wbtest.mbt` virtual-clock regression test (`dev_export_wbtest`).
pub fn AutomationSession::export_wbtest(
  self : AutomationSession,
  tree : A11yTreeSnapshot,
  test_name~ : String = "recorded_automation_flow",
  mount_expr~ : String = "mount_app()",
  width~ : Int32 = 800,
  height~ : Int32 = 600,
) -> String {
  let sb = StringBuilder(capacity=1024)
  sb.write_string("///|\n")
  sb.write_string("test \"\{a11y_json_escape(test_name)}\" {\n")
  sb.write_string(
    "  let app = @engine_core.HeadlessApp::new(width=\{width}, height=\{height})\n",
  )
  sb.write_string("  @ui_protocol.reset_bridge()\n")
  sb.write_string(
    "  @ui_protocol.set_direct_sink(fn(cmd) { app.apply_command(cmd) })\n",
  )
  sb.write_string(
    "  let (_, scope) = @ui_reactive.with_scope(fn() { \{mount_expr} })\n",
  )
  sb.write_string("  app.advance()\n")
  sb.write_string(
    "  let dispatcher = @engine_core.AutomationDispatcher::new(app)\n",
  )
  sb.write_string("  let session = @engine_core.AutomationSession::new()\n")
  sb.write_string("  let _ = session.snapshot(dispatcher.tree())\n")
  for step in self.recorded_steps {
    if step.op == "act" {
      let target_expr = if step.target.has_prefix("@e") {
        "@engine_core.AutomationTarget::Ref(\"\{a11y_json_escape(step.target)}\")"
      } else {
        "@engine_core.AutomationTarget::TestId(\"\{a11y_json_escape(step.target)}\")"
      }
      let act_expr = match step.action {
        "press" => "@engine_core.AutomationAct::Press"
        "focus" => "@engine_core.AutomationAct::Focus"
        "blur" => "@engine_core.AutomationAct::Blur"
        "set_value" =>
          "@engine_core.AutomationAct::SetValue(value=\"\{a11y_json_escape(step.value)}\")"
        "insert_text" =>
          "@engine_core.AutomationAct::InsertText(text=\"\{a11y_json_escape(step.value)}\")"
        "expand" => "@engine_core.AutomationAct::Expand"
        "collapse" => "@engine_core.AutomationAct::Collapse"
        "scroll_up" => "@engine_core.AutomationAct::ScrollUp"
        "scroll_down" => "@engine_core.AutomationAct::ScrollDown"
        _ => "@engine_core.AutomationAct::Press"
      }
      sb.write_string(
        "  let _ = dispatcher.act(\{target_expr}, \{act_expr}, session=Some(session))\n",
      )
      sb.write_string("  let _ = dispatcher.idle()\n")
    } else if step.op == "input" {
      match step.action {
        "click" =>
          sb.write_string(
            "  let _ = dispatcher.input(@engine_core.AutomationInput::Click(x=\{step.x}, y=\{step.y}))\n",
          )
        "type_text" =>
          sb.write_string(
            "  let _ = dispatcher.input(@engine_core.AutomationInput::TypeText(content=\"\{a11y_json_escape(step.value)}\"))\n",
          )
        "ime_commit" =>
          sb.write_string(
            "  let _ = dispatcher.input(@engine_core.AutomationInput::ImeCommit(content=\"\{a11y_json_escape(step.value)}\"))\n",
          )
        _ => ()
      }
      sb.write_string("  app.advance()\n")
    }
  }
  sb.write_string("  let final_tree = dispatcher.tree()\n")
  let mut asserted = 0
  for n in tree.nodes {
    if n.test_id.length() > 0 && asserted < 8 {
      sb.write_string(
        "  assert_true(final_tree.find_by_test_id(\"\{a11y_json_escape(n.test_id)}\") is Some(_))\n",
      )
      asserted = asserted + 1
    }
  }
  if asserted == 0 {
    sb.write_string("  assert_true(final_tree.nodes.length() > 0)\n")
  }
  sb.write_string("  scope.dispose()\n")
  sb.write_string("  @ui_protocol.clear_direct_sink()\n")
  sb.write_string("}\n")
  sb.to_string()
}

///|
/// Return the stored `AutomationRefEntry` for a short reference such as `@e1`.
pub fn AutomationSession::get_ref(
  self : AutomationSession,
  ref_id : String,
) -> AutomationRefEntry? {
  self.refs.get(ref_id)
}

///|
/// Return the number of active short references tracked in this session.
pub fn AutomationSession::ref_count(self : AutomationSession) -> Int32 {
  self.refs.length()
}

///|
fn compact_role_name(role : @ui_protocol.A11yRole) -> String {
  match role {
    Window => "window"
    GenericContainer => "container"
    Group => "group"
    Button => "button"
    Text => "text"
    TextInput => "textField"
    MultilineTextInput => "textArea"
    ScrollView => "scrollView"
    List => "list"
    ListItem => "listItem"
    Image => "image"
    Heading => "heading"
    CheckBox => "checkBox"
    Switch => "switch"
    Link => "link"
    Dialog => "dialog"
    Alert => "alert"
    RadioButton => "radio"
    RadioGroup => "radioGroup"
    Slider => "slider"
    ProgressBar => "progressBar"
    Tab => "tab"
    TabList => "tabList"
    ComboBox => "comboBox"
    Menu => "menu"
    MenuItem => "menuItem"
  }
}

///|
fn is_interactive_node(n : A11yNode) -> Bool {
  if n.actions.length() > 0 {
    return true
  }
  match n.role {
    Button
    | TextInput
    | MultilineTextInput
    | CheckBox
    | Switch
    | RadioButton
    | Slider
    | Tab
    | ComboBox
    | MenuItem
    | Link
    | List
    | ScrollView => true
    _ => false
  }
}

///|
fn format_compact_node_body(n : A11yNode) -> String {
  let sb = StringBuilder(capacity=96)
  let is_secret = (n.state_bits & @ui_protocol.A11Y_STATE_SECRET) != 0U
  let is_destructive = (n.state_bits & @ui_protocol.A11Y_STATE_DESTRUCTIVE) !=
    0U
  let can_scroll_y = (n.state_bits & @ui_protocol.A11Y_STATE_CAN_SCROLL_Y) != 0U
  sb.write_string("[\{compact_role_name(n.role)}]")
  if n.label.length() > 0 {
    sb.write_string(" \"\{a11y_json_escape(n.label)}\"")
  }
  if is_secret {
    sb.write_string(" value=\"[redacted]\"")
  } else if n.value.length() > 0 ||
    n.role == @ui_protocol.A11yRole::TextInput ||
    n.role == @ui_protocol.A11yRole::MultilineTextInput {
    sb.write_string(" value=\"\{a11y_json_escape(n.value)}\"")
  }
  if n.description.has_prefix("window=") {
    sb.write_string(" \{n.description}")
  } else if can_scroll_y {
    sb.write_string(" can_scroll_y=true")
  }
  if n.test_id.length() > 0 {
    sb.write_string(" key=\{n.test_id}")
  }
  if is_secret {
    sb.write_string(" [secret]")
  }
  if is_destructive {
    sb.write_string(" [destructive]")
  }
  if n.focused {
    sb.write_string(" [focused]")
  }
  if n.hovered {
    sb.write_string(" [hovered]")
  }
  if n.pressed {
    sb.write_string(" [pressed]")
  }
  if n.expanded {
    sb.write_string(" [expanded]")
  }
  if (n.state_bits & @ui_protocol.A11Y_STATE_CHECKED) != 0U {
    sb.write_string(" [checked]")
  }
  if (n.state_bits & @ui_protocol.A11Y_STATE_SELECTED) != 0U {
    sb.write_string(" [selected]")
  }
  if n.disabled {
    sb.write_string(" [disabled]")
  }
  if n.read_only {
    sb.write_string(" [readonly]")
  }
  sb.to_string()
}

///|
fn AutomationSession::resolve_scope_root(
  self : AutomationSession,
  tree : A11yTreeSnapshot,
  scope : String,
) -> @ui_protocol.NodeId? {
  let trimmed = scope.trim(char_set=" \t").to_owned()
  if trimmed.length() == 0 {
    return None
  }
  if trimmed.has_prefix("@e") {
    match self.refs.get(trimmed) {
      Some(entry) => return Some(entry.node_id)
      None => return None
    }
  }
  let target_key = if trimmed.has_prefix("key=") {
    trimmed[4:].to_owned()
  } else {
    trimmed
  }
  for n in tree.nodes {
    if n.test_id == target_key {
      return Some(n.id)
    }
  }
  for n in tree.nodes {
    if n.label == target_key {
      return Some(n.id)
    }
  }
  None
}

///|
fn AutomationSession::build_compact_lines(
  self : AutomationSession,
  tree : A11yTreeSnapshot,
  interactive_only : Bool,
  scope~ : String? = None,
  max_depth~ : Int32? = None,
) -> Array[CompactSnapshotLine] {
  // 1. Index live nodes and retire unmounted refs into tombstones (never recycled).
  let by_id : Map[UInt32, A11yNode] = Map([])
  let live_keys : Map[(UInt32, UInt32), Bool] = Map([])
  for n in tree.nodes {
    by_id[n.id.value] = n
    live_keys[(n.id.value, n.generation)] = true
  }
  let dead_refs : Array[(String, (UInt32, UInt32))] = []
  self.refs.each(fn(ref_id, entry) {
    let key = (entry.node_id.value, entry.generation)
    if !live_keys.contains(key) {
      dead_refs.push((ref_id, key))
    }
  })
  for pair in dead_refs {
    let (ref_id, key) = pair
    self.refs.remove(ref_id)
    self.node_to_ref.remove(key)
    self.tombstones[ref_id] = true
  }

  // 2. DFS traversal from tree.root_id (or scoped subtree root) with 2-space emitted-ancestor indentation.
  let lines : Array[CompactSnapshotLine] = []
  let visited : Map[UInt32, Bool] = Map([])

  let emit_node = fn(n : A11yNode, depth : Int32) -> Bool {
    let include_node = if interactive_only {
      is_interactive_node(n)
    } else {
      n.role != @ui_protocol.A11yRole::Window &&
      (
        is_interactive_node(n) ||
        n.label.length() > 0 ||
        n.value.length() > 0 ||
        n.test_id.length() > 0
      )
    }
    if !include_node {
      return false
    }
    let key = (n.id.value, n.generation)
    let ref_id = match self.node_to_ref.get(key) {
      Some(existing) => existing
      None => {
        let allocated = "@e\{self.next_ref_seq}"
        self.next_ref_seq = self.next_ref_seq + 1
        self.node_to_ref[key] = allocated
        allocated
      }
    }
    let body = format_compact_node_body(n)
    let indent = if depth > 0 {
      let sb = StringBuilder(capacity=depth * 2)
      for _ in 0..<depth {
        sb.write_string("  ")
      }
      sb.to_string()
    } else {
      ""
    }
    let rendered = "\{indent}\{ref_id} \{body}"
    self.refs[ref_id] = {
      ref_id,
      node_id: n.id,
      generation: n.generation,
      test_id: n.test_id,
      role: compact_role_name(n.role),
      label: n.label,
    }
    lines.push({
      ref_id,
      node_id: n.id.value,
      generation: n.generation,
      test_id: n.test_id,
      signature: body,
      rendered,
    })
    true
  }

  fn visit(id : @ui_protocol.NodeId, depth : Int32) -> Unit {
    if visited.contains(id.value) {
      return
    }
    if max_depth is Some(limit) && limit >= 0 && depth > limit {
      return
    }
    visited[id.value] = true
    match by_id.get(id.value) {
      None => ()
      Some(n) => {
        let emitted = emit_node(n, depth)
        let child_depth = if emitted { depth + 1 } else { depth }
        if max_depth is Some(limit) && limit >= 0 && child_depth > limit {
          return
        }
        for cid in n.children {
          visit(cid, child_depth)
        }
      }
    }
  }

  match scope {
    Some(scope_str) if scope_str.trim(char_set=" \t").length() > 0 =>
      match self.resolve_scope_root(tree, scope_str) {
        Some(scope_root) =>
          if by_id.contains(scope_root.value) {
            visit(scope_root, 0)
          }
        None => ()
      }
    _ => {
      if by_id.contains(tree.root_id.value) {
        visit(tree.root_id, 0)
      }
      for n in tree.nodes {
        if !visited.contains(n.id.value) {
          visit(n.id, 0)
        }
      }
    }
  }
  lines
}

///|
/// Generate a compact single-line-per-element snapshot (`@e1 [button] "Add" key=todo-add`),
/// preserving monotonic `@eN` bindings for live nodes and updating the baseline snapshot.
/// Optional `scope` (`@eN`, `key=<test_id>`, or `<test_id>`) prunes output to a single subtree,
/// and `max_depth` caps hierarchy depth for high-density views.
/// Active native overlays registered via `register_external_snapshot_provider` (e.g. `platform_shell`
/// modal file dialogs and trays) are surfaced at the top so agents never hit native blind spots.
pub fn AutomationSession::snapshot(
  self : AutomationSession,
  tree : A11yTreeSnapshot,
  interactive_only~ : Bool = true,
  scope~ : String? = None,
  max_depth~ : Int32? = None,
) -> String {
  let ext_lines = collect_external_snapshot_lines()
  let lines = self.build_compact_lines(
    tree,
    interactive_only,
    scope~,
    max_depth~,
  )
  if scope is None && max_depth is None {
    self.last_lines = lines
  }
  if lines.length() == 0 && ext_lines.length() == 0 {
    return match scope {
      Some(s) if s.length() > 0 => "(no matching elements in scope '\{s}')"
      _ => "(no matching elements)"
    }
  }
  let sb = StringBuilder(capacity=(ext_lines.length() + lines.length()) * 48)
  let mut wrote = false
  for ext in ext_lines {
    if scope is None || ext.has_prefix("@modal") {
      if wrote {
        sb.write_char('\n')
      }
      sb.write_string(ext)
      wrote = true
    }
  }
  for i in 0..<lines.length() {
    if wrote {
      sb.write_char('\n')
    }
    sb.write_string(lines[i].rendered)
    wrote = true
  }
  sb.to_string()
}

///|
fn compact_identity_key(line : CompactSnapshotLine) -> String {
  if line.test_id.length() > 0 {
    "k:\{line.test_id}"
  } else {
    "n:\{line.node_id}:\{line.generation}"
  }
}

///|
/// Compute a compact semantic diff (`-` removed, `/` changed, `+` added, `=` unchanged context)
/// between the session's previous snapshot and `tree`, then advance the session baseline to `tree`.
pub fn AutomationSession::diff_with_current(
  self : AutomationSession,
  tree : A11yTreeSnapshot,
  interactive_only~ : Bool = true,
) -> String {
  let prev = self.last_lines
  let next = self.build_compact_lines(tree, interactive_only)
  self.last_lines = next
  if prev.length() == 0 {
    let sb = StringBuilder(capacity=next.length() * 48)
    for i in 0..<next.length() {
      if i > 0 {
        sb.write_char('\n')
      }
      sb.write_string("+ \{next[i].rendered}")
    }
    if next.length() == 0 {
      return "(no changes)"
    }
    return sb.to_string()
  }
  let prev_by_key : Map[String, CompactSnapshotLine] = Map([])
  for line in prev {
    prev_by_key[compact_identity_key(line)] = line
  }
  let next_by_key : Map[String, CompactSnapshotLine] = Map([])
  for line in next {
    next_by_key[compact_identity_key(line)] = line
  }
  let out : Array[String] = []
  let mut has_delta = false
  for line in prev {
    let k = compact_identity_key(line)
    if !next_by_key.contains(k) {
      out.push("- \{line.rendered}")
      has_delta = true
    }
  }
  for line in next {
    let k = compact_identity_key(line)
    match prev_by_key.get(k) {
      None => {
        out.push("+ \{line.rendered}")
        has_delta = true
      }
      Some(old_line) =>
        if old_line.signature != line.signature {
          out.push("/ \{line.rendered}")
          has_delta = true
        } else {
          out.push("= \{line.rendered}")
        }
    }
  }
  if !has_delta {
    return "(no changes)"
  }
  let sb = StringBuilder(capacity=out.length() * 48)
  for i in 0..<out.length() {
    if i > 0 {
      sb.write_char('\n')
    }
    sb.write_string(out[i])
  }
  sb.to_string()
}

///|
/// Resolve a session short reference (`@e1`, `@e2`, ...) against the live `NodeArena`,
/// rejecting tombstoned or stale references whose node disappeared, changed generation, or changed `test_id`.
pub fn AutomationSession::resolve_ref(
  self : AutomationSession,
  arena : NodeArena,
  ref_id : String,
) -> Result[@ui_protocol.NodeId, String] {
  if self.tombstones.contains(ref_id) {
    return Err(
      "STALE_REF: reference '\{ref_id}' was unmounted; re-check latest snapshot/diff",
    )
  }
  match self.refs.get(ref_id) {
    None =>
      Err(
        "STALE_REF: unknown reference '\{ref_id}'; run snapshot to refresh element references",
      )
    Some(entry) =>
      match arena.slot_of(entry.node_id) {
        None =>
          Err(
            "STALE_REF: reference '\{ref_id}' (node #\{entry.node_id.value}) no longer exists",
          )
        Some(slot) =>
          if arena.generations[slot] != entry.generation {
            Err(
              "STALE_REF: reference '\{ref_id}' generation mismatch (expected \{entry.generation}, got \{arena.generations[slot]})",
            )
          } else if entry.test_id.length() > 0 &&
            arena.test_id[slot] != entry.test_id {
            Err(
              "STALE_REF: reference '\{ref_id}' key mismatch (expected '\{entry.test_id}', got '\{arena.test_id[slot]}')",
            )
          } else {
            Ok(entry.node_id)
          }
      }
  }
}

///|
/// Serialize this session (`instance_key`, monotonic sequence, tombstones, `@eN` refs, and baseline lines) to JSON
/// for cross-invocation persistence under `.unmbt/kaguya/sessions/`.
pub fn AutomationSession::to_json_string(self : AutomationSession) -> String {
  let refs_arr : Array[Json] = []
  self.refs.each(fn(_k, entry) {
    let obj : Map[String, Json] = Map([])
    obj["ref_id"] = Json::string(entry.ref_id)
    obj["node_id"] = Json::number(entry.node_id.value.to_double())
    obj["generation"] = Json::number(entry.generation.to_double())
    obj["test_id"] = Json::string(entry.test_id)
    obj["role"] = Json::string(entry.role)
    obj["label"] = Json::string(entry.label)
    refs_arr.push(Json::object(obj))
  })
  let tombstones_arr : Array[Json] = []
  self.tombstones.each(fn(k, _) { tombstones_arr.push(Json::string(k)) })
  let lines_arr : Array[Json] = []
  for line in self.last_lines {
    let obj : Map[String, Json] = Map([])
    obj["ref_id"] = Json::string(line.ref_id)
    obj["node_id"] = Json::number(line.node_id.to_double())
    obj["generation"] = Json::number(line.generation.to_double())
    obj["test_id"] = Json::string(line.test_id)
    obj["signature"] = Json::string(line.signature)
    obj["rendered"] = Json::string(line.rendered)
    lines_arr.push(Json::object(obj))
  }
  let root : Map[String, Json] = Map([])
  root["instance_key"] = Json::string(self.instance_key)
  root["next_ref_seq"] = Json::number(self.next_ref_seq.to_double())
  root["tombstones"] = Json::array(tombstones_arr)
  root["refs"] = Json::array(refs_arr)
  root["last_lines"] = Json::array(lines_arr)
  Json::object(root).stringify()
}

///|
fn json_get_string(obj : Map[String, Json], key : String) -> String? {
  match obj.get(key) {
    Some(Json::String(s)) => Some(s)
    _ => None
  }
}

///|
fn json_get_double(obj : Map[String, Json], key : String) -> Double? {
  match obj.get(key) {
    Some(Json::Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
fn json_get_bool(obj : Map[String, Json], key : String) -> Bool? {
  match obj.get(key) {
    Some(Json::True) => Some(true)
    Some(Json::False) => Some(false)
    _ => None
  }
}

///|
/// Deserialize a persisted `AutomationSession` from JSON.
pub fn AutomationSession::from_json_string(raw : String) -> AutomationSession? {
  let parsed = @json.parse(raw) catch { _ => return None }
  match parsed {
    Json::Object(root) => {
      let instance_key = match json_get_string(root, "instance_key") {
        Some(s) => s
        None => ""
      }
      let session = AutomationSession::new(instance_key~)
      let mut max_seq = 0
      if root.get("tombstones") is Some(Json::Array(arr)) {
        for item in arr {
          if item is Json::String(s) && s.length() > 0 {
            session.tombstones[s] = true
          }
        }
      }
      if root.get("refs") is Some(Json::Array(arr)) {
        for item in arr {
          if item is Json::Object(o) {
            let ref_id = json_get_string(o, "ref_id").unwrap_or("")
            let nid = json_get_double(o, "node_id")
              .unwrap_or(0.0)
              .to_int()
              .reinterpret_as_uint()
            let gen = json_get_double(o, "generation")
              .unwrap_or(0.0)
              .to_int()
              .reinterpret_as_uint()
            let test_id = json_get_string(o, "test_id").unwrap_or("")
            let role = json_get_string(o, "role").unwrap_or("")
            let label = json_get_string(o, "label").unwrap_or("")
            if ref_id.length() > 0 {
              session.refs[ref_id] = {
                ref_id,
                node_id: @ui_protocol.NodeId::new(nid),
                generation: gen,
                test_id,
                role,
                label,
              }
              session.node_to_ref[(nid, gen)] = ref_id
              if ref_id.has_prefix("@e") {
                let mut acc = 0
                for idx in 2..<ref_id.length() {
                  let ch = ref_id[idx].to_int()
                  if ch >= 48 && ch <= 57 {
                    acc = acc * 10 + (ch - 48)
                  }
                }
                if acc > max_seq {
                  max_seq = acc
                }
              }
            }
          }
        }
      }
      let stored_seq = json_get_double(root, "next_ref_seq")
        .unwrap_or(0.0)
        .to_int()
      session.next_ref_seq = if stored_seq > max_seq {
        stored_seq
      } else {
        max_seq + 1
      }
      if root.get("last_lines") is Some(Json::Array(arr)) {
        for item in arr {
          if item is Json::Object(o) {
            let ref_id = json_get_string(o, "ref_id").unwrap_or("")
            let nid = json_get_double(o, "node_id")
              .unwrap_or(0.0)
              .to_int()
              .reinterpret_as_uint()
            let gen = json_get_double(o, "generation")
              .unwrap_or(0.0)
              .to_int()
              .reinterpret_as_uint()
            let test_id = json_get_string(o, "test_id").unwrap_or("")
            let signature = json_get_string(o, "signature").unwrap_or("")
            let rendered = json_get_string(o, "rendered").unwrap_or("")
            if rendered.length() > 0 {
              session.last_lines.push({
                ref_id,
                node_id: nid,
                generation: gen,
                test_id,
                signature,
                rendered,
              })
            }
          }
        }
      }
      Some(session)
    }
    _ => None
  }
}

///|
/// Unified automation executor shared by Headless batch CLI (`--tree`/`--snap`/`--strip`/`--script`),
/// Dev online JSONL IPC (`kaguya ctl`), and optional Release `packages/ui_mcp` Tier 2 UI Tools.
pub struct AutomationDispatcher {
  app : HeadlessApp
}

///|
/// Create an `AutomationDispatcher` bound to an existing `HeadlessApp`.
pub fn AutomationDispatcher::new(app : HeadlessApp) -> AutomationDispatcher {
  { app, }
}

///|
/// Access the underlying `HeadlessApp`.
pub fn AutomationDispatcher::app(self : AutomationDispatcher) -> HeadlessApp {
  self.app
}

///|
/// Build the current semantic accessibility/automation tree snapshot.
pub fn AutomationDispatcher::tree(
  self : AutomationDispatcher,
) -> A11yTreeSnapshot {
  self.app.a11y_tree()
}

///|
/// Capture the current frame into an RGBA8 `Framebuffer` with minimized-window offscreen fallback.
pub fn AutomationDispatcher::capture_framebuffer(
  self : AutomationDispatcher,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> Framebuffer {
  self.app.capture_offscreen_framebuffer(bg~)
}

///|
/// Capture the current frame as deterministic PNG bytes with minimized-window offscreen fallback.
pub fn AutomationDispatcher::capture_png_bytes(
  self : AutomationDispatcher,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> Bytes {
  self.app.capture_offscreen_png_bytes(bg~)
}

///|
fn AutomationDispatcher::resolve_target(
  self : AutomationDispatcher,
  target : AutomationTarget,
  session : AutomationSession?,
) -> Result[@ui_protocol.NodeId, (String, String)] {
  match target {
    AutomationTarget::NodeId(id) =>
      match self.app.arena().slot_of(id) {
        Some(_) => Ok(id)
        None => Err(("NOT_FOUND", "node #\{id.value} not found"))
      }
    AutomationTarget::TestId(tid) =>
      match self.app.arena().node_id_by_test_id(tid) {
        Some(id) => Ok(id)
        None => Err(("NOT_FOUND", "test_id '\{tid}' not found"))
      }
    AutomationTarget::Label(label) => {
      let tree = self.app.a11y_tree()
      match tree.find_by_label(label) {
        Some(n) => Ok(n.id)
        None => Err(("NOT_FOUND", "node with label '\{label}' not found"))
      }
    }
    AutomationTarget::Ref(ref_id) =>
      match session {
        None =>
          Err(
            (
              "NO_SESSION",
              "reference '\{ref_id}' requires an active AutomationSession",
            ),
          )
        Some(sess) =>
          match sess.resolve_ref(self.app.arena(), ref_id) {
            Ok(id) => Ok(id)
            Err(msg) => Err(("STALE_REF", msg))
          }
      }
  }
}

///|
fn format_target_for_record(target : AutomationTarget) -> String {
  match target {
    AutomationTarget::Ref(r) => r
    AutomationTarget::TestId(t) => t
    AutomationTarget::Label(l) => l
    AutomationTarget::NodeId(id) => "#\{id.value}"
  }
}

///|
fn format_action_for_record(action : AutomationAct) -> (String, String) {
  match action {
    AutomationAct::Press => ("press", "")
    AutomationAct::Focus => ("focus", "")
    AutomationAct::Blur => ("blur", "")
    AutomationAct::SetValue(value~) => ("set_value", value)
    AutomationAct::InsertText(text~) => ("insert_text", text)
    AutomationAct::SelectText(..) => ("select_text", "")
    AutomationAct::ScrollIntoView => ("scroll_into_view", "")
    AutomationAct::ScrollUp => ("scroll_up", "")
    AutomationAct::ScrollDown => ("scroll_down", "")
    AutomationAct::ScrollToIndex(index~) => ("scroll_to_index", "\{index}")
    AutomationAct::ScrollPage(down~) =>
      ("scroll_page", if down { "down" } else { "up" })
    AutomationAct::QueryList(query~) => ("query_list", query)
    AutomationAct::Expand => ("expand", "")
    AutomationAct::Collapse => ("collapse", "")
  }
}

///|
/// Execute a high-level semantic action (`act`) on a resolved target node.
/// Enforces two-phase confirmation (`CONFIRM_REQUIRED` + one-time `confirm_token`) on
/// nodes marked `A11Y_STATE_DESTRUCTIVE` (`destructive=true`).
pub fn AutomationDispatcher::act(
  self : AutomationDispatcher,
  target : AutomationTarget,
  action : AutomationAct,
  session~ : AutomationSession? = None,
  confirm_token~ : String? = None,
) -> AutomationActionResult {
  let id = match self.resolve_target(target, session) {
    Ok(v) => v
    Err((code, message)) =>
      return {
        ok: false,
        code,
        message,
        target_id: None,
        confirm_token: None,
        matched_indices: [],
      }
  }
  let slot = match self.app.arena().slot_of(id) {
    Some(s) => s
    None =>
      return {
        ok: false,
        code: "NOT_FOUND",
        message: "node #\{id.value} not found",
        target_id: None,
        confirm_token: None,
        matched_indices: [],
      }
  }

  // Two-phase destructive confirmation guard (ADR-012)
  let state_bits = self.app.arena().slot_a11y_state_bits(slot)
  let is_destructive = (state_bits & @ui_protocol.A11Y_STATE_DESTRUCTIVE) != 0U
  if is_destructive && action is AutomationAct::Press {
    let gen = self.app.arena().generations[slot]
    let now_ms = self.app.virtual_time_ms()
    let label = match self.app.arena().a11y_props.get(slot) {
      Some(p) => p.label.unwrap_or("node #\{id.value}")
      None => "node #\{id.value}"
    }
    let mut confirmed = false
    if confirm_token is Some(tok) && tok.length() > 0 {
      if session is Some(sess) {
        if sess.pending_confirmations.get(tok) is Some(entry) {
          if entry.node_id == id &&
            entry.generation == gen &&
            now_ms <= entry.expires_at_ms {
            sess.pending_confirmations.remove(tok)
            self.app.arena().confirmation_highlight_slot = -1
            self.app.arena().mark_dirty(slot, DIRTY_PAINT)
            confirmed = true
          }
        }
      }
    }
    if !confirmed {
      self.app.arena().confirmation_highlight_slot = slot
      self.app.arena().mark_dirty(slot, DIRTY_PAINT)
      let tok = match session {
        Some(sess) => {
          let seq = sess.next_confirm_seq
          sess.next_confirm_seq = seq + 1
          let generated = "kgy-confirm-\{id.value}-\{gen}-\{seq}"
          sess.pending_confirmations[generated] = {
            token: generated,
            node_id: id,
            generation: gen,
            label,
            impact: "Irreversible press on destructive control '\{label}'",
            expires_at_ms: now_ms + 30000.0,
            approved: false,
          }
          generated
        }
        None => "kgy-confirm-\{id.value}-\{gen}"
      }
      return {
        ok: false,
        code: "CONFIRM_REQUIRED",
        message: "Destructive action on '\{label}' requires two-phase confirmation; re-invoke with confirm_token='\{tok}' after user approval",
        target_id: Some(id),
        confirm_token: Some(tok),
        matched_indices: [],
      }
    }
  }

  // Offscreen data-layer query + reveal_and_focus for virtual_list
  if action is AutomationAct::QueryList(query~) {
    match @ui_protocol.dispatch_list_query(id, query) {
      Some(matches) => {
        if matches.length() > 0 {
          let _ = self.app.dispatch_a11y_action(
            id,
            @ui_protocol.A11yAction::ScrollToIndex(index=matches[0]),
          )
          self.app.arena().set_focus(id)
        }
        return {
          ok: true,
          code: "OK",
          message: if matches.length() > 0 {
            "matched \{matches.length()} indices; revealed index \{matches[0]}"
          } else {
            "no items matched query '\{query}'"
          },
          target_id: Some(id),
          confirm_token: None,
          matched_indices: matches,
        }
      }
      None =>
        return {
          ok: false,
          code: "ACTION_REJECTED",
          message: "node #\{id.value} has no registered virtual_list on_agent_query handler",
          target_id: Some(id),
          confirm_token: None,
          matched_indices: [],
        }
    }
  }

  let a11y_action = match action {
    AutomationAct::Press => @ui_protocol.A11yAction::Click
    AutomationAct::Focus => @ui_protocol.A11yAction::Focus
    AutomationAct::Blur => @ui_protocol.A11yAction::Blur
    AutomationAct::SetValue(value~) => @ui_protocol.A11yAction::SetValue(value~)
    AutomationAct::InsertText(text~) =>
      @ui_protocol.A11yAction::InsertText(text~)
    AutomationAct::SelectText(anchor~, focus~) =>
      @ui_protocol.A11yAction::SetTextSelection(anchor~, focus~)
    AutomationAct::ScrollIntoView => @ui_protocol.A11yAction::ScrollIntoView
    AutomationAct::ScrollUp => @ui_protocol.A11yAction::ScrollUp
    AutomationAct::ScrollDown => @ui_protocol.A11yAction::ScrollDown
    AutomationAct::ScrollToIndex(index~) =>
      @ui_protocol.A11yAction::ScrollToIndex(index~)
    AutomationAct::ScrollPage(down~) =>
      @ui_protocol.A11yAction::ScrollPage(down~)
    AutomationAct::QueryList(..) => @ui_protocol.A11yAction::Focus
    AutomationAct::Expand => @ui_protocol.A11yAction::Expand
    AutomationAct::Collapse => @ui_protocol.A11yAction::Collapse
  }
  let dispatched = self.app.dispatch_a11y_action(id, a11y_action)
  if dispatched {
    if session is Some(sess) {
      let (aname, aval) = format_action_for_record(action)
      sess.record_step({
        op: "act",
        target: format_target_for_record(target),
        action: aname,
        value: aval,
        x: 0.0,
        y: 0.0,
      })
    }
    {
      ok: true,
      code: "OK",
      message: "action dispatched",
      target_id: Some(id),
      confirm_token: None,
      matched_indices: [],
    }
  } else {
    {
      ok: false,
      code: "ACTION_REJECTED",
      message: "action rejected for node #\{id.value} (disabled, read-only, or unsupported)",
      target_id: Some(id),
      confirm_token: None,
      matched_indices: [],
    }
  }
}

///|
/// Execute a semantic action and deterministically settle the engine, returning both the action result
/// and a Post-Settle receipt containing the semantic diff, Live Region announcements, and `pending_tasks`.
pub fn AutomationDispatcher::act_and_settle(
  self : AutomationDispatcher,
  target : AutomationTarget,
  action : AutomationAct,
  session~ : AutomationSession,
  confirm_token~ : String? = None,
  interactive_only~ : Bool = true,
  max_frames~ : Int32 = 240,
  step_ms~ : Double = 8.333,
) -> (AutomationActionResult, AutomationSettleReceipt?) {
  // Baseline live-region snapshot before executing action
  let _ = self.app.a11y_flush_update()
  let res = self.act(target, action, session=Some(session), confirm_token~)
  if !res.ok {
    return (res, None)
  }
  let idle = self.idle(max_frames~, step_ms~)
  let update = self.app.a11y_flush_update()
  let diff = session.diff_with_current(self.tree(), interactive_only~)
  let receipt : AutomationSettleReceipt = {
    settled: idle.settled,
    frames: idle.frames,
    elapsed_ms: idle.elapsed_ms,
    diff,
    live_announcements: update.live_announcements,
    pending_tasks: self.app.pending_tasks(),
  }
  (res, Some(receipt))
}

///|
/// Execute a low-level raw input event (`input`) through the engine's exact hit-testing and event pipeline.
pub fn AutomationDispatcher::input(
  self : AutomationDispatcher,
  evt : AutomationInput,
) -> AutomationActionResult {
  match evt {
    AutomationInput::PointerMove(x~, y~) => {
      let _ = self.app.pointer_move(x, y)
      {
        ok: true,
        code: "OK",
        message: "pointer_move",
        target_id: None,
        confirm_token: None,
        matched_indices: [],
      }
    }
    AutomationInput::PointerDown(x~, y~, button~) => {
      let _ = self.app.pointer_down(x, y, button~)
      {
        ok: true,
        code: "OK",
        message: "pointer_down",
        target_id: None,
        confirm_token: None,
        matched_indices: [],
      }
    }
    AutomationInput::PointerUp(x~, y~, button~) => {
      let _ = self.app.pointer_up(x, y, button~)
      {
        ok: true,
        code: "OK",
        message: "pointer_up",
        target_id: None,
        confirm_token: None,
        matched_indices: [],
      }
    }
    AutomationInput::Click(x~, y~) => {
      let hit = self.app.click(x, y)
      {
        ok: true,
        code: "OK",
        message: if hit {
          "click dispatched"
        } else {
          "click missed interactive handler"
        },
        target_id: self.app.arena().focused_node_id(),
        confirm_token: None,
        matched_indices: [],
      }
    }
    AutomationInput::Scroll(x~, y~, dx~, dy~) => {
      let ok = self.app.scroll(x, y, dx, dy)
      {
        ok,
        code: if ok {
          "OK"
        } else {
          "NO_SCROLL_TARGET"
        },
        message: if ok {
          "scroll dispatched"
        } else {
          "no scroll container at point"
        },
        target_id: None,
        confirm_token: None,
        matched_indices: [],
      }
    }
    AutomationInput::KeyDown(key_code~, modifiers~, repeat~) => {
      let ok = self.app.press_key(key_code, modifiers~, repeat~)
      {
        ok,
        code: if ok {
          "OK"
        } else {
          "NO_FOCUSED_HANDLER"
        },
        message: if ok {
          "key_down dispatched"
        } else {
          "no focused key handler"
        },
        target_id: self.app.arena().focused_node_id(),
        confirm_token: None,
        matched_indices: [],
      }
    }
    AutomationInput::TypeText(content~) => {
      let ok = self.app.type_text(content)
      {
        ok,
        code: if ok {
          "OK"
        } else {
          "NO_FOCUSED_HANDLER"
        },
        message: if ok {
          "type_text dispatched"
        } else {
          "no focused text handler"
        },
        target_id: self.app.arena().focused_node_id(),
        confirm_token: None,
        matched_indices: [],
      }
    }
    AutomationInput::ImePreedit(preedit~, cursor_start~, cursor_end~) => {
      let comp = self.app.ime_preedit(preedit, cursor_start~, cursor_end~)
      match comp {
        Some(c) =>
          {
            ok: true,
            code: "OK",
            message: "ime_preedit updated",
            target_id: Some(c.node_id),
            confirm_token: None,
            matched_indices: [],
          }
        None =>
          {
            ok: false,
            code: "NO_FOCUS",
            message: "no focused node for ime_preedit",
            target_id: None,
            confirm_token: None,
            matched_indices: [],
          }
      }
    }
    AutomationInput::ImeCommit(content~) => {
      let ok = self.app.ime_commit(content)
      {
        ok,
        code: if ok {
          "OK"
        } else {
          "NO_FOCUSED_HANDLER"
        },
        message: if ok {
          "ime_commit dispatched"
        } else {
          "no focused ime/text handler"
        },
        target_id: self.app.arena().focused_node_id(),
        confirm_token: None,
        matched_indices: [],
      }
    }
    AutomationInput::ImeCancel => {
      self.app.ime_cancel()
      {
        ok: true,
        code: "OK",
        message: "ime_cancel",
        target_id: None,
        confirm_token: None,
        matched_indices: [],
      }
    }
    AutomationInput::FocusNext => {
      let tid = self.app.focus_next()
      {
        ok: tid is Some(_),
        code: "OK",
        message: "focus_next",
        target_id: tid,
        confirm_token: None,
        matched_indices: [],
      }
    }
    AutomationInput::FocusPrev => {
      let tid = self.app.focus_prev()
      {
        ok: tid is Some(_),
        code: "OK",
        message: "focus_prev",
        target_id: tid,
        confirm_token: None,
        matched_indices: [],
      }
    }
  }
}

///|
/// Wait deterministically until the engine reaches idle (zero active animations, zero dirty bits,
/// zero pending retired nodes) or `max_frames` is exhausted.
pub fn AutomationDispatcher::idle(
  self : AutomationDispatcher,
  max_frames~ : Int32 = 240,
  step_ms~ : Double = 8.333,
) -> AutomationIdleResult {
  let start_ms = self.app.virtual_time_ms()
  let frames = self.app.settle(max_frames~, step_ms~)
  let elapsed_ms = self.app.virtual_time_ms() - start_ms
  {
    settled: self.app.is_idle(),
    frames,
    elapsed_ms,
    active_animations: self.app.active_animation_count(),
  }
}

///|
/// Horizontally stitch multiple `Framebuffer` keyframes into a single strip image
/// with a subtle separator gutter (`gap` pixels) for multimodal animation inspection (`--strip`).
pub fn stitch_horizontal_strip(
  frames : Array[Framebuffer],
  gap~ : Int32 = 8,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0x1E293BU),
) -> Framebuffer {
  if frames.length() == 0 {
    return Framebuffer::new(1, 1, bg~)
  }
  let safe_gap = if gap < 0 { 0 } else { gap }
  let mut total_w = 0
  let mut max_h = 1
  for i in 0..<frames.length() {
    if i > 0 {
      total_w = total_w + safe_gap
    }
    total_w = total_w + frames[i].width()
    if frames[i].height() > max_h {
      max_h = frames[i].height()
    }
  }
  let out = Framebuffer::new(total_w, max_h, bg~)
  let dst = out.raw_pixels()
  let mut offset_x = 0
  for i in 0..<frames.length() {
    let f = frames[i]
    let fw = f.width()
    let fh = f.height()
    let src = f.raw_pixels()
    for y in 0..<fh {
      let src_row = y * fw * 4
      let dst_row = (y * total_w + offset_x) * 4
      let row_bytes = fw * 4
      for b in 0..<row_bytes {
        dst[dst_row + b] = src[src_row + b]
      }
    }
    offset_x = offset_x + fw + safe_gap
  }
  out
}

///|
/// Step the virtual clock across `step_deltas_ms` (e.g. `[0.0, 32.0, 64.0, 128.0]`),
/// capturing each keyframe offscreen and stitching them into a single horizontal strip.
pub fn AutomationDispatcher::render_keyframe_strip(
  self : AutomationDispatcher,
  step_deltas_ms : Array[Double],
  gap~ : Int32 = 8,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
  gutter_bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0x1E293BU),
) -> Framebuffer {
  let deltas = if step_deltas_ms.length() == 0 { [0.0] } else { step_deltas_ms }
  let frames : Array[Framebuffer] = []
  for delta in deltas {
    if delta > 0.0 {
      self.app.advance(ms=delta)
    }
    frames.push(self.capture_framebuffer(bg~))
  }
  stitch_horizontal_strip(frames, gap~, bg=gutter_bg)
}

///|
/// Capture a deterministic animation keyframe strip encoded directly as PNG bytes.
pub fn AutomationDispatcher::render_keyframe_strip_png(
  self : AutomationDispatcher,
  step_deltas_ms : Array[Double],
  gap~ : Int32 = 8,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
  gutter_bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0x1E293BU),
) -> Bytes {
  encode_png(self.render_keyframe_strip(step_deltas_ms, gap~, bg~, gutter_bg~))
}

///|
/// Deterministic report returned by `AutomationDispatcher::run_script_json`.
pub struct ScriptRunReport {
  ok : Bool
  steps_executed : Int32
  assertions_passed : Int32
  failures : Array[String]
  trees : Array[String]
  snapshots : Array[String]
  png_outputs : Map[String, Bytes]
}

///|
fn parse_target_from_json(val : Json) -> AutomationTarget? {
  match val {
    Json::String(s) =>
      if s.has_prefix("@e") {
        Some(AutomationTarget::Ref(s))
      } else if s.has_prefix("key=") {
        let rest = s[4:].to_owned()
        Some(AutomationTarget::TestId(rest))
      } else {
        Some(AutomationTarget::TestId(s))
      }
    Json::Number(n, ..) =>
      Some(
        AutomationTarget::NodeId(
          @ui_protocol.NodeId::new(n.to_int().reinterpret_as_uint()),
        ),
      )
    Json::Object(o) =>
      if json_get_string(o, "ref") is Some(r) {
        Some(AutomationTarget::Ref(r))
      } else if json_get_string(o, "test_id") is Some(tid) {
        Some(AutomationTarget::TestId(tid))
      } else if json_get_string(o, "testId") is Some(tid) {
        Some(AutomationTarget::TestId(tid))
      } else if json_get_string(o, "label") is Some(lbl) {
        Some(AutomationTarget::Label(lbl))
      } else if json_get_double(o, "node_id") is Some(nid) {
        Some(
          AutomationTarget::NodeId(
            @ui_protocol.NodeId::new(nid.to_int().reinterpret_as_uint()),
          ),
        )
      } else if json_get_double(o, "nodeId") is Some(nid) {
        Some(
          AutomationTarget::NodeId(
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
fn parse_action_from_obj(o : Map[String, Json]) -> AutomationAct? {
  let name = match json_get_string(o, "action") {
    Some(s) => s
    None => return None
  }
  match name {
    "press" | "click" => Some(AutomationAct::Press)
    "focus" => Some(AutomationAct::Focus)
    "blur" => Some(AutomationAct::Blur)
    "set_value" | "setValue" =>
      Some(
        AutomationAct::SetValue(value=json_get_string(o, "value").unwrap_or("")),
      )
    "insert_text" | "insertText" =>
      Some(
        AutomationAct::InsertText(
          text=json_get_string(o, "text").unwrap_or(
            json_get_string(o, "value").unwrap_or(""),
          ),
        ),
      )
    "select_text" | "selectText" => {
      let anchor = json_get_double(o, "anchor").unwrap_or(0.0).to_int()
      let focus = json_get_double(o, "focus").unwrap_or(0.0).to_int()
      Some(AutomationAct::SelectText(anchor~, focus~))
    }
    "scroll_into_view" | "scrollIntoView" => Some(AutomationAct::ScrollIntoView)
    "scroll_up" | "scrollUp" => Some(AutomationAct::ScrollUp)
    "scroll_down" | "scrollDown" => Some(AutomationAct::ScrollDown)
    "scroll_to_index" | "scrollToIndex" =>
      Some(
        AutomationAct::ScrollToIndex(
          index=json_get_double(o, "index").unwrap_or(0.0).to_int(),
        ),
      )
    "scroll_page" | "scrollPage" => {
      let dir = json_get_string(o, "direction").unwrap_or("down")
      Some(AutomationAct::ScrollPage(down=dir != "up"))
    }
    "query_list" | "queryList" =>
      Some(
        AutomationAct::QueryList(
          query=json_get_string(o, "query").unwrap_or(""),
        ),
      )
    "expand" => Some(AutomationAct::Expand)
    "collapse" => Some(AutomationAct::Collapse)
    _ => None
  }
}

///|
fn parse_input_from_obj(o : Map[String, Json]) -> AutomationInput? {
  let kind = match json_get_string(o, "kind") {
    Some(s) => s
    None => return None
  }
  let fx = Float::from_double(json_get_double(o, "x").unwrap_or(0.0))
  let fy = Float::from_double(json_get_double(o, "y").unwrap_or(0.0))
  match kind {
    "pointer_move" | "pointerMove" =>
      Some(AutomationInput::PointerMove(x=fx, y=fy))
    "pointer_down" | "pointerDown" => {
      let btn = json_get_double(o, "button").unwrap_or(0.0).to_int().to_byte()
      Some(AutomationInput::PointerDown(x=fx, y=fy, button=btn))
    }
    "pointer_up" | "pointerUp" => {
      let btn = json_get_double(o, "button").unwrap_or(0.0).to_int().to_byte()
      Some(AutomationInput::PointerUp(x=fx, y=fy, button=btn))
    }
    "click" => Some(AutomationInput::Click(x=fx, y=fy))
    "scroll" => {
      let dx = Float::from_double(json_get_double(o, "dx").unwrap_or(0.0))
      let dy = Float::from_double(json_get_double(o, "dy").unwrap_or(0.0))
      Some(AutomationInput::Scroll(x=fx, y=fy, dx~, dy~))
    }
    "key_down" | "keyDown" => {
      let code = json_get_double(o, "key_code")
        .unwrap_or(json_get_double(o, "keyCode").unwrap_or(0.0))
        .to_int()
        .reinterpret_as_uint()
      let mods = json_get_double(o, "modifiers")
        .unwrap_or(0.0)
        .to_int()
        .to_byte()
      let rep = json_get_bool(o, "repeat").unwrap_or(false)
      Some(AutomationInput::KeyDown(key_code=code, modifiers=mods, repeat=rep))
    }
    "type_text" | "typeText" =>
      Some(
        AutomationInput::TypeText(
          content=json_get_string(o, "text").unwrap_or(
            json_get_string(o, "content").unwrap_or(""),
          ),
        ),
      )
    "ime_preedit" | "imePreedit" => {
      let preedit = json_get_string(o, "preedit").unwrap_or("")
      let cs = json_get_double(o, "cursor_start").unwrap_or(0.0).to_int()
      let ce = json_get_double(o, "cursor_end").unwrap_or(0.0).to_int()
      Some(
        AutomationInput::ImePreedit(preedit~, cursor_start=cs, cursor_end=ce),
      )
    }
    "ime_commit" | "imeCommit" =>
      Some(
        AutomationInput::ImeCommit(
          content=json_get_string(o, "text").unwrap_or(
            json_get_string(o, "content").unwrap_or(""),
          ),
        ),
      )
    "ime_cancel" | "imeCancel" => Some(AutomationInput::ImeCancel)
    "focus_next" | "focusNext" => Some(AutomationInput::FocusNext)
    "focus_prev" | "focusPrev" => Some(AutomationInput::FocusPrev)
    _ => None
  }
}

///|
/// Execute a deterministic JSON automation script (`{"steps":[...]}` or `[...]`)
/// on the virtual clock without requiring any display server (`--script` runner).
pub fn AutomationDispatcher::run_script_json(
  self : AutomationDispatcher,
  script_json : String,
  session~ : AutomationSession? = None,
  bg~ : @ui_protocol.Color = @ui_protocol.Color::hex(0xF8FAFCU),
) -> ScriptRunReport {
  let active_session = match session {
    Some(s) => s
    None => AutomationSession::new()
  }
  let failures : Array[String] = []
  let trees : Array[String] = []
  let snapshots : Array[String] = []
  let png_outputs : Map[String, Bytes] = Map([])
  let parsed = @json.parse(script_json) catch {
    err =>
      return {
        ok: false,
        steps_executed: 0,
        assertions_passed: 0,
        failures: ["script JSON parse error: \{err}"],
        trees,
        snapshots,
        png_outputs,
      }
  }
  let steps : Array[Json] = match parsed {
    Json::Array(arr) => arr
    Json::Object(root) =>
      match root.get("steps") {
        Some(Json::Array(arr)) => arr
        _ => {
          failures.push("script root object must contain a 'steps' array")
          return {
            ok: false,
            steps_executed: 0,
            assertions_passed: 0,
            failures,
            trees,
            snapshots,
            png_outputs,
          }
        }
      }
    _ => {
      failures.push("script root must be a JSON array or object with 'steps'")
      return {
        ok: false,
        steps_executed: 0,
        assertions_passed: 0,
        failures,
        trees,
        snapshots,
        png_outputs,
      }
    }
  }

  let mut steps_executed = 0
  let mut assertions_passed = 0
  for i in 0..<steps.length() {
    match steps[i] {
      Json::Object(o) => {
        let op = json_get_string(o, "op").unwrap_or("")
        steps_executed = steps_executed + 1
        match op {
          "act" => {
            let target = match o.get("target") {
              Some(t) => parse_target_from_json(t)
              None => None
            }
            let action = parse_action_from_obj(o)
            match (target, action) {
              (Some(t), Some(a)) => {
                let res = self.act(t, a, session=Some(active_session))
                if !res.ok {
                  failures.push(
                    "step[\{i}] act failed: \{res.code} \{res.message}",
                  )
                }
                if json_get_bool(o, "settle").unwrap_or(false) {
                  let _ = self.idle()
                }
              }
              _ =>
                failures.push(
                  "step[\{i}] act missing valid 'target' or 'action'",
                )
            }
          }
          "input" =>
            match parse_input_from_obj(o) {
              Some(ev) => {
                let res = self.input(ev)
                if !res.ok {
                  failures.push(
                    "step[\{i}] input failed: \{res.code} \{res.message}",
                  )
                }
                if json_get_bool(o, "settle").unwrap_or(false) {
                  let _ = self.idle()
                }
              }
              None => failures.push("step[\{i}] input missing valid 'kind'")
            }
          "advance" => {
            let ms = json_get_double(o, "ms").unwrap_or(16.666)
            self.app.advance(ms~)
          }
          "settle" | "idle" => {
            let max_frames = json_get_double(o, "max_frames")
              .unwrap_or(240.0)
              .to_int()
            let step_ms = json_get_double(o, "step_ms").unwrap_or(8.333)
            let res = self.idle(max_frames~, step_ms~)
            if !res.settled &&
              json_get_bool(o, "require_settled").unwrap_or(false) {
              failures.push(
                "step[\{i}] idle did not settle within \{max_frames} frames",
              )
            }
          }
          "tree" => trees.push(self.tree().to_accesskit_json())
          "snapshot" => {
            let interactive = json_get_bool(o, "interactive").unwrap_or(true)
            let diff_mode = json_get_bool(o, "diff").unwrap_or(false)
            let txt = if diff_mode {
              active_session.diff_with_current(
                self.tree(),
                interactive_only=interactive,
              )
            } else {
              active_session.snapshot(self.tree(), interactive_only=interactive)
            }
            snapshots.push(txt)
          }
          "snap" => {
            let name = json_get_string(o, "name").unwrap_or("snap_\{i}.png")
            png_outputs[name] = self.capture_png_bytes(bg~)
          }
          "strip" => {
            let name = json_get_string(o, "name").unwrap_or("strip_\{i}.png")
            let deltas : Array[Double] = []
            if o.get("deltas_ms") is Some(Json::Array(arr)) {
              for d in arr {
                if d is Json::Number(v, ..) {
                  deltas.push(v)
                }
              }
            }
            let gap = json_get_double(o, "gap").unwrap_or(8.0).to_int()
            png_outputs[name] = self.render_keyframe_strip_png(
              deltas,
              gap~,
              bg~,
            )
          }
          "assert" => {
            let tree = self.tree()
            let node_opt : A11yNode? = if json_get_string(o, "test_id")
              is Some(tid) {
              tree.find_by_test_id(tid)
            } else if json_get_string(o, "testId") is Some(tid) {
              tree.find_by_test_id(tid)
            } else if json_get_string(o, "label") is Some(lbl) {
              tree.find_by_label(lbl)
            } else {
              None
            }
            let mut step_failed = false
            if json_get_bool(o, "exists") is Some(expected_exists) {
              let actual_exists = node_opt is Some(_)
              if actual_exists != expected_exists {
                failures.push(
                  "step[\{i}] assert exists mismatch: expected \{expected_exists}, got \{actual_exists}",
                )
                step_failed = true
              }
            }
            if json_get_string(o, "text_contains") is Some(needle) {
              let dump = self.app.dump_tree()
              if !dump.contains(needle) {
                failures.push(
                  "step[\{i}] assert text_contains failed: '\{needle}' not found in tree",
                )
                step_failed = true
              }
            }
            match node_opt {
              Some(n) => {
                if json_get_string(o, "expected_label") is Some(el) &&
                  n.label != el {
                  failures.push(
                    "step[\{i}] assert expected_label mismatch: expected '\{el}', got '\{n.label}'",
                  )
                  step_failed = true
                }
                if json_get_string(o, "value") is Some(ev) && n.value != ev {
                  failures.push(
                    "step[\{i}] assert value mismatch: expected '\{ev}', got '\{n.value}'",
                  )
                  step_failed = true
                }
                if json_get_bool(o, "focused") is Some(ef) && n.focused != ef {
                  failures.push(
                    "step[\{i}] assert focused mismatch: expected \{ef}, got \{n.focused}",
                  )
                  step_failed = true
                }
                if json_get_bool(o, "disabled") is Some(ed) && n.disabled != ed {
                  failures.push(
                    "step[\{i}] assert disabled mismatch: expected \{ed}, got \{n.disabled}",
                  )
                  step_failed = true
                }
                if json_get_bool(o, "expanded") is Some(ex) && n.expanded != ex {
                  failures.push(
                    "step[\{i}] assert expanded mismatch: expected \{ex}, got \{n.expanded}",
                  )
                  step_failed = true
                }
              }
              None =>
                if json_get_bool(o, "exists") is None &&
                  json_get_string(o, "text_contains") is None {
                  failures.push("step[\{i}] assert target node not found")
                  step_failed = true
                }
            }
            if !step_failed {
              assertions_passed = assertions_passed + 1
            }
          }
          _ => failures.push("step[\{i}] unknown op '\{op}'")
        }
      }
      _ => failures.push("step[\{i}] must be a JSON object")
    }
  }
  {
    ok: failures.length() == 0,
    steps_executed,
    assertions_passed,
    failures,
    trees,
    snapshots,
    png_outputs,
  }
}
