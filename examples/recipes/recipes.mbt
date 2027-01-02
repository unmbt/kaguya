///|
fn recipe_text(
  content : String,
  size~ : Float = 13.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  muted~ : Bool = false,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.text(
    content,
    size~,
    weight~,
    color=if muted { t0.text_secondary } else { t0.text_primary },
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  @ui_dsl.bind_text_style(node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: size,
      weight,
      color: if muted {
        t.text_secondary
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  node
}

///|
fn recipe_text_dyn(
  content : () -> String,
  size~ : Float = 13.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  muted~ : Bool = false,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.text_dyn(
    content,
    size~,
    weight~,
    color=if muted { t0.text_secondary } else { t0.text_primary },
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  @ui_dsl.bind_text_style(node, fn() {
    let t = @ui_dsl.use_theme()
    {
      font_size: size,
      weight,
      color: if muted {
        t.text_secondary
      } else {
        t.text_primary
      },
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  node
}

///|
/// Golden Recipe 1: Master-Detail Settings Console
/// Verified with 0 layout/contrast defects in both Light and Dark themes.
pub fn master_detail_settings() -> @ui_dsl.Node {
  let active_section = @ui_reactive.use_state("settings_section", "General")
  let auto_save = @ui_reactive.use_state("settings_autosave", true)
  let workspace_name = @ui_reactive.use_state("settings_ws", "Kaguya Studio")
  let accent_preset = @ui_reactive.use_state("settings_accent", "emerald")
  let compact_density = @ui_reactive.use_state("settings_compact", false)
  let email_alerts = @ui_reactive.use_state("settings_email_alerts", true)
  let digest_channel = @ui_reactive.use_state("settings_digest", "daily")
  let mfa_enabled = @ui_reactive.use_state("settings_mfa", true)
  let session_timeout : @ui_reactive.Signal[Float] = @ui_reactive.use_state(
    "settings_timeout",
    (30.0 : Float),
  )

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
          recipe_text(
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
          recipe_text_dyn(
            fn() { "\{active_section.get()} Preferences" },
            size=18.0,
            weight=@ui_protocol.FontWeight::Bold,
          ),
          @ui_dsl.show(fn() { active_section.get() == "General" }, fn() {
            @ui_dsl.column(
              style=@ui_dsl.Style::card(),
              test_id="settings-pane-General",
              children=[
                recipe_text("Workspace Name", size=13.0),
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
              ],
            )
          }),
          @ui_dsl.show(fn() { active_section.get() == "Appearance" }, fn() {
            @ui_dsl.column(
              style=@ui_dsl.Style::card(),
              test_id="settings-pane-Appearance",
              children=[
                recipe_text("Accent Palette", size=13.0),
                @ui_widgets.radio_group(
                  accent_preset,
                  [
                    ("emerald", "Emerald"),
                    ("ocean", "Ocean"),
                    ("violet", "Violet"),
                  ],
                  direction=@ui_protocol.Direction::Row,
                  test_id="settings-accent-radio",
                ),
                @ui_widgets.switch_toggle(
                  compact_density,
                  label="Compact Control Density",
                  test_id="settings-compact-toggle",
                ),
              ],
            )
          }),
          @ui_dsl.show(fn() { active_section.get() == "Notifications" }, fn() {
            @ui_dsl.column(
              style=@ui_dsl.Style::card(),
              test_id="settings-pane-Notifications",
              children=[
                @ui_widgets.checkbox(
                  email_alerts,
                  label="Send critical build failure emails",
                  test_id="settings-email-checkbox",
                ),
                recipe_text("Digest Cadence", size=13.0),
                @ui_widgets.select(
                  digest_channel,
                  [
                    ("realtime", "Real-time"),
                    ("daily", "Daily Summary"),
                    ("weekly", "Weekly Report"),
                  ],
                  width=220.0,
                  test_id="settings-digest-select",
                ),
              ],
            )
          }),
          @ui_dsl.show(fn() { active_section.get() == "Security" }, fn() {
            @ui_dsl.column(
              style=@ui_dsl.Style::card(),
              test_id="settings-pane-Security",
              children=[
                @ui_widgets.switch_toggle(
                  mfa_enabled,
                  label="Require hardware key / TOTP MFA",
                  test_id="settings-mfa-toggle",
                ),
                recipe_text_dyn(
                  fn() {
                    "Idle session lock: \{session_timeout.get().to_int()} min"
                  },
                  size=13.0,
                ),
                @ui_widgets.slider(
                  session_timeout,
                  min=5.0,
                  max=120.0,
                  step=5.0,
                  width=240.0,
                  label="Session Timeout",
                  test_id="settings-timeout-slider",
                ),
              ],
            )
          }),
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
        recipe_text(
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
/// Golden Recipe 3: Cmd+K Filterable Command Palette Panel (`@ui_widgets.command_palette`)
pub fn command_palette_panel() -> @ui_dsl.Node {
  let open = @ui_reactive.use_state("cmd_palette_open", false)
  let last_run = @ui_reactive.use_state("cmd_last", "None")
  let items : Array[@ui_widgets.CommandItem] = [
    @ui_widgets.CommandItem::new(
      id="cmd-new",
      label="Create New File",
      shortcut="Ctrl+N",
      group="File",
      fn() { last_run.set("Create New File") },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-theme",
      label="Toggle Light / Dark Theme",
      shortcut="Ctrl+T",
      group="Appearance",
      fn() { last_run.set("Toggle Light / Dark Theme") },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-audit",
      label="Run Layout Audit",
      shortcut="Ctrl+Shift+A",
      group="Diagnostics",
      fn() { last_run.set("Run Layout Audit") },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-export",
      label="Export Release Bundle",
      shortcut="Ctrl+E",
      group="Build",
      fn() { last_run.set("Export Release Bundle") },
    ),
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
        @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
          recipe_text(
            "Command Palette",
            size=16.0,
            weight=@ui_protocol.FontWeight::Bold,
          ),
          @ui_widgets.button(
            "Open Palette (Ctrl+K)",
            variant=@ui_widgets.ButtonVariant::Primary,
            test_id="cmd-palette-open-btn",
            on_click=fn() { open.set(true) },
          ),
        ]),
        recipe_text(
          "Uses @ui_widgets.command_palette with case-insensitive filtering and shortcut badges.",
          size=13.0,
          muted=true,
        ),
        recipe_text_dyn(
          fn() { "Last executed: \{last_run.get()}" },
          size=12.5,
          test_id="cmd-palette-status",
        ),
      ]),
      @ui_widgets.command_palette(
        open,
        items,
        placeholder="Type a command or group (case-insensitive)...",
        test_id="cmd-palette-overlay",
      ),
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
              recipe_text(
                "Overview Pane",
                size=15.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                test_id="workspace-pane-overview",
              ),
            ])
          }),
          @ui_widgets.TabItem::new(id="metrics", label="Metrics", fn() {
            @ui_dsl.column(style=@ui_dsl.Style::card(), children=[
              recipe_text(
                "Metrics Pane",
                size=15.0,
                weight=@ui_protocol.FontWeight::SemiBold,
                test_id="workspace-pane-metrics",
              ),
            ])
          }),
          @ui_widgets.TabItem::new(id="logs", label="Logs", fn() {
            @ui_dsl.column(style=@ui_dsl.Style::card(), children=[
              recipe_text(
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
/// Golden Recipe 6: Multi-Step Form Wizard (`@ui_form` + `@ui_widgets.steps` + `@ui_widgets.toast_host`)
pub fn form_wizard_with_toast() -> @ui_dsl.Node {
  let step = @ui_reactive.use_state("wizard_step", 0)
  let form_ctrl = @ui_form.use_form()
  let project_field = form_ctrl.field(
    "project",
    "kaguya-demo",
    validator=@ui_form.compose_validators([
      @ui_form.required(message="Project name is required"),
      @ui_form.min_length(3, message="At least 3 characters"),
    ]),
  )
  let owner_field = form_ctrl.field(
    "owner",
    "unmbt",
    validator=@ui_form.required(message="Owner email or handle is required"),
  )
  let target_platform = @ui_reactive.use_state("wizard_target", "native")
  let toast_store = @ui_widgets.ToastStore::new()
  let step_items : Array[@ui_widgets.StepItem] = [
    @ui_widgets.StepItem::new(title="Project Info", description="Name & owner"),
    @ui_widgets.StepItem::new(
      title="Target & Launch",
      description="Choose backend",
    ),
  ]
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
        @ui_widgets.steps(step, step_items, test_id="wizard-steps"),
        @ui_form.form(form_ctrl, width=@ui_protocol.Size::Fill, children=fn() {
          [
            @ui_dsl.show(fn() { step.get() == 0 }, fn() {
              @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
                @ui_form.form_item(
                  label="Project Name",
                  field=project_field,
                  required=true,
                  children=fn() {
                    @ui_widgets.text_input(
                      project_field.value,
                      placeholder="kaguya-demo",
                      width=@ui_protocol.Size::Fill,
                      test_id="wizard-project-input",
                    )
                  },
                ),
                @ui_form.form_item(
                  label="Owner",
                  field=owner_field,
                  required=true,
                  children=fn() {
                    @ui_widgets.text_input(
                      owner_field.value,
                      placeholder="team-handle",
                      width=@ui_protocol.Size::Fill,
                      test_id="wizard-owner-input",
                    )
                  },
                ),
              ])
            }),
            @ui_dsl.show(fn() { step.get() == 1 }, fn() {
              @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
                recipe_text("Release Target", size=13.0),
                @ui_widgets.radio_group(
                  target_platform,
                  [
                    ("native", "Native AOT"),
                    ("wasm", "WebAssembly"),
                    ("dual", "Dual Native + JS HMR"),
                  ],
                  direction=@ui_protocol.Direction::Row,
                  test_id="wizard-target-radio",
                ),
                recipe_text_dyn(
                  fn() {
                    "Ready to scaffold '\{project_field.value.get()}' for \{owner_field.value.get()} (\{target_platform.get()})"
                  },
                  size=12.5,
                  muted=true,
                  test_id="wizard-summary",
                ),
              ])
            }),
          ]
        }),
        @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
          @ui_widgets.button(
            "Back",
            test_id="wizard-back",
            variant=@ui_widgets.ButtonVariant::Secondary,
            on_click=fn() { if step.peek() > 0 { step.set(0) } },
          ),
          @ui_widgets.button(
            "Continue",
            test_id="wizard-next",
            variant=@ui_widgets.ButtonVariant::Primary,
            on_click=fn() {
              if step.peek() == 0 {
                if project_field.validate() && owner_field.validate() {
                  step.set(1)
                }
              } else {
                ignore(
                  form_ctrl.submit(fn() {
                    ignore(
                      toast_store.push(
                        "Created project '\{project_field.value.peek()}' (\{target_platform.peek()})",
                        variant=@ui_widgets.ToastVariant::Success,
                      ),
                    )
                  }),
                )
              }
            },
          ),
        ]),
      ]),
      @ui_dsl.show(fn() { toast_store.items.get().length() > 0 }, fn() {
        @ui_widgets.toast_host(
          toast_store,
          placement=@ui_widgets.ToastPlacement::TopRight,
          test_id="wizard-toast-host",
        )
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
        Err(_) => recipe_text("Invalid schema", size=12.0)
      },
      recipe_text_dyn(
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
