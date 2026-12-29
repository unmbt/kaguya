///|
/// Golden Recipe 1: Master-Detail Settings Console
/// Verified with 0 layout/contrast defects in both Light and Dark themes.
pub fn master_detail_settings() -> @ui_dsl.Node {
  let active_section = @ui_reactive.use_state("settings_section", "General")
  let auto_save = @ui_reactive.use_state("settings_autosave", true)
  let workspace_name = @ui_reactive.use_state("settings_ws", "Kaguya Studio")

  let sections = ["General", "Appearance", "Notifications", "Security"]
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
    ]),
    test_id="recipe-master-detail",
    children=[
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(220.0),
          @ui_dsl.h_fill(),
          @ui_dsl.pad(16.0),
          @ui_dsl.gap(8.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
          @ui_dsl.border_width(1.0),
          @ui_dsl.border_color_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
        ]),
        test_id="settings-sidebar",
        children=[
          @ui_dsl.text(
            "Settings",
            size=16.0,
            weight=@ui_protocol.FontWeight::Bold,
          ),
          ..sections.map(fn(sec) {
            @ui_widgets.button(
              sec,
              test_id="settings-nav-\{sec}",
              variant=@ui_widgets.ButtonVariant::Secondary,
              on_click=fn() { active_section.set(sec) },
            )
          }),
        ],
      ),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.flex_grow(1.0),
          @ui_dsl.h_fill(),
          @ui_dsl.pad(24.0),
          @ui_dsl.gap(16.0),
        ]),
        test_id="settings-detail",
        children=[
          @ui_dsl.text_dyn(
            fn() { "\{active_section.get()} Preferences" },
            size=18.0,
            weight=@ui_protocol.FontWeight::Bold,
          ),
          @ui_dsl.column(style=@ui_dsl.Style::card(), children=[
            @ui_dsl.text("Workspace Name", size=13.0),
            @ui_widgets.text_input(
              workspace_name,
              placeholder="Workspace name",
              test_id="settings-ws-input",
            ),
            @ui_widgets.switch_toggle(
              auto_save,
              label="Enable Auto-Save",
              test_id="settings-autosave-toggle",
            ),
          ]),
        ],
      ),
    ],
  )
}

///|
/// Golden Recipe 2: Searchable & Sortable 2D Virtual Data Table
pub fn searchable_virtual_table() -> @ui_dsl.Node {
  let columns : Array[@ui_table.TableColumn] = [
    @ui_table.TableColumn::new(id="id", title="ID", width=100.0, frozen=true),
    @ui_table.TableColumn::new(id="service", title="Service", width=220.0),
    @ui_table.TableColumn::new(id="status", title="Status", width=140.0),
  ]
  let rows : Array[Array[String]] = [
    ["SVC-01", "Auth Gateway", "Healthy"],
    ["SVC-02", "Layout Engine", "Healthy"],
    ["SVC-03", "IPC Broker", "Degraded"],
  ]
  let state = @ui_table.TableState::new(columns, row_height=34.0)
  let query = @ui_reactive.use_state("table_query", "")
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.pad(20.0),
      @ui_dsl.gap(12.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
    ]),
    test_id="recipe-virtual-table",
    children=[
      @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
        @ui_dsl.text(
          "Service Telemetry",
          size=16.0,
          weight=@ui_protocol.FontWeight::Bold,
        ),
        @ui_widgets.button("Apply Filter", test_id="table-apply-filter", on_click=fn() {
          state.set_filter(query.peek())
        }),
      ]),
      @ui_widgets.text_input(
        query,
        placeholder="Filter services...",
        test_id="table-filter-input",
        on_submit=fn(q) { state.set_filter(q) },
      ),
      @ui_table.virtual_table(
        fn() { rows.length() },
        state~,
        cell_text=fn(row_idx, col_id) {
          let r = rows[row_idx]
          match col_id {
            "id" => r[0]
            "service" => r[1]
            _ => r[2]
          }
        },
        viewport_height=280.0,
        test_id="services-table",
      ),
    ],
  )
}

///|
/// Golden Recipe 3: Cmd+K Filterable Command Palette Panel
pub fn command_palette_panel() -> @ui_dsl.Node {
  let query = @ui_reactive.use_state("cmd_query", "")
  let last_run = @ui_reactive.use_state("cmd_last", "None")
  let commands : Array[(String, String)] = [
    ("cmd-new", "Create New File"),
    ("cmd-theme", "Toggle Light / Dark Theme"),
    ("cmd-audit", "Run Layout Audit"),
    ("cmd-export", "Export Release Bundle"),
  ]
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.pad(24.0),
      @ui_dsl.gap(12.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
    ]),
    test_id="recipe-command-palette",
    children=[
      @ui_dsl.column(style=@ui_dsl.Style::card(), children=[
        @ui_dsl.text(
          "Command Palette",
          size=16.0,
          weight=@ui_protocol.FontWeight::Bold,
        ),
        @ui_widgets.text_input(
          query,
          placeholder="Type a command...",
          test_id="cmd-palette-input",
        ),
        @ui_dsl.for_each(
          fn() {
            let q = query.get()
            if q.length() == 0 {
              commands
            } else {
              commands.filter(fn(pair) { pair.1.contains(q) })
            }
          },
          key=fn(pair) { pair.0 },
          fn(pair) {
            @ui_widgets.button(
              pair.1,
              test_id=pair.0,
              variant=@ui_widgets.ButtonVariant::Secondary,
              on_click=fn() { last_run.set(pair.1) },
            )
          },
        ),
        @ui_dsl.text_dyn(
          fn() { "Last executed: \{last_run.get()}" },
          size=12.0,
          test_id="cmd-palette-status",
        ),
      ]),
    ],
  )
}

///|
/// Golden Recipe 4: Multi-Tab Workspace (`@ui_widgets.tabs`)
pub fn tabbed_workspace() -> @ui_dsl.Node {
  let active = @ui_reactive.use_state("ws_tab", "overview")
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.pad(20.0),
      @ui_dsl.gap(12.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
    ]),
    test_id="recipe-tabbed-workspace",
    children=[
      @ui_widgets.tabs(
        active,
        [
          @ui_widgets.TabItem::new(id="overview", label="Overview", fn() {
            @ui_dsl.column(style=@ui_dsl.Style::card(), children=[
              @ui_dsl.text(
                "Overview Pane",
                size=15.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                test_id="workspace-pane-overview",
              ),
            ])
          }),
          @ui_widgets.TabItem::new(id="metrics", label="Metrics", fn() {
            @ui_dsl.column(style=@ui_dsl.Style::card(), children=[
              @ui_dsl.text(
                "Metrics Pane",
                size=15.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                test_id="workspace-pane-metrics",
              ),
            ])
          }),
          @ui_widgets.TabItem::new(id="logs", label="Logs", fn() {
            @ui_dsl.column(style=@ui_dsl.Style::card(), children=[
              @ui_dsl.text(
                "Logs Pane",
                size=15.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                test_id="workspace-pane-logs",
              ),
            ])
          }),
        ],
        test_id="workspace-tabs",
      ),
    ],
  )
}

///|
/// Golden Recipe 5: Streaming AI Chat Panel (`@ui_markdown.streaming_markdown_view`)
pub fn streaming_ai_chat_panel() -> @ui_dsl.Node {
  let md_state = @ui_markdown.StreamingMarkdownState::new()
  md_state.append_chunk(
    "## Kaguya Assistant\n\nReady to help build **zero-bloat** native MoonBit GUIs.\n\n- Pure `.mbt` declarative DSL\n- 120Hz render-thread transitions\n",
  )
  let draft = @ui_reactive.use_state("chat_draft", "")
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.pad(20.0),
      @ui_dsl.gap(12.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
    ]),
    test_id="recipe-ai-chat",
    children=[
      @ui_dsl.column(style=@ui_dsl.Style::card(), children=[
        @ui_markdown.streaming_markdown_view(md_state, test_id="chat-stream"),
      ]),
      @ui_dsl.row(
        style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.gap(8.0)]),
        children=[
          @ui_widgets.text_input(
            draft,
            placeholder="Ask Kaguya...",
            test_id="chat-input",
          ),
          @ui_widgets.button("Send", test_id="chat-send", on_click=fn() {
            let msg = draft.peek()
            if msg.length() > 0 {
              md_state.append_chunk("\n\n**You:** \{msg}\n")
              draft.set("")
            }
          }),
        ],
      ),
    ],
  )
}

///|
/// Golden Recipe 6: Multi-Step Form Wizard with Live Status Toast
pub fn form_wizard_with_toast() -> @ui_dsl.Node {
  let step = @ui_reactive.use_state("wizard_step", 1)
  let project = @ui_reactive.use_state("wizard_project", "kaguya-demo")
  let toast_msg = @ui_reactive.use_state("wizard_toast", "")
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.pad(24.0),
      @ui_dsl.gap(16.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
    ]),
    test_id="recipe-form-wizard",
    children=[
      @ui_dsl.column(style=@ui_dsl.Style::card(), children=[
        @ui_dsl.text_dyn(
          fn() { "Project Setup — Step \{step.get()} of 2" },
          size=16.0,
          weight=@ui_protocol.FontWeight::Bold,
        ),
        @ui_widgets.text_input(
          project,
          placeholder="Project name",
          test_id="wizard-project-input",
        ),
        @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
          @ui_widgets.button(
            "Back",
            test_id="wizard-back",
            variant=@ui_widgets.ButtonVariant::Secondary,
            on_click=fn() { if step.peek() > 1 { step.set(1) } },
          ),
          @ui_widgets.button("Continue", test_id="wizard-next", on_click=fn() {
            if step.peek() < 2 {
              step.set(2)
            } else {
              toast_msg.set("Created project '\{project.peek()}'")
            }
          }),
        ]),
      ]),
      @ui_dsl.show(fn() { toast_msg.get().length() > 0 }, fn() {
        @ui_dsl.column(style=@ui_dsl.Style::card(), test_id="wizard-toast", children=[
          @ui_dsl.text_dyn(fn() { toast_msg.get() }, size=13.0),
        ])
      }),
    ],
  )
}

///|
/// Golden Recipe 7: Safe Allow-Listed Generative UI (`@ui_dynamic`)
pub fn genui_dynamic_card() -> @ui_dsl.Node {
  let reg = @ui_dynamic.DynamicActionRegistry::new()
  let ack = @ui_reactive.use_state("genui_ack", "Pending")
  reg.register("ack_alert", fn(_p) { ack.set("Acknowledged") })
  let schema =
    #|{
    #|  "type": "card",
    #|  "title": "Build Health",
    #|  "subtitle": "Rendered natively via ui_dynamic",
    #|  "test_id": "recipe-genui-card",
    #|  "children": [
    #|    { "type": "badge", "label": "All Green", "tone": "success", "test_id": "recipe-genui-badge" },
    #|    { "type": "progress", "value": 0.9, "test_id": "recipe-genui-progress" },
    #|    { "type": "button", "label": "Acknowledge", "action": "ack_alert", "test_id": "recipe-genui-ack" }
    #|  ]
    #|}
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.pad(20.0),
      @ui_dsl.gap(12.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
    ]),
    test_id="recipe-genui-root",
    children=[
      match @ui_dynamic.parse_dynamic_ui(schema, registry=reg) {
        Ok(spec) => @ui_dynamic.render_dynamic_ui(spec, reg)
        Err(_) => @ui_dsl.text("Invalid schema", size=12.0)
      },
      @ui_dsl.text_dyn(
        fn() { "Status: \{ack.get()}" },
        size=13.0,
        test_id="recipe-genui-status",
      ),
    ],
  )
}

///|
/// Golden Recipe 8: Drop-In AI Agent Governance & Audit Center
pub fn agent_governance_view(server : @ui_mcp.Server) -> @ui_dsl.Node {
  @ui_dsl.column(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.h_fill(),
      @ui_dsl.pad(20.0),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
    ]),
    test_id="recipe-agent-governance",
    children=[@ui_mcp_widgets.agent_settings_panel(server)],
  )
}
