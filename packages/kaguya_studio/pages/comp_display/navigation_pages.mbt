///|
/// Page 6: Tabs, SegmentedControl, Breadcrumb, Pagination & Steps (`tabs-steps`)
fn page_tabs_steps(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let active_tab = @ui_reactive.use_signal("overview")
  let density = @ui_reactive.use_signal("comfortable")
  let active_crumb = @ui_reactive.use_signal("ui_widgets")
  let current_page : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1)
  let wizard_step : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1)

  let tabs_code =
    #|let active = @ui_reactive.use_signal("overview")
    #|@ui_widgets.tabs(active, [
    #|  @ui_widgets.TabItem::new(id="overview", label="Overview", fn() {
    #|    @ui_dsl.text("Declarative Run-Once UI overview.")
    #|  }),
    #|  @ui_widgets.TabItem::new(id="metrics", label="Metrics", fn() {
    #|    @ui_dsl.text("120Hz render-thread frame timing.")
    #|  }),
    #|])
    #|let density = @ui_reactive.use_signal("comfortable")
    #|@ui_widgets.segmented_control(density, [
    #|  ("compact", "Compact"),
    #|  ("comfortable", "Comfortable"),
    #|  ("spacious", "Spacious"),
    #|])

  let crumb_code =
    #|@ui_widgets.breadcrumb([
    #|  ("Workspace", fn() { ... }),
    #|  ("Packages", fn() { ... }),
    #|  ("ui_widgets", fn() { ... }),
    #|])
    #|let page = @ui_reactive.use_signal(1)
    #|@ui_widgets.pagination(page, 12)

  let steps_code =
    #|let cur_step = @ui_reactive.use_signal(1)
    #|@ui_widgets.steps(
    #|  cur_step,
    #|  [
    #|    @ui_widgets.StepItem::new(title="Configure", description="Pick theme & target"),
    #|    @ui_widgets.StepItem::new(title="Build", description="Compile MoonBit packages"),
    #|    @ui_widgets.StepItem::new(title="Verify", description="Run HeadlessApp audit"),
    #|    @ui_widgets.StepItem::new(title="Release", description="Link static Native binary"),
    #|  ],
    #|  on_step_click=fn(idx) { cur_step.set(idx) },
    #|)

  let tabs_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "标签页与分段控制器 Tabs & Segmented", "Tabs & SegmentedControl",
    ),
    description=zh_en(
      ctx, "支持键盘方向键切换与等宽全底边激活指示条；内容面板采用 Naive UI 方向感知左右滑入过渡（如 tab1 -> tab2 向左滑入，tab2 -> tab1 向右滑入），并搭配紧凑分段选择器。",
      "Keyboard-accessible Tabs featuring a full-width active bottom indicator and Naive UI directional left/right sliding pane transitions (`tab1 -> tab2` slides left; `tab2 -> tab1` slides right), paired with a reactive SegmentedControl.",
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
                    "Kaguya mounts each tab panel lazily with a snappy 120Hz enter transition.",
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
        @ui_widgets.divider(),
        @ui_dsl.row(
          gap=10.0,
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
        readout_pill(
          fn() {
            "Active tab: \{active_tab.get()} · Density: \{density.get()}"
          },
          test_id="tabs-segmented-readout",
        ),
      ])
    },
  )

  let crumb_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "面包屑与分页 Breadcrumb & Pagination", "Breadcrumb & Pagination",
    ),
    description=zh_en(
      ctx, "可点击层级路径导航与 12 页实时翻页控制器。", "Clickable breadcrumb path trail and live 12-page pagination switcher.",
    ),
    code=crumb_code,
    test_id="demo-breadcrumb-pagination",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        @ui_widgets.breadcrumb(
          [
            ("Workspace", fn() { active_crumb.set("Workspace") }),
            ("Kaguya", fn() { active_crumb.set("Workspace / Kaguya") }),
            (
              "Packages",
              fn() { active_crumb.set("Workspace / Kaguya / Packages") },
            ),
            (
              "ui_widgets",
              fn() {
                active_crumb.set("Workspace / Kaguya / Packages / ui_widgets")
              },
            ),
          ],
          separator="/",
          test_id="demo-breadcrumb",
        ),
        readout_pill(
          fn() { "Trail location: \{active_crumb.get()}" },
          test_id="breadcrumb-readout",
        ),
        @ui_widgets.divider(),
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

  let step_titles = [
    "Configure workspace targets & theme tokens", "Compile pure MoonBit packages across native + js",
    "Verify layout geometry & snapshots in HeadlessApp", "Link pure Native AOT release binary with zero bloat",
  ]

  let steps_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "四步向导 Steps Wizard", "Interactive 4-Step Wizard"),
    description=zh_en(
      ctx, "支持点击步骤节点或使用上一步/下一步按钮流转进度。",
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
        @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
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
        ]),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Navigation Primitives API", [
    (
      "tabs(active, items)",
      "(Signal[String], Array[TabItem])",
      "—",
      zh_en(
        ctx, "受控标签页容器，配备全宽激活指示条与 Naive UI 方向感知左右滑动面板过渡（tab1 -> tab2 左滑，tab2 -> tab1 右滑）",
        "Controlled tab container with full-width active indicator and Naive UI directional left/right sliding pane transitions (tab1 -> tab2 slides left; tab2 -> tab1 slides right)",
      ),
    ),
    (
      "segmented_control(selected, options)",
      "(Signal[String], Array[(String, String)])",
      "—",
      zh_en(
        ctx, "分段单选切换控件", "Compact pill-style segmented option switcher",
      ),
    ),
    (
      "breadcrumb(items, separator?)",
      "(Array[(String, () -> Unit)], String)",
      "\"/\"",
      zh_en(
        ctx, "可点击层级面包屑路径", "Clickable hierarchical trail",
      ),
    ),
    (
      "pagination(page, total_pages)",
      "(Signal[Int32], Int32)",
      "—",
      zh_en(
        ctx, "受控分页器（1-indexed）", "Controlled 1-indexed page navigator",
      ),
    ),
    (
      "steps(current, items, on_step_click?)",
      "(Signal[Int32], Array[StepItem], (Int32) -> Unit)",
      "—",
      zh_en(
        ctx, "水平或垂直流程步骤条", "Horizontal or vertical multi-step indicator",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "标签页与步骤条 Tabs & Steps", "Tabs & Steps"),
        subtitle=zh_en(
          ctx, "标签页、分段控制、面包屑、分页器与多步骤流程向导。",
          "Tabs, SegmentedControl, Breadcrumb, Pagination, and multi-step Steps wizard.",
        ),
        badge="Navigation",
        test_id="page-header-tabs-steps",
      ),
      @chrome.demo_grid([tabs_demo, crumb_demo]),
      @chrome.demo_grid([steps_demo], single_col=true),
      api,
    ],
    test_id="page-tabs-steps",
  )

  let toc = [
    (
      "tabs-segmented",
      zh_en(ctx, "标签页与分段控制", "Tabs & Segmented"),
    ),
    (
      "breadcrumb-pagination",
      zh_en(ctx, "面包屑与分页", "Breadcrumb & Pagination"),
    ),
    ("steps", zh_en(ctx, "步骤向导 Steps", "Steps Wizard")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Page 7: Desktop App Shell (`app-shell`)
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
                "Toggle Sidebar",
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
            width=@ui_protocol.Size::Fill,
            height=@ui_protocol.Size::Fill,
            flex_grow=1.0,
            children=[
              @ui_widgets.sidebar(
                active_nav,
                sidebar_items,
                collapsed=sidebar_collapsed,
                width=168.0,
                collapsed_width=52.0,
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
                      @ui_dsl.pad(14.0),
                      @ui_dsl.gap(10.0),
                      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface }),
                    ]),
                    children=[
                      themed_text(
                        "Primary Editor Pane",
                        size=14.0,
                        weight=@ui_protocol.FontWeight::SemiBold,
                      ),
                      themed_text_dyn(
                        fn() {
                          let pct = (split_ratio.get() * (100.0 : Float)).to_int()
                          "Split ratio: \{pct}% / \{100 - pct}% · Focus divider + ArrowLeft/Right or use buttons:"
                        },
                        size=12.5,
                        muted=true,
                        test_id="shell-split-readout",
                      ),
                      @ui_dsl.row(
                        gap=6.0,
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
                      @ui_dsl.pad(14.0),
                      @ui_dsl.gap(8.0),
                      @ui_dsl.bg_dyn(fn() {
                        @ui_dsl.use_theme().bg_surface_secondary
                      }),
                    ]),
                    children=[
                      themed_text(
                        "Inspector Pane",
                        size=14.0,
                        weight=@ui_protocol.FontWeight::SemiBold,
                      ),
                      themed_text_dyn(
                        fn() { last_event.get() },
                        size=12.5,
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
/// Page 8: Command Palette (`command-palette`)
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
          gap=10.0,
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
    ("launcher", zh_en(ctx, "命令面板演示", "Command Palette")),
    ("api", "API"),
  ]
  (node, toc)
}
