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
/// Cached per-line syntax highlight lookup (avoids re-tokenizing unchanged lines).
pub fn CodeEditorState::highlighted_lines(
  self : CodeEditorState,
) -> Array[Array[SyntaxSpan]] {
  let raw_lines = self.buffer.lines()
  let out : Array[Array[SyntaxSpan]] = Array(capacity=raw_lines.length())
  for line in raw_lines {
    match self.highlight_cache.get(line) {
      Some(spans) => out.push(spans)
      None => {
        if self.highlight_cache.length() > 1024 {
          self.highlight_cache.clear()
        }
        let spans = highlight_line(self.language, line)
        self.highlight_cache[line] = spans
        out.push(spans)
      }
    }
  }
  out
}

///|
fn span_color(
  kind : SyntaxTokenKind,
  t : @ui_dsl.ThemeTokens,
) -> @ui_protocol.Color {
  match kind {
    SyntaxTokenKind::Keyword => t.accent_primary
    SyntaxTokenKind::TypeName => t.warning
    SyntaxTokenKind::StringLit => t.success
    SyntaxTokenKind::NumberLit => t.danger
    SyntaxTokenKind::Comment => t.text_muted
    SyntaxTokenKind::Punct => t.text_secondary
    SyntaxTokenKind::Plain => t.text_primary
  }
}

///|
/// Mount a multi-line syntax-highlighted code editor with line-number gutter,
/// multi-cursor support, undo/redo (`Ctrl+Z`/`Ctrl+Y`), and IME preedit display.
pub fn code_editor(
  state : CodeEditorState,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  height~ : @ui_protocol.Size = @ui_protocol.Size::Px(280.0),
  show_line_numbers~ : Bool = true,
  label~ : String = "Code Editor",
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let lines_memo = @ui_reactive.use_memo(fn() {
    let _ = state.version.get()
    let highlighted = state.highlighted_lines()
    let out : Array[(Int32, Array[SyntaxSpan])] = Array(
      capacity=highlighted.length(),
    )
    for i in 0..<highlighted.length() {
      out.push((i, highlighted[i]))
    }
    out
  })
  let lines_view = @ui_dsl.for_each(
    fn() { lines_memo.get() },
    key=fn(entry) { entry.0 },
    fn(entry) {
      let (line_idx, spans) = entry
      let row_children : Array[@ui_dsl.Node] = []
      if show_line_numbers {
        row_children.push(
          @ui_dsl.row(
            width=@ui_protocol.Size::Px(36.0),
            justify=@ui_protocol.Justify::End,
            padding=@ui_protocol.Edge::only(right=8.0),
            children=[
              @ui_dsl.text(
                "\{line_idx + 1}",
                size=t0.font_sm,
                color=t0.text_muted,
              ),
            ],
          ),
        )
      }
      for sp in spans {
        row_children.push(
          @ui_dsl.text(sp.text, size=t0.font_sm, color=span_color(sp.kind, t0)),
        )
      }
      @ui_dsl.row(width=@ui_protocol.Size::Fill, children=row_children)
    },
    gap=2.0,
  )
  let preedit_bar = @ui_dsl.show(fn() { state.preedit.get().length() > 0 }, fn() {
    @ui_dsl.text_dyn(
      fn() { "IME: \{state.preedit.get()}" },
      size=t0.font_xs,
      color=t0.accent_primary,
    )
  })
  let container = @ui_dsl.scroll_container(
    style=@ui_dsl.Style::of([
      @ui_dsl.width(width),
      @ui_dsl.height(height),
      @ui_dsl.pad(t0.space_sm),
      @ui_dsl.radius(t0.radius_md),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border) }),
    ]),
    test_id?,
    children=[lines_view, preedit_bar],
  )
  @ui_protocol.emit_set_semantics(container.id(), {
    role: Some(@ui_protocol.A11yRole::MultilineTextInput),
    label: Some(label),
    value: Some(state.text()),
    description: None,
    state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
  })
  let handler = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Text(content~, ..) =>
        state.insert_at_cursors(content)
      @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        modifiers~,
        ..
      ) => {
        let ctrl = (modifiers.to_int() & @ui_protocol.KEY_MOD_CTRL.to_int()) !=
          0
        if ctrl && key_code == @ui_protocol.KEY_Z {
          let _ = state.undo()
        } else if ctrl && key_code == @ui_protocol.KEY_Y {
          let _ = state.redo()
        } else if key_code == @ui_protocol.KEY_BACKSPACE {
          state.backspace_at_cursors()
        } else if key_code == @ui_protocol.KEY_ENTER {
          state.insert_at_cursors("\n")
        } else if key_code == @ui_protocol.KEY_TAB {
          state.insert_at_cursors("  ")
        }
      }
      _ => ()
    }
  })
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
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
  container
}
