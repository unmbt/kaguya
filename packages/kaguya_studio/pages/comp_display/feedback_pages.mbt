///|
/// Page 9: Modal, AlertDialog & Drawer (`modal-drawer`)
fn page_modal_drawer(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let center_modal_open = @ui_reactive.use_signal(false)
  let cursor_modal_open = @ui_reactive.use_signal(false)
  let modal_status = @ui_reactive.use_signal("No modal opened yet")

  let alert_dialog_open = @ui_reactive.use_signal(false)
  let delete_count : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let alert_status = @ui_reactive.use_signal("Waiting for confirmation flow")

  let top_drawer_open = @ui_reactive.use_signal(false)
  let left_drawer_open = @ui_reactive.use_signal(false)
  let right_drawer_open = @ui_reactive.use_signal(false)
  let bottom_drawer_open = @ui_reactive.use_signal(false)
  let drawer_status = @ui_reactive.use_signal(
    zh_en(
      ctx, "选择任意方向体验双向滑入滑出与遮罩点击关闭", "Select any edge to preview bidirectional slide & mask dismissal",
    ),
  )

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

  let modal_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "可拖拽模态框 Modal (FromCenter / FromCursor)", "Draggable Modal (FromCenter / FromCursor)",
    ),
    description=zh_en(
      ctx, "支持从视口中心或触发光标位置展开并在关闭时沿原轨迹反向回弹；默认启用可拖拽标题栏（四边贴紧视窗边界限制，`draggable=true`）、加大尺寸可悬停关闭按钮；按下 `Esc` 可直接关闭最顶层弹窗，`Tab` / `Shift+Tab` 会将键盘焦点平滑锁定在对话框内部。",
      "120Hz FromCenter and FromCursor spring open/reverse-close animations with a draggable title bar clamped to all 4 viewport edges (`draggable=true`) and hoverable close button; pressing `Esc` closes the topmost modal and `Tab` / `Shift+Tab` cleanly traps keyboard focus inside the dialog.",
    ),
    code=modal_code,
    test_id="demo-modal",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(gap=8.0, flex_wrap=@ui_protocol.FlexWrap::Wrap, children=[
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
        ]),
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
    title=zh_en(ctx, "确认弹窗 AlertDialog", "Destructive AlertDialog"),
    description=zh_en(
      ctx, "用于不可逆破坏性操作前的二次确认流程（带语义 `destructive=true`）。",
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

  let drawer_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "四向滑出抽屉 Drawer (Top / Right / Bottom / Left)", "Directional Slide-Over Drawer (4 Edges)",
    ),
    description=zh_en(
      ctx, "支持顶部、右侧、底部、左侧四个方向双向 120Hz 滑入/滑出，默认附带半透明可点击关闭遮罩（show_mask=true, mask_closable=true）；按下 `Esc` 可关闭最顶层抽屉，且 `Tab` / `Shift+Tab` 自动将焦点约束在当前抽屉内。",
      "Slide-over sheets anchoring to Top, Right, Bottom, or Left edges with bidirectional 120Hz enter/exit motion and clickable mask (`show_mask=true, mask_closable=true`); pressing `Esc` closes the topmost drawer while `Tab` / `Shift+Tab` traps keyboard focus cleanly inside.",
    ),
    code=drawer_code,
    test_id="demo-drawer",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(gap=8.0, flex_wrap=@ui_protocol.FlexWrap::Wrap, children=[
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
        ]),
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

  let api = @chrome.api_table(ctx, title="Modal, AlertDialog & Drawer API", [
    (
      "modal(open, title?, animation?, draggable?)",
      "(Signal[Bool], String, ModalAnimation, Bool)",
      "FromCursor / true",
      zh_en(
        ctx, "全视口居中模态框，支持 FromCursor / FromCenter 弹簧动效、可拖拽标题栏与加大悬停高亮关闭按钮",
        "Viewport modal with FromCursor / FromCenter spring motion, draggable title bar, and larger hoverable close button",
      ),
    ),
    (
      "draggable",
      "Bool",
      "true",
      zh_en(
        ctx, "启用可拖拽标题栏，拖动时自动四边贴紧视窗边界限制不移出视口",
        "Enables title-bar dragging with strict 4-edge viewport boundary clamping",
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
    (
      "drawer(open, side?, size?)",
      "(Signal[Bool], DrawerSide, Float)",
      "Right / 360.0",
      zh_en(
        ctx, "支持 Top | Right | Bottom | Left 四向双向滑入/滑出抽屉",
        "Bidirectional slide-over drawer supporting Top | Right | Bottom | Left edges",
      ),
    ),
    (
      "show_mask / mask_closable / close_on_esc",
      "Bool / Bool / Bool",
      "true / true / true",
      zh_en(
        ctx, "抽屉暗色遮罩显示、点击遮罩关闭与按下 Esc 键关闭控制",
        "Drawer dimmed backdrop visibility, click-mask dismissal, and Escape key dismissal",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "弹窗与抽屉 Modal & Drawer", "Modal & Drawer"),
        subtitle=zh_en(
          ctx, "120Hz 弹簧模态框、破坏性操作确认框与四方向滑出抽屉，原生支持 Esc 关闭最顶层浮层与 Tab 焦点陷阱。",
          "120Hz spring Modals, destructive AlertDialogs, and 4-edge Drawers with topmost Esc dismissal and Tab focus trapping.",
        ),
        badge="Overlays",
        test_id="page-header-modal-drawer",
      ),
      @chrome.demo_grid([modal_demo, alert_dialog_demo]),
      @chrome.demo_grid([drawer_demo], single_col=true),
      api,
    ],
    test_id="page-modal-drawer",
  )

  let toc = [
    ("modal", zh_en(ctx, "模态框 Modal", "Modal")),
    ("alert-dialog", zh_en(ctx, "确认框 AlertDialog", "AlertDialog")),
    ("drawer", zh_en(ctx, "抽屉 Drawer", "Drawer")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Page 10: Message, Notification & Alert (`toast-alert`)
fn page_toast_alert(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let closable_visible = @ui_reactive.use_signal(true)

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

  let alert_code =
    #|let visible = @ui_reactive.use_signal(true)
    #|@ui_widgets.alert(
    #|  "HMR Connected",
    #|  description="Component hot swap is active on local dev host.",
    #|  variant=@ui_widgets.AlertVariant::Success,
    #|  closable=true,
    #|  visible~,
    #|)

  let message_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "全局轻提示 Message (顶部居中 · 3000ms 自动关闭)", "Top-Center Message Pills (3000ms Auto-Dismiss)",
    ),
    description=zh_en(
      ctx, "Naive UI 风格的顶部居中轻量提示胶囊（ctx.message / message_host），默认停留 3000ms 后自动平滑滑出消失，适合复制反馈与即时状态提示。",
      "Naive UI-style top-center message pills via ctx.message and message_host with 3000ms default auto-dismiss for concise action feedback.",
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
      ctx, "带标题、详细描述与语义强调色的右上角通知卡片（ctx.notify / toast_host），自动倒计时关闭且不遮挡右下角主题 FAB。",
      "Rich top-right notification cards with title, description, and semantic variants via ctx.notify & toast_host.",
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

  let alert_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "内联警告 Alert", "Inline Semantic Alerts"),
    description=zh_en(
      ctx, "四种语义色板（Info / Success / Warning / Danger）及带折叠退场动效的可关闭警告。",
      "Four semantic variants plus a closable alert with restore control.",
    ),
    code=alert_code,
    test_id="demo-alert",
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
        @ui_widgets.divider(),
        @ui_widgets.alert(
          "Closable Banner",
          description="Click close to play the 120Hz exit animation, then restore it below.",
          variant=@ui_widgets.AlertVariant::Info,
          closable=true,
          visible=closable_visible,
          test_id="alert-closable",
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
                if closable_visible.get() {
                  "Banner state: Visible"
                } else {
                  "Banner state: Dismissed"
                }
              },
              size=12.5,
              muted=true,
            ),
          ],
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Message, Notification & Alert API", [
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
        "Enqueue an auto-dismissing message or notification (Naive UI 3000ms default; 0.0 persists) and return its ID",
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
    (
      "alert(title, description?, variant?, closable?, visible?)",
      "(String, String?, AlertVariant, Bool, Signal[Bool]?)",
      "Info / false",
      zh_en(
        ctx, "内联语义提示条，支持关闭退场动效", "Inline alert banner with exit motion",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(
          ctx, "消息、通知与警告 Message, Notification & Alert", "Message, Notification & Alert",
        ),
        subtitle=zh_en(
          ctx, "Naive UI 风格的顶部居中 Message 轻提示、右上角富文本 Notification 与内联语义 Alert。",
          "Naive UI-style top-center Message pills, top-right rich Notifications, and inline semantic Alerts.",
        ),
        badge="Feedback",
        test_id="page-header-toast-alert",
      ),
      @chrome.demo_grid([message_demo, toast_demo]),
      @chrome.demo_grid([alert_demo], single_col=true),
      api,
    ],
    test_id="page-toast-alert",
  )

  let toc = [
    ("message", zh_en(ctx, "轻提示 Message", "Message Pills")),
    ("toast", zh_en(ctx, "富通知 Notification", "Rich Notifications")),
    ("alert", zh_en(ctx, "内联警告 Alert", "Inline Alert")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Page 11: Tooltip, Popconfirm, DropdownMenu & ContextMenu (`menus-tooltip`)
fn page_menus_tooltip(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let popconfirm_count : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let dropdown_open = @ui_reactive.use_signal(false)
  let dropdown_action = @ui_reactive.use_signal("None selected yet")
  let area_ctx_open = @ui_reactive.use_signal(false)
  let ctx_menu_open = @ui_reactive.use_signal(false)
  let ctx_action = @ui_reactive.use_signal(
    zh_en(
      ctx, "在下方虚线区域任意位置右键点击以呼出菜单", "Right-click anywhere inside the interactive surface below",
    ),
  )

  let tooltip_code =
    #|@ui_widgets.tooltip(
    #|  "Compile pure Native AOT release binary",
    #|  @ui_widgets.button(
    #|    "Build Release",
    #|    variant=@ui_widgets.ButtonVariant::Primary,
    #|    on_click=fn() { ctx.message("Build triggered!", variant=@ui_widgets.ToastVariant::Success) },
    #|  ),
    #|)

  let popconfirm_code =
    #|// Floating PositionMode::Fixed overlay (zero layout shift) + Naive UI symmetric zoom/fade
    #|@ui_widgets.popconfirm(
    #|  "Delete Artifact",
    #|  "Remove cached build outputs permanently?",
    #|  confirm_label="Delete",
    #|  cancel_label="Keep",
    #|  on_confirm=fn() { ... },
    #|)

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

  let tooltip_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "悬浮提示 Tooltip", "Hover Tooltips"),
    description=zh_en(
      ctx, "将鼠标悬停在任意按钮上方查看自适应定位浮层（pointer_events_none 不拦截事件），直接点击按钮同样立即响应。",
      "Hover over any button for a viewport-clamped floating tooltip (pointer_events_none); clicking each trigger fires its real on_click handler cleanly.",
    ),
    code=tooltip_code,
    test_id="demo-tooltip",
    fn() {
      @ui_dsl.row(
        gap=12.0,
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

  let popconfirm_demo = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "气泡确认 Popconfirm", "Floating Popconfirm"),
    description=zh_en(
      ctx, "基于 `PositionMode::Fixed` 的悬浮覆盖确认气泡，完全不占原界面布局空间，搭配 Naive UI 风格双向缩放渐入渐出动画。",
      "Floating `PositionMode::Fixed` confirmation overlay that never shifts surrounding layout, paired with Naive UI symmetric zoom/fade enter & exit transitions.",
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
          gap=8.0,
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

  let api = @chrome.api_table(ctx, title="Menus & Tooltip API", [
    (
      "tooltip(text, trigger)",
      "(String, @ui_dsl.Node)",
      "—",
      zh_en(
        ctx, "为任意触发节点附加自适应定位且不阻挡点击的悬停提示浮层",
        "Wraps any trigger node with a viewport-clamped pointer-events-none hover tooltip",
      ),
    ),
    (
      "popconfirm(trigger_label, message, on_confirm~)",
      "(String, String, () -> Unit)",
      "—",
      zh_en(
        ctx, "基于 PositionMode::Fixed 的悬浮确认气泡（零布局位移），配备 Naive UI 双向缩放渐入渐出动画",
        "Floating PositionMode::Fixed confirmation overlay (zero layout shift) with Naive UI symmetric zoom/fade animation",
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
        ctx, "右键交互区域包装器，在鼠标指针 (x, y) 处自动弹出、防视口溢出，并附带打开/关闭对称缩放渐入渐出动画",
        "Right-click area wrapper opening a viewport-clamped context menu at cursor (x, y) with symmetric open/close zoom/fade animation",
      ),
    ),
    (
      "context_menu(open, items, anchor_x?, anchor_y?, anchor_x_sig?, anchor_y_sig?, width?)",
      "(Signal[Bool], Array[MenuActionItem], ...)",
      "width=204.0",
      zh_en(
        ctx, "受控固定定位上下文菜单（支持静态/响应式锚点、对称缩放淡入淡出动效与 Esc/外部点击关闭）",
        "Controlled context menu with static/reactive coordinates, symmetric open/close zoom/fade animation, click-outside, and Esc dismissal",
      ),
    ),
    (
      "MenuActionItem::new(id~, label~, shortcut?, disabled?, destructive?, on_select)",
      "MenuActionItem",
      "—",
      zh_en(
        ctx, "统一菜单动作描述结构体", "Shared action item descriptor across menus",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "菜单与提示 Menus & Tooltip", "Menus & Tooltip"),
        subtitle=zh_en(
          ctx, "悬浮提示、内联气泡确认、下拉菜单与坐标锚定上下文菜单。",
          "Tooltip, Popconfirm, DropdownMenu, and coordinate-anchored ContextMenu.",
        ),
        badge="Overlays",
        test_id="page-header-menus-tooltip",
      ),
      @chrome.demo_grid([
        tooltip_demo, popconfirm_demo, dropdown_demo, context_demo,
      ]),
      api,
    ],
    test_id="page-menus-tooltip",
  )

  let toc = [
    ("tooltip", zh_en(ctx, "悬浮提示 Tooltip", "Tooltip")),
    ("popconfirm", zh_en(ctx, "气泡确认 Popconfirm", "Popconfirm")),
    ("dropdown-menu", zh_en(ctx, "下拉菜单 DropdownMenu", "DropdownMenu")),
    ("context-menu", zh_en(ctx, "上下文菜单 ContextMenu", "ContextMenu")),
    ("api", "API"),
  ]
  (node, toc)
}
