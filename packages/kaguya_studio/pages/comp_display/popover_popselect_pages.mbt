///|
/// Dedicated showcase page for `@ui_widgets.popover` strictly aligned with all
/// 11 official Naive UI demos (`D:\project\npm\naive-ui\src\popover\demos\zhCN\`):
/// 1. basic, 2. trigger, 3. delay, 4. no-arrow, 5. event, 6. placement,
/// 7. raw-content, 8. style, 9. trigger-width, 10. manual-position, 11. slots.
fn page_popover(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let manual_trigger_open = @ui_reactive.use_signal(false)
  let event_manual_open = @ui_reactive.use_signal(false)
  let overlap_sig = @ui_reactive.use_signal(false)
  let manual_pos_open = @ui_reactive.use_signal(false)
  let manual_pos_pt : @ui_reactive.Signal[(Float, Float)] = @ui_reactive.use_signal(
    ((0.0 : Float), (0.0 : Float)),
  )

  let long_poem_lines =
    #|演员失业 电缆失窃
    #|共享富裕 共享恐惧
    #|东方睡衣 涌上街头
    #|街头嘈杂 公共聋哑
    #|紧急换电缆 循环追捕令
    #|紧急换电缆 循环追捕令
    #|我有迷魂 额头滚烫
    #|我有迷魂 人间明暗
    #|鸟兽暗语 危险消息
    #|自然友谊 自然躲避
    #|西郊有密林 助君出重围
    #|西郊有密林 助君出重围

  // 1. 基础用法 (basic.demo.vue)
  let demo_basic = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "基础用法", "Basic"),
    description=zh_en(
      ctx, "默认悬浮触发，箭头自动指向触发元素中心。", "Default hover trigger with centered arrow pointing at the trigger.",
    ),
    code=(
      #|@ui_widgets.popover(
      #|  trigger_mode=@ui_widgets.PopoverTrigger::Hover,
      #|  trigger=fn() { @ui_widgets.button("悬浮", variant=@ui_widgets.ButtonVariant::Secondary) },
      #|  content=fn() { @ui_dsl.text("或许不想知道你的花园长得咋样") },
      #|)
    ),
    test_id="demo-popover-basic",
    fn() {
      @ui_widgets.popover(
        trigger_mode=@ui_widgets.PopoverTrigger::Hover,
        placement=@ui_base.FloatingPlacement::Top,
        test_id="popover-basic",
        trigger=fn() {
          @ui_widgets.button(
            zh_en(ctx, "悬浮", "Hover"),
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="popover-basic-trigger",
          )
        },
        content=fn() {
          themed_text(
            zh_en(
              ctx, "或许不想知道你的花园长得咋样", "Maybe you don't want to know how your garden grows",
            ),
            size=13.5,
          )
        },
      )
    },
  )

  // 2. 触发方式 (trigger.demo.vue)
  let demo_trigger = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "触发方式", "Trigger"),
    description=zh_en(
      ctx, "支持悬浮、悬浮（忽略主体 keep_alive_on_hover=false）、点击、聚焦与手动五种触发行为。",
      "Supports hover, hover without keep-alive on body, click, focus, and manual triggers.",
    ),
    code=(
      #|@ui_widgets.popover(trigger_mode=@ui_widgets.PopoverTrigger::Hover, ...)
      #|@ui_widgets.popover(trigger_mode=@ui_widgets.PopoverTrigger::Hover, keep_alive_on_hover=false, ...)
      #|@ui_widgets.popover(trigger_mode=@ui_widgets.PopoverTrigger::Click, ...)
      #|@ui_widgets.popover(trigger_mode=@ui_widgets.PopoverTrigger::Focus, ...)
      #|@ui_widgets.popover(trigger_mode=@ui_widgets.PopoverTrigger::Manual, open=show, ...)
    ),
    test_id="demo-popover-trigger",
    fn() {
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        cross_gap=8.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          @ui_widgets.popover(
            trigger_mode=@ui_widgets.PopoverTrigger::Hover,
            test_id="popover-trig-hover",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "悬浮", "Hover"),
                variant=@ui_widgets.ButtonVariant::Secondary,
              )
            },
            content=fn() {
              themed_text(
                "I wish they all could be California girls",
                size=13.5,
              )
            },
          ),
          @ui_widgets.popover(
            trigger_mode=@ui_widgets.PopoverTrigger::Hover,
            keep_alive_on_hover=false,
            test_id="popover-trig-hover-no-keep",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "悬浮（忽略主体）", "Hover (ignore body)"),
                variant=@ui_widgets.ButtonVariant::Secondary,
              )
            },
            content=fn() {
              themed_text(
                "I wish they all could be California girls",
                size=13.5,
              )
            },
          ),
          @ui_widgets.popover(
            trigger_mode=@ui_widgets.PopoverTrigger::Click,
            test_id="popover-trig-click",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "点击", "Click"),
                variant=@ui_widgets.ButtonVariant::Secondary,
              )
            },
            content=fn() {
              themed_text(
                "I wish they all could be California girls",
                size=13.5,
              )
            },
          ),
          @ui_widgets.popover(
            trigger_mode=@ui_widgets.PopoverTrigger::Focus,
            test_id="popover-trig-focus",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "聚焦", "Focus"),
                variant=@ui_widgets.ButtonVariant::Secondary,
              )
            },
            content=fn() {
              themed_text(
                "I wish they all could be California girls",
                size=13.5,
              )
            },
          ),
          @ui_widgets.popover(
            trigger_mode=@ui_widgets.PopoverTrigger::Manual,
            open=manual_trigger_open,
            test_id="popover-trig-manual",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "手动", "Manual"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                on_click=fn() { manual_trigger_open.update(fn(v) { !v }) },
              )
            },
            content=fn() {
              themed_text(
                "I wish they all could be California girls",
                size=13.5,
              )
            },
          ),
        ],
      )
    },
  )

  // 3. 延迟 (delay.demo.vue)
  let demo_delay = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "延迟", "Delay"),
    description=zh_en(
      ctx, "通过 delay_ms 与 leave_delay_ms 分别设定悬浮弹出延迟与关闭延迟。",
      "Configure hover open delay (`delay_ms`) and close duration (`leave_delay_ms`).",
    ),
    code=(
      #|@ui_widgets.popover(
      #|  trigger_mode=@ui_widgets.PopoverTrigger::Hover,
      #|  delay_ms=500.0,
      #|  leave_delay_ms=500.0,
      #|  trigger=fn() { @ui_widgets.button("延迟 500ms, 持续 500ms") },
      #|  content=fn() { @ui_dsl.text("Lately did you ever feel the pain ...") },
      #|)
    ),
    test_id="demo-popover-delay",
    fn() {
      @ui_widgets.popover(
        trigger_mode=@ui_widgets.PopoverTrigger::Hover,
        delay_ms=500.0,
        leave_delay_ms=500.0,
        test_id="popover-delay",
        trigger=fn() {
          @ui_widgets.button(
            zh_en(
              ctx, "延迟 500ms, 持续 500ms", "Delay 500ms, Duration 500ms",
            ),
            variant=@ui_widgets.ButtonVariant::Secondary,
          )
        },
        content=fn() {
          themed_text(
            "Lately did you ever feel the pain In the morning rain as it soaks it to the bone",
            size=13.5,
          )
        },
      )
    },
  )

  // 4. 不要箭头 (no-arrow.demo.vue)
  let demo_no_arrow = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "不要箭头", "No Arrow"),
    description=zh_en(
      ctx, "设置 show_arrow=false 隐藏箭头。", "Hide the arrow indicator with `show_arrow=false`.",
    ),
    code=(
      #|@ui_widgets.popover(
      #|  trigger_mode=@ui_widgets.PopoverTrigger::Hover,
      #|  show_arrow=false,
      #|  trigger=fn() { @ui_widgets.button("悬浮") },
      #|  content=fn() { @ui_dsl.text("没有箭头就是矩形了") },
      #|)
    ),
    test_id="demo-popover-no-arrow",
    fn() {
      @ui_widgets.popover(
        trigger_mode=@ui_widgets.PopoverTrigger::Hover,
        show_arrow=false,
        test_id="popover-no-arrow",
        trigger=fn() {
          @ui_widgets.button(
            zh_en(ctx, "悬浮", "Hover"),
            variant=@ui_widgets.ButtonVariant::Secondary,
          )
        },
        content=fn() {
          themed_text(
            zh_en(
              ctx, "没有箭头就是矩形了", "Without arrow it's just a box",
            ),
            size=13.5,
          )
        },
      )
    },
  )

  // 5. 事件 (event.demo.vue)
  let handle_show_evt = fn(show : Bool) {
    ctx.message(
      if show {
        "show"
      } else {
        "hide"
      },
      variant=@ui_widgets.ToastVariant::Success,
    )
  }
  let demo_event = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "事件", "Event"),
    description=zh_en(
      ctx, "通过 on_open_change 监听浮层打开与关闭事件。", "Listen to visibility changes via `on_open_change`.",
    ),
    code=(
      #|@ui_widgets.popover(
      #|  placement=@ui_base.FloatingPlacement::Bottom,
      #|  trigger_mode=@ui_widgets.PopoverTrigger::Click,
      #|  on_open_change=fn(show) { ctx.message(if show { "show" } else { "hide" }) },
      #|  ...,
      #|)
    ),
    test_id="demo-popover-event",
    fn() {
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        cross_gap=8.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          @ui_widgets.popover(
            placement=@ui_base.FloatingPlacement::Bottom,
            trigger_mode=@ui_widgets.PopoverTrigger::Hover,
            on_open_change=handle_show_evt,
            test_id="popover-evt-hover",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "悬浮", "Hover"),
                variant=@ui_widgets.ButtonVariant::Secondary,
              )
            },
            content=fn() {
              themed_text(
                zh_en(
                  ctx, "我希望她们都是加州女孩", "I wish they all could be California girls",
                ),
                size=13.5,
              )
            },
          ),
          @ui_widgets.popover(
            placement=@ui_base.FloatingPlacement::Bottom,
            trigger_mode=@ui_widgets.PopoverTrigger::Click,
            on_open_change=handle_show_evt,
            test_id="popover-evt-click",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "点击", "Click"),
                variant=@ui_widgets.ButtonVariant::Secondary,
              )
            },
            content=fn() {
              themed_text(
                zh_en(
                  ctx, "我希望她们都是加州女孩", "I wish they all could be California girls",
                ),
                size=13.5,
              )
            },
          ),
          @ui_widgets.popover(
            open=event_manual_open,
            placement=@ui_base.FloatingPlacement::Bottom,
            trigger_mode=@ui_widgets.PopoverTrigger::Manual,
            on_open_change=handle_show_evt,
            test_id="popover-evt-manual",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "点击", "Manual"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                on_click=fn() {
                  let next = !event_manual_open.peek()
                  event_manual_open.set(next)
                  handle_show_evt(next)
                },
              )
            },
            content=fn() {
              themed_text(
                zh_en(
                  ctx, "我希望她们都是加州女孩", "I wish they all could be California girls",
                ),
                size=13.5,
              )
            },
          ),
        ],
      )
    },
  )

  // 6. 位置 (placement.demo.vue) — Exact Naive UI 12-way grid + overlap switch
  let make_place_btn = fn(
    label : String,
    p : @ui_base.FloatingPlacement,
    tid : String,
  ) -> @ui_dsl.Node {
    @ui_widgets.popover(
      placement=p,
      trigger_mode=@ui_widgets.PopoverTrigger::Click,
      overlap_signal=overlap_sig,
      test_id=tid,
      trigger=fn() {
        @ui_dsl.row(
          width=@ui_protocol.Size::Px(116.0),
          justify=@ui_protocol.Justify::Center,
          children=[
            @ui_widgets.button(
              label,
              variant=@ui_widgets.ButtonVariant::Secondary,
              size=@ui_dsl.ControlSize::Small,
              block=true,
            ),
          ],
        )
      },
      content=fn() {
        themed_text(
          zh_en(ctx, "啊！", "Oops!"),
          size=36.0,
          weight=@ui_protocol.FontWeight::Regular,
        )
      },
    )
  }
  let spacer_cell = fn() -> @ui_dsl.Node {
    @ui_dsl.column(width=@ui_protocol.Size::Px(116.0), children=[])
  }
  let demo_placement = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "位置", "Placement"),
    description=zh_en(
      ctx, "支持 12 个方位弹出，可切换 overlap 覆盖触发元素。",
      "Supports all 12 placements and an `overlap` toggle to cover the trigger.",
    ),
    code=(
      #|@ui_widgets.switch_toggle(overlap, label="覆盖触发元素")
      #|@ui_widgets.popover(
      #|  placement=@ui_base.FloatingPlacement::TopStart,
      #|  overlap_signal=overlap,
      #|  trigger_mode=@ui_widgets.PopoverTrigger::Click,
      #|  ...,
      #|)
    ),
    test_id="demo-popover-placement",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.switch_toggle(
          overlap_sig,
          label=zh_en(ctx, "覆盖触发元素", "Overlap trigger"),
          test_id="popover-overlap-switch",
        ),
        @ui_widgets.divider(),
        @ui_dsl.column(
          width=@ui_protocol.Size::Fill,
          align=@ui_protocol.Align::Center,
          gap=10.0,
          children=[
            @ui_dsl.row(gap=10.0, children=[
              make_place_btn(
                "Top Start",
                @ui_base.FloatingPlacement::TopStart,
                "popover-pos-top-start",
              ),
              make_place_btn(
                "Top",
                @ui_base.FloatingPlacement::Top,
                "popover-pos-top",
              ),
              make_place_btn(
                "Top End",
                @ui_base.FloatingPlacement::TopEnd,
                "popover-pos-top-end",
              ),
            ]),
            @ui_dsl.row(gap=10.0, children=[
              make_place_btn(
                "Left Start",
                @ui_base.FloatingPlacement::LeftStart,
                "popover-pos-left-start",
              ),
              spacer_cell(),
              make_place_btn(
                "Right Start",
                @ui_base.FloatingPlacement::RightStart,
                "popover-pos-right-start",
              ),
            ]),
            @ui_dsl.row(gap=10.0, children=[
              make_place_btn(
                "Left",
                @ui_base.FloatingPlacement::Left,
                "popover-pos-left",
              ),
              spacer_cell(),
              make_place_btn(
                "Right",
                @ui_base.FloatingPlacement::Right,
                "popover-pos-right",
              ),
            ]),
            @ui_dsl.row(gap=10.0, children=[
              make_place_btn(
                "Left End",
                @ui_base.FloatingPlacement::LeftEnd,
                "popover-pos-left-end",
              ),
              spacer_cell(),
              make_place_btn(
                "Right End",
                @ui_base.FloatingPlacement::RightEnd,
                "popover-pos-right-end",
              ),
            ]),
            @ui_dsl.row(gap=10.0, children=[
              make_place_btn(
                "Bottom Start",
                @ui_base.FloatingPlacement::BottomStart,
                "popover-pos-bottom-start",
              ),
              make_place_btn(
                "Bottom",
                @ui_base.FloatingPlacement::Bottom,
                "popover-pos-bottom",
              ),
              make_place_btn(
                "Bottom End",
                @ui_base.FloatingPlacement::BottomEnd,
                "popover-pos-bottom-end",
              ),
            ]),
          ],
        ),
      ])
    },
  )

  // 7. 不用基础样式 (raw-content.demo.vue)
  let demo_raw = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "不用基础样式", "Raw Content"),
    description=zh_en(
      ctx, "设定 raw=true 与 show_arrow=false 后完全移除默认容器样式，自由定制弹层内容。",
      "Disable default container chrome with `raw=true` and `show_arrow=false`.",
    ),
    code=(
      #|@ui_widgets.popover(
      #|  trigger_mode=@ui_widgets.PopoverTrigger::Hover,
      #|  raw=true,
      #|  show_arrow=false,
      #|  trigger=fn() { @ui_widgets.button("悬浮") },
      #|  content=fn() { @ui_dsl.column(width=@ui_protocol.Size::Px(100.0), height=@ui_protocol.Size::Px(100.0), bg=@ui_protocol.Color::hex(0xDC2626U), children=[...]) },
      #|)
    ),
    test_id="demo-popover-raw",
    fn() {
      @ui_widgets.popover(
        trigger_mode=@ui_widgets.PopoverTrigger::Hover,
        raw=true,
        show_arrow=false,
        test_id="popover-raw",
        trigger=fn() {
          @ui_widgets.button(
            zh_en(ctx, "悬浮", "Hover"),
            variant=@ui_widgets.ButtonVariant::Secondary,
          )
        },
        content=fn() {
          @ui_dsl.column(
            width=@ui_protocol.Size::Px(120.0),
            height=@ui_protocol.Size::Px(120.0),
            padding=@ui_protocol.Edge::all(8.0),
            bg=@ui_protocol.Color::hex(0xDC2626U),
            children=[
              @ui_dsl.text(
                "Who kicks a hole in the sky so the heaven cry over me.",
                size=12.5,
                color=@ui_protocol.Color::hex(0xFFFFFFU),
              ),
            ],
          )
        },
      )
    },
  )

  // 8. 样式 (style.demo.vue) — All 6 Naive UI style/scrollable/padding examples
  let demo_style = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "样式", "Style"),
    description=zh_en(
      ctx, "可以设定固定宽度、最大宽度、可滚动最大高度，以及分别覆盖整体、header 与 content 的 padding。",
      "Customize width, max_width, scrollable max_height, and outer/header/content padding.",
    ),
    code=(
      #|@ui_widgets.popover(width=500.0, trigger_mode=@ui_widgets.PopoverTrigger::Click, ...)
      #|@ui_widgets.popover(max_width=100.0, trigger_mode=@ui_widgets.PopoverTrigger::Click, ...)
      #|@ui_widgets.popover(max_height=240.0, scrollable=true, trigger_mode=@ui_widgets.PopoverTrigger::Click, ...)
      #|@ui_widgets.popover(max_height=240.0, scrollable=true, content_padding=@ui_protocol.Edge::all(0.0), ...)
    ),
    test_id="demo-popover-style",
    fn() {
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=8.0,
        cross_gap=8.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          @ui_widgets.popover(
            width=500.0,
            trigger_mode=@ui_widgets.PopoverTrigger::Click,
            test_id="popover-style-w500",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "宽度 500px", "Width 500px"),
                variant=@ui_widgets.ButtonVariant::Secondary,
              )
            },
            content=fn() {
              themed_text(
                zh_en(ctx, "长得像根条一样", "Looks like a long bar"),
                size=13.5,
              )
            },
          ),
          @ui_widgets.popover(
            max_width=100.0,
            trigger_mode=@ui_widgets.PopoverTrigger::Click,
            test_id="popover-style-mw100",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "最大宽度 100px", "Max Width 100px"),
                variant=@ui_widgets.ButtonVariant::Secondary,
              )
            },
            content=fn() {
              themed_text(
                zh_en(
                  ctx, "内容长度不确定的时候，设置最大宽度可能更好看",
                  "Setting max-width looks better when content length varies",
                ),
                size=13.0,
              )
            },
          ),
          @ui_widgets.popover(
            max_height=180.0,
            scrollable=true,
            trigger_mode=@ui_widgets.PopoverTrigger::Click,
            test_id="popover-style-scroll",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "最大高度 240px", "Max Height 240px"),
                variant=@ui_widgets.ButtonVariant::Secondary,
              )
            },
            content=fn() { themed_text(long_poem_lines, size=13.0) },
          ),
          @ui_widgets.popover(
            max_height=180.0,
            scrollable=true,
            content_padding=@ui_protocol.Edge::all(0.0),
            trigger_mode=@ui_widgets.PopoverTrigger::Click,
            test_id="popover-style-scroll-nopad",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "可滚动 & 无 padding", "Scrollable & No Padding"),
                variant=@ui_widgets.ButtonVariant::Secondary,
              )
            },
            content=fn() { themed_text(long_poem_lines, size=13.0) },
          ),
          @ui_widgets.popover(
            trigger_mode=@ui_widgets.PopoverTrigger::Click,
            header_padding=@ui_protocol.Edge::all(0.0),
            content_padding=@ui_protocol.Edge::all(0.0),
            test_id="popover-style-hdr-nopad",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "有 header & 无 padding", "Header & No Padding"),
                variant=@ui_widgets.ButtonVariant::Secondary,
              )
            },
            header=fn() {
              themed_text(
                zh_en(ctx, "下面就是分割线", "Divider below"),
                size=13.5,
                weight=@ui_protocol.FontWeight::SemiBold,
              )
            },
            content=fn() {
              themed_text(
                zh_en(ctx, "上面就是分割线", "Divider above"),
                size=13.5,
              )
            },
          ),
          @ui_widgets.popover(
            trigger_mode=@ui_widgets.PopoverTrigger::Click,
            padding=@ui_protocol.Edge::all(0.0),
            test_id="popover-style-nopad",
            trigger=fn() {
              @ui_widgets.button(
                zh_en(ctx, "没有 padding", "No Padding"),
                variant=@ui_widgets.ButtonVariant::Secondary,
              )
            },
            content=fn() {
              themed_text(
                zh_en(
                  ctx, "你可以随便放点什么", "Put anything you want here",
                ),
                size=13.5,
              )
            },
          ),
        ],
      )
    },
  )

  // 9. 使用触发元素的宽度 (trigger-width.demo.vue)
  let demo_trigger_width = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "使用触发元素的宽度", "Use Trigger Width"),
    description=zh_en(
      ctx, "设定 match_trigger_width=true 使 popover 的宽度等于触发元素。",
      "Set `match_trigger_width=true` so the popover matches its trigger's width.",
    ),
    code=(
      #|@ui_widgets.popover(
      #|  match_trigger_width=true,
      #|  trigger=fn() { @ui_widgets.button("I would like to leave this city") },
      #|  content=fn() { @ui_dsl.text("This old town don't smell too pretty ...") },
      #|)
    ),
    test_id="demo-popover-trigger-width",
    fn() {
      @ui_widgets.popover(
        match_trigger_width=true,
        test_id="popover-trigger-width",
        trigger=fn() {
          @ui_widgets.button(
            "I would like to leave this city",
            variant=@ui_widgets.ButtonVariant::Secondary,
          )
        },
        content=fn() {
          themed_text(
            "This old town don't smell too pretty and I can feel the warning signs running around my mind",
            size=13.0,
          )
        },
      )
    },
  )

  // 10. 手动定位 (manual-position.demo.vue)
  let demo_manual_pos = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "手动定位", "Manual Position"),
    description=zh_en(
      ctx, "注意：手动定位时 trigger_mode 必须为 Manual，点击绿色区域任意坐标弹出信息。",
      "Requires `trigger_mode=Manual`; click anywhere inside the green area to position the popover at the cursor.",
    ),
    code=(
      #|@ui_widgets.popover(
      #|  open=show_popover,
      #|  anchor_point=click_xy,
      #|  trigger_mode=@ui_widgets.PopoverTrigger::Manual,
      #|  trigger=fn() { @ui_dsl.group(children=[]) },
      #|  content=fn() { @ui_dsl.text("厉害！") },
      #|)
    ),
    test_id="demo-popover-manual-position",
    fn() {
      let click_zone = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(200.0),
          @ui_dsl.h(160.0),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
          @ui_dsl.bg(@ui_protocol.Color::rgba(0, 128, 0, 0.45)),
          @ui_dsl.align(@ui_protocol.Align::Center),
          @ui_dsl.justify(@ui_protocol.Justify::Center),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        ]),
        test_id="popover-manual-zone",
        children=[
          @ui_dsl.text(
            zh_en(ctx, "点击任意位置", "Click anywhere"),
            size=13.0,
            color=@ui_protocol.Color::hex(0xFFFFFFU),
          ),
        ],
      )
      let hid = @ui_protocol.register_handler(fn(ev) {
        match ev {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::Click,
            x~,
            y~,
            ..
          ) =>
            if manual_pos_open.peek() {
              manual_pos_open.set(false)
            } else {
              manual_pos_pt.set((x, y))
              manual_pos_open.set(true)
            }
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        click_zone.id(),
        @ui_protocol.EventKind::Click,
        hid,
      )
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
      @ui_dsl.column(gap=8.0, children=[
        click_zone,
        @ui_widgets.popover(
          open=manual_pos_open,
          anchor_point=manual_pos_pt,
          trigger_mode=@ui_widgets.PopoverTrigger::Manual,
          placement=@ui_base.FloatingPlacement::Top,
          test_id="popover-manual-pos",
          trigger=fn() { @ui_dsl.group(children=[]) },
          content=fn() {
            themed_text(zh_en(ctx, "厉害！", "Awesome!"), size=13.5)
          },
        ),
      ])
    },
  )

  // 11. 插槽 (slots.demo.vue)
  let demo_slots = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "插槽", "Slots"),
    description=zh_en(
      ctx, "使用 header 与 footer 插槽来自定义标题或底部内容，并自动绘制分割线。",
      "Use `header` and `footer` slots with built-in full-bleed dividers.",
    ),
    code=(
      #|@ui_widgets.popover(
      #|  trigger_mode=@ui_widgets.PopoverTrigger::Click,
      #|  trigger=fn() { @ui_widgets.button("提供这个接口是因为分割线不好写") },
      #|  header=fn() { @ui_dsl.text("下面就是分割线", weight=@ui_protocol.FontWeight::SemiBold) },
      #|  content=fn() { @ui_dsl.text("内容") },
      #|  footer=fn() { @ui_dsl.text("上面就是分割线") },
      #|)
    ),
    test_id="demo-popover-slots",
    fn() {
      @ui_widgets.popover(
        trigger_mode=@ui_widgets.PopoverTrigger::Click,
        test_id="popover-slots",
        trigger=fn() {
          @ui_widgets.button(
            zh_en(
              ctx, "提供这个接口是因为分割线不好写", "Header & Footer Slots",
            ),
            variant=@ui_widgets.ButtonVariant::Secondary,
          )
        },
        header=fn() {
          themed_text(
            zh_en(ctx, "下面就是分割线", "Divider below"),
            size=13.5,
            weight=@ui_protocol.FontWeight::SemiBold,
          )
        },
        content=fn() {
          themed_text(zh_en(ctx, "内容", "Body content"), size=13.5)
        },
        footer=fn() {
          themed_text(
            zh_en(ctx, "上面就是分割线", "Divider above"),
            size=13.0,
          )
        },
      )
    },
  )

  let api = @chrome.api_table(ctx, title="Popover API", [
    (
      "trigger_mode",
      "PopoverTrigger",
      "Hover",
      zh_en(
        ctx, "触发方式：Hover / Click / Focus / Manual", "Trigger mode",
      ),
    ),
    (
      "placement",
      "FloatingPlacement",
      "Top",
      zh_en(
        ctx, "12 向弹出位置，支持自动 flip / shift", "12-way placement",
      ),
    ),
    (
      "show_arrow",
      "Bool",
      "true",
      zh_en(
        ctx, "是否显示指向触发元素中心的箭头", "Show centered arrow",
      ),
    ),
    (
      "keep_alive_on_hover",
      "Bool",
      "true",
      zh_en(
        ctx, "Hover 模式下鼠标移入浮层主体时是否保持显示", "Keep open when hovering body",
      ),
    ),
    (
      "delay_ms / leave_delay_ms",
      "Float / Float",
      "0.0 / 100.0",
      zh_en(
        ctx, "悬浮弹出延迟与关闭延迟（ms）", "Open & close hover delays",
      ),
    ),
    (
      "overlap / overlap_signal",
      "Bool / Signal[Bool]?",
      "false / None",
      zh_en(ctx, "是否覆盖触发元素", "Overlap trigger element"),
    ),
    (
      "raw",
      "Bool",
      "false",
      zh_en(
        ctx, "是否移除默认背景、边框与内边距样式", "Disable default chrome",
      ),
    ),
    (
      "scrollable / max_height",
      "Bool / Float?",
      "false / None",
      zh_en(
        ctx, "内容超出最大高度时启用滚动容器", "Enable scrollable body",
      ),
    ),
    (
      "match_trigger_width",
      "Bool",
      "false",
      zh_en(
        ctx, "使 popover 宽度与触发元素宽度保持一致", "Match trigger width",
      ),
    ),
    (
      "anchor_point",
      "Signal[(Float, Float)]?",
      "None",
      zh_en(
        ctx, "手动定位坐标 (x, y)，配合 Manual 模式使用", "Manual (x, y) anchor",
      ),
    ),
    (
      "header / footer",
      "(() -> Node)?",
      "None",
      zh_en(
        ctx, "头尾插槽，自动渲染分割线", "Header & footer slots",
      ),
    ),
    (
      "on_open_change",
      "(Bool) -> Unit",
      "noop",
      zh_en(
        ctx, "显示状态变化时的回调函数", "Visibility change callback",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "弹出信息 Popover", "Popover"),
        subtitle=zh_en(
          ctx, "Popover 在内容周围弹出一些隐藏的信息。支持 12 向定位、箭头居中锚定、延迟、覆盖、自定义样式、手动定位与头尾插槽。",
          "Pop up hidden information around a trigger with 12-way placement, trigger-centered arrow, delay, overlap, raw mode, manual coordinates, and slots.",
        ),
        badge="ui_widgets",
        test_id="page-header-popover",
      ),
      @chrome.demo_grid([
        demo_basic, demo_trigger, demo_delay, demo_no_arrow, demo_event, demo_placement,
        demo_raw, demo_style, demo_trigger_width, demo_manual_pos, demo_slots,
      ]),
      api,
    ],
    test_id="page-comp-popover",
  )
  (
    page,
    [
      ("basic", zh_en(ctx, "基础用法", "Basic")),
      ("trigger", zh_en(ctx, "触发方式", "Trigger")),
      ("delay", zh_en(ctx, "延迟", "Delay")),
      ("no-arrow", zh_en(ctx, "不要箭头", "No Arrow")),
      ("event", zh_en(ctx, "事件", "Event")),
      ("placement", zh_en(ctx, "位置", "Placement")),
      ("raw", zh_en(ctx, "不用基础样式", "Raw Content")),
      ("style", zh_en(ctx, "样式", "Style")),
      (
        "trigger-width",
        zh_en(ctx, "使用触发元素的宽度", "Trigger Width"),
      ),
      ("manual-position", zh_en(ctx, "手动定位", "Manual Position")),
      ("slots", zh_en(ctx, "插槽", "Slots")),
      ("api", "API"),
    ],
  )
}

///|
/// Dedicated showcase page for `@ui_widgets.popselect` & `@ui_widgets.popselect_multiple`
/// strictly aligned with all 5 official Naive UI demos
/// (`D:\project\npm\naive-ui\src\popselect\demos\zhCN\`):
/// 1. basic, 2. size, 3. scrollable, 4. multiple, 5. slot.
fn page_popselect(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let beatles_options : Array[(String, String)] = [
    ("Drive My Car", "Drive My Car"),
    ("Norwegian Wood", "Norwegian Wood"),
    ("You Won't See", "You Won't See"),
    ("Nowhere Man", "Nowhere Man"),
    ("Think For Yourself", "Think For Yourself"),
    ("The Word", "The Word"),
    ("Michelle", "Michelle"),
    ("What goes on", "What goes on"),
    ("Girl", "Girl"),
    ("I'm looking through you", "I'm looking through you"),
    ("In My Life", "In My Life"),
    ("Wait", "Wait"),
  ]
  let beatles_disabled : Array[String] = ["You Won't See", "Michelle"]

  let basic_val = @ui_reactive.use_signal("Drive My Car")
  let size_val = @ui_reactive.use_signal("Drive My Car")
  let scroll_val = @ui_reactive.use_signal("Drive My Car")
  let multi_val : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let slot_val = @ui_reactive.use_signal("空的")

  let dynamic_btn = fn(label_fn : () -> String, tid : String) -> @ui_dsl.Node {
    @ui_dsl.row(
      style=@ui_dsl.Style::of([
        @ui_dsl.pad_xy(14.0, 7.0),
        @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
        @ui_dsl.border_dyn(fn() { ((1.0 : Float), @ui_dsl.use_theme().border) }),
        @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        @ui_dsl.animate(@ui_dsl.theme_transition()),
      ]),
      test_id=tid,
      children=[themed_text_dyn(label_fn, size=13.5)],
    )
  }

  // 1. 基础用法 (basic.demo.vue)
  let demo_basic = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "基础用法", "Basic"),
    description=zh_en(
      ctx, "点击按钮弹出选择菜单，支持禁用特定选项。", "Click trigger to open a floating option menu with disabled items.",
    ),
    code=(
      #|@ui_widgets.popselect(
      #|  value,
      #|  options,
      #|  disabled_values=["You Won't See", "Michelle"],
      #|  trigger_mode=@ui_widgets.PopoverTrigger::Click,
      #|  trigger=fn() { @ui_widgets.button(value.peek()) },
      #|)
    ),
    test_id="demo-popselect-basic",
    fn() {
      @ui_widgets.popselect(
        basic_val,
        beatles_options,
        disabled_values=beatles_disabled,
        trigger_mode=@ui_widgets.PopoverTrigger::Click,
        width=220.0,
        test_id="popselect-basic",
        trigger=fn() {
          dynamic_btn(
            fn() {
              let v = basic_val.get()
              if v.is_empty() {
                zh_en(ctx, "弹出选择", "Popselect")
              } else {
                v
              }
            },
            "popselect-basic-trigger",
          )
        },
      )
    },
  )

  // 2. 尺寸 (size.demo.vue)
  let demo_size = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "尺寸", "Size"),
    description=zh_en(
      ctx, "通过 size 属性切换 Medium / Large 等选项行尺寸档位（支持悬浮弹出）。",
      "Switch option density with `size` (`Small` / `Medium` / `Large`).",
    ),
    code=(
      #|@ui_widgets.popselect(value, options, size=@ui_dsl.ControlSize::Medium, trigger_mode=@ui_widgets.PopoverTrigger::Hover, ...)
      #|@ui_widgets.popselect(value, options, size=@ui_dsl.ControlSize::Large, trigger_mode=@ui_widgets.PopoverTrigger::Hover, ...)
    ),
    test_id="demo-popselect-size",
    fn() {
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=10.0,
        cross_gap=10.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          @ui_widgets.popselect(
            size_val,
            beatles_options,
            disabled_values=beatles_disabled,
            trigger_mode=@ui_widgets.PopoverTrigger::Hover,
            size=@ui_dsl.ControlSize::Medium,
            width=220.0,
            test_id="popselect-size-medium",
            trigger=fn() {
              dynamic_btn(
                fn() {
                  let v = size_val.get()
                  if v.is_empty() {
                    "Popselect (Medium)"
                  } else {
                    "\{v} (Medium)"
                  }
                },
                "popselect-size-medium-trigger",
              )
            },
          ),
          @ui_widgets.popselect(
            size_val,
            beatles_options,
            disabled_values=beatles_disabled,
            trigger_mode=@ui_widgets.PopoverTrigger::Hover,
            size=@ui_dsl.ControlSize::Large,
            width=236.0,
            test_id="popselect-size-large",
            trigger=fn() {
              dynamic_btn(
                fn() {
                  let v = size_val.get()
                  if v.is_empty() {
                    "Popselect (Large)"
                  } else {
                    "\{v} (Large)"
                  }
                },
                "popselect-size-large-trigger",
              )
            },
          ),
        ],
      )
    },
  )

  // 3. 让它滚动 (scrollable.demo.vue)
  let demo_scrollable = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "让它滚动", "Scrollable"),
    description=zh_en(
      ctx, "设置 scrollable=true 开启固定最大高度的内部滚动菜单。",
      "Enable internal scrolling with `scrollable=true` and `max_height`.",
    ),
    code=(
      #|@ui_widgets.popselect(
      #|  value,
      #|  options,
      #|  size=@ui_dsl.ControlSize::Medium,
      #|  scrollable=true,
      #|  max_height=200.0,
      #|  ...,
      #|)
    ),
    test_id="demo-popselect-scrollable",
    fn() {
      @ui_widgets.popselect(
        scroll_val,
        beatles_options,
        disabled_values=beatles_disabled,
        trigger_mode=@ui_widgets.PopoverTrigger::Hover,
        size=@ui_dsl.ControlSize::Medium,
        scrollable=true,
        max_height=200.0,
        width=220.0,
        test_id="popselect-scrollable",
        trigger=fn() {
          dynamic_btn(
            fn() {
              let v = scroll_val.get()
              if v.is_empty() {
                "Popselect"
              } else {
                v
              }
            },
            "popselect-scrollable-trigger",
          )
        },
      )
    },
  )

  // 4. 多选 (multiple.demo.vue)
  let multi_options : Array[(String, String)] = [
    ("Go Let It Out", "Go Let It Out"),
    ("Who Feels Love?", "Who Feels Love?"),
    ("Sunday Morning Call", "Sunday Morning Call"),
    ("Roll It Over", "Roll It Over"),
  ]
  let demo_multiple = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "多选", "Multiple"),
    description=zh_en(
      ctx, "在弹出选择选中多个值，点击多项不会关闭菜单。",
      "Select multiple values with `popselect_multiple` without closing on each pick.",
    ),
    code=(
      #|@ui_widgets.popselect_multiple(
      #|  selected,
      #|  options,
      #|  disabled_values=["Sunday Morning Call"],
      #|  trigger=fn() { ... },
      #|)
    ),
    test_id="demo-popselect-multiple",
    fn() {
      @ui_widgets.popselect_multiple(
        multi_val,
        multi_options,
        disabled_values=["Sunday Morning Call"],
        trigger_mode=@ui_widgets.PopoverTrigger::Click,
        width=220.0,
        test_id="popselect-multiple",
        trigger=fn() {
          dynamic_btn(
            fn() {
              let arr = multi_val.get()
              if arr.is_empty() {
                zh_en(ctx, "没了", "Nothing")
              } else {
                arr.join(", ")
              }
            },
            "popselect-multiple-trigger",
          )
        },
      )
    },
  )

  // 5. 插槽 (slot.demo.vue)
  let demo_slot = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "插槽", "Slot"),
    description=zh_en(
      ctx, "有人要在选择菜单里用插槽吗？支持 header、empty 与 action 三个插槽。",
      "Customize menu header, empty state, and bottom action area via slots.",
    ),
    code=(
      #|@ui_widgets.popselect(
      #|  value,
      #|  [],
      #|  trigger_mode=@ui_widgets.PopoverTrigger::Click,
      #|  header=fn() { @ui_dsl.text("不知道放些什么") },
      #|  empty=fn() { @ui_dsl.text("没啥看的，这里是空的") },
      #|  action=fn() { @ui_dsl.text("如果你点开了这个例子，你可能需要它") },
      #|  trigger=fn() { ... },
      #|)
    ),
    test_id="demo-popselect-slot",
    fn() {
      @ui_widgets.popselect(
        slot_val,
        [],
        trigger_mode=@ui_widgets.PopoverTrigger::Click,
        width=260.0,
        test_id="popselect-slot",
        header=fn() {
          themed_text(
            zh_en(ctx, "不知道放些什么", "Not sure what to put here"),
            size=13.0,
            weight=@ui_protocol.FontWeight::Medium,
          )
        },
        empty=fn() {
          themed_text(
            zh_en(
              ctx, "没啥看的，这里是空的", "Nothing to see, it is empty here",
            ),
            size=13.0,
            muted=true,
          )
        },
        action=fn() {
          themed_text(
            zh_en(
              ctx, "如果你点开了这个例子，你可能需要它", "If you clicked this example, you may need it",
            ),
            size=12.5,
          )
        },
        trigger=fn() {
          dynamic_btn(
            fn() {
              let v = slot_val.get()
              if v.is_empty() {
                zh_en(ctx, "弹出选择", "Popselect")
              } else {
                v
              }
            },
            "popselect-slot-trigger",
          )
        },
      )
    },
  )

  let api = @chrome.api_table(ctx, title="Popselect API", [
    (
      "selected / options",
      "Signal[String] / Array[(String, String)]",
      "-",
      zh_en(
        ctx, "受控选中值与选项列表（多选使用 popselect_multiple）",
        "Controlled value and options",
      ),
    ),
    (
      "trigger_mode",
      "PopoverTrigger",
      "Click",
      zh_en(
        ctx, "触发方式：Hover / Click / Focus / Manual", "Activation trigger mode",
      ),
    ),
    (
      "size",
      "ControlSize",
      "Medium",
      zh_en(
        ctx, "选项尺寸档位：Small / Medium / Large", "Option size density",
      ),
    ),
    (
      "scrollable / max_height",
      "Bool / Float",
      "false / 240.0",
      zh_en(
        ctx, "是否开启滚动及最大高度限制", "Enable scrollable menu",
      ),
    ),
    (
      "disabled_values",
      "Array[String]",
      "[]",
      zh_en(ctx, "禁用不可选的选项值列表", "Disabled option values"),
    ),
    (
      "header / empty / action",
      "(() -> Node)?",
      "None",
      zh_en(
        ctx, "菜单头部、空状态与底部操作区插槽", "Header, empty, and action slots",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "弹出选择 Popselect", "Popselect"),
        subtitle=zh_en(
          ctx, "如果你想选择一些数据，还不想看到那个框子，可以使用 Popselect。",
          "If you want to select data without showing an input box, use Popselect.",
        ),
        badge="ui_widgets",
        test_id="page-header-popselect",
      ),
      @chrome.demo_grid([
        demo_basic, demo_size, demo_scrollable, demo_multiple, demo_slot,
      ]),
      api,
    ],
    test_id="page-comp-popselect",
  )
  (
    page,
    [
      ("basic", zh_en(ctx, "基础用法", "Basic")),
      ("size", zh_en(ctx, "尺寸", "Size")),
      ("scrollable", zh_en(ctx, "让它滚动", "Scrollable")),
      ("multiple", zh_en(ctx, "多选", "Multiple")),
      ("slot", zh_en(ctx, "插槽", "Slot")),
      ("api", "API"),
    ],
  )
}
