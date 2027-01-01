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
  OrderedList(items~ : Array[Array[MarkdownInline]], start~ : Int32)
  BlockQuote(inlines~ : Array[MarkdownInline])
  Table(headers~ : Array[String], rows~ : Array[Array[String]])
  ThematicBreak
}

///|
fn parse_ordered_list_prefix(trimmed : String) -> (Int32, String)? {
  let chars = trimmed.to_array()
  let n = chars.length()
  let mut i = 0
  let mut num = 0
  while i < n && chars[i] >= '0' && chars[i] <= '9' {
    if num < 100000000 {
      num = num * 10 + (chars[i].to_int() - '0'.to_int())
    }
    i = i + 1
  }
  if i > 0 && i + 1 < n && chars[i] == '.' && chars[i + 1] == ' ' {
    Some((num, trimmed[i + 2:].to_owned()))
  } else {
    None
  }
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
/// Parse pre-split lines into `(MarkdownBlock, start_line_index)` pairs so incremental
/// streaming can permanently settle completed prefix blocks and keep only the unsettled tail.
fn parse_markdown_lines_with_starts(
  lines : Array[String],
) -> Array[(MarkdownBlock, Int32)] {
  let blocks : Array[(MarkdownBlock, Int32)] = []
  let n = lines.length()
  let mut i = 0
  while i < n {
    let raw = lines[i]
    let trimmed = raw.trim().to_owned()
    if trimmed.length() == 0 {
      i = i + 1
      continue
    }
    let start_line = i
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
      blocks.push(
        (MarkdownBlock::CodeBlock(lang~, code=code_sb.to_string()), start_line),
      )
      continue
    }
    // Thematic break: --- / ***
    if trimmed == "---" || trimmed == "***" || trimmed == "___" {
      blocks.push((MarkdownBlock::ThematicBreak, start_line))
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
        blocks.push(
          (
            MarkdownBlock::Heading(level~, inlines=parse_inlines(rest)),
            start_line,
          ),
        )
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
        (
          MarkdownBlock::BlockQuote(inlines=parse_inlines(q_sb.to_string())),
          start_line,
        ),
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
      blocks.push((MarkdownBlock::Table(headers~, rows~), start_line))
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
      blocks.push((MarkdownBlock::BulletList(items~), start_line))
      continue
    }
    // Ordered list: 1. item, 2. item, ...
    if parse_ordered_list_prefix(trimmed) is Some((start_num, _)) {
      let items : Array[Array[MarkdownInline]] = []
      while i < n {
        let lt = lines[i].trim().to_owned()
        match parse_ordered_list_prefix(lt) {
          Some((_, rest)) => {
            items.push(parse_inlines(rest))
            i = i + 1
          }
          None => break
        }
      }
      blocks.push(
        (MarkdownBlock::OrderedList(items~, start=start_num), start_line),
      )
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
        parse_ordered_list_prefix(lt) is Some(_) ||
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
      (
        MarkdownBlock::Paragraph(inlines=parse_inlines(p_sb.to_string())),
        start_line,
      ),
    )
  }
  blocks
}

///|
/// Parse a Markdown document into block-level AST nodes (headings, fenced code blocks,
/// bullet lists, ordered lists, blockquotes, pipe tables, horizontal rules, and paragraphs).
pub fn parse_markdown(src : String) -> Array[MarkdownBlock] {
  let pairs = parse_markdown_lines_with_starts(split_lines_md(src))
  let blocks : Array[MarkdownBlock] = Array(capacity=pairs.length())
  for p in pairs {
    blocks.push(p.0)
  }
  blocks
}

///|
/// Streaming Markdown state optimized for AI chat token streams:
/// Completed blocks are frozen in `settled_blocks` (never re-parsed, re-mounted, or
/// re-laid-out), while only the small unsettled trailing buffer (`tail_buffer`) is parsed
/// incrementally on each streamed token chunk (`O(|tail| + |chunk|)` per chunk).
pub struct StreamingMarkdownState {
  mut full_buffer : String
  priv full_sb : StringBuilder
  priv mut tail_buffer : String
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
    full_sb: StringBuilder(),
    tail_buffer: "",
    settled_blocks: @ui_reactive.use_signal([]),
    tail_block: @ui_reactive.use_signal(None),
  }
  if initial.length() > 0 {
    st.append_chunk(initial)
  }
  st
}

///|
fn join_lines_from(lines : Array[String], start : Int32) -> String {
  let sb = StringBuilder()
  let n = lines.length()
  for i in start..<n {
    if i > start {
      sb.write_char('\n')
    }
    sb.write_string(lines[i])
  }
  sb.to_string()
}

///|
/// Append a streamed token chunk incrementally. Completed historical blocks are never
/// re-parsed or re-mounted; only the trailing unsettled buffer is parsed on each chunk.
pub fn StreamingMarkdownState::append_chunk(
  self : StreamingMarkdownState,
  chunk : String,
) -> Unit {
  if chunk.length() == 0 {
    return
  }
  self.full_sb.write_string(chunk)
  self.tail_buffer = self.tail_buffer + chunk
  let lines = split_lines_md(self.tail_buffer)
  let parsed = parse_markdown_lines_with_starts(lines)
  let total = parsed.length()
  @ui_reactive.batch(fn() {
    if total == 0 {
      self.tail_block.set(None)
      return
    }
    if total > 1 {
      let cur_settled = self.settled_blocks.peek()
      let next = cur_settled.copy()
      let base_idx = cur_settled.length()
      for i in 0..<(total - 1) {
        next.push((base_idx + i, parsed[i].0))
      }
      self.settled_blocks.set(next)
      let tail_start = parsed[total - 1].1
      self.tail_buffer = join_lines_from(lines, tail_start)
    }
    self.tail_block.set(Some(parsed[total - 1].0))
  })
}

///|
/// Finalize the stream, freezing any remaining trailing blocks into `settled_blocks`
/// and syncing `full_buffer`.
pub fn StreamingMarkdownState::finish(self : StreamingMarkdownState) -> Unit {
  self.full_buffer = self.full_sb.to_string()
  let parsed = parse_markdown_lines_with_starts(
    split_lines_md(self.tail_buffer),
  )
  self.tail_buffer = ""
  @ui_reactive.batch(fn() {
    if parsed.length() > 0 {
      let cur = self.settled_blocks.peek()
      let next = cur.copy()
      let base_idx = cur.length()
      for i in 0..<parsed.length() {
        next.push((base_idx + i, parsed[i].0))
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
  self.full_sb.reset()
  self.tail_buffer = ""
  @ui_reactive.batch(fn() {
    self.settled_blocks.set([])
    self.tail_block.set(None)
  })
}

///|
/// Return the full accumulated Markdown source text streamed so far.
pub fn StreamingMarkdownState::source_text(
  self : StreamingMarkdownState,
) -> String {
  self.full_sb.to_string()
}

///|
/// Return the character length of the unsettled trailing parser buffer (stays bounded
/// to the active trailing block regardless of total document length).
pub fn StreamingMarkdownState::tail_buffer_len(
  self : StreamingMarkdownState,
) -> Int32 {
  self.tail_buffer.length()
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
  on_link_click? : (String) -> Unit,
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
      MarkdownInline::Link(label~, url~) => {
        let hovered = @ui_reactive.use_signal(false)
        let link_txt = @ui_dsl.text(
          label,
          size=font_size,
          weight=@ui_protocol.FontWeight::Medium,
          color=t0.accent_primary,
          cursor=@ui_protocol.CursorIcon::Pointer,
        )
        @ui_dsl.bind_text_style(link_txt, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size,
            weight: @ui_protocol.FontWeight::Medium,
            color: if hovered.get() {
              t.accent_hover
            } else {
              t.accent_primary
            },
            align: @ui_protocol.TextAlign::Left,
            monospace: false,
          }
        })
        let underline = @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(1.0),
          bg=t0.accent_primary,
          children=[],
        )
        @ui_dsl.bind_visual_style(underline, fn() {
          let t = @ui_dsl.use_theme()
          {
            ..@ui_protocol.VisualStyle::empty(),
            bg_color: Some(
              if hovered.get() {
                t.accent_hover
              } else {
                t.accent_primary
              },
            ),
          }
        })
        let link_node = @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          ]),
          gap=1.0,
          children=[link_txt, underline],
        )
        @ui_protocol.emit_set_semantics(link_node.id(), {
          role: Some(@ui_protocol.A11yRole::Link),
          label: Some(label),
          value: Some(url),
          description: None,
          state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
        })
        let hid = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => hovered.set(true)
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => hovered.set(false)
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::Click,
              ..
            ) => if on_link_click is Some(cb) { cb(url) }
            @ui_protocol.EventFrame::Key(
              kind=@ui_protocol.EventKind::KeyDown,
              key_code~,
              ..
            ) if key_code == @ui_protocol.KEY_ENTER ||
              key_code == @ui_protocol.KEY_SPACE =>
              if on_link_click is Some(cb) {
                cb(url)
              }
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          link_node.id(),
          @ui_protocol.EventKind::PointerEnter,
          hid,
        )
        @ui_protocol.emit_bind_event(
          link_node.id(),
          @ui_protocol.EventKind::PointerLeave,
          hid,
        )
        @ui_protocol.emit_bind_event(
          link_node.id(),
          @ui_protocol.EventKind::Click,
          hid,
        )
        @ui_protocol.emit_bind_event(
          link_node.id(),
          @ui_protocol.EventKind::KeyDown,
          hid,
        )
        @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
        nodes.push(link_node)
      }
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
pub fn render_markdown_block(
  block : MarkdownBlock,
  on_link_click? : (String) -> Unit,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  match block {
    MarkdownBlock::Heading(level~, inlines~) => {
      let sz : Float = match level {
        1 => t0.font_xl
        2 => t0.font_lg
        _ => t0.font_md + (2.0 : Float)
      }
      let n = render_inlines_row(
        inlines,
        sz,
        @ui_protocol.FontWeight::Bold,
        on_link_click?,
      )
      @ui_dsl.with_semantics(n, role=@ui_protocol.A11yRole::Heading)
    }
    MarkdownBlock::Paragraph(inlines~) =>
      render_inlines_row(
        inlines,
        t0.font_md,
        @ui_protocol.FontWeight::Regular,
        on_link_click?,
      )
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
              on_link_click?,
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
    MarkdownBlock::OrderedList(items~, start~) => {
      let rows : Array[@ui_dsl.Node] = []
      for idx in 0..<items.length() {
        let num = start + idx
        rows.push(
          @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Start, children=[
            @ui_dsl.text(
              "\{num}.",
              size=t0.font_md,
              weight=@ui_protocol.FontWeight::Medium,
              color=t0.text_muted,
            ),
            render_inlines_row(
              items[idx],
              t0.font_md,
              @ui_protocol.FontWeight::Regular,
              on_link_click?,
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
                on_link_click?,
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
#derive(Eq)
priv struct StreamingCharSpan {
  key : String
  text : String
  font_size : Float
  weight : @ui_protocol.FontWeight
  is_code : Bool
  is_muted : Bool
  is_accent : Bool
  delay_ms : Float
}

///|
fn flatten_inlines_to_chars(
  block_gen : Int32,
  inlines : Array[MarkdownInline],
  font_size : Float,
  base_weight : @ui_protocol.FontWeight,
  prev_count : Int32,
  char_stagger_ms : Float,
) -> Array[StreamingCharSpan] {
  let out : Array[StreamingCharSpan] = []
  let mut idx = 0
  let push_str = fn(
    s : String,
    w : @ui_protocol.FontWeight,
    is_code : Bool,
    is_muted : Bool,
    is_accent : Bool,
  ) {
    for ch in s {
      let sb = StringBuilder()
      sb.write_char(ch)
      let delay : Float = if idx >= prev_count {
        let delta = idx - prev_count
        let clamped = if delta > 24 { 24 } else { delta }
        Float::from_int(clamped) * char_stagger_ms
      } else {
        (0.0 : Float)
      }
      out.push({
        key: "\{block_gen}:\{idx}",
        text: sb.to_string(),
        font_size: if is_code {
          font_size - (1.0 : Float)
        } else {
          font_size
        },
        weight: w,
        is_code,
        is_muted,
        is_accent,
        delay_ms: delay,
      })
      idx += 1
    }
  }
  for item in inlines {
    match item {
      MarkdownInline::Text(s) => push_str(s, base_weight, false, false, false)
      MarkdownInline::Strong(s) =>
        push_str(s, @ui_protocol.FontWeight::Bold, false, false, false)
      MarkdownInline::Emphasis(s) =>
        push_str(s, @ui_protocol.FontWeight::Medium, false, true, false)
      MarkdownInline::Code(s) =>
        push_str(s, @ui_protocol.FontWeight::Medium, true, false, false)
      MarkdownInline::Link(label~, ..) =>
        push_str(label, @ui_protocol.FontWeight::Medium, false, false, true)
    }
  }
  out
}

///|
/// Mount a streaming Markdown view backed by `StreamingMarkdownState`.
/// Historical blocks are keyed by stable block index and never re-mounted during token streaming.
/// When `char_fade_in=true` (default), newly streamed characters in the active tail paragraph/heading/quote
/// smoothly fade in character-by-character at 120Hz on the render thread without remounting prior characters.
pub fn streaming_markdown_view(
  state : StreamingMarkdownState,
  char_fade_in~ : Bool = true,
  char_fade_ms~ : Float = 220.0,
  char_stagger_ms~ : Float = 14.0,
  on_link_click? : (String) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let settled_list = @ui_dsl.for_each(
    fn() { state.settled_blocks.get() },
    key=fn(entry) { entry.0 },
    fn(entry) { render_markdown_block(entry.1, on_link_click?) },
    gap=8.0,
  )
  let tail_host : @ui_dsl.Node = if !char_fade_in {
    let tail_rev : Ref[Int32] = Ref(0)
    let tail_entries = @ui_reactive.use_memo(fn() {
      match state.tail_block.get() {
        Some(blk) => {
          tail_rev.val = tail_rev.val + 1
          [(tail_rev.val, blk)]
        }
        None => []
      }
    })
    @ui_dsl.for_each(
      fn() { tail_entries.get() },
      key=fn(entry) { entry.0 },
      fn(entry) { render_markdown_block(entry.1, on_link_click?) },
      gap=0.0,
    )
  } else {
    let last_gen : Ref[Int32] = Ref(-1)
    let prev_char_count : Ref[Int32] = Ref(0)
    let is_inline_tail = fn() -> Bool {
      match state.tail_block.get() {
        Some(MarkdownBlock::Paragraph(_))
        | Some(MarkdownBlock::Heading(_))
        | Some(MarkdownBlock::BlockQuote(_)) => true
        _ => false
      }
    }
    let char_spans = @ui_reactive.use_memo(fn() {
      let gen = state.settled_blocks.get().length()
      if gen != last_gen.val {
        last_gen.val = gen
        prev_char_count.val = 0
      }
      let t0 = @ui_dsl.use_theme_peek()
      let spans = match state.tail_block.get() {
        Some(MarkdownBlock::Paragraph(inlines~)) =>
          flatten_inlines_to_chars(
            gen,
            inlines,
            t0.font_md,
            @ui_protocol.FontWeight::Regular,
            prev_char_count.val,
            char_stagger_ms,
          )
        Some(MarkdownBlock::Heading(level~, inlines~)) => {
          let sz : Float = match level {
            1 => 22.0
            2 => 18.0
            3 => 15.5
            _ => t0.font_md
          }
          flatten_inlines_to_chars(
            gen,
            inlines,
            sz,
            @ui_protocol.FontWeight::Bold,
            prev_char_count.val,
            char_stagger_ms,
          )
        }
        Some(MarkdownBlock::BlockQuote(inlines~)) =>
          flatten_inlines_to_chars(
            gen,
            inlines,
            t0.font_md,
            @ui_protocol.FontWeight::Regular,
            prev_char_count.val,
            char_stagger_ms,
          )
        _ => []
      }
      prev_char_count.val = spans.length()
      spans
    })
    let inline_char_list = @ui_dsl.for_each(
      fn() { char_spans.get() },
      key=fn(sp) { sp.key },
      direction=@ui_protocol.Direction::Row,
      gap=0.0,
      cross_gap=3.0,
      flex_wrap=@ui_protocol.FlexWrap::Wrap,
      width=@ui_protocol.Size::Fill,
      fn(sp) {
        let t0 = @ui_dsl.use_theme_peek()
        let txt = @ui_dsl.text(
          sp.text,
          size=sp.font_size,
          weight=sp.weight,
          color=if sp.is_accent {
            t0.accent_primary
          } else if sp.is_muted {
            t0.text_secondary
          } else {
            t0.text_primary
          },
        )
        @ui_dsl.bind_text_style(txt, fn() {
          let t = @ui_dsl.use_theme()
          {
            font_size: sp.font_size,
            weight: sp.weight,
            color: if sp.is_accent {
              t.accent_primary
            } else if sp.is_muted {
              t.text_secondary
            } else {
              t.text_primary
            },
            align: @ui_protocol.TextAlign::Left,
            monospace: sp.is_code,
          }
        })
        let node : @ui_dsl.Node = if sp.is_code {
          @ui_dsl.row(
            padding=@ui_protocol.Edge::symmetric(vertical=1.0, horizontal=2.0),
            bg=t0.bg_surface_secondary,
            radius=3.0,
            children=[txt],
          )
        } else {
          txt
        }
        @ui_dsl.animate_enter(
          node,
          from_opacity=0.0,
          from_ty=2.0,
          delay_ms=sp.delay_ms,
          transition=@ui_protocol.Transition::Tween(
            duration_ms=char_fade_ms,
            easing=@ui_protocol.Easing::EaseOut,
          ),
        )
        node
      },
    )
    let complex_rev : Ref[Int32] = Ref(0)
    let complex_entries = @ui_reactive.use_memo(fn() {
      match state.tail_block.get() {
        Some(MarkdownBlock::Paragraph(_))
        | Some(MarkdownBlock::Heading(_))
        | Some(MarkdownBlock::BlockQuote(_))
        | None => []
        Some(blk) => {
          complex_rev.val = complex_rev.val + 1
          [(complex_rev.val, blk)]
        }
      }
    })
    let complex_host = @ui_dsl.for_each(
      fn() { complex_entries.get() },
      key=fn(entry) { entry.0 },
      fn(entry) { render_markdown_block(entry.1, on_link_click?) },
      gap=0.0,
    )
    @ui_dsl.show(is_inline_tail, fallback=fn() { complex_host }, fn() {
      inline_char_list
    })
  }
  @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, test_id?, children=[
    settled_list, tail_host,
  ])
}

///|
/// Mount a reactive Markdown document from a `Signal[String]`.
pub fn markdown_view(
  source : @ui_reactive.Signal[String],
  on_link_click? : (String) -> Unit,
  test_id? : String,
) -> @ui_dsl.Node {
  let rev : Ref[Int32] = Ref(0)
  let blocks = @ui_reactive.use_memo(fn() {
    rev.val = rev.val + 1
    let r = rev.val
    let parsed = parse_markdown(source.get())
    let indexed : Array[(String, MarkdownBlock)] = Array(
      capacity=parsed.length(),
    )
    for i in 0..<parsed.length() {
      indexed.push(("\{r}:\{i}", parsed[i]))
    }
    indexed
  })
  @ui_dsl.for_each(
    fn() { blocks.get() },
    key=fn(entry) { entry.0 },
    fn(entry) { render_markdown_block(entry.1, on_link_click?) },
    gap=8.0,
    test_id?,
  )
}
