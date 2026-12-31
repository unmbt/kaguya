///|
fn todo_matches_filter(item : @core.StudioTodoItem, filter : String) -> Bool {
  if filter == "active" {
    !item.done
  } else if filter == "done" {
    item.done
  } else {
    true
  }
}

///|
fn todo_tag_tone_color(
  t : @ui_dsl.ThemeTokens,
  tag : String,
) -> @ui_protocol.Color {
  match tag {
    "bug" => t.danger
    "docs" => t.warning
    "mcp" | "motion" => t.success
    _ => t.accent_primary
  }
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
        "只读 (Read-Only)"
      } else {
        "Read-Only"
      }
    @ui_mcp.McpAccessLevel::Control =>
      if is_zh {
        "可控 (Control)"
      } else {
        "Control"
      }
  }
}

///|
fn build_mcp_tool_call_json(
  req_id : Int32,
  tool_name : String,
  arguments : Map[String, @json.Json],
) -> String {
  let params : Map[String, @json.Json] = Map([])
  params["name"] = @json.Json::string(tool_name)
  params["arguments"] = @json.Json::object(arguments)
  let root : Map[String, @json.Json] = Map([])
  root["jsonrpc"] = @json.Json::string("2.0")
  root["id"] = ToJson::to_json(req_id)
  root["method"] = @json.Json::string("tools/call")
  root["params"] = @json.Json::object(params)
  @json.Json::object(root).stringify()
}

///|
fn truncate_rpc_preview(raw : String) -> String {
  let chars = raw.to_array()
  if chars.length() <= 220 {
    return raw
  }
  let buf = StringBuilder()
  for i in 0..<217 {
    buf.write_char(chars[i])
  }
  buf.write_string("...")
  buf.to_string()
}

///|
fn render_todo_row(
  ctx : @core.StudioContext,
  item_id : Int32,
  item_memo : @ui_reactive.Memo[@core.StudioTodoItem],
) -> @ui_dsl.Node {
  let checked = @ui_reactive.use_signal(item_memo.peek().done)
  let _ = @ui_reactive.use_effect(fn() {
    let latest_done = item_memo.get().done
    if checked.peek() != latest_done {
      checked.set(latest_done)
    }
  })

  let check_node = @ui_widgets.checkbox(
    checked,
    test_id="mcp-todo-check-\{item_id}",
    on_change=fn(next_done) {
      if item_memo.peek().done != next_done {
        ignore(ctx.mcp.toggle_todo_local(item_id))
        let state_str = if next_done { "done" } else { "active" }
        ctx.mcp.append_log("[UI] toggle_todo #\{item_id} -> \{state_str}")
      }
    },
  )

  let title_node = lab_text_dyn(
    fn() {
      let cur = item_memo.get()
      if cur.done {
        "✓ " + cur.title
      } else {
        cur.title
      }
    },
    size=13.5,
    weight=@ui_protocol.FontWeight::Medium,
    color_fn=fn(t) {
      if item_memo.get().done {
        t.text_muted
      } else {
        t.text_primary
      }
    },
    test_id="mcp-todo-title-\{item_id}",
  )

  let tag_pill = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad_xy(8.0, 2.0),
      @ui_dsl.radius(999.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        lab_color_alpha(todo_tag_tone_color(t, item_memo.get().tag), b'\x22')
      }),
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        (
          1.0,
          lab_color_alpha(todo_tag_tone_color(t, item_memo.get().tag), b'\x55'),
        )
      }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[
      lab_text_dyn(
        fn() { item_memo.get().tag },
        size=11.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        color_fn=fn(t) { todo_tag_tone_color(t, item_memo.get().tag) },
      ),
    ],
  )

  let del_btn = @ui_widgets.button(
    "×",
    variant=@ui_widgets.ButtonVariant::Ghost,
    test_id="mcp-todo-del-\{item_id}",
    on_click=fn() {
      match ctx.mcp.remove_todo_local(item_id) {
        Some(removed) =>
          ctx.mcp.append_log(
            "[UI] remove_todo #\{removed.id}: \{removed.title}",
          )
        None => ()
      }
    },
  )

  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.pad_xy(12.0, 9.0),
      @ui_dsl.gap(10.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() {
        let t = @ui_dsl.use_theme()
        if item_memo.get().done {
          t.bg_surface_secondary
        } else {
          t.bg_canvas
        }
      }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.animate(@ui_protocol.Transition::snappy()),
    ]),
    test_id="mcp-todo-row-\{item_id}",
    children=[
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.flex_grow(1.0),
          @ui_dsl.shrinkable(),
          @ui_dsl.gap(8.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.clip_overflow(),
        ]),
        children=[
          check_node,
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.shrinkable(),
              @ui_dsl.gap(2.0),
              @ui_dsl.clip_overflow(),
            ]),
            children=[title_node],
          ),
        ],
      ),
      @ui_dsl.row(gap=8.0, flex_shrink=0.0, align=@ui_protocol.Align::Center, children=[
        tag_pill, del_btn,
      ]),
    ],
  )
}

///|
fn render_mcp_todo_lab(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let is_zh0 = ctx.is_zh_peek()
  let draft = @ui_reactive.use_signal("")
  let selected_tag = @ui_reactive.use_signal("feature")
  let rpc_seq = @ui_reactive.use_signal(1)
  let sim_sample_idx = @ui_reactive.use_signal(0)
  let last_rpc_reply = @ui_reactive.use_signal(
    "Ready — click any simulator action below or connect via `kaguya_studio --mcp-stdio`.",
  )

  let visible_todos = @ui_reactive.use_memo(fn() {
    let f = ctx.mcp.filter.get()
    let all = ctx.mcp.todos.get()
    let out : Array[@core.StudioTodoItem] = []
    for item in all {
      if todo_matches_filter(item, f) {
        out.push(item)
      }
    }
    out
  })

  let summary_counts = @ui_reactive.use_memo(fn() {
    let all = ctx.mcp.todos.get()
    let mut done : Int32 = 0
    for item in all {
      if item.done {
        done += 1
      }
    }
    (all.length(), done)
  })

  let add_draft = fn() {
    let clean = draft.peek().trim().to_owned()
    if clean.is_empty() {
      ctx.notify(
        if ctx.is_zh_peek() {
          "请先输入任务标题"
        } else {
          "Please enter a task title first"
        },
        variant=@ui_widgets.ToastVariant::Warning,
      )
      return
    }
    let tag = selected_tag.peek()
    let created = ctx.mcp.add_todo_local(clean, tag~)
    ctx.mcp.append_log(
      "[UI] add_todo #\{created.id} [\{created.tag}]: \{created.title}",
    )
    draft.set("")
    ctx.notify(
      if ctx.is_zh_peek() {
        "已添加任务 #\{created.id}"
      } else {
        "Added todo #\{created.id}"
      },
      variant=@ui_widgets.ToastVariant::Success,
    )
  }

  let invoke_mcp_tool = fn(
    tool_name : String,
    args : Map[String, @json.Json],
  ) -> Unit {
    let id = rpc_seq.peek()
    rpc_seq.set(id + 1)
    let req_line = build_mcp_tool_call_json(id, tool_name, args)
    match ctx.mcp.server.handle_jsonrpc_line(req_line) {
      Some(resp) => {
        last_rpc_reply.set(truncate_rpc_preview(resp))
        if resp.contains("\"error\"") || resp.contains("CONFIRM_REQUIRED") {
          ctx.mcp.append_log("[RPC #\{id}] \{tool_name} -> guard/error reply")
          ctx.notify(
            if ctx.is_zh_peek() {
              "MCP 拦截/提示：请查看治理面板或 JSON-RPC 响应"
            } else {
              "MCP guard response — check Governance panel or reply log"
            },
            variant=@ui_widgets.ToastVariant::Warning,
          )
        }
      }
      None => last_rpc_reply.set("(notification dispatched)")
    }
  }

  let sample_tasks : Array[(String, String)] = [
    ("审阅 Kaguya 120Hz 渲染线程动画曲线", "feature"),
    ("验证 MCP 工具二次确认与 Undo 回滚链路", "docs"),
    ("修复深色主题下低对比度次要文字", "bug"),
    ("为 Shader DSL 补充高斯毛玻璃性能基准", "feature"),
  ]

  // --- Left Pane: Live IME Todo Workspace ---
  let left_pane = @ui_widgets.card(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::all(18.0),
    gap=14.0,
    test_id="mcp-todo-workspace",
    children=[
      // Header + Profile Switcher
      @ui_dsl.wrap(
        gap=10.0,
        cross_gap=8.0,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.shrinkable(),
              @ui_dsl.gap(3.0),
            ]),
            children=[
              lab_text_dyn(
                fn() {
                  if ctx.is_zh() {
                    "实时 IME Todo 工作区"
                  } else {
                    "Live IME Todo Workspace"
                  }
                },
                size=17.0,
                weight=@ui_protocol.FontWeight::Bold,
                color_fn=fn(t) { t.text_primary },
              ),
              lab_text_dyn(
                fn() {
                  let p = ctx.mcp.profile.get()
                  if ctx.is_zh() {
                    "当前工作空间：\{p} · 实时同步 todo://list 资源"
                  } else {
                    "Profile: \{p} · Live synced with todo://list"
                  }
                },
                size=12.0,
                color_fn=fn(t) { t.text_secondary },
              ),
            ],
          ),
          @ui_widgets.segmented_control(
            ctx.mcp.profile,
            [("work", "Work"), ("personal", "Personal")],
            test_id="mcp-todo-profile",
            on_change=fn(p) {
              ctx.mcp.server.set_instance_id("acct:\{p}")
              ctx.mcp.server.set_display_name("Kaguya Studio (\{p})")
              ctx.mcp.server.notify_resource_updated("todo://list")
              ctx.mcp.server.notify_resource_updated("studio://status")
              ctx.mcp.append_log("[UI] switch_todo_profile -> \{p}")
            },
          ),
        ],
      ),
      @ui_widgets.divider(),
      // Add task input row + tag selector
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.wrap(gap=8.0, cross_gap=8.0, align=@ui_protocol.Align::Center, children=[
          @ui_dsl.row(
            flex_grow=1.0,
            flex_shrink=1.0,
            min_width=@ui_protocol.Size::Px(160.0),
            children=[
              @ui_widgets.text_input(
                draft,
                placeholder=if is_zh0 {
                  "输入新任务（支持中英文 IME / Enter 提交）..."
                } else {
                  "Add a task (IME supported / press Enter)..."
                },
                width=@ui_protocol.Size::Fill,
                test_id="mcp-todo-input",
                on_submit=fn(_) { add_draft() },
              ),
            ],
          ),
          @ui_widgets.button(
            if is_zh0 {
              "添加"
            } else {
              "Add"
            },
            variant=@ui_widgets.ButtonVariant::Primary,
            test_id="mcp-todo-add-btn",
            on_click=add_draft,
          ),
        ]),
        @ui_dsl.wrap(
          gap=10.0,
          cross_gap=8.0,
          align=@ui_protocol.Align::Center,
          justify=@ui_protocol.Justify::SpaceBetween,
          children=[
            @ui_dsl.wrap(
              width=@ui_protocol.Size::Auto,
              gap=8.0,
              cross_gap=6.0,
              align=@ui_protocol.Align::Center,
              children=[
                lab_text_dyn(
                  fn() { if ctx.is_zh() { "标签：" } else { "Tag:" } },
                  size=12.0,
                  color_fn=fn(t) { t.text_secondary },
                ),
                @ui_widgets.segmented_control(
                  selected_tag,
                  [("feature", "feature"), ("bug", "bug"), ("docs", "docs")],
                  test_id="mcp-todo-tag",
                ),
              ],
            ),
            @ui_widgets.badge(
              "IME + Enter",
              variant=@ui_widgets.BadgeVariant::Neutral,
            ),
          ],
        ),
      ]),
      @ui_widgets.divider(),
      // Filter tabs + live summary & progress
      @ui_dsl.wrap(
        gap=10.0,
        cross_gap=8.0,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_widgets.segmented_control(
            ctx.mcp.filter,
            [("all", "All"), ("active", "Active"), ("done", "Done")],
            test_id="mcp-todo-filter",
            on_change=fn(f) {
              ctx.mcp.server.notify_resource_updated("todo://list")
              ctx.mcp.server.notify_resource_updated("studio://status")
              ctx.mcp.append_log("[UI] set_todo_filter -> \{f}")
            },
          ),
          lab_text_dyn(
            fn() {
              let (total, done) = summary_counts.get()
              if ctx.is_zh() {
                "共 \{total} 项 · 已完成 \{done} 项"
              } else {
                "Total \{total} · Done \{done}"
              }
            },
            size=12.5,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_secondary },
            test_id="mcp-todo-summary",
          ),
        ],
      ),
      @ui_widgets.progress_bar(
        fn() {
          let (total, done) = summary_counts.get()
          if total <= 0 {
            (0.0 : Float)
          } else {
            Float::from_int(done) * (100.0 : Float) / Float::from_int(total)
          }
        },
        max=100.0,
        width=260.0,
        height=7.0,
        label="Todo completion progress",
        test_id="mcp-todo-progress",
      ),
      // Task List or Empty State
      @ui_dsl.show(
        fn() { !visible_todos.get().is_empty() },
        fallback=fn() {
          @ui_widgets.empty_state(
            if ctx.is_zh_peek() {
              "当前筛选下暂无任务"
            } else {
              "No tasks match this filter"
            },
            description=if ctx.is_zh_peek() {
              "在上方输入框新建任务，或点击右侧 MCP Agent 模拟器自动注入任务。"
            } else {
              "Create a task above or trigger the MCP Agent Simulator on the right."
            },
            icon_text="✓",
            action_label=if ctx.is_zh_peek() {
              "显示全部"
            } else {
              "Show All"
            },
            on_action=fn() { ctx.mcp.filter.set("all") },
            test_id="mcp-todo-empty",
          )
        },
        fn() {
          let list_node = @ui_dsl.for_each_reactive(
            fn() { visible_todos.get() },
            key=fn(item) { item.id },
            gap=8.0,
            test_id="mcp-todo-list",
            fn(item_id, item_memo) { render_todo_row(ctx, item_id, item_memo) },
          )
          @ui_protocol.emit_set_layout(list_node.id(), {
            ..@ui_protocol.LayoutStyle::empty(),
            width: Some(@ui_protocol.Size::Fill),
            align: Some(@ui_protocol.Align::Stretch),
          })
          list_node
        },
      ),
      @ui_widgets.divider(),
      // Footer actions
      @ui_dsl.wrap(
        gap=10.0,
        cross_gap=8.0,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_widgets.button(
            if is_zh0 {
              "清除已完成"
            } else {
              "Clear Completed"
            },
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="mcp-todo-clear-done",
            on_click=fn() {
              let removed = ctx.mcp.clear_completed_local()
              ctx.mcp.append_log(
                "[UI] clear_completed (removed \{removed} item(s))",
              )
              ctx.notify(
                if ctx.is_zh_peek() {
                  "已清除 \{removed} 项已完成任务"
                } else {
                  "Cleared \{removed} completed item(s)"
                },
                variant=@ui_widgets.ToastVariant::Info,
              )
            },
          ),
          @ui_widgets.button(
            if is_zh0 {
              "清空全部"
            } else {
              "Clear All"
            },
            variant=@ui_widgets.ButtonVariant::Danger,
            destructive=true,
            test_id="mcp-todo-clear-all",
            on_click=fn() {
              let count = ctx.mcp.todos.peek().length()
              ctx.mcp.todos.set([])
              ctx.mcp.server.notify_resource_updated("todo://list")
              ctx.mcp.server.notify_resource_updated("studio://status")
              ctx.mcp.append_log(
                "[UI] clear_all_todos (removed \{count} item(s))",
              )
              ctx.notify(
                if ctx.is_zh_peek() {
                  "已清空全部 \{count} 项任务"
                } else {
                  "Cleared all \{count} item(s)"
                },
                variant=@ui_widgets.ToastVariant::Warning,
              )
            },
          ),
        ],
      ),
    ],
  )

  // --- Right Pane: AI Agent MCP Control & Governance Center ---
  let simulator_card = @ui_widgets.card(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::all(18.0),
    gap=12.0,
    test_id="mcp-agent-simulator",
    children=[
      @ui_dsl.wrap(
        gap=8.0,
        cross_gap=6.0,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.shrinkable(),
              @ui_dsl.gap(3.0),
            ]),
            children=[
              lab_text_dyn(
                fn() {
                  if ctx.is_zh() {
                    "内置 MCP Agent 模拟器 (JSON-RPC 2.0)"
                  } else {
                    "In-App MCP Agent Simulator (JSON-RPC 2.0)"
                  }
                },
                size=16.0,
                weight=@ui_protocol.FontWeight::Bold,
                color_fn=fn(t) { t.text_primary },
              ),
              lab_text_dyn(
                fn() {
                  ignore(ctx.mcp.server.governance_revision())
                  let mode_s = mcp_access_label(
                    ctx.mcp.server.access_level(),
                    ctx.is_zh(),
                  )
                  if ctx.is_zh() {
                    "通过 server.handle_jsonrpc_line 真实调用 · 权限：\{mode_s}"
                  } else {
                    "Live server.handle_jsonrpc_line dispatch · Access: \{mode_s}"
                  }
                },
                size=12.0,
                color_fn=fn(t) { t.text_secondary },
              ),
            ],
          ),
          @ui_widgets.badge(
            "Tier-1 MCP",
            variant=@ui_widgets.BadgeVariant::Accent,
          ),
        ],
      ),
      @ui_dsl.wrap(gap=8.0, cross_gap=8.0, children=[
        @ui_widgets.button(
          if is_zh0 {
            "Agent: 添加任务"
          } else {
            "Agent: Add Todo"
          },
          variant=@ui_widgets.ButtonVariant::Primary,
          test_id="mcp-sim-add",
          on_click=fn() {
            let idx = sim_sample_idx.peek() % sample_tasks.length()
            sim_sample_idx.set(idx + 1)
            let (title, tag) = sample_tasks[idx]
            let args : Map[String, @json.Json] = Map([])
            args["title"] = @json.Json::string(title)
            args["tag"] = @json.Json::string(tag)
            invoke_mcp_tool("add_todo", args)
          },
        ),
        @ui_widgets.button(
          if is_zh0 {
            "Agent: 勾选首项"
          } else {
            "Agent: Toggle First"
          },
          variant=@ui_widgets.ButtonVariant::Secondary,
          test_id="mcp-sim-toggle",
          on_click=fn() {
            let items = ctx.mcp.todos.peek()
            let target_id : Int32 = if items.length() > 0 {
              items[0].id
            } else {
              1
            }
            let args : Map[String, @json.Json] = Map([])
            args["id"] = ToJson::to_json(target_id)
            invoke_mcp_tool("toggle_todo", args)
          },
        ),
        @ui_widgets.button(
          if is_zh0 {
            "Agent: 切换筛选(已完成)"
          } else {
            "Agent: Filter (Done)"
          },
          variant=@ui_widgets.ButtonVariant::Secondary,
          test_id="mcp-sim-filter",
          on_click=fn() {
            let args : Map[String, @json.Json] = Map([])
            args["filter"] = @json.Json::string("done")
            invoke_mcp_tool("set_todo_filter", args)
          },
        ),
        @ui_widgets.button(
          if is_zh0 {
            "Agent: 撤销上步 (Undo)"
          } else {
            "Agent: Undo Last"
          },
          variant=@ui_widgets.ButtonVariant::Ghost,
          test_id="mcp-sim-undo",
          on_click=fn() {
            let args : Map[String, @json.Json] = Map([])
            invoke_mcp_tool("mcp_undo_last", args)
          },
        ),
        @ui_widgets.button(
          if is_zh0 {
            "Agent: 触发危险清空确认"
          } else {
            "Agent: Request Clear Confirm"
          },
          variant=@ui_widgets.ButtonVariant::Danger,
          test_id="mcp-sim-confirm-clear",
          on_click=fn() {
            let args : Map[String, @json.Json] = Map([])
            invoke_mcp_tool("clear_all_todos", args)
          },
        ),
      ]),
      @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.shrinkable(),
          @ui_dsl.pad_xy(10.0, 8.0),
          @ui_dsl.gap(4.0),
          @ui_dsl.clip_overflow(),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id="mcp-sim-rpc-reply",
        children=[
          lab_text_dyn(
            fn() {
              if ctx.is_zh() {
                "最近一次 JSON-RPC 2.0 响应："
              } else {
                "Latest JSON-RPC 2.0 Response:"
              }
            },
            size=11.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_muted },
          ),
          lab_text_dyn(fn() { last_rpc_reply.get() }, size=11.5, color_fn=fn(
            t,
          ) {
            t.text_primary
          }),
        ],
      ),
    ],
  )

  // Live Agent Activity Log Card
  let log_lines_memo = @ui_reactive.use_memo(fn() {
    let raw = ctx.mcp.agent_log.get()
    let buf = StringBuilder()
    let total = raw.length()
    let start = if total > 12 { total - 12 } else { 0 }
    for i in start..<total {
      if i > start {
        buf.write_char('\n')
      }
      buf.write_string("#\{i + 1}  ")
      buf.write_string(raw[i])
    }
    buf.to_string()
  })

  let activity_log_card = @ui_widgets.card(
    width=@ui_protocol.Size::Fill,
    padding=@ui_protocol.Edge::all(16.0),
    gap=10.0,
    test_id="mcp-agent-log-card",
    children=[
      @ui_dsl.wrap(
        gap=8.0,
        cross_gap=6.0,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          lab_text_dyn(
            fn() {
              if ctx.is_zh() {
                "实时 Agent 操作日志"
              } else {
                "Live Agent Activity Log"
              }
            },
            size=15.0,
            weight=@ui_protocol.FontWeight::SemiBold,
            color_fn=fn(t) { t.text_primary },
          ),
          lab_text_dyn(
            fn() {
              let n = ctx.mcp.agent_log.get().length()
              if ctx.is_zh() {
                "共 \{n} 条记录"
              } else {
                "\{n} entries"
              }
            },
            size=11.5,
            color_fn=fn(t) { t.text_muted },
          ),
        ],
      ),
      @ui_dsl.scroll_container(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(148.0),
          @ui_dsl.pad(10.0),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
          @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id="mcp-agent-log-scroll",
        children=[
          lab_text_dyn(
            fn() { log_lines_memo.get() },
            size=12.0,
            color_fn=fn(t) { t.text_secondary },
            test_id="mcp-agent-log-text",
          ),
        ],
      ),
    ],
  )

  let governance_panel = @ui_mcp_widgets.agent_settings_panel(
    ctx.mcp.server,
    binary_path="kaguya_studio",
    test_id="lab-mcp-settings",
  )

  let right_pane = @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    gap=14.0,
    test_id="mcp-agent-governance-pane",
    children=[simulator_card, activity_log_card, governance_panel],
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=if is_zh0 {
          "MCP Agent Todo 演练场"
        } else {
          "MCP Agent Todo Lab"
        },
        subtitle=if is_zh0 {
          "直接绑定 StudioMcpState：支持外部 AI 客户端（kaguya_studio --mcp-stdio）与内置 JSON-RPC 2.0 模拟器实时操控、源过滤撤销及破坏性操作二次确认。"
        } else {
          "Directly bound to StudioMcpState: live control via external AI clients (`kaguya_studio --mcp-stdio`) or the in-app JSON-RPC 2.0 simulator with undo journal and confirmation guards."
        },
        badge="MCP",
        test_id="mcp-todo-header",
      ),
      @chrome.doc_callout(
        title=if is_zh0 {
          "单二进制双角色：GUI 本体 + MCP Server"
        } else {
          "Single-Binary Dual Role: Native GUI + MCP Server"
        },
        body=if is_zh0 {
          "点击右侧「Agent: 添加任务 / 勾选首项 / 撤销上步」即可在当前窗口内验证真实 JSON-RPC 2.0 工具执行；也可以切换 Read-Only / Paused 观察权限拦截效果。"
        } else {
          "Trigger any simulator button on the right to execute real JSON-RPC 2.0 `tools/call` requests, or toggle Paused / Read-Only mode in the Governance panel below."
        },
        variant=@ui_widgets.AlertVariant::Info,
      ),
      @chrome.demo_grid([left_pane, right_pane]),
    ],
    test_id="lab-mcp-todo-page",
  )

  let toc : Array[(String, String)] = if is_zh0 {
    [
      ("workspace", "IME Todo 工作区"),
      ("simulator", "MCP Agent 模拟器"),
      ("activity", "实时操作日志"),
      ("governance", "AI 权限与配置导出"),
    ]
  } else {
    [
      ("workspace", "IME Todo Workspace"),
      ("simulator", "MCP Agent Simulator"),
      ("activity", "Live Activity Log"),
      ("governance", "Governance & Export"),
    ]
  }

  (page, toc)
}
