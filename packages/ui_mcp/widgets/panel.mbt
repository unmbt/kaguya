///|
fn access_level_badge(level : @ui_mcp.McpAccessLevel) -> String {
  match level {
    Paused => "Paused"
    ReadOnly => "Read-Only"
    Control => "Control (Undoable)"
  }
}

///|
/// Drop-in AI Agent Connection & Governance Center (`agent_settings_panel`) for Kaguya apps.
/// Mounts with zero extra setup in any pure MoonBit or Native app (0B Release delta when unused):
/// - Real-time Paused / Read-Only / Control access mode toggle;
/// - One-click MCP config export for Claude Desktop, Claude Code, Cursor, VS Code, and Gemini CLI;
/// - Pending `CONFIRM_REQUIRED` HITL approval / rejection cards;
/// - Session-isolated `AgentActionJournal` undo table with per-transaction `[Undo]` buttons;
/// - Live external AI activity feed driven reactively by `server.governance_revision()`.
pub fn agent_settings_panel(
  server : @ui_mcp.Server,
  binary_path~ : String = "myapp",
  test_id~ : String = "kaguya-agent-center",
) -> @ui_dsl.Node {
  let selected_client = @ui_reactive.use_signal(
    @ui_mcp.McpClientKind::ClaudeDesktop,
  )
  let copied_notice = @ui_reactive.use_state("agent_copied", "")

  let clients : Array[@ui_mcp.McpClientKind] = [
    @ui_mcp.McpClientKind::ClaudeDesktop,
    @ui_mcp.McpClientKind::ClaudeCode,
    @ui_mcp.McpClientKind::Cursor,
    @ui_mcp.McpClientKind::VsCode,
    @ui_mcp.McpClientKind::GeminiCli,
  ]

  let panel_style = @ui_dsl.Style::of([
    @ui_dsl.w_fill(),
    @ui_dsl.align(@ui_protocol.Align::Stretch),
    @ui_dsl.pad(16.0),
    @ui_dsl.gap(12.0),
    @ui_dsl.radius(10.0),
    @ui_dsl.border_width(1.0),
    @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
    @ui_dsl.border_color_dyn(fn() { @ui_dsl.use_theme().border }),
  ])

  let section_style = @ui_dsl.Style::of([
    @ui_dsl.w_fill(),
    @ui_dsl.align(@ui_protocol.Align::Stretch),
    @ui_dsl.pad(12.0),
    @ui_dsl.gap(8.0),
    @ui_dsl.radius(8.0),
    @ui_dsl.border_width(1.0),
    @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
    @ui_dsl.border_color_dyn(fn() { @ui_dsl.use_theme().border_subtle }),
  ])

  let status_subtitle = @ui_dsl.text_dyn(
    fn() {
      ignore(server.governance_revision())
      "Server: \{server.name()} · Mode: \{access_level_badge(server.access_level())}"
    },
    size=12.0,
    color=@ui_dsl.use_theme_peek().text_secondary,
  )
  @ui_dsl.bind_text_style(status_subtitle, fn() {
    {
      font_size: 12.0,
      weight: @ui_protocol.FontWeight::Regular,
      color: @ui_dsl.use_theme().text_secondary,
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })

  @ui_dsl.column(style=panel_style, test_id~, children=[
    // 1. Header & Access Mode Switcher
    @ui_dsl.wrap(
      justify=@ui_protocol.Justify::SpaceBetween,
      align=@ui_protocol.Align::Center,
      gap=8.0,
      cross_gap=8.0,
      children=[
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.gap(2.0),
            @ui_dsl.flex_grow(1.0),
            @ui_dsl.flex_shrink(1.0),
            @ui_dsl.min_width(@ui_protocol.Size::Px(180.0)),
          ]),
          children=[
            @ui_dsl.text(
              "AI Agent Control & Audit Center",
              size=16.0,
              weight=@ui_protocol.FontWeight::Bold,
            ),
            status_subtitle,
          ],
        ),
        @ui_dsl.wrap(width=@ui_protocol.Size::Auto, gap=6.0, cross_gap=6.0, children=[
          @ui_widgets.button(
            "Pause",
            test_id="agent-mode-paused",
            variant=@ui_widgets.ButtonVariant::Secondary,
            on_click=fn() {
              server.set_access_level(@ui_mcp.McpAccessLevel::Paused)
            },
          ),
          @ui_widgets.button(
            "Read-Only",
            test_id="agent-mode-readonly",
            variant=@ui_widgets.ButtonVariant::Secondary,
            on_click=fn() {
              server.set_access_level(@ui_mcp.McpAccessLevel::ReadOnly)
            },
          ),
          @ui_widgets.button(
            "Allow Control",
            test_id="agent-mode-control",
            variant=@ui_widgets.ButtonVariant::Primary,
            on_click=fn() {
              server.set_access_level(@ui_mcp.McpAccessLevel::Control)
            },
          ),
        ]),
      ],
    ),
    // 2. One-Click Client MCP Configuration Export
    @ui_dsl.column(style=section_style, test_id="agent-config-section", children=[
      @ui_dsl.text(
        "Connect External AI Clients (Single-Binary `mcp` Mode)",
        size=13.0,
        weight=@ui_protocol.FontWeight::SemiBold,
      ),
      @ui_dsl.wrap(
        gap=6.0,
        cross_gap=6.0,
        children=clients.map(fn(c) {
          @ui_widgets.button(
            c.label(),
            test_id="agent-client-\{c.label()}",
            variant=@ui_widgets.ButtonVariant::Secondary,
            on_click=fn() {
              selected_client.set(c)
              copied_notice.set("")
            },
          )
        }),
      ),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.shrinkable(),
          @ui_dsl.pad(10.0),
          @ui_dsl.radius(6.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        ]),
        children=[
          @ui_dsl.text_dyn(
            fn() {
              server.export_client_config(selected_client.get(), binary_path)
            },
            size=12.0,
            test_id="agent-config-snippet",
          ),
        ],
      ),
      @ui_dsl.wrap(gap=8.0, cross_gap=6.0, align=@ui_protocol.Align::Center, children=[
        @ui_widgets.button(
          "Copy MCP Config",
          test_id="agent-copy-config",
          variant=@ui_widgets.ButtonVariant::Primary,
          on_click=fn() {
            let cfg = server.export_client_config(
              selected_client.peek(),
              binary_path,
            )
            ignore(@ui_protocol.clipboard_set_text(cfg))
            copied_notice.set(
              "Copied \{selected_client.peek().label()} config to clipboard",
            )
          },
        ),
        @ui_dsl.show(fn() { copied_notice.get().length() > 0 }, fn() {
          @ui_dsl.text_dyn(
            fn() { copied_notice.get() },
            size=12.0,
            test_id="agent-copy-status",
          )
        }),
      ]),
    ]),
    // 3. Pending Destructive Confirmations (`CONFIRM_REQUIRED`)
    @ui_dsl.column(style=section_style, test_id="agent-confirmations-section", children=[
      @ui_dsl.text_dyn(
        fn() {
          ignore(server.governance_revision())
          "Pending Approvals (\{server.pending_confirmations_list().length()})"
        },
        size=13.0,
        weight=@ui_protocol.FontWeight::SemiBold,
      ),
      @ui_dsl.for_each(
        fn() {
          ignore(server.governance_revision())
          server.pending_confirmations_list()
        },
        key=fn(item) { item.token },
        fn(item) {
          @ui_dsl.wrap(
            justify=@ui_protocol.Justify::SpaceBetween,
            align=@ui_protocol.Align::Center,
            gap=8.0,
            cross_gap=6.0,
            test_id="agent-confirm-\{item.token}",
            children=[
              @ui_dsl.column(
                style=@ui_dsl.Style::of([
                  @ui_dsl.flex_grow(1.0),
                  @ui_dsl.shrinkable(),
                ]),
                children=[
                  @ui_dsl.text("\{item.tool_name}: \{item.impact}", size=12.0),
                ],
              ),
              @ui_dsl.wrap(
                width=@ui_protocol.Size::Auto,
                gap=6.0,
                cross_gap=6.0,
                children=[
                  @ui_widgets.button(
                    "Approve",
                    test_id="agent-approve-\{item.token}",
                    variant=@ui_widgets.ButtonVariant::Primary,
                    on_click=fn() {
                      ignore(server.approve_confirmation(item.token))
                    },
                  ),
                  @ui_widgets.button(
                    "Reject",
                    test_id="agent-reject-\{item.token}",
                    variant=@ui_widgets.ButtonVariant::Danger,
                    on_click=fn() {
                      ignore(server.reject_confirmation(item.token))
                    },
                  ),
                ],
              ),
            ],
          )
        },
      ),
    ]),
    // 4. Reversible Transactions (`AgentActionJournal` Source-Filtered Undo)
    @ui_dsl.column(style=section_style, test_id="agent-journal-section", children=[
      @ui_dsl.wrap(
        justify=@ui_protocol.Justify::SpaceBetween,
        align=@ui_protocol.Align::Center,
        gap=8.0,
        cross_gap=6.0,
        children=[
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.shrinkable(),
            ]),
            children=[
              @ui_dsl.text_dyn(
                fn() {
                  ignore(server.governance_revision())
                  "Undoable AI Changes (\{server.journal().active_count()})"
                },
                size=13.0,
                weight=@ui_protocol.FontWeight::SemiBold,
              ),
            ],
          ),
          @ui_widgets.button(
            "Undo Last AI Action",
            test_id="agent-undo-last",
            variant=@ui_widgets.ButtonVariant::Secondary,
            on_click=fn() { ignore(server.undo_last_for_session()) },
          ),
        ],
      ),
      @ui_dsl.for_each(
        fn() {
          ignore(server.governance_revision())
          server.journal().entries(include_undone=false)
        },
        key=fn(e) { "journal-\{e.id}" },
        fn(entry) {
          @ui_dsl.wrap(
            justify=@ui_protocol.Justify::SpaceBetween,
            align=@ui_protocol.Align::Center,
            gap=8.0,
            cross_gap=6.0,
            test_id="agent-journal-row-\{entry.id}",
            children=[
              @ui_dsl.column(
                style=@ui_dsl.Style::of([
                  @ui_dsl.flex_grow(1.0),
                  @ui_dsl.shrinkable(),
                ]),
                children=[
                  @ui_dsl.text(
                    "[\{entry.actor_session_id}] \{entry.tool_name}: \{entry.summary}",
                    size=12.0,
                  ),
                ],
              ),
              @ui_widgets.button(
                "Undo",
                test_id="agent-undo-\{entry.id}",
                variant=@ui_widgets.ButtonVariant::Secondary,
                on_click=fn() { ignore(server.undo_journal_entry(entry.id)) },
              ),
            ],
          )
        },
      ),
    ]),
    // 5. Recent Live Activity Feed
    @ui_dsl.column(style=section_style, test_id="agent-activity-section", children=[
      @ui_dsl.text_dyn(
        fn() {
          ignore(server.governance_revision())
          "Recent Agent Activity (\{server.activity_log().length()})"
        },
        size=13.0,
        weight=@ui_protocol.FontWeight::SemiBold,
      ),
      @ui_dsl.for_each(
        fn() {
          ignore(server.governance_revision())
          let all = server.activity_log()
          if all.length() > 6 {
            all[all.length() - 6:].to_owned()
          } else {
            all
          }
        },
        key=fn(item) { "act-\{item.seq}" },
        fn(item) {
          @ui_dsl.column(
            style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.shrinkable()]),
            children=[
              @ui_dsl.text(
                "#\{item.seq} [\{item.actor_session_id}] \{item.kind} \{item.target}: \{item.summary}",
                size=11.0,
                test_id="agent-activity-\{item.seq}",
              ),
            ],
          )
        },
      ),
    ]),
  ])
}
