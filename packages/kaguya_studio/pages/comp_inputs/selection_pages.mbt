///|
/// Dedicated showcase page for `@ui_widgets.checkbox`.
fn render_checkbox_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let cb_hmr = @ui_reactive.use_signal(true)
  let cb_fmt = @ui_reactive.use_signal(false)
  let cb_locked_on = @ui_reactive.use_signal(true)
  let cb_locked_off = @ui_reactive.use_signal(false)
  let grp_dsl = @ui_reactive.use_signal(true)
  let grp_widgets = @ui_reactive.use_signal(true)
  let grp_form = @ui_reactive.use_signal(false)
  let grp_mcp = @ui_reactive.use_signal(false)

  let basic_code =
    #|let hmr = @ui_reactive.use_signal(true)
    #|let fmt = @ui_reactive.use_signal(false)
    #|@ui_widgets.checkbox(hmr, label="Preserve HMR state slots", test_id="cb-hmr")
    #|@ui_widgets.checkbox(fmt, label="Auto format on save", test_id="cb-fmt")
    #|@ui_widgets.checkbox(locked, label="Enforced policy (disabled)", disabled=true)
  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "基础与禁用状态", "Basic & Disabled"),
    description=ci_pick(
      zh, "支持鼠标点击与键盘 Space/Enter 切换，内置 A11Y_STATE_CHECKED 无障碍状态与禁用样式。",
      "Supports pointer click and Space/Enter keyboard toggling with A11Y_STATE_CHECKED semantics and disabled styling.",
    ),
    code=basic_code,
    test_id="demo-checkbox-basic",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.checkbox(
          cb_hmr,
          label=ci_pick(
            zh, "保留 HMR 状态槽位", "Preserve HMR state slots",
          ),
          test_id="sel-demo-cb-hmr",
          on_change=fn(v) {
            ctx.message(
              ci_pick(
                ctx.is_zh_peek(),
                "HMR 状态槽位：\{v}",
                "HMR state slots: \{v}",
              ),
              variant=@ui_widgets.ToastVariant::Info,
            )
          },
        ),
        @ui_widgets.checkbox(
          cb_fmt,
          label=ci_pick(zh, "保存时自动格式化", "Auto format on save"),
          test_id="sel-demo-cb-fmt",
        ),
        @ui_widgets.divider(),
        @ui_widgets.checkbox(
          cb_locked_on,
          label=ci_pick(
            zh, "已勾选禁用项 (disabled=true)", "Checked disabled (disabled=true)",
          ),
          disabled=true,
          test_id="sel-demo-cb-disabled",
        ),
        @ui_widgets.checkbox(
          cb_locked_off,
          label=ci_pick(
            zh, "未勾选禁用项 (disabled=true)", "Unchecked disabled (disabled=true)",
          ),
          disabled=true,
          test_id="sel-demo-cb-disabled-off",
        ),
      ])
    },
  )

  let group_code =
    #|// Coordinate a group of checkboxes with Select All / Clear actions
    #|@ui_widgets.checkbox(grp_dsl, label="ui_dsl")
    #|@ui_widgets.checkbox(grp_widgets, label="ui_widgets")
    #|@ui_widgets.checkbox(grp_form, label="ui_form")
    #|@ui_widgets.checkbox(grp_mcp, label="ui_mcp")
  let group_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "复选框组与全选控制", "Checkbox Group & Select All",
    ),
    description=ci_pick(
      zh, "组合多个受控复选框，实时汇总已选数量、部分选中状态与全选/反选快捷操作。",
      "Coordinate multiple controlled checkboxes with live count, partial-selection badge, and Select All / Clear buttons.",
    ),
    code=group_code,
    test_id="demo-checkbox-group",
    fn() {
      let count_checked = fn() -> Int32 {
        let mut n = 0
        if grp_dsl.get() {
          n = n + 1
        }
        if grp_widgets.get() {
          n = n + 1
        }
        if grp_form.get() {
          n = n + 1
        }
        if grp_mcp.get() {
          n = n + 1
        }
        n
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_wrap_row(
          [
            @ui_widgets.button(
              ci_pick(zh, "全选", "Select All"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="cb-grp-all",
              on_click=fn() {
                grp_dsl.set(true)
                grp_widgets.set(true)
                grp_form.set(true)
                grp_mcp.set(true)
              },
            ),
            @ui_widgets.button(
              ci_pick(zh, "清空", "Clear All"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="cb-grp-none",
              on_click=fn() {
                grp_dsl.set(false)
                grp_widgets.set(false)
                grp_form.set(false)
                grp_mcp.set(false)
              },
            ),
            ci_readout_chip(
              fn() {
                let c = count_checked()
                if ctx.is_zh() {
                  if c == 0 {
                    "未选择 (0 / 4)"
                  } else if c == 4 {
                    "已全选 (4 / 4)"
                  } else {
                    "部分选中 (\{c} / 4)"
                  }
                } else if c == 0 {
                  "None (0 / 4)"
                } else if c == 4 {
                  "All selected (4 / 4)"
                } else {
                  "Indeterminate (\{c} / 4)"
                }
              },
              tone=CiTone::Accent,
              test_id="cb-grp-summary",
            ),
          ],
          gap=8.0,
        ),
        @ui_widgets.divider(),
        ci_wrap_row(
          [
            @ui_widgets.checkbox(grp_dsl, label="ui_dsl", test_id="cb-grp-dsl"),
            @ui_widgets.checkbox(
              grp_widgets,
              label="ui_widgets",
              test_id="cb-grp-widgets",
            ),
            @ui_widgets.checkbox(
              grp_form,
              label="ui_form",
              test_id="cb-grp-form",
            ),
            @ui_widgets.checkbox(grp_mcp, label="ui_mcp", test_id="cb-grp-mcp"),
          ],
          gap=14.0,
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="checkbox API", [
    (
      "checked",
      "Signal[Bool]",
      "-",
      ci_pick(
        zh, "受控勾选状态信号", "Controlled boolean checked signal",
      ),
    ),
    (
      "label",
      "String",
      "\"\"",
      ci_pick(zh, "右侧伴随文案", "Label rendered alongside the checkbox"),
    ),
    (
      "disabled",
      "Bool",
      "false",
      ci_pick(
        zh, "禁用交互并降低透明度", "Disable interaction and dim opacity",
      ),
    ),
    (
      "on_change",
      "(Bool) -> Unit",
      "fn(_) {}",
      ci_pick(zh, "勾选状态变更回调", "Callback invoked on toggle"),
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
        title=ci_pick(zh, "复选框 Checkbox", "Checkbox"),
        subtitle=ci_pick(
          zh, "用于多项独立布尔选项或批量勾选列表，支持键盘无障碍与受控信号绑定。",
          "Boolean selection control for standalone preferences and multi-option checklists with keyboard accessibility.",
        ),
        badge="ui_widgets",
        test_id="page-header-checkbox",
      ),
      @chrome.demo_grid([basic_card, group_card]),
      api,
    ],
    test_id="page-comp-checkbox",
  )

  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "基础与禁用", "Basic & Disabled")),
    ("group", ci_pick(zh, "复选框组", "Checkbox Group")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.switch_toggle`.
fn render_switch_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let sw_spring = @ui_reactive.use_signal(true)
  let sw_glass = @ui_reactive.use_signal(false)
  let sw_sync = @ui_reactive.use_signal(true)
  let sw_dis_on = @ui_reactive.use_signal(true)
  let sw_dis_off = @ui_reactive.use_signal(false)

  let basic_code =
    #|let spring = @ui_reactive.use_signal(true)
    #|let glass = @ui_reactive.use_signal(false)
    #|@ui_widgets.switch_toggle(spring, label="120Hz Spring Physics", test_id="sw-spring")
    #|@ui_widgets.switch_toggle(glass, label="FrostGlass Backdrop Blur", test_id="sw-glass")
  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "基础交互开关", "Interactive Switches"),
    description=ci_pick(
      zh, "用于即时生效的二元开关，切换时带有 120Hz 平滑滑块过渡与 on_change 反馈。",
      "Immediate binary toggles with 120Hz thumb transitions and live on_change feedback.",
    ),
    code=basic_code,
    test_id="demo-switch-basic",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.switch_toggle(
          sw_spring,
          label=ci_pick(zh, "120Hz 弹簧物理轨道", "120Hz Spring Physics"),
          test_id="sel-demo-sw-spring",
          on_change=fn(v) {
            ctx.message(
              ci_pick(
                ctx.is_zh_peek(),
                "弹簧物理轨道：\{v}",
                "Spring physics: \{v}",
              ),
              variant=@ui_widgets.ToastVariant::Success,
            )
          },
        ),
        @ui_widgets.switch_toggle(
          sw_glass,
          label=ci_pick(zh, "毛玻璃背景模糊", "FrostGlass Backdrop Blur"),
          test_id="sel-demo-sw-glass",
        ),
        @ui_widgets.switch_toggle(
          sw_sync,
          label=ci_pick(zh, "自动同步系统主题", "Sync System Theme"),
          test_id="sel-demo-sw-sync",
        ),
        ci_readout_chip(
          fn() {
            let mut active = 0
            if sw_spring.get() {
              active = active + 1
            }
            if sw_glass.get() {
              active = active + 1
            }
            if sw_sync.get() {
              active = active + 1
            }
            if ctx.is_zh() {
              "已启用 \{active} / 3 项特性开关"
            } else {
              "Active features: \{active} / 3"
            }
          },
          tone=CiTone::Accent,
          test_id="sel-demo-switch-summary",
        ),
      ])
    },
  )

  let disabled_code =
    #|@ui_widgets.switch_toggle(on_sig, label="Locked On", disabled=true)
    #|@ui_widgets.switch_toggle(off_sig, label="Locked Off", disabled=true)
  let disabled_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "禁用状态", "Disabled States"),
    description=ci_pick(
      zh, "传入 disabled=true 锁定开关当前开启或关闭状态，阻止点击与键盘触发。",
      "Pass disabled=true to lock a switch in its On or Off state and block pointer/keyboard input.",
    ),
    code=disabled_code,
    test_id="demo-switch-disabled",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.switch_toggle(
          sw_dis_on,
          label=ci_pick(
            zh, "已开启且禁用 (disabled=true)", "Disabled On (disabled=true)",
          ),
          disabled=true,
          test_id="sw-demo-disabled-on",
        ),
        @ui_widgets.switch_toggle(
          sw_dis_off,
          label=ci_pick(
            zh, "已关闭且禁用 (disabled=true)", "Disabled Off (disabled=true)",
          ),
          disabled=true,
          test_id="sw-demo-disabled-off",
        ),
        ci_wrap_row(
          [
            @ui_widgets.button(
              ci_pick(zh, "全部开启", "Enable All Above"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="sw-demo-enable-all",
              on_click=fn() {
                sw_spring.set(true)
                sw_glass.set(true)
                sw_sync.set(true)
              },
            ),
            @ui_widgets.button(
              ci_pick(zh, "全部关闭", "Disable All Above"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="sw-demo-disable-all",
              on_click=fn() {
                sw_spring.set(false)
                sw_glass.set(false)
                sw_sync.set(false)
              },
            ),
          ],
          gap=8.0,
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="switch_toggle API", [
    (
      "checked",
      "Signal[Bool]",
      "-",
      ci_pick(zh, "受控开关布尔信号", "Controlled boolean state signal"),
    ),
    (
      "label",
      "String",
      "\"\"",
      ci_pick(
        zh, "开关旁显示的文本标签", "Optional label beside the switch",
      ),
    ),
    (
      "disabled",
      "Bool",
      "false",
      ci_pick(
        zh, "是否禁用切换交互", "Disable pointer and keyboard toggling",
      ),
    ),
    (
      "on_change",
      "(Bool) -> Unit",
      "fn(_) {}",
      ci_pick(
        zh, "状态变更后触发的回调", "Callback invoked after state changes",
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
        title=ci_pick(zh, "开关 Switch", "Switch"),
        subtitle=ci_pick(
          zh, "表示两种互斥状态的即时滑动开关，带有 120Hz 渲染线程过渡动画与禁用态控制。",
          "Immediate two-state toggle switch with 120Hz render-thread thumb transitions and disabled state support.",
        ),
        badge="ui_widgets",
        test_id="page-header-switch",
      ),
      @chrome.demo_grid([basic_card, disabled_card]),
      api,
    ],
    test_id="page-comp-switch",
  )

  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "基础交互开关", "Interactive Switches")),
    ("disabled", ci_pick(zh, "禁用状态", "Disabled States")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.radio_group` and `@ui_widgets.segmented_control`.
fn render_radio_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let radio_backend = @ui_reactive.use_signal("wgpu")
  let radio_density = @ui_reactive.use_signal("default")
  let radio_locked = @ui_reactive.use_signal("release")
  let seg_mode = @ui_reactive.use_signal("preview")

  let radio_code =
    #|let backend = @ui_reactive.use_signal("wgpu")
    #|@ui_widgets.radio_group(
    #|  backend,
    #|  [("wgpu", "wgpu (Cross-Platform)"), ("metal", "Metal"), ("gl", "OpenGL 3.3")],
    #|  direction=@ui_protocol.Direction::Column,
    #|  test_id="radio-backend",
    #|)
  let radio_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "单选组（纵向与横向）", "Radio Group (Vertical & Horizontal)",
    ),
    description=ci_pick(
      zh, "支持 Direction::Column 纵向与 Direction::Row 横向两种排列方式，满足互斥单选配置。",
      "Mutually exclusive radio options supporting both Column and Row layout directions.",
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

  let seg_code =
    #|let view_mode = @ui_reactive.use_signal("preview")
    #|@ui_widgets.segmented_control(
    #|  view_mode,
    #|  [("design", "Design"), ("preview", "Preview"), ("code", "Code")],
    #|  test_id="seg-view-mode",
    #|)
  let seg_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "分段单选器与禁用态", "Segmented Control & Disabled",
    ),
    description=ci_pick(
      zh, "segmented_control 以紧凑胶囊滑块呈现互斥选项切换；同时支持 disabled=true 锁定单选组。",
      "segmented_control offers a compact pill switcher for view modes alongside disabled radio group states.",
    ),
    code=seg_code,
    test_id="demo-segmented-control",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.segmented_control(
          seg_mode,
          [
            ("design", ci_pick(zh, "设计", "Design")),
            ("preview", ci_pick(zh, "预览", "Preview")),
            ("code", ci_pick(zh, "源码", "Code")),
          ],
          test_id="sel-demo-segmented",
          on_change=fn(v) {
            ctx.message(
              ci_pick(
                ctx.is_zh_peek(),
                "切换视图：\{v}",
                "Switched view: \{v}",
              ),
              variant=@ui_widgets.ToastVariant::Info,
            )
          },
        ),
        ci_readout_chip(
          fn() {
            if ctx.is_zh() {
              "当前分段模式：\{seg_mode.get()}"
            } else {
              "Active segment: \{seg_mode.get()}"
            }
          },
          tone=CiTone::Accent,
          test_id="sel-demo-seg-readout",
        ),
        @ui_widgets.divider(),
        ci_text(
          ci_pick(
            zh, "禁用单选组 (disabled=true)", "Disabled Radio Group (disabled=true)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.radio_group(
          radio_locked,
          [("dev", "Dev V8"), ("release", "Release AOT")],
          direction=@ui_protocol.Direction::Row,
          disabled=true,
          test_id="sel-demo-radio-disabled",
        ),
      ])
    },
  )

  let api = @chrome.api_table(
    ctx,
    title="radio_group & segmented_control API",
    [
      (
        "selected",
        "Signal[String]",
        "-",
        ci_pick(
          zh, "受控选中项值信号", "Controlled selected option value signal",
        ),
      ),
      (
        "options",
        "Array[(String, String)]",
        "-",
        ci_pick(
          zh, "(value, label) 选项对数组", "Array of (value, label) option pairs",
        ),
      ),
      (
        "direction",
        "Direction",
        "Column",
        ci_pick(
          zh, "仅 radio_group：Column 纵向或 Row 横向排列", "radio_group only: Column or Row layout",
        ),
      ),
      (
        "disabled",
        "Bool",
        "false",
        ci_pick(
          zh, "仅 radio_group：禁用整组选择", "radio_group only: disable the entire group",
        ),
      ),
      (
        "on_change",
        "(String) -> Unit",
        "fn(_) {}",
        ci_pick(
          zh, "选项变更回调", "Callback invoked when selection changes",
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
        title=ci_pick(zh, "单选框 Radio", "Radio"),
        subtitle=ci_pick(
          zh, "互斥单选组与紧凑分段控制器，适用于模式切换、密度选择与渲染后端配置。",
          "Mutually exclusive radio groups and segmented pill controls for mode switching and configuration.",
        ),
        badge="ui_widgets",
        test_id="page-header-radio",
      ),
      @chrome.demo_grid([radio_card, seg_card]),
      api,
    ],
    test_id="page-comp-radio",
  )

  let toc : Array[(String, String)] = [
    ("radio-group", ci_pick(zh, "单选组", "Radio Group")),
    ("segmented", ci_pick(zh, "分段单选与禁用", "Segmented & Disabled")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.slider`.
fn render_slider_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let slider_val : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    (65.0 : Float),
  )
  let smooth_val : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    (42.0 : Float),
  )
  let locked_val : @ui_reactive.Signal[Float] = @ui_reactive.use_signal(
    (80.0 : Float),
  )

  let stepped_code =
    #|let pct = @ui_reactive.use_signal((65.0 : Float))
    #|@ui_widgets.slider(pct, min=0.0, max=100.0, step=5.0, width=220.0, label="Quality", test_id="demo-slider")
    #|@ui_widgets.progress_bar(fn() { pct.get() }, max=100.0, width=220.0, height=10.0)
  let stepped_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "步进滑块与联动进度条", "Stepped Slider & Linked Progress",
    ),
    description=ci_pick(
      zh, "0..100 范围、步长 5 的受控滑块，与 progress_bar 共享同一 Signal 实时联动，并支持方向键微调。",
      "Controlled 0..100 slider (step 5) sharing a single reactive Signal with progress_bar and keyboard arrow stepping.",
    ),
    code=stepped_code,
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
        ci_wrap_row(
          [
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
          gap=8.0,
        ),
      ])
    },
  )

  let cont_code =
    #|let smooth = @ui_reactive.use_signal((42.0 : Float))
    #|@ui_widgets.slider(smooth, min=0.0, max=100.0, step=1.0, width=220.0, label="Opacity")
    #|@ui_widgets.slider(locked, min=0.0, max=100.0, width=220.0, disabled=true, label="Locked")
  let cont_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "连续微调与禁用态", "Continuous & Disabled Slider",
    ),
    description=ci_pick(
      zh, "step=1.0 连续精细调节，实时驱动下方透明预览条，并展示 disabled=true 锁定态。",
      "Fine-grained step=1.0 slider driving a live readout alongside a disabled=true slider.",
    ),
    code=cont_code,
    test_id="demo-slider-continuous",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.slider(
          smooth_val,
          min=0.0,
          max=100.0,
          step=1.0,
          width=220.0,
          label=ci_pick(zh, "模糊强度", "Blur Strength"),
          test_id="sel-demo-slider-smooth",
        ),
        ci_readout_chip(
          fn() {
            let v = (smooth_val.get() + (0.5 : Float)).to_int()
            if ctx.is_zh() {
              "当前强度：\{v} px"
            } else {
              "Blur radius: \{v} px"
            }
          },
          test_id="sel-demo-slider-smooth-readout",
        ),
        @ui_widgets.divider(),
        @ui_widgets.slider(
          locked_val,
          min=0.0,
          max=100.0,
          step=5.0,
          width=220.0,
          label=ci_pick(
            zh, "已禁用滑块 (disabled=true)", "Disabled Slider (disabled=true)",
          ),
          disabled=true,
          test_id="sel-demo-slider-disabled",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="slider API", [
    (
      "value",
      "Signal[Float]",
      "-",
      ci_pick(zh, "受控浮点数值信号", "Controlled float value signal"),
    ),
    (
      "min / max / step",
      "Float",
      "0.0 / 100.0 / 1.0",
      ci_pick(
        zh, "最小值、最大值与步进增量", "Minimum, maximum, and step increment",
      ),
    ),
    (
      "width",
      "Float",
      "200.0",
      ci_pick(zh, "轨道像素宽度", "Slider track width in pixels"),
    ),
    (
      "label",
      "String",
      "\"\"",
      ci_pick(
        zh, "无障碍标签与标题文案", "Accessible label and heading",
      ),
    ),
    (
      "disabled",
      "Bool",
      "false",
      ci_pick(
        zh, "禁用拖拽与键盘调节", "Disable pointer drag and keyboard stepping",
      ),
    ),
    (
      "on_change",
      "(Float) -> Unit",
      "fn(_) {}",
      ci_pick(
        zh, "数值变化时触发的回调", "Callback invoked when value updates",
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
        title=ci_pick(zh, "滑块 Slider", "Slider"),
        subtitle=ci_pick(
          zh, "通过拖拽或方向键在连续/步进区间内选择数值，轻松与进度条或实时预览联动。",
          "Select continuous or stepped numeric values via drag or arrow keys, reactively linked to previews and progress bars.",
        ),
        badge="ui_widgets",
        test_id="page-header-slider",
      ),
      @chrome.demo_grid([stepped_card, cont_card]),
      api,
    ],
    test_id="page-comp-slider",
  )

  let toc : Array[(String, String)] = [
    ("stepped", ci_pick(zh, "步进滑块与联动", "Stepped & Linked")),
    (
      "continuous",
      ci_pick(zh, "连续微调与禁用", "Continuous & Disabled"),
    ),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.select` and `@ui_widgets.combobox`.
fn render_select_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let select_target = @ui_reactive.use_signal("native")
  let select_disabled = @ui_reactive.use_signal("release")
  let combo_pkg = @ui_reactive.use_signal("ui_widgets")

  let select_code =
    #|let target = @ui_reactive.use_signal("native")
    #|@ui_widgets.select(
    #|  target,
    #|  [("native", "Native AOT"), ("js", "JS / V8"), ("wasm-gc", "Wasm-GC")],
    #|  placeholder="Choose target...",
    #|  width=240.0,
    #|  test_id="demo-select",
    #|)
  let select_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "标准下拉选择 select", "Dropdown Select"),
    description=ci_pick(
      zh, "轻量悬浮下拉菜单，支持受控值绑定、自定义宽度、on_change 回调与 disabled=true 禁用态。",
      "Floating dropdown selector with controlled signal binding, custom width, on_change callback, and disabled state.",
    ),
    code=select_code,
    test_id="demo-select-basic",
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
            ctx.message("Target: \{v}", variant=@ui_widgets.ToastVariant::Info)
          },
        ),
        ci_text(
          ci_pick(
            zh, "禁用下拉框 (disabled=true)", "Disabled Select (disabled=true)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.select(
          select_disabled,
          [("release", "Release Profile (Locked)")],
          width=240.0,
          disabled=true,
          test_id="sel-demo-select-disabled",
        ),
        ci_readout_chip(
          fn() { "target=\{select_target.get()}" },
          tone=CiTone::Accent,
          test_id="sel-demo-select-readout",
        ),
      ])
    },
  )

  let combo_code =
    #|let pkg = @ui_reactive.use_signal("ui_widgets")
    #|@ui_widgets.combobox(
    #|  pkg,
    #|  [
    #|    ("ui_dsl", "ui_dsl — Declarative Layout"),
    #|    ("ui_widgets", "ui_widgets — Component Kit"),
    #|    ("ui_form", "ui_form — Reactive Form"),
    #|  ],
    #|  placeholder="Filter packages...",
    #|  test_id="demo-combobox",
    #|)
  let combo_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "可搜索组合框 combobox", "Searchable Combobox"),
    description=ci_pick(
      zh, "内置实时关键字过滤下拉列表，适合长列表包名、命令或城市检索。",
      "Dropdown with instant keyword filtering ideal for long option lists, package names, and quick lookup.",
    ),
    code=combo_code,
    test_id="demo-combobox-search",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.combobox(
          combo_pkg,
          [
            ("ui_dsl", "ui_dsl — Declarative Layout Tree"),
            ("ui_widgets", "ui_widgets — Desktop Component Kit"),
            ("ui_form", "ui_form — Reactive Form Validation"),
            ("ui_router", "ui_router — Typed ADT Routing"),
            ("ui_mcp", "ui_mcp — AI-Native MCP Server"),
            ("engine_core", "engine_core — 120Hz Layout & Motion"),
          ],
          placeholder=ci_pick(
            zh, "输入关键字过滤包名...", "Filter packages...",
          ),
          test_id="sel-demo-combobox",
        ),
        ci_readout_chip(
          fn() { "package=\{combo_pkg.get()}" },
          test_id="sel-demo-combobox-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="select & combobox API", [
    (
      "selected",
      "Signal[String]",
      "-",
      ci_pick(
        zh, "受控选中项值信号", "Controlled selected option signal",
      ),
    ),
    (
      "options",
      "Array[(String, String)]",
      "-",
      ci_pick(
        zh, "(value, label) 下拉选项列表", "Array of (value, label) pairs",
      ),
    ),
    (
      "placeholder",
      "String",
      "\"Select...\"",
      ci_pick(
        zh, "未选中或搜索框空值提示", "Placeholder shown when unselected or filtering",
      ),
    ),
    (
      "width / disabled",
      "Float / Bool",
      "220.0 / false",
      ci_pick(
        zh, "仅 select：宽度像素与禁用状态", "select only: pixel width and disabled state",
      ),
    ),
    (
      "on_change",
      "(String) -> Unit",
      "fn(_) {}",
      ci_pick(
        zh, "选择变更回调", "Callback invoked when selection changes",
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
        title=ci_pick(zh, "选择器 Select", "Select"),
        subtitle=ci_pick(
          zh, "单选下拉选择器与支持实时关键字过滤的组合框，自动处理浮层视口边界与键盘导航。",
          "Single-option dropdown selector and searchable combobox with viewport-clamped popovers and keyboard support.",
        ),
        badge="ui_widgets",
        test_id="page-header-select",
      ),
      @chrome.demo_grid([select_card, combo_card]),
      api,
    ],
    test_id="page-comp-select",
  )

  let toc : Array[(String, String)] = [
    ("select", ci_pick(zh, "标准下拉选择", "Dropdown Select")),
    ("combobox", ci_pick(zh, "可搜索组合框", "Searchable Combobox")),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.multi_select`.
fn render_multi_select_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let multi_pkgs : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "ui_dsl", "ui_widgets", "engine_core",
    ],
  )
  let simple_tags : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "windows", "macos",
    ],
  )
  let locked_tags : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "native", "aot",
    ],
  )

  let basic_code =
    #|let pkgs = @ui_reactive.use_signal(["ui_dsl", "ui_widgets", "engine_core"])
    #|@ui_widgets.multi_select(
    #|  pkgs,
    #|  [("ui_dsl", "ui_dsl"), ("ui_reactive", "ui_reactive"), ("ui_widgets", "ui_widgets"), ("engine_core", "engine_core")],
    #|  searchable=true,
    #|  max_tag_count=2,
    #|  width=260.0,
    #|  test_id="demo-multi-select",
    #|)
  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "可搜索多选与标签折叠 (max_tag_count)", "Searchable Multi-Select & +N Overflow",
    ),
    description=ci_pick(
      zh, "弹出层支持关键字搜索过滤与勾选状态同步，超出 max_tag_count=2 时自动折叠为 +N 计数徽章并支持一键清空。",
      "Searchable popover with live keyword filter, removable tag pills, +N overflow badge beyond max_tag_count=2, and clear-all.",
    ),
    code=basic_code,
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

  let states_code =
    #|@ui_widgets.multi_select(targets, [("windows", "Windows"), ("macos", "macOS"), ("linux", "Linux")], searchable=false, max_tag_count=4)
    #|@ui_widgets.multi_select(locked, [("native", "Native"), ("aot", "AOT")], disabled=true)
  let states_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "关闭搜索与禁用状态", "Non-Searchable & Disabled",
    ),
    description=ci_pick(
      zh, "选项较少时可设置 searchable=false 隐藏过滤输入框；设置 disabled=true 锁定多选标签。",
      "Set searchable=false for short option lists and disabled=true to lock selection pills.",
    ),
    code=states_code,
    test_id="demo-multi-select-states",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        ci_text(
          ci_pick(
            zh, "目标平台 (searchable=false)", "Target Platforms (searchable=false)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.multi_select(
          simple_tags,
          [("windows", "Windows"), ("macos", "macOS"), ("linux", "Linux")],
          searchable=false,
          max_tag_count=4,
          width=260.0,
          test_id="sel-demo-multi-simple",
        ),
        ci_text(
          ci_pick(
            zh, "禁用多选器 (disabled=true)", "Disabled MultiSelect (disabled=true)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.multi_select(
          locked_tags,
          [("native", "Native"), ("aot", "AOT")],
          disabled=true,
          width=260.0,
          test_id="sel-demo-multi-disabled",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="multi_select API", [
    (
      "selected",
      "Signal[Array[String]]",
      "-",
      ci_pick(
        zh, "受控多选值数组信号", "Controlled array signal of selected values",
      ),
    ),
    (
      "options",
      "Array[(String, String)]",
      "-",
      ci_pick(
        zh, "(value, label) 可选项数组", "Array of (value, label) options",
      ),
    ),
    (
      "placeholder",
      "String",
      "\"Select...\"",
      ci_pick(zh, "空值占位提示文案", "Placeholder when empty"),
    ),
    (
      "searchable",
      "Bool",
      "true",
      ci_pick(
        zh, "是否在浮层顶部显示搜索过滤框", "Show live search input inside the popover",
      ),
    ),
    (
      "max_tag_count",
      "Int32",
      "3",
      ci_pick(
        zh, "最多直接展示的标签数，超出后折叠为 +N", "Max visible pills before collapsing into +N",
      ),
    ),
    (
      "disabled / width",
      "Bool / Float",
      "false / 240.0",
      ci_pick(
        zh, "禁用状态与触发框宽度", "Disabled flag and trigger width",
      ),
    ),
    (
      "on_change",
      "(Array[String]) -> Unit",
      "fn(_) {}",
      ci_pick(
        zh, "多选列表变更回调", "Callback invoked when selected list changes",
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
        title=ci_pick(zh, "多选标签 MultiSelect", "MultiSelect"),
        subtitle=ci_pick(
          zh, "支持实时搜索过滤、可独立移除的标签胶囊、+N 折叠上限与一键清空的多选下拉器。",
          "Multi-select dropdown with live search filtering, removable tag pills, +N overflow cap, and clear-all.",
        ),
        badge="ui_widgets",
        test_id="page-header-multi-select",
      ),
      @chrome.demo_grid([basic_card, states_card]),
      api,
    ],
    test_id="page-comp-multi-select",
  )

  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "可搜索多选与折叠", "Searchable & Overflow")),
    (
      "states",
      ci_pick(zh, "无搜索与禁用态", "Non-Searchable & Disabled"),
    ),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.cascader`.
fn render_cascader_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let cascader_path : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "kaguya", "engine", "d3d11",
    ],
  )
  let sep_path : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
    "kaguya", "widgets", "form",
  ])
  let locked_path : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "targets", "native",
    ],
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

  let basic_code =
    #|let path = @ui_reactive.use_signal(["kaguya", "engine", "d3d11"])
    #|let options = [
    #|  @ui_widgets.CascaderOption::new(value="kaguya", label="Kaguya", children=[
    #|    @ui_widgets.CascaderOption::new(value="engine", label="Engine", children=[
    #|      @ui_widgets.CascaderOption::new(value="d3d11", label="D3D11"),
    #|      @ui_widgets.CascaderOption::new(value="metal", label="Metal"),
    #|    ]),
    #|  ]),
    #|]
    #|@ui_widgets.cascader(path, options, separator=" / ", clearable=true, width=260.0)
  let basic_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "多列层级联选与禁用选项", "Multi-Column Hierarchy & Disabled Option",
    ),
    description=ci_pick(
      zh, "点击父级展开子列、点击叶子节点回显完整路径面包屑（Targets 下 Wasm-GC 标记为 disabled=true），支持一键清空。",
      "Click parent nodes to reveal child columns and leaves to commit a breadcrumb path (includes disabled Wasm-GC entry under Targets) with clearable button.",
    ),
    code=basic_code,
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

  let sep_code =
    #|@ui_widgets.cascader(path, options, separator=" › ", clearable=false, width=260.0)
    #|@ui_widgets.cascader(locked, options, disabled=true, width=260.0)
  let sep_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "自定义路径分隔符与禁用态", "Custom Separator & Disabled",
    ),
    description=ci_pick(
      zh, "自定义路径分隔符（如 ' › '）并关闭清空按钮，或设置 disabled=true 锁定当前选中路径。",
      "Customize the breadcrumb separator (e.g. ' › ') with clearable=false, or lock the picker via disabled=true.",
    ),
    code=sep_code,
    test_id="demo-cascader-states",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        ci_text(
          ci_pick(
            zh, "自定义分隔符 (separator=\" › \")", "Custom separator (separator=\" › \")",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.cascader(
          sep_path,
          cascader_options,
          separator=" › ",
          clearable=false,
          width=260.0,
          test_id="sel-demo-cascader-sep",
        ),
        ci_text(
          ci_pick(
            zh, "禁用级联选择器 (disabled=true)", "Disabled Cascader (disabled=true)",
          ),
          size=12.0,
          weight=@ui_protocol.FontWeight::Medium,
          tone=CiTone::Secondary,
        ),
        @ui_widgets.cascader(
          locked_path,
          cascader_options,
          disabled=true,
          width=260.0,
          test_id="sel-demo-cascader-disabled",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="cascader & CascaderOption API", [
    (
      "path",
      "Signal[Array[String]]",
      "-",
      ci_pick(
        zh, "受控路径值数组信号（从根到叶）", "Controlled path array signal from root to leaf",
      ),
    ),
    (
      "options",
      "Array[CascaderOption]",
      "-",
      ci_pick(
        zh, "树形选项节点数组", "Hierarchical tree of CascaderOption items",
      ),
    ),
    (
      "separator",
      "String",
      "\" / \"",
      ci_pick(
        zh, "选中路径文本连接分隔符", "Delimiter between path segment labels",
      ),
    ),
    (
      "placeholder / clearable / disabled",
      "String / Bool / Bool",
      "\"Select...\" / true / false",
      ci_pick(
        zh, "占位提示、清空按钮与整体禁用状态", "Placeholder text, clear button, and disabled state",
      ),
    ),
    (
      "width / on_change",
      "Float / (Array[String]) -> Unit",
      "240.0 / fn(_) {}",
      ci_pick(
        zh, "触发框宽度与路径提交回调", "Trigger width and path commit callback",
      ),
    ),
    (
      "CascaderOption::new",
      "(value~, label~, children?, disabled?)",
      "children=[], disabled=false",
      ci_pick(
        zh, "构造树形级联节点，支持单项禁用", "Construct a tree option with optional children and disabled flag",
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
        title=ci_pick(zh, "级联选择 Cascader", "Cascader"),
        subtitle=ci_pick(
          zh, "多列联动树形层级选择器，支持逐级展开、单项禁用、路径面包屑回显与一键清空。",
          "Multi-column hierarchical tree selector with progressive drill-down, disabled nodes, breadcrumb readout, and clearable trigger.",
        ),
        badge="ui_widgets",
        test_id="page-header-cascader",
      ),
      @chrome.demo_grid([basic_card, sep_card]),
      api,
    ],
    test_id="page-comp-cascader",
  )

  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "多列层级联选", "Multi-Column Hierarchy")),
    (
      "states",
      ci_pick(zh, "自定义分隔符与禁用", "Separator & Disabled"),
    ),
    ("api", "API"),
  ]
  (page, toc)
}
