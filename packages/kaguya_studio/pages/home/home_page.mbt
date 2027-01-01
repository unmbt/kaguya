///|
priv enum TextTone {
  Primary
  Secondary
  Muted
  Accent
}

///|
fn resolve_tone_color(
  t : @ui_dsl.ThemeTokens,
  tone : TextTone,
) -> @ui_protocol.Color {
  match tone {
    Primary => t.text_primary
    Secondary => t.text_secondary
    Muted => t.text_muted
    Accent => t.accent_primary
  }
}

///|
fn themed_text(
  content : String,
  size~ : Float = 14.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  tone~ : TextTone = TextTone::Primary,
  align~ : @ui_protocol.TextAlign = @ui_protocol.TextAlign::Left,
  test_id? : String,
) -> @ui_dsl.Node {
  let initial_t = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.text(
    content,
    size~,
    weight~,
    color=resolve_tone_color(initial_t, tone),
    align~,
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  if @ui_dsl.use_theme_signal() is Some(_) {
    @ui_dsl.bind_text_style(node, fn() {
      {
        font_size: size,
        weight,
        color: resolve_tone_color(@ui_dsl.use_theme(), tone),
        align,
        monospace: false,
      }
    })
  }
  node
}

///|
fn themed_text_dyn(
  content : () -> String,
  size~ : Float = 14.0,
  weight~ : @ui_protocol.FontWeight = @ui_protocol.FontWeight::Regular,
  tone~ : TextTone = TextTone::Primary,
  align~ : @ui_protocol.TextAlign = @ui_protocol.TextAlign::Left,
  test_id? : String,
) -> @ui_dsl.Node {
  let initial_t = @ui_dsl.use_theme_peek()
  let node = @ui_dsl.text_dyn(
    content,
    size~,
    weight~,
    color=resolve_tone_color(initial_t, tone),
    align~,
    animate=@ui_dsl.theme_transition(),
    test_id?,
  )
  if @ui_dsl.use_theme_signal() is Some(_) {
    @ui_dsl.bind_text_style(node, fn() {
      {
        font_size: size,
        weight,
        color: resolve_tone_color(@ui_dsl.use_theme(), tone),
        align,
        monospace: false,
      }
    })
  }
  node
}

///|
/// Attach click + keyboard (Enter/Space) activation, optional click ripple trigger,
/// and accessible button semantics to a node.
fn bind_clickable_button(
  node : @ui_dsl.Node,
  label : () -> String,
  on_ripple? : (Float, Float) -> Unit,
  on_click : () -> Unit,
) -> Unit {
  let rect_opt = match on_ripple {
    Some(_) => Some(@ui_dsl.use_node_rect(node))
    None => None
  }
  let click_hid = @ui_protocol.register_handler(fn(ev) {
    if ev
      is @ui_protocol.EventFrame::Pointer(
        kind=@ui_protocol.EventKind::Click,
        local_x~,
        local_y~,
        ..
      ) {
      if on_ripple is Some(ripple) {
        ripple(local_x, local_y)
      }
      on_click()
    }
  })
  let key_hid = @ui_protocol.register_handler(fn(ev) {
    if ev
      is @ui_protocol.EventFrame::Key(
        kind=@ui_protocol.EventKind::KeyDown,
        key_code~,
        ..
      ) {
      if key_code == @ui_protocol.KEY_ENTER ||
        key_code == @ui_protocol.KEY_SPACE {
        if on_ripple is Some(ripple) {
          let (cx, cy) = match rect_opt {
            Some(rect_sig) => {
              let r = rect_sig.peek()
              (
                if r.width > (0.0 : Float) {
                  r.width * (0.5 : Float)
                } else {
                  (48.0 : Float)
                },
                if r.height > (0.0 : Float) {
                  r.height * (0.5 : Float)
                } else {
                  (20.0 : Float)
                },
              )
            }
            None => ((48.0 : Float), (20.0 : Float))
          }
          ripple(cx, cy)
        }
        on_click()
      }
    }
  })
  @ui_protocol.emit_bind_event(
    node.id(),
    @ui_protocol.EventKind::Click,
    click_hid,
  )
  @ui_protocol.emit_bind_event(
    node.id(),
    @ui_protocol.EventKind::KeyDown,
    key_hid,
  )
  let _ = @ui_reactive.use_effect(fn() {
    @ui_protocol.emit_set_semantics(node.id(), {
      ..@ui_protocol.A11yProps::empty(),
      role: Some(@ui_protocol.A11yRole::Button),
      label: Some(label()),
      state_bits: Some(@ui_protocol.A11Y_STATE_FOCUSABLE),
    })
  })
  @ui_reactive.on_cleanup(fn() {
    @ui_protocol.unregister_handler(click_hid)
    @ui_protocol.unregister_handler(key_hid)
  })
}

///|
/// Bilingual reactive button using `@ui_widgets.ButtonVariant` tokens without remounting on locale switch.
fn home_action_button(
  label : () -> String,
  variant~ : @ui_widgets.ButtonVariant = @ui_widgets.ButtonVariant::Primary,
  pad_x~ : Float = 20.0,
  pad_y~ : Float = 10.0,
  font_size~ : Float = 14.0,
  accent_ghost~ : Bool = false,
  test_id? : String,
  on_click~ : () -> Unit,
) -> @ui_dsl.Node {
  let initial_t = @ui_dsl.use_theme_peek()
  let resolve_bg = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color? {
    match variant {
      Primary => Some(t.accent_primary)
      Secondary => Some(t.bg_surface_secondary)
      Ghost => None
      Info => Some(t.info)
      Success => Some(t.success)
      Warning => Some(t.warning)
      Danger => Some(t.danger)
    }
  }
  let resolve_border = fn(
    t : @ui_dsl.ThemeTokens,
  ) -> (Float, @ui_protocol.Color) {
    match variant {
      Primary => (1.0, t.accent_primary)
      Secondary => (1.0, t.border)
      Ghost => (0.0, t.border_subtle)
      Info => (1.0, t.info)
      Success => (1.0, t.success)
      Warning => (1.0, t.warning)
      Danger => (1.0, t.danger)
    }
  }
  let resolve_fg = fn(t : @ui_dsl.ThemeTokens) -> @ui_protocol.Color {
    match variant {
      Primary | Info | Success | Warning | Danger => t.text_on_accent
      Secondary => t.text_primary
      Ghost => if accent_ghost { t.accent_primary } else { t.text_primary }
    }
  }

  let label_node = @ui_dsl.text_dyn(
    label,
    size=font_size,
    weight=@ui_protocol.FontWeight::Medium,
    color=resolve_fg(initial_t),
    align=@ui_protocol.TextAlign::Center,
    animate=@ui_dsl.theme_transition(),
  )
  let (bw0, bc0) = resolve_border(initial_t)
  let btn = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.clip_overflow(),
      @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
    ]),
    padding=@ui_protocol.Edge::symmetric(vertical=pad_y, horizontal=pad_x),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    bg?=resolve_bg(initial_t),
    radius=initial_t.radius_md,
    border_width=bw0,
    border_color=bc0,
    animate=@ui_dsl.theme_transition(),
    test_id?,
    children=[label_node],
  )
  let trigger_ripple = @ui_widgets.attach_click_ripple(btn, color_fn=fn(t) {
    match variant {
      Primary | Info | Success | Warning | Danger => t.text_on_accent
      Secondary | Ghost => t.accent_primary
    }
  })
  if @ui_dsl.use_theme_signal() is Some(_) {
    @ui_dsl.bind_visual_style(btn, fn() {
      let t = @ui_dsl.use_theme()
      let (bw, bc) = resolve_border(t)
      {
        ..@ui_protocol.VisualStyle::empty(),
        bg_color: resolve_bg(t),
        radius: Some(t.radius_md),
        border_width: Some(bw),
        border_color: Some(bc),
        clip_overflow: Some(true),
      }
    })
    @ui_dsl.bind_text_style(label_node, fn() {
      {
        font_size,
        weight: @ui_protocol.FontWeight::Medium,
        color: resolve_fg(@ui_dsl.use_theme()),
        align: @ui_protocol.TextAlign::Center,
        monospace: false,
      }
    })
  }
  bind_clickable_button(btn, label, on_ripple=trigger_ripple, on_click)
  btn
}

///|
priv struct PillarSpec {
  id : String
  icon_svg : String
  badge : String
  badge_variant : @ui_widgets.BadgeVariant
  title_zh : String
  title_en : String
  desc_zh : String
  desc_en : String
  route : @core.StudioRoute
}

///|
fn home_pillars() -> Array[PillarSpec] {
  [
    {
      id: "reactivity",
      icon_svg: @ui_svg.icon_iconify_sparkles(),
      badge: "Signal",
      badge_variant: @ui_widgets.BadgeVariant::Success,
      title_zh: "细粒度响应式 & Store",
      title_en: "Fine-Grained Reactivity & Store",
      desc_zh: "Run-once 组件、零 VDOM Diff，\nHMR 状态槽位与时间旅行全局 Store。",
      desc_en: "Run-once components, zero VDOM diffing,\nHMR state slots, and time-travel stores.",
      route: @core.StudioRoute::Doc("reactivity"),
    },
    {
      id: "router",
      icon_svg: @ui_svg.icon_iconify_layers(),
      badge: "ADT",
      badge_variant: @ui_widgets.BadgeVariant::Accent,
      title_zh: "类型安全路由 & 工作区",
      title_en: "Typed Router & Workspace",
      desc_zh: "代数数据类型路由与 URL 编解码，\n守卫拦截与 Keep-Alive 多标签工作区。",
      desc_en: "Algebraic route enums, URL codecs,\nguards, and keep-alive tab workspaces.",
      route: @core.StudioRoute::Doc("router"),
    },
    {
      id: "animation",
      icon_svg: @ui_svg.icon_iconify_rocket(),
      badge: "120Hz",
      badge_variant: @ui_widgets.BadgeVariant::Warning,
      title_zh: "120Hz 渲染线程动画",
      title_en: "120Hz Render-Thread Motion",
      desc_zh: "解析弹簧物理轨道与进出场过渡，\n共享元素 FLIP 与零定时回调驱动。",
      desc_en: "Analytic spring tracks, enter/exit\nmotion, FLIP, and zero timer signals.",
      route: @core.StudioRoute::Doc("animation"),
    },
    {
      id: "shader",
      icon_svg: @ui_svg.icon_iconify_palette(),
      badge: "GPU",
      badge_variant: @ui_widgets.BadgeVariant::Accent,
      title_zh: "Shader DSL & GPU 渲染",
      title_en: "Shader DSL & GPU Rendering",
      desc_zh: "强类型 MoonBit 着色器 EDSL，\n自动编译 HLSL/GLSL 与毛玻璃画质分级。",
      desc_en: "Typed MoonBit shader EDSL compiling to\nHLSL/GLSL with glass FX and quality tiers.",
      route: @core.StudioRoute::Doc("shader-gpu"),
    },
    {
      id: "widgets",
      icon_svg: @ui_svg.icon_iconify_sliders(),
      badge: "51",
      badge_variant: @ui_widgets.BadgeVariant::Success,
      title_zh: "51 个独立组件页",
      title_en: "51 Standalone Widget Pages",
      desc_zh: "覆盖输入、数据展示、虚拟列表与浮层，\n内置 WCAG-AA 响应式双主题体系。",
      desc_en: "51 standalone component pages covering forms,\nvirtual tables, command palettes & overlays.",
      route: @core.StudioRoute::Component("button"),
    },
    {
      id: "mcp",
      icon_svg: @ui_svg.icon_iconify_sparkles(),
      badge: "MCP",
      badge_variant: @ui_widgets.BadgeVariant::Warning,
      title_zh: "AI-Native MCP 协议",
      title_en: "AI-Native MCP Protocol",
      desc_zh: "内建 Tier-1 业务工具服务器与语义快照，\n支持可撤销动作日志与高危二次确认。",
      desc_en: "Built-in Tier-1 MCP server, semantic\nsnapshots, undo journal & confirm guards.",
      route: @core.StudioRoute::Lab("mcp-todo"),
    },
  ]
}

///|
fn pillar_card(
  ctx : @core.StudioContext,
  spec : PillarSpec,
  index : Int32,
) -> @ui_dsl.Node {
  let focused : @ui_reactive.Signal[Bool] = @ui_reactive.use_signal(false)
  let card_style = @ui_dsl.Style::card(elevated=false).merge([
    @ui_dsl.w_fill(),
    @ui_dsl.pad(20.0),
    @ui_dsl.gap(12.0),
    @ui_dsl.cursor(@ui_protocol.CursorIcon::Pointer),
    @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_lg }),
    @ui_dsl.align(@ui_protocol.Align::Stretch),
    @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
    @ui_dsl.border_dyn(fn() {
      let t = @ui_dsl.use_theme()
      if focused.get() {
        (1.5, t.border_focus)
      } else {
        (1.0, t.border_subtle)
      }
    }),
    @ui_dsl.bg_dyn(fn() {
      let t = @ui_dsl.use_theme()
      if focused.get() {
        t.bg_surface_elevated
      } else {
        t.bg_surface
      }
    }),
    @ui_dsl.animate(@ui_dsl.theme_transition()),
  ])

  let icon_badge = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.w(36.0),
      @ui_dsl.h(36.0),
      @ui_dsl.radius(10.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    children=[
      @ui_svg.svg_icon(
        spec.icon_svg,
        size=18.0,
        follow_theme=true,
        label=spec.title_en,
      ),
    ],
  )

  let top_row = @ui_dsl.row(style=@ui_dsl.Style::row_between(gap_px=8.0), children=[
    icon_badge,
    @ui_widgets.badge(spec.badge, variant=spec.badge_variant),
  ])

  let title_node = themed_text_dyn(
    fn() { if ctx.is_zh() { spec.title_zh } else { spec.title_en } },
    size=16.0,
    weight=@ui_protocol.FontWeight::SemiBold,
    tone=TextTone::Primary,
  )

  let desc_node = themed_text_dyn(
    fn() { if ctx.is_zh() { spec.desc_zh } else { spec.desc_en } },
    size=13.0,
    weight=@ui_protocol.FontWeight::Regular,
    tone=TextTone::Secondary,
  )

  let cta_row = @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Start,
    margin=@ui_protocol.Edge::only(top=4.0),
    children=[
      themed_text_dyn(
        fn() { if ctx.is_zh() { "深入探索 →" } else { "Explore →" } },
        size=12.0,
        weight=@ui_protocol.FontWeight::Medium,
        tone=TextTone::Accent,
      ),
    ],
  )

  let card = @ui_dsl.column(
    style=card_style,
    test_id="home-pillar-" + spec.id,
    children=[
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        top_row, title_node, desc_node,
      ]),
      cta_row,
    ],
  )

  let focus_hid = @ui_protocol.register_handler(fn(ev) {
    if ev is @ui_protocol.EventFrame::Focus(focused=is_f) {
      focused.set(is_f)
    }
  })
  @ui_protocol.emit_bind_event(
    card.id(),
    @ui_protocol.EventKind::FocusChange,
    focus_hid,
  )
  @ui_reactive.on_cleanup(fn() { @ui_protocol.unregister_handler(focus_hid) })

  bind_clickable_button(
    card,
    fn() { if ctx.is_zh() { spec.title_zh } else { spec.title_en } },
    fn() { ctx.navigate(spec.route) },
  )

  @ui_dsl.animate_enter(
    card,
    from_opacity=0.0,
    from_ty=20.0,
    delay_ms=(120.0 : Float) + Float::from_int(index) * (55.0 : Float),
    transition=@ui_protocol.Transition::spring_duration(
      duration_s=0.52,
      bounce=0.14,
    ),
  )
  card
}

///|
fn hero_banner_section(
  ctx : @core.StudioContext,
  show_art : @ui_reactive.Memo[Bool],
) -> @ui_dsl.Node {
  let version_badge = @ui_dsl.row(
    style=@ui_dsl.Style::of([
      @ui_dsl.max_width(@ui_protocol.Size::Fill),
      @ui_dsl.pad_xy(14.0, 6.0),
      @ui_dsl.gap(8.0),
      @ui_dsl.cross_gap(4.0),
      @ui_dsl.flex_wrap(@ui_protocol.FlexWrap::Wrap),
      @ui_dsl.radius(999.0),
      @ui_dsl.align(@ui_protocol.Align::Center),
      @ui_dsl.justify(@ui_protocol.Justify::Center),
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
      @ui_dsl.border_dyn(fn() { (1.0, @ui_dsl.use_theme().border_subtle) }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    test_id="home-hero-badge",
    children=[
      @ui_dsl.row(
        style=@ui_dsl.Style::of([
          @ui_dsl.w(8.0),
          @ui_dsl.h(8.0),
          @ui_dsl.radius(4.0),
          @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().accent_primary }),
          @ui_dsl.animate(@ui_dsl.theme_transition()),
        ]),
      ),
      themed_text(
        "Kaguya v" + @core.KAGUYA_VERSION + " · MoonBit Native GUI",
        size=12.0,
        weight=@ui_protocol.FontWeight::SemiBold,
        tone=TextTone::Secondary,
      ),
    ],
  )
  @ui_dsl.animate_enter(
    version_badge,
    from_opacity=0.0,
    from_ty=16.0,
    delay_ms=40.0,
    transition=@ui_protocol.Transition::spring_duration(
      duration_s=0.52,
      bounce=0.14,
    ),
  )

  let hero_title = themed_text(
    "Kaguya",
    size=64.0,
    weight=@ui_protocol.FontWeight::Bold,
    tone=TextTone::Primary,
    align=@ui_protocol.TextAlign::Center,
    test_id="home-hero-title",
  )
  @ui_dsl.animate_enter(
    hero_title,
    from_opacity=0.0,
    from_ty=22.0,
    delay_ms=90.0,
    transition=@ui_protocol.Transition::spring_duration(
      duration_s=0.58,
      bounce=0.16,
    ),
  )

  let pitch_lines = @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    gap=6.0,
    children=[
      themed_text_dyn(
        fn() { ctx.t("home.subtitle1") },
        size=18.0,
        weight=@ui_protocol.FontWeight::Medium,
        tone=TextTone::Primary,
        align=@ui_protocol.TextAlign::Center,
        test_id="home-subtitle-1",
      ),
      themed_text_dyn(
        fn() { ctx.t("home.subtitle2") },
        size=14.0,
        weight=@ui_protocol.FontWeight::Regular,
        tone=TextTone::Secondary,
        align=@ui_protocol.TextAlign::Center,
        test_id="home-subtitle-2",
      ),
      themed_text_dyn(
        fn() { ctx.t("home.subtitle3") },
        size=13.0,
        weight=@ui_protocol.FontWeight::Regular,
        tone=TextTone::Muted,
        align=@ui_protocol.TextAlign::Center,
        test_id="home-subtitle-3",
      ),
    ],
  )
  @ui_dsl.animate_enter(
    pitch_lines,
    from_opacity=0.0,
    from_ty=18.0,
    delay_ms=150.0,
    transition=@ui_protocol.Transition::spring_duration(
      duration_s=0.54,
      bounce=0.14,
    ),
  )

  let actions_row = @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    gap=12.0,
    cross_gap=10.0,
    flex_wrap=@ui_protocol.FlexWrap::Wrap,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    margin=@ui_protocol.Edge::only(top=10.0),
    children=[
      home_action_button(
        fn() { ctx.t("home.change_theme") },
        variant=@ui_widgets.ButtonVariant::Secondary,
        test_id="home-theme-btn",
        on_click=fn() { ctx.cycle_theme_pref() },
      ),
      home_action_button(
        fn() { ctx.t("home.get_started") },
        variant=@ui_widgets.ButtonVariant::Primary,
        test_id="home-start-btn",
        on_click=fn() { ctx.navigate(@core.StudioRoute::Doc("introduction")) },
      ),
      home_action_button(
        fn() { ctx.t("home.explore_components") },
        variant=@ui_widgets.ButtonVariant::Ghost,
        test_id="home-components-btn",
        on_click=fn() { ctx.navigate(@core.StudioRoute::Component("button")) },
      ),
    ],
  )
  @ui_dsl.animate_enter(
    actions_row,
    from_opacity=0.0,
    from_ty=16.0,
    delay_ms=210.0,
    transition=@ui_protocol.Transition::spring_duration(
      duration_s=0.52,
      bounce=0.14,
    ),
  )

  let mcp_callout = @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    gap=8.0,
    cross_gap=6.0,
    flex_wrap=@ui_protocol.FlexWrap::Wrap,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    margin=@ui_protocol.Edge::only(top=6.0),
    children=[
      themed_text_dyn(
        fn() { ctx.t("home.agent_hint") },
        size=13.0,
        weight=@ui_protocol.FontWeight::Regular,
        tone=TextTone::Muted,
        align=@ui_protocol.TextAlign::Center,
      ),
      home_action_button(
        fn() { ctx.t("home.agent_link") },
        variant=@ui_widgets.ButtonVariant::Ghost,
        pad_x=10.0,
        pad_y=4.0,
        font_size=13.0,
        accent_ghost=true,
        test_id="home-mcp-btn",
        on_click=fn() { ctx.navigate(@core.StudioRoute::Lab("mcp-todo")) },
      ),
    ],
  )
  @ui_dsl.animate_enter(
    mcp_callout,
    from_opacity=0.0,
    from_ty=14.0,
    delay_ms=270.0,
    transition=@ui_protocol.Transition::spring_duration(
      duration_s=0.50,
      bounce=0.12,
    ),
  )

  let center_stack = @ui_dsl.column(
    flex_grow=1.0,
    flex_shrink=1.0,
    min_width=@ui_protocol.Size::Px(0.0),
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    gap=14.0,
    padding=@ui_protocol.Edge::symmetric(vertical=16.0, horizontal=12.0),
    children=[version_badge, hero_title, pitch_lines, actions_row, mcp_callout],
  )

  @ui_dsl.row(
    width=@ui_protocol.Size::Fill,
    max_width=@ui_protocol.Size::Px(1240.0),
    min_height=@ui_protocol.Size::Px(420.0),
    gap=20.0,
    align=@ui_protocol.Align::Center,
    justify=@ui_protocol.Justify::Center,
    padding=@ui_protocol.Edge::symmetric(vertical=14.0, horizontal=16.0),
    test_id="home-hero-section",
    children=[
      @ui_dsl.show(fn() { show_art.get() }, fn() { left_hero_art() }),
      center_stack,
      @ui_dsl.show(fn() { show_art.get() }, fn() { right_hero_art() }),
    ],
  )
}

///|
fn pillars_section(ctx : @core.StudioContext) -> @ui_dsl.Node {
  let cards : Array[@ui_dsl.Node] = []
  let specs = home_pillars()
  for i in 0..<specs.length() {
    cards.push(pillar_card(ctx, specs[i], i))
  }

  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    max_width=@ui_protocol.Size::Px(1160.0),
    gap=20.0,
    padding=@ui_protocol.Edge::symmetric(vertical=8.0, horizontal=16.0),
    test_id="home-pillars-section",
    children=[
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=6.0, children=[
        themed_text_dyn(
          fn() { ctx.t("home.highlights_title") },
          size=24.0,
          weight=@ui_protocol.FontWeight::Bold,
          tone=TextTone::Primary,
        ),
        themed_text_dyn(
          fn() {
            if ctx.is_zh() {
              "点击任意架构特性卡片，直达对应文档、交互组件或实时实验室"
            } else {
              "Click any pillar card to jump directly into docs, interactive widgets, or live labs"
            }
          },
          size=14.0,
          weight=@ui_protocol.FontWeight::Regular,
          tone=TextTone::Secondary,
        ),
      ]),
      @ui_dsl.grid(
        auto_fit_min=300.0,
        gap=16.0,
        row_gap=16.0,
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Stretch,
        test_id="home-pillars-grid",
        children=cards,
      ),
    ],
  )
}

///|
fn home_footer_section(ctx : @core.StudioContext) -> @ui_dsl.Node {
  @ui_dsl.column(
    width=@ui_protocol.Size::Fill,
    max_width=@ui_protocol.Size::Px(1160.0),
    gap=16.0,
    padding=@ui_protocol.Edge::only(
      top=12.0,
      right=16.0,
      bottom=28.0,
      left=16.0,
    ),
    test_id="home-footer",
    children=[
      @ui_widgets.divider(test_id="home-footer-divider"),
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=16.0,
        cross_gap=12.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        align=@ui_protocol.Align::Center,
        justify=@ui_protocol.Justify::SpaceBetween,
        children=[
          @ui_dsl.column(
            style=@ui_dsl.Style::of([@ui_dsl.shrinkable(), @ui_dsl.gap(4.0)]),
            children=[
              themed_text_dyn(
                fn() { ctx.t("home.footer_copy") },
                size=13.0,
                weight=@ui_protocol.FontWeight::Medium,
                tone=TextTone::Primary,
              ),
              themed_text(
                "MIT License · Kaguya v" +
                @core.KAGUYA_VERSION +
                " · " +
                @core.KAGUYA_REPO_LABEL,
                size=12.0,
                weight=@ui_protocol.FontWeight::Regular,
                tone=TextTone::Muted,
              ),
            ],
          ),
          @ui_dsl.row(
            gap=6.0,
            cross_gap=6.0,
            flex_wrap=@ui_protocol.FlexWrap::Wrap,
            align=@ui_protocol.Align::Center,
            children=[
              home_action_button(
                fn() { ctx.t("nav.docs") },
                variant=@ui_widgets.ButtonVariant::Ghost,
                pad_x=10.0,
                pad_y=6.0,
                font_size=13.0,
                test_id="home-footer-docs",
                on_click=fn() {
                  ctx.navigate(@core.StudioRoute::Doc("introduction"))
                },
              ),
              home_action_button(
                fn() { ctx.t("nav.components") },
                variant=@ui_widgets.ButtonVariant::Ghost,
                pad_x=10.0,
                pad_y=6.0,
                font_size=13.0,
                test_id="home-footer-components",
                on_click=fn() {
                  ctx.navigate(@core.StudioRoute::Component("button"))
                },
              ),
              home_action_button(
                fn() { ctx.t("nav.labs") },
                variant=@ui_widgets.ButtonVariant::Ghost,
                pad_x=10.0,
                pad_y=6.0,
                font_size=13.0,
                test_id="home-footer-lab",
                on_click=fn() {
                  ctx.navigate(@core.StudioRoute::Lab("mcp-todo"))
                },
              ),
              home_action_button(
                fn() { ctx.t("header.github") },
                variant=@ui_widgets.ButtonVariant::Ghost,
                pad_x=10.0,
                pad_y=6.0,
                font_size=13.0,
                accent_ghost=true,
                test_id="home-footer-github",
                on_click=fn() {
                  ignore(
                    @platform_shell.open_external_url(@core.KAGUYA_GITHUB_URL),
                  )
                },
              ),
            ],
          ),
        ],
      ),
    ],
  )
}

///|
/// Scrollable full-viewport Kaguya Studio Home page featuring the Naive UI-inspired Hero banner,
/// responsive 6-card Framework Pillars showcase grid, and clean site footer.
pub fn home_page(ctx : @core.StudioContext) -> @ui_dsl.Node {
  let bp = @ui_dsl.use_window_breakpoint(compact_max=780.0, medium_max=1020.0)
  let show_art = @ui_reactive.use_memo(fn() -> Bool {
    bp.get() == @ui_dsl.Breakpoint::Expanded
  })

  @ui_dsl.scroll_container(
    style=@ui_dsl.Style::of([
      @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_canvas }),
      @ui_dsl.animate(@ui_dsl.theme_transition()),
    ]),
    width=@ui_protocol.Size::Fill,
    height=@ui_protocol.Size::Fill,
    test_id="home-page",
    children=[
      @ui_dsl.column(
        width=@ui_protocol.Size::Fill,
        align=@ui_protocol.Align::Center,
        gap=28.0,
        padding=@ui_protocol.Edge::symmetric(vertical=12.0, horizontal=16.0),
        children=[
          hero_banner_section(ctx, show_art),
          pillars_section(ctx),
          home_footer_section(ctx),
        ],
      ),
    ],
  )
}
