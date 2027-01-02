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

  let group_selected : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([
      "native", "hmr",
    ],
  )
  let check_all = @ui_reactive.use_signal(false)
  let indet_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "半选态 Indeterminate 与受控组", "Indeterminate & CheckboxGroup (min/max)",
    ),
    description=ci_pick(
      zh, "支持真实 indeterminate_when 三态全选联动，以及 checkbox_group 的 min=1 / max=3 选择上下限与单项禁用。",
      "Real tri-state indeterminate_when select-all synced with checkbox_group min=1/max=3 bounds and disabled_values.",
    ),
    code=(
      #|@ui_widgets.checkbox(all, indeterminate_when=fn() { n > 0 && n < 4 }, label="Select All")
      #|@ui_widgets.checkbox_group(selected, options, min=1, max=3, disabled_values=["legacy"])
    ),
    test_id="demo-checkbox-indeterminate",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.checkbox(
          check_all,
          label=ci_pick(zh, "全选特性", "Select All Features"),
          indeterminate_when=fn() {
            let n = group_selected.get().length()
            n > 0 && n < 3
          },
          test_id="cb-demo-indet-all",
          on_change=fn(next) {
            if next {
              group_selected.set(["native", "hmr", "mcp"])
            } else {
              group_selected.set(["native"])
            }
          },
        ),
        @ui_widgets.checkbox_group(
          group_selected,
          [
            ("native", "Native AOT"),
            ("hmr", "V8 HMR"),
            ("mcp", "MCP Agent"),
            ("legacy", "Legacy (Disabled)"),
          ],
          min=1,
          max=3,
          direction=@ui_protocol.Direction::Row,
          disabled_values=["legacy"],
          test_id="cb-demo-group-min-max",
        ),
        ci_readout_chip(
          fn() {
            let cur = group_selected.get()
            "selected (\{cur.length()}/3) = \{ci_join_strings(cur, ", ")}"
          },
          tone=CiTone::Accent,
        ),
      ])
    },
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "复选框 Checkbox", "Checkbox"),
        subtitle=ci_pick(
          zh, "支持独立勾选、三态半选 indeterminate 与带 min/max 上下限的 checkbox_group。",
          "Standalone checkboxes, tri-state indeterminate select-all, and bounded checkbox_group.",
        ),
        badge="ui_widgets",
        test_id="page-header-checkbox",
      ),
      @chrome.demo_grid([basic_card, group_card, indet_card]),
      api,
    ],
    test_id="page-comp-checkbox",
  )

  let toc : Array[(String, String)] = [
    ("basic", ci_pick(zh, "基础与禁用", "Basic & Disabled")),
    ("group", ci_pick(zh, "复选框组", "Checkbox Group")),
    (
      "indeterminate",
      ci_pick(
        zh, "半选态 Indeterminate 与受控组", "Indeterminate & CheckboxGroup (min/max)",
      ),
    ),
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

  let pg_sw_checked = @ui_reactive.use_signal(true)
  let pg_sw_size = @ui_reactive.use_signal("medium")
  let pg_sw_round = @ui_reactive.use_signal(true)
  let pg_sw_loading = @ui_reactive.use_signal(false)
  let pg_sw_disabled = @ui_reactive.use_signal(false)

  let switch_playground = @chrome.props_playground(
    ctx,
    title=ci_pick(
      zh, "交互式属性演练场", "Interactive Props Playground",
    ),
    description=ci_pick(
      zh, "实时组合 Switch 的尺寸、圆角/方形、加载态与禁用态，即时同步生成调用代码。",
      "Combine Switch size, round/square shape, loading, and disabled props live.",
    ),
    test_id="playground-switch",
    code_fn=fn() {
      let s_expr = match pg_sw_size.get() {
        "small" => "@ui_dsl.ControlSize::Small"
        "large" => "@ui_dsl.ControlSize::Large"
        _ => "@ui_dsl.ControlSize::Medium"
      }
      "@ui_widgets.switch_toggle(checked, label=\"Live Sync\", size=\{s_expr}, round=\{pg_sw_round.get()}, loading=\{pg_sw_loading.get()}, disabled=\{pg_sw_disabled.get()})"
    },
    controls=fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.segmented_control(
          pg_sw_size,
          [("small", "Small"), ("medium", "Medium"), ("large", "Large")],
          test_id="playground-switch-size",
        ),
        ci_wrap_row(
          [
            @ui_widgets.switch_toggle(
              pg_sw_round,
              label="round",
              test_id="playground-switch-round",
            ),
            @ui_widgets.switch_toggle(
              pg_sw_loading,
              label="loading",
              test_id="playground-switch-loading",
            ),
            @ui_widgets.switch_toggle(
              pg_sw_disabled,
              label="disabled",
              test_id="playground-switch-disabled",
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
                  pg_sw_size.get(),
                  pg_sw_round.get(),
                  pg_sw_loading.get(),
                  pg_sw_disabled.get(),
                ),
              ]
            },
            key=fn(p) { "\{p.0}-\{p.1}-\{p.2}-\{p.3}" },
            fn(p) {
              let size = match p.0 {
                "small" => @ui_dsl.ControlSize::Small
                "large" => @ui_dsl.ControlSize::Large
                _ => @ui_dsl.ControlSize::Medium
              }
              @ui_widgets.switch_toggle(
                pg_sw_checked,
                label=ci_pick(zh, "实时同步", "Live Sync"),
                size~,
                round=p.1,
                loading=p.2,
                disabled=p.3,
                test_id="playground-switch-live",
              )
            },
          ),
          ci_readout_chip(
            fn() { "checked = \{pg_sw_checked.get()}" },
            test_id="playground-switch-readout",
          ),
        ],
      )
    },
  )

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
      switch_playground,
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

  let radio_btn_val = @ui_reactive.use_signal("medium")
  let radio_btn_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "按钮式单选组 RadioButtonGroup", "RadioButtonGroup & Per-Item Disabled",
    ),
    description=ci_pick(
      zh, "使用 radio_button_group 渲染连体按钮单选栏，支持统一尺寸与 disabled_values 单项禁用。",
      "Joined button-style radio bar via radio_button_group with ControlSize and disabled_values.",
    ),
    code=(
      #|@ui_widgets.radio_button_group(val, [("small","Small"),("medium","Medium"),("large","Large")], disabled_values=["legacy"])
    ),
    test_id="demo-radio-button-group",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.radio_button_group(
          radio_btn_val,
          [
            ("small", "Small"),
            ("medium", "Medium"),
            ("large", "Large"),
            ("legacy", "Legacy"),
          ],
          disabled_values=["legacy"],
          test_id="radio-btn-group-demo",
        ),
        ci_readout_chip(
          fn() { "selected = \{radio_btn_val.get()}" },
          tone=CiTone::Accent,
        ),
      ])
    },
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "单选框 Radio", "Radio"),
        subtitle=ci_pick(
          zh, "互斥单选组与连体按钮式 RadioButtonGroup（独立分段切换器已拆分至 Segmented 页）。",
          "Mutually exclusive radio groups and joined RadioButtonGroup (standalone segmented control now has its own page).",
        ),
        badge="ui_widgets",
        test_id="page-header-radio",
      ),
      @chrome.demo_grid([radio_card, radio_btn_card, seg_card]),
      api,
    ],
    test_id="page-comp-radio",
  )

  let toc : Array[(String, String)] = [
    ("radio-group", ci_pick(zh, "单选组", "Radio Group")),
    (
      "radio-button",
      ci_pick(
        zh, "按钮式单选组 RadioButtonGroup", "RadioButtonGroup & Per-Item Disabled",
      ),
    ),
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

  let range_val : @ui_reactive.Signal[(Float, Float)] = @ui_reactive.use_signal(
    ((20.0 : Float), (75.0 : Float)),
  )
  let range_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "双滑块区间与刻度标记", "Dual-Thumb Range Slider & Marks",
    ),
    description=ci_pick(
      zh, "通过 range_slider 支持双滑块区间拖拽、悬浮数值提示与比例刻度 marks。",
      "Dual-thumb range_slider with crossover-safe dragging, hover tooltip, and proportional marks.",
    ),
    code=(
      #|@ui_widgets.range_slider(range_sig, min=0.0, max=100.0, step=5.0, marks=[(0.0,"0°C"),(50.0,"50°C"),(100.0,"100°C")])
    ),
    test_id="demo-slider-range",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.range_slider(
          range_val,
          min=0.0,
          max=100.0,
          step=5.0,
          width=260.0,
          marks=[(0.0, "0%"), (50.0, "50%"), (100.0, "100%")],
          test_id="slider-demo-range",
        ),
        ci_readout_chip(
          fn() {
            let (lo, hi) = range_val.get()
            "range = [\{lo.to_int()}%, \{hi.to_int()}%]"
          },
          tone=CiTone::Accent,
        ),
      ])
    },
  )

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "滑块 Slider", "Slider"),
        subtitle=ci_pick(
          zh, "通过拖拽或方向键选择单值或双滑块区间数值，支持悬浮 Tooltip 与刻度标记。",
          "Select single or dual-thumb range values via drag or arrow keys with tooltips and marks.",
        ),
        badge="ui_widgets",
        test_id="page-header-slider",
      ),
      @chrome.demo_grid([stepped_card, cont_card, range_card]),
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
    (
      "range",
      ci_pick(
        zh, "双滑块区间与刻度标记", "Dual-Thumb Range Slider & Marks",
      ),
    ),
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

  // 1. Single (with 4 live Naive UI switches)
  let s_child_only = @ui_reactive.use_signal(true)
  let s_strategy = @ui_reactive.use_signal(
    @ui_widgets.CascaderCheckStrategy::Child,
  )
  let _ = @ui_reactive.use_effect(fn() {
    s_strategy.set(
      if s_child_only.get() {
        @ui_widgets.CascaderCheckStrategy::Child
      } else {
        @ui_widgets.CascaderCheckStrategy::All
      },
    )
  })
  let s_show_path = @ui_reactive.use_signal(true)
  let s_hover = @ui_reactive.use_signal(false)
  let s_filter = @ui_reactive.use_signal(false)
  let single_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "单选", "Single"),
    description=ci_pick(
      zh, "实时切换 Child Check Strategy、Show Path、Hover Trigger、Filterable 四项属性。",
      "Live switches for Child Check Strategy, Show Path, Hover Trigger, and Filterable.",
    ),
    code="#|@ui_widgets.cascader(path, options, check_strategy_signal=..., show_path_signal=..., expand_on_hover_signal=..., filterable_signal=...)",
    test_id="demo-cascader",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_wrap_row(
          [
            @ui_widgets.switch_toggle(
              s_child_only,
              label="Child Check Strategy",
            ),
            @ui_widgets.switch_toggle(s_show_path, label="Show Path"),
            @ui_widgets.switch_toggle(s_hover, label="Hover Trigger"),
            @ui_widgets.switch_toggle(s_filter, label="Filterable"),
          ],
          gap=10.0,
        ),
        @ui_widgets.cascader(
          cascader_path,
          cascader_options,
          check_strategy_signal=s_strategy,
          show_path_signal=s_show_path,
          expand_on_hover_signal=s_hover,
          filterable_signal=s_filter,
          clearable=true,
          width=280.0,
          test_id="sel-demo-cascader",
        ),
        ci_readout_chip(
          fn() {
            let cur = cascader_path.get()
            if cur.is_empty() {
              "path = []"
            } else {
              let joined = ci_join_strings(cur, " / ")
              "path = [\{joined}]"
            }
          },
          test_id="sel-demo-cascader-readout",
        ),
      ])
    },
  )

  // 2. Multiple (with ALL 7 live Naive UI switches!)
  let m_child_only = @ui_reactive.use_signal(true)
  let m_strategy = @ui_reactive.use_signal(
    @ui_widgets.CascaderCheckStrategy::Child,
  )
  let _ = @ui_reactive.use_effect(fn() {
    m_strategy.set(
      if m_child_only.get() {
        @ui_widgets.CascaderCheckStrategy::Child
      } else {
        @ui_widgets.CascaderCheckStrategy::All
      },
    )
  })
  let m_cascade = @ui_reactive.use_signal(true)
  let m_show_path = @ui_reactive.use_signal(true)
  let m_hover = @ui_reactive.use_signal(false)
  let m_filter = @ui_reactive.use_signal(false)
  let m_resp_tag = @ui_reactive.use_signal(true)
  let m_max_tag : @ui_reactive.Signal[Int32?] = @ui_reactive.use_signal(Some(2))
  let _ = @ui_reactive.use_effect(fn() {
    m_max_tag.set(if m_resp_tag.get() { Some(2) } else { None })
  })
  let m_clear_filter = @ui_reactive.use_signal(true)
  let multi_sel : @ui_reactive.Signal[Array[Array[String]]] = @ui_reactive.use_signal([
      ["kaguya", "engine", "d3d11"],
      ["kaguya", "widgets", "form"],
    ],
  )
  let multiple_card = @chrome.demo_card(
    ctx,
    title=ci_pick(
      zh, "多项 (7 项实时属性开关)", "Multiple (7 Live Controls)",
    ),
    description=ci_pick(
      zh, "严格对标 Naive UI 多选级联：实时切换 Child Check Strategy、Cascade、Show Path、Hover Trigger、Filterable、Responsive MaxTagCount 与 clearFilterAfterSelect。",
      "Full 7-switch Naive UI Multiple Cascader playground with reactive strategy, cascade, showPath, hover, filterable, maxTagCount, and clearFilterAfterSelect.",
    ),
    code="#|@ui_widgets.cascader(path, options, multiple=true, selected_paths=multi, cascade_signal=..., check_strategy_signal=...)",
    test_id="demo-cascader-states",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        ci_wrap_row(
          [
            @ui_widgets.switch_toggle(
              m_child_only,
              label="Child Check Strategy",
            ),
            @ui_widgets.switch_toggle(m_cascade, label="Cascade"),
            @ui_widgets.switch_toggle(m_show_path, label="Show Path"),
            @ui_widgets.switch_toggle(m_hover, label="Hover Trigger"),
            @ui_widgets.switch_toggle(m_filter, label="Filterable"),
            @ui_widgets.switch_toggle(
              m_resp_tag,
              label="Responsive MaxTagCount",
            ),
            @ui_widgets.switch_toggle(
              m_clear_filter,
              label="clearFilterAfterSelect",
            ),
          ],
          gap=10.0,
        ),
        @ui_widgets.cascader(
          sep_path,
          cascader_options,
          multiple=true,
          selected_paths=multi_sel,
          cascade_signal=m_cascade,
          check_strategy_signal=m_strategy,
          show_path_signal=m_show_path,
          expand_on_hover_signal=m_hover,
          filterable_signal=m_filter,
          max_tag_count_signal=m_max_tag,
          clear_filter_after_select_signal=m_clear_filter,
          placeholder=ci_pick(zh, "没啥用的值", "Select multiple..."),
          width=320.0,
          test_id="sel-demo-cascader-sep",
        ),
      ])
    },
  )

  // 3. Size
  let sz_sm : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let sz_md : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let sz_lg : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let size_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "尺寸", "Size"),
    description=ci_pick(
      zh, "支持 Small / Medium / Large 三种触发框尺寸。", "Small, Medium, and Large cascader trigger heights.",
    ),
    code="#|@ui_widgets.cascader(v, opts, size=@ui_dsl.ControlSize::Small)",
    test_id="demo-cascader-size",
    fn() {
      @ui_dsl.column(gap=8.0, children=[
        @ui_widgets.cascader(
          sz_sm,
          cascader_options,
          size=@ui_dsl.ControlSize::Small,
          width=260.0,
        ),
        @ui_widgets.cascader(
          sz_md,
          cascader_options,
          size=@ui_dsl.ControlSize::Medium,
          width=260.0,
        ),
        @ui_widgets.cascader(
          sz_lg,
          cascader_options,
          size=@ui_dsl.ControlSize::Large,
          width=260.0,
        ),
      ])
    },
  )

  // 4. Single Lazy Load
  let lazy_opts = @ui_reactive.use_signal([
    @ui_widgets.CascaderOption::new(
      value="cn",
      label=ci_pick(zh, "中国", "China"),
      is_leaf=false,
    ),
    @ui_widgets.CascaderOption::new(
      value="jp",
      label=ci_pick(zh, "日本", "Japan"),
      is_leaf=false,
    ),
  ])
  let lazy_loading : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([],
  )
  let lazy_p : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let single_lazy_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "单选（异步）", "Single (Async Lazy)"),
    description=ci_pick(
      zh, "点击非叶节点触发 on_load 动态拉取子节点，支持 loading_values 行内加载指示。",
      "Dynamically load child columns on expand with `is_leaf=false` and `on_load`.",
    ),
    code="#|@ui_widgets.cascader(path, [], options_signal=opts, loading_values=loading, on_load=fn(p) { ... })",
    test_id="demo-cascader-single-lazy",
    fn() {
      @ui_widgets.cascader(
        lazy_p,
        [],
        options_signal=lazy_opts,
        loading_values=lazy_loading,
        on_load=fn(p) {
          if p.length() == 1 {
            let root_v = p[0]
            lazy_opts.update(fn(arr) {
              let out : Array[@ui_widgets.CascaderOption] = []
              for o in arr {
                if o.value == root_v && o.children.is_empty() {
                  let kids = if root_v == "cn" {
                    [
                      @ui_widgets.CascaderOption::new(
                        value="sh",
                        label=ci_pick(zh, "上海", "Shanghai"),
                      ),
                      @ui_widgets.CascaderOption::new(
                        value="sz",
                        label=ci_pick(zh, "深圳", "Shenzhen"),
                      ),
                    ]
                  } else {
                    [
                      @ui_widgets.CascaderOption::new(
                        value="tyo",
                        label=ci_pick(zh, "东京", "Tokyo"),
                      ),
                      @ui_widgets.CascaderOption::new(
                        value="osa",
                        label=ci_pick(zh, "大阪", "Osaka"),
                      ),
                    ]
                  }
                  out.push(
                    @ui_widgets.CascaderOption::new(
                      value=o.value,
                      label=o.label,
                      children=kids,
                      is_leaf=false,
                    ),
                  )
                } else {
                  out.push(o)
                }
              }
              out
            })
          }
        },
        width=260.0,
      )
    },
  )

  // 5. Multiple Lazy Load
  let mlazy_p : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let mlazy_multi : @ui_reactive.Signal[Array[Array[String]]] = @ui_reactive.use_signal([],
  )
  let multiple_lazy_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "多选（异步）", "Multiple (Async Lazy)"),
    description=ci_pick(
      zh, "异步懒加载与多选级联复选框组合使用。", "Combines lazy child loading with multi-select cascade checkboxes.",
    ),
    code="#|@ui_widgets.cascader(path, [], options_signal=opts, multiple=true, on_load=...)",
    test_id="demo-cascader-multiple-lazy",
    fn() {
      @ui_widgets.cascader(
        mlazy_p,
        [],
        options_signal=lazy_opts,
        multiple=true,
        selected_paths=mlazy_multi,
        width=260.0,
      )
    },
  )

  // 6. Action Slot
  let act_p : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let action_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "插槽 (Action)", "Action Slot"),
    description=ci_pick(
      zh, "通过 action 插槽在级联菜单底部嵌入自定义操作区。",
      "Render a custom footer inside the cascader popover via `action`.",
    ),
    code="#|@ui_widgets.cascader(path, opts, action=fn() { ... })",
    test_id="demo-cascader-action",
    fn() {
      @ui_widgets.cascader(
        act_p,
        cascader_options,
        action=fn() {
          ci_text(
            ci_pick(
              zh, "站在能分割世界的桥 · 底部操作区", "Custom footer action slot",
            ),
            size=12.0,
            tone=CiTone::Secondary,
          )
        },
        width=260.0,
        test_id="sel-demo-cascader-hover",
      )
    },
  )

  // 7. Virtual / Large
  let big_opts : Array[@ui_widgets.CascaderOption] = []
  for i in 1..<=24 {
    let kids : Array[@ui_widgets.CascaderOption] = []
    for j in 1..<=8 {
      kids.push(
        @ui_widgets.CascaderOption::new(
          value="v-\{i}-\{j}",
          label="Item \{i}-\{j}",
        ),
      )
    }
    big_opts.push(
      @ui_widgets.CascaderOption::new(
        value="v-\{i}",
        label="Group \{i}",
        children=kids,
      ),
    )
  }
  let big_p : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let virtual_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "大量数据滚动", "Large Dataset"),
    description=ci_pick(
      zh, "24×8 多级大数据集平滑滚动与快速检索。", "Smooth scrollable columns for 24×8 hierarchical datasets.",
    ),
    code="#|@ui_widgets.cascader(path, large_options, filterable=true)",
    test_id="demo-cascader-virtual",
    fn() { @ui_widgets.cascader(big_p, big_opts, filterable=true, width=260.0) },
  )

  // 8. Check Strategy
  let cs_mode = @ui_reactive.use_signal("all")
  let cs_sig = @ui_reactive.use_signal(@ui_widgets.CascaderCheckStrategy::All)
  let _ = @ui_reactive.use_effect(fn() {
    cs_sig.set(
      match cs_mode.get() {
        "parent" => @ui_widgets.CascaderCheckStrategy::Parent
        "child" => @ui_widgets.CascaderCheckStrategy::Child
        _ => @ui_widgets.CascaderCheckStrategy::All
      },
    )
  })
  let cs_p : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let cs_multi : @ui_reactive.Signal[Array[Array[String]]] = @ui_reactive.use_signal([],
  )
  let strategy_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "指定勾选策略", "Check Strategy"),
    description=ci_pick(
      zh, "切换 All / Parent / Child 三种回显策略。", "Switch between All, Parent, and Child checked value strategies.",
    ),
    code="#|@ui_widgets.cascader(p, opts, multiple=true, check_strategy_signal=cs)",
    test_id="demo-cascader-strategy",
    fn() {
      @ui_dsl.column(gap=10.0, children=[
        @ui_widgets.segmented_control(cs_mode, [
          ("all", "All"),
          ("parent", "Parent"),
          ("child", "Child"),
        ]),
        @ui_widgets.cascader(
          cs_p,
          cascader_options,
          multiple=true,
          selected_paths=cs_multi,
          check_strategy_signal=cs_sig,
          width=280.0,
        ),
      ])
    },
  )

  // 9. Custom Field / Separator
  let cf_p = @ui_reactive.use_signal(["kaguya", "widgets", "form"])
  let custom_field_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "自定义分隔符与路径", "Custom Separator & Path"),
    description=ci_pick(
      zh, "自定义路径分隔符（` › `）或仅显示叶节点标签（show_path=false）。",
      "Customize path separator or show leaf label only (`show_path=false`).",
    ),
    code="#|@ui_widgets.cascader(path, opts, separator=\" › \", show_path=false)",
    test_id="demo-cascader-custom-field",
    fn() {
      @ui_dsl.column(gap=8.0, children=[
        @ui_widgets.cascader(
          cf_p,
          cascader_options,
          separator=" › ",
          width=260.0,
        ),
        @ui_widgets.cascader(
          cf_p,
          cascader_options,
          show_path=false,
          width=260.0,
        ),
      ])
    },
  )

  // 10. Custom Render Label
  let cr_p : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let custom_render_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "自定义节点渲染", "Custom Render"),
    description=ci_pick(
      zh, "通过 render_label 为级联选项渲染图标与标签徽章。", "Customize option rows with icons and badges via `render_label`.",
    ),
    code="#|@ui_widgets.cascader(path, opts, render_label=fn(opt, active) { ... })",
    test_id="demo-cascader-custom-render",
    fn() {
      @ui_widgets.cascader(
        cr_p,
        cascader_options,
        render_label=fn(opt, active) {
          ci_text(
            if opt.children.is_empty() {
              "• \{opt.label}"
            } else {
              "▸ \{opt.label}"
            },
            size=12.5,
            tone=if active { CiTone::Accent } else { CiTone::Primary },
          )
        },
        width=260.0,
      )
    },
  )

  // 11. Disabled
  let disabled_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "禁用状态", "Disabled"),
    description=ci_pick(
      zh, "支持整体 disabled=true 以及单个选项 disabled=true。", "Supports whole-control and per-option disabled states.",
    ),
    code="#|@ui_widgets.cascader(locked, opts, disabled=true)",
    test_id="demo-cascader-disabled",
    fn() {
      @ui_widgets.cascader(
        locked_path,
        cascader_options,
        disabled=true,
        width=260.0,
        test_id="sel-demo-cascader-disabled",
      )
    },
  )

  // 12. Status (Warning & Error)
  let st_w : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let st_e : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let status_card = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "验证状态 (Status)", "Validation Status"),
    description=ci_pick(
      zh, "展示 Warning 与 Error 表单验证边框状态。", "Warning and Error validation border styles.",
    ),
    code="#|@ui_widgets.cascader(v, opts, status=@ui_widgets.InputStatus::Warning)",
    test_id="demo-cascader-status",
    fn() {
      @ui_dsl.column(gap=8.0, children=[
        @ui_widgets.cascader(
          st_w,
          cascader_options,
          status=@ui_widgets.InputStatus::Warning,
          width=260.0,
        ),
        @ui_widgets.cascader(
          st_e,
          cascader_options,
          status=@ui_widgets.InputStatus::Error,
          width=260.0,
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="cascader API", [
    (
      "selected_path / selected_paths",
      "Signal",
      "-",
      ci_pick(zh, "单选/多选路径信号", "Single/multiple path signal"),
    ),
    (
      "multiple / cascade / check_strategy",
      "Bool / Enum",
      "false / true / Child",
      ci_pick(
        zh, "多选、级联联动与回显策略（均支持 *_signal 动态切换）",
        "Multi-select, cascade, and strategy (all support reactive signals)",
      ),
    ),
    (
      "show_path / max_tag_count / clear_filter_after_select",
      "Bool / Int32?",
      "true / None / true",
      ci_pick(
        zh, "路径回显、折叠标签数与选中后清空过滤词", "Path display, tag collapse, and clear-filter-after-select",
      ),
    ),
    (
      "expand_on_hover / filterable",
      "Bool",
      "false / false",
      ci_pick(
        zh, "悬浮展开与关键词过滤", "Hover trigger and searchable filter",
      ),
    ),
    (
      "options_signal / loading_values / on_load",
      "Signal / Fn?",
      "None",
      ci_pick(
        zh, "异步懒加载数据源与加载状态", "Async lazy loading data & spinner",
      ),
    ),
    (
      "render_label / action / size / status",
      "Fn? / Enum",
      "None / Medium",
      ci_pick(
        zh, "自定义节点、底部操作插槽、尺寸与校验态", "Custom option, footer slot, size, and status",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "级联选择 Cascader", "Cascader"),
        subtitle=ci_pick(
          zh, "完整对标 Naive UI 的 12 组级联选择演示：单选/多选 7 项实时属性开关、异步懒加载、勾选策略、自定义渲染、验证状态与操作插槽。",
          "Full 12-demo Naive UI Cascader showcase with 7 live multiple switches, async lazy loading, check strategy, custom render, statuses, and action slot.",
        ),
        badge="ui_widgets",
        test_id="page-header-cascader",
      ),
      @chrome.demo_grid([
        single_card, multiple_card, size_card, single_lazy_card, multiple_lazy_card,
        action_card, virtual_card, strategy_card, custom_field_card, custom_render_card,
        disabled_card, status_card,
      ]),
      api,
    ],
    test_id="page-comp-cascader",
  )

  let toc : Array[(String, String)] = [
    ("single", ci_pick(zh, "单选与多选 (7 开关)", "Single & Multiple")),
    ("lazy", ci_pick(zh, "异步懒加载与插槽", "Async Lazy & Action")),
    (
      "strategy",
      ci_pick(zh, "策略、自定义与状态", "Strategy, Custom & Status"),
    ),
    ("api", "API"),
  ]
  (page, toc)
}

///|
/// Dedicated showcase page for `@ui_widgets.tree_select` (all 11 Naive UI TreeSelect demos).
fn render_tree_select_page(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let zh = ctx.is_zh_peek()
  let sample_tree : Array[@ui_base.HeadlessTreeItem] = [
    { id: "rubber", label: "Rubber Soul", depth: 0, has_children: true, },
    { id: "drive", label: "Drive My Car", depth: 1, has_children: false, },
    { id: "norwegian", label: "Norwegian Wood", depth: 1, has_children: false, },
    { id: "michelle", label: "Michelle", depth: 1, has_children: false, },
    { id: "letitbe", label: "Let It Be", depth: 0, has_children: true, },
    {
      id: "across",
      label: "Across The Universe",
      depth: 1,
      has_children: false,
    },
    { id: "getback", label: "Get Back", depth: 1, has_children: false, },
  ]
  let basic_v = @ui_reactive.use_signal("drive")
  let path_v = @ui_reactive.use_signal("norwegian")
  let multi_dummy = @ui_reactive.use_signal("")
  let multi_keys = @ui_reactive.use_signal(["drive", "getback"])
  let chk_dummy = @ui_reactive.use_signal("")
  let chk_keys = @ui_reactive.use_signal(["drive"])
  let strat_mode = @ui_reactive.use_signal("all")
  let strat_sig = @ui_reactive.use_signal(@ui_widgets.TreeCheckStrategy::All)
  let _ = @ui_reactive.use_effect(fn() {
    strat_sig.set(
      match strat_mode.get() {
        "parent" => @ui_widgets.TreeCheckStrategy::Parent
        "child" => @ui_widgets.TreeCheckStrategy::Child
        _ => @ui_widgets.TreeCheckStrategy::All
      },
    )
  })
  let strat_dummy = @ui_reactive.use_signal("")
  let strat_keys = @ui_reactive.use_signal(["drive", "norwegian"])
  let line_v = @ui_reactive.use_signal("")
  let filt_v = @ui_reactive.use_signal("")
  let act_v = @ui_reactive.use_signal("")
  let async_v = @ui_reactive.use_signal("")
  let async_items : @ui_reactive.Signal[Array[@ui_base.HeadlessTreeItem]] = @ui_reactive.use_signal([
      {
        id: "r1",
        label: ci_pick(zh, "亚洲区", "Asia"),
        depth: 0,
        has_children: true,
      },
      {
        id: "r2",
        label: ci_pick(zh, "欧洲区", "Europe"),
        depth: 0,
        has_children: true,
      },
    ],
  )
  let async_loaded : Ref[Bool] = Ref(false)
  let st_w = @ui_reactive.use_signal("")
  let st_e = @ui_reactive.use_signal("")
  let file_v = @ui_reactive.use_signal("")

  let c1 = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "基础用法", "Basic"),
    description=ci_pick(
      zh, "单选树形下拉选择器。", "Basic single-select TreeSelect.",
    ),
    code="#|@ui_widgets.tree_select(val, items)",
    test_id="demo-ts-basic",
    fn() {
      @ui_widgets.tree_select(
        basic_v,
        sample_tree,
        default_expand_all=true,
        test_id="ts-demo-basic",
      )
    },
  )
  let c2 = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "显示完整路径", "Show Path"),
    description=ci_pick(
      zh, "通过 show_path=true 和自定义 separator 显示完整祖先路径。",
      "Show full ancestor path with `show_path=true` and custom `separator`.",
    ),
    code="#|@ui_widgets.tree_select(val, items, show_path=true, separator=\" / \")",
    test_id="demo-ts-path",
    fn() {
      @ui_widgets.tree_select(
        path_v,
        sample_tree,
        show_path=true,
        separator=" / ",
        default_expand_all=true,
      )
    },
  )
  let c3 = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "多选", "Multiple"),
    description=ci_pick(
      zh, "支持多选标签胶囊与 max_tag_count 折叠。", "Multi-selection with removable tag chips and `max_tag_count`.",
    ),
    code="#|@ui_widgets.tree_select(s, items, multiple=true, selected_keys=keys)",
    test_id="demo-ts-multiple",
    fn() {
      @ui_widgets.tree_select(
        multi_dummy,
        sample_tree,
        multiple=true,
        selected_keys=multi_keys,
        max_tag_count=2,
        default_expand_all=true,
        width=280.0,
      )
    },
  )
  let c4 = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "勾选 (Checkbox + Cascade)", "Checkable & Cascade"),
    description=ci_pick(
      zh, "开启 checkable 与 cascade 实现父子节点级联复选。", "Tri-state cascade checkboxes inside TreeSelect.",
    ),
    code="#|@ui_widgets.tree_select(s, items, checkable=true, cascade=true, selected_keys=keys)",
    test_id="demo-ts-checkbox",
    fn() {
      @ui_widgets.tree_select(
        chk_dummy,
        sample_tree,
        checkable=true,
        cascade=true,
        selected_keys=chk_keys,
        default_expand_all=true,
        width=280.0,
      )
    },
  )
  let c5 = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "指定勾选策略", "Check Strategy"),
    description=ci_pick(
      zh, "实时切换 All / Parent / Child 勾选回显策略。", "Switch between All, Parent, and Child check strategies.",
    ),
    code="#|@ui_widgets.tree_select(s, items, checkable=true, cascade=true, check_strategy_signal=cs)",
    test_id="demo-ts-strategy",
    fn() {
      @ui_dsl.column(gap=8.0, children=[
        @ui_widgets.segmented_control(strat_mode, [
          ("all", "All"),
          ("parent", "Parent"),
          ("child", "Child"),
        ]),
        @ui_widgets.tree_select(
          strat_dummy,
          sample_tree,
          checkable=true,
          cascade=true,
          check_strategy_signal=strat_sig,
          selected_keys=strat_keys,
          default_expand_all=true,
          width=280.0,
        ),
      ])
    },
  )
  let c6 = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "显示连接线", "Show Line"),
    description=ci_pick(
      zh, "开启 show_line=true 渲染层级缩进连接线。", "Render vertical tree connector lines via `show_line=true`.",
    ),
    code="#|@ui_widgets.tree_select(val, items, show_line=true)",
    test_id="demo-ts-line",
    fn() {
      @ui_widgets.tree_select(
        line_v,
        sample_tree,
        show_line=true,
        default_expand_all=true,
      )
    },
  )
  let c7 = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "可过滤", "Filterable"),
    description=ci_pick(
      zh, "内置搜索框实时过滤树节点并自动展开匹配分支。", "Built-in live search input filtering tree branches automatically.",
    ),
    code="#|@ui_widgets.tree_select(val, items, filterable=true)",
    test_id="demo-ts-filter",
    fn() {
      @ui_widgets.tree_select(
        filt_v,
        sample_tree,
        filterable=true,
        default_expand_all=true,
      )
    },
  )
  let c8 = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "操作插槽 (Action)", "Action Slot"),
    description=ci_pick(
      zh, "在下拉树底部插入自定义操作区。", "Render custom footer content below the dropdown tree via `action`.",
    ),
    code="#|@ui_widgets.tree_select(val, items, action=fn() { ... })",
    test_id="demo-ts-action",
    fn() {
      @ui_widgets.tree_select(act_v, sample_tree, default_expand_all=true, action=fn() {
        ci_text(
          ci_pick(
            zh, "底部自定义操作槽位", "Custom footer action slot",
          ),
          size=12.0,
          tone=CiTone::Secondary,
        )
      })
    },
  )
  let c9 = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "异步加载", "Async Load"),
    description=ci_pick(
      zh, "展开父节点时通过 on_load 动态追加子项。", "Lazy-load child nodes on expand via `items_signal` + `on_load`.",
    ),
    code="#|@ui_widgets.tree_select(val, [], items_signal=sig, on_load=fn(id) { ... })",
    test_id="demo-ts-async",
    fn() {
      @ui_widgets.tree_select(async_v, [], items_signal=async_items, on_load=fn(
        _id,
      ) {
        if !async_loaded.val {
          async_loaded.val = true
          async_items.set([
            {
              id: "r1",
              label: ci_pick(zh, "亚洲区", "Asia"),
              depth: 0,
              has_children: true,
            },
            {
              id: "r1-sh",
              label: ci_pick(zh, "上海节点", "Shanghai"),
              depth: 1,
              has_children: false,
            },
            {
              id: "r1-tyo",
              label: ci_pick(zh, "东京节点", "Tokyo"),
              depth: 1,
              has_children: false,
            },
            {
              id: "r2",
              label: ci_pick(zh, "欧洲区", "Europe"),
              depth: 0,
              has_children: true,
            },
            {
              id: "r2-fra",
              label: ci_pick(zh, "法兰克福", "Frankfurt"),
              depth: 1,
              has_children: false,
            },
          ])
        }
      })
    },
  )
  let c10 = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "验证状态", "Status"),
    description=ci_pick(
      zh, "支持 Warning 与 Error 验证边框态。", "Warning and Error validation status borders.",
    ),
    code="#|@ui_widgets.tree_select(v, items, status=Warning)",
    test_id="demo-ts-status",
    fn() {
      @ui_dsl.column(gap=8.0, children=[
        @ui_widgets.tree_select(
          st_w,
          sample_tree,
          status=@ui_widgets.InputStatus::Warning,
        ),
        @ui_widgets.tree_select(
          st_e,
          sample_tree,
          status=@ui_widgets.InputStatus::Error,
        ),
      ])
    },
  )
  let c11 = @chrome.demo_card(
    ctx,
    title=ci_pick(zh, "文件选择器 (File Picker)", "File Picker"),
    description=ci_pick(
      zh, "配合 file_tree=true 与 override_default_node_click_behavior 仅允许选择文件、点击文件夹自动展开。",
      "File picker mode: clicking folders toggles expand while clicking files selects.",
    ),
    code="#|@ui_widgets.tree_select(v, items, file_tree=true, override_default_node_click_behavior=...)",
    test_id="demo-ts-file",
    fn() {
      @ui_widgets.tree_select(
        file_v,
        sample_tree,
        file_tree=true,
        show_path=true,
        override_default_node_click_behavior=fn(it) {
          if it.has_children {
            @ui_widgets.TreeClickBehavior::ToggleExpand
          } else {
            @ui_widgets.TreeClickBehavior::Default
          }
        },
      )
    },
  )

  let api = @chrome.api_table(ctx, title="tree_select API", [
    (
      "selected / selected_keys",
      "Signal",
      "-",
      ci_pick(zh, "单选/多选值信号", "Single/multiple selection signal"),
    ),
    (
      "multiple / checkable / cascade / check_strategy",
      "Bool / Enum",
      "false / false / false / All",
      ci_pick(
        zh, "多选、复选框级联与策略", "Multiple tags, cascade checkboxes, and strategy",
      ),
    ),
    (
      "filterable / show_path / show_line / file_tree",
      "Bool",
      "false",
      ci_pick(
        zh, "搜索过滤、完整路径、连接线与文件树模式", "Filterable, full path, connector lines, and file-tree",
      ),
    ),
    (
      "items_signal / loading_ids / on_load",
      "Signal / Fn?",
      "None",
      ci_pick(zh, "异步加载数据源与回调", "Async lazy loading"),
    ),
    (
      "action / status / size / disabled",
      "Fn? / Enum",
      "None / Medium",
      ci_pick(
        zh, "底部插槽、校验状态、尺寸与禁用", "Footer slot, validation status, size, and disabled",
      ),
    ),
  ])

  let page = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=ci_pick(zh, "树型选择 TreeSelect", "TreeSelect"),
        subtitle=ci_pick(
          zh, "完整对标 Naive UI 的 11 组树型选择演示：基础、路径、多选、复选级联、勾选策略、连接线、搜索过滤、操作插槽、异步加载、验证状态与文件选择器。",
          "Full 11-demo Naive UI TreeSelect showcase: basic, path, multiple, checkable, strategy, show-line, filterable, action, async, status, and file picker.",
        ),
        badge="ui_widgets",
        test_id="page-header-tree-select",
      ),
      @chrome.demo_grid([c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11]),
      api,
    ],
    test_id="page-comp-tree-select",
  )

  let toc : Array[(String, String)] = [
    (
      "basic",
      ci_pick(zh, "基础与多选勾选", "Basic, Multiple & Checkable"),
    ),
    (
      "async",
      ci_pick(
        zh, "过滤、异步与文件选择", "Filter, Async & File Picker",
      ),
    ),
    ("api", "API"),
  ]
  (page, toc)
}
