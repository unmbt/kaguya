///|
fn render_router_doc(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh_toc = ctx.is_zh_peek()
  let toc : Array[(String, String)] = [
    (
      "typed-router",
      bi(zh_toc, "类型安全路由与编解码", "Typed Router & Codec"),
    ),
    ("guards-outlet", bi(zh_toc, "守卫与动画出口", "Guards & Outlets")),
    ("live-demos", bi(zh_toc, "实时交互演示", "Live Interactive Demos")),
    (
      "tab-workspace",
      bi(zh_toc, "TabWorkspace 代码示例", "TabWorkspace Snippet"),
    ),
  ]

  // Demo A hoisted state: embedded mini Router[String] with codec + before_each guard
  let mini_codec : @ui_router.RouteCodec[String] = {
    encode: fn(r) { "kaguya://" + r },
    decode: fn(url) {
      let parsed = @ui_router.ParsedUrl::parse(url)
      let segs = parsed.full_segments()
      if segs.length() > 0 {
        Some(segs[0])
      } else {
        None
      }
    },
  }
  let mini_router : @ui_router.Router[String] = @ui_router.Router::new(
    "home",
    codec=mini_codec,
    store_key="docs_core_mini_router",
    max_history=16,
  )
  let block_admin : @ui_reactive.Signal[Bool] = @ui_reactive.use_signal(true)
  let guard_mode : @ui_reactive.Signal[String] = @ui_reactive.use_signal(
    "redirect",
  )
  let guard_log : @ui_reactive.Signal[String] = @ui_reactive.use_signal(
    "Allow -> kaguya://home",
  )
  mini_router.before_each(fn(_from, to) {
    if to == "admin" && block_admin.peek() {
      if guard_mode.peek() == "deny" {
        guard_log.set("GuardDecision::Deny (blocked /admin)")
        @ui_router.GuardDecision::Deny
      } else {
        guard_log.set("GuardDecision::Redirect(\"login\")")
        @ui_router.GuardDecision::Redirect("login")
      }
    } else {
      guard_log.set("GuardDecision::Allow -> kaguya://" + to)
      @ui_router.GuardDecision::Allow
    }
  })

  // Demo B hoisted state: embedded mini TabWorkspace[String] desktop tab bar
  let ws : @ui_router.TabWorkspace[String] = @ui_router.TabWorkspace::new(
    initial_tabs=["README.md", "main.mbt"],
    max_kept_alive=4,
    store_key="docs_core_mini_tabs",
  )
  let next_tab_id : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1)
  let ws_note : @ui_reactive.Signal[String] = @ui_reactive.use_signal(
    "Keep-Alive LRU active",
  )
  ws.on_before_close(fn(_idx, entry) {
    if entry.dirty {
      ws_note.set("Blocked closing dirty tab: " + entry.title)
      false
    } else {
      ws_note.set("Closed tab: " + entry.title)
      true
    }
  })

  let router_snippet =
    #|let codec : @ui_router.RouteCodec[String] = {
    #|  encode: fn(r) { "kaguya://" + r },
    #|  decode: fn(url) {
    #|    let segs = @ui_router.ParsedUrl::parse(url).full_segments()
    #|    if segs.length() > 0 { Some(segs[0]) } else { None }
    #|  },
    #|}
    #|let router = @ui_router.Router::new("home", codec~)
    #|router.before_each(fn(_from, to) {
    #|  if to == "admin" { @ui_router.GuardDecision::Redirect("login") }
    #|  else { @ui_router.GuardDecision::Allow }
    #|})
    #|@ui_router.stack_outlet(
    #|  router,
    #|  render=fn(r) { @ui_dsl.text("Route: " + r) },
    #|  enter_transition=@ui_protocol.Transition::snappy(),
    #|)

  let tab_snippet =
    #|let ws : @ui_router.TabWorkspace[String] = @ui_router.TabWorkspace::new(
    #|  initial_tabs=["README.md", "main.mbt"],
    #|  max_kept_alive=5,
    #|)
    #|ws.on_before_close(fn(_idx, entry) { !entry.dirty })
    #|@ui_router.workspace_tab_outlet(
    #|  ws,
    #|  key=fn(r) { r },
    #|  render=fn(tab) {
    #|    let edits = @ui_reactive.use_signal(0) // preserved by keep_alive!
    #|    @ui_dsl.text_dyn(fn() { "\{tab} edits=\{edits.get()}" })
    #|  },
    #|)

  let node = bi_view(ctx, fn(zh) {
    let demo_router = @chrome.demo_card(
      ctx,
      title=bi(
        zh, "迷你 Router[String] 沙盒（Push / Replace / Back / Forward + 守卫）",
        "Mini Router[String] Playground (Push / Replace / History + Guard)",
      ),
      description=bi(
        zh, "开启「拦截 Admin 路由」后点击 Push /admin，切换 Redirect 或 Deny 观察 before_each 守卫决策与 stack_outlet 动画切换。",
        "Enable Block Admin Route and click Push /admin, toggling Redirect vs Deny to see before_each guard decisions and animated stack_outlet transitions.",
      ),
      code=router_snippet,
      test_id="router-mini-demo",
      fn() {
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=8.0,
            cross_gap=8.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            align=@ui_protocol.Align::Center,
            children=[
              metric_chip(
                fn() {
                  let _ = mini_router.current()
                  "URL: " + mini_router.current_url()
                },
                accent=true,
                test_id="router-demo-url",
              ),
              metric_chip(
                fn() {
                  let len = mini_router.history_len()
                  let can_b = if mini_router.can_go_back() { "Y" } else { "N" }
                  let can_f = if mini_router.can_go_forward() {
                    "Y"
                  } else {
                    "N"
                  }
                  "hist=\{len} back=\{can_b} fwd=\{can_f}"
                },
                test_id="router-demo-history",
              ),
            ],
          ),
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=8.0,
            cross_gap=8.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            children=[
              @ui_widgets.button(
                "Push /home",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="router-demo-push-home",
                on_click=fn() { ignore(mini_router.push("home")) },
              ),
              @ui_widgets.button(
                "Push /docs",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="router-demo-push-docs",
                on_click=fn() { ignore(mini_router.push("docs")) },
              ),
              @ui_widgets.button(
                "Push /admin",
                variant=@ui_widgets.ButtonVariant::Primary,
                test_id="router-demo-push-admin",
                on_click=fn() { ignore(mini_router.push("admin")) },
              ),
              @ui_widgets.button(
                "Replace /settings",
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="router-demo-replace-settings",
                on_click=fn() { ignore(mini_router.replace("settings")) },
              ),
              @ui_widgets.button(
                bi(zh, "← 后退", "← Back"),
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="router-demo-back",
                on_click=fn() { ignore(mini_router.back()) },
              ),
              @ui_widgets.button(
                bi(zh, "前进 →", "Forward →"),
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="router-demo-forward",
                on_click=fn() { ignore(mini_router.forward()) },
              ),
            ],
          ),
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=12.0,
            cross_gap=8.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            align=@ui_protocol.Align::Center,
            children=[
              @ui_widgets.switch_toggle(
                block_admin,
                label=bi(zh, "拦截 /admin 路由", "Block Admin Route"),
                test_id="router-demo-guard-toggle",
              ),
              @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
                toggle_chip(
                  "Redirect",
                  fn() { guard_mode.get() == "redirect" },
                  test_id="router-demo-mode-redirect",
                  on_click=fn() { guard_mode.set("redirect") },
                ),
                toggle_chip(
                  "Deny",
                  fn() { guard_mode.get() == "deny" },
                  test_id="router-demo-mode-deny",
                  on_click=fn() { guard_mode.set("deny") },
                ),
              ]),
            ],
          ),
          doc_text_dyn(
            fn() {
              bi(zh, "守卫事件: ", "Guard decision: ") + guard_log.get()
            },
            size=12.0,
            muted=true,
            test_id="router-demo-guard-log",
          ),
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad(12.0),
              @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
              @ui_dsl.border_dyn(fn() {
                (1.0, @ui_dsl.use_theme().border_subtle)
              }),
              @ui_dsl.animate(@ui_dsl.theme_transition()),
            ]),
            children=[
              @ui_router.stack_outlet(
                mini_router,
                enter_transition=@ui_protocol.Transition::snappy(),
                enter_tx=12.0,
                render=fn(r) {
                  @ui_dsl.column(gap=4.0, children=[
                    doc_text(
                      bi(
                        zh, "stack_outlet 当前视图: /", "stack_outlet active view: /",
                      ) +
                      r,
                      size=13.5,
                      weight=@ui_protocol.FontWeight::SemiBold,
                      accent=true,
                    ),
                    doc_text(
                      match r {
                        "login" =>
                          bi(
                            zh, "已由 before_each 守卫重定向至登录页。",
                            "Redirected here by the before_each navigation guard.",
                          )
                        "admin" =>
                          bi(
                            zh, "守卫已放行，正在访问管理员控制台。",
                            "Guard allowed entry into the Admin Console.",
                          )
                        "settings" =>
                          bi(
                            zh, "通过 replace() 替换当前历史栈顶条目。",
                            "Replaced the current history stack top via replace().",
                          )
                        _ =>
                          bi(
                            zh, "由 Router[String] 驱动的 120Hz 进场视图。",
                            "120Hz animated outlet view driven by Router[String].",
                          )
                      },
                      size=12.0,
                      muted=true,
                    ),
                  ])
                },
              ),
            ],
          ),
        ])
      },
    )

    let demo_tabs = @chrome.demo_card(
      ctx,
      title=bi(
        zh, "TabWorkspace 桌面多标签工作区（Pin / Dirty / Keep-Alive）",
        "TabWorkspace Desktop Tab Bar (Pin / Dirty / Keep-Alive)",
      ),
      description=bi(
        zh, "在标签页内点击「本地计数 +1」后切换其他标签再切回，workspace_tab_outlet 会通过 keep_alive 完整保留每个标签的局部状态；标脏的标签默认受 on_before_close 保护。",
        "Increment a tab's local counter, switch tabs, and return—workspace_tab_outlet preserves per-tab state via keep_alive. Dirty tabs are protected by on_before_close.",
      ),
      code=tab_snippet,
      test_id="router-tabs-demo",
      fn() {
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=6.0,
            cross_gap=6.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            children=[
              @ui_widgets.button(
                bi(zh, "+ 新建标签", "+ Open Tab"),
                variant=@ui_widgets.ButtonVariant::Primary,
                test_id="router-tab-open",
                on_click=fn() {
                  let n = next_tab_id.peek()
                  next_tab_id.set(n + 1)
                  let name = "note_\{n}.mbt"
                  ignore(ws.open_tab(name, title=name))
                  ws_note.set("Opened " + name)
                },
              ),
              @ui_widgets.button(
                bi(zh, "固定/取消固定", "Pin / Unpin"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="router-tab-pin",
                on_click=fn() {
                  let idx = ws.active_index.peek()
                  if idx >= 0 {
                    if ws.is_pinned(idx) {
                      ignore(ws.unpin_tab(idx))
                      ws_note.set("Unpinned active tab")
                    } else {
                      ignore(ws.pin_tab(idx))
                      ws_note.set("Pinned active tab (immune to LRU)")
                    }
                  }
                },
              ),
              @ui_widgets.button(
                bi(zh, "切换脏状态", "Toggle Dirty"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="router-tab-dirty",
                on_click=fn() {
                  let idx = ws.active_index.peek()
                  if idx >= 0 {
                    let next_dirty = !ws.is_tab_dirty(idx)
                    ignore(ws.set_tab_dirty(idx, next_dirty))
                    ws_note.set(
                      if next_dirty {
                        "Marked active tab dirty"
                      } else {
                        "Cleared dirty flag"
                      },
                    )
                  }
                },
              ),
              @ui_widgets.button(
                bi(zh, "关闭当前", "Close Active"),
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="router-tab-close",
                on_click=fn() {
                  let idx = ws.active_index.peek()
                  if idx >= 0 {
                    ignore(ws.close_tab(idx))
                  }
                },
              ),
              @ui_widgets.button(
                bi(zh, "强制关闭", "Force Close"),
                variant=@ui_widgets.ButtonVariant::Danger,
                test_id="router-tab-force-close",
                on_click=fn() {
                  let idx = ws.active_index.peek()
                  if idx >= 0 {
                    ignore(ws.close_tab(idx, force=true))
                    ws_note.set("Force-closed active tab")
                  }
                },
              ),
            ],
          ),
          // Tab strip built with for_each over stable route key
          @ui_dsl.for_each(
            fn() { ws.tabs.get() },
            key=fn(r) { r },
            direction=@ui_protocol.Direction::Row,
            gap=6.0,
            test_id="router-tab-strip",
            fn(tab_route) {
              let is_active = fn() -> Bool {
                match ws.active_route() {
                  Some(cur) => cur == tab_route
                  None => false
                }
              }
              let tab_label = fn() -> String {
                let entries = ws.entries.get()
                for e in entries {
                  if e.route == tab_route {
                    let pin_mark = if e.pinned { "[Pin] " } else { "" }
                    let dirty_mark = if e.dirty { " •" } else { "" }
                    return pin_mark + e.title + dirty_mark
                  }
                }
                tab_route
              }
              let t0 = @ui_dsl.use_theme_peek()
              let act0 = @ui_reactive.untracked(is_active)
              let lbl = @ui_dsl.text_dyn(
                tab_label,
                size=12.0,
                weight=@ui_protocol.FontWeight::Medium,
                color=if act0 { t0.text_on_accent } else { t0.text_primary },
                animate=@ui_protocol.Transition::snappy(),
              )
              @ui_dsl.bind_text_style(lbl, fn() {
                let t = @ui_dsl.use_theme()
                let act = is_active()
                {
                  font_size: 12.0,
                  weight: if act {
                    @ui_protocol.FontWeight::SemiBold
                  } else {
                    @ui_protocol.FontWeight::Medium
                  },
                  color: if act {
                    t.text_on_accent
                  } else {
                    t.text_primary
                  },
                  align: @ui_protocol.TextAlign::Center,
                  monospace: false,
                }
              })
              let pill = @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.pad_xy(10.0, 6.0),
                  @ui_dsl.align(@ui_protocol.Align::Center),
                  @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                  @ui_dsl.bg_dyn(fn() {
                    let t = @ui_dsl.use_theme()
                    if is_active() {
                      t.accent_primary
                    } else {
                      t.bg_surface_secondary
                    }
                  }),
                  @ui_dsl.border_dyn(fn() {
                    let t = @ui_dsl.use_theme()
                    if is_active() {
                      (1.0, t.accent_primary)
                    } else {
                      (1.0, t.border_subtle)
                    }
                  }),
                  @ui_dsl.animate(@ui_protocol.Transition::snappy()),
                ]),
                test_id="router-tab-pill-" + tab_route,
                children=[lbl],
              )
              bind_chip_click(pill, "Activate tab " + tab_route, is_active, fn() {
                let list = ws.tabs.peek()
                for i in 0..<list.length() {
                  if list[i] == tab_route {
                    ignore(ws.activate_tab(i))
                    ws_note.set("Activated " + tab_route)
                    break
                  }
                }
              })
            },
          ),
          // Keep-alive tab content outlet
          @ui_dsl.column(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.pad(12.0),
              @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
              @ui_dsl.border_dyn(fn() {
                (1.0, @ui_dsl.use_theme().border_subtle)
              }),
              @ui_dsl.animate(@ui_dsl.theme_transition()),
            ]),
            children=[
              @ui_dsl.show(fn() { ws.tabs.get().is_empty() }, fn() {
                doc_text(
                  bi(
                    zh, "当前没有打开的标签，点击「+ 新建标签」创建工作区标签。",
                    "No open tabs. Click + Open Tab to open a workspace tab.",
                  ),
                  size=12.5,
                  muted=true,
                  test_id="router-tab-empty",
                )
              }),
              @ui_router.workspace_tab_outlet(ws, key=fn(r) { r }, render=fn(
                tab_name,
              ) {
                let local_edits : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(
                  0,
                )
                @ui_dsl.row(
                  width=@ui_protocol.Size::Fill,
                  gap=10.0,
                  align=@ui_protocol.Align::Center,
                  justify=@ui_protocol.Justify::SpaceBetween,
                  flex_wrap=@ui_protocol.FlexWrap::Wrap,
                  children=[
                    @ui_dsl.column(gap=2.0, children=[
                      doc_text(
                        tab_name,
                        size=13.5,
                        weight=@ui_protocol.FontWeight::SemiBold,
                        accent=true,
                      ),
                      doc_text_dyn(
                        fn() {
                          bi(
                            zh, "标签内保留状态（Keep-Alive 计数）: ",
                            "Preserved local tab counter: ",
                          ) +
                          "\{local_edits.get()}"
                        },
                        size=12.0,
                        muted=true,
                      ),
                    ]),
                    @ui_widgets.button(
                      bi(zh, "本地计数 +1", "Local +1"),
                      variant=@ui_widgets.ButtonVariant::Secondary,
                      test_id="router-tab-local-inc-" + tab_name,
                      on_click=fn() { local_edits.update(fn(v) { v + 1 }) },
                    ),
                  ],
                )
              }),
            ],
          ),
          doc_text_dyn(
            fn() {
              bi(zh, "工作区状态: ", "Workspace status: ") + ws_note.get()
            },
            size=12.0,
            muted=true,
            test_id="router-tab-status",
          ),
        ])
      },
    )

    @chrome.page_animated_shell(test_id="doc-page-router", [
      @chrome.page_header(
        title=bi(zh, "路由与多标签工作区", "Router & TabWorkspace"),
        subtitle=bi(
          zh, "强类型 ADT 路由栈、URL Deep Link 编解码、同步/异步导航守卫、动画出口与 Keep-Alive 多标签工作区。",
          "Strongly-typed ADT route stacks, URL deep-link codecs, sync/async navigation guards, animated stack outlets, and keep-alive tab workspaces.",
        ),
        badge="ui_router",
        test_id="doc-router-header",
      ),
      @chrome.doc_h2(bi(zh, "核心路由原语", "Core Routing Primitives")),
      @chrome.doc_p(
        bi(
          zh, "ui_router 以类型安全的路由枚举或字符串为历史栈核心，通过 RouteCodec 双向映射系统 Deep Link URL，并天然与 Dev HMR 状态槽位和 MCP 可撤销导航集成。",
          "ui_router models history stacks with strongly-typed MoonBit enums or strings, maps OS Deep Links via RouteCodec, and integrates natively with Dev HMR state slots and undoable MCP navigation.",
        ),
      ),
      @chrome.doc_kv_list([
        (
          "Router[R]",
          bi(
            zh, "维护最大深度可控的历史栈（push / replace / back / forward / navigate_url），自动在 Dev HMR 下保留历史位置。",
            "Manages bounded history stacks (push / replace / back / forward / navigate_url) while surviving Dev HMR.",
          ),
        ),
        (
          "RouteCodec[R]",
          bi(
            zh, "定义 encode / decode 双向编解码器，将应用内路由与 app:// Deep Link URL 互转。",
            "Bidirectional encode / decode codec mapping typed routes to and from app:// deep-link URLs.",
          ),
        ),
        (
          "before_each / GuardDecision",
          bi(
            zh, "支持 Allow / Deny / Redirect(route) 三态决策，以及绑定组件作用域自动清理的 before_leave。",
            "Supports Allow / Deny / Redirect(route) navigation guards plus scope-bound before_leave hooks.",
          ),
        ),
        (
          "stack_outlet",
          bi(
            zh, "根据当前路由挂载视图，并借助 120Hz 渲染线程过渡驱动进场与延迟退场清理。",
            "Mounts the active route view with 120Hz render-thread enter transitions and deferred exit disposal.",
          ),
        ),
        (
          "TabWorkspace[R]",
          bi(
            zh, "面向桌面 IDE / 浏览器式多标签工作区：支持固定（Pin）、脏标志（Dirty）、关闭拦截与 Keep-Alive LRU 保活。",
            "Desktop multi-tab workspace supporting pinning, dirty indicators, close guards, and keep-alive LRU eviction.",
          ),
        ),
      ]),
      @chrome.doc_h2(bi(zh, "实时交互演示", "Live Interactive Demos")),
      @chrome.demo_grid([demo_router, demo_tabs]),
      @chrome.doc_callout(
        title=bi(
          zh, "提示：current() vs current_url()", "Tip: Reactive current() vs Non-Reactive current_url()",
        ),
        body=bi(
          zh, "在 text_dyn 或 use_effect 中需要订阅路由变化时，请调用 router.current()（或先读取 router.current() 再调用 current_url()），因为 current_url() 内部读取的是无追踪的 current_peek()。",
          "Inside text_dyn or use_effect, call router.current() to register a reactive dependency—current_url() reads current_peek() internally.",
        ),
        variant=@ui_widgets.AlertVariant::Info,
      ),
    ])
  })
  (node, toc)
}
