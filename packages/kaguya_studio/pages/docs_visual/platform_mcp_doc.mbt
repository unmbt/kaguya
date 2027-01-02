///|
fn capability_badge_item(
  label : String,
  supported : Bool,
  is_zh : Bool,
) -> @ui_dsl.Node {
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad_xy(10.0, 6.0),
      @ui_dsl.gap(8.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[
      vdoc_text(label, size=12.0, weight=@ui_protocol.FontWeight::Medium, color_fn=fn(
        t,
      ) {
        t.text_primary
      }),
      @ui_widgets.badge(
        if supported {
          if is_zh {
            "已启用"
          } else {
            "Ready"
          }
        } else if is_zh {
          "降级/模拟"
        } else {
          "Fallback"
        },
        variant=if supported {
          @ui_widgets.BadgeVariant::Success
        } else {
          @ui_widgets.BadgeVariant::Neutral
        },
      ),
    ],
  )
}

///|
fn platform_shell_demo(ctx : @core.StudioContext, is_zh : Bool) -> @ui_dsl.Node {
  let caps = @platform_shell.shell_capabilities()
  let last_open_status = @ui_reactive.use_signal("")
  let code =
    #|let caps = @platform_shell.shell_capabilities()
    #|let ok = @platform_shell.open_external_url("https://github.com/unmbt/kaguya")
    #|let _ = @platform_shell.send_notification(
    #|  @platform_shell.Notification::new("Kaguya", "Build complete"),
    #|)
  @chrome.demo_card(
    ctx,
    title=if is_zh {
      "Platform Shell 能力探测与外链打开"
    } else {
      "Platform Shell Capabilities & External URL Demo"
    },
    description=if is_zh {
      "实时读取 @platform_shell.shell_capabilities() 展示当前宿主的桌面壳层能力，并可通过 open_external_url 调起系统浏览器。"
    } else {
      "Inspects live @platform_shell.shell_capabilities() reported by the active host backend and triggers @platform_shell.open_external_url."
    },
    code~,
    test_id="doc-platform-shell",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            vdoc_text(
              if is_zh {
                "当前 Shell 后端："
              } else {
                "Active Shell Backend:"
              },
              size=12.5,
              weight=@ui_protocol.FontWeight::SemiBold,
              color_fn=fn(t) { t.text_secondary },
            ),
            @ui_widgets.badge(
              caps.backend_name,
              variant=@ui_widgets.BadgeVariant::Accent,
              test_id="doc-shell-backend-badge",
            ),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            capability_badge_item(
              if is_zh {
                "应用/右键菜单"
              } else {
                "Menus"
              },
              caps.menus,
              is_zh,
            ),
            capability_badge_item(
              if is_zh {
                "系统托盘"
              } else {
                "System Tray"
              },
              caps.tray,
              is_zh,
            ),
            capability_badge_item(
              if is_zh {
                "原生文件对话框"
              } else {
                "File Dialogs"
              },
              caps.file_dialogs,
              is_zh,
            ),
            capability_badge_item(
              if is_zh {
                "系统通知"
              } else {
                "Notifications"
              },
              caps.notifications,
              is_zh,
            ),
            capability_badge_item(
              if is_zh {
                "全局快捷键"
              } else {
                "Global Hotkeys"
              },
              caps.global_hotkeys,
              is_zh,
            ),
            capability_badge_item(
              if is_zh {
                "外部浏览器链接"
              } else {
                "Open URL"
              },
              caps.open_url,
              is_zh,
            ),
          ],
        ),
        @ui_dsl.row(
          gap=10.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.button(
              if is_zh {
                "在浏览器打开 GitHub (\{@core.KAGUYA_REPO_LABEL})"
              } else {
                "Open GitHub (\{@core.KAGUYA_REPO_LABEL})"
              },
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="doc-shell-open-github",
              on_click=fn() {
                let ok = @platform_shell.open_external_url(
                  @core.KAGUYA_GITHUB_URL,
                )
                let msg = if ok {
                  if is_zh {
                    "已请求系统打开 \{@core.KAGUYA_GITHUB_URL}"
                  } else {
                    "Opened \{@core.KAGUYA_GITHUB_URL} via platform_shell"
                  }
                } else if is_zh {
                  "当前无桌面 Shell 后端（Headless 模式安全降级）"
                } else {
                  "No desktop shell backend active (safe Headless fallback)"
                }
                last_open_status.set(msg)
                ctx.notify(
                  msg,
                  variant=if ok {
                    @ui_widgets.ToastVariant::Success
                  } else {
                    @ui_widgets.ToastVariant::Info
                  },
                )
              },
            ),
            vdoc_text_dyn(
              fn() { last_open_status.get() },
              size=12.0,
              color_fn=fn(t) { t.text_muted },
              test_id="doc-shell-open-status",
            ),
          ],
        ),
      ])
    },
  )
}

///|
fn mcp_access_label(level : @ui_mcp.McpAccessLevel, is_zh : Bool) -> String {
  match level {
    @ui_mcp.McpAccessLevel::Paused =>
      if is_zh {
        "已暂停 (Paused)"
      } else {
        "Paused"
      }
    @ui_mcp.McpAccessLevel::ReadOnly =>
      if is_zh {
        "只读观测 (ReadOnly)"
      } else {
        "ReadOnly"
      }
    @ui_mcp.McpAccessLevel::Control =>
      if is_zh {
        "完整控制 (Control)"
      } else {
        "Control"
      }
  }
}

///|
fn mcp_ui_mode_label(mode : @ui_mcp.UiToolMode) -> String {
  match mode {
    @ui_mcp.UiToolMode::Off => "Off"
    @ui_mcp.UiToolMode::ReadOnly => "ReadOnly"
    @ui_mcp.UiToolMode::Full => "Full"
  }
}

///|
fn embedded_mcp_governance_demo(
  ctx : @core.StudioContext,
  is_zh : Bool,
) -> @ui_dsl.Node {
  let server_title = "\{ctx.mcp.server.name()} v\{ctx.mcp.server.version()}"
  let code =
    #|// Embed ready-made MCP governance & client config widget:
    #|@ui_mcp_widgets.agent_settings_panel(
    #|  ctx.mcp.server,
    #|  test_id="doc-mcp-settings",
    #|)
    #|// Launch the same compiled native binary as a stdio MCP server:
    #|// ./my_app --mcp-stdio
  @chrome.demo_card(
    ctx,
    title=if is_zh {
      "嵌入式实时 MCP 治理面板与快速演练"
    } else {
      "Embedded Live MCP Governance & Quick Control"
    },
    description=if is_zh {
      "直接挂载 @ui_mcp_widgets.agent_settings_panel 实时管理当前 Studio 内建 MCP Server 的权限档位、撤销日志与客户端配置导出。"
    } else {
      "Embeds @ui_mcp_widgets.agent_settings_panel live against this Studio's built-in MCP Server for access governance, undo journal, and client config export."
    },
    code~,
    test_id="doc-platform-mcp",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          children=[
            @ui_dsl.for_each(
              fn() { [ctx.mcp.server.governance_revision()] },
              key=fn(rev) { "mcp-gov-badges-\{rev}" },
              fn(_) {
                let access_text = mcp_access_label(
                  ctx.mcp.server.access_level(),
                  is_zh,
                )
                let ui_mode_text = mcp_ui_mode_label(
                  ctx.mcp.server.ui_tool_mode(),
                )
                @ui_dsl.row(
                  gap=8.0,
                  flex_wrap=@ui_protocol.FlexWrap::Wrap,
                  align=@ui_protocol.Align::Center,
                  children=[
                    @ui_widgets.badge(
                      server_title,
                      variant=@ui_widgets.BadgeVariant::Accent,
                    ),
                    @ui_widgets.badge(
                      access_text,
                      variant=@ui_widgets.BadgeVariant::Success,
                      test_id="doc-mcp-access-badge",
                    ),
                    @ui_widgets.badge(
                      "UI Tools: \{ui_mode_text}",
                      variant=@ui_widgets.BadgeVariant::Neutral,
                      test_id="doc-mcp-uimode-badge",
                    ),
                  ],
                )
              },
            ),
            @ui_widgets.button(
              if is_zh {
                "打开 MCP Todo 演练场 ->"
              } else {
                "Open MCP Todo Lab ->"
              },
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="doc-mcp-jump-lab",
              on_click=fn() { ctx.navigate(@core.StudioRoute::Lab("mcp-todo")) },
            ),
          ],
        ),
        @ui_mcp_widgets.agent_settings_panel(
          ctx.mcp.server,
          test_id="doc-mcp-settings",
        ),
      ])
    },
  )
}

///|
fn render_platform_mcp_doc_body(
  ctx : @core.StudioContext,
  is_zh : Bool,
) -> @ui_dsl.Node {
  let mcp_tool_code =
    #|// Component-scoped undoable Tier-1 MCP tool (auto-unregisters on unmount!)
    #|let _ = @ui_mcp.use_mcp_undoable_tool(
    #|  "add_todo",
    #|  description="Add a new todo item",
    #|  schema=@ui_mcp.obj([("title", @ui_mcp.str(required=true))]),
    #|  fn(args) { "Add todo: \{args.opt_string(\"title\").unwrap_or(\"\")}" },
    #|  fn(args) {
    #|    let title = args.require_string("title")
    #|    let item = state.add_todo(title)
    #|    (@ui_mcp.text("Added #\{item.id}"), fn() { ignore(state.remove(item.id)) })
    #|  },
    #|)
    #|
    #|// Destructive tool requiring human-in-the-loop confirmation token
    #|let _ = @ui_mcp.use_mcp_tool(
    #|  "clear_completed",
    #|  destructive=true,
    #|  impact="Permanently deletes all completed items",
    #|  fn(_) { @ui_mcp.text("Cleared") },
    #|)
  @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=if is_zh {
          "桌面壳层、Headless 审计与 AI-Native MCP"
        } else {
          "Platform Shell, Headless Audit & AI-Native MCP"
        },
        subtitle=if is_zh {
          "无边框窗口与 Mica/Acrylic 材质、系统托盘/对话框、HeadlessApp 自动化审计，以及单二进制 --mcp-stdio 业务工具协议。"
        } else {
          "Frameless Mica/Acrylic windows, native trays/dialogs, deterministic HeadlessApp auditing, and single-binary --mcp-stdio AI governance."
        },
        badge="MCP",
        test_id="doc-platform-mcp-header",
      ),
      @chrome.doc_h2(
        if is_zh {
          "原生桌面窗口与系统壳层"
        } else {
          "Native Windowing & Desktop Shell"
        },
      ),
      @chrome.doc_p(
        if is_zh {
          "platform_window 提供无边框自定义标题栏（window_drag_region + window_control）、Windows Mica/Acrylic 与 macOS Vibrancy 材质以及 HiDPI WindowMetrics；platform_shell 则以纯接口抽象系统菜单、托盘、原生文件对话框、桌面通知、全局快捷键、open_external_url 与签名更新校验，并可在测试中一键替换为 MockShellBackend。"
        } else {
          "platform_window provides frameless custom titlebars (window_drag_region + window_control), Windows Mica/Acrylic, macOS vibrancy, and HiDPI WindowMetrics. platform_shell abstracts native menus, system tray, file dialogs, OS notifications, global hotkeys, open_external_url, and SignedUpdater behind a mockable backend."
        },
      ),
      @chrome.doc_kv_list([
        (
          "platform_window",
          if is_zh {
            "无边框标题栏拖拽区、系统窗口控制按钮、Mica/Acrylic 透明材质与动态 DPI 缩放"
          } else {
            "Frameless drag regions, native window control hit-testing, Mica/Acrylic backdrops, and HiDPI metrics"
          },
        ),
        (
          "platform_shell",
          if is_zh {
            "应用/右键菜单、托盘图标、文件选择/保存对话框、系统通知、全局快捷键与外部链接"
          } else {
            "App/context menus, system tray, open/save file dialogs, notifications, global hotkeys, and external URLs"
          },
        ),
        (
          "HeadlessApp + audit_layout",
          if is_zh {
            "零窗口确定性排版与交互引擎，自动检测 TextClipped、ZeroSizeCollapse、OverlayOcclusion 与 LowContrast"
          } else {
            "Deterministic windowless engine auditing TextClipped, ZeroSizeCollapse, OverlayOcclusion, and LowContrast"
          },
        ),
        (
          "ui_mcp（AI-Native MCP）",
          if is_zh {
            "Tier-1 业务工具与资源、AgentActionJournal 可撤销事务批处理、破坏性操作确认令牌，以及单二进制 --mcp-stdio 入口"
          } else {
            "Tier-1 domain tools/resources, AgentActionJournal undoable batches, destructive confirmation tokens, and single-binary --mcp-stdio"
          },
        ),
      ]),
      @chrome.doc_h2(if is_zh { "交互演示" } else { "Interactive Demos" }),
      platform_shell_demo(ctx, is_zh),
      embedded_mcp_governance_demo(ctx, is_zh),
      @chrome.doc_h2(
        if is_zh {
          "声明式组件作用域 MCP 工具"
        } else {
          "Component-Scoped MCP Tool Registration"
        },
      ),
      @chrome.doc_callout(
        title=if is_zh {
          "AI 安全治理三原则"
        } else {
          "Three Pillars of Safe AI-Native GUI Control"
        },
        body=if is_zh {
          "1）默认提供 Paused / ReadOnly / Control 三级访问开关；2）变更类工具通过 use_mcp_undoable_tool 写入 AgentActionJournal 支持一键回滚；3）不可逆操作标记 destructive=true 必须经过人类二次确认。"
        } else {
          "1) Paused / ReadOnly / Control runtime kill-switch; 2) Mutating actions recorded in AgentActionJournal via use_mcp_undoable_tool for one-click rollback; 3) Irreversible actions marked destructive=true require explicit human approval."
        },
        variant=@ui_widgets.AlertVariant::Info,
      ),
      @chrome.doc_code_block(
        ctx,
        mcp_tool_code,
        title=if is_zh {
          "use_mcp_undoable_tool 与破坏性确认"
        } else {
          "use_mcp_undoable_tool & Destructive Guard"
        },
      ),
      @chrome.doc_h2(
        if is_zh {
          "核心 API 参考"
        } else {
          "Platform & MCP API Reference"
        },
      ),
      @chrome.api_table(
        ctx,
        title=if is_zh {
          "platform_shell 与 ui_mcp 关键入口"
        } else {
          "platform_shell & ui_mcp Entry Points"
        },
        [
          (
            "shell_capabilities()",
            "() -> ShellCapabilities",
            "Host dependent",
            if is_zh {
              "查询当前宿主支持的桌面壳层能力集合（菜单、托盘、对话框、外链等）"
            } else {
              "Queries desktop shell capabilities supported by the active backend"
            },
          ),
          (
            "open_external_url(url)",
            "String -> Bool",
            "false in Headless",
            if is_zh {
              "使用操作系统默认浏览器安全打开外部 HTTPS 链接"
            } else {
              "Opens an external URL in the user's default OS browser"
            },
          ),
          (
            "use_mcp_tool(...)",
            "name, schema, destructive, handler",
            "Scoped",
            if is_zh {
              "在当前组件作用域注册 Tier-1 业务 MCP 工具，组件卸载时自动注销"
            } else {
              "Registers a Tier-1 MCP tool bound to component scope with automatic cleanup"
            },
          ),
          (
            "use_mcp_undoable_tool(...)",
            "summary_fn, execute_fn -> (res, undo)",
            "Journaled",
            if is_zh {
              "注册支持 AgentActionJournal 批处理与一键撤销的业务工具"
            } else {
              "Registers a mutating MCP tool with automatic AgentActionJournal undo closure"
            },
          ),
          (
            "agent_settings_panel(server)",
            "@ui_mcp.Server -> Node",
            "Ready-made UI",
            if is_zh {
              "开箱即用的权限开关、撤销日志、待确认审批与客户端配置导出面板"
            } else {
              "Turnkey governance panel for access levels, undo journal, approvals, and client config export"
            },
          ),
        ],
      ),
    ],
    test_id="doc-platform-mcp-page",
  )
}

///|
fn render_platform_mcp_doc(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let is_zh = ctx.is_zh_peek()
  let toc = if is_zh {
    [
      ("shell", "桌面窗口与壳层"),
      ("shell-demo", "Shell 能力与外链演示"),
      ("mcp-demo", "实时 MCP 治理面板"),
      ("tools", "声明式 MCP 工具"),
      ("api", "API 参考"),
    ]
  } else {
    [
      ("shell", "Windowing & Desktop Shell"),
      ("shell-demo", "Shell Capabilities Demo"),
      ("mcp-demo", "Live MCP Governance"),
      ("tools", "Scoped MCP Tools"),
      ("api", "API Reference"),
    ]
  }
  (vdoc_bilingual_page(ctx, render_platform_mcp_doc_body), toc)
}
