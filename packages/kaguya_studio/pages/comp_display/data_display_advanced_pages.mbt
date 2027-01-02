///|
fn table_cell_value(row_idx : Int32, col_id : String) -> String {
  let pkgs = [
    "ui_dsl", "ui_reactive", "ui_widgets", "ui_table", "ui_markdown", "ui_editor",
    "ui_dynamic", "engine_core", "ui_protocol", "platform_shell",
  ]
  let tiers = ["Core", "Widget", "Engine", "AI-Native", "Shell"]
  let statuses = ["Active", "Active", "Healthy", "Warning", "Active"]
  let p = pkgs[row_idx % pkgs.length()]
  let tier = tiers[row_idx % tiers.length()]
  let status = statuses[row_idx % statuses.length()]
  let frame_ms = 2 + row_idx % 9
  match col_id {
    "id" => "ROW-\{row_idx + 1}"
    "pkg" => "\{p}#\{row_idx + 1}"
    "tier" => tier
    "status" => status
    "latency" => "\{frame_ms}.\{row_idx % 10} ms"
    _ => ""
  }
}

///|
/// Data Display 8/14: VirtualTable (`virtual-table`)
fn page_virtual_table(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let table_state = @ui_table.TableState::new(
    [
      @ui_table.TableColumn::new(
        id="id",
        title="ID",
        width=76.0,
        min_width=60.0,
        frozen=true,
      ),
      @ui_table.TableColumn::new(
        id="pkg",
        title="Package",
        width=142.0,
        min_width=96.0,
      ),
      @ui_table.TableColumn::new(
        id="tier",
        title="Tier",
        width=90.0,
        min_width=72.0,
      ),
      @ui_table.TableColumn::new(
        id="status",
        title="Status",
        width=92.0,
        min_width=72.0,
      ),
      @ui_table.TableColumn::new(
        id="latency",
        title="Frame",
        width=84.0,
        min_width=68.0,
      ),
    ],
    row_height=34.0,
  )
  let filter_text = @ui_reactive.use_signal("")
  let selected_table_row : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(
    -1,
  )
  let _ = @ui_reactive.use_effect(fn() {
    table_state.set_filter(filter_text.get())
  })

  let compact_state = @ui_table.TableState::new(
    [
      @ui_table.TableColumn::new(
        id="pkg",
        title="Package",
        width=150.0,
        min_width=100.0,
      ),
      @ui_table.TableColumn::new(
        id="tier",
        title="Tier",
        width=100.0,
        min_width=72.0,
      ),
      @ui_table.TableColumn::new(
        id="latency",
        title="Latency",
        width=96.0,
        min_width=72.0,
      ),
    ],
    row_height=32.0,
  )

  let vtable_code =
    #|let state = @ui_table.TableState::new([
    #|  @ui_table.TableColumn::new(id="id", title="ID", width=76.0, frozen=true),
    #|  @ui_table.TableColumn::new(id="pkg", title="Package", width=142.0),
    #|  @ui_table.TableColumn::new(id="status", title="Status", width=92.0),
    #|])
    #|@ui_table.virtual_table(
    #|  fn() { 500 },
    #|  state~,
    #|  cell_text=fn(row, col) { ... },
    #|  viewport_height=280.0,
    #|  width=@ui_protocol.Size::Fill,
    #|  selectable=true, // Multi-row checkboxes + indeterminate header select-all
    #|  render_expanded=fn(row) { @ui_dsl.text("Detail for row #\{row + 1}") },
    #|  on_row_select=fn(row) { ... },
    #|)

  let compact_code =
    #|let state = @ui_table.TableState::new([
    #|  @ui_table.TableColumn::new(id="pkg", title="Package", width=150.0),
    #|  @ui_table.TableColumn::new(id="tier", title="Tier", width=100.0),
    #|  @ui_table.TableColumn::new(id="latency", title="Latency", width=96.0),
    #|], row_height=32.0)
    #|@ui_table.virtual_table(
    #|  fn() { 40 },
    #|  state~,
    #|  cell_text=table_cell_value,
    #|  viewport_height=180.0,
    #|  width=@ui_protocol.Size::Fill,
    #|)

  let full_table_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "500 行全功能虚拟数据表 (排序 / 过滤 / 多选 / 列宽拖拽 / 行展开)",
      "500-Row Full-Featured VirtualTable (Sort, Filter, Multi-Select, Resize & Expand)",
    ),
    description=zh_en(
      ctx, "支持表头三态全选/多行勾选（`selectable=true`）、列头右边缘拖拽实时调整列宽、点击行首 ▸ 展开详情面板（`render_expanded`）、冻结首列、排序与实时搜索过滤。",
      "Multi-row selection with indeterminate select-all (`selectable=true`), draggable column-header resize handles, expandable row detail panels (`render_expanded`), frozen leading column, sorting, and live filtering.",
    ),
    code=vtable_code,
    test_id="demo-virtual-table",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.text_input(
              filter_text,
              placeholder=zh_en(
                ctx, "过滤行（如 Core、Warning）...", "Filter rows (Core, Warning)...",
              ),
              width=@ui_protocol.Size::Px(220.0),
              test_id="vtable-filter-input",
            ),
            @ui_widgets.button(
              "Sort Package",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="vtable-sort-pkg-btn",
              on_click=fn() { let _ = table_state.toggle_sort("pkg") },
            ),
            @ui_widgets.button(
              "Sort Status",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="vtable-sort-status-btn",
              on_click=fn() { let _ = table_state.toggle_sort("status") },
            ),
            @ui_widgets.button(
              zh_en(ctx, "重置列宽", "Reset Widths"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="vtable-reset-widths-btn",
              on_click=fn() {
                table_state.set_column_width("id", 76.0)
                table_state.set_column_width("pkg", 142.0)
                table_state.set_column_width("tier", 90.0)
                table_state.set_column_width("status", 92.0)
                table_state.set_column_width("latency", 84.0)
              },
            ),
            @ui_widgets.button(
              zh_en(ctx, "清空勾选", "Clear Selection"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="vtable-clear-sel-btn",
              on_click=fn() { table_state.clear_selection() },
            ),
            @ui_widgets.button(
              zh_en(ctx, "清空过滤", "Clear Filter"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="vtable-filter-clear-btn",
              on_click=fn() { filter_text.set("") },
            ),
          ],
        ),
        @ui_table.virtual_table(
          fn() { 500 },
          state=table_state,
          cell_text=table_cell_value,
          viewport_height=280.0,
          width=@ui_protocol.Size::Fill,
          label="500-Row Package Telemetry Table",
          selectable=true,
          render_expanded=fn(row_idx) {
            let rid = table_cell_value(row_idx, "id")
            let pkg = table_cell_value(row_idx, "pkg")
            let tier = table_cell_value(row_idx, "tier")
            let status = table_cell_value(row_idx, "status")
            let lat = table_cell_value(row_idx, "latency")
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              gap=12.0,
              cross_gap=6.0,
              align=@ui_protocol.Align::Center,
              justify=@ui_protocol.Justify::SpaceBetween,
              flex_wrap=@ui_protocol.FlexWrap::Wrap,
              children=[
                @ui_dsl.column(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.flex_grow(1.0),
                    @ui_dsl.shrinkable(),
                    @ui_dsl.gap(4.0),
                  ]),
                  children=[
                    themed_text(
                      "\{rid} · \{pkg} (\{tier})",
                      size=13.0,
                      weight=@ui_protocol.FontWeight::SemiBold,
                    ),
                    themed_text(
                      "Status: \{status} · Frame budget: \{lat} · Drag column header right edges to resize columns.",
                      size=12.0,
                      muted=true,
                    ),
                  ],
                ),
                @ui_widgets.button(
                  zh_en(ctx, "检查行遥测", "Inspect Telemetry"),
                  variant=@ui_widgets.ButtonVariant::Secondary,
                  on_click=fn() {
                    ctx.message(
                      "Inspected \{rid} (\{pkg})",
                      variant=@ui_widgets.ToastVariant::Info,
                    )
                  },
                ),
              ],
            )
          },
          test_id="demo-vtable-500",
          on_row_select=fn(row_idx) { selected_table_row.set(row_idx) },
        ),
        readout_pill(
          fn() {
            let sort_desc = match table_state.sort.get() {
              Some(s) => {
                let dir = match s.direction {
                  @ui_table.SortDirection::Asc => "Asc"
                  @ui_table.SortDirection::Desc => "Desc"
                  @ui_table.SortDirection::None => "None"
                }
                "\{s.column_id} (\{dir})"
              }
              None => "None"
            }
            let r = selected_table_row.get()
            let sel_cnt = table_state.selected_rows.get().length()
            let exp_cnt = table_state.expanded_rows.get().length()
            let pkg_w = table_state.column_width("pkg").to_int()
            let row_info = if r < 0 {
              "None"
            } else {
              "\{table_cell_value(r, "id")} (\{table_cell_value(r, "pkg")})"
            }
            "Sort: \{sort_desc} · Checked: \{sel_cnt} · Expanded: \{exp_cnt} · pkg_w: \{pkg_w}px · Focus: \{row_info}"
          },
          test_id="vtable-selected-readout",
        ),
      ])
    },
  )

  let compact_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "轻量只读指标表 Compact Metrics Table", "Compact Read-Only Metrics Table",
    ),
    description=zh_en(
      ctx, "不启用多选与展开列的精简数据表配置，外层圆角容器完整裁切表头与底行，同时保留点击列头排序与拖拽列宽能力。",
      "Minimal table configuration without checkboxes or expansion, featuring uniform top & bottom rounded clipping while keeping column sorting and header resizing.",
    ),
    code=compact_code,
    test_id="demo-virtual-table-compact",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_table.virtual_table(
          fn() { 40 },
          state=compact_state,
          cell_text=table_cell_value,
          viewport_height=180.0,
          width=@ui_protocol.Size::Fill,
          label="Compact Metrics Table",
          test_id="demo-vtable-compact",
        ),
        readout_pill(
          fn() {
            let sort_lbl = match compact_state.sort.get() {
              Some(s) => {
                let dir = match s.direction {
                  @ui_table.SortDirection::Asc => "Asc"
                  @ui_table.SortDirection::Desc => "Desc"
                  @ui_table.SortDirection::None => "None"
                }
                "\{s.column_id} (\{dir})"
              }
              None => "Default order"
            }
            "Rows: 40 · Sort: \{sort_lbl} · Uniform rounded corners"
          },
          test_id="vtable-compact-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="VirtualTable API", [
    (
      "@ui_table.virtual_table(count, state~, cell_text~)",
      "(() -> Int32, TableState, (Int32, String) -> String)",
      "—",
      zh_en(
        ctx, "虚拟滚动数据表格，仅渲染可见行", "Virtualized data table rendering only visible rows",
      ),
    ),
    (
      "@ui_table.TableState::new(cols, row_height?)",
      "(Array[TableColumn], Double)",
      "34.0",
      zh_en(
        ctx, "管理列宽拖拽调整、冻结列、排序、过滤、多行勾选与行展开状态",
        "Manages interactive column widths, frozen columns, sort, filter, multi-selection, and expanded rows",
      ),
    ),
    (
      "TableColumn::new(id~, title~, width?, min_width?, sortable?, frozen?)",
      "TableColumn",
      "sortable=true, frozen=false",
      zh_en(
        ctx, "声明列宽约束、排序能力与左侧冻结列", "Defines column width constraints, sorting, and left-edge freezing",
      ),
    ),
    (
      "selectable",
      "Bool",
      "false",
      zh_en(
        ctx, "启用行复选框与表头三态全选/半选复选框", "Enable row checkboxes and indeterminate header select-all checkbox",
      ),
    ),
    (
      "render_expanded",
      "((Int32) -> @ui_dsl.Node)?",
      "None",
      zh_en(
        ctx, "自定义行展开详情渲染器，自动在行首渲染 ▸/▾ 展开按钮",
        "Custom expandable row detail renderer with leading ▸/▾ disclosure toggle",
      ),
    ),
    (
      "on_row_select",
      "((Int32) -> Unit)?",
      "None",
      zh_en(
        ctx, "行点击选中回调，传入源数据行索引", "Row click callback receiving the underlying dataset row index",
      ),
    ),
  ])

  // Rich-cell DataTable with Left/Right pinned columns, synchronized horizontal scroll,
  // pagination, striped rows, summary row, and empty-state toggle.
  let rich_empty = @ui_reactive.use_signal(false)
  let rich_cols : Array[@ui_table.TableColumn] = [
    @ui_table.TableColumn::new(
      id="id",
      title="ID",
      width=88.0,
      fixed=@ui_table.ColumnFixed::Left,
    ),
    @ui_table.TableColumn::new(id="service", title="Service", width=180.0),
    @ui_table.TableColumn::new(id="region", title="Region", width=130.0),
    @ui_table.TableColumn::new(
      id="latency",
      title="p99 (ms)",
      width=110.0,
      align=@ui_table.ColumnAlign::Right,
    ),
    @ui_table.TableColumn::new(id="status", title="Status", width=120.0),
    @ui_table.TableColumn::new(
      id="action",
      title="Action",
      width=110.0,
      sortable=false,
      fixed=@ui_table.ColumnFixed::Right,
    ),
  ]
  let rich_state = @ui_table.TableState::new(rich_cols, row_height=38.0)
  let rich_rows : Array[(String, String, String, String, String)] = [
    ("SVC-01", "Layout SoA Engine", "ap-northeast-1", "1.2", "Healthy"),
    ("SVC-02", "V8 HMR Injector", "us-west-2", "2.4", "Healthy"),
    ("SVC-03", "Kawase GPU Pass", "eu-central-1", "4.8", "Warning"),
    ("SVC-04", "IPC Stream Broker", "ap-southeast-1", "1.7", "Healthy"),
    ("SVC-05", "AccessKit Bridge", "us-east-1", "6.9", "Degraded"),
    ("SVC-06", "Font Atlas Shaper", "ap-northeast-1", "0.9", "Healthy"),
  ]
  let rich_table_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "富单元格、左右固定列横向同步滚动与空态", "Rich Cells, Sticky Left/Right Columns, Pagination & Empty State",
    ),
    description=zh_en(
      ctx, "演示 render_cell 自定义标签/按钮单元格、左右列固定 + 中间列横向同步滚动、汇总行、内置分页与空态切换。",
      "Demonstrates custom render_cell tags/buttons, sticky Left/Right columns with synced horizontal scroll, summary, pagination, and empty state.",
    ),
    code=(
      #|@ui_table.virtual_table(
      #|  row_count,
      #|  state~,
      #|  cell_text=...,
      #|  render_cell=fn(row, col) { ... },
      #|  striped=true,
      #|  paginated=true,
      #|)
    ),
    test_id="demo-vtable-rich",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.switch_toggle(
          rich_empty,
          label=zh_en(
            ctx, "模拟空数据态 (0 行)", "Simulate Empty Data (0 rows)",
          ),
          test_id="vtable-rich-empty-toggle",
        ),
        @ui_table.virtual_table(
          fn() { if rich_empty.get() { 0 } else { rich_rows.length() } },
          state=rich_state,
          cell_text=fn(r, col) {
            let item = rich_rows[r % rich_rows.length()]
            match col {
              "id" => item.0
              "service" => item.1
              "region" => item.2
              "latency" => item.3
              "status" => item.4
              _ => "Ping"
            }
          },
          render_cell=fn(r, col) {
            let item = rich_rows[r % rich_rows.length()]
            match col {
              "status" => {
                let v = match item.4 {
                  "Healthy" => @ui_widgets.TagVariant::Success
                  "Warning" => @ui_widgets.TagVariant::Warning
                  _ => @ui_widgets.TagVariant::Danger
                }
                @ui_widgets.tag(
                  item.4,
                  variant=v,
                  size=@ui_dsl.ControlSize::Tiny,
                )
              }
              "action" =>
                @ui_widgets.button(
                  "Ping",
                  variant=@ui_widgets.ButtonVariant::Secondary,
                  size=@ui_dsl.ControlSize::Tiny,
                  on_click=fn() {
                    ctx.message(
                      "Pinged \{item.0}",
                      variant=@ui_widgets.ToastVariant::Info,
                    )
                  },
                )
              "id" =>
                themed_text(
                  item.0,
                  size=12.5,
                  weight=@ui_protocol.FontWeight::SemiBold,
                )
              "service" => themed_text(item.1, size=12.5)
              "region" => themed_text(item.2, size=12.5, muted=true)
              _ => themed_text("\{item.3} ms", size=12.5)
            }
          },
          striped=true,
          paginated=true,
          page_sizes=[4, 6],
          viewport_height=180.0,
          test_id="demo-vtable-rich-grid",
        ),
      ])
    },
  )

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "虚拟数据表 VirtualTable", "VirtualTable"),
        subtitle=zh_en(
          ctx, "基于 @ui_table 的高性能虚拟数据表：支持 500+ 行响应式排序/过滤、富单元格插槽、左右固定列横向同步滚动与分页。",
          "High-performance virtualized data table with rich cells, sticky Left/Right columns, synced horizontal scroll, sort/filter, and pagination.",
        ),
        badge="Data",
        test_id="page-header-virtual-table",
      ),
      @chrome.demo_grid(
        [full_table_demo, rich_table_demo, compact_demo],
        single_col=true,
      ),
      api,
    ],
    test_id="page-virtual-table",
  )

  let toc = [
    (
      "full-table",
      zh_en(
        ctx, "500 行全功能虚拟数据表", "500-Row Full-Featured Table",
      ),
    ),
    (
      "rich-table",
      zh_en(
        ctx, "富单元格、左右固定列横向同步滚动与空态", "Rich Cells, Sticky Left/Right Columns, Pagination & Empty State",
      ),
    ),
    (
      "compact-table",
      zh_en(ctx, "轻量只读指标表", "Compact Metrics Table"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Data Display 9/14: Markdown & Dynamic UI (`markdown`)
fn page_markdown(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let md_arch =
    #|### Kaguya Dual-Track Architecture
    #|
    #|Kaguya combines **Dev V8 HMR** with pure **Native AOT** release builds.
    #|
    #|- Single-source binary protocol in `ui_protocol`
    #|- 120Hz render-thread springs via `engine_core`
    #|- Zero release bloat when optional packages are unused
    #|
    #|> Run-once components prevent accidental full-tree rerenders.
  let md_table =
    #|### Package Benchmarks
    #|
    #|| Package | Target | C FFI |
    #|| --- | --- | --- |
    #|| ui_dsl | all | None |
    #|| ui_markdown | all | None |
    #|| ui_dynamic | all | None |
    #|
    #|```mbt
    #|let count = @ui_reactive.use_signal(0)
    #|@ui_dsl.text_dyn(fn() { "Count: \{count.get()}" })
    #|```

  let md_source = @ui_reactive.use_signal(md_arch)

  let stream_chunks = [
    "### AI Architecture Assistant\n\n", "Analyzing **Kaguya** reactive graph... ",
    "Found `0` untracked reads across all mounted components.\n\n", "- Render cadence locked at **120Hz**\n",
    "- Binary batch flushed once per frame\n\n", "> Stream complete: ready for Native AOT verification.\n",
  ]
  let stream_state = @ui_markdown.StreamingMarkdownState::new(
    initial="### Live AI Stream\n\nClick **Append AI Token** to stream Markdown blocks incrementally.\n\n",
  )
  let stream_step : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)

  let genui_preset_release =
    #|{
    #|  "type": "card",
    #|  "title": "Release Readiness Card",
    #|  "subtitle": "Rendered natively from constrained GenUI JSON",
    #|  "test_id": "genui-release-card",
    #|  "children": [
    #|    {
    #|      "type": "row",
    #|      "gap": 8,
    #|      "children": [
    #|        { "type": "badge", "label": "Native AOT", "tone": "accent" },
    #|        { "type": "badge", "label": "0 Audit Issues", "tone": "success" }
    #|      ]
    #|    },
    #|    { "type": "progress", "value": 0.82 },
    #|    { "type": "button", "label": "Deploy v0.1.0", "action": "deploy_release", "payload": { "version": "0.1.0" }, "variant": "primary", "test_id": "genui-deploy-btn" }
    #|  ]
    #|}
  let genui_preset_ops =
    #|{
    #|  "type": "card",
    #|  "title": "Canary Health Panel",
    #|  "subtitle": "Live allow-listed action dispatch without eval/WebView",
    #|  "test_id": "genui-ops-card",
    #|  "children": [
    #|    { "type": "alert", "title": "Canary 120Hz Stable", "body": "99.98% frames within 8.33ms budget.", "tone": "success" },
    #|    { "type": "switch", "label": "Enable Canary Rollout", "checked": true, "action": "toggle_canary" },
    #|    { "type": "button", "label": "Run Layout Audit", "action": "run_audit", "variant": "secondary", "test_id": "genui-audit-btn" }
    #|  ]
    #|}
  let genui_preset_unsafe =
    #|{
    #|  "type": "script",
    #|  "text": "alert('blocked by whitelist')"
    #|}

  let dynamic_json = @ui_reactive.use_signal(genui_preset_release)
  let dynamic_action_log = @ui_reactive.use_signal(
    "Click any button inside the Dynamic UI surface to trigger an allow-listed host action.",
  )
  let registry = @ui_dynamic.DynamicActionRegistry::new()
  registry.register("deploy_release", fn(payload) {
    let ver = match payload.get("version") {
      Some(Json::String(v)) => v
      _ => "latest"
    }
    dynamic_action_log.set(
      "Dispatched allow-listed action: deploy_release (version=\{ver})",
    )
    ctx.notify(
      "GenUI action: deploy_release (\{ver})",
      variant=@ui_widgets.ToastVariant::Success,
    )
  })
  registry.register("toggle_canary", fn(_payload) {
    dynamic_action_log.set("Dispatched allow-listed action: toggle_canary")
    ctx.notify(
      "GenUI action: toggle_canary",
      variant=@ui_widgets.ToastVariant::Info,
    )
  })
  registry.register("run_audit", fn(_payload) {
    dynamic_action_log.set(
      "Dispatched allow-listed action: run_audit -> 0 defects",
    )
    ctx.notify(
      "GenUI action: run_audit passed",
      variant=@ui_widgets.ToastVariant::Success,
    )
  })

  let md_code =
    #|let source = @ui_reactive.use_signal("### Hello **Kaguya**")
    #|@ui_markdown.markdown_view(source)

  let stream_code =
    #|let stream = @ui_markdown.StreamingMarkdownState::new()
    #|stream.append_chunk("Streaming **token** chunk...\n\n")
    #|@ui_markdown.streaming_markdown_view(stream)

  let dynamic_code =
    #|let registry = @ui_dynamic.DynamicActionRegistry::new()
    #|registry.register("deploy_release", fn(_payload) { ... })
    #|let payload = @ui_reactive.use_signal("{\"type\":\"card\",\"title\":\"AI Card\",\"children\":[]}")
    #|// Internally parses with parse_dynamic_ui + renders via @ui_dynamic.render_dynamic_ui:
    #|@ui_dynamic.dynamic_ui_surface(payload, registry)

  let md_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "Markdown 文档渲染", "Markdown Document Renderer"),
    description=zh_en(
      ctx, "100% 纯 MoonBit 解析与原生渲染：支持标题、粗体、行内代码、表格、引用块与围栏代码块。",
      "100% pure MoonBit Markdown parser and native renderer supporting headings, inline formatting, tables, blockquotes, and fenced code blocks.",
    ),
    code=md_code,
    test_id="demo-markdown",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Doc: Architecture",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="md-preset-arch",
              on_click=fn() { md_source.set(md_arch) },
            ),
            @ui_widgets.button(
              "Doc: Table & Code",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="md-preset-table",
              on_click=fn() { md_source.set(md_table) },
            ),
          ],
        ),
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad(12.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          children=[
            @ui_markdown.markdown_view(md_source, test_id="demo-md-view"),
          ],
        ),
      ])
    },
  )

  let stream_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "AI 增量流式渲染 Streaming Markdown", "AI Streaming Markdown",
    ),
    description=zh_en(
      ctx, "已稳定的 Markdown 块零重建（`settled_blocks`），仅增量更新末尾流式块，适合 LLM 实时吐字场景。",
      "Settled Markdown blocks remain mounted with zero rebuild while only the trailing active block updates per AI token chunk.",
    ),
    code=stream_code,
    test_id="demo-markdown-stream",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Append AI Token",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="md-stream-append-btn",
              on_click=fn() {
                let idx = stream_step.peek()
                if idx < stream_chunks.length() {
                  stream_state.append_chunk(stream_chunks[idx])
                  stream_step.set(idx + 1)
                } else {
                  stream_state.append_chunk(
                    "- Additional streamed insight #\{idx + 1}\n",
                  )
                  stream_step.set(idx + 1)
                }
              },
            ),
            @ui_widgets.button(
              "Finish Stream",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="md-stream-finish-btn",
              on_click=fn() { stream_state.finish() },
            ),
            @ui_widgets.button(
              "Reset Stream",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="md-stream-reset-btn",
              on_click=fn() {
                stream_state.reset()
                stream_step.set(0)
              },
            ),
            themed_text_dyn(
              fn() {
                let _ = stream_step.get()
                "Settled blocks: \{stream_state.settled_blocks.get().length()}"
              },
              size=12.5,
              muted=true,
            ),
          ],
        ),
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad(12.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          children=[
            @ui_markdown.streaming_markdown_view(
              stream_state,
              test_id="demo-md-stream-view",
            ),
          ],
        ),
      ])
    },
  )

  let dynamic_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "安全生成式 UI 沙箱 @ui_dynamic.dynamic_ui_surface", "Safe JSON Generative UI Sandbox",
    ),
    description=zh_en(
      ctx, "通过 `parse_dynamic_ui` + `render_dynamic_ui` 将受约束 JSON 载荷安全渲染为原生 Kaguya 组件树，自动拦截未在白名单内的 `<script>` 节点。",
      "Safely renders constrained JSON payloads into native Kaguya nodes via `parse_dynamic_ui` + `render_dynamic_ui` while rejecting non-whitelisted `<script>` payloads.",
    ),
    code=dynamic_code,
    test_id="demo-dynamic-ui",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Preset: Release Card",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="genui-preset-release",
              on_click=fn() { dynamic_json.set(genui_preset_release) },
            ),
            @ui_widgets.button(
              "Preset: Canary Ops",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="genui-preset-ops",
              on_click=fn() { dynamic_json.set(genui_preset_ops) },
            ),
            @ui_widgets.button(
              "Preset: Blocked <script>",
              variant=@ui_widgets.ButtonVariant::Danger,
              test_id="genui-preset-unsafe",
              on_click=fn() { dynamic_json.set(genui_preset_unsafe) },
            ),
          ],
        ),
        @ui_dynamic.dynamic_ui_surface(
          dynamic_json,
          registry,
          test_id="demo-genui-surface",
        ),
        readout_pill(
          fn() { dynamic_action_log.get() },
          test_id="genui-action-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Markdown & Dynamic UI API", [
    (
      "@ui_markdown.markdown_view(sig)",
      "@ui_reactive.Signal[String]",
      "—",
      zh_en(
        ctx, "响应式 Markdown 文档渲染视图", "Reactive Markdown document renderer",
      ),
    ),
    (
      "@ui_markdown.streaming_markdown_view(state)",
      "StreamingMarkdownState",
      "—",
      zh_en(
        ctx, "支持 append_chunk / finish / reset 的增量流式视图", "Incremental streaming view with append_chunk / finish / reset",
      ),
    ),
    (
      "@ui_dynamic.dynamic_ui_surface(json, registry)",
      "(Signal[String], DynamicActionRegistry)",
      "—",
      zh_en(
        ctx, "白名单校验的 JSON 生成式 UI 响应式渲染沙箱", "Whitelist-validated JSON Generative UI reactive surface",
      ),
    ),
    (
      "@ui_dynamic.render_dynamic_ui(spec, registry)",
      "(DynamicNodeSpec, DynamicActionRegistry) -> @ui_dsl.Node",
      "—",
      zh_en(
        ctx, "将已校验的 DynamicNodeSpec 树直接渲染为原生 UI 节点",
        "Renders a validated DynamicNodeSpec tree directly into native UI nodes",
      ),
    ),
    (
      "DynamicActionRegistry::register(id, handler)",
      "(String, (Map[String, Json]) -> Unit)",
      "—",
      zh_en(
        ctx, "注册允许被动态界面按钮或开关触发的宿主动作", "Registers an allow-listed host action callable by dynamic controls",
      ),
    ),
  ])

  let live_md_src = @ui_reactive.use_signal(
    "### Live Dual-Pane Markdown\n\n1. Pure MoonBit parser\n2. Ordered lists & **bold** spans\n3. Clickable [Kaguya GitHub](https://github.com/unmbt/kaguya) link",
  )
  let clicked_link = @ui_reactive.use_signal(
    zh_en(
      ctx, "点击右侧预览中的链接测试回调", "Click any link in the preview",
    ),
  )
  let live_md_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "双栏实时编辑预览与链接点击", "Dual-Pane Live Editor & Link Callback",
    ),
    description=zh_en(
      ctx, "左侧编辑 Markdown 源码，右侧即时渲染有序列表 1. 与可点击链接 on_link_click。",
      "Edit Markdown source on the left to preview live ordered lists and clickable on_link_click links on the right.",
    ),
    code=(
      #|@ui_markdown.markdown_view(src, on_link_click=fn(url) { ... })
    ),
    test_id="demo-markdown-live-dual",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.grid(
          auto_fit_min=240.0,
          gap=12.0,
          row_gap=12.0,
          width=@ui_protocol.Size::Fill,
          children=[
            @ui_widgets.textarea(
              live_md_src,
              min_rows=6,
              max_rows=10,
              width=@ui_protocol.Size::Fill,
              test_id="md-live-editor-input",
            ),
            @ui_dsl.column(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.pad(12.0),
                @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
                @ui_dsl.border_dyn(fn() {
                  ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
                }),
              ]),
              children=[
                @ui_markdown.markdown_view(
                  live_md_src,
                  on_link_click=fn(url) {
                    clicked_link.set("on_link_click -> \{url}")
                    ctx.message(
                      "Link: \{url}",
                      variant=@ui_widgets.ToastVariant::Info,
                    )
                  },
                  test_id="md-live-preview",
                ),
              ],
            ),
          ],
        ),
        readout_pill(fn() { clicked_link.get() }, test_id="md-link-log"),
      ])
    },
  )

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "Markdown 渲染", "Markdown"),
        subtitle=zh_en(
          ctx, "纯 MoonBit 富文本 Markdown 实时双栏编辑、可点击链接、有序列表与 AI 增量流式渲染（生成式 UI 已独立至 GenUI 专页）。",
          "Pure MoonBit live dual-pane Markdown editor, clickable links, ordered lists, and AI streaming blocks.",
        ),
        badge="AI-Native",
        test_id="page-header-markdown",
      ),
      @chrome.demo_grid(
        [live_md_demo, md_demo, stream_demo, dynamic_demo],
        single_col=true,
      ),
      api,
    ],
    test_id="page-markdown",
  )

  let toc = [
    (
      "live-dual",
      zh_en(
        ctx, "双栏实时编辑预览与链接点击", "Dual-Pane Live Editor & Link Callback",
      ),
    ),
    ("markdown", zh_en(ctx, "Markdown 文档渲染", "Markdown Document")),
    ("streaming", zh_en(ctx, "AI 增量流式渲染", "AI Streaming Markdown")),
    ("dynamic-ui", zh_en(ctx, "生成式 UI 沙箱", "Dynamic UI Sandbox")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Data Display 10/14: CodeEditor (`code-editor`)
fn page_code_editor(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let mbt_sample =
    #|///|
    #|fn counter_card() -> @ui_dsl.Node {
    #|  let count = @ui_reactive.use_state("count", 0)
    #|  @ui_dsl.column(gap=8.0, children=[
    #|    @ui_dsl.text_dyn(fn() { "Count: \{count.get()}" }),
    #|    @ui_widgets.button("Increment", on_click=fn() {
    #|      count.update(fn(v) { v + 1 })
    #|    }),
    #|  ])
    #|}
  let json_sample =
    #|{
    #|  "type": "card",
    #|  "title": "Kaguya GenUI Payload",
    #|  "children": [
    #|    { "type": "badge", "label": "Verified", "tone": "success" },
    #|    { "type": "progress", "value": 0.85 }
    #|  ]
    #|}
  let readonly_sample =
    #|///| Pure Native AOT release entry — 0B dev bloat
    #|fn main {
    #|  let app = @engine_core.App::new(title="Kaguya Release")
    #|  app.run(fn() { counter_card() })
    #|}

  let editor_lang = @ui_reactive.use_signal("mbt")
  let show_lines = @ui_reactive.use_signal(true)
  let mbt_editor_state = @ui_editor.CodeEditorState::new(
    initial=mbt_sample,
    language=@ui_editor.SyntaxLanguage::MoonBit,
  )
  let json_editor_state = @ui_editor.CodeEditorState::new(
    initial=json_sample,
    language=@ui_editor.SyntaxLanguage::Json,
  )
  let readonly_state = @ui_editor.CodeEditorState::new(
    initial=readonly_sample,
    language=@ui_editor.SyntaxLanguage::MoonBit,
  )
  let editor_ops : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)

  let editor_code =
    #|let state = @ui_editor.CodeEditorState::new(
    #|  initial="let x = 42",
    #|  language=@ui_editor.SyntaxLanguage::MoonBit,
    #|)
    #|// Supports 1px blinking caret, monospace pixel-accurate drag selection,
    #|// Arrow / Home / End / Delete / Backspace / Undo / Redo!
    #|@ui_editor.code_editor(
    #|  state,
    #|  width=@ui_protocol.Size::Fill,
    #|  height=@ui_protocol.Size::Px(240.0),
    #|  show_line_numbers=true,
    #|)

  let readonly_code =
    #|let state = @ui_editor.CodeEditorState::new(
    #|  initial=source,
    #|  language=@ui_editor.SyntaxLanguage::MoonBit,
    #|)
    #|@ui_editor.code_editor(
    #|  state,
    #|  width=@ui_protocol.Size::Fill,
    #|  height=@ui_protocol.Size::Px(130.0),
    #|  show_line_numbers=true,
    #|  read_only=true,
    #|)

  let live_editor_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "可编辑语法高亮编辑器 Interactive CodeEditor", "Editable Syntax-Highlighted CodeEditor",
    ),
    description=zh_en(
      ctx, "基于 PieceTable 缓冲区，配备 1px 闪烁光标、等宽字体像素级拖拽选区、MoonBit / JSON 实时语法高亮，完整支持方向键 / `Home` / `End` / `Delete` / `Backspace` / `Ctrl+Z` 撤销与 `Ctrl+Y` 重做。",
      "PieceTable-backed editor featuring a 1px blinking caret, monospace pixel-accurate drag selection, live MoonBit/JSON syntax highlighting, and full Arrow / Home / End / Delete / Undo / Redo keyboard editing.",
    ),
    code=editor_code,
    test_id="demo-code-editor",
    fn() {
      let active_editor = fn() -> @ui_editor.CodeEditorState {
        if editor_lang.peek() == "json" {
          json_editor_state
        } else {
          mbt_editor_state
        }
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.segmented_control(
              editor_lang,
              [("mbt", "MoonBit"), ("json", "JSON")],
              test_id="editor-lang-switch",
            ),
            @ui_widgets.button(
              "Insert Comment",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="editor-insert-btn",
              on_click=fn() {
                let st = active_editor()
                if editor_lang.peek() == "json" {
                  st.insert_at_cursors(" ")
                } else {
                  st.insert_at_cursors("// edited\n")
                }
                editor_ops.update(fn(n) { n + 1 })
              },
            ),
            @ui_widgets.button(
              "Undo",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="editor-undo-btn",
              on_click=fn() {
                let _ = active_editor().undo()
                editor_ops.update(fn(n) { n + 1 })
              },
            ),
            @ui_widgets.button(
              "Redo",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="editor-redo-btn",
              on_click=fn() {
                let _ = active_editor().redo()
                editor_ops.update(fn(n) { n + 1 })
              },
            ),
            @ui_widgets.button(
              "Select All",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="editor-select-all-btn",
              on_click=fn() {
                active_editor().select_all()
                editor_ops.update(fn(n) { n + 1 })
              },
            ),
            @ui_widgets.switch_toggle(
              show_lines,
              label="Line Numbers",
              test_id="editor-line-numbers-toggle",
            ),
          ],
        ),
        @ui_dsl.show(fn() { editor_lang.get() == "mbt" && show_lines.get() }, fn() {
          @ui_editor.code_editor(
            mbt_editor_state,
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(240.0),
            show_line_numbers=true,
            label="MoonBit Code Editor",
            test_id="demo-editor-mbt",
          )
        }),
        @ui_dsl.show(fn() { editor_lang.get() == "mbt" && !show_lines.get() }, fn() {
          @ui_editor.code_editor(
            mbt_editor_state,
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(240.0),
            show_line_numbers=false,
            label="MoonBit Code Editor (No Line Numbers)",
            test_id="demo-editor-mbt-plain",
          )
        }),
        @ui_dsl.show(fn() { editor_lang.get() == "json" && show_lines.get() }, fn() {
          @ui_editor.code_editor(
            json_editor_state,
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Px(240.0),
            show_line_numbers=true,
            label="JSON Code Editor",
            test_id="demo-editor-json",
          )
        }),
        @ui_dsl.show(
          fn() { editor_lang.get() == "json" && !show_lines.get() },
          fn() {
            @ui_editor.code_editor(
              json_editor_state,
              width=@ui_protocol.Size::Fill,
              height=@ui_protocol.Size::Px(240.0),
              show_line_numbers=false,
              label="JSON Code Editor (No Line Numbers)",
              test_id="demo-editor-json-plain",
            )
          },
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              zh_en(ctx, "添加多光标", "Add Multi-Cursor"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              size=@ui_dsl.ControlSize::Small,
              test_id="editor-add-cursor-btn",
              on_click=fn() {
                let st = if editor_lang.get() == "json" {
                  json_editor_state
                } else {
                  mbt_editor_state
                }
                let next_off = st.primary_cursor().caret + 16
                let max_off = st.text().length()
                st.add_cursor(if next_off < max_off { next_off } else { 0 })
                editor_ops.update(fn(n) { n + 1 })
              },
            ),
            @ui_widgets.button(
              zh_en(ctx, "单光标重置", "Single Cursor"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              size=@ui_dsl.ControlSize::Small,
              on_click=fn() {
                let st = if editor_lang.get() == "json" {
                  json_editor_state
                } else {
                  mbt_editor_state
                }
                st.set_cursors([0])
                editor_ops.update(fn(n) { n + 1 })
              },
            ),
          ],
        ),
        readout_pill(
          fn() {
            let is_json = editor_lang.get() == "json"
            let lang_lbl = if is_json { "JSON" } else { "MoonBit" }
            let st = if is_json { json_editor_state } else { mbt_editor_state }
            let cur = st.primary_cursor()
            let src = st.text()
            let mut ln = 1
            let mut col = 1
            let mut idx = 0
            for ch in src {
              if idx >= cur.caret {
                break
              }
              if ch == '\n' {
                ln = ln + 1
                col = 1
              } else {
                col = col + 1
              }
              idx = idx + 1
            }
            let curs_n = st.cursors().length()
            let _ = editor_ops.get()
            "Ln \{ln}, Col \{col} · Cursors: \{curs_n} · \{lang_lbl} · Line numbers: \{show_lines.get()}"
          },
          test_id="editor-status-readout",
        ),
      ])
    },
  )

  let readonly_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "只读代码预览 Read-Only Code Viewer", "Read-Only Syntax Viewer",
    ),
    description=zh_en(
      ctx, "设置 `read_only=true` 用于源码文档、日志片段或配置审计，仍保留流畅的鼠标拖拽选中与一键复制能力。",
      "Set `read_only=true` for documentation embeds and config audits while keeping drag selection and clipboard copy active.",
    ),
    code=readonly_code,
    test_id="demo-code-editor-readonly",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_editor.code_editor(
          readonly_state,
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(130.0),
          show_line_numbers=true,
          read_only=true,
          label="Read-Only MoonBit Viewer",
          test_id="demo-editor-readonly",
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              zh_en(ctx, "复制选中或全文", "Copy Selection / All"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="editor-readonly-copy-btn",
              on_click=fn() {
                let txt = readonly_state.copy_selection_or_all()
                @ui_protocol.clipboard_set_text(txt)
                ctx.message(
                  zh_en(ctx, "已复制到剪贴板", "Copied to clipboard"),
                  variant=@ui_widgets.ToastVariant::Success,
                )
              },
            ),
          ],
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="CodeEditor API", [
    (
      "@ui_editor.code_editor(state)",
      "CodeEditorState",
      "—",
      zh_en(
        ctx, "绑定 PieceTable 文本状态、1px 闪烁光标与像素级拖拽选区",
        "Mounts the PieceTable-backed syntax editor with blinking caret and drag selection",
      ),
    ),
    (
      "CodeEditorState::new(initial?, language?)",
      "(String, SyntaxLanguage)",
      "Plain",
      zh_en(
        ctx, "初始化文本缓冲区并指定语法高亮语言（MoonBit | Json | Plain）",
        "Initializes the buffer with syntax highlighting for MoonBit, Json, or Plain",
      ),
    ),
    (
      "show_line_numbers / read_only",
      "Bool / Bool",
      "true / false",
      zh_en(
        ctx, "控制左侧行号槽显示以及只读模式开关", "Toggles the line-number gutter and read-only viewing mode",
      ),
    ),
    (
      "insert_at_cursors / undo / redo",
      "Methods on CodeEditorState",
      "—",
      zh_en(
        ctx, "编程式光标插入文本及历史栈撤销/重做", "Programmatic text insertion and undo/redo history navigation",
      ),
    ),
    (
      "move_left / move_right / move_line_start / move_line_end",
      "Methods on CodeEditorState",
      "—",
      zh_en(
        ctx, "支持方向键、Home/End 导航及 Shift 扩展选区", "Keyboard caret movement for arrows, Home/End, and Shift selection extension",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "代码编辑器 CodeEditor", "CodeEditor"),
        subtitle=zh_en(
          ctx, "纯 MoonBit 原生代码编辑器：1px 闪烁光标、等宽字体像素级拖拽选区、MoonBit / JSON 语法高亮与完整键盘编辑快捷键。",
          "Pure MoonBit native code editor with 1px blinking caret, pixel-accurate monospace drag selection, live syntax highlighting, and full keyboard navigation.",
        ),
        badge="Editor",
        test_id="page-header-code-editor",
      ),
      @chrome.demo_grid([live_editor_demo, readonly_demo], single_col=true),
      api,
    ],
    test_id="page-code-editor",
  )

  let toc = [
    (
      "editable-editor",
      zh_en(ctx, "可编辑语法高亮编辑器", "Editable CodeEditor"),
    ),
    ("readonly-viewer", zh_en(ctx, "只读代码预览", "Read-Only Viewer")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Data Display 11/14: Progress & Spinner (`progress`)
fn page_progress(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let progress : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(60.0)
  let syncing = @ui_reactive.use_signal(true)

  let progress_code =
    #|let progress = @ui_reactive.use_signal((60.0 : Float))
    #|@ui_widgets.progress_bar(
    #|  fn() { progress.get() },
    #|  max=100.0,
    #|  width=260.0,
    #|  height=10.0,
    #|  label="AOT Compilation",
    #|)

  let spinner_code =
    #|@ui_dsl.row(gap=18.0, align=@ui_protocol.Align::Center, children=[
    #|  @ui_widgets.spinner(size=@ui_widgets.SpinnerSize::Sm, label="Sm"),
    #|  @ui_widgets.spinner(size=@ui_widgets.SpinnerSize::Md, label="Md"),
    #|  @ui_widgets.spinner(size=@ui_widgets.SpinnerSize::Lg, label="Lg"),
    #|])

  let progress_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "响应式进度条 ProgressBar", "Interactive ProgressBar",
    ),
    description=zh_en(
      ctx, "通过闭包实时绑定 0..max 进度值，支持自定义宽度、轨道高度与无障碍标签。",
      "Reactive 0..max progress bar with smooth track interpolation, customizable thickness, and accessible labels.",
    ),
    code=progress_code,
    test_id="demo-progress-spinner",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        @ui_widgets.progress_bar(
          fn() { progress.get() },
          max=100.0,
          width=260.0,
          height=10.0,
          label="AOT Compilation",
          test_id="demo-progress-bar",
        ),
        @ui_widgets.progress_bar(
          fn() { progress.get() },
          max=100.0,
          width=260.0,
          height=5.0,
          label="Slim Progress Track",
          test_id="demo-progress-bar-slim",
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "-10%",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="progress-dec-btn",
              on_click=fn() {
                progress.update(fn(v) {
                  let next = v - (10.0 : Float)
                  if next < (0.0 : Float) {
                    (0.0 : Float)
                  } else {
                    next
                  }
                })
              },
            ),
            @ui_widgets.button(
              "+10%",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="progress-inc-btn",
              on_click=fn() {
                progress.update(fn(v) {
                  let next = v + (10.0 : Float)
                  if next > (100.0 : Float) {
                    (100.0 : Float)
                  } else {
                    next
                  }
                })
              },
            ),
            @ui_widgets.button(
              "100%",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="progress-full-btn",
              on_click=fn() { progress.set(100.0) },
            ),
            themed_text_dyn(
              fn() { "\{progress.get().to_int()}%" },
              size=13.0,
              weight=@ui_protocol.FontWeight::SemiBold,
              accent=true,
              test_id="progress-readout",
            ),
          ],
        ),
      ])
    },
  )

  let spinner_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "加载指示器 Spinner (Sm / Md / Lg)", "Loading Spinners (Sm / Md / Lg)",
    ),
    description=zh_en(
      ctx, "提供三档标准尺寸，并可与内容状态切换联动提示异步任务进行中。",
      "Three standard spinner sizes paired with an interactive loading-state toggle.",
    ),
    code=spinner_code,
    test_id="demo-spinner",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=18.0,
          cross_gap=10.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.spinner(
              size=@ui_widgets.SpinnerSize::Sm,
              label="Sm",
              test_id="demo-spinner-sm",
            ),
            @ui_widgets.spinner(
              size=@ui_widgets.SpinnerSize::Md,
              label="Md",
              test_id="demo-spinner-md",
            ),
            @ui_widgets.spinner(
              size=@ui_widgets.SpinnerSize::Lg,
              label="Lg",
              test_id="demo-spinner-lg",
            ),
          ],
        ),
        @ui_widgets.divider(),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.switch_toggle(
              syncing,
              label=zh_en(ctx, "模拟同步中状态", "Simulate Syncing"),
              test_id="spinner-sync-toggle",
            ),
            @ui_dsl.show(
              fn() { syncing.get() },
              fallback=fn() {
                @ui_widgets.badge(
                  zh_en(ctx, "已就绪", "Ready"),
                  variant=@ui_widgets.BadgeVariant::Success,
                )
              },
              fn() {
                @ui_widgets.spinner(
                  size=@ui_widgets.SpinnerSize::Sm,
                  label=zh_en(ctx, "同步中...", "Syncing..."),
                )
              },
            ),
          ],
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Progress & Spinner API", [
    (
      "progress_bar(value, max?, width?, height?, label?)",
      "(() -> Float, Float, Float, Float, String)",
      "max=100.0",
      zh_en(
        ctx, "响应式进度条（0..max），支持自定义宽高与标签", "Reactive progress bar (0..max) with custom geometry and label",
      ),
    ),
    (
      "spinner(size?, label?)",
      "(SpinnerSize, String?)",
      "Md / None",
      zh_en(
        ctx, "三档尺寸（Sm / Md / Lg）加载指示器", "Loading indicator in Sm / Md / Lg sizes",
      ),
    ),
    (
      "SpinnerSize",
      "Sm | Md | Lg",
      "Md",
      zh_en(
        ctx, "加载指示器尺寸枚举", "Size enum for spinner diameter and stroke weight",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(
          ctx, "进度条与加载 Progress & Spinner", "Progress & Spinner",
        ),
        subtitle=zh_en(
          ctx, "清晰传达任务完成百分比与不确定时长异步加载状态的反馈组件。",
          "Determinate progress tracks and indeterminate loading spinners for async operations.",
        ),
        badge="States",
        test_id="page-header-progress",
      ),
      @chrome.demo_grid([progress_demo, spinner_demo]),
      api,
    ],
    test_id="page-progress",
  )

  let toc = [
    ("progress-bar", zh_en(ctx, "响应式进度条", "ProgressBar")),
    ("spinner", zh_en(ctx, "加载指示器", "Spinner")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Data Display 12/14: Skeleton (`skeleton`)
fn page_skeleton(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let skeleton_loading = @ui_reactive.use_signal(true)
  let skeleton_animated = @ui_reactive.use_signal(true)

  let skeleton_code =
    #|let loading = @ui_reactive.use_signal(true)
    #|let animated = @ui_reactive.use_signal(true)
    #|@ui_widgets.card(padding=@ui_protocol.Edge::all(14.0), gap=12.0, children=[
    #|  @ui_widgets.skeleton(
    #|    width=@ui_protocol.Size::Fill,
    #|    height=@ui_protocol.Size::Px(96.0),
    #|    radius=8.0,
    #|    animated=true,
    #|  ),
    #|  @ui_dsl.row(gap=12.0, align=@ui_protocol.Align::Center, children=[
    #|    @ui_widgets.skeleton(width=@ui_protocol.Size::Px(42.0), circle=true, animated=true),
    #|    @ui_dsl.column(gap=6.0, children=[
    #|      @ui_widgets.skeleton(width=@ui_protocol.Size::Px(150.0), height=@ui_protocol.Size::Px(15.0), round=true),
    #|      @ui_widgets.skeleton(width=@ui_protocol.Size::Px(96.0), height=@ui_protocol.Size::Px(11.0), round=true),
    #|    ]),
    #|  ]),
    #|  @ui_widgets.skeleton(text=true, repeat=3, height=@ui_protocol.Size::Px(13.0), animated=true),
    #|])

  let presets_code =
    #|// Naive UI shape & text repeat presets (120Hz render-thread shimmer & pulse)
    #|@ui_widgets.skeleton(text=true, repeat=3, animated=true)
    #|@ui_widgets.skeleton(width=@ui_protocol.Size::Px(140.0), height=@ui_protocol.Size::Px(24.0), round=true)
    #|@ui_widgets.skeleton(width=@ui_protocol.Size::Px(140.0), height=@ui_protocol.Size::Px(24.0), sharp=true)
    #|@ui_widgets.skeleton(width=@ui_protocol.Size::Px(40.0), circle=true)

  let render_skeleton_card = fn(is_anim : Bool) -> @ui_dsl.Node {
    @ui_widgets.card(
      padding=@ui_protocol.Edge::all(14.0),
      gap=12.0,
      width=@ui_protocol.Size::Fill,
      test_id="skeleton-placeholder-card",
      children=[
        @ui_widgets.skeleton(
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(92.0),
          radius=8.0,
          animated=is_anim,
          test_id="skeleton-cover",
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=12.0,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.skeleton(
              width=@ui_protocol.Size::Px(42.0),
              height=@ui_protocol.Size::Px(42.0),
              circle=true,
              animated=is_anim,
              test_id="skeleton-avatar",
            ),
            @ui_dsl.column(
              style=@ui_dsl.Style::of([
                @ui_dsl.flex_grow(1.0),
                @ui_dsl.shrinkable(),
                @ui_dsl.gap(6.0),
              ]),
              children=[
                @ui_widgets.skeleton(
                  width=@ui_protocol.Size::Px(150.0),
                  height=@ui_protocol.Size::Px(15.0),
                  round=true,
                  animated=is_anim,
                ),
                @ui_widgets.skeleton(
                  width=@ui_protocol.Size::Px(100.0),
                  height=@ui_protocol.Size::Px(11.0),
                  round=true,
                  animated=is_anim,
                ),
              ],
            ),
          ],
        ),
        @ui_widgets.skeleton(
          text=true,
          repeat=3,
          height=@ui_protocol.Size::Px(12.0),
          animated=is_anim,
          test_id="skeleton-text-lines",
        ),
      ],
    )
  }

  let profile_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "动态卡片骨架屏 Animated Card Skeleton", "Animated Card Skeleton",
    ),
    description=zh_en(
      ctx, "内置 120Hz 渲染线程流光呼吸动画（Shimmer + Pulse，零 Signal 定时器），可通过开关实时切换「加载中 Loading」与「动画 Animated」状态，对比骨架占位与真实文章卡片。",
      "120Hz render-thread shimmer & pulse animation (zero Signal timers). Toggle Loading and Animated switches to compare the live card skeleton against the hydrated article card.",
    ),
    code=skeleton_code,
    test_id="demo-skeleton",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=14.0,
          cross_gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.switch_toggle(
              skeleton_loading,
              label=zh_en(ctx, "加载中 Loading", "Loading"),
              test_id="skeleton-toggle-btn",
            ),
            @ui_widgets.switch_toggle(
              skeleton_animated,
              label=zh_en(ctx, "动画 Animated", "Animated"),
              test_id="skeleton-animated-toggle",
            ),
          ],
        ),
        @ui_dsl.show(
          fn() { skeleton_loading.get() },
          fallback=fn() {
            @ui_widgets.card(
              padding=@ui_protocol.Edge::all(14.0),
              gap=12.0,
              width=@ui_protocol.Size::Fill,
              test_id="skeleton-loaded-card",
              children=[
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w_fill(),
                    @ui_dsl.h(92.0),
                    @ui_dsl.pad(14.0),
                    @ui_dsl.radius(8.0),
                    @ui_dsl.align(@ui_protocol.Align::Center),
                    @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                    @ui_dsl.bg_dyn(fn() {
                      @ui_dsl.use_theme().bg_surface_elevated
                    }),
                    @ui_dsl.border_dyn(fn() {
                      (1.0, @ui_dsl.use_theme().accent_primary)
                    }),
                  ]),
                  children=[
                    @ui_dsl.column(
                      style=@ui_dsl.Style::of([
                        @ui_dsl.flex_grow(1.0),
                        @ui_dsl.shrinkable(),
                        @ui_dsl.gap(4.0),
                      ]),
                      children=[
                        themed_text(
                          zh_en(
                            ctx, "Kaguya 120Hz 渲染管线", "Kaguya 120Hz Render Pipeline",
                          ),
                          size=15.0,
                          weight=@ui_protocol.FontWeight::Bold,
                        ),
                        themed_text(
                          zh_en(
                            ctx, "纯原生 AOT 静态链接 · 零冗余发布",
                            "Pure Native AOT Static Linking · Zero Release Bloat",
                          ),
                          size=12.0,
                          muted=true,
                        ),
                      ],
                    ),
                    @ui_widgets.badge(
                      "120Hz Ready",
                      variant=@ui_widgets.BadgeVariant::Success,
                    ),
                  ],
                ),
                @ui_dsl.row(
                  width=@ui_protocol.Size::Fill,
                  gap=12.0,
                  align=@ui_protocol.Align::Center,
                  children=[
                    @ui_widgets.avatar(
                      "Kaguya Engine",
                      size=42.0,
                      status=@ui_widgets.AvatarStatus::Online,
                    ),
                    @ui_dsl.column(
                      style=@ui_dsl.Style::of([
                        @ui_dsl.flex_grow(1.0),
                        @ui_dsl.shrinkable(),
                        @ui_dsl.gap(2.0),
                      ]),
                      children=[
                        themed_text(
                          "Kaguya Engine Core",
                          size=14.0,
                          weight=@ui_protocol.FontWeight::SemiBold,
                        ),
                        themed_text(
                          "Hydrated in 4.2ms · 0 layout shift",
                          size=12.0,
                          muted=true,
                        ),
                      ],
                    ),
                  ],
                ),
                themed_text(
                  zh_en(
                    ctx, "骨架屏与真实卡片共享一致的封面、头像与三行正文高度，异步内容就绪后平滑切换无跳动。",
                    "The animated skeleton matches the hydrated cover banner, circular avatar, and 3-line body geometry with zero layout shift.",
                  ),
                  size=13.0,
                ),
              ],
            )
          },
          fn() {
            @ui_dsl.show(
              fn() { skeleton_animated.get() },
              fallback=fn() { render_skeleton_card(false) },
              fn() { render_skeleton_card(true) },
            )
          },
        ),
        readout_pill(
          fn() {
            let phase = if skeleton_loading.get() {
              zh_en(ctx, "骨架占位中", "Skeleton Loading")
            } else {
              zh_en(ctx, "已加载内容", "Hydrated Card")
            }
            let anim = if skeleton_animated.get() {
              "animated=true (120Hz Shimmer+Pulse)"
            } else {
              "animated=false (Static)"
            }
            "\{phase} · \{anim}"
          },
          test_id="skeleton-state-readout",
        ),
      ])
    },
  )

  let presets_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "形状、文本预设与动静对比 Shapes, Text Repeat & Static vs Animated",
      "Shape & Text Presets + Static vs Animated",
    ),
    description=zh_en(
      ctx, "覆盖 Naive UI `text=true, repeat=3` 段落、`round=true` 胶囊、`sharp=true` 直角与 `circle=true` 圆形预设，并直观对比动态流光与静态占位。",
      "Demonstrates `text=true, repeat=3`, `round=true`, `sharp=true`, and `circle=true` presets alongside an Animated vs Static comparison.",
    ),
    code=presets_code,
    test_id="demo-skeleton-article",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=12.0,
          cross_gap=10.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_dsl.column(gap=6.0, align=@ui_protocol.Align::Center, children=[
              @ui_widgets.skeleton(
                width=@ui_protocol.Size::Px(40.0),
                circle=true,
                animated=true,
                test_id="skeleton-preset-circle",
              ),
              themed_text("circle", size=11.5, muted=true),
            ]),
            @ui_dsl.column(gap=6.0, children=[
              @ui_widgets.skeleton(
                width=@ui_protocol.Size::Px(120.0),
                height=@ui_protocol.Size::Px(22.0),
                round=true,
                animated=true,
                test_id="skeleton-preset-round",
              ),
              themed_text("round", size=11.5, muted=true),
            ]),
            @ui_dsl.column(gap=6.0, children=[
              @ui_widgets.skeleton(
                width=@ui_protocol.Size::Px(120.0),
                height=@ui_protocol.Size::Px(22.0),
                sharp=true,
                animated=true,
                test_id="skeleton-preset-sharp",
              ),
              themed_text("sharp", size=11.5, muted=true),
            ]),
          ],
        ),
        @ui_dsl.grid(
          auto_fit_min=210.0,
          gap=12.0,
          row_gap=12.0,
          width=@ui_protocol.Size::Fill,
          children=[
            @ui_widgets.card(
              padding=@ui_protocol.Edge::all(12.0),
              gap=10.0,
              width=@ui_protocol.Size::Fill,
              test_id="skeleton-compare-animated",
              children=[
                @ui_widgets.badge(
                  "animated=true (Shimmer + Pulse)",
                  variant=@ui_widgets.BadgeVariant::Accent,
                ),
                @ui_widgets.skeleton(
                  text=true,
                  repeat=3,
                  height=@ui_protocol.Size::Px(12.0),
                  animated=true,
                ),
              ],
            ),
            @ui_widgets.card(
              padding=@ui_protocol.Edge::all(12.0),
              gap=10.0,
              width=@ui_protocol.Size::Fill,
              test_id="skeleton-compare-static",
              children=[
                @ui_widgets.badge(
                  "animated=false (Static)",
                  variant=@ui_widgets.BadgeVariant::Neutral,
                ),
                @ui_widgets.skeleton(
                  text=true,
                  repeat=3,
                  height=@ui_protocol.Size::Px(12.0),
                  animated=false,
                ),
              ],
            ),
          ],
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Skeleton API", [
    (
      "animated",
      "Bool",
      "true",
      zh_en(
        ctx, "启用 120Hz 渲染线程流光呼吸动画（Shimmer + Pulse）",
        "Enables 120Hz render-thread shimmer & pulse animation",
      ),
    ),
    (
      "circle / round / sharp",
      "Bool / Bool / Bool",
      "false",
      zh_en(
        ctx, "快捷形状预设：正圆头像、全圆角胶囊或直角矩形",
        "Shape presets for circular avatars, full-pill bars, or sharp corners",
      ),
    ),
    (
      "text / repeat",
      "Bool / Int32",
      "false / 1",
      zh_en(
        ctx, "文本段落模式（末行自动缩短）及垂直重复渲染行数",
        "Paragraph mode (shortens trailing line) and stacked repeat row count",
      ),
    ),
    (
      "width / height",
      "@ui_protocol.Size?",
      "Px(160) / Px(16)",
      zh_en(
        ctx, "占位块宽高（支持 Size::Px / Size::Fill；text=true 时默认铺满）",
        "Placeholder width and height (`text=true` defaults to `Size::Fill`)",
      ),
    ),
    (
      "radius",
      "Float",
      "6.0",
      zh_en(
        ctx, "自定义圆角半径（未开启 circle/round/sharp 时生效）",
        "Custom corner radius when no shape preset overrides it",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "骨架屏 Skeleton", "Skeleton"),
        subtitle=zh_en(
          ctx, "Naive UI 风格动态卡片骨架屏，支持 120Hz 渲染线程流光呼吸动画、圆形/胶囊/直角预设与多行文本占位。",
          "Naive UI-style animated skeleton placeholders featuring 120Hz shimmer + pulse motion, shape presets, and multi-line text blocks.",
        ),
        badge="120Hz",
        test_id="page-header-skeleton",
      ),
      @chrome.demo_grid([profile_demo, presets_demo], single_col=true),
      api,
    ],
    test_id="page-skeleton",
  )

  let toc = [
    (
      "card-skeleton",
      zh_en(ctx, "动态卡片骨架屏", "Animated Card Skeleton"),
    ),
    (
      "shape-presets",
      zh_en(ctx, "形状与动静对比", "Shape Presets & Comparison"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Data Display 13/14: Empty (`empty`)
fn page_empty(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let empty_action_count : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(
    0,
  )
  let query_cleared = @ui_reactive.use_signal(false)

  let empty_code =
    #|@ui_widgets.empty_state(
    #|  "No Visual Snapshots Yet",
    #|  description="Run your first HeadlessApp capture to establish a baseline.",
    #|  icon_text="[ ]",
    #|  action_label="Create Snapshot",
    #|  on_action=fn() { ... },
    #|)

  let search_empty_code =
    #|@ui_widgets.empty_state(
    #|  "No Matching Packages",
    #|  description="Try broadening your filter keyword or resetting filters.",
    #|  icon_text="?",
    #|  action_label="Reset Filter",
    #|  on_action=fn() { ... },
    #|)

  let cta_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "带恢复动作的空状态 EmptyState with CTA", "Empty State with Recovery CTA",
    ),
    description=zh_en(
      ctx, "当列表、工作区或历史记录为空时提供清晰说明与主操作引导按钮。",
      "Clear empty-list placeholder paired with a primary recovery CTA.",
    ),
    code=empty_code,
    test_id="demo-empty-state",
    fn() {
      let empty_svg = "<svg viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"5\" width=\"18\" height=\"14\" rx=\"2\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\"/><path d=\"M3 13h5l2 3h4l2-3h5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linejoin=\"round\"/></svg>"
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.empty_state(
          "No Visual Snapshots Yet",
          description="Run your first HeadlessApp capture to establish a baseline.",
          icon_node=fn() {
            @ui_svg.svg_icon(empty_svg, size=32.0, color_fn=fn(t) {
              t.text_muted
            })
          },
          action_label="Create Snapshot",
          on_action=fn() {
            empty_action_count.update(fn(c) { c + 1 })
            ctx.notify(
              "Baseline snapshot queued",
              variant=@ui_widgets.ToastVariant::Success,
            )
          },
          test_id="demo-empty-widget",
        ),
        readout_pill(
          fn() { "Recovery CTA triggered: \{empty_action_count.get()} times" },
          test_id="empty-cta-readout",
        ),
      ])
    },
  )

  let search_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "检索无结果与纯提示空状态 Search & Passive Empty", "Search Empty & Passive State",
    ),
    description=zh_en(
      ctx, "展示自定义图标文字以及点击重置搜索后切换到无按钮的简洁状态。",
      "Custom icon text with interactive filter reset transitioning into a passive empty state.",
    ),
    code=search_empty_code,
    test_id="demo-empty-search",
    fn() {
      @ui_dsl.show(
        fn() { !query_cleared.get() },
        fallback=fn() {
          @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
            @ui_widgets.empty_state(
              "All Filters Cleared",
              description="Waiting for incoming telemetry events.",
              icon_text="✓",
              test_id="demo-empty-passive",
            ),
            @ui_widgets.button(
              zh_en(ctx, "重新模拟无结果", "Simulate No Results Again"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              on_click=fn() { query_cleared.set(false) },
            ),
          ])
        },
        fn() {
          @ui_widgets.empty_state(
            "No Matching Packages",
            description="No packages matched query \"legacy-plugin\".",
            icon_text="?",
            action_label="Reset Filter",
            on_action=fn() { query_cleared.set(true) },
            test_id="demo-empty-search-widget",
          )
        },
      )
    },
  )

  let api = @chrome.api_table(ctx, title="EmptyState API", [
    (
      "title",
      "String",
      "—",
      zh_en(
        ctx, "空状态主标题", "Primary heading explaining the empty view",
      ),
    ),
    (
      "description",
      "String",
      "\"\"",
      zh_en(
        ctx, "补充说明与下一步建议", "Optional explanatory text guiding user recovery",
      ),
    ),
    (
      "icon_text",
      "String",
      "\"\"",
      zh_en(
        ctx, "居中徽章中的简洁图标字符或符号", "Optional compact glyph or symbol displayed inside the empty badge",
      ),
    ),
    (
      "action_label / on_action",
      "String? / (() -> Unit)?",
      "None",
      zh_en(
        ctx, "可选底部主操作按钮文本及点击回调", "Optional recovery CTA button label and click handler",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "空状态 Empty", "Empty (EmptyState)"),
        subtitle=zh_en(
          ctx, "数据为空、初始化引导或搜索无结果时的友好占位组件。",
          "Friendly placeholder views for empty collections, onboarding states, and zero-result searches.",
        ),
        badge="States",
        test_id="page-header-empty",
      ),
      @chrome.demo_grid([cta_demo, search_demo]),
      api,
    ],
    test_id="page-empty",
  )

  let toc = [
    (
      "empty-cta",
      zh_en(ctx, "带恢复动作的空状态", "Empty State with CTA"),
    ),
    (
      "empty-search",
      zh_en(ctx, "检索无结果与纯提示", "Search & Passive Empty"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Data Display 14/14: Result (`result`)
fn page_result(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let result_mode = @ui_reactive.use_signal("success")

  let result_code =
    #|@ui_widgets.result_view(
    #|  @ui_widgets.ResultStatus::Success,
    #|  "Build & Audit Passed",
    #|  subtitle="0 warnings across Native AOT and JS dual targets.",
    #|  actions=[@ui_widgets.button("Continue", variant=@ui_widgets.ButtonVariant::Primary)],
    #|)

  let forbidden_code =
    #|@ui_widgets.result_view(
    #|  @ui_widgets.ResultStatus::Forbidden,
    #|  "403 · Access Restricted",
    #|  subtitle="MCP destructive actions require explicit user confirmation.",
    #|  actions=[
    #|    @ui_widgets.button("Request Approval", variant=@ui_widgets.ButtonVariant::Primary),
    #|    @ui_widgets.button("Back", variant=@ui_widgets.ButtonVariant::Ghost),
    #|  ],
    #|)

  let switcher_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "六种结果状态切换 Switchable ResultView", "Switchable ResultView (All Statuses)",
    ),
    description=zh_en(
      ctx, "一键切换 `Success / Error / Warning / Info / Forbidden / NotFound` 全部语义状态与对应操作按钮。",
      "Switch live across Success, Error, Warning, Info, Forbidden, and NotFound result views.",
    ),
    code=result_code,
    test_id="demo-result-view",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=6.0,
          cross_gap=6.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.segmented_control(
              result_mode,
              [
                ("success", "Success"),
                ("error", "Error"),
                ("warning", "Warn"),
                ("info", "Info"),
                ("forbidden", "403"),
                ("notfound", "404"),
              ],
              test_id="result-status-switch",
            ),
          ],
        ),
        @ui_dsl.show(fn() { result_mode.get() == "success" }, fn() {
          let ok_svg = "<svg viewBox=\"0 0 24 24\"><circle cx=\"12\" cy=\"12\" r=\"9\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\"/><path d=\"M8 12.5l2.5 2.5L16 9.5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/></svg>"
          @ui_widgets.result_view(
            @ui_widgets.ResultStatus::Success,
            "Build & Audit Passed",
            subtitle="0 warnings across Native AOT and JS dual targets.",
            icon_node=fn() {
              @ui_svg.svg_icon(ok_svg, size=36.0, color_fn=fn(t) { t.success })
            },
            actions=[
              @ui_widgets.button(
                "Continue",
                variant=@ui_widgets.ButtonVariant::Primary,
                on_click=fn() {
                  ctx.notify(
                    "Continuing workflow",
                    variant=@ui_widgets.ToastVariant::Success,
                  )
                },
              ),
            ],
            test_id="result-view-success",
          )
        }),
        @ui_dsl.show(fn() { result_mode.get() == "error" }, fn() {
          @ui_widgets.result_view(
            @ui_widgets.ResultStatus::Error,
            "Shader Validation Failed",
            subtitle="Uniform binding slot 2 expected Float4 but received Float2.",
            actions=[
              @ui_widgets.button(
                "Retry Check",
                variant=@ui_widgets.ButtonVariant::Danger,
                on_click=fn() { result_mode.set("success") },
              ),
            ],
            test_id="result-view-error",
          )
        }),
        @ui_dsl.show(fn() { result_mode.get() == "warning" }, fn() {
          @ui_widgets.result_view(
            @ui_widgets.ResultStatus::Warning,
            "Reduced Effect Quality",
            subtitle="Backdrop blur radius clamped to maintain 120Hz frame budget.",
            actions=[
              @ui_widgets.button(
                "Inspect Settings",
                variant=@ui_widgets.ButtonVariant::Secondary,
                on_click=fn() { result_mode.set("info") },
              ),
            ],
            test_id="result-view-warning",
          )
        }),
        @ui_dsl.show(fn() { result_mode.get() == "info" }, fn() {
          @ui_widgets.result_view(
            @ui_widgets.ResultStatus::Info,
            "HMR Patch Applied",
            subtitle="Swapped 2 component boundaries while preserving all Signal state.",
            actions=[
              @ui_widgets.button(
                "Dismiss",
                variant=@ui_widgets.ButtonVariant::Ghost,
                on_click=fn() { result_mode.set("success") },
              ),
            ],
            test_id="result-view-info",
          )
        }),
        @ui_dsl.show(fn() { result_mode.get() == "forbidden" }, fn() {
          @ui_widgets.result_view(
            @ui_widgets.ResultStatus::Forbidden,
            "403 · Permission Required",
            subtitle="Destructive automation action requires explicit user approval.",
            actions=[
              @ui_widgets.button(
                "Request Access",
                variant=@ui_widgets.ButtonVariant::Primary,
                on_click=fn() { result_mode.set("info") },
              ),
            ],
            test_id="result-view-forbidden",
          )
        }),
        @ui_dsl.show(fn() { result_mode.get() == "notfound" }, fn() {
          @ui_widgets.result_view(
            @ui_widgets.ResultStatus::NotFound,
            "404 · Route Not Found",
            subtitle="No Studio showcase matches the requested slug.",
            actions=[
              @ui_widgets.button(
                "Reset View",
                variant=@ui_widgets.ButtonVariant::Primary,
                on_click=fn() { result_mode.set("success") },
              ),
            ],
            test_id="result-view-notfound",
          )
        }),
      ])
    },
  )

  let multi_action_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "多操作组合结果页 Multi-Action Result", "Multi-Action Result Card",
    ),
    description=zh_en(
      ctx, "通过 `actions` 数组组合主按钮与次级操作按钮，引导用户在关键流程结束后继续下一步。",
      "Combine primary and secondary buttons in `actions` to guide users after completion or access gates.",
    ),
    code=forbidden_code,
    test_id="demo-result-actions",
    fn() {
      @ui_widgets.result_view(
        @ui_widgets.ResultStatus::Success,
        zh_en(ctx, "发布产物校验通过", "Release Bundle Verified"),
        subtitle=zh_en(
          ctx, "所有双目标检查、视觉差分门禁与无障碍审计均已通过。",
          "Dual-target checks, visual diff gates, and accessibility audits all passed.",
        ),
        actions=[
          @ui_widgets.button(
            zh_en(ctx, "导出报告", "Export Report"),
            variant=@ui_widgets.ButtonVariant::Primary,
            on_click=fn() {
              ctx.message(
                zh_en(
                  ctx, "已导出发布校验报告", "Verification report exported",
                ),
                variant=@ui_widgets.ToastVariant::Success,
              )
            },
          ),
          @ui_widgets.button(
            zh_en(ctx, "返回首页", "Back Home"),
            variant=@ui_widgets.ButtonVariant::Secondary,
            on_click=fn() {
              ctx.message(
                zh_en(ctx, "返回总览", "Returned to overview"),
                variant=@ui_widgets.ToastVariant::Info,
              )
            },
          ),
        ],
        test_id="demo-result-multi-actions",
      )
    },
  )

  let api = @chrome.api_table(ctx, title="ResultView API", [
    (
      "status",
      "ResultStatus",
      "—",
      zh_en(
        ctx, "结果语义状态：Success | Error | Warning | Info | Forbidden | NotFound",
        "Outcome status enum: Success | Error | Warning | Info | Forbidden | NotFound",
      ),
    ),
    (
      "title",
      "String",
      "—",
      zh_en(ctx, "醒目的结果页主标题", "Prominent outcome heading"),
    ),
    (
      "subtitle",
      "String",
      "\"\"",
      zh_en(
        ctx, "解释详细原因或后续指引的副标题", "Optional explanatory subtitle beneath the heading",
      ),
    ),
    (
      "actions",
      "Array[@ui_dsl.Node]",
      "[]",
      zh_en(
        ctx, "底部水平排列的操作按钮区", "Action buttons rendered below the result summary",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "结果页 Result", "Result (ResultView)"),
        subtitle=zh_en(
          ctx, "用于反馈重要操作最终结果或 HTTP 异常状态页面，覆盖成功、失败、警告、信息、403 与 404 六种语义。",
          "Full outcome views communicating completion, failure, warnings, info, 403 Forbidden, and 404 NotFound states.",
        ),
        badge="States",
        test_id="page-header-result",
      ),
      @chrome.demo_grid([switcher_demo, multi_action_demo], single_col=true),
      api,
    ],
    test_id="page-result",
  )

  let toc = [
    (
      "switchable-result",
      zh_en(ctx, "六种结果状态切换", "Switchable ResultView"),
    ),
    (
      "multi-action",
      zh_en(ctx, "多操作组合结果页", "Multi-Action Result"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}
