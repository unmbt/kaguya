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

///|
test "virtual_table refreshes cell text reactively on sort/filter, guards negative row indices, and clips overflow" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let texts : Map[UInt32, String] = Map([])
  let clips : Map[UInt32, Bool] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::SetText(id~, content~) => texts[id.value] = content
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        if style.clip_overflow is Some(c) {
          clips[id.value] = c
        }
      _ => ()
    }
  })

  let state = @ui_table.TableState::new([
    @ui_table.TableColumn::new(
      id="name",
      title="Name",
      width=120.0,
      frozen=true,
    ),
  ])
  // Negative row index must be safely ignored
  state.toggle_row_selection(-1)
  state.toggle_row_expand(-1)
  assert_eq(state.selected_rows.peek().length(), 0)
  assert_eq(state.expanded_rows.peek().length(), 0)

  let data = ["Charlie", "Alice", "Bob"]
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_table.virtual_table(
      fn() { data.length() },
      state~,
      cell_text=fn(r, _) { data[r] },
      viewport_height=200.0,
      test_id="sort-tbl",
    )
  })

  // Outer table container clips overflow
  guard id_by_tid.get("sort-tbl") is Some(tbl_id) else {
    fail("expected sort-tbl")
  }
  assert_eq(clips.get(tbl_id.value), Some(true))

  // Capture text node IDs showing Charlie/Alice/Bob initially
  let mut first_cell_id : UInt32 = 0U
  texts.each(fn(nid, content) {
    if content == "Charlie" {
      first_cell_id = nid
    }
  })
  assert_true(first_cell_id != 0U)

  // Toggle ascending sort -> same row count (3), first visible cell MUST update to "Alice"!
  let _ = state.toggle_sort("name")
  assert_eq(texts.get(first_cell_id), Some("Alice"))

  // Toggle descending sort -> first visible cell MUST update to "Charlie"!
  let _ = state.toggle_sort("name")
  assert_eq(texts.get(first_cell_id), Some("Charlie"))

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "virtual_table renders uniform 40px clipped ellipsis headers, hairline dividers without double borders, and uniform 4-corner rounding" {
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_reactive.set_diagnostics_enabled(true)
  let _ = @ui_reactive.take_diagnostics()

  let id_by_tid : Map[String, @ui_protocol.NodeId] = Map([])
  let visuals : Map[UInt32, @ui_protocol.VisualStyle] = Map([])
  let heights : Map[UInt32, @ui_protocol.Size] = Map([])
  let shrinks : Map[UInt32, Float] = Map([])
  let parent_children : Map[UInt32, Array[UInt32]] = Map([])
  let node_kinds : Map[UInt32, @ui_protocol.NodeKind] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::CreateNode(id~, kind~, ..) =>
        node_kinds[id.value] = kind
      @ui_protocol.Command::SetTestId(id~, test_id~) => id_by_tid[test_id] = id
      @ui_protocol.Command::SetVisualStyle(id~, style~) =>
        match visuals.get(id.value) {
          Some(prev) =>
            visuals[id.value] = {
              ..prev,
              bg_color: match style.bg_color {
                Some(_) => style.bg_color
                None => prev.bg_color
              },
              radius: match style.radius {
                Some(_) => style.radius
                None => prev.radius
              },
              opacity: match style.opacity {
                Some(_) => style.opacity
                None => prev.opacity
              },
              border_width: match style.border_width {
                Some(_) => style.border_width
                None => prev.border_width
              },
              border_color: match style.border_color {
                Some(_) => style.border_color
                None => prev.border_color
              },
              shadow: match style.shadow {
                Some(_) => style.shadow
                None => prev.shadow
              },
              clip_overflow: match style.clip_overflow {
                Some(_) => style.clip_overflow
                None => prev.clip_overflow
              },
              cursor: match style.cursor {
                Some(_) => style.cursor
                None => prev.cursor
              },
              text_overflow: match style.text_overflow {
                Some(_) => style.text_overflow
                None => prev.text_overflow
              },
            }
          None => visuals[id.value] = style
        }
      @ui_protocol.Command::SetLayoutStyle(id~, style~) => {
        if style.height is Some(h) {
          heights[id.value] = h
        }
        if style.flex_shrink is Some(s) {
          shrinks[id.value] = s
        }
      }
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
    @ui_table.TableColumn::new(id="metric", title="Metric Name", width=160.0),
    @ui_table.TableColumn::new(id="value", title="Current Value", width=120.0),
  ])
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_table.virtual_table(
      fn() { 4 },
      state~,
      cell_text=fn(r, c) { "\{c}-\{r}" },
      viewport_height=180.0,
      selectable=true,
      render_expanded=fn(r) { @ui_dsl.text("Detail \{r}") },
      test_id="metrics-tbl",
    )
  })

  let t = @ui_dsl.use_theme_peek()
  let tbl_id = id_by_tid.get("metrics-tbl").unwrap().value
  let tbl_vis = visuals.get(tbl_id).unwrap()
  // Outer table has uniform 4-corner rounding, surface bg, single subtle border, and clip_overflow.
  assert_eq(tbl_vis.clip_overflow, Some(true))
  assert_eq(tbl_vis.radius, Some(t.radius_md))
  assert_eq(tbl_vis.bg_color, Some(t.bg_surface))
  assert_eq(tbl_vis.border_width, Some((1.0 : Float)))
  assert_eq(tbl_vis.border_color, Some(t.border_subtle))

  // Header row has uniform 40px height, followed by a 1px bottom divider and virtualized body.
  let tbl_children = parent_children.get(tbl_id).unwrap()
  assert_eq(tbl_children.length(), 3)
  let hdr_row_id = tbl_children[0]
  let hdr_div_id = tbl_children[1]
  assert_eq(heights.get(hdr_row_id), Some(@ui_protocol.Size::Px(40.0)))
  assert_eq(heights.get(hdr_div_id), Some(@ui_protocol.Size::Px(1.0)))

  // Header row has 3 top-level bands: expand (fixed), checkbox (fixed), and scrollable middle viewport
  // containing both non-fixed columns — all exact 40px height with NO 4-sided borders.
  let hdr_cells = parent_children.get(hdr_row_id).unwrap()
  assert_eq(hdr_cells.length(), 3)
  for cid in hdr_cells {
    assert_eq(heights.get(cid), Some(@ui_protocol.Size::Px(40.0)))
    if node_kinds.get(cid) != Some(@ui_protocol.NodeKind::Scroll) {
      assert_eq(shrinks.get(cid), Some((0.0 : Float)))
    }
    if visuals.get(cid) is Some(v) {
      assert_eq(v.border_width, None)
    }
  }

  // Column header cells clip overflow and apply TextOverflow::Ellipsis to header text.
  let col_metric_id = id_by_tid.get("metrics-tbl-col-metric").unwrap().value
  assert_eq(visuals.get(col_metric_id).unwrap().clip_overflow, Some(true))
  let col_children = parent_children.get(col_metric_id).unwrap()
  let mut saw_ellipsis_txt = false
  for ch in col_children {
    if node_kinds.get(ch) == Some(@ui_protocol.NodeKind::Text) &&
      visuals.get(ch).unwrap().text_overflow ==
      Some(@ui_protocol.TextOverflow::Ellipsis) {
      saw_ellipsis_txt = true
    }
  }
  assert_true(saw_ellipsis_txt)

  assert_eq(@ui_reactive.take_diagnostics().length(), 0)
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_reactive.set_diagnostics_enabled(false)
}

///|
test "Phase 21C: DataTable custom sorter, render_cell, column filter, right-fixed column, empty_state, summary, pagination, and static table" {
  @ui_protocol.reset_bridge()
  let tid_map : Map[String, @ui_protocol.NodeId] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => tid_map[test_id] = id
      _ => ()
    }
  })

  let cols = [
    @ui_table.TableColumn::new(id="name", title="Name", width=120.0),
    @ui_table.TableColumn::new(
      id="score",
      title="Score",
      width=80.0,
      align=@ui_table.ColumnAlign::Right,
      filter_options=[("10", "10"), ("100", "100")],
    ),
    @ui_table.TableColumn::new(
      id="actions",
      title="Actions",
      width=90.0,
      fixed=@ui_table.ColumnFixed::Right,
    ),
  ]
  let st = @ui_table.TableState::new(cols, page_size=2)
  let scores = [100, 20, 5]
  let cell_text = fn(r : Int32, cid : String) -> String {
    match cid {
      "name" => "Row-\{r}"
      "score" => "\{scores[r]}"
      _ => "Edit"
    }
  }
  let num_sorter = fn(cid : String, a : Int32, b : Int32) -> Int32 {
    if cid == "score" {
      scores[a] - scores[b]
    } else {
      a - b
    }
  }
  let _ = st.toggle_sort("score") // Asc
  let sorted = st.projected_indices(3, cell_text, sorter=num_sorter)
  // Numeric order: 5 (row 2), 20 (row 1), 100 (row 0) — NOT lexicographical "100", "20", "5"!
  assert_eq(sorted, [2, 1, 0])

  // Column filter
  st.set_column_filter("score", "100")
  assert_eq(st.projected_indices(3, cell_text, sorter=num_sorter), [0])
  st.set_column_filter("score", "")

  let count = @ui_reactive.use_signal(3)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let _ = @ui_dsl.column(children=[
      @ui_table.virtual_table(
        fn() { count.get() },
        state=st,
        cell_text~,
        render_cell=fn(r, cid) {
          if cid == "actions" {
            @ui_widgets.tag("Row\{r}", test_id="cell-tag-\{r}")
          } else {
            @ui_dsl.text(cell_text(r, cid))
          }
        },
        sorter=num_sorter,
        striped=true,
        paginated=true,
        summary=fn(rows) { [("name", @ui_dsl.text("Total: \{rows.length()}"))] },
        test_id="dt21",
      ),
      @ui_table.table(
        ["Key", "Value"],
        [[@ui_dsl.text("Engine"), @ui_dsl.text("Kaguya")]],
        striped=true,
        test_id="st21",
      ),
    ])
  })
  assert_true(tid_map.contains("dt21-summary"))
  assert_true(tid_map.contains("dt21-pagination"))
  assert_true(tid_map.contains("st21"))
  // Dropping count to 0 mounts automatic empty_state
  count.set(0)
  assert_true(tid_map.contains("dt21-empty"))

  // Audit regression: empty -> non-empty must remount fresh virtual body cleanly,
  // and summary + render_cell must stay reactive on filter/sort!
  let texts : Map[UInt32, String] = Map([])
  @ui_protocol.set_direct_sink(fn(cmd) {
    match cmd {
      @ui_protocol.Command::SetTestId(id~, test_id~) => tid_map[test_id] = id
      @ui_protocol.Command::SetText(id~, content~) => texts[id.value] = content
      _ => ()
    }
  })
  count.set(3)
  assert_true(tid_map.contains("dt21-summary"))
  st.set_column_filter("score", "100")
  let mut saw_total_1 = false
  texts.each(fn(_, s) { if s == "Total: 1" { saw_total_1 = true } })
  assert_true(saw_total_1)

  scope.dispose()
  @ui_protocol.clear_direct_sink()
}
