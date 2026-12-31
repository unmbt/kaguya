///|
/// Inline AST span inside a Markdown paragraph, heading, list item, or blockquote.
#derive(Eq, Debug)
pub(all) enum MarkdownInline {
  Text(String)
  Strong(String)
  Emphasis(String)
  Code(String)
  Link(label~ : String, url~ : String)
}

///|
/// Block-level Markdown AST node rendered directly to retained `ui_dsl.Node` trees.
#derive(Eq, Debug)
pub(all) enum MarkdownBlock {
  Heading(level~ : Int32, inlines~ : Array[MarkdownInline])
  Paragraph(inlines~ : Array[MarkdownInline])
  CodeBlock(lang~ : String, code~ : String)
  BulletList(items~ : Array[Array[MarkdownInline]])
  BlockQuote(inlines~ : Array[MarkdownInline])
  Table(headers~ : Array[String], rows~ : Array[Array[String]])
  ThematicBreak
}

///|
fn split_lines_md(src : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  for ch in src {
    if ch == '\n' {
      out.push(sb.to_string())
      sb.reset()
    } else if ch != '\r' {
      sb.write_char(ch)
    }
  }
  out.push(sb.to_string())
  out
}

///|
fn split_table_row(line : String) -> Array[String] {
  let trimmed = line.trim().to_owned()
  let chars = trimmed.to_array()
  let mut start = 0
  let mut end = chars.length()
  if start < end && chars[start] == '|' {
    start = start + 1
  }
  if end > start && chars[end - 1] == '|' {
    end = end - 1
  }
  let out : Array[String] = []
  let sb = StringBuilder()
  for i in start..<end {
    if chars[i] == '|' {
      out.push(sb.to_string().trim().to_owned())
      sb.reset()
    } else {
      sb.write_char(chars[i])
    }
  }
  out.push(sb.to_string().trim().to_owned())
  out
}

///|
fn is_table_divider(line : String) -> Bool {
  let trimmed = line.trim().to_owned()
  if !trimmed.contains("-") {
    return false
  }
  for ch in trimmed {
    if ch != '|' && ch != '-' && ch != ':' && ch != ' ' && ch != '\t' {
      return false
    }
  }
  true
}

///|
/// Parse inline Markdown formatting (`**bold**`, `*italic*`, `` `code` ``, `[label](url)`).
pub fn parse_inlines(text : String) -> Array[MarkdownInline] {
  let out : Array[MarkdownInline] = []
  let chars = text.to_array()
  let n = chars.length()
  let plain = StringBuilder()
  let flush_plain = fn() {
    let s = plain.to_string()
    if s.length() > 0 {
      out.push(MarkdownInline::Text(s))
      plain.reset()
    }
  }
  let mut i = 0
  while i < n {
    let ch = chars[i]
    // Inline code: `...`
    if ch == '`' {
      let mut j = i + 1
      while j < n && chars[j] != '`' {
        j = j + 1
      }
      if j < n {
        flush_plain()
        let sb = StringBuilder()
        for k in (i + 1)..<j {
          sb.write_char(chars[k])
        }
        out.push(MarkdownInline::Code(sb.to_string()))
        i = j + 1
        continue
      }
    }
    // Strong: **...**
    if ch == '*' && i + 1 < n && chars[i + 1] == '*' {
      let mut j = i + 2
      while j + 1 < n && !(chars[j] == '*' && chars[j + 1] == '*') {
        j = j + 1
      }
      if j + 1 < n {
        flush_plain()
        let sb = StringBuilder()
        for k in (i + 2)..<j {
          sb.write_char(chars[k])
        }
        out.push(MarkdownInline::Strong(sb.to_string()))
        i = j + 2
        continue
      }
    }
    // Emphasis: *...*
    if ch == '*' {
      let mut j = i + 1
      while j < n && chars[j] != '*' {
        j = j + 1
      }
      if j < n && j > i + 1 {
        flush_plain()
        let sb = StringBuilder()
        for k in (i + 1)..<j {
          sb.write_char(chars[k])
        }
        out.push(MarkdownInline::Emphasis(sb.to_string()))
        i = j + 1
        continue
      }
    }
    // Link: [label](url)
    if ch == '[' {
      let mut close_b = i + 1
      while close_b < n && chars[close_b] != ']' {
        close_b = close_b + 1
      }
      if close_b + 1 < n && chars[close_b + 1] == '(' {
        let mut close_p = close_b + 2
        while close_p < n && chars[close_p] != ')' {
          close_p = close_p + 1
        }
        if close_p < n {
          flush_plain()
          let lbl = StringBuilder()
          for k in (i + 1)..<close_b {
            lbl.write_char(chars[k])
          }
          let url = StringBuilder()
          for k in (close_b + 2)..<close_p {
            url.write_char(chars[k])
          }
          out.push(
            MarkdownInline::Link(label=lbl.to_string(), url=url.to_string()),
          )
          i = close_p + 1
          continue
        }
      }
    }
    plain.write_char(ch)
    i = i + 1
  }
  flush_plain()
  out
}

///|
/// Parse a Markdown document into block-level AST nodes (headings, fenced code blocks,
/// bullet lists, blockquotes, pipe tables, horizontal rules, and paragraphs).
pub fn parse_markdown(src : String) -> Array[MarkdownBlock] {
  let lines = split_lines_md(src)
  let blocks : Array[MarkdownBlock] = []
  let n = lines.length()
  let mut i = 0
  while i < n {
    let raw = lines[i]
    let trimmed = raw.trim().to_owned()
    if trimmed.length() == 0 {
      i = i + 1
      continue
    }
    // Fenced code block ```lang
    if trimmed.has_prefix("```") {
      let lang = if trimmed.length() > 3 {
        trimmed[3:].to_owned().trim().to_owned()
      } else {
        ""
      }
      i = i + 1
      let code_sb = StringBuilder()
      let mut first = true
      while i < n && !lines[i].trim().to_owned().has_prefix("```") {
        if !first {
          code_sb.write_char('\n')
        }
        code_sb.write_string(lines[i])
        first = false
        i = i + 1
      }
      if i < n {
        i = i + 1
      }
      blocks.push(MarkdownBlock::CodeBlock(lang~, code=code_sb.to_string()))
      continue
    }
    // Thematic break: --- / ***
    if trimmed == "---" || trimmed == "***" || trimmed == "___" {
      blocks.push(MarkdownBlock::ThematicBreak)
      i = i + 1
      continue
    }
    // Heading: #..######
    if trimmed.has_prefix("#") {
      let chars = trimmed.to_array()
      let mut level = 0
      while level < chars.length() && level < 6 && chars[level] == '#' {
        level = level + 1
      }
      if level > 0 && level < chars.length() && chars[level] == ' ' {
        let rest = trimmed[level + 1:].to_owned().trim().to_owned()
        blocks.push(MarkdownBlock::Heading(level~, inlines=parse_inlines(rest)))
        i = i + 1
        continue
      }
    }
    // Blockquote: > ...
    if trimmed.has_prefix(">") {
      let q_sb = StringBuilder()
      while i < n && lines[i].trim().to_owned().has_prefix(">") {
        let t = lines[i].trim().to_owned()
        let content = if t.length() > 1 {
          t[1:].to_owned().trim().to_owned()
        } else {
          ""
        }
        if q_sb.to_string().length() > 0 {
          q_sb.write_char(' ')
        }
        q_sb.write_string(content)
        i = i + 1
      }
      blocks.push(
        MarkdownBlock::BlockQuote(inlines=parse_inlines(q_sb.to_string())),
      )
      continue
    }
    // Pipe table: header row + |---| divider + body rows
    if trimmed.contains("|") && i + 1 < n && is_table_divider(lines[i + 1]) {
      let headers = split_table_row(trimmed)
      i = i + 2
      let rows : Array[Array[String]] = []
      while i < n && lines[i].trim().to_owned().contains("|") {
        rows.push(split_table_row(lines[i]))
        i = i + 1
      }
      blocks.push(MarkdownBlock::Table(headers~, rows~))
      continue
    }
    // Bullet list: - item or * item
    if trimmed.has_prefix("- ") || trimmed.has_prefix("* ") {
      let items : Array[Array[MarkdownInline]] = []
      while i < n {
        let lt = lines[i].trim().to_owned()
        if lt.has_prefix("- ") || lt.has_prefix("* ") {
          items.push(parse_inlines(lt[2:].to_owned()))
          i = i + 1
        } else {
          break
        }
      }
      blocks.push(MarkdownBlock::BulletList(items~))
      continue
    }
    // Paragraph: collect contiguous plain lines until blank or block starter.
    let p_sb = StringBuilder()
    while i < n {
      let lt = lines[i].trim().to_owned()
      if lt.length() == 0 ||
        lt.has_prefix("```") ||
        lt.has_prefix("#") ||
        lt.has_prefix(">") ||
        lt.has_prefix("- ") ||
        lt.has_prefix("* ") ||
        lt == "---" ||
        lt == "***" {
        break
      }
      if p_sb.to_string().length() > 0 {
        p_sb.write_char(' ')
      }
      p_sb.write_string(lt)
      i = i + 1
    }
    blocks.push(
      MarkdownBlock::Paragraph(inlines=parse_inlines(p_sb.to_string())),
    )
  }
  blocks
}

///|
/// Streaming Markdown state optimized for AI chat token streams:
/// Completed blocks are frozen in `settled_blocks` (never re-mounted or re-laid-out),
/// while only `tail_block` updates reactively on each streamed token chunk.
pub struct StreamingMarkdownState {
  mut full_buffer : String
  settled_blocks : @ui_reactive.Signal[Array[(Int32, MarkdownBlock)]]
  tail_block : @ui_reactive.Signal[MarkdownBlock?]
}

///|
/// Construct an empty `StreamingMarkdownState`.
pub fn StreamingMarkdownState::new(
  initial~ : String = "",
) -> StreamingMarkdownState {
  let st : StreamingMarkdownState = {
    full_buffer: "",
    settled_blocks: @ui_reactive.use_signal([]),
    tail_block: @ui_reactive.use_signal(None),
  }
  if initial.length() > 0 {
    st.append_chunk(initial)
  }
  st
}

///|
/// Append a streamed token chunk. Completed historical blocks remain untouched in place
/// (O(delta) reactive update to `tail_block` only unless a new block boundary closes).
pub fn StreamingMarkdownState::append_chunk(
  self : StreamingMarkdownState,
  chunk : String,
) -> Unit {
  if chunk.length() == 0 {
    return
  }
  self.full_buffer = self.full_buffer + chunk
  let parsed = parse_markdown(self.full_buffer)
  let total = parsed.length()
  @ui_reactive.batch(fn() {
    if total == 0 {
      self.tail_block.set(None)
      return
    }
    let settled_count = total - 1
    let cur_settled = self.settled_blocks.peek()
    if settled_count > cur_settled.length() {
      let next = cur_settled.copy()
      for idx in cur_settled.length()..<settled_count {
        next.push((idx, parsed[idx]))
      }
      self.settled_blocks.set(next)
    }
    self.tail_block.set(Some(parsed[total - 1]))
  })
}

///|
/// Finalize the stream, freezing the trailing block into `settled_blocks`.
pub fn StreamingMarkdownState::finish(self : StreamingMarkdownState) -> Unit {
  let parsed = parse_markdown(self.full_buffer)
  @ui_reactive.batch(fn() {
    let cur = self.settled_blocks.peek()
    if parsed.length() > cur.length() {
      let next = cur.copy()
      for idx in cur.length()..<parsed.length() {
        next.push((idx, parsed[idx]))
      }
      self.settled_blocks.set(next)
    }
    self.tail_block.set(None)
  })
}

///|
/// Clear the streaming buffer and all mounted blocks.
pub fn StreamingMarkdownState::reset(self : StreamingMarkdownState) -> Unit {
  self.full_buffer = ""
  @ui_reactive.batch(fn() {
    self.settled_blocks.set([])
    self.tail_block.set(None)
  })
}

///|
/// Return the number of permanently settled historical blocks.
pub fn StreamingMarkdownState::settled_count(
  self : StreamingMarkdownState,
) -> Int32 {
  self.settled_blocks.peek().length()
}

///|
fn render_inlines_row(
  inlines : Array[MarkdownInline],
  font_size : Float,
  base_weight : @ui_protocol.FontWeight,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let nodes : Array[@ui_dsl.Node] = []
  for span in inlines {
    match span {
      MarkdownInline::Text(s) =>
        nodes.push(
          @ui_dsl.text(
            s,
            size=font_size,
            weight=base_weight,
            color=t0.text_primary,
          ),
        )
      MarkdownInline::Strong(s) =>
        nodes.push(
          @ui_dsl.text(
            s,
            size=font_size,
            weight=@ui_protocol.FontWeight::Bold,
            color=t0.text_primary,
          ),
        )
      MarkdownInline::Emphasis(s) =>
        nodes.push(
          @ui_dsl.text(
            s,
            size=font_size,
            weight=@ui_protocol.FontWeight::Medium,
            color=t0.text_secondary,
          ),
        )
      MarkdownInline::Code(s) =>
        nodes.push(
          @ui_dsl.row(
            padding=@ui_protocol.Edge::symmetric(vertical=2.0, horizontal=6.0),
            bg=t0.bg_surface_secondary,
            border_width=1.0,
            border_color=t0.border_subtle,
            radius=4.0,
            children=[
              @ui_dsl.text(
                s,
                size=font_size - (1.0 : Float),
                weight=@ui_protocol.FontWeight::Medium,
                color=t0.text_primary,
              ),
            ],
          ),
        )
      MarkdownInline::Link(label~, ..) =>
        nodes.push(
          @ui_dsl.text(
            label,
            size=font_size,
            weight=@ui_protocol.FontWeight::Medium,
            color=t0.accent_primary,
          ),
        )
    }
  }
  @ui_dsl.row(
    gap=4.0,
    flex_wrap=@ui_protocol.FlexWrap::Wrap,
    align=@ui_protocol.Align::Center,
    children=nodes,
  )
}

///|
/// Render a single `MarkdownBlock` AST node directly to a theme-aware `@ui_dsl.Node`.
pub fn render_markdown_block(block : MarkdownBlock) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  match block {
    MarkdownBlock::Heading(level~, inlines~) => {
      let sz : Float = match level {
        1 => t0.font_xl
        2 => t0.font_lg
        _ => t0.font_md + (2.0 : Float)
      }
      let n = render_inlines_row(inlines, sz, @ui_protocol.FontWeight::Bold)
      @ui_dsl.with_semantics(n, role=@ui_protocol.A11yRole::Heading)
    }
    MarkdownBlock::Paragraph(inlines~) =>
      render_inlines_row(inlines, t0.font_md, @ui_protocol.FontWeight::Regular)
    MarkdownBlock::CodeBlock(lang~, code~) => {
      let children : Array[@ui_dsl.Node] = []
      if lang.length() > 0 {
        children.push(@ui_dsl.text(lang, size=t0.font_xs, color=t0.text_muted))
      }
      children.push(@ui_dsl.text(code, size=t0.font_sm, color=t0.text_primary))
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad(t0.space_md),
          @ui_dsl.gap(4.0),
          @ui_dsl.radius(t0.radius_md),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
        ]),
        children~,
      )
    }
    MarkdownBlock::BulletList(items~) => {
      let rows : Array[@ui_dsl.Node] = []
      for item in items {
        rows.push(
          @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Start, children=[
            @ui_dsl.text("•", size=t0.font_md, color=t0.text_muted),
            render_inlines_row(
              item,
              t0.font_md,
              @ui_protocol.FontWeight::Regular,
            ),
          ]),
        )
      }
      @ui_dsl.column(
        gap=4.0,
        padding=@ui_protocol.Edge::only(left=8.0),
        children=rows,
      )
    }
    MarkdownBlock::BlockQuote(inlines~) =>
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad_xy(12.0, 8.0),
          @ui_dsl.gap(10.0),
          @ui_dsl.align(@ui_protocol.Align::Stretch),
          @ui_dsl.radius(t0.radius_sm),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
        ]),
        children=[
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(3.0),
              @ui_dsl.min_height(@ui_protocol.Size::Px(18.0)),
              @ui_dsl.radius(2.0),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
            ]),
          ),
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
            ]),
            children=[
              render_inlines_row(
                inlines,
                t0.font_md,
                @ui_protocol.FontWeight::Regular,
              ),
            ],
          ),
        ],
      )
    MarkdownBlock::Table(headers~, rows~) => {
      let all_rows : Array[@ui_dsl.Node] = []
      let h_cells : Array[@ui_dsl.Node] = []
      for h in headers {
        h_cells.push(
          @ui_dsl.row(
            flex_grow=1.0,
            padding=@ui_protocol.Edge::symmetric(vertical=6.0, horizontal=8.0),
            bg=t0.bg_surface_secondary,
            children=[
              @ui_dsl.text(
                h,
                size=t0.font_sm,
                weight=@ui_protocol.FontWeight::SemiBold,
                color=t0.text_primary,
              ),
            ],
          ),
        )
      }
      all_rows.push(
        @ui_dsl.row(width=@ui_protocol.Size::Fill, children=h_cells),
      )
      for r in rows {
        let cells : Array[@ui_dsl.Node] = []
        for c in r {
          cells.push(
            @ui_dsl.row(
              flex_grow=1.0,
              padding=@ui_protocol.Edge::symmetric(vertical=6.0, horizontal=8.0),
              children=[@ui_dsl.text(c, size=t0.font_sm, color=t0.text_primary)],
            ),
          )
        }
        all_rows.push(
          @ui_dsl.row(width=@ui_protocol.Size::Fill, children=cells),
        )
      }
      @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        border_width=1.0,
        border_color=t0.border_subtle,
        radius=t0.radius_sm,
        children=all_rows,
      )
    }
    MarkdownBlock::ThematicBreak =>
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Px(1.0),
        bg=t0.border,
        children=[],
      )
  }
}

///|
/// Mount a streaming Markdown view backed by `StreamingMarkdownState`.
/// Historical blocks are keyed by stable block index and never re-mounted during token streaming.
pub fn streaming_markdown_view(
  state : StreamingMarkdownState,
  test_id? : String,
) -> @ui_dsl.Node {
  let settled_list = @ui_dsl.for_each(
    fn() { state.settled_blocks.get() },
    key=fn(entry) { entry.0 },
    fn(entry) { render_markdown_block(entry.1) },
    gap=8.0,
  )
  let tail_host = @ui_dsl.show(fn() { state.tail_block.get() is Some(_) }, fn() {
    match state.tail_block.peek() {
      Some(blk) => render_markdown_block(blk)
      None => @ui_dsl.column(children=[])
    }
  })
  @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, test_id?, children=[
    settled_list, tail_host,
  ])
}

///|
/// Mount a reactive Markdown document from a `Signal[String]`.
pub fn markdown_view(
  source : @ui_reactive.Signal[String],
  test_id? : String,
) -> @ui_dsl.Node {
  let blocks = @ui_reactive.use_memo(fn() {
    let parsed = parse_markdown(source.get())
    let indexed : Array[(Int32, MarkdownBlock)] = Array(
      capacity=parsed.length(),
    )
    for i in 0..<parsed.length() {
      indexed.push((i, parsed[i]))
    }
    indexed
  })
  @ui_dsl.for_each(
    fn() { blocks.get() },
    key=fn(entry) { entry.0 },
    fn(entry) { render_markdown_block(entry.1) },
    gap=8.0,
    test_id?,
  )
}
