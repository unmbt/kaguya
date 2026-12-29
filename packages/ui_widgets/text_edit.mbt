///|
/// Immutable editing snapshot stored on the undo/redo history stacks.
#derive(Eq, Debug)
pub(all) struct TextEditSnapshot {
  text : String
  caret : Int32
  anchor : Int32
}

///|
/// High-level outcome produced by applying a keyboard event to `TextEditState`.
#derive(Eq, Debug)
pub(all) enum TextKeyAction {
  Ignored
  CursorMoved
  TextChanged
  Submit
}

///|
/// Stateful Unicode-safe text editor model supporting single-line and multiline editing,
/// anchor/caret selection, word navigation, clipboard cut/copy/paste, and bounded undo/redo.
pub struct TextEditState {
  mut text : String
  mut caret : Int32
  mut anchor : Int32
  undo_stack : Array[TextEditSnapshot]
  redo_stack : Array[TextEditSnapshot]
  max_history : Int32
  multiline : Bool
  mut preferred_col : Int32
}

///|
fn string_to_chars(s : String) -> Array[Char] {
  let out : Array[Char] = Array(capacity=s.length())
  for ch in s {
    out.push(ch)
  }
  out
}

///|
fn chars_slice_to_string(
  chars : Array[Char],
  start : Int32,
  end : Int32,
) -> String {
  if end <= start {
    return ""
  }
  let sb = StringBuilder(capacity=end - start)
  for i in start..<end {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn clamp_pos(pos : Int32, len : Int32) -> Int32 {
  if pos < 0 {
    0
  } else if pos > len {
    len
  } else {
    pos
  }
}

///|
fn is_word_char(ch : Char) -> Bool {
  let cp = ch.to_int()
  (cp >= 'a'.to_int() && cp <= 'z'.to_int()) ||
  (cp >= 'A'.to_int() && cp <= 'Z'.to_int()) ||
  (cp >= '0'.to_int() && cp <= '9'.to_int()) ||
  ch == '_' ||
  cp > 127
}

///|
fn is_wide_glyph_char(ch : Char) -> Bool {
  let cp = ch.to_int()
  (cp >= 0x1100 && cp <= 0x115F) ||
  (cp >= 0x2E80 && cp <= 0xA4CF) ||
  (cp >= 0xAC00 && cp <= 0xD7A3) ||
  (cp >= 0xF900 && cp <= 0xFAFF) ||
  (cp >= 0xFF01 && cp <= 0xFF60) ||
  (cp >= 0x1F300 && cp <= 0x1FAFF)
}

///|
fn normalize_insert_text(raw : String, multiline : Bool) -> String {
  let sb = StringBuilder(capacity=raw.length())
  let chars = string_to_chars(raw)
  let len = chars.length()
  let mut i = 0
  while i < len {
    let ch = chars[i]
    if ch == '\r' {
      if multiline {
        sb.write_char('\n')
      }
      if i + 1 < len && chars[i + 1] == '\n' {
        i = i + 2
        continue
      }
    } else if ch == '\n' {
      if multiline {
        sb.write_char('\n')
      }
    } else {
      sb.write_char(ch)
    }
    i = i + 1
  }
  sb.to_string()
}

///|
/// Create a new `TextEditState` positioned at the end of `initial`.
pub fn TextEditState::new(
  initial~ : String = "",
  multiline~ : Bool = false,
  max_history~ : Int32 = 128,
) -> TextEditState {
  let norm = normalize_insert_text(initial, multiline)
  let len = string_to_chars(norm).length()
  let cap = if max_history < 1 { 1 } else { max_history }
  {
    text: norm,
    caret: len,
    anchor: len,
    undo_stack: [],
    redo_stack: [],
    max_history: cap,
    multiline,
    preferred_col: -1,
  }
}

///|
/// Return the current text contents.
pub fn TextEditState::text(self : TextEditState) -> String {
  self.text
}

///|
/// Return the current Unicode character index of the caret.
pub fn TextEditState::caret(self : TextEditState) -> Int32 {
  self.caret
}

///|
/// Return the current selection anchor character index.
pub fn TextEditState::anchor(self : TextEditState) -> Int32 {
  self.anchor
}

///|
/// Return the ordered selection range `(start, end)` where `start <= end`.
pub fn TextEditState::selection_range(self : TextEditState) -> (Int32, Int32) {
  if self.anchor <= self.caret {
    (self.anchor, self.caret)
  } else {
    (self.caret, self.anchor)
  }
}

///|
/// Return true when a non-empty text selection is active.
pub fn TextEditState::has_selection(self : TextEditState) -> Bool {
  self.anchor != self.caret
}

///|
/// Return the currently selected substring (empty when no selection is active).
pub fn TextEditState::selected_text(self : TextEditState) -> String {
  let (lo, hi) = self.selection_range()
  if lo == hi {
    return ""
  }
  let chars = string_to_chars(self.text)
  chars_slice_to_string(
    chars,
    clamp_pos(lo, chars.length()),
    clamp_pos(hi, chars.length()),
  )
}

///|
/// Return the total number of lines (`>= 1`).
pub fn TextEditState::line_count(self : TextEditState) -> Int32 {
  let mut lines = 1
  for ch in self.text {
    if ch == '\n' {
      lines = lines + 1
    }
  }
  lines
}

///|
/// Return the 0-based `(line, column)` position of the caret.
pub fn TextEditState::line_col(self : TextEditState) -> (Int32, Int32) {
  let chars = string_to_chars(self.text)
  let limit = clamp_pos(self.caret, chars.length())
  let mut line = 0
  let mut col = 0
  for i in 0..<limit {
    if chars[i] == '\n' {
      line = line + 1
      col = 0
    } else {
      col = col + 1
    }
  }
  (line, col)
}

///|
/// Return whether an undo snapshot is available.
pub fn TextEditState::can_undo(self : TextEditState) -> Bool {
  self.undo_stack.length() > 0
}

///|
/// Return whether a redo snapshot is available.
pub fn TextEditState::can_redo(self : TextEditState) -> Bool {
  self.redo_stack.length() > 0
}

///|
fn TextEditState::push_undo(self : TextEditState) -> Unit {
  if self.undo_stack.length() >= self.max_history {
    let _ = self.undo_stack.remove(0)
  }
  self.undo_stack.push({
    text: self.text,
    caret: self.caret,
    anchor: self.anchor,
  })
  self.redo_stack.clear()
}

///|
/// Synchronize editor state if the backing reactive `Signal[String]` was mutated externally.
pub fn TextEditState::sync_external(
  self : TextEditState,
  next_text : String,
) -> Unit {
  if self.text == next_text {
    return
  }
  let old_len = string_to_chars(self.text).length()
  let new_len = string_to_chars(next_text).length()
  let was_at_end = self.caret == old_len && self.anchor == old_len
  self.text = next_text
  if was_at_end {
    self.caret = new_len
    self.anchor = new_len
  } else {
    self.caret = clamp_pos(self.caret, new_len)
    self.anchor = clamp_pos(self.anchor, new_len)
  }
  self.preferred_col = -1
}

///|
/// Place the caret at `pos` (clamped to text bounds), optionally extending the selection anchor.
pub fn TextEditState::set_caret(
  self : TextEditState,
  pos : Int32,
  select~ : Bool = false,
) -> Unit {
  let len = string_to_chars(self.text).length()
  let next = clamp_pos(pos, len)
  self.caret = next
  if !select {
    self.anchor = next
  }
  self.preferred_col = -1
}

///|
/// Select the entire text buffer.
pub fn TextEditState::select_all(self : TextEditState) -> Unit {
  let len = string_to_chars(self.text).length()
  self.anchor = 0
  self.caret = len
  self.preferred_col = -1
}

///|
/// Insert `raw` at the caret (replacing any active selection) and push an undo snapshot.
/// Returns `true` if the buffer changed.
pub fn TextEditState::insert_text(self : TextEditState, raw : String) -> Bool {
  let normalized = normalize_insert_text(raw, self.multiline)
  let (lo, hi) = self.selection_range()
  if normalized.length() == 0 && lo == hi {
    return false
  }
  self.push_undo()
  let chars = string_to_chars(self.text)
  let ins = string_to_chars(normalized)
  let len = chars.length()
  let start = clamp_pos(lo, len)
  let end = clamp_pos(hi, len)
  let sb = StringBuilder(capacity=len - (end - start) + ins.length())
  for i in 0..<start {
    sb.write_char(chars[i])
  }
  for ch in ins {
    sb.write_char(ch)
  }
  for i in end..<len {
    sb.write_char(chars[i])
  }
  self.text = sb.to_string()
  let next_caret = start + ins.length()
  self.caret = next_caret
  self.anchor = next_caret
  self.preferred_col = -1
  true
}

///|
fn prev_word_boundary(chars : Array[Char], pos : Int32) -> Int32 {
  let mut i = clamp_pos(pos, chars.length())
  if i == 0 {
    return 0
  }
  while i > 0 && !is_word_char(chars[i - 1]) {
    i = i - 1
  }
  while i > 0 && is_word_char(chars[i - 1]) {
    i = i - 1
  }
  i
}

///|
fn next_word_boundary(chars : Array[Char], pos : Int32) -> Int32 {
  let len = chars.length()
  let mut i = clamp_pos(pos, len)
  if i >= len {
    return len
  }
  while i < len && !is_word_char(chars[i]) {
    i = i + 1
  }
  while i < len && is_word_char(chars[i]) {
    i = i + 1
  }
  i
}

///|
fn line_start_pos(chars : Array[Char], pos : Int32) -> Int32 {
  let mut i = clamp_pos(pos, chars.length())
  while i > 0 && chars[i - 1] != '\n' {
    i = i - 1
  }
  i
}

///|
fn line_end_pos(chars : Array[Char], pos : Int32) -> Int32 {
  let len = chars.length()
  let mut i = clamp_pos(pos, len)
  while i < len && chars[i] != '\n' {
    i = i + 1
  }
  i
}

///|
fn TextEditState::delete_range(
  self : TextEditState,
  lo : Int32,
  hi : Int32,
) -> Bool {
  let chars = string_to_chars(self.text)
  let len = chars.length()
  let start = clamp_pos(lo, len)
  let end = clamp_pos(hi, len)
  if end <= start {
    return false
  }
  self.push_undo()
  let sb = StringBuilder(capacity=len - (end - start))
  for i in 0..<start {
    sb.write_char(chars[i])
  }
  for i in end..<len {
    sb.write_char(chars[i])
  }
  self.text = sb.to_string()
  self.caret = start
  self.anchor = start
  self.preferred_col = -1
  true
}

///|
/// Delete the active selection, or the character/word immediately before the caret.
pub fn TextEditState::backspace(
  self : TextEditState,
  word~ : Bool = false,
) -> Bool {
  let (lo, hi) = self.selection_range()
  if lo != hi {
    return self.delete_range(lo, hi)
  }
  if self.caret <= 0 {
    return false
  }
  let chars = string_to_chars(self.text)
  let target = if word {
    prev_word_boundary(chars, self.caret)
  } else {
    self.caret - 1
  }
  self.delete_range(target, self.caret)
}

///|
/// Delete the active selection, or the character/word immediately after the caret.
pub fn TextEditState::delete_forward(
  self : TextEditState,
  word~ : Bool = false,
) -> Bool {
  let (lo, hi) = self.selection_range()
  if lo != hi {
    return self.delete_range(lo, hi)
  }
  let chars = string_to_chars(self.text)
  if self.caret >= chars.length() {
    return false
  }
  let target = if word {
    next_word_boundary(chars, self.caret)
  } else {
    self.caret + 1
  }
  self.delete_range(self.caret, target)
}

///|
/// Move the caret one character or word to the left.
pub fn TextEditState::move_left(
  self : TextEditState,
  select~ : Bool = false,
  word~ : Bool = false,
) -> Unit {
  let chars = string_to_chars(self.text)
  if !select && self.has_selection() && !word {
    let (lo, _) = self.selection_range()
    self.caret = lo
    self.anchor = lo
    self.preferred_col = -1
    return
  }
  let next = if word {
    prev_word_boundary(chars, self.caret)
  } else {
    clamp_pos(self.caret - 1, chars.length())
  }
  self.caret = next
  if !select {
    self.anchor = next
  }
  self.preferred_col = -1
}

///|
/// Move the caret one character or word to the right.
pub fn TextEditState::move_right(
  self : TextEditState,
  select~ : Bool = false,
  word~ : Bool = false,
) -> Unit {
  let chars = string_to_chars(self.text)
  if !select && self.has_selection() && !word {
    let (_, hi) = self.selection_range()
    self.caret = hi
    self.anchor = hi
    self.preferred_col = -1
    return
  }
  let next = if word {
    next_word_boundary(chars, self.caret)
  } else {
    clamp_pos(self.caret + 1, chars.length())
  }
  self.caret = next
  if !select {
    self.anchor = next
  }
  self.preferred_col = -1
}

///|
/// Move the caret up one line in multiline buffers, preserving preferred column.
pub fn TextEditState::move_up(
  self : TextEditState,
  select~ : Bool = false,
) -> Unit {
  let chars = string_to_chars(self.text)
  let cur_line_start = line_start_pos(chars, self.caret)
  let cur_col = self.caret - cur_line_start
  let target_col = if self.preferred_col >= 0 {
    self.preferred_col
  } else {
    self.preferred_col = cur_col
    cur_col
  }
  let next = if cur_line_start == 0 {
    0
  } else {
    let prev_end = cur_line_start - 1
    let prev_start = line_start_pos(chars, prev_end)
    let prev_len = prev_end - prev_start
    prev_start + (if target_col < prev_len { target_col } else { prev_len })
  }
  self.caret = next
  if !select {
    self.anchor = next
  }
}

///|
/// Move the caret down one line in multiline buffers, preserving preferred column.
pub fn TextEditState::move_down(
  self : TextEditState,
  select~ : Bool = false,
) -> Unit {
  let chars = string_to_chars(self.text)
  let len = chars.length()
  let cur_line_start = line_start_pos(chars, self.caret)
  let cur_line_end = line_end_pos(chars, self.caret)
  let cur_col = self.caret - cur_line_start
  let target_col = if self.preferred_col >= 0 {
    self.preferred_col
  } else {
    self.preferred_col = cur_col
    cur_col
  }
  let next = if cur_line_end >= len {
    len
  } else {
    let next_start = cur_line_end + 1
    let next_end = line_end_pos(chars, next_start)
    let next_len = next_end - next_start
    next_start + (if target_col < next_len { target_col } else { next_len })
  }
  self.caret = next
  if !select {
    self.anchor = next
  }
}

///|
/// Move the caret to the start of the current line (or document start when `doc=true`).
pub fn TextEditState::move_home(
  self : TextEditState,
  select~ : Bool = false,
  doc~ : Bool = false,
) -> Unit {
  let next = if doc {
    0
  } else {
    line_start_pos(string_to_chars(self.text), self.caret)
  }
  self.caret = next
  if !select {
    self.anchor = next
  }
  self.preferred_col = -1
}

///|
/// Move the caret to the end of the current line (or document end when `doc=true`).
pub fn TextEditState::move_end(
  self : TextEditState,
  select~ : Bool = false,
  doc~ : Bool = false,
) -> Unit {
  let chars = string_to_chars(self.text)
  let next = if doc { chars.length() } else { line_end_pos(chars, self.caret) }
  self.caret = next
  if !select {
    self.anchor = next
  }
  self.preferred_col = -1
}

///|
/// Copy the selected substring to the active clipboard backend and return it.
pub fn TextEditState::copy(self : TextEditState) -> String {
  let sel = self.selected_text()
  if sel.length() > 0 {
    @ui_protocol.clipboard_set_text(sel)
  }
  sel
}

///|
/// Copy the selected substring to the active clipboard backend and delete it.
pub fn TextEditState::cut(self : TextEditState) -> String {
  let sel = self.copy()
  if sel.length() > 0 {
    let (lo, hi) = self.selection_range()
    let _ = self.delete_range(lo, hi)
  }
  sel
}

///|
/// Paste plain text from the active clipboard backend at the caret (replacing selection).
pub fn TextEditState::paste(self : TextEditState) -> Bool {
  let clip = @ui_protocol.clipboard_get_text()
  if clip.length() == 0 {
    return false
  }
  self.insert_text(clip)
}

///|
/// Revert to the previous editing snapshot on the undo stack.
pub fn TextEditState::undo(self : TextEditState) -> Bool {
  match self.undo_stack.pop() {
    Some(prev) => {
      self.redo_stack.push({
        text: self.text,
        caret: self.caret,
        anchor: self.anchor,
      })
      self.text = prev.text
      self.caret = prev.caret
      self.anchor = prev.anchor
      self.preferred_col = -1
      true
    }
    None => false
  }
}

///|
/// Re-apply the most recently undone editing snapshot.
pub fn TextEditState::redo(self : TextEditState) -> Bool {
  match self.redo_stack.pop() {
    Some(next) => {
      self.undo_stack.push({
        text: self.text,
        caret: self.caret,
        anchor: self.anchor,
      })
      self.text = next.text
      self.caret = next.caret
      self.anchor = next.anchor
      self.preferred_col = -1
      true
    }
    None => false
  }
}

///|
/// Estimate a character index from a local pointer `(local_x, local_y)` hit inside a text box.
pub fn TextEditState::hit_test_approx(
  self : TextEditState,
  local_x : Float,
  local_y : Float,
  font_size : Float,
  pad_x : Float,
  pad_y : Float,
) -> Int32 {
  let chars = string_to_chars(self.text)
  let len = chars.length()
  if len == 0 {
    return 0
  }
  let rel_x = if local_x > pad_x { local_x - pad_x } else { (0.0 : Float) }
  let rel_y = if local_y > pad_y { local_y - pad_y } else { (0.0 : Float) }
  let line_h = font_size * (1.25 : Float)
  let target_line = if self.multiline && line_h > (0.0 : Float) {
    (rel_y / line_h).to_int()
  } else {
    0
  }
  let mut line_idx = 0
  let mut line_start = 0
  let mut i = 0
  while i < len && line_idx < target_line {
    if chars[i] == '\n' {
      line_idx = line_idx + 1
      line_start = i + 1
    }
    i = i + 1
  }
  let mut cx : Float = 0.0
  let mut pos = line_start
  while pos < len && chars[pos] != '\n' {
    let adv = if is_wide_glyph_char(chars[pos]) {
      font_size
    } else {
      font_size * (0.58 : Float)
    }
    if rel_x < cx + adv * (0.5 : Float) {
      return pos
    }
    cx = cx + adv
    pos = pos + 1
  }
  pos
}

///|
/// Handle a `KeyDown` event (navigation, selection, clipboard, undo/redo, editing, submit).
pub fn TextEditState::handle_key(
  self : TextEditState,
  key_code : UInt32,
  modifiers : Byte,
  read_only~ : Bool = false,
) -> TextKeyAction {
  let m = modifiers.to_int()
  let shift = (m & @ui_protocol.KEY_MOD_SHIFT.to_int()) != 0
  let ctrl = (
      m &
      (@ui_protocol.KEY_MOD_CTRL.to_int() | @ui_protocol.KEY_MOD_META.to_int())
    ) !=
    0
  // Normalize lowercase ASCII letter key codes (`'a'..'z'`) to uppercase VK codes (`'A'..'Z'`).
  let vk = if key_code >= 97U && key_code <= 122U {
    key_code - 32U
  } else {
    key_code
  }
  if ctrl {
    if vk == @ui_protocol.KEY_A {
      self.select_all()
      return CursorMoved
    } else if vk == @ui_protocol.KEY_C {
      let _ = self.copy()
      return Ignored
    } else if vk == @ui_protocol.KEY_X {
      if read_only {
        return Ignored
      }
      return if self.cut().length() > 0 { TextChanged } else { Ignored }
    } else if vk == @ui_protocol.KEY_V {
      if read_only {
        return Ignored
      }
      return if self.paste() { TextChanged } else { Ignored }
    } else if vk == @ui_protocol.KEY_Z {
      if read_only {
        return Ignored
      }
      let ok = if shift { self.redo() } else { self.undo() }
      return if ok { TextChanged } else { Ignored }
    } else if vk == @ui_protocol.KEY_Y {
      if read_only {
        return Ignored
      }
      return if self.redo() { TextChanged } else { Ignored }
    } else if vk == @ui_protocol.KEY_ENTER {
      return Submit
    }
  }
  if vk == @ui_protocol.KEY_LEFT {
    self.move_left(select=shift, word=ctrl)
    CursorMoved
  } else if vk == @ui_protocol.KEY_RIGHT {
    self.move_right(select=shift, word=ctrl)
    CursorMoved
  } else if vk == @ui_protocol.KEY_UP {
    if self.multiline {
      self.move_up(select=shift)
    } else {
      self.move_home(select=shift)
    }
    CursorMoved
  } else if vk == @ui_protocol.KEY_DOWN {
    if self.multiline {
      self.move_down(select=shift)
    } else {
      self.move_end(select=shift)
    }
    CursorMoved
  } else if vk == @ui_protocol.KEY_HOME {
    self.move_home(select=shift, doc=ctrl)
    CursorMoved
  } else if vk == @ui_protocol.KEY_END {
    self.move_end(select=shift, doc=ctrl)
    CursorMoved
  } else if vk == @ui_protocol.KEY_BACKSPACE {
    if read_only {
      return Ignored
    }
    if self.backspace(word=ctrl) {
      TextChanged
    } else {
      Ignored
    }
  } else if vk == @ui_protocol.KEY_DELETE {
    if read_only {
      return Ignored
    }
    if self.delete_forward(word=ctrl) {
      TextChanged
    } else {
      Ignored
    }
  } else if vk == @ui_protocol.KEY_ENTER {
    if self.multiline {
      if read_only {
        return Ignored
      }
      if self.insert_text("\n") {
        TextChanged
      } else {
        Ignored
      }
    } else {
      Submit
    }
  } else if vk == @ui_protocol.KEY_TAB && self.multiline && !read_only {
    if self.insert_text("  ") {
      TextChanged
    } else {
      Ignored
    }
  } else {
    Ignored
  }
}
