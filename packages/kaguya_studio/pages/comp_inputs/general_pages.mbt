///|
priv enum CiTone {
  Primary
  Secondary
  Muted
  Accent
  Success
  Danger
}

///|
fn ci_tone_color(t : @ui_dsl.ThemeTokens, tone : CiTone) -> @ui_protocol.Color {
  match tone {
    Primary => t.text_primary
    Secondary => t.text_secondary
    Muted => t.text_muted
    Accent => t.accent_primary
    Success => t.success
    Danger => t.danger
  }
}

///|
fn ci_pick(zh : Bool, cn : String, en : String) -> String {
  if zh {
    cn
  } else {
    en
  }
}

///|
fn ci_text(
  content : String,
  size~ : Float = 13.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  tone~ : CiTone = CiTone::Primary,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.text(
    content,
    size~,
    weight~,
    color=ci_tone_color(t0, tone),
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  @ui_dsl.bind_text_style(node, fn() {
    {
      font_size: size,
      weight,
      color: ci_tone_color(@ui_dsl.use_theme(), tone),
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  node
}

///|
fn ci_text_dyn(
  content : () -> String,
  size~ : Float = 13.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  tone~ : CiTone = CiTone::Primary,
  test_id? : String,
) -> @ui_dsl.Node {
  let t0 = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.text_dyn(
    content,
    size~,
    weight~,
    color=ci_tone_color(t0, tone),
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  @ui_dsl.bind_text_style(node, fn() {
    {
      font_size: size,
      weight,
      color: ci_tone_color(@ui_dsl.use_theme(), tone),
      align: @ui_protocol.TextAlign::Left,
      monospace: false,
    }
  })
  node
}

///|
fn ci_readout_chip(
  content : () -> String,
  tone~ : CiTone = CiTone::Secondary,
  test_id? : String,
) -> @ui_dsl.Node {
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.max_width(@ui_protocol.Size::Fill),
      @ui_dsl.pad_xy(10.0, 5.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    test_id?,
    children=[ci_text_dyn(content, size=12.5, tone~)],
  )
}

///|
fn ci_wrap_row(
  children : Array[@ui_dsl.Node],
  gap~ : Float = 10.0,
) -> @ui_dsl.Node {
  @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.gap(gap),
      @ui_dsl.cross_gap(gap),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
    ]),
    children~,
  )
}

///|
/// Showcase page for `@ui_widgets.button`.
fn render_button_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let last_variant = @ui_reactive.use_signal(
    ci_pick(
      zh, "点击任意按钮查看反馈", "Click any button for feedback",
    ),
  )
  let lock_disabled = @ui_reactive.use_signal(true)
  let counter : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let toolbar_status = @ui_reactive.use_signal(
    ci_pick(zh, "状态：待保存", "Status: Draft"),
  )

  let basic_code =
    #|@ui_dsl.row(gap=10.0, flex_wrap=@ui_protocol.FlexWrap::Wrap, children=[
    #|  // Primary & Danger: Naive UI outward border wave on click
    #|  @ui_widgets.button("Primary", variant=@ui_widgets.ButtonVariant::Primary, test_id="btn-primary", on_click=fn() { ... }),
    #|  @ui_widgets.button("Danger", variant=@ui_widgets.ButtonVariant::Danger, test_id="btn-danger", on_click=fn() { ... }),
    #|  // Secondary & Ghost: internal radial water ripple on click
    #|  @ui_widgets.button("Secondary", variant=@ui_widgets.ButtonVariant::Secondary, test_id="btn-secondary", on_click=fn() { ... }),
    #|  @ui_widgets.button("Ghost", variant=@ui_widgets.ButtonVariant::Ghost, test_id="btn-ghost", on_click=fn() { ... }),
    #|])
  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "基础变体与波纹动效", "Basic Variants & Wave / Ripple",
    ),
    description=ci_pick(
      zh, "Primary / Danger 按钮点击时触发 Naive UI 风格向外扩散边框光波（Outward Wave）；Secondary / Ghost 按钮触发内部径向水波纹（Water Ripple），均在 120Hz 渲染线程执行。",
      "Primary & Danger buttons trigger a Naive UI-style outward border wave on click, while Secondary & Ghost trigger an internal radial water ripple on the 120Hz render thread.",
    ),
    code=basic_code,
    test_id="demo-button-variants",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        ci_wrap_row([
          @ui_widgets.button(
            "Primary",
            variant=@ui_widgets.ButtonVariant::Primary,
            test_id="btn-demo-primary",
            on_click=fn() {
              last_variant.set(
                ci_pick(
                  ctx.is_zh_peek(),
                  "Primary（向外光波 Wave）",
                  "Primary (outward border wave)",
                ),
              )
              ctx.message(
                "Primary button triggered",
                variant=@ui_widgets.ToastVariant::Success,
              )
            },
          ),
          @ui_widgets.button(
            "Secondary",
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="btn-demo-secondary",
            on_click=fn() {
              last_variant.set(
                ci_pick(
                  ctx.is_zh_peek(),
                  "Secondary（内部水波纹 Ripple）",
                  "Secondary (internal water ripple)",
                ),
              )
              ctx.message(
                "Secondary button triggered",
                variant=@ui_widgets.ToastVariant::Info,
              )
            },
          ),
          @ui_widgets.button(
            "Ghost",
            variant=@ui_widgets.ButtonVariant::Ghost,
            test_id="btn-demo-ghost",
            on_click=fn() {
              last_variant.set(
                ci_pick(
                  ctx.is_zh_peek(),
                  "Ghost（内部水波纹 Ripple）",
                  "Ghost (internal water ripple)",
                ),
              )
              ctx.message(
                "Ghost button triggered",
                variant=@ui_widgets.ToastVariant::Info,
              )
            },
          ),
          @ui_widgets.button(
            "Danger",
            variant=@ui_widgets.ButtonVariant::Danger,
            test_id="btn-demo-danger",
            on_click=fn() {
              last_variant.set(
                ci_pick(
                  ctx.is_zh_peek(),
                  "Danger（向外光波 Wave）",
                  "Danger (outward border wave)",
                ),
              )
              ctx.message(
                "Danger button triggered",
                variant=@ui_widgets.ToastVariant::Danger,
              )
            },
          ),
        ]),
        ci_wrap_row(
          [
            @ui_widgets.badge(
              ci_pick(
                zh, "Primary / Danger：向外边框光波", "Primary / Danger: Outward Wave",
              ),
              variant=@ui_widgets.BadgeVariant::Accent,
            ),
            @ui_widgets.badge(
              ci_pick(
                zh, "Secondary / Ghost：内部径向水波纹", "Secondary / Ghost: Water Ripple",
              ),
              variant=@ui_widgets.BadgeVariant::Neutral,
            ),
          ],
          gap=8.0,
        ),
        ci_readout_chip(
          fn() {
            let prefix = if ctx.is_zh() {
              "最近触发："
            } else {
              "Last event: "
            }
            "\{prefix}\{last_variant.get()}"
          },
          test_id="btn-demo-last-event",
        ),
      ])
    },
  )

  let disabled_code =
    #|let lock_disabled = @ui_reactive.use_signal(true)
    #|@ui_widgets.button("Disabled Primary", disabled=true, test_id="btn-disabled")
    #|@ui_widgets.button(
    #|  "Delete Forever",
    #|  variant=@ui_widgets.ButtonVariant::Danger,
    #|  destructive=true,
    #|  disabled_when=fn() { lock_disabled.get() },
    #|  test_id="btn-destructive",
    #|  on_click=fn() { ... },
    #|)
    #|@ui_widgets.switch_toggle(lock_disabled, label="Safety lock")
  let disabled_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "禁用与破坏性标记", "Disabled & Destructive"),
    description=ci_pick(
      zh, "disabled=true 静态禁用；disabled_when=fn() { lock_disabled.get() } 响应式联动“模拟安全锁”，锁定时置灰（opacity=0.5、NotAllowed 光标）且拦截点击，解锁后可触发破坏性操作提示。",
      "disabled=true disables statically; disabled_when=fn() { lock_disabled.get() } binds directly to the safety lock switch, dimming (opacity=0.5, NotAllowed cursor) and blocking clicks until unlocked.",
    ),
    code=disabled_code,
    test_id="demo-button-disabled-destructive",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        ci_wrap_row([
          @ui_widgets.button(
            ci_pick(zh, "禁用主按钮", "Disabled Primary"),
            variant=@ui_widgets.ButtonVariant::Primary,
            disabled=true,
            test_id="btn-demo-disabled-primary",
          ),
          @ui_widgets.button(
            ci_pick(zh, "禁用次按钮", "Disabled Secondary"),
            variant=@ui_widgets.ButtonVariant::Secondary,
            disabled=true,
            test_id="btn-demo-disabled-secondary",
          ),
          @ui_widgets.button(
            ci_pick(zh, "永久删除", "Delete Forever"),
            variant=@ui_widgets.ButtonVariant::Danger,
            destructive=true,
            disabled_when=fn() { lock_disabled.get() },
            test_id="btn-demo-destructive",
            on_click=fn() {
              ctx.message(
                ci_pick(
                  ctx.is_zh_peek(),
                  "触发破坏性操作 (A11Y_STATE_DESTRUCTIVE)",
                  "Destructive action triggered (A11Y_STATE_DESTRUCTIVE)",
                ),
                variant=@ui_widgets.ToastVariant::Warning,
              )
            },
          ),
        ]),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.switch_toggle(
              lock_disabled,
              label=ci_pick(zh, "模拟安全锁", "Safety lock"),
              test_id="btn-demo-safety-switch",
            ),
            @ui_dsl.show(
              fn() { lock_disabled.get() },
              fallback=fn() {
                @ui_widgets.badge(
                  ci_pick(zh, "已解锁", "Unlocked"),
                  variant=@ui_widgets.BadgeVariant::Warning,
                )
              },
              fn() {
                @ui_widgets.badge(
                  ci_pick(zh, "保护开启", "Protected"),
                  variant=@ui_widgets.BadgeVariant::Success,
                )
              },
            ),
          ],
        ),
      ])
    },
  )

  let counter_code =
    #|let count = @ui_reactive.use_signal(0)
    #|@ui_dsl.text_dyn(fn() { "Count: \{count.get()}" }, size=16.0)
    #|@ui_widgets.button("+1", test_id="btn-inc", on_click=fn() {
    #|  count.update(fn(v) { v + 1 })
    #|})
    #|@ui_widgets.button("Reset", variant=@ui_widgets.ButtonVariant::Ghost, test_id="btn-reset", on_click=fn() {
    #|  count.set(0)
    #|})
  let counter_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "交互计数器与重置", "Interactive Counter & Reset"),
    description=ci_pick(
      zh, "结合 Signal::update 与 text_dyn 实现零重建细粒度状态更新。",
      "Fine-grained updates combining Signal::update and text_dyn without component remounts.",
    ),
    code=counter_code,
    test_id="demo-button-counter",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=12.0,
          cross_gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            ci_readout_chip(
              fn() {
                let label = if ctx.is_zh() {
                  "当前计数："
                } else {
                  "Count: "
                }
                "\{label}\{counter.get()}"
              },
              tone=CiTone::Accent,
              test_id="btn-demo-counter-value",
            ),
            ci_text_dyn(
              fn() {
                let v = counter.get()
                if v == 0 {
                  if ctx.is_zh() {
                    "初始状态"
                  } else {
                    "Initial"
                  }
                } else if v > 0 {
                  if ctx.is_zh() {
                    "正向递增"
                  } else {
                    "Positive"
                  }
                } else if ctx.is_zh() {
                  "负向递减"
                } else {
                  "Negative"
                }
              },
              size=12.5,
              tone=CiTone::Muted,
            ),
          ],
        ),
        ci_wrap_row([
          @ui_widgets.button(
            "-1",
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="btn-demo-dec",
            on_click=fn() { counter.update(fn(v) { v - 1 }) },
          ),
          @ui_widgets.button(
            "+1",
            variant=@ui_widgets.ButtonVariant::Primary,
            test_id="btn-demo-inc",
            on_click=fn() { counter.update(fn(v) { v + 1 }) },
          ),
          @ui_widgets.button(
            "+5",
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="btn-demo-inc5",
            on_click=fn() { counter.update(fn(v) { v + 5 }) },
          ),
          @ui_widgets.button(
            ci_pick(zh, "重置", "Reset"),
            variant=@ui_widgets.ButtonVariant::Ghost,
            test_id="btn-demo-reset",
            on_click=fn() {
              counter.set(0)
              ctx.message(
                ci_pick(
                  ctx.is_zh_peek(),
                  "计数器已归零",
                  "Counter reset to 0",
                ),
                variant=@ui_widgets.ToastVariant::Info,
              )
            },
          ),
        ]),
      ])
    },
  )

  let row_code =
    #|@ui_dsl.row(
    #|  style=@ui_dsl.Style::of([
    #|    @ui_dsl.w_fill(),
    #|    @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
    #|    @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
    #|  ]),
    #|  children=[
    #|    @ui_widgets.button("Cancel", variant=@ui_widgets.ButtonVariant::Ghost, test_id="btn-cancel"),
    #|    @ui_widgets.button("Save", variant=@ui_widgets.ButtonVariant::Primary, test_id="btn-save"),
    #|  ],
    #|)
  let row_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "按钮操作栏与主题联动", "Button Row & Theme Integration",
    ),
    description=ci_pick(
      zh, "在对话框底栏与工具栏中组合多种按钮层级，并随明暗主题与强调色 O(delta) 过渡。",
      "Compose action bar hierarchies that transition smoothly across Light/Dark themes and accent presets.",
    ),
    code=row_code,
    test_id="demo-button-row",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad_xy(14.0, 10.0),
            @ui_dsl.gap(10.0),
            @ui_dsl.cross_gap(8.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
            @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          children=[
            ci_text_dyn(
              fn() { toolbar_status.get() },
              size=12.5,
              weight=@ui_protocol.FontWeight::Medium,
              tone=CiTone::Secondary,
            ),
            @ui_dsl.row(
              gap=8.0,
              cross_gap=8.0,
              align=@ui_protocol.Align::Center,
              flex_wrap=@ui_protocol.FlexWrap::Wrap,
              children=[
                @ui_widgets.button(
                  ci_pick(zh, "切换主题", "Cycle Theme"),
                  variant=@ui_widgets.ButtonVariant::Ghost,
                  test_id="btn-demo-cycle-theme",
                  on_click=fn() { ctx.cycle_theme_pref() },
                ),
                @ui_widgets.button(
                  ci_pick(zh, "预览", "Preview"),
                  variant=@ui_widgets.ButtonVariant::Secondary,
                  test_id="btn-demo-preview",
                  on_click=fn() {
                    toolbar_status.set(
                      ci_pick(
                        ctx.is_zh_peek(),
                        "状态：预览中",
                        "Status: Previewing",
                      ),
                    )
                  },
                ),
                @ui_widgets.button(
                  ci_pick(zh, "保存更改", "Save Changes"),
                  variant=@ui_widgets.ButtonVariant::Primary,
                  test_id="btn-demo-save",
                  on_click=fn() {
                    toolbar_status.set(
                      ci_pick(
                        ctx.is_zh_peek(),
                        "状态：已保存",
                        "Status: Saved",
                      ),
                    )
                    ctx.message(
                      ci_pick(
                        ctx.is_zh_peek(),
                        "更改已保存",
                        "Changes saved",
                      ),
                      variant=@ui_widgets.ToastVariant::Success,
                    )
                  },
                ),
              ],
            ),
          ],
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="button API", [
    (
      "label",
      "String",
      "-",
      ci_pick(
        zh, "按钮可见文案与无障碍标签", "Visible button text and accessible label",
      ),
    ),
    (
      "variant",
      "ButtonVariant",
      "Primary",
      ci_pick(
        zh, "样式变体：Primary | Secondary | Ghost | Danger", "Visual variant: Primary | Secondary | Ghost | Danger",
      ),
    ),
    (
      "disabled",
      "Bool",
      "false",
      ci_pick(
        zh, "静态禁用点击与键盘交互并降低透明度", "Statically disable pointer/keyboard input and dim opacity",
      ),
    ),
    (
      "disabled_when",
      "(() -> Bool)?",
      "None",
      ci_pick(
        zh, "响应式禁用谓词闭包，自动联动透明度、NotAllowed 光标与无障碍禁用位",
        "Reactive disabled predicate syncing opacity, NotAllowed cursor, and A11Y_STATE_DISABLED",
      ),
    ),
    (
      "destructive",
      "Bool",
      "false",
      ci_pick(
        zh, "附加 A11Y_STATE_DESTRUCTIVE 安全语义位", "Attach A11Y_STATE_DESTRUCTIVE safety state bit",
      ),
    ),
    (
      "test_id",
      "String?",
      "None",
      ci_pick(
        zh, "Headless 与 MCP 自动化稳定定位 ID", "Stable selector ID for Headless and MCP automation",
      ),
    ),
    (
      "on_click",
      "() -> Unit",
      "fn() {}",
      ci_pick(
        zh, "点击或按下 Enter/Space 时触发的回调", "Callback invoked on click or Enter/Space key press",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "按钮 Button", "Button"),
        subtitle=ci_pick(
          zh, "用于触发即时业务动作，Primary/Danger 支持 Naive UI 向外光波、Secondary/Ghost 支持内部水波纹，并内置响应式 disabled_when 与破坏性操作安全标记。",
          "Trigger immediate actions with Naive UI outward border wave (Primary/Danger), internal water ripple (Secondary/Ghost), reactive disabled_when, and destructive safety markers.",
        ),
        badge="ui_widgets",
        test_id="page-header-button",
      ),
      @chrome.demo_grid([basic_card, disabled_card, counter_card, row_card]),
      api,
    ],
    test_id="page-comp-button",
  )

  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "基础变体", "Basic Variants")),
    ("disabled", ci_pick(zh, "禁用与破坏性", "Disabled & Destructive")),
    ("counter", ci_pick(zh, "交互计数器", "Interactive Counter")),
    ("theme-row", ci_pick(zh, "操作栏与主题", "Button Row & Theme")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Showcase page for `@ui_widgets.badge` and `@ui_widgets.avatar`.
fn render_badge_avatar_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let round_mode = @ui_reactive.use_signal(true)
  let selected_member = @ui_reactive.use_signal("Kaguya Core (Online)")

  let badge_code =
    #|@ui_dsl.row(gap=8.0, children=[
    #|  @ui_widgets.badge("Neutral", variant=@ui_widgets.BadgeVariant::Neutral),
    #|  @ui_widgets.badge("Accent", variant=@ui_widgets.BadgeVariant::Accent),
    #|  @ui_widgets.badge("Success", variant=@ui_widgets.BadgeVariant::Success),
    #|  @ui_widgets.badge("Warning", variant=@ui_widgets.BadgeVariant::Warning),
    #|  @ui_widgets.badge("Danger", variant=@ui_widgets.BadgeVariant::Danger),
    #|])
  let badge_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "语义徽标变体", "Badge Variants"),
    description=ci_pick(
      zh, "五种内置语义色板（Neutral / Accent / Success / Warning / Danger），自动保证明暗主题对比度。",
      "Five semantic palettes (Neutral, Accent, Success, Warning, Danger) synced to active theme tokens.",
    ),
    code=badge_code,
    test_id="demo-badge-variants",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        ci_wrap_row([
          @ui_widgets.badge(
            "Neutral",
            variant=@ui_widgets.BadgeVariant::Neutral,
            test_id="badge-demo-neutral",
          ),
          @ui_widgets.badge(
            "Accent",
            variant=@ui_widgets.BadgeVariant::Accent,
            test_id="badge-demo-accent",
          ),
          @ui_widgets.badge(
            "Success",
            variant=@ui_widgets.BadgeVariant::Success,
            test_id="badge-demo-success",
          ),
          @ui_widgets.badge(
            "Warning",
            variant=@ui_widgets.BadgeVariant::Warning,
            test_id="badge-demo-warning",
          ),
          @ui_widgets.badge(
            "Danger",
            variant=@ui_widgets.BadgeVariant::Danger,
            test_id="badge-demo-danger",
          ),
        ]),
        ci_wrap_row([
          @ui_widgets.badge(
            "v0.1.0-aot",
            variant=@ui_widgets.BadgeVariant::Neutral,
          ),
          @ui_widgets.badge("120Hz", variant=@ui_widgets.BadgeVariant::Accent),
          @ui_widgets.badge(
            "WCAG AA",
            variant=@ui_widgets.BadgeVariant::Success,
          ),
          @ui_widgets.badge(
            "HMR Ready",
            variant=@ui_widgets.BadgeVariant::Warning,
          ),
        ]),
      ])
    },
  )

  let avatar_shape_code =
    #|@ui_widgets.avatar("Alice Lin", size=28.0, round=true, test_id="avatar-sm")
    #|@ui_widgets.avatar("Bob Chen", size=36.0, round=true, test_id="avatar-md")
    #|@ui_widgets.avatar("MoonBit", size=48.0, round=false, test_id="avatar-lg-sq")
  let avatar_shape_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "头像首字母、尺寸与形状", "Avatar Fallback, Sizes & Shapes",
    ),
    description=ci_pick(
      zh, "未提供 RGBA 图像时自动提取姓名首字母，支持自定义像素尺寸及圆形/圆角矩形切换。",
      "Automatic initials fallback when no RGBA image is provided, supporting custom sizes and round/square shapes.",
    ),
    code=avatar_shape_code,
    test_id="demo-avatar-shapes",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.switch_toggle(
          round_mode,
          label=ci_pick(
            zh, "圆形头像 (round=true)", "Circular shape (round=true)",
          ),
          test_id="avatar-demo-round-toggle",
        ),
        @ui_dsl.show(
          fn() { round_mode.get() },
          fallback=fn() {
            ci_wrap_row(
              [
                @ui_widgets.avatar(
                  "Alice Lin",
                  size=28.0,
                  round=false,
                  test_id="avatar-demo-sq-sm",
                ),
                @ui_widgets.avatar(
                  "Bob Chen",
                  size=36.0,
                  round=false,
                  test_id="avatar-demo-sq-md",
                ),
                @ui_widgets.avatar(
                  "Kaguya Studio",
                  size=48.0,
                  round=false,
                  test_id="avatar-demo-sq-lg",
                ),
              ],
              gap=14.0,
            )
          },
          fn() {
            ci_wrap_row(
              [
                @ui_widgets.avatar(
                  "Alice Lin",
                  size=28.0,
                  round=true,
                  test_id="avatar-demo-rd-sm",
                ),
                @ui_widgets.avatar(
                  "Bob Chen",
                  size=36.0,
                  round=true,
                  test_id="avatar-demo-rd-md",
                ),
                @ui_widgets.avatar(
                  "Kaguya Studio",
                  size=48.0,
                  round=true,
                  test_id="avatar-demo-rd-lg",
                ),
              ],
              gap=14.0,
            )
          },
        ),
      ])
    },
  )

  let avatar_status_code =
    #|@ui_widgets.avatar("Kaguya", size=40.0, status=@ui_widgets.AvatarStatus::Online)
    #|@ui_widgets.avatar("Elena", size=40.0, status=@ui_widgets.AvatarStatus::Away)
    #|@ui_widgets.avatar("Marcus", size=40.0, status=@ui_widgets.AvatarStatus::Busy)
    #|@ui_widgets.avatar("Guest", size=40.0, status=@ui_widgets.AvatarStatus::Offline)
  let avatar_status_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "头像在线状态指示", "Avatar Presence Status"),
    description=ci_pick(
      zh, "内置 Online / Away / Busy / Offline 四态右下角状态点，适合团队成员与协作面板。",
      "Built-in Online, Away, Busy, and Offline presence dots for team rosters and collaboration headers.",
    ),
    code=avatar_status_code,
    test_id="demo-avatar-status",
    fn() {
      let member_tile = fn(
        name : String,
        status_label : String,
        status : @ui_widgets.AvatarStatus,
        tid : String,
      ) -> @ui_dsl.Node {
        @ui_dsl.column(gap=6.0, align=@ui_protocol.Align::Center, children=[
          @ui_widgets.avatar(name, size=40.0, round=true, status~, test_id=tid),
          @ui_widgets.button(
            status_label,
            variant=@ui_widgets.ButtonVariant::Ghost,
            test_id="\{tid}-select",
            on_click=fn() { selected_member.set("\{name} (\{status_label})") },
          ),
        ])
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        ci_wrap_row(
          [
            member_tile(
              "Kaguya Core",
              "Online",
              @ui_widgets.AvatarStatus::Online,
              "avatar-status-online",
            ),
            member_tile(
              "Elena Wu",
              "Away",
              @ui_widgets.AvatarStatus::Away,
              "avatar-status-away",
            ),
            member_tile(
              "Marcus Li",
              "Busy",
              @ui_widgets.AvatarStatus::Busy,
              "avatar-status-busy",
            ),
            member_tile(
              "Guest Dev",
              "Offline",
              @ui_widgets.AvatarStatus::Offline,
              "avatar-status-offline",
            ),
          ],
          gap=14.0,
        ),
        ci_readout_chip(
          fn() {
            let prefix = if ctx.is_zh() {
              "当前查看："
            } else {
              "Inspecting: "
            }
            "\{prefix}\{selected_member.get()}"
          },
          test_id="avatar-status-readout",
        ),
      ])
    },
  )

  let api_badge = @chrome.api_table(ctx, title="badge API", [
    (
      "label",
      "String",
      "-",
      ci_pick(zh, "徽标文本内容", "Badge label text"),
    ),
    (
      "variant",
      "BadgeVariant",
      "Neutral",
      ci_pick(
        zh, "语义色：Neutral | Accent | Success | Warning | Danger", "Semantic tone: Neutral | Accent | Success | Warning | Danger",
      ),
    ),
    (
      "test_id",
      "String?",
      "None",
      ci_pick(
        zh, "自动化测试定位 ID", "Stable selector ID for automation",
      ),
    ),
  ])

  let api_avatar = @chrome.api_table(ctx, title="avatar API", [
    (
      "name",
      "String",
      "-",
      ci_pick(
        zh, "姓名（用于生成首字母与无障碍标签）", "Display name for initials fallback and a11y label",
      ),
    ),
    (
      "image_rgba",
      "Bytes?",
      "None",
      ci_pick(
        zh, "可选 RGBA 原始像素缓冲区", "Optional raw RGBA pixel buffer",
      ),
    ),
    (
      "img_width / img_height",
      "Int32",
      "0",
      ci_pick(zh, "RGBA 图像像素宽高", "RGBA image dimensions in pixels"),
    ),
    (
      "size",
      "Float",
      "36.0",
      ci_pick(
        zh, "头像外框宽高（px）", "Avatar width and height in pixels",
      ),
    ),
    (
      "round",
      "Bool",
      "true",
      ci_pick(
        zh, "true 为圆形，false 为 8px 圆角方形", "true for circle, false for 8px rounded square",
      ),
    ),
    (
      "status",
      "AvatarStatus?",
      "None",
      ci_pick(
        zh, "可选在线状态点：Online | Away | Busy | Offline", "Optional presence indicator: Online | Away | Busy | Offline",
      ),
    ),
    (
      "bg_color",
      "Color?",
      "None",
      ci_pick(
        zh, "覆盖默认首字母背景色", "Override default fallback background color",
      ),
    ),
    (
      "test_id",
      "String?",
      "None",
      ci_pick(
        zh, "自动化测试定位 ID", "Stable selector ID for automation",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "徽标与头像 Badge & Avatar", "Badge & Avatar"),
        subtitle=ci_pick(
          zh, "轻量状态标签与用户身份头像，支持首字母回退、圆角形态与在线状态指示点。",
          "Compact status pills and user avatars with initials fallback, shape toggles, and presence dots.",
        ),
        badge="ui_widgets",
        test_id="page-header-badge-avatar",
      ),
      @chrome.demo_grid([badge_card, avatar_shape_card, avatar_status_card]),
      api_badge,
      api_avatar,
    ],
    test_id="page-comp-badge-avatar",
  )

  let toc : Array[(String, String)] = [
    ("badge-variants", ci_pick(zh, "语义徽标", "Badge Variants")),
    (
      "avatar-shapes",
      ci_pick(zh, "头像尺寸与形状", "Avatar Sizes & Shapes"),
    ),
    ("avatar-status", ci_pick(zh, "在线状态", "Presence Status")),
    ("api-badge", "badge API"),
    ("api-avatar", "avatar API"),
  ]
  (page, toc)
}

///|
/// Showcase page for `@ui_widgets.card` and `@ui_widgets.accordion`.
fn render_card_accordion_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let faq1 = @ui_reactive.use_signal(true)
  let faq2 = @ui_reactive.use_signal(false)
  let faq3 = @ui_reactive.use_signal(false)
  let card_clicks : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)

  let card_code =
    #|@ui_widgets.card(
    #|  elevated=false,
    #|  width=@ui_protocol.Size::Fill,
    #|  test_id="card-standard",
    #|  children=[
    #|    @ui_dsl.text("Standard Card", size=15.0, weight=@ui_protocol.FontWeight::SemiBold),
    #|    @ui_dsl.text("Flat bordered surface synced with ThemeTokens.", size=13.0),
    #|  ],
    #|)
    #|@ui_widgets.card(elevated=true, width=@ui_protocol.Size::Fill, test_id="card-elevated", children=[...])
  let card_demo = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "标准与悬浮卡片", "Standard & Elevated Cards"),
    description=ci_pick(
      zh, "elevated=false 呈现扁平描边表面，elevated=true 叠加柔和层级阴影与抬升背景色。",
      "elevated=false renders a flat bordered surface; elevated=true adds layered elevation shadow and elevated surface token.",
    ),
    code=card_code,
    test_id="demo-card-variants",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        @ui_widgets.card(
          elevated=false,
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          test_id="card-demo-standard",
          children=[
            @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
              ci_text(
                ci_pick(
                  zh, "标准卡片 (elevated=false)", "Standard Card (elevated=false)",
                ),
                size=14.0,
                weight=@ui_protocol.FontWeight::SemiBold,
              ),
              @ui_widgets.badge(
                "Surface",
                variant=@ui_widgets.BadgeVariant::Neutral,
              ),
            ]),
            ci_text(
              ci_pick(
                zh, "使用 bg_surface 与 border 语义令牌，适合仪表盘模块与表单分组。",
                "Uses bg_surface and border tokens for dashboard blocks and form sections.",
              ),
              size=12.5,
              tone=CiTone::Secondary,
            ),
          ],
        ),
        @ui_widgets.card(
          elevated=true,
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          test_id="card-demo-elevated",
          children=[
            @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
              ci_text(
                ci_pick(
                  zh, "悬浮卡片 (elevated=true)", "Elevated Card (elevated=true)",
                ),
                size=14.0,
                weight=@ui_protocol.FontWeight::SemiBold,
              ),
              @ui_widgets.badge(
                "Elevated",
                variant=@ui_widgets.BadgeVariant::Accent,
              ),
            ]),
            ci_text(
              ci_pick(
                zh, "使用 bg_surface_elevated 与 BoxShadow 突出视觉焦点，适合弹窗预览与核心指标。",
                "Uses bg_surface_elevated and BoxShadow to emphasize featured panels and previews.",
              ),
              size=12.5,
              tone=CiTone::Secondary,
            ),
            @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
              @ui_widgets.button(
                ci_pick(zh, "卡片内操作", "Card Action"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="card-demo-action",
                on_click=fn() { card_clicks.update(fn(n) { n + 1 }) },
              ),
              ci_text_dyn(
                fn() {
                  let n = card_clicks.get()
                  if ctx.is_zh() {
                    "已触发 \{n} 次"
                  } else {
                    "Triggered \{n}x"
                  }
                },
                size=12.0,
                tone=CiTone::Muted,
              ),
            ]),
          ],
        ),
      ])
    },
  )

  let accordion_code =
    #|let open_1 = @ui_reactive.use_signal(true)
    #|let open_2 = @ui_reactive.use_signal(false)
    #|@ui_widgets.accordion(open_1, title="How does Kaguya HMR work?", test_id="faq-1", children=fn() {
    #|  [@ui_dsl.text("Dev runs in V8 with state slots; Release compiles to pure Native AOT.")]
    #|})
    #|@ui_widgets.accordion(open_2, title="Are animations on the render thread?", test_id="faq-2", children=fn() {
    #|  [@ui_dsl.text("Yes, Transition::smooth() and spring tracks run at 120Hz.")]
    #|})
  let accordion_demo = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "交互式多段手风琴", "Interactive Multi-Section Accordion",
    ),
    description=ci_pick(
      zh, "3 个独立受控的 FAQ 折叠面板，支持展开/收起全部与实时展开计数。",
      "Three reactively controlled FAQ panels with Expand All / Collapse All controls and live open counter.",
    ),
    code=accordion_code,
    test_id="demo-accordion-faq",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.gap(8.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
            @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
          ]),
          children=[
            ci_readout_chip(
              fn() {
                let mut open_cnt = 0
                if faq1.get() {
                  open_cnt = open_cnt + 1
                }
                if faq2.get() {
                  open_cnt = open_cnt + 1
                }
                if faq3.get() {
                  open_cnt = open_cnt + 1
                }
                if ctx.is_zh() {
                  "当前展开：\{open_cnt} / 3"
                } else {
                  "Expanded: \{open_cnt} / 3"
                }
              },
              test_id="accordion-demo-open-count",
            ),
            @ui_dsl.row(gap=6.0, children=[
              @ui_widgets.button(
                ci_pick(zh, "全部展开", "Expand All"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="accordion-demo-expand-all",
                on_click=fn() {
                  faq1.set(true)
                  faq2.set(true)
                  faq3.set(true)
                },
              ),
              @ui_widgets.button(
                ci_pick(zh, "全部收起", "Collapse All"),
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="accordion-demo-collapse-all",
                on_click=fn() {
                  faq1.set(false)
                  faq2.set(false)
                  faq3.set(false)
                },
              ),
            ]),
          ],
        ),
        @ui_widgets.accordion(
          faq1,
          title=ci_pick(
            zh, "1. Dev 热重载与 Release AOT 如何兼得？", "1. How do Dev HMR and Release AOT coexist?",
          ),
          test_id="accordion-demo-faq-1",
          children=fn() {
            [
              @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w_fill(),
                  @ui_dsl.min_width(@ui_protocol.Size::Px(0.0)),
                ]),
                children=[
                  @ui_widgets.selectable_text(
                    ci_pick(
                      zh, "开发期通过 mbt-v8 运行组件级热更新并保留 Signal 状态槽位；发布期完全静态链接为原生 AOT 二进制，零 V8 体积膨胀。",
                      "Development runs component-level HMR in mbt-v8 with preserved state slots; Release statically links pure Native AOT with 0B V8 overhead.",
                    ),
                    size=13.0,
                    color_fn=fn(t) { t.text_secondary },
                  ),
                ],
              ),
            ]
          },
        ),
        @ui_widgets.accordion(
          faq2,
          title=ci_pick(
            zh, "2. 为什么组件函数只执行一次（Run-once）？", "2. Why do component functions run only once?",
          ),
          test_id="accordion-demo-faq-2",
          children=fn() {
            [
              @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w_fill(),
                  @ui_dsl.min_width(@ui_protocol.Size::Px(0.0)),
                ]),
                children=[
                  @ui_widgets.selectable_text(
                    ci_pick(
                      zh, "无需虚拟 DOM Diff，数据变化仅触发订阅该 Signal 的 text_dyn / bg_dyn / show 局部更新，保持稳定低延迟。",
                      "No Virtual DOM diffing: mutations update only the exact text_dyn, bg_dyn, or show bindings subscribed to that Signal.",
                    ),
                    size=13.0,
                    color_fn=fn(t) { t.text_secondary },
                  ),
                ],
              ),
            ]
          },
        ),
        @ui_widgets.accordion(
          faq3,
          title=ci_pick(
            zh, "3. 如何在无窗口环境下自动化测试 UI？", "3. How can UI be verified deterministically without a window?",
          ),
          test_id="accordion-demo-faq-3",
          children=fn() {
            [
              @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w_fill(),
                  @ui_dsl.min_width(@ui_protocol.Size::Px(0.0)),
                ]),
                children=[
                  @ui_widgets.selectable_text(
                    ci_pick(
                      zh, "通过 HeadlessApp 与 AutomationDispatcher 按 test_id 驱动点击、输入、布局检查与语义快照，在 CI 中毫秒级回归验证。",
                      "Drive clicks, text input, layout audits, and semantic snapshots via HeadlessApp + AutomationDispatcher using stable test_id attributes.",
                    ),
                    size=13.0,
                    color_fn=fn(t) { t.text_secondary },
                  ),
                ],
              ),
            ]
          },
        ),
      ])
    },
  )

  let api_card = @chrome.api_table(ctx, title="card API", [
    (
      "padding",
      "Edge",
      "Edge::all(16.0)",
      ci_pick(zh, "卡片内边距", "Inner padding around card content"),
    ),
    (
      "gap",
      "Float",
      "12.0",
      ci_pick(zh, "子项垂直间距（px）", "Vertical gap between children"),
    ),
    (
      "width",
      "Size",
      "Size::Auto",
      ci_pick(zh, "卡片宽度（Auto / Fill / Px）", "Card width constraint"),
    ),
    (
      "height",
      "Size",
      "Size::Auto",
      ci_pick(
        zh, "卡片高度（Auto / Fill / Px）", "Card height constraint",
      ),
    ),
    (
      "elevated",
      "Bool",
      "false",
      ci_pick(
        zh, "是否启用悬浮阴影与抬升表面令牌", "Enable elevation shadow and bg_surface_elevated token",
      ),
    ),
    (
      "test_id",
      "String?",
      "None",
      ci_pick(zh, "自动化定位 ID", "Stable selector ID"),
    ),
    (
      "children",
      "Array[Node]",
      "[]",
      ci_pick(
        zh, "卡片子节点列表", "Child nodes rendered inside the card",
      ),
    ),
  ])

  let api_accordion = @chrome.api_table(ctx, title="accordion API", [
    (
      "expanded",
      "Signal[Bool]",
      "-",
      ci_pick(
        zh, "受控展开状态信号", "Controlled expansion state signal",
      ),
    ),
    (
      "title",
      "String",
      "\"Details\"",
      ci_pick(zh, "折叠栏标题文案", "Header bar title text"),
    ),
    (
      "test_id",
      "String?",
      "None",
      ci_pick(zh, "自动化定位 ID", "Stable selector ID"),
    ),
    (
      "children",
      "() -> Array[Node]",
      "fn() { [] }",
      ci_pick(
        zh, "展开时惰性构建的内容闭包", "Lazy builder closure invoked when expanded",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(
          zh, "卡片与手风琴 Card & Accordion", "Card & Accordion",
        ),
        subtitle=ci_pick(
          zh, "结构化表面容器与平滑折叠披露面板，清晰组织层级信息与可展开详情。",
          "Structured surface containers and smooth collapsible disclosure panels for layered content.",
        ),
        badge="ui_widgets",
        test_id="page-header-card-accordion",
      ),
      @chrome.demo_grid([card_demo, accordion_demo]),
      api_card,
      api_accordion,
    ],
    test_id="page-comp-card-accordion",
  )

  let toc : Array[(String, String)] = [
    ("cards", ci_pick(zh, "标准与悬浮卡片", "Standard & Elevated Cards")),
    ("accordion", ci_pick(zh, "交互式手风琴", "Interactive Accordion")),
    ("api-card", "card API"),
    ("api-accordion", "accordion API"),
  ]
  (page, toc)
}

///|
/// Showcase page for `@ui_widgets.kbd` and `@ui_widgets.divider`.
fn render_kbd_divider_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let last_shortcut = @ui_reactive.use_signal(
    ci_pick(
      zh, "点击右侧触发快捷键示例", "Click a shortcut action to preview",
    ),
  )

  let kbd_code =
    #|@ui_widgets.kbd(["Ctrl", "K"], test_id="kbd-search")
    #|@ui_widgets.kbd(["Cmd", "Shift", "P"], test_id="kbd-cmd")
    #|@ui_widgets.kbd(["G", "H"], separator="then", test_id="kbd-seq")
  let kbd_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "键盘快捷键徽章", "Keyboard Shortcut Badges"),
    description=ci_pick(
      zh, "使用 kbd 渲染组合键键帽，支持默认 '+' 连接符与自定义序列分隔符。",
      "Render keycap combinations with default '+' joiners or custom sequence separators.",
    ),
    code=kbd_code,
    test_id="demo-kbd-shortcuts",
    fn() {
      let shortcut_row = fn(
        label : String,
        keys : Array[String],
        sep : String,
        tid : String,
      ) -> @ui_dsl.Node {
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad_xy(10.0, 7.0),
            @ui_dsl.gap(10.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          children=[
            ci_text(label, size=13.0, tone=CiTone::Primary),
            @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
              @ui_widgets.kbd(keys, separator=sep, test_id=tid),
              @ui_widgets.button(
                ci_pick(zh, "模拟", "Try"),
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="\{tid}-try",
                on_click=fn() {
                  last_shortcut.set(label)
                  ctx.notify(
                    "Shortcut: \{label}",
                    variant=@ui_widgets.ToastVariant::Info,
                  )
                },
              ),
            ]),
          ],
        )
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        shortcut_row(
          ci_pick(zh, "打开全局搜索", "Global Search"),
          ["Ctrl", "K"],
          "+",
          "kbd-demo-ctrl-k",
        ),
        shortcut_row(
          ci_pick(zh, "命令面板", "Command Palette"),
          ["Cmd", "Shift", "P"],
          "+",
          "kbd-demo-cmd-shift-p",
        ),
        shortcut_row(
          ci_pick(zh, "跳转到首页", "Go to Home"),
          ["G", "H"],
          "then",
          "kbd-demo-seq-gh",
        ),
        shortcut_row(
          ci_pick(zh, "保存 / 格式化", "Save / Format"),
          ["Ctrl", "S"],
          " / ",
          "kbd-demo-custom-sep",
        ),
        ci_readout_chip(
          fn() { last_shortcut.get() },
          test_id="kbd-demo-last-shortcut",
        ),
      ])
    },
  )

  let divider_code =
    #|@ui_widgets.divider(thickness=1.0)
    #|@ui_widgets.divider(thickness=2.0)
    #|@ui_dsl.row(height=@ui_protocol.Size::Px(24.0), gap=12.0, align=@ui_protocol.Align::Center, children=[
    #|  @ui_dsl.text("Docs"),
    #|  @ui_widgets.divider(vertical=true, thickness=1.0),
    #|  @ui_dsl.text("Components"),
    #|  @ui_widgets.divider(vertical=true, thickness=2.0),
    #|  @ui_dsl.text("Labs"),
    #|])
  let divider_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "水平与垂直分割线", "Horizontal & Vertical Dividers",
    ),
    description=ci_pick(
      zh, "同步主题 border 令牌的水平/垂直分割线，支持自定义线条粗细（thickness >= 1.0）。",
      "Theme-synced horizontal and vertical separators with configurable line thickness (thickness >= 1.0).",
    ),
    code=divider_code,
    test_id="demo-divider-orientations",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        ci_text(
          ci_pick(
            zh, "水平分割线（1px / 2px / 4px）", "Horizontal Dividers (1px / 2px / 4px)",
          ),
          size=12.5,
          weight=@ui_protocol.FontWeight::SemiBold,
          tone=CiTone::Secondary,
        ),
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
          ci_text("Hairline (thickness=1.0)", size=12.5),
          @ui_widgets.divider(
            vertical=false,
            thickness=1.0,
            test_id="divider-demo-h1",
          ),
          ci_text("Medium (thickness=2.0)", size=12.5),
          @ui_widgets.divider(
            vertical=false,
            thickness=2.0,
            test_id="divider-demo-h2",
          ),
          ci_text("Bold (thickness=4.0)", size=12.5),
          @ui_widgets.divider(
            vertical=false,
            thickness=4.0,
            test_id="divider-demo-h4",
          ),
        ]),
        ci_text(
          ci_pick(
            zh, "垂直分割线（vertical=true）", "Vertical Dividers (vertical=true)",
          ),
          size=12.5,
          weight=@ui_protocol.FontWeight::SemiBold,
          tone=CiTone::Secondary,
        ),
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.h(34.0),
            @ui_dsl.pad_xy(12.0, 6.0),
            @ui_dsl.gap(12.0),
            @ui_dsl.align(@ui_protocol.Align::Stretch),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          children=[
            @ui_dsl.row(align=@ui_protocol.Align::Center, children=[
              ci_text("Docs", size=13.0),
            ]),
            @ui_widgets.divider(
              vertical=true,
              thickness=1.0,
              test_id="divider-demo-v1",
            ),
            @ui_dsl.row(align=@ui_protocol.Align::Center, children=[
              ci_text("Components", size=13.0),
            ]),
            @ui_widgets.divider(
              vertical=true,
              thickness=2.0,
              test_id="divider-demo-v2",
            ),
            @ui_dsl.row(align=@ui_protocol.Align::Center, children=[
              ci_text("Labs", size=13.0),
            ]),
          ],
        ),
      ])
    },
  )

  let api_kbd = @chrome.api_table(ctx, title="kbd API", [
    (
      "keys",
      "Array[String]",
      "-",
      ci_pick(
        zh, "按顺序渲染的键帽文本数组", "Ordered list of keycap labels",
      ),
    ),
    (
      "separator",
      "String",
      "\"+\"",
      ci_pick(
        zh, "相邻键帽间的分隔符号，空串时不显示", "Separator rendered between keycaps; hidden if empty",
      ),
    ),
    (
      "test_id",
      "String?",
      "None",
      ci_pick(zh, "自动化定位 ID", "Stable selector ID"),
    ),
  ])

  let api_divider = @chrome.api_table(ctx, title="divider API", [
    (
      "vertical",
      "Bool",
      "false",
      ci_pick(
        zh, "false 为水平铺满宽度，true 为垂直铺满高度", "false fills width horizontally; true fills height vertically",
      ),
    ),
    (
      "thickness",
      "Float",
      "1.0",
      ci_pick(
        zh, "分割线厚度（最小钳位为 1.0px）", "Line thickness in pixels (clamped to >= 1.0)",
      ),
    ),
    (
      "test_id",
      "String?",
      "None",
      ci_pick(zh, "自动化定位 ID", "Stable selector ID"),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(
          zh, "快捷键与分割线 Kbd & Divider", "Kbd & Divider",
        ),
        subtitle=ci_pick(
          zh, "清晰的快捷键组合键帽提示与主题自适应水平/垂直分割线。",
          "Crisp keyboard shortcut keycaps and theme-adaptive horizontal or vertical dividers.",
        ),
        badge="ui_widgets",
        test_id="page-header-kbd-divider",
      ),
      @chrome.demo_grid([kbd_card, divider_card]),
      api_kbd,
      api_divider,
    ],
    test_id="page-comp-kbd-divider",
  )

  let toc : Array[(String, String)] = [
    ("kbd", ci_pick(zh, "快捷键徽章", "Keyboard Shortcuts")),
    (
      "divider",
      ci_pick(zh, "水平与垂直分割线", "Horizontal & Vertical Dividers"),
    ),
    ("api-kbd", "kbd API"),
    ("api-divider", "divider API"),
  ]
  (page, toc)
}

///|
fn kaguya_embedded_gem_svg() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.8\"><polygon points=\"6 3 18 3 22 9 12 21 2 9 6 3\"/><line x1=\"2\" y1=\"9\" x2=\"22\" y2=\"9\"/><polyline points=\"6 3 9 9 12 21 15 9 18 3\"/></g></svg>"
}

///|
fn kaguya_inline_shield_svg() -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\"><g fill=\"none\" stroke=\"currentColor\" stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.8\"><path d=\"M12 3l7 3v5c0 4.5 -3 8.3 -7 10c-4 -1.7 -7 -5.5 -7 -10V6l7 -3Z\"/><path d=\"M9 12l2 2l4 -4\"/></g></svg>"
}

///|
/// Showcase page for `@ui_svg.icon`, `@ui_svg.iconify_icon`, and `@ui_svg.svg_file_icon`.
fn render_icon_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  @ui_svg.register_embedded_svg(
    "assets/kaguya-gem.svg",
    kaguya_embedded_gem_svg(),
  )
  let explorer_name = @ui_reactive.use_signal("lucide:sun")
  let explorer_size : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    (36.0 : Float),
  )

  let make_icon_tile = fn(
    label : String,
    icon_node : @ui_dsl.Node,
    tid : String,
  ) -> @ui_dsl.Node {
    @ui_dsl.column(
      style=@ui_dsl.Style::of([
        @ui_dsl.min_width(@ui_protocol.Size::Px(116.0)),
        @ui_dsl.pad_xy(12.0, 12.0),
        @ui_dsl.gap(8.0),
        @ui_dsl.align(@ui_protocol.Align::Center),
        @ui_dsl.justify(@ui_protocol.Justify::Center),
        @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
        @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
        @ui_dsl.border_dyn(fn() {
          ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
        }),
        @ui_dsl.animate(@ui_dsl.theme_transition()),
      ]),
      test_id=tid,
      children=[
        icon_node,
        ci_text(
          label,
          size=11.5,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
      ],
    )
  }

  let iconify_code =
    #|@ui_dsl.row(gap=12.0, flex_wrap=@ui_protocol.FlexWrap::Wrap, children=[
    #|  @ui_svg.iconify_icon("mdi:home", size=24.0, follow_theme=true),
    #|  @ui_svg.iconify_icon("lucide:search", size=24.0, color_fn=fn(t) { t.accent_primary }),
    #|  @ui_svg.iconify_icon("lucide:rocket", size=24.0, color_fn=fn(t) { t.accent_primary }),
    #|  @ui_svg.iconify_icon("mdi:heart", size=24.0, color_fn=fn(t) { t.danger }),
    #|  @ui_svg.iconify_icon("mdi:cog", size=24.0, follow_theme=true),
    #|  @ui_svg.iconify_icon("lucide:sparkles", size=24.0, color_fn=fn(t) { t.warning }),
    #|  @ui_svg.iconify_icon("line-md:loading-twotone-loop", size=24.0, color_fn=fn(t) { t.accent_primary }),
    #|])
  let iconify_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "Iconify 在线 SVG 图标（自动请求 + 本地缓存）", "Iconify Online SVG Icons (Auto-Fetch + Local Cache)",
    ),
    description=ci_pick(
      zh, "直接传入标准 `prefix:name` 即可按需拉取 Iconify SVG（支持内存 LRU + 磁盘持久化缓存与 SMIL 动画图标），并通过 `color_fn` 或 `follow_theme=true` 实时跟随主题色。",
      "Pass any standard `prefix:name` to fetch Iconify SVGs on demand with in-memory LRU + disk caching and automatic SMIL animation support, tinted via `color_fn` or `follow_theme=true`.",
    ),
    code=iconify_code,
    test_id="demo-icon-iconify",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        ci_wrap_row(
          [
            make_icon_tile(
              "mdi:home",
              @ui_svg.iconify_icon(
                "mdi:home",
                size=24.0,
                follow_theme=true,
                test_id="icon-demo-mdi-home",
              ),
              "icon-tile-mdi-home",
            ),
            make_icon_tile(
              "lucide:search",
              @ui_svg.iconify_icon(
                "lucide:search",
                size=24.0,
                color_fn=fn(t) { t.accent_primary },
                test_id="icon-demo-lucide-search",
              ),
              "icon-tile-lucide-search",
            ),
            make_icon_tile(
              "lucide:rocket",
              @ui_svg.iconify_icon(
                "lucide:rocket",
                size=24.0,
                color_fn=fn(t) { t.accent_primary },
                test_id="icon-demo-lucide-rocket",
              ),
              "icon-tile-lucide-rocket",
            ),
            make_icon_tile(
              "mdi:heart",
              @ui_svg.iconify_icon(
                "mdi:heart",
                size=24.0,
                color_fn=fn(t) { t.danger },
                test_id="icon-demo-mdi-heart",
              ),
              "icon-tile-mdi-heart",
            ),
            make_icon_tile(
              "mdi:cog",
              @ui_svg.iconify_icon(
                "mdi:cog",
                size=24.0,
                follow_theme=true,
                test_id="icon-demo-mdi-cog",
              ),
              "icon-tile-mdi-cog",
            ),
            make_icon_tile(
              "lucide:sparkles",
              @ui_svg.iconify_icon(
                "lucide:sparkles",
                size=24.0,
                color_fn=fn(t) { t.warning },
                test_id="icon-demo-lucide-sparkles",
              ),
              "icon-tile-lucide-sparkles",
            ),
            make_icon_tile(
              "line-md:loading-twotone-loop",
              @ui_svg.iconify_icon(
                "line-md:loading-twotone-loop",
                size=24.0,
                color_fn=fn(t) { t.accent_primary },
                test_id="icon-demo-line-md-loading",
              ),
              "icon-tile-line-md-loading",
            ),
          ],
          gap=10.0,
        ),
        ci_text(
          ci_pick(
            zh, "零布局抖动：加载期间自动占位，命中缓存后首帧直出；Native 目标通过 `ui_svg/native` 持久化缓存到本地磁盘。",
            "Zero layout shift: reserves exact bounding box while loading, renders synchronously on cache hit, and persists to local disk cache via `ui_svg/native`.",
          ),
          size=12.0,
          tone=CiTone::Muted,
        ),
      ])
    },
  )

  let explorer_code =
    #|let icon_name = @ui_reactive.use_signal("lucide:sun")
    #|let icon_size : @ui_reactive.Signal[Float] = @ui_reactive.use_signal((36.0 : Float))
    #|@ui_widgets.text_input(icon_name, placeholder="prefix:name")
    #|@ui_dsl.for_each(
    #|  fn() { [(icon_name.get(), icon_size.get())] },
    #|  key=fn(p) { "\{p.0}@\{p.1}" },
    #|  fn(pair) {
    #|    @ui_svg.iconify_icon(
    #|      pair.0,
    #|      size=pair.1,
    #|      color_fn=fn(t) { t.accent_primary },
    #|    )
    #|  },
    #|)
  let explorer_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "交互式 Iconify 图标预览", "Interactive Iconify Explorer",
    ),
    description=ci_pick(
      zh, "输入任意 Iconify 图标名（如 `lucide:sun`、`mdi:github`）或点选快捷预设并调节尺寸，通过 Keyed 响应式子树实时拉取并渲染。",
      "Type any Iconify icon name (e.g. `lucide:sun`, `mdi:github`) or click presets and size buttons to fetch and render reactively.",
    ),
    code=explorer_code,
    test_id="demo-icon-explorer",
    fn() {
      let presets : Array[String] = [
        "lucide:sun", "lucide:moon", "mdi:github", "mdi:lightning-bolt", "line-md:confirm-circle",
      ]
      let preset_btns : Array[@ui_dsl.Node] = []
      for p in presets {
        let pname = p
        preset_btns.push(
          @ui_widgets.button(
            pname,
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="icon-preset-\{pname}",
            on_click=fn() { explorer_name.set(pname) },
          ),
        )
      }
      let sizes : Array[(Float, String)] = [
        ((18.0 : Float), "18"),
        ((24.0 : Float), "24"),
        ((36.0 : Float), "36"),
        ((48.0 : Float), "48"),
      ]
      let size_btns : Array[@ui_dsl.Node] = []
      for entry in sizes {
        let sz = entry.0
        let lbl = entry.1
        size_btns.push(
          @ui_widgets.button(
            "\{lbl}px",
            variant=@ui_widgets.ButtonVariant::Ghost,
            test_id="icon-size-\{lbl}",
            on_click=fn() { explorer_size.set(sz) },
          ),
        )
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.text_input(
          explorer_name,
          placeholder=ci_pick(
            zh, "输入 Iconify 名称，如 lucide:sun 或 mdi:github", "Enter Iconify name, e.g. lucide:sun or mdi:github",
          ),
          width=@ui_protocol.Size::Fill,
          test_id="icon-demo-explorer-input",
        ),
        ci_wrap_row(preset_btns, gap=8.0),
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.gap(14.0),
            @ui_dsl.cross_gap(10.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
          ]),
          children=[
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w(88.0),
                @ui_dsl.h(88.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::Center),
                @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
                @ui_dsl.border_dyn(fn() {
                  ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
                }),
                @ui_dsl.animate(@ui_dsl.theme_transition()),
              ]),
              test_id="icon-demo-explorer-stage",
              children=[
                @ui_dsl.for_each(
                  fn() { [(explorer_name.get(), explorer_size.get())] },
                  key=fn(pair) { "\{pair.0}@\{pair.1}" },
                  fn(pair) {
                    @ui_svg.iconify_icon(
                      pair.0,
                      size=pair.1,
                      color_fn=fn(t) { t.accent_primary },
                      test_id="icon-demo-explorer-preview",
                    )
                  },
                ),
              ],
            ),
            @ui_dsl.column(gap=8.0, flex_grow=1.0, children=[
              ci_wrap_row(size_btns, gap=6.0),
              ci_readout_chip(
                fn() {
                  let sz_i = explorer_size.get().to_int()
                  "\{explorer_name.get()} · \{sz_i}×\{sz_i} px"
                },
                tone=CiTone::Accent,
                test_id="icon-demo-explorer-readout",
              ),
            ]),
          ],
        ),
      ])
    },
  )

  let static_code =
    #|// 1. Register an embedded project SVG for zero-I/O IconSource::File lookup
    #|@ui_svg.register_embedded_svg("assets/kaguya-gem.svg", "<svg viewBox=\"0 0 24 24\">...</svg>")
    #|@ui_svg.svg_file_icon(
    #|  "assets/kaguya-gem.svg",
    #|  size=32.0,
    #|  color_fn=fn(t) { t.accent_primary },
    #|)
    #|
    #|// 2. Or render inline SVG markup directly via IconSource::Inline
    #|@ui_svg.icon(
    #|  @ui_svg.IconSource::Inline("<svg viewBox=\"0 0 24 24\">...</svg>"),
    #|  size=32.0,
    #|  color_fn=fn(t) { t.success },
    #|)
  let static_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "项目静态 SVG 文件与内联 SVG", "Static / Embedded SVG Files & Inline SVG",
    ),
    description=ci_pick(
      zh, "通过 `register_embedded_svg` 注册静态嵌入资产并使用 `svg_file_icon` 零 I/O 渲染，或直接使用 `IconSource::Inline` 渲染自定义与 SMIL 动画 SVG。",
      "Register embedded project assets via `register_embedded_svg` for zero-I/O `svg_file_icon` rendering, or pass inline static/SMIL markup via `IconSource::Inline`.",
    ),
    code=static_code,
    test_id="demo-icon-static-inline",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        ci_wrap_row(
          [
            make_icon_tile(
              "svg_file_icon (assets/kaguya-gem.svg)",
              @ui_svg.svg_file_icon(
                "assets/kaguya-gem.svg",
                size=32.0,
                color_fn=fn(t) { t.accent_primary },
                test_id="icon-demo-file-gem",
              ),
              "icon-tile-file-gem",
            ),
            make_icon_tile(
              "IconSource::Inline (Shield)",
              @ui_svg.icon(
                @ui_svg.IconSource::Inline(kaguya_inline_shield_svg()),
                size=32.0,
                color_fn=fn(t) { t.success },
                test_id="icon-demo-inline-shield",
              ),
              "icon-tile-inline-shield",
            ),
            make_icon_tile(
              "Inline SMIL (confirm-circle)",
              @ui_svg.icon(
                @ui_svg.IconSource::Inline(
                  @ui_svg.icon_line_md_confirm_circle(),
                ),
                size=32.0,
                color_fn=fn(t) { t.accent_primary },
                test_id="icon-demo-inline-smil",
              ),
              "icon-tile-inline-smil",
            ),
          ],
          gap=12.0,
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Icon & ui_svg API", [
    (
      "icon(source, size?, color?, color_fn?, follow_theme?, placeholder?, fallback?)",
      "(IconSource, Float, ...) -> Node",
      "size=20.0, follow_theme=true",
      ci_pick(
        zh, "统一声明式图标组件，自动处理占位、缓存直出、失败降级与 SMIL 动画",
        "Unified declarative icon component with zero-layout-shift placeholder, cache fast-path, fallback, and SMIL support",
      ),
    ),
    (
      "iconify_icon(name, ...)",
      "(String, ...) -> Node",
      "size=20.0",
      ci_pick(
        zh, "Iconify 在线图标快捷组件（`\"prefix:name\"`，自动合并并发请求并缓存）",
        "Shorthand for `IconSource::Iconify(\"prefix:name\")` with request coalescing and caching",
      ),
    ),
    (
      "svg_file_icon(path, ...)",
      "(String, ...) -> Node",
      "size=20.0",
      ci_pick(
        zh, "静态嵌入或本地磁盘 `.svg` 文件快捷组件（`IconSource::File(path)`）",
        "Shorthand for embedded or local `.svg` file assets (`IconSource::File(path)`)",
      ),
    ),
    (
      "IconSource",
      "Iconify(String) | File(String) | Inline(String)",
      "—",
      ci_pick(
        zh, "图标资产来源枚举：Iconify 远程图标、文件资产或内联 SVG 字符串",
        "Unified icon source ADT: Iconify name, embedded/local file path, or inline SVG markup",
      ),
    ),
    (
      "register_embedded_svg(path, markup)",
      "(String, String) -> Unit",
      "—",
      ci_pick(
        zh, "注册编译期静态嵌入 SVG 供 `svg_file_icon` 零磁盘 I/O 读取",
        "Register statically embedded SVG markup for zero-I/O `svg_file_icon` lookup",
      ),
    ),
    (
      "preload_iconify_icon / use_icon",
      "(String) -> Unit / (IconSource) -> ReadonlySignal[IconStatus]",
      "—",
      ci_pick(
        zh, "预拉取图标到缓存或以响应式信号观察 Loading / Ready / Failed 状态",
        "Prefetch icons into cache or observe Loading / Ready / Failed status reactively",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "图标 Icon", "Icon"),
        subtitle=ci_pick(
          zh, "统一的纯 MoonBit 矢量图标体系：开箱即用 Iconify 在线 SVG（自动缓存与 SMIL 动画）、静态嵌入资产与内联 SVG。",
          "Unified pure MoonBit vector icon system supporting Iconify online SVGs (cached + SMIL-animated), embedded/local SVG files, and inline markup.",
        ),
        badge="ui_svg",
        test_id="page-header-icon",
      ),
      @chrome.demo_grid(
        [iconify_card, explorer_card, static_card],
        single_col=true,
      ),
      api,
    ],
    test_id="page-comp-icon",
  )

  let toc : Array[(String, String)] = [
    ("iconify", ci_pick(zh, "Iconify 在线图标", "Iconify Icons")),
    ("explorer", ci_pick(zh, "交互式预览", "Interactive Explorer")),
    ("static-inline", ci_pick(zh, "静态与内联 SVG", "Static & Inline SVG")),
    ("api", "API"),
  ]
  (page, toc)
}
