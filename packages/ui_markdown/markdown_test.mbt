///|
test "parse_markdown parses headings, inline spans, code blocks, lists, quotes, tables, and HR" {
  let doc =
    #|# Kaguya Title
    #|
    #|Hello **bold** and *italic* with `code` and [docs](https://kaguya.dev).
    #|
    #|```mbt
    #|let x = 42
    #|```
    #|
    #|- First
    #|- Second
    #|
    #|> Quoted line
    #|
    #|| Key | Val |
    #|| --- | --- |
    #|| a | 1 |
    #|
    #|---
  let blocks = @ui_markdown.parse_markdown(doc)
  assert_eq(blocks.length(), 7)
  assert_true(blocks[0] is @ui_markdown.MarkdownBlock::Heading(level=1, ..))
  assert_true(blocks[1] is @ui_markdown.MarkdownBlock::Paragraph(..))
  assert_eq(
    blocks[2],
    @ui_markdown.MarkdownBlock::CodeBlock(lang="mbt", code="let x = 42"),
  )
  assert_true(blocks[3] is @ui_markdown.MarkdownBlock::BulletList(..))
  assert_true(blocks[4] is @ui_markdown.MarkdownBlock::BlockQuote(..))
  assert_eq(
    blocks[5],
    @ui_markdown.MarkdownBlock::Table(headers=["Key", "Val"], rows=[["a", "1"]]),
  )
  assert_eq(blocks[6], @ui_markdown.MarkdownBlock::ThematicBreak)
}

///|
test "StreamingMarkdownState appends chunks incrementally without re-mounting settled blocks" {
  @ui_protocol.reset_bridge()
  let mut create_cmds = 0
  @ui_protocol.set_direct_sink(fn(cmd) {
    if cmd is @ui_protocol.Command::CreateNode(..) {
      create_cmds = create_cmds + 1
    }
  })
  let stream = @ui_markdown.StreamingMarkdownState::new()
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_markdown.streaming_markdown_view(stream, test_id="md-stream")
  })
  stream.append_chunk("# Intro\n\nFirst para")
  assert_eq(stream.settled_count(), 1)
  let after_block1 = create_cmds
  // Streaming more tokens inside the current paragraph does NOT add settled blocks!
  stream.append_chunk(" still streaming")
  assert_eq(stream.settled_count(), 1)
  // Closing paragraph and starting a code block settles block #1 cleanly.
  stream.append_chunk("\n\n```mbt\nfn f() {}\n```")
  assert_eq(stream.settled_count(), 2)
  assert_true(create_cmds > after_block1)
  stream.finish()
  assert_eq(stream.settled_count(), 3)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
