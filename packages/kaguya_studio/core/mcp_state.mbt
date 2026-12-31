///|
/// Single todo task managed inside the Kaguya Studio MCP Agent Todo Lab.
#derive(Eq, Debug, ToJson, @json.FromJson)
pub(all) struct StudioTodoItem {
  id : Int32
  title : String
  done : Bool
  tag : String
}

///|
/// Reactive MCP Server + Todo Lab state shared between the Studio UI and external AI Agents.
pub struct StudioMcpState {
  server : @ui_mcp.Server
  todos : @ui_reactive.Signal[Array[StudioTodoItem]]
  next_id : @ui_reactive.Signal[Int32]
  filter : @ui_reactive.Signal[String]
  profile : @ui_reactive.Signal[String]
  agent_log : @ui_reactive.Signal[Array[String]]
}

///|
/// Append a human-readable line to the MCP Agent activity log (capped at 40 recent entries).
pub fn StudioMcpState::append_log(self : StudioMcpState, msg : String) -> Unit {
  let current = self.agent_log.peek()
  let next : Array[String] = []
  let start = if current.length() >= 40 { current.length() - 39 } else { 0 }
  for i in start..<current.length() {
    next.push(current[i])
  }
  next.push(msg)
  self.agent_log.set(next)
}

///|
/// Add a new todo item locally and notify subscribed MCP clients of `todo://list`.
pub fn StudioMcpState::add_todo_local(
  self : StudioMcpState,
  title : String,
  tag~ : String = "general",
) -> StudioTodoItem {
  let id = self.next_id.peek()
  self.next_id.set(id + 1)
  let clean_tag = if tag.trim().to_owned().is_empty() {
    "general"
  } else {
    tag.trim().to_owned()
  }
  let item : StudioTodoItem = {
    id,
    title: title.trim().to_owned(),
    done: false,
    tag: clean_tag,
  }
  let next = self.todos.peek().copy()
  next.push(item)
  self.todos.set(next)
  self.server.notify_resource_updated("todo://list")
  self.server.notify_resource_updated("studio://status")
  item
}

///|
/// Toggle the completion status of the todo matching `id`, returning the updated item if found.
pub fn StudioMcpState::toggle_todo_local(
  self : StudioMcpState,
  id : Int32,
) -> StudioTodoItem? {
  let current = self.todos.peek()
  let next : Array[StudioTodoItem] = []
  let mut updated : StudioTodoItem? = None
  for item in current {
    if item.id == id {
      let toggled : StudioTodoItem = { ..item, done: !item.done, }
      updated = Some(toggled)
      next.push(toggled)
    } else {
      next.push(item)
    }
  }
  if updated is Some(_) {
    self.todos.set(next)
    self.server.notify_resource_updated("todo://list")
    self.server.notify_resource_updated("studio://status")
  }
  updated
}

///|
/// Remove the todo matching `id`, returning the removed item if found.
pub fn StudioMcpState::remove_todo_local(
  self : StudioMcpState,
  id : Int32,
) -> StudioTodoItem? {
  let current = self.todos.peek()
  let next : Array[StudioTodoItem] = []
  let mut removed : StudioTodoItem? = None
  for item in current {
    if item.id == id {
      removed = Some(item)
    } else {
      next.push(item)
    }
  }
  if removed is Some(_) {
    self.todos.set(next)
    self.server.notify_resource_updated("todo://list")
    self.server.notify_resource_updated("studio://status")
  }
  removed
}

///|
/// Remove all completed todo items and return the count of removed items.
pub fn StudioMcpState::clear_completed_local(self : StudioMcpState) -> Int32 {
  let current = self.todos.peek()
  let next : Array[StudioTodoItem] = []
  let mut removed : Int32 = 0
  for item in current {
    if item.done {
      removed += 1
    } else {
      next.push(item)
    }
  }
  if removed > 0 {
    self.todos.set(next)
    self.server.notify_resource_updated("todo://list")
    self.server.notify_resource_updated("studio://status")
  }
  removed
}

///|
fn StudioMcpState::restore_todo_at(
  self : StudioMcpState,
  item : StudioTodoItem,
  index : Int32,
) -> Unit {
  let current = self.todos.peek()
  let next : Array[StudioTodoItem] = []
  let mut inserted = false
  for i in 0..<current.length() {
    if i == index {
      next.push(item)
      inserted = true
    }
    next.push(current[i])
  }
  if !inserted {
    next.push(item)
  }
  self.todos.set(next)
  self.server.notify_resource_updated("todo://list")
  self.server.notify_resource_updated("studio://status")
}

///|
fn filter_todos(
  items : Array[StudioTodoItem],
  filter : String,
) -> Array[StudioTodoItem] {
  if filter == "active" {
    let out : Array[StudioTodoItem] = []
    for item in items {
      if !item.done {
        out.push(item)
      }
    }
    out
  } else if filter == "done" {
    let out : Array[StudioTodoItem] = []
    for item in items {
      if item.done {
        out.push(item)
      }
    }
    out
  } else {
    items.copy()
  }
}

///|
fn todo_list_payload_json(
  state : StudioMcpState,
  filter_override : String?,
) -> @json.Json {
  let active_filter = match filter_override {
    Some(f) => f
    None => state.filter.peek()
  }
  let all_items = state.todos.peek()
  let visible = filter_todos(all_items, active_filter)
  let items_json : Array[@json.Json] = []
  for item in visible {
    items_json.push(ToJson::to_json(item))
  }
  let obj : Map[String, @json.Json] = Map([])
  obj["profile"] = @json.Json::string(state.profile.peek())
  obj["filter"] = @json.Json::string(active_filter)
  obj["total"] = ToJson::to_json(all_items.length())
  obj["visible_count"] = ToJson::to_json(visible.length())
  obj["items"] = @json.Json::array(items_json)
  @json.Json::object(obj)
}

///|
/// Initialize the Kaguya Studio MCP Server with starter todos, 8 Tier-1 business tools,
/// 2 reactive MCP resources (`todo://list`, `studio://status`), and the `triage_todos` prompt.
pub fn StudioMcpState::new(
  router : @ui_router.Router[StudioRoute],
) -> StudioMcpState {
  let starter_todos : Array[StudioTodoItem] = [
    {
      id: 1,
      title: "体验 Kaguya 120Hz 渲染线程弹簧动画",
      done: true,
      tag: "motion",
    },
    {
      id: 2,
      title: "用 MCP Agent 添加或勾选任务",
      done: false,
      tag: "mcp",
    },
    {
      id: 3,
      title: "测试 Shader DSL 实时 GPU 渲染",
      done: false,
      tag: "gpu",
    },
    {
      id: 4,
      title: "切换浅色/深色主题与主题色预设",
      done: false,
      tag: "theme",
    },
  ]
  let server = @ui_mcp.Server::new(
    name="kaguya-studio",
    version=KAGUYA_VERSION,
    display_name="Kaguya Studio",
  )
  let state : StudioMcpState = {
    server,
    todos: @ui_reactive.use_signal(starter_todos),
    next_id: @ui_reactive.use_signal(5),
    filter: @ui_reactive.use_signal("all"),
    profile: @ui_reactive.use_signal("work"),
    agent_log: @ui_reactive.use_signal([
      "[MCP] kaguya-studio v\{KAGUYA_VERSION} ready (8 tools, 2 resources, 1 prompt)",
    ]),
  }

  // 1. studio_navigate
  server.tool(
    "studio_navigate",
    description="Navigate Kaguya Studio to any route path such as /, /docs/platform-mcp, /components/button, or /labs/mcp-todo.",
    schema=@ui_mcp.obj([
      (
        "path",
        @ui_mcp.str(
          description="Target route path (e.g. /labs/mcp-todo, /docs/platform-mcp, /components/button)",
          required=true,
        ),
      ),
    ]),
    fn(args) raise @ui_mcp.ToolError {
      let path = args.require_string("path")
      let ok = router.navigate_url(path)
      let current = router.current_url()
      state.append_log("[Agent] studio_navigate(\{path}) -> \{current}")
      server.notify_resource_updated("studio://status")
      if ok {
        @ui_mcp.text("Navigated to \{current}")
      } else {
        @ui_mcp.text("Already at \{current}")
      }
    },
  )

  // 2. list_todos
  server.tool(
    "list_todos",
    description="Return the current MCP Todo Lab items, active filter, and profile as JSON.",
    schema=@ui_mcp.obj([
      (
        "filter",
        @ui_mcp.str(description="Optional filter override: all | active | done"),
      ),
    ]),
    fn(args) {
      let filter_override = args.opt_string("filter")
      @ui_mcp.json_result(todo_list_payload_json(state, filter_override))
    },
  )

  // 3. add_todo (undoable)
  server.undoable_tool(
    "add_todo",
    description="Add a new todo item to the MCP Todo Lab (undoable via AgentActionJournal).",
    schema=@ui_mcp.obj([
      ("title", @ui_mcp.str(description="Todo task title", required=true)),
      (
        "tag",
        @ui_mcp.str(description="Optional category tag (default: general)"),
      ),
    ]),
    fn(args) { "Add todo '" + args.opt_string("title").unwrap_or("") + "'" },
    fn(args) raise @ui_mcp.ToolError {
      let raw_title = args.require_string("title").trim().to_owned()
      if raw_title.is_empty() {
        raise @ui_mcp.ToolError::InvalidArgument(
          message="title cannot be empty",
        )
      }
      let tag = args.opt_string("tag").unwrap_or("mcp")
      let created = state.add_todo_local(raw_title, tag~)
      state.append_log(
        "[Agent] add_todo #\{created.id} [\{created.tag}]: \{created.title}",
      )
      (
        @ui_mcp.json_result(ToJson::to_json(created)),
        fn() {
          ignore(state.remove_todo_local(created.id))
          state.append_log("[Undo] Removed todo #\{created.id}")
        },
      )
    },
  )

  // 4. toggle_todo (undoable)
  server.undoable_tool(
    "toggle_todo",
    description="Toggle the done state of a todo item by numeric id (undoable).",
    schema=@ui_mcp.obj([
      ("id", @ui_mcp.int(description="Numeric todo item id", required=true)),
    ]),
    fn(args) { "Toggle todo #" + args.opt_int("id").unwrap_or(0).to_string() },
    fn(args) raise @ui_mcp.ToolError {
      let id = args.require_int("id")
      match state.toggle_todo_local(id) {
        Some(updated) => {
          let mark = if updated.done { "done" } else { "active" }
          state.append_log("[Agent] toggle_todo #\{id} -> \{mark}")
          (
            @ui_mcp.json_result(ToJson::to_json(updated)),
            fn() {
              ignore(state.toggle_todo_local(id))
              state.append_log("[Undo] Reverted toggle on todo #\{id}")
            },
          )
        }
        None =>
          raise @ui_mcp.ToolError::ExecutionFailed(
            message="Todo #\{id} not found",
          )
      }
    },
  )

  // 5. remove_todo (undoable)
  server.undoable_tool(
    "remove_todo",
    description="Remove a todo item by numeric id (undoable).",
    schema=@ui_mcp.obj([
      ("id", @ui_mcp.int(description="Numeric todo item id", required=true)),
    ]),
    fn(args) { "Remove todo #" + args.opt_int("id").unwrap_or(0).to_string() },
    fn(args) raise @ui_mcp.ToolError {
      let id = args.require_int("id")
      let before = state.todos.peek()
      let mut prev_idx : Int32 = before.length()
      for i in 0..<before.length() {
        if before[i].id == id {
          prev_idx = i
          break
        }
      }
      match state.remove_todo_local(id) {
        Some(removed) => {
          state.append_log("[Agent] remove_todo #\{id}: \{removed.title}")
          (
            @ui_mcp.json_result(ToJson::to_json(removed)),
            fn() {
              state.restore_todo_at(removed, prev_idx)
              state.append_log("[Undo] Restored todo #\{removed.id}")
            },
          )
        }
        None =>
          raise @ui_mcp.ToolError::ExecutionFailed(
            message="Todo #\{id} not found",
          )
      }
    },
  )

  // 6. set_todo_filter
  server.tool(
    "set_todo_filter",
    description="Set the visible todo list filter (all, active, or done).",
    schema=@ui_mcp.obj([
      (
        "filter",
        @ui_mcp.str(
          description="Filter value: all | active | done",
          required=true,
        ),
      ),
    ]),
    fn(args) raise @ui_mcp.ToolError {
      let f = args.require_string("filter")
      if f != "all" && f != "active" && f != "done" {
        raise @ui_mcp.ToolError::InvalidArgument(
          message="filter must be one of: all, active, done",
        )
      }
      state.filter.set(f)
      state.append_log("[Agent] set_todo_filter -> \{f}")
      server.notify_resource_updated("todo://list")
      server.notify_resource_updated("studio://status")
      @ui_mcp.text("Todo filter set to \{f}")
    },
  )

  // 7. switch_todo_profile
  server.tool(
    "switch_todo_profile",
    description="Switch the active MCP Todo Lab workspace profile (work or personal).",
    schema=@ui_mcp.obj([
      (
        "profile",
        @ui_mcp.str(
          description="Workspace profile: work | personal",
          required=true,
        ),
      ),
    ]),
    fn(args) raise @ui_mcp.ToolError {
      let p = args.require_string("profile")
      if p != "work" && p != "personal" {
        raise @ui_mcp.ToolError::InvalidArgument(
          message="profile must be 'work' or 'personal'",
        )
      }
      state.profile.set(p)
      state.append_log("[Agent] switch_todo_profile -> \{p}")
      server.notify_resource_updated("todo://list")
      server.notify_resource_updated("studio://status")
      @ui_mcp.text("Switched todo profile to \{p}")
    },
  )

  // 8. clear_all_todos (destructive with two-phase confirmation)
  server.tool(
    "clear_all_todos",
    description="Clear every todo item in the MCP Todo Lab (requires two-phase confirmation).",
    schema=@ui_mcp.obj([]),
    destructive=true,
    impact="Clears every todo item in the MCP Todo Lab",
    fn(_args) {
      let prev_count = state.todos.peek().length()
      state.todos.set([])
      state.append_log(
        "[Agent] clear_all_todos (removed \{prev_count} item(s))",
      )
      server.notify_resource_updated("todo://list")
      server.notify_resource_updated("studio://status")
      @ui_mcp.text("Cleared \{prev_count} todo item(s)")
    },
  )

  // Resources
  server.resource(
    "todo://list",
    name="MCP Todo List",
    description="Live JSON snapshot of MCP Todo Lab items, active filter, and workspace profile.",
    mime_type="application/json",
    fn() { todo_list_payload_json(state, None).stringify() },
  )
  server.resource(
    "studio://status",
    name="Kaguya Studio Status",
    description="Current Kaguya Studio route, version, active todo profile, and completion metrics.",
    mime_type="application/json",
    fn() {
      let cur = router.current_peek()
      let items = state.todos.peek()
      let mut done_count : Int32 = 0
      for item in items {
        if item.done {
          done_count += 1
        }
      }
      let obj : Map[String, @json.Json] = Map([])
      obj["app"] = @json.Json::string("Kaguya Studio")
      obj["version"] = @json.Json::string(KAGUYA_VERSION)
      obj["route"] = @json.Json::string(cur.to_path())
      obj["section"] = @json.Json::string(cur.section())
      obj["slug"] = @json.Json::string(cur.slug())
      obj["profile"] = @json.Json::string(state.profile.peek())
      obj["filter"] = @json.Json::string(state.filter.peek())
      obj["total_todos"] = ToJson::to_json(items.length())
      obj["done_todos"] = ToJson::to_json(done_count)
      @json.Json::object(obj).stringify()
    },
  )

  // Prompt
  server.prompt(
    "triage_todos",
    description="Review pending MCP Todo Lab tasks and recommend next steps.",
    arguments=[
      @ui_mcp.PromptArg::new(
        "focus",
        description="Optional focus area or tag (e.g. mcp, gpu, theme)",
        required=false,
      ),
    ],
    fn(args) {
      let focus = args.get("focus").unwrap_or("all")
      let pending = filter_todos(state.todos.peek(), "active")
      let buf = StringBuilder()
      buf.write_string(
        "Triage the following \{pending.length()} active Kaguya Studio todo item(s) ",
      )
      buf.write_string("under profile '\{state.profile.peek()}' ")
      buf.write_string("with focus='\{focus}':\n")
      for item in pending {
        buf.write_string("- #\{item.id} [\{item.tag}] \{item.title}\n")
      }
      [@ui_mcp.PromptMessage::user(buf.to_string())]
    },
  )

  state
}
