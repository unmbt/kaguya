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

  let api = @chrome.api_table(
    ctx,
    title="date_picker, time_picker & datetime_picker API",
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
      @chrome.demo_grid([date_card, dt_card]),
      api,
    ],
    test_id="page-comp-date-picker",
  )

  let toc : Array[(String, String)] = [
    ("date-time", ci_pick(zh, "日期与时间选择", "Date & Time")),
    ("datetime", ci_pick(zh, "日期时间与状态", "DateTime & States")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.hex_color_picker` and `@ui_widgets.color_picker`.
fn render_color_picker_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let hex_color_sig = @ui_reactive.use_signal("#18A058CC")
  let opaque_hex_sig = @ui_reactive.use_signal("#2080F0")
  let locked_hex_sig = @ui_reactive.use_signal("#8A2BE2FF")
  let color_sig = @ui_reactive.use_signal(
    @ui_dsl.use_theme_peek().accent_primary,
  )

  let hex_code =
    #|let hex = @ui_reactive.use_signal("#18A058CC")
    #|@ui_widgets.hex_color_picker(
    #|  hex,
    #|  show_alpha=true,
    #|  presets=["#18A058FF", "#2080F0FF", "#8A2BE2FF", "#F0A020FF", "#D03050FF"],
    #|  width=186.0,
    #|  test_id="demo-hex-color-picker",
    #|)
  let hex_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "HSV + Alpha 取色器 (hex_color_picker)", "HSV + Alpha Color Picker (hex_color_picker)",
    ),
    description=ci_pick(
      zh, "Naive UI 完整取色器：内置二维拖拽 SV 饱和度/明度画布、彩虹色相滑条、Alpha 透明度滑条与精选色板，双向绑定 #RRGGBBAA。",
      "Full Naive UI-grade picker with draggable 2D SV canvas, rainbow Hue slider, Alpha slider, and curated presets bound to #RRGGBBAA.",
    ),
    code=hex_code,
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

  let swatch_code =
    #|let picked = @ui_reactive.use_signal(@ui_dsl.use_theme_peek().accent_primary)
    #|@ui_widgets.color_picker(picked, show_hex_input=true, test_id="demo-color-picker")
    #|// Opaque #RRGGBB mode (show_alpha=false) & disabled
    #|@ui_widgets.hex_color_picker(opaque, show_alpha=false, width=176.0)
    #|@ui_widgets.hex_color_picker(locked, disabled=true, width=176.0)
  let swatch_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "色板取色器 color_picker 与不透明模式", "Swatch ColorPicker & Opaque Mode",
    ),
    description=ci_pick(
      zh, "color_picker 直接绑定强类型 Signal[Color] 并附带预设色板；hex_color_picker 支持 show_alpha=false 纯 #RRGGBB 与 disabled=true。",
      "color_picker binds directly to typed Signal[Color] with swatches; hex_color_picker supports opaque #RRGGBB (show_alpha=false) and disabled states.",
    ),
    code=swatch_code,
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
          gap=12.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.color_picker(
              color_sig,
              presets~,
              show_hex_input=true,
              test_id="picker-demo-color",
              on_change=fn(c) {
                ctx.message(
                  "Color: \{ci_color_hex(c)}",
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
                  size=12.5,
                  weight=@ui_protocol.FontWeight::SemiBold,
                  test_id="picker-demo-color-hex",
                ),
              ],
            ),
          ],
        ),
        @ui_widgets.divider(),
        ci_wrap_row(
          [
            @ui_widgets.hex_color_picker(
              opaque_hex_sig,
              show_alpha=false,
              width=176.0,
              test_id="picker-demo-hex-opaque",
            ),
            @ui_widgets.hex_color_picker(
              locked_hex_sig,
              disabled=true,
              width=176.0,
              test_id="picker-demo-hex-disabled",
            ),
          ],
          gap=10.0,
        ),
      ])
    },
  )

  let api = @chrome.api_table(
    ctx,
    title="hex_color_picker & color_picker API",
    [
      (
        "hex_color_picker",
        "(Signal[String], show_alpha?, presets?, disabled?, width?, test_id?, on_change?)",
        "show_alpha=true, width=176",
        ci_pick(
          zh, "HSV 2D 画布 + 色相/透明度滑条 + 预设色板，绑定 #RRGGBB 或 #RRGGBBAA",
          "Full HSV 2D canvas + Hue/Alpha sliders + presets bound to #RRGGBB / #RRGGBBAA",
        ),
      ),
      (
        "color_picker",
        "(Signal[Color], presets?, show_hex_input?, on_change?, test_id?)",
        "show_hex_input=true",
        ci_pick(
          zh, "强类型 Color 预设色板与 Hex 双向颜色选择器", "Typed Signal[Color] swatch popover and two-way Hex picker",
        ),
      ),
      (
        "parse_hex_rgba / format_hex_rgba",
        "(String) -> Color? / (Color, include_alpha?) -> String",
        "include_alpha=true",
        ci_pick(
          zh, "纯 MoonBit Hex 颜色解析与格式化工具函数", "Pure MoonBit hex RGBA parse and format helpers",
        ),
      ),
      (
        "rgb_to_hsv / hsv_to_rgb",
        "(Int32, Int32, Int32) <-> (Double, Double, Double)",
        "-",
        ci_pick(
          zh, "色彩空间双向换算函数", "Bidirectional RGB/HSV conversion utilities",
        ),
      ),
    ],
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "颜色选择器 ColorPicker", "ColorPicker"),
        subtitle=ci_pick(
          zh, "提供 HSV+Alpha 二维画布取色器（hex_color_picker）与强类型色板取色器（color_picker），开箱支持 #RRGGBB / #RRGGBBAA。",
          "Full HSV+Alpha 2D canvas picker (`hex_color_picker`) and typed swatch picker (`color_picker`) supporting #RRGGBB and #RRGGBBAA.",
        ),
        badge="ui_widgets",
        test_id="page-header-color-picker",
      ),
      @chrome.demo_grid([hex_card, swatch_card]),
      api,
    ],
    test_id="page-comp-color-picker",
  )

  let toc : Array[(String, String)] = [
    ("hsv-alpha", "HSV + Alpha"),
    ("swatches", ci_pick(zh, "色板与不透明模式", "Swatches & Opaque")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.rate`.
fn render_rate_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let full_val = @ui_reactive.use_signal(4.0)
  let half_val = @ui_reactive.use_signal(4.5)
  let custom_val = @ui_reactive.use_signal(3.5)
  let ro_val = @ui_reactive.use_signal(4.5)

  let half_code =
    #|let rating = @ui_reactive.use_signal(4.5)
    #|@ui_widgets.rate(
    #|  rating,
    #|  count=5,
    #|  allow_half=true,
    #|  allow_clear=true,
    #|  size=24.0,
    #|  test_id="demo-rate-half",
    #|)
  let half_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "半星评分与再次点击清空", "Half-Star & Clearable",
    ),
    description=ci_pick(
      zh, "开启 allow_half=true 支持左右半星悬停预览，allow_clear=true 支持再次点击当前分值归零，附带 120Hz 弹簧缩放反馈。",
      "Supports left/right half-star hover preview (allow_half=true), click-again clear (allow_clear=true), and 120Hz spring pop feedback.",
    ),
    code=half_code,
    test_id="demo-rate-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          gap=12.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.rate(
              half_val,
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
                let s = half_val.get()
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
              on_click=fn() { half_val.set(2.5) },
            ),
            @ui_widgets.button(
              "4.5 ★",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="picker-demo-rate-45",
              on_click=fn() { half_val.set(4.5) },
            ),
            @ui_widgets.button(
              "5.0 ★",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="picker-demo-rate-50",
              on_click=fn() { half_val.set(5.0) },
            ),
            @ui_widgets.button(
              ci_pick(zh, "归零", "Clear"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="picker-demo-rate-clear",
              on_click=fn() { half_val.set(0.0) },
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  let basic_code =
    #|let score = @ui_reactive.use_signal(4.0)
    #|@ui_widgets.rate(score, count=5, allow_half=false, size=22.0)
    #|// Custom color, larger size, and read-only display
    #|@ui_widgets.rate(custom, count=5, allow_half=true, size=28.0, color=@ui_protocol.Color::hex(0xD03050))
    #|@ui_widgets.rate(ro, count=5, allow_half=true, read_only=true, size=20.0)
  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "整星、自定义颜色尺寸与只读", "Full-Star, Custom Color/Size & Read-Only",
    ),
    description=ci_pick(
      zh, "支持整星模式、自定义星星尺寸与高亮色（color）以及 read_only=true 纯展示模式。",
      "Demonstrates integer-star mode, custom star size & tint color, and read_only=true display mode.",
    ),
    code=basic_code,
    test_id="demo-rate-variants",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          gap=12.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            ci_text(
              ci_pick(zh, "整星基础", "Full-Star"),
              size=12.5,
              tone=CiTone::Secondary,
            ),
            @ui_widgets.rate(
              full_val,
              count=5,
              allow_half=false,
              size=22.0,
              test_id="rate-demo-full",
            ),
            ci_text_dyn(
              fn() { "\{full_val.get()} / 5" },
              size=12.0,
              tone=CiTone::Muted,
            ),
          ],
        ),
        @ui_widgets.divider(),
        @ui_dsl.row(
          gap=12.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            ci_text(
              ci_pick(zh, "大尺寸自定义色", "Large Custom Color"),
              size=12.5,
              tone=CiTone::Secondary,
            ),
            @ui_widgets.rate(
              custom_val,
              count=5,
              allow_half=true,
              size=28.0,
              color=@ui_protocol.Color::hex(0xD03050U),
              test_id="rate-demo-custom",
            ),
          ],
        ),
        @ui_widgets.divider(),
        @ui_dsl.row(
          gap=12.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            ci_text(
              ci_pick(
                zh, "只读展示 (read_only=true)", "Read-Only (read_only=true)",
              ),
              size=12.5,
              tone=CiTone::Secondary,
            ),
            @ui_widgets.rate(
              ro_val,
              count=5,
              allow_half=true,
              read_only=true,
              size=20.0,
              test_id="rate-demo-readonly",
            ),
            @ui_widgets.badge(
              "4.5 / 5.0",
              variant=@ui_widgets.BadgeVariant::Warning,
            ),
          ],
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="rate API", [
    (
      "value",
      "Signal[Double]",
      "-",
      ci_pick(
        zh, "受控分值信号（如 0.0..5.0）", "Controlled numeric score signal",
      ),
    ),
    (
      "count",
      "Int32",
      "5",
      ci_pick(zh, "星星总数", "Total number of stars"),
    ),
    (
      "allow_half",
      "Bool",
      "false",
      ci_pick(
        zh, "是否允许 0.5 半星选择与预览", "Allow 0.5 half-star precision and preview",
      ),
    ),
    (
      "allow_clear",
      "Bool",
      "true",
      ci_pick(
        zh, "再次点击当前分值时归零", "Reset to 0.0 when clicking current score again",
      ),
    ),
    (
      "read_only",
      "Bool",
      "false",
      ci_pick(
        zh, "只读展示模式，禁止修改", "Display-only mode blocking pointer/keyboard changes",
      ),
    ),
    (
      "size / color",
      "Float / Color?",
      "20.0 / None",
      ci_pick(
        zh, "星星尺寸（px）与自定义高亮颜色", "Star icon size in px and custom active tint",
      ),
    ),
    (
      "on_change",
      "(Double) -> Unit",
      "fn(_) {}",
      ci_pick(zh, "评分变更回调", "Callback invoked on score change"),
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
        title=ci_pick(zh, "评分 Rate", "Rate"),
        subtitle=ci_pick(
          zh, "星级评分输入与展示组件，支持半星悬停预览、再次点击清空、自定义颜色尺寸与键盘方向键调节。",
          "Star rating control supporting half-star hover preview, click-to-clear, custom color/size, and arrow-key navigation.",
        ),
        badge="ui_widgets",
        test_id="page-header-rate",
      ),
      @chrome.demo_grid([half_card, basic_card]),
      api,
    ],
    test_id="page-comp-rate",
  )

  let toc : Array[(String, String)] = [
    ("half-star", ci_pick(zh, "半星与清空", "Half-Star & Clearable")),
    (
      "variants",
      ci_pick(zh, "自定义颜色与只读", "Custom Color & Read-Only"),
    ),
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
