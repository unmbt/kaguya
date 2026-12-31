///|
/// Navigation 1/5: Tabs & SegmentedControl (`tabs`)
fn page_tabs(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let active_tab = @ui_reactive.use_signal("overview")
  let density = @ui_reactive.use_signal("comfortable")
  let view_mode = @ui_reactive.use_signal("grid")

  let tabs_code =
    #|let active = @ui_reactive.use_signal("overview")
    #|@ui_widgets.tabs(active, [
    #|  @ui_widgets.TabItem::new(id="overview", label="Overview", fn() {
    #|    @ui_dsl.text("Declarative Run-Once UI overview.")
    #|  }),
    #|  @ui_widgets.TabItem::new(id="metrics", label="Metrics", fn() {
    #|    @ui_dsl.text("120Hz render-thread frame timing.")
    #|  }),
    #|  @ui_widgets.TabItem::new(id="settings", label="Settings", fn() {
    #|    @ui_dsl.text("Keyboard navigation: ArrowLeft / ArrowRight / Home / End.")
    #|  }),
    #|])

  let segmented_code =
    #|let density = @ui_reactive.use_signal("comfortable")
    #|@ui_widgets.segmented_control(density, [
    #|  ("compact", "Compact"),
    #|  ("comfortable", "Comfortable"),
    #|  ("spacious", "Spacious"),
    #|])

  let tabs_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "方向感知滑动标签页 Tabs", "Directional Sliding Tabs",
    ),
    description=zh_en(
      ctx, "支持键盘方向键切换（ArrowLeft / ArrowRight / Home / End）与等宽全底边激活指示条；内容面板配备 Naive UI 方向感知左右滑入过渡（tab1 -> tab2 向左滑入，tab2 -> tab1 向右滑入）。",
      "Keyboard-accessible Tabs featuring a full-width active bottom indicator and Naive UI directional left/right sliding pane transitions (`tab1 -> tab2` slides left; `tab2 -> tab1` slides right).",
    ),
    code=tabs_code,
    test_id="demo-tabs-segmented",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        @ui_widgets.tabs(
          active_tab,
          [
            @ui_widgets.TabItem::new(id="overview", label="Overview", fn() {
              @ui_widgets.card(
                padding=@ui_protocol.Edge::all(12.0),
                width=@ui_protocol.Size::Fill,
                children=[
                  themed_text(
                    "Kaguya mounts each tab panel lazily with a snappy 120Hz directional enter transition.",
                    size=13.0,
                  ),
                ],
              )
            }),
            @ui_widgets.TabItem::new(id="metrics", label="Metrics", fn() {
              @ui_widgets.card(
                padding=@ui_protocol.Edge::all(12.0),
                width=@ui_protocol.Size::Fill,
                children=[
                  themed_text(
                    "Avg layout pass: 0.42ms · Command flush: 1 batch/frame · 0 untracked reads.",
                    size=13.0,
                  ),
                ],
              )
            }),
            @ui_widgets.TabItem::new(id="settings", label="Settings", fn() {
              @ui_widgets.card(
                padding=@ui_protocol.Edge::all(12.0),
                width=@ui_protocol.Size::Fill,
                children=[
                  themed_text(
                    "Keyboard navigation: ArrowLeft / ArrowRight / Home / End focus tabs.",
                    size=13.0,
                  ),
                ],
              )
            }),
          ],
          test_id="demo-tabs",
        ),
        readout_pill(
          fn() {
            "Active tab: \{active_tab.get()} · Density: \{density.get()}"
          },
          test_id="tabs-segmented-readout",
        ),
      ])
    },
  )

  let segmented_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "分段控制器 SegmentedControl", "SegmentedControl"),
    description=zh_en(
      ctx, "紧凑胶囊式互斥切换控件，适合视图模式、布局密度与筛选器快速切换。",
      "Compact pill-style exclusive switcher ideal for density, view modes, and quick filters.",
    ),
    code=segmented_code,
    test_id="demo-segmented-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            themed_text("Density:", size=13.0, muted=true),
            @ui_widgets.segmented_control(
              density,
              [
                ("compact", "Compact"),
                ("comfortable", "Comfortable"),
                ("spacious", "Spacious"),
              ],
              test_id="demo-segmented",
            ),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            themed_text("Layout:", size=13.0, muted=true),
            @ui_widgets.segmented_control(
              view_mode,
              [("grid", "Grid"), ("list", "List"), ("split", "Split")],
              test_id="demo-segmented-view",
            ),
          ],
        ),
        readout_pill(
          fn() { "Density: \{density.get()} · View mode: \{view_mode.get()}" },
          test_id="segmented-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Tabs & SegmentedControl API", [
    (
      "tabs(active, items, animated?, on_change?)",
      "(Signal[String], Array[TabItem], Bool, (String) -> Unit)",
      "animated=true",
      zh_en(
        ctx, "受控标签页容器，配备全宽激活指示条与 Naive UI 方向感知左右滑动面板过渡",
        "Controlled tab container with full-width active indicator and directional sliding pane transitions",
      ),
    ),
    (
      "TabItem::new(id~, label~, content)",
      "(String, String, () -> @ui_dsl.Node)",
      "—",
      zh_en(
        ctx, "声明单个标签页 ID、标签名与懒挂载面板闭包", "Defines a tab ID, header label, and lazy content builder",
      ),
    ),
    (
      "segmented_control(selected, options, on_change?)",
      "(Signal[String], Array[(String, String)], (String) -> Unit)",
      "—",
      zh_en(
        ctx, "分段单选切换控件", "Compact pill-style segmented option switcher",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "标签页 Tabs", "Tabs & SegmentedControl"),
        subtitle=zh_en(
          ctx, "用于同级视图内容分组切换的标签页（带方向感知 120Hz 滑动过渡）与紧凑分段控制器。",
          "Keyboard-accessible Tabs with directional 120Hz sliding panels and compact SegmentedControl switchers.",
        ),
        badge="Navigation",
        test_id="page-header-tabs",
      ),
      @chrome.demo_grid([tabs_demo, segmented_demo]),
      api,
    ],
    test_id="page-tabs",
  )

  let toc = [
    (
      "tabs",
      zh_en(ctx, "方向感知滑动标签页", "Directional Sliding Tabs"),
    ),
    ("segmented", zh_en(ctx, "分段控制器", "SegmentedControl")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Navigation 2/5: Breadcrumb & Pagination (`breadcrumb`)
fn page_breadcrumb(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let active_crumb = @ui_reactive.use_signal(
    "Workspace / Kaguya / Packages / ui_widgets",
  )
  let sep_mode = @ui_reactive.use_signal("slash")
  let current_page : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1)

  let crumb_code =
    #|@ui_widgets.breadcrumb(
    #|  [
    #|    ("Workspace", fn() { ... }),
    #|    ("Kaguya", fn() { ... }),
    #|    ("Packages", fn() { ... }),
    #|    ("ui_widgets", fn() { ... }),
    #|  ],
    #|  separator="/",
    #|)

  let page_code =
    #|let page = @ui_reactive.use_signal(1)
    #|@ui_widgets.pagination(page, 12, on_change=fn(p) { ... })

  let crumb_items = [
    ("Workspace", fn() { active_crumb.set("Workspace") }),
    ("Kaguya", fn() { active_crumb.set("Workspace / Kaguya") }),
    ("Packages", fn() { active_crumb.set("Workspace / Kaguya / Packages") }),
    (
      "ui_widgets",
      fn() { active_crumb.set("Workspace / Kaguya / Packages / ui_widgets") },
    ),
  ]

  let crumb_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "层级面包屑与自定义分隔符 Breadcrumb", "Interactive Breadcrumb & Separators",
    ),
    description=zh_en(
      ctx, "展示当前页面在系统层级结构中的位置，支持点击任意祖先节点回跳及自定义分隔符（`/` 或 `>`）。",
      "Displays hierarchical path context with clickable ancestor links and customizable `/` or `>` separators.",
    ),
    code=crumb_code,
    test_id="demo-breadcrumb-pagination",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.segmented_control(
          sep_mode,
          [
            ("slash", zh_en(ctx, "斜杠 /", "Slash /")),
            ("chevron", zh_en(ctx, "箭头 >", "Chevron >")),
          ],
          test_id="breadcrumb-sep-switch",
        ),
        @ui_dsl.show(
          fn() { sep_mode.get() == "chevron" },
          fallback=fn() {
            @ui_widgets.breadcrumb(
              crumb_items,
              separator="/",
              test_id="demo-breadcrumb",
            )
          },
          fn() {
            @ui_widgets.breadcrumb(
              crumb_items,
              separator=">",
              test_id="demo-breadcrumb-chevron",
            )
          },
        ),
        readout_pill(
          fn() { "Trail location: \{active_crumb.get()}" },
          test_id="breadcrumb-readout",
        ),
      ])
    },
  )

  let pagination_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "受控分页器 Pagination", "Controlled Pagination"),
    description=zh_en(
      ctx, "与面包屑常配合使用的 1-indexed 分页控制器，实时反馈当前页与记录区间。",
      "Controlled 1-indexed page navigator with live item range calculation.",
    ),
    code=page_code,
    test_id="demo-pagination-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.pagination(current_page, 12, test_id="demo-pagination"),
        readout_pill(
          fn() {
            let p = current_page.get()
            let start = (p - 1) * 20 + 1
            let end = p * 20
            "Page \{p} of 12 · Showing items \{start}–\{end}"
          },
          test_id="pagination-readout",
        ),
      ])
    },
  )

  // Self-contained Vue Router-style Navigation Guards + LoadingBar interactive demo
  let guard_router : @ui_router.Router[String] = @ui_router.Router::new(
    "/home",
    store_key="studio_nav_guards_demo",
  )
  let guard_bar = @ui_widgets.LoadingBarController::new()
  let guard_auth = @ui_reactive.use_signal(false)
  let guard_dirty = @ui_reactive.use_signal(false)
  let trace_seq : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1)
  let guard_traces : @ui_reactive.Signal[Array[(Int32, String)]] = @ui_reactive.use_signal([
      (0, "Ready at /home · Toggle Auth or Dirty, then click a route below."),
    ],
  )
  let push_trace = fn(msg : String) -> Unit {
    let id = trace_seq.peek()
    trace_seq.set(id + 1)
    guard_traces.update(fn(arr) {
      let out : Array[(Int32, String)] = [(id, msg)]
      let limit = if arr.length() > 6 { 6 } else { arr.length() }
      for i in 0..<limit {
        out.push(arr[i])
      }
      out
    })
  }

  // Register full Vue Router guard lifecycle on the isolated mini router
  guard_router.before_leave(fn(from, to) {
    if guard_dirty.peek() {
      push_trace(
        "1. before_leave(\{from} -> \{to}) => BLOCKED (unsaved dirty form)",
      )
      false
    } else {
      push_trace("1. before_leave(\{from} -> \{to}) => Allow")
      true
    }
  })
  let unsub_before = guard_router.on_before_each(fn(from, to) {
    guard_bar.start()
    push_trace("2. on_before_each(\{from} -> \{to}) => loading_bar.start()")
    @ui_router.GuardDecision::Allow
  })
  let unsub_enter = guard_router.before_enter(fn(to) { to == "/admin" }, fn(
    from,
    to,
  ) {
    if guard_auth.peek() {
      push_trace("3. before_enter(\{from} -> \{to}) => Auth OK (Allow)")
      @ui_router.GuardDecision::Allow
    } else {
      push_trace(
        "3. before_enter(\{from} -> \{to}) => Unauthenticated -> Redirect(/login)",
      )
      @ui_router.GuardDecision::Redirect("/login")
    }
  })
  let unsub_resolve = guard_router.before_resolve(fn(from, to) {
    push_trace("4. before_resolve(\{from} -> \{to}) => Allow")
    @ui_router.GuardDecision::Allow
  })
  let unsub_after = guard_router.on_after_each(fn(from, to) {
    guard_bar.finish()
    push_trace("5. after_each(\{from} -> \{to}) => loading_bar.finish() [OK]")
  })
  let unsub_error = guard_router.on_error(fn(from, to, reason) {
    guard_bar.error()
    push_trace(
      "x. on_error(\{from} -> \{to}): \{reason} => loading_bar.error()",
    )
  })
  @ui_reactive.on_cleanup(fn() {
    unsub_before()
    unsub_enter()
    unsub_resolve()
    unsub_after()
    unsub_error()
  })

  let guards_code =
    #|let router : @ui_router.Router[String] = @ui_router.Router::new("/home", store_key="demo")
    #|let bar = @ui_widgets.LoadingBarController::new()
    #|// 1. In-component leave guard (blocks navigation when form is dirty)
    #|router.before_leave(fn(_from, _to) { !dirty.peek() })
    #|// 2. Global before_each -> start top loading bar
    #|let unsub1 = router.on_before_each(fn(_from, _to) {
    #|  bar.start()
    #|  @ui_router.GuardDecision::Allow
    #|})
    #|// 3. Per-route before_enter -> redirect /admin to /login when unauthenticated
    #|let unsub2 = router.before_enter(fn(to) { to == "/admin" }, fn(_from, _to) {
    #|  if is_auth.peek() { @ui_router.GuardDecision::Allow }
    #|  else { @ui_router.GuardDecision::Redirect("/login") }
    #|})
    #|// 4. Global before_resolve, after_each & on_error
    #|let unsub3 = router.before_resolve(fn(_from, _to) { @ui_router.GuardDecision::Allow })
    #|let unsub4 = router.on_after_each(fn(_from, _to) { bar.finish() })
    #|let unsub5 = router.on_error(fn(_from, _to, _reason) { bar.error() })

  let guards_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "Vue Router 风格路由守卫与加载条联动 Navigation Guards + LoadingBar",
      "Vue Router-Style Navigation Guards + LoadingBar",
    ),
    description=zh_en(
      ctx, "基于独立沙箱 `@ui_router.Router[String]` 完整演示 `before_leave` -> `on_before_each` -> 路由级 `before_enter`（未登录访问 `/admin` 自动重定向至 `/login`）-> `before_resolve` -> `on_after_each` / `on_error`，并实时驱动局部 `loading_bar_container` 顶部进度条（放行变绿完成，拦截变红报错）。",
      "Self-contained `@ui_router.Router[String]` sandbox demonstrating `before_leave` -> `on_before_each` -> per-route `before_enter` (redirects unauthenticated `/admin` to `/login`) -> `before_resolve` -> `on_after_each` / `on_error`, wired to a scoped `loading_bar_container`.",
    ),
    code=guards_code,
    test_id="demo-router-guards",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=14.0,
          cross_gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.switch_toggle(
              guard_auth,
              label=zh_en(ctx, "已登录 Auth", "Authenticated"),
              test_id="guard-auth-toggle",
            ),
            @ui_widgets.switch_toggle(
              guard_dirty,
              label=zh_en(
                ctx, "表单未保存 Dirty (before_leave)", "Unsaved Dirty Form (before_leave)",
              ),
              test_id="guard-dirty-toggle",
            ),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              zh_en(ctx, "首页 /home", "Home /home"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="guard-nav-home-btn",
              on_click=fn() { let _ = guard_router.push("/home") },
            ),
            @ui_widgets.button(
              zh_en(ctx, "控制台 /dashboard", "Dashboard /dashboard"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="guard-nav-dashboard-btn",
              on_click=fn() { let _ = guard_router.push("/dashboard") },
            ),
            @ui_widgets.button(
              zh_en(
                ctx, "管理后台 /admin (守卫)", "Admin /admin (Guarded)",
              ),
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="guard-nav-admin-btn",
              on_click=fn() { let _ = guard_router.push("/admin") },
            ),
            @ui_widgets.button(
              zh_en(ctx, "返回 Back", "Back"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="guard-nav-back-btn",
              on_click=fn() { let _ = guard_router.back() },
            ),
            @ui_widgets.button(
              zh_en(ctx, "清空日志", "Clear Trace"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="guard-clear-trace-btn",
              on_click=fn() { guard_traces.set([]) },
            ),
          ],
        ),
        @ui_widgets.loading_bar_container(
          guard_bar,
          height=3.0,
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad(14.0),
            @ui_dsl.gap(10.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          test_id="guard-sandbox-panel",
          [
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              justify=@ui_protocol.Justify::SpaceBetween,
              align=@ui_protocol.Align::Center,
              flex_wrap=@ui_protocol.FlexWrap::Wrap,
              gap=8.0,
              children=[
                themed_text_dyn(
                  fn() {
                    let cur = guard_router.current()
                    if ctx.is_zh() {
                      "当前路由：\{cur}"
                    } else {
                      "Active Route: \{cur}"
                    }
                  },
                  size=14.0,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  accent=true,
                  test_id="guard-current-route-readout",
                ),
                themed_text_dyn(
                  fn() {
                    let bar_st = match guard_bar.status() {
                      @ui_widgets.LoadingBarStatus::Idle => "Idle"
                      @ui_widgets.LoadingBarStatus::Loading => "Loading"
                      @ui_widgets.LoadingBarStatus::Finishing => "Finish (OK)"
                      @ui_widgets.LoadingBarStatus::Error => "Error (Blocked)"
                    }
                    let auth_st = if guard_auth.get() {
                      "Auth"
                    } else {
                      "Guest"
                    }
                    let dirty_st = if guard_dirty.get() {
                      "Dirty"
                    } else {
                      "Clean"
                    }
                    "Status: \{bar_st} · \{auth_st} · \{dirty_st}"
                  },
                  size=12.0,
                  muted=true,
                  test_id="guard-status-readout",
                ),
              ],
            ),
            @ui_dsl.column(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.pad(10.0),
                @ui_dsl.gap(4.0),
                @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
                @ui_dsl.border_dyn(fn() {
                  (1.0, @ui_dsl.use_theme().border_subtle)
                }),
              ]),
              test_id="guard-trace-log",
              children=[
                themed_text(
                  zh_en(
                    ctx, "实时守卫执行链路 Guard Trace", "Live Guard Execution Trace",
                  ),
                  size=12.0,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  muted=true,
                ),
                @ui_dsl.for_each(
                  fn() { guard_traces.get() },
                  key=fn(entry) { entry.0 },
                  fn(entry) { themed_text("• \{entry.1}", size=12.0) },
                  gap=3.0,
                ),
              ],
            ),
          ],
        ),
      ])
    },
  )

  let api = @chrome.api_table(
    ctx,
    title="Breadcrumb, Pagination & Router Guards API",
    [
      (
        "breadcrumb(items, separator?)",
        "(Array[(String, () -> Unit)], String)",
        "\"/\"",
        zh_en(
          ctx, "可点击层级面包屑路径及分隔符", "Clickable hierarchical trail with configurable separator",
        ),
      ),
      (
        "pagination(page, total_pages, on_change?)",
        "(Signal[Int32], Int32, (Int32) -> Unit)",
        "—",
        zh_en(
          ctx, "受控分页器（1-indexed）与页码变更回调", "Controlled 1-indexed page navigator with change callback",
        ),
      ),
      (
        "Router::on_before_each(fn(from, to) -> GuardDecision)",
        "((R, R) -> GuardDecision[R]) -> () -> Unit",
        "—",
        zh_en(
          ctx, "全局前置守卫，返回 Allow / Deny / Redirect(next) 及取消订阅闭包",
          "Global beforeEach guard returning Allow, Deny, or Redirect plus unsubscribe fn",
        ),
      ),
      (
        "Router::before_enter(match_to, guard)",
        "((R) -> Bool, (R, R) -> GuardDecision[R]) -> () -> Unit",
        "—",
        zh_en(
          ctx, "路由独享前置守卫，仅当目标路由满足谓词时执行鉴权或重定向",
          "Per-route beforeEnter guard running only when target matches predicate",
        ),
      ),
      (
        "Router::before_resolve / before_leave",
        "Guard Hooks",
        "—",
        zh_en(
          ctx, "全局解析守卫与组件级离开守卫（拦截未保存表单离开并自动随作用域清理）",
          "Global beforeResolve and scope-cleaned beforeLeave hooks",
        ),
      ),
      (
        "Router::on_after_each / on_error",
        "((R, R) -> Unit) / ((R, R, String) -> Unit)",
        "—",
        zh_en(
          ctx, "导航完成后置钩子与拦截/失败错误钩子（适合联动 LoadingBar finish/error）",
          "Post-navigation and error hooks ideal for driving LoadingBar finish/error",
        ),
      ),
    ],
  )

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(
          ctx, "面包屑、分页与路由守卫 Breadcrumb & Router Guards", "Breadcrumb, Pagination & Router Guards",
        ),
        subtitle=zh_en(
          ctx, "清晰的层级路径导航面包屑、受控分页器，以及完整的 Vue Router 风格导航守卫与 LoadingBar 联动沙箱。",
          "Hierarchical path trails, controlled pagination, and a full Vue Router-style navigation guards + LoadingBar sandbox.",
        ),
        badge="Navigation",
        test_id="page-header-breadcrumb",
      ),
      @chrome.demo_grid([crumb_demo, pagination_demo]),
      @chrome.demo_grid([guards_demo], single_col=true),
      api,
    ],
    test_id="page-breadcrumb",
  )

  let toc = [
    ("breadcrumb", zh_en(ctx, "层级面包屑", "Interactive Breadcrumb")),
    ("pagination", zh_en(ctx, "受控分页器", "Controlled Pagination")),
    (
      "router-guards",
      zh_en(ctx, "路由守卫联动", "Router Navigation Guards"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Navigation 3/5: Steps (`steps`)
fn page_steps(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let wizard_step : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1)
  let vertical_step : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(2)

  let steps_code =
    #|let cur_step = @ui_reactive.use_signal(1)
    #|@ui_widgets.steps(
    #|  cur_step,
    #|  [
    #|    @ui_widgets.StepItem::new(title="Configure", description="Theme & targets"),
    #|    @ui_widgets.StepItem::new(title="Build", description="Compile packages"),
    #|    @ui_widgets.StepItem::new(title="Verify", description="Headless audit"),
    #|    @ui_widgets.StepItem::new(title="Release", description="Static Native AOT"),
    #|  ],
    #|  on_step_click=fn(idx) { cur_step.set(idx) },
    #|)

  let vertical_code =
    #|@ui_widgets.steps(
    #|  step_sig,
    #|  [
    #|    @ui_widgets.StepItem::new(title="Schema Freeze", status=@ui_widgets.StepStatus::Done),
    #|    @ui_widgets.StepItem::new(title="GPU Shader Check", status=@ui_widgets.StepStatus::Error),
    #|    @ui_widgets.StepItem::new(title="Final Packaging", status=@ui_widgets.StepStatus::Pending),
    #|  ],
    #|  vertical=true,
    #|)

  let step_titles = [
    "Configure workspace targets & theme tokens", "Compile pure MoonBit packages across native + js",
    "Verify layout geometry & snapshots in HeadlessApp", "Link pure Native AOT release binary with zero bloat",
  ]

  let horizontal_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "水平四步向导 Horizontal 4-Step Wizard", "Interactive 4-Step Wizard",
    ),
    description=zh_en(
      ctx, "支持直接点击步骤节点或使用上一步 / 下一步按钮流转进度。",
      "Interactive 4-step workflow supporting Prev/Next buttons and direct step clicking.",
    ),
    code=steps_code,
    test_id="demo-steps",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        @ui_widgets.steps(
          wizard_step,
          [
            @ui_widgets.StepItem::new(
              title="Configure",
              description="Theme & targets",
            ),
            @ui_widgets.StepItem::new(
              title="Build",
              description="Compile packages",
            ),
            @ui_widgets.StepItem::new(
              title="Verify",
              description="Headless audit",
            ),
            @ui_widgets.StepItem::new(
              title="Release",
              description="Static Native AOT",
            ),
          ],
          on_step_click=fn(idx) { wizard_step.set(idx) },
          test_id="demo-steps-widget",
        ),
        readout_pill(
          fn() {
            let idx = wizard_step.get()
            let safe = if idx < 0 {
              0
            } else if idx >= step_titles.length() {
              step_titles.length() - 1
            } else {
              idx
            }
            "Step \{safe + 1}/4: \{step_titles[safe]}"
          },
          test_id="steps-readout",
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Previous",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="steps-prev-btn",
              on_click=fn() {
                wizard_step.update(fn(s) { if s > 0 { s - 1 } else { 0 } })
              },
            ),
            @ui_widgets.button(
              "Next Step",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="steps-next-btn",
              on_click=fn() {
                wizard_step.update(fn(s) { if s < 3 { s + 1 } else { 3 } })
              },
            ),
            @ui_widgets.button(
              "Reset",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="steps-reset-btn",
              on_click=fn() { wizard_step.set(0) },
            ),
          ],
        ),
      ])
    },
  )

  let vertical_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "垂直步骤条与异常状态 Vertical & Error Status", "Vertical Steps & Explicit Statuses",
    ),
    description=zh_en(
      ctx, "开启 `vertical=true` 并在 `StepItem` 上显式覆盖 `StepStatus::Done / Error / Active / Pending`。",
      "Vertical orientation with explicit per-step `StepStatus` overrides including `Error`.",
    ),
    code=vertical_code,
    test_id="demo-steps-vertical",
    fn() {
      @ui_widgets.steps(
        vertical_step,
        [
          @ui_widgets.StepItem::new(
            title="Protocol Binary Freeze",
            description="Single-source opcodes verified",
            status=@ui_widgets.StepStatus::Done,
          ),
          @ui_widgets.StepItem::new(
            title="Visual Diff Gate",
            description="Layout audit caught 1 clipped label — fixed",
            status=@ui_widgets.StepStatus::Error,
          ),
          @ui_widgets.StepItem::new(
            title="Release Static Link",
            description="Linking Native AOT executable",
            status=@ui_widgets.StepStatus::Active,
          ),
          @ui_widgets.StepItem::new(
            title="Publish Artifacts",
            description="Waiting for static link completion",
            status=@ui_widgets.StepStatus::Pending,
          ),
        ],
        vertical=true,
        on_step_click=fn(idx) { vertical_step.set(idx) },
        test_id="demo-steps-vertical-widget",
      )
    },
  )

  let api = @chrome.api_table(ctx, title="Steps API", [
    (
      "steps(current, items, vertical?, on_step_click?)",
      "(Signal[Int32], Array[StepItem], Bool, (Int32) -> Unit)",
      "vertical=false",
      zh_en(
        ctx, "水平或垂直流程步骤条，支持点击回调", "Horizontal or vertical multi-step indicator with click handler",
      ),
    ),
    (
      "StepItem::new(title~, description?, status?)",
      "(String, String, StepStatus?)",
      "None",
      zh_en(
        ctx, "声明步骤标题、描述及可选状态覆盖", "Declares a step's title, subtitle, and optional status override",
      ),
    ),
    (
      "StepStatus",
      "Pending | Active | Done | Error",
      "—",
      zh_en(
        ctx, "步骤语义状态枚举", "Explicit semantic state enum for individual steps",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "步骤条 Steps", "Steps"),
        subtitle=zh_en(
          ctx, "引导用户按顺序完成多阶段任务或展示流水线当前进度，支持水平、垂直与显式错误状态。",
          "Guides users through multi-stage workflows in horizontal or vertical layouts with explicit status overrides.",
        ),
        badge="Navigation",
        test_id="page-header-steps",
      ),
      @chrome.demo_grid([horizontal_demo, vertical_demo], single_col=true),
      api,
    ],
    test_id="page-steps",
  )

  let toc = [
    (
      "horizontal-wizard",
      zh_en(ctx, "水平四步向导", "Horizontal 4-Step Wizard"),
    ),
    (
      "vertical-steps",
      zh_en(ctx, "垂直步骤条与异常状态", "Vertical Steps"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Navigation 4/5: Desktop App Shell (`app-shell`)
fn page_app_shell(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let active_menu = @ui_reactive.use_signal("")
  let active_nav = @ui_reactive.use_signal("ws-explorer")
  let sidebar_collapsed = @ui_reactive.use_signal(false)
  let split_ratio : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(0.56)
  let last_event = @ui_reactive.use_signal(
    "Ready · Try the menubar, sidebar collapse, and split pane controls",
  )

  let shell_code =
    #|let nav = @ui_reactive.use_signal("ws-explorer")
    #|let collapsed = @ui_reactive.use_signal(false)
    #|let ratio = @ui_reactive.use_signal((0.56 : Float))
    #|@ui_dsl.column(height=@ui_protocol.Size::Px(420.0), children=[
    #|  @ui_widgets.menubar([...]),
    #|  @ui_widgets.toolbar(left=[...], right=[@ui_widgets.kbd(["Ctrl", "S"])]),
    #|  @ui_dsl.row(flex_grow=1.0, children=[
    #|    @ui_widgets.sidebar(nav, [...], collapsed~),
    #|    @ui_widgets.split_pane(ratio, fn() { ... }, fn() { ... }),
    #|  ]),
    #|  @ui_widgets.status_bar(left=[...], right=[...]),
    #|])

  let shell_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "桌面工作区壳层 Desktop Workspace Shell", "Interactive Desktop App Shell",
    ),
    description=zh_en(
      ctx, "完整组合 `menubar`、`toolbar`、可折叠 `sidebar`、可调比例 `split_pane` 与底部 `status_bar`。",
      "Full desktop skeleton composing menubar, toolbar, collapsible sidebar, split_pane, and status_bar.",
    ),
    code=shell_code,
    test_id="demo-app-shell",
    fn() {
      let menus = [
        @ui_widgets.MenubarMenu::new(id="file", label="File", [
          @ui_widgets.MenuActionItem::new(
            id="new-file",
            label="New Module",
            shortcut="Ctrl+N",
            fn() {
              active_menu.set("")
              last_event.set("Menubar: File -> New Module")
            },
          ),
          @ui_widgets.MenuActionItem::new(
            id="save-file",
            label="Save All",
            shortcut="Ctrl+S",
            fn() {
              active_menu.set("")
              last_event.set("Menubar: File -> Save All")
            },
          ),
        ]),
        @ui_widgets.MenubarMenu::new(id="view", label="View", [
          @ui_widgets.MenuActionItem::new(
            id="toggle-side",
            label="Toggle Sidebar",
            shortcut="Ctrl+B",
            fn() {
              active_menu.set("")
              sidebar_collapsed.update(fn(c) { !c })
              last_event.set("Menubar: View -> Toggle Sidebar")
            },
          ),
          @ui_widgets.MenuActionItem::new(
            id="reset-split",
            label="Reset Split Ratio",
            fn() {
              active_menu.set("")
              split_ratio.set(0.56)
              last_event.set("Menubar: View -> Reset Split Ratio (56%)")
            },
          ),
        ]),
      ]

      let sidebar_items = [
        @ui_widgets.SidebarItem::new(
          id="ws-explorer",
          label="Explorer",
          icon="F",
          section="WORKSPACE",
        ),
        @ui_widgets.SidebarItem::new(
          id="ws-search",
          label="Search",
          icon="?",
          section="WORKSPACE",
        ),
        @ui_widgets.SidebarItem::new(
          id="ws-git",
          label="Source",
          icon="G",
          badge="3",
          section="TOOLS",
        ),
        @ui_widgets.SidebarItem::new(
          id="ws-debug",
          label="Inspector",
          icon="D",
          section="TOOLS",
        ),
      ]

      let workspace_frame = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.h(410.0),
          @ui_dsl.clip_overflow(),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
          @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border) }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
        test_id="app-shell-frame",
        children=[
          @ui_widgets.menubar(menus, active_menu~, test_id="shell-demo-menubar"),
          @ui_widgets.toolbar(
            left=[
              @ui_widgets.button(
                "Toggle",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="shell-toggle-sidebar-btn",
                on_click=fn() {
                  sidebar_collapsed.update(fn(c) { !c })
                  last_event.set("Toolbar: Toggled sidebar collapse")
                },
              ),
              @ui_widgets.button(
                "Build",
                variant=@ui_widgets.ButtonVariant::Primary,
                test_id="shell-run-btn",
                on_click=fn() {
                  last_event.set("Toolbar: Triggered moon check --target all")
                  ctx.notify(
                    "Workspace build triggered",
                    variant=@ui_widgets.ToastVariant::Info,
                  )
                },
              ),
            ],
            center=[
              themed_text_dyn(
                fn() { "Active: \{active_nav.get()}" },
                size=12.5,
                weight=@ui_protocol.FontWeight::SemiBold,
              ),
            ],
            right=[@ui_widgets.kbd(["Ctrl", "B"])],
            test_id="shell-demo-toolbar",
          ),
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.h_fill(),
              @ui_dsl.flex_grow(1.0),
              @ui_dsl.shrinkable(),
              @ui_dsl.clip_overflow(),
            ]),
            children=[
              @ui_widgets.sidebar(
                active_nav,
                sidebar_items,
                collapsed=sidebar_collapsed,
                width=148.0,
                collapsed_width=48.0,
                on_select=fn(id) {
                  last_event.set("Sidebar: Switched view to \{id}")
                },
                test_id="shell-demo-sidebar",
              ),
              @ui_widgets.split_pane(
                split_ratio,
                fn() {
                  @ui_dsl.column(
                    style=@ui_dsl.Style::of([
                      @ui_dsl.w_fill(),
                      @ui_dsl.h_fill(),
                      @ui_dsl.shrinkable(),
                      @ui_dsl.clip_overflow(),
                      @ui_dsl.pad(12.0),
                      @ui_dsl.gap(10.0),
                      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
                    ]),
                    children=[
                      themed_text(
                        "Primary Editor Pane",
                        size=13.5,
                        weight=@ui_protocol.FontWeight::SemiBold,
                      ),
                      themed_text_dyn(
                        fn() {
                          let pct = (split_ratio.get() * (100.0 : Float)).to_int()
                          "Split: \{pct}% / \{100 - pct}% · Adjust via divider or buttons:"
                        },
                        size=12.0,
                        muted=true,
                        test_id="shell-split-readout",
                      ),
                      @ui_dsl.row(
                        width=@ui_protocol.Size::Fill,
                        gap=6.0,
                        cross_gap=6.0,
                        flex_wrap=@ui_protocol.FlexWrap::Wrap,
                        children=[
                          @ui_widgets.button(
                            "-10%",
                            variant=@ui_widgets.ButtonVariant::Secondary,
                            test_id="shell-split-dec-btn",
                            on_click=fn() {
                              split_ratio.update(fn(r) {
                                let next = r - (0.1 : Float)
                                if next < (0.25 : Float) {
                                  (0.25 : Float)
                                } else {
                                  next
                                }
                              })
                            },
                          ),
                          @ui_widgets.button(
                            "+10%",
                            variant=@ui_widgets.ButtonVariant::Secondary,
                            test_id="shell-split-inc-btn",
                            on_click=fn() {
                              split_ratio.update(fn(r) {
                                let next = r + (0.1 : Float)
                                if next > (0.75 : Float) {
                                  (0.75 : Float)
                                } else {
                                  next
                                }
                              })
                            },
                          ),
                        ],
                      ),
                    ],
                  )
                },
                fn() {
                  @ui_dsl.column(
                    style=@ui_dsl.Style::of([
                      @ui_dsl.w_fill(),
                      @ui_dsl.h_fill(),
                      @ui_dsl.shrinkable(),
                      @ui_dsl.clip_overflow(),
                      @ui_dsl.pad(12.0),
                      @ui_dsl.gap(8.0),
                      @ui_dsl.bg_dyn(fn() {
                        @ui_dsl.use_theme().bg_surface_secondary
                      }),
                    ]),
                    children=[
                      themed_text(
                        "Inspector Pane",
                        size=13.5,
                        weight=@ui_protocol.FontWeight::SemiBold,
                      ),
                      themed_text_dyn(
                        fn() { last_event.get() },
                        size=12.0,
                        accent=true,
                        test_id="shell-event-readout",
                      ),
                    ],
                  )
                },
                min_ratio=0.25,
                max_ratio=0.75,
                test_id="shell-demo-split",
              ),
            ],
          ),
          @ui_widgets.status_bar(
            left=[
              @ui_widgets.StatusBarItem::new(
                id="sb-branch",
                text="main",
                accent=true,
                on_click=fn() {
                  last_event.set("StatusBar: Checked git branch main")
                },
              ),
              @ui_widgets.StatusBarItem::new(id="sb-target", text="Native AOT"),
            ],
            right=[
              @ui_widgets.StatusBarItem::new(id="sb-utf8", text="UTF-8"),
              @ui_widgets.StatusBarItem::new(id="sb-hz", text="120Hz"),
            ],
            test_id="shell-demo-statusbar",
          ),
        ],
      )

      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        workspace_frame,
        readout_pill(
          fn() {
            let pct = (split_ratio.get() * (100.0 : Float)).to_int()
            let side_state = if sidebar_collapsed.get() {
              "Collapsed"
            } else {
              "Expanded"
            }
            "Sidebar: \{side_state} · View: \{active_nav.get()} · Split: \{pct}% · \{last_event.get()}"
          },
          test_id="shell-summary-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Desktop App Shell API", [
    (
      "menubar(menus, active_menu?)",
      "(Array[MenubarMenu], Signal[String])",
      "—",
      zh_en(
        ctx, "桌面顶部下拉菜单栏", "Top-level desktop application menu bar",
      ),
    ),
    (
      "toolbar(left?, center?, right?)",
      "Array[@ui_dsl.Node]",
      "[]",
      zh_en(
        ctx, "三段式对齐工具栏容器", "Three-slot aligned action toolbar",
      ),
    ),
    (
      "sidebar(active, items, collapsed?)",
      "(Signal[String], Array[SidebarItem], Signal[Bool])",
      "—",
      zh_en(
        ctx, "支持分组标题、角标与 120Hz 宽度折叠的侧边栏", "Grouped sidebar with badges and 120Hz width collapse",
      ),
    ),
    (
      "split_pane(ratio, first, second)",
      "(Signal[Float], () -> Node, () -> Node)",
      "—",
      zh_en(
        ctx, "支持最小/最大比例约束与键盘微调的双栏分割器",
        "Resizable two-pane splitter with ratio clamping and keyboard nudging",
      ),
    ),
    (
      "status_bar(left?, right?)",
      "Array[StatusBarItem]",
      "[]",
      zh_en(
        ctx, "底部可点击状态信息栏", "Bottom desktop status strip",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "应用壳层 App Shell", "App Shell"),
        subtitle=zh_en(
          ctx, "一站式桌面级工作区骨架：菜单栏、工具栏、可折叠侧边栏、分栏器与状态栏。",
          "Complete desktop workspace skeleton: menubar, toolbar, sidebar, split_pane, and status_bar.",
        ),
        badge="Desktop",
        test_id="page-header-app-shell",
      ),
      @chrome.demo_grid([shell_demo], single_col=true),
      api,
    ],
    test_id="page-app-shell",
  )

  let toc = [
    (
      "workspace-shell",
      zh_en(ctx, "桌面工作区壳层", "Desktop App Shell"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Navigation 5/5: Command Palette (`command-palette`)
fn page_command_palette(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let palette_open = @ui_reactive.use_signal(false)
  let log_seq : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1)
  let recent_logs : @ui_reactive.Signal[Array[(Int32, String)]] = @ui_reactive.use_signal([
      (0, "Ready — Open the Command Palette and execute any grouped command."),
    ],
  )

  let append_action = fn(msg : String) -> Unit {
    let next_id = log_seq.peek()
    log_seq.set(next_id + 1)
    recent_logs.update(fn(arr) {
      let out : Array[(Int32, String)] = [(next_id, msg)]
      let limit = if arr.length() > 7 { 7 } else { arr.length() }
      for i in 0..<limit {
        out.push(arr[i])
      }
      out
    })
  }

  let commands = [
    @ui_widgets.CommandItem::new(
      id="cmd-cycle-theme",
      label="Cycle Theme Preference (System / Light / Dark)",
      shortcut="Ctrl+T",
      group="Theme",
      fn() {
        ctx.cycle_theme_pref()
        append_action("Executed: Cycle Theme Preference")
      },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-preset-emerald",
      label="Switch Accent Preset -> Emerald",
      shortcut="Alt+1",
      group="Theme",
      fn() {
        ctx.set_preset(@core.StudioPreset::Emerald)
        append_action("Executed: Accent Preset -> Emerald")
      },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-preset-ocean",
      label="Switch Accent Preset -> Ocean",
      shortcut="Alt+2",
      group="Theme",
      fn() {
        ctx.set_preset(@core.StudioPreset::Ocean)
        append_action("Executed: Accent Preset -> Ocean")
      },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-preset-violet",
      label="Switch Accent Preset -> Violet",
      shortcut="Alt+3",
      group="Theme",
      fn() {
        ctx.set_preset(@core.StudioPreset::Violet)
        append_action("Executed: Accent Preset -> Violet")
      },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-toast",
      label="Dispatch Test Success Toast",
      shortcut="Ctrl+Shift+T",
      group="Actions",
      fn() {
        ctx.notify(
          "Command Palette action dispatched!",
          variant=@ui_widgets.ToastVariant::Success,
        )
        append_action("Executed: Dispatch Test Success Toast")
      },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-audit",
      label="Simulate Multi-Viewport Layout Audit",
      shortcut="Ctrl+Shift+A",
      group="Diagnostics",
      fn() {
        append_action(
          "Executed: Layout Audit -> 0 findings across 800x600 & 1280x800",
        )
      },
    ),
    @ui_widgets.CommandItem::new(
      id="cmd-clear-log",
      label="Clear Recent Command Log",
      group="Diagnostics",
      fn() {
        recent_logs.set([])
        append_action("Cleared previous command history")
      },
    ),
  ]

  let palette_code =
    #|let open = @ui_reactive.use_signal(false)
    #|let commands = [
    #|  @ui_widgets.CommandItem::new(
    #|    id="theme",
    #|    label="Cycle Theme Mode",
    #|    shortcut="Ctrl+T",
    #|    group="Theme",
    #|    fn() { ctx.cycle_theme_pref() },
    #|  ),
    #|]
    #|@ui_widgets.button("Open Palette", on_click=fn() { open.set(true) })
    #|@ui_widgets.command_palette(
    #|  open,
    #|  commands,
    #|  placeholder="Type a command...",
    #|  on_close=fn() { open.set(false) },
    #|)

  let palette_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "全局命令面板 Command Palette", "Interactive Command Palette",
    ),
    description=zh_en(
      ctx, "支持关键词实时过滤、分组动作执行与最近执行日志追踪。",
      "Filterable launcher executing real theme/toast/diagnostic actions with live execution history.",
    ),
    code=palette_code,
    test_id="demo-command-palette",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Open Command Palette",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="cmd-palette-open-btn",
              on_click=fn() { palette_open.set(true) },
            ),
            @ui_widgets.kbd(["Ctrl", "K"]),
            @ui_widgets.button(
              "Clear Log",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="cmd-palette-clear-btn",
              on_click=fn() { recent_logs.set([]) },
            ),
          ],
        ),
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad(12.0),
            @ui_dsl.gap(6.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          test_id="cmd-palette-log-box",
          children=[
            themed_text(
              "Recent Action Log",
              size=12.5,
              weight=@ui_protocol.FontWeight::SemiBold,
              muted=true,
            ),
            @ui_dsl.for_each(
              fn() { recent_logs.get() },
              key=fn(entry) { entry.0 },
              fn(entry) { themed_text("• \{entry.1}", size=13.0) },
              gap=4.0,
            ),
          ],
        ),
        @ui_widgets.command_palette(
          palette_open,
          commands,
          placeholder="Search commands (theme, preset, toast, audit)...",
          test_id="demo-cmd-palette-modal",
          on_close=fn() { palette_open.set(false) },
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Command Palette API", [
    (
      "command_palette(open, items)",
      "(Signal[Bool], Array[CommandItem])",
      "—",
      zh_en(
        ctx, "受控开关与命令集合", "Controlled visibility signal and command list",
      ),
    ),
    (
      "placeholder",
      "String",
      "\"Type a command...\"",
      zh_en(
        ctx, "顶部搜索输入框占位提示", "Search input placeholder text",
      ),
    ),
    (
      "on_close",
      "(() -> Unit)?",
      "None",
      zh_en(
        ctx, "按 Escape 或点击遮罩关闭时触发", "Invoked when dismissed",
      ),
    ),
    (
      "CommandItem::new(id~, label~, shortcut?, group?, on_run)",
      "(String, String, String, String, () -> Unit)",
      "—",
      zh_en(
        ctx, "声明单个带分组与快捷键标识的可执行命令", "Constructs a grouped command item with optional shortcut badge",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "命令面板 Command Palette", "Command Palette"),
        subtitle=zh_en(
          ctx, "键盘优先的全局搜索与快捷命令启动器。", "Keyboard-first filterable command launcher with grouped instant actions.",
        ),
        badge="Ctrl+K",
        test_id="page-header-command-palette",
      ),
      @chrome.demo_grid([palette_demo], single_col=true),
      api,
    ],
    test_id="page-command-palette",
  )

  let toc = [
    (
      "launcher",
      zh_en(ctx, "全局命令面板", "Interactive Command Palette"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}
