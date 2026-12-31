///|
/// Column sorting direction for `TableState` and `virtual_table`.
#derive(Eq, Debug)
pub(all) enum SortDirection {
  None
  Asc
  Desc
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
) -> TableColumn {
  { id, title, width, min_width, sortable, frozen, }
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
  selected_row : @ui_reactive.Signal[Int32]
  selected_rows : @ui_reactive.Signal[Array[Int32]]
  expanded_rows : @ui_reactive.Signal[Array[Int32]]
  list_state : @ui_widgets.VirtualListState
}

///|
/// Create a `TableState` for `columns` and default `row_height`.
pub fn TableState::new(
  columns : Array[TableColumn],
  row_height~ : Double = 36.0,
) -> TableState {
  let widths : Map[String, Float] = Map([])
  for col in columns {
    widths[col.id] = if col.width < col.min_width {
      col.min_width
    } else {
      col.width
    }
  }
  {
    columns: columns.copy(),
    col_widths: @ui_reactive.use_signal(widths),
    sort: @ui_reactive.use_signal(None),
    filter_query: @ui_reactive.use_signal(""),
    selected_row: @ui_reactive.use_signal(-1),
    selected_rows: @ui_reactive.use_signal([]),
    expanded_rows: @ui_reactive.use_signal([]),
    list_state: @ui_widgets.VirtualListState::new(default_height=row_height),
  }
}

///|
/// Read the current pixel width of column `col_id` (subscribes reactively inside effects).
pub fn TableState::column_width(self : TableState, col_id : String) -> Float {
  match self.col_widths.get().get(col_id) {
    Some(w) => w
    None => 120.0
  }
}

///|
/// Read the current pixel width of column `col_id` without subscribing (safe in pointer handlers).
pub fn TableState::column_width_peek(
  self : TableState,
  col_id : String,
) -> Float {
  match self.col_widths.peek().get(col_id) {
    Some(w) => w
    None => 120.0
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
  let next = self.col_widths.peek().copy()
  next[col_id] = clamped
  self.col_widths.set(next)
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
fn table_array_contains(arr : Array[Int32], target : Int32) -> Bool {
  for v in arr {
    if v == target {
      return true
    }
  }
  false
}

///|
/// Toggle multi-row selection for `row_idx`.
pub fn TableState::toggle_row_selection(
  self : TableState,
  row_idx : Int32,
) -> Unit {
  let cur = self.selected_rows.peek()
  let next : Array[Int32] = []
  let mut found = false
  for r in cur {
    if r == row_idx {
      found = true
    } else {
      next.push(r)
    }
  }
  if !found {
    next.push(row_idx)
  }
  self.selected_rows.set(next)
}

///|
/// Check reactively whether `row_idx` is in `selected_rows`.
pub fn TableState::is_row_selected(self : TableState, row_idx : Int32) -> Bool {
  table_array_contains(self.selected_rows.get(), row_idx)
}

///|
/// Select all row indices in `0..<total`.
pub fn TableState::select_all_rows(self : TableState, total : Int32) -> Unit {
  if total <= 0 {
    self.selected_rows.set([])
    return
  }
  let next : Array[Int32] = Array(capacity=total)
  for r in 0..<total {
    next.push(r)
  }
  self.selected_rows.set(next)
}

///|
/// Clear all selected rows.
pub fn TableState::clear_selection(self : TableState) -> Unit {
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
  let seen : Map[Int32, Bool] = Map([])
  let mut count = 0
  for r in sel {
    if r >= 0 && r < total && !seen.contains(r) {
      seen[r] = true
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
  let cur = self.expanded_rows.peek()
  let next : Array[Int32] = []
  let mut found = false
  for r in cur {
    if r == row_idx {
      found = true
    } else {
      next.push(r)
    }
  }
  if !found {
    next.push(row_idx)
  }
  self.expanded_rows.set(next)
}

///|
/// Check reactively whether `row_idx` is currently expanded.
pub fn TableState::is_row_expanded(self : TableState, row_idx : Int32) -> Bool {
  table_array_contains(self.expanded_rows.get(), row_idx)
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
/// Return columns ordered with frozen columns pinned first, preserving relative order.
pub fn TableState::ordered_columns(self : TableState) -> Array[TableColumn] {
  let out : Array[TableColumn] = Array(capacity=self.columns.length())
  for col in self.columns {
    if col.frozen {
      out.push(col)
    }
  }
  for col in self.columns {
    if !col.frozen {
      out.push(col)
    }
  }
  out
}

///|
/// Compute filtered and sorted row indices over `row_count` given a cell text extractor `cell_text(row, col_id)`.
pub fn TableState::projected_indices(
  self : TableState,
  row_count : Int32,
  cell_text : (Int32, String) -> String,
) -> Array[Int32] {
  let q = self.filter_query.get().trim().to_lower()
  let out : Array[Int32] = []
  for r in 0..<row_count {
    if q.length() == 0 {
      out.push(r)
    } else {
      let mut matched = false
      for col in self.columns {
        if cell_text(r, col.id).to_lower().contains(q) {
          matched = true
          break
        }
      }
      if matched {
        out.push(r)
      }
    }
  }
  if self.sort.get() is Some(s) && s.direction != SortDirection::None {
    let cid = s.column_id
    let asc = s.direction == SortDirection::Asc
    out.sort_by(fn(a, b) {
      let cmp = cell_text(a, cid).lexical_compare(cell_text(b, cid))
      if asc {
        cmp
      } else {
        -cmp
      }
    })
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
/// 2D virtualized data table with sticky header, frozen leading columns, clickable sort headers,
/// interactive right-edge column resize handles, optional multi-row selection with indeterminate
/// select-all header checkbox, optional expandable row panels, roving keyboard navigation,
/// and `AutomationDispatcher` scroll/query support.
pub fn virtual_table(
  row_count : () -> Int32,
  state~ : TableState,
  cell_text~ : (Int32, String) -> String,
  viewport_height~ : Float = 360.0,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  label~ : String = "Data Table",
  selectable~ : Bool = false,
  render_expanded? : (Int32) -> @ui_dsl.Node,
  test_id? : String,
  on_row_select~ : (Int32) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let cols = state.ordered_columns()
  let has_expand = render_expanded is Some(_)
  let mut last_frozen_idx : Int32 = -1
  for i in 0..<cols.length() {
    if cols[i].frozen {
      last_frozen_idx = i
    }
  }
  let frozen_shadow = @ui_protocol.BoxShadow::new(
    offset_x=2.0,
    offset_y=0.0,
    blur=6.0,
    color=@ui_protocol.Color::rgba(0, 0, 0, 0.12),
  )
  let projected = @ui_reactive.use_memo(fn() {
    state.projected_indices(row_count(), cell_text)
  })

  // Sticky header row with optional expand spacer, select-all checkbox, sort toggles,
  // frozen column elevation styling, and 6px right-edge column resize handles.
  let header_cells : Array[@ui_dsl.Node] = []
  if has_expand {
    header_cells.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(32.0),
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.pad_xy(4.0, 8.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
        ]),
        children=[],
      ),
    )
  }
  if selectable {
    let select_all_tid = test_id.map(fn(p) { "\{p}-select-all" })
    let header_chk = table_checkbox_node(
      fn() { state.selection_state(row_count()) },
      "Select all rows",
      test_id?=select_all_tid,
      fn() {
        let total = @ui_reactive.untracked(row_count)
        let (all_sel, _) = @ui_reactive.untracked(fn() {
          state.selection_state(total)
        })
        if all_sel {
          state.clear_selection()
        } else {
          state.select_all_rows(total)
        }
      },
    )
    header_cells.push(
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(36.0),
          @ui_dsl.flex_shrink(0.0),
          @ui_dsl.pad_xy(8.0, 8.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          @ui_dsl.border_dyn(fn() {
            ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
          }),
        ]),
        children=[header_chk],
      ),
    )
  }
  for col_idx in 0..<cols.length() {
    let col = cols[col_idx]
    let cid = col.id
    let is_last_frozen = col.frozen && col_idx == last_frozen_idx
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
    )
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
        @ui_dsl.w(if is_last_frozen { (2.0 : Float) } else { (1.5 : Float) }),
        @ui_dsl.h_fill(),
        @ui_dsl.bg_dyn(fn() {
          let t = @ui_dsl.use_theme()
          if resize_active.get() || resize_hovered.get() {
            t.accent_primary
          } else if is_last_frozen {
            t.border_strong
          } else {
            @ui_protocol.Color::rgba(0, 0, 0, 0.0)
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
      @ui_dsl.pad_xy(10.0, 8.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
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
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if is_last_frozen {
          ((1.0 : Float), t.border)
        } else {
          ((1.0 : Float), t.border_subtle)
        }
      }),
    ]
    if is_last_frozen {
      cell_props.push(@ui_dsl.shadow(frozen_shadow))
      cell_props.push(@ui_dsl.z_index(2))
    } else if col.frozen {
      cell_props.push(@ui_dsl.z_index(1))
    }
    let cell = @ui_dsl.row(
      style=@ui_dsl.Style::of(cell_props),
      test_id?=hdr_tid,
      children=[h_txt, resize_handle],
    )
    if col.sortable {
      let _ = @ui_base.headless_button(cell, "Sort by \{col.title}", on_press=fn() {
        let _ = state.toggle_sort(cid)
      })
    }
    header_cells.push(cell)
  }
  let header_row = @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    children=header_cells,
  )

  // Virtualized body rows reusing `ui_widgets::virtual_list_dynamic`.
  let body = @ui_widgets.virtual_list_dynamic(
    fn() { projected.get().length() },
    state=state.list_state,
    viewport_height~,
    width=@ui_protocol.Size::Fill,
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
      let rows = projected.peek()
      let orig_row = if vis_idx >= 0 && vis_idx < rows.length() {
        rows[vis_idx]
      } else {
        vis_idx
      }
      let row_cells : Array[@ui_dsl.Node] = []
      if has_expand {
        let exp_tid = test_id.map(fn(p) { "\{p}-expand-\{orig_row}" })
        let chevron = @ui_dsl.text_dyn(
          fn() { if state.is_row_expanded(orig_row) { "▾" } else { "▸" } },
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
            color: if state.is_row_expanded(orig_row) {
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
            @ui_dsl.flex_shrink(0.0),
            @ui_dsl.pad_xy(4.0, 6.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::Center),
            @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          ]),
          test_id?=exp_tid,
          children=[chevron],
        )
        let _ = @ui_base.headless_button(
          exp_btn,
          "Toggle expand row \{orig_row}",
          on_press=fn() { state.toggle_row_expand(orig_row) },
        )
        row_cells.push(exp_btn)
      }
      if selectable {
        let row_chk_tid = test_id.map(fn(p) { "\{p}-select-row-\{orig_row}" })
        let row_chk = table_checkbox_node(
          fn() { (state.is_row_selected(orig_row), false) },
          "Select row \{orig_row}",
          test_id?=row_chk_tid,
          fn() { state.toggle_row_selection(orig_row) },
        )
        row_cells.push(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(36.0),
              @ui_dsl.flex_shrink(0.0),
              @ui_dsl.pad_xy(8.0, 6.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.justify(@ui_protocol.Justify::Center),
            ]),
            children=[row_chk],
          ),
        )
      }
      for col_idx in 0..<cols.length() {
        let col = cols[col_idx]
        let cid = col.id
        let is_last_frozen = col.frozen && col_idx == last_frozen_idx
        let val = cell_text(orig_row, cid)
        let cell_props : Array[@ui_dsl.StyleProp] = [
          @ui_dsl.position(@ui_protocol.PositionMode::Relative),
          @ui_dsl.pad_xy(10.0, 6.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.layout_dyn(fn() {
            {
              ..@ui_protocol.LayoutStyle::empty(),
              width: Some(@ui_protocol.Size::Px(state.column_width(cid))),
            }
          }),
        ]
        if col.frozen {
          cell_props.push(
            @ui_dsl.bg_dyn(fn() {
              let t = @ui_dsl.use_theme()
              if state.selected_row.get() == orig_row ||
                (selectable && state.is_row_selected(orig_row)) {
                t.bg_surface_secondary
              } else {
                t.bg_surface_elevated
              }
            }),
          )
        }
        let cell_children : Array[@ui_dsl.Node] = [
          @ui_dsl.text(val, size=t0.font_sm, color=t0.text_primary),
        ]
        if is_last_frozen {
          cell_props.push(@ui_dsl.shadow(frozen_shadow))
          cell_props.push(@ui_dsl.z_index(1))
          cell_children.push(
            @ui_dsl.column(
              style=@ui_dsl.Style::of([
                @ui_dsl.position(@ui_protocol.PositionMode::Absolute),
                @ui_dsl.right(0.0),
                @ui_dsl.top(0.0),
                @ui_dsl.bottom(0.0),
                @ui_dsl.w(2.0),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().border_strong }),
              ]),
              children=[],
            ),
          )
        }
        row_cells.push(
          @ui_dsl.row(
            style=@ui_dsl.Style::of(cell_props),
            children=cell_children,
          ),
        )
      }
      let row_node = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.bg_dyn(fn() {
            let t = @ui_dsl.use_theme()
            if state.selected_row.get() == orig_row ||
              (selectable && state.is_row_selected(orig_row)) {
              t.bg_surface_secondary
            } else {
              t.bg_surface
            }
          }),
          @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
        ]),
        children=row_cells,
      )
      let handler = @ui_protocol.register_handler(fn(evt) {
        match evt {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            ..
          ) => {
            state.selected_row.set(orig_row)
            on_row_select(orig_row)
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
        @ui_protocol.EventKind::Click,
        handler,
      )
      @ui_protocol.emit_bind_event(
        row_node.id(),
        @ui_protocol.EventKind::KeyDown,
        handler,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(handler) })
      match render_expanded {
        Some(render_exp) => {
          let exp_panel_tid = test_id.map(fn(p) {
            "\{p}-expanded-panel-\{orig_row}"
          })
          let expanded_host = @ui_dsl.show(
            fn() { state.is_row_expanded(orig_row) },
            fn() {
              @ui_dsl.column(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w_fill(),
                  @ui_dsl.pad_xy(16.0, 10.0),
                  @ui_dsl.bg_dyn(fn() {
                    @ui_dsl.use_theme().bg_surface_secondary
                  }),
                  @ui_dsl.border_dyn(fn() {
                    ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
                  }),
                ]),
                test_id?=exp_panel_tid,
                children=[render_exp(orig_row)],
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

  @ui_dsl.column(
    width~,
    border_width=1.0,
    border_color=t0.border,
    radius=t0.radius_md,
    test_id?,
    children=[header_row, body],
  )
}
