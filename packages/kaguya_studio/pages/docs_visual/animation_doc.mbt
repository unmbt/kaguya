///|
#derive(Eq)
priv struct StaggerCardItem {
  id : String
  label_zh : String
  label_en : String
  tag : String
}

///|
fn make_stagger_batch(gen : Int32) -> Array[StaggerCardItem] {
  [
    {
      id: "g\{gen}-1",
      label_zh: "渲染线程物理轨道",
      label_en: "Render-Thread Track Arena",
      tag: "120Hz",
    },
    {
      id: "g\{gen}-2",
      label_zh: "解析二阶弹簧阻尼器",
      label_en: "Analytic Spring Damper",
      tag: "Spring",
    },
    {
      id: "g\{gen}-3",
      label_zh: "FLIP 布局几何插值",
      label_en: "FLIP Layout Geometry",
      tag: "Layout",
    },
    {
      id: "g\{gen}-4",
      label_zh: "跨层级共享元素过渡",
      label_en: "Shared-Element Morph",
      tag: "Hero",
    },
  ]
}

///|
fn spring_race_lane(
  label : String,
  spec : String,
  shifted : @ui_reactive.Signal[Bool],
  transition : @ui_protocol.Transition,
  color_fn : (@ui_dsl.ThemeTokens) -> @ui_protocol.Color,
  test_id : String,
) -> @ui_dsl.Node {
  let pill = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(88.0),
      @ui_dsl.h(26.0),
      @ui_dsl.radius(13.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.bg_dyn(fn() { color_fn(@ui_dsl.use_theme()) }),
      @ui_dsl.animate(transition),
      @ui_dsl.transform_dyn(fn() {
        if shifted.get() {
          @ui_protocol.Transform2D::translate((140.0 : Float), (0.0 : Float))
        } else {
          @ui_protocol.Transform2D::identity()
        }
      }),
    ]),
    test_id~,
    children=[
      vdoc_text(label, size=11.5, weight=@ui_protocol.FontWeight::SemiBold, color_fn=fn(
        t,
      ) {
        t.text_on_accent
      }),
    ],
  )

  let track = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w_fill(),
      @ui_dsl.min_height(@ui_protocol.Size::Px(36.0)),
      @ui_dsl.pad_xy(6.0, 5.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[pill],
  )

  @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=4.0, children=[
    @ui_dsl.row(style=@ui_dsl.Style::row_between(gap_px=8.0), children=[
      vdoc_text(label, size=12.5, weight=@ui_protocol.FontWeight::SemiBold, color_fn=fn(
        t,
      ) {
        t.text_primary
      }),
      vdoc_text(spec, size=11.5, color_fn=fn(t) { t.text_muted }),
    ]),
    track,
  ])
}

///|
fn spring_comparison_demo(
  ctx : @core.StudioContext,
  is_zh : Bool,
) -> @ui_dsl.Node {
  let shifted = @ui_reactive.use_signal(false)
  let code =
    #|let shifted = @ui_reactive.use_signal(false)
    #|let bouncy = @ui_protocol.Transition::spring_duration(
    #|  duration_s=0.65,
    #|  bounce=0.35,
    #|)
    #|@ui_dsl.row(
    #|  style=@ui_dsl.Style::of([
    #|    @ui_dsl.animate(bouncy),
    #|    @ui_dsl.transform_dyn(fn() {
    #|      if shifted.get() {
    #|        @ui_protocol.Transform2D::translate(140.0, 0.0)
    #|      } else {
    #|        @ui_protocol.Transform2D::identity()
    #|      }
    #|    }),
    #|  ]),
    #|)
  @chrome.demo_card(
    ctx,
    title=if is_zh {
      "弹簧物理曲线实时对比"
    } else {
      "Spring Curve Comparison"
    },
    description=if is_zh {
      "切换目标状态，同时观察 Snappy、Smooth 与 Bouncy 三条渲染线程物理轨道的响应与过冲差异。"
    } else {
      "Toggle the target state to watch Snappy, Smooth, and Bouncy render-thread spring tracks race side by side."
    },
    code~,
    test_id="doc-anim-springs",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          gap=10.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              if is_zh {
                "切换目标位置"
              } else {
                "Toggle Target"
              },
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="doc-anim-springs-toggle",
              on_click=fn() { shifted.update(fn(v) { !v }) },
            ),
            vdoc_text_dyn(
              fn() {
                if shifted.get() {
                  if is_zh {
                    "当前目标：tx = +140px（可随时打断回弹）"
                  } else {
                    "Target: tx = +140px (interruptible mid-flight)"
                  }
                } else if is_zh {
                  "当前目标：tx = 0px（起点）"
                } else {
                  "Target: tx = 0px (origin)"
                }
              },
              size=12.5,
              color_fn=fn(t) { t.text_secondary },
            ),
          ],
        ),
        spring_race_lane(
          "Snappy",
          "Transition::snappy()",
          shifted,
          @ui_protocol.Transition::snappy(),
          fn(t) { t.accent_primary },
          "doc-anim-pill-snappy",
        ),
        spring_race_lane(
          "Smooth",
          "Transition::smooth()",
          shifted,
          @ui_protocol.Transition::smooth(),
          fn(t) { t.success },
          "doc-anim-pill-smooth",
        ),
        spring_race_lane(
          "Bouncy",
          "spring_duration(0.65s, bounce=0.35)",
          shifted,
          @ui_protocol.Transition::spring_duration(duration_s=0.65, bounce=0.35),
          fn(t) { t.warning },
          "doc-anim-pill-bouncy",
        ),
      ])
    },
  )
}

///|
fn staggered_list_demo(ctx : @core.StudioContext, is_zh : Bool) -> @ui_dsl.Node {
  let gen : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1)
  let seq : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(5)
  let items = @ui_reactive.use_signal(make_stagger_batch(1))
  let code =
    #|@ui_dsl.for_each(
    #|  fn() { items.get() },
    #|  key=fn(item) { item.id },
    #|  stagger_ms=45.0,
    #|  enter_ty=16.0,
    #|  enter_transition=@ui_protocol.Transition::spring_duration(
    #|    duration_s=0.48,
    #|    bounce=0.18,
    #|  ),
    #|  fn(item) { render_row(item) },
    #|)
  @chrome.demo_card(
    ctx,
    title=if is_zh {
      "交错入场列表（Staggered Enter）"
    } else {
      "Staggered List Enter"
    },
    description=if is_zh {
      "在 for_each 上声明 stagger_ms 与 enter_ty，新挂载列表项会自动按序延迟弹簧入场。"
    } else {
      "Configure stagger_ms and enter_ty on for_each so newly mounted items spring in with cascading delays."
    },
    code~,
    test_id="doc-anim-stagger",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(gap=8.0, flex_wrap=@ui_protocol.FlexWrap::Wrap, children=[
          @ui_widgets.button(
            if is_zh {
              "重播交错入场"
            } else {
              "Replay Stagger"
            },
            variant=@ui_widgets.ButtonVariant::Primary,
            test_id="doc-anim-stagger-replay",
            on_click=fn() {
              let next_g = gen.peek() + 1
              gen.set(next_g)
              items.set(make_stagger_batch(next_g))
            },
          ),
          @ui_widgets.button(
            if is_zh {
              "追加一项"
            } else {
              "Add Item"
            },
            variant=@ui_widgets.ButtonVariant::Secondary,
            test_id="doc-anim-stagger-add",
            on_click=fn() {
              let n = seq.peek()
              seq.set(n + 1)
              let next = items.peek().copy()
              next.push({
                id: "extra-\{n}",
                label_zh: "动态新增轨道 #\{n}",
                label_en: "Dynamic Track #\{n}",
                tag: "New",
              })
              items.set(next)
            },
          ),
          @ui_widgets.button(
            if is_zh {
              "重置"
            } else {
              "Reset"
            },
            variant=@ui_widgets.ButtonVariant::Ghost,
            test_id="doc-anim-stagger-reset",
            on_click=fn() {
              let next_g = gen.peek() + 1
              gen.set(next_g)
              seq.set(5)
              items.set(make_stagger_batch(next_g))
            },
          ),
        ]),
        {
          let stagger_list = @ui_dsl.for_each(
            fn() { items.get() },
            key=fn(item) { item.id },
            gap=8.0,
            stagger_ms=45.0,
            enter_ty=16.0,
            enter_transition=@ui_protocol.Transition::spring_duration(
              duration_s=0.48,
              bounce=0.18,
            ),
            test_id="doc-anim-stagger-list",
            fn(item) {
              @ui_dsl.row(
                style=@ui_dsl.Style::of([
                  @ui_dsl.w_fill(),
                  @ui_dsl.pad_xy(12.0, 9.0),
                  @ui_dsl.align(@ui_protocol.Align::Center),
                  @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                  @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                  @ui_dsl.bg_dyn(fn() {
                    @ui_dsl.use_theme().bg_surface_secondary
                  }),
                  @ui_dsl.border_dyn(fn() {
                    (1.0, @ui_dsl.use_theme().border_subtle)
                  }),
                  @ui_dsl.animate(@ui_dsl.theme_transition()),
                ]),
                children=[
                  vdoc_text(
                    if is_zh {
                      item.label_zh
                    } else {
                      item.label_en
                    },
                    size=13.0,
                    weight=@ui_protocol.FontWeight::Medium,
                    color_fn=fn(t) { t.text_primary },
                  ),
                  @ui_widgets.badge(
                    item.tag,
                    variant=@ui_widgets.BadgeVariant::Accent,
                  ),
                ],
              )
            },
          )
          @ui_protocol.emit_set_layout(stagger_list.id(), {
            ..@ui_protocol.LayoutStyle::empty(),
            width: Some(@ui_protocol.Size::Fill),
            align: Some(@ui_protocol.Align::Stretch),
          })
          stagger_list
        },
      ])
    },
  )
}

///|
fn shared_element_flip_demo(
  ctx : @core.StudioContext,
  is_zh : Bool,
) -> @ui_dsl.Node {
  let expanded = @ui_reactive.use_signal(false)
  let code =
    #|@ui_dsl.show(
    #|  fn() { expanded.get() },
    #|  fallback=fn() {
    #|    @ui_dsl.row(
    #|      style=@ui_dsl.Style::of([
    #|        @ui_dsl.shared_id("doc-anim-hero"),
    #|        @ui_dsl.animate_layout(enabled=true),
    #|        @ui_dsl.animate(@ui_protocol.Transition::smooth()),
    #|      ]),
    #|      children=[...],
    #|    )
    #|  },
    #|  fn() {
    #|    @ui_dsl.column(
    #|      style=@ui_dsl.Style::of([
    #|        @ui_dsl.shared_id("doc-anim-hero"),
    #|        @ui_dsl.animate_layout(enabled=true),
    #|        @ui_dsl.animate(@ui_protocol.Transition::smooth()),
    #|      ]),
    #|      children=[...],
    #|    )
    #|  },
    #|)
  @chrome.demo_card(
    ctx,
    title=if is_zh {
      "共享元素与 FLIP 布局过渡"
    } else {
      "Shared Element & FLIP Layout Transition"
    },
    description=if is_zh {
      "紧凑行与展开详情卡片共享同一个 shared_id(\"doc-anim-hero\") 并启用 animate_layout，切换时自动计算边界差并平滑变形。"
    } else {
      "Compact row and expanded detail card share shared_id(\"doc-anim-hero\") with animate_layout(enabled=true) for smooth FLIP geometry morphing."
    },
    code~,
    test_id="doc-anim-shared",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
          @ui_widgets.button(
            if is_zh {
              "切换紧凑 / 展开详情"
            } else {
              "Toggle Compact / Expanded"
            },
            variant=@ui_widgets.ButtonVariant::Primary,
            test_id="doc-anim-shared-toggle",
            on_click=fn() { expanded.update(fn(v) { !v }) },
          ),
          vdoc_text_dyn(
            fn() {
              if expanded.get() {
                if is_zh {
                  "模式：展开详情卡"
                } else {
                  "Mode: Expanded Card"
                }
              } else if is_zh {
                "模式：紧凑列表行"
              } else {
                "Mode: Compact Row"
              }
            },
            size=12.5,
            color_fn=fn(t) { t.text_secondary },
          ),
        ]),
        @ui_dsl.show(
          fn() { expanded.get() },
          fallback=fn() {
            @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.pad_xy(14.0, 10.0),
                @ui_dsl.gap(12.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_md }),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
                @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border) }),
                @ui_dsl.shared_id("doc-anim-hero"),
                @ui_dsl.animate_layout(enabled=true),
                @ui_dsl.animate(@ui_protocol.Transition::smooth()),
              ]),
              test_id="doc-anim-hero-compact",
              children=[
                @ui_dsl.row(gap=10.0, align=@ui_protocol.Align::Center, children=[
                  @ui_dsl.row(
                    style=@ui_dsl.Style::of([
                      @ui_dsl.w(32.0),
                      @ui_dsl.h(32.0),
                      @ui_dsl.radius(8.0),
                      @ui_dsl.align(@ui_protocol.Align::Center),
                      @ui_dsl.justify(@ui_protocol.Justify::Center),
                      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
                    ]),
                    children=[
                      vdoc_text(
                        "K",
                        size=15.0,
                        weight=@ui_protocol.FontWeight::Bold,
                        color_fn=fn(t) { t.text_on_accent },
                      ),
                    ],
                  ),
                  @ui_dsl.column(gap=2.0, children=[
                    vdoc_text(
                      if is_zh {
                        "Kaguya 120Hz 渲染轨道"
                      } else {
                        "Kaguya 120Hz Track"
                      },
                      size=13.5,
                      weight=@ui_protocol.FontWeight::SemiBold,
                      color_fn=fn(t) { t.text_primary },
                    ),
                    vdoc_text("shared_id=\"doc-anim-hero\"", size=11.5, color_fn=fn(
                      t,
                    ) {
                      t.text_muted
                    }),
                  ]),
                ]),
                @ui_widgets.badge(
                  if is_zh {
                    "紧凑态"
                  } else {
                    "Compact"
                  },
                  variant=@ui_widgets.BadgeVariant::Neutral,
                ),
              ],
            )
          },
          fn() {
            @ui_dsl.column(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.pad(18.0),
                @ui_dsl.gap(12.0),
                @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_lg }),
                @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_elevated }),
                @ui_dsl.border_dyn(fn() {
                  (1.5, @ui_dsl.use_theme().accent_primary)
                }),
                @ui_dsl.shared_id("doc-anim-hero"),
                @ui_dsl.animate_layout(enabled=true),
                @ui_dsl.animate(@ui_protocol.Transition::smooth()),
              ]),
              test_id="doc-anim-hero-expanded",
              children=[
                @ui_dsl.row(style=@ui_dsl.Style::row_between(gap_px=10.0), children=[
                  @ui_dsl.row(gap=12.0, align=@ui_protocol.Align::Center, children=[
                    @ui_dsl.row(
                      style=@ui_dsl.Style::of([
                        @ui_dsl.w(44.0),
                        @ui_dsl.h(44.0),
                        @ui_dsl.radius(12.0),
                        @ui_dsl.align(@ui_protocol.Align::Center),
                        @ui_dsl.justify(@ui_protocol.Justify::Center),
                        @ui_dsl.bg_dyn(fn() {
                          @ui_dsl.use_theme().accent_primary
                        }),
                      ]),
                      children=[
                        vdoc_text(
                          "K",
                          size=20.0,
                          weight=@ui_protocol.FontWeight::Bold,
                          color_fn=fn(t) { t.text_on_accent },
                        ),
                      ],
                    ),
                    @ui_dsl.column(gap=3.0, children=[
                      vdoc_text(
                        if is_zh {
                          "Kaguya 120Hz 渲染轨道详情"
                        } else {
                          "Kaguya 120Hz Track Details"
                        },
                        size=15.0,
                        weight=@ui_protocol.FontWeight::Bold,
                        color_fn=fn(t) { t.text_primary },
                      ),
                      vdoc_text(
                        "shared_id=\"doc-anim-hero\" · animate_layout(true)",
                        size=12.0,
                        color_fn=fn(t) { t.accent_primary },
                      ),
                    ]),
                  ]),
                  @ui_widgets.badge(
                    if is_zh {
                      "展开态"
                    } else {
                      "Expanded"
                    },
                    variant=@ui_widgets.BadgeVariant::Accent,
                  ),
                ]),
                vdoc_text(
                  if is_zh {
                    "当旧节点卸载而新节点在同帧挂载相同 shared_id 时，engine_core 自动记录旧边界框并在渲染线程执行 FLIP 位置与尺寸插值，无需任何定时回调。"
                  } else {
                    "When an outgoing node unmounts and an incoming node mounts with the same shared_id in the same frame, engine_core captures the source rect and runs FLIP geometry interpolation on the render thread."
                  },
                  size=13.0,
                  color_fn=fn(t) { t.text_secondary },
                ),
                @ui_dsl.row(gap=8.0, flex_wrap=@ui_protocol.FlexWrap::Wrap, children=[
                  @ui_widgets.badge(
                    "0 JS/Frame",
                    variant=@ui_widgets.BadgeVariant::Success,
                  ),
                  @ui_widgets.badge(
                    "FLIP Rect",
                    variant=@ui_widgets.BadgeVariant::Accent,
                  ),
                  @ui_widgets.badge(
                    "Interruptible",
                    variant=@ui_widgets.BadgeVariant::Neutral,
                  ),
                ]),
              ],
            )
          },
        ),
      ])
    },
  )
}

///|
fn render_animation_doc_body(
  ctx : @core.StudioContext,
  is_zh : Bool,
) -> @ui_dsl.Node {
  @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=if is_zh {
          "120Hz 渲染线程动画"
        } else {
          "120Hz Render-Thread Animations"
        },
        subtitle=if is_zh {
          "基于 engine_core AnimationTrackArena 的解析弹簧、缓动轨道、进出场过渡、交错列表与共享元素 FLIP 动画。"
        } else {
          "Analytic springs, eased tweens, enter/exit transitions, staggered lists, and shared-element FLIP driven by engine_core AnimationTrackArena."
        },
        badge="120Hz",
        test_id="doc-animation-header",
      ),
      @chrome.doc_h2(
        if is_zh {
          "架构原理：零定时 Signal 突变"
        } else {
          "Architecture: Zero Timer-Mutated Signals"
        },
      ),
      @chrome.doc_p(
        if is_zh {
          "Kaguya 将动效状态完全托管在 engine_core 的 AnimationTrackArena 中。业务组件只声明目标样式与物理参数（Transition），所有每帧 120Hz 插值、弹簧速度和阻尼求解都在渲染线程本地执行，业务层每帧零 Signal 读写、零重新布局抖动。"
        } else {
          "Kaguya hosts all motion tracks inside engine_core's AnimationTrackArena. Components declare target visual/transform styles and physics parameters (Transition), while 120Hz interpolation, spring velocity, and retargeting run natively on the render thread with zero per-frame signal writes."
        },
      ),
      @chrome.doc_callout(
        title=if is_zh {
          "黄金不变式 #5：绝不用定时器修改 Signal 驱动动画"
        } else {
          "Invariant #5: Never Animate by Mutating Signals on Timers"
        },
        body=if is_zh {
          "使用 Transition::snappy()、Transition::smooth()、Transition::spring_duration(...)、animate_enter/animate_exit 以及 animate_layout/shared_id 声明式描述动效，确保在 HeadlessApp 与真机 120Hz 刷新率下同样确定、顺滑且可随时打断。"
        } else {
          "Always declare motion via Transition::snappy(), Transition::smooth(), Transition::spring_duration(...), animate_enter/animate_exit, and animate_layout/shared_id for deterministic headless verification and smooth interruptible 120Hz playback."
        },
        variant=@ui_widgets.AlertVariant::Warning,
      ),
      @chrome.doc_kv_list([
        (
          "Transition::snappy() / smooth()",
          if is_zh {
            "内置 UI 微交互（按钮、Tab、悬浮）与面板展开的弹簧预设"
          } else {
            "Built-in spring presets for tactile micro-interactions and panel reveals"
          },
        ),
        (
          "Transition::spring_duration(duration_s, bounce)",
          if is_zh {
            "按感知时长与弹性系数自动推导刚度与阻尼（类 Apple SwiftUI 弹簧参数）"
          } else {
            "Derives physical stiffness & damping from perceptual duration and bounce"
          },
        ),
        (
          "Transition::Tween(duration_ms, easing)",
          if is_zh {
            "支持 Linear / EaseIn / EaseOut / EaseInOut 确定性时间曲线"
          } else {
            "Deterministic timed curve supporting Linear, EaseIn, EaseOut, and EaseInOut"
          },
        ),
        (
          "animate_enter / animate_exit",
          if is_zh {
            "节点挂载与卸载时的透明度和位移过渡，配合 show(exit_transition=...) 保留退场帧"
          } else {
            "Mount/unmount opacity and offset choreography paired with show(exit_transition=...)"
          },
        ),
        (
          "animate_layout + shared_id",
          if is_zh {
            "同帧捕获布局几何变化或跨组件共享元素边界，执行渲染线程 FLIP 补间"
          } else {
            "Captures same-frame layout geometry deltas or cross-subtree shared bounds for FLIP morphs"
          },
        ),
      ]),
      @chrome.doc_h2(if is_zh { "交互演示" } else { "Interactive Demos" }),
      @chrome.demo_grid([
        spring_comparison_demo(ctx, is_zh),
        staggered_list_demo(ctx, is_zh),
      ]),
      shared_element_flip_demo(ctx, is_zh),
      @chrome.doc_h2(
        if is_zh {
          "核心 API 参考"
        } else {
          "Core Motion API"
        },
      ),
      @chrome.api_table(
        ctx,
        title=if is_zh {
          "动效 DSL 与 Transition 类型"
        } else {
          "Motion DSL & Transitions"
        },
        [
          (
            "animate(t)",
            "@ui_protocol.Transition",
            "Instant",
            if is_zh {
              "为节点的颜色、圆角、透明度与 Transform 绑定渲染线程过渡轨道"
            } else {
              "Attaches a render-thread transition track to visual and transform updates"
            },
          ),
          (
            "animate_enter(node, ...)",
            "from_opacity, from_tx, from_ty, delay_ms",
            "0.0 / smooth",
            if is_zh {
              "节点首次挂载时从初始状态平滑入场"
            } else {
              "Plays a mount-time enter transition from initial opacity and offset"
            },
          ),
          (
            "for_each(..., stagger_ms)",
            "Float",
            "0.0",
            if is_zh {
              "按列表项顺序自动叠加延迟，实现级联交错入场"
            } else {
              "Adds per-item cascading delay for staggered list entrance"
            },
          ),
          (
            "animate_layout(enabled)",
            "Bool",
            "false",
            if is_zh {
              "开启 FLIP 布局位置与尺寸变化补间"
            } else {
              "Enables FLIP layout rect interpolation on geometry change"
            },
          ),
          (
            "shared_id(key)",
            "String",
            "None",
            if is_zh {
              "跨分支节点共享同一标识，自动执行 Hero 共享元素过渡"
            } else {
              "Matches outgoing and incoming nodes across branches for Hero morphing"
            },
          ),
        ],
      ),
    ],
    test_id="doc-animation-page",
  )
}

///|
fn render_animation_doc(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let is_zh = ctx.is_zh_peek()
  let toc = if is_zh {
    [
      ("architecture", "渲染线程轨道原理"),
      ("demos", "弹簧 / 交错 / FLIP 演示"),
      ("api", "核心 API 参考"),
    ]
  } else {
    [
      ("architecture", "Render-Thread Tracks"),
      ("demos", "Spring / Stagger / FLIP Demos"),
      ("api", "Core Motion API"),
    ]
  }
  (vdoc_bilingual_page(ctx, render_animation_doc_body), toc)
}
