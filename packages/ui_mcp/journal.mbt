///|
/// Argument descriptor for a standard MCP Prompt (`prompts/list` / `prompts/get`).
#derive(Eq, Debug)
pub(all) struct PromptArg {
  name : String
  description : String
  required : Bool
}

///|
/// Construct an MCP `PromptArg`.
pub fn PromptArg::new(
  name : String,
  description~ : String = "",
  required~ : Bool = false,
) -> PromptArg {
  { name, description, required, }
}

///|
/// Single message returned by an MCP `prompts/get` handler.
#derive(Eq, Debug)
pub(all) struct PromptMessage {
  role : String
  content : String
}

///|
/// Construct a `"user"` prompt message.
pub fn PromptMessage::user(content : String) -> PromptMessage {
  { role: "user", content, }
}

///|
/// Construct an `"assistant"` prompt message.
pub fn PromptMessage::assistant(content : String) -> PromptMessage {
  { role: "assistant", content, }
}

///|
priv struct PromptDef {
  name : String
  description : String
  arguments : Array[PromptArg]
  handler : (Map[String, String]) -> Array[PromptMessage] raise ToolError
}

///|
/// Runtime governance access level for external AI agents connecting to this `Server`.
#derive(Eq, Debug)
pub(all) enum McpAccessLevel {
  Paused
  ReadOnly
  Control
}

///|
/// Supported MCP desktop/CLI clients for one-click configuration export in `agent_settings_panel`.
#derive(Eq, Debug)
pub(all) enum McpClientKind {
  ClaudeDesktop
  ClaudeCode
  Cursor
  VsCode
  GeminiCli
}

///|
/// Human-readable display label for a `McpClientKind`.
pub fn McpClientKind::label(self : McpClientKind) -> String {
  match self {
    ClaudeDesktop => "Claude Desktop"
    ClaudeCode => "Claude Code"
    Cursor => "Cursor"
    VsCode => "VS Code"
    GeminiCli => "Gemini CLI"
  }
}

///|
/// Single recorded external AI activity item for the Governance & Audit Center UI.
#derive(Eq, Debug)
pub(all) struct McpActivityEntry {
  seq : Int32
  actor_session_id : String
  kind : String
  target : String
  summary : String
  is_error : Bool
}

///|
/// Public metadata for a single undoable mutation stored in `AgentActionJournal`.
#derive(Eq, Debug)
pub(all) struct AgentJournalEntry {
  id : Int32
  actor_session_id : String
  batch_id : String
  tool_name : String
  summary : String
  undone : Bool
}

///|
/// Serialize an `AgentJournalEntry` to JSON for `mcp_preview_batch` / `mcp_undo_last`.
pub fn AgentJournalEntry::to_json(self : AgentJournalEntry) -> Json {
  let m : Map[String, Json] = Map([])
  m["id"] = Json::number(self.id.to_double())
  m["actor_session_id"] = Json::string(self.actor_session_id)
  if self.batch_id.length() > 0 {
    m["batch_id"] = Json::string(self.batch_id)
  }
  m["tool_name"] = Json::string(self.tool_name)
  m["summary"] = Json::string(self.summary)
  m["undone"] = Json::boolean(self.undone)
  Json::object(m)
}

///|
priv struct InternalJournalRecord {
  mut entry : AgentJournalEntry
  undo : () -> Unit
}

///|
/// Session-isolated transaction & Source-Filtered Undo journal for AI-driven reversible mutations.
/// Supports `mcp_begin_batch` / `mcp_preview_batch` / `mcp_commit_batch` / `mcp_undo_last`
/// so users can roll back an agent's changes by `actor_session_id` without losing unrelated work.
pub struct AgentActionJournal {
  mut next_entry_id : Int32
  mut next_batch_seq : Int32
  priv records : Array[InternalJournalRecord]
  priv active_batches : Map[String, String]
}

///|
/// Create an empty `AgentActionJournal`.
pub fn AgentActionJournal::new() -> AgentActionJournal {
  { next_entry_id: 1, next_batch_seq: 1, records: [], active_batches: Map([]), }
}

///|
fn normalize_actor_session(actor_session_id : String) -> String {
  if actor_session_id.length() > 0 {
    actor_session_id
  } else {
    "default"
  }
}

///|
/// Begin a grouped batch transaction for `actor_session_id` and return its `batch_id`.
pub fn AgentActionJournal::begin_batch(
  self : AgentActionJournal,
  actor_session_id~ : String = "default",
  label~ : String = "",
) -> String {
  let sid = normalize_actor_session(actor_session_id)
  let seq = self.next_batch_seq
  self.next_batch_seq = seq + 1
  let batch_id = if label.length() > 0 {
    "batch-\{seq}-\{label}"
  } else {
    "batch-\{seq}"
  }
  self.active_batches[sid] = batch_id
  batch_id
}

///|
/// Return the currently open `batch_id` for `actor_session_id`, if any.
pub fn AgentActionJournal::active_batch_id(
  self : AgentActionJournal,
  actor_session_id~ : String = "default",
) -> String? {
  self.active_batches.get(normalize_actor_session(actor_session_id))
}

///|
/// Preview all entries recorded in the currently active batch for `actor_session_id`
/// (or all active entries for that session if no batch is open).
pub fn AgentActionJournal::preview_batch(
  self : AgentActionJournal,
  actor_session_id~ : String = "default",
) -> Array[AgentJournalEntry] {
  let sid = normalize_actor_session(actor_session_id)
  let out : Array[AgentJournalEntry] = []
  match self.active_batches.get(sid) {
    Some(bid) =>
      for rec in self.records {
        if !rec.entry.undone &&
          rec.entry.actor_session_id == sid &&
          rec.entry.batch_id == bid {
          out.push(rec.entry)
        }
      }
    None =>
      for rec in self.records {
        if !rec.entry.undone && rec.entry.actor_session_id == sid {
          out.push(rec.entry)
        }
      }
  }
  out
}

///|
/// Finalize the active batch for `actor_session_id` and return `(batch_id, entry_count)`.
pub fn AgentActionJournal::commit_batch(
  self : AgentActionJournal,
  actor_session_id~ : String = "default",
) -> (String, Int32) {
  let sid = normalize_actor_session(actor_session_id)
  match self.active_batches.get(sid) {
    None => ("", 0)
    Some(bid) => {
      let mut count = 0
      for rec in self.records {
        if !rec.entry.undone &&
          rec.entry.actor_session_id == sid &&
          rec.entry.batch_id == bid {
          count = count + 1
        }
      }
      self.active_batches.remove(sid)
      (bid, count)
    }
  }
}

///|
/// Append a reversible mutation with its inverse `undo` closure to the journal.
pub fn AgentActionJournal::record(
  self : AgentActionJournal,
  actor_session_id~ : String = "default",
  tool_name~ : String,
  summary~ : String,
  undo : () -> Unit,
) -> AgentJournalEntry {
  let sid = normalize_actor_session(actor_session_id)
  let bid = self.active_batches.get(sid).unwrap_or("")
  let id = self.next_entry_id
  self.next_entry_id = id + 1
  let entry : AgentJournalEntry = {
    id,
    actor_session_id: sid,
    batch_id: bid,
    tool_name,
    summary,
    undone: false,
  }
  if self.records.length() >= 256 {
    let _ = self.records.remove(0)
  }
  self.records.push({ entry, undo, })
  entry
}

///|
/// Undo a specific journal entry by `entry_id`.
pub fn AgentActionJournal::undo_entry(
  self : AgentActionJournal,
  entry_id : Int32,
) -> Result[AgentJournalEntry, String] {
  for rec in self.records {
    if rec.entry.id == entry_id {
      if rec.entry.undone {
        return Err("journal entry #\{entry_id} was already undone")
      }
      (rec.undo)()
      rec.entry = { ..rec.entry, undone: true, }
      return Ok(rec.entry)
    }
  }
  Err("journal entry #\{entry_id} not found")
}

///|
/// Source-Filtered Undo: roll back the latest active transaction (single entry or full batch)
/// authored by `actor_session_id` (or the latest active entry across all sessions when empty).
pub fn AgentActionJournal::undo_last(
  self : AgentActionJournal,
  actor_session_id~ : String = "",
) -> Result[Array[AgentJournalEntry], String] {
  let filter_session = actor_session_id.length() > 0
  let mut target_idx = -1
  let mut i = self.records.length() - 1
  while i >= 0 {
    let e = self.records[i].entry
    if !e.undone && (!filter_session || e.actor_session_id == actor_session_id) {
      target_idx = i
      break
    }
    i = i - 1
  }
  if target_idx < 0 {
    return Err("no undoable agent mutations available")
  }
  let target_entry = self.records[target_idx].entry
  let undone_list : Array[AgentJournalEntry] = []
  if target_entry.batch_id.length() > 0 {
    let bid = target_entry.batch_id
    let sid = target_entry.actor_session_id
    let mut j = self.records.length() - 1
    while j >= 0 {
      let rec = self.records[j]
      if !rec.entry.undone &&
        rec.entry.actor_session_id == sid &&
        rec.entry.batch_id == bid {
        (rec.undo)()
        rec.entry = { ..rec.entry, undone: true, }
        undone_list.push(rec.entry)
      }
      j = j - 1
    }
    if self.active_batches.get(sid) == Some(bid) {
      self.active_batches.remove(sid)
    }
  } else {
    let rec = self.records[target_idx]
    (rec.undo)()
    rec.entry = { ..rec.entry, undone: true, }
    undone_list.push(rec.entry)
  }
  Ok(undone_list)
}

///|
/// List journal entries, optionally filtered by `actor_session_id` and undone state.
pub fn AgentActionJournal::entries(
  self : AgentActionJournal,
  actor_session_id~ : String = "",
  include_undone~ : Bool = false,
) -> Array[AgentJournalEntry] {
  let out : Array[AgentJournalEntry] = []
  for rec in self.records {
    let e = rec.entry
    if !include_undone && e.undone {
      continue
    }
    if actor_session_id.length() > 0 && e.actor_session_id != actor_session_id {
      continue
    }
    out.push(e)
  }
  out
}

///|
/// Count active (not yet undone) journal entries, optionally filtered by `actor_session_id`.
pub fn AgentActionJournal::active_count(
  self : AgentActionJournal,
  actor_session_id~ : String = "",
) -> Int32 {
  self.entries(actor_session_id~, include_undone=false).length()
}
