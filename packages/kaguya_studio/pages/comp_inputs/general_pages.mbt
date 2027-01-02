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
fn ci_hex_nibble(n : Int32) -> Char {
  let d = n & 0xF
  match d {
    0 => '0'
    1 => '1'
    2 => '2'
    3 => '3'
    4 => '4'
    5 => '5'
    6 => '6'
    7 => '7'
    8 => '8'
    9 => '9'
    10 => 'A'
    11 => 'B'
    12 => 'C'
    13 => 'D'
    14 => 'E'
    _ => 'F'
  }
}

///|
fn ci_color_hex(c : @ui_protocol.Color) -> String {
  let buf = StringBuilder()
  buf.write_char('#')
  let r = c.r.to_int()
  let g = c.g.to_int()
  let b = c.b.to_int()
  buf.write_char(ci_hex_nibble(r >> 4))
  buf.write_char(ci_hex_nibble(r))
  buf.write_char(ci_hex_nibble(g >> 4))
  buf.write_char(ci_hex_nibble(g))
  buf.write_char(ci_hex_nibble(b >> 4))
  buf.write_char(ci_hex_nibble(b))
  buf.to_string()
}

///|
fn ci_count_lines(s : String) -> Int32 {
  let mut lines = 1
  for ch in s {
    if ch == '\n' {
      lines = lines + 1
    }
  }
  lines
}

///|
fn ci_join_strings(arr : Array[String], sep : String) -> String {
  let buf = StringBuilder()
  for i in 0..<arr.length() {
    if i > 0 {
      buf.write_string(sep)
    }
    buf.write_string(arr[i])
  }
  buf.to_string()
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

  let sizes_styles_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "四档尺寸、语义色与按钮组", "Sizes, Semantic Variants & ButtonGroup",
    ),
    description=ci_pick(
      zh, "完整覆盖 Tiny/Small/Medium/Large 四档高度、Info/Success/Warning 语义色、Tertiary/Dashed/Round/Loading 与 ButtonGroup。",
      "Full 4-tier ControlSize heights, Info/Success/Warning tones, Tertiary/Dashed/Round/Loading states, and ButtonGroup.",
    ),
    code=(
      #|@ui_widgets.button("Tiny", size=@ui_dsl.ControlSize::Tiny)
      #|@ui_widgets.button("Info", variant=@ui_widgets.ButtonVariant::Info)
      #|@ui_widgets.button("Dashed", dashed=true, round=true)
      #|@ui_widgets.button_group([btn1, btn2, btn3])
    ),
    test_id="demo-button-parity",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_wrap_row([
          @ui_widgets.button("Tiny", size=@ui_dsl.ControlSize::Tiny),
          @ui_widgets.button("Small", size=@ui_dsl.ControlSize::Small),
          @ui_widgets.button("Medium", size=@ui_dsl.ControlSize::Medium),
          @ui_widgets.button("Large", size=@ui_dsl.ControlSize::Large),
        ]),
        ci_wrap_row([
          @ui_widgets.button("Info", variant=@ui_widgets.ButtonVariant::Info),
          @ui_widgets.button(
            "Success",
            variant=@ui_widgets.ButtonVariant::Success,
          ),
          @ui_widgets.button(
            "Warning",
            variant=@ui_widgets.ButtonVariant::Warning,
          ),
          @ui_widgets.button(
            "Tertiary",
            variant=@ui_widgets.ButtonVariant::Primary,
            tertiary=true,
          ),
          @ui_widgets.button("Dashed", dashed=true),
          @ui_widgets.button(
            "Round",
            variant=@ui_widgets.ButtonVariant::Primary,
            round=true,
          ),
          @ui_widgets.button(
            "Loading",
            variant=@ui_widgets.ButtonVariant::Primary,
            loading=true,
          ),
        ]),
        @ui_widgets.button_group(
          [
            @ui_widgets.button(
              ci_pick(zh, "左对齐", "Left"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              size=@ui_dsl.ControlSize::Small,
            ),
            @ui_widgets.button(
              ci_pick(zh, "居中", "Center"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              size=@ui_dsl.ControlSize::Small,
            ),
            @ui_widgets.button(
              ci_pick(zh, "右对齐", "Right"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              size=@ui_dsl.ControlSize::Small,
            ),
          ],
          test_id="button-demo-group",
        ),
      ])
    },
  )

  let pg_variant = @ui_reactive.use_signal("primary")
  let pg_size = @ui_reactive.use_signal("medium")
  let pg_round = @ui_reactive.use_signal(false)
  let pg_dashed = @ui_reactive.use_signal(false)
  let pg_loading = @ui_reactive.use_signal(false)
  let pg_disabled = @ui_reactive.use_signal(false)
  let pg_clicks : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)

  let button_playground = @chrome.props_playground(
    ctx,
    title=ci_pick(
      zh, "交互式属性演练场", "Interactive Props Playground",
    ),
    description=ci_pick(
      zh, "实时组合 Button 的变体、尺寸、圆角、虚线、加载与禁用状态，下方自动生成对应 MoonBit 调用代码。",
      "Combine Button variant, size, round, dashed, loading, and disabled props live with generated MoonBit code.",
    ),
    test_id="playground-button",
    code_fn=fn() {
      let v_expr = match pg_variant.get() {
        "secondary" => "@ui_widgets.ButtonVariant::Secondary"
        "info" => "@ui_widgets.ButtonVariant::Info"
        "success" => "@ui_widgets.ButtonVariant::Success"
        "danger" => "@ui_widgets.ButtonVariant::Danger"
        _ => "@ui_widgets.ButtonVariant::Primary"
      }
      let s_expr = match pg_size.get() {
        "tiny" => "@ui_dsl.ControlSize::Tiny"
        "small" => "@ui_dsl.ControlSize::Small"
        "large" => "@ui_dsl.ControlSize::Large"
        _ => "@ui_dsl.ControlSize::Medium"
      }
      "@ui_widgets.button(\"Deploy Build\", variant=\{v_expr}, size=\{s_expr}, round=\{pg_round.get()}, dashed=\{pg_dashed.get()}, loading=\{pg_loading.get()}, disabled=\{pg_disabled.get()})"
    },
    controls=fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_wrap_row(
          [
            @ui_widgets.segmented_control(
              pg_variant,
              [
                ("primary", "Primary"),
                ("secondary", "Secondary"),
                ("info", "Info"),
                ("success", "Success"),
                ("danger", "Danger"),
              ],
              test_id="playground-button-variant",
            ),
            @ui_widgets.segmented_control(
              pg_size,
              [
                ("tiny", "Tiny"),
                ("small", "Small"),
                ("medium", "Medium"),
                ("large", "Large"),
              ],
              test_id="playground-button-size",
            ),
          ],
          gap=10.0,
        ),
        ci_wrap_row(
          [
            @ui_widgets.switch_toggle(
              pg_round,
              label="round",
              test_id="playground-button-round",
            ),
            @ui_widgets.switch_toggle(
              pg_dashed,
              label="dashed",
              test_id="playground-button-dashed",
            ),
            @ui_widgets.switch_toggle(
              pg_loading,
              label="loading",
              test_id="playground-button-loading",
            ),
            @ui_widgets.switch_toggle(
              pg_disabled,
              label="disabled",
              test_id="playground-button-disabled",
            ),
          ],
          gap=12.0,
        ),
      ])
    },
    preview=fn() {
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=12.0,
        align=@ui_protocol.Align::Center,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          @ui_dsl.for_each(
            fn() {
              [
                (
                  pg_variant.get(),
                  pg_size.get(),
                  pg_round.get(),
                  pg_dashed.get(),
                  pg_loading.get(),
                  pg_disabled.get(),
                ),
              ]
            },
            key=fn(p) { "\{p.0}-\{p.1}-\{p.2}-\{p.3}-\{p.4}-\{p.5}" },
            fn(p) {
              let variant = match p.0 {
                "secondary" => @ui_widgets.ButtonVariant::Secondary
                "info" => @ui_widgets.ButtonVariant::Info
                "success" => @ui_widgets.ButtonVariant::Success
                "danger" => @ui_widgets.ButtonVariant::Danger
                _ => @ui_widgets.ButtonVariant::Primary
              }
              let size = match p.1 {
                "tiny" => @ui_dsl.ControlSize::Tiny
                "small" => @ui_dsl.ControlSize::Small
                "large" => @ui_dsl.ControlSize::Large
                _ => @ui_dsl.ControlSize::Medium
              }
              @ui_widgets.button(
                ci_pick(zh, "部署构建", "Deploy Build"),
                variant~,
                size~,
                round=p.2,
                dashed=p.3,
                loading=p.4,
                disabled=p.5,
                test_id="playground-button-live",
                on_click=fn() { pg_clicks.update(fn(c) { c + 1 }) },
              )
            },
          ),
          ci_readout_chip(
            fn() {
              if ctx.is_zh() {
                "点击次数：\{pg_clicks.get()}"
              } else {
                "Clicks: \{pg_clicks.get()}"
              }
            },
            test_id="playground-button-clicks",
          ),
        ],
      )
    },
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "按钮 Button", "Button"),
        subtitle=ci_pick(
          zh, "用于触发即时业务动作，支持四档 ControlSize、五色语义变体、Tertiary/Dashed/Round/Loading 形态与 ButtonGroup。",
          "Trigger immediate actions with 4 ControlSize tiers, 5 semantic tones, Tertiary/Dashed/Round/Loading styles, and ButtonGroup.",
        ),
        badge="ui_widgets",
        test_id="page-header-button",
      ),
      button_playground,
      @chrome.demo_grid([
        basic_card, disabled_card, sizes_styles_card, counter_card, row_card,
      ]),
      api,
    ],
    test_id="page-comp-button",
  )

  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "基础变体", "Basic Variants")),
    ("disabled", ci_pick(zh, "禁用与破坏性", "Disabled & Destructive")),
    (
      "parity",
      ci_pick(
        zh, "四档尺寸、语义色与按钮组", "Sizes, Semantic Variants & ButtonGroup",
      ),
    ),
    ("counter", ci_pick(zh, "交互计数器", "Interactive Counter")),
    ("theme-row", ci_pick(zh, "操作栏与主题", "Button Row & Theme")),
    ("api", "API"),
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

///|
/// Dedicated showcase page for `@ui_widgets.badge`.
fn render_badge_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let unread : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(7)
  let show_dot = @ui_reactive.use_signal(true)

  let variants_code =
    #|@ui_dsl.row(gap=8.0, flex_wrap=@ui_protocol.FlexWrap::Wrap, children=[
    #|  @ui_widgets.badge("Neutral", variant=@ui_widgets.BadgeVariant::Neutral),
    #|  @ui_widgets.badge("Accent", variant=@ui_widgets.BadgeVariant::Accent),
    #|  @ui_widgets.badge("Success", variant=@ui_widgets.BadgeVariant::Success),
    #|  @ui_widgets.badge("Warning", variant=@ui_widgets.BadgeVariant::Warning),
    #|  @ui_widgets.badge("Danger", variant=@ui_widgets.BadgeVariant::Danger),
    #|])
  let variants_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "语义徽标变体", "Semantic Variants"),
    description=ci_pick(
      zh, "五种内置语义色板（Neutral / Accent / Success / Warning / Danger），自动随明暗主题保持高对比度。",
      "Five semantic palettes (Neutral, Accent, Success, Warning, Danger) synced to active theme tokens.",
    ),
    code=variants_code,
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

  let count_code =
    #|let unread = @ui_reactive.use_signal(7)
    #|@ui_dsl.for_each(
    #|  fn() { [unread.get()] },
    #|  key=fn(n) { "\{n}" },
    #|  fn(n) {
    #|    let label = if n > 99 { "99+" } else { "\{n}" }
    #|    @ui_widgets.badge(label, variant=@ui_widgets.BadgeVariant::Danger)
    #|  },
    #|)
  let count_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "动态计数与圆点状态", "Dynamic Count & Status Dot",
    ),
    description=ci_pick(
      zh, "结合 Signal 动态驱动未读计数（含 99+ 封顶）与小圆点状态指示，零整树重建。",
      "Combine reactive Signals with Badges for unread counters (with 99+ cap) and live status dots.",
    ),
    code=count_code,
    test_id="demo-badge-count",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad_xy(12.0, 10.0),
            @ui_dsl.gap(12.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          children=[
            @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
              ci_text(
                ci_pick(zh, "消息收件箱", "Inbox Messages"),
                size=13.0,
                weight=@ui_protocol.FontWeight::Medium,
              ),
              @ui_dsl.for_each(
                fn() { [unread.get()] },
                key=fn(n) { "unread-\{n}" },
                fn(n) {
                  if n <= 0 {
                    @ui_widgets.badge(
                      ci_pick(zh, "已读", "Clean"),
                      variant=@ui_widgets.BadgeVariant::Success,
                      test_id="badge-demo-count-pill",
                    )
                  } else {
                    let lbl = if n > 99 { "99+" } else { "\{n}" }
                    @ui_widgets.badge(
                      lbl,
                      variant=@ui_widgets.BadgeVariant::Danger,
                      test_id="badge-demo-count-pill",
                    )
                  }
                },
              ),
            ]),
            @ui_dsl.row(gap=6.0, align=@ui_protocol.Align::Center, children=[
              @ui_dsl.show(fn() { show_dot.get() }, fn() {
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(8.0),
                    @ui_dsl.h(8.0),
                    @ui_dsl.radius(999.0),
                    @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().success }),
                  ]),
                )
              }),
              ci_text(
                ci_pick(zh, "实时同步在线", "Live Sync"),
                size=12.5,
                tone=CiTone::Secondary,
              ),
            ]),
          ],
        ),
        ci_wrap_row(
          [
            @ui_widgets.button(
              "+1",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="badge-demo-inc",
              on_click=fn() { unread.update(fn(n) { n + 1 }) },
            ),
            @ui_widgets.button(
              "+50",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="badge-demo-inc50",
              on_click=fn() { unread.update(fn(n) { n + 50 }) },
            ),
            @ui_widgets.button(
              ci_pick(zh, "清零", "Clear"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="badge-demo-clear",
              on_click=fn() { unread.set(0) },
            ),
            @ui_widgets.switch_toggle(
              show_dot,
              label=ci_pick(zh, "状态圆点", "Status Dot"),
              test_id="badge-demo-dot-switch",
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  let overlay_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "右上角通知角标 badge_overlay", "Corner Badge Overlay",
    ),
    description=ci_pick(
      zh, "包裹任意头像或按钮，支持 max=99（99+ 封顶）、dot 小红点、show_zero 与 120Hz processing 呼吸动效。",
      "Wrap any avatar or button with superscript counts (max=99 -> 99+), dot, show_zero, and 120Hz processing pulse.",
    ),
    code=(
      #|@ui_widgets.badge_overlay(
      #|  @ui_widgets.avatar("KU", size=38.0),
      #|  count=fn() { unread.get() },
      #|  max=99,
      #|  processing=true,
      #|)
    ),
    test_id="demo-badge-overlay",
    fn() {
      ci_wrap_row(
        [
          @ui_widgets.badge_overlay(
            @ui_widgets.avatar("KU", size=38.0),
            count=fn() { unread.get() },
            max=99,
            variant=@ui_widgets.BadgeVariant::Danger,
            test_id="badge-overlay-count",
          ),
          @ui_widgets.badge_overlay(
            @ui_widgets.button(
              ci_pick(zh, "通知中心", "Inbox"),
              variant=@ui_widgets.ButtonVariant::Secondary,
            ),
            count=fn() { 128 },
            max=99,
            variant=@ui_widgets.BadgeVariant::Danger,
            test_id="badge-overlay-max99",
          ),
          @ui_widgets.badge_overlay(
            @ui_widgets.avatar("AI", size=38.0),
            dot=true,
            processing=true,
            variant=@ui_widgets.BadgeVariant::Success,
            test_id="badge-overlay-processing",
          ),
          @ui_widgets.badge_overlay(
            @ui_widgets.button(
              "Zero",
              variant=@ui_widgets.ButtonVariant::Secondary,
            ),
            count=fn() { 0 },
            show_zero=true,
            variant=@ui_widgets.BadgeVariant::Neutral,
            test_id="badge-overlay-zero",
          ),
        ],
        gap=18.0,
      )
    },
  )

  let api = @chrome.api_table(ctx, title="badge & badge_overlay API", [
    (
      "label / variant",
      "String / BadgeVariant",
      "- / Neutral",
      ci_pick(
        zh, "状态胶囊文案与语义色（Neutral | Accent | Success | Warning | Danger）",
        "Badge text & semantic tone",
      ),
    ),
    (
      "badge_overlay(child, count?, max?, dot?, processing?)",
      "Node",
      "max=99 / dot=false",
      ci_pick(
        zh, "包裹式角标、99+ 封顶、小红点与呼吸动效", "Corner overlay badge with 99+ cap, dot, and pulse",
      ),
    ),
    (
      "show_zero / offset_x / offset_y",
      "Bool / Float / Float",
      "false / 0.0 / 0.0",
      ci_pick(
        zh, "零值显示开关与角标偏移微调", "Zero visibility and corner offset tuning",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "徽标 Badge", "Badge"),
        subtitle=ci_pick(
          zh, "轻量语义状态胶囊与右上角包裹式通知角标 badge_overlay（99+ 封顶、圆点与呼吸动效）。",
          "Semantic status pills and corner notification badge_overlay with 99+ cap, dot, and breathing pulse.",
        ),
        badge="ui_widgets",
        test_id="page-header-badge",
      ),
      @chrome.demo_grid([variants_card, count_card, overlay_card]),
      api,
    ],
    test_id="page-comp-badge",
  )

  let toc : Array[(String, String)] = [
    ("variants", ci_pick(zh, "语义徽标变体", "Semantic Variants")),
    (
      "count",
      ci_pick(zh, "动态计数与圆点状态", "Dynamic Count & Status Dot"),
    ),
    (
      "overlay",
      ci_pick(zh, "右上角通知角标 badge_overlay", "Corner Badge Overlay"),
    ),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.avatar`.
fn render_avatar_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let round_mode = @ui_reactive.use_signal(true)
  let selected_member = @ui_reactive.use_signal("Kaguya Core (Online)")

  let shape_code =
    #|@ui_widgets.avatar("Alice Lin", size=28.0, round=true, test_id="avatar-sm")
    #|@ui_widgets.avatar("Bob Chen", size=36.0, round=true, test_id="avatar-md")
    #|@ui_widgets.avatar("Kaguya Studio", size=48.0, round=false, test_id="avatar-lg-sq")
  let shape_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "首字母回退、尺寸与形状", "Initials, Sizes & Shapes",
    ),
    description=ci_pick(
      zh, "未提供 RGBA 图像时自动提取姓名首字母，支持任意像素尺寸与圆形 / 圆角方形切换。",
      "Automatic initials fallback when no RGBA buffer is provided, supporting custom pixel sizes and circular or rounded-square shapes.",
    ),
    code=shape_code,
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

  let status_code =
    #|@ui_widgets.avatar("Kaguya", size=40.0, status=@ui_widgets.AvatarStatus::Online)
    #|@ui_widgets.avatar("Elena", size=40.0, status=@ui_widgets.AvatarStatus::Away)
    #|@ui_widgets.avatar("Marcus", size=40.0, status=@ui_widgets.AvatarStatus::Busy)
    #|@ui_widgets.avatar("Guest", size=40.0, status=@ui_widgets.AvatarStatus::Offline)
  let status_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "在线状态指示点", "Presence Status Indicators"),
    description=ci_pick(
      zh, "内置 Online / Away / Busy / Offline 四态右下角状态点，适合团队成员列表与协作顶栏。",
      "Built-in Online, Away, Busy, and Offline presence dots for team rosters and collaboration headers.",
    ),
    code=status_code,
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

  let color_code =
    #|@ui_widgets.avatar("Emerald", size=38.0, bg_color=@ui_protocol.Color::hex(0x18A058))
    #|@ui_widgets.avatar("Ocean", size=38.0, bg_color=@ui_protocol.Color::hex(0x2080F0))
    #|@ui_widgets.avatar("Violet", size=38.0, bg_color=@ui_protocol.Color::hex(0x8A2BE2))
    #|@ui_widgets.avatar("Amber", size=38.0, bg_color=@ui_protocol.Color::hex(0xF0A020))
  let color_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "自定义背景色板", "Custom Background Palettes"),
    description=ci_pick(
      zh, "通过 bg_color 为不同业务角色或组织分配专属品牌识别色。",
      "Pass bg_color to assign distinct brand or team identity hues.",
    ),
    code=color_code,
    test_id="demo-avatar-colors",
    fn() {
      ci_wrap_row(
        [
          @ui_widgets.avatar(
            "Emerald",
            size=38.0,
            bg_color=@ui_protocol.Color::hex(0x18A058U),
            test_id="avatar-color-emerald",
          ),
          @ui_widgets.avatar(
            "Ocean",
            size=38.0,
            bg_color=@ui_protocol.Color::hex(0x2080F0U),
            test_id="avatar-color-ocean",
          ),
          @ui_widgets.avatar(
            "Violet",
            size=38.0,
            bg_color=@ui_protocol.Color::hex(0x8A2BE2U),
            test_id="avatar-color-violet",
          ),
          @ui_widgets.avatar(
            "Amber",
            size=38.0,
            bg_color=@ui_protocol.Color::hex(0xF0A020U),
            test_id="avatar-color-amber",
          ),
        ],
        gap=12.0,
      )
    },
  )

  let group_rgba_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "头像组 AvatarGroup 与 RGBA 图像", "AvatarGroup (+N) & Image RGBA",
    ),
    description=ci_pick(
      zh, "重叠堆叠头像组自动计算 +N 溢出角标，并支持直接传入解码后的 RGBA 像素头像。",
      "Overlapping avatar_group with automatic +N overflow badge plus direct RGBA bitmap avatars.",
    ),
    code=(
      #|@ui_widgets.avatar_group([
      #|  @ui_widgets.AvatarGroupItem::new(name="Alice"),
      #|  @ui_widgets.AvatarGroupItem::new(name="Bob"),
      #|  ...,
      #|], max=3, size=36.0)
    ),
    test_id="demo-avatar-group",
    fn() {
      let rgba_buf : Array[Byte] = []
      for y in 0..<16 {
        for x in 0..<16 {
          rgba_buf.push((40 + x * 12).to_byte())
          rgba_buf.push((160 + y * 5).to_byte())
          rgba_buf.push((140 + (15 - x) * 6).to_byte())
          rgba_buf.push(b'\xFF')
        }
      }
      let img_bytes = Bytes::from_array(rgba_buf)
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.avatar_group(
          [
            @ui_widgets.AvatarGroupItem::new(
              name="Kaguya",
              image_rgba=img_bytes,
              image_width=16,
              image_height=16,
            ),
            @ui_widgets.AvatarGroupItem::new(name="Alice Lin"),
            @ui_widgets.AvatarGroupItem::new(name="Bob Chen"),
            @ui_widgets.AvatarGroupItem::new(name="Carol Wu"),
            @ui_widgets.AvatarGroupItem::new(name="David Zhao"),
          ],
          max=3,
          size=36.0,
          test_id="avatar-demo-group",
        ),
        ci_wrap_row(
          [
            @ui_widgets.avatar(
              "Bitmap",
              image_rgba=img_bytes,
              img_width=16,
              img_height=16,
              size=40.0,
              test_id="avatar-demo-rgba",
            ),
            @ui_widgets.avatar(
              "Fallback",
              size=40.0,
              test_id="avatar-demo-fallback",
            ),
          ],
          gap=12.0,
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="avatar API", [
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
        zh, "true 为圆形，false 为圆角方形", "true for circle, false for rounded square",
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
        title=ci_pick(zh, "头像 Avatar", "Avatar"),
        subtitle=ci_pick(
          zh, "用于展示用户或实体的身份图标，支持 RGBA 图像、首字母回退、圆角形态及在线状态指示。",
          "Display user or entity identities with RGBA image support, automatic initials fallback, shape toggles, and presence dots.",
        ),
        badge="ui_widgets",
        test_id="page-header-avatar",
      ),
      @chrome.demo_grid([shape_card, status_card, color_card, group_rgba_card]),
      api,
    ],
    test_id="page-comp-avatar",
  )

  let toc : Array[(String, String)] = [
    ("shapes", ci_pick(zh, "尺寸与形状", "Sizes & Shapes")),
    ("status", ci_pick(zh, "在线状态", "Presence Status")),
    ("colors", ci_pick(zh, "自定义背景色", "Custom Palettes")),
    (
      "group",
      ci_pick(
        zh, "头像组 AvatarGroup 与 RGBA 图像", "AvatarGroup (+N) & Image RGBA",
      ),
    ),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.card`.
fn render_card_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let card_clicks : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let bookmarked = @ui_reactive.use_signal(false)

  let surface_code =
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
  let surface_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "标准与悬浮卡片", "Standard & Elevated Cards"),
    description=ci_pick(
      zh, "elevated=false 呈现扁平描边表面，elevated=true 叠加柔和层级阴影与抬升背景色。",
      "elevated=false renders a flat bordered surface; elevated=true adds layered elevation shadow and elevated surface token.",
    ),
    code=surface_code,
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
                zh, "使用 bg_surface_elevated 与 BoxShadow 突出视觉焦点，适合预览卡片与核心指标。",
                "Uses bg_surface_elevated and BoxShadow to emphasize featured panels and previews.",
              ),
              size=12.5,
              tone=CiTone::Secondary,
            ),
            @ui_dsl.row(
              gap=10.0,
              align=@ui_protocol.Align::Center,
              flex_wrap=@ui_protocol.FlexWrap::Wrap,
              children=[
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
              ],
            ),
          ],
        ),
      ])
    },
  )

  let slots_code =
    #|@ui_widgets.card(
    #|  width=@ui_protocol.Size::Fill,
    #|  padding=@ui_protocol.Edge::all(16.0),
    #|  gap=12.0,
    #|  children=[
    #|    // Header row
    #|    @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[...]),
    #|    @ui_widgets.divider(),
    #|    // Body
    #|    @ui_dsl.text("Card body content..."),
    #|    @ui_widgets.divider(),
    #|    // Footer action bar
    #|    @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[...]),
    #|  ],
    #|)
  let slots_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "标题栏、正文与操作底栏", "Header, Body & Footer Slots",
    ),
    description=ci_pick(
      zh, "搭配 divider 与弹性布局轻松组合标题扩展、核心正文与底部操作按钮区。",
      "Compose structured header actions, body descriptions, and footer controls cleanly using divider and flex rows.",
    ),
    code=slots_code,
    test_id="demo-card-slots",
    fn() {
      @ui_widgets.card(
        elevated=false,
        width=@ui_protocol.Size::Fill,
        gap=12.0,
        test_id="card-demo-structured",
        children=[
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.gap(8.0),
              @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
            ]),
            children=[
              @ui_dsl.row(gap=8.0, align=@ui_protocol.Align::Center, children=[
                @ui_widgets.avatar("Kaguya", size=30.0, round=true),
                @ui_dsl.column(gap=2.0, children=[
                  ci_text(
                    "Kaguya Engine v0.1",
                    size=13.5,
                    weight=@ui_protocol.FontWeight::SemiBold,
                  ),
                  ci_text("unmbt/kaguya", size=11.5, tone=CiTone::Muted),
                ]),
              ]),
              @ui_widgets.badge(
                "AOT",
                variant=@ui_widgets.BadgeVariant::Success,
              ),
            ],
          ),
          @ui_widgets.divider(),
          @ui_dsl.row(
            style=@ui_dsl.Style::of([@ui_dsl.w_fill(), @ui_dsl.shrinkable()]),
            children=[
              @ui_widgets.selectable_text(
                ci_pick(
                  zh, "纯 MoonBit 声明式跨平台 GUI 框架：开发期支持组件级 V8 热重载，发布期静态链接为原生可执行文件。",
                  "Pure MoonBit declarative cross-platform GUI: component-level V8 HMR in Dev and statically linked native AOT binaries in Release.",
                ),
                size=13.0,
                color_fn=fn(t) { t.text_secondary },
              ),
            ],
          ),
          @ui_widgets.divider(),
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w_fill(),
              @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
              @ui_dsl.align(@ui_protocol.Align::Center),
              @ui_dsl.gap(8.0),
              @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
            ]),
            children=[
              ci_text_dyn(
                fn() {
                  if bookmarked.get() {
                    if ctx.is_zh() {
                      "已加入收藏"
                    } else {
                      "Bookmarked"
                    }
                  } else if ctx.is_zh() {
                    "未收藏"
                  } else {
                    "Not bookmarked"
                  }
                },
                size=12.0,
                tone=CiTone::Accent,
                test_id="card-demo-bookmark-state",
              ),
              @ui_dsl.row(gap=8.0, children=[
                @ui_widgets.button(
                  ci_pick(zh, "切换收藏", "Toggle Star"),
                  variant=@ui_widgets.ButtonVariant::Secondary,
                  test_id="card-demo-bookmark-btn",
                  on_click=fn() { bookmarked.update(fn(b) { !b }) },
                ),
                @ui_widgets.button(
                  ci_pick(zh, "打开详情", "Inspect"),
                  variant=@ui_widgets.ButtonVariant::Primary,
                  test_id="card-demo-inspect-btn",
                  on_click=fn() {
                    ctx.message(
                      ci_pick(
                        ctx.is_zh_peek(),
                        "打开卡片详情预览",
                        "Opened card detail preview",
                      ),
                      variant=@ui_widgets.ToastVariant::Info,
                    )
                  },
                ),
              ]),
            ],
          ),
        ],
      )
    },
  )

  let embedded_code =
    #|@ui_widgets.card(
    #|  title="📖 如何成功",
    #|  embedded=true,
    #|  bordered=false,
    #|  width=@ui_protocol.Size::Px(320.0),
    #|  children=[
    #|    @ui_dsl.text("如果你年轻的时候不 996，你什么时候可以 996？..."),
    #|  ],
    #|)
  let embedded_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "嵌入效果", "Embedded"),
    description=ci_pick(
      zh, "在亮色模式下，有的时候你希望背景色暗一点，来和纯色背景分割。嵌入卡片会自动去除描边边框与悬浮阴影。",
      "In light mode, an embedded card uses a subtly tinted background without border or shadow to separate from a solid canvas.",
    ),
    code=embedded_code,
    test_id="demo-card-embedded",
    fn() {
      @ui_widgets.card(
        title=ci_pick(zh, "📖 如何成功", "📖 How to Succeed"),
        embedded=true,
        bordered=false,
        width=@ui_protocol.Size::Fill,
        gap=10.0,
        test_id="card-demo-embedded",
        children=[
          @ui_widgets.selectable_text(
            ci_pick(
              zh, "如果你年轻的时候不 996，你什么时候可以 996？你一辈子没有 996，你觉得你就很骄傲了？这个世界上，我们每一个人都希望成功，都希望美好生活，都希望被尊重，我请问大家，你不付出超越别人的努力和时间，你怎么能够实现你想要的成功？",
              "Embedded card without border or elevation shadow, using Naive UI's colorEmbedded surface token to separate cleanly from the parent container.",
            ),
            size=13.0,
            color_fn=fn(t) { t.text_secondary },
          ),
        ],
      )
    },
  )

  let api = @chrome.api_table(ctx, title="card API", [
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

  let pg_elevated = @ui_reactive.use_signal(true)
  let pg_bordered = @ui_reactive.use_signal(true)
  let pg_hoverable = @ui_reactive.use_signal(true)
  let pg_embedded = @ui_reactive.use_signal(false)
  let pg_card_size = @ui_reactive.use_signal("medium")

  let card_playground = @chrome.props_playground(
    ctx,
    title=ci_pick(
      zh, "交互式属性演练场", "Interactive Props Playground",
    ),
    description=ci_pick(
      zh, "实时调节 Card 的悬浮层级、描边、悬停反馈、嵌入背景与尺寸档位。",
      "Live-toggle Card elevated, bordered, hoverable, embedded, and size props with instant snippet generation.",
    ),
    test_id="playground-card",
    code_fn=fn() {
      let s_expr = match pg_card_size.get() {
        "small" => "@ui_dsl.ControlSize::Small"
        "large" => "@ui_dsl.ControlSize::Large"
        _ => "@ui_dsl.ControlSize::Medium"
      }
      let eff_b = pg_bordered.get() && !pg_embedded.get()
      let eff_e = pg_elevated.get() && !pg_embedded.get()
      "@ui_widgets.card(title=\"Release Summary\", size=\{s_expr}, elevated=\{eff_e}, bordered=\{eff_b}, hoverable=\{pg_hoverable.get()}, embedded=\{pg_embedded.get()}, children=[...])"
    },
    controls=fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.segmented_control(
          pg_card_size,
          [("small", "Small"), ("medium", "Medium"), ("large", "Large")],
          test_id="playground-card-size",
        ),
        ci_wrap_row(
          [
            @ui_widgets.switch_toggle(
              pg_elevated,
              label="elevated",
              test_id="playground-card-elevated",
            ),
            @ui_widgets.switch_toggle(
              pg_bordered,
              label="bordered",
              test_id="playground-card-bordered",
            ),
            @ui_widgets.switch_toggle(
              pg_hoverable,
              label="hoverable",
              test_id="playground-card-hoverable",
            ),
            @ui_widgets.switch_toggle(
              pg_embedded,
              label="embedded",
              test_id="playground-card-embedded",
            ),
          ],
          gap=12.0,
        ),
      ])
    },
    preview=fn() {
      @ui_dsl.for_each(
        fn() {
          [
            (
              pg_card_size.get(),
              pg_elevated.get(),
              pg_bordered.get(),
              pg_hoverable.get(),
              pg_embedded.get(),
            ),
          ]
        },
        key=fn(p) { "\{p.0}-\{p.1}-\{p.2}-\{p.3}-\{p.4}" },
        width=@ui_protocol.Size::Fill,
        fn(p) {
          let size = match p.0 {
            "small" => @ui_dsl.ControlSize::Small
            "large" => @ui_dsl.ControlSize::Large
            _ => @ui_dsl.ControlSize::Medium
          }
          @ui_widgets.card(
            title=ci_pick(zh, "发布概览卡片", "Release Summary"),
            width=@ui_protocol.Size::Fill,
            size~,
            elevated=p.1,
            bordered=p.2,
            hoverable=p.3,
            embedded=p.4,
            test_id="playground-card-live",
            header_extra=fn() {
              @ui_widgets.badge(
                "v0.22",
                variant=@ui_widgets.BadgeVariant::Success,
              )
            },
            children=[
              ci_text(
                ci_pick(
                  zh, "Native AOT 静态链接与 120Hz 动画轨道均已通过 Headless 布局审计。",
                  "Native AOT static link and 120Hz animation tracks verified via Headless layout audit.",
                ),
                size=13.0,
                tone=CiTone::Secondary,
              ),
            ],
          )
        },
      )
    },
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "卡片 Card", "Card"),
        subtitle=ci_pick(
          zh, "通用表面容器，支持标准描边与悬浮阴影两种层级，清晰组织模块、指标与操作栏。",
          "Structured surface container supporting flat bordered and elevated shadow layers for grouping content and actions.",
        ),
        badge="ui_widgets",
        test_id="page-header-card",
      ),
      card_playground,
      @chrome.demo_grid([surface_card, slots_card, embedded_card]),
      api,
    ],
    test_id="page-comp-card",
  )

  let toc : Array[(String, String)] = [
    ("variants", ci_pick(zh, "标准与悬浮卡片", "Standard & Elevated")),
    ("slots", ci_pick(zh, "标题、正文与底栏", "Header, Body & Footer")),
    ("embedded", ci_pick(zh, "嵌入效果", "Embedded")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.kbd`.
fn render_kbd_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let last_shortcut = @ui_reactive.use_signal(
    ci_pick(
      zh, "点击右侧模拟触发快捷键", "Click a shortcut action to preview",
    ),
  )

  let combos_code =
    #|@ui_widgets.kbd(["Ctrl", "K"], test_id="kbd-search")
    #|@ui_widgets.kbd(["Cmd", "Shift", "P"], test_id="kbd-cmd")
    #|@ui_widgets.kbd(["Alt", "Enter"], test_id="kbd-alt-enter")
  let combos_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "常用组合键徽章", "Shortcut Key Combinations"),
    description=ci_pick(
      zh, "默认以 '+' 连接多个修饰键与主键，自动同步主题边框与表面圆角。",
      "Joins modifier and action keys with '+' by default, synced with active theme surface and border tokens.",
    ),
    code=combos_code,
    test_id="demo-kbd-shortcuts",
    fn() {
      let shortcut_row = fn(
        label : String,
        keys : Array[String],
        tid : String,
      ) -> @ui_dsl.Node {
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad_xy(10.0, 7.0),
            @ui_dsl.gap(10.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
            @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
            @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.animate(@ui_dsl.theme_transition()),
          ]),
          children=[
            ci_text(label, size=13.0, tone=CiTone::Primary),
            @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
              @ui_widgets.kbd(keys, test_id=tid),
              @ui_widgets.button(
                ci_pick(zh, "模拟", "Try"),
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="\{tid}-try",
                on_click=fn() {
                  last_shortcut.set(label)
                  ctx.message(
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
          "kbd-demo-ctrl-k",
        ),
        shortcut_row(
          ci_pick(zh, "命令面板", "Command Palette"),
          ["Cmd", "Shift", "P"],
          "kbd-demo-cmd-shift-p",
        ),
        shortcut_row(
          ci_pick(zh, "切换侧边栏", "Toggle Sidebar"),
          ["Ctrl", "B"],
          "kbd-demo-ctrl-b",
        ),
        ci_readout_chip(
          fn() { last_shortcut.get() },
          test_id="kbd-demo-last-shortcut",
        ),
      ])
    },
  )

  let sep_code =
    #|@ui_widgets.kbd(["G", "H"], separator="then", test_id="kbd-seq")
    #|@ui_widgets.kbd(["Ctrl", "S"], separator=" / ", test_id="kbd-slash")
    #|@ui_widgets.kbd(["Esc"], separator="", test_id="kbd-single")
  let sep_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "自定义分隔符与序列键", "Custom Separators & Key Sequences",
    ),
    description=ci_pick(
      zh, "通过 separator 自定义按键连接词（如 'then'、'/' 或空串），适用于 Vim/IDE 多步快捷键说明。",
      "Customize keycap joiners via separator ('then', '/', or empty) for multi-step chords and Vim-style sequences.",
    ),
    code=sep_code,
    test_id="demo-kbd-separators",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_wrap_row(
          [
            @ui_widgets.kbd(
              ["G", "H"],
              separator="then",
              test_id="kbd-demo-seq-gh",
            ),
            ci_text(
              ci_pick(zh, "跳转到首页", "Go to Home"),
              size=12.5,
              tone=CiTone::Secondary,
            ),
          ],
          gap=10.0,
        ),
        ci_wrap_row(
          [
            @ui_widgets.kbd(
              ["Ctrl", "S"],
              separator=" / ",
              test_id="kbd-demo-custom-sep",
            ),
            ci_text(
              ci_pick(zh, "保存或格式化", "Save / Format"),
              size=12.5,
              tone=CiTone::Secondary,
            ),
          ],
          gap=10.0,
        ),
        ci_wrap_row(
          [
            @ui_widgets.kbd(["Tab"], test_id="kbd-demo-tab"),
            @ui_widgets.kbd(["Esc"], test_id="kbd-demo-esc"),
            @ui_widgets.kbd(["Enter"], test_id="kbd-demo-enter"),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  let live_key = @ui_reactive.use_signal("")
  let live_key_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "实时按键高亮监听", "Live Keyboard Press Highlight",
    ),
    description=ci_pick(
      zh, "点击下方监听面板聚焦后按下键盘按键（如 K / Enter / Esc / Tab / Space），对应键帽立即响应高亮。",
      "Focus the live pad below and press keys (K / Enter / Esc / Tab / Space) to light up matching keycaps.",
    ),
    code=(
      #|@ui_protocol.emit_bind_event(pad.id(), @ui_protocol.EventKind::KeyDown, hid)
    ),
    test_id="demo-kbd-live",
    fn() {
      let keys_list = ["Ctrl", "Shift", "K", "Enter", "Esc", "Tab", "Space"]
      let key_pills : Array[@ui_dsl.Node] = []
      for k in keys_list {
        let key_name = k
        key_pills.push(
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.pad_xy(10.0, 5.0),
              @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
              @ui_dsl.bg_dyn(fn() {
                let t = @ui_dsl.use_theme()
                if live_key.get() == key_name {
                  t.accent_primary
                } else {
                  t.bg_surface_secondary
                }
              }),
              @ui_dsl.border_dyn(fn() {
                let t = @ui_dsl.use_theme()
                (
                  (1.0 : Float),
                  if live_key.get() == key_name {
                    t.accent_primary
                  } else {
                    t.border
                  },
                )
              }),
              @ui_dsl.animate(@ui_protocol.Transition::snappy()),
            ]),
            children=[
              @ui_dsl.text_dyn(
                fn() { key_name },
                size=12.5,
                weight=@ui_protocol.FontWeight::SemiBold,
                color=@ui_dsl.use_theme_peek().text_primary,
              ),
            ],
          ),
        )
      }
      let pad = @ui_dsl.column(
        style=@ui_dsl.Style::of([
          @ui_dsl.w_fill(),
          @ui_dsl.pad(12.0),
          @ui_dsl.gap(10.0),
          @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
          @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
          @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
        ]),
        test_id="kbd-live-pad",
        children=[
          @ui_dsl.row(
            width=@ui_protocol.Size::Fill,
            gap=8.0,
            cross_gap=8.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            children=key_pills,
          ),
          ci_readout_chip(fn() {
            let cur = live_key.get()
            if cur.is_empty() {
              ci_pick(
                zh, "点击此处聚焦并按任意键...", "Click to focus & press a key...",
              )
            } else {
              ci_pick(zh, "当前按下：\{cur}", "Pressed: \{cur}")
            }
          }),
        ],
      )
      @ui_protocol.emit_set_semantics(pad.id(), {
        ..@ui_protocol.A11yProps::empty(),
        role: Some(@ui_protocol.A11yRole::Button),
        label: Some("Live Keyboard Pad"),
        state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
      })
      let hid = @ui_protocol.register_handler(fn(ev) {
        match ev {
          @ui_protocol.EventFrame::Pointer(
            kind=@ui_protocol.EventKind::PointerDown,
            ..
          ) => @ui_protocol.request_focus(pad.id())
          @ui_protocol.EventFrame::Key(
            kind=@ui_protocol.EventKind::KeyDown,
            key_code~,
            modifiers~,
            ..
          ) =>
            if key_code == @ui_protocol.KEY_ENTER {
              live_key.set("Enter")
            } else if key_code == @ui_protocol.KEY_ESCAPE {
              live_key.set("Esc")
            } else if key_code == @ui_protocol.KEY_TAB {
              live_key.set("Tab")
            } else if key_code == @ui_protocol.KEY_SPACE {
              live_key.set("Space")
            } else if key_code == 75U || key_code == 107U {
              live_key.set("K")
            } else if (modifiers & @ui_protocol.KEY_MOD_CTRL) != b'\x00' {
              live_key.set("Ctrl")
            } else if (modifiers & @ui_protocol.KEY_MOD_SHIFT) != b'\x00' {
              live_key.set("Shift")
            } else {
              live_key.set("Key#\{key_code}")
            }
          @ui_protocol.EventFrame::Key(kind=@ui_protocol.EventKind::KeyUp, ..) =>
            live_key.set("")
          _ => ()
        }
      })
      @ui_protocol.emit_bind_event(
        pad.id(),
        @ui_protocol.EventKind::PointerDown,
        hid,
      )
      @ui_protocol.emit_bind_event(
        pad.id(),
        @ui_protocol.EventKind::KeyDown,
        hid,
      )
      @ui_protocol.emit_bind_event(pad.id(), @ui_protocol.EventKind::KeyUp, hid)
      @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(hid) })
      pad
    },
  )

  let api = @chrome.api_table(ctx, title="kbd API", [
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

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "快捷键 Kbd", "Kbd"),
        subtitle=ci_pick(
          zh, "清晰直观的键盘快捷键键帽与按键序列提示组件，支持实时按键高亮监听。",
          "Crisp keyboard keycaps and chord sequences with live keyboard press highlighting.",
        ),
        badge="ui_widgets",
        test_id="page-header-kbd",
      ),
      @chrome.demo_grid([combos_card, sep_card, live_key_card]),
      api,
    ],
    test_id="page-comp-kbd",
  )

  let toc : Array[(String, String)] = [
    ("combos", ci_pick(zh, "常用组合键", "Key Combinations")),
    ("separators", ci_pick(zh, "自定义分隔符", "Custom Separators")),
    (
      "live",
      ci_pick(zh, "实时按键高亮监听", "Live Keyboard Press Highlight"),
    ),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.divider`.
fn render_divider_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()

  let horiz_code =
    #|@ui_widgets.divider(thickness=1.0)
    #|@ui_widgets.divider(thickness=2.0)
    #|@ui_widgets.divider(thickness=4.0)
  let horiz_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "水平分割线与粗细", "Horizontal Thickness Variants",
    ),
    description=ci_pick(
      zh, "默认铺满容器宽度的水平分割线，支持自定义线条粗细（thickness >= 1.0）并跟随主题边框令牌。",
      "Full-width horizontal separator with configurable thickness (>= 1.0) synced to theme border tokens.",
    ),
    code=horiz_code,
    test_id="demo-divider-horizontal",
    fn() {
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
      ])
    },
  )

  let vert_code =
    #|@ui_dsl.row(height=@ui_protocol.Size::Px(32.0), gap=12.0, align=@ui_protocol.Align::Stretch, children=[
    #|  @ui_dsl.text("Docs"),
    #|  @ui_widgets.divider(vertical=true, thickness=1.0),
    #|  @ui_dsl.text("Components"),
    #|  @ui_widgets.divider(vertical=true, thickness=2.0),
    #|  @ui_dsl.text("Labs"),
    #|])
  let vert_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "垂直分割线与带标题分隔", "Vertical & Labeled Dividers",
    ),
    description=ci_pick(
      zh, "设置 vertical=true 用于工具栏与面包屑项分隔，亦可将两段水平 divider 置于文案两侧实现居中标题分割线。",
      "Set vertical=true for inline toolbar dividers, or flank a label with flex-growing dividers for centered section headings.",
    ),
    code=vert_code,
    test_id="demo-divider-vertical",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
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
        @ui_dsl.row(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.gap(10.0),
            @ui_dsl.align(@ui_protocol.Align::Center),
          ]),
          children=[
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.flex_grow(1.0),
                @ui_dsl.shrinkable(),
              ]),
              children=[@ui_widgets.divider(thickness=1.0)],
            ),
            ci_text(
              ci_pick(zh, "分组标题", "Section Label"),
              size=12.0,
              weight=@ui_protocol.FontWeight::Medium,
              tone=CiTone::Muted,
            ),
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.flex_grow(1.0),
                @ui_dsl.shrinkable(),
              ]),
              children=[@ui_widgets.divider(thickness=1.0)],
            ),
          ],
        ),
      ])
    },
  )

  let dashed_title_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "虚线与内嵌标题对齐", "Dashed & Embedded Title Placement",
    ),
    description=ci_pick(
      zh, "支持真实虚线段渲染 dashed=true，以及内置 title 左/中/右三向对齐。",
      "True dashed segment rendering via dashed=true plus built-in title placement (Left / Center / Right).",
    ),
    code=(
      #|@ui_widgets.divider(dashed=true)
      #|@ui_widgets.divider(title="Left", title_placement=Left)
      #|@ui_widgets.divider(title="Center Dashed", title_placement=Center, dashed=true)
      #|@ui_widgets.divider(title="Right", title_placement=Right)
    ),
    test_id="demo-divider-dashed-title",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.divider(dashed=true, test_id="divider-demo-dashed"),
        @ui_widgets.divider(
          title=ci_pick(zh, "左对齐标题", "Left Title"),
          title_placement=@ui_widgets.DividerTitlePlacement::Left,
        ),
        @ui_widgets.divider(
          title=ci_pick(zh, "居中虚线标题", "Center Dashed"),
          title_placement=@ui_widgets.DividerTitlePlacement::Center,
          dashed=true,
        ),
        @ui_widgets.divider(
          title=ci_pick(zh, "右对齐标题", "Right Title"),
          title_placement=@ui_widgets.DividerTitlePlacement::Right,
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="divider API", [
    (
      "vertical / dashed",
      "Bool / Bool",
      "false / false",
      ci_pick(
        zh, "垂直方向与真实虚线段模式", "Vertical axis and true dashed segment rendering",
      ),
    ),
    (
      "title / title_placement",
      "String? / DividerTitlePlacement",
      "None / Center",
      ci_pick(
        zh, "内嵌标题与 Left / Center / Right 对齐", "Embedded label & alignment",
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
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "分割线 Divider", "Divider"),
        subtitle=ci_pick(
          zh, "用于区隔内容段落与工具栏分组的主题自适应实线/虚线与带标题分割线。",
          "Theme-adaptive solid, dashed, vertical, and titled separators for sections and toolbars.",
        ),
        badge="ui_widgets",
        test_id="page-header-divider",
      ),
      @chrome.demo_grid([horiz_card, vert_card, dashed_title_card]),
      api,
    ],
    test_id="page-comp-divider",
  )

  let toc : Array[(String, String)] = [
    ("horizontal", ci_pick(zh, "水平分割线", "Horizontal Dividers")),
    ("vertical", ci_pick(zh, "垂直与带标题分隔", "Vertical & Labeled")),
    (
      "dashed",
      ci_pick(
        zh, "虚线与内嵌标题对齐", "Dashed & Embedded Title Placement",
      ),
    ),
    ("api", "API"),
  ]
  (page, toc)
}
