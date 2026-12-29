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
/// row selection, and vertical `VirtualListState` virtualization.
pub struct TableState {
  columns : Array[TableColumn]
  col_widths : @ui_reactive.Signal[Map[String, Float]]
  sort : @ui_reactive.Signal[TableSort?]
  filter_query : @ui_reactive.Signal[String]
  selected_row : @ui_reactive.Signal[Int32]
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
/// 2D virtualized data table with sticky header, frozen leading columns, clickable sort headers,
/// resizable column widths, roving keyboard row selection, and `AutomationDispatcher` scroll/query support.
pub fn virtual_table(
  row_count : () -> Int32,
  state~ : TableState,
  cell_text~ : (Int32, String) -> String,
  viewport_height~ : Float = 360.0,
  width~ : @ui_protocol.Size = @ui_protocol.Size::Fill,
  label~ : String = "Data Table",
  test_id? : String,
  on_row_select~ : (Int32) -> Unit = fn(_) {  },
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let cols = state.ordered_columns()
  let projected = @ui_reactive.use_memo(fn() {
    state.projected_indices(row_count(), cell_text)
  })

  // Sticky header row with sort toggles and frozen column badges.
  let header_cells : Array[@ui_dsl.Node] = []
  for col in cols {
    let cid = col.id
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
    let cell = @ui_dsl.row(
      style=@ui_dsl.Style::of([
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
        @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      ]),
      test_id?=hdr_tid,
      children=[h_txt],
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
      for col in cols {
        let cid = col.id
        let val = cell_text(orig_row, cid)
        row_cells.push(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.pad_xy(10.0, 6.0),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.layout_dyn(fn() {
                {
                  ..@ui_protocol.LayoutStyle::empty(),
                  width: Some(@ui_protocol.Size::Px(state.column_width(cid))),
                }
              }),
            ]),
            children=[@ui_dsl.text(val, size=t0.font_sm, color=t0.text_primary)],
          ),
        )
      }
      let row_node = @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.bg_dyn(fn() {
            let t = @ui_dsl.use_theme()
            if state.selected_row.get() == orig_row {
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
      row_node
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
