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

///|
test "Phase 21B: ui_markdown parses OrderedList and invokes on_link_click on Link click" {
  let blocks = @ui_markdown.parse_markdown(
    "1. First [Kaguya](https://kaguya.dev)\n2. Second item\n",
  )
  assert_eq(blocks.length(), 1)
  match blocks[0] {
    @ui_markdown.MarkdownBlock::OrderedList(items~, start~) => {
      assert_eq(start, 1)
      assert_eq(items.length(), 2)
    }
    _ => assert_true(false)
  }

  @ui_protocol.reset_bridge()
  let link_ids : Array[UInt32] = []
  let click_h : Map[UInt32, @ui_protocol.HandlerId] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetSemantics(id~, props~) =>
        if props.role == Some(@ui_protocol.A11yRole::Link) {
          link_ids.push(id.value)
        }
      @ui_protocol.Command::BindEvent(
        id~,
        kind=@ui_protocol.EventKind::Click,
        handler_id~,
      ) => click_h[id.value] = handler_id
      _ => ()
    }
  })
  let clicked_urls : Array[String] = []
  let src = @ui_reactive.use_signal("1. Visit [Kaguya](https://kaguya.dev)")
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_markdown.markdown_view(src, on_link_click=fn(u) {
      clicked_urls.push(u)
    })
  })
  assert_eq(link_ids.length(), 1)
  let hid = click_h.get(link_ids[0]).unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        x=5.0,
        y=5.0,
        local_x=2.0,
        local_y=2.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(clicked_urls, ["https://kaguya.dev"])
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Audit regression: markdown_view & streaming_markdown_view update reactively and guard huge ordered list numbers" {
  @ui_protocol.reset_bridge()
  let texts : Array[String] = []
  @ui_protocol.set_direct_sink(fn(cmd) {
    if cmd is @ui_protocol.Command::SetText(content~, ..) {
      texts.push(content)
    }
  })

  // Huge ordered list number must not overflow Int32
  let big_blocks = @ui_markdown.parse_markdown("999999999999999. Huge")
  assert_true(big_blocks.length() == 1)

  let src = @ui_reactive.use_signal("# First")
  let stream_st = @ui_markdown.StreamingMarkdownState::new()
  stream_st.append_chunk("Hello")
  let stream_fade = @ui_markdown.StreamingMarkdownState::new()
  stream_fade.append_chunk("AI")
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_markdown.markdown_view(src, test_id="md-dyn"),
      @ui_markdown.streaming_markdown_view(
        stream_st,
        char_fade_in=false,
        test_id="md-stream",
      ),
      @ui_markdown.streaming_markdown_view(
        stream_fade,
        char_fade_in=true,
        test_id="md-stream-fade",
      ),
    ])
  })
  assert_true(texts.contains("First"))
  assert_true(texts.contains("Hello"))
  assert_true(texts.contains("A"))
  assert_true(texts.contains("I"))

  // Mutate both sources -> both markdown_view and streaming tails must re-render!
  src.set("## Second")
  stream_st.append_chunk(" world!")
  stream_fade.append_chunk("!")
  assert_true(texts.contains("Second"))
  assert_true(texts.contains("Hello world!"))
  assert_true(texts.contains("!"))

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "Bucket 1: StreamingMarkdownState incremental parser keeps tail_buffer bounded and matches parse_markdown" {
  let stream = @ui_markdown.StreamingMarkdownState::new()
  // Stream 40 blocks token-by-token (headings, paragraphs, fenced code, ordered list, pipe table)
  for i in 0..<20 {
    stream.append_chunk("## Section \{i}\n\nParagraph ")
    stream.append_chunk("body for **item \{i}** with `code`.\n\n")
  }
  stream.append_chunk("```mbt\nlet x = ")
  stream.append_chunk("42\n```\n\n")
  stream.append_chunk("| A | B |\n")
  stream.append_chunk("| --- | --- |\n| 1 | 2 |\n\n")
  stream.append_chunk("1. First\n2. Second")

  // Historical blocks settled incrementally -> tail buffer remains bounded to the last block only!
  assert_true(stream.settled_count() >= 42)
  assert_true(stream.tail_buffer_len() < 120)
  assert_true(stream.source_text().length() > 1000)

  stream.finish()
  assert_eq(stream.tail_buffer_len(), 0)
  let expected = @ui_markdown.parse_markdown(stream.source_text())
  let settled = stream.settled_blocks.peek()
  assert_eq(settled.length(), expected.length())
  for i in 0..<expected.length() {
    assert_eq(settled[i].0, i)
    assert_eq(settled[i].1, expected[i])
  }
}
