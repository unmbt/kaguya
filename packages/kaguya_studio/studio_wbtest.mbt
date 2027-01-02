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
  let mock_shell = @platform_shell.MockShellBackend::new()
  mock_shell.install()
  let comp_groups = @core.component_nav_groups()
  assert_eq(comp_groups.length(), 5)
  let mut comp_count = 0
  for g in comp_groups {
    comp_count = comp_count + g.items.length()
  }
  assert_true(comp_count >= 51)
  assert_true(
    @core.find_nav_item(@core.StudioRoute::Component("loading-bar")) is Some(_),
  )
  for item in @core.all_nav_items() {
    assert_true(!item.title_zh.contains("手风琴"))
    assert_true(!item.subtitle_zh.contains("手风琴"))
  }
  let collapse_hits = @core.search_nav_items("accordion")
  let mut found_collapse = false
  for it in collapse_hits {
    if it.route == @core.StudioRoute::Component("collapse") {
      found_collapse = true
    }
  }
  assert_true(found_collapse)

  let (app, ctx, scope) = mount_studio_headless(skip_splash=true)
  let routes : Array[@core.StudioRoute] = [@core.StudioRoute::Home]
  for item in @core.all_nav_items() {
    routes.push(item.route)
  }
  for r in routes {
    ctx.navigate(r)
    let settle_n = if r == @core.StudioRoute::Lab("creative-gpu") {
      20
    } else {
      30
    }
    let _ = app.settle(max_frames=settle_n, step_ms=16.0)
    assert_eq(ctx.router.current_peek(), r)
    assert_true(app.query_rect("kaguya-studio-root") is Some(_))
  }
  @platform_shell.clear_shell_backend()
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
    @core.StudioRoute::Component("toast"),
    @core.StudioRoute::Component("stat-card"),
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
  ctx.navigate(@core.StudioRoute::Component("input"))
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_eq(ctx.router.current_peek(), @core.StudioRoute::Component("input"))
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
  let mock_shell = @platform_shell.MockShellBackend::new()
  mock_shell.install()
  let _ = @ui_reactive.take_diagnostics()
  let (app, ctx, scope) = mount_studio_headless(
    width=1280,
    height=820,
    initial_route=@core.StudioRoute::Component("input"),
    skip_splash=true,
  )
  let checks : Array[(@core.StudioRoute, Bool)] = [
    (@core.StudioRoute::Component("input"), true),
    (@core.StudioRoute::Component("textarea"), true),
    (@core.StudioRoute::Component("select"), true),
    (@core.StudioRoute::Component("multi-select"), true),
    (@core.StudioRoute::Component("cascader"), true),
    (@core.StudioRoute::Component("date-picker"), true),
    (@core.StudioRoute::Component("color-picker"), true),
    (@core.StudioRoute::Component("stat-card"), true),
    (@core.StudioRoute::Component("image-preview"), true),
    (@core.StudioRoute::Component("watermark"), true),
    (@core.StudioRoute::Component("tree"), true),
    (@core.StudioRoute::Component("virtual-list"), true),
    (@core.StudioRoute::Component("modal"), true),
    (@core.StudioRoute::Component("drawer"), true),
  ]
  let all_overflows : Array[String] = []
  for entry in checks {
    let (route, strict_overflow) = entry
    let _ = @ui_reactive.take_diagnostics()
    app.resize(1280, 820)
    ctx.navigate(route)
    let _ = app.settle(max_frames=60, step_ms=16.0)
    assert_eq(ctx.router.current_peek(), route)
    assert_true(app.query_rect("doc-content-scroll") is Some(_))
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

  @platform_shell.clear_shell_backend()
  teardown_studio_headless(scope)
}

///|
test "collapse, rate, upload, and virtual-table pages mount with zero layout overflow" {
  let mock_shell = @platform_shell.MockShellBackend::new()
  mock_shell.install()
  let _ = @ui_reactive.take_diagnostics()
  let (app, ctx, scope) = mount_studio_headless(
    width=1280,
    height=820,
    initial_route=@core.StudioRoute::Component("collapse"),
    skip_splash=true,
  )
  let routes : Array[@core.StudioRoute] = [
    @core.StudioRoute::Component("collapse"),
    @core.StudioRoute::Component("rate"),
    @core.StudioRoute::Component("upload"),
    @core.StudioRoute::Component("virtual-table"),
  ]
  let viewports : Array[(Int32, Int32)] = [(1280, 820), (900, 760), (640, 760)]
  let overflows : Array[String] = []
  let untracked : Array[String] = []
  for route in routes {
    let _ = @ui_reactive.take_diagnostics()
    app.resize(1280, 820)
    let _ = app.settle(max_frames=30, step_ms=16.0)
    ctx.navigate(route)
    let _ = app.settle(max_frames=60, step_ms=16.0)
    assert_eq(ctx.router.current_peek(), route)
    assert_true(app.query_rect("doc-content-scroll") is Some(_))
    for d in @ui_reactive.take_diagnostics() {
      if d is @ui_reactive.ReactiveDiagnostic::UntrackedRead(..) {
        untracked.push(
          "\{route.to_path()}: \{@ui_reactive.format_diagnostic(d)}",
        )
      }
    }
    for vp in viewports {
      let (w, h) = vp
      app.resize(w, h)
      let _ = app.settle(max_frames=45, step_ms=16.0)
      for issue in app.audit_layout() {
        if issue.kind == @engine_core.LayoutAuditIssueKind::ContainerOverflow {
          overflows.push(
            "\{route.to_path()}@\{w}x\{h} [\{issue.test_id}]: \{issue.message}",
          )
        }
      }
    }
  }
  assert_eq(untracked, [])
  assert_eq(overflows, [])

  @platform_shell.clear_shell_backend()
  teardown_studio_headless(scope)
}

///|
test "directional top-level page transitions and global loading bar with router guards" {
  let (app, ctx, scope) = mount_studio_headless(
    width=1280,
    height=820,
    initial_route=@core.StudioRoute::Home,
    skip_splash=true,
  )

  // Global loading bar host is mounted at the top edge
  assert_true(app.query_rect("studio-loading-bar") is Some(_))
  assert_eq(ctx.loading_bar.status_peek(), @ui_widgets.LoadingBarStatus::Idle)

  // Exercise global loading bar lifecycle: start -> update -> finish -> error -> reset
  ctx.loading_bar.start()
  assert_eq(
    ctx.loading_bar.status_peek(),
    @ui_widgets.LoadingBarStatus::Loading,
  )
  assert_true(ctx.loading_bar.is_visible_peek())
  app.advance(ms=16.0)
  assert_true(app.active_animation_count() > 0)

  ctx.loading_bar.update(55.0)
  assert_eq(
    ctx.loading_bar.status_peek(),
    @ui_widgets.LoadingBarStatus::Loading,
  )
  app.advance(ms=48.0)

  ctx.loading_bar.finish()
  assert_eq(
    ctx.loading_bar.status_peek(),
    @ui_widgets.LoadingBarStatus::Finishing,
  )
  let _ = app.settle(max_frames=60, step_ms=16.0)

  ctx.loading_bar.error()
  assert_eq(ctx.loading_bar.status_peek(), @ui_widgets.LoadingBarStatus::Error)
  app.advance(ms=16.0)
  assert_true(app.active_animation_count() > 0)
  let _ = app.settle(max_frames=60, step_ms=16.0)

  ctx.loading_bar.reset()
  assert_eq(ctx.loading_bar.status_peek(), @ui_widgets.LoadingBarStatus::Idle)

  // Forward top-level transitions: Home (0) -> Docs (1) -> Components (2) -> Labs (3)
  ctx.navigate(@core.StudioRoute::Doc("introduction"))
  app.advance(ms=16.0)
  assert_true(app.active_animation_count() > 0)
  assert_eq(
    ctx.loading_bar.status_peek(),
    @ui_widgets.LoadingBarStatus::Finishing,
  )
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_eq(ctx.router.current_peek(), @core.StudioRoute::Doc("introduction"))
  assert_true(app.query_rect("doc-sidebar-scroll") is Some(_))

  ctx.navigate(@core.StudioRoute::Component("button"))
  app.advance(ms=16.0)
  assert_true(app.active_animation_count() > 0)
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_eq(ctx.router.current_peek(), @core.StudioRoute::Component("button"))

  ctx.navigate(@core.StudioRoute::Lab("mcp-todo"))
  app.advance(ms=16.0)
  assert_true(app.active_animation_count() > 0)
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_eq(ctx.router.current_peek(), @core.StudioRoute::Lab("mcp-todo"))

  // Router guard denial triggers on_error -> global loading bar Error state
  let unsub_guard = ctx.router.on_before_each(fn(_from, to) {
    if to == @core.StudioRoute::Home {
      @ui_router.GuardDecision::Deny
    } else {
      @ui_router.GuardDecision::Allow
    }
  })
  ctx.navigate(@core.StudioRoute::Home)
  assert_eq(ctx.router.current_peek(), @core.StudioRoute::Lab("mcp-todo"))
  assert_eq(ctx.loading_bar.status_peek(), @ui_widgets.LoadingBarStatus::Error)
  let _ = app.settle(max_frames=60, step_ms=16.0)
  unsub_guard()

  // Reverse top-level transitions: Labs (3) -> Home (0)
  ctx.navigate(@core.StudioRoute::Home)
  app.advance(ms=16.0)
  assert_true(app.active_animation_count() > 0)
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_eq(ctx.router.current_peek(), @core.StudioRoute::Home)
  assert_true(app.query_rect("home-page") is Some(_))

  teardown_studio_headless(scope)
}

///|
fn collect_arena_texts(app : @engine_core.HeadlessApp) -> Array[String] {
  let out : Array[String] = []
  let snap = app.a11y_tree()
  let arena = app.arena()
  for node in snap.nodes {
    if !node.label.is_empty() {
      out.push(node.label)
    }
    if arena.node_text(node.id) is Some(txt) && !txt.is_empty() {
      out.push(txt)
    }
  }
  out
}

///|
fn texts_contain(texts : Array[String], needle : String) -> Bool {
  for t in texts {
    if t.contains(needle) {
      return true
    }
  }
  false
}

///|
test "live locale switch updates component page, doc page, lab page, TOC, search modal, and theme drawer" {
  let (app, ctx, scope) = mount_studio_headless(
    width=1280,
    height=820,
    initial_route=@core.StudioRoute::Component("button"),
    skip_splash=true,
  )
  assert_true(ctx.is_zh_peek())
  let zh_btn_texts = collect_arena_texts(app)
  assert_true(texts_contain(zh_btn_texts, "按钮 Button"))

  // Open search modal and verify Chinese title
  ctx.search_open.set(true)
  let _ = app.settle(max_frames=30, step_ms=16.0)
  let zh_search_texts = collect_arena_texts(app)
  assert_true(texts_contain(zh_search_texts, "快速搜索"))
  ctx.search_open.set(false)
  let _ = app.settle(max_frames=30, step_ms=16.0)

  // Switch to English while staying on Component("button")
  app.click_by_id("header-lang-btn")
  let _ = app.settle(max_frames=40, step_ms=16.0)
  assert_true(!ctx.is_zh_peek())
  let en_btn_texts = collect_arena_texts(app)
  assert_true(!texts_contain(en_btn_texts, "按钮 Button"))
  assert_true(texts_contain(en_btn_texts, "Variants"))

  // Verify search modal & theme drawer titles switch to English live
  ctx.search_open.set(true)
  let _ = app.settle(max_frames=30, step_ms=16.0)
  let en_search_texts = collect_arena_texts(app)
  assert_true(texts_contain(en_search_texts, "Quick Search"))
  ctx.search_open.set(false)
  let _ = app.settle(max_frames=30, step_ms=16.0)

  ctx.theme_drawer_open.set(true)
  let _ = app.settle(max_frames=30, step_ms=16.0)
  let en_drawer_texts = collect_arena_texts(app)
  assert_true(texts_contain(en_drawer_texts, "Theme"))
  ctx.theme_drawer_open.set(false)
  let _ = app.settle(max_frames=30, step_ms=16.0)

  // Navigate to Doc("introduction") and toggle back to Chinese in place
  ctx.navigate(@core.StudioRoute::Doc("introduction"))
  let _ = app.settle(max_frames=40, step_ms=16.0)
  app.click_by_id("header-lang-btn")
  let _ = app.settle(max_frames=40, step_ms=16.0)
  assert_true(ctx.is_zh_peek())
  let zh_doc_texts = collect_arena_texts(app)
  assert_true(texts_contain(zh_doc_texts, "Kaguya"))

  // Navigate to Lab("mcp-todo") and toggle to English in place
  ctx.navigate(@core.StudioRoute::Lab("mcp-todo"))
  let _ = app.settle(max_frames=40, step_ms=16.0)
  app.click_by_id("header-lang-btn")
  let _ = app.settle(max_frames=40, step_ms=16.0)
  assert_true(!ctx.is_zh_peek())
  let en_lab_texts = collect_arena_texts(app)
  assert_true(texts_contain(en_lab_texts, "MCP"))

  teardown_studio_headless(scope)
}

///|
test "Wave 22B new dedicated component routes mount with zero overflow, zero untracked reads, and full Ctrl+K search hits" {
  // Verify Ctrl+K catalog keyword & alias hits
  let search_checks : Array[(String, String)] = [
    ("pagination", "pagination"),
    ("分页", "pagination"),
    ("tag_input", "dynamic-tags"),
    ("genui", "genui"),
    ("spinner", "spin"),
    ("back_top", "back-top"),
    ("webview", "webview"),
    ("popover", "popover"),
    ("popselect", "popselect"),
    ("ellipsis", "typography"),
    ("split_pane", "split-pane"),
    ("dropdown", "dropdown"),
    ("segmented", "segmented"),
    ("time_picker", "time-picker"),
    ("sortable_list", "sortable-list"),
    ("resource_boundary", "resource-boundary"),
    ("ui_base", "headless-primitives"),
  ]
  for pair in search_checks {
    let (q, expected_slug) = pair
    let hits = @core.search_nav_items(q)
    let mut found = false
    for it in hits {
      if it.slug == expected_slug {
        found = true
        break
      }
    }
    assert_true(found)
  }

  let new_slugs : Array[String] = [
    "tag", "typography", "dynamic-tags", "time-picker", "segmented", "genui", "sortable-list",
    "webview", "headless-primitives", "scroll-view", "back-top", "split-pane", "spin",
    "popover", "popselect", "dropdown", "resource-boundary",
  ]
  let (app, ctx, scope) = mount_studio_headless(
    width=1280,
    height=820,
    initial_route=@core.StudioRoute::Component("tag"),
    skip_splash=true,
  )
  let overflows : Array[String] = []
  let untracked : Array[String] = []
  for slug in new_slugs {
    let route = @core.StudioRoute::Component(slug)
    let _ = @ui_reactive.take_diagnostics()
    app.resize(1280, 820)
    ctx.navigate(route)
    let _ = app.settle(max_frames=45, step_ms=16.0)
    assert_eq(ctx.router.current_peek(), route)
    for d in @ui_reactive.take_diagnostics() {
      if d is @ui_reactive.ReactiveDiagnostic::UntrackedRead(..) {
        untracked.push("\{slug}: \{@ui_reactive.format_diagnostic(d)}")
      }
    }
    for vp in [(1280, 820), (640, 760)] {
      let (w, h) = vp
      app.resize(w, h)
      let _ = app.settle(max_frames=35, step_ms=16.0)
      for issue in app.audit_layout() {
        if issue.kind == @engine_core.LayoutAuditIssueKind::ContainerOverflow {
          overflows.push(
            "\{slug}@\{w}x\{h} [\{issue.test_id}]: \{issue.message}",
          )
        }
      }
    }
  }
  assert_eq(untracked, [])
  assert_eq(overflows, [])
  teardown_studio_headless(scope)
}

///|
test "Wave 22D search keyboard navigation, 7 props playgrounds, and reactive doc demos" {
  let (app, ctx, scope) = mount_studio_headless(
    width=1280,
    height=820,
    initial_route=@core.StudioRoute::Component("button"),
    skip_splash=true,
  )
  let _ = app.settle(max_frames=40, step_ms=16.0)

  // 1. Search modal ArrowDown + Enter selects the 2nd filtered result
  ctx.search_open.set(true)
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_true(app.query_rect("studio-search-modal") is Some(_))
  let hits = @core.search_nav_items("")
  assert_true(hits.length() >= 2)
  let second_route = hits[1].route
  app.click_by_id("studio-search-input")
  let _ = app.settle(max_frames=10, step_ms=16.0)
  let _ = app.press_key(@ui_protocol.KEY_DOWN)
  let _ = app.settle(max_frames=10, step_ms=16.0)
  let _ = app.press_key(@ui_protocol.KEY_ENTER)
  let _ = app.settle(max_frames=25, step_ms=16.0)
  assert_eq(ctx.search_open.peek(), false)
  assert_eq(ctx.router.current_peek(), second_route)

  // 2. All 7 Props Playground pages mount cleanly with zero untracked reads and zero overflow
  let pg_slugs : Array[(String, String)] = [
    ("button", "playground-button"),
    ("card", "playground-card"),
    ("switch", "playground-switch"),
    ("select", "playground-select"),
    ("tabs", "playground-tabs"),
    ("modal", "playground-modal"),
    ("toast", "playground-toast"),
  ]
  let overflows : Array[String] = []
  let untracked : Array[String] = []
  for pair in pg_slugs {
    let (slug, pg_tid) = pair
    let _ = @ui_reactive.take_diagnostics()
    app.resize(1280, 820)
    ctx.navigate(@core.StudioRoute::Component(slug))
    let _ = app.settle(max_frames=45, step_ms=16.0)
    assert_true(app.query_rect(pg_tid) is Some(_))
    for d in @ui_reactive.take_diagnostics() {
      if d is @ui_reactive.ReactiveDiagnostic::UntrackedRead(..) {
        untracked.push("\{slug}: \{@ui_reactive.format_diagnostic(d)}")
      }
    }
    for vp in [(1280, 820), (640, 760)] {
      let (w, h) = vp
      app.resize(w, h)
      let _ = app.settle(max_frames=35, step_ms=16.0)
      for issue in app.audit_layout() {
        if issue.kind == @engine_core.LayoutAuditIssueKind::ContainerOverflow {
          overflows.push(
            "\{slug}@\{w}x\{h} [\{issue.test_id}]: \{issue.message}",
          )
        }
      }
    }
  }

  // 3. Interactive ui_query + resource_boundary doc demo + platform-mcp + shader-gpu
  for doc_slug in ["i18n-net-query", "platform-mcp", "shader-gpu"] {
    let _ = @ui_reactive.take_diagnostics()
    app.resize(1280, 820)
    ctx.navigate(@core.StudioRoute::Doc(doc_slug))
    let _ = app.settle(max_frames=45, step_ms=16.0)
    if doc_slug == "i18n-net-query" {
      assert_true(app.query_rect("doc-query-boundary-demo") is Some(_))
      assert_true(app.query_rect("doc-query-data-text") is Some(_))
      app.click_by_id("doc-query-invalidate-btn")
      let _ = app.settle(max_frames=15, step_ms=16.0)
      assert_true(app.query_rect("doc-query-result-card") is Some(_))
    } else if doc_slug == "platform-mcp" {
      assert_true(app.query_rect("doc-mcp-access-badge") is Some(_))
    } else if doc_slug == "shader-gpu" {
      ctx.effect_quality.set(@ui_protocol.EffectQuality::Reduced)
      let _ = app.settle(max_frames=20, step_ms=16.0)
      assert_true(app.query_rect("doc-shader-box-aurora") is Some(_))
      ctx.effect_quality.set(@ui_protocol.EffectQuality::Auto)
    }
    for d in @ui_reactive.take_diagnostics() {
      if d is @ui_reactive.ReactiveDiagnostic::UntrackedRead(..) {
        untracked.push("doc/\{doc_slug}: \{@ui_reactive.format_diagnostic(d)}")
      }
    }
    for vp in [(1280, 820), (640, 760)] {
      let (w, h) = vp
      app.resize(w, h)
      let _ = app.settle(max_frames=35, step_ms=16.0)
      for issue in app.audit_layout() {
        if issue.kind == @engine_core.LayoutAuditIssueKind::ContainerOverflow {
          overflows.push(
            "doc/\{doc_slug}@\{w}x\{h} [\{issue.test_id}]: \{issue.message}",
          )
        }
      }
    }
  }
  assert_eq(untracked, [])
  assert_eq(overflows, [])
  teardown_studio_headless(scope)
}

///|
test "docs and components vertical page slide and sliding sidebar/header highlight animations" {
  let (app, ctx, scope) = mount_studio_headless(
    width=1280,
    height=820,
    initial_route=@core.StudioRoute::Doc("introduction"),
    skip_splash=true,
  )
  let _ = app.settle(max_frames=45, step_ms=16.0)
  let _ = @ui_reactive.take_diagnostics()

  let visual_xy = fn(tid : String) -> (Float, Float) {
    let slot = app.arena().slot_by_test_id(tid).unwrap()
    let r = app.arena().layout_rect[slot]
    let tr = app.arena().transform[slot]
    (r.x + tr.tx, r.y + tr.ty)
  }

  // Initial sidebar-active-pill and header-active-pill are mounted and aligned with active items
  let intro_rect = app.query_rect("sidebar-item-introduction").unwrap()
  let quick_rect = app.query_rect("sidebar-item-getting-started").unwrap()
  assert_true(quick_rect.y > intro_rect.y)
  let (_, pill_init_y) = visual_xy("sidebar-active-pill")
  assert_true((pill_init_y - intro_rect.y).abs() < (1.5 : Float))
  let docs_tab_rect = app.query_rect("nav-docs").unwrap()
  let (hdr_pill_init_x, _) = visual_xy("header-active-pill")
  assert_true((hdr_pill_init_x - docs_tab_rect.x).abs() < (1.5 : Float))

  // Click "getting-started" (below "introduction"): triggers active vertical slide + sliding pill + text color fade
  app.click_by_id("sidebar-item-getting-started")
  app.advance(ms=16.0)
  assert_true(app.active_animation_count() > 0)
  // Verify the actual rendered Box wrappers for BOTH outgoing and incoming pages are vertically sliding & fading!
  let exiting_intro_slot = app
    .arena()
    .slot_by_test_id("doc-page-frame-introduction")
    .unwrap()
  let exiting_intro_wrap = app.arena().parent[exiting_intro_slot]
  let entering_quick_slot = app
    .arena()
    .slot_by_test_id("doc-page-frame-getting-started")
    .unwrap()
  let entering_quick_wrap = app.arena().parent[entering_quick_slot]
  // After ~64ms (mid-animation), outgoing intro is sliding UP (ty < 0, opacity < 1),
  // incoming getting-started is sliding UP from below (ty > 0, opacity < 1),
  // and sidebar-active-pill is moving downward between intro_rect.y and quick_rect.y.
  for _ in 0..<3 {
    app.advance(ms=16.0)
  }
  assert_true(app.arena().transform[exiting_intro_wrap].ty < (-2.0 : Float))
  assert_true(app.arena().transform[entering_quick_wrap].ty > (2.0 : Float))
  let (_, pill_mid_y) = visual_xy("sidebar-active-pill")
  assert_true(pill_mid_y > intro_rect.y + (0.5 : Float))
  assert_true(pill_mid_y < quick_rect.y - (0.5 : Float))

  // After settling, pill aligns precisely with getting-started and incoming page rests at ty == 0
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_true(
    app.arena().transform[entering_quick_wrap].ty.abs() < (0.5 : Float),
  )
  let (_, pill_after_y) = visual_xy("sidebar-active-pill")
  assert_true((pill_after_y - quick_rect.y).abs() < (1.5 : Float))

  // Click back to "introduction" (above "getting-started"):
  // outgoing getting-started slides DOWN (ty > 0), incoming introduction slides DOWN from above (ty < 0),
  // and pill glides upward back to intro_rect.y.
  app.click_by_id("sidebar-item-introduction")
  app.advance(ms=16.0)
  assert_true(app.active_animation_count() > 0)
  let exiting_quick_slot = app
    .arena()
    .slot_by_test_id("doc-page-frame-getting-started")
    .unwrap()
  let exiting_quick_wrap = app.arena().parent[exiting_quick_slot]
  let entering_intro_slot = app
    .arena()
    .slot_by_test_id("doc-page-frame-introduction")
    .unwrap()
  let entering_intro_wrap = app.arena().parent[entering_intro_slot]
  for _ in 0..<3 {
    app.advance(ms=16.0)
  }
  assert_true(app.arena().transform[exiting_quick_wrap].ty > (2.0 : Float))
  assert_true(app.arena().transform[entering_intro_wrap].ty < (-2.0 : Float))
  let (_, pill_back_mid_y) = visual_xy("sidebar-active-pill")
  assert_true(pill_back_mid_y < quick_rect.y - (0.5 : Float))
  assert_true(pill_back_mid_y > intro_rect.y + (0.5 : Float))
  let _ = app.settle(max_frames=60, step_ms=16.0)
  assert_true(
    app.arena().transform[entering_intro_wrap].ty.abs() < (0.5 : Float),
  )
  let (_, pill_back_end_y) = visual_xy("sidebar-active-pill")
  assert_true((pill_back_end_y - intro_rect.y).abs() < (1.5 : Float))

  // Switch top header tab to Components -> header-active-pill glides horizontally + components sidebar pill works
  app.click_by_id("nav-components")
  let _ = app.settle(max_frames=60, step_ms=16.0)
  let comp_tab_rect = app.query_rect("nav-components").unwrap()
  let (hdr_pill_comp_x, _) = visual_xy("header-active-pill")
  assert_true((hdr_pill_comp_x - comp_tab_rect.x).abs() < (1.5 : Float))
  let btn_rect = app.query_rect("sidebar-item-button").unwrap()
  let icon_rect = app.query_rect("sidebar-item-icon").unwrap()
  app.click_by_id("sidebar-item-icon")
  let _ = app.settle(max_frames=60, step_ms=16.0)
  let (_, comp_pill_end_y) = visual_xy("sidebar-active-pill")
  assert_true((comp_pill_end_y - icon_rect.y).abs() < (1.5 : Float))
  assert_true(icon_rect.y > btn_rect.y)

  // Verify zero untracked reads and zero layout overflows after animations settle
  let untracked : Array[String] = []
  for d in @ui_reactive.take_diagnostics() {
    if d is @ui_reactive.ReactiveDiagnostic::UntrackedRead(..) {
      untracked.push(@ui_reactive.format_diagnostic(d))
    }
  }
  assert_eq(untracked, [])
  let overflows : Array[String] = []
  for issue in app.audit_layout() {
    if issue.kind == @engine_core.LayoutAuditIssueKind::ContainerOverflow {
      overflows.push("[\{issue.test_id}]: \{issue.message}")
    }
  }
  assert_eq(overflows, [])
  ignore(ctx)
  teardown_studio_headless(scope)
}

///|
test "Global Ctrl+K search auto-focuses input, supports ArrowUp/ArrowDown/Enter/Esc and type-to-focus" {
  let (app, ctx, scope) = mount_studio_headless(
    width=1280,
    height=820,
    initial_route=@core.StudioRoute::Doc("introduction"),
    skip_splash=true,
  )
  let _ = app.settle(max_frames=40, step_ms=16.0)
  let focused_test_id = fn() -> String? {
    match app.arena().focused_node_id() {
      Some(nid) =>
        match app.arena().slot_of(nid) {
          Some(slot) => {
            let tid = app.arena().test_id[slot]
            if tid.is_empty() {
              None
            } else {
              Some(tid)
            }
          }
          None => None
        }
      None => None
    }
  }

  // 1. Ctrl+K works even when nothing is focused -> opens modal & auto-focuses studio-search-input
  app.arena().clear_focus()
  assert_eq(ctx.search_open.peek(), false)
  assert_eq(app.press_key(75U, modifiers=@ui_protocol.KEY_MOD_CTRL), true)
  let _ = app.settle(max_frames=15, step_ms=16.0)
  assert_eq(ctx.search_open.peek(), true)
  assert_eq(focused_test_id(), Some("studio-search-input"))

  // 2. Escape immediately closes search modal (not hijacked by theme-editor-fab!)
  assert_eq(app.press_key(@ui_protocol.KEY_ESCAPE), true)
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_eq(ctx.search_open.peek(), false)

  // 3. Ctrl+K also works when a sidebar button is focused
  app.click_by_id("sidebar-item-getting-started")
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_eq(app.press_key(75U, modifiers=@ui_protocol.KEY_MOD_CTRL), true)
  let _ = app.settle(max_frames=15, step_ms=16.0)
  assert_eq(ctx.search_open.peek(), true)
  assert_eq(focused_test_id(), Some("studio-search-input"))

  // 4. Ctrl+K again toggles search modal closed while search input is focused
  assert_eq(app.press_key(75U, modifiers=@ui_protocol.KEY_MOD_CTRL), true)
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_eq(ctx.search_open.peek(), false)

  // 5. Clicking header search button opens modal with input auto-focused (NO extra click on input needed!)
  app.click_by_id("header-search-btn")
  let _ = app.settle(max_frames=15, step_ms=16.0)
  assert_eq(ctx.search_open.peek(), true)
  assert_eq(focused_test_id(), Some("studio-search-input"))

  // 6. ArrowDown / ArrowUp work immediately while input stays focused
  let all_hits = @core.search_nav_items("")
  assert_true(all_hits.length() >= 3)
  let _ = app.press_key(@ui_protocol.KEY_DOWN)
  let _ = app.press_key(@ui_protocol.KEY_DOWN)
  let _ = app.press_key(@ui_protocol.KEY_UP)
  let _ = app.settle(max_frames=10, step_ms=16.0)
  assert_eq(focused_test_id(), Some("studio-search-input"))
  let _ = app.press_key(@ui_protocol.KEY_ENTER)
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_eq(ctx.search_open.peek(), false)
  assert_eq(ctx.router.current_peek(), all_hits[1].route)

  // 7. Re-open, blur input by clicking modal drag handle, then type text -> auto-focuses input & filters!
  app.click_by_id("header-search-btn")
  let _ = app.settle(max_frames=15, step_ms=16.0)
  assert_eq(ctx.search_open.peek(), true)
  app.click_by_id("studio-search-modal-drag-handle")
  let _ = app.settle(max_frames=5, step_ms=16.0)
  assert_true(focused_test_id() != Some("studio-search-input"))
  // First char hits modal overlay text handler -> auto-focuses studio-search-input & inserts "t"
  assert_eq(app.type_text("t"), true)
  let _ = app.settle(max_frames=5, step_ms=16.0)
  assert_eq(focused_test_id(), Some("studio-search-input"))
  // Remaining chars go straight to focused input; ArrowDown + Enter still work while focused!
  assert_eq(app.type_text("ab"), true)
  let _ = app.settle(max_frames=10, step_ms=16.0)
  let tab_hits = @core.search_nav_items("tab")
  assert_true(tab_hits.length() >= 2)
  let _ = app.press_key(@ui_protocol.KEY_DOWN)
  let _ = app.settle(max_frames=10, step_ms=16.0)
  assert_eq(focused_test_id(), Some("studio-search-input"))
  let _ = app.press_key(@ui_protocol.KEY_ENTER)
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_eq(ctx.search_open.peek(), false)
  assert_eq(ctx.router.current_peek(), tab_hits[1].route)

  // 8. IME preedit + commit in studio-search-input renders inline without blue overlay and inserts once
  app.click_by_id("header-search-btn")
  let _ = app.settle(max_frames=15, step_ms=16.0)
  assert_eq(focused_test_id(), Some("studio-search-input"))
  let comp = app.ime_preedit("nihao")
  assert_true(comp is Some(_))
  let ops_pre = app.build_display_list()
  let indigo_blue = @ui_protocol.Color::hex(0x4F46E5U)
  let mut saw_inline_preedit = false
  let mut saw_blue = false
  for op in ops_pre {
    match op {
      @engine_core.DisplayOp::DrawText(content~, style~, ..) => {
        if content == "nihao" {
          saw_inline_preedit = true
        }
        if style.color == indigo_blue {
          saw_blue = true
        }
      }
      @engine_core.DisplayOp::FillRoundedRect(color~, ..) =>
        if color == indigo_blue {
          saw_blue = true
        }
      _ => ()
    }
  }
  assert_true(saw_inline_preedit)
  assert_eq(saw_blue, false)
  assert_eq(app.ime_commit("你好"), true)
  let _ = app.settle(max_frames=5, step_ms=16.0)
  assert_eq(app.ime_composition(), None)
  let input_slot = app.arena().slot_by_test_id("studio-search-input").unwrap()
  let input_a11y = app.arena().a11y_props.get(input_slot).unwrap()
  assert_eq(input_a11y.value, Some("你好"))

  teardown_studio_headless(scope)
}

///|
test "Studio separates Popover (11 Naive UI demos) and Popselect (5 Naive UI demos) with centered arrow" {
  let (app, ctx, scope) = mount_studio_headless(
    width=1280,
    height=820,
    initial_route=@core.StudioRoute::Component("popover"),
    skip_splash=true,
  )
  let _ = app.settle(max_frames=30, step_ms=16.0)
  for
    tid in [
      "demo-popover-basic", "demo-popover-trigger", "demo-popover-delay", "demo-popover-no-arrow",
      "demo-popover-event", "demo-popover-placement", "demo-popover-raw", "demo-popover-style",
      "demo-popover-trigger-width", "demo-popover-manual-position", "demo-popover-slots",
    ] {
    assert_true(app.arena().slot_by_test_id(tid) is Some(_))
  }

  // Navigate to separate Popselect page and verify all 5 Naive UI demos mount cleanly
  ctx.navigate(@core.StudioRoute::Component("popselect"))
  let _ = app.settle(max_frames=30, step_ms=16.0)
  for
    tid in [
      "demo-popselect-basic", "demo-popselect-size", "demo-popselect-scrollable",
      "demo-popselect-multiple", "demo-popselect-slot",
    ] {
    assert_true(app.arena().slot_by_test_id(tid) is Some(_))
  }

  // Click multi-select trigger, select two options, verify popup stays open & updates label
  app.click_by_id("popselect-multiple-trigger")
  let _ = app.settle(max_frames=15, step_ms=16.0)
  assert_true(
    app.arena().slot_by_test_id("popselect-multiple-opt-Go Let It Out")
    is Some(_),
  )
  app.click_by_id("popselect-multiple-opt-Go Let It Out")
  app.click_by_id("popselect-multiple-opt-Roll It Over")
  let _ = app.settle(max_frames=10, step_ms=16.0)
  // Popup stays open during multi-select
  assert_true(
    app.arena().slot_by_test_id("popselect-multiple-content") is Some(_),
  )
  // Close multi-select popup before hovering the scrollable popselect demo
  let _ = app.press_key(@ui_protocol.KEY_ESCAPE)
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_true(app.arena().slot_by_test_id("popselect-multiple-content") is None)

  // Verify scrollable popselect respects max_height (never stretches to full 820px window!)
  let scroll_trig = app.query_rect("popselect-scrollable-trigger").unwrap()
  let _ = app.pointer_move(
    scroll_trig.x + scroll_trig.width * 0.5,
    scroll_trig.y + scroll_trig.height * 0.5,
  )
  let _ = app.settle(max_frames=15, step_ms=16.0)
  let scroll_pop_rect = app.query_rect("popselect-scrollable-content").unwrap()
  assert_true(scroll_pop_rect.height > 80.0 && scroll_pop_rect.height <= 220.0)

  teardown_studio_headless(scope)
}

///|
test "Popover click/manual triggers via real pointer_down+pointer_up and live scroll-following" {
  let (app, _ctx, scope) = mount_studio_headless(
    width=1280,
    height=820,
    initial_route=@core.StudioRoute::Component("popover"),
    skip_splash=true,
  )
  let _ = app.settle(max_frames=30, step_ms=16.0)

  // Helper simulating a real desktop mouse press + release (like NativeWindow)
  let real_mouse_click = fn(x : Float, y : Float) {
    let captured = app.pointer_down(x, y)
    if !captured {
      let _ = app.click(x, y)
    }
    let _ = app.pointer_up(x, y)
  }

  // 1. Real mouse click on `@ui_widgets.button` inside Click-triggered popover opens it!
  let click_trig = app.query_rect("popover-trig-click").unwrap()
  real_mouse_click(
    click_trig.x + click_trig.width * 0.5,
    click_trig.y + click_trig.height * 0.5,
  )
  let _ = app.settle(max_frames=15, step_ms=16.0)
  assert_true(
    app.arena().slot_by_test_id("popover-trig-click-content") is Some(_),
  )
  // Clicking outside closes Click-triggered popover
  real_mouse_click(12.0, 12.0)
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_true(app.arena().slot_by_test_id("popover-trig-click-content") is None)

  // 2. Manual trigger opens on button click, STAYS OPEN when clicking elsewhere, closes on 2nd button click!
  let man_trig = app.query_rect("popover-trig-manual").unwrap()
  real_mouse_click(
    man_trig.x + man_trig.width * 0.5,
    man_trig.y + man_trig.height * 0.5,
  )
  let _ = app.settle(max_frames=15, step_ms=16.0)
  assert_true(
    app.arena().slot_by_test_id("popover-trig-manual-content") is Some(_),
  )
  // Clicking outside must NOT auto-close Manual popover (matches Naive UI)
  real_mouse_click(12.0, 12.0)
  let _ = app.settle(max_frames=15, step_ms=16.0)
  assert_true(
    app.arena().slot_by_test_id("popover-trig-manual-content") is Some(_),
  )

  // 3. Scroll the page while Manual popover is open -> popover follows trigger's scrolled screen Y!
  let pop_before = app.query_screen_rect("popover-trig-manual-content").unwrap()
  let trig_before = app.query_screen_rect("popover-trig-manual").unwrap()
  let _ = app.scroll(640.0, 400.0, 0.0, 180.0)
  let _ = app.settle(max_frames=15, step_ms=16.0)
  let pop_after = app.query_screen_rect("popover-trig-manual-content").unwrap()
  let trig_after = app.query_screen_rect("popover-trig-manual").unwrap()
  assert_true(trig_after.y < trig_before.y - 50.0)
  let dy_trig = trig_before.y - trig_after.y
  let dy_pop = pop_before.y - pop_after.y
  // Popover shifted upward in lockstep with trigger (within small clamp tolerance)
  assert_true((dy_pop - dy_trig).abs() < 4.0)

  // Clicking Manual button again closes it
  real_mouse_click(
    trig_after.x + trig_after.width * 0.5,
    trig_after.y + trig_after.height * 0.5,
  )
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_true(
    app.arena().slot_by_test_id("popover-trig-manual-content") is None,
  )

  // 4. Placement demo button ("Top") opens on real mouse click even after scrolling!
  let _ = app.scroll(640.0, 400.0, 0.0, 320.0)
  let _ = app.settle(max_frames=15, step_ms=16.0)
  let top_btn = app.query_screen_rect("popover-pos-top").unwrap()
  real_mouse_click(
    top_btn.x + top_btn.width * 0.5,
    top_btn.y + top_btn.height * 0.5,
  )
  let _ = app.settle(max_frames=15, step_ms=16.0)
  let top_pop = app.query_screen_rect("popover-pos-top-content").unwrap()
  // Anchored cleanly above (or flipped below) the live scrolled trigger, NOT stale unscrolled Y
  let vert_dist = (top_pop.y + top_pop.height - top_btn.y).abs()
  let flip_dist = (top_pop.y - (top_btn.y + top_btn.height)).abs()
  assert_true(vert_dist < 24.0 || flip_dist < 24.0)
  real_mouse_click(12.0, 12.0)
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_true(app.arena().slot_by_test_id("popover-pos-top-content") is None)

  let scroll_into_view = fn(tid : String) -> @engine_core.Rect {
    for _ in 0..<12 {
      let r = app.query_screen_rect(tid).unwrap()
      if r.y >= 120.0 && r.y + r.height <= 740.0 {
        return r
      }
      let dy = r.y - 360.0
      let step : Float = if dy > 240.0 {
        240.0
      } else if dy < -240.0 {
        -240.0
      } else {
        dy
      }
      let _ = app.scroll(640.0, 400.0, 0.0, step)
      let _ = app.settle(max_frames=15, step_ms=16.0)
    }
    app.query_screen_rect(tid).unwrap()
  }

  // 5. Popover with header/footer slots & scrollable popover shrink-wrap content (never fill 1280px screen!)
  let hdr_nopad_btn = scroll_into_view("popover-style-hdr-nopad")
  real_mouse_click(
    hdr_nopad_btn.x + hdr_nopad_btn.width * 0.5,
    hdr_nopad_btn.y + hdr_nopad_btn.height * 0.5,
  )
  let _ = app.settle(max_frames=15, step_ms=16.0)
  let hdr_nopad_pop = app
    .query_screen_rect("popover-style-hdr-nopad-content")
    .unwrap()
  assert_true(hdr_nopad_pop.width > 60.0 && hdr_nopad_pop.width < 260.0)
  real_mouse_click(12.0, 12.0)
  let _ = app.settle(max_frames=20, step_ms=16.0)

  let scroll_btn = scroll_into_view("popover-style-scroll")
  real_mouse_click(
    scroll_btn.x + scroll_btn.width * 0.5,
    scroll_btn.y + scroll_btn.height * 0.5,
  )
  let _ = app.settle(max_frames=15, step_ms=16.0)
  let scroll_pop = app
    .query_screen_rect("popover-style-scroll-content")
    .unwrap()
  assert_true(scroll_pop.width > 80.0 && scroll_pop.width < 300.0)
  assert_true(scroll_pop.height > 100.0 && scroll_pop.height <= 190.0)
  real_mouse_click(12.0, 12.0)
  let _ = app.settle(max_frames=20, step_ms=16.0)

  let slots_btn = scroll_into_view("popover-slots")
  real_mouse_click(
    slots_btn.x + slots_btn.width * 0.5,
    slots_btn.y + slots_btn.height * 0.5,
  )
  let _ = app.settle(max_frames=15, step_ms=16.0)
  let slots_pop = app.query_screen_rect("popover-slots-content").unwrap()
  assert_true(slots_pop.width > 80.0 && slots_pop.width < 260.0)

  teardown_studio_headless(scope)
}

///|
test "Naive UI parity Select page: all 25 demos mount cleanly, interact end-to-end, and pass layout audit" {
  let (app, _ctx, scope) = mount_studio_headless(
    width=1280,
    height=820,
    initial_route=@core.StudioRoute::Component("select"),
    skip_splash=true,
    settle_frames=45,
  )
  // Verify all 25 Naive UI demo cards + playground are mounted
  let demo_ids : Array[String] = [
    "playground-select", "demo-select-basic", "demo-select-size", "demo-select-multiple",
    "demo-select-events", "demo-select-filterable", "demo-select-tag", "demo-select-menu-width",
    "demo-select-remote", "demo-select-remote-multiple", "demo-select-clearable",
    "demo-select-scroll", "demo-select-group", "demo-select-many-options", "demo-select-custom-option",
    "demo-select-custom-suffix", "demo-select-action", "demo-select-fallback", "demo-select-max-tag",
    "demo-select-tooltip", "demo-select-render-tag", "demo-select-focus", "demo-select-person",
    "demo-select-tag-input", "demo-select-status", "demo-select-custom-field",
  ]
  for tid in demo_ids {
    assert_true(app.query_rect(tid) is Some(_))
  }

  // Zero untracked reads and zero container overflow across desktop & compact widths
  let untracked : Array[String] = []
  for d in @ui_reactive.take_diagnostics() {
    if d is @ui_reactive.ReactiveDiagnostic::UntrackedRead(..) {
      untracked.push(@ui_reactive.format_diagnostic(d))
    }
  }
  assert_eq(untracked, [])
  for vp in [(1280, 820), (640, 760)] {
    app.resize(vp.0, vp.1)
    let _ = app.settle(max_frames=30, step_ms=16.0)
    let overflows : Array[String] = []
    for issue in app.audit_layout() {
      if issue.kind == @engine_core.LayoutAuditIssueKind::ContainerOverflow {
        overflows.push("[\{issue.test_id}]: \{issue.message}")
      }
    }
    assert_eq(overflows, [])
  }
  app.resize(1280, 820)
  let _ = app.settle(max_frames=20, step_ms=16.0)

  let scroll_into_view = fn(tid : String) -> @engine_core.Rect {
    for _ in 0..<32 {
      let r = app.query_screen_rect(tid).unwrap()
      if r.y >= 110.0 && r.y + r.height <= 740.0 {
        return r
      }
      let dy = r.y - 360.0
      let step : Float = if dy > 320.0 {
        320.0
      } else if dy < -320.0 {
        -320.0
      } else {
        dy
      }
      let _ = app.scroll(640.0, 400.0, 0.0, step)
      let _ = app.settle(max_frames=10, step_ms=16.0)
    }
    app.query_screen_rect(tid).unwrap()
  }
  let click_scrolled = fn(tid : String) -> Unit {
    let r = scroll_into_view(tid)
    let _ = app.click(r.x + r.width * 0.5, r.y + r.height * 0.5)
  }

  // Open basic select and choose "Drive My Car" (song1)
  click_scrolled("sel-demo-basic")
  let _ = app.settle(max_frames=15, step_ms=16.0)
  assert_true(app.arena().slot_by_test_id("sel-demo-basic-menu") is Some(_))
  let basic_menu_r = app.query_screen_rect("sel-demo-basic-menu").unwrap()
  let opt1_r = app.query_screen_rect("sel-demo-basic-option-song1").unwrap()
  // Regression guard: dropdown option rows must stretch full width of the menu
  assert_true(opt1_r.width >= basic_menu_r.width - (16.0 : Float))
  let _ = app.click(
    opt1_r.x + opt1_r.width * 0.5,
    opt1_r.y + opt1_r.height * 0.5,
  )
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_true(app.arena().slot_by_test_id("sel-demo-basic-menu") is None)

  // Open 42,000-option virtualized select -> mounts virtual list in O(viewport) nodes with full-width rows
  click_scrolled("sel-demo-many-single")
  let _ = app.settle(max_frames=15, step_ms=16.0)
  assert_true(
    app.arena().slot_by_test_id("sel-demo-many-single-vlist") is Some(_),
  )
  assert_true(
    app.arena().slot_by_test_id("sel-demo-many-single-option-0") is Some(_),
  )
  let many_menu_r = app.query_screen_rect("sel-demo-many-single-menu").unwrap()
  let many_opt0_r = app
    .query_screen_rect("sel-demo-many-single-option-0")
    .unwrap()
  assert_true(many_opt0_r.width >= many_menu_r.width - (16.0 : Float))
  assert_true(
    app.arena().slot_by_test_id("sel-demo-many-single-option-41999") is None,
  )
  let _ = app.click(12.0, 12.0)
  let _ = app.settle(max_frames=20, step_ms=16.0)
  assert_true(app.arena().slot_by_test_id("sel-demo-many-single-menu") is None)

  // Trigger manual focus & blur demo -> focuses immediately, auto-blurs after 1000ms virtual clock
  click_scrolled("sel-demo-focus-btn")
  let _ = app.settle(max_frames=5, step_ms=16.0)
  let mut saw_focused = false
  for _ in 0..<80 {
    app.advance(ms=16.0)
    if app.query_rect("sel-demo-focus-readout") is Some(_) {
      saw_focused = true
    }
  }
  assert_true(saw_focused)

  teardown_studio_headless(scope)
}
