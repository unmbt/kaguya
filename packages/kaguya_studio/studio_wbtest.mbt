///|
fn mount_studio_headless(
  width~ : Int32 = 1280,
  height~ : Int32 = 800,
  initial_route~ : @core.StudioRoute = @core.StudioRoute::Home,
  initial_pref~ : @ui_dsl.ThemePreference = @ui_dsl.ThemePreference::System,
  system_dark~ : Bool = true,
  skip_splash~ : Bool = true,
  settle_frames~ : Int32 = 120,
) -> (@engine_core.HeadlessApp, @core.StudioContext, @ui_reactive.ReactiveScope) {
  let app = @engine_core.HeadlessApp::new(width~, height~)
  @ui_reactive.set_diagnostics_enabled(true)
  @ui_protocol.reset_bridge()
  @ui_dsl.reset_dsl_mounts()
  @ui_protocol.clear_batch_sink()
  @ui_protocol.set_direct_sink(fn(cmd) { app.apply_command(cmd) })
  let ctx_ref : Ref[@core.StudioContext?] = Ref(None)
  let (_, scope) = @ui_reactive.with_scope(fn() {
    let (node, ctx) = studio_app(
      initial_route~,
      initial_pref~,
      system_dark~,
      skip_splash~,
    )
    ctx_ref.val = Some(ctx)
    node
  })
  app.advance()
  if settle_frames > 0 {
    let _ = app.settle(max_frames=settle_frames, step_ms=16.0)
  }
  (app, ctx_ref.val.unwrap(), scope)
}

///|
fn teardown_studio_headless(scope : @ui_reactive.ReactiveScope) -> Unit {
  scope.dispose()
  @ui_protocol.clear_direct_sink()
  @ui_protocol.set_frame_step_hook(None)
}

///|
test "fullscreen splash auto-dismisses smoothly after virtual clock advance" {
  let (app, ctx, scope) = mount_studio_headless(
    skip_splash=false,
    settle_frames=0,
  )
  assert_true(!ctx.splash_done.peek())
  assert_true(app.query_rect("studio-splash") is Some(_))
  // Advance past 1450ms auto-dismiss + 450ms exit transition
  for _ in 0..<140 {
    app.advance(ms=16.0)
  }
  assert_true(ctx.splash_done.peek())
  assert_true(app.query_rect("home-page") is Some(_))
  teardown_studio_headless(scope)
}

///|
test "header navigation, theme cycle, locale switch, and github external url" {
  let mock_shell = @platform_shell.MockShellBackend::new()
  mock_shell.install()
  let (app, ctx, scope) = mount_studio_headless(skip_splash=true)
  assert_eq(ctx.router.current_peek(), @core.StudioRoute::Home)
  assert_true(ctx.is_zh_peek())
  assert_true(ctx.is_dark())

  // Switch locale to en-US and back
  app.click_by_id("header-lang-btn")
  let _ = app.settle(max_frames=30, step_ms=16.0)
  assert_true(!ctx.is_zh_peek())
  app.click_by_id("header-lang-btn")
  let _ = app.settle(max_frames=30, step_ms=16.0)
  assert_true(ctx.is_zh_peek())

  // Cycle theme System(dark) -> Light -> Dark
  app.click_by_id("header-theme-btn")
  let _ = app.settle(max_frames=30, step_ms=16.0)
  assert_true(!ctx.is_dark())
  app.click_by_id("header-theme-btn")
  let _ = app.settle(max_frames=30, step_ms=16.0)
  assert_true(ctx.is_dark())

  // Click GitHub -> opens https://github.com/unmbt/kaguya via platform_shell
  app.click_by_id("header-github-btn")
  assert_eq(mock_shell.opened_urls.length(), 1)
  assert_eq(mock_shell.opened_urls[0], @core.KAGUYA_GITHUB_URL)

  // Navigate to Docs -> Components -> Labs
  app.click_by_id("nav-docs")
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_eq(ctx.router.current_peek(), @core.StudioRoute::Doc("introduction"))

  app.click_by_id("nav-components")
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_eq(ctx.router.current_peek(), @core.StudioRoute::Component("button"))

  app.click_by_id("nav-labs")
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_eq(ctx.router.current_peek(), @core.StudioRoute::Lab("mcp-todo"))

  @platform_shell.clear_shell_backend()
  teardown_studio_headless(scope)
}

///|
test "mcp server controls studio navigation and mcp todo page live" {
  let (app, ctx, scope) = mount_studio_headless(
    initial_route=@core.StudioRoute::Lab("mcp-todo"),
    skip_splash=true,
  )
  let init_count = ctx.mcp.todos.peek().length()
  let add_req = "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"add_todo\",\"arguments\":{\"title\":\"Agent Added Task\",\"tag\":\"feature\"}}}"
  let add_resp = ctx.mcp.server.handle_jsonrpc_line(add_req)
  assert_true(add_resp is Some(_))
  let _ = app.settle(max_frames=40, step_ms=16.0)
  assert_eq(ctx.mcp.todos.peek().length(), init_count + 1)

  // Toggle newly added item via MCP
  let added_id = ctx.mcp.todos.peek()[init_count].id
  let toggle_req = "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"toggle_todo\",\"arguments\":{\"id\":\{added_id}}}}"
  assert_true(ctx.mcp.server.handle_jsonrpc_line(toggle_req) is Some(_))
  let _ = app.settle(max_frames=40, step_ms=16.0)
  assert_true(ctx.mcp.todos.peek()[init_count].done)

  // Navigate to Shader doc via MCP studio_navigate
  let nav_req = "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"studio_navigate\",\"arguments\":{\"path\":\"/docs/shader-gpu\"}}}"
  assert_true(ctx.mcp.server.handle_jsonrpc_line(nav_req) is Some(_))
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_eq(ctx.router.current_peek(), @core.StudioRoute::Doc("shader-gpu"))

  teardown_studio_headless(scope)
}

///|
test "all studio routes mount cleanly across docs, components, and labs" {
  let (app, ctx, scope) = mount_studio_headless(skip_splash=true)
  let routes : Array[@core.StudioRoute] = [
    @core.StudioRoute::Home,
    @core.StudioRoute::Doc("introduction"),
    @core.StudioRoute::Doc("getting-started"),
    @core.StudioRoute::Doc("reactivity"),
    @core.StudioRoute::Doc("router"),
    @core.StudioRoute::Doc("store"),
    @core.StudioRoute::Doc("layout-style"),
    @core.StudioRoute::Doc("animation"),
    @core.StudioRoute::Doc("shader-gpu"),
    @core.StudioRoute::Doc("theme-fx"),
    @core.StudioRoute::Doc("vector-media"),
    @core.StudioRoute::Doc("i18n-net-query"),
    @core.StudioRoute::Doc("platform-mcp"),
    @core.StudioRoute::Component("button"),
    @core.StudioRoute::Component("icon"),
    @core.StudioRoute::Component("badge-avatar"),
    @core.StudioRoute::Component("card-accordion"),
    @core.StudioRoute::Component("kbd-divider"),
    @core.StudioRoute::Component("text-inputs"),
    @core.StudioRoute::Component("selection-controls"),
    @core.StudioRoute::Component("pickers-dropzone"),
    @core.StudioRoute::Component("form-validation"),
    @core.StudioRoute::Component("stat-descriptions"),
    @core.StudioRoute::Component("timeline-tree"),
    @core.StudioRoute::Component("virtual-list-table"),
    @core.StudioRoute::Component("markdown-editor"),
    @core.StudioRoute::Component("feedback-states"),
    @core.StudioRoute::Component("tabs-steps"),
    @core.StudioRoute::Component("app-shell"),
    @core.StudioRoute::Component("command-palette"),
    @core.StudioRoute::Component("modal-drawer"),
    @core.StudioRoute::Component("toast-alert"),
    @core.StudioRoute::Component("menus-tooltip"),
    @core.StudioRoute::Lab("mcp-todo"),
    @core.StudioRoute::Lab("creative-gpu"),
  ]
  for r in routes {
    ctx.navigate(r)
    let _ = app.settle(max_frames=40, step_ms=16.0)
    assert_eq(ctx.router.current_peek(), r)
    assert_true(app.query_rect("kaguya-studio-root") is Some(_))
  }
  teardown_studio_headless(scope)
}

///|
test "responsive resize across viewports has zero container overflow" {
  let (app, ctx, scope) = mount_studio_headless(
    width=1280,
    height=820,
    initial_route=@core.StudioRoute::Home,
    skip_splash=true,
  )
  let routes : Array[@core.StudioRoute] = [
    @core.StudioRoute::Home,
    @core.StudioRoute::Doc("introduction"),
    @core.StudioRoute::Component("button"),
    @core.StudioRoute::Component("toast-alert"),
    @core.StudioRoute::Component("stat-descriptions"),
    @core.StudioRoute::Lab("mcp-todo"),
    @core.StudioRoute::Lab("creative-gpu"),
  ]
  let viewports : Array[(Int32, Int32)] = [(1280, 820), (900, 760), (640, 760)]
  for route in routes {
    let settle_n = if route == @core.StudioRoute::Lab("creative-gpu") {
      25
    } else {
      60
    }
    app.resize(1280, 820)
    let _ = app.settle(max_frames=30, step_ms=16.0)
    ctx.navigate(route)
    let _ = app.settle(max_frames=settle_n, step_ms=16.0)
    for vp in viewports {
      let (w, h) = vp
      app.resize(w, h)
      let _ = app.settle(max_frames=settle_n, step_ms=16.0)
      let issues = app.audit_layout()
      let overflows : Array[String] = []
      for issue in issues {
        if issue.kind == @engine_core.LayoutAuditIssueKind::ContainerOverflow {
          overflows.push(
            "\{route.to_path()}@\{w}x\{h} [\{issue.test_id}]: \{issue.message}",
          )
        }
      }
      assert_eq(overflows, [])
    }
  }

  // Verify engine-native Grid::AutoFit sits side-by-side at 1280x820 and stacks vertically at 640x760
  app.resize(1280, 820)
  let _ = app.settle(max_frames=60, step_ms=16.0)
  ctx.navigate(@core.StudioRoute::Component("button"))
  let _ = app.settle(max_frames=90, step_ms=16.0)
  let btn_a_wide = app.query_rect("demo-button-variants").unwrap()
  let btn_b_wide = app.query_rect("demo-button-disabled-destructive").unwrap()
  let btn_dy_wide = btn_a_wide.y - btn_b_wide.y
  assert_true(btn_dy_wide > (-1.0 : Float) && btn_dy_wide < (1.0 : Float))
  assert_true(btn_b_wide.x > btn_a_wide.x + (100.0 : Float))

  app.resize(640, 760)
  let _ = app.settle(max_frames=90, step_ms=16.0)
  let btn_a_narrow = app.query_rect("demo-button-variants").unwrap()
  let btn_b_narrow = app.query_rect("demo-button-disabled-destructive").unwrap()
  assert_true(btn_b_narrow.y > btn_a_narrow.y + (20.0 : Float))
  let btn_dx_narrow = btn_a_narrow.x - btn_b_narrow.x
  assert_true(btn_dx_narrow > (-1.0 : Float) && btn_dx_narrow < (1.0 : Float))
  assert_true(btn_a_narrow.width > (500.0 : Float))
  assert_true(btn_b_narrow.width > (500.0 : Float))

  // Verify Lab("mcp-todo") 2-column split sits side-by-side at 1280x820 and stacks full-width at 640x760
  app.resize(1280, 820)
  let _ = app.settle(max_frames=90, step_ms=16.0)
  ctx.navigate(@core.StudioRoute::Lab("mcp-todo"))
  let _ = app.settle(max_frames=90, step_ms=16.0)
  let todo_left_wide = app.query_rect("mcp-todo-workspace").unwrap()
  let todo_right_wide = app.query_rect("mcp-agent-governance-pane").unwrap()
  let todo_dy_wide = todo_left_wide.y - todo_right_wide.y
  assert_true(todo_dy_wide > (-1.0 : Float) && todo_dy_wide < (1.0 : Float))
  assert_true(todo_right_wide.x > todo_left_wide.x + (100.0 : Float))

  app.resize(640, 760)
  let _ = app.settle(max_frames=90, step_ms=16.0)
  let todo_left_narrow = app.query_rect("mcp-todo-workspace").unwrap()
  let todo_right_narrow = app.query_rect("mcp-agent-governance-pane").unwrap()
  assert_true(todo_right_narrow.y > todo_left_narrow.y + (20.0 : Float))
  let todo_dx_narrow = todo_left_narrow.x - todo_right_narrow.x
  assert_true(todo_dx_narrow > (-1.0 : Float) && todo_dx_narrow < (1.0 : Float))
  assert_true(todo_left_narrow.width > (500.0 : Float))
  assert_true(todo_right_narrow.width > (500.0 : Float))

  teardown_studio_headless(scope)
}

///|
test "two-tier persistent section routing keeps left sidebar mounted across inner routes" {
  let (app, ctx, scope) = mount_studio_headless(
    initial_route=@core.StudioRoute::Component("button"),
    skip_splash=true,
  )
  let comp_sidebar_id = app.arena().node_id_by_test_id("doc-sidebar-scroll")
  assert_true(comp_sidebar_id is Some(_))

  // Navigating to the already-active route does not push a duplicate history entry
  let initial_hist_len = ctx.router.history_len()
  ctx.navigate(@core.StudioRoute::Component("button"))
  assert_eq(ctx.router.history_len(), initial_hist_len)

  // Navigating between two Component routes keeps the left sidebar mounted (same NodeId)
  ctx.navigate(@core.StudioRoute::Component("text-inputs"))
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_eq(
    ctx.router.current_peek(),
    @core.StudioRoute::Component("text-inputs"),
  )
  assert_eq(
    app.arena().node_id_by_test_id("doc-sidebar-scroll"),
    comp_sidebar_id,
  )
  assert_true(app.query_rect("doc-content-scroll") is Some(_))

  // Switching top-level sections (Components -> Docs) cleanly mounts the Docs section shell
  ctx.navigate(@core.StudioRoute::Doc("introduction"))
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_eq(ctx.router.current_peek(), @core.StudioRoute::Doc("introduction"))
  let docs_sidebar_id = app.arena().node_id_by_test_id("doc-sidebar-scroll")
  assert_true(docs_sidebar_id is Some(_))
  assert_true(docs_sidebar_id != comp_sidebar_id)

  // Navigating within Docs keeps the Docs left sidebar mounted and updates content
  ctx.navigate(@core.StudioRoute::Doc("layout-style"))
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_eq(ctx.router.current_peek(), @core.StudioRoute::Doc("layout-style"))
  assert_eq(
    app.arena().node_id_by_test_id("doc-sidebar-scroll"),
    docs_sidebar_id,
  )
  assert_true(app.query_rect("layout-justify-around") is Some(_))
  assert_true(app.query_rect("layout-justify-evenly") is Some(_))

  // Toggle SpaceAround & SpaceEvenly chips cleanly
  app.click_by_id("layout-justify-around")
  let _ = app.settle(max_frames=20, step_ms=16.0)
  app.click_by_id("layout-justify-evenly")
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_true(app.query_rect("layout-flex-live-code") is Some(_))

  teardown_studio_headless(scope)
}

///|
test "right TOC click scrolls content smoothly and scrolling updates active anchor" {
  let (app, _ctx, scope) = mount_studio_headless(
    initial_route=@core.StudioRoute::Component("button"),
    skip_splash=true,
  )
  // Layout settles and delivers initial LayoutChanged rects to TocScrollController
  let _ = app.settle(max_frames=40, step_ms=16.0)
  let sc_id = app.arena().node_id_by_test_id("doc-content-scroll").unwrap()
  let (_, init_sy) = app.arena().scroll_offset(sc_id)
  assert_true(init_sy < 1.0)

  // Clicking the bottom "api" TOC anchor smoothly scrolls doc-content-scroll down
  assert_true(app.query_rect("toc-item-api") is Some(_))
  app.click_by_id("toc-item-api")
  let _ = app.settle(max_frames=80, step_ms=16.0)
  let (_, after_click_sy) = app.arena().scroll_offset(sc_id)
  assert_true(after_click_sy > 40.0)

  // Scrolling back to top via wheel updates the active TOC anchor back to the first item ("variants")
  let sc_rect = app.query_rect("doc-content-scroll").unwrap()
  let _ = app.scroll(
    sc_rect.x + 80.0,
    sc_rect.y + 80.0,
    0.0,
    -(after_click_sy + 200.0),
  )
  let _ = app.settle(max_frames=20, step_ms=16.0)
  let (_, top_sy) = app.arena().scroll_offset(sc_id)
  assert_true(top_sy < 1.0)

  // Toggling left sidebar smoothly animates BOTH sidebar width and content area simultaneously
  let before_content_w = app.query_rect("doc-content-scroll").unwrap().width
  app.click_by_id("sidebar-toggle-btn")
  app.advance(ms=16.0)
  assert_true(app.active_animation_count() > 0)
  // Mid-animation: content area is smoothly expanding (not snapped immediately to final width)
  app.advance(ms=80.0)
  let mid_content_w = app.query_rect("doc-content-scroll").unwrap().width
  assert_true(mid_content_w > before_content_w + (10.0 : Float))
  let _ = app.settle(max_frames=60, step_ms=16.0)
  let after_content_w = app.query_rect("doc-content-scroll").unwrap().width
  assert_true(after_content_w > mid_content_w + (10.0 : Float))
  assert_true(after_content_w > before_content_w + (180.0 : Float))

  teardown_studio_headless(scope)
}

///|
test "upgraded production widget demos mount and interact with zero untracked reads" {
  let _ = @ui_reactive.take_diagnostics()
  let (app, ctx, scope) = mount_studio_headless(
    width=1280,
    height=820,
    initial_route=@core.StudioRoute::Component("text-inputs"),
    skip_splash=true,
  )
  let checks : Array[(@core.StudioRoute, Array[String], Bool)] = [
    (
      @core.StudioRoute::Component("text-inputs"),
      [
        "ta-demo-autosize", "ti-focus-name", "ti-focus-checkbox", "ti-focus-switch",
      ],
      true,
    ),
    (
      @core.StudioRoute::Component("selection-controls"),
      ["sel-demo-multi-select", "sel-demo-cascader"],
      true,
    ),
    (
      @core.StudioRoute::Component("pickers-dropzone"),
      [
        "picker-demo-hex-color", "picker-demo-rate", "picker-demo-upload-dropzone",
      ],
      false,
    ),
    (
      @core.StudioRoute::Component("stat-descriptions"),
      [
        "demo-collapse-multi", "image-preview-thumb", "demo-watermark-subtle", "watermark-passthrough-btn",
      ],
      true,
    ),
    (
      @core.StudioRoute::Component("timeline-tree"),
      ["tree-filter-input", "tree-expand-all-btn", "demo-pkg-tree"],
      true,
    ),
    (
      @core.StudioRoute::Component("virtual-list-table"),
      [
        "demo-vtable-500", "demo-vtable-500-select-all", "vtable-reset-widths-btn",
      ],
      false,
    ),
    (
      @core.StudioRoute::Component("modal-drawer"),
      ["open-modal-center-btn", "open-drawer-right-btn"],
      true,
    ),
  ]
  let all_overflows : Array[String] = []
  for entry in checks {
    let (route, ids, strict_overflow) = entry
    let _ = @ui_reactive.take_diagnostics()
    app.resize(1280, 820)
    ctx.navigate(route)
    let _ = app.settle(max_frames=60, step_ms=16.0)
    for id in ids {
      assert_true(app.query_rect(id) is Some(_))
    }
    let diags = @ui_reactive.take_diagnostics()
    let untracked : Array[String] = []
    for d in diags {
      if d is @ui_reactive.ReactiveDiagnostic::UntrackedRead(..) {
        untracked.push(
          "\{route.to_path()}: \{@ui_reactive.format_diagnostic(d)}",
        )
      }
    }
    assert_eq(untracked, [])
    if strict_overflow {
      for vp in [(1280, 820), (640, 760)] {
        let (w, h) = vp
        app.resize(w, h)
        let _ = app.settle(max_frames=45, step_ms=16.0)
        let issues = app.audit_layout()
        for issue in issues {
          if issue.kind == @engine_core.LayoutAuditIssueKind::ContainerOverflow {
            all_overflows.push(
              "\{route.to_path()}@\{w}x\{h} [\{issue.test_id}]: \{issue.message}",
            )
          }
        }
      }
    }
  }
  assert_eq(all_overflows, [])

  // Interactive smoke check: scroll via TOC anchor, open & close image_preview lightbox
  app.resize(1280, 820)
  ctx.navigate(@core.StudioRoute::Component("stat-descriptions"))
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_true(app.query_rect("toc-item-image-preview") is Some(_))
  app.click_by_id("toc-item-image-preview")
  let _ = app.settle(max_frames=80, step_ms=16.0)
  let sc_id = app.arena().node_id_by_test_id("doc-content-scroll").unwrap()
  let (_, sy) = app.arena().scroll_offset(sc_id)
  let open_r = app.query_rect("image-preview-open-btn").unwrap()
  let _ = app.click(
    open_r.x + open_r.width * (0.5 : Float),
    open_r.y - sy + open_r.height * (0.5 : Float),
  )
  let _ = app.settle(max_frames=30, step_ms=16.0)
  assert_true(app.query_rect("demo-image-preview-lightbox") is Some(_))
  app.click_by_id("demo-image-preview-lightbox-close")
  let _ = app.settle(max_frames=30, step_ms=16.0)
  assert_true(app.query_rect("demo-image-preview-lightbox") is None)

  teardown_studio_headless(scope)
}
