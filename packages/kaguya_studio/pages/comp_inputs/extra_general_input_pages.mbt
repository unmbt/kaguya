///|
/// Dedicated showcase page for `@ui_widgets.tag` (separated cleanly from corner `badge_overlay`).
fn render_tag_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let closable_tags : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "MoonBit", "Native AOT", "120Hz", "Zero Bloat",
    ],
  )
  let checked_a = @ui_reactive.use_signal(true)
  let checked_b = @ui_reactive.use_signal(false)
  let checked_c = @ui_reactive.use_signal(true)

  let variants_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "语义变体", "Semantic Variants"),
    description=ci_pick(
      zh, "提供 Default / Primary / Info / Success / Warning / Danger 六种语义浅底标签，自动适配明暗双主题对比度。",
      "Six semantic tinted tag variants with automatic Light/Dark theme contrast.",
    ),
    code=(
      #|@ui_widgets.tag("Primary", variant=@ui_widgets.TagVariant::Primary)
      #|@ui_widgets.tag("Info", variant=@ui_widgets.TagVariant::Info)
      #|@ui_widgets.tag("Success", variant=@ui_widgets.TagVariant::Success)
      #|@ui_widgets.tag("Warning", variant=@ui_widgets.TagVariant::Warning)
      #|@ui_widgets.tag("Danger", variant=@ui_widgets.TagVariant::Danger)
    ),
    test_id="demo-tag-variants",
    fn() {
      ci_wrap_row([
        @ui_widgets.tag("Default", variant=@ui_widgets.TagVariant::Default),
        @ui_widgets.tag("Primary", variant=@ui_widgets.TagVariant::Primary),
        @ui_widgets.tag("Info", variant=@ui_widgets.TagVariant::Info),
        @ui_widgets.tag("Success", variant=@ui_widgets.TagVariant::Success),
        @ui_widgets.tag("Warning", variant=@ui_widgets.TagVariant::Warning),
        @ui_widgets.tag("Danger", variant=@ui_widgets.TagVariant::Danger),
      ])
    },
  )

  let sizes_shape_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "尺寸、圆角与无边框", "Sizes, Round & Borderless",
    ),
    description=ci_pick(
      zh, "对齐四档 ControlSize 尺寸，支持胶囊圆角 round、无边框 bordered=false、前缀图标与禁用态。",
      "Four ControlSize tiers plus pill round, borderless, leading icon slot, and disabled state.",
    ),
    code=(
      #|@ui_widgets.tag("Tiny", size=@ui_dsl.ControlSize::Tiny)
      #|@ui_widgets.tag("Round", variant=Primary, round=true)
      #|@ui_widgets.tag("Borderless", variant=Info, bordered=false)
    ),
    test_id="demo-tag-sizes",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_wrap_row([
          @ui_widgets.tag("Tiny", size=@ui_dsl.ControlSize::Tiny),
          @ui_widgets.tag("Small", size=@ui_dsl.ControlSize::Small),
          @ui_widgets.tag("Medium", size=@ui_dsl.ControlSize::Medium),
          @ui_widgets.tag("Large", size=@ui_dsl.ControlSize::Large),
        ]),
        ci_wrap_row([
          @ui_widgets.tag(
            ci_pick(zh, "胶囊标签", "Round Pill"),
            variant=@ui_widgets.TagVariant::Primary,
            round=true,
          ),
          @ui_widgets.tag(
            ci_pick(zh, "无边框", "Borderless"),
            variant=@ui_widgets.TagVariant::Info,
            bordered=false,
          ),
          @ui_widgets.tag(
            ci_pick(zh, "带图标", "With Icon"),
            variant=@ui_widgets.TagVariant::Success,
            icon=fn() {
              @ui_svg.svg_icon(
                @ui_svg.icon_iconify_sparkles(),
                size=12.0,
                follow_theme=true,
              )
            },
          ),
          @ui_widgets.tag(
            ci_pick(zh, "禁用", "Disabled"),
            variant=@ui_widgets.TagVariant::Warning,
            disabled=true,
          ),
        ]),
      ])
    },
  )

  let closable_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "可关闭标签", "Closable Tags"),
    description=ci_pick(
      zh, "开启 closable=true 后点击关闭按钮移除标签，支持一键恢复。",
      "Enable closable=true to dismiss individual tags with a reset button.",
    ),
    code="@ui_widgets.tag(item, closable=true, on_close=fn() { ... })",
    test_id="demo-tag-closable",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.for_each(
          fn() { closable_tags.get() },
          key=fn(t) { t },
          direction=@ui_protocol.Direction::Row,
          gap=8.0,
          cross_gap=8.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          width=@ui_protocol.Size::Fill,
          fn(item) {
            @ui_widgets.tag(
              item,
              variant=@ui_widgets.TagVariant::Primary,
              closable=true,
              on_close=fn() {
                closable_tags.update(fn(arr) { arr.filter(fn(x) { x != item }) })
              },
            )
          },
        ),
        @ui_widgets.button(
          ci_pick(zh, "重置标签", "Reset Tags"),
          variant=@ui_widgets.ButtonVariant::Secondary,
          size=@ui_dsl.ControlSize::Small,
          test_id="tag-demo-reset",
          on_click=fn() {
            closable_tags.set(["MoonBit", "Native AOT", "120Hz", "Zero Bloat"])
          },
        ),
      ])
    },
  )

  let checkable_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "可选择标签", "Checkable Tags"),
    description=ci_pick(
      zh, "设置 checkable=true 与受控 checked 信号，实现类似筛选芯片的多选切换。",
      "Combine checkable=true with a reactive checked signal for filter-chip toggles.",
    ),
    code="@ui_widgets.tag(\"GPU Shaders\", checkable=true, checked=sig)",
    test_id="demo-tag-checkable",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_wrap_row([
          @ui_widgets.tag("GPU Shaders", checkable=true, checked=checked_a),
          @ui_widgets.tag("Headless QA", checkable=true, checked=checked_b),
          @ui_widgets.tag("MCP Native", checkable=true, checked=checked_c),
        ]),
        ci_readout_chip(
          fn() {
            let picked : Array[String] = []
            if checked_a.get() {
              picked.push("GPU Shaders")
            }
            if checked_b.get() {
              picked.push("Headless QA")
            }
            if checked_c.get() {
              picked.push("MCP Native")
            }
            let summary = if picked.is_empty() {
              "none"
            } else {
              ci_join_strings(picked, ", ")
            }
            ci_pick(zh, "已选：\{summary}", "Selected: \{summary}")
          },
          tone=CiTone::Accent,
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="tag API", [
    (
      "variant",
      "TagVariant",
      "Default",
      ci_pick(
        zh, "语义色彩（Default / Primary / Info / Success / Warning / Danger）",
        "Semantic tone variant",
      ),
    ),
    (
      "size",
      "ControlSize",
      "Medium",
      ci_pick(zh, "四档标签尺寸", "Tag size tier"),
    ),
    (
      "closable / on_close",
      "Bool / () -> Unit",
      "false",
      ci_pick(
        zh, "是否显示关闭按钮及回调", "Dismissible close button & callback",
      ),
    ),
    (
      "checkable / checked",
      "Bool / Signal[Bool]?",
      "false / None",
      ci_pick(zh, "可勾选筛选芯片模式", "Checkable toggle chip mode"),
    ),
    (
      "round / bordered / icon",
      "Bool / Bool / Fn?",
      "false / true / None",
      ci_pick(
        zh, "胶囊圆角、边框与前置图标插槽", "Pill radius, border toggle, leading icon",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "标签 Tag", "Tag"),
        subtitle=ci_pick(
          zh, "用于分类标记与筛选的语义浅底标签，与右上角通知角标 Badge 职责清晰分离。",
          "Semantic tinted tags for categorization and filtering, cleanly separated from notification Badge overlays.",
        ),
        badge="ui_widgets",
        test_id="page-header-tag",
      ),
      @chrome.demo_grid([
        variants_card, sizes_shape_card, closable_card, checkable_card,
      ]),
      api,
    ],
    test_id="page-comp-tag",
  )
  let toc : Array[(String, String)] = [
    ("variants", ci_pick(zh, "语义变体", "Semantic Variants")),
    (
      "sizes",
      ci_pick(zh, "尺寸、圆角与无边框", "Sizes, Round & Borderless"),
    ),
    ("closable", ci_pick(zh, "可关闭标签", "Closable Tags")),
    ("checkable", ci_pick(zh, "可选择标签", "Checkable Tags")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for Typography (`typo_heading`, `typo_text`),
/// adaptive `ellipsis`, `icon_wrapper`, and lightweight `code_block`.
fn render_typography_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()

  let headings_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "语义标题与色条前缀", "Headings & Prefix Bar"),
    description=ci_pick(
      zh, "支持 H1–H6 标题阶梯、语义着色与 Naive UI 风格左侧强调色条 prefix_bar。",
      "Semantic H1–H6 scale with tone colors and Naive UI-style prefix_bar accents.",
    ),
    code=(
      #|@ui_widgets.typo_heading("Heading 1", level=1, prefix_bar=true)
      #|@ui_widgets.typo_heading("Heading 2", level=2, prefix_bar=true, tone=Info)
      #|@ui_widgets.typo_heading("Heading 3", level=3, tone=Success)
    ),
    test_id="demo-typo-headings",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        @ui_widgets.typo_heading(
          ci_pick(zh, "一级标题 Heading 1", "Heading 1"),
          level=1,
          prefix_bar=true,
        ),
        @ui_widgets.typo_heading(
          ci_pick(zh, "二级信息标题 Heading 2", "Info Heading 2"),
          level=2,
          prefix_bar=true,
          tone=@ui_widgets.TypographyTone::Info,
        ),
        @ui_widgets.typo_heading(
          ci_pick(zh, "三级成功标题 Heading 3", "Success Heading 3"),
          level=3,
          prefix_bar=true,
          tone=@ui_widgets.TypographyTone::Success,
        ),
        @ui_widgets.typo_heading(
          ci_pick(zh, "四级警示标题 Heading 4", "Warning Heading 4"),
          level=4,
          tone=@ui_widgets.TypographyTone::Warning,
        ),
      ])
    },
  )

  let text_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "文本语义、层次与装饰", "Semantic Text & Decorations",
    ),
    description=ci_pick(
      zh, "支持 depth=1..3 灰度层次、五种语义色、粗体、下划线、删除线与行内 code 胶囊。",
      "Depth 1–3 contrast hierarchy, semantic tones, strong, underline, delete, and inline code chips.",
    ),
    code=(
      #|@ui_widgets.typo_text("Primary", tone=Primary, strong=true)
      #|@ui_widgets.typo_text("Underlined", underline=true)
      #|@ui_widgets.typo_text("Deprecated", delete=true, tone=Danger)
      #|@ui_widgets.typo_text("moon check --target all", code=true)
    ),
    test_id="demo-typo-text",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        ci_wrap_row([
          @ui_widgets.typo_text("Depth 1", depth=1),
          @ui_widgets.typo_text("Depth 2", depth=2),
          @ui_widgets.typo_text("Depth 3", depth=3),
          @ui_widgets.typo_text(
            "Primary",
            tone=@ui_widgets.TypographyTone::Primary,
          ),
          @ui_widgets.typo_text("Info", tone=@ui_widgets.TypographyTone::Info),
          @ui_widgets.typo_text(
            "Success",
            tone=@ui_widgets.TypographyTone::Success,
          ),
          @ui_widgets.typo_text(
            "Warning",
            tone=@ui_widgets.TypographyTone::Warning,
          ),
          @ui_widgets.typo_text(
            "Danger",
            tone=@ui_widgets.TypographyTone::Danger,
          ),
        ]),
        ci_wrap_row([
          @ui_widgets.typo_text("Strong Bold", strong=true),
          @ui_widgets.typo_text("Underline", underline=true),
          @ui_widgets.typo_text("Strikethrough", delete=true, depth=2),
          @ui_widgets.typo_text("moon test --target all", code=true),
        ]),
      ])
    },
  )

  let ellipsis_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "文本省略 Ellipsis（自适应 Tooltip）", "Adaptive Ellipsis",
    ),
    description=ci_pick(
      zh, "基于容器实测宽度自适应判断是否溢出：未溢出短文本不误弹提示，单行/多行溢出时悬停自动展示完整文案。",
      "Measures container bounds to trigger hover tooltip only when text actually overflows (single-line or line_clamp).",
    ),
    code=(
      #|@ui_widgets.ellipsis("Short text", max_width=220.0)
      #|@ui_widgets.ellipsis("Long overflow sentence...", max_width=200.0)
      #|@ui_widgets.ellipsis("Multi-line paragraph...", max_width=220.0, line_clamp=2)
    ),
    test_id="demo-typo-ellipsis",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.ellipsis(
          ci_pick(
            zh, "未溢出短文本（悬停不弹窗）", "Short text (no tooltip)",
          ),
          max_width=260.0,
          test_id="ellipsis-short",
        ),
        @ui_widgets.ellipsis(
          ci_pick(
            zh, "这是一段超长单行文本，用于验证 Kaguya Ellipsis 截断省略号并在悬停时自适应弹出完整 Tooltip。",
            "A very long single-line string demonstrating adaptive overflow detection and hover tooltip reveal.",
          ),
          max_width=220.0,
          test_id="ellipsis-single",
        ),
        @ui_widgets.ellipsis(
          ci_pick(
            zh, "多行截断示例（line_clamp=2）：Kaguya 结合声明式纯 MoonBit DSL、120Hz 渲染线程弹簧动画与零膨胀原生 AOT 编译管线，提供极致的桌面与跨平台交互体验。",
            "Multi-line clamp (line_clamp=2): Kaguya combines declarative pure MoonBit DSL, 120Hz render-thread springs, and zero-bloat Native AOT builds.",
          ),
          max_width=240.0,
          line_clamp=2,
          test_id="ellipsis-multi",
        ),
      ])
    },
  )

  let wrapper_code_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "图标容器与轻量代码块", "IconWrapper & CodeBlock",
    ),
    description=ci_pick(
      zh, "icon_wrapper 为任意图标提供圆角底衬；code_block 提供免编辑器的轻量等宽代码展示与一键复制。",
      "icon_wrapper frames icons in tinted badges; code_block renders lightweight copyable code snippets.",
    ),
    code=(
      #|@ui_widgets.icon_wrapper(icon, size=32.0, border_radius=8.0)
      #|@ui_widgets.code_block("let x = 42", language="moonbit", show_line_numbers=true)
    ),
    test_id="demo-typo-code-wrapper",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        ci_wrap_row([
          @ui_widgets.icon_wrapper(
            @ui_svg.svg_icon(
              @ui_svg.icon_iconify_sparkles(),
              size=16.0,
              color=@ui_protocol.Color::hex(0xFFFFFFU),
            ),
            size=32.0,
            border_radius=8.0,
          ),
          @ui_widgets.icon_wrapper(
            @ui_svg.svg_icon(
              @ui_svg.icon_iconify_sparkles(),
              size=16.0,
              color=@ui_protocol.Color::hex(0xFFFFFFU),
            ),
            size=32.0,
            border_radius=16.0,
            color=@ui_protocol.Color::hex(0x2080F0U),
          ),
          @ui_widgets.icon_wrapper(
            @ui_svg.svg_icon(
              @ui_svg.icon_iconify_sparkles(),
              size=16.0,
              color=@ui_protocol.Color::hex(0xFFFFFFU),
            ),
            size=32.0,
            border_radius=6.0,
            color=@ui_protocol.Color::hex(0xF0A020U),
          ),
        ]),
        @ui_widgets.code_block(
          "fn greet(name : String) -> String {\n  \"Hello, \" + name + \"!\"\n}",
          language="moonbit",
          show_line_numbers=true,
          copyable=true,
          test_id="typo-demo-code-block",
        ),
      ])
    },
  )

  let api = @chrome.api_table(
    ctx,
    title="Typography / Ellipsis / CodeBlock API",
    [
      (
        "typo_heading(level, prefix_bar, tone)",
        "Int32 / Bool / TypographyTone",
        "2 / false / Default",
        ci_pick(
          zh, "语义标题阶梯与色条装饰", "Semantic heading scale & bar",
        ),
      ),
      (
        "typo_text(tone, depth, strong, underline, delete, code)",
        "TypographyTone / Int32 / Bool...",
        "Default / 1 / false",
        ci_pick(
          zh, "行内语义文本与装饰样式", "Inline semantic text & styles",
        ),
      ),
      (
        "ellipsis(max_width, line_clamp, show_tooltip)",
        "Float / Int32 / Bool",
        "240.0 / 1 / true",
        ci_pick(
          zh, "实测溢出自适应省略与悬浮提示", "Overflow-aware truncation & tooltip",
        ),
      ),
      (
        "code_block(language, show_line_numbers, copyable)",
        "String / Bool / Bool",
        "\"\" / false / true",
        ci_pick(
          zh, "轻量只读等宽代码块", "Lightweight display code block",
        ),
      ),
    ],
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(
          zh, "排印与省略 Typography & Ellipsis", "Typography & Ellipsis",
        ),
        subtitle=ci_pick(
          zh, "语义标题、多层次文本、实测自适应 Ellipsis、IconWrapper 与轻量展示型 CodeBlock。",
          "Semantic headings, depth-tiered text, overflow-aware Ellipsis, IconWrapper, and lightweight CodeBlock.",
        ),
        badge="ui_widgets",
        test_id="page-header-typography",
      ),
      @chrome.demo_grid([
        headings_card, text_card, ellipsis_card, wrapper_code_card,
      ]),
      api,
    ],
    test_id="page-comp-typography",
  )
  let toc : Array[(String, String)] = [
    (
      "headings",
      ci_pick(zh, "语义标题与色条前缀", "Headings & Prefix Bar"),
    ),
    (
      "text",
      ci_pick(
        zh, "文本语义、层次与装饰", "Semantic Text & Decorations",
      ),
    ),
    (
      "ellipsis",
      ci_pick(
        zh, "文本省略 Ellipsis（自适应 Tooltip）", "Adaptive Ellipsis",
      ),
    ),
    (
      "code",
      ci_pick(zh, "图标容器与轻量代码块", "IconWrapper & CodeBlock"),
    ),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.dynamic_tags` (inline expandable tag editor).
fn render_dynamic_tags_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let basic_tags : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "MoonBit", "Kaguya", "120Hz",
    ],
  )
  let limited_tags : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "GPU", "Headless",
    ],
  )
  let disabled_tags : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "ReadOnly", "Locked",
    ],
  )

  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "基础动态增删", "Basic Dynamic Tags"),
    description=ci_pick(
      zh, "点击「+」原位展开行内输入框，按 Enter 提交、Esc 取消，支持逐项关闭移除。",
      "Click '+' to expand an inline text input (Enter commits, Esc cancels) and dismiss individual tags.",
    ),
    code=(
      #|let tags = @ui_reactive.use_signal(["MoonBit", "Kaguya", "120Hz"])
      #|@ui_widgets.dynamic_tags(tags, variant=@ui_widgets.TagVariant::Primary)
    ),
    test_id="demo-dynamic-tags-basic",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.dynamic_tags(
          basic_tags,
          variant=@ui_widgets.TagVariant::Primary,
          placeholder=ci_pick(zh, "输入新标签...", "New tag..."),
          test_id="dtags-basic",
        ),
        ci_readout_chip(
          fn() {
            let list = basic_tags.get()
            ci_pick(
              zh,
              "共 \{list.length()} 项：\{ci_join_strings(list, ", ")}",
              "\{list.length()} item(s): \{ci_join_strings(list, ", ")}",
            )
          },
          tone=CiTone::Accent,
        ),
      ])
    },
  )

  let max_round_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "数量上限、圆角与禁用态", "Max Limit, Round & Disabled",
    ),
    description=ci_pick(
      zh, "设置 max=4 限制标签总数（达到上限自动隐藏新增按钮），并支持胶囊样式与禁用态。",
      "Enforce max=4 (hides add button at capacity) alongside pill rounding and disabled mode.",
    ),
    code=(
      #|@ui_widgets.dynamic_tags(tags, max=4, round=true, variant=Info)
      #|@ui_widgets.dynamic_tags(locked, disabled=true)
    ),
    test_id="demo-dynamic-tags-limit",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.dynamic_tags(
          limited_tags,
          max=4,
          round=true,
          size=@ui_dsl.ControlSize::Small,
          variant=@ui_widgets.TagVariant::Info,
          add_label=ci_pick(zh, "+ 添加（最多4个）", "+ Add (max 4)"),
          test_id="dtags-limited",
        ),
        @ui_widgets.dynamic_tags(
          disabled_tags,
          disabled=true,
          size=@ui_dsl.ControlSize::Small,
          test_id="dtags-disabled",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="dynamic_tags API", [
    (
      "value",
      "Signal[Array[String]]",
      "-",
      ci_pick(
        zh, "受控标签字符串数组信号", "Controlled tag string array",
      ),
    ),
    (
      "max",
      "Int32?",
      "None",
      ci_pick(zh, "允许添加的最大标签数量", "Maximum tag count"),
    ),
    (
      "size / variant / round",
      "ControlSize / TagVariant / Bool",
      "Medium / Default / false",
      ci_pick(
        zh, "标签尺寸、语义色与胶囊形态", "Tag size, variant, and pill shape",
      ),
    ),
    (
      "add_label / placeholder / disabled",
      "String / String / Bool",
      "\"+\" / \"New tag\" / false",
      ci_pick(
        zh, "新增按钮文案、输入占位与禁用态", "Add label, placeholder, disabled state",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "动态标签 DynamicTags", "DynamicTags"),
        subtitle=ci_pick(
          zh, "原位展开行内输入的动态标签编辑器，支持数量上限、圆角变体与键盘快捷提交。",
          "Inline expandable dynamic tag list with capacity limits, rounded pills, and Enter/Esc editing.",
        ),
        badge="ui_widgets",
        test_id="page-header-dynamic-tags",
      ),
      @chrome.demo_grid([basic_card, max_round_card]),
      api,
    ],
    test_id="page-comp-dynamic-tags",
  )
  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "基础动态增删", "Basic Dynamic Tags")),
    (
      "limit",
      ci_pick(
        zh, "数量上限、圆角与禁用态", "Max Limit, Round & Disabled",
      ),
    ),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.time_picker` (split from `date-picker`).
fn render_time_picker_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let t_24 = @ui_reactive.use_signal("09:30:00")
  let t_12 = @ui_reactive.use_signal("14:15:30")
  let t_sm = @ui_reactive.use_signal("08:00:00")
  let t_lg = @ui_reactive.use_signal("18:45:00")
  let t_err = @ui_reactive.use_signal("")
  let t_dis = @ui_reactive.use_signal("12:00:00")

  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "24 小时与 12 小时制", "24h & 12h Time Picker"),
    description=ci_pick(
      zh, "三列可滚动时/分/秒浮层，支持一键「此刻」、clearable 清空及 12 小时 AM/PM 切换。",
      "3-column scrollable HH:MM:SS popover with Now shortcut, clearable reset, and 12-hour AM/PM mode.",
    ),
    code=(
      #|@ui_widgets.time_picker(t24, clearable=true)
      #|@ui_widgets.time_picker(t12, use_12_hours=true)
    ),
    test_id="demo-time-picker-basic",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_wrap_row([
          @ui_widgets.time_picker(
            t_24,
            clearable=true,
            width=@ui_protocol.Size::Px(190.0),
            now_time=(10, 30, 0),
            test_id="tp-demo-24h",
          ),
          @ui_widgets.time_picker(
            t_12,
            use_12_hours=true,
            clearable=true,
            width=@ui_protocol.Size::Px(210.0),
            now_time=(14, 15, 30),
            test_id="tp-demo-12h",
          ),
        ]),
        ci_readout_chip(
          fn() { "24h = \{t_24.get()}  |  12h = \{t_12.get()}" },
          tone=CiTone::Accent,
        ),
      ])
    },
  )

  let sizes_status_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "尺寸、校验状态与禁用", "Sizes, Status & Disabled",
    ),
    description=ci_pick(
      zh, "支持 ControlSize 四档高度、Warning/Error 校验状态及 disabled 锁定。",
      "Supports ControlSize tiers, Warning/Error validation states, and disabled mode.",
    ),
    code=(
      #|@ui_widgets.time_picker(v, size=@ui_dsl.ControlSize::Small)
      #|@ui_widgets.time_picker(v, status=@ui_widgets.InputStatus::Error)
      #|@ui_widgets.time_picker(v, disabled=true)
    ),
    test_id="demo-time-picker-states",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_wrap_row([
          @ui_widgets.time_picker(
            t_sm,
            size=@ui_dsl.ControlSize::Small,
            width=@ui_protocol.Size::Px(170.0),
            test_id="tp-demo-sm",
          ),
          @ui_widgets.time_picker(
            t_lg,
            size=@ui_dsl.ControlSize::Large,
            width=@ui_protocol.Size::Px(190.0),
            test_id="tp-demo-lg",
          ),
        ]),
        ci_wrap_row([
          @ui_widgets.time_picker(
            t_err,
            placeholder=ci_pick(zh, "请选择必填时间", "Required time"),
            status=@ui_widgets.InputStatus::Error,
            width=@ui_protocol.Size::Px(180.0),
            test_id="tp-demo-error",
          ),
          @ui_widgets.time_picker(
            t_dis,
            disabled=true,
            width=@ui_protocol.Size::Px(170.0),
            test_id="tp-demo-disabled",
          ),
        ]),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="time_picker API", [
    (
      "value",
      "Signal[String]",
      "-",
      ci_pick(
        zh, "受控 HH:MM:SS 时间字符串信号", "Controlled HH:MM:SS signal",
      ),
    ),
    (
      "use_12_hours / clearable",
      "Bool / Bool",
      "false / true",
      ci_pick(
        zh, "12 小时制与清空按钮", "12h AM/PM mode and clear button",
      ),
    ),
    (
      "size / status / disabled",
      "ControlSize / InputStatus / Bool",
      "Medium / Default / false",
      ci_pick(
        zh, "尺寸、校验状态与禁用态", "Control size, status, and disabled",
      ),
    ),
    (
      "now_time",
      "(Int32, Int32, Int32)?",
      "None",
      ci_pick(
        zh, "可选注入「此刻」时间供 Headless 确定性测试", "Optional clock override for deterministic tests",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "时间选择 TimePicker", "TimePicker"),
        subtitle=ci_pick(
          zh, "独立三列可滚动时分秒选择器，打开自动定位当前选中项，支持 12/24 小时制与表单校验态。",
          "Dedicated 3-column scrollable time picker with auto-scroll to active selection, 12h/24h modes, and form status.",
        ),
        badge="ui_widgets",
        test_id="page-header-time-picker",
      ),
      @chrome.demo_grid([basic_card, sizes_status_card]),
      api,
    ],
    test_id="page-comp-time-picker",
  )
  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "24 小时与 12 小时制", "24h & 12h Time Picker")),
    (
      "states",
      ci_pick(zh, "尺寸、校验状态与禁用", "Sizes, Status & Disabled"),
    ),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.segmented_control` (deduplicated from `radio`).
fn render_segmented_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let view_mode = @ui_reactive.use_signal("grid")
  let period = @ui_reactive.use_signal("week")

  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "视图分段切换", "View Mode Switcher"),
    description=ci_pick(
      zh, "适用于工具栏与局部视图的紧凑互斥切换器，内置流畅背景高亮过渡。",
      "Compact mutually exclusive switcher for toolbars and view modes with smooth active transition.",
    ),
    code=(
      #|@ui_widgets.segmented_control(mode, [
      #|  ("list", "List"), ("grid", "Grid"), ("kanban", "Kanban"),
      #|])
    ),
    test_id="demo-segmented-basic",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.segmented_control(
          view_mode,
          [
            ("list", ci_pick(zh, "列表", "List")),
            ("grid", ci_pick(zh, "网格", "Grid")),
            ("kanban", ci_pick(zh, "看板", "Kanban")),
          ],
          test_id="seg-demo-view",
        ),
        ci_readout_chip(
          fn() {
            ci_pick(
              zh,
              "当前视图模式：\{view_mode.get()}",
              "Active view mode: \{view_mode.get()}",
            )
          },
          tone=CiTone::Accent,
        ),
      ])
    },
  )

  let period_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "时间粒度与回调联动", "Period Selector & Callback",
    ),
    description=ci_pick(
      zh, "通过 on_change 联动仪表盘指标周期与通知反馈。", "Wire on_change to drive dashboard aggregation periods.",
    ),
    code="@ui_widgets.segmented_control(period, [(\"day\",\"Day\"),(\"week\",\"Week\"),(\"month\",\"Month\")])",
    test_id="demo-segmented-period",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.segmented_control(
          period,
          [
            ("day", ci_pick(zh, "按日", "Day")),
            ("week", ci_pick(zh, "按周", "Week")),
            ("month", ci_pick(zh, "按月", "Month")),
            ("quarter", ci_pick(zh, "按季", "Quarter")),
          ],
          test_id="seg-demo-period",
          on_change=fn(p) {
            ctx.message(
              ci_pick(
                zh,
                "已切换统计周期：\{p}",
                "Switched period: \{p}",
              ),
              variant=@ui_widgets.ToastVariant::Info,
            )
          },
        ),
        ci_readout_chip(fn() {
          match period.get() {
            "day" =>
              ci_pick(
                zh, "过去 24 小时 · 1,284 次请求", "Last 24h · 1,284 requests",
              )
            "week" =>
              ci_pick(
                zh, "过去 7 天 · 9,640 次请求", "Last 7d · 9,640 requests",
              )
            "month" =>
              ci_pick(
                zh, "过去 30 天 · 42,100 次请求", "Last 30d · 42,100 requests",
              )
            _ =>
              ci_pick(
                zh, "过去 90 天 · 128,450 次请求", "Last 90d · 128,450 requests",
              )
          }
        }),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="segmented_control API", [
    (
      "value",
      "Signal[String]",
      "-",
      ci_pick(
        zh, "当前选中项 ID 信号", "Controlled selected item ID signal",
      ),
    ),
    (
      "options",
      "Array[(String, String)]",
      "-",
      ci_pick(
        zh, "选项 (value, label) 数组", "Array of (value, label) tuples",
      ),
    ),
    (
      "on_change",
      "(String) -> Unit",
      "fn(_) {}",
      ci_pick(
        zh, "切换选项时触发的回调", "Callback invoked on selection change",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "分段控制器 Segmented", "Segmented Control"),
        subtitle=ci_pick(
          zh, "紧凑型桌面分段切换控件，适用于工具栏视图模式与统计粒度切换。",
          "Compact desktop segmented switcher for view toggles and timeframe selection.",
        ),
        badge="ui_widgets",
        test_id="page-header-segmented",
      ),
      @chrome.demo_grid([basic_card, period_card]),
      api,
    ],
    test_id="page-comp-segmented",
  )
  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "视图分段切换", "View Mode Switcher")),
    (
      "period",
      ci_pick(zh, "时间粒度与回调联动", "Period Selector & Callback"),
    ),
    ("api", "API"),
  ]
  (page, toc)
}
