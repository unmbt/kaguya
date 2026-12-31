///|
test "TableState supports frozen column ordering, min-width clamping, sort cycling, and filtering" {
  let state = @ui_table.TableState::new([
    @ui_table.TableColumn::new(
      id="name",
      title="Name",
      width=180.0,
      min_width=80.0,
    ),
    @ui_table.TableColumn::new(
      id="id",
      title="ID",
      width=70.0,
      min_width=50.0,
      frozen=true,
    ),
    @ui_table.TableColumn::new(
      id="role",
      title="Role",
      width=120.0,
      sortable=false,
    ),
  ])
  // Frozen column "id" is pinned first.
  let ordered = state.ordered_columns()
  assert_eq(ordered[0].id, "id")
  assert_eq(ordered[1].id, "name")
  assert_eq(ordered[2].id, "role")

  // Column resizing clamps to min_width.
  assert_eq(state.resize_column("name", 30.0), (80.0 : Float))
  assert_eq(state.resize_column("name", 240.0), (240.0 : Float))

  // Sort cycles None -> Asc -> Desc -> None; non-sortable column ignored.
  assert_eq(
    state.toggle_sort("name"),
    Some({ column_id: "name", direction: @ui_table.SortDirection::Asc, }),
  )
  let rows = [
    ("1", "Charlie", "Dev"),
    ("2", "Alice", "PM"),
    ("3", "Bob", "Dev"),
  ]
  let cell = fn(r : Int32, col : String) -> String {
    match col {
      "id" => rows[r].0
      "name" => rows[r].1
      _ => rows[r].2
    }
  }
  assert_eq(state.projected_indices(3, cell), [1, 2, 0])
  assert_eq(
    state.toggle_sort("name"),
    Some({ column_id: "name", direction: @ui_table.SortDirection::Desc, }),
  )
  assert_eq(state.projected_indices(3, cell), [0, 2, 1])

  // Filter narrows rows cleanly.
  state.set_filter("dev")
  assert_eq(state.projected_indices(3, cell), [0, 2])
}

///|
test "virtual_table mounts sticky headers and virtualized body without errors" {
  @ui_protocol.reset_bridge()
  let mut node_count = 0
  @ui_protocol.set_direct_sink(fn(cmd) {
    if cmd is @ui_protocol.Command::CreateNode(..) {
      node_count = node_count + 1
    }
  })
  let state = @ui_table.TableState::new([
    @ui_table.TableColumn::new(id="k", title="Key", frozen=true),
    @ui_table.TableColumn::new(id="v", title="Value"),
  ])
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_table.virtual_table(
      fn() { 1000 },
      state~,
      cell_text=fn(r, c) { "\{c}:\{r}" },
      viewport_height=200.0,
      test_id="demo-table",
    )
  })
  // Virtualized: mounts only the visible viewport window instead of all 1000 rows!
  assert_true(node_count > 5 && node_count < 200)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
}

///|
test "TableState supports multi-row selection, indeterminate selection_state, expandable rows, and set_column_width" {
  let state = @ui_table.TableState::new([
    @ui_table.TableColumn::new(id="id", title="ID", width=80.0, min_width=60.0),
    @ui_table.TableColumn::new(
      id="name",
      title="Name",
      width=160.0,
      min_width=90.0,
    ),
  ])

  // Empty selection -> (false, false)
  assert_eq(state.selection_state(3), (false, false))
  assert_eq(state.is_row_selected(0), false)

  // Partial selection -> (false, true) (indeterminate)
  state.toggle_row_selection(0)
  assert_eq(state.is_row_selected(0), true)
  assert_eq(state.selection_state(3), (false, true))

  // Select remaining -> (true, false) (all selected)
  state.toggle_row_selection(1)
  state.toggle_row_selection(2)
  assert_eq(state.selection_state(3), (true, false))

  // Uncheck one -> back to indeterminate
  state.toggle_row_selection(1)
  assert_eq(state.is_row_selected(1), false)
  assert_eq(state.selection_state(3), (false, true))

  // Select all & clear helpers
  state.select_all_rows(3)
  assert_eq(state.selection_state(3), (true, false))
  assert_eq(state.selected_rows.peek(), [0, 1, 2])
  state.clear_selection()
  assert_eq(state.selection_state(3), (false, false))
  assert_eq(state.selection_state(0), (false, false))

  // Expandable rows toggle
  assert_eq(state.is_row_expanded(1), false)
  state.toggle_row_expand(1)
  assert_eq(state.is_row_expanded(1), true)
  state.toggle_row_expand(1)
  assert_eq(state.is_row_expanded(1), false)

  // set_column_width clamps to min_width
  state.set_column_width("name", 40.0)
  assert_eq(state.column_width("name"), (90.0 : Float))
  state.set_column_width("name", 220.0)
  assert_eq(state.column_width("name"), (220.0 : Float))
}

///|
test "virtual_table interactive column resize handles, selectable indeterminate checkbox, expandable rows, and frozen styling" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let handlers : Map[(UInt32, Byte), @ui_protocol.HandlerId] = Map([])
  let cursors : Map[UInt32, @ui_protocol.CursorIcon] = Map([])
  let shadows : Map[UInt32, @ui_protocol.BoxShadow] = Map([])
  let texts : Map[UInt32, String] = Map([])
  let parent_children : Map[UInt32, Array[UInt32]] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::BindEvent(id~, kind~, handler_id~) =>
        handlers[(id.value, kind.to_byte())] = handler_id
      @ui_protocol.Command::SetVisualStyle(id~, style~) => {
        if style.cursor is Some(c) {
          cursors[id.value] = c
        }
        if style.shadow is Some(sh) {
          shadows[id.value] = sh
        }
      }
      @ui_protocol.Command::SetText(id~, content~) => texts[id.value] = content
      @ui_protocol.Command::InsertChild(parent~, child~, ..) => {
        let arr = match parent_children.get(parent.value) {
          Some(existing) => existing
          None => []
        }
        arr.push(child.value)
        parent_children[parent.value] = arr
      }
      _ => ()
    }
  })

  let state = @ui_table.TableState::new([
    @ui_table.TableColumn::new(
      id="id",
      title="ID",
      width=80.0,
      min_width=50.0,
      frozen=true,
    ),
    @ui_table.TableColumn::new(
      id="name",
      title="Name",
      width=140.0,
      min_width=70.0,
    ),
  ])
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_table.virtual_table(
      fn() { 3 },
      state~,
      cell_text=fn(r, c) { "\{c}-\{r}" },
      viewport_height=200.0,
      selectable=true,
      render_expanded=fn(r) {
        @ui_dsl.text("Details for row \{r}", test_id="exp-detail-\{r}")
      },
      test_id="prod-tbl",
    )
  })

  // Frozen column header carries elevation shadow
  guard id_by_tid.get("prod-tbl-col-id") is Some(frozen_hdr_id) else {
    fail("expected frozen column header")
  }
  assert_true(shadows.contains(frozen_hdr_id.value))

  // Column resize handle has EwResize cursor and smoothly resizes width clamped to min_width
  guard id_by_tid.get("prod-tbl-col-resize-name") is Some(resize_id) else {
    fail("expected column resize handle")
  }
  assert_eq(
    cursors.get(resize_id.value),
    Some(@ui_protocol.CursorIcon::EwResize),
  )
  let down_hid = handlers
    .get((resize_id.value, @ui_protocol.EventKind::PointerDown.to_byte()))
    .unwrap()
  let move_hid = handlers
    .get((resize_id.value, @ui_protocol.EventKind::PointerMove.to_byte()))
    .unwrap()
  let up_hid = handlers
    .get((resize_id.value, @ui_protocol.EventKind::PointerUp.to_byte()))
    .unwrap()
  assert_true(
    @ui_protocol.dispatch_event(
      down_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerDown,
        x=220.0,
        y=10.0,
        local_x=3.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_true(
    @ui_protocol.dispatch_event(
      move_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=280.0,
        y=10.0,
        local_x=3.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(state.column_width_peek("name"), (200.0 : Float))
  // Dragging far left clamps at min_width (70.0)
  assert_true(
    @ui_protocol.dispatch_event(
      move_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerMove,
        x=50.0,
        y=10.0,
        local_x=0.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )
  assert_eq(state.column_width_peek("name"), (70.0 : Float))
  assert_true(
    @ui_protocol.dispatch_event(
      up_hid,
      @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::PointerUp,
        x=50.0,
        y=10.0,
        local_x=0.0,
        local_y=10.0,
        button=b'\x00',
        modifiers=b'\x00',
      ),
    ),
  )

  // Select row 0 -> header select-all checkbox renders indeterminate glyph "−"
  guard id_by_tid.get("prod-tbl-select-all") is Some(sel_all_id) else {
    fail("expected prod-tbl-select-all")
  }
  guard id_by_tid.get("prod-tbl-select-row-0") is Some(sel_row0_id) else {
    fail("expected prod-tbl-select-row-0")
  }
  let row0_click = handlers
    .get((sel_row0_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  let click_evt = @ui_protocol.EventFrame::Pointer(
    kind=@ui_protocol.EventKind::Click,
    x=10.0,
    y=10.0,
    local_x=5.0,
    local_y=5.0,
    button=b'\x00',
    modifiers=b'\x00',
  )
  assert_true(@ui_protocol.dispatch_event(row0_click, click_evt))
  assert_eq(state.selected_rows.peek(), [0])
  let sel_all_glyph_id = parent_children.get(sel_all_id.value).unwrap()[0]
  assert_eq(texts.get(sel_all_glyph_id), Some("−"))

  // Click header select-all -> selects all 3 rows and displays "✓"
  let sel_all_click = handlers
    .get((sel_all_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(@ui_protocol.dispatch_event(sel_all_click, click_evt))
  assert_eq(state.selected_rows.peek(), [0, 1, 2])
  assert_eq(texts.get(sel_all_glyph_id), Some("✓"))

  // Click header select-all again -> clears selection and displays ""
  assert_true(@ui_protocol.dispatch_event(sel_all_click, click_evt))
  assert_eq(state.selected_rows.peek(), [])
  assert_eq(texts.get(sel_all_glyph_id), Some(""))

  // Click expand chevron on row 0 -> mounts expanded panel
  guard id_by_tid.get("prod-tbl-expand-0") is Some(exp0_id) else {
    fail("expected prod-tbl-expand-0")
  }
  let exp0_click = handlers
    .get((exp0_id.value, @ui_protocol.EventKind::Click.to_byte()))
    .unwrap()
  assert_true(@ui_protocol.dispatch_event(exp0_click, click_evt))
  assert_eq(state.expanded_rows.peek(), [0])
  assert_true(id_by_tid.contains("prod-tbl-expanded-panel-0"))
  assert_true(id_by_tid.contains("exp-detail-0"))

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}
