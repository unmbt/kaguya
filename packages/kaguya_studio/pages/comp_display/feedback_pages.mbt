///|
/// Feedback 1/7: Modal & AlertDialog (`modal`)
fn page_modal(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let center_modal_open = @ui_reactive.use_signal(false)
  let cursor_modal_open = @ui_reactive.use_signal(false)
  let modal_status = @ui_reactive.use_signal("No modal opened yet")

  let alert_dialog_open = @ui_reactive.use_signal(false)
  let delete_count : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let alert_status = @ui_reactive.use_signal("Waiting for confirmation flow")

  let modal_code =
    #|let open = @ui_reactive.use_signal(false)
    #|@ui_widgets.button("Open Cursor Modal", on_click=fn() { open.set(true) })
    #|@ui_widgets.modal(
    #|  open,
    #|  title="Draggable Spring Modal",
    #|  animation=@ui_widgets.ModalAnimation::FromCursor,
    #|  draggable=true, // Drag title bar freely, clamped to all 4 viewport edges
    #|  on_close=fn() { open.set(false) },
    #|  children=fn() { [@ui_dsl.text("Drag title bar or click the hoverable close button.")] },
    #|)

  let alert_dialog_code =
    #|let confirm_open = @ui_reactive.use_signal(false)
    #|@ui_widgets.alert_dialog(
    #|  confirm_open,
    #|  title="Purge Build Cache?",
    #|  description="This permanently removes cached native artifacts.",
    #|  confirm_label="Delete Cache",
    #|  destructive=true,
    #|  on_confirm=fn() { confirm_open.set(false) },
    #|  on_cancel=fn() { confirm_open.set(false) },
    #|)

  let modal_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "可拖拽模态框 Modal (FromCenter / FromCursor)", "Draggable Modal (FromCenter / FromCursor)",
    ),
    description=zh_en(
      ctx, "支持从视口中心或触发光标位置展开并在关闭时沿原轨迹反向回弹；默认启用可拖拽标题栏（四边贴紧视窗边界限制，`draggable=true`）；按下 `Esc` 可直接关闭最顶层弹窗，`Tab` / `Shift+Tab` 会将键盘焦点平滑锁定在对话框内部。",
      "120Hz FromCenter and FromCursor spring open/reverse-close animations with a draggable title bar clamped to all 4 viewport edges (`draggable=true`); pressing `Esc` closes the topmost modal and `Tab` / `Shift+Tab` cleanly traps keyboard focus inside.",
    ),
    code=modal_code,
    test_id="demo-modal",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Open FromCenter Modal",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="open-modal-center-btn",
              on_click=fn() {
                center_modal_open.set(true)
                modal_status.set("Opened FromCenter modal")
              },
            ),
            @ui_widgets.button(
              "Open FromCursor Modal",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="open-modal-cursor-btn",
              on_click=fn() {
                cursor_modal_open.set(true)
                modal_status.set("Opened FromCursor modal")
              },
            ),
          ],
        ),
        readout_pill(
          fn() { modal_status.get() },
          test_id="modal-status-readout",
        ),
        @ui_widgets.modal(
          center_modal_open,
          title="Center-Origin Modal",
          width=420.0,
          animation=@ui_widgets.ModalAnimation::FromCenter,
          test_id="demo-modal-center",
          on_close=fn() {
            center_modal_open.set(false)
            modal_status.set("Closed FromCenter modal")
          },
          children=fn() {
            [
              themed_text(
                "This dialog scales gently from the viewport center and reverses cleanly on dismiss.",
                size=13.5,
              ),
              @ui_dsl.row(
                width=@ui_protocol.Size::Fill,
                justify=@ui_protocol.Justify::End,
                gap=8.0,
                children=[
                  @ui_widgets.button(
                    "Close",
                    variant=@ui_widgets.ButtonVariant::Primary,
                    test_id="modal-center-close-btn",
                    on_click=fn() {
                      center_modal_open.set(false)
                      modal_status.set("Dismissed FromCenter modal via button")
                    },
                  ),
                ],
              ),
            ]
          },
        ),
        @ui_widgets.modal(
          cursor_modal_open,
          title="Cursor-Origin Modal",
          width=420.0,
          animation=@ui_widgets.ModalAnimation::FromCursor,
          test_id="demo-modal-cursor",
          on_close=fn() {
            cursor_modal_open.set(false)
            modal_status.set("Closed FromCursor modal")
          },
          children=fn() {
            [
              themed_text(
                "Zooms directly out of the triggering pointer click coordinates on the render thread.",
                size=13.5,
              ),
              @ui_dsl.row(
                width=@ui_protocol.Size::Fill,
                justify=@ui_protocol.Justify::End,
                gap=8.0,
                children=[
                  @ui_widgets.button(
                    "Got It",
                    variant=@ui_widgets.ButtonVariant::Primary,
                    test_id="modal-cursor-close-btn",
                    on_click=fn() {
                      cursor_modal_open.set(false)
                      modal_status.set("Dismissed FromCursor modal via button")
                    },
                  ),
                ],
              ),
            ]
          },
        ),
      ])
    },
  )

  let alert_dialog_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "破坏性确认框 AlertDialog", "Destructive AlertDialog",
    ),
    description=zh_en(
      ctx, "用于不可逆破坏性操作前的二次确认流程（带语义 `destructive=true` 样式与明确确认/取消回调）。",
      "Confirmation gate for irreversible destructive operations with semantic destructive styling.",
    ),
    code=alert_dialog_code,
    test_id="demo-alert-dialog",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.button(
          "Delete Workspace Cache",
          variant=@ui_widgets.ButtonVariant::Danger,
          destructive=true,
          test_id="open-alert-dialog-btn",
          on_click=fn() { alert_dialog_open.set(true) },
        ),
        readout_pill(
          fn() {
            "\{alert_status.get()} · Confirmed count: \{delete_count.get()}"
          },
          test_id="alert-dialog-readout",
        ),
        @ui_widgets.alert_dialog(
          alert_dialog_open,
          title="Delete Workspace Cache?",
          description="Cached intermediate artifacts will be removed and rebuilt on the next run.",
          confirm_label="Delete Cache",
          cancel_label="Cancel",
          destructive=true,
          test_id="demo-alert-dialog-overlay",
          on_confirm=fn() {
            alert_dialog_open.set(false)
            delete_count.update(fn(c) { c + 1 })
            alert_status.set("Confirmed destructive action")
            ctx.notify(
              "Workspace cache purged",
              variant=@ui_widgets.ToastVariant::Danger,
            )
          },
          on_cancel=fn() {
            alert_dialog_open.set(false)
            alert_status.set("Cancelled destructive action")
          },
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Modal & AlertDialog API", [
    (
      "modal(open, title?, width?, animation?, draggable?)",
      "(Signal[Bool], String, Float, ModalAnimation, Bool)",
      "FromCursor / true",
      zh_en(
        ctx, "全视口居中模态框，支持 FromCursor / FromCenter 弹簧动效与可拖拽标题栏",
        "Viewport modal with FromCursor / FromCenter spring motion and draggable title bar",
      ),
    ),
    (
      "draggable / close_on_backdrop",
      "Bool / Bool",
      "true / true",
      zh_en(
        ctx, "标题栏四边边界限位拖拽及点击遮罩关闭控制", "Enables 4-edge viewport-clamped dragging and backdrop-click dismissal",
      ),
    ),
    (
      "alert_dialog(open, title~, description~, destructive?)",
      "(Signal[Bool], String, String, Bool)",
      "false",
      zh_en(
        ctx, "带确认/取消回调的语义确认对话框", "Confirmation dialog with confirm/cancel callbacks",
      ),
    ),
  ])

  let pg_modal_open = @ui_reactive.use_signal(false)
  let pg_modal_anim = @ui_reactive.use_signal("cursor")
  let pg_modal_width = @ui_reactive.use_signal("standard")
  let pg_modal_draggable = @ui_reactive.use_signal(true)
  let pg_modal_backdrop = @ui_reactive.use_signal(true)

  let modal_playground = @chrome.props_playground(
    ctx,
    title=zh_en(ctx, "交互式属性演练场", "Interactive Props Playground"),
    description=zh_en(
      ctx, "实时配置 Modal 的入场轨迹（FromCursor / FromCenter）、宽度、可拖拽与点击遮罩关闭，然后点击按钮预览。",
      "Configure Modal animation origin, width, draggable title bar, and backdrop dismissal, then launch live.",
    ),
    test_id="playground-modal",
    code_fn=fn() {
      let a_expr = if pg_modal_anim.get() == "center" {
        "@ui_widgets.ModalAnimation::FromCenter"
      } else {
        "@ui_widgets.ModalAnimation::FromCursor"
      }
      let w_expr = match pg_modal_width.get() {
        "compact" => "360.0"
        "wide" => "540.0"
        _ => "440.0"
      }
      "@ui_widgets.modal(open, title=\"Playground Modal\", width=\{w_expr}, animation=\{a_expr}, draggable=\{pg_modal_draggable.get()}, close_on_backdrop=\{pg_modal_backdrop.get()}, children=fn() { ... })"
    },
    controls=fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.segmented_control(
              pg_modal_anim,
              [("cursor", "FromCursor"), ("center", "FromCenter")],
              test_id="playground-modal-anim",
            ),
            @ui_widgets.segmented_control(
              pg_modal_width,
              [("compact", "360px"), ("standard", "440px"), ("wide", "540px")],
              test_id="playground-modal-width",
            ),
            @ui_widgets.switch_toggle(
              pg_modal_draggable,
              label="draggable",
              test_id="playground-modal-draggable",
            ),
            @ui_widgets.switch_toggle(
              pg_modal_backdrop,
              label="close_on_backdrop",
              test_id="playground-modal-backdrop",
            ),
          ],
        ),
      ])
    },
    preview=fn() {
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=10.0,
        align=@ui_protocol.Align::Center,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          @ui_widgets.button(
            zh_en(ctx, "打开演练弹窗", "Open Playground Modal"),
            variant=@ui_widgets.ButtonVariant::Primary,
            test_id="playground-modal-open-btn",
            on_click=fn() { pg_modal_open.set(true) },
          ),
          readout_pill(
            fn() {
              if pg_modal_open.get() {
                "Modal: Open"
              } else {
                "Modal: Closed"
              }
            },
            test_id="playground-modal-readout",
          ),
          @ui_dsl.for_each(
            fn() {
              [
                (
                  pg_modal_anim.get(),
                  pg_modal_width.get(),
                  pg_modal_draggable.get(),
                  pg_modal_backdrop.get(),
                ),
              ]
            },
            key=fn(p) { "\{p.0}-\{p.1}-\{p.2}-\{p.3}" },
            fn(p) {
              let animation = if p.0 == "center" {
                @ui_widgets.ModalAnimation::FromCenter
              } else {
                @ui_widgets.ModalAnimation::FromCursor
              }
              let width : Float = match p.1 {
                "compact" => 360.0
                "wide" => 540.0
                _ => 440.0
              }
              @ui_widgets.modal(
                pg_modal_open,
                title=zh_en(ctx, "属性演练弹窗", "Playground Modal"),
                width~,
                animation~,
                draggable=p.2,
                close_on_backdrop=p.3,
                test_id="playground-modal-live",
                on_close=fn() { pg_modal_open.set(false) },
                children=fn() {
                  [
                    themed_text(
                      zh_en(
                        ctx, "当前参数已实时生效：支持拖拽标题栏、点击遮罩（按配置）与 Esc 关闭。",
                        "Active props applied live: drag title bar, click backdrop (per toggle), or press Esc.",
                      ),
                      size=13.0,
                    ),
                    @ui_dsl.row(
                      width=@ui_protocol.Size::Fill,
                      justify=@ui_protocol.Justify::End,
                      children=[
                        @ui_widgets.button(
                          zh_en(ctx, "关闭", "Close"),
                          variant=@ui_widgets.ButtonVariant::Primary,
                          test_id="playground-modal-close-btn",
                          on_click=fn() { pg_modal_open.set(false) },
                        ),
                      ],
                    ),
                  ]
                },
              )
            },
          ),
        ],
      )
    },
  )

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "模态框 Modal", "Modal & AlertDialog"),
        subtitle=zh_en(
          ctx, "120Hz 弹簧模态对话框与破坏性操作二次确认框，原生支持可拖拽标题栏、Esc 关闭与 Tab 焦点陷阱。",
          "120Hz spring Modals and destructive AlertDialogs with draggable title bars, Esc dismissal, and Tab focus trapping.",
        ),
        badge="Overlays",
        test_id="page-header-modal",
      ),
      modal_playground,
      @chrome.demo_grid([modal_demo, alert_dialog_demo]),
      api,
    ],
    test_id="page-modal",
  )

  let toc = [
    ("modal", zh_en(ctx, "可拖拽模态框 Modal", "Draggable Modal")),
    (
      "alert-dialog",
      zh_en(ctx, "破坏性确认框 AlertDialog", "AlertDialog"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Feedback 2/7: Drawer (`drawer`)
fn page_drawer(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let top_drawer_open = @ui_reactive.use_signal(false)
  let left_drawer_open = @ui_reactive.use_signal(false)
  let right_drawer_open = @ui_reactive.use_signal(false)
  let bottom_drawer_open = @ui_reactive.use_signal(false)
  let maskless_open = @ui_reactive.use_signal(false)
  let maskless_pings : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let drawer_status = @ui_reactive.use_signal(
    zh_en(
      ctx, "选择任意方向体验双向滑入滑出与遮罩点击关闭", "Select any edge to preview bidirectional slide & mask dismissal",
    ),
  )

  let drawer_code =
    #|let open = @ui_reactive.use_signal(false)
    #|@ui_widgets.drawer(
    #|  open,
    #|  title="Top Command Drawer",
    #|  side=@ui_widgets.DrawerSide::Top, // Top | Right | Bottom | Left
    #|  size=240.0,
    #|  show_mask=true,
    #|  mask_closable=true,
    #|  close_on_esc=true,
    #|  on_close=fn() { open.set(false) },
    #|  children=fn() { [@ui_dsl.text("Bidirectional slide-in/out with dimmed clickable mask.")] },
    #|)

  let maskless_code =
    #|let open = @ui_reactive.use_signal(false)
    #|@ui_widgets.drawer(
    #|  open,
    #|  title="Floating Inspector",
    #|  side=@ui_widgets.DrawerSide::Right,
    #|  size=300.0,
    #|  show_mask=false,
    #|  mask_closable=false,
    #|  on_close=fn() { open.set(false) },
    #|  children=fn() { [@ui_dsl.text("Keep interacting with the page while open!")] },
    #|)

  let directional_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "四向滑出抽屉 Drawer (Top / Right / Bottom / Left)", "Directional Slide-Over Drawer (4 Edges)",
    ),
    description=zh_en(
      ctx, "支持顶部、右侧、底部、左侧四个方向双向 120Hz 滑入/滑出，默认附带半透明可点击关闭遮罩（`show_mask=true, mask_closable=true`）；按下 `Esc` 可关闭最顶层抽屉，且 `Tab` / `Shift+Tab` 自动将焦点约束在当前抽屉内。",
      "Slide-over sheets anchoring to Top, Right, Bottom, or Left edges with bidirectional 120Hz enter/exit motion and clickable mask (`show_mask=true, mask_closable=true`); pressing `Esc` closes the topmost drawer while `Tab` / `Shift+Tab` traps focus cleanly inside.",
    ),
    code=drawer_code,
    test_id="demo-drawer",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              zh_en(ctx, "顶部滑出", "Slide Top"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="open-drawer-top-btn",
              on_click=fn() {
                top_drawer_open.set(true)
                drawer_status.set(
                  zh_en(
                    ctx, "已打开顶部抽屉 (DrawerSide::Top · 点击遮罩或 Esc 关闭)",
                    "Opened Top drawer (DrawerSide::Top · click mask or press Esc)",
                  ),
                )
              },
            ),
            @ui_widgets.button(
              zh_en(ctx, "右侧滑出", "Slide Right"),
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="open-drawer-right-btn",
              on_click=fn() {
                right_drawer_open.set(true)
                drawer_status.set(
                  zh_en(
                    ctx, "已打开右侧抽屉 (DrawerSide::Right)", "Opened Right drawer (DrawerSide::Right)",
                  ),
                )
              },
            ),
            @ui_widgets.button(
              zh_en(ctx, "底部滑出", "Slide Bottom"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="open-drawer-bottom-btn",
              on_click=fn() {
                bottom_drawer_open.set(true)
                drawer_status.set(
                  zh_en(
                    ctx, "已打开底部抽屉 (DrawerSide::Bottom)", "Opened Bottom drawer (DrawerSide::Bottom)",
                  ),
                )
              },
            ),
            @ui_widgets.button(
              zh_en(ctx, "左侧滑出", "Slide Left"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="open-drawer-left-btn",
              on_click=fn() {
                left_drawer_open.set(true)
                drawer_status.set(
                  zh_en(
                    ctx, "已打开左侧抽屉 (DrawerSide::Left)", "Opened Left drawer (DrawerSide::Left)",
                  ),
                )
              },
            ),
          ],
        ),
        readout_pill(
          fn() { drawer_status.get() },
          test_id="drawer-status-readout",
        ),
        @ui_widgets.drawer(
          top_drawer_open,
          title=zh_en(ctx, "顶部公告与快捷面板", "Top Command Drawer"),
          side=@ui_widgets.DrawerSide::Top,
          size=220.0,
          show_mask=true,
          mask_closable=true,
          close_on_esc=true,
          test_id="demo-drawer-top",
          on_close=fn() {
            top_drawer_open.set(false)
            drawer_status.set(
              zh_en(ctx, "已关闭顶部抽屉", "Closed Top drawer"),
            )
          },
          children=fn() {
            [
              themed_text(
                zh_en(
                  ctx, "从视口顶部平滑滑入，并在关闭时沿顶部边缘反向滑出；点击暗色遮罩区域或按 Esc 均可直接关闭。",
                  "Slides smoothly down from the top edge and reverses upward on dismiss; click the dimmed mask or press Esc to close.",
                ),
                size=13.5,
              ),
              @ui_dsl.row(gap=8.0, children=[
                @ui_widgets.button(
                  zh_en(ctx, "关闭抽屉", "Close Drawer"),
                  variant=@ui_widgets.ButtonVariant::Primary,
                  on_click=fn() { top_drawer_open.set(false) },
                ),
              ]),
            ]
          },
        ),
        @ui_widgets.drawer(
          left_drawer_open,
          title=zh_en(ctx, "左侧导航抽屉", "Left Navigation Drawer"),
          side=@ui_widgets.DrawerSide::Left,
          size=320.0,
          show_mask=true,
          mask_closable=true,
          close_on_esc=true,
          test_id="demo-drawer-left",
          on_close=fn() {
            left_drawer_open.set(false)
            drawer_status.set(
              zh_en(ctx, "已关闭左侧抽屉", "Closed Left drawer"),
            )
          },
          children=fn() {
            [
              themed_text(
                zh_en(
                  ctx, "适合工作区目录树、筛选器与项目切换面板，附带默认可点击暗色遮罩。",
                  "Ideal for collapsible workspace trees, filters, and project switchers with a clickable dimmed mask.",
                ),
                size=13.5,
              ),
              @ui_widgets.button(
                zh_en(ctx, "关闭抽屉", "Close Drawer"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                on_click=fn() { left_drawer_open.set(false) },
              ),
            ]
          },
        ),
        @ui_widgets.drawer(
          right_drawer_open,
          title=zh_en(ctx, "右侧属性检查器", "Right Property Inspector"),
          side=@ui_widgets.DrawerSide::Right,
          size=360.0,
          show_mask=true,
          mask_closable=true,
          close_on_esc=true,
          test_id="demo-drawer-right",
          on_close=fn() {
            right_drawer_open.set(false)
            drawer_status.set(
              zh_en(ctx, "已关闭右侧抽屉", "Closed Right drawer"),
            )
          },
          children=fn() {
            [
              themed_text(
                zh_en(
                  ctx, "适合主题编辑器、节点检查器与详情抽屉，不打断主画布上下文。",
                  "Great for theme editors, node inspectors, and detail sheets without leaving context.",
                ),
                size=13.5,
              ),
              @ui_widgets.button(
                zh_en(ctx, "完成", "Done"),
                variant=@ui_widgets.ButtonVariant::Primary,
                on_click=fn() { right_drawer_open.set(false) },
              ),
            ]
          },
        ),
        @ui_widgets.drawer(
          bottom_drawer_open,
          title=zh_en(ctx, "底部操作面板", "Bottom Action Sheet"),
          side=@ui_widgets.DrawerSide::Bottom,
          size=240.0,
          show_mask=true,
          mask_closable=true,
          close_on_esc=true,
          test_id="demo-drawer-bottom",
          on_close=fn() {
            bottom_drawer_open.set(false)
            drawer_status.set(
              zh_en(ctx, "已关闭底部抽屉", "Closed Bottom drawer"),
            )
          },
          children=fn() {
            [
              themed_text(
                zh_en(
                  ctx, "底部抽屉适合终端日志、诊断输出与快捷动作表单。",
                  "Bottom drawers work nicely for terminal logs, diagnostics, and quick sheets.",
                ),
                size=13.5,
              ),
              @ui_widgets.button(
                zh_en(ctx, "收起面板", "Dismiss Sheet"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                on_click=fn() { bottom_drawer_open.set(false) },
              ),
            ]
          },
        ),
      ])
    },
  )

  let maskless_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "无遮罩非阻塞抽屉 Non-Blocking Inspector Drawer", "Maskless Inspector Drawer",
    ),
    description=zh_en(
      ctx, "关闭 `show_mask=false` 后，打开右侧检查器抽屉的同时仍可直接操作主页面按钮。",
      "With `show_mask=false`, users can continue interacting with the main workspace while the inspector remains open.",
    ),
    code=maskless_code,
    test_id="demo-drawer-maskless",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              zh_en(
                ctx, "切换无遮罩检查器", "Toggle Maskless Inspector",
              ),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="open-drawer-maskless-btn",
              on_click=fn() { maskless_open.update(fn(v) { !v }) },
            ),
            @ui_widgets.button(
              zh_en(ctx, "主页面交互 +1", "Page Action +1"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="drawer-maskless-ping-btn",
              on_click=fn() { maskless_pings.update(fn(c) { c + 1 }) },
            ),
          ],
        ),
        readout_pill(
          fn() {
            let state = if maskless_open.get() { "Open" } else { "Closed" }
            "Maskless drawer: \{state} · Main page clicks: \{maskless_pings.get()}"
          },
          test_id="drawer-maskless-readout",
        ),
        @ui_widgets.drawer(
          maskless_open,
          title=zh_en(ctx, "无遮罩属性面板", "Floating Inspector"),
          side=@ui_widgets.DrawerSide::Right,
          size=300.0,
          show_mask=false,
          mask_closable=false,
          close_on_esc=true,
          test_id="demo-drawer-maskless-overlay",
          on_close=fn() { maskless_open.set(false) },
          children=fn() {
            [
              themed_text(
                zh_en(
                  ctx, "此时可以继续点击左侧页面上的“主页面交互 +1”按钮，实时观察同步计数。",
                  "Click 'Page Action +1' on the main page while this drawer stays docked.",
                ),
                size=13.0,
                muted=true,
              ),
              readout_pill(fn() { "Synced counter: \{maskless_pings.get()}" }),
              @ui_widgets.button(
                zh_en(ctx, "关闭", "Close"),
                variant=@ui_widgets.ButtonVariant::Primary,
                on_click=fn() { maskless_open.set(false) },
              ),
            ]
          },
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Drawer API", [
    (
      "drawer(open, title?, side?, size?)",
      "(Signal[Bool], String, DrawerSide, Float)",
      "Right / 360.0",
      zh_en(
        ctx, "支持 Top | Right | Bottom | Left 四向双向滑入/滑出抽屉",
        "Bidirectional slide-over drawer supporting Top | Right | Bottom | Left edges",
      ),
    ),
    (
      "show_mask / mask_closable",
      "Bool / Bool",
      "true / true",
      zh_en(
        ctx, "控制暗色遮罩显示及点击遮罩区域自动关闭", "Controls dimmed backdrop rendering and click-mask dismissal",
      ),
    ),
    (
      "close_on_esc",
      "Bool",
      "true",
      zh_en(
        ctx, "按下 Escape 键关闭最顶层抽屉", "Dismisses the topmost drawer when pressing Escape",
      ),
    ),
    (
      "on_close / children",
      "(() -> Unit)? / (() -> Array[Node])?",
      "—",
      zh_en(
        ctx, "抽屉关闭回调与懒挂载内容区构建闭包", "Dismiss callback and lazy body builder",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "抽屉 Drawer", "Drawer"),
        subtitle=zh_en(
          ctx, "从屏幕四条边缘滑出的辅助工作区面板，支持双向 120Hz 动画、可配置遮罩与 Esc / Tab 焦点管理。",
          "Edge-anchored slide-over panels with 120Hz bidirectional motion, optional backdrop mask, and Esc/Tab focus handling.",
        ),
        badge="Overlays",
        test_id="page-header-drawer",
      ),
      @chrome.demo_grid([directional_demo, maskless_demo], single_col=true),
      api,
    ],
    test_id="page-drawer",
  )

  let toc = [
    (
      "directional-drawer",
      zh_en(ctx, "四向滑出抽屉", "Directional Drawer"),
    ),
    (
      "maskless-drawer",
      zh_en(ctx, "无遮罩非阻塞抽屉", "Maskless Inspector"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Feedback 3/7: Toast & Message (`toast`)
fn page_toast(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let message_code =
    #|// Lightweight top-center Message pill (Naive UI default 3000ms auto-dismiss)
    #|@ui_widgets.message_host(ctx.messages, top_offset=72.0)
    #|ctx.message("Copied to clipboard", variant=@ui_widgets.ToastVariant::Success)

  let toast_code =
    #|// Rich top-right Notification card with title + description
    #|@ui_widgets.toast_host(
    #|  ctx.toast,
    #|  placement=@ui_widgets.ToastPlacement::TopRight,
    #|  top_offset=72.0,
    #|)
    #|ctx.notify(
    #|  "Release Linked",
    #|  description="Native AOT binary verified with 0B dev bloat.",
    #|  variant=@ui_widgets.ToastVariant::Success,
    #|)

  let message_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "全局轻提示 Message (顶部居中 · 3000ms 自动关闭)", "Top-Center Message Pills (3000ms Auto-Dismiss)",
    ),
    description=zh_en(
      ctx, "Naive UI 风格的顶部居中轻量提示胶囊（`ctx.message` / `message_host`），默认停留 3000ms 后自动平滑滑出消失，适合复制反馈与即时状态提示。",
      "Naive UI-style top-center message pills via `ctx.message` and `message_host` with 3000ms default auto-dismiss for concise feedback.",
    ),
    code=message_code,
    test_id="demo-message",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Info",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="msg-push-info-btn",
              on_click=fn() {
                ctx.message(
                  zh_en(
                    ctx, "已同步当前主题语义令牌", "Theme tokens synchronized",
                  ),
                  variant=@ui_widgets.ToastVariant::Info,
                )
              },
            ),
            @ui_widgets.button(
              "Success",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="msg-push-success-btn",
              on_click=fn() {
                ctx.message(
                  zh_en(
                    ctx, "代码片段已复制到剪贴板", "Snippet copied to clipboard",
                  ),
                  variant=@ui_widgets.ToastVariant::Success,
                )
              },
            ),
            @ui_widgets.button(
              "Warning",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="msg-push-warning-btn",
              on_click=fn() {
                ctx.message(
                  zh_en(
                    ctx, "检测到高 DPI 缩放，请留意边界", "High-DPI scaling active",
                  ),
                  variant=@ui_widgets.ToastVariant::Warning,
                )
              },
            ),
            @ui_widgets.button(
              "Danger",
              variant=@ui_widgets.ButtonVariant::Danger,
              test_id="msg-push-danger-btn",
              on_click=fn() {
                ctx.message(
                  zh_en(
                    ctx, "操作被安全策略拦截", "Action blocked by safety guard",
                  ),
                  variant=@ui_widgets.ToastVariant::Danger,
                )
              },
            ),
            @ui_widgets.button(
              "Clear",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="msg-clear-all-btn",
              on_click=fn() { ctx.messages.clear() },
            ),
          ],
        ),
        readout_pill(
          fn() {
            "Active top-center messages: \{ctx.messages.items.get().length()}"
          },
          test_id="message-count-readout",
        ),
      ])
    },
  )

  let toast_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "富文本通知 Notification (右上角)", "Top-Right Rich Notifications",
    ),
    description=zh_en(
      ctx, "带标题、详细描述与语义强调色的右上角通知卡片（`ctx.notify` / `toast_host`），自动倒计时关闭且不遮挡右下角主题 FAB。",
      "Rich top-right notification cards with title, description, and semantic variants via `ctx.notify` & `toast_host`.",
    ),
    code=toast_code,
    test_id="demo-toast",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Push Info",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="toast-push-info-btn",
              on_click=fn() {
                ctx.notify(
                  "Info Notification",
                  description="Synchronized theme tokens across 120Hz render tracks.",
                  variant=@ui_widgets.ToastVariant::Info,
                )
              },
            ),
            @ui_widgets.button(
              "Push Success",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="toast-push-success-btn",
              on_click=fn() {
                ctx.notify(
                  "Release Linked",
                  description="Native AOT binary verified with 0B dev bloat.",
                  variant=@ui_widgets.ToastVariant::Success,
                )
              },
            ),
            @ui_widgets.button(
              "Push Warning",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="toast-push-warning-btn",
              on_click=fn() {
                ctx.notify(
                  "Shader Cache Warmup",
                  description="Falling back to reduced blur for 2 frames.",
                  variant=@ui_widgets.ToastVariant::Warning,
                )
              },
            ),
            @ui_widgets.button(
              "Push Danger",
              variant=@ui_widgets.ButtonVariant::Danger,
              test_id="toast-push-danger-btn",
              on_click=fn() {
                ctx.notify(
                  "MCP Tool Blocked",
                  description="Destructive request requires user confirmation.",
                  variant=@ui_widgets.ToastVariant::Danger,
                )
              },
            ),
            @ui_widgets.button(
              "Clear All",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="toast-clear-all-btn",
              on_click=fn() { ctx.toast.clear() },
            ),
          ],
        ),
        readout_pill(
          fn() {
            "Active notifications in Studio host: \{ctx.toast.items.get().length()}"
          },
          test_id="toast-count-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Toast & Message API", [
    (
      "message_host(store, top_offset?)",
      "(ToastStore, Float)",
      "top_offset=72.0",
      zh_en(
        ctx, "顶部居中轻量提示胶囊宿主层（Naive UI Message 风格）",
        "Top-center pill overlay host for lightweight messages",
      ),
    ),
    (
      "toast_host(store, placement?, top_offset?)",
      "(ToastStore, ToastPlacement, Float)",
      "TopRight / 72.0",
      zh_en(
        ctx, "支持 TopCenter / TopRight / BottomRight 的富文本通知宿主层",
        "Notification card overlay host supporting TopCenter, TopRight, and BottomRight",
      ),
    ),
    (
      "ToastStore::push(title, description?, variant?, duration_ms?, closable?)",
      "(String, String, ToastVariant, Double, Bool) -> Int32",
      "Info / 3000.0 / true",
      zh_en(
        ctx, "压入一条默认 3000ms 自动关闭的消息或通知并返回其 ID（duration_ms=0.0 表示常驻）",
        "Enqueue an auto-dismissing message or notification (3000ms default; 0.0 persists) and return its ID",
      ),
    ),
    (
      "ToastStore::dismiss(id) / clear()",
      "(Int32) / () -> Unit",
      "—",
      zh_en(
        ctx, "关闭单条或清空所有活跃通知", "Dismiss a single toast or clear all",
      ),
    ),
  ])

  let pg_toast_channel = @ui_reactive.use_signal("message")
  let pg_toast_variant = @ui_reactive.use_signal("success")
  let pg_toast_dur = @ui_reactive.use_signal("normal")

  let toast_playground = @chrome.props_playground(
    ctx,
    title=zh_en(ctx, "交互式属性演练场", "Interactive Props Playground"),
    description=zh_en(
      ctx, "实时选择通道（顶部 Message / 右上角 Notification）、语义变体与自动关闭时长并立即触发。",
      "Pick Message vs Notification channel, semantic variant, and auto-dismiss duration, then fire live.",
    ),
    test_id="playground-toast",
    code_fn=fn() {
      let v_expr = match pg_toast_variant.get() {
        "info" => "@ui_widgets.ToastVariant::Info"
        "warning" => "@ui_widgets.ToastVariant::Warning"
        "danger" => "@ui_widgets.ToastVariant::Danger"
        _ => "@ui_widgets.ToastVariant::Success"
      }
      let d_expr = match pg_toast_dur.get() {
        "short" => "1500.0"
        "sticky" => "0.0"
        _ => "3000.0"
      }
      if pg_toast_channel.get() == "notify" {
        "ctx.toast.push(\"Build Ready\", description=\"All checks passed\", variant=\{v_expr}, duration_ms=\{d_expr})"
      } else {
        "ctx.messages.push(\"Saved successfully\", variant=\{v_expr}, duration_ms=\{d_expr})"
      }
    },
    controls=fn() {
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=10.0,
        cross_gap=8.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        children=[
          @ui_widgets.segmented_control(
            pg_toast_channel,
            [("message", "Message"), ("notify", "Notification")],
            test_id="playground-toast-channel",
          ),
          @ui_widgets.segmented_control(
            pg_toast_variant,
            [
              ("info", "Info"),
              ("success", "Success"),
              ("warning", "Warning"),
              ("danger", "Danger"),
            ],
            test_id="playground-toast-variant",
          ),
          @ui_widgets.segmented_control(
            pg_toast_dur,
            [("short", "1.5s"), ("normal", "3.0s"), ("sticky", "Sticky")],
            test_id="playground-toast-duration",
          ),
        ],
      )
    },
    preview=fn() {
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=10.0,
        cross_gap=8.0,
        align=@ui_protocol.Align::Center,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          @ui_widgets.button(
            zh_en(ctx, "立即发送提示", "Trigger Toast"),
            variant=@ui_widgets.ButtonVariant::Primary,
            test_id="playground-toast-trigger-btn",
            on_click=fn() {
              let variant = match pg_toast_variant.peek() {
                "info" => @ui_widgets.ToastVariant::Info
                "warning" => @ui_widgets.ToastVariant::Warning
                "danger" => @ui_widgets.ToastVariant::Danger
                _ => @ui_widgets.ToastVariant::Success
              }
              let dur : Double = match pg_toast_dur.peek() {
                "short" => 1500.0
                "sticky" => 0.0
                _ => 3000.0
              }
              if pg_toast_channel.peek() == "notify" {
                ignore(
                  ctx.toast.push(
                    zh_en(ctx, "属性演练通知", "Playground Notification"),
                    description=zh_en(
                      ctx, "由 Toast Playground 实时参数触发。", "Triggered live from Toast Playground.",
                    ),
                    variant~,
                    duration_ms=dur,
                  ),
                )
              } else {
                ignore(
                  ctx.messages.push(
                    zh_en(ctx, "属性演练轻提示", "Playground Message"),
                    variant~,
                    duration_ms=dur,
                  ),
                )
              }
            },
          ),
          @ui_widgets.button(
            zh_en(ctx, "清空全部", "Clear All"),
            variant=@ui_widgets.ButtonVariant::Ghost,
            test_id="playground-toast-clear-btn",
            on_click=fn() {
              ctx.messages.clear()
              ctx.toast.clear()
            },
          ),
          readout_pill(
            fn() {
              "Messages: \{ctx.messages.items.get().length()} · Notifications: \{ctx.toast.items.get().length()}"
            },
            test_id="playground-toast-readout",
          ),
        ],
      )
    },
  )

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "通知与消息 Toast & Message", "Toast & Message"),
        subtitle=zh_en(
          ctx, "顶部居中轻提示胶囊（Message）与右上角富文本通知卡片（Notification），统一由响应式 ToastStore 驱动。",
          "Top-center lightweight Message pills and top-right rich Notification cards powered by reactive ToastStore hosts.",
        ),
        badge="Feedback",
        test_id="page-header-toast",
      ),
      toast_playground,
      @chrome.demo_grid([message_demo, toast_demo]),
      api,
    ],
    test_id="page-toast",
  )

  let toc = [
    ("message", zh_en(ctx, "全局轻提示 Message", "Message Pills")),
    ("toast", zh_en(ctx, "富文本通知 Notification", "Rich Notifications")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Feedback 4/7: Alert (`alert`)
fn page_alert(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let closable_visible = @ui_reactive.use_signal(true)
  let dismiss_count : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)

  let semantic_code =
    #|@ui_dsl.column(gap=10.0, children=[
    #|  @ui_widgets.alert("Info", description="Dual-target check clean.", variant=@ui_widgets.AlertVariant::Info),
    #|  @ui_widgets.alert("Success", description="Visual diff verified.", variant=@ui_widgets.AlertVariant::Success),
    #|  @ui_widgets.alert("Warning", description="High DPI scaling active.", variant=@ui_widgets.AlertVariant::Warning),
    #|  @ui_widgets.alert("Danger", description="Untracked read detected.", variant=@ui_widgets.AlertVariant::Danger),
    #|])

  let closable_code =
    #|let visible = @ui_reactive.use_signal(true)
    #|@ui_widgets.alert(
    #|  "HMR Connected",
    #|  description="Component hot swap is active on local dev host.",
    #|  variant=@ui_widgets.AlertVariant::Info,
    #|  closable=true,
    #|  visible~,
    #|  on_close=fn() { ... },
    #|)

  let variants_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "四种语义警告信息 Semantic Alert Variants", "Four Semantic Alert Variants",
    ),
    description=zh_en(
      ctx, "覆盖 `Info / Success / Warning / Danger` 四种标准语义配色，自动适配明暗主题切换。",
      "Covers Info, Success, Warning, and Danger semantic palettes with automatic light/dark theme adaptation.",
    ),
    code=semantic_code,
    test_id="demo-alert-variants",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.alert(
          "Info · Dual-Target Check",
          description="All pure UI packages compile cleanly on both native and js.",
          variant=@ui_widgets.AlertVariant::Info,
          test_id="alert-info",
        ),
        @ui_widgets.alert(
          "Success · Visual Diff Verified",
          description="Pixel change ratio is within the expected bounding box.",
          variant=@ui_widgets.AlertVariant::Success,
          test_id="alert-success",
        ),
        @ui_widgets.alert(
          "Warning · High DPI Scaling",
          description="Verify typography margins at 2.0x scale to prevent clipping.",
          variant=@ui_widgets.AlertVariant::Warning,
          test_id="alert-warning",
        ),
        @ui_widgets.alert(
          "Danger · Untracked Read Detected",
          description="Move sig.get() inside text_dyn, show, or bg_dyn closures.",
          variant=@ui_widgets.AlertVariant::Danger,
          test_id="alert-danger",
        ),
      ])
    },
  )

  let closable_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "可关闭收缩动画、无边框、自定义图标与跑马灯", "Closable Height Collapse, Borderless, Custom Icon & Marquee",
    ),
    description=zh_en(
      ctx, "对齐 Naive UI `n-alert`：关闭时父卡片随 Alert 同步 120Hz 收缩高度；支持 `bordered=false` 无边框、`show_icon=false`、自定义 `icon` 与 `marquee_scroll=true` 跑马灯。",
      "Naive UI `n-alert` parity: smooth 120Hz height-collapse shrinks the parent card alongside dismissal, plus `bordered=false`, `show_icon=false`, custom `icon`, and `marquee_scroll=true`.",
    ),
    code=closable_code,
    test_id="demo-alert",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.alert(
          "Closable Banner",
          description="Click × to play the smooth 120Hz height-collapse animation; the parent card shrinks seamlessly.",
          variant=@ui_widgets.AlertVariant::Info,
          closable=true,
          visible=closable_visible,
          on_close=fn() { dismiss_count.update(fn(c) { c + 1 }) },
          test_id="alert-closable",
        ),
        @ui_widgets.alert(
          zh_en(
            ctx, "无边框警告条 (bordered=false)", "Borderless Alert (bordered=false)",
          ),
          description=zh_en(
            ctx, "关闭描边边框，仅保留柔和语义背景色。", "Removes the 1px border while keeping the soft semantic tint.",
          ),
          variant=@ui_widgets.AlertVariant::Success,
          bordered=false,
          test_id="alert-borderless",
        ),
        @ui_widgets.alert(
          zh_en(ctx, "自定义图标与无图标", "Custom Icon"),
          description=zh_en(
            ctx, "通过 icon 插槽自定义左侧图标，或设 show_icon=false 隐藏图标。",
            "Pass a custom `icon` slot or set `show_icon=false`.",
          ),
          variant=@ui_widgets.AlertVariant::Default,
          icon=fn() {
            @ui_dsl.text(
              "★",
              size=16.0,
              color=@ui_dsl.use_theme_peek().accent_primary,
            )
          },
          test_id="alert-custom-icon",
        ),
        @ui_widgets.alert(
          zh_en(ctx, "跑马灯公告 Marquee Alert", "Marquee Alert"),
          description=zh_en(
            ctx, "Kaguya 120Hz 渲染线程平滑跑马灯滚动公告 — 零 Signal 定时器开销，自动循环衔接。",
            "Kaguya 120Hz render-thread marquee alert — zero Signal timers, smooth continuous loop.",
          ),
          variant=@ui_widgets.AlertVariant::Warning,
          marquee_scroll=true,
          test_id="alert-marquee",
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.button(
              "Restore Closable Alert",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="alert-restore-btn",
              on_click=fn() { closable_visible.set(true) },
            ),
            themed_text_dyn(
              fn() {
                let st = if closable_visible.get() {
                  "Visible"
                } else {
                  "Dismissed"
                }
                "Banner state: \{st} · Dismissed \{dismiss_count.get()} time(s)"
              },
              size=12.5,
              muted=true,
            ),
          ],
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Alert API", [
    (
      "title",
      "String",
      "—",
      zh_en(ctx, "警告条主标题", "Primary alert heading"),
    ),
    (
      "description",
      "String",
      "\"\"",
      zh_en(ctx, "可选辅助说明内容", "Optional detailed body message"),
    ),
    (
      "variant",
      "AlertVariant (Info | Success | Warning | Danger)",
      "Info",
      zh_en(
        ctx, "语义色调与左侧状态强调样式", "Semantic color palette and icon styling",
      ),
    ),
    (
      "closable / visible / on_close",
      "Bool / Signal[Bool]? / (() -> Unit)?",
      "false / None",
      zh_en(
        ctx, "显示关闭按钮、绑定受控可见信号与关闭回调", "Enables close button with controlled visibility and close callback",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "警告信息 Alert", "Alert"),
        subtitle=zh_en(
          ctx, "页面内联展示的关键状态提示与异常警告条，支持四种语义色板及 120Hz 关闭退场动效。",
          "Inline status and diagnostic banners with four semantic variants and smooth 120Hz dismissal.",
        ),
        badge="Feedback",
        test_id="page-header-alert",
      ),
      @chrome.demo_grid([variants_demo, closable_demo], single_col=true),
      api,
    ],
    test_id="page-alert",
  )

  let toc = [
    ("variants", zh_en(ctx, "四种语义警告信息", "Semantic Variants")),
    ("closable", zh_en(ctx, "可关闭与退场动效", "Closable Alert")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Feedback 5/7: Popconfirm (`popconfirm`)
fn page_popconfirm(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let popconfirm_count : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let last_confirmed = @ui_reactive.use_signal("None yet")

  let popconfirm_code =
    #|// Floating PositionMode::Fixed overlay (zero layout shift) + Naive UI symmetric zoom/fade
    #|@ui_widgets.popconfirm(
    #|  "Delete Artifact",
    #|  "Remove cached build outputs permanently?",
    #|  confirm_label="Delete",
    #|  cancel_label="Keep",
    #|  on_confirm=fn() { ... },
    #|)

  let group_code =
    #|@ui_dsl.row(gap=10.0, flex_wrap=@ui_protocol.FlexWrap::Wrap, children=[
    #|  @ui_widgets.popconfirm("Reset Tokens", "Restore default theme?", confirm_label="Reset", on_confirm=fn() { ... }),
    #|  @ui_widgets.popconfirm("Purge Logs", "Clear all diagnostic logs?", confirm_label="Purge", on_confirm=fn() { ... }),
    #|])

  let basic_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "零位移悬浮确认气泡 Floating Popconfirm", "Floating Zero-Shift Popconfirm",
    ),
    description=zh_en(
      ctx, "基于 `PositionMode::Fixed` 的悬浮覆盖确认气泡，完全不占原界面布局空间，搭配 Naive UI 风格双向缩放渐入渐出动画。",
      "Floating `PositionMode::Fixed` confirmation overlay that never shifts surrounding layout, paired with Naive UI symmetric zoom/fade transitions.",
    ),
    code=popconfirm_code,
    test_id="demo-popconfirm",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.popconfirm(
          "Delete Artifact",
          "Remove cached build outputs permanently?",
          confirm_label="Delete",
          cancel_label="Keep",
          test_id="demo-popconfirm-widget",
          on_confirm=fn() {
            popconfirm_count.update(fn(c) { c + 1 })
            last_confirmed.set("Delete Artifact")
            ctx.notify(
              "Artifact removed via Popconfirm",
              variant=@ui_widgets.ToastVariant::Warning,
            )
          },
        ),
        readout_pill(
          fn() { "Inline deletions confirmed: \{popconfirm_count.get()}" },
          test_id="popconfirm-readout",
        ),
      ])
    },
  )

  let multi_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "多操作行内确认 Multi-Action Confirmations", "Multiple Inline Confirmations",
    ),
    description=zh_en(
      ctx, "在工具栏或卡片底部并排放置多个气泡确认按钮，自定义确认与取消文案，无需弹出重型全屏模态框。",
      "Place lightweight confirmations side by side in toolbars with custom action labels instead of heavyweight modals.",
    ),
    code=group_code,
    test_id="demo-popconfirm-group",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.popconfirm(
              zh_en(ctx, "重置主题令牌", "Reset Theme Tokens"),
              zh_en(
                ctx, "确认恢复默认主题配色？", "Restore default theme tokens?",
              ),
              confirm_label=zh_en(ctx, "确认重置", "Reset"),
              cancel_label=zh_en(ctx, "取消", "Cancel"),
              test_id="popconfirm-reset-tokens",
              on_confirm=fn() {
                last_confirmed.set("Reset Theme Tokens")
                ctx.message(
                  zh_en(
                    ctx, "已确认重置主题令牌", "Theme tokens reset confirmed",
                  ),
                  variant=@ui_widgets.ToastVariant::Info,
                )
              },
            ),
            @ui_widgets.popconfirm(
              zh_en(ctx, "清空诊断日志", "Purge Logs"),
              zh_en(
                ctx, "此操作将清空当前会话日志。", "This clears all logs in the current session.",
              ),
              confirm_label=zh_en(ctx, "清空", "Purge"),
              cancel_label=zh_en(ctx, "保留", "Keep"),
              test_id="popconfirm-purge-logs",
              on_confirm=fn() {
                last_confirmed.set("Purge Logs")
                ctx.message(
                  zh_en(ctx, "已清空诊断日志", "Diagnostic logs purged"),
                  variant=@ui_widgets.ToastVariant::Warning,
                )
              },
            ),
          ],
        ),
        readout_pill(
          fn() { "Last confirmed action: \{last_confirmed.get()}" },
          test_id="popconfirm-group-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Popconfirm API", [
    (
      "trigger_label",
      "String",
      "—",
      zh_en(ctx, "触发确认气泡的按钮文本", "Trigger button label"),
    ),
    (
      "message",
      "String",
      "—",
      zh_en(
        ctx, "气泡内显示的二次确认提示文案", "Confirmation prompt text displayed inside the floating popover",
      ),
    ),
    (
      "confirm_label / cancel_label",
      "String / String",
      "\"Confirm\" / \"Cancel\"",
      zh_en(
        ctx, "确认按钮与取消按钮文案", "Labels for the confirm and cancel buttons",
      ),
    ),
    (
      "on_confirm",
      "() -> Unit",
      "—",
      zh_en(
        ctx, "点击确认按钮时执行的回调", "Callback invoked when the user confirms",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "气泡确认框 Popconfirm", "Popconfirm"),
        subtitle=zh_en(
          ctx, "轻量级就地二次确认浮层，基于 PositionMode::Fixed 零布局位移渲染并配备双向缩放淡入淡出动画。",
          "Lightweight in-place confirmation overlays using PositionMode::Fixed (zero layout shift) with symmetric zoom/fade transitions.",
        ),
        badge="Overlays",
        test_id="page-header-popconfirm",
      ),
      @chrome.demo_grid([basic_demo, multi_demo]),
      api,
    ],
    test_id="page-popconfirm",
  )

  let toc = [
    (
      "floating-popconfirm",
      zh_en(ctx, "零位移悬浮确认气泡", "Floating Popconfirm"),
    ),
    (
      "multi-popconfirm",
      zh_en(ctx, "多操作行内确认", "Multi-Action Confirmations"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Feedback 6/7: Tooltip (`tooltip`)
fn page_tooltip(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let tooltip_code =
    #|@ui_widgets.tooltip(
    #|  "Compile pure Native AOT release binary",
    #|  @ui_widgets.button(
    #|    "Build Release",
    #|    variant=@ui_widgets.ButtonVariant::Primary,
    #|    on_click=fn() { ctx.message("Build triggered!", variant=@ui_widgets.ToastVariant::Success) },
    #|  ),
    #|)

  let badge_tooltip_code =
    #|@ui_dsl.row(gap=10.0, children=[
    #|  @ui_widgets.tooltip("Zero release bloat verified", @ui_widgets.badge("0B Delta", variant=@ui_widgets.BadgeVariant::Success)),
    #|  @ui_widgets.tooltip("Open Command Palette", @ui_widgets.kbd(["Ctrl", "K"])),
    #|])

  let button_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "按钮悬浮提示与点击穿透 Button Tooltips", "Hover Tooltips with Click Pass-Through",
    ),
    description=zh_en(
      ctx, "将鼠标悬停在任意按钮上方查看自适应定位浮层（`pointer_events_none` 不拦截事件），直接点击按钮同样立即触发 `on_click`。",
      "Hover over any button for a viewport-clamped floating tooltip (`pointer_events_none`); clicking each trigger fires its real `on_click` handler cleanly.",
    ),
    code=tooltip_code,
    test_id="demo-tooltip",
    fn() {
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=12.0,
        cross_gap=8.0,
        align=@ui_protocol.Align::Center,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          @ui_widgets.tooltip(
            zh_en(
              ctx, "编译零冗余纯 Native AOT 发布二进制", "Compile pure Native AOT release binary",
            ),
            @ui_widgets.button(
              "Build Release",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="tooltip-btn-build",
              on_click=fn() {
                ctx.message(
                  zh_en(
                    ctx, "Tooltip 按钮点击生效：Build Release", "Tooltip button click passed through: Build Release",
                  ),
                  variant=@ui_widgets.ToastVariant::Success,
                )
              },
            ),
            test_id="demo-tooltip-build",
          ),
          @ui_widgets.tooltip(
            zh_en(
              ctx, "以 O(delta) 增量方式切换明暗语义令牌", "Switch Light / Dark semantic tokens in O(delta)",
            ),
            @ui_widgets.button(
              "Theme Tokens",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="tooltip-btn-theme",
              on_click=fn() {
                ctx.message(
                  zh_en(
                    ctx, "Tooltip 按钮点击生效：Theme Tokens", "Tooltip button click passed through: Theme Tokens",
                  ),
                  variant=@ui_widgets.ToastVariant::Info,
                )
              },
            ),
            test_id="demo-tooltip-theme",
          ),
          @ui_widgets.tooltip(
            zh_en(
              ctx, "检查无障碍语义角色与精准布局边界框", "Inspect accessibility roles and bounding boxes",
            ),
            @ui_widgets.button(
              "A11y Snapshot",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="tooltip-btn-a11y",
              on_click=fn() {
                ctx.message(
                  zh_en(
                    ctx, "Tooltip 按钮点击生效：A11y Snapshot", "Tooltip button click passed through: A11y Snapshot",
                  ),
                  variant=@ui_widgets.ToastVariant::Info,
                )
              },
            ),
            test_id="demo-tooltip-a11y",
          ),
        ],
      )
    },
  )

  let inline_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "徽标与快捷键提示 Badge & Kbd Tooltips", "Badge & Shortcut Tooltips",
    ),
    description=zh_en(
      ctx, "`tooltip` 可包裹任意 `@ui_dsl.Node` 触发器，包括状态徽标、快捷键胶囊或图标容器。",
      "`tooltip` wraps any `@ui_dsl.Node` trigger including status badges, keyboard shortcuts, and icons.",
    ),
    code=badge_tooltip_code,
    test_id="demo-tooltip-inline",
    fn() {
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=12.0,
        cross_gap=8.0,
        align=@ui_protocol.Align::Center,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          @ui_widgets.tooltip(
            zh_en(
              ctx, "未使用可选包在 Release 构建中产生 0B 体积增量",
              "0B Release binary delta for unused optional packages",
            ),
            @ui_widgets.badge(
              "0B Release Delta",
              variant=@ui_widgets.BadgeVariant::Success,
            ),
            test_id="tooltip-badge-delta",
          ),
          @ui_widgets.tooltip(
            zh_en(
              ctx, "渲染线程独立 120Hz 弹簧动画插值", "Render-thread 120Hz spring interpolation",
            ),
            @ui_widgets.badge(
              "120Hz Motion",
              variant=@ui_widgets.BadgeVariant::Accent,
            ),
            test_id="tooltip-badge-hz",
          ),
          @ui_widgets.tooltip(
            zh_en(
              ctx, "全局打开命令面板", "Open global Command Palette",
            ),
            @ui_widgets.kbd(["Ctrl", "K"]),
            test_id="tooltip-kbd-cmd",
          ),
        ],
      )
    },
  )

  let api = @chrome.api_table(ctx, title="Tooltip API", [
    (
      "text",
      "String",
      "—",
      zh_en(
        ctx, "悬停时在自适应浮层中显示的提示文案", "Tooltip text displayed inside the floating overlay on hover",
      ),
    ),
    (
      "trigger",
      "@ui_dsl.Node",
      "—",
      zh_en(
        ctx, "被包裹的触发元素，原有点击与焦点事件不受阻挡",
        "Wrapped trigger node whose click and focus interactions pass through unimpeded",
      ),
    ),
    (
      "test_id",
      "String?",
      "None",
      zh_en(
        ctx, "用于自动化悬停测试的标识符", "Optional test identifier for hover inspection",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "弹出信息 Tooltip", "Tooltip"),
        subtitle=zh_en(
          ctx, "简洁的鼠标悬停辅助说明浮层，自动防视口裁切并保持触发器点击零阻挡。",
          "Viewport-clamped hover hints that keep underlying trigger clicks completely unobstructed.",
        ),
        badge="Overlays",
        test_id="page-header-tooltip",
      ),
      @chrome.demo_grid([button_demo, inline_demo]),
      api,
    ],
    test_id="page-tooltip",
  )

  let toc = [
    ("button-tooltips", zh_en(ctx, "按钮悬浮提示", "Button Tooltips")),
    (
      "inline-tooltips",
      zh_en(ctx, "徽标与快捷键提示", "Badge & Shortcut Tooltips"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Feedback 7/7: Menu (`menu` — menubar, dropdown_menu, context_menu_area, context_menu)
fn page_menu(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let dropdown_open = @ui_reactive.use_signal(false)
  let dropdown_action = @ui_reactive.use_signal("None selected yet")
  let area_ctx_open = @ui_reactive.use_signal(false)
  let ctx_menu_open = @ui_reactive.use_signal(false)
  let ctx_action = @ui_reactive.use_signal(
    zh_en(
      ctx, "在下方虚线区域任意位置右键点击以呼出菜单", "Right-click anywhere inside the interactive surface below",
    ),
  )
  let active_menubar = @ui_reactive.use_signal("")
  let menubar_action = @ui_reactive.use_signal(
    "Click File or Edit in the menubar above",
  )

  let dropdown_code =
    #|@ui_widgets.dropdown_menu(
    #|  "Actions",
    #|  [
    #|    @ui_widgets.MenuActionItem::new(id="dup", label="Duplicate", shortcut="Ctrl+D", fn() { ... }),
    #|    @ui_widgets.MenuActionItem::new(id="del", label="Delete", destructive=true, fn() { ... }),
    #|  ],
    #|)

  let context_code =
    #|let items = [
    #|  @ui_widgets.MenuActionItem::new(id="inspect", label="Inspect Layout Box", shortcut="F12", fn() { ... }),
    #|  @ui_widgets.MenuActionItem::new(id="copy", label="Copy test_id", shortcut="Ctrl+C", fn() { ... }),
    #|  @ui_widgets.MenuActionItem::new(id="reset", label="Reset Surface", destructive=true, fn() { ... }),
    #|]
    #|@ui_widgets.context_menu_area(
    #|  @ui_dsl.column(children=[@ui_dsl.text("Right-click anywhere in this area")]),
    #|  items,
    #|  test_id="demo-context-menu-area",
    #|)

  let menubar_code =
    #|@ui_widgets.menubar([
    #|  @ui_widgets.MenubarMenu::new(id="file", label="File", [
    #|    @ui_widgets.MenuActionItem::new(id="new", label="New File", shortcut="Ctrl+N", fn() { ... }),
    #|    @ui_widgets.MenuActionItem::new(id="save", label="Save", shortcut="Ctrl+S", fn() { ... }),
    #|  ]),
    #|])

  let dropdown_items = [
    @ui_widgets.MenuActionItem::new(
      id="dd-duplicate",
      label="Duplicate Node",
      shortcut="Ctrl+D",
      fn() {
        dropdown_action.set("Duplicate Node (Ctrl+D)")
        ctx.notify(
          "Action: Duplicate Node",
          variant=@ui_widgets.ToastVariant::Info,
        )
      },
    ),
    @ui_widgets.MenuActionItem::new(
      id="dd-export",
      label="Export PNG Snapshot",
      shortcut="Ctrl+E",
      fn() {
        dropdown_action.set("Export PNG Snapshot (Ctrl+E)")
        ctx.notify(
          "Action: Export PNG Snapshot",
          variant=@ui_widgets.ToastVariant::Success,
        )
      },
    ),
    @ui_widgets.MenuActionItem::new(
      id="dd-disabled",
      label="Locked Action (Disabled)",
      disabled=true,
      fn() { dropdown_action.set("Should not trigger") },
    ),
    @ui_widgets.MenuActionItem::new(
      id="dd-delete",
      label="Delete Component",
      shortcut="Del",
      destructive=true,
      fn() {
        dropdown_action.set("Delete Component (Destructive)")
        ctx.notify(
          "Action: Delete Component",
          variant=@ui_widgets.ToastVariant::Danger,
        )
      },
    ),
  ]

  let dropdown_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "下拉菜单 DropdownMenu", "Dropdown Action Menu"),
    description=zh_en(
      ctx, "支持快捷键标签、禁用项与危险操作着色，点击菜单项实时更新选中回显。",
      "Action menu supporting shortcuts, disabled items, destructive styling, and live selection readout.",
    ),
    code=dropdown_code,
    test_id="demo-dropdown-menu",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.dropdown_menu(
          "Actions v",
          dropdown_items,
          open=dropdown_open,
          test_id="demo-dropdown-widget",
        ),
        readout_pill(
          fn() { "Last dropdown action: \{dropdown_action.get()}" },
          test_id="dropdown-action-readout",
        ),
      ])
    },
  )

  let make_ctx_items = fn(
    target_open : @ui_reactive.Signal[Bool],
  ) -> Array[@ui_widgets.MenuActionItem] {
    [
      @ui_widgets.MenuActionItem::new(
        id="ctx-inspect",
        label=zh_en(ctx, "检查布局盒模型", "Inspect Layout Box"),
        shortcut="F12",
        fn() {
          target_open.set(false)
          ctx_action.set("ContextMenu: Inspect Layout Box (F12)")
          ctx.message(
            zh_en(
              ctx, "已执行：检查布局盒模型", "Executed: Inspect Layout Box",
            ),
            variant=@ui_widgets.ToastVariant::Info,
          )
        },
      ),
      @ui_widgets.MenuActionItem::new(
        id="ctx-copy-id",
        label=zh_en(ctx, "复制 test_id", "Copy test_id"),
        shortcut="Ctrl+C",
        fn() {
          target_open.set(false)
          ctx_action.set("ContextMenu: Copied test_id to clipboard")
          @ui_protocol.clipboard_set_text("demo-context-menu-area")
          ctx.message(
            zh_en(
              ctx, "已复制 demo-context-menu-area 到剪贴板", "Copied demo-context-menu-area to clipboard",
            ),
            variant=@ui_widgets.ToastVariant::Success,
          )
        },
      ),
      @ui_widgets.MenuActionItem::new(
        id="ctx-reset",
        label=zh_en(ctx, "重置画布区域", "Reset Surface"),
        destructive=true,
        fn() {
          target_open.set(false)
          ctx_action.set("ContextMenu: Reset Surface")
          ctx.message(
            zh_en(ctx, "画布区域已重置", "Surface reset"),
            variant=@ui_widgets.ToastVariant::Warning,
          )
        },
      ),
    ]
  }
  let area_ctx_items = make_ctx_items(area_ctx_open)
  let prog_ctx_items = make_ctx_items(ctx_menu_open)

  let context_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "右键上下文菜单 ContextMenu", "Right-Click Context Menu",
    ),
    description=zh_en(
      ctx, "使用 `@ui_widgets.context_menu_area` 包裹任意交互表面，右键点击即在鼠标指针 `(x, y)` 处弹出紧凑且自动防视口溢出的上下文菜单，打开与关闭均配备对称缩放淡入淡出动效。",
      "Wrap any surface with `@ui_widgets.context_menu_area` to open a compact, viewport-clamped context menu at the right-click pointer with symmetric open + close zoom/fade animation.",
    ),
    code=context_code,
    test_id="demo-context-menu",
    fn() {
      let surface_hovered = @ui_reactive.use_signal(false)
      let surface = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.min_height(@ui_protocol.Size::Px(116.0)),
          @ui_dsl.pad_xy(18.0, 20.0),
          @ui_dsl.gap(6.0),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
          @ui_dsl.bg_dyn(fn() {
            let t = @ui_dsl.use_theme()
            if area_ctx_open.get() || surface_hovered.get() {
              t.bg_surface_elevated
            } else {
              t.bg_surface_secondary
            }
          }),
          @ui_dsl.border_dyn(fn() {
            let t = @ui_dsl.use_theme()
            if area_ctx_open.get() {
              ((1.5 : Float), t.accent_primary)
            } else if surface_hovered.get() {
              ((1.5 : Float), t.accent_hover)
            } else {
              ((1.5 : Float), t.border_strong)
            }
          }),
          @ui_dsl.animate(@ui_protocol.Transition::snappy()),
        ]),
        test_id="context-menu-trigger-area",
        children=[
          themed_text(
            zh_en(
              ctx, "在此区域任意位置右键点击 / Right-click anywhere in this area",
              "Right-click anywhere in this area",
            ),
            size=13.5,
            weight=@ui_protocol.FontWeight::SemiBold,
          ),
          themed_text(
            zh_en(
              ctx, "菜单将在鼠标光标 (x, y) 处弹出 · 点击外部或按 Esc 自动关闭",
              "Menu opens right at pointer (x, y) · Click outside or press Esc to dismiss",
            ),
            size=12.0,
            muted=true,
          ),
        ],
      )
      let enter_hid = @ui_protocol.register_handler(fn(_) {
        surface_hovered.set(true)
      })
      let leave_hid = @ui_protocol.register_handler(fn(_) {
        surface_hovered.set(false)
      })
      @ui_protocol.emit_bind_event(
        surface.id(),
        @ui_protocol.EventKind::PointerEnter,
        enter_hid,
      )
      @ui_protocol.emit_bind_event(
        surface.id(),
        @ui_protocol.EventKind::PointerLeave,
        leave_hid,
      )
      @ui_reactive.on_cleanup(fn() {
        @ui_protocol.unregister_handler(enter_hid)
        @ui_protocol.unregister_handler(leave_hid)
      })
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.context_menu_area(
          surface,
          area_ctx_items,
          open=area_ctx_open,
          test_id="demo-context-menu-area",
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              zh_en(ctx, "编程式打开菜单", "Open Programmatically"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="open-context-menu-btn",
              on_click=fn() { ctx_menu_open.update(fn(v) { !v }) },
            ),
            @ui_widgets.button(
              zh_en(ctx, "关闭", "Close"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="close-context-menu-btn",
              on_click=fn() {
                area_ctx_open.set(false)
                ctx_menu_open.set(false)
              },
            ),
          ],
        ),
        readout_pill(fn() { ctx_action.get() }, test_id="context-menu-readout"),
        @ui_widgets.context_menu(
          ctx_menu_open,
          prog_ctx_items,
          anchor_x=360.0,
          anchor_y=260.0,
          test_id="demo-context-menu-overlay",
        ),
      ])
    },
  )

  let menubar_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "桌面顶部菜单栏 Menubar", "Desktop Application Menubar",
    ),
    description=zh_en(
      ctx, "适合桌面应用顶部命令栏的多分组下拉菜单（File / Edit / View），共享统一的 `MenuActionItem` 描述结构。",
      "Multi-menu desktop top bar (File / Edit / View) sharing the unified `MenuActionItem` model.",
    ),
    code=menubar_code,
    test_id="demo-menubar",
    fn() {
      let menus = [
        @ui_widgets.MenubarMenu::new(id="m-file", label="File", [
          @ui_widgets.MenuActionItem::new(
            id="mb-new",
            label="New Workspace",
            shortcut="Ctrl+N",
            fn() {
              active_menubar.set("")
              menubar_action.set("Menubar: File -> New Workspace")
            },
          ),
          @ui_widgets.MenuActionItem::new(
            id="mb-save",
            label="Save Snapshot",
            shortcut="Ctrl+S",
            fn() {
              active_menubar.set("")
              menubar_action.set("Menubar: File -> Save Snapshot")
            },
          ),
        ]),
        @ui_widgets.MenubarMenu::new(id="m-edit", label="Edit", [
          @ui_widgets.MenuActionItem::new(
            id="mb-undo",
            label="Undo",
            shortcut="Ctrl+Z",
            fn() {
              active_menubar.set("")
              menubar_action.set("Menubar: Edit -> Undo")
            },
          ),
          @ui_widgets.MenuActionItem::new(
            id="mb-redo",
            label="Redo",
            shortcut="Ctrl+Y",
            fn() {
              active_menubar.set("")
              menubar_action.set("Menubar: Edit -> Redo")
            },
          ),
        ]),
        @ui_widgets.MenubarMenu::new(id="m-view", label="View", [
          @ui_widgets.MenuActionItem::new(
            id="mb-theme",
            label="Cycle Theme",
            shortcut="Ctrl+T",
            fn() {
              active_menubar.set("")
              ctx.cycle_theme_pref()
              menubar_action.set("Menubar: View -> Cycle Theme")
            },
          ),
        ]),
      ]
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.menubar(
          menus,
          active_menu=active_menubar,
          test_id="demo-menubar-widget",
        ),
        readout_pill(
          fn() { menubar_action.get() },
          test_id="menubar-action-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Menu API", [
    (
      "menubar(menus, active_menu?)",
      "(Array[MenubarMenu], Signal[String]?)",
      "—",
      zh_en(
        ctx, "桌面顶部多分组下拉菜单栏", "Top-level desktop multi-menu application bar",
      ),
    ),
    (
      "dropdown_menu(label, items, open?)",
      "(String, Array[MenuActionItem], Signal[Bool]?)",
      "—",
      zh_en(
        ctx, "按钮触发的相对定位下拉菜单", "Button-triggered dropdown action menu",
      ),
    ),
    (
      "context_menu_area(trigger, items, open?, width?, on_select?)",
      "(@ui_dsl.Node, Array[MenuActionItem], Signal[Bool]?, Float, (String) -> Unit)",
      "width=204.0",
      zh_en(
        ctx, "右键交互区域包装器，在鼠标指针 (x, y) 处自动弹出、防视口溢出，并附带对称缩放渐入渐出动画",
        "Right-click area wrapper opening a viewport-clamped context menu at cursor (x, y) with symmetric open/close zoom/fade animation",
      ),
    ),
    (
      "context_menu(open, items, anchor_x?, anchor_y?, width?)",
      "(Signal[Bool], Array[MenuActionItem], ...)",
      "width=204.0",
      zh_en(
        ctx, "受控固定定位上下文菜单，支持点击外部与 Esc 自动关闭",
        "Controlled coordinate-anchored context menu with click-outside and Esc dismissal",
      ),
    ),
    (
      "MenuActionItem::new(id~, label~, shortcut?, disabled?, destructive?, on_select)",
      "MenuActionItem",
      "—",
      zh_en(
        ctx, "跨菜单共享的统一动作描述结构体", "Shared action item descriptor across menubar, dropdown, and context menus",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(
          ctx, "菜单 Menu", "Menu (Menubar / Dropdown / ContextMenu)",
        ),
        subtitle=zh_en(
          ctx, "涵盖顶部菜单栏、下拉动作菜单与鼠标指针右键上下文菜单的完整桌面级菜单家族。",
          "Complete desktop menu family covering Menubar, DropdownMenu, and pointer-anchored ContextMenu.",
        ),
        badge="Overlays",
        test_id="page-header-menu",
      ),
      @chrome.demo_grid([dropdown_demo, context_demo]),
      @chrome.demo_grid([menubar_demo], single_col=true),
      api,
    ],
    test_id="page-menu",
  )

  let toc = [
    ("dropdown-menu", zh_en(ctx, "下拉菜单 DropdownMenu", "DropdownMenu")),
    (
      "context-menu",
      zh_en(ctx, "右键上下文菜单 ContextMenu", "ContextMenu"),
    ),
    ("menubar", zh_en(ctx, "桌面顶部菜单栏 Menubar", "Menubar")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
fn loading_bar_status_label(
  st : @ui_widgets.LoadingBarStatus,
  is_zh : Bool,
) -> String {
  match st {
    @ui_widgets.LoadingBarStatus::Idle =>
      if is_zh {
        "空闲 Idle"
      } else {
        "Idle"
      }
    @ui_widgets.LoadingBarStatus::Loading =>
      if is_zh {
        "加载中 Loading"
      } else {
        "Loading"
      }
    @ui_widgets.LoadingBarStatus::Finishing =>
      if is_zh {
        "完成 Finishing"
      } else {
        "Finishing"
      }
    @ui_widgets.LoadingBarStatus::Error =>
      if is_zh {
        "报错 Error"
      } else {
        "Error"
      }
  }
}

///|
fn loading_bar_status_pill(
  ctx : @core.StudioContext,
  ctrl : @ui_widgets.LoadingBarController,
  test_id~ : String,
) -> @ui_dsl.Node {
  let pill_text = @ui_dsl.text_dyn(
    fn() {
      let st = ctrl.status()
      let pct = (ctrl.progress() * (100.0 : Float) + (0.5 : Float)).to_int()
      "\{loading_bar_status_label(st, ctx.is_zh())} · \{pct}%"
    },
    size=12.0,
    weight=@ui_protocol.FontWeight::SemiBold,
    color=@ui_dsl.use_theme_peek().text_primary,
    test_id~,
  )
  @ui_dsl.bind_text_style(pill_text, fn() {
    let t = @ui_dsl.use_theme()
    let col = match ctrl.status() {
      @ui_widgets.LoadingBarStatus::Error => t.danger
      @ui_widgets.LoadingBarStatus::Loading => t.accent_primary
      @ui_widgets.LoadingBarStatus::Finishing => t.success
      @ui_widgets.LoadingBarStatus::Idle => t.text_secondary
    }
    {
      font_size: 12.0,
      weight: @ui_protocol.FontWeight::SemiBold,
      color: col,
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.pad_xy(10.0, 4.0),
      @ui_dsl.radius(999.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() {
        let t = @ui_dsl.use_theme()
        let col = match ctrl.status() {
          @ui_widgets.LoadingBarStatus::Error => t.danger
          @ui_widgets.LoadingBarStatus::Loading => t.accent_primary
          @ui_widgets.LoadingBarStatus::Finishing => t.success
          @ui_widgets.LoadingBarStatus::Idle => t.border_subtle
        }
        ((1.0 : Float), col)
      }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[pill_text],
  )
}

///|
/// Feedback 8/8: LoadingBar (`loading-bar` — global & container-scoped 120Hz progress bar)
fn page_loading_bar(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let global_bar = match @ui_widgets.use_loading_bar() {
    Some(ctrl) => ctrl
    None => @ui_widgets.LoadingBarController::new()
  }
  let local_bar = @ui_widgets.LoadingBarController::new()

  let global_code =
    #|// Provided at app root via @ui_widgets.provide_loading_bar(ctrl, ...)
    #|// and rendered via @ui_widgets.loading_bar_host(ctrl, fixed=true)
    #|let bar = @ui_widgets.use_loading_bar().unwrap()
    #|bar.start()       // Smooth 120Hz glide 0% -> 80%
    #|bar.update(55.0)  // Jump/glide to explicit percentage
    #|bar.finish()      // Swiftly complete to 100% and fade out
    #|bar.error()       // Switch to danger color, complete & fade out

  let local_code =
    #|let local_bar = @ui_widgets.LoadingBarController::new()
    #|@ui_widgets.loading_bar_container(
    #|  local_bar,
    #|  height=3.0,
    #|  style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.pad(16.0), @ui_dsl.radius(10.0)]),
    #|  [
    #|    @ui_dsl.text("Scoped Panel with Local Top LoadingBar"),
    #|    @ui_widgets.button("Start", on_click=fn() { local_bar.start() }),
    #|    @ui_widgets.button("Finish", on_click=fn() { local_bar.finish() }),
    #|    @ui_widgets.button("Error", on_click=fn() { local_bar.error() }),
    #|  ],
    #|)

  let global_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "全局顶部加载条 Global LoadingBar（视口顶部 120Hz 进度条）",
      "Global Viewport Top LoadingBar (120Hz)",
    ),
    description=zh_en(
      ctx, "通过 `@ui_widgets.use_loading_bar()` 获取根上下文共享控制器，控制窗口最顶部悬浮进度条的开始（0%→80% 缓动）、定点推进、绿色完成与红色报错状态，全程由渲染线程动画驱动（零定时器）。",
      "Uses `@ui_widgets.use_loading_bar()` from the root provider to drive the viewport-top 120Hz loading bar across Start (0%→80% ease), manual Update, Finish, and Error states with zero Signal timers.",
    ),
    code=global_code,
    test_id="demo-loading-bar-global",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              zh_en(ctx, "开始 Start", "Start"),
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="loading-bar-global-start-btn",
              on_click=fn() { global_bar.start() },
            ),
            @ui_widgets.button(
              zh_en(ctx, "推进到 55%", "Update 55%"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="loading-bar-global-55-btn",
              on_click=fn() { global_bar.update(55.0) },
            ),
            @ui_widgets.button(
              zh_en(ctx, "完成 Finish", "Finish"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="loading-bar-global-finish-btn",
              on_click=fn() { global_bar.finish() },
            ),
            @ui_widgets.button(
              zh_en(ctx, "报错 Error", "Error"),
              variant=@ui_widgets.ButtonVariant::Danger,
              test_id="loading-bar-global-error-btn",
              on_click=fn() { global_bar.error() },
            ),
            @ui_widgets.button(
              zh_en(ctx, "重置 Reset", "Reset"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="loading-bar-global-reset-btn",
              on_click=fn() { global_bar.reset() },
            ),
            loading_bar_status_pill(
              ctx,
              global_bar,
              test_id="loading-bar-global-status-pill",
            ),
          ],
        ),
        readout_pill(
          fn() {
            let st = loading_bar_status_label(global_bar.status(), ctx.is_zh())
            let pct = (global_bar.progress() * (100.0 : Float) + (0.5 : Float)).to_int()
            let vis = if global_bar.is_visible() {
              "Visible"
            } else {
              "Hidden/Fading"
            }
            "Global LoadingBar: \{st} · Target: \{pct}% · \{vis}"
          },
          test_id="loading-bar-global-readout",
        ),
      ])
    },
  )

  let local_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "局部容器加载条 Scoped Container LoadingBar（等价 Naive UI :to）",
      "Local Container-Scoped LoadingBar (`loading_bar_container`)",
    ),
    description=zh_en(
      ctx, "使用 `@ui_widgets.loading_bar_container(local_ctrl, ...)` 将加载条限定在任意卡片、抽屉或子工作区顶部，自动裁切圆角并与全局加载条完全独立运行。",
      "Wrap any card, drawer, or sub-panel in `@ui_widgets.loading_bar_container(local_ctrl, ...)` to pin an independent, corner-clipped top loading bar directly inside that container.",
    ),
    code=local_code,
    test_id="demo-loading-bar-local",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.loading_bar_container(
          local_bar,
          height=3.0,
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad(16.0),
            @ui_dsl.gap(12.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_strong) }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          test_id="demo-loading-bar-local-container",
          [
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              justify=@ui_protocol.Justify::SpaceBetween,
              align=@ui_protocol.Align::Center,
              flex_wrap=@ui_protocol.FlexWrap::Wrap,
              gap=8.0,
              children=[
                themed_text(
                  zh_en(
                    ctx, "局部数据同步面板（观察卡片顶部边缘加载条）",
                    "Scoped Data Sync Panel (Watch Top Edge)",
                  ),
                  size=13.5,
                  weight=@ui_protocol.FontWeight::SemiBold,
                ),
                loading_bar_status_pill(
                  ctx,
                  local_bar,
                  test_id="loading-bar-local-status-pill",
                ),
              ],
            ),
            themed_text(
              zh_en(
                ctx, "此容器拥有独立的 LoadingBarController，点击下方操作按钮仅在本卡片顶部显示加载进度与错误态，不会影响窗口全局顶部加载栏。",
                "This panel owns an independent LoadingBarController — clicking actions below drives only this card's top bar without affecting the global viewport bar.",
              ),
              size=12.5,
              muted=true,
            ),
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              gap=8.0,
              cross_gap=8.0,
              align=@ui_protocol.Align::Center,
              flex_wrap=@ui_protocol.FlexWrap::Wrap,
              children=[
                @ui_widgets.button(
                  zh_en(ctx, "开始 Start", "Start"),
                  variant=@ui_widgets.ButtonVariant::Primary,
                  test_id="loading-bar-local-start-btn",
                  on_click=fn() { local_bar.start() },
                ),
                @ui_widgets.button(
                  zh_en(ctx, "推进到 65%", "Update 65%"),
                  variant=@ui_widgets.ButtonVariant::Secondary,
                  test_id="loading-bar-local-65-btn",
                  on_click=fn() { local_bar.update(65.0) },
                ),
                @ui_widgets.button(
                  zh_en(ctx, "完成 Finish", "Finish"),
                  variant=@ui_widgets.ButtonVariant::Secondary,
                  test_id="loading-bar-local-finish-btn",
                  on_click=fn() { local_bar.finish() },
                ),
                @ui_widgets.button(
                  zh_en(ctx, "报错 Error", "Error"),
                  variant=@ui_widgets.ButtonVariant::Danger,
                  test_id="loading-bar-local-error-btn",
                  on_click=fn() { local_bar.error() },
                ),
                @ui_widgets.button(
                  zh_en(ctx, "重置 Reset", "Reset"),
                  variant=@ui_widgets.ButtonVariant::Ghost,
                  test_id="loading-bar-local-reset-btn",
                  on_click=fn() { local_bar.reset() },
                ),
              ],
            ),
          ],
        ),
        readout_pill(
          fn() {
            let st = loading_bar_status_label(local_bar.status(), ctx.is_zh())
            let pct = (local_bar.progress() * (100.0 : Float) + (0.5 : Float)).to_int()
            "Local LoadingBar: \{st} · Target: \{pct}%"
          },
          test_id="loading-bar-local-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="LoadingBar API", [
    (
      "LoadingBarController::new()",
      "() -> LoadingBarController",
      "—",
      zh_en(
        ctx, "创建响应式顶部加载条控制器，包含 start / update / finish / error / reset 方法",
        "Creates a reactive loading bar controller with start / update / finish / error / reset",
      ),
    ),
    (
      "provide_loading_bar(ctrl, render)",
      "(LoadingBarController, () -> T) -> T",
      "—",
      zh_en(
        ctx, "在应用根部注入全局 LoadingBarController 上下文", "Provides a global LoadingBarController to descendant components",
      ),
    ),
    (
      "use_loading_bar()",
      "() -> LoadingBarController?",
      "None",
      zh_en(
        ctx, "读取最近的全局 LoadingBarController（常用于路由守卫或请求封装）",
        "Reads the nearest provided LoadingBarController from context",
      ),
    ),
    (
      "loading_bar_host(ctrl, fixed?, height?, top_offset?, color_loading?, color_error?, z_index?)",
      "(LoadingBarController, Bool, Float, Float, Color?, Color?, Int32)",
      "fixed=true / 2.5px",
      zh_en(
        ctx, "挂载全局顶部（PositionMode::Fixed）或局部绝对定位加载条视图层",
        "Mounts a global fixed or local absolute 120Hz top loading bar overlay",
      ),
    ),
    (
      "loading_bar_container(ctrl, height?, style?, children)",
      "(LoadingBarController, Float, Style?, Array[Node])",
      "height=2.5",
      zh_en(
        ctx, "带圆角裁切的局部容器包装器，将加载条固定于容器顶部边缘（等价 Naive UI :to）",
        "Corner-clipped container pinning a scoped loading bar to its own top edge",
      ),
    ),
    (
      "LoadingBarStatus",
      "Idle | Loading | Finishing | Error",
      "Idle",
      zh_en(
        ctx, "加载条生命周期状态枚举，可通过 status() 响应式订阅",
        "Lifecycle status enum readable reactively via ctrl.status()",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "加载条 LoadingBar", "LoadingBar"),
        subtitle=zh_en(
          ctx, "Naive UI 风格 120Hz 顶部加载进度条（n-loading-bar / n-loading-progress），支持开始、定点推进、完成与报错，并提供全局与局部容器双模式。",
          "Naive UI-style 120Hz top loading bar supporting start, update, finish, and error in both global viewport and container-scoped modes.",
        ),
        badge="120Hz",
        test_id="page-header-loading-bar",
      ),
      @chrome.demo_grid([global_demo, local_demo], single_col=true),
      api,
    ],
    test_id="page-loading-bar",
  )

  let toc = [
    (
      "global-loading-bar",
      zh_en(ctx, "全局顶部加载条", "Global LoadingBar"),
    ),
    (
      "local-loading-bar",
      zh_en(ctx, "局部容器加载条", "Local Container LoadingBar"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}
