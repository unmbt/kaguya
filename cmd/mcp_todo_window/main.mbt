///|
priv struct TodoItem {
  id : Int32
  title : String
  done : @kaguya.Signal[Bool]
}

///|
impl Eq for TodoItem with fn equal(self, other) {
  self.id == other.id && self.title == other.title
}

///|
priv struct AppState {
  profile : @kaguya.Signal[String]
  draft : @kaguya.Signal[String]
  next_id : @kaguya.Signal[Int32]
  items : @kaguya.Signal[Array[TodoItem]]
  danger_zone_open : @kaguya.Signal[Bool]
}

///|
fn create_app_state(initial_profile : String) -> AppState {
  {
    profile: @kaguya.use_signal(initial_profile),
    draft: @kaguya.use_signal(""),
    next_id: @kaguya.use_signal(3),
    danger_zone_open: @kaguya.use_signal(false),
    items: @kaguya.use_signal([
      {
        id: 1,
        title: "试试通过 MCP Tool `add_todo` 添加任务",
        done: @kaguya.use_signal(false),
      },
      {
        id: 2,
        title: "点击窗口内按钮体验 Signal → Resource 实时推送",
        done: @kaguya.use_signal(false),
      },
    ]),
  }
}

///|
fn encode_todos_json(state : AppState) -> Json {
  let list = state.items
    .peek()
    .map(fn(item) {
      let o : Map[String, Json] = Map([])
      o["id"] = Json::number(item.id.to_double())
      o["title"] = Json::string(item.title)
      o["done"] = Json::boolean(item.done.peek())
      Json::object(o)
    })
  let root : Map[String, Json] = Map([])
  root["profile"] = Json::string(state.profile.peek())
  root["items"] = Json::array(list)
  Json::object(root)
}

///|
fn add_todo_item(state : AppState, title : String) -> Int32 {
  let id = state.next_id.peek()
  state.next_id.set(id + 1)
  let next = state.items.peek().copy()
  next.push({ id, title, done: @kaguya.use_signal(false), })
  state.items.set(next)
  id
}

///|
fn toggle_todo_item(state : AppState, target_id : Int32) -> Bool? {
  for item in state.items.peek() {
    if item.id == target_id {
      let next_done = !item.done.peek()
      item.done.set(next_done)
      return Some(next_done)
    }
  }
  None
}

///|
fn remove_todo_item(state : AppState, target_id : Int32) -> Bool {
  let cur = state.items.peek()
  let next : Array[TodoItem] = []
  let mut removed = false
  for item in cur {
    if item.id == target_id {
      removed = true
    } else {
      next.push(item)
    }
  }
  if removed {
    state.items.set(next)
  }
  removed
}

///|
fn bind_mcp_tools(mcp : @ui_mcp.Server, state : AppState) -> @kaguya.Effect {
  // Tier 1 Resource: automatically pushes `notifications/resources/updated` whenever
  // any item list, completion flag, or active profile Signal changes (Human-in-the-loop sync!).
  mcp.resource(
    "todo://list",
    name="Todo List",
    description="Current profile and todo items JSON",
    fn() { encode_todos_json(state).stringify() },
  )
  let watch_eff = mcp.watch_resource("todo://list", fn() {
    ignore(state.profile.get())
    for item in state.items.get() {
      ignore(item.done.get())
    }
  })

  // Tier 1 Business Tools (mutate Signal directly on the GUI main thread -> O(Δ) UI refresh!)
  mcp.tool(
    "list_todos",
    description="Return all todo items and the active account profile",
    fn(_args) { @ui_mcp.json_result(encode_todos_json(state)) },
  )
  mcp.tool(
    "add_todo",
    description="Add a new todo item and update the UI immediately",
    schema=@ui_mcp.obj([
      ("title", @ui_mcp.str(required=true, description="Todo title text")),
    ]),
    args => {
      let title = args.require_string("title")
      if title.length() == 0 {
        return @ui_mcp.error_result("title must not be empty")
      }
      let id = add_todo_item(state, title)
      @ui_mcp.text("Added todo #\{id}: \{title}")
    },
  )
  mcp.tool(
    "toggle_todo",
    description="Toggle completion state of a todo item by id",
    schema=@ui_mcp.obj([
      ("id", @ui_mcp.int(required=true, description="Todo numeric id")),
    ]),
    args => {
      let id = args.require_int("id")
      match toggle_todo_item(state, id) {
        Some(done) => @ui_mcp.text("Todo #\{id} done=\{done}")
        None => @ui_mcp.error_result("Todo #\{id} not found")
      }
    },
  )
  mcp.tool(
    "remove_todo",
    description="Delete a todo item by id",
    schema=@ui_mcp.obj([
      ("id", @ui_mcp.int(required=true, description="Todo numeric id")),
    ]),
    args => {
      let id = args.require_int("id")
      if remove_todo_item(state, id) {
        @ui_mcp.text("Removed todo #\{id}")
      } else {
        @ui_mcp.error_result("Todo #\{id} not found")
      }
    },
  )
  mcp.tool(
    "switch_profile",
    description="Switch active account profile and live-refresh .unmbt/kaguya/registry/",
    schema=@ui_mcp.obj([
      (
        "profile",
        @ui_mcp.str(required=true, description="e.g. work or personal"),
      ),
    ]),
    args => {
      let prof = args.require_string("profile")
      state.profile.set(prof)
      mcp.set_instance_id("acct:\{prof}")
      mcp.set_display_name("Kaguya Todo (\{prof})")
      @ui_mcp.text("Switched profile to acct:\{prof}")
    },
  )
  watch_eff
}

///|
fn mcp_todo_view(mcp : @ui_mcp.Server, state : AppState) -> @kaguya.Node {
  let remaining = @kaguya.use_memo(fn() {
    let mut left = 0
    for item in state.items.get() {
      if !item.done.get() {
        left = left + 1
      }
    }
    left
  })
  let submit_draft = fn() {
    let t = state.draft.peek()
    if t.length() > 0 {
      let _ = add_todo_item(state, t)
      state.draft.set("")
    }
  }
  let card_style = @kaguya.Style::of([
    @kaguya.gap(14.0),
    @kaguya.pad(20.0),
    @kaguya.width(@kaguya.Size::Fill),
    @kaguya.bg(@kaguya.Color::hex(0xFFFFFFU)),
    @kaguya.radius(14.0),
    @kaguya.border(1.0, @kaguya.Color::hex(0xCBD5E1U)),
  ])
  @ui_mcp.provide_mcp_server(mcp, fn() {
    @kaguya.column(
      width=@kaguya.Size::Fill,
      height=@kaguya.Size::Fill,
      padding=@kaguya.Edge::all(20.0),
      bg=@kaguya.Color::hex(0xEEF2F6U),
      children=[
        @kaguya.column(style=card_style, children=[
          @kaguya.row(
            width=@kaguya.Size::Fill,
            align=@kaguya.Align::Center,
            justify=@kaguya.Justify::SpaceBetween,
            children=[
              @kaguya.column(gap=4.0, children=[
                @kaguya.text_dyn(
                  fn() { "Kaguya MCP Todo [\{state.profile.get()}]" },
                  size=20.0,
                  weight=@kaguya.FontWeight::Bold,
                  color=@kaguya.Color::hex(0x4F46E5U),
                  test_id="mcp-todo-title",
                ),
                @kaguya.text(
                  "单二进制双角色：GUI 本体 + --mcp-stdio 代理（零 V8）",
                  size=12.0,
                  color=@kaguya.Color::hex(0x64748BU),
                ),
              ]),
              @kaguya.row(
                padding=@kaguya.Edge::symmetric(vertical=6.0, horizontal=12.0),
                bg=@kaguya.Color::hex(0xEEF2FFU),
                radius=12.0,
                children=[
                  @kaguya.text_dyn(
                    fn() {
                      "待办 \{remaining.get()} / 共 \{state.items.get().length()}"
                    },
                    size=12.0,
                    weight=@kaguya.FontWeight::SemiBold,
                    color=@kaguya.Color::hex(0x4338CAU),
                    test_id="mcp-todo-badge",
                  ),
                ],
              ),
            ],
          ),
          // Profile switcher (simulates multi-account runtime metadata refresh!)
          @kaguya.row(gap=8.0, align=@kaguya.Align::Center, children=[
            @kaguya.text(
              "账号实例：",
              size=12.0,
              color=@kaguya.Color::hex(0x475569U),
            ),
            @kaguya.button(
              "Work",
              variant=@kaguya.ButtonVariant::Secondary,
              test_id="profile-work",
              on_click=fn() {
                state.profile.set("work")
                mcp.set_instance_id("acct:work")
                mcp.set_display_name("Kaguya Todo (work)")
              },
            ),
            @kaguya.button(
              "Personal",
              variant=@kaguya.ButtonVariant::Secondary,
              test_id="profile-personal",
              on_click=fn() {
                state.profile.set("personal")
                mcp.set_instance_id("acct:personal")
                mcp.set_display_name("Kaguya Todo (personal)")
              },
            ),
            @kaguya.button(
              "高危管理面板",
              variant=@kaguya.ButtonVariant::Ghost,
              test_id="toggle-danger-zone",
              on_click=fn() {
                state.danger_zone_open.update(fn(open) { !open })
              },
            ),
          ]),
          // Scoped dynamic MCP panel: mounts `clear_all_todos` (destructive=true) ONLY while open
          // and auto-unregisters + emits `notifications/tools/list_changed` upon close!
          @kaguya.show(fn() { state.danger_zone_open.get() }, fn() {
            let _ = @ui_mcp.use_mcp_tool(
              "clear_all_todos",
              description="Permanently clear all todo items (scoped to Danger Zone panel)",
              destructive=true,
              impact="Removes every todo item in the current profile",
              fn(_args) {
                let removed = state.items.peek().length()
                state.items.set([])
                @ui_mcp.text("Cleared \{removed} todos")
              },
            )
            @kaguya.row(
              gap=10.0,
              padding=@kaguya.Edge::symmetric(vertical=8.0, horizontal=12.0),
              align=@kaguya.Align::Center,
              justify=@kaguya.Justify::SpaceBetween,
              bg=@kaguya.Color::hex(0xFEF2F2U),
              radius=10.0,
              border_width=1.0,
              border_color=@kaguya.Color::hex(0xFCA5A5U),
              test_id="danger-zone-panel",
              children=[
                @kaguya.text(
                  "高危操作已激活（已动态挂载 MCP 工具 clear_all_todos）",
                  size=12.0,
                  color=@kaguya.Color::hex(0x991B1BU),
                ),
                @kaguya.button(
                  "清空全部",
                  variant=@kaguya.ButtonVariant::Danger,
                  destructive=true,
                  test_id="todo-clear-all",
                  on_click=fn() { state.items.set([]) },
                ),
              ],
            )
          }),
          // Input row
          @kaguya.row(gap=10.0, width=@kaguya.Size::Fill, children=[
            @kaguya.text_input(
              state.draft,
              placeholder="输入新任务或由 AI Agent 调用 add_todo...",
              width=@kaguya.Size::Px(360.0),
              test_id="todo-input",
              on_submit=fn(_) { submit_draft() },
            ),
            @kaguya.button(
              "+ 添加",
              variant=@kaguya.ButtonVariant::Primary,
              test_id="todo-add",
              on_click=submit_draft,
            ),
          ]),
          // Reactive Todo items
          @kaguya.for_each(
            fn() { state.items.get() },
            key=fn(item) { item.id },
            gap=8.0,
            fn(item) {
              @kaguya.row(
                gap=10.0,
                width=@kaguya.Size::Px(468.0),
                padding=@kaguya.Edge::symmetric(vertical=8.0, horizontal=12.0),
                align=@kaguya.Align::Center,
                justify=@kaguya.Justify::SpaceBetween,
                bg=@kaguya.Color::hex(0xF8FAFCU),
                radius=10.0,
                border_width=1.0,
                border_color=@kaguya.Color::hex(0xE2E8F0U),
                children=[
                  @kaguya.row(gap=10.0, align=@kaguya.Align::Center, children=[
                    @kaguya.show(
                      fn() { item.done.get() },
                      fallback=fn() {
                        @kaguya.button(
                          "[ ]",
                          variant=@kaguya.ButtonVariant::Secondary,
                          test_id="todo-toggle-\{item.id}",
                          on_click=fn() { item.done.set(true) },
                        )
                      },
                      fn() {
                        @kaguya.button(
                          "[x]",
                          variant=@kaguya.ButtonVariant::Primary,
                          test_id="todo-toggle-\{item.id}",
                          on_click=fn() { item.done.set(false) },
                        )
                      },
                    ),
                    @kaguya.text(
                      item.title,
                      size=14.0,
                      color=@kaguya.Color::hex(0x0F172AU),
                    ),
                  ]),
                  @kaguya.button(
                    "X",
                    variant=@kaguya.ButtonVariant::Danger,
                    test_id="todo-del-\{item.id}",
                    on_click=fn() { ignore(remove_todo_item(state, item.id)) },
                  ),
                ],
              )
            },
          ),
        ]),
      ],
    )
  })
}

///|
fn main {
  let args = @env.args()
  let mut profile = "default"
  let mut display_name = ""
  let mut ui_mode = @ui_mcp.UiToolMode::Off
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--instance" && i + 1 < args.length() {
      profile = args[i + 1]
      i = i + 2
    } else if a == "--display-name" && i + 1 < args.length() {
      display_name = args[i + 1]
      i = i + 2
    } else if a == "--ui-tools" && i + 1 < args.length() {
      ui_mode = match args[i + 1] {
        "readonly" => @ui_mcp.UiToolMode::ReadOnly
        "full" => @ui_mcp.UiToolMode::Full
        _ => @ui_mcp.UiToolMode::Off
      }
      i = i + 2
    } else {
      i = i + 1
    }
  }
  let eff_display = if display_name.length() > 0 {
    display_name
  } else {
    "Kaguya Todo (\{profile})"
  }
  let mcp = @ui_mcp.Server::new(
    name="kaguya-todo",
    version="0.1.0",
    instance_id=if profile.has_prefix("acct:") {
      profile
    } else {
      "acct:\{profile}"
    },
    display_name=eff_display,
  )
  mcp.enable_ui_tools(mode=ui_mode)

  let state = create_app_state(profile)
  let _watch = bind_mcp_tools(mcp, state)

  // Single-binary dual role:
  //   - `mcp_todo_window --mcp-stdio [--instance acct:work]` -> thin stdio proxy (no window/GPU!)
  //   - `mcp_todo_window --mcp-stdio --headless`             -> in-process headless MCP server!
  if @ui_mcp_native.maybe_run_stdio_proxy(
      mcp,
      headless_app=Some(fn() { mcp_todo_view(mcp, state) }),
      headless_width=560,
      headless_height=520,
    ) {
    return
  }

  // Normal GUI launch: native GPU window + local IPC host under `.unmbt/kaguya/` + 0% idle CPU wake()!
  @ui_mcp_native.run_window_with_mcp(
    server=mcp,
    app=fn() { mcp_todo_view(mcp, state) },
    title="\{eff_display} — Kaguya Agent-Native (\{@platform_window.platform_backend_name()})",
    width=560,
    height=520,
    bg=@kaguya.Color::hex(0xEEF2F6U),
    on_ready=fn(_win, _eng, host) {
      println(
        "[kaguya-todo] GUI ready instance=\{host.instance_record().instance_id} endpoint=\{host.endpoint()}",
      )
    },
  )
}
