///|
fn dev_mcp_extract_result(ipc_resp_line : String) -> @ui_mcp.ToolResult {
  let parsed = @json.parse(ipc_resp_line) catch {
    _ => return @ui_mcp.text(ipc_resp_line)
  }
  match parsed {
    Json::Object(o) =>
      match o.get("ok") {
        Some(Json::True) =>
          match o.get("result") {
            Some(res) => @ui_mcp.json_result(res)
            None => @ui_mcp.text("OK")
          }
        _ =>
          match o.get("error") {
            Some(err_obj) =>
              { content_text: err_obj.stringify(), is_error: true, }
            None => @ui_mcp.error_result(ipc_resp_line)
          }
      }
    _ => @ui_mcp.text(ipc_resp_line)
  }
}

///|
fn dev_mcp_dispatch_ipc(
  srv : DevAutomationServer,
  host : DevHostRuntime,
  method_name : String,
  params : Map[String, Json],
  renderer_info_json : String,
  on_reload : () -> Bool,
) -> @ui_mcp.ToolResult {
  let req : Map[String, Json] = Map([])
  req["id"] = Json::number(1.0)
  req["method"] = Json::string(method_name)
  req["params"] = Json::object(params)
  let raw = srv.handle_jsonl_line(
    host,
    Json::object(req).stringify(),
    renderer_info_json~,
    on_reload~,
    check_auth=false,
  )
  dev_mcp_extract_result(raw)
}

///|
/// Build a Dev-mode `@ui_mcp.Server` backed directly by the unified `DevAutomationServer`
/// (zero duplicate protocol!), exposing all 13 full-loop Dev MCP tools:
/// `dev_get_diagnostics`, `dev_audit_layout`, `dev_trace_reactivity`, `dev_capture_strip`,
/// `dev_export_wbtest`, `dev_snapshot`, `dev_act`, `dev_state`, `dev_hmr_status`,
/// `dev_query_api`, `dev_vet_and_build`, `dev_matrix_audit`, and `dev_diff_visual`.
pub fn DevAutomationServer::handle_dev_mcp_jsonrpc(
  self : DevAutomationServer,
  host : DevHostRuntime,
  jsonrpc_line : String,
  renderer_info_json~ : String = "{}",
  on_reload~ : () -> Bool = fn() { false },
) -> String? {
  let mcp = @ui_mcp.Server::new(
    name="kaguya-dev-mcp",
    version="0.1.0",
    instance_id=self.record.instance_id,
    display_name=self.record.display_name,
  )
  mcp.tool(
    "dev_get_diagnostics",
    description="Return structured moonc compiler diagnostics, ErrorOverlay, HMR status, and ReactiveDiagnostic warnings (including UntrackedRead)",
    schema=@ui_mcp.obj([
      ("drain", @ui_mcp.bool(description="Clear buffered reactive diagnostics")),
    ]),
    fn(args) {
      let p : Map[String, Json] = Map([])
      if args.opt_bool("drain") is Some(d) {
        p["drain"] = Json::boolean(d)
      }
      dev_mcp_dispatch_ipc(
        self, host, "dev_get_diagnostics", p, renderer_info_json, on_reload,
      )
    },
  )
  mcp.tool(
    "dev_audit_layout",
    description="Audit retained NodeArena for text clipping, zero-size collapse, overlay occlusion, and WCAG AA contrast issues with component_id and instance_path",
    schema=@ui_mcp.obj([]),
    fn(_args) {
      dev_mcp_dispatch_ipc(
        self,
        host,
        "dev_audit_layout",
        Map([]),
        renderer_info_json,
        on_reload,
      )
    },
  )
  mcp.tool(
    "dev_trace_reactivity",
    description="Return recent causal frame traces (file:line Signal mutations -> effects -> layout/glyph counts) and reactive diagnostics",
    schema=@ui_mcp.obj([
      ("limit", @ui_mcp.int(description="Maximum frame entries to return")),
    ]),
    fn(args) {
      let p : Map[String, Json] = Map([])
      if args.opt_int("limit") is Some(n) {
        p["limit"] = Json::number(n.to_double())
      }
      dev_mcp_dispatch_ipc(
        self, host, "dev_trace_reactivity", p, renderer_info_json, on_reload,
      )
    },
  )
  mcp.tool(
    "dev_capture_strip",
    description="Render a deterministic horizontal animation keyframe strip PNG across virtual clock deltas",
    schema=@ui_mcp.obj([
      ("path", @ui_mcp.str(description="Optional output PNG file path")),
      ("gap", @ui_mcp.int(description="Pixel gutter between keyframes")),
    ]),
    fn(args) {
      let p : Map[String, Json] = Map([])
      if args.opt_string("path") is Some(path) {
        p["path"] = Json::string(path)
      }
      if args.opt_int("gap") is Some(g) {
        p["gap"] = Json::number(g.to_double())
      }
      if args.raw().get("deltas_ms") is Some(arr) {
        p["deltas_ms"] = arr
      }
      dev_mcp_dispatch_ipc(
        self, host, "dev_capture_strip", p, renderer_info_json, on_reload,
      )
    },
  )
  mcp.tool(
    "dev_export_wbtest",
    description="Export recorded exploratory automation steps and final semantic assertions as a MoonBit *_wbtest.mbt virtual-clock regression test",
    schema=@ui_mcp.obj([
      ("session_id", @ui_mcp.str(description="Automation session id")),
      ("test_name", @ui_mcp.str(description="Generated MoonBit test name")),
      (
        "mount_expr",
        @ui_mcp.str(description="MoonBit root component mount expression"),
      ),
    ]),
    fn(args) {
      let p : Map[String, Json] = Map([])
      if args.opt_string("session_id") is Some(s) {
        p["session_id"] = Json::string(s)
      }
      if args.opt_string("test_name") is Some(s) {
        p["test_name"] = Json::string(s)
      }
      if args.opt_string("mount_expr") is Some(s) {
        p["mount_expr"] = Json::string(s)
      }
      dev_mcp_dispatch_ipc(
        self, host, "dev_export_wbtest", p, renderer_info_json, on_reload,
      )
    },
  )
  mcp.tool(
    "dev_snapshot",
    description="Inspect compact semantic UI tree with monotonic @eN refs, 2-space hierarchy indentation, and optional scope/depth pruning",
    schema=@ui_mcp.obj([
      ("session_id", @ui_mcp.str()),
      ("interactive", @ui_mcp.bool()),
      (
        "scope",
        @ui_mcp.str(description="Optional subtree root (@eN or key=<test_id>)"),
      ),
      ("depth", @ui_mcp.int(description="Optional maximum hierarchy depth")),
    ]),
    fn(args) {
      let p : Map[String, Json] = Map([])
      if args.opt_string("session_id") is Some(s) {
        p["session_id"] = Json::string(s)
      }
      if args.opt_bool("interactive") is Some(b) {
        p["interactive"] = Json::boolean(b)
      }
      if args.opt_string("scope") is Some(sc) {
        p["scope"] = Json::string(sc)
      }
      if args.opt_int("depth") is Some(d) {
        p["depth"] = Json::number(d.to_double())
      }
      dev_mcp_dispatch_ipc(
        self, host, "snapshot", p, renderer_info_json, on_reload,
      )
    },
  )
  mcp.tool(
    "dev_act",
    description="Execute semantic action on @eN or key=<test_id> with optional settle=true Post-Settle receipt",
    schema=@ui_mcp.obj([
      ("target", @ui_mcp.str(required=true)),
      ("action", @ui_mcp.str(required=true)),
      ("value", @ui_mcp.str()),
      ("index", @ui_mcp.int()),
      ("direction", @ui_mcp.str()),
      ("query", @ui_mcp.str()),
      ("confirm_token", @ui_mcp.str()),
      ("settle", @ui_mcp.bool()),
      ("session_id", @ui_mcp.str()),
    ]),
    fn(args) {
      let p : Map[String, Json] = Map([])
      args.raw().each(fn(k, v) { p[k] = v })
      dev_mcp_dispatch_ipc(self, host, "act", p, renderer_info_json, on_reload)
    },
  )
  mcp.tool(
    "dev_state",
    description="Inspect externalized HostStateStore Signal values and reactive dependency graph",
    schema=@ui_mcp.obj([("component", @ui_mcp.str())]),
    fn(args) {
      let p : Map[String, Json] = Map([])
      if args.opt_string("component") is Some(c) {
        p["component"] = Json::string(c)
      }
      dev_mcp_dispatch_ipc(
        self, host, "state", p, renderer_info_json, on_reload,
      )
    },
  )
  mcp.tool(
    "dev_hmr_status",
    description="Query latest incremental HMR build status and swapped component IDs",
    schema=@ui_mcp.obj([]),
    fn(_args) {
      dev_mcp_dispatch_ipc(
        self,
        host,
        "hmr_status",
        Map([]),
        renderer_info_json,
        on_reload,
      )
    },
  )
  mcp.tool(
    "dev_query_api",
    description="Query exact MoonBit .mbti API signatures across Kaguya workspace packages and detect Skill/dependency version drift",
    schema=@ui_mcp.obj([
      (
        "query",
        @ui_mcp.str(description="Keyword or symbol substring to search"),
      ),
      (
        "package",
        @ui_mcp.str(
          description="Optional package filter (e.g. ui_dsl, ui_widgets)",
        ),
      ),
      (
        "workspace_root",
        @ui_mcp.str(description="Optional workspace root path"),
      ),
      (
        "limit",
        @ui_mcp.int(description="Maximum matching signatures to return"),
      ),
    ]),
    fn(args) {
      let p : Map[String, Json] = Map([])
      if args.opt_string("query") is Some(q) {
        p["query"] = Json::string(q)
      }
      if args.opt_string("package") is Some(pkg) {
        p["package"] = Json::string(pkg)
      }
      if args.opt_string("workspace_root") is Some(wr) {
        p["workspace_root"] = Json::string(wr)
      }
      if args.opt_int("limit") is Some(lim) {
        p["limit"] = Json::number(lim.to_double())
      }
      dev_mcp_dispatch_ipc(
        self, host, "dev_query_api", p, renderer_info_json, on_reload,
      )
    },
  )
  mcp.tool(
    "dev_vet_and_build",
    description="Run static kaguya vet lint rules (KGY001..KGY004) and optional incremental HMR shadow build, returning structured JSON diagnostics with fix hints",
    schema=@ui_mcp.obj([
      ("path", @ui_mcp.str(description="File or package directory path to vet")),
      ("source", @ui_mcp.str(description="Optional inline .mbt source to vet")),
      (
        "reload",
        @ui_mcp.bool(description="Whether to trigger incremental HMR reload"),
      ),
    ]),
    fn(args) {
      let p : Map[String, Json] = Map([])
      if args.opt_string("path") is Some(pt) {
        p["path"] = Json::string(pt)
      }
      if args.opt_string("source") is Some(src) {
        p["source"] = Json::string(src)
      }
      if args.opt_bool("reload") is Some(r) {
        p["reload"] = Json::boolean(r)
      }
      dev_mcp_dispatch_ipc(
        self, host, "dev_vet_and_build", p, renderer_info_json, on_reload,
      )
    },
  )
  mcp.tool(
    "dev_matrix_audit",
    description="Run non-destructive audit_layout across a matrix of viewports (800x600, 1280x800, 1440x900) x Light/Dark themes x 1.0x/2.0x DPI scales",
    schema=@ui_mcp.obj([]),
    fn(args) {
      let p : Map[String, Json] = Map([])
      args.raw().each(fn(k, v) { p[k] = v })
      dev_mcp_dispatch_ipc(
        self, host, "dev_matrix_audit", p, renderer_info_json, on_reload,
      )
    },
  )
  mcp.tool(
    "dev_diff_visual",
    description="Compare current offscreen framebuffer against a baseline RewindBuffer frame using diff_framebuffer_visual, returning changed pixel ratio, tight bounding box, and optional diff overlay PNG",
    schema=@ui_mcp.obj([
      (
        "baseline_frame",
        @ui_mcp.int(
          description="Optional RewindBuffer frame_index to compare against",
        ),
      ),
      (
        "tolerance",
        @ui_mcp.int(description="Per-channel RGBA tolerance (default 2)"),
      ),
      (
        "path",
        @ui_mcp.str(
          description="Optional output path for highlighted visual diff PNG",
        ),
      ),
    ]),
    fn(args) {
      let p : Map[String, Json] = Map([])
      if args.opt_int("baseline_frame") is Some(bf) {
        p["baseline_frame"] = Json::number(bf.to_double())
      }
      if args.opt_int("tolerance") is Some(t) {
        p["tolerance"] = Json::number(t.to_double())
      }
      if args.opt_string("path") is Some(pt) {
        p["path"] = Json::string(pt)
      }
      dev_mcp_dispatch_ipc(
        self, host, "dev_diff_visual", p, renderer_info_json, on_reload,
      )
    },
  )
  mcp.handle_jsonrpc_line(jsonrpc_line, app=Some(host.app()))
}
