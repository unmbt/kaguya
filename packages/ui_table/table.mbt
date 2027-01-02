///|
/// Column sorting direction for `TableState` and `virtual_table`.
#derive(Eq, Debug)
pub(all) enum SortDirection {
  None
  Asc
  Desc
}

///|
/// Horizontal text/content alignment for a `TableColumn`.
#derive(Eq, Debug)
pub(all) enum ColumnAlign {
  Left
  Center
  Right
}

///|
/// Pinning edge for a `TableColumn` (`None`, `Left`, or `Right`).
#derive(Eq, Debug)
pub(all) enum ColumnFixed {
  None
  Left
  Right
}

///|
/// Column descriptor for a 2D virtualized data table.
#derive(Eq, Debug)
pub(all) struct TableColumn {
  id : String
  title : String
  width : Float
  min_width : Float
  sortable : Bool
  frozen : Bool
  align : ColumnAlign
  fixed : ColumnFixed
  filter_options : Array[(String, String)]
}

///|
/// Construct a `TableColumn` with ergonomic defaults.
pub fn TableColumn::new(
  id~ : String,
  title~ : String,
  width~ : Float = 140.0,
  min_width~ : Float = 60.0,
  sortable~ : Bool = true,
  frozen~ : Bool = false,
  align~ : ColumnAlign = ColumnAlign::Left,
  fixed? : ColumnFixed,
  filter_options~ : Array[(String, String)] = [],
) -> TableColumn {
  let eff_fixed = match fixed {
    Some(f) => f
    None => if frozen { ColumnFixed::Left } else { ColumnFixed::None }
  }
  let eff_frozen = frozen || eff_fixed == ColumnFixed::Left
  {
    id,
    title,
    width,
    min_width,
    sortable,
    frozen: eff_frozen,
    align,
    fixed: eff_fixed,
    filter_options,
  }
}

///|
/// Active sort specification (`column_id`, `direction`).
#derive(Eq, Debug)
pub(all) struct TableSort {
  column_id : String
  direction : SortDirection
}

///|
/// Reactive controller for `virtual_table` managing column widths, sorting, filtering,
/// single/multi-row selection, expandable rows, and vertical `VirtualListState` virtualization.
pub struct TableState {
  columns : Array[TableColumn]
  col_widths : @ui_reactive.Signal[Map[String, Float]]
  sort : @ui_reactive.Signal[TableSort?]
  filter_query : @ui_reactive.Signal[String]
  column_filters : @ui_reactive.Signal[Map[String, String]]
  selected_row : @ui_reactive.Signal[Int32]
  selected_rows : @ui_reactive.Signal[Array[Int32]]
  expanded_rows : @ui_reactive.Signal[Array[Int32]]
  page : @ui_reactive.Signal[Int32]
  page_size : @ui_reactive.Signal[Int32]
  list_state : @ui_widgets.VirtualListState
  priv col_width_sigs : Map[String, @ui_reactive.Signal[Float]]
  priv selected_set : Map[Int32, Bool]
  priv expanded_set : Map[Int32, Bool]
}

///|
/// Create a `TableState` for `columns` and default `row_height`.
pub fn TableState::new(
  columns : Array[TableColumn],
  row_height~ : Double = 36.0,
  page_size~ : Int32 = 20,
) -> TableState {
  let widths : Map[String, Float] = Map([])
  let col_width_sigs : Map[String, @ui_reactive.Signal[Float]] = Map([])
  for col in columns {
    let w = if col.width < col.min_width { col.min_width } else { col.width }
    widths[col.id] = w
    col_width_sigs[col.id] = @ui_reactive.use_signal(w)
  }
  {
    columns: columns.copy(),
    col_widths: @ui_reactive.use_signal(widths),
    sort: @ui_reactive.use_signal(None),
    filter_query: @ui_reactive.use_signal(""),
    column_filters: @ui_reactive.use_signal(Map([])),
    selected_row: @ui_reactive.use_signal(-1),
    selected_rows: @ui_reactive.use_signal([]),
    expanded_rows: @ui_reactive.use_signal([]),
    page: @ui_reactive.use_signal(1),
    page_size: @ui_reactive.use_signal(
      if page_size < 1 {
        20
      } else {
        page_size
      },
    ),
    list_state: @ui_widgets.VirtualListState::new(default_height=row_height),
    col_width_sigs,
    selected_set: Map([]),
    expanded_set: Map([]),
  }
}

///|
/// Set or clear a per-column filter value (`""` clears the column filter).
pub fn TableState::set_column_filter(
  self : TableState,
  col_id : String,
  value : String,
) -> Unit {
  let next = self.column_filters.peek().copy()
  if value.is_empty() {
    next.remove(col_id)
  } else {
    next[col_id] = value
  }
  self.column_filters.set(next)
  self.page.set(1)
  self.list_state.set_scroll_y(0.0)
}

///|
/// Read the current pixel width of column `col_id` (subscribes reactively ONLY to `col_id`).
pub fn TableState::column_width(self : TableState, col_id : String) -> Float {
  match self.col_width_sigs.get(col_id) {
    Some(sig) => sig.get()
    None =>
      match self.col_widths.get().get(col_id) {
        Some(w) => w
        None => 120.0
      }
  }
}

///|
/// Read the current pixel width of column `col_id` without subscribing (safe in pointer handlers).
pub fn TableState::column_width_peek(
  self : TableState,
  col_id : String,
) -> Float {
  match self.col_width_sigs.get(col_id) {
    Some(sig) => sig.peek()
    None =>
      match self.col_widths.peek().get(col_id) {
        Some(w) => w
        None => 120.0
      }
  }
}

///|
/// Resize column `col_id` to `new_width`, clamping to the column's `min_width`.
pub fn TableState::resize_column(
  self : TableState,
  col_id : String,
  new_width : Float,
) -> Float {
  let mut min_w : Float = 40.0
  for col in self.columns {
    if col.id == col_id {
      min_w = col.min_width
      break
    }
  }
  let clamped = if new_width < min_w { min_w } else { new_width }
  @ui_reactive.batch(fn() {
    match self.col_width_sigs.get(col_id) {
      Some(sig) => sig.set(clamped)
      None => self.col_width_sigs[col_id] = @ui_reactive.use_signal(clamped)
    }
    let next = self.col_widths.peek().copy()
    next[col_id] = clamped
    self.col_widths.set(next)
  })
  clamped
}

///|
/// Set column `col_id` width to `new_width`, clamped to the column's `min_width`.
pub fn TableState::set_column_width(
  self : TableState,
  col_id : String,
  new_width : Float,
) -> Unit {
  let _ = self.resize_column(col_id, new_width)
}

///|
fn TableState::sync_selected_set(self : TableState, arr : Array[Int32]) -> Unit {
  if arr.length() == self.selected_set.length() {
    let mut same = true
    for r in arr {
      if !self.selected_set.contains(r) {
        same = false
        break
      }
    }
    if same {
      return
    }
  }
  self.selected_set.clear()
  for r in arr {
    self.selected_set[r] = true
  }
}

///|
fn TableState::sync_expanded_set(self : TableState, arr : Array[Int32]) -> Unit {
  if arr.length() == self.expanded_set.length() {
    let mut same = true
    for r in arr {
      if !self.expanded_set.contains(r) {
        same = false
        break
      }
    }
    if same {
      return
    }
  }
  self.expanded_set.clear()
  for r in arr {
    self.expanded_set[r] = true
  }
}

///|
/// Toggle multi-row selection for `row_idx`.
pub fn TableState::toggle_row_selection(
  self : TableState,
  row_idx : Int32,
) -> Unit {
  if row_idx < 0 {
    return
  }
  let cur = self.selected_rows.peek()
  self.sync_selected_set(cur)
  if self.selected_set.contains(row_idx) {
    self.selected_set.remove(row_idx)
    let next : Array[Int32] = Array(capacity=cur.length())
    for r in cur {
      if r != row_idx {
        next.push(r)
      }
    }
    self.selected_rows.set(next)
  } else {
    self.selected_set[row_idx] = true
    let next : Array[Int32] = Array(capacity=cur.length() + 1)
    for r in cur {
      next.push(r)
    }
    next.push(row_idx)
    self.selected_rows.set(next)
  }
}

///|
/// Check reactively whether `row_idx` is in `selected_rows` in O(1).
pub fn TableState::is_row_selected(self : TableState, row_idx : Int32) -> Bool {
  let sel = self.selected_rows.get()
  self.sync_selected_set(sel)
  self.selected_set.contains(row_idx)
}

///|
/// Select all row indices in `0..<total`.
pub fn TableState::select_all_rows(self : TableState, total : Int32) -> Unit {
  self.selected_set.clear()
  if total <= 0 {
    self.selected_rows.set([])
    return
  }
  let next : Array[Int32] = Array(capacity=total)
  for r in 0..<total {
    next.push(r)
    self.selected_set[r] = true
  }
  self.selected_rows.set(next)
}

///|
/// Clear all selected rows.
pub fn TableState::clear_selection(self : TableState) -> Unit {
  self.selected_set.clear()
  self.selected_rows.set([])
}

///|
/// Compute `(all_selected, some_selected)` over `0..<total` for header select-all / indeterminate checkbox state.
/// - `(false, false)`: no rows selected
/// - `(false, true)`: partial selection (indeterminate)
/// - `(true, false)`: all `total` rows selected
pub fn TableState::selection_state(
  self : TableState,
  total : Int32,
) -> (Bool, Bool) {
  if total <= 0 {
    return (false, false)
  }
  let sel = self.selected_rows.get()
  if sel.length() == 0 {
    self.selected_set.clear()
    return (false, false)
  }
  self.sync_selected_set(sel)
  let mut count = 0
  for r, _ in self.selected_set {
    if r >= 0 && r < total {
      count += 1
    }
  }
  let all_selected = count >= total
  let some_selected = count > 0 && !all_selected
  (all_selected, some_selected)
}

///|
/// Toggle expanded state for `row_idx`.
pub fn TableState::toggle_row_expand(
  self : TableState,
  row_idx : Int32,
) -> Unit {
  if row_idx < 0 {
    return
  }
  let cur = self.expanded_rows.peek()
  self.sync_expanded_set(cur)
  if self.expanded_set.contains(row_idx) {
    self.expanded_set.remove(row_idx)
    let next : Array[Int32] = Array(capacity=cur.length())
    for r in cur {
      if r != row_idx {
        next.push(r)
      }
    }
    self.expanded_rows.set(next)
  } else {
    self.expanded_set[row_idx] = true
    let next : Array[Int32] = Array(capacity=cur.length() + 1)
    for r in cur {
      next.push(r)
    }
    next.push(row_idx)
    self.expanded_rows.set(next)
  }
}

///|
/// Check reactively whether `row_idx` is currently expanded in O(1).
pub fn TableState::is_row_expanded(self : TableState, row_idx : Int32) -> Bool {
  let exp = self.expanded_rows.get()
  self.sync_expanded_set(exp)
  self.expanded_set.contains(row_idx)
}

///|
/// Cycle sorting on `col_id`: `None -> Asc -> Desc -> None`.
pub fn TableState::toggle_sort(
  self : TableState,
  col_id : String,
) -> TableSort? {
  let mut is_sortable = false
  for col in self.columns {
    if col.id == col_id {
      is_sortable = col.sortable
      break
    }
  }
  if !is_sortable {
    return self.sort.peek()
  }
  let next : TableSort? = match self.sort.peek() {
    Some(cur) if cur.column_id == col_id =>
      match cur.direction {
        SortDirection::Asc => Some({ column_id: col_id, direction: Desc, })
        SortDirection::Desc => None
        SortDirection::None => Some({ column_id: col_id, direction: Asc, })
      }
    _ => Some({ column_id: col_id, direction: Asc, })
  }
  self.sort.set(next)
  next
}

///|
/// Set the text filter query string (resets scroll offset to top).
pub fn TableState::set_filter(self : TableState, query : String) -> Unit {
  self.filter_query.set(query)
  self.list_state.set_scroll_y(0.0)
}

///|
/// Return columns ordered with Left-fixed (`frozen`) columns first, normal columns in the middle,
/// and Right-fixed columns pinned last, preserving relative order within each band.
pub fn TableState::ordered_columns(self : TableState) -> Array[TableColumn] {
  let out : Array[TableColumn] = Array(capacity=self.columns.length())
  for col in self.columns {
    if col.frozen || col.fixed == ColumnFixed::Left {
      out.push(col)
    }
  }
  for col in self.columns {
    if !col.frozen && col.fixed == ColumnFixed::None {
      out.push(col)
    }
  }
  for col in self.columns {
    if !col.frozen && col.fixed == ColumnFixed::Right {
      out.push(col)
    }
  }
  out
}

///|
fn is_pure_ascii_str(s : String) -> Bool {
  for i in 0..<s.length() {
    if s[i].to_int() >= 128 {
      return false
    }
  }
  true
}

///|
fn ascii_contains_ci(haystack : String, needle_lower : String) -> Bool {
  let nlen = needle_lower.length()
  let hlen = haystack.length()
  if nlen == 0 {
    return true
  }
  if nlen > hlen {
    return false
  }
  let limit = hlen - nlen
  let first = needle_lower[0].to_int()
  for i in 0..<=limit {
    let c0 = haystack[i].to_int()
    let l0 = if c0 >= 65 && c0 <= 90 { c0 + 32 } else { c0 }
    if l0 == first {
      let mut ok = true
      for j in 1..<nlen {
        let cj = haystack[i + j].to_int()
        let lj = if cj >= 65 && cj <= 90 { cj + 32 } else { cj }
        if lj != needle_lower[j].to_int() {
          ok = false
          break
        }
      }
      if ok {
        return true
      }
    }
  }
  false
}

///|
/// Compute filtered and sorted row indices over `row_count` given a cell text extractor
/// `cell_text(row, col_id)` and optional typed `sorter(col_id, row_a, row_b) -> Int32`.
pub fn TableState::projected_indices(
  self : TableState,
  row_count : Int32,
  cell_text : (Int32, String) -> String,
  sorter? : (String, Int32, Int32) -> Int32,
) -> Array[Int32] {
  let q = self.filter_query.get().trim().to_lower().to_owned()
  let q_len = q.length()
  let q_ascii = q_len > 0 && is_pure_ascii_str(q)
  let col_filters = self.column_filters.get()
  let has_col_filters = col_filters.length() > 0
  let out : Array[Int32] = Array(capacity=row_count)
  if q_len == 0 && !has_col_filters {
    for r in 0..<row_count {
      out.push(r)
    }
  } else {
    for r in 0..<row_count {
      let mut ok_col = true
      if has_col_filters {
        col_filters.each(fn(fcid, fval) {
          if ok_col && !fval.is_empty() {
            if cell_text(r, fcid) != fval {
              ok_col = false
            }
          }
        })
      }
      if !ok_col {
        continue
      }
      if q_len == 0 {
        out.push(r)
      } else {
        let mut matched = false
        for col in self.columns {
          let txt = cell_text(r, col.id)
          let hit = if q_ascii {
            ascii_contains_ci(txt, q)
          } else {
            txt.to_lower().contains(q)
          }
          if hit {
            matched = true
            break
          }
        }
        if matched {
          out.push(r)
        }
      }
    }
  }
  if self.sort.get() is Some(s) && s.direction != SortDirection::None {
    let cid = s.column_id
    let asc = s.direction == SortDirection::Asc
    let n = out.length()
    match sorter {
      Some(cmp_fn) =>
        out.sort_by(fn(a, b) {
          let c = cmp_fn(cid, a, b)
          if asc {
            c
          } else {
            -c
          }
        })
      None => {
        // Schwartzian transform: extract sort keys once per row (N calls instead of 2N log N).
        let keyed : Array[(Int32, String)] = Array(capacity=n)
        for i in 0..<n {
          let r = out[i]
          keyed.push((r, cell_text(r, cid)))
        }
        keyed.sort_by(fn(a, b) {
          let cmp = a.1.lexical_compare(b.1)
          if asc {
            cmp
          } else {
            -cmp
          }
        })
        for i in 0..<n {
          out[i] = keyed[i].0
        }
      }
    }
  }
  out
}

///|
fn table_checkbox_node(
  state_fn : () -> (Bool, Bool),
  a11y_label : String,
  test_id? : String,
  on_press : () -> Unit,
) -> @ui_dsl.Node {
  let glyph = @ui_dsl.text_dyn(
    fn() {
      let (all_sel, some_sel) = state_fn()
      if all_sel {
        "✓"
      } else if some_sel {
        "−"
      } else {
        ""
      }
    },
    size=10.5,
    weight=@ui_protocol.FontWeight::Bold,
    color=@ui_dsl.use_theme_peek().text_on_accent,
    align=@ui_protocol.TextAlign::Center,
  )
  @ui_dsl.bind_text_style(glyph, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: 10.5,
      weight: @ui_protocol.FontWeight::Bold,
      color: t.text_on_accent,
      align: @ui_protocol.TextAlign::Center,
      monospace: false,
    }
  })
  let box_node = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(16.0),
      @ui_dsl.h(16.0),
      @ui_dsl.radius(4.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        let (all_sel, some_sel) = state_fn()
        if all_sel || some_sel {
          t.accent_primary
        } else {
          t.bg_surface
        }
      }),
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        let (all_sel, some_sel) = state_fn()
        if all_sel || some_sel {
          ((1.0 : Float), t.accent_primary)
        } else {
          ((1.0 : Float), t.border_strong)
        }
      }),
    ]),
    test_id?,
    children=[glyph],
  )
  let _ = @ui_base.headless_button(box_node, a11y_label, on_press~)
  box_node
}

///|
fn table_color_alpha(
  c : @ui_protocol.Color,
  alpha : Double,
) -> @ui_protocol.Color {
  @ui_protocol.Color::rgba(c.r.to_int(), c.g.to_int(), c.b.to_int(), alpha)
}

///|
fn table_vertical_hairline(strong~ : Bool = false) -> @ui_dsl.Node {
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.right(0.0),
      @ui_dsl.top(0.0),
      @ui_dsl.bottom(0.0),
      @ui_dsl.w(if strong { (2.0 : Float) } else { (1.0 : Float) }),
      @ui_dsl.pointer_events_none(),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if strong {
          t.border_strong
        } else {
          t.border_subtle
        }
      }),
    ]),
    children=[],
  )
}

///|
fn table_bottom_hairline() -> @ui_dsl.Node {
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
      @ui_dsl.left(0.0),
      @ui_dsl.right(0.0),
      @ui_dsl.bottom(0.0),
      @ui_dsl.h(1.0),
      @ui_dsl.pointer_events_none(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
    ]),
    children=[],
  )
}

///|
/// 2D virtualized data table with sticky header, frozen leading columns, clickable sort headers,
/// interactive right-edge column resize handles, optional multi-row selection with indeterminate
/// select-all header checkbox, optional expandable row panels, roving keyboard navigation,
/// and `AutomationDispatcher` scroll/query support.
pub fn virtual_table(
  row_count : () -> Int32,
  state~ : TableState,
  cell_text~ : (Int32, String) -> String,
  render_cell? : (Int32, String) -> @ui_dsl.Node,
  sorter? : (String, Int32, Int32) -> Int32,
  viewport_height~ : Float = 360.0,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  label~ : String = "Data Table",
  selectable~ : Bool = false,
  striped~ : Bool = false,
  loading~ : () -> Bool = fn() { false },
  empty_state? : () -> @ui_dsl.Node,
  summary? : (Array[Int32]) -> Array[(String, @ui_dsl.Node)],
  paginated~ : Bool = false,
  page_sizes~ : Array[Int32] = [],
  show_quick_jumper~ : Bool = false,
  render_expanded? : (Int32) -> @ui_dsl.Node,
  test_id? : String,
  on_row_select~ : (Int32) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let cols = state.ordered_columns()
  let has_expand = render_expanded is Some(_)
  let header_height : Float = 40.0
  let mut last_frozen_idx : Int32 = -1
  let mut first_right_fixed_idx : Int32 = -1
  for i in 0..<cols.length() {
    if cols[i].frozen || cols[i].fixed == ColumnFixed::Left {
      last_frozen_idx = i
    }
    if first_right_fixed_idx < 0 && cols[i].fixed == ColumnFixed::Right {
      first_right_fixed_idx = i
    }
  }
  let frozen_shadow = @ui_protocol.BoxShadow::new(
    offset_x=2.0,
    offset_y=0.0,
    blur=6.0,
    color=@ui_protocol.Color::rgba(0, 0, 0, 0.12),
  )
  let right_fixed_shadow = @ui_protocol.BoxShadow::new(
    offset_x=-2.0,
    offset_y=0.0,
    blur=6.0,
    color=@ui_protocol.Color::rgba(0, 0, 0, 0.12),
  )
  let all_projected = @ui_reactive.use_memo(fn() {
    state.projected_indices(row_count(), cell_text, sorter?)
  })
  let projected = @ui_reactive.use_memo(fn() {
    let all = all_projected.get()
    if !paginated {
      all
    } else {
      let ps = state.page_size.get()
      let eff_ps = if ps < 1 { 20 } else { ps }
      let total_p = (all.length() + eff_ps - 1) / eff_ps
      let max_p = if total_p < 1 { 1 } else { total_p }
      let p_raw = state.page.get()
      let p = if p_raw < 1 { 1 } else if p_raw > max_p { max_p } else { p_raw }
      let start = (p - 1) * eff_ps
      let end_raw = start + eff_ps
      let end = if end_raw > all.length() { all.length() } else { end_raw }
      let slice : Array[Int32] = Array(capacity=end - start)
      for i in start..<end {
        slice.push(all[i])
      }
      slice
    }
  })
  let col_text_align = fn(a : ColumnAlign) -> @ui_protocol.TextAlign {
    match a {
      Left => @ui_protocol.TextAlign::Left
      Center => @ui_protocol.TextAlign::Center
      Right => @ui_protocol.TextAlign::Right
    }
  }
  let col_justify = fn(a : ColumnAlign) -> @ui_protocol.Justify {
    match a {
      Left => @ui_protocol.Justify::Start
      Center => @ui_protocol.Justify::Center
      Right => @ui_protocol.Justify::End
    }
  }

  // Sticky Naive UI-grade header row split into 3 bands:
  // Left-fixed (expand + select + frozen) | Middle scrollable (synced via `scroll_x`) | Right-fixed.
  let scroll_x : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    (0.0 : Float),
  )
  let header_left_cells : Array[@ui_dsl.Node] = []
  let header_mid_cells : Array[@ui_dsl.Node] = []
  let header_right_cells : Array[@ui_dsl.Node] = []
  if has_expand {
    header_left_cells.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.position(@ui_protocol.PositionMode::Relative),
          @ui_dsl.w(32.0),
          @ui_dsl.h(header_height),
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.pad_xy(4.0, 0.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        ]),
        children=[table_vertical_hairline()],
      ),
    )
  }
  if selectable {
    let select_all_tid = test_id.map(fn(p) { "\{p}-select-all" })
    let header_chk = table_checkbox_node(
      fn() {
        let proj = all_projected.get()
        let total = proj.length()
        if total == 0 {
          return (false, false)
        }
        let mut count = 0
        for r in proj {
          if state.is_row_selected(r) {
            count += 1
          }
        }
        (count == total, count > 0 && count < total)
      },
      "Select all rows",
      test_id?=select_all_tid,
      fn() {
        let proj = all_projected.peek()
        let total = proj.length()
        let mut count = 0
        for r in proj {
          if @ui_reactive.untracked(fn() { state.is_row_selected(r) }) {
            count += 1
          }
        }
        if count == total && total > 0 {
          state.clear_selection()
        } else {
          state.selected_set.clear()
          for r in proj {
            state.selected_set[r] = true
          }
          state.selected_rows.set(proj.copy())
        }
      },
    )
    header_left_cells.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.position(@ui_protocol.PositionMode::Relative),
          @ui_dsl.w(36.0),
          @ui_dsl.h(header_height),
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.pad_xy(8.0, 0.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        ]),
        children=[header_chk, table_vertical_hairline()],
      ),
    )
  }
  let col_count = cols.length()
  for col_idx in 0..<col_count {
    let col = cols[col_idx]
    let cid = col.id
    let is_last_frozen = col.frozen && col_idx == last_frozen_idx
    let is_first_right_fixed = col.fixed == ColumnFixed::Right &&
      col_idx == first_right_fixed_idx
    let is_last_col = col_idx == col_count - 1
    let ta = col_text_align(col.align)
    let h_txt = @ui_dsl.text_dyn(
      fn() {
        let arrow = match state.sort.get() {
          Some(s) if s.column_id == cid =>
            match s.direction {
              SortDirection::Asc => " ▲"
              SortDirection::Desc => " ▼"
              SortDirection::None => ""
            }
          _ => ""
        }
        "\{col.title}\{arrow}"
      },
      size=t0.font_sm,
      weight=@ui_protocol.FontWeight::SemiBold,
      color=t0.text_primary,
      align=ta,
      overflow=@ui_protocol.TextOverflow::Ellipsis,
    )
    @ui_dsl.bind_text_style(h_txt, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: t.font_sm,
        weight: @ui_protocol.FontWeight::SemiBold,
        color: t.text_primary,
        align: ta,
        monospace: false,
      }
    })
    @ui_protocol.emit_set_layout(h_txt.id(), {
      ..@ui_protocol.LayoutStyle::empty(),
      width: Some(@ui_protocol.Size::Fill),
      min_width: Some(@ui_protocol.Size::Px(0.0)),
    })
    let hdr_tid = match test_id {
      Some(p) => Some("\{p}-col-\{cid}")
      None => None
    }
    let resize_tid = match test_id {
      Some(p) => Some("\{p}-col-resize-\{cid}")
      None => None
    }
    let resize_hovered = @ui_reactive.use_signal(false)
    let resize_active = @ui_reactive.use_signal(false)
    let resize_bar = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w(if is_last_frozen { (2.0 : Float) } else { (1.0 : Float) }),
        @ui_dsl.h_fill(),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if resize_active.get() || resize_hovered.get() {
            t.accent_primary
          } else if is_last_frozen {
            t.border_strong
          } else if is_last_col {
            @ui_protocol.Color::rgba(0, 0, 0, 0.0)
          } else {
            t.border_subtle
          }
        }),
      ]),
      children=[],
    )
    let resize_handle = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
        @ui_dsl.right(0.0),
        @ui_dsl.top(0.0),
        @ui_dsl.bottom(0.0),
        @ui_dsl.w(6.0),
        @ui_dsl.justify(@ui_protocol.Justify::End),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::EwResize),
      ]),
      test_id?=resize_tid,
      children=[resize_bar],
    )
    let dragging : Ref[Bool] = Ref(false)
    let start_x : Ref[Float] = Ref(0.0)
    let start_w : Ref[Float] = Ref(0.0)
    let resize_hid = @ui_protocol.register_handler(fn(evt) {
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerEnter,
          ..
        ) => resize_hovered.set(true)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerLeave,
          ..
        ) => resize_hovered.set(false)
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          x~,
          button~,
          ..
        ) =>
          if button == b'\x00' {
            dragging.val = true
            resize_active.set(true)
            start_x.val = x
            start_w.val = state.column_width_peek(cid)
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerMove,
          x~,
          ..
        ) =>
          if dragging.val {
            state.set_column_width(cid, start_w.val + (x - start_x.val))
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          ..
        ) =>
          if dragging.val {
            dragging.val = false
            resize_active.set(false)
          }
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      resize_handle.id(),
      @ui_protocol.EventKind::PointerEnter,
      resize_hid,
    )
    @ui_protocol.emit_bind_event(
      resize_handle.id(),
      @ui_protocol.EventKind::PointerLeave,
      resize_hid,
    )
    @ui_protocol.emit_bind_event(
      resize_handle.id(),
      @ui_protocol.EventKind::PointerDown,
      resize_hid,
    )
    @ui_protocol.emit_bind_event(
      resize_handle.id(),
      @ui_protocol.EventKind::PointerMove,
      resize_hid,
    )
    @ui_protocol.emit_bind_event(
      resize_handle.id(),
      @ui_protocol.EventKind::PointerUp,
      resize_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(resize_hid) })

    let cell_props : Array[@ui_dsl.StyleProp] = [
      @ui_dsl.position(@ui_protocol.PositionMode::Relative),
      @ui_dsl.h(header_height),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.pad_xy(12.0, 0.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.clip_overflow(),
      @ui_dsl.layout_dyn(fn() {
        {
          ..@ui_protocol.LayoutStyle::empty(),
          width: Some(@ui_protocol.Size::Px(state.column_width(cid))),
        }
      }),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if col.frozen {
          t.bg_surface_elevated
        } else {
          t.bg_surface_secondary
        }
      }),
    ]
    if col.sortable {
      cell_props.push(@ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer))
    }
    if is_last_frozen {
      cell_props.push(@ui_dsl.shadow(frozen_shadow))
    } else if is_first_right_fixed {
      cell_props.push(@ui_dsl.shadow(right_fixed_shadow))
    }
    let hdr_children : Array[@ui_dsl.Node] = [h_txt]
    if !col.filter_options.is_empty() {
      let f_sig = @ui_reactive.use_signal(
        state.column_filters.peek().get(cid).unwrap_or(""),
      )
      let f_opts : Array[(String, String)] = [("", "All")]
      for opt in col.filter_options {
        f_opts.push(opt)
      }
      let f_tid = test_id.map(fn(p) { "\{p}-filter-\{cid}" })
      let f_glyph = @ui_dsl.text_dyn(
        fn() {
          if state.column_filters.get().get(cid) is Some(_) {
            "▼"
          } else {
            "▽"
          }
        },
        size=11.0,
        color=t0.text_muted,
      )
      @ui_dsl.bind_text_style(f_glyph, fn() {
        let t = @ui_dsl.use_theme()
        {
          font_size: 11.0,
          weight: @ui_protocol.FontWeight::Regular,
          color: if state.column_filters.get().get(cid) is Some(_) {
            t.accent_primary
          } else {
            t.text_muted
          },
          align: @ui_protocol.TextAlign::Center,
          monospace: false,
        }
      })
      let f_wrap = @ui_dsl.row(
        padding=@ui_protocol.Edge::symmetric(vertical=2.0, horizontal=4.0),
        children=[f_glyph],
      )
      hdr_children.push(
        @ui_widgets.popselect(
          f_sig,
          f_opts,
          trigger=fn() { f_wrap },
          test_id?=f_tid,
          on_change=fn(v) { state.set_column_filter(cid, v) },
        ),
      )
    }
    hdr_children.push(resize_handle)
    let cell = @ui_dsl.row(
      style=@ui_dsl.Style::of(cell_props),
      test_id?=hdr_tid,
      children=hdr_children,
    )
    if col.sortable {
      let _ = @ui_base.headless_button(cell, "Sort by \{col.title}", on_press=fn() {
        let _ = state.toggle_sort(cid)
      })
    }
    if col.frozen || col.fixed == ColumnFixed::Left {
      header_left_cells.push(cell)
    } else if col.fixed == ColumnFixed::Right {
      header_right_cells.push(cell)
    } else {
      header_mid_cells.push(cell)
    }
  }
  let make_band_children = fn(
    left_c : Array[@ui_dsl.Node],
    mid_c : Array[@ui_dsl.Node],
    right_c : Array[@ui_dsl.Node],
    row_h : Float,
  ) -> (Array[@ui_dsl.Node], @ui_dsl.Node?) {
    let parts : Array[@ui_dsl.Node] = []
    for c in left_c {
      parts.push(c)
    }
    let mut mid_vp_out : @ui_dsl.Node? = None
    if !mid_c.is_empty() {
      let mid_strip = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.h(row_h),
          @ui_dsl.align(@ui_protocol.Align::Center),
        ]),
        children=mid_c,
      )
      @ui_dsl.bind_transform(mid_strip, fn() {
        @ui_protocol.Transform2D::translate(-scroll_x.get(), 0.0)
      })
      let mid_vp = @ui_dsl.scroll_container(
        scrollbar_mode=@ui_protocol.ScrollbarMode::Hidden,
        style=@ui_dsl.Style::of([
          @ui_dsl.flex_grow(1.0),
          @ui_dsl.shrinkable(),
          @ui_dsl.min_width(@ui_protocol.Size::Px(0.0)),
          @ui_dsl.h(row_h),
        ]),
        children=[mid_strip],
      )
      mid_vp_out = Some(mid_vp)
      parts.push(mid_vp)
    }
    for c in right_c {
      parts.push(c)
    }
    (parts, mid_vp_out)
  }
  let (hdr_parts, header_mid_vp) = make_band_children(
    header_left_cells, header_mid_cells, header_right_cells, header_height,
  )
  let mid_vp_rect = match header_mid_vp {
    Some(vp) => Some(@ui_dsl.use_node_rect(vp))
    None => None
  }
  let mid_content_w = @ui_reactive.use_memo(fn() -> Float {
    let mut sum : Float = 0.0
    for col in cols {
      if !col.frozen && col.fixed == ColumnFixed::None {
        sum = sum + state.column_width(col.id)
      }
    }
    sum
  })
  let max_scroll_x = @ui_reactive.use_memo(fn() -> Float {
    let vp_w : Float = match mid_vp_rect {
      Some(rs) => rs.get().width
      None => (0.0 : Float)
    }
    if vp_w <= (1.0 : Float) {
      (0.0 : Float)
    } else {
      let diff = mid_content_w.get() - vp_w
      if diff > (0.0 : Float) {
        diff
      } else {
        (0.0 : Float)
      }
    }
  })
  let clamp_scroll_x = fn(next : Float) -> Float {
    let hi = @ui_reactive.untracked(fn() { max_scroll_x.get() })
    if next < (0.0 : Float) {
      (0.0 : Float)
    } else if next > hi {
      hi
    } else {
      next
    }
  }
  let header_row = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(header_height),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.clip_overflow(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
    ]),
    children=hdr_parts,
  )
  let header_divider = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h(1.0),
      @ui_dsl.flex_shrink(0.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
    ]),
    children=[],
  )

  // Virtualized body rows reusing `ui_widgets::virtual_list_dynamic`.
  let build_body = fn() -> @ui_dsl.Node {
    @ui_widgets.virtual_list_dynamic(
      fn() { projected.get().length() },
      state=state.list_state,
      viewport_height~,
      width=@ui_protocol.Size::Fill,
      auto_row_height=has_expand,
      label~,
      test_id?=test_id.map(fn(p) { "\{p}-body" }),
      on_agent_query=fn(q) {
        let ql = q.trim().to_lower()
        let rows = projected.peek()
        let hits : Array[Int32] = []
        for i in 0..<rows.length() {
          let orig = rows[i]
          for col in cols {
            if cell_text(orig, col.id).to_lower().contains(ql) {
              hits.push(i)
              break
            }
          }
        }
        hits
      },
      fn(vis_idx) {
        let orig_row_get = fn() -> Int32 {
          let rows = projected.get()
          if vis_idx >= 0 && vis_idx < rows.length() {
            rows[vis_idx]
          } else {
            vis_idx
          }
        }
        let orig_row_peek = fn() -> Int32 {
          let rows = projected.peek()
          if vis_idx >= 0 && vis_idx < rows.length() {
            rows[vis_idx]
          } else {
            vis_idx
          }
        }
        let init_orig_row = orig_row_peek()
        let row_hovered = @ui_reactive.use_signal(false)
        let row_left_cells : Array[@ui_dsl.Node] = []
        let row_mid_cells : Array[@ui_dsl.Node] = []
        let row_right_cells : Array[@ui_dsl.Node] = []
        if has_expand {
          let exp_tid = test_id.map(fn(p) { "\{p}-expand-\{init_orig_row}" })
          let chevron = @ui_dsl.text_dyn(
            fn() {
              if state.is_row_expanded(orig_row_get()) {
                "▾"
              } else {
                "▸"
              }
            },
            size=12.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color=t0.text_secondary,
            align=@ui_protocol.TextAlign::Center,
          )
          @ui_dsl.bind_text_style(chevron, fn() {
            let t = @ui_dsl.use_theme()
            {
              font_size: 12.0,
              weight: @ui_protocol.FontWeight::SemiBold,
              color: if state.is_row_expanded(orig_row_get()) {
                t.accent_primary
              } else {
                t.text_secondary
              },
              align: @ui_protocol.TextAlign::Center,
              monospace: false,
            }
          })
          let exp_btn = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(32.0),
              @ui_dsl.h_fill(),
              @ui_dsl.flex_shrink(0.0),
              @ui_dsl.pad_xy(4.0, 0.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
              @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
            ]),
            test_id?=exp_tid,
            children=[chevron],
          )
          let _ = @ui_base.headless_button(
            exp_btn,
            "Toggle expand row \{init_orig_row}",
            on_press=fn() { state.toggle_row_expand(orig_row_peek()) },
          )
          row_left_cells.push(exp_btn)
        }
        if selectable {
          let row_chk_tid = test_id.map(fn(p) {
            "\{p}-select-row-\{init_orig_row}"
          })
          let row_chk = table_checkbox_node(
            fn() { (state.is_row_selected(orig_row_get()), false) },
            "Select row \{init_orig_row}",
            test_id?=row_chk_tid,
            fn() { state.toggle_row_selection(orig_row_peek()) },
          )
          row_left_cells.push(
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w(36.0),
                @ui_dsl.h_fill(),
                @ui_dsl.flex_shrink(0.0),
                @ui_dsl.pad_xy(8.0, 0.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::Center),
              ]),
              children=[row_chk],
            ),
          )
        }
        for col_idx in 0..<col_count {
          let col = cols[col_idx]
          let cid = col.id
          let is_last_frozen = col.frozen && col_idx == last_frozen_idx
          let is_first_right_fixed = col.fixed == ColumnFixed::Right &&
            col_idx == first_right_fixed_idx
          let is_pinned = col.frozen || col.fixed != ColumnFixed::None
          let cell_ta = col_text_align(col.align)
          let cell_props : Array[@ui_dsl.StyleProp] = [
            @ui_dsl.position(@ui_protocol.PositionMode::Relative),
            @ui_dsl.h_fill(),
            @ui_dsl.flex_shrink(0.0),
            @ui_dsl.pad_xy(12.0, 0.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(col_justify(col.align)),
            @ui_dsl.clip_overflow(),
            @ui_dsl.layout_dyn(fn() {
              {
                ..@ui_protocol.LayoutStyle::empty(),
                width: Some(@ui_protocol.Size::Px(state.column_width(cid))),
              }
            }),
          ]
          if is_pinned {
            cell_props.push(
              @ui_dsl.bg_dyn(fn() {
                let t = @ui_dsl.use_theme()
                let cur_orig = orig_row_get()
                if state.selected_row.get() == cur_orig ||
                  (selectable && state.is_row_selected(cur_orig)) {
                  table_color_alpha(t.accent_primary, 0.12)
                } else if row_hovered.get() {
                  t.bg_surface_secondary
                } else {
                  t.bg_surface_elevated
                }
              }),
            )
          }
          let cell_content = match render_cell {
            Some(render_fn) =>
              @ui_dsl.for_each(fn() { [orig_row_get()] }, key=fn(r) { r }, fn(
                r,
              ) {
                render_fn(r, cid)
              })
            None => {
              let cell_txt = @ui_dsl.text_dyn(
                fn() { cell_text(orig_row_get(), cid) },
                size=t0.font_sm,
                color=t0.text_primary,
                align=cell_ta,
                overflow=@ui_protocol.TextOverflow::Ellipsis,
              )
              @ui_dsl.bind_text_style(cell_txt, fn() {
                let t = @ui_dsl.use_theme()
                {
                  font_size: t.font_sm,
                  weight: @ui_protocol.FontWeight::Regular,
                  color: t.text_primary,
                  align: cell_ta,
                  monospace: false,
                }
              })
              @ui_protocol.emit_set_layout(cell_txt.id(), {
                ..@ui_protocol.LayoutStyle::empty(),
                width: Some(@ui_protocol.Size::Fill),
                min_width: Some(@ui_protocol.Size::Px(0.0)),
              })
              cell_txt
            }
          }
          let cell_children : Array[@ui_dsl.Node] = [cell_content]
          if is_last_frozen {
            cell_props.push(@ui_dsl.shadow(frozen_shadow))
            cell_children.push(table_vertical_hairline(strong=true))
          } else if is_first_right_fixed {
            cell_props.push(@ui_dsl.shadow(right_fixed_shadow))
          }
          let cell_node = @ui_dsl.row(
            style=@ui_dsl.Style::of(cell_props),
            children=cell_children,
          )
          if col.frozen || col.fixed == ColumnFixed::Left {
            row_left_cells.push(cell_node)
          } else if col.fixed == ColumnFixed::Right {
            row_right_cells.push(cell_node)
          } else {
            row_mid_cells.push(cell_node)
          }
        }
        let rh = Float::from_double(state.list_state.row_height(vis_idx))
        let (row_parts, _) = make_band_children(
          row_left_cells, row_mid_cells, row_right_cells, rh,
        )
        row_parts.push(table_bottom_hairline())
        let row_node = @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.position(@ui_protocol.PositionMode::Relative),
            @ui_dsl.w_fill(),
            @ui_dsl.h(rh),
            @ui_dsl.flex_shrink(0.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.bg_dyn(fn() {
              let t = @ui_dsl.use_theme()
              let cur_orig = orig_row_get()
              if state.selected_row.get() == cur_orig ||
                (selectable && state.is_row_selected(cur_orig)) {
                table_color_alpha(t.accent_primary, 0.12)
              } else if row_hovered.get() {
                t.bg_surface_secondary
              } else if striped && vis_idx % 2 == 1 {
                table_color_alpha(t.bg_surface_secondary, 0.45)
              } else {
                t.bg_surface
              }
            }),
          ]),
          children=row_parts,
        )
        let handler = @ui_protocol.register_handler(fn(evt) {
          match evt {
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerEnter,
              ..
            ) => row_hovered.set(true)
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::PointerLeave,
              ..
            ) => row_hovered.set(false)
            @ui_protocol.EventFrame::Pointer(
              kind=@ui_protocol.EventKind::Click,
              ..
            ) => {
              let cur_orig = orig_row_peek()
              state.selected_row.set(cur_orig)
              on_row_select(cur_orig)
            }
            @ui_protocol.EventFrame::Key(
              kind=@ui_protocol.EventKind::KeyDown,
              key_code~,
              ..
            ) => {
              let total = projected.peek().length()
              match
                @ui_base.handle_roving_key(
                  key_code,
                  vis_idx,
                  total,
                  orientation=@ui_base.NavOrientation::Vertical,
                  wrap=false,
                ) {
                @ui_base.RovingKeyAction::MoveTo(next_vis) =>
                  if next_vis >= 0 && next_vis < total {
                    let target_row = projected.peek()[next_vis]
                    state.selected_row.set(target_row)
                    state.list_state.scroll_to_index(next_vis)
                    on_row_select(target_row)
                  }
                _ => ()
              }
            }
            _ => ()
          }
        })
        @ui_protocol.emit_bind_event(
          row_node.id(),
          @ui_protocol.EventKind::PointerEnter,
          handler,
        )
        @ui_protocol.emit_bind_event(
          row_node.id(),
          @ui_protocol.EventKind::PointerLeave,
          handler,
        )
        @ui_protocol.emit_bind_event(
          row_node.id(),
          @ui_protocol.EventKind::Click,
          handler,
        )
        @ui_protocol.emit_bind_event(
          row_node.id(),
          @ui_protocol.EventKind::KeyDown,
          handler,
        )
        @ui_reactive.on_cleanup(fn() {
          @ui_protocol.unregister_handler(handler)
        })
        match render_expanded {
          Some(render_exp) => {
            let expanded_host = @ui_dsl.for_each(
              fn() {
                let r = orig_row_get()
                if state.is_row_expanded(r) {
                  [r]
                } else {
                  []
                }
              },
              key=fn(r) { r },
              fn(r) {
                let exp_panel_tid = test_id.map(fn(p) {
                  "\{p}-expanded-panel-\{r}"
                })
                @ui_dsl.column(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.position(@ui_protocol.PositionMode::Relative),
                    @ui_dsl.w_fill(),
                    @ui_dsl.pad_xy(16.0, 10.0),
                    @ui_dsl.bg_dyn(fn() {
                      @ui_dsl.use_theme().bg_surface_secondary
                    }),
                  ]),
                  test_id?=exp_panel_tid,
                  children=[render_exp(r), table_bottom_hairline()],
                )
              },
            )
            @ui_dsl.column(width=@ui_protocol.Size::Fill, children=[
              row_node, expanded_host,
            ])
          }
          None => row_node
        }
      },
    )
  }

  let body_or_empty = @ui_dsl.show(
    fn() { projected.get().length() > 0 },
    fn() { build_body() },
    fallback=fn() {
      match empty_state {
        Some(render_empty) => render_empty()
        None =>
          @ui_dsl.column(
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(viewport_height),
            align=@ui_protocol.Align::Center,
            justify=@ui_protocol.Justify::Center,
            test_id?=test_id.map(fn(p) { "\{p}-empty" }),
            children=[
              @ui_widgets.empty_state(
                "No Data",
                description="No matching rows found",
              ),
            ],
          )
      }
    },
  )
  let table_children : Array[@ui_dsl.Node] = [
    header_row,
    header_divider,
    @ui_widgets.spin_box(
      loading,
      body_or_empty,
      test_id?=test_id.map(fn(p) { "\{p}-spin" }),
    ),
  ]
  if summary is Some(build_summary) {
    let sum_rev : Ref[Int32] = Ref(0)
    let sum_key_memo = @ui_reactive.use_memo(fn() {
      let proj = all_projected.get()
      sum_rev.val = sum_rev.val + 1
      [(sum_rev.val, proj)]
    })
    let sum_row = @ui_dsl.for_each(
      fn() { sum_key_memo.get() },
      key=fn(pair) { pair.0 },
      fn(pair) {
        let entries = build_summary(pair.1)
        let sum_map : Map[String, @ui_dsl.Node] = Map([])
        for e in entries {
          sum_map[e.0] = e.1
        }
        let sum_left : Array[@ui_dsl.Node] = []
        let sum_mid : Array[@ui_dsl.Node] = []
        let sum_right : Array[@ui_dsl.Node] = []
        if has_expand {
          sum_left.push(@ui_dsl.row(width=@ui_protocol.Size::Px(32.0)))
        }
        if selectable {
          sum_left.push(@ui_dsl.row(width=@ui_protocol.Size::Px(36.0)))
        }
        for col in cols {
          let cid = col.id
          let content = match sum_map.get(cid) {
            Some(n) => n
            None => @ui_dsl.text("")
          }
          let sc = @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.h(36.0),
              @ui_dsl.flex_shrink(0.0),
              @ui_dsl.pad_xy(12.0, 0.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(col_justify(col.align)),
              @ui_dsl.layout_dyn(fn() {
                {
                  ..@ui_protocol.LayoutStyle::empty(),
                  width: Some(@ui_protocol.Size::Px(state.column_width(cid))),
                }
              }),
            ]),
            children=[content],
          )
          if col.frozen || col.fixed == ColumnFixed::Left {
            sum_left.push(sc)
          } else if col.fixed == ColumnFixed::Right {
            sum_right.push(sc)
          } else {
            sum_mid.push(sc)
          }
        }
        let (sum_parts, _) = make_band_children(
          sum_left, sum_mid, sum_right, 36.0,
        )
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          ]),
          test_id?=test_id.map(fn(p) { "\{p}-summary" }),
          children=sum_parts,
        )
      },
    )
    let summary_divider = @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(1.0),
        @ui_dsl.flex_shrink(0.0),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
      ]),
      children=[],
    )
    table_children.push(summary_divider)
    table_children.push(sum_row)
  }
  // Synchronized horizontal scrollbar strip shown whenever scrollable middle columns overflow.
  let hscroll_bar = @ui_dsl.show(fn() { max_scroll_x.get() > (1.0 : Float) }, fn() {
    let thumb = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.h(6.0),
        @ui_dsl.radius(3.0),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_strong }),
        @ui_dsl.layout_dyn(fn() {
          let vp_w : Float = match mid_vp_rect {
            Some(rs) => rs.get().width
            None => (200.0 : Float)
          }
          let total_w = mid_content_w.get()
          let ratio = if total_w > (1.0 : Float) {
            vp_w / total_w
          } else {
            (1.0 : Float)
          }
          let tw = vp_w * ratio
          let clamped = if tw < (32.0 : Float) {
            (32.0 : Float)
          } else if tw > vp_w {
            vp_w
          } else {
            tw
          }
          {
            ..@ui_protocol.LayoutStyle::empty(),
            width: Some(@ui_protocol.Size::Px(clamped)),
          }
        }),
      ]),
      children=[],
    )
    @ui_dsl.bind_transform(thumb, fn() {
      let vp_w : Float = match mid_vp_rect {
        Some(rs) => rs.get().width
        None => (200.0 : Float)
      }
      let max_sx = max_scroll_x.get()
      let total_w = mid_content_w.get()
      let ratio = if total_w > (1.0 : Float) {
        vp_w / total_w
      } else {
        (1.0 : Float)
      }
      let tw = {
        let raw = vp_w * ratio
        if raw < (32.0 : Float) {
          (32.0 : Float)
        } else if raw > vp_w {
          vp_w
        } else {
          raw
        }
      }
      let travel = vp_w - tw
      let tx = if max_sx > (0.5 : Float) && travel > (0.0 : Float) {
        scroll_x.get() / max_sx * travel
      } else {
        (0.0 : Float)
      }
      @ui_protocol.Transform2D::translate(tx, 0.0)
    })
    let track = @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.h(12.0),
        @ui_dsl.pad_xy(4.0, 3.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      ]),
      test_id?=test_id.map(fn(p) { "\{p}-hscroll" }),
      children=[thumb],
    )
    let track_rect = @ui_dsl.use_node_rect(track)
    let h_dragging : Ref[Bool] = Ref(false)
    let h_hid = @ui_protocol.register_handler(fn(evt) {
      let jump_to = fn(px : Float) {
        let r = track_rect.peek()
        if r.width > (1.0 : Float) {
          let frac = (px - r.x) / r.width
          let c_frac = if frac < (0.0 : Float) {
            (0.0 : Float)
          } else if frac > (1.0 : Float) {
            (1.0 : Float)
          } else {
            frac
          }
          let hi = @ui_reactive.untracked(fn() { max_scroll_x.get() })
          scroll_x.set(c_frac * hi)
        }
      }
      match evt {
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerDown,
          x~,
          button~,
          ..
        ) =>
          if button == b'\x00' {
            h_dragging.val = true
            jump_to(x)
          }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerMove,
          x~,
          ..
        ) => if h_dragging.val { jump_to(x) }
        @ui_protocol.EventFrame::Pointer(
          kind=@ui_protocol.EventKind::PointerUp,
          ..
        ) => h_dragging.val = false
        _ => ()
      }
    })
    @ui_protocol.emit_bind_event(
      track.id(),
      @ui_protocol.EventKind::PointerDown,
      h_hid,
    )
    @ui_protocol.emit_bind_event(
      track.id(),
      @ui_protocol.EventKind::PointerMove,
      h_hid,
    )
    @ui_protocol.emit_bind_event(
      track.id(),
      @ui_protocol.EventKind::PointerUp,
      h_hid,
    )
    @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(h_hid) })
    track
  })
  let body_with_hscroll = @ui_dsl.column(width=@ui_protocol.Size::Fill, children=[
    @ui_widgets.spin_box(
      loading,
      body_or_empty,
      test_id?=test_id.map(fn(p) { "\{p}-spin" }),
    ),
    hscroll_bar,
  ])
  table_children[2] = body_with_hscroll
  let table_card = @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.clip_overflow(),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() {
        ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
      }),
    ]),
    width~,
    radius=t0.radius_md,
    border_width=1.0,
    border_color=t0.border_subtle,
    test_id?,
    children=table_children,
  )
  let wheel_hid = @ui_protocol.register_handler(fn(evt) {
    match evt {
      @ui_protocol.EventFrame::Scroll(dx~, ..) =>
        if dx != (0.0 : Float) {
          scroll_x.set(clamp_scroll_x(scroll_x.peek() + dx))
        }
      _ => ()
    }
  })
  @ui_protocol.emit_bind_event(
    table_card.id(),
    @ui_protocol.EventKind::Scroll,
    wheel_hid,
  )
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(wheel_hid) })
  if !paginated {
    table_card
  } else {
    let pager = @ui_dsl.for_each(
      fn() {
        let total_n = all_projected.get().length()
        let ps = state.page_size.get()
        let eff_ps = if ps < 1 { 20 } else { ps }
        let tp = (total_n + eff_ps - 1) / eff_ps
        [(if tp < 1 { 1 } else { tp }, total_n)]
      },
      key=fn(pair) { "\{pair.0}:\{pair.1}" },
      fn(pair) {
        @ui_widgets.pagination(
          state.page,
          pair.0,
          page_size=state.page_size,
          page_sizes~,
          show_quick_jumper~,
          item_count=pair.1,
          test_id?=test_id.map(fn(p) { "\{p}-pagination" }),
        )
      },
    )
    @ui_dsl.column(width~, gap=10.0, children=[
      table_card,
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        justify=@ui_protocol.Justify::End,
        children=[pager],
      ),
    ])
  }
}

///|
/// Lightweight non-virtualized static HTML-like `table` (`NTable`) for small summary grids,
/// API specs, and key-value matrices.
pub fn table(
  headers : Array[String],
  rows : Array[Array[@ui_dsl.Node]],
  striped~ : Bool = false,
  bordered~ : Bool = true,
  size~ : @ui_dsl.ControlSize = @ui_dsl.ControlSize::Medium,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let (py, px, fs) : (Float, Float, Float) = match size {
    Tiny => (5.0, 8.0, 12.0)
    Small => (7.0, 10.0, 13.0)
    Medium => (10.0, 12.0, 13.5)
    Large => (13.0, 16.0, 14.5)
  }
  let hdr_cells : Array[@ui_dsl.Node] = []
  for h in headers {
    let ht = @ui_dsl.text(
      h,
      size=fs,
      weight=@ui_protocol.FontWeight::SemiBold,
      color=t0.text_primary,
    )
    @ui_dsl.bind_text_style(ht, fn() {
      let t = @ui_dsl.use_theme()
      {
        font_size: fs,
        weight: @ui_protocol.FontWeight::SemiBold,
        color: t.text_primary,
        align: @ui_protocol.TextAlign::Left,
        monospace: false,
      }
    })
    hdr_cells.push(
      @ui_dsl.row(
        flex_grow=1.0,
        min_width=@ui_protocol.Size::Px(0.0),
        padding=@ui_protocol.Edge::symmetric(vertical=py, horizontal=px),
        align=@ui_protocol.Align::Center,
        children=[ht],
      ),
    )
  }
  let all_rows : Array[@ui_dsl.Node] = [
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.w_fill(),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      ]),
      children=hdr_cells,
    ),
  ]
  for r_idx in 0..<rows.length() {
    let r = rows[r_idx]
    let cells : Array[@ui_dsl.Node] = []
    for cell in r {
      cells.push(
        @ui_dsl.row(
          flex_grow=1.0,
          min_width=@ui_protocol.Size::Px(0.0),
          padding=@ui_protocol.Edge::symmetric(vertical=py, horizontal=px),
          align=@ui_protocol.Align::Center,
          children=[cell],
        ),
      )
    }
    all_rows.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.position(@ui_protocol.PositionMode::Relative),
          @ui_dsl.w_fill(),
          @ui_dsl.bg_dyn(fn() {
            let t = @ui_dsl.use_theme()
            if striped && r_idx % 2 == 1 {
              table_color_alpha(t.bg_surface_secondary, 0.42)
            } else {
              t.bg_surface
            }
          }),
        ]),
        children=cells,
      ),
    )
  }
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.clip_overflow(),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if bordered {
          ((1.0 : Float), t.border_subtle)
        } else {
          ((0.0 : Float), @ui_protocol.Color::rgba(0, 0, 0, 0.0))
        }
      }),
    ]),
    test_id?,
    children=all_rows,
  )
}
