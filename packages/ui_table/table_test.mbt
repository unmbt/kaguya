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
