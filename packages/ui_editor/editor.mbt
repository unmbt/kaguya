///|
/// Piece descriptor referencing a contiguous character slice in either the immutable
/// original buffer (`is_add == false`) or the append-only add buffer (`is_add == true`).
priv struct Piece {
  is_add : Bool
  start : Int32
  len : Int32
}

///|
/// Piece-Table text buffer optimized for large code/text documents with O(pieces) edits
/// and zero copying of untouched original text.
struct PieceTable {
  original : Array[Char]
  add_buf : Array[Char]
  mut pieces : Array[Piece]
  mut total_len : Int32
}

///|
/// Construct a `PieceTable` initialized with `initial`.
pub fn PieceTable::new(initial~ : String = "") -> PieceTable {
  let orig = initial.to_array()
  let len = orig.length()
  let pieces : Array[Piece] = if len > 0 {
    [{ is_add: false, start: 0, len, }]
  } else {
    []
  }
  { original: orig, add_buf: [], pieces, total_len: len, }
}

///|
/// Return the total character count in the buffer.
pub fn PieceTable::len(self : PieceTable) -> Int32 {
  self.total_len
}

///|
/// Return the number of internal piece descriptors (for performance diagnostics/tests).
pub fn PieceTable::piece_count(self : PieceTable) -> Int32 {
  self.pieces.length()
}

///|
/// Materialize the full buffer as a `String`.
pub fn PieceTable::text(self : PieceTable) -> String {
  let sb = StringBuilder(capacity=self.total_len)
  for p in self.pieces {
    let src = if p.is_add { self.add_buf } else { self.original }
    for i in p.start..<(p.start + p.len) {
      sb.write_char(src[i])
    }
  }
  sb.to_string()
}

///|
/// Insert `content` at character `offset` (clamped to `[0, len]`).
pub fn PieceTable::insert(
  self : PieceTable,
  offset : Int32,
  content : String,
) -> Unit {
  if content.length() == 0 {
    return
  }
  let pos = if offset < 0 {
    0
  } else if offset > self.total_len {
    self.total_len
  } else {
    offset
  }
  let add_start = self.add_buf.length()
  let chars = content.to_array()
  for ch in chars {
    self.add_buf.push(ch)
  }
  let ins_piece : Piece = {
    is_add: true,
    start: add_start,
    len: chars.length(),
  }
  if self.pieces.length() == 0 {
    self.pieces = [ins_piece]
    self.total_len = chars.length()
    return
  }
  let next : Array[Piece] = Array(capacity=self.pieces.length() + 2)
  let mut cursor = 0
  let mut inserted = false
  for p in self.pieces {
    if !inserted && pos >= cursor && pos <= cursor + p.len {
      let rel = pos - cursor
      if rel == 0 {
        next.push(ins_piece)
        next.push(p)
      } else if rel == p.len {
        next.push(p)
        next.push(ins_piece)
      } else {
        next.push({ is_add: p.is_add, start: p.start, len: rel, })
        next.push(ins_piece)
        next.push({ is_add: p.is_add, start: p.start + rel, len: p.len - rel, })
      }
      inserted = true
    } else {
      next.push(p)
    }
    cursor = cursor + p.len
  }
  if !inserted {
    next.push(ins_piece)
  }
  self.pieces = next
  self.total_len = self.total_len + chars.length()
}

///|
/// Delete `count` characters starting at `offset`.
pub fn PieceTable::delete(
  self : PieceTable,
  offset : Int32,
  count : Int32,
) -> Unit {
  if count <= 0 || self.total_len == 0 {
    return
  }
  let del_start = if offset < 0 {
    0
  } else if offset > self.total_len {
    self.total_len
  } else {
    offset
  }
  let del_end = if del_start + count > self.total_len {
    self.total_len
  } else {
    del_start + count
  }
  if del_end <= del_start {
    return
  }
  let next : Array[Piece] = Array(capacity=self.pieces.length() + 1)
  let mut cursor = 0
  for p in self.pieces {
    let p_start = cursor
    let p_end = cursor + p.len
    if p_end <= del_start || p_start >= del_end {
      next.push(p)
    } else {
      if del_start > p_start {
        next.push({
          is_add: p.is_add,
          start: p.start,
          len: del_start - p_start,
        })
      }
      if del_end < p_end {
        let trim = del_end - p_start
        next.push({
          is_add: p.is_add,
          start: p.start + trim,
          len: p_end - del_end,
        })
      }
    }
    cursor = p_end
  }
  self.pieces = next
  self.total_len = self.total_len - (del_end - del_start)
}

///|
/// Extract characters in `[start, end)` (clamped to `[0, len]`) as a `String`.
fn PieceTable::slice(self : PieceTable, start : Int32, end : Int32) -> String {
  let lo = if start < 0 {
    0
  } else if start > self.total_len {
    self.total_len
  } else {
    start
  }
  let hi = if end < lo {
    lo
  } else if end > self.total_len {
    self.total_len
  } else {
    end
  }
  if hi <= lo {
    return ""
  }
  let sb = StringBuilder(capacity=hi - lo)
  let mut cursor = 0
  for p in self.pieces {
    let p_start = cursor
    let p_end = cursor + p.len
    if p_end > lo && p_start < hi {
      let src = if p.is_add { self.add_buf } else { self.original }
      let from = if lo > p_start { lo - p_start } else { 0 }
      let to = if hi < p_end { hi - p_start } else { p.len }
      for i in from..<to {
        sb.write_char(src[p.start + i])
      }
    }
    cursor = p_end
    if cursor >= hi {
      break
    }
  }
  sb.to_string()
}

///|
/// Compute the `(start, end)` character-offset range for every line (excluding `\r` and `\n`).
fn PieceTable::line_char_ranges(self : PieceTable) -> Array[(Int32, Int32)] {
  let ranges : Array[(Int32, Int32)] = []
  let mut line_start = 0
  let mut line_end = 0
  let mut idx = 0
  for p in self.pieces {
    let src = if p.is_add { self.add_buf } else { self.original }
    for i in p.start..<(p.start + p.len) {
      let ch = src[i]
      if ch == '\n' {
        ranges.push((line_start, line_end))
        idx = idx + 1
        line_start = idx
        line_end = idx
      } else {
        idx = idx + 1
        if ch != '\r' {
          line_end = idx
        }
      }
    }
  }
  ranges.push((line_start, line_end))
  ranges
}

///|
/// Split the current buffer into lines (`Array[String]`).
pub fn PieceTable::lines(self : PieceTable) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  for p in self.pieces {
    let src = if p.is_add { self.add_buf } else { self.original }
    for i in p.start..<(p.start + p.len) {
      let ch = src[i]
      if ch == '\n' {
        out.push(sb.to_string())
        sb.reset()
      } else if ch != '\r' {
        sb.write_char(ch)
      }
    }
  }
  out.push(sb.to_string())
  out
}

///|
/// Language mode for incremental syntax highlighting decorations.
#derive(Eq, Debug)
pub(all) enum SyntaxLanguage {
  Plain
  MoonBit
  Json
}

///|
/// Semantic token class emitted by the syntax highlighter.
#derive(Eq, Debug)
pub(all) enum SyntaxTokenKind {
  Plain
  Keyword
  TypeName
  StringLit
  NumberLit
  Comment
  Punct
}

///|
/// Highlighted token slice on a single line.
#derive(Eq, Debug)
pub(all) struct SyntaxSpan {
  kind : SyntaxTokenKind
  text : String
}

///|
fn is_mbt_keyword(w : String) -> Bool {
  w == "fn" ||
  w == "let" ||
  w == "mut" ||
  w == "pub" ||
  w == "priv" ||
  w == "struct" ||
  w == "enum" ||
  w == "trait" ||
  w == "impl" ||
  w == "type" ||
  w == "if" ||
  w == "else" ||
  w == "match" ||
  w == "for" ||
  w == "while" ||
  w == "in" ||
  w == "return" ||
  w == "break" ||
  w == "continue" ||
  w == "test" ||
  w == "true" ||
  w == "false" ||
  w == "raise" ||
  w == "try" ||
  w == "catch" ||
  w == "async" ||
  w == "const" ||
  w == "is"
}

///|
fn is_ident_ch(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_'
}

///|
/// Tokenize a single source line into colored `SyntaxSpan` decorations.
pub fn highlight_line(
  lang : SyntaxLanguage,
  line : String,
) -> Array[SyntaxSpan] {
  if lang == SyntaxLanguage::Plain || line.length() == 0 {
    return [{ kind: SyntaxTokenKind::Plain, text: line, }]
  }
  let chars = line.to_array()
  let n = chars.length()
  let out : Array[SyntaxSpan] = []
  let mut i = 0
  while i < n {
    let ch = chars[i]
    if lang == SyntaxLanguage::MoonBit &&
      ch == '/' &&
      i + 1 < n &&
      chars[i + 1] == '/' {
      let sb = StringBuilder()
      while i < n {
        sb.write_char(chars[i])
        i = i + 1
      }
      out.push({ kind: SyntaxTokenKind::Comment, text: sb.to_string(), })
      break
    }
    if ch == '"' {
      let sb = StringBuilder()
      sb.write_char('"')
      i = i + 1
      while i < n {
        let c = chars[i]
        sb.write_char(c)
        i = i + 1
        if c == '\\' && i < n {
          sb.write_char(chars[i])
          i = i + 1
        } else if c == '"' {
          break
        }
      }
      out.push({ kind: SyntaxTokenKind::StringLit, text: sb.to_string(), })
      continue
    }
    if ch >= '0' && ch <= '9' {
      let sb = StringBuilder()
      while i < n &&
            (
              (chars[i] >= '0' && chars[i] <= '9') ||
              chars[i] == '.' ||
              chars[i] == '_' ||
              chars[i] == 'x' ||
              (chars[i] >= 'a' && chars[i] <= 'f') ||
              (chars[i] >= 'A' && chars[i] <= 'F')
            ) {
        sb.write_char(chars[i])
        i = i + 1
      }
      out.push({ kind: SyntaxTokenKind::NumberLit, text: sb.to_string(), })
      continue
    }
    if (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_' {
      let sb = StringBuilder()
      while i < n && is_ident_ch(chars[i]) {
        sb.write_char(chars[i])
        i = i + 1
      }
      let word = sb.to_string()
      let kind = if lang == SyntaxLanguage::Json {
        if word == "true" || word == "false" || word == "null" {
          SyntaxTokenKind::Keyword
        } else {
          SyntaxTokenKind::Plain
        }
      } else if is_mbt_keyword(word) {
        SyntaxTokenKind::Keyword
      } else if ch >= 'A' && ch <= 'Z' {
        SyntaxTokenKind::TypeName
      } else {
        SyntaxTokenKind::Plain
      }
      out.push({ kind, text: word, })
      continue
    }
    if ch == ' ' || ch == '\t' {
      let sb = StringBuilder()
      while i < n && (chars[i] == ' ' || chars[i] == '\t') {
        sb.write_char(chars[i])
        i = i + 1
      }
      out.push({ kind: SyntaxTokenKind::Plain, text: sb.to_string(), })
      continue
    }
    out.push({ kind: SyntaxTokenKind::Punct, text: ch.to_string(), })
    i = i + 1
  }
  out
}

///|
/// Cursor / selection anchor inside `CodeEditorState`.
#derive(Eq, Debug)
pub(all) struct EditorCursor {
  caret : Int32
  anchor : Int32
}

///|
priv struct EditorUndoEntry {
  text : String
  cursors : Array[EditorCursor]
}

///|
/// High-level multi-cursor code editor state backed by `PieceTable`, undo/redo history,
/// IME composition preedit, and incremental per-line syntax highlighting cache.
struct CodeEditorState {
  mut buffer : PieceTable
  mut cursors : Array[EditorCursor]
  language : SyntaxLanguage
  undo_stack : Array[EditorUndoEntry]
  redo_stack : Array[EditorUndoEntry]
  version : @ui_reactive.Signal[Int32]
  preedit : @ui_reactive.Signal[String]
  highlight_cache : Map[String, Array[SyntaxSpan]]
}

///|
/// Create a `CodeEditorState` with optional `initial` content and `language`.
pub fn CodeEditorState::new(
  initial~ : String = "",
  language~ : SyntaxLanguage = SyntaxLanguage::MoonBit,
) -> CodeEditorState {
  let buf = PieceTable::new(initial~)
  let end_pos = buf.len()
  {
    buffer: buf,
    cursors: [{ caret: end_pos, anchor: end_pos, }],
    language,
    undo_stack: [],
    redo_stack: [],
    version: @ui_reactive.use_signal(0),
    preedit: @ui_reactive.use_signal(""),
    highlight_cache: Map([]),
  }
}

///|
/// Return the full editor text.
pub fn CodeEditorState::text(self : CodeEditorState) -> String {
  self.buffer.text()
}

///|
/// Return the active cursors.
pub fn CodeEditorState::cursors(self : CodeEditorState) -> Array[EditorCursor] {
  self.cursors.copy()
}

///|
/// Return `true` when any active cursor has a non-empty selection (`anchor != caret`).
pub fn CodeEditorState::has_selection(self : CodeEditorState) -> Bool {
  for cur in self.cursors {
    if cur.anchor != cur.caret {
      return true
    }
  }
  false
}

///|
/// Return the primary cursor (or a collapsed cursor at `0` if none exist).
pub fn CodeEditorState::primary_cursor(self : CodeEditorState) -> EditorCursor {
  if self.cursors.length() == 0 {
    { caret: 0, anchor: 0, }
  } else {
    self.cursors[0]
  }
}

///|
/// Return the ordered selection range `(lo, hi)` of the primary cursor (`lo <= hi`).
pub fn CodeEditorState::selection_range(
  self : CodeEditorState,
) -> (Int32, Int32) {
  let cur = self.primary_cursor()
  if cur.anchor <= cur.caret {
    (cur.anchor, cur.caret)
  } else {
    (cur.caret, cur.anchor)
  }
}

///|
/// Set the primary cursor selection `(anchor, caret)` clamped to `[0, len]`, replacing extra cursors.
/// Only bumps `version` when the cursor state actually changes.
pub fn CodeEditorState::set_selection(
  self : CodeEditorState,
  anchor : Int32,
  caret : Int32,
) -> Unit {
  let len = self.buffer.len()
  let a = if anchor < 0 { 0 } else if anchor > len { len } else { anchor }
  let c = if caret < 0 { 0 } else if caret > len { len } else { caret }
  if self.cursors.length() == 1 &&
    self.cursors[0].anchor == a &&
    self.cursors[0].caret == c {
    return
  }
  self.cursors = [{ caret: c, anchor: a, }]
  self.version.update(fn(v) { v + 1 })
}

///|
/// Select the entire document on the primary cursor, clearing any extra cursors.
pub fn CodeEditorState::select_all(self : CodeEditorState) -> Unit {
  self.cursors = [{ caret: self.buffer.len(), anchor: 0, }]
  self.version.update(fn(v) { v + 1 })
}

///|
/// Select the entire character range of `line_idx` (0-based), clearing extra cursors.
pub fn CodeEditorState::select_line(
  self : CodeEditorState,
  line_idx : Int32,
) -> Unit {
  let ranges = self.buffer.line_char_ranges()
  if line_idx < 0 || line_idx >= ranges.length() {
    return
  }
  let (start, end) = ranges[line_idx]
  self.cursors = [{ caret: end, anchor: start, }]
  self.version.update(fn(v) { v + 1 })
}

///|
/// Collapse any active selection to its caret position without modifying buffer text.
pub fn CodeEditorState::clear_selection(self : CodeEditorState) -> Unit {
  let mut changed = false
  let next : Array[EditorCursor] = Array(capacity=self.cursors.length())
  for cur in self.cursors {
    if cur.anchor != cur.caret {
      changed = true
    }
    next.push({ caret: cur.caret, anchor: cur.caret, })
  }
  if changed {
    self.cursors = next
    self.version.update(fn(v) { v + 1 })
  }
}

///|
/// Return the selected substring of the primary cursor, or `""` when no selection is active.
pub fn CodeEditorState::selected_text(self : CodeEditorState) -> String {
  if self.cursors.length() == 0 {
    return ""
  }
  let cur = self.cursors[0]
  if cur.anchor == cur.caret {
    return ""
  }
  let lo = if cur.anchor < cur.caret { cur.anchor } else { cur.caret }
  let hi = if cur.anchor < cur.caret { cur.caret } else { cur.anchor }
  self.buffer.slice(lo, hi)
}

///|
/// Copy the active selection (or the entire buffer when nothing is selected) to the
/// system clipboard and return the copied string.
pub fn CodeEditorState::copy_selection_or_all(self : CodeEditorState) -> String {
  let sel = self.selected_text()
  let content = if sel.length() > 0 { sel } else { self.text() }
  @ui_protocol.clipboard_set_text(content)
  content
}

///|
/// Replace all cursors with a single cursor at `offset` (or clear when adding explicit cursors).
pub fn CodeEditorState::set_cursors(
  self : CodeEditorState,
  offsets : Array[Int32],
) -> Unit {
  self.cursors.clear()
  for off in offsets {
    self.add_cursor(off)
  }
}

///|
/// Add an additional cursor at `offset` (multi-cursor editing).
pub fn CodeEditorState::add_cursor(
  self : CodeEditorState,
  offset : Int32,
) -> Unit {
  let pos = if offset < 0 {
    0
  } else if offset > self.buffer.len() {
    self.buffer.len()
  } else {
    offset
  }
  for c in self.cursors {
    if c.caret == pos && c.anchor == pos {
      return
    }
  }
  self.cursors.push({ caret: pos, anchor: pos, })
}

///|
fn CodeEditorState::push_undo(self : CodeEditorState) -> Unit {
  self.undo_stack.push({
    text: self.buffer.text(),
    cursors: self.cursors.copy(),
  })
  if self.undo_stack.length() > 128 {
    let _ = self.undo_stack.remove(0)
  }
  self.redo_stack.clear()
}

///|
/// Insert `content` simultaneously at all active cursors (sorted descending to preserve offsets).
pub fn CodeEditorState::insert_at_cursors(
  self : CodeEditorState,
  content : String,
) -> Unit {
  if content.length() == 0 {
    return
  }
  self.push_undo()
  let ins_len = content.to_array().length()
  // Sort cursors in ascending order to compute cumulative offset shifts deterministically.
  let sorted = self.cursors.copy()
  sorted.sort_by(fn(a, b) { a.caret.compare(b.caret) })
  let next_cursors : Array[EditorCursor] = Array(capacity=sorted.length())
  let mut shift = 0
  for cur in sorted {
    let lo = if cur.caret <= cur.anchor { cur.caret } else { cur.anchor }
    let hi = if cur.caret > cur.anchor { cur.caret } else { cur.anchor }
    let sel_len = hi - lo
    let adj_lo = lo + shift
    if sel_len > 0 {
      self.buffer.delete(adj_lo, sel_len)
      shift = shift - sel_len
    }
    self.buffer.insert(adj_lo, content)
    shift = shift + ins_len
    let next_pos = adj_lo + ins_len
    next_cursors.push({ caret: next_pos, anchor: next_pos, })
  }
  self.cursors = next_cursors
  self.version.update(fn(v) { v + 1 })
}

///|
/// Delete one character (or active selection) backward at all active cursors.
pub fn CodeEditorState::backspace_at_cursors(self : CodeEditorState) -> Unit {
  self.push_undo()
  let sorted = self.cursors.copy()
  sorted.sort_by(fn(a, b) { a.caret.compare(b.caret) })
  let next_cursors : Array[EditorCursor] = Array(capacity=sorted.length())
  let mut shift = 0
  for cur in sorted {
    let lo = if cur.caret <= cur.anchor { cur.caret } else { cur.anchor }
    let hi = if cur.caret > cur.anchor { cur.caret } else { cur.anchor }
    if hi > lo {
      let del_len = hi - lo
      self.buffer.delete(lo + shift, del_len)
      let pos = lo + shift
      shift = shift - del_len
      next_cursors.push({ caret: pos, anchor: pos, })
    } else if lo + shift > 0 {
      let pos = lo + shift - 1
      self.buffer.delete(pos, 1)
      shift = shift - 1
      next_cursors.push({ caret: pos, anchor: pos, })
    } else {
      next_cursors.push({ caret: 0, anchor: 0, })
    }
  }
  self.cursors = next_cursors
  self.version.update(fn(v) { v + 1 })
}

///|
/// Undo the last edit operation. Returns `true` if state changed.
pub fn CodeEditorState::undo(self : CodeEditorState) -> Bool {
  if self.undo_stack.length() == 0 {
    return false
  }
  self.redo_stack.push({
    text: self.buffer.text(),
    cursors: self.cursors.copy(),
  })
  if self.undo_stack.pop() is Some(prev) {
    self.buffer = PieceTable::new(initial=prev.text)
    self.cursors = prev.cursors
    self.version.update(fn(v) { v + 1 })
    true
  } else {
    false
  }
}

///|
/// Redo the last undone edit operation. Returns `true` if state changed.
pub fn CodeEditorState::redo(self : CodeEditorState) -> Bool {
  if self.redo_stack.length() == 0 {
    return false
  }
  self.undo_stack.push({
    text: self.buffer.text(),
    cursors: self.cursors.copy(),
  })
  if self.redo_stack.pop() is Some(next) {
    self.buffer = PieceTable::new(initial=next.text)
    self.cursors = next.cursors
    self.version.update(fn(v) { v + 1 })
    true
  } else {
    false
  }
}

///|
/// Update active IME preedit composition string.
pub fn CodeEditorState::set_preedit(
  self : CodeEditorState,
  text : String,
) -> Unit {
  self.preedit.set(text)
}

///|
/// Commit an IME composition string at all cursors and clear preedit.
pub fn CodeEditorState::commit_preedit(
  self : CodeEditorState,
  committed : String,
) -> Unit {
  self.preedit.set("")
  self.insert_at_cursors(committed)
}

///|
fn CodeEditorState::highlight_line_cached(
  self : CodeEditorState,
  line : String,
) -> Array[SyntaxSpan] {
  match self.highlight_cache.get(line) {
    Some(spans) => spans
    None => {
      if self.highlight_cache.length() > 1024 {
        self.highlight_cache.clear()
      }
      let spans = highlight_line(self.language, line)
      self.highlight_cache[line] = spans
      spans
    }
  }
}

///|
/// Cached per-line syntax highlight lookup (avoids re-tokenizing unchanged lines).
pub fn CodeEditorState::highlighted_lines(
  self : CodeEditorState,
) -> Array[Array[SyntaxSpan]] {
  let raw_lines = self.buffer.lines()
  let out : Array[Array[SyntaxSpan]] = Array(capacity=raw_lines.length())
  for line in raw_lines {
    out.push(self.highlight_line_cached(line))
  }
  out
}

///|
#derive(Eq)
priv struct LineSelection {
  col_lo : Int32
  col_hi : Int32
  is_full_line : Bool
}

///|
fn CodeEditorState::line_selections(
  self : CodeEditorState,
) -> Array[LineSelection] {
  let ranges = self.buffer.line_char_ranges()
  let out : Array[LineSelection] = Array(capacity=ranges.length())
  for r in ranges {
    let (l_start, l_end) = r
    let line_len = l_end - l_start
    let mut best_lo = line_len
    let mut best_hi = 0
    let mut has_part = false
    let mut is_full = false
    for cur in self.cursors {
      if cur.anchor == cur.caret {
        continue
      }
      let lo = if cur.anchor < cur.caret { cur.anchor } else { cur.caret }
      let hi = if cur.anchor < cur.caret { cur.caret } else { cur.anchor }
      if l_start == l_end {
        if lo <= l_start && l_end < hi {
          is_full = true
        }
      } else if lo < l_end && hi > l_start {
        let c0 = if lo > l_start { lo - l_start } else { 0 }
        let c1 = if hi < l_end { hi - l_start } else { line_len }
        if c0 < c1 {
          has_part = true
          if c0 < best_lo {
            best_lo = c0
          }
          if c1 > best_hi {
            best_hi = c1
          }
          if c0 == 0 && c1 == line_len {
            is_full = true
          }
        }
      }
    }
    if has_part {
      out.push({ col_lo: best_lo, col_hi: best_hi, is_full_line: is_full, })
    } else {
      out.push({ col_lo: 0, col_hi: 0, is_full_line: is_full, })
    }
  }
  out
}

///|
priv struct MountedSpan {
  node_id : @ui_protocol.NodeId
  char_start : Int32
  char_len : Int32
  text : String
}

///|
const EDITOR_ROW_PAD_X : Float = 4.0

///|
const EDITOR_ROW_PAD_Y : Float = 1.0

///|
const EDITOR_GUTTER_W : Float = 36.0

///|
const EDITOR_LINE_GAP : Float = 2.0

///|
fn editor_clamp_i32(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn editor_row_stride(font_size : Float) -> Float {
  let eff = if font_size < (6.0 : Float) { (6.0 : Float) } else { font_size }
  eff * (1.25 : Float) + EDITOR_ROW_PAD_Y * (2.0 : Float) + EDITOR_LINE_GAP
}

///|
fn is_wide_glyph_cp(cp : Int32) -> Bool {
  (cp >= 0x1100 && cp <= 0x115F) ||
  (cp >= 0x2E80 && cp <= 0xA4CF) ||
  (cp >= 0xAC00 && cp <= 0xD7A3) ||
  (cp >= 0xF900 && cp <= 0xFAFF) ||
  (cp >= 0xFE10 && cp <= 0xFE19) ||
  (cp >= 0xFE30 && cp <= 0xFE6F) ||
  (cp >= 0xFF00 && cp <= 0xFF60) ||
  (cp >= 0xFFE0 && cp <= 0xFFE6) ||
  (cp >= 0x1F300 && cp <= 0x1FAFF) ||
  (cp >= 0x20000 && cp <= 0x2FFFD)
}

///|
fn is_combining_cp(cp : Int32) -> Bool {
  (cp >= 0x0300 && cp <= 0x036F) ||
  (cp >= 0x1AB0 && cp <= 0x1AFF) ||
  (cp >= 0x1DC0 && cp <= 0x1DFF) ||
  (cp >= 0x20D0 && cp <= 0x20FF) ||
  (cp >= 0xFE20 && cp <= 0xFE2F)
}

///|
fn measure_char_advance(ch : Char, font_size : Float) -> Float {
  let eff = if font_size < (6.0 : Float) { (6.0 : Float) } else { font_size }
  let char_w = eff * (0.6 : Float)
  if ch == '\r' {
    (0.0 : Float)
  } else if ch == '\t' {
    char_w * (4.0 : Float)
  } else {
    let cp = ch.to_int()
    if is_wide_glyph_cp(cp) {
      eff
    } else if is_combining_cp(cp) {
      (0.0 : Float)
    } else {
      char_w
    }
  }
}

///|
fn measure_string_advance(text : String, font_size : Float) -> Float {
  let mut total : Float = 0.0
  for ch in text {
    total = total + measure_char_advance(ch, font_size)
  }
  total
}

///|
fn hit_test_string_advance(
  text : String,
  rx : Float,
  font_size : Float,
) -> Int32 {
  if rx <= (0.0 : Float) {
    return 0
  }
  let mut x : Float = 0.0
  let mut idx = 0
  for ch in text {
    let adv = measure_char_advance(ch, font_size)
    if rx < x + adv * (0.5 : Float) {
      return idx
    }
    x = x + adv
    idx = idx + 1
  }
  idx
}

///|
#derive(Eq)
priv struct HighlightedLine {
  line_idx : Int32
  key : String
  spans : Array[SyntaxSpan]
}

///|
fn color_alpha(c : @ui_protocol.Color, a : Byte) -> @ui_protocol.Color {
  { r: c.r, g: c.g, b: c.b, a, }
}

///|
fn span_color(
  kind : SyntaxTokenKind,
  t : @ui_dsl.ThemeTokens,
) -> @ui_protocol.Color {
  match kind {
    SyntaxTokenKind::Keyword =>
      match t.mode {
        @ui_dsl.ThemeMode::Dark => t.border_focus
        @ui_dsl.ThemeMode::Light => t.accent_primary
      }
    SyntaxTokenKind::TypeName => t.warning
    SyntaxTokenKind::StringLit => t.success
    SyntaxTokenKind::NumberLit =>
      match t.mode {
        @ui_dsl.ThemeMode::Dark => @ui_protocol.Color::hex(0xFB7185U)
        @ui_dsl.ThemeMode::Light => t.danger
      }
    SyntaxTokenKind::Comment => t.text_muted
    SyntaxTokenKind::Punct => t.text_secondary
    SyntaxTokenKind::Plain => t.text_primary
  }
}

///|
/// Mount a multi-line syntax-highlighted code editor with line-number gutter,
/// multi-line mouse drag selection, click-focus & line selection, blur-clear,
/// clipboard copy (`Ctrl+A`/`Ctrl+C`/`Escape`), optional `read_only` mode,
/// multi-cursor support, undo/redo (`Ctrl+Z`/`Ctrl+Y`), reactive Light/Dark
/// syntax theme colors, and IME preedit display.
pub fn code_editor(
  state : CodeEditorState,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Px(280.0),
  show_line_numbers~ : Bool = true,
  read_only~ : Bool = false,
  label~ : String = "Code Editor",
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let container_id : Ref[@ui_protocol.NodeId?] = Ref(None)
  let dragging : Ref[Bool] = Ref(false)
  let drag_anchor : Ref[Int32] = Ref(0)
  let mounted_lines : Map[Int32, (@ui_protocol.NodeId, Array[MountedSpan])] = Map([],
  )
  let code_x_offset : Float = EDITOR_ROW_PAD_X +
    (if show_line_numbers { EDITOR_GUTTER_W } else { (0.0 : Float) })
  let hit_test_editor = fn(rel_x : Float, rel_y : Float) -> Int32 {
    let ranges = state.buffer.line_char_ranges()
    let line_count = ranges.length()
    if line_count == 0 {
      return 0
    }
    let font_size = @ui_dsl.use_theme_peek().font_sm
    let stride = editor_row_stride(font_size)
    let raw_line = if rel_y <= (0.0 : Float) {
      0
    } else {
      (rel_y / stride).to_int()
    }
    let line_idx = editor_clamp_i32(raw_line, 0, line_count - 1)
    let (line_start, line_end) = ranges[line_idx]
    let line_len = line_end - line_start
    let code_x = rel_x - code_x_offset
    if code_x <= (0.0 : Float) || line_len <= 0 {
      return line_start
    }
    match mounted_lines.get(line_idx) {
      Some((_, spans)) if spans.length() > 0 => {
        let mut acc_x : Float = 0.0
        let n = spans.length()
        for si in 0..<n {
          let sp = spans[si]
          let est_w = measure_string_advance(sp.text, font_size)
          if code_x < acc_x + est_w || si + 1 == n {
            let rx = code_x - acc_x
            let local_idx = match
              @ui_protocol.hit_test_text(sp.node_id, rx, 0.0) {
              Some(hit) => editor_clamp_i32(hit, 0, sp.char_len)
              None => hit_test_string_advance(sp.text, rx, font_size)
            }
            return editor_clamp_i32(
              line_start + sp.char_start + local_idx,
              line_start,
              line_end,
            )
          }
          acc_x = acc_x + est_w
        }
        line_end
      }
      _ => {
        let raw_lines = state.buffer.lines()
        if line_idx >= 0 && line_idx < raw_lines.length() {
          let col = hit_test_string_advance(
            raw_lines[line_idx],
            code_x,
            font_size,
          )
          editor_clamp_i32(line_start + col, line_start, line_end)
        } else {
          line_start
        }
      }
    }
  }
  let handle_pointer_at = fn(
    evt : @ui_protocol.EventFrame,
    offset_x : Float,
    offset_y : Float,
  ) {
    match evt {
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        local_x~,
        local_y~,
        modifiers~,
        ..
      ) => {
        if container_id.val is Some(cid) {
          @ui_protocol.request_focus(cid)
        }
        let pos = hit_test_editor(local_x - offset_x, local_y - offset_y)
        let shift = (modifiers.to_int() & @ui_protocol.KEY_MOD_SHIFT.to_int()) !=
          0
        if shift {
          let anchor = state.primary_cursor().anchor
          drag_anchor.val = anchor
          state.set_selection(anchor, pos)
        } else {
          drag_anchor.val = pos
          state.set_selection(pos, pos)
        }
        dragging.val = true
      }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        local_x~,
        local_y~,
        ..
      ) =>
        if dragging.val {
          let pos = hit_test_editor(local_x - offset_x, local_y - offset_y)
          state.set_selection(drag_anchor.val, pos)
        }
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        ..
      ) => dragging.val = false
      _ => ()
    }
  }
  let lines_pointer_handler = @ui_protocol.register_handler(fn(evt) {
    handle_pointer_at(evt, 0.0, 0.0)
  })
  let container_pointer_handler = @ui_protocol.register_handler(fn(evt) {
    let pad = @ui_dsl.use_theme_peek().space_sm
    handle_pointer_at(evt, pad, pad)
  })
  let handler = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Pointer(kind=@ui_protocol.EventKind::Click, ..) =>
        if container_id.val is Some(cid) {
          @ui_protocol.request_focus(cid)
        }
      @ui_protocol.EventFrame::Focus(focused=false) => {
        dragging.val = false
        state.clear_selection()
      }
      @ui_protocol.EventFrame::Text(content~, ..) =>
        if !read_only {
          state.insert_at_cursors(content)
        }
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        modifiers~,
        ..
      ) => {
        let mod_bits = modifiers.to_int()
        let primary_mod = (mod_bits & @ui_protocol.KEY_MOD_CTRL.to_int()) != 0 ||
          (mod_bits & @ui_protocol.KEY_MOD_META.to_int()) != 0
        let vk = if key_code >= 97U && key_code <= 122U {
          key_code - 32U
        } else {
          key_code
        }
        if primary_mod && vk == @ui_protocol.KEY_A {
          state.select_all()
        } else if primary_mod && vk == @ui_protocol.KEY_C {
          ignore(state.copy_selection_or_all())
        } else if vk == @ui_protocol.KEY_ESCAPE {
          state.clear_selection()
        } else if !read_only {
          if primary_mod && vk == @ui_protocol.KEY_Z {
            let _ = state.undo()
          } else if primary_mod && vk == @ui_protocol.KEY_Y {
            let _ = state.redo()
          } else if vk == @ui_protocol.KEY_BACKSPACE {
            state.backspace_at_cursors()
          } else if vk == @ui_protocol.KEY_ENTER {
            state.insert_at_cursors("\n")
          } else if vk == @ui_protocol.KEY_TAB {
            state.insert_at_cursors("  ")
          }
        }
      }
      _ => ()
    }
  })
  let lines_memo = @ui_reactive.use_memo(fn() {
    let _ = state.version.get()
    let raw_lines = state.buffer.lines()
    let n = raw_lines.length()
    let out : Array[HighlightedLine] = Array(capacity=n)
    for i in 0..<n {
      let raw = raw_lines[i]
      out.push({
        line_idx: i,
        key: "\{i}:\{raw}",
        spans: state.highlight_line_cached(raw),
      })
    }
    out
  })
  let line_selections_memo = @ui_reactive.use_memo(fn() {
    let _ = state.version.get()
    state.line_selections()
  })
  let lines_view = @ui_dsl.for_each(
    fn() { lines_memo.get() },
    key=fn(entry) { entry.key },
    fn(entry) {
      let line_idx = entry.line_idx
      let spans = entry.spans
      let t_row = @ui_dsl.use_theme_peek()
      let has_theme_sig = @ui_dsl.use_theme_signal() is Some(_)
      let row_children : Array[@ui_dsl.Node] = []
      if show_line_numbers {
        let num_node = @ui_dsl.text(
          "\{line_idx + 1}",
          size=t_row.font_sm,
          color=t_row.text_muted,
          animate=@ui_dsl.theme_transition(),
        )
        if has_theme_sig {
          @ui_dsl.bind_text_style(num_node, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: t.font_sm,
              weight: @ui_protocol.FontWeight::Regular,
              color: t.text_muted,
              align: @ui_protocol.TextAlign::Left,
              monospace: false,
            }
          })
        }
        row_children.push(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Default),
            ]),
            width=@ui_protocol.Size::Px(EDITOR_GUTTER_W),
            justify=@ui_protocol.Justify::End,
            padding=@ui_protocol.Edge::only(right=8.0),
            children=[num_node],
          ),
        )
      }
      let row_mounted_spans : Array[MountedSpan] = Array(
        capacity=spans.length(),
      )
      let mut char_cursor = 0
      for sp in spans {
        let kind = sp.kind
        let sp_start = char_cursor
        let sp_len = sp.text.to_array().length()
        char_cursor = char_cursor + sp_len
        let span_node = @ui_dsl.text(
          sp.text,
          size=t_row.font_sm,
          color=span_color(kind, t_row),
          cursor=@ui_protocol.CursorIcon::Text,
          animate=@ui_dsl.theme_transition(),
        )
        // Mark span read-only so engine_core renders exact glyph-accurate selection
        // highlights via SetTextSelection without drawing spurious caret beams on each span.
        @ui_protocol.emit_set_semantics(span_node.id(), {
          ..@ui_protocol.A11yProps::empty(),
          state_bits: Some(@ui_protocol.A11Y_STATE_READ_ONLY),
        })
        if has_theme_sig {
          @ui_dsl.bind_text_style(span_node, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: t.font_sm,
              weight: @ui_protocol.FontWeight::Regular,
              color: span_color(kind, t),
              align: @ui_protocol.TextAlign::Left,
              monospace: false,
            }
          })
        }
        let last_span_sel : Ref[(Int32, Int32)] = Ref((0, 0))
        let _ = @ui_reactive.use_effect(fn() {
          let sels = line_selections_memo.get()
          let (sp_lo, sp_hi) = if line_idx >= 0 &&
            line_idx < sels.length() &&
            sp_len > 0 {
            let ls = sels[line_idx]
            if ls.col_lo < ls.col_hi {
              let sp_end = sp_start + sp_len
              let lo = if ls.col_lo > sp_start {
                ls.col_lo - sp_start
              } else {
                0
              }
              let hi = if ls.col_hi < sp_end {
                ls.col_hi - sp_start
              } else {
                sp_len
              }
              if lo < hi {
                (lo, hi)
              } else {
                (0, 0)
              }
            } else {
              (0, 0)
            }
          } else {
            (0, 0)
          }
          if last_span_sel.val != (sp_lo, sp_hi) {
            last_span_sel.val = (sp_lo, sp_hi)
            @ui_protocol.emit_set_text_selection(
              span_node.id(),
              -1,
              sp_lo,
              sp_hi,
            )
          }
        })
        row_mounted_spans.push({
          node_id: span_node.id(),
          char_start: sp_start,
          char_len: sp_len,
          text: sp.text,
        })
        row_children.push(span_node)
      }
      let line_row = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.width(@ui_protocol.Size::Fill),
          @ui_dsl.radius(4.0),
          @ui_dsl.pad_xy(EDITOR_ROW_PAD_X, EDITOR_ROW_PAD_Y),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Text),
          @ui_dsl.bg_dyn(fn() {
            let theme = @ui_dsl.use_theme()
            let sels = line_selections_memo.get()
            let is_full = line_idx >= 0 &&
              line_idx < sels.length() &&
              sels[line_idx].is_full_line
            if is_full {
              color_alpha(theme.accent_primary, b'\x26')
            } else {
              color_alpha(theme.accent_primary, b'\x00')
            }
          }),
        ]),
        children=row_children,
      )
      mounted_lines[line_idx] = (line_row.id(), row_mounted_spans)
      let row_click = @ui_protocol.register_handler(fn(evt) {
        if evt
          is @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) {
          state.select_line(line_idx)
          if container_id.val is Some(cid) {
            @ui_protocol.request_focus(cid)
          }
        }
      })
      @ui_protocol.emit_bind_event(
        line_row.id(),
        @ui_protocol.EventKind::Click,
        row_click,
      )
      @ui_protocol.emit_bind_event(
        line_row.id(),
        @ui_protocol.EventKind::KeyDown,
        handler,
      )
      @ui_reactive.on_cleanup(fn() {
        @ui_protocol.unregister_handler(row_click)
        if mounted_lines.get(line_idx) is Some((rid, _)) && rid == line_row.id() {
          mounted_lines.remove(line_idx)
        }
      })
      line_row
    },
    gap=EDITOR_LINE_GAP,
  )
  @ui_protocol.emit_set_layout(lines_view.id(), {
    ..@ui_protocol.LayoutStyle::empty(),
    width: Some(@ui_protocol.Size::Fill),
  })
  @ui_protocol.emit_set_visual(lines_view.id(), {
    ..@ui_protocol.VisualStyle::empty(),
    cursor: Some(@ui_protocol.CursorIcon::Text),
  })
  @ui_protocol.emit_bind_event(
    lines_view.id(),
    @ui_protocol.EventKind::PointerDown,
    lines_pointer_handler,
  )
  @ui_protocol.emit_bind_event(
    lines_view.id(),
    @ui_protocol.EventKind::PointerMove,
    lines_pointer_handler,
  )
  @ui_protocol.emit_bind_event(
    lines_view.id(),
    @ui_protocol.EventKind::PointerUp,
    lines_pointer_handler,
  )
  let preedit_bar = @ui_dsl.show(fn() { state.preedit.get().length() > 0 }, fn() {
    let t_pre = @ui_dsl.use_theme_peek()
    let pre_node = @ui_dsl.text_dyn(
      fn() { "IME: \{state.preedit.get()}" },
      size=t_pre.font_xs,
      color=t_pre.accent_primary,
      animate=@ui_dsl.theme_transition(),
    )
    if @ui_dsl.use_theme_signal() is Some(_) {
      @ui_dsl.bind_text_style(pre_node, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: t.font_xs,
          weight: @ui_protocol.FontWeight::Regular,
          color: t.accent_primary,
          align: @ui_protocol.TextAlign::Left,
          monospace: false,
        }
      })
    }
    pre_node
  })
  let container = @ui_dsl.scroll_container(
    style=@ui_dsl.Style::of([
      @ui_dsl.width(width),
      @ui_dsl.height(height),
      @ui_dsl.pad(t0.space_sm),
      @ui_dsl.radius(t0.radius_md),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Text),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border) }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    test_id?,
    children=[lines_view, preedit_bar],
  )
  container_id.val = Some(container.id())
  let state_bits = if read_only {
    @ui_protocol.A11Y_STATE_FOCUSABLE | @ui_protocol.A11Y_STATE_READ_ONLY
  } else {
    @ui_protocol.A11Y_STATE_FOCUSABLE
  }
  @ui_protocol.emit_set_semantics(container.id(), {
    role: Some(@ui_protocol.A11yRole::MultilineTextInput),
    label: Some(label),
    value: Some(state.text()),
    description: None,
    state_bits: Some(state_bits),
  })
  @ui_protocol.emit_bind_event(
    container.id(),
    @ui_protocol.EventKind::Click,
    handler,
  )
  @ui_protocol.emit_bind_event(
    container.id(),
    @ui_protocol.EventKind::PointerDown,
    container_pointer_handler,
  )
  @ui_protocol.emit_bind_event(
    container.id(),
    @ui_protocol.EventKind::PointerMove,
    container_pointer_handler,
  )
  @ui_protocol.emit_bind_event(
    container.id(),
    @ui_protocol.EventKind::PointerUp,
    container_pointer_handler,
  )
  @ui_protocol.emit_bind_event(
    container.id(),
    @ui_protocol.EventKind::FocusChange,
    handler,
  )
  @ui_protocol.emit_bind_event(
    container.id(),
    @ui_protocol.EventKind::TextInput,
    handler,
  )
  @ui_protocol.emit_bind_event(
    container.id(),
    @ui_protocol.EventKind::KeyDown,
    handler,
  )
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(handler)
    @ui_protocol.unregister_handler(lines_pointer_handler)
    @ui_protocol.unregister_handler(container_pointer_handler)
    mounted_lines.clear()
  })
  container
}
