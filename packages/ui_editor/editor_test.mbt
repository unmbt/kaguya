///|
test "PieceTable performs O(pieces) insert, delete, and line splitting accurately" {
  let pt = @ui_editor.PieceTable::new(initial="fn main {\n  println(\"hi\")\n}")
  assert_eq(pt.piece_count(), 1)
  pt.insert(10, "  let x = 1\n")
  assert_true(pt.piece_count() == 3)
  assert_eq(pt.lines().length(), 4)
  pt.delete(10, 12)
  assert_eq(pt.text(), "fn main {\n  println(\"hi\")\n}")
}

///|
test "CodeEditorState supports multi-cursor edits, undo/redo, IME commit, and MoonBit highlighting" {
  let ed = @ui_editor.CodeEditorState::new(
    initial="let a = 1\nlet b = 2",
    language=@ui_editor.SyntaxLanguage::MoonBit,
  )
  // Place two cursors at end of line 1 (offset 9) and end of line 2 (offset 19).
  ed.set_cursors([9, 19])
  ed.insert_at_cursors("0")
  assert_eq(ed.text(), "let a = 10\nlet b = 20")

  ed.backspace_at_cursors()
  assert_eq(ed.text(), "let a = 1\nlet b = 2")

  assert_true(ed.undo())
  assert_eq(ed.text(), "let a = 10\nlet b = 20")
  assert_true(ed.redo())
  assert_eq(ed.text(), "let a = 1\nlet b = 2")

  // IME preedit & commit.
  ed.set_preedit("huiye")
  ed.commit_preedit("辉夜")
  assert_true(ed.text().contains("辉夜"))

  // MoonBit syntax highlighting classifies keywords, types, numbers, strings, comments.
  let spans = @ui_editor.highlight_line(
    @ui_editor.SyntaxLanguage::MoonBit,
    "pub fn foo() -> Node { let n = 42 // hi",
  )
  let kinds = spans.map(fn(s) { s.kind })
  assert_true(kinds.contains(@ui_editor.SyntaxTokenKind::Keyword))
  assert_true(kinds.contains(@ui_editor.SyntaxTokenKind::TypeName))
  assert_true(kinds.contains(@ui_editor.SyntaxTokenKind::NumberLit))
  assert_true(kinds.contains(@ui_editor.SyntaxTokenKind::Comment))
}

///|
test "code_editor mounts with MultilineTextInput semantics" {
  @ui_protocol.reset_bridge()
  let mut saw_role = false
  @ui_protocol.set_direct_sink(fn(cmd) {
    if cmd is @ui_protocol.Command::SetSemantics(props~, ..) &&
      props.role == Some(@ui_protocol.A11yRole::MultilineTextInput) {
      saw_role = true
    }
  })
  let ed = @ui_editor.CodeEditorState::new(initial="let x = 1")
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_editor.code_editor(ed, test_id="code-ed")
  })
  assert_true(saw_role)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
