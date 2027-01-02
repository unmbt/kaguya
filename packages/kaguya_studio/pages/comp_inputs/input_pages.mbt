///|
/// Return true when `s` is empty or consists solely of ASCII digits `0..9`.
fn ci_only_digits(s : String) -> Bool {
  for ch in s {
    if ch < '0' || ch > '9' {
      return false
    }
  }
  true
}

///|
/// Return true when `s` has neither leading nor trailing ASCII whitespace.
fn ci_no_edge_whitespace(s : String) -> Bool {
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  if chars.is_empty() {
    return true
  }
  let first = chars[0]
  let last = chars[chars.length() - 1]
  first != ' ' && first != '\t' && last != ' ' && last != '\t'
}

///|
/// Format a numeric value as USD currency with comma thousands separators, e.g. `"$ 1,234.50"`.
fn ci_format_currency_usd(v : Double) -> String {
  let neg = v < 0.0
  let abs_v = if neg { -v } else { v }
  let total_cents = (abs_v * 100.0 + 0.5).to_int64()
  let int_part = total_cents / 100L
  let frac_part = (total_cents % 100L).to_int()
  let int_str = int_part.to_string()
  let digits : Array[Char] = []
  for ch in int_str {
    digits.push(ch)
  }
  let sb = StringBuilder()
  if neg {
    sb.write_char('-')
  }
  sb.write_string("$ ")
  let len = digits.length()
  for i in 0..<len {
    if i > 0 && (len - i) % 3 == 0 {
      sb.write_char(',')
    }
    sb.write_char(digits[i])
  }
  sb.write_char('.')
  if frac_part < 10 {
    sb.write_char('0')
  }
  sb.write_string(frac_part.to_string())
  sb.to_string()
}

///|
/// Parse a USD currency string such as `"$ 1,234.50"` or `"980.25"` back into a `Double?`.
fn ci_parse_currency_usd(raw : String) -> Double? {
  let cleaned : Array[Char] = []
  for ch in raw {
    if ch != '$' && ch != ',' && ch != ' ' && ch != '\t' {
      cleaned.push(ch)
    }
  }
  if cleaned.is_empty() {
    return None
  }
  let mut idx = 0
  let mut neg = false
  if cleaned[0] == '-' {
    neg = true
    idx = 1
  } else if cleaned[0] == '+' {
    idx = 1
  }
  if idx >= cleaned.length() {
    return None
  }
  let mut int_part = 0.0
  let mut frac_part = 0.0
  let mut frac_scale = 0.1
  let mut seen_dot = false
  let mut has_digit = false
  while idx < cleaned.length() {
    let c = cleaned[idx]
    if c >= '0' && c <= '9' {
      has_digit = true
      let d = (c.to_int() - '0'.to_int()).to_double()
      if seen_dot {
        frac_part = frac_part + d * frac_scale
        frac_scale = frac_scale * 0.1
      } else {
        int_part = int_part * 10.0 + d
      }
    } else if c == '.' && !seen_dot {
      seen_dot = true
    } else {
      return None
    }
    idx = idx + 1
  }
  if !has_digit {
    return None
  }
  let res = int_part + frac_part
  let signed = if neg { -res } else { res }
  Some(if signed == 0.0 { 0.0 } else { signed })
}

///|
/// Return true when `v` is a strictly positive even integer.
fn ci_is_positive_even(v : Double) -> Bool {
  let iv = v.to_int()
  v > 0.0 && v == iv.to_double() && iv % 2 == 0
}

///|
/// Prepend a compact event entry to a rolling event trace signal (capped at 6 entries).
fn ci_push_event_trace(
  log : @ui_reactive.Signal[Array[String]],
  entry : String,
) -> Unit {
  log.update(fn(arr) {
    let next : Array[String] = [entry]
    let limit = if arr.length() < 5 { arr.length() } else { 5 }
    for i in 0..<limit {
      next.push(arr[i])
    }
    next
  })
}

///|
/// Dedicated showcase page for `@ui_widgets.text_input`, `input_pair`, `input_group`, and `input_group_label`.
fn render_input_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()

  // 1. Basic
  let basic_val = @ui_reactive.use_signal("Kaguya Studio")

  // 2. Sizes
  let size_sm = @ui_reactive.use_signal("")
  let size_md = @ui_reactive.use_signal("")
  let size_lg = @ui_reactive.use_signal("")

  // 3. Round
  let round_sm = @ui_reactive.use_signal("")
  let round_md = @ui_reactive.use_signal("")
  let round_lg = @ui_reactive.use_signal("")

  // 4. Clearable
  let clear_val = @ui_reactive.use_signal(
    ci_pick(
      zh, "点击右侧 × 按钮一键清空", "Click the × button to clear",
    ),
  )
  let clear_count : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)

  // 5. Password
  let pwd_click_val = @ui_reactive.use_signal("moonbit-2026")
  let pwd_hold_val = @ui_reactive.use_signal("kaguya-120hz")

  // 6. Prefix & Suffix
  let search_val = @ui_reactive.use_signal("")
  let price_val = @ui_reactive.use_signal("1280")
  let rmb_val = @ui_reactive.use_signal("99.5")

  // 7. Status
  let warn_val = @ui_reactive.use_signal(
    ci_pick(zh, "警告状态校验提示", "Warning validation state"),
  )
  let err_val = @ui_reactive.use_signal(
    ci_pick(zh, "错误状态校验提示", "Error validation state"),
  )

  // 8. Disabled / ReadOnly / Loading
  let disabled_val = @ui_reactive.use_signal(
    ci_pick(
      zh, "禁用态输入框 (disabled=true)", "Disabled input (disabled=true)",
    ),
  )
  let readonly_val = @ui_reactive.use_signal("unmbt/kaguya@0.1.0 (read-only)")
  let loading_val = @ui_reactive.use_signal(
    ci_pick(zh, "正在远程校验用户名...", "Checking availability..."),
  )
  let loading_on = @ui_reactive.use_signal(true)

  // 9. Count & MaxLength
  let count_free_val = @ui_reactive.use_signal("Kaguya 辉夜 UI")
  let count_limit_val = @ui_reactive.use_signal("最多 20 个字符 ✨")

  // 10. allow_input
  let digits_val = @ui_reactive.use_signal("2026")
  let trim_val = @ui_reactive.use_signal("kaguya_dev")

  // 11. input_pair
  let pair_start = @ui_reactive.use_signal("100")
  let pair_end = @ui_reactive.use_signal("500")
  let pair_round_start = @ui_reactive.use_signal("2026-01")
  let pair_round_end = @ui_reactive.use_signal("2026-12")

  // 12. input_group
  let group_domain = @ui_reactive.use_signal("kaguya")
  let group_amount = @ui_reactive.use_signal("2500")

  // 13. Events
  let evt_val = @ui_reactive.use_signal("Hello Kaguya")
  let evt_log : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
    ci_pick(
      zh, "等待事件：聚焦、输入、清空或按 Enter 提交", "Waiting: focus, type, clear, or press Enter",
    ),
  ])

  // 1. Basic Card
  let basic_code =
    #|let name = @ui_reactive.use_signal("Kaguya Studio")
    #|@ui_widgets.text_input(
    #|  name,
    #|  placeholder="Type and press Enter...",
    #|  width=@ui_protocol.Size::Fill,
    #|  on_submit=fn(v) { ctx.message("Submitted: \{v}") },
    #|)
  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "基础用法", "Basic"),
    description=ci_pick(
      zh, "单行受控输入，支持点击文本空白末尾精准落标、鼠标拖拽选区、悬停高亮、聚焦柔光边框与 Enter 提交。",
      "Controlled single-line input with click-end-of-text caret placement, drag selection, hover/focus glow, and Enter submit.",
    ),
    code=basic_code,
    test_id="demo-text-input-basic",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.text_input(
          basic_val,
          placeholder=ci_pick(
            zh, "输入文本或点击空白处落标，按 Enter 提交...", "Type or click trailing space to position caret, Enter to submit...",
          ),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-basic",
          on_submit=fn(submitted) {
            ctx.message(
              ci_pick(
                ctx.is_zh_peek(),
                "已提交：\{submitted}",
                "Submitted: \{submitted}",
              ),
              variant=@ui_widgets.ToastVariant::Success,
            )
          },
        ),
        ci_wrap_row(
          [
            ci_readout_chip(
              fn() {
                let s = basic_val.get()
                if ctx.is_zh() {
                  "当前值：\"\{s}\""
                } else {
                  "Value: \"\{s}\""
                }
              },
              test_id="ti-demo-basic-len",
            ),
            @ui_widgets.button(
              ci_pick(zh, "清空", "Clear"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="ti-demo-basic-clear",
              on_click=fn() { basic_val.set("") },
            ),
            @ui_widgets.button(
              ci_pick(zh, "恢复", "Restore"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="ti-demo-basic-restore",
              on_click=fn() { basic_val.set("Kaguya Studio") },
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  // 2. Size Card
  let size_code =
    #|@ui_widgets.text_input(s1, size=@ui_widgets.InputSize::Small, placeholder="Small (28px)", width=@ui_protocol.Size::Fill)
    #|@ui_widgets.text_input(s2, size=@ui_widgets.InputSize::Medium, placeholder="Medium (34px)", width=@ui_protocol.Size::Fill)
    #|@ui_widgets.text_input(s3, size=@ui_widgets.InputSize::Large, placeholder="Large (40px)", width=@ui_protocol.Size::Fill)
  let size_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "尺寸", "Size"),
    description=ci_pick(
      zh, "提供 Small (28px)、Medium (34px，默认) 与 Large (40px) 三档 Naive UI 标准高度与字号。",
      "Three Naive UI standard heights and font scales: Small (28px), Medium (34px, default), and Large (40px).",
    ),
    code=size_code,
    test_id="demo-text-input-size",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.text_input(
          size_sm,
          size=@ui_widgets.InputSize::Small,
          placeholder=ci_pick(zh, "小尺寸 Small (28px)", "Small (28px)"),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-size-sm",
        ),
        @ui_widgets.text_input(
          size_md,
          size=@ui_widgets.InputSize::Medium,
          placeholder=ci_pick(zh, "中尺寸 Medium (34px)", "Medium (34px)"),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-size-md",
        ),
        @ui_widgets.text_input(
          size_lg,
          size=@ui_widgets.InputSize::Large,
          placeholder=ci_pick(zh, "大尺寸 Large (40px)", "Large (40px)"),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-size-lg",
        ),
      ])
    },
  )

  // 3. Round Card
  let round_code =
    #|@ui_widgets.text_input(r1, size=@ui_widgets.InputSize::Small, round=true, width=@ui_protocol.Size::Fill)
    #|@ui_widgets.text_input(r2, size=@ui_widgets.InputSize::Medium, round=true, width=@ui_protocol.Size::Fill)
    #|@ui_widgets.text_input(r3, size=@ui_widgets.InputSize::Large, round=true, width=@ui_protocol.Size::Fill)
  let round_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "圆角", "Round"),
    description=ci_pick(
      zh, "开启 round=true 渲染全圆角胶囊样式，与 Small / Medium / Large 三档尺寸无缝搭配。",
      "Enable round=true for full-pill inputs across Small, Medium, and Large sizes.",
    ),
    code=round_code,
    test_id="demo-text-input-round",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.text_input(
          round_sm,
          size=@ui_widgets.InputSize::Small,
          round=true,
          placeholder=ci_pick(zh, "圆角小尺寸", "Small round"),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-round-sm",
        ),
        @ui_widgets.text_input(
          round_md,
          size=@ui_widgets.InputSize::Medium,
          round=true,
          placeholder=ci_pick(zh, "圆角中尺寸", "Medium round"),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-round-md",
        ),
        @ui_widgets.text_input(
          round_lg,
          size=@ui_widgets.InputSize::Large,
          round=true,
          placeholder=ci_pick(zh, "圆角大尺寸", "Large round"),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-round-lg",
        ),
      ])
    },
  )

  // 4. Clearable Card
  let clearable_code =
    #|@ui_widgets.text_input(
    #|  val,
    #|  clearable=true,
    #|  width=@ui_protocol.Size::Fill,
    #|  on_clear=fn() { ctx.message("Cleared!") },
    #|)
  let clearable_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "可清除", "Clearable"),
    description=ci_pick(
      zh, "设置 clearable=true 后，悬停或聚焦非空输入框即显示右侧 × 清除按钮，点击立刻清空并触发 on_clear。",
      "With clearable=true, hovering or focusing a non-empty input shows an inline × button that clears instantly and fires on_clear.",
    ),
    code=clearable_code,
    test_id="demo-text-input-clearable",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.text_input(
          clear_val,
          clearable=true,
          placeholder=ci_pick(
            zh, "输入内容后悬停查看 × 清除按钮", "Type and hover to see × clear button",
          ),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-clearable",
          on_clear=fn() {
            clear_count.update(fn(c) { c + 1 })
            ctx.message(
              ci_pick(
                ctx.is_zh_peek(),
                "已通过 × 按钮清空内容",
                "Cleared via × button",
              ),
              variant=@ui_widgets.ToastVariant::Info,
            )
          },
        ),
        ci_wrap_row(
          [
            ci_readout_chip(
              fn() {
                let c = clear_count.get()
                if ctx.is_zh() {
                  "触发 on_clear：\{c} 次"
                } else {
                  "on_clear count: \{c}"
                }
              },
              test_id="ti-demo-clear-count",
            ),
            @ui_widgets.button(
              ci_pick(zh, "填充示例", "Fill Sample"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="ti-demo-clear-fill",
              on_click=fn() {
                clear_val.set(
                  ci_pick(
                    ctx.is_zh_peek(),
                    "点击右侧 × 按钮一键清空",
                    "Click the × button to clear",
                  ),
                )
              },
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  // 5. Password Card
  let password_code =
    #|// Click eye icon to toggle visibility
    #|@ui_widgets.text_input(pwd1, secret=true, show_password_on=@ui_widgets.PasswordToggleMode::Click)
    #|// Press and hold eye icon to reveal password
    #|@ui_widgets.text_input(pwd2, secret=true, show_password_on=@ui_widgets.PasswordToggleMode::Mousedown)
  let password_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "密码框", "Password"),
    description=ci_pick(
      zh, "支持 Click（点击切换显隐）与 Mousedown（按住眼睛图标临时查看）两种密码揭示交互，并在无障碍树中自动脱敏。",
      "Supports both Click (toggle visibility) and Mousedown (press-and-hold eye icon to reveal) while keeping accessibility values redacted.",
    ),
    code=password_code,
    test_id="demo-text-input-password",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_text(
          ci_pick(
            zh, "点击切换显隐 (PasswordToggleMode::Click)", "Click to toggle (PasswordToggleMode::Click)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.text_input(
          pwd_click_val,
          secret=true,
          show_password_on=@ui_widgets.PasswordToggleMode::Click,
          placeholder=ci_pick(zh, "请输入密码...", "Enter password..."),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-pwd-click",
        ),
        ci_text(
          ci_pick(
            zh, "按住临时显示 (PasswordToggleMode::Mousedown)", "Hold eye icon to reveal (PasswordToggleMode::Mousedown)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.text_input(
          pwd_hold_val,
          secret=true,
          show_password_on=@ui_widgets.PasswordToggleMode::Mousedown,
          placeholder=ci_pick(
            zh, "按住右侧眼睛图标查看明文...", "Hold eye icon to peek password...",
          ),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-pwd-hold",
        ),
        ci_readout_chip(
          fn() {
            let n1 = pwd_click_val.get().length()
            let n2 = pwd_hold_val.get().length()
            if ctx.is_zh() {
              "安全脱敏中 · 长度：\{n1} / \{n2}"
            } else {
              "Redacted · Lengths: \{n1} / \{n2}"
            }
          },
          test_id="ti-demo-pwd-readout",
        ),
      ])
    },
  )

  // 6. Prefix & Suffix Card
  let search_svg = "<svg viewBox=\"0 0 24 24\"><circle cx=\"11\" cy=\"11\" r=\"7\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\"/><path d=\"M20 20l-3.5-3.5\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"2\" stroke-linecap=\"round\"/></svg>"
  let affix_code =
    #|@ui_widgets.text_input(
    #|  search,
    #|  prefix=fn() { @ui_svg.svg_icon(search_svg, size=14.0, follow_theme=true) },
    #|  clearable=true,
    #|)
    #|@ui_widgets.text_input(
    #|  price,
    #|  prefix=fn() { @ui_dsl.text("￥") },
    #|  suffix=fn() { @ui_dsl.text(".00") },
    #|)
  let affix_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "前缀与后缀", "Prefix & Suffix"),
    description=ci_pick(
      zh, "通过 prefix 与 suffix 插槽在输入框内嵌矢量 SVG 图标、货币符号或单位文案。",
      "Embed vector SVG icons, currency symbols, or trailing unit labels inside the input box via prefix and suffix slots.",
    ),
    code=affix_code,
    test_id="demo-text-input-affix",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.text_input(
          search_val,
          placeholder=ci_pick(
            zh, "搜索组件或文档...", "Search components...",
          ),
          clearable=true,
          prefix=fn() {
            @ui_svg.svg_icon(search_svg, size=14.0, color_fn=fn(t) {
              t.text_muted
            })
          },
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-prefix-search",
        ),
        @ui_widgets.text_input(
          price_val,
          placeholder="0",
          prefix=fn() {
            ci_text(
              "￥",
              size=13.0,
              weight=@ui_protocol.FontWeight::Medium,
              tone=CiTone::Secondary,
            )
          },
          suffix=fn() { ci_text(".00", size=12.5, tone=CiTone::Muted) },
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-prefix-currency",
        ),
        @ui_widgets.text_input(
          rmb_val,
          placeholder="0.00",
          clearable=true,
          suffix=fn() {
            ci_text(
              "RMB",
              size=12.0,
              weight=@ui_protocol.FontWeight::Medium,
              tone=CiTone::Muted,
            )
          },
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-suffix-rmb",
        ),
      ])
    },
  )

  // 7. Validation Status Card
  let status_code =
    #|@ui_widgets.text_input(w, status=@ui_widgets.InputStatus::Warning, width=@ui_protocol.Size::Fill)
    #|@ui_widgets.text_input(e, status=@ui_widgets.InputStatus::Error, width=@ui_protocol.Size::Fill)
  let status_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "验证状态", "Validation Status"),
    description=ci_pick(
      zh, "通过 status 设置 Warning 或 Error 语义边框与聚焦外发光，Error 状态自动附加 A11Y_STATE_INVALID。",
      "Style Warning or Error borders and focus rings via status; Error automatically sets A11Y_STATE_INVALID.",
    ),
    code=status_code,
    test_id="demo-text-input-status",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.text_input(
          warn_val,
          status=@ui_widgets.InputStatus::Warning,
          clearable=true,
          placeholder=ci_pick(zh, "警告状态", "Warning"),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-status-warning",
        ),
        @ui_widgets.text_input(
          err_val,
          status=@ui_widgets.InputStatus::Error,
          clearable=true,
          placeholder=ci_pick(zh, "错误状态", "Error"),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-status-error",
        ),
      ])
    },
  )

  // 8. Disabled / ReadOnly / Loading Card
  let state_code =
    #|@ui_widgets.text_input(val, loading=true, width=@ui_protocol.Size::Fill)
    #|@ui_widgets.text_input(ro, read_only=true, width=@ui_protocol.Size::Fill)
    #|@ui_widgets.text_input(dis, disabled=true, width=@ui_protocol.Size::Fill)
  let state_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "禁用、只读与加载态", "Disabled, Read-Only & Loading",
    ),
    description=ci_pick(
      zh, "展示 disabled（禁用不可聚焦）、read_only（可选中复制但禁止编辑）与可实时切换的 loading 旋转加载态。",
      "Showcases disabled (non-editable), read_only (selectable but locked), and an interactively toggleable loading spinner state.",
    ),
    code=state_code,
    test_id="demo-text-input-states",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.switch_toggle(
          loading_on,
          label=ci_pick(
            zh, "开启加载态 (loading)", "Toggle loading spinner",
          ),
          test_id="ti-demo-loading-switch",
        ),
        @ui_widgets.text_input(
          loading_val,
          loading_signal=loading_on,
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-loading-on",
        ),
        @ui_widgets.text_input(
          readonly_val,
          read_only=true,
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-readonly",
        ),
        @ui_widgets.text_input(
          disabled_val,
          disabled=true,
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-disabled",
        ),
      ])
    },
  )

  // 9. Count & MaxLength Card
  let count_code =
    #|@ui_widgets.text_input(free_val, show_count=true, width=@ui_protocol.Size::Fill)
    #|@ui_widgets.text_input(cap_val, max_length=20, show_count=true, width=@ui_protocol.Size::Fill)
  let count_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "字数限制与计数", "Count & MaxLength"),
    description=ci_pick(
      zh, "按 Unicode 码点安全计数（完美支持中文与 Emoji）：支持纯计数展示或配合 max_length=20 严格限制长度。",
      "Unicode codepoint-safe counting (handles CJK & emoji accurately) for either unlimited live counts or a strict max_length=20 cap.",
    ),
    code=count_code,
    test_id="demo-text-input-count",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.text_input(
          count_free_val,
          show_count=true,
          clearable=true,
          placeholder=ci_pick(
            zh, "仅展示实时字数计数...", "Live character count...",
          ),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-count-free",
        ),
        @ui_widgets.text_input(
          count_limit_val,
          max_length=20,
          show_count=true,
          clearable=true,
          placeholder=ci_pick(
            zh, "最多输入 20 个字符...", "Up to 20 characters...",
          ),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-count-limit",
        ),
      ])
    },
  )

  // 10. allow_input Card
  let allow_code =
    #|@ui_widgets.text_input(digits, allow_input=ci_only_digits, placeholder="Digits 0-9 only")
    #|@ui_widgets.text_input(trimmed, allow_input=ci_no_edge_whitespace, placeholder="No leading/trailing spaces")
  let allow_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "自定义输入限制 (allow_input)", "Custom Filter (allow_input)",
    ),
    description=ci_pick(
      zh, "传入 allow_input 谓词实时拦截非法候选文本：支持仅允许纯数字 0-9 或禁止首尾空格。",
      "Pass an allow_input predicate to reject invalid candidate text on the fly: digits-only (0-9) or no leading/trailing spaces.",
    ),
    code=allow_code,
    test_id="demo-text-input-allow",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_text(
          ci_pick(zh, "仅允许数字 (0-9)", "Digits only (0-9)"),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.text_input(
          digits_val,
          allow_input=ci_only_digits,
          clearable=true,
          placeholder=ci_pick(
            zh, "只能输入数字...", "Only digits allowed...",
          ),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-allow-digits",
        ),
        ci_text(
          ci_pick(zh, "禁止首尾空格", "No leading or trailing whitespace"),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.text_input(
          trim_val,
          allow_input=ci_no_edge_whitespace,
          clearable=true,
          placeholder=ci_pick(
            zh, "首尾不可输入空格...", "Cannot start or end with spaces...",
          ),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-allow-trim",
        ),
      ])
    },
  )

  // 11. input_pair Card
  let pair_code =
    #|@ui_widgets.input_pair(
    #|  start,
    #|  end,
    #|  start_placeholder="起始值",
    #|  end_placeholder="结束值",
    #|  clearable=true,
    #|  round=true,
    #|  width=@ui_protocol.Size::Fill,
    #|)
  let pair_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "成对输入 (input_pair)", "Pair Input (input_pair)"),
    description=ci_pick(
      zh, "在单个统一边框容器内呈现起止双输入框，支持统一聚焦发光、共享清空按钮与圆角样式。",
      "Dual range inputs inside one unified bordered shell with shared focus glow, shared clear button, and round pill styling.",
    ),
    code=pair_code,
    test_id="demo-text-input-pair",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.input_pair(
          pair_start,
          pair_end,
          start_placeholder=ci_pick(zh, "起始值", "From"),
          end_placeholder=ci_pick(zh, "结束值", "To"),
          clearable=true,
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-pair-default",
        ),
        @ui_widgets.input_pair(
          pair_round_start,
          pair_round_end,
          start_placeholder=ci_pick(zh, "开始月份", "Start"),
          end_placeholder=ci_pick(zh, "结束月份", "End"),
          separator="→",
          round=true,
          clearable=true,
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-pair-round",
        ),
        ci_readout_chip(
          fn() {
            "[\{pair_start.get()} – \{pair_end.get()}] · [\{pair_round_start.get()} → \{pair_round_end.get()}]"
          },
          test_id="ti-demo-pair-readout",
        ),
      ])
    },
  )

  // 12. input_group Card
  let group_code =
    #|@ui_widgets.input_group(
    #|  [
    #|    @ui_widgets.input_group_label("https://"),
    #|    @ui_widgets.text_input(domain, width=@ui_protocol.Size::Fill),
    #|    @ui_widgets.input_group_label(".com"),
    #|    @ui_widgets.button("搜索", variant=@ui_widgets.ButtonVariant::Primary, on_click=fn() { ... }),
    #|  ],
    #|  width=@ui_protocol.Size::Fill,
    #|)
  let group_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "输入框组 (input_group)", "Input Group"),
    description=ci_pick(
      zh, "使用 input_group 与 input_group_label 无缝拼接前后置标签、输入框与操作按钮，自动折叠相邻边框。",
      "Seamlessly join addon labels, text inputs, and action buttons via input_group + input_group_label with collapsed shared seams.",
    ),
    code=group_code,
    test_id="demo-text-input-group",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.input_group(
          [
            @ui_widgets.input_group_label("https://"),
            @ui_widgets.text_input(
              group_domain,
              placeholder="kaguya",
              width=@ui_protocol.Size::Fill,
              test_id="ti-demo-group-domain",
            ),
            @ui_widgets.input_group_label(".com"),
            @ui_widgets.button(
              ci_pick(zh, "搜索", "Go"),
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="ti-demo-group-search",
              on_click=fn() {
                let d = group_domain.peek()
                ctx.message(
                  ci_pick(
                    ctx.is_zh_peek(),
                    "访问：https://\{d}.com",
                    "Open: https://\{d}.com",
                  ),
                  variant=@ui_widgets.ToastVariant::Success,
                )
              },
            ),
          ],
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-group-url",
        ),
        @ui_widgets.input_group(
          [
            @ui_widgets.input_group_label("￥"),
            @ui_widgets.text_input(
              group_amount,
              placeholder="0",
              allow_input=ci_only_digits,
              width=@ui_protocol.Size::Fill,
              test_id="ti-demo-group-amount",
            ),
            @ui_widgets.input_group_label("RMB"),
          ],
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-group-currency",
        ),
      ])
    },
  )

  // 13. Events Card
  let events_code =
    #|@ui_widgets.text_input(
    #|  val,
    #|  clearable=true,
    #|  on_focus=fn() { log("on_focus") },
    #|  on_blur=fn() { log("on_blur") },
    #|  on_input=fn(v) { log("on_input: \{v}") },
    #|  on_clear=fn() { log("on_clear") },
    #|  on_submit=fn(v) { log("on_submit: \{v}") },
    #|)
  let events_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "事件回调", "Events"),
    description=ci_pick(
      zh, "完整追踪 on_focus、on_blur、on_input、on_clear 与 on_submit 五类生命周期与编辑事件。",
      "Live trace of all five input callbacks: on_focus, on_blur, on_input, on_clear, and on_submit.",
    ),
    code=events_code,
    test_id="demo-text-input-events",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.text_input(
          evt_val,
          clearable=true,
          placeholder=ci_pick(
            zh, "聚焦、输入、清空或按 Enter 观察事件流...", "Focus, type, clear, or press Enter...",
          ),
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-events",
          on_focus=fn() { ci_push_event_trace(evt_log, "on_focus") },
          on_blur=fn() { ci_push_event_trace(evt_log, "on_blur") },
          on_input=fn(v) { ci_push_event_trace(evt_log, "on_input(\"\{v}\")") },
          on_clear=fn() { ci_push_event_trace(evt_log, "on_clear") },
          on_submit=fn(v) {
            ci_push_event_trace(evt_log, "on_submit(\"\{v}\")")
            ctx.message(
              "on_submit: \{v}",
              variant=@ui_widgets.ToastVariant::Success,
            )
          },
        ),
        @ui_dsl.column(
          style=@ui_dsl.Style::of([
            @ui_dsl.w_fill(),
            @ui_dsl.pad_xy(10.0, 8.0),
            @ui_dsl.gap(4.0),
            @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
            @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
            @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
          ]),
          test_id="ti-demo-events-log",
          children=[
            ci_text_dyn(
              fn() { ci_join_strings(evt_log.get(), "\n") },
              size=12.0,
              tone=CiTone::Secondary,
            ),
          ],
        ),
        ci_wrap_row(
          [
            @ui_widgets.button(
              ci_pick(zh, "清空日志", "Clear Trace"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="ti-demo-events-clear",
              on_click=fn() { evt_log.set([]) },
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  let api = @chrome.api_table(
    ctx,
    title="text_input, input_pair & input_group API",
    [
      (
        "value",
        "Signal[String]",
        "-",
        ci_pick(
          zh, "受控文本内容信号", "Controlled text content signal",
        ),
      ),
      (
        "placeholder / width",
        "String / Size",
        "\"\" / Px(240.0)",
        ci_pick(
          zh, "空值占位提示与宽度约束", "Placeholder text and width constraint",
        ),
      ),
      (
        "size / round / status",
        "InputSize / Bool / InputStatus",
        "Medium / false / Default",
        ci_pick(
          zh, "三档尺寸 (Small|Medium|Large)、胶囊圆角与状态 (Default|Warning|Error)",
          "Size preset (Small|Medium|Large), pill round mode, and validation status",
        ),
      ),
      (
        "clearable / loading",
        "Bool / Bool",
        "false / false",
        ci_pick(
          zh, "悬停/聚焦一键清除 × 按钮与尾部加载旋转指示器",
          "Inline × clear button on hover/focus and trailing loading spinner",
        ),
      ),
      (
        "secret / show_password_on",
        "Bool / PasswordToggleMode?",
        "false / None",
        ci_pick(
          zh, "密码脱敏掩码及明文揭示模式：Click（点击切换）| Mousedown（按住显示）",
          "Password masking plus reveal trigger: Click (toggle) or Mousedown (hold)",
        ),
      ),
      (
        "prefix / suffix",
        "(() -> Node)?",
        "None",
        ci_pick(
          zh, "输入框内部前置与后置自定义插槽（图标、货币符号、单位）",
          "Leading and trailing inline addon slots inside the input box",
        ),
      ),
      (
        "max_length / show_count",
        "Int32? / Bool",
        "None / false",
        ci_pick(
          zh, "按 Unicode 码点钳位最大字数并显示实时字数统计",
          "Unicode codepoint max length clamp and live character counter",
        ),
      ),
      (
        "allow_input",
        "((String) -> Bool)?",
        "None",
        ci_pick(
          zh, "自定义输入过滤谓词，返回 false 时拦截该次输入",
          "Custom candidate predicate; returning false blocks the edit",
        ),
      ),
      (
        "disabled / read_only",
        "Bool / Bool",
        "false / false",
        ci_pick(
          zh, "禁用态（不可聚焦）或只读态（可复制但不可编辑）",
          "Disabled (non-interactive) or read-only (selectable but locked)",
        ),
      ),
      (
        "on_input / on_focus / on_blur / on_clear / on_submit",
        "Callbacks",
        "no-op",
        ci_pick(
          zh, "文本输入、聚焦、失焦、清空与 Enter 提交事件回调",
          "Lifecycle and edit callbacks for input, focus, blur, clear, and submit",
        ),
      ),
      (
        "input_pair",
        "(Signal[String], Signal[String], start_placeholder?, end_placeholder?, separator?, size?, round?, clearable?, status?, disabled?, width?)",
        "separator=\"–\"",
        ci_pick(
          zh, "成对范围输入框，统一边框聚焦发光与共享清除按钮",
          "Dual range inputs in one bordered shell with shared focus ring and clear button",
        ),
      ),
      (
        "input_group / input_group_label",
        "(Array[Node], width?) / (String, size?)",
        "Auto / Medium",
        ci_pick(
          zh, "输入框组合容器与无缝贴合的前后置静态标签", "Seamless input group container and flush static addon label",
        ),
      ),
    ],
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "文本输入 Input", "Input"),
        subtitle=ci_pick(
          zh, "完整 Naive UI 风格单行文本输入体系：尺寸、圆角、可清除、点击/按住密码框、前后缀、验证状态、加载态、字数限制、自定义过滤、成对输入与输入框组。",
          "Complete Naive UI-grade text input suite: sizes, round pill, clearable, Click/Mousedown password reveal, prefix/suffix, statuses, loading, count/max_length, allow_input, input_pair, and input_group.",
        ),
        badge="ui_widgets",
        test_id="page-header-input",
      ),
      @chrome.demo_grid([
        basic_card, size_card, round_card, clearable_card, password_card, affix_card,
        status_card, state_card, count_card, allow_card, pair_card, group_card, events_card,
      ]),
      api,
    ],
    test_id="page-comp-input",
  )

  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "基础用法", "Basic")),
    ("size", ci_pick(zh, "尺寸", "Size")),
    ("round", ci_pick(zh, "圆角", "Round")),
    ("clearable", ci_pick(zh, "可清除", "Clearable")),
    ("password", ci_pick(zh, "密码框", "Password")),
    ("affix", ci_pick(zh, "前缀与后缀", "Prefix & Suffix")),
    ("status", ci_pick(zh, "验证状态", "Status")),
    ("states", ci_pick(zh, "禁用/只读/加载", "States & Loading")),
    ("count", ci_pick(zh, "字数限制", "Count & MaxLength")),
    ("allow", ci_pick(zh, "自定义输入限制", "allow_input")),
    ("pair", ci_pick(zh, "成对输入", "input_pair")),
    ("group", ci_pick(zh, "输入框组", "input_group")),
    ("events", ci_pick(zh, "事件回调", "Events")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.textarea` & `@ui_widgets.text_area`.
fn render_textarea_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let autosize_val = @ui_reactive.use_signal(
    "Kaguya textarea autosizes between 2 and 6 rows.\nTry typing extra lines or press Ctrl+Enter to submit!",
  )
  let area_val = @ui_reactive.use_signal(
    "Line 1: Declarative MoonBit GUI\nLine 2: Press Ctrl+Z / Ctrl+Y to undo/redo\nLine 3: 120Hz render-thread motion",
  )
  let ro_val = @ui_reactive.use_signal(
    "Read-only release changelog:\n- Pure Native AOT release build\n- Zero V8 overhead in production",
  )
  let dis_val = @ui_reactive.use_signal("Disabled multiline textarea content")

  let autosize_code =
    #|let bio = @ui_reactive.use_signal("Grows automatically...")
    #|@ui_widgets.textarea(
    #|  bio,
    #|  placeholder="Type up to 160 characters...",
    #|  autosize=true,
    #|  min_rows=2,
    #|  max_rows=6,
    #|  max_length=160,
    #|  show_count=true,
    #|  width=@ui_protocol.Size::Fill,
    #|  on_submit=fn(v) { ctx.message("Submitted \{v.length()} chars") },
    #|)
  let autosize_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "自适应高度与字符计数 (autosize + show_count)", "Autosize & Character Counter",
    ),
    description=ci_pick(
      zh, "Naive UI 风格多行文本域：按行数在 min_rows..max_rows 间自动伸缩高度，强制钳位 max_length=160 并在右下角显示实时字符数，支持 Ctrl+Enter 提交。",
      "Naive UI-style multiline textarea that auto-grows between min_rows and max_rows, enforces max_length=160 with a live bottom-right counter, and submits via Ctrl+Enter.",
    ),
    code=autosize_code,
    test_id="demo-textarea-autosize",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.textarea(
          autosize_val,
          placeholder=ci_pick(
            zh, "输入多行内容（最多 160 字，Ctrl+Enter 提交）...",
            "Write multiline text (max 160 chars, Ctrl+Enter to submit)...",
          ),
          autosize=true,
          min_rows=2,
          max_rows=6,
          max_length=160,
          show_count=true,
          width=@ui_protocol.Size::Fill,
          test_id="ta-demo-autosize",
          on_submit=fn(v) {
            ctx.message(
              ci_pick(
                ctx.is_zh_peek(),
                "已提交文本域（\{v.length()} 字符）",
                "Textarea submitted (\{v.length()} chars)",
              ),
              variant=@ui_widgets.ToastVariant::Success,
            )
          },
        ),
        ci_wrap_row(
          [
            @ui_widgets.button(
              ci_pick(zh, "追加一行", "Add Line"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="ta-demo-autosize-add",
              on_click=fn() {
                autosize_val.update(fn(s) {
                  let candidate = "\{s}\nLine \{ci_count_lines(s) + 1}: Autosize growth"
                  if candidate.length() <= 160 {
                    candidate
                  } else {
                    s
                  }
                })
              },
            ),
            @ui_widgets.button(
              ci_pick(zh, "清空", "Clear"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="ta-demo-autosize-clear",
              on_click=fn() { autosize_val.set("") },
            ),
            @ui_widgets.button(
              ci_pick(zh, "重置", "Reset"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="ta-demo-autosize-reset",
              on_click=fn() {
                autosize_val.set(
                  "Kaguya textarea autosizes between 2 and 6 rows.\nTry typing extra lines or press Ctrl+Enter to submit!",
                )
              },
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  let fixed_code =
    #|let notes = @ui_reactive.use_signal("Line 1\nLine 2")
    #|@ui_widgets.text_area(
    #|  notes,
    #|  placeholder="Write multiline notes...",
    #|  width=@ui_protocol.Size::Fill,
    #|  height=@ui_protocol.Size::Px(124.0),
    #|  test_id="demo-text-area",
    #|)
  let fixed_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "固定高度编辑器与撤销栈", "Fixed-Height Editor & Undo Stack",
    ),
    description=ci_pick(
      zh, "内建 TextEditState Ctrl+Z / Ctrl+Y 撤销重做栈与鼠标拖拽选区，实时统计行数与字符数。",
      "Built-in TextEditState Ctrl+Z / Ctrl+Y undo/redo stack and mouse-drag selection with live line and character counters.",
    ),
    code=fixed_code,
    test_id="demo-text-area",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.text_area(
          area_val,
          placeholder=ci_pick(
            zh, "支持多行输入、拖拽选区与 Ctrl+Z / Ctrl+Y 撤销重做...",
            "Enter multiline text (drag select, Ctrl+Z / Ctrl+Y undo/redo)...",
          ),
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(124.0),
          test_id="ta-demo-editor",
        ),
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
                let text = area_val.get()
                let lines = ci_count_lines(text)
                let chars = text.length()
                if ctx.is_zh() {
                  "\{lines} 行 · \{chars} 字符"
                } else {
                  "\{lines} lines · \{chars} chars"
                }
              },
              test_id="ta-demo-stats",
            ),
            @ui_dsl.row(gap=6.0, children=[
              @ui_widgets.button(
                ci_pick(zh, "追加一行", "Append Line"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="ta-demo-append",
                on_click=fn() {
                  area_val.update(fn(s) {
                    let next_n = ci_count_lines(s) + 1
                    "\{s}\nLine \{next_n}: Added interactively"
                  })
                },
              ),
              @ui_widgets.button(
                ci_pick(zh, "重置", "Reset"),
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="ta-demo-reset",
                on_click=fn() {
                  area_val.set(
                    "Line 1: Declarative MoonBit GUI\nLine 2: Press Ctrl+Z / Ctrl+Y to undo/redo\nLine 3: 120Hz render-thread motion",
                  )
                },
              ),
            ]),
          ],
        ),
      ])
    },
  )

  let states_code =
    #|@ui_widgets.textarea(ro_sig, read_only=true, min_rows=2, max_rows=4)
    #|@ui_widgets.textarea(dis_sig, disabled=true, min_rows=2, max_rows=4)
  let states_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "只读与禁用状态", "Read-Only & Disabled States"),
    description=ci_pick(
      zh, "read_only=true 支持选中复制但禁止编辑；disabled=true 降低透明度并禁止聚焦。",
      "read_only=true permits selection and copying while blocking edits; disabled=true dims and disables interaction.",
    ),
    code=states_code,
    test_id="demo-textarea-states",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_text(
          ci_pick(
            zh, "只读文本域 (read_only=true)", "Read-Only (read_only=true)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.textarea(
          ro_val,
          read_only=true,
          min_rows=2,
          max_rows=4,
          width=@ui_protocol.Size::Fill,
          test_id="ta-demo-readonly",
        ),
        ci_text(
          ci_pick(
            zh, "禁用文本域 (disabled=true)", "Disabled (disabled=true)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.textarea(
          dis_val,
          disabled=true,
          min_rows=2,
          max_rows=4,
          width=@ui_protocol.Size::Fill,
          test_id="ta-demo-disabled",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="textarea & text_area API", [
    (
      "value",
      "Signal[String]",
      "-",
      ci_pick(
        zh, "受控多行文本信号", "Controlled multiline text signal",
      ),
    ),
    (
      "placeholder",
      "String",
      "\"\"",
      ci_pick(zh, "空值占位提示", "Placeholder text shown when empty"),
    ),
    (
      "autosize / min_rows / max_rows",
      "Bool / Int32 / Int32",
      "true / 3 / 8",
      ci_pick(
        zh, "仅 textarea：按内容行数在上下界之间自动调整高度",
        "textarea only: auto-grow height between min_rows and max_rows",
      ),
    ),
    (
      "max_length / show_count",
      "Int32? / Bool",
      "None / false",
      ci_pick(
        zh, "仅 textarea：最大字符数钳位与右下角实时字符计数器",
        "textarea only: character limit enforcement and live bottom-right counter",
      ),
    ),
    (
      "disabled / read_only",
      "Bool",
      "false",
      ci_pick(
        zh, "禁用态或只读态控制", "Disable interaction or prevent modifications",
      ),
    ),
    (
      "width / font_size",
      "Size / Float",
      "Size::Fill / 14.0",
      ci_pick(zh, "控件宽度与字号", "Width constraint and font size"),
    ),
    (
      "on_change / on_submit",
      "(String) -> Unit",
      "fn(_) {}",
      ci_pick(
        zh, "文本变更及按下 Ctrl+Enter 时触发的回调", "Callbacks for content changes and Ctrl+Enter submit",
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
        title=ci_pick(zh, "文本域 Textarea", "Textarea"),
        subtitle=ci_pick(
          zh, "多行文本编辑控件，支持自适应行数伸缩、最大字符数统计、撤销重做栈以及只读/禁用状态。",
          "Multiline text editor supporting autosize row bounds, character counting, undo/redo history, and read-only/disabled states.",
        ),
        badge="ui_widgets",
        test_id="page-header-textarea",
      ),
      @chrome.demo_grid([autosize_card, fixed_card, states_card]),
      api,
    ],
    test_id="page-comp-textarea",
  )

  let toc : Array[(String, String)] = [
    ("autosize", ci_pick(zh, "自适应高度与计数", "Autosize & Counter")),
    ("editor", ci_pick(zh, "固定高度编辑器", "Fixed-Height Editor")),
    ("states", ci_pick(zh, "只读与禁用", "Read-Only & Disabled")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.number_input` (Naive UI `n-input-number` parity).
fn render_input_number_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()

  // 1. Basic
  let qty_val = @ui_reactive.use_signal(15.0)

  // 2. Sizes
  let sz_sm = @ui_reactive.use_signal(10.0)
  let sz_md = @ui_reactive.use_signal(20.0)
  let sz_lg = @ui_reactive.use_signal(30.0)

  // 3. Button Placement
  let place_right = @ui_reactive.use_signal(42.0)
  let place_both = @ui_reactive.use_signal(5.0)
  let place_none = @ui_reactive.use_signal(120.0)

  // 4. Step, Range & Precision
  let prec_val = @ui_reactive.use_signal(2.5)
  let step_val = @ui_reactive.use_signal(25.0)

  // 5. Clearable, Prefix & Suffix
  let clear_val = @ui_reactive.use_signal(128.0)
  let price_val = @ui_reactive.use_signal(399.5)
  let pct_val = @ui_reactive.use_signal(85.0)
  let ms_val = @ui_reactive.use_signal(16.0)

  // 6. Status, Loading, Disabled & ReadOnly
  let warn_val = @ui_reactive.use_signal(88.0)
  let err_val = @ui_reactive.use_signal(0.0)
  let load_val = @ui_reactive.use_signal(64.0)
  let load_on = @ui_reactive.use_signal(true)
  let dis_val = @ui_reactive.use_signal(404.0)
  let ro_val = @ui_reactive.use_signal(120.0)

  // 7. Validator (positive even integers only)
  let even_val = @ui_reactive.use_signal(4.0)

  // 8. Custom parse & format (USD currency with thousands separator)
  let usd_val = @ui_reactive.use_signal(1234.5)

  // 1. Basic Card
  let basic_code =
    #|let qty = @ui_reactive.use_signal(15.0)
    #|@ui_widgets.number_input(
    #|  qty,
    #|  min=0.0,
    #|  max=100.0,
    #|  step=1.0,
    #|  width=@ui_protocol.Size::Fill,
    #|)
  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "基础用法", "Basic"),
    description=ci_pick(
      zh, "Naive UI 风格右侧内联 −/+ 步进按钮，支持直接键入数字、方向键 ArrowUp/ArrowDown 增减与实时派生联动。",
      "Clean Naive UI right-side inline −/+ buttons with direct text editing, ArrowUp/ArrowDown stepping, and live reactive readout.",
    ),
    code=basic_code,
    test_id="demo-number-input",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.number_input(
          qty_val,
          min=0.0,
          max=100.0,
          step=1.0,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-stepper",
          on_change=fn(v) {
            ctx.message(
              ci_pick(
                ctx.is_zh_peek(),
                "当前数值：\{v}",
                "Updated value: \{v}",
              ),
              variant=@ui_widgets.ToastVariant::Info,
            )
          },
        ),
        ci_wrap_row(
          [
            ci_readout_chip(
              fn() {
                let v = qty_val.get()
                let doubled = v * 2.0
                if ctx.is_zh() {
                  "值：\{v} · 2x：\{doubled}"
                } else {
                  "Value: \{v} · 2x: \{doubled}"
                }
              },
              tone=CiTone::Accent,
              test_id="num-demo-doubled",
            ),
            @ui_widgets.button(
              "0",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="num-demo-min",
              on_click=fn() { qty_val.set(0.0) },
            ),
            @ui_widgets.button(
              "50",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="num-demo-mid",
              on_click=fn() { qty_val.set(50.0) },
            ),
            @ui_widgets.button(
              "100",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="num-demo-max",
              on_click=fn() { qty_val.set(100.0) },
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  // 2. Size Card
  let size_code =
    #|@ui_widgets.number_input(v1, size=@ui_widgets.NumberInputSize::Small, width=@ui_protocol.Size::Fill)
    #|@ui_widgets.number_input(v2, size=@ui_widgets.NumberInputSize::Medium, width=@ui_protocol.Size::Fill)
    #|@ui_widgets.number_input(v3, size=@ui_widgets.NumberInputSize::Large, width=@ui_protocol.Size::Fill)
  let size_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "尺寸", "Size"),
    description=ci_pick(
      zh, "提供 Small (28px)、Medium (34px) 与 Large (40px) 三档高度与步进按钮尺寸，与 text_input 严格对齐。",
      "Small (28px), Medium (34px), and Large (40px) sizes aligned identically with text_input.",
    ),
    code=size_code,
    test_id="demo-number-size",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.number_input(
          sz_sm,
          size=@ui_widgets.NumberInputSize::Small,
          placeholder="Small",
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-size-sm",
        ),
        @ui_widgets.number_input(
          sz_md,
          size=@ui_widgets.NumberInputSize::Medium,
          placeholder="Medium",
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-size-md",
        ),
        @ui_widgets.number_input(
          sz_lg,
          size=@ui_widgets.NumberInputSize::Large,
          placeholder="Large",
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-size-lg",
        ),
      ])
    },
  )

  // 3. Button Placement Card
  let placement_code =
    #|@ui_widgets.number_input(v1, button_placement=@ui_widgets.NumberInputButtonPlacement::Right)
    #|@ui_widgets.number_input(v2, button_placement=@ui_widgets.NumberInputButtonPlacement::Both)
    #|@ui_widgets.number_input(v3, show_button=false)
  let placement_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "按钮位置", "Button Placement"),
    description=ci_pick(
      zh, "支持默认右侧内联（Right）、左右对称居中（Both）以及隐藏按钮仅保留键盘上下键与直接输入（show_button=false）。",
      "Choose Right (default inline), Both (left − / right + with centered text), or show_button=false (keyboard ArrowUp/Down & typing only).",
    ),
    code=placement_code,
    test_id="demo-number-placement",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_text(
          ci_pick(zh, "右侧内联 (Right)", "Right placement (default)"),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.number_input(
          place_right,
          button_placement=@ui_widgets.NumberInputButtonPlacement::Right,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-place-right",
        ),
        ci_text(
          ci_pick(zh, "两侧对称 (Both)", "Both sides (left − / right +)"),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.number_input(
          place_both,
          min=0.0,
          max=99.0,
          button_placement=@ui_widgets.NumberInputButtonPlacement::Both,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-place-both",
        ),
        ci_text(
          ci_pick(
            zh, "隐藏按钮 (show_button=false，支持 ↑/↓)", "No buttons (show_button=false, ArrowUp/Down)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.number_input(
          place_none,
          show_button=false,
          step=10.0,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-place-none",
        ),
      ])
    },
  )

  // 4. Step, Range & Precision Card
  let range_code =
    #|@ui_widgets.number_input(scale, min=0.0, max=10.0, step=0.25, precision=2)
    #|@ui_widgets.number_input(progress, min=0.0, max=100.0, step=5.0)
  let range_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "步长、范围与精度", "Step, Range & Precision"),
    description=ci_pick(
      zh, "通过 min / max 严格钳位上下界，支持 0.25 等浮点步长与固定小数位数 precision=2 格式化，到达边界自动禁用对应按钮。",
      "Enforce min/max bounds, fractional step=0.25 with fixed precision=2 formatting, and automatic boundary disabling.",
    ),
    code=range_code,
    test_id="demo-number-clamp",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_text(
          ci_pick(
            zh, "精度控制 [0..10, step=0.25, precision=2]", "Precision [0..10, step=0.25, precision=2]",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.number_input(
          prec_val,
          min=0.0,
          max=10.0,
          step=0.25,
          precision=2,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-precision",
        ),
        ci_text(
          ci_pick(
            zh, "区间步进 [0..100, step=5]", "Stepped range [0..100, step=5]",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.number_input(
          step_val,
          min=0.0,
          max=100.0,
          step=5.0,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-step5",
        ),
        ci_readout_chip(
          fn() { "precision=\{prec_val.get()} · step5=\{step_val.get()}" },
          test_id="num-demo-clamp-readout",
        ),
      ])
    },
  )

  // 5. Clearable, Prefix & Suffix Card
  let affix_code =
    #|@ui_widgets.number_input(v1, clearable=true)
    #|@ui_widgets.number_input(v2, clearable=true, precision=2, prefix=fn() { @ui_dsl.text("￥") })
    #|@ui_widgets.number_input(v3, min=0.0, max=100.0, suffix=fn() { @ui_dsl.text("%") })
  let affix_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "可清除、前缀与后缀", "Clearable, Prefix & Suffix",
    ),
    description=ci_pick(
      zh, "支持 clearable=true 一键重置为安全默认值，并通过 prefix / suffix 插槽内嵌货币符号（￥）或物理单位（%、ms）。",
      "Reset quickly with clearable=true and embed currency symbols (￥) or unit suffixes (%, ms) via prefix/suffix slots.",
    ),
    code=affix_code,
    test_id="demo-number-affix",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.number_input(
          clear_val,
          min=0.0,
          max=9999.0,
          clearable=true,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-clearable",
        ),
        @ui_widgets.number_input(
          price_val,
          min=0.0,
          max=99999.0,
          step=10.0,
          precision=2,
          clearable=true,
          prefix=fn() {
            ci_text(
              "￥",
              size=13.0,
              weight=@ui_protocol.FontWeight::Medium,
              tone=CiTone::Secondary,
            )
          },
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-prefix-yen",
        ),
        @ui_widgets.number_input(
          pct_val,
          min=0.0,
          max=100.0,
          step=5.0,
          suffix=fn() { ci_text("%", size=12.5, tone=CiTone::Muted) },
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-suffix-pct",
        ),
        @ui_widgets.number_input(
          ms_val,
          min=1.0,
          max=1000.0,
          step=4.0,
          suffix=fn() { ci_text("ms", size=12.0, tone=CiTone::Muted) },
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-suffix-ms",
        ),
      ])
    },
  )

  // 6. Status, Loading, Disabled & ReadOnly Card
  let state_code =
    #|@ui_widgets.number_input(w, status=@ui_widgets.NumberInputStatus::Warning)
    #|@ui_widgets.number_input(e, status=@ui_widgets.NumberInputStatus::Error)
    #|@ui_widgets.number_input(l, loading=true)
    #|@ui_widgets.number_input(d, disabled=true)
    #|@ui_widgets.number_input(r, read_only=true)
  let state_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "状态、加载、禁用与只读", "Status, Loading, Disabled & Read-Only",
    ),
    description=ci_pick(
      zh, "支持 Warning / Error 验证边框、可动态切换的 loading 旋转器，以及 disabled 与 read_only 交互锁定态。",
      "Supports Warning/Error status rings, toggleable loading spinner, disabled styling, and read_only lock.",
    ),
    code=state_code,
    test_id="demo-number-states",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.number_input(
          warn_val,
          status=@ui_widgets.NumberInputStatus::Warning,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-status-warning",
        ),
        @ui_widgets.number_input(
          err_val,
          status=@ui_widgets.NumberInputStatus::Error,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-status-error",
        ),
        @ui_widgets.switch_toggle(
          load_on,
          label=ci_pick(
            zh, "开启加载态 (loading)", "Toggle loading spinner",
          ),
          test_id="num-demo-loading-switch",
        ),
        @ui_widgets.number_input(
          load_val,
          loading_signal=load_on,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-loading-on",
        ),
        @ui_widgets.number_input(
          dis_val,
          disabled=true,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-disabled",
        ),
        @ui_widgets.number_input(
          ro_val,
          read_only=true,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-readonly",
        ),
      ])
    },
  )

  // 7. Validator Card
  let validator_code =
    #|@ui_widgets.number_input(
    #|  even_val,
    #|  min=2.0,
    #|  max=100.0,
    #|  step=2.0,
    #|  validator=fn(v) {
    #|    let iv = v.to_int()
    #|    v > 0.0 && v == iv.to_double() && iv % 2 == 0
    #|  },
    #|)
  let validator_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "自定义校验 (validator)", "Custom Validator"),
    description=ci_pick(
      zh, "仅接受正偶数（2, 4, 6...）：尝试直接输入奇数（如 5）或负数，编辑态边框立即标红，失焦或按 Enter 时自动回滚到上一个有效值。",
      "Accepts positive even integers only (2, 4, 6...): typing an odd or negative number highlights an invalid red border and reverts on blur/Enter.",
    ),
    code=validator_code,
    test_id="demo-number-validator",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.number_input(
          even_val,
          min=2.0,
          max=100.0,
          step=2.0,
          validator=ci_is_positive_even,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-validator",
        ),
        ci_readout_chip(
          fn() {
            let v = even_val.get().to_int()
            if ctx.is_zh() {
              "已接受的正偶数：\{v}"
            } else {
              "Accepted positive even: \{v}"
            }
          },
          tone=CiTone::Success,
          test_id="num-demo-validator-readout",
        ),
      ])
    },
  )

  // 8. Custom Parse & Format Card
  let format_code =
    #|@ui_widgets.number_input(
    #|  usd_val,
    #|  min=0.0,
    #|  max=10000000.0,
    #|  step=100.0,
    #|  format=ci_format_currency_usd, // -> "$ 1,234.50"
    #|  parse=ci_parse_currency_usd,   // "$ 1,234.50" -> Some(1234.5)
    #|)
  let format_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "自定义解析与格式化 (parse & format)", "Custom Parse & Format",
    ),
    description=ci_pick(
      zh, "失焦时自动格式化为带千分位逗号的美元金额（如 \"$ 1,234.50\"），编辑时可输入纯数字或带 $/逗号 文本并精准还原为 Double。",
      "Formats on blur as comma-grouped currency (e.g. \"$ 1,234.50\") and parses both plain numbers and formatted strings cleanly.",
    ),
    code=format_code,
    test_id="demo-number-format",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.number_input(
          usd_val,
          min=0.0,
          max=10000000.0,
          step=100.0,
          clearable=true,
          format=ci_format_currency_usd,
          parse=ci_parse_currency_usd,
          width=@ui_protocol.Size::Fill,
          test_id="num-demo-currency",
        ),
        ci_wrap_row(
          [
            ci_readout_chip(
              fn() {
                if ctx.is_zh() {
                  "原始 Double：\{usd_val.get()}"
                } else {
                  "Raw Double: \{usd_val.get()}"
                }
              },
              tone=CiTone::Accent,
              test_id="num-demo-currency-readout",
            ),
            @ui_widgets.button(
              "$ 1,234.50",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="num-demo-currency-p1",
              on_click=fn() { usd_val.set(1234.5) },
            ),
            @ui_widgets.button(
              "$ 25,000.00",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="num-demo-currency-p2",
              on_click=fn() { usd_val.set(25000.0) },
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="number_input API", [
    (
      "value",
      "Signal[Double]",
      "-",
      ci_pick(zh, "受控浮点数值信号", "Controlled numeric signal"),
    ),
    (
      "min / max / step",
      "Double",
      "-1e6 / 1e6 / 1.0",
      ci_pick(
        zh, "上下界钳位范围与步进增量（支持小数）", "Clamped bounds and increment/decrement step",
      ),
    ),
    (
      "size / status",
      "NumberInputSize / NumberInputStatus",
      "Medium / Default",
      ci_pick(
        zh, "尺寸 (Small|Medium|Large) 与状态 (Default|Warning|Error)", "Size preset (Small|Medium|Large) and validation status",
      ),
    ),
    (
      "button_placement / show_button",
      "NumberInputButtonPlacement / Bool",
      "Right / true",
      ci_pick(
        zh, "步进按钮位置（Right 右侧 | Both 两侧）及是否显示按钮",
        "Stepper placement (Right | Both) and button visibility toggle",
      ),
    ),
    (
      "placeholder / precision",
      "String / Int32?",
      "\"\" / None",
      ci_pick(
        zh, "空值占位提示与固定小数精度位数", "Placeholder text and fixed decimal places",
      ),
    ),
    (
      "clearable / loading",
      "Bool / Bool",
      "false / false",
      ci_pick(
        zh, "悬停/聚焦一键清除 × 按钮与尾部加载指示器", "Inline × clear button and trailing loading spinner",
      ),
    ),
    (
      "disabled / read_only",
      "Bool / Bool",
      "false / false",
      ci_pick(
        zh, "禁用态或只读态控制", "Disable interaction or lock edits",
      ),
    ),
    (
      "prefix / suffix",
      "(() -> Node)?",
      "None",
      ci_pick(
        zh, "内嵌前置与后置自定义插槽（货币符号、单位）", "Inline leading and trailing slots",
      ),
    ),
    (
      "validator",
      "((Double) -> Bool)?",
      "None",
      ci_pick(
        zh, "自定义合法性校验函数，非法草稿标红并在失焦时自动回滚",
        "Custom validation predicate; invalid drafts highlight red and revert on blur",
      ),
    ),
    (
      "parse / format",
      "((String) -> Double?)? / ((Double) -> String)?",
      "None",
      ci_pick(
        zh, "自定义输入解析与展示格式化钩子（如千分位货币）",
        "Custom text parser and display formatter hooks (e.g. grouped currency)",
      ),
    ),
    (
      "width / on_change / test_id",
      "Size / (Double) -> Unit / String?",
      "Px(180.0)",
      ci_pick(
        zh, "宽度约束、数值变更回调与自动化定位 ID", "Width, change callback, and selector ID",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "数字输入 InputNumber", "InputNumber"),
        subtitle=ci_pick(
          zh, "Naive UI 风格数字输入框：直接编辑、键盘上下键步进、右侧/两侧按钮布局、精度控制、前后缀、验证状态、加载态、自定义校验与千分位格式化。",
          "Naive UI-grade numeric input with direct typing, ArrowUp/Down stepping, Right/Both button placements, decimal precision, prefix/suffix, statuses, loading, custom validator, and parse/format hooks.",
        ),
        badge="ui_widgets",
        test_id="page-header-input-number",
      ),
      @chrome.demo_grid([
        basic_card, size_card, placement_card, range_card, affix_card, state_card,
        validator_card, format_card,
      ]),
      api,
    ],
    test_id="page-comp-input-number",
  )

  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "基础用法", "Basic")),
    ("size", ci_pick(zh, "尺寸", "Size")),
    ("placement", ci_pick(zh, "按钮位置", "Button Placement")),
    ("range", ci_pick(zh, "步长与精度", "Step & Precision")),
    ("affix", ci_pick(zh, "清除与前后缀", "Clearable & Affix")),
    ("states", ci_pick(zh, "状态与加载", "Status & States")),
    ("validator", ci_pick(zh, "自定义校验", "Validator")),
    ("format", ci_pick(zh, "解析与格式化", "Parse & Format")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_form.use_form` reactive validation workflow.
fn render_form_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let form = @ui_form.use_form()
  let username = form.field(
    "username",
    "",
    validator=@ui_form.compose_validators([
      @ui_form.required(
        message=ci_pick(zh, "请输入用户名", "Username is required"),
      ),
      @ui_form.min_length(
        3,
        message=ci_pick(
          zh, "用户名至少需要 3 个字符", "Username must be at least 3 characters",
        ),
      ),
    ]),
  )
  let email = form.field(
    "email",
    "",
    validator=@ui_form.compose_validators([
      @ui_form.required(
        message=ci_pick(
          zh, "请输入邮箱地址", "Email address is required",
        ),
      ),
      @ui_form.email_format(
        message=ci_pick(
          zh, "邮箱格式无效（需包含 @ 与域名）", "Enter a valid email address",
        ),
      ),
    ]),
  )
  let bio = form.field(
    "bio",
    "",
    validator=@ui_form.max_length(
      80,
      message=ci_pick(
        zh, "简介不能超过 80 个字符", "Bio must be at most 80 characters",
      ),
    ),
  )
  let last_submit_msg = @ui_reactive.use_signal(
    ci_pick(zh, "尚未提交", "Not submitted yet"),
  )

  // Second form demonstrating async_validator + validate_on_blur
  let async_form = @ui_form.use_form()
  let handle_field = async_form.field(
    "handle",
    "",
    validator=@ui_form.compose_validators([
      @ui_form.required(
        message=ci_pick(zh, "请输入账号标识", "Handle is required"),
      ),
      @ui_form.alphanumeric(
        message=ci_pick(
          zh, "仅支持字母与数字", "Only letters and digits allowed",
        ),
      ),
    ]),
    async_validator=fn(v, done) {
      if v == "admin" || v == "root" {
        done(
          Some(
            ci_pick(
              ctx.is_zh_peek(),
              "标识 '\{v}' 已被系统保留",
              "Handle '\{v}' is reserved",
            ),
          ),
        )
      } else {
        done(None)
      }
    },
  )
  let async_status = @ui_reactive.use_signal(
    ci_pick(
      zh, "输入 'admin' 或合法标识后失焦/点击检查", "Type 'admin' or a valid handle then blur or check",
    ),
  )

  let form_code =
    #|let form = @ui_form.use_form()
    #|let username = form.field("username", "", validator=@ui_form.compose_validators([
    #|  @ui_form.required(),
    #|  @ui_form.min_length(3),
    #|]))
    #|let email = form.field("email", "", validator=@ui_form.compose_validators([
    #|  @ui_form.required(),
    #|  @ui_form.email_format(),
    #|]))
    #|let user_input = username.bind_node(
    #|  @ui_widgets.text_input(username.value, test_id="form-username"),
    #|  validate_on_blur=true,
    #|)
    #|let _ = form.submit(fn() { ctx.notify("Registration submitted!") })
  let form_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "实时注册表单校验", "Live Registration Form Validation",
    ),
    description=ci_pick(
      zh, "基于 @ui_form.use_form() 统一协调同步校验、失焦校验（validate_on_blur）、首错自动聚焦、A11Y_STATE_INVALID 传播与一键重置。",
      "Coordinate sync validators, validate_on_blur, auto-focus on first invalid control, A11Y_STATE_INVALID semantics, and reset via @ui_form.use_form().",
    ),
    code=form_code,
    test_id="demo-form-registration",
    fn() {
      let username_node = username.bind_node(
        @ui_widgets.text_input(
          username.value,
          placeholder=ci_pick(
            zh, "至少 3 个字符，例如 kaguya", "At least 3 chars, e.g. kaguya",
          ),
          width=@ui_protocol.Size::Fill,
          test_id="form-demo-username",
        ),
        validate_on_blur=true,
      )
      let email_node = email.bind_node(
        @ui_widgets.text_input(
          email.value,
          placeholder="dev@kaguya.ui",
          width=@ui_protocol.Size::Fill,
          test_id="form-demo-email",
        ),
        validate_on_blur=true,
      )
      let bio_node = bio.bind_node(
        @ui_widgets.text_area(
          bio.value,
          placeholder=ci_pick(
            zh, "选填个人简介（最多 80 字符）...", "Optional short bio (max 80 characters)...",
          ),
          width=@ui_protocol.Size::Fill,
          height=@ui_protocol.Size::Px(92.0),
          test_id="form-demo-bio",
        ),
        validate_on_blur=true,
      )

      let error_line = fn(
        err_sig : @ui_reactive.Signal[String?],
        tid : String,
      ) -> @ui_dsl.Node {
        @ui_dsl.show(fn() { err_sig.get() is Some(_) }, fn() {
          ci_text_dyn(
            fn() {
              match err_sig.get() {
                Some(msg) => msg
                None => ""
              }
            },
            size=12.0,
            weight=@ui_protocol.FontWeight::Medium,
            tone=CiTone::Danger,
            test_id=tid,
          )
        })
      }

      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=14.0, children=[
        ci_wrap_row([
          ci_readout_chip(
            fn() {
              let d = form.is_dirty()
              if ctx.is_zh() {
                if d {
                  "脏状态：已修改"
                } else {
                  "脏状态：未修改"
                }
              } else if d {
                "Dirty: true"
              } else {
                "Dirty: false"
              }
            },
            test_id="form-demo-dirty-status",
          ),
          ci_readout_chip(
            fn() {
              let ok = form.is_valid()
              if ctx.is_zh() {
                if ok {
                  "校验态：有效"
                } else {
                  "校验态：存在错误"
                }
              } else if ok {
                "Valid: true"
              } else {
                "Valid: false"
              }
            },
            tone=CiTone::Accent,
            test_id="form-demo-valid-status",
          ),
          ci_readout_chip(
            fn() {
              let cnt = form.submitted_count.get()
              if ctx.is_zh() {
                "提交次数：\{cnt}"
              } else {
                "Submits: \{cnt}"
              }
            },
            test_id="form-demo-submit-count",
          ),
        ]),
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=5.0, children=[
          @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
            ci_text(
              ci_pick(
                zh, "用户名 * (required + min_length(3))", "Username * (required + min_length(3))",
              ),
              size=12.5,
              weight=@ui_protocol.FontWeight::SemiBold,
            ),
            ci_text_dyn(
              fn() {
                if username.dirty.get() {
                  if ctx.is_zh() {
                    "已编辑"
                  } else {
                    "modified"
                  }
                } else {
                  ""
                }
              },
              size=11.5,
              tone=CiTone::Muted,
            ),
          ]),
          username_node,
          error_line(username.error, "form-demo-username-error"),
        ]),
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=5.0, children=[
          @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
            ci_text(
              ci_pick(
                zh, "邮箱 * (required + email_format)", "Email * (required + email_format)",
              ),
              size=12.5,
              weight=@ui_protocol.FontWeight::SemiBold,
            ),
            ci_text_dyn(
              fn() {
                if email.dirty.get() {
                  if ctx.is_zh() {
                    "已编辑"
                  } else {
                    "modified"
                  }
                } else {
                  ""
                }
              },
              size=11.5,
              tone=CiTone::Muted,
            ),
          ]),
          email_node,
          error_line(email.error, "form-demo-email-error"),
        ]),
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=5.0, children=[
          @ui_dsl.row(style=@ui_dsl.Style::row_between(), children=[
            ci_text(
              ci_pick(
                zh, "个人简介 (max_length(80))", "Bio (max_length(80))",
              ),
              size=12.5,
              weight=@ui_protocol.FontWeight::SemiBold,
            ),
            ci_text_dyn(
              fn() { "\{bio.value.get().length()} / 80" },
              size=11.5,
              tone=CiTone::Muted,
              test_id="form-demo-bio-count",
            ),
          ]),
          bio_node,
          error_line(bio.error, "form-demo-bio-error"),
        ]),
        ci_wrap_row([
          @ui_widgets.button(
            ci_pick(zh, "提交注册", "Submit"),
            variant=@ui_widgets.ButtonVariant::Primary,
            test_id="form-demo-submit",
            on_click=fn() {
              let ok = form.submit(fn() {
                let u = username.value.peek()
                let e = email.value.peek()
                last_submit_msg.set("Registered \{u} <\{e}>")
                ctx.notify(
                  ci_pick(
                    ctx.is_zh_peek(),
                    "表单提交成功：\{u}",
                    "Form submitted for \{u}",
                  ),
                  variant=@ui_widgets.ToastVariant::Success,
                )
              })
              if !ok {
                last_submit_msg.set(
                  ci_pick(
                    ctx.is_zh_peek(),
                    "校验未通过，请修正标红字段",
                    "Validation failed — please fix highlighted fields",
                  ),
                )
                ctx.notify(
                  ci_pick(
                    ctx.is_zh_peek(),
                    "表单校验未通过",
                    "Form validation failed",
                  ),
                  variant=@ui_widgets.ToastVariant::Danger,
                )
              }
            },
          ),
          @ui_widgets.button(
            ci_pick(zh, "立即校验", "Validate"),
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="form-demo-validate",
            on_click=fn() {
              let ok = form.validate_all()
              if ok {
                ctx.notify(
                  ci_pick(
                    ctx.is_zh_peek(),
                    "全部字段校验通过",
                    "All fields are valid",
                  ),
                  variant=@ui_widgets.ToastVariant::Success,
                )
              } else {
                ctx.notify(
                  ci_pick(
                    ctx.is_zh_peek(),
                    "存在校验错误，已聚焦首个异常项",
                    "Validation errors found; focused first invalid field",
                  ),
                  variant=@ui_widgets.ToastVariant::Warning,
                )
              }
            },
          ),
          @ui_widgets.button(
            ci_pick(zh, "填充有效示例", "Fill Valid Sample"),
            variant=@ui_widgets.ButtonVariant::Ghost,
            test_id="form-demo-fill-valid",
            on_click=fn() {
              username.value.set("kaguya_dev")
              email.value.set("studio@kaguya.dev")
              bio.value.set("Building 120Hz pure MoonBit GUI apps.")
              let _ = form.validate_all()
            },
          ),
          @ui_widgets.button(
            ci_pick(zh, "重置表单", "Reset"),
            variant=@ui_widgets.ButtonVariant::Ghost,
            test_id="form-demo-reset",
            on_click=fn() {
              form.reset_all()
              last_submit_msg.set(
                ci_pick(ctx.is_zh_peek(), "表单已重置", "Form reset"),
              )
            },
          ),
        ]),
        ci_readout_chip(
          fn() { last_submit_msg.get() },
          tone=CiTone::Success,
          test_id="form-demo-result",
        ),
      ])
    },
  )

  let async_code =
    #|let f = @ui_form.use_form()
    #|let handle = f.field(
    #|  "handle",
    #|  "",
    #|  validator=@ui_form.alphanumeric(),
    #|  async_validator=fn(v, done) {
    #|    if v == "admin" { done(Some("Handle is reserved")) } else { done(None) }
    #|  },
    #|)
    #|let input = handle.bind_node(@ui_widgets.text_input(handle.value), validate_on_blur=true)
  let async_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "异步校验器与失焦校验", "Async Validator & Validate on Blur",
    ),
    description=ci_pick(
      zh, "在同步规则通过后自动触发 async_validator 检查保留词（尝试输入 admin 或 kaguya2026）。",
      "Runs async_validator after sync rules pass to check reserved handles (try 'admin' vs 'kaguya2026').",
    ),
    code=async_code,
    test_id="demo-form-async",
    fn() {
      let handle_node = handle_field.bind_node(
        @ui_widgets.text_input(
          handle_field.value,
          placeholder=ci_pick(
            zh, "输入账号标识（如 admin 或 kaguya2026）...", "Enter handle (e.g. admin or kaguya2026)...",
          ),
          width=@ui_protocol.Size::Fill,
          test_id="form-demo-async-handle",
        ),
        validate_on_blur=true,
      )
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        handle_node,
        @ui_dsl.show(fn() { handle_field.error.get() is Some(_) }, fn() {
          ci_text_dyn(
            fn() {
              match handle_field.error.get() {
                Some(m) => m
                None => ""
              }
            },
            size=12.0,
            weight=@ui_protocol.FontWeight::Medium,
            tone=CiTone::Danger,
            test_id="form-demo-async-error",
          )
        }),
        ci_wrap_row(
          [
            @ui_widgets.button(
              ci_pick(zh, "检查可用性", "Check Availability"),
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="form-demo-async-check",
              on_click=fn() {
                let ok = handle_field.validate()
                if ok && handle_field.error.peek() is None {
                  async_status.set(
                    ci_pick(
                      ctx.is_zh_peek(),
                      "可用：\{handle_field.value.peek()}",
                      "Available: \{handle_field.value.peek()}",
                    ),
                  )
                } else {
                  async_status.set(
                    ci_pick(
                      ctx.is_zh_peek(),
                      "校验失败：请更换标识",
                      "Unavailable: choose another handle",
                    ),
                  )
                }
              },
            ),
            @ui_widgets.button(
              "admin",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="form-demo-async-admin",
              on_click=fn() {
                handle_field.value.set("admin")
                let _ = handle_field.validate()
              },
            ),
            @ui_widgets.button(
              "kaguya2026",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="form-demo-async-ok",
              on_click=fn() {
                handle_field.value.set("kaguya2026")
                let _ = handle_field.validate()
              },
            ),
          ],
          gap=8.0,
        ),
        ci_readout_chip(
          fn() { async_status.get() },
          tone=CiTone::Accent,
          test_id="form-demo-async-readout",
        ),
      ])
    },
  )

  // 3. Comprehensive Visual Form (`@ui_form.form` + `form_item` + `matches_field` + delayed `validating`)
  let full_form = @ui_form.use_form()
  let pwd_field = full_form.field(
    "password",
    "",
    validator=@ui_form.compose_validators([
      @ui_form.required(
        message=ci_pick(zh, "请输入密码", "Password is required"),
      ),
      @ui_form.min_length(
        6,
        message=ci_pick(zh, "密码至少 6 位", "At least 6 characters"),
      ),
    ]),
  )
  let confirm_field = full_form.field(
    "confirm_password",
    "",
    validator=@ui_form.matches_field(
      "password",
      pwd_field.value,
      message=ci_pick(
        zh, "两次输入的密码不一致", "Passwords do not match",
      ),
    ),
  )
  let quota_val = @ui_reactive.use_signal(8.0)
  let region_val = @ui_reactive.use_signal("tokyo")
  let notify_val = @ui_reactive.use_signal(true)
  let launch_date = @ui_reactive.use_signal("2026-06-01")
  let delay_validating = @ui_reactive.use_signal(false)
  let delay_feedback : @ui_reactive.Signal[String?] = @ui_reactive.use_signal(
    None,
  )

  let full_form_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "可视化 Form / FormItem 与全控件联动", "Visual Form / FormItem & Multi-Control Suite",
    ),
    description=ci_pick(
      zh, "通过 @ui_form.form 与 form_item 统一下发 size / status / 必填星号与错误反馈，联动 matches_field 密码确认与真实异步 validating 加载态。",
      "Coordinate size, status, required markers, matches_field confirmation, multi-control bindings, and delayed async validating via @ui_form.form & form_item.",
    ),
    code=(
      #|@ui_form.form(ctrl, size=@ui_dsl.ControlSize::Medium, children=fn() { [
      #|  @ui_form.form_item(label="Password", field=pwd, required=true, children=...),
      #|  @ui_form.form_item(label="Confirm", field=confirm, required=true, children=...),
      #|] })
    ),
    test_id="demo-form-visual-suite",
    fn() {
      @ui_form.form(
        full_form,
        size=@ui_dsl.ControlSize::Medium,
        width=@ui_protocol.Size::Fill,
        test_id="form-visual-root",
        children=fn() {
          [
            @ui_form.form_item(
              label=ci_pick(zh, "设置密码", "Password"),
              field=pwd_field,
              required=true,
              children=fn() {
                @ui_widgets.text_input(
                  pwd_field.value,
                  secret=true,
                  placeholder=ci_pick(
                    zh, "至少 6 位字符", "At least 6 characters",
                  ),
                  width=@ui_protocol.Size::Fill,
                  test_id="form-suite-pwd",
                )
              },
            ),
            @ui_form.form_item(
              label=ci_pick(
                zh, "确认密码 (matches_field)", "Confirm Password",
              ),
              field=confirm_field,
              required=true,
              children=fn() {
                @ui_widgets.text_input(
                  confirm_field.value,
                  secret=true,
                  placeholder=ci_pick(
                    zh, "再次输入密码", "Re-enter password",
                  ),
                  width=@ui_protocol.Size::Fill,
                  test_id="form-suite-confirm",
                )
              },
            ),
            @ui_form.form_item_custom(
              label=ci_pick(zh, "集群区域与配额", "Region & Quota"),
              validating=fn() { delay_validating.get() },
              feedback=fn() { delay_feedback.get() },
              children=fn() {
                ci_wrap_row([
                  @ui_widgets.select(
                    region_val,
                    [
                      ("tokyo", "Tokyo"),
                      ("singapore", "Singapore"),
                      ("frankfurt", "Frankfurt"),
                    ],
                    width=180.0,
                    test_id="form-suite-region",
                  ),
                  @ui_widgets.number_input(
                    quota_val,
                    min=1.0,
                    max=64.0,
                    step=1.0,
                    width=@ui_protocol.Size::Px(120.0),
                    test_id="form-suite-quota",
                  ),
                  @ui_widgets.date_picker(
                    launch_date,
                    width=@ui_protocol.Size::Px(170.0),
                    test_id="form-suite-date",
                  ),
                ])
              },
            ),
            @ui_widgets.switch_toggle(
              notify_val,
              label=ci_pick(
                zh, "启用部署告警通知", "Enable deployment alerts",
              ),
              test_id="form-suite-notify",
            ),
            ci_wrap_row([
              @ui_widgets.button(
                ci_pick(zh, "校验并提交", "Validate & Submit"),
                variant=@ui_widgets.ButtonVariant::Primary,
                test_id="form-suite-submit",
                on_click=fn() {
                  ignore(
                    full_form.submit(fn() {
                      ctx.message(
                        ci_pick(
                          zh, "全控件表单校验通过！", "Multi-control form valid!",
                        ),
                        variant=@ui_widgets.ToastVariant::Success,
                      )
                    }),
                  )
                },
              ),
              @ui_widgets.button(
                ci_pick(
                  zh, "切换异步校验中状态", "Toggle Async Validating",
                ),
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="form-suite-async-toggle",
                on_click=fn() {
                  let next = !delay_validating.peek()
                  delay_validating.set(next)
                  if next {
                    delay_feedback.set(
                      Some(
                        ci_pick(
                          zh, "正在远端检查配额...", "Checking remote quota...",
                        ),
                      ),
                    )
                  } else {
                    delay_feedback.set(None)
                  }
                },
              ),
            ]),
          ]
        },
      )
    },
  )

  let api = @chrome.api_table(ctx, title="ui_form API", [
    (
      "use_form()",
      "() -> FormController",
      "-",
      ci_pick(
        zh, "创建表单控制器并管理多字段校验与提交计数", "Create a form controller coordinating fields and submit state",
      ),
    ),
    (
      "FormController::field",
      "(name, initial, validator?, async_validator?) -> FormField[T]",
      "-",
      ci_pick(
        zh, "注册带同步/异步校验器的受控表单字段", "Register a typed field with optional sync/async validators",
      ),
    ),
    (
      "FormField::bind_node",
      "(Node, validate_on_blur?) -> Node",
      "validate_on_blur=false",
      ci_pick(
        zh, "绑定输入节点，自动同步 A11Y_STATE_INVALID、失焦校验与首错聚焦",
        "Attach node for automatic A11Y_STATE_INVALID, blur validation, and first-error focus",
      ),
    ),
    (
      "validate_all / submit",
      "() -> Bool / (() -> Unit) -> Bool",
      "-",
      ci_pick(
        zh, "批量校验所有字段；submit 仅在全部通过时调用回调",
        "Validate all fields; submit invokes callback only when valid",
      ),
    ),
    (
      "reset_all",
      "() -> Unit",
      "-",
      ci_pick(
        zh, "将所有字段恢复初始值并清空错误与触摸状态", "Restore initial values and clear errors/touched flags",
      ),
    ),
    (
      "is_dirty / is_valid",
      "() -> Bool",
      "-",
      ci_pick(
        zh, "响应式查询表单是否被修改或存在错误（需在闭包内读取）",
        "Reactive dirty/valid queries (read inside reactive closures)",
      ),
    ),
    (
      "Validators",
      "required / min_length / max_length / email_format / alphanumeric / numeric_range / compose_validators",
      "-",
      ci_pick(
        zh, "可组合的纯 MoonBit 内置校验规则集合", "Composable pure MoonBit built-in validation rules",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "表单校验 Form", "Form"),
        subtitle=ci_pick(
          zh, "零额外依赖的细粒度响应式表单引擎，内置同步与异步校验器组合、失焦校验、脏状态追踪与无障碍错误传播。",
          "Fine-grained reactive form controller with composable sync/async validators, blur validation, dirty tracking, and accessible error propagation.",
        ),
        badge="ui_form",
        test_id="page-header-form",
      ),
      @chrome.demo_grid(
        [form_card, async_card, full_form_card],
        single_col=true,
      ),
      api,
    ],
    test_id="page-comp-form",
  )

  let toc : Array[(String, String)] = [
    ("registration", ci_pick(zh, "实时注册表单", "Registration Form")),
    ("async", ci_pick(zh, "异步校验器", "Async Validator")),
    ("api", "ui_form API"),
  ]
  (page, toc)
}
