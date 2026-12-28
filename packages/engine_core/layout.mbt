///|
/// Compute deterministic intrinsic dimensions `(width, height)` for a text string
/// matching the engine's built-in bitmap glyph rasterizer metrics.
pub fn measure_text_intrinsic(
  content : String,
  font_size : Float,
) -> (Float, Float) {
  let effective_size = if font_size < 6.0 { (6.0 : Float) } else { font_size }
  let char_w = effective_size * (0.6 : Float)
  let line_h = effective_size * (1.25 : Float)
  if content.length() == 0 {
    return ((0.0 : Float), line_h)
  }
  let mut max_cols = 0
  let mut cur_cols = 0
  let mut lines = 1
  for ch in content {
    if ch == '\n' {
      if cur_cols > max_cols {
        max_cols = cur_cols
      }
      cur_cols = 0
      lines = lines + 1
    } else {
      cur_cols = cur_cols + 1
    }
  }
  if cur_cols > max_cols {
    max_cols = cur_cols
  }
  (Float::from_int(max_cols) * char_w, Float::from_int(lines) * line_h)
}

///|
fn max_f32(a : Float, b : Float) -> Float {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn resolve_padding(style : @ui_protocol.LayoutStyle) -> @ui_protocol.Edge {
  match style.padding {
    Some(p) => p
    None => @ui_protocol.Edge::all(0.0)
  }
}

///|
fn resolve_direction(
  style : @ui_protocol.LayoutStyle,
) -> @ui_protocol.Direction {
  match style.direction {
    Some(d) => d
    None => @ui_protocol.Direction::Column
  }
}

///|
fn resolve_gap(style : @ui_protocol.LayoutStyle) -> Float {
  match style.gap {
    Some(g) => if g > (0.0 : Float) { g } else { (0.0 : Float) }
    None => (0.0 : Float)
  }
}

///|
fn resolve_align(style : @ui_protocol.LayoutStyle) -> @ui_protocol.Align {
  match style.align {
    Some(a) => a
    None => @ui_protocol.Align::Start
  }
}

///|
fn resolve_justify(style : @ui_protocol.LayoutStyle) -> @ui_protocol.Justify {
  match style.justify {
    Some(j) => j
    None => @ui_protocol.Justify::Start
  }
}

///|
fn resolve_flex_grow(style : @ui_protocol.LayoutStyle) -> Float {
  match style.flex_grow {
    Some(g) => if g > (0.0 : Float) { g } else { (0.0 : Float) }
    None => (0.0 : Float)
  }
}

///|
fn resolve_size_dim(
  spec : @ui_protocol.Size?,
  intrinsic : Float,
  available : Float,
) -> Float {
  match spec {
    Some(@ui_protocol.Size::Px(px)) =>
      if px > (0.0 : Float) {
        px
      } else {
        (0.0 : Float)
      }
    Some(@ui_protocol.Size::Fill) =>
      if available > (0.0 : Float) {
        available
      } else {
        intrinsic
      }
    Some(@ui_protocol.Size::Auto) | None => intrinsic
  }
}

///|
/// Measure intrinsic `(width, height)` for a node subtree given optional available bounds.
fn NodeArena::measure_slot(
  self : NodeArena,
  slot : Int32,
  avail_w : Float,
  avail_h : Float,
) -> (Float, Float) {
  if slot < 0 || !self.alive[slot] {
    return ((0.0 : Float), (0.0 : Float))
  }
  let style = self.layout_style[slot]
  if self.node_kind[slot] == @ui_protocol.NodeKind::Text {
    let (tw, th) = measure_text_intrinsic(
      self.text_content[slot],
      self.text_style[slot].font_size,
    )
    return (
      resolve_size_dim(style.width, tw, avail_w),
      resolve_size_dim(style.height, th, avail_h),
    )
  }
  let pad = resolve_padding(style)
  let dir = resolve_direction(style)
  let gap = resolve_gap(style)
  let pad_h = pad.left + pad.right
  let pad_v = pad.top + pad.bottom
  let inner_avail_w = max_f32((0.0 : Float), avail_w - pad_h)
  let inner_avail_h = max_f32((0.0 : Float), avail_h - pad_v)

  let mut main_sum : Float = 0.0
  let mut cross_max : Float = 0.0
  let mut count = 0
  let mut child = self.first_child[slot]
  while child != -1 {
    let (cw, ch) = self.measure_slot(child, inner_avail_w, inner_avail_h)
    match dir {
      @ui_protocol.Direction::Column => {
        main_sum = main_sum + ch
        cross_max = max_f32(cross_max, cw)
      }
      @ui_protocol.Direction::Row => {
        main_sum = main_sum + cw
        cross_max = max_f32(cross_max, ch)
      }
    }
    count = count + 1
    child = self.next_sibling[child]
  }
  if count > 1 {
    main_sum = main_sum + gap * Float::from_int(count - 1)
  }
  let (content_w, content_h) = match dir {
    @ui_protocol.Direction::Column => (cross_max + pad_h, main_sum + pad_v)
    @ui_protocol.Direction::Row => (main_sum + pad_h, cross_max + pad_v)
  }
  (
    resolve_size_dim(style.width, content_w, avail_w),
    resolve_size_dim(style.height, content_h, avail_h),
  )
}

///|
/// Place `slot` at `(x, y)` with assigned `(width, height)` and lay out all descendants.
fn NodeArena::layout_slot(
  self : NodeArena,
  slot : Int32,
  x : Float,
  y : Float,
  width : Float,
  height : Float,
) -> Unit {
  if slot < 0 || !self.alive[slot] {
    return
  }
  self.layout_rect[slot] = { x, y, width, height, }
  if self.first_child[slot] == -1 {
    return
  }
  let style = self.layout_style[slot]
  let pad = resolve_padding(style)
  let dir = resolve_direction(style)
  let gap = resolve_gap(style)
  let align = resolve_align(style)
  let justify = resolve_justify(style)

  let content_x = x + pad.left
  let content_y = y + pad.top
  let content_w = max_f32((0.0 : Float), width - pad.left - pad.right)
  let content_h = max_f32((0.0 : Float), height - pad.top - pad.bottom)

  let children : Array[Int32] = []
  let child_w : Array[Float] = []
  let child_h : Array[Float] = []
  let child_grow : Array[Float] = []
  let mut total_grow : Float = 0.0
  let mut base_main : Float = 0.0

  let mut cur = self.first_child[slot]
  while cur != -1 {
    let (mw, mh) = self.measure_slot(cur, content_w, content_h)
    let cstyle = self.layout_style[cur]
    let g = resolve_flex_grow(cstyle)
    let is_main_fill = match dir {
      @ui_protocol.Direction::Column =>
        cstyle.height == Some(@ui_protocol.Size::Fill)
      @ui_protocol.Direction::Row =>
        cstyle.width == Some(@ui_protocol.Size::Fill)
    }
    let effective_grow = if g > (0.0 : Float) {
      g
    } else if is_main_fill {
      (1.0 : Float)
    } else {
      (0.0 : Float)
    }
    children.push(cur)
    child_w.push(mw)
    child_h.push(mh)
    child_grow.push(effective_grow)
    total_grow = total_grow + effective_grow
    match dir {
      @ui_protocol.Direction::Column =>
        base_main = base_main + (if is_main_fill { (0.0 : Float) } else { mh })
      @ui_protocol.Direction::Row =>
        base_main = base_main + (if is_main_fill { (0.0 : Float) } else { mw })
    }
    cur = self.next_sibling[cur]
  }

  let n = children.length()
  if n == 0 {
    return
  }
  let total_gaps = if n > 1 {
    gap * Float::from_int(n - 1)
  } else {
    (0.0 : Float)
  }
  let container_main = match dir {
    @ui_protocol.Direction::Column => content_h
    @ui_protocol.Direction::Row => content_w
  }
  let container_cross = match dir {
    @ui_protocol.Direction::Column => content_w
    @ui_protocol.Direction::Row => content_h
  }

  let free_main = max_f32(
    (0.0 : Float),
    container_main - base_main - total_gaps,
  )

  // Distribute remaining main-axis space to flex-grow / Fill items.
  let final_main : Array[Float] = []
  let final_cross : Array[Float] = []
  let mut occupied_main : Float = total_gaps
  for i in 0..<n {
    let cslot = children[i]
    let cstyle = self.layout_style[cslot]
    let grow_share = if total_grow > (0.0 : Float) &&
      child_grow[i] > (0.0 : Float) {
      free_main * (child_grow[i] / total_grow)
    } else {
      (0.0 : Float)
    }
    let (m_size, c_size) = match dir {
      @ui_protocol.Direction::Column => {
        let base_m = if cstyle.height == Some(@ui_protocol.Size::Fill) {
          (0.0 : Float)
        } else {
          child_h[i]
        }
        let cross = if align == @ui_protocol.Align::Stretch &&
          (
            cstyle.width is None ||
            cstyle.width == Some(@ui_protocol.Size::Auto)
          ) {
          container_cross
        } else {
          child_w[i]
        }
        (base_m + grow_share, cross)
      }
      @ui_protocol.Direction::Row => {
        let base_m = if cstyle.width == Some(@ui_protocol.Size::Fill) {
          (0.0 : Float)
        } else {
          child_w[i]
        }
        let cross = if align == @ui_protocol.Align::Stretch &&
          (
            cstyle.height is None ||
            cstyle.height == Some(@ui_protocol.Size::Auto)
          ) {
          container_cross
        } else {
          child_h[i]
        }
        (base_m + grow_share, cross)
      }
    }
    final_main.push(m_size)
    final_cross.push(c_size)
    occupied_main = occupied_main + m_size
  }

  let leftover = max_f32((0.0 : Float), container_main - occupied_main)
  let (start_offset, extra_step) = match justify {
    @ui_protocol.Justify::Start => ((0.0 : Float), (0.0 : Float))
    @ui_protocol.Justify::Center => (leftover * (0.5 : Float), (0.0 : Float))
    @ui_protocol.Justify::End => (leftover, (0.0 : Float))
    @ui_protocol.Justify::SpaceBetween =>
      if n > 1 {
        ((0.0 : Float), leftover / Float::from_int(n - 1))
      } else {
        ((0.0 : Float), (0.0 : Float))
      }
    @ui_protocol.Justify::SpaceAround => {
      let step = leftover / Float::from_int(n)
      (step * (0.5 : Float), step)
    }
    @ui_protocol.Justify::SpaceEvenly => {
      let step = leftover / Float::from_int(n + 1)
      (step, step)
    }
  }

  let mut cursor = start_offset
  for i in 0..<n {
    let cross_offset = match align {
      @ui_protocol.Align::Start | @ui_protocol.Align::Stretch => (0.0 : Float)
      @ui_protocol.Align::Center =>
        max_f32(
          (0.0 : Float),
          (container_cross - final_cross[i]) * (0.5 : Float),
        )
      @ui_protocol.Align::End =>
        max_f32((0.0 : Float), container_cross - final_cross[i])
    }
    match dir {
      @ui_protocol.Direction::Column =>
        self.layout_slot(
          children[i],
          content_x + cross_offset,
          content_y + cursor,
          final_cross[i],
          final_main[i],
        )
      @ui_protocol.Direction::Row =>
        self.layout_slot(
          children[i],
          content_x + cursor,
          content_y + cross_offset,
          final_main[i],
          final_cross[i],
        )
    }
    cursor = cursor + final_main[i] + gap + extra_step
  }
}

///|
/// Run Flexbox layout starting at `root_slot` within the given viewport bounds.
pub fn NodeArena::compute_layout(
  self : NodeArena,
  viewport_width : Float,
  viewport_height : Float,
) -> Unit {
  if self.root_slot == -1 || !self.alive[self.root_slot] {
    return
  }
  let root = self.root_slot
  let rstyle = self.layout_style[root]
  let (mw, mh) = self.measure_slot(root, viewport_width, viewport_height)
  let root_w = match rstyle.width {
    Some(@ui_protocol.Size::Px(px)) => px
    Some(@ui_protocol.Size::Fill) => viewport_width
    Some(@ui_protocol.Size::Auto) | None => mw
  }
  let root_h = match rstyle.height {
    Some(@ui_protocol.Size::Px(px)) => px
    Some(@ui_protocol.Size::Fill) => viewport_height
    Some(@ui_protocol.Size::Auto) | None => mh
  }
  self.layout_slot(root, 0.0, 0.0, root_w, root_h)
}
