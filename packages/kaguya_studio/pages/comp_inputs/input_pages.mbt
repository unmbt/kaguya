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
/// Showcase page for `@ui_widgets.text_input`, `@ui_widgets.textarea`, `@ui_widgets.text_area`, and `@ui_widgets.number_input`.
fn render_text_inputs_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let basic_val = @ui_reactive.use_signal("Kaguya Studio")
  let secret_val = @ui_reactive.use_signal("moonbit-2026")
  let disabled_val = @ui_reactive.use_signal("Disabled input")
  let readonly_val = @ui_reactive.use_signal("unmbt/kaguya@0.1.0 (read-only)")
  let area_val = @ui_reactive.use_signal(
    "Line 1: Declarative MoonBit GUI\nLine 2: Press Ctrl+Z / Ctrl+Y to undo/redo\nLine 3: 120Hz render-thread motion",
  )
  let autosize_val = @ui_reactive.use_signal(
    "Kaguya textarea autosizes between 2 and 6 rows.\nTry typing extra lines or press Ctrl+Enter to submit!",
  )
  let tab_name = @ui_reactive.use_signal("Kaguya Dev")
  let tab_role = @ui_reactive.use_signal("UI Architect")
  let tab_agree = @ui_reactive.use_signal(true)
  let tab_notify = @ui_reactive.use_signal(false)
  let tab_submit_count : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let num_val = @ui_reactive.use_signal(15.0)

  let basic_code =
    #|let name = @ui_reactive.use_signal("Kaguya Studio")
    #|@ui_widgets.text_input(
    #|  name,
    #|  placeholder="Type and press Enter...",
    #|  width=@ui_protocol.Size::Fill,
    #|  test_id="input-basic",
    #|  on_submit=fn(v) { ctx.notify("Submitted: \{v}") },
    #|)
    #|@ui_dsl.text_dyn(fn() { "Chars: \{name.get().length()}" })
  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "单行文本输入 text_input", "Single-Line text_input"),
    description=ci_pick(
      zh, "Naive UI 风格交互细节：悬停边框高亮、聚焦强调色边框与柔和外发光阴影、鼠标拖拽选区与双向 Signal 绑定，按下 Enter 触发 on_submit。",
      "Naive UI-grade polish: hover border highlight, focus accent border with soft outer glow shadow, mouse-drag text selection, two-way Signal binding, and Enter on_submit.",
    ),
    code=basic_code,
    test_id="demo-text-input-basic",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.text_input(
          basic_val,
          placeholder=ci_pick(
            zh, "输入或拖拽选中文本，按 Enter 提交...", "Type or drag-select text, press Enter to submit...",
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
                let s = basic_val.get()
                if ctx.is_zh() {
                  "字符数：\{s.length()}"
                } else {
                  "Length: \{s.length()} chars"
                }
              },
              test_id="ti-demo-basic-len",
            ),
            @ui_dsl.row(gap=6.0, children=[
              @ui_widgets.button(
                ci_pick(zh, "清空", "Clear"),
                variant=@ui_widgets.ButtonVariant::Ghost,
                test_id="ti-demo-basic-clear",
                on_click=fn() { basic_val.set("") },
              ),
              @ui_widgets.button(
                ci_pick(zh, "恢复示例", "Restore"),
                variant=@ui_widgets.ButtonVariant::Secondary,
                test_id="ti-demo-basic-restore",
                on_click=fn() { basic_val.set("Kaguya Studio") },
              ),
            ]),
          ],
        ),
      ])
    },
  )

  let state_code =
    #|@ui_widgets.text_input(pwd, secret=true, placeholder="Password", test_id="input-secret")
    #|@ui_widgets.text_input(ro, read_only=true, test_id="input-readonly")
    #|@ui_widgets.text_input(dis, disabled=true, test_id="input-disabled")
  let state_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "安全密码与状态控制", "Security & States"),
    description=ci_pick(
      zh, "secret=true 自动掩码渲染并在语义树中脱敏；同时支持 disabled 与 read_only 状态。",
      "secret=true masks characters and redacts values in the accessibility tree; supports disabled and read_only states.",
    ),
    code=state_code,
    test_id="demo-text-input-states",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_text(
          ci_pick(zh, "密码框 (secret=true)", "Password (secret=true)"),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.text_input(
          secret_val,
          placeholder=ci_pick(zh, "请输入密钥...", "Enter secret token..."),
          secret=true,
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-secret",
        ),
        ci_text_dyn(
          fn() {
            let n = secret_val.get().length()
            if ctx.is_zh() {
              "安全脱敏中 · 当前长度：\{n} 位"
            } else {
              "Redacted · Length: \{n} chars"
            }
          },
          size=11.5,
          tone=CiTone::Muted,
        ),
        ci_text(
          ci_pick(
            zh, "只读态 (read_only=true)", "Read-Only (read_only=true)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.text_input(
          readonly_val,
          read_only=true,
          width=@ui_protocol.Size::Fill,
          test_id="ti-demo-readonly",
        ),
        ci_text(
          ci_pick(zh, "禁用态 (disabled=true)", "Disabled (disabled=true)"),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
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

  let area_code =
    #|let notes = @ui_reactive.use_signal("Line 1\nLine 2")
    #|@ui_widgets.text_area(
    #|  notes,
    #|  placeholder="Write multiline notes...",
    #|  width=@ui_protocol.Size::Fill,
    #|  height=@ui_protocol.Size::Px(120.0),
    #|  test_id="demo-textarea",
    #|)
  let area_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "多行编辑器 text_area", "Multiline text_area"),
    description=ci_pick(
      zh, "具备悬停高亮、聚焦柔光边框、鼠标拖拽选区与内建 TextEditState Ctrl+Z / Ctrl+Y 撤销重做栈，实时显示行数与字符数。",
      "Hover highlight, soft focus glow, mouse-drag text selection, and built-in TextEditState Ctrl+Z / Ctrl+Y undo/redo with live line and character counts.",
    ),
    code=area_code,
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

  let num_code =
    #|let qty = @ui_reactive.use_signal(15.0)
    #|@ui_widgets.number_input(
    #|  qty,
    #|  min=0.0,
    #|  max=100.0,
    #|  step=5.0,
    #|  test_id="demo-number-input",
    #|)
    #|@ui_dsl.text_dyn(fn() { "Doubled: \{qty.get() * 2.0}" })
  let num_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "数字步进器 number_input", "Number Stepper number_input",
    ),
    description=ci_pick(
      zh, "支持 min / max 钳位与 step 步进，并实时派生 2x 计算读数。",
      "Clamped min/max numeric stepper with configurable step and live derived 2x readout.",
    ),
    code=num_code,
    test_id="demo-number-input",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          gap=12.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.number_input(
              num_val,
              min=0.0,
              max=100.0,
              step=5.0,
              test_id="num-demo-stepper",
            ),
            ci_readout_chip(
              fn() {
                let v = num_val.get()
                let doubled = v * 2.0
                if ctx.is_zh() {
                  "当前值：\{v} · 两倍值：\{doubled}"
                } else {
                  "Value: \{v} · Doubled: \{doubled}"
                }
              },
              tone=CiTone::Accent,
              test_id="num-demo-doubled",
            ),
          ],
        ),
        ci_wrap_row([
          @ui_widgets.button(
            "Min (0)",
            variant=@ui_widgets.ButtonVariant::Ghost,
            test_id="num-demo-min",
            on_click=fn() { num_val.set(0.0) },
          ),
          @ui_widgets.button(
            "Mid (50)",
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="num-demo-mid",
            on_click=fn() { num_val.set(50.0) },
          ),
          @ui_widgets.button(
            "Max (100)",
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="num-demo-max",
            on_click=fn() { num_val.set(100.0) },
          ),
        ]),
      ])
    },
  )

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
    #|  test_id="demo-autosize-textarea",
    #|  on_submit=fn(v) { ctx.message("Submitted \{v.length()} chars") },
    #|)
  let autosize_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "自适应高度文本域 textarea (autosize + 字符计数)", "Autosize Textarea (max_length & show_count)",
    ),
    description=ci_pick(
      zh, "Naive UI 风格多行文本域：按行数在 min_rows..max_rows 间自动伸缩高度，强制截断 max_length=160 并在右下角实时显示字符计数（触顶变红），支持 Ctrl+Enter 提交。",
      "Naive UI-style multiline textarea that auto-grows between min_rows and max_rows, enforces max_length=160 with a live bottom-right counter (turns danger at limit), and submits via Ctrl+Enter.",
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

  let tab_focus_code =
    #|// Click the first field, then press Tab / Shift+Tab to cycle focus across controls
    #|@ui_widgets.text_input(name, width=@ui_protocol.Size::Fill, test_id="focus-name")
    #|@ui_widgets.text_input(role, width=@ui_protocol.Size::Fill, test_id="focus-role")
    #|@ui_widgets.checkbox(agree, label="Accept guidelines", test_id="focus-agree")
    #|@ui_widgets.switch_toggle(notify, label="Enable alerts", test_id="focus-notify")
    #|@ui_widgets.button("Submit", variant=@ui_widgets.ButtonVariant::Primary, on_click=fn() { ... })
  let tab_focus_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "键盘 Tab / Shift+Tab 表单焦点切换", "Keyboard Tab / Shift+Tab Form Focus Cycling",
    ),
    description=ci_pick(
      zh, "点击任意输入框后连续按 Tab 或 Shift+Tab，即可体验引擎级键盘焦点循环遍历与 :focus-visible 焦点环高亮（Space / Enter 可直接切换复选框、开关并触发按钮）。",
      "Click a field and press Tab / Shift+Tab to cycle keyboard focus across TextInput, Checkbox, Switch, and Button with crisp :focus-visible focus rings (press Space / Enter to activate).",
    ),
    code=tab_focus_code,
    test_id="demo-keyboard-tab-focus",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_wrap_row(
          [
            @ui_widgets.kbd(["Tab"]),
            ci_text(
              ci_pick(zh, "下一控件", "Next field"),
              size=12.0,
              tone=CiTone::Muted,
            ),
            @ui_widgets.kbd(["Shift", "Tab"]),
            ci_text(
              ci_pick(zh, "上一控件", "Previous field"),
              size=12.0,
              tone=CiTone::Muted,
            ),
            @ui_widgets.kbd(["Space"]),
            ci_text(
              ci_pick(zh, "切换勾选/按钮", "Toggle / Press"),
              size=12.0,
              tone=CiTone::Muted,
            ),
          ],
          gap=6.0,
        ),
        @ui_widgets.text_input(
          tab_name,
          placeholder=ci_pick(zh, "姓名...", "Full name..."),
          width=@ui_protocol.Size::Fill,
          test_id="ti-focus-name",
        ),
        @ui_widgets.text_input(
          tab_role,
          placeholder=ci_pick(zh, "角色 / 职位...", "Role / Title..."),
          width=@ui_protocol.Size::Fill,
          test_id="ti-focus-role",
        ),
        ci_wrap_row(
          [
            @ui_widgets.checkbox(
              tab_agree,
              label=ci_pick(
                zh, "启用键盘无障碍焦点环", "Enable focus ring",
              ),
              test_id="ti-focus-checkbox",
            ),
            @ui_widgets.switch_toggle(
              tab_notify,
              label=ci_pick(zh, "实时通知", "Live Alerts"),
              test_id="ti-focus-switch",
            ),
          ],
          gap=14.0,
        ),
        ci_wrap_row(
          [
            @ui_widgets.button(
              ci_pick(zh, "提交表单", "Submit Focus Demo"),
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="ti-focus-submit",
              on_click=fn() {
                tab_submit_count.update(fn(c) { c + 1 })
                ctx.message(
                  ci_pick(
                    ctx.is_zh_peek(),
                    "焦点表单已提交：\{tab_name.peek()} (\{tab_role.peek()})",
                    "Focus form submitted: \{tab_name.peek()} (\{tab_role.peek()})",
                  ),
                  variant=@ui_widgets.ToastVariant::Success,
                )
              },
            ),
            ci_readout_chip(
              fn() {
                let c = tab_submit_count.get()
                let a = tab_agree.get()
                let n = tab_notify.get()
                if ctx.is_zh() {
                  "提交 \{c} 次 · 复选=\{a} · 开关=\{n}"
                } else {
                  "Submits: \{c} · Check=\{a} · Switch=\{n}"
                }
              },
              test_id="ti-focus-readout",
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  let api_text = @chrome.api_table(
    ctx,
    title="text_input, textarea & text_area API",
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
        "placeholder",
        "String",
        "\"\"",
        ci_pick(
          zh, "空值占位提示文案", "Placeholder text shown when empty",
        ),
      ),
      (
        "autosize / min_rows / max_rows",
        "Bool / Int32 / Int32",
        "true / 3 / 8",
        ci_pick(
          zh, "仅 textarea：按内容行数在上下界之间自动调整编辑区高度",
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
        "disabled",
        "Bool",
        "false",
        ci_pick(
          zh, "禁用输入并附加 A11Y_STATE_DISABLED", "Disable editing and set A11Y_STATE_DISABLED",
        ),
      ),
      (
        "read_only",
        "Bool",
        "false",
        ci_pick(
          zh, "只读模式，允许聚焦复制但禁止修改", "Allow focus/selection while preventing edits",
        ),
      ),
      (
        "secret",
        "Bool",
        "false",
        ci_pick(
          zh, "仅 text_input：密码掩码并在语义树中脱敏", "text_input only: mask glyphs and redact accessibility value",
        ),
      ),
      (
        "width / height",
        "Size",
        "Px(240) / Px(140)",
        ci_pick(
          zh, "控件尺寸（textarea / text_area 默认宽度为 Size::Fill）",
          "Control dimensions (textarea / text_area default to width=Size::Fill)",
        ),
      ),
      (
        "on_submit",
        "(String) -> Unit",
        "fn(_) {}",
        ci_pick(
          zh, "按下 Enter（多行编辑器按 Ctrl+Enter）时回调", "Callback invoked on Enter (or Ctrl+Enter in multiline editors)",
        ),
      ),
    ],
  )

  let api_num = @chrome.api_table(ctx, title="number_input API", [
    (
      "value",
      "Signal[Double]",
      "-",
      ci_pick(zh, "受控浮点数值信号", "Controlled numeric signal"),
    ),
    (
      "min",
      "Double",
      "-1000000.0",
      ci_pick(zh, "允许的最小值下界", "Minimum clamped value"),
    ),
    (
      "max",
      "Double",
      "1000000.0",
      ci_pick(zh, "允许的最大值上界", "Maximum clamped value"),
    ),
    (
      "step",
      "Double",
      "1.0",
      ci_pick(zh, "单次增减步长", "Increment/decrement step size"),
    ),
    (
      "on_change",
      "(Double) -> Unit",
      "fn(_) {}",
      ci_pick(
        zh, "数值变更后的回调", "Callback invoked when value changes",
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
        title=ci_pick(zh, "文本输入 Text Inputs", "Text Inputs"),
        subtitle=ci_pick(
          zh, "Naive UI 风格单行/自适应多行文本域、键盘 Tab 焦点流、脱敏密码框与范围步进数值控件。",
          "Naive UI-grade single/autosize multiline inputs, Tab keyboard focus cycling, redacted passwords, and bounded numeric steppers.",
        ),
        badge="ui_widgets",
        test_id="page-header-text-inputs",
      ),
      @chrome.demo_grid([
        basic_card, state_card, autosize_card, tab_focus_card, area_card, num_card,
      ]),
      api_text,
      api_num,
    ],
    test_id="page-comp-text-inputs",
  )

  let toc : Array[(String, String)] = [
    ("text-input", "text_input"),
    ("security", ci_pick(zh, "安全与状态", "Security & States")),
    (
      "textarea",
      ci_pick(zh, "自适应文本域 textarea", "Autosize textarea"),
    ),
    ("tab-focus", ci_pick(zh, "键盘 Tab 焦点切换", "Tab Focus Cycling")),
    ("text-area", "text_area"),
    ("number-input", "number_input"),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Showcase page for `checkbox`, `switch_toggle`, `radio_group`, `slider`, `progress_bar`, `select`, and `combobox`.
fn render_selection_controls_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let cb_hmr = @ui_reactive.use_signal(true)
  let cb_fmt = @ui_reactive.use_signal(false)
  let cb_locked = @ui_reactive.use_signal(true)
  let sw_spring = @ui_reactive.use_signal(true)
  let sw_glass = @ui_reactive.use_signal(false)
  let radio_backend = @ui_reactive.use_signal("wgpu")
  let radio_density = @ui_reactive.use_signal("default")
  let slider_val : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    (65.0 : Float),
  )
  let select_target = @ui_reactive.use_signal("native")
  let combo_pkg = @ui_reactive.use_signal("ui_widgets")
  let multi_pkgs : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "ui_dsl", "ui_widgets", "engine_core",
    ],
  )
  let cascader_path : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "kaguya", "engine", "d3d11",
    ],
  )

  let toggle_code =
    #|let hmr = @ui_reactive.use_signal(true)
    #|let spring = @ui_reactive.use_signal(true)
    #|@ui_widgets.checkbox(hmr, label="Preserve HMR state slots", test_id="cb-hmr")
    #|@ui_widgets.switch_toggle(spring, label="120Hz Spring Physics", test_id="sw-spring")
  let toggle_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "复选框与开关 Checkbox & Switch", "Checkbox & Switch Toggle",
    ),
    description=ci_pick(
      zh, "用于偏好设置与布尔开关，均支持空格/回车键盘切换与无障碍 Checked 状态。",
      "Interactive boolean settings list with keyboard Space/Enter toggling and A11y Checked semantics.",
    ),
    code=toggle_code,
    test_id="demo-checkbox-switch",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.checkbox(
          cb_hmr,
          label=ci_pick(
            zh, "保留 HMR 状态槽位", "Preserve HMR state slots",
          ),
          test_id="sel-demo-cb-hmr",
        ),
        @ui_widgets.checkbox(
          cb_fmt,
          label=ci_pick(zh, "保存时自动格式化", "Auto format on save"),
          test_id="sel-demo-cb-fmt",
        ),
        @ui_widgets.checkbox(
          cb_locked,
          label=ci_pick(
            zh, "只读安全策略（已禁用）", "Enforced safety policy (disabled)",
          ),
          disabled=true,
          test_id="sel-demo-cb-disabled",
        ),
        @ui_widgets.divider(),
        @ui_widgets.switch_toggle(
          sw_spring,
          label=ci_pick(zh, "120Hz 弹簧物理轨道", "120Hz Spring Physics"),
          test_id="sel-demo-sw-spring",
        ),
        @ui_widgets.switch_toggle(
          sw_glass,
          label=ci_pick(zh, "毛玻璃背景模糊", "FrostGlass Backdrop Blur"),
          test_id="sel-demo-sw-glass",
        ),
        ci_readout_chip(
          fn() {
            let mut active = 0
            if cb_hmr.get() {
              active = active + 1
            }
            if cb_fmt.get() {
              active = active + 1
            }
            if sw_spring.get() {
              active = active + 1
            }
            if sw_glass.get() {
              active = active + 1
            }
            if ctx.is_zh() {
              "已启用 \{active} / 4 项可配置开关"
            } else {
              "Enabled: \{active} / 4 editable options"
            }
          },
          test_id="sel-demo-toggle-summary",
        ),
      ])
    },
  )

  let radio_code =
    #|let backend = @ui_reactive.use_signal("wgpu")
    #|@ui_widgets.radio_group(
    #|  backend,
    #|  [("wgpu", "WebGPU / wgpu"), ("metal", "Metal"), ("gl", "OpenGL 3.3")],
    #|  direction=@ui_protocol.Direction::Column,
    #|  test_id="radio-backend",
    #|)
  let radio_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "单选组 Radio Group", "Radio Group"),
    description=ci_pick(
      zh, "支持 Column 纵向与 Row 横向两种布局方向，满足互斥选项配置。",
      "Mutually exclusive choices supporting both Column and Row directions.",
    ),
    code=radio_code,
    test_id="demo-radio-group",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        ci_text(
          ci_pick(
            zh, "纵向排列 (Direction::Column)", "Vertical (Direction::Column)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.radio_group(
          radio_backend,
          [
            ("wgpu", "wgpu (Cross-Platform)"),
            ("metal", "Metal (macOS)"),
            ("gl", "OpenGL 3.3 / GLES"),
          ],
          direction=@ui_protocol.Direction::Column,
          test_id="sel-demo-radio-col",
        ),
        @ui_widgets.divider(),
        ci_text(
          ci_pick(
            zh, "横向排列 (Direction::Row)", "Horizontal (Direction::Row)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.radio_group(
          radio_density,
          [
            ("compact", ci_pick(zh, "紧凑", "Compact")),
            ("default", ci_pick(zh, "默认", "Default")),
            ("relaxed", ci_pick(zh, "宽松", "Relaxed")),
          ],
          direction=@ui_protocol.Direction::Row,
          test_id="sel-demo-radio-row",
        ),
        ci_readout_chip(
          fn() {
            "backend=\{radio_backend.get()} · density=\{radio_density.get()}"
          },
          test_id="sel-demo-radio-readout",
        ),
      ])
    },
  )

  let slider_code =
    #|let pct = @ui_reactive.use_signal((65.0 : Float))
    #|@ui_widgets.slider(pct, min=0.0, max=100.0, step=5.0, width=220.0, label="Opacity", test_id="demo-slider")
    #|@ui_widgets.progress_bar(fn() { pct.get() }, max=100.0, width=220.0, height=10.0, test_id="demo-progress")
  let slider_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "滑块与联动进度条 Slider & Progress", "Slider & Linked Progress Bar",
    ),
    description=ci_pick(
      zh, "0..100 范围、步长 5 的受控滑块，与 progress_bar 共享同一 Signal 实时联动。",
      "Controlled 0..100 slider (step 5) sharing a single reactive Signal with a live progress_bar.",
    ),
    code=slider_code,
    test_id="demo-slider-progress",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.slider(
          slider_val,
          min=0.0,
          max=100.0,
          step=5.0,
          width=220.0,
          label=ci_pick(zh, "渲染质量权重", "Render Quality Weight"),
          test_id="sel-demo-slider",
        ),
        @ui_widgets.progress_bar(
          fn() { slider_val.get() },
          max=100.0,
          width=220.0,
          height=10.0,
          label=ci_pick(zh, "当前进度", "Linked Progress"),
          test_id="sel-demo-progress",
        ),
        @ui_dsl.row(
          gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            ci_readout_chip(
              fn() {
                let iv = (slider_val.get() + (0.5 : Float)).to_int()
                "\{iv}%"
              },
              tone=CiTone::Accent,
              test_id="sel-demo-slider-pct",
            ),
            @ui_widgets.button(
              "0%",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="sel-demo-slider-0",
              on_click=fn() { slider_val.set((0.0 : Float)) },
            ),
            @ui_widgets.button(
              "50%",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="sel-demo-slider-50",
              on_click=fn() { slider_val.set((50.0 : Float)) },
            ),
            @ui_widgets.button(
              "100%",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="sel-demo-slider-100",
              on_click=fn() { slider_val.set((100.0 : Float)) },
            ),
          ],
        ),
      ])
    },
  )

  let select_code =
    #|let target = @ui_reactive.use_signal("native")
    #|@ui_widgets.select(target, [("native", "Native AOT"), ("js", "JS / V8"), ("wasm-gc", "Wasm-GC")], test_id="demo-select")
    #|let pkg = @ui_reactive.use_signal("ui_widgets")
    #|@ui_widgets.combobox(pkg, [("ui_dsl", "ui_dsl"), ("ui_widgets", "ui_widgets"), ("ui_form", "ui_form")], placeholder="Search...", test_id="demo-combobox")
  let select_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "下拉选择与可搜索组合框 Select & Combobox", "Select & Combobox",
    ),
    description=ci_pick(
      zh, "select 提供标准下拉菜单，combobox 附带实时关键字过滤列表。",
      "select provides a standard dropdown menu while combobox adds instant keyword filtering.",
    ),
    code=select_code,
    test_id="demo-select-combobox",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        ci_text(
          ci_pick(zh, "编译目标 (select)", "Compile Target (select)"),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.select(
          select_target,
          [
            ("native", "Native AOT (Zero Bloat)"),
            ("js", "JS / V8 Dev HMR"),
            ("wasm-gc", "WebAssembly GC"),
          ],
          placeholder=ci_pick(zh, "选择目标平台...", "Choose target..."),
          width=240.0,
          test_id="sel-demo-select",
          on_change=fn(v) {
            ctx.notify("Target: \{v}", variant=@ui_widgets.ToastVariant::Info)
          },
        ),
        ci_text(
          ci_pick(zh, "搜索包名 (combobox)", "Search Package (combobox)"),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.combobox(
          combo_pkg,
          [
            ("ui_dsl", "ui_dsl — Declarative Layout Tree"),
            ("ui_widgets", "ui_widgets — Desktop Component Kit"),
            ("ui_form", "ui_form — Reactive Form Validation"),
            ("ui_router", "ui_router — Typed ADT Routing"),
            ("ui_mcp", "ui_mcp — AI-Native MCP Server"),
          ],
          placeholder=ci_pick(zh, "输入过滤包名...", "Filter packages..."),
          test_id="sel-demo-combobox",
        ),
        ci_readout_chip(
          fn() { "target=\{select_target.get()} · pkg=\{combo_pkg.get()}" },
          test_id="sel-demo-dropdown-readout",
        ),
      ])
    },
  )

  let multi_select_code =
    #|let pkgs = @ui_reactive.use_signal(["ui_dsl", "ui_widgets", "engine_core"])
    #|@ui_widgets.multi_select(
    #|  pkgs,
    #|  [("ui_dsl", "ui_dsl"), ("ui_reactive", "ui_reactive"), ("ui_widgets", "ui_widgets"), ("engine_core", "engine_core")],
    #|  searchable=true,
    #|  max_tag_count=2,
    #|  width=260.0,
    #|  test_id="demo-multi-select",
    #|)
  let multi_select_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "多选下拉标签 multi_select (搜索 + 标签折叠)", "Multi-Select (Searchable & Removable Tags)",
    ),
    description=ci_pick(
      zh, "支持弹出层实时搜索过滤、可独立移除的标签胶囊、超出 max_tag_count=2 时自动折叠为 +N 计数徽章及一键清空。",
      "Searchable multi-select popover with removable tag pills, automatic +N overflow badge beyond max_tag_count=2, and one-click clear-all.",
    ),
    code=multi_select_code,
    test_id="demo-multi-select",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.multi_select(
          multi_pkgs,
          [
            ("ui_dsl", "ui_dsl"),
            ("ui_reactive", "ui_reactive"),
            ("ui_widgets", "ui_widgets"),
            ("ui_table", "ui_table"),
            ("ui_form", "ui_form"),
            ("engine_core", "engine_core"),
            ("ui_mcp", "ui_mcp"),
          ],
          placeholder=ci_pick(
            zh, "选择或搜索包...", "Select or filter packages...",
          ),
          searchable=true,
          max_tag_count=2,
          width=260.0,
          test_id="sel-demo-multi-select",
          on_change=fn(items) {
            ctx.message(
              ci_pick(
                ctx.is_zh_peek(),
                "已选 \{items.length()} 个模块",
                "Selected \{items.length()} package(s)",
              ),
              variant=@ui_widgets.ToastVariant::Info,
            )
          },
        ),
        ci_wrap_row(
          [
            @ui_widgets.button(
              ci_pick(zh, "选中 4 项 (+2)", "Select 4 (+2)"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="sel-demo-multi-4",
              on_click=fn() {
                multi_pkgs.set([
                  "ui_dsl", "ui_widgets", "ui_table", "engine_core",
                ])
              },
            ),
            @ui_widgets.button(
              ci_pick(zh, "清空", "Clear"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="sel-demo-multi-clear",
              on_click=fn() { multi_pkgs.set([]) },
            ),
          ],
          gap=8.0,
        ),
        ci_readout_chip(
          fn() {
            let cur = multi_pkgs.get()
            if cur.is_empty() {
              if ctx.is_zh() {
                "当前未选中任何项"
              } else {
                "Selected: (none)"
              }
            } else {
              let joined = ci_join_strings(cur, ", ")
              if ctx.is_zh() {
                "已选 (\{cur.length()})：\{joined}"
              } else {
                "Selected (\{cur.length()}): \{joined}"
              }
            }
          },
          tone=CiTone::Accent,
          test_id="sel-demo-multi-readout",
        ),
      ])
    },
  )

  let cascader_options : Array[@ui_widgets.CascaderOption] = [
    @ui_widgets.CascaderOption::new(value="kaguya", label="Kaguya", children=[
      @ui_widgets.CascaderOption::new(value="engine", label="Engine", children=[
        @ui_widgets.CascaderOption::new(value="d3d11", label="D3D11"),
        @ui_widgets.CascaderOption::new(value="metal", label="Metal"),
        @ui_widgets.CascaderOption::new(value="vulkan", label="Vulkan"),
        @ui_widgets.CascaderOption::new(value="opengl", label="OpenGL 3.3"),
      ]),
      @ui_widgets.CascaderOption::new(value="widgets", label="Widgets", children=[
        @ui_widgets.CascaderOption::new(value="form", label="Form"),
        @ui_widgets.CascaderOption::new(value="data", label="Data Display"),
        @ui_widgets.CascaderOption::new(value="overlay", label="Overlay"),
      ]),
      @ui_widgets.CascaderOption::new(value="ai", label="AI-Native", children=[
        @ui_widgets.CascaderOption::new(value="mcp", label="MCP Server"),
        @ui_widgets.CascaderOption::new(value="genui", label="Dynamic UI"),
      ]),
    ]),
    @ui_widgets.CascaderOption::new(value="targets", label="Targets", children=[
      @ui_widgets.CascaderOption::new(value="native", label="Native AOT"),
      @ui_widgets.CascaderOption::new(value="v8", label="Dev V8 HMR"),
      @ui_widgets.CascaderOption::new(
        value="wasm",
        label="Wasm-GC (Preview)",
        disabled=true,
      ),
    ]),
  ]

  let cascader_code =
    #|let path = @ui_reactive.use_signal(["kaguya", "engine", "d3d11"])
    #|let options = [
    #|  @ui_widgets.CascaderOption::new(value="kaguya", label="Kaguya", children=[
    #|    @ui_widgets.CascaderOption::new(value="engine", label="Engine", children=[
    #|      @ui_widgets.CascaderOption::new(value="d3d11", label="D3D11"),
    #|      @ui_widgets.CascaderOption::new(value="metal", label="Metal"),
    #|    ]),
    #|    @ui_widgets.CascaderOption::new(value="widgets", label="Widgets", children=[
    #|      @ui_widgets.CascaderOption::new(value="form", label="Form"),
    #|    ]),
    #|  ]),
    #|]
    #|@ui_widgets.cascader(path, options, separator=" / ", clearable=true, width=260.0)
  let cascader_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "级联选择器 cascader", "Hierarchical Cascader"),
    description=ci_pick(
      zh, "多列联动层级菜单（如 Kaguya / Engine / D3D11、Kaguya / Widgets / Form），点击父级展开子列、点击叶子节点提交并回显完整面包屑路径，支持禁用项与一键清空。",
      "Multi-column hierarchical selector (e.g. Kaguya / Engine / D3D11, Kaguya / Widgets / Form) with expandable child panes, disabled entries, breadcrumb path display, and clear button.",
    ),
    code=cascader_code,
    test_id="demo-cascader",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.cascader(
          cascader_path,
          cascader_options,
          separator=" / ",
          placeholder=ci_pick(
            zh, "请选择层级路径...", "Select hierarchy path...",
          ),
          clearable=true,
          width=260.0,
          test_id="sel-demo-cascader",
          on_change=fn(p) {
            let joined = ci_join_strings(p, " / ")
            ctx.message(
              ci_pick(
                ctx.is_zh_peek(),
                "级联路径：\{joined}",
                "Cascader path: \{joined}",
              ),
              variant=@ui_widgets.ToastVariant::Success,
            )
          },
        ),
        ci_wrap_row(
          [
            @ui_widgets.button(
              "Engine / D3D11",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="sel-demo-cascader-d3d11",
              on_click=fn() { cascader_path.set(["kaguya", "engine", "d3d11"]) },
            ),
            @ui_widgets.button(
              "Widgets / Form",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="sel-demo-cascader-form",
              on_click=fn() { cascader_path.set(["kaguya", "widgets", "form"]) },
            ),
            @ui_widgets.button(
              ci_pick(zh, "清空", "Clear"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="sel-demo-cascader-clear",
              on_click=fn() { cascader_path.set([]) },
            ),
          ],
          gap=8.0,
        ),
        ci_readout_chip(
          fn() {
            let cur = cascader_path.get()
            if cur.is_empty() {
              if ctx.is_zh() {
                "当前路径：未选择"
              } else {
                "Path: (empty)"
              }
            } else {
              let joined = ci_join_strings(cur, " / ")
              "path=[\{joined}]"
            }
          },
          test_id="sel-demo-cascader-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(
    ctx,
    title=ci_pick(zh, "选择控件核心 API", "Selection Controls API"),
    [
      (
        "checkbox / switch_toggle",
        "(Signal[Bool], label?, disabled?, test_id?, on_change?)",
        "disabled=false",
        ci_pick(
          zh, "布尔受控复选框与滑动开关", "Controlled boolean checkbox and switch toggle",
        ),
      ),
      (
        "radio_group",
        "(Signal[String], Array[(String, String)], direction?, disabled?, ...)",
        "direction=Column",
        ci_pick(
          zh, "互斥单选组，支持 Column 或 Row 排列", "Mutually exclusive radio group in Column or Row layout",
        ),
      ),
      (
        "slider",
        "(Signal[Float], min?, max?, step?, width?, label?, disabled?, ...)",
        "0..100, step=1.0",
        ci_pick(
          zh, "连续/步进范围滑块，支持键盘方向键调节", "Range slider with pointer drag and keyboard stepping",
        ),
      ),
      (
        "progress_bar",
        "(() -> Float, max?, width?, height?, label?, test_id?)",
        "max=100, h=8.0",
        ci_pick(
          zh, "细粒度响应式进度条，接受无参取值闭包", "Reactive progress bar driven by a getter closure",
        ),
      ),
      (
        "select / combobox",
        "(Signal[String], Array[(String, String)], placeholder?, width?, ...)",
        "width=220.0",
        ci_pick(
          zh, "标准下拉单选与带实时过滤的组合框", "Dropdown single-option selector and searchable combobox",
        ),
      ),
      (
        "multi_select",
        "(Signal[Array[String]], options, searchable?, max_tag_count?, width?, ...)",
        "searchable=true, max_tag_count=3",
        ci_pick(
          zh, "多选下拉器，支持搜索过滤、可移除标签胶囊与 +N 折叠",
          "Multi-select popover with live search, removable tag pills, and +N overflow",
        ),
      ),
      (
        "cascader",
        "(Signal[Array[String]], Array[CascaderOption], separator?, clearable?, width?, ...)",
        "separator=\" / \"",
        ci_pick(
          zh, "多级联动级联选择器，展示完整路径面包屑并支持禁用项",
          "Multi-column hierarchical cascader with breadcrumb display and disabled entries",
        ),
      ),
    ],
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(
          zh, "选择控件 Selection Controls", "Selection Controls",
        ),
        subtitle=ci_pick(
          zh, "涵盖布尔开关、单选组、范围滑块、下拉单选、多选标签与多列级联选择器，全部具备键盘无障碍与受控信号绑定。",
          "Boolean toggles, radio groups, range sliders, dropdowns, searchable multi-select, and hierarchical cascader with full keyboard accessibility.",
        ),
        badge="ui_widgets",
        test_id="page-header-selection-controls",
      ),
      @chrome.demo_grid([
        toggle_card, radio_card, slider_card, select_card, multi_select_card, cascader_card,
      ]),
      api,
    ],
    test_id="page-comp-selection-controls",
  )

  let toc : Array[(String, String)] = [
    ("checkbox-switch", "Checkbox & Switch"),
    ("radio-group", "Radio Group"),
    ("slider", "Slider & Progress"),
    ("select-combobox", "Select & Combobox"),
    ("multi-select", ci_pick(zh, "多选 multi_select", "Multi-Select")),
    ("cascader", ci_pick(zh, "级联选择 cascader", "Cascader")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Showcase page for `date_picker`, `color_picker`, `pin_input`, `tag_input`, and `file_dropzone`.
fn render_pickers_dropzone_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let date_sig = @ui_reactive.use_signal("2026-08-15")
  let time_sig = @ui_reactive.use_signal("09:30:00")
  let dt_sig = @ui_reactive.use_signal("2026-08-15 09:30:00")
  let color_sig = @ui_reactive.use_signal(
    @ui_dsl.use_theme_peek().accent_primary,
  )
  let hex_color_sig = @ui_reactive.use_signal("#18A058CC")
  let rate_val = @ui_reactive.use_signal(4.5)
  let upload_files : @ui_reactive.Signal[Array[@ui_widgets.UploadFileItem]] = @ui_reactive.use_signal([
      @ui_widgets.UploadFileItem::new(
        id="u1",
        name="kaguya_studio_v0.1.exe",
        size_bytes=14820400L,
        progress=1.0,
        status=@ui_widgets.UploadFileStatus::Done,
      ),
      @ui_widgets.UploadFileItem::new(
        id="u2",
        name="shader_atlas_4k.png",
        size_bytes=4291200L,
        progress=0.64,
        status=@ui_widgets.UploadFileStatus::Uploading,
      ),
      @ui_widgets.UploadFileItem::new(
        id="u3",
        name="corrupted_trace.bin",
        size_bytes=819200L,
        progress=0.35,
        status=@ui_widgets.UploadFileStatus::Error,
        error_msg="Checksum mismatch (CRC32)",
      ),
    ],
  )
  let upload_seq : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(4)
  let pin4_sig = @ui_reactive.use_signal("42")
  let pin6_sig = @ui_reactive.use_signal("128")
  let tags_sig : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
    "moonbit", "kaguya", "120hz",
  ])
  let files_sig : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
    "studio_banner.svg",
  ])
  let sample_idx : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)

  let date_code =
    #|let date_val = @ui_reactive.use_signal("2026-08-15")
    #|let time_val = @ui_reactive.use_signal("09:30:00")
    #|let dt_val = @ui_reactive.use_signal("2026-08-15 09:30:00")
    #|// DatePickerMode: Date | Time | DateTime
    #|@ui_widgets.date_picker(date_val, test_id="picker-date", on_change=fn(d) { ... })
    #|@ui_widgets.time_picker(time_val, test_id="picker-time", on_change=fn(t) { ... })
    #|@ui_widgets.datetime_picker(dt_val, test_id="picker-datetime", on_change=fn(dt) { ... })
  let date_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "日期与时间选择器 Date / Time / DateTimePicker", "Date, Time & DateTime Pickers",
    ),
    description=ci_pick(
      zh, "Naive UI 风格悬浮卡片选择器：支持日历网格（date_picker）、三列滚动时分秒（time_picker）与组合面板（datetime_picker），自动视口防溢出并支持点击外部关闭。",
      "Naive UI-style floating popup card pickers: calendar grid (`date_picker`), 3-column scrollable `HH:MM:SS` (`time_picker`), and combined `datetime_picker` with viewport clamping and click-outside dismissal.",
    ),
    code=date_code,
    test_id="demo-date-picker-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=4.0, children=[
          ci_text(
            ci_pick(
              zh, "日期选择 date_picker (DatePickerMode::Date)", "Date Picker (DatePickerMode::Date)",
            ),
            size=12.0,
            weight=@ui_protocol.FontWeight::Medium,
            tone=CiTone::Secondary,
          ),
          @ui_widgets.date_picker(
            date_sig,
            placeholder="YYYY-MM-DD",
            width=@ui_protocol.Size::Fill,
            test_id="picker-demo-date",
            on_change=fn(d) {
              ctx.message(
                ci_pick(
                  ctx.is_zh_peek(),
                  "已选择日期：\{d}",
                  "Selected date: \{d}",
                ),
                variant=@ui_widgets.ToastVariant::Success,
              )
            },
          ),
        ]),
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=4.0, children=[
          ci_text(
            ci_pick(
              zh, "时间选择 time_picker (DatePickerMode::Time)", "Time Picker (DatePickerMode::Time)",
            ),
            size=12.0,
            weight=@ui_protocol.FontWeight::Medium,
            tone=CiTone::Secondary,
          ),
          @ui_widgets.time_picker(
            time_sig,
            placeholder="HH:MM:SS",
            width=@ui_protocol.Size::Fill,
            test_id="picker-demo-time",
            on_change=fn(t) {
              ctx.message(
                ci_pick(
                  ctx.is_zh_peek(),
                  "已选择时间：\{t}",
                  "Selected time: \{t}",
                ),
                variant=@ui_widgets.ToastVariant::Info,
              )
            },
          ),
        ]),
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=4.0, children=[
          ci_text(
            ci_pick(
              zh, "日期时间选择 datetime_picker (DatePickerMode::DateTime)",
              "DateTime Picker (DatePickerMode::DateTime)",
            ),
            size=12.0,
            weight=@ui_protocol.FontWeight::Medium,
            tone=CiTone::Secondary,
          ),
          @ui_widgets.datetime_picker(
            dt_sig,
            placeholder="YYYY-MM-DD HH:MM:SS",
            width=@ui_protocol.Size::Fill,
            test_id="picker-demo-datetime",
            on_change=fn(dt) {
              ctx.message(
                ci_pick(
                  ctx.is_zh_peek(),
                  "已选择日期时间：\{dt}",
                  "Selected datetime: \{dt}",
                ),
                variant=@ui_widgets.ToastVariant::Success,
              )
            },
          ),
        ]),
        ci_wrap_row([
          @ui_widgets.button(
            "2026-08-15",
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="picker-demo-date-p1",
            on_click=fn() {
              date_sig.set("2026-08-15")
              time_sig.set("09:30:00")
              dt_sig.set("2026-08-15 09:30:00")
            },
          ),
          @ui_widgets.button(
            "2026-10-01 18:00:00",
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="picker-demo-date-p2",
            on_click=fn() {
              date_sig.set("2026-10-01")
              time_sig.set("18:00:00")
              dt_sig.set("2026-10-01 18:00:00")
            },
          ),
          @ui_widgets.button(
            ci_pick(zh, "清空", "Clear"),
            variant=@ui_widgets.ButtonVariant::Ghost,
            test_id="picker-demo-date-clear",
            on_click=fn() {
              date_sig.set("")
              time_sig.set("")
              dt_sig.set("")
            },
          ),
        ]),
        ci_readout_chip(
          fn() {
            let fmt = fn(v : String) -> String {
              if v.is_empty() {
                "—"
              } else {
                v
              }
            }
            let d = fmt(date_sig.get())
            let t = fmt(time_sig.get())
            let dt = fmt(dt_sig.get())
            if ctx.is_zh() {
              "日期：\{d} · 时间：\{t} · 日期时间：\{dt}"
            } else {
              "Date: \{d} · Time: \{t} · DateTime: \{dt}"
            }
          },
          tone=CiTone::Accent,
          test_id="picker-demo-date-readout",
        ),
      ])
    },
  )

  let color_code =
    #|let picked = @ui_reactive.use_signal(@ui_dsl.use_theme_peek().accent_primary)
    #|@ui_widgets.color_picker(
    #|  picked,
    #|  show_hex_input=true,
    #|  test_id="demo-color-picker",
    #|)
  let color_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "颜色选择器 color_picker", "Color Picker"),
    description=ci_pick(
      zh, "点击触发器展开预设色板与 Hex 双向输入框，右侧色块实时响应选中色彩。",
      "Click the trigger to open preset swatches and two-way Hex input, synced live with the swatch preview.",
    ),
    code=color_code,
    test_id="demo-color-picker-card",
    fn() {
      let t0 = @ui_dsl.use_theme_peek()
      let presets : Array[@ui_protocol.Color] = [
        t0.accent_primary,
        t0.success,
        t0.warning,
        t0.danger,
        @ui_protocol.Color::hex(@core.StudioPreset::Emerald.accent_hex(true)),
        @ui_protocol.Color::hex(@core.StudioPreset::Ocean.accent_hex(true)),
        @ui_protocol.Color::hex(@core.StudioPreset::Violet.accent_hex(true)),
        @ui_protocol.Color::hex(@core.StudioPreset::Amber.accent_hex(true)),
      ]
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          gap=14.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.color_picker(
              color_sig,
              presets~,
              show_hex_input=true,
              test_id="picker-demo-color",
              on_change=fn(c) {
                ctx.notify(
                  "Color: \{ci_color_hex(c)}",
                  variant=@ui_widgets.ToastVariant::Info,
                )
              },
            ),
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.pad_xy(12.0, 8.0),
                @ui_dsl.gap(10.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
                @ui_dsl.border_dyn(fn() {
                  (1.0, @ui_dsl.use_theme().border_subtle)
                }),
                @ui_dsl.animate(@ui_dsl.theme_transition()),
              ]),
              children=[
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(28.0),
                    @ui_dsl.h(28.0),
                    @ui_dsl.radius(6.0),
                    @ui_dsl.bg_dyn(fn() { color_sig.get() }),
                    @ui_dsl.border_dyn(fn() {
                      (1.0, @ui_dsl.use_theme().border_strong)
                    }),
                    @ui_dsl.animate(@ui_protocol.Transition::snappy()),
                  ]),
                  test_id="picker-demo-color-swatch",
                ),
                ci_text_dyn(
                  fn() { ci_color_hex(color_sig.get()) },
                  size=13.0,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  test_id="picker-demo-color-hex",
                ),
              ],
            ),
          ],
        ),
      ])
    },
  )

  let pin_code =
    #|let code4 = @ui_reactive.use_signal("")
    #|let otp6 = @ui_reactive.use_signal("")
    #|@ui_widgets.input_otp(code4, length=4, mask=false, on_complete=fn(v) { ... }, test_id="pin-4")
    #|@ui_widgets.input_otp(otp6, length=6, mask=true, on_complete=fn(v) { ... }, test_id="pin-6")
  let pin_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "验证码输入 InputOtp / pin_input", "OTP & PIN Input (input_otp)",
    ),
    description=ci_pick(
      zh, "点击任意格子直接键盘输入，支持退格、左右方向键与 Ctrl+V 粘贴；支持 4 位明文与 6 位掩码 OTP，录满自动触发 on_complete。",
      "Click any cell to type directly with Backspace, Left/Right arrows, and Ctrl+V paste; 4-digit clear and 6-digit masked OTP trigger on_complete automatically.",
    ),
    code=pin_code,
    test_id="demo-pin-input-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        ci_text(
          ci_pick(
            zh, "点击任意格子直接键盘输入，支持退格、左右方向键与 Ctrl+V 粘贴",
            "Click any cell to type directly — supports Backspace, Left/Right arrows, and Ctrl+V paste",
          ),
          size=12.0,
          tone=CiTone::Muted,
        ),
        ci_text(
          ci_pick(
            zh, "4 位验证码 (mask=false)", "4-Digit Code (mask=false)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.input_otp(
          pin4_sig,
          length=4,
          mask=false,
          test_id="picker-demo-pin4",
          on_complete=fn(code) {
            ctx.message(
              ci_pick(
                ctx.is_zh_peek(),
                "4 位验证码已完成：\{code}",
                "4-digit OTP complete: \{code}",
              ),
              variant=@ui_widgets.ToastVariant::Success,
            )
          },
        ),
        ci_text(
          ci_pick(
            zh, "6 位掩码 OTP (mask=true)", "6-Digit Masked OTP (mask=true)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.input_otp(
          pin6_sig,
          length=6,
          mask=true,
          test_id="picker-demo-pin6",
          on_complete=fn(_) {
            ctx.message(
              ci_pick(
                ctx.is_zh_peek(),
                "6 位掩码 OTP 验证完成",
                "6-digit masked OTP completed",
              ),
              variant=@ui_widgets.ToastVariant::Success,
            )
          },
        ),
        ci_wrap_row([
          ci_readout_chip(
            fn() {
              let p4 = pin4_sig.get()
              let p4_shown = if p4.is_empty() { "—" } else { p4 }
              "OTP4=\{p4_shown} · OTP6=\{pin6_sig.get().length()}/6"
            },
            tone=CiTone::Accent,
            test_id="picker-demo-pin-readout",
          ),
          @ui_widgets.button(
            ci_pick(zh, "填充示例", "Fill Demo"),
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="picker-demo-pin-fill",
            on_click=fn() {
              pin4_sig.set("2026")
              pin6_sig.set("849201")
              ctx.message(
                ci_pick(
                  ctx.is_zh_peek(),
                  "已填充示例验证码",
                  "Sample OTP codes filled",
                ),
                variant=@ui_widgets.ToastVariant::Info,
              )
            },
          ),
          @ui_widgets.button(
            ci_pick(zh, "清空", "Clear"),
            variant=@ui_widgets.ButtonVariant::Ghost,
            test_id="picker-demo-pin-clear",
            on_click=fn() {
              pin4_sig.set("")
              pin6_sig.set("")
            },
          ),
        ]),
      ])
    },
  )

  let tag_drop_code =
    #|let tags = @ui_reactive.use_signal(["moonbit", "kaguya"])
    #|@ui_widgets.tag_input(tags, placeholder="Add tag...", test_id="demo-tags")
    #|let files = @ui_reactive.use_signal([])
    #|@ui_widgets.file_dropzone(
    #|  files,
    #|  accept_extensions=[".mbt", ".svg", ".png"],
    #|  title="Drop source or asset files",
    #|  test_id="demo-dropzone",
    #|)
  let tag_drop_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "标签输入与文件拖放 Tag & FileDropzone", "Tag Input & File Dropzone",
    ),
    description=ci_pick(
      zh, "动态增删标签芯片，并在拖放区按扩展名白名单校验文件列表。",
      "Interactive tag chips paired with an extension-filtered desktop file dropzone.",
    ),
    code=tag_drop_code,
    test_id="demo-tag-dropzone-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.tag_input(
          tags_sig,
          placeholder=ci_pick(
            zh, "输入标签后回车...", "Add tag and press Enter...",
          ),
          test_id="picker-demo-tags",
        ),
        @ui_widgets.divider(),
        @ui_widgets.file_dropzone(
          files_sig,
          accept_extensions=[".mbt", ".svg", ".png"],
          title=ci_pick(
            zh, "拖放 .mbt / .svg / .png 文件至此", "Drop .mbt / .svg / .png files here",
          ),
          hint=ci_pick(
            zh, "支持多文件拖放，或点击下方按钮模拟添加文件",
            "Supports multi-file drop, or click below to simulate a file drop",
          ),
          multiple=true,
          test_id="picker-demo-dropzone",
          on_files=fn(accepted) {
            ctx.notify(
              "Accepted \{accepted.length()} file(s)",
              variant=@ui_widgets.ToastVariant::Success,
            )
          },
          on_rejected=fn(rejected) {
            ctx.notify(
              "Rejected \{rejected.length()} file(s)",
              variant=@ui_widgets.ToastVariant::Warning,
            )
          },
        ),
        ci_wrap_row([
          @ui_widgets.button(
            ci_pick(zh, "模拟拖入文件", "Simulate Drop"),
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="picker-demo-drop-sim",
            on_click=fn() {
              let samples = [
                "theme_tokens.mbt", "hero_logo.svg", "preview_2x.png",
              ]
              let i = sample_idx.peek() % samples.length()
              let next_name = samples[i]
              sample_idx.set(sample_idx.peek() + 1)
              files_sig.update(fn(arr) {
                let out : Array[String] = []
                let mut exists = false
                for item in arr {
                  if item == next_name {
                    exists = true
                  }
                  out.push(item)
                }
                if !exists {
                  out.push(next_name)
                }
                out
              })
            },
          ),
          @ui_widgets.button(
            ci_pick(zh, "清空列表", "Clear Files"),
            variant=@ui_widgets.ButtonVariant::Ghost,
            test_id="picker-demo-drop-clear",
            on_click=fn() { files_sig.set([]) },
          ),
          ci_readout_chip(
            fn() {
              let tc = tags_sig.get().length()
              let fc = files_sig.get().length()
              if ctx.is_zh() {
                "标签：\{tc} · 文件：\{fc}"
              } else {
                "Tags: \{tc} · Files: \{fc}"
              }
            },
            test_id="picker-demo-tag-file-count",
          ),
        ]),
      ])
    },
  )

  let hex_color_code =
    #|let hex = @ui_reactive.use_signal("#18A058CC")
    #|@ui_widgets.hex_color_picker(
    #|  hex,
    #|  show_alpha=true,
    #|  presets=["#18A058FF", "#2080F0FF", "#8A2BE2FF", "#F0A020FF", "#D03050FF"],
    #|  width=186.0,
    #|  test_id="demo-hex-color-picker",
    #|)
  let hex_color_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "HSV + Alpha 颜色选择器 hex_color_picker", "HSV + Alpha Color Picker (hex_color_picker)",
    ),
    description=ci_pick(
      zh, "Naive UI 完整取色器：内置二维拖拽 SV 饱和度/明度画布、彩虹色相滑条、Alpha 透明度滑条与精选色板，双向绑定 #RRGGBBAA 字符串。",
      "Full Naive UI-grade picker with draggable 2D SV canvas, rainbow Hue slider, Alpha channel slider, and curated presets bound to a #RRGGBBAA Signal[String].",
    ),
    code=hex_color_code,
    test_id="demo-hex-color-picker-card",
    fn() {
      let hex_presets : Array[String] = [
        "#18A058FF", "#2080F0FF", "#8A2BE2FF", "#F0A020FF", "#D03050FF", "#0EA5E9CC",
        "#10B98199", "#F43F5ECC",
      ]
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          gap=12.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.hex_color_picker(
              hex_color_sig,
              show_alpha=true,
              presets=hex_presets,
              width=186.0,
              test_id="picker-demo-hex-color",
              on_change=fn(hex) {
                ctx.message(
                  ci_pick(
                    ctx.is_zh_peek(),
                    "已更新颜色：\{hex}",
                    "Updated color: \{hex}",
                  ),
                  variant=@ui_widgets.ToastVariant::Info,
                )
              },
            ),
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.pad_xy(10.0, 6.0),
                @ui_dsl.gap(8.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
                @ui_dsl.border_dyn(fn() {
                  (1.0, @ui_dsl.use_theme().border_subtle)
                }),
                @ui_dsl.animate(@ui_dsl.theme_transition()),
              ]),
              children=[
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(24.0),
                    @ui_dsl.h(24.0),
                    @ui_dsl.radius(5.0),
                    @ui_dsl.bg_dyn(fn() {
                      match @ui_widgets.parse_hex_rgba(hex_color_sig.get()) {
                        Some(c) => c
                        None => @ui_dsl.use_theme().accent_primary
                      }
                    }),
                    @ui_dsl.border_dyn(fn() {
                      (1.0, @ui_dsl.use_theme().border_strong)
                    }),
                    @ui_dsl.animate(@ui_protocol.Transition::snappy()),
                  ]),
                  test_id="picker-demo-hex-swatch",
                ),
                ci_text_dyn(
                  fn() { hex_color_sig.get() },
                  size=12.5,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  test_id="picker-demo-hex-value",
                ),
              ],
            ),
          ],
        ),
        ci_wrap_row(
          [
            @ui_widgets.button(
              "Emerald 80%",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="picker-demo-hex-p1",
              on_click=fn() { hex_color_sig.set("#18A058CC") },
            ),
            @ui_widgets.button(
              "Ocean 100%",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="picker-demo-hex-p2",
              on_click=fn() { hex_color_sig.set("#2080F0FF") },
            ),
            @ui_widgets.button(
              "Violet 60%",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="picker-demo-hex-p3",
              on_click=fn() { hex_color_sig.set("#8A2BE299") },
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  let rate_code =
    #|let rating = @ui_reactive.use_signal(4.5)
    #|@ui_widgets.rate(
    #|  rating,
    #|  count=5,
    #|  allow_half=true,
    #|  allow_clear=true,
    #|  size=24.0,
    #|  test_id="demo-rate",
    #|)
  let rate_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "星级评分 rate (半星 + 再次点击清空)", "Star Rating rate (Half-Star & Clearable)",
    ),
    description=ci_pick(
      zh, "支持悬停半星预览（allow_half=true）、再次点击当前分值归零（allow_clear=true）、120Hz 弹簧缩放反馈以及方向键无障碍调节。",
      "Interactive star rating with left/right half-star hover preview (allow_half=true), click-again clear (allow_clear=true), 120Hz spring pop feedback, and keyboard Arrow keys.",
    ),
    code=rate_code,
    test_id="demo-rate-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          gap=12.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.rate(
              rate_val,
              count=5,
              allow_half=true,
              allow_clear=true,
              size=24.0,
              test_id="picker-demo-rate",
              on_change=fn(score) {
                ctx.message(
                  ci_pick(
                    ctx.is_zh_peek(),
                    "当前评分：\{score} / 5.0",
                    "Rated: \{score} / 5.0",
                  ),
                  variant=@ui_widgets.ToastVariant::Success,
                )
              },
            ),
            ci_readout_chip(
              fn() {
                let s = rate_val.get()
                if ctx.is_zh() {
                  "评分：\{s} / 5.0"
                } else {
                  "Score: \{s} / 5.0"
                }
              },
              tone=CiTone::Accent,
              test_id="picker-demo-rate-readout",
            ),
          ],
        ),
        ci_wrap_row(
          [
            @ui_widgets.button(
              "2.5 ★",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="picker-demo-rate-25",
              on_click=fn() { rate_val.set(2.5) },
            ),
            @ui_widgets.button(
              "4.5 ★",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="picker-demo-rate-45",
              on_click=fn() { rate_val.set(4.5) },
            ),
            @ui_widgets.button(
              "5.0 ★",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="picker-demo-rate-50",
              on_click=fn() { rate_val.set(5.0) },
            ),
            @ui_widgets.button(
              ci_pick(zh, "归零", "Clear"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="picker-demo-rate-clear",
              on_click=fn() { rate_val.set(0.0) },
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  let add_simulated_upload = fn() {
    let idx = upload_seq.peek()
    upload_seq.set(idx + 1)
    let mod3 = idx % 3
    let item = if mod3 == 0 {
      @ui_widgets.UploadFileItem::new(
        id="u\{idx}",
        name="build_bundle_\{idx}.tar.gz",
        size_bytes=6420480L,
        progress=0.48,
        status=@ui_widgets.UploadFileStatus::Uploading,
      )
    } else if mod3 == 1 {
      @ui_widgets.UploadFileItem::new(
        id="u\{idx}",
        name="design_tokens_\{idx}.json",
        size_bytes=128400L,
        progress=1.0,
        status=@ui_widgets.UploadFileStatus::Done,
      )
    } else {
      @ui_widgets.UploadFileItem::new(
        id="u\{idx}",
        name="oversized_dump_\{idx}.raw",
        size_bytes=52428800L,
        progress=0.22,
        status=@ui_widgets.UploadFileStatus::Error,
        error_msg="Exceeds 20 MB upload limit",
      )
    }
    upload_files.update(fn(arr) {
      let next = arr.copy()
      next.push(item)
      next
    })
    ctx.message(
      ci_pick(
        ctx.is_zh_peek(),
        "已添加示例上传文件：\{item.name}",
        "Added simulated upload: \{item.name}",
      ),
      variant=@ui_widgets.ToastVariant::Info,
    )
  }

  let upload_code =
    #|let files = @ui_reactive.use_signal([
    #|  @ui_widgets.UploadFileItem::new(id="u1", name="release.exe", size_bytes=14820400L, progress=1.0, status=@ui_widgets.UploadFileStatus::Done),
    #|  @ui_widgets.UploadFileItem::new(id="u2", name="atlas.png", size_bytes=4291200L, progress=0.64, status=@ui_widgets.UploadFileStatus::Uploading),
    #|  @ui_widgets.UploadFileItem::new(id="u3", name="trace.bin", size_bytes=819200L, progress=0.35, status=@ui_widgets.UploadFileStatus::Error, error_msg="CRC32 mismatch"),
    #|])
    #|@ui_widgets.upload_dropzone(
    #|  files,
    #|  title="Click or drag files to upload",
    #|  accept_hint="PNG / JSON / EXE up to 20 MB",
    #|  on_pick=fn() { ... },
    #|  on_remove=fn(id) { ... },
    #|)
  let upload_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "上传任务队列 upload_dropzone (Uploading / Done / Error)", "Upload Dropzone (Progress & Status Queue)",
    ),
    description=ci_pick(
      zh, "完整文件上传组件：内置可移除任务列表，直观呈现 Uploading 进度条、Done 成功态与 Error 错误提示，支持点击触发 on_pick 或下方按钮模拟上传。",
      "Production upload dropzone with removable file queue displaying Uploading progress bars, Done checkmarks, and Error states, plus simulated upload controls.",
    ),
    code=upload_code,
    test_id="demo-upload-dropzone-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.upload_dropzone(
          upload_files,
          title=ci_pick(
            zh, "点击或拖入文件至此上传", "Click or drag files here to upload",
          ),
          subtitle=ci_pick(
            zh, "点击区域将模拟添加一个队列任务，列表项支持单独移除",
            "Clicking this dropzone appends a simulated upload item; remove items individually below",
          ),
          accept_hint="PNG / JSON / EXE / TAR.GZ · max 20 MB",
          max_files=8,
          test_id="picker-demo-upload-dropzone",
          on_pick=add_simulated_upload,
          on_remove=fn(target_id) {
            upload_files.update(fn(arr) {
              let out : Array[@ui_widgets.UploadFileItem] = []
              for item in arr {
                if item.id != target_id {
                  out.push(item)
                }
              }
              out
            })
            ctx.message(
              ci_pick(
                ctx.is_zh_peek(),
                "已移除文件项 \{target_id}",
                "Removed upload item \{target_id}",
              ),
              variant=@ui_widgets.ToastVariant::Info,
            )
          },
          on_drop_paths=fn(paths) {
            for p in paths {
              let idx = upload_seq.peek()
              upload_seq.set(idx + 1)
              upload_files.update(fn(arr) {
                let next = arr.copy()
                next.push(
                  @ui_widgets.UploadFileItem::new(
                    id="drop-\{idx}",
                    name=p,
                    size_bytes=512000L,
                    progress=1.0,
                    status=@ui_widgets.UploadFileStatus::Done,
                  ),
                )
                next
              })
            }
          },
        ),
        ci_wrap_row(
          [
            @ui_widgets.button(
              ci_pick(zh, "添加示例文件", "Simulate Upload"),
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="picker-demo-upload-sim",
              on_click=add_simulated_upload,
            ),
            @ui_widgets.button(
              ci_pick(zh, "推进进度 +25%", "Advance Progress +25%"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="picker-demo-upload-advance",
              on_click=fn() {
                upload_files.update(fn(arr) {
                  let out : Array[@ui_widgets.UploadFileItem] = []
                  for item in arr {
                    if item.status == @ui_widgets.UploadFileStatus::Uploading {
                      let next_p = item.progress + (0.25 : Float)
                      if next_p >= (1.0 : Float) {
                        out.push({
                          ..item,
                          progress: (1.0 : Float),
                          status: @ui_widgets.UploadFileStatus::Done,
                        })
                      } else {
                        out.push({ ..item, progress: next_p, })
                      }
                    } else {
                      out.push(item)
                    }
                  }
                  out
                })
              },
            ),
            @ui_widgets.button(
              ci_pick(zh, "清空队列", "Clear Queue"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="picker-demo-upload-clear",
              on_click=fn() { upload_files.set([]) },
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  let api = @chrome.api_table(
    ctx,
    title=ci_pick(
      zh, "选择器、评分与上传 API", "Pickers, Rate & Upload API",
    ),
    [
      (
        "DatePickerMode",
        "Date | Time | DateTime",
        "Date",
        ci_pick(
          zh, "日期时间选择器弹窗模式（日历 / 三列时间 / 组合面板）",
          "Picker popup panel mode (calendar, 3-column time, or combined datetime)",
        ),
      ),
      (
        "date_picker / time_picker / datetime_picker",
        "(Signal[String], mode?, placeholder?, clearable?, width?, ...)",
        "mode=Date",
        ci_pick(
          zh, "Naive UI 风格悬浮日历与三列时分秒选择器，支持一键清除",
          "Naive UI-style floating calendar & 3-column time pickers with clear button",
        ),
      ),
      (
        "hex_color_picker",
        "(Signal[String], show_alpha?, presets?, disabled?, width?, on_change?)",
        "show_alpha=true, width=176",
        ci_pick(
          zh, "HSV 2D 画布 + 色相/透明度滑条 + 预设色板，绑定 #RRGGBBAA 字符串",
          "Full HSV 2D canvas + Hue/Alpha sliders + presets bound to #RRGGBBAA",
        ),
      ),
      (
        "color_picker",
        "(Signal[Color], presets?, show_hex_input?, on_change?, test_id?)",
        "show_hex_input=true",
        ci_pick(
          zh, "预设色板与 Hex 双向颜色选择器（Signal[Color]）", "Swatch popover and two-way Hex color picker (Signal[Color])",
        ),
      ),
      (
        "rate",
        "(Signal[Double], count?, allow_half?, allow_clear?, read_only?, size?, ...)",
        "count=5, allow_half=false",
        ci_pick(
          zh, "星级评分组件，支持半星预览、再次点击清空与键盘方向键调节",
          "Star rating supporting half-star hover preview, clear-on-reclick, and arrow keys",
        ),
      ),
      (
        "upload_dropzone",
        "(Signal[Array[UploadFileItem]], title?, accept_hint?, max_files?, on_pick?, on_remove?)",
        "max_files=None",
        ci_pick(
          zh, "带进度条与状态徽章（Pending/Uploading/Done/Error）的文件上传队列",
          "Upload dropzone with progress bars and status badges (Pending/Uploading/Done/Error)",
        ),
      ),
      (
        "input_otp / pin_input",
        "(Signal[String], length?, mask?, disabled?, on_change?, on_complete?, test_id?)",
        "length=6, mask=false",
        ci_pick(
          zh, "分格验证码/OTP 输入，支持任意格直输、退格、方向键与 Ctrl+V 粘贴",
          "Segmented OTP/PIN input with direct cell focus, Backspace, arrow keys, and Ctrl+V paste",
        ),
      ),
      (
        "tag_input / file_dropzone",
        "(Signal[Array[String]], ...)",
        "multiple=true",
        ci_pick(
          zh, "动态增删标签芯片与轻量扩展名过滤拖放区", "Dynamic tag chip input and extension-filtered file dropzone",
        ),
      ),
    ],
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(
          zh, "选择器、评分与上传 Pickers, Rate & Upload", "Pickers, Rate & Upload",
        ),
        subtitle=ci_pick(
          zh, "日期/时间悬浮选择器、HSV+Alpha 颜色选择器、半星评分 Rate、带进度条文件上传队列、分段验证码 InputOtp 以及标签拖放控件。",
          "Date/Time popup pickers, HSV+Alpha hex color picker, half-star Rate, progress-tracked Upload dropzone, InputOtp, and tag chips.",
        ),
        badge="ui_widgets",
        test_id="page-header-pickers-dropzone",
      ),
      @chrome.demo_grid([
        date_card, hex_color_card, rate_card, upload_card, color_card, pin_card,
        tag_drop_card,
      ]),
      api,
    ],
    test_id="page-comp-pickers-dropzone",
  )

  let toc : Array[(String, String)] = [
    (
      "date-picker",
      ci_pick(zh, "日期与时间选择器", "Date & Time Pickers"),
    ),
    ("hex-color-picker", "HSV + Alpha ColorPicker"),
    ("rate", ci_pick(zh, "星级评分 Rate", "Star Rating Rate")),
    ("upload-dropzone", ci_pick(zh, "上传队列 Upload", "Upload Dropzone")),
    ("color-picker", "Color Picker"),
    ("pin-input", ci_pick(zh, "验证码 InputOtp", "InputOtp / PIN")),
    ("tag-dropzone", "Tag & Dropzone"),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Showcase page for `@ui_form.use_form` reactive validation workflow.
fn render_form_validation_page(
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
    #|let bio = form.field("bio", "", validator=@ui_form.max_length(80))
    #|
    #|let user_input = username.bind_node(@ui_widgets.text_input(username.value, test_id="form-username"))
    #|// Validate & Submit:
    #|let _ = form.submit(fn() { ctx.notify("Registration submitted!") })
  let form_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "实时注册表单校验", "Live Registration Form Validation",
    ),
    description=ci_pick(
      zh, "基于 @ui_form.use_form() 统一协调字段校验、自动聚焦首个错误项、A11Y_STATE_INVALID 传播及脏状态追踪。",
      "Coordinate field validators, auto-focus on first invalid control, A11Y_STATE_INVALID semantics, and dirty tracking via @ui_form.use_form().",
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
      )
      let email_node = email.bind_node(
        @ui_widgets.text_input(
          email.value,
          placeholder="dev@kaguya.ui",
          width=@ui_protocol.Size::Fill,
          test_id="form-demo-email",
        ),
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
        // Live form status indicators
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
        // Username field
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
        // Email field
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
        // Bio field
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
        // Form actions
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
      "(Node) -> Node",
      "-",
      ci_pick(
        zh, "将字段错误绑定至节点，自动同步 A11Y_STATE_INVALID 与首错聚焦",
        "Attach node for automatic A11Y_STATE_INVALID and first-error focus",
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
      "required / min_length / max_length / email_format / compose_validators",
      "-",
      ci_pick(
        zh, "可组合的纯 MoonBit 内置字符串校验规则", "Composable pure MoonBit built-in string validators",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "表单校验 Form Validation", "Form Validation"),
        subtitle=ci_pick(
          zh, "零额外依赖的细粒度响应式表单引擎，内置规则组合、脏状态追踪与无障碍错误传播。",
          "Fine-grained reactive form controller with composable validators, dirty tracking, and accessible error propagation.",
        ),
        badge="ui_form",
        test_id="page-header-form-validation",
      ),
      @chrome.demo_grid([form_card], single_col=true),
      api,
    ],
    test_id="page-comp-form-validation",
  )

  let toc : Array[(String, String)] = [
    ("registration", ci_pick(zh, "实时注册表单", "Registration Form")),
    ("api", "ui_form API"),
  ]
  (page, toc)
}
