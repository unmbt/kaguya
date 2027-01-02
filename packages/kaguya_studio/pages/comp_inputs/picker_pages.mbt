///|
/// Dedicated showcase page for `@ui_widgets.date_picker`, `time_picker`, and `datetime_picker`.
fn render_date_picker_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let date_sig = @ui_reactive.use_signal("2026-08-15")
  let time_sig = @ui_reactive.use_signal("09:30:00")
  let dt_sig = @ui_reactive.use_signal("2026-08-15 09:30:00")
  let fixed_sig = @ui_reactive.use_signal("2026-12-31")
  let dis_sig = @ui_reactive.use_signal("2026-01-01")

  let date_code =
    #|let date_val = @ui_reactive.use_signal("2026-08-15")
    #|let time_val = @ui_reactive.use_signal("09:30:00")
    #|@ui_widgets.date_picker(date_val, placeholder="YYYY-MM-DD", width=@ui_protocol.Size::Fill)
    #|@ui_widgets.time_picker(time_val, placeholder="HH:MM:SS", width=@ui_protocol.Size::Fill)
  let date_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "日期与时间选择 (Date & Time)", "Date & Time Pickers",
    ),
    description=ci_pick(
      zh, "Naive UI 风格悬浮日历网格（date_picker）与三列滚动时分秒（time_picker），自动视口防溢出并支持点击外部关闭。",
      "Naive UI-style floating calendar grid (`date_picker`) and 3-column `HH:MM:SS` selector (`time_picker`) with viewport clamping and click-outside dismiss.",
    ),
    code=date_code,
    test_id="demo-date-picker-basic",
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
        ci_readout_chip(
          fn() {
            let d = if date_sig.get().is_empty() {
              "—"
            } else {
              date_sig.get()
            }
            let t = if time_sig.get().is_empty() {
              "—"
            } else {
              time_sig.get()
            }
            if ctx.is_zh() {
              "日期：\{d} · 时间：\{t}"
            } else {
              "Date: \{d} · Time: \{t}"
            }
          },
          tone=CiTone::Accent,
          test_id="picker-demo-date-readout",
        ),
      ])
    },
  )

  let dt_code =
    #|let dt_val = @ui_reactive.use_signal("2026-08-15 09:30:00")
    #|@ui_widgets.datetime_picker(dt_val, clearable=true, width=@ui_protocol.Size::Fill)
    #|@ui_widgets.date_picker(fixed, clearable=false, width=@ui_protocol.Size::Fill)
    #|@ui_widgets.date_picker(dis, disabled=true, width=@ui_protocol.Size::Fill)
  let dt_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "日期时间组合、可清空与禁用", "DateTime Mode, Clearable & Disabled",
    ),
    description=ci_pick(
      zh, "datetime_picker 组合日历与时分秒面板；支持 clearable=false 隐藏清空按钮与 disabled=true 禁用态。",
      "datetime_picker combines calendar and time columns; supports clearable=false and disabled=true states.",
    ),
    code=dt_code,
    test_id="demo-date-picker-datetime",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=4.0, children=[
          ci_text(
            ci_pick(
              zh, "日期时间 datetime_picker (DatePickerMode::DateTime)", "DateTime Picker (DatePickerMode::DateTime)",
            ),
            size=12.0,
            weight=@ui_protocol.FontWeight::Medium,
            tone=CiTone::Secondary,
          ),
          @ui_widgets.datetime_picker(
            dt_sig,
            placeholder="YYYY-MM-DD HH:MM:SS",
            clearable=true,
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
        ci_wrap_row(
          [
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
          ],
          gap=8.0,
        ),
        @ui_widgets.divider(),
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=4.0, children=[
          ci_text(
            ci_pick(
              zh, "不可清空 (clearable=false)", "Non-Clearable (clearable=false)",
            ),
            size=12.0,
            weight=@ui_protocol.FontWeight::Medium,
            tone=CiTone::Secondary,
          ),
          @ui_widgets.date_picker(
            fixed_sig,
            clearable=false,
            width=@ui_protocol.Size::Fill,
            test_id="picker-demo-date-noclear",
          ),
        ]),
        @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=4.0, children=[
          ci_text(
            ci_pick(zh, "禁用态 (disabled=true)", "Disabled (disabled=true)"),
            size=12.0,
            weight=@ui_protocol.FontWeight::Medium,
            tone=CiTone::Secondary,
          ),
          @ui_widgets.date_picker(
            dis_sig,
            disabled=true,
            width=@ui_protocol.Size::Fill,
            test_id="picker-demo-date-disabled",
          ),
        ]),
      ])
    },
  )

  let range_dates : @ui_reactive.Signal[(String, String)] = @ui_reactive.use_signal(
    ("2026-06-01", "2026-06-15"),
  )
  let range_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "日期范围、快捷预设与禁用日期", "DateRangePicker, Shortcuts & Disabled Dates",
    ),
    description=ci_pick(
      zh, "使用 date_range_picker 选择起止区间，支持快捷选项 shortcuts 与 is_date_disabled 禁用逻辑。",
      "Paired date_range_picker with preset shortcuts and is_date_disabled predicate.",
    ),
    code=(
      #|@ui_widgets.date_range_picker(
      #|  range_sig,
      #|  shortcuts=[("Next 7 Days", ("2026-06-01", "2026-06-08"))],
      #|  is_date_disabled=fn(_y, _m, d) { d % 7 == 0 },
      #|)
    ),
    test_id="demo-date-range",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.date_range_picker(
          range_dates,
          today=(2026, 6, 1),
          shortcuts=[
            (
              ci_pick(zh, "未来 7 天", "Next 7 Days"),
              ("2026-06-01", "2026-06-08"),
            ),
            (
              ci_pick(zh, "六月整月", "Full June"),
              ("2026-06-01", "2026-06-30"),
            ),
          ],
          is_date_disabled=fn(_y, _m, d) { d == 13 || d == 27 },
          test_id="picker-demo-date-range",
        ),
        ci_readout_chip(
          fn() {
            let (s, e) = range_dates.get()
            "\{s}  ~  \{e}"
          },
          tone=CiTone::Accent,
        ),
      ])
    },
  )

  let api = @chrome.api_table(
    ctx,
    title="date_picker, date_range_picker & datetime_picker API",
    [
      (
        "value",
        "Signal[String]",
        "-",
        ci_pick(
          zh, "受控格式化字符串信号（YYYY-MM-DD / HH:MM:SS / YYYY-MM-DD HH:MM:SS）",
          "Controlled formatted date/time string signal",
        ),
      ),
      (
        "mode",
        "DatePickerMode",
        "Date",
        ci_pick(
          zh, "仅 date_picker：Date | Time | DateTime", "date_picker only: Date | Time | DateTime",
        ),
      ),
      (
        "placeholder",
        "String",
        "\"YYYY-MM-DD\"",
        ci_pick(zh, "空值占位文案", "Placeholder shown when empty"),
      ),
      (
        "clearable / disabled",
        "Bool",
        "true / false",
        ci_pick(
          zh, "是否显示一键清空按钮或禁用交互", "Toggle clear button or disabled state",
        ),
      ),
      (
        "width",
        "Size",
        "Size::Px(220.0)",
        ci_pick(zh, "输入框宽度约束", "Trigger width constraint"),
      ),
      (
        "on_change",
        "(String) -> Unit",
        "fn(_) {}",
        ci_pick(
          zh, "日期或时间变更回调", "Callback invoked when selection changes",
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
    ],
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "日期选择 DatePicker", "DatePicker"),
        subtitle=ci_pick(
          zh, "Naive UI 风格悬浮日历网格、三列时分秒与日期时间组合选择器，支持一键清空与禁用态。",
          "Naive UI-style floating calendar grid, 3-column time picker, and combined datetime selector with clearable and disabled states.",
        ),
        badge="ui_widgets",
        test_id="page-header-date-picker",
      ),
      @chrome.demo_grid([date_card, dt_card, range_card]),
      api,
    ],
    test_id="page-comp-date-picker",
  )

  let toc : Array[(String, String)] = [
    ("date-time", ci_pick(zh, "日期与时间选择", "Date & Time")),
    ("datetime", ci_pick(zh, "日期时间与状态", "DateTime & States")),
    (
      "range",
      ci_pick(
        zh, "日期范围、快捷预设与禁用日期", "DateRangePicker, Shortcuts & Disabled Dates",
      ),
    ),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.hex_color_picker` and `@ui_widgets.color_picker`
/// (all 9 Naive UI non-native ColorPicker demos).
fn render_color_picker_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let basic_sig = @ui_reactive.use_signal("#18A058FF")
  let alpha_sig = @ui_reactive.use_signal("#2080F0")
  let sz_sm = @ui_reactive.use_signal("#18A058FF")
  let sz_md = @ui_reactive.use_signal("#2080F0FF")
  let sz_lg = @ui_reactive.use_signal("#8A2BE2FF")
  let dis_sig = @ui_reactive.use_signal("#18A058CC")
  let m_hex = @ui_reactive.use_signal("#18A058FF")
  let m_rgb = @ui_reactive.use_signal("#2080F0CC")
  let m_hsl = @ui_reactive.use_signal("#F0A020FF")
  let m_hsv = @ui_reactive.use_signal("#D03050FF")
  let act_confirm = @ui_reactive.use_signal("#18A058FF")
  let act_both = @ui_reactive.use_signal("#2080F0FF")
  let sw_sig = @ui_reactive.use_signal("#18A058FF")
  let trig_sig = @ui_reactive.use_signal("#8A2BE2FF")
  let lbl_sig = @ui_reactive.use_signal("#10B981FF")
  let form_col = @ui_reactive.use_signal("#18A058FF")
  let color_sig = @ui_reactive.use_signal(
    @ui_dsl.use_theme_peek().accent_primary,
  )

  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "基础用法", "Basic"),
    description=ci_pick(
      zh, "完整的二维 SV 画布、连续彩虹色相条、棋盘格透明度条与模式切换输入。",
      "Full 2D SV canvas, rainbow Hue bar, checkerboard Alpha slider, and mode-aware input.",
    ),
    code="#|@ui_widgets.hex_color_picker(val, show_alpha=true, show_preview=true)",
    test_id="demo-hex-color-picker-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.hex_color_picker(
          basic_sig,
          show_alpha=true,
          show_preview=true,
          width=210.0,
          test_id="picker-demo-hex-color",
        ),
        ci_readout_chip(
          fn() { "value = \{basic_sig.get()}" },
          tone=CiTone::Accent,
          test_id="picker-demo-hex-value",
        ),
      ])
    },
  )

  let alpha_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "不透明度", "Alpha"),
    description=ci_pick(
      zh, "设置 show_alpha=false 关闭透明度通道，仅输出不透明 #RRGGBB 色值。",
      "Set show_alpha=false to hide the Alpha channel and output opaque #RRGGBB values.",
    ),
    code="#|@ui_widgets.hex_color_picker(val, show_alpha=false)",
    test_id="demo-color-picker-alpha",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.hex_color_picker(
          alpha_sig,
          show_alpha=false,
          width=210.0,
          test_id="picker-demo-hex-opaque",
        ),
        ci_readout_chip(fn() { "opaque = \{alpha_sig.get()}" }),
      ])
    },
  )

  let size_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "尺寸", "Size"),
    description=ci_pick(
      zh, "支持 Small / Medium / Large 三种触发器高度，与表单控件尺寸体系一致。",
      "Supports Small, Medium, and Large trigger heights matching Naive UI form controls.",
    ),
    code="#|@ui_widgets.hex_color_picker(v, size=@ui_dsl.ControlSize::Small)",
    test_id="demo-color-picker-size",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.hex_color_picker(
          sz_sm,
          size=@ui_dsl.ControlSize::Small,
          width=210.0,
          test_id="picker-demo-size-sm",
        ),
        @ui_widgets.hex_color_picker(
          sz_md,
          size=@ui_dsl.ControlSize::Medium,
          width=210.0,
          test_id="picker-demo-size-md",
        ),
        @ui_widgets.hex_color_picker(
          sz_lg,
          size=@ui_dsl.ControlSize::Large,
          width=210.0,
          test_id="picker-demo-size-lg",
        ),
      ])
    },
  )

  let disabled_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "禁用", "Disabled"),
    description=ci_pick(
      zh, "设置 disabled=true 锁定颜色选择器，禁止打开浮层面板。",
      "Set disabled=true to lock the color picker and prevent opening the popover.",
    ),
    code="#|@ui_widgets.hex_color_picker(val, disabled=true)",
    test_id="demo-color-picker-disabled",
    fn() {
      @ui_widgets.hex_color_picker(
        dis_sig,
        disabled=true,
        width=210.0,
        test_id="picker-demo-hex-disabled",
      )
    },
  )

  let modes_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "颜色模式 (Modes)", "Modes"),
    description=ci_pick(
      zh, "支持 Hex / Rgb / Hsl / Hsv 多种格式组合，点击面板内模式标签实时切换。",
      "Configure allowed color formats (Hex, Rgb, Hsl, Hsv) and switch live inside the popover.",
    ),
    code="#|@ui_widgets.hex_color_picker(v, modes=[Hex, Rgb, Hsl, Hsv])",
    test_id="demo-color-picker-modes",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        @ui_widgets.hex_color_picker(
          m_hex,
          modes=[@ui_widgets.ColorPickerMode::Hex],
          width=220.0,
          test_id="picker-demo-mode-hex",
        ),
        @ui_widgets.hex_color_picker(
          m_rgb,
          modes=[
            @ui_widgets.ColorPickerMode::Rgb,
            @ui_widgets.ColorPickerMode::Hex,
          ],
          width=220.0,
          test_id="picker-demo-mode-rgb",
        ),
        @ui_widgets.hex_color_picker(
          m_hsl,
          modes=[@ui_widgets.ColorPickerMode::Hsl],
          width=220.0,
          test_id="picker-demo-mode-hsl",
        ),
        @ui_widgets.hex_color_picker(
          m_hsv,
          modes=[@ui_widgets.ColorPickerMode::Hsv],
          width=220.0,
          test_id="picker-demo-mode-hsv",
        ),
      ])
    },
  )

  let actions_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "操作按钮 (Actions)", "Actions"),
    description=ci_pick(
      zh, "通过 actions 展示底部的「清除 / 确定」按钮，支持 on_confirm 与 on_clear 回调。",
      "Show footer Confirm / Clear buttons via actions with on_confirm and on_clear callbacks.",
    ),
    code="#|@ui_widgets.hex_color_picker(v, actions=[Clear, Confirm])",
    test_id="demo-color-picker-actions",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.hex_color_picker(
          act_confirm,
          actions=[@ui_widgets.ColorPickerAction::Confirm],
          width=210.0,
          test_id="picker-demo-act-confirm",
          on_change=fn(c) {
            ctx.message(
              "Confirmed: \{c}",
              variant=@ui_widgets.ToastVariant::Success,
            )
          },
        ),
        @ui_widgets.hex_color_picker(
          act_both,
          actions=[
            @ui_widgets.ColorPickerAction::Clear,
            @ui_widgets.ColorPickerAction::Confirm,
          ],
          width=210.0,
          test_id="picker-demo-act-both",
          on_change=fn(c) {
            ctx.message("Updated: \{c}", variant=@ui_widgets.ToastVariant::Info)
          },
        ),
      ])
    },
  )

  let swatches_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "色板与预览块 (Swatches)", "Swatches & Preview"),
    description=ci_pick(
      zh, "内置自定义预设色板与 show_preview 实时对比色块；亦支持强类型 color_picker。",
      "Curated preset swatches with show_preview comparison block, plus typed Signal[Color] color_picker.",
    ),
    code="#|@ui_widgets.hex_color_picker(v, show_preview=true, presets=[...])",
    test_id="demo-color-picker-card",
    fn() {
      let presets : Array[String] = [
        "#FFFFFF", "#18A058", "#2080F0", "#F0A020", "#D03050", "#8A2BE2", "#0EA5E9CC",
        "#10B98199",
      ]
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.hex_color_picker(
          sw_sig,
          show_preview=true,
          presets~,
          width=210.0,
          test_id="picker-demo-swatches",
        ),
        @ui_widgets.color_picker(
          color_sig,
          show_hex_input=true,
          test_id="picker-demo-color",
        ),
        ci_readout_chip(fn() { "color = \{ci_color_hex(color_sig.get())}" }),
      ])
    },
  )

  let trigger_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "自定义触发器与标签", "Custom Trigger & Label"),
    description=ci_pick(
      zh, "通过 render_trigger 完全自定义触发元素，或使用 render_label 定制默认触发框内部文案。",
      "Replace the trigger entirely via render_trigger, or customize inner trigger text with render_label.",
    ),
    code="#|@ui_widgets.hex_color_picker(v, render_trigger=fn(c, s) { ... })",
    test_id="demo-color-picker-trigger",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.hex_color_picker(
          trig_sig,
          render_trigger=fn(c, s) {
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.pad_xy(12.0, 6.0),
                @ui_dsl.gap(8.0),
                @ui_dsl.radius(999.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
                @ui_dsl.border_dyn(fn() {
                  ((1.0 : Float), @ui_dsl.use_theme().border)
                }),
              ]),
              children=[
                @ui_dsl.row(
                  width=@ui_protocol.Size::Px(14.0),
                  height=@ui_protocol.Size::Px(14.0),
                  radius=999.0,
                  bg=c,
                ),
                ci_text(
                  ci_pick(zh, "自定义按钮: \{s}", "Custom Trigger: \{s}"),
                  size=12.5,
                ),
              ],
            )
          },
          test_id="picker-demo-hex-custom-trigger",
        ),
        @ui_widgets.hex_color_picker(
          lbl_sig,
          render_label=fn(s) {
            ci_text(
              ci_pick(zh, "品牌色 · \{s}", "Brand · \{s}"),
              size=12.5,
              weight=@ui_protocol.FontWeight::Medium,
            )
          },
          width=210.0,
          test_id="picker-demo-custom-label",
        ),
      ])
    },
  )

  let form_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "在表单中使用", "In Form"),
    description=ci_pick(
      zh, "搭配标签、实时色块预览与重置按钮，无缝融入表单校验工作流。",
      "Integrates cleanly with form layouts, live preview swatches, and reset actions.",
    ),
    code="#|@ui_widgets.hex_color_picker(theme_color, show_preview=true, actions=[Confirm])",
    test_id="demo-color-picker-form",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_text(
          ci_pick(zh, "主题主色：", "Primary Theme Color:"),
          size=12.5,
          tone=CiTone::Secondary,
        ),
        ci_wrap_row([
          @ui_widgets.hex_color_picker(
            form_col,
            show_preview=true,
            actions=[@ui_widgets.ColorPickerAction::Confirm],
            width=200.0,
            test_id="picker-demo-form-color",
          ),
          @ui_widgets.button(
            ci_pick(zh, "重置默认", "Reset"),
            variant=@ui_widgets.ButtonVariant::Secondary,
            size=@ui_dsl.ControlSize::Small,
            on_click=fn() { form_col.set("#18A058FF") },
          ),
        ]),
      ])
    },
  )

  let api = @chrome.api_table(
    ctx,
    title="hex_color_picker & color_picker API",
    [
      (
        "value",
        "Signal[String]",
        "-",
        ci_pick(
          zh, "受控颜色字符串信号", "Controlled color string signal",
        ),
      ),
      (
        "show_alpha / show_preview",
        "Bool / Bool",
        "true / false",
        ci_pick(
          zh, "Alpha 通道开关与颜色预览对比块", "Toggle Alpha slider and preview swatch",
        ),
      ),
      (
        "modes",
        "Array[ColorPickerMode]",
        "[Hex, Rgb, Hsl]",
        ci_pick(zh, "支持的色彩模式列表", "Allowed color format modes"),
      ),
      (
        "actions",
        "Array[ColorPickerAction]",
        "[]",
        ci_pick(
          zh, "底部操作按钮（Confirm / Clear）", "Footer Confirm / Clear action buttons",
        ),
      ),
      (
        "size / disabled",
        "ControlSize / Bool",
        "Medium / false",
        ci_pick(zh, "尺寸与禁用态", "Trigger size and disabled state"),
      ),
      (
        "render_trigger / render_label",
        "Fn?",
        "None",
        ci_pick(
          zh, "自定义触发器与内部标签渲染", "Custom trigger node or inner label renderer",
        ),
      ),
    ],
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "颜色选择器 ColorPicker", "ColorPicker"),
        subtitle=ci_pick(
          zh, "对标 Naive UI 的全功能取色器：二维 SV 画布、连续彩虹色相条与棋盘格透明度条、Hex/RGB/HSL/HSV 多模式、色板预览与自定义触发器。",
          "Full Naive UI ColorPicker parity with 2D SV canvas, rainbow Hue & checkerboard Alpha sliders, Hex/RGB/HSL/HSV modes, swatches, actions, and custom triggers.",
        ),
        badge="ui_widgets",
        test_id="page-header-color-picker",
      ),
      @chrome.demo_grid([
        basic_card, alpha_card, size_card, disabled_card, modes_card, actions_card,
        swatches_card, trigger_card, form_card,
      ]),
      api,
    ],
    test_id="page-comp-color-picker",
  )

  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "基础与不透明度", "Basic & Alpha")),
    ("modes", ci_pick(zh, "模式与操作按钮", "Modes & Actions")),
    (
      "trigger",
      ci_pick(zh, "色板与自定义触发器", "Swatches & Custom Trigger"),
    ),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.rate` (all 8 Naive UI Rate demos).
fn render_rate_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let basic_v = @ui_reactive.use_signal(3.0)
  let sz_sm = @ui_reactive.use_signal(3.0)
  let sz_md = @ui_reactive.use_signal(4.0)
  let sz_lg = @ui_reactive.use_signal(5.0)
  let col_v = @ui_reactive.use_signal(4.0)
  let icon_v = @ui_reactive.use_signal(3.0)
  let half_v = @ui_reactive.use_signal(3.5)
  let ro_v = @ui_reactive.use_signal(4.5)
  let clr_v = @ui_reactive.use_signal(3.0)
  let hov_v = @ui_reactive.use_signal(2.0)
  let hov_preview : @ui_reactive.Signal[Double?] = @ui_reactive.use_signal(None)

  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "基础用法", "Basic"),
    description=ci_pick(
      zh, "最基础的五星评分交互，支持键盘左右方向键微调。",
      "Standard 5-star rating control with arrow-key support.",
    ),
    code="#|@ui_widgets.rate(score)",
    test_id="demo-rate-basic",
    fn() {
      @ui_widgets.rate(basic_v, allow_clear=false, test_id="rate-demo-full")
    },
  )

  let size_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "尺寸", "Size"),
    description=ci_pick(
      zh, "通过 size 自定义图标大小（小 16px / 中 22px / 大 28px）。",
      "Customize star icon sizes via `size` (16 / 22 / 28px).",
    ),
    code="#|@ui_widgets.rate(v, size=16.0)\n#|@ui_widgets.rate(v, size=22.0)\n#|@ui_widgets.rate(v, size=28.0)",
    test_id="demo-rate-size",
    fn() {
      @ui_dsl.column(gap=8.0, children=[
        @ui_widgets.rate(sz_sm, size=16.0),
        @ui_widgets.rate(sz_md, size=22.0),
        @ui_widgets.rate(sz_lg, size=28.0),
      ])
    },
  )

  let color_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "颜色", "Color"),
    description=ci_pick(
      zh, "自定义激活态高亮色，适配不同品牌视觉风格。", "Customize active highlight tint via `color`.",
    ),
    code="#|@ui_widgets.rate(v, color=@ui_protocol.Color::hex(0x4FB233U))",
    test_id="demo-rate-color",
    fn() {
      @ui_widgets.rate(
        col_v,
        color=@ui_protocol.Color::hex(0x4FB233U),
        size=24.0,
        test_id="rate-demo-custom",
      )
    },
  )

  let icon_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "自定义图标", "Custom Icon"),
    description=ci_pick(
      zh, "支持 icon_char / icon_node / render_icon 自定义任意图标、SVG 或按索引差异化渲染。",
      "Customize rating glyphs via `icon_char`, `icon_node`, or dynamic `render_icon(index, active)`.",
    ),
    code="#|@ui_widgets.rate(v, render_icon=fn(i, active) { ... })",
    test_id="demo-rate-icon",
    fn() {
      @ui_dsl.column(gap=10.0, children=[
        @ui_widgets.rate(
          icon_v,
          color=@ui_protocol.Color::hex(0xE03E52U),
          size=24.0,
          render_icon=fn(_idx, active) {
            @ui_dsl.text(
              if active {
                "♥"
              } else {
                "♡"
              },
              size=22.0,
              color=if active {
                @ui_protocol.Color::hex(0xE03E52U)
              } else {
                @ui_dsl.use_theme_peek().text_muted
              },
            )
          },
          test_id="rate-demo-icon-heart",
        ),
        @ui_widgets.rate(
          icon_v,
          icon_char="⚡",
          color=@ui_protocol.Color::hex(0xF59E0BU),
          size=22.0,
          test_id="rate-demo-icon-bolt",
        ),
      ])
    },
  )

  let half_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "允许半星", "Allow Half"),
    description=ci_pick(
      zh, "开启 allow_half=true 支持 0.5 精度左右半星悬停预览与选择。",
      "Enable 0.5 half-star precision hover preview and selection.",
    ),
    code="#|@ui_widgets.rate(v, allow_half=true)",
    test_id="demo-rate-card",
    fn() {
      @ui_dsl.row(gap=12.0, align=@ui_protocol.Align::Center, children=[
        @ui_widgets.rate(
          half_v,
          allow_half=true,
          size=24.0,
          test_id="picker-demo-rate",
        ),
        ci_readout_chip(
          fn() { "\{half_v.get()} / 5.0" },
          tone=CiTone::Accent,
          test_id="picker-demo-rate-readout",
        ),
      ])
    },
  )

  let readonly_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "只读", "Read-Only"),
    description=ci_pick(
      zh, "设置 read_only=true 仅用于展示静态评分结果。", "Display-only mode blocking pointer and keyboard edits.",
    ),
    code="#|@ui_widgets.rate(v, allow_half=true, read_only=true)",
    test_id="demo-rate-variants",
    fn() {
      @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
        @ui_widgets.rate(
          ro_v,
          allow_half=true,
          read_only=true,
          size=22.0,
          test_id="rate-demo-readonly",
        ),
        @ui_widgets.badge(
          "4.5 / 5.0",
          variant=@ui_widgets.BadgeVariant::Warning,
        ),
      ])
    },
  )

  let clearable_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "可清空 (Clearable)", "Clearable"),
    description=ci_pick(
      zh, "开启 clearable=true 后，再次点击当前已选星星可将评分归零。",
      "With clearable=true, clicking the active star resets the score to 0.",
    ),
    code="#|@ui_widgets.rate(v, clearable=true)",
    test_id="demo-rate-clearable",
    fn() {
      @ui_dsl.row(gap=12.0, align=@ui_protocol.Align::Center, children=[
        @ui_widgets.rate(
          clr_v,
          clearable=true,
          size=24.0,
          test_id="rate-demo-clearable",
        ),
        ci_readout_chip(fn() {
          if clr_v.get() <= 0.0 {
            ci_pick(zh, "已清空 (0)", "Cleared (0)")
          } else {
            "\{clr_v.get()} ★"
          }
        }),
      ])
    },
  )

  let hover_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "悬浮数值 (Hover Value)", "Hover Value"),
    description=ci_pick(
      zh, "通过 on_hover_change 实时捕获鼠标悬停的临时评分值。",
      "Track live hovered rating preview via `on_hover_change`.",
    ),
    code="#|@ui_widgets.rate(v, on_hover_change=fn(hv) { preview.set(hv) })",
    test_id="demo-rate-hover",
    fn() {
      let labels = ["Terrible", "Poor", "Average", "Good", "Excellent"]
      @ui_dsl.row(gap=12.0, align=@ui_protocol.Align::Center, children=[
        @ui_widgets.rate(
          hov_v,
          clearable=true,
          size=24.0,
          on_hover_change=fn(hv) { hov_preview.set(hv) },
          test_id="rate-demo-hover",
        ),
        ci_readout_chip(fn() {
          let active_n = match hov_preview.get() {
            Some(h) => h
            None => hov_v.get()
          }
          let idx = active_n.to_int() - 1
          if idx >= 0 && idx < labels.length() {
            "\{active_n} · \{labels[idx]}"
          } else {
            "—"
          }
        }),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="rate API", [
    (
      "value",
      "Signal[Double]",
      "-",
      ci_pick(zh, "受控分值信号", "Controlled score signal"),
    ),
    (
      "count / size / color",
      "Int32 / Float / Color?",
      "5 / 22.0 / None",
      ci_pick(
        zh, "数量、尺寸与高亮色", "Icon count, size, and active color",
      ),
    ),
    (
      "allow_half / clearable / read_only",
      "Bool",
      "false / true / false",
      ci_pick(
        zh, "半星、再次点击清空与只读", "Half-star, click-to-clear, and readonly",
      ),
    ),
    (
      "icon_char / icon_node / render_icon",
      "String / Fn?",
      "\"★\" / None",
      ci_pick(
        zh, "自定义图标字符、静态节点或动态渲染闭包", "Custom glyph, static node, or index/active renderer",
      ),
    ),
    (
      "on_hover_change / on_change",
      "Fn?",
      "None",
      ci_pick(
        zh, "悬浮预览与分值提交回调", "Hover preview and change callbacks",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "评分 Rate", "Rate"),
        subtitle=ci_pick(
          zh, "完整对标 Naive UI 的 8 组星级评分演示：基础、尺寸、颜色、自定义图标、半星、只读、可清空与悬浮值回调。",
          "Full 8-demo Naive UI Rate showcase: basic, size, color, custom icon, allow-half, readonly, clearable, and hover value.",
        ),
        badge="ui_widgets",
        test_id="page-header-rate",
      ),
      @chrome.demo_grid([
        basic_card, size_card, color_card, icon_card, half_card, readonly_card, clearable_card,
        hover_card,
      ]),
      api,
    ],
    test_id="page-comp-rate",
  )

  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "基础与尺寸颜色", "Basic, Size & Color")),
    ("icon", ci_pick(zh, "自定义图标与半星", "Custom Icon & Half")),
    ("clearable", ci_pick(zh, "可清空与悬浮值", "Clearable & Hover")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.input_otp` (`pin_input`) and `@ui_widgets.tag_input`.
fn render_input_otp_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let pin4_sig = @ui_reactive.use_signal("42")
  let pin6_sig = @ui_reactive.use_signal("128")
  let pin_locked = @ui_reactive.use_signal("9527")
  let tags_sig : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
    "moonbit", "kaguya", "120hz",
  ])

  let otp_code =
    #|let code4 = @ui_reactive.use_signal("")
    #|let otp6 = @ui_reactive.use_signal("")
    #|@ui_widgets.input_otp(code4, length=4, mask=false, on_complete=fn(v) { ... }, test_id="pin-4")
    #|@ui_widgets.input_otp(otp6, length=6, mask=true, on_complete=fn(v) { ... }, test_id="pin-6")
  let otp_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "分段验证码 InputOtp / pin_input", "Segmented OTP / PIN Input",
    ),
    description=ci_pick(
      zh, "点击任意格子直接键盘输入，支持退格、左右方向键与 Ctrl+V 粘贴；支持明文与掩码 OTP 及禁用态，录满自动触发 on_complete。",
      "Click any cell to type directly with Backspace, Left/Right arrows, and Ctrl+V paste; supports clear, masked, and disabled OTP with on_complete.",
    ),
    code=otp_code,
    test_id="demo-pin-input-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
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
        ci_text(
          ci_pick(
            zh, "通栏与自定义分隔符 (block=true, separator, allow_input 仅数字)",
            "Block + Custom Separator + Digits-Only Pattern",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.input_otp(
          pin6_sig,
          length=6,
          block=true,
          placeholder="·",
          allow_input=fn(c) { c >= '0' && c <= '9' },
          separator=fn(idx) {
            if idx == 2 {
              Some(ci_text("—", size=14.0, tone=CiTone::Muted))
            } else {
              None
            }
          },
          test_id="picker-demo-pin-block",
        ),
        ci_text(
          ci_pick(zh, "禁用态 (disabled=true)", "Disabled (disabled=true)"),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.input_otp(
          pin_locked,
          length=4,
          disabled=true,
          test_id="picker-demo-pin-disabled",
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

  let tag_code =
    #|let tags = @ui_reactive.use_signal(["moonbit", "kaguya", "120hz"])
    #|@ui_widgets.tag_input(
    #|  tags,
    #|  placeholder="Add tag and press Enter...",
    #|  test_id="demo-tags",
    #|)
  let tag_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "动态标签输入 tag_input", "Dynamic Tag Input (tag_input)",
    ),
    description=ci_pick(
      zh, "输入关键字后按回车新增标签芯片，点击芯片关闭按钮即时删除，自动去重并绑定 Signal[Array[String]]。",
      "Type keywords and press Enter to append removable tag chips bound to Signal[Array[String]].",
    ),
    code=tag_code,
    test_id="demo-tag-input-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.tag_input(
          tags_sig,
          placeholder=ci_pick(
            zh, "输入标签后回车...", "Add tag and press Enter...",
          ),
          test_id="picker-demo-tags",
        ),
        ci_wrap_row(
          [
            @ui_widgets.button(
              ci_pick(zh, "添加 #aot", "Add #aot"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="tag-demo-add-aot",
              on_click=fn() {
                tags_sig.update(fn(arr) {
                  let out = arr.copy()
                  let mut exists = false
                  for t in out {
                    if t == "aot" {
                      exists = true
                    }
                  }
                  if !exists {
                    out.push("aot")
                  }
                  out
                })
              },
            ),
            @ui_widgets.button(
              ci_pick(zh, "重置标签", "Reset Tags"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="tag-demo-reset",
              on_click=fn() { tags_sig.set(["moonbit", "kaguya", "120hz"]) },
            ),
            ci_readout_chip(
              fn() {
                let n = tags_sig.get().length()
                if ctx.is_zh() {
                  "当前标签：\{n} 个"
                } else {
                  "Tags: \{n}"
                }
              },
              test_id="tag-demo-count",
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  let api = @chrome.api_table(
    ctx,
    title="input_otp / pin_input & tag_input API",
    [
      (
        "input_otp / pin_input",
        "(Signal[String], length?, mask?, disabled?, on_change?, on_complete?, test_id?)",
        "length=6, mask=false",
        ci_pick(
          zh, "分段验证码输入，支持点击直输、退格、方向键与 Ctrl+V 粘贴",
          "Segmented OTP/PIN input with direct typing, Backspace, arrows, and Ctrl+V paste",
        ),
      ),
      (
        "on_complete",
        "(String) -> Unit",
        "fn(_) {}",
        ci_pick(
          zh, "输满全部格子时自动触发回调", "Triggered automatically once all cells are filled",
        ),
      ),
      (
        "tag_input",
        "(Signal[Array[String]], placeholder?, test_id?, on_change?)",
        "placeholder=\"\"",
        ci_pick(
          zh, "回车新增、点击移除的动态标签芯片输入框", "Dynamic chip input with Enter-to-add and click-to-remove",
        ),
      ),
    ],
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "验证码与标签 InputOtp", "InputOtp & TagInput"),
        subtitle=ci_pick(
          zh, "分段一次性验证码输入（InputOtp / pin_input）与动态标签芯片输入（tag_input），支持粘贴自动分格与键盘操作。",
          "Segmented OTP/PIN code input with paste auto-fill and dynamic tag chip input.",
        ),
        badge="ui_widgets",
        test_id="page-header-input-otp",
      ),
      @chrome.demo_grid([otp_card, tag_card]),
      api,
    ],
    test_id="page-comp-input-otp",
  )

  let toc : Array[(String, String)] = [
    ("otp", ci_pick(zh, "分段验证码", "OTP / PIN Input")),
    ("tags", ci_pick(zh, "动态标签输入", "Dynamic Tag Input")),
    ("api", "API"),
  ]
  (page, toc)
}
